extends RefCounted
# One lazy, mission-local graph. Surface samples use the real map colliders,
# not the rodent nav (which permits tiny holes and under-furniture shortcuts).
const CELL:=.40
const RADIUS:=.24
const HEIGHT:=1.52
var stage:RKHouse
var graph:=AStar3D.new()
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
		parking_slots.append(truck.helper_parking_position(role))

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
			if point.x>parking_slots[i].x-.95 and absf(point.z-parking_slots[i].z)<1.15:
				nearby.append(item.id)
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
		if local.x>=-RADIUS and local.x<=door.leaf_width+RADIUS and absf(local.z)<RKDoor.THICKNESS*.5+RADIUS:return false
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

func _approaching_stair(p:Vector3,path:PackedVector3Array,index:int)->bool:
	if in_stair_lane(p):return true
	if path.is_empty() or index>=path.size() or index<0:return false
	var distance:=0.0
	var prev:=p
	for i in range(index,mini(path.size(),index+7)):
		var q:=path[i]
		distance+=prev.distance_to(q)
		if distance>1.75:return false
		if on_ramp(q):return true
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
	return route(p,goal,true)

func idle_stair_exit(robot:CharacterBody3D)->PackedVector3Array:
	if not prepared or not in_stair_lane(robot.global_position):return PackedVector3Array()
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
func parking_route(from:Vector3,truck:RKExtractionVehicle,role:String)->PackedVector3Array:
	var goal:=truck.helper_parking_position(role)
	var approach:=goal+Vector3(-1.2,0,0)
	var route_to:=route(from,approach,true)
	if route_to.is_empty() or route_to[-1].distance_to(approach)>.18:return PackedVector3Array()
	var last:Vector3=route_to[-1]
	var route_end:=route(last,goal,true,true)
	if route_end.is_empty() or route_end[-1].distance_to(goal)>.18:return PackedVector3Array()
	for i in range(1,route_end.size()):route_to.append(route_end[i])
	return route_to
