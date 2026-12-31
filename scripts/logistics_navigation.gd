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

func _add_sample(key:Vector2i,p:Vector3,q:PhysicsShapeQueryParameters3D)->void:
	if not p.is_finite() or not _door_clear(p):return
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
					if absf(pa.y-pb.y)>.40:continue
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

func route(from:Vector3,to:Vector3,cargo_target:bool=false)->PackedVector3Array:
	if not prepared:return PackedVector3Array()
	var sources:=_nearby(from,.86,.55)
	var goals:=_nearby(to,1.14,1.0 if not cargo_target else .50)
	for src in sources.slice(0,4):
		var line:=PhysicsRayQueryParameters3D.create(from+Vector3.UP*.60,src.point+Vector3.UP*.60,1,door_rids)
		if not stage.get_world_3d().direct_space_state.intersect_ray(line).is_empty():continue
		for dst in goals.slice(0,12):
			# A pickup has to be reachable from a real adjacent standing point.
			if not cargo_target:
				var q:=PhysicsRayQueryParameters3D.create(dst.point+Vector3.UP*.50,to+Vector3.UP*.23,1,door_rids)
				if not stage.get_world_3d().direct_space_state.intersect_ray(q).is_empty():continue
			var path:=graph.get_point_path(src.id,dst.id)
			if not path.is_empty():return path
	return PackedVector3Array()
