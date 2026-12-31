# 只发单个业务模块（测试环境）

以业务模块 `modules-<biz>`（示例：lpb，jar `modules-lpb.jar`，端口 9202）为例：只打一个包、只重启该进程，gateway / auth / system 进程不动。
占位符见 SKILL.md「环境占位符」表。

> **不适用**：改动涉及 `bootstrap.yml`、网关路由或公共模块时，单发不够，改用 `backend-full-deploy.md` 全量发。

## 1. 打包（只编该模块）

```powershell
cd <repo-root>
$env:JAVA_HOME = '<jdk21-home>'   # 默认可能是 JDK8，必须切
& '<maven-cmd>' -pl modules/modules-<biz> -am -DskipTests clean package
```

`-am` 会把依赖的公共模块一起编。确认产物时间戳是本次构建：

```powershell
Get-Item '<repo-root>\modules\modules-<biz>\target\modules-<biz>.jar' | Select-Object FullName, Length, LastWriteTime
```

## 2. 上传

```powershell
$JAR = '<repo-root>\modules\modules-<biz>\target\modules-<biz>.jar'
powershell -ep bypass -f <deploy-tmp>\put.ps1 $JAR <app-dir>/modules-<biz>.jar.new
```

每块打印 `sent <已发>/<总>`，最后 `UPLOADED <字节数> -> <远端路径>`；断流自动从块边界重传。

## 3. 校验 md5（不一致就重传）

```powershell
(Get-FileHash $JAR -Algorithm MD5).Hash.ToLower()
powershell -ep bypass -f <deploy-tmp>\sshx.ps1 "md5sum <app-dir>/modules-<biz>.jar.new"
stat -c %s <app-dir>/modules-<biz>.jar.new   # 字节数也应一致
```

`sshx.ps1` 输出带 `#< CLIXML` / `GetConsoleMode` 噪声，取 `^[0-9a-f]{32}` 行；ssh 退出码不可靠，**只认 md5 和字节数**；单次 `md5sum` 可能返回空，最多重试 6 次（或一次取多个文件用正则解析）。

## 4. 备份 + 替换 + 只重启该服务

> 若目标是「全部重新拉起」，先确认服务器脚本存在（`ls <app-dir>/*.sh`，缺就上传），再 `bash <app-dir>/restart.sh test`（base64 传，别直接拼 `;`）。本流程只发单模块，不碰其它三个进程。

```bash
cd <app-dir>
export NACOS_SERVER_ADDR=127.0.0.1:8848
export SENTINEL_DASHBOARD=127.0.0.1:8718
JAR=modules-<biz>.jar; PORT=9202; NAME=<biz>
[ -f $JAR.new ] || { echo "MISSING $JAR.new"; exit 1; }
TS=$(date +%Y%m%d_%H%M%S)
ln -f $JAR $JAR.bak.$TS
mv -f $JAR.new $JAR
ls -l $JAR
for i in 2 1; do [ -f logs/$NAME.log.$i ] && mv -f logs/$NAME.log.$i logs/$NAME.log.$((i+1)); done
[ -f logs/$NAME.log ] && mv -f logs/$NAME.log logs/$NAME.log.1
pgrep -f -- "-jar $JAR" | xargs -r kill
for i in $(seq 1 10); do pgrep -f -- "-jar $JAR" >/dev/null || break; sleep 1; done
pgrep -f -- "-jar $JAR" | xargs -r kill -9
setsid "$(command -v java)" -Xms512m -Xmx1024m -Dfile.encoding=UTF-8 -jar "$JAR" --spring.profiles.active=test --spring.kafka.consumer.group-id=<biz>-test </dev/null >logs/$NAME.log 2>&1 &
for i in $(seq 1 180); do (echo >/dev/tcp/127.0.0.1/$PORT) 2>/dev/null && break; sleep 1; done
(echo >/dev/tcp/127.0.0.1/$PORT) 2>/dev/null || { echo "PORT $PORT NOT UP"; tail -n 50 logs/$NAME.log; exit 1; }
echo "SERVICE RESTARTED pid=$(pgrep -f -- "-jar $JAR" | head -1)"
ls -1t $JAR.bak.* 2>/dev/null | tail -n +4 | xargs -r rm -f
```

要点：
- `export` 必须写在 `setsid` 之前，否则连公网 Nacos（服务器本机不可达）。
- 进程匹配用 `-jar $JAR`（不会匹配到正在执行的 shell，也不会误伤 `modules-system.jar`）。
- 业务专属参数（如 `--spring.kafka.consumer.group-id=<biz>-test`）不能丢：消费端默认取 `${spring.kafka.consumer.group-id:default-group}`，丢了会退回 `default-group` 与其他环境抢消息。不确定就照抄现网参数：`tr '\0' '\n' < /proc/$(pgrep -f -- "-jar modules-<biz>.jar" | head -1)/cmdline`。
- 日志滚动与 `start.sh` 一致（最多 3 份）。
- gateway 通过 `lb://<biz>` 走 Nacos 服务发现，**该服务重启后无需重启 gateway**。

## 5. 健康检查

```bash
cd <app-dir>
pgrep -af -- "-jar modules-<biz>.jar"
curl -s -o /dev/null -w "%{http_code}\n" --max-time 5 http://127.0.0.1:9202/
grep -n "Started .*Application" logs/<biz>.log | tail -1
grep -n "Application run failed" logs/<biz>.log || echo "NO STARTUP FAILURE"
```

判据：`200` + 日志有本次 `Started ...Application`（一般约 50s）+ 无 `Application run failed`。

同时确认另外三个服务没被动过（PID 应与发版前一致）：

```bash
pgrep -af -- "-jar (gateway|auth|modules-system)\.jar"
```

## 6. 回滚

照抄步骤 4 的脚本，只改替换那一步：先 `ls -1t modules-<biz>.jar.bak.* | head -3` 挑时间戳，把 `mv -f $JAR.new $JAR` 换成：

```bash
cp -f modules-<biz>.jar.bak.<时间戳> modules-<biz>.jar
```

其余（两个 `export`、日志滚动、kill 旧进程、`setsid` 参数含业务专属参数、端口轮询、保留 3 份 bak）完全照抄步骤 4，**不能因为回滚就省掉专属参数或环境变量**。

## 7. 失败对照（单服务）

| 报错 | 含义 | 处理 |
|---|---|---|
| `IllegalArgumentException: endpoint must not be null` | Nacos 配置未加载，`minio.endpoint` 为 null | 确认 `--spring.profiles.active=test`，启动带了 `NACOS_SERVER_ADDR=127.0.0.1:8848` |
| `NullPointerException: RedisProperties.getTimeout() is null` | redis 配置未加载 | 同上；确认该 namespace 下有配置 |
| `Server check fail, please check server <nacos-host>, port 9848 is available` | 还在连公网 IP | 启动前 `export NACOS_SERVER_ADDR=127.0.0.1:8848` |
| 180s 端口没起 | 启动失败或内存不足 | `tail -n 100 logs/<biz>.log`；`free -m` |
| 上传后 md5 不一致 / 多 3 字节 | 传输截断或 stdin 写了 UTF-8 BOM | 重跑 `put.ps1`（自带重试与 BOM 修复） |
| 接口 404 但服务正常 | gateway 路由/服务发现未刷新 | 等 Nacos 心跳（约 15s）后重试；必要时只重启 gateway |
| 改动涉及 `bootstrap.yml` / 网关路由 / 公共模块 | 单发不够 | 改用全量发版 |
