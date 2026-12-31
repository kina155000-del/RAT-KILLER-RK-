extends Node
const Mission=preload("res://tests/mission_helper.gd")
var checks:=0
var failures:=0
var game
func check(ok:bool,title:String)->void:
	checks+=1
	if ok:print("PASS ",title)
	else:
		failures+=1
		push_error("FAIL: "+title)
func _ready()->void:call_deferred("run")
func ticks(count:int)->void:
	for i in count:await get_tree().physics_frame
func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code;e.physical_keycode=code;e.pressed=down
	Input.parse_input_event(e)
func pad(code:JoyButton,down:bool)->void:
	var e:=InputEventJoypadButton.new()
	e.device=0;e.button_index=code;e.pressed=down
	Input.parse_input_event(e)
func tap(code:Key)->void:
	key(code,true)
	await ticks(2)
	key(code,false)
	await ticks(2)
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0;Profile.touch=true
	check(Profile.reset_controls(),"reset controls")
	check(RKInputBindings.bindings(Profile.controls,"jump","keyboard")==[RKInputBindings.key(KEY_SPACE)],"Space default")
	check(RKInputBindings.bindings(Profile.controls,"jump","gamepad")==[RKInputBindings.pad(JOY_BUTTON_A)],"A default, not attack")
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await ticks(2)
	game.show_settings()
	game.show_controls()
	await ticks(3)
	var bind:Button=game.screen.find_child("Bind_jump",true,false)
	check(is_instance_valid(bind) and game.controls_open,"real settings screen")
	game.begin_capture("jump",bind,false)
	game.capture_since=Time.get_ticks_msec()-200
	await tap(KEY_J)
	check(RKInputBindings.bindings(Profile.controls,"jump","keyboard")==[RKInputBindings.key(KEY_J)] and bind.text=="J","UI captures physical key")
	check(not Profile.change_control("jump","keyboard",RKInputBindings.key(KEY_F)).is_empty(),"conflict prevents duplicate fire")
	check(Profile.change_control("jump","keyboard",RKInputBindings.key(KEY_K),true).is_empty(),"alternative binding")
	check(Profile.change_control("forward","keyboard",RKInputBindings.key(KEY_I)).is_empty(),"movement reassignment")
	check(Profile.clear_control("reload","gamepad"),"clear gamepad binding independently")
	check(Profile.change_control("reload","gamepad",RKInputBindings.pad(JOY_BUTTON_X)).is_empty(),"reassign gamepad button")
	check(Profile.change_control("throw","gamepad",RKInputBindings.pad(JOY_BUTTON_MISC1)).is_empty(),"extra gamepad button")
	check(Profile.load_profile() and RKInputBindings.bindings(Profile.controls,"jump","keyboard").size()==2 and RKInputBindings.bindings(Profile.controls,"forward","keyboard")[0].code==KEY_I,"controls survive profile reload")
	game.close_controls()
	game.show_lobby()
	game.mode=0;game.difficulty=0;game.start_match()
	await Mission.arrival(game)
	var p:RKPlayer=game.player
	for rat in get_tree().get_nodes_in_group("rats"):rat.set_physics_process(false)
	p.position=Vector3(0,.12,8.7)
	await ticks(35)
	check(p.is_on_floor(),"standing on physical ground")
	var floor_y:=p.position.y
	await tap(KEY_SPACE)
	check(p.jump_count==0,"unassigned old key does not jump")
	await tap(KEY_J)
	var highest:=p.position.y
	for i in 19:
		await ticks(1)
		highest=maxf(highest,p.position.y)
	await tap(KEY_K)
	check(p.jump_count==1 and highest-floor_y>.65,"real jump arc and no double jump")
	await ticks(65)
	check(p.is_on_floor() and absf(p.position.y-floor_y)<.08,"gravity lands on real floor")
	pad(JOY_BUTTON_A,true);await ticks(3);pad(JOY_BUTTON_A,false)
	check(p.jump_count==2 and p.cooldown<=0.0,"controller A jumps without attacking")
	await ticks(65)
	var origin:=p.position
	key(KEY_W,true);await ticks(12);key(KEY_W,false)
	check(origin.distance_to(p.position)<.06,"old movement key inactive")
	key(KEY_I,true);await ticks(12);key(KEY_I,false)
	check(origin.distance_to(p.position)>.25,"custom movement key works")
	await ticks(5)
	check(game.jump_control.visible,"touch jump button")
	var e:=InputEventScreenTouch.new();e.index=4;e.position=game.jump_control.get_global_rect().get_center();e.pressed=true
	get_viewport().push_input(e,true)
	await ticks(3)
	e.pressed=false;get_viewport().push_input(e,true)
	check(p.jump_count==3,"real touchscreen jump")
	await ticks(65)
	p.toggle_crouch();await ticks(25)
	await tap(KEY_J)
	check(p.is_crouching() and p.jump_count==3,"crouch prevents jumping")
	p.toggle_crouch();await ticks(25)
	game.pause_match();game.show_controls(true);await ticks(2)
	check(game.state=="paused" and not p.enabled,"in-mission control editor preserves pause")
	game.close_controls();game.resume_match();await ticks(5)
	check(game.state=="playing" and p.enabled,"return from paused control editor")
	# A low ceiling must physically stop an ascent.
	var ceiling:=StaticBody3D.new()
	var col:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(1.4,.15,1.4);col.shape=box
	ceiling.add_child(col);game.world.add_child(ceiling)
	ceiling.global_position=p.global_position+Vector3(0,1.95,0)
	await ticks(3)
	floor_y=p.position.y
	await tap(KEY_J)
	highest=p.position.y
	for i in 55:
		await ticks(1);highest=maxf(highest,p.position.y)
	check(p.jump_count==4 and highest-floor_y<.30 and p.is_on_floor(),"ceiling collision limits jump")
	check(Profile.reset_controls() and RKInputBindings.bindings(Profile.controls,"jump","keyboard")[0].code==KEY_SPACE,"restore defaults")
	print("RK PLAYER CONTROLS ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
