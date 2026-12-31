"""Original RK house art. Blender 4.3+; world coordinates match Godot collisions.
Meshes are authored, then grouped by material and significant-shadow flag per room.
No stock digital models or external imagery."""
import bpy, math, os, random
from math import pi,sin,cos,sqrt
from mathutils import Vector
from collections import defaultdict
ROOT=os.path.abspath(os.path.join(os.path.dirname(__file__),'..','assets','house'))
os.makedirs(ROOT,exist_ok=True)
random.seed(1147)
def xyz(p):return (p[0],-p[2],p[1])
def sz(s):return (s[0],s[2],s[1])
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
def texture(name,color,kind):
 n=128;im=bpy.data.images.new(name,width=n,height=n,alpha=False);im.colorspace_settings.name='sRGB'
 rng=random.Random(name);base=[rng.random() for _ in range(n*n)];pix=[]
 for y in range(n):
  for x in range(n):
   u=x/n;v=y/n
   if kind=='wood':
    w=sin(2*pi*(v*11+.11*sin(2*pi*u*2)+.06*cos(2*pi*u*5)))+.32*sin(2*pi*(v*26+.18*sin(2*pi*u*3)))
    d=.050*w+.025*(base[y*n+x]-.5)
   elif kind=='fabric':
    d=.022*(sin(pi*x)+cos(pi*y))+.035*(base[y*n+x]-.5)
   else:
    d=.045*(base[y*n+x]-.5)+.018*sin(2*pi*u*5)*cos(2*pi*v*4)
   pix.extend([max(0,min(1,c*(1+d))) for c in color]+[1])
 im.pixels.foreach_set(pix);im.pack();return im
def mat(n,c,rough=.55,metal=0,tex=None):
 m=bpy.data.materials.new(n);m.diffuse_color=(*c,1);m.use_nodes=True
 nd=m.node_tree.nodes.get('Principled BSDF');nd.inputs['Base Color'].default_value=(*c,1);nd.inputs['Roughness'].default_value=rough;nd.inputs['Metallic'].default_value=metal
 if tex:
  t=m.node_tree.nodes.new('ShaderNodeTexImage');t.image=texture(n+'_tex',c,tex);t.interpolation='Linear';m.node_tree.links.new(t.outputs['Color'],nd.inputs['Base Color'])
 return m
walnut=mat('Walnut grain',(.31,.18,.095),.63,0,'wood')
oak=mat('Honey oak',(.53,.34,.16),.63,0,'wood')
lightoak=mat('Golden ash',(.65,.46,.24),.64,0,'wood')
darkwood=mat('Dark stained oak',(.20,.125,.071),.62,0,'wood')
teal=mat('Woven jade upholstery',(.22,.41,.39),.91,0,'fabric')
teallight=mat('Woven sage cushion',(.34,.53,.47),.91,0,'fabric')
tealdark=mat('Deep jade piping',(.13,.29,.28),.91,0,'fabric')
cream=mat('Warm cotton',(.84,.79,.66),.90,0,'fabric')
clay=mat('Terracotta textile',(.61,.29,.18),.92,0,'fabric')
gold=mat('Amber ochre textile',(.73,.47,.15),.88,0,'fabric')
blue=mat('Indigo textile',(.27,.40,.52),.90,0,'fabric')
navy=mat('Deep slate textile',(.16,.23,.30),.92,0,'fabric')
white=mat('Satin ivory enamel',(.83,.85,.80),.32,.04)
sage=mat('Sage lacquer',(.45,.57,.51),.49,.02)
ivory=mat('Ceramic ivory',(.90,.83,.68),.32)
iron=mat('Graphite painted steel',(.085,.12,.13),.47,.45)
black=mat('Rubber black',(.035,.043,.045),.82)
steel=mat('Brushed metal',(.47,.51,.52),.28,.74)
chrome=mat('Chrome',(.71,.74,.75),.24,.80)
copper=mat('Warm brass',(.62,.43,.19),.38,.55)
stone=mat('Speckled charcoal countertop',(.18,.22,.23),.65,0,'stone')
stone_light=mat('Mineral terrazzo',(.57,.57,.51),.79,0,'stone')
glass=mat('Smoked blue glass',(.10,.21,.25),.17,.24)
screen=mat('TV screen',(.041,.090,.105),.22,.18)
red=mat('Red enamel',(.72,.25,.13),.48)
green=mat('Botanical jade',(.28,.48,.26),.80)
green2=mat('Botanical olive',(.39,.58,.26),.87)
petal=mat('Ochre flowers',(.89,.60,.24),.73)
paper=mat('Paper cream',(.86,.81,.66),.82)
card=mat('Kraft cardboard',(.55,.39,.23),.91,0,'stone')
terracotta=mat('Terracotta ceramic',(.52,.28,.15),.64,0,'stone')
whitepot=mat('Glazed ivory ceramic',(.76,.75,.66),.32)
soil=mat('Potting soil',(.18,.12,.075),.95,0,'stone')
rug=mat('Woven rust rug',(.48,.27,.18),.97,0,'fabric')
rug_border=mat('Woven sand rug trim',(.73,.52,.31),.95,0,'fabric')
# Materials are initialized once, each exported room receives only used ones.
def tag(o,name,m,major=True):
 o.name=('Shadow_' if major else 'Detail_')+name
 o.data.materials.append(m)
 return o
def box(name,p,d,m,r=.035,major=True,rot=None):
 bpy.ops.mesh.primitive_cube_add(size=1,location=xyz(p));o=bpy.context.object;o.dimensions=sz(d);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 if rot:o.rotation_euler=rot
 if r>0:
  b=o.modifiers.new('Crafted edge','BEVEL');b.width=min(r,min(d)*.46);b.segments=3 if r>.025 else 2;b.affect='EDGES'
  o.modifiers.new('Weighted face normals','WEIGHTED_NORMAL')
 return tag(o,name,m,major)
def mesh(name,vs,faces,m,major=True,smooth=True):
 me=bpy.data.meshes.new(name);me.from_pydata([xyz(v) for v in vs],[],faces);me.update();o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);tag(o,name,m,major)
 for poly in me.polygons:poly.use_smooth=smooth
 # UV generated from local coordinates; enough for room scale fabric grain.
 uv=me.uv_layers.new(name='UVMap')
 for loop in me.loops:
  v=me.vertices[loop.vertex_index].co
  uv.data[loop.index].uv=(v.x*.8+v.y*.27,v.z*.8-v.y*.73)
 return o
def soft(name,p,d,m,major=True,exp=.43,segments=24,rings=12):
 vs=[];faces=[]
 def sp(v,e):return math.copysign(abs(v)**e,v)
 for j in range(rings+1):
  a=-pi/2+(pi*j/rings)
  for i in range(segments):
   b=2*pi*i/segments
   vs.append((p[0]+d[0]*.5*sp(cos(a),exp)*sp(cos(b),exp),p[1]+d[1]*.5*sp(sin(a),exp),p[2]+d[2]*.5*sp(cos(a),exp)*sp(sin(b),exp)))
 for j in range(rings):
  for i in range(segments):
   k=j*segments+i;l=j*segments+(i+1)%segments
   faces.append((k,k+segments,l+segments,l))
 return mesh(name,vs,faces,m,major)
def tube(name,pts,r,m,major=False,cyclic=False):
 cu=bpy.data.curves.new(name,'CURVE');cu.dimensions='3D';cu.resolution_u=1;cu.bevel_depth=r;cu.bevel_resolution=2
 sp=cu.splines.new('POLY');sp.points.add(len(pts)-1)
 for pt,p in zip(sp.points,pts):pt.co=(*xyz(p),1)
 sp.use_cyclic_u=cyclic
 o=bpy.data.objects.new(name,cu);bpy.context.collection.objects.link(o);o.name=('Shadow_' if major else 'Detail_')+name;cu.materials.append(m);return o
def rectangle_pipe(name,p,d,m,r=.010):
 # Rounded perimeter around horizontal cushion/table plane.
 x,y,z=p;w,h=d;rr=min(w,h)*.16;pts=[]
 for cx,cz,start in [(x+w*.5-rr,z+h*.5-rr,0),(x-w*.5+rr,z+h*.5-rr,90),(x-w*.5+rr,z-h*.5+rr,180),(x+w*.5-rr,z-h*.5+rr,270)]:
  for i in range(7):
   a=(start+90*i/6)*pi/180;pts.append((cx+rr*cos(a),y,cz+rr*sin(a)))
 return tube(name,pts,r,m,False,True)
def rod(name,a,b,r,m,major=False,r2=None,verts=12):
 va=Vector(xyz(a));vb=Vector(xyz(b));d=vb-va
 bpy.ops.mesh.primitive_cone_add(vertices=verts,radius1=r,radius2=(r if r2 is None else r2),depth=d.length,location=(va+vb)*.5)
 o=bpy.context.object;o.rotation_euler=d.to_track_quat('Z','Y').to_euler();tag(o,name,m,major)
 for poly in o.data.polygons:poly.use_smooth=len(poly.vertices)==4
 return o
def lathe(name,p,profile,m,major=False,n=24):
 # profile [(height,radius)] in Godot coordinates.
 vs=[];faces=[]
 for h,r in profile:
  for i in range(n):
   a=i*2*pi/n;vs.append((p[0]+r*cos(a),p[1]+h,p[2]+r*sin(a)))
 for j in range(len(profile)-1):
  for i in range(n):
   a=j*n+i;b=j*n+(i+1)%n;faces.append((a,a+n,b+n,b))
 faces.append(tuple(range(n)));faces.append(tuple((len(profile)-1)*n+i for i in range(n-1,-1,-1)))
 return mesh(name,vs,faces,m,major)
def disc(name,center,r,depth,m,axis='z',major=False,n=24):
 shift=[0,0,0];shift['xyz'.index(axis)]=depth*.5
 a=tuple(center[i]-shift[i] for i in range(3));b=tuple(center[i]+shift[i] for i in range(3))
 return rod(name,a,b,r,m,major,verts=n)
def ring(name,c,r,thick,m,axis='z',major=False,n=32):
 x,y,z=c
 pts=[]
 for i in range(n):
  a=2*pi*i/n
  pts.append((x+r*cos(a),y+r*sin(a),z) if axis=='z' else ((x,y+r*cos(a),z+r*sin(a)) if axis=='x' else (x+r*cos(a),y,z+r*sin(a))))
 return tube(name,pts,thick,m,major,True)
def handle(name,p,length,m,axis='x',out='z',outsign=1):
 x,y,z=p;axisidx='xyz'.index(axis);outidx='xyz'.index(out)
 def pt(t,depth):
  a=[x,y,z];a[axisidx]+=t;a[outidx]+=depth*outsign;return tuple(a)
 return tube(name,[pt(-length/2,0),pt(-length/2,.032),pt(-length*.40,.068),pt(length*.40,.068),pt(length/2,.032),pt(length/2,0)],.022,m)
def book(p,w,d,h,m):
 box('Book cover',p,(w,h,d),m,.012,False)
 box('Page block',(p[0],p[1],p[2]+d*.18),(w*.83,h*.93,d*.62),paper,.006,False)
def cup(p,m=ivory):
 lathe('Cup',p,[(0,.048),(.015,.058),(.115,.065),(.13,.064)],m)
 x,y,z=p
 tube('Cup handle',[(x+.058,y+.10,z),(x+.096,y+.10,z),(x+.109,y+.07,z),(x+.095,y+.035,z),(x+.054,y+.035,z)],.011,m)
def bottle(p,m=sage,h=.24):
 lathe('Bottle',p,[(0,.05),(.02,.063),(h*.72,.063),(h*.86,.032),(h,.032)],m)
 lathe('Bottle cap',(p[0],p[1]+h,p[2]),[(0,.036),(.035,.036)],white)
def plant(p,h=.48):
 lathe('Ceramic pot',p,[(0,.10),(.026,.12),(.17,.16),(.185,.17),(.22,.17)],whitepot,True)
 lathe('Dark soil',(p[0],p[1]+.20,p[2]),[(0,.146),(.018,.146)],soil)
 for i in range(7):
  a=i*2*pi/7
  st=(p[0],p[1]+.20,p[2]);tip=(p[0]+.12*cos(a),p[1]+.20+h*(.58+.10*sin(i)),p[2]+.12*sin(a))
  rod('Stem',st,tip,.009,green2)
  soft('Leaf',tip,(.18,.085,.13),green if i%2 else green2,False,.8,12,6)
def lamp(p,h=.75,base_r=.115,major=False):
 x,y,z=p
 lathe('Lamp plinth',(x,y,z),[(0,base_r),(.025,base_r),(.05,base_r*.7)],copper,major)
 rod('Lamp stem',(x,y+.05,z),(x,y+h*.68,z),.023,iron,major)
 lathe('Linen shade',(x,y+h*.65,z),[(0,h*.23),(.025,h*.24),(h*.30,h*.14),(h*.32,h*.135)],cream,major)
 ring('Shade bottom',(x,y+h*.65,z),h*.23,.009,copper,'y')
 ring('Shade top',(x,y+h*.97,z),h*.135,.008,copper,'y')
def tabletop(name,p,d,m=oak):
 box(name,p,d,m,.055,True)
def furniture_table(p,d,top_y,h,chairs=False):
 x,z=p
 tabletop('Rounded table top',(x,top_y,z),(d[0],h,d[1]),oak)
 for sx in [-1,1]:
  for sz_ in [-1,1]:
   top=(x+sx*(d[0]/2-.18),top_y-h/2,z+sz_*(d[1]/2-.14))
   low=(top[0]+sx*.055,.035,top[2]+sz_*.055)
   rod('Tapered table leg',low,top,.041,darkwood,True,.063)
 box('Wood apron',(x,top_y-h*.85,z),(d[0]-.23,.10,d[1]-.23),walnut,.018)
def chair(p,facing=1,m=teal):
 x,z=p
 soft('Chair seat',(x,.485,z),(.48,.13,.48),m,True,.5,20,10)
 box('Chair seat rail',(x,.39,z),(.47,.10,.47),oak,.027)
 for sx in [-1,1]:
  for sz_ in [-1,1]:
   rod('Tapered chair leg',(x+sx*.218,.025,z+sz_*.215),(x+sx*.19,.43,z+sz_*.19),.028,walnut,True,.045)
 back=z-facing*.205
 for sx in [-1,1]:rod('Chair back post',(x+sx*.19,.43,back),(x+sx*.19,.88,back-facing*.055),.038,walnut,True)
 soft('Rounded upholstered back',(x,.76,back-facing*.04),(.46,.29,.12),m,True,.50,20,10)
def art(p,w,h,axis='z',side=1,c=blue):
 x,y,z=p
 dim=(w,h,.075) if axis=='z' else (.075,h,w)
 box('Rounded picture frame',p,dim,walnut,.024)
 off=(x,y,z+side*.045) if axis=='z' else (x+side*.045,y,z)
 box('Mat board',off,(w-.12,h-.12,.016) if axis=='z' else (.016,h-.12,w-.12),paper,.007,False)
 off2=(x,y,z+side*.058) if axis=='z' else (x+side*.058,y,z)
 box('Abstract art',off2,(w*.49,h*.43,.012) if axis=='z' else (.012,h*.43,w*.49),c,.01,False)
def rug_model(p,d):
 box('Woven rug',p,(d[0],.018,d[1]),rug,.045,False)
 for side in [-1,1]:
  box('Rug woven border',(p[0]+side*(d[0]*.5-.07),p[1]+.013,p[2]),(.045,.008,d[1]-.09),rug_border,.009,False)
  for i in range(14):
   x=p[0]-d[0]*.45+d[0]*.9*i/13
   tube('Rug fringe',[(x,p[1]+.012,p[2]+side*d[1]*.5),(x+.018,p[1]+.005,p[2]+side*(d[1]*.5+.065))],.008,rug_border)
def sofa(p,width,armchair=False):
 x,z=p;depth=.94 if armchair else 1.04
 lift=0 if armchair else .275
 before=set(bpy.context.scene.objects)
 # Grounded upholstered base and visible turned timber feet.
 soft('Upholstered base',(x,.40,z),(width,.55,depth),teal,True,.45)
 for sx in [-1,1]:
  for sd in [-1,1]:
   rod('Turned timber foot',(x+sx*(width/2-.16),.035,z+sd*(depth/2-.13)),(x+sx*(width/2-.16),.21+lift,z+sd*(depth/2-.13)),.045,walnut,True,.07)
 soft('Rounded backrest',(x,.82,z+depth*.37),(width,.70,.28),tealdark,True,.49)
 for sx in [-1,1]:
  soft('Rounded armrest',(x+sx*(width/2-.14),.70,z),(.28,.48,depth*.92),teal,True,.50)
  tube('Arm stitching',[(x+sx*(width/2-.14),.88,z-depth*.39),(x+sx*(width/2-.14),.93,z),(x+sx*(width/2-.14),.88,z+depth*.40)],.009,tealdark)
 count=1 if armchair else 3
 seatw=(width-.48)/count
 for i in range(count):
  xx=x+(i-(count-1)*.5)*seatw
  soft('Soft seat cushion',(xx,.64,z-.045),(seatw-.025,.25,depth*.78),teallight,True,.42)
  rectangle_pipe('Seat welt',(xx,.62,z-.045),(seatw-.055,depth*.72),tealdark,.011)
  soft('Back cushion',(xx,.91,z+depth*.29),(seatw-.04,.51,.22),teallight,True,.47)
  soft('Decorative pillow',(xx+(.07 if i%2 else -.09),.86,z+depth*.13),(.34,.34,.19),gold if i==0 else cream,True,.52,20,10)
 for ob in set(bpy.context.scene.objects)-before:
  if 'Turned timber foot' not in ob.name:
   ob.location.z+=lift
def cabinet_front_x(name,x,y,z,w,h,color=cream,side=-1):pass
def cabinet_panel(p,d,front_axis='z',front_sign=1,m=oak,panels=2):
 x,y,z=p
 box('Cabinet carcass',p,d,m,.035)
 # Divided frame doors on actual facing surface.
 horiz=d[0] if front_axis=='z' else d[2]
 for i in range(panels):
  u=(i-(panels-1)*.5)*horiz/panels;w=horiz/panels-.055
  face=(x+u,y,z+front_sign*d[2]*.5) if front_axis=='z' else (x+front_sign*d[0]*.5,y,z+u)
  dim=(w,d[1]-.10,.06) if front_axis=='z' else (.06,d[1]-.10,w)
  box('Rounded raised cabinet door',face,dim,m,.021)
  center=(face[0],face[1],face[2]+front_sign*.041) if front_axis=='z' else (face[0]+front_sign*.041,face[1],face[2])
  box('Recessed cabinet panel',center,(w-.135,d[1]-.21,.023) if front_axis=='z' else (.023,d[1]-.21,w-.135),lightoak if m==oak else m,.018)
  handle('Cabinet curved pull',(center[0],center[1]+d[1]*.20,center[2]+front_sign*.015) if front_axis=='z' else (center[0]+front_sign*.015,center[1]+d[1]*.20,center[2]),.22,copper if m==oak else steel, 'x' if front_axis=='z' else 'z',front_axis,front_sign)
def endroom(name):
 # Convert curve details, apply bevels before grouping; maintain one mesh per
 # material and per shadow flag. Embedded textures only on used materials.
 groups=defaultdict(list)
 for o in list(bpy.context.scene.objects):
  if o.type=='CURVE':
   bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.convert(target='MESH')
  if o.type=='MESH':
   bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
   for mod in list(o.modifiers):bpy.ops.object.modifier_apply(modifier=mod.name)
   groups[('Shadow' if o.name.startswith('Shadow_') else 'Detail',o.data.materials[0].name)].append(o)
 for (flag,material),objs in groups.items():
  bpy.ops.object.select_all(action='DESELECT')
  for o in objs:o.select_set(True)
  bpy.context.view_layer.objects.active=objs[0]
  if len(objs)>1:bpy.ops.object.join()
  bpy.context.object.name=flag+'_'+material.replace(' ','_')
 path=os.path.join(ROOT,name+'.glb')
 selected=os.environ.get('RK_HOUSE_ART_ROOM','')
 if selected and selected!=name:
  reset();return
 bpy.ops.export_scene.gltf(filepath=path,export_format='GLB',export_yup=True,export_apply=True,export_texcoords=True,export_normals=True)
 print('RK ROOM EXPORTED',name,path)
 reset()

# ------------------- Sala -------------------
reset()
rug_model((-7.25,.045,3.1),(2.50,1.85))
sofa((-7.50,4.60),2.62)
sofa((-4.60,3.75),.95,True)
furniture_table((-7.25,3.10),(1.85,.95),.615,.13)
for j in range(3):box('Magazine',( -7.49+j*.028,.70+j*.026,3.18),(.34,.025,.25),[blue,paper,clay][j],.006,False)
cup((-6.88,.68,3.0),ivory)
box('TV remote',(-7.04,.692,3.40),(.25,.055,.085),black,.018,False)
for i in range(5):box('Remote button',(-7.13+.042*i,.722,3.40),(.022,.01,.038),steel,.003,False)
console_before=set(bpy.context.scene.objects)
cabinet_panel((-7.25,.41,1.05),(2.20,.74,.59),'z',1,oak,2)
tabletop('Media console top',(-7.25,.825,1.05),(2.27,.075,.65),walnut)
box('TV pedestal',(-7.25,.91,1.05),(.52,.10,.31),iron,.035)
box('TV screen bezel',(-7.25,1.32,1.05),(1.66,.89,.14),black,.042)
box('Reflective TV display',(-7.25,1.32,1.126),(1.56,.80,.014),screen,.024)
box('TV soft reflection',(-7.49,1.52,1.135),(.56,.045,.008),glass,.005,False)
disc('TV standby indicator',(-6.52,.91,1.135),.017,.015,green,'z')
for ob in set(bpy.context.scene.objects)-console_before:ob.location.z+=.38
for x in [-8.19,-6.31]:
 for z in [.82,1.28]:
  rod('Tapered console leg',(x,.025,z),(x,.42,z),.038,walnut,True,.06)
# Bookcase near wall, genuinely open shelves facing +X.
for y in [.14,.68,1.23,1.78]:box('Bookcase shelf',(-9.75,y,1.60),(.58,.075,1.45),oak,.019)
for z in [.91,2.29]:box('Bookcase side',(-9.75,.93,z),(.58,1.78,.09),walnut,.018)
box('Bookcase back',(-10.02,.93,1.6),(.055,1.77,1.40),darkwood,.015)
for i in range(3):
 for j in range(5):
  z=1.01+j*.225
  box('Varied book',(-9.52,.34+i*.55,z),(.39,.31+(.05*((i+j)%2)),.16),[cream,blue,clay,gold,teal][(i+j)%5],.013,False)
  box('Book spine gilding',(-9.31,.32+i*.55,z),(.018,.035,.11),copper,.003,False)
cabinet_panel((-5.70,.34,4.98),(.50,.63,.55),'z',1,oak,1)
tabletop('Lamp table cap',(-5.70,.70,4.98),(.57,.08,.61),walnut)
lamp((-5.70,.74,4.98),.47)
lamp((-9.55,0,4.40),1.85,.20,True)
art((-10.16,1.95,3.10),.84,.72,'x',1,blue)
art((-7.74,2.34,.25),.72,.62,'z',1,clay)
art((-6.76,2.34,.25),.72,.62,'z',1,teal)
plant((-7.86,1.25,1.08),.33)
endroom('living')

# ------------------- Cocina -------------------
# Continuous rounded cabinet run along right exterior wall, inward front -X.
for z in [3.73,4.55,5.37]:
 cabinet_panel((9.15,.53,z),(1.60,.91,.78),'x',-1,sage,1)
 box('Recessed cabinet kick plate',(8.49,.055,z),(.15,.11,.77),iron,.02)
# countertop segments make a real recessed sink opening in native mesh.
for p,d in [((9.15,1.04,3.76),(1.74,.115,.89)),((9.15,1.04,4.41),(1.74,.115,.35)),((8.45,1.04,5.10),(.34,.115,1.03)),((9.83,1.04,5.10),(.34,.115,1.03)),((9.15,1.04,5.67),(1.04,.115,.22)),((9.15,1.04,4.66),(1.04,.115,.20))]:box('Rounded stone countertop',p,d,stone,.038)
# Sink basin has bottom and actual raised rim/four sloped surfaces.
box('Inset sink bottom',(9.15,.96,5.12),(.92,.05,.70),steel,.055)
for x in [8.69,9.61]:box('Sink side',(x,1.01,5.12),(.065,.13,.75),steel,.022)
for z in [4.75,5.49]:box('Sink near far rim',(9.15,1.05,z),(.98,.06,.065),chrome,.014)
disc('Sink drain',(9.15,.994,5.12),.064,.022,iron,'y')
tube('Arched chrome faucet',[(9.70,1.09,5.13),(9.70,1.35,5.13),(9.62,1.49,5.13),(9.51,1.49,5.13),(9.42,1.42,5.13),(9.39,1.34,5.13)],.028,chrome,True)
rod('Tap lever',(9.72,1.13,5.29),(9.72,1.22,5.34),.024,chrome)
# Glass cooktop and round burners, control fascia.
box('Inset black induction cooktop',(9.15,1.105,3.91),(1.0,.046,.78),black,.044)
for x in [8.91,9.39]:
 for z in [3.73,4.09]:
  ring('Cooktop burner',(x,1.135,z),.145,.012,steel,'y')
  ring('Burner inner ring',(x,1.137,z),.088,.008,iron,'y',n=24)
for z in [3.59,3.79,3.99,4.19]:disc('Cooktop control',(8.37,1.10,z),.049,.056,steel,'x')
# Refrigerator doors have real rounded corners/gasket, side hinge, metal grip.
box('Refrigerator cabinet',(9.05,.97,1.10),(1.20,1.94,.95),white,.105)
box('Fridge freezer separation',(8.435,1.30,1.10),(.026,.036,.86),iron,.008)
box('Fridge lower door',(8.414,.69,1.10),(.076,1.21,.86),white,.065)
box('Fridge upper door',(8.414,1.66,1.10),(.076,.63,.86),white,.06)
for y in [.97,1.58]:handle('Fridge bowed handle',(8.36,y,1.40),.31,chrome,'y','x',-1)
disc('Fridge status LED',(8.36,1.84,.90),.021,.012,green,'x')
# Upper cabinets, crockery, backsplash tiles.
for z in [4.98,5.54]:cabinet_panel((10.04,2.18,z),(.50,.80,.53),'x',-1,sage,1)
for z in [4.47,4.88,5.29,5.70]:
 for y in [1.32,1.56]:box('Glazed splash tile',(10.17,y,z),(.026,.224,.39),whitepot,.018,False)
for i in range(4):lathe('Stacked bowl',(9.38,1.12+i*.035,4.52),[(0,.12),(.045,.16),(.06,.16)],ivory)
lathe('Utensil crock',(9.70,1.12,5.61),[(0,.095),(.24,.115)],terracotta)
for i in range(3):rod('Wooden utensils',(9.65+i*.06,1.27,5.61),(9.68+i*.06,1.49,5.60),.017,oak)
# Dining corner, real beveled wood chairs and rounded table.
rug_model((5.35,.045,3.15),(2.10,2.48))
furniture_table((5.35,3.15),(1.60,1.25),.70,.12)
chair((5.35,1.95),1,blue);chair((5.35,4.35),-1,blue)
for z in [2.80,3.51]:
 lathe('Ceramic dinner plate',(5.35,.767,z),[(0,.10),(.018,.165),(.034,.177),(.042,.173)],ivory)
 cup((5.09,.77,z),blue)
 rod('Silverware',(5.60,.779,z-.09),(5.60,.779,z+.09),.018,chrome)
lathe('Fruit bowl',(5.34,.77,3.15),[(0,.095),(.045,.12),(.115,.19),(.125,.19)],terracotta)
for i in range(5):soft('Fruit',(5.23+.109*(i%3),.94,3.10+.12*(i//3)),(.12,.12,.12),red if i%2==0 else green,False,.92,14,7)
plant((9.46,1.115,3.35),.22)
endroom('kitchen')

# ------------------- Dormitorio -------------------
bed=(-7.55,-6.25)
bx,bz=bed
rug_model((-7.55,.04,-4.65),(2.20,1.0))
# Actual frame underside remains 0.44m, no linen hangs into passage.
box('Rounded solid timber bed frame',(bx,.51,bz),(2.35,.14,2.35),walnut,.055)
for sx in [-1,1]:
 for sd in [-1,1]:rod('Tapered bed leg',(bx+sx*1.02,.025,bz+sd*.99),(bx+sx*1.02,.44,bz+sd*.99),.049,oak,True,.067)
soft('Rounded mattress',(bx,.705,bz),(2.23,.25,2.25),cream,True,.36,32,16)
rectangle_pipe('Mattress stitched upper border',(bx,.80,bz),(2.12,2.14),paper,.012)
rectangle_pipe('Mattress lower seam',(bx,.61,bz),(2.12,2.14),paper,.010)
# Curved wood headboard and tasteful upholstered centre, correct footprint.
box('Headboard rounded outer timber',(bx,.65,bz-1.16),(2.35,1.10,.13),oak,.065)
soft('Tufted padded headboard',(bx,.83,bz-1.08),(2.09,.66,.15),teal,True,.40,24,12)
for x in [-.69,-.23,.23,.69]:
 for y in [.67,.89,1.08]:soft('Headboard button',(bx+x,y,bz-1.00),(.045,.045,.025),tealdark,False,.8,10,6)
# Quilt/wrinkled blanket mesh. Edges remain well above support clearance.
vs=[];faces=[];nx=24;nz=30
for j in range(nz+1):
 v=j/nz;z=bz-0.82+v*1.91
 for i in range(nx+1):
  u=i/nx;x=bx-1.135+2.27*u
  edge=(max(0,abs(u-.5)-.40)/.10)**1.5
  wr=.012*sin(13*u+8*v)+.008*cos(29*u-13*v)+.008*sin(18*v)
  y=.872+wr-.045*edge
  if v>.87:y-=.025*((v-.87)/.13)
  vs.append((x,y,z))
for j in range(nz):
 for i in range(nx):
  k=j*(nx+1)+i;faces.append((k,k+nx+1,k+nx+2,k+1))
blanket=mesh('Sculpted wrinkled quilt',vs,faces,blue,True)
sol=blanket.modifiers.new('Quilt thickness','SOLIDIFY');sol.thickness=.018
for u in [2,7,12,17,22]:
 pts=[(vs[j*(nx+1)+u][0],vs[j*(nx+1)+u][1]+.012,vs[j*(nx+1)+u][2]) for j in range(nz+1)]
 tube('Quilt sewn channel',pts,.006,navy)
# Folded throw at the foot and two real stuffed pillows.
soft('Folded foot throw',(bx,.91,bz+.81),(2.10,.10,.43),teal,True,.47,24,10)
for z in [bz+.76,bz+.86]:tube('Throw stitched stripe',[(bx-.88,.955,z),(bx,.962,z),(bx+.88,.955,z)],.006,cream)
for x in [bx-.53,bx+.53]:
 soft('Stuffed white pillow',(x,.92,bz-.73),(.91,.19,.59),cream,True,.46,24,12)
 rectangle_pipe('Pillow piping',(x,.915,bz-.73),(.87,.55),paper,.010)
soft('Accent pillow',(bx,.96,bz-.49),(.43,.18,.32),gold,True,.55,20,10)
for x in [-5.90,-9.20]:
 cabinet_panel((x,.31,-6.85),(.62,.59,.66),'z',1,oak,1)
 tabletop('Nightstand rounded top',(x,.66,-6.85),(.67,.08,.70),walnut)
 lamp((x,.70,-6.88),.44)
 box('Book',(x+.17,.711,-6.54),(.20,.035,.15),blue,.007,False)
cabinet_panel((-4.75,.90,-7.77),(2.10,1.80,.92),'z',1,oak,3)
box('Wardrobe top',(-4.75,1.83,-7.77),(2.15,.12,.98),walnut,.035)
# Writing desk, chair, stationery.
tabletop('Writing desk rounded top',(-9.60,.70,-3.0),(.78,.12,1.36),oak)
for x in [-9.91,-9.29]:
 for z in [-3.58,-2.42]:rod('Desk tapered leg',(x,.025,z),(x,.64,z),.036,walnut,True,.052)
# Chair rotated to face desk along -X; geometry orientation transformed individually.
# Use actual chair silhouette without disturbing original collision footprint.
soft('Desk chair seat',(-8.57,.47,-3.0),(.53,.13,.53),teal)
for x in [-8.77,-8.37]:
 for z in [-3.20,-2.80]:rod('Desk chair leg',(x,.025,z),(x,.41,z),.027,walnut,True,.043)
for z in [-3.2,-2.8]:rod('Chair upright',(-8.33,.46,z),(-8.28,.89,z),.035,oak)
soft('Desk chair back',(-8.30,.76,-3),(.13,.30,.52),teal)
box('Notebook',(-9.58,.775,-2.87),(.42,.035,.31),navy,.012,False)
box('Notebook open page',(-9.58,.794,-2.87),(.39,.016,.28),paper,.007,False)
rod('Pencil',(-9.68,.80,-3.0),(-9.47,.80,-2.78),.014,gold)
lamp((-9.72,.76,-3.42),.43)
art((-10.16,2.02,-3.5),.82,.69,'x',1,teal)
art((-3.95,2.08,-8.58),.87,.79,'z',1,green)
endroom('bedroom')

# ------------------- Lavandería -------------------
for x in [8.9,7.45]:
 box('Rounded laundry appliance',(x,.48,-4.25),(1.12,.96,1.05),white,.082)
 box('Recessed front fascia',(x,.49,-3.716),(1.02,.84,.048),sage,.042)
 disc('Washer door outer',(x,.57,-3.675),.355,.095,steel,'z',True,32)
 disc('Washer smoked circular glass',(x,.57,-3.610),.276,.046,glass,'z',True,32)
 ring('Door chrome rim',(x,.57,-3.578),.307,.025,chrome,'z',False,32)
 disc('Inner drum visual',(x,.57,-3.548),.226,.012,screen,'z')
 # Inner drum perforation pattern gives believable depth; small fake visual
 # perforations only, no change to solid furniture collider.
 for i in range(10):
  a=i*TAU/10 if 'TAU' in globals() else i*2*pi/10
  disc('Drum perforation',(x+.17*cos(a),.57+.17*sin(a),-3.539),.018,.007,steel,'z',False,8)
 handle('Washer hatch latch',(x+.30,.57,-3.57),.13,chrome,'y','z',1)
 box('Control fascia',(x,.888,-3.674),(.91,.115,.07),iron,.019)
 disc('Wash selector dial',(x+.30,.89,-3.615),.053,.06,chrome,'z')
 box('Laundry display',(x-.19,.894,-3.625),(.31,.063,.022),screen,.012)
 for i in range(3):disc('Mode button',(x+.02+i*.065,.891,-3.62),.019,.02,steel,'z',False,10)
 for j in range(3):soft('Folded towels',(x,.99+j*.045,-4.26),(.57,.055,.42),cream if j%2 else blue,False,.40,16,8)
cabinet_panel((1.65,.45,-4.5),(1.12,.90,1.05),'z',1,oak,2)
# Laundry basket is a woven rounded shape matching existing solid cylinder extent.
lathe('Woven laundry hamper',(2.25,0,-3.30),[(0,.24),(.09,.30),(.62,.30),(.72,.29)],terracotta,True,24)
for y in [.13,.24,.35,.46,.57,.68]:ring('Hamper woven strand',(2.25,y,-3.30),.304,.013,lightoak,'y')
for i in range(12):
 a=i*2*pi/12;rod('Hamper weave rib',(2.25+.30*cos(a),.09,-3.30+.30*sin(a)),(2.25+.30*cos(a),.69,-3.30+.30*sin(a)),.014,oak)
soft('Laundry towel pile',(2.25,.71,-3.30),(.49,.10,.49),cream)
# Compact utility sink and cabinet.
cabinet_panel((9.77,.44,-1.25),(.55,.88,.67),'x',-1,sage,1)
for p,d in [((9.52,.91,-1.25),(.10,.09,.72)),((10.01,.91,-1.25),(.10,.09,.72)),((9.77,.91,-1.56),(.40,.09,.11)),((9.77,.91,-.94),(.40,.09,.11))]:box('Utility sink rim',p,d,steel,.024)
box('Sink inset bowl base',(9.77,.85,-1.25),(.42,.06,.51),chrome,.033)
tube('Utility curved tap',[(10.0,.97,-1.44),(10.0,1.15,-1.44),(9.90,1.22,-1.44),(9.81,1.14,-1.44)],.021,chrome)
# Shelves: real metal brackets and bottles, not floating blocks.
for y in [1.56,2.13]:
 box('Rounded laundry shelf',(8.26,y,-5.30),(2.65,.095,.52),oak,.025)
 for x in [7.18,9.34]:
  rod('Shelf bracket',(x,y-.25,-5.48),(x,y-.05,-5.09),.025,iron)
 for i in range(5):bottle((7.36+.43*i,y+.05,-5.27),[white,blue,sage,clay,ivory][i],.21+.04*(i%3))
# Hooks and folded linen, plausible household items.
box('Hook rail',(3.40,1.86,-5.35),(.67,.12,.09),oak,.025)
for x in [3.17,3.40,3.63]:tube('Wall hook',[(x,1.86,-5.29),(x,1.73,-5.25),(x,1.72,-5.16),(x,1.80,-5.14)],.017,chrome)
soft('Hanging hand towel',(3.17,1.53,-5.13),(.23,.45,.09),blue,False,.35,16,8)
endroom('laundry')

# ------------------- Bodega: acceso al sótano -------------------
# Shallow bench, no boxes/cupboards in the former storage room.
box('Rounded entry bench',(2.4,.695,-7.85),(1.72,.13,.84),oak,.045)
for x in [1.65,3.15]:
 for z in [-8.18,-7.52]:
  box('Bench steel leg',(x,.315,z),(.10,.63,.10),iron,.015)
  box('Bench foot',(x,.035,z),(.14,.07,.14),black,.012)
box('Bench edge trim',(2.4,.705,-7.40),(1.72,.075,.045),walnut,.015)
# Slim wall-mounted hook rail and small architectural picture; no storage.
box('Entry wall rail',(1.36,1.85,-8.54),(1.56,.12,.10),lightoak,.022)
for x in [.83,1.36,1.89]:
 tube('Wall hook',[(x,1.85,-8.47),(x,1.72,-8.42),(x,1.72,-8.34),(x,1.81,-8.33)],.023,chrome)
box('Recessed picture frame',(3.7,1.95,-8.53),(.58,.49,.09),darkwood,.018)
box('Picture mat',(3.7,1.95,-8.465),(.47,.38,.02),cream,.009,False)
box('Picture center',(3.7,1.95,-8.445),(.34,.25,.014),sage,.009,False)
endroom('storage')

# ------------------- Garden -------------------
for side in [-1,1]:
 x=side*4.05;z=8.25
 lathe('Terracotta planter',(x,0,z),[(0,.28),(.04,.32),(.12,.34),(.46,.40),(.50,.43),(.54,.43)],terracotta,True)
 lathe('Pot rim',(x,.47,z),[(0,.42),(.075,.42),(.09,.39)],stone_light,True)
 lathe('Pot soil',(x,.54,z),[(0,.36),(.015,.36)],soil)
 for i in range(7):
  a=i*2*pi/7;st=(x,.55,z);tip=(x+.21*cos(a),.85+.07*sin(2*a),z+.19*sin(a))
  rod('Garden stem',st,tip,.013,green2)
  soft('Garden leaf',tip,(.28,.22,.26),green if i%2 else green2,False,.85,14,7)
  for j in range(4):
   a2=j*2*pi/4
   soft('Flower petal',(tip[0]+.040*cos(a2),tip[1]+.12,tip[2]+.04*sin(a2)),(.09,.05,.09),petal,False,.9,10,5)
  soft('Flower center',(tip[0],tip[1]+.13,tip[2]),(.05,.05,.05),gold,False,.9,10,5)
 # Park bench with rounded oak slats, curved cast-iron armrests.
 bx=side*8.25; bz=10.5
 for j in range(4):box('Bench seat rounded slat',(bx,.36,bz-.24+.16*j),(1.58,.09,.14),oak,.032)
 for sx in [-1,1]:
  x0=bx+sx*.63
  for zz in [bz-.24,bz+.24]:rod('Bench iron leg',(x0,.025,zz),(x0,.36,zz),.037,iron,True,.054)
  tube('Curved bench arm',[(x0,.36,bz-.27),(x0,.50,bz-.28),(x0,.57,bz-.18),(x0,.57,bz+.10),(x0,.68,bz+.24)],.036,iron,True)
 for y in [.53,.66]:box('Bench back slat',(bx,y,bz+.27),(1.58,.105,.085),walnut,.026)
 for k in range(6):box('Rounded pathway stone',(side*1.82,.035,7.4+.78*k),(.13,.06,.68),stone_light,.025,False)
 box('Raised flower bed soil',(side*7.30,.03,7.65),(3.60,.07,1.26),soil,.025)
 for k in range(5):
  x0=side*(5.90+.67*k)
  box('Flowerbed edging',(x0,.13,8.31),(.62,.23,.18),stone_light,.05,False)
  for j in range(5):
   a=j*2*pi/5
   soft('Rounded ornamental leaf',(x0+.15*cos(a),.27+.09*(j%2),7.65+.14*sin(a)),(.38,.44,.36),green if j%2 else green2,False,.8,12,6)
  for j in range(3):soft('Flower accents',(x0-.15+.15*j,.53,7.65+.10*(j%2)),(.13,.10,.13),petal if (j+k)%2 else red,False,.8,12,6)
for x in [-5.6,5.6]:
 box('Window flowerbox rounded',(x,.86,6.36),(1.78,.25,.35),walnut,.048)
 box('Window planter dark soil',(x,1.0,6.36),(1.67,.025,.28),soil,.018)
 for k in range(5):
  soft('Window leaf cluster',(x-.64+.32*k,1.16,6.36),(.29,.30,.27),green,False,.8,12,6)
  soft('Window flower',(x-.64+.32*k,1.32,6.36),(.12,.10,.12),petal if k%2 else red,False,.8,12,6)
# Real downpipe curve; thick decorative fascia remains wall mounted.
for z in [-9.04,6.25]:box('Painted façade string course',(0,2.92,z),(21.20,.10,.13),stone_light,.018,False)
for x in [-10.67,10.67]:
 box('Side painted façade course',(x,2.92,-1.4),(.13,.10,15.1),stone_light,.018,False)
 for z in [-8.68,5.84]:tube('Rain gutter downspout',[(x,3.08,z),(x,2.9,z),(x,2.8,z+.09),(x,.36,z+.09),(x,.19,z+.22)],.047,iron,False)
# Welcome trim, visible number plaque (raised stylized number bars).
box('Entry number plaque',(1.43,2.26,6.24),(.34,.29,.065),iron,.025)
for x in [1.35,1.50]:box('Metal number plaque detail',(x,2.26,6.283),(.07,.16,.025),copper,.009,False)
for i in range(9):box('Mat woven rib',(-.72+.18*i,.055,6.54),(.05,.018,.69),rug_border,.008,False)
endroom('garden')
print('ALL RK ORIGINAL FURNITURE ASSETS EXPORTED',ROOT)

# ------------------- Habitada: supplemental room dressing -------------------
# House furniture is not scattered randomly: each substantial object has
# a matching physics footprint in house.gd and an identified use/room.
# Vestibule: compact slatted shoe console against existing central wall.
tabletop('Entry shoe rack upper shelf',(0,.53,4.54),(1.38,.09,.28),walnut)
tabletop('Entry shoe rack lower shelf',(0,.22,4.54),(1.38,.065,.28),oak)
for x in [-.63,.63]:
 for z in [4.43,4.65]:rod('Entry rack black leg',(x,.02,z),(x,.49,z),.026,iron,True)
for x in [-.42,-.17,.16,.40]:
 soft('Worn shoe',(x,.31,4.54),(.19,.095,.26),black if x<0 else darkwood,False,.6,16,8)
 box('Shoe sole',(x,.267,4.54),(.19,.033,.27),iron,.019,False)
box('Key tray',(-.34,.60,4.55),(.29,.043,.22),stone,.02,False)
rod('Key ring',(-.38,.63,4.48),(-.25,.63,4.57),.014,chrome)
book((.36,.60,4.53),.28,.21,.045,blue)
# Living: timber console, books, radio, table lamp, framed photo and tall lamp.
cabinet_panel((-2.55,.43,.57),(1.58,.86,.58),'z',1,oak,3)
tabletop('Console rounded timber top',(-2.55,.895,.57),(1.65,.085,.63),walnut)
box('Small speaker body',(-3.03,1.04,.55),(.29,.25,.23),black,.035)
disc('Speaker fabric grille',(-3.03,1.04,.675),.096,.018,iron,'z')
for x in [-2.38,-2.12]:book((x,.96,.56),.22,.30,.045,blue if x<-2.2 else clay)
plant((-1.98,.94,.55),.31)
art((-2.44,2.15,.24),.70,.52,'z',1,sage)
lamp((-9.72,0,5.34),1.82,.20,True)
# Additional domestic detail on existing surfaces (no extra floor obstruction).
book((-7.58,.70,3.24),.27,.25,.035,clay)
box('Remote control',(-6.97,.71,3.03),(.15,.033,.05),black,.009,False)
for x in [-7.012,-6.972,-6.932]:disc('Remote buttons',(x,.733,3.03),.011,.009,white,'y')
# Kitchen: food preparation cabinet, food containers, a hanging clock.
cabinet_panel((1.48,.47,.58),(1.18,.94,.57),'z',1,sage,2)
tabletop('Kitchen extension counter',(1.48,.967,.58),(1.26,.075,.64),stone)
lathe('Stoneware bowl',(1.20,1.01,.57),[(0,.10),(.03,.13),(.11,.18),(.12,.18)],ivory)
for q in [(1.13,1.12,.54),(1.27,1.12,.6),(1.2,1.15,.48)]:
 soft('Fruit',q,(.105,.105,.107),petal if q[0]<1.2 else red,False,.8,12,6)
bottle((1.89,1.01,.53),sage,.22)
cabinet_panel((3.2,.58,5.31),(1.20,1.16,.56),'z',-1,oak,2)
tabletop('Pantry counter',(3.2,1.18,5.31),(1.25,.08,.61),walnut)
for x,m in [(2.89,ivory),(3.22,sage),(3.48,clay)]:bottle((x,1.23,5.31),m,.24)
disc('Analog kitchen clock',(1.15,2.42,.245),.24,.045,white,'z',True)
ring('Clock wood bezel',(1.15,2.42,.28),.24,.018,walnut,'z')
for j in range(12):
 a=2*pi*j/12
 rod('Clock tick',(1.15+.19*sin(a),2.42+.19*cos(a),.31),(1.15+.218*sin(a),2.42+.218*cos(a),.31),.009,iron)
rod('Clock minute',(1.15,2.42,.32),(1.13,2.59,.32),.010,iron)
rod('Clock hour',(1.15,2.42,.325),(1.24,2.47,.325),.013,iron)
# Bedroom: dresser and everyday personal objects.
cabinet_panel((-2.95,.50,-.57),(1.64,1.0,.60),'z',-1,oak,3)
tabletop('Dresser rounded top',(-2.95,1.03,-.57),(1.72,.075,.65),walnut)
for x,m,h in [(-3.35,clay,.15),(-3.05,white,.19),(-2.73,sage,.24)]:bottle((x,1.075,-.59),m,h)
book((-2.42,1.10,-.57),.27,.21,.05,navy)
# Linen hamper near wall, molded rim and woven ribs.
lathe('Bedroom wicker hamper',(-4.30,0,-3.75),[(0,.22),(.05,.25),(.62,.29),(.66,.30)],card,True)
ring('Hamper rim',(-4.30,.66,-3.75),.29,.025,oak,'y')
for i in range(18):
 a=i*2*pi/18
 rod('Wicker vertical',(-4.30+.25*cos(a),.10,-3.75+.25*sin(a)),(-4.30+.285*cos(a),.62,-3.75+.285*sin(a)),.015,lightoak)
soft('Folded laundry',(-4.30,.67,-3.75),(.46,.13,.45),cream,False,.42,18,9)
# Laundry: basket and a small folding counter near the service wall.
lathe('Laundry plastic basket',(5.95,0,-4.38),[(0,.24),(.08,.26),(.55,.30),(.58,.33)],sage,True)
ring('Laundry molded rim',(5.95,.58,-4.38),.32,.023,white,'y')
for i in range(16):
 a=2*pi*i/16
 rod('Laundry basket vent',(5.95+.282*cos(a),.18,-4.38+.282*sin(a)),(5.95+.299*cos(a),.49,-4.38+.299*sin(a)),.018,iron)
soft('Linen in basket',(5.95,.58,-4.38),(.49,.18,.47),blue,False,.42,18,9)
box('Laundry wall shelf',(9.91,1.54,-3.20),(.48,.085,1.20),oak,.022)
for z,m in [(-3.60,white),(-3.20,sage),(-2.8,blue)]:bottle((9.87,1.59,z),m,.31)
# Real bathroom: open-access shower, pedestal sink, ceramic toilet with seat.
# Shower tray has rounded lip. Doorway and mouse tunnel remain unobstructed.
box('Ceramic shower tray',(-2.63,.047,-8.02),(1.19,.09,1.06),white,.045)
box('Shower anti-slip insert',(-2.63,.10,-8.02),(1.05,.022,.92),stone_light,.018,False)
disc('Shower drain',(-2.26,.116,-8.03),.074,.012,chrome,'y')
for z in [-8.43,-7.60]:rod('Shower rail',(-3.20,.14,z),(-3.20,2.18,z),.028,chrome,True)
rod('Shower top rail',(-3.20,2.18,-8.47),(-2.02,2.18,-8.47),.028,chrome)
tube('Curved shower pipe',[(-3.23,.96,-8.27),(-3.17,1.86,-8.27),(-2.99,2.01,-8.27),(-2.88,1.99,-8.27)],.022,chrome)
disc('Shower head',(-2.88,1.97,-8.27),.115,.075,chrome,'y')
for i in range(7):
 a=i*2*pi/7;disc('Shower nozzle',(-2.88+.07*cos(a),1.925,-8.27+.07*sin(a)),.009,.012,iron,'y')
# Toilet tank, pedestal, bowl, molded seat and flush hardware.
box('Toilet cistern',(-.87,.83,-8.43),(.69,.65,.29),white,.085)
box('Toilet cistern lid',(-.87,1.17,-8.43),(.73,.075,.32),ivory,.035)
disc('Flush button',(-.87,1.214,-8.42),.055,.018,chrome,'y')
lathe('Toilet pedestal',(-.87,0,-7.98),[(0,.22),(.06,.24),(.29,.16),(.40,.21)],white,True)
lathe('Porcelain bowl',(-.87,.22,-7.98),[(0,.18),(.13,.27),(.28,.34),(.31,.34),(.31,.25),(.23,.20),(.16,.09)],white,True,32)
disc('Bowl water surface',(-.87,.37,-7.98),.095,.009,glass,'y')
ring('Toilet seat',(-.87,.554,-7.98),.302,.036,ivory,'y',True)
# Pedestal vanity with inset basin and tap. Width is shallow and wall mounted.
lathe('Sink pedestal',(-2.99,0,-6.45),[(0,.18),(.05,.21),(.68,.13),(.72,.17)],white,True)
lathe('Porcelain sink',(-2.99,.70,-6.45),[(0,.17),(.10,.28),(.16,.31),(.16,.25),(.08,.16),(.06,.04)],white,True,32)
disc('Sink drain',(-2.99,.768,-6.45),.045,.014,chrome,'y')
tube('Sink tap',[(-3.17,.84,-6.45),(-3.17,1.01,-6.45),(-3.03,1.04,-6.45),(-2.90,1.00,-6.45),(-2.90,.96,-6.45)],.023,chrome)
box('Mirror backing',(-3.21,1.74,-6.45),(.055,.78,.68),iron,.024)
box('Bathroom reflective mirror',(-3.175,1.74,-6.45),(.018,.72,.62),glass,.012,False)
rod('Towel rail',(-.24,1.24,-7.48),(-.24,1.24,-6.98),.028,chrome)
soft('Hanging hand towel',(-.17,1.01,-7.23),(.13,.51,.38),teal,False,.37,18,9)
# Exterior daily-use objects: rubbish bins and hose reel by rear side.
for x,m in [(9.15,sage),(10.04,iron)]:
 box('Outdoor refuse bin',(x,.56,-10.05),(.69,1.12,.71),m,.07)
 box('Refuse bin lid',(x,1.13,-10.05),(.74,.12,.76),black,.035)
 for q in [-.23,.23]:disc('Refuse bin wheel',(x+q,.14,-10.43),.13,.08,black,'x',True)
 ring('Bin lid handle',(x,1.22,-10.05),.11,.022,iron,'y')
box('Wall-mounted hose reel frame',(10.67,.86,-6.10),(.12,.64,.66),iron,.028)
for rr in [.14,.19,.24,.29]:ring('Coiled garden hose',(10.75,.86,-6.10),rr,.024,green,'x')
tube('Hose tail',[(10.78,.58,-6.11),(10.89,.38,-6.13),(10.84,.17,-6.39)],.025,green)
# A real patio chair, planter and small table make rear space less sterile.
chair((3.25,-10.8),1,teal)
furniture_table((4.55,-10.8),(.85,.70),.67,.09)
plant((4.55,.73,-10.8),.36)
endroom('habitation')
