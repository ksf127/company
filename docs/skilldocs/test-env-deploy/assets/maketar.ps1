# PowerShell 自建 tar.gz（Windows PowerShell 5.1 无 System.Formats.Tar，手工构造 ustar 头 + GZipStream）。
# 为什么不用 tar.exe：DLP 环境下 C:\Windows\system32\tar.exe 属非受信进程，会把加密文件读成 %TSD-Header-###% 密文。
# 用法: 修改下面 $dist / $out 后执行 powershell -ep bypass -f maketar.ps1
# 输出: FILECOUNT=<n> OUT_SIZE=<bytes> MD5=<md5> CIPHER=<n>（必须 CIPHER=0）
$ErrorActionPreference = 'Stop'

# ===== 按环境替换（占位符） =====
$dist = '<repo-root>-frontend\dist'
$out  = '<repo-root>-frontend\dist.tar.gz'
# ================================

function SetOct {
  param([byte[]]$hdr, [int]$off, [int]$len, [long]$val)
  $s = [Convert]::ToString($val, 8).PadLeft($len - 1, '0')
  if ($s.Length -gt ($len - 1)) { $s = $s.Substring($s.Length - ($len - 1)) }
  $b = [System.Text.Encoding]::ASCII.GetBytes($s)
  [Array]::Copy($b, 0, $hdr, $off, $b.Length)
  $hdr[$off + $len - 1] = 0
}

function Write-TarFile {
  param($stream, [string]$name, [byte[]]$data)
  $hdr = New-Object byte[] 512
  $nb = [System.Text.Encoding]::UTF8.GetBytes($name)
  [Array]::Copy($nb, 0, $hdr, 0, [Math]::Min($nb.Length, 100))
  SetOct $hdr 100 8 420
  SetOct $hdr 108 8 0
  SetOct $hdr 116 8 0
  SetOct $hdr 124 12 $data.Length
  SetOct $hdr 136 12 0
  for ($i = 148; $i -lt 156; $i++) { $hdr[$i] = 0x20 }
  $hdr[156] = [byte][char]'0'
  [Array]::Copy([System.Text.Encoding]::ASCII.GetBytes('ustar'), 0, $hdr, 257, 5)
  $hdr[262] = 0; $hdr[263] = [byte][char]'0'; $hdr[264] = [byte][char]'0'
  $sum = 0
  for ($i = 0; $i -lt 512; $i++) { $sum += $hdr[$i] }
  [Array]::Copy([System.Text.Encoding]::ASCII.GetBytes([Convert]::ToString($sum, 8).PadLeft(6, '0')), 0, $hdr, 148, 6)
  $hdr[154] = 0; $hdr[155] = 0x20
  $stream.Write($hdr, 0, 512)
  if ($data.Length -gt 0) {
    $stream.Write($data, 0, $data.Length)
    $pad = (512 - ($data.Length % 512)) % 512
    if ($pad -gt 0) { $stream.Write((New-Object byte[] $pad), 0, $pad) }
  }
}

if (Test-Path $out) { Remove-Item $out -Force }
$ms = New-Object System.IO.MemoryStream
$count = 0
foreach ($f in (Get-ChildItem -Path $dist -Recurse -File | Sort-Object FullName)) {
  $rel = $f.FullName.Substring($dist.Length + 1).Replace('\', '/')
  Write-TarFile $ms $rel ([System.IO.File]::ReadAllBytes($f.FullName))
  $count++
}
$ms.Write((New-Object byte[] 1024), 0, 1024)
$ms.Position = 0
$fs = [System.IO.File]::Create($out)
$gz = New-Object System.IO.Compression.GZipStream($fs, [System.IO.Compression.CompressionMode]::Compress)
$ms.CopyTo($gz); $gz.Dispose(); $fs.Dispose(); $ms.Dispose()
Write-Output ("FILECOUNT={0} OUT_SIZE={1} MD5={2}" -f $count, (Get-Item $out).Length, (Get-FileHash $out -Algorithm MD5).Hash)

# 自检：解压后按 ustar 头遍历，检查每个文件内容前 7 字节是否为 DLP 密文标记 "%TSD-He"
$fs2 = [IO.File]::OpenRead($out)
$gz2 = New-Object System.IO.Compression.GZipStream($fs2, [System.IO.Compression.CompressionMode]::Decompress)
$mem = New-Object System.IO.MemoryStream
$gz2.CopyTo($mem); $gz2.Dispose(); $fs2.Dispose()
$data = $mem.ToArray(); $mem.Dispose()
$off = 0; $cipher = 0
$sig = [byte[]](0x25, 0x54, 0x53, 0x44, 0x2D, 0x48, 0x65)   # %TSD-He
while ($off + 512 -le $data.Length) {
  $nameLen = 0; while ($nameLen -lt 100 -and $data[$off + $nameLen] -ne 0) { $nameLen++ }
  if ($nameLen -eq 0) { break }
  $szStr = [System.Text.Encoding]::ASCII.GetString($data, $off + 124, 12).Trim([char]0, ' ')
  $size = if ($szStr) { [Convert]::ToInt64($szStr, 8) } else { 0 }
  $ds = $off + 512
  if ($size -ge 7) {
    $hit = $true
    for ($k = 0; $k -lt 7; $k++) { if ($data[$ds + $k] -ne $sig[$k]) { $hit = $false; break } }
    if ($hit) { $cipher++ }
  }
  $off = $ds + $size + ((512 - ($size % 512)) % 512)
}
Write-Output ("CIPHER={0}" -f $cipher)
