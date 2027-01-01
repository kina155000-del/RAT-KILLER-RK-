extends Node
## Uses the actual production scene, real house/window positions, E/Y inputs
## and mobile HUD touch routing (not manual calls to toggle for interaction).
const Mission=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
var approaches:Dictionary={}
func _ready()->void:call_deferred("run")
func tick(n:int=4)->void:
	for i in n:await get_tree().physics_frame
	await get_tree().process_frame
func check(ok:bool,msg:String)->void:
	checks+=1
	if ok:print("PASS ",msg)
	else:
		fails+=1
		push_error("FAIL: "+msg)
func key_press(down:bool,n:int=4)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=KEY_E;e.pressed=down
	Input.parse_input_event(e)
	await tick(n)
func pad_press(down:bool)->void:
	var e:=InputEventJoypadButton.new()
	e.button_index=JOY_BUTTON_Y;e.pressed=down
	Input.parse_input_event(e)
	await tick()
func touched(at:Vector2,down:bool)->void:
	var e:=InputEventScreenTouch.new()
	e.index=5;e.position=at;e.pressed=down
	get_viewport().push_input(e,true)
	await tick()
func aim_from(where:Vector3,target:Vector3)->void:
	var p:RKPlayer=game.player
	p.global_position=where
	p.velocity=Vector3.ZERO
	var diff:=target-(where+Vector3(0,p.pivot.position.y,0))
	p.rotation.y=atan2(-diff.x,-diff.z)
	p.pitch=atan2(diff.y,Vector2(diff.x,diff.z).length())
	p.pivot.rotation.x=p.pitch
	await tick(3)
func find_approach(id:String)->bool:
	var stage:RKHouse=game.stage
	var p:RKPlayer=game.player
	var c:RKCurtain=stage.curtains[id]
	var capsule:=CapsuleShape3D.new();capsule.radius=RKPlayer.body_radius();capsule.height=RKPlayer.standing_height()
	for dist in [.78,1.1,1.4,1.7,1.94,2.2,2.45,2.65]:
		for lateral in [0.0,-.35,.35,-.7,.7,-1.0,1.0,-1.25,1.25,-1.55,1.55]:
			for y in [.70,.50]:
				var target:=c.to_global(Vector3(clampf(float(lateral)*.42,-c.width*.5+.07,c.width*.5-.07),c.height*float(y),RKCurtain.aim_plane()))
				var where:=c.to_global(Vector3(float(lateral),0.0,float(dist)))
				# Reject impossible approaches including standing on furniture, the
				# stair hole and thin ledges: must fit player, with accessible floor.
				where.y=.06
				var q:=PhysicsShapeQueryParameters3D.new();q.shape=capsule
				q.transform=Transform3D(Basis.IDENTITY,where+Vector3(0,.86,0))
				q.collision_mask=1;q.exclude=[p.get_rid()]
				if not p.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():continue
				var floor_q:=PhysicsRayQueryParameters3D.create(where+Vector3(0,.2,0),where-Vector3(0,.12,0),1)
				var support:=p.get_world_3d().direct_space_state.intersect_ray(floor_q)
				if support.is_empty():continue
				await aim_from(where,target)
				if stage.current_switch=="curtain:"+id and stage.nearby_curtain(p.camera)==id:
					approaches[id]={"where":where,"target":target}
					print("APPROACH ",id," ",where," target ",target)
					return true
	return false
func only_target(id:String,open:bool)->bool:
	for k in game.stage.curtains:
		if game.stage.curtains[k].target_open!=(open if k==id else true):return false
	return true
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.touch=false;Profile.quality=1
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await tick()
	game.mode=0;game.start_match()
	await Mission.arrival(game)
	var stage:RKHouse=game.stage
	var p:RKPlayer=game.player
	for rat in get_tree().get_nodes_in_group("rats"):rat.set_physics_process(false)
	check(stage.windows.size()==10 and stage.curtains.size()==10,"all ten real windows receive independent curtains")
	var same_mesh:Mesh=null
	for w:Dictionary in stage.windows:
		var id:String=w.id
		var c:RKCurtain=stage.curtains[id]
		if same_mesh==null:same_mesh=c.panels[0].mesh
		check(c.panels.size()==2 and c.panels[0].mesh==same_mesh and c.panels[1].mesh==same_mesh and c.panels[0].material_override.albedo_texture!=null and c.get_node("Barra") is MeshInstance3D and c.exposed_width()>w.width*.64,"low-cost gathered fabric plus actual wall-mounted rod "+id)
		var hit:=stage.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(w.center+w.normal*.34,w.center-w.normal*.34,1))
		check(not hit.is_empty() and not c.find_children("*","CollisionObject3D",true,false).size(),"glass retains original solid collision; cloth adds none "+id)
		var accessible:=await find_approach(id)
		check(accessible,"pointer can reach actual window from free interior floor "+id)
		if not accessible:continue
		check(stage.light_prompt.visible and stage.light_prompt.text.contains("Cerrar cortinas") and game.interaction_action().is_empty(),"single contextual prompt with no duplicate cargo action "+id)
		await key_press(true)
		var point:=c.openness
		check(only_target(id,false) and point<1.0 and point>0.0 and stage.light_prompt.text.contains("Abrir cortinas"),"E begins an independent animated close "+id)
		await tick(12)
		check(c.openness<point and c.openness>0.0 and c.exposed_width()<w.width*.64,"held E does not retoggle; continuous pleat travel "+id)
		await key_press(false,45)
		check(c.openness==0.0 and c.exposed_width()<.001 and c.panels[0].position.x+c.panels[0].scale.x*.5>0.0,"closed opaque fabric covers actual window centre "+id)
		await pad_press(true);await pad_press(false)
		check(only_target(id,true) and c.openness>0.0 and c.openness<1.0,"Y begins opening actual curtains "+id)
		await tick(55)
		check(c.openness==1.0 and c.exposed_width()>w.width*.64,"opening fully gathers both panels "+id)
	var c:RKCurtain=stage.curtains["dormitorio_lateral"]
	if approaches.has(c.curtain_id):
		var data:Dictionary=approaches[c.curtain_id]
		await aim_from(data.where,data.target)
		await key_press(true);await key_press(false)
		await tick(15)
		var stage_mid:=c.openness
		await key_press(true);await key_press(false)
		check(c.target_open and c.openness>stage_mid and c.openness<1.0,"reverse mid-slide, smooth state continues instead of teleport")
		await tick(55)
		# Look completely away; even a stale click/press does not affect the curtain.
		await aim_from(data.where,data.where+(data.where-data.target))
		check(stage.nearby_curtain(p.camera)=="" and not stage.current_switch.begins_with("curtain:"),"no aim no curtain interaction")
		await key_press(true);await key_press(false)
		check(c.target_open,"key while looking away leaves curtain alone")
		# Camera separately verifies range, exterior and obstruction independent
		# of player positioning (actual physics queries, real window plane).
		var probe:=Camera3D.new();stage.add_child(probe)
		probe.global_position=c.to_global(Vector3(0,c.height*.6,5.5))
		probe.look_at(c.to_global(Vector3(0,c.height*.6,RKCurtain.aim_plane())))
		check(stage.nearby_curtain(probe)!=c.curtain_id,"cannot interact from outside reach")
		probe.global_position=c.to_global(Vector3(0,c.height*.6,-1.1))
		probe.look_at(c.to_global(Vector3(0,c.height*.6,RKCurtain.aim_plane())))
		check(stage.nearby_curtain(probe)!=c.curtain_id,"cannot interact through exterior wall or glazing")
		probe.global_position=c.to_global(Vector3(0,c.height*.6,1.4))
		probe.look_at(c.to_global(Vector3(0,c.height*.6,RKCurtain.aim_plane())))
		var body:=StaticBody3D.new();body.collision_layer=1;body.collision_mask=0;stage.add_child(body)
		body.global_position=c.to_global(Vector3(0,c.height*.6,.7))
		var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(.4,.4,.4);shape.shape=box;body.add_child(shape)
		await tick()
		check(stage.nearby_curtain(probe)!=c.curtain_id,"physical occlusion blocks interaction ray")
		body.queue_free()
		await tick()
		var a:=c.to_global(Vector3(-.08,c.height*.55,2.35))
		var b:=c.to_global(Vector3(.08,c.height*.55,2.35))
		var center:=c.to_global(Vector3(0,c.height*.55,RKCurtain.aim_plane()))
		var space:=stage.get_world_3d().direct_space_state
		var clear:=space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1)).is_empty()
		for at in [a,(a+b)*.5,b]:
			var point:=PhysicsPointQueryParameters3D.new();point.position=at;point.collision_mask=1
			clear=clear and space.intersect_point(point,1).is_empty() and space.intersect_ray(PhysicsRayQueryParameters3D.create(at,center,1)).is_empty()
		probe.global_position=(a+b)*.5;probe.look_at(center)
		check(clear and stage.nearby_curtain(probe)==c.curtain_id,"actual bedroom curtain capture rail and centre view clear")
		print("CURTAIN CAMERA ",a," -> ",b," look ",center)
		probe.queue_free()
		await aim_from(data.where,data.target)
		stage.interaction_guard=func():return true
		check(stage.nearby_interactable(p.camera)=="","aimed pickup has priority over curtain")
		stage.interaction_guard=func():return not game.cleanup.aimed_item().is_empty()
		await tick()
	# Touch uses the shipped contextual button and production input routing.
	Profile.touch=true;p.touch_enabled=true;game.build_hud();await tick()
	for id in approaches:
		var data:Dictionary=approaches[id]
		await aim_from(data.where,data.target)
		var curtain:RKCurtain=stage.curtains[id]
		var at:Vector2=stage.light_prompt.get_global_rect().get_center()
		check(stage.accepts_light_touch(at) and stage.current_switch=="curtain:"+id,"touch interaction target "+id)
		await touched(at,true);await touched(at,false)
		check(not curtain.target_open and p.look_touch==-1 and p.move_touch==-1 and not p.touch_fire and not game.button_touches.has(5),"touch closes without stealing movement/fire "+id)
		await tick(55)
		await touched(at,true);await touched(at,false);await tick(55)
		check(curtain.target_open and curtain.openness==1.0,"touch reopens curtains "+id)
	print("RK CURTAINS ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
