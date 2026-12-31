---
name: sms-pay-map-integration
description: 三块外部依赖能力的通用集成蓝图——阿里云短信验证码、微信支付 V3 续费/履约（含运营商充值网关）、百度地图 GL + 轨迹库（Gauss 宽表）。按「需要什么 → 怎么申请 → 环境搭建 → 已知问题 → 代码索引」组织，用于配置接入、联调与排查。不用于部署发版或页面样式开发。
---

# 外部能力集成：短信 / 续费支付 / 地图轨迹

本 skill 把三块外部依赖能力按「需要什么 → 怎么申请 → 环境搭建 → 已知问题 → 代码索引」整理；遇到相关需求直接跳到对应部分，再动手改代码或配置。
`<app>`、`<org>`、`<gateway>`、`<env>`、`<ak>` 等为占位符，落地时统一替换。

## 通用约定

- 工程角色：后端 `<app>-backend`（gateway 8080 / auth 9200 / system 9201 / business 9202），管理后台 `<app>-frontend`（Vue3 + Vite + Element Plus），C 端小程序 `<app>-miniapp-c`，管理端小程序 `<app>-miniapp`。
- 配置：Nacos 按 profile 隔离 namespace，`bootstrap.yml` 加载共享配置 `application-${profile}.yml`；本地启动参数常带 `--spring.cloud.nacos.discovery.namespace=<local-ns>`。Nacos 地址/账号来自环境变量，不在文档写死。
- 鉴权：网关 `AuthFilter` 内置匿名路径（如 `/auth/app/sms/**`）叠加 Nacos `security.ignore.whites`；新增免登录接口或支付回调时**必须同时检查内置列表和 Nacos whites**。
- 脱敏：文档与提交中只写 `${ENV_VAR:<placeholder>}` 或 `<placeholder>`，不写真实 AK/SK、商户密钥、证书、密码、地图 AK、测试手机号。历史快照目录（如 `.trae/tmp/`、旧 Nacos 导出文件）可能含明文测试凭据，**禁止复制到代码、文档或新配置**。
- 申请类步骤：代码能证明的配置项按代码写；控制台菜单、审核规则、权限策略名等代码无法证明的内容一律标注「以控制台为准 / 待确认」，不要编造。
- 环境坑：PowerShell 多语句或被策略拦截时写成独立 `.ps1` 用 `powershell -ep bypass -f`；DLP 透明加密文件（部分 `pom.xml` 等）直接读可能乱码，改用 Grep 确认；仓库根目录若有不可读的临时文件，检索时指定子目录。
- 部署：本 skill 只负责业务配置、外部账号与代码联调；发布发版由独立的部署类 skill 负责。
- 验证闭环：先确认开关（短信 `aliyun.sms.enabled`、支付 `wechat.pay.enabled/mock-enabled`、地图 `VITE_BAIDU_MAP_AK` 与 `<app>.telemetry.enabled`），再确认配置被 Nacos 生效，最后查日志和落库/页面结果。

## 三块能力速查

| 能力 | 关键开关 | 核心入口 | 详细参考 |
|---|---|---|---|
| 阿里云短信验证码 | `aliyun.sms.enabled`（默认 false） | `POST /auth/app/sms/send|verify|login|register|password/reset` | `references/aliyun-sms.md` |
| 微信支付 V3 + 续费履约 | `wechat.pay.enabled` / `mock-enabled` | `/device/renewal/order/*`、`/app/payment/*` | `references/wechat-pay-renewal.md` |
| 运营商充值网关（移动/联通） | `renewal.operator.cmcc/cucc.enabled` | 履约时按 ICCID 路由，缺省回退 LOCAL | `references/operator-gateways.md` |
| 百度地图 GL + 轨迹 | `VITE_BAIDU_MAP_AK`、`<app>.telemetry.enabled` | `/monitor/screen/*` | `references/map-track.md` |

## 最小联调检查清单

- **短信**：开通号码认证 → 配置签名与 5 个模板 → 注入 AK/SK → 网关放行 `/auth/app/sms/**` → 调 `/auth/app/sms/send`。
- **续费**：本地先用 mock（`enabled=false` + `mock-enabled=true`）跑通下单/履约；真实支付必须 `enabled=true`、`mock-enabled=false`、配置证书与公网 `notify-url`，并把 `/device/renewal/order/notify` 加入 whites；运营商凭据缺失会静默回退 LOCAL。
- **地图**：申请浏览器端百度 AK 并配 Referer → 三套 env 分别注入 `VITE_BAIDU_MAP_AK` → 配 Gauss 数据源与 `<app>.telemetry.enabled=true` → 确认坐标口径 WGS84 → BD09 转换已生效。

## 跨领域避坑（先看这几条）

| 坑 | 处理 |
|---|---|
| 新接口/回调过网关 401 | 匿名路径要两处同步：`AuthFilter` 内置匿名列表 + Nacos `security.ignore.whites`；典型如支付回调 `notify` 漏配导致订单永远未支付 |
| mock 误用到生产 | 支付 `isMock() = !enabled && mock-enabled`；生产必须 `enabled=true` 且 `mock-enabled=false`，上线前核对配置与启动日志 |
| 凭据/密钥泄露 | 历史快照、提交过的 `.env*` 里出现真实 AK/SK、商户密钥、地图 AK、数据库密码时：文档中只留占位符，并提醒轮换与限制 Referer/权限 |
| 外部能力缺失时静默降级 | 运营商网关未启用会回退 LOCAL（只改本地到期时间，订单明细 `operatorOrderNo` 带 `LOCAL-` 前缀）；先看日志 warn 与单号前缀 |
| 坐标偏移 | 轨迹库存 WGS84、百度地图用 BD09，必须经 Convertor 批量转换（每批 10），不要直接传 |
| 配置改了不生效 | 确认 profile/namespace 正确、Nacos 配置已发布、服务已拉取；再看代码里的 `@ConfigurationProperties` 前缀是否匹配 |
| 文本/源码读成密文 | 可能是 DLP 透明加密；用 Grep 确认或用脚本读写并回读验证 |

## 参考文件

- `references/aliyun-sms.md`：阿里云号码认证服务短信验证码——账号与签名模板申请、Nacos 配置、网关路由与白名单、接口清单、已知问题、代码索引。
- `references/wechat-pay-renewal.md`：微信支付 V3 续费——商户证书与回调申请、mock 与真实模式、订单/履约状态机、定时任务、缓存、接口清单、已知缺口与代码索引。
- `references/operator-gateways.md`：运营商充值网关——移动 OneLink-CT V5 与联通格物 CMP 的申请、协议要点、状态映射、回退逻辑与排障。
- `references/map-track.md`：百度地图 GL + 轨迹库——AK 申请、前端动态加载、Gauss 数据源、坐标链路（WGS84↔BD09）、大屏聚合、围栏、已知问题、代码索引。
- `assets/config-template.yml`：三块能力的 Nacos 配置占位符模板（合并版）。
