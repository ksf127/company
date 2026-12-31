<template>
  <div class="app-container list-page">
    <!-- 筛选区：el-form 的 class 必须是 filter-bar，按钮项 class 必须是 filter-actions -->
    <el-form :model="queryParams" ref="queryRef" :inline="true" v-show="showSearch" label-width="80px" class="filter-bar">
      <el-form-item label="菜单名称" prop="menuName">
        <el-input v-model="queryParams.menuName" placeholder="请输入菜单名称" clearable @keyup.enter="handleQuery" />
      </el-form-item>
      <!-- 其余条件，条件项上不要再写 style="width: xxx" -->
      <el-form-item class="filter-actions">
        <el-button type="primary" icon="Search" @click="handleQuery">查询</el-button>
        <el-button icon="Refresh" @click="resetQuery">重置</el-button>
      </el-form-item>
    </el-form>

    <el-row :gutter="10" class="mb8">
      <el-col :span="1.5">
        <el-button type="primary" icon="Plus" @click="handleAdd">新增</el-button>
      </el-col>
      <el-col :span="1.5">
        <el-button type="warning" icon="Download" @click="handleExport">导出</el-button>
      </el-col>
      <right-toolbar v-model:showSearch="showSearch" @queryTable="getList" />
    </el-row>

    <div class="table-wrap">
      <el-table v-loading="loading" :data="list" border stripe size="small" height="100%">
        <el-table-column prop="menuName" label="菜单名称" min-width="220" show-overflow-tooltip />
        <el-table-column prop="perms" label="权限标识" min-width="180" show-overflow-tooltip />
        <el-table-column prop="component" label="组件路径" min-width="220" show-overflow-tooltip />
        <el-table-column prop="orderNum" label="排序" width="80" align="center" />
        <el-table-column prop="status" label="状态" width="90" align="center">
          <template #default="{ row }">
            <svg-icon :icon-class="row.icon" style="margin-right: 6px" /><span>{{ row.status === '0' ? '正常' : '停用' }}</span>
          </template>
        </el-table-column>
        <el-table-column prop="createTime" label="创建时间" width="160" />
        <el-table-column label="操作" width="170" fixed="right">
          <template #default="{ row }">
            <div class="op-btns">
              <el-button link type="primary" @click="handleUpdate(row)">编辑</el-button>
              <el-button link type="danger" @click="handleDelete(row)">删除</el-button>
            </div>
          </template>
        </el-table-column>
      </el-table>
    </div>

    <pagination
      v-show="total > 0"
      :total="total"
      v-model:page="queryParams.pageNum"
      v-model:limit="queryParams.pageSize"
      class="pagination-container"
      @pagination="getList"
    />
  </div>
</template>

<script setup>
// 仅示意骨架：替换为真实接口与字段
import { reactive, ref } from 'vue'

const loading = ref(false)
const showSearch = ref(true)
const total = ref(0)
const list = ref([])
const queryRef = ref()
const queryParams = reactive({ pageNum: 1, pageSize: 20, menuName: '' })

function getList() {
  // TODO: 调用列表接口
}
function handleQuery() {
  queryParams.pageNum = 1
  getList()
}
function resetQuery() {
  queryRef.value?.resetFields()
  handleQuery()
}
function handleAdd() {}
function handleExport() {}
function handleUpdate() {}
function handleDelete() {}
</script>

<style scoped lang="scss">
/* 只允许保留：.app-container 白底满高、.mb8、.app-container :deep(.el-table …) 表格细节、弹窗插槽内容样式。
   严禁在本文件写 .filter-bar / .filter-actions 布局样式，条件项也不要写死宽度。
   完整说明见 references/system-list-page.md */
</style>
