"""Slice the original ImageGen 4×3 art contact sheet into game PNGs.

No aesthetic resampling or JPEG recompression. The small equal inset excludes
the black separator on the original contact sheet.
"""
from pathlib import Path
from PIL import Image
import argparse, hashlib
NAMES=[
 "andes","bodegon","botanica","calle_lluvia",
 "foto_lago","gato","abstracto","mar",
 "receta","lavado","taller","etiqueta"
]
p=argparse.ArgumentParser()
p.add_argument("source",type=Path)
p.add_argument("--out",type=Path,default=Path(__file__).resolve().parents[1]/"assets/house/pictures")
args=p.parse_args()
im=Image.open(args.source).convert("RGB")
assert im.size==(1448,1086),im.size
args.out.mkdir(parents=True,exist_ok=True)
for i,name in enumerate(NAMES):
 x=i%4*362;y=i//4*362
 out=im.crop((x+4,y+4,x+358,y+358))
 assert out.size==(354,354)
 out.save(args.out/(name+".png"),optimize=True)
print("Source SHA-256:",hashlib.sha256(args.source.read_bytes()).hexdigest())
