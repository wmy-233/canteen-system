<template>
  <!-- 悬浮智能助手：Q版胖嘟嘟小人（可拖动，窗口跟随） -->
  <div class="mascot" :class="{ open: chatOpen }" :style="mascotStyle">
    <!-- 对话窗口 -->
    <transition name="mascot-pop">
      <div v-if="chatOpen" class="chat-window" :style="winStyle">
        <div class="chat-header">
          <div class="chat-title">
            <span class="chat-avatar">🤗</span>
            <div>
              <div class="chat-name">胆子肥嘟嘟</div>
              <div class="chat-status">●DeepSeek 在线 · 你的食堂小管家</div>
            </div>
          </div>
          <div class="chat-tools">
            <button class="chat-tool" title="历史会话" @click="histOpen = !histOpen">🕘</button>
            <el-dropdown trigger="click" popper-class="dudu-menu" @command="onMenu">
              <button class="chat-tool" title="更多">⚙</button>
              <template #dropdown>
                <el-dropdown-menu>
                  <el-dropdown-item command="new">🆕 新建对话</el-dropdown-item>
                  <el-dropdown-item command="clear" divided>🗑 清空当前记录…</el-dropdown-item>
                </el-dropdown-menu>
              </template>
            </el-dropdown>
            <button class="chat-tool" @click="chatOpen = false">✕</button>
          </div>
        </div>

        <!-- 点击面板外空白处关闭的遮罩 -->
        <div v-if="histOpen" class="hist-mask" @click="histOpen = false" />

        <!-- 历史会话侧滑面板 -->
        <transition name="hist-slide">
          <div v-if="histOpen" class="hist-panel">
            <div class="hist-head">
              <span>🕘 聊天历史（{{ sessions.length }} 个会话）</span>
              <button class="hist-close" title="收起" @click="histOpen = false">‹</button>
            </div>
            <div
              v-for="s in sessions" :key="s.id"
              class="hist-item" :class="{ active: s.id === currentId }"
              @click="switchSession(s.id)"
            >
              <div class="hi-main">
                <div class="hi-title">{{ s.title }}</div>
                <div class="hi-meta">{{ (s.msgs.length - 1) }} 条 · {{ fmtTime(s.updateTime) }}</div>
              </div>
              <button class="hi-del" title="删除此会话" @click.stop="removeSession(s.id)">🗑</button>
            </div>
            <el-empty v-if="sessions.length <= 1" description="还没有更多历史会话" :image-size="40" />
          </div>
        </transition>

        <!-- 查看历史会话提示条 -->
        <div v-if="viewingHistory" class="viewing-tip">
          正在查看历史会话，点击左下角新建对话可开启新话题
        </div>

        <div ref="msgList" class="chat-body">
          <div v-if="messages.length <= 1" class="empty-tip">
            <div class="et-emoji">🍚</div>
            今天想吃点什么？点下方问题或直接问我～
          </div>
          <template v-for="(m, i) in messages" :key="i">
            <div :class="['msg', m.role]">
              <div class="bubble">
                <div v-if="m.attachments && m.attachments.length" class="msg-atts">
                  <template v-for="(a, ai) in m.attachments" :key="ai">
                    <img
                      v-if="a.isImage && a.url"
                      :src="a.url"
                      class="msg-img"
                      :alt="a.name"
                      @click="openViewer(a.url)"
                    />
                    <div v-else-if="a.isImage && !a.url" class="att-chip att-chip-expired">
                      <span class="att-chip-icon">🖼️</span>
                      <span class="att-chip-name">{{ a.name || '图片已失效' }}</span>
                    </div>
                    <a
                      v-else
                      class="att-chip"
                      :href="a.url || undefined"
                      :download="a.name || undefined"
                      :class="{ 'att-chip-no-link': !a.url }"
                      @click.prevent="a.url && downloadAtt(a)"
                    >
                      <span class="att-chip-icon">📄</span>
                      <span class="att-chip-main">
                        <span class="att-chip-name">{{ a.name || '附件' }}</span>
                        <span class="att-chip-size">{{ fmtSize(a.size) }}</span>
                      </span>
                    </a>
                  </template>
                </div>
                <div v-if="m.text" class="msg-text" :class="{ 'msg-text-user': m.role === 'user' }" v-html="m.role === 'bot' ? md(m.text) : esc(m.text)" />
              </div>
            </div>
            <!-- 菜品推荐微型卡片（识别到菜名时渲染） -->
            <div v-if="m.role === 'bot' && dishOf(m.text)" class="msg bot">
              <div class="dish-mini">
                <img :src="dishOf(m.text).image" alt="">
                <div class="dm-info">
                  <div class="dm-name">{{ dishOf(m.text).name }}</div>
                  <div class="dm-meta">¥{{ fmt(dishOf(m.text).price) }} · {{ dishOf(m.text).stallName }}</div>
                </div>
                <el-button size="small" type="primary" round @click="addCart(dishOf(m.text))">去加购</el-button>
              </div>
            </div>
          </template>
          <div v-if="typing" class="msg bot">
            <div class="bubble typing">正在输入<span class="dot">·</span><span class="dot">·</span><span class="dot">·</span></div>
          </div>
        </div>

        <div class="chat-quick">
          <button v-for="q in quickQuestions" :key="q" @click="ask(q)">{{ q }}</button>
        </div>

        <!-- 待发送附件预览 -->
        <div v-if="pendingFiles.length" class="pending-bar">
          <div v-for="(f, idx) in pendingFiles" :key="idx" class="pending-item">
            <img v-if="f.isImage && f.url" :src="f.url" class="pending-thumb" :alt="f.name">
            <div v-else class="pending-file">
              <span class="pending-file-icon">📄</span>
              <span class="pending-file-name">{{ f.name }}</span>
            </div>
            <button type="button" class="pending-del" title="移除" @click="removePending(idx)">×</button>
          </div>
        </div>

        <form class="chat-input" @submit.prevent="send" @paste="handlePaste">
          <el-tooltip content="新建对话，开启新话题" placement="top" popper-class="dudu-tip" :teleported="true">
            <button type="button" class="new-chat-btn" title="新建对话" @click="createSession">🆕</button>
          </el-tooltip>
          <input
            ref="fileInput"
            type="file"
            class="hidden-file-input"
            accept="image/*,.pdf,.doc,.docx,.txt,.md,.xls,.xlsx,.csv,.ppt,.pptx,.zip"
            multiple
            @change="onFileChange"
          />
          <el-tooltip content="上传图片或附件（支持粘贴图片）" placement="top" popper-class="dudu-tip" :teleported="true">
            <button type="button" class="attach-btn attach-btn-active" title="上传图片或附件" @click="pickFiles">📎</button>
          </el-tooltip>
          <el-input v-model="draft" placeholder="问我吃什么…（可粘贴图片）" size="small" clearable />
          <el-button type="primary" size="small" native-type="submit" round :disabled="typing">发送</el-button>
        </form>

        <!-- 图片预览 -->
        <teleport to="body">
          <div v-if="viewerSrc" class="dudu-viewer" @click.self="viewerSrc = ''">
            <img :src="viewerSrc" class="dudu-viewer-img" alt="预览" />
            <button class="dudu-viewer-close" @click="viewerSrc = ''">×</button>
          </div>
        </teleport>
      </div>
    </transition>

    <!-- 打招呼/待机搭话气泡 -->
    <transition name="mascot-pop">
      <div v-if="!chatOpen && showGreet" class="greet-bubble" @click="open()">
        <span class="greet-text">{{ greeting }}</span><span class="greet-tail"></span>
      </div>
    </transition>

    <!-- 小人本体（SVG 手绘，可拖动） -->
    <button
      class="doll" :class="{ hop: hop }"
      @pointerdown="dragStart"
      @pointermove="dragMove"
      @pointerup="dragEnd"
      @pointercancel="dragEnd"
    >
      <svg viewBox="0 0 120 130" width="64" height="70" aria-label="胆子肥嘟嘟">
        <ellipse class="shadow" cx="60" cy="122" rx="26" ry="5" fill="rgba(110,110,95,0.25)" />
        <g class="doll-group">
          <path d="M56 12 Q52 4 58 2 Q60 6 62 10 Z" fill="#a4b08a" />
          <ellipse cx="26" cy="38" rx="9" ry="11" fill="#fff6e8" stroke="#e8dcc4" stroke-width="2" />
          <ellipse cx="94" cy="38" rx="9" ry="11" fill="#fff6e8" stroke="#e8dcc4" stroke-width="2" />
          <path d="M60 14 C 88 14 104 32 104 62 C 104 96 86 114 60 114 C 34 114 16 96 16 62 C 16 32 32 14 60 14 Z"
                fill="#fff8ec" stroke="#ecdfc6" stroke-width="2.5" />
          <path d="M44 20 Q50 14 60 18 Q70 14 76 20" fill="none" stroke="#e3d5ba" stroke-width="2.5" stroke-linecap="round" />
          <path d="M52 24 Q60 19 68 24" fill="none" stroke="#e9dcc3" stroke-width="2" stroke-linecap="round" />
          <ellipse class="eye" cx="44" cy="58" rx="5.2" ry="6.4" fill="#574f42" />
          <ellipse class="eye" cx="76" cy="58" rx="5.2" ry="6.4" fill="#574f42" />
          <ellipse class="eye" cx="45.6" cy="55.4" rx="1.7" ry="2.1" fill="#fff" />
          <ellipse class="eye" cx="77.6" cy="55.4" rx="1.7" ry="2.1" fill="#fff" />
          <ellipse cx="32" cy="70" rx="6.5" ry="4" fill="#f2b7a6" opacity="0.55" />
          <ellipse cx="88" cy="70" rx="6.5" ry="4" fill="#f2b7a6" opacity="0.55" />
          <path class="mouth" d="M52 72 Q56 77 60 72 Q64 77 68 72" fill="none" stroke="#574f42" stroke-width="2.4" stroke-linecap="round" />
          <ellipse cx="60" cy="94" rx="24" ry="16" fill="#fffdf7" stroke="#f0e6d2" stroke-width="2" />
          <circle cx="60" cy="94" r="8.5" fill="#a4b08a" opacity="0.9" />
          <circle cx="60" cy="91" r="3" fill="#fff" opacity="0.85" />
          <path d="M53 97 h14" stroke="#fff" stroke-width="2" stroke-linecap="round" opacity="0.85" />
          <g class="arm arm-left">
            <ellipse cx="17" cy="78" rx="8" ry="11" fill="#fff8ec" stroke="#ecdfc6" stroke-width="2.2" />
          </g>
          <ellipse cx="103" cy="78" rx="8" ry="11" fill="#fff8ec" stroke="#ecdfc6" stroke-width="2.2" />
          <ellipse cx="42" cy="116" rx="9" ry="6" fill="#fff6e8" stroke="#ecdfc6" stroke-width="2" />
          <ellipse cx="78" cy="116" rx="9" ry="6" fill="#fff6e8" stroke="#ecdfc6" stroke-width="2" />
        </g>
      </svg>
    </button>
  </div>
</template>

<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, reactive, ref } from 'vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import { useUserStore } from '../stores/user'
import { cartAdd, cartList, dishPage, dishHot } from '../api/dish'
import { walletInfo } from '../api/wallet'
import { orderPage, ORDER_STATUS, DELIVERY_STATUS } from '../api/order'

const chatOpen = ref(false)
const histOpen = ref(false)
const showGreet = ref(false)
const greeting = ref('充能完毕！我是胆子肥嘟嘟')
const typing = ref(false)
const viewingHistory = ref(false)
const draft = ref('')
const msgList = ref()
const hop = ref(false)
const userStore = useUserStore()

const fileInput = ref(null)
const pendingFiles = ref([])
const viewerSrc = ref('')

const MAX_FILE_SIZE = 8 * 1024 * 1024 // 8MB
const MAX_IMG_DIM = 1280

function fmtSize(size) {
  if (!size) return ''
  if (size < 1024) return size + 'B'
  if (size < 1024 * 1024) return (size / 1024).toFixed(1) + 'KB'
  return (size / (1024 * 1024)).toFixed(1) + 'MB'
}

function openViewer(url) { viewerSrc.value = url }

function downloadAtt(a) {
  if (!a?.url) return
  const link = document.createElement('a')
  link.href = a.url
  link.download = a.name || '附件'
  document.body.appendChild(link)
  link.click()
  link.remove()
}

function pickFiles() { fileInput.value?.click() }

function readFileAsDataUrl(file) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader()
    reader.onload = () => resolve(reader.result)
    reader.onerror = () => reject(new Error('read failed'))
    reader.readAsDataURL(file)
  })
}

function loadImage(src) {
  return new Promise((resolve, reject) => {
    const img = new Image()
    img.onload = () => resolve(img)
    img.onerror = () => reject(new Error('image load failed'))
    img.src = src
  })
}

async function compressImage(file) {
  const raw = await readFileAsDataUrl(file)
  if (file.size <= 400 * 1024) return raw
  try {
    const img = await loadImage(raw)
    let { width, height } = img
    const scale = Math.min(1, MAX_IMG_DIM / Math.max(width, height))
    width = Math.round(width * scale)
    height = Math.round(height * scale)
    const canvas = document.createElement('canvas')
    canvas.width = width
    canvas.height = height
    const ctx = canvas.getContext('2d')
    ctx.drawImage(img, 0, 0, width, height)
    let quality = 0.82
    let out = canvas.toDataURL('image/jpeg', quality)
    if (out.length > 900 * 1024 && quality > 0.6) out = canvas.toDataURL('image/jpeg', 0.62)
    return out
  } catch {
    return raw
  }
}

async function addPendingFiles(fileList) {
  const files = Array.from(fileList || [])
  for (const file of files) {
    if (file.size > MAX_FILE_SIZE) {
      ElMessage.warning(`「${file.name}」超过 8MB，已跳过`)
      continue
    }
    const isImage = /^image\//i.test(file.type)
    let url = ''
    try {
      url = isImage ? await compressImage(file) : await readFileAsDataUrl(file)
    } catch {
      ElMessage.warning(`「${file.name}」读取失败`)
      continue
    }
    pendingFiles.value.push({ name: file.name, type: file.type || 'application/octet-stream', size: file.size, url, isImage })
  }
}

async function onFileChange(e) {
  await addPendingFiles(e.target.files)
  e.target.value = ''
}

function removePending(idx) {
  pendingFiles.value.splice(idx, 1)
}

async function handlePaste(e) {
  const items = Array.from(e.clipboardData?.items || [])
  const imageItems = items.filter(it => it.kind === 'file' && /^image\//i.test(it.type))
  if (!imageItems.length) return
  e.preventDefault()
  const files = imageItems.map(it => it.getAsFile()).filter(Boolean)
  await addPendingFiles(files)
}

const quickQuestions = ['推荐点啥？', '📅 查今日特价', '💰 查余额', '📜 查订单', '给我讲个笑话', '有什么低卡的？']

// ================= 多会话历史（localStorage 持久化） =================
const SES_KEY = 'dududu-sessions'

function newSession() {
  return {
    id: Date.now() + '-' + Math.random().toString(36).slice(2, 6),
    title: '新的对话',
    msgs: [{ role: 'bot', text: '嗨～我是胆子肥嘟嘟，你的专属食堂小管家！点下方问题，或直接打字问我吧～ 🍚' }],
    seek: [],
    updateTime: Date.now()
  }
}

let sessions = ref([])
let currentId = ref('')

const messages = computed(() => {
  const s = sessions.value.find(x => x.id === currentId.value)
  return s ? s.msgs : []
})

function sanitizeSessionsForStore(list) {
  return (list || []).slice(0, 15).map(s => ({
    ...s,
    msgs: (s.msgs || []).slice(-60).map(m => {
      if (!m.attachments || !m.attachments.length) return m
      return {
        ...m,
        attachments: m.attachments.map(a => ({
          name: a.name,
          type: a.type,
          size: a.size,
          isImage: !!a.isImage,
          // 图片保留压缩后的 dataURL（用于刷新后仍可查看）；非图片附件不持久化 dataURL 以免超配额
          url: a.isImage ? (a.url || '') : ''
        }))
      }
    }),
    // seek 里不保存图片 base64
    seek: (s.seek || []).map(m => {
      if (typeof m.content === 'string') return m
      return { ...m, content: contentText(m.content) }
    })
  }))
}

function persist() {
  const data = sanitizeSessionsForStore(sessions.value)
  try {
    localStorage.setItem(SES_KEY, JSON.stringify(data))
  } catch {
    // 配额不足时去掉所有附件 url 再试一次
    try {
      const light = data.map(s => ({
        ...s,
        msgs: (s.msgs || []).map(m => ({
          ...m,
          attachments: (m.attachments || []).map(a => ({ ...a, url: '' }))
        }))
      }))
      localStorage.setItem(SES_KEY, JSON.stringify(light))
    } catch { }
  }
}

function loadSessions() {
  try {
    const s = JSON.parse(localStorage.getItem(SES_KEY) || 'null')
    if (Array.isArray(s) && s.length) {
      sessions.value = s
      currentId.value = s[0].id
      return
    }
  } catch { }
  const ns = newSession()
  sessions.value = [ns]
  currentId.value = ns.id
}

function switchSession(id) {
  currentId.value = id
  histOpen.value = false
  // 切到含真实对话的旧会话时提示上下文已恢复
  const s = sessions.value.find(x => x.id === id)
  viewingHistory.value = !!s && s.msgs.length > 1
  scrollToBottom()
}

function createSession() {
  const ns = newSession()
  sessions.value = [ns, ...sessions.value]
  currentId.value = ns.id
  histOpen.value = false
  viewingHistory.value = false
  pendingFiles.value = []
  persist()
}

// 删除单条会话（带确认）
async function removeSession(id) {
  try {
    await ElMessageBox.confirm('确定要删除此条会话吗？', '删除会话', {
      confirmButtonText: '删除', cancelButtonText: '再想想', type: 'warning',
      customClass: 'dudu-confirm'
    })
  } catch { return }
  const idx = sessions.value.findIndex(x => x.id === id)
  if (idx < 0) return
  sessions.value.splice(idx, 1)
  if (currentId.value === id) {
    if (sessions.value.length) currentId.value = sessions.value[0].id
    else { const ns = newSession(); sessions.value = [ns]; currentId.value = ns.id }
    viewingHistory.value = false
  }
  persist()
  ElMessage.success('已删除该会话')
}

async function clearCurrent() {
  try {
    await ElMessageBox.confirm('确定要清空当前聊天记录吗？', '清空记录', {
      confirmButtonText: '清空', cancelButtonText: '再想想', type: 'warning',
      customClass: 'dudu-confirm'
    })
  } catch { return }
  const s = sessions.value.find(x => x.id === currentId.value)
  if (s) {
    s.msgs = [{ role: 'bot', text: '记录清空啦！我是胆子肥嘟嘟，重新认识一下～ 🍚' }]
    s.seek = []
    s.updateTime = Date.now()
  }
  viewingHistory.value = false
  pendingFiles.value = []
  persist()
  ElMessage.success('已清空当前对话')
}

function onMenu(cmd) {
  if (cmd === 'new') createSession()
  if (cmd === 'clear') clearCurrent()
}

function fmtTime(t) {
  const d = new Date(t)
  const pad = n => String(n).padStart(2, '0')
  return `${d.getMonth() + 1}/${d.getDate()} ${pad(d.getHours())}:${pad(d.getMinutes())}`
}

// ================= Markdown 迷你渲染 =================
function esc(t) {
  return String(t).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
}
function md(t) {
  return esc(t)
    .replace(/\*\*(.+?)\*\*/g, '<b>$1</b>')
    .replace(/`([^`]+)`/g, '<code>$1</code>')
    .replace(/^\s*[-·]\s+(.+)$/gm, '· $1')
    .replace(/\n/g, '<br>')
}

// ================= 菜品索引（推荐卡片 + 去加购） =================
const dishIndex = ref([])

async function loadDishIndex() {
  if (userStore.role !== 'STUDENT') return
  try {
    const res = await dishPage({ pageNum: 1, pageSize: 100 })
    dishIndex.value = (res.data?.list || []).filter(d => d.image)
  } catch { }
}

function dishOf(text) {
  if (!text || !dishIndex.value.length) return null
  return dishIndex.value.find(d => d.name && text.includes(d.name)) || null
}

async function addCart(d) {
  try {
    await cartAdd({ dishId: d.id, quantity: 1 })
    ElMessage.success(`已把「${d.name}」加入购物车 🛒`)
  } catch {
    ElMessage.info('请先登录学生账号再加购哦～')
  }
}

const fmt = v => Number(v ?? 0).toFixed(2)

// ================= 时间段问候 + 待机搭话 =================
function timeGreet() {
  const h = new Date().getHours()
  const name = userStore.userInfo?.nickname || userStore.userInfo?.username
  const who = name ? `${name}同学` : '你'
  if (h < 10) return `${who}早上好！记得吃早饭哦 🌅`
  if (h < 14) return `${who}中午吃啥想好了吗？我帮你参谋！🍚`
  if (h < 18) return `${who}下午茶时间～来点小吃犒劳自己？🧋`
  return `${who}晚上好！夜宵虽香，可不要贪嘴哦 🌙`
}

const IDLE_WORDS = [
  '肚子咕咕叫的声音你听到了吗 🥺',
  '悄悄说：今天的麻辣香锅看起来很香！',
  '点餐卡住了？点我聊聊呀～',
  '听说你不是全校最会吃，我不信 😏',
  '余额和饭量一样，都是迷 🤫'
]
let idleTimer = null
function idleChatter() {
  if (chatOpen.value || document.hidden) return
  greeting.value = IDLE_WORDS[Math.floor(Math.random() * IDLE_WORDS.length)]
  showGreet.value = true
  hop.value = true
  setTimeout(() => { hop.value = false }, 600)
  setTimeout(() => { if (!chatOpen.value) showGreet.value = false }, 7000)
}

// ================= 拖动（窗口跟随容器一起动） =================
const DOLL_KEY = 'dududu-pos'
const pos = reactive(JSON.parse(localStorage.getItem(DOLL_KEY) || 'null') || { right: 26, bottom: 26 })
let dragState = null

const mascotStyle = computed(() => ({ right: pos.right + 'px', bottom: pos.bottom + 'px' }))

// 窗口防出屏：靠左时向右展开，靠上时向下展开
const winStyle = computed(() => {
  const st = {}
  // pos.right 很大 = 小人贴着屏幕左侧 → 窗口改向右展开
  if (pos.right > window.innerWidth - 400) { st.left = '0'; st.right = 'auto' }
  // pos.bottom 很大 = 小人贴着屏幕上方 → 窗口改为向下展开
  if (pos.bottom > window.innerHeight - 540) { st.top = '70px'; st.bottom = 'auto' }
  return st
})

function dragStart(e) {
  e.preventDefault()
  dragState = { x: e.clientX, y: e.clientY, right: pos.right, bottom: pos.bottom, moved: false }
  e.currentTarget.setPointerCapture?.(e.pointerId)
}
function dragMove(e) {
  if (!dragState) return
  const dx = dragState.x - e.clientX
  const dy = dragState.y - e.clientY
  if (Math.abs(dx) + Math.abs(dy) > 4) dragState.moved = true
  pos.right = Math.min(Math.max(4, dragState.right + dx), window.innerWidth - 90)
  pos.bottom = Math.min(Math.max(4, dragState.bottom + dy), window.innerHeight - 90)
}
function dragEnd() {
  if (!dragState) return
  const wasDrag = dragState.moved
  dragState = null
  if (wasDrag) {
    try { localStorage.setItem(DOLL_KEY, JSON.stringify({ ...pos })) } catch { }
    return
  }
  chatOpen.value ? (chatOpen.value = false) : open()
}

// ================= DeepSeek 真实 AI 问答 =================
const AI_BASE_URL = (import.meta.env.VITE_AI_BASE_URL || 'https://api.deepseek.com').replace(/\/$/, '')
const AI_KEY = import.meta.env.VITE_AI_API_KEY || import.meta.env.VITE_DEEPSEEK_API_KEY || ''
const AI_MODEL = import.meta.env.VITE_AI_MODEL || 'deepseek-chat'
// 图片走独立视觉模型（可与文本模型不同平台）；不配置则不做图片识别，避免瞎猜
const VISION_BASE_URL = (import.meta.env.VITE_VISION_BASE_URL || '').replace(/\/$/, '')
const VISION_KEY = import.meta.env.VITE_VISION_API_KEY || ''
const VISION_MODEL = import.meta.env.VITE_VISION_MODEL || ''
const DS_KEY = AI_KEY

const SYSTEM_PROMPT = [
  '你是「胆子肥嘟嘟」，智慧校园食堂点餐系统的吉祥物兼小管家，一只圆滚滚的包子小人。',
  '人设：活泼可爱、爱吃爱玩、有点小胖但自信，说话带一点颜文字或 emoji，回复简短（不超过 4 句），口语化。',
  '支持 Markdown：适当用 **加粗** 强调菜名/金额。',
  '推荐菜品时尽量点名具体菜品（系统会自动渲染菜品卡片）。',
  '系统里有川湘家常菜、兰州拉面、麻辣香锅三个档口，菜品如宫保鸡丁、红烧排骨、麻婆豆腐、牛肉拉面、羊肉泡馍、麻辣香锅、酸梅汤、冰粉等。',
  '你拥有真实业务工具（Function Calling）：可以调用 get_wallet_balance 查余额、get_my_orders 查订单、get_cart 查购物车、get_hot_dishes 查热销、add_to_cart 加购。',
  '当用户问余额/订单/购物车/热销/加购时，必须调用对应工具拿真实数据后再回答，禁止编造数字；工具返回什么就照实说什么。',
  '涉及余额/订单状态等个人数据时，若下方有【实时数据】就直接引用具体数字；没有就提醒用户去「我的钱包」「我的订单」页面查看。',
  '与食堂、吃饭、学习生活无关的敏感话题请礼貌带回到吃饭话题。'
].join('\n')

// 实时数据（余额缓存 + 热销榜）
let lastBalance = null

async function buildRealtimeContext() {
  const parts = []
  try {
    if (userStore.role === 'STUDENT') {
      const w = await walletInfo()
      if (w?.data?.balance != null) {
        lastBalance = w.data.balance
        parts.push(`用户当前钱包余额 ${w.data.balance} 元`)
      }
    }
  } catch { }
  try {
    const h = await dishHot()
    const list = Array.isArray(h?.data) ? h.data : (h?.data?.list || [])
    const names = list.slice(0, 5).map(d => d.name ? `${d.name}(${d.saleCount ?? '?'}份)` : '').filter(Boolean).join('、')
    if (names) parts.push(`今日热销榜前五：${names}`)
  } catch { }
  return parts
}

// 本地兜底（AI 挂了也能聊，余额用缓存真数据）
// （replyOf 已升级为支持附件版本，见下方）

// ================= 真·Function Calling：让 AI 调用真实业务接口 =================
const TOOLS = [
  { type: 'function', function: { name: 'get_wallet_balance', description: '查询当前登录学生的校园卡钱包余额', parameters: { type: 'object', properties: {} } } },
  { type: 'function', function: { name: 'get_my_orders', description: '查询我的订单列表及状态、取餐码、配送员信息', parameters: { type: 'object', properties: { status: { type: 'string', description: '0待处理 1已完成 2已取消；不传表示查全部' } } } } },
  { type: 'function', function: { name: 'get_cart', description: '查看当前购物车里的菜品与数量', parameters: { type: 'object', properties: {} } } },
  { type: 'function', function: { name: 'get_hot_dishes', description: '查询今日热销菜排行榜（今日特价/热门菜）', parameters: { type: 'object', properties: {} } } },
  { type: 'function', function: { name: 'add_to_cart', description: '把指定菜品加入购物车', parameters: { type: 'object', properties: { dishId: { type: 'integer', description: '菜品ID' }, quantity: { type: 'integer', description: '数量，默认1' } }, required: ['dishId'] } } }
]

async function callTool(name, args) {
  try {
    if (name === 'get_wallet_balance') {
      if (userStore.role !== 'STUDENT') return { error: '仅学生用户可查询钱包余额' }
      const w = await walletInfo()
      lastBalance = w.data?.balance
      return { balance: w.data?.balance, message: '查询成功' }
    }
    if (name === 'get_my_orders') {
      if (userStore.role !== 'STUDENT') return { error: '仅学生用户可查询订单' }
      const r = await orderPage({ pageNum: 1, pageSize: 10, status: args.status == null ? undefined : Number(args.status) })
      return { orders: (r.data?.list || []).map(o => ({
        orderNo: o.orderNo, stallName: o.stallName, status: ORDER_STATUS[o.status],
        payAmount: o.payAmount, pickupCode: o.pickupCode, deliveryLocation: o.deliveryLocation,
        deliveryStatus: o.deliveryStatus == null ? null : DELIVERY_STATUS[o.deliveryStatus],
        riderName: o.riderName
      })) }
    }
    if (name === 'get_cart') {
      if (userStore.role !== 'STUDENT') return { error: '仅学生用户可查询购物车' }
      const r = await cartList()
      return { items: (r.data || []).map(i => ({ name: i.dishName, quantity: i.quantity, price: i.price })) }
    }
    if (name === 'get_hot_dishes') {
      const h = await dishHot()
      const list = Array.isArray(h?.data) ? h.data : (h?.data?.list || [])
      return { hotDishes: list.slice(0, 8).map(d => ({ name: d.name, saleCount: d.saleCount, price: d.price, id: d.id })) }
    }
    if (name === 'add_to_cart') {
      if (userStore.role !== 'STUDENT') return { error: '仅学生用户可加购' }
      const dishId = Number(args.dishId)
      const quantity = Number(args.quantity || 1)
      const dish = dishIndex.value.find(d => d.id === dishId)
      await cartAdd({ dishId, quantity })
      ElMessage.success(`嘟嘟已帮你把「${dish?.name || '菜品'}」加入购物车 🛒`)
      return { success: true, dishName: dish?.name, quantity }
    }
    return { error: '暂不支持的工具: ' + name }
  } catch (e) {
    return { error: e?.message || '工具调用失败' }
  }
}

async function askDeepSeek(history, withTools = false, model = AI_MODEL, baseUrl = AI_BASE_URL, apiKey = AI_KEY) {
  const body = {
    model,
    messages: history,
    max_tokens: 800,
    temperature: 0.7
  }
  if (withTools) {
    body.tools = TOOLS
    body.tool_choice = 'auto'
  }
  const res = await fetch(`${baseUrl}/chat/completions`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${apiKey}`
    },
    body: JSON.stringify(body)
  })
  if (!res.ok) {
    const errText = await res.text().catch(() => '')
    throw new Error('ai http ' + res.status + (errText ? ':' + errText.slice(0, 120) : ''))
  }
  const j = await res.json()
  const msg = j?.choices?.[0]?.message
  if (!msg) throw new Error('empty reply')
  return { content: (msg.content || '').trim(), toolCalls: msg.tool_calls || [] }
}

// 根据用户第一句提问智能命名
function smartTitle(text, attachments = []) {
  const t = (text || '').trim()
  if (/特价|打折|优惠活动/.test(t)) return '查今日特价'
  if (/余额|钱包|还有多少钱/.test(t)) return '查余额'
  if (/订单|出餐|取餐|配送/.test(t)) return '查订单'
  if (/推荐|吃啥|点什么|好吃的| suggest/i.test(t)) return '菜品推荐'
  if (/优惠券|券/.test(t)) return '优惠券'
  if (/笑话|搞笑|逗/.test(t)) return '讲笑话'
  if (/低卡|减肥|热量|瘦/.test(t)) return '低卡推荐'
  if (t) return t.slice(0, 14)
  if (attachments && attachments.length) {
    const a = attachments[0]
    if (a.isImage) return attachments.length > 1 ? '图片咨询' : `图片：${(a.name || '图片').slice(0, 10)}`
    return `附件：${(a.name || '文件').slice(0, 10)}`
  }
  return '新的对话'
}

function push(role, text, attachments = []) {
  const s = sessions.value.find(x => x.id === currentId.value)
  if (!s) return
  const msg = { role, text: text || '' }
  if (attachments && attachments.length) {
    msg.attachments = attachments.map(a => ({
      name: a.name,
      type: a.type,
      size: a.size,
      url: a.url || '',
      isImage: !!a.isImage
    }))
  }
  s.msgs.push(msg)
  if (role === 'user') {
    const isFresh = s.msgs.length <= 2 // 第一句用户消息
    if (isFresh || s.title === '新的对话') s.title = smartTitle(text, attachments)
  }
  s.updateTime = Date.now()
  persist()
  scrollToBottom()
}

// 打字机逐字输出
let typeTimer = null
function typeOut(botText) {
  typing.value = false
  const s = sessions.value.find(x => x.id === currentId.value)
  if (!s) { push('bot', botText); return }
  s.msgs.push({ role: 'bot', text: '' })
  s.updateTime = Date.now()
  scrollToBottom()
  let i = 0
  clearInterval(typeTimer)
  typeTimer = setInterval(() => {
    const cur = sessions.value.find(x => x.id === currentId.value)
    if (!cur) { clearInterval(typeTimer); return }
    const m = cur.msgs[cur.msgs.length - 1]
    if (!m || m.role !== 'bot') { clearInterval(typeTimer); return }
    // 每次蹦 1~2 个字，节奏更自然
    i += Math.random() < 0.35 ? 2 : 1
    m.text = botText.slice(0, i)
    if (msgList.value) msgList.value.scrollTop = msgList.value.scrollHeight
    if (i >= botText.length) {
      clearInterval(typeTimer)
      persist()
    }
  }, 20)
}

function buildUserContent(text, attachments = []) {
  const t = (text || '').trim()
  const imgs = attachments.filter(a => a.isImage && a.url)
  const files = attachments.filter(a => !a.isImage)
  const partsText = t || (imgs.length ? '请看看我发的图片。' : (files.length ? '我上传了附件。' : ''))
  const namedFiles = files.length ? `\n\n[用户上传的附件：${files.map(f => f.name).join('、')}（附件内容未解析，仅供参考）]` : ''
  const fullText = partsText + namedFiles

  if (!imgs.length) return fullText
  const content = [{ type: 'text', text: fullText }]
  for (const img of imgs) {
    content.push({ type: 'image_url', image_url: { url: img.url } })
  }
  return content
}

function contentText(content) {
  if (typeof content === 'string') return content
  if (Array.isArray(content)) return content.filter(p => p.type === 'text').map(p => p.text).join('\n')
  return ''
}

function replyOf(q, attachments = []) {
  const hasImg = attachments.some(a => a.isImage)
  const hasFile = attachments.some(a => !a.isImage)
  if (hasImg) {
    const base = '收到你的图片啦～📷 但图片识别服务这次没有成功（可能是网络/接口/CORS问题），我不会乱猜菜名。你可以再试一次，或者直接告诉我菜名/配料，我来帮你分析。'
    return msgTextOr(q) ? `${base}\n\n你补充的问题：“${msgTextOr(q)}”` : base
  }
  if (hasFile) {
    const base = '收到你的附件啦～📎 目前我还不能直接解析附件内容，你可以把关键信息发文字给我，我来帮你分析。'
    return msgTextOr(q) ? `${base}\n\n你补充的问题：“${msgTextOr(q)}”` : base
  }
  return replyOfTextOnly(q)
}

function msgTextOr(q) {
  return (q || '').trim()
}

function replyOfTextOnly(q) {
  if (/你是谁|你叫|名字|hello/i.test(q)) return '我是胆子肥嘟嘟！一只圆滚滚的白色小人。推荐、查余额、讲笑话我都行～'
  if (/推荐|吃|点|啥/.test(q)) return '今天食堂的「红烧排骨」很能打，招牌必冲！清淡点就试试**番茄牛腩**，暖胃又下饭～'
  if (/余额|钱包|钱/.test(q)) return lastBalance != null ? `你当前钱包余额 **${lastBalance} 元**，富裕得像只小土豆 🥔` : '去「我的钱包」页面看看就知道啦～'
  if (/订单|出餐|取餐/.test(q)) return '去「我的订单」看状态，商家出好后凭取餐码取餐；外卖单有骑手信息联系哦～'
  if (/优惠券|券|优惠/.test(q)) return '在「优惠券」页面可领券，下单时会自动匹配最划算的一张。'
  if (/投诉/.test(q)) return '吃到不满意的可以在「我的订单」里发起投诉，商家会尽快处理，管理员也会兜底维权～'
  if (/笑话|搞笑|逗|乐/.test(q)) return '食堂阿姨问我：打一份饭？我说：我已经全校最圆了……阿姨还是给我打了一勺 😭'
  if (/低卡|减肥|热量/.test(q)) return '想要低卡就试试**凉拌黄瓜**、**清汤水饺**，清爽不涨负担。芋泥波波就别说了 🤫'
  return '这个问题有点超出我的圆脑袋……要不试试问我“吃什么/余额/订单/优惠券”？'
}

async function ask(text, attachments = []) {
  const msgText = (text || '').trim()
  const atts = Array.isArray(attachments) ? attachments : []
  if (!msgText && atts.length === 0) return

  draft.value = ''
  pendingFiles.value = []
  viewingHistory.value = false
  push('user', msgText, atts)
  typing.value = true
  scrollToBottom()

  const hasImages = atts.some(a => a.isImage && a.url)
  const s = sessions.value.find(x => x.id === currentId.value)
  const userContent = buildUserContent(msgText, atts)
  const historyUserContent = buildUserContent(msgText, atts.map(a => ({ ...a, url: a.isImage ? '[image]' : '' })))
  let history = [...(s?.seek || []), { role: 'user', content: historyUserContent }]
  if (!s?.seek?.length) history = [{ role: 'system', content: SYSTEM_PROMPT }, ...history]
  try {
    const parts = await buildRealtimeContext()
    if (parts.length) history = [...history, { role: 'system', content: '【实时数据】' + parts.join('；') }]
  } catch { }

  const finish = (botText) => {
    typeOut(botText)
  }

  // 图片消息但未配置视觉模型：避免把图片塞给纯文本模型导致“瞎猜菜名”
  if (hasImages && !(VISION_MODEL && VISION_KEY && VISION_BASE_URL)) {
    const answer = msgText
      ? `收到你的图片啦～📷 不过我当前接入的是文本模型（${AI_MODEL}），暂时还不能真实识别图片内容，所以我不敢乱猜菜名。\n\n你可以直接告诉我菜名/配料/想问的问题（比如“这道大概多少热量？”“适合减脂吗？”），我马上帮你分析。`
      : `收到你的图片啦～📷 但我当前接入的是文本模型（${AI_MODEL}），暂时还不能真实识别图片里的菜品，所以不会瞎猜名字。\n\n你补充一句菜名或想问的问题就行，例如：\n- “这是什么菜？”（请告诉我菜名）\n- “这份红烧鸡腿饭大概多少热量？”\n- “帮我看看这份搭配适不适合减脂”`
    if (s) {
      const compactHistory = history.filter(m => !(m.role === 'system' && typeof m.content === 'string' && m.content.startsWith('【实时数据】')))
      s.seek = [...compactHistory, { role: 'assistant', content: answer }].slice(-20)
      s.seek = [{ role: 'system', content: SYSTEM_PROMPT }, ...s.seek.filter(m => m.role !== 'system')]
      persist()
    }
    finish(answer)
    return
  }

  if (!AI_KEY) { finish(replyOf(msgText, atts)); return }

  ;(async () => {
    const historyForModel = history.map((m, idx) => {
      if (idx === history.length - 1 && m.role === 'user') return { ...m, content: userContent }
      return m
    })

    // 图片消息走视觉模型（不强绑 tools，兼容性更好）
    if (hasImages && VISION_MODEL && VISION_KEY && VISION_BASE_URL) {
      const visionSystem = { role: 'system', content: SYSTEM_PROMPT + '\n你现在具备图片理解能力。请根据用户图片与文字如实回答；识别菜品不确定时要明确说明不确定，不要编造菜名。' }
      const clean = historyForModel.filter(m => !(m.role === 'system' && m.content === SYSTEM_PROMPT))
      const finalVisionHistory = [visionSystem, ...clean]
      const res = await askDeepSeek(finalVisionHistory, false, VISION_MODEL, VISION_BASE_URL, VISION_KEY)
      const answer = res.content || '我看到了图片，但这次没生成出回复，可以再试一次～'
      if (s) {
        const compactHistory = history.filter(m => !(m.role === 'system' && typeof m.content === 'string' && m.content.startsWith('【实时数据】')))
        s.seek = [...compactHistory, { role: 'assistant', content: answer }].slice(-20)
        s.seek = [{ role: 'system', content: SYSTEM_PROMPT }, ...s.seek.filter(m => m.role !== 'system')]
        persist()
      }
      finish(answer)
      return
    }

    // 文本消息：第一轮带 tools 让模型决定是否调用业务接口
    const first = await askDeepSeek(historyForModel, true, AI_MODEL)
    let answer = first.content

    if (first.toolCalls.length) {
      const withToolMsgs = [
        ...historyForModel,
        { role: 'assistant', content: first.content || '', tool_calls: first.toolCalls }
      ]
      for (const call of first.toolCalls) {
        let args = {}
        try { args = JSON.parse(call.function?.arguments || '{}') } catch { }
        const result = await callTool(call.function?.name, args)
        withToolMsgs.push({ role: 'tool', tool_call_id: call.id, content: JSON.stringify(result) })
      }
      const second = await askDeepSeek(withToolMsgs, false, AI_MODEL)
      answer = second.content || '已经帮你查好啦～'
    }

    if (s) {
      const compactHistory = history.filter(m => !(m.role === 'system' && typeof m.content === 'string' && m.content.startsWith('【实时数据】')))
      s.seek = [...compactHistory, { role: 'assistant', content: answer }].slice(-20)
      s.seek = [{ role: 'system', content: SYSTEM_PROMPT }, ...s.seek.filter(m => m.role !== 'system')]
      persist()
    }
    finish(answer)
  })().catch((e) => {
    console.warn('dududu ai error:', e)
    finish(replyOf(msgText, atts))
  })
}

function send() {
  const text = draft.value.trim()
  const atts = pendingFiles.value.slice()
  if (!text && atts.length === 0) return
  ask(text, atts)
}

function scrollToBottom() {
  nextTick(() => { if (msgList.value) msgList.value.scrollTop = msgList.value.scrollHeight })
}

// ---------- 打开对话窗 ----------
function open() {
  chatOpen.value = true
  showGreet.value = false
  greeting.value = timeGreet()
  scrollToBottom()
}

onMounted(() => {
  loadSessions()
  loadDishIndex()
  greeting.value = timeGreet()
  showGreet.value = true
  setTimeout(() => { if (!chatOpen.value) showGreet.value = false }, 8000)
  idleTimer = setInterval(idleChatter, 100000)
})

onBeforeUnmount(() => { if (idleTimer) clearInterval(idleTimer); if (typeTimer) clearInterval(typeTimer) })
</script>

<style scoped>
.mascot {
  position: fixed;
  z-index: 3000;
}

/* ---- 小人按钮（容器已带拖动位置） ---- */
.doll {
  display: block;
  border: none;
  background: transparent;
  padding: 0;
  cursor: grab;
  touch-action: none;
  user-select: none;
  transition: transform 0.25s cubic-bezier(0.34, 1.56, 0.64, 1), opacity 0.25s;
  filter: drop-shadow(0 8px 16px rgba(147, 151, 122, 0.45));
  animation: doll-float 3.4s ease-in-out infinite;
}
.doll:hover { transform: scale(1.12) rotate(-4deg); }
.doll:active { cursor: grabbing; }
.doll.hop { animation: doll-hop 0.5s ease; }
/* 聊天窗打开时：小人缩小让位，不遮挡聊天记录 */
.mascot.open .doll {
  transform: scale(0.55);
  opacity: 0.85;
  animation: none;
}
@keyframes doll-float {
  0%, 100% { translate: 0 0; }
  50% { translate: 0 -7px; }
}
@keyframes doll-hop {
  0%, 100% { scale: 1 1; }
  40% { scale: 0.92 1.12; translate: 0 -14px; }
  70% { scale: 1.08 0.9; translate: 0 0; }
}
.eye { transform-origin: center; animation: blink 4.6s infinite; }
@keyframes blink {
  0%, 94%, 100% { transform: scaleY(1); }
  97% { transform: scaleY(0.1); }
}
.arm-left { transform-origin: 22px 70px; animation: wave 2.6s ease-in-out infinite; }
@keyframes wave {
  0%, 55%, 100% { transform: rotate(0); }
  65% { transform: rotate(-38deg); }
  75% { transform: rotate(-14deg); }
  85% { transform: rotate(-34deg); }
}

/* ---- 打招呼气泡 ---- */
.greet-bubble {
  position: absolute;
  right: 76px;
  bottom: 22px;
  display: flex;
  align-items: center;
  white-space: nowrap;
  cursor: pointer;
  animation: greet-in 0.5s cubic-bezier(0.22, 1, 0.36, 1);
}
@keyframes greet-in {
  from { opacity: 0; transform: translateX(14px); }
}
.greet-text {
  padding: 9px 14px;
  border-radius: 14px;
  border-bottom-right-radius: 4px;
  font-size: 13px;
  color: #5e5f4e;
  background: #fff;
  box-shadow: 0 6px 18px rgba(147, 151, 122, 0.3);
}
.greet-tail {
  width: 10px; height: 10px;
  margin-left: -3px;
  background: #fff;
  clip-path: polygon(0 0, 100% 50%, 0 100%);
  box-shadow: 4px 2px 8px rgba(147, 151, 122, 0.12);
}

/* ---- 对话窗口 ---- */
.chat-window {
  position: absolute;
  right: 0;
  bottom: 82px;
  width: 350px;
  display: flex;
  flex-direction: column;
  border-radius: 18px;
  overflow: hidden;
  background: #fdfbf5;
  box-shadow: 0 18px 48px rgba(94, 95, 78, 0.3);
}
.chat-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 12px 14px;
  background: linear-gradient(120deg, #93977a 0%, #a4ab8d 100%);
  color: #fff;
}
.chat-title { display: flex; align-items: center; gap: 10px; }
.chat-avatar {
  display: grid; place-items: center;
  width: 36px; height: 36px;
  border-radius: 50%;
  background: #fff8ec;
  font-size: 18px;
}
.chat-name { font-weight: 600; font-size: 14px; }
.chat-status { font-size: 11px; opacity: 0.85; }
.chat-tools { display: flex; gap: 4px; align-items: center; }
.chat-tool {
  border: none; background: transparent;
  color: #fff; font-size: 14px; cursor: pointer;
  opacity: 0.8; transition: opacity 0.2s;
  padding: 2px 5px;
}
.chat-tool:hover { opacity: 1; }

/* 历史面板遮罩（点击空白处关闭） */
.hist-mask {
  position: absolute;
  inset: 0;
  z-index: 4;
}
/* 历史会话侧滑面板 */
.hist-panel {
  position: absolute;
  top: 0;
  left: 0;
  bottom: 0;
  width: 240px;
  background: #f8f6ec;
  box-shadow: 6px 0 20px rgba(94, 95, 78, 0.18);
  padding: 12px;
  overflow-y: auto;
  z-index: 5;
}
.hist-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  font-weight: 700;
  font-size: 13px;
  color: #5e5f4e;
  margin-bottom: 10px;
}
.hist-close {
  border: none;
  background: transparent;
  color: #7d8168;
  font-size: 18px;
  line-height: 1;
  cursor: pointer;
  padding: 2px 8px;
  border-radius: 8px;
  transition: all 0.15s;
}
.hist-close:hover { background: #e3e6d0; color: #4f5040; }
.hist-item {
  display: flex;
  align-items: center;
  gap: 4px;
  padding: 9px 6px 9px 10px;
  border-radius: 10px;
  cursor: pointer;
  transition: background 0.15s;
  margin-bottom: 6px;
}
.hist-item:hover { background: #eeeadd; }
.hist-item.active { background: #e3e6d0; }
.hi-main { flex: 1; min-width: 0; }
.hi-title {
  font-size: 13px;
  color: #4f5040;
  font-weight: 600;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.hi-meta { font-size: 11px; color: #9b9d84; margin-top: 3px; }
/* hover 显示删除按钮 */
.hi-del {
  flex: none;
  border: none;
  background: transparent;
  font-size: 13px;
  cursor: pointer;
  opacity: 0;
  padding: 3px 4px;
  border-radius: 6px;
  transition: opacity 0.15s, background 0.15s;
}
.hist-item:hover .hi-del { opacity: 0.75; }
.hi-del:hover { opacity: 1 !important; background: #f3ded6; }
.hist-slide-enter-active, .hist-slide-leave-active { transition: transform 0.25s ease, opacity 0.25s; }
.hist-slide-enter-from, .hist-slide-leave-to { transform: translateX(-100%); opacity: 0; }

/* 查看历史会话提示条 */
.viewing-tip {
  padding: 6px 14px;
  font-size: 11.5px;
  color: #8a6d3b;
  background: #f6efdc;
  border-bottom: 1px dashed #e3d9bd;
}
/* 消息区 */
.chat-body {
  height: 280px;
  overflow-y: auto;
  padding: 12px;
  display: flex;
  flex-direction: column;
  gap: 10px;
}
/* 细浅色圆角滚动条 */
.chat-body::-webkit-scrollbar { width: 4px; }
.chat-body::-webkit-scrollbar-track { background: transparent; }
.chat-body::-webkit-scrollbar-thumb {
  background: #d6d5c2;
  border-radius: 4px;
}
.chat-body::-webkit-scrollbar-thumb:hover { background: #c2c1ae; }
.empty-tip {
  margin: auto;
  text-align: center;
  color: #8a8b7a;
  font-size: 13px;
}
.et-emoji { font-size: 34px; margin-bottom: 8px; }
.msg { display: flex; }
.msg.user { justify-content: flex-end; }
.bubble {
  max-width: 80%;
  padding: 9px 12px;
  border-radius: 14px;
  font-size: 13px;
  line-height: 1.55;
  color: #4f5040;
  background: #eceada;
  border-bottom-left-radius: 4px;
  word-break: break-word;
}
.bubble :deep(b) { color: #4a4c3a; }
.bubble :deep(code) {
  background: #fffdf2;
  padding: 1px 5px;
  border-radius: 5px;
  font-size: 12px;
}
.msg.user .bubble {
  color: #fff;
  background: #93977a;
  border-bottom-left-radius: 14px;
  border-bottom-right-radius: 4px;
}
.bubble.typing .dot {
  display: inline-block;
  margin-left: 3px;
  animation: dot-blink 1.2s infinite;
}
.bubble.typing .dot:nth-child(2) { animation-delay: 0.2s; }
.bubble.typing .dot:nth-child(3) { animation-delay: 0.4s; }
@keyframes dot-blink { 0%, 60% { opacity: 0.3; } 30% { opacity: 1; } }

/* 菜品推荐微型卡片 */
.dish-mini {
  display: flex;
  align-items: center;
  gap: 10px;
  background: #fff;
  border: 1px solid #e7e4d2;
  border-radius: 12px;
  padding: 8px;
  max-width: 88%;
  box-shadow: 0 3px 10px rgba(147, 151, 122, 0.12);
}
.dish-mini img {
  width: 54px;
  height: 44px;
  object-fit: cover;
  border-radius: 8px;
  flex: none;
}
.dm-info { flex: 1; min-width: 0; }
.dm-name {
  font-size: 13px;
  font-weight: 600;
  color: #4f5040;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.dm-meta { font-size: 11.5px; color: #9b9d84; margin-top: 2px; }

/* 快捷问题：横向滑动紧凑气泡 */
.chat-quick {
  display: flex;
  gap: 6px;
  padding: 0 12px 10px;
  overflow-x: auto;
  scrollbar-width: none;
}
.chat-quick::-webkit-scrollbar { display: none; }
.chat-quick button {
  flex: none;
  border: 1px solid #cfd3b8;
  background: #f4f2e6;
  color: #7d8168;
  font-size: 12px;
  padding: 4px 11px;
  border-radius: 999px;
  cursor: pointer;
  transition: all 0.2s;
  white-space: nowrap;
}
.chat-quick button:hover { background: #93977a; color: #fff; border-color: #93977a; }

/* 输入区：加宽 + 附件占位 */
.chat-input {
  display: flex;
  align-items: center;
  gap: 8px;
  padding: 10px 12px;
  border-top: 1px solid #eceada;
  background: #fbf9f1;
}
.hidden-file-input { display: none; }
.attach-btn {
  flex: none;
  border: none;
  background: transparent;
  font-size: 16px;
  cursor: not-allowed;
  opacity: 0.55;
  padding: 2px;
}
.attach-btn.attach-btn-active {
  cursor: pointer;
  opacity: 0.8;
  transition: opacity 0.15s, transform 0.15s;
}
.attach-btn.attach-btn-active:hover { opacity: 1; transform: scale(1.12); }

/* 待发送附件预览条 */
.pending-bar {
  display: flex;
  gap: 8px;
  padding: 8px 12px 0;
  overflow-x: auto;
  scrollbar-width: none;
  background: #fbf9f1;
  border-top: 1px solid #eceada;
}
.pending-bar::-webkit-scrollbar { display: none; }
.pending-item {
  position: relative;
  flex: none;
}
.pending-thumb {
  width: 54px;
  height: 54px;
  object-fit: cover;
  border-radius: 10px;
  border: 1px solid #ddd8c4;
  background: #fff;
  display: block;
}
.pending-file {
  display: flex;
  align-items: center;
  gap: 6px;
  height: 54px;
  max-width: 160px;
  padding: 0 10px;
  border-radius: 10px;
  border: 1px solid #ddd8c4;
  background: #fff;
  font-size: 12px;
  color: #5e5f4e;
}
.pending-file-icon { font-size: 18px; flex: none; }
.pending-file-name {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.pending-del {
  position: absolute;
  top: -6px;
  right: -6px;
  width: 18px;
  height: 18px;
  border: none;
  border-radius: 50%;
  background: #8a8b7a;
  color: #fff;
  font-size: 12px;
  line-height: 18px;
  cursor: pointer;
  padding: 0;
  box-shadow: 0 2px 6px rgba(0,0,0,0.18);
}
.pending-del:hover { background: #c06a5a; }

/* 消息内附件 */
.msg-atts {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  margin-bottom: 6px;
}
.msg-atts:last-child { margin-bottom: 0; }
.msg-img {
  width: 132px;
  max-height: 132px;
  object-fit: cover;
  border-radius: 10px;
  border: 1px solid rgba(147,151,122,0.25);
  cursor: zoom-in;
  display: block;
  background: #fff;
}
.msg.user .msg-img { border-color: rgba(255,255,255,0.35); }
.att-chip {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  padding: 7px 10px;
  border-radius: 10px;
  background: #f7f5ea;
  border: 1px solid #ddd8c4;
  color: #5e5f4e;
  text-decoration: none;
  max-width: 220px;
  cursor: pointer;
}
.msg.user .att-chip {
  background: rgba(255,255,255,0.18);
  border-color: rgba(255,255,255,0.28);
  color: #fff;
}
.att-chip-no-link { cursor: default; }
.att-chip-icon { font-size: 16px; flex: none; }
.att-chip-main { min-width: 0; display: flex; flex-direction: column; }
.att-chip-name {
  font-size: 12px;
  font-weight: 600;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.att-chip-size { font-size: 10px; opacity: 0.75; margin-top: 2px; }
.att-chip-expired { opacity: 0.8; }
.msg-text { word-break: break-word; }
.msg-text-user { white-space: pre-wrap; }
.new-chat-btn {
  flex: none;
  border: none;
  background: transparent;
  font-size: 15px;
  cursor: pointer;
  opacity: 0.75;
  padding: 2px;
  transition: opacity 0.15s, transform 0.15s;
}
.new-chat-btn:hover { opacity: 1; transform: scale(1.15); }
.chat-input :deep(.el-input) { flex: 1; }

/* 出场动画 */
.mascot-pop-enter-active, .mascot-pop-leave-active {
  transition: opacity 0.24s ease, transform 0.24s cubic-bezier(0.34, 1.56, 0.64, 1);
}
.mascot-pop-enter-from, .mascot-pop-leave-to {
  opacity: 0;
  transform: translateY(14px) scale(0.92);
}
</style>

<!-- popper / message-box 默认已挂载到 body，但被 mascot(z-index:3000) 盖住，需全局提层 -->
<style>
.dudu-menu { z-index: 4000 !important; }
/* Tooltip 提示词浮于聊天窗之上 */
.dudu-tip { z-index: 9999 !important; }
/* 确认框本体 + 它的全屏半透明遮罩都提到顶层 */
.dudu-confirm { z-index: 9999 !important; }
.el-overlay:has(.dudu-confirm) {
  z-index: 9999 !important;
  background: rgba(0, 0, 0, 0.45);
}

/* 图片预览（teleport 到 body） */
.dudu-viewer {
  position: fixed;
  inset: 0;
  z-index: 10000;
  background: rgba(30, 30, 24, 0.72);
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 24px;
}
.dudu-viewer-img {
  max-width: min(92vw, 960px);
  max-height: 88vh;
  border-radius: 12px;
  box-shadow: 0 18px 50px rgba(0,0,0,0.35);
  object-fit: contain;
  background: #fff;
}
.dudu-viewer-close {
  position: absolute;
  top: 18px;
  right: 22px;
  width: 38px;
  height: 38px;
  border: none;
  border-radius: 50%;
  background: rgba(255,255,255,0.92);
  color: #4f5040;
  font-size: 22px;
  line-height: 38px;
  cursor: pointer;
  box-shadow: 0 4px 14px rgba(0,0,0,0.2);
}
.dudu-viewer-close:hover { background: #fff; transform: scale(1.05); }
</style>
