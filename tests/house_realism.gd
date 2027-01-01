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
	capsule.radius=.345;capsule.height=RKPlayer.standing_height()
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
	check(stage.doors.has("bano") and stage.doors.has("invitados") and stage.switches.has("pasillo"),"independent bedrooms, bathroom and hall circuit")
	check(stage.get_node("RK_Furniture_Art").get_child_count()==10,"ten newly authored furniture GLBs loaded")
	check(stage.get_node("DecoracionEstatica").has_node("DesgastePisos"),"wear aligned with new entrances")
	check(stage.furniture_geometry.size()>=52,"measured furniture groups loaded")
	# Compare independent authored groups, from actual evaluated mesh vertices.
	var overlap_count:=0
	var bounds_count:=0
	var door_count:=0
	for i in stage.furniture_geometry.size():
		var a:Dictionary=stage.furniture_geometry[i]
		var lo:=RKHouseLayout.vec(a.lo);var hi:=RKHouseLayout.vec(a.hi)
		var ra:=Rect2(Vector2(lo.x,lo.z),Vector2(hi.x-lo.x,hi.z-lo.z))
		if RKHouseLayout.rooms().has(a.room):
			var room:Rect2=RKHouseLayout.rooms()[a.room]
			if not room.grow(.025).encloses(ra):
				print("OUTSIDE_ROOM ",a.id," ",ra," ",room);bounds_count+=1
		if a.flat:continue
		if ra.intersects(RKBasement.aperture()):print("STAIR_BLOCK ",a.id);bounds_count+=1
		for j in range(i+1,stage.furniture_geometry.size()):
			var b:Dictionary=stage.furniture_geometry[j]
			if b.flat:continue
			var blo:=RKHouseLayout.vec(b.lo);var bhi:=RKHouseLayout.vec(b.hi)
			var v:=hi.min(bhi)-lo.max(blo)
			if minf(v.x,minf(v.y,v.z))>.015:
				print("MESH_OVERLAP ",a.id," ",b.id," ",v);overlap_count+=1
		# Sample complete door leaf sweep including leaf thickness.
		for d:RKDoor in stage.doors.values():
			var hit:=false
			for k in range(19):
				var axis:=Basis(Vector3.UP,d.closed_y+d.swing*float(k)/18.0)
				for m in range(1,16):
					var t:=d.global_position+axis*Vector3(d.leaf_width*float(m)/15,0,0)
					if ra.grow(.075).has_point(Vector2(t.x,t.z)):
						hit=true;break
				if hit:break
			if hit:print("DOOR_SWEEP ",d.door_id," ",a.id);door_count+=1
	check(overlap_count==0,"zero measured inter-furniture mesh envelopes overlap")
	check(bounds_count==0,"all furnishings inside assigned room; stair opening unobstructed")
	check(door_count==0,"all door sweeps clear of furniture")
	var cellar_overlaps:=0
	for i in stage.basement.obstacles.size():
		var a:Rect2=stage.basement.obstacles[i]
		for j in range(i+1,stage.basement.obstacles.size()):
			var b:Rect2=stage.basement.obstacles[j]
			var v:=a.intersection(b)
			if v.size.x>.025 and v.size.y>.025:
				print("CELLAR_OVERLAP ",a," ",b);cellar_overlaps+=1
	check(cellar_overlaps==0,"cellar floor furniture footprints do not overlap")
	for id in RKHouseLayout.goals():
		var goal:Vector3=RKHouseLayout.goals()[id]
		var ok:=await route_to(goal)
		check(ok,"continuous real player route "+id)
		if not ok:break
	for passage in stage.rat_passages:
		check(stage.rat_clear_at(passage.center,float(RKRules.species().mouse.size)) and not stage.clear_at(passage.center),"physical mouse passage "+passage.id)
		check(stage.rat_clear_at(passage.a,float(RKRules.species().mouse.size),true) and stage.rat_clear_at(passage.b,float(RKRules.species().mouse.size),true),"both mouths free "+passage.id)
	for item in stage.rat_hideouts:
		check(stage.rat_clear_at(item.point,float(RKRules.species().mouse.size),true),"actual rodent refuge "+item.id)
	print("RK HOUSE REALISM ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
