extends Node

const ROLES=["collector","assistant","combat_assistant"]
var game:Node
var checks:=0
var failures:=0

func _ready()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if ok:print("PASS: ",label)
	else:failures+=1;push_error("FAIL: "+label)
func tick(n:int=3)->void:
	for i in n:await get_tree().process_frame
func key(code:Key)->void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=code;e.physical_keycode=code;e.pressed=down
		Input.parse_input_event(e)
		await tick(2)
func pad(code:JoyButton)->void:
	for down in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.device=0;e.button_index=code;e.pressed=down
		Input.parse_input_event(e)
		await tick(2)
func click(control:Control)->void:
	if not is_instance_valid(control):return
	control.grab_focus()
	await tick()
	var at:=control.get_global_rect().get_center()
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.position=at;e.global_position=at
		e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down
		get_viewport().push_input(e,true)
		await tick(2)
func toggle(role:String,slot:int)->CheckButton:
	return game.screen.find_child("MissionHelper_"+role+("" if slot==0 else "_"+str(slot)),true,false) as CheckButton
func shop_card(catalog:RKShopCatalog,role:String,slot:int)->Button:
	for i in catalog.entries.size():
		var item:=catalog.entries[i]
		if item.kind=="robot" and item.role==role and item.slot==slot:return catalog.cards[i]
	return null
func all_max()->bool:
	for role in ROLES:
		if Profile.helper_levels(role)!=[3,3,3]:return false
	return true
func complete()->void:
	print("RK HELPER ROSTER ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_helper_roster_qa"):
		get_tree().quit(2);return
	if OS.get_cmdline_user_args().has("verify"):
		check(Profile.SCHEMA_VERSION==11 and all_max(),"fresh process preserves all nine helpers")
		check(Profile.coins==92360.5 and Profile.career[0][1]==2 and Profile.career[1][1]==3 and Profile.unlocked_difficulty()==2,"fresh process preserves exact wallet and real license")
		check(Profile.all_missions_unlocked and Profile.available_difficulty()==4 and Profile.mastery[0][1]==15 and Profile.weapon_seals=={"pistol":2},"fresh process preserves RKALL, mastery and seals")
		check(Profile.matches==5 and Profile.wins==2 and Profile.total_kills==100 and Profile.equipped_weapon=="pistol","fresh process preserves legitimate career history and equipped item")
		complete();return
	check(not FileAccess.file_exists(Profile.SAVE_PATH),"fresh isolated profile")
	Profile._apply(Profile._defaults())
	Profile.coins=100000.5
	Profile.total_kills=100
	Profile.matches=5
	Profile.wins=2
	Profile.career[0][1]=2
	Profile.mastery[0][1]=15
	Profile.weapons["pistol"]=3
	Profile.weapon_seals={"pistol":2}
	Profile.equipped_weapon="pistol"
	Profile.all_missions_unlocked=true
	Profile.equipment["collector"]=3
	Profile.equipment["assistant"]=2
	Profile.equipment["combat_assistant"]=4
	Profile.sensitivity=.9
	Profile.quality=0
	var legacy:Dictionary =Profile._snapshot()
	legacy.schema_version=10
	legacy.erase("helper_slots")
	var file:=FileAccess.open(Profile.SAVE_PATH,FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy));file.close()
	check(Profile.load_profile() and Profile.helper_levels("collector")==[2,0,0] and Profile.helper_levels("assistant")==[1,0,0] and Profile.helper_levels("combat_assistant")==[3,0,0],"schema-ten migrates only original helper tier, no free second or third")
	check(Profile.coins==100000.5 and Profile.total_kills==100 and Profile.matches==5 and Profile.wins==2 and Profile.equipped_weapon=="pistol","migration preserves exact money and inventory")
	check(Profile.all_missions_unlocked and Profile.available_difficulty()==4 and Profile.unlocked_difficulty()==1 and Profile.mastery[0][1]==15 and Profile.weapon_seals=={"pistol":2},"migration preserves RKALL, genuine licenses, mastery and seals")
	check(Profile.equipment_value("collector")==2 and Profile.equipment_value("assistant")==1 and Profile.equipment_value("combat_assistant")==3,"legacy helper API remains slot zero")
	check(Profile.save_profile() and JSON.parse_string(FileAccess.get_file_as_string(Profile.SAVE_PATH)).schema_version==11,"schema eleven saved atomically")
	var price_ok:=true
	for role in ROLES:
		for tier in 3:
			var base:int=RKRules.equipment_upgrades()[role].costs[tier]
			price_ok=price_ok and RKRules.helper_price(role,0,tier)==base and RKRules.helper_price(role,1,tier)==ceili(base*1.6) and RKRules.helper_price(role,2,tier)==ceili(base*2.4)
	check(price_ok,"all three tiers and roles retain original slot-zero costs with exact increasing extra-slot prices")
	var before:Dictionary =Profile._snapshot()
	check(not Profile.upgrade_helper("collector",2,0) and not Profile.helper_lock("collector",2).is_empty() and Profile._snapshot()==before,"cannot skip previous helper even with RKALL")
	check(not Profile.upgrade_helper("unknown",0,0) and not Profile.upgrade_helper("collector",-1,0) and not Profile.upgrade_helper("collector",3,0),"invalid role and slot rejected")
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await tick()
	game.open_match_setup()
	await tick()
	var disabled_ok:=true
	for role in ROLES:
		for slot in range(1,3):
			var b:=toggle(role,slot)
			disabled_ok=disabled_ok and b!=null and b.disabled and not b.button_pressed and b.focus_mode==Control.FOCUS_NONE
	check(disabled_ok,"unowned extra mission selectors visibly disabled")
	game.show_shop()
	await tick()
	var catalog:=game.screen.get_node("ShopCatalog") as RKShopCatalog
	check(is_instance_valid(catalog) and catalog.entries.size()==33,"actual showroom opens with nine independent service cards")
	var distinct:Dictionary={}
	for item in catalog.entries:
		if item.kind=="robot":distinct[item.id]=true
	check(distinct.size()==9 and shop_card(catalog,"collector",0)!=null and shop_card(catalog,"assistant",2)!=null and shop_card(catalog,"combat_assistant",2)!=null,"all nine cards have unique real UI identities")
	var card:=shop_card(catalog,"collector",1)
	card.grab_focus()
	await tick()
	check(catalog.title.text.contains("#2") and catalog.price_label.text.contains("1360") and not catalog.action.disabled,"second collector card displays exact purchase price and identity")
	catalog.action.grab_focus()
	await tick()
	await key(KEY_ENTER)
	check(Profile.helper_levels("collector")==[2,1,0] and Profile.coins==98640.5,"actual keyboard purchase buys only collector two at exact price")
	check(not Profile.upgrade_helper("collector",1,0) and Profile.coins==98640.5,"stale expected tier cannot duplicate a purchase")
	var tmp:=ProjectSettings.globalize_path(Profile.SAVE_PATH+".tmp")
	var prior:Dictionary =Profile._snapshot()
	check(DirAccess.make_dir_absolute(tmp)==OK,"real storage failure injected")
	check(not Profile.upgrade_helper("collector",1,1) and Profile._snapshot()==prior,"failed extra-helper upgrade rolls back both wallet and tier")
	check(DirAccess.remove_absolute(tmp)==OK and Profile.load_profile() and Profile._snapshot()==prior,"failed transaction leaves exact last good profile")
	catalog._refresh()
	# Two queued activations in one frame must not advance two levels.
	catalog.action.pressed.emit()
	catalog.action.pressed.emit()
	await tick()
	check(Profile.helper_levels("collector")==[2,2,0] and Profile.coins==95680.5,"duplicate same-frame UI presses charge exactly one independent evolution")
	check(Profile.helper_lock("collector",2).contains("Difícil") and not Profile.upgrade_helper("collector",2,0),"RKALL mission access does not bypass genuine slot-three license")
	# Disposable certification fixture opens the real next gate; no production shortcut.
	Profile.career[1][1]=3
	check(Profile.save_profile() and Profile.unlocked_difficulty()==2 and Profile.helper_lock("collector",2).is_empty(),"genuine second license opens third slot")
	card=shop_card(catalog,"collector",2)
	card.grab_focus()
	await tick()
	catalog._refresh()
	check(catalog.title.text.contains("#3") and catalog.price_label.text.contains("2040") and not catalog.action.disabled,"third collector price and unlock visible in actual catalog")
	await click(catalog.action)
	check(Profile.helper_levels("collector")==[2,2,1] and Profile.coins==93640.5,"third collector purchased independently via actual pointer UI")
	game.show_equipment_upgrades()
	await tick()
	var buy:=game.screen.find_child("Equipment_assistant_1",true,false) as Button
	check(is_instance_valid(buy) and buy.text.contains("560") and not buy.disabled,"equipment screen has independent second transport cost")
	buy.grab_focus()
	await tick()
	await key(KEY_ENTER)
	check(Profile.helper_levels("assistant")==[1,1,0] and Profile.coins==93080.5,"actual equipment menu buys exact transport slot")
	game.show_shop()
	await tick()
	catalog=game.screen.get_node("ShopCatalog") as RKShopCatalog
	card=shop_card(catalog,"combat_assistant",1)
	card.grab_focus()
	await tick()
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(get_viewport().gui_get_focus_owner()==catalog.action and catalog.action.text.contains("720"),"TV direction reaches distinct second combat purchase")
	await pad(JOY_BUTTON_A)
	check(Profile.helper_levels("combat_assistant")==[3,1,0] and Profile.coins==92360.5,"TV confirm buys only second combat helper")
	check(Profile.load_profile() and Profile.helper_levels("collector")==[2,2,1] and Profile.helper_levels("assistant")==[1,1,0] and Profile.helper_levels("combat_assistant")==[3,1,0],"mixed individual tiers persist across reload")
	var malformed:Dictionary =Profile._snapshot()
	malformed.helper_slots["assistant"]=[0,3]
	var invalid_path:="user://rk_helper_orphan_fixture.json"
	file=FileAccess.open(invalid_path,FileAccess.WRITE)
	file.store_string(JSON.stringify(malformed));file.close()
	var candidate:Dictionary =Profile._read_candidate(invalid_path)
	check(candidate.status=="valid" and not candidate.data.helper_slots.has("assistant"),"malformed orphan third helper does not fabricate ownership")
	Profile._remove(invalid_path)
	var credentials:Dictionary =Profile._snapshot()
	check(Profile.redeem_secret_code("RKMAX").ok and all_max(),"RKMAX intentionally maxes all nine helpers")
	check(Profile.coins==credentials.coins and Profile.career==credentials.career and Profile.mastery==credentials.mastery and Profile.weapon_seals==credentials.weapon_seals and Profile.all_missions_unlocked,"RKMAX preserves wallet, actual credentials and existing RKALL")
	var maxed:Dictionary =Profile._snapshot()
	check(Profile.redeem_secret_code("RKMAX").ok and Profile._snapshot()==maxed,"repeat max is idempotent")
	game.open_match_setup()
	await tick()
	var selected:=true
	for role in ROLES:
		for slot in 3:
			var b:=toggle(role,slot)
			selected=selected and b!=null and not b.disabled and b.button_pressed and game.helper_selected(role,slot)
	check(selected,"all nine owned helpers default individually selected")
	var second:=toggle("collector",1)
	second.grab_focus()
	await tick()
	await key(KEY_SPACE)
	check(not game.helper_selected("collector",1) and game.helper_selected("collector",0) and game.helper_selected("collector",2),"keyboard toggles only the selected collector slot")
	await click(toggle("assistant",2))
	check(not game.helper_selected("assistant",2) and game.helper_selected("assistant",0) and game.helper_selected("assistant",1),"touch-emulated pointer toggles only third transport")
	game.show_match_setup()
	await tick()
	check(not toggle("collector",1).button_pressed and not toggle("assistant",2).button_pressed and toggle("combat_assistant",2).button_pressed,"rebuilding same setup retains individual selections")
	game.open_match_setup()
	await tick()
	check(toggle("collector",1).button_pressed and toggle("assistant",2).button_pressed and Profile._snapshot()==maxed,"new preparation restores defaults without changing purchases or credentials")
	complete()
