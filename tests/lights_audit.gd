extends Node
const Mission=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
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
func key_press(down:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=KEY_E;e.pressed=down
	Input.parse_input_event(e)
	await tick()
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
	await tick()
func safe_approach(id:String)->bool:
	var stage:RKHouse=game.stage
	var p:RKPlayer=game.player
	var sw:Dictionary=stage.switches[id]
	var target:Vector3=sw.pos+sw.normal*.09
	var tangent:=Vector3(sw.normal.z,0,-sw.normal.x)
	var capsule:=CapsuleShape3D.new();capsule.radius=RKPlayer.body_radius();capsule.height=RKPlayer.standing_height()
	for dist in [1.25,0.95,1.55,1.85]:
		for lateral in [0.0,-0.4,0.4,-0.7,0.7]:
			var where:Vector3=Vector3(target.x,RKBasement.floor_y()+.10 if id=="sotano" else .10,target.z)+sw.normal*float(dist)+tangent*float(lateral)
			var query:=PhysicsShapeQueryParameters3D.new()
			query.shape=capsule
			query.transform=Transform3D(Basis.IDENTITY,where+Vector3(0,.86,0))
			query.collision_mask=1;query.exclude=[p.get_rid()]
			if not p.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():continue
			await aim_from(where,target)
			if stage.current_switch==id and stage.nearby_switch(p.camera)==id:
				print("APPROACH ",id," ",p.position)
				return true
	return false
func circuit_state(id:String,on:bool)->bool:
	var d:Dictionary=game.stage.room_lights[id]
	if d.on!=on:return false
	for l in d.lights:
		if l.visible!=on:return false
	for f in d.fixtures:
		if f.material_override.emission_enabled!=on:return false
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
	for rat in get_tree().get_nodes_in_group("rats"):rat.set_physics_process(false)
	check(stage.switches.size()==10 and stage.room_lights.size()==10,"eight distinct physical circuits")
	var entry_sconce:SpotLight3D=stage.get_node_or_null("Luz_escalera_bodega") as SpotLight3D
	var lower_sconce:SpotLight3D=stage.get_node_or_null("Luz_escalera_sotano") as SpotLight3D
	check(is_instance_valid(entry_sconce) and is_instance_valid(lower_sconce) and stage.room_lights.bodega.lights.has(entry_sconce) and stage.room_lights.sotano.lights.has(lower_sconce) and entry_sconce.light_cull_mask==1 and lower_sconce.light_cull_mask==2,"stair sconces are physically present and wired separately to entry and cellar circuits")
	var reasonable:=true
	var shadow_count:=0
	for circuit in stage.room_lights.values():
		for lamp in circuit.lights:
			reasonable=reasonable and lamp.light_energy>0.0
			if lamp.shadow_enabled:shadow_count+=1
	check(reasonable and shadow_count<=1 and stage.room_lights.sala.lights[0].light_color!=stage.room_lights.cocina.lights[0].light_color,"medium caps local shadows to one light with distinct room temperatures")
	for id in ["sala","cocina","dormitorio","invitados","servicio","bano","bodega","pasillo","porche","sotano"]:
		var sw:Dictionary=stage.switches[id]
		check(is_instance_valid(sw.plate) and is_instance_valid(sw.rocker) and is_instance_valid(sw.dot) and sw.unit.name=="Interruptor_"+id,"recognizable actual faceplate, moving rocker, visible pilot "+id)
		var q:=PhysicsRayQueryParameters3D.create(sw.pos+sw.normal*.14,sw.pos-sw.normal*.12,1)
		var hit:=stage.get_world_3d().direct_space_state.intersect_ray(q)
		check(not hit.is_empty(),"switch mounted on solid wall "+id)
		var accessible:=await safe_approach(id)
		check(accessible,"physical body fits reachable switch approach "+id)
		if not accessible:continue
		check(stage.light_prompt.visible and game.interaction_action().is_empty(),"only original contextual switch prompt "+id)
		var pilot_on:Color=sw.dot.material_override.albedo_color
		var rocker_on:float=sw.rocker.rotation.x
		await key_press(true);await key_press(false)
		check(circuit_state(id,false) and sw.rocker.rotation.x!=rocker_on and sw.dot.material_override.albedo_color!=pilot_on and sw.dot.material_override.emission_enabled,"E extinguishes actual lamp, fixture and rocker/pilot changes "+id)
		var independent:=true
		for other in stage.room_lights:
			if other!=id:independent=independent and circuit_state(other,true)
		check(independent,"other lamps unaffected "+id)
		await pad_press(true);await pad_press(false)
		check(circuit_state(id,true) and is_equal_approx(sw.rocker.rotation.x,rocker_on) and sw.dot.material_override.albedo_color==pilot_on,"Y restores actual lamp and switch state "+id)
	# Repeat through actual touch for all six circuits with current HUD hit areas,
	# ensuring light interaction never steals a gameplay input or fires.
	Profile.touch=true
	game.player.touch_enabled=true
	game.build_hud()
	await tick()
	for id in ["sala","cocina","dormitorio","invitados","servicio","bano","bodega","pasillo","porche","sotano"]:
		var accessible:=await safe_approach(id)
		check(accessible,"touch device can aim at "+id)
		if not accessible:continue
		var at:=stage.light_prompt.get_global_rect().get_center()
		await touched(at,true);await touched(at,false)
		check(circuit_state(id,false) and game.player.look_touch==-1 and game.player.move_touch==-1 and not game.player.touch_fire and not game.button_touches.has(5),"actual touch toggles without firing/stealing movement "+id)
		await touched(at,true);await touched(at,false)
		check(circuit_state(id,true),"touch switches light back on "+id)
	print("RK LIGHTS ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
