extends CharacterBody3D
# One visible logistics worker per mission. It cannot attack, collect corpses,
# generate rewards or teleport bags: only the cleanup journal accepts cargo.
const Navigation=preload("res://scripts/logistics_navigation.gd")
var cleanup:Node3D
var stage:RKHouse
var vehicle:RKExtractionVehicle
var navigation:Navigation
var tier:=1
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

func setup(manager:Node3D,house:RKHouse,truck:RKExtractionVehicle,level:int)->void:
	cleanup=manager
	stage=house
	vehicle=truck
	tier=clampi(level,1,3)
	spec=RKRules.ASSISTANTS[tier]
	name="LogisticsAssistant"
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
	global_position=vehicle.load_position()+Vector3(-.65,.12,-.55)
	navigation=Navigation.new(stage)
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

# Driverless cargo mini-truck on six wheels: sensor nose with no face, open
# bed with side walls, spinning lidar-style beacon and five load lamps. Front is -Z.
func build_robot()->void:
	var paint:=Color(.91,.63,.10)
	var steel:=Color(.34,.40,.46)
	var dark:=Color(.08,.10,.12)
	var glow:=Color(.14,.85,.96)
	chassis=Node3D.new()
	body_art.add_child(chassis)
	RKVisuals.shape(chassis,"box",Vector3(0,.30,0),Vector3(.44,.13,1.00),dark)
	# Low, angular front module: sensor slit, headlights and bumper.
	RKVisuals.shape(chassis,"box",Vector3(0,.52,-.36),Vector3(.52,.32,.30),paint)
	RKVisuals.shape(chassis,"box",Vector3(0,.70,-.34),Vector3(.44,.05,.24),steel)
	RKVisuals.shape(chassis,"box",Vector3(0,.59,-.515),Vector3(.44,.075,.02),dark)
	RKVisuals.shape(chassis,"box",Vector3(0,.59,-.528),Vector3(.32,.018,.012),glow,Vector3.ZERO,1.8)
	for x:float in [-.18,.18]:
		RKVisuals.shape(chassis,"box",Vector3(x,.46,-.52),Vector3(.09,.055,.025),Color(1.0,.96,.80),Vector3.ZERO,2.0)
	RKVisuals.shape(chassis,"box",Vector3(0,.33,-.54),Vector3(.56,.08,.07),steel)
	RKVisuals.shape(chassis,"cylinder",Vector3(0,.76,-.34),Vector3(.15,.035,.15),dark)
	beacon=RKVisuals.shape(chassis,"cylinder",Vector3(0,.815,-.34),Vector3(.08,.022,.08),Color(1.0,.58,.08),Vector3.ZERO,2.0)
	# Open cargo bed.
	RKVisuals.shape(chassis,"box",Vector3(0,.445,.17),Vector3(.58,.06,.74),steel)
	for x:float in [-.30,.30]:
		RKVisuals.shape(chassis,"box",Vector3(x,.56,.17),Vector3(.04,.19,.76),paint)
		RKVisuals.shape(chassis,"box",Vector3(x,.665,.17),Vector3(.05,.025,.77),dark)
	RKVisuals.shape(chassis,"box",Vector3(0,.56,.55),Vector3(.64,.19,.04),paint)
	RKVisuals.shape(chassis,"box",Vector3(0,.64,-.19),Vector3(.62,.36,.035),dark)
	for x:float in [-.24,.24]:
		RKVisuals.shape(chassis,"box",Vector3(x,.50,.575),Vector3(.09,.045,.012),Color(1.0,.12,.08),Vector3.ZERO,1.5)
	# Load lamps on both flanks of the front module.
	for i in 5:
		status_lights.append(RKVisuals.shape(chassis,"box",Vector3((i-2)*.07,.695,-.47),Vector3(.045,.025,.035),steel))
	# Six wheels with tyres, hubs and spokes.
	for side:float in [-1.0,1.0]:
		for z:float in [-.34,.10,.42]:
			var wheel:=Node3D.new()
			body_art.add_child(wheel)
			wheel.position=Vector3(side*.33,.145,z)
			wheels.append(wheel)
			RKVisuals.shape(wheel,"cylinder",Vector3.ZERO,Vector3(.29,.06,.29),dark,Vector3(0,0,PI/2))
			RKVisuals.shape(wheel,"cylinder",Vector3(side*.062,0,0),Vector3(.16,.008,.16),steel,Vector3(0,0,PI/2))
			RKVisuals.shape(wheel,"box",Vector3(side*.074,0,0),Vector3(.01,.14,.028),dark)
			RKVisuals.shape(wheel,"box",Vector3(side*.074,0,0),Vector3(.01,.028,.14),dark)
		RKVisuals.shape(chassis,"box",Vector3(side*.33,.32,.26),Vector3(.13,.03,.62),dark)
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
	if not spec.has("reach") or action_delay>0.0 or cargo.size()>=mini(int(spec.bags),vehicle.free_bags()):return
	for id in cleanup.bags:
		var bag:Dictionary=cleanup.bags[id]
		if bag.state!="floor" or float(retry.get(id,0))>clock:continue
		if cleanup.assistant_pickup(id,self):
			cargo.append(id)
			refresh_cargo()
			action_delay=float(spec.delay)
			if destination=="bag":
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
			bag.position=Vector3(0,.74,.18) if i==4 else Vector3(-.13 if i%2==0 else .13,.46,.02+.31*float(i/2))
	for view in carry_art.find_children("*","VisualInstance3D",true,false):view.layers=floor_layer
	for i in status_lights.size():
		var lit:=i<cargo.size()
		status_lights[i].material_override=RKVisuals.material(Color(.20,1.0,.45) if lit else Color(.20,.25,.28),.5,1.5 if lit else 0.0)

func plan(to:Vector3,kind:String,id:int=0)->bool:
	var route:=navigation.route(global_position,to,kind=="truck")
	if route.is_empty():return false
	path=route
	path_index=0
	destination=kind
	target_id=id
	blocked_time=0.0
	return true

func choose_work()->void:
	if action_delay>0.0:return
	if vehicle.free_bags()==0:
		if not cargo.is_empty():return_cargo()
		destination="idle";path.clear();decide_in=.55
		return
	var candidates:Array[Dictionary]=[]
	if cargo.size()<mini(int(spec.bags),vehicle.free_bags()):
		for id in cleanup.bags:
			var bag:Dictionary=cleanup.bags[id]
			if bag.state!="floor" or float(retry.get(id,0))>clock:continue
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
	destination="idle"
	decide_in=.55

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
	var layer:=2 if global_position.y<-1.6 else 1
	if layer!=floor_layer:
		floor_layer=layer
		for view in body_art.find_children("*","VisualInstance3D",true,false):view.layers=layer

func _physics_process(delta:float)->void:
	if not is_instance_valid(vehicle) or vehicle.state!="parked":
		velocity=Vector3.ZERO
		return
	clock+=delta
	action_delay=maxf(0.0,action_delay-delta)
	decide_in=maxf(0.0,decide_in-delta)
	velocity=Vector3(0,-3 if not is_on_floor() else -.1,0)
	grab_nearby()
	if is_instance_valid(beacon):beacon.visible=fmod(clock,.7)<.45
	if destination=="bag" and (vehicle.free_bags()<=cargo.size() or not cleanup.bags.has(target_id) or cleanup.bags[target_id].state!="floor"):
		destination="idle"
		path.clear()
	if destination=="idle" and decide_in<=0.0:choose_work()
	if path_index<path.size() and destination!="idle":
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
			if flat.length()>.035:rotation.y=lerp_angle(rotation.y,atan2(-flat.x,-flat.z),minf(1.0,delta*15))
	elif destination!="idle":
		if action_delay<=0:
			if destination=="bag":
				if cleanup.assistant_pickup(target_id,self):
					cargo.append(target_id)
					refresh_cargo()
					action_delay=float(spec.delay)
				else:retry[target_id]=clock+5.0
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
	var before:=global_position
	var trying:=Vector2(velocity.x,velocity.z).length()>.08
	move_and_slide()
	var moving:=Vector2(global_position.x-before.x,global_position.z-before.z).length()>.002
	if trying and not moving:blocked_time+=delta
	elif moving:blocked_time=maxf(0,blocked_time-delta*2)
	if blocked_time>2.6:
		if destination=="bag":retry[target_id]=clock+6.0
		else:return_cargo()
		destination="idle"
		path.clear()
		decide_in=.7
		blocked_time=0.0
	animate(delta,moving)
