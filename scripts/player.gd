class_name RKPlayer
extends CharacterBody3D

signal health_changed
signal defeated
signal weapon_changed

var camera: Camera3D
var pivot: Node3D
var weapon_model: Node3D
var weapon_id: String
var stats: Dictionary
var hp := 100
var max_hp := 100
var ammo := 0
var cooldown := 0.0
var reloading := 0.0
var pitch := -0.13
var enabled := true
var touch_enabled := false
var blocked_actions: Dictionary = {}
var touch_move := Vector2.ZERO
var touch_fire := false
var move_touch := -1
var look_touch := -1
var move_origin := Vector2.ZERO
var attack_anim := 0.0
var gait := 0.0
var rng := RandomNumberGenerator.new()

static func add_binding(action: StringName, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	if not InputMap.action_has_event(action,event):
		InputMap.action_add_event(action,event)

static func bind_inputs() -> void:
	var keys := {"rk_forward":KEY_W,"rk_back":KEY_S,"rk_left":KEY_A,"rk_right":KEY_D,"rk_attack":KEY_F,"rk_reload":KEY_R,"rk_pause":KEY_ESCAPE,"rk_sprint":KEY_SHIFT}
	for id in keys:
		var e := InputEventKey.new()
		e.physical_keycode = keys[id]
		add_binding(id,e)
	var extras := {"rk_forward":KEY_UP,"rk_back":KEY_DOWN,"rk_left":KEY_LEFT,"rk_right":KEY_RIGHT,"rk_pause":KEY_BACKSPACE,"rk_attack":KEY_ENTER}
	for id in extras:
		var e := InputEventKey.new()
		e.physical_keycode = extras[id]
		add_binding(id,e)
	var m := InputEventMouseButton.new()
	m.button_index = MOUSE_BUTTON_LEFT
	add_binding("rk_mouse_attack",m)
	for pair in [["rk_attack",JOY_AXIS_TRIGGER_RIGHT,1.0],["rk_sprint",JOY_AXIS_TRIGGER_LEFT,1.0]]:
		var e := InputEventJoypadMotion.new()
		e.axis = pair[1]
		e.axis_value = pair[2]
		add_binding(pair[0],e)
	for pair in [["rk_pad_left",JOY_AXIS_LEFT_X,-1.0,0.20],["rk_pad_right",JOY_AXIS_LEFT_X,1.0,0.20],["rk_pad_up",JOY_AXIS_LEFT_Y,-1.0,0.20],["rk_pad_down",JOY_AXIS_LEFT_Y,1.0,0.20],["rk_aim_left",JOY_AXIS_RIGHT_X,-1.0,0.18],["rk_aim_right",JOY_AXIS_RIGHT_X,1.0,0.18],["rk_aim_up",JOY_AXIS_RIGHT_Y,-1.0,0.18],["rk_aim_down",JOY_AXIS_RIGHT_Y,1.0,0.18]]:
		var e := InputEventJoypadMotion.new()
		e.axis = pair[1]
		e.axis_value = pair[2]
		add_binding(pair[0],e)
		InputMap.action_set_deadzone(pair[0],pair[3])
	for pair in [["rk_reload",JOY_BUTTON_X],["rk_pause",JOY_BUTTON_START],["rk_pause",JOY_BUTTON_B],["rk_attack",JOY_BUTTON_RIGHT_SHOULDER],["rk_attack",JOY_BUTTON_A],["rk_forward",JOY_BUTTON_DPAD_UP],["rk_back",JOY_BUTTON_DPAD_DOWN],["rk_left",JOY_BUTTON_DPAD_LEFT],["rk_right",JOY_BUTTON_DPAD_RIGHT],["ui_accept",JOY_BUTTON_A],["ui_cancel",JOY_BUTTON_B],["ui_up",JOY_BUTTON_DPAD_UP],["ui_down",JOY_BUTTON_DPAD_DOWN],["ui_left",JOY_BUTTON_DPAD_LEFT],["ui_right",JOY_BUTTON_DPAD_RIGHT]]:
		var e := InputEventJoypadButton.new()
		e.button_index = pair[1]
		add_binding(pair[0],e)

func block_held_inputs() -> void:
	blocked_actions.clear()
	for action in ["rk_forward","rk_back","rk_left","rk_right","rk_attack","rk_mouse_attack","rk_reload","rk_sprint","rk_pad_left","rk_pad_right","rk_pad_up","rk_pad_down","rk_aim_left","rk_aim_right","rk_aim_up","rk_aim_down"]:
		if Input.is_action_pressed(action):
			blocked_actions[action] = true

func action_strength_ready(action: StringName) -> float:
	if blocked_actions.has(action):
		if not Input.is_action_pressed(action):
			blocked_actions.erase(action)
		return 0.0
	return Input.get_action_strength(action)

func action_ready(action: StringName) -> bool:
	return action_strength_ready(action) > 0.0

func resume_inputs() -> void:
	clear_touch()
	block_held_inputs()
	enabled = true

func clear_touch() -> void:
	touch_move = Vector2.ZERO
	touch_fire = false
	move_touch = -1
	look_touch = -1

func setup() -> void:
	rng.randomize()
	collision_layer = 2
	collision_mask = 1
	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.68
	capsule.radius = 0.30
	col.shape = capsule
	col.position.y = 0.86
	add_child(col)
	pivot = Node3D.new()
	pivot.position.y = 1.56
	add_child(pivot)
	camera = Camera3D.new()
	camera.fov = 80
	camera.near = 0.07
	pivot.add_child(camera)
	camera.current = true
	pivot.rotation.x = pitch
	weapon_id = Profile.equipped_weapon
	stats = RKRules.weapon_stats(weapon_id,Profile.weapons[weapon_id])
	max_hp = RKRules.SUITS[Profile.equipped_suit].health
	hp = max_hp
	ammo = stats.mag
	weapon_model = RKVisuals.weapon(camera,weapon_id)
	weapon_model.scale = Vector3.ONE*0.6
	weapon_model.position = Vector3(0.30,-0.34,-0.38)
	weapon_model.rotation = Vector3(-0.06,-0.10,0)
	var glove := Color(0.13,0.16,0.17)
	RKVisuals.shape(weapon_model,"sphere",Vector3(0.10,-0.12,-0.08),Vector3(0.23,0.25,0.30),glove)
	RKVisuals.shape(weapon_model,"cylinder",Vector3(0.19,-0.23,0.10),Vector3(0.23,0.50,0.23),RKRules.SUITS[Profile.equipped_suit].color,Vector3(-1.0,0,-0.3))

func _unhandled_input(event: InputEvent) -> void:
	if enabled and event is InputEventMouseMotion and not touch_enabled and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative,0.0022*Profile.sensitivity)

# Main routes all gameplay touches, including releases on top of HUD controls.
func handle_touch(event: InputEvent) -> void:
	if not enabled or not touch_enabled:
		return
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if event.position.x < get_viewport().get_visible_rect().size.x * 0.46:
				if move_touch == -1:
					move_touch = event.index
					move_origin = event.position
			elif look_touch == -1:
				look_touch = event.index
		else:
			if event.index == move_touch:
				move_touch = -1
				touch_move = Vector2.ZERO
			if event.index == look_touch:
				look_touch = -1
	elif event is InputEventScreenDrag:
		if event.index == move_touch:
			touch_move = ((event.position-move_origin)/90.0).limit_length(1.0)
		elif event.index == look_touch:
			look(event.relative,0.0035*Profile.sensitivity)

func look(relative: Vector2,scale_factor: float) -> void:
	rotation.y -= relative.x*scale_factor
	pitch = clampf(pitch-relative.y*scale_factor,-1.40,1.35)
	pivot.rotation.x = pitch

func _physics_process(delta: float) -> void:
	if not enabled:
		velocity = Vector3.ZERO
		return
	for action in blocked_actions.keys():
		if not Input.is_action_pressed(action):
			blocked_actions.erase(action)
	var move := Vector2(float(action_ready("rk_right"))-float(action_ready("rk_left")),float(action_ready("rk_back"))-float(action_ready("rk_forward"))).limit_length(1.0)
	var stick := Vector2(action_strength_ready("rk_pad_right")-action_strength_ready("rk_pad_left"),action_strength_ready("rk_pad_down")-action_strength_ready("rk_pad_up"))
	if stick.length() > 0.0:
		move = stick.limit_length(1.0)
	var aim := Vector2(action_strength_ready("rk_aim_right")-action_strength_ready("rk_aim_left"),action_strength_ready("rk_aim_down")-action_strength_ready("rk_aim_up"))
	if aim.length() > 0.0:
		look(aim.limit_length(1.0),delta*2.4*Profile.sensitivity)
	if touch_enabled and touch_move.length() > 0.06:
		move = touch_move
	var pace := 5.0 if action_ready("rk_sprint") else 3.5
	var local := Vector3(move.x,0,move.y)
	var world := transform.basis * local
	velocity.x = world.x * pace
	velocity.z = world.z * pace
	velocity.y = -2.4 if not is_on_floor() else -0.1
	move_and_slide()
	gait += delta * move.length() * 9.0
	cooldown = maxf(0,cooldown-delta)
	attack_anim = maxf(0,attack_anim-delta*4.0)
	if reloading > 0.0:
		reloading -= delta
		if reloading <= 0.0:
			ammo = stats.mag
			weapon_changed.emit()
	elif action_ready("rk_reload") and Input.is_action_just_pressed("rk_reload"):
		reload_weapon()
	var attack_ready := action_ready("rk_attack")
	var mouse_ready := action_ready("rk_mouse_attack")
	if attack_ready or (not touch_enabled and mouse_ready) or (touch_enabled and touch_fire):
		attack()
	var base := Vector3(0.30,-0.34+sin(gait)*0.016*move.length(),-0.38)
	weapon_model.position = base + Vector3(0,-0.16 if reloading>0.0 else 0.0,attack_anim*0.10)
	weapon_model.rotation.x = -0.06 + attack_anim*(-1.35 if stats.type=="melee" else 0.45)

func reload_weapon() -> void:
	if enabled and stats.mag > 0 and ammo < stats.mag and reloading <= 0.0:
		reloading = stats.reload
		weapon_changed.emit()

func damage(amount: int) -> void:
	if not enabled:
		return
	hp = maxi(0,hp-amount)
	health_changed.emit()
	if hp == 0:
		defeated.emit()

func ray(start: Vector3,end: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(start,end,5,[get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q)

func attack() -> void:
	if not enabled or cooldown>0.0 or reloading>0.0:
		return
	if stats.mag > 0:
		if ammo <= 0:
			reload_weapon()
			return
		ammo -= 1
	cooldown = stats.cooldown
	attack_anim = 1.0
	var start := camera.global_position
	var forward := -camera.global_basis.z
	if stats.type == "melee":
		for obj in get_tree().get_nodes_in_group("rats"):
			if not is_instance_valid(obj) or obj.dead:
				continue
			var aim: Vector3 = obj.global_position+Vector3(0,0.23*float(obj.data.size),0)-start
			if aim.length() <= float(stats.range)+0.35 and aim.normalized().dot(forward) > 0.68:
				var hit_data := ray(start,start+aim)
				if hit_data.get("collider") == obj:
					obj.hit(stats.damage)
	else:
		var pellets := 5 if stats.type == "spread" else 1
		for i in pellets:
			var direction := forward
			if i > 0:
				direction = (forward+camera.global_basis.x*rng.randf_range(-0.075,0.075)+camera.global_basis.y*rng.randf_range(-0.075,0.075)).normalized()
			var hit_data := ray(start,start+direction*float(stats.range))
			if hit_data.get("collider") is RKRat:
				hit_data.collider.hit(stats.damage)
	weapon_changed.emit()

func suspend() -> void:
	enabled = false
	velocity = Vector3.ZERO
	clear_touch()
	block_held_inputs()
