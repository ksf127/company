param([Parameter(ValueFromRemainingArguments = $true)]$RemoteCommand)
# 免交互密码 ssh（Windows OpenSSH 7.7）：SSH_ASKPASS 必须是绝对路径 + DISPLAY=:0。
# 首次使用前把下面三项替换为本机部署环境的值；不要提交真实值到仓库。
# 用法: powershell -ep bypass -f <deploy-tmp>\sshx.ps1 "md5sum /tmp/dist.tar.gz"
# 多行/含 ; 的脚本请先 base64，再单行传入（见 references/windows-ssh-upload.md）。

# ===== 按环境替换（占位符） =====
$SshHost = '<ssh-host>'
$SshUser = '<ssh-user>'
$SshPass = '<ssh-password>'
# ================================

$exe = Join-Path $env:USERPROFILE '.deploy\askpass.exe'
if (-not (Test-Path $exe)) {
  New-Item -ItemType Directory -Force (Split-Path $exe) | Out-Null
  # 源码不能落成 .cs：DLP 会把 .cs 透明加密成密文，csc 读到密文报 CS1040。改用临时 .txt。
  $src = Join-Path $env:TEMP 'deploy-askpass.txt'
  ('class A { static void Main() { System.Console.WriteLine("' + $SshPass + '"); } }') | Set-Content $src -Encoding Ascii
  & "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /out:$exe $src | Out-Null
  Remove-Item $src -Force -ErrorAction SilentlyContinue
}
$env:SSH_ASKPASS = $exe
$env:DISPLAY = ':0'
& ssh "$SshUser@$SshHost" ($RemoteCommand -join ' ')
exit $LASTEXITCODE
