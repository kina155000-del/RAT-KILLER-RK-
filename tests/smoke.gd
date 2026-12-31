extends Node

var failures: int = 0

func check(condition: bool,message: String) -> void:
	if not condition:
		failures+=1
		push_error("FAIL: "+message)
	else:
		print("PASS: "+message)

func _ready() -> void:
	# Never run with a real profile; see README.
	call_deferred("run")

func run() -> void:
	var expected := [1,5,30,50,75,500]
	var ids := ["common","fast","mutant","radio","tank","gold"]
	for i in ids.size():
		check(RKRules.reward_for(ids[i],false)==expected[i],"base reward "+ids[i])
		check(RKRules.reward_for(ids[i],true)==(expected[i]*2 if ids[i]!="gold" else 500),"gold-only bonus "+ids[i])
	var random := RandomNumberGenerator.new()
	random.seed=99
	var mutant_counts := []
	for difficulty in 5:
		var count := 0
		for i in 10000:
			if RKRules.roll_species(difficulty,random) in ["mutant","radio","tank"]:
				count+=1
		mutant_counts.append(count)
	check(mutant_counts[0]==0 and mutant_counts[1]<mutant_counts[2] and mutant_counts[2]<mutant_counts[3] and mutant_counts[3]<mutant_counts[4],"difficulty increases mutant frequency")
	print("Mutant sample: ",mutant_counts)
	var game = load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	check(game.state=="lobby" and is_instance_valid(game.lobby_avatar),"lobby with 3D avatar")
	game.show_match_setup()
	await get_tree().process_frame
	game.show_armory()
	await get_tree().process_frame
	game.show_shop()
	await get_tree().process_frame
	game.show_settings()
	await get_tree().process_frame
	game.show_stats()
	await get_tree().process_frame
	game.show_lobby()
	game.mode=2
	game.difficulty=0
	game.start_match()
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(game.active_rats==20,"easy population")
	check(game.player.stats.type=="melee","starter weapon")
	# Test an actual melee strike on a controlled common rat in clear space.
	var target := RKRat.new()
	game.world.add_child(target)
	target.position=game.player.position+Vector3(0,0,-1.6)
	target.position.y=0.0
	target.setup("common",game.stage,game.player,1.0)
	target.add_to_group("rats")
	target.eliminated.connect(game.on_rat_eliminated)
	target.set_physics_process(false)
	game.active_rats+=1
	game.player.pitch=-0.68
	game.player.pivot.rotation.x=-0.68
	await get_tree().physics_frame
	await get_tree().physics_frame
	game.player.attack()
	await get_tree().process_frame
	check(game.kills==1 and game.earned==1,"actual broom collision and reward")
	var gold := RKRat.new()
	game.world.add_child(gold)
	gold.setup("gold",game.stage,game.player,1.0)
	gold.set_physics_process(false)
	game.active_rats+=1
	gold.eliminated.connect(game.on_rat_eliminated)
	gold.hit(10000)
	check(game.gold_time>0 and game.earned==501,"gold activation, base 500")
	var ordinary := RKRat.new()
	game.world.add_child(ordinary)
	ordinary.setup("common",game.stage,game.player,1.0)
	game.active_rats+=1
	ordinary.eliminated.connect(game.on_rat_eliminated)
	ordinary.hit(10000)
	check(game.earned==503,"gold multiplier applies to subsequent kills")
	game.pause_match()
	check(game.state=="paused","pause")
	game.resume_match()
	check(game.state=="playing","resume")
	for rat in get_tree().get_nodes_in_group("rats"):
		if not rat.dead:
			rat.hit(10000)
	await get_tree().process_frame
	await get_tree().process_frame
	check(game.state=="result" and game.active_rats==0,"extermination ends with no rats")
	var balance: int = Profile.coins
	game.finish_match(true,"duplicate")
	check(Profile.coins==balance,"settlement is idempotent")
	check(Profile.buy_weapon("pistol"),"buy pistol")
	check(Profile.upgrade_weapon("pistol") and Profile.weapons.pistol==2,"weapon upgrade")
	Profile.save_profile()
	var saved_coins: int = Profile.coins
	Profile.coins=0
	Profile.load_profile()
	check(Profile.coins==saved_coins and Profile.weapons.pistol==2,"save and reload")
	game.mode=1
	game.start_match()
	for rat in get_tree().get_nodes_in_group("rats").slice(0,RKRules.target(0,1)):
		rat.hit(10000)
	await get_tree().process_frame
	await get_tree().process_frame
	check(game.state=="result","contract completes")
	game.mode=0
	game.difficulty=4
	game.start_match()
	check(game.active_rats==200,"infestation population")
	await get_tree().physics_frame
	var first: RKRat = get_tree().get_nodes_in_group("rats")[0]
	first.hit(10000)
	await get_tree().create_timer(0.5).timeout
	check(game.active_rats==200,"timed mode respawns")
	game.remaining_time=0.01
	await get_tree().create_timer(0.1).timeout
	check(game.state=="result","timed mode completes")
	print("RK smoke tests failures: ",failures)
	get_tree().quit(1 if failures else 0)
