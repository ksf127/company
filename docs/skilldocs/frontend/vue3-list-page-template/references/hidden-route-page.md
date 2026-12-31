# 操作列跳转的独立页面（隐藏路由）规范

列表页操作列里「角色 / 分配用户」这类跳转**不是弹窗**，而是 RuoYi 的隐藏路由独立页面，必须与系统设置列表页同一套视觉。

示例（RuoYi-Vue3）：

| 入口 | 路由 | 组件 |
|---|---|---|
| 用户管理「角色」 | `/system/user-auth/role/:userId` | `views/system/user/authRole.vue` |
| 角色管理「分配用户」 | `/system/role-auth/user/:roleId` | `views/system/role/authUser.vue` |

## 1. 结构（与系统设置列表页一致）

```html
<template>
  <div class="app-container list-page">
    <!-- 可选：只读回显区，仍用 filter-bar，控件 disabled -->
    <el-form :model="form" label-width="80px" class="filter-bar">
      <el-form-item label="用户昵称" prop="nickName">
        <el-input v-model="form.nickName" disabled />
      </el-form-item>
    </el-form>

    <!-- 区块标题 + 右侧操作按钮 -->
    <div class="section-head">
      <div class="section-title">角色信息</div>
      <el-button type="primary" @click="openAssign">分配角色</el-button>
    </div>

    <!-- 主表格只放「已分配」数据，不再带行内勾选 -->
    <div class="table-wrap">
      <el-table :data="pageRoles" border stripe size="small" height="100%">…</el-table>
    </div>

    <pagination v-show="total > 0" :total="total" v-model:page="pageNum" v-model:limit="pageSize" />

    <!-- 底部操作：居中，不要用旧版 el-form-item + 负 margin-left 居中 -->
    <div class="form-actions">
      <el-button @click="close()">返回</el-button>
    </div>

    <!-- 分配用弹窗：候选角色勾选 -->
    <el-dialog title="分配角色" v-model="assignOpen" width="800px" append-to-body class="app-dialog assign-dialog">
      <el-table ref="assignRoleRef" :row-key="getRowKey" @selection-change="handleSelectionChange" :data="candidateRoles" border stripe size="small" max-height="360">…</el-table>
      <template #footer>
        <el-button type="primary" @click="submitAssign">确定</el-button>
        <el-button @click="assignOpen = false">取消</el-button>
      </template>
    </el-dialog>
  </div>
</template>
```

## 2. 约定

- 页面根节点必须是 `app-container list-page`；白底满高：

  ```scss
  .app-container {
    margin: -10px -16px -12px;
    padding: 12px 16px;
    min-height: calc(100vh - 44px);
    background: #fff;
  }
  ```

- 表格 `border stripe size="small" height="100%"`，外层 `.table-wrap` 撑满剩余高度；列宽：`selection` 44、序号列 55、创建时间 160~180、文本列 `show-overflow-tooltip`。
- 按钮高 32px、圆角 4px；表格 12px / 行高 36px；分页 `.pagination-container{margin-top:12px;padding:0}`。
- 底部按钮统一：

  ```scss
  .form-actions {
    display: flex;
    justify-content: center;
    gap: 8px;
    padding: 16px 0 4px;
  }
  ```

  必须真正水平居中（旧实现靠 `margin-left:-120px` 硬凑，已废弃）。
- 返回/关闭用关闭当前页签回到原列表（RuoYi 用 `proxy.$tab.closeOpenPage({ path: "/system/user" })`），不要 `router.back()`。
- **主表格只展示该目标对象已拥有的数据**（如用户已分配的角色），无数据时保持空表（`暂无数据`），不要把全量候选数据铺在主表里。
- 分配动作放右上角按钮 + 弹窗：
  - 弹窗内用全量候选数据勾选，按 `flag` 预勾选已分配项（`nextTick` → `clearSelection()` → `toggleRowSelection(row, true)`）；
  - 确定后调保存接口并重新拉取主表数据。
- 只读回显区不要用普通 `el-descriptions` 或裸 `el-form-item`，统一 `filter-bar` 保持与列表页查询区同宽同高。
- 弹窗内表格样式需单独用**非 scoped**样式限定 `.assign-dialog`（弹窗 `append-to-body` 后不在 `.app-container` 内，scoped 选择器匹配不到）。
