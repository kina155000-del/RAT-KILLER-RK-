extends Node
## Real player locomotion through every furnished zone, rather than checking
## only coordinates. Navigation grid is a QA tool, not player auto-walk.
const Mission=preload("res://tests/mission_helper.gd")
const CELL:=.38
const REGION:=Rect2i(-33,-33,67,66)
var game:Node
var stage:RKHouse
var player:RKPlayer
var checks:=0
var fails:=0
var grid:AStarGrid2D
var capsule:=CapsuleShape3D.new()
func _ready()->void:call_deferred("run")
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
	await get_tree().process_frame
func check(ok:bool,msg:String)->void:
	checks+=1
	if ok:print("PASS ",msg)
	else:fails+=1;push_error("FAIL: "+msg)
func clear(p:Vector3)->bool:
	if stage.basement.is_stair(p,.33):return false
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=capsule;query.collision_mask=1;query.exclude=[player.get_rid()]
	query.transform=Transform3D(Basis.IDENTITY,p+Vector3(0,.90,0))
	var space:=stage.get_world_3d().direct_space_state
	if not space.intersect_shape(query,1).is_empty():return false
	var floor_ray:=PhysicsRayQueryParameters3D.create(p+Vector3(0,.08,0),p-Vector3(0,.18,0),1,[player.get_rid()])
	return not space.intersect_ray(floor_ray).is_empty()
func cell_id(p:Vector3)->Vector2i:return Vector2i(roundi(p.x/CELL),roundi(p.z/CELL))
func world(id:Vector2i)->Vector3:return Vector3(id.x*CELL,0,id.y*CELL)
func build_grid()->void:
	capsule.radius=.345;capsule.height=RKPlayer.STANDING_HEIGHT
	grid=AStarGrid2D.new();grid.region=REGION;grid.cell_size=Vector2(CELL,CELL)
	grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for z in range(REGION.position.y,REGION.end.y):
		for x in range(REGION.position.x,REGION.end.x):
			var id:=Vector2i(x,z)
			grid.set_point_solid(id,not clear(world(id)))
func closest(p:Vector3)->Vector2i:
	var id:=cell_id(p)
	var best:=id;var cost:=INF
	for z in range(-2,3):
		for x in range(-2,3):
			var q:=id+Vector2i(x,z)
			if not REGION.has_point(q) or grid.is_point_solid(q):continue
			var d:=p.distance_squared_to(world(q))
			if d<cost:cost=d;best=q
	return best
func walk_point(goal:Vector3)->bool:
	Input.action_press("rk_forward")
	var reached:=false
	for i in 34:
		var delta:=goal-player.global_position;delta.y=0
		if delta.length()<.085:reached=true;break
		player.rotation.y=atan2(-delta.x,-delta.z)
		await get_tree().physics_frame
	Input.action_release("rk_forward")
	if not reached:print("PLAYER_ROUTE_BLOCK ",player.global_position," -> ",goal)
	return reached
func route_to(goal:Vector3)->bool:
	var a:=closest(player.global_position);var b:=closest(goal)
	var path:=grid.get_id_path(a,b)
	if path.is_empty():print("PLAYER_ROUTE_MISSING ",a," -> ",b);return false
	for id in path:
		if not await walk_point(world(id)):return false
	await ticks(1)
	return Vector2(player.position.x,player.position.z).distance_to(Vector2(goal.x,goal.z))<.64 and player.is_on_floor() and absf(player.position.y)<.15
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0;Profile.touch=false
	game=load("res://main.tscn").instantiate();add_child(game)
	await get_tree().process_frame
	game.mode=1;game.duration=900;game.start_match();await Mission.arrival(game)
	stage=game.stage;player=game.player
	for rat in get_tree().get_nodes_in_group("rats"):
		rat.set_physics_process(false)
		rat.position=Vector3(-12.5,0,-11.7)
	for door in stage.doors.values():door.target_open=true
	player.position=Vector3(0,.05,7.55)
	player.velocity=Vector3.ZERO
	await ticks(45)
	build_grid()
	check(stage.doors.has("bano") and stage.switches.has("bano") and stage.room_lights.has("bano"),"bathroom is a real independent room and circuit")
	check(stage.get_node("RK_Furniture_Art").has_node("Art_habitation"),"actual supplemental authored GLB loaded")
	check(stage.get_node("DecoracionEstatica").has_node("DesgastePisos"),"localized physical-surface wear visible as one batch")
	# Each successive destination is reached from the last by real walking,
	# without setting position during the route. No hidden wall teleport.
	for pair in [
		["vestibule",Vector3(-2.3,0,5.1)],
		["living",Vector3(-5.1,0,2.0)],
		["bedroom",Vector3(-5.0,0,-2.0)],
		["bathroom",Vector3(-1.65,0,-7.12)],
		["laundry",Vector3(4.6,0,-3.65)],
		["rear stair vestibule",Vector3(4.6,0,-6.95)],
		["kitchen",Vector3(4.0,0,1.55)],
		["rear patio",Vector3(6.0,0,-10.0)],
		["front garden",Vector3(0,0,10.5)]]:
		var ok:=await route_to(pair[1])
		check(ok,"continuous real player route "+pair[0])
		if not ok:break
	# New solid furnishings and bathroom geometries agree with navigation.
	for q in [Vector3(-2.55,0,.57),Vector3(1.48,0,.58),Vector3(3.2,0,5.31),Vector3(-2.95,0,-.57),Vector3(5.95,0,-4.38),Vector3(-.87,0,-7.98),Vector3(-2.99,0,-6.45)]:
		check(not stage.clear_at(q,.22) and not clear(q),"new visual fixture has actual collision "+str(q))
	print("RK HOUSE REALISM ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
