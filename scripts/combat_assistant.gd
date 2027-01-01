class_name RKCombatAssistant
extends CharacterBody3D
## A single visible combat employee, independent of the transport employee.
## Decisions are bounded, navigation uses real walkable supports, rewards come
## exclusively from the same roder death/collection ledger as player attacks.
const Art=preload("res://scripts/robot_art.gd")
const Navigation=preload("res://scripts/logistics_navigation.gd")
var game:Node
var stage:RKHouse
var navigation:Navigation
var tier:=1
var slot:=0
var spec:Dictionary
var target:RKRat
var path:PackedVector3Array=[]
var waypoint:=0
var think_clock:=0.0
var attack_clock:=0.0
var plan_clock:=0.0
var blocked:=0.0
var phase:=0.0
var swing:=0.0
var kills:=0
var attacks:=0
var stopped:=false
var art:Node3D
var tool:Node3D
var wheels:Array[Node3D]=[]
var chassis:Node3D
var turret:Node3D
var muzzle:Node3D
var pulse_color:=Color(.30,.92,.85)
var pulse_count:=0
var floor_layer:=1
var retry:Dictionary={}
var idle_start:float=-1.0
var park_retry:=0.0
var parking:=false
var parked:=false
var parked_count:=0
var clearing_lane:=false
var rotate_home:=false
var rotation_kills:=0

func cancel_parking()->void:
	if parking or parked:
		parking=false;parked=false;path.clear();waypoint=0
		plan_clock=0
	idle_start=-1.0

func idle_parking()->void:
	if parking or parked:return
	if idle_start<0.0:idle_start=phase
	if phase-idle_start<1.4 or phase<park_retry:return
	if not navigation.prepared:
		navigation.prepare_step(128)
		return
	var route:=navigation.parking_route(global_position,game.vehicle,"combat",slot)
	if route.is_empty():
		park_retry=phase+1.1
		return
	path=route;waypoint=0;parking=true;parked=false;blocked=0

func finish_parking()->void:
	if parking and waypoint>=path.size():
		parking=false;parked=true;path.clear();waypoint=0;parked_count+=1;rotate_home=false

func setup(owner:Node,level:int,position_slot:int=0)->void:
	game=owner;stage=game.stage
	tier=clampi(level,1,3)
	slot=clampi(position_slot,0,2)
	spec=RKRules.COMBAT_ASSISTANTS[tier]
	name="CombatAssistant" if slot==0 else "CombatAssistant"+str(slot+1)
	collision_layer=2;collision_mask=1
	floor_snap_length=.32;floor_max_angle=deg_to_rad(55)
	var shape:=CollisionShape3D.new()
	var capsule:=CapsuleShape3D.new()
	capsule.radius=.22;capsule.height=1.43
	shape.shape=capsule;shape.position.y=.74
	add_child(shape)
	global_position=game.vehicle.helper_spawn_position("combat",slot)
	# Reuse the transport employee's lazily generated graph, when present.
	navigation=game.cleanup.shared_navigation()
	navigation.configure_parking(game.vehicle)
	navigation.register_worker(self,slot,"combat")
	make_model()

func make_model()->void:
	art=Node3D.new();art.name="FighterArt";add_child(art)
	var model:=Art.combat(art,tier)
	wheels.assign(model.wheels)
	chassis=model.chassis
	turret=model.turret
	tool=model.emitter
	muzzle=model.muzzle
	pulse_color=model.color

func point_emitter(point:Vector3)->void:
	var local:=art.to_local(point)
	turret.rotation.y=atan2(-local.x,-local.z)
	var aim:=turret.to_local(point)
	var horizontal:=Vector2(aim.x,aim.z).length()
	tool.rotation.x=clampf(atan2(aim.y,horizontal),-.30,.30)

func show_arcade_pulse(point:Vector3)->void:
	# Purely cosmetic stylized orb, separate from existing game-only attack
	# accounting. No physical projectile mechanics or extra damage.
	point_emitter(point)
	var pulse:=Node3D.new()
	pulse.name="RKCombatPulse"
	pulse.set_meta("rk_virtual_only",true)
	game.world.add_child(pulse)
	pulse.global_position=muzzle.global_position
	RKVisuals.shape(pulse,"sphere",Vector3.ZERO,Vector3.ONE*.14,pulse_color,Vector3.ZERO,2.0)
	RKVisuals.shape(pulse,"sphere",Vector3.ZERO,Vector3.ONE*.085,Color.WHITE,Vector3.ZERO,2.6)
	for view in pulse.find_children("*","VisualInstance3D",true,false):view.layers=floor_layer
	pulse_count+=1
	var tween:=pulse.create_tween()
	tween.tween_property(pulse,"global_position",point,.13)
	tween.tween_property(pulse,"scale",Vector3.ONE*.15,.07)
	tween.tween_callback(pulse.queue_free)

func cease()->void:
	stopped=true;target=null;velocity=Vector3.ZERO
	if is_instance_valid(game.cleanup):game.cleanup.clear_claim("combat",self)
	if not parking and not parked:path.clear();waypoint=0

func valid_target(rat:Variant)->bool:
	return is_instance_valid(rat) and rat is RKRat and not rat.dead and rat.get_parent()==game.world

func aim_point(rat:RKRat)->Vector3:
	return rat.global_position+Vector3.UP*.23*float(rat.data.size)

func line_clear(rat:RKRat)->bool:
	if not valid_target(rat) or absf(rat.global_position.y-global_position.y)>1.5:return false
	var eye:=global_position+Vector3.UP*(.68 if tier==3 else .94)
	var q:=PhysicsRayQueryParameters3D.create(eye,aim_point(rat),1,[get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func in_range(rat:Variant)->bool:
	return valid_target(rat) and global_position.distance_to(rat.global_position)<=float(spec.range) and line_clear(rat)

func face(point:Vector3,delta:float)->void:
	var flat:=point-global_position;flat.y=0
	if flat.length_squared()>.002:rotation.y=lerp_angle(rotation.y,atan2(-flat.x,-flat.z),minf(1.0,delta*15))

func attack(rat:RKRat)->bool:
	if stopped or game.state!="playing" or game.cleanup_mode or attack_clock>0.0 or not in_range(rat):return false
	attack_clock=float(spec.interval);swing=.27;attacks+=1
	var point:=aim_point(rat)
	rat.hit(int(spec.damage),String(spec.source),point,(point-global_position).normalized())
	if rat.dead:
		kills+=1
		game.cleanup.clear_claim("combat",self,rat.get_instance_id())
		if navigation.multi_workers and navigation.indoor_owner("combat")==self and kills-rotation_kills>=3:
			rotation_kills=kills
			rotate_home=true;idle_start=phase-2.0;target=null;path.clear();waypoint=0;think_clock=0.0
	elif rat.escape!=null:
		rat.escape.remember(global_position,3.5,.85)
	show_arcade_pulse(point)
	return true

func candidates()->Array[Dictionary]:
	var choices:Array[Dictionary]=[]
	for obj in get_tree().get_nodes_in_group("rats"):
		if not obj is RKRat or not valid_target(obj):continue
		var dist:=global_position.distance_squared_to(obj.global_position)
		choices.append({"rat":obj,"distance":dist})
	choices.sort_custom(func(a:Dictionary,b:Dictionary):return a.distance<b.distance)
	return choices

func choose_target()->void:
	if rotate_home:
		idle_parking()
		return
	var choices:=candidates()
	if navigation.multi_workers:
		choices=choices.filter(func(entry):return navigation.dispatch_available(self,"combat",entry.rat.global_position) and navigation.basement_available(self,entry.rat.global_position))
	if choices.is_empty():
		game.cleanup.clear_claim("combat",self)
		target=null
		if not parking and not parked:
			if idle_start<0.0:path.clear();waypoint=0
			idle_parking()
		return
	cancel_parking()
	for entry in choices:
		if entry.distance>float(spec.range)*float(spec.range):break
		var rat:RKRat=entry.rat
		if in_range(rat) and game.cleanup.claim_work("combat",rat.get_instance_id(),self) and navigation.reserve_dispatch(self,"combat",rat.global_position):
			target=rat;path.clear();waypoint=0;return
	if valid_target(target) and waypoint<path.size() and plan_clock>0:return
	if not navigation.prepared:
		navigation.prepare_step()
		return
	if plan_clock>0:return
	plan_clock=.65
	for entry in choices.slice(0,8):
		var rat:RKRat=entry.rat
		var id:=rat.get_instance_id()
		if float(retry.get(id,0))>phase or not game.cleanup.claim_zone_available("combat",id,self) or not navigation.basement_available(self,rat.global_position):continue
		# A route ends at an actual reachable standing support adjacent to
		# the rat. Doors may be opened, walls and storeys cannot be bypassed.
		var route:=navigation.route(global_position,rat.global_position)
		if not route.is_empty() and game.cleanup.claim_work("combat",id,self) and navigation.reserve_basement(self,rat.global_position) and navigation.reserve_dispatch(self,"combat",rat.global_position):
			target=rat;path=route;waypoint=0;blocked=0;return
		retry[id]=phase+3.5
	game.cleanup.clear_claim("combat",self)
	target=null;path.clear();waypoint=0
	if navigation.multi_workers and navigation.expedition_owner()==self and global_position.y<-1.6:
		path=navigation.retreat_upstairs(self)
		if not path.is_empty():return
	# Relocate with the player when the remaining targets are inaccessible.
	if is_instance_valid(game.player) and global_position.distance_to(game.player.global_position)>3:
		path=navigation.route(global_position,game.player.global_position)
		waypoint=0

func door_wait(next:Vector3)->bool:
	if global_position.y<-.45:return false
	for door:RKDoor in stage.doors.values():
		var center:=door.global_position+Basis(Vector3.UP,door.closed_y)*Vector3(door.leaf_width*.5,0,0)
		if global_position.distance_to(center)<2.4 and next.distance_to(center)<2.4:
			door.target_open=true
			if absf(door.angle-door.swing)>.09:return true
	return false

func update_art(delta:float,moving:bool)->void:
	if moving:
		for wheel in wheels:wheel.rotation.x=wrapf(wheel.rotation.x-float(spec.speed)*delta/.145,-PI,PI)
	if is_instance_valid(chassis):chassis.position.y=sin(phase*18.0)*.003 if moving else 0.0
	if valid_target(target):point_emitter(aim_point(target))
	else:
		turret.rotation.y=lerp_angle(turret.rotation.y,0.0,minf(delta*8.0,1.0))
		tool.rotation.x=lerpf(tool.rotation.x,0.0,minf(delta*8.0,1.0))

	navigation.align_robot_art(self,art,delta)
	var layer:=navigation.visual_layer(global_position)
	if layer!=floor_layer:
		floor_layer=layer
		for view in art.find_children("*","VisualInstance3D",true,false):view.layers=layer

func _physics_process(delta:float)->void:
	if not is_instance_valid(game) or game.state!="playing":
		if navigation!=null:
			navigation.release_stair(self)
			navigation.release_basement(self)
			navigation.release_dispatch(self,"combat")
		velocity=Vector3.ZERO;return
	navigation.maintain_basement(self,path,waypoint)
	navigation.maintain_dispatch(self,"combat",path,waypoint)
	if not is_instance_valid(target):
		game.cleanup.clear_claim("combat",self)
		target=null
	elif not game.cleanup.claim_available("combat",target.get_instance_id(),self):
		target=null;path.clear();waypoint=0;think_clock=0;plan_clock=0
	if stopped or game.cleanup_mode:
		# Combat has ceased; move out of the work area to its own parking
		# position. No damage or new target selection in cleanup.
		phase+=delta
		finish_parking()
		if waypoint>=path.size() and not parked:
			idle_parking()
			if not parking:
				path=navigation.idle_stair_exit(self);waypoint=0
		var waiting:=navigation.stair_wait(self,path,waypoint)
		velocity=Vector3(0,-3 if not is_on_floor() else -.1,0)
		if not waiting and waypoint<path.size():
			var offset:=path[waypoint]-global_position
			var flat:=Vector3(offset.x,0,offset.z)
			if flat.length()<.12 and absf(offset.y)<.55:waypoint+=1
			elif not door_wait(path[waypoint]):
				var step:=flat.normalized()*minf(float(spec.speed),flat.length()/maxf(delta,.001))
				velocity.x=step.x;velocity.z=step.z;navigation.face_step(self,path[waypoint],delta)
		velocity=navigation.peer_motion(self,velocity,delta,waiting)
		var before_exit:=global_position
		move_and_slide()
		if parking and not waiting and Vector2(velocity.x,velocity.z).length()>.05 and global_position.distance_to(before_exit)<.001:blocked+=delta
		else:blocked=maxf(0,blocked-delta*2)
		if blocked>1.6:
			parking=false;path.clear();waypoint=0;blocked=0;park_retry=phase+1.1
		finish_parking()
		update_art(delta,global_position.distance_to(before_exit)>.003)
		return
	phase+=delta
	think_clock-=delta;attack_clock=maxf(0,attack_clock-delta);plan_clock=maxf(0,plan_clock-delta);swing=maxf(0,swing-delta)
	if clearing_lane and not navigation._service_zone(global_position):
		clearing_lane=false;think_clock=0.0
	if think_clock<=0.0 and not clearing_lane:
		think_clock=.16 if navigation.prepared else .04
		choose_target()
	velocity=Vector3(0,-3 if not is_on_floor() else -.1,0)
	finish_parking()
	if waypoint>=path.size() and not valid_target(target) and not parked:
		path=navigation.idle_stair_exit(self);waypoint=0
	var stair_waiting:=navigation.stair_wait(self,path,waypoint)
	var target_reachable:=in_range(target)
	if navigation.multi_workers and target_reachable and navigation._service_zone(global_position):
		if not clearing_lane and not stair_waiting:
			var exit_route:=navigation.idle_stair_exit(self)
			if not exit_route.is_empty():path=exit_route;waypoint=0;clearing_lane=true
		target_reachable=false
	if clearing_lane:target_reachable=false
	if target_reachable:
		face(target.global_position,delta)
		attack(target)
	elif waypoint<path.size() and not stair_waiting:
		var next:=path[waypoint]
		var offset:=next-global_position
		var flat:=Vector3(offset.x,0,offset.z)
		if flat.length()<.12 and absf(offset.y)<.55:
			waypoint+=1;blocked=0
		elif not door_wait(next):
			var step:=flat.normalized()*minf(float(spec.speed),flat.length()/maxf(delta,.001))
			velocity.x=step.x;velocity.z=step.z;navigation.face_step(self,next,delta)
	velocity=navigation.peer_motion(self,velocity,delta,stair_waiting)
	var before:=global_position
	var following:=waypoint<path.size() and not target_reachable
	var trying:=not stair_waiting and (Vector2(velocity.x,velocity.z).length()>.05 or (following and absf(path[waypoint].y-global_position.y)>=.55))
	var progress_before:=global_position.distance_to(path[waypoint]) if following else 0.0
	move_and_slide()
	var moving:=Vector2(global_position.x-before.x,global_position.z-before.z).length()>.002
	if stair_waiting:blocked=0.0
	elif trying and (not moving or (following and progress_before-global_position.distance_to(path[waypoint])<.002)):blocked+=delta
	elif moving:blocked=maxf(0,blocked-delta*2)
	if blocked>1.6:
		var failed_next:=path[waypoint] if waypoint<path.size() else Vector3.INF
		var retreat:=navigation.retreat_stair(self,failed_next)
		if valid_target(target):retry[target.get_instance_id()]=phase+3.0
		game.cleanup.clear_claim("combat",self)
		target=null
		clearing_lane=false
		if parking:parking=false;park_retry=phase+1.1
		path=retreat;waypoint=0;blocked=0;plan_clock=0
		if not retreat.is_empty():think_clock=1.2
	update_art(delta,moving)
