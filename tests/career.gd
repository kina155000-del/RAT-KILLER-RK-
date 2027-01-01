extends Node
const Mission=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
func check(ok:bool,title:String)->void:
	checks+=1
	if ok:print("PASS ",title)
	else:
		fails+=1;push_error("FAIL: "+title)
func _ready()->void:call_deferred("run")
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
func certify_fixture(d:int,m:int,success:bool,kills:int,delivered:int)->bool:
	var session:int =Profile.begin_mission()
	if delivered>0 and not Profile.checkpoint_cargo(session,0.0,delivered):return false
	return Profile.settle(0.0,kills,success,session,d,m)

func make_rat(point:Vector3,species:String="common")->RKRat:
	var r:=RKRat.new()
	game.world.add_child(r);r.global_position=point
	r.setup(species,game.stage,game.player,1.0)
	r.set_physics_process(false);r.add_to_group("rats")
	r.eliminated.connect(game.on_rat_eliminated)
	game.active_rats+=1
	return r

func collect_one(species:String="common")->bool:
	var point:=Vector3(0,0,15.10)
	game.player.global_position=point+Vector3(0,.12,.58)
	await ticks(2)
	var r:=make_rat(point,species)
	r.hit(9999)
	return game.cleanup.collect(r.get_instance_id())

func deposit()->bool:
	game.player.global_position=game.vehicle.load_position()+Vector3.UP*.12
	await ticks(3)
	Mission.aim_load(game)
	return game.cleanup.deposit()

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0;Profile.violence=0
	Profile.coins=100000;Profile.total_kills=2500
	check(Profile.unlocked_difficulty()==0 and Profile.can_play(0,2) and not Profile.can_play(4,2),"wealth and total kills do not grant difficulty")
	check(not Profile.buy_weapon("nova_launcher") and not Profile.buy_weapon("shotgun"),"advanced gear requires career, not only money/rank")
	check(not Profile.upgrade_equipment("combat_assistant") and Profile.equipment_value("truck")==8,"fresh novice cannot hire advanced crew, eight bags")
	game=load("res://main.tscn").instantiate();add_child(game)
	await ticks(3)
	game.show_match_setup()
	await ticks(3)
	var opts:Array=game.screen.find_children("*","OptionButton",true,false)
	var diff:OptionButton=opts[0]
	check(not diff.is_item_disabled(0) and diff.is_item_disabled(1) and diff.is_item_disabled(4),"actual dropdown locks all future difficulties")
	game.difficulty=4;game.mode=2;game.start_match()
	check(game.state=="menu" and Profile.active_session==0 and game.player==null,"direct entry cannot bypass lock")
	game.difficulty=3;game.request_match();await ticks(3)
	check(game.state=="menu" and game.player==null,"asynchronous entry also rejects locked levels")
	check(certify_fixture(0,0,true,20,0) and RKRules.career_total(Profile.career,0)==0,"no cargo, no certification")
	check(certify_fixture(0,2,true,3,10) and RKRules.career_total(Profile.career,0)==0,"incomplete objective does not certify")
	check(certify_fixture(0,1,false,20,20) and RKRules.career_total(Profile.career,0)==0,"abandoned mission does not certify")
	var retry_session:int =Profile.begin_mission()
	check(Profile.checkpoint_cargo(retry_session,0.0,12),"checkpoint before certification transaction")
	var tmp_path:=ProjectSettings.globalize_path(Profile.SAVE_PATH+".tmp")
	DirAccess.make_dir_absolute(tmp_path)
	check(not Profile.settle(0.0,12,true,retry_session,0,0) and RKRules.career_total(Profile.career,0)==0,"failed save cannot unlock difficulty")
	DirAccess.remove_absolute(tmp_path)
	check(Profile.settle(0.0,12,true,retry_session,0,0) and RKRules.career_total(Profile.career,0)==1 and Profile.unlocked_difficulty()==0 and not Profile.settle(0.0,12,true,retry_session,0,0),"meaningful timed mission counts once after retry")
	# Exercise a real contract with actual deaths, bags, journal and departure.
	game.mode=1;game.difficulty=0;game.start_match();await Mission.arrival(game)
	for r in get_tree().get_nodes_in_group("rats"):r.queue_free()
	game.active_rats=0
	await ticks(2)
	for i in 15:
		var r:=make_rat(Vector3(0,0,8.8))
		r.hit(99999)
	check(game.cleanup_mode and game.kills==15,"real contract reached objective")
	await Mission.collect_all(game)
	check(game.cleanup.delivered==15 and Profile.cargo_delivered==15,"actual cargo journal records fifteen rodents")
	await Mission.depart(game)
	check(game.result_success and game.settled and Profile.unlocked_difficulty()==1 and Profile.career[0][1]==1,"first objective plus timed mission unlocks only Medio")
	check(Profile.buy_weapon("shotgun") and not Profile.buy_weapon("precision") and Profile.upgrade_equipment("combat_assistant"),"certification unlocks the actual shop and first combat helper")
	check(not Profile.upgrade_equipment("combat_assistant"),"expert requires next licence")
	for i in 2:check(certify_fixture(1,0,true,25,25),"timed medium certification "+str(i))
	check(Profile.unlocked_difficulty()==1,"two timed medium wins insufficient")
	check(certify_fixture(1,1,true,30,20) and Profile.unlocked_difficulty()==2,"three medium wins including contract unlock Difícil")
	for i in 3:check(certify_fixture(2,1,true,53,35),"hard contract "+str(i))
	check(Profile.unlocked_difficulty()==3,"hard licence opens Extremo")
	for i in 4:check(certify_fixture(3,2,true,120,60),"extreme extermination "+str(i))
	check(Profile.unlocked_difficulty()==4,"infestation only after full prior career")
	check(Profile.save_profile() and Profile.load_profile() and Profile.unlocked_difficulty()==4 and Profile.career[3][2]==4,"career persists across restart")
	check(Profile.upgrade_equipment("combat_assistant") and Profile.upgrade_equipment("combat_assistant") and not Profile.upgrade_equipment("combat_assistant"),"three distinct combat levels, cap enforced")
	# Start a real eight-slot truck mission; no combat helper influence in the
	# capacity fixture. Keep all purchased evolution levels for reload check.
	Profile.equipment["carry"]=5
	Profile.equipment["assistant"]=4 # disposable race fixture, robot transport
	game.mode=0;game.difficulty=0;game.duration=600
	game.start_match();await Mission.arrival(game)
	check(game.vehicle.cargo_capacity==8 and game.vehicle.loaded_bags==0,"base vehicle capacity applies to new mission")
	if is_instance_valid(game.combat_helper):game.combat_helper.cease()
	var worker=game.cleanup.assistant
	worker.set_physics_process(false)
	for r in get_tree().get_nodes_in_group("rats"):r.set_physics_process(false)
	var all_ok:=true
	for i in 7:
		var collected:=await collect_one()
		var loaded:=await deposit()
		all_ok=all_ok and collected and loaded
	check(all_ok and game.vehicle.loaded_bags==7 and game.cleanup.delivered==7,"seven real single-bag transactions")
	var assigned:=await collect_one()
	var assigned_id:int=game.cleanup.carried
	Mission.aim(game,Vector3(0,0,14.6))
	assigned=game.cleanup.drop() and assigned
	var bag_pos:Vector3=game.cleanup.bags[assigned_id].position
	worker.global_position=bag_pos+Vector3(.54,.05,0)
	await ticks(2)
	var accepted:bool=game.cleanup.assistant_pickup(assigned_id,worker)
	if accepted:worker.cargo.append(assigned_id)
	check(assigned and accepted and game.cleanup.bags[assigned_id].state=="assistant","robot can reserve a physical bag before last slot is filled")
	var filled:=await collect_one("tank")
	filled=(await collect_one("tank")) and filled
	filled=(await collect_one()) and filled
	check(filled and game.cleanup.hand.size()==2,"two manifests ready with one remaining space")
	var wallet_before:float=Profile.coins
	check(await deposit() and game.vehicle.loaded_bags==8 and game.cleanup.hand.size()==1 and game.cleanup.delivered==9,"partial hand deposit fills only remaining slot")
	var pending_id:int=game.cleanup.carried
	check(not (await deposit()) and game.cleanup.bags[pending_id].state=="carried" and Profile.cargo_delivered==9 and Profile.coins==wallet_before,"full truck retains undelivered hand bag and exact journal")
	check(game.interaction_action().get("label","").contains("LLENA") and game.hud_ui.cargo_label.text.contains("CAMIÓN 8/8"),"full vehicle feedback and live HUD")
	worker.global_position=game.vehicle.load_position()+Vector3(0,.12,-.35)
	await ticks(2)
	check(not game.cleanup.assistant_deposit(worker.cargo,worker) and game.cleanup.bags[assigned_id].state=="assistant" and Profile.cargo_delivered==9,"robot cannot overflow after a competing player deposit")
	worker.global_position=Vector3(0,.05,15.1)
	await ticks(2);worker.return_cargo()
	check(worker.cargo.is_empty() and game.cleanup.bags[assigned_id].state=="floor","robot returns undeliverable bag to accessible floor")
	Mission.aim_load(game)
	var tossed:bool=game.cleanup.throw_bag()
	await ticks(240)
	check(tossed and game.cleanup.bags[pending_id].state=="floor" and game.cleanup.flying.is_empty() and Profile.cargo_delivered==9,"full truck rejects thrown bag without deleting manifest")
	await Mission.depart(game)
	check(game.settled and game.cleanup.bags[pending_id].state=="floor" and game.cleanup.delivered==9,"leave with accepted load only")
	var previous:=8
	for level in range(1,6):
		var bought:bool =Profile.upgrade_equipment("truck",level)
		var cap:int=Profile.equipment_value("truck")
		check(bought and cap>previous,"truck capacity upgrade "+str(level))
		previous=cap
	check(previous==55 and not Profile.upgrade_equipment("truck") and Profile.load_profile() and Profile.equipment_value("truck")==55,"maximum truck upgrade persists")
	game.mode=0;game.difficulty=0;game.start_match();await Mission.arrival(game)
	check(game.vehicle.cargo_capacity==55 and game.vehicle.truck.find_child("CargoUpgrade",true,false)!=null,"upgraded truck capacity and visible reinforced rails")
	if is_instance_valid(game.combat_helper):game.combat_helper.cease()
	game.remaining_time=.001;await ticks(3)
	check(game.cleanup_mode and not game.pending_success,"waiting out timer without objective is no longer a win")
	await Mission.depart(game)
	print("RK CAREER ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
