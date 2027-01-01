extends RefCounted
## Tactical layer over the existing physical ground and vertical locomotion.
## Only nearby danger is perceived; budgeted route decisions are shared by the
## house, so a 200-rodent infestation cannot request 200 paths on one tick.
var rat:CharacterBody3D
var awareness_clock:=0.0
var memory:=0.0
var panic:=0.0
var threat:=Vector3.ZERO
var threat_motion:=Vector3.ZERO
var heard_frame:=-1
var visible_threat:=false
var managed_route:=false
var route_age:=0.0
var last_refuge:=""
var previous_goal:=Vector3(INF,0,INF)
var recent: Array[Vector3]=[]
var stuck_clock:=0.0
var stuck_origin:=Vector3.ZERO
var replans:=0
var escapes:=0
var alarms:=0
var detours:=0
var escape_kind:=""
const MAX_PLANS_PER_FRAME:=2
const THINK_RANGE:=10.0

func _init(owner:CharacterBody3D)->void:
	rat=owner
	stuck_origin=rat.global_position
	awareness_clock=rat.rng.randf_range(0,.16)

func floor_y()->float:return RKBasement.FLOOR_Y if rat.basement_level else 0.0

func flat(point:Vector3)->Vector3:return Vector3(point.x,floor_y(),point.z)

func separation(a:Vector3,b:Vector3)->float:
	return Vector2(a.x-b.x,a.z-b.z).length()

func coward()->bool:
	return int(rat.data.damage)==0

func awake()->bool:return memory>0.0

func frantic()->bool:return coward() and panic>.20 and awake()

func remember(point:Vector3,seconds:float,intensity:float,motion:Vector3=Vector3.ZERO)->void:
	# Last observed real storey is retained, not projected onto this rat's
	# floor. Cross-storey awareness still requires the actual open portal.
	threat=Vector3(point.x,RKBasement.FLOOR_Y if point.y<-1.6 else 0.0,point.z)
	memory=maxf(memory,seconds)
	panic=maxf(panic,intensity)
	threat_motion=Vector3(motion.x,0,motion.z).limit_length(4.5)

func alert_from_hit()->void:
	if is_instance_valid(rat.player):
		remember(rat.player.global_position,4.8,1.0)
		rat.route_clock=0.0
		rat.hide_cooldown=0.0

func occluded(from:Vector3,to:Vector3)->bool:
	# Use the real collision mask, not a line through a painted wall.
	var d:=from.distance_squared_to(to)
	if d<.001:return false
	var q:=PhysicsRayQueryParameters3D.create(from,to,1,[rat.get_rid()])
	return not rat.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func tick(delta:float)->void:
	memory=maxf(0,memory-delta)
	panic=maxf(0,panic-delta*.22)
	route_age+=delta
	awareness_clock-=delta
	if awareness_clock>0:return
	awareness_clock=rat.rng.randf_range(.18,.30)
	var p:Vector3=rat.player.global_position
	var same_floor:=absf(p.y-rat.global_position.y)<1.45
	var distance:=separation(p,rat.global_position)
	visible_threat=false
	var motion:=Vector3.ZERO
	if rat.player is CharacterBody3D:motion=rat.player.velocity
	# Very close rodents sense movement without needing a perfect line of sight.
	if same_floor and distance<THINK_RANGE:
		var eye:=rat.global_position+Vector3.UP*(.26*float(rat.data.size))
		visible_threat=not occluded(eye,p+Vector3.UP*.65)
		if distance<2.5 or (visible_threat and distance<8.6) or (motion.length()>3.1 and distance<5.2):
			remember(p,3.0 if distance>3.5 else 4.3,clampf(1.16-distance*.12,.27,1.0),motion)
	elif is_instance_valid(rat.house.basement) and rat.global_position.distance_to(rat.stairs.own_portal())<6.0 and distance<8.6:
		# Only perceive the other floor through the actual open stair. Solid
		# floor/ceiling still blocks the sight ray everywhere else.
		var opposite:Vector3=rat.house.rat_navigation.portal(not rat.basement_level)
		if rat.house.basement.is_stair(p,.35) or p.distance_to(opposite)<3.0:
			var eye:Vector3=rat.global_position+Vector3.UP*(.26*float(rat.data.size))
			visible_threat=not occluded(eye,p+Vector3.UP*.65)
			if visible_threat:remember(p,4.3,.75,motion)
	# Player attack writes one short-lived alarm, not an O(N^2) rat broadcast.
	var noise:Dictionary=rat.player.get_meta("rk_rat_noise",{})
	if not noise.is_empty() and int(noise.frame)!=heard_frame:
		heard_frame=int(noise.frame)
		var src:Vector3=noise.position
		if Engine.get_physics_frames()-heard_frame<=24 and absf(src.y-floor_y())<1.45 and separation(src,rat.global_position)<=float(noise.radius):
			remember(src,4.6,.95)
			alarms+=1
			if coward() and not rat.hiding and (not managed_route or route_age>.65):
				rat.route_clock=minf(rat.route_clock,.12)
	# Loss of line of sight keeps a finite last-known location, never live
	# tracking across rooms or floors.
	if memory<=0:threat_motion=Vector3.ZERO

func predicted_threat()->Vector3:
	return threat+threat_motion*.32

func cross_floor_threat()->bool:
	return (threat.y<-1.6)!=rat.basement_level

func reserve_route()->bool:
	var frame:=Engine.get_physics_frames()
	var stage:Node3D=rat.house
	if int(stage.get_meta("rat_escape_frame",-1))!=frame:
		stage.set_meta("rat_escape_frame",frame)
		stage.set_meta("rat_escape_count",0)
	var used:=int(stage.get_meta("rat_escape_count",0))
	if used>=MAX_PLANS_PER_FRAME:return false
	stage.set_meta("rat_escape_count",used+1)
	return true

func route(from:Vector3,to:Vector3)->Array[Vector3]:
	var size:=float(rat.data.size)
	if (from.y<-1.6)!=(to.y<-1.6):return rat.house.rat_navigation.cross_floor_route(from,to,size)
	if rat.basement_level and is_instance_valid(rat.house.basement):
		return rat.house.basement.route(from,to,size)
	return rat.house.rat_navigation.route(from,to,size)

func valid(point:Vector3)->bool:
	return rat.house.rat_clear_at(point,float(rat.data.size),true)

func history_cost(point:Vector3)->float:
	var cost:=0.0
	for visited in recent:
		cost+=maxf(0,1.6-visited.distance_to(point))*.65
	return cost

func estimate(point:Vector3,from:Vector3,kind:String,id:String)->float:
	var d:=separation(point,predicted_threat())
	var travel:=separation(from,point)
	var bonus:=3.3 if kind=="hide" else (2.15 if kind=="passage" else .0)
	if kind=="stairs":
		# Leaving an exposed floor through a real reachable passage can
		# be safer than hiding against a nearby wall.
		d=point.distance_to(predicted_threat())
		travel=rat.global_position.distance_to(rat.stairs.own_portal())+2.0
		bonus=4.8
	return d*.72-travel*.78+bonus-history_cost(point)-(2.7 if id==last_refuge and id!="" else 0.0)

func add_candidate(items:Array[Dictionary],point:Vector3,from:Vector3,kind:String,id:String)->void:
	if kind!="stairs":point=flat(point)
	if point.distance_to(from)<.38 or not valid(point):return
	if point.distance_to(threat)<1.0:return
	items.append({"point":point,"id":id,"kind":kind,"score":estimate(point,from,kind,id)})

func candidates()->Array[Dictionary]:
	var items:Array[Dictionary]=[]
	var from:=flat(rat.global_position)
	var size:=float(rat.data.size)
	var lower:bool=rat.basement_level
	var shelters:Array=rat.house.basement.hideouts if lower else rat.house.rat_hideouts
	for info in shelters:
		var spot:Vector3=info.point
		if float(info.height)<.455*size+.012 or separation(spot,from)>8.2:continue
		add_candidate(items,spot,from,"hide",String(info.id))
	if not lower:
		for info in rat.house.rat_passages:
			if float(info.width)<size*.60+.02 or float(info.height)<size*.455+.015:continue
			var a:Vector3=info.a
			var b:Vector3=info.b
			var near:=a if separation(a,from)<separation(b,from) else b
			var far:=b if near==a else a
			if separation(near,from)>5.5 or separation(far,threat)<separation(near,threat):continue
			add_candidate(items,far,from,"passage",String(info.id))
	if rat.stairs.available() and not cross_floor_threat() and from.distance_to(rat.stairs.own_portal())<6.0:
		add_candidate(items,rat.stairs.other_goal(),from,"stairs","floor_transition")
	# In the absence of a hideout, sample real ground beyond obstacles rather
	# than repeatedly backing against the same wall. A* can detour to them.
	var away:=(from-predicted_threat()).normalized()
	if away.length_squared()<.01:away=rat.direction
	var bias:float=1.0 if int(rat.get_instance_id())%2==0 else -1.0
	for angle in [0.0,.8*bias,-.8*bias,1.55*bias,-1.55*bias,2.2*bias,-2.2*bias]:
		var direction:=away.rotated(Vector3.UP,angle)
		var destination:=from+direction*3.5
		if not valid(destination):destination=from+direction*1.85
		add_candidate(items,destination,from,"run","")
	items.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(a.score)>float(b.score))
	return items

func choose_route()->bool:
	if not coward() or not awake():return false
	var from:=flat(rat.global_position)
	var winner:Dictionary={}
	var best:=-INF
	var tries:=0
	for candidate in candidates():
		if tries>=4:break
		tries+=1
		var goal:Vector3=candidate.point
		var path:=route(from,goal)
		if path.is_empty() or path.back().distance_to(goal)>.24:continue
		var length:=0.0
		var nearest:=INF
		var prev:=from
		for point in path:
			length+=prev.distance_to(point)
			nearest=minf(nearest,point.distance_to(predicted_threat()))
			prev=point
		var exposure:=maxf(0,minf(3.0,separation(from,threat))-.38-nearest)
		var shelter:bool=occluded(goal+Vector3.UP*.18,threat+Vector3.UP*.65)
		var score:float=candidate.score-length*.25-exposure*2.5+(1.2 if shelter else 0.0)
		if score>best:
			winner=candidate.duplicate();winner.path=path;best=score
	if winner.is_empty():return false
	rat.refuge_point=winner.point
	rat.refuge_id=winner.id if winner.id!="" else "escape"
	rat.refuge_is_passage=winner.kind=="passage"
	rat.refuge_path.assign(winner.path)
	rat.hiding=false
	managed_route=true
	route_age=0.0
	escape_kind=winner.kind
	escapes+=1
	if winner.kind=="run":detours+=1
	return true

func record_goal()->void:
	if managed_route:
		last_refuge=rat.refuge_id if rat.refuge_id!="escape" else ""
		previous_goal=rat.refuge_point
		recent.append(previous_goal)
		if recent.size()>3:recent.pop_front()
	managed_route=false
	escape_kind=""
	route_age=0

func route_unsafe()->bool:
	if not managed_route or route_age<.65 or not awake():return false
	if rat.stairs.active or rat.stairs.is_alignment():return false
	if escape_kind=="hunt":return separation(rat.refuge_point,predicted_threat())>2.0
	if rat.refuge_path.is_empty():return false
	# Abandon a route intercepted by the moving player, but never reverse
	# mid-arch where a long body needs to remain aligned.
	if rat.is_passage_alignment() or rat.stairs.is_alignment() or rat.stairs.active:return false
	var wp:Vector3=rat.refuge_path[0]
	var next_risk:=separation(wp,predicted_threat())
	return next_risk<1.12 and separation(rat.global_position,predicted_threat())>next_risk+.45

# Hostile mutations still bite; they can now navigate around a blocked
# sightline instead of running straight into an interior wall.
func choose_hunt()->bool:
	if coward() or not awake() or (visible_threat and not cross_floor_threat()):return false
	var from:=flat(rat.global_position)
	var target:=predicted_threat()
	var away:=from-target
	away.y=0.0
	away=away.normalized()
	if cross_floor_threat() and not rat.stairs.available():return false
	for angle in [0.0,.75,-.75,1.6]:
		var goal:=target+away.rotated(Vector3.UP,angle)*.90
		if cross_floor_threat() and rat.house.basement.is_stair(goal,.3):
			goal=rat.stairs.other_goal()
		if not valid(goal):continue
		var points:=route(from,goal)
		if points.is_empty() or points.back().distance_to(goal)>.24:continue
		rat.refuge_path.assign(points)
		rat.refuge_point=goal
		rat.refuge_id="pursuit"
		rat.refuge_is_passage=false
		managed_route=true
		escape_kind="hunt"
		route_age=0
		return true
	return false

func local_direction(desired:Vector3)->Vector3:
	var from:=flat(rat.global_position)
	var size:=float(rat.data.size)
	var stride:=clampf(.50+float(rat.data.speed)*.09,.65,1.0)
	var options:Array[Dictionary]=[]
	for angle in [0.0,.65,-.65,1.32,-1.32,2.15,-2.15,PI]:
		var d:=desired.rotated(Vector3.UP,angle).normalized()
		var near:=from+d*stride
		var score:=d.dot(desired)*1.2+d.dot(rat.direction)*.38
		if frantic() and rat.lure_time<=0:score+=(separation(near,predicted_threat())-separation(from,predicted_threat()))*1.8
		score-=history_cost(near)*.16
		options.append({"dir":d,"point":near,"score":score})
	options.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(a.score)>float(b.score))
	for option in options:
		var d:Vector3=option.dir
		if rat.house.rat_clear_at(option.point,size) and rat.house.rat_clear_at(from+d*.34,size):return d
	return -rat.direction

func movement_probe(delta:float)->bool:
	stuck_clock+=delta
	if stuck_clock<.68:return false
	stuck_clock=0.0
	var moved:=separation(stuck_origin,rat.global_position)
	stuck_origin=rat.global_position
	if not frantic() or rat.hiding or rat.held_time>0 or rat.is_passage_alignment() or rat.stairs.is_alignment() or rat.stairs.active:return false
	if moved>.28:return false
	replans+=1
	rat.route_clock=0.0
	rat.recalc=0.0
	return managed_route

func pace_multiplier()->float:
	if not frantic():return 1.0
	# Bursts have a ceiling. Existing difficulty, damage, health, and rewards
	# are untouched. Keep gold's evasiveness without an endless sprint.
	return 1.0+panic*(.17 if rat.species=="gold" else .23)
