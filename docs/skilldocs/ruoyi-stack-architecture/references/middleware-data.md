# 中间件与数据接入

约定 Nacos / Redis / MinIO / MySQL RDS / GaussDB / Kafka / xxl-job / Seata / Sentinel 的接入方式与环境隔离。
口令、内网地址、服务器拓扑由独立的部署 skill 维护，本文件只写结构与约定。

## 1. 中间件选型与端口

| 中间件 | 默认端口 | 用途 |
|---|---|---|
| Nacos | 8848（控制台 8080/8848 视版本） | 注册中心 + 配置中心 + Sentinel 规则持久化 |
| Redis | 6379 | 会话（`login_tokens:*`）、缓存、验证码、防重 |
| MinIO | 9000 API / 9001 控制台 | 文件、附件、图片对象存储 |
| MySQL 8.0 RDS | 3306 | 业务主库（每个系统一个库，按环境隔离） |
| GaussDB | 按环境 | 分析域（报表、统计大屏） |
| Kafka | 9092 | 分析域异步消息 |
| xxl-job | 8858（admin） | 定时任务 |
| Seata | 8091 | 分布式事务 |
| Sentinel 控制台 | 8718 | 限流熔断规则管理（规则持久化到 Nacos） |

## 2. 环境隔离

- 每个环境一套 Nacos namespace：`dev`、`test`（可按需增 `prod`）。`spring.profiles.active` 即 namespace。
- 配置分两类：
  - 共享：`application-<profile>.yml`（数据源公共项、Redis、日志级别、Swagger 开关）；
  - 服务级：`<service>-<profile>.yml`（路由、业务开关、xxl-job 执行器名等）。
- 中间件地址与口令一律走 Nacos 配置或环境变量，不提交到 Git。
- 多数据源在服务级配置中声明，切库注解标在 Mapper 接口上（见 `references/backend.md` 的双数据源说明）。

## 3. 各中间件接入要点

### Nacos
- 注册：`spring.cloud.nacos.discovery`；配置：`spring.cloud.nacos.config`，`file-extension: yml`。
- 启动进程参数带上 `--spring.cloud.nacos.discovery.namespace=<profile>`（本地多 profile 切换时必加，否则注册到 default namespace）。
- 启动顺序：Nacos → Redis → MySQL（及 GaussDB/Kafka）→ 各后端服务。

### Redis
- 会话 key：`login_tokens:{aud}:{userKey}`，TTL 720 分钟，剩余 ≤120 分钟续期。
- 密码错误计数：`pwd_err_cnt:{user}`，5 次锁定 10 分钟。
- 验证码：图形验证码与短信验证码各自带 TTL，校验后立即删除。
- 本地联调必须连上环境 Redis，会话校验在网关侧依赖它。

### MinIO
- 9000 为 S3 API 端口，9001 为控制台；accessKey/secretKey 走配置或环境变量。
- 上传走后端签发或代理，前端不直连 MinIO 暴露密钥。

### MySQL RDS / GaussDB
- MySQL 业务主库；GaussDB 承接分析域查询；双数据源按域拆分。
- 初始化脚本放 `sql_parts/`（建库、菜单、字典、权限、业务数据），按模块拆分便于重复执行。
- 不允许 `@Transactional` 包裹跨库查询（事务会提前绑定连接导致 `@DS` 失效）。

### Kafka
- 分析域事件异步投递，生产端与消费端在 `common-kafka` 封装；消费失败进重试/死信，避免阻塞主流程。

### xxl-job
- 任务类放在 `modules-<biz>/.../job/`，执行器名注册到 xxl-job 管理端对应环境。
- 任务要可重入（幂等），避免重复处理造成状态错乱。

### Seata / Sentinel
- Seata 用于跨服务写事务，业务服务默认不开启全局事务，按需在方法上标注。
- Sentinel 规则在控制台（8718）配置并持久化到 Nacos，不写死在代码里。

## 4. 数据初始化与校验

- `sql_parts/` 目录：`01_init_db.sql`、`02_menu.sql`、`03_dict.sql`、`04_business.sql` 等；脚本只追加、不修改已执行部分。
- 前端业务路由由菜单表驱动：新增页面必须补菜单 SQL 并授权给对应角色。
- 回归验证时用只读 SQL 直连业务库核对状态（如状态枚举、时间字段、关联表），SQL 与结果写入回归产物（见 `references/regression-test-template.md`）。
