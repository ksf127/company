# 环境清单模板

首次对一台测试服务器发版前先填完本表并存到项目文档中。**不要把真实口令、密钥写进本表**，登录凭据只记录来源（环境变量名 / 密钥路径 / 凭据库条目）。

## 1. 主机与接入

| 项目 | 值 |
|---|---|
| 登录账号 / 主机（公网） | `<user>@<public-host>` |
| 内网地址（可选） | `<private-ip>` |
| SSH 端口 | `<22>` |
| 登录凭据来源 | `<环境变量 SSH_PASS / 密钥文件路径 / 凭据库条目>` |
| 本机 SSH 客户端 | `<Win32-OpenSSH 版本 / OpenSSH 版本>` |
| 免交互方式 | `<scripts/sshx.ps1 + askpass.exe / ssh key>` |
| 上传方式 | `<scripts/put.ps1 ssh stdin 分块>`（`scp`/`sftp` 是否可用：<是/否>） |

## 2. 应用目录与进程

| 项目 | 值 |
|---|---|
| 部署目录 | `<DEPLOY_DIR，如 /opt/app/demo>` |
| 起停脚本 | `<start.sh / stop.sh / restart.sh>`，是否已存在：<是/否> |
| profile | `test`（dev/test 是否共用配置中心：<是/否>，namespace 隔离方式：`<...>`） |
| 进程托管 | `<setsid 启动脚本 / systemd 单元名>`（旧部署脚本/旧单元是否停用：<...>） |
| 日志目录与文件 | `<LOG_DIR>/{gateway,auth,system,lpb}.log` |
| 环境变量 | `<NACOS_SERVER_ADDR=127.0.0.1:8848、SENTINEL_DASHBOARD=127.0.0.1:8718 等>` |

### 服务清单

| 服务 | jar 文件名 | 端口 | 健康检查 | 启动类日志关键字 | 启动额外参数 |
|---|---|---|---|---|---|
| gateway | `<gateway.jar>` | `<8080>` | `GET /` 返回 200 | `Started GatewayApplication` | 无 |
| auth | `<auth.jar>` | `<9200>` | `GET /` 返回 200 | `Started AuthApplication` | 无 |
| system | `<modules-system.jar>` | `<9201>` | `GET /` 返回 200 | `Started SystemApplication` | 无 |
| lpb | `<modules-lpb.jar>` | `<9202>` | `GET /` 返回 200 | `Started LpbApplication` | `--spring.kafka.consumer.group-id=lpb-test` |

## 3. 前端与反向代理

| 项目 | 值 |
|---|---|
| 前端工程与产物目录 | `<company-bms-lpb-frontend>` → `<dist>` |
| Nginx 运行方式 | `<Docker 容器名 nginx / 宿主机进程>` |
| 静态目录映射 | 宿主机 `<.../nginx/html>` → 容器 `<.../usr/share/nginx/html>`（是否 bind mount：<是/否>） |
| 反向代理前缀 | `</prod-api>` → `http://127.0.0.1:<gateway-port>` |
| 需保留的非构建文件 | `<device.xlsx、doc/ 等>` |
| 构建要求 | `<NODE_OPTIONS=--max-old-space-size=8192、terser + esnext + maxWorkers:0 等>` |
| 压缩包生成方式 | `<scripts/maketar.ps1，需确认 CIPHER=0>` |

## 4. 中间件与外部依赖

| 组件 | 位置 / 端口 | 用途 | 备注 |
|---|---|---|---|
| Nacos | `<本机 Docker 8848 / 9848>` | 注册与配置中心 | 服务器本机用 `127.0.0.1` |
| Redis | `<本机 Docker 6379>` | 会话与缓存 | |
| MySQL（业务库） | `<外置 RDS 地址:3306>` | 业务数据库 | 不是本机容器时注意白名单 |
| GaussDB | `<schema dwd>` | 数仓明细层 | 仅部分服务使用 |
| Kafka | `<地址:9092>` | 异步消息 | 仅部分服务使用 |
| MinIO | `<本机 Docker 9000/9001>` | 对象存储 | |
| xxl-job | `<地址>` | 定时任务 | |
| Nginx | `<容器或主机>` | 静态资源与反向代理 | |

## 5. 构建工具链（本机）

| 工具 | 路径 / 版本 |
|---|---|
| JDK | `<JAVA_HOME，如 IntelliJ JBR 21>` |
| Maven | `<mvn.cmd 绝对路径>` |
| Node / npm | `<npm.cmd 绝对路径>` |

## 6. 本次发版记录（每次发版追加一行）

| 时间 | 发布类型（全量/单服务/前端） | 版本/提交 | 备份 TS | 校验结果 | 验证结果 | 执行人 |
|---|---|---|---|---|---|---|
| `<YYYY-MM-DD HH:mm>` | `<全量>` | `<git sha / 包时间>` | `<TS>` | `<MD5 全部一致>` | `<4 PID / 4×200 / NO_FAIL>` | `<...>` |
