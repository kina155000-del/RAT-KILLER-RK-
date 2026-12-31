"""Pack original cover illustrations and hand-designed title/spine artwork.
Source is the ImageGen atlas of fictional series; no outside cover scans.
Produces one shared 1024px texture (12 illustrated covers + 12 spines).
"""
from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[1]
out=ROOT/'assets/house/collector_atlas.png'
src=Image.open(sys.argv[1]).convert('RGB')
titles=['SKYWARD','NIGHT SIGNAL','HOLLOW','BLUE TIDE','NOVA','EMBER','CAT DAYS','ORBIT','THORNS','ALBA','ECHO','MOSS']
palette=['#BC4C23','#252B45','#643747','#20788C','#47535A','#7E2525','#B68B82','#945621','#54416C','#4295AE','#303331','#355B44']
font='/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf'
small=ImageFont.truetype(font,19)
atlas=Image.new('RGB',(1024,1024),'#18191c')
for i,title in enumerate(titles):
 col,row=i%4,i//4
 cell=src.crop((round(col*src.width/4),round(row*src.height/3),round((col+1)*src.width/4),round((row+1)*src.height/3)))
 # Atlas cells are full-bleed art; add the separate title/issue strip on each spine below.
 cover=cell.resize((256,256),Image.Resampling.LANCZOS)
 atlas.paste(cover,(col*256,row*256))
 # Narrow spines use deliberately laid out text, publisher mark, issue and gilded rules.
 x0=round(i*1024/12);x1=round((i+1)*1024/12);w=x1-x0
 spine=Image.new('RGB',(w,256),palette[i]);d=ImageDraw.Draw(spine)
 d.rectangle((2,1,w-3,254),outline='#e5d7bd',width=2)
 d.rectangle((3,4,w-4,28),fill='#e6dac4')
 d.text((w//2,16),f'{i+1:02}',font=small,fill='#252628',anchor='mm')
 d.line((7,36,w-8,36),fill='#f4e7cb',width=2)
 text=Image.new('RGBA',(175,w-14),(0,0,0,0));td=ImageDraw.Draw(text)
 f=ImageFont.truetype(font,21 if len(title)<10 else 17)
 td.text((87,(w-14)//2),title,font=f,fill='#f7eddf',anchor='mm',stroke_width=1,stroke_fill='#29242a')
 text=text.rotate(90,expand=True);spine.paste(text,((w-text.width)//2,42),text)
 d.line((7,225,w-8,225),fill='#f3dfb9',width=2);d.ellipse((w//2-6,234,w//2+6,246),fill='#f4e7ce')
 atlas.paste(spine,(x0,768))
atlas.save(out,optimize=True)
print(out,atlas.size)
