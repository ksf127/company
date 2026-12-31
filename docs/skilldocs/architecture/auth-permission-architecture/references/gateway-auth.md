# 网关鉴权与多端隔离

## 1. AuthFilter 处理顺序

`AuthFilter` 作为全局过滤器（order 为负值，早于业务路由）依次执行：

```text
1. 开放接口验签
   - 匹配 /open/**：校验 X-App-Id、X-Timestamp、X-Nonce、X-Sign
   - nonce 存 Redis 防重放；验签失败直接拒绝
   - 通过后放行，不注入用户身份头

2. 内置匿名路径
   - 如 /auth/app/sms/**、/auth/app/login/**、/auth/app/password/**、
     /auth/app/register、/auth/app/staff/login（按项目端点维护）
   - 命中直接放行

3. 配置中心白名单 security.ignore.whites
   - 未带令牌：放行
   - 已带令牌：仍解析令牌并向下游注入身份头（避免“白名单接口拿不到当前用户”）

4. 令牌校验
   - 请求头缺 Authorization、无 Bearer 前缀、JWT 无效/过期 -> HTTP 401

5. 按 aud 做路径隔离
   - 解析 JWT 取 aud（缺省 admin）
   - aud=app：禁止访问管理端路径；/app/**、/auth/app/** 仅允许 app
   - aud=miniapp：仅允许共享路径前缀集合 SHARED_PATH_PREFIXES 与指定 POST 路径 SHARED_POST_PATHS
   - 违规返回 401/403，不要静默放行

6. Redis 会话校验
   - 校验 login_tokens:{aud}:{userKey} 存在，不存在返回 401
   - 剩余 TTL 不足阈值时续期

7. 注入下游请求头（URL 编码）
   - user_key、user_id、username、aud、client_scope
   - 移除客户端伪造的 from-source 等内部头
```

要点：

- 白名单属性建议 `@ConfigurationProperties(prefix = "security.ignore")` + `@RefreshScope`，支持配置中心热更新。
- 内置匿名路径与配置中心白名单不宜长期双份维护；若必须两处存在，至少在一处集中列出并在评审时同步检查。
- 网关只做“有没有登录、能不能到这个路径”的判断；细粒度权限点由业务服务注解完成。
- 拒绝响应格式统一（HTTP 状态码 + JSON），前端拦截器只按一个约定处理。

## 2. 配置示例

```yaml
security:
  captcha:
    enabled: true
  ignore:
    whites:
      - /auth/app/sms/**
      - /auth/app/login/**
      - /auth/app/staff/login
      - /code
```

> 禁止在白名单配 `/**` 或大范围前缀来“先跑通”；测试环境同样不要关闭鉴权来排障。

## 3. 路由约定示例

| 前缀 | 目标 | 处理 |
|---|---|---|
| `/auth/**` | auth 服务 | StripPrefix=1 |
| `/system/**` | system 服务 | StripPrefix=1 |
| `/{business}/**` | business 服务 | StripPrefix=1 |
| `/{biz-prefix}/**` | business 服务 | 保留前缀转发 |
| `/app/user/**` | system 服务 | 直连，按需裁剪前缀 |
| `/app/{domain}/**` | business 服务 | 裁剪 `/app`，仅 app 令牌可访问 |

- 网关通过注册中心服务发现（`lb://<service>`）转发时，单独重启业务服务无需重启网关。
- 新增/修改路由、公共模块或鉴权路径集合时必须重启网关并按全量发布流程验证。

## 4. 其他网关过滤器

| 过滤器 | 作用 | 注意 |
|---|---|---|
| `ValidateCodeFilter` | 图形验证码校验 | 只拦截登录/注册路径；验证码开关关闭时跳过 |
| `BlackListUrlFilter` | 黑名单 URL / IP 拦截 | 与登录失败 IP 限制区分，规则可配置 |
| `OpenApiRouteFilter` | 第三方开放接口路由与验签 | 验签参数缺失/时间戳过期/nonce 重放均拒绝 |
| `XssFilter` | 请求参数 XSS 过滤 | 避免误伤 JSON 正常字段；排除上传等特殊接口 |

过滤器执行顺序要显式声明，避免验证码过滤器早于/晚于匿名路径判断导致行为不一致。

## 5. 下游二次校验

网关不是唯一防线，业务服务需做两层兜底：

1. **内部调用保护**：`@InnerAuth` 仅允许 Feign 调用；Feign 拦截器自动注入来源头（如 `from-source: inner`），服务端校验该头；`isUser=true` 时还要求网关注入的用户头存在。客户端传入的同名头必须先被网关删除，防止伪造。
2. **端受众保护**：专属某端的接口在服务内加受众拦截器（如 `AppAudInterceptor(expectedAud, deniedMsg)`），校验网关注入的 `aud` 是否匹配。拒绝时常见实现是返回 HTTP 200 + 业务体 `{code:401, msg:...}`，排查时不要只看 HTTP 状态码。
3. **共享接口**：使用 `@RequiresPermissions` 做权限点校验；不依赖路径前缀“猜”权限。

## 6. 路径隔离维护清单

- 常量集中定义：`AUD_ADMIN`、`AUD_MINIAPP`、`AUD_APP`。
- `SHARED_PATH_PREFIXES` / `SHARED_POST_PATHS` 等集合集中维护并有注释说明每个路径为什么共享。
- 新增端或新增专属前缀时，同步更新：网关隔离规则、匿名路径、前端请求前缀、下游受众拦截器。
- 终端用户专用 `/app` 前缀不要被管理端小程序复用，避免受众规则被迫放宽。

## 7. 验证场景

| 场景 | 预期 |
|---|---|
| 无令牌访问受保护路径 | HTTP 401 |
| 管理端令牌访问终端专属路径 | 被拒（401/403 或业务 code=401） |
| 终端令牌访问管理端路径 | 被拒 |
| 小程序令牌访问非共享路径 | 被拒 |
| 白名单路径不带令牌 | 放行 |
| 白名单路径带有效令牌 | 放行且下游能拿到用户身份头 |
| 开放接口签名错误/时间戳过期/nonce 重复 | 被拒 |
| 伪造 `from-source` 或用户请求头 | 被网关移除或覆盖，无法冒充内部/其他用户 |
