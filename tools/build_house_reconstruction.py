"""Rebuild domestic furniture from independently measured groups. No old room GLB or world layout reused."""
import pathlib, json
source=pathlib.Path(__file__).with_name('build_house_furniture.py')
exec(compile(source.read_text().split('# ------------------- Sala -------------------')[0],str(source),'exec'))
from mathutils import Vector
groups=[]
room=""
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
 groups.append(dict(id=id,room=room,lo=lo,hi=hi,boxes=boxes if boxes is not None else [auto],perches=perches or [],hide=hide or [],flat=flat))
def basebox(x,y,z,w,h,d):return [[x,y,z],[w,h,d]]
def legs(x,z,w,d,bottom,margin=.14):
 return [basebox(x+sx*(w/2-margin),bottom/2,z+sz_*(d/2-margin),.15,bottom,.15) for sx in [-1,1] for sz_ in [-1,1]]
def table(id,x,z,w,d,h,thick=.11,stuff=None):
 def make():
  furniture_table((x,z),(w,d),h-thick/2,thick)
  if stuff:stuff()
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
  if props:props(x,h+.05,z)
 group(id,make)
def bed(id,x,z,w,d,blank):
 clear=.44;top=.83
 def make():
  box('Solid timber bed frame',(x,.51,z),(w,.14,d),walnut,.052)
  for sx in [-1,1]:
   for dz in [-1,1]:
    rod('Bed leg',(x+sx*(w/2-.16),.018,z+dz*(d/2-.16)),(x+sx*(w/2-.16),clear,z+dz*(d/2-.16)),.053,oak,True,.064)
  soft('Mattress',(x,.705,z),(w-.12,.25,d-.12),cream,True,.35)
  box('Timber headboard',(x,.66,z-d/2+.075),(w,1.12,.15),oak,.06)
  soft('Headboard fabric',(x,.87,z-d/2+.17),(w-.20,.60,.13),teal,True,.44)
  # Quilted bed covering fitted to mattress, with shallow irregular folds.
  vs=[];fs=[];nx=22;nz=26
  for j in range(nz+1):
   v=j/nz
   for i in range(nx+1):
    u=i/nx;vs.append((x+(u-.5)*(w-.15),.843+.018*sin(13*u+9*v)+.009*cos(30*u-9*v),z-d*.13+v*d*.56))
  for j in range(nz):
   for i in range(nx):
    k=j*(nx+1)+i;fs.append((k,k+nx+1,k+nx+2,k+1))
  ob=mesh('Folded woven quilt',vs,fs,blank);mod=ob.modifiers.new('Quilt thickness','SOLIDIFY');mod.thickness=.012
  for i in [3,8,13,18]:tube('Quilt stitch',[(vs[j*(nx+1)+i][0],vs[j*(nx+1)+i][1]+.007,vs[j*(nx+1)+i][2]) for j in range(nz+1)],.005,cream)
  np=2 if w>1.5 else 1
  for i in range(np):soft('Pillow',(x+(i-(np-1)/2)*w*.43,.91,z-d*.32),(w*.37 if np==2 else w*.73,.18,.52),cream,True,.43)
  soft('Folded cover',(x,.90,z+d*.34),(w-.24,.10,.38),teallight,True,.45)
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
  for yy in [.15,.70,1.25,h-.05]:
   box('Shelf plank',(x,yy,z),(w,.09,.43),oak,.014)
   if yy<h-.1:
    for i in range(4):
     xx=x+(i-1.5)*w*.18
     box('Book or carton',(xx,yy+.18,z),(.13+.02*(i%2),.27,.29),[blue,clay,card,cream][i],.017,False)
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
 for x,z in [(-6.55,3.58),(-6.36,3.61)]:box('Magazine',(x,.735,z),(.23,.025,.25),blue if x<-6.5 else paper,.006,False)
 cup((-6.04,.72,3.64),ivory)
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
credenza("aparador_sala",-6.45,5.30,1.50,.45,.78,oak,-1,lambda x,y,z: (lamp((x-.45,y,z),.45),box('Radio',(x+.34,y+.12,z),(.41,.24,.20),iron,.025)))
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
credenza("encimera",6.63,1.85,2.60,.62,.88,sage,1,lambda x,y,z:(box('Cutting board',(x-.6,y+.018,z),(.40,.035,.26),oak,.015),plant((x+.65,y,z),.20),bottle((x,y,z),white,.21)))
def dish():
 for dx in [-.46,.46]:
  lathe('Dinner plate',(5.20+dx,.765,4.48),[(0,.105),(.016,.15),(.035,.16)],ivory)
  cup((5.20+dx,.765,4.70),blue)
table("mesa_cocina",5.20,4.55,1.48,1.03,.76,.10,dish)
seat("silla_norte",4.07,4.55,1,pi/2)
seat("silla_sur",6.33,4.55,1,-pi/2)
# Side chairs face the dining table, leaving the central aisle clear.
credenza("despensa",9.52,5.30,.78,.62,1.78,sage,-1)
credenza("buffet",2.7,5.31,1.10,.45,.81,oak,-1,lambda x,y,z:(bottle((x-.42,y,z),white,.24),lathe('Bowl',(x+.35,y,z),[(0,.09),(.11,.16)],ivory)))
endroom("rebuild_cocina")
room="dormitorio"
# Main bedroom: full bed, access on both sides, closet and independent desk nook.
bed("cama",-7.35,-1.58,1.95,2.12,blue)
credenza("mesilla_izq",-8.86,-2.47,.55,.45,.54,oak,1,lambda x,y,z:lamp((x,y,z),.43))
credenza("mesilla_der",-5.84,-2.47,.55,.45,.54,oak,1,lambda x,y,z:lamp((x,y,z),.43))
wardrobe("armario",-3.25,-2.50,2.18)
table("escritorio",-4.95,.55,1.30,.65,.76,.10,lambda:(box('Notebook',(-4.94,.78,.69),(.38,.035,.26),navy,.009,False),lamp((-4.25,.76,.70),.40)))
seat("silla_escritorio",-4.95,-.20,1)
credenza("comoda",-8.70,.64,1.65,.57,.88,oak,-1,lambda x,y,z:(lamp((x-.45,y,z),.45),bottle((x+.40,y,z),sage,.20)))
wall_frame("cuadro_dormitorio",-7.35,-2.96,1.90,1)
endroom("rebuild_dormitorio")
room="invitados"
bed("cama_invitados",-8.45,-7.23,1.30,2.08,teal)
credenza("mesilla_invitados",-6.30,-5.60,.53,.46,.52,oak,1,lambda x,y,z:lamp((x,y,z),.40))
wardrobe("armario_invitados",-6.57,-7.84,1.10)
shelf("estante_invitados",-9.35,-5.30,.95,1.48)
wall_frame("cuadro_invitados",-6.36,-5.04,1.92,-1)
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
credenza("almacen_servicio",5.95,.65,2.30,.54,.90,oak,-1,lambda x,y,z:(bottle((x-.65,y,z),blue,.29),box('Folded towel',(x+.40,y+.04,z),(.50,.08,.32),cream,.022)))
# Folding island and drying rack give the laundry its own purposeful work
# zones; both maintain more than a metre between opposing appliances.
def folded_linen():
 for j in range(3):
  soft('Folded bath towel',(6.31,.805+j*.045,-1.78),(.48,.055,.36),cream if j%2 else blue,False,.43,16,8)
 box('Laundry basket lid',(7.07,.79,-1.68),(.40,.06,.28),sage,.023)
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
table("banco_acceso",3.15,-8.15,1.50,.50,.58,.09)
wall_frame("cuadro_bodega",3.15,-8.55,2.24,1)
def coats():
 box('Coat hook rail',(2.75,1.57,-8.55),(1.05,.13,.07),walnut,.018)
 for x in [2.43,2.75,3.07]:tube('Coat hook',[(x,1.58,-8.50),(x,1.47,-8.45),(x,1.47,-8.38),(x,1.54,-8.36)],.019,chrome)
group("perchero_bodega",coats,[],flat=True)
endroom("rebuild_bodega")
room="pasillo"
credenza("zapatero",.96,-.1,.43,.64,.66,oak,-1)
# hallway central rug flat; clear of both door swings.
group("alfombra_pasillo",lambda:rug_model((0,.043,-1.2),(.76,2.5)),[],flat=True)
endroom("rebuild_pasillo")
room="patio"
# A dedicated paved sitting area at the rear: table with two chairs facing in.
table("mesa_patio",-5.9,-10.85,1.26,.90,.76,.11,lambda:cup((-5.9,.76,-10.85),ivory))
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
print("RK REBUILT GROUPS",len(groups))
