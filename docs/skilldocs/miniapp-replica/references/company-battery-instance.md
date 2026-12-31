# Company 电池小程序实例与断言基线

> 所属 skill：`company-miniapp-replica`（见 [SKILL.md](../SKILL.md)）。
> 来源：2026-12-22 ~ 2026-12-28 回归（管理端管理员端 / 经销商端 / C 端）；接口+落库证据生成于 2026/12/22 10:12:08，按模块 SQL 结果生成于 2026/12/22 10:12:23，UI 截图为本轮 2026/12/28 11:21:34 重跑结果。
> 用途：回归时逐项对照的实例数据与 PASS 断言基线。

## 0. 实例总览

| 项 | 值 |
| --- | --- |
| 回归统计 | UI 84/84（管理员端 31、经销商端 31、C 端 22）· 登录鉴权 15/15 · 落库闭环 92/92 · 验证 SQL 26 条 / 9 模块 |
| 测试环境 | Windows · 本地后端（gateway 127.0.0.1:8080 / auth 9200 / system 9201 / lpb 9202）· 微信开发者工具 automator（管理端 ws://127.0.0.1:9421、C 端 ws://127.0.0.1:9420）· MySQL lev_test 直连核验 |
| 管理端项目与账号 | `company-bms-lpb-miniapp`：管理员端 `admin / Admin@1234`（超级管理员，roleType=admin）；经销商端 `store_py_a / Admin@1234`（经销商，roleType=dealer） |
| C 端项目与账号 | `company-bms-lpb-miniapp-c`：`13900000001 / Test@1234` |
| PC 后台 | `admin / Admin@1234` |
| 登录口径 | 用户密码登录走真实接口（C 端 `/auth/app/login/password`、管理端 `/auth/app/staff/login`）；扫码登录按用户确认模拟通过；三端登录与跨端鉴权实时校验 15/15 通过（2026/12/24 09:40:02） |
| 退换货口径 | 退货/换货的流转在后台系统处理（PC 受理/入库确认），小程序端负责提交申请与查看；本轮同时覆盖后台流转后的工单状态、节点与设备状态 |
| 约束声明 | 本次仅执行本机联调与回归测试，未进行任何发版/部署/上传/发布操作 |

补充说明：
- 用户提供的 `ewt_admin / Admin@1234` 经接口与数据库核实为内部管理员（roleType=admin，账号类型 internal，无接收方/发送方调拨记录），无法覆盖经销商端界面与入库记录数据；因此经销商端采用真实可登录经销商账号 `store_py_a`（大石门店A，roleType=dealer，接口返回 4 条入库记录）执行回归。
- 管理员端回归实际使用 `admin`（超级管理员），经销商端使用 `store_py_a`；两者均为管理端小程序项目 `company-bms-lpb-miniapp`。

本轮结论（原文）：
> 接口 + 落库闭环校验结论（92/92 通过）：共 92 项检查、0 项失败。
>
> 其余全部通过：绑定激活（activation_status == 0x01 激活成功、full_lifecycle_status == 0x04 已售出）、续费履约、售后（报修/退货/换货）、出入库、维保开/关的设备状态与生命周期写入均符合 DDL 注释；上一版报告中的设备状态未更新（DeviceMapper.xml updateFullLifecycleStatusByDeviceSn）缺陷已不复现（A-2-05：full_lifecycle_status == 0x05 维修中售后、A-3-05/A-4-05 == 0x06 待回收、A-3-11/A-4-11 == 0x01 已入库待售、S-04 == 0x02 出库中流转中、S-09 == 0x01 已入库待售 均验证通过）。

## 1. 完整流程步骤（15 环节）

按业务流转顺序给出 15 个环节；每个环节列出操作、预期（写入的表与状态）、对应接口落库校验 chips（点击可跳到「四、落库证据」对应行）与 UI 回归页面链接（点击可跳到「六、UI 回归」对应用例）。逐环节核对是否“对得上”。

### 步骤 1 · C 端注册 / 登录（C 端小程序）

- 操作：注册页发送短信验证码（/auth/app/sms/send scene=register）→ 注册账号 13966660001 登录（/auth/app/login/password）→ 修改密码 → 旧密码登录应失败 → 新密码登录成功；UI 侧登录页（真实密码登录 + 扫码按确认模拟）、首页、注册页、重置密码页逐页校验。
- 预期 / 落库：注册账号写入 sys_user_app（register_source == app-sms、status == '0' 正常、del_flag == '0' 存在、登录时间/登录 IP 更新）；修改密码后旧密码失效、新密码可登录；个人资料接口返回 13966660001；UI 登录页/首页/注册页/重置密码页渲染正常。
- 接口 + 落库校验：C-01 ✓、C-02 ✓、C-03 ✓、C-04 ✓、C-05 ✓、C-06 ✓、C-07 ✓
- UI 页面：C-18、C-19、C-20、C-00a、C-00b、C-01

### 步骤 2 · C 端扫码绑定激活（核心写入）（C 端小程序）

- 操作：扫设备码 → GET /app/battery/scan?sn=R18-SN-C 预检 → 扫码绑定页填写绑定用户名/手机号并上传 3 张照片 → POST /app/battery/bind {sn,userName,photos}。
- 预期 / 落库：dev_device（DEV-R18-C）：activation_status == 0x01 激活成功、full_lifecycle_status == 0x04 已售出、maintenance_status == 0x01 已开启、warranty_status == 0x01 有效、warranty_period_months == 60、terminal_phone == 13966660001、激活时间与质保起止写入；operation_warranty_device 插入记录（device_photo 3 张 URL 逗号拼接，status == 1 在保，activate_time 与设备表一致）；operation_warranty_activate_log 插入记录（customer_id == 307，激活时间一致）；operation_warranty_lifecycle 一次插入 2 条：DEVICE_ACTIVATE=设备激活、DEVICE_BIND=绑定终端（source_type=APP、event_status == 2 已完成/已入库、biz_type=DEVICE、terminal_type=BATTERY、operator=13966660001）。
- 接口 + 落库校验：B-01 ✓、B-02 ✓、B-03 ✓、B-04 ✓、B-05 ✓、B-06 ✓、B-07 ✓、B-08 ✓
- UI 页面：C-02、C-03、C-04

### 步骤 3 · C 端查看我的电池与详情 / 个人中心（C 端小程序）

- 操作：进入我的电池列表（/app/battery/list）、电池详情（/app/battery/detail/{id}），核对新绑定设备；我的、个人资料、修改手机号、充值套餐、钱包、修改密码、支付记录、客服/协议/关于等页面逐页校验。
- 预期 / 落库：列表与详情可见新绑定设备 R18-SN-C 及质保信息；个人中心/资料/修改手机号显示 13900000001；各页面渲染正常且有截图。
- 接口 + 落库校验：B-07 ✓、B-08 ✓
- UI 页面：C-02、C-03、C-05、C-06、C-07、C-12、C-13、C-15、C-16、C-17

### 步骤 4 · C 端续费管理（套餐 → 下单 → 模拟支付 → 履约）（C 端小程序 + 共享后台表）

- 操作：充值页选套餐（GET /app/payment/packages）→ 查看充值前当前套餐（未开通）→ 支付确认页 POST /app/payment/recharge {packageId:1,batteryId} → 模拟支付 → 支付成功页 → 钱包查看当前套餐/到期日（GET /app/payment/current-plan）→ 支付记录（GET /app/payment/records）。
- 预期 / 落库：复用后台表：dev_renewal_order（order_type == 1 单次充值/order_source == 2 微信小程序/payer_type == 2 小程序用户/payer_id=9/total_amount=88/pay_status == 1 已支付/fulfill_status == 2 全部成功/trade_state=SUCCESS/transaction_id=MOCK-{orderNo}）、dev_renewal_order_item（package_type == 3 年套餐88 元、expire_before=null、expire_after 2027-12-22 10:12:03、item_status == 2 成功、operator_order_no=LOCAL-{orderNo}、operator_code=0000）、dev_renewal（id=35、package_type == 0x03 年、recharge_type == 0x01 订购套餐、package_expire_time 与明细一致、last_order_id/last_pay_amount=88/last_renew_years=1/last_recharge_time/create_by=13966660001）、biz_renewal_price 配置 3 档套餐；C 端当前套餐更新为“年套餐”到期 2027-12-22，支付记录含订单号 CZ261222101202381042。
- 接口 + 落库校验：R-00 ✓、R-01 ✓、R-02 ✓、R-03 ✓、R-04 ✓、R-05 ✓、R-06 ✓、R-07 ✓、R-08 ✓
- UI 页面：C-08、C-09、C-10、C-11、C-14

### 步骤 5 · 管理端小程序登录与工作台入口（管理端小程序）

- 操作：ewt_admin / Admin@1234 登录（POST /auth/app/staff/login）→ 注入 token+sessionUser → 工作台首页总览（/dashboard/overview）/员工信息（/operation/staff/info）/经销商下拉/生产出货批次/调拨单列表；UI 侧首页数据总览、工作台、扫描设备、我的、设置、关于我们、修改手机号逐页校验。
- 预期 / 落库：登录返回 access_token（员工 id=196 系统管理员）；看板返回总览数据（stockRemain/dealerStock 口径 full_lifecycle_status IN (0x01,0x02) 即 0x01 已入库待售 + 0x02 出库中流转中；售出按 activation_time IS NOT NULL；经销商按 account_type=dealer 且 del_flag='0' 存在），本轮实跑值见落库证据 M-04；工作台可见生产工具（开关维保）、出入库、售后等入口。
- 接口 + 落库校验：M-01 ✓、M-02 ✓、M-03 ✓、M-04 ✓、M-05 ✓、M-06 ✓、M-07 ✓
- UI 页面：A-01、A-24、A-25、A-26、A-27、A-28、A-29

### 步骤 6 · 管理端电池列表 / 详情 / 检测报告 / 生产记录（管理端小程序）

- 操作：电池列表按 SN 搜索 R18-SN-C → 进入设备详情；UI 侧电池列表、电池详情、电池检测、检测报告、检测记录、生产记录逐页校验。
- 预期 / 落库：按 SN 搜索命中 DEV-R18-C；设备详情接口返回正常；电池列表/详情/检测/报告/生产记录页面渲染正常且有截图。
- 接口 + 落库校验：M-08 ✓、M-09 ✓
- UI 页面：A-02、A-03、A-04、A-05、A-06、A-07

### 步骤 7 · 管理端批处理检测（管理端小程序 + 设备实时数据）

- 操作：电池检测 → 批处理检测，发起 POST /operation/batch/check（设备需靠近/上报实时数据）。
- 预期 / 落库：返回 code=200 且生成 recordId，写 operation_batch_check_record（passed == 1 成功 / 0 失败）+ operation_batch_check_item（6 项明细，passed == 1 成功 / 0 失败）。实际：已通过，recordId=393707258530504709，设备 wyy001 / PACK-X7K2M9QP4LRX 的高斯实时数据正常读取并落库。原因为代码问题（check() 上的 @Transactional 使事务连接提前绑定 MySQL 主库，Mapper 的 @DS("gauss") 无法切换到高斯库，高斯方言 SQL 在 MySQL 上报语法错误且 queryRealtime catch 吞异常返回 null 导致误报“无实时数据”），已移除 check() 事务、仅落库使用 TransactionTemplate，保留 CAST(power AS INTEGER) 并新增错误日志。
- 接口 + 落库校验：BT-01 ✓
- UI 页面：A-04

### 步骤 8 · 管理端售后管理：一键报修（管理端小程序 + PC 后台处理）

- 操作：售后 → 一键报修，填设备号 deviceNo=R18-SN-REP + 故障类型 + 描述 + 2 张现场图片 → POST /operation/after-sale/create {ticketType:2}；随后 PC 后台受理 POST /operation/ticket/action {action:accept}。
- 预期 / 落库：写 operation_ticket（BX-261222-001，ticket_type == 2 一键报修、status == 1 待受理、source == 2 人工创建、priority == 2 中、images JSON 数组）；operation_ticket_node 新增 CREATE/创建工单、PC 受理后 status == 2 处理中 + ACCEPT/受理节点；operation_warranty_lifecycle 新增 DEVICE_REPORT_FAULT/设备报修（biz_type=WARRANTY, biz_id=工单 id, biz_no=BX- 单号, source_type=MINIAPP, event_status == 2 已完成/已入库, fault_type/fault_desc 落库）；dev_device.full_lifecycle_status == 0x05 维修中售后。
- 接口 + 落库校验：A-2-01 ✓、A-2-02 ✓、A-2-03 ✓、A-2-04 ✓、A-2-05 ✓、A-2-06 ✓、A-2-07 ✓、A-2-08 ✓、A-2-09 ✓、A-2-10 ✓
- UI 页面：A-13、A-14、A-15

### 步骤 9 · 管理端售后管理：退货（后台流转）（管理端小程序 + PC 后台处理）

- 操作：售后 → 退货，提交申请（ticketType:3, TH- 前缀, status=5, 1 张现场图）→ 写工单/节点/生命周期 → PC 后台入库确认（action:inbound）。
- 预期 / 落库：operation_ticket(TH-261222-001，ticket_type == 3 退货、status == 5 回收中) + operation_ticket_node(CREATE/创建工单) + operation_warranty_lifecycle(DEVICE_RETURN/设备退货，event_status == 2 已完成/已入库)；dev_device.full_lifecycle_status == 0x06 待回收；PC 入库确认后 status == 7 已完成、新增 WAREHOUSE/入库确认节点（operator=admin）、ADMIN 生命周期记录 DEVICE_RETURN，设备状态回归 0x01 已入库待售。
- 接口 + 落库校验：A-3-01 ✓、A-3-02 ✓、A-3-03 ✓、A-3-04 ✓、A-3-05 ✓、A-3-06 ✓、A-3-07 ✓、A-3-08 ✓、A-3-09 ✓、A-3-10 ✓、A-3-11 ✓
- UI 页面：A-16、A-14

### 步骤 10 · 管理端售后管理：换货（后台流转）（管理端小程序 + PC 后台处理）

- 操作：售后 → 换货，提交申请（ticketType:4, HH- 前缀, status=5, 2 张现场图）→ 执行换货页 → PC 后台入库确认（action:inbound）。
- 预期 / 落库：operation_ticket(HH-261222-001，ticket_type == 4 换货、status == 5 回收中) + operation_ticket_node(CREATE/创建工单) + operation_warranty_lifecycle(DEVICE_EXCHANGE/设备换货)；dev_device.full_lifecycle_status == 0x06 待回收；PC 入库确认后 status == 7 已完成 + WAREHOUSE/入库确认节点 + ADMIN 生命周期 DEVICE_EXCHANGE，设备状态回归 full_lifecycle_status == 0x01 已入库待售；换货执行页/回收页 UI 正常。
- 接口 + 落库校验：A-4-01 ✓、A-4-02 ✓、A-4-03 ✓、A-4-04 ✓、A-4-05 ✓、A-4-06 ✓、A-4-07 ✓、A-4-08 ✓、A-4-09 ✓、A-4-10 ✓、A-4-11 ✓
- UI 页面：A-17、A-18、A-19

### 步骤 11 · 管理端出入库：出库（管理端小程序）

- 操作：出入库 → 出库，选择设备 R18-SN-STK / 经销商提交 POST /operation/stock/outbound；UI 侧出入库管理、出库、出库记录逐页校验。
- 预期 / 落库：operation_ticket(CK-261222-001，ticket_type == 5 出库，DDL 注释 2/3/4 外代码扩展、status == 7 已完成、source == 2 人工创建、create_by=系统管理员) + operation_ticket_node(PROCESS/出库处理) + operation_warranty_lifecycle(DEVICE_ALLOCATE/设备分配, biz_type=TRANSFER, source_type=MINIAPP, event_status == 2 已完成/已入库)；dev_device.full_lifecycle_status == 0x02 出库中流转中。
- 接口 + 落库校验：S-01 ✓、S-02 ✓、S-03 ✓、S-04 ✓、S-05 ✓
- UI 页面：A-08、A-11、A-12

### 步骤 12 · 管理端出入库：入库（管理端小程序）

- 操作：出入库 → 入库，提交 POST /operation/stock/inbound；UI 侧入库、入库记录逐页校验。
- 预期 / 落库：operation_ticket(RK-261222-001，ticket_type == 6 入库（DDL 注释 2/3/4 外代码扩展）、status == 7 已完成、source == 2 人工创建、create_by == 系统管理员) + operation_ticket_node(WAREHOUSE/入库确认) + operation_warranty_lifecycle(DEVICE_TRANSFER_IN/调拨确认入库, biz_type=TRANSFER, source_type=MINIAPP, event_status == 2 已完成/已入库)；dev_device.full_lifecycle_status == 0x01 已入库待售。
- 接口 + 落库校验：S-06 ✓、S-07 ✓、S-08 ✓、S-09 ✓、S-10 ✓
- UI 页面：A-08、A-09、A-10

### 步骤 13 · 管理端维保：开启维保（管理端小程序）

- 操作：工作台/生产工具 → 开启维保，填设备号 R18-SN-MNT 与月数 months=12 POST /operation/maintain/open {deviceNo,months,reason}；开启维保记录页核对。
- 预期 / 落库：operation_warranty_device upsert 并设置 status == 1 在保、warranty_months=12、质保起止时间（与 dev_device 一致）；dev_device.maintenance_status == 0x01 已开启、warranty_status == 0x01 有效、warranty_period_months=12；operation_warranty_lifecycle.node_code=START_MAINTENANCE（开启维保，event_status == 2 已完成/已入库）；开启维保记录接口可查。
- 接口 + 落库校验：MT-01 ✓、MT-02 ✓、MT-03 ✓、MT-04 ✓、MT-05 ✓
- UI 页面：A-20、A-21

### 步骤 14 · 管理端维保：关闭维保（管理端小程序）

- 操作：工作台/生产工具 → 关闭维保 POST /operation/maintain/close {deviceNo,reason}；关闭维保记录页核对。
- 预期 / 落库：operation_warranty_device 清空质保时间/月数并 status == 2 已过保；dev_device.maintenance_status == 0x00 未开启、warranty_status == 0x02 已到期、质保字段清空；operation_warranty_lifecycle.node_code=STOP_MAINTENANCE（关闭维保）；关闭维保记录接口可查。
- 接口 + 落库校验：MT-06 ✓、MT-07 ✓、MT-08 ✓、MT-09 ✓、MT-10 ✓
- UI 页面：A-22、A-23

### 步骤 15 · 权限边界核对（C 端 / 管理端小程序 / PC 后台）（接口级校验）

- 操作：使用 C 端 app token、管理端 miniapp token、PC admin token 交叉访问对方专属接口。
- 预期 / 落库：C 端 token 访问 /system/user/list 返回 401「APP账号无权访问管理平台」；管理端 miniapp token 访问 /system/user/list 返回 401；PC admin token 访问管理端专属 /operation/device/list 返回 401「仅限管理端小程序账号访问」（AppAudInterceptor 仅允许 aud=miniapp）。
- 接口 + 落库校验：P-01 ✓、P-02 ✓、P-03 ✓
- UI 页面：无（接口级权限校验）

## 2. 续费管理专项（套餐 → 下单 → 模拟支付 → 履约落库）

套餐映射：C 端套餐接口 GET /app/payment/packages 返回 3 档：id=1 年套餐 88 元 / 12 月 → package_type=3；id=2 季套餐 25.9 元 / 3 月 → package_type=2；id=3 月套餐 9.9 元 / 1 月 → package_type=1（R-01 校验，配置来自 biz_renewal_price）。

本轮实跑链路（设备 R18-SN-C / DEV-R18-C，batteryId=393707241333858304）：充值前当前套餐“未开通”→ 选年套餐下单 POST /app/payment/recharge {packageId:1, batteryId} → 模拟支付成功 → 支付记录与当前套餐刷新。订单号 CZ261222101202381042，订单 id 3000202f28174ba0acfb42f2cb27a620。

落库同步：复用后台表 dev_renewal_order（order_type == 1 单次充值、order_source == 2 微信小程序、payer_type == 2 小程序用户、payer_id=9、device_count=1、renew_years=1、total_amount=88.00、pay_channel=WECHAT_JSAPI、customer_id=307、pay_status == 1 已支付、fulfill_status == 2 全部成功、trade_state=SUCCESS、transaction_id=MOCK-{orderNo}）；dev_renewal_order_item（item_id=30、package_type == 3 年、package_label=88元/1年、unit_price/pay_amount=88、expire_before=NULL、expire_after=2027-12-22 10:12:03、item_status == 2 成功、operator_order_no=LOCAL-{orderNo}、operator_code=0000）；dev_renewal（id=35、package_type == 0x03 年、recharge_type == 0x01 订购套餐、package_expire_time=2027-12-22 10:12:03、last_pay_amount=88、last_renew_years=1、create_by=13966660001）。

C 端页面：C-08、C-09、C-10、C-11、C-14（充值套餐选择 / 钱包当前套餐 / 充值确认 / 充值成功 / 支付记录）。

> 接口断言 9 项（R-00 ~ R-08，9/9 通过）见 §4「C端-续费」。

## 3. 用户补充说明逐项核对矩阵

| 模块 | 要求 / 条件 | 本轮核对结果（落库 / 接口实际值） | 结论 |
| --- | --- | --- | --- |
| C 端绑定激活 | 写入设备表 dev_device | ✔ B-03：DEV-R18-C（activation_status == 0x01 激活成功、full_lifecycle_status == 0x04 已售出、maintenance_status == 0x01 已开启、warranty_status == 0x01 有效、60 个月、terminal_phone == 13966660001） | 满足 |
| C 端绑定激活 | 插入设备维保信息表 operation_warranty_device（图片 URL 多张以逗号隔开） | ✔ B-04：id=393707241333858304，device_photo = 3 张 URL 英文逗号拼接，status == 1 在保，warranty_months == 60，activate_time 与设备表一致（2026-12-22 10:12:01） | 满足 |
| C 端绑定激活 | 插入激活日志表 operation_warranty_activate_log | ✔ B-05：id=393707242093027328，customer_id == 307，bind_user == R18回归用户，mac == A1:18:00:00:00:01，model_code == GAUSS-DEMO，activate_time=2026-12-22 10:12:01 | 满足 |
| C 端绑定激活 | 插入设备生命周期记录表 operation_warranty_lifecycle | ✔ B-06：2 条记录，DEVICE_ACTIVATE/DEVICE_BIND，source_type=APP、event_status == 2 已完成/已入库、biz_type=DEVICE、operator=13966660001 | 满足 |
| C 端绑定激活 | dev_device.activation_status == 激活成功0x01 | ✔ B-03：activation_status == 0x01 激活成功 | 满足 |
| C 端绑定激活 | dev_device.full_lifecycle_status == 0x04:已售出 | ✔ B-03：full_lifecycle_status == 0x04 已售出 | 满足 |
| C 端绑定激活 | 一次插入两条生命周期记录：DEVICE_ACTIVATE（设备激活） + DEVICE_BIND（绑定终端） | ✔ B-06：共 2 条，node_code 与 node_name 正确，reserve1=60 | 满足 |
| C 端绑定激活 | 激活时间一致：operation_warranty_activate_log / operation_warranty_device / dev_device | ✔ B-03/04/05：三表时间完全一致（2026-12-22 10:12:01） | 满足 |
| 管理端-售后 | 退货/换货/一键报修写入 operation_ticket | ✔ A-2/3/4-01~03：BX-261222-001 / TH-261222-001 / HH-261222-001，ticket_type == 2 一键报修/3（退货）/4（换货）、status == 1 待受理/5（回收中）、source == 2 人工创建、priority == 2 中、images JSON 数组 | 满足 |
| 管理端-售后 | 运维工单节点记录表 operation_ticket_node（CREATE/创建工单 + PC 处理节点） | ✔ A-2/3/4-04（CREATE）+ A-2-10（ACCEPT/受理）+ A-3-10、A-4-10（WAREHOUSE/入库确认） | 满足 |
| 管理端-售后 | 插入设备生命周期记录表（DEVICE_REPORT_FAULT / DEVICE_RETURN / DEVICE_EXCHANGE） | ✔ A-2-06、A-3-06、A-4-06（MINIAPP 来源，event_status == 2 已完成/已入库）+ A-3-11、A-4-11（ADMIN 入库确认生命周期） | 满足 |
| 管理端-售后 | 设备表状态变更：报修 → 0x05 维修中售后；退货/换货 → 0x06 待回收；PC 入库确认后回归 0x01 已入库待售 | ✔ A-2-05：full_lifecycle_status == 0x05 维修中售后、A-3-05/A-4-05：full_lifecycle_status == 0x06 待回收；A-3-11/A-4-11 入库确认后 full_lifecycle_status == 0x01 已入库待售 | 满足 |
| 管理端-出入库 | 运维工单表 operation_ticket（ticket_type == 5 出库/6（入库），status == 7 已完成，CK-/RK- 单号）+ 节点表（PROCESS/出库处理、WAREHOUSE/入库确认） | ✔ S-01/02/03（CK-261222-001）、S-06/07/08（RK-261222-001） | 满足 |
| 管理端-出入库 | 生命周期表：DEVICE_ALLOCATE=设备分配（出库）、DEVICE_TRANSFER_IN=调拨确认入库（入库） | ✔ S-05、S-10：biz_type=TRANSFER，biz_no 与工单号一致，event_status == 2 已完成/已入库 | 满足 |
| 管理端-出入库 | 设备表出入库状态变更：出库 → 0x02 出库中流转中、入库 → 0x01 已入库待售 | ✔ S-04 出库后 full_lifecycle_status == 0x02 出库中流转中；S-09 入库后 full_lifecycle_status == 0x01 已入库待售 | 满足 |
| 管理端-维保 | 开启维保：operation_warranty_device 设置质保时间；dev_device.maintenance_status == 0x01 已开启；生命周期 node_code == START_MAINTENANCE | ✔ MT-01~05（months=12，warranty_device status == 1 在保，质保起止与设备表一致；备注：维保生命周期 terminal_type/terminal_sn 为空，用户条件未要求） | 满足 |
| 管理端-维保 | 关闭维保：清空质保时间并 status == 2 已过保；maintenance_status == 0x00 未开启；生命周期 node_code == STOP_MAINTENANCE | ✔ MT-06~10（warranty_device status == 2 已过保且时间/月数清空，maintenance_status == 0x00 未开启、warranty_status == 0x02 已到期） | 满足 |
| 续费管理 | 复用后台表与数据（dev_renewal_order / dev_renewal_order_item / dev_renewal / biz_renewal_price） | ✔ R-00~08：C 端年套餐下单落后台三张表（order_type == 1 单次充值、order_source == 2 微信小程序、payer_type == 2 小程序用户、pay_status == 1 已支付、fulfill_status == 2 全部成功；item package_type == 3 年、item_status == 2 成功；dev_renewal package_type == 0x03 年/recharge_type == 0x01 订购套餐），到期顺延 12 个月（2027-12-22 10:12:03），C 端当前套餐/支付记录同步；套餐配置 3 档（年 88/季 25.9/月 9.9）经 R-01 校验 | 满足 |

核对结论：C 端绑定激活（B-01~B-08）、续费管理（R-00~R-08，年套餐实跑 + 3 档套餐配置校验）、管理端售后报修/退货/换货（A-2-01~A-2-10 / A-3-01~A-3-11 / A-4-01~A-4-11）、出入库（S-01~S-10）、维保开/关（MT-01~MT-10）的设备表状态、工单、节点与生命周期写入全部满足。

原 BT-01 批处理检测失败已定性为代码问题（事务内连接绑定主库导致 @DS("gauss") 不生效、高斯方言 SQL 打到 MySQL 报语法错误且异常被吞）并修复，本轮已通过；上一轮失败的 C-01 注册短信模板已修复并通过（/auth/app/sms/send scene=register code=200）。

备注：开启/关闭维保写入的 operation_warranty_lifecycle 记录中 terminal_type / terminal_sn 为空（用户核对条件未要求该字段）；维保主体、设备表状态与节点编码均已正确写入。

## 4. 接口 + 数据库落库闭环证据（92/92 通过）

测试数据：C 端绑定设备 DEV-R18-C / R18-SN-C（batteryId=393707241333858304）；管理端设备 R18-SN-REP / RET / EXC / STK / MNT（对应 DEV-R18-*）；员工账号 ewt_admin（id=196 系统管理员）。

证据时间：2026/12/22 10:12:08；证据文件 regwork/regress_both_result.json，SQL 查询结果文件 regwork/data_check.json。

说明：以下按模块列出本轮的接口断言与数据库查询实际值，可点击「五、按模块验证 SQL」中的 SQL 直接复核。

### C端-注册登录（7/7 通过）

| 编号 | 检查项 | 预期 | 实际（落库/接口） | 结果 | 备注 |
| --- | --- | --- | --- | --- | --- |
| C-01 | 注册页发送短信验证码 /auth/app/sms/send scene=register | code=200 正常下发验证码 | {"status":200,"code":200,"msg":"验证码已发送"} | PASS | 已修复：Nacos 已配置 register 短信模板（若触发 1 分钟频控需间隔重试） |
| C-02 | 注册账号登录 POST /auth/app/login/password | code=200 且返回 token | {"status":200,"code":200,"tokenLen":270,"user":{"nickname":"13966660001","mobile":"13966660001","id":"9","avatar":""}} | PASS |  |
| C-03 | C端修改密码 POST /auth/app/password/change | code=200 | {"code":200,"msg":null,"data":null} | PASS |  |
| C-04 | 旧密码登录应失败 | code!=200 | {"status":200,"code":500,"msg":"用户不存在/密码错误"} | PASS |  |
| C-05 | 新密码登录成功 | code=200 且返回 token | {"status":200,"code":200,"tokenLen":270} | PASS |  |
| C-06 | sys_user_app 注册/登录/改密字段核对 | user_name/nick_name/phonenumber=13966660001, register_source=app-sms, status == 0x00 正常, del_flag == 0x00 存在, login_ip=127.0.0.1, login_date 非空 | {"id":9,"user_name":"13966660001","nick_name":"13966660001","phonenumber":"13966660001","register_source":"app-sms","status":"0","del_flag":"0","token_version":9,"login_ip":"127.0.0.1","login_date":"2026-12-22 10:11:54","create_time":"2026-12-18 09:02:43","update_time":"2026-12-22 10:11:54"} | PASS |  |
| C-07 | C端个人资料 GET /app/user/profile | code=200 且包含 13966660001 | {"code":200,"msg":null,"data":{"nickname":"13966660001","mobile":"13966660001","id":"9","avatar":""}} | PASS |  |

### C端-绑定激活（8/8 通过）

| 编号 | 检查项 | 预期 | 实际（落库/接口） | 结果 | 备注 |
| --- | --- | --- | --- | --- | --- |
| B-01 | 扫码预检 GET /app/battery/scan?sn=R18-SN-C | code=200 | {"msg":"操作成功","code":200,"data":{"sn":"R18-SN-C","model":"GAUSS-DEMO","name":"R18-SN-C","activated":false,"bound":false,"boundByOther":false,"months":0,"expiryDate":""}} | PASS |  |
| B-02 | 绑定 POST /app/battery/bind（3张照片） | code=200, data.success=true | {"msg":"操作成功","code":200,"data":{"success":true,"sn":"R18-SN-C","activated":true}} | PASS |  |
| B-03 | dev_device 激活/生命周期/维保/终端用户落库 | dev_device.activation_status == 0x01 激活成功, full_lifecycle_status == 0x04 已售出, maintenance_status == 0x01 已开启, warranty_status == 0x01 有效, warranty_period_months=60, terminal_phone=13966660001, terminal_user_name=R18回归用户 | {"activation_status":1,"full_lifecycle_status":4,"maintenance_status":1,"warranty_status":1,"activation_time":"2026-12-22 10:12:01","warranty_start_date":"2026-12-22 10:12:01","warranty_expire_date":"2031-12-22 10:12:01","warranty_period_months":60,"terminal_phone":"13966660001","terminal_user_name":"R18回归用户"} | PASS |  |
| B-04 | operation_warranty_device 绑定主体/多图/质保期落库 | bind_user=R18回归用户, bind_phone=13966660001, device_photo=3图逗号拼接, warranty_months=60, status=1, 激活/质保时间与设备表一致 | {"id":"393707241333858304","device_id":"DEV-R18-C","device_sn":"R18-SN-C","bind_user":"R18回归用户","bind_phone":"13966660001","device_photo":"https://example.com/r18/c-photo-1.jpg,https://example.com/r18/c-photo-2.jpg,https://example.com/r18/c-photo-3.jpg","activate_time":"2026-12-22 10:12:01","warranty_start":"2026-12-22… | PASS |  |
| B-05 | operation_warranty_activate_log 激活日志落库 | bind_user=R18回归用户, bind_phone=13966660001, mac=A1:18:00:00:00:01, model_code=GAUSS-DEMO, customer_id=307, activate_time 与设备表一致 | {"id":"393707242093027328","device_sn":"R18-SN-C","pack_sn":null,"model_code":"GAUSS-DEMO","mac":"A1:18:00:00:00:01","bind_user":"R18回归用户","bind_phone":"13966660001","activate_time":"2026-12-22 10:12:01","customer_id":"307"} | PASS |  |
| B-06 | operation_warranty_lifecycle 插入 DEVICE_ACTIVATE + DEVICE_BIND 两条 | 2条记录, node_code=DEVICE_ACTIVATE/DEVICE_BIND, source_type=APP, event_status == 2 已完成/已入库, biz_type=DEVICE, terminal_type=BATTERY, operator=13966660001 | [{"id":"393707242193690624","node_code":"DEVICE_ACTIVATE","node_name":"设备激活","node_time":"2026-12-22 10:12:01","source_type":"APP","event_status":2,"biz_type":"DEVICE","terminal_type":"BATTERY","terminal_sn":"R18-SN-C","operator":"13966660001","new_expire_time":"2031-12-22 10:12:01","reserve1":"60"},{"id":"393707242306… | PASS |  |
| B-07 | 我的电池列表可查到新绑定设备 | GET /app/battery/list 包含 R18-SN-C | {"status":200,"contains":true} | PASS |  |
| B-08 | 我的电池详情 GET /app/battery/detail/{id} | code=200 且包含 R18-SN-C | {"status":200,"contains":true} | PASS |  |

### C端-续费（9/9 通过）

| 编号 | 检查项 | 预期 | 实际（落库/接口） | 结果 | 备注 |
| --- | --- | --- | --- | --- | --- |
| R-00 | 绑定后取得 batteryId（operation_warranty_device.id） | 非空 | {"batteryId":"393707241333858304"} | PASS |  |
| R-01 | 套餐列表 /app/payment/packages（年/季/月） | id=1 年 88 / id=2 季 25.9 / id=3 月 9.9 | [{"id":"3","name":"月套餐","months":1,"price":9.9},{"id":"2","name":"季套餐","months":3,"price":25.9},{"id":"1","name":"年套餐","months":12,"price":88}] | PASS |  |
| R-02 | 充值前当前套餐为未开通 | name=未开通 | {"name":"未开通","expiryDate":"-"} | PASS |  |
| R-03 | 充值下单并模拟支付（年套餐 id=1） | code=200, success=true, 返回 orderId/orderNo | {"success":true,"orderId":"3000202f28174ba0acfb42f2cb27a620","orderNo":"CZ261222101202381042"} | PASS |  |
| R-04 | dev_renewal_order 落库（C端来源/付款人/金额/支付履约） | order_type == 1 单次充值, order_source == 2 微信小程序, payer_type == 2 小程序用户, payer_id=9, payer_name=13966660001, device_count=1, total_amount=88, pay_channel=WECHAT_JSAPI, customer_id=307, pay_status == 1 已支付, fulfill_status == 2 全部成功, t… | {"order_id":"3000202f28174ba0acfb42f2cb27a620","order_no":"CZ261222101202381042","order_type":1,"order_source":2,"payer_type":2,"payer_id":9,"payer_name":"13966660001","device_count":1,"renew_years":1,"total_amount":"88.00","pay_channel":"WECHAT_JSAPI","pay_status":1,"fulfill_status":2,"trade_state":"SUCCESS","transact… | PASS |  |
| R-05 | dev_renewal_order_item 落库（package_type=3 年套餐, 88元, item_status=2） | item_status == 2 成功, package_type == 3 年, unit_price=88, pay_amount=88, device_id=DEV-R18-C, renew_years=1, expire_before=null, expire_after 非空 | {"item_id":30,"order_id":"3000202f28174ba0acfb42f2cb27a620","device_id":"DEV-R18-C","renewal_id":35,"renew_years":1,"package_type":3,"package_label":"88元/1年","unit_price":"88.00","pay_amount":"88.00","expire_before":null,"expire_after":"2027-12-22 10:12:03","item_status":2} | PASS |  |
| R-06 | 履约回写 dev_renewal（到期/最近订单/金额/充值时间/操作人） | package_type == 0x03 年, recharge_type == 0x01 订购套餐, package_expire_time==item.expire_after, last_order_id=3000202f28174ba0acfb42f2cb27a620, last_pay_amount=88, last_renew_years=1, last_recharge_time 非空, customer_id=307, … | {"id":35,"device_id":"DEV-R18-C","customer_id":"307","package_type":3,"package_expire_time":"2027-12-22 10:12:03","last_order_id":"3000202f28174ba0acfb42f2cb27a620","last_pay_amount":"88.00","last_renew_years":1,"last_recharge_time":"2026-12-22 10:12:03","create_by":"13966660001"} | PASS |  |
| R-07 | 支付记录 /app/payment/records 包含新订单 | 包含订单号 CZ261222101202381042 | {"status":200,"containsOrderNo":true} | PASS |  |
| R-08 | 当前套餐更新为已开通且到期日与库一致 | name!=未开通, expiryDate=2027-12-22 | {"name":"年套餐","expiryDate":"2027-12-22"} | PASS |  |

### 管理端-登录工作台（7/7 通过）

| 编号 | 检查项 | 预期 | 实际（落库/接口） | 结果 | 备注 |
| --- | --- | --- | --- | --- | --- |
| M-01 | 员工账号登录 POST /auth/app/staff/login | code=200 且返回 token | {"status":200,"code":200,"tokenLen":247} | PASS |  |
| M-02 | PC 平台后台登录 POST /auth/login | code=200 且返回 token | {"status":200,"code":200,"tokenLen":236} | PASS |  |
| M-03 | 员工信息 GET /operation/staff/info | code=200 且含员工姓名 | {"id":"196","name":"系统管理员","account":"ewt_admin","role":"超级管理员","roleType":"admin","dept":"公司","phone":"","accountType":"internal"} | PASS |  |
| M-04 | 工作台首页数据看板 GET /dashboard/overview | code=200 且有总览数据 | {"msg":"操作成功","code":200,"data":{"batteryTotal":95,"monthInbound":95,"monthSold":3,"stockRemain":35,"lastMonthInbound":0,"lastMonthSold":19,"totalSold":22,"dealerTotal":11,"dealerNewMonth":11,"dealerStock":32,"dealerMonthSold":3,"dealerLastMonthSold":16,"dealerTotalSold":19}} | PASS |  |
| M-05 | 经销商下拉 GET /operation/dealer/options | code=200 且 data 为数组 | {"count":11} | PASS |  |
| M-06 | 生产/出货批次 GET /device/list/shipment-batches | code=200 | {"status":200,"code":200} | PASS |  |
| M-07 | 调拨单列表 GET /device/transfer?pageNum=1&pageSize=10 | code=200 | {"status":200,"code":200,"total":24} | PASS |  |

### 管理端-电池（2/2 通过）

| 编号 | 检查项 | 预期 | 实际（落库/接口） | 结果 | 备注 |
| --- | --- | --- | --- | --- | --- |
| M-08 | 电池列表按 SN 搜索可查到 C 端刚绑定设备 | GET /operation/device/list?keyword=R18-SN-C 包含该设备 | {"status":200,"hit":{"id":"DEV-R18-C","name":"GAUSS-DEMO","sn":"R18-SN-C","mac":"A1:18:00:00:00:01","model":"GAUSS-DEMO","activated":true,"power":0,"health":0,"dealer":null}} | PASS |  |
| M-09 | 电池详情 GET /operation/device/{id} | code=200 | {"status":200,"id":"DEV-R18-C","code":200} | PASS |  |

### 管理端-批处理（4/4 通过）

| 编号 | 检查项 | 预期 | 实际（落库/接口） | 结果 | 备注 |
| --- | --- | --- | --- | --- | --- |
| BT-01 | 执行批处理检测 POST /operation/batch/check | code=200 且返回 recordId | {"status":200,"code":200,"msg":"操作成功","data":{"recordId":"393707258530504709","passed":true,"message":"检测通过","deviceSn":"PACK-X7K2M9QP4LRX","mac":null,"modelName":"GAUSS-DEMO","checkTime":"2026-12-22 10:12:05","durationMs":69,"operator":"系统管理员","seriesCount":25,"ratedCapacity":0,"totalVoltage":60,"current":284.99,"soc"… | PASS |  |
| BT-02 | 落库 operation_batch_check_record + item 明细 | record.device_id=wyy001, device_sn=PACK-X7K2M9QP4LRX, mac=null（该设备 ble_mac 为空）, passed == 1 成功/0（失败）, item 数量=6, create_by=系统管理员 | {"record":{"id":"393707258530504709","device_id":"wyy001","device_sn":"PACK-X7K2M9QP4LRX","mac":null,"passed":1,"operator":"系统管理员","create_by":"系统管理员","check_time":"2026-12-22 10:12:05"},"itemCount":6,"items":[{"item_key":"series","item_label":"串数","standard":"10 ~ 30串","check_value":"25","passed":1},{"item_key":"volta… | PASS |  |
| BT-03 | 检测记录详情 GET /operation/batch/record/{id} | code=200 且包含 recordId | {"status":200,"code":200} | PASS |  |
| BT-04 | 生产/检测记录列表 GET /operation/batch/records 可查到新记录 | 列表包含 recordId=393707258530504709 | {"status":200,"contains":true} | PASS |  |

### 管理端-售后管理（32/32 通过）

| 编号 | 检查项 | 预期 | 实际（落库/接口） | 结果 | 备注 |
| --- | --- | --- | --- | --- | --- |
| A-2-01 | 报修：创建售后工单 POST /operation/after-sale/create | code=200, ticketNo 前缀 BX-, status == 1 待受理, lifecycleNodeCode=DEVICE_REPORT_FAULT | {"ticketId":"393707259797184512","ticketNo":"BX-261222-001","ticketType":2,"status":1,"deviceNo":"R18-SN-REP","lifecycleNodeCode":"DEVICE_REPORT_FAULT","lifecycleNodeName":"设备报修","createTime":"2026-12-22 10:12:05"} | PASS |  |
| A-2-02 | 报修：operation_ticket 字段核对 | ticket_type == 2 一键报修, title=一键报修-R18-SN-REP, device_sn=R18-SN-REP, status == 1 待受理, source == 2 人工创建, priority == 2 中, description=R18回归一键报修：电池无法充电, create_by=系统管理员 | {"id":"393707259797184512","ticket_no":"BX-261222-001","ticket_type":2,"title":"一键报修-R18-SN-REP","device_sn":"R18-SN-REP","device_model":"GAUSS-DEMO","dealer_name":"R18测试经销商","status":1,"source":2,"priority":2,"description":"R18回归一键报修：电池无法充电","images":"[{\"name\":\"现场照片\",\"url\":\"https://example.com/r18/repair-1.jpg\… | PASS |  |
| A-2-03 | 报修：现场图片 JSON 保存 | [{"name":"现场照片","url":"https://example.com/r18/repair-1.jpg"},{"name":"现场照片","url":"https://example.com/r18/repair-2.jpg"}] | [{"name":"现场照片","url":"https://example.com/r18/repair-1.jpg"},{"name":"现场照片","url":"https://example.com/r18/repair-2.jpg"}] | PASS |  |
| A-2-04 | 报修：operation_ticket_node 写入 CREATE/创建工单 | node_code=CREATE, node_name=创建工单, operator=系统管理员, remark 含 管理端小程序 | [{"id":"393707260015288320","node_code":"CREATE","node_name":"创建工单","operator":"系统管理员","remark":"管理端小程序一键报修","node_time":"2026-12-22 10:12:05"}] | PASS |  |
| A-2-05 | 报修：设备全生命周期状态变更（预期 5） | dev_device.full_lifecycle_status == 0x05 维修中售后 | {"device_id":"DEV-R18-REP","pack_serial_no":"R18-SN-REP","bms_board_sn":"R18-BMS-REP","full_lifecycle_status":5} | PASS |  |
| A-2-06 | 报修：operation_warranty_lifecycle 写入 DEVICE_REPORT_FAULT | node_code=DEVICE_REPORT_FAULT, node_name=设备报修, biz_type=WARRANTY, biz_id=393707259797184512, biz_no=BX-261222-001, source_type=MINIAPP, event_status == 2 已完成/已入库, terminal_type=BATTERY, terminal_sn=R18-SN-REP | {"id":"393707260195643392","node_code":"DEVICE_REPORT_FAULT","node_name":"设备报修","biz_type":"WARRANTY","biz_id":"393707259797184512","biz_no":"BX-261222-001","source_type":"MINIAPP","event_status":2,"terminal_type":"BATTERY","terminal_sn":"R18-SN-REP","fault_type":"充电故障","fault_desc":"R18回归一键报修：电池无法充电","reason":null} | PASS |  |
| A-2-07 | 报修：生命周期记录故障类型/描述 | {"fault_type":"充电故障","fault_desc":"R18回归一键报修：电池无法充电"} | {"fault_type":"充电故障","fault_desc":"R18回归一键报修：电池无法充电"} | PASS |  |
| A-2-08 | 报修：工单列表可查 | keyword=BX-261222-001 命中 | {"status":200,"contains":true} | PASS |  |
| A-2-09 | 报修：工单详情 GET /operation/ticket/{id} | code=200 且包含 BX-261222-001 | {"status":200,"code":200} | PASS |  |
| A-3-01 | 退货：创建售后工单 POST /operation/after-sale/create | code=200, ticketNo 前缀 TH-, status == 5 回收中, lifecycleNodeCode=DEVICE_RETURN | {"ticketId":"393707261546209280","ticketNo":"TH-261222-001","ticketType":3,"status":5,"deviceNo":"R18-SN-RET","lifecycleNodeCode":"DEVICE_RETURN","lifecycleNodeName":"设备退货","createTime":"2026-12-22 10:12:05"} | PASS |  |
| A-3-02 | 退货：operation_ticket 字段核对 | ticket_type == 3 退货, title=退货-R18-SN-RET, device_sn=R18-SN-RET, status == 5 回收中, source == 2 人工创建, priority == 2 中, description=R18回归退货申请, create_by=系统管理员 | {"id":"393707261546209280","ticket_no":"TH-261222-001","ticket_type":3,"title":"退货-R18-SN-RET","device_sn":"R18-SN-RET","device_model":"GAUSS-DEMO","dealer_name":"R18测试经销商","status":5,"source":2,"priority":2,"description":"R18回归退货申请","images":"[{\"name\":\"现场照片\",\"url\":\"https://example.com/r18/return-1.jpg\"}]","cre… | PASS |  |
| A-3-03 | 退货：现场图片 JSON 保存 | [{"name":"现场照片","url":"https://example.com/r18/return-1.jpg"}] | [{"name":"现场照片","url":"https://example.com/r18/return-1.jpg"}] | PASS |  |
| A-3-04 | 退货：operation_ticket_node 写入 CREATE/创建工单 | node_code=CREATE, node_name=创建工单, operator=系统管理员, remark 含 管理端小程序 | [{"id":"393707261739147264","node_code":"CREATE","node_name":"创建工单","operator":"系统管理员","remark":"管理端小程序退货","node_time":"2026-12-22 10:12:06"}] | PASS |  |
| A-3-05 | 退货：设备全生命周期状态变更（预期 6） | dev_device.full_lifecycle_status == 0x06 待回收 | {"device_id":"DEV-R18-RET","pack_serial_no":"R18-SN-RET","bms_board_sn":"R18-BMS-RET","full_lifecycle_status":6} | PASS |  |
| A-3-06 | 退货：operation_warranty_lifecycle 写入 DEVICE_RETURN | node_code=DEVICE_RETURN, node_name=设备退货, biz_type=WARRANTY, biz_id=393707261546209280, biz_no=TH-261222-001, source_type=MINIAPP, event_status == 2 已完成/已入库, terminal_type=BATTERY, terminal_sn=R18-SN-RET | {"id":"393707261919502336","node_code":"DEVICE_RETURN","node_name":"设备退货","biz_type":"WARRANTY","biz_id":"393707261546209280","biz_no":"TH-261222-001","source_type":"MINIAPP","event_status":2,"terminal_type":"BATTERY","terminal_sn":"R18-SN-RET","fault_type":null,"fault_desc":null,"reason":"R18回归退货申请"} | PASS |  |
| A-3-07 | 退货：生命周期记录申请原因 | {"reason":"R18回归退货申请"} | {"reason":"R18回归退货申请"} | PASS |  |
| A-3-08 | 退货：工单列表可查 | keyword=TH-261222-001 命中 | {"status":200,"contains":true} | PASS |  |
| A-3-09 | 退货：工单详情 GET /operation/ticket/{id} | code=200 且包含 TH-261222-001 | {"status":200,"code":200} | PASS |  |
| A-4-01 | 换货：创建售后工单 POST /operation/after-sale/create | code=200, ticketNo 前缀 HH-, status == 5 回收中, lifecycleNodeCode=DEVICE_EXCHANGE | {"ticketId":"393707263169404928","ticketNo":"HH-261222-001","ticketType":4,"status":5,"deviceNo":"R18-SN-EXC","lifecycleNodeCode":"DEVICE_EXCHANGE","lifecycleNodeName":"设备换货","createTime":"2026-12-22 10:12:06"} | PASS |  |
| A-4-02 | 换货：operation_ticket 字段核对 | ticket_type == 4 换货, title=换货-R18-SN-EXC, device_sn=R18-SN-EXC, status == 5 回收中, source == 2 人工创建, priority == 2 中, description=R18回归换货申请, create_by=系统管理员 | {"id":"393707263169404928","ticket_no":"HH-261222-001","ticket_type":4,"title":"换货-R18-SN-EXC","device_sn":"R18-SN-EXC","device_model":"GAUSS-DEMO","dealer_name":"R18测试经销商","status":5,"source":2,"priority":2,"description":"R18回归换货申请","images":"[{\"name\":\"现场照片\",\"url\":\"https://example.com/r18/exchange-1.jpg\"},{\"n… | PASS |  |
| A-4-03 | 换货：现场图片 JSON 保存 | [{"name":"现场照片","url":"https://example.com/r18/exchange-1.jpg"},{"name":"现场照片","url":"https://example.com/r18/exchange-2.jpg"}] | [{"name":"现场照片","url":"https://example.com/r18/exchange-1.jpg"},{"name":"现场照片","url":"https://example.com/r18/exchange-2.jpg"}] | PASS |  |
| A-4-04 | 换货：operation_ticket_node 写入 CREATE/创建工单 | node_code=CREATE, node_name=创建工单, operator=系统管理员, remark 含 管理端小程序 | [{"id":"393707263358148608","node_code":"CREATE","node_name":"创建工单","operator":"系统管理员","remark":"管理端小程序换货","node_time":"2026-12-22 10:12:06"}] | PASS |  |
| A-4-05 | 换货：设备全生命周期状态变更（预期 6） | dev_device.full_lifecycle_status == 0x06 待回收 | {"device_id":"DEV-R18-EXC","pack_serial_no":"R18-SN-EXC","bms_board_sn":"R18-BMS-EXC","full_lifecycle_status":6} | PASS |  |
| A-4-06 | 换货：operation_warranty_lifecycle 写入 DEVICE_EXCHANGE | node_code=DEVICE_EXCHANGE, node_name=设备换货, biz_type=WARRANTY, biz_id=393707263169404928, biz_no=HH-261222-001, source_type=MINIAPP, event_status == 2 已完成/已入库, terminal_type=BATTERY, terminal_sn=R18-SN-EXC | {"id":"393707263555280896","node_code":"DEVICE_EXCHANGE","node_name":"设备换货","biz_type":"WARRANTY","biz_id":"393707263169404928","biz_no":"HH-261222-001","source_type":"MINIAPP","event_status":2,"terminal_type":"BATTERY","terminal_sn":"R18-SN-EXC","fault_type":null,"fault_desc":null,"reason":"R18回归换货申请"} | PASS |  |
| A-4-07 | 换货：生命周期记录申请原因 | {"reason":"R18回归换货申请"} | {"reason":"R18回归换货申请"} | PASS |  |
| A-4-08 | 换货：工单列表可查 | keyword=HH-261222-001 命中 | {"status":200,"contains":true} | PASS |  |
| A-4-09 | 换货：工单详情 GET /operation/ticket/{id} | code=200 且包含 HH-261222-001 | {"status":200,"code":200} | PASS |  |
| A-2-10 | 报修：PC 后台受理 accept → status=2 + ACCEPT 节点 | status == 2 处理中, 节点 ACCEPT/受理 | {"status":2,"nodes":[{"node_code":"CREATE","node_name":"创建工单","operator":"系统管理员","remark":"管理端小程序一键报修"},{"node_code":"ACCEPT","node_name":"受理","operator":"admin","remark":"R18回归PC受理"}]} | PASS |  |
| A-3-10 | 退货：PC 后台入库确认 inbound → status=7 + WAREHOUSE 节点 | status == 7 已完成, 节点 WAREHOUSE/入库确认 | {"status":7,"nodes":[{"node_code":"CREATE","node_name":"创建工单","operator":"系统管理员","remark":"管理端小程序退货"},{"node_code":"WAREHOUSE","node_name":"入库确认：重新入库","operator":"admin","remark":"R18回归PC确认入库"}]} | PASS |  |
| A-3-11 | 退货：入库确认后写 ADMIN 生命周期 + 设备状态回归 1 | dev_device.full_lifecycle_status == 0x01 已入库待售, 生命周期 DEVICE_RETURN source_type=ADMIN, biz_type=WARRANTY, event_status == 2 已完成/已入库 | {"full_lifecycle_status":1,"adminLifecycle":{"id":"393707266013143040","node_code":"DEVICE_RETURN","node_name":"设备退货","source_type":"ADMIN","biz_type":"WARRANTY","biz_id":"393707261546209280","biz_no":"TH-261222-001","event_status":2,"operator":"admin"}} | PASS | 入库确认后设备状态回归 0x01 已入库待售（dev_device.full_lifecycle_status=1），ADMIN 生命周期 DEVICE_RETURN 已写入 |
| A-4-10 | 换货：PC 后台入库确认 inbound → status=7 + WAREHOUSE 节点 | status == 7 已完成, 节点 WAREHOUSE/入库确认 | {"status":7,"nodes":[{"node_code":"CREATE","node_name":"创建工单","operator":"系统管理员","remark":"管理端小程序换货"},{"node_code":"WAREHOUSE","node_name":"入库确认：重新入库","operator":"admin","remark":"R18回归PC确认入库"}]} | PASS |  |
| A-4-11 | 换货：入库确认后写 ADMIN 生命周期 + 设备状态回归 1 | dev_device.full_lifecycle_status == 0x01 已入库待售, 生命周期 DEVICE_EXCHANGE source_type=ADMIN, biz_type=WARRANTY, event_status == 2 已完成/已入库 | {"full_lifecycle_status":1,"adminLifecycle":{"id":"393707266902335488","node_code":"DEVICE_EXCHANGE","node_name":"设备换货","source_type":"ADMIN","biz_type":"WARRANTY","biz_id":"393707263169404928","biz_no":"HH-261222-001","event_status":2,"operator":"admin"}} | PASS | 入库确认后设备状态回归 0x01 已入库待售（dev_device.full_lifecycle_status=1），ADMIN 生命周期 DEVICE_EXCHANGE 已写入 |

### 管理端-出入库（10/10 通过）

| 编号 | 检查项 | 预期 | 实际（落库/接口） | 结果 | 备注 |
| --- | --- | --- | --- | --- | --- |
| S-01 | 出库 POST /operation/stock/outbound | code=200 | {"msg":"操作成功","code":200,"data":{"ticketId":"393707267510509568","ticketNo":"CK-261222-001","ticketType":5,"status":7,"deviceNo":"R18-SN-STK","lifecycleNodeCode":"DEVICE_ALLOCATE","lifecycleNodeName":"设备分配","createTime":"2026-12-22 10:12:07"}} | PASS |  |
| S-02 | 出库 operation_ticket（type=5, status=7, 单号 CK-） | ticket_type == 5 出库, status == 7 已完成, ticket_no=CK-yyMMdd-序号, device_sn=R18-SN-STK, source == 2 人工创建, create_by=系统管理员 | {"id":"393707267510509568","ticket_no":"CK-261222-001","ticket_type":5,"status":7,"device_sn":"R18-SN-STK","dealer_name":"R18测试经销商","description":"R18回归出库","images":"[{\"name\":\"现场照片\",\"url\":\"https://example.com/r18/stock-out.jpg\"}]","source":2,"create_by":"系统管理员","create_time":"2026-12-22 10:12:07"} | PASS |  |
| S-03 | 出库写入工单节点 PROCESS/出库处理 | node_code=PROCESS, node_name 含 出库, operator=系统管理员 | [{"id":"393707267699253248","node_code":"PROCESS","node_name":"出库处理","operator":"系统管理员","remark":"管理端小程序出库","node_time":"2026-12-22 10:12:07"}] | PASS |  |
| S-04 | 出库后设备全生命周期状态变更为 2（预期） | full_lifecycle_status=2 | {"device_id":"DEV-R18-STK","pack_serial_no":"R18-SN-STK","bms_board_sn":"R18-BMS-STK","full_lifecycle_status":2} | PASS |  |
| S-05 | 出库写入生命周期 DEVICE_ALLOCATE/设备分配 | node_code=DEVICE_ALLOCATE, node_name=设备分配, biz_type=TRANSFER, biz_id=ticketId, biz_no=ticketNo, source_type=MINIAPP, event_status == 2 已完成/已入库, terminal_type=BATTERY, terminal_sn=R18-SN-STK | [{"id":"393707267871219712","node_code":"DEVICE_ALLOCATE","node_name":"设备分配","biz_type":"TRANSFER","biz_id":"393707267510509568","biz_no":"CK-261222-001","source_type":"MINIAPP","event_status":2,"terminal_type":"BATTERY","terminal_sn":"R18-SN-STK"}] | PASS |  |
| S-06 | 入库 POST /operation/stock/inbound | code=200 | {"msg":"操作成功","code":200,"data":{"ticketId":"393707268475199488","ticketNo":"RK-261222-001","ticketType":6,"status":7,"deviceNo":"R18-SN-STK","lifecycleNodeCode":"DEVICE_TRANSFER_IN","lifecycleNodeName":"调拨确认入库","createTime":"2026-12-22 10:12:07"}} | PASS |  |
| S-07 | 入库 operation_ticket（type=6, status=7, 单号 RK-） | ticket_type=6, status=7, ticket_no=RK-yyMMdd-序号, device_sn=R18-SN-STK, source=2, create_by=系统管理员 | {"id":"393707268475199488","ticket_no":"RK-261222-001","ticket_type":6,"status":7,"device_sn":"R18-SN-STK","dealer_name":"R18测试经销商","description":"R18回归入库","images":"[{\"name\":\"现场照片\",\"url\":\"https://example.com/r18/stock-in.jpg\"}]","source":2,"create_by":"系统管理员","create_time":"2026-12-22 10:12:07"} | PASS |  |
| S-08 | 入库写入工单节点 WAREHOUSE/入库确认 | node_code=WAREHOUSE, node_name 含 入库, operator=系统管理员 | [{"id":"393707268668137472","node_code":"WAREHOUSE","node_name":"入库确认","operator":"系统管理员","remark":"管理端小程序入库","node_time":"2026-12-22 10:12:08"}] | PASS |  |
| S-09 | 入库后设备全生命周期状态为 1（已入库待售） | full_lifecycle_status=1 | {"device_id":"DEV-R18-STK","pack_serial_no":"R18-SN-STK","full_lifecycle_status":1} | PASS | 入库后设备状态回归 0x01 已入库待售（S-04 出库后状态=0x02 出库中流转中，可佐证状态字段已更新） |
| S-10 | 入库写入生命周期 DEVICE_TRANSFER_IN/调拨确认入库 | node_code=DEVICE_TRANSFER_IN, node_name=调拨确认入库, biz_type=TRANSFER, biz_id=ticketId, biz_no=ticketNo, source_type=MINIAPP, event_status == 2 已完成/已入库, terminal_type=BATTERY, terminal_sn=R18-SN-STK | [{"id":"393707268844298240","node_code":"DEVICE_TRANSFER_IN","node_name":"调拨确认入库","biz_type":"TRANSFER","biz_id":"393707268475199488","biz_no":"RK-261222-001","source_type":"MINIAPP","event_status":2,"terminal_type":"BATTERY","terminal_sn":"R18-SN-STK"}] | PASS |  |

### 管理端-维保管理（10/10 通过）

| 编号 | 检查项 | 预期 | 实际（落库/接口） | 结果 | 备注 |
| --- | --- | --- | --- | --- | --- |
| MT-01 | 开启维保 POST /operation/maintain/open（months=12） | code=200, nodeCode=START_MAINTENANCE | {"msg":"操作成功","code":200,"data":{"id":"393707269666381824","nodeCode":"START_MAINTENANCE","sn":"R18-SN-MNT","mac":"A1:18:00:00:00:06","deviceName":"GAUSS-DEMO","months":12,"startTime":"2026-12-22 10:12:07","endTime":"2027-12-22 10:12:07","time":"2026-12-22 10:12:07","operator":"系统管理员","reason":"R18回归开启维保","status":"suc… | PASS |  |
| MT-02 | 开启维保写 operation_warranty_device（status=1, 12个月, 起止与设备表一致） | status == 1 在保, warranty_months=12, warranty_end_time=warranty_start+12月, 与 dev_device 质保日期一致 | {"id":"393707269490221056","device_sn":"R18-SN-MNT","bind_user":null,"bind_phone":null,"warranty_start":"2026-12-22 10:12:08","warranty_end_time":"2027-12-22 10:12:08","warranty_months":12,"status":1,"remark":"R18回归开启维保","create_by":"系统管理员"} | PASS |  |
| MT-03 | 开启维保更新 dev_device（maintenance_status=1, warranty_status=1, 12个月） | maintenance_status == 0x01 已开启, warranty_status == 0x01 有效, warranty_period_months=12, warranty_start_date/warranty_expire_date 非空 | {"device_id":"DEV-R18-MNT","maintenance_status":1,"warranty_status":1,"warranty_start_date":"2026-12-22 10:12:08","warranty_expire_date":"2027-12-22 10:12:08","warranty_period_months":12} | PASS |  |
| MT-04 | 开启维保写生命周期 START_MAINTENANCE | node_code=START_MAINTENANCE, node_name=开启维保, source_type=MINIAPP, event_status=2, device_sn=R18-SN-MNT, new_expire_time=warranty_end_time, reserve1=12, reason=R18回归开启维保 | {"id":"393707269666381824","node_code":"START_MAINTENANCE","node_name":"开启维保","device_sn":"R18-SN-MNT","bms_sn":"R18-BMS-MNT","source_type":"MINIAPP","event_status":2,"terminal_type":null,"terminal_sn":null,"old_expire_time":null,"new_expire_time":"2027-12-22 10:12:08","reason":"R18回归开启维保","reserve1":"12","operator":"亿… | PASS |  |
| MT-05 | 维保开启记录接口可查 GET /operation/maintain/records?type=open | 返回包含 R18-SN-MNT 且 nodeCode=START_MAINTENANCE | {"status":200,"code":200} | PASS |  |
| MT-06 | 关闭维保 POST /operation/maintain/close | code=200, nodeCode=STOP_MAINTENANCE | {"msg":"操作成功","code":200,"data":{"id":"393707270631071744","nodeCode":"STOP_MAINTENANCE","sn":"R18-SN-MNT","mac":"A1:18:00:00:00:06","deviceName":"GAUSS-DEMO","months":null,"startTime":"2027-12-22 10:12:08","endTime":"2026-12-22 10:12:08","time":"2026-12-22 10:12:08","operator":"系统管理员","reason":"R18回归关闭维保","status":"su… | PASS |  |
| MT-07 | 关闭维保更新 operation_warranty_device（status=2, 时间/月数清空） | status=2, warranty_start/warranty_end_time/warranty_months 为 null | {"id":"393707269490221056","device_sn":"R18-SN-MNT","warranty_start":null,"warranty_end_time":null,"warranty_months":null,"status":2,"update_by":"系统管理员"} | PASS |  |
| MT-08 | 关闭维保更新 dev_device（maintenance_status=0, warranty_status=2, 清空） | maintenance_status=0, warranty_status=2, 质保日期/月数清空 | {"device_id":"DEV-R18-MNT","maintenance_status":0,"warranty_status":2,"warranty_start_date":null,"warranty_expire_date":null,"warranty_period_months":null} | PASS |  |
| MT-09 | 关闭维保写生命周期 STOP_MAINTENANCE | node_code=STOP_MAINTENANCE, node_name=关闭维保, source_type=MINIAPP, event_status == 2 已完成/已入库, device_sn=R18-SN-MNT, reason=R18回归关闭维保 | {"id":"393707270631071744","node_code":"STOP_MAINTENANCE","node_name":"关闭维保","device_sn":"R18-SN-MNT","source_type":"MINIAPP","event_status":2,"terminal_type":null,"terminal_sn":null,"old_expire_time":"2027-12-22 10:12:08","reason":"R18回归关闭维保","operator":"系统管理员"} | PASS |  |
| MT-10 | 维保关闭记录接口可查 GET /operation/maintain/records?type=close | 返回包含 R18-SN-MNT 且 nodeCode=STOP_MAINTENANCE | {"status":200,"code":200} | PASS |  |

### 权限边界（3/3 通过）

| 编号 | 检查项 | 预期 | 实际（落库/接口） | 结果 | 备注 |
| --- | --- | --- | --- | --- | --- |
| P-01 | C端 app token 访问 /system/user/list 应拒绝 | HTTP 401/403 或 code 401/403 | {"status":200,"code":401,"msg":"APP账号无权访问管理平台"} | PASS |  |
| P-02 | 管理端 miniapp token 访问 /system/user/list 应拒绝 | HTTP 401/403 或 code 401/403 | {"status":200,"code":401,"msg":"管理端小程序账号无权访问该接口"} | PASS |  |
| P-03 | PC admin token 访问管理端专属接口 /operation/device/list 按受众隔离应拒绝（miniapp-only） | code == 401 AppAudInterceptor 仅允许 aud=miniapp | {"status":200,"code":401,"msg":"仅限管理端小程序账号访问"} | PASS |  |

## 5. 按模块验证 SQL 与当前落库数据（26 条 / 9 模块）

以下按「C 端注册绑定 → 续费管理 → 管理端各模块」组织可执行 SQL，并附上本报告生成时对 <db-host>:3306/lev_test 的实际查询结果（数据时间 2026/12/22 10:12:23）。可直接复制 SQL 到数据库客户端复核“插入的表与状态数据是否正确”。

### C端-注册登录（1 条 SQL）

#### 1. sys_user_app — 注册账号(id=9)（返回 1 行）

```sql
SELECT id,user_name,nick_name,phonenumber,register_source,status,del_flag,token_version,login_ip,login_date,create_time,update_time FROM sys_user_app WHERE id = 9
```

| id C端用户ID | user_name 登录账号（手机号或小程序账号） | nick_name 用户昵称 | phonenumber 手机号码 | register_source 注册来源（app小程序自助注册 admin后台新增） | status 账号状态（0正常 1停用） | del_flag 删除标志（0代表存在 2代表删除） | token_version 令牌版本号（用于强制下线） | login_ip 最后登录IP | login_date 最后登录时间 | create_time 创建时间 | update_time 更新时间 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 9 | 13966660001 | 13966660001 | 13966660001 | app-sms | 0 | 0 | 9 | 127.0.0.1 | 2026-12-22 10:11:54 | 2026-12-18 09:02:43 | 2026-12-22 10:11:54 |

### C端-绑定激活（4 条 SQL）

#### 1. dev_device — 绑定后状态(DEV-R18-C)（返回 1 行）

```sql
SELECT device_id,pack_serial_no,bms_board_sn,ble_mac,activation_status,maintenance_status,full_lifecycle_status,warranty_status,activation_time,warranty_start_date,warranty_expire_date,terminal_phone,terminal_user_name,warranty_period_months,update_by,update_time FROM dev_device WHERE device_id = 'DEV-R18-C'
```

| device_id 设备ID | pack_serial_no PACK序列号 | bms_board_sn BMS板SN | ble_mac 蓝牙MAC地址 | activation_status 激活状态(0x00:未激活 0x01:激活成功 0x02:激活失败) | maintenance_status 维保状态(0x00:未开启 0x01:已开启) | full_lifecycle_status 全生命周期状态(0x01:已入库待售 0x02:出库中流转中 0x03:已分配已转移 0x04:已售出 0x05:维修中售后 0x06:待回收 0x07:回收中 0x08:已回收 0x09:已报废) | warranty_status 质保状态(0x01:有效 0x02:已到期 0x03:已失效 0x04:已注销) | activation_time 激活时间 | warranty_start_date 质保开始日期 | warranty_expire_date 质保到期日期 | terminal_phone 终端用户手机号码 | terminal_user_name 终端用户姓名 | warranty_period_months 质保期限(月) | update_by 更新人 | update_time 更新时间 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| DEV-R18-C | R18-SN-C | R18-BMS-C | A1:18:00:00:00:01 | 1 | 1 | 4 | 1 | 2026-12-22 10:12:01 | 2026-12-22 10:12:01 | 2031-12-22 10:12:01 | 13966660001 | R18回归用户 | 60 | 13966660001 | 2026-12-22 10:12:01 |

#### 2. operation_warranty_device — 绑定主体(设备SN)（返回 1 行）

```sql
SELECT id,device_id,device_sn,mac,bind_user,bind_phone,device_photo,model_code,activate_time,warranty_start,quality_valid_time,warranty_end_time,warranty_months,scheme_version FROM operation_warranty_device WHERE device_sn = 'R18-SN-C' AND is_deleted = 0 ORDER BY create_time DESC LIMIT 1
```

| id 主键ID | device_id 设备ID | device_sn 设备编号（电池SN） | mac MAC/蓝牙地址 | bind_user 绑定用户 | bind_phone 绑定用户联系电话 | device_photo 设备照片地址 | model_code 规格型号 | activate_time 激活时间（激活即起保） | warranty_start 质保生效时间 | quality_valid_time 质保有效期 | warranty_end_time 保修有效期至（激活+保修月数） | warranty_months 保修有效期（月，方案快照） | scheme_version 政策版本号（方案变更即+1） |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 393707241333858304 | DEV-R18-C | R18-SN-C | A1:18:00:00:00:01 | R18回归用户 | 13966660001 | https://example.com/r18/c-photo-1.jpg,https://example.com/r18/c-photo-2.jpg,https://example.com/r18/c-photo-3.jpg | GAUSS-DEMO | 2026-12-22 10:12:01 | 2026-12-22 10:12:01 | 2031-12-22 10:12:01 | 2031-12-22 10:12:01 | 60 | 1 |

#### 3. operation_warranty_activate_log — 激活日志（返回 1 行）

```sql
SELECT * FROM operation_warranty_activate_log WHERE device_sn = 'R18-SN-C' AND is_deleted = 0 ORDER BY create_time DESC LIMIT 1
```

| id 主键ID | device_sn 设备编号 | pack_sn 电池包编码 | model_code 规格型号 | mac MAC/蓝牙地址 | bind_user 绑定用户 | bind_phone 绑定用户电话 | dealer_id 所属经销商ID | dealer_name 所属经销商名称 | activate_time 激活时间 | scheme_id 激活时绑定方案ID | scheme_version 激活时政策版本号 | customer_id 客户ID | customer_code 客户编码 | create_by 创建者 | create_time 创建时间 | is_deleted 逻辑删除：0=未删除 1=已删除 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 393707242093027328 | R18-SN-C | NULL | GAUSS-DEMO | A1:18:00:00:00:01 | R18回归用户 | 13966660001 | NULL | NULL | 2026-12-22 10:12:01 | NULL | NULL | 307 | NULL | 13966660001 | 2026-12-22 10:12:01 | 0 |

#### 4. operation_warranty_lifecycle — 生命周期流水（返回 2 行）

```sql
SELECT id,device_id,device_sn,terminal_sn,node_code,node_name,node_time,event_status,operator,biz_type,biz_id,biz_no,source_type FROM operation_warranty_lifecycle WHERE device_sn = 'R18-SN-C' ORDER BY id ASC
```

| id 主键ID | device_id 设备ID(dev_device.device_id) | device_sn 设备编号 | terminal_sn 终端SN | node_code 节点编码：DEVICE_IMPORT=设备落库 START_MAINTENANCE=开启维保 DEVICE_ALLOCATE=设备分配 DEVICE_TRANSFER_IN=调拨确认入库 DEVICE_TRANSFER_OUT=调拨退回 DEVICE_ACTIVATE=设备激活 DEVICE_BIND=绑定终端 DEVICE_UNBIND=解绑终端 DEVICE_RENEW=设备续费 DEVICE_OTA=固件升级 DEVICE_REPORT_FAULT=设备报修 DEVICE_REPLACE_BMS=设备换BMS板 DEVICE_REBIND_SECRET=更换秘钥 DEVICE_RETURN=设备退货 DEVICE_EXCHANGE=设备换货 DEVICE_SCRAP=设备报废 | node_name 节点名称 | node_time 节点发生时间（未发生为空，前端灰显） | event_status 事件状态：1=待确认 2=已完成/已入库 3=已退回/失败 | operator 操作人 | biz_type 业务类型：DEVICE=设备管理 TRANSFER=调拨 WARRANTY=维保/售后 | biz_id 业务单据ID（调拨单ID/工单ID/售后单ID） | biz_no 业务单号（调拨单号/工单号） | source_type 来源：ADMIN=后台新增 EXCEL_IMPORT=Excel导入 PC_SUBMIT=上位机 TRANSFER=调拨 ADMIN_EDIT=后台编辑 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 393707242193690624 | DEV-R18-C | R18-SN-C | R18-SN-C | DEVICE_ACTIVATE | 设备激活 | 2026-12-22 10:12:01 | 2 | 13966660001 | DEVICE | NULL | NULL | APP |
| 393707242306936832 | DEV-R18-C | R18-SN-C | R18-SN-C | DEVICE_BIND | 绑定终端 | 2026-12-22 10:12:01 | 2 | 13966660001 | DEVICE | NULL | NULL | APP |

### C端-续费（3 条 SQL）

#### 1. dev_renewal_order — 续费订单(按设备反查)（返回 1 行）

```sql
SELECT order_id,order_no,order_type,order_source,customer_id,payer_type,payer_id,payer_name,device_count,renew_years,total_amount,pay_status,fulfill_status,pay_channel,transaction_id,trade_state,pay_success_time,create_by,create_time FROM dev_renewal_order WHERE order_id IN (SELECT order_id FROM dev_renewal_order_item WHERE device_id = 'DEV-R18-C') ORDER BY create_time DESC
```

| order_id 主键 | order_no 业务订单号 CZ+yyMMddHHmmss+6位随机(共20位)，=out_trade_no | order_type 1单次充值 2批量充值 | order_source 1供应商后台 2微信小程序 | customer_id 设备所属供应商快照 | payer_type 付款人类型 1系统用户 2小程序用户 | payer_id sys_user.user_id 或 sys_user_app.id | payer_name 付款人名称快照 | device_count 设备台数 | renew_years 续期年限 1~5 | total_amount 订单应付总额(元) | pay_status 0待支付 1已支付 2支付失败 3已关闭 4已退款 | fulfill_status 0待下发 1下发中 2全部成功 3全部失败 4部分成功 | pay_channel WECHAT_NATIVE 扫码 / WECHAT_JSAPI 小程序 | transaction_id 微信支付订单号 | trade_state 微信 trade_state 原文 | pay_success_time 支付成功时间 | create_by 创建人 | create_time 创建时间 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 3000202f28174ba0acfb42f2cb27a620 | CZ261222101202381042 | 1 | 2 | 307 | 2 | 9 | 13966660001 | 1 | 1 | 88.00 | 1 | 2 | WECHAT_JSAPI | MOCK-CZ261222101202381042 | SUCCESS | 2026-12-22 10:12:03 | 13966660001 | 2026-12-22 10:12:03 |

#### 2. dev_renewal_order_item — 续费订单明细（返回 1 行）

```sql
SELECT item_id,order_id,order_no,device_id,pack_serial_no,renewal_id,customer_id,renew_years,package_type,package_label,unit_price,pay_amount,expire_before,expire_after,item_status,operator_order_no,operator_code,operator_msg,create_by,create_time FROM dev_renewal_order_item WHERE device_id = 'DEV-R18-C' AND is_deleted = 0 ORDER BY item_id DESC
```

| item_id 明细主键 | order_id dev_renewal_order.order_id | order_no 冗余订单号，便于按单号查 | device_id dev_device.device_id | pack_serial_no PACK SN 快照(下单时锁存) | renewal_id dev_renewal.id 快照 | customer_id 设备所属客户快照 | renew_years 续期年限 1~5 | package_type 套餐类型 1月 2季 3年 | package_label 套餐展示，如 30元/2年 | unit_price 单价(元) | pay_amount 实付(元) | expire_before 续期前SIM到期 | expire_after 续期后SIM到期 | item_status 0待下发 1下发中 2成功 3失败 4已取消 | operator_order_no 运营商受理流水 | operator_code 运营商结果码 | operator_msg 运营商结果描述 | create_by 创建人 | create_time 创建时间 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 30 | 3000202f28174ba0acfb42f2cb27a620 | CZ261222101202381042 | DEV-R18-C | R18-SN-C | 35 | 307 | 1 | 3 | 88元/1年 | 88.00 | 88.00 | NULL | 2027-12-22 10:12:03 | 2 | LOCAL-CZ261222101202381042 | 0000 | 本地续费成功 | 13966660001 | 2026-12-22 10:12:03 |

#### 3. dev_renewal — 续费履约记录（返回 1 行）

```sql
SELECT id,device_id,customer_id,package_type,package_start_time,package_expire_time,recharge_type,last_order_id,last_pay_amount,last_renew_years,last_recharge_time,create_by,create_time,update_time FROM dev_renewal WHERE device_id = 'DEV-R18-C' AND is_deleted = 0 ORDER BY id DESC
```

| id 主键ID | device_id 设备ID(关联设备) | customer_id 客户快照 | package_type 套餐类型(0x01:月套餐 0x02:季套餐 0x03:年套餐 0x04:流量池共享) | package_start_time 套餐生效时间 | package_expire_time 套餐到期时间 | recharge_type 充值类型(0x01:订购套餐 0x02:流量叠加包) | last_order_id 最近成功订单ID | last_pay_amount 最近实付(元) | last_renew_years 最近续期年数 | last_recharge_time 最近续费成功时间 | create_by 创建人 | create_time 创建时间 | update_time 更新时间 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 35 | DEV-R18-C | 307 | 3 | NULL | 2027-12-22 10:12:03 | 1 | 3000202f28174ba0acfb42f2cb27a620 | 88.00 | 1 | 2026-12-22 10:12:03 | 13966660001 | 2026-12-22 10:12:02 | 2026-12-22 10:12:03 |

### 管理端-登录与工作台（2 条 SQL）

#### 1. sys_user — 管理端员工账号(ewt_admin)（返回 1 行）

```sql
SELECT user_id,user_name,nick_name,status,del_flag,login_ip,login_date,create_time FROM sys_user WHERE user_name = 'ewt_admin'
```

| user_id 用户ID | user_name 用户账号 | nick_name 用户昵称 | status 账号状态（0正常 1停用 2过期） | del_flag 删除标志（0代表存在 2代表删除） | login_ip 最后登录IP | login_date 最后登录时间 | create_time 创建时间 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 196 | ewt_admin | 系统管理员 | 0 | 0 | 127.0.0.1 | 2026-12-22 10:12:03 | 2026-11-23 14:40:29 |

#### 2. dashboard — overview 看板SQL复算(2026-12,上月2026-11)（返回 1 行）

```sql
SELECT (SELECT COUNT(1) FROM dev_device WHERE is_deleted = 0) AS batteryTotal, (SELECT COUNT(1) FROM dev_device WHERE is_deleted = 0 AND create_time >= '2026-12-01 00:00:00' AND create_time < '2027-01-01 00:00:00') AS monthInbound, (SELECT COUNT(1) FROM dev_device WHERE is_deleted = 0 AND activation_time >= '2026-12-01 00:00:00' AND activation_time < '2027-01-01 00:00:00') AS monthSold, (SELECT COUNT(1) FROM dev_device WHERE is_deleted = 0 AND full_lifecycle_status IN (1,2)) AS stockRemain, (SELECT COUNT(1) FROM dev_device WHERE is_deleted = 0 AND create_time >= '2026-11-01 00:00:00' AND create_time < '2026-12-01 00:00:00') AS lastMonthInbound, (SELECT COUNT(1) FROM dev_device WHERE is_deleted = 0 AND activation_time >= '2026-11-01 00:00:00' AND activation_time < '2026-12-01 00:00:00') AS lastMonthSold, (SELECT COUNT(1) FROM dev_device WHERE is_deleted = 0 AND activation_time IS NOT NULL) AS totalSold, (SELECT COUNT(1) FROM sys_user WHERE account_type = 'dealer' AND del_flag = '0') AS dealerTotal, (SELECT COUNT(1) FROM sys_user WHERE account_type = 'dealer' AND del_flag = '0' AND create_time >= '2026-12-01 00:00:00' AND create_time < '2027-01-01 00:00:00') AS dealerNewMonth, (SELECT COUNT(1) FROM dev_device d WHERE d.is_deleted = 0 AND d.full_lifecycle_status IN (1,2) AND d.customer_id IN (SELECT CAST(u.user_id AS CHAR) COLLATE utf8mb4_general_ci FROM sys_user u WHERE u.account_type = 'dealer' AND u.del_flag = '0')) AS dealerStock, (SELECT COUNT(1) FROM dev_device d WHERE d.is_deleted = 0 AND d.activation_time >= '2026-12-01 00:00:00' AND d.activation_time < '2027-01-01 00:00:00' AND d.customer_id IN (SELECT CAST(u.user_id AS CHAR) COLLATE utf8mb4_general_ci FROM sys_user u WHERE u.account_type = 'dealer' AND u.del_flag = '0')) AS dealerMonthSold, (SELECT COUNT(1) FROM dev_device d WHERE d.is_deleted = 0 AND d.activation_time >= '2026-11-01 00:00:00' AND d.activation_time < '2026-12-01 00:00:00' AND d.customer_id IN (SELECT CAST(u.user_id AS CHAR) COLLATE utf8mb4_general_ci FROM sys_user u WHERE u.account_type = 'dealer' AND u.del_flag = '0')) AS dealerLastMonthSold, (SELECT COUNT(1) FROM dev_device d WHERE d.is_deleted = 0 AND d.activation_time IS NOT NULL AND d.customer_id IN (SELECT CAST(u.user_id AS CHAR) COLLATE utf8mb4_general_ci FROM sys_user u WHERE u.account_type = 'dealer' AND u.del_flag = '0')) AS dealerTotalSold
```

| batteryTotal | monthInbound 本月入库 | monthSold 本月售出 | stockRemain 库存剩余（在库） | lastMonthInbound 上月入库 | lastMonthSold | totalSold 累计售出 | dealerTotal 经销商总数 | dealerNewMonth 本月新增经销商 | dealerStock 经销商库存 | dealerMonthSold 经销商本月售出 | dealerLastMonthSold 经销商上月售出 | dealerTotalSold 经销商累计售出 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 95 | 95 | 3 | 34 | 0 | 19 | 22 | 11 | 11 | 31 | 3 | 16 | 19 |

### 管理端-电池列表与详情（2 条 SQL）

#### 1. dev_device — 按 SN 搜索 R18-SN-C（返回 1 行）

```sql
SELECT device_id,pack_serial_no,bms_board_sn,ble_mac,model_id,activation_status,maintenance_status,full_lifecycle_status,customer_id,status FROM dev_device WHERE pack_serial_no LIKE '%R18-SN-C%' AND is_deleted = 0
```

| device_id 设备ID | pack_serial_no PACK序列号 | bms_board_sn BMS板SN | ble_mac 蓝牙MAC地址 | model_id 电池型号ID(关联型号) | activation_status 激活状态(0x00:未激活 0x01:激活成功 0x02:激活失败) | maintenance_status 维保状态(0x00:未开启 0x01:已开启) | full_lifecycle_status 全生命周期状态(0x01:已入库待售 0x02:出库中流转中 0x03:已分配已转移 0x04:已售出 0x05:维修中售后 0x06:待回收 0x07:回收中 0x08:已回收 0x09:已报废) | customer_id 所属客户 | status 型号状态(0x01:启用 0x02:停用)，自型号镜像；非设备生命周期 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| DEV-R18-C | R18-SN-C | R18-BMS-C | A1:18:00:00:00:01 | MODEL-GAUSS-DEMO | 1 | 1 | 4 | 307 | 1 |

#### 2. dev_device — 本轮全部测试设备总览（返回 7 行）

```sql
SELECT device_id,pack_serial_no,ble_mac,activation_status,maintenance_status,full_lifecycle_status,warranty_status,create_by FROM dev_device WHERE device_id LIKE 'DEV-R18-%' AND is_deleted = 0 ORDER BY device_id
```

| device_id 设备ID | pack_serial_no PACK序列号 | ble_mac 蓝牙MAC地址 | activation_status 激活状态(0x00:未激活 0x01:激活成功 0x02:激活失败) | maintenance_status 维保状态(0x00:未开启 0x01:已开启) | full_lifecycle_status 全生命周期状态(0x01:已入库待售 0x02:出库中流转中 0x03:已分配已转移 0x04:已售出 0x05:维修中售后 0x06:待回收 0x07:回收中 0x08:已回收 0x09:已报废) | warranty_status 质保状态(0x01:有效 0x02:已到期 0x03:已失效 0x04:已注销) | create_by 创建人 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| DEV-R18-BAT | R18-SN-BAT | A1:18:00:00:00:07 | 0 | 0 | 1 | NULL | r18-regress |
| DEV-R18-C | R18-SN-C | A1:18:00:00:00:01 | 1 | 1 | 4 | 1 | r18-regress |
| DEV-R18-EXC | R18-SN-EXC | A1:18:00:00:00:04 | 0 | 0 | 1 | NULL | r18-regress |
| DEV-R18-MNT | R18-SN-MNT | A1:18:00:00:00:06 | 0 | 0 | 1 | 2 | r18-regress |
| DEV-R18-REP | R18-SN-REP | A1:18:00:00:00:02 | 0 | 0 | 5 | NULL | r18-regress |
| DEV-R18-RET | R18-SN-RET | A1:18:00:00:00:03 | 0 | 0 | 1 | NULL | r18-regress |
| DEV-R18-STK | R18-SN-STK | A1:18:00:00:00:05 | 0 | 0 | 1 | NULL | r18-regress |

### 管理端-批处理检测（3 条 SQL）

#### 1. operation_batch_check_record — 最新记录(按时间倒序前5)（返回 4 行）

```sql
SELECT id,device_id,device_sn,mac,model_name,check_time,duration_ms,operator_id,operator,passed,series_count,rated_capacity,total_voltage,current,soc,remaining_capacity,cycle_count,max_cell_temp,voltage_diff,charge_mos,discharge_mos,cell_voltages,create_by,create_time FROM operation_batch_check_record WHERE is_deleted = 0 ORDER BY create_time DESC LIMIT 5
```

| id 主键ID | device_id 设备ID(dev_device.device_id) | device_sn 电池SN(dev_device.pack_serial_no) | mac 蓝牙MAC(dev_device.ble_mac) | model_name 电池型号名称 | check_time 检测时间 | duration_ms 检测耗时(毫秒) | operator_id 操作人ID | operator 操作人 | passed 检测结果(1成功 0失败) | series_count 电池串数 | rated_capacity 标称容量(0.01Ah) | total_voltage 总电压(V) | current 电流(A) | soc SOC(%) | remaining_capacity 剩余容量(Ah) | cycle_count 循环次数 | max_cell_temp 最高单体温度(℃) | voltage_diff 压差(V) | charge_mos 充电MOS状态 | discharge_mos 放电MOS状态 | cell_voltages 单体电压列表(V) | create_by 创建者 | create_time 创建时间 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 393707258530504709 | wyy001 | PACK-X7K2M9QP4LRX | NULL | GAUSS-DEMO | 2026-12-22 10:12:05 | 69 | 196 | 系统管理员 | 1 | 25 | 0 | 60.000 | 284.990 | 10.00 | 76.560 | 121 | 91.40 | 0.3840 | 1 | 1 | [3.164,3.27,3.427,3.361,3.158,3.47,3.293,3.523,3.161,3.268,3.476,3.542,3.289,3.162,3.421,3.29] | 系统管理员 | 2026-12-22 10:12:05 |
| 392347018929119234 | wyy001 | PACK-X7K2M9QP4LRX | NULL | GAUSS-DEMO | 2026-12-18 16:06:59 | 54 | 196 | 系统管理员 | 1 | 25 | 0 | 60.000 | 285.160 | 10.00 | 70.650 | 121 | 78.50 | 0.5030 | 1 | 1 | [3.384,3.057,3.079,3.316,3.283,3.211,3.476,3.384,3.114,3.338,3.52,3.478,3.451,3.427,3.56,3.157] | 系统管理员 | 2026-12-18 16:06:58 |
| BC-MGMT-TEST-001 | DEV-MGMT-TEST-001 | A5:36:FA:33:2F:D2 | A5:36:FA:33:2F:D2 | V48-2 | 2026-12-11 16:49:33 | 18320 | 1 | admin | 1 | 16 | 2400 | 53.120 | 5.200 | 92.00 | 22.100 | 36 | 31.50 | 0.0160 | 1 | 1 | ["3.320","3.323","3.326","3.320","3.323","3.326","3.320","3.323","3.326","3.320","3.323","3.326","3.320","3.323","3.326","3.320"] | admin | 2026-12-11 16:49:33 |
| BC-MGMT-TEST-002 | DEV-MGMT-TEST-001 | A5:36:FA:33:2F:D2 | A5:36:FA:33:2F:D2 | V48-2 | 2026-12-11 16:49:33 | 18320 | 1 | admin | 0 | 16 | 2400 | 53.120 | 5.200 | 92.00 | 22.100 | 36 | 31.50 | 0.0160 | 1 | 1 | ["3.320","3.323","3.326","3.320","3.323","3.326","3.320","3.323","3.326","3.320","3.323","3.326","3.320","3.323","3.326","3.320"] | admin | 2026-12-11 16:49:33 |

#### 2. operation_batch_check_item — 对应明细(最新记录)（返回 6 行）

```sql
SELECT item.* FROM operation_batch_check_item item JOIN (SELECT id FROM operation_batch_check_record WHERE is_deleted = 0 ORDER BY create_time DESC LIMIT 1) t ON item.record_id = t.id ORDER BY item.sort ASC
```

| id 主键ID | record_id 检测记录ID | item_key 检测项编码 | item_label 检测项名称 | standard 检测标准(经销商输入) | check_value 检测数据(电池实时参数) | passed 检测结果(1成功 0失败) | sort 排序 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 393707258526310400 | 393707258530504709 | series | 串数 | 10 ~ 30串 | 25 | 1 | 1 |
| 393707258530504704 | 393707258530504709 | voltage | 总电压 | 50 ~ 80V | 60 | 1 | 2 |
| 393707258530504705 | 393707258530504709 | capacity | 剩余容量 | 50 ~ 100Ah | 76.56 | 1 | 3 |
| 393707258530504706 | 393707258530504709 | soc | SOC | 0 ~ 100% | 10 | 1 | 4 |
| 393707258530504707 | 393707258530504709 | cycles | 循环次数 | 0 ~ 500次 | 121 | 1 | 5 |
| 393707258530504708 | 393707258530504709 | temp | 温度 | 0 ~ 100℃ | 75.6, 91.4, 70.1 | 1 | 6 |

#### 3. operation_batch_check_record — 本轮设备是否存在（返回 1 行）

```sql
SELECT COUNT(*) AS cnt FROM operation_batch_check_record WHERE device_id = 'wyy001' OR device_sn = 'PACK-X7K2M9QP4LRX'
```

| cnt 记录数 |
| --- |
| 2 |

### 管理端-售后管理（4 条 SQL）

#### 1. operation_ticket — 售后工单(报修/退货/换货)（返回 3 行）

```sql
SELECT id,ticket_no,ticket_type,title,device_sn,device_model,dealer_name,status,priority,source,description,images,handler_name,create_by,create_time FROM operation_ticket WHERE device_sn IN ('R18-SN-REP','R18-SN-RET','R18-SN-EXC') AND is_deleted = 0 ORDER BY create_time ASC
```

| id 主键ID | ticket_no 工单编号 | ticket_type 工单类型：2=一键报修 3=退货 4=换货 | title 工单标题 | device_sn 设备编号 | device_model 规格型号 | dealer_name 经销商名称 | status 工单状态 1=待受理 2=处理中 3=已审核 4=待回收 5=回收中 6=待入库确认 7=已完成 8=待审核 9=已拒绝 | priority 优先级 1=低 2=中 3=高 | source 工单来源 1=告警自动 2=人工创建 | description 问题描述 | images 现场图片URL列表（JSON数组 [{name,url}]） | handler_name 当前处理人 | create_by 创建人 | create_time 创建时间 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 393707259797184512 | BX-261222-001 | 2 | 一键报修-R18-SN-REP | R18-SN-REP | GAUSS-DEMO | R18测试经销商 | 2 | 2 | 2 | R18回归一键报修：电池无法充电 | [{"name":"现场照片","url":"https://example.com/r18/repair-1.jpg"},{"name":"现场照片","url":"https://example.com/r18/repair-2.jpg"}] | admin | 系统管理员 | 2026-12-22 10:12:05 |
| 393707261546209280 | TH-261222-001 | 3 | 退货-R18-SN-RET | R18-SN-RET | GAUSS-DEMO | R18测试经销商 | 7 | 2 | 2 | R18回归退货申请 | [{"name":"现场照片","url":"https://example.com/r18/return-1.jpg"}] | admin | 系统管理员 | 2026-12-22 10:12:05 |
| 393707263169404928 | HH-261222-001 | 4 | 换货-R18-SN-EXC | R18-SN-EXC | GAUSS-DEMO | R18测试经销商 | 7 | 2 | 2 | R18回归换货申请 | [{"name":"现场照片","url":"https://example.com/r18/exchange-1.jpg"},{"name":"现场照片","url":"https://example.com/r18/exchange-2.jpg"}] | admin | 系统管理员 | 2026-12-22 10:12:06 |

#### 2. operation_ticket_node — 工单节点流水（返回 6 行）

```sql
SELECT n.id,n.ticket_id,n.node_code,n.node_name,n.node_time,n.operator,n.remark FROM operation_ticket_node n JOIN operation_ticket t ON t.id = n.ticket_id WHERE t.device_sn IN ('R18-SN-REP','R18-SN-RET','R18-SN-EXC') AND n.is_deleted = 0 ORDER BY n.id ASC
```

| id 主键ID | ticket_id 工单ID | node_code 节点编码 CREATE/SUBMIT/ACCEPT/PROCESS/AUDIT/RECYCLE/WAREHOUSE/FINISH/REJECT | node_name 节点名称 | node_time 节点时间 | operator 操作人 | remark 备注 |
| --- | --- | --- | --- | --- | --- | --- |
| 393707260015288320 | 393707259797184512 | CREATE | 创建工单 | 2026-12-22 10:12:05 | 系统管理员 | 管理端小程序一键报修 |
| 393707261739147264 | 393707261546209280 | CREATE | 创建工单 | 2026-12-22 10:12:06 | 系统管理员 | 管理端小程序退货 |
| 393707263358148608 | 393707263169404928 | CREATE | 创建工单 | 2026-12-22 10:12:06 | 系统管理员 | 管理端小程序换货 |
| 393707264712908800 | 393707259797184512 | ACCEPT | 受理 | 2026-12-22 10:12:07 | admin | R18回归PC受理 |
| 393707265652432896 | 393707261546209280 | WAREHOUSE | 入库确认：重新入库 | 2026-12-22 10:12:07 | admin | R18回归PC确认入库 |
| 393707266554208256 | 393707263169404928 | WAREHOUSE | 入库确认：重新入库 | 2026-12-22 10:12:07 | admin | R18回归PC确认入库 |

#### 3. operation_warranty_lifecycle — 售后生命周期节点（返回 5 行）

```sql
SELECT id,device_id,device_sn,node_code,node_name,node_time,event_status,operator,biz_type,biz_id,biz_no,source_type,remark FROM operation_warranty_lifecycle WHERE device_sn IN ('R18-SN-REP','R18-SN-RET','R18-SN-EXC') ORDER BY id ASC
```

| id 主键ID | device_id 设备ID(dev_device.device_id) | device_sn 设备编号 | node_code 节点编码：DEVICE_IMPORT=设备落库 START_MAINTENANCE=开启维保 DEVICE_ALLOCATE=设备分配 DEVICE_TRANSFER_IN=调拨确认入库 DEVICE_TRANSFER_OUT=调拨退回 DEVICE_ACTIVATE=设备激活 DEVICE_BIND=绑定终端 DEVICE_UNBIND=解绑终端 DEVICE_RENEW=设备续费 DEVICE_OTA=固件升级 DEVICE_REPORT_FAULT=设备报修 DEVICE_REPLACE_BMS=设备换BMS板 DEVICE_REBIND_SECRET=更换秘钥 DEVICE_RETURN=设备退货 DEVICE_EXCHANGE=设备换货 DEVICE_SCRAP=设备报废 | node_name 节点名称 | node_time 节点发生时间（未发生为空，前端灰显） | event_status 事件状态：1=待确认 2=已完成/已入库 3=已退回/失败 | operator 操作人 | biz_type 业务类型：DEVICE=设备管理 TRANSFER=调拨 WARRANTY=维保/售后 | biz_id 业务单据ID（调拨单ID/工单ID/售后单ID） | biz_no 业务单号（调拨单号/工单号） | source_type 来源：ADMIN=后台新增 EXCEL_IMPORT=Excel导入 PC_SUBMIT=上位机 TRANSFER=调拨 ADMIN_EDIT=后台编辑 | remark 备注 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 393707260195643392 | DEV-R18-REP | R18-SN-REP | DEVICE_REPORT_FAULT | 设备报修 | 2026-12-22 10:12:06 | 2 | 系统管理员 | WARRANTY | 393707259797184512 | BX-261222-001 | MINIAPP | NULL |
| 393707261919502336 | DEV-R18-RET | R18-SN-RET | DEVICE_RETURN | 设备退货 | 2026-12-22 10:12:06 | 2 | 系统管理员 | WARRANTY | 393707261546209280 | TH-261222-001 | MINIAPP | NULL |
| 393707263555280896 | DEV-R18-EXC | R18-SN-EXC | DEVICE_EXCHANGE | 设备换货 | 2026-12-22 10:12:06 | 2 | 系统管理员 | WARRANTY | 393707263169404928 | HH-261222-001 | MINIAPP | NULL |
| 393707266013143040 | NULL | R18-SN-RET | DEVICE_RETURN | 设备退货 | 2026-12-22 10:12:07 | 2 | admin | WARRANTY | 393707261546209280 | TH-261222-001 | ADMIN | NULL |
| 393707266902335488 | NULL | R18-SN-EXC | DEVICE_EXCHANGE | 设备换货 | 2026-12-22 10:12:07 | 2 | admin | WARRANTY | 393707263169404928 | HH-261222-001 | ADMIN | NULL |

#### 4. dev_device — 售后设备当前状态（返回 3 行）

```sql
SELECT device_id,pack_serial_no,activation_status,maintenance_status,full_lifecycle_status,warranty_status,update_by,update_time FROM dev_device WHERE device_id IN ('DEV-R18-REP','DEV-R18-RET','DEV-R18-EXC') AND is_deleted = 0 ORDER BY device_id
```

| device_id 设备ID | pack_serial_no PACK序列号 | activation_status 激活状态(0x00:未激活 0x01:激活成功 0x02:激活失败) | maintenance_status 维保状态(0x00:未开启 0x01:已开启) | full_lifecycle_status 全生命周期状态(0x01:已入库待售 0x02:出库中流转中 0x03:已分配已转移 0x04:已售出 0x05:维修中售后 0x06:待回收 0x07:回收中 0x08:已回收 0x09:已报废) | warranty_status 质保状态(0x01:有效 0x02:已到期 0x03:已失效 0x04:已注销) | update_by 更新人 | update_time 更新时间 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| DEV-R18-EXC | R18-SN-EXC | 0 | 0 | 1 | NULL | admin | 2026-12-22 10:12:07 |
| DEV-R18-REP | R18-SN-REP | 0 | 0 | 5 | NULL | 系统管理员 | 2026-12-22 10:12:05 |
| DEV-R18-RET | R18-SN-RET | 0 | 0 | 1 | NULL | admin | 2026-12-22 10:12:06 |

### 管理端-出入库（4 条 SQL）

#### 1. operation_ticket — 出入库工单（返回 2 行）

```sql
SELECT id,ticket_no,ticket_type,title,device_sn,device_model,dealer_name,status,source,description,handler_name,create_by,create_time FROM operation_ticket WHERE device_sn = 'R18-SN-STK' AND is_deleted = 0 ORDER BY create_time ASC
```

| id 主键ID | ticket_no 工单编号 | ticket_type 工单类型：2=一键报修 3=退货 4=换货 | title 工单标题 | device_sn 设备编号 | device_model 规格型号 | dealer_name 经销商名称 | status 工单状态 1=待受理 2=处理中 3=已审核 4=待回收 5=回收中 6=待入库确认 7=已完成 8=待审核 9=已拒绝 | source 工单来源 1=告警自动 2=人工创建 | description 问题描述 | handler_name 当前处理人 | create_by 创建人 | create_time 创建时间 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 393707267510509568 | CK-261222-001 | 5 | 出库-R18-SN-STK | R18-SN-STK | GAUSS-DEMO | R18测试经销商 | 7 | 2 | R18回归出库 | NULL | 系统管理员 | 2026-12-22 10:12:07 |
| 393707268475199488 | RK-261222-001 | 6 | 入库-R18-SN-STK | R18-SN-STK | GAUSS-DEMO | R18测试经销商 | 7 | 2 | R18回归入库 | NULL | 系统管理员 | 2026-12-22 10:12:07 |

#### 2. operation_ticket_node — 出入库节点（返回 2 行）

```sql
SELECT n.id,n.ticket_id,n.node_code,n.node_name,n.node_time,n.operator,n.remark FROM operation_ticket_node n JOIN operation_ticket t ON t.id = n.ticket_id WHERE t.device_sn = 'R18-SN-STK' AND n.is_deleted = 0 ORDER BY n.id ASC
```

| id 主键ID | ticket_id 工单ID | node_code 节点编码 CREATE/SUBMIT/ACCEPT/PROCESS/AUDIT/RECYCLE/WAREHOUSE/FINISH/REJECT | node_name 节点名称 | node_time 节点时间 | operator 操作人 | remark 备注 |
| --- | --- | --- | --- | --- | --- | --- |
| 393707267699253248 | 393707267510509568 | PROCESS | 出库处理 | 2026-12-22 10:12:07 | 系统管理员 | 管理端小程序出库 |
| 393707268668137472 | 393707268475199488 | WAREHOUSE | 入库确认 | 2026-12-22 10:12:08 | 系统管理员 | 管理端小程序入库 |

#### 3. dev_device — 出入库设备状态（返回 1 行）

```sql
SELECT device_id,pack_serial_no,activation_status,maintenance_status,full_lifecycle_status,warranty_status,update_by,update_time FROM dev_device WHERE device_id = 'DEV-R18-STK' AND is_deleted = 0
```

| device_id 设备ID | pack_serial_no PACK序列号 | activation_status 激活状态(0x00:未激活 0x01:激活成功 0x02:激活失败) | maintenance_status 维保状态(0x00:未开启 0x01:已开启) | full_lifecycle_status 全生命周期状态(0x01:已入库待售 0x02:出库中流转中 0x03:已分配已转移 0x04:已售出 0x05:维修中售后 0x06:待回收 0x07:回收中 0x08:已回收 0x09:已报废) | warranty_status 质保状态(0x01:有效 0x02:已到期 0x03:已失效 0x04:已注销) | update_by 更新人 | update_time 更新时间 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| DEV-R18-STK | R18-SN-STK | 0 | 0 | 1 | NULL | 系统管理员 | 2026-12-22 10:12:07 |

#### 4. operation_warranty_lifecycle — 出入库生命周期（返回 2 行）

```sql
SELECT id,device_sn,node_code,node_name,node_time,event_status,operator,biz_type,biz_id,biz_no,source_type FROM operation_warranty_lifecycle WHERE device_sn = 'R18-SN-STK' ORDER BY id ASC
```

| id 主键ID | device_sn 设备编号 | node_code 节点编码：DEVICE_IMPORT=设备落库 START_MAINTENANCE=开启维保 DEVICE_ALLOCATE=设备分配 DEVICE_TRANSFER_IN=调拨确认入库 DEVICE_TRANSFER_OUT=调拨退回 DEVICE_ACTIVATE=设备激活 DEVICE_BIND=绑定终端 DEVICE_UNBIND=解绑终端 DEVICE_RENEW=设备续费 DEVICE_OTA=固件升级 DEVICE_REPORT_FAULT=设备报修 DEVICE_REPLACE_BMS=设备换BMS板 DEVICE_REBIND_SECRET=更换秘钥 DEVICE_RETURN=设备退货 DEVICE_EXCHANGE=设备换货 DEVICE_SCRAP=设备报废 | node_name 节点名称 | node_time 节点发生时间（未发生为空，前端灰显） | event_status 事件状态：1=待确认 2=已完成/已入库 3=已退回/失败 | operator 操作人 | biz_type 业务类型：DEVICE=设备管理 TRANSFER=调拨 WARRANTY=维保/售后 | biz_id 业务单据ID（调拨单ID/工单ID/售后单ID） | biz_no 业务单号（调拨单号/工单号） | source_type 来源：ADMIN=后台新增 EXCEL_IMPORT=Excel导入 PC_SUBMIT=上位机 TRANSFER=调拨 ADMIN_EDIT=后台编辑 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 393707267871219712 | R18-SN-STK | DEVICE_ALLOCATE | 设备分配 | 2026-12-22 10:12:07 | 2 | 系统管理员 | TRANSFER | 393707267510509568 | CK-261222-001 | MINIAPP |
| 393707268844298240 | R18-SN-STK | DEVICE_TRANSFER_IN | 调拨确认入库 | 2026-12-22 10:12:08 | 2 | 系统管理员 | TRANSFER | 393707268475199488 | RK-261222-001 | MINIAPP |

### 管理端-维保（3 条 SQL）

#### 1. operation_warranty_device — 维保主体（返回 1 行）

```sql
SELECT id,device_id,device_sn,mac,status,bind_user,bind_phone,activate_time,warranty_start,warranty_end_time,warranty_months FROM operation_warranty_device WHERE device_sn = 'R18-SN-MNT' AND is_deleted = 0 ORDER BY create_time DESC LIMIT 1
```

| id 主键ID | device_id 设备ID | device_sn 设备编号（电池SN） | mac MAC/蓝牙地址 | status 维保状态：1=在保 2=已过保 3=已退换 4=已报废,5-报修 | bind_user 绑定用户 | bind_phone 绑定用户联系电话 | activate_time 激活时间（激活即起保） | warranty_start 质保生效时间 | warranty_end_time 保修有效期至（激活+保修月数） | warranty_months 保修有效期（月，方案快照） |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 393707269490221056 | DEV-R18-MNT | R18-SN-MNT | A1:18:00:00:00:06 | 2 | NULL | NULL | NULL | NULL | NULL | NULL |

#### 2. dev_device — 维保设备状态（返回 1 行）

```sql
SELECT device_id,pack_serial_no,activation_status,maintenance_status,full_lifecycle_status,warranty_status,last_maintenance_time,update_by,update_time FROM dev_device WHERE device_id = 'DEV-R18-MNT' AND is_deleted = 0
```

| device_id 设备ID | pack_serial_no PACK序列号 | activation_status 激活状态(0x00:未激活 0x01:激活成功 0x02:激活失败) | maintenance_status 维保状态(0x00:未开启 0x01:已开启) | full_lifecycle_status 全生命周期状态(0x01:已入库待售 0x02:出库中流转中 0x03:已分配已转移 0x04:已售出 0x05:维修中售后 0x06:待回收 0x07:回收中 0x08:已回收 0x09:已报废) | warranty_status 质保状态(0x01:有效 0x02:已到期 0x03:已失效 0x04:已注销) | last_maintenance_time 最后维护时间 | update_by 更新人 | update_time 更新时间 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| DEV-R18-MNT | R18-SN-MNT | 0 | 0 | 1 | 2 | NULL | 系统管理员 | 2026-12-22 10:12:08 |

#### 3. operation_warranty_lifecycle — 维保开/关节点（返回 2 行）

```sql
SELECT id,device_id,device_sn,node_code,node_name,node_time,event_status,finish_time,operator,biz_type,biz_id,biz_no,source_type,remark FROM operation_warranty_lifecycle WHERE device_sn = 'R18-SN-MNT' ORDER BY id ASC
```

| id 主键ID | device_id 设备ID(dev_device.device_id) | device_sn 设备编号 | node_code 节点编码：DEVICE_IMPORT=设备落库 START_MAINTENANCE=开启维保 DEVICE_ALLOCATE=设备分配 DEVICE_TRANSFER_IN=调拨确认入库 DEVICE_TRANSFER_OUT=调拨退回 DEVICE_ACTIVATE=设备激活 DEVICE_BIND=绑定终端 DEVICE_UNBIND=解绑终端 DEVICE_RENEW=设备续费 DEVICE_OTA=固件升级 DEVICE_REPORT_FAULT=设备报修 DEVICE_REPLACE_BMS=设备换BMS板 DEVICE_REBIND_SECRET=更换秘钥 DEVICE_RETURN=设备退货 DEVICE_EXCHANGE=设备换货 DEVICE_SCRAP=设备报废 | node_name 节点名称 | node_time 节点发生时间（未发生为空，前端灰显） | event_status 事件状态：1=待确认 2=已完成/已入库 3=已退回/失败 | finish_time 完成时间（确认入库/退回/办结） | operator 操作人 | biz_type 业务类型：DEVICE=设备管理 TRANSFER=调拨 WARRANTY=维保/售后 | biz_id 业务单据ID（调拨单ID/工单ID/售后单ID） | biz_no 业务单号（调拨单号/工单号） | source_type 来源：ADMIN=后台新增 EXCEL_IMPORT=Excel导入 PC_SUBMIT=上位机 TRANSFER=调拨 ADMIN_EDIT=后台编辑 | remark 备注 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 393707269666381824 | DEV-R18-MNT | R18-SN-MNT | START_MAINTENANCE | 开启维保 | 2026-12-22 10:12:08 | 2 | NULL | 系统管理员 | DEVICE | NULL | NULL | MINIAPP | NULL |
| 393707270631071744 | DEV-R18-MNT | R18-SN-MNT | STOP_MAINTENANCE | 关闭维保 | 2026-12-22 10:12:08 | 2 | NULL | 系统管理员 | DEVICE | NULL | NULL | MINIAPP | NULL |

## 6. 三端登录校验与鉴权隔离（15/15）

验证时间 2026/12/24 09:40:02；覆盖 PC 管理后台、管理端小程序（管理员/经销商）、C 端小程序的正确登录、错误密码拒绝、无 token / 伪造 token 拦截，以及跨端越权访问拦截。

| 编号 | 检查项 | 实际响应 | 结果 |
| --- | --- | --- | --- |
| L-PC | PC 平台后台 admin 登录 | {"status":200,"code":200,"tokenLen":236} | PASS |
| L-ADMIN | 管理端小程序超级管理员 admin 登录 | {"status":200,"code":200,"roleType":"admin","tokenLen":239} | PASS |
| L-DEALER | 管理端小程序经销商 store_py_a 登录 | {"status":200,"code":200,"roleType":"dealer","tokenLen":248} | PASS |
| L-C | C 端小程序用户 13900000001 登录 | {"status":200,"code":200,"tokenLen":270} | PASS |
| L-BADPW | 错误密码登录应被拒绝 | {"status":200,"code":500,"msg":"用户不存在/密码错误"} | PASS |
| G-NOAUTH | 无 token 访问受保护接口应返回 401 | {"status":200,"code":401,"msg":"令牌不能为空"} | PASS |
| G-BADTOKEN | 伪造 token 访问受保护接口应返回 401 | {"status":200,"code":401,"msg":"令牌已过期或验证不正确！"} | PASS |
| A-C-SELF | C 端 token 访问自身业务接口 /app/battery/list | {"status":200,"code":200} | PASS |
| A-STAFF-SELF | 管理端 token 访问自身业务接口 /operation/staff/info | {"status":200,"code":200} | PASS |
| A-PC-SELF | PC token 访问 PC 管理接口 /system/user/list | {"status":200,"code":200} | PASS |
| P-01 | C 端 token 越权访问 /system/user/list 应拒绝 | {"status":200,"code":401,"msg":"APP账号无权访问管理平台"} | PASS |
| P-02 | 管理端 token 越权访问 /system/user/list 应拒绝 | {"status":200,"code":401,"msg":"管理端小程序账号无权访问该接口"} | PASS |
| P-03 | PC token 越权访问管理端专属 /operation/device/list 应拒绝 | {"status":200,"code":401,"msg":"仅限管理端小程序账号访问"} | PASS |
| P-04 | C 端 token 越权访问管理端接口 /operation/device/list 应拒绝 | {"status":200,"code":401,"msg":"APP账号无权访问管理平台"} | PASS |
| P-05 | 经销商 token 越权访问 /system/user/list 应拒绝 | {"status":200,"code":401,"msg":"管理端小程序账号无权访问该接口"} | PASS |

## 7. UI 逐页回归基线（84 页：管理员端 31 / 经销商端 31 / C 端 22）

页面基线由回归报告「七、小程序 UI 回归」逐页用例抽取：编号 / 所属模块 / 功能 / 目标路由 / 结果 / 页面 data 长度（字符数，阈值 ≥ 10）/ 截图证据文件。
每页的完整操作步骤、预期结果、实际结果与页面 data 片段见原回归报告；截图路径相对报告静态目录（管理员端 `shots/admin/`、经销商端 `shots/dealer/`、C 端 `shots/c/`）。

### 管理端小程序（管理员端） · 31/31 通过

| 编号 | 模块 | 功能 | 页面路由 | 结果 | data 长度 | 截图证据 |
| --- | --- | --- | --- | --- | --- | --- |
| A-00a | 登录 | 用户密码登录 | `/pages/login/login` | PASS | 239 | `shots/admin/A-00a-登录-用户密码登录.png` |
| A-00b | 登录 | 扫码登录 | `/pages/login/login` | PASS | 643 | `shots/admin/A-00b-登录-扫码登录.png` |
| A-01 | 首页 | 数据总览 | `/pages/index/index` | PASS | 673 | `shots/admin/A-01-首页-数据总览.png` |
| A-02 | 电池 | 电池列表 | `/pages/battery/list` | PASS | 73587 | `shots/admin/A-02-电池-电池列表.png` |
| A-03 | 电池 | 电池详情 | `/pages/battery/detail?id=fa6cef54bde745548` | PASS | 734 | `shots/admin/A-03-电池-电池详情.png` |
| A-04 | 检测 | 电池检测 | `/pages/batch/batch` | PASS | 1448 | `shots/admin/A-04-检测-电池检测.png` |
| A-05 | 检测 | 电池检测报告 | `/pages/batch/report?id=BC-MGMT-TEST-002` | PASS | 1996 | `shots/admin/A-05-检测-电池检测报告.png` |
| A-06 | 检测 | 检测记录查询 | `/pages/batch/detect-record` | PASS | 945 | `shots/admin/A-06-检测-检测记录查询.png` |
| A-07 | 检测 | 生产记录 | `/pages/produce/produce` | PASS | 988 | `shots/admin/A-07-检测-生产记录.png` |
| A-08 | 出入库 | 出入库管理 | `/pages/stock/stock` | PASS | 1192 | `shots/admin/A-08-出入库-出入库管理.png` |
| A-09 | 出入库 | 入库 | `/pages/stock/inbound` | PASS | 1192 | `shots/admin/A-09-出入库-入库.png` |
| A-10 | 出入库 | 入库记录 | `/pages/stock/inbound-record` | PASS | 357 | `shots/admin/A-10-出入库-入库记录.png` |
| A-11 | 出入库 | 出库 | `/pages/stock/outbound` | PASS | 354 | `shots/admin/A-11-出入库-出库.png` |
| A-12 | 出入库 | 出库记录 | `/pages/stock/outbound-record` | PASS | 357 | `shots/admin/A-12-出入库-出库记录.png` |
| A-13 | 售后 | 售后管理 | `/pages/aftermarket/aftermarket` | PASS | 919 | `shots/admin/A-13-售后-售后管理.png` |
| A-14 | 售后 | 售后详情 | `/pages/aftermarket/detail?id=394533627376181248` | PASS | 1014 | `shots/admin/A-14-售后-售后详情.png` |
| A-15 | 售后 | 一键报修 | `/pages/aftermarket/repair` | PASS | 445 | `shots/admin/A-15-售后-一键报修.png` |
| A-16 | 售后 | 退货 | `/pages/aftermarket/return` | PASS | 347 | `shots/admin/A-16-售后-退货.png` |
| A-17 | 售后 | 换货 | `/pages/aftermarket/exchange` | PASS | 388 | `shots/admin/A-17-售后-换货.png` |
| A-18 | 售后 | 执行换货 | `/pages/aftermarket/exchange-execute?id=394789331492151296` | PASS | 512 | `shots/admin/A-18-售后-执行换货.png` |
| A-19 | 售后 | 回收 | `/pages/aftermarket/recycle` | PASS | 22420 | `shots/admin/A-19-售后-回收.png` |
| A-20 | 维保 | 开启维保 | `/pages/maintain/open` | PASS | 199 | `shots/admin/A-20-维保-开启维保.png` |
| A-21 | 维保 | 开启维保记录 | `/pages/maintain/open-record` | PASS | 2880 | `shots/admin/A-21-维保-开启维保记录.png` |
| A-22 | 维保 | 关闭维保 | `/pages/maintain/close` | PASS | 164 | `shots/admin/A-22-维保-关闭维保.png` |
| A-23 | 维保 | 关闭维保记录 | `/pages/maintain/close-record` | PASS | 2322 | `shots/admin/A-23-维保-关闭维保记录.png` |
| A-24 | 工作台 | 工作台 | `/pages/workbench/workbench` | PASS | 2985 | `shots/admin/A-24-工作台-工作台.png` |
| A-25 | 扫码 | 扫描设备 | `/pages/scan/scan` | PASS | 145 | `shots/admin/A-25-扫码-扫描设备.png` |
| A-26 | 我的 | 我的 | `/pages/mine/mine` | PASS | 676 | `shots/admin/A-26-我的-我的.png` |
| A-27 | 我的 | 设置 | `/pages/mine/settings` | PASS | 208 | `shots/admin/A-27-我的-设置.png` |
| A-28 | 我的 | 关于我们 | `/pages/mine/about` | PASS | 112 | `shots/admin/A-28-我的-关于我们.png` |
| A-29 | 我的 | 修改手机号 | `/pages/mine/phone` | PASS | 211 | `shots/admin/A-29-我的-修改手机号.png` |

### 管理端小程序（经销商端） · 31/31 通过

| 编号 | 模块 | 功能 | 页面路由 | 结果 | data 长度 | 截图证据 |
| --- | --- | --- | --- | --- | --- | --- |
| A-00a | 登录 | 用户密码登录 | `/pages/login/login` | PASS | 248 | `shots/dealer/A-00a-登录-用户密码登录.png` |
| A-00b | 登录 | 扫码登录 | `/pages/login/login` | PASS | 643 | `shots/dealer/A-00b-登录-扫码登录.png` |
| A-01 | 首页 | 数据总览 | `/pages/index/index` | PASS | 404 | `shots/dealer/A-01-首页-数据总览.png` |
| A-02 | 电池 | 电池列表 | `/pages/battery/list` | PASS | 100838 | `shots/dealer/A-02-电池-电池列表.png` |
| A-03 | 电池 | 电池详情 | `/pages/battery/detail?id=fa6cef54bde745548` | PASS | 734 | `shots/dealer/A-03-电池-电池详情.png` |
| A-04 | 检测 | 电池检测 | `/pages/batch/batch` | PASS | 1448 | `shots/dealer/A-04-检测-电池检测.png` |
| A-05 | 检测 | 电池检测报告 | `/pages/batch/report?id=BC-MGMT-TEST-002` | PASS | 1996 | `shots/dealer/A-05-检测-电池检测报告.png` |
| A-06 | 检测 | 检测记录查询 | `/pages/batch/detect-record` | PASS | 945 | `shots/dealer/A-06-检测-检测记录查询.png` |
| A-07 | 检测 | 生产记录 | `/pages/produce/produce` | PASS | 988 | `shots/dealer/A-07-检测-生产记录.png` |
| A-08 | 出入库 | 出入库管理 | `/pages/stock/stock` | PASS | 1542 | `shots/dealer/A-08-出入库-出入库管理.png` |
| A-09 | 出入库 | 入库 | `/pages/stock/inbound` | PASS | 1029 | `shots/dealer/A-09-出入库-入库.png` |
| A-10 | 出入库 | 入库记录 | `/pages/stock/inbound-record` | PASS | 930 | `shots/dealer/A-10-出入库-入库记录.png` |
| A-11 | 出入库 | 出库 | `/pages/stock/outbound` | PASS | 354 | `shots/dealer/A-11-出入库-出库.png` |
| A-12 | 出入库 | 出库记录 | `/pages/stock/outbound-record` | PASS | 357 | `shots/dealer/A-12-出入库-出库记录.png` |
| A-13 | 售后 | 售后管理 | `/pages/aftermarket/aftermarket` | PASS | 6807 | `shots/dealer/A-13-售后-售后管理.png` |
| A-14 | 售后 | 售后详情 | `/pages/aftermarket/detail?id=391623983818309632` | PASS | 989 | `shots/dealer/A-14-售后-售后详情.png` |
| A-15 | 售后 | 一键报修 | `/pages/aftermarket/repair` | PASS | 429 | `shots/dealer/A-15-售后-一键报修.png` |
| A-16 | 售后 | 退货 | `/pages/aftermarket/return` | PASS | 347 | `shots/dealer/A-16-售后-退货.png` |
| A-17 | 售后 | 换货 | `/pages/aftermarket/exchange` | PASS | 387 | `shots/dealer/A-17-售后-换货.png` |
| A-18 | 售后 | 执行换货 | `/pages/aftermarket/exchange-execute?id=391560249866461184` | PASS | 496 | `shots/dealer/A-18-售后-执行换货.png` |
| A-19 | 售后 | 回收 | `/pages/aftermarket/recycle` | PASS | 34077 | `shots/dealer/A-19-售后-回收.png` |
| A-20 | 维保 | 开启维保 | `/pages/maintain/open` | PASS | 199 | `shots/dealer/A-20-维保-开启维保.png` |
| A-21 | 维保 | 开启维保记录 | `/pages/maintain/open-record` | PASS | 3001 | `shots/dealer/A-21-维保-开启维保记录.png` |
| A-22 | 维保 | 关闭维保 | `/pages/maintain/close` | PASS | 164 | `shots/dealer/A-22-维保-关闭维保.png` |
| A-23 | 维保 | 关闭维保记录 | `/pages/maintain/close-record` | PASS | 2454 | `shots/dealer/A-23-维保-关闭维保记录.png` |
| A-24 | 工作台 | 工作台 | `/pages/workbench/workbench` | PASS | 2642 | `shots/dealer/A-24-工作台-工作台.png` |
| A-25 | 扫码 | 扫描设备 | `/pages/scan/scan` | PASS | 145 | `shots/dealer/A-25-扫码-扫描设备.png` |
| A-26 | 我的 | 我的 | `/pages/mine/mine` | PASS | 674 | `shots/dealer/A-26-我的-我的.png` |
| A-27 | 我的 | 设置 | `/pages/mine/settings` | PASS | 218 | `shots/dealer/A-27-我的-设置.png` |
| A-28 | 我的 | 关于我们 | `/pages/mine/about` | PASS | 112 | `shots/dealer/A-28-我的-关于我们.png` |
| A-29 | 我的 | 修改手机号 | `/pages/mine/phone` | PASS | 211 | `shots/dealer/A-29-我的-修改手机号.png` |

### C 端小程序（company-bms-lpb-miniapp-c） · 22/22 通过

| 编号 | 模块 | 功能 | 页面路由 | 结果 | data 长度 | 截图证据 |
| --- | --- | --- | --- | --- | --- | --- |
| C-00a | 登录 | 用户密码登录 | `/pages/login/login` | PASS | 270 | `shots/c/C-00a-登录-用户密码登录.png` |
| C-00b | 登录 | 扫码登录 | `/pages/login/login` | PASS | 960 | `shots/c/C-00b-登录-扫码登录.png` |
| C-01 | 首页 | 首页数据总览 | `/pages/index/index` | PASS | 478 | `shots/c/C-01-首页-首页数据总览.png` |
| C-02 | 电池 | 我的电池列表 | `/pages/battery/list` | PASS | 321 | `shots/c/C-02-电池-我的电池列表.png` |
| C-03 | 电池 | 电池详情 | `/pages/battery/detail?id=394789303952351232` | PASS | 1060 | `shots/c/C-03-电池-电池详情.png` |
| C-04 | 电池 | 扫码绑定（SN 预检） | `/pages/battery/scan-bind?sn=REG-C-SN-20261217` | PASS | 435 | `shots/c/C-04-电池-扫码绑定_SN_预检_.png` |
| C-05 | 我的 | 个人中心 | `/pages/mine/mine` | PASS | 4458 | `shots/c/C-05-我的-个人中心.png` |
| C-06 | 我的 | 个人资料 | `/pages/mine/profile` | PASS | 182 | `shots/c/C-06-我的-个人资料.png` |
| C-07 | 我的 | 修改手机号 | `/pages/mine/change-mobile` | PASS | 211 | `shots/c/C-07-我的-修改手机号.png` |
| C-08 | 我的 | 充值套餐选择 | `/pages/mine/recharge` | PASS | 245 | `shots/c/C-08-我的-充值套餐选择.png` |
| C-09 | 我的 | 钱包（当前套餐） | `/pages/mine/wallet` | PASS | 873 | `shots/c/C-09-我的-钱包_当前套餐_.png` |
| C-10 | 我的 | 充值确认/套餐 | `/pages/mine/recharge-plans` | PASS | 209 | `shots/c/C-10-我的-充值确认_套餐.png` |
| C-11 | 我的 | 充值成功页 | `/pages/mine/recharge-success` | PASS | 112 | `shots/c/C-11-我的-充值成功页.png` |
| C-12 | 我的 | 修改密码 | `/pages/mine/change-password` | PASS | 202 | `shots/c/C-12-我的-修改密码.png` |
| C-14 | 我的 | 支付记录 | `/pages/mine/payments` | PASS | 278 | `shots/c/C-14-我的-支付记录.png` |
| C-15 | 我的 | 联系客服 | `/pages/mine/service` | PASS | 367 | `shots/c/C-15-我的-联系客服.png` |
| C-16 | 我的 | 用户协议与隐私政策 | `/pages/mine/agreement` | PASS | 1069 | `shots/c/C-16-我的-用户协议与隐私政策.png` |
| C-17 | 我的 | 关于我们 | `/pages/mine/about` | PASS | 103 | `shots/c/C-17-我的-关于我们.png` |
| C-13 | 我的 | 修改密码成功页 | `/pages/mine/change-password-success` | PASS | 120 | `shots/c/C-13-我的-修改密码成功页.png` |
| C-18 | 账号 | 登录页 | `/pages/login/login` | PASS | 960 | `shots/c/C-18-账号-登录页.png` |
| C-19 | 账号 | 注册页 | `/pages/register/register` | PASS | 583 | `shots/c/C-19-账号-注册页.png` |
| C-20 | 账号 | 重置密码页 | `/pages/auth/reset-password` | PASS | 366 | `shots/c/C-20-账号-重置密码页.png` |
