extends Node
const Helper=preload("res://tests/mission_helper.gd")
var game: Node
var checks:=0
var fails:=0

func check(ok: bool,title: String) -> void:
	checks+=1
	if ok:print("PASS ",title)
	else:
		fails+=1
		push_error("FAIL "+title)

func _ready() -> void:call_deferred("run")
func ticks(n: int) -> void:
	for i in n:await get_tree().physics_frame

func rat(at: Vector3) -> RKRat:
	var r:=RKRat.new()
	game.world.add_child(r)
	r.global_position=at
	r.setup("common",game.stage,game.player,1.0)
	r.set_physics_process(false)
	r.add_to_group("rats")
	r.eliminated.connect(game.on_rat_eliminated)
	game.active_rats+=1
	return r

func run() -> void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_progression_qa"):
		get_tree().quit(2);return
	Profile.quality=0
	Profile.coins=10000
	check(Profile.equipment_value("bag")==12 and Profile.equipment_value("trap_stock")==0,"old profiles retain baseline equipment")
	check(Profile.upgrade_equipment("bag",1) and Profile.coins==9960 and Profile.equipment_value("bag")==16,"first upgrade exact cost")
	check(not Profile.upgrade_equipment("bag",1),"stale upgrade rejected")
	for level in range(2,7):check(Profile.upgrade_equipment("bag",level),"bag upgrade "+str(level))
	check(Profile.equipment_value("bag")==48 and not Profile.upgrade_equipment("bag"),"bag max enforced")
	check(Profile.upgrade_equipment("trap_stock") and Profile.upgrade_equipment("trap_slots") and Profile.upgrade_equipment("throw") and Profile.upgrade_equipment("mobility"),"additional upgrade purchases")
	var saved: Dictionary=Profile.equipment.duplicate()
	var money: float=Profile.coins
	check(Profile.load_profile() and Profile.equipment==saved and Profile.coins==money,"upgrades and balance persist")
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.show_equipment_upgrades()
	await get_tree().process_frame
	check(game.screen.find_children("*","Button",true,false).size()>=6,"upgrade UI has purchase controls")
	game.start_match()
	await Helper.arrival(game)
	for r in get_tree().get_nodes_in_group("rats"):r.queue_free()
	await ticks(2)
	check(game.cleanup.capacity==48 and game.trap_kit.charges.snap==6 and game.trap_kit.active_limit==4,"mission uses upgraded inventory")
	game.player.global_position=Vector3(0,.1,8.7)
	var behind:=rat(Vector3(0,.05,9.7))
	behind.hit(999)
	await ticks(2)
	Helper.aim(game,Vector3(0,.1,7.6))
	check(game.interaction_action().is_empty(),"behind corpse not selected")
	game.interact()
	check(game.cleanup.carried==0,"interaction cannot collect behind")
	Helper.aim(game,behind.global_position+Vector3(0,.1,0))
	check(game.interaction_action().get("kind")=="collect","visible aimed corpse selected")
	game.interact()
	check(game.cleanup.carried!=0,"aimed collection")
	var bag_id: int=game.cleanup.carried
	Helper.aim(game,Vector3(0,.1,7.5))
	check(game.cleanup.drop(),"drop in front")
	Helper.aim(game,Vector3(0,.1,9.7))
	check(game.interaction_action().is_empty(),"bag behind not selected")
	Helper.aim(game,game.cleanup.bags[bag_id].position+Vector3(0,.27,0))
	game.interact()
	check(game.cleanup.carried==bag_id,"targeted bag pickup")
	Helper.aim(game,Vector3(2.4,1.1,8.7))
	check(game.cleanup.throw_bag() and game.cleanup.flying.has(bag_id),"actual thrown physics body")
	await ticks(180)
	check(game.cleanup.bags[bag_id].state=="floor" and game.cleanup.delivered==0,"free throw lands without paying")
	var at: Vector3=game.cleanup.bags[bag_id].position
	game.player.global_position=at+Vector3(-.65,.08,0)
	await ticks(2)
	Helper.aim(game,at+Vector3(0,.27,0))
	game.interact()
	check(game.cleanup.carried==bag_id,"thrown bag can be collected again")
	game.player.global_position=game.vehicle.load_position()+Vector3(0,.1,0)
	await ticks(2)
	Helper.aim_load(game)
	check(game.cleanup.throw_bag(),"aimed cargo launch")
	await ticks(180)
	check(game.cleanup.bags[bag_id].state=="delivered" and game.cleanup.delivered==1 and game.earned==1 and game.vehicle.loaded_bags==1,"physical cargo delivery registered once")
	check(Profile.coins==money and Profile.cargo_reward==1,"cargo checkpoint, no wallet payout before departure")
	game.player.global_position=Vector3(0,.1,8.7)
	var primary:=rat(Vector3(0,.05,7.2))
	var far:=rat(Vector3(.85,.05,7.2))
	await ticks(2)
	Helper.aim(game,primary.global_position+Vector3(0,.16,0))
	game.player.cooldown=0
	game.player.attack()
	check(primary.dead and not far.dead,"broom only kills focused target outside cluster")
	var adjacent:=rat(Vector3(.31,.05,7.2))
	var center:=rat(Vector3(0,.05,7.2))
	await ticks(2)
	Helper.aim(game,center.global_position+Vector3(0,.16,0))
	game.player.cooldown=0
	game.player.attack()
	check(center.dead and adjacent.dead and not far.dead,"broom can hit touching cluster, not separated rat")
	# A solid obstacle between the reticle and corpse must block selection.
	var blocker:=StaticBody3D.new()
	game.world.add_child(blocker)
	blocker.global_position=Vector3(0,.85,7.95)
	var col:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(.65,1.7,.12)
	col.shape=box
	blocker.add_child(col)
	await ticks(2)
	Helper.aim(game,center.global_position+Vector3(0,.10,0))
	check(game.cleanup.aimed_item().is_empty(),"wall blocks aimed corpse")
	blocker.queue_free()
	await ticks(2)
	game.interact()
	check(game.cleanup.carried!=0,"same target becomes usable after obstruction removed")
	var key:=InputEventKey.new()
	key.physical_keycode=KEY_V;key.pressed=true
	Input.parse_input_event(key)
	await ticks(2)
	key=InputEventKey.new()
	key.physical_keycode=KEY_V;key.pressed=false
	Input.parse_input_event(key)
	check(game.cleanup.carried==0 and not game.cleanup.flying.is_empty(),"V actually launches")
	await ticks(180)
	# Prepare another bag and verify independent touch buttons are available.
	check(game.cleanup.collect(adjacent.get_instance_id()),"second bag available")
	Profile.touch=true
	game.player.touch_enabled=true
	game.build_hud()
	await get_tree().process_frame
	check(game.hud_ui.drop_action.visible and game.hud_ui.throw_action.visible and not game.hud_ui.drop_action.get_global_rect().intersects(game.hud_ui.throw_action.get_global_rect()),"touch drop and throw controls visible and separate")
	var touch:=InputEventScreenTouch.new()
	touch.index=8
	touch.position=game.hud_ui.throw_action.get_global_rect().get_center()
	touch.pressed=true
	get_viewport().push_input(touch,true)
	await ticks(2)
	check(game.cleanup.carried==0 and not game.cleanup.flying.is_empty(),"touch launch executes actual throw")
	print("RK PROGRESSION ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
