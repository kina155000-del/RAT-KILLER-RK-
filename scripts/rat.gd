class_name RKRat
extends CharacterBody3D

signal eliminated(rat: RKRat)
signal bite(amount: int)

var species: String = "common"
var hp := 1
var data: Dictionary
var house: RKHouse
var player: Node3D
var speed_factor := 1.0
var model: Node3D
var legs: Array[Node3D] = []
var tail_base: Node3D
var tail_tip: Node3D
var head: Node3D
var direction := Vector3.FORWARD
var recalc := 0.0
var bite_timer := 0.0
var held_time := 0.0
var lure_time := 0.0
var lure_point := Vector3.ZERO
var phase := 0.0
var dead := false
var arcade_statuses:Dictionary={}
var status_badge:MeshInstance3D

func apply_arcade_status(kind:String,total:int)->void:
	if dead or total<=0 or arcade_statuses.has(kind) or kind not in ["toxic_bait","toxic_cloud"]:return
	arcade_statuses[kind]={"steps":4,"left":total,"clock":.40}
	if not is_instance_valid(status_badge):
		status_badge=MeshInstance3D.new()
		var diamond:=PrismMesh.new()
		diamond.size=Vector3(.13,.19,.09)*RKRules.RODENT_SCALE_RATIO
		status_badge.mesh=diamond
		status_badge.position=Vector3.UP*.54*float(data.size)
		status_badge.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		status_badge.layers=visual_floor_layer
		add_child(status_badge)
	var tint:=StandardMaterial3D.new()
	tint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.albedo_color=Color(.25,.95,.58) if kind=="toxic_bait" else Color(.63,.24,.92)
	status_badge.material_override=tint

func advance_arcade_status(delta:float)->void:
	if arcade_statuses.is_empty() and not is_instance_valid(status_badge):return
	for kind in arcade_statuses.keys():
		var state:Dictionary=arcade_statuses[kind]
		state.clock-=delta
		while state.clock<=0 and int(state.steps)>0 and not dead:
			var amount:=ceili(float(state.left)/float(state.steps))
			state.left-=amount
			state.steps-=1
			state.clock+=.42
			hit(amount,kind,global_position+Vector3.UP*.15,Vector3.ZERO)
		if int(state.steps)<=0 or dead:
			arcade_statuses.erase(kind)
		if dead:break
	if is_instance_valid(status_badge):
		status_badge.rotation.y+=delta*3.0
		if arcade_statuses.is_empty() or dead:
			status_badge.hide()
			status_badge.queue_free()
			status_badge=null

var retained := false
var last_impact:Dictionary={}
var impact_fx:Node
var basement_level:=false
var visual_floor_layer:=1
var stairs:RKRustRatStairs
var refuge_path: Array[Vector3]=[]
var refuge_point:=Vector3.ZERO
var refuge_id: String=""
var refuge_is_passage:=false
var hiding:=false
var hide_time:=0.0
var hide_cooldown:=0.0
var route_clock:=0.0
var shortcut_clock:=0.0
var gait_elapsed:=0.0
# 0 = original rig, 1 = articulated lite, 2 = shared baked lite.
var visual_lod:=0
var adaptive_visuals:=false
var visual_figure:Node3D
var lod_clock:=0.0
static var lod_frame:=-1
static var lod_swaps:=0
const LOD_SWAPS_PER_TICK:=5
var rng := RandomNumberGenerator.new()
const Vertical=preload("res://scripts/rat_vertical.gd")
var vertical:Vertical
var ground_probe_clock:=0.0
const Escape=preload("res://scripts/rat_escape.gd")
var escape:Escape
var explore:RKRustRatExplore

func setup(id: String, stage: RKHouse, target: Node3D, factor: float, adaptive:bool=false) -> void:
	species = id
	data = RKRules.SPECIES[id]
	hp = data.hp
	house = stage
	basement_level=basement_level or position.y<-1.60
	visual_floor_layer=2 if basement_level else 1
	player = target
	vertical=Vertical.new(self)
	stairs=RKRustRatStairs.new()
	stairs.bind_owner(self)
	speed_factor = factor
	rng.randomize()
	escape=Escape.new(self)
	explore=RKRustRatExplore.new()
	explore.bind_owner(self,RKHouseLayout.ROOMS,RKHouseLayout.GOALS,Profile.performance_mode)
	vertical.cooldown=rng.randf_range(2.0,4.0)
	ground_probe_clock=rng.randf_range(0,.4)
	shortcut_clock=rng.randf_range(0,.12)
	phase = rng.randf_range(0,TAU)
	direction = Vector3(sin(phase),0,cos(phase))
	collision_layer = 4
	collision_mask = 1
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var size: float = data.size
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.55,0.43,0.82)*size
	col.position.y = 0.24*size
	col.shape = shape
	add_child(col)
	model = Node3D.new()
	model.scale = Vector3.ONE * size
	add_child(model)
	adaptive_visuals=adaptive
	lod_clock=rng.randf_range(.04,.24)
	var initial:=1 if Profile.quality==0 else 0
	if adaptive_visuals and Profile.performance_mode and is_instance_valid(player):
		initial=desired_visual_lod(initial)
	set_visual_lod(initial)

func desired_visual_lod(previous:int)->int:
	var minimum:=1 if Profile.quality==0 else 0
	if not adaptive_visuals or not Profile.performance_mode:return minimum
	var offset:=player.global_position-global_position
	var distance_sq:=offset.length_squared()
	# Hysteresis avoids repeated allocations at a distance boundary.
	# Across storeys a distant rodent stays visible with the same silhouette.
	var other_floor:=absf(offset.y)>2.2
	if distance_sq>(81.0 if previous==2 else 121.0) or (other_floor and distance_sq>36.0):
		return 2
	if minimum==1:return 1
	if distance_sq>(20.25 if previous!=0 else 36.0) or other_floor:return 1
	return 0

func set_visual_lod(level:int)->void:
	if is_instance_valid(visual_figure):
		model.remove_child(visual_figure)
		visual_figure.free()
	legs.clear()
	head=null
	tail_base=null
	tail_tip=null
	visual_lod=level
	visual_figure=RKVisuals.rat_distant_model(species) if level==2 else RKVisuals.rat_model(species,level==1)
	model.add_child(visual_figure)
	if level!=2:
		for leg_name in ["LegFrontL","LegRearL","LegFrontR","LegRearR"]:
			var leg:=visual_figure.find_child(leg_name,true,false) as Node3D
			if leg!=null:legs.append(leg)
		tail_base=visual_figure.find_child("TailBase",true,false) as Node3D
		tail_tip=visual_figure.find_child("TailTip",true,false) as Node3D
		head=visual_figure.find_child("RatHead",true,false) as Node3D
	for mesh in visual_figure.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.layers=visual_floor_layer

func sync_visual_floor(value:int)->void:
	if visual_floor_layer==value:return
	visual_floor_layer=value
	for view in model.find_children("*","VisualInstance3D",true,false):view.layers=value
	if is_instance_valid(status_badge):status_badge.layers=value

func refresh_visual_lod(delta:float)->void:
	if not adaptive_visuals:return
	lod_clock-=delta
	if lod_clock>0:return
	lod_clock=.18+float(get_instance_id()%11)*.011
	var desired:=desired_visual_lod(visual_lod)
	if desired==visual_lod:return
	var frame:=Engine.get_physics_frames()
	if lod_frame!=frame:
		lod_frame=frame
		lod_swaps=0
	if lod_swaps>=LOD_SWAPS_PER_TICK:
		lod_clock=.035+float(get_instance_id()%7)*.01
		return
	lod_swaps+=1
	set_visual_lod(desired)

func _physics_process(delta: float) -> void:
	if dead or not is_instance_valid(player):
		return
	advance_arcade_status(delta)
	if dead:return
	refresh_visual_lod(delta)
	model.rotation.z=move_toward(model.rotation.z,0.0,delta*2.5)
	recalc -= delta
	bite_timer -= delta
	lure_time = maxf(0.0, lure_time - delta)
	hide_cooldown=maxf(0.0,hide_cooldown-delta)
	route_clock=maxf(0.0,route_clock-delta)
	shortcut_clock-=delta
	escape.tick(delta)
	# While committed to the physical ramp the ordinary floor lock, jumps
	# and route shortcuts must not compete with its supported locomotion.
	if stairs!=null and stairs.tick(delta):return
	var flat_threat:=Vector2(player.global_position.x-global_position.x,player.global_position.z-global_position.z).length()
	var visible_level:=absf(player.global_position.y-global_position.y)<1.5
	if vertical!=null and vertical.tick(delta,player.global_position,flat_threat if visible_level else INF,held_time>0):
		if held_time>0:held_time=maxf(0,held_time-delta)
		return
	if held_time > 0.0:
		# Stuck or stunned: cannot move or bite, only struggles.
		held_time -= delta
		velocity = Vector3.ZERO
		phase += delta * 18.0
		model.rotation.z = sin(phase) * 0.07
		if held_time <= 0.0:
			model.rotation.z = 0.0
		return
	var toward := player.global_position - global_position
	toward.y = 0
	var nearby_level:=absf(player.global_position.y-global_position.y)<1.25
	var distance := toward.length() if nearby_level else INF
	# A stationary/turning rat must not stay embedded in a narrow furniture
	# leg. Stagger inexpensive physical recovery checks, independent of
	# navigation grid tolerance and with no change to its hitbox or scale.
	ground_probe_clock-=delta
	if ground_probe_clock<=0:
		ground_probe_clock=.35+rng.randf_range(0,.20)
		if test_move(global_transform,Vector3.ZERO,null,.001,true):
			move_and_collide(Vector3.ZERO,false,.001,true)
			if hiding:leave_refuge(.9)
			recalc=0.0
	if hiding:
		hide_time-=delta
		if hide_time<=0 or lure_time>0 or (distance>9.0 and not escape.awake()) or (escape.managed_route and distance<.95 and escape.visible_threat):
			leave_refuge()
		else:
			# Remain physical, visible to a crouching player and vulnerable.
			velocity=Vector3.ZERO
			phase+=delta*2
			if is_instance_valid(head):head.rotation.x=sin(phase)*0.025
			return
	if explore!=null:
		explore.tick(delta,Profile.performance_mode)
	if escape.route_unsafe():
		leave_refuge(.12)
		route_clock=0.0
	if vertical!=null and vertical.cooldown<=0 and not hiding and lure_time<=0 and distance<5.2 and escape.awake() and route_clock<=0 and refuge_path.is_empty():
		# Nearby cover remains useful; climb when a nearby furniture escape
		# presents itself rather than always seeking a ground hideout.
		vertical.cooldown=2.0+rng.randf_range(0,1.2)
		if rng.randf()<.62:
			if vertical.reserve_plan():
				if vertical.choose(player.global_position):return
			else:vertical.cooldown=.12+rng.randf_range(0,.08)
	if data.damage==0 and lure_time<=0 and escape.awake() and hide_cooldown<=0 and route_clock<=0 and refuge_path.is_empty():
		if escape.reserve_route():
			route_clock=.85+rng.randf_range(0.0,.55)
			escape.choose_route()
		else:route_clock=.07+rng.randf_range(0,.07)
	if data.damage>0 and lure_time<=0 and escape.awake() and escape.separation(global_position,escape.predicted_threat())<12.0 and (not escape.visible_threat or escape.cross_floor_threat()) and route_clock<=0 and refuge_path.is_empty():
		if escape.reserve_route():
			route_clock=1.1+rng.randf_range(0,.6)
			escape.choose_hunt()
		else:route_clock=.09
	if lure_time>0 and not refuge_path.is_empty():leave_refuge()
	var following:=not refuge_path.is_empty()
	if following:
		while not refuge_path.is_empty():
			var tolerance:=.045 if is_passage_alignment() or stairs.is_alignment() else .22
			if global_position.distance_to(refuge_path[0])>=tolerance:break
			refuge_path.pop_front()
		if refuge_path.is_empty():
			if (explore!=null and explore.active_route) or refuge_is_passage or (escape.managed_route and escape.escape_kind in ["run","hunt","stairs"]):
				leave_refuge(.2)
			elif global_position.distance_to(refuge_point)<0.38:
				hiding=true
				hide_time=rng.randf_range(2.0,4.2) if not escape.managed_route else rng.randf_range(2.2,4.8)
				velocity=Vector3.ZERO
				return
			else:
				leave_refuge()
			following=false
		else:
			if stairs.begin_if_needed():
				stairs.tick(delta)
				return
			# Use at most three line-of-sight points to remove grid jitter.
			if not Profile.performance_mode or shortcut_clock<=0.0:
				shortcut_clock=.07 if flat_threat<5.0 and visible_level else .17
				for i in 3:
					if refuge_path.size()<2 or is_passage_alignment() or stairs.is_alignment() or not refuge_segment_clear(global_position,refuge_path[1]):break
					refuge_path.pop_front()
			direction=(refuge_path[0]-global_position).normalized()
			direction.y=0
	if not following and recalc <= 0.0:
		recalc = rng.randf_range(0.20,0.50)
		var desired := direction.rotated(Vector3.UP,rng.randf_range(-0.85,0.85))
		if escape.frantic():
			var away:=global_position-escape.predicted_threat();away.y=0
			if away.length()>.01:desired=away.normalized().rotated(Vector3.UP,rng.randf_range(-.25,.25))
		elif escape.awake():
			var remembered:=escape.predicted_threat()-global_position
			remembered.y=0.0
			if remembered.length()>.05:
				desired=remembered.normalized() if data.damage>0 else -remembered.normalized()
				desired=desired.rotated(Vector3.UP,rng.randf_range(-.25,.25))
		# Bait attracts rats unless the exterminator is close enough to matter.
		if lure_time > 0.0 and distance > 3.0:
			var to_bait := lure_point - global_position
			to_bait.y = 0
			if to_bait.length() > 0.05:
				desired = to_bait.normalized()
		var viable := false
		if escape.frantic() and (lure_time<=0 or distance<=3.0):
			direction=escape.local_direction(desired)
			viable=true
		for offset in [0.0,0.7,-0.7,1.5,-1.5,2.3,-2.3,PI]:
			if viable:break
			var candidate := desired.rotated(Vector3.UP,offset)
			if house.rat_clear_at(global_position+candidate*0.85,float(data.size)):
				if explore!=null and explore.calm():
					var bend:=direction.lerp(candidate,.58).normalized()
					direction=bend if bend.length_squared()>.1 and house.rat_clear_at(global_position+bend*.60,float(data.size)) else candidate
				else:direction=candidate
				viable = true
				break
		if not viable:
			direction = -direction
	var pace: float = data.speed * speed_factor * (escape.pace_multiplier() if lure_time<=0 and not is_passage_alignment() else 1.0)
	# Calm exploration is slower, smooth, and may pause. Explicit scripted
	# demonstration paths and tactical paths preserve their previous speed.
	if explore!=null and explore.calm() and not escape.managed_route and (not following or explore.active_route):
		pace=explore.pace(delta,pace)
		if explore.pause>0.0:pace=0.0
	if following and not refuge_path.is_empty():
		pace=minf(pace,global_position.distance_to(refuge_path[0])/maxf(delta,.0001))
	if data.damage > 0 and distance < 0.8 * float(data.size) and can_bite_player():
		pace = 0.0
		if bite_timer <= 0.0:
			bite_timer = 1.0
			bite.emit(data.damage)
	# Keep physical box aligned with narrow passages. Normal random motion
	# retains the existing smoothing; deliberate routes face their next waypoint.
	if following:
		var exact_heading:=atan2(-direction.x,-direction.z)
		if explore==null or not explore.active_route or refuge_is_passage or is_passage_alignment() or stairs.is_alignment():
			rotation.y=exact_heading
		else:
			# Smooth the visible turning on a normal walk, but never compromise
			# the exact arch alignment or rotate into a physical obstruction.
			var eased:=lerp_angle(rotation.y,exact_heading,minf(1.0,delta*9.0))
			if not test_move(Transform3D(Basis(Vector3.UP,eased),global_position),Vector3.ZERO,null,.001,true):
				rotation.y=eased
	velocity = direction * pace
	# Preserve separate floors, even when upper rats approach the open stairwell.
	var next:=global_position+velocity*delta
	if is_instance_valid(house.basement):
		if basement_level and not house.basement.clear_at(next,float(data.size)*.35,true,.455*float(data.size)):
			velocity=Vector3.ZERO;recalc=0.0;direction=-direction
		elif not basement_level and house.basement.is_stair(next,float(data.size)*.35):
			velocity=Vector3.ZERO;recalc=0.0;direction=-direction
	move_and_slide()
	if get_slide_collision_count() > 0:
		recalc = 0.0
		if following:
			# A moving door can invalidate the cached target. Retry without teleport.
			leave_refuge(0.32 if escape.managed_route else 0.7)
		direction = direction.rotated(Vector3.UP,1.5)
	position.y = RKBasement.FLOOR_Y if basement_level else 0.0
	var turned:=lerp_angle(rotation.y,atan2(-direction.x,-direction.z),minf(1.0,delta*(6.0 if explore!=null and explore.calm() else 10.0)))
	if absf(angle_difference(rotation.y,turned))>.025:
		var proposed:=Transform3D(Basis(Vector3.UP,turned),global_position)
		if not test_move(proposed,Vector3.ZERO,null,.001,true):rotation.y=turned
	else:rotation.y=turned
	if escape.movement_probe(delta):leave_refuge(.12)
	# Physical movement, reactions and collisions still run every tick.
	# Distant joint animation uses fewer transform writes and real elapsed time.
	gait_elapsed+=delta
	var gait_interval:=.05
	if adaptive_visuals and Profile.performance_mode:
		gait_interval=.13 if visual_lod==2 or not visible_level else (.05 if visual_lod==1 else 0.0)
		if model!=null and player is RKPlayer and is_instance_valid(player.camera) and flat_threat>3.0:
			if player.camera.is_position_behind(global_position):gait_interval=maxf(gait_interval,.15)
	if not Profile.performance_mode or gait_elapsed>=gait_interval or (not adaptive_visuals and visible_level and flat_threat<8.0):
		animate_gait(gait_elapsed,pace)
		gait_elapsed=0.0

func animate_gait(delta:float,pace:float)->void:
	if explore!=null and explore.pause>0.0 and not escape.awake():
		phase+=delta*3.0
		for leg in legs:
			leg.rotation.x=lerpf(leg.rotation.x,0.0,minf(1.0,delta*14))
		if is_instance_valid(head):
			head.rotation.x=sin(phase*2.3)*.065
			head.rotation.y=sin(phase*.8+explore.pause_phase)*.14
		if is_instance_valid(tail_base):tail_base.rotation.y=sin(phase*.72)*.12
		model.position.y=move_toward(model.position.y,0.0,delta*.15)
		return
	if is_instance_valid(head):head.rotation.y=move_toward(head.rotation.y,0.0,delta*3)
	phase += delta * maxf(pace, 0.2) * 7.5
	var amplitude := minf(pace / 2.0, 1.0)
	for i in legs.size():
		var offset := 0.0 if i == 0 or i == 3 else PI
		legs[i].rotation.x = lerpf(legs[i].rotation.x, sin(phase+offset)*0.45*amplitude, minf(1.0,delta*14))
	if is_instance_valid(tail_base):
		tail_base.rotation.y = sin(phase*0.56)*0.20
	if is_instance_valid(tail_tip):
		tail_tip.rotation.y = sin(phase*0.56-0.65)*0.26
	if is_instance_valid(head):
		head.rotation.x = sin(phase*2.0)*0.035*amplitude
	model.position.y = absf(sin(phase))*0.018*amplitude

func is_passage_alignment()->bool:
	return not basement_level and refuge_path.size()>=2 and house.rat_navigation.passage_alignment(refuge_path[0],refuge_path[1])

func refuge_segment_clear(a:Vector3,b:Vector3)->bool:
	if absf(a.y-b.y)>.40:return false
	if basement_level and is_instance_valid(house.basement):
		return house.basement.segment_clear(a,b,float(data.size))
	return house.rat_navigation.segment_clear(a,b,float(data.size))

func can_bite_player()->bool:
	if absf(global_position.y-player.global_position.y)>.65:return false
	var query:=PhysicsRayQueryParameters3D.create(global_position+Vector3(0,.22,0),player.global_position+Vector3(0,.25,0),1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func seek_refuge() -> bool:
	if dead or data.damage>0 or not is_instance_valid(house) or house.rat_navigation==null:return false
	var chosen:Dictionary=house.basement.choose_refuge(global_position,player.global_position,float(data.size)) if basement_level and is_instance_valid(house.basement) else house.rat_navigation.choose_refuge(global_position,player.global_position,float(data.size))
	if chosen.is_empty():return false
	refuge_id=chosen.id
	refuge_point=chosen.point
	refuge_is_passage=bool(chosen.passage)
	refuge_path.assign(chosen.path)
	hiding=false
	return not refuge_path.is_empty()

func leave_refuge(cooldown: float=3.2) -> void:
	if explore!=null:explore.finish()
	leave_refuge_after_explore(cooldown)

# Native exploration has already finished its own state before calling this.
func leave_refuge_after_explore(cooldown:float)->void:
	if escape!=null:escape.record_goal()
	hiding=false
	hide_time=0.0
	refuge_path.clear()
	refuge_id=""
	refuge_is_passage=false
	hide_cooldown=cooldown
	recalc=0.0

func hold(seconds: float) -> void:
	if not dead:
		held_time = maxf(held_time, seconds)

func lure(point: Vector3, seconds: float) -> void:
	if absf(point.y-global_position.y)>.85:return
	lure_point = point
	lure_time = seconds

func hit(amount: int, source:String="generic", point:Vector3=Vector3.INF, impulse:Vector3=Vector3.ZERO) -> void:
	if dead:
		return
	var center:=global_position+Vector3.UP*.23*float(data.size)
	last_impact={"source":source,"point":point if point.is_finite() else center,
		"direction":impulse.normalized() if impulse.is_finite() and impulse.length_squared()>.0001 else -global_basis.z}
	hp -= amount
	if hiding or not refuge_path.is_empty():leave_refuge(.12)
	if escape!=null:escape.alert_from_hit()
	if hp <= 0:
		if visual_lod==2:set_visual_lod(1)
		if stairs!=null and stairs.active:
			# Keep the actual sloped support and choose the nearest storey
			# only for the subsequent respawn bookkeeping, never relocate.
			basement_level=global_position.y<-1.60
		dead = true
		arcade_statuses.clear()
		if is_instance_valid(status_badge):
			status_badge.hide()
			status_badge.queue_free()
			status_badge=null
		if vertical!=null:global_position=vertical.corpse_support()
		set_physics_process(false)
		velocity=Vector3.ZERO
		set_deferred("collision_layer",0)
		set_deferred("collision_mask",0)
		remove_from_group("rats")
		eliminated.emit(self)
		if not retained:
			hide()
			queue_free()
	else:
		model.rotation.z=clampf(global_basis.x.dot(last_impact.direction)*.32,-.32,.32)
		if is_instance_valid(impact_fx):impact_fx.live_impact(self,last_impact)
		recalc = 0.0
