extends Node
const Mission=preload("res://tests/mission_helper.gd")
var checks:=0
var failures:=0
func _ready()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS: " if ok else "FAIL: ",label)
	if not ok:failures+=1
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0;Profile.touch=false
	Mission.certify_qa_licenses()
	var game:Node=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.mode=0;game.duration=180;game.difficulty=4;game.rng.seed=20261231
	game.start_match()
	await Mission.arrival(game)
	var rats:=get_tree().get_nodes_in_group("rats")
	check(rats.size()==200,"real infestation with 200 rodents")
	game.player.hp=100000
	for r in rats:r.rng.seed=1000+r.get_instance_id()%997
	var max_budget:=0
	var floor_errors:=0
	var t:=Time.get_ticks_msec()
	for i in 360:
		if i%90==0:
			game.player.global_position=[Vector3(-7,0,-4),Vector3(-5,0,3),Vector3(4.5,RKBasement.floor_y(),-5),Vector3(5,RKBasement.floor_y(),3.7)][int(i/90)]
			game.player.velocity=Vector3.ZERO
			game.player.set_meta("rk_rat_noise",{"position":game.player.global_position,"radius":9.5,"frame":Engine.get_physics_frames()})
		await get_tree().physics_frame
		max_budget=maxi(max_budget,int(game.stage.get_meta("rat_escape_count",0)))
		if i%12==0:
			for r in rats:
				if not is_instance_valid(r):continue
				if r.stairs.active:
					if not r.stairs.supported(r.position):floor_errors+=1
				elif absf(r.position.y-r.vertical.floor_y())>2.0:floor_errors+=1
	var plans:=0
	var noisy:=0
	for r in rats:
		if is_instance_valid(r):
			plans+=r.escape.escapes
			noisy+=r.escape.alarms
	print("RK DENSITY: count=",rats.size()," tactical_plans=",plans," alarms=",noisy," max_plans_per_frame=",max_budget," simulation_wall_ms=",Time.get_ticks_msec()-t)
	check(plans>=10 and noisy>=10,"large population actually reacts and plans")
	check(max_budget<=2,"shared per-frame tactical budget enforced")
	check(floor_errors==0,"sampled positions stay on supported floors or stairs")
	check(get_tree().get_nodes_in_group("rats").size()==200,"no despawns or disappearing escape targets")
	print("RK RAT DENSITY ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
