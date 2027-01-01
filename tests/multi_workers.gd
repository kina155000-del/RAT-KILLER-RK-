extends Node
const H=preload("res://tests/mission_helper.gd")
var g:Node
var checks:=0
var fails:=0
func _ready():call_deferred("run")
func ck(value:bool,label:String):
	checks+=1;print("PASS: " if value else "FAIL: ",label)
	if not value:fails+=1
func ticks(n:int):
	for i in n:await get_tree().physics_frame
func crew()->Array[Node3D]:
	var all:Array[Node3D]=[];all.assign(g.cleanup.assistants+g.cleanup.collectors+g.combat_helpers);return all
func parked(w:Node)->bool:
	if w in g.cleanup.assistants:return w.destination=="parked"
	if w in g.cleanup.collectors:return w.target_id==w.PARKED_TARGET
	return w.parked
func everyone()->bool:return crew().all(func(w):return parked(w))
func make_rat(p:Vector3,species:String,defeated:bool)->int:
	var r:=RKRat.new();g.world.add_child(r);r.position=p;r.setup(species,g.stage,g.player,1.0)
	r.set_physics_process(false);r.impact_fx=g.cleanup.effects;r.add_to_group("rats");r.eliminated.connect(g.on_rat_eliminated);r.bite.connect(g.player.damage);g.active_rats+=1
	var id:=r.get_instance_id()
	if defeated:r.hit(1000)
	return id
func begin(count:int,difficulty:int=0):
	Profile.helper_slots.clear()
	for role in ["assistant","collector","combat_assistant"]:
		Profile.equipment[role]=2
		if count>=2:
			var extra:Array[int]=[2,3 if count>=3 else 0]
			Profile.helper_slots[role]=extra
	g.mode=0;g.duration=600;g.difficulty=difficulty
	g.open_match_setup();g.request_match()
	for i in 5:await get_tree().process_frame
	await H.arrival(g)
	g.spawn_cooldown=100000.0
	for d in g.stage.doors.values():d.target_open=true
	g.player.suspend();g.player.global_position=Vector3(0,40,0)
	await ticks(3)
func audit(workers:Array[Node3D],stats:Dictionary):
	for a in workers.size():
		var w:=workers[a]
		var p:=w.global_position
		if stats.last.has(w) and p.distance_to(stats.last[w])>float(w.spec.speed)/60*1.9+.060:stats.jumps+=1
		stats.last[w]=p
		if not parked(w):stats.woke[w]=true
		if w.navigation.on_ramp(p):
			stats.ramps[w]=true
			if absf(p.z-RKBasement.stair_z())>.55:stats.bad+=1
		for b in range(a+1,workers.size()):
			var gap:=p.distance_to(workers[b].global_position)
			stats.min_gap=minf(stats.min_gap,gap)
			if gap<.65:
				stats.contacts+=1
				if stats.contacts<6:print("NEAR CONTACT ",w.name," ",workers[b].name," gap=",gap," p=",p," peer=",workers[b].global_position)
func new_stats()->Dictionary:return {"last":{},"woke":{},"ramps":{},"jumps":0,"bad":0,"contacts":0,"min_gap":INF}
func run():
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0;Profile.violence=0;Profile.coins=100000
	g=load("res://main.tscn").instantiate();add_child(g);await ticks(2)
	for count in [1,2,3]:
		await begin(count)
		for rat in get_tree().get_nodes_in_group("rats"):rat.queue_free()
		await ticks(3)
		var workers:=crew()
		ck(workers.size()==count*3 and g.cleanup.assistants.size()==count and g.cleanup.collectors.size()==count and g.combat_helpers.size()==count,"actual chooser spawns %d each type"%count)
		var tiers:=true
		for w in workers:tiers=tiers and w.tier==w.slot+1 and w.navigation==workers[0].navigation
		ck(tiers,"independent tiers and shared navigation, roster %d"%count)
		var stats:=new_stats()
		for i in 2700:
			await ticks(1);audit(workers,stats)
			if everyone() and i>90:break
		var positions:=true
		for w in workers:
			var role:="transport" if w in g.cleanup.assistants else ("collector" if w in g.cleanup.collectors else "combat")
			var target:Vector3=g.vehicle.helper_parking_position(role,w.slot)
			positions=positions and parked(w) and w.global_position.distance_to(target)<.25 and w.global_position.distance_to(g.vehicle.load_position())>2.4 and w.global_position.distance_to(g.vehicle.board_position())>2.4
		ck(positions and (count==1 or stats.contacts==0),"all %d helpers park at distinct clear slots"%workers.size())
		if count<3:
			for w in workers:w.set_physics_process(false)
			g.player.resume_inputs()
			await H.depart(g)
			continue
		stats=new_stats()
		# Widely separated yard jobs and actual basement tasks overlap in
		# time. All pickups, flight ownership, and deposits remain real.
		var yard:Array[Vector3]=[Vector3(-5,0,9.6),Vector3(0,0,8.7),Vector3(5,0,9.6),Vector3(-8,0,7.8),Vector3(8,0,7.8),Vector3(0,0,11.1)]
		for i in yard.size():
			make_rat(yard[i],"common",false)
			for j in 5:
				make_rat(yard[i]+Vector3((j%3)*.18,0,float(j/3)*.18),["tank","mouse","tank","mutant","common"][j],true)
		make_rat(Vector3(8.2,-3.25,-5.7),"common",false)
		for i in 4:make_rat(Vector3(8.2,-3.25,-5.7+i*.19),["mouse","tank","common","mutant"][i],true)
		var wallet:float=Profile.coins
		for i in 18000:
			await ticks(1);audit(workers,stats)
			if i%1500==0:print("MULTI TRACE ",i," loaded=",g.vehicle.loaded_bags," delivered=",g.cleanup.delivered," records=",g.cleanup.records.size()," parked=",workers.map(func(w):return parked(w))," carrier=",g.cleanup.assistants.map(func(w):return [w.name,w.global_position,w.destination,w.cargo,w.path_index,w.path.size(),w.path[w.path_index] if w.path_index<w.path.size() else Vector3.INF,w.blocked_time])," load_owner=",g.cleanup.helper_navigation._load_worker()," indoor=",g.cleanup.helper_navigation.indoor," basement=",g.cleanup.helper_navigation.expedition_owner())
			if everyone() and i>300 and g.vehicle.free_bags()==0:break
		var full:bool=g.vehicle.loaded_bags==g.vehicle.cargo_capacity
		var unique:Dictionary={};var owners_ok:=true;var count_delivered:=0;var reward:=0.0;var floor_bags:=0
		for bag in g.cleanup.bags.values():
			if bag.state=="floor":floor_bags+=1
			if bag.state in ["collector","collector_flying","assistant"]:owners_ok=false
			var units:=0
			for id in bag.ids:
				if unique.has(id) or not g.cleanup.records.has(id):owners_ok=false;continue
				unique[id]=true;units+=int(g.cleanup.records[id].volume)
				if bag.state=="delivered":
					count_delivered+=1;reward+=float(g.cleanup.records[id].reward)
					owners_ok=owners_ok and g.cleanup.records[id].state=="delivered"
			owners_ok=owners_ok and units==int(bag.units) and units<=g.cleanup.capacity
		ck(stats.woke.size()==9 and g.combat_helpers.all(func(w):return w.kills>0) and g.cleanup.collectors.all(func(w):return w.collected_rods>0) and g.cleanup.assistants.all(func(w):return w.completed_trips>0),"all nine wake and perform their own actual role")
		ck(full and floor_bags>0 and g.cleanup.assistants.all(func(w):return w.cargo.is_empty()),"full truck leaves excess bags recoverable, no cargo abandonment")
		ck(owners_ok and count_delivered==g.cleanup.delivered and is_equal_approx(reward,g.cleanup.delivered_reward) and is_equal_approx(wallet,Profile.coins),"unique per-worker manifests and delivered-only reward")
		ck(stats.ramps.size()>0 and stats.bad==0 and stats.jumps==0 and stats.contacts==0,"actual shared stairs, no body contact or teleport")
		ck(everyone(),"all helpers return to separate parking slots after work")
		print("MULTI METRICS slots=",workers.size()," wake=",stats.woke.size()," ramps=",stats.ramps.size()," min_gap=",stats.min_gap," contacts=",stats.contacts," jumps=",stats.jumps," delivered=",count_delivered," floor_bags=",floor_bags," kills=",g.combat_helpers.map(func(w):return w.kills)," collects=",g.cleanup.collectors.map(func(w):return w.collected_rods)," trips=",g.cleanup.assistants.map(func(w):return w.completed_trips))
		for w in workers:w.set_physics_process(false)
		g.player.resume_inputs()
		await H.depart(g)
	# The previous full truck reached capacity before a third-role basement
	# trip was needed. Exercise that actual three-stage cellar errand
	# separately with all nine enabled and a new empty truck.
	await begin(3)
	for rat in get_tree().get_nodes_in_group("rats"):rat.queue_free()
	await ticks(3)
	var cellar_team:=crew()
	var cellar_stats:=new_stats()
	var target_id:=make_rat(Vector3(8.2,-3.25,-5.7),"common",false)
	make_rat(Vector3(8.20,-3.25,-5.9),"mouse",true)
	make_rat(Vector3(8.25,-3.25,-5.5),"common",true)
	for i in 12500:
		await ticks(1);audit(cellar_team,cellar_stats)
		if everyone() and i>300 and g.cleanup.delivered==3:break
	var route_roles:Dictionary={}
	for w in cellar_stats.ramps:
		route_roles["transport" if w in g.cleanup.assistants else ("collector" if w in g.cleanup.collectors else "combat")]=true
	ck(route_roles.size()==3 and g.cleanup.delivered==3 and g.cleanup.records.get(target_id,{}).get("state","")=="delivered","all three roles physically traverse cellar in a nine-helper mission")
	ck(everyone() and cellar_stats.jumps==0 and cellar_stats.bad==0 and cellar_stats.contacts==0,"cellar teamwork completes, all nine return without contacts")
	for w in cellar_team:w.set_physics_process(false)
	g.player.resume_inputs()
	await H.depart(g)
	# Real infestation with all helpers and no NPC replacement shortcuts.
	Profile.redeem_secret_code("RKALL")
	await begin(3,4)
	var population:=get_tree().get_nodes_in_group("rats").size()
	var workers:=crew()
	var stats:=new_stats()
	var ai_plans:=0
	var started:=Time.get_ticks_msec()
	var max_indoor:=0
	for i in 480:
		await ticks(1);audit(workers,stats)
		max_indoor=maxi(max_indoor,g.cleanup.helper_navigation.active_indoor_count())
	for rat in get_tree().get_nodes_in_group("rats"):
		if is_instance_valid(rat):ai_plans+=rat.explore.plans+rat.escape.escapes
	ck(population==200 and workers.size()==9 and ai_plans>0,"real infestation keeps 200-NPC AI and all nine helpers active")
	ck(stats.jumps==0 and stats.bad==0 and stats.contacts==0 and max_indoor<=2,"large population helper traffic stays on physical supports")
	print("MULTI DENSITY population=",population," plans=",ai_plans," indoor_peak=",max_indoor," wall_ms=",Time.get_ticks_msec()-started)
	print("RK MULTI WORKERS ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
