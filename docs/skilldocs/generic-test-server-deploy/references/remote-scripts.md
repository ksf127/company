# 远端脚本模板

以下脚本均在测试服务器上以 root 执行。使用前：

1. 替换 `<...>` 占位符（或在脚本头部统一定义变量）；
2. 本地写好 `.sh` 文件，转成 LF；
3. 用 base64 传输执行，避免引号和换行被吞：

```bash
echo '<script-base64>' | base64 -d | bash
```

> 多行、带引号、带 `;` 的脚本直接当 ssh 参数拼会静默失败（输出为空、exit 0）。只认输出中的成功标记。

---

## 1. 后端全量发布脚本

前置：所有 `<jar>.new` 已上传且 md5 与本地一致。脚本会：检查 `.new` → 硬链接备份（同批 TS）→ `mv -f` 替换 → 只保留 3 份备份 → 调 `restart.sh test` → 输出 `RESTART_RC`。

```bash
set -u
DEPLOY_DIR="<部署目录>"
TS="$(date +%Y%m%d%H%M%S)"
JARS="<gateway.jar> <auth.jar> <modules-system.jar> <modules-lpb.jar>"

cd "$DEPLOY_DIR" || { echo "NO_DEPLOY_DIR"; exit 1; }

# 1) 校验 .new 全部存在且非空，任一缺失立即停止
for j in $JARS; do
  if [ ! -s "$j.new" ]; then echo "MISSING_NEW $j"; exit 1; fi
done

# 2) 硬链接备份 + 替换 + 清理（同批共用 TS，只留 3 份）
for j in $JARS; do
  if [ -f "$j" ]; then ln -f "$j" "$j.bak.$TS"; fi
  mv -f "$j.new" "$j"
  ls -1t "$j".bak.* 2>/dev/null | tail -n +4 | xargs -r rm -f
done

# 3) 重启并输出结果标记
bash restart.sh test
rc=$?
echo "RESTART_RC=$rc"
exit "$rc"
```

判定：输出 `RESTART_RC=0`。之后执行「4. 健康检查脚本」。

全量发布出问题时回滚：同批 4 个 jar 一起还原后重启。

```bash
set -u
DEPLOY_DIR="<部署目录>"
TS="<要回滚到的备份时间戳>"
JARS="<gateway.jar> <auth.jar> <modules-system.jar> <modules-lpb.jar>"
cd "$DEPLOY_DIR" || exit 1
for j in $JARS; do
  if [ ! -f "$j.bak.$TS" ]; then echo "MISSING_BAK $j"; exit 1; fi
  cp -f "$j.bak.$TS" "$j"
done
bash restart.sh test
echo "ROLLBACK_RC=$?"
```

---

## 2. 单服务重启脚本（以 lpb 为例）

前置：只替换了一个 jar（`<modules-lpb.jar>.new`，md5 已一致）。脚本会：备份 → 替换 → 日志轮转留 3 份 → 只 kill 本服务 → `setsid` 拉起（带环境变量、test profile 与额外参数）→ 轮询端口 180 秒 → 输出 `SERVICE RESTARTED`。

```bash
set -u
DEPLOY_DIR="<部署目录>"
LOG_DIR="<日志目录，如 $DEPLOY_DIR/logs>"
SERVICE_NAME="lpb"
JAR="<modules-lpb.jar>"
PORT="<9202>"
JAVA_OPTS="<可留空，如 -Xms512m -Xmx1024m>"
EXTRA_ARGS="<--spring.kafka.consumer.group-id=lpb-test>"

cd "$DEPLOY_DIR" || { echo "NO_DEPLOY_DIR"; exit 1; }
[ -s "$JAR.new" ] || { echo "MISSING_NEW $JAR"; exit 1; }

TS="$(date +%Y%m%d%H%M%S)"
if [ -f "$JAR" ]; then ln -f "$JAR" "$JAR.bak.$TS"; fi
mv -f "$JAR.new" "$JAR"
ls -1t "$JAR".bak.* 2>/dev/null | tail -n +4 | xargs -r rm -f

# 日志轮转，保留 3 份
LOG="$LOG_DIR/$SERVICE_NAME.log"
for i in 3 2 1; do
  if [ -f "$LOG.$i" ]; then
    if [ "$i" -eq 3 ]; then rm -f "$LOG.3"; else mv -f "$LOG.$i" "$LOG.$((i+1))"; fi
  fi
done
if [ -f "$LOG" ]; then mv -f "$LOG" "$LOG.1"; fi

# 只 kill 本服务的 jar 进程
PIDS="$(ps -eo pid,args | grep -E "java .*-jar ${JAR}( |$)" | grep -v grep | awk '{print $1}')"
if [ -n "$PIDS" ]; then
  kill $PIDS 2>/dev/null
  for i in $(seq 1 30); do
    ps -p $(echo $PIDS | tr ' ' ',') >/dev/null 2>&1 || break
    sleep 1
  done
fi

# 启动所需环境变量（按环境清单填写；不要删掉本机地址 export）
export NACOS_SERVER_ADDR="127.0.0.1:8848"
export SENTINEL_DASHBOARD="127.0.0.1:8718"

# setsid 脱离当前会话，避免 ssh 退出导致进程被回收
setsid java $JAVA_OPTS -jar "$JAR" --spring.profiles.active=test $EXTRA_ARGS >> "$LOG" 2>&1 < /dev/null &

# 轮询端口，最多 180 秒
for i in $(seq 1 90); do
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 "http://127.0.0.1:$PORT/" 2>/dev/null || true)"
  if [ "$code" = "200" ]; then
    echo "SERVICE RESTARTED"
    exit 0
  fi
  sleep 2
done
echo "RESTART_TIMEOUT $SERVICE_NAME port=$PORT"
exit 1
```

判定：输出 `SERVICE RESTARTED`，并核对 `Started <App>`、无 `Application run failed`、其他服务 PID 未变。

单服务回滚：把上面的备份/替换两行换成

```bash
cp -f "$JAR.bak.<TS>" "$JAR"
```

其余（日志轮转、kill、环境变量、`setsid` 参数、端口轮询）不变。

> 若服务通过启动脚本参数而非直接 `java -jar` 启动，把 `setsid java ...` 替换为项目实际的启动命令，并保证 `test` profile、环境变量与额外参数一致。

---

## 3. 前端发布脚本

前置：`/tmp/<dist>.tar.gz` 已上传且 md5 一致；Nginx 静态目录为 bind mount 时禁止整目录替换。脚本会：验包 → 解压到临时目录 → 取入口 JS → 备份当前站点 → 清理旧 `assets`/`index.html`/根级 `.gz` → `cp -a` 覆盖 → 清理旧备份 → 重载 Nginx → 远端校验入口一致 → 输出 `RELEASED`。

```bash
set -u
NGINX_DIR="<Nginx 部署目录，如 /home/app/nginx>"
HTML="$NGINX_DIR/html"
STAGE="$NGINX_DIR/html_new"
TAR="/tmp/<dist>.tar.gz"
TS="$(date +%Y%m%d%H%M%S)"
RELOAD_CMD="<docker exec nginx nginx -s reload 或 nginx -s reload>"

# 1) 验包
tar -tzf "$TAR" >/dev/null 2>&1 || { echo "BAD_TAR"; exit 1; }

# 2) 解压到临时目录
rm -rf "$STAGE"
mkdir -p "$STAGE"
tar -xzf "$TAR" -C "$STAGE" || { echo "EXTRACT_FAIL"; exit 1; }

# 若压缩包含单层 dist/ 目录，自动下探一层
if [ ! -f "$STAGE/index.html" ] && [ -f "$STAGE/dist/index.html" ]; then
  STAGE="$STAGE/dist"
fi
[ -f "$STAGE/index.html" ] || { echo "NO_INDEX"; exit 1; }

# 3) 取得新入口 JS，依赖名按项目实际入口调整
EXPECT="$(grep -oE 'static/js/index-[A-Za-z0-9_-]+\.js' "$STAGE/index.html" | head -1)"
[ -n "$EXPECT" ] || { echo "NO_ENTRY"; exit 1; }

# 4) 备份当前站点（tar 包，不移动原目录）
tar -czf "$NGINX_DIR/html.bak.$TS.tar.gz" -C "$NGINX_DIR" html || { echo "BACKUP_FAIL"; exit 1; }

# 5) 原地清理并覆盖（保留非构建文件）
rm -rf "$HTML/assets" "$HTML/index.html"
find "$HTML" -maxdepth 1 -name '*.gz' -type f -delete
cp -a "$STAGE"/. "$HTML"/ || { echo "COPY_FAIL"; exit 1; }

# 6) 只留 3 份备份
ls -1t "$NGINX_DIR"/html.bak.*.tar.gz 2>/dev/null | tail -n +4 | xargs -r rm -f

# 7) 重载 Nginx 并校验入口
eval "$RELOAD_CMD" || { echo "RELOAD_FAIL"; exit 1; }
sleep 1
BODY="$(curl -s --max-time 10 http://127.0.0.1/)"
case "$BODY" in
  *"$EXPECT"*) echo "ENTRY_MATCH $EXPECT" ;;
  *) echo "ENTRY_MISMATCH expect=$EXPECT"; exit 1 ;;
esac
rm -rf "$STAGE"
echo "RELEASED $TS"
```

判定：输出 `ENTRY_MATCH ...` 与 `RELEASED <TS>`。再核对首页 200、`nginx -t` 通过、需保留文件仍在。

前端回滚：

```bash
set -u
NGINX_DIR="<Nginx 部署目录>"
TS="<备份时间戳>"
cd "$NGINX_DIR" || exit 1
[ -f "html.bak.$TS.tar.gz" ] || { echo "MISSING_BAK"; exit 1; }
rm -rf html/assets html/index.html
find html -maxdepth 1 -name '*.gz' -type f -delete
tar -xzf "html.bak.$TS.tar.gz" -C ./
docker exec nginx nginx -s reload || nginx -s reload
echo "FRONTEND_ROLLBACK $TS"
```

---

## 4. 健康检查脚本

变量按环境清单替换：jar 列表、端口列表、日志目录、启动类名称。

```bash
set -u
DEPLOY_DIR="<部署目录>"
LOG_DIR="<日志目录>"
JARS_RE="<gateway|auth|modules-system|modules-lpb>"
PORTS="<8080 9200 9201 9202>"

cd "$DEPLOY_DIR" || { echo "NO_DEPLOY_DIR"; exit 1; }

echo "== 1. 进程 =="
ps -eo pid,etime,args | grep -E "java .*-jar (${JARS_RE})\.jar" | grep -v grep

echo "== 2. 端口 =="
for p in $PORTS; do
  printf '%s=' "$p"
  curl -s -o /dev/null -w '%{http_code}\n' --max-time 5 "http://127.0.0.1:$p/" || echo ERR
done

echo "== 3. 最近启动日志 =="
grep -h "Started .*Application" "$LOG_DIR"/*.log 2>/dev/null | tail -4

echo "== 4. 启动失败检查 =="
grep -l "Application run failed" "$LOG_DIR"/*.log 2>/dev/null || echo NO_FAIL
```

判定：每个服务 1 个新 PID；每个端口 `200`；每个服务出现新的 `Started`；最后输出 `NO_FAIL`。若整段输出为空，视为未执行（SSH 限流或脚本未落地），重跑即可。
