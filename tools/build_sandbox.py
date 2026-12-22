"""Build the single-bit sandbox HUD (64 labels, 32×16, four M9K)."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

labels = [
    '沙箱','编辑','调参','运行','暂停','校准','工具','重力',
    '擦除','墙体','冰面','泥地','弹板','右推','起点','',
    '倾斜','零重','月球','火星','地球','','','',
    '初速X','初速Y','摩擦','弹性','阻力','时标','K15','切项',
    '0','+1','-2','-1','无','低','中','高',
    '0%','50%','75%','100%','¼×','½×','1×','2×',
    'K3','退出','K4','工具','K7','放置','K9','运行',
    'K12','调参','K5','暂停','重置','K2','参数','切换',
]
font=ImageFont.truetype('C:/Windows/Fonts/msyhbd.ttc',14)
rows=[]
for label in labels:
    image=Image.new('1',(32,16))
    draw=ImageDraw.Draw(image)
    face=font if font.getlength(label)<=32 else font.font_variant(size=12)
    x,y,r,b=draw.textbbox((0,0),label,font=face)
    draw.text((16-(r+x)//2,8-(b+y)//2),label,fill=1,font=face)
    for y in range(16):
        rows.append(''.join(str(image.getpixel((x,y))) for x in range(32)))
assert len(rows)==1024
(Path(__file__).resolve().parents[1]/'assets/sandbox_hud.mem').write_bytes(
    ''.join(' '.join(row)+'\n' for row in rows).encode('ascii'))
