---
name: frontend-code-standards
description: 约束 Vue 3 或 React 加 TypeScript 前端的目录、组件、状态管理、请求层、样式与可访问性规范。当用户新增或修改前端页面、组件、接口调用或要求前端规范审查时使用。不用于后端接口设计与数据库变更。
---

# 前端代码规范（Vue 3 / React · TypeScript）

## 目录与命名
- 按业务模块分目录，公共组件放 `components/`，页面放 `views/` 或 `pages/`，请求放 `api/`。
- 组件文件 PascalCase；组合式函数以 `use` 开头；常量全大写；类型放 `types/` 或就近导出。
- 跨模块引用走统一出口（index 或路径别名），不直接引内部文件。

## 组件与状态
- 组件只做展示与交互，业务逻辑抽到 `useXxx` 或 store；单文件超过 300 行或 props 超过 7 个时拆分。
- props 显式类型与默认值；避免 `any`，不确定时用 `unknown` 再收窄。
- 全局状态只放跨页面共享数据；页面内状态留在组件；loading / error / 空态统一处理。

## 请求层
- 所有请求经统一封装（baseURL、超时、鉴权头、错误码、取消），组件内不直接调 fetch/axios。
- 接口入参与返回必须有 TS 类型；错误提示统一由拦截器或 composable 处理，防重复弹窗。
- 敏感信息不进 localStorage，不打印 token；防 XSS，禁止对用户输入使用 v-html 或 dangerouslySetInnerHTML。

## 样式与交互
- 使用项目既定样式方案（Tailwind / CSS Modules / SCSS），不写全局覆盖样式与内联魔法值。
- 间距、颜色、圆角优先用设计 token；响应式断点统一。
- 表单有校验与错误提示；请求中按钮禁用防重复提交；列表、加载、空态、失败态四态齐全。

## 可访问性与性能
- 图片有 alt；交互元素用语义标签或补 aria-*；键盘可操作，焦点可见。
- 路由级懒加载；大列表用虚拟滚动或分页；图片与重组件按需加载。

## 提交前检查
- 通过 lint、类型检查与构建；新增交互至少有手动验证路径；回归按 regression-testing 流程执行。
