extends RefCounted
# One bounded, physically swept leap at a time. Anchors are actual furniture
# collider tops (no wall, window, ceiling or roof is eligible).
enum State {GROUND, APPROACH, AIR, PERCH}
const GRAVITY:=12.0
const TOP_EPS:=.055
const UPPER_TOPS:=[
	["cama",Vector2(-7.55,-6.25),.83],
	["sofa",Vector2(-7.5,4.6),1.18],
	["mesa_sala",Vector2(-7.25,3.1),.68],
	["mueble_tv",Vector2(-7.25,1.05),1.19],
	["sillon",Vector2(-4.60,3.75),.78],
	["mesa_cocina",Vector2(5.35,3.15),.76],
	["silla_norte",Vector2(5.35,1.95),.92],
	["silla_sur",Vector2(5.35,4.35),.92],
	["mostrador",Vector2(9.15,4.55),.98],
	["caja_servicio",Vector2(8.9,-4.25),.96],
	["caja2_servicio",Vector2(7.45,-4.25),.98],
	["caja3_servicio",Vector2(1.65,-4.5),.90],
	["estanteria",Vector2(9.2,-7.15),1.30],
	["almacen",Vector2(2.0,-7.68),.84],
	["caja",Vector2(3.75,-7.9),.62],
	["escritorio",Vector2(-9.60,-3.0),.76]
]
var rat:CharacterBody3D
var state:=State.GROUND
var cooldown:=1.8
var approach:=Vector3.ZERO
var landing:=Vector3.ZERO
var anchor:Dictionary={}
var heading:=Vector3.ZERO
var flight_velocity:=Vector3.ZERO
var timer:=0.0
var descending:=false
var last_landed:=""
var jumps:=0
var downs:=0
var was_airborne:=false
var failed_jumps:=0
var next_candidates:=0

func _init(owner:CharacterBody3D)->void:
	rat=owner

func floor_y()->float:return RKBasement.FLOOR_Y if rat.basement_level else 0.0

func max_height()->float:
	match rat.species:
		"mouse":return 1.30
		"fast","gold":return 1.36
		"common":return 1.22
		"radio":return .80
		"mutant":return .68
		_:return .40

func surfaces()->Array[Dictionary]:
	if rat.basement_level:
		if is_instance_valid(rat.house.basement) and "perches" in rat.house.basement:
			return rat.house.basement.perches
		return []
	if rat.house.has_meta("rat_perch_cache"):return rat.house.get_meta("rat_perch_cache")
	var result:Array[Dictionary]=[]
	for label in UPPER_TOPS:
		for obstacle in rat.house.rat_obstacles:
			var r:Rect2=obstacle.rect
			var top:float=obstacle.top
			if r.get_center().distance_to(label[1])<.025 and absf(top-float(label[2]))<.025:
				result.append({"name":label[0],"rect":r,"top":top})
				break
	rat.house.set_meta("rat_perch_cache",result)
	return result

func orient(p:Vector3)->Basis:
	return Basis(Vector3.UP,atan2(-p.x,-p.z))

func clear_arc(from:Vector3,to:Vector3,up_speed:float,duration:float,basis:Basis)->bool:
	var horizontal:=Vector3(to.x-from.x,0,to.z-from.z)/duration
	var prev:=from
	for i in range(1,9):
		var t:=duration*float(i)/8.0
		var pos:=from+horizontal*t+Vector3.UP*(up_speed*t-.5*GRAVITY*t*t)
		# End a little above the target so intended top contact is not rejected.
		if i==8:pos.y+=TOP_EPS
		if rat.test_move(Transform3D(basis,prev),pos-prev,null,.001,false):return false
		prev=pos
	return true

func plan(p:Dictionary,threat:Vector3,optional_max:float=2.5)->Dictionary:
	var top:float=p.top
	var height:=top-floor_y()
	if height<.27 or height>max_height():return {}
	var r:Rect2=p.rect
	var size:=float(rat.data.size)
	var half:=.43*size+.04
	if minf(r.size.x,r.size.y)<half*2:return {}
	var current:Vector3=rat.global_position
	var spot:=Vector2(current.x,current.z)
	var c:=r.get_center()
	var result:Dictionary={}
	var score:=INF
	for side in [Vector2(1,0),Vector2(-1,0),Vector2(0,1),Vector2(0,-1)]:
		var edge:Vector2=c+side*(r.size*.5)
		if side.x!=0:edge.y=clampf(spot.y,r.position.y+half,r.end.y-half)
		else:edge.x=clampf(spot.x,r.position.x+half,r.end.x-half)
		var start_uv:Vector2=edge+side*(.58+half)
		var dest_uv:Vector2=edge-side*(half+.035)
		var start:=Vector3(start_uv.x,floor_y(),start_uv.y)
		var dest:=Vector3(dest_uv.x,top,dest_uv.y)
		var travel:=current.distance_to(start)
		if travel>optional_max or not rat.house.rat_clear_at(start,size):continue
		if not rat.refuge_segment_clear(current,start):continue
		var ground_dir:=start-current;ground_dir.y=0
		if ground_dir.length()>.06 and rat.test_move(Transform3D(orient(ground_dir.normalized()),current+Vector3.UP*.018),ground_dir,null,.001,false):continue
		# Avoid running into the exterminator to climb.
		var value:=travel+.16*start.distance_to(threat)*-1
		if value>=score:continue
		var dir:=Vector3(-side.x,0,-side.y)
		var b:=orient(dir)
		var v:=sqrt(2.0*GRAVITY*(height+.34))
		var duration:=(v+sqrt(maxf(0,v*v-2*GRAVITY*height)))/GRAVITY
		if start.distance_to(Vector3(dest.x,start.y,dest.z))/duration>4.0:continue
		# Shape is swept over the exact predicted path. Check only candidates
		# near this rat, and only once per think interval. No per-NPC ray spam.
		if not clear_arc(start+Vector3.UP*.018,dest+Vector3.UP*.018,v,duration,b):continue
		result={"approach":start,"landing":dest,"heading":dir,"v":v,"duration":duration,"anchor":p}
		score=value
	return result

# At most one rat performs expensive leap planning per simulation frame.
func reserve_plan()->bool:
	var frame:=Engine.get_physics_frames()
	if int(rat.house.get_meta("rat_perch_plan_frame",-1))!=frame:
		rat.house.set_meta("rat_perch_plan_frame",frame)
		rat.house.set_meta("rat_perch_plan_count",0)
	var n:=int(rat.house.get_meta("rat_perch_plan_count",0))
	if n>=1:return false
	rat.house.set_meta("rat_perch_plan_count",n+1)
	return true

func choose(threat:Vector3,only_name:String="")->bool:
	if state!=State.GROUND:return false
	var best:Dictionary={}
	var score:=INF
	var nearby:Array[Dictionary]=[]
	var position_2d:=Vector2(rat.global_position.x,rat.global_position.z)
	var half:=.43*float(rat.data.size)+.04
	for surface in surfaces():
		if only_name!="" and surface.name!=only_name:continue
		var rect:Rect2=surface.rect
		var center:=rect.get_center()
		var h:=float(surface.top)-floor_y()
		if h<.27 or h>max_height() or minf(rect.size.x,rect.size.y)<half*2:continue
		if center.distance_to(position_2d)>4.0:continue
		var nearest:=Vector2(clampf(position_2d.x,rect.position.x,rect.end.x),clampf(position_2d.y,rect.position.y,rect.end.y))
		nearby.append({"surface":surface,"cost":nearest.distance_squared_to(position_2d)})
	nearby.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.cost<b.cost)
	# Only the closest four suitable supports incur shape sweeps this frame.
	# If all fail, the next think interval tries the next batch instead.
	var offset:=mini(next_candidates,nearby.size()-1) if only_name=="" and not nearby.is_empty() else 0
	for i in range(offset,mini(offset+4,nearby.size())):
		var candidate:=plan(nearby[i].surface,threat)
		if candidate.is_empty():continue
		var val:float=rat.global_position.distance_to(candidate.approach)-.20*candidate.landing.distance_to(threat)
		if val<score:best=candidate;score=val
	if best.is_empty():
		next_candidates=offset+4 if offset+4<nearby.size() else 0
		cooldown=2.0
		return false
	next_candidates=0
	approach=best.approach;landing=best.landing;heading=best.heading;anchor=best.anchor
	# Existing doorway/hideout route never competes with an active committed leap.
	rat.leave_refuge(2.0)
	state=State.APPROACH
	timer=1.6
	return true

func begin(up_speed:float,duration:float,target:Vector3)->void:
	heading=Vector3(target.x-rat.global_position.x,0,target.z-rat.global_position.z).normalized()
	rat.rotation.y=atan2(-heading.x,-heading.z)
	var motion:=Vector3(target.x-rat.global_position.x,0,target.z-rat.global_position.z)
	flight_velocity=motion/duration+Vector3.UP*up_speed
	state=State.AIR
	timer=duration+.9
	was_airborne=true
	rat.model.position.y=0

func start_down()->bool:
	var p:Vector3=rat.global_position
	var size:=float(rat.data.size)
	var h:=p.y-floor_y()
	if h<.12:return false
	var destinations:Array[Vector3]=[approach]
	# The landing face may be blocked after a jump (e.g. a moving door).
	# Try a different genuine ground area instead of trapping the rat.
	for surface in surfaces():
		var rect:Rect2=surface.rect
		if absf(float(surface.top)-p.y)>.10 or not rect.has_point(Vector2(p.x,p.z)):continue
		var half:=.43*size+.08
		for side in [Vector2(1,0),Vector2(-1,0),Vector2(0,1),Vector2(0,-1)]:
			var edge:Vector2=rect.get_center()+side*rect.size*.5+side*(half+.58)
			if side.x!=0:edge.y=clampf(p.z,rect.position.y+half,rect.end.y-half)
			else:edge.x=clampf(p.x,rect.position.x+half,rect.end.x-half)
			destinations.append(Vector3(edge.x,floor_y(),edge.y))
	if rat.escape!=null and rat.escape.frantic():
		var danger:Vector3=rat.escape.predicted_threat()
		destinations.sort_custom(func(a:Vector3,b:Vector3)->bool:return a.distance_squared_to(danger)>b.distance_squared_to(danger))
	for dest in destinations:
		var dir:=Vector3(dest.x-p.x,0,dest.z-p.z).normalized()
		var v:=3.15
		var d:=(v+sqrt(v*v+2*GRAVITY*h))/GRAVITY
		if p.distance_to(dest)>2.8 or not rat.house.rat_clear_at(dest,size):continue
		if not clear_arc(p+Vector3.UP*.018,dest+Vector3.UP*.018,v,d,orient(dir)):continue
		descending=true
		begin(v,d,dest)
		return true
	return false

func tick(delta:float,threat:Vector3,distance:float,held:bool)->bool:
	cooldown=maxf(0,cooldown-delta)
	if state==State.GROUND:
		return false
	timer-=delta
	if state==State.APPROACH:
		if held or timer<=0 or rat.lure_time>0:state=State.GROUND;cooldown=2.5;return false
		var diff:=approach-rat.global_position;diff.y=0
		if diff.length()<.075:
			var height:=landing.y-rat.global_position.y
			var v:=sqrt(2*GRAVITY*(height+.34))
			var t:=(v+sqrt(maxf(0,v*v-2*GRAVITY*height)))/GRAVITY
			if not clear_arc(rat.global_position+Vector3.UP*.018,landing+Vector3.UP*.018,v,t,orient(heading)):
				state=State.GROUND;cooldown=2.8;return false
			descending=false
			begin(v,t,landing)
			jumps+=1
			return true
		var dir:=diff.normalized()
		rat.rotation.y=atan2(-dir.x,-dir.z)
		rat.direction=dir
		rat.velocity=dir*minf(float(rat.data.speed)*rat.speed_factor,diff.length()/delta)
		rat.move_and_slide()
		if rat.get_slide_collision_count()>0:state=State.GROUND;cooldown=2.5
		rat.animate_gait(delta,rat.velocity.length())
		return true
	if state==State.PERCH:
		rat.velocity=Vector3.ZERO
		rat.model.position.y=0
		if held:return true
		rat.phase+=delta*3.0
		if is_instance_valid(rat.head):rat.head.rotation.x=sin(rat.phase)*.08
		if is_instance_valid(rat.tail_base):rat.tail_base.rotation.y=sin(rat.phase*.7)*.18
		if timer<=0 or distance<1.6 or rat.lure_time>0:
			if not start_down():timer=.65
		return true
	# Actual collision motion; no forced height while airborne or perched.
	var motion:=flight_velocity*delta-Vector3.UP*GRAVITY*.5*delta*delta
	flight_velocity.y-=GRAVITY*delta
	if timer<=0:flight_velocity.x=0;flight_velocity.z=0
	var collision:=rat.move_and_collide(motion,false,.001,false)
	rat.velocity=flight_velocity
	if not rat.basement_level and is_instance_valid(rat.house.basement) and rat.house.basement.is_stair(rat.global_position,.35*float(rat.data.size)):
		# The committed sweep starts and ends on the same floor. If a new
		# moving obstacle pushed it into the opening, steer away immediately.
		var back:Vector3=approach-rat.global_position;back.y=0
		back=back.normalized()*4.0
		flight_velocity.x=back.x;flight_velocity.z=back.z
	rat.animate_gait(delta,1.4)
	rat.model.position.y=0
	for leg in rat.legs:leg.rotation.x=lerpf(leg.rotation.x,-.45 if flight_velocity.y>0 else .25,minf(1.0,delta*14))
	if collision:
		var normal:=collision.get_normal()
		if normal.y>.62 and flight_velocity.y<=0:
			rat.velocity=Vector3.ZERO
			if rat.global_position.y>floor_y()+.20:
				state=State.PERCH;timer=rat.rng.randf_range(1.1,2.6)
				last_landed=String(anchor.get("name",""))
			else:
				if descending:downs+=1
				else:failed_jumps+=1
				state=State.GROUND;cooldown=rat.rng.randf_range(3.5,6.0);rat.recalc=0
			return true
		if normal.y<-.5:flight_velocity.y=minf(flight_velocity.y,0)
		flight_velocity.x=0;flight_velocity.z=0
	# On an unusual mesh edge the rat falls naturally. Floors are guarded by
	# real house geometry; a runtime error cannot strand an immortal NPC.
	if rat.global_position.y<floor_y()-.18:
		rat.global_position=approach
		state=State.GROUND;cooldown=4.0;failed_jumps+=1
	return true

func corpse_support()->Vector3:
	var p:Vector3=rat.global_position
	if state!=State.AIR and state!=State.PERCH:return p
	var q:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.08,Vector3(p.x,floor_y()-.05,p.z),1,[rat.get_rid()])
	var hit:=rat.get_world_3d().direct_space_state.intersect_ray(q)
	# Land on the same actual support below an airborne corpse, never leave
	# rewards suspended in empty space or project them through a storey.
	if not hit.is_empty() and hit.normal.y>.5:p.y=hit.position.y
	return p
