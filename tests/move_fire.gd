extends Node
const Mission=preload("res://tests/mission_helper.gd")

var checks := 0
var failures := 0
var game
var player: RKPlayer

func check(ok: bool, name: String) -> void:
	checks += 1
	if ok:
		print("PASS: ",name)
	else:
		failures += 1
		push_error("FAIL: "+name)

func _ready() -> void:
	call_deferred("run")

func wait_for(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	Input.parse_input_event(e)

func mouse(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	e.position=Vector2(640,360)
	Input.parse_input_event(e)

func pad(code: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device=0
	e.button_index=code
	e.pressed=down
	Input.parse_input_event(e)

func axis(code: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device=0
	e.axis=code
	e.axis_value=value
	Input.parse_input_event(e)

func touch(index: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index=index
	e.position=at
	e.pressed=down
	get_viewport().push_input(e,true)

func drag(index: int, at: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index=index
	e.position=at
	e.relative=rel
	get_viewport().push_input(e,true)

func prepare(test_touch: bool) -> void:
	if game.state=="playing":
		await Mission.depart(game)
	Profile.touch=test_touch
	Profile.weapons["pistol"]=1
	Profile.equipped_weapon="pistol"
	game.mode=0
	game.difficulty=0
	game.start_match()
	await Mission.arrival(game)
	player=game.player
	for rat in get_tree().get_nodes_in_group("rats"):
		rat.set_physics_process(false)
		rat.queue_free()
	game.active_rats=0
	player.position=Vector3(0,0.03,9.7)
	player.rotation.y=0.0
	player.pitch=-0.3
	player.pivot.rotation.x=-0.3
	await wait_for(0.12)

func run() -> void:
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	await prepare(false)
	check(player.stats==RKRules.weapon_stats("pistol",1),"unchanged pistol stats")
	var aim_center: Label
	for node in game.hud_root.find_children("*","Label",true,false):
		if node.text=="+": aim_center=node
	check(is_instance_valid(aim_center) and aim_center.get_global_rect().get_center().distance_to(get_viewport().get_visible_rect().get_center())<1.0,"crosshair centered at camera ray")
	var target:=RKRat.new()
	game.world.add_child(target)
	target.position=Vector3(0,0,7.35)
	target.setup("tank",game.stage,player,1.0)
	target.set_physics_process(false)
	target.add_to_group("rats")
	await wait_for(0.08)
	var center:=target.global_position+Vector3(0,0.24*float(target.data.size),0)
	var delta:=center-player.camera.global_position
	player.pitch=atan2(delta.y,Vector2(delta.x,delta.z).length())
	player.pivot.rotation.x=player.pitch
	await get_tree().physics_frame
	var ray_result:=player.ray(player.camera.global_position,center)
	check(ray_result.get("collider")==target,"real target clear in actual house")
	var ammo_before:=player.ammo
	var hp_before:=target.hp
	var x_before:=player.position.x
	key(KEY_D,true)
	mouse(true)
	mouse(false)
	# A wall-clock timer can expire during an overloaded editor/renderer
	# before the input batch has reached a physics frame. Verify the same
	# short press against actual native simulation ticks instead.
	await get_tree().process_frame
	for i in 8:
		await get_tree().physics_frame
	await get_tree().process_frame
	check(player.position.x>x_before+0.10,"PC strafe continues on quick mouse tap")
	check(player.ammo==ammo_before-1,"quick mouse down/up before physics fires exactly once")
	check(target.hp==hp_before-int(player.stats.damage),"real shot reaches rat while strafing")
	key(KEY_D,false)
	await wait_for(0.40)
	# Release one firing source without stopping the held second one.
	ammo_before=player.ammo
	x_before=player.position.x
	key(KEY_D,true)
	key(KEY_F,true)
	mouse(true)
	await wait_for(0.08)
	mouse(false)
	await wait_for(0.38)
	check(player.ammo<=ammo_before-2,"held F continues after mouse release")
	check(player.position.x>x_before+0.5,"movement continues through repeated fire")
	key(KEY_F,false)
	key(KEY_D,false)
	await wait_for(0.40)
	ammo_before=player.ammo
	# Simultaneous gamepad movement, aim and trigger.
	x_before=player.position.x
	var yaw:=player.rotation.y
	axis(JOY_AXIS_LEFT_X,-0.70)
	axis(JOY_AXIS_RIGHT_X,0.40)
	axis(JOY_AXIS_TRIGGER_RIGHT,1.0)
	pad(JOY_BUTTON_RIGHT_SHOULDER,true)
	await wait_for(0.10)
	pad(JOY_BUTTON_RIGHT_SHOULDER,false)
	await wait_for(0.36)
	check(player.ammo<=ammo_before-2,"trigger stays active after RB release")
	check(player.position.x<x_before-0.3 and not is_equal_approx(yaw,player.rotation.y),"analog aim and strafe while firing")
	axis(JOY_AXIS_LEFT_X,0.0)
	axis(JOY_AXIS_RIGHT_X,0.0)
	axis(JOY_AXIS_TRIGGER_RIGHT,0.0)
	await wait_for(0.40)
	# Reload while moving, followed by pause with a queued press.
	player.ammo=1
	x_before=player.position.x
	key(KEY_D,true)
	key(KEY_R,true)
	key(KEY_F,true)
	await wait_for(0.15)
	key(KEY_R,false)
	check(player.reloading>0 and player.ammo==1,"reload prevents attack until complete")
	check(player.position.x>x_before+0.1,"movement never locked by reload")
	key(KEY_F,false)
	await wait_for(float(player.stats.reload)+0.05)
	key(KEY_D,false)
	check(player.ammo==player.stats.mag and player.reloading<=0,"reload returns authored magazine")
	mouse(true)
	mouse(false)
	game.pause_match()
	ammo_before=player.ammo
	game.resume_match()
	await wait_for(0.15)
	check(player.ammo==ammo_before,"pause clears pending short press")
	# Touch: left moves, right can aim by dragging the held fire button.
	await prepare(true)
	var left=Vector2(180,320)
	var fire: Vector2=game.attack_control.get_global_rect().get_center()
	touch(0,left,true)
	drag(0,left+Vector2(55,0),Vector2(55,0))
	x_before=player.position.x
	ammo_before=player.ammo
	touch(1,fire,true)
	yaw=player.rotation.y
	drag(1,fire+Vector2(40,-12),Vector2(40,-12))
	await wait_for(0.38)
	check(player.move_touch==0 and player.touch_fire and player.position.x>x_before+0.3,"two thumbs move and hold fire")
	check(not is_equal_approx(player.rotation.y,yaw) and player.ammo<=ammo_before-2,"drag fire button aims and fires")
	# Third finger takes exclusive direct aim; dragging fire cannot double aim.
	touch(2,Vector2(850,270),true)
	yaw=player.rotation.y
	drag(1,fire+Vector2(80,-12),Vector2(40,0))
	check(is_equal_approx(player.rotation.y,yaw),"third look finger prevents double aim")
	drag(2,Vector2(880,270),Vector2(30,0))
	check(not is_equal_approx(player.rotation.y,yaw),"dedicated third-finger look retained")
	touch(1,Vector2(900,280),false)
	touch(2,Vector2(880,270),false)
	check(not player.touch_fire and player.look_touch==-1 and player.move_touch==0,"release outside fire and aim preserves movement")
	touch(0,left,false)
	await wait_for(0.40)
	ammo_before=player.ammo
	touch(1,fire,true)
	touch(1,fire,false)
	await wait_for(0.12)
	check(player.ammo==ammo_before-1,"quick touch press/release fires once")
	check(not player.touch_fire and player.move_touch==-1,"no stuck touch after tap")
	print("RK MOVE FIRE: ", checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
