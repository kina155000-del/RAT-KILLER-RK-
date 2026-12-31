"""Rebuild domestic furniture from independently measured groups. No old room GLB or world layout reused."""
import pathlib, json
source=pathlib.Path(__file__).with_name('build_house_furniture.py')
exec(compile(source.read_text().split('# ------------------- Sala -------------------')[0],str(source),'exec'))
from mathutils import Vector
groups=[]
room=""
# Keep the approved collision envelopes of existing cabinet/shelf fixtures;
# decoration is visual only and must not change player or rat routes.
collision_baseline=json.loads((pathlib.Path(ROOT)/"ambient_collision_baseline.json").read_text())
def group(id,fn,boxes=None,perches=None,hide=None,flat=False):
 before=set(bpy.context.scene.objects);fn()
 obs=set(bpy.context.scene.objects)-before
 bpy.context.view_layer.update()
 coords=[]
 for o in obs:
  ev=o.evaluated_get(bpy.context.evaluated_depsgraph_get())
  me=ev.to_mesh()
  for vert in me.vertices:
   q=ev.matrix_world@vert.co;coords.append((q.x,q.z,-q.y))
  ev.to_mesh_clear()
 lo=[round(min(q[i] for q in coords),4) for i in range(3)]
 hi=[round(max(q[i] for q in coords),4) for i in range(3)]
 auto=[[(lo[i]+hi[i])/2 for i in range(3)],[hi[i]-lo[i] for i in range(3)]]
 groups.append(dict(id=id,room=room,lo=lo,hi=hi,boxes=collision_baseline.get(id,boxes if boxes is not None else [auto]),perches=perches or [],hide=hide or [],flat=flat))
# Ambient accessories are measured independently on the actual furniture top.
# Keep the original clearance envelope and verify support before room export.
mounted=[]
def on_top(id,x,y,z,w,d,fn):
 before=set(bpy.context.scene.objects);fn()
 bpy.context.view_layer.update()
 coords=[]
 for o in set(bpy.context.scene.objects)-before:
  ev=o.evaluated_get(bpy.context.evaluated_depsgraph_get());me=ev.to_mesh()
  for v in me.vertices:
   q=ev.matrix_world@v.co;coords.append((q.x,q.z,-q.y))
  ev.to_mesh_clear()
 lo=[min(q[k] for q in coords) for k in range(3)]
 hi=[max(q[k] for q in coords) for k in range(3)]
 assert abs(lo[1]-y)<.012, (id,'support height',lo[1],y)
 assert lo[0]>=x-w/2-.002 and hi[0]<=x+w/2+.002 and lo[2]>=z-d/2-.002 and hi[2]<=z+d/2+.002, (id,'overhang',lo,hi,(x,y,z,w,d))
 mounted.append(dict(id=id,room=room,lo=[round(v,5) for v in lo],hi=[round(v,5) for v in hi],surface=[x,y,z,w,d]))
def supported_lamp(id,x,y,z,sx,sz,w,d,h=.40,r=.095):
 on_top(id,sx,y,sz,w,d,lambda:lamp((x,y,z),h,r))
# Books are real three-part bound volumes: page block, two covers and
# narrow spine; original printed graphic-novel art appears on a separate UV face.
collector_atlas=mat('Printed collector cover and spine',(.7,.7,.7),.78)
tex=bpy.data.images.load(str(pathlib.Path(ROOT)/'collector_atlas.png'));tex.pack()
nt=collector_atlas.node_tree
tn=nt.nodes.new('ShaderNodeTexImage');tn.image=tex;tn.interpolation='Linear'
nt.links.new(tn.outputs['Color'],nt.nodes.get('Principled BSDF').inputs['Base Color'])
page_color=mat('Book pages ivory',(.78,.75,.68),.94)
cover_colors=[blue,iron,clay,teal,navy,red,cream,gold,navy,blue,iron,tealdark]
def page_face(id,vs,kind,index):
 ob=mesh(id,vs,[(0,1,2,3)],collector_atlas,False,False)
 if kind=='cover':
  x0=(index%4)*256+2;x1=x0+252;y0=(index//4)*256+2;y1=y0+252
 else:
  x0=round(index*1024/12)+2;x1=round((index+1)*1024/12)-2;y0=770;y1=1022
 uv=[(x0/1024,1-y1/1024),(x1/1024,1-y1/1024),(x1/1024,1-y0/1024),(x0/1024,1-y0/1024)]
 for loop in ob.data.loops:ob.data.uv_layers.active.data[loop.index].uv=uv[loop.vertex_index]
def upright_book(x,y,z,index,w=.18,h=.28,d=.041,spine_out=False):
 # Draw a front-facing volume then rotate it 90 degrees to show spine.
 before=set(bpy.context.scene.objects)
 m=cover_colors[index%12]
 box('Bound paper pages',(x,y+h/2,z),(w-.012,h-.014,d-.006),page_color,.004,False)
 for side in [-1,1]:
  box('Printed board cover',(x,y+h/2,z+side*(d/2-.0015)),(w,h,.004),m,.0015,False)
 box('Book spine',(x-w/2+.002,y+h/2,z),(.005,h,d),m,.0015,False)
 for j in range(4):
  yy=y+.012+(h-.024)*(j+1)/5
  box('Page fore-edge fine line',(x+w/2-.005,yy,z),(.002,.001,d-.010),paper,.0,False)
 zz=z+d/2+.001
 page_face('Illustrated novel cover',[(x-w/2+.003,y+.003,zz),(x+w/2-.003,y+.003,zz),(x+w/2-.003,y+h-.003,zz),(x-w/2+.003,y+h-.003,zz)],'cover',index%12)
 xx=x-w/2-.001
 page_face('Lettered book spine',[(xx,y+.003,z-d/2+.001),(xx,y+.003,z+d/2-.001),(xx,y+h-.003,z+d/2-.001),(xx,y+h-.003,z-d/2+.001)],'spine',index%12)
 if spine_out:
  from mathutils import Matrix
  pivot=Vector(xyz((x,y,z)));tr=Matrix.Translation(pivot)@Matrix.Rotation(pi/2,4,'Z')@Matrix.Translation(-pivot)
  for ob in set(bpy.context.scene.objects)-before:ob.matrix_world=tr@ob.matrix_world
def horizontal_book(x,y,z,index,w=.22,d=.16,t=.032):
 # Build upright then lay the book face-up: real title and paper layers remain.
 before=set(bpy.context.scene.objects)
 upright_book(x,y,z,index,w,d,t)
 from mathutils import Matrix
 pivot=Vector(xyz((x,y,z)))
 tr=Matrix.Translation(Vector(xyz((x,y+t/2,z+d/2))))@Matrix.Rotation(-pi/2,4,'X')@Matrix.Translation(-pivot)
 for ob in set(bpy.context.scene.objects)-before:ob.matrix_world=tr@ob.matrix_world
def books(x,y,z,w=.22,d=.17,n=3,offset=0):
 for i in range(n):
  horizontal_book(x+.005*(i%2),y+.032*i,z,(offset+i)%12,w-.009*i,d,.032)
# Original collectible figurines: small grounded painted vinyl animals and
# a stylized original explorer on a molded display stand.
vinyl_black=mat('Vinyl black',(.045,.045,.055),.46)
vinyl_skin=mat('Vinyl peach',(.82,.52,.33),.67)
vinyl_hair=mat('Vinyl amber',(.68,.31,.075),.55)
vinyl_white=mat('Vinyl warm white',(.86,.86,.78),.68)
wax=mat('Glowing amber lava wax',(.90,.18,.055),.29)
nd=wax.node_tree.nodes.get('Principled BSDF');nd.inputs['Emission Color'].default_value=(1,.24,.035,1);nd.inputs['Emission Strength'].default_value=.6
lava_glass=mat('Tinted lava lamp glass',(.75,.32,.22),.20)
nd=lava_glass.node_tree.nodes.get('Principled BSDF');nd.inputs['Alpha'].default_value=.20
lava_glass.surface_render_method='DITHERED'
def lava_lamp(x,y,z,h=.32):
 r=h*.18
 lathe('Brushed lava lamp foot',(x,y,z),[(0,r),(.025,r*1.10),(.065,r*.82)],steel,False,20)
 lathe('Tinted tapered lava vessel',(x,y+.065,z),[(0,r*.76),(.04,r*.91),(h-.12,r*.65)],lava_glass,False,24)
 for i,(dy,dx,k) in enumerate([(h*.31,-.010,1.0),(h*.53,.012,.74),(h*.71,-.008,.48)]):
  soft('Lava wax blob',(x+dx,y+dy,z),(r*1.34*k,r*1.0*k,r*1.2*k),wax,False,.74,16,10)
 lathe('Lava lamp silver cap',(x,y+h-.055,z),[(0,r*.67),(.043,r*.47),(.055,r*.27)],steel,False,20)
def vinyl_cat(x,y,z,bunny=False):
 h=.19 if bunny else .15;c=vinyl_white if bunny else cream
 soft('Collectible vinyl body',(x,y+h*.40,z),(.11,h*.75,.095),c,False,.55,18,10)
 soft('Collectible vinyl head',(x,y+h*.72,z+.012),(.13,.11,.11),c,False,.62,18,10)
 for side in [-1,1]:
  if bunny:soft('Long rabbit ear',(x+side*.043,y+h*.72+.084,z),(.035,.095,.040),c,False,.72,12,8)
  else:rod('Pointed cat ear',(x+side*.05,y+h*.72+.033,z),(x+side*.055,y+h*.72+.085,z),.029,c,False,.003)
  soft('Tiny eye',(x+side*.029,y+h*.74,z+.065),(.014,.020,.009),vinyl_black,False,.7,10,6)
  soft('Vinyl foot',(x+side*.033,y+.022,z+.025),(.049,.044,.057),c,False,.55,12,6)
 soft('Tiny nose',(x,y+h*.59,z+.065),(.018,.012,.007),clay,False,.7,10,6)
def explorer(x,y,z,col=blue):
 lathe('Collectible circular plinth',(x,y,z),[(0,.054),(.012,.054),(.017,.043)],iron,False,20)
 for side in [-1,1]:
  rod('Vinyl leg',(x+side*.020,y+.017,z),(x+side*.020,y+.078,z),.016,navy,False,.019)
  soft('Boot',(x+side*.020,y+.026,z+.012),(.032,.023,.051),iron,False,.50,12,6)
  rod('Collectible arm',(x+side*.032,y+.10,z),(x+side*.047,y+.065,z+.014),.014,col)
 soft('Miniature jacket',(x,y+.09,z),(.075,.073,.052),col,False,.48,16,8)
 soft('Miniature head',(x,y+.156,z),(.105,.103,.09),vinyl_skin,False,.66,20,12)
 soft('Sculpted hair cap',(x,y+.181,z-.008),(.112,.080,.101),vinyl_hair,False,.55,18,10)
 for side in [-1,1]:
  soft('Figurine eye',(x+side*.021,y+.154,z+.044),(.015,.018,.009),vinyl_black,False,.7,10,6)
  rod('Pointed sculpted fringe',(x+side*.029,y+.20,z+.031),(x+side*.035,y+.161,z+.046),.017,vinyl_hair,False,.002)
def small_plant(x,y,z):
 lathe('Tiny ceramic planter',(x,y,z),[(0,.043),(.025,.050),(.087,.061),(.10,.06)],terracotta,False,18)
 lathe('Planter soil',(x,y+.092,z),[(0,.053),(.005,.053)],soil,False,18)
 for i in range(6):
  a=i*pi/3
  tip=(x+.048*cos(a),y+.15+.028*sin(i),z+.045*sin(a))
  rod('Tiny succulent stem',(x,y+.10,z),tip,.005,green)
  soft('Succulent leaf',tip,(.062,.064,.039),green2 if i%2 else green,False,.74,12,8)
def clock(x,y,z):
 box('Bedside clock casing',(x,y+.081,z),(.15,.162,.075),iron,.025,False)
 disc('Ivory clock face',(x,y+.081,z+.041),.060,.007,ivory,'z')
 for i in range(12):
  a=i*2*pi/12
  disc('Clock marker',(x+.050*sin(a),y+.081+.050*cos(a),z+.046),.003,.003,iron,'z',False,8)
 tube('Clock hands',[(x+.020,y+.111,z+.049),(x,y+.081,z+.049),(x-.033,y+.062,z+.049)],.004,iron)
def vase(x,y,z):
 lathe('Glazed vase',(x,y,z),[(0,.055),(.025,.07),(.12,.075),(.18,.035),(.20,.04)],terracotta)
 for i in range(4):
  a=i*pi*.5;tip=(x+.065*cos(a),y+.32+.018*i,z+.065*sin(a))
  rod('Flower stem',(x,y+.17,z),tip,.006,green)
  soft('Dried flower',tip,(.055,.05,.055),petal,False,.7,12,6)
def remote(x,y,z):
 box('Remote control',(x,y+.014,z),(.085,.028,.19),iron,.009,False)
 for i in range(4):
  box('Remote button',(x,y+.031,z-.065+i*.04),(.048,.007,.018),red if i==0 else steel,.003,False)
def jar(x,y,z,m=ivory,r=.055,h=.15):
 lathe('Ceramic storage jar',(x,y,z),[(0,r*.87),(.014,r),(h-.015,r),(h,r*.9)],m)
 lathe('Jar lid',(x,y+h,z),[(0,r),(.019,r),(.024,r*.8)],oak)
def tissue(x,y,z):
 box('Tissue box',(x,y+.045,z),(.18,.09,.115),blue,.015,False)
 soft('Folded tissue',(x,y+.104,z),(.09,.055,.04),cream,False,.6,16,8)
def tray(x,y,z,w=.24,d=.16):
 box('Small wooden tray',(x,y+.012,z),(w,.024,d),oak,.014,False)
 for s in [-1,1]:
  box('Tray edge',(x+s*(w/2-.01),y+.033,z),(.02,.035,d),walnut,.007,False)
def basebox(x,y,z,w,h,d):return [[x,y,z],[w,h,d]]
def legs(x,z,w,d,bottom,margin=.14):
 return [basebox(x+sx*(w/2-margin),bottom/2,z+sz_*(d/2-margin),.15,bottom,.15) for sx in [-1,1] for sz_ in [-1,1]]
def table(id,x,z,w,d,h,thick=.11,stuff=None):
 def make():
  furniture_table((x,z),(w,d),h-thick/2,thick)
  if stuff:on_top(id+'_accessories',x,h,z,w,d,stuff)
 group(id,make,[basebox(x,h-thick/2,z,w,thick,d)]+legs(x,z,w,d,h-thick),[dict(name=id,rect=[x-w/2,z-d/2,w,d],top=h)],dict(id=id,point=[x,0,z],height=h-thick-.04,radius=.35))
def seat(id,x,z,facing=1,yaw=0):
 def make():
  before=set(bpy.context.scene.objects);chair((x,z),facing)
  if yaw:
   from mathutils import Matrix
   pivot=Vector(xyz((x,0,z)))
   tr=Matrix.Translation(pivot)@Matrix.Rotation(yaw,4,'Z')@Matrix.Translation(-pivot)
   for ob in set(bpy.context.scene.objects)-before:ob.matrix_world=tr@ob.matrix_world
 group(id,make,perches=[dict(name=id,rect=[x-.24,z-.24,.48,.48],top=.55)])
 groups[-1]["yaw"]=yaw;groups[-1]["facing"]=facing
def credenza(id,x,z,w,d,h,m=oak,face=1,props=None):
 def make():
  cabinet_panel((x,h/2,z),(w,h,d),'z',face,m,max(1,round(w/.65)))
  box('Rounded top',(x,h+.025,z),(w+.04,.05,d+.04),walnut,.023)
  if props:on_top(id+'_accessories',x,h+.05,z,w+.04,d+.04,lambda:props(x,h+.05,z))
 group(id,make)
def bed(id,x,z,w,d,blank):
 clear=.44;top=.83
 def make():
  box('Solid timber bed frame',(x,.51,z),(w,.14,d),walnut,.052)
  for sx in [-1,1]:
   for dz in [-1,1]:
    rod('Bed leg',(x+sx*(w/2-.16),.018,z+dz*(d/2-.16)),(x+sx*(w/2-.16),clear,z+dz*(d/2-.16)),.053,oak,True,.064)
  box('Low rounded mattress',(x,.705,z),(w-.12,.25,d-.12),cream,.045,True)
  box('Timber headboard',(x,.66,z-d/2+.075),(w,1.12,.15),oak,.06)
  soft('Headboard fabric',(x,.87,z-d/2+.17),(w-.20,.60,.13),teal,True,.44)
  # Quilted bed covering fitted to mattress, with shallow irregular folds.
  vs=[];fs=[];nx=22;nz=26
  for j in range(nz+1):
   v=j/nz
   for i in range(nx+1):
    u=i/nx;vs.append((x+(u-.5)*(w-.15),.837+.0015*sin(13*u+9*v)+.0008*cos(30*u-9*v),z-d*.13+v*d*.56))
  for j in range(nz):
   for i in range(nx):
    k=j*(nx+1)+i;fs.append((k,k+nx+1,k+nx+2,k+1))
  ob=mesh('Folded woven quilt',vs,fs,blank);mod=ob.modifiers.new('Quilt thickness','SOLIDIFY');mod.thickness=.007
  for i in [3,8,13,18]:tube('Quilt stitch',[(vs[j*(nx+1)+i][0],vs[j*(nx+1)+i][1]+.002,vs[j*(nx+1)+i][2]) for j in range(nz+1)],.0015,blank)
  np=2 if w>1.5 else 1
  for i in range(np):soft('Pillow',(x+(i-(np-1)/2)*w*.43,.881,z-d*.32),(w*.37 if np==2 else w*.73,.102,.52),cream,True,.43)
  box('Flat folded sheet trim',(x,.845,z+d*.34),(w-.24,.017,.32),teallight,.007,False)
 group(id,make,[basebox(x,.51,z,w,.14,d),basebox(x,.705,z,w-.12,.25,d-.12),basebox(x,.66,z-d/2+.075,w,1.12,.15)]+legs(x,z,w,d,clear,.16),[dict(name=id,rect=[x-(w-.12)/2,z-(d-.12)/2,w-.12,d-.12],top=top)],dict(id=id,point=[x,0,z+.25],height=clear,radius=.38))
def wardrobe(id,x,z,w,face=1):
 credenza(id,x,z,w,.66,1.95,sage,face)
def plant_group(id,x,z,h=.95):
 group(id,lambda:plant((x,0,z),h))
def wall_frame(id,x,z,y,side=1):
 group(id,lambda:art((x,y,z),.82,.60,'z',side,blue),[],flat=True)
def washer(id,x,z):
 def make():
  box('Enamel shell',(x,.49,z),(.76,.98,.71),white,.06)
  box('Inset controls',(x,.86,z+.362),(.67,.14,.025),iron,.018)
  disc('Washer dial',(x+.21,.86,z+.39),.047,.035,chrome,'z')
  disc('Door ring',(x,.48,z+.378),.275,.08,steel,'z',True,32)
  disc('Glass door',(x,.48,z+.428),.213,.025,glass,'z',True,32)
  for yy in [.99,1.04]:soft('Folded linen',(x,yy,z),(.55,.052,.40),blue if yy>.99 else cream,False,.4,16,8)
 group(id,make)
def sink(id,x,z,face=1):
 def make():
  cabinet_panel((x,.43,z),(.93,.86,.64),'z',1,sage,2)
  for xx in [-.40,.40]:box('Sink rim',(x+xx,.90,z),(.14,.10,.66),stone_light,.025)
  for zz in [-.265,.265]:box('Sink rim',(x,.90,z+zz),(.67,.10,.13),stone_light,.024)
  box('Sink basin',(x,.84,z),(.65,.04,.41),steel,.026)
  tube('Curved faucet',[(x,.95,z-.23),(x,1.17,z-.23),(x,1.26,z-.14),(x,1.26,z+.03),(x,1.17,z+.07)],.025,chrome,True)
  if id=='lavabo':
   on_top(id+'_soap',x+.40,.95,z,.14,.66,lambda:box('Soap bar',(x+.40,.97,z+.14),(.095,.04,.13),ivory,.018,False))
   on_top(id+'_toothbrush',x-.40,.95,z,.14,.66,lambda:jar(x-.40,.95,z-.12,blue,.045,.125))
  elif id=='lavadero':
   on_top(id+'_soap',x+.40,.95,z,.14,.66,lambda:box('Cleaning sponge',(x+.40,.971,z+.13),(.10,.042,.13),gold,.01,False))
  else:
   on_top(id+'_soap',x+.40,.95,z,.14,.66,lambda:jar(x+.40,.95,z+.13,sage,.045,.18))
 def oriented():
  before=set(bpy.context.scene.objects);make()
  if face<0:
   from mathutils import Matrix
   pivot=Vector(xyz((x,0,z)))
   transform=Matrix.Translation(pivot)@Matrix.Rotation(pi,4,'Z')@Matrix.Translation(-pivot)
   for ob in set(bpy.context.scene.objects)-before:ob.matrix_world=transform@ob.matrix_world
 group(id,oriented)
def shelf(id,x,z,w,h=1.9):
 def make():
  for sx in [-1,1]:box('Shelf upright',(x+sx*(w/2-.04),h/2,z),(.08,h,.43),walnut,.018)
  levels=[.15,.70,1.25,h-.05] if h>1.6 else [.15,.56,.99,h-.05]
  for j,yy in enumerate(levels):
   box('Shelf plank',(x,yy,z),(w,.09,.43),oak,.014)
   y=yy+.045
   def shelf_display():
    if id=='biblioteca':
     if j==0:
      for i in range(5):upright_book(x-.47+i*.060,y,z, i,.19,.26+.008*(i%2),.043,True)
      upright_book(x-.04,y,z-.055,5,.20,.30,.045)
      books(x+.22,y,z+.022,.20,.16,3,6)
      vinyl_cat(x+.43,y,z+.025)
     elif j==1:
      upright_book(x-.38,y,z-.035,8,.21,.30,.045)
      books(x-.10,y,z+.015,.22,.17,3,9)
      lava_lamp(x+.15,y,z,.34)
      small_plant(x+.39,y,z+.025)
     elif j==2:
      for i in range(4):upright_book(x-.45+i*.068,y,z,8+i,.18,.28+.01*(i%2),.046,True)
      upright_book(x-.02,y,z-.03,1,.21,.32,.037)
      explorer(x+.23,y,z+.04,red)
      vinyl_cat(x+.43,y,z+.01,True)
     else:
      vase(x-.35,y,z);books(x+.20,y,z,.24,.18,3,3);explorer(x+.43,y,z,teal)
    else:
     if j==0:
      for i in range(4):upright_book(x-.32+i*.056,y,z,i+4,.18,.26+.01*(i%2),.039,True)
      books(x+.03,y,z,.20,.16,3,10)
      vinyl_cat(x+.29,y,z+.035)
     elif j==1:
      upright_book(x-.25,y,z-.035,6,.18,.28,.038)
      lava_lamp(x+.02,y,z,.29)
      explorer(x+.26,y,z+.015,blue)
     elif j==2:
      upright_book(x-.24,y,z-.04,9,.18,.28,.04)
      books(x+.025,y,z+.035,.18,.15,2,0)
      small_plant(x+.28,y,z)
     else:
      tissue(x-.23,y,z);small_plant(x+.20,y,z)
   on_top(id+('_top' if j==3 else '_shelf_'+str(j+1)),x,y,z,w-.16 if j<3 else w,.43,lambda:around(x,z,pi,shelf_display) if id=='estante_invitados' else shelf_display())
 group(id,make)

reset()
room="sala"
# Newly composed sitting area: TV opposite sofa, no pot overlapping television.
# Spread the seating along the long axis of the room rather than forcing
# furniture into a thin lane. Sofa faces east, television faces west.
def around(x,z,yaw,fn):
 from mathutils import Matrix
 before=set(bpy.context.scene.objects);fn()
 pivot=Vector(xyz((x,0,z)));tr=Matrix.Translation(pivot)@Matrix.Rotation(yaw,4,'Z')@Matrix.Translation(-pivot)
 for ob in set(bpy.context.scene.objects)-before:ob.matrix_world=tr@ob.matrix_world
def facing_sofa():
 x,z=-9.03,3.70;w=2.62;d=.99
 def make():
  soft('Lifted upholstered base',(x,.495,z),(w,.25,d),teal,True,.43)
  for sx in [-1,1]:
   for sd in [-1,1]:rod('Turned sofa foot',(x+sx*1.15,.025,z+sd*.35),(x+sx*1.15,.37,z+sd*.35),.046,walnut,True,.067)
  soft('Sofa back',(x,.86,z+.38),(w,.68,.24),tealdark,True,.42)
  for sx in [-1,1]:soft('Sofa arm',(x+sx*1.17,.73,z),(.27,.35,.94),teal,True,.45)
  for i in [-1,0,1]:
   xx=x+i*.708;soft('Sofa seat cushion',(xx,.686,z-.04),(.69,.17,.77),teallight,True,.42)
   soft('Sofa back cushion',(xx,.95,z+.29),(.69,.48,.18),teallight,True,.43)
   rectangle_pipe('Seat welt',(xx,.695,z-.04),(.64,.69),tealdark,.009)
  for dx,col in [(-.67,gold),(.69,cream)]:soft('Sofa accent pillow',(x+dx,.89,z+.15),(.28,.28,.17),col,False,.48)
 around(x,z,-pi/2,make)
group("sofa",facing_sofa,
 [basebox(-9.03,.495,3.70,.99,.25,2.62),basebox(-8.99,.686,3.70,.77,.17,2.14),basebox(-9.41,.86,3.70,.24,.68,2.62),
  basebox(-9.03,.73,2.53,.94,.35,.27),basebox(-9.03,.73,4.87,.94,.35,.27)]+legs(-9.03,3.70,.99,2.62,.37,.145),
 [dict(name="sofa",rect=[-9.375,2.63,.77,2.14],top=.771)],dict(id="sofa",point=[-9.03,0,3.70],height=.37,radius=.4))
group("sillon",lambda:sofa((-4.25,5.03),.95,True))
def coffee_props():
 for x,z in [(-6.55,3.58),(-6.29,3.61)]:box('Magazine',(x,.735,z),(.23,.025,.25),blue if x<-6.5 else paper,.006,False)
 cup((-6.04,.72,3.64),ivory)
 remote(-6.46,.72,4.16)
 vase(-6.03,.72,3.12)
# Long narrow table follows sofa's orientation.
table("mesa_sala",-6.25,3.65,.91,1.55,.72,.10,coffee_props)
def television():
 x=-2.25;z=2.65
 def make():
  cabinet_panel((x,.67,z),(2.05,.50,.57),'z',1,oak,3)
  box('Console top',(x,.945,z),(2.15,.06,.63),walnut,.028)
  for xx in [x-.9,x+.9]:
   for zz in [z-.20,z+.20]:rod('Console leg',(xx,.025,zz),(xx,.42,zz),.05,walnut,True)
  box('TV base',(x,1.02,z),(.52,.10,.34),iron,.032)
  box('Television bezel',(x,1.47,z),(1.57,.82,.12),black,.041)
  box('Display',(x,1.47,z+.066),(1.46,.72,.015),screen,.016)
 around(x,z,pi/2,make)
group("mueble_tv",television,[basebox(-2.25,.695,2.65,.70,.55,2.15),basebox(-2.25,1.47,2.65,.15,.82,1.57)]+legs(-2.25,2.65,.57,2.05,.42,.14),[dict(name="mueble_tv",rect=[-2.60,1.575,.70,2.15],top=.97)],dict(id="mueble_tv",point=[-2.25,0,2.65],height=.42,radius=.30))
plant_group("planta_sala",-4.36,1.93,1.08)
shelf("biblioteca",-6.6,1.85,1.25)
credenza("aparador_sala",-6.45,5.30,1.50,.45,.78,oak,-1,lambda x,y,z: (lamp((x-.45,y,z),.45),box('Radio',(x+.34,y+.12,z),(.41,.24,.20),iron,.025),books(x-.05,y,z,.20,.15,2),disc('Radio speaker',(x+.34,y+.13,z-.105),.075,.012,steel,'z')))
group("alfombra_sala",lambda:rug_model((-7.4,.045,3.65),(2.75,2.65)),[],flat=True)
wall_frame("cuadro_sala",-4.90,1.46,2.0,1)
endroom("rebuild_sala")
room="cocina"
# Counter run at front of kitchen, all functional fronts toward room.
sink("fregadero",7.65,5.25,-1)
# Sink and cabinets on the exterior wall face into the kitchen.
# Front-facing cooking unit and fridge placed on rear kitchen wall.
def stove():
 x=8.55;z=1.95
 box('Range oven',(x,.48,z),(.85,.96,.68),iron,.045)
 box('Oven glass',(x,.45,z+.35),(.67,.58,.025),glass,.03)
 handle('Oven rail',(x,.80,z+.375),.55,chrome)
 box('Cooktop',(x,.98,z),(.86,.045,.69),black,.03)
 for dx in [-.20,.2]:
  for dz in [-.15,.15]:ring('Burner',(x+dx,1.010,z+dz),.12,.014,steel,'y')
group("estufa",stove)
def fridge():
 x=9.55;z=1.95
 box('Refrigerator shell',(x,.98,z),(.75,1.96,.74),white,.08)
 for y,h in [(.68,1.24),(1.65,.54)]:
  box('Refrigerator door',(x,y,z+.38),(.70,h,.06),white,.035);handle('Bow handle',(x-.23,y,z+.43),.31,chrome,'y')
group("refrigerador",fridge)
credenza("encimera",6.63,1.85,2.60,.62,.88,sage,1,lambda x,y,z:(box('Cutting board',(x-.6,y+.018,z),(.40,.035,.26),oak,.015),plant((x+.90,y,z),.20),bottle((x+.25,y,z),white,.21),jar(x-.14,y,z+.14,ivory),jar(x+.08,y,z+.14,clay)))
def dish():
 for dx in [-.46,.46]:
  lathe('Dinner plate',(5.20+dx,.765,4.48),[(0,.105),(.016,.15),(.035,.16)],ivory)
  cup((5.20+dx,.76,4.70),blue)
 vase(5.20,.76,4.55)
 for x in [4.74,5.66]:box('Folded napkin',(x,.772,4.28),(.16,.024,.13),clay,.006,False)
table("mesa_cocina",5.20,4.55,1.48,1.03,.76,.10,dish)
seat("silla_norte",4.07,4.55,1,pi/2)
seat("silla_sur",6.33,4.55,1,-pi/2)
# Side chairs face the dining table, leaving the central aisle clear.
credenza("despensa",9.52,5.30,.78,.62,1.78,sage,-1)
credenza("buffet",2.7,5.31,1.10,.45,.81,oak,-1,lambda x,y,z:(bottle((x-.42,y,z),white,.24),lathe('Bowl',(x+.35,y,z),[(0,.09),(.11,.16)],ivory),jar(x-.20,y,z,clay),jar(x+.02,y,z,ivory)))
endroom("rebuild_cocina")
room="dormitorio"
# Main bedroom: full bed, access on both sides, closet and independent desk nook.
bed("cama",-7.35,-1.58,1.95,2.12,blue)
credenza("mesilla_izq",-8.86,-2.47,.55,.45,.54,oak,1,lambda x,y,z:(supported_lamp("lampara_mesilla_izq",x-.115,y,z-.055,x,z,.59,.49,.39,.085),clock(x+.12,y,z+.08)))
credenza("mesilla_der",-5.84,-2.47,.55,.45,.54,oak,1,lambda x,y,z:(supported_lamp("lampara_mesilla_der",x+.105,y,z-.05,x,z,.59,.49,.39,.085),books(x-.135,y,z+.08,.16,.145,2)))
wardrobe("armario",-3.25,-2.50,2.18)
table("escritorio",-4.95,.55,1.30,.65,.76,.10,lambda:(box('Notebook',(-4.94,.78,.69),(.38,.035,.26),navy,.009,False),supported_lamp("lampara_escritorio",-4.52,.76,.68,-4.95,.55,1.30,.65),jar(-5.40,.76,.68,ivory,.055,.125),box('Pencil',(-5.16,.765,.35),(.16,.01,.012),gold,.002,False)))
seat("silla_escritorio",-4.95,-.20,1)
credenza("comoda",-8.70,.64,1.65,.57,.88,oak,-1,lambda x,y,z:(lamp((x-.48,y,z),.45),bottle((x+.43,y,z),sage,.20),tray(x+.18,y,z),tissue(x-.10,y,z)))
wall_frame("cuadro_dormitorio",-7.35,-2.96,1.90,1)
group("alfombra_dormitorio",lambda:rug_model((-7.35,.043,.12),(1.95,.65)),[],flat=True)
# Wall-mounted reading nook: real brackets, printed comics, miniature
# vinyl figures, a lava lamp and succulent, just like a collector's display.
def bedroom_wall_shelves():
 x,z=-4.95,.82;w,d=1.28,.35
 for j,y in enumerate([1.48,2.00]):
  box('Floating collector shelf',(x,y-.025,z),(w,.05,d),white,.014)
  for dx in [-.49,.49]:
   box('Wall shelf bracket',(x+dx,y-.14,.974),(.05,.20,.043),white,.008,False)
   rod('Shelf diagonal brace',(x+dx,y-.23,.96),(x+dx,y-.05,.68),.019,white,False)
  def items():
   if j==0:
    upright_book(x-.43,y,z-.01,6,.19,.30,.04)
    for i in range(3):upright_book(x-.20+i*.056,y,z,2+i,.16,.26,.041,True)
    vinyl_cat(x+.10,y,z+.018,True);lava_lamp(x+.36,y,z,.32)
   else:
    books(x-.38,y,z,.22,.16,3,2);upright_book(x-.08,y,z-.015,9,.19,.30,.04)
    explorer(x+.16,y,z+.02,red);small_plant(x+.40,y,z)
  on_top("repisa_principal_"+str(j+1),x,y,z,w,d,lambda:around(x,z,pi,items))
group("repisas_coleccion_dormitorio",bedroom_wall_shelves,[],flat=True)
endroom("rebuild_dormitorio")
room="invitados"
bed("cama_invitados",-8.45,-7.23,1.30,2.08,teal)
credenza("mesilla_invitados",-6.30,-5.60,.53,.46,.52,oak,1,lambda x,y,z:(supported_lamp("lampara_invitados",x-.09,y,z-.04,x,z,.57,.50,.36,.078),clock(x+.11,y,z+.09)))
wardrobe("armario_invitados",-6.57,-7.84,1.10)
shelf("estante_invitados",-9.35,-5.30,.95,1.48)
wall_frame("cuadro_invitados",-6.36,-5.04,1.92,-1)
group("alfombra_invitados",lambda:rug_model((-7.52,.043,-6.66),(.62,1.42)),[],flat=True)
endroom("rebuild_invitados")
room="bano"
# Three independent bathroom fixtures; shower occupies its own corner.
def shower():
 x=-4.49;z=-7.79
 box('Shower pan',(x,.068,z),(1.25,.13,1.27),white,.041)
 for xx in [x-.62,x+.62]:
  box('Shower glass edge',(xx,1.08,z-.46),(.045,2.02,.32),steel,.014)
 box('Shower back tile',(x,1.04,z-.61),(1.17,1.92,.05),stone_light,.012)
 rod('Shower riser',(x,.95,z-.54),(x,2.0,z-.54),.023,chrome)
 tube('Shower arm',[(x,2,z-.54),(x,2.03,z-.28),(x,1.96,z-.20)],.024,chrome)
 disc('Shower head',(x,1.95,z-.20),.13,.045,chrome,'y')
 disc('Shower drain',(x,.141,z+.14),.063,.012,steel,'y')
group("ducha",shower,[basebox(-4.49,.068,-7.79,1.25,.13,1.27),basebox(-4.49,1.04,-8.4,1.17,1.92,.06)])
def toilet():
 x=-2.45;z=-7.70
 soft('Porcelain base',(x,.25,z+.19),(.49,.45,.65),white,True,.48)
 soft('Seat',(x,.48,z+.20),(.51,.09,.63),white,True,.38)
 box('Water tank',(x,.76,z-.30),(.52,.54,.29),white,.058)
 box('Tank lid',(x,1.04,z-.30),(.54,.065,.31),white,.024)
 disc('Flush button',(x,1.08,z-.28),.05,.02,chrome,'y')
group("inodoro",toilet)
sink("lavabo",-3.75,-5.39,-1)
# Vanity front faces into the bathroom.
group("espejo",lambda:(box('Mirror frame',(-3.75,1.63,-5.025),(.85,.81,.055),chrome,.025),box('Mirror glass',(-3.75,1.63,-5.061),(.77,.73,.015),glass,.012)),[],flat=True)
def bath_towel():
 x,y,z=-1.65,1.38,-6.47
 for q in [-.21,.21]:rod('Towel wall bracket',(x+.037,y,z+q),(x-.055,y,z+q),.022,chrome)
 rod('Towel rail',(x-.055,y,z-.23),(x-.055,y,z+.23),.016,chrome)
 soft('Hanging hand towel',(x-.072,y-.17,z),(.075,.38,.33),blue,False,.43,18,10)
group("toalla_bano",bath_towel,[],flat=True)
group("alfombra_bano",lambda:rug_model((-3.78,.043,-6.54),(.76,.55)),[],flat=True)
endroom("rebuild_bano")
room="servicio"
washer("lavadora",7.40,-3.82);washer("secadora",8.45,-3.82)
sink("lavadero",9.48,-3.82)
credenza("limpieza",4.75,-3.75,1.45,.61,1.75,sage,1)
def basket():
 lathe('Woven basket',(5.94,0,-3.77),[(0,.22),(.10,.28),(.60,.29),(.65,.27)],terracotta,True)
 for y in [.12,.24,.36,.48,.60]:ring('Wicker rib',(5.94,y,-3.77),.29,.012,oak,'y')
 soft('Laundry',(5.94,.64,-3.77),(.48,.14,.48),cream)
group("cesto",basket)
credenza("almacen_servicio",5.95,.65,2.30,.54,.90,oak,-1,lambda x,y,z:(bottle((x-.65,y,z),blue,.29),jar(x-.38,y,z,ivory),jar(x-.16,y,z,sage),box('Folded towel',(x+.40,y+.04,z),(.50,.08,.32),cream,.022)))
# Folding island and drying rack give the laundry its own purposeful work
# zones; both maintain more than a metre between opposing appliances.
def folded_linen():
 for j in range(3):
  soft('Folded bath towel',(6.31,.805+j*.045,-1.78),(.48,.055,.36),cream if j%2 else blue,False,.43,16,8)
 box('Laundry basket lid',(7.07,.81,-1.68),(.40,.06,.28),sage,.023)
 jar(6.76,.78,-1.93,blue,.052,.135)
table("mesa_doblado",6.65,-1.75,1.70,.79,.78,.10,folded_linen)
def drying_rack():
 x,z=9.60,-.92
 for xx in [x-.24,x+.24]:
  for zz in [z-.53,z+.53]:
   rod('Drying rack upright',(xx,.025,zz),(xx,1.30,zz),.023,steel,True)
 for zz in [z-.53,z+.53]:
  rod('Rack crossbar',(x-.24,1.30,zz),(x+.24,1.30,zz),.026,steel,True)
 for i in range(5):
  zz=z-.43+i*.215;rod('Drying line',(x-.24,1.28,zz),(x+.24,1.28,zz),.012,chrome)
 for i in range(3):
  zz=z-.37+i*.37;soft('Hanging towel',(x,1.05,zz),(.43,.40,.065),[cream,blue,teallight][i],False,.38,18,8)
group("tendedero",drying_rack)
endroom("rebuild_servicio")
room="bodega"
table("banco_acceso",3.15,-8.15,1.50,.50,.58,.09,lambda:(books(3.52,.58,-8.13,.23,.20,2),box("Folded work gloves",(2.88,.61,-8.11),(.26,.06,.20),clay,.018,False)))
wall_frame("cuadro_bodega",3.15,-8.55,2.24,1)
def coats():
 box('Coat hook rail',(2.75,1.57,-8.55),(1.05,.13,.07),walnut,.018)
 for x in [2.43,2.75,3.07]:tube('Coat hook',[(x,1.58,-8.50),(x,1.47,-8.45),(x,1.47,-8.38),(x,1.54,-8.36)],.019,chrome)
 # Properly hung scarf drapes from actual curved hooks.
 for x,col in [(2.43,blue),(3.07,clay)]:
  tube('Scarf draped over hook',[(x,1.54,-8.36),(x+.025,1.44,-8.36),(x+.055,1.15,-8.35)],.026,col)
  soft('Hanging scarf fabric',(x+.055,1.19,-8.35),(.13,.39,.045),col,False,.5,16,8)
group("perchero_bodega",coats,[],flat=True)
endroom("rebuild_bodega")
room="pasillo"
credenza("zapatero",.96,-.1,.43,.64,.66,oak,-1,lambda x,y,z:(tray(x,y,z,.20,.23),jar(x,y,z+.20,ivory,.045,.10)))
# hallway central rug flat; clear of both door swings.
group("alfombra_pasillo",lambda:rug_model((0,.043,-1.2),(.76,2.5)),[],flat=True)
def hall_clock():
 # Left wall x=-1.20, z=4.0, actual non-door wall region near hall entry.
 x,y,z=-1.20,2.36,3.65
 disc('Wall clock walnut case',(x+.035,y,z),.185,.07,walnut,'x')
 disc('Wall clock face',(x+.074,y,z),.157,.008,ivory,'x')
 for i in range(12):
  a=2*pi*i/12;disc('Wall clock hour marker',(x+.080,y+.135*cos(a),z+.135*sin(a)),.009,.004,iron,'x',False,8)
 tube('Wall clock hands',[(x+.086,y+.09,z+.025),(x+.086,y,z),(x+.086,y-.045,z+.105)],.008,iron)
group("reloj_pasillo",hall_clock,[],flat=True)
endroom("rebuild_pasillo")
room="patio"
# A dedicated paved sitting area at the rear: table with two chairs facing in.
table("mesa_patio",-5.9,-10.85,1.26,.90,.76,.11,lambda:(cup((-6.14,.76,-10.85),ivory),vase(-5.73,.76,-10.85),box('Garden notebook',(-5.98,.777,-11.10),(.27,.034,.16),blue,.009,False)))
seat("silla_patio_norte",-5.9,-11.63,1)
seat("silla_patio_sur",-5.9,-10.07,-1)
# Outdoor plant group in separate garden edge; bins near utility side.
for x in [9.0,10.0]:
 def bin_model(x=x):
  lathe('Outdoor bin',(x,0,-10.75),[(0,.28),(.07,.32),(.90,.35),(.94,.34)],sage,True)
  lathe('Bin lid',(x,.93,-10.75),[(0,.36),(.09,.36),(.12,.33)],iron,True)
  handle('Bin grip',(x,1.05,-10.75),.24,chrome,'x','z',1)
 group("contenedor_"+str(x),bin_model)
plant_group("planta_patio",-8.20,-10.75,.85)
endroom("rebuild_patio")
room="jardin"
for x in [-4.1,4.1]:
 group("maceta_entrada_"+str(x),lambda x=x:plant((x,0,8.15),1.15))
# Front garden seats facing path.
def garden_bench(id,x,z):
 def make():
  for j in range(4):box('Bench oak seat slat',(x,.43,z-.20+j*.135),(1.55,.07,.125),oak,.023)
  for j in range(3):box('Bench back slat',(x,.61+j*.12,z+.25),(1.55,.09,.073),oak,.022)
  for dx in [-.64,.64]:
   for dz in [-.19,.19]:rod('Cast iron bench foot',(x+dx,.025,z+dz),(x+dx,.40,z+dz),.043,iron,True)
   rod('Bench back support',(x+dx,.43,z+.20),(x+dx,.90,z+.26),.040,iron,True)
   tube('Bench arm',[(x+dx,.45,z-.18),(x+dx,.61,z-.18),(x+dx,.63,z+.21)],.037,iron,True)
 group(id,make,[basebox(x,.43,z,1.55,.07,.53),basebox(x,.73,z+.25,1.55,.33,.08)]+legs(x,z,1.55,.53,.395,.14),
 [dict(name=id,rect=[x-.775,z-.265,1.55,.53],top=.465)],dict(id=id,point=[x,0,z],height=.395,radius=.28))
garden_bench("banco_jardin_izq",-8.5,10.25)
garden_bench("banco_jardin_der",8.5,10.25)
endroom("rebuild_jardin")

path=pathlib.Path(ROOT)/"rebuild_geometry.json"
path.write_text(json.dumps(groups,indent=2,ensure_ascii=False))
(path.parent/"ambient_support.json").write_text(json.dumps(mounted,indent=2,ensure_ascii=False))
print("RK REBUILT GROUPS",len(groups),"SUPPORTED ARRANGEMENTS",len(mounted))
