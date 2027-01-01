extends Node
const Helper=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
func _ready()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS: " if ok else "FAIL: ",label)
	if not ok:fails+=1
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
func rat_at(id:String,p:Vector3,index:int)->RKRat:
	var r:=RKRat.new();game.world.add_child(r)
	r.position=p;r.setup(id,game.stage,game.player,1.0)
	r.rng.seed=520+index*89
	r.direction=Vector3.FORWARD
	r.explore.planning_clock=.10+index*.04
	r.escape.awareness_clock=.1
	r.ground_probe_clock=.25
	r.add_to_group("rats")
	return r

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0;Profile.violence=0;Profile.coins=100000
	for id in ["assistant","collector","combat_assistant"]:Profile.equipment[id]=4
	game=load("res://main.tscn").instantiate();add_child(game);await ticks(2)
	game.mode=1;game.duration=600;game.difficulty=0
	game.open_match_setup();game.request_match()
	for i in 5:await get_tree().process_frame
	check(game.state=="arrival","actual mission setup and arrival")
	await Helper.arrival(game)
	for r in get_tree().get_nodes_in_group("rats"):r.queue_free()
	var robots=[game.cleanup.assistant,game.cleanup.collector,game.combat_helper]
	check(robots.all(func(r):return is_instance_valid(r)),"all three real helpers coexist")
	for robot in robots:robot.set_physics_process(false)
	for d in game.stage.doors.values():d.target_open=true
	game.player.suspend();game.player.global_position=Vector3(0,40,0)
	await ticks(32)
	var rats:Array[RKRat]=[]
	var origin:Array[bool]=[]
	for species in RKRules.species():
		for lower in [false,true]:
			var r:=rat_at(species,Vector3(9.23,-3.25,-5.22) if lower else Vector3(4.35,0,-6.95),rats.size())
			rats.append(r);origin.append(lower)
	var history:Dictionary={}
	var changes:=0;var support_errors:=0;var jumps:=0;var layer_errors:=0;var unsafe_bites:=0;var max_budget:=0
	var slope_frames:=0;var max_step:=0.0;var collision_errors:=0
	var shape:=BoxShape3D.new()
	for i in 3600:
		await ticks(1)
		max_budget=maxi(max_budget,int(game.stage.get_meta("rat_explore_count",0)))
		for r in rats:
			var p:=r.global_position
			if history.has(r):
				max_step=maxf(max_step,p.distance_to(history[r]))
				if p.distance_to(history[r])>.23:jumps+=1
			history[r]=p
			if r.stairs.active:
				slope_frames+=1
				if not r.stairs.supported(p):support_errors+=1
				if r.visual_floor_layer!=3:layer_errors+=1
				if i%12==0:
					shape.size=Vector3(.55,.43,.82)*float(r.data.size)*.80
					var q:=PhysicsShapeQueryParameters3D.new()
					q.shape=shape;q.transform=Transform3D(r.global_basis,p+Vector3.UP*.24*float(r.data.size));q.collision_mask=1
					if not get_viewport().world_3d.direct_space_state.intersect_shape(q,1).is_empty():collision_errors+=1
			else:
				if absf(p.y-r.vertical.floor_y())>.07:support_errors+=1
				if r.visual_floor_layer!=(2 if r.basement_level else 1):layer_errors+=1
			if absf(p.y-game.player.global_position.y)>2 and r.can_bite_player():unsafe_bites+=1
	for i in rats.size():
		var r:=rats[i]
		var traversed:bool=(r.stairs.up_count>0 if origin[i] else r.stairs.down_count>0)
		changes+=r.stairs.up_count+r.stairs.down_count
		check(traversed,"%s chooses natural %s crossing"%[r.species,"ascending" if origin[i] else "descending"])
		print("RODENT ",r.species," initial_lower=",origin[i]," up=",r.stairs.up_count," down=",r.stairs.down_count," retreat=",r.stairs.failed_count," plans=",r.explore.plans)
	check(changes>=14 and changes<42 and slope_frames>1000,"regular but not constant cross-storey roaming")
	check(support_errors==0 and jumps==0,"no unsupported floor position or teleport")
	check(layer_errors==0,"render floor layer follows actual transition")
	check(collision_errors==0,"real swept collision box stays outside stair solids")
	check(unsafe_bites==0,"no cross-floor bite")
	check(max_budget<=1,"existing per-frame calm routing budget preserved")
	print("STAIR METRICS changes=",changes," physical_frames=",slope_frames," max_step=",max_step," support_errors=",support_errors," collision_errors=",collision_errors," layer_errors=",layer_errors)
	# A closed bodega door still prevents a route from the adjacent room.
	var nav:RefCounted=game.stage.rat_navigation
	var size:float=RKRules.species().common.size
	var before:Array=nav.cross_floor_route(Vector3(.35,0,-6.95),nav.other_floor_goal(false),size)
	var store:Node=game.stage.doors.get("storage")
	if store==null:
		for id in game.stage.doors:
			if "cellar" in str(id) or "storage" in str(id) or "bodega" in str(id):store=game.stage.doors[id];break
	if store!=null:store.target_open=false
	await ticks(35)
	var after:Array=nav.cross_floor_route(Vector3(.35,0,-6.95),nav.other_floor_goal(false),size)
	var door_safe:=not before.is_empty() and store!=null and (after.is_empty() or after.size()>before.size())
	var prev:=Vector3(.35,0,-6.95)
	for point:Vector3 in after:
		if prev.y!=point.y:break
		if not nav.segment_clear(prev,point,size,true):door_safe=false
		prev=point
	check(door_safe,"closed cellar door forces alternate clear paths instead of crossing leaf")
	# Explicit second fixture exercises the same physical route with the
	# three production robot controllers traveling simultaneously.
	for r in rats:r.queue_free()
	rats.clear()
	store.target_open=true
	await ticks(32)
	var robot_nav:RefCounted=robots[0].navigation
	while not robot_nav.prepared:
		robot_nav.prepare_step(128)
		await ticks(1)
	var robot_goals:Array[Vector3]=[]
	for idx in robots.size():
		var bot:Node3D=robots[idx]
		var top:=Vector3(4.4,.035,-6.8)
		var lower:=Vector3(8.2,-3.215,-6.0)
		var target:Vector3=lower if idx!=1 else top
		var route:PackedVector3Array=robot_nav.route(top if idx!=1 else lower,target)
		if route.is_empty():check(false,"robot path exists");get_tree().quit(1);return
		bot.global_position=route[0]+Vector3.UP*.035
		bot.velocity=Vector3.ZERO
		bot.path=route.duplicate()
		if bot==game.combat_helper:
			bot.target=null;bot.waypoint=0;bot.think_clock=1000;bot.plan_clock=1000
		elif bot==game.cleanup.collector:
			bot.target_id=-1;bot.path_index=0;bot.blocked_time=0;bot.action_delay=0
		else:
			bot.destination="truck";bot.target_id=0;bot.path_index=0;bot.blocked_time=0;bot.action_delay=0
		robot_goals.append(route[-1])
		bot.set_physics_process(true)
	for species in RKRules.species():
		for lower in [false,true]:
			var pos:=Vector3(9.5,-3.25,-5.55) if lower else Vector3(4.4,0,-6.95)
			var r:=rat_at(species,pos,rats.size())
			var dest:Vector3=nav.other_floor_goal(lower)
			r.refuge_path.assign(nav.cross_floor_route(pos,dest,float(r.data.size)))
			r.refuge_point=dest
			r.refuge_is_passage=true
			rats.append(r)
	var bots_reached:Dictionary={}
	var simultaneous:=0
	var crowd_bad:=0
	var crowd_steps:Dictionary={}
	var death_tested:=false
	var corpse_ok:=false
	var dead_rat:RKRat=null
	for i in 1100:
		await ticks(1)
		var bot_on_stairs:=false
		for idx in robots.size():
			var bot:Node3D=robots[idx]
			if robot_nav.on_ramp(bot.global_position):bot_on_stairs=true
			if not bots_reached.has(idx) and bot.global_position.distance_to(robot_goals[idx])<.20:
				bots_reached[idx]=true;bot.set_physics_process(false)
		for r in rats:
			if not is_instance_valid(r) or r.dead:continue
			var p:=r.global_position
			if crowd_steps.has(r) and p.distance_to(crowd_steps[r])>.23:crowd_bad+=1
			crowd_steps[r]=p
			if r.stairs.active:
				if bot_on_stairs:simultaneous+=1
				if not r.stairs.supported(p):crowd_bad+=1
		# One additional NPC gets removed while on the actual sloped support;
		# verify existing cleanup ledger records the location, not other floor.
		if i==180:
			dead_rat=rat_at("common",Vector3(4.4,0,-6.95),77)
			dead_rat.refuge_path.assign(nav.cross_floor_route(dead_rat.position,nav.other_floor_goal(false),float(dead_rat.data.size)))
			dead_rat.refuge_is_passage=true
			dead_rat.refuge_point=nav.other_floor_goal(false)
			dead_rat.eliminated.connect(game.on_rat_eliminated)
			dead_rat.impact_fx=game.cleanup.effects
			game.active_rats+=1
		if not death_tested and is_instance_valid(dead_rat) and dead_rat.stairs.active and dead_rat.position.y<-.7 and dead_rat.position.y>-2.1:
			death_tested=true
			var p:=dead_rat.global_position
			var id:=dead_rat.get_instance_id()
			var wallet:float=Profile.coins
			dead_rat.hit(1000)
			corpse_ok=game.cleanup.records.has(id) and game.cleanup.records[id].state=="floor" and game.cleanup.records[id].position.distance_to(p)<.10 and is_equal_approx(Profile.coins,wallet)
	var crossed:=0
	for i in rats.size():
		var r:=rats[i]
		if (r.stairs.up_count>0 if origin[i] else r.stairs.down_count>0):crossed+=1
	check(crossed==14 and bots_reached.size()==3,"all seven species both directions and all helpers reach actual landings")
	check(simultaneous>30 and crowd_bad==0,"shared stair traffic remains supported without teleport")
	check(death_tested and corpse_ok,"removed NPC on the slope retains real location and no premature reward")
	print("CROWD METRICS crossed=",crossed," robots=",bots_reached.size()," simultaneous=",simultaneous," errors=",crowd_bad)
	print("RK RODENT STAIRS ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
