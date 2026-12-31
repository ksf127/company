# 回归测试报告骨架模板

包含两部分：
1. `regwork/regress_result.json` 与 `regwork/data_check.json` 的 JSON 骨架；
2. HTML 报告的 10 节固定结构（由 JSON 渲染生成，禁止手改 HTML 正文）。

`<...>` 为占位符，落地时替换。

---

## 一、regress_result.json 骨架

```json
{
  "meta": {
    "title": "<项目名> 回归测试报告",
    "env": {
      "profile": "dev",
      "namespace": "dev",
      "gateway": "127.0.0.1:8080",
      "services": [
        { "name": "auth", "port": 9200 },
        { "name": "modules-system", "port": 9201 },
        { "name": "modules-<biz>", "port": 9202 }
      ],
      "tools": "微信开发者工具 automator + miniprogram-automator；MySQL 直连"
    },
    "accounts": [
      { "端": "PC", "账号": "<pc_account>", "角色": "admin" },
      { "端": "管理端-管理员端", "账号": "<admin_account>", "角色": "admin" },
      { "端": "管理端-经销商端", "账号": "<dealer_account>", "角色": "dealer" },
      { "端": "C 端", "账号": "<c_account>", "角色": "user" }
    ],
    "loginPolicy": "密码登录走真实接口；扫码登录按约定口径模拟通过",
    "time": {
      "checkGeneratedAt": "<yyyy/MM/dd HH:mm:ss>",
      "queryGeneratedAt": "<yyyy/MM/dd HH:mm:ss>",
      "uiCapturedAt": "<yyyy/MM/dd HH:mm:ss>"
    },
    "constraint": "仅本机联调与回归测试，未进行任何发版/部署/上传/发布操作"
  },

  "flowSteps": [
    {
      "no": 1,
      "title": "<环节名>",
      "scope": "C 端小程序 | 管理端小程序 | 接口级校验",
      "action": "<操作：接口 + 页面动作>",
      "expect": "<预期 / 落库：表.字段 == 值（枚举含义）>",
      "checkRefs": ["C-01", "C-02"],
      "caseRefs": ["C-18", "C-19"]
    }
  ],

  "checks": [
    {
      "id": "C-01",
      "module": "C端-注册登录",
      "title": "<检查项 + 接口>",
      "expect": "<断言值>",
      "actual": "<真实响应或落库值摘要>",
      "result": "PASS",
      "remark": "<修复说明或留空>"
    }
  ],

  "queries": [
    {
      "id": "Q-01",
      "module": "C端-注册登录",
      "table": "<table_name>",
      "purpose": "<用途>",
      "sql": "SELECT ... FROM ... WHERE ...;",
      "rowCount": 1,
      "rows": [
        { "<列名>": "<实际值>" }
      ]
    }
  ],

  "cases": [
    {
      "id": "A-00a",
      "project": "admin | dealer | c",
      "module": "<所属模块>",
      "title": "<功能名>",
      "route": "/pages/...",
      "result": "PASS",
      "dataLen": 239,
      "screen": "shots/admin/A-00a-<模块>-<功能>.png",
      "steps": ["<操作步骤逐条>"],
      "expect": "<路由一致 + data 长度 ≥ 10 + 关键字断言>",
      "actual": "<实际路由 / data 长度 / 耗时 / 断言明细>"
    }
  ],

  "failures": [
    {
      "ref": "C-xx | A-xx",
      "symptom": "<现象>",
      "rootCause": "<根因>",
      "fix": "<修复文件与改动点>",
      "retest": "<复测结论>"
    }
  ],

  "changes": [
    {
      "table": "<table_name>",
      "field": "<column_name>",
      "ddlComment": "<原样枚举 DDL 注释里的枚举值>"
    }
  ]
}
```

约定：
- `result` 只能是 `PASS` / `FAIL`；`FAIL` 必须能在 `failures` 找到对应 `ref`。
- `changes[].ddlComment` 原样拷贝 DDL 注释，不混写十进制与十六进制。
- `flowSteps` 引用的编号必须存在于 `checks` / `cases` 中。

---

## 二、data_check.json 骨架

```json
{
  "generatedAt": "<yyyy/MM/dd HH:mm:ss>",
  "database": "<业务库名>",
  "items": [
    {
      "checkId": "C-01",
      "table": "<table_name>",
      "field": "<column_name>",
      "expect": "<期望值>",
      "actual": "<实际值>",
      "result": "PASS",
      "sql": "SELECT ...;"
    }
  ]
}
```

---

## 三、HTML 报告 10 节固定结构

```text
① 报告摘要
   - 标题：<项目名> 回归测试报告（管理员端 / 经销商端 / C 端）
   - 统计芯片：UI x/y · 登录鉴权 x/y · 落库闭环 x/y · 验证 SQL n 条
   - 总结论（原文）+ 约束声明

② 环境与账号
   - 测试环境：操作系统、后端服务与端口、自动化工具与端口、数据库核验方式
   - 账号表：端 / 账号 / 角色 / 权限范围
   - 登录与数据口径说明

③ 完整流程步骤
   - 表格/卡片：步骤号 · 环节 · 范围 · 操作 · 预期/落库 · 校验编号 · UI 编号
   - 与 flowSteps 一一对应

④ 模块专项
   - 专项链路说明（如：套餐 → 下单 → 模拟支付 → 履约落库）
   - 关键字段映射、落库同步口径；接口断言统一放 ⑥，不在此重复表格

⑤ 补充说明 / 需求核对矩阵
   - 表：模块 | 要求/条件 | 本轮核对结果（落库/接口实际值） | 结论
   - 表后：核对结论、已修复缺陷说明、备注

⑥ 接口 + 落库闭环证据
   - 按模块分小节，每模块一张表：
     编号 | 检查项 | 预期 | 实际（落库/接口） | 结果 | 备注
   - 枚举值必须写明中文含义

⑦ 按模块验证 SQL
   - 按模块分组，每条：序号 · 表名 — 用途（返回 n 行）
   - SQL 代码块（可直接复制执行）+ 查询结果表

⑧ 登录鉴权与权限隔离
   - 表：编号 | 检查项 | 实际响应 | 结果
   - 覆盖：各端正确登录、错误密码拒绝、无 token、伪造 token、跨端越权

⑨ 缺陷与失败根因
   - 表：编号 | 现象 | 根因 | 修复位置 | 复测结果
   - 无缺陷时写明「本轮无失败项」

⑩ UI 逐页回归
   - 管理端拆「管理员端」「经销商端」两个独立区块，另保留「C 端」区块
   - 每区块：{通过数}/{总数} 通过；按 项目 → 模块 → 功能 分组
   - 每页字段：编号、功能名、PASS/FAIL、截图、所属模块、目标路由、实际路由、
     数据长度（阈值 ≥10）、操作步骤、预期结果、实际结果、页面 data 摘要
（报告尾可附：遗留风险与待办）
```

渲染要求：
- 统计数字由 JSON 现算，不手填；
- 截图缺失或为空一律判 `FAIL`；
- 报告与 `regwork/` 下的 JSON 同源更新，改断言先改 JSON 再重生成。
