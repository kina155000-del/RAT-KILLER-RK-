extends RefCounted
# One lazy, mission-local graph. Surface samples use the real map colliders,
# not the rodent nav (which permits tiny holes and under-furniture shortcuts).
const CELL:=.40
const RADIUS:=.24
const HEIGHT:=1.52
var stage:RKHouse
var graph:=RKRustServiceGraph.new()
var cells:Dictionary={}
var door_rids:Array[RID]=[]
var prepared:=false
var sample_index:=0
var link_index:=0
var keys:Array=[]
var probe:PhysicsShapeQueryParameters3D
# Reservation strip (graph nodes), kept clear of all working paths even
# before a helper reaches its assigned waiting position.
var parking_slots:Array[Vector3]=[]
var parking_nodes:Dictionary={}

func configure_parking(truck:RKExtractionVehicle)->void:
	if not parking_slots.is_empty():return
	for role in ["transport","collector","combat"]:
		for slot in 3:parking_slots.append(truck.helper_parking_position(role,slot))

func _parking_index(p:Vector3)->int:
	var best:=.96
	var slot:=-1
	for i in parking_slots.size():
		var gap:=p.distance_to(parking_slots[i])
		if gap<best:best=gap;slot=i
	return slot

func _prepare_parking_nodes()->void:
	if not parking_nodes.is_empty():return
	for i in parking_slots.size():
		var nearby:Array[int]=[]
		for item in _nearby(parking_slots[i],1.42,.35):
			var point:Vector3=item.point
			# Keep the x=4m approach corridor open; no route cuts
			# diagonally through the neighboring robot's waiting cell.
			var spot:=parking_slots[i]
			if absf(spot.x)>1.0:
				if signf(spot.x)*(point.x-spot.x)>-.95 and absf(point.z-spot.z)<1.15:nearby.append(item.id)
			elif point.z>spot.z-.85 and absf(point.x-spot.x)<1.15:nearby.append(item.id)
		parking_nodes[i]=nearby

# Shared single-file service lane. Robots have no dynamic collision with
# one another, so a reservation keeps opposing missions off the same
# physical slope instead of letting their models intersect.
var stair_owner:WeakRef
var stair_queue:Array[WeakRef]=[]
var stair_wait_count:=0
var stair_timeout_count:=0
var stair_last_move_frame:=0
var stair_last_position:=Vector3.INF

const GRID_WIDTH:=67
const GRID_HEIGHT:=84
const SAMPLE_COUNT:=GRID_WIDTH*GRID_HEIGHT

var workers:Array[WeakRef]=[]
var multi_workers:=false
var crowd_waits:=0
var load_owner:WeakRef
var load_queue:Array[WeakRef]=[]
var peer_requests:Dictionary={}
var yield_until:Dictionary={}
var yield_vector:Dictionary={}

# With a larger team, dispatch one complete basement errand at a
# time. Other helpers continue upstairs; a narrow cellar cannot safely
# fit nine independent route planners at its one access.
var basement_owner:WeakRef
var basement_entered:=false

# Two indoor service lanes, at most one worker of each role. The rest
# can carry out exterior jobs simultaneously or wait for a free aisle.
# Rotation is per-worker and never changes its purchased tier.
var indoor:Dictionary={}
var last_indoor:Dictionary={}
var indoor_release_frame:Dictionary={}
var worker_roles:Dictionary={}

func indoors(p:Vector3)->bool:
	return p.y<-.8 or (p.z<5.7 and absf(p.x)<11.0)

func indoor_owner(role:String)->Node3D:
	var ref:Variant=indoor.get(role)
	var owner:Variant=ref.get_ref() if ref is WeakRef else null
	if not is_instance_valid(owner) or not owner.is_physics_processing():
		indoor.erase(role);return null
	return owner

func active_indoor_count()->int:
	var total:=0
	for role in ["transport","collector","combat"]:
		if is_instance_valid(indoor_owner(role)):total+=1
	return total

func dispatch_available(worker:Node3D,role:String,goal:Vector3)->bool:
	if not multi_workers or not indoors(goal):return true
	var owner:=indoor_owner(role)
	if owner==worker:return true
	if is_instance_valid(owner) or active_indoor_count()>=2:return false
	# Give another purchased slot first chance after a finished indoor
	# errand; an unused turn expires quickly if no other slot needs it.
	if last_indoor.has(role) and Engine.get_physics_frames()-int(indoor_release_frame.get(role,-1000))<90:
		var preferred:=-1
		var last:=int(last_indoor[role])
		for i in range(1,4):
			var wanted:=(last+i)%3
			for ref in workers:
				var peer:Variant=ref.get_ref()
				if is_instance_valid(peer) and peer.is_physics_processing() and peer.slot==wanted and worker_roles.get(peer.get_instance_id(),"")==role:
					preferred=wanted;break
			if preferred>=0:break
		if preferred>=0 and worker.slot!=preferred:return false
	return true

func reserve_dispatch(worker:Node3D,role:String,goal:Vector3)->bool:
	if not dispatch_available(worker,role,goal):return false
	if multi_workers and indoors(goal):indoor[role]=weakref(worker)
	return true

func release_dispatch(worker:Node3D,role:String)->void:
	if indoor_owner(role)!=worker:return
	indoor.erase(role);last_indoor[role]=worker.slot;indoor_release_frame[role]=Engine.get_physics_frames()

func maintain_dispatch(worker:Node3D,role:String,path:PackedVector3Array,index:int)->void:
	if not multi_workers or indoor_owner(role)!=worker or indoors(worker.global_position):return
	for i in range(index,path.size()):
		if indoors(path[i]):return
	release_dispatch(worker,role)

func expedition_owner()->Node3D:
	var worker:Variant=basement_owner.get_ref() if basement_owner!=null else null
	if not is_instance_valid(worker) or not worker.is_physics_processing():
		basement_owner=null;basement_entered=false;return null
	return worker

func basement_available(worker:Node3D,goal:Vector3)->bool:
	if not multi_workers or goal.y>-.8 or worker.global_position.y<-1.60:return true
	var owner:=expedition_owner()
	return not is_instance_valid(owner) or owner==worker

func reserve_basement(worker:Node3D,goal:Vector3)->bool:
	if not basement_available(worker,goal):return false
	if multi_workers and goal.y<-.8 and worker.global_position.y>=-1.60 and expedition_owner()!=worker:
		basement_owner=weakref(worker);basement_entered=false
	return true

func release_basement(worker:Node3D)->void:
	if expedition_owner()==worker:basement_owner=null;basement_entered=false

func maintain_basement(worker:Node3D,path:PackedVector3Array,index:int)->void:
	if not multi_workers or expedition_owner()!=worker:return
	var p:=worker.global_position
	if p.y<-1.60:basement_entered=true
	if basement_entered and p.y>-.30 and not _service_zone(p):
		release_basement(worker);return
	if not basement_entered and p.y>-.30 and not _service_zone(p):
		var pending:=false
		for i in range(index,path.size()):
			if path[i].y<-1.60:pending=true;break
		if not pending:release_basement(worker)

func retreat_upstairs(worker:Node3D)->PackedVector3Array:
	if not multi_workers or worker.global_position.y>=-1.60:return PackedVector3Array()
	return route(worker.global_position,Vector3(0,0,8.7),true)

func _load_worker()->Node3D:
	var owner:Variant=load_owner.get_ref() if load_owner!=null else null
	if not is_instance_valid(owner) or not owner.is_physics_processing():
		load_owner=null;return null
	return owner

func release_load(robot:Node3D)->void:
	for i in range(load_queue.size()-1,-1,-1):
		var peer:Variant=load_queue[i].get_ref()
		if not is_instance_valid(peer) or peer==robot:load_queue.remove_at(i)
	if _load_worker()==robot:load_owner=null

func loading_wait(robot:Node3D,truck:RKExtractionVehicle,working:bool)->bool:
	if not multi_workers:return false
	if not working:
		release_load(robot);return false
	if robot.global_position.distance_to(truck.load_position())>3.0:
		release_load(robot);return false
	if _load_worker()==robot:return false
	for i in range(load_queue.size()-1,-1,-1):
		var peer:Variant=load_queue[i].get_ref()
		if not is_instance_valid(peer) or not peer.is_physics_processing():load_queue.remove_at(i)
	if not load_queue.any(func(ref):return ref.get_ref()==robot):load_queue.append(weakref(robot))
	if _load_worker()==null and load_queue[0].get_ref()==robot:
		load_owner=weakref(robot);load_queue.pop_front();return false
	return true

func _waiting_motion(robot:CharacterBody3D,owner:Node3D,stairs:bool)->Vector3:
	if not is_instance_valid(owner):return Vector3.ZERO
	var p:=robot.global_position
	if stairs and on_ramp(p):return Vector3.ZERO
	var goal:=Vector3.ZERO
	if stairs:
		var upper_door:=p.y>-.4 and p.x<1.65 and p.x>.0 and absf(p.z-RKBasement.STAIR_Z)<.85
		if not _service_zone(p) and not upper_door and _horizontal_gap(p,owner.global_position)>1.45:return Vector3.ZERO
		# An outside waiter must move AWAY from the doorway, not enter
		# the occupied room. Distinguish exterior hall from inner landing.
		if p.y<RKBasement.FLOOR_Y+.5:
			goal=Vector3(7.9,p.y,-4.9 if p.z>=RKBasement.STAIR_Z else -8.0)
		elif p.x<1.65:
			goal=Vector3(.60,p.y,-5.25 if p.z>=RKBasement.STAIR_Z else -8.15)
		else:goal=Vector3(2.25,p.y,-5.65 if p.z>=RKBasement.STAIR_Z else -7.8)
	else:
		if _horizontal_gap(p,owner.global_position)>1.8:return Vector3.ZERO
		goal=Vector3(-3.8,p.y,14.6 if p.z<17.0 else 19.0)
	var offset:=goal-p;offset.y=0
	if offset.length()<.16:return Vector3.ZERO
	return offset.normalized()*1.1


func register_worker(robot:CharacterBody3D,slot:int,role:String)->void:
	workers.append(weakref(robot))
	worker_roles[robot.get_instance_id()]=role
	if slot>0:multi_workers=true
	if multi_workers:
		# Extra crew share a dedicated physical collision layer. The player
		# and rodents still use their original masks, while assistants'
		# actual capsules cannot interpenetrate even during a slide.
		for ref in workers:
			var peer:Variant=ref.get_ref()
			if is_instance_valid(peer):
				peer.collision_layer|=128
				peer.collision_mask|=128

func _crowd_peers(robot:CharacterBody3D)->Array[CharacterBody3D]:
	var result:Array[CharacterBody3D]=[]
	for ref in workers:
		var other:Variant=ref.get_ref()
		if not is_instance_valid(other) or other==robot or not other.is_physics_processing():continue
		if absf(other.global_position.y-robot.global_position.y)>.65 or other.global_position.distance_to(robot.global_position)>1.80:continue
		result.append(other)
	return result

func _horizontal_gap(a:Vector3,b:Vector3)->float:
	return Vector2(a.x-b.x,a.z-b.z).length()

# A compact team still uses the real static-body sweep. With additional
# workers, steer locally around peers before stepping into their chassis.
# Door/stair graph remains unchanged and single lane retains priority.
func peer_motion(robot:CharacterBody3D,request:Vector3,delta:float,waiting:bool=false)->Vector3:
	if not multi_workers:return request
	var p:=robot.global_position
	var flat:=Vector3(request.x,0,request.z)
	var peers:=_crowd_peers(robot)
	var owner:=_owner()
	peer_requests[robot.get_instance_id()]=flat
	# Keep an entire end landing clear while another worker owns the
	# ramp -- even a fighter whose nearby target stopped its route.
	var staging:=Vector3.ZERO
	if is_instance_valid(owner) and owner!=robot and not on_ramp(p):
		var lower_end:=p.y<RKBasement.FLOOR_Y+.45 and p.x>8.18 and absf(p.z-RKBasement.STAIR_Z)<1.75
		var upper_end:=p.y>-.40 and p.x>0.25 and p.x<5.05 and absf(p.z-RKBasement.STAIR_Z)<1.12
		if lower_end or upper_end:staging=_waiting_motion(robot,owner,true)
		if staging.length_squared()>.001:
			flat=staging
			# Use a short swept side step even if the ordinary target is
			# beyond a solid railing; subsequent frames find the pocket.
			if robot.test_move(robot.global_transform,flat.normalized()*.30):
				for angle in [.60,-.60,1.15,-1.15]:
					var side:=flat.rotated(Vector3.UP,angle)
					if not robot.test_move(robot.global_transform,side.normalized()*.30):flat=side;break
	if peers.is_empty():return Vector3(flat.x,request.y,flat.z)
	if waiting and flat.length_squared()<.001:
		staging=_waiting_motion(robot,owner,true)
		if staging.length_squared()<.001:staging=_waiting_motion(robot,_load_worker(),false)
		flat=staging

	if flat.length_squared()<.001:return request
	var dt:=maxf(delta,.001)
	var speed:=flat.length()
	var original:=flat.normalized()
	var rid:=robot.get_instance_id()
	var frame:=Engine.get_physics_frames()
	if not on_ramp(p) and staging.length_squared()<.001:
		if int(yield_until.get(rid,0))>frame:
			var preferred:Vector3=yield_vector[rid]
			if not robot.test_move(robot.global_transform,preferred*.26):original=preferred
		else:
			for peer in peers:
				if peer==owner or (robot!=owner and peer.get_instance_id()<rid):
					var peer_request:Vector3=peer_requests.get(peer.get_instance_id(),Vector3.ZERO)
					var away:=p-peer.global_position;away.y=0
					if away.length()>.001 and away.length()<1.12 and original.dot(away.normalized())<-.10 and peer_request.length_squared()>.03 and peer_request.normalized().dot(away.normalized())>.10:
						for offset in [0.0,.70,-.70,1.4,-1.4]:
							var yield_dir:=away.normalized().rotated(Vector3.UP,offset)
							if not robot.test_move(robot.global_transform,yield_dir*.35):
								yield_until[rid]=frame+24
								yield_vector[rid]=yield_dir
								original=yield_dir
								flat=original*speed
								break
						break
	flat=original*speed
	var close:=false
	for peer in peers:
		var gap:=_horizontal_gap(p,peer.global_position)
		var next_gap:=_horizontal_gap(p+flat*dt,peer.global_position)
		if (next_gap<gap-.0001 and gap<1.12) or (gap<.79 and next_gap<gap+.001):close=true;break
	if not close:return Vector3(original.x*speed,request.y,original.z*speed)
	var min_gap:=.79
	var best:=Vector3.ZERO
	var score_best:=-INF
	# On the ramp keep the single-file longitudinal heading. On real
	# landings and rooms choose a physically open side or yield.
	var angles:Array=[0.0] if on_ramp(p) else [0.0,.48,-.48,.95,-.95,1.44,-1.44,2.15,-2.15]
	for angle in angles:
		var vector:=original.rotated(Vector3.UP,angle)
		var step:=vector*speed
		var candidate:=p+step*dt
		var legal:=true
		var clearance:=INF
		var gain:=0.0
		for peer in peers:
			var old_gap:=_horizontal_gap(p,peer.global_position)
			var new_gap:=_horizontal_gap(candidate,peer.global_position)
			if new_gap<min_gap and new_gap<old_gap-.0001:legal=false;break
			clearance=minf(clearance,new_gap)
			if old_gap<1.35:gain+=new_gap-old_gap
		if not legal:continue
		if absf(angle)>.01 and robot.test_move(robot.global_transform,vector*.30):continue
		# Proactive steering prevents both workers entering the same
		# narrow lane. A small right-hand bias breaks head-on symmetry.
		var score:=cos(angle)*.75+minf(clearance,1.5)*.28+gain/dt*.16+(0.035 if angle>0 else 0.0)
		if score>score_best:score_best=score;best=step
	if best.length_squared()<.001:crowd_waits+=1
	return Vector3(best.x,request.y,best.z)

func _init(house:RKHouse)->void:
	stage=house

func _allowed(x:float,z:float)->bool:
	if z>12.5:
		return z<20.55 and absf(x)<(1.12 if z<13.55 else 5.7)
	return absf(x)<13.2 and z> -12.65

func _support(x:float,z:float,high:float,low:float)->Vector3:
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(x,high,z),Vector3(x,low,z),1,door_rids)
	var hit:=stage.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y<.55:return Vector3.INF
	return hit.position+Vector3.UP*.035

func _door_clear(p:Vector3)->bool:
	if p.y<-.4:return true
	for door:RKDoor in stage.doors.values():
		# Plan around the open leaf. The assistant opens a closed door only
		# when approaching its actual doorway; no remote opening or phasing.
		var local:=Basis(Vector3.UP,door.closed_y+door.swing).inverse()*(p-door.global_position)
		if local.x>=-RADIUS and local.x<=door.leaf_width+RADIUS and absf(local.z)<RKDoor.thickness()*.5+RADIUS:return false
	return true

# The ramp is a continuous physical slope, not a sideways step. Ground
# samples near its base can hit the ramp top even during the lower-floor
# ray; classify by its real surface height before admitting graph nodes.
func on_ramp(p:Vector3)->bool:
	if not is_instance_valid(stage.basement):return false
	return p.x>=RKBasement.STAIR_X0-.015 and p.x<=RKBasement.STAIR_X1+.015 and absf(p.z-RKBasement.STAIR_Z)<.74 and absf(p.y-stage.basement.stair_surface(p.x))<.13 and p.y>RKBasement.FLOOR_Y+.10

func _ramp_center(p:Vector3)->bool:
	# One verified grid row, within 15 cm of the stair center. The old row
	# at z=-7.6 was only 7 cm from a rail/support edge, narrower than a robot.
	return absf(p.z-RKBasement.STAIR_Z)<.20

func _stair_connection(a:Vector3,b:Vector3)->bool:
	var ar:=on_ramp(a)
	var br:=on_ramp(b)
	if not ar and not br:return true
	if ar and br:
		return _ramp_center(a) and _ramp_center(b) and absf(a.z-b.z)<.02
	var slope:Vector3=a if ar else b
	var landing:Vector3=b if ar else a
	if not _ramp_center(slope) or absf(landing.z-slope.z)>.28:return false
	# The only legal way onto/off the stair is forward over one of the
	# two end faces. Never connect a lower aisle to the side of the ramp
	# merely because the point-center ray happens to be unobstructed.
	if landing.x<RKBasement.STAIR_X0 and slope.x<RKBasement.STAIR_X0+.44 and landing.y>-.25:return true
	if landing.x>RKBasement.STAIR_X1 and slope.x>RKBasement.STAIR_X1-.44 and absf(landing.y-RKBasement.FLOOR_Y)<.20:return true
	return false

func _source_connection(a:Vector3,b:Vector3)->bool:
	var ar:=on_ramp(a)
	var br:=on_ramp(b)
	if ar and br:
		# A robot already on the physical tread may align to its center row.
		return _ramp_center(b) and absf(a.z-b.z)<.58
	if ar or br:return _stair_connection(a,b)
	return true

func in_stair_lane(p:Vector3)->bool:
	if not is_instance_valid(stage.basement):return false
	if on_ramp(p):return true
	# Include the clear end landings, not the room underneath the stair.
	if p.y>-.38 and p.x>=RKBasement.STAIR_X0-.78 and p.x<=RKBasement.STAIR_X0+.22 and absf(p.z-RKBasement.STAIR_Z)<.68:return true
	return p.y<RKBasement.FLOOR_Y+.40 and p.x>=RKBasement.STAIR_X1-.18 and p.x<=RKBasement.STAIR_X1+.62 and absf(p.z-RKBasement.STAIR_Z)<.85

func _service_zone(p:Vector3)->bool:
	if on_ramp(p):return true
	return (p.y>-.40 and p.x>2.75 and p.x<5.2 and absf(p.z-RKBasement.STAIR_Z)<1.10) or (p.y<RKBasement.FLOOR_Y+.45 and p.x>8.18 and absf(p.z-RKBasement.STAIR_Z)<1.75)

func _approaching_stair(p:Vector3,path:PackedVector3Array,index:int)->bool:
	if in_stair_lane(p) or (multi_workers and _service_zone(p)):return true
	if path.is_empty() or index>=path.size() or index<0:return false
	var distance:=0.0
	var prev:=p
	for i in range(index,mini(path.size(),index+7)):
		var q:=path[i]
		distance+=prev.distance_to(q)
		if distance>(2.75 if multi_workers else 1.75):return false
		if on_ramp(q) or (multi_workers and _service_zone(q)):return true
		prev=q
	return false

func _owner()->Node3D:
	var owner:Variant=stair_owner.get_ref() if stair_owner!=null else null
	if not is_instance_valid(owner) or not owner.is_physics_processing():
		stair_owner=null
		return null
	var frame:=Engine.get_physics_frames()
	if not stair_last_position.is_finite() or owner.global_position.distance_to(stair_last_position)>.04:
		stair_last_position=owner.global_position
		stair_last_move_frame=frame
	# A canceled/blocked approach may not hold an unused token forever.
	# Never expire a token while its actual owner occupies the slope.
	if not on_ramp(owner.global_position) and frame-stair_last_move_frame>240:
		stair_owner=null
		stair_timeout_count+=1
		return null
	return owner

func release_stair(robot:Node3D)->void:
	_erase_waiter(robot)
	if stair_owner!=null and stair_owner.get_ref()==robot:stair_owner=null

func _claim_stair(robot:Node3D)->void:
	stair_owner=weakref(robot)
	stair_last_position=robot.global_position
	stair_last_move_frame=Engine.get_physics_frames()
	_erase_waiter(robot)

func _erase_waiter(robot:Node3D)->void:
	for i in range(stair_queue.size()-1,-1,-1):
		var waiter:Variant=stair_queue[i].get_ref()
		if not is_instance_valid(waiter) or not waiter.is_physics_processing() or waiter==robot:stair_queue.remove_at(i)

# True means deliberately wait, not path failure. Hold before the ramp
# (while the other worker clears its landing), then proceed in FIFO order.
func stair_wait(robot:CharacterBody3D,path:PackedVector3Array,index:int)->bool:
	var p:=robot.global_position
	var near:=_approaching_stair(p,path,index)
	var owner:=_owner()
	if not is_instance_valid(owner):stair_owner=null
	if owner==robot:
		_erase_waiter(robot)
		if not near:stair_owner=null
		return false
	if not near:
		_erase_waiter(robot)
		return false
	for i in range(stair_queue.size()-1,-1,-1):
		var waiter:Variant=stair_queue[i].get_ref()
		if not is_instance_valid(waiter) or not waiter.is_physics_processing():stair_queue.remove_at(i)
	var queued:=false
	for ref in stair_queue:
		if ref.get_ref()==robot:queued=true;break
	if not queued:stair_queue.append(weakref(robot))
	# Already on the slope (e.g. a restored route): finish the actual
	# crossing rather than freeze there while a distant worker waits.
	if not is_instance_valid(owner) and (on_ramp(p) or stair_queue[0].get_ref()==robot):
		_claim_stair(robot)
		return false
	stair_wait_count+=1
	return true

func _exit_path(p:Vector3,upstairs:bool)->PackedVector3Array:
	var goal:=Vector3(3.6,.035,-6.8) if upstairs else Vector3(9.2,RKBasement.FLOOR_Y+.035,-5.2 if p.z>=RKBasement.STAIR_Z else -8.0)
	if multi_workers:goal=Vector3(2.4,.035,-6.8) if upstairs else Vector3(8.0,RKBasement.FLOOR_Y+.035,-4.9 if p.z>=RKBasement.STAIR_Z else -8.0)
	return route(p,goal,true)

func idle_stair_exit(robot:CharacterBody3D)->PackedVector3Array:
	if not prepared or not (in_stair_lane(robot.global_position) or (multi_workers and _service_zone(robot.global_position))):return PackedVector3Array()
	if _owner()!=robot:return PackedVector3Array()
	var p:=robot.global_position
	return _exit_path(p,p.y>RKBasement.FLOOR_Y*.5)

func retreat_stair(robot:CharacterBody3D,next:Vector3)->PackedVector3Array:
	if not prepared or not in_stair_lane(robot.global_position) or _owner()!=robot:return PackedVector3Array()
	var p:=robot.global_position
	# Retreat over the already traversed side when a travel segment is
	# physically blocked. Keep carried manifests and the token intact.
	var upstairs:=next.x>=p.x if next.is_finite() and absf(next.x-p.x)>.05 else p.y>RKBasement.FLOOR_Y*.5
	return _exit_path(p,upstairs)

func face_step(robot:CharacterBody3D,next:Vector3,delta:float)->void:
	var flat:=next-robot.global_position
	flat.y=0
	if flat.length_squared()<.001:return
	if on_ramp(next) and absf(flat.x)>.035:
		# The central stair row is longitudinal. Align wheel/body art with
		# it before the leading axle enters, rather than swing into a rail.
		robot.rotation.y=atan2(-flat.x,0.0)
	else:
		robot.rotation.y=lerp_angle(robot.rotation.y,atan2(-flat.x,-flat.z),minf(1.0,delta*15.0))

func visual_layer(p:Vector3)->int:
	return 3 if on_ramp(p) else (2 if p.y<-1.6 else 1)

func align_robot_art(robot:CharacterBody3D,art:Node3D,delta:float)->void:
	if not is_instance_valid(art):return
	var target:=Basis.IDENTITY
	if robot.is_on_floor() and on_ramp(robot.global_position):
		var up:Vector3=(robot.global_basis.inverse()*robot.get_floor_normal()).normalized()
		if up.y>.55:
			var z:Vector3=(Vector3.BACK-up*Vector3.BACK.dot(up)).normalized()
			target=Basis(up.cross(z).normalized(),up,z)
	art.basis=art.basis.orthonormalized().slerp(target,minf(1.0,delta*11.0))

func _add_sample(key:Vector2i,p:Vector3,q:PhysicsShapeQueryParameters3D)->void:
	if not p.is_finite() or not _door_clear(p):return
	if on_ramp(p) and not _ramp_center(p):return
	for id in cells.get(key,[]):
		if absf(graph.get_point_position(id).y-p.y)<.13:return
	# Lift the clearance probe slightly on the steep ramp to avoid counting
	# its own sloping support. Actual movement uses a physical capsule.
	q.transform=Transform3D(Basis.IDENTITY,p+Vector3.UP*(HEIGHT*.5+.09))
	if not stage.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():return
	var id:=graph.get_available_point_id()
	graph.add_point(id,p)
	if not cells.has(key):cells[key]=[]
	cells[key].append(id)

# Prepare only after the first unattended bag and distribute queries over
# frames; buying a helper does not add a large synchronous start-up cost.
func prepare_step(budget:int=128)->bool:
	if prepared:return true
	if probe==null:
		for door:RKDoor in stage.doors.values():door_rids.append(door.get_rid())
		var capsule:=CapsuleShape3D.new()
		capsule.radius=RADIUS
		capsule.height=HEIGHT
		probe=PhysicsShapeQueryParameters3D.new()
		probe.shape=capsule
		probe.collision_mask=1
		probe.exclude=door_rids
	if sample_index<SAMPLE_COUNT:
		var end:=mini(sample_index+budget,SAMPLE_COUNT)
		while sample_index<end:
			var x:=sample_index%GRID_WIDTH-33
			var z:=floori(float(sample_index)/GRID_WIDTH)-32
			sample_index+=1
			var px:=float(x)*CELL
			var pz:=float(z)*CELL
			var key:=Vector2i(x,z)
			if not _allowed(px,pz):continue
			_add_sample(key,_support(px,pz,.27,-.44),probe)
			var lower:=Vector2(px,pz)
			if is_instance_valid(stage.basement) and RKBasement.ROOM.grow(-.31).has_point(lower):
				_add_sample(key,_support(px,pz,-2.92,-3.36),probe)
				if absf(pz-RKBasement.STAIR_Z)<.49 and px>=RKBasement.STAIR_X0-.25 and px<=RKBasement.STAIR_X1+.40:
					var y:=stage.basement.stair_surface(px)
					_add_sample(key,_support(px,pz,y+.19,y-.23),probe)
		if sample_index==SAMPLE_COUNT:keys=cells.keys()
		return false
	# Cardinal connections only. Never bridge storeys or diagonally cross
	# a stair rail. Adjacent support heights must be walkably continuous.
	var link_end:=mini(link_index+budget,keys.size())
	while link_index<link_end:
		var key:Vector2i=keys[link_index]
		link_index+=1
		for step in [Vector2i.RIGHT,Vector2i.DOWN]:
			for a:int in cells[key]:
				var pa:=graph.get_point_position(a)
				for b:int in cells.get(key+step,[]):
					var pb:=graph.get_point_position(b)
					if absf(pa.y-pb.y)>.40 or not _stair_connection(pa,pb):continue
					var ray:=PhysicsRayQueryParameters3D.create(pa+Vector3.UP*.73,pb+Vector3.UP*.73,1,door_rids)
					if stage.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():graph.connect_points(a,b)
	prepared=link_index>=keys.size()
	return prepared

func _nearby(p:Vector3,radius:float,height:float)->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	var base:=Vector2i(roundi(p.x/CELL),roundi(p.z/CELL))
	var extent:=ceili(radius/CELL)+1
	for x in range(-extent,extent+1):
		for z in range(-extent,extent+1):
			for id:int in cells.get(base+Vector2i(x,z),[]):
				var candidate:=graph.get_point_position(id)
				if absf(candidate.y-p.y)>height:continue
				var distance:=candidate.distance_to(p)
				if distance>radius:continue
				result.append({"id":id,"point":candidate,"distance":distance})
	result.sort_custom(func(a:Dictionary,b:Dictionary):return a.distance<b.distance)
	return result

func route(from:Vector3,to:Vector3,cargo_target:bool=false,parking_goal:bool=false)->PackedVector3Array:
	if not prepared:return PackedVector3Array()
	_prepare_parking_nodes()
	var source_slot:=_parking_index(from)
	var goal_slot:=_parking_index(to) if parking_goal else -1
	# Temporary graph masks are synchronous; always restore before another
	# NPC can plan. A worker can exit its own reserved cell, while all other
	# parked cells are avoided during both travel and active work.
	var disabled:Array[int]=[]
	for i in parking_nodes:
		if i==source_slot or i==goal_slot:continue
		for id:int in parking_nodes[i]:
			if not graph.is_point_disabled(id):
				graph.set_point_disabled(id,true)
				disabled.append(id)
	var result:=_route(from,to,cargo_target)
	for id in disabled:graph.set_point_disabled(id,false)
	return result

func _route(from:Vector3,to:Vector3,cargo_target:bool=false)->PackedVector3Array:
	if not prepared:return PackedVector3Array()
	var sources:=_nearby(from,.86,.55)
	var goals:=_nearby(to,1.27 if _parking_index(to)>=0 else 1.14,1.0 if not cargo_target else .50)
	for src in sources.slice(0,8):
		if graph.is_point_disabled(src.id):continue
		if not _source_connection(from,src.point):continue
		var line:=PhysicsRayQueryParameters3D.create(from+Vector3.UP*.60,src.point+Vector3.UP*.60,1,door_rids)
		if not stage.get_world_3d().direct_space_state.intersect_ray(line).is_empty():continue
		for dst in goals.slice(0,16):
			if graph.is_point_disabled(dst.id):continue
			# A pickup has to be reachable from a real adjacent standing point.
			if not cargo_target:
				var q:=PhysicsRayQueryParameters3D.create(dst.point+Vector3.UP*.50,to+Vector3.UP*.23,1,door_rids)
				if not stage.get_world_3d().direct_space_state.intersect_ray(q).is_empty():continue
			var path:=graph.get_point_path(src.id,dst.id)
			if not path.is_empty():return path
	return PackedVector3Array()

# Parking is an exact reserved endpoint, never the broad nearest cargo
# fallback. A west-side approach leaves stationary helpers out of traffic.
func parking_route(from:Vector3,truck:RKExtractionVehicle,role:String,slot:int=0)->PackedVector3Array:
	var goal:=truck.helper_parking_position(role,slot)
	var approach:=goal+Vector3(-signf(goal.x)*1.2,0,0) if absf(goal.x)>1.0 else goal+Vector3(3.6,0,0)
	var route_to:=route(from,approach,true)
	if route_to.is_empty() or route_to[-1].distance_to(approach)>.18:return PackedVector3Array()
	var last:Vector3=route_to[-1]
	var route_end:=route(last,goal,true,true)
	if route_end.is_empty() or route_end[-1].distance_to(goal)>.18:return PackedVector3Array()
	for i in range(1,route_end.size()):route_to.append(route_end[i])
	return route_to
