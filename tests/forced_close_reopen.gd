extends Node
const Mission=preload("res://tests/mission_helper.gd")
const MARKER="user://rk_crash_qa_ready.txt"

func _ready()->void:
	call_deferred("run")

func ensure(ok:bool, message:String)->bool:
	if not ok:
		push_error("FAIL: "+message)
		get_tree().quit(1)
		return false
	print("PASS: "+message)
	return true

func boot_game()->Node:
	var tree:=get_tree()
	var error:=tree.change_scene_to_file("res://startup.tscn")
	if error!=OK:return null
	var deadline:=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline:
		await tree.process_frame
		var scene:=tree.current_scene
		if is_instance_valid(scene) and "state" in scene and scene.state=="lobby":
			return scene
		if is_instance_valid(scene) and "retry" in scene and is_instance_valid(scene.retry) and scene.retry.visible:
			push_error("FAIL: startup retry screen for "+Profile.equipped_weapon)
			return null
	return null

func enter_mission(game:Node)->bool:
	game.show_match_setup()
	game.request_match()
	var deadline:=Time.get_ticks_msec()+20000
	while game.state=="loading" and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	if game.state!="arrival":return false
	await Mission.arrival(game)
	return game.state=="playing" and Profile.active_session>0

func run()->void:
	# This QA is strictly opt-in and runs only under the orchestrator's isolated
	# user directory (XDG_DATA_HOME on Linux, APPDATA on Windows).
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not (OS.get_environment("XDG_DATA_HOME").contains("rk_crash_qa") or OS.get_environment("APPDATA").contains("rk_crash_qa")):
		get_tree().quit(2);return
	if OS.get_environment("RK_EXPECT_RELEASE")=="1":
		if not ensure(not OS.is_debug_build(),"actual exported release (not editor or debug)"):return
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3:
		get_tree().quit(2);return
	var phase:=args[0]
	var weapon_id:=args[1]
	var cargo:=args[2]=="cargo"
	# Retain a QA observer outside the current scene; the game opens via the
	# same startup.tscn and auto-enter transition as a normal launch.
	reparent(get_tree().root)
	if phase=="prepare":
		if not ensure(Profile.coins==0 and Profile.matches==0 and Profile.active_session==0,"fresh test profile"):return
		Profile.coins=1234.5
		Profile.quality=0
		Profile.violence=0
		Profile.sensitivity=0.90000000000000013
		Profile.weapons[weapon_id]=2
		if not ensure(Profile.equip_weapon(weapon_id),"equipped profile saved "+weapon_id):return
		get_tree().quit(0);return
	var paid:=0.5 if cargo else 0.0
	if not ensure(Profile.equipped_weapon==weapon_id and Profile.weapons[weapon_id]==2,"equipped item and level retained "+weapon_id):return
	if not ensure(not Profile.write_blocked and Profile.active_session==0,"profile ready without stale session"):return
	var game:Node=await boot_game()
	if not ensure(is_instance_valid(game),"actual startup reaches lobby "+weapon_id):return
	if not ensure(is_instance_valid(game.lobby_avatar) and game.lobby_avatar.has_node("EquippedWeapon"),"equipped 3D avatar visible"):return
	var visible: Node3D=game.lobby_avatar.get_node("EquippedWeapon")
	if weapon_id in RKExpandedArsenal.ids():
		if not ensure(visible.get_meta("rk_original_modular",false),"correct procedural equipped model, not placeholder"):return
	else:
		if not ensure(visible.get_meta("rk_weapon_asset","")=="res://assets/arsenal/weapon_%s.glb" % weapon_id,"correct imported equipped model"):return
	if phase=="boot":
		get_tree().quit(0);return
	if phase=="crash":
		if not ensure(Profile.coins==1234.5 and Profile.matches==0,"original wallet and stats"):return
		if not ensure(await enter_mission(game),"actual mission ready for external process kill"):return
		if cargo:
			var rat:=RKRat.new()
			game.world.add_child(rat)
			rat.position=Vector3(0,0,8.0)
			rat.setup("mouse",game.stage,game.player,1.0)
			rat.set_physics_process(false)
			game.active_rats+=1
			rat.eliminated.connect(game.on_rat_eliminated)
			rat.hit(9999)
			# Godot release builds compile out assert() arguments. Do not
			# use the shared debug helper whose assertion invokes collect().
			var mouse_id:=0
			for id in game.cleanup.records:
				if game.cleanup.records[id].state=="floor" and game.cleanup.records[id].species=="mouse":
					mouse_id=id
					break
			if not ensure(mouse_id>0,"actual collectible rodent created"):return
			game.player.global_position=game.cleanup.records[mouse_id].position+Vector3(0,0.12,0.5)
			if not ensure(game.cleanup.collect(mouse_id),"real bag collected, even in exported release"):return
			game.player.global_position=game.vehicle.load_position()+Vector3(0,0.12,0)
			Mission.aim_load(game)
			game.interact()
			if not ensure(game.cleanup.delivered_reward==0.5,"real truck deposit journaled"):return
			var undelivered:=RKRat.new()
			game.world.add_child(undelivered)
			undelivered.position=Vector3(0,0,8.0)
			undelivered.setup("gold",game.stage,game.player,1.0)
			undelivered.set_physics_process(false)
			game.active_rats+=1
			undelivered.eliminated.connect(game.on_rat_eliminated)
			undelivered.hit(9999)
		if not ensure(Profile.coins==1234.5 and Profile.cargo_reward==paid and Profile.cargo_delivered==int(cargo) and Profile.cargo_session==(1 if cargo else 0),"only delivered work checkpointed"):return
		var marker:=FileAccess.open(MARKER,FileAccess.WRITE)
		if marker==null:get_tree().quit(2);return
		marker.store_string("MID_MISSION")
		marker.close()
		# Parent process kills the live process, never calls quit() or WM_CLOSE.
		while true:await get_tree().process_frame
	if phase in ["restart","verify"]:
		if not ensure(Profile.coins==1234.5+paid and Profile.matches==int(cargo) and Profile.total_kills==int(cargo) and Profile.wins==0 and Profile.last_settled_session==int(cargo) and Profile.cargo_session==0,"exactly-once crash recovery, no fabricated wins"):return
		if phase=="restart":
			if not ensure(await enter_mission(game),"new mission playable after forced close"):return
			if not ensure(Profile.active_session==1+int(cargo) and game.mission_id==Profile.active_session,"new mission ID valid"):return
			# No cargo in new mission; quit with no close event, so it cannot
			# pay a second time or increase the previously recovered stats.
		get_tree().quit(0);return
	get_tree().quit(2)
