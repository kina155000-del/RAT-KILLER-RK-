extends CharacterBody3D
# Separate visible cleanup worker. It packages already-defeated rodents only.
const Navigation=preload("res://scripts/logistics_navigation.gd")
const Art=preload("res://scripts/robot_art.gd")
var cleanup:Node3D
var stage:RKHouse
var vehicle:RKExtractionVehicle
var navigation:Navigation
var tier:=1
var spec:Dictionary
var active_bag:=0
var pending_bag:=0
var dropped_bags:=0
var collected_rods:=0
var body_art:Node3D
var cargo_art:Node3D
var chassis:Node3D
var wheels:Array[Node3D]=[]
var arm:Node3D
var head:Node3D
var lamp:MeshInstance3D
var path:PackedVector3Array=[]
var path_index:=0
var target_id:=0
var clock:=0.0
var action_delay:=0.0
var decision_delay:=0.0
var idle_since:=0.0
var blocked_time:=0.0
var retry:Dictionary={}
var floor_layer:=1
var gesture:=0.0
var gesture_pick:=true
var idle_start:float=-1.0
var park_retry:=0.0
var parked_count:=0
const PARKING_TARGET:=-2
const PARKED_TARGET:=-3

func has_work()->bool:
	if active_bag!=0 or pending_bag!=0:return true
	for rec in cleanup.records.values():
		if rec.state=="floor":return true
	return false

func idle_parking()->void:
	if has_work():
		idle_start=-1.0
		return
	if idle_start<0.0:idle_start=clock
	if clock-idle_start<1.4 or clock<park_retry:return
	if not navigation.prepared:
		navigation.prepare_step(128)
		return
	var route:=navigation.parking_route(global_position,vehicle,"collector")
	if route.is_empty():
		park_retry=clock+1.1
		return
	path=route;path_index=0;target_id=PARKING_TARGET;blocked_time=0.0


func setup(manager:Node3D,house:RKHouse,truck:RKExtractionVehicle,level:int,shared:Navigation)->void:
	cleanup=manager
	stage=house
	vehicle=truck
	tier=clampi(level,1,3)
	spec=RKRules.COLLECTORS[tier]
	navigation=shared
	navigation.configure_parking(vehicle)
	name="CollectorRobot"
	collision_layer=2
	collision_mask=1
	floor_snap_length=.32
	floor_max_angle=deg_to_rad(55)
	var capsule:=CapsuleShape3D.new()
	capsule.radius=.22
	capsule.height=1.20
	var shape:=CollisionShape3D.new()
	shape.shape=capsule
	shape.position.y=capsule.height*.5+.025
	add_child(shape)
	global_position=vehicle.load_position()+Vector3(.65,.12,-.55)
	body_art=Node3D.new()
	add_child(body_art)
	var model:=Art.collector(body_art)
	chassis=model.chassis
	wheels.assign(model.wheels)
	arm=model.arm
	head=model.head
	lamp=model.lamp
	refresh_bag()

func refresh_bag()->void:
	if is_instance_valid(cargo_art):cargo_art.queue_free()
	cargo_art=null
	if active_bag==0 or not cleanup.bags.has(active_bag):return
	cargo_art=cleanup.bag_mesh(body_art)
	cargo_art.position=Vector3(0,.68,.19)
	var fraction:=float(cleanup.bags[active_bag].units)/float(cleanup.capacity)
	cargo_art.scale=Vector3.ONE*lerpf(.40,.72,fraction)
	for view in cargo_art.find_children("*","VisualInstance3D",true,false):view.layers=floor_layer

func remaining()->int:
	return cleanup.capacity-int(cleanup.bags[active_bag].units) if active_bag!=0 and cleanup.bags.has(active_bag) else cleanup.capacity

func collect_nearby()->bool:
	if action_delay>0.0 or remaining()==0 or pending_bag!=0:return false
	var nearest:=0
	var dist:=1000.0
	for id in cleanup.records:
		var rec:Dictionary=cleanup.records[id]
		if rec.state!="floor" or int(rec.volume)>remaining():continue
		var distance:=global_position.distance_to(rec.position)
		if distance<dist and cleanup.collector_reachable(id,self):
			nearest=id
			dist=distance
	if nearest==0:return false
	var bag_id:int=cleanup.collector_pickup(nearest,self)
	if bag_id==0:return false
	active_bag=bag_id
	collected_rods+=1
	target_id=0
	path.clear()
	idle_since=clock
	idle_start=-1.0
	action_delay=float(spec.delay)
	gesture=.32
	gesture_pick=true
	refresh_bag()
	return true

func toss_working_bag()->bool:
	if active_bag==0 or action_delay>0.0:return false
	if not cleanup.collector_throw(active_bag,self):return false
	pending_bag=active_bag
	active_bag=0
	action_delay=.34
	gesture=.32
	gesture_pick=false
	refresh_bag()
	return true

func choose_work()->void:
	if action_delay>0.0 or pending_bag!=0:return
	if has_work():idle_start=-1.0
	if remaining()==0:
		if not toss_working_bag():
			plan_drop_area()
			decision_delay=.4
		return
	var targets:Array[Dictionary]=[]
	for id in cleanup.records:
		var rec:Dictionary=cleanup.records[id]
		if rec.state!="floor" or int(rec.volume)>remaining() or float(retry.get(id,0))>clock:continue
		targets.append({"id":id,"point":rec.position,"distance":global_position.distance_to(rec.position)})
	# Both robots use a single lazy graph, prepared incrementally.
	if not targets.is_empty() and not navigation.prepared:
		navigation.prepare_step(64)
		return
	targets.sort_custom(func(a:Dictionary,b:Dictionary):return a.distance<b.distance)
	for item in targets.slice(0,5):
		var next_path:=navigation.route(global_position,item.point,false)
		if next_path.is_empty():
			retry[item.id]=clock+8.0
			continue
		path=next_path
		path_index=0
		target_id=item.id
		blocked_time=0.0
		return
	# A final partially filled bag is useful to the logistics worker as well.
	if active_bag!=0 and clock-idle_since>.75 and not toss_working_bag():plan_drop_area()
	if active_bag==0 and pending_bag==0:
		var exit_route:=navigation.idle_stair_exit(self)
		if not exit_route.is_empty():
			path=exit_route;path_index=0;target_id=-1;blocked_time=0.0
		else:idle_parking()
	decision_delay=.4

func plan_drop_area()->void:
	if not navigation.prepared:
		navigation.prepare_step(64)
		return
	# Tight furniture corners can leave no clear landing area. Walk to a
	# nearby navigable tile with an adjacent real open patch, rather than
	# discarding or indefinitely holding a full manifest.
	for candidate in navigation._nearby(global_position,2.8,.55).slice(0,24):
		var point:Vector3=candidate.point
		if global_position.distance_to(point)<.65:continue
		var has_room:=false
		for offset:Vector3 in [Vector3(.8,0,0),Vector3(-.8,0,0),Vector3(0,0,.8),Vector3(0,0,-.8)]:
			var ground:=stage.ground_support(point+offset,point.y,point)
			if cleanup.collector_drop_safe(ground,active_bag):has_room=true;break
		if not has_room:continue
		var route:=navigation.route(global_position,point,true)
		if route.is_empty():continue
		path=route
		path_index=0
		target_id=-1
		blocked_time=0.0
		return

func open_door(next:Vector3)->bool:
	if global_position.y<-.45:return false
	for door:RKDoor in stage.doors.values():
		var center:=door.global_position+Basis(Vector3.UP,door.closed_y)*Vector3(door.leaf_width*.5,0,0)
		if global_position.distance_to(center)<2.65 and next.distance_to(center)<2.65:
			door.target_open=true
			if absf(door.angle-door.swing)>.09:return true
	return false

func animate(delta:float,moving:bool)->void:
	if moving:
		for wheel in wheels:wheel.rotation.x=wrapf(wheel.rotation.x-float(spec.speed)*delta/.135,-PI,PI)
	chassis.position.y=sin(clock*18.0)*.003 if moving else 0.0
	gesture=maxf(0,gesture-delta)
	var bend:=sin(gesture/.32*PI) if gesture>0 else 0.0
	arm.rotation.x=lerpf(arm.rotation.x,-.70*bend if gesture_pick else .80*bend,minf(delta*17.0,1.0))
	head.rotation.y=sin(clock*2.4)*.12 if target_id==0 else 0.0
	lamp.visible=gesture>0.0 or fmod(clock,1.2)<.8
	navigation.align_robot_art(self,body_art,delta)
	var layer:=navigation.visual_layer(global_position)
	if layer!=floor_layer:
		floor_layer=layer
		for view in body_art.find_children("*","VisualInstance3D",true,false):view.layers=layer

func _physics_process(delta:float)->void:
	if not is_instance_valid(vehicle) or vehicle.state!="parked":
		if navigation!=null:navigation.release_stair(self)
		return
	clock+=delta
	action_delay=maxf(0.0,action_delay-delta)
	decision_delay=maxf(0.0,decision_delay-delta)
	velocity=Vector3(0,-3 if not is_on_floor() else -.1,0)
	if target_id>0 and (not cleanup.records.has(target_id) or cleanup.records[target_id].state!="floor"):
		target_id=0
		path.clear()
	if target_id in [PARKING_TARGET,PARKED_TARGET] and decision_delay<=0.0:
		decision_delay=.28
		if has_work():
			target_id=0;path.clear();decision_delay=0;idle_start=-1.0
	var collected:=collect_nearby()
	if not collected and target_id==0 and decision_delay<=0.0:choose_work()
	var stair_waiting:=navigation.stair_wait(self,path,path_index)
	if not collected and not stair_waiting:
		if path_index<path.size() and target_id!=0:
			var next:=path[path_index]
			var offset:=next-global_position
			var flat:=Vector3(offset.x,0,offset.z)
			if flat.length()<.10 and absf(offset.y)<.55:
				path_index+=1
				blocked_time=0.0
			else:
				var waiting:=open_door(next)
				var walk:=flat.normalized()*minf(float(spec.speed),flat.length()/maxf(delta,.001))
				if not waiting:velocity.x=walk.x;velocity.z=walk.z
				else:blocked_time+=delta*.45
				navigation.face_step(self,next,delta)
		elif target_id==PARKING_TARGET:
			target_id=PARKED_TARGET;path.clear();parked_count+=1;decision_delay=.28
		elif target_id!=0 and target_id!=PARKED_TARGET:
			if target_id>0:retry[target_id]=clock+6.0
			target_id=0
			path.clear()
			decision_delay=.2
	var before:=global_position
	var following:=path_index<path.size() and target_id!=0
	var trying:=not stair_waiting and (Vector2(velocity.x,velocity.z).length()>.08 or (following and absf(path[path_index].y-global_position.y)>=.55))
	var progress_before:=global_position.distance_to(path[path_index]) if following else 0.0
	move_and_slide()
	var moving:=Vector2(global_position.x-before.x,global_position.z-before.z).length()>.002
	if stair_waiting:blocked_time=0.0
	elif trying and (not moving or (following and progress_before-global_position.distance_to(path[path_index])<.002)):blocked_time+=delta
	elif moving:blocked_time=maxf(0,blocked_time-delta*2)
	if blocked_time>2.6:
		var failed_next:=path[path_index] if path_index<path.size() else Vector3.INF
		var retreat:=navigation.retreat_stair(self,failed_next)
		if target_id>0:retry[target_id]=clock+6.0
		if not retreat.is_empty():
			path=retreat;path_index=0;target_id=-1
		else:
			if target_id==PARKING_TARGET:park_retry=clock+1.1
			target_id=0
			path.clear()
			decision_delay=.7
		blocked_time=0.0
	animate(delta,moving)
