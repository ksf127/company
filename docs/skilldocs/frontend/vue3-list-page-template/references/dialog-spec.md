# 弹窗（el-dialog）统一规范

所有弹窗的定位、外观、表单标签规则都在全局 `src/assets/styles/index.scss` 的 `.el-overlay-dialog` / `.el-dialog` 中定义，页面里**不要再写 `top` / `margin-top` / 定位样式**。

## 1. 定位与外观（全局已实现）

- 打开时水平 + 垂直居中：
  - `.el-overlay-dialog{display:flex;align-items:center;justify-content:center;padding:24px}`
  - `.el-dialog{margin:0}`
  - 视口上下左右各留 24px。
- 高度：
  - `.el-dialog{max-height:calc(100vh - 48px);display:flex;flex-direction:column}`
  - 标题栏/底栏固定，内容超高时只有 `__body` 内部滚动，不遮挡标题和按钮。
- 外观：圆角 10px、`box-shadow:0 12px 40px rgba(0,0,0,.12)`；标题栏/底栏有 1px 分隔线；底栏按钮右对齐。
- **禁止**：
  - 给 `el-dialog` 写 `top="5vh"`、`margin-top`、自定义阴影/圆角；
  - 恢复旧 `ruoyi.scss` 里的 `margin-top:34vh !important`（特异性更高，会把弹窗压到底部）。
- 窄屏不超出视口：系统设置弹窗加 `class="app-dialog"`，全局限制 `max-width:calc(100vw - 40px)`。

## 2. 宽度约定

| 弹窗内容 | 宽度 |
|---|---|
| 简单表单（4~6 个字段） | `width="500px"` |
| 带表格/选择列表的弹窗 | `width="800px"` |

- 不在页面里写响应式宽度，窄屏由 `.app-dialog` 兜底。

## 3. 表单标签（曾出现折行问题）

- 弹窗内 `el-form` 的 `label-width` 用 **`label-width="auto"`**，不要用写死的小宽度。
  - 5 个字的标签（如「数据集名称」「数据集标识」）在 90px 下会因字体度量差异折成两行，把星号挤到单独一行。
- 全局已加 `.el-dialog .el-form-item__label{white-space:nowrap;flex-shrink:0}`，标签文字永远单行；出现折行优先检查是不是标签宽度不够，而不是加 `overflow` 或缩小字号。
- 同一弹窗内所有控件左边缘必须对齐（auto 会自动按最长标签对齐）。

## 4. 弹窗内表格

- 与列表页同样使用 `border stripe size="small"`。
- 弹窗内分页固定改为静态（全局已处理 `.el-dialog .pagination-container{position:static !important}`）。
- `append-to-body` 的弹窗里如需自定义样式，必须用**非 scoped**样式并限定类名（见 `hidden-route-page.md` 的 `.assign-dialog`），scoped 选择器匹配不到 teleport 到 body 的内容。

## 5. 代码示例

```html
<el-dialog title="编辑" v-model="open" width="500px" append-to-body class="app-dialog">
  <el-form :model="form" label-width="auto">
    <el-form-item label="名称" prop="name">
      <el-input v-model="form.name" />
    </el-form-item>
  </el-form>
  <template #footer>
    <el-button type="primary" @click="submit">确定</el-button>
    <el-button @click="open = false">取消</el-button>
  </template>
</el-dialog>
```
