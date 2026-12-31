# 运营商充值网关（移动 OneLink-CT V5 / 联通格物 CMP）

续费履约时按 ICCID 前缀识别运营商，调用对应运营商网关给 SIM 卡续套餐；网关未启用或凭据缺失时**静默回退 LOCAL**（只延长本地到期时间）。
`<app>`、`<biz>` 等为占位符。

## 1. 需要什么

- **中国移动 OneLink-CT V5**：`appid`、`password`、`base-url`（默认 `https://api.iot.10086.cn`）、`main-commodity`（0 物联卡个人 / 1 车联网个人，代码默认 1）、`plan-codes`（年限:packageType，默认 `1:1,2:3,3:5,4:7,5:7`）。需要运营商侧开通 API 权限与测试 ICCID（以运营商/平台为准）。
- **中国联通格物 CMP**：`appId`、`appSecret`、`openId`、`callbackUrl`、`planCodes`。请求签名 `token = SM3(appId + timestamp + transId + appSecret)`，需要平台侧分配凭据和回调地址（以平台为准）。
- **运营商识别**：按 ICCID 前 6 位，移动为 `898600/898602/898604/898607/898608`，联通为 `898601/898605/898606/898609`，其余回退 `LOCAL`。
- **套餐价格**：MySQL 表 `biz_renewal_price`，通过后台套餐/价格配置接口维护。

## 2. 怎么申请（以运营商平台为准）

1. 通过运营商客户经理或物联网开放平台申请续费 API 权限、分配 appid/password（移动）或 appId/appSecret/openId（联通）、配置 IP 白名单与测试卡（以运营商平台为准）。
2. 向运营商确认车联网/物联卡商品编码与 `packageType`/套餐编码映射，写入 `renewal.operator.cmcc.plan-codes` / `renewal.operator.cucc.plan-codes`。
3. 联通需提供可公网访问的 `callbackUrl`（如有回调校验）；移动无独立回调时依赖订单号轮询 `/v5/ec/query/business-processing-info`。
4. 先在测试 ICCID 验证查询卡状态、下单、同步结果，再切生产。

## 3. 环境搭建

### 3.1 Nacos 配置（`renewal.operator` 段）

```yaml
renewal:
  operator:
    cmcc:
      enabled: false
      base-url: https://api.iot.10086.cn
      appid: ${CMCC_IOT_APPID:<cmcc-appid>}
      password: ${CMCC_IOT_PASSWORD:<cmcc-password>}
      main-commodity: 1
      plan-codes: "1:1,2:3,3:5,4:7,5:7"
    cucc:
      enabled: false
      base-url: https://gwapi.10646.cn/api
      app-id: ${CUCC_IOT_APP_ID:<cucc-app-id>}
      app-secret: ${CUCC_IOT_APP_SECRET:<cucc-app-secret>}
      open-id: ${CUCC_IOT_OPEN_ID:<cucc-open-id>}
      callback-url: ${CUCC_IOT_CALLBACK_URL:https://<domain>/<path>}
      plan-codes: "<years:planCode,...>"
  cache:
    online-refresh-cron: "0 */2 * * * ?"
    card-refresh-cron: "0 */30 * * * ?"
```

- `RenewalOperatorProperties` 前缀 `renewal.operator`。
- 历史快照里可能没有 `renewal` 段，此时运营商网关禁用并回退 LOCAL。

### 3.2 移动 OneLink-CT V5（`CmccSimRechargeGateway`）

启用条件：`isEnabled() = cmcc.enabled && appid && password`。

| 接口 | 说明 |
|---|---|
| `GET /v5/ec/get/token?appid&password&transid&refresh=0` | 取 token，本地缓存并提前 60 秒刷新 |
| `GET /v5/ec/query/sim-basic-info?iccid` | 查卡基础信息 |
| `GET /v5/ec/order/gprspackage-order?msisdn&maincommoDity&packageType` | 下单续费套餐 |
| `GET /v5/ec/query/business-processing-info?orderNum` | 按订单号查处理结果 |
| `GET /v5/ec/query/sim-status?iccid` | 查卡状态 |
| `GET /v5/ec/change/sim-status?iccid&operType=0` | 停机 |

要点：
- 订单状态：`completed` 成功，`failed/aborted/cancelled` 失败，其他为处理中；返回 `FulfillResult.accepted(orderNum,...)` 表示已受理待生效。
- 卡状态映射：CT 1/2/6/7→3、4→4、8→5；PB 00/05/06/07→3、01/02→4、03→5。
- `status!="0"` 视为失败；`status=="12021"` 表示 token 过期，代码会自动刷新并重试一次。
- `transid = appid + yyyyMMddHHmmss + 8位随机`；GET 参数做 URLEncoder；HTTP 非 200 抛异常。
- `mainCommodity=1`（车联网个人）时 `packageType` 只能为奇数；默认映射 `1:1,2:3,3:5,4:7,5:7`。

### 3.3 联通格物 CMP（`CuccSimRechargeGateway`）

启用条件：`isEnabled() = cucc.enabled && appId && appSecret`。

- 签名：`token = SM3(appId + timestamp + transId + appSecret)`（`Sm3.java`）；请求 envelope `{app_id,timestamp,trans_id,token,data}`。
- 接口：
  - `/wsAddPlanInLastQueue/V1/1Main/vV1.1`（默认排队）；
  - `/wsAddPlanInBeginQueue/V1/1Main/vV1.1`（`operatorRenewalMode=2` 指定立即生效）；
  - `/wsGetTerminalDetails/V1/1Main/vV1.1`（查套餐/卡状态）；
  - `/wsEditTerminal/V1/1Main/vV1.1`（停机 `targetValue=DEACTIVATED_NAME`）。
- 成功码 `STATUS_OK="0000"`；套餐生效与停机为异步，后续靠定时同步。

### 3.4 路由与兜底

- `OperatorResolver` 按 ICCID 前缀判断运营商（见「需要什么」的前缀表）。
- `SimRechargeGatewayRouter` 在网关未启用/不存在时打 warn 并回退 `LocalSimRechargeGateway`；后者只做本地到期时间延长（返回 `LOCAL-{orderNo}`），停机也只改本地状态，不向运营商发请求。

## 4. 已知问题

- **运营商未配凭据会静默回退 LOCAL**：本地到期时间会变但运营商卡未真实充值；排查时看订单明细 `operatorOrderNo` 是否 `LOCAL-` 前缀以及 warn 日志。
- **CMCC 细节坑**：`mainCommodity=1` 时 `packageType` 必须奇数；`status=12021` token 过期仅自动刷新重试一次；`transid` 与时间格式固定；GET 参数需 URL 编码；HTTP 非 200 直接抛异常。
- **CUCC 细节坑**：SM3 拼接顺序必须 `appId + timestamp + transId + appSecret`；默认走排队接口，只有 `operatorRenewalMode=2` 才走立即生效接口；套餐生效/停机为异步，需要定时同步；成功码为 `0000`。
- **造数 ICCID 必须合法**：下单校验 ICCID 匹配 `^89[0-9]{17,18}$`，且需匹配运营商前缀才能命中真实网关，否则会走 LOCAL。
- **履约失败不自动退款**：网关报错最多立即重试 3 次，失败仅记录原因，需人工重试或退款（见 `wechat-pay-renewal.md`）。
- **定时同步依赖业务服务进程**：`syncProcessingOrders`（每 2 分钟）负责查处理中明细终态；调度未启用时已受理订单不会自动完成。

## 5. 代码索引

| 内容 | 位置 |
|---|---|
| 运营商配置 | `<app>-backend/modules/modules-<biz>/src/main/java/com/<org>/<biz>/device/renewal/RenewalOperatorProperties.java`（`renewal.operator`，cmcc/cucc） |
| 移动网关 | `.../device/renewal/CmccSimRechargeGateway.java` |
| 联通网关 | `.../device/renewal/CuccSimRechargeGateway.java`、`.../device/renewal/Sm3.java` |
| 运营商识别 / 路由 / 本地兜底 | `.../device/renewal/OperatorResolver.java`、`SimRechargeGatewayRouter.java`、`LocalSimRechargeGateway.java` |
| 履约服务 | `.../device/service/RenewalFulfillService.java`（`fulfillOrder`、`rechargeWithRetry`、`syncProcessing`、`fulfillPending`、`manualRetry`、`extend`） |
| 定时任务 | `.../device/job/RenewalOrderJob.java` |
