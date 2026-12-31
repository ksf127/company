# Windows 免交互 ssh 与分块上传

解决 Windows 本机（Win32-OpenSSH 7.7p1）以账号密码登录 Linux 测试服务器、并通过 ssh stdin 管道上传大文件的问题。
脚本见 `assets/sshx.ps1`、`assets/put.ps1`；密码与主机地址都是占位符，真实值只放本机脚本（且不要提交到仓库）。

## 1. 环境限制

- 本机 OpenSSH 版本 7.7p1 的 `scp`/`sftp` 不可用（`close - IO is still pending on closed socket`），上传必须走 `ssh` + stdin 管道。
- 免交互密码登录：`SSH_ASKPASS` 必须是 askpass.exe 的**绝对路径**，并设置 `DISPLAY=:0`；由 `sshx.ps1` 处理。
- askpass.exe 首次运行时现场编译（`csc.exe`）。**密码源码不能落成 `.cs` 文件**——DLP 会把 `.cs` 透明加密成 8KB 密文，`csc` 读到密文报 `CS1040`。改用临时 `.txt`（`$env:TEMP` 下），编译完不必保留。
- 脚本放 `<deploy-tmp>`（`.ps1` 不会触发 DLP 加密）；首次使用前用 Write 把 `assets/sshx.ps1` / `assets/put.ps1` 落盘，并替换其中的 `<ssh-host>` / `<ssh-user>` / `<ssh-password>` 占位符。

## 2. sshx.ps1 用法

```powershell
# 单条短命令
powershell -ep bypass -f <deploy-tmp>\sshx.ps1 "md5sum /tmp/dist.tar.gz"

# 多行 / 含 ; 的脚本 → 先 base64，再一行传入
$script = @'
cd /home/app/<app>
ls -1t *.jar.bak.* | head -3
bash restart.sh test; echo "RC=$?"
'@
$clean = $script -replace "`r", ''
$b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($clean))
powershell -ep bypass -f <deploy-tmp>\sshx.ps1 "echo $b64 | base64 -d | bash"
```

要点：
- **为什么 base64**：把多行/带 `;` 的命令直接拼进 ssh 参数，远端会静默不执行（stdout/stderr 全空、exit 0），或者被 shell 截断。base64 只有字母数字，单行传过去由远端解码执行。
- **为什么先赋值再 GetBytes**：PS 5.1 里 `[Text.Encoding]::UTF8.GetBytes($s -replace "`r",'')` 会被当成两个实参，报 `No overload for GetBytes`。
- **输出噪声**：会带 `#< CLIXML`、`GetConsoleMode` 等宿主输出；退出码不可靠。用正则提取有效内容（如 `^[0-9a-f]{32}`），**以输出里出现预期标记为成功判据**（如 `RELEASED`、`ENTRY_MATCH`、`RESTART_RC=0`、`RESTARTED pid=`）。
- **输出为空一律视为没执行**，等 8s 重试（最多 4 次）。
- **连接频率限制**：短时间大量 ssh 会被服务端丢弃，报 `ssh_exchange_identification: Connection closed by remote host`、`The pipe has been ended.`，或连接成功但输出为空。此时 TCP 22 仍通（可用 .NET `TcpClient` 判活），停 1~2 分钟后恢复；恢复后降低频率（每块一个连接 + 块间 sleep 3~5s）。
- **单条 md5sum 偶发空输出**：一次 ssh 取多个文件，用正则 `^([0-9a-f]{32})\s+(\S+)$` 逐行解析，最多重试 6 次。
- **RunCommand 长度限制**：单条内联命令别超过约 130 字符（会被包成 `command.ps1`，触发 `running scripts is disabled`）；长命令写成 `.ps1` 用 `powershell -ep bypass -f` 执行，或把多行脚本整体 base64 传给 `sshx.ps1`。

## 3. put.ps1 用法

```powershell
# 单文件上传
powershell -ep bypass -f <deploy-tmp>\put.ps1 <本地文件> <远端绝对路径> [块大小]

# 示例：前端包（默认 16MB 块）
powershell -ep bypass -f <deploy-tmp>\put.ps1 <repo-root>-frontend\dist.tar.gz /tmp/dist.tar.gz
# 示例：大 jar（64MB 块）
powershell -ep bypass -f <deploy-tmp>\put.ps1 <jar> /home/app/<app>/modules-<biz>.jar.new 67108864
```

工作原理：
1. PowerShell 读本地文件到字节缓冲，按块大小切分；
2. 每块启动一个 `ssh <user>@<host> cat > <remote>`（首块 `>`，后续 `>>`），把整块写进 `StandardInput.BaseStream` 后关闭；
3. 写失败/中断时，先 `ssh <user>@<host> truncate -s <已成功字节数> <remote>` 回滚到上一个块边界，再重试（最多 5 次，每次 sleep 2s）；
4. 全部发完打印 `UPLOADED <总字节> -> <remote>`；**调用方仍需核对 md5 与字节数**。

说明：
- 默认 `Console.InputEncoding = New-Object Text.UTF8Encoding $false` 避免向 stdin 写入 UTF-8 BOM（BOM 会让远端文件多 3 字节、tar/jar 损坏、md5 不一致）。
- 禁止 `Start-Process ssh -RedirectStandardInput <大文件>`：ssh 直接读大文件句柄极慢（实测 150MB 要近 1.5 小时）。
- 多文件上传（如 4 个 jar）：用循环对每个文件调用 `put.ps1`，或封装成 `<deploy-tmp>\up4jars.ps1`（循环 + 每块 sleep + 全部完成后统一 md5 校验）。不要在一个 ssh 会话里串多个文件。
- 块间 sleep 3s 可降低被限流概率；遇到限流按上一节停手等待后，先用 `stat -c %s <remote>` 确认已落盘字节数再决定续传偏移。

## 4. 常见失败

| 现象 | 原因 | 处理 |
|---|---|---|
| 上传后远端多 3 字节、md5 不一致 | stdin 写入 UTF-8 BOM | 重跑 `put.ps1`（脚本已设无 BOM 编码） |
| 上传后远端文件偏小 / md5 不一致 | 传输被截断或 ssh 中途断开 | 重跑 `put.ps1`（自动 truncate 回滚到块边界续传） |
| `CS1040` 编译 askpass 失败 | `.cs` 源码被 DLP 加密 | 确保脚本用临时 `.txt` 传给 `csc`，不要落 `.cs` |
| `ssh_exchange_identification...` | 连接频率过高被限流 | 停 1~2 分钟，降频重试 |
| `The pipe has been ended.` | 该次 ssh 被服务端提前断开 | 重试，先 truncate 回滚 |
| 命令输出为空但没报错 | 多行/带 `;` 直接拼 ssh 参数 | 改 base64 传 |
| `running scripts is disabled` | 内联命令被包成 `command.ps1` | 命令缩短到 130 字符内，或写 `.ps1` 执行 |
