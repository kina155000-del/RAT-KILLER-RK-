class_name RKTrap
extends Node3D
# A placed trap. It only calls RKRat.hit/hold, so the normal elimination signal
# pays each rat exactly once and no separate reward path exists.

signal state_changed

const SIZE := 0.75 # Visual size of every trap and of the captive inside the cage.

var kind := "snap"
var data: Dictionary
var uses := 0
var cooldown := 0.0
var spent := false
var scan := 0.0
var flash := 0.0
var clock := 0.0
var caught: Dictionary = {} # rat instance id -> true
var model: Node3D
var hammer: Node3D
var door: Node3D
var arcs: Node3D
var lamp: Node3D
var bait: Node3D

func setup(id: String) -> void:
	kind = id
	data = RKRules.TRAPS[id]
	uses = data.uses
	if uses > 1:
		uses += int(Profile.equipment_value("trap_power"))
	add_to_group("traps")
	var scene := RKVisuals.character_scene("res://assets/traps/trap_%s.glb" % id)
	model = scene.instantiate() as Node3D if scene != null else Node3D.new()
	model.scale = Vector3.ONE * SIZE
	add_child(model)
	for node in model.find_children("*","VisualInstance3D",true,false):node.layers=2 if global_position.y < -1.60 else 1
	hammer = model.find_child("Hammer",true,false) as Node3D
	door = model.find_child("Door",true,false) as Node3D
	arcs = model.find_child("Arcs",true,false) as Node3D
	lamp = model.find_child("Lamp",true,false) as Node3D
	bait = model.find_child("Bait",true,false) as Node3D
	if door != null:
		door.position.y += 0.36 # Armed: the door waits open.
	if arcs != null:
		arcs.visible = false

func _physics_process(delta: float) -> void:
	clock += delta
	cooldown = maxf(0.0, cooldown - delta)
	if flash > 0.0:
		flash -= delta
		if arcs != null:
			arcs.visible = flash > 0.0 and fmod(clock, 0.10) < 0.07
			arcs.rotation.y = float(int(clock * 20.0) % 4) * PI * 0.5
	if lamp != null:
		lamp.visible = not spent and cooldown <= 0.0
	if spent:
		return # Stays on the floor until the player picks it up.
	scan -= delta
	var bait_nearby := scan <= 0.0
	if bait_nearby:
		scan = 0.3
	var targets: Array[RKRat] = []
	for rat in get_tree().get_nodes_in_group("rats"):
		if not rat is RKRat or rat.dead:
			continue
		var offset: Vector3 = rat.global_position - global_position
		if absf(offset.y)>.85:continue
		var distance := offset.length()
		if distance <= float(data.radius) + 0.25 * float(rat.data.size):
			if accepts(rat) and reachable(rat):
				targets.append(rat)
		elif bait_nearby and distance <= float(data.lure) and rat.held_time <= 0.0 and reachable(rat):
			rat.lure(global_position, 0.6)
	if targets.is_empty() or cooldown > 0.0:
		return
	trigger(targets)

func accepts(rat: RKRat) -> bool:
	if kind == "cage":
		return rat.species != "tank"
	if kind == "glue":
		return not caught.has(rat.get_instance_id())
	return true

func reachable(rat: RKRat) -> bool:
	if absf(global_position.y-rat.global_position.y)>.85:return false
	# Walls block traps: no capture or shock through them.
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3(0,0.20,0), rat.global_position + Vector3(0,0.20,0), 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func trigger(targets: Array[RKRat]) -> void:
	uses -= 1
	match kind:
		"snap":
			var rat := targets[0]
			swing_hammer()
			play_sound("snap")
			finish()
			rat.hold(data.hold)
			rat.hit(data.damage,kind,rat.global_position+Vector3.UP*.15,Vector3.UP)
		"glue":
			var rat := targets[0]
			caught[rat.get_instance_id()] = true
			var hold_time: float = data.hold * (0.3 if rat.species == "tank" else 1.0)
			rat.hold(hold_time)
			play_sound("glue")
			if bait != null:
				bait.visible = false
			if uses <= 0:
				finish()
		"cage":
			var rat := targets[0]
			show_captive(rat.species)
			close_door()
			play_sound("cage")
			finish()
			rat.hit(rat.hp,kind,rat.global_position,Vector3.ZERO)
		"shock":
			flash = 0.45
			cooldown = data.cooldown
			play_sound("shock")
			if uses <= 0:
				finish()
			for rat in targets:
				rat.hold(data.hold)
				rat.hit(data.damage,kind,rat.global_position+Vector3.UP*.15,Vector3.UP)
	state_changed.emit()

func finish() -> void:
	spent = true

func swing_hammer() -> void:
	if hammer == null:
		return
	# The bar swings from the back of the board over the bait.
	create_tween().tween_property(hammer,"rotation:x",PI - 0.12,0.07)

func close_door() -> void:
	if door != null:
		create_tween().tween_property(door,"position:y",door.position.y - 0.36,0.12)

func show_captive(species: String) -> void:
	if bait != null:
		bait.visible = false
	var captive := RKVisuals.rat_model(species, true)
	var size: float = RKRules.SPECIES[species].size
	captive.scale = Vector3.ONE * minf(size * 0.75, 0.75) * SIZE
	captive.position = Vector3(0,0.045,0.03) * SIZE
	add_child(captive)
	for node in captive.find_children("*","VisualInstance3D",true,false):node.layers=2 if global_position.y < -1.60 else 1

# Short original sounds synthesised once; no audio files or third-party samples.
static var sounds: Dictionary = {}

static func make_sound(id: String) -> AudioStreamWAV:
	const RATE := 22050
	var length: float = {"snap":0.14,"glue":0.25,"cage":0.45,"shock":0.40,"place":0.12}[id]
	var noise := RandomNumberGenerator.new()
	noise.seed = id.hash()
	var bytes := PackedByteArray()
	bytes.resize(int(RATE * length) * 2)
	for i in int(RATE * length):
		var t := float(i) / RATE
		var fade := 1.0 - t / length
		var sample := 0.0
		match id:
			"snap": sample = (noise.randf_range(-1,1) * 0.8 + sin(TAU * 190 * t)) * pow(fade,4)
			"glue": sample = sin(TAU * (170 - 380 * t) * t) * fade + noise.randf_range(-0.15,0.15) * fade
			"cage": sample = (sin(TAU * 620 * t) + sin(TAU * 934 * t) * 0.6 + sin(TAU * 1480 * t) * 0.3) * pow(fade,3) * 0.6
			"shock": sample = signf(sin(TAU * 105 * t)) * 0.35 * fade + noise.randf_range(-0.6,0.6) * fade * (1.0 if fmod(t,0.05) < 0.02 else 0.15)
			_: sample = sin(TAU * 330 * t) * pow(fade,2) * 0.6
		bytes.encode_s16(i * 2, int(clampf(sample,-1.0,1.0) * 16000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav

func play_sound(id: String) -> void:
	if not sounds.has(id):
		sounds[id] = make_sound(id)
	var voice := AudioStreamPlayer3D.new()
	voice.stream = sounds[id]
	voice.unit_size = 6.0
	add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()
