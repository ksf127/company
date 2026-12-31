# 启动失败与发版排障

## 1. 服务启动问题

| 报错 / 现象 | 含义 | 处理 |
|---|---|---|
| `IllegalArgumentException: endpoint must not be null` | Nacos 配置未加载，`minio.endpoint` 为 null | 确认启动参数 `--spring.profiles.active=test`，且启动前已 `export NACOS_SERVER_ADDR=127.0.0.1:8848` |
| `NullPointerException: RedisProperties.getTimeout() is null`（`RedissonConfig`） | redis 配置未加载 | 同上；确认对应 namespace 下有配置 |
| `Server check fail, please check server <nacos-host>, port 9848 is available` | 进程连的是公网 Nacos，服务器本机访问公网 IP 不通 | 启动前 `export NACOS_SERVER_ADDR=127.0.0.1:8848`；`start.sh` 需带该 export |
| `[fixed-...] [subscribe] sentinel-gateway` 大量刷错 | gateway 的 Sentinel 数据源走公网 Nacos 地址 | 确认 `SENTINEL_DASHBOARD=127.0.0.1:8718`，且 `bootstrap.yml` 中 sentinel 数据源用环境变量占位 |
| `[... ] sub-server-error ... user not found!` | Sentinel 数据源连 Nacos 未带账号密码 | `bootstrap.yml` 的 sentinel nacos 配置保留 username/password/namespace |
| `[...] 已在运行 pid=...，跳过` 但服务实际是坏的 | `start.sh` 只判进程不判健康 | 先 `bash stop.sh` 再 `bash start.sh test` |
| `stop.sh` 停掉后 gateway 几秒内又出现 | 被 systemd 单元保活 | `systemctl list-units '<app>@*' --all` 查出单元后 `systemctl stop` |
| `bash restart.sh: No such file or directory` + rc=127 | 服务器 `<app-dir>` 缺启停脚本 | 从仓库上传 `start/stop/restart.sh`（CRLF→LF、base64 传输、`chmod +x`），核对 md5 后重启 |
| 180s 内端口没起 | 启动失败或内存不足 | `tail -n 100 logs/<svc>.log`；`free -m`；看是否 OOM |
| 服务进程存在、端口也通，但执行失败 | 旧单元 `<app>@*.service` 仍有 `ExecStart`，被误用 `deploy*.bat` / `systemctl restart` | 停掉 systemd 单元，统一用 `setsid` 方式启动 |

## 2. 发版/上传问题

| 现象 | 含义 | 处理 |
|---|---|---|
| 上传后 md5 不一致 / 字节数多 3 字节 | 传输截断或 stdin 写了 UTF-8 BOM | 重跑 `put.ps1`（自带 truncate 回滚与无 BOM 设置） |
| 单条 `md5sum` 返回空 | ssh 偶发空输出 | 一次 ssh 取多个文件 + 正则 `^([0-9a-f]{32})\s+(\S+)$` 解析，最多重试 6 次 |
| 整段部署脚本没有任何输出、页面/文件没变 | 多行或含 `;` 的命令直接拼进 ssh 参数，远端没执行 | 改 base64 传；以预期标记（`RESTART_RC=0` / `RELEASED` / `ENTRY_MATCH`）判成功，否则重试 |
| `ssh_exchange_identification: Connection closed by remote host` / `The pipe has been ended.` | ssh 连接频率过高被限流 | 停 1~2 分钟；确认 TCP 22/80 通后降频重试 |
| 发版后接口 404 但单服务健康 | gateway 路由/服务发现未刷新 | 等 Nacos 心跳（约 15s）后重试；必要时只重启 gateway |
| 变动涉及 `bootstrap.yml` / 网关路由 / 公共模块却只发了单服务 | 单发不够 | 改用 `backend-full-deploy.md` 全量发版 |
| 全量重启后业务模块消费组不对 | 手工启动丢了 `--spring.kafka.consumer.group-id=<biz>-test` | 照抄现网 `/proc/<pid>/cmdline` 参数，或统一走 `start.sh` |
| 只回滚了一个 jar 后出现新旧接口不兼容 | 同批次产物未一起回滚 | 按同一时间戳把所有 jar 一起 `cp` 回去再重启 |

## 3. 前端问题（摘录，完整见 `frontend-deploy.md`）

| 现象 | 含义 | 处理 |
|---|---|---|
| 白屏 / 仍是旧 JS | 旧 `html/assets` 残留或旧 `*.gz` 被 `gzip_static` 优先返回 | 覆盖前 `rm -rf html/assets`、删旧根级 `.gz`，reload，强刷 |
| `mv html html_new` 后还是旧页面 | bind mount 挂的是旧 inode | 原地覆盖，或 `docker restart nginx` |
| 解包后 JS/CSS 乱码 | 本机用 `tar.exe` 打包触发 DLP 密文 | 用 `maketar.ps1` 重打并确认 `CIPHER=0` |
| `device.xlsx` / `doc/` 消失 | 整目录删除重建 | 从 `html.bak.<TS>.tar.gz` 取回，发版只 `cp -a` |
| 接口 404 / 跨域 | 只发了前端，后端或网关未更新 | 走后端发版 |
| 静态资源请求落到后端 | nginx `location` 配置被覆盖 | `docker exec nginx nginx -T` 核对 server 段 |

## 4. 排查命令速查

```bash
# 进程与启动时间
ps -eo pid,etime,args | grep -E "java .*-jar " | grep -v grep

# 端口
for p in 8080 9200 9201 9202; do printf '%s=' $p; curl -s -o /dev/null -w '%{http_code}\n' --max-time 5 http://127.0.0.1:$p/; done

# 本次启动日志 / 失败
grep -h "Started .*Application" <app-dir>/logs/*.log | tail -4
grep -l "Application run failed" <app-dir>/logs/*.log

# 现网启动参数（手工启动时照抄）
tr '\0' '\n' < /proc/$(pgrep -f -- "-jar modules-<biz>.jar" | head -1)/cmdline

# 内存
free -m

# nginx
docker exec nginx nginx -t
docker exec nginx nginx -T
```
