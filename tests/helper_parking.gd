extends Node
const H=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
func _ready():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1;print("PASS: " if ok else "FAIL: ",label)
	if not ok:fails+=1
func ticks(n:int):
	for i in n:await get_tree().physics_frame
func crew()->Array[Node3D]:
	return [game.cleanup.assistant,game.cleanup.collector,game.combat_helper]
func parked(bot:Node)->bool:
	if bot==game.cleanup.assistant:return bot.destination=="parked"
	if bot==game.cleanup.collector:return bot.target_id==bot.PARKED_TARGET
	return bot.parked
func all_parked()->bool:return crew().all(func(bot):return parked(bot))
func begin(tier:int):
	for id in ["assistant","collector","combat_assistant"]:Profile.equipment[id]=tier+1
	game.mode=0;game.duration=600;game.difficulty=0
	game.open_match_setup();game.request_match()
	for i in 5:await get_tree().process_frame
	await H.arrival(game)
	game.spawn_cooldown=100000.0
	for r in get_tree().get_nodes_in_group("rats"):r.queue_free()
	for d in game.stage.doors.values():d.target_open=true
	game.player.suspend();game.player.global_position=Vector3(0,.12,8.7)
	await ticks(3)
func near_parking(bot:Node3D,role:String)->bool:
	var goal:Vector3=game.vehicle.helper_parking_position(role)
	return bot.global_position.distance_to(goal)<.24
func rat_at(p:Vector3)->RKRat:
	var r:=RKRat.new();game.world.add_child(r)
	r.position=p;r.setup("common",game.stage,game.player,1.0)
	r.set_physics_process(false);r.impact_fx=game.cleanup.effects
	r.add_to_group("rats");r.eliminated.connect(game.on_rat_eliminated)
	r.bite.connect(game.player.damage)
	game.active_rats+=1
	return r
func audit(history:Dictionary,stats:Dictionary):
	for bot in crew():
		var p:Vector3=bot.global_position
		if history.has(bot) and p.distance_to(history[bot])>float(bot.spec.speed)/60.0*1.7+.055:stats.jumps+=1
		history[bot]=p
		for other in crew():
			if other!=bot and parked(other) and not parked(bot):
				var gap:=p.distance_to(other.global_position)
				stats.min_gap=minf(stats.min_gap,gap)
				if gap<.80:stats.park_overlap+=1
		if bot.navigation.on_ramp(p):
			stats.ramps[bot]=int(stats.ramps.get(bot,0))+1
			if absf(p.z-RKBasement.stair_z())>.44:stats.bad+=1
func run():
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0;Profile.violence=0;Profile.coins=100000
	game=load("res://main.tscn").instantiate();add_child(game);await ticks(2)
	for tier in range(1,4):
		await begin(tier)
		var history:Dictionary={}
		var stats={"jumps":0,"bad":0,"ramps":{},"park_overlap":0,"min_gap":INF}
		for i in 2700:
			await ticks(1);audit(history,stats)
			if all_parked():break
		var bots:=crew()
		var roles:=["transport","collector","combat"]
		for idx in bots.size():ck(parked(bots[idx]) and near_parking(bots[idx],roles[idx]),"%s tier %d parks at its reserved spot"%[roles[idx],tier])
		var safe:=true
		for i in 3:
			var bot:=bots[i]
			safe=safe and bot.global_position.distance_to(game.vehicle.load_position())>2.4 and bot.global_position.distance_to(game.vehicle.board_position())>2.4
			for j in range(i+1,3):safe=safe and bot.global_position.distance_to(bots[j].global_position)>1.30
		ck(safe,"tier %d slots clear loading, boarding and other helpers"%tier)
		var initial:Array[Vector3]=[]
		for bot in bots:initial.append(bot.global_position)
		await ticks(180)
		var stable:=true
		for i in bots.size():
			stable=stable and bots[i].global_position.distance_to(initial[i])<.02 and bots[i].parked_count==1
		ck(stable,"tier %d quiet waiting with no repetitive movement"%tier)
		var before:float=Profile.coins
		var r:=rat_at(Vector3(8.2,-3.25,-5.7))
		var id:=r.get_instance_id()
		var departed:Dictionary={}
		for i in 7000:
			await ticks(1);audit(history,stats)
			for bot in bots:
				if not parked(bot):departed[bot]=true
			if game.cleanup.records.has(id) and game.cleanup.records[id].state=="delivered" and all_parked():break
			if i%1000==0:print("PARK TRACE ",tier," ",i," bots=",[bots[0].global_position,bots[1].global_position,bots[2].global_position]," states=",[bots[0].destination,bots[1].target_id,bots[2].parking,bots[2].parked]," records=",game.cleanup.records.size()," bags=",game.cleanup.bags.size())
		ck(departed.size()==3,"tier %d all helpers wake when work appears"%tier)
		ck(bots[2].kills>=1 and game.cleanup.records.has(id),"tier %d combat helper reaches new basement target"%tier)
		ck(game.cleanup.records.has(id) and game.cleanup.records[id].state=="delivered" and game.cleanup.delivered==1,"tier %d collector and carrier deliver exactly one basement record"%tier)
		ck(all_parked() and bots.all(func(bot):return bot.parked_count==2),"tier %d physically return to parking again"%tier)
		ck(stats.jumps==0 and stats.bad==0 and stats.ramps.size()==3,"tier %d all workers use real stair with no discontinuity"%tier)
		ck(stats.park_overlap==0,"tier %d moving workers do not contact parked helpers"%tier)
		ck(is_equal_approx(Profile.coins,before) and bots[0].cargo.is_empty() and bots[1].active_bag==0 and bots[1].pending_bag==0,"tier %d no early credit, abandoned bags or carried manifests"%tier)
		print("PARK METRICS tier=",tier," jumps=",stats.jumps," ramps=",stats.ramps.size()," parking_overlap=",stats.park_overlap," min_gap=",stats.min_gap," parked=",[bots[0].parked_count,bots[1].parked_count,bots[2].parked_count])
		for bot in bots:bot.set_physics_process(false)
		await H.depart(game)
	# A new task interrupts the return itself, including temporarily
	# backoff-limited targets. Pending work must never be treated as idle.
	await begin(3)
	var bots:=crew()
	for i in 800:
		await ticks(1)
		if bots[0].destination=="parking" and bots[1].target_id==bots[1].PARKING_TARGET and bots[2].parking:break
	var moving_home:bool=bots[0].destination=="parking" and bots[1].target_id==bots[1].PARKING_TARGET and bots[2].parking
	ck(moving_home,"all three actively returning before new tasks")
	var live:=rat_at(Vector3(8.2,-3.25,-5.7))
	var corpse:=rat_at(Vector3(4.3,0,-6.95))
	var corpse_id:=corpse.get_instance_id()
	corpse.hit(999)
	var to_bag:=rat_at(Vector3(0,0,8.7))
	var bag_record:=to_bag.get_instance_id()
	to_bag.hit(999)
	game.player.resume_inputs()
	game.player.global_position=Vector3(0,.12,9.25)
	await ticks(2)
	var made:bool=game.cleanup.collect(bag_record)
	var bag_id:int=game.cleanup.carried
	H.aim(game,Vector3(0,0,8.7))
	made=made and game.cleanup.drop()
	ck(made and bag_id>0,"real player-dropped bag and separate new living/cleanup targets")
	# Simulate an existing route retry backoff, not a fake empty world.
	bots[0].retry[bag_id]=bots[0].clock+4.0
	bots[1].retry[corpse_id]=bots[1].clock+4.0
	bots[2].retry[live.get_instance_id()]=bots[2].phase+4.0
	await ticks(40)
	ck(bots[0].destination not in ["parking","parked"] and bots[1].target_id not in [bots[1].PARKING_TARGET,bots[1].PARKED_TARGET] and not bots[2].parking and not bots[2].parked,"all three cancel return within 0.67 seconds")
	await ticks(100)
	ck(bots[0].destination not in ["parking","parked"] and bots[1].target_id not in [bots[1].PARKING_TARGET,bots[1].PARKED_TARGET] and not bots[2].parking and not bots[2].parked,"temporary route retry never mistaken for no work")
	for bot in bots:bot.set_physics_process(false)
	print("RK HELPER PARKING ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
