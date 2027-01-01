extends CharacterBody3D
# One visible logistics worker per mission. It cannot attack, collect corpses,
# generate rewards or teleport bags: only the cleanup journal accepts cargo.
const Navigation=preload("res://scripts/logistics_navigation.gd")
var cleanup:Node3D
var stage:RKHouse
var vehicle:RKExtractionVehicle
var navigation:Navigation
var tier:=1
var slot:=0
var spec:Dictionary
var cargo:Array[int]=[]
var completed_trips:=0
var path:PackedVector3Array=[]
var path_index:=0
var target_id:=0
var destination:="idle"
var retry:Dictionary={}
var clock:=0.0
var decide_in:=0.0
var action_delay:=0.0
var blocked_time:=0.0
var walking_phase:=0.0
var body_art:Node3D
var carry_art:Node3D
var rig:Dictionary={}
var floor_layer:=1
var status_lights:Array[MeshInstance3D]=[]
var beacon:Node3D
var wheels:Array[Node3D]=[]
var chassis:Node3D
var idle_start:float=-1.0
var park_retry:=0.0
var parked_count:=0

func has_work()->bool:
	if not cargo.is_empty():return true
	if cleanup.free_for_assistant(self)==0:return false
	for bag in cleanup.bags.values():
		if bag.state=="floor" and navigation.dispatch_available(self,"transport",bag.position) and navigation.basement_available(self,bag.position):return true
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
	var route:=navigation.parking_route(global_position,vehicle,"transport",slot)
	if route.is_empty():
		park_retry=clock+1.1
		return
	path=route;path_index=0;destination="parking";target_id=0;blocked_time=0.0


func setup(manager:Node3D,house:RKHouse,truck:RKExtractionVehicle,level:int,shared:Navigation=null,position_slot:int=0)->void:
	cleanup=manager
	stage=house
	vehicle=truck
	tier=clampi(level,1,3)
	slot=clampi(position_slot,0,2)
	spec=RKRules.ASSISTANTS[tier]
	name="LogisticsAssistant" if slot==0 else "LogisticsAssistant"+str(slot+1)
	collision_layer=2
	collision_mask=1
	floor_snap_length=.32
	floor_max_angle=deg_to_rad(55)
	var capsule:=CapsuleShape3D.new()
	capsule.radius=.22
	capsule.height=1.43
	var shape:=CollisionShape3D.new()
	shape.shape=capsule
	shape.position.y=capsule.height*.5+.025
	add_child(shape)
	# Park beside the gate-side loading position, not in the player's view.
	global_position=vehicle.helper_spawn_position("transport",slot)
	navigation=shared if shared!=null else Navigation.new(stage)
	navigation.configure_parking(vehicle)
	navigation.register_worker(self,slot,"transport")
	build_model()
	refresh_cargo()

func build_model()->void:
	body_art=Node3D.new()
	add_child(body_art)
	if tier<3:
		var model:=RKVisuals.character_scene("res://assets/characters/exterminator.glb").instantiate() as Node3D
		body_art.add_child(model)
		model.scale=Vector3.ONE*.85
		RKVisuals.apply_suit_color(model,"basic" if tier==1 else "reinforced")
		for key in ["ThighL","ThighR","ShinL","ShinR","UpperArmL","UpperArmR"]:
			rig[key]=model.find_child(key,true,false)
		# Visible logistics armband distinguishes the unarmed worker.
		RKVisuals.shape(body_art,"box",Vector3(0,1.23,-.23),Vector3(.18,.12,.035),Color(.18,.88,.76))
	else:
		build_robot()
	for mesh in body_art.find_children("*","MeshInstance3D",true,false):mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# The cargo rover and catalog share exactly the same original detailed model.
func build_robot()->void:
	var model:=preload("res://scripts/robot_art.gd").logistics(body_art)
	chassis=model.chassis
	wheels.assign(model.wheels)
	status_lights.assign(model.status)
	beacon=model.beacon
	var lamp:=SpotLight3D.new()
	lamp.position=Vector3(0,.55,-.56)
	lamp.light_color=Color(.82,.95,1.0)
	lamp.light_energy=1.4
	lamp.spot_range=5.0
	lamp.spot_angle=38.0
	lamp.shadow_enabled=false
	lamp.light_cull_mask=3
	chassis.add_child(lamp)

# Magnetic arm: the robot takes any visible bag within its reach while passing.
func grab_nearby()->void:
	if not spec.has("reach") or action_delay>0.0 or cargo.size()>=mini(int(spec.bags),cleanup.free_for_assistant(self)):return
	for id in cleanup.bags:
		var bag:Dictionary=cleanup.bags[id]
		if bag.state!="floor" or float(retry.get(id,0))>clock or not cleanup.claim_available("transport",id,self):continue
		if cleanup.assistant_pickup(id,self):
			cargo.append(id)
			refresh_cargo()
			action_delay=float(spec.delay)
			if destination in ["bag","parking","parked"]:
				cleanup.clear_claim("transport",self)
				idle_start=-1.0
				destination="idle"
				path.clear()
			return

func refresh_cargo()->void:
	if is_instance_valid(carry_art):carry_art.queue_free()
	carry_art=Node3D.new()
	body_art.add_child(carry_art)
	for i in cargo.size():
		var bag:Node3D=cleanup.bag_mesh(carry_art)
		bag.position=Vector3((-.33 if i%2==0 else .33),.30+float(i/2)*.25,.26+float(i/2)*.10)
		bag.scale=Vector3.ONE*.72
		if tier==3:
			# Two rows of two in the bed and the fifth on top.
			bag.scale=Vector3.ONE*.66
			bag.position=Vector3(0,.81,.18) if i==4 else Vector3(-.13 if i%2==0 else .13,.49,.02+.31*float(i/2))
	for view in carry_art.find_children("*","VisualInstance3D",true,false):view.layers=floor_layer
	for i in status_lights.size():
		var lit:=i<cargo.size()
		status_lights[i].material_override=RKVisuals.material(Color(.20,1.0,.45) if lit else Color(.20,.25,.28),.5,1.5 if lit else 0.0)

func plan(to:Vector3,kind:String,id:int=0)->bool:
	if not navigation.basement_available(self,to) or not navigation.dispatch_available(self,"transport",to):return false
	var route:=navigation.route(global_position,to,kind=="truck")
	if route.is_empty():return false
	if kind=="bag" and not cleanup.claim_work("transport",id,self):return false
	if not navigation.reserve_basement(self,to) or not navigation.reserve_dispatch(self,"transport",to):return false
	if kind!="bag":cleanup.clear_claim("transport",self)
	path=route
	path_index=0
	destination=kind
	target_id=id
	blocked_time=0.0
	return true

func choose_work()->void:
	if action_delay>0.0:return
	if has_work():idle_start=-1.0
	if vehicle.free_bags()==0:
		if not cargo.is_empty():return_cargo()
		var exit_route:=navigation.idle_stair_exit(self)
		if not exit_route.is_empty():
			path=exit_route;path_index=0;destination="stair_exit";blocked_time=0.0
		else:
			destination="idle";path.clear();decide_in=.55
			idle_parking()
		return
	var candidates:Array[Dictionary]=[]
	if cargo.size()<mini(int(spec.bags),cleanup.free_for_assistant(self)):
		for id in cleanup.bags:
			var bag:Dictionary=cleanup.bags[id]
			if bag.state!="floor" or float(retry.get(id,0))>clock or not cleanup.claim_zone_available("transport",id,self) or not navigation.basement_available(self,bag.position) or not navigation.dispatch_available(self,"transport",bag.position):continue
			var distance:=global_position.distance_to(bag.position)
			# Once carrying something, take nearby extra bags rather than
			# endlessly hoarding from far rooms. The robot batches up to five.
			if not cargo.is_empty() and distance>9.0:continue
			candidates.append({"id":id,"position":bag.position,"distance":distance})
		if not candidates.is_empty() and not navigation.prepared:
			navigation.prepare_step()
			return
		candidates.sort_custom(func(a:Dictionary,b:Dictionary):return a.distance<b.distance)
		for candidate in candidates.slice(0,6):
			if plan(candidate.position,"bag",candidate.id):return
			retry[candidate.id]=clock+5.0
	if not cargo.is_empty():
		if plan(vehicle.load_position(),"truck"):return
		# If blocked by an unusual drop location, keep all manifests safe and
		# return them to reachable floor positions rather than teleport them.
		return_cargo()
	var exit_route:=navigation.retreat_upstairs(self)
	if exit_route.is_empty():exit_route=navigation.idle_stair_exit(self)
	if not exit_route.is_empty():
		path=exit_route;path_index=0;destination="stair_exit";blocked_time=0.0
		return
	destination="idle"
	decide_in=.55
	idle_parking()

func return_cargo()->void:
	for id in cargo.duplicate():
		for offset:Vector3 in [Vector3.ZERO,Vector3(.48,0,0),Vector3(-.48,0,0),Vector3(0,0,.48),Vector3(0,0,-.48),Vector3(.72,0,.48),Vector3(-.72,0,-.48),Vector3(1.0,0,0),Vector3(-1.0,0,0),Vector3(0,0,1.0),Vector3(0,0,-1.0),Vector3(.9,0,.9),Vector3(-.9,0,-.9)]:
			var point:=stage.ground_support(global_position+offset,global_position.y,global_position)
			if not point.is_finite():continue
			var q:=PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*.5,point+Vector3.UP*.25,1)
			if get_world_3d().direct_space_state.intersect_ray(q).is_empty() and cleanup.assistant_return(id,point,self):
				cargo.erase(id)
				retry[id]=clock+8.0
				break
	refresh_cargo()

func open_door_ahead(next:Vector3)->bool:
	if global_position.y<-.45:return false
	for door:RKDoor in stage.doors.values():
		var center:=door.global_position+Basis(Vector3.UP,door.closed_y)*Vector3(door.leaf_width*.5,0,0)
		# Open before entering the swept volume, and wait until the real
		# swinging collision is clear. Never force a door through a character.
		if global_position.distance_to(center)<2.65 and next.distance_to(center)<2.65:
			door.target_open=true
			if absf(door.angle-door.swing)>.09:return true
	return false

func animate(delta:float,moving:bool)->void:
	if moving:
		for wheel in wheels:wheel.rotation.x=wrapf(wheel.rotation.x-float(spec.speed)*delta/.145,-PI,PI)
	if is_instance_valid(chassis):
		chassis.position.y=sin(clock*19.0)*.004 if moving else 0.0
	walking_phase+=delta*float(spec.speed)*3.6 if moving else 0.0
	for i in 2:
		var tag:="L" if i==0 else "R"
		var gait:=sin(walking_phase+float(i)*PI)*.48 if moving else 0.0
		for key in ["Thigh"+tag,"Shin"+tag,"UpperArm"+tag]:
			var joint:Node3D=rig.get(key)
			if not is_instance_valid(joint):continue
			var target:=gait if key.begins_with("Thigh") else maxf(0,-gait)*.62 if key.begins_with("Shin") else (-gait*.7 if cargo.is_empty() else -.20)
			joint.rotation.x=lerpf(joint.rotation.x,target,minf(1.0,delta*12))
	if tier==3:navigation.align_robot_art(self,body_art,delta)
	var layer:=navigation.visual_layer(global_position)
	if layer!=floor_layer:
		floor_layer=layer
		for view in body_art.find_children("*","VisualInstance3D",true,false):view.layers=layer

func _physics_process(delta:float)->void:
	if not is_instance_valid(vehicle) or vehicle.state!="parked":
		if navigation!=null:
			navigation.release_stair(self)
			navigation.release_load(self)
			navigation.release_basement(self)
			navigation.release_dispatch(self,"transport")
		if is_instance_valid(cleanup):cleanup.clear_claim("transport",self)
		velocity=Vector3.ZERO
		return
	clock+=delta
	navigation.maintain_basement(self,path,path_index)
	navigation.maintain_dispatch(self,"transport",path,path_index)
	action_delay=maxf(0.0,action_delay-delta)
	decide_in=maxf(0.0,decide_in-delta)
	velocity=Vector3(0,-3 if not is_on_floor() else -.1,0)
	grab_nearby()
	if is_instance_valid(beacon):beacon.visible=fmod(clock,.7)<.45
	if destination=="bag" and (cleanup.free_for_assistant(self)<=cargo.size() or not cleanup.bags.has(target_id) or cleanup.bags[target_id].state!="floor" or not cleanup.claim_available("transport",target_id,self)):
		cleanup.clear_claim("transport",self,target_id)
		destination="idle"
		path.clear()
	if destination in ["parking","parked"] and decide_in<=0.0:
		decide_in=.28
		if has_work():
			destination="idle";path.clear();decide_in=0;idle_start=-1.0
	if destination=="idle" and decide_in<=0.0:choose_work()
	var stair_waiting:=navigation.stair_wait(self,path,path_index)
	var load_waiting:=navigation.loading_wait(self,vehicle,destination=="truck" and not cargo.is_empty())
	stair_waiting=stair_waiting or load_waiting
	# The real loading radius is authoritative, not one narrow graph point.
	# A queued transport may unload as soon as it is in physical reach
	# rather than trying to occupy the exact previous worker's endpoint.
	if navigation.multi_workers and destination=="truck" and not stair_waiting and vehicle.can_load(global_position):path_index=path.size()
	if path_index<path.size() and destination!="idle" and not stair_waiting:
		var next:=path[path_index]
		var offset:=next-global_position
		var flat:=Vector3(offset.x,0,offset.z)
		if flat.length()<.095 and absf(offset.y)<.55:
			path_index+=1
			blocked_time=0
		else:
			var waiting:=open_door_ahead(next)
			var walk:=flat.normalized()*minf(float(spec.speed),flat.length()/maxf(delta,.001))
			if not waiting:velocity.x=walk.x;velocity.z=walk.z
			else:blocked_time+=delta*.45
			navigation.face_step(self,next,delta)
	elif destination!="idle" and not stair_waiting:
		if action_delay<=0:
			if destination=="parking":
				destination="parked";path.clear();parked_count+=1
			if destination=="stair_exit":
				destination="idle";path.clear();decide_in=.2
			if destination=="bag":
				if cleanup.assistant_pickup(target_id,self):
					cargo.append(target_id)
					refresh_cargo()
					action_delay=float(spec.delay)
				else:retry[target_id]=clock+5.0
				cleanup.clear_claim("transport",self,target_id)
				destination="idle"
				decide_in=action_delay
				path.clear()
			elif destination=="truck":
				if cleanup.assistant_deposit(cargo,self):
					completed_trips+=1
					# A simultaneous player delivery may leave fewer free
					# slots than our load. Keep undelivered manifests intact.
					for id in cargo.duplicate():
						if cleanup.bags[id].state=="delivered":cargo.erase(id)
					refresh_cargo()
					action_delay=float(spec.delay)
					destination="idle"
					path.clear()
				elif vehicle.free_bags()==0:
					return_cargo()
					destination="idle"
					path.clear()
					decide_in=.55
				else:
					# Failed durable save retains cargo and retries.
					action_delay=.8
	velocity=navigation.peer_motion(self,velocity,delta,stair_waiting)
	var before:=global_position
	var following:=path_index<path.size() and destination!="idle"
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
		if destination=="bag":
			retry[target_id]=clock+6.0
			cleanup.clear_claim("transport",self,target_id)
		if not retreat.is_empty():
			# Preserve every carried bag while backing off a blocked stair.
			path=retreat;path_index=0;destination="stair_exit";blocked_time=0.0
		else:
			if destination=="parking":park_retry=clock+1.1
			if destination!="bag" and not cargo.is_empty() and not navigation.in_stair_lane(global_position):return_cargo()
			destination="idle"
			path.clear()
			decide_in=.7
			blocked_time=0.0
	animate(delta,moving)
