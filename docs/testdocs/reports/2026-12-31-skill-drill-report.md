# company 项目 Skill 演练报告

- 日期：2026-12-31
- 环境：Windows / JDK 21（项目 release 17）/ Maven 3.9.16 / Node 24.21 / npm 11.19 / Docker daemon 未运行
- 仓库：`d:\DevProjects\company`（基线提交 `7c4167f`，工作区仅新增未跟踪 `.trae/`）

---

## 1. regression-testing 回归报告

**结论：通过（有条件）** —— 代码层面全绿；登录链路真实联调因 Docker 未启动未覆盖。

### 范围
- `git status`：无代码改动，仅 `?? .trae/`
- 最近提交：`7c4167f feat: harden framework with ci, flyway, mq, observability, tests and gateway`

### 执行结果

| 检查项 | 命令 | 结果 |
|---|---|---|
| 后端全量验证 | `mvn -B -ntp verify` | ✅ BUILD SUCCESS，30 个模块，耗时 2:58 |
| 后端测试 | （含在 verify 中） | 6 个测试类 / 19 用例，失败 0、错误 0、跳过 0 |
| 后端依赖守卫 | Maven Enforcer `ban-direct-middleware-deps` | ✅ 全部通过 |
| 前端架构体检 | `npm run check` | ✅ 通过：13 个微前端，13 个应用目录 |
| 前端 Lint | `npm run lint` | ✅ 0 error，2 warning（`CrudPage.tsx:345,350` react-refresh） |
| 前端类型检查 | `npm run typecheck` | ✅ 14 个工作区全部通过（修复依赖链接后） |
| 前端构建 | `npm run build` | ✅ 成功，140.8s，shell + 13 个微前端 |

测试明细：

| 测试类 | 用例 | 失败 | 跳过 |
|---|---|---|---|
| `com.company.service.auth.ArchitectureTest` | 3 | 0 | 0 |
| `com.company.service.auth.service.AuthServiceTest` | 3 | 0 | 0 |
| `com.company.service.order.ArchitectureTest` | 3 | 0 | 0 |
| `com.company.service.system.ArchitectureTest` | 4 | 0 | 0 |
| `com.company.service.system.service.SysUserServiceTest` | 4 | 0 | 0 |
| `com.company.starter.mq.CompanyMqAutoConfigurationTest` | 2 | 0 | 0 |

### 过程修复：前端工作区软链失效
- 现象：首次 `npm run typecheck` 全部失败（`Cannot find module '@company/build-config'` 等），`npm run build` 失败。
- 根因：`company-web/node_modules/@company/*` 软链指向旧路径 `D:\DevProjects\snail-system\...`（项目重命名遗留），非代码问题。
- 处理：`cd company-web && npm install --prefer-offline`（11s，重新链接 19 个包），随后 check / lint / typecheck / build 全部通过。
- 影响文件：`company-web/node_modules/@company/`（依赖链接）、`company-web/package-lock.json`（若 npm 有更新即随之变更）。

### 基线对比
首次记录，无既有失败可对比。

### 风险与未覆盖
- Docker 未启动：未做 MySQL / Redis / Nacos / RabbitMQ 联调；
- 未执行网关 + auth + system 的真实成功登录冒烟；
- 前端无单元测试脚本（项目本身未配置）。

### 建议
1. 可合并 / 可发版（有条件：上线前补一次带中间件的登录冒烟）；
2. 清理 `CrudPage.tsx` 的 2 条 lint warning；
3. 将本次结果作为回归基线沉淀。

---

## 2. browser-testing-with-devtools 登录页实测

**结论：PASS（页面渲染正常；登录失败为预期，因后端未启动）**

- 启动：`cd company-web && npm run dev`，14 个进程（shell 5000，微前端 5001–5003、5011–5020）
- 访问 `http://localhost:5000/` 自动跳转 `/trade/order`
- 页面标题：`Company Console`；提示文案“默认账号 admin / admin123”；账号（预填 `admin`）、密码输入框可见
- 网络：`GET /remotes.json` → 200
- 提交 `admin/admin123`：`POST /api/auth/login` → **500**（Vite 代理 ECONNREFUSED，网关未启动，预期）
- 控制台：无 error 级日志，仅 vite 连接日志与 React DevTools 提示

### 发现的前端缺陷
后端返回空 body 的 500 时，页面错误提示直接暴露 JS 异常：
`Failed to execute 'json' on 'Response': Unexpected end of JSON input`
→ 请求层对非 JSON / 5xx 响应缺少容错，应转换为友好提示（如“服务暂不可用”）。

### 未覆盖
成功登录后的跳转、鉴权头、刷新保持登录等链路（需先启动 Docker 中间件 + 发布 Nacos 配置 + 启动 gateway/auth/system）。

测试完成后已停止 dev server。

---

## 3. security-and-hardening auth 登录链路审计

**结论：本地开发可接受，生产前需修复 3 项（高/中）**

### 发现

| # | 级别 | 问题 | 位置 | 修复建议 |
|---|---|---|---|---|
| 1 | 高 | **`X-Forwarded-For` 无条件信任**：限流与登录日志取 IP 都直接取请求头第一个值，可伪造绕过每 IP 200 rps 限流、伪造日志 IP | `gateway-service/.../IpRateLimitGlobalFilter.java:62-71`、`auth-service/.../AuthController.java:50-56` | 网关按可信代理层数解析（`XForwardedRemoteAddressResolver`），清洗客户端 XFF 后再转发；业务侧只信网关注入值 |
| 2 | 中 | **登录无失败次数限制/锁定**：`AuthService.login` 校验失败只记日志；限流为单机内存，重启失效、集群不共享 | `AuthService.java:35-44`、`IpRateLimitGlobalFilter.java:39-42` | 按 IP + 用户名限流（如 5 次/分钟）+ 失败退避/锁定；集群换 Redis |
| 3 | 中 | **JWT 无吊销**：`/logout` 为空实现，令牌泄露后最长 120 分钟有效 | `AuthController.java:38-42` | 短期 access + refresh 轮换，或 `jti` + Redis 黑名单 |
| 4 | 中 | **默认 JWT 密钥回退值**：`${JWT_SECRET:company-local-dev-secret-key-change-me-32bytes}`，生产漏配将使用公开密钥 | `auth-service/application.yml:26-29`、`gateway-service/application.yml` | prod profile 去掉默认值，缺失即启动失败 |
| 5 | 低 | `/actuator/**` 全放行，网关对外暴露时泄露 env/prometheus | `JwtAuthGlobalFilter.java:46-48` | 仅内网暴露或收紧白名单 |
| 6 | 低 | auth-service 可绕过网关直连（`/auth/getInfo` 自行解析 Authorization 头，8081 对外可绕限流） | `AuthController.java:44-48` | 端口只绑内网 / 服务间鉴权 |

### 合规项（已做对）
- BCrypt 加密密码
- 用户名不存在与密码错误统一返回“用户名或密码错误”
- 停用账号返回 403
- JWT HS256 密钥 ≥ 32 字节启动校验
- 网关注入身份前先移除客户端伪造的 `X-User-Id` / `X-Username`
- `@Valid` + `@NotBlank` 参数校验
- 未发现 SQL 拼接/注入

### 未复核
`GlobalExceptionHandler` 是否屏蔽堆栈与内部信息（需补充确认）。

---

## 4. backend-code-standards order-service 整改清单

符合项：Controller 仅做校验+调用+统一 `ApiResult`；DTO/VO 使用 record 分离；`@Valid` + Bean Validation；业务异常 `BizException` + `ErrorCode`；分层由 `ArchitectureTest` 通过（3 用例）。

| # | 级别 | 问题 | 位置 | 整改建议 |
|---|---|---|---|---|
| 1 | P0 | 无任何行为单测（仅 ArchitectureTest） | `order-service/src/test` | 补 `OrderServiceTest`（Mockito mock `RedisCacheService`/`UserClient`）：用户不存在 404、缓存命中、未命中回源、空值防穿透 |
| 2 | P1 | **空值防穿透实际无效**：`put(key, null)` 写 `__NULL__`，但 `get` 对哨兵也返回 `null`，与未命中无法区分，下次仍查 `store` | `OrderService.java:62-75`、`RedisCacheService.java` | `get` 返回 Optional/包装类型或提供 `contains`；或写入短 TTL 空对象标记 |
| 3 | P1 | Feign 返回未校验 `isSuccess`，下游错误被误报成“用户不存在” | `OrderService.java:45-49` | 参考 `AuthService.unwrap` 统一解包，非成功转 `SYSTEM_ERROR` |
| 4 | P1 | 缺少越权校验：任意登录用户可按 ID 查任意订单（未用网关注入的 `X-User-Id`） | `OrderController.java:32-35` | 查询/变更前校验订单归属当前用户或管理员 |
| 5 | P2 | 数据仅存内存 `ConcurrentHashMap` + `AtomicLong`，重启丢失、多实例 ID 冲突 | `OrderService.java:32-34` | 示例可保留；正式化落库（MySQL + Flyway）+ 分布式 ID + `@Transactional(rollbackFor = Exception.class)` |
| 6 | P2 | `amount` 缺上限/精度约束 | `CreateOrderRequest.java:8-11` | 补 `@Digits(integer=12, fraction=2)` 与业务上限 |
| 7 | P2 | 无业务日志（创建/状态变更无日志） | `OrderService` | 加 `@Slf4j`，记录 orderId/userId（注意敏感信息脱敏） |

### 建议顺序
`#1 + #2 + #3` 一起做并补单测 → `#4` 越权校验 → 其余 P2 按需。
