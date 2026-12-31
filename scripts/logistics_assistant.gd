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

# Four-legged hauler on wheels: low armoured chassis, flat cargo deck, sensor
# head with headlamp, five load lamps and an amber beacon. Front is -Z.
func build_robot()->void:
	var shell:=Color(.93,.94,.92)
	var steel:=Color(.34,.40,.46)
	var dark:=Color(.09,.12,.15)
	var gold:=Color(.96,.72,.16)
	var cyan:=Color(.14,.85,.96)
	chassis=Node3D.new()
	body_art.add_child(chassis)
	RKVisuals.shape(chassis,"box",Vector3(0,.50,.03),Vector3(.44,.20,.82),shell)
	RKVisuals.shape(chassis,"box",Vector3(0,.39,.03),Vector3(.32,.07,.66),dark)
	RKVisuals.shape(chassis,"box",Vector3(0,.615,.08),Vector3(.48,.035,.68),dark)
	for x:float in [-.245,.245]:
		RKVisuals.shape(chassis,"box",Vector3(x,.53,.03),Vector3(.035,.07,.80),gold)
		RKVisuals.shape(chassis,"box",Vector3(x,.67,.08),Vector3(.03,.07,.68),steel)
	RKVisuals.shape(chassis,"box",Vector3(0,.67,.43),Vector3(.50,.09,.035),steel)
	# Head and sensors.
	RKVisuals.shape(chassis,"box",Vector3(0,.60,-.40),Vector3(.20,.14,.14),steel)
	RKVisuals.shape(chassis,"box",Vector3(0,.70,-.48),Vector3(.36,.22,.24),shell)
	RKVisuals.shape(chassis,"box",Vector3(0,.71,-.605),Vector3(.31,.11,.025),dark)
	for x:float in [-.075,.075]:
		RKVisuals.shape(chassis,"sphere",Vector3(x,.71,-.622),Vector3(.075,.06,.03),cyan,Vector3.ZERO,2.0)
	RKVisuals.shape(chassis,"box",Vector3(0,.815,-.48),Vector3(.20,.025,.16),gold)
	RKVisuals.shape(chassis,"cylinder",Vector3(.14,.89,-.42),Vector3(.025,.16,.025),steel)
	beacon=RKVisuals.shape(chassis,"sphere",Vector3(.14,.99,-.42),Vector3(.075,.075,.075),Color(1.0,.58,.08),Vector3.ZERO,2.0)
	for i in 5:
		status_lights.append(RKVisuals.shape(chassis,"box",Vector3((i-2)*.062,.50,-.388),Vector3(.045,.035,.02),steel))
	# Legs: hip, bent knee and a driven wheel at each corner.
	for side:float in [-1.0,1.0]:
		for front:float in [-1.0,1.0]:
			var hip:=Vector3(side*.27,.49,.03+front*.30)
			RKVisuals.shape(body_art,"sphere",hip,Vector3(.15,.15,.15),gold)
			RKVisuals.shape(body_art,"box",hip+Vector3(side*.035,-.085,front*.055),Vector3(.09,.22,.11),shell,Vector3(front*-.55,0,0))
			var knee:=hip+Vector3(side*.05,-.17,front*.11)
			RKVisuals.shape(body_art,"sphere",knee,Vector3(.11,.11,.11),dark)
			RKVisuals.shape(body_art,"box",knee+Vector3(side*.005,-.09,front*-.025),Vector3(.075,.20,.085),steel,Vector3(front*.28,0,0))
			var wheel:=Node3D.new()
			body_art.add_child(wheel)
			wheel.position=Vector3(side*.34,.125,.03+front*.36)
			wheels.append(wheel)
			RKVisuals.shape(wheel,"cylinder",Vector3.ZERO,Vector3(.25,.10,.25),dark,Vector3(0,0,PI/2))
			RKVisuals.shape(wheel,"cylinder",Vector3(side*.10,0,0),Vector3(.14,.02,.14),gold,Vector3(0,0,PI/2))
			# Spokes make the rotation visible.
			RKVisuals.shape(wheel,"box",Vector3(side*.115,0,0),Vector3(.012,.12,.025),dark)
			RKVisuals.shape(wheel,"box",Vector3(side*.115,0,0),Vector3(.012,.025,.12),dark)
	var lamp:=SpotLight3D.new()
	lamp.position=Vector3(0,.70,-.63)
	lamp.light_color=Color(.82,.95,1.0)
	lamp.light_energy=1.4
	lamp.spot_range=5.0
	lamp.spot_angle=38.0
	lamp.shadow_enabled=false
	lamp.light_cull_mask=3
	chassis.add_child(lamp)

# Magnetic arm: the robot takes any visible bag within its reach while passing.
func grab_nearby()->void:
	if not spec.has("reach") or action_delay>0.0 or cargo.size()>=int(spec.bags):return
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
			# Two rows of two on the deck and the fifth on top.
			bag.scale=Vector3.ONE*.66
			bag.position=Vector3(0,.91,.09) if i==4 else Vector3(-.13 if i%2==0 else .13,.61,-.07+.31*float(i/2))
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
	var candidates:Array[Dictionary]=[]
	if cargo.size()<int(spec.bags):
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
		for offset:Vector3 in [Vector3.ZERO,Vector3(.48,0,0),Vector3(-.48,0,0),Vector3(0,0,.48),Vector3(0,0,-.48),Vector3(.72,0,.48),Vector3(-.72,0,-.48)]:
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
		for wheel in wheels:wheel.rotation.x=wrapf(wheel.rotation.x-float(spec.speed)*delta/.125,-PI,PI)
	if is_instance_valid(chassis):
		chassis.position.y=sin(clock*19.0)*.008 if moving else 0.0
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
	if is_instance_valid(beacon):beacon.scale=Vector3.ONE*(1.0+.25*sin(clock*7.0))
	if destination=="bag" and (not cleanup.bags.has(target_id) or cleanup.bags[target_id].state!="floor"):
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
					cargo.clear()
					refresh_cargo()
					action_delay=float(spec.delay)
					destination="idle"
					path.clear()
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
