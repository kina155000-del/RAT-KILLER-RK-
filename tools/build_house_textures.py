"""Original seamless procedural PBR maps, authored for the RK residence.
No external bitmap sources. World-space triplanar textures remain mobile-safe.
"""
from PIL import Image
from pathlib import Path
import numpy as np
root=Path(__file__).resolve().parent.parent/'assets'/'house'
root.mkdir(exist_ok=True)
rng=np.random.default_rng(2583)
n=512
yy,xx=np.mgrid[0:n,0:n];u=xx/n;v=yy/n
def smooth(freq):
    a=rng.normal(0,1,(freq,freq))
    x=u*freq;y=v*freq;ix=x.astype(int);iy=y.astype(int)
    tx=x-ix;ty=y-iy;tx=tx*tx*(3-2*tx);ty=ty*ty*(3-2*ty)
    return (a[iy%freq,ix%freq]*(1-tx)+a[iy%freq,(ix+1)%freq]*tx)*(1-ty)+(a[(iy+1)%freq,ix%freq]*(1-tx)+a[(iy+1)%freq,(ix+1)%freq]*tx)*ty
def fb():
    return .45*smooth(4)+.28*smooth(10)+.17*smooth(26)+.10*smooth(64)
micro=smooth(128); fine=rng.normal(0,.75,(n,n))
def write(name,base,var,height=None):
    arr=np.clip(np.array(base)[None,None,:]+var[...,None],0,255).astype(np.uint8)
    Image.fromarray(arr,'RGB').save(root/(name+'.png'),optimize=True)
    if height is None:return
    # Periodic finite differences; downsample normals to 256 for GPU budget.
    dx=(np.roll(height,-1,axis=1)-np.roll(height,1,axis=1))*.5
    dy=(np.roll(height,-1,axis=0)-np.roll(height,1,axis=0))*.5
    vec=np.stack((-dx,-dy,np.ones_like(dx)),axis=-1);vec/=np.linalg.norm(vec,axis=-1,keepdims=True)
    Image.fromarray(np.uint8(np.clip((vec*.5+.5)*255,0,255)),'RGB').resize((256,256),Image.Resampling.LANCZOS).save(root/(name+'_normal.png'),optimize=True)
# Oak: twelve realistic narrow boards, staggered seams, lengthwise open grain,
# knot rings, aged finish and distinct board tones.
row=(v*10).astype(int);band=(v*10)%1
offset=np.array([0,.18,.58,.32,.72,.11,.43,.84,.27,.67])[row]
end=(u+offset)%1
seam=np.minimum(band,1-band);e=np.minimum(end,1-end)
join=np.maximum(np.exp(-seam*180),np.exp(-e*370))
grain=5.8*np.sin(2*np.pi*(v*94+.7*smooth(6)))+3.2*np.sin(2*np.pi*(v*173+.32*smooth(12)))+2.0*np.sin(2*np.pi*(v*41+.20*smooth(8)))
tone=np.array([-5,4,-11,7,-1,12,-7,2,10,-4])[row]
knot=np.zeros_like(u)
for cy,cx in [(0.16,.33),(.47,.79),(.75,.19),(.93,.53)]:
    d=np.sqrt(((u-cx)/.15)**2+((v-cy)/.032)**2)
    knot+=np.exp(-d*d*2.1)*(8*np.cos(d*19)-14)
var=grain+tone+knot+6*fb()+2*micro+fine-26*join
write('oak_floor',(148,107,70),var,.65*grain/6-3.6*join+.3*micro)
# Ceramic with individual tile tint, mottled stone vein, recessed grout.
sx=(u*4)%1;sy=(v*4)%1;dist=np.minimum(np.minimum(sx,1-sx),np.minimum(sy,1-sy))
grout=np.clip((.030-dist)/.020,0,1);tiles=rng.uniform(-12,9,(4,4))[(v*4).astype(int),(u*4).astype(int)]
mottle=12*fb()+3*micro+fine
vein=3.8*np.sin(2*np.pi*(u*5+v*8+.36*smooth(7)))
write('tile_floor',(172,171,159),mottle+tiles+vein-35*grout,-3.3*grout+.26*micro)
# Basement concrete: aggregate flecks, cloudy variation and pores, non-gloss.
concrete=19*fb()+5.0*smooth(42)+4.3*micro+fine*1.6
pores=np.minimum(0,micro-0.7)**2
write('concrete_floor',(118,116,108),concrete-3*pores,.85*micro+.48*smooth(50))
# Plaster is painted but weathered: broad roller texture, humidity speckle,
# barely raised aggregate. Avoid fake repeated black cracks.
plaster=12*fb()+3*smooth(36)+2.3*micro+fine
write('wall_plaster',(199,194,177),plaster,.50*micro+.24*smooth(40))
# Roof and grass keep subdued real material detail.
r=(v*8).astype(int);sv=(v*8)%1;su=(u*4+(r%2)*.5)%1
joint=(sv<.045)|(su<.018)
write('roof_slate',(67,74,77),9*fb()+3*micro+fine-20*joint)
write('garden_grass',(78,99,59),14*fb()+8*micro+2*fine)
# Existing soft contact occlusion preserved as a single transparent batch.
x=(u-.5)*2;y=(v-.5)*2
alpha=np.maximum(0,1-(x*x+y*y))**2*.34
shadow=np.zeros((n,n,4),dtype=np.uint8);shadow[:,:,3]=(alpha*255).astype(np.uint8)
Image.fromarray(shadow,'RGBA').resize((256,256),Image.Resampling.LANCZOS).save(root/'contact_shadow.png',optimize=True)
print('Original RK surface diffuse/normal maps generated')
# Irregular low-opacity dust and damp traffic wear for selected actual floor
# areas, not a repeating decorative graphic or gameplay marker.
d=np.sqrt(((u-.5)*2)**2+((v-.5)*2)**2)
a=np.clip(1-d,0,1)**1.5*(.52+.40*smooth(16)+.28*micro)
a=np.clip(a,0,.30)
wear=np.empty((n,n,4),dtype=np.uint8);wear[:,:,:3]=np.array([67,57,43],dtype=np.uint8);wear[:,:,3]=(a*255).astype(np.uint8)
Image.fromarray(wear,'RGBA').resize((256,256),Image.Resampling.LANCZOS).save(root/'floor_wear.png',optimize=True)
