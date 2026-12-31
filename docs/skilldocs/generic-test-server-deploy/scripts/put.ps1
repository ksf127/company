param(
    [Parameter(Mandatory=$true)][string]$LocalFile,
    [string]$Remote = '',
    [string]$RemoteFile = '',
    [int]$Port = 22,
    [int]$ChunkSizeMB = 64,
    [int]$MaxRetries = 5,
    [int]$RetryDelaySec = 5,
    [string]$PasswordEnv = 'SSH_PASS',
    [switch]$SelfTest
)

# Chunked upload over ssh stdin binary pipe.
# Each chunk: remote "truncate -s <offset> <file> && cat >> <file>", retried on failure.
# Finally compares remote size and md5 with local values.

$ErrorActionPreference = 'Stop'
$ssh = (Get-Command ssh.exe -ErrorAction SilentlyContinue).Source
if (-not $ssh -and -not $SelfTest) { throw 'ssh.exe not found in PATH' }

$full = (Resolve-Path -LiteralPath $LocalFile).Path
$fi = Get-Item -LiteralPath $full
$size = $fi.Length
$md5 = (Get-FileHash -Algorithm MD5 -LiteralPath $full).Hash.ToLower()
$chunkSize = [int64]$ChunkSizeMB * 1MB
$chunkCount = [int][Math]::Ceiling($size / [double]$chunkSize)

if ($SelfTest) {
    Write-Output ("SELFTEST_OK file={0} size={1} md5={2} chunks={3}" -f $full, $size, $md5, $chunkCount)
    exit 0
}

if (-not $Remote) { throw '-Remote <user@host> is required' }
if (-not $RemoteFile) { throw '-RemoteFile <absolute remote path> is required' }

function Initialize-AskPass {
    $dir = Join-Path $env:TEMP 'generic-deploy-askpass'
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $exe = Join-Path $dir 'askpass.exe'
    if (-not (Test-Path $exe)) {
        $src = @'
using System;
class Program {
    static int Main(string[] args) {
        string p = Environment.GetEnvironmentVariable("SSH_PASS");
        if (p == null) return 1;
        Console.Out.Write(p);
        return 0;
    }
}
'@
        $srcFile = Join-Path $dir 'askpass_src.txt'
        Set-Content -Path $srcFile -Value $src -Encoding ASCII
        $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
        if (-not (Test-Path $csc)) {
            $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe'
        }
        if (-not (Test-Path $csc)) { throw 'csc.exe not found' }
        & $csc /nologo /out:"$exe" "$srcFile" | Out-Null
        if (-not (Test-Path $exe)) { throw 'askpass compile failed' }
    }
    return $exe
}

$env:SSH_ASKPASS = Initialize-AskPass
$env:SSH_ASKPASS_REQUIRE = 'force'
$env:DISPLAY = ':0'

function Invoke-RemoteText([string]$remoteCmd) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $ssh
    $psi.Arguments = "-p $Port -o StrictHostKeyChecking=accept-new -o NumberOfPasswordPrompts=1 $Remote " + '"' + ($remoteCmd -replace '"', '\"') + '"'
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $out = $p.StandardOutput.ReadToEnd()
    $err = $p.StandardError.ReadToEnd()
    $p.WaitForExit()
    return @{ Out = $out; Err = $err; Code = $p.ExitCode }
}

$rq = $RemoteFile -replace "'", "'\''"

function Send-Chunk([byte[]]$buf, [int]$count, [long]$offset) {
    $cmd = "truncate -s $offset '$rq' && cat >> '$rq'"
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $ssh
    $psi.Arguments = "-p $Port -o StrictHostKeyChecking=accept-new -o NumberOfPasswordPrompts=1 $Remote " + '"' + ($cmd -replace '"', '\"') + '"'
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    try {
        $stream = $p.StandardInput.BaseStream
        $stream.Write($buf, 0, $count)
        $stream.Flush()
        $p.StandardInput.Close()
    } catch {
        try { $p.Kill() } catch {}
        return $false
    }
    if (-not $p.WaitForExit(600000)) {
        try { $p.Kill() } catch {}
        return $false
    }
    return ($p.ExitCode -eq 0)
}

$fs = [System.IO.File]::OpenRead($full)
try {
    $buf = New-Object byte[] ([int64]$chunkSize)
    $offset = [int64]0
    $index = 0
    while ($offset -lt $size) {
        $index++
        $toRead = [int][Math]::Min([int64]$chunkSize, $size - $offset)
        $read = 0
        while ($read -lt $toRead) {
            $n = $fs.Read($buf, $read, $toRead - $read)
            if ($n -le 0) { break }
            $read += $n
        }
        if ($read -le 0) { throw "unexpected EOF at offset $offset" }
        $ok = $false
        for ($try = 1; $try -le $MaxRetries; $try++) {
            if (Send-Chunk $buf $read $offset) { $ok = $true; break }
            Write-Output ("RETRY chunk={0} offset={1} attempt={2}/{3}" -f $index, $offset, $try, $MaxRetries)
            Start-Sleep -Seconds $RetryDelaySec
        }
        if (-not $ok) { throw "upload failed at chunk $index offset $offset" }
        $offset += $read
        Write-Output ("CHUNK_OK {0}/{1} offset={2} bytes={3}" -f $index, $chunkCount, $offset, $read)
        if ($offset -lt $size) { Start-Sleep -Seconds 3 }
    }
} finally {
    $fs.Close()
}

# Remote verification: size + md5, tolerate empty output from throttled ssh
$remoteMd5 = ''
$remoteSize = ''
for ($try = 1; $try -le 6; $try++) {
    $r = Invoke-RemoteText "stat -c %s '$rq'; md5sum '$rq'"
    $m = [regex]::Match($r.Out, '(?m)^(\d+)\s*$')
    $h = [regex]::Match($r.Out, '(?m)^([0-9a-fA-F]{32})\s')
    if ($m.Success -and $h.Success) {
        $remoteSize = $m.Groups[1].Value
        $remoteMd5 = $h.Groups[1].Value.ToLower()
        break
    }
    Start-Sleep -Seconds $RetryDelaySec
}
if ($remoteMd5 -ne $md5 -or $remoteSize -ne [string]$size) {
    throw ("verify failed: local size={0} md5={1}; remote size={2} md5={3}" -f $size, $md5, $remoteSize, $remoteMd5)
}
Write-Output ("PUT_OK path={0} size={1} md5={2}" -f $RemoteFile, $size, $md5)
exit 0
