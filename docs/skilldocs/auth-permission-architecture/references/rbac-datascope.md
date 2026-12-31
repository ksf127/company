# RBAC、权限下发与数据范围

## 1. 数据表模型

| 表 | 关键字段 | 作用 |
|---|---|---|
| `sys_user` | `user_id`、`user_name`、`status`、`del_flag`、`account_type`、`client_scope` | 用户（管理端） |
| `sys_role` | `role_id`、`role_key`、`role_name`、`data_scope`、`status` | 角色 |
| `sys_menu` | `menu_id`、`menu_type`（M/C/F）、`path`、`component`、`route_name`、`perms`、`visible`、`status`、`parent_id`、`order_num` | 目录/菜单/按钮 |
| `sys_user_role` | `user_id`、`role_id` | 用户-角色 |
| `sys_role_menu` | `role_id`、`menu_id` | 角色-菜单/按钮权限 |
| `sys_dept` | `dept_id`、`parent_id`、`ancestors`、`dept_name` | 部门树 |
| `sys_role_dept` | `role_id`、`dept_id` | 角色自定义数据范围 |
| `sys_post` / `sys_user_post` | `post_id`、`post_code`；`user_id`、`post_id` | 岗位与用户岗位 |

> 老项目可能混用历史前缀表与无前缀表；先检查 mapper XML / 实际库表，再改 SQL。

参考 DDL（按需裁剪）：

```sql
CREATE TABLE sys_role (
  role_id     BIGINT      NOT NULL AUTO_INCREMENT,
  role_name   VARCHAR(64) NOT NULL,
  role_key    VARCHAR(64) NOT NULL,
  data_scope  CHAR(1)     NOT NULL DEFAULT '1',
  status      CHAR(1)     NOT NULL DEFAULT '0',
  del_flag    CHAR(1)     NOT NULL DEFAULT '0',
  PRIMARY KEY (role_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE sys_menu (
  menu_id    BIGINT       NOT NULL AUTO_INCREMENT,
  menu_name  VARCHAR(64)  NOT NULL,
  parent_id  BIGINT       NOT NULL DEFAULT 0,
  order_num  INT          NOT NULL DEFAULT 0,
  path       VARCHAR(200) DEFAULT NULL,
  component  VARCHAR(255) DEFAULT NULL,
  route_name VARCHAR(100) DEFAULT NULL,
  menu_type  CHAR(1)      NOT NULL DEFAULT 'C',
  visible    CHAR(1)      NOT NULL DEFAULT '0',
  status     CHAR(1)      NOT NULL DEFAULT '0',
  perms      VARCHAR(128) DEFAULT NULL,
  PRIMARY KEY (menu_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE sys_user_role (
  user_id BIGINT NOT NULL,
  role_id BIGINT NOT NULL,
  PRIMARY KEY (user_id, role_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE sys_role_menu (
  role_id BIGINT NOT NULL,
  menu_id BIGINT NOT NULL,
  PRIMARY KEY (role_id, menu_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE sys_dept (
  dept_id   BIGINT      NOT NULL AUTO_INCREMENT,
  parent_id BIGINT      NOT NULL DEFAULT 0,
  ancestors VARCHAR(500) NOT NULL DEFAULT '',
  dept_name VARCHAR(64) NOT NULL,
  status    CHAR(1)     NOT NULL DEFAULT '0',
  del_flag  CHAR(1)     NOT NULL DEFAULT '0',
  PRIMARY KEY (dept_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE sys_role_dept (
  role_id BIGINT NOT NULL,
  dept_id BIGINT NOT NULL,
  PRIMARY KEY (role_id, dept_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
```

初始化：至少一个超管角色（全通 `*:*:*`）、一个超管用户；角色、菜单、用户角色、角色菜单关系一并初始化。

## 2. 权限点规范

- 格式：`模块:资源:动作`，动作常用 `list / query / add / edit / remove / export / import`。
- 全通：`*:*:*`。
- 通配匹配：如 `device:*:*` 可匹配 `device:list:query` 等；实现需明确按段通配，不要简单字符串包含。
- 管理员判定只保留一种口径：例如统一判断“超管用户 ID 或拥有 admin 角色”，并在 `SecurityUtils.isAdmin` 中集中实现。
- 权限点三处同步：
  1. `sys_menu` 中 C/F 类型记录的 `perms`；
  2. 后端接口的 `@RequiresPermissions("模块:资源:动作")`；
  3. 前端按钮的 `v-hasPermi="['模块:资源:动作']"`；
  以及给目标角色勾选该菜单/按钮。缺少任何一处都会出现“菜单看不见 / 按钮不显示 / 接口 403”。

## 3. 后端注解与切面

| 注解 | 作用 | 行为要点 |
|---|---|---|
| `@RequiresLogin` | 只要求已登录 | 校验上下文是否存在登录用户 |
| `@RequiresPermissions` | 校验权限点 | 支持 `logical=AND/OR`、通配匹配、`*:*:*` 全通；无权限返回 403 |
| `@RequiresRoles` | 校验角色 | 同样支持 AND/OR |
| `@InnerAuth` | 仅内部调用 | 校验来源头（如 `from-source: inner`）；`isUser=true` 时还要求存在用户身份头 |

相关组件：

- `HeaderInterceptor`：读取网关注入的 `user_key`、`user_id`、`username`、`aud`、`client_scope`，构造登录用户放入请求上下文（如 `SecurityContextHolder`），请求结束清理，避免线程复用串号。
- `PreAuthorizeAspect`：统一拦截上述注解；校验通过后把角色/权限写入上下文，供数据范围切面使用。
- `SecurityUtils`：提供 `getLoginUser / getUserId / getUsername / isAdmin` 以及密码加密校验工具。
- `AppAudInterceptor`：业务服务专属端接口的受众二次校验，防止绕过网关直接访问。

## 4. 权限下发接口

两个接口都只需登录态，**不要**配置 `@RequiresPermissions` 权限点，否则会形成“要先有权限才能拿到权限”的死锁。

### 用户信息 `GET /system/user/getInfo`

返回：

```json
{
  "user": { "userId": 1, "userName": "admin", "deptId": 100, "roles": ["admin"] },
  "roles": ["admin"],
  "permissions": ["*:*:*"]
}
```

- 每次请求重新计算角色与权限，避免缓存未刷新；权限变化后刷新/重写令牌缓存中的权限。
- 管理员直接返回全通权限；普通用户按角色聚合 `sys_menu.perms`，去重去空。

### 路由树 `GET /system/menu/getRouters`

- 按用户角色查询可见菜单，组装 RouterVo 树：`name`、`path`、`component`、`query`、`meta`（标题、图标、是否隐藏、是否外链等）、`children`。
- 管理员返回全部目录/菜单。
- `component` 为相对 `views/` 的路径，例如目录/菜单组件 `system/user/index`；外链与内链单独约定组件名或跳转方式。
- 目录、菜单、内链、外链分别处理；空目录不返回。
- 常见路由错误：`component` 路径在 `views/` 下不存在、`route_name` 重复、同父级 `path` 重复。

## 5. 数据范围

`@DataScope(deptAlias, userAlias, permission, accountTypeAlias)` 通过 AOP 在查询参数中拼接过滤 SQL：

| `data_scope` | 含义 | 过滤思路 |
|---|---|---|
| 1 | 全部数据 | 不追加部门/本人过滤 |
| 2 | 自定义部门 | `dept_id IN (SELECT dept_id FROM sys_role_dept WHERE role_id = ?)` |
| 3 | 本部门 | `dept_id = 当前用户部门` |
| 4 | 本部门及以下 | `dept_id = 当前部门 OR FIND_IN_SET(当前部门, ancestors)`（或用部门树子查询） |
| 5 | 仅本人 | `user_id = 当前用户`（按业务表字段适配） |

要点：

- 拼接时使用参数占位或严格白名单表别名，避免 SQL 注入。
- 同一用户多角色时，常见策略是“取各角色范围的并集”；若实现只取一条角色，需要明确并写进文档。
- `permission` 用于按业务权限点过滤角色（如只取拥有某模块权限的角色），避免不相干角色影响数据范围。
- **风险点**：如果用户角色都不匹配 `permission`，而兜底分支被注释或遗漏，会变成“不追加任何过滤”，即越权查看全部数据。实现时明确不匹配时的收紧策略（如默认仅本人、仅本部门或返回空），并写单测覆盖。
- 可叠加账号类型隔离（如 internal/dealer 数据隔离）、产品/项目范围切面等更多维度，按项目需要扩展。
- 数据范围改造后需验证每个 `data_scope` 取值、角色不匹配、多角色并集、跨部门访问等场景。
