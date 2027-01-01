extends Node
const Helper=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if ok:print("PASS ",label)
	else:fails+=1;push_error("FAIL: "+label)
func _ready()->void:call_deferred("run")
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
func rat_at(point:Vector3)->int:
	var rat:=RKRat.new()
	game.world.add_child(rat)
	rat.position=point
	rat.setup("tank",game.stage,game.player,1.0)
	rat.set_physics_process(false)
	rat.add_to_group("rats")
	game.active_rats+=1
	rat.eliminated.connect(game.on_rat_eliminated)
	rat.hit(99999)
	return rat.get_instance_id()
func collect_bag()->int:
	game.player.global_position=Vector3(0,.12,8.7)
	await ticks(2)
	for i in 2:
		var id:=rat_at(Vector3(.35,0,8.0))
		check(game.cleanup.collect(id),"collect real tank "+str(id))
	return game.cleanup.carried
func throw_at(stand:Vector3,aim:Vector3,id:int)->bool:
	game.player.global_position=game.vehicle.truck.to_global(stand)
	await ticks(3)
	Helper.aim(game,game.vehicle.truck.to_global(aim))
	print("TRACE aim ",stand," ",aim," origin ",game.vehicle.truck.to_local(game.player.camera.global_position)," target ",game.vehicle.aimed_cargo_target(game.player.camera,6.8))
	var before:int=game.vehicle.loaded_bags
	Input.action_press("rk_throw_bag")
	await ticks(2)
	Input.action_release("rk_throw_bag")
	var started:bool=game.cleanup.flying.has(id)
	check(started,"mapped throw starts flight")
	for i in 240:
		if not game.cleanup.flying.has(id):break
		var body:CharacterBody3D=game.cleanup.flying[id].body
		if i%10==0:print("TRACE flight ",i," local ",game.vehicle.truck.to_local(body.global_position)," v ",body.velocity)
		await ticks(1)
	print("TRACE result ",game.cleanup.bags[id].state," position ",game.cleanup.bags[id].position," count ",game.vehicle.loaded_bags)
	return started and game.cleanup.bags[id].state=="delivered" and game.vehicle.loaded_bags==before+1
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0
	Profile.violence=0
	Profile.coins=10000
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.show_settings()
	await get_tree().process_frame
	var sliders:Array[Node]=game.find_children("*","HSlider",true,false)
	check(sliders.size()==1,"settings sensitivity slider present")
	if sliders.size()==1:sliders[0].value=0.9
	check(Profile.load_profile() and absf(Profile.sensitivity-.9)<.000001,"sensitivity 0.9 survives actual save/reload")
	check(Profile.upgrade_equipment("carry") and Profile.equipment_value("carry")==2,"two-bag harness via real upgrade")
	var wallet:float =Profile.coins
	game.mode=0
	game.duration=600
	game.start_match()
	await Helper.arrival(game)
	var trials:=[
		[Vector3(-1.48,.06,1.55),Vector3(0,1.32,1.55)],
		[Vector3(-2.7,.06,1.55),Vector3(0,1.32,1.55)],
		[Vector3(1.48,.06,1.55),Vector3(0,1.32,1.55)],
		[Vector3(0,.06,3.2),Vector3(0,1.32,1.55)],
		[Vector3(0,.06,4.4),Vector3(0,1.32,1.55)]
	]
	for i in trials.size():
		var id:=await collect_bag()
		check(await throw_at(trials[i][0],trials[i][1],id),"cargo throw "+str(i))
	var cleanup:RKCleanup=game.cleanup
	var vehicle:RKExtractionVehicle=game.vehicle
	check(vehicle.loaded_bags==5 and vehicle.cargo.get_child_count()==5 and Profile.cargo_delivered==10,"five physical cargo bags and journal count")
	# Atomic save failure must recover the bag, never classify it as delivered.
	var id:=await collect_bag()
	var tmp:=ProjectSettings.globalize_path(Profile.SAVE_PATH+".tmp")
	check(DirAccess.make_dir_absolute(tmp)==OK,"inject actual storage error")
	check(not await throw_at(Vector3(-2.0,.06,1.55),Vector3(0,1.32,1.55),id) and cleanup.bags[id].state=="floor" and vehicle.loaded_bags==5 and Profile.cargo_delivered==10,"failed checkpoint leaves recoverable bag and no duplicate cargo")
	check(DirAccess.remove_absolute(tmp)==OK,"restore writable storage")
	game.player.global_position=cleanup.bags[id].position+Vector3(0,.12,.5)
	await ticks(3)
	check(cleanup.pickup(id),"recover undelivered bag")
	game.player.toggle_crouch()
	await ticks(30)
	check(game.player.is_crouching(),"real crouched posture")
	check(await throw_at(Vector3(-1.50,.06,1.55),Vector3(0,1.32,1.55),id),"crouched close throw clears side rail")
	game.player.toggle_crouch()
	await ticks(30)
	# A deliberate outside throw remains a physical floor bag, regardless of
	# proximity of the truck and with two empty cargo slots.
	var miss:=await collect_bag()
	check(not await throw_at(Vector3(0,.06,4.4),Vector3(0,.2,8),miss) and cleanup.bags[miss].state=="floor" and vehicle.loaded_bags==6,"missed throw receives no proximity credit")
	game.player.global_position=cleanup.bags[miss].position+Vector3(0,.12,.5)
	await ticks(3)
	check(cleanup.pickup(miss),"missed bag can be retrieved")
	var second:=await collect_bag()
	check(cleanup.hand.size()==2 and second!=miss,"two independent bag manifests held")
	game.player.global_position=vehicle.truck.to_global(Vector3(0,.06,4.4))
	await ticks(3)
	Helper.aim(game,vehicle.truck.to_global(Vector3(0,1.32,1.55)))
	Input.action_press("rk_throw_bag")
	await ticks(2)
	Input.action_release("rk_throw_bag")
	await ticks(2)
	Input.action_press("rk_throw_bag")
	await ticks(2)
	Input.action_release("rk_throw_bag")
	check(cleanup.flying.has(second) and cleanup.flying.has(miss) and cleanup.hand.is_empty(),"two real simultaneous flights")
	await ticks(180)
	check(vehicle.loaded_bags==8 and vehicle.free_bags()==0 and vehicle.cargo.get_child_count()==8 and cleanup.delivered==16 and Profile.cargo_delivered==16,"both flights deliver once; cargo reaches exact capacity")
	var overflow:=await collect_bag()
	check(not await throw_at(Vector3(0,.06,3.2),Vector3(0,1.32,1.55),overflow) and cleanup.bags[overflow].state=="floor" and vehicle.loaded_bags==8 and Profile.cargo_delivered==16,"full truck rejects overflow and retains bag")
	game.player.global_position=cleanup.bags[overflow].position+Vector3(0,.12,.5)
	await ticks(3)
	check(cleanup.pickup(overflow),"overflow bag recoverable")
	game.player.global_position=Vector3(0,.12,8.7)
	await ticks(3)
	Helper.aim(game,Vector3(0,.2,7.8))
	check(cleanup.drop() and cleanup.hand.is_empty(),"leave overflow behind for departure")
	var expected:=0.0
	var n:=0
	for rec:Dictionary in cleanup.records.values():
		if rec.state=="delivered":expected+=float(rec.reward);n+=1
	check(n==16 and expected==cleanup.delivered_reward and expected==Profile.cargo_reward and Profile.coins==wallet,"exact manifest sum, no early wallet pay")
	game.remaining_time=.001
	game._process(.01)
	check(game.cleanup_mode,"actual objective completed; no automatic result")
	var contract:=RKRules.contract_bonus(int(Profile.equipment_value("contract")),game.difficulty)
	await Helper.depart(game)
	check(game.state=="result" and game.settled and game.result_success and game.earned==expected+contract,"explicit road departure settles real cargo plus independent contract")
	check(Profile.coins==wallet+expected+contract and Profile.cargo_session==0 and Profile.cargo_reward==0 and Profile.cargo_delivered==0,"durable result with no duplicate reward")
	game._on_departed()
	check(Profile.coins==wallet+expected+contract,"duplicate departure rejected")
	check(Profile.load_profile() and absf(Profile.sensitivity-.9)<.000001 and Profile.coins==wallet+expected+contract and Profile.cargo_session==0,"reload preserves sensitivity, exact coins and cleared journal")
	check(Profile.redeem_secret_code("RKMAX").ok and Profile.equipment_value("truck")==55,"codes max current truck and equipment")
	game.mode=0;game.difficulty=0;game.start_match()
	await Helper.arrival(game)
	check(game.vehicle.cargo_capacity==55 and game.vehicle.free_bags()==55,"upgraded truck begins at actual capacity")
	for worker in game.combat_helpers:worker.cease();worker.set_physics_process(false)
	for worker in game.cleanup.assistants+game.cleanup.collectors:worker.set_physics_process(false)
	var max_id:=await collect_bag()
	check(await throw_at(Vector3(0,.06,7.0),Vector3(0,1.32,1.55),max_id),"max strength long-range throw into upgraded truck")
	check(game.vehicle.loaded_bags==1 and game.vehicle.free_bags()==54 and Profile.cargo_delivered==2,"upgraded truck counts actual bag and two rodents")
	print("RK CARGO THROW ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
