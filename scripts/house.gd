class_name RKHouse
extends Node3D

var blocked: Array[Rect2] = []
var rng := RandomNumberGenerator.new()
var lighting: DirectionalLight3D
var environment_node: WorldEnvironment
var room_lights: Dictionary = {}
var switches: Dictionary = {}
var doors: Dictionary = {}
var light_prompt: Button
var current_switch := ""
var pending_light_toggle := false
var resident: RKPlayer
var indoor_blend := 0.0
var is_lobby := false
const LIGHT_ACTION := "rk_light_switch"
const SWITCH_REACH := 2.15
const LAMP_ON := Color(1.0,0.86,0.59)
const LAMP_OFF := Color(0.25,0.26,0.25)

func build(lobby: bool, quality: int) -> void:
	rng.randomize()
	is_lobby=lobby
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.19,0.26,0.33)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.69,0.77,0.91)
	env.ambient_light_energy = 0.48
	# Ordinary distance fog, compatible with GL on mobile/TV. No volumetric fog.
	env.fog_enabled = true
	env.fog_light_color = Color(0.32,0.40,0.46)
	env.fog_density = 0.033
	env.fog_sky_affect = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment_node = WorldEnvironment.new()
	environment_node.environment = env
	add_child(environment_node)
	lighting = DirectionalLight3D.new()
	lighting.rotation_degrees = Vector3(-29,-42,0)
	lighting.light_color = Color(0.85,0.89,1.0)
	lighting.light_energy = 0.83
	lighting.directional_shadow_max_distance = 36.0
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
	box(Vector3(0,0.58,-13.1),Vector3(27.8,1.2,0.18),wood,true)
	# Extraction access: only the already visible gate opening is passable.
	# The curb bay is a bounded player path; rat navigation/spawn bounds remain unchanged.
	for side in [-1,1]:
		box(Vector3(side*7.665,0.58,13.1),Vector3(12.47,1.2,0.18),wood,not lobby,false)
	if lobby:
		collider(Vector3(0,0.58,13.1),Vector3(27.8,1.2,0.18))
	else:
		# Overlap the existing ground, continue under the visible sidewalk and road.
		collider(Vector3(0,-0.20,16.95),Vector3(12.5,0.35,8.50),false)
		for side in [-1,1]:
			collider(Vector3(side*6.15,0.60,17.1),Vector3(0.20,1.20,8.2),false)
		collider(Vector3(0,0.60,21.15),Vector3(12.5,1.2,0.20),false)
		# Prevent stepping sideways off the playable extension by the existing fence.
		for side in [-1,1]:
			collider(Vector3(side*3.80,0.60,13.25),Vector3(4.80,1.20,0.20),false)
	# Front entry plus back exit. Clear door openings are 2.0 m wide.
	window_wall(-9,-1,-5.6,wall); window_wall(1,9,5.6,wall)
	wall_x(-9,5,-6,wall); wall_x(7,9,-6,wall)
	wall_z(-6,6,-9,wall); wall_z(-6,6,9,wall)
	wall_z(-6,-3,0,interior); wall_z(-1,2,0,interior); wall_z(3.8,4.25,0,interior)
	# Transverse vestibule wall: entering the house now requires turning left or right.
	wall_x(-1.35,1.35,4.25,interior)
	wall_x(-9,-6,0,interior); wall_x(-4,0,0,interior)
	wall_x(0,3,0,interior); wall_x(5,9,0,interior)
	add_door("entrada","entrada",Vector3(0,0,6),2.0,0.0,-1.0,false,trim)
	add_door("patio","patio",Vector3(6,0,-6),2.0,0.0,1.0,true,trim)
	add_door("dormitorio","dormitorio",Vector3(-5,0,0),2.0,0.0,1.0,true,trim)
	add_door("servicio","servicio",Vector3(4,0,0),2.0,0.0,1.0,true,trim)
	add_door("trasera","pasillo trasero",Vector3(0,0,-2),2.0,-PI/2,1.0,true,trim)
	add_door("interior","sala y cocina",Vector3(0,0,2.9),1.8,-PI/2,1.0,true,trim)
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
		for dx in [-1.28,1.28]:
			box(Vector3(x+dx,1.82,6.14),Vector3(0.12,1.50,0.24),trim,false,false)
		for y in [1.10,2.54]:
			box(Vector3(x,y,6.14),Vector3(2.65,0.12,0.24),trim,false,false)
		box(Vector3(x,1.82,6.14),Vector3(0.065,1.36,0.24),trim,false,false)
		box(Vector3(x,1.82,6.14),Vector3(2.45,0.055,0.24),trim,false,false)
		var glass := box(Vector3(x,1.82,6.0),Vector3(2.45,1.31,0.035),Color(0.39,0.56,0.66),false,false)
		var glass_mat := StandardMaterial3D.new()
		glass_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		glass_mat.albedo_color=Color(0.47,0.66,0.76,0.22)
		glass_mat.roughness=0.28
		glass.material_override=glass_mat
		glass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x in [-2.0,2.0]:
		box(Vector3(x,0.23,7.0),Vector3(0.9,0.44,0.7),wood,true)
		RKVisuals.shape(self,"sphere",Vector3(x,0.61,7.0),Vector3(0.9,0.55,0.7),Color(0.28,0.54,0.25))
	# Keep the exact original collision/spawn footprints; replace only the meshes.
	collider(Vector3(-7.5,0.38,4.6),Vector3(2.2,0.75,1.05))
	collider(Vector3(-5.1,0.36,3.1),Vector3(1.55,0.68,0.85))
	collider(Vector3(-7.25,0.42,1.05),Vector3(2.0,0.82,0.60))
	collider(Vector3(7.7,0.49,4.55),Vector3(1.65,0.98,2.4))
	collider(Vector3(7.6,0.98,1.1),Vector3(1.2,1.96,0.95))
	collider(Vector3(3.45,0.38,4.15),Vector3(1.6,0.76,1.25))
	collider(Vector3(-6.7,0.32,-4.15),Vector3(2.35,0.64,2.35))
	collider(Vector3(-1.2,0.9,-5.0),Vector3(1.35,1.8,0.90))
	for p in [Vector3(7.75,0.44,-4.5),Vector3(5.7,0.36,-4.85),Vector3(1.65,0.45,-4.5)]:
		collider(p,Vector3(1.12,p.y*2,1.05))
	var decor := RKHouseDecor.new(self,quality)
	decor.house_trim()
	decor.street()
	decor.living()
	decor.kitchen()
	decor.bedroom()
	decor.utility()
	decor.finish()
	for p in [Vector3(-10.9,0.0,2.7),Vector3(11.2,0.0,-4.2),Vector3(-11.2,0.0,-8.0)]:
		RKVisuals.shape(self,"cylinder",p+Vector3(0,1.15,0),Vector3(0.40,2.3,0.40),wood)
		RKVisuals.shape(self,"sphere",p+Vector3(0,2.75,0),Vector3(3,2.6,3),Color(0.28,0.43,0.25))
		box(p+Vector3(0,0.6,0),Vector3(0.55,1.2,0.55),wood,true)
	# Each independent circuit has a physical switch and emissive fixture.
	add_room_light("sala","Sala",Vector3(-4.5,2.98,3),Vector3(-1.8,1.35,5.84),Vector3(0,0,-1))
	add_room_light("cocina","Cocina",Vector3(4.5,2.98,3),Vector3(1.8,1.35,5.84),Vector3(0,0,-1))
	add_room_light("dormitorio","Dormitorio",Vector3(-4.5,2.98,-3),Vector3(-3.65,1.35,-0.16),Vector3(0,0,-1))
	add_room_light("servicio","Servicio",Vector3(4.5,2.98,-3),Vector3(2.65,1.35,-0.16),Vector3(0,0,-1))
	add_porch_light()
	if not lobby:
		create_light_prompt()
		bind_light_input()
	else:
		set_physics_process(false)
		set_process(false)

func add_door(id: String,title: String,center: Vector3,width: float,yaw: float,swing: float,opened: bool,trim: Color) -> void:
	var frame_basis:=Basis(Vector3.UP,yaw)
	for side in [-1,1]:
		box(center+frame_basis*Vector3(side*(width/2+0.035),1.22,0),Vector3(0.10,2.44,0.34),trim,false,false,Vector3(0,yaw,0))
	box(center+Vector3(0,2.50,0),Vector3(width+0.17,0.16,0.34),trim,false,false,Vector3(0,yaw,0))
	box(center+Vector3(0,2.81,0),Vector3(width,0.46,0.23),Color(0.62,0.65,0.60),false,false,Vector3(0,yaw,0))
	var door:=RKDoor.new()
	add_child(door)
	door.setup(id,title,center,width,yaw,swing,opened)
	doors[id]=door

func box(pos: Vector3, size: Vector3, color: Color, collision: bool, obstacle: bool = true, rotation_value: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := RKVisuals.shape(self,"box",pos,size,color,rotation_value)
	if collision:
		collider(pos,size,obstacle,rotation_value)
	return m

func collider(pos: Vector3,size: Vector3,obstacle: bool=true,rotation_value: Vector3=Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	body.position=pos
	body.rotation=rotation_value
	body.collision_layer=1
	body.collision_mask=0
	var col := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size=size
	col.shape=s
	body.add_child(col)
	add_child(body)
	if obstacle:
		blocked.append(Rect2(Vector2(pos.x-size.x/2,pos.z-size.z/2),Vector2(size.x,size.z)))

func window_wall(a: float,b: float,x: float,color: Color) -> void:
	# The glass is visually translucent but retains the original collision wall.
	collider(Vector3((a+b)/2,1.52,6),Vector3(b-a,3.04,0.23))
	var left := x-1.29
	var right := x+1.29
	box(Vector3((a+left)/2,1.52,6),Vector3(left-a,3.04,0.23),color,false,false)
	box(Vector3((right+b)/2,1.52,6),Vector3(b-right,3.04,0.23),color,false,false)
	box(Vector3(x,0.55,6),Vector3(2.58,1.10,0.23),color,false,false)
	box(Vector3(x,2.79,6),Vector3(2.58,0.50,0.23),color,false,false)

func add_room_light(id: String,title: String,fixture: Vector3,switch_pos: Vector3,normal: Vector3) -> void:
	var base := box(fixture+Vector3(0,0.08,0),Vector3(0.83,0.13,0.83),Color(0.25,0.29,0.29),false,false)
	base.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := box(fixture,Vector3(0.70,0.14,0.70),LAMP_ON,false,false)
	glow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lamp := OmniLight3D.new()
	lamp.name="Luz_"+id
	lamp.position=fixture-Vector3(0,0.20,0)
	lamp.light_color=Color(1,0.85,0.64)
	lamp.light_energy=1.90
	lamp.omni_range=6.2
	lamp.omni_attenuation=0.8
	lamp.shadow_enabled=false
	add_child(lamp)
	room_lights[id]={"lights":[lamp],"fixtures":[glow],"on":true,"title":title}
	add_switch(id,switch_pos,normal)
	set_room_light(id,true)

func add_porch_light() -> void:
	var glows: Array[MeshInstance3D]=[]
	var lamps: Array[OmniLight3D]=[]
	for x in [-2.0,2.0]:
		var p := Vector3(x,2.49,6.25)
		box(p+Vector3(0,0,-0.07),Vector3(0.31,0.48,0.13),Color(0.12,0.16,0.17),false,false)
		box(p+Vector3(0,0.22,0.04),Vector3(0.37,0.10,0.28),Color(0.12,0.16,0.17),false,false)
		var glow := box(p+Vector3(0,0,0.05),Vector3(0.23,0.30,0.20),LAMP_ON,false,false)
		glow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glows.append(glow)
		var light := OmniLight3D.new()
		light.name="Luz_porche"
		light.position=p+Vector3(0,-0.09,0.35)
		light.light_color=Color(1,0.76,0.44)
		light.light_energy=1.4
		light.omni_range=5.8
		light.shadow_enabled=false
		add_child(light)
		lamps.append(light)
	room_lights["porche"]={"lights":lamps,"fixtures":glows,"on":true,"title":"Porche"}
	add_switch("porche",Vector3(-1.44,1.35,6.16),Vector3(0,0,1))
	set_room_light("porche",true)

func add_switch(id: String,pos: Vector3,normal: Vector3) -> void:
	var plate := box(pos,Vector3(0.18,0.26,0.065),Color(0.81,0.80,0.73),false,false)
	plate.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rocker := box(pos+normal*0.044,Vector3(0.08,0.13,0.048),Color(0.22,0.27,0.25),false,false)
	rocker.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dot := box(pos+normal*0.075+Vector3(0,0.09,0),Vector3(0.028,0.028,0.018),Color(0.43,0.85,0.57),false,false)
	dot.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	switches[id]={"pos":pos,"normal":normal,"rocker":rocker,"dot":dot}

func set_room_light(id: String,on: bool) -> bool:
	if not room_lights.has(id):
		return false
	var data: Dictionary=room_lights[id]
	data.on=on
	for lamp in data.lights:
		lamp.visible=on
	for mesh in data.fixtures:
		mesh.material_override=RKVisuals.material(LAMP_ON if on else LAMP_OFF,0.55,1.1 if on else 0.0)
	var sw: Dictionary=switches[id]
	sw.rocker.rotation.x=0.22*sw.normal.z if on else -0.22*sw.normal.z
	sw.dot.material_override=RKVisuals.material(Color(0.36,0.79,0.48) if on else Color(0.16,0.20,0.19),0.8,0.7 if on else 0.0)
	return true

func bind_light_input() -> void:
	if InputMap.has_action(LIGHT_ACTION):
		return
	InputMap.add_action(LIGHT_ACTION)
	var key := InputEventKey.new()
	key.physical_keycode=KEY_E
	InputMap.action_add_event(LIGHT_ACTION,key)
	var pad := InputEventJoypadButton.new()
	pad.button_index=JOY_BUTTON_Y
	InputMap.action_add_event(LIGHT_ACTION,pad)

func create_light_prompt() -> void:
	var ui := CanvasLayer.new()
	ui.name="InteraccionLuces"
	ui.layer=3
	add_child(ui)
	var holder := Control.new()
	ui.add_child(holder)
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter=Control.MOUSE_FILTER_IGNORE
	light_prompt=Button.new()
	holder.add_child(light_prompt)
	light_prompt.anchor_left=0.5
	light_prompt.anchor_right=0.5
	light_prompt.anchor_top=0.61
	light_prompt.anchor_bottom=0.61
	light_prompt.offset_left=-165
	light_prompt.offset_right=165
	light_prompt.offset_top=0
	light_prompt.offset_bottom=50
	light_prompt.focus_mode=Control.FOCUS_NONE
	light_prompt.add_theme_font_size_override("font_size",19)
	var style := StyleBoxFlat.new()
	style.bg_color=Color(0.04,0.06,0.075,0.93)
	style.border_color=Color(0.84,0.69,0.34)
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	for kind in ["normal","hover","pressed","disabled"]:
		light_prompt.add_theme_stylebox_override(kind,style)
	light_prompt.pressed.connect(request_light_toggle)
	light_prompt.hide()

func find_resident() -> RKPlayer:
	if is_instance_valid(resident):
		return resident
	for n in get_parent().get_children():
		if n is RKPlayer:
			resident=n
			break
	return resident

func nearby_switch(camera: Camera3D) -> String:
	if not is_instance_valid(camera):
		return ""
	var start := camera.global_position
	var forward := -camera.global_basis.z
	var chosen := ""
	var best := -1.0
	for id in switches:
		var data: Dictionary=switches[id]
		var point: Vector3=to_global(data.pos+data.normal*0.08)
		var diff := point-start
		if diff.length()>SWITCH_REACH or diff.length()<0.07:
			continue
		# Approach the face of this specific switch; walls are never toggled through.
		if (start-point).dot(global_basis*data.normal)<0.05:
			continue
		var score := diff.normalized().dot(forward)
		if score<0.80 or score<=best:
			continue
		var query := PhysicsRayQueryParameters3D.create(start,point,1)
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			continue
		best=score
		chosen=id
	return chosen

func nearby_interactable(camera: Camera3D) -> String:
	if not is_instance_valid(camera):
		return ""
	var start:=camera.global_position
	var query:=PhysicsRayQueryParameters3D.create(start,start-camera.global_basis.z*SWITCH_REACH,1)
	var hit:=get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit.collider is RKDoor:
		return "door:"+hit.collider.door_id
	return nearby_switch(camera)

func accepts_light_touch(at: Vector2) -> bool:
	return is_instance_valid(light_prompt) and light_prompt.visible and is_instance_valid(resident) and resident.touch_enabled and light_prompt.get_global_rect().has_point(at)

func request_light_toggle() -> void:
	if can_process() and is_instance_valid(resident) and resident.enabled:
		pending_light_toggle=true

func toggle_nearby_light() -> void:
	var p := find_resident()
	if not is_instance_valid(p) or not p.enabled or not can_process():
		return
	var id := nearby_interactable(p.camera)
	if id.begins_with("door:"):
		var door: RKDoor=doors[id.trim_prefix("door:")]
		door.toggle()
		update_light_prompt(id)
	elif id!="":
		set_room_light(id,not room_lights[id].on)
		update_light_prompt(id)

func update_light_prompt(id: String) -> void:
	current_switch=id
	if id=="":
		light_prompt.hide()
		return
	var touch := is_instance_valid(resident) and resident.touch_enabled
	var control := "Toca" if touch else ("Y" if not Input.get_connected_joypads().is_empty() else "E")
	if id.begins_with("door:"):
		var door: RKDoor=doors[id.trim_prefix("door:")]
		light_prompt.text="%s · %s puerta de %s" % [control,"Cerrar" if door.target_open else "Abrir",door.title]
	else:
		var data: Dictionary=room_lights[id]
		light_prompt.text="%s · %s luz de %s" % [control,"Apagar" if data.on else "Prender",data.title.to_lower()]
	light_prompt.mouse_filter=Control.MOUSE_FILTER_STOP if touch else Control.MOUSE_FILTER_IGNORE
	light_prompt.show()

func _physics_process(delta: float) -> void:
	if is_lobby:
		return
	for door in doors.values():
		door.update_motion(delta)
	var p := find_resident()
	if not is_instance_valid(p) or not p.enabled:
		update_light_prompt("")
		return
	update_light_prompt(nearby_interactable(p.camera))
	if pending_light_toggle or (not has_meta("mission_interaction_managed") and Input.is_action_just_pressed(LIGHT_ACTION)):
		pending_light_toggle=false
		toggle_nearby_light()

func _process(delta: float) -> void:
	if is_lobby or not is_instance_valid(resident):
		return
	var p := resident.position
	var indoors := absf(p.x)<8.87 and absf(p.z)<5.87
	indoor_blend=move_toward(indoor_blend,1.0 if indoors else 0.0,delta*2.2)
	var env := environment_node.environment
	# Soft twilight outdoors; dimmer interiors, without global fog in a small room.
	env.fog_density=lerpf(0.033,0.006,indoor_blend)
	env.ambient_light_energy=lerpf(0.48,0.21,indoor_blend)
	lighting.light_energy=lerpf(0.83,0.24,indoor_blend)

func _notification(what: int) -> void:
	if what==NOTIFICATION_DISABLED:
		pending_light_toggle=false
		if is_instance_valid(light_prompt):
			light_prompt.hide()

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
	for door in doors.values():
		if door.blocks_point(p,radius):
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
