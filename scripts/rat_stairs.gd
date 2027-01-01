extends RefCounted
# A deliberate floor transition uses the real ramp and the unchanged
# physical rodent box. No position interpolation, stair teleport or floor
# snapping is used while travelling between the two landings.
var rat:CharacterBody3D
var active:=false
var aligned:=false
var retreating:=false
var entry:=Vector3.ZERO
var exit:=Vector3.ZERO
var destination_lower:=false
var source_lower:=false
var cooldown:=0.0
var stalled:=0.0
var down_count:=0
var up_count:=0
var failed_count:=0
var physics_frames:=0
var source_kind:=""
var last_kind:=""

func _init(owner:CharacterBody3D)->void:
	rat=owner

func available()->bool:
	return not active and cooldown<=0.0 and is_instance_valid(rat.house.basement)

func own_portal()->Vector3:return rat.house.rat_navigation.portal(rat.basement_level)
func other_goal()->Vector3:return rat.house.rat_navigation.other_floor_goal(rat.basement_level)

func is_alignment()->bool:
	return is_instance_valid(rat.house.basement) and rat.refuge_path.size()>=2 and (rat.house.rat_navigation.portal_pair(rat.refuge_path[0],rat.refuge_path[1]) or rat.house.rat_navigation.landing_alignment(rat.refuge_path[0],rat.refuge_path[1]))

func begin_if_needed()->bool:
	if active:return true
	if not is_instance_valid(rat.house.basement) or rat.refuge_path.is_empty():return false
	var from:=own_portal()
	var target:Vector3=rat.refuge_path[0]
	if not rat.house.rat_navigation.portal_pair(from,target) or rat.global_position.distance_to(from)>.30:return false
	source_lower=rat.basement_level
	destination_lower=not source_lower
	entry=from;exit=target
	active=true;aligned=false;retreating=false;stalled=0.0
	source_kind="explore" if rat.explore.active_route else (rat.escape.escape_kind if rat.escape.managed_route else "route")
	rat.motion_mode=CharacterBody3D.MOTION_MODE_GROUNDED
	rat.floor_snap_length=.22
	rat.floor_max_angle=deg_to_rad(55)
	rat.floor_constant_speed=true
	rat.floor_stop_on_slope=true
	rat.sync_visual_floor(3)
	return true

func physical_floor_y(p:Vector3)->float:
	# The pre/post landing remains flat. On the sloped support the actual
	# body may ride one box half-length above the center contact.
	if p.x<=RKBasement.STAIR_X0:return 0.0
	if p.x>=RKBasement.STAIR_X1:return RKBasement.FLOOR_Y
	return rat.house.basement.stair_surface(p.x)

func supported(p:Vector3)->bool:
	if not active:return absf(p.y-(RKBasement.FLOOR_Y if rat.basement_level else 0.0))<.065
	var tolerance:=.43*float(rat.data.size)+.08
	return p.x>=RKRatNavigation.UPPER_PORTAL.x-.20 and p.x<=RKRatNavigation.LOWER_PORTAL.x+.20 and absf(p.z-RKBasement.STAIR_Z)<.44 and absf(p.y-physical_floor_y(p))<tolerance

func finish()->void:
	active=false
	rat.motion_mode=CharacterBody3D.MOTION_MODE_FLOATING
	rat.velocity=Vector3.ZERO
	rat.model.rotation.x=0.0
	if retreating:
		failed_count+=1
		rat.basement_level=source_lower
		rat.leave_refuge(.5)
		cooldown=2.0
	else:
		rat.basement_level=destination_lower
		if destination_lower:down_count+=1
		else:up_count+=1
		last_kind=source_kind
		if not rat.refuge_path.is_empty() and rat.refuge_path[0].distance_to(exit)<.035:rat.refuge_path.pop_front()
		# A portal may itself be the final goal; normal route completion
		# runs on the landing with the new floor and never strands a pause.
		if rat.refuge_path.is_empty():rat.leave_refuge(.25)
		cooldown=rat.rng.randf_range(8.0,13.0)
	rat.sync_visual_floor(2 if rat.basement_level else 1)
	rat.recalc=0.0
	rat.ground_probe_clock=.25
	rat.vertical.cooldown=maxf(rat.vertical.cooldown,1.2)
	rat.escape.stuck_origin=rat.global_position
	rat.escape.stuck_clock=0.0
	rat.escape.route_age=0.0
	rat.explore.probe_point=rat.global_position
	rat.explore.probe_time=0.0

func tick(delta:float)->bool:
	cooldown=maxf(0.0,cooldown-delta)
	if not active:return false
	physics_frames+=1
	var p:Vector3=rat.global_position
	var goal:=entry if not aligned or retreating else exit
	var flat:=Vector3(goal.x-p.x,0,goal.z-p.z)
	if flat.length()<.055:
		if not aligned:
			aligned=true
			goal=exit
			flat=Vector3(goal.x-p.x,0,goal.z-p.z)
		elif absf(p.y-goal.y)<.085 and rat.is_on_floor():
			finish()
			return true
	var pace:float=float(rat.data.speed)*rat.speed_factor
	if rat.explore.active_route and not rat.escape.awake():pace*=.64
	elif rat.escape.frantic():pace*=rat.escape.pace_multiplier()
	var dir:Vector3=flat.normalized() if flat.length()>.001 else rat.direction
	var held:bool=rat.held_time>0
	if held:
		rat.held_time=maxf(0.0,rat.held_time-delta)
		pace=0.0
	else:
		rat.direction=dir
		rat.rotation.y=atan2(-dir.x,-dir.z)
	var step:Vector3=dir*minf(pace,flat.length()/maxf(delta,.001))
	var rise:float=-3.0 if not rat.is_on_floor() else -.12
	# The tiny concrete seam at the top can catch the leading toe of the
	# horizontal box below the slab while its back still rides the ramp.
	# A small, swept climbing stride clears this lip; no coordinate snap.
	if not held and step.x<-.001 and p.x>RKBasement.STAIR_X0-.12 and p.x<RKBasement.STAIR_X0+.36 and p.y>-.09 and p.y<.03:
		rise=.95
	rat.velocity=Vector3(step.x,rise,step.z)
	rat.move_and_slide()
	var after:Vector3=rat.global_position
	var travelled:=Vector2(after.x-p.x,after.z-p.z).length()
	if held or pace<=.001:stalled=0.0
	elif travelled<.001 and flat.length()>.055:stalled+=delta
	else:stalled=maxf(0,stalled-delta*2.0)
	if stalled>1.8:
		# A newly blocked ramp is retreated along its real support.
		# Reversing the desired endpoint never changes world position.
		retreating=not retreating
		aligned=true
		stalled=0.0
	if rat.is_on_floor():
		var normal:Vector3=rat.global_basis.inverse()*rat.get_floor_normal()
		var pitch:=atan2(normal.z,normal.y) if normal.y>.55 else 0.0
		rat.model.rotation.x=lerpf(rat.model.rotation.x,pitch,minf(1.0,delta*11.0))
	rat.animate_gait(delta,travelled/maxf(delta,.001))
	return true
