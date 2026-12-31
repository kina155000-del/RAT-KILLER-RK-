class_name RKHouseDecor
extends RefCounted
## Original, procedural static décor. Batch by room/material so the street is
## cheap to draw and decoration never adds gameplay colliders.
var parent: Node3D
var quality: int
var batches: Dictionary = {}
var primitive_meshes: Dictionary = {}
var zone := "Exterior"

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
	batches[key].transforms.append(Transform3D(Basis.from_euler(rot) * Basis.from_scale(size),pos))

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
		# Static props have no shadow casting, including on medium/high. Core
		# house structure still casts shadows per graphics settings.
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(batch)
	batches.clear()

func house_trim() -> void:
	zone="Fachada"
	# Masonry plinth, gutters, porch canopy and a stepped walkway.
	for x in [-9.14,9.14]:
		piece(Vector3(x,0.18,0),Vector3(0.07,0.29,12.4),Color(0.38,0.40,0.36))
		piece(Vector3(x,3.19,0),Vector3(0.14,0.13,12.8),DARK)
	for z in [-6.14,6.14]:
		for x in [-5.04,5.04]:
			piece(Vector3(x,0.18,z),Vector3(7.75,0.29,0.07),Color(0.38,0.40,0.36))
		piece(Vector3(0,3.19,z),Vector3(18.45,0.13,0.14),DARK)
	piece(Vector3(0,2.83,6.65),Vector3(3.45,0.14,1.40),WOOD)
	for x in [-1.54,1.54]:
		piece(Vector3(x,2.58,6.48),Vector3(0.10,0.52,0.10),WOOD, "box",Vector3(0.55,0,0))
		for z in [-6.28,6.28]:
			piece(Vector3(x*5.48,1.64,z),Vector3(0.09,2.93,0.09),DARK)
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
	# Fence remains closed, but now reads as an entrance, not a blank wall.
	piece(Vector3(0,0.38,13.1),Vector3(2.65,0.65,0.071),DARK)
	for i in 9:
		piece(Vector3(-1.19+i*0.30,0.66,13.1),Vector3(0.075,1.12,0.07),STEEL)
	piece(Vector3(0,0.98,13.1),Vector3(2.65,0.09,0.07),STEEL)
	for x in [-1.43,1.43]:
		piece(Vector3(x,0.65,13.2),Vector3(0.20,1.40,0.24),WOOD)
	piece(Vector3(1.12,0.69,13.16),Vector3(0.22,0.1,0.08),Color(0.66,0.54,0.29))
	piece(Vector3(-2.0,0.77,12.42),Vector3(0.10,1.54,0.10),DARK)
	piece(Vector3(-2.0,1.48,12.42),Vector3(0.44,0.27,0.35),TEAL)
	piece(Vector3(-2.0,1.52,12.60),Vector3(0.32,0.045,0.025),DARK)

func living() -> void:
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
	# Low rug, coffee table, shelf and television.
	piece(Vector3(-5.1,0.037,3.1),Vector3(2.45,0.009,1.85),Color(0.39,0.24,0.17))
	for x in [-6.25,-3.95]:
		piece(Vector3(x,0.043,3.1),Vector3(0.07,0.009,1.78),Color(0.68,0.46,0.27))
	piece(Vector3(-5.1,0.615,3.1),Vector3(1.55,0.13,0.85),OAK)
	for x in [-5.72,-4.48]:
		for z in [2.81,3.39]:
			piece(Vector3(x,0.28,z),Vector3(0.11,0.56,0.11),WOOD)
	piece(Vector3(-5.29,0.70,3.15),Vector3(0.35,0.04,0.24),Color(0.65,0.61,0.48))
	piece(Vector3(-4.76,0.74,2.99),Vector3(0.10,0.12,0.10),IVORY,"cylinder")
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
	piece(Vector3(-8.85,1.95,3.1),Vector3(0.07,0.92,0.74),WOOD)
	piece(Vector3(-8.80,1.95,3.1),Vector3(0.035,0.79,0.61),IVORY)
	piece(Vector3(-8.77,2.00,3.1),Vector3(0.018,0.39,0.38),Color(0.26,0.42,0.44),"sphere")

func kitchen() -> void:
	zone="Cocina"
	# Counter fronts, handles, steel sink with raised edges and cooktop.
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
	piece(Vector3(3.45,0.70,4.15),Vector3(1.6,0.12,1.25),OAK)
	for x in [2.77,4.13]:
		for z in [3.64,4.66]:
			piece(Vector3(x,0.31,z),Vector3(0.12,0.62,0.12),WOOD)
	piece(Vector3(3.55,0.78,4.15),Vector3(0.51,0.04,0.51),IVORY,"cylinder")
	if quality>0:
		for x in [3.4,3.62]:
			piece(Vector3(x,0.82,4.16),Vector3(0.14,0.11,0.14),Color(0.72,0.40,0.18),"sphere")
		piece(Vector3(7.94,1.23,4.55),Vector3(0.17,0.29,0.17),Color(0.22,0.49,0.45),"cylinder")

func bedroom() -> void:
	zone="Dormitorio"
	piece(Vector3(-6.7,0.32,-4.15),Vector3(2.35,0.64,2.35),WOOD)
	piece(Vector3(-6.7,0.73,-4.15),Vector3(2.23,0.30,2.25),IVORY)
	piece(Vector3(-6.7,0.88,-3.91),Vector3(2.23,0.085,1.68),Color(0.30,0.43,0.48))
	piece(Vector3(-6.7,0.92,-3.26),Vector3(2.23,0.03,0.16),Color(0.48,0.60,0.60))
	piece(Vector3(-6.7,0.80,-5.30),Vector3(2.35,1.35,0.13),OAK)
	for x in [-7.22,-6.18]:
		piece(Vector3(x,0.95,-4.90),Vector3(0.88,0.21,0.55),IVORY)
	piece(Vector3(-1.2,0.9,-5.0),Vector3(1.35,1.8,0.90),WOOD)
	for x in [-1.55,-0.85]:
		piece(Vector3(x,0.99,-4.53),Vector3(0.65,1.59,0.06),OAK)
		piece(Vector3(x+(-0.22 if x>-1.2 else 0.22),1.01,-4.47),Vector3(0.06,0.25,0.07),DARK)
	piece(Vector3(-4.67,0.036,-4.0),Vector3(0.95,0.009,1.95),Color(0.40,0.30,0.25))
	piece(Vector3(-8.85,2.02,-3.5),Vector3(0.065,0.75,0.55),WOOD)
	piece(Vector3(-8.81,2.02,-3.5),Vector3(0.025,0.63,0.43),Color(0.64,0.52,0.32))

func utility() -> void:
	zone="Servicio"
	for p in [Vector3(7.75,0.44,-4.5),Vector3(5.7,0.36,-4.85),Vector3(1.65,0.45,-4.5)]:
		piece(p,Vector3(1.12,p.y*2,1.05),Color(0.54,0.40,0.25))
		piece(p+Vector3(0,p.y+0.013,0),Vector3(0.13,0.025,1.06),Color(0.76,0.66,0.44))
		piece(p+Vector3(0,0,0.531),Vector3(0.13,p.y*2,0.018),Color(0.76,0.66,0.44))
		piece(p+Vector3(-0.25,0.02,0.536),Vector3(0.32,0.19,0.018),IVORY)
	# Wall-mounted shelf, tucked above the crates; no new floor obstacles.
	for y in [1.56,2.13]:
		piece(Vector3(7.57,y,-5.62),Vector3(2.35,0.10,0.52),DARK)
		for x in [6.5,8.64]:
			piece(Vector3(x,y-0.19,-5.82),Vector3(0.07,0.40,0.07),STEEL)
		for i in range(2 if quality==0 else 4):
			piece(Vector3(6.75+i*0.47,y+0.23,-5.61),Vector3(0.25,0.36,0.25),Color(0.49,0.58,0.45) if i%2==0 else IVORY)
	# Utility conduit on the side wall.
	piece(Vector3(8.84,2.74,-3.0),Vector3(0.06,0.06,5.5),STEEL)

func street() -> void:
	zone="Avenida"
	var grass := Color(0.24,0.33,0.29)
	var asphalt := Color(0.17,0.20,0.22)
	var concrete := Color(0.42,0.45,0.44)
	piece(Vector3(0,-0.37,4),Vector3(136,0.55,126),grass)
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
