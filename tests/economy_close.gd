extends Node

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
	var rat:=RKRat.new()
	game.world.add_child(rat)
	rat.setup("mouse",game.stage,game.player,1.0)
	rat.set_physics_process(false)
	game.active_rats+=1
	rat.eliminated.connect(game.on_rat_eliminated)
	rat.hit(9999)
	assert(game.earned==0.5 and not game.settled)
	if args[0]=="paused":
		game.pause_match()
	elif args[0]=="result":
		game.finish_match(false,"Done")
		assert(game.settled and Profile.coins==0.5)
	# Exercise precisely the close-request notification, even on headless CI.
	game.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	assert(game.settled and Profile.coins==0.5 and Profile.matches==1)
	print("CLOSE NOTIFICATION EXACT SETTLEMENT: ",args[0])
