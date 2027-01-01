extends Node
const Mission=preload("res://tests/mission_helper.gd")

var failures := 0
var checks := 0
var game: Node

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + message)
	else:
		print("PASS: " + message)

func _ready() -> void:
	call_deferred("run")

func tick(frames := 2) -> void:
	for i in frames:
		await get_tree().process_frame

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=down
	Input.parse_input_event(e)
	await tick()

func pad(code: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device=0
	e.button_index=code
	e.pressed=down
	Input.parse_input_event(e)
	await tick()

func tap_key(code: Key) -> void:
	await key(code,true)
	await key(code,false)

func tap_pad(code: JoyButton) -> void:
	await pad(code,true)
	await pad(code,false)

func axis(code: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device=0
	e.axis=code
	e.axis_value=value
	Input.parse_input_event(e)
	await get_tree().create_timer(0.10).timeout

func touch(index: int, at: Vector2, down: bool, canceled := false) -> void:
	var e := InputEventScreenTouch.new()
	e.index=index
	e.position=at
	e.pressed=down
	e.canceled=canceled
	get_viewport().push_input(e,true)
	await tick()

func drag(index: int, at: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index=index
	e.position=at
	e.relative=rel
	get_viewport().push_input(e,true)
	await tick()

func focus_text() -> String:
	var f := get_viewport().gui_get_focus_owner()
	return f.text if f is Button else ""

func focused() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f != null and game.screen.is_ancestor_of(f) and not (f is BaseButton and f.disabled)

func run() -> void:
	Profile.touch = false
	Mission.certify_qa_licenses()
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await tick(3)
	check(focus_text().begins_with("JUGAR"),"lobby focus initial")
	check(ProjectSettings.get_setting("display/window/handheld/orientation")==0,"mobile landscape orientation")
	var count:=InputMap.action_get_events("rk_attack").size()
	RKPlayer.bind_inputs()
	RKPlayer.bind_inputs()
	check(InputMap.action_get_events("rk_attack").size()==count,"bindings idempotent")
	await tap_pad(JOY_BUTTON_DPAD_DOWN)
	check(focus_text()=="ARMERÍA","TV D-pad down")
	await tap_pad(JOY_BUTTON_A)
	check(game.state=="menu" and focused(),"TV A opens armory with focus")
	await tap_pad(JOY_BUTTON_B)
	check(game.state=="lobby" and focused(),"TV B returns lobby")
	await tap_key(KEY_DOWN)
	check(focus_text()=="ARMERÍA","keyboard arrows move focus")
	await tap_key(KEY_ENTER)
	check(game.state=="menu" and focused(),"keyboard enter opens armory")
	await tap_key(KEY_ESCAPE)
	check(game.state=="lobby" and focused(),"keyboard Escape back")
	await tap_pad(JOY_BUTTON_A)
	check(game.state=="menu" and focused(),"contract setup by gamepad")
	check(get_viewport().gui_get_focus_owner() is OptionButton,"first option focused")
	await tap_pad(JOY_BUTTON_A)
	await tick(3)
	var opt := get_viewport().gui_get_focus_owner()
	var popup: PopupMenu
	if opt is OptionButton:
		popup=opt.get_popup()
	check(is_instance_valid(popup) and popup.visible,"option popup opens with TV A")
	await tap_pad(JOY_BUTTON_B)
	check(game.state=="menu" and not popup.visible,"B closes popup without leaving setup")
	await tap_pad(JOY_BUTTON_A)
	await tap_pad(JOY_BUTTON_DPAD_DOWN)
	await tap_pad(JOY_BUTTON_A)
	check(game.state=="menu" and game.difficulty==1 and focused(),"TV selects difficulty and retains valid focus after rebuild")
	await tap_pad(JOY_BUTTON_B)
	check(game.state=="lobby","next B leaves setup")
	game.difficulty=0
	for route in ["show_shop","show_stats","show_settings","show_armory"]:
		game.call(route)
		await tick(3)
		check(game.state=="menu" and focused(),route+" valid focus")
		await tap_pad(JOY_BUTTON_B)
		check(game.state=="lobby",route+" TV back")
	# Check focus follows eligible shop controls down the scrolling list.
	Profile.coins=10000
	game.show_shop()
	await tick(3)
	var seen: Array[String] = []
	var robot_cards: Array[String] = []
	var showroom:=game.screen.find_child("ShopCatalog",true,false) as RKShopCatalog
	var card_count:=showroom.cards.size() if is_instance_valid(showroom) else 0
	# Traverse actual cards, not the older hard-coded count before new robots.
	for i in range(card_count+3):
		var f:=focus_text()
		if f not in seen: seen.append(f)
		if is_instance_valid(showroom):
			var index:=showroom.cards.find(get_viewport().gui_get_focus_owner())
			if index>=0 and showroom.entries[index].kind=="robot":
				robot_cards.append(str(showroom.entries[index].id))
		if f=="ABRIR ARMERÍA": break
		await tap_pad(JOY_BUTTON_DPAD_DOWN)
	check("ABRIR ARMERÍA" in seen and seen.size()>=4 and robot_cards.size()==9 and "collector" in robot_cards and "assistant" in robot_cards and "combat_assistant" in robot_cards,"TV traverses all nine distinct service cards and reaches armory link")
	var shop_scroll: ScrollContainer
	for node in game.screen.find_children("*","ScrollContainer",true,false):
		if node.name=="CatalogScroll": shop_scroll=node
	check(is_instance_valid(shop_scroll) and shop_scroll.scroll_vertical>0,"focused shop row scrolls into view")
	await tap_pad(JOY_BUTTON_B)
	# Navigate to actual mission via setup controls.
	game.show_match_setup()
	await tick()
	var setup_limit:=0
	for node in game.screen.find_children("*","Control",true,false):
		var control:=node as Control
		if is_instance_valid(control) and control.focus_mode!=Control.FOCUS_NONE and not (control is BaseButton and control.disabled):
			setup_limit+=1
	# The setup now has three per-mission helper choices; traverse the real
	# enabled focus chain rather than the former fixed six key presses.
	for i in range(setup_limit+1):
		if focus_text()=="INICIAR MISIÓN": break
		await tap_pad(JOY_BUTTON_DPAD_DOWN)
	check(focus_text()=="INICIAR MISIÓN","TV D-pad reaches start through setup options")
	await tap_pad(JOY_BUTTON_A)
	await tick(3)
	check(game.state=="arrival" and is_instance_valid(game.player),"TV confirm starts actual mission arrival")
	await Mission.arrival(game)
	check(game.player.cooldown==0.0,"confirm release does not trigger attack in new match")
	var player: RKPlayer=game.player
	await key(KEY_W,true)
	await get_tree().create_timer(0.12).timeout
	check(player.velocity.length()>1.0,"keyboard movement")
	await key(KEY_F,true)
	await get_tree().create_timer(0.12).timeout
	check(player.cooldown>0,"keyboard attack")
	await tap_key(KEY_ESCAPE)
	check(game.state=="paused" and not player.enabled and player.velocity==Vector3.ZERO,"pause stops held motion")
	await tap_pad(JOY_BUTTON_A)
	await get_tree().create_timer(0.12).timeout
	check(game.state=="playing" and player.enabled and absf(player.velocity.x)<0.01 and absf(player.velocity.z)<0.01,"resume blocks already-held movement")
	check(not player.action_ready("rk_attack"),"resume blocks already-held attack")
	await key(KEY_W,false)
	await key(KEY_F,false)
	await get_tree().physics_frame
	await key(KEY_W,true)
	await get_tree().create_timer(0.10).timeout
	check(absf(player.velocity.z)>1.0,"fresh press re-enables movement")
	await key(KEY_W,false)
	await tap_pad(JOY_BUTTON_START)
	check(game.state=="paused","Start pauses")
	await tap_pad(JOY_BUTTON_B)
	check(game.state=="playing","B resumes")
	await pad(JOY_BUTTON_DPAD_RIGHT,true)
	await get_tree().create_timer(0.10).timeout
	check(absf(player.velocity.x)>1.0,"TV D-pad fallback moves player")
	await pad(JOY_BUTTON_DPAD_RIGHT,false)
	await axis(JOY_AXIS_LEFT_X,0.85)
	check(absf(player.velocity.x)>1.0,"left stick actual movement")
	var yaw: float=player.rotation.y
	await axis(JOY_AXIS_RIGHT_X,0.85)
	check(not is_equal_approx(player.rotation.y,yaw),"right stick actual aim")
	game.pause_match()
	game.resume_match()
	yaw=player.rotation.y
	await get_tree().create_timer(0.12).timeout
	check(absf(player.velocity.x)<0.01 and absf(player.velocity.z)<0.01 and is_equal_approx(player.rotation.y,yaw),"held analog movement and aim blocked on resume")
	await axis(JOY_AXIS_LEFT_X,0.0)
	await axis(JOY_AXIS_RIGHT_X,0.0)
	await axis(JOY_AXIS_LEFT_X,-0.85)
	check(absf(player.velocity.x)>1.0,"stick neutral then fresh movement")
	await axis(JOY_AXIS_LEFT_X,0.0)
	game._joy_connection_changed(0,false)
	check(game.state=="paused" and player.velocity==Vector3.ZERO,"controller disconnect pauses safely")
	game.resume_match()
	game.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(game.state=="paused" and player.velocity==Vector3.ZERO,"focus lost pauses safely")
	game.resume_match()
	game.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check(game.state=="paused","Android Back pauses")
	game.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check(game.state=="playing","Android Back resumes")
	await Mission.depart(game)
	await tick()
	check(game.state=="result" and focused(),"result focus")
	await tap_pad(JOY_BUTTON_B)
	check(game.state=="lobby","TV B returns from result")
	# TV must override a saved touch preference.
	Profile.touch=true
	Input.emulate_mouse_from_touch=true
	game.tv_mode=true
	game.show_settings()
	await tick()
	var toggle: CheckButton
	for b in game.screen.find_children("*","CheckButton",true,false): toggle=b
	check(is_instance_valid(toggle) and toggle.disabled and not toggle.button_pressed,"TV settings disables touch")
	game.start_match()
	await Mission.arrival(game)
	await tick()
	check(not game.player.touch_enabled and game.attack_control==null,"TV no touch HUD even with preference")
	await Mission.depart(game)
	game.build_lobby()
	game.show_lobby()
	game.tv_mode=false
	Profile.weapons["pistol"]=1
	Profile.equipped_weapon="pistol"
	game.start_match()
	await Mission.arrival(game)
	await tick(3)
	player=game.player
	check(player.touch_enabled and is_instance_valid(game.attack_control),"phone touch HUD")
	var at: Vector2 = game.attack_control.get_global_rect().get_center()
	var size:=get_viewport().get_visible_rect().size
	var left:=size*Vector2(0.15,0.5)
	var right:=size*Vector2(0.65,0.4)
	await touch(0,left,true)
	await drag(0,left+Vector2(40,-50),Vector2(40,-50))
	check(player.move_touch==0 and player.touch_move.length()>0.5,"touch movement assigned")
	await touch(1,right,true)
	var before: float=player.rotation.y
	await drag(1,right+Vector2(30,10),Vector2(30,10))
	check(player.look_touch==1 and not is_equal_approx(player.rotation.y,before),"second finger aims")
	await touch(2,at,true)
	check(player.touch_fire and game.attack_touch==2 and player.move_touch==0 and player.look_touch==1,"third finger attacks simultaneously")
	await touch(0,at,false)
	check(player.move_touch==-1 and player.touch_move==Vector2.ZERO and player.touch_fire,"release over attack HUD clears movement only")
	await touch(2,right,false)
	check(not player.touch_fire and game.attack_touch==-1 and player.look_touch==1,"attack release outside button clears fire only")
	await touch(1,right,false,true)
	check(player.look_touch==-1,"cancel clears aiming")
	await touch(3,at,true)
	game.pause_match()
	check(not player.touch_fire and player.touch_move==Vector2.ZERO,"pause clears active touch")
	game.resume_match()
	check(not player.touch_fire and player.move_touch==-1 and player.look_touch==-1,"resume has no stuck touch")
	player.ammo=1
	await touch(4,game.reload_control.get_global_rect().get_center(),true)
	check(player.reloading>0,"touch reload from HUD")
	await touch(4,game.reload_control.get_global_rect().get_center(),false)
	await touch(5,game.pause_control.get_global_rect().get_center(),true)
	check(game.state=="paused","touch pause from HUD")
	print("RK controls: ",checks-failures,"/",checks, " passed")
	get_tree().quit(1 if failures else 0)
