# 后端架构（RuoYi-Cloud 微服务）

本文件约定聚合工程结构、模块职责、配置模板、网关能力与业务域划分。`<app>`、`<org>`、`<biz>` 为新系统占位符，落地时统一替换，不要各服务自行发明命名。

## 1. 聚合工程结构

```
<app>-backend/
├── pom.xml                      # 聚合 pom，统一版本与模块清单
├── gateway/                     # 网关服务（8080）
├── auth/                        # 认证服务（9200）
├── modules/
│   ├── modules-system/          # 系统管理服务（9201）
│   └── modules-<biz>/           # 业务服务（9202，可多域）
├── api/
│   └── api-system/              # Remote*Service 接口 + 共享 DTO
├── common/
│   ├── common-core/             # 通用工具、统一返回、异常
│   ├── common-security/         # 鉴权注解、上下文、拦截器
│   ├── common-redis/            # Redis 封装
│   ├── common-datasource/       # 多数据源
│   ├── common-datascope/        # 数据权限
│   ├── common-log/              # 操作日志
│   ├── common-swagger/          # 接口文档
│   ├── common-sensitive/        # 敏感字段脱敏
│   ├── common-seata/            # 分布式事务
│   └── common-kafka/            # 消息封装
└── visual/
    └── visual-monitor/          # 监控服务（9100）
```

## 2. 模块职责与端口约定

| 模块 | 端口 | 职责 |
|---|---|---|
| `gateway` | 8080 | 统一入口、Token 校验、白名单、限流/黑名单、路由转发 |
| `auth` | 9200 | PC 登录（`TokenController`）、小程序/App 登录（`AppTokenController`）、短信（`AppSmsController`）、图形验证码 |
| `modules-system` | 9201 | 用户/角色/菜单/部门/岗位/字典/参数/通知/日志/在线用户/应用/接口/供应商/集团/区域/OpenApi |
| `modules-<biz>` | 9202 | 业务域，按域拆 mapper 包（如 after-sale、app、dashboard、device、fault、miniapp、monitor、operation、pc、statistic、user） |
| `visual-monitor` | 9100 | 监控（服务状态、调用链等） |

- jar 命名：`finalName=${project.artifactId}`，产物 jar 名即模块名，启动脚本按模块名取包。
- 新增业务服务时：同时登记聚合 pom、网关路由（Nacos 的 `gateway-service-<profile>.yml`）、端口与启动脚本。

## 3. bootstrap.yml 模板

每个服务只保留一个 `bootstrap.yml`，其余配置放 Nacos：

```yaml
server:
  port: 9202

spring:
  application:
    name: modules-<biz>
  profiles:
    active: ${PROFILE:dev}
  cloud:
    nacos:
      discovery:
        server-addr: ${NACOS_SERVER_ADDR:127.0.0.1:8848}
        namespace: ${spring.profiles.active}
        group: DEFAULT_GROUP
      config:
        server-addr: ${NACOS_SERVER_ADDR:127.0.0.1:8848}
        namespace: ${spring.profiles.active}
        group: DEFAULT_GROUP
        file-extension: yml
        shared-configs:
          - data-id: application-${spring.profiles.active}.yml
            refresh: true
```

约定：
- `PROFILE` 只允许 `dev` / `test`，任何脚本都应校验，避免误连生产。
- Nacos 的 discovery 与 config 使用同一个 `namespace: ${spring.profiles.active}`，环境即 namespace。
- 服务级配置命名 `<服务名>-<profile>.yml`，共享配置 `application-<profile>.yml`。
- 不要把数据源口令、内网 IP 写进仓库文件，统一走 Nacos 配置与部署环境变量。

## 4. Nacos 配置组织

```
namespace dev
├── application-dev.yml           # 共享：数据源公共项、Redis、日志级别、Swagger 开关
├── gateway-service-dev.yml       # 路由、白名单、限流
├── auth-dev.yml                  # 令牌、短信、验证码
├── modules-system-dev.yml
└── modules-<biz>-dev.yml
```

- 共享配置 `application-<profile>.yml` 通过 `shared-configs` 引入，保证 `spring.profiles.active` 生效后再加载服务配置。
- Sentinel 规则也持久化到 Nacos，不在代码里硬编码规则。

## 5. 网关能力

`gateway` 基于 Spring Cloud Gateway，过滤器链：

| 过滤器 | 作用 |
|---|---|
| `ValidateCodeFilter` | 登录等高敏感接口的图形验证码校验 |
| `BlackListUrlFilter` | 黑名单 URL 直接拒绝 |
| `OpenApiRouteFilter` | 开放接口（第三方）独立路由与验签 |
| `AuthFilter` | 见 `references/auth-permission.md` 的完整顺序 |

- 路由按服务名转发到 Nacos 注册实例，白名单集中在 Nacos 配置中维护。
- 新增匿名接口（如健康检查、开放回调）必须先加白名单再联调，否则一律 401。

## 6. 业务域划分（示例）

以 `modules-<biz>` 为例，mapper 包按域组织，便于拆服务：

```
modules-<biz>/src/main/java/<org>/<biz>/
├── controller/          # PC 管理端接口
├── controller/app/      # App / 小程序接口
├── service/             # 接口 + impl
├── mapper/<域>/         # after-sale、app、dashboard、device、fault、miniapp、monitor、operation、pc、statistic、user
├── domain/              # 实体 / DTO / VO / BO
└── job/                 # xxl-job 定时任务
```

- 双数据源：主业务库（MySQL）+ 分析库（GaussDB）。切库用 `@DS("gauss")` 等注解标注在 **Mapper 接口**上。
- 注意：`@Transactional` 会提前绑定事务连接，事务方法内的 `@DS` 切换不生效；需要跨库查询时不要在进入查询前开启事务，把写库操作拆到 `TransactionTemplate` 或独立方法。
- 跨服务调用走 `api/api-*` 中的 `Remote*Service`（OpenFeign），返回值统一用统一响应包装并校验 `code`。
- 服务内部接口用 `@InnerAuth` 限制，不经过网关对外暴露。

## 7. 脚本约定

`sql_parts/script_parts/{start,stop,restart}.sh`：

- `start.sh <module>`：按 `PROFILE` 启动指定模块，启动前校验 `PROFILE in (dev, test)`。
- `stop.sh <module>`：按 jar 名或端口停止，先停再打包（避免 jar 被占用导致 repackage 失败）。
- `restart.sh <module>`：stop + start，用于构建后重启。

## 8. 命名与配置约定汇总

| 项 | 约定 |
|---|---|
| 基础包名 | `<org>.<app>.*`（示例 `com.<org>.*`） |
| artifactId | 模块目录名一致（`modules-system`、`modules-<biz>`） |
| 服务名 | `spring.application.name` 与 artifactId 一致 |
| 配置方式 | 单 `bootstrap.yml` + Nacos，不新增本地 `application.yml` |
| 环境变量 | `PROFILE`、`NACOS_SERVER_ADDR` 两项至少提供默认值 |
| 端口 | 网关 8080、认证 9200、系统 9201、业务 9202、监控 9100，新增服务按段规划 |
