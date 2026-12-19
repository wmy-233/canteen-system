<template>
  <div class="page">
    <el-card shadow="never" class="panel profile-card">
      <template #header>个人中心</template>
      <div class="profile-top">
        <el-avatar :size="72" class="avatar">{{ avatarLetter }}</el-avatar>
        <div class="profile-meta">
          <div class="name">{{ profile.nickname || profile.username || '用户' }}</div>
          <div class="meta-line">
            <el-tag size="small" round :type="roleTagType">{{ roleLabel }}</el-tag>
            <span class="meta-text">账号：{{ profile.username || '-' }}</span>
          </div>
        </div>
      </div>
      <el-descriptions :column="2" border class="desc">
        <el-descriptions-item label="昵称">{{ profile.nickname || '-' }}</el-descriptions-item>
        <el-descriptions-item label="手机号">{{ profile.phone || '未填写' }}</el-descriptions-item>
        <el-descriptions-item label="角色">{{ roleLabel }}</el-descriptions-item>
        <el-descriptions-item label="钱包余额">¥{{ fmt(profile.balance) }}</el-descriptions-item>
      </el-descriptions>
    </el-card>

    <div class="grid">
      <el-card shadow="never" class="panel">
        <template #header>修改资料</template>
        <el-form :model="form" label-width="72px" class="form">
          <el-form-item label="昵称">
            <el-input v-model="form.nickname" maxlength="30" show-word-limit placeholder="请输入昵称" />
          </el-form-item>
          <el-form-item label="手机号">
            <el-input v-model="form.phone" maxlength="20" placeholder="选填" />
          </el-form-item>
          <el-form-item>
            <el-button type="primary" :loading="saving" @click="saveProfile">保存资料</el-button>
          </el-form-item>
        </el-form>
      </el-card>

      <el-card shadow="never" class="panel">
        <template #header>修改密码</template>
        <el-form :model="pwd" label-width="72px" class="form">
          <el-form-item label="原密码">
            <el-input v-model="pwd.oldPassword" type="password" show-password placeholder="请输入原密码" />
          </el-form-item>
          <el-form-item label="新密码">
            <el-input v-model="pwd.newPassword" type="password" show-password placeholder="6-32 位新密码" />
          </el-form-item>
          <el-form-item label="确认密码">
            <el-input v-model="pwd.confirmPassword" type="password" show-password placeholder="再次输入新密码" />
          </el-form-item>
          <el-form-item>
            <el-button type="primary" :loading="savingPwd" @click="savePassword">修改密码</el-button>
          </el-form-item>
        </el-form>
      </el-card>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { ElMessage } from 'element-plus'
import { changePassword, getProfile, updateProfile } from '../../api/user'
import { useUserStore } from '../../stores/user'

const userStore = useUserStore()
const profile = ref({})
const saving = ref(false)
const savingPwd = ref(false)
const form = reactive({ nickname: '', phone: '' })
const pwd = reactive({ oldPassword: '', newPassword: '', confirmPassword: '' })

const fmt = (v) => Number(v ?? 0).toFixed(2)
const avatarLetter = computed(() => (profile.value.nickname || profile.value.username || '用').slice(0, 1))

const ROLE_META = {
  STUDENT: { label: '学生端', type: 'success' },
  MERCHANT: { label: '商家端', type: 'warning' },
  ADMIN: { label: '管理端', type: 'danger' },
  RIDER: { label: '校园配送端', type: 'success' }
}
const roleLabel = computed(() => ROLE_META[profile.value.role]?.label || profile.value.role || '用户')
const roleTagType = computed(() => ROLE_META[profile.value.role]?.type || 'info')

async function load() {
  const res = await getProfile()
  profile.value = res.data || {}
  form.nickname = profile.value.nickname || ''
  form.phone = profile.value.phone || ''
}

async function saveProfile() {
  if (!form.nickname.trim()) {
    ElMessage.warning('昵称不能为空')
    return
  }
  saving.value = true
  try {
    const res = await updateProfile({ nickname: form.nickname.trim(), phone: form.phone?.trim() || '' })
    profile.value = res.data || profile.value
    // 同步本地展示昵称
    userStore.userInfo = { ...(userStore.userInfo || {}), nickname: profile.value.nickname, phone: profile.value.phone }
    localStorage.setItem('user', JSON.stringify(userStore.userInfo))
    ElMessage.success('资料已保存')
  } finally {
    saving.value = false
  }
}

async function savePassword() {
  if (!pwd.oldPassword) { ElMessage.warning('请输入原密码'); return }
  if (!pwd.newPassword || pwd.newPassword.length < 6) { ElMessage.warning('新密码至少 6 位'); return }
  if (pwd.newPassword !== pwd.confirmPassword) { ElMessage.warning('两次输入的新密码不一致'); return }
  savingPwd.value = true
  try {
    await changePassword({ oldPassword: pwd.oldPassword, newPassword: pwd.newPassword })
    pwd.oldPassword = ''
    pwd.newPassword = ''
    pwd.confirmPassword = ''
    ElMessage.success('密码修改成功')
  } finally {
    savingPwd.value = false
  }
}

onMounted(load)
</script>

<style scoped>
.page { max-width: 1080px; margin: 0 auto; display: flex; flex-direction: column; gap: 18px; }
.panel { border-radius: 14px; border: none; box-shadow: 0 4px 16px rgba(147, 151, 122, 0.14); }
.profile-top { display: flex; align-items: center; gap: 18px; margin-bottom: 18px; }
.avatar { background: #93977a; color: #fff; font-size: 28px; flex: none; }
.name { font-size: 22px; font-weight: 700; color: #4f5040; }
.meta-line { display: flex; align-items: center; gap: 10px; margin-top: 6px; flex-wrap: wrap; }
.meta-text { font-size: 13px; color: #8a8b7a; }
.desc { margin-top: 4px; }
.grid { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 18px; }
.form { max-width: 420px; padding-top: 6px; }
@media (max-width: 900px) { .grid { grid-template-columns: 1fr; } }
</style>
