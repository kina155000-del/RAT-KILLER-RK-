extends Node
const Mission=preload("res://tests/mission_helper.gd")
var checks:=0
var failures:=0
func _ready()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	print("PASS: " if ok else "FAIL: ",label)
	if not ok:failures+=1
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0;Profile.touch=false
	var game:Node=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.mode=0;game.duration=180;game.difficulty=0;game.rng.seed=2229
	game.start_match()
	await Mission.arrival(game)
	var stage:RKHouse=game.stage
	var player:RKPlayer=game.player
	player.suspend()
	for d in stage.doors.values():
		d.target_open=true
		for i in 32:d.update_motion(1.0/60.0)
	for r in get_tree().get_nodes_in_group("rats"):
		r.set_physics_process(false)
		r.collision_layer=0;r.hide()
	player.global_position=Vector3(0,40,0)
	await ticks(3)
	var rats:Array[RKRat]=[]
	var points:Array[Vector3]=[Vector3(-4.7,0,3.6),Vector3(7.25,0,3.4),Vector3(-3.2,0,-.8),Vector3(-7.65,0,-5.4),Vector3(-2.65,0,-6.35),Vector3(4.45,0,-1.9),Vector3(0,0,-2.8),Vector3(4.45,0,-6.95),Vector3(-7.9,0,-3.9),Vector3(9.23,RKBasement.floor_y(),-5.22),Vector3(4.65,RKBasement.floor_y(),-3.9),Vector3(6.5,RKBasement.floor_y(),2.3)]
	for i in points.size():
		var r:=RKRat.new()
		game.world.add_child(r)
		r.position=points[i]
		r.setup("mouse" if i%3==0 else ("fast" if i%3==1 else "common"),stage,player,1.0)
		r.add_to_group("rats")
		r.rng.seed=2200+i*17
		r.explore.planning_clock=.30+float(i)*.04
		rats.append(r)
	var max_budget:=0
	var pause_frames:=0
	var floor_errors:=0
	var discontinuities:=0
	var recent:Dictionary={}
	var t:=Time.get_ticks_msec()
	for i in 1800:
		await get_tree().physics_frame
		max_budget=maxi(max_budget,int(stage.get_meta("rat_explore_count",0)))
		for r in rats:
			if r.explore.pause>0.0:
				if r.velocity.length()<.01:pause_frames+=1
			if not r.stairs.supported(r.position):floor_errors+=1
			var id:=r.get_instance_id()
			if recent.has(id) and r.position.distance_to(recent[id])>.22:discontinuities+=1
			recent[id]=r.position
	var planning_rats:=0
	var visited_rats:=0
	var changed_room:=0
	var visits:=0
	var plans:=0
	var sniffs:=0
	var detours:=0
	var memory_ok:=true
	for r in rats:
		if r.explore.plans>0:planning_rats+=1
		if r.explore.visits>0:visited_rats+=1
		if r.explore.room_changes>0:changed_room+=1
		plans+=r.explore.plans
		visits+=r.explore.visits
		sniffs+=r.explore.sniffs
		detours+=r.explore.detours
		memory_ok=memory_ok and r.explore.recent.size()<=8 and r.explore.failed.size()<=5
		print("EXPLORE RAT ",r.species," plans=",r.explore.plans," visits=",r.explore.visits," rooms=",r.explore.rooms," detours=",r.explore.detours)
	print("RK EXPLORE METRICS plans=",plans," visits=",visits," sniffs=",sniffs," changes=",changed_room," pause_frames=",pause_frames," floor=",floor_errors," discontinuities=",discontinuities," wall_ms=",Time.get_ticks_msec()-t)
	ck(planning_rats>=10 and plans>=20,"roaming goals actually planned by nearly all rats")
	ck(visited_rats>=8 and visits>=16,"most rats physically reach distinct destinations")
	ck(changed_room>=5,"independent exploration crosses rooms or basement sectors")
	ck(sniffs>=12 and pause_frames>=150,"multiple natural pauses and actual stopped motion")
	ck(memory_ok,"bounded destination and failed-route memory")
	ck(max_budget<=1,"only one exploration route token per frame")
	ck(floor_errors==0 and discontinuities==0,"calm motion has no storey mistakes or teleports")
	# Force a real observed threat near a freely walking rat (only player
	# changes location); no external goal or movement override.
	var witness:=rats[1]
	for r in rats:
		if not r.stairs.active:
			witness=r
			break
	var base:=witness.global_position
	var near:=base+Vector3(1.6,0,0)
	if not stage.clear_at(near):near=base+Vector3(-1.6,0,0)
	player.global_position=near
	player.set_meta("rk_rat_noise",{"position":near,"radius":7.0,"frame":Engine.get_physics_frames()})
	witness.escape.awareness_clock=0
	await ticks(30)
	ck(witness.escape.awake() and not witness.explore.active_route and witness.explore.pause==0.0,"nearby noise interrupts exploration or sniffing immediately")
	ck(witness.escape.frantic(),"tactical controller still takes priority")
	player.global_position=Vector3(0,40,0)
	player.remove_meta("rk_rat_noise")
	await ticks(400)
	ck(not witness.escape.awake() and witness.explore.calm(),"danger expires and calm exploration resumes")
	print("RK RAT EXPLORE ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
