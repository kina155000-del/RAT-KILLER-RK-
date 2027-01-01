extends Node
const Helper=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if ok:print("PASS ",label)
	else:
		fails+=1
		push_error("FAIL: "+label)
func _ready()->void:call_deferred("run")
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame

func rat_at(point:Vector3,species:String="common")->RKRat:
	var rat:=RKRat.new()
	game.world.add_child(rat)
	rat.global_position=point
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

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":
		get_tree().quit(2);return
	Profile.coins=30000
	Profile.quality=0
	Profile.violence=0
	check(Profile.equipment_value("collector")==0,"old profiles have no collector by default")
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.show_shop()
	await get_tree().process_frame
	var catalog:RKShopCatalog=game.screen.get_node("ShopCatalog")
	for id in ["collector","assistant"]:
		var index:=0
		for i in catalog.entries.size():
			if catalog.entries[i].id==id:index=i
		catalog._select(index)
		await get_tree().process_frame
		var model:=catalog.display_model.get_child(0)
		check(model.get_meta("rk_robot_art","")==("collector" if id=="collector" else "logistics") and model.find_children("*","MeshInstance3D",true,false).size()>12,"distinct actual 3D catalog art "+id)
		var wallet:float =Profile.coins
		for level in range(1,4):
			catalog.action.pressed.emit()
			await get_tree().process_frame
			wallet-=RKRules.equipment_upgrades()[id].costs[level-1]
			check(Profile.equipment_level(id)==level+1 and Profile.coins==wallet,"real catalog button buys tier "+id+" "+str(level))
		check(catalog.action.disabled and not Profile.upgrade_equipment(id),"purchase cap "+id)
	check(Profile.load_profile() and Profile.equipment_value("collector")==3 and Profile.equipment_value("assistant")==3,"independent upgrades persist")
	game.show_lobby()
	await get_tree().process_frame
	game.mode=0
	game.duration=600
	game.start_match()
	await Helper.arrival(game)
	for rat in get_tree().get_nodes_in_group("rats"):rat.queue_free()
	await ticks(3)
	var clean:RKCleanup=game.cleanup
	var robot=clean.collector
	var carrier=clean.assistant
	check(is_instance_valid(robot) and is_instance_valid(carrier) and robot!=carrier and robot.navigation==carrier.navigation,"both independent robots at actual mission arrival share one navigation graph")
	robot.set_physics_process(false)
	carrier.set_physics_process(false)
	check(robot.body_art.get_meta("rk_robot_art","")=="collector" and carrier.body_art.get_meta("rk_robot_art","")=="logistics","actual models are the same distinct showroom geometry")
	check(robot.wheels.size()==4 and carrier.wheels.size()==6 and not robot.navigation.prepared,"visible animated wheels; lazy shared graph")
	var wallet:float =Profile.coins
	var near:=Vector3(0,.04,15.1)
	robot.global_position=near+Vector3(.65,.08,0)
	await ticks(2)
	var live:=rat_at(near+Vector3(.2,0,.1))
	var live_id:=live.get_instance_id()
	check(not clean.collector_reachable(live_id,robot) and clean.collector_pickup(live_id,robot)==0 and not live.dead,"collector never attacks or collects a living rodent")
	var ids:Array[int]=[]
	for i in 6:
		ids.append(defeated(near+Vector3(float(i%3)*.09,0,float(i/3)*.10)))
	var first_id:=ids[0]
	check(clean.collector_pickup(first_id,carrier)==0 and clean.collector_pickup(first_id,game.player)==0,"only dedicated collector can use collector ledger API")
	check(not clean.collector_drop_safe(Vector3.INF,0),"nonfinite drop query rejected before physics")
	robot.set_physics_process(true)
	var saw_flight:=false
	var obstruction:StaticBody3D
	var reserved:=false
	var recovered:=false
	var obstacle_added:=false
	for i in 1600:
		await get_tree().physics_frame
		for id in clean.flying:
			var flight:Dictionary=clean.flying[id]
			if not flight.get("collector",false):continue
			saw_flight=true
			if not obstacle_added:
				obstacle_added=true
				reserved=not clean.bag_space_clear(flight.target)
				# A new solid obstacle intrudes after release. The real physics
				# contact must restore the same manifest, then permit a retry.
				obstruction=StaticBody3D.new()
				obstruction.collision_layer=1
				game.world.add_child(obstruction)
				obstruction.global_position=flight.target+Vector3.UP*.45
				var shape:=CollisionShape3D.new()
				var box:=BoxShape3D.new()
				box.size=Vector3(.54,.90,.54)
				shape.shape=box
				obstruction.add_child(shape)
		if is_instance_valid(obstruction) and robot.active_bag!=0 and robot.pending_bag==0:
			recovered=clean.bags[robot.active_bag].state=="collector" and clean.bags[robot.active_bag].units==12 and clean.delivered==0
			obstruction.queue_free()
			obstruction=null
		if robot.dropped_bags>=1:break
	check(reserved,"in-flight target reserved against competing floor bags")
	check(recovered,"new obstruction restores full manifest and allows real retry")
	print("COLLECTOR near ",robot.global_position," bags=",clean.bags.size()," collected=",robot.collected_rods," dropped=",robot.dropped_bags)
	check(robot.collected_rods==6 and saw_flight and robot.dropped_bags==1,"six common rodents packed into one full bag and visibly thrown")
	check(clean.bags.size()==1 and clean.bags[1].units==12 and clean.bags[1].state=="floor" and clean.bags[1].ids.size()==6,"exact one full reusable manifest")
	check(clean.collector_pickup(first_id,robot)==0 and not clean.records.has(live_id),"duplicate and living records denied")
	check(clean.delivered==0 and Profile.cargo_delivered==0 and Profile.coins==wallet,"collector does not deliver or credit coins")
	live.queue_free()
	# Drop one partially filled mixed-size bag behind the main door.
	game.stage.doors.entrada.target_open=true
	await ticks(35)
	ids.append(defeated(Vector3(.35,.04,5.45),"mouse"))
	ids.append(defeated(Vector3(.65,.04,5.45),"tank"))
	game.stage.doors.entrada.target_open=false
	await ticks(35)
	# Actual basement stair route. Collector should not teleport or bridge floors.
	ids.append(defeated(Vector3(9.23,-3.25,-5.22),"common"))
	var crossed:=false
	var opened:=false
	for i in 6000:
		await get_tree().physics_frame
		crossed=crossed or robot.global_position.y<-2.0
		opened=opened or game.stage.doors.entrada.target_open
		if i%600==0:print("COLLECTOR TRACE ",i," ",robot.global_position," target=",robot.target_id," path=",robot.path_index,"/",robot.path.size()," bag=",robot.active_bag," dropped=",robot.dropped_bags)
		if robot.collected_rods==ids.size() and robot.active_bag==0 and robot.pending_bag==0:break
	check(opened and crossed and robot.collected_rods==ids.size(),"real door and basement stair traversal with collection")
	var manifest:Array[int]=[]
	var sound:=true
	for bag in clean.bags.values():
		sound=sound and bag.state=="floor" and int(bag.units)<=clean.capacity
		var amount:=0
		for id in bag.ids:
			sound=sound and id not in manifest and clean.records[id].state=="bag"
			manifest.append(id);amount+=int(clean.records[id].volume)
		sound=sound and amount==bag.units
	check(sound and manifest.size()==ids.size(),"full/partial capacity and no lost or duplicate records")
	check(clean.delivered==0 and clean.hand.is_empty() and Profile.cargo_reward==0.0,"remaining floor bags still unpaid")
	# Let transport worker independently fetch the actual bags the collector left.
	carrier.set_physics_process(true)
	for i in 7800:
		await get_tree().physics_frame
		if i%900==0:print("TRANSPORT TRACE ",i," ",carrier.global_position," ",carrier.destination," cargo=",carrier.cargo," delivered=",clean.delivered)
		if clean.delivered==ids.size():break
	check(clean.delivered==ids.size() and clean.assisted_bags==clean.bags.size() and Profile.cargo_delivered==ids.size(),"cooperative transport delivers collector's real floor bags")
	check(is_equal_approx(clean.delivered_reward,27.5) and Profile.coins==wallet,"exact delivered-only reward before departure")
	check(not clean.assistant_busy() and robot.active_bag==0 and robot.pending_bag==0,"both robot manifests clear")
	await Helper.depart(game)
	check(is_equal_approx(Profile.coins,wallet+27.5) and Profile.load_profile() and is_equal_approx(Profile.coins,wallet+27.5),"actual departure and reload pay exactly once")
	print("RK COLLECTOR ROBOT ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
