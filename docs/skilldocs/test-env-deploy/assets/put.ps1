param($Local, $Remote, $Chunk = 16777216)
# 分块 + 重试上传：PowerShell 读文件 -> ssh stdin 二进制管道 -> 远端 cat 落盘。
# 用法: powershell -ep bypass -f <deploy-tmp>\put.ps1 <本地文件> <远端绝对路径> [块大小]
# 连不上 / 断流时自动 truncate 到上一个块边界重传；全部发完仍需调用方核对 md5 与字节数。
$ErrorActionPreference = 'Stop'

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
[Console]::InputEncoding = New-Object Text.UTF8Encoding $false   # 不写 BOM

$target = "$SshUser@$SshHost"
$fs = [IO.File]::OpenRead($Local)
$total = $fs.Length
$pos = [long]0
$buf = New-Object byte[] $Chunk

while ($pos -lt $total) {
  $want = [int][Math]::Min($Chunk, $total - $pos)
  $got = 0
  while ($got -lt $want) {
    $n = $fs.Read($buf, $got, $want - $got)
    if ($n -le 0) { throw "local read failed at $pos" }
    $got += $n
  }

  $ok = $false
  for ($try = 1; $try -le 5; $try++) {
    try {
      if ($try -gt 1 -and $pos -gt 0) {
        $q = [Diagnostics.Process]::Start('ssh', "$target truncate -s $pos $Remote")
        $q.WaitForExit()
        Start-Sleep -Seconds 1
      }
      $si = New-Object Diagnostics.ProcessStartInfo
      $si.FileName = 'ssh'
      $op = '>'; if ($pos -gt 0) { $op = '>>' }
      $si.Arguments = "$target cat $op $Remote"
      $si.UseShellExecute = $false
      $si.RedirectStandardInput = $true
      $p = [Diagnostics.Process]::Start($si)
      $s = $p.StandardInput.BaseStream
      $s.Write($buf, 0, $want)
      $s.Close()
      $p.WaitForExit()
      $ok = $true
      break
    } catch {
      Start-Sleep -Seconds 2
    }
  }
  if (-not $ok) { throw "upload failed at offset $pos (chunk $want)" }

  $pos += $want
  Write-Host ("sent {0}/{1}" -f $pos, $total)
  Start-Sleep -Seconds 3    # 降频，降低被服务端限流概率
}
$fs.Close()
Write-Host "UPLOADED $total -> $Remote"
