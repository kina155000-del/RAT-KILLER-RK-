class_name RKRatNavigation
extends RefCounted
## Lightweight shared 2D route cache for floor-level rodent motion. Actual
## CharacterBody3D collision still decides whether a rodent can fit.
# Real endpoints on the flat supports at either end of the authored ramp.
# Both floor A* caches remain 2D; only deliberate routes may use this link.
const UPPER_PORTAL:=Vector3(4.40,0.0,RKBasement.STAIR_Z)
const LOWER_PORTAL:=Vector3(9.50,RKBasement.FLOOR_Y,RKBasement.STAIR_Z)
const LOWER_APPROACH:=Vector3(9.50,RKBasement.FLOOR_Y,-5.55)
const CELL:=0.40
const REGION:=Rect2i(-33,-31,67,63)
var house: Node3D
var grids: Dictionary={}
var signature: String=""

func _init(stage: Node3D) -> void:
	house=stage

func _door_signature() -> String:
	var value:=""
	for id in house.doors:
		value+=("1" if house.doors[id].target_open else "0")
	return value

func _point(id: Vector2i) -> Vector3:
	return Vector3(float(id.x)*CELL,0,float(id.y)*CELL)

func _id(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x/CELL),roundi(p.z/CELL))

func _mark(grid: AStarGrid2D,r: Rect2) -> void:
	var lo:=Vector2i(ceilf(r.position.x/CELL),ceilf(r.position.y/CELL))
	var hi:=Vector2i(floorf(r.end.x/CELL),floorf(r.end.y/CELL))
	lo=lo.max(REGION.position)
	hi=hi.min(REGION.end-Vector2i.ONE)
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):grid.set_point_solid(Vector2i(x,y),true)

func grid_for(rodent_size: float) -> AStarGrid2D:
	var now:=_door_signature()
	if now!=signature:
		signature=now
		grids.clear()
	var key:=roundi(rodent_size*100.0)
	if grids.has(key):return grids[key]
	var grid:=AStarGrid2D.new()
	grid.region=REGION
	grid.cell_size=Vector2(CELL,CELL)
	grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var radius:=0.30*rodent_size
	var height:=0.455*rodent_size
	if is_instance_valid(house.basement):_mark(grid,RKBasement.APERTURE.grow(radius))
	for obstacle in house.rat_obstacles:
		if float(obstacle.bottom)>=height+0.015 or float(obstacle.top)<0.015:continue
		_mark(grid,(obstacle.rect as Rect2).grow(radius))
	for value in house.doors.values():
		var door: RKDoor=value
		var basis:=Basis(Vector3.UP,door.closed_y+(door.swing if door.target_open else 0.0))
		var hinge:=door.global_position
		var tip:=hinge+basis*Vector3(door.leaf_width,0,0)
		var begin:=Vector2(minf(hinge.x,tip.x),minf(hinge.z,tip.z))
		var end:=Vector2(maxf(hinge.x,tip.x),maxf(hinge.z,tip.z))
		_mark(grid,Rect2(begin,end-begin).grow(radius+RKDoor.THICKNESS*0.5))
	grids[key]=grid
	return grid

func segment_clear(a: Vector3,b: Vector3,size: float,predict: bool=false) -> bool:
	var n:=maxi(1,ceili(a.distance_to(b)/0.14))
	for i in range(1,n+1):
		if not house.rat_clear_at(a.lerp(b,float(i)/float(n)),size,predict):return false
	return true

func _nearest(grid: AStarGrid2D,p: Vector3,size: float) -> Variant:
	var base:=_id(p)
	var best:=INF
	var closest: Variant=null
	for dy in range(-2,3):
		for dx in range(-2,3):
			var id:=base+Vector2i(dx,dy)
			if not REGION.has_point(id) or grid.is_point_solid(id):continue
			var wp:=_point(id)
			var score:=wp.distance_squared_to(p)
			if score<best and segment_clear(p,wp,size,true):
				best=score
				closest=id
	return closest

func portal(lower:bool)->Vector3:
	return LOWER_PORTAL if lower else UPPER_PORTAL

func other_floor_goal(lower:bool)->Vector3:
	# Continue onto a clear, ordinary roaming aisle after crossing rather
	# than immediately turn around at the edge of the stair.
	return Vector3(3.35,0.0,RKBasement.STAIR_Z) if lower else Vector3(9.50,RKBasement.FLOOR_Y,-5.25)

func portal_pair(a:Vector3,b:Vector3)->bool:
	return (a.distance_to(UPPER_PORTAL)<.035 and b.distance_to(LOWER_PORTAL)<.035) or (a.distance_to(LOWER_PORTAL)<.035 and b.distance_to(UPPER_PORTAL)<.035)

func landing_alignment(a:Vector3,b:Vector3)->bool:
	return (a.distance_to(LOWER_APPROACH)<.035 and b.distance_to(LOWER_PORTAL)<.035) or (a.distance_to(LOWER_PORTAL)<.035 and b.distance_to(LOWER_APPROACH)<.035)

func cross_floor_route(from:Vector3,to:Vector3,size:float)->Array[Vector3]:
	var result:Array[Vector3]=[]
	if not is_instance_valid(house.basement):return result
	var source_lower:=from.y<-1.6
	var target_lower:=to.y<-1.6
	if source_lower==target_lower:return result
	var entry:=portal(source_lower)
	var exit:=portal(target_lower)
	var first_goal:=LOWER_APPROACH if source_lower else entry
	# The lower rail ends near the side approach: turn onto the flat
	# landing before heading towards the slope, not diagonally around it.
	var first:Array[Vector3]=house.basement.route(from,first_goal,size) if source_lower else route(from,first_goal,size)
	if first.is_empty():
		if from.distance_to(first_goal)>.12:return result
		first.append(first_goal)
	if first.back().distance_to(first_goal)>.08:return result
	if source_lower:
		if not house.basement.segment_clear(LOWER_APPROACH,entry,size):return result
		first.append(entry)
	var second_start:=LOWER_APPROACH if target_lower else exit
	var second:Array[Vector3]=house.basement.route(second_start,to,size) if target_lower else route(second_start,to,size)
	if second.is_empty() and second_start.distance_to(to)>.12:return result
	if not second.is_empty() and second.back().distance_to(to)>.12:return result
	result.assign(first)
	result.append(exit)
	if target_lower:
		if not house.basement.segment_clear(exit,LOWER_APPROACH,size):return []
		result.append(LOWER_APPROACH)
	for point in second:
		if result.back().distance_to(point)>.02:result.append(point)
	return result

# Explicit passage escape destinations retain their near-side centering
# waypoint. A long rectangular body must face along the arch, not clip
# the upper corner while taking a diagonal shortcut.
func route(from: Vector3,to: Vector3,size: float) -> Array[Vector3]:
	if (from.y<-1.6)!=(to.y<-1.6):return cross_floor_route(from,to,size)
	for opening in house.rat_passages:
		var a: Vector3=opening.a
		var b: Vector3=opening.b
		var near: Vector3
		if to.distance_to(a)<.02:near=b
		elif to.distance_to(b)<.02:near=a
		else:continue
		var axis: Vector3=(to-near).normalized()
		if (from-opening.center).dot(axis)>=0:continue
		if float(opening.width)<size*.60+.02 or float(opening.height)<size*.455+.015:continue
		# Align just before the actual wall face, past adjacent furniture.
		# .62 leaves clearance for the longest eligible rodent body.
		var align: Vector3=opening.center-axis*.62
		if not segment_clear(align,to,size,true):continue
		var aligned:=_ordinary_route(from,align,size)
		if aligned.is_empty() or aligned.back().distance_to(align)>.02:continue
		aligned.append(to)
		return aligned
	return _ordinary_route(from,to,size)

func passage_alignment(near: Vector3,far: Vector3) -> bool:
	for opening in house.rat_passages:
		var a: Vector3=opening.a
		var b: Vector3=opening.b
		var center: Vector3=opening.center
		var align_a:=center+(a-center).normalized()*.62
		var align_b:=center+(b-center).normalized()*.62
		if (near.distance_to(align_a)<.02 and far.distance_to(b)<.02) or (near.distance_to(align_b)<.02 and far.distance_to(a)<.02):return true
	return false

func _ordinary_route(from: Vector3,to: Vector3,size: float) -> Array[Vector3]:
	var result: Array[Vector3]=[]
	from.y=0;to.y=0
	if segment_clear(from,to,size,true):
		result.append(to)
		return result
	var grid:=grid_for(size)
	var first: Variant=_nearest(grid,from,size)
	var last: Variant=_nearest(grid,to,size)
	if first==null or last==null:return result
	var path:=grid.get_id_path(first,last)
	if path.is_empty():return result
	for id in path:
		var pt:=_point(id)
		if pt.distance_to(from)>0.12:result.append(pt)
	if not result.is_empty() and segment_clear(result.back(),to,size,true):result.append(to)
	elif result.is_empty() and segment_clear(from,to,size,true):result.append(to)
	return result

func choose_refuge(from: Vector3,threat: Vector3,size: float) -> Dictionary:
	var candidates: Array[Dictionary]=[]
	for item in house.rat_hideouts:
		if float(item.height)<0.455*size+0.015:continue
		var spot: Vector3=item.point
		var dist:=from.distance_to(spot)
		if dist>9.0 or not house.rat_clear_at(spot,size,true):continue
		# Prefer a nearby, physically sheltered location away from the threat.
		if threat.distance_to(spot)<from.distance_to(threat)*0.60:continue
		candidates.append({"item":item,"score":dist-threat.distance_to(spot)*0.18})
	# A true opening is also a natural escape route to its far mouth.
	for item in house.rat_passages:
		if float(item.width)<size*0.60+0.02 or float(item.height)<size*0.455+0.015:continue
		var a: Vector3=item.a
		var b: Vector3=item.b
		var near:=a if from.distance_to(a)<from.distance_to(b) else b
		var far:=b if near==a else a
		if from.distance_to(near)>5.0 or threat.distance_to(far)<threat.distance_to(near):continue
		candidates.append({"item":{"id":item.id,"point":far,"height":item.height,"passage":true},"score":from.distance_to(near)+1.25})
	candidates.sort_custom(func(a: Dictionary,b: Dictionary):return a.score<b.score)
	# Bound per-rat query work, including high-density missions.
	for index in mini(3,candidates.size()):
		var item: Dictionary=candidates[index].item
		var points:=route(from,item.point,size)
		if not points.is_empty():
			return {"id":item.id,"point":item.point,"passage":item.get("passage",false),"path":points}
	return {}
