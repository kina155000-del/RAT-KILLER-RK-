extends Node
const Helper=preload("res://tests/mission_helper.gd")
var fails:=0
var checks:=0
var game: Node
func check(ok: bool, name: String) -> void:
	checks+=1
	if ok:print("PASS ",name)
	else:
		fails+=1
		push_error("FAIL "+name)
func _ready() -> void:call_deferred("run")
func spawn(id: String, at: Vector3) -> RKRat:
	var r:=RKRat.new()
	game.world.add_child(r)
	r.position=at
	r.setup(id,game.stage,game.player,1.0)
	r.set_physics_process(false)
	r.add_to_group("rats")
	game.active_rats+=1
	r.eliminated.connect(game.on_rat_eliminated)
	return r
func kill(id: String, at: Vector3) -> int:
	var r:=spawn(id,at)
	var k:=r.get_instance_id()
	r.hit(99999)
	return k
func run() -> void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":
		get_tree().quit(2);return
	Profile.quality=0
	var start_coins:=Profile.coins
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.duration=180
	game.mode=0
	game.start_match()
	check(game.state=="arrival" and not game.player.enabled and game.active_rats==0,"actual arrival suspends gameplay and timer")
	var previous:=Engine.time_scale
	Engine.time_scale=10.0
	while game.state=="arrival":await get_tree().process_frame
	Engine.time_scale=previous
	check(game.state=="playing" and game.player.enabled and game.active_rats==20,"arrival signal activates real mission")
	check(game.player.global_position.z>14.0 and game.player.camera.is_current(),"arrival exits vehicle at road gate")
	game.player.global_position=Vector3(0,0.12,8.7)
	await get_tree().physics_frame
	var loc:=Vector3(0.6,0,8.0)
	var common:=kill("common",loc)
	await get_tree().physics_frame
	Helper.aim(game,game.cleanup.records[common].position+Vector3(0,.10,0))
	game.update_hud()
	check(game.hud_ui.cargo_action.visible and game.hud_ui.cargo_action.text.ends_with("RECOGER"),"compact contextual control shown for collectible")
	var e:=InputEventKey.new()
	e.physical_keycode=KEY_E;e.pressed=true
	Input.parse_input_event(e)
	await get_tree().physics_frame
	await get_tree().physics_frame
	e=InputEventKey.new()
	e.physical_keycode=KEY_E;e.pressed=false
	Input.parse_input_event(e)
	await get_tree().physics_frame
	check(game.cleanup.records[common].state=="bag" and game.cleanup.load_units()==2,"real E collection")
	check(game.status_line.is_empty(),"no repetitive collect notification")
	var mouse:=kill("mouse",loc+Vector3(-0.4,0,0))
	var gold:=kill("gold",loc+Vector3(-0.2,0,0.4))
	var tank:=kill("tank",loc+Vector3(0.2,0,0.4))
	var mutant:=kill("mutant",loc+Vector3(0.4,0,0.2))
	await get_tree().physics_frame
	check(game.kills==5 and game.earned==0 and Profile.coins==start_coins,"actual kills do not pay")
	check(game.cleanup.records.size()==5 and game.cleanup.records[tank].rat.visible and game.cleanup.records[tank].rat.dead,"corpse persists visibly")
	check(game.cleanup.records[tank].rat.collision_layer==0 and not game.cleanup.records[tank].rat.is_in_group("rats"),"corpse cannot be hit or block")
	check(game.cleanup.records[gold].reward==500 and game.cleanup.records[tank].reward==40 and game.cleanup.records[mouse].reward==0.5,"frozen gold/multiplier and fractional ledger")
	check(game.cleanup.collect(mouse) and game.cleanup.collect(tank) and game.cleanup.load_units()==9,"mixed volume 4.5 of 6")
	check(not game.cleanup.collect(common) and not game.cleanup.collect(mutant),"duplicate and overflow rejected")
	check(not game.cleanup.deposit() and game.earned==0,"cannot deliver away from truck")
	var b:int=game.cleanup.carried
	check(game.cleanup.drop() and game.cleanup.carried==0,"set bag down")
	check(game.cleanup.pickup(b) and game.cleanup.load_units()==9,"pick same bag with contents")
	check(game.cleanup.collect(gold) and game.cleanup.load_units()==11,"capacity 5.5 including golden rat")
	game.player.global_position=game.vehicle.load_position()+Vector3(0,0.12,0)
	Helper.aim_load(game)
	var tmp:=ProjectSettings.globalize_path(Profile.SAVE_PATH+".tmp")
	check(DirAccess.make_dir_absolute(tmp)==OK,"inject cargo checkpoint failure")
	game.interact()
	check(game.cleanup.carried==b and game.cleanup.delivered==0 and Profile.coins==start_coins,"failed journal retains bag and no pay")
	check(DirAccess.remove_absolute(tmp)==OK,"restore writable journal")
	# Actual gamepad Y triggers delivery.
	var pad:=InputEventJoypadButton.new()
	pad.button_index=JOY_BUTTON_Y;pad.pressed=true
	Input.parse_input_event(pad)
	await get_tree().physics_frame
	await get_tree().physics_frame
	pad=InputEventJoypadButton.new()
	pad.button_index=JOY_BUTTON_Y;pad.pressed=false
	Input.parse_input_event(pad)
	await get_tree().physics_frame
	check(game.cleanup.delivered==4 and game.earned==541.5 and Profile.coins==start_coins and Profile.cargo_reward==541.5,"truck deposit checkpoints but does not pay")
	check(game.vehicle.loaded_bags==1 and game.cleanup.carried==0 and not game.cleanup.deposit(),"one displayed bag; duplicate deposit rejected")
	check(game.cleanup.records[mutant].state=="floor","uncollected mutant remains")
	game.remaining_time=0.001
	game._process(0.01)
	check(game.cleanup_mode and game.state=="playing" and not game.player.combat_enabled and not game.settled,"timeout enters cleanup, no result")
	check(game.respawn_queue==0 and game.active_rats==0,"no new spawns")
	check(game.status_line.is_empty() and game.hud_ui.objective_tag.text=="RECOGIDA","silent cleanup transition with compact objective")
	game.finish_match(true,"Invalid")
	check(game.state=="playing" and Profile.coins==start_coins,"cannot finish remotely")
	game.player.global_position=game.vehicle.board_position()+Vector3(0,0.12,0)
	Helper.aim_board(game)
	game.interact()
	check(game.state=="driver" and not game.player.enabled and not game.settled,"board is not departure or settlement")
	game.interact()
	check(game.state=="departure" and not game.settled and Profile.coins==start_coins,"explicit departure starts actual cinematic")
	previous=Engine.time_scale
	Engine.time_scale=10.0
	while game.state=="departure":await get_tree().process_frame
	Engine.time_scale=previous
	check(game.state=="result" and game.settled and Profile.coins==start_coins+541.5+RKRules.CONTRACT_PAY[game.difficulty] and Profile.cargo_session==0,"departure signal settles only delivered cargo")
	game._on_departed()
	check(Profile.coins==start_coins+541.5+RKRules.CONTRACT_PAY[game.difficulty],"duplicate departure rejected")
	print("RK CLEANUP ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
