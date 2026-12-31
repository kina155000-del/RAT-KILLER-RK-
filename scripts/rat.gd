class_name RKRat
extends CharacterBody3D

signal eliminated(rat: RKRat)
signal bite(amount: int)

var species: String = "common"
var hp := 1
var data: Dictionary
var house: RKHouse
var player: Node3D
var speed_factor := 1.0
var model: Node3D
var legs: Array[MeshInstance3D] = []
var direction := Vector3.FORWARD
var recalc := 0.0
var bite_timer := 0.0
var phase := 0.0
var dead := false
var rng := RandomNumberGenerator.new()

func setup(id: String, stage: RKHouse, target: Node3D, factor: float) -> void:
	species = id
	data = RKRules.SPECIES[id]
	hp = data.hp
	house = stage
	player = target
	speed_factor = factor
	rng.randomize()
	phase = rng.randf_range(0,TAU)
	direction = Vector3(sin(phase),0,cos(phase))
	collision_layer = 4
	collision_mask = 1
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var size: float = data.size
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.55,0.43,0.82)*size
	col.position.y = 0.24*size
	col.shape = shape
	add_child(col)
	model = Node3D.new()
	model.scale = Vector3.ONE * size
	add_child(model)
	var fur: Color = data.color
	var pink := Color(0.63,0.37,0.36)
	var eye := Color(0.95,0.21,0.12) if data.damage > 0 else Color(0.07,0.06,0.05)
	var glow := 0.6 if id == "gold" else 0.0
	var low_detail := Profile.quality==0
	RKVisuals.shape(model,"sphere",Vector3(0,0.25,0.065),Vector3(0.57,0.45,0.76),fur,Vector3.ZERO,glow)
	RKVisuals.shape(model,"sphere",Vector3(0,0.23,-0.35),Vector3(0.38,0.32,0.44),fur,Vector3.ZERO,glow)
	if not low_detail:
		RKVisuals.shape(model,"sphere",Vector3(0,0.18,-0.54),Vector3(0.15,0.13,0.24),fur)
		RKVisuals.shape(model,"sphere",Vector3(0,0.18,-0.64),Vector3(0.09,0.08,0.08),pink)
	for side in [-1,1]:
		RKVisuals.shape(model,"sphere",Vector3(side*0.15,0.42,-0.25),Vector3(0.15,0.17,0.075),fur)
		if not low_detail:
			RKVisuals.shape(model,"sphere",Vector3(side*0.15,0.42,-0.285),Vector3(0.09,0.11,0.035),pink)
		RKVisuals.shape(model,"sphere",Vector3(side*0.155,0.28,-0.48),Vector3(0.075,0.075,0.075),eye,Vector3.ZERO,0.5 if data.damage>0 else 0.0)
		for z in [-0.20,0.23]:
			legs.append(RKVisuals.shape(model,"sphere",Vector3(side*0.20,0.075,z),Vector3(0.14,0.15,0.25),fur))
	if low_detail:
		RKVisuals.shape(model,"cylinder",Vector3(0.06,0.10,0.65),Vector3(0.07,0.60,0.07),pink,Vector3(PI/2,0,0.1))
	else:
		for i in 4:
			RKVisuals.shape(model,"sphere",Vector3(sin(i*0.6)*0.12,0.10,0.45+i*0.13),Vector3(0.09-i*0.013,0.08-i*0.01,0.24),pink)
	if id == "radio":
		for side in [-1,1]:
			RKVisuals.shape(model,"sphere",Vector3(side*0.25,0.38,0.12),Vector3(0.16,0.18,0.18),Color(0.65,1,0.15),Vector3.ZERO,1.0)
	if id == "tank":
		for i in 3:
			RKVisuals.shape(model,"box",Vector3(0,0.42,-0.10+i*0.20),Vector3(0.51,0.16,0.17),Color(0.32,0.42,0.44))

func _physics_process(delta: float) -> void:
	if dead or not is_instance_valid(player):
		return
	recalc -= delta
	bite_timer -= delta
	var toward := player.global_position - global_position
	toward.y = 0
	var distance := toward.length()
	if recalc <= 0.0:
		recalc = rng.randf_range(0.20,0.50)
		var desired := direction.rotated(Vector3.UP,rng.randf_range(-0.85,0.85))
		if distance < 8.0 and distance > 0.01:
			desired = toward.normalized() if data.damage>0 else -toward.normalized()
			desired = desired.rotated(Vector3.UP,rng.randf_range(-0.35,0.35))
		var viable := false
		for offset in [0.0,0.7,-0.7,1.5,-1.5,2.3,-2.3,PI]:
			var candidate := desired.rotated(Vector3.UP,offset)
			if house.clear_at(global_position+candidate*0.85,0.32*float(data.size)):
				direction = candidate
				viable = true
				break
		if not viable:
			direction = -direction
	var pace: float = data.speed * speed_factor
	if data.damage > 0 and distance < 0.8 * float(data.size):
		pace = 0.0
		if bite_timer <= 0.0:
			bite_timer = 1.0
			bite.emit(data.damage)
	velocity = direction * pace
	move_and_slide()
	if get_slide_collision_count() > 0:
		recalc = 0.0
		direction = direction.rotated(Vector3.UP,1.5)
	position.y = 0.0
	rotation.y = lerp_angle(rotation.y,atan2(-direction.x,-direction.z),minf(1.0,delta*10))
	phase += delta * pace * 7.5
	for i in legs.size():
		legs[i].rotation.x = sin(phase+i*PI)*0.45
	model.position.y = absf(sin(phase))*0.026

func hit(amount: int) -> void:
	if dead:
		return
	hp -= amount
	if hp <= 0:
		dead = true
		visible = false
		set_physics_process(false)
		eliminated.emit(self)
		queue_free()
	else:
		recalc = 0.0
