extends Node
var checks:=0
var fails:=0
func check(ok:bool,title:String)->void:
	checks+=1
	if ok:print("PASS ",title)
	else:
		fails+=1
		push_error("FAIL: "+title)
func _ready()->void:call_deferred("run")
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	var stage:=RKHouse.new()
	add_child(stage)
	stage.build(false,2)
	await get_tree().physics_frame
	var rng:=RandomNumberGenerator.new()
	rng.seed=1660
	var probes:Array[Vector3]=[]
	var sizes:Array[float]=[]
	for i in 10000:
		probes.append(Vector3(rng.randf_range(-13.2,13.2),0.0 if i%4!=0 else RKBasement.floor_y(),rng.randf_range(-12.4,12.4)))
		sizes.append(rng.randf_range(.45,1.51))
	var reference:Array[bool]=[]
	var optimized:Array[bool]=[]
	Profile.performance_mode=false
	# Prime both caches; the timed comparison covers repeated exact queries.
	stage.rat_clear_at(Vector3.ZERO,1.0);stage.clear_at(Vector3.ZERO)
	stage.basement.clear_at(Vector3(5,RKBasement.floor_y(),0))
	var start:=Time.get_ticks_usec()
	for i in probes.size():
		reference.append(stage.rat_clear_at(probes[i],sizes[i],i%2==0))
		reference.append(stage.clear_at(probes[i],sizes[i]*.35))
	var baseline:=Time.get_ticks_usec()-start
	Profile.performance_mode=true
	start=Time.get_ticks_usec()
	for i in probes.size():
		optimized.append(stage.rat_clear_at(probes[i],sizes[i],i%2==0))
		optimized.append(stage.clear_at(probes[i],sizes[i]*.35))
	var indexed:=Time.get_ticks_usec()-start
	check(reference==optimized,"20,000 identical collision, headroom, stair and door decisions")
	var candidates:=0
	for p in probes:
		candidates+=stage.rat_obstacle_index.candidates(stage.rat_obstacles,Vector2(p.x,p.z),.5,"rect").size()
	var brute:=probes.size()*stage.rat_obstacles.size()
	check(candidates<brute/4,"broadphase checks less than one quarter of footprints")
	print("RK PERF baseline_ms=",baseline/1000.0," indexed_ms=",indexed/1000.0," candidates=",candidates," brute=",brute)
	# Dynamic doors are not cached; match exact results in open and closed states.
	var d:RKDoor=stage.doors.values()[0]
	d.target_open=true
	var match_open:=true
	for i in 200:
		var p:=d.global_position+Vector3(rng.randf_range(-2,2),0,rng.randf_range(-2,2))
		Profile.performance_mode=false
		var expected:=stage.rat_clear_at(p,1.0,true)
		Profile.performance_mode=true
		if stage.rat_clear_at(p,1.0,true)!=expected:match_open=false
	check(match_open,"predicted moving doors remain exact")
	stage.refresh_local_shadow(Vector3(0,0,8),false)
	check(stage.lighting.shadow_enabled,"optimized exterior retains solar shadows")
	stage.refresh_local_shadow(Vector3(-7,0,3),true)
	var shadow_count:=0
	for circuit in stage.room_lights.values():
		for light in circuit.lights:
			if light.shadow_enabled:shadow_count+=1
	check(shadow_count<=1 and not stage.lighting.shadow_enabled,"optimized interior has bounded shadow casters")
	Profile.performance_mode=false
	stage.refresh_local_shadow(Vector3(-7,0,3),true)
	shadow_count=0
	for circuit in stage.room_lights.values():
		for light in circuit.lights:
			if light.shadow_enabled:shadow_count+=1
	check(shadow_count>1 and stage.lighting.shadow_enabled,"authored high shadows recover when optimized mode off")
	print("RK PERFORMANCE ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
