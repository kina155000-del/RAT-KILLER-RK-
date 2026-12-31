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

# Real tangent-space normal maps derived from tileable height fields.
# They are sampled only at medium/high quality; low quality keeps albedo.
def normal(height, strength, path):
    gx=(np.roll(height,-1,1)-np.roll(height,1,1))*strength
    gy=(np.roll(height,-1,0)-np.roll(height,1,0))*strength
    normal=np.stack([-gx,-gy,np.ones_like(gx)],axis=-1)
    normal/=np.linalg.norm(normal,axis=-1,keepdims=True)
    save((normal*.5+.5)*255,path)
normal((fur-174)/255,3.3,"rat_fur_normal.png")
normal((bare-200)/255,4.5,"rat_tail_normal.png")

# Organic, feathered ground mark for the fictional game's impact effects.
# Alpha is irregular and layered, not a solid round disk; deterministic source.
N2=256
yy,xx=np.mgrid[0:N2,0:N2]
x=(xx-N2/2)/(N2/2); y=(yy-N2/2)/(N2/2)
a=np.arctan2(y,x); rr=np.sqrt(x*x+(y*1.17)**2)
edge=.55+.08*np.sin(5*a+.7)+.055*np.sin(9*a+1.8)+.035*np.sin(15*a)
alpha=np.clip((edge-rr)*10,0,1)
for _ in range(22):
    angle=rng.uniform(0,2*np.pi);dist=rng.uniform(.38,.91);rad=rng.uniform(.018,.065)
    cx=np.cos(angle)*dist;cy=np.sin(angle)*dist
    drop=np.clip((rad-np.sqrt((x-cx)**2+(y-cy)**2))*100,0,1)
    alpha=np.maximum(alpha,drop*rng.uniform(.35,.85))
grain2=rng.normal(0,3,(N2,N2))
shade=np.clip(1.08-rr*.55,.6,1.0)
rgba=np.stack([np.clip(100*shade+grain2,0,255),np.clip(20*shade+grain2*.25,0,255),
               np.clip(22*shade+grain2*.25,0,255),np.clip(alpha*210,0,255)],axis=-1)
Image.fromarray(np.uint8(rgba),"RGBA").save(out/"rat_impact_mark.png",optimize=True)
