extends Node
const Mission=preload("res://tests/mission_helper.gd")

var checks:=0
var failures:=0
const PATH= "user://rk_profile_v1.json"

func check(condition: bool, message: String) -> void:
	checks+=1
	if condition:
		print("PASS: ",message)
	else:
		failures+=1
		push_error("FAIL: "+message)

func write(path: String,value: String) -> void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	assert(f!=null)
	f.store_string(value)
	f.close()

func remove(path: String) -> void:
	if FileAccess.file_exists(path):
		assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path))==OK)

func _ready() -> void:
	call_deferred("run")

func rat(game: Node,id: String) -> RKRat:
	var r:=RKRat.new()
	game.world.add_child(r)
	r.position=Vector3(0,0,8.0)
	r.setup(id,game.stage,game.player,1.0)
	r.add_to_group("rats")
	r.set_physics_process(false)
	game.active_rats+=1
	r.eliminated.connect(game.on_rat_eliminated)
	return r

func run() -> void:
	# Refuse to run unless explicitly isolated, even if invoked accidentally.
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_economy_qa"):
		push_error("Use a fresh temporary RK test profile, never the user's profile.")
		get_tree().quit(2)
		return
	check(not FileAccess.file_exists(PATH),"isolated empty profile")
	# Harder progression: verify exact published prices and the increasing curve.
	check(RKRules.weapons().broom.price==0 and RKRules.weapons().pistol.price==200 and RKRules.weapons().shotgun.price==700,"current weapon acquisition prices")
	check(RKRules.suits().basic.price==0 and RKRules.suits().reinforced.price==600 and RKRules.suits().elite.price==3500,"current suit acquisition prices")
	check(RKRules.upgrade_price("broom",1)==15 and RKRules.upgrade_price("pistol",1)==30 and RKRules.upgrade_price("shotgun",1)==105,"accessible starter and more expensive firearm improvements")
	for id in RKRules.weapon_order():
		var increasing:=true
		for level in range(1,RKRules.MAX_WEAPON_LEVEL-1):
			increasing=increasing and RKRules.upgrade_price(id,level+1)>RKRules.upgrade_price(id,level)
		check(increasing,"progressive improvement prices "+id)
	for id in ["pistol","shotgun"]:
		Profile.coins=int(RKRules.weapons()[id].price)-1
		var short_balance:float =Profile.coins
		check(not Profile.buy_weapon(id) and Profile.coins==short_balance and not Profile.weapons.has(id),"one coin short never buys "+id)
	for id in ["reinforced","elite"]:
		Profile.coins=int(RKRules.suits()[id].price)-1
		var short_balance:float =Profile.coins
		check(not Profile.buy_suit(id) and Profile.coins==short_balance and id not in Profile.suits,"one coin short never buys "+id)
	Profile.coins=RKRules.upgrade_price("broom",1)-1
	check(not Profile.upgrade_weapon("broom",1) and Profile.weapons.broom==1 and Profile.coins==14,"one coin short never upgrades broom")
	Profile.coins=0
	check(not FileAccess.file_exists(PATH),"rejected economy operations do not write a profile")
	var old: Dictionary={"coins":12000,"total_kills":24,"matches":5,"wins":3,"weapons":{"broom":2,"pistol":4,"fake":9},"suits":["basic","reinforced","reinforced","fake"],"equipped_weapon":"pistol","equipped_suit":"reinforced","sensitivity":1.7,"quality":0,"touch":false}
	write(PATH,JSON.stringify(old))
	check(Profile.load_profile() and Profile.coins==12000 and Profile.total_kills==24 and Profile.matches==5 and Profile.wins==3,"unversioned v1 preserves balance and stats")
	check(Profile.weapons=={"broom":2,"pistol":4} and Profile.suits==["basic","reinforced"],"owned inventory normalized, unknowns rejected")
	check(Profile.equipped_weapon=="pistol" and Profile.equipped_suit=="reinforced" and is_equal_approx(Profile.sensitivity,1.7) and Profile.quality==0,"legacy equipment and settings")
	check(Profile.save_profile() and JSON.parse_string(FileAccess.get_file_as_string(PATH)).schema_version==Profile.SCHEMA_VERSION,"migration writes current schema")
	check(FileAccess.file_exists(PATH+".bak"),"previous valid copy retained")
	Profile.total_kills=400 # Rank needed by the items bought below.
	Mission.certify_qa_licenses()
	check(not Profile.buy_weapon("pistol") and not Profile.buy_suit("reinforced") and not Profile.buy_weapon("fake"),"existing and unknown purchases rejected")
	check(not Profile.equip_weapon("shotgun") and not Profile.equip_suit("elite"),"cannot equip unowned inventory")
	var price:=RKRules.upgrade_price("pistol",4)
	check(Profile.upgrade_weapon("pistol",4) and Profile.coins==12000-price and Profile.weapons.pistol==5,"upgrade removes exactly displayed price")
	var before:float =Profile.coins
	check(not Profile.upgrade_weapon("pistol",4) and Profile.coins==before and Profile.weapons.pistol==5,"stale queued upgrade cannot buy next level")
	check(Profile.buy_weapon("shotgun") and Profile.coins==before-RKRules.weapons().shotgun.price,"weapon purchase exact cost")
	check(not Profile.buy_weapon("shotgun"),"duplicate weapon purchase rejected")
	before=Profile.coins
	check(Profile.buy_suit("elite") and Profile.coins==before-RKRules.suits().elite.price,"suit purchase exact cost")
	check(not Profile.buy_suit("elite"),"duplicate suit purchase rejected")
	check(Profile.equip_weapon("pistol") and Profile.equip_suit("reinforced"),"owned gear equip persists")
	var saved:float =Profile.coins
	Profile.coins=0
	check(not Profile.upgrade_weapon("broom",Profile.weapons.broom) and not Profile.buy_weapon("fake"),"insufficient funds do not modify inventory")
	Profile.coins=saved
	Profile.coins=0
	check(Profile.load_profile() and Profile.coins==saved and Profile.weapons.pistol==5 and Profile.equipped_suit=="reinforced","reload fully restores latest profile")
	# Recovery after a crash between rotating old primary and replacing it.
	var latest:=FileAccess.get_file_as_string(PATH)
	write(PATH+".tmp",latest)
	remove(PATH)
	check(Profile.load_profile() and Profile.coins==saved,"interrupted rotation recovered from complete temp")
	check(Profile.save_profile(),"recovered temp safely promoted")
	write(PATH,"{ broken")
	check(Profile.load_profile() and Profile.coins==saved and not Profile.profile_warning.is_empty(),"corrupt primary recovers valid backup")
	check(Profile.save_profile() and FileAccess.file_exists(PATH+".damaged"),"corrupt bytes retained on subsequent save")
	# Malformed root cannot replace usable backup.
	write(PATH,'{"coins":"corrupt","weapons":{},"suits":[]}')
	check(Profile.load_profile() and Profile.coins==saved,"invalid core field recovers instead of zeroing money")
	check(Profile.save_profile(),"second damaged primary preserved separately")
	var new_data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(PATH))
	new_data.schema_version=999
	var future:=JSON.stringify(new_data)
	write(PATH,future)
	check(not Profile.load_profile() and Profile.write_blocked and not Profile.save_profile(),"future schema not overwritten")
	check(FileAccess.get_file_as_string(PATH)==future,"future schema bytes unchanged")
	write(PATH,latest)
	check(Profile.load_profile(),"resumes supported profile")
	# Failure injection: a directory occupies the temp file name.
	remove(PATH+".tmp")
	var tmp_path:=ProjectSettings.globalize_path(PATH+".tmp")
	check(DirAccess.make_dir_absolute(tmp_path)==OK,"fault injected without touching real profile")
	before=Profile.coins
	var level: int=Profile.weapons.broom
	check(not Profile.upgrade_weapon("broom",level) and Profile.coins==before and Profile.weapons.broom==level,"failed write rolls back purchase")
	var session: int=Profile.begin_mission()
	check(session>0 and Profile.begin_mission()==0,"one active session")
	check(not Profile.settle(41,2,false,session) and Profile.coins==before and Profile.active_session==session,"failed settlement retains exact retryable session")
	check(DirAccess.remove_absolute(tmp_path)==OK,"fault removed")
	check(Profile.settle(41,2,false,session) and Profile.coins==before+41,"retry settles once")
	check(not Profile.settle(41,2,false,session) and Profile.coins==before+41,"same persisted session cannot settle twice")
	check(Profile.load_profile() and Profile.last_settled_session==session,"settlement id persisted")
	check(not Profile.settle(41,2,false,session),"old session rejected after reload")
	# Real scene entry, actual death callbacks, duplicate signal, gold and result paths.
	Profile.equip_weapon("broom")
	var game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.mode=0
	game.difficulty=0
	game.start_match()
	await Mission.arrival(game)
	check(game.state=="playing","mission starts through actual entry")
	var current: int=game.mission_id
	game.start_match()
	check(game.mission_id==current and game.active_rats==20,"duplicate start ignored")
	var ordinary:=rat(game,"common")
	ordinary.hit(9999)
	ordinary.hit(9999)
	ordinary.eliminated.emit(ordinary)
	check(game.kills==1 and game.earned==0 and Mission.pending_reward(game)==1 and game.gold_time==0,"duplicate hit and signal count once; no non-gold bonus")
	var gold:=rat(game,"gold")
	gold.hit(9999)
	check(game.earned==0 and Mission.pending_reward(game)==501 and game.gold_time==RKRules.gold_duration(),"gold gives exactly 500 and activates")
	rat(game,"fast").hit(9999)
	check(game.earned==0 and Mission.pending_reward(game)==505,"fast base 2 doubled only by active gold")
	game.gold_time=5
	rat(game,"gold").hit(9999)
	rat(game,"tank").hit(9999)
	check(game.earned==0 and Mission.pending_reward(game)==1045 and game.gold_time==RKRules.gold_duration(),"second gold pays 500, resets not stacks")
	game.gold_time=0.01
	game._process(0.02)
	rat(game,"radio").hit(9999)
	check(game.earned==0 and Mission.pending_reward(game)==1055 and game.gold_time==0,"bonus expiry, base 10")
	rat(game,"mouse").hit(9999)
	check(game.earned==0 and Mission.pending_reward(game)==1055.5,"mouse earns exactly half a coin")
	await Mission.collect_all(game)
	check(game.earned==1055.5,"entire delivered ledger registers exact reward")
	var mission_earned: float=game.earned
	var mission_kills: int=game.kills
	before=Profile.coins
	var matches_before: int=Profile.matches
	game.pause_match()
	check(DirAccess.make_dir_absolute(tmp_path)==OK,"inject failure during actual paused abandonment")
	await Mission.depart(game)
	check(not game.settled and game.state=="result" and Profile.coins==before and game.earned==mission_earned,"failed departure result holds delivered earnings for retry")
	game.start_match()
	check(game.mission_id==current and game.state=="result","cannot overwrite failed result with new mission")
	# Integration regression: Back cannot bypass the pending-result retry gate.
	var back := InputEventJoypadButton.new()
	back.button_index=JOY_BUTTON_B
	back.pressed=true
	Input.parse_input_event(back)
	await get_tree().process_frame
	back=InputEventJoypadButton.new()
	back.button_index=JOY_BUTTON_B
	back.pressed=false
	Input.parse_input_event(back)
	await get_tree().process_frame
	check(game.state=="result" and not game.settled and game.earned==mission_earned,"TV Back cannot discard failed settlement")
	game.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check(game.state=="result" and not game.settled and game.earned==mission_earned,"Android Back cannot discard failed settlement")
	check(DirAccess.remove_absolute(tmp_path)==OK,"allow actual result retry")
	game.finish_match(false,"Misión abandonada")
	check(game.settled and game.state=="result" and Profile.coins==before+mission_earned and Profile.matches==matches_before+1,"retry after departure settles delivered earned once")
	check(game.kills==mission_kills,"result retains earned kills")
	game.finish_match(true,"duplicate")
	check(Profile.coins==before+mission_earned and Profile.matches==matches_before+1,"duplicate finish no payment")
	game.start_match()
	await Mission.arrival(game)
	check(game.mission_id==current+1 and game.earned==0 and game.gold_time==0,"next mission starts with fresh reward and bonus")
	game.finish_if_current(current,"stale deferred callback")
	check(game.state=="playing" and not game.settled,"stale deferred callback cannot finish next mission")
	# Exact bases at all five difficulties independent of generation probabilities.
	await Mission.depart(game)
	for difficulty in 5:
		game.difficulty=difficulty
		game.mode=0
		game.start_match()
		await Mission.arrival(game)
		var expected: float=0.0
		for id in ["mouse","common","fast","mutant","radio","tank","gold"]:
			rat(game,id).hit(9999)
			expected+=float(RKRules.species()[id].reward)
			check(game.earned==0 and Mission.pending_reward(game)==expected,"difficulty "+str(difficulty)+": base "+id)
		await Mission.depart(game)
	# Actual WM close (playing and paused variants are exercised in separate
	# processes by the shell harness below, because quit is the real action).
	print("RK ECONOMY CHECKS ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
