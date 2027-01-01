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
func rat_at(p:Vector3,id:String="common")->int:
	var rat:=RKRat.new()
	game.world.add_child(rat)
	rat.global_position=p
	rat.setup(id,game.stage,game.player,1.0)
	rat.set_physics_process(false)
	rat.impact_fx=game.cleanup.effects
	rat.add_to_group("rats")
	game.active_rats+=1
	rat.eliminated.connect(game.on_rat_eliminated)
	rat.hit(999)
	return rat.get_instance_id()
func bag_at(point:Vector3,stand:Vector3)->int:
	game.player.global_position=stand
	await ticks(2)
	var id:=rat_at(point)
	if not game.cleanup.collect(id):
		print("BAG PREP collect failed pos=",point," stand=",game.player.global_position)
		return 0
	var bag:int=game.cleanup.carried
	Helper.aim(game,point)
	if not game.cleanup.drop():
		print("BAG PREP drop failed pos=",point," stand=",game.player.global_position," forward=",-game.player.global_basis.z)
		return 0
	return bag
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":
		get_tree().quit(2);return
	Profile.quality=0
	Profile.violence=0
	Profile.coins=10000
	check(Profile.equipment_value("bag")==12 and RKRules.equipment_value("bag",7)==48,"bag capacity remains six to twenty-four units")
	check(Profile.equipment_value("carry")==1 and Profile.equipment_value("assistant")==0,"existing profile starts with one bag and no hired assistant")
	for i in range(1,5):check(Profile.upgrade_equipment("carry",i),"carry purchase "+str(i))
	check(Profile.equipment_value("carry")==5 and not Profile.upgrade_equipment("carry"),"hard carry limit five")
	for i in range(1,4):check(Profile.upgrade_equipment("assistant",i),"assistant evolution "+str(i))
	check(RKRules.assistants()[1].bags==1 and RKRules.assistants()[2].bags==2 and RKRules.assistants()[3].bags==5 and RKRules.assistants()[3].speed>RKRules.assistants()[2].speed and RKRules.assistants()[2].speed>RKRules.assistants()[1].speed,"three distinct speed and batch tiers")
	check(not Profile.upgrade_equipment("assistant") and Profile.upgrade_equipment("handling") and Profile.upgrade_equipment("reach"),"staff cap and additional logistics upgrades")
	var saved:Dictionary =Profile.equipment.duplicate()
	var wallet:float =Profile.coins
	check(Profile.load_profile() and Profile.equipment==saved,"all upgrades survive save/reload")
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.mode=0
	game.duration=600
	game.start_match()
	await Helper.arrival(game)
	var cleanup:RKCleanup=game.cleanup
	var worker=cleanup.assistant
	check(is_instance_valid(worker) and worker.tier==3 and worker.spec.bags==5,"robot instantiated at actual arrival")
	worker.set_physics_process(false)
	game.player.global_position=Vector3(0,.12,8.7)
	await ticks(2)
	var all:=true
	for i in 10:
		var id:=rat_at(Vector3(.35,0,8.0),"tank")
		all=all and cleanup.collect(id)
	check(all and cleanup.hand.size()==5 and cleanup.total_units()==60 and cleanup.load_units()==12,"fills five independent six-unit bags automatically")
	var extra:=rat_at(Vector3(.35,0,8.0),"tank")
	check(not cleanup.collect(extra) and not cleanup.can_pickup() and cleanup.hand.size()==5,"sixth bag denied, corpse remains")
	check(game.player.cargo_speed_factor<1.0 and game.player.cargo_speed_factor>.70,"loaded harness applies bounded movement cost")
	var held:Array[int]=cleanup.hand.duplicate()
	Helper.aim(game,Vector3(0,.2,7.8))
	var dropped:=cleanup.drop()
	check(dropped and cleanup.hand.size()==4 and cleanup.bags[held.back()].state=="floor","drop one bag only")
	var floor_id:int=held.back()
	Helper.aim(game,cleanup.bags[floor_id].position+Vector3.UP*.27)
	game.interact()
	check(cleanup.hand.size()==5 and cleanup.carried==floor_id,"aimed pickup retains four previously held bags")
	Helper.aim(game,Vector3(0,.7,11.2))
	check(cleanup.throw_bag() and cleanup.hand.size()==4 and cleanup.flying.has(floor_id),"throw one bag without releasing others")
	await ticks(180)
	check(cleanup.bags[floor_id].state=="floor" and cleanup.hand.size()==4,"thrown bag lands with its manifest")
	game.player.global_position=game.vehicle.load_position()+Vector3.UP*.12
	await ticks(2)
	Helper.aim_load(game)
	var tmp:=ProjectSettings.globalize_path(Profile.SAVE_PATH+".tmp")
	DirAccess.make_dir_absolute(tmp)
	game.interact()
	check(cleanup.hand.size()==4 and cleanup.delivered==0 and game.vehicle.loaded_bags==0,"failed batch checkpoint preserves all four bags")
	DirAccess.remove_absolute(tmp)
	game.interact()
	check(cleanup.hand.is_empty() and cleanup.delivered==8 and game.vehicle.loaded_bags==4 and Profile.cargo_delivered==8,"one aimed action deposits four bags atomically")
	check(not cleanup.deposit() and cleanup.delivered==8,"no duplicate hand deposit")
	# Create an additional bag inside the entry, then close the door. The
	# worker must go through a real doorway, not reach through a wall.
	game.stage.doors.entrada.target_open=true
	await ticks(35)
	var inside:=await bag_at(Vector3(.35,0,5.45),Vector3(.35,.12,4.97))
	game.stage.doors.entrada.target_open=false
	await ticks(35)
	check(inside!=0 and cleanup.bags[inside].state=="floor","real indoor bag prepared")
	# A lower-floor bag is created by collecting and dropping at real support.
	var lower:=await bag_at(Vector3(9.23,-3.25,-5.22),Vector3(9.23,-3.13,-4.42))
	check(lower!=0 and cleanup.bags[lower].position.y<-2.9,"real basement bag prepared")
	game.player.global_position=Vector3(0,.12,8.7)
	worker.set_physics_process(true)
	var observed:=false
	var lower_worker:=false
	var gate_opened:=false
	var max_batch:=0
	for i in 6000:
		await get_tree().physics_frame
		observed=observed or not worker.cargo.is_empty()
		lower_worker=lower_worker or worker.global_position.y<-2.0
		gate_opened=gate_opened or game.stage.doors.entrada.target_open
		max_batch=maxi(max_batch,worker.cargo.size())
		if i%600==0:print("LOGISTICS TRACE ",i," ",worker.global_position," ",worker.destination," target=",worker.target_id," path=",worker.path_index,"/",worker.path.size()," cargo=",worker.cargo," delivered=",cleanup.assisted_bags," door=",game.stage.doors.entrada.angle," target=",game.stage.doors.entrada.target_open," next=",worker.path[worker.path_index] if worker.path_index<worker.path.size() else Vector3.INF)
		if cleanup.assisted_bags>=3:break
	check(observed and max_batch>=1,"visible worker carries actual floor bags")
	check(gate_opened and inside!=0 and cleanup.bags[inside].state=="delivered","worker opens door and delivers indoor bag")
	check(lower_worker and lower!=0 and cleanup.bags[lower].state=="delivered","worker navigates actual stairs and delivers basement bag")
	check(cleanup.assisted_bags==3 and cleanup.bags[floor_id].state=="delivered" and cleanup.delivered==12 and Profile.cargo_delivered==12,"assistant batches real bags and checkpoints exact records")
	check(worker.cargo.is_empty() and not cleanup.assistant_busy() and cleanup.hand.is_empty(),"no stranded manifests after delivery")
	check(Profile.coins==wallet and game.earned==cleanup.delivered_reward,"only delivery checkpoint, no early coins")
	print("RK LOGISTICS ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
