// 从 Bing 图片搜索按菜名抓真实照片，下载到 frontend/public/img/
// 运行：node scripts/fetch-images.mjs            (下载全部 1-56)
//      node scripts/fetch-images.mjs 21 56      (只下载 21-56)
import { mkdir, writeFile } from 'node:fs/promises'
import path from 'node:path'

const DISHES = [
  [1, '宫保鸡丁 家常菜'],
  [2, '辣椒炒肉 湘菜'],
  [3, '红烧排骨'],
  [4, '干煸四季豆'],
  [5, '麻婆豆腐'],
  [6, '白米饭 一碗'],
  [7, '酸梅汤 饮品'],
  [8, '兰州牛肉拉面'],
  [9, '羊肉泡馍'],
  [10, '炒刀削面'],
  [11, '凉拌黄瓜'],
  [12, '烤肠'],
  [13, '麻辣香锅'],
  [14, '素食麻辣香锅'],
  [15, '冰粉 甜品'],
  [16, '糖醋里脊'],
  [17, '蛋炒饭'],
  [18, '酸汤水饺'],
  [19, '卤牛肉 凉菜'],
  [20, '柠檬水 饮品'],
  [21, '蜜汁叉烧饭'],
  [22, '脆皮烧鸭饭'],
  [23, '白切鸡饭'],
  [24, '腊肠煲仔饭'],
  [25, '卤蛋'],
  [26, '清炒时蔬'],
  [27, '兰州牛肉面 汤面'],
  [28, '大盘鸡拌面'],
  [29, '孜然羊肉'],
  [30, '酸辣凉皮'],
  [31, '腊汁肉夹馍'],
  [32, '古法酸梅汤 饮品'],
  [33, '西湖醋鱼'],
  [34, '东坡肉 红烧肉'],
  [35, '清炒虾仁'],
  [36, '干煸藕丝'],
  [37, '扬州炒饭'],
  [38, '桂花糖藕'],
  [39, '鲜肉小笼包'],
  [40, '现磨豆浆'],
  [41, '鸡蛋灌饼'],
  [42, '小米粥'],
  [43, '鲜肉馄饨'],
  [44, '茶叶蛋'],
  [45, '杨枝甘露'],
  [46, '双皮奶'],
  [47, '珍珠奶茶'],
  [48, '冰镇绿豆汤'],
  [49, '水果捞'],
  [50, '葡式蛋挞'],
  [51, '烤鸡腿'],
  [52, '蒜香烤茄子'],
  [53, '烤玉米'],
  [54, '蒜蓉烤生蚝'],
  [55, '炒方便面'],
  [56, '冰镇柠檬茶'],
]

// 只下载指定范围：node scripts/fetch-images.mjs 21 56
const argStart = Number(process.argv[2] || 1)
const argEnd = Number(process.argv[3] || 999)
const targets = DISHES.filter(([id]) => id >= argStart && id <= argEnd)

const OUT = path.resolve('frontend/public/img')
await mkdir(OUT, { recursive: true })

const UA = { 'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/126 Safari/537.36' }
const results = []

for (const [id, q] of targets) {
  try {
    const searchUrl = `https://www.bing.com/images/search?q=${encodeURIComponent(q + ' 美食')}&form=HDRSC2&first=1`
    const page = await (await fetch(searchUrl, { headers: UA })).text()
    const m = page.match(/class="iusc"[^>]*? m="([^"]+)"/)
    if (!m) { console.log(id, q, 'NO RESULT'); results.push([id, null]); continue }
    const meta = JSON.parse(m[1].replace(/&quot;/g, '"').replace(/&amp;/g, '&'))
    let url = (meta.turl || '').replace(/w=\d+/, 'w=640').replace(/h=\d+/, 'h=480')
    if (!url && meta.murl) url = meta.murl
    if (!url) { console.log(id, q, 'NO URL'); results.push([id, null]); continue }
    const img = await fetch(url, { headers: { 'User-Agent': UA['User-Agent'], Referer: 'https://www.bing.com/' } })
    if (!img.ok) { console.log(id, q, 'DL FAIL', img.status); results.push([id, null]); continue }
    const buf = Buffer.from(await img.arrayBuffer())
    if (buf.length < 4000) { console.log(id, q, 'TOO SMALL', buf.length); results.push([id, null]); continue }
    await writeFile(path.join(OUT, `dish-${id}.jpg`), buf)
    console.log(id, q, 'OK', buf.length, 'bytes')
    results.push([id, `/img/dish-${id}.jpg`])
    await new Promise(r => setTimeout(r, 300))
  } catch (e) {
    console.log(id, q, 'ERROR', e.message)
    results.push([id, null])
  }
}

console.log('\n---- SQL ----')
const lines = results.filter(r => r[1]).map(([id, p]) => `UPDATE dish SET image='${p}' WHERE id=${id};`)
lines.forEach(l => console.log(l))
await writeFile(`scripts/dish_images_${argStart}_${argEnd}.sql`, lines.join('\n') + '\n')
console.log(`\nSQL saved to scripts/dish_images_${argStart}_${argEnd}.sql`)
