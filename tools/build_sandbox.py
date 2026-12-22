"""生成沙箱和迷宫共用的 32×16 字模及操作提示表。"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

assets = Path(__file__).resolve().parents[1] / 'assets'
# 8/16/24 开始的三组和 32~47 的参数值由 RTL 用当前设置索引。
labels = [
    '沙箱','编辑','调参','运行','暂停','校准','工具','重力',
    '擦除','墙体','冰面','泥地','弹板','右推','起点','_',
    '倾斜','零重','月球','火星','地球','旋钮','选格','按下',
    '初速X','初速Y','摩擦','弹性','阻力','时标','放置','切项',
    '0','+1','-2','-1','无','低','中','高',
    '0%','50%','75%','100%','¼×','½×','1×','2×',
    'K2','K3','K4','K5','K6','K7','K8','K9',
    'K12','退出','设锚','移锚','删锚','返回','重开','继续',
    '单步','剪线','重连','改值','实时','重来','换关','回溯',
    '排名','选帧','回放','切墙','完成','下页','SW3','换轴',
]
assert len(set(labels)) == len(labels) == 80
font = ImageFont.truetype('C:/Windows/Fonts/msyhbd.ttc', 14)
rows = []
for label in labels:
    image = Image.new('1', (32,16))
    draw = ImageDraw.Draw(image)
    face = font if font.getlength(label)<=32 else font.font_variant(size=12)
    x,y,r,b = draw.textbbox((0,0),label,font=face)
    if label != '_':
        draw.text((16-(r+x)//2,8-(b+y)//2),label,fill=1,font=face)
    for y in range(16):
        rows.append(' '.join(str(image.getpixel((x,y))) for x in range(32))+'\n')
# 64 + 16 个标签，分别映射到 4 + 1 块 M9K。
(assets/'sandbox_hud.mem').write_bytes(''.join(rows[:1024]).encode('ascii'))
(assets/'hud_extra.mem').write_bytes(''.join(rows[1024:]).encode('ascii'))

# 每页 10 个可见槽，10~11 用于拨码模拟时替换迷宫第一对提示。
# bit7 标出沙箱绳索操作；120~123 由 RTL 替换为动态标签编号。
codes = {s:i for i,s in enumerate(labels)}
codes.update({'$tool':120, '$gravity':121, '$item':122, '$value':123})

def layout(page):
    if page < 32:
        fourth, status = page >> 4, page & 15
        if status == 0: return 'K2 重来 K3 实时 K5 继续 K6 回溯 K12 排名'
        if status == 2: return 'K2 重来 K3 实时 旋钮 选帧 K7 继续 K8 回放'
        if status == 5: return 'K2 重来 K3 实时 K7 继续 K6 回溯 K8 回放'
        if status == 6: return '_ _ K3 实时 旋钮 选格 按下 切墙 K9 完成'
        if status in (7,8,9):
            return 'K2 重来 K3 实时 _ _ _ _ K12 ' + ('退出' if status==9 else '下页')
        if status in (1,10): return '_ _ _ _ _ _ _ _ _ _'  # 校准或写入时等待
        if status == 15: return 'K2 重来 K3 实时 K4 换关 K12 排名 K8 回放'
        return 'K2 重来 K3 实时 K4 换关 K5 暂停 ' + ('K9 编辑' if fourth else 'K6 回溯')

    footer, edit, sub, pin, tied = (page & (1<<n) for n in range(4,-1,-1))
    if edit and sub:
        if footer: return 'K3 退出 _ _ _ _ K12 返回 K9 运行'
        return '沙箱 调参 旋钮 改值 按下 切项 $item $value _ _'
    if edit:
        if not footer: return '沙箱 编辑 工具 $tool 旋钮 选格 按下 放置 K12 调参'
        rope = 'K6 移锚 K8 删锚' if pin else 'K6 设锚 _ _'
        return f'K3 退出 K4 工具 {rope} K9 运行'
    if footer:
        actions = 'K5 继续 K7 单步' if sub else 'K5 暂停 旋钮 改值'
        return f'K3 退出 K2 重开 {actions} K9 编辑'
    action = ('K8 剪线' if tied else 'K6 重连') if pin else '按下 切项'
    state = '暂停' if sub else '运行'
    return f'沙箱 {state} K4 重力 $gravity _ $item $value {action}'

pages = []
for page in range(64):
    words = layout(page).split()
    assert len(words) == 10
    alternate = ['SW3','换轴'] if words[4:6]==['K4','换关'] and words[6]=='K5' else words[:2]
    for i,word in enumerate(words + alternate + ['_']*4):
        rope = page>=32 and i<10 and words[i & ~1] in ('K6','K8')
        pages.append(f'{codes[word] | (128 if rope else 0):02x}\n')
(assets/'hud_layout.hex').write_bytes(''.join(pages).encode('ascii'))
