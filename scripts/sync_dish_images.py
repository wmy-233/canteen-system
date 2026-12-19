import os, re, subprocess, sys

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IMG_DIR = os.path.join(BASE, 'frontend', 'public', 'img')
SQL_FILE = os.path.join(BASE, 'scripts', 'dish_images.sql')

# 仅当 dish-{id}.jpg 不存在时才使用的近似兜底图（尽量同类）
FALLBACK = {
    22: '/img/dish-16.jpg',
    23: '/img/dish-1.jpg',
    24: '/img/dish-6.jpg',
    27: '/img/dish-8.jpg',
    28: '/img/dish-10.jpg',
    32: '/img/dish-7.jpg',
    37: '/img/dish-17.jpg',
    41: '/img/dish-17.jpg',
    48: '/img/dish-7.jpg',
    49: '/img/dish-15.jpg',
    52: '/img/dish-4.jpg',
    53: '/img/dish-12.jpg',
    54: '/img/dish-3.jpg',
    55: '/img/dish-10.jpg',
    56: '/img/dish-20.jpg',
}

NAMES = {
    1:'宫保鸡丁',2:'辣椒炒肉',3:'红烧排骨',4:'干煸四季豆',5:'麻婆豆腐',6:'米饭',7:'酸梅汤',8:'牛肉拉面',9:'羊肉泡馍',10:'炒刀削',
    11:'凉拌黄瓜',12:'烤肠',13:'麻辣香锅(荤)',14:'麻辣香锅(素)',15:'冰粉',16:'糖醋里脊',17:'蛋炒饭',18:'酸汤水饺',19:'卤牛肉',20:'柠檬水',
    21:'蜜汁叉烧饭',22:'脆皮烧鸭饭',23:'白切鸡饭',24:'腊肠煲仔饭',25:'卤蛋',26:'清炒时蔬',27:'兰州牛肉面',28:'大盘鸡拌面',29:'孜然羊肉',30:'酸辣凉皮',
    31:'腊汁肉夹馍',32:'古法酸梅汤',33:'西湖醋鱼',34:'东坡肉',35:'清炒虾仁',36:'干煸藕丝',37:'扬州炒饭',38:'桂花糖藕',39:'鲜肉小笼包',40:'现磨豆浆',
    41:'鸡蛋灌饼',42:'小米粥',43:'鲜肉馄饨',44:'茶叶蛋',45:'杨枝甘露',46:'双皮奶',47:'珍珠奶茶',48:'冰镇绿豆汤',49:'水果捞',50:'葡式蛋挞',
    51:'烤鸡腿',52:'蒜香烤茄子',53:'烤玉米',54:'蒜香生蚝',55:'炒方便面',56:'冰镇柠檬茶'
}

exist = set()
for f in os.listdir(IMG_DIR):
    m = re.match(r'dish-(\d+)\.jpg$', f)
    if m:
        exist.add(int(m.group(1)))

lines = [
    '-- 菜品图片映射（由 scripts/sync_dish_images.py 生成）',
    '-- 规则：有 dish-{id}.jpg 就用真实图；没有才用近似兜底图。',
    '-- 用法：把图片命名为 dish-XX.jpg 放入 frontend/public/img/，运行 python scripts/sync_dish_images.py',
    ''
]
updates = []
missing = []
for i in range(1, 57):
    if i in exist:
        img = f'/img/dish-{i}.jpg'
        note = '（真实图）'
    elif i in FALLBACK:
        img = FALLBACK[i]
        note = f'（缺真实图，近似兜底；请放入 dish-{i}.jpg）'
        missing.append(i)
    else:
        img = f'/img/dish-{i}.jpg'
        note = '（缺文件）'
        missing.append(i)
    name = NAMES.get(i, '')
    lines.append(f"UPDATE dish SET image='{img}' WHERE id={i};  -- {name}{note}")
    updates.append(f"UPDATE dish SET image='{img}' WHERE id={i};")

with open(SQL_FILE, 'w', encoding='utf-8') as f:
    f.write('\n'.join(lines) + '\n')

print(f'已生成 {SQL_FILE}')
print(f'缺少真实图的菜品({len(missing)}个):')
for i in missing:
    print(f'  {i} {NAMES.get(i,"")} -> frontend/public/img/dish-{i}.jpg')

# 可选：直接应用到本地 docker mysql
if '--apply' in sys.argv:
    sql = '\n'.join(updates) + '\n'
    cmd = ['docker', 'exec', '-i', 'canteen-mysql', 'mysql', '-uroot', '-p123456', '--default-character-set=utf8mb4', 'canteen']
    r = subprocess.run(cmd, input=sql, text=True, capture_output=True)
    if r.returncode == 0:
        print('已应用到本地数据库 canteen。')
    else:
        print('应用到数据库失败：', r.stderr.strip() or r.stdout.strip())
