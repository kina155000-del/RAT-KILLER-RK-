extends Node
const Mission=preload("res://tests/mission_helper.gd")
var game:Node
var fails:=0
var checks:=0
func _ready()->void:call_deferred("run")
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
func check(ok:bool,label:String)->void:
	checks+=1;print("PASS " if ok else "FAIL ",label)
	if not ok:fails+=1
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0;Profile.touch=false;Profile.equipped_weapon="broom"
	Mission.certify_qa_licenses()
	game=load("res://main.tscn").instantiate();add_child(game)
	await get_tree().process_frame
	game.mode=0;game.duration=180
	game.difficulty=int(OS.get_environment("RK_RAT_STRESS_DIFFICULTY"))
	game.rng.seed=175341
	game.start_match()
	await Mission.arrival(game)
	var rats:=get_tree().get_nodes_in_group("rats")
	var max_expected:=20 if game.difficulty==0 else 40
	check(rats.size()==max_expected,"actual initial population="+str(rats.size()))
	var p:RKPlayer=game.player
	var b:RKBasement=game.stage.basement
	# Deterministic test threat samples. NPCs use autonomous movement, and
	# only the player's test position changes from scene to scene.
	var threats:Array[Vector3]=[Vector3(-4.6,0,-1.2),Vector3(-4.5,0,3.7),Vector3(7.25,0,3.4),Vector3(3.7,0,-6.95)]
	if "perches" in b:
		for surface in b.perches:
			var r:Rect2=surface.rect
			for s in [Vector2(1.0,0),Vector2(-1.0,0),Vector2(0,1.0),Vector2(0,-1.0)]:
				var q:Vector2=r.get_center()+s*(r.size*.5+Vector2.ONE*1.3)
				var v:=Vector3(q.x,RKBasement.floor_y(),q.y)
				if b.clear_at(v,.42,true,1.8):threats.append(v);break
		if threats.size()>10:threats.resize(10)
	else:threats.append(Vector3(9.7,RKBasement.floor_y(),-.85))
	var rng:=RandomNumberGenerator.new();rng.seed=125
	for r in rats:r.rng.seed=rng.randi()
	var history:Dictionary={}
	var high_time:Dictionary={}
	var max_jump:=0.0
	var max_perch:=0.0
	var teleport:=0
	var penetrations:=0
	var penetration_states:Dictionary={}
	var penetration_examples:=0
	var wrong_floor:=0
	var wrong_bite:=0
	var jumps:=0
	var downs:=0
	var upper_jumps:=0
	var lower_jumps:=0
	var max_phy_ms:=0.0
	var peak_frame:=0
	var physics_samples:Array[float]=[]
	var t0:=Time.get_ticks_msec()
	var samples:=0
	var shape:=BoxShape3D.new()
	var total_frames:=3600
	p.hp=100000
	for i in total_frames:
		if i%300==0:
			p.global_position=threats[int(i/300)%threats.size()]
			p.velocity=Vector3.ZERO
		await get_tree().physics_frame
		var phy:=Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000
		physics_samples.append(phy)
		if phy>max_phy_ms:max_phy_ms=phy;peak_frame=i
		for r in rats:
			if not is_instance_valid(r) or r.dead:continue
			var id:=r.get_instance_id()
			var floor:float=r.vertical.floor_y()
			var h:float=r.global_position.y-floor
			if r.stairs.active:
				if not r.stairs.supported(r.global_position):wrong_floor+=1
			elif h<-.06 or h>2.1:wrong_floor+=1
			if history.has(id) and r.global_position.distance_to(history[id])>.24:teleport+=1
			history[id]=r.global_position
			if r.vertical.state==r.vertical.State.AIR or r.vertical.state==r.vertical.State.PERCH:
				high_time[id]=float(high_time.get(id,0.0))+1.0/60
				if r.vertical.state==r.vertical.State.AIR:max_jump=maxf(max_jump,float(high_time[id]))
				else:max_perch=maxf(max_perch,float(high_time[id]))
			else:high_time[id]=0.0
			if i%24==0:
				samples+=1
				shape.size=Vector3(.55,.43,.82)*float(r.data.size)*.86
				var q:=PhysicsShapeQueryParameters3D.new()
				q.shape=shape;q.transform=Transform3D(r.global_basis,r.global_position+Vector3.UP*.24*float(r.data.size));q.collision_mask=1
				var overlaps:=get_viewport().world_3d.direct_space_state.intersect_shape(q,1)
				if not overlaps.is_empty():
					penetrations+=1
					penetration_states[r.vertical.state]=int(penetration_states.get(r.vertical.state,0))+1
					if penetration_examples<10 or (r.vertical.state!=r.vertical.State.GROUND and penetration_examples<20):
						print("OVERLAP state=",r.vertical.state," species=",r.species," pos=",r.global_position," body=",overlaps[0].collider.global_position)
						penetration_examples+=1
				if absf(p.global_position.y-r.global_position.y)>2.0 and r.can_bite_player():wrong_bite+=1
	for r in rats:
		if not is_instance_valid(r):continue
		jumps+=r.vertical.jumps;downs+=r.vertical.downs
		if r.basement_level:lower_jumps+=r.vertical.jumps
		else:upper_jumps+=r.vertical.jumps
	var elapsed:=Time.get_ticks_msec()-t0
	physics_samples.sort()
	print("PHYSICS_PROFILE p50=",physics_samples[int(total_frames*.50)]," p95=",physics_samples[int(total_frames*.95)]," p99=",physics_samples[int(total_frames*.99)]," peak_frame=",peak_frame)
	print("RAT AI STRESS count=",rats.size()," ticks=",total_frames," wall_ms=",elapsed," physics_peak_ms=",max_phy_ms," upper_jumps=",upper_jumps," lower_jumps=",lower_jumps," downs=",downs," max_perch_seconds=",max_perch," max_high_seconds=",max_jump," floor=",wrong_floor," teleports=",teleport," penetrations=",penetrations," penetration_states=",penetration_states," sampled=",samples," cross_floor_bite=",wrong_bite)
	check(jumps>0 and downs>0 and upper_jumps>0,"natural AI leaps and descends without fixture jump calls")
	if "perches" in b:check(lower_jumps>0,"lower-floor natural leaps")
	check(wrong_floor==0,"all rats preserve their actual storey")
	check(teleport==0,"no teleport or discontinuity in NPC motion")
	check(penetrations==0,"no collider penetration in sampled reduced body")
	check(wrong_bite==0,"no cross-floor bites")
	check(max_perch<10.0 and max_jump<10.0,"no stranded NPCs on furniture")
	print("RK RAT STRESS ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
