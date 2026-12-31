class_name RKTrapKit
extends Node3D
# Mission inventory of traps: charges, selection, placement preview and limit.

signal changed
signal notice(text: String)

var stage: RKHouse
var player: RKPlayer
var owned: Array = []
var charges: Dictionary = {}
var selected := "snap"
var marker: MeshInstance3D
var active_limit:=RKRules.MAX_ACTIVE_TRAPS

func setup(house: RKHouse, who: RKPlayer, traps: Array, equipped: String) -> void:
	stage = house
	player = who
	owned = traps.duplicate()
	selected = equipped if equipped in owned else "snap"
	active_limit=int(Profile.equipment_value("trap_slots"))
	for id in owned:
		charges[id] = RKRules.TRAPS[id].charges+int(Profile.equipment_value("trap_stock"))
	marker = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.26
	ring.outer_radius = 0.29
	marker.mesh = ring
	marker.scale.y = 0.2
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)

func active_count() -> int:
	var count := 0
	for trap in get_tree().get_nodes_in_group("traps"):
		if trap.get_parent() == self and not trap.spent:
			count += 1
	return count

func summary() -> String:
	return "%s ×%d\nColocadas %d/%d" % [RKRules.TRAPS[selected].name, charges[selected], active_count(), active_limit]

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
	if not point.is_finite() or absf(point.y-player.global_position.y)>1.25 or not stage.clear_floor_item(point,.24):
		return false
	var query := PhysicsRayQueryParameters3D.create(player.global_position + Vector3(0,0.5,0), point + Vector3(0,0.2,0), 1)
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return false
	for trap in get_tree().get_nodes_in_group("traps"):
		if trap.get_parent() == self and trap.global_position.distance_to(point) < 0.7:
			return false
	return true

func place() -> bool:
	if not can_process() or not player.enabled:
		return false
	if charges[selected] <= 0:
		notice.emit("Sin cargas de %s" % RKRules.TRAPS[selected].name)
		return false
	if active_count() >= active_limit:
		notice.emit("Máximo %d trampas colocadas" % active_limit)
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
	charges[selected] -= 1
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
	# Preview ring only while looking down: green fits, red does not.
	var looking_down := (-player.camera.global_basis.z).y < -0.35
	marker.visible = looking_down and charges[selected] > 0
	if marker.visible:
		var point := target_point()
		if not point.is_finite():
			marker.hide()
			return
		marker.global_position = point + Vector3(0,0.02,0)
		var ok := can_place_at(point) and active_count() < active_limit
		marker.material_override = RKVisuals.material(Color(0.35,0.85,0.45) if ok else Color(0.90,0.25,0.20),0.8,0.8)
