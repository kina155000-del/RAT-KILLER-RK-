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
func bag_at(point:Vector3)->bool:
	game.player.global_position=point+Vector3(0,.12,.65)
	await ticks(2)
	var rat:=RKRat.new()
	game.world.add_child(rat)
	rat.global_position=point
	rat.setup("common",game.stage,game.player,1.0)
	rat.set_physics_process(false)
	rat.add_to_group("rats")
	game.active_rats+=1
	rat.eliminated.connect(game.on_rat_eliminated)
	rat.hit(999)
	if not game.cleanup.collect(rat.get_instance_id()):return false
	Helper.aim(game,point)
	return game.cleanup.drop()
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":
		get_tree().quit(2);return
	Profile.quality=0
	Profile.violence=0
	Profile.coins=10000
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	var times:Array[float]=[]
	for tier in range(1,4):
		check(Profile.upgrade_equipment("assistant",tier),"purchase tier "+str(tier))
		game.duration=600
		game.mode=0
		game.start_match()
		await Helper.arrival(game)
		var worker=game.cleanup.assistant
		worker.set_physics_process(false)
		check(worker.tier==tier and worker.body_art.get_child_count()>0 and worker.cargo.is_empty() and not worker.navigation.prepared,"actual worker model and lazy navigation tier "+str(tier))
		var prepared:=true
		for point in [Vector3(-1,0,15.1),Vector3(0,0,15.1),Vector3(1,0,15.1),Vector3(-.55,0,16.1),Vector3(.55,0,16.1)]:
			var made:=await bag_at(point)
			prepared=prepared and made
		check(prepared and game.cleanup.bags.size()==5,"five real floor bags tier "+str(tier))
		var wallet:float =Profile.coins
		worker.set_physics_process(true)
		var start:float=worker.clock
		var max_load:=0
		var failure_injected:=false
		var tmp:=ProjectSettings.globalize_path(Profile.SAVE_PATH+".tmp")
		for i in 3600:
			await get_tree().physics_frame
			max_load=maxi(max_load,worker.cargo.size())
			if tier==3 and worker.cargo.size()==5 and not failure_injected:
				failure_injected=true
				DirAccess.make_dir_absolute(tmp)
				await ticks(240)
				check(worker.cargo.size()==5 and game.cleanup.assisted_bags==0 and Profile.cargo_delivered==0,"assistant checkpoint failure retains five bags")
				DirAccess.remove_absolute(tmp)
			if game.cleanup.assisted_bags==5:break
		times.append(worker.clock-start)
		if tier>1:
			worker.set_physics_process(false)
			var made:=await bag_at(Vector3(0,0,14.6))
			var far_id:int=game.cleanup.bags.keys().max()
			worker.global_position=Vector3(1.9,.05,14.6)
			await ticks(2)
			check(made and game.cleanup.assistant_pickup(far_id,worker)==(tier==3),"only the robot magnetic arm reaches 1.9 m, tier "+str(tier))
			if tier==3:check(game.cleanup.assistant_return(far_id,Vector3(0,.0,14.6),worker),"robot sets the test bag back down")
			worker.cargo.clear()
		print("TIER ",tier," trips=",worker.completed_trips," max=",max_load," duration=",times.back())
		var expected:int=[5,3,1][tier-1]
		check(game.cleanup.assisted_bags==5 and worker.completed_trips==expected and max_load==int(worker.spec.bags),"real complete trips and batch limit tier "+str(tier))
		check(Profile.cargo_delivered==5 and Profile.coins==wallet and game.cleanup.delivered_reward==5.0,"exact cargo and no early wallet credit tier "+str(tier))
		await Helper.depart(game)
		check(Profile.coins==wallet+5.0,"actual departure settles helper cargo tier "+str(tier))
	check(times[0]>times[1] and times[1]>times[2]-4.0,"upgraded assistants increase measured throughput")
	print("RK LOGISTICS TIERS ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
