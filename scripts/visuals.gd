class_name RKVisuals
extends RefCounted

static var materials: Dictionary = {}
static var meshes: Dictionary = {}

static func material(color: Color, roughness: float = 0.8, emission: float = 0.0) -> StandardMaterial3D:
	var key := str(color) + str(roughness) + str(emission)
	if not materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = roughness
		if emission > 0.0:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = emission
		materials[key] = m
	return materials[key]

static func shape(parent: Node3D, kind: String, pos: Vector3, size: Vector3, color: Color, rot: Vector3 = Vector3.ZERO, emission: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if not meshes.has(kind):
		var mesh: PrimitiveMesh
		match kind:
			"sphere":
				var s := SphereMesh.new()
				s.radial_segments = 10
				s.rings = 5
				mesh = s
			"cylinder":
				var c := CylinderMesh.new()
				c.radial_segments = 10
				mesh = c
			"cone":
				var c := CylinderMesh.new()
				c.top_radius = 0.0
				c.radial_segments = 10
				mesh = c
			_:
				mesh = BoxMesh.new()
		meshes[kind] = mesh
	mi.mesh = meshes[kind]
	mi.material_override = material(color,0.78,emission)
	mi.position = pos
	mi.scale = size
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind == "sphere" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi

static func weapon(parent: Node3D, id: String) -> Node3D:
	var w := Node3D.new()
	parent.add_child(w)
	var dark := Color(0.12,0.16,0.18)
	var grip := Color(0.39,0.25,0.13)
	match id:
		"broom":
			shape(w,"cylinder",Vector3(0,0,-0.65),Vector3(0.055,1.35,0.055),Color(0.67,0.44,0.22),Vector3(PI/2,0,0))
			shape(w,"box",Vector3(0,0,-1.30),Vector3(0.38,0.09,0.18),Color(0.78,0.42,0.13))
			shape(w,"box",Vector3(0,-0.09,-1.30),Vector3(0.42,0.14,0.23),Color(0.87,0.68,0.24))
			for i in 7:
				shape(w,"box",Vector3((i-3)*0.055,-0.16,-1.3),Vector3(0.025,0.12,0.20),grip)
		"pistol":
			shape(w,"box",Vector3(0,0,-0.23),Vector3(0.15,0.14,0.46),dark)
			shape(w,"box",Vector3(0,0.075,-0.27),Vector3(0.14,0.065,0.48),Color(0.32,0.38,0.4))
			shape(w,"box",Vector3(0,-0.16,-0.06),Vector3(0.12,0.26,0.14),dark,Vector3(-0.18,0,0))
			shape(w,"box",Vector3(0,0.13,-0.46),Vector3(0.024,0.04,0.04),Color(0.95,0.79,0.35))
		"shotgun":
			shape(w,"box",Vector3(0,0,-0.32),Vector3(0.17,0.18,0.60),dark)
			shape(w,"cylinder",Vector3(0,0.05,-0.95),Vector3(0.11,0.90,0.11),dark,Vector3(PI/2,0,0))
			shape(w,"box",Vector3(0,-0.065,-0.7),Vector3(0.20,0.12,0.31),grip)
			shape(w,"box",Vector3(0,-0.04,0.19),Vector3(0.17,0.18,0.39),grip)
	return w

static func exterminator(parent: Node3D, suit_id: String, weapon_id: String) -> Node3D:
	var p := Node3D.new()
	parent.add_child(p)
	var suit: Color = RKRules.SUITS[suit_id].color
	var dark := Color(0.10,0.15,0.17)
	var glass := Color(0.14,0.33,0.37)
	var tape := Color(0.82,0.80,0.58)
	shape(p,"sphere",Vector3(0,1.32,0),Vector3(0.67,0.80,0.42),suit)
	shape(p,"box",Vector3(0,1.08,0),Vector3(0.66,0.12,0.45),dark)
	shape(p,"sphere",Vector3(0,1.92,0),Vector3(0.48,0.53,0.48),suit)
	shape(p,"box",Vector3(0,1.95,-0.20),Vector3(0.37,0.16,0.11),glass)
	shape(p,"sphere",Vector3(0,1.78,-0.21),Vector3(0.27,0.18,0.20),dark)
	for x in [-1,1]:
		shape(p,"cylinder",Vector3(x*0.17,1.77,-0.22),Vector3(0.13,0.09,0.13),dark,Vector3(PI/2,0,0))
		shape(p,"sphere",Vector3(x*0.18,0.79,0),Vector3(0.31,0.60,0.31),suit)
		shape(p,"sphere",Vector3(x*0.18,0.35,0),Vector3(0.28,0.54,0.29),suit)
		shape(p,"box",Vector3(x*0.18,0.12,-0.09),Vector3(0.30,0.21,0.46),dark)
		shape(p,"sphere",Vector3(x*0.40,1.46,-0.06),Vector3(0.26,0.51,0.27),suit,Vector3(-0.48,0,x*0.15))
		shape(p,"sphere",Vector3(x*0.34,1.24,-0.33),Vector3(0.24,0.42,0.24),suit,Vector3(-1.0,0,-x*0.34))
		shape(p,"sphere",Vector3(x*0.23,1.22,-0.50),Vector3(0.16,0.17,0.20),dark)
		shape(p,"box",Vector3(x*0.18,0.48,0),Vector3(0.29,0.075,0.31),tape)
	shape(p,"box",Vector3(0,1.42,0.27),Vector3(0.45,0.53,0.24),dark)
	shape(p,"box",Vector3(-0.17,1.48,-0.22),Vector3(0.19,0.15,0.045),tape)
	var w := weapon(p,weapon_id)
	w.position = Vector3(0.22,1.21,-0.44)
	w.rotation = Vector3(0.3,-0.37,-0.12)
	w.scale = Vector3.ONE * 0.82
	return p
