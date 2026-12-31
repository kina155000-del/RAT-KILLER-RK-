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
var legs: Array[Node3D] = []
var tail_base: Node3D
var tail_tip: Node3D
var head: Node3D
var direction := Vector3.FORWARD
var recalc := 0.0
var bite_timer := 0.0
var held_time := 0.0
var lure_time := 0.0
var lure_point := Vector3.ZERO
var phase := 0.0
var dead := false
var retained := false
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
	# Each species has an original articulated GLB and a lighter mesh variant.
	var figure := RKVisuals.rat_model(id, Profile.quality == 0)
	model.add_child(figure)
	# Diagonal gait pairs alternate. The pivot is at the leg joint, not its centre.
	for leg_name in ["LegFrontL","LegRearL","LegFrontR","LegRearR"]:
		var leg := figure.find_child(leg_name,true,false) as Node3D
		if leg != null:
			legs.append(leg)
	tail_base = figure.find_child("TailBase",true,false) as Node3D
	tail_tip = figure.find_child("TailTip",true,false) as Node3D
	head = figure.find_child("RatHead",true,false) as Node3D
	# The imported geometry is entirely visual; hitbox and gameplay stats above
	# are intentionally unchanged. Only a handful of joints animate per rat.
	for mesh in figure.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _physics_process(delta: float) -> void:
	if dead or not is_instance_valid(player):
		return
	recalc -= delta
	bite_timer -= delta
	lure_time = maxf(0.0, lure_time - delta)
	if held_time > 0.0:
		# Stuck or stunned: cannot move or bite, only struggles.
		held_time -= delta
		velocity = Vector3.ZERO
		phase += delta * 18.0
		model.rotation.z = sin(phase) * 0.07
		if held_time <= 0.0:
			model.rotation.z = 0.0
		return
	var toward := player.global_position - global_position
	toward.y = 0
	var distance := toward.length()
	if recalc <= 0.0:
		recalc = rng.randf_range(0.20,0.50)
		var desired := direction.rotated(Vector3.UP,rng.randf_range(-0.85,0.85))
		if distance < 8.0 and distance > 0.01:
			desired = toward.normalized() if data.damage>0 else -toward.normalized()
			desired = desired.rotated(Vector3.UP,rng.randf_range(-0.35,0.35))
		# Bait attracts rats unless the exterminator is close enough to matter.
		if lure_time > 0.0 and distance > 3.0:
			var to_bait := lure_point - global_position
			to_bait.y = 0
			if to_bait.length() > 0.05:
				desired = to_bait.normalized()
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
	phase += delta * maxf(pace, 0.2) * 7.5
	var amplitude := minf(pace / 2.0, 1.0)
	for i in legs.size():
		var offset := 0.0 if i == 0 or i == 3 else PI
		legs[i].rotation.x = lerpf(legs[i].rotation.x, sin(phase+offset)*0.45*amplitude, minf(1.0,delta*14))
	if is_instance_valid(tail_base):
		tail_base.rotation.y = sin(phase*0.56)*0.20
	if is_instance_valid(tail_tip):
		tail_tip.rotation.y = sin(phase*0.56-0.65)*0.26
	if is_instance_valid(head):
		head.rotation.x = sin(phase*2.0)*0.035*amplitude
	model.position.y = absf(sin(phase))*0.018*amplitude

func hold(seconds: float) -> void:
	if not dead:
		held_time = maxf(held_time, seconds)

func lure(point: Vector3, seconds: float) -> void:
	lure_point = point
	lure_time = seconds

func hit(amount: int) -> void:
	if dead:
		return
	hp -= amount
	if hp <= 0:
		dead = true
		set_physics_process(false)
		velocity=Vector3.ZERO
		set_deferred("collision_layer",0)
		set_deferred("collision_mask",0)
		remove_from_group("rats")
		eliminated.emit(self)
		if not retained:
			hide()
			queue_free()
	else:
		recalc = 0.0
