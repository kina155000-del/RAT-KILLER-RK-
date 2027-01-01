extends Node
# Actual game physics and scene; controlled initial fixtures only. Every
# monitored crossing uses the production graph, movement and collision.
const Helper=preload("res://tests/mission_helper.gd")
const TOP:=Vector3(4.40,.035,-6.8)
const LOWER_POINTS=[Vector3(8.95,-3.215,-7.85),Vector3(8.2,-3.215,-6.0),Vector3(4.65,-3.215,-6.95)]
var game:Node
var checks:=0
var fails:=0

func _ready()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if ok:print("PASS ",label)
	else:
		fails+=1
		push_error("FAIL: "+label)
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
func crew()->Array[Node3D]:
	return [game.cleanup.assistant,game.cleanup.collector,game.combat_helper]

func begin(tier:int,capacity_max:bool=false)->void:
	for id in ["assistant","collector","combat_assistant"]:Profile.equipment[id]=tier+1
	if capacity_max:
		Profile.equipment["bag"]=RKRules.equipment_upgrades().bag.values.size()
		Profile.equipment["truck"]=RKRules.equipment_upgrades().truck.values.size()
	game.mode=0;game.duration=600;game.difficulty=0
	game.open_match_setup()
	game.request_match()
	for i in 5:await get_tree().process_frame
	assert(game.state=="arrival")
	await Helper.arrival(game)
	for rat in get_tree().get_nodes_in_group("rats"):rat.queue_free()
	for robot in crew():robot.set_physics_process(false)
	await ticks(3)

func prepare_graph(nav:RefCounted)->void:
	while not nav.prepared:
		nav.prepare_step(128)
		await ticks(1)

func assign_path(robot:Node3D,route:PackedVector3Array)->void:
	robot.path=route.duplicate()
	if robot==game.combat_helper:
		robot.target=null;robot.waypoint=0;robot.think_clock=1000;robot.plan_clock=1000
	elif robot==game.cleanup.collector:
		robot.target_id=-1;robot.path_index=0;robot.blocked_time=0;robot.action_delay=0
	else:
		robot.destination="truck";robot.target_id=0;robot.path_index=0;robot.blocked_time=0;robot.action_delay=0

func traverse(robot:Node3D,nav:RefCounted,from:Vector3,to:Vector3)->Dictionary:
	var route:PackedVector3Array=nav.route(from,to)
	if route.is_empty():return {"ok":false,"why":"no route"}
	var legal:=true
	var stair_nodes:=0
	for i in route.size():
		if nav.on_ramp(route[i]):stair_nodes+=1
		if i>0:legal=legal and nav._stair_connection(route[i-1],route[i])
	if stair_nodes<8:return {"ok":false,"why":"missing physical stairs"}
	robot.global_position=route[0]+Vector3.UP*.035
	robot.velocity=Vector3.ZERO
	await ticks(2)
	assign_path(robot,route)
	robot.set_physics_process(true)
	var last:Vector3=robot.global_position
	var longest:=0
	var stall:=0
	var safe:=true
	var ramp_frames:=0
	var tilt_seen:=false
	for frame in 1400:
		await ticks(1)
		var p:Vector3=robot.global_position
		var gap:=p.distance_to(last)
		safe=safe and gap<=float(robot.spec.speed)/60.0*1.65+.06
		if nav.on_ramp(p):
			ramp_frames+=1
			safe=safe and absf(p.z-RKBasement.stair_z())<.44 and absf(p.y-game.stage.basement.stair_surface(p.x))<.14
			var art:Node3D=robot.art if robot==game.combat_helper else robot.body_art
			if robot!=game.cleanup.assistant or robot.tier==3:tilt_seen=tilt_seen or absf(art.global_basis.y.x)>.18
		if gap<.002:stall+=1;longest=maxi(longest,stall)
		else:stall=0
		last=p
		if p.distance_to(route[-1])<.18:break
		if stall>180 or robot.path.is_empty():break
	robot.set_physics_process(false)
	var reached:bool=robot.global_position.distance_to(route[-1])<.18
	var wheels_ok:bool=tilt_seen if robot!=game.cleanup.assistant or robot.tier==3 else true
	return {"ok":legal and reached and safe and longest<30 and ramp_frames>10 and wheels_ok,"reached":reached,"safe":safe,"stall":longest,"ramp":ramp_frames,"tilt":tilt_seen,"position":robot.global_position,"goal":route[-1]}

func test_opposed_traffic(robots:Array[Node3D],nav:RefCounted)->void:
	var origins:=[Vector3(3.2,.035,-6.8),Vector3(2.4,.035,-6.8),Vector3(9.2,-3.215,-5.2)]
	var goals:=[Vector3(8.0,-3.215,-8.0),Vector3(8.0,-3.215,-5.6),Vector3(3.6,.035,-6.8)]
	var routes:Array[PackedVector3Array]=[]
	for i in 3:
		var route:PackedVector3Array=nav.route(origins[i],goals[i])
		assert(not route.is_empty())
		routes.append(route)
		robots[i].global_position=route[0]+Vector3.UP*.035
		robots[i].velocity=Vector3.ZERO
	await ticks(2)
	for i in 3:
		assign_path(robots[i],routes[i])
		robots[i].set_physics_process(true)
	var arrived:=[false,false,false]
	var simultaneous:=0
	var opposite_wait:=false
	var old_waits:int=nav.stair_wait_count
	for frame in 2400:
		await ticks(1)
		var inside:=0
		for i in 3:
			var robot:=robots[i]
			if nav.on_ramp(robot.global_position):
				inside+=1
				if i<2 and robots[2].global_position.y<-2.8 and nav._approaching_stair(robots[2].global_position,robots[2].path,robots[2].waypoint):opposite_wait=true
				if i==2:
					for j in 2:
						if robots[j].global_position.y>-.2 and nav._approaching_stair(robots[j].global_position,robots[j].path,robots[j].path_index):opposite_wait=true
			arrived[i]=arrived[i] or robot.global_position.distance_to(routes[i][-1])<.20
		simultaneous=maxi(simultaneous,inside)
		if arrived==[true,true,true]:break
	for robot in robots:robot.set_physics_process(false)
	print("OPPOSED TRACE arrived=",arrived," max_ramp=",simultaneous," opposite=",opposite_wait," waits=",nav.stair_wait_count-old_waits)
	check(arrived==[true,true,true] and opposite_wait and simultaneous==1 and nav.stair_wait_count>old_waits,"two descending and one ascending simultaneously queue without overlap or starvation")

func test_lease(nav:RefCounted)->void:
	var route:PackedVector3Array=nav.route(Vector3(4.4,.035,-6.8),LOWER_POINTS[0])
	assert(not route.is_empty())
	var owner:=CharacterBody3D.new()
	game.world.add_child(owner);owner.global_position=route[0]
	owner.set_physics_process(true)
	var waiter:=CharacterBody3D.new()
	game.world.add_child(waiter);waiter.global_position=route[0]
	waiter.set_physics_process(true)
	check(not nav.stair_wait(owner,route,0) and nav.stair_wait(waiter,route,0),"first actual approach owns token; second waits")
	owner.set_physics_process(false)
	check(not nav.stair_wait(waiter,route,0) and nav._owner()==waiter,"disabled owner releases reservation")
	waiter.queue_free();await ticks(2)
	owner.set_physics_process(true)
	check(not nav.stair_wait(owner,route,0) and nav._owner()==owner,"freed owner releases reservation")
	# Owner is still processing but stationary on the approach; never let
	# this hold the unused lane forever. The real slope itself is exempt.
	await ticks(245)
	var replacement:=CharacterBody3D.new();game.world.add_child(replacement);replacement.global_position=route[0];replacement.set_physics_process(true)
	check(not nav.stair_wait(replacement,route,0) and nav._owner()==replacement and nav.stair_timeout_count>0,"stationary blocked approach lease expires fairly")
	nav.release_stair(replacement);nav.release_stair(owner)
	owner.queue_free();replacement.queue_free()
	await ticks(2)
	check(nav._owner()==null and nav.stair_queue.is_empty(),"explicit departure release clears token and queue")

func rat_at(point:Vector3,species:String="common")->RKRat:
	var rat:=RKRat.new()
	game.world.add_child(rat);rat.global_position=point
	rat.setup(species,game.stage,game.player,1.0)
	rat.set_physics_process(false)
	rat.impact_fx=game.cleanup.effects
	rat.add_to_group("rats")
	game.active_rats+=1
	rat.eliminated.connect(game.on_rat_eliminated)
	return rat

func defeated(point:Vector3,species:String="common")->int:
	var rat:=rat_at(point,species)
	var id:=rat.get_instance_id()
	rat.hit(999)
	return id

func make_full_bag(point:Vector3)->int:
	game.player.global_position=point+Vector3(0,.12,.55)
	await ticks(2)
	var clean:RKCleanup=game.cleanup
	for i in 8:
		var id:=defeated(point,"tank")
		if not clean.collect(id):return 0
	var id:int=clean.carried
	Helper.aim(game,point)
	if not clean.drop():return 0
	return id

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0;Profile.violence=0;Profile.coins=100000
	game=load("res://main.tscn").instantiate();add_child(game);await ticks(2)
	# All three tiers, each worker and each direction from real lower
	# locations beside both stair edges and underneath the slope.
	for tier in range(1,4):
		await begin(tier)
		var robots:=crew()
		var nav:RefCounted=robots[0].navigation
		check(nav==robots[1].navigation and nav==robots[2].navigation,"one shared route graph tier "+str(tier))
		await prepare_graph(nav)
		var safe_graph:=true
		var ramp_nodes:=0
		for id in nav.graph.get_point_ids():
			var at:Vector3=nav.graph.get_point_position(id)
			if not nav.on_ramp(at):continue
			ramp_nodes+=1
			safe_graph=safe_graph and absf(at.z-RKBasement.stair_z())<.20
			for other in nav.graph.get_point_connections(id):
				safe_graph=safe_graph and nav._stair_connection(at,nav.graph.get_point_position(other))
		check(safe_graph and ramp_nodes==10,"actual ramp graph has one central row and only true end connections tier "+str(tier))
		for robot in robots:
			for lower:Vector3 in LOWER_POINTS:
				for reverse in [false,true]:
					var result:=await traverse(robot,nav,lower if reverse else TOP,TOP if reverse else lower)
					print("STAIR TRACE tier=",tier," ",robot.name," up=",reverse," target=",lower," ",result)
					check(result.ok,"tier %d %s %s from %s" % [tier,robot.name,"up" if reverse else "down",str(lower)])
		if tier==3:
			await test_opposed_traffic(robots,nav)
			await test_lease(nav)
		for robot in robots:robot.set_physics_process(false)
		await Helper.depart(game)
	# Real partial bag on the lower floor. Introduce a solid temporary
	# obstruction AFTER the rover enters the upward ramp, then remove it
	# only after the production watchdog retreats carrying the same bag.
	await begin(3)
	game.spawn_cooldown=100000.0
	var test_carrier=game.cleanup.assistant
	var test_clean:RKCleanup=game.cleanup
	var test_nav:RefCounted=test_carrier.navigation
	await prepare_graph(test_nav)
	var blocked_point:=Vector3(9.23,-3.25,-5.22)
	game.player.global_position=Vector3(9.23,-3.13,-4.42)
	await ticks(2)
	var record:=defeated(blocked_point)
	assert(test_clean.collect(record))
	var bag_id:int=test_clean.carried
	Helper.aim(game,blocked_point);assert(test_clean.drop())
	assert(float(test_clean.bags[bag_id].position.y)<-2.9)
	game.player.global_position=Vector3(0,.12,8.7)
	test_carrier.set_physics_process(true)
	var obstruction:StaticBody3D
	var added:=false
	var backed_off:=false
	var test_wallet:float =Profile.coins
	for i in 4800:
		await ticks(1)
		if not added and test_carrier.cargo.size()==1:
			added=true
			obstruction=StaticBody3D.new()
			obstruction.collision_layer=1
			game.world.add_child(obstruction)
			obstruction.global_position=Vector3(7.4,game.stage.basement.stair_surface(7.4)+.8,RKBasement.stair_z())
			var collision:=CollisionShape3D.new()
			var box:=BoxShape3D.new();box.size=Vector3(.22,1.6,1.15)
			collision.shape=box;obstruction.add_child(collision)
		if is_instance_valid(obstruction) and test_carrier.destination=="stair_exit":
			print("OBSTRUCTION retreat ",i," ",test_carrier.global_position," cargo=",test_carrier.cargo)
			backed_off=test_carrier.cargo.size()==1 and test_clean.bags[bag_id].state=="assistant" and test_clean.delivered==0
			obstruction.queue_free();obstruction=null
		if i%300==0:print("OBSTRUCTION TRACE ",i," position=",test_carrier.global_position," added=",added," destination=",test_carrier.destination," cargo=",test_carrier.cargo," blocked=",test_carrier.blocked_time)
		if test_clean.delivered==1:break
	print("OBSTRUCTION RESULT added=",added," backed_off=",backed_off," delivered=",test_clean.delivered)
	check(added and backed_off,"real blocked slope triggers physical retreat with same carried partial manifest")
	check(test_clean.delivered==1 and test_clean.bags[bag_id].state=="delivered" and Profile.cargo_delivered==1 and Profile.coins==test_wallet,"after obstruction removed rover retries and delivers once without early payout")
	await Helper.depart(game)
	check(Profile.coins==test_wallet+1.0 and test_nav._owner()==null and test_nav.stair_queue.is_empty(),"departure releases navigation reservation and pays recovered bag once")

	# Full upgraded bag volume, five real bags simultaneously, and all
	# three workers autonomously perform their own jobs across both floors.
	await begin(3,true)
	game.spawn_cooldown=100000.0
	game.respawn_queue=0
	game.respawn_floors.clear()
	var robots:=crew()
	var carrier=game.cleanup.assistant
	var collector=game.cleanup.collector
	var combat=game.combat_helper
	var clean:RKCleanup=game.cleanup
	var nav:RefCounted=carrier.navigation
	var initial_ids:Array[int]=[]
	for point:Vector3 in [Vector3(6.0,-3.25,-1.7),Vector3(6.0,-3.25,-.6),Vector3(6.0,-3.25,.5),Vector3(6.0,-3.25,1.6),Vector3(5.6,-3.25,2.5)]:
		var id:=await make_full_bag(point)
		if id!=0:initial_ids.append(id)
	check(initial_ids.size()==5 and clean.capacity==48 and clean.hand.is_empty(),"five real max-volume lower-floor bags")
	if initial_ids.size()!=5:get_tree().quit(1);return
	var all_full:=true
	for id in initial_ids:all_full=all_full and clean.bags[id].units==48 and clean.bags[id].state=="floor" and float(clean.bags[id].position.y)<-3.0
	check(all_full,"five complete floor manifests of eight tank rodents apiece")
	defeated(Vector3(9.23,-3.25,-5.22))
	defeated(Vector3(7.25,-3.25,-7.95))
	var living:=rat_at(Vector3(6.3,-3.25,1.0))
	living.hp=int(combat.spec.damage)
	game.player.global_position=Vector3(0,.12,8.7)
	await ticks(3)
	var wallet:float =Profile.coins
	var previous:Array[Vector3]=[]
	var descended:=[false,false,false];var ascended:=[false,false,false]
	for robot in robots:
		previous.append(robot.global_position)
		robot.set_physics_process(true)
	var max_on_ramp:=0
	var step_safe:=true
	var max_load:=0
	var carrying_up:=false
	var cargo_art_clear:=true
	var cargo_samples:=0
	var partial_seen:=false
	var added_upper:=false
	var upper_combat_spawned:=false
	var times:Array[float]=[]
	var total_frames:=0
	for i in 9000:
		var started:=Time.get_ticks_usec()
		await ticks(1)
		if i>600 and i%3==0:times.append(float(Time.get_ticks_usec()-started)/1000.0)
		var slope_count:=0
		for j in robots.size():
			var robot:=robots[j]
			var p:Vector3=robot.global_position
			step_safe=step_safe and p.distance_to(previous[j])<=float(robot.spec.speed)/60.0*1.65+.06
			previous[j]=p
			if p.y<-2.8:descended[j]=true
			if descended[j] and p.y>-.20:ascended[j]=true
			if nav.on_ramp(p):
				slope_count+=1
				step_safe=step_safe and absf(p.z-RKBasement.stair_z())<.44 and absf(p.y-game.stage.basement.stair_surface(p.x))<.14
		max_on_ramp=maxi(max_on_ramp,slope_count)
		max_load=maxi(max_load,carrier.cargo.size())
		if nav.on_ramp(carrier.global_position) and carrier.cargo.size()==5:
			carrying_up=true
			if i%5==0:
				cargo_samples+=1
				for mesh:MeshInstance3D in carrier.body_art.find_children("*","MeshInstance3D",true,false):
					var bounds:AABB=mesh.global_transform*mesh.get_aabb()
					cargo_art_clear=cargo_art_clear and bounds.position.z>=RKBasement.stair_z()-.74 and bounds.end.z<=RKBasement.stair_z()+.74
		for bag in clean.bags.values():
			if int(bag.units)<clean.capacity and bag.state in ["floor","assistant","delivered"]:partial_seen=true
		if not added_upper and descended[1] and collector.dropped_bags>0:
			defeated(Vector3(3.6,.035,-6.8));added_upper=true
		if not upper_combat_spawned and descended[2] and combat.kills>0:
			var upper:=rat_at(Vector3(3.4,.035,-6.8));upper.hp=int(combat.spec.damage)
			upper_combat_spawned=true
		total_frames=i+1
		if i%600==0:print("CREW STAIR TRACE ",i," positions=",previous," down=",descended," up=",ascended," cargo=",carrier.cargo.size()," delivered=",clean.delivered," collector=",collector.collected_rods," combat=",combat.kills," gate=",nav._owner()," waits=",nav.stair_wait_count)
		if clean.delivered==45 and ascended[0] and ascended[1] and ascended[2] and combat.kills==2:break
	times.sort()
	var p95:=times[mini(times.size()-1,int(times.size()*.95))] if not times.is_empty() else 0.0
	print("RK STAIRS CREW frames=",total_frames," p95_headless_ms=",p95," max_ramp=",max_on_ramp," max_load=",max_load," delivered=",clean.delivered," down=",descended," up=",ascended," waits=",nav.stair_wait_count)
	check(descended==[true,true,true] and ascended==[true,true,true],"all three autonomous helpers descend and ascend during one real contract")
	check(max_on_ramp==1 and nav.stair_wait_count>0 and step_safe,"busy stair stays single-file with no teleport or rail clipping")
	check(max_load==5 and carrying_up and cargo_art_clear and cargo_samples>5,"actual transport climbs stair carrying five filled bags with real visual rail clearance")
	check(partial_seen and added_upper and upper_combat_spawned and collector.collected_rods==5 and combat.kills==2,"collector handles partial bags and both floors; combat animation serves existing gameplay")
	var ids:Dictionary={};var ledger_ok:=true
	for bag in clean.bags.values():
		ledger_ok=ledger_ok and bag.state=="delivered" and int(bag.units)<=clean.capacity
		for id in bag.ids:
			ledger_ok=ledger_ok and not ids.has(id) and clean.records[id].state=="delivered"
			ids[id]=true
	check(ledger_ok and ids.size()==45 and clean.delivered==45 and Profile.cargo_delivered==45,"unique manifests and exact durable delivery of all 45 test records")
	check(Profile.coins==wallet and is_equal_approx(clean.delivered_reward,805.0) and is_equal_approx(Profile.cargo_reward,805.0),"no early reward; exact delivered-only checkpoint")
	await Helper.depart(game)
	check(is_equal_approx(Profile.coins,wallet+805.0) and Profile.load_profile() and is_equal_approx(Profile.coins,wallet+805.0),"actual departure and reload pay exactly once")
	print("RK ROBOT STAIRS ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
