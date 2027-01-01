extends RefCounted
# Exterior-only fictional service robots. Original chamfered body panels,
# inset vents, servo arms, industrial wheels and restrained indicator lighting.
const DARK:=Color(.045,.061,.072)
const RUBBER:=Color(.035,.041,.046)
const FRAME:=Color(.14,.19,.23)
const STEEL:=Color(.54,.64,.69)
const GOLD:=Color(.94,.62,.095)
const GOLD_DARK:=Color(.60,.35,.065)
const IVORY:=Color(.79,.85,.83)
const TEAL:=Color(.12,.62,.57)
const GLASS:=Color(.025,.115,.15)
const CYAN:=Color(.10,.88,1.0)
const RED:=Color(.95,.17,.10)
const WHITE:=Color(1.0,.94,.76)
static var surfaces:Dictionary={}
static var bevel_meshes:Dictionary={}

static func mat(c:Color,metal:float=.20,emission:float=0.0)->StandardMaterial3D:
	var key:=str(c)+str(metal)+str(emission)
	if not surfaces.has(key):
		var m:=StandardMaterial3D.new()
		m.albedo_color=c
		m.metallic=metal
		m.roughness=.45 if metal>.3 else .72
		if emission>0:
			m.emission_enabled=true;m.emission=c;m.emission_energy_multiplier=emission
		surfaces[key]=m
	return surfaces[key]

static func part(parent:Node3D,kind:String,p:Vector3,s:Vector3,c:Color,r:=Vector3.ZERO,emission:=0.0,metal:=.20)->MeshInstance3D:
	var mesh:=RKVisuals.shape(parent,kind,p,s,c,r)
	mesh.material_override=mat(c,metal,emission)
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh

# True chamfered panels, not a chain of overlapping cubes. Mesh coordinates
# preserve exact dimensions and flat hard-surface normals at plate contours.
static func ring(hx:float,hz:float,y:float,b:float)->PackedVector3Array:
	return PackedVector3Array([Vector3(-hx+b,y,-hz),Vector3(hx-b,y,-hz),Vector3(hx,y,-hz+b),Vector3(hx,y,hz-b),Vector3(hx-b,y,hz),Vector3(-hx+b,y,hz),Vector3(-hx,y,hz-b),Vector3(-hx,y,-hz+b)])

static func triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,out:Vector3)->void:
	var normal:=(b-a).cross(c-a).normalized()
	if normal.dot(out)<0.0:
		var q:=b;b=c;c=q
		normal=-normal
	# Godot faces are front-facing with clockwise order.
	for p in [a,c,b]:
		st.set_normal(normal)
		st.add_vertex(p)

static func panel(parent:Node3D,p:Vector3,s:Vector3,c:Color,b:float=.035,r:=Vector3.ZERO,metal:=.25)->MeshInstance3D:
	b=minf(b,minf(s.x,minf(s.y,s.z))*.30)
	var key:=str(s)+str(b)
	if not bevel_meshes.has(key):
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var x:=s.x*.5;var y:=s.y*.5;var z:=s.z*.5
		var rings:=[ring(x-b*.65,z-b*.65,-y,b*.52),ring(x,z,-y+b,b),ring(x,z,y-b,b),ring(x-b*.65,z-b*.65,y,b*.52)]
		for h in 3:
			for i in 8:
				var n:=(i+1)%8
				var a:Vector3=rings[h][i];var d:Vector3=rings[h+1][n]
				var k:Vector3=rings[h][n];var j:Vector3=rings[h+1][i]
				var out:=(a+d)*.5
				triangle(st,a,k,d,out)
				triangle(st,a,d,j,out)
		for i in 8:
			triangle(st,Vector3(0,y,0),rings[3][i],rings[3][(i+1)%8],Vector3.UP)
			triangle(st,Vector3(0,-y,0),rings[0][i],rings[0][(i+1)%8],Vector3.DOWN)
		bevel_meshes[key]=st.commit()
	var m:=MeshInstance3D.new()
	m.mesh=bevel_meshes[key]
	m.material_override=mat(c,metal)
	m.position=p;m.rotation=r
	m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m

static func direct_batch(parent:Node3D)->void:
	# Merge only static direct children by material, retaining wheel/arm pivots
	# and status lamps. Fewer draw calls than dozens of independent panel nodes.
	var groups:Dictionary={}
	for child in parent.get_children():
		if not child is MeshInstance3D or child.has_meta("dynamic"):continue
		var mi:=child as MeshInstance3D
		if mi.mesh==null:continue
		var material:Material=mi.material_override
		if not groups.has(material):
			var st:=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_material(material)
			groups[material]=st
		var target:SurfaceTool=groups[material]
		for surface in mi.mesh.get_surface_count():
			target.append_from(mi.mesh,surface,mi.transform)
		mi.free()
	for material in groups:
		var st:SurfaceTool=groups[material]
		var m:=MeshInstance3D.new()
		m.mesh=st.commit()
		m.material_override=material
		m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(m)

static func pivot(parent:Node3D,p:Vector3,name_value:String)->Node3D:
	var node:=Node3D.new()
	node.name=name_value
	parent.add_child(node);node.position=p
	return node

static func torus(parent:Node3D,p:Vector3,radius:float,width:float,c:Color)->MeshInstance3D:
	var key:="torus"+str(radius)+str(width)
	if not bevel_meshes.has(key):
		var mesh:=TorusMesh.new()
		mesh.inner_radius=radius-width
		mesh.outer_radius=radius
		mesh.rings=20;mesh.ring_segments=10
		bevel_meshes[key]=mesh
	var mi:=MeshInstance3D.new()
	mi.mesh=bevel_meshes[key]
	mi.material_override=mat(c,.0)
	mi.rotation.z=PI/2
	mi.position=p
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func wheel(parent:Node3D,x:float,z:float,r:float,index:int,side:float)->Node3D:
	var node:=pivot(parent,Vector3(x,r,z),"Wheel%d" % index)
	var width:=.10
	part(node,"cylinder",Vector3.ZERO,Vector3(r*1.70,width,r*1.70),RUBBER,Vector3(0,0,PI/2),0.0,.0)
	torus(node,Vector3.ZERO,r,.031,RUBBER)
	for sign_value:float in [-1.0,1.0]:
		torus(node,Vector3(sign_value*.027,0,0),r*.92,.025,RUBBER)
	part(node,"cylinder",Vector3(side*.052,0,0),Vector3(r*1.16,.018,r*1.16),STEEL,Vector3(0,0,PI/2),0,.58)
	part(node,"cylinder",Vector3(side*.064,0,0),Vector3(r*.86,.026,r*.86),FRAME,Vector3(0,0,PI/2),0,.35)
	part(node,"cylinder",Vector3(side*.080,0,0),Vector3(r*.47,.03,r*.47),STEEL,Vector3(0,0,PI/2),0,.63)
	for i in 10:
		var angle:=TAU*float(i)/10.0
		var radial:=Vector3(0,cos(angle),sin(angle))
		part(node,"box",radial*r*.94,Vector3(width,.018,.025),FRAME,Vector3(angle,0,0),0.0,.0)
	for i in 6:
		var angle:=TAU*float(i)/6.0
		part(node,"cylinder",Vector3(side*.082,cos(angle)*r*.34,sin(angle)*r*.34),Vector3(.018,.017,.018),GOLD_DARK,Vector3(0,0,PI/2),0,.5)
	direct_batch(node)
	return node

static func light(parent:Node3D,p:Vector3,s:Vector3,c:Color,r:=Vector3.ZERO)->MeshInstance3D:
	return part(parent,"box",p,s,c,r,1.3,.1)

static func badge(parent:Node3D,p:Vector3,text:String,side:float,c:Color)->void:
	var label:=Label3D.new()
	label.text=text
	label.font_size=36
	label.pixel_size=.0016
	label.modulate=c
	label.outline_size=0
	label.no_depth_test=false
	label.rotation.y=side*PI/2
	parent.add_child(label);label.position=p

static func logistics(root:Node3D)->Dictionary:
	root.set_meta("rk_robot_art","logistics")
	var chassis:=pivot(root,Vector3.ZERO,"CargoRover")
	# Rugged industrial transport rover, independent suspension, low cargo bed.
	panel(chassis,Vector3(0,.265,0),Vector3(.49,.18,1.04),FRAME,.05)
	panel(chassis,Vector3(0,.41,-.33),Vector3(.575,.32,.36),GOLD,.06,Vector3(-.16,0,0))
	panel(chassis,Vector3(0,.66,-.32),Vector3(.51,.29,.34),GOLD,.06)
	panel(chassis,Vector3(0,.76,-.29),Vector3(.43,.09,.30),STEEL,.025,Vector3(-.07,0,0),.65)
	panel(chassis,Vector3(0,.65,-.515),Vector3(.49,.18,.035),DARK,.012)
	panel(chassis,Vector3(0,.65,-.537),Vector3(.43,.115,.014),GLASS,.004)
	for x:float in [-.13,.13]:
		light(chassis,Vector3(x,.65,-.547),Vector3(.14,.034,.012),CYAN)
		panel(chassis,Vector3(x,.49,-.525),Vector3(.14,.08,.06),DARK,.02)
		light(chassis,Vector3(x,.49,-.557),Vector3(.11,.035,.012),WHITE)
	panel(chassis,Vector3(0,.305,-.57),Vector3(.59,.12,.09),FRAME,.025)
	part(chassis,"box",Vector3(0,.29,-.625),Vector3(.36,.035,.012),STEEL)
	# Reinforced open bed: corrugated floor, two rails, rear gate and tie-downs.
	panel(chassis,Vector3(0,.43,.175),Vector3(.62,.10,.78),STEEL,.022,Vector3.ZERO,.55)
	for i in 7:
		part(chassis,"box",Vector3((i-3)*.077,.488,.175),Vector3(.027,.013,.68),FRAME)
	for side:float in [-1.0,1.0]:
		panel(chassis,Vector3(side*.30,.56,.175),Vector3(.065,.18,.77),GOLD,.019)
		panel(chassis,Vector3(side*.306,.67,.175),Vector3(.058,.034,.80),FRAME,.01)
		for z:float in [-.14,.12,.39]:
			panel(chassis,Vector3(side*.337,.58,z),Vector3(.024,.13,.065),GOLD_DARK,.006)
		for z:float in [-.13,.44]:
			part(chassis,"cylinder",Vector3(side*.302,.689,z),Vector3(.045,.025,.045),STEEL)
		panel(chassis,Vector3(side*.294,.36,-.19),Vector3(.075,.10,.19),GOLD_DARK,.02)
		for i in 4:
			part(chassis,"box",Vector3(side*.280,.56,-.31+i*.042),Vector3(.014,.055,.018),FRAME,Vector3(-.28,0,0))
		badge(chassis,Vector3(side*.345,.595,.181),"RK–L3",side,DARK)
	panel(chassis,Vector3(0,.56,.575),Vector3(.64,.19,.055),GOLD,.018)
	part(chassis,"box",Vector3(0,.61,.608),Vector3(.43,.055,.016),FRAME)
	for x:float in [-.23,.23]:
		light(chassis,Vector3(x,.51,.610),Vector3(.11,.034,.012),RED)
	panel(chassis,Vector3(0,.64,-.19),Vector3(.61,.33,.05),FRAME,.016)
	# Independent wheels and integrated over-tyre fairings.
	var wheels:Array[Node3D]=[]
	for side:float in [-1.0,1.0]:
		for z:float in [-.34,.10,.42]:
			wheels.append(wheel(root,side*.31,z,.145,wheels.size(),side))
			panel(chassis,Vector3(side*.316,.325,z),Vector3(.17,.065,.29),GOLD,.018)
	var beacon_base:=pivot(chassis,Vector3(0,.835,-.31),"SensorTurret")
	part(beacon_base,"cylinder",Vector3.ZERO,Vector3(.17,.055,.17),FRAME)
	panel(beacon_base,Vector3(0,.047,0),Vector3(.122,.06,.11),GLASS,.015)
	var beacon:=light(beacon_base,Vector3(0,.083,0),Vector3(.08,.02,.08),GOLD)
	beacon.set_meta("dynamic",true)
	direct_batch(beacon_base)
	var status:Array[MeshInstance3D]=[]
	for i in 5:
		var m:=part(chassis,"box",Vector3((i-2)*.065,.792,-.445),Vector3(.043,.022,.031),STEEL)
		m.set_meta("dynamic",true)
		status.append(m)
	direct_batch(chassis)
	return {"chassis":chassis,"wheels":wheels,"beacon":beacon,"status":status}

static func collector(root:Node3D)->Dictionary:
	root.set_meta("rk_robot_art","collector")
	var chassis:=pivot(root,Vector3.ZERO,"CollectorChassis")
	# Compact teal and warm porcelain shell, rounded industrial cleaner
	# silhouette with a distinct central sensor and articulated service fork.
	panel(chassis,Vector3(0,.30,.035),Vector3(.53,.23,.91),FRAME,.055)
	panel(chassis,Vector3(0,.49,.13),Vector3(.57,.28,.63),TEAL,.068)
	panel(chassis,Vector3(0,.61,.22),Vector3(.48,.14,.40),IVORY,.039)
	panel(chassis,Vector3(0,.47,-.26),Vector3(.55,.27,.26),IVORY,.04,Vector3(-.22,0,0))
	panel(chassis,Vector3(0,.29,-.45),Vector3(.59,.13,.12),FRAME,.03)
	panel(chassis,Vector3(0,.43,-.405),Vector3(.42,.105,.045),DARK,.013)
	for x:float in [-.19,.19]:
		light(chassis,Vector3(x,.46,-.434),Vector3(.08,.034,.017),WHITE)
	# Rear bag cradle is physically visible as an open shell and rail.
	panel(chassis,Vector3(0,.42,.20),Vector3(.50,.08,.41),STEEL,.021)
	for side:float in [-1.0,1.0]:
		panel(chassis,Vector3(side*.26,.55,.23),Vector3(.052,.13,.41),IVORY,.014)
		panel(chassis,Vector3(side*.28,.66,.24),Vector3(.043,.027,.42),FRAME,.008)
		for j in 4:
			part(chassis,"box",Vector3(side*.295,.49,-.025+j*.054),Vector3(.015,.052,.022),FRAME,Vector3(.22,0,0))
		badge(chassis,Vector3(side*.31,.59,.154),"RK–C",side,IVORY)
	panel(chassis,Vector3(0,.51,.47),Vector3(.48,.16,.055),TEAL,.016)
	light(chassis,Vector3(0,.55,.505),Vector3(.26,.025,.013),RED)
	var wheels:Array[Node3D]=[]
	for side:float in [-1.0,1.0]:
		for z:float in [-.265,.29]:
			wheels.append(wheel(root,side*.293,z,.135,wheels.size(),side))
			panel(chassis,Vector3(side*.31,.31,z),Vector3(.16,.066,.26),TEAL,.022)
	# High service sensor on a swivel mast.
	panel(chassis,Vector3(0,.76,-.18),Vector3(.14,.29,.15),FRAME,.026)
	var head:=pivot(chassis,Vector3(0,.89,-.18),"OpticalHead")
	panel(head,Vector3.ZERO,Vector3(.34,.21,.21),IVORY,.05)
	panel(head,Vector3(0,.002,-.122),Vector3(.29,.12,.033),GLASS,.010)
	part(head,"sphere",Vector3(0,.004,-.148),Vector3(.10,.10,.035),CYAN,Vector3.ZERO,.7,.1)
	for x:float in [-.095,.095]:
		light(head,Vector3(x,.004,-.144),Vector3(.038,.022,.009),CYAN)
	var lamp:=light(head,Vector3(0,.117,0),Vector3(.085,.018,.035),TEAL)
	lamp.set_meta("dynamic",true)
	direct_batch(head)
	# A folding two-prong collection fork, no weapon or functional design.
	var arm:=pivot(chassis,Vector3(0,.47,-.25),"ServiceFork")
	for side:float in [-1.0,1.0]:
		part(arm,"cylinder",Vector3(side*.215,0,0),Vector3(.13,.08,.13),STEEL,Vector3(0,0,PI/2),0,.56)
		panel(arm,Vector3(side*.215,-.12,-.125),Vector3(.06,.09,.34),FRAME,.022,Vector3(-.46,0,0),.56)
		panel(arm,Vector3(side*.18,-.22,-.29),Vector3(.07,.055,.19),IVORY,.014,Vector3(0,side*.20,0),.35)
		panel(arm,Vector3(side*.125,-.225,-.38),Vector3(.10,.065,.10),TEAL,.022,Vector3(0,-side*.23,0))
	part(arm,"cylinder",Vector3(0,-.16,-.26),Vector3(.05,.36,.05),STEEL,Vector3(0,0,PI/2),0,.64)
	direct_batch(arm)
	direct_batch(chassis)
	return {"chassis":chassis,"wheels":wheels,"arm":arm,"head":head,"lamp":lamp}

# Fictional tank-shaped service robot. A solid glowing energy orb and closed
# decorative emitter form the visual attack prop; no functional mechanism.
static func combat(root:Node3D,tier:int)->Dictionary:
	root.set_meta("rk_robot_art","combat")
	root.set_meta("rk_robot_tier",tier)
	var armor:Color=[Color(.60,.26,.14),Color(.90,.47,.12),Color(.56,.22,.40)][tier-1]
	var accent:Color=[Color(.30,.92,.85),Color(.42,.82,1.0),Color(.90,.44,1.0)][tier-1]
	var chassis:=pivot(root,Vector3.ZERO,"TankRoverChassis")
	panel(chassis,Vector3(0,.265,0),Vector3(.56,.22,.99),FRAME,.052)
	panel(chassis,Vector3(0,.425,.015),Vector3(.61,.28,.92),armor,.075)
	panel(chassis,Vector3(0,.555,-.05),Vector3(.50,.13,.72),STEEL,.033,Vector3.ZERO,.52)
	panel(chassis,Vector3(0,.38,-.49),Vector3(.59,.18,.09),DARK,.035,Vector3(-.18,0,0))
	for x:float in [-.19,.19]:
		light(chassis,Vector3(x,.405,-.548),Vector3(.10,.035,.013),WHITE)
	panel(chassis,Vector3(0,.30,-.54),Vector3(.60,.085,.075),FRAME,.025)
	for side:float in [-1,1]:
		panel(chassis,Vector3(side*.325,.485,0),Vector3(.10,.14,.80),FRAME,.03)
		for z:float in [-.31,-.05,.22]:
			panel(chassis,Vector3(side*.374,.49,z),Vector3(.028,.108,.21),armor,.012,Vector3(0,0,side*.08))
		if tier>=2:
			for z:float in [-.20,.18]:
				panel(chassis,Vector3(side*.37,.58,z),Vector3(.045,.095,.27),STEEL,.018,Vector3(0,0,side*.20),.56)
		badge(chassis,Vector3(side*.403,.505,.06),"RK–T%d" % tier,side,IVORY)
	panel(chassis,Vector3(0,.39,.49),Vector3(.56,.15,.045),FRAME,.015)
	for x:float in [-.20,.20]:light(chassis,Vector3(x,.41,.519),Vector3(.12,.034,.014),RED)
	var wheels:Array[Node3D]=[]
	var zs:=[-.31,.31] if tier==1 else [-.35,.0,.35]
	for side:float in [-1,1]:
		for z:float in zs:
			wheels.append(wheel(root,side*.315,z,.145,wheels.size(),side))
	part(chassis,"cylinder",Vector3(0,.64,0),Vector3(.43,.11,.43),DARK,Vector3.ZERO,0,.40)
	var turret:=pivot(chassis,Vector3(0,.72,0),"EnergyTurret")
	panel(turret,Vector3(0,.045,.07),Vector3(.47,.24,.40),armor,.058)
	panel(turret,Vector3(0,.16,.10),Vector3(.41,.075,.32),FRAME,.022,Vector3.ZERO,.42)
	panel(turret,Vector3(0,.043,-.155),Vector3(.34,.13,.04),GLASS,.011)
	for x:float in [-.10,.10]:
		light(turret,Vector3(x,.052,-.180),Vector3(.07,.027,.012),accent)
	var emitter:=pivot(turret,Vector3(0,.053,-.14),"ArcadePulseEmitter")
	panel(emitter,Vector3(0,0,-.12),Vector3(.23,.23,.32),FRAME,.056)
	part(emitter,"cylinder",Vector3(0,0,-.27),Vector3(.19,.10,.19),STEEL,Vector3(PI/2,0,0),0,.50)
	part(emitter,"cylinder",Vector3(0,0,-.33),Vector3(.22,.09,.22),armor,Vector3(PI/2,0,0))
	part(emitter,"sphere",Vector3(0,0,-.392),Vector3(.14,.14,.065),accent,Vector3.ZERO,1.4,.1)
	var muzzle:=pivot(emitter,Vector3(0,0,-.44),"PulseOrigin")
	if tier==3:
		for side:float in [-1,1]:
			panel(turret,Vector3(side*.25,.045,.08),Vector3(.09,.19,.30),FRAME,.023)
			light(turret,Vector3(side*.305,.075,.08),Vector3(.018,.03,.19),accent)
	direct_batch(emitter)
	direct_batch(turret)
	direct_batch(chassis)
	return {"chassis":chassis,"wheels":wheels,"turret":turret,"emitter":emitter,"muzzle":muzzle,"color":accent}
