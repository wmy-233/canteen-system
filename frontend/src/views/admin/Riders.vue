<template>
  <div class="page">
    <el-card shadow="never" class="panel">
      <template #header>
        <div class="panel-head">
          <span>校园配送员管理（勤工助学 / 固定配送）</span>
          <el-button type="primary" round size="small" @click="openCreate">＋ 新建配送员</el-button>
        </div>
      </template>

      <el-alert
        type="info"
        :closable="false"
        show-icon
        style="margin-bottom: 14px"
        title="配送流程：学生下单后商家出餐，骑手在骑手端接单并完成配送。管理员在此仅维护配送员账号与在岗状态。"
      />

      <el-table :data="riders" stripe v-loading="riderLoading">
        <el-table-column prop="name" label="姓名" min-width="100" />
        <el-table-column prop="username" label="账号" min-width="120" />
        <el-table-column prop="phone" label="电话" min-width="140" />
        <el-table-column label="状态" width="120">
          <template #default="{ row }">
            <el-switch
              :model-value="row.status === 1"
              inline-prompt
              active-text="在岗"
              inactive-text="停用"
              @change="v => riderToggle(row, v)"
            />
          </template>
        </el-table-column>
      </el-table>

      <el-empty v-if="!riderLoading && riders.length === 0" description="暂无配送员账号，可点击右上角新建" />
      <el-pagination
        v-model:current-page="riderPageNum"
        :page-size="riderPageSize"
        :total="riderTotal"
        layout="prev, pager, next"
        background
        class="pager"
        @current-change="loadRiders"
      />
    </el-card>

    <el-dialog v-model="createVisible" title="新建校园配送员账号" width="420px">
      <el-form :model="riderForm" label-width="60px">
        <el-form-item label="账号" required><el-input v-model="riderForm.username" placeholder="2-50位" /></el-form-item>
        <el-form-item label="密码" required><el-input v-model="riderForm.password" type="password" placeholder="6-20位" show-password /></el-form-item>
        <el-form-item label="姓名" required><el-input v-model="riderForm.name" placeholder="配送员真实姓名" /></el-form-item>
        <el-form-item label="电话"><el-input v-model="riderForm.phone" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="createVisible = false">取消</el-button>
        <el-button type="primary" :loading="creating" @click="createRider">创建</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup>
import { onMounted, ref } from 'vue'
import { ElMessage } from 'element-plus'
import { riderCreate, riderPage, riderUpdate } from '../../api/admin'

const riders = ref([])
const riderTotal = ref(0)
const riderPageNum = ref(1)
const riderPageSize = 10
const riderLoading = ref(false)

const createVisible = ref(false)
const creating = ref(false)
const riderForm = ref({ username: '', password: '', name: '', phone: '' })

async function loadRiders() {
  riderLoading.value = true
  try {
    const res = await riderPage({ pageNum: riderPageNum.value, pageSize: riderPageSize })
    riders.value = res.data?.list || []
    riderTotal.value = res.data?.total || 0
  } finally {
    riderLoading.value = false
  }
}

async function riderToggle(row, on) {
  await riderUpdate(row.id, { status: on ? 1 : 0 })
  ElMessage.success(on ? '已设为在岗' : '已停用')
  loadRiders()
}

function openCreate() {
  riderForm.value = { username: '', password: '', name: '', phone: '' }
  createVisible.value = true
}

async function createRider() {
  creating.value = true
  try {
    await riderCreate(riderForm.value)
    ElMessage.success('校园配送员创建成功')
    createVisible.value = false
    loadRiders()
  } finally {
    creating.value = false
  }
}

onMounted(() => {
  loadRiders()
})
</script>

<style scoped>
.page { max-width: 1000px; margin: 0 auto; }
.panel {
  border-radius: 14px;
  border: none;
  box-shadow: 0 4px 16px rgba(147, 151, 122, 0.14);
}
.panel-head { display: flex; justify-content: space-between; align-items: center; }
.pager { margin-top: 10px; justify-content: center; }
</style>
