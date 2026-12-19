import { createRouter, createWebHistory } from 'vue-router'
import { useUserStore } from '../stores/user'

// 各角色的默认首页，登录后按角色跳转
export const ROLE_HOME = {
  STUDENT: '/student',
  MERCHANT: '/merchant',
  ADMIN: '/admin',
  RIDER: '/rider'
}

const placeholder = (title) => ({ component: () => import('../views/Placeholder.vue'), props: { title } })

const routes = [
  { path: '/login', component: () => import('../views/Login.vue') },
  { path: '/browse', component: () => import('../views/PublicBrowse.vue') },

  // ---- 学生端 ----
  {
    path: '/student',
    component: () => import('../layouts/FrameLayout.vue'),
    meta: { roles: ['STUDENT'] },
    children: [
      { path: '', component: () => import('../views/student/Dashboard.vue') },
      { path: 'menu', component: () => import('../views/student/Menu.vue') },
      { path: 'orders', component: () => import('../views/student/Orders.vue') },
      { path: 'wallet', component: () => import('../views/student/Wallet.vue') },
      { path: 'coupons', component: () => import('../views/student/Coupons.vue') },
      { path: 'complaints', component: () => import('../views/student/Complaints.vue') },
      { path: 'messages', component: () => import('../views/common/MessageCenter.vue') },
      { path: 'profile', component: () => import('../views/common/Profile.vue') }
    ]
  },

  // ---- 商家端 ----
  {
    path: '/merchant',
    component: () => import('../layouts/FrameLayout.vue'),
    meta: { roles: ['MERCHANT'] },
    children: [
      { path: '', component: () => import('../views/merchant/Dashboard.vue') },
      { path: 'dishes', component: () => import('../views/merchant/Dishes.vue') },
      { path: 'orders', component: () => import('../views/merchant/OrderBoard.vue') },
      { path: 'stats', component: () => import('../views/merchant/Stats.vue') },
      { path: 'complaints', component: () => import('../views/merchant/Complaints.vue') },
      { path: 'messages', component: () => import('../views/common/MessageCenter.vue') },
      { path: 'profile', component: () => import('../views/common/Profile.vue') }
    ]
  },

  // ---- 骑手端（自主抢单 + 管理员兜底派单） ----
  {
    path: '/rider',
    component: () => import('../layouts/FrameLayout.vue'),
    meta: { roles: ['RIDER'] },
    children: [
      { path: '', component: () => import('../views/rider/Dashboard.vue') },
      { path: 'orders', component: () => import('../views/rider/MyOrders.vue') },
      { path: 'wallet', component: () => import('../views/rider/Wallet.vue') },
      { path: 'messages', component: () => import('../views/common/MessageCenter.vue') },
      { path: 'profile', component: () => import('../views/common/Profile.vue') }
    ]
  },

  // ---- 管理端 ----
  {
    path: '/admin',
    component: () => import('../layouts/FrameLayout.vue'),
    meta: { roles: ['ADMIN'] },
    children: [
      { path: '', component: () => import('../views/admin/Dashboard.vue') },
      { path: 'users', component: () => import('../views/admin/Users.vue') },
      { path: 'merchants', component: () => import('../views/admin/StallAudit.vue') },
      { path: 'riders', component: () => import('../views/admin/Riders.vue') },
      { path: 'coupons', component: () => import('../views/admin/Coupons.vue') },
      { path: 'stats', component: () => import('../views/admin/Stats.vue') },
      { path: 'logs', component: () => import('../views/admin/Logs.vue') },
      { path: 'complaints', component: () => import('../views/admin/Complaints.vue') },
      { path: 'messages', component: () => import('../views/common/MessageCenter.vue') },
      { path: 'profile', component: () => import('../views/common/Profile.vue') }
    ]
  },

  // 根路径：已登录按角色跳对应布局，未登录进入游客浏览页
  {
    path: '/',
    redirect: () => {
      const userStore = useUserStore()
      return hasValidLogin(userStore) ? (ROLE_HOME[userStore.role] || '/browse') : '/browse'
    }
  },
  // 兜底 404
  { path: '/:pathMatch(.*)*', redirect: '/' }
]

const router = createRouter({
  history: createWebHistory(),
  routes
})

// 判断当前登录状态是否有效：有 token 且角色是三种合法角色之一
// （防止 localStorage 里残留旧 token 导致空白页）
function hasValidLogin(userStore) {
  return userStore.token && !!ROLE_HOME[userStore.role]
}

const PUBLIC_PATHS = ['/login', '/browse']

router.beforeEach((to) => {
  const userStore = useUserStore()

  if (!hasValidLogin(userStore)) {
    // 未登录可浏览公开页；若本地有残留无效登录态则清理
    if (userStore.token || userStore.userInfo) userStore.logout()
    if (PUBLIC_PATHS.includes(to.path)) return true
    return { path: '/login', query: { redirect: to.fullPath } }
  }

  // 已登录（且角色有效）访问登录/游客页 → 跳回自己的首页
  if (to.path === '/login' || to.path === '/browse') {
    return ROLE_HOME[userStore.role]
  }

  const roles = to.meta.roles
  if (roles && !roles.includes(userStore.role)) {
    return ROLE_HOME[userStore.role] || '/login'
  }
  return true
})

export default router
