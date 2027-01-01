extends Node

var checks:=0
var failures:=0
var game:Node
const FIXTURE="user://rk_profile_precision_fixture.json"

func check(ok:bool,desc:String)->void:
	checks+=1
	if ok:print("PASS: ",desc)
	else:failures+=1;push_error("FAIL: "+desc)

func _ready()->void:call_deferred("run")

func slider_value(value:float)->void:
	game.show_settings()
	await get_tree().process_frame
	var controls:Array[Node]=game.screen.find_children("*","HSlider",true,false)
	if controls.size()!=1:
		push_error("FAIL: expected real sensitivity slider")
		failures+=1;return
	var slider:=controls[0] as HSlider
	slider.value=value
	await get_tree().process_frame

func redeem_ui(code:String)->Label:
	game.show_secret_codes()
	await get_tree().process_frame
	var entry:=game.screen.find_child("SecretCodeEntry",true,false) as LineEdit
	entry.text=code
	entry.text_submitted.emit(code)
	await get_tree().process_frame
	return game.screen.find_child("SecretFeedback",true,false) as Label

func write_fixture(data:String)->void:
	var f:=FileAccess.open(FIXTURE,FileAccess.WRITE)
	assert(f!=null)
	f.store_string(data)
	f.flush()
	f.close()

func check_verified(data:Dictionary,mutated:Dictionary,desc:String)->void:
	var text:=JSON.stringify(mutated,"",true,true)
	write_fixture(text)
	check(Profile._verify_written_snapshot(FIXTURE,text,data,OK).is_empty(),desc)

func run()->void:
	var isolated:=OS.get_environment("XDG_DATA_HOME").contains("rk_profile_precision_qa") or (OS.has_feature("windows") and OS.get_environment("APPDATA").contains("rk_profile_precision_qa"))
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or OS.get_environment("RK_PROFILE_FIX_QA")!="1" or not isolated:
		get_tree().quit(2);return
	var fresh:=not FileAccess.file_exists(Profile.SAVE_PATH) and not FileAccess.file_exists(Profile.SAVE_PATH+".bak") and not FileAccess.file_exists(Profile.SAVE_PATH+".tmp")
	print("RK PROFILE PRECISION ENV ",OS.get_name()," debug=",OS.is_debug_build()," fresh=",fresh)
	check(fresh and Profile.coins==0.0 and Profile.total_kills==0,"fresh zero-coin profile")
	if not fresh:get_tree().quit(1);return
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	# Exact reported failure route: open settings on a new profile, move real
	# HSlider to a value known to differ after JSON decode, then redeem.
	await slider_value(.9)
	check(Profile.save_error.is_empty() and FileAccess.file_exists(Profile.SAVE_PATH),"fresh profile saves after sensitivity 0.9")
	var feedback:=await redeem_ui("RK10000")
	check(Profile.coins==10000.0 and feedback.text.contains("10.000") and Profile.save_error.is_empty(),"RK10000 succeeds from zero in actual code menu")
	var wallet:=game.screen.find_child("WalletAmount",true,false) as Label
	check(wallet.text.contains("10000") and Profile.total_kills==0,"wallet updates without changing career history")
	var snap:Dictionary =Profile._snapshot()
	check(Profile.load_profile() and Profile._snapshot()==snap,"first reward survives exact reload")
	# Other observed failure values 1.4 and 1.7, both actual slider events.
	await slider_value(1.4)
	feedback=await redeem_ui("RKMAX")
	check(feedback.text.contains("máximo") and Profile.save_error.is_empty() and Profile.coins==10000.0,"RKMAX succeeds after sensitivity 1.4, no coin change")
	var all_max:=true
	for id in RKRules.weapon_order():all_max=all_max and Profile.weapons.get(id,0)==RKRules.MAX_WEAPON_LEVEL
	for id in RKRules.equipment_upgrades():all_max=all_max and Profile.equipment_level(id)==RKRules.equipment_upgrades()[id].values.size()
	check(all_max and Profile.suits==RKRules.suit_order() and Profile.traps==RKRules.trap_order(),"expanded arsenal and logistics maxed")
	check(Profile.career==RKRules.career_empty() and Profile.unlocked_difficulty()==0 and Profile.total_kills==0 and Profile.wins==0 and Profile.matches==0,"no fabricated career progress")
	await slider_value(1.7)
	feedback=await redeem_ui("RK10000")
	check(Profile.coins==20000.0 and feedback.text.contains("10.000") and Profile.save_error.is_empty(),"repeat award after sensitivity 1.7")
	snap=Profile._snapshot()
	check(Profile.load_profile() and Profile._snapshot()==snap,"both codes survive persisted exact semantic reload")
	# Exercise every supported HSlider increment and ensure confirmed value is
	# preserved to finer precision than anything visible in the settings UI.
	game.show_settings()
	await get_tree().process_frame
	var slider:=game.screen.find_children("*","HSlider",true,false)[0] as HSlider
	var every:=true
	for n in range(3,26):
		slider.value=float(n)/10.0
		var current:Dictionary =Profile._snapshot()
		every=every and Profile.save_error.is_empty() and absf(Profile.sensitivity-float(n)/10.0)<1e-12
		every=every and Profile.load_profile() and Profile._snapshot()==current
	check(every,"all 23 actual slider increments save and reload")
	check(Profile.coins==20000.0 and Profile.total_kills==0 and Profile.weapons.get("nova_launcher",0)==RKRules.MAX_WEAPON_LEVEL,"settings preserve balance and max inventory")
	# Regression for legacy fractional sensitivity without a UI adjustment.
	Profile.sensitivity=1.23456789123456
	check(Profile.save_profile() and absf(Profile.sensitivity-1.23456789123456)<1e-12,"legacy precise sensitivity survives the guarded transaction")
	snap=Profile._snapshot()
	check(Profile.load_profile() and Profile._snapshot()==snap,"normalization is idempotent")
	# Disk readback must be byte-identical AND pass semantic validation.
	var encoded:=JSON.stringify(snap,"",true,true)
	write_fixture(encoded)
	check(not Profile._verify_written_snapshot(FIXTURE,encoded,snap,OK).is_empty(),"correct exact bytes and semantic state verified")
	var changed:Dictionary =snap.duplicate(true)
	changed.coins+=1.0
	write_fixture(JSON.stringify(changed,"",true,true))
	check(Profile._verify_written_snapshot(FIXTURE,encoded,snap,OK).is_empty(),"unexpected bytes rejected even with valid JSON")
	check_verified(snap,changed,"changed currency rejected even when serialized bytes match provided text")
	changed=snap.duplicate(true)
	changed.equipment.bag=1
	check_verified(snap,changed,"changed inventory rejected")
	changed=snap.duplicate(true)
	changed.career[0][0]=1
	check_verified(snap,changed,"changed career rejected")
	changed=snap.duplicate(true)
	changed.sensitivity=.5
	check_verified(snap,changed,"material sensitivity change rejected")
	changed=snap.duplicate(true)
	changed.schema_version=999
	check_verified(snap,changed,"future profile schema rejected")
	write_fixture("{bad-json")
	check(Profile._verify_written_snapshot(FIXTURE,"{bad-json",snap,OK).is_empty(),"malformed JSON rejected")
	write_fixture(encoded)
	check(Profile._verify_written_snapshot(FIXTURE,encoded,snap,ERR_FILE_CANT_WRITE).is_empty(),"I/O error rejected despite intact bytes")
	# A practical disk failure must undo the canje, not grant free money.
	var path:=ProjectSettings.globalize_path(Profile.SAVE_PATH+".tmp")
	check(DirAccess.make_dir_absolute(path)==OK,"create isolated simulated disk failure")
	check(not Profile.redeem_secret_code("RK10000").ok and Profile._snapshot()==snap,"failed commit leaves exact memory intact")
	check(DirAccess.remove_absolute(path)==OK,"remove isolated failure fixture")
	check(Profile.load_profile() and Profile._snapshot()==snap,"failed commit leaves last good save intact")
	print("RK PROFILE SAVE PRECISION ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
