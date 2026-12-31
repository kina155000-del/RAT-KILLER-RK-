#!/usr/bin/env python3
"""Original RK rodent surface maps: clumped fur, grime and bare tail ridges.
Run this authoring utility with Pillow and numpy; Godot shares the resulting
small tileable maps across all seven species and both detail levels.
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
out=Path(__file__).resolve().parents[2]/"assets"/"characters"
rng=np.random.default_rng(74821)
N=256
def periodic_noise(rows,cols):
    a=rng.random((rows,cols))
    y=np.arange(N)*rows/N;x=np.arange(N)*cols/N
    yy=np.floor(y).astype(int);xx=np.floor(x).astype(int)
    fy=y-yy;fx=x-xx
    fy=fy*fy*(3-2*fy);fx=fx*fx*(3-2*fx)
    return (a[yy[:,None],xx]*(1-fy[:,None])*(1-fx)+a[(yy[:,None]+1)%rows,xx]*fy[:,None]*(1-fx)
            +a[yy[:,None],(xx+1)%cols]*(1-fy[:,None])*fx+a[(yy[:,None]+1)%rows,(xx+1)%cols]*fy[:,None]*fx)
def save(rgb,path):
    Image.fromarray(np.uint8(np.clip(rgb,0,255)),"RGB").save(out/path,optimize=True)
cloud=periodic_noise(7,8)
patch=periodic_noise(16,13)
clumps=periodic_noise(25,95)
strands=periodic_noise(43,128)
grain=rng.normal(0,5.0,(N,N))
v=174+cloud*38+patch*25+(clumps-.5)*34+(strands-.5)*29+grain
# Directional, matted fur strands, with darker oily clumps and pale guard hairs.
img=Image.fromarray(np.uint8(np.clip(v,0,255)),"L")
dr=ImageDraw.Draw(img)
for k in range(3400):
    x,y=rng.integers(0,N,2);length=int(rng.integers(4,19))
    dx=int(rng.integers(-3,4));shade=int(rng.integers(108,232))
    for sx in (-N,0,N):
        for sy in (-N,0,N):
            dr.line((x+sx,y+sy,x+dx+sx,y+length+sy),fill=shade,width=1)
fur=np.array(img.filter(ImageFilter.GaussianBlur(.25)),dtype=float)
grime=np.clip((cloud-.57)*1.55,0,.6)
rgb=np.stack([fur*(.99+.04*grime),fur*(.99-.05*grime),fur*(.97-.12*grime)],axis=-1)
save(rgb,"rat_fur_grimy.png")
# The tail material is local/triplanar: repeated keratin ridges and scales,
# irregularity at a smaller frequency, no blood or literal photo assets.
y,x=np.mgrid[0:N,0:N]
phase=(y/8 + .12*np.sin(x/N*2*np.pi*7))
ridge=(.5+.5*np.sin(phase*2*np.pi))**9
scale=(.5+.5*np.sin((x/12+(y//8)%2*.5)*2*np.pi))**12
bare=210-45*ridge-12*scale+periodic_noise(14,16)*22-19*cloud+grain
save(np.stack([bare*1.0,bare*.95,bare*.92],axis=-1),"rat_tail_grimy.png")
print("RK surfaces:",out/"rat_fur_grimy.png",out/"rat_tail_grimy.png")
