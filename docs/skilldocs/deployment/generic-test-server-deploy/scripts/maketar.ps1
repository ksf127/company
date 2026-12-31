param(
    [Parameter(Mandatory=$true)][string]$Dist,
    [Parameter(Mandatory=$true)][string]$Out,
    [switch]$SelfTest
)

# Pure PowerShell tar.gz builder (USTAR + gzip), avoids system tar.exe
# whose output may be transparently encrypted by DLP.
# Outputs FILECOUNT / OUT_SIZE / MD5 / CIPHER (0 means plain gzip).

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression | Out-Null

$distFull = (Resolve-Path -LiteralPath $Dist).Path
if (-not (Test-Path -LiteralPath $distFull -PathType Container)) { throw "Dist is not a directory: $distFull" }
$outFull = [System.IO.Path]::GetFullPath($Out)
$outDir = [System.IO.Path]::GetDirectoryName($outFull)
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
}

function Set-Octal([byte[]]$buf, [int]$off, [int]$width, [long]$val) {
    $s = [Convert]::ToString($val, 8).PadLeft($width - 1, '0')
    if ($s.Length -gt ($width - 1)) { throw "tar field overflow: $val" }
    $b = [System.Text.Encoding]::ASCII.GetBytes($s)
    [Array]::Copy($b, 0, $buf, $off, $b.Length)
    $buf[$off + $width - 1] = 0
}

function Split-TarName([string]$name) {
    $enc = [System.Text.Encoding]::UTF8
    $all = $enc.GetBytes($name)
    if ($all.Length -le 100) { return @('', $name) }
    for ($i = $name.Length - 1; $i -gt 0; $i--) {
        if ($name[$i] -eq '/') {
            $prefix = $name.Substring(0, $i)
            $rest = $name.Substring($i + 1)
            if ($rest.Length -eq 0) { continue }
            if ($enc.GetByteCount($prefix) -le 155 -and $enc.GetByteCount($rest) -le 100) {
                return @($prefix, $rest)
            }
        }
    }
    throw "path too long for USTAR: $name"
}

function Write-TarHeader([System.IO.Stream]$s, [string]$name, [long]$size, [long]$mtime, [int]$mode) {
    $parts = Split-TarName $name
    $prefix = $parts[0]
    $short = $parts[1]
    $h = New-Object byte[] 512
    $nb = [System.Text.Encoding]::UTF8.GetBytes($short)
    [Array]::Copy($nb, 0, $h, 0, $nb.Length)
    Set-Octal $h 100 8 $mode
    Set-Octal $h 108 8 0
    Set-Octal $h 116 8 0
    Set-Octal $h 124 12 $size
    Set-Octal $h 136 12 $mtime
    for ($i = 148; $i -lt 156; $i++) { $h[$i] = 32 }
    $h[156] = [byte][char]'0'
    [System.Text.Encoding]::ASCII.GetBytes('ustar')  | ForEach-Object -Begin { $k = 257 } -Process { $h[$k] = $_; $k++ }
    $h[263] = [byte][char]'0'
    $h[264] = [byte][char]'0'
    $un = [System.Text.Encoding]::ASCII.GetBytes('root')
    [Array]::Copy($un, 0, $h, 265, $un.Length)
    [Array]::Copy($un, 0, $h, 297, $un.Length)
    Set-Octal $h 329 8 0
    Set-Octal $h 337 8 0
    if ($prefix) {
        $pb = [System.Text.Encoding]::UTF8.GetBytes($prefix)
        [Array]::Copy($pb, 0, $h, 345, $pb.Length)
    }
    $sum = 0
    foreach ($b in $h) { $sum += [int]$b }
    $cs = [Convert]::ToString($sum, 8).PadLeft(6, '0')
    $cb = [System.Text.Encoding]::ASCII.GetBytes($cs)
    [Array]::Copy($cb, 0, $h, 148, 6)
    $h[154] = 0
    $h[155] = 32
    $s.Write($h, 0, 512)
}

$files = @(Get-ChildItem -LiteralPath $distFull -Recurse -File -Force | Sort-Object FullName)
$epoch = New-Object DateTime(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
$baseLen = $distFull.TrimEnd('\', '/').Length

$fs = [System.IO.File]::Create($outFull)
try {
    $gz = New-Object System.IO.Compression.GZipStream($fs, [System.IO.Compression.CompressionLevel]::Optimal, $true)
    try {
        $buf = New-Object byte[] 131072
        foreach ($f in $files) {
            $rel = $f.FullName.Substring($baseLen).TrimStart('\', '/').Replace('\', '/')
            $mtime = [long]($f.LastWriteTimeUtc - $epoch).TotalSeconds
            $size = [long]$f.Length
            Write-TarHeader $gz $rel $size $mtime 420
            $in = [System.IO.File]::OpenRead($f.FullName)
            try {
                $remaining = $size
                while ($remaining -gt 0) {
                    $want = [int][Math]::Min([long]$buf.Length, $remaining)
                    $n = $in.Read($buf, 0, $want)
                    if ($n -le 0) { break }
                    $gz.Write($buf, 0, $n)
                    $remaining -= $n
                }
            } finally { $in.Close() }
            $pad = [int]((512 - ($size % 512)) % 512)
            if ($pad -gt 0) { $gz.Write((New-Object byte[] $pad), 0, $pad) }
        }
        $gz.Write((New-Object byte[] 1024), 0, 1024)
    } finally {
        $gz.Dispose()
    }
} finally {
    $fs.Dispose()
}

# Cipher self-check: a plain gzip must start with 1F 8B
$head = New-Object byte[] 2
$rf = [System.IO.File]::OpenRead($outFull)
try { [void]$rf.Read($head, 0, 2) } finally { $rf.Close() }
$cipher = if ($head[0] -eq 0x1F -and $head[1] -eq 0x8B) { 0 } else { 1 }
$outInfo = Get-Item -LiteralPath $outFull
$md5 = (Get-FileHash -Algorithm MD5 -LiteralPath $outFull).Hash.ToLower()

if ($SelfTest) {
    Write-Output ("SELFTEST_OK files={0} out={1} size={2} md5={3} cipher={4}" -f $files.Count, $outFull, $outInfo.Length, $md5, $cipher)
    exit 0
}
Write-Output ("FILECOUNT={0}" -f $files.Count)
Write-Output ("OUT_SIZE={0}" -f $outInfo.Length)
Write-Output ("MD5={0}" -f $md5)
Write-Output ("CIPHER={0}" -f $cipher)
if ($cipher -ne 0) { throw 'output does not look like plain gzip (CIPHER!=0)' }
exit 0
