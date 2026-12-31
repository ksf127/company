param(
    [string]$Remote = '',
    [int]$Port = 22,
    [string]$Command = '',
    [string]$ScriptFile = '',
    [string]$PasswordEnv = 'SSH_PASS',
    [switch]$SelfTest
)

# Non-interactive SSH helper.
# Password (optional) is read from environment variable named by -PasswordEnv.
# SSH_ASKPASS points to an askpass.exe compiled from a temp .txt source (not .cs).

$ErrorActionPreference = 'Stop'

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

$askpass = Initialize-AskPass
$env:SSH_ASKPASS = $askpass
$env:SSH_ASKPASS_REQUIRE = 'force'
$env:DISPLAY = ':0'

if ($SelfTest) {
    Write-Output "ASKPASS_OK $askpass"
    exit 0
}

if (-not $Remote) { throw '-Remote <user@host> is required' }
if (-not $Command -and -not $ScriptFile) { throw 'Specify -Command or -ScriptFile' }

$remoteCmd = $Command
if ($ScriptFile) {
    $content = Get-Content -Raw -Encoding UTF8 -Path $ScriptFile
    $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($content))
    $remoteCmd = "echo $b64 | base64 -d | bash"
}

$ssh = (Get-Command ssh.exe -ErrorAction SilentlyContinue).Source
if (-not $ssh) { throw 'ssh.exe not found in PATH' }

& $ssh -p $Port -o StrictHostKeyChecking=accept-new -o NumberOfPasswordPrompts=1 $Remote $remoteCmd
exit $LASTEXITCODE
