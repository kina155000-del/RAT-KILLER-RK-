extends Node
const Mission=preload("res://tests/mission_helper.gd")

var checks:=0
var failures:=0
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

func ticks(n: int=4) -> void:
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame

func aim(player: RKPlayer, point: Vector3, position: Vector3) -> void:
	player.position=position
	player.velocity=Vector3.ZERO
	var diff:=point-(position+Vector3(0,player.pivot.position.y,0))
	player.rotation.y=atan2(-diff.x,-diff.z)
	player.pitch=atan2(diff.y,Vector2(diff.x,diff.z).length())
	player.pivot.rotation.x=player.pitch
	await ticks()

func input_key(pressed: bool) -> void:
	var ev:=InputEventKey.new()
	ev.physical_keycode=KEY_E
	ev.pressed=pressed
	Input.parse_input_event(ev)
	await ticks()

func input_pad(pressed: bool) -> void:
	var ev:=InputEventJoypadButton.new()
	ev.button_index=JOY_BUTTON_Y
	ev.pressed=pressed
	Input.parse_input_event(ev)
	await ticks()

func run() -> void:
	Profile.touch=false
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await ticks()
	game.start_match()
	await Mission.arrival(game)
	await ticks()
	var stage: RKHouse=game.stage
	var p: RKPlayer=game.player
	for rat in get_tree().get_nodes_in_group("rats"):
		rat.position=Vector3(-11,0,-8)
		rat.set_physics_process(false)
	var front: RKDoor=stage.doors.entrada
	check(stage.doors.size()==8 and not front.target_open,"eight doors, entrance starts closed")
	check(not stage.clear_at(Vector3(0,0,4.25)) and stage.clear_at(Vector3(-2.25,0,4.8)) and stage.clear_at(Vector3(1.95,0,4.8)),"vestibule wall with two unobstructed routes")
	check(not stage.clear_at(Vector3(0,0,6)) and p.ray(Vector3(0,1,7.5),Vector3(0,1,5.5)).get("collider")==front,"closed door blocks movement and attacks")
	await aim(p,Vector3(0,1.4,6),Vector3(0,0,7.5))
	check(stage.current_switch=="door:entrada" and stage.light_prompt.text.contains("Abrir"),"entrance prompts on approach")
	await input_key(true)
	await input_key(false)
	p.position=Vector3(0,0,8.8)
	await ticks(28)
	check(front.target_open and is_equal_approx(front.angle,front.swing) and stage.clear_at(Vector3(0,0,6)),"keyboard swings door and opens navigable passage")
	check(p.ray(Vector3(0,1,7.5),Vector3(0,1,5.5)).is_empty(),"opening unblocks attack ray")
	await aim(p,front.to_global(Vector3(front.leaf_width*0.5,1.4,0)),Vector3(0.45,0,7))
	check(stage.current_switch=="door:entrada" and stage.light_prompt.text.contains("Cerrar"),"open door can be selected again")
	await input_pad(true)
	await input_pad(false)
	# Move outside the sweep after toggling.
	p.position=Vector3(0,0,8.8)
	await ticks(28)
	check(not front.target_open and is_zero_approx(front.angle) and not stage.clear_at(Vector3(0,0,6)),"controller closes the door and restores collision")
	await aim(p,Vector3(0,1.4,6),Vector3(0,0,9))
	check(stage.current_switch!="door:entrada","out-of-reach door cannot be targeted")
	await input_key(true)
	await input_key(false)
	check(not front.target_open,"remote E does not toggle door")
	# Body in sweep blocks door motion, then the door resumes automatically.
	var blocker:=RKRat.new()
	game.world.add_child(blocker)
	blocker.setup("tank",stage,p,1.0)
	blocker.position=Vector3(-0.04,0,6.58)
	blocker.set_physics_process(false)
	front.toggle()
	await ticks(32)
	check(front.target_open and absf(front.angle-front.swing)>0.1,"door pauses when rat obstructs the swing")
	blocker.queue_free()
	await ticks(32)
	check(is_equal_approx(front.angle,front.swing),"door resumes after obstruction clears")
	Profile.touch=true
	p.touch_enabled=true
	await aim(p,front.to_global(Vector3(front.leaf_width*0.5,1.4,0)),Vector3(0.45,0,7))
	check(stage.current_switch=="door:entrada" and stage.light_prompt.text.begins_with("Toca"),"touch door prompt")
	var touch:=InputEventScreenTouch.new()
	touch.index=5
	touch.position=stage.light_prompt.get_global_rect().get_center()
	touch.pressed=true
	get_viewport().push_input(touch,true)
	await ticks()
	check(not front.target_open and p.look_touch==-1 and p.move_touch==-1 and not p.touch_fire,"touch toggles door without firing or looking")
	touch.pressed=false
	get_viewport().push_input(touch,true)
	p.position=Vector3(0,0,8.8)
	await ticks(32)
	check(is_zero_approx(front.angle) and not game.button_touches.has(5),"touch release and complete closure")
	await Mission.depart(game)
	print("RK DOORS: %d/%d" % [checks-failures,checks])
	get_tree().quit(1 if failures else 0)
