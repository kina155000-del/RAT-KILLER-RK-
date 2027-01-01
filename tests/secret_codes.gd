extends Node
var checks:=0
var failures:=0
var game:Node

func check(ok:bool,msg:String)->void:
	checks+=1
	if ok:print("PASS: ",msg)
	else:failures+=1;push_error("FAIL: "+msg)

func _ready()->void:call_deferred("run")

func tick(n:int=3)->void:
	for i in n:await get_tree().process_frame

func click(control:Control)->void:
	var at:=control.get_global_rect().get_center()
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=at
		event.global_position=at
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		get_viewport().push_input(event,true)
		await tick()

func key(code:Key,character:int=0)->void:
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.physical_keycode=code
		event.unicode=character if down else 0
		event.pressed=down
		Input.parse_input_event(event)
		await tick()

func pad(code:JoyButton)->void:
	for down in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.device=0
		event.button_index=code
		event.pressed=down
		Input.parse_input_event(event)
		await tick()

func find(name:String)->Control:
	return game.screen.find_child(name,true,false) as Control

func button_text(value:String)->Button:
	for candidate in game.screen.find_children("*","Button",true,false):
		if candidate.text==value:return candidate
	return null

func enter_text(value:String)->void:
	for c in value:
		var unicode:=c.unicode_at(0)
		await key(unicode as Key,unicode)

func capture(file_name:String)->void:
	if OS.get_environment("RK_SECRET_CAPTURE")!="1":return
	await RenderingServer.frame_post_draw
	var img:=get_viewport().get_texture().get_image()
	if img!=null and not img.is_empty():
		assert(img.save_png("res://captures/"+file_name)==OK)

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_secret_qa"):
		get_tree().quit(2);return
	check(not FileAccess.file_exists(Profile.SAVE_PATH),"isolated profile")
	Profile._apply(Profile._defaults())
	Profile.coins=50.5
	Profile.total_kills=27
	Profile.matches=4
	Profile.wins=2
	Profile.weapons["pistol"]=3
	Profile.equipped_weapon="pistol"
	Profile.quality=0
	check(Profile.save_profile(),"initial transactional save")
	var before:Dictionary =Profile._snapshot()
	check(not Profile.redeem_secret_code("unknown").ok and Profile._snapshot()==before,"invalid code does not alter profile")
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await tick()
	await click(button_text("CONFIGURACIÓN"))
	await tick()
	check(game.state=="menu" and button_text("CÓDIGOS SECRETOS  →")!=null,"settings exposes secret-code page")
	var opener:=button_text("CÓDIGOS SECRETOS  →")
	if opener==null:get_tree().quit(1);return
	opener.grab_focus()
	await tick()
	await key(KEY_ENTER)
	await tick()
	var field:=find("SecretCodeEntry") as LineEdit
	var redeem:=find("SecretRedeem") as Button
	var result:=find("SecretFeedback") as Label
	check(field!=null and redeem!=null and result!=null and game.state=="menu","actual code page opened")
	if field==null or redeem==null or result==null:get_tree().quit(1);return
	check(game.player==null,"no live player while typing in lobby")
	await click(field)
	await enter_text("RK10000")
	check(field.text=="RK10000","physical keyboard input accepted")
	await key(KEY_ENTER)
	check(Profile.coins==10050.5 and field.text.is_empty() and result.text.contains("10.000"),"enter grants exactly 10,000 and clears code")
	check((find("WalletAmount") as Label).text.contains("10050,5"),"wallet refreshed")
	await capture("RK_Secret_Coins.png")
	await click(redeem)
	check(Profile.coins==10050.5,"blank repeat activation cannot duplicate reward")
	await click(field)
	await enter_text("RK10000")
	await click(redeem)
	check(Profile.coins==20050.5,"intentional second entry earns exactly 10,000")
	await click(field)
	await enter_text("WRONG")
	await click(redeem)
	check(Profile.coins==20050.5 and result.text.contains("no reconocido"),"UI rejects unknown code")
	# Software on-screen keypad and mouse/touch-emulated GUI.
	await click(find("SecretKeyR"))
	await click(find("SecretKeyK"))
	await click(find("SecretKeyM"))
	await click(find("SecretKeyA"))
	await click(find("SecretKeyX"))
	check(field.text=="RKMAX","on-screen keypad composes second code")
	await click(redeem)
	check(Profile.coins==20050.5 and field.text.is_empty() and result.text.contains("máximo"),"max code spends no coins")
	var all_max:=true
	for id in RKRules.weapon_order():all_max=all_max and Profile.weapons.get(id,0)==RKRules.MAX_WEAPON_LEVEL
	check(all_max,"all weapons including current arsenal maxed")
	check(Profile.suits==RKRules.suit_order() and Profile.traps==RKRules.trap_order(),"all suits and traps unlocked")
	all_max=true
	for id in RKRules.equipment_upgrades():all_max=all_max and Profile.equipment_level(id)==RKRules.equipment_upgrades()[id].values.size()
	check(all_max,"all equipment upgrades reach individual caps")
	check(Profile.helper_levels("assistant")==[3,3,3] and Profile.helper_levels("collector")==[3,3,3] and Profile.helper_levels("combat_assistant")==[3,3,3] and Profile.equipment_value("carry")==5 and Profile.equipment_value("bag")==48,"transport and collection robots, five bags and 24 units each")
	check(Profile.total_kills==27 and Profile.matches==4 and Profile.wins==2 and Profile.equipped_weapon=="pistol","career history and equipment selection preserved")
	check(Profile.career==before.career and Profile.mastery==before.mastery and Profile.weapon_seals==before.weapon_seals and Profile.unlocked_difficulty()==0 and Profile.available_difficulty()==0 and Profile.equipment_value("truck")==55 and Profile.equipment_value("combat_assistant")==3 and Profile.weapons.get("nova_launcher",0)==RKRules.MAX_WEAPON_LEVEL,"new truck, exterminator and expanded arsenal maxed without fabricating licence history")
	await capture("RK_Secret_Max.png")
	var maxed:Dictionary =Profile._snapshot()
	check(Profile.redeem_secret_code(" rkmax ").ok and Profile._snapshot()==maxed,"case insensitive repeated max is idempotent")
	check(Profile.load_profile() and Profile._snapshot()==maxed,"both codes persist across reload")
	# D-pad navigation path through the exact virtual key controls.
	game.tv_mode=true
	game.show_secret_codes()
	await tick()
	check(get_viewport().gui_get_focus_owner()==find("SecretKeyA"),"TV mode focuses first on-screen key")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(get_viewport().gui_get_focus_owner()==find("SecretKeyM"),"D-pad selects next alphabet row")
	await pad(JOY_BUTTON_A)
	field=find("SecretCodeEntry") as LineEdit
	check(field.text=="M","TV A activates virtual key")
	await pad(JOY_BUTTON_DPAD_UP)
	check(get_viewport().gui_get_focus_owner()==find("SecretKeyA"),"D-pad upward returns first row")
	await pad(JOY_BUTTON_A)
	check(field.text=="MA","TV second key appended")
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(get_viewport().gui_get_focus_owner()==button_text("BORRAR ÚLTIMO"),"TV D-pad reaches keypad editing controls")
	await pad(JOY_BUTTON_A)
	check(field.text=="M","TV backspace via keypad")
	await click(button_text("LIMPIAR"))
	check(field.text.is_empty(),"clear keypad action")
	await pad(JOY_BUTTON_B)
	check(game.state=="lobby" and game.player==null,"TV Back exits code menu safely")
	# Journal guard, persistent failure guard, overflow guard, and atomic rollback.
	Profile.active_session=1
	check(not Profile.redeem_secret_code("RK10000").ok and Profile._snapshot()==maxed,"active mission cannot redeem")
	Profile.active_session=0
	Profile.write_blocked=true
	check(not Profile.redeem_secret_code("RK10000").ok and Profile._snapshot()==maxed,"blocked profile does not grant coins")
	Profile.write_blocked=false
	var tmp:=ProjectSettings.globalize_path(Profile.SAVE_PATH+".tmp")
	check(DirAccess.make_dir_absolute(tmp)==OK,"simulated write failure fixture")
	check(not Profile.redeem_secret_code("RK10000").ok and Profile._snapshot()==maxed,"failed disk transaction rolls back reward")
	check(DirAccess.remove_absolute(tmp)==OK,"restore writable fixture")
	check(Profile.load_profile() and Profile._snapshot()==maxed,"rollback retains last persisted profile")
	Profile.coins=float(Profile.MAX_COUNTER)-500.0
	var cap:float =Profile.coins
	check(not Profile.redeem_secret_code("RK10000").ok and Profile.coins==cap,"wallet limit never underpays")
	print("RK SECRET CODES ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
