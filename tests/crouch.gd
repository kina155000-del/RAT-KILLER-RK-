extends Node
const Mission=preload("res://tests/mission_helper.gd")
var game: Node
var checks:=0
var failures:=0
func _ready() -> void:call_deferred("run")
func check(ok: bool,msg: String) -> void:
	checks+=1
	if ok:print("PASS: ",msg)
	else:
		failures+=1
		push_error("FAIL: "+msg)
func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		await get_tree().process_frame
func key(code: Key,down: bool) -> void:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.pressed=down
	if code==KEY_CTRL:e.ctrl_pressed=down
	Input.parse_input_event(e)
	await ticks(1)
func pad(code: JoyButton,down: bool) -> void:
	var e:=InputEventJoypadButton.new()
	e.button_index=code;e.pressed=down
	Input.parse_input_event(e)
	await ticks(1)
func touch(id: int,at: Vector2,down: bool,cancelled: bool=false) -> void:
	var e:=InputEventScreenTouch.new()
	e.index=id;e.position=at;e.pressed=down;e.canceled=cancelled
	get_viewport().push_input(e,true)
	await ticks(1)
func drag(id: int,at: Vector2,rel: Vector2) -> void:
	var e:=InputEventScreenDrag.new()
	e.index=id;e.position=at;e.relative=rel
	get_viewport().push_input(e,true)
	await ticks(1)
func ceiling(at: Vector3, dims: Vector3) -> StaticBody3D:
	var body:=StaticBody3D.new()
	body.collision_layer=1;body.collision_mask=0
	game.world.add_child(body)
	body.position=at
	var c:=CollisionShape3D.new()
	var b:=BoxShape3D.new();b.size=dims;c.shape=b
	body.add_child(c)
	return body
func start(tactile: bool,tv: bool) -> void:
	if game.state=="playing":await Mission.depart(game)
	Profile.touch=tactile
	game.tv_mode=tv
	game.start_match()
	await Mission.arrival(game)
	for rat in get_tree().get_nodes_in_group("rats"):rat.set_physics_process(false)
	await ticks(3)
func run() -> void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0
	Profile.weapons["pistol"]=1
	Profile.equipped_weapon="pistol"
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	await start(false,false)
	var p:RKPlayer=game.player
	p.global_position=Vector3(3,0.10,10.4)
	p.rotation.y=0
	await ticks(5)
	check(not p.is_crouching() and is_equal_approx(p.pivot.position.y,RKPlayer.standing_eye()),"starts at original eye/collision height")
	var foot:float=p.body_collision.position.y-p.crouch_height*0.5
	await key(KEY_C,true)
	var repeat:=InputEventKey.new()
	repeat.physical_keycode=KEY_C;repeat.pressed=true;repeat.echo=true
	Input.parse_input_event(repeat)
	await ticks(1)
	check(p.crouch_requested,"held-key repeat does not toggle twice")
	await key(KEY_C,false)
	check(p.crouch_requested and p.crouch_height<RKPlayer.standing_height() and p.crouch_height>RKPlayer.crouch_height_value(),"keyboard starts gradual change, no camera snap")
	await ticks(20)
	check(is_equal_approx(p.crouch_height,RKPlayer.crouch_height_value()) and is_equal_approx(p.pivot.position.y,RKPlayer.crouch_eye()),"crouch reaches lower collision and eye")
	check(is_equal_approx((p.body_collision.shape as CapsuleShape3D).height,RKPlayer.crouch_height_value()) and is_equal_approx(p.body_collision.position.y-p.crouch_height*0.5,foot),"actual capsule shrinks, foot unchanged")
	await key(KEY_SHIFT,true)
	await key(KEY_W,true)
	await ticks(6)
	check(absf(Vector2(p.velocity.x,p.velocity.z).length()-2.15)<0.05,"crouch moves with authored reduced pace and sprint cannot cancel")
	await key(KEY_F,true)
	await ticks(3)
	check(p.ammo<12 and p.cooldown>0 and p.velocity.length()>1,"crouch permits movement and virtual attack")
	await key(KEY_F,false)
	await key(KEY_W,false)
	await key(KEY_SHIFT,false)
	await key(KEY_R,true)
	await key(KEY_R,false)
	check(p.reloading>0 and p.is_crouching(),"crouch permits reload")
	# A true low lintel is placed in the yard with 1.25m underside.
	p.global_position=Vector3(3,0.08,10.5)
	var lintel:=ceiling(Vector3(3,1.42,8.9),Vector3(2.0,.34,1.5))
	await ticks(4)
	await key(KEY_W,true)
	await ticks(45)
	await key(KEY_W,false)
	check(p.global_position.z<9.6 and p.global_position.z>8.1,"moves physically into low-clearance space")
	check(not p.can_stand(),"overhead geometry detected")
	await key(KEY_C,true)
	await key(KEY_C,false)
	await ticks(22)
	check(not p.crouch_requested and p.is_crouching() and is_equal_approx(p.pivot.position.y,RKPlayer.crouch_eye()),"stand attempt physically blocked without camera clipping")
	await key(KEY_S,true)
	await ticks(50)
	await key(KEY_S,false)
	await ticks(22)
	check(p.global_position.z>9.9 and not p.is_crouching() and is_equal_approx(p.pivot.position.y,RKPlayer.standing_eye()),"leaving overhead area stands safely")
	# Standing body may not walk through the low lintel.
	p.global_position=Vector3(3,0.08,10.5)
	await ticks(4)
	await key(KEY_W,true)
	await ticks(45)
	await key(KEY_W,false)
	check(p.global_position.z>9.65 and not p.is_crouching(),"standing capsule cannot traverse low opening")
	lintel.queue_free()
	await ticks(2)
	p.global_position=Vector3(3,0.08,10.5)
	var rat_tunnel:=ceiling(Vector3(3,0.72,8.9),Vector3(2.0,.34,1.5))
	await ticks(3)
	await key(KEY_C,true);await key(KEY_C,false)
	await ticks(20)
	await key(KEY_W,true);await ticks(50);await key(KEY_W,false)
	check(p.is_crouching() and p.global_position.z>9.65,"crouched capsule cannot traverse rat-sized opening")
	rat_tunnel.queue_free()
	await key(KEY_C,true);await key(KEY_C,false)
	await ticks(20)
	await pad(JOY_BUTTON_RIGHT_STICK,true)
	await pad(JOY_BUTTON_RIGHT_STICK,false)
	await ticks(20)
	check(p.is_crouching(),"R3 toggles crouch without rebinding trap/drop")
	check(InputMap.has_action("rk_drop_bag") and InputMap.action_has_event("rk_drop_bag",_physical_key(KEY_T)),"documented T bag drop exists")
	game.pause_match()
	check(game.state=="paused" and not p.enabled,"pause while crouched")
	await key(KEY_C,true)
	game.resume_match()
	await ticks(3)
	check(p.is_crouching() and p.crouch_requested,"held pause/menu input does not toggle on resume")
	await key(KEY_C,false)
	await key(KEY_CTRL,true)
	await key(KEY_CTRL,false)
	await ticks(20)
	check(not p.is_crouching(),"Ctrl stands after resume")
	# Actual extraction still works from a crouched posture.
	await key(KEY_C,true)
	await key(KEY_C,false)
	await ticks(20)
	p.global_position=Vector3(3,0.1,9.8)
	var rat:=RKRat.new()
	game.world.add_child(rat)
	rat.position=Vector3(3,0,9.1)
	rat.setup("common",game.stage,p,1.0)
	rat.set_physics_process(false)
	game.active_rats+=1
	rat.eliminated.connect(game.on_rat_eliminated)
	rat.hit(999)
	await ticks(2)
	Mission.aim(game,rat.global_position+Vector3(0,.10,0))
	await key(KEY_E,true);await key(KEY_E,false)
	check(game.cleanup.carried!=0 and game.cleanup.load_units()==2 and p.is_crouching(),"actual crouched E picks up corpse and bag")
	await key(KEY_T,true);await key(KEY_T,false)
	check(game.cleanup.carried==0,"actual keyboard T drops bag, while crouched")
	Mission.aim(game,game.cleanup.bags[1].position+Vector3(0,.27,0))
	await key(KEY_E,true);await key(KEY_E,false)
	check(game.cleanup.carried!=0,"actual crouched E recovers dropped bag")
	p.global_position=game.vehicle.load_position()+Vector3(0,0.12,0)
	Mission.aim_load(game)
	await key(KEY_E,true);await key(KEY_E,false)
	check(game.cleanup.delivered==1 and game.earned==1,"crouched loading into vehicle registers only delivered reward")
	await Mission.depart(game)
	check(game.state=="result" and game.settled,"crouched boarding/departure works")
	await start(true,true)
	p=game.player
	check(game.crouch_control==null and not p.touch_enabled,"TV hides touch crouch control")
	await pad(JOY_BUTTON_RIGHT_STICK,true)
	await pad(JOY_BUTTON_RIGHT_STICK,false)
	await ticks(20)
	check(p.is_crouching(),"TV gamepad crouch works")
	await start(true,false)
	p=game.player
	var h:RKGameHUD=game.hud_ui
	var rect:=h.crouch.get_global_rect()
	check(h.crouch.visible and h.crouch.caption.is_empty() and h.crouch.focus_mode==Control.FOCUS_NONE,"phone native icon-only button")
	var independent:=get_viewport().get_visible_rect().encloses(rect)
	for b in [h.attack,h.reload,h.place,h.cycle,h.pause,h.cargo_action,h.drop_action]:
		independent=independent and not rect.intersects(b.get_global_rect())
	check(independent,"touch crouch does not overlap existing actions or bags")
	var center:=rect.get_center()
	var left:=get_viewport().get_visible_rect().size*Vector2(.13,.64)
	await touch(1,left,true)
	await drag(1,left+Vector2(0,-70),Vector2(0,-70))
	await touch(2,center,true)
	await touch(2,center,false)
	await ticks(20)
	check(p.is_crouching() and p.move_touch==1 and p.touch_move.length()>0.1 and h.crouch.held,"touch crouch preserves unrelated moving finger and active icon")
	await touch(3,h.attack.get_global_rect().get_center(),true)
	await ticks(3)
	check(p.touch_fire and p.ammo<12 and p.move_touch==1,"touch moving, crouching and attack coexist")
	var yaw:=p.rotation.y
	await drag(3,h.attack.get_global_rect().get_center()+Vector2(30,0),Vector2(30,0))
	check(not is_equal_approx(p.rotation.y,yaw) and p.is_crouching(),"aim drag stays functional when crouched")
	await touch(3,h.attack.get_global_rect().get_center(),false)
	await touch(1,left,false)
	await touch(2,center,true)
	await touch(2,center,false)
	await ticks(20)
	check(not p.is_crouching() and not h.crouch.held and p.move_touch==-1 and not p.touch_fire,"touch stand and release clear all contact")
	print("RK CROUCH ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
func _physical_key(code: Key) -> InputEventKey:
	var e:=InputEventKey.new();e.physical_keycode=code;return e
