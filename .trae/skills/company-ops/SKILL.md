---
name: company-ops
description: company 微服务 + 微前端 Monorepo 的专属操作手册，覆盖模块结构、端口、Nacos 配置发布、后端/前端启动与构建测试命令。当在此仓库启动环境、跑测试、查端口或做变更后验证时使用。不用于通用代码规范审查。
---

# company 项目操作手册

## 仓库结构
- 后端底座：`company-bom`（版本管理）、`company-parent`（构建插件）、`company-common`（`common-core` 零依赖 + `common-web`）、`company-starters`（mybatis/redis/mq/job，接入中间件的唯一入口）、`company-api`（Feign 接口 + DTO 契约）。
- 可运行服务全部在 `company-services/`：gateway、auth、system、order、user、demo01~demo10（共 15 个）。
- 前端 `company-web/`：npm workspaces + Module Federation 2.0；`shell` 主应用、`apps/*/*` 微前端、`packages/build-config` 唯一 Vite 配置、`registry/remotes.json` 运行时应用清单、`tools/` 脚本。
- 运维与配置模板在 `deploy/`：`nacos-config`（L0~L3 Config as Code + `publish.mjs`）、`docker-compose.yml`、`db/init`、`observability`、`docker`、`k8s`。
- 文档：`docs/guides/backend.md`、`docs/guides/frontend.md`、`docs/guides/system-module.md`、`docs/guides/operations.md`；总览见 `docs/index.html`。

## 端口与默认账号
| 组件 | 地址 |
|---|---|
| 网关（统一入口） | http://localhost:8080 |
| auth-service / system-service | 8081 / 8082 |
| order-service / user-service | 8083 / 8084 |
| demo01-service … demo10-service | 8091 – 8100 |
| 前端 shell | http://localhost:5000（trade/order 5001、identity/user 5002、system/admin 5003、demo01~10 5011~5020） |
| Nacos / MySQL / Redis | 8848（9848 gRPC）/ 3306 / 6379 |
| RabbitMQ | 5672 / 管理台 15672 |
| Prometheus / Grafana / Loki | 9090 / 3000 / 3100 |
| Jaeger UI / OTLP HTTP | 16686 / 4318 |

- 默认账号：`admin / admin123`。
- 端口约定以 README「端口约定」为准；前端开发端口见 `company-web/shell/vite.config.ts`。

## 启动
1. 基础设施：`cd deploy && docker compose up -d`（含 Nacos、MySQL（自动执行 `db/init/*.sql`）、Redis、RabbitMQ；可观测性栈不启动时业务服务也能跑，只是不上报）。
2. 发布 Nacos 配置：`node deploy/nacos-config/publish.mjs`（本地联调可加 `--with-local`）。
3. 后端：先 `mvn -B clean install -DskipTests`，再 `mvn -B -pl company-services/<name> spring-boot:run` 分别启动（如 gateway-service、system-service、auth-service）。
4. 前端：`cd company-web && npm install && npm run dev`，访问 http://localhost:5000；只起部分应用用 `npm run dev -- admin`。
5. Nacos 未启动时单跑 demo 服务可追加 `--spring.cloud.nacos.discovery.enabled=false --spring.cloud.nacos.config.enabled=false`。
6. 健康检查：`curl http://localhost:8080/actuator/health`。

## 构建与测试命令
- 后端全量验证（CI 同款）：`mvn -B -ntp verify`。
- 单测与架构守卫（全部不依赖 MySQL / Redis / Nacos / RabbitMQ）：`mvn -B test`。
- 定向测试：`mvn -B -pl company-services/<name> -am test`。
- 依赖守卫排查：`mvn -B dependency:tree -pl company-services/<name>`。
- 前端（CI 同款，在 `company-web/` 下）：`npm ci && npm run check && npm run lint && npm run typecheck && npm run build`。
- `npm run check` 是架构体检（目录/清单一致性、依赖方向、暴露面），改动前端结构后必须跑；`npm run affected` 查看受影响工作区。

## 回归与联调
- 冒烟链路：`deploy` 基础设施 → Nacos 配置发布 → gateway + auth + system 启动 → 在 5000 用 admin / admin123 登录。
- 开发期前端 `/api/*` 由 `company-web/shell/vite.config.ts` 直接代理到各服务端口（`/api/auth`→8081、`/api/system`→8082、`/api/orders`→8083、`/api/users`→8084、`/api/demo-01..10`→8091~8100）；生产走网关路由（`deploy/nacos-config/services/gateway-service.yaml`）。改路由两边要同步。
- 网关 JWT 白名单只有登录、`/actuator/**` 与 OPTIONS，其余路径都需要 token。
- 新增服务/微前端按 README「10 个示例服务（lab）」的复制步骤，同步 `company-services/pom.xml` 与 `company-web/registry/remotes.json`。

## 约束
- 不绕过 Starter 直接引入 MyBatis-Plus / Redis / RabbitMQ 客户端；依赖方向由 Maven Enforcer 与 ArchUnit 守住。
- 数据库变更只走各服务 `src/main/resources/db/migration`（Flyway），不在生产手工改表。
- 不主动改 `deploy/nacos-config` 中的密钥、连接串与网关白名单。
- 改动 `company-bom` / `company-parent` / `company-common` / `company-starters` / `company-api` 任一公共模块，必须跑全量 `mvn -B -ntp verify` 与前端整套检查。
