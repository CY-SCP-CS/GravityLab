"""生成 FPGA 只读字库和界面图块。只有改文字或布局时才需要 Python 3 和 Pillow。"""
import argparse
import re
from pathlib import Path
from functools import lru_cache

root = Path(__file__).resolve().parents[1]
assets = root/'assets'
assets.mkdir(exist_ok=True)


def pack_rows():
    # 按首次出现顺序编号。不改变原行内的像素顺序，包含未使用图块的补零行。
    rows = (assets/'ui_tiles.hex').read_text(encoding='ascii').split()
    if len(rows) != 8192 or not all(re.fullmatch(r'[0-9a-fA-F]{8}', row) for row in rows):
        raise ValueError('ui_tiles.hex must contain 8192 rows of 8 hex digits')
    rows = [int(row, 16) for row in rows]
    # 行号的最高位选 ROM。把列号并入地址，直接读 4 位颜色，不用先读出整行再选列。
    split = 2048
    capacity = split + 512
    dictionary = list(dict.fromkeys(rows))
    if len(dictionary) > capacity:
        raise ValueError(f'{len(dictionary)} unique rows exceed {capacity}; resize both the RTL and packer')
    lookup = {row: i for i, row in enumerate(dictionary)}
    indices = ''.join(f'{lookup[row]:03x}\n' for row in rows)
    (assets/'ui_row_index.hex').write_bytes(indices.encode('ascii'))

    def write_pixels(name, bank):
        # 原图块的最低半字节是最左边像素；按 x=0..7 递增存储。
        pixels = ''.join(' '.join(f'{row:08x}'[::-1]) + '\n' for row in bank)
        (assets/name).write_bytes(pixels.encode('ascii'))

    padded = dictionary + [0] * (capacity - len(dictionary))
    write_pixels('ui_row_dict.hex', padded[:split])
    write_pixels('ui_row_tail.hex', padded[split:])
    print(f'UI rows: {len(rows)} -> {len(dictionary)} unique ({capacity} slots)')


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--pack-only', action='store_true', help='只压缩已有 ui_tiles.hex，不重新绘制字体')
if parser.parse_args().pack_only:
    pack_rows()
    raise SystemExit(0)

from PIL import Image, ImageDraw, ImageFont

# 4 位图块索引对应 RGB565，动态球面单独着色。
colors = ['091322','101f34','172c44','24425c','405d74','7494ac','acc7dc','f3faff',
          '38f2cd','188777','68baff','bda6ff','ff9853','ffd468','ff6378','114340']
bg,panel,raised,edge,rule,gray,soft,white,mint,teal,blue,lilac,orange,gold,red,green=range(16)
zh='msyh.ttc'
bold='msyhbd.ttc'
en='segoeuib.ttf'
mono='consolab.ttf'
@lru_cache(None)
def font(name,size):
    return ImageFont.truetype('C:/Windows/Fonts/'+name,size)
def canvas(w,h,fill=bg):
    global im,d
    im=Image.new('L',(w,h),fill)
    d=ImageDraw.Draw(im)
    d.fontmode='1'
def label(x,y,s,c=white,size=14,face=zh):
    f=font(face,size)
    l,t,r,b=f.getbbox(s)
    # 字模用三档中间色柔化斜边；暗色键帽文字保留实心笔画。
    if c==bg:
        d.text((x-(r+l)//2,y-(t+b)//2),s,c,font=f)
        return
    mask=f.getmask(s,mode='L')
    w,h=mask.size
    for j in range(h):
        for i in range(w):
            a=mask[j*w+i]
            if a<38: continue
            ink=c
            if a<92: ink=rule
            elif a<165: ink=teal if c==mint else gray
            elif a<214 and c==white: ink=soft
            im.putpixel((x-w//2+i,y-h//2+j),ink)
def box(x,y,r,b,c,radius=4,line=None):
    d.rounded_rectangle((x,y,r,b),radius,fill=c,outline=line)

# 去除重复的 8x8 图块。显存只存图块编号，无需整帧缓存。
tiles={}
maps=[0]*4096
used=set()
def record(start):
    a=start
    for y in range(0,im.height,8):
        for x in range(0,im.width,8):
            tile=im.crop((x,y,x+8,y+8)).tobytes()
            assert max(tile)<16 and a not in used
            maps[a]=tiles.setdefault(tile,len(tiles))
            used.add(a)
            a+=1
def heading(title):
    d.rectangle((0,0,319,31),panel)
    d.ellipse((10,6,28,24),outline=teal,width=2)
    d.line((7,21,30,10),mint,2)
    d.ellipse((15,11,23,19),mint)
    d.ellipse((26,7,30,11),gold)
    label(83,15,'GravityLab',white,17,en)
    d.line((134,9,134,22),edge)
    label(166,15,title,soft,14,bold)
    d.line((0,31,319,31),edge)
    d.rectangle((0,184,319,207),panel)
    d.line((160,189,160,202),edge)
    label(239,196,'核心板 KEY4 复位',soft,13,zh)
def buttons(items):
    for i,(key,action,c) in enumerate(items):
        if len(items)==4:
            x=i*80+2
            box(x,2,x+75,29,raised,5,edge)
            box(x+4,6,x+34,25,c,4)
            label(x+19,16,key,bg,13,en)
            label(x+54,16,action,white,14,bold)
            continue
        x=i*104+6
        box(x,2,x+99,29,raised,5,edge)
        box(x+5,6,x+35,25,c,4)
        label(x+20,16,key,bg,13,en)
        label(x+67,16,action,white,14,bold)
def footer(items):
    global im,d
    old=im
    canvas(320,32)
    buttons(items)
    old.paste(im,(0,208))
    im=old
    d=ImageDraw.Draw(im)
    d.fontmode='1'

canvas(320,240)
heading('实时')
# 滚动区，细点阵、中心靶环、刻度与角线。
for y in range(44,184,16):
    for x in range(16,320,16): d.point((x,y),edge)
for rad in (24,48):
    d.ellipse((160-rad,108-rad,160+rad,108+rad),outline=raised)
for x in range(8,319,8):
    length=4 if x%40==0 else 1
    d.line((x,32,x,32+length),rule)
    d.line((x,183,x,183-length),rule)
for y in range(44,182,8):
    length=5 if (y-108)%32==0 else 2
    d.line((0,y,length,y),rule)
    d.line((319,y,319-length,y),rule)
for x,dx in [(0,1),(319,-1)]:
    for y,dy in [(32,1),(183,-1)]:
        d.line((x,y,x+dx*11,y),mint,2)
        d.line((x,y,x,y+dy*10),mint,2)
for a in (-1,1):
    d.line((160+a*12,108,160+a*19,108),teal)
    d.line((160,108+a*12,160,108+a*19),teal)
d.ellipse((158,106,162,110),outline=teal)
label(19,196,'X',mint,14,en)
label(99,196,'Y',blue,14,en)
d.line((76,190,76,201),edge)
footer([('K1','校准',mint),('K2','回中',blue),('K3','实验',gold),('K9','沙箱',lilac)])
record(0)

canvas(320,240)
heading('实验')
d.rectangle((168,188,315,205),panel)
planets=[('月球','17%',lilac),('火星','38%',orange),('地球','100%',mint)]
for i,(name,pct,c) in enumerate(planets):
    x=56+i*104
    box(x-48,36,x+47,182,panel,7,edge)
    d.line((x-36,37,x+35,37),c,2)
    label(x-19,53,name,c,15,bold)
    label(x+19,53,pct,soft,13,en)
    d.line((x-36,66,x+35,66),edge)
    for y in range(76,146,7): d.line((x,y,x,y+2),rule)
    for y in range(78,148,12):
        d.line((x-31,y,x-27,y),edge)
        d.line((x+27,y,x+31,y),edge)
    d.line((x-31,153,x+31,153),rule)
    d.line((x-14,153,x+14,153),c)
    d.rectangle((x-14,171,x-12,173),white)
    label(x+28,169,'s',c,14,en)
trial_keys=[('K2','起跑',mint),('K3','迷宫',blue),('K4','选星',gold),('K9','换项',lilac)]
footer(trial_keys)
record(1200)
states=[('传感器正常',mint),('正在校准',gold),('校准成功',mint),('传感器异常',red),
        ('校准超时',red),('拨码模拟',blue),('已回中',mint),('已复位',blue),
        ('等待起跑',gold),('实验进行中',blue),('实验完成',mint),('正在连接',gold),('手机控制',mint)]
for i,(s,c) in enumerate(states):
    canvas(128,32,panel)
    d.line((0,31,127,31),edge)
    box(6,4,120,26,bg,10)
    d.ellipse((15,12,21,18),c)
    label(69,15,s,c,14,bold)
    if i==12: record(3760)
    else: record(2400+64*i)
for i,(name,_,c) in enumerate(planets[::-1]):
    canvas(160,24,panel)
    label(43,12,'当前查看',soft,13)
    d.polygon([(83,8),(88,12),(83,16)],c)
    label(113,12,name,c,14,bold)
    record(3168+i*60)
canvas(320,32)
buttons([('SW3','换轴',mint),('K2','回中',blue),('K3','实验',gold),('K9','沙箱',lilac)])
record(3360)
canvas(320,32)
buttons([('K2','重跑',mint)]+trial_keys[1:])
im=im.crop((0,0,80,32))
record(3944)
for i,text in enumerate(('自由落体 · 用时','弹簧振子 · 周期','45° 斜面 · 用时','单摆 · 周期')):
    canvas(128,16,panel)
    # 单色实心字与 HUD 同风格，避免为四个实验新增抗锯齿字典页。
    face=font(bold,14)
    l,t,r,b=face.getbbox(text)
    d.text((64-(l+r)//2,8-(t+b)//2),text,gold,font=face)
    record(3600+32*i)
for i,c in enumerate('0123456789-'):
    canvas(8,16,panel)
    label(4,8,c,white,14,mono)
    record(3520+i*2)
    canvas(16,16,panel)
    label(8,8,c,white,17,mono)
    record(3552+i*4)

# 迷宫上下各留 24 像素，中间 6 行地图不使用字库。
canvas(320,16,panel)
label(76,8,'关',mint,13,bold)
label(112,8,'用时',soft,13,bold)
d.rectangle((163,12,165,14),white)
label(193,8,'s',mint,14,en)
label(244,8,'碰撞',soft,13,bold)
record(3824)
# 迷宫底栏改由共用 HUD 生成，不再存静态按键图块。
canvas(40,16,panel)
label(20,8,'离线',red,14,bold)
record(3934)
for a,s,c in [(4064,'迷宫',blue),(4074,'陷阱',red),(4084,'通关',mint),(3348,'校准',gold)]:
    canvas(40,16,panel)
    label(20,8,s,c,14,bold)
    record(a)
# 16 个 32×16 单色标签共占一个 M9K。第 1 项专用于榜单右栏。
labels=['暂停','名次','回溯','','','回放','编辑','榜单','榜单','榜单','存入','已存','失败','','','']
with (assets/'labels.hex').open('w', encoding='ascii', newline='\n') as f:
    for s in labels:
        canvas(32,16,0)
        face=font(bold,14)
        l,t,r,b=face.getbbox(s)
        d.text((16-(r+l)//2,8-(t+b)//2),s,255,font=face)
        for y in range(16):
            bits=sum((im.getpixel((x,y))>0)<<x for x in range(32))
            print('%08x'%bits,file=f)
print('tile count',len(tiles),'map entries',len(used))
assert len(tiles)<=1024
with (assets/'ui_map.mem').open('w', encoding='ascii', newline='\n') as f:
    for n in maps:print(format(n,'010b'),file=f)
with (assets/'ui_tiles.hex').open('w', encoding='ascii', newline='\n') as f:
    for t in tiles:
        for y in range(8):
            print(''.join('%x'%k for k in reversed(t[y*8:y*8+8])),file=f)
    for _ in range((1024-len(tiles))*8):print('00000000',file=f)
pack_rows()
with (assets/'palette.hex').open('w', encoding='ascii', newline='\n') as f:
    for c in colors:
        r,g,b=bytes.fromhex(c)
        print('%04x'%((r>>3)*2048+(g>>2)*32+(b>>3)),file=f)



# 仅将 LCD 的 64 个归一化档位映射为示意图坐标。计时、到达判断均在 RTL。
# 每条记录：高字节为相对列中心的 X 或弹簧节距，低字节为 Y。共 1 块 M9K。
def build_apparatus():
    import math
    words = [0]*512
    for i in range(64):
        phase = 2*math.pi*i/63
        index = (81+i) % 64   # lcd_window 的原显示范围为 81..144
        def emit(page, x, y):
            assert -128 <= x <= 127 and 80 <= y <= 145
            words[page*64+index] = ((x & 255) << 8) | y
        # 45° 光滑斜面；小角度单摆的图示摆长 64，初始角 15°。
        emit(2, i-32, 81+i)
        angle = math.radians(15)*math.cos(phase)
        emit(3, round(64*math.sin(angle)), 74+round(64*math.cos(angle)))
        # 同一质量、劲度与振幅。竖直弹簧静伸长 g/(k/m)，图示放大 1.8 倍。
        for lane, g in enumerate((242,558,1468)):
            equilibrium = 104+1.8*g/65536*(160/(2*math.pi))**2
            y = round(equilibrium-12*math.cos(phase))
            emit(4+lane,round(3*256/(y-74)),y)
    (assets/'apparatus.hex').write_bytes(''.join(f'{w:04x}\n' for w in words).encode('ascii'))


build_apparatus()
