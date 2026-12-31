---
name: generic-test-server-deploy
description: Deploy, restart, roll back and troubleshoot single-server test environments with SSH, jar services, Docker middleware and Nginx static sites. Use when releasing or recovering a test server. Not for Kubernetes or production.
---

# 通用测试服务器部署

适用于「单台 Linux 测试机 + Docker 中间件 + 多个 Java jar + Nginx 静态前端」的部署、重启、回滚与排障；也可作为新测试服务器搭建参照。
本文只给流程与判定标准，环境具体值先填到 `references/server-inventory-template.md`，再按 `references/remote-scripts.md` 执行远端脚本。

> 安全要求：skill 文档与脚本中不得写入真实 IP 白名单之外的口令、密钥或连接串明文口令；口令放在环境变量、密钥文件或部署平台的凭据库中，脚本只读取环境变量。

## 0. 先确认环境事实

动手前把以下事实记入环境清单（模板见 `references/server-inventory-template.md`），不要靠记忆或猜：

- **目标机与登录方式**：`<user>@<host>`、SSH 端口、登录凭据来源（密钥或环境变量 `SSH_PASS`）。
- **部署目录与脚本**：应用目录（如 `/opt/app/<name>`）、`start.sh / stop.sh / restart.sh`、日志目录与每个服务的日志文件。
- **进程托管方式**：由 `setsid ... &` 或启动脚本拉起，还是 systemd；两者命令不通用，切换前先确认。
- **服务清单**：每个 jar 的文件名、端口、健康检查路径、启动参数（profile、注册中心地址、消息组等）。
- **前端托管**：Nginx 是宿主机进程还是容器；静态目录是直接挂载还是 bind mount 指定 inode。
- **中间件**：哪些在 Docker 中、哪些是外置托管（如 RDS / 云 Kafka），哪些服务依赖它们。
- **构建工具链**：Maven、npm、JDK 的绝对路径与版本。
- **脚本可用性**：发版前在远端 `ls` 确认脚本存在，缺失就从仓库模板上传并做 LF 规范化与 `chmod +x`。

## 1. 硬规则（踩坑总结，不要绕过）

1. **地址环境变量化**：注册中心、配置中心、监控面板等地址默认值可能是公网地址，服务器本机访问公网地址常常不通。启动脚本应显式 `export` 为本机或内网地址（如 `NACOS_SERVER_ADDR=127.0.0.1:8848`），手工 `java -jar` 时也必须带，不要删除启动脚本中的 export。
2. **环境用 profile 隔离**：测试环境统一用 `test` profile；与环境无关的公共配置在 Nacos/配置中心按 namespace 隔离，不要手工拼 `--spring.cloud.nacos.*.server-addr` 覆盖。
3. **不用遗留部署脚本 / 旧 systemd 单元**：旧脚本可能硬编码公网地址或已停用；统一走应用目录下的正式起停脚本。
4. **上传先写 `.new` + 校验和 + 统一替换**：先传 `<jar>.new`，比对本地与远端 MD5/字节数，任一不一致立即停止；禁止用 `scp`/`sftp`（老版本 Win32-OpenSSH 可能不可用），也避免用 `Start-Process ssh -RedirectStandardInput`（二进制会被转码）。走 `scripts/put.ps1` 的 ssh stdin 二进制管道。
5. **多行 / 带引号 / 带 `;` 的远端脚本必须 base64 传**：`echo <b64> | base64 -d | bash`。直接拼参数可能静默不执行（空输出、exit 0）。只有输出含预期标记（如 `RESTART_RC=0`、`RELEASED`、`ENTRY_MATCH`、`SERVICE RESTARTED`）才算成功。
6. **SSH 连接频率是硬约束**：短时大量连接会被限流（`ssh_exchange_identification`、`The pipe has been ended.`、空输出）。停手 1~2 分钟，`Test-NetConnection <host> -Port 22` 确认恢复后，每块一个连接、间隔 3~5 秒重试。
7. **备份用硬链接，同批共用时间戳**：`ln -f <jar> <jar>.bak.<TS>`，每批共用同一 TS，只保留 3 份；回滚时同批服务一起还原，避免版本错配。
8. **前端原地覆盖**：当 Nginx 静态目录以 bind mount 挂载时，不要对目录整体 `mv`/`rm -rf`（挂载绑定的是原 inode）；覆盖前先删旧 `assets/`、`index.html` 与旧根级 `.gz` 压缩缓存，再 `cp -a` 新产物进去；保留非构建产物文件（下载模板、文档目录等）。
9. **本机打包与 DLP**：若公司 DLP 会对系统 `tar.exe` 生成的归档透明加密，改用 `scripts/maketar.ps1` 自建 tar.gz，并在脚本输出确认 `CIPHER=0`；前端构建遇到内存不足时，构建前设置 `NODE_OPTIONS=--max-old-space-size=8192`，压缩固定使用 terser + esnext 与 `maxWorkers:0`（按项目构建配置）。
10. **脚本缺失就补**：远端缺 `start/stop/restart.sh` 时从仓库模板上传，统一 CRLF→LF 后 `chmod +x`。
11. **长命令限制**：若客户端把过长单行命令包成 `command.ps1` 触发执行策略限制，改写成独立 `.ps1` 用 `powershell -ep bypass -f` 执行，单行命令控制在约 130 字符内；远端脚本一律 base64。
12. **判据看内容不看退出码**：SSH 限流或脚本未执行时也可能返回 0；md5、健康检查、重启结果只认输出中的目标标记或具体数值。

## 2. 发版流程

### A. 后端全量发布（全部 jar）

1. **打包**：在项目根目录带 JDK 21（或项目要求版本）执行 Maven 聚合构建，如 `mvn -pl <模块列表> -am -DskipTests clean package`；确认每个目标模块产出的 jar 名称与远端一致。
2. **上传**：对每个 jar 调用 `scripts/put.ps1` 上传到 `<部署目录>/<jar>.new`（默认 64MB 分块，断流按块重试；单个几百 MB 的 jar 可能耗时 10 分钟级）。大文件分批上传，批间留间隔避免触发 SSH 限流。
3. **校验**：本地 `Get-FileHash -Algorithm MD5` 与远端 `md5sum` 逐项比对，只取 `^[0-9a-f]{32}`；单次空输出最多重试 6 次；核对字节数。**任一不一致不得替换**。
4. **备份 + 替换 + 重启**：执行 `references/remote-scripts.md` 的「后端全量发布脚本」：检查全部 `.new` 存在且非空 → `ln -f` 硬链接备份（同批 TS）→ `mv -f` 原子替换 → 每 jar 只留 3 份备份 → `bash restart.sh test` → 输出 `RESTART_RC=0`。
5. **健康检查**：按下文第 3 节逐项验证；全量发布必须看到 N 个新 PID、N 个 HTTP 200、N 条新的 `Started ...Application`、且无 `Application run failed`。

### B. 只发单个服务（增量发布）

仅当改动不涉及网关路由、`bootstrap.yml`、公共基础模块或注册中心配置时使用。

1. 打包该模块及其依赖（`-pl <module> -am`），上传到 `<jar>.new` 并校验 MD5/字节数。
2. 执行 `references/remote-scripts.md` 的「单服务重启脚本」：备份 → 替换 → 日志轮转保留 3 份 → 只 kill 本服务 `-jar <name>.jar` → 用 `setsid` 以 `test` profile 拉起（带项目要求的额外参数，如 Kafka group-id）→ 轮询本服务端口最多 180 秒 → 输出 `SERVICE RESTARTED`。
3. 验证本服务端口 200、`Started <App>`、无启动失败，并确认其他服务 PID 未变。
4. 若网关通过注册中心服务发现（`lb://<service>`）转发，则无需重启网关；涉及公共模块或路由改动时改走全量发布。

### C. 前端静态资源发布

1. **构建**：在项目前端目录设置内存参数后执行生产构建（如 `npm run build:prod`），确认 `dist` 产物生成。
2. **打包**：`scripts/maketar.ps1 -Dist <dist> -Out <dist.tar.gz>`，确认输出 `CIPHER=0` 并记录 `FILECOUNT / OUT_SIZE / MD5`。
3. **上传**：`scripts/put.ps1` 上传到远端 `/tmp/<name>.tar.gz`，比对 MD5。
4. **发布**：执行 `references/remote-scripts.md` 的「前端发布脚本」：
   `tar -tzf` 验包 → 解压到临时新目录 `html_new` → 从新目录确定入口 JS（`EXPECT=static/js/index-<hash>.js` 或项目实际入口）→ 备份当前站点为 `html.bak.<TS>.tar.gz` → 删除 `html/assets`、`html/index.html` 与旧根级 `.gz` → `cp -a html_new/. html/` → 清理旧备份只留 3 份 → `docker exec nginx nginx -s reload`（或宿主机 reload）→ 远端 `curl` 页面并与 `EXPECT` 比对输出 `ENTRY_MATCH` → 输出 `RELEASED <TS>`。
5. **验证**：`curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1/` 应为 200；`nginx -t` 通过；`ls -l` 确认需保留的非构建文件仍在。

## 3. 通用健康检查

```bash
DEPLOY_DIR=<部署目录>
cd "$DEPLOY_DIR"
ps -eo pid,etime,args | grep -E "java .*-jar (<jar1>|<jar2>)\.jar" | grep -v grep
for p in <port1> <port2>; do
  printf '%s=' "$p"
  curl -s -o /dev/null -w '%{http_code}\n' --max-time 5 "http://127.0.0.1:$p/"
done
grep -h "Started .*Application" logs/*.log | tail -4
grep -l "Application run failed" logs/*.log 2>/dev/null || echo NO_FAIL
```

判定标准：每个服务 1 个新 PID、每个端口返回 200、每个服务有新的 `Started` 日志、输出 `NO_FAIL`。若输出为空视为脚本未执行，重跑即可，不必重新打包。

## 4. 回滚

- **后端全量**：`ls -1t <jar>.jar.bak.* | head -8` 找出同批 TS，全部服务一起 `cp -f <jar>.jar.bak.<TS> <jar>.jar`，再 `bash restart.sh test`，按第 3 节复验。
- **单服务**：把替换步骤换成 `cp -f <jar>.jar.bak.<TS> <jar>.jar`，其余（export、日志轮转、kill、`setsid` 参数、端口轮询）与正常重启一致。
- **前端**：`cd <nginx 目录>` → `ls -1t html.bak.*.tar.gz | head -3` → `rm -rf html/assets html/index.html` → `tar -xzf html.bak.<TS>.tar.gz -C ./` → reload Nginx；不要整目录删除重建。

## 5. 排查与参考

- 启动失败、白屏、上传异常、SSH 限流、DLP 加密等对照表见 `references/troubleshooting.md`。
- 环境清单模板见 `references/server-inventory-template.md`；首次对一台新服务器发版前先填完。
- 远端 bash 模板见 `references/remote-scripts.md`，脚本用前替换 `<...>` 占位符并 base64 传输。
- 工具脚本：`scripts/sshx.ps1`（免交互 SSH，自动编译 askpass）、`scripts/put.ps1`（SSH stdin 分块上传 + 校验）、`scripts/maketar.ps1`（纯 PowerShell 生成 tar.gz 并自检密文）。

### 已知限制

- 单条 `md5sum` 偶发空输出：多文件一次获取并用正则 `^([0-9a-f]{32})\s+(\S+)$` 解析。
- 健康检查命令的输出若为空，先确认连接是否被限流，再重跑命令。
- 本流程面向单机测试环境；多副本、蓝绿/滚动发布、Kubernetes 与生产环境不适用。
