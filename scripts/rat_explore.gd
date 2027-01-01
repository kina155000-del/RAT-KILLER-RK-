extends RefCounted
## Calm locomotion: choose reachable places of interest, remember where we
## have been, and stop to investigate. Threat, bait, and vertical controllers
## always have priority; the existing body and floor collision remain in charge.
var rat:CharacterBody3D
var planning_clock:=0.0
var active_route:=false
var pause:=0.0
var pause_phase:=0.0
var goal:=Vector3.ZERO
var goal_id:=""
var recent:Array[Vector3]=[]
var failed:Array[Vector3]=[]
var rooms:Dictionary={}
var last_room:=""
var probe_time:=0.0
var probe_point:=Vector3.ZERO
var route_time:=0.0
var plans:=0
var visits:=0
var sniffs:=0
var detours:=0
var room_changes:=0
var movement_speed:=0.0
var calm_time:=0.0

const MAX_PLANS_PER_FRAME:=1

func _init(owner:CharacterBody3D)->void:
	rat=owner
	planning_clock=rat.rng.randf_range(.4,1.1)
	probe_point=rat.global_position
	last_room=room_of(probe_point)
	rooms[last_room]=1

func floor_y()->float:return RKBasement.FLOOR_Y if rat.basement_level else 0.0

func room_of(p:Vector3)->String:
	if p.y<-1.60:return "cellar_%s_%s"%[floori(p.x/3.3),floori(p.z/3.5)]
	# Authored room rectangles are disjoint. Most ticks stay within the
	# previous room, so avoid a full layout scan until the boundary.
	if Profile.performance_mode and RKHouseLayout.ROOMS.has(last_room) and (RKHouseLayout.ROOMS[last_room] as Rect2).has_point(Vector2(p.x,p.z)):return last_room
	var room:=RKHouseLayout.room_at(p)
	if room!="":return room
	# Wall/door thresholds are tiny unlabelled gaps between authored rooms.
	# Do not count crossing their seam as a visit to the outdoors.
	if absf(p.x)<10.4 and p.z> -8.8 and p.z<6.0:return last_room if last_room!="" else "hall"
	return "patio" if p.z< -8.8 else ("garden" if p.z>6.0 else "outside")

func calm()->bool:
	return not rat.escape.awake() and rat.lure_time<=0 and rat.held_time<=0 and not rat.hiding and not rat.dead

func reserve_plan()->bool:
	var frame:=Engine.get_physics_frames()
	var house:Node3D=rat.house
	# Don't queue speculative work on a frame already occupied by two urgent
	# tactical searches. This independent token caps roaming at one query.
	if int(house.get_meta("rat_escape_frame",-1))==frame and int(house.get_meta("rat_escape_count",0))>=2:return false
	if int(house.get_meta("rat_explore_frame",-1))==frame:return false
	house.set_meta("rat_explore_frame",frame)
	house.set_meta("rat_explore_count",1)
	return true

func remember_point(points:Array[Vector3],p:Vector3,limit:int)->void:
	points.append(p)
	if points.size()>limit:points.pop_front()

func memory_penalty(p:Vector3)->float:
	var penalty:=0.0
	for i in recent.size():
		penalty+=maxf(0.0,2.6-recent[i].distance_to(p))*.8*(.45+.55*float(i+1)/recent.size())
	for point in failed:penalty+=maxf(0.0,1.65-point.distance_to(p))*2.1
	return penalty

func add_candidate(items:Array[Dictionary],p:Vector3,id:String,passage:bool=false,cross_floor:bool=false)->void:
	if not cross_floor:p.y=floor_y()
	var distance:=rat.global_position.distance_to(p)
	if distance<1.10 or distance>8.7:return
	if not rat.house.rat_clear_at(p,float(rat.data.size),true):return
	var room:=room_of(p)
	var heading:float=rat.direction.dot((p-rat.global_position).normalized())
	var novelty:=.95/(1.0+float(rooms.get(room,0)))
	var score:=novelty+(.85 if room!=last_room else 0.0)+(.42 if passage else 0.0)
	score+=heading*.28-absf(distance-3.1)*.25-memory_penalty(p)+rat.rng.randf_range(-.25,.25)
	if cross_floor:
		# A nearby stair is another interesting path, not a mandatory trip
		# for the entire population. Per-rat cooldown and history avoid ping-pong.
		score+=2.45-maxf(0.0,rat.global_position.distance_to(rat.stairs.own_portal())-2.5)*.30
	items.append({"p":p,"id":id,"passage":passage,"score":score})

func pick_path()->bool:
	var candidates:Array[Dictionary]=[]
	var from:=rat.global_position
	var lower:bool=rat.basement_level
	var size:float=rat.data.size
	if lower:
		for x in [2.65,4.65,6.5,9.2]:
			for z in [-6.55,-3.9,-.9,2.3,4.55]:
				add_candidate(candidates,Vector3(x,floor_y(),z),"cellar")
	else:
		for id in RKHouseLayout.GOALS:
			add_candidate(candidates,RKHouseLayout.GOALS[id],id)
		for opening in rat.house.rat_passages:
			if float(opening.width)<size*.60+.02 or float(opening.height)<size*.455+.015:continue
			var a:Vector3=opening.a
			var b:Vector3=opening.b
			var near:=a if from.distance_to(a)<from.distance_to(b) else b
			if near.distance_to(from)>3.5:continue
			add_candidate(candidates,b if near==a else a,String(opening.id),true)
	if rat.stairs.available() and from.distance_to(rat.stairs.own_portal())<6.3:
		add_candidate(candidates,rat.stairs.other_goal(),"stairs",false,true)
	# Local alternatives encourage natural small trips even when a closed door
	# isolates a room. No fake route: the physical navigation still checks it.
	for i in 6:
		var angle:float=TAU*float(i)/6.0+rat.rng.randf_range(-.25,.25)
		var p:Vector3=from+Vector3(cos(angle),0,sin(angle))*rat.rng.randf_range(1.65,3.4)
		add_candidate(candidates,p,"local")
	candidates.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(a.score)>float(b.score))
	# One route query per token. Failures are remembered; the next think
	# interval tries a different location instead of hammering A* repeatedly.
	if candidates.is_empty():return false
	var choice:Dictionary=candidates[0]
	var target:Vector3=choice.p
	var path:Array[Vector3]=rat.escape.route(from,target)
	if path.is_empty() or path.back().distance_to(target)>.12:
		remember_point(failed,target,5)
		detours+=1
		return false
	var total:=0.0
	var old:=from
	for point in path:
		total+=old.distance_to(point)
		old=point
	if total>15.0:
		remember_point(failed,target,5)
		detours+=1
		return false
	goal=target
	goal_id=choice.id
	rat.refuge_point=goal
	rat.refuge_id="explore_"+goal_id
	rat.refuge_is_passage=bool(choice.passage)
	rat.refuge_path.assign(path)
	active_route=true
	route_time=0.0
	probe_time=0.0
	probe_point=from
	plans+=1
	return true

func tick(delta:float)->void:
	planning_clock=maxf(0.0,planning_clock-delta)
	pause=maxf(0.0,pause-delta)
	if not calm():
		pause=0.0
		calm_time=0.0
		movement_speed=0.0
		if active_route:rat.leave_refuge(.10)
		return
	calm_time+=delta
	var room:=room_of(rat.global_position)
	if room!=last_room:
		last_room=room
		rooms[room]=mini(12,int(rooms.get(room,0))+1)
		room_changes+=1
	if active_route:
		route_time+=delta
		probe_time+=delta
		if probe_time>=.95 and not rat.is_passage_alignment() and not rat.stairs.is_alignment():
			if probe_point.distance_to(rat.global_position)<.18:
				detours+=1
				rat.leave_refuge(.15)
			probe_time=0.0
			probe_point=rat.global_position
		# Bound a calm excursion even if door state changes mid-route.
		if active_route and route_time>15.0 and not rat.is_passage_alignment() and not rat.stairs.is_alignment():
			detours+=1
			rat.leave_refuge(.15)
		return
	if pause>0.0 or planning_clock>0.0 or not rat.refuge_path.is_empty():return
	if not reserve_plan():
		planning_clock=rat.rng.randf_range(.06,.18)
		return
	planning_clock=rat.rng.randf_range(.6,1.3) if pick_path() else rat.rng.randf_range(.38,.75)

func finish()->void:
	if not active_route:return
	active_route=false
	route_time=0.0
	var arrived:=rat.global_position.distance_to(goal)<.36
	if arrived:
		remember_point(recent,goal,8)
		visits+=1
		if calm():
			# A rat sometimes pauses to sniff or listen rather than running
			# perpetually. Keep pauses small, immediately interruptible.
			pause=rat.rng.randf_range(.40,1.05)
			pause_phase=rat.rng.randf_range(0.0,TAU)
			sniffs+=1
			planning_clock=pause
	else:
		remember_point(failed,goal,5)
		planning_clock=rat.rng.randf_range(.18,.42)

func pace(delta:float,normal:float)->float:
	# Keep virtual characteristics distinct without changing stats: mice and
	# ordinary rats trot, heavy mutants patrol more deliberately.
	var factor:=.56 if rat.data.damage==0 else .48
	if rat.species=="fast" or rat.species=="gold":factor=.60
	var requested:=normal*factor
	if active_route and rat.refuge_path.size()<=1:
		requested*=clampf(rat.global_position.distance_to(goal)*1.45,.34,1.0)
	if pause>0.0:requested=0.0
	movement_speed=move_toward(movement_speed,requested,delta*5.0)
	return movement_speed
