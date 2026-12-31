# 阿里云短信验证码（号码认证服务）

面向「登录 / 绑定 / 改密」等场景的短信验证码接入：阿里云号码认证服务（dypnsapi）+ 网关匿名放行 + 验证码校验规则。

## 1. 需要什么

- 阿里云账号，开通「号码认证服务」（dypnsapi，短信验证码能力）及企业实名/资质（以控制台为准，待确认）。
- AccessKey ID / AccessKey Secret：建议使用 RAM 子账号并只授予短信验证码发送/校验所需权限（具体策略名与权限范围以控制台为准，待确认）。
- 已审核通过的短信签名：写入 `aliyun.sms.sign-name`。
- 5 个场景的模板 Code：`login`、`change-mobile`、`reset-password`、`bind-mobile`、`verify-mobile`。
- 代码侧依赖：`<app>-backend/auth/pom.xml` 中的 `com.aliyun:dypnsapi20170525`（该 pom 可能被 DLP 透明加密，Read 会乱码，用 Grep 确认即可）。
- 网关放行：外部入口 `/auth/app/sms/**`，需要 AuthFilter 内置匿名 + Nacos `security.ignore.whites`。
- 默认验证码规则：6 位数字、300 秒有效、60 秒发送间隔、模板参数 `{"code":"##code##","min":"5"}`。

## 2. 怎么申请（以控制台为准）

1. 登录阿里云控制台，搜索「号码认证服务」或「短信服务」，开通短信验证码能力并完成企业资质（入口和审核材料以控制台为准，待确认）。
2. 在 RAM 控制台创建子账号并生成 AccessKey，授予 dypnsapi 相关权限；不要把主账号 AK 长期写入配置。
3. 在短信控制台申请签名与模板：模板变量需与代码一致，包含验证码 `code` 与有效分钟数 `min`；审核通过后记录签名名称和各场景模板 Code（变量名和审核规则以控制台为准，待确认）。
4. 将 AK/SK、签名、模板 Code 通过环境变量或密钥管理注入 Nacos，配置值只使用占位符，不落明文。
5. 自动化联调需要取码时：测试环境可临时用脚本调 `SendSmsVerifyCode`（带 `ReturnVerifyCode=true` 可直接拿到验证码，例如 Node 原生 HMAC-SHA1 实现）。**生产必须保持 `ReturnVerifyCode=false`**，脚本里的 AK/SK 不得入库。

## 3. 环境搭建

### 3.1 Nacos 配置（共享配置 `application-${profile}.yml`，auth 读取）

```yaml
aliyun:
  sms:
    enabled: true
    endpoint: dypnsapi.aliyuncs.com
    access-key-id: ${ALIBABA_CLOUD_ACCESS_KEY_ID:<your-ak-id>}
    access-key-secret: ${ALIBABA_CLOUD_ACCESS_KEY_SECRET:<your-ak-secret>}
    sign-name: <your-sms-sign-name>
    template-param-min: 5
    templates:
      login: '<template-code-login>'
      change-mobile: '<template-code-change-mobile>'
      reset-password: '<template-code-reset-password>'
      bind-mobile: '<template-code-bind-mobile>'
      verify-mobile: '<template-code-verify-mobile>'
```

- `AliyunSmsProperties` 前缀为 `aliyun.sms`，`enabled` 默认 `false`，`endpoint` 默认 `dypnsapi.aliyuncs.com`，`templateParamMin` 默认 5。
- 历史 Nacos 快照中的真实测试 AK/SK 禁止照抄；本地可写占位符或使用未启用的配置。

### 3.2 启动与路由

- 服务：gateway 8080、auth 9200；Nacos namespace 随 profile，本地常加 `--spring.cloud.nacos.discovery.namespace=<local-ns>`。
- 网关路由：`/auth/**` 去前缀转发到 auth，因此外部 `POST http://<gateway>/auth/app/sms/send` 对应 auth 内部 `POST /app/sms/send`。
- 白名单：`AuthFilter.ANONYMOUS_PATHS` 内置匿名 `/auth/app/sms/**`、`/auth/app/login/**`、`/auth/app/password/**`、`/auth/app/register`、`/auth/app/staff/login`；Nacos `security.ignore.whites` 中也配置了 `/auth/app/sms/**`。若网关还配置了可选鉴权，带 token 时仍会解析注入，但无 token 也会放行。
- 本地不接真实短信时：可保持 `enabled=false`，此时发送/校验会直接报「短信验证码服务未启用」；要联调真实发送则用测试账号和测试签名，不把测试手机号写入业务库或文档。

### 3.3 联调接口

| 接口 | 作用 |
|---|---|
| `POST /auth/app/sms/send` | 发送验证码，默认 `scene=login` |
| `POST /auth/app/sms/verify` | 校验验证码 |
| `POST /auth/app/sms/login` | 验证码登录（未注册会按手机号自动建号，`sys_user_app.register_source='app-sms'`） |
| `POST /auth/app/sms/register` | 注册 |
| `POST /auth/app/sms/password/reset` | 重置密码（`token_version+1`，旧 token 失效） |

请求示例（占位手机号）：`{"mobile": "<11-digit-mobile>", "scene": "login"}`

## 4. 已知问题

- `aliyun.sms.enabled` 默认 `false`，未启用时 `validateMobile` 直接抛「短信验证码服务未启用」，不是发送失败。
- 模板缺失会直接报错；`scene` 会做归一化（`change-mobile` → `changemobile`），配置模板 key 时注意与归一化后名称一致。
- 手机号格式校验：`^1[3-9]\d{9}$`，不合法会在发送前失败。
- 发送成功判定：阿里云响应 `body.code == "OK"`；失败日志会对敏感信息脱敏。校验成功条件：`body.code == "OK"` 且 `model.verifyResult == "PASS"`。
- 历史日志出现过验证码校验异常；遇到校验失败先让用户重发新码（受 60s 间隔限制）再验证。
- 发送参数固定：`CodeLength=6`、`CodeType=1`、`ValidTime=300`、`Interval=60`、`DuplicatePolicy=1`、`ReturnVerifyCode=false`，不要在生产打开回显验证码。
- 新接口只要挂在 `/auth/app/sms/**` 下就会被 AuthFilter 自动匿名放行，新增接口要评估越权风险。
- 已知缺口（按项目现状核对）：
  - 改密码 `/auth/app/password/change` 后端可能缺失；
  - `/auth/app/login/wechat` 可能仍是「微信一键登录暂未开放，请使用手机号登录」占位；此时 C 端只能用手机号短信登录。
- 测试验证手机号属于敏感信息，禁止写入数据库/脚本/文档。
- 历史 Nacos / 网关快照文件可能含明文测试 AK/SK 和中间件密码；不要复制到新配置，若已进入版本库应轮换密钥。
- `auth/pom.xml` 可能因 DLP 加密无法直接 Read，确认依赖用 Grep。

## 5. 代码索引

| 内容 | 位置 |
|---|---|
| 配置属性 | `<app>-backend/auth/src/main/java/com/<org>/auth/config/AliyunSmsProperties.java`（`@ConfigurationProperties("aliyun.sms")`，`getTemplateCode(scene)`） |
| 发送/校验实现 | `<app>-backend/auth/src/main/java/com/<org>/auth/service/impl/AliyunSmsServiceImpl.java`（`sendCode`、`checkCode`、`validateMobile`、`createClient`） |
| 短信接口 | `<app>-backend/auth/src/main/java/com/<org>/auth/controller/AppSmsController.java`（`@RequestMapping("/app/sms")`） |
| 微信登录占位 | `<app>-backend/auth/src/main/java/com/<org>/auth/controller/AppTokenController.java`（`POST /app/login/wechat` 直接返回未开放） |
| auth bootstrap | `<app>-backend/auth/src/main/resources/bootstrap.yml`（port 9200、Nacos 地址/命名空间、共享配置 `application-${profile}.yml`） |
| 网关鉴权白名单 | `<app>-backend/gateway/src/main/java/com/<org>/gateway/filter/AuthFilter.java`；Nacos `security.ignore.whites` |
| 自动化取码脚本（仅测试） | 临时脚本目录（如 `.trae/tmp/rr/aliyun_code.js`），不入库 |
| 流程用例参考 | 回归测试报告中的短信登录相关编号（如 C-01/C-03/C-04/C-05/C-13/C-17） |
