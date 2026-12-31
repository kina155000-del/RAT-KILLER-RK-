"""Small seamless original RK surface textures and feathered contact shadow."""
from PIL import Image
from pathlib import Path
import numpy as np, math
root=Path(__file__).resolve().parent.parent/'assets'/'house'
root.mkdir(exist_ok=True)
rng=np.random.default_rng(2583);n=256
yy,xx=np.mgrid[0:n,0:n];u=xx/n;v=yy/n
def write(name,base,var):
 arr=np.clip(np.array(base)[None,None,:]+var[...,None],0,255).astype(np.uint8)
 Image.fromarray(arr,'RGB').save(root/(name+'.png'),optimize=True)
noise=rng.normal(0,1,(n,n))
# Alternating oak planks with subtle long natural grain; seams not black.
bands=(v*4)%1;row=(v*4).astype(int);along=(u+(row%2)*.25)%1
seam=np.minimum(bands,1-bands)<.012
end=np.minimum(along,1-along)<.010
grain=3.1*np.sin(2*np.pi*(v*29+.16*np.sin(2*np.pi*u*2.0)))+2.2*np.sin(2*np.pi*(v*67+.09*np.cos(2*np.pi*u*3)))+noise*2.0
var=grain+np.array([-5,4,-1,7])[row]-np.where(seam|end,14,0)
write('oak_floor',(168,126,88),var)
# Stone tiles are mottled and finely grouted instead of oversized lines.
su=(u*4)%1;sv=(v*4)%1
joint=(np.minimum(su,1-su)<.016)|(np.minimum(sv,1-sv)<.016)
tile_noise=3*np.sin(2*np.pi*(u*6+v*4))+2*np.cos(2*np.pi*(u*9-v*5))+noise*2
write('tile_floor',(178,179,165),tile_noise-np.where(joint,20,0))
write('concrete_floor',(132,130,117),noise*2.8+3*np.sin(2*np.pi*u*6)*np.cos(2*np.pi*v*6))
write('wall_plaster',(217,214,202),noise*1.8+1.5*np.sin(2*np.pi*u*8)*np.cos(2*np.pi*v*7))
# Roof, staggered slate shingle strips.
r=(v*8).astype(int);sv=(v*8)%1;su=(u*4+(r%2)*.5)%1
joint=(sv<.05)|(su<.025)
write('roof_slate',(70,83,87),noise*2.1+3*np.sin(2*np.pi*u*8)-np.where(joint,12,0))
write('garden_grass',(85,108,72),noise*4.0+4*np.sin(2*np.pi*u*8)*np.cos(2*np.pi*v*9))
x=(u-.5)*2;y=(v-.5)*2
alpha=np.maximum(0,1-(x*x+y*y))**2*.28
shadow=np.zeros((n,n,4),dtype=np.uint8);shadow[:,:,3]=(alpha*255).astype(np.uint8)
Image.fromarray(shadow,'RGBA').save(root/'contact_shadow.png',optimize=True)
print('Original RK surface maps',len(list(root.glob('*.png'))))
