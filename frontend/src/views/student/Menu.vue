<template>
  <div class="page">
    <!-- 筛选区 -->
    <div class="filter-bar">
      <el-radio-group v-model="query.canteenId" @change="onFilterChange">
        <el-radio-button :value="undefined">全部食堂</el-radio-button>
        <el-radio-button v-for="c in canteens" :key="c.id" :value="c.id">{{ c.name }}</el-radio-button>
      </el-radio-group>
      <el-select v-model="query.stallId" placeholder="全部档口" clearable style="width: 160px" @change="loadDishes">
        <el-option v-for="s in stalls" :key="s.id" :label="s.name" :value="s.id" />
      </el-select>
      <el-input
        v-model="query.keyword"
        placeholder="搜索菜名…"
        clearable
        style="width: 200px"
        :prefix-icon="'Search'"
        @keyup.enter="loadDishes"
        @clear="loadDishes"
      />
    </div>

    <!-- 分类 tab -->
    <el-tabs v-model="query.categoryId" class="cate-tabs" @tab-change="loadDishes">
      <el-tab-pane label="全部" name="all" />
      <el-tab-pane v-for="c in categories" :key="c.id" :label="c.name" :name="String(c.id)" />
    </el-tabs>

    <!-- 菜品卡片 -->
    <div v-loading="loading" class="dish-grid">
      <div v-for="d in dishes" :key="d.id" class="dish-card" @click="showDetail(d)">
        <div class="dish-img">
          <img v-if="d.image" :src="d.image" alt="" @error="e => e.target.style.display = 'none'">
          <span v-else>🍜</span>
        </div>
        <div class="dish-body">
          <div class="dish-name">{{ d.name }}</div>
          <div class="dish-meta">
            <span class="dish-stall">{{ d.categoryName || d.stallName }}</span>
            <el-tag v-if="d.avgScore" type="warning" size="small" round>⭐{{ d.avgScore }}</el-tag>
          </div>
          <div class="dish-bottom">
            <span class="dish-price">¥{{ fmt(d.price) }}</span>
            <el-tag v-if="d.isLimited === 1 && d.dailyStock <= 0" type="danger" size="small" round>已售罄</el-tag>
            <el-tag v-else-if="d.dailyStock > 0" :type="d.dailyStock <= 3 ? 'danger' : 'info'" size="small" round>
              {{ d.dailyStock <= 3 ? `仅剩${d.dailyStock}份` : `今日剩${d.dailyStock}份` }}
            </el-tag>
            <el-tag v-else size="small" type="info" round>不限量</el-tag>
          </div>
        </div>
        <el-button class="add-btn" type="primary" size="small" round
          :disabled="d.status !== 1 || (d.isLimited === 1 && d.dailyStock <= 0)" @click.stop="add(d)">
          ＋ 加购
        </el-button>
      </div>
      <el-empty v-if="!loading && dishes.length === 0" description="这个筛选下暂时没有菜品哦" style="grid-column: 1/-1" />
    </div>

    <div class="pager-wrap">
      <el-pagination
        v-model:current-page="query.pageNum"
        :page-size="query.pageSize"
        :total="total"
        layout="prev, pager, next"
        background
        @current-change="loadDishes"
      />
      <span class="pager-total">共 {{ totalPages }} 页</span>
    </div>

    <!-- 菜品详情弹窗 -->
    <el-dialog v-model="detailVisible" :title="detail?.name" width="420px">
      <div v-if="detail" class="detail-box">
        <img v-if="detail.image" :src="detail.image" class="detail-img" alt="" @error="e => e.target.style.display = 'none'">
        <p class="desc">{{ detail.description || '（暂无描述）' }}</p>
        <el-descriptions :column="2" border size="small">
          <el-descriptions-item label="价格">¥{{ fmt(detail.price) }}</el-descriptions-item>
          <el-descriptions-item label="评分">{{ detail.avgScore ? '⭐ ' + detail.avgScore : '暂无评价' }}</el-descriptions-item>
          <el-descriptions-item label="累计销量">{{ detail.saleCount }} 份</el-descriptions-item>
          <el-descriptions-item label="档口">{{ detail.stallName }}</el-descriptions-item>
        </el-descriptions>
      </div>
    </el-dialog>

    <!-- 悬浮购物车按钮（随时可点开查看） -->
    <button class="cart-fab" @click="openCartDrawer">
      <span class="cart-fab-icon">{{ isGuest ? '🔑' : '🛒' }}</span>
      <span class="cart-fab-label">{{ isGuest ? '登录下单' : '购物车' }}</span>
      <span v-if="!isGuest && cartCount > 0" class="cart-fab-badge">{{ cartCount }}</span>
    </button>

    <!-- 购物车抽屉 -->
    <el-drawer v-model="cartVisible" size="380px">
      <template #header>
        <div class="cart-header">
          <span>🛒 我的购物车</span>
          <el-button v-if="cart.length" link type="danger" size="small" @click="clearCart">清空</el-button>
        </div>
      </template>
      <div v-loading="cartLoading" class="cart-list">
        <template v-for="(group, gi) in cartGroups" :key="gi">
          <div class="cart-group-head">
            🏪 {{ group.stallName }}
            <span class="cg-sub">小计 ¥{{ fmt(group.subtotal) }}</span>
          </div>
          <div v-for="item in group.items" :key="item.id" class="cart-item">
            <div class="ci-info">
              <div class="ci-name">{{ item.dishName }}</div>
              <div class="ci-meta">¥{{ fmt(item.price) }}</div>
            </div>
            <div class="ci-ops">
              <el-input-number
                :model-value="item.quantity"
                :min="1" :max="99" size="small"
                @change="(v) => changeQty(item, v)"
              />
              <el-button link type="danger" size="small" @click="removeItem(item)">删除</el-button>
            </div>
          </div>
        </template>
        <el-alert v-if="cartGroups.length > 1" type="info" :closable="false"
          :title="`跨档口将拆成 ${cartGroups.length} 笔订单，后台一个事务原子提交（任一失败全部回滚，不会付一半钱）`" />
        <el-empty v-if="!cartLoading && cart.length === 0" description="购物车空空的，快去加菜吧～" />
      </div>
      <template #footer>
        <el-button type="primary" size="large" class="go-checkout" :disabled="cart.length === 0" @click="openCheckout">
          去结算 · ¥{{ fmt(cartTotal) }}
        </el-button>
      </template>
    </el-drawer>

    <!-- 结算弹窗 -->
    <el-dialog v-model="checkoutVisible" title="确认订单" width="440px">
      <div class="checkout">
        <div class="ck-row">
          <span class="ck-label">用餐方式</span>
          <el-radio-group v-model="checkout.deliveryType">
            <el-radio :value="0">自取（凭出餐码）</el-radio>
            <el-radio :value="2">堂食（到店就餐，凭取餐码取餐）</el-radio>
            <el-radio :value="1">校内配送（+¥2 跑腿费，勤工助学配送员接单）</el-radio>
          </el-radio-group>
        </div>
        <div class="ck-row" v-if="checkout.deliveryType === 1">
          <span class="ck-label">送达地点</span>
          <div style="flex:1">
            <el-autocomplete
              v-model="checkout.deliveryLocation"
              :fetch-suggestions="queryPlaces"
              :trigger-on-focus="true"
              clearable
              placeholder="可直接输入地点，也可从列表选择"
              style="width:100%"
            />

          </div>
        </div>
        <div class="ck-row">
          <span class="ck-label">优惠券</span>
          <el-select v-model="checkout.couponId" placeholder="自动选择最优券" clearable style="flex:1" :disabled="cartGroups.length > 1">
            <el-option
              v-for="c in usableCoupons" :key="c.id"
              :label="`${c.name}（满${fmt(c.threshold)}减${fmt(c.amount)}）`" :value="c.id"
            />
          </el-select>
        </div>
        <el-alert v-if="cartGroups.length > 1" type="warning" :closable="false" style="margin-bottom:8px"
          :title="`购物车含 ${cartGroups.length} 个档口（${cartGroupNames}）：后台原子批量建单，任一档口售罄/余额不足则全部回滚；优惠券仅单档口可用`" />
        <el-alert v-else-if="usableCoupons.length === 0" type="info" :closable="false"
          title="暂无可用优惠券，可去「优惠券」页面领取" style="margin-bottom:8px" />
        <div v-for="g in cartGroups" :key="g.stallName" class="ck-group">
          <span>{{ g.stallName }}</span><b>¥{{ fmt(g.subtotal) }}</b>
        </div>
        <el-descriptions :column="1" border size="small">
          <el-descriptions-item label="商品合计">{{ cartGroups.length }} 笔订单 · ¥{{ fmt(cartTotal) }}</el-descriptions-item>
          <el-descriptions-item label="优惠减免">- ¥{{ fmt(discount) }}</el-descriptions-item>
          <el-descriptions-item v-if="checkout.deliveryType === 1" label="跑腿费（担保交易）">
            + ¥{{ fmt(deliveryFee) }} <span class="fee-note">送达后结算给校园配送员，优惠券不抵扣</span>
          </el-descriptions-item>
          <el-descriptions-item label="实付">
            <span class="pay-amount">¥{{ fmt(cartTotal - discount + deliveryFee) }}</span>
          </el-descriptions-item>
        </el-descriptions>
        <el-alert type="warning" :closable="false" style="margin-top:8px"
          title="下单将直接从校园卡余额扣款，余额不足请先去「我的钱包」充值" />
      </div>
      <template #footer>
        <el-button @click="checkoutVisible = false">再想想</el-button>
        <el-button type="primary" :loading="submitting"
          :disabled="checkout.deliveryType === 1 && !checkout.deliveryLocation" @click="submitOrder">确认下单</el-button>
      </template>
    </el-dialog>

    <!-- 下单成功 -->
    <el-dialog v-model="doneVisible" title="🎉 下单成功" width="400px">
      <div v-for="(r, i) in orderResults" :key="i" class="done-box">
        <el-divider v-if="i > 0" style="margin:12px 0" />
        <div class="done-item">{{ r.stallName }} · 订单号 <b>{{ r.res.orderNo }}</b></div>
        <div class="pickup-code">{{ (r.res.deliveryType === 0 || r.res.deliveryType === 2) ? r.res.pickupCode : '🛵' }}</div>
        <div class="done-sub">
          {{ r.res.deliveryType === 1
            ? ('商家出餐后由校园配送员送至' + (r.res.deliveryLocation || '校内指定地点'))
            : (r.res.deliveryType === 2 ? '堂食下单成功，请凭取餐码到档口取餐' : '出餐后凭取餐码取餐') }}
          · 实付 ¥{{ fmt(r.res.payAmount) }}<template v-if="r.res.discountAmount > 0">（券减 {{ fmt(r.res.discountAmount) }}）</template>
        </div>
      </div>
      <el-alert v-if="failedGroups.length" type="warning" :closable="false" style="margin-top:10px"
        :title="`以下档口下单失败：${failedGroups.join('、')}（可能余额不足或库存售罄，其余菜品保留在购物车）`" />
      <template #footer>
        <el-button @click="doneVisible = false">继续逛</el-button>
        <el-button type="primary" @click="$router.push('/student/orders')">查看订单</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import { canteenList, categoryList, stallList } from '../../api/basic'
import { cartAdd, cartClear, cartList, cartRemove, cartUpdate, dishPage } from '../../api/dish'
import { couponMine } from '../../api/coupon'
import { orderBatch, orderCreate } from '../../api/order'
import { useUserStore } from '../../stores/user'

const router = useRouter()
const userStore = useUserStore()
const isGuest = computed(() => !userStore.token)
const fmt = (v) => Number(v ?? 0).toFixed(2)

// ---------- 筛选 / 菜品列表 ----------
const query = reactive({ canteenId: undefined, stallId: undefined, categoryId: 'all', keyword: '', pageNum: 1, pageSize: 15 })
const canteens = ref([])
const stalls = ref([])
const categories = ref([])
const dishes = ref([])
const total = ref(0)
const totalPages = computed(() => Math.max(1, Math.ceil(total.value / query.pageSize)))
const loading = ref(false)

async function loadBase() {
  const [a, b, c] = await Promise.all([canteenList(), categoryList(), stallList()])
  canteens.value = a.data || []
  categories.value = b.data || []
  stalls.value = c.data || []
}

async function loadDishes() {
  loading.value = true
  try {
    const res = await dishPage({
      ...query,
      categoryId: query.categoryId === 'all' ? undefined : Number(query.categoryId)
    })
    dishes.value = res.data?.list || []
    total.value = res.data?.total || 0
  } finally {
    loading.value = false
  }
}

async function onFilterChange() {
  query.stallId = undefined
  stallList(query.canteenId ? { canteenId: query.canteenId } : {}).then(r => { stalls.value = r.data || [] })
  await loadDishes()
}

const detailVisible = ref(false)
const detail = ref(null)
function showDetail(d) { detail.value = d; detailVisible.value = true }

// ---------- 购物车 ----------
const cartVisible = ref(false)
const cart = ref([])
const cartLoading = ref(false)
const cartTotal = computed(() => cart.value.reduce((s, i) => s + Number(i.price) * Number(i.quantity), 0))
const cartCount = computed(() => cart.value.reduce((s, i) => s + Number(i.quantity || 0), 0))

async function openCartDrawer() {
  if (isGuest.value) { goLogin('登录后才能查看购物车并下单哦'); return }
  cartVisible.value = true
  await refreshCart()
}

// 按档口分组：跨档口自动拆单的后端契约（一单只能属于一个档口）
const cartGroups = computed(() => {
  const map = new Map()
  for (const i of cart.value) {
    if (!map.has(i.stallName)) {
      map.set(i.stallName, { stallName: i.stallName, items: [], subtotal: 0 })
    }
    const g = map.get(i.stallName)
    g.items.push(i)
    g.subtotal += Number(i.price) * Number(i.quantity)
  }
  return [...map.values()]
})
const cartGroupNames = computed(() => cartGroups.value.map(g => g.stallName).join('、'))

function goLogin(tip = '请先登录后再使用该功能') {
  ElMessage.warning(tip)
  router.push({ path: '/login', query: { redirect: '/browse' } })
}

async function refreshCart() {
  if (isGuest.value) { cart.value = []; return }
  cartLoading.value = true
  try {
    const res = await cartList()
    cart.value = res.data || []
  } finally {
    cartLoading.value = false
  }
}

async function add(d) {
  if (isGuest.value) { goLogin('登录后才能加购和下单哦'); return }
  await cartAdd({ dishId: d.id, quantity: 1 })
  ElMessage.success(`已加入购物车：「${d.name}」`)
  await refreshCart()
  cartVisible.value = true
}

async function changeQty(item, v) {
  if (!v || v < 1) return
  await cartUpdate(item.dishId, { quantity: v })
  await refreshCart()
}

async function removeItem(item) {
  await cartRemove(item.id)
  ElMessage.success('已移除')
  await refreshCart()
}

async function clearCart() {
  await ElMessageBox.confirm('确定清空购物车吗？', '提示', { type: 'warning' })
  await cartClear()
  ElMessage.success('已清空')
  await refreshCart()
}

// ---------- 结算 ----------
const checkoutVisible = ref(false)
const submitting = ref(false)
const doneVisible = ref(false)
const orderResults = ref([])   // [{ stallName, res }]
const failedGroups = ref([])   // 下单失败的档口名
const usableCoupons = ref([])
const checkout = reactive({ deliveryType: 0, couponId: undefined, deliveryLocation: '' })
// 校内常见送达地点；用户可直接输入具体宿舍楼（如「3栋宿舍 402」）
const placeOptions = ['宿舍楼', '图书馆', '第一教学楼', '第二教学楼', '食堂', '体育馆', '校门口', '实验楼']
function queryPlaces(queryString, cb) {
  const q = (queryString || '').trim()
  const list = placeOptions
    .filter(p => !q || p.includes(q))
    .map(p => ({ value: p }))
  // 如果用户输入了新地点，也把它作为可选项放在第一位，方便直接确认
  if (q && !placeOptions.includes(q)) list.unshift({ value: q })
  cb(list)
}

const pickedCoupon = computed(() => usableCoupons.value.find(c => c.id === checkout.couponId))
const discount = computed(() => {
  // 券只对单档口订单生效（多档口拆单时后端逐单计算，前端不预估）
  if (cartGroups.value.length > 1) return 0
  const c = pickedCoupon.value
  if (!c || cartTotal.value < Number(c.threshold)) return 0
  return Math.min(Number(c.amount), cartTotal.value)
})
// 每笔配送单 2 元跑腿费（跨档口拆单时按子单数计）
const deliveryFee = computed(() => checkout.deliveryType === 1 ? cartGroups.value.length * 2 : 0)

function openCheckout() {
  if (isGuest.value) { goLogin('登录后才能下单哦'); return }
  cartVisible.value = false
  Object.assign(checkout, { deliveryType: 0, couponId: undefined, deliveryLocation: '' })
  couponMine().then(r => { usableCoupons.value = (r.data || []).filter(c => !c.used) })
  checkoutVisible.value = true
}

/**
 * 跨档口原子批量下单：
 * 单档口走原接口；多档口一次请求把全部子单交给后端同一个 @Transactional 处理，
 * 任一档口售罄/余额不足 → 全部回滚（不会出现"A 成功 B 失败、钱付了一半"）。
 */
async function submitOrder() {
  submitting.value = true
  orderResults.value = []
  failedGroups.value = []
  try {
    const builds = cartGroups.value.map(g => ({
      deliveryType: checkout.deliveryType,
      deliveryLocation: checkout.deliveryType === 1 ? checkout.deliveryLocation : undefined,
      couponId: cartGroups.value.length === 1 ? (checkout.couponId || undefined) : undefined,
      items: g.items.map(i => ({ dishId: i.dishId, quantity: i.quantity }))
    }))
    let list
    if (builds.length === 1) {
      const res = await orderCreate(builds[0])
      list = [res.data]
    } else {
      const res = await orderBatch(builds)
      list = res.data
    }
    list.forEach((r, i) => orderResults.value.push({ stallName: cartGroups.value[i].stallName, res: r }))
    checkoutVisible.value = false
    doneVisible.value = true
    await refreshCart()
  } catch (e) {
    // 批量接口已保证事务原子性：失败时没有任何子单落库，购物车保留
    failedGroups.value = cartGroups.value.map(g => g.stallName)
    ElMessage.error('下单失败：已回滚全部子单，款项未扣除。请检查余额或菜品库存后重试')
  } finally {
    submitting.value = false
  }
}

onMounted(async () => {
  await loadBase()
  await loadDishes()
  if (!isGuest.value) refreshCart()
})
</script>

<style scoped>
.page {
  max-width: 1180px;
  margin: 0 auto;
}
.filter-bar {
  display: flex;
  align-items: center;
  gap: 10px;
  flex-wrap: wrap;
  margin-bottom: 4px;
}
.cate-tabs :deep(.el-tabs__item.is-active) {
  color: #93977a;
}
.cate-tabs :deep(.el-tabs__active-bar) {
  background-color: #93977a;
}

/* 菜品网格 */
.dish-grid {
  display: grid;
  grid-template-columns: repeat(5, minmax(0, 1fr));
  gap: 16px;
  min-height: 200px;
}
.dish-card {
  position: relative;
  border-radius: 14px;
  overflow: hidden;
  background: #fff;
  box-shadow: 0 4px 16px rgba(147, 151, 122, 0.16);
  cursor: pointer;
  transition: transform 0.25s ease, box-shadow 0.25s ease;
  padding-bottom: 12px;
}
.dish-card:hover {
  transform: translateY(-4px);
  box-shadow: 0 12px 28px rgba(147, 151, 122, 0.3);
}
.dish-img {
  height: 150px;
  overflow: hidden;
  display: grid;
  place-items: center;
  font-size: 40px;
  background: linear-gradient(120deg, #eff0e2, #e4e6d4);
}
.dish-img img {
  /* 写死像素高度：竖图/横图都严格裁剪，不依赖百分比解析 */
  display: block;
  width: 100%;
  height: 150px;
  object-fit: cover;
}
.dish-body { padding: 10px 12px 0; }
.dish-name {
  font-weight: 600;
  font-size: 14.5px;
  color: #4f5040;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.dish-meta {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin-top: 4px;
  font-size: 12px;
  color: #9b9d84;
}
.dish-bottom {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin-top: 6px;
}
.dish-price {
  color: #b0714f;
  font-weight: 700;
  font-size: 16px;
}
.add-btn {
  margin: 8px 12px 0;
  background: #93977a;
  border-color: #93977a;
  width: calc(100% - 24px);
}
.add-btn:hover, .add-btn:focus {
  background: #83896a;
  border-color: #83896a;
}
.pager-wrap {
  margin-top: 20px;
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 12px;
}
.pager-total {
  font-size: 13px;
  color: #7a7c68;
}
.detail-img {
  width: 100%;
  height: 200px;
  object-fit: cover;
  border-radius: 12px;
  margin-bottom: 10px;
}
.detail-box .desc {
  font-size: 13px;
  color: #8a8b7a;
}

/* 悬浮购物车按钮 */
.cart-fab {
  position: fixed;
  right: 28px;
  bottom: 28px;
  z-index: 2000;
  display: inline-flex;
  align-items: center;
  gap: 8px;
  border: none;
  border-radius: 999px;
  padding: 12px 18px;
  background: #7a9e7e;
  color: #fff;
  box-shadow: 0 8px 24px rgba(74, 100, 78, 0.28);
  cursor: pointer;
  font-size: 14px;
  font-weight: 600;
}
.cart-fab:hover { background: #6b8e6f; transform: translateY(-1px); }
.cart-fab-icon { font-size: 18px; line-height: 1; }
.cart-fab-badge {
  min-width: 20px;
  height: 20px;
  padding: 0 6px;
  border-radius: 999px;
  background: #d9645a;
  color: #fff;
  font-size: 12px;
  line-height: 20px;
  text-align: center;
}

/* 购物车抽屉 */
.cart-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  width: 100%;
}
.cart-list {
  display: flex;
  flex-direction: column;
  gap: 12px;
}
.cart-group-head {
  display: flex;
  justify-content: space-between;
  align-items: baseline;
  font-size: 12.5px;
  font-weight: 700;
  color: #83886a;
  background: #eef0df;
  border-radius: 8px;
  padding: 6px 10px;
}
.cg-sub { font-weight: 500; color: #9b9d84; font-size: 11.5px; }
.ck-group {
  display: flex;
  justify-content: space-between;
  font-size: 12.5px;
  color: #5e5f4e;
  padding: 3px 2px;
  border-bottom: 1px dashed #eceada;
}
.ck-group:last-of-type { margin-bottom: 8px; }
.cart-item {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 10px 12px;
  border-radius: 12px;
  background: #f6f4ec;
}
.ci-name { font-weight: 600; font-size: 14px; color: #4f5040; }
.ci-meta { font-size: 12px; color: #9b9d84; margin-top: 2px; }
.ci-ops { display: flex; align-items: center; gap: 6px; }
.go-checkout {
  width: 100%;
  background: #93977a;
  border-color: #93977a;
}
.go-checkout:hover, .go-checkout:focus {
  background: #83896a;
  border-color: #83896a;
}

/* 结算 */
.checkout .ck-row {
  display: flex;
  align-items: center;
  gap: 14px;
  margin-bottom: 10px;
}
.checkout .ck-label { color: #5e5f4e; font-size: 13px; width: 56px; flex: none; }
.pay-amount { color: #b0714f; font-weight: 700; font-size: 18px; }
.fee-note { font-size: 11px; color: #9b9d84; margin-left: 6px; }
.place-tip { margin-top: 4px; font-size: 11px; color: #9b9d84; line-height: 1.4; }

/* 下单成功 */
.done-box { text-align: center; }
.done-item { color: #8a8b7a; font-size: 13px; }
.pickup-code {
  margin-top: 10px;
  font-size: 40px;
  font-weight: 800;
  letter-spacing: 6px;
  color: #93977a;
}
.done-sub { color: #9b9d84; font-size: 12px; margin-top: 4px; }
</style>
