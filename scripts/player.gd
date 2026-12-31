class_name RKPlayer
extends CharacterBody3D

signal health_changed
signal defeated
signal weapon_changed
signal trap_requested
signal trap_cycle_requested

var camera: Camera3D
var pivot: Node3D
var body_collision: CollisionShape3D
const STANDING_HEIGHT:=1.68
const CROUCH_HEIGHT:=1.05
const BODY_RADIUS:=0.30
const FOOT_CLEARANCE:=0.02
const STANDING_EYE:=1.56
const CROUCH_EYE:=0.94
const POSTURE_SPEED:=2.9
var crouch_requested:=false
var crouch_height:=STANDING_HEIGHT
var stand_clearance: CapsuleShape3D
var weapon_model: Node3D
var view_home := Vector3(0.30,-0.34,-0.38)
var view_rotation := Vector3(-0.06,-0.10,0.0)
var view_profile: Dictionary = {}
static var pulse_audio: AudioStreamWAV
# Camera-space poses are fictional game animation, independent of attack damage.
const VIEW_PROFILES = {
	"broom":{"home":Vector3(0.31,-0.40,-0.46),"scale":0.58,"duration":0.46,"pitch":-0.84,"yaw":-0.42,"roll":-0.19,"kick":0.07,"reload_drop":0.0,"support":Vector3(0,-0.025,-0.52)},
	"bat":{"home":Vector3(0.32,-0.35,-0.43),"scale":0.61,"duration":0.33,"pitch":-0.54,"yaw":-0.76,"roll":-0.32,"kick":0.04,"reload_drop":0.0},
	"pistol":{"home":Vector3(0.30,-0.34,-0.38),"scale":0.60,"duration":0.22,"pitch":0.34,"yaw":0.025,"roll":0.025,"kick":0.085,"reload_drop":0.16},
	"hammer":{"home":Vector3(0.30,-0.43,-0.50),"scale":0.58,"duration":0.60,"pitch":-1.06,"yaw":-0.24,"roll":0.14,"kick":0.06,"reload_drop":0.0,"support":Vector3(0,-0.025,-0.38)},
	"shotgun":{"home":Vector3(0.27,-0.39,-0.47),"scale":0.57,"duration":0.43,"pitch":0.48,"yaw":0.03,"roll":0.055,"kick":0.14,"reload_drop":0.22,"support":Vector3(0,-0.03,-0.65)},
	"carbine":{"home":Vector3(0.25,-0.36,-0.45),"scale":0.58,"duration":0.17,"pitch":0.21,"yaw":0.015,"roll":0.015,"kick":0.055,"reload_drop":0.20,"support":Vector3(0,-0.03,-0.53)},
	"precision":{"home":Vector3(0.24,-0.38,-0.50),"scale":0.54,"duration":0.53,"pitch":0.54,"yaw":0.025,"roll":0.02,"kick":0.16,"reload_drop":0.24,"support":Vector3(0,-0.03,-0.70)},
	"pulse_launcher":{"home":Vector3(0.23,-0.41,-0.49),"scale":0.54,"duration":0.58,"pitch":0.23,"yaw":-0.04,"roll":0.08,"kick":0.12,"reload_drop":0.25,"support":Vector3(0,-0.05,-0.48)}
}
var cargo_speed_factor:=1.0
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
# A short input press may begin and end between two physics ticks.
# Store at most one pending press; the existing cooldown/ammunition rules still apply.
const ATTACK_ACTIONS = ["rk_attack","rk_attack_enter","rk_attack_pad_a","rk_attack_pad_rb","rk_attack_trigger","rk_mouse_attack"]
var pending_attack := 0.0
var fire_input_armed := false
var attack_anim := 0.0
var gait := 0.0
var combat_enabled:=true
var visual_floor_layer:=1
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
	var extras := {"rk_forward":KEY_UP,"rk_back":KEY_DOWN,"rk_left":KEY_LEFT,"rk_right":KEY_RIGHT,"rk_pause":KEY_BACKSPACE,"rk_attack_enter":KEY_ENTER}
	for id in extras:
		var e := InputEventKey.new()
		e.physical_keycode = extras[id]
		add_binding(id,e)
	var m := InputEventMouseButton.new()
	m.button_index = MOUSE_BUTTON_LEFT
	add_binding("rk_mouse_attack",m)
	for pair in [["rk_attack_trigger",JOY_AXIS_TRIGGER_RIGHT,1.0],["rk_sprint",JOY_AXIS_TRIGGER_LEFT,1.0]]:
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
	for pair in [["rk_trap",KEY_G],["rk_trap_next",KEY_Q],["rk_drop_bag",KEY_T],["rk_throw_bag",KEY_V],["rk_crouch",KEY_C],["rk_crouch",KEY_CTRL]]:
		var e := InputEventKey.new()
		e.physical_keycode = pair[1]
		add_binding(pair[0],e)
	for pair in [["rk_trap",JOY_BUTTON_LEFT_SHOULDER],["rk_trap_next",JOY_BUTTON_BACK],["rk_bag_pad",JOY_BUTTON_LEFT_STICK],["rk_crouch",JOY_BUTTON_RIGHT_STICK],["rk_reload",JOY_BUTTON_X],["rk_pause",JOY_BUTTON_START],["rk_pause",JOY_BUTTON_B],["rk_attack_pad_rb",JOY_BUTTON_RIGHT_SHOULDER],["rk_attack_pad_a",JOY_BUTTON_A],["rk_forward",JOY_BUTTON_DPAD_UP],["rk_back",JOY_BUTTON_DPAD_DOWN],["rk_left",JOY_BUTTON_DPAD_LEFT],["rk_right",JOY_BUTTON_DPAD_RIGHT],["ui_accept",JOY_BUTTON_A],["ui_cancel",JOY_BUTTON_B],["ui_up",JOY_BUTTON_DPAD_UP],["ui_down",JOY_BUTTON_DPAD_DOWN],["ui_left",JOY_BUTTON_DPAD_LEFT],["ui_right",JOY_BUTTON_DPAD_RIGHT]]:
		var e := InputEventJoypadButton.new()
		e.button_index = pair[1]
		add_binding(pair[0],e)

func block_held_inputs() -> void:
	blocked_actions.clear()
	for action in ["rk_forward","rk_back","rk_left","rk_right","rk_reload","rk_sprint","rk_trap","rk_trap_next","rk_crouch","rk_drop_bag","rk_throw_bag","rk_bag_pad","rk_pad_left","rk_pad_right","rk_pad_up","rk_pad_down","rk_aim_left","rk_aim_right","rk_aim_up","rk_aim_down"] + ATTACK_ACTIONS:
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
	# Leave one physics tick for buffered pre-menu input to drain.
	fire_input_armed = false
	pending_attack = 0.0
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
	floor_snap_length=.28
	body_collision=CollisionShape3D.new()
	body_collision.name="PlayerCapsule"
	var capsule := CapsuleShape3D.new()
	capsule.height=STANDING_HEIGHT
	capsule.radius=BODY_RADIUS
	body_collision.shape=capsule
	body_collision.position.y=STANDING_HEIGHT*0.5+FOOT_CLEARANCE
	add_child(body_collision)
	# Use a distinct query shape so checking clearance never expands the live body.
	stand_clearance=CapsuleShape3D.new()
	stand_clearance.radius=BODY_RADIUS
	stand_clearance.height=STANDING_HEIGHT
	pivot = Node3D.new()
	pivot.position.y=STANDING_EYE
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
	view_profile=VIEW_PROFILES.get(weapon_id,VIEW_PROFILES.broom)
	view_home=view_profile.home
	weapon_model.scale=Vector3.ONE*float(view_profile.scale)
	weapon_model.position=view_home
	weapon_model.rotation=view_rotation
	# Keep hands locked to authored glTF grip markers. Fallbacks are only used
	# for legacy assets, and are local to the fictional viewmodel.
	var primary:=grip_position("GripPrimary",Vector3.ZERO)
	add_gloved_arm(primary,primary+Vector3(0.26,-0.44,0.35),"Primary")
	if view_profile.has("support"):
		var support:=grip_position("GripSupport",view_profile.support)
		add_gloved_arm(support,support+Vector3(-0.38,-0.46,0.31),"Support")

func grip_position(marker_name: String, fallback: Vector3) -> Vector3:
	var marker:=weapon_model.find_child(marker_name,true,false) as Node3D
	return weapon_model.to_local(marker.global_position) if is_instance_valid(marker) else fallback

func add_gloved_arm(grip: Vector3, elbow: Vector3, label: String) -> void:
	var glove:=Color(0.12,0.15,0.15)
	var cloth: Color=RKRules.SUITS[Profile.equipped_suit].color
	var wrist:=grip.lerp(elbow,0.25)
	var hand:=RKVisuals.shape(weapon_model,"sphere",grip,Vector3(0.17,0.18,0.23),glove)
	hand.name="ViewGrip"+label
	hand.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A soft wrist cuff and tapered arm volume make the grip read as one piece.
	var cuff:=RKVisuals.shape(weapon_model,"sphere",wrist,Vector3(0.15,0.15,0.18),glove)
	cuff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var direction:=elbow-wrist
	var sleeve:=RKVisuals.shape(weapon_model,"cylinder",(elbow+wrist)*0.5,Vector3.ONE,cloth)
	sleeve.basis=Basis(Quaternion(Vector3.UP,direction.normalized()))*Basis.from_scale(Vector3(0.19,direction.length()*0.5,0.19))
	sleeve.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func queue_attack() -> void:
	if enabled and combat_enabled and fire_input_armed and reloading <= 0.0:
		pending_attack = 0.10

func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if not event.is_echo() and event.is_action_pressed("rk_crouch"):
		if not blocked_actions.has("rk_crouch"):
			toggle_crouch()
		get_viewport().set_input_as_handled()
		return
	# Capture aim before GUI panels can eat mouse motion in gameplay.
	if event is InputEventMouseMotion and not touch_enabled and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative,0.0022*Profile.sensitivity)
		get_viewport().set_input_as_handled()
	elif not event.is_echo() and not (event is InputEventMouseButton and (touch_enabled or event.device == InputEvent.DEVICE_ID_EMULATION)):
		for action in ATTACK_ACTIONS:
			if not blocked_actions.has(action) and event.is_action_pressed(action):
				queue_attack()
				break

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

func toggle_crouch() -> void:
	if enabled:crouch_requested=not crouch_requested

func is_crouching() -> bool:
	return crouch_height<STANDING_HEIGHT-0.005

func can_stand() -> bool:
	if not is_instance_valid(body_collision) or not is_inside_tree():return false
	# Check only the extension above the current capsule. The currently occupied
	# shape remains collision-tested while moving. Avoid treating the floor or
	# walls touching the unchanged lower body as an overhead obstruction.
	var extension:=STANDING_HEIGHT-crouch_height
	if extension<=0.005:return true
	stand_clearance.height=2.0*BODY_RADIUS+extension
	var center_y:=FOOT_CLEARANCE+crouch_height-BODY_RADIUS+extension*0.5
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=stand_clearance
	query.transform=Transform3D(Basis.IDENTITY,global_position+Vector3(0,center_y,0))
	query.collision_mask=collision_mask
	query.exclude=[get_rid()]
	query.collide_with_areas=false
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func update_posture(delta: float) -> void:
	var target:=CROUCH_HEIGHT if crouch_requested else STANDING_HEIGHT
	if not crouch_requested and is_crouching() and not can_stand():
		target=CROUCH_HEIGHT
	var next_height:=move_toward(crouch_height,target,POSTURE_SPEED*delta)
	if is_equal_approx(next_height,crouch_height):return
	crouch_height=next_height
	var capsule:=body_collision.shape as CapsuleShape3D
	capsule.height=crouch_height
	body_collision.position.y=crouch_height*0.5+FOOT_CLEARANCE
	var amount:=inverse_lerp(CROUCH_HEIGHT,STANDING_HEIGHT,crouch_height)
	pivot.position.y=lerpf(CROUCH_EYE,STANDING_EYE,amount)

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
	update_posture(delta)
	var pace := 2.15 if crouch_requested or is_crouching() else (5.0 if action_ready("rk_sprint") else 3.5)
	pace*=float(Profile.equipment_value("mobility"))*cargo_speed_factor
	var local := Vector3(move.x,0,move.y)
	var world := transform.basis * local
	velocity.x = world.x * pace
	velocity.z = world.z * pace
	velocity.y = -2.4 if not is_on_floor() else -0.1
	move_and_slide()
	var desired_layer:=2 if global_position.y < -1.60 else 1
	if desired_layer!=visual_floor_layer:
		visual_floor_layer=desired_layer
		for node in camera.find_children("*","VisualInstance3D",true,false):node.layers=desired_layer
	var real_move := Vector2(get_real_velocity().x,get_real_velocity().z)
	var movement_amount := clampf(real_move.length()/pace,0.0,1.0)
	gait += delta * movement_amount * 9.0
	cooldown = maxf(0,cooldown-delta)
	attack_anim = maxf(0,attack_anim-delta/maxf(0.10,minf(float(view_profile.duration),float(stats.cooldown)*0.90)))
	if reloading > 0.0:
		reloading -= delta
		if reloading <= 0.0:
			ammo = stats.mag
			weapon_changed.emit()
	elif action_ready("rk_reload") and Input.is_action_just_pressed("rk_reload"):
		reload_weapon()
	if action_ready("rk_trap") and Input.is_action_just_pressed("rk_trap"):
		trap_requested.emit()
	if action_ready("rk_trap_next") and Input.is_action_just_pressed("rk_trap_next"):
		trap_cycle_requested.emit()
	var fire_held := touch_enabled and touch_fire
	if not fire_input_armed:
		# An OS/input-buffer pair may have arrived after the screen changed.
		# Never let that old confirmation or press fire on the first tick.
		fire_input_armed = true
		pending_attack = 0.0
		for action in ATTACK_ACTIONS:
			if Input.is_action_pressed(action):
				blocked_actions[action] = true
		fire_held = false
	for action in ATTACK_ACTIONS:
		# Physical mouse input is not gameplay fire when using the touch HUD.
		var pressed := action_ready(action)
		if action != "rk_mouse_attack" or not touch_enabled:
			fire_held = fire_held or pressed
	if (fire_held or pending_attack > 0.0) and cooldown <= 0.0 and reloading <= 0.0:
		attack()
		pending_attack = 0.0
	else:
		pending_attack = maxf(0.0,pending_attack-delta)
	# The weapon is a visual layer only; aiming and hits remain tied to the
	# camera centre. Keep the viewmodel steadier during moving attacks.
	var firing := fire_held or attack_anim > 0.0
	var bob_amp := 0.008 if firing else 0.016
	var base := view_home+Vector3(sin(gait*0.5)*0.008*movement_amount,sin(gait)*bob_amp*movement_amount,0)
	var reload_curve:=sin(PI*clampf(reloading/maxf(0.01,float(stats.reload)),0.0,1.0)) if reloading>0.0 else 0.0
	var motion:=sin(attack_anim*PI*0.5) if stats.type=="melee" else attack_anim*attack_anim
	var target := base+Vector3(0,-reload_curve*float(view_profile.reload_drop),motion*float(view_profile.kick))
	var pose := view_rotation+Vector3(motion*float(view_profile.pitch)-reload_curve*0.32,motion*float(view_profile.yaw),motion*float(view_profile.roll)-move.x*0.025*movement_amount+reload_curve*0.10)
	var smoothing := 1.0-exp(-delta*27.0)
	weapon_model.position = weapon_model.position.lerp(target,smoothing)
	weapon_model.rotation = weapon_model.rotation.lerp(pose,smoothing)

func reload_weapon() -> void:
	if enabled and combat_enabled and stats.mag > 0 and ammo < stats.mag and reloading <= 0.0:
		reloading = stats.reload
		weapon_changed.emit()

func damage(amount: int) -> void:
	if not enabled or not combat_enabled:
		return
	hp = maxi(0,hp-amount)
	health_changed.emit()
	if hp == 0:
		defeated.emit()

func ray(start: Vector3,end: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(start,end,5,[get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q)

func attack() -> void:
	if not enabled or not combat_enabled:return
	if not enabled or cooldown>0.0 or reloading>0.0:
		return
	if stats.mag > 0:
		if ammo <= 0:
			reload_weapon()
			return
		ammo -= 1
	cooldown = stats.cooldown
	attack_anim = 1.0
	# Scoped game-world alarm, emitted only for a real, accepted attack.
	var noise_radius:=3.6 if stats.type=="melee" else (11.0 if stats.type=="pulse" else 9.5)
	set_meta("rk_rat_noise",{"position":global_position,"radius":noise_radius,"frame":Engine.get_physics_frames()})
	var start := camera.global_position
	var forward := -camera.global_basis.z
	if stats.type == "melee":
		# Select one focused primary; secondary broom hits must be clustered.
		var candidates: Array[Dictionary]=[]
		for obj in get_tree().get_nodes_in_group("rats"):
			if not is_instance_valid(obj) or obj.dead:
				continue
			var aim: Vector3 = obj.global_position+Vector3(0,0.23*float(obj.data.size),0)-start
			if aim.length() <= float(stats.range)+0.35 and aim.normalized().dot(forward) > float(stats.get("arc_cos",0.68)):
				var hit_data := ray(start,start+aim)
				if hit_data.get("collider") == obj:
					if not stats.has("max_targets"):
						obj.hit(stats.damage,weapon_id,hit_data.position,aim.normalized())
					else:
						candidates.append({"target":obj,"distance":aim.length_squared(),"angle":aim.normalized().dot(forward),"point":hit_data.position,"direction":aim.normalized()})
		var clustered: bool=stats.has("cluster_radius")
		candidates.sort_custom(func(a: Dictionary,b: Dictionary): return a.angle>b.angle if clustered and absf(a.angle-b.angle)>.005 else a.distance<b.distance)
		var primary: Vector3=candidates[0].target.global_position if not candidates.is_empty() else Vector3.ZERO
		var hits:=0
		for candidate in candidates:
			if hits>=int(stats.get("max_targets",0)):break
			var obj: RKRat=candidate.target
			if is_instance_valid(obj) and not obj.dead:
				if clustered and obj.global_position.distance_to(primary)>float(stats.cluster_radius):continue
				obj.hit(mini(obj.hp,int(stats.damage)),weapon_id,candidate.point,candidate.direction)
				hits+=1
	elif stats.type == "pulse":
		emit_virtual_pulse(start,forward)
	else:
		# Existing pistol and original five virtual shotgun strikes retain
		# the exact previous hit selection and damage values.
		var pellets := 5 if stats.type == "spread" else 1
		for i in pellets:
			var direction := forward
			if i > 0:
				direction = (forward+camera.global_basis.x*rng.randf_range(-0.075,0.075)+camera.global_basis.y*rng.randf_range(-0.075,0.075)).normalized()
			var hit_data := ray(start,start+direction*float(stats.range))
			if hit_data.get("collider") is RKRat:
				hit_data.collider.hit(stats.damage,weapon_id,hit_data.position,direction)
	weapon_changed.emit()

# A bounded, fictional energy pulse. No physical projectile or real explosive
# model: one virtual collision point, visible targets, and a fixed game cap.
func emit_virtual_pulse(start: Vector3, forward: Vector3) -> void:
	var contact:=ray(start,start+forward*float(stats.range))
	var point: Vector3=contact.get("position",start+forward*float(stats.range))
	var source:=point-forward*0.025
	var direct: Variant=contact.get("collider")
	var radius: float=stats.area_radius
	var targets: Array[Dictionary]=[]
	for obj in get_tree().get_nodes_in_group("rats"):
		if not is_instance_valid(obj) or obj.dead:
			continue
		var center: Vector3=obj.global_position+Vector3(0,0.23*float(obj.data.size),0)
		var d2:=center.distance_squared_to(point)
		if obj!=direct and d2>radius*radius:
			continue
		# The pulse spreads around other virtual rats, but never through
		# solid level geometry. The authored radius and target cap still apply.
		var occlusion:=PhysicsRayQueryParameters3D.create(source,center,1,[get_rid()])
		var blocked:=not get_world_3d().direct_space_state.intersect_ray(occlusion).is_empty()
		if obj==direct or not blocked:
			targets.append({"target":obj,"distance":-1.0 if obj==direct else d2})
	targets.sort_custom(func(a: Dictionary,b: Dictionary): return a.distance<b.distance)
	for i in mini(targets.size(),int(stats.max_targets)):
		var obj: RKRat=targets[i].target
		if is_instance_valid(obj) and not obj.dead:
			obj.hit(mini(obj.hp,int(stats.damage)),weapon_id,obj.global_position+Vector3.UP*.23*float(obj.data.size),(obj.global_position-point).normalized())
	show_virtual_pulse(point,radius)

# Short original synthesized sci-fi SFX; no music, samples or external audio.
static func pulse_sound() -> AudioStreamWAV:
	if pulse_audio!=null: return pulse_audio
	var samples:=PackedByteArray()
	var rate:=22050
	var count:=int(rate*0.20)
	samples.resize(count*2)
	for i in count:
		var t:=float(i)/float(rate)
		var envelope:=minf(1.0,t*130.0)*exp(-t*22.0)
		var phase:=TAU*(430.0*t+1600.0*t*t)
		var sample: float=(sin(phase)+sin(phase*1.61)*0.26)*envelope*0.30
		samples.encode_s16(i*2,clampi(roundi(sample*32767.0),-32767,32767))
	pulse_audio=AudioStreamWAV.new()
	pulse_audio.format=AudioStreamWAV.FORMAT_16_BITS
	pulse_audio.mix_rate=rate
	pulse_audio.stereo=false
	pulse_audio.data=samples
	return pulse_audio

func show_virtual_pulse(point: Vector3,radius: float) -> void:
	var fx:=MeshInstance3D.new()
	fx.name="RKVirtualPulse"
	var ring:=TorusMesh.new()
	ring.inner_radius=0.82
	ring.outer_radius=1.0
	ring.rings=24
	ring.ring_segments=8
	fx.mesh=ring
	var mat:=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color(0.22,0.93,1.0,0.65)
	fx.material_override=mat
	fx.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(fx)
	fx.global_position=point
	fx.scale=Vector3.ONE*0.15
	var sound:=AudioStreamPlayer3D.new()
	sound.stream=pulse_sound()
	sound.volume_db=-12.0
	fx.add_child(sound)
	sound.play()
	var tw:=fx.create_tween().set_parallel(true)
	tw.tween_property(fx,"scale",Vector3.ONE*radius,0.28)
	tw.tween_property(mat,"albedo_color:a",0.0,0.32)
	tw.chain().tween_callback(fx.queue_free)


func suspend() -> void:
	enabled = false
	fire_input_armed = false
	pending_attack = 0.0
	velocity = Vector3.ZERO
	clear_touch()
	block_held_inputs()
