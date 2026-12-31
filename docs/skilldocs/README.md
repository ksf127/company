# skilldocs 归档索引

本目录收录可复用的 Skill 文档（每个 Skill 一个文件夹，入口为 `SKILL.md`，细节在 `references/`，模板/脚本在 `assets/` 或 `scripts/`）。按用途分为 6 类；报告与工具等非 Skill 归档已统一放到 `docs/testdocs/`。

## 目录结构

```text
docs/skilldocs/
├── README.md         # 分类索引 + 新增 Skill 约定
├── architecture/     # 架构蓝图（系统级）
├── frontend/         # 前端页面模板
├── integration/      # 外部能力集成
├── testing/          # 测试与质量
├── deployment/       # 部署运维
└── project-cases/    # 具体项目实例化 Skill
```

## 分类清单

### architecture — 架构蓝图

| Skill | 目录 | 用途 | 典型触发 |
|---|---|---|---|
| ruoyi-stack-architecture | `architecture/ruoyi-stack-architecture/` | RuoYi-Cloud 微服务 + Vue3 管理端 + uni-app 小程序全栈架构模板（模块划分、配置约定、新系统搭建清单） | 了解技术栈架构约定、基于该栈搭新系统 |
| auth-permission-architecture | `architecture/auth-permission-architecture/` | 登录、令牌会话、网关鉴权、RBAC 菜单/按钮权限、数据范围、多端令牌隔离 | 搭建/排查登录鉴权、401/403、按钮缺失 |
| miniapp-architecture | `architecture/miniapp-architecture/` | uni-app + Vue3 + TS 微信小程序通用工程蓝图（工程骨架、请求层、登录会话、API 层、构建联调） | 新建小程序、新增页面/接口、排查小程序登录鉴权 |

### frontend — 前端页面模板

| Skill | 目录 | 用途 | 典型触发 |
|---|---|---|---|
| vue3-list-page-template | `frontend/vue3-list-page-template/` | Vue3 + Element Plus 管理端列表页规范：左侧树 + 筛选区 + 紧凑表格 + 分页、系统设置列表页、弹窗、隐藏路由页 | 新增/改造业务列表页、统一列表页视觉 |

### integration — 外部能力集成

| Skill | 目录 | 用途 | 典型触发 |
|---|---|---|---|
| sms-pay-map-integration | `integration/sms-pay-map-integration/` | 阿里云短信验证码、微信支付 V3 续费履约（含运营商充值网关）、百度地图 GL + 轨迹库的接入、联调与排障 | 配置/排查短信、支付、地图轨迹相关功能 |

### testing — 测试与质量

| Skill | 目录 | 用途 | 典型触发 |
|---|---|---|---|
| generic-regression-testing | `testing/generic-regression-testing/` | 通用回归测试流程：影响面分析 → 基线断言 → 分层执行 → 证据归档 → HTML 报告（含 `assets/report-template.html`） | 回归测试、冒烟、改动后影响面验证 |

### deployment — 部署运维

| Skill | 目录 | 用途 | 典型触发 |
|---|---|---|---|
| generic-test-server-deploy | `deployment/generic-test-server-deploy/` | 单台 Linux 测试机（SSH + jar + Docker 中间件 + Nginx）的部署、重启、回滚与排障通用流程 | 发版、重启、回滚、测试服务器排障 |
| test-env-deploy | `deployment/test-env-deploy/` | Windows 本机构建 + Linux 测试服务器一键发版（全量/单模块/前端、分块上传、md5 校验、健康检查、回滚） | 测试环境发版（全量 / 单业务模块 / 前端静态资源） |

> 说明：`generic-test-server-deploy` 偏「服务器环境与运维规范」，`test-env-deploy` 偏「一次发版的操作流水线」，两者互为补充。

### project-cases — 项目实例化 Skill

| Skill | 目录 | 用途 | 典型触发 |
|---|---|---|---|
| miniapp-replica（name: company-miniapp-replica） | `project-cases/miniapp-replica/` | company 小程序按 RP 原型 1:1 复刻与页面级自动化回归（含当前实例断言基线） | 复刻/回归 company 微信小程序页面 |

## 非 Skill 归档

| 目录 | 内容 |
|---|---|
| `../testdocs/reports/` | Skill 演练报告、回归测试示例报告、Skill/MCP/Agent 归档说明 |
| `../testdocs/tools/` | 离线单文件工具：ER 数据库字典、JSON 转换器、Swagger2 低代码生成器 |
| `../testdocs/architecture/` | 项目架构与系统交付文档（HTML / Word / PDF） |

全仓库 `docs/` 目录总览见 `../index.html`。

## 新增 Skill 约定

1. 按用途放入上述 6 个分类目录之一；确属新类别时新建目录并更新本索引。
2. 目录内保持 `SKILL.md` + `references/`（细节）+ `assets/` 或 `scripts/`（模板/脚本）结构，入口 frontmatter 写清 `name` 与 `description`（含适用与不适用场景）。
3. 文档内引用一律使用相对路径，不写死真实主机、口令、密钥等敏感信息。
