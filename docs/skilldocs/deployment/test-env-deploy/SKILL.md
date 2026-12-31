---
name: test-env-deploy
description: 测试环境一键发版通用蓝图：后端 jar（全量或只发单个业务模块）与前端静态资源（nginx）。覆盖本机打包、ssh stdin 分块上传、md5 校验、硬链接备份、替换、重启、健康检查、回滚，以及启动失败排查。适用于 Windows 本机构建 + Linux 测试服务器（启动脚本 setsid 拉起、非 systemd）的场景。不用于生产发布、不用于业务功能开发。
---

# 测试环境发版（通用蓝图）

按产物类型选一条路径：
- 全部后端服务 → 本文「后端全量发版」+ `references/backend-full-deploy.md`
- 只改了单个业务模块 → `references/single-service-deploy.md`
- 只改了前端 → `references/frontend-deploy.md`
- 免交互 ssh / 分块上传脚本 → `references/windows-ssh-upload.md` + `assets/{sshx,put}.ps1`
- 启动失败 / 回滚 → `references/startup-troubleshooting.md`

## 环境占位符

真实值从部署环境/密钥库获取，**不要写入本 skill、代码仓库或提交记录**。首次使用前先确认：

| 占位符 | 含义 | 示例 |
|---|---|---|
| `<ssh-host>` / `<ssh-user>` / `<ssh-password>` | 测试服务器地址与账号 | `<host>` / `root` / `<pwd>` |
| `<app-dir>` | 服务器上的部署根目录（jar、start.sh、logs） | `/home/app/<app>` |
| `<repo-root>` | 本机后端仓库根 | `C:\work\<app>-backend` |
| `<jdk21-home>` | 本机打包用 JDK 21（不能用默认 JDK 8） | IntelliJ 自带 `jbr` |
| `<maven-cmd>` | mvn 可执行文件 | `...\apache-maven-3.6.3\bin\mvn.cmd` |
| `<npm-cmd>` | 本机 npm | `...\nodejs\npm.cmd` |
| `<deploy-tmp>` | 本机临时脚本目录（避免 DLP 加密的 `.ps1` 存放处） | `.trae\tmp` |
| `<nacos-host>` | Nacos/Sentinel 地址（默认公网，服务器本机需改 `127.0.0.1`） | `<host>:8848` |

部署目录约定：`<app-dir>/<service>.jar`、`<app-dir>/logs/<service>.log`、`<app-dir>/{start,stop,restart}.sh`；进程由 `setsid ... &` 拉起（PPID=1），**不是 systemd**。服务端口参考：gateway 8080 / auth 9200 / system 9201 / 业务模块 9202。

## 通用硬规则

1. **服务器启动必须走 `test` profile，且 `NACOS_SERVER_ADDR=127.0.0.1:8848`、`SENTINEL_DASHBOARD=127.0.0.1:8718` 两个环境变量必须在 `setsid`/`java` 之前 export**。`bootstrap.yml` 默认指向公网地址，服务器本机访问公网 IP 不通（无回环），少了这两个变量会报 `Server check fail ... port 9848` 或 `minio.endpoint is null`。手工 `java -jar` 时必须带。
2. **不要用 systemd / `deploy*.bat` / `systemctl restart`**：旧单元文件 `ExecStart` 硬编码了 Nacos 地址，会绕过新的 `bootstrap.yml`。
3. **发版前先确认服务器脚本存在**：`ls <app-dir>/*.sh`。若 `start/stop/restart.sh` 缺失（`bash restart.sh test` 返回 `No such file or directory`、rc=127，进程还是旧的），从仓库上传脚本：CRLF→LF 规范化 → base64 → 远端 `base64 -d > 文件` → `chmod +x`，并核对 md5。
4. **上传只用分块 ssh stdin 管道（`put.ps1` / 多文件封装脚本）**：64MB（前端 16MB）分块、每块新开一个 ssh、块间 sleep 3s、断流先 `truncate -s <块边界>` 再 `cat >>` 重试。**禁止** `scp`/`sftp`（Win32-OpenSSH 7.7 不可用）、**禁止** `Start-Process ssh -RedirectStandardInput <大文件>`（直读文件句柄极慢）。
5. **ssh 连接频率是硬约束**：短时间大量连接会被 MaxStartups/防爆破限流（`ssh_exchange_identification: Connection closed by remote host`、`The pipe has been ended.`、或连接成功但输出为空）。出现后停手等 1~2 分钟，先确认 TCP 22 通路，再降频重试。**输出为空或缺少预期成功标记一律视为没执行，必须重试**。
6. **先校验、再统一替换**：全部产物先上传为 `<jar>.new` 并逐个 md5（及字节数）一致，全部通过才 `mv` 替换并重启。任何一项不一致立即停止。
7. **先备份，用硬链接**：`ln -f <jar> <jar>.bak.<时间戳>`；同一批次共用同一时间戳，只保留最近 3 份；回滚时同批次产物一起还原（不能只还原一个，避免新旧混跑）。
8. **远端多行 / 含 `;` 的脚本必须 base64 传**：`B64=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($script -replace "`r",'')))`，远端 `echo $B64 | base64 -d | bash`。直接拼进 ssh 参数会被静默截断/不执行（无输出、exit 0）。PS 5.1 里先赋值再传 `GetBytes`，否则报重载错误。
9. **只认 md5 与成功标记**：ssh 退出码不可靠、输出夹带 `#< CLIXML` 等噪声，取 `^[0-9a-f]{32}` 行；失败重试上限 6 次（单条 `md5sum` 偶发空输出）。
10. **本机打包用 JDK 21**：默认 `JAVA_HOME` 可能是 JDK 8，Maven 报 `invalid target release: 17`；打包前切到 `<jdk21-home>`。
11. **DLP 环境注意**（Windows 透明加密）：`.cs`/`.pom`/`.html` 等可能被读成密文；脚本源码不落 `.cs`（临时 `.txt` + `csc` 编译）；前端打包禁用 `tar.exe` 改 PowerShell 自建 tar.gz；`.html` 入口 hash 对比在远端做。

## 后端全量发版（概要）

```powershell
# 1) 打包（4 个服务一次编完）
$env:JAVA_HOME = '<jdk21-home>'
cd <repo-root>
& '<maven-cmd>' -pl gateway,auth,modules/modules-system,modules/modules-<biz> -am -DskipTests clean package

# 2) 上传 4 个 jar 到 <app-dir>/<jar>.new（put.ps1 分块，或循环调用）
# 3) 逐个 md5 + 字节数比对，全部一致才继续
# 4) 远端：检查脚本存在 → 硬链接备份 → mv 替换 → 清理旧备份（留 3 份）→ bash restart.sh test → 确认 RESTART_RC=0
# 5) 健康检查：4 个 java 进程、4 个端口 200、4 条本次 Started、无 Application run failed
```

- `restart.sh` = `stop.sh` 停全部 + `start.sh test` 起全部并等端口（每个端口最多 180s），退出码非 0 即失败；`start.sh` 会按次滚动日志（每次 `xxx.log → xxx.log.1`，最多 3 份）。
- 启动前先 `tail -n 100 logs/<svc>.log` 抓现场；发版失败/回滚见 `references/backend-full-deploy.md`。
- 重启前若服务里带业务专属 JVM/消费组参数（如 `--spring.kafka.consumer.group-id=<biz>-test`），全量重启必须保留（`start.sh` 固定带）；手工启动时照抄现网参数。

## 只发单个业务服务（概要）

流程与 `references/single-service-deploy.md` 一致：只编译 `modules/modules-<biz>`（`-pl ... -am`），上传 `<biz>.jar.new` 并 md5 校验；远端**只 kill 匹配 `-jar <biz>.jar` 的进程**（不要用 `stop.sh/restart.sh`，会连带重启其他服务），先备份替换、滚动日志、`setsid java -jar ... --spring.profiles.active=test <业务参数>`、轮询端口最多 180s，并确认其他三个服务的 PID 未变。
**改动涉及 `bootstrap.yml`、网关路由或公共模块时不能只发单服务，改用全量发版。**

## 前端发版（概要，nginx 静态）

1. 打包：`NODE_OPTIONS=--max-old-space-size=8192` + `npm run build:prod`；构建配置必须 `minify:'terser'`、`target:'esnext'`、`terserOptions.maxWorkers:0`（避免 DLP 加密 esbuild 管道与 worker 内存问题）。
2. 打 tar.gz：必须用 PowerShell（受信进程）自建，**禁止 `tar.exe`**；打完后自检 `CIPHER=0`（不能有 `%TSD-He` 密文文件）。
3. 上传到 `/tmp/dist.tar.gz`，md5 一致 → 远端 `tar -tzf` 验包 → 解包到 `html_new` → 校验 `index.html` 存在。
4. 原地覆盖（**不要 `mv`/`rm -rf` 整个 `html` 目录**，bind mount 挂的是 inode）：备份 `html.bak.<TS>.tar.gz` → `rm -rf html/assets` → 删旧 `html/index.html` 与 dist 中不存在的旧 `html/*.gz` → `cp -a html_new/. html/` → `docker exec nginx nginx -s reload`。
5. 验证：curl 首页 200，远端比对 `index.html` 中的 `static/js/index-<hash>.js` 与 curl 返回一致（`ENTRY_MATCH`），确认 `device.xlsx`/`doc/` 等保留文件仍在。
6. 回滚：只还原 `html/assets` + `index.html` 等内部路径后 reload。

细节、完整脚本与常见问题见 `references/frontend-deploy.md`。

## 启动失败对照（速查）

| 报错 / 现象 | 含义 | 处理 |
|---|---|---|
| `IllegalArgumentException: endpoint must not be null` | Nacos 配置未加载，`minio.endpoint` 为 null | 检查 profile 是否 `test`，启动是否 export 了 `NACOS_SERVER_ADDR=127.0.0.1:8848` |
| `NullPointerException: RedisProperties.getTimeout() is null` | 同上，redis 配置未加载 | 同上 |
| `Server check fail, please check server <nacos-host>, port 9848 is available` | 进程连的是公网 Nacos（服务器本机不可达） | 从 `start.sh` 启动或手工 export 两个变量 |
| `[fixed-...] [subscribe] sentinel-gateway` 刷错 | gateway 的 Sentinel 数据源走了公网地址 | 确认 `SENTINEL_DASHBOARD` 与 `bootstrap.yml` 中 sentinel 数据源用了环境变量 |
| `[... ] sub-server-error ... user not found!` | Sentinel 数据源连 Nacos 没带账号密码 | `bootstrap.yml` 的 sentinel nacos 配置保留 username/password/namespace |
| `[...] 已在运行 pid=...，跳过` 但服务实际是坏的 | `start.sh` 只判进程不判健康 | 先 `bash stop.sh` 再 `bash start.sh test` |
| `stop.sh` 后 gateway 几秒内又出现 | 被 systemd 单元保活 | `systemctl list-units '<app>@*' --all` 查单元后 `systemctl stop` |
| 上传后 md5 不一致 / 字节数多 3 字节 | 传输截断，或 stdin 写入 UTF-8 BOM | 重跑 `put.ps1`（自带 truncate 回滚与无 BOM） |
| `bash: restart.sh: No such file or directory` + rc=127 | 服务器缺少脚本 | 从仓库上传 `start/stop/restart.sh` 后再重启 |
| 接口 404 但单服务健康 | 网关路由/服务发现未刷新 | 等 Nacos 心跳（约 15s）后重试；必要时只重启 gateway |
| 前端发布后白屏 / 仍旧 JS | 旧 `html/assets` 残留或旧 `*.gz` 被 `gzip_static` 优先返回 | 覆盖前 `rm -rf html/assets` 并清旧 `.gz`，reload，强刷 |

完整对照与前端问题表见 `references/startup-troubleshooting.md`、`references/frontend-deploy.md`。

## 参考文件

- `references/backend-full-deploy.md`：后端全量发版完整流程（打包、上传、md5 校验、备份替换重启、健康检查、单服务手写要点、回滚）。
- `references/single-service-deploy.md`：只发单业务模块（lpb 示例）的完整流程与脚本。
- `references/frontend-deploy.md`：前端发版完整流程（打包、PowerShell 打 tar、上传、远端覆盖/reload、验证、回滚、常见问题）。
- `references/windows-ssh-upload.md`：Windows 免交互 ssh（SSH_ASKPASS/DISPLAY/askpass）、分块上传、base64 传脚本、限流与噪声处理。
- `references/startup-troubleshooting.md`：启动失败对照表与排障。
- `assets/sshx.ps1`：免交互 ssh 脚本（密码占位符）。
- `assets/put.ps1`：分块上传脚本（密码占位符）。
- `assets/maketar.ps1`：PowerShell 自建 tar.gz（前端）。
