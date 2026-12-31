extends Node
const Mission=preload("res://tests/mission_helper.gd")

var checks := 0
var failures := 0
var game: Node

func check(ok: bool, message: String) -> void:
	checks+=1
	if ok:
		print("PASS: "+message)
	else:
		failures+=1
		push_error("FAIL: "+message)

func _ready() -> void:
	call_deferred("run")

func physics_ticks(n: int=3) -> void:
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame

func aim_at_switch(id: String,distance: float=1.25,back: bool=false) -> void:
	var stage: RKHouse=game.stage
	var player: RKPlayer=game.player
	var sw: Dictionary=stage.switches[id]
	var point: Vector3=sw.pos+sw.normal*0.08
	var direction: Vector3=sw.normal*(-1.0 if back else 1.0)
	player.position=Vector3(point.x,0.01,point.z)+direction*distance
	player.velocity=Vector3.ZERO
	player.rotation.y=atan2(direction.x,direction.z)
	player.pitch=atan2(point.y-(player.position.y+player.pivot.position.y),distance)
	player.pivot.rotation.x=player.pitch
	await physics_ticks()

func key_input(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode=code
	ev.keycode=code
	ev.pressed=pressed
	Input.parse_input_event(ev)
	await physics_ticks()

func joy_input(code: JoyButton,pressed: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device=0
	ev.button_index=code
	ev.pressed=pressed
	Input.parse_input_event(ev)
	await physics_ticks()

func run() -> void:
	Profile.touch=false
	Profile.quality=1
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await physics_ticks()
	check(game.stage.get_meta("rk_lightweight_preview",false) and game.stage.room_lights.is_empty() and game.stage.light_prompt==null,"lobby has no gameplay light circuits or prompt")
	check(game.stage.environment_node.environment.fog_enabled and game.stage.environment_node.environment.fog_density>0.025,"lobby twilight distance fog")
	check(game.stage.windows.size()==2 and game.stage.find_children("*","CollisionObject3D",true,false).is_empty(),"visible facade without gameplay collision bodies")
	game.mode=0
	game.start_match()
	await Mission.arrival(game)
	await physics_ticks()
	var stage: RKHouse=game.stage
	var player: RKPlayer=game.player
	for rat in get_tree().get_nodes_in_group("rats"):
		rat.set_physics_process(false)
	check(stage.blocked.size()>33 and stage.rat_passages.size()==4 and stage.clear_at(Vector3(0,0,8.7)) and not stage.clear_at(Vector3(-9.03,0,3.7)) and not stage.clear_at(Vector3(0,0,14)),"expanded house footprints with four physical passages; rat nav curb boundary preserved")
	var all_on:=true
	for id in stage.room_lights:
		all_on=all_on and stage.room_lights[id].on and stage.room_lights[id].lights[0].visible
	check(all_on,"mission circuits start switched on")
	await aim_at_switch("sala")
	check(stage.current_switch=="sala" and stage.light_prompt.visible,"nearby facing switch prompts")
	await key_input(KEY_E,true)
	await key_input(KEY_E,false)
	check(not stage.room_lights.sala.on and not stage.room_lights.sala.lights[0].visible and not stage.room_lights.sala.fixtures[0].material_override.emission_enabled,"keyboard turns light and luminous fixture off")
	check(stage.room_lights.cocina.on and stage.room_lights.porche.on,"circuits are independent")
	await joy_input(JOY_BUTTON_Y,true)
	await joy_input(JOY_BUTTON_Y,false)
	check(stage.room_lights.sala.on and stage.room_lights.sala.fixtures[0].material_override.emission_enabled,"controller Y turns light back on")
	await aim_at_switch("sala",3.8)
	check(stage.current_switch=="" and not stage.light_prompt.visible,"out of reach cannot activate")
	await aim_at_switch("sala",1.25,true)
	check(stage.current_switch!="sala","no interaction through wall")
	await aim_at_switch("cocina")
	player.rotation.y+=PI
	await physics_ticks()
	check(stage.current_switch=="","looking away hides interaction")
	await aim_at_switch("dormitorio")
	check(stage.current_switch=="dormitorio","bedroom switch accessible")
	await get_tree().create_timer(0.7).timeout
	check(stage.environment_node.environment.fog_density<0.01 and stage.lighting.light_energy<0.3,"interior fog decreases and ambient dims")
	game.pause_match()
	check(not stage.light_prompt.visible,"pause immediately hides interaction")
	await key_input(KEY_E,true)
	await key_input(KEY_E,false)
	check(stage.room_lights.dormitorio.on,"paused input cannot change light")
	game.resume_match()
	await physics_ticks()
	await aim_at_switch("porche")
	await get_tree().create_timer(0.7).timeout
	check(stage.current_switch=="porche" and stage.environment_node.environment.fog_density>0.025,"porch accessible and outside fog returns")
	await Mission.depart(game)
	game.build_lobby()
	game.show_lobby()
	Profile.touch=true
	game.start_match()
	await Mission.arrival(game)
	await physics_ticks()
	stage=game.stage
	player=game.player
	for rat in get_tree().get_nodes_in_group("rats"):
		rat.set_physics_process(false)
	check(stage.room_lights.sala.on and stage.room_lights.porche.on,"new mission resets lighting")
	await aim_at_switch("servicio")
	check(stage.current_switch=="servicio" and stage.light_prompt.text.begins_with("Toca"),"touch prompt available")
	var ev := InputEventScreenTouch.new()
	ev.index=3
	ev.position=stage.light_prompt.get_global_rect().get_center()
	ev.pressed=true
	get_viewport().push_input(ev,true)
	await physics_ticks()
	check(not stage.room_lights.servicio.on and player.look_touch==-1 and player.move_touch==-1 and not player.touch_fire,"touch toggles light without attack or movement")
	ev.pressed=false
	get_viewport().push_input(ev,true)
	await physics_ticks()
	check(not game.button_touches.has(3),"touch release clears button ownership")
	await Mission.depart(game)
	print("RK atmosphere: %d/%d passed" % [checks-failures,checks])
	get_tree().quit(1 if failures else 0)
