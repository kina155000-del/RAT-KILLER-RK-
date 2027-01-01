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
const ARCADE_ITEMS=["arcade_bomb","toxic_bait","toxic_cloud"]
var cloud_remaining:=0.0
var cloud_scan:=0.0
var effect_view:Node3D
var arcane_ring:MeshInstance3D

func is_arcade()->bool:
	return kind in ARCADE_ITEMS

func arcade_effect(color:Color,radius:float,duration:float)->void:
	# Stylized visual-only rings and floating bubbles, not a physical model.
	var view:=Node3D.new()
	add_child(view)
	effect_view=view
	var ring:=TorusMesh.new()
	ring.inner_radius=.78
	ring.outer_radius=1.0
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color=color
	arcane_ring=MeshInstance3D.new()
	arcane_ring.mesh=ring
	arcane_ring.position.y=.055
	arcane_ring.scale=Vector3(radius,.08,radius)
	arcane_ring.material_override=material
	arcane_ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.add_child(arcane_ring)
	var bubbles:=12 if Profile.quality>0 else 6
	for i in bubbles:
		var bubble:=MeshInstance3D.new()
		var ball:=SphereMesh.new()
		ball.radius=.25 if kind=="toxic_cloud" else .055
		ball.height=ball.radius*2
		ball.radial_segments=8
		ball.rings=5
		bubble.mesh=ball
		bubble.material_override=material
		bubble.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var angle:=TAU*float(i)/float(bubbles)
		var offset:=Vector3(cos(angle),.35+.18*sin(angle*2),sin(angle))*radius*.65
		bubble.position=offset
		view.add_child(bubble)
		var glow:=bubble.create_tween().set_parallel(true)
		glow.tween_property(bubble,"position",offset+Vector3.UP*.34,duration)
		glow.tween_property(bubble,"scale",Vector3.ONE*1.45,duration)
	for node in view.find_children("*","VisualInstance3D",true,false):node.layers=2 if global_position.y<-1.6 else 1
	var fade:=view.create_tween()
	fade.tween_property(material,"albedo_color:a",0.0,duration)
	fade.tween_callback(view.queue_free)

func expose_cloud()->void:
	for rat in get_tree().get_nodes_in_group("rats"):
		if not rat is RKRat or rat.dead or caught.has(rat.get_instance_id()):continue
		if rat.global_position.distance_to(global_position)>float(data.radius) or not reachable(rat):continue
		caught[rat.get_instance_id()]=true
		rat.apply_arcade_status(kind,int(data.damage))


func setup(id: String) -> void:
	kind = id
	data = RKRules.TRAPS[id].duplicate()
	data.lure *= float(Profile.equipment_value("lure_training"))
	uses = data.uses
	if uses > 1 and not is_arcade():
		uses += int(Profile.equipment_value("trap_power"))
	add_to_group("traps")
	if is_arcade():
		model=RKVisuals.virtual_trap_model(id)
	else:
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
	if cloud_remaining>0:
		cloud_remaining=maxf(0.0,cloud_remaining-delta)
		cloud_scan-=delta
		if cloud_scan<=0 and cloud_remaining>0:
			cloud_scan=.25
			expose_cloud()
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
		"arcade_bomb":
			finish()
			arcade_effect(Color(.98,.46,.12,.94),float(data.radius),.52)
			for rat in targets:
				rat.hit(int(data.damage),kind,rat.global_position+Vector3.UP*.15,rat.global_position-global_position)
		"toxic_bait":
			finish()
			if bait!=null:bait.hide()
			arcade_effect(Color(.25,.95,.58,.86),.38,.85)
			targets[0].apply_arcade_status(kind,int(data.damage))
		"toxic_cloud":
			finish()
			cloud_remaining=3.0
			cloud_scan=0.0
			arcade_effect(Color(.65,.30,1.0,.55),float(data.radius),3.0)
			expose_cloud()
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
