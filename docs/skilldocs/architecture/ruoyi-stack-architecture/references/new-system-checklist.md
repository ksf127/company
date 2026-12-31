# 新系统落地检查清单

基于本模板搭建新系统时逐项勾选；未完成项写进待办，不跳过。

## 1. 骨架与标识

- [ ] 后端聚合工程 `<app>-backend`：`gateway`、`auth`、`modules/modules-system`、`modules/modules-<biz>`、`visual/visual-monitor`、`api/api-system`、`common/*`
- [ ] 基础包名统一为 `<org>.<app>.*`，无遗留旧包名
- [ ] artifactId / `spring.application.name` / jar 名（`finalName=${project.artifactId}`）三者一致
- [ ] 前端工程 `<app>-frontend`（RuoYi-Vue3），小程序工程 `<app>-miniapp`（uni-app CLI）
- [ ] 端口规划：gateway 8080 / auth 9200 / system 9201 / 业务 9202 / monitor 9100，新增服务按段分配

## 2. Nacos 配置

- [ ] 建立 `dev`、`test` 两个 namespace
- [ ] 各服务只有单一 `bootstrap.yml`：`active: ${PROFILE:dev}`、`namespace: ${spring.profiles.active}`、`shared-configs: application-${spring.profiles.active}.yml`
- [ ] 导入 `application-<profile>.yml` 与 `<service>-<profile>.yml`
- [ ] 网关路由、白名单在 Nacos 中配置，未硬编码在代码里
- [ ] Sentinel 规则持久化到 Nacos

## 3. 数据库与中间件

- [ ] RDS 建业务库；`sql_parts/` 初始化菜单/字典/权限/业务数据
- [ ] 中间件就绪：Redis、MinIO、GaussDB + Kafka（如需分析域）、xxl-job、Seata
- [ ] 数据源口令与地址走配置/环境变量，未提交 Git
- [ ] 启动顺序确认：Nacos → Redis → MySQL → 后端服务
- [ ] 双数据源场景：`@DS` 标在 Mapper 接口，未用 `@Transactional` 包裹跨库查询

## 4. 认证与权限

- [ ] `auth` 双账号体系可用：`/auth/login`（PC）、`/auth/app/staff/login`（小程序）、`/auth/app/*`（App）
- [ ] 验证码与短信接口可用，Redis 会话 key 为 `login_tokens:{aud}:{userKey}`
- [ ] 网关 `AuthFilter` 生效：匿名路径 → 白名单 → 401 → aud 隔离 → 会话校验 → 注入用户头
- [ ] 菜单表初始化完成；前端业务路由由 `getRouters` 下发
- [ ] 超管账号已建，普通角色未配置通配权限
- [ ] 冒烟：三端正确登录 PASS、错误密码拒绝、无 token 401、跨端 token 串用被拦截

## 5. 前端与小程序

- [ ] `utils/request.js`：baseURL、Bearer 头、code 判定、401 处理、blob 直返、防重复提交
- [ ] 样式变量 `--portal-*` 与主色可用；列表页基准组件已落地
- [ ] 小程序 `VITE_USE_MOCK=false`、`VITE_API_BASE` 指向 gateway
- [ ] 小程序 `pages.json` 已注册全部页面；编译产物 `dist/dev/mp-weixin` 正常

## 6. 构建

- [ ] 本机 `JAVA_HOME` 指向 JDK 21；Maven 构建无 `invalid target release: 17`
- [ ] 前端本机构建使用 `vite.build.local.mjs`：`minify: 'terser'`、`target: 'esnext'`、`maxWorkers: 0`
- [ ] 构建前设 `NODE_OPTIONS=--max-old-space-size=8192`
- [ ] 生产构建 gzip 预压缩开启
- [ ] 若遇 DLP 透明加密密文（`%TSD-Header-###%`），按部署 skill 的 DLP 流程处理

## 7. 启动脚本与验收

- [ ] `sql_parts/script_parts/{start,stop,restart}.sh` 可用，`PROFILE` 仅允许 dev / test
- [ ] 启停验证：每个服务能独立启动、停止、重启
- [ ] 端到端冒烟：登录 → 关键业务接口 → 落库核对 → 页面可打开
- [ ] 回归产物路径约定 `regwork/regress_result.json`、`regwork/data_check.json` 已就绪
