extends RKHouse
## Presentation-only shell of La Casa. The lobby camera is fixed in the front
## garden, so neither room models nor world navigation/physics belong here.
## The playable house remains entirely owned by RKHouse.build(false,...).

func build(_lobby: bool, quality: int) -> void:
	name="LobbyBackdrop"
	is_lobby=true
	render_quality=quality
	set_meta("rk_lightweight_preview",true)
	set_process(false)
	set_physics_process(false)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color(.19,.26,.33)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color(.72,.79,.91)
	env.ambient_light_energy=.65
	env.fog_enabled=true
	env.fog_light_color=Color(.32,.40,.46)
	env.fog_density=.033
	env.fog_sky_affect=.6
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	environment_node=WorldEnvironment.new()
	environment_node.environment=env
	add_child(environment_node)
	lighting=DirectionalLight3D.new()
	lighting.rotation_degrees=Vector3(-29,-42,0)
	lighting.light_color=Color(.85,.89,1)
	lighting.light_energy=.83
	lighting.shadow_enabled=false
	add_child(lighting)

	var wall:=Color(.66,.67,.61)
	var trim:=Color(.31,.37,.34)
	var wood:=Color(.40,.29,.20)
	var dark:=Color(.13,.18,.20)
	var glass_back:=Color(.15,.22,.25)
	# Real front proportions and shared masonry/glazing helpers. The opaque
	# window backing implies rooms without loading any indoor furniture.
	_box(Vector3(0,-.30,0),Vector3(30,.55,28),Color(.25,.36,.26))
	_box(Vector3(0,-.04,9.8),Vector3(3.2,.10,7.6),Color(.53,.53,.48))
	window_wall_x(-HALF_WIDTH,-1,FRONT_Z,-6.6,2.40,1.13,1.42,wall,"sala_preview",1)
	window_wall_x(1,HALF_WIDTH,FRONT_Z,5.9,2.40,1.16,1.42,wall,"cocina_preview",1)
	# Side walls and a short dark backing: no rooms, cells, or closed-room lights.
	for side in [-1,1]:
		var window_x:float=-6.6 if side==-1 else 5.9
		_box(Vector3(side*HALF_WIDTH,1.52,-1.4),Vector3(.40,3.04,14.8),wall)
		_box(Vector3(window_x,1.85,FRONT_Z-.45),Vector3(2.68,1.58,.10),glass_back)
		_box(Vector3(side*5.2,3.76,-1.4),Vector3(11.9,.20,15.5),Color(.24,.30,.32),Vector3(0,0,-side*.17))
		_box(Vector3(side*5.7,.18,FRONT_Z+.23),Vector3(9.4,.29,.07),Color(.38,.40,.36))
		_box(Vector3(side*10.4,3.08,-1.4),Vector3(.4,.2,15.1),trim)
		_box(Vector3(side*13.8,.58,0),Vector3(.18,1.2,26.5),wood)
		_box(Vector3(side*7.665,.58,13.1),Vector3(12.47,1.2,.18),wood)
		# Shutters, planters and warm porch fixtures align with the real facade.
		for x in [window_x-1.45,window_x+1.45]:
			_box(Vector3(x,1.80,FRONT_Z+.21),Vector3(.40,1.55,.09),Color(.24,.39,.38))
		_box(Vector3(side*2.0,.23,7.0),Vector3(.9,.44,.7),wood)
		RKVisuals.shape(self,"sphere",Vector3(side*2.0,.61,7.0),Vector3(.9,.55,.7),Color(.28,.54,.25))
		_box(Vector3(side*2.0,2.49,6.25),Vector3(.31,.48,.13),dark)
		var porch:=RKVisuals.shape(self,"box",Vector3(side*2.0,2.49,6.34),Vector3(.23,.30,.20),Color(1,.86,.59),Vector3.ZERO,.9)
		porch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box(Vector3(0,3.08,FRONT_Z),Vector3(21.2,.20,.40),trim)
	roof_gable(FRONT_Z+.10,wall)
	var door_y:=1.21
	_box(Vector3(0,door_y,FRONT_Z),Vector3(1.91,2.42,.12),Color(.30,.19,.11))
	for y in [.63,1.77]:_box(Vector3(0,y,FRONT_Z+.08),Vector3(1.67,.88,.025),Color(.39,.28,.20))
	for x in [-1.035,1.035]:_box(Vector3(x,1.22,FRONT_Z),Vector3(.10,2.44,.48),trim)
	_box(Vector3(0,2.50,FRONT_Z),Vector3(2.17,.16,.48),trim)
	_box(Vector3(0,2.81,FRONT_Z),Vector3(2,.46,.40),wall)
	_box(Vector3(.73,1.08,FRONT_Z+.14),Vector3(.20,.055,.09),Color(.75,.63,.36))
	_box(Vector3(0,2.83,6.65),Vector3(3.45,.14,1.40),wood)
	for x in [-1.54,1.54]:
		_box(Vector3(x,2.58,6.48),Vector3(.10,.52,.10),wood,Vector3(.55,0,0))
	# Minimal contextual street and neighbouring silhouettes; the full authored
	# neighbourhood is only instantiated when a contract starts.
	_box(Vector3(0,-.15,19.6),Vector3(70,.20,10.0),Color(.18,.21,.23))
	_box(Vector3(0,-.03,14.35),Vector3(70,.10,1.85),Color(.48,.50,.49))
	for side in [-1,1]:
		_box(Vector3(side*21.0,1.55,-.8),Vector3(11,3.1,10.5),Color(.43,.47,.49))
		_box(Vector3(side*21.0,3.34,-.8),Vector3(11.6,.30,11.1),Color(.24,.28,.30))
		_box(Vector3(side*17.4,1.77,4.49),Vector3(1.8,1.14,.08),glass_back)
		_box(Vector3(side*12.0,1.15,2.7),Vector3(.4,2.3,.4),wood)
		RKVisuals.shape(self,"sphere",Vector3(side*12.0,2.75,2.7),Vector3(3,2.6,3),Color(.28,.43,.25))
	for i in 9:
		_box(Vector3(-1.19+i*.30,.66,13.1),Vector3(.075,1.12,.07),dark)
	_box(Vector3(0,.98,13.1),Vector3(2.65,.09,.07),dark)
	_box(Vector3(0,.38,13.1),Vector3(2.65,.65,.071),dark)
	# Warm light on the porch, no shadow maps in this static menu.
	var light:=OmniLight3D.new()
	light.position=Vector3(0,2.45,7.0)
	light.light_color=Color(1,.76,.44)
	light.light_energy=1.2
	light.omni_range=5.8
	light.shadow_enabled=false
	add_child(light)

# Inherited exterior helpers must never allocate physics bodies in the lobby.
func collider(_pos: Vector3,_size: Vector3,_obstacle: bool=true,_rotation_value: Vector3=Vector3.ZERO) -> void:
	pass

func _box(pos: Vector3,dimensions: Vector3,color: Color,rot: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var mesh:=box(pos,dimensions,color,false,false,rot)
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh
