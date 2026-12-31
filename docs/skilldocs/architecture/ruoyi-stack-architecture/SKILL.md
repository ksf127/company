---
name: ruoyi-stack-architecture
description: 通用全栈微服务架构模板：RuoYi-Cloud 微服务后端 + Vue3 管理端 + uni-app 微信小程序，覆盖模块划分与配置约定、登录权限体系、中间件选型与回归测试模板。用于了解这套技术栈的架构约定，或基于它搭建新系统。不用于具体业务功能开发、代码规范审查或纯部署运维。
---

# RuoYi 全栈架构模板（RuoYi-Cloud + Vue3 + uni-app）

复用这套技术栈时：先按本文确定选型与模块划分，细节查 `references/`，落地步骤按 `references/new-system-checklist.md` 逐项执行。
文中的端口、版本、包名均为参考默认值（来自已落地实践），新系统可按需替换，但同一系统内必须统一。

## 适用场景

- 了解这套系统的技术栈、模块边界、配置与代码约定。
- 基于同一套技术栈搭建新系统：后端 RuoYi-Cloud 微服务 + Vue3 管理端 + uni-app 小程序。
- 服务器部署、环境拓扑与口令等运维信息不属于本模板，由独立的部署类 skill 维护。

## 技术栈总览

| 层次 | 选型 | 版本 / 说明 |
|---|---|---|
| 后端基础 | Spring Boot + Spring Cloud + Spring Cloud Alibaba | RuoYi-Cloud 体系，JDK 17 编译、JDK 21 运行/打包，Maven 3.6.3+ |
| 注册 / 配置 | Nacos | 2.5.3，namespace 隔离环境，file-extension=yml |
| 网关 | Spring Cloud Gateway | 8080，Auth / Xss / BlackList / OpenApi 过滤器 |
| 认证 | auth 模块 | 9200，Sys / App 双登录 + 阿里云短信 |
| 业务服务 | `modules-system` / `modules-<biz>` | 9201 / 9202，包名 `com.<org>.*` |
| 监控 | `visual-monitor` | 9100 |
| 前端 | Vue3 + Vite + Element Plus + Pinia + Tailwind + ECharts | RuoYi-Vue3 3.6.5；Vue 3.4.31 / Vite 5.4 / EP 2.7.6 |
| 小程序 | uni-app CLI + Vue3 + Vite + TS | 产物 `dist/dev/mp-weixin` |
| 缓存 | Redis | 7.4，密码鉴权 |
| 对象存储 | MinIO | 9000 API / 9001 控制台 |
| 关系库 | MySQL 8.0（RDS） | 业务主库；分析域可另配 GaussDB |
| 消息 / 调度 | Kafka、xxl-job、Seata、Sentinel | Kafka 供分析域；Sentinel 控制台 8718 |

## 后端架构

- 聚合工程 `<app>-backend`，模块：`gateway`、`auth`、`modules/modules-system`、`modules/modules-<biz>`、`visual/visual-monitor`。
- 复用层：`api/api-system`（Remote*Service + 共享 DTO）、`common/common-core|datascope|datasource|kafka|log|redis|seata|security|sensitive|swagger`。
- 服务端口与 jar：gateway 8080 / auth 9200 / modules-system 9201 / modules-<biz> 9202；`finalName=${project.artifactId}`，jar 名即模块名。
- 配置：每个服务单一 `bootstrap.yml`，`active: ${PROFILE:dev}`；Nacos discovery/config 均写 `namespace: ${spring.profiles.active}`，并带 `server-addr: ${NACOS_SERVER_ADDR:...}`；`shared-configs: application-${spring.profiles.active}.yml`。
- 业务：`modules-system` 管用户/角色/菜单/部门/岗位/字典/参数/通知/日志/在线用户/应用/接口/供应商/集团/区域/OpenApi；`modules-<biz>` 按域组织 mapper（如售后、App、看板、设备、故障、小程序、监控、运维、PC、统计、用户），含 Gauss/双数据源与 xxl-job 任务。
- 认证：`auth` 提供 `TokenController`（PC 登录）、`AppTokenController`（小程序 token）、`AppSmsController`（短信）；网关做 Token 校验与白名单。
- 启动/停止脚本：`sql_parts/script_parts/{start,stop,restart}.sh`，`PROFILE` 只允许 dev|test。

细节见 `references/backend.md`。

## 前端架构

- 工程 `<app>-frontend`（`name: ruoyi` 3.6.5），RuoYi-Vue3：Vue 3.4.31 / Vite 5.4 / Element Plus 2.7.6 / Pinia / Tailwind 4 / ECharts 5.5 / monaco。
- 页面 `views/` 按业务域组织，示例：首页看板 `dashboard`、`device`（设备列表、型号、通信模块、续费、项目、调拨）、`fault`（告警规则、自定义告警、故障工单、知识库、实时故障、工况回放）、`afterSale`（OTA 升级）、`operation`（指令、围栏、健康评估、工单、报废、质保）、`monitoring`（全局监控、监控大屏、实时数据）、`statistics`（统计报表）、`system`（系统设置、个人中心、隐藏页）、登录/注册/401/404。
- `src/` 分层：`api/<域>`（按业务域拆分，如 device、fault、operation、ota、project、statistic、system、dataCenter 等）、`components/`（RuoYi 通用 + `echarts/` + `<app>/{dashboard,device,monitoring}`）、`layout/`（Navbar/Sidebar/TagsView/Settings/AppMain）、`store/modules/{app,dict,permission,settings,tagsView,user}`、`directive/`（`v-hasPermi`/`v-hasRole`/`v-copyText`）、`hooks/`（按域复用的组合式函数，如 useDevice/useModel/useUnit）、`utils/{request,permission,auth,<app>,pdf,requestQueue}`、`plugins/{auth,cache,download,modal,tab}`、`config/<app>`、`mock/<app>`。
- 路由与权限：`router/index.js` 只放公共和隐藏路由（`/login`、`/register`、`/401`、字典/授权隐藏页等），业务菜单全部由后端菜单表下发，`permission.js` 在 `getInfo()` → `generateRoutes()` 后 `addRoute`，`/dashboard` 无权限时落到首个可访问菜单。
- 请求与导出：`utils/request.js` baseURL=`VITE_APP_BASE_API`，请求头 `Authorization: Bearer <token>`，`res.data.code || 200` 判断，401 弹重新登录，blob/arraybuffer 直返；POST/PUT 1s 内重复提交拦截；导出用 xlsx-js-style/file-saver/html2pdf。
- 样式：列表页以 `DeviceListView.vue` 为基准（左侧客户树 + `div.filter-bar` + 紧凑表格 + 固定分页 + `.op-btns`），系统设置用 `form.filter-bar` 四列网格；颜色变量 `--portal-*`、主色 `#4a7dff`。
- 构建：`vite.config.js` 输出 `static/js/[name]-[hash].js`，入口 `static/js/index-<hash>.js`；本机构建用 `vite.build.local.mjs` 覆盖 `minify: 'terser'`、`target: 'esnext'`、`terserOptions.maxWorkers: 0`；dev 端口 8081，`/api` 代理 gateway 8080，`/areas_v3` 代理 DataV 地图；生产构建 gzip 预压缩。发版流程由独立部署 skill 负责。

细节见 `references/frontend.md`。

## 小程序架构

- 工程 `<app>-miniapp`，uni-app 源码在 `src/`，产物 `dist/dev/mp-weixin`。
- 目录：`pages/{index,login,workbench,scan,battery,batch,stock,produce,aftermarket,maintain,mine}`、`api/{auth,user,dashboard,battery,batch,stock,produce,aftermarket,maintain}`、`components/TabBar.vue`、`mock/data.ts`、`utils/{request,figmaAssets}.ts`、`config.ts`、`pages.json`、`manifest.json`。
- 联调：`VITE_USE_MOCK` 开关 mock，`VITE_API_BASE` 指向 gateway；自动化用微信开发者工具 CLI（`--auto-port 9421`）+ `miniprogram-automator`。

细节见 `references/miniapp.md`。

## 登录与权限架构

- 后端 `auth` 模块：Sys 端 `sys_user` 与 App/C 端 `sys_user_app` 双体系，JWT 含 `user_key/aud/user_id/username`，Redis `login_tokens:{aud}:{userKey}` 会话（TTL 720min，剩余 ≤120min 续期），`pwd_err_cnt:{user}` 5 次锁 10 分钟。
- 端点：`/auth/login`（PC）、`/auth/app/staff/login`（小程序，aud=miniapp）、`/auth/app/*`（App，aud=app）、短信 `/auth/app/sms/send|verify`、图形验证码 `GET /code`。
- 网关认证：`AuthFilter` 依次做开放接口验签、内置匿名路径、Nacos 白名单、401、按 aud 路径隔离、Redis 会话校验、注入用户头；另有 `ValidateCodeFilter`、`BlackListUrlFilter`、`OpenApiRouteFilter`。
- RBAC：`sys_user/role/menu/dept/post` 及关联表，权限点为 `模块:资源:动作`，后端 `@RequiresPermissions` / `@InnerAuth` / `DataScope`，前端 `getInfo`/`getRouters` 动态菜单 + `v-hasPermi`/`v-hasRole` 按钮权限。
- 排查 401/403、按钮不显示、不同端令牌串用等见 `references/auth-permission.md`。

## 回归测试模板

- 固定 7 步流程 + 节点固定结构（flowStep/check/query/case/失败根因），覆盖接口、落库、验证 SQL 与 UI 回归。
- 产物约定：`regwork/regress_result.json`、`regwork/data_check.json`；HTML 报告按 10 节固定结构生成。
- `changes` 字段必须原样枚举 DDL 注释里的枚举值，不混写十进制与十六进制；交付前按自检清单核对。
- 细节见 `references/regression-test-template.md`，报告骨架见 `assets/report-template.md`。

## 中间件与数据

- 每个环境一套 namespace（如 `dev`、`test`），共享配置放 `application-<profile>.yml`，服务级配置放 `<服务名>-<profile>.yml`。
- 中间件接入：Nacos（注册+配置+Sentinel 规则持久化）、Redis（缓存/会话）、MinIO（文件）、MySQL RDS（业务主库）、GaussDB + Kafka（分析域）、xxl-job、Seata。
- 数据库口令、内网地址、环境拓扑由部署类 skill 维护，不写入本模板。

细节见 `references/middleware-data.md`。

## 复用搭建新系统

1. 复制骨架：后端以 RuoYi-Cloud 聚合结构建 `gateway/auth/modules/<业务>/api/common`，前端用 RuoYi-Vue3，小程序用 uni-app CLI 模板。
2. 改标识：包名、artifactId、`spring.application.name`、Nacos namespace、端口按新系统统一规划。
3. 建配置：Nacos 建 `dev`/`test` namespace，导入 `application-<profile>.yml` 与 `<service>-<profile>.yml`。
4. 建库：RDS 建业务库，按 `sql_parts` 初始化菜单/字典/权限；前端业务路由全部由菜单表驱动。
5. 保留构建约束：本机打包前切 JDK 21，前端保持 terser/esnext/maxWorkers:0，避免 DLP 与 esbuild 问题。
6. 逐项核对 `references/new-system-checklist.md`。

## 构建与复用坑

- 本机默认 `JAVA_HOME` 可能是 JDK 8，Maven 报 `invalid target release: 17`；构建前指向 JDK 21（例如 IntelliJ JBR）。
- 前端禁用 esbuild 压缩、禁用 worker 并发；构建前设 `NODE_OPTIONS=--max-old-space-size=8192`。
- 本机 DLP 透明加密会把 `.pom`/`.cs`/`.html` 等读成 `%TSD-Header-###%` 密文，遇到时按部署 skill 的 DLP 处理流程操作。
- 后端命名、端口、包与配置约定汇总在 `references/backend.md`，不要各服务自行发明。

## 参考文件

- `references/backend.md`：模块结构、bootstrap.yml 模板、网关能力、业务域划分。
- `references/frontend.md`：依赖、Vite 配置与插件、src 分层、业务页面矩阵、布局、组件图表、API 域、路由/权限/请求/样式/导出约定。
- `references/miniapp.md`：小程序工程骨架、页面域、请求与会话、联调与自动化、通用蓝图。
- `references/middleware-data.md`：Nacos/Redis/MinIO/MySQL/GaussDB/Kafka 接入方式。
- `references/auth-permission.md`：登录令牌、多端隔离、网关 `AuthFilter`、RBAC 权限点与排查。
- `references/regression-test-template.md`：回归测试固定流程、节点结构、报告产物与常见坑。
- `assets/report-template.md`：回归测试结果 JSON 与 HTML 报告骨架模板。
- `references/new-system-checklist.md`：复用这套技术栈建新系统的检查清单。
