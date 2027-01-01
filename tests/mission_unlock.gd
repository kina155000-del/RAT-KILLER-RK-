extends Node

const Mission=preload("res://tests/mission_helper.gd")
var checks:=0
var failures:=0
var game:Node

func _ready()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
	checks+=1
	if ok:print("PASS: ",msg)
	else:failures+=1;push_error("FAIL: "+msg)

func tick(n:int=3)->void:
	for i in n:await get_tree().process_frame

func click(control:Control)->void:
	if not is_instance_valid(control):return
	var at:=control.get_global_rect().get_center()
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=at
		event.global_position=at
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		get_viewport().push_input(event,true)
		await tick()

func enter(control:Control)->void:
	if not is_instance_valid(control):return
	control.grab_focus()
	await tick()
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=KEY_ENTER
		event.physical_keycode=KEY_ENTER
		event.pressed=down
		Input.parse_input_event(event)
		await tick()

func named(id:String)->Control:
	return game.screen.find_child(id,true,false) as Control

func button_text(value:String)->Button:
	for candidate in game.screen.find_children("*","Button",true,false):
		if candidate.text==value:return candidate
	return null

func complete()->void:
	print("RK MISSION CODE ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_mission_code_qa"):
		get_tree().quit(2);return
	if OS.get_cmdline_user_args().has("verify"):
		check(Profile.all_missions_unlocked and Profile.available_difficulty()==4 and Profile.unlocked_difficulty()==0,"fresh process retains mission access, not fabricated licences")
		check(Profile.coins==25000.5 and Profile.total_kills==2500 and Profile.matches==4 and Profile.wins==1,"fresh process retains wallet and legitimate career history")
		check(Profile.career[0]==[1,0,0] and RKRules.career_total(Profile.career,4)==0,"fresh process keeps exact certification history")
		check(Profile.can_play(4,2) and not Profile.can_play(5,2),"fresh process bounds still valid")
		var access_only:Dictionary =Profile._snapshot()
		check(Profile.redeem_secret_code("RKMAX").ok and Profile.available_difficulty()==4 and Profile.unlocked_difficulty()==0,"RKMAX independently combines with existing RKALL access")
		check(Profile.helper_levels("collector")==[3,3,3] and Profile.helper_levels("assistant")==[3,3,3] and Profile.helper_levels("combat_assistant")==[3,3,3] and Profile.equipment_level("armor_padding")==RKRules.equipment_upgrades().armor_padding.values.size() and Profile.equipment_level("reload_training")==RKRules.equipment_upgrades().reload_training.values.size(),"RKMAX includes all three independent helper roles and new academy upgrades")
		check(Profile.career==access_only.career and Profile.mastery==access_only.mastery and Profile.weapon_seals==access_only.weapon_seals and Profile.coins==access_only.coins and Profile.total_kills==access_only.total_kills and Profile.matches==access_only.matches and Profile.wins==access_only.wins,"combined codes still preserve legitimate history and wallet")
		var combined:Dictionary =Profile._snapshot()
		check(Profile.redeem_secret_code("RKALL").ok and Profile.load_profile() and Profile._snapshot()==combined,"both access and new helper upgrades survive repeated redemption and reload")
		complete();return
	check(not FileAccess.file_exists(Profile.SAVE_PATH),"isolated profile")
	Profile._apply(Profile._defaults())
	Profile.coins=25000.5
	Profile.total_kills=2500
	Profile.matches=3
	Profile.wins=1
	Profile.career[0][0]=1
	Profile.weapons["pistol"]=3
	Profile.equipped_weapon="pistol"
	Profile.quality=0
	Profile.violence=0
	var legacy:Dictionary =Profile._snapshot()
	legacy.schema_version=8
	legacy.erase("all_missions_unlocked")
	var file:=FileAccess.open(Profile.SAVE_PATH,FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy));file.close()
	check(Profile.load_profile() and not Profile.all_missions_unlocked and Profile.available_difficulty()==0 and Profile.unlocked_difficulty()==0,"legacy v8 preserves normal mission progression")
	check(Profile.coins==25000.5 and Profile.weapons["pistol"]==3 and Profile.career[0]==[1,0,0],"legacy purchases and real certificates retained")
	check(Profile.save_profile(),"migrated save succeeds")
	var before:Dictionary =Profile._snapshot()
	# Parallel schema-nine mastery profiles must retain exact genuine records
	# without inadvertently granting the new schema-ten access override.
	var mastery_legacy:Dictionary =before.duplicate(true)
	mastery_legacy.schema_version=9
	mastery_legacy.erase("all_missions_unlocked")
	mastery_legacy.mastery[0][0]=16
	mastery_legacy.weapon_seals={"pistol":1}
	var v9_path:="user://rk_mission_v9_fixture.json"
	file=FileAccess.open(v9_path,FileAccess.WRITE)
	file.store_string(JSON.stringify(mastery_legacy));file.close()
	var v9:Dictionary =Profile._read_candidate(v9_path)
	check(v9.status=="valid" and not v9.data.all_missions_unlocked and v9.data.mastery[0][0]==16 and v9.data.weapon_seals=={"pistol":1},"schema-nine mastery and weapon seals migrate exactly without mission override")
	Profile._remove(v9_path)
	Profile.active_session=1
	check(not Profile.redeem_secret_code("RKALL").ok and Profile._snapshot()==before,"active mission rejects access override")
	Profile.active_session=0
	Profile.write_blocked=true
	check(not Profile.redeem_secret_code("RKALL").ok and Profile._snapshot()==before,"blocked profile rejects access override")
	Profile.write_blocked=false
	var tmp:=ProjectSettings.globalize_path(Profile.SAVE_PATH+".tmp")
	check(DirAccess.make_dir_absolute(tmp)==OK,"real storage failure fixture")
	check(not Profile.redeem_secret_code("RKALL").ok and Profile._snapshot()==before,"failed disk write rolls back access override")
	check(DirAccess.remove_absolute(tmp)==OK and Profile.load_profile() and Profile._snapshot()==before,"legacy migrated data intact after rejected transaction")
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await tick()
	await click(button_text("CONFIGURACIÓN"))
	await enter(button_text("CÓDIGOS SECRETOS  →"))
	var field:=named("SecretCodeEntry") as LineEdit
	var redeem:=named("SecretRedeem") as Button
	var result:=named("SecretFeedback") as Label
	check(is_instance_valid(field) and is_instance_valid(redeem) and is_instance_valid(result),"actual menu secret code entry")
	if field==null or redeem==null or result==null:complete();return
	for c in "RKALL":
		await click(named("SecretKey"+c))
	check(field.text=="RKALL","on-screen keypad enters new code")
	await click(redeem)
	var unlocked:Dictionary =before.duplicate(true)
	unlocked.all_missions_unlocked=true
	check(field.text.is_empty() and result.text.contains("misiones desbloqueadas") and Profile._snapshot()==unlocked,"real redemption changes only persisted mission access flag")
	check(Profile.available_difficulty()==4 and Profile.unlocked_difficulty()==0 and not Profile.equipment_lock("combat_assistant",1).is_empty() and not Profile.buy_weapon("nova_launcher"),"genuine career and equipment licences remain independent")
	var allowed:=true
	for d in RKRules.difficulties().size():
		for m in RKRules.modes().size():allowed=allowed and Profile.can_play(d,m)
	check(allowed and not Profile.can_play(-1,0) and not Profile.can_play(5,0) and not Profile.can_play(4,3),"all fifteen valid combinations and no invalid ones accessible")
	check(Profile.redeem_secret_code(" rkall ").ok and Profile._snapshot()==unlocked,"case insensitive repeated redemption idempotent")
	check(Profile.load_profile() and Profile._snapshot()==unlocked,"all access stored and reloaded")
	var malformed:Dictionary =unlocked.duplicate(true)
	malformed.all_missions_unlocked="true"
	var invalid_path:="user://rk_mission_flag_fixture.json"
	file=FileAccess.open(invalid_path,FileAccess.WRITE)
	file.store_string(JSON.stringify(malformed));file.close()
	var candidate:Dictionary =Profile._read_candidate(invalid_path)
	check(candidate.status=="valid" and not candidate.data.all_missions_unlocked,"nonboolean access flag never grants entry")
	Profile._remove(invalid_path)
	game.show_mastery()
	await tick()
	var available:=0
	var locked:=0
	for node in game.screen.find_children("*","Button",true,false):
		if node.text=="PREPARAR":available+=1
		elif node.text=="BLOQUEADO":locked+=1
	check(available==15 and locked==0 and Profile._snapshot()==unlocked,"mastery contract selector honors RKALL without inventing certificates or stars")
	game.show_lobby()
	await tick()
	await enter(button_text("JUGAR  →"))
	var setup_options:Array[Node]=game.screen.find_children("*","OptionButton",true,false)
	check(setup_options.size()>=2,"actual mission selector opened")
	if setup_options.size()<2:complete();return
	var diff_select:=setup_options[0] as OptionButton
	var enabled:=diff_select.item_count==5
	for d in diff_select.item_count:
		enabled=enabled and not diff_select.is_item_disabled(d) and not diff_select.get_item_text(d).contains("BLOQUEADO")
	check(enabled,"all five difficulty choices visibly enabled")
	diff_select.select(4)
	diff_select.item_selected.emit(4)
	await tick()
	setup_options=game.screen.find_children("*","OptionButton",true,false)
	var mode_select:=setup_options[1] as OptionButton
	mode_select.select(2)
	mode_select.item_selected.emit(2)
	await tick()
	check(game.difficulty==4 and game.mode==2,"real selector callbacks retain Infestación and Exterminio total")
	await enter(button_text("INICIAR MISIÓN"))
	for i in 60:
		if game.state=="arrival":break
		await tick(1)
	check(game.state=="arrival","actual UI can start the most difficult mission")
	if game.state!="arrival":complete();return
	await Mission.arrival(game)
	check(game.state=="playing" and game.difficulty==4 and game.mode==2 and Profile.active_session!=0,"high difficulty playable after real arrival")
	check(not Profile.redeem_secret_code("RKALL").ok,"redemption disabled during live mission")
	await Mission.depart(game)
	check(game.state=="result" and game.settled and not game.result_success,"normal exit and settlement still work")
	check(Profile.all_missions_unlocked and Profile.unlocked_difficulty()==0 and Profile.coins==25000.5 and Profile.matches==4 and Profile.wins==1 and Profile.career==before.career,"exiting without objective does not invent wins, licences or rewards")
	check(Profile.load_profile() and Profile.all_missions_unlocked and Profile.can_play(4,2),"settlement preserves persistent access")
	complete()
