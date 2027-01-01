extends Node
const Mission=preload("res://tests/mission_helper.gd")

var checks:=0
var failures:=0
var game
var player: RKPlayer
var catalog: RKShopCatalog
const NEW_ITEMS=["bat","hammer","carbine","precision","pulse_launcher"]
const ORDER=["broom","bat","pistol","hammer","shotgun","precision","carbine","pulse_launcher"]
const NEW_PRICES=[60,400,3000,1500,6000]

func check(ok: bool, message: String) -> void:
	checks+=1
	if ok:
		print("PASS: ",message)
	else:
		failures+=1
		push_error("FAIL: "+message)

func _ready() -> void:
	call_deferred("run")

func tick(n:=2) -> void:
	for i in n:
		await get_tree().process_frame

func wait_for(value: float) -> void:
	await get_tree().create_timer(value).timeout

func key(code: Key, pressed: bool) -> void:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=pressed
	Input.parse_input_event(e)

func pad(code: JoyButton) -> void:
	for down in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.button_index=code
		e.device=0
		e.pressed=down
		Input.parse_input_event(e)
		await tick()

func click(control: Control) -> void:
	var p:=control.get_global_rect().get_center()
	var motion:=InputEventMouseMotion.new()
	motion.position=p
	motion.global_position=p
	get_viewport().push_input(motion,true)
	await tick()
	for down in [true,false]:
		var ev:=InputEventMouseButton.new()
		ev.button_index=MOUSE_BUTTON_LEFT
		ev.position=p
		ev.global_position=p
		ev.pressed=down
		get_viewport().push_input(ev,true)
		await tick()

func select_by_pad(id: String) -> void:
	# All cards are actual focusable nodes; no direct selection mutation.
	if get_viewport().gui_get_focus_owner()!=catalog.cards[catalog.selected_index]:
		await pad(JOY_BUTTON_DPAD_LEFT)
	var target:=RKRules.weapon_order().find(id)
	for i in RKRules.weapon_order().size()+2:
		if catalog.selected_index==target: break
		await pad(JOY_BUTTON_DPAD_DOWN if catalog.selected_index<target else JOY_BUTTON_DPAD_UP)

func clear_rats() -> void:
	for rat in get_tree().get_nodes_in_group("rats"):
		rat.set_physics_process(false)
		rat.queue_free()
	game.active_rats=0
	await tick()

func prepare(id: String) -> void:
	if game.state in ["playing","paused"]:
		await Mission.depart(game)
	# Persist the exact bought item but exercise the usual mission entry.
	Profile.equip_weapon(id)
	game.mode=0
	game.difficulty=0
	game.start_match()
	await Mission.arrival(game)
	player=game.player
	await clear_rats()
	player.position=Vector3(0,0.03,9.7)
	player.rotation.y=0
	player.pitch=-0.40
	player.pivot.rotation.x=-0.40
	await wait_for(0.08)

func rat_at(where: Vector3, health: int=-1, id: String="common") -> RKRat:
	var r:=RKRat.new()
	game.world.add_child(r)
	r.position=where
	r.setup(id,game.stage,player,1.0)
	r.set_physics_process(false)
	r.add_to_group("rats")
	r.eliminated.connect(game.on_rat_eliminated)
	game.active_rats+=1
	if health>0: r.hp=health
	return r

func aim_at(target: RKRat) -> void:
	var delta:=target.global_position+Vector3(0,0.23*float(target.data.size),0)-player.camera.global_position
	player.rotation.y=atan2(-delta.x,-delta.z)
	player.pitch=atan2(delta.y,Vector2(delta.x,delta.z).length())
	player.pivot.rotation.x=player.pitch

func attack_once() -> void:
	key(KEY_F,true)
	await wait_for(0.08)
	key(KEY_F,false)
	await tick()

func run() -> void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_arsenal_qa"):
		push_error("Use a fresh isolated arsenal QA profile")
		get_tree().quit(2)
		return
	# Disposable schema-3 fixture from the previous version: forward migration
	# must keep owned gear, levels, equipped gear, and the fractional wallet.
	var old_path: String=Profile.SAVE_PATH
	var old_profile={"schema_version":3,"coins":12345.5,"total_kills":17,"matches":4,"wins":2,
		"weapons":{"broom":3,"pistol":4,"shotgun":7},"suits":["basic","reinforced"],"equipped_weapon":"shotgun","equipped_suit":"reinforced",
		"sensitivity":1.4,"quality":1,"touch":false,"last_settled_session":4}
	var old_file:=FileAccess.open(old_path,FileAccess.WRITE)
	old_file.store_string(JSON.stringify(old_profile))
	old_file.close()
	check(Profile.load_profile() and Profile.coins==12345.5 and Profile.weapons==old_profile.weapons,"schema3 forward loads half coin balance and prior weapon levels")
	check(Profile.equipped_weapon=="shotgun" and Profile.equipped_suit=="reinforced" and Profile.suits==old_profile.suits and Profile.traps==["snap"],"schema4 keeps old equipment and free virtual starter trap")
	check(Profile.save_profile() and Profile.load_profile() and Profile.coins==12345.5 and Profile.weapons==old_profile.weapons and Profile.last_settled_session==4,"schema4 roundtrip preserves migrated wallet, ownership, levels")
	# Start the next isolated test from defaults, never from a user profile.
	Profile._apply(Profile._defaults())
	Profile.save_profile()
	check(RKRules.weapon_order().filter(func(id):return id in ORDER)==ORDER and RKRules.weapons().size()==13,"all eight original weapons retain order within thirteen")
	check(RKRules.weapons().broom.damage==35 and RKRules.weapons().broom.price==0 and is_equal_approx(RKRules.weapons().broom.cooldown,0.70),"original broom exact")
	check(RKRules.weapons().pistol.damage==48 and RKRules.weapons().pistol.price==200 and RKRules.weapons().pistol.mag==12 and is_equal_approx(RKRules.weapons().pistol.cooldown,0.32),"original pistol exact")
	check(RKRules.weapons().shotgun.damage==27 and RKRules.weapons().shotgun.price==700 and RKRules.weapons().shotgun.mag==5 and is_equal_approx(RKRules.weapons().shotgun.cooldown,0.88),"original shotgun exact")
	Profile.total_kills=1000 # Rank for the original eight.
	Mission.certify_qa_licenses()
	for i in NEW_ITEMS.size():
		var id: String=NEW_ITEMS[i]
		check(RKRules.weapons()[id].price==NEW_PRICES[i],"new item authored price "+id)
		check(RKRules.weapon_stats(id,2).damage>RKRules.weapon_stats(id,1).damage and RKRules.upgrade_price(id,2)>RKRules.upgrade_price(id,1),"real progressive stats and cost "+id)
		Profile.coins=NEW_PRICES[i]-1
		check(not Profile.buy_weapon(id) and not Profile.weapons.has(id),"one coin short "+id)
	var wallet:=100000.5
	Profile.coins=wallet
	Profile.touch=false
	Profile.quality=0
	Profile.save_profile()
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await tick()
	game.show_shop()
	await tick(4)
	catalog=game.screen.get_node("ShopCatalog")
	check(catalog.entries.size()==33 and catalog.entries[24].id=="collector" and catalog.entries[27].id=="assistant" and catalog.entries[30].id=="combat_assistant" and catalog.entries[32].id=="combat_assistant_slot3","real catalog contains original items plus nine independently addressed service robots")
	# Upgrade every gun/tool, including original starter, through the actual
	# showroom controls and exact current prices; no test profile mutations.
	for id in ORDER:
		await select_by_pad(id)
		check(catalog.entries[catalog.selected_index].id==id and catalog.display_model.name=="Model_"+id,"catalog selected correct model "+id)
		check(catalog.display_model.find_children("*","MeshInstance3D",true,false).size()>0,"actual imported display meshes "+id)
		if not Profile.weapons.has(id):
			await click(catalog.action)
			wallet-=int(RKRules.weapons()[id].price)
			check(Profile.weapons.has(id) and Profile.equipped_weapon==id and Profile.coins==wallet,"catalog purchase/equip exact "+id)
		var old_level: int=Profile.weapons[id]
		var cost:=RKRules.upgrade_price(id,old_level)
		await click(catalog.upgrade_action)
		wallet-=cost
		check(Profile.weapons[id]==old_level+1 and Profile.coins==wallet and catalog.displayed_level==old_level+1,"catalog upgrade exact "+id)
		check(catalog.balance.text==("%s MONEDAS" % RKRules.money(wallet)),"catalog live wallet "+id)
	await pad(JOY_BUTTON_B)
	check(game.state=="lobby","catalog back")
	check(Profile.load_profile() and Profile.weapons.size()==8 and Profile.coins==wallet,"all eight purchases persist")
	for id in ORDER:
		check(Profile.weapons[id]==2,"level2 restored "+id)
	# Exact virtual attack and animation validation for every equipped item.
	for id in ORDER:
		await prepare(id)
		var melee: bool=player.stats.type=="melee"
		var target:=rat_at(Vector3(0,0,8.25 if melee else 7.35),500,"tank")
		await get_tree().physics_frame
		aim_at(target)
		await get_tree().physics_frame
		var target_point:=target.global_position+Vector3(0,0.23*float(target.data.size),0)
		check(player.ray(player.camera.global_position,target_point).get("collider")==target,"real target visible "+id)
		check(player.weapon_model.find_child("GripPrimary",true,false)!=null,"primary grip marker imported "+id)
		var gloves:=player.weapon_model.find_children("ViewGrip*","MeshInstance3D",true,false)
		check(not gloves.is_empty() and (id=="pistol" or gloves.size()>1 or id=="bat"),"viewmodel gloves attached "+id)
		var before: Vector3=player.weapon_model.rotation
		var ammo_before:=player.ammo
		await attack_once()
		var damage:=500-target.hp
		check(damage>0 and damage<=int(player.stats.damage)*(5 if player.stats.type=="spread" else 1),"actual bounded damage "+id)
		check(player.cooldown>0.0 and player.attack_anim>0.0 and player.weapon_model.rotation.distance_to(before)>0.01,"distinct viewmodel moves on attack "+id)
		check(player.ammo==ammo_before-(0 if melee else 1),"correct per-use resource "+id)
		if not melee:
			key(KEY_D,true)
			key(KEY_R,true)
			await wait_for(0.10)
			key(KEY_R,false)
			check(player.reloading>0.0 and absf(player.velocity.x)>0.1,"reload while moving "+id)
			key(KEY_D,false)
	# Check the new range/limit differences using visible controlled targets.
	for id in ["bat","hammer"]:
		await prepare(id)
		var targets:Array[RKRat]=[]
		for x in [0.0,-0.58,0.58]:
			targets.append(rat_at(Vector3(x,0,8.20),500))
		await get_tree().physics_frame
		aim_at(targets[0])
		await attack_once()
		var hurt_count:=0
		for t in targets:
			hurt_count+=int(t.hp<500)
		check(hurt_count==(1 if id=="bat" else 2),"authored close-target cap "+id)
	# Virtual pulse: use five visible nearby targets plus a far target.
	await prepare("pulse_launcher")
	var pulse_targets:Array[RKRat]=[]
	for x in [0.0,-0.69,0.69,-1.37,1.37,3.0]:
		pulse_targets.append(rat_at(Vector3(x,0,7.40 if x==0 else 7.77),500))
	await get_tree().physics_frame
	aim_at(pulse_targets[0])
	await attack_once()
	var hit_count:=0
	var exact:=true
	for t in pulse_targets:
		if t.hp<500:
			hit_count+=1
			exact=exact and t.hp==500-int(player.stats.damage)
	check(hit_count==4 and exact and pulse_targets[5].hp==500,"pulse cap4, one exact hit per target, no far damage")
	check(game.world.find_child("RKVirtualPulse",true,false)!=null,"actual sci-fi pulse visual")
	var fx: Node=game.world.find_child("RKVirtualPulse",true,false)
	check(is_instance_valid(fx) and fx.get_child_count()>0 and fx.get_child(0) is AudioStreamPlayer3D,"pulse has original game sound")
	await wait_for(0.40)
	check(game.world.find_child("RKVirtualPulse",true,false)==null,"pulse visual cleans up")
	# A visible in-game wall fixture within the real mission separates
	# one eligible near target from the fictional pulse centre.
	await prepare("pulse_launcher")
	var direct:=rat_at(Vector3(0,0,7.40),500)
	var obscured:=rat_at(Vector3(1.1,0,7.77),500)
	var wall:=StaticBody3D.new()
	wall.collision_layer=1
	wall.collision_mask=0
	var box:=BoxShape3D.new()
	box.size=Vector3(0.15,1.4,1.0)
	var col:=CollisionShape3D.new()
	col.shape=box
	wall.add_child(col)
	game.world.add_child(wall)
	wall.position=Vector3(0.55,0.5,7.7)
	await get_tree().physics_frame
	aim_at(direct)
	await attack_once()
	check(direct.hp==500-int(player.stats.damage) and obscured.hp==500,"pulse cannot pass solid level geometry")
	# Same tested geometry now with original common rats: every eliminated
	# entity pays exactly once, never new multipliers or duplicate awards.
	await prepare("pulse_launcher")
	var lethal:Array[RKRat]=[]
	for x in [0.0,-0.69,0.69,-1.37,1.37]:
		lethal.append(rat_at(Vector3(x,0,7.40 if x==0 else 7.77)))
	await get_tree().physics_frame
	aim_at(lethal[0])
	await attack_once()
	check(game.kills==4 and game.earned==0 and is_equal_approx(Mission.pending_reward(game),4.0*float(RKRules.reward_for("common",false))) and game.gold_time==0,"four actual pulse kills register base once, no payout before delivery")
	await wait_for(0.40)
	await Mission.depart(game)
	check(game.settled,"actual mission settles")
	game.build_lobby()
	game.show_lobby()
	await tick(4)
	print("RK ARSENAL CHECKS ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
