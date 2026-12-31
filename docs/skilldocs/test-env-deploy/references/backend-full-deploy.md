# 后端全量发版（测试环境）

覆盖 gateway / auth / modules-system / modules-<biz> 四个 jar 的打包、上传、校验、备份、替换、重启、健康检查与回滚。
占位符含义见 SKILL.md 的「环境占位符」表；真实凭据不写入文档。

## 0. 环境事实（先确认）

- 目标机 `<ssh-user>@<ssh-host>`，账号密码登录；免交互 ssh 用 `assets/sshx.ps1`（见 `windows-ssh-upload.md`）。
- 仓库根 `<repo-root>`；Maven `<maven-cmd>`（无 mvnw）；本机打包切 JDK 21 `<jdk21-home>`。
- jar、启停脚本在 `<app-dir>`；日志 `<app-dir>/logs/{gateway,auth,system,<biz>}.log`。
- 进程由 `<app-dir>/start.sh` 用 `setsid ... &` 拉起（PPID=1），`stop.sh` 停止；**不是 systemd**。旧单元 `<app>@*.service` 可能停留在 `inactive/dead`，且 `ExecStart` 写死 Nacos 地址——**不要用 `deploy*.bat` / `systemctl restart`**。
- `start.sh` 会按次滚动日志（`xxx.log → xxx.log.1`，最多 3 份），启动前先 `tail -n 100` 抓现场。
- `<app-dir>/{start,stop,restart}.sh` **可能不存在**：发版前先 `ls <app-dir>/*.sh`，缺就从仓库 `{start,stop,restart}.sh` 上传：CRLF→LF 规范化 → base64 → 远端 `base64 -d > 文件` → `chmod +x`，并核对 md5 与字节数。
- 服务器上的中间件（Nacos/Redis/MinIO/MySQL RDS/业务分析库/Kafka）地址与口令从 Nacos 配置与密码库获取；**不在文档/仓库里写明文**。

### 服务与产物

| 服务 | Maven 模块 | jar | 端口 |
|---|---|---|---|
| gateway | `gateway` | gateway.jar | 8080 |
| auth | `auth` | auth.jar | 9200 |
| system | `modules/modules-system` | modules-system.jar | 9201 |
| <biz> | `modules/modules-<biz>` | modules-<biz>.jar | 9202 |

产物名等于 artifactId（`finalName=${project.artifactId}`）。

## 1. 打包

在 `<repo-root>` 执行（4 个服务一次编完）：

```powershell
$env:JAVA_HOME = '<jdk21-home>'
cd <repo-root>
& '<maven-cmd>' -pl gateway,auth,modules/modules-system,modules/modules-<biz> -am -DskipTests clean package
```

只发一个服务时把 `-pl` 换成对应模块；只发业务模块用 `single-service-deploy.md`。

## 2. 上传

优先用一次上传多个 jar 的封装脚本（循环调用 `put.ps1`，自带 size/md5 校验）；单文件用 `put.ps1`：

```powershell
powershell -ep bypass -f <deploy-tmp>\put.ps1 <本地jar> <app-dir>/<jar>.new 67108864
```

- 按 64MB 分块依次上传到 `<app-dir>/<jar>.new`；每块新开一个 ssh、块间 sleep 3s；失败先 `truncate -s <块边界>` 再 `cat >>`。
- 4 个 jar 合计约几百 MB，正常约 10~15 分钟；中途断流自动从块边界续传。
- 禁止 `scp`/`sftp`、禁止 `Start-Process ssh -RedirectStandardInput`。

## 3. 校验 md5（全部通过才继续）

```powershell
cd <repo-root>
$T = '<repo-root>'
$jars = @{
  gateway = "$T\gateway\target\gateway.jar"
  auth = "$T\auth\target\auth.jar"
  'modules-system' = "$T\modules\modules-system\target\modules-system.jar"
  'modules-<biz>' = "$T\modules\modules-<biz>\target\modules-<biz>.jar"
}
foreach ($k in $jars.Keys) {
  $local = (Get-FileHash $jars[$k] -Algorithm MD5).Hash.ToLower()
  $remote = powershell -ep bypass -f <deploy-tmp>\sshx.ps1 "md5sum <app-dir>/$k.jar.new"
  $remote = ($remote | Select-String '^[0-9a-f]{32}').Matches.Value
  "{0}  local={1} remote={2} {3}" -f $k, $local, $remote, $(if ($local -eq $remote) { 'OK' } else { 'MISMATCH' })
}
```

- `sshx.ps1` 输出会夹带 `#< CLIXML` / `GetConsoleMode` 等噪声，只取 `^[0-9a-f]{32}` 那行；**只认 md5，不看 ssh 退出码**。
- 单条 `md5sum` 偶发空输出：改用「一次 ssh 取多个文件 + 正则 `^([0-9a-f]{32})\s+(\S+)$` 解析 + 最多 6 次重试」。
- 同时核对远端字节数 = 本地长度：`stat -c %s <app-dir>/<jar>.new`。

## 4. 备份 + 替换 + 重启

整段用 base64 传给 bash（见 SKILL.md 硬规则 8）：

```bash
cd <app-dir>
for j in gateway auth modules-system modules-<biz>; do
  [ -f $j.jar.new ] || { echo "MISSING $j.jar.new"; exit 1; }
done
TS=$(date +%Y%m%d_%H%M%S)
for j in gateway auth modules-system modules-<biz>; do
  ln -f $j.jar $j.jar.bak.$TS
  mv -f $j.jar.new $j.jar
  ls -l $j.jar
done
for j in gateway auth modules-system modules-<biz>; do
  ls -1t $j.jar.bak.* 2>/dev/null | tail -n +4 | xargs -r rm -f   # 每个 jar 只留最近 3 份
done
ls <app-dir>/*.sh || { echo NO_SCRIPTS; exit 1; }   # 缺脚本先按「环境事实」上传
bash restart.sh test
echo "RESTART_RC=$?"
```

- `restart.sh` = `stop.sh` 停全部 + `start.sh test` 起全部并等端口（每个最多 180s，超时打印日志尾部 20 行），退出码非 0 即失败。
- **输出里没有 `RESTART_RC=0` 就当没执行**，重试。
- 脚本缺失时输出 `bash: restart.sh: No such file or directory` + `RESTART_RC=127`，此时进程还是旧的（`ps -eo pid,etime,args` 里 etime 仍是上一天），务必先补脚本再重跑。
- `start.sh` 若为业务模块固定带 JVM/消费组参数（如 `--spring.kafka.consumer.group-id=<biz>-$PROFILE`），全量重启不会退回默认组；手工启动要照抄 `single-service-deploy.md`。

## 5. 健康检查

```bash
cd <app-dir>
ps -eo pid,etime,args | grep -E "java .*-jar (gateway|auth|modules-system|modules-<biz>)\.jar" | grep -v grep
for p in 8080 9200 9201 9202; do printf '%s=' $p; curl -s -o /dev/null -w '%{http_code}\n' --max-time 5 http://127.0.0.1:$p/; done
grep -h "Started .*Application" logs/*.log | tail -4
grep -l "Application run failed" logs/*.log 2>/dev/null || echo NO_FAIL
ls -l logs/*.log
```

判据：
- 4 个 java 进程，`etime` 是刚启动的分钟数、PID 与发版前不同；
- 4 个端口都返回 `200`（四个服务根路径都是 200，不是 404）；
- 4 条本次时间戳的 `Started xxxApplication`；
- `NO_FAIL`。

有异常 `tail -n 100 logs/<svc>.log`；整段输出为空说明 ssh 没执行，重跑即可（不必重建 jar）。

## 6. 单服务重启（手写参考）

流程与 `single-service-deploy.md` 步骤 4 完全一致，只是把 `JAR` / `PORT` / `NAME` 换成目标服务（gateway:8080、auth:9200、system:9201），并**去掉业务模块专属参数**。业务模块请直接用 `single-service-deploy.md`。

要点：
- `export NACOS_SERVER_ADDR=127.0.0.1:8848`、`export SENTINEL_DASHBOARD=127.0.0.1:8718` 必须在 `setsid` 之前；
- 进程匹配用 `-jar $JAR`（不要用更宽的 `java.*$JAR`），避免误杀；
- 启动参数以现网为准：`tr '\0' '\n' < /proc/$(pgrep -f -- "-jar modules-<biz>.jar" | head -1)/cmdline`。

## 7. 回滚

```bash
cd <app-dir>
ls -1t *.jar.bak.* | head -8          # 同一批次 4 个 jar 共用一个时间戳
TS=<时间戳>
for j in gateway auth modules-system modules-<biz>; do cp -f $j.jar.bak.$TS $j.jar; done
bash restart.sh test
```

同一批次的 4 个 jar 是一起备份的，回滚要 4 个一起还原，不能只还原出问题的那个（否则新旧混跑）。

## 8. 脚本存放约定

- `assets/sshx.ps1`、`assets/put.ps1` 首次使用前用 Write 落盘到 `<deploy-tmp>`（`.ps1` 不会触发 DLP 加密），之后命令直接引用。
- 服务器脚本改动后必须同步回仓库（`<repo-root>/{start,stop,restart}.sh`），否则 profile 参数逻辑会被改回旧值。
- 用本机 RunCommand 跑时，单行命令别超过约 130 字符（会被包成 `command.ps1`，触发 `running scripts is disabled`）；长脚本写成 `.ps1` 再 `powershell -ep bypass -f`，或作为多行字符串传给 `sshx.ps1`。
