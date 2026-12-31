class_name RKNeighborhood
extends Node3D
## A visual-only residential district. Coordinates are shared with the existing
## extraction road; the playable property, house and basement are not modified.
## Repeated geometry uses colored MultiMeshes, split into street/lot blocks.
const ROAD_Z := 21.0
const ROAD_WIDTH := 10.0
const SIDE_X := 39.0
const SIDE_WIDTH := 8.8
const REAR_Z := -29.0
const REAR_WIDTH := 7.2
const EXTRACTION_LANE := Rect2(-26.0,16.9,55.0,3.3)
const YARD := Rect2(-14.0,-13.4,28.0,26.6)
const ASPHALT := Color(0.23,0.25,0.25)
const CEMENT := Color(0.61,0.61,0.55)
const CURB := Color(0.70,0.69,0.62)
const YELLOW := Color(0.85,0.68,0.24)
const WHITE := Color(0.89,0.89,0.80)
const STEEL := Color(0.24,0.29,0.30)
const DARK := Color(0.11,0.15,0.16)
const GLASS := Color(0.24,0.37,0.43)
const WOOD := Color(0.37,0.27,0.19)
const LAWN := Color(0.36,0.47,0.32)
const LEAF := Color(0.28,0.41,0.28)
const ROOF := Color(0.28,0.33,0.34)

var quality:=0
var batches: Dictionary={}
var meshes: Dictionary={}
static var materials: Dictionary={}
static var grain: ImageTexture
var zone:="Calles"
var roads: Array[Rect2]=[]
var lots: Array[Rect2]=[]
var structures: Array[Rect2]=[]
var upright: Array[Rect2]=[]
var painted_lines:=0
var crosswalks:=0
var house_count:=0
var pole_count:=0
var parked_count:=0
var urban_props:=0
var total_instances:=0
var total_batches:=0

func build(level: int) -> void:
	name="RKNeighborhood"
	quality=clampi(level,0,2)
	street_grid()
	road_details()
	lots_and_houses()
	streetscape()
	finish()

func put(p: Vector3,size: Vector3,color: Color,kind: String="box",rot: Vector3=Vector3.ZERO,surface: String="matte") -> void:
	add(Transform3D(Basis.from_euler(rot)*Basis.from_scale(size),p),kind,color,surface)

func local(p: Vector3,yaw: float,pos: Vector3,size: Vector3,color: Color,kind: String="box",rotation: Vector3=Vector3.ZERO,surface: String="matte") -> void:
	var b:=Basis(Vector3.UP,yaw)
	add(Transform3D(b*Basis.from_euler(rotation)*Basis.from_scale(size),p+b*pos),kind,color,surface)

func add(t: Transform3D,kind: String,color: Color,surface: String) -> void:
	var key:=zone+"|"+kind+"|"+surface
	if not batches.has(key):
		batches[key]={"zone":zone,"kind":kind,"surface":surface,"transforms":[],"colors":[]}
	batches[key].transforms.append(t)
	batches[key].colors.append(color)
	total_instances+=1
	# Geometry above ground that could visually intersect the extraction van.
	var half:= (t.basis.x.abs()+t.basis.y.abs()+t.basis.z.abs())*0.5
	if t.origin.y+half.y>0.24 and t.origin.y-half.y<2.6:
		upright.append(Rect2(Vector2(t.origin.x-half.x,t.origin.z-half.z),Vector2(half.x*2,half.z*2)))

func mesh_for(kind: String) -> Mesh:
	if meshes.has(kind):return meshes[kind]
	match kind:
		"sphere":
			var sphere:=SphereMesh.new()
			sphere.radius=0.5;sphere.height=1.0
			sphere.radial_segments=12 if quality>0 else 8
			sphere.rings=6 if quality>0 else 4
			meshes[kind]=sphere
		"cylinder","cone","octagon":
			var tube:=CylinderMesh.new()
			tube.height=1.0;tube.bottom_radius=0.5
			tube.top_radius=0.0 if kind=="cone" else 0.5
			tube.radial_segments=8 if kind=="octagon" else (12 if quality>0 else 8)
			meshes[kind]=tube
		"gable":
			meshes[kind]=gable_mesh()
		_:
			meshes[kind]=BoxMesh.new()
	return meshes[kind]

func gable_mesh() -> ArrayMesh:
	# Closed triangular prism. The sloped roof never leaves a visible hole.
	var vertices:=[
		Vector3(-.5,-.5,-.5),Vector3(.5,-.5,-.5),Vector3(0,.5,-.5),
		Vector3(-.5,-.5,.5),Vector3(.5,-.5,.5),Vector3(0,.5,.5)]
	var tri:=[0,1,2,3,5,4,0,3,4,0,4,1,0,2,5,0,5,3,1,4,5,1,5,2]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in tri:st.add_vertex(vertices[i])
	st.generate_normals()
	return st.commit()

static func surface_for(id: String) -> StandardMaterial3D:
	if materials.has(id):return materials[id]
	var m:=StandardMaterial3D.new()
	m.albedo_color=Color.WHITE
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.roughness=0.82
	# Grained pavement uses a single shared repeating world-space texture,
	# so even a 125-metre road does not stretch a tiny patch of asphalt.
	if id=="asphalt" or id=="stone" or id=="lawn":
		if grain==null:
			var im:=Image.create(96,96,false,Image.FORMAT_RGB8)
			var rng:=RandomNumberGenerator.new()
			rng.seed=73217
			for y in range(96):
				for x in range(96):
					var v:=rng.randf_range(0.76,0.98)
					if rng.randf()<0.045:v-=0.12
					im.set_pixel(x,y,Color(v,v,v))
			im.generate_mipmaps()
			grain=ImageTexture.create_from_image(im)
		m.albedo_texture=grain
		m.uv1_triplanar=true;m.uv1_world_triplanar=true
		m.uv1_scale=Vector3.ONE*(1.7 if id=="asphalt" else 0.75)
	if id=="glass":
		m.roughness=0.28
	if id=="warm":
		m.emission_enabled=true;m.emission=Color(1.0,0.76,0.43);m.emission_energy_multiplier=0.40
	if id=="lamp":
		m.emission_enabled=true;m.emission=Color(1.0,0.83,0.55);m.emission_energy_multiplier=1.25
	if id=="red_lamp":
		m.emission_enabled=true;m.emission=Color(.73,.11,.07);m.emission_energy_multiplier=.25
	if id=="roof":
		m.cull_mode=BaseMaterial3D.CULL_DISABLED
	materials[id]=m
	return m

func finish() -> void:
	var container:=Node3D.new()
	container.name="UrbanBatches"
	add_child(container)
	for key in batches:
		var d: Dictionary=batches[key]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=mesh_for(d.kind)
		mm.instance_count=d.transforms.size()
		for i in mm.instance_count:
			mm.set_instance_transform(i,d.transforms[i])
			mm.set_instance_color(i,d.colors[i])
		var node:=MultiMeshInstance3D.new()
		node.name=str(d.zone)+"_"+str(container.get_child_count())
		node.multimesh=mm
		node.material_override=surface_for(d.surface)
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(node)
	total_batches=container.get_child_count()
	batches.clear()

func road(rect: Rect2) -> void:
	roads.append(rect)
	var c:=rect.get_center()
	put(Vector3(c.x,-.033,c.y),Vector3(rect.size.x,.09,rect.size.y),ASPHALT,"box",Vector3.ZERO,"asphalt")

func sidewalk_x(a: float,b: float,z: float,sign_z: float) -> void:
	var length:=b-a
	put(Vector3((a+b)*.5,.027,z),Vector3(length,.13,1.85),CEMENT,"box",Vector3.ZERO,"stone")
	put(Vector3((a+b)*.5,.040,z+sign_z*.92),Vector3(length,.14,.16),CURB,"box",Vector3.ZERO,"stone")
	var step:=2.4 if quality>0 else 4.0
	var distance:=a+step
	while distance<b-.1:
		put(Vector3(distance,.096,z),Vector3(.025,.009,1.80),Color(.40,.43,.42))
		distance+=step

func sidewalk_z(a: float,b: float,x: float,sign_x: float) -> void:
	var length:=b-a
	put(Vector3(x,.027,(a+b)*.5),Vector3(1.85,.13,length),CEMENT,"box",Vector3.ZERO,"stone")
	put(Vector3(x+sign_x*.92,.04,(a+b)*.5),Vector3(.16,.14,length),CURB,"box",Vector3.ZERO,"stone")
	var step:=2.4 if quality>0 else 4.0
	var distance:=a+step
	while distance<b-.1:
		put(Vector3(x,.096,distance),Vector3(1.80,.009,.025),Color(.40,.43,.42))
		distance+=step

func street_grid() -> void:
	zone="Avenida"
	road(Rect2(-68,16,136,10))
	for section in [[-68.0,-44.45],[-33.55,33.55],[44.45,68.0]]:
		sidewalk_x(section[0],section[1],15.02,1.0)
		sidewalk_x(section[0],section[1],26.98,-1.0)
	# Side streets connect, without overlapping asphalt or blocking their crossings.
	for side in [-1,1]:
		zone="Calle_Lateral_"+str(side)
		var x:float=SIDE_X*side
		road(Rect2(x-SIDE_WIDTH*.5,-59,SIDE_WIDTH,75))
		road(Rect2(x-SIDE_WIDTH*.5,26,SIDE_WIDTH,41))
		var outer:float=x+side*5.38
		var inner:float=x-side*5.38
		for span in [[-59.0,14.10],[27.90,67.0]]:
			sidewalk_z(span[0],span[1],outer,-float(side))
		for span in [[-59.0,-33.70],[-24.30,14.10],[27.90,67.0]]:
			sidewalk_z(span[0],span[1],inner,float(side))
	zone="Calle_Trasera"
	road(Rect2(-34.6,REAR_Z-REAR_WIDTH*.5,69.2,REAR_WIDTH))
	sidewalk_x(-33.55,33.55,-33.58,1.0)
	sidewalk_x(-33.55,33.55,-24.42,-1.0)
	# Existing gate-to-truck route gets a broad, shallow sidewalk crossing.
	zone="Avenida"
	put(Vector3(0,.015,13.80),Vector3(3.0,.050,1.65),CEMENT,"box",Vector3.ZERO,"stone")
	put(Vector3(0,.096,15.08),Vector3(3.10,.012,1.5),Color(.67,.65,.59),"box",Vector3.ZERO,"stone")
	for x in [-1.46,1.46]:
		put(Vector3(x,.105,15.10),Vector3(.09,.009,1.35),Color(.79,.73,.52))

func paint(p: Vector3,size: Vector3,color: Color) -> void:
	painted_lines+=1
	put(p,size,color)

func stripes_x(a: float,b: float,z: float) -> void:
	var x:=a+.85
	while x+1.25<b:
		paint(Vector3(x,.024,z),Vector3(2.5,.012,.105),YELLOW)
		x+=5.0

func stripes_z(a: float,b: float,x: float) -> void:
	var z:=a+.85
	while z+1.25<b:
		paint(Vector3(x,.024,z),Vector3(.105,.012,2.5),YELLOW)
		z+=5.0

func zebra_across_x(x: float,z: float,width: float) -> void:
	# Across a north-south street: bars parallel to vehicle travel.
	crosswalks+=1
	for i in range(8):
		paint(Vector3(x-width*.5+.60+i*(width-1.2)/7.0,.025,z),Vector3(.50,.012,2.45),WHITE)

func zebra_across_z(x: float,z: float,width: float) -> void:
	crosswalks+=1
	for i in range(9):
		paint(Vector3(x,.025,z-width*.5+.55+i*(width-1.1)/8.0),Vector3(2.45,.012,.48),WHITE)

func road_details() -> void:
	zone="Senalizacion_Avenida"
	# Two lanes, painted centre breaks and continuous edge lines, interrupted
	# at every junction and crosswalk rather than drawn through an intersection.
	for span in [[-68.0,-46.8],[-31.2,31.2],[46.8,68.0]]:
		stripes_x(span[0],span[1],ROAD_Z)
		for z in [16.27,25.73]:
			paint(Vector3((span[0]+span[1])/2.0,.024,z),Vector3(span[1]-span[0],.012,.12),WHITE)
	for side in [-1,1]:
		var x:float=SIDE_X*side
		zone="Senalizacion_Lateral_"+str(side)
		for span in [[-59.0,-34.0],[-24.0,13.0],[29.0,67.0]]:
			stripes_z(span[0],span[1],x)
			for dx in [-4.17,4.17]:
				paint(Vector3(x+dx,.024,(span[0]+span[1])/2.0),Vector3(.11,.012,span[1]-span[0]),WHITE)
		zebra_across_x(x,14.50,SIDE_WIDTH)
		zebra_across_x(x,27.50,SIDE_WIDTH)
		zebra_across_z(x-side*6.3,ROAD_Z,ROAD_WIDTH)
		zebra_across_z(x+side*6.3,ROAD_Z,ROAD_WIDTH)
		paint(Vector3(x-2.17,.025,12.72),Vector3(4.12,.016,.20),WHITE)
		paint(Vector3(x+2.17,.025,29.28),Vector3(4.12,.016,.20),WHITE)
		# Rear T-junction: side markings stop at the crosswalk, too.
		zebra_across_x(x,-34.05,SIDE_WIDTH)
		zebra_across_x(x,-23.95,SIDE_WIDTH)
	zone="Senalizacion_Trasera"
	stripes_x(-31.9,31.9,REAR_Z)
	for z in [REAR_Z-3.30,REAR_Z+3.30]:
		paint(Vector3(0,.024,z),Vector3(64,.012,.105),WHITE)
	for x in [-33.0,33.0]:zebra_across_z(x,REAR_Z,REAR_WIDTH)
	# Traffic wear, utility covers and drainage are surface-level.
	zone="Textura_Urbana"
	for x in [-57.0,-28.5,-17.0,7.5,18.5,52.5]:
		put(Vector3(x,.014,22.8),Vector3(1.1,.008,1.55),ASPHALT.darkened(.12),"box",Vector3.ZERO,"asphalt")
		put(Vector3(x,.022,22.85),Vector3(.56,.018,.56),Color(.29,.32,.32),"cylinder")
		if quality>0:
			for dx in [-.16,0,.16]:
				put(Vector3(x+dx,.034,22.85),Vector3(.021,.009,.31),DARK)
	for x in [-60.0,-25.0,-11.0,11.0,25.0,60.0]:
		for z in [16.14,25.86]:
			put(Vector3(x,.024,z),Vector3(.65,.018,.25),DARK)
			for i in range(4 if quality>0 else 3):
				put(Vector3(x-.23+i*.15,.036,z),Vector3(.03,.010,.23),STEEL)
	# Lay-by spaces along the far curb only; the extraction travel lane is free.
	for x in [-25.0,-14.0,13.0,25.0]:
		paint(Vector3(x,.024,24.77),Vector3(.09,.012,2.05),WHITE)
		paint(Vector3(x+5.0,.024,24.77),Vector3(.09,.012,2.05),WHITE)
		paint(Vector3(x+2.5,.024,23.75),Vector3(5.0,.012,.09),WHITE)

func footprint(p: Vector3,yaw: float,w: float,d: float,local_z: float=0.0) -> Rect2:
	var b:=Basis(Vector3.UP,yaw)
	var c:=p+b*Vector3(0,0,local_z)
	var half:=b.x.abs()*w*.5+b.z.abs()*d*.5
	return Rect2(c.x-half.x,c.z-half.z,half.x*2,half.z*2)

func lots_and_houses() -> void:
	# Low-density blocks on all four sides; some taller houses add a skyline.
	for side in [-1,1]:
		zone="Manzana_RK_"+str(side)
		lot(Vector3(side*25.0,0,6.25),0.0,1 if side<0 else 2,16.1,15.0,0.1,true)
		zone="Manzana_Lateral_"+str(side)
		lot(Vector3(side*25.8,0,-12.0),side*PI/2,0,15.0,15.0,.55,true)
		lot(Vector3(side*25.8,0,-42.0),side*PI/2,2,15.0,15.0,.55,true)
		zone="Manzana_Exterior_"+str(side)
		for i in range(3):
			lot(Vector3(side*52.5,0,[-42.0,-15.0,4.5][i]),-side*PI/2,i,15.0,15.0,.0,i!=1)
		lot(Vector3(side*52.5,0,35.5),-side*PI/2,1,15.0,15.0,0,false)
	zone="Manzana_Frente_Oeste" if quality>0 else "Manzana_Frente"
	lot(Vector3(-25.0,0,35.5),PI,2,15.2,15.0,.1,true)
	lot(Vector3(-8.6,0,35.5),PI,0,15.2,15.0,.1,true)
	zone="Manzana_Frente_Este" if quality>0 else "Manzana_Frente"
	lot(Vector3(8.6,0,35.5),PI,1,15.2,15.0,.1,true)
	lot(Vector3(25.0,0,35.5),PI,2,15.2,15.0,.1,false)
	zone="Manzana_Patio"
	for side in [-1,1]:
		lot(Vector3(side*7.8,0,-18.45),PI,0 if side<0 else 2,14.6,9.8,.85,false,true)
	zone="Manzana_Fondo"
	for i in range(2):
		lot(Vector3(-8.0+16.0*i,0,-41.6),0.0,i%3,14.8,14.0,.15,i%2==0)

func lot(p: Vector3,yaw: float,style: int,w: float,d: float,shift: float,garage: bool,compact: bool=false) -> void:
	house_count+=1
	lots.append(footprint(p,yaw,w,d,shift))
	var front:=shift+d*.5
	var back:=shift-d*.5
	var palette:=[Color(.72,.67,.56),Color(.55,.65,.65),Color(.72,.57,.45),Color(.67,.69,.61),Color(.63,.58,.64)]
	var color: Color=palette[(house_count*3+style)%palette.size()]
	var roof_color: Color=[ROOF,Color(.38,.31,.27),Color(.30,.36,.36)][style%3]
	var width:=8.9+float(style)*.45 if not compact else 8.0
	var depth:=7.2+float(style%2)*.7 if not compact else 5.55
	var height:=5.55 if style==1 and not compact else 3.20+float(style%2)*.20
	# Raised lawn, driveway and footpath continue to the pavement. Nothing
	# here is a collision body; closed houses are facade silhouettes.
	local(p,yaw,Vector3(0,-.015,shift),Vector3(w,.06,d),LAWN.lightened(.035*(house_count%3)),"box",Vector3.ZERO,"lawn")
	var facade_z:=depth*.5
	var path_len:=maxf(.55,front-facade_z+.85)
	local(p,yaw,Vector3(-.85,.020,facade_z+path_len*.5),Vector3(1.3,.055,path_len),CEMENT,"box",Vector3.ZERO,"stone")
	for j in range(maxi(1,int(path_len/.75))):
		local(p,yaw,Vector3(-.85,.052,facade_z+.38+j*.75),Vector3(1.25,.010,.025),Color(.43,.45,.42))
	# Houses in the front row and on the side roads may have a garage attached.
	if garage:
		var gx:=width*.5+1.22
		var garage_w:=2.65
		var garage_d:=4.6
		var garage_z:=depth*.5-garage_d*.5
		local(p,yaw,Vector3(gx,1.40,garage_z),Vector3(garage_w,2.8,garage_d),color.darkened(.045))
		roof_build(p,yaw,Vector3(gx,0,garage_z),garage_w,garage_d,2.80,.74,roof_color,color)
		local(p,yaw,Vector3(gx,1.20,facade_z+.035),Vector3(2.46,2.4,.08),DARK)
		local(p,yaw,Vector3(gx,1.20,facade_z+.087),Vector3(2.29,2.20,.055),Color(.52,.54,.51))
		for n in range(6):
			local(p,yaw,Vector3(gx,.28+n*.35,facade_z+.125),Vector3(2.23,.03,.026),Color(.37,.40,.39))
		local(p,yaw,Vector3(gx,.72,facade_z+.16),Vector3(.26,.05,.06),STEEL)
		local(p,yaw,Vector3(gx,.035,facade_z+path_len*.5),Vector3(2.66,.065,path_len),Color(.54,.55,.52),"box",Vector3.ZERO,"stone")
		if front-facade_z>4.85 and house_count%3==0:
			var parked_at:=p+Basis(Vector3.UP,yaw)*Vector3(gx,0,(front+facade_z)*.5)
			car(parked_at,yaw+PI/2,Vector3.ZERO,Color(.36,.46,.54),false)
	building(p,yaw,width,depth,height,style,color,roof_color)
	structures.append(footprint(p,yaw,width,depth))
	# Front boundary: no fence through the walkway or garage drive.
	var trim:=Color(.67,.63,.53) if style!=2 else Color(.43,.45,.43)
	var fence_z:=front-.27
	var left:=-w*.5+.38
	var right:=w*.5-.38
	fence(p,yaw,left,-1.62,fence_z,trim,style)
	var right_start:=.0
	var right_end:=right if not garage else width*.5-.10
	fence(p,yaw,right_start,right_end,fence_z,trim,style)
	# Mailboxes, bins, flowers, beds and hedges make it recognizable as a lived-in block.
	mailbox(p,yaw,Vector3(-1.78,0,front-.60),house_count)
	bin_prop(p,yaw,Vector3(-w*.5+.70,0,front-1.25),Color(.28,.37,.32))
	if quality>0 or house_count%2==0:
		bin_prop(p,yaw,Vector3(-w*.5+1.32,0,front-1.25),Color(.24,.36,.43))
	for side in [-1,1]:
		local(p,yaw,Vector3(side*(width*.5-.55),.09,facade_z+0.39),Vector3(1.10,.20,.67),Color(.46,.39,.30))
		for j in range(3):
			local(p,yaw,Vector3(side*(width*.5-.55)+(j-1)*.31,.30,facade_z+.42),Vector3(.37,.37,.39),LEAF.lightened(.07*(j%2)),"sphere")
			if quality>0:
				local(p,yaw,Vector3(side*(width*.5-.55)+(j-1)*.31,.49,facade_z+.42),Vector3(.14,.12,.14),Color(.84,.64,.29),"sphere")
	if front-facade_z>2.1:
		var t:=p+Basis(Vector3.UP,yaw)*Vector3(-w*.5+1.8,0,facade_z+1.9)
		tree(t,0.78+0.07*(house_count%3),house_count%2==0)
	if quality>0 and not compact:
		for j in range(4):
			local(p,yaw,Vector3(-w*.5+.35,.32,back+.9+j*.69),Vector3(.65,.75,.76),LEAF.darkened(.05),"sphere")

func building(p: Vector3,yaw: float,w: float,d: float,h: float,style: int,color: Color,roof_color: Color) -> void:
	var rise:=1.4 if h<4.0 else 1.55
	if style==2:rise=1.75
	local(p,yaw,Vector3(0,h*.5,0),Vector3(w,h,d),color)
	local(p,yaw,Vector3(0,.18,0),Vector3(w+.10,.36,d+.10),Color(.43,.44,.40),"box",Vector3.ZERO,"stone")
	for y in [h-.16]:
		local(p,yaw,Vector3(0,y,0),Vector3(w+.18,.18,d+.18),color.lightened(.15))
	if h>4:
		local(p,yaw,Vector3(0,2.92,0),Vector3(w+.10,.11,d+.10),color.darkened(.15))
	roof_build(p,yaw,Vector3.ZERO,w,d,h,rise,roof_color,color)
	var z:=d*.5
	# Doors have jambs, panel relief, steps, a handle and a small porch awning.
	local(p,yaw,Vector3(-.85,1.17,z+.025),Vector3(1.23,2.32,.09),Color(.28,.31,.29))
	local(p,yaw,Vector3(-.85,1.12,z+.085),Vector3(1.06,2.20,.07),WOOD)
	for y in [.52,1.57]:
		local(p,yaw,Vector3(-.85,y,z+.13),Vector3(.78,.72,.035),WOOD.lightened(.12))
	local(p,yaw,Vector3(-.49,1.07,z+.17),Vector3(.055,.06,.11),Color(.74,.63,.38),"sphere")
	local(p,yaw,Vector3(-.85,.10,z+.31),Vector3(1.5,.20,.63),CEMENT,"box",Vector3.ZERO,"stone")
	local(p,yaw,Vector3(-.85,2.43,z+.48),Vector3(2.05,.15,1.18),roof_color,"box",Vector3(-.10,0,0))
	for x in [-1.72,.01]:
		local(p,yaw,Vector3(x,1.17,z+.92),Vector3(.10,2.34,.10),color.lightened(.15))
	local(p,yaw,Vector3(.03,2.00,z+.11),Vector3(.17,.29,.16),DARK)
	local(p,yaw,Vector3(.03,1.97,z+.21),Vector3(.12,.18,.07),Color(.98,.78,.47),"box",Vector3.ZERO,"warm")
	# Facade glazing: opaque exterior panes imply depth and curtains but no rooms.
	window(p,yaw,Vector3(-w*.31,1.72,z),0.0,1.66,1.24,house_count%3==0,style==2)
	window(p,yaw,Vector3(w*.24,1.72,z),0.0,1.88,1.30,house_count%3!=1,style==2)
	for side in [-1,1]:
		window(p,yaw,Vector3(side*w*.5,1.75,-.85),side*PI/2,1.65,1.24,(house_count+side)%4==0,false)
		window(p,yaw,Vector3(side*w*.25,1.65,-d*.5),PI,1.63,1.19,false,false)
		if h>4.0:
			window(p,yaw,Vector3(side*w*.25,4.24,z),0,1.66,1.23,(house_count+side)%3==0,style==1)
			window(p,yaw,Vector3(side*w*.5,4.25,.52),side*PI/2,1.55,1.22,false,false)
			window(p,yaw,Vector3(side*w*.26,4.24,-d*.5),PI,1.55,1.2,false,false)
		# Corner downpipes terminate above the stone foot of the wall.
		local(p,yaw,Vector3(side*(w*.5-.12),h*.5,z+.15),Vector3(.075,h-.26,.075),STEEL,"cylinder")
	local(p,yaw,Vector3(w*.27,h+rise*.65,-d*.20),Vector3(.51,1.28,.55),Color(.54,.44,.37))
	local(p,yaw,Vector3(w*.27,h+rise*.65+.67,-d*.20),Vector3(.65,.13,.68),DARK)

func roof_build(p: Vector3,yaw: float,center: Vector3,w: float,d: float,h: float,rise: float,roof_color: Color,gable_color: Color) -> void:
	# Solid gable + two correctly aligned pitched planes with eaves and ridge.
	local(p,yaw,center+Vector3(0,h+rise*.5,0),Vector3(w,rise,d),gable_color,"gable",Vector3.ZERO,"roof")
	var slope:=atan(rise/(w*.5))
	var half_run:=w*.5+.37
	var panel_length:=half_run/cos(slope)
	for side in [-1,1]:
		local(p,yaw,center+Vector3(side*(half_run*.5),h+rise-half_run*.5*tan(slope)+.07,0),Vector3(panel_length,.15,d+.62),roof_color,"box",Vector3(0,0,-side*slope),"roof")
		local(p,yaw,center+Vector3(side*(w*.5+.30),h-.045,0),Vector3(.14,.17,d+.7),roof_color.darkened(.22))
		if quality>0:
			for i in range(4):
				var dx:=.35+i*(half_run-.48)/4.0
				local(p,yaw,center+Vector3(side*dx,h+rise-dx*tan(slope)+.16,0),Vector3(.041,.020,d+.52),roof_color.lightened(.10),"box",Vector3(0,0,-side*slope))
	local(p,yaw,center+Vector3(0,h+rise+.13,0),Vector3(.18,d+.72,.18),roof_color.darkened(.10),"cylinder",Vector3(PI/2,0,0))

func window(p: Vector3,yaw: float,pos: Vector3,face: float,w: float,h: float,lit: bool,shutters: bool) -> void:
	var b:=Basis(Vector3.UP,yaw)
	var point:=p+b*pos
	var angle:=yaw+face
	var frame:=Color(.29,.33,.33)
	local(point,angle,Vector3(0,0,.031),Vector3(w+.14,h+.14,.09),frame)
	local(point,angle,Vector3(0,0,.080),Vector3(w-.07,h-.07,.05),Color(.37,.46,.48) if not lit else Color(.84,.65,.38),"box",Vector3.ZERO,"warm" if lit else "glass")
	for side in [-1,1]:
		if quality>0:
			local(point,angle,Vector3(side*(w*.5-.075),0,.115),Vector3(.085,h,.045),Color(.74,.74,.65))
			local(point,angle,Vector3(0,side*(h*.5-.08),.115),Vector3(w,.085,.045),Color(.74,.74,.65))
		if shutters:
			local(point,angle,Vector3(side*(w*.5+.22),0,.06),Vector3(.35,h+.12,.13),Color(.33,.43,.42))
			if quality>0:
				for n in range(5):
					local(point,angle,Vector3(side*(w*.5+.22),-h*.4+n*h*.2,.138),Vector3(.32,.035,.02),Color(.46,.56,.53))
	local(point,angle,Vector3(0,0,.123),Vector3(.055,h,.045),frame)
	if quality>0:local(point,angle,Vector3(0,.05,.123),Vector3(w,.052,.045),frame)
	local(point,angle,Vector3(0,-h*.5-.065,.14),Vector3(w+.28,.10,.28),Color(.67,.66,.59))

func fence(p: Vector3,yaw: float,a: float,b: float,z: float,color: Color,style: int) -> void:
	if b-a<.35:return
	var h:=.63 if style!=2 else .49
	local(p,yaw,Vector3((a+b)*.5,h*.72,z),Vector3(b-a,.10,.075),color)
	local(p,yaw,Vector3((a+b)*.5,h*.23,z),Vector3(b-a,.09,.075),color.darkened(.04))
	var count:=maxi(2,int((b-a)/(.38 if quality>0 else .88)))
	for i in range(count+1):
		var x:=lerpf(a,b,float(i)/count)
		local(p,yaw,Vector3(x,h*.5,z),Vector3(.10,h,.09),color)

func mailbox(p: Vector3,yaw: float,pos: Vector3,id: int) -> void:
	urban_props+=1
	local(p,yaw,pos+Vector3(0,.46,0),Vector3(.095,.92,.095),WOOD)
	local(p,yaw,pos+Vector3(0,.99,0),Vector3(.36,.27,.46),Color(.22,.31,.35))
	local(p,yaw,pos+Vector3(0,1.125,0),Vector3(.37,.075,.47),STEEL)
	local(p,yaw,pos+Vector3(0,.99,.24),Vector3(.25,.17,.035),DARK)
	local(p,yaw,pos+Vector3(.19,1.06,.04),Vector3(.035,.23,.16),Color(.70,.27,.18))
	if quality>0 and id%3==0:
		local(p,yaw,pos+Vector3(0,1.02,.265),Vector3(.16,.07,.012),WHITE)

func bin_prop(p: Vector3,yaw: float,pos: Vector3,color: Color) -> void:
	urban_props+=1
	local(p,yaw,pos+Vector3(0,.39,0),Vector3(.53,.76,.56),color)
	local(p,yaw,pos+Vector3(0,.80,0),Vector3(.59,.09,.62),color.darkened(.20))
	local(p,yaw,pos+Vector3(0,.84,.25),Vector3(.24,.05,.06),DARK)
	for side in [-1,1]:
		local(p,yaw,pos+Vector3(side*.27,.11,-.20),Vector3(.15,.13,.15),DARK,"cylinder",Vector3(0,0,PI/2))

func tree(p: Vector3,scale_value: float,round_tree: bool=true) -> void:
	urban_props+=1
	var h:=3.4*scale_value
	put(p+Vector3(0,h*.44,0),Vector3(.30,h*.88,.30)*Vector3(scale_value,1,scale_value),WOOD,"cylinder")
	if round_tree:
		put(p+Vector3(0,h,0),Vector3(2.5,2.7,2.4)*scale_value,LEAF,"sphere")
		if quality>0:
			for side in [-1,1]:
				put(p+Vector3(side*.70*scale_value,h*.88,.25*scale_value),Vector3(1.55,1.70,1.58)*scale_value,LEAF.lightened(.06),"sphere")
	else:
		for j in range(3):
			put(p+Vector3(0,h*.66+j*.74*scale_value,0),Vector3((2.40-.42*j)*scale_value,1.55*scale_value,(2.40-.42*j)*scale_value),LEAF.darkened(.045*j),"cone")

func car(p: Vector3,yaw: float,pos: Vector3,color: Color,van: bool=false) -> void:
	parked_count+=1
	var point:=p+Basis(Vector3.UP,yaw)*pos
	var length:=4.25 if not van else 4.7
	local(point,yaw,Vector3(0,.57,0),Vector3(length,.66,1.77),color)
	local(point,yaw,Vector3(.05,.30,0),Vector3(length-.13,.18,1.64),DARK)
	local(point,yaw,Vector3(1.34,.83,0),Vector3(1.35,.20,1.69),color.lightened(.05))
	local(point,yaw,Vector3(-1.33,.82,0),Vector3(1.35,.18,1.69),color)
	local(point,yaw,Vector3(-.10,1.14,0),Vector3(2.33,.56,1.53),DARK)
	local(point,yaw,Vector3(-.13,1.46,0),Vector3(1.71,.12,1.53),color)
	# Sloped windscreen and rear glass, window frames and door gaps.
	local(point,yaw,Vector3(.98,1.14,0),Vector3(.08,.67,1.44),GLASS,"box",Vector3(0,0,.37),"glass")
	local(point,yaw,Vector3(-1.20,1.14,0),Vector3(.08,.67,1.44),GLASS,"box",Vector3(0,0,-.38),"glass")
	for side in [-1,1]:
		for x in [-.61,.42]:
			local(point,yaw,Vector3(x,1.15,side*.777),Vector3(.78,.40,.055),GLASS,"box",Vector3.ZERO,"glass")
			local(point,yaw,Vector3(x,.83,side*.894),Vector3(.21,.045,.04),STEEL)
		local(point,yaw,Vector3(.75,1.03,side*.96),Vector3(.24,.12,.21),color)
		for x in [-1.29,1.29]:
			# Cylinder axis is the axle, not the wheel diameter.
			local(point,yaw,Vector3(x,.34,side*.82),Vector3(.68,.22,.68),DARK,"cylinder",Vector3(PI/2,0,0))
			local(point,yaw,Vector3(x,.34,side*.945),Vector3(.43,.045,.43),STEEL,"cylinder",Vector3(PI/2,0,0))
			if quality>0:
				local(point,yaw,Vector3(x,.34,side*.973),Vector3(.18,.03,.18),Color(.59,.62,.61),"cylinder",Vector3(PI/2,0,0))
	for x in [-length*.5-.02,length*.5+.02]:
		local(point,yaw,Vector3(x,.41,0),Vector3(.09,.18,1.63),DARK)
	for side in [-1,1]:
		local(point,yaw,Vector3(length*.5+.035,.72,side*.61),Vector3(.06,.16,.34),Color(.88,.84,.70))
		local(point,yaw,Vector3(-length*.5-.035,.71,side*.62),Vector3(.06,.15,.32),Color(.62,.16,.12),"box",Vector3.ZERO,"red_lamp")
	local(point,yaw,Vector3(length*.5+.07,.62,0),Vector3(.045,.11,.44),DARK)
	local(point,yaw,Vector3(-length*.5-.07,.52,0),Vector3(.05,.12,.31),WHITE)

func street_lamp(p: Vector3,direction: float,actual: bool=false) -> void:
	pole_count+=1
	var h:=4.75
	put(p+Vector3(0,.17,0),Vector3(.38,.34,.38),STEEL,"cylinder")
	put(p+Vector3(0,h*.5,0),Vector3(.12,h,.12),DARK,"cylinder")
	put(p+Vector3(0,h-.12,direction*.54),Vector3(.11,.11,1.18),DARK)
	put(p+Vector3(0,h-.14,direction*1.16),Vector3(.40,.17,.57),STEEL)
	put(p+Vector3(0,h-.25,direction*1.16),Vector3(.31,.07,.46),Color(.97,.85,.58),"box",Vector3.ZERO,"lamp")
	if actual:
		var light:=SpotLight3D.new()
		light.name="Farola_"+str(pole_count)
		light.position=p+Vector3(0,h-.29,direction*1.16)
		light.rotation_degrees.x=-90
		light.light_color=Color(1.0,.80,.56)
		light.light_energy=3.1
		light.spot_range=13.0
		light.spot_angle=56.0
		light.spot_attenuation=.85
		light.shadow_enabled=false
		light.light_cull_mask=1
		add_child(light)

func bench(p: Vector3,yaw: float) -> void:
	urban_props+=1
	local(p,yaw,Vector3(0,.47,0),Vector3(1.65,.105,.53),WOOD)
	for x in [-.62,.62]:
		local(p,yaw,Vector3(x,.23,0),Vector3(.10,.46,.43),STEEL)
		local(p,yaw,Vector3(x,.68,.24),Vector3(.09,.56,.09),STEEL)
	for y in [.70,.87]:
		local(p,yaw,Vector3(0,y,.24),Vector3(1.65,.13,.07),WOOD)

func pole_sign(p: Vector3,yaw: float,stop: bool) -> void:
	urban_props+=1
	local(p,yaw,Vector3(0,1.33,0),Vector3(.065,2.66,.065),STEEL,"cylinder")
	if stop:
		local(p,yaw,Vector3(0,2.28,0),Vector3(.64,.08,.64),Color(.80,.79,.71),"octagon",Vector3(PI/2,0,0))
		local(p,yaw,Vector3(0,2.28,.05),Vector3(.55,.045,.55),Color(.65,.16,.13),"octagon",Vector3(PI/2,0,0))
		label_at(p,yaw,Vector3(0,2.28,.083),"PARE",.0056)
	else:
		local(p,yaw,Vector3(0,2.35,0),Vector3(.82,.35,.08),Color(.25,.40,.44))
		label_at(p,yaw,Vector3(0,2.35,.052),"RK",.006)

func label_at(p: Vector3,yaw: float,pos: Vector3,words: String,pixel_size: float) -> void:
	var label:=Label3D.new()
	label.text=words
	label.font_size=28
	label.pixel_size=pixel_size
	label.modulate=WHITE
	label.outline_size=0
	label.no_depth_test=false
	label.position=p+Basis(Vector3.UP,yaw)*pos
	label.rotation.y=yaw
	add_child(label)

func shelter(p: Vector3,yaw: float) -> void:
	urban_props+=1
	# Simple bus shelter: an empty bench, roof, metal frame, opaque timetable.
	for x in [-1.05,1.05]:
		for z in [-.46,.44]:
			local(p,yaw,Vector3(x,1.18,z),Vector3(.08,2.36,.08),STEEL)
	local(p,yaw,Vector3(0,2.39,0),Vector3(2.49,.16,1.33),STEEL)
	local(p,yaw,Vector3(0,1.30,.44),Vector3(2.1,1.33,.055),Color(.42,.54,.54),"box",Vector3.ZERO,"glass")
	local(p,yaw,Vector3(0,.48,.12),Vector3(1.80,.10,.43),WOOD)
	for x in [-.63,.63]:
		local(p,yaw,Vector3(x,.23,.12),Vector3(.09,.46,.34),STEEL)
	local(p,yaw,Vector3(1.05,1.40,0),Vector3(.08,.92,.69),Color(.35,.45,.46))
	local(p,yaw,Vector3(1.0,1.46,.02),Vector3(.04,.70,.46),Color(.75,.77,.67))

func streetscape() -> void:
	zone="Farolas_Avenida"
	for x in [-58.0,-27.5,-9.3,9.3,27.5,58.0]:
		street_lamp(Vector3(x,.10,15.00),1.0,absf(x)<10.0)
	for x in [-57.0,-26.0,-12.0,12.0,26.0,57.0]:
		street_lamp(Vector3(x,.10,27.00),-1.0,quality>0 and absf(x)<13.0)
	for side in [-1,1]:
		zone="Farolas_Laterales_"+str(side)
		for z in [-47.0,-18.0,1.0,42.0,58.0]:
			var x:float=side*33.55
			put(Vector3(x,2.26,z),Vector3(.12,4.52,.12),DARK,"cylinder")
			put(Vector3(x+side*.53,4.50,z),Vector3(1.17,.12,.11),DARK)
			put(Vector3(x+side*1.13,4.46,z),Vector3(.53,.17,.40),STEEL)
			put(Vector3(x+side*1.13,4.34,z),Vector3(.43,.07,.31),Color(.96,.79,.50),"box",Vector3.ZERO,"lamp")
			pole_count+=1
		zone="Calle_Objetos_"+str(side)
		pole_sign(Vector3(side*44.6,.10,12.72),PI,true)
		pole_sign(Vector3(side*33.6,.10,29.50),0.0,true)
		pole_sign(Vector3(side*32.95,.10,15.05),0.0,false)
		for z in [-51.0,-20.8,9.4,48.2]:
			tree(Vector3(side*32.1,0,z),.82,z<0)
		# Utility boxes, hydrants and pavement edge debris stay out of traffic.
		for z in [-12.8,7.4]:
			put(Vector3(side*32.05,.51,z),Vector3(.64,1.02,.49),Color(.35,.42,.36))
			put(Vector3(side*32.05,1.055,z),Vector3(.72,.09,.56),Color(.29,.36,.32))
			urban_props+=1
		var hp:=Vector3(side*20.2,.09,14.24)
		put(hp+Vector3(0,.32,0),Vector3(.25,.64,.25),Color(.62,.25,.18),"cylinder")
		put(hp+Vector3(0,.66,0),Vector3(.32,.16,.32),Color(.62,.25,.18),"sphere")
		put(hp+Vector3(0,.40,0),Vector3(.47,.15,.15),Color(.62,.25,.18),"cylinder",Vector3(0,0,PI/2))
		urban_props+=1
	zone="Aceras_Objetos"
	shelter(Vector3(18.4,.10,27.12),PI)
	bench(Vector3(-19.2,.10,27.18),PI)
	bench(Vector3(-29.7,.10,14.96),0.0)
	bin_prop(Vector3(-17.8,.10,27.15),0.0,Vector3.ZERO,Color(.28,.35,.30))
	# A few cars on the far-side marked spaces, never in the van's travel lane.
	zone="Coches_Estacionados"
	car(Vector3(-22.5,.02,24.76),PI,Vector3.ZERO,Color(.31,.43,.47))
	car(Vector3(-11.5,.02,24.76),PI,Vector3.ZERO,Color(.48,.31,.26))
	car(Vector3(15.5,.02,24.76),PI,Vector3.ZERO,Color(.65,.67,.62))
	car(Vector3(27.5,.02,24.76),PI,Vector3.ZERO,Color(.27,.34,.43))
	for side in [-1,1]:
		car(Vector3(side*42.2,.02,-8.2),side*PI/2,Vector3.ZERO,Color(.42,.46,.42))
		car(Vector3(side*42.2,.02,44.6),side*PI/2,Vector3.ZERO,Color(.56,.46,.36))
	# Quiet verges, power poles and sagging overhead cables bring depth.
	zone="Servicios_Urbanos"
	for side in [-1,1]:
		var last:=Vector3(side*16.1,5.35,13.9)
		for j in range(3):
			var x:float=side*(16.1+7.7*j)
			put(Vector3(x,2.70,13.90),Vector3(.18,5.40,.18),WOOD,"cylinder")
			put(Vector3(x,5.18,13.90),Vector3(.95,.09,.12),STEEL)
			for dx in [-.32,.32]:
				put(Vector3(x+dx,5.29,13.90),Vector3(.13,.20,.13),Color(.54,.59,.57),"cylinder")
			var end:=Vector3(x,5.35,13.9)
			if j>0:
				var middle:=(last+end)*.5-Vector3(0,.27,0)
				for dz in [-.07,.07]:
					wire(last+Vector3(0,0,dz),middle+Vector3(0,0,dz))
					wire(middle+Vector3(0,0,dz),end+Vector3(0,0,dz))
			last=end
			urban_props+=1
		for z in [-8.0,2.0]:
			tree(Vector3(side*15.85,0,z),.95,z>0)
	zone="Trasera_Farolas"
	for x in [-25.0,-8.0,8.0,25.0]:
		street_lamp(Vector3(x,.10,-24.42),-1.0,false)

func wire(a: Vector3,b: Vector3) -> void:
	var dir:=b-a
	var y:=dir.normalized()
	var x:=y.cross(Vector3.FORWARD).normalized()
	if x.length_squared()<.001:x=Vector3.RIGHT
	var z:=x.cross(y).normalized()
	add(Transform3D(Basis(x*.024,y*dir.length(),z*.024),(a+b)*.5),"cylinder",DARK,"matte")
