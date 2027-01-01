extends Node
const Mission=preload("res://tests/mission_helper.gd")

var checks := 0
var failures := 0
var game: Node

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		print("PASS: " + message)
	else:
		failures += 1
		push_error("FAIL: " + message)

func ticks(n: int = 4) -> void:
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame

func rat(id: String, at: Vector3) -> RKRat:
	var r := RKRat.new()
	game.world.add_child(r)
	r.position = at
	r.setup(id, game.stage, game.player, 1.0)
	r.add_to_group("rats")
	r.set_physics_process(false)
	game.active_rats += 1
	r.eliminated.connect(game.on_rat_eliminated)
	return r

func clear_rats() -> void:
	for r in get_tree().get_nodes_in_group("rats"):
		r.remove_from_group("rats")
		r.queue_free()
	game.active_rats = 0

func start() -> void:
	if game.state in ["playing","paused"]:
		await Mission.depart(game)
	game.build_lobby()
	game.show_lobby()
	game.mode = 0
	game.difficulty = 0
	game.start_match()
	await Mission.arrival(game)
	await ticks()
	clear_rats()
	# Outdoor path, open ground, facing the house.
	game.player.position = Vector3(0, 0.05, 10.5)
	game.player.pitch = -0.8
	game.player.pivot.rotation.x = -0.8
	await ticks()

func place(id: String) -> RKTrap:
	game.trap_kit.selected = id
	if not game.trap_kit.place():
		return null
	var list := get_tree().get_nodes_in_group("traps")
	return list[list.size() - 1]

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	if OS.get_environment("RK_ISOLATED_TEST") != "1":
		push_error("Use a temporary RK test profile.")
		get_tree().quit(2)
		return
	Profile.touch = false
	check(Profile.traps == ["snap"] and Profile.equipped_trap == "snap", "starter trap is free")
	Profile.coins = 50
	check(not Profile.buy_trap("glue") and Profile.coins == 50, "no purchase without coins")
	Profile.coins = 2000
	check(Profile.buy_trap("shock") and Profile.buy_trap("glue") and Profile.buy_trap("cage"), "buy traps in any order")
	check(Profile.coins == 2000 - 520 - 90 - 260, "exact prices")
	check(not Profile.buy_trap("glue") and not Profile.buy_trap("fake") and not Profile.equip_trap("fake"), "duplicate and unknown rejected")
	Profile.traps = ["snap"]
	Profile.load_profile()
	check(Profile.traps == ["snap", "glue", "cage", "shock"] and Profile.equipped_trap == "cage", "traps persist after reload")
	# Regression: buying suits out of catalogue order used to fail to save.
	Profile.coins = 20000
	Profile.total_kills = 400
	check(Profile.buy_suit("elite") and Profile.buy_suit("reinforced"), "suits bought out of order")
	Profile.total_kills = 0
	for id in RKRules.trap_order():
		var visual:=RKVisuals.trap_model(id)
		check(visual != null and visual.find_children("*","MeshInstance3D",true,false).size()>0 and load("res://assets/traps/icon_%s.png" % id) != null, "model and icon " + id)
		visual.free()
	game = load("res://main.tscn").instantiate()
	add_child(game)
	await ticks()
	game.show_shop()
	await ticks()
	var catalog := game.screen.get_node("ShopCatalog") as RKShopCatalog
	for i in catalog.entries.size():
		if catalog.entries[i].kind == "trap":
			catalog._select(i)
			await ticks()
			var id: String=catalog.entries[i].id
			var expected: String=("EQUIPADO" if Profile.equipped_trap==id else "EQUIPAR") if id in Profile.traps else "COMPRAR · %d" % RKRules.traps()[id].price
			check(catalog.display_model.find_children("*","MeshInstance3D",true,false).size() > 0 and catalog.action.text==expected, "catalogue shows trap " + id)
	game.show_armory()
	await ticks()

	await start()
	var t := place("snap")
	check(t != null and game.trap_kit.in_bag() == 2 and t.hammer != null, "snap placed, one trap leaves the bag")
	var r := rat("common", Vector3(t.position.x, 0, t.position.z))
	await ticks()
	check(r == null or not is_instance_valid(r) or r.dead, "snap kills common rat")
	check(game.kills == 1 and game.earned == 0 and Mission.pending_reward(game)==1, "one kill, base reward registered not paid")

	await start()
	t = place("snap")
	var big := rat("mutant", t.position)
	await ticks()
	check(is_instance_valid(big) and big.hp == 50 and big.held_time > 0 and game.earned == 0, "snap only wounds and stuns mutant")

	await start()
	t = place("glue")
	var stuck := rat("common", t.position)
	var tank := rat("tank", t.position)
	await ticks(8)
	check(stuck.held_time > 6.0 and tank.held_time > 0.0 and tank.held_time < 3.0 and game.kills == 0, "glue holds, tank escapes sooner")
	check(t.uses == 1, "each rat uses the glue once")

	await start()
	t = place("cage")
	tank = rat("tank", t.position)
	await ticks()
	check(not tank.dead and not t.spent, "cage ignores tank")
	clear_rats()
	var first := rat("radio", t.position)
	var second := rat("common", t.position)
	await ticks()
	check(game.kills == 1 and t.spent and (first.dead != second.dead), "cage takes exactly one rat")

	await start()
	t = place("shock")
	for i in 3:
		rat("common", t.position + Vector3(i * 0.2 - 0.2, 0, 0))
	await ticks()
	check(game.kills == 3 and game.earned == 0 and Mission.pending_reward(game)==3 and t.uses == 5, "shock hits the group, pays once each")
	var mut := rat("mutant", t.position)
	await ticks()
	check(mut.hp == 110 and t.cooldown > 0.0, "shock waits for cooldown")

	await start()
	var glue := place("glue")
	var snap := RKTrap.new()
	game.trap_kit.add_child(snap)
	snap.global_position = glue.global_position
	snap.setup("snap")
	rat("common", glue.position)
	await ticks()
	check(game.kills == 1 and game.earned == 0 and Mission.pending_reward(game)==1, "two traps on one rat pay once")

	await start()
	var through := place("shock")
	var hidden := rat("common", Vector3(3.0, 0, 5.6))
	through.global_position = Vector3(3.0, 0, 6.6)
	await ticks()
	check(not hidden.dead, "no shock through walls")

	await start()
	for i in 4:
		game.player.rotation.y = i * 0.9 - 1.35
		await ticks()
		game.trap_kit.selected = "snap"
		game.trap_kit.place()
	check(game.trap_kit.placed().size() == 3 and game.trap_kit.in_bag() == 0, "three traps to start, no fourth")
	game.player.rotation.y = -1.35
	await ticks()
	var aimed: RKTrap = game.trap_kit.focused_trap()
	check(aimed != null and game.trap_control == null, "pointing at a placed trap selects it")
	check(game.trap_kit.use() and game.trap_kit.in_bag() == 1, "same button picks it up")
	game.trap_kit.selected = "glue"
	check(game.trap_kit.use() and game.trap_kit.in_bag() == 0 and game.trap_kit.placed()[-1].kind == "glue", "swap for another type")
	game.pause_match()
	check(not game.trap_kit.use(), "cannot use traps while paused")
	game.resume_match()
	await ticks()
	game.trap_kit.selected = "snap"
	game.trap_kit.cycle()
	check(game.trap_kit.selected == "glue", "cycle selects the next owned trap")

	await start()
	check(game.trap_kit.in_bag() == 3 and game.trap_kit.placed().is_empty(), "new mission starts with a full bag")
	t = place("snap")
	rat("common", t.position)
	await ticks(150)
	check(is_instance_valid(t) and t.spent and game.trap_kit.in_bag() == 2, "sprung trap stays on the floor")
	check(game.trap_kit.use() and game.trap_kit.in_bag() == 3, "picking it up returns it to the bag")
	await ticks()
	t = place("snap")
	check(t != null and not t.spent, "placed again it is armed")

	# Extra traps: exact rising prices, limit and persistence.
	Profile.coins = 100
	var spent: Array = []
	while Profile.upgrade_equipment("trap_slots"):
		spent.append(int(100 - Profile.coins) - spent.reduce(func(a, v): return a + v, 0))
	check(spent == [5, 10, 10, 10, 15, 20, 25] and Profile.equipment_value("trap_slots") == 10, "extra trap prices rise up to the limit")
	check(Profile.coins == 5, "no purchase past the limit")
	Profile.equipment = {}
	Profile.load_profile()
	check(Profile.equipment_value("trap_slots") == 10, "bought traps persist")
	Profile.equipment = {}
	Profile.coins = 4
	check(not Profile.upgrade_equipment("trap_slots") and Profile.equipment_value("trap_slots") == 3, "one coin short buys nothing")
	Profile.coins = 50
	check(Profile.upgrade_equipment("trap_slots", 1) and not Profile.upgrade_equipment("trap_slots", 1) and Profile.coins == 45, "a repeated press buys once")
	await start()
	check(game.trap_kit.capacity == 4 and game.trap_kit.in_bag() == 4, "bought trap is carried into the house")

	# Pay, contract and trap-quality upgrades, and career ranks.
	Profile.coins = 5000
	check(Profile.upgrade_equipment("bounty") and Profile.upgrade_equipment("contract") and Profile.upgrade_equipment("trap_power") and Profile.coins == 4700, "economy upgrades charge exact prices")
	await start()
	var paid := rat("common", game.player.position + Vector3(0, 0, -1.5))
	paid.hit(999)
	await ticks()
	var record: Dictionary = game.cleanup.records[paid.get_instance_id()]
	check(record.reward == 1.5, "rat pays its base plus the bounty")
	t = place("glue")
	check(t != null and t.uses == 4, "trap quality adds a use to glue")
	check(RKRules.contract_bonus(0, 0) == 15 and RKRules.contract_bonus(10, 0) == 25 and RKRules.contract_bonus(150, 4) == 1150, "contract bonus scales with difficulty")
	check(RKRules.rank_bonus(0, 49) == 0 and RKRules.rank_bonus(49, 50) == 40 and RKRules.rank_bonus(0, 150) == 140 and RKRules.rank_bonus(150, 150) == 0, "ranks pay once when crossed")
	await Mission.depart(game)
	Profile.total_kills = 49
	Profile.coins = 0
	var session:int = Profile.begin_mission()
	check(Profile.settle(3.0, 1, true, session) and Profile.coins == 43.0 and not Profile.settle(3.0, 1, true, session), "rank reward settles exactly once")
	# Rank gates and a price ladder that follows the weapon order.
	Profile.total_kills = 0
	Profile.coins = 100000
	check(not Profile.buy_weapon("pistol") and Profile.coins == 100000, "rank gate blocks an early purchase")
	Profile.total_kills = 50
	check(Profile.buy_weapon("pistol") and Profile.coins == 99800, "the same weapon sells once the rank is reached")
	var ladder := true
	for i in range(1, RKRules.weapon_order().size()):
		var low: Dictionary = RKRules.weapons()[RKRules.weapon_order()[i - 1]]
		var high: Dictionary = RKRules.weapons()[RKRules.weapon_order()[i]]
		ladder = ladder and high.price > low.price and high.rank >= low.rank
	check(ladder, "weapon prices and ranks never go down the catalogue")
	check(RKRules.locked_by(RKRules.weapons().pulse_launcher, 999) == "Rango Jefe de plagas: faltan 1 bajas", "locked item says what is missing")
	Profile.total_kills = 0
	Profile.equipment = {}

	# A rat walking free is drawn to the bait and caught.
	await start()
	t = place("snap")
	game.player.position = Vector3(8.0, 0.05, 10.5)
	var walker := rat("common", t.position + Vector3(1.8, -t.position.y, 0))
	walker.set_physics_process(true)
	for i in 300:
		await get_tree().physics_frame
		if game.kills > 0:
			break
	check(game.kills == 1, "bait attracts and catches a moving rat")

	# Real input paths: keyboard, pad and touch.
	await start()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_G
	key.pressed = true
	Input.parse_input_event(key)
	await ticks()
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	await ticks()
	check(game.trap_kit.placed().size() == 1, "keyboard G places")
	game.player.rotation.y += 1.6
	for pressed in [true, false]:
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_LEFT_SHOULDER
		pad.pressed = pressed
		Input.parse_input_event(pad)
		await ticks()
	check(game.trap_kit.placed().size() == 2, "pad LB places")
	Profile.touch = true
	await start()
	game.trap_kit.selected = "snap"
	var touch := InputEventScreenTouch.new()
	touch.index = 4
	touch.position = game.trap_control.get_global_rect().get_center()
	touch.pressed = true
	get_viewport().push_input(touch, true)
	await ticks()
	check(game.trap_kit.placed().size() == 1 and game.player.look_touch == -1 and not game.player.touch_fire, "touch button places once without attacking")

	print("RK traps: %d/%d passed" % [checks - failures, checks])
	get_tree().quit(1 if failures else 0)
