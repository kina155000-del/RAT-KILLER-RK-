class_name RKHouseDecor
extends RefCounted
## Original, procedural static décor. Batch by room/material so the street is
## cheap to draw and decoration never adds gameplay colliders.
var parent: Node3D
var quality: int
var batches: Dictionary = {}
var primitive_meshes: Dictionary = {}
var artwork_loaded: Dictionary={}
static var art_cache: Dictionary={}
var art_root: Node3D
var zone := "Exterior"
var offset:=Vector3.ZERO

const PLASTER := Color(0.72,0.70,0.62)
const WOOD := Color(0.35,0.23,0.15)
const OAK := Color(0.53,0.37,0.23)
const STEEL := Color(0.41,0.47,0.49)
const DARK := Color(0.12,0.16,0.17)
const IVORY := Color(0.81,0.79,0.70)
const TEAL := Color(0.24,0.39,0.38)

func _init(root: Node3D, level: int) -> void:
	parent = root
	quality = level

func piece(pos: Vector3, size: Vector3, color: Color, kind: String = "box", rot: Vector3 = Vector3.ZERO, emission: float = 0.0) -> void:
	var key := zone + "|" + kind + "|" + str(color) + "|" + str(emission)
	if not batches.has(key):
		batches[key] = {"zone":zone,"kind":kind,"color":color,"emission":emission,"transforms":[]}
	# Godot 4.4.1: rotation * diagonal scale applies local-axis scaling.
	# Basis.scaled_local() is not available in the CI engine version.
	batches[key].transforms.append(Transform3D(Basis.from_euler(rot) * Basis.from_scale(size),pos+offset))

func mesh_for(kind: String) -> PrimitiveMesh:
	if not primitive_meshes.has(kind):
		match kind:
			"sphere":
				var s := SphereMesh.new()
				s.radial_segments=10
				s.rings=5
				primitive_meshes[kind]=s
			"cylinder", "cone":
				var c := CylinderMesh.new()
				c.radial_segments=10
				if kind=="cone":
					c.top_radius=0
				primitive_meshes[kind]=c
			_:
				primitive_meshes[kind]=BoxMesh.new()
	return primitive_meshes[kind]

func finish() -> void:
	var root := Node3D.new()
	root.name="DecoracionEstatica"
	parent.add_child(root)
	for key in batches:
		var data: Dictionary=batches[key]
		var mesh := MultiMesh.new()
		mesh.transform_format=MultiMesh.TRANSFORM_3D
		mesh.mesh=mesh_for(data.kind)
		mesh.instance_count=data.transforms.size()
		for i in mesh.instance_count:
			mesh.set_instance_transform(i,data.transforms[i])
		var batch := MultiMeshInstance3D.new()
		batch.name=data.zone+"_"+str(root.get_child_count())
		batch.multimesh=mesh
		batch.material_override=RKVisuals.material(data.color,0.82,data.emission)
		if data.zone=="Avenida" and data.kind=="box" and data.color==Color(0.24,0.33,0.29):
			batch.material_override=RKHouseMaterials.surface("garden_grass",0.65)
		# Static props have no shadow casting, including on medium/high. Core
		# house structure still casts shadows per graphics settings.
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(batch)
	contact_shadows(root)
	batches.clear()

func load_art(name: String) -> bool:
	if artwork_loaded.has(name):return artwork_loaded[name]
	var path: String="res://assets/house/"+name+".glb"
	if not ResourceLoader.exists(path):
		push_error("RK missing custom room model: "+path)
		artwork_loaded[name]=false
		return false
	if not art_cache.has(name):art_cache[name]=load(path)
	var scene: PackedScene=art_cache[name]
	if scene==null:
		artwork_loaded[name]=false
		return false
	if not is_instance_valid(art_root):
		art_root=Node3D.new()
		art_root.name="RK_Furniture_Art"
		parent.add_child(art_root)
	var model:=scene.instantiate() as Node3D
	model.name="Art_"+name
	art_root.add_child(model)
	for value in model.find_children("*","MeshInstance3D",true,false):
		var mesh: MeshInstance3D=value
		# Only major rounded furniture casts shadows on medium/high. Tiny
		# details and low-quality mobile meshes stay shadow-free.
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality>=1 and mesh.name.begins_with("Shadow_") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	artwork_loaded[name]=true
	return true

func contact_shadows(root: Node3D) -> void:
	# One instanced draw call with feathered contact occlusion under major
	# props. Shadows never add colliders or fill the bed's true opening.
	var entries: Array=[
		[Vector3(-7.5,.058,4.6),Vector2(2.87,1.26)],
		[Vector3(-4.6,.058,3.75),Vector2(1.18,1.20)],
		[Vector3(-7.25,.062,3.1),Vector2(1.92,1.05)],
		[Vector3(-7.25,.058,1.05),Vector2(2.35,.82)],
		[Vector3(-9.75,.058,1.6),Vector2(.76,1.57)],
		[Vector3(9.15,.058,4.55),Vector2(1.85,2.60)],
		[Vector3(9.05,.058,1.1),Vector2(1.35,1.10)],
		[Vector3(5.35,.058,3.15),Vector2(1.72,1.40)],
		[Vector3(-7.55,.058,-6.25),Vector2(2.55,2.52)],
		[Vector3(-1.7,.058,-7.7),Vector2(2.25,1.07)],
		[Vector3(8.9,.058,-4.25),Vector2(1.25,1.22)],
		[Vector3(7.45,.058,-4.25),Vector2(1.25,1.22)],
		[Vector3(1.65,.058,-4.5),Vector2(1.25,1.20)],
		[Vector3(2.0,.058,-7.68),Vector2(1.70,.98)],
		[Vector3(3.75,.058,-7.9),Vector2(1.18,.86)],
		[Vector3(4.05,.045,8.25),Vector2(.92,.90)],
		[Vector3(-4.05,.045,8.25),Vector2(.92,.90)]]
	var quad:=PlaneMesh.new()
	quad.size=Vector2.ONE
	var multi:=MultiMesh.new()
	multi.transform_format=MultiMesh.TRANSFORM_3D
	multi.mesh=quad
	multi.instance_count=entries.size()
	for i in entries.size():
		var pos: Vector3=entries[i][0];var dims: Vector2=entries[i][1]
		multi.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(dims.x,1,dims.y)),pos))
	var node:=MultiMeshInstance3D.new()
	node.name="FurnitureContactShadows"
	node.multimesh=multi;node.material_override=RKHouseMaterials.contact()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)

func house_trim() -> void:
	zone="Fachada"
	# Masonry plinth, gutters, porch canopy and a stepped walkway.
	for x in [-10.62,10.62]:
		piece(Vector3(x,0.18,-1.4),Vector3(0.07,0.29,15.2),Color(0.38,0.40,0.36))
		piece(Vector3(x,3.19,-1.4),Vector3(0.14,0.13,15.4),DARK)
	piece(Vector3(0,3.19,-9.02),Vector3(21.25,0.13,0.14),DARK)
	piece(Vector3(0,3.19,6.22),Vector3(21.25,0.13,0.14),DARK)
	# Rear patio is an open door gap; plinth goes around it.
	for data in [[Vector3(-2.70,0.18,-9.02),Vector3(15.35,0.29,0.07)],[Vector3(8.7,0.18,-9.02),Vector3(3.4,0.29,0.07)],[Vector3(-5.7,0.18,6.22),Vector3(9.4,0.29,0.07)],[Vector3(5.7,0.18,6.22),Vector3(9.4,0.29,0.07)]]:
		piece(data[0],data[1],Color(0.38,0.40,0.36))
	piece(Vector3(0,2.83,6.65),Vector3(3.45,0.14,1.40),WOOD)
	for x in [-1.54,1.54]:
		piece(Vector3(x,2.58,6.48),Vector3(0.10,0.52,0.10),WOOD, "box",Vector3(0.55,0,0))
		for z in [-9.08,6.28]:
			piece(Vector3(signf(x)*10.48,1.64,z),Vector3(0.09,2.93,0.09),DARK)
	# Window aprons and shutters align with the existing window openings.
	for x in [-5.6,5.6]:
		piece(Vector3(x,1.02,6.28),Vector3(2.92,0.13,0.30),IVORY)
		for side in [-1,1]:
			piece(Vector3(x+side*1.60,1.80,6.20),Vector3(0.42,1.56,0.09),TEAL)
			if quality>0:
				for k in 9:
					piece(Vector3(x+side*1.60,1.10+k*0.17,6.26),Vector3(0.35,0.045,0.035),Color(0.34,0.48,0.44))
	piece(Vector3(0,0.04,6.54),Vector3(2.15,0.025,0.94),Color(0.23,0.24,0.21))
	for i in 5:
		piece(Vector3(-1.49+i*0.74,0.039,9.8),Vector3(0.026,0.01,6.40),Color(0.38,0.39,0.37))
	# Lobby gate closed; mission gate leaves physically open beside the path.
	if parent.is_lobby:
		piece(Vector3(0,0.38,13.1),Vector3(2.65,0.65,0.071),DARK)
		for i in 9:
			piece(Vector3(-1.19+i*0.30,0.66,13.1),Vector3(0.075,1.12,0.07),STEEL)
		piece(Vector3(0,0.98,13.1),Vector3(2.65,0.09,0.07),STEEL)
	else:
		for x in [-1.43,1.43]:
			piece(Vector3(x,0.38,12.44),Vector3(0.071,0.65,1.27),DARK)
			for i in 5:piece(Vector3(x,0.66,11.87+i*0.29),Vector3(0.075,1.12,0.07),STEEL)
			piece(Vector3(x,0.98,12.44),Vector3(0.07,0.09,1.27),STEEL)
	for x in [-1.43,1.43]:
		piece(Vector3(x,0.65,13.2),Vector3(0.20,1.40,0.24),WOOD)
	if parent.is_lobby:piece(Vector3(1.12,0.69,13.16),Vector3(0.22,0.1,0.08),Color(0.66,0.54,0.29))
	piece(Vector3(-2.0,0.77,12.42),Vector3(0.10,1.54,0.10),DARK)
	piece(Vector3(-2.0,1.48,12.42),Vector3(0.44,0.27,0.35),TEAL)
	piece(Vector3(-2.0,1.52,12.60),Vector3(0.32,0.045,0.025),DARK)

func living() -> void:
	if load_art("living"):return
	zone="Sala"
	# Sofa back, two rolled cushions, arms and legs. Fit original footprint.
	piece(Vector3(-7.5,0.29,4.6),Vector3(2.18,0.44,1.04),TEAL)
	piece(Vector3(-7.5,0.82,5.02),Vector3(2.18,0.67,0.24),TEAL)
	for x in [-8.00,-7.00]:
		piece(Vector3(x,0.60,4.59),Vector3(0.98,0.24,0.77),Color(0.37,0.53,0.49))
		piece(Vector3(x,0.93,4.87),Vector3(0.98,0.48,0.24),Color(0.33,0.47,0.44),"box",Vector3(-0.10,0,0))
	for x in [-8.47,-6.53]:
		piece(Vector3(x,0.70,4.59),Vector3(0.24,0.32,0.94),TEAL)
		for z in [4.25,4.94]:
			piece(Vector3(x,0.078,z),Vector3(0.13,0.16,0.15),WOOD)
	piece(Vector3(-8.0,0.98,4.72),Vector3(0.35,0.38,0.25),Color(0.73,0.52,0.29),"box",Vector3(0,0,-0.17))
	# Low rug and coffee table are aligned in front of sofa.
	offset=Vector3(-2.15,0,0)
	piece(Vector3(-5.1,0.037,3.1),Vector3(2.45,0.009,1.85),Color(0.39,0.24,0.17))
	for x in [-6.25,-3.95]:
		piece(Vector3(x,0.043,3.1),Vector3(0.07,0.009,1.78),Color(0.68,0.46,0.27))
	piece(Vector3(-5.1,0.615,3.1),Vector3(1.55,0.13,0.85),OAK)
	for x in [-5.72,-4.48]:
		for z in [2.81,3.39]:
			piece(Vector3(x,0.28,z),Vector3(0.11,0.56,0.11),WOOD)
	piece(Vector3(-5.29,0.70,3.15),Vector3(0.35,0.04,0.24),Color(0.65,0.61,0.48))
	piece(Vector3(-4.76,0.74,2.99),Vector3(0.10,0.12,0.10),IVORY,"cylinder")
	offset=Vector3.ZERO
	piece(Vector3(-7.25,0.41,1.05),Vector3(2,0.82,0.60),WOOD)
	piece(Vector3(-7.25,0.83,1.05),Vector3(2.05,0.08,0.64),OAK)
	for x in [-7.75,-6.75]:
		piece(Vector3(x,0.48,1.36),Vector3(0.94,0.59,0.045),OAK)
		piece(Vector3(x,0.48,1.395),Vector3(0.22,0.045,0.06),DARK)
	piece(Vector3(-7.25,0.91,1.06),Vector3(0.52,0.08,0.29),DARK)
	piece(Vector3(-7.25,1.29,1.06),Vector3(1.65,0.83,0.12),DARK)
	piece(Vector3(-7.25,1.30,1.126),Vector3(1.54,0.72,0.014),Color(0.075,0.13,0.15))
	piece(Vector3(-6.51,0.92,1.14),Vector3(0.035,0.035,0.014),Color(0.48,0.78,0.45),"box",Vector3.ZERO,0.55)
	# Wall art, geometric originals.
	piece(Vector3(-10.16,1.95,3.1),Vector3(0.07,0.92,0.74),WOOD)
	piece(Vector3(-10.11,1.95,3.1),Vector3(0.035,0.79,0.61),IVORY)
	piece(Vector3(-10.08,2.00,3.1),Vector3(0.018,0.39,0.38),Color(0.26,0.42,0.44),"sphere")

	# Armchair and bookcase form a compact sitting area, not scattered props.
	piece(Vector3(-4.60,0.35,3.75),Vector3(0.92,0.45,0.95),TEAL)
	piece(Vector3(-4.60,0.81,4.13),Vector3(0.94,0.58,0.18),TEAL)
	for x in [-4.96,-4.24]:piece(Vector3(x,0.63,3.75),Vector3(0.20,0.31,0.88),TEAL)
	piece(Vector3(-4.6,0.61,3.69),Vector3(0.64,0.16,0.64),Color(0.37,0.53,0.49))
	piece(Vector3(-9.75,0.90,1.60),Vector3(0.58,1.8,1.45),OAK)
	for y in [0.28,0.84,1.39]:
		piece(Vector3(-9.43,y,1.60),Vector3(0.09,0.09,1.4),WOOD)
		for k in 5:piece(Vector3(-9.39,y+0.19,1.10+k*0.22),Vector3(0.09,0.28,0.17),[TEAL,IVORY,Color(0.49,0.27,0.19)][k%3])

func kitchen() -> void:
	if load_art("kitchen"):return
	zone="Cocina"
	# Counter fronts, handles, steel sink with raised edges and cooktop.
	offset=Vector3(1.45,0,0)
	piece(Vector3(7.7,0.49,4.55),Vector3(1.65,0.98,2.4),Color(0.50,0.53,0.49))
	piece(Vector3(7.7,1.03,4.55),Vector3(1.75,0.11,2.5),DARK)
	for z in [3.73,4.55,5.37]:
		piece(Vector3(6.858,0.49,z),Vector3(0.045,0.78,0.76),IVORY)
		piece(Vector3(6.81,0.76,z),Vector3(0.07,0.045,0.27),STEEL)
	piece(Vector3(7.69,1.10,5.12),Vector3(0.95,0.04,0.78),STEEL)
	piece(Vector3(7.69,1.13,5.12),Vector3(0.77,0.025,0.60),Color(0.20,0.26,0.27))
	piece(Vector3(8.22,1.23,5.12),Vector3(0.065,0.33,0.065),STEEL,"cylinder")
	piece(Vector3(8.07,1.39,5.12),Vector3(0.35,0.07,0.07),STEEL)
	piece(Vector3(7.69,1.107,3.90),Vector3(0.94,0.035,0.78),Color(0.08,0.10,0.10))
	for x in [7.47,7.91]:
		for z in [3.72,4.08]:
			piece(Vector3(x,1.137,z),Vector3(0.28,0.025,0.28),STEEL,"cylinder")
	piece(Vector3(7.6,0.97,1.1),Vector3(1.2,1.94,0.95),Color(0.72,0.77,0.75))
	for data in [[0.65,1.19],[1.65,0.72]]:
		piece(Vector3(6.985,data[0],1.1),Vector3(0.055,data[1],0.91),Color(0.79,0.82,0.79))
		piece(Vector3(6.93,data[0],1.43),Vector3(0.09,0.38,0.06),DARK)
	offset=Vector3(1.90,0,-1.0)
	piece(Vector3(3.45,0.70,4.15),Vector3(1.6,0.12,1.25),OAK)
	for x in [2.77,4.13]:
		for z in [3.64,4.66]:
			piece(Vector3(x,0.31,z),Vector3(0.12,0.62,0.12),WOOD)
	piece(Vector3(3.55,0.78,4.15),Vector3(0.51,0.04,0.51),IVORY,"cylinder")
	if quality>0:
		for x in [3.4,3.62]:
			piece(Vector3(x,0.82,4.16),Vector3(0.14,0.11,0.14),Color(0.72,0.40,0.18),"sphere")
		offset=Vector3(1.45,0,0)
		piece(Vector3(7.94,1.23,4.55),Vector3(0.17,0.29,0.17),Color(0.22,0.49,0.45),"cylinder")

	offset=Vector3.ZERO
	for z in [1.95,4.35]:
		piece(Vector3(5.35,0.48,z),Vector3(0.48,0.11,0.48),OAK)
		piece(Vector3(5.35,0.72,z+(-0.20 if z<3.15 else 0.20)),Vector3(0.48,0.42,0.09),WOOD)
		for x in [5.16,5.54]:
			for dz in [-0.17,0.17]:piece(Vector3(x,0.24,z+dz),Vector3(0.07,0.48,0.07),WOOD)

func bedroom() -> void:
	if load_art("bedroom"):return
	zone="Dormitorio"
	# Realistic lower frame, clear 0.44m rodent gap, 4 visible legs.
	var bed:=Vector3(-7.55,0,-6.25)
	piece(bed+Vector3(0,0.51,0),Vector3(2.35,0.14,2.35),WOOD)
	for x in [-1.02,1.02]:
		for z in [-0.99,0.99]:piece(bed+Vector3(x,0.22,z),Vector3(0.13,0.44,0.13),OAK)
	piece(bed+Vector3(0,0.705,0),Vector3(2.23,0.25,2.25),IVORY)
	piece(bed+Vector3(0,0.855,0.12),Vector3(2.23,0.05,1.70),Color(0.30,0.43,0.48))
	piece(bed+Vector3(0,0.885,0.78),Vector3(2.23,0.025,0.16),Color(0.48,0.60,0.60))
	piece(bed+Vector3(0,0.65,-1.16),Vector3(2.35,1.10,0.13),OAK)
	for x in [-0.52,0.52]:piece(bed+Vector3(x,0.905,-0.75),Vector3(0.88,0.15,0.55),IVORY)
	piece(Vector3(-1.7,0.9,-7.7),Vector3(2.1,1.8,0.92),WOOD)
	for x in [-2.38,-1.70,-1.02]:
		piece(Vector3(x,0.99,-7.22),Vector3(0.65,1.59,0.06),OAK)
		piece(Vector3(x+0.22,1.01,-7.16),Vector3(0.06,0.25,0.07),DARK)
	piece(Vector3(-5.6,0.036,-5.15),Vector3(1.15,0.009,2.25),Color(0.40,0.30,0.25))
	piece(Vector3(-10.16,2.02,-3.5),Vector3(0.065,0.75,0.55),WOOD)
	piece(Vector3(-10.11,2.02,-3.5),Vector3(0.025,0.63,0.43),Color(0.64,0.52,0.32))

func utility() -> void:
	if load_art("laundry"):return
	zone="Servicio"
	# Laundry appliances and adjacent storage, compact against rear partition.
	for x in [8.9,7.45]:
		piece(Vector3(x,0.48,-4.25),Vector3(1.12,0.96,1.05),IVORY)
		piece(Vector3(x,0.59,-3.71),Vector3(0.70,0.68,0.07),STEEL,"cylinder",Vector3(PI/2,0,0))
		piece(Vector3(x,0.59,-3.67),Vector3(0.52,0.52,0.05),DARK,"cylinder",Vector3(PI/2,0,0))
		piece(Vector3(x,0.9,-3.70),Vector3(0.76,0.07,0.03),DARK)
	piece(Vector3(1.65,0.45,-4.5),Vector3(1.12,0.90,1.05),OAK)
	piece(Vector3(1.65,0.91,-4.5),Vector3(1.13,0.035,1.06),STEEL)
	for y in [1.56,2.13]:
		piece(Vector3(8.26,y,-5.30),Vector3(2.65,0.10,0.52),DARK)
		for i in range(2 if quality==0 else 4):
			piece(Vector3(7.41+i*.47,y+0.23,-5.30),Vector3(.25,.36,.25),Color(.49,.58,.45) if i%2==0 else IVORY)
	piece(Vector3(10.17,2.74,-3.0),Vector3(.06,.06,5.0),STEEL)

func storage() -> void:
	if load_art("storage"):return
	zone="Bodega"
	# Open low shelf: true 1.18m gap underneath, suitable for crouching and rats.
	for y in [1.24,1.92]:
		piece(Vector3(9.2,y,-7.15),Vector3(1.72,.12,1.48),WOOD)
		for i in range(3):piece(Vector3(8.66+i*.53,y+.19,-7.5),Vector3(.42,.26,.52),Color(.55,.46,.34))
	for x in [8.4,10.0]:
		for z in [-7.78,-6.52]:piece(Vector3(x,1.06,z),Vector3(.12,2.12,.12),STEEL)
	for data in [[Vector3(2.0,.42,-7.68),Vector3(1.55,.84,.83)],[Vector3(3.75,.31,-7.9),Vector3(1.0,.62,.72)]]:
		var pos: Vector3=data[0]
		var dims: Vector3=data[1]
		piece(pos,dims,OAK)
		piece(pos+Vector3(0,dims.y*.5+.01,0),Vector3(.13,.025,dims.z+.01),IVORY)
		piece(pos+Vector3(-.18,.05,dims.z*.5+.015),Vector3(.30,.16,.018),IVORY)

# Small cohesive domestic detail, grouped by room and material for existing batching.
# Every new substantial floor obstacle has its matching house collider.
func furnishing_details() -> void:
	if artwork_loaded.get("living",false) and artwork_loaded.get("kitchen",false) and artwork_loaded.get("bedroom",false) and artwork_loaded.get("laundry",false) and artwork_loaded.get("storage",false):return
	var cream:=Color(0.88,0.82,0.68)
	var ochre:=Color(0.72,0.47,0.22)
	var rust:=Color(0.48,0.23,0.17)
	var green:=Color(0.25,0.45,0.30)
	var blue:=Color(0.31,0.44,0.54)
	zone="SalaDetalle"
	# Side table and reading lamp in a coherent seating group.
	piece(Vector3(-5.7,0.34,4.98),Vector3(0.50,0.68,0.55),WOOD)
	piece(Vector3(-5.7,0.70,4.98),Vector3(0.57,0.08,0.61),OAK)
	piece(Vector3(-5.7,0.77,4.98),Vector3(0.26,0.07,0.26),STEEL,"cylinder")
	piece(Vector3(-5.7,0.94,4.98),Vector3(0.055,0.32,0.055),DARK,"cylinder")
	piece(Vector3(-5.7,1.13,4.98),Vector3(0.35,0.29,0.35),cream,"cone")
	piece(Vector3(-9.55,0.065,4.40),Vector3(0.40,0.13,0.40),DARK,"cylinder")
	piece(Vector3(-9.55,0.82,4.40),Vector3(0.065,1.50,0.065),DARK,"cylinder")
	piece(Vector3(-9.55,1.60,4.40),Vector3(0.49,0.37,0.49),cream,"cone")
	# Finished cushions, coffee table objects and framed wall art.
	for data in [[Vector3(-7.10,0.79,4.74),rust,-0.12],[Vector3(-7.85,0.83,4.74),cream,0.12],[Vector3(-4.60,0.76,3.94),ochre,0.0]]:
		piece(data[0],Vector3(.37,.31,.15),data[1],"box",Vector3(-.17,0,data[2]))
	for data in [[Vector3(-7.51,.743,3.18),blue],[Vector3(-7.45,.78,3.18),cream],[Vector3(-7.41,.815,3.15),rust]]:
		piece(data[0],Vector3(.38,.032,.25),data[1])
	piece(Vector3(-6.83,.77,3.00),Vector3(.30,.035,.08),DARK)
	for k in 4:piece(Vector3(-6.93+.05*k,.795,3.00),Vector3(.025,.01,.045),STEEL)
	piece(Vector3(-7.01,.78,3.33),Vector3(.12,.16,.12),cream,"cylinder")
	# Warm band along the pale wall, framed set above the TV unit.
	for x in [-7.74,-6.76]:
		piece(Vector3(x,2.34,.25),Vector3(.72,.62,.09),WOOD)
		piece(Vector3(x,2.34,.307),Vector3(.60,.50,.03),cream)
		piece(Vector3(x,2.34,.33),Vector3(.36,.29,.02),blue)
	zone="CocinaDetalle"
	# Upper cabinet kept away from side window and switch.
	piece(Vector3(10.04,2.18,5.26),Vector3(.52,.82,1.16),Color(.49,.54,.48))
	for z in [4.98,5.54]:
		piece(Vector3(9.76,2.18,z),Vector3(.065,.74,.52),cream)
		piece(Vector3(9.71,2.00,z),Vector3(.08,.05,.20),STEEL)
	# Tiled splash strip behind the worktop.
	for z in [4.47,4.88,5.29,5.70]:
		for y in [1.32,1.56]:
			piece(Vector3(10.17,y,z),Vector3(.025,.22,.39),Color(.66,.72,.69) if y>1.4 else Color(.52,.62,.60))
	for data in [[Vector3(9.30,1.17,4.75),cream],[Vector3(9.28,1.19,4.58),STEEL],[Vector3(9.35,1.21,4.41),cream]]:
		piece(data[0],Vector3(.24,.05,.24),data[1],"cylinder")
	piece(Vector3(9.73,1.24,5.60),Vector3(.20,.27,.20),ochre,"cylinder")
	for k in 3:piece(Vector3(9.67+k*.06,1.49,5.60),Vector3(.037,.29,.037),STEEL,"cylinder")
	piece(Vector3(9.60,1.17,3.60),Vector3(.32,.055,.45),OAK)
	piece(Vector3(9.38,1.22,3.52),Vector3(.10,.10,.10),green,"sphere")
	# Dining set and table centerpiece.
	for z in [2.80,3.51]:
		piece(Vector3(5.35,.785,z),Vector3(.34,.025,.34),cream,"cylinder")
		piece(Vector3(5.11,.804,z),Vector3(.10,.14,.10),blue,"cylinder")
		piece(Vector3(5.59,.803,z),Vector3(.026,.025,.19),STEEL)
	piece(Vector3(5.34,.85,3.15),Vector3(.36,.14,.36),ochre,"cylinder")
	for i in range(3 if quality==0 else 5):
		piece(Vector3(5.23+.11*(i%3),.94,3.10+.12*floorf(i/3.0)),Vector3(.11,.12,.11),rust if i%2==0 else green,"sphere")
	zone="DormitorioDetalle"
	# Two low nightstands and individual lamps; drawer faces and handles.
	for x in [-5.90,-9.20]:
		piece(Vector3(x,.31,-6.85),Vector3(.62,.62,.66),OAK)
		for y in [.19,.45]:
			piece(Vector3(x,y,-6.503),Vector3(.57,.24,.045),WOOD)
			piece(Vector3(x,y,-6.47),Vector3(.19,.05,.05),STEEL)
		piece(Vector3(x,.66,-6.85),Vector3(.67,.08,.70),WOOD)
		piece(Vector3(x,.74,-6.88),Vector3(.22,.08,.22),STEEL,"cylinder")
		piece(Vector3(x,.90,-6.88),Vector3(.045,.28,.045),DARK,"cylinder")
		piece(Vector3(x,1.08,-6.88),Vector3(.31,.25,.31),cream,"cone")
	# Folded blanket, seams and extra pillows on the now low bed; no hanging
	# bed skirt blocking the true open rodent gap.
	piece(Vector3(-7.55,.90,-5.53),Vector3(2.08,.075,.43),blue)
	for x in [-8.52,-6.58]:piece(Vector3(x,.90,-6.14),Vector3(.045,.022,1.55),cream)
	piece(Vector3(-7.55,.94,-6.77),Vector3(.48,.18,.38),ochre)
	piece(Vector3(-7.55,.038,-4.65),Vector3(2.2,.008,1.0),Color(.37,.29,.24))
	for x in [-8.57,-6.53]:piece(Vector3(x,.044,-4.65),Vector3(.045,.008,.90),ochre)
	# Writing desk with chair, notebook and small desk lamp.
	piece(Vector3(-9.60,.70,-3.0),Vector3(.78,.12,1.36),OAK)
	for x in [-9.91,-9.29]:
		for z in [-3.58,-2.42]:piece(Vector3(x,.32,z),Vector3(.10,.64,.10),WOOD)
	piece(Vector3(-8.57,.47,-3.0),Vector3(.53,.12,.53),WOOD)
	piece(Vector3(-8.33,.74,-3.0),Vector3(.09,.48,.52),TEAL)
	for x in [-8.77,-8.37]:
		for z in [-3.20,-2.80]:piece(Vector3(x,.22,z),Vector3(.08,.44,.08),WOOD)
	piece(Vector3(-9.58,.775,-2.87),Vector3(.42,.025,.31),cream)
	piece(Vector3(-9.52,.794,-2.88),Vector3(.025,.018,.22),DARK)
	piece(Vector3(-9.72,.78,-3.42),Vector3(.22,.06,.22),STEEL,"cylinder")
	piece(Vector3(-9.72,.97,-3.42),Vector3(.04,.35,.04),DARK,"cylinder")
	piece(Vector3(-9.72,1.17,-3.42),Vector3(.26,.16,.26),ochre,"cone")
	# Wallpaper accent on the wardrobe wall and wall clock.
	piece(Vector3(-3.95,2.08,-8.58),Vector3(.87,.79,.065),WOOD)
	piece(Vector3(-3.95,2.08,-8.535),Vector3(.73,.65,.03),cream)
	piece(Vector3(-3.95,2.07,-8.51),Vector3(.45,.37,.018),green,"sphere")
	zone="ServicioDetalle"
	# Laundry counter, storage bottles, woven basket and wall hooks.
	piece(Vector3(2.25,.36,-3.30),Vector3(.62,.72,.62),Color(.55,.42,.30),"cylinder")
	piece(Vector3(2.25,.73,-3.30),Vector3(.54,.045,.54),cream,"cylinder")
	for i in 8:
		piece(Vector3(2.25+.291*cos(i*PI/4),.36,-3.3+.291*sin(i*PI/4)),Vector3(.035,.66,.035),OAK)
	piece(Vector3(9.77,.44,-1.25),Vector3(.55,.88,.67),TEAL)
	piece(Vector3(9.77,.90,-1.25),Vector3(.61,.07,.73),STEEL)
	piece(Vector3(9.77,.95,-1.25),Vector3(.38,.035,.50),DARK)
	piece(Vector3(9.98,1.09,-1.43),Vector3(.05,.30,.05),STEEL,"cylinder")
	for i in range(4):
		piece(Vector3(7.43+i*.51,1.05,-4.25),Vector3(.23,.075,.30),cream if i%2 else blue)
	for i in range(3):
		piece(Vector3(7.6+i*.34,1.42,-5.34),Vector3(.19,.29,.20),[blue,ochre,green][i])
		piece(Vector3(7.6+i*.34,1.59,-5.34),Vector3(.10,.06,.10),cream)
	piece(Vector3(3.40,1.86,-5.35),Vector3(.67,.13,.09),WOOD)
	for u in [-.23,0,.23]:piece(Vector3(3.40+u,1.78,-5.29),Vector3(.07,.18,.09),STEEL)
	zone="BodegaDetalle"
	# Organized storage, with clear floor and deliberate low shelf opening.
	piece(Vector3(.86,.78,-7.95),Vector3(.72,1.56,.78),Color(.38,.45,.42))
	for y in [.37,.98,1.37]:
		piece(Vector3(.86,y,-7.548),Vector3(.67,.26,.045),TEAL)
		piece(Vector3(.86,y,-7.51),Vector3(.19,.04,.06),STEEL)
	for data in [[Vector3(2.0,.84,-7.68),blue],[Vector3(3.75,.62,-7.9),cream]]:
		piece(data[0]+Vector3(0,.12,0),Vector3(.64,.24,.45),data[1])
		piece(data[0]+Vector3(0,.25,0),Vector3(.69,.045,.49),DARK)
	for x in [8.70,9.27,9.77]:
		piece(Vector3(x,2.18,-7.0),Vector3(.27,.40,.37),[TEAL,ochre,cream][roundi(x*10)%3])
		piece(Vector3(x,2.40,-7.0),Vector3(.15,.05,.15),DARK)
	# Cleaning broom rack against rear partition: harmless static props only.
	piece(Vector3(7.2,1.78,-5.39),Vector3(1.07,.12,.10),WOOD)
	for x in [6.88,7.21,7.54]:
		piece(Vector3(x,1.16,-5.34),Vector3(.055,1.45,.055),OAK,"cylinder",Vector3(0,0,.06))
		piece(Vector3(x,.43,-5.29),Vector3(.22,.29,.16),ochre)

func garden() -> void:
	if load_art("garden"):return
	zone="Jardin"
	var leaf:=Color(.28,.43,.28)
	var bright:=Color(.37,.50,.29)
	var terracotta:=Color(.53,.29,.18)
	var stone:=Color(.55,.56,.51)
	# Landscaped entry remains clear for player, rats and arrival truck.
	for side in [-1,1]:
		piece(Vector3(side*4.05,.25,8.25),Vector3(.86,.50,.76),terracotta)
		piece(Vector3(side*4.05,.52,8.25),Vector3(.92,.09,.82),stone)
		piece(Vector3(side*4.05,.57,8.25),Vector3(.75,.035,.67),WOOD)
		for k in 5:
			var angle:=float(k)*TAU/5.0
			piece(Vector3(side*4.05+.22*cos(angle),.77,8.25+.18*sin(angle)),Vector3(.37,.45,.34),leaf,"sphere")
			piece(Vector3(side*4.05+.25*cos(angle),1.00,8.25+.21*sin(angle)),Vector3(.14,.10,.14),Color(.82,.62,.28),"sphere")
		# Garden bench matches its collision shape, and borders frame the path.
		piece(Vector3(side*8.25,.36,10.5),Vector3(1.58,.11,.65),OAK)
		for z in [10.27,10.73]:
			for x in [side*8.25-.61,side*8.25+.61]:piece(Vector3(x,.15,z),Vector3(.09,.30,.09),DARK)
		for y in [.55,.69]:piece(Vector3(side*8.25,y,10.77),Vector3(1.58,.10,.09),WOOD)
		for k in 6:piece(Vector3(side*1.82,.035,7.4+.78*k),Vector3(.13,.06,.68),stone)
		# Low ornamental beds, stone outlines and flowers kept outside walkable gate.
		piece(Vector3(side*7.30,.03,7.65),Vector3(3.60,.07,1.26),Color(.31,.20,.12))
		for k in 5:
			var x: float=float(side)*(5.90+.67*k)
			piece(Vector3(x,.13,8.31),Vector3(.62,.23,.18),stone)
			piece(Vector3(x,.30,7.65),Vector3(.57,.56,.57),bright,"sphere")
			if quality>0:
				for dz in [-.17,.16]:piece(Vector3(x,.59,7.65+dz),Vector3(.14,.10,.14),terracotta,"sphere")
	# Visible house trim, gutters and rain downspouts, all wall-mounted.
	for z in [-9.04,6.25]:
		piece(Vector3(0,2.92,z),Vector3(21.2,.10,.13),Color(.45,.43,.36))
	for x in [-10.67,10.67]:
		piece(Vector3(x,2.92,-1.4),Vector3(.13,.10,15.1),Color(.45,.43,.36))
		for z in [-8.68,5.84]:
			piece(Vector3(x,1.52,z),Vector3(.10,2.75,.10),DARK,"cylinder")
			piece(Vector3(x,.19,z),Vector3(.18,.23,.12),STEEL)
	# Window-mounted boxes at the front, dark soil and little flower clusters.
	for x in [-5.6,5.6]:
		piece(Vector3(x,.86,6.36),Vector3(1.78,.25,.35),OAK)
		piece(Vector3(x,1.00,6.36),Vector3(1.67,.025,.28),WOOD)
		for k in 5:
			piece(Vector3(x-.64+.32*k,1.16,6.36),Vector3(.29,.30,.27),leaf,"sphere")
			if quality>0:piece(Vector3(x-.64+.32*k,1.32,6.36),Vector3(.12,.10,.12),Color(.72,.47,.22) if k%2==0 else terracotta,"sphere")
	# Porch number plaque and welcome mat read from the road.
	piece(Vector3(1.43,2.26,6.24),Vector3(.34,.29,.065),DARK)
	for x in [1.35,1.50]:piece(Vector3(x,2.26,6.283),Vector3(.07,.16,.025),IVORY)
	for i in 9:piece(Vector3(-.72+.18*i,.055,6.54),Vector3(.05,.018,.69),Color(.47,.44,.35))

func street(stair_aperture: Rect2=Rect2()) -> void:
	zone="Avenida"
	var grass := Color(0.24,0.33,0.29)
	var asphalt := Color(0.17,0.20,0.22)
	var concrete := Color(0.42,0.45,0.44)
	# This is a second, visual-only distant ground layer. Its opening must
	# match the physical stair aperture too, otherwise the upper view shows
	# a floating green sheet that the player walks through.
	var large_ground:=Rect2(Vector2(-68,-59),Vector2(136,126))
	if not stair_aperture.has_area() or not large_ground.intersects(stair_aperture):
		piece(Vector3(0,-0.37,4),Vector3(136,0.55,126),grass)
	else:
		var cut:=large_ground.intersection(stair_aperture)
		for strip in [
			Rect2(large_ground.position,Vector2(cut.position.x-large_ground.position.x,large_ground.size.y)),
			Rect2(Vector2(cut.end.x,large_ground.position.y),Vector2(large_ground.end.x-cut.end.x,large_ground.size.y)),
			Rect2(Vector2(cut.position.x,large_ground.position.y),Vector2(cut.size.x,cut.position.y-large_ground.position.y)),
			Rect2(Vector2(cut.position.x,cut.end.y),Vector2(cut.size.x,large_ground.end.y-cut.end.y))]:
			if not strip.has_area():continue
			var center:Vector2=strip.get_center()
			piece(Vector3(center.x,-.37,center.y),Vector3(strip.size.x,.55,strip.size.y),grass)
	piece(Vector3(0,-0.035,21.0),Vector3(125,0.08,9.6),asphalt)
	for z in [15.15,26.85]:
		piece(Vector3(0,0.035,z),Vector3(125,0.13,2.1),concrete)
		piece(Vector3(0,0.045,z+ (1.08 if z<20 else -1.08)),Vector3(125,0.17,0.18),Color(0.56,0.55,0.49))
		if quality>0:
			for i in range(-19,20):
				piece(Vector3(i*3.1,0.105,z),Vector3(0.025,0.012,2.05),Color(0.24,0.29,0.29))
	for i in range(-16,17):
		piece(Vector3(i*3.7,0.018,21.0),Vector3(1.7,0.013,0.095),Color(0.76,0.66,0.38))
	for x in [-20.0,20.0]:
		for i in 7:
			piece(Vector3(x,0.018,17.4+i*1.05),Vector3(2.0,0.012,0.44),Color(0.72,0.73,0.64))
	# Side street with curb; visible from the lobby to either side.
	for side in [-1,1]:
		piece(Vector3(side*39.0,-0.036,-18),Vector3(8.5,0.08,69.0),asphalt)
		for x in [side*34.0,side*44.0]:
			piece(Vector3(x,0.035,-18),Vector3(1.55,0.13,69.0),concrete)
		for i in 12:
			piece(Vector3(side*39.0,0.017,-48+i*5.5),Vector3(0.10,0.012,2.3),Color(0.76,0.66,0.38))
	# Street lamps are emissive and only nearby poles receive a real light.
	for x in [-42.0,-21.0,-8.5,8.5,21.0,42.0]:
		piece(Vector3(x,2.46,16.0),Vector3(0.13,4.9,0.13),DARK,"cylinder")
		piece(Vector3(x,0.28,16.0),Vector3(0.32,0.56,0.32),STEEL,"cylinder")
		piece(Vector3(x,4.89,16.52),Vector3(0.13,0.13,1.18),DARK)
		piece(Vector3(x,4.88,17.16),Vector3(0.34,0.13,0.52),DARK)
		piece(Vector3(x,4.79,17.16),Vector3(0.26,0.06,0.40),Color(1.0,0.79,0.46),"box",Vector3.ZERO,1.0)
		if absf(x)<10.0:
			var lamp := OmniLight3D.new()
			lamp.name="Farola"
			lamp.position=Vector3(x,4.62,17.16)
			lamp.light_color=Color(1.0,0.76,0.46)
			lamp.light_energy=1.05
			lamp.omni_range=8.0
			lamp.shadow_enabled=false
			parent.add_child(lamp)
	# Modest neighboring houses. Group left, right and opposite blocks separately.
	for side in [-1,1]:
		zone="Vecinos"+str(side)
		for z in [-18.0,-1.0,35.0]:
			neighbor(Vector3(side*25,0,z),z<25,Color(0.53,0.57,0.53) if z<0 else Color(0.64,0.57,0.47))
		for z in [-11.0,11.0,29.0]:
			tree(Vector3(side*18.3,0,z))
	zone="VecinosFrente"
	for x in [-12.3,3.0,15.0]:
		neighbor(Vector3(x,0,35.0),false,Color(0.54,0.59,0.58) if x<0 else Color(0.65,0.61,0.52))
	zone="Coches"
	car(Vector3(-11.5,0,24.1),Color(0.25,0.39,0.43))
	car(Vector3(15.6,0,18.0),Color(0.50,0.29,0.23))

func neighbor(p: Vector3, front_positive: bool, color: Color) -> void:
	var sign_z := 1.0 if front_positive else -1.0
	piece(p+Vector3(0,1.60,0),Vector3(10.8,3.2,8.0),color)
	for side in [-1,1]:
		piece(p+Vector3(side*2.79,3.61,0),Vector3(6.0,0.22,8.65),Color(0.24,0.28,0.27),"box",Vector3(0,0,-side*0.18))
		piece(p+Vector3(side*3.4,1.75,sign_z*4.03),Vector3(2.05,1.35,0.09),DARK)
		piece(p+Vector3(side*3.4,1.75,sign_z*4.09),Vector3(1.84,1.15,0.06),Color(0.83,0.64,0.36),"box",Vector3.ZERO,0.18)
		piece(p+Vector3(side*3.4,1.75,sign_z*4.13),Vector3(0.055,1.15,0.05),DARK)
	piece(p+Vector3(0,1.14,sign_z*4.04),Vector3(1.28,2.28,0.10),WOOD)
	piece(p+Vector3(0,0.03,sign_z*5.5),Vector3(2.0,0.10,3.0),Color(0.43,0.45,0.41))
	piece(p+Vector3(2.8,3.9,-1.7),Vector3(0.65,1.4,0.6),Color(0.45,0.37,0.30))

func tree(p: Vector3) -> void:
	piece(p+Vector3(0,1.65,0),Vector3(0.38,3.3,0.38),WOOD,"cylinder")
	piece(p+Vector3(0,3.6,0),Vector3(3.2,3.4,3.1),Color(0.23,0.37,0.30),"sphere")
	if quality>0:
		piece(p+Vector3(0.9,3.15,0.4),Vector3(2.0,2.0,2.1),Color(0.27,0.40,0.31),"sphere")

func car(p: Vector3, color: Color) -> void:
	piece(p+Vector3(0,0.56,0),Vector3(4.0,0.76,1.72),color)
	piece(p+Vector3(-0.18,1.07,0),Vector3(2.24,0.61,1.52),DARK)
	piece(p+Vector3(-0.18,1.40,0),Vector3(1.81,0.13,1.52),color)
	for x in [-1.25,1.25]:
		for z in [-0.82,0.82]:
			piece(p+Vector3(x,0.34,z),Vector3(0.65,0.23,0.65),Color(0.09,0.12,0.12),"cylinder",Vector3(PI/2,0,0))
			piece(p+Vector3(x,0.34,z*1.10),Vector3(0.36,0.055,0.36),STEEL,"cylinder",Vector3(PI/2,0,0))
	for z in [-0.62,0.62]:
		piece(p+Vector3(2.015,0.70,z),Vector3(0.04,0.16,0.33),IVORY)
		piece(p+Vector3(-2.015,0.70,z),Vector3(0.04,0.16,0.33),Color(0.56,0.19,0.16))
