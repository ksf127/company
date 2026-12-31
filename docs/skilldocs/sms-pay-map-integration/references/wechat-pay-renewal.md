# 续费管理（微信支付 V3 + 履约）

覆盖微信支付 V3 商户接入、mock/真实模式切换、订单与履约状态机、定时补偿、缓存、C 端/后台接口与已知缺口。
运营商充值网关（移动/联通/本地兜底）见 `operator-gateways.md`。

## 1. 需要什么

- 已认证的微信支付商户号 `mchId`，以及关联的小程序 AppID（C 端 JSAPI；后台 Native 支付也需要绑定 AppID）。
- 产品权限：Native 支付（后台扫码）、JSAPI 支付（C 端小程序）、退款（按需）——通过商户平台产品中心开通。
- APIv3 密钥：32 字节字符串，写入 `wechat.pay.api-v3-key`。
- 商户 API 证书：私钥文件 `apiclient_key.pem`（`private-key-path`）与商户证书序列号（`merchant-serial-number`）。
- 微信支付平台证书/平台公钥：`platform-cert-path`，用于回调验签；未配置时后端会跳过验签并打 warn。
- 公网可访问的 HTTPS 回调地址：`notify-url`，示例 `https://<gateway>/device/renewal/order/notify`；网关必须放行该路径。
- C 端真实 JSAPI 还需要小程序 `openid`（`wx.login` → `code2session`）及前端 `uni.requestPayment`，若仓库两端都未实现见「问题」。
- 数据与运行组件：
  - MySQL 表：`dev_renewal`（设备续费快照）、`dev_renewal_order`（订单头）、`dev_renewal_order_item`（订单明细）、`biz_renewal_price`（主体×套餐×价格）。
  - Redis：在线设备集合与卡状态缓存。
  - Nacos、gateway、业务服务（9202）；定时任务依赖业务服务进程内的 Spring 调度。
  - 管理后台 `<app>-frontend` 与 C 端小程序 `<app>-miniapp-c`。

## 2. 怎么申请（以控制台为准）

1. 在微信支付商户平台注册并认证商户，绑定小程序 AppID（产品中心 → AppID 账号管理，具体菜单以控制台为准）。
2. 产品中心开通 Native 支付、JSAPI 支付、退款（按需）。
3. 账户中心 → API 安全：设置 APIv3 密钥；申请商户 API 证书并保存私钥与序列号；获取微信支付平台证书/平台公钥文件（路径、下载方式以控制台为准，待确认）。
4. 将证书放到服务器安全目录（权限最小化），配置 Nacos；不要把证书内容或私钥提交到仓库。
5. 配置公网 HTTPS `notify-url`，并在 Nacos `security.ignore.whites` 加入 `/device/renewal/order/notify`（很多历史快照缺失，真实回调会被 401 拦截）。
6. C 端 JSAPI 还需在小程序后台关联商户号、配置支付授权目录等（以控制台为准，待确认），并在代码侧补齐 openid 获取与 `uni.requestPayment`。

## 3. 环境搭建

### 3.1 Nacos 配置（`wechat.pay` 段）

```yaml
wechat:
  pay:
    enabled: false                 # 真实支付必须改为 true
    mock-enabled: true             # 真实支付必须改为 false
    app-id: ${WECHAT_PAY_APP_ID:<wx-app-id>}
    mch-id: ${WECHAT_PAY_MCH_ID:<mch-id>}
    api-v3-key: ${WECHAT_PAY_API_V3_KEY:<api-v3-key>}
    merchant-serial-number: ${WECHAT_PAY_MCH_SERIAL_NO:<merchant-cert-serial>}
    private-key-path: ${WECHAT_PAY_PRIVATE_KEY_PATH:/secure/path/apiclient_key.pem}
    platform-cert-path: ${WECHAT_PAY_PLATFORM_CERT_PATH:/secure/path/wechatpay_platform_cert.pem}
    notify-url: ${WECHAT_PAY_NOTIFY_URL:https://<gateway>/device/renewal/order/notify}
```

- `WechatPayProperties` 前缀 `wechat.pay`。
- 历史快照中没有 `wechat.pay` / `renewal` 段时，默认 `enabled=false`、`mock-enabled=true`，运营商网关禁用并回退 LOCAL；本地联调可直接用 mock。

### 3.2 mock 模式（默认）

- 判定：`WechatPayServiceImpl.isMock() = !enabled && mockEnabled`。因此 `enabled=false` 且 `mockEnabled=true` 才是 mock；生产必须 `enabled=true` 且 `mockEnabled=false`。
- mock 返回值：Native `mock://renewal-pay/{outTradeNo}`；JSAPI `mock-prepay-{outTradeNo}`；退款 `mock-refund-{no}`；查询统一 `NOTPAY`；`parseNotify` 直接返回 body。
- 后台流程：`POST /device/renewal/order/create` 返回 mock 二维码串 → 调 `POST /device/renewal/order/mock-pay` 标记支付成功 → 前端轮询 `GET /device/renewal/order/status` 会顺带触发 `fulfillOrder`；即使不轮询，`RenewalOrderJob.fulfillPendingOrders` 每分钟补偿。
- C 端流程：`POST /app/payment/recharge` 在 `isMock()` 时直接 `updatePaySuccess` 并触发 `fulfillOrder`，不会调用微信预下单，也不会调起微信支付。

切真实支付前检查：
- `wechat.pay.enabled=true`、`mock-enabled=false`；
- appId / mchId / apiV3Key / merchantSerialNumber / privateKeyPath 齐全；
- `platform-cert-path` 已配置；
- `notify-url` 公网 HTTPS 可达，Nacos whites 含 `/device/renewal/order/notify`；
- cert 文件路径对进程可读。

### 3.3 网关与路由

- `/device/**` → 业务服务，保留路径，续费接口外部即 `/device/renewal/...`。
- `/app/payment/**` → 业务服务且 `StripPrefix=1`，C 端外部 `/app/payment/recharge` 对应内部 `/payment/recharge`。
- 回调 `/device/renewal/order/notify` 必须在 Nacos `security.ignore.whites` 中放行。

### 3.4 定时任务（`RenewalOrderJob`）

| 方法 | cron | 作用 |
|---|---|---|
| `closeExpiredOrders` | `0 */5 * * * ?` | 关闭超时未支付订单 |
| `fulfillPendingOrders` | `0 * * * * ?` | 补偿已支付待履约订单 |
| `syncProcessingOrders` | `20 */2 * * * ?` | 同步处理中明细（每明细 `SYNC_IDLE_MINUTES=2` 分钟查一次终态） |
| `refreshRenewalOnlineCache` | `${renewal.cache.online-refresh-cron:0 */2 * * * ?}` | 刷新在线设备缓存 |
| `refreshRenewalCardStatusCache` | `${renewal.cache.card-refresh-cron:0 */30 * * * ?}` | 刷新卡状态缓存 |
| `syncRefundProcessingItems` | `0 */5 * * * ?` | 退款中对账 |

### 3.5 履约状态机与缓存

- 订单：`pay_status=1` 才允许履约；`fulfill_status` 0→1 占位防并发、可续跑；明细 `item_status` 2/3 跳过，1 且已有 `operatorOrderNo` 视为等待生效。
- 履约失败：`rechargeWithRetry` 最多立即重试 3 次；仍失败记录原因，不自动退款，后续人工重试或退款。
- 成功：写 `dev_device.sim_expire_time`、upsert `dev_renewal` 快照、`renewalCacheService.updateCardStatus(deviceId, 3)`。
- 续期时长：`extend` 按 packageType 1→+月、2→+3×月、默认 +年。
- 缓存：`renewal:cache:online:deviceIds`（TTL 默认 5 分钟，数据源失败保留旧缓存）、`renewal:cache:card:status`（deviceId→3 使用中/4 已停机/5 已销户，TTL 默认 40 分钟，单卡失败保留旧值）。

### 3.6 订单与支付接口

后台 `/device/renewal/order`：

| 接口 | 说明 |
|---|---|
| `POST /preview`、`POST /create` | 预览 / 下单；微信 Native 返回 `code_url` |
| `GET /status` | 已支付未履约时触发履约，前端轮询用 |
| `PUT /cancel` | 取消未支付订单 |
| `POST /mock-pay` | 仅 mock 模式，标记支付成功 |
| `GET /list`、`GET /detail` | 列表 / 详情，按数据权限过滤客户 |
| `POST /retry`、`POST /refund` | 人工重试 / 退款（需权限 `device:renewal:refund`，按 itemIds 逐台全额退款） |
| `POST /device/renewal/order/notify` | 微信回调：读取 `Wechatpay-Timestamp / Nonce / Signature / Serial` 和 body；成功返回 `{code:SUCCESS,message:成功}`，异常返回 500 `{code:FAIL}` 触发微信重试 |

- `list/detail/retry/refund` 都按 `userDeptTreeService.listVisibleCustomerIdsByDataScope()` 做客户数据权限过滤。
- 下单约束（`RenewalOrderServiceImpl`）：
  - `preview/create` 要求 `agree=true`、`years` 1~5；
  - 设备校验含 ICCID 必须匹配 `^89[0-9]{17,18}$`、不可为已报废/未启用、ICCID 不可重复绑定、卡状态 5（已销户）拒绝续费；
  - `create` 写订单头：单台 `orderType=1`、多台 `orderType=2`，`orderSource=1`，`payChannel=WECHAT_NATIVE`，`payerType=1`，30 分钟过期，`orderNo=CZ+yyMMddHHmmss+6位随机`；
  - 明细 `packageType=3`、按运营商/年限取 `operatorPlanCode`（联通 `operatorRenewalMode=1`）；
  - 快照字段（packSerialNo/modelId/modelName/orgId/orgPath/projectId）缺失时 `snapshotFlag=1` 不阻断；调用 `wechatPayService.createNative` 写 prepayId/codeUrl。

C 端 `/app/payment`（网关外部路径）：

| 接口 | 说明 |
|---|---|
| `GET /app/payment/packages?batteryId=` | 取 `reserve_int1=2`、上架 `is_visible=1`、价格>0 的年/季/月套餐（流量暂不支持），名称 `duration+unit`，年套餐 `duration=2` 标 recommended |
| `GET /app/payment/current-plan` | 取 `dev_renewal.package_expire_time` |
| `GET /app/payment/records` | 按登录 userId 查记录 |
| `POST /app/payment/recharge` | 校验电池归属（如 `WarrantyDevice.bindPhone == 登录手机号`），取 `biz_renewal_price`；套餐口径 biz 1年/2季/3月/5流量 → item 1月/2季/3年；订单 `orderSource=2`、`payerType=2`、`payChannel=WECHAT_JSAPI`、30 分钟过期、同款订单号；`openid = paymentReuseMapper.selectAppOpenid(userId)`；mock 时直接支付成功并履约；非 mock 且 openid 非空才 `createJsapi` 写 prepayId；openid 为空既不预下单也不报错，仍返回 `{success:true, orderId, orderNo}` |

### 3.7 套餐与价格配置

- 后台接口维护：`/device/renewal/package-setting`、`/dept-package-setting`、`package-options`、`platform-price`、`package-types`、`c-package-setting`（C 端套餐）、`customers`。
- 订单金额计算：`preview/create` 优先取 `deviceRenewalService.listPackageOptions(customerId)`，没有客户配置时用平台价 `platformPrices[years-1]`。

## 4. 已知问题（务必先读）

- **真实回调会被网关拦截（必须修）**：若 Nacos `security.ignore.whites` 与内置 `ANONYMOUS_PATHS` 都没有 `/device/renewal/order/notify`，微信回调 401，订单永远停在未支付。接真实支付前必须加入 whites。
- **回调只改 `pay_status`**：支付成功后履约是异步的，依赖 `GET /status` 前端轮询 + `RenewalOrderJob`（每分钟补偿、每 2 分钟同步处理中、每 5 分钟关超时单/退款对账）；只等回调不会立刻完成充值。
- **平台证书缺失会跳过回调验签**：`WechatPayServiceImpl.parseNotify` 在 `platform-cert-path` 为空时跳过验签并 warn，生产必须配置平台证书/公钥，避免伪造回调。
- **履约失败不自动退款**：最多立即重试 3 次，失败仅记录原因；需要人工 `POST /retry` 或 `POST /refund`（权限 `device:renewal:refund`），退款按 item 逐台全额退。
- **mock 误用会导致「不付款也成功」**：`isMock()` 仅在 `enabled=false && mock-enabled=true` 时成立；生产必须 `enabled=true` 且 `mock-enabled=false`，并核对日志/配置。C 端 mock 下 `recharge` 直接标记支付成功并履约。
- **C 端真实微信支付链路常未闭环（重要缺口）**：若 C 端工程没有 `wx.login` / `uni.requestPayment` / openid 获取逻辑，充值页仅 `await recharge(...)` 后直接跳成功页；后端在 openid 为空时既不调 `createJsapi` 也不报错，返回 `success:true`，订单实际保持未支付；`/auth/app/login/wechat` 仍是占位。跑通真实 JSAPI 需：登录时 `wx.login` 换 openid 落库（供 `selectAppOpenid`），充值后用 `prepay_id` 调 `uni.requestPayment`，并轮询订单状态/等待履约。
- **运营商未配凭据会静默回退 LOCAL**：见 `operator-gateways.md`；排查看明细 `operatorOrderNo` 是否 `LOCAL-` 前缀以及 warn 日志。
- **下单校验**：`agree=true`、`years` 1~5、ICCID 必须 `^89[0-9]{17,18}$`、设备不得已报废/未启用、ICCID 不可重复绑定、卡状态 5 已销户拒续；造数 ICCID 必须合法（如 `'8986' + 16 位数字`）。
- **`dev_renewal` upsert 历史缺陷**：该表没有 `device_id` 唯一键，早期用 `ON DUPLICATE KEY` 会重复插行；应改为先 `updateRenewalSnapshotByDevice`（`is_deleted=0 AND device_id=#{deviceId}`）返回 0 再 `upsertRenewalSnapshot`。不要再改回只靠 `ON DUPLICATE KEY`。
- **权限与数据范围**：`DeviceRenewalController` 权限 `device:renewal:list/export/recharge/stop/setting`；`RenewalOrderController` 的退款需 `device:renewal:refund`；列表/详情/重试/退款按数据权限过滤客户，前台看不到别家订单属于预期。
- **缓存会短暂过期**：在线集合 TTL 5 分钟、卡状态 TTL 40 分钟，数据源失败会保留旧值，页面状态可能滞后；刷新任务未跑时缓存不会更新。
- **定时任务必须在业务服务内启用**：若调度未生效，已支付订单不会自动补偿履约、超时单不会关闭。
- **历史接口**：`PUT /device/renewal/recharge` 已 `@Deprecated`，只是 1~20 年本地兜底；新流程走订单支付 + 履约。
- **C 端套餐口径**：`biz_renewal_price` 的 1年/2季/3月/5流量映射为明细 1月/2季/3年；流量套餐暂不支持，配置套餐时注意 `reserve_int1=2`、`is_visible=1`、`price>0` 三个筛选条件。

## 5. 代码索引

### 5.1 后端（`<app>-backend/modules/modules-<biz>/src/main/java/com/<org>/<biz>/device`）

| 内容 | 位置 |
|---|---|
| 微信配置 | `wechat/WechatPayProperties.java`（`@ConfigurationProperties("wechat.pay")`） |
| 微信 V3 实现 | `wechat/WechatPayServiceImpl.java`（纯 JDK HttpClient：Native/JSAPI/查询/退款/回调验签+AES-GCM/mock） |
| 支付回调 | `controller/RenewalPayNotifyController.java`（`POST /device/renewal/order/notify`） |
| 履约服务 | `service/RenewalFulfillService.java`（`fulfillOrder`、`rechargeWithRetry`、`syncProcessing`、`fulfillPending`、`manualRetry`、`extend`） |
| 订单接口 | `controller/RenewalOrderController.java`（`/device/renewal/order/preview|create|status|cancel|mock-pay|list|detail|retry|refund`） |
| 订单逻辑 | `service/impl/RenewalOrderServiceImpl.java`（preview/create/getStatus/handlePayNotify/list/detail/retry/refund/mockPay） |
| 定时任务 | `job/RenewalOrderJob.java`（6 个任务，见 3.4） |
| 缓存 | `renewal/RenewalCacheService.java`、`renewal/RenewalCacheProperties.java` |
| 后台续费管理 | `controller/DeviceRenewalController.java`（`/device/renewal`，权限 `device:renewal:*`） |
| 退款 | `service/RenewalRefundService.java` |
| 续费基础服务 | `service/impl/DeviceRenewalServiceImpl.java`、`mapper/DeviceRenewalMapper.java`、`domain/*Renewal*` |
| Mapper XML | `modules/modules-<biz>/src/main/resources/mapper/<biz>/device/DevRenewalOrderMapper.xml`、`DevRenewalOrderItemMapper.xml` |
| C 端支付 | `.../device/app/controller/AppPaymentController.java`（`/payment`）、`.../device/app/service/impl/AppPaymentServiceImpl.java`、`.../device/app/mapper/AppPaymentReuseMapper`（`AppPaymentReuseMapper.xml`） |

### 5.2 前端与小程序

| 内容 | 位置 |
|---|---|
| 续费接口封装 | `<app>-frontend/src/api/device/renewal.js` |
| 续费页面 | `<app>-frontend/src/views/device/DeviceRenewalView.vue`、`RenewalOrderTab.vue` |
| C 端支付 API | `<app>-miniapp-c/src/api/payment.ts`（`getPackages/getCurrentPlan/recharge/getPayments`，带 USE_MOCK 分支） |
| C 端充值页 | `<app>-miniapp-c/src/pages/mine/recharge-plans.vue`（目前只调 `recharge` 后跳成功页）、`wallet.vue`、`recharge.vue`、`payments.vue`、`recharge-success.vue` |
| C 端环境变量 | `.env.development`（`VITE_API_BASE=http://127.0.0.1:8080`、`VITE_USE_MOCK=false`）、`.env.production`（`VITE_API_BASE=https://<domain>/api`） |
