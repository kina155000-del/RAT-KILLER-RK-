class_name RKCombatAssistant
extends CharacterBody3D
## A single visible combat employee, independent of the transport employee.
## Decisions are bounded, navigation uses real walkable supports, rewards come
## exclusively from the same roder death/collection ledger as player attacks.
const Navigation=preload("res://scripts/logistics_navigation.gd")
var game:Node
var stage:RKHouse
var navigation:Navigation
var tier:=1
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
var rig:Dictionary={}
var floor_layer:=1
var retry:Dictionary={}

func setup(owner:Node,level:int)->void:
	game=owner;stage=game.stage
	tier=clampi(level,1,3)
	spec=RKRules.COMBAT_ASSISTANTS[tier]
	name="CombatAssistant"
	collision_layer=2;collision_mask=1
	floor_snap_length=.32;floor_max_angle=deg_to_rad(55)
	var shape:=CollisionShape3D.new()
	var capsule:=CapsuleShape3D.new()
	capsule.radius=.22;capsule.height=1.43
	shape.shape=capsule;shape.position.y=.74
	add_child(shape)
	global_position=game.vehicle.load_position()+Vector3(.65,.12,-.60)
	# Reuse the transport employee's lazily generated graph, when present.
	navigation=game.cleanup.assistant.navigation if is_instance_valid(game.cleanup.assistant) else Navigation.new(stage)
	make_model()

func make_model()->void:
	art=Node3D.new();art.name="FighterArt";add_child(art)
	if tier<3:
		var human:=RKVisuals.exterminator(art,"basic" if tier==1 else "reinforced","broom" if tier==1 else "pistol")
		human.scale=Vector3.ONE*.85
		RKVisuals.shape(human,"box",Vector3(-.16,1.31,-.22),Vector3(.18,.10,.045),Color(.98,.32,.17),Vector3.ZERO,.2)
		tool=human.get_node("EquippedWeapon")
		for key in ["ThighL","ThighR","ShinL","ShinR"]:rig[key]=human.find_child(key,true,false)
	else:
		# Armored service automaton, distinct from the wheeled logistics cart.
		var alloy:=Color(.22,.27,.32)
		var panel:=Color(.87,.33,.08)
		var led:=Color(.28,.94,1)
		RKVisuals.shape(art,"box",Vector3(0,.75,0),Vector3(.52,.55,.32),alloy)
		RKVisuals.shape(art,"box",Vector3(0,.82,-.19),Vector3(.37,.35,.08),panel)
		RKVisuals.shape(art,"cylinder",Vector3(0,1.14,0),Vector3(.34,.24,.32),alloy)
		RKVisuals.shape(art,"box",Vector3(0,1.17,-.18),Vector3(.26,.075,.045),led,Vector3.ZERO,1.2)
		for side in [-1,1]:
			var leg:=Node3D.new();leg.position=Vector3(side*.16,.49,0);art.add_child(leg)
			rig["ThighL" if side<0 else "ThighR"]=leg
			RKVisuals.shape(leg,"box",Vector3(0,-.16,0),Vector3(.16,.32,.16),alloy)
			RKVisuals.shape(leg,"box",Vector3(0,-.36,-.045),Vector3(.19,.16,.28),panel)
			RKVisuals.shape(art,"sphere",Vector3(side*.33,.93,0),Vector3(.24,.23,.24),alloy)
			RKVisuals.shape(art,"box",Vector3(side*.34,.71,-.035),Vector3(.15,.37,.16),alloy)
		tool=RKVisuals.weapon(art,"pulse_launcher")
		tool.position=Vector3(.24,.80,-.24);tool.scale=Vector3.ONE*.47
	for mesh in art.find_children("*","MeshInstance3D",true,false):mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func cease()->void:
	stopped=true;target=null;path.clear();velocity=Vector3.ZERO

func valid_target(rat:RKRat)->bool:
	return is_instance_valid(rat) and not rat.dead and rat.get_parent()==game.world

func aim_point(rat:RKRat)->Vector3:
	return rat.global_position+Vector3.UP*.23*float(rat.data.size)

func line_clear(rat:RKRat)->bool:
	if not valid_target(rat) or absf(rat.global_position.y-global_position.y)>1.5:return false
	var eye:=global_position+Vector3.UP*(.68 if tier==3 else .94)
	var q:=PhysicsRayQueryParameters3D.create(eye,aim_point(rat),1,[get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func in_range(rat:RKRat)->bool:
	return valid_target(rat) and global_position.distance_to(rat.global_position)<=float(spec.range) and line_clear(rat)

func face(point:Vector3,delta:float)->void:
	var flat:=point-global_position;flat.y=0
	if flat.length_squared()>.002:rotation.y=lerp_angle(rotation.y,atan2(-flat.x,-flat.z),minf(1.0,delta*15))

func attack(rat:RKRat)->bool:
	if stopped or game.state!="playing" or game.cleanup_mode or attack_clock>0.0 or not in_range(rat):return false
	attack_clock=float(spec.interval);swing=.27;attacks+=1
	var point:=aim_point(rat)
	rat.hit(int(spec.damage),String(spec.source),point,(point-global_position).normalized())
	if rat.dead:kills+=1
	elif rat.escape!=null:
		rat.escape.remember(global_position,3.5,.85)
	if tier>1:
		var flash:=RKVisuals.shape(art,"sphere",Vector3(.25,.9,-.57),Vector3(.10,.10,.10),Color(.48,.91,1) if tier==3 else Color(1,.75,.32),Vector3.ZERO,2.0)
		flash.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flash.create_tween().tween_callback(flash.queue_free).set_delay(.08)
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
	var choices:=candidates()
	for entry in choices:
		if entry.distance>float(spec.range)*float(spec.range):break
		var rat:RKRat=entry.rat
		if in_range(rat):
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
		if float(retry.get(id,0))>phase:continue
		# A route ends at an actual reachable standing support adjacent to
		# the rat. Doors may be opened, walls and storeys cannot be bypassed.
		var route:=navigation.route(global_position,rat.global_position)
		if not route.is_empty():
			target=rat;path=route;waypoint=0;blocked=0;return
		retry[id]=phase+3.5
	target=null;path.clear();waypoint=0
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
	var step:=sin(phase*float(spec.speed)*2.5)*.43 if moving else 0.0
	for i in 2:
		var tag:="L" if i==0 else "R"
		var joint:Node3D=rig.get("Thigh"+tag)
		if is_instance_valid(joint):joint.rotation.x=lerpf(joint.rotation.x,step*(1 if i==0 else -1),minf(1,delta*12))
		var shin:Node3D=rig.get("Shin"+tag)
		if is_instance_valid(shin):shin.rotation.x=lerpf(shin.rotation.x,maxf(0,-step*(1 if i==0 else -1)),minf(1,delta*12))
	if is_instance_valid(tool):tool.rotation.x=lerpf(tool.rotation.x,-.48 if swing>0 and tier==1 else .20 if swing>0 else -.04,minf(1,delta*16))
	var layer:=2 if global_position.y<-1.6 else 1
	if layer!=floor_layer:
		floor_layer=layer
		for view in art.find_children("*","VisualInstance3D",true,false):view.layers=layer

func _physics_process(delta:float)->void:
	if not is_instance_valid(game) or stopped or game.state!="playing" or game.cleanup_mode:
		velocity=Vector3.ZERO;return
	phase+=delta
	think_clock-=delta;attack_clock=maxf(0,attack_clock-delta);plan_clock=maxf(0,plan_clock-delta);swing=maxf(0,swing-delta)
	if think_clock<=0.0:
		think_clock=.16 if navigation.prepared else .04
		choose_target()
	velocity=Vector3(0,-3 if not is_on_floor() else -.1,0)
	if in_range(target):
		face(target.global_position,delta)
		attack(target)
	elif waypoint<path.size():
		var next:=path[waypoint]
		var offset:=next-global_position
		var flat:=Vector3(offset.x,0,offset.z)
		if flat.length()<.12 and absf(offset.y)<.55:
			waypoint+=1;blocked=0
		elif not door_wait(next):
			var step:=flat.normalized()*minf(float(spec.speed),flat.length()/maxf(delta,.001))
			velocity.x=step.x;velocity.z=step.z;face(next,delta)
	var before:=global_position
	var trying:=Vector2(velocity.x,velocity.z).length()>.05
	move_and_slide()
	var moving:=Vector2(global_position.x-before.x,global_position.z-before.z).length()>.002
	if trying and not moving:blocked+=delta
	elif moving:blocked=maxf(0,blocked-delta*2)
	if blocked>1.6:
		if valid_target(target):retry[target.get_instance_id()]=phase+3.0
		target=null;path.clear();waypoint=0;blocked=0;plan_clock=0
	update_art(delta,moving)
