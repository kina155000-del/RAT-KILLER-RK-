class_name RKTrapKit
extends Node3D
# Mission bag of traps: a shared number of units that can be placed, picked up
# again and swapped for another unlocked type. Picking one up rearms it.

signal changed
signal notice(text: String)

var stage: RKHouse
var player: RKPlayer
var owned: Array = []
var capacity := 3
var selected := "snap"
var marker: MeshInstance3D

func setup(house: RKHouse, who: RKPlayer, traps: Array, equipped: String, slots: int) -> void:
	stage = house
	player = who
	owned = traps.duplicate()
	selected = equipped if equipped in owned else "snap"
	capacity = slots
	marker = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.26
	ring.outer_radius = 0.29
	marker.mesh = ring
	marker.scale.y = 0.2
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)

# Every trap on the floor counts, sprung or not, until it is picked up.
func placed() -> Array[RKTrap]:
	var list: Array[RKTrap] = []
	for child in get_children():
		if child is RKTrap and not child.is_queued_for_deletion():
			list.append(child)
	return list

func in_bag() -> int:
	return capacity - placed().size()

func summary() -> String:
	return "%s\nTrampas en la mochila %d/%d" % [RKRules.TRAPS[selected].name, in_bag(), capacity]

# The placed trap being pointed at, or the one right at the player's feet.
func focused_trap() -> RKTrap:
	var aim := target_point()
	var best: RKTrap = null
	var best_distance := 0.65
	for trap in placed():
		var flat := trap.global_position - aim
		flat.y = 0.0
		var feet := trap.global_position - player.global_position
		feet.y = 0.0
		var distance := minf(flat.length(), feet.length())
		if absf(trap.global_position.y-player.global_position.y) < 1.25 and distance < best_distance and reachable(trap.global_position):
			best = trap
			best_distance = distance
	return best

func reachable(point: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(player.global_position + Vector3(0,0.5,0), point + Vector3(0,0.2,0), 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

# Where the player looks on the floor, or a step ahead when looking elsewhere.
func target_point() -> Vector3:
	var forward := -player.global_basis.z
	var point := player.global_position + forward * 1.5
	var look := -player.camera.global_basis.z
	if look.y < -0.2:
		var start := player.camera.global_position
		var floor_hit := start + look * ((start.y - player.global_position.y) / -look.y)
		var flat := floor_hit - player.global_position
		flat.y = 0.0
		if flat.length() >= 0.7 and flat.length() <= 2.8:
			point = floor_hit
	return stage.ground_support(point,player.global_position.y,player.global_position)

func can_place_at(point: Vector3) -> bool:
	if not point.is_finite() or absf(point.y-player.global_position.y)>1.25 or not stage.clear_floor_item(point,.24) or not reachable(point):
		return false
	for trap in placed():
		if trap.global_position.distance_to(point) < 0.7:
			return false
	return true

# The single trap button: picks up the trap pointed at, otherwise places one.
func use() -> bool:
	if not can_process() or not player.enabled:
		return false
	var trap := focused_trap()
	return pick_up(trap) if trap != null else place()

func pick_up(trap: RKTrap) -> bool:
	if trap.cloud_remaining>0:
		return false
	remove_child(trap)
	trap.queue_free()
	notice.emit("%s retirada" % RKRules.TRAPS[trap.kind].name)
	changed.emit()
	return true

func place() -> bool:
	if not can_process() or not player.enabled:
		return false
	if in_bag() <= 0:
		notice.emit("Mochila vacía: retira una trampa o compra más en la tienda")
		return false
	var point := target_point()
	if not can_place_at(point):
		notice.emit("Aquí no cabe la trampa")
		return false
	var trap := RKTrap.new()
	add_child(trap)
	trap.global_position = point
	trap.rotation.y = player.rotation.y
	trap.setup(selected)
	trap.state_changed.connect(func(): changed.emit())
	trap.play_sound("place")
	notice.emit("%s colocada" % RKRules.TRAPS[selected].name)
	changed.emit()
	return true

func cycle() -> void:
	if not can_process() or not player.enabled:
		return
	selected = owned[(owned.find(selected) + 1) % owned.size()]
	notice.emit("Trampa: %s" % RKRules.TRAPS[selected].name if owned.size() > 1 else "Compra más trampas en la tienda")
	changed.emit()

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(player) or not player.enabled:
		marker.hide()
		return
	# Yellow: this trap can be picked up. Green or red: room to place one.
	var trap := focused_trap()
	var looking_down := (-player.camera.global_basis.z).y < -0.35
	marker.visible = trap != null or (looking_down and in_bag() > 0)
	if not marker.visible:
		return
	var color := Color(0.96,0.76,0.28)
	if trap != null:
		marker.global_position = trap.global_position + Vector3(0,0.03,0)
	else:
		var point := target_point()
		if not point.is_finite():
			marker.hide()
			return
		marker.global_position = point + Vector3(0,0.02,0)
		color = Color(0.35,0.85,0.45) if can_place_at(point) else Color(0.90,0.25,0.20)
	marker.material_override = RKVisuals.material(color,0.8,0.8)
