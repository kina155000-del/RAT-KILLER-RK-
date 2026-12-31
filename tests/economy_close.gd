extends Node
const Mission=preload("res://tests/mission_helper.gd")

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_economy_qa"):
		get_tree().quit(2)
		return
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		get_tree().quit(2)
		return
	if args[0]=="verify":
		var valid: bool=Profile.coins==0.5 and Profile.total_kills==1 and Profile.matches==1 and Profile.wins==0 and Profile.last_settled_session==1
		print("CLOSE RESTART WITH EXACT ONE PAYOUT: ",valid)
		get_tree().quit(0 if valid else 1)
		return
	assert(Profile.coins==0 and Profile.matches==0)
	var game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.mode=0
	game.start_match()
	await Mission.arrival(game)
	var rat:=RKRat.new()
	game.world.add_child(rat)
	rat.position=Vector3(0,0,8.0)
	rat.setup("mouse",game.stage,game.player,1.0)
	rat.set_physics_process(false)
	game.active_rats+=1
	rat.eliminated.connect(game.on_rat_eliminated)
	rat.hit(9999)
	assert(game.earned==0 and not game.settled)
	await Mission.collect_all(game)
	assert(game.earned==0.5 and not game.settled)
	if args[0]=="crash":
		# A second uncollected rodent must not be recovered as money.
		var uncollected:=RKRat.new()
		game.world.add_child(uncollected)
		uncollected.position=Vector3(0,0,8.0)
		uncollected.setup("gold",game.stage,game.player,1.0)
		game.active_rats+=1
		uncollected.eliminated.connect(game.on_rat_eliminated)
		uncollected.hit(99999)
		assert(game.earned==0.5 and Profile.cargo_reward==0.5)
		# Simulated abrupt process exit: no close notification, only disk journal.
		print("CARGO JOURNAL EXIT WITHOUT CLOSE: crash")
		get_tree().quit(0)
		return
	if args[0]=="paused":
		game.pause_match()
	elif args[0]=="result":
		await Mission.depart(game)
		assert(game.settled and Profile.coins==0.5)
	# Exercise precisely the close-request notification, even on headless CI.
	game.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	assert(game.settled and Profile.coins==0.5 and Profile.matches==1)
	print("CLOSE NOTIFICATION EXACT SETTLEMENT: ",args[0])
