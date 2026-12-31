from pathlib import Path
import json
root=Path(__file__).resolve().parents[1]
groups=json.loads((root/'assets/house/rebuild_geometry.json').read_text())
# Primary bed first for existing refuge priorities, otherwise stable order.
groups.sort(key=lambda q:0 if q['id']=='cama' else 1)
for q in groups:
 # only physical fixtures, not flat wall art/rugs, supply AABB fallback
 for b in q['boxes']:
  b[1]=[max(.012,v) for v in b[1]]
 # Chairs have separate seat/back colliders; no fake top at backrest, no
 # full height solid box obscuring the space beneath the actual seat.
 if q['id'].startswith('silla'):
  x=(q['lo'][0]+q['hi'][0])/2;z=(q['lo'][2]+q['hi'][2])/2
  q['boxes']=[[[x,.485,z],[.48,.13,.48]],[[x,.462,z],[.47,.10,.47]]]+[[[x+sx*.205,.22,z+sz*.205],[.08,.44,.08]] for sx in [-1,1] for sz in [-1,1]]
  # Seat is a genuine landing, backrest is a separate physical obstacle.
  # north chairs face +z, south chairs face -z.
  from math import sin,cos
  yaw=q.get('yaw',0); facing=q.get('facing',1)
  q['boxes'].append([[x-facing*.22*sin(yaw),.76,z-facing*.22*cos(yaw)],[.13 if abs(sin(yaw))>.5 else .46,.29,.46 if abs(sin(yaw))>.5 else .13]])
  q['perches']=[{'name':q['id'],'rect':[x-.24,z-.24,.48,.48],'top':.55}]
 if q['id'] in ['mesa_sala','mesa_cocina','escritorio','mesa_patio','banco_acceso','mesa_doblado']:
  p,d=q['boxes'][0]
  q['boxes'].append([[p[0],p[1]-d[1]*.85,p[2]],[max(.1,d[0]-.23),.10,max(.1,d[2]-.23)]])
  q['hide']['height']=round(p[1]-d[1]*.85-.05,3)
 # Drop empty metadata array only where necessary.
s=json.dumps(groups,ensure_ascii=False,separators=(',',':'))
# JSON arrays/dicts/numbers/bools have the same literal syntax in GDScript.
(root/'scripts/house_geometry.gd').write_text('class_name RKHouseGeometry\nextends RefCounted\n# Generated from actual evaluated Blender mesh vertices.\nconst GROUPS:Array = '+s+'\n')
