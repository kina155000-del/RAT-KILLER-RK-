extends RefCounted

static func aim(game: Node, target: Vector3) -> void:
	var direction: Vector3=(target-game.player.camera.global_position).normalized()
	game.player.rotation.y=atan2(-direction.x,-direction.z)
	game.player.pitch=asin(direction.y)
	game.player.pivot.rotation.x=game.player.pitch

static func aim_load(game: Node) -> void:
	aim(game,game.vehicle.truck.to_global(Vector3(-1.04,1.40,1.95)))

static func aim_board(game: Node) -> void:
	aim(game,game.vehicle.truck.to_global(Vector3(-1.04,1.40,-.38)))

static func arrival(game: Node) -> void:
	# Let the actual vehicle run to its arrived signal. Test clock acceleration
	# reduces wall time without bypassing state transitions or gameplay physics.
	var previous:=Engine.time_scale
	Engine.time_scale=12.0
	var steps:=0
	while game.state=="arrival" and steps<180:
		await game.get_tree().process_frame
		steps+=1
	Engine.time_scale=previous
	assert(game.state=="playing")
	# Existing combat/navigation suites use their established clear yard spawn;
	# dedicated mission test verifies actual arrival position and road access.
	game.player.global_position=Vector3(0,0.12,8.7)
	game.player.rotation.y=0
	await game.get_tree().physics_frame

static func depart(game: Node) -> void:
	if game.state=="paused": game.resume_match()
	assert(game.state=="playing")
	game.player.global_position=game.vehicle.board_position()+Vector3(0,0.12,0)
	# If a test left a bag in hand, set it down through the real method.
	if game.cleanup.carried!=0:
		game.player.global_position=Vector3(0,0.12,8.7)
		assert(game.cleanup.drop())
		game.player.global_position=game.vehicle.board_position()+Vector3(0,0.12,0)
	aim_board(game)
	game.interact()
	assert(game.state=="driver")
	game.interact()
	assert(game.state=="departure")
	var previous:=Engine.time_scale
	Engine.time_scale=12.0
	var steps:=0
	while game.state=="departure" and steps<240:
		await game.get_tree().process_frame
		steps+=1
	Engine.time_scale=previous
	assert(game.state=="result")

static func collect_all(game: Node) -> void:
	# Tests place each controlled death beside the player; for reward-only
	# assertions use real collection and truck delivery, not a fabricated payout.
	for id in game.cleanup.records:
		var rec:Dictionary=game.cleanup.records[id]
		if rec.state!="floor":continue
		if game.cleanup.load_units()+int(rec.volume)>game.cleanup.capacity:
			game.player.global_position=game.vehicle.load_position()+Vector3(0,0.12,0)
			aim_load(game)
			game.interact()
		game.player.global_position=rec.position+Vector3(0,0.12,0.5)
		assert(game.cleanup.collect(id))
	if game.cleanup.carried!=0:
		game.player.global_position=game.vehicle.load_position()+Vector3(0,0.12,0)
		aim_load(game)
		game.interact()

static func pending_reward(game: Node) -> float:
	var total:=0.0
	for rec in game.cleanup.records.values():
		total+=float(rec.reward)
	return total


# Fixture for legacy integration suites that deliberately exercise late
# contracts, not a production unlock path. The career suite tests actual wins.
static func certify_qa_licenses()->void:
	Profile.career=RKRules.career_empty()
	for d in 4:Profile.career[d][1]=RKRules.career_required()[d]
