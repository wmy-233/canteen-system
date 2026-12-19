<template>
  <div class="public-page">
    <header class="public-header">
      <div class="brand">
        <span class="brand-icon">🍜</span>
        <span class="brand-name">智慧校园食堂点餐系统</span>
        <span class="brand-sub">游客浏览</span>
      </div>
      <div class="actions">
        <el-button round @click="$router.push('/login')">登录</el-button>
        <el-button type="primary" round @click="$router.push({ path: '/login', query: { redirect: '/browse' } })">注册 / 登录下单</el-button>
      </div>
    </header>

    <div class="public-hero">
      <div class="hero-inner">
        <div>
          <div class="hero-title">先逛逛，再下单</div>
          <div class="hero-desc">菜品、档口、价格和热销排行都可以先看；想加购、下单、领券或查看订单时再登录/注册。</div>
        </div>
        <div class="hero-tip">支持堂食 / 自取 / 校内配送</div>
      </div>
    </div>

    <main class="public-main">
      <MenuPage />
    </main>
  </div>
</template>

<script setup>
import MenuPage from './student/Menu.vue'
</script>

<style scoped>
.public-page {
  min-height: 100vh;
  background: linear-gradient(180deg, #f3f3e9 0%, #f6f5ee 240px, #f4f3ec 100%);
}
.public-header {
  height: 64px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 0 28px;
  background: #ffffffee;
  backdrop-filter: blur(10px);
  border-bottom: 1px solid #e4e2d3;
  box-shadow: 0 2px 12px rgba(147, 151, 122, 0.14);
  position: sticky;
  top: 0;
  z-index: 10;
}
.brand { display: flex; align-items: center; gap: 10px; }
.brand-icon { font-size: 24px; }
.brand-name { font-weight: 700; font-size: 18px; color: #6f7060; letter-spacing: 1px; }
.brand-sub { margin-left: 6px; font-size: 12px; color: #93977a; background: #f2f3ea; padding: 4px 10px; border-radius: 999px; }
.actions { display: flex; gap: 10px; }
.public-hero { max-width: 1180px; margin: 18px auto 0; padding: 0 20px; }
.hero-inner {
  background: linear-gradient(120deg, #93977a 0%, #a8ad8f 100%);
  color: #fff;
  border-radius: 16px;
  padding: 22px 26px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
  box-shadow: 0 10px 24px rgba(147, 151, 122, 0.28);
}
.hero-title { font-size: 24px; font-weight: 800; }
.hero-desc { margin-top: 8px; font-size: 13px; opacity: 0.92; line-height: 1.7; }
.hero-tip { background: rgba(255,255,255,0.18); padding: 10px 14px; border-radius: 12px; font-size: 13px; white-space: nowrap; }
.public-main { padding: 20px; }
@media (max-width: 800px) {
  .public-header { padding: 0 14px; }
  .brand-name { font-size: 15px; }
  .hero-inner { flex-direction: column; align-items: flex-start; }
}
</style>
