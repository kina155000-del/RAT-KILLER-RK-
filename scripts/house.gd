class_name RKHouse
extends Node3D

var blocked: Array[Rect2] = []
var rng := RandomNumberGenerator.new()
var lighting: DirectionalLight3D
var environment_node: WorldEnvironment

func build(lobby: bool, quality: int) -> void:
	rng.randomize()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.24,0.32,0.36)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.83,0.88,0.90)
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment_node = WorldEnvironment.new()
	environment_node.environment = env
	add_child(environment_node)
	lighting = DirectionalLight3D.new()
	lighting.rotation_degrees = Vector3(-48,-35,0)
	lighting.light_color = Color(1.0,0.91,0.74)
	lighting.light_energy = 1.25
	lighting.shadow_enabled = quality >= 1
	add_child(lighting)
	var wall := Color(0.66,0.67,0.61)
	var interior := Color(0.62,0.65,0.60)
	var trim := Color(0.31,0.37,0.34)
	var wood := Color(0.40,0.29,0.20)
	var concrete := Color(0.44,0.47,0.46)
	box(Vector3(0,-0.3,0),Vector3(30,0.55,28),Color(0.25,0.36,0.26),true,false)
	box(Vector3(0,-0.06,0),Vector3(18,0.12,12),concrete,true,false)
	box(Vector3(0,-0.02,9.8),Vector3(3.2,0.10,7.6),Color(0.53,0.53,0.48),false,false)
	# Room floors, courtyard and boundaries.
	for data in [[Vector3(-4.5,0.015,3),Vector3(8.6,0.03,5.7),Color(0.52,0.39,0.27)],
		[Vector3(4.5,0.015,3),Vector3(8.6,0.03,5.7),Color(0.51,0.57,0.54)],
		[Vector3(-4.5,0.015,-3),Vector3(8.6,0.03,5.7),Color(0.43,0.46,0.39)],
		[Vector3(4.5,0.015,-3),Vector3(8.6,0.03,5.7),Color(0.39,0.40,0.37)]]:
		box(data[0],data[1],data[2],false,false)
	for x in range(-8,9):
		box(Vector3(x,0.035,3),Vector3(0.025,0.008,5.7),Color(0.36,0.29,0.22),false,false)
	for z in range(1,6):
		box(Vector3(4.5,0.036,z),Vector3(8.6,0.008,0.025),Color(0.37,0.43,0.42),false,false)
	for x in [-13.8,13.8]:
		box(Vector3(x,0.58,0),Vector3(0.18,1.2,26.5),wood,true)
	for z in [-13.1,13.1]:
		box(Vector3(0,0.58,z),Vector3(27.8,1.2,0.18),wood,true)
	# Front entry plus back exit. Clear door openings are 2.0 m wide.
	wall_x(-9,-1,6,wall); wall_x(1,9,6,wall)
	wall_x(-9,5,-6,wall); wall_x(7,9,-6,wall)
	wall_z(-6,6,-9,wall); wall_z(-6,6,9,wall)
	wall_z(-6,-3,0,interior); wall_z(-1,2,0,interior); wall_z(4,6,0,interior)
	wall_x(-9,-6,0,interior); wall_x(-4,0,0,interior)
	wall_x(0,3,0,interior); wall_x(5,9,0,interior)
	for x in [-1.05,1.05]:
		box(Vector3(x,1.26,6.0),Vector3(0.12,2.52,0.37),trim,false,false)
	box(Vector3(0,2.58,6),Vector3(2.2,0.20,0.36),trim,false,false)
	for x in [-9.0,9.0]:
		box(Vector3(x,3.08,0),Vector3(0.30,0.2,12.4),trim,false,false)
	for z in [-6.0,6.0]:
		box(Vector3(0,3.08,z),Vector3(18.4,0.20,0.35),trim,false,false)
	# Lobby roof is decorative and game ceiling is flat to avoid costly shadows.
	if lobby:
		box(Vector3(-4.55,3.68,0),Vector3(10.6,0.20,12.7),Color(0.26,0.29,0.29),false,false,Vector3(0,0,0.17))
		box(Vector3(4.55,3.68,0),Vector3(10.6,0.20,12.7),Color(0.26,0.29,0.29),false,false,Vector3(0,0,-0.17))
	else:
		var ceiling := box(Vector3(0,3.25,0),Vector3(18.25,0.14,12.25),Color(0.61,0.64,0.61),false,false)
		ceiling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Exterior detail: shutters, metal door frame, porch lights and planters.
	for x in [-5.6,5.6]:
		box(Vector3(x,1.82,6.17),Vector3(2.7,1.5,0.09),trim,false,false)
		box(Vector3(x,1.82,6.23),Vector3(2.45,1.24,0.055),Color(0.15,0.27,0.34),false,false)
		box(Vector3(x,1.82,6.27),Vector3(0.055,1.24,0.045),Color(0.75,0.78,0.68),false,false)
		box(Vector3(x,1.82,6.28),Vector3(2.45,0.06,0.045),Color(0.75,0.78,0.68),false,false)
	for x in [-2.0,2.0]:
		box(Vector3(x,2.5,6.25),Vector3(0.14,0.3,0.14),Color(1,0.77,0.30),false,false)
		box(Vector3(x,0.23,7.0),Vector3(0.9,0.44,0.7),wood,true)
		RKVisuals.shape(self,"sphere",Vector3(x,0.61,7.0),Vector3(0.9,0.55,0.7),Color(0.28,0.54,0.25))
	# Living room: sofa, low table, TV unit.
	box(Vector3(-7.5,0.38,4.6),Vector3(2.2,0.75,1.05),Color(0.31,0.45,0.44),true)
	box(Vector3(-7.5,0.83,5.03),Vector3(2.2,0.66,0.22),Color(0.36,0.52,0.50),false,false)
	box(Vector3(-5.1,0.36,3.1),Vector3(1.55,0.68,0.85),wood,true)
	box(Vector3(-7.25,0.42,1.05),Vector3(2.0,0.82,0.60),wood,true)
	box(Vector3(-7.25,1.15,1.06),Vector3(1.65,0.85,0.12),Color(0.11,0.18,0.20),false,false)
	# Kitchen counters and appliance.
	box(Vector3(7.7,0.49,4.55),Vector3(1.65,0.98,2.4),Color(0.48,0.47,0.38),true)
	box(Vector3(7.7,1.03,4.55),Vector3(1.75,0.11,2.5),Color(0.19,0.22,0.22),false,false)
	box(Vector3(7.6,0.98,1.1),Vector3(1.2,1.96,0.95),Color(0.72,0.77,0.75),true)
	box(Vector3(3.45,0.38,4.15),Vector3(1.6,0.76,1.25),wood,true)
	# Bedroom: bed, cabinet.
	box(Vector3(-6.7,0.32,-4.15),Vector3(2.35,0.64,2.35),wood,true)
	box(Vector3(-6.7,0.73,-4.15),Vector3(2.23,0.30,2.25),Color(0.60,0.66,0.57),false,false)
	box(Vector3(-6.7,0.9,-4.90),Vector3(1.8,0.21,0.58),Color(0.86,0.83,0.73),false,false)
	box(Vector3(-1.2,0.9,-5.0),Vector3(1.35,1.8,0.90),wood,true)
	# Utility room.
	for p in [Vector3(7.75,0.44,-4.5),Vector3(5.7,0.36,-4.85),Vector3(1.65,0.45,-4.5)]:
		box(p,Vector3(1.12,p.y*2,1.05),Color(0.49,0.35,0.20),true)
		box(p+Vector3(0,p.y+0.02,0),Vector3(1.15,0.08,0.10),Color(0.77,0.66,0.40),false,false)
	for p in [Vector3(-10.9,0.0,2.7),Vector3(11.2,0.0,-4.2),Vector3(-11.2,0.0,-8.0)]:
		RKVisuals.shape(self,"cylinder",p+Vector3(0,1.15,0),Vector3(0.40,2.3,0.40),wood)
		RKVisuals.shape(self,"sphere",p+Vector3(0,2.75,0),Vector3(3,2.6,3),Color(0.28,0.43,0.25))
		box(p+Vector3(0,0.6,0),Vector3(0.55,1.2,0.55),wood,true)
	if not lobby:
		for p in [Vector3(-4.5,2.95,3),Vector3(4.5,2.95,3),Vector3(-4.5,2.95,-3),Vector3(4.5,2.95,-3)]:
			box(p,Vector3(0.68,0.1,0.68),Color(0.96,0.92,0.74),false,false)
			var lamp := OmniLight3D.new()
			lamp.position = p - Vector3(0,0.18,0)
			lamp.light_color = Color(1,0.91,0.72)
			lamp.light_energy = 0.65
			lamp.omni_range = 6.0
			add_child(lamp)

func box(pos: Vector3, size: Vector3, color: Color, collision: bool, obstacle: bool = true, rotation_value: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := RKVisuals.shape(self,"box",pos,size,color,rotation_value)
	if collision:
		var body := StaticBody3D.new()
		body.position = pos
		body.rotation = rotation_value
		body.collision_layer = 1
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = size
		col.shape = s
		body.add_child(col)
		add_child(body)
		if obstacle:
			blocked.append(Rect2(Vector2(pos.x-size.x/2,pos.z-size.z/2),Vector2(size.x,size.z)))
	return m

func wall_x(a: float,b: float,z: float,color: Color) -> void:
	box(Vector3((a+b)/2,1.52,z),Vector3(b-a,3.04,0.23),color,true)

func wall_z(a: float,b: float,x: float,color: Color) -> void:
	box(Vector3(x,1.52,(a+b)/2),Vector3(0.23,3.04,b-a),color,true)

func clear_at(p: Vector3, radius: float = 0.42) -> bool:
	if absf(p.x) > 13.25 or absf(p.z) > 12.50:
		return false
	for r in blocked:
		if r.grow(radius).has_point(Vector2(p.x,p.z)):
			return false
	return true

func spawn_point(away: Vector3, radius: float = 0.5, anywhere: bool = false) -> Vector3:
	for i in 120:
		var p := Vector3(rng.randf_range(-8.5,8.5),0.0,rng.randf_range(-5.5,5.5))
		if anywhere and rng.randf() < 0.25:
			p = Vector3(rng.randf_range(-12.5,12.5),0,rng.randf_range(-12.0,12.0))
		if clear_at(p,radius) and p.distance_to(away) > 3.0:
			return p
	return Vector3(1.5,0,8.5)
