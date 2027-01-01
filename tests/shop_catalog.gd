extends Node

var checks:=0
var failures:=0
var game: Node
var catalog: RKShopCatalog

func check(ok: bool,msg: String) -> void:
	checks+=1
	if ok:
		print("PASS: ",msg)
	else:
		failures+=1
		push_error("FAIL: "+msg)

func _ready() -> void:
	call_deferred("run")

func tick(n: int=3) -> void:
	for i in n:
		await get_tree().process_frame

func pad(button: JoyButton) -> void:
	for pressed in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.device=0
		event.button_index=button
		event.pressed=pressed
		Input.parse_input_event(event)
		await tick()

func key(code: Key) -> void:
	for pressed in [true,false]:
		var event:=InputEventKey.new()
		event.physical_keycode=code
		event.keycode=code
		event.pressed=pressed
		Input.parse_input_event(event)
		await tick()

func click(button: Button) -> void:
	# Push touch + emulated mouse event, like a phone tap in menu mode.
	var center:=button.get_global_rect().get_center()
	var motion:=InputEventMouseMotion.new()
	motion.position=center
	motion.global_position=center
	get_viewport().push_input(motion,true)
	await tick()
	for pressed in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=center
		event.global_position=center
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=pressed
		get_viewport().push_input(event,true)
		await tick()

func touch_start(id: int,at: Vector2,down: bool) -> void:
	var event:=InputEventScreenTouch.new()
	event.index=id
	event.position=at
	event.pressed=down
	get_viewport().push_input(event,true)
	await tick()

func touch_drag(id: int,at: Vector2,rel: Vector2) -> void:
	var event:=InputEventScreenDrag.new()
	event.index=id
	event.position=at
	event.relative=rel
	get_viewport().push_input(event,true)
	await tick()

func mouse_press(at: Vector2,down: bool) -> void:
	var event:=InputEventMouseButton.new()
	event.position=at
	event.global_position=at
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=down
	get_viewport().push_input(event,true)
	await tick()

func mouse_drag(at: Vector2,rel: Vector2) -> void:
	var event:=InputEventMouseMotion.new()
	event.position=at
	event.global_position=at
	event.relative=rel
	event.button_mask=MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(event,true)
	await tick()

func axis(which: JoyAxis,value: float) -> void:
	var event:=InputEventJoypadMotion.new()
	event.device=0
	event.axis=which
	event.axis_value=value
	Input.parse_input_event(event)
	await tick()

func select_item_by_pad(id: String) -> void:
	# Maintain actual D-pad navigation, without relying on old fixed indices.
	if get_viewport().gui_get_focus_owner()!=catalog.cards[catalog.selected_index]:
		await pad(JOY_BUTTON_DPAD_LEFT)
	var target: int=-1
	for i in catalog.entries.size():
		if catalog.entries[i].id==id:
			target=i
			break
	if target<0: return
	for i in catalog.entries.size()+2:
		if catalog.selected_index==target: break
		await pad(JOY_BUTTON_DPAD_DOWN if catalog.selected_index<target else JOY_BUTTON_DPAD_UP)

func run() -> void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_catalog_qa"):
		get_tree().quit(2)
		return
	var initial_coins:=100000.5
	var pistol_cost: int=RKRules.weapons().pistol.price
	var shotgun_cost: int=RKRules.weapons().shotgun.price
	var reinforced_cost: int=RKRules.suits().reinforced.price
	var elite_cost: int=RKRules.suits().elite.price
	var expected_balance:=initial_coins
	Profile.coins=expected_balance
	Profile.total_kills=1000
	Profile.career[0][1]=RKRules.career_required()[0]
	Profile.quality=0
	Profile.save_profile()
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await tick()
	await key(KEY_DOWN);await key(KEY_DOWN);await key(KEY_ENTER)
	catalog=game.screen.get_node_or_null("ShopCatalog")
	check(is_instance_valid(catalog) and game.state=="menu","lobby keyboard opens real showroom")
	if not is_instance_valid(catalog):
		get_tree().quit(1);return
	check(catalog.entries.size()==33 and catalog.cards.size()==33,"thirteen weapons, three suits, seven traps, extra trap and nine service robots")
	check(catalog.preview.own_world_3d and catalog.preview_container.stretch_shrink==2,"isolated viewport reduced on low quality")
	check(not game.world.visible and catalog.turntable.get_child_count()==1,"lobby hidden; exactly one live display model")
	check(catalog.display_model.name=="Model_broom" and catalog.action.disabled and not catalog.upgrade_action.disabled,"starter equipped with available upgrade")
	check(catalog.display_model.find_children("*","MeshInstance3D",true,false).size()>0,"starter has actual 3D mesh")
	check(get_viewport().get_visible_rect().encloses(catalog.action.get_global_rect()) and get_viewport().get_visible_rect().encloses(catalog.upgrade_action.get_global_rect()),"purchase and upgrade stay within 16:9")
	var has_spin_button:=false
	for b: Button in catalog.find_children("*","Button",true,false):
		has_spin_button=has_spin_button or b.text.contains("GIRAR") or b.text.contains("GIRO")
	check(not has_spin_button,"no rotation buttons")
	var center:=catalog.preview_container.get_global_rect().get_center()
	var before:=catalog.orbit_yaw
	await get_tree().create_timer(0.08).timeout
	check(is_equal_approx(catalog.orbit_yaw,before),"model remains still until direct gesture")
	await touch_start(2,center,true)
	await touch_drag(2,center+Vector2(120,30),Vector2(120,30))
	check(catalog.orbit_touch==2 and absf(angle_difference(before,catalog.orbit_yaw))>0.2 and catalog.orbit_pitch>0.16,"actual viewport touch swipe orbits yaw and pitch")
	var turned:=catalog.orbit_yaw
	await touch_drag(3,center+Vector2(-90,0),Vector2(-90,0))
	check(is_equal_approx(catalog.orbit_yaw,turned),"second finger cannot steal orbit")
	await touch_start(2,Vector2(5,5),false)
	await touch_drag(2,center+Vector2(40,0),Vector2(40,0))
	check(catalog.orbit_touch==-1 and is_equal_approx(catalog.orbit_yaw,turned),"finger release outside viewport clears ownership")
	await mouse_press(center,true)
	await mouse_drag(center+Vector2(-80,-30),Vector2(-80,-30))
	await mouse_press(Vector2(10,10),false)
	check(not catalog.orbit_mouse and absf(angle_difference(turned,catalog.orbit_yaw))>0.1,"actual mouse drag rotates, release outside clears")
	before=catalog.orbit_yaw
	await axis(JOY_AXIS_RIGHT_X,0.8)
	await get_tree().create_timer(0.15).timeout
	await axis(JOY_AXIS_RIGHT_X,0.0)
	check(absf(angle_difference(before,catalog.orbit_yaw))>0.01,"right stick rotates model without moving list")
	turned=catalog.orbit_yaw
	await get_tree().create_timer(0.1).timeout
	check(is_equal_approx(catalog.orbit_yaw,turned) and catalog.selected_index==0,"stick neutral stops rotation; list remains selected")
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(get_viewport().gui_get_focus_owner()==catalog.upgrade_action,"D-pad reaches owned broom upgrade, not rotation buttons")
	var upgrade_cost: int=RKRules.upgrade_price("broom",1)
	await pad(JOY_BUTTON_A)
	expected_balance-=upgrade_cost
	check(Profile.weapons.broom==2 and Profile.coins==expected_balance and catalog.stats.text.contains(str(RKRules.weapon_stats("broom",2).damage)),"actual broom upgrade exact cost and live damage")
	check(catalog.balance.text==("%s MONEDAS" % RKRules.money(expected_balance)),"header wallet updates on upgrade")
	await pad(JOY_BUTTON_DPAD_LEFT)
	await axis(JOY_AXIS_LEFT_Y,0.85)
	await axis(JOY_AXIS_LEFT_Y,0.0)
	var left_stick_selected_next: bool=catalog.entries[catalog.selected_index].id=="bat"
	await select_item_by_pad("pistol")
	check(left_stick_selected_next and catalog.entries[catalog.selected_index].id=="pistol" and catalog.display_model.name=="Model_pistol" and catalog.action.text==("COMPRAR · %d" % pistol_cost) and not catalog.upgrade_action.visible,"left stick selects pistol; no upgrades before purchase")
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(get_viewport().gui_get_focus_owner()==catalog.action,"controller reaches actual purchase")
	await pad(JOY_BUTTON_A)
	expected_balance-=pistol_cost
	check(Profile.coins==expected_balance and Profile.weapons.has("pistol") and Profile.equipped_weapon=="pistol","real pistol purchase and auto-equip")
	check(catalog.action.disabled and catalog.upgrade_action.visible and not catalog.upgrade_action.disabled,"owns pistol; equip disabled and upgrade active")
	check(get_viewport().gui_get_focus_owner()==catalog.cards[catalog.selected_index],"purchase focus stays on item")
	catalog._buy_or_equip()
	check(Profile.coins==expected_balance,"repeated purchase cannot charge twice")
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(get_viewport().gui_get_focus_owner()==catalog.upgrade_action,"D-pad reaches pistol upgrade")
	upgrade_cost=RKRules.upgrade_price("pistol",1)
	await pad(JOY_BUTTON_A)
	expected_balance-=upgrade_cost
	check(Profile.weapons.pistol==2 and Profile.coins==expected_balance and catalog.displayed_level==2,"actual pistol upgrade exact cost")
	await select_item_by_pad("shotgun")
	check(catalog.entries[catalog.selected_index].id=="shotgun" and catalog.display_model.name=="Model_shotgun","second weapon exact model")
	await click(catalog.action)
	expected_balance-=shotgun_cost
	check(Profile.weapons.has("shotgun") and Profile.coins==expected_balance,"actual mouse purchase shotgun exact")
	upgrade_cost=RKRules.upgrade_price("shotgun",1)
	await click(catalog.upgrade_action)
	expected_balance-=upgrade_cost
	check(Profile.weapons.shotgun==2 and Profile.coins==expected_balance and catalog.stats.text.contains(str(RKRules.weapon_stats("shotgun",2).damage)),"actual mouse upgrade shotgun exact")
	# Force only a disposable test profile to the penultimate level and verify the real cap.
	Profile.weapons.shotgun=RKRules.MAX_WEAPON_LEVEL-1
	catalog._refresh()
	upgrade_cost=RKRules.upgrade_price("shotgun",RKRules.MAX_WEAPON_LEVEL-1)
	await click(catalog.upgrade_action)
	expected_balance-=upgrade_cost
	check(Profile.weapons.shotgun==RKRules.MAX_WEAPON_LEVEL and Profile.coins==expected_balance and catalog.upgrade_action.disabled and catalog.upgrade_action.text=="NIVEL MÁXIMO","real final upgrade hits max; no further purchase")
	catalog._upgrade_weapon()
	check(Profile.coins==expected_balance,"max level cannot charge again")
	await select_item_by_pad("pistol")
	check(catalog.entries[catalog.selected_index].id=="pistol","return to pistol for funds test")
	Profile.coins=0
	catalog._refresh()
	check(catalog.upgrade_action.disabled and catalog.notice.text.contains("para mejorar"),"upgrade without funds is disabled")
	catalog._upgrade_weapon()
	check(Profile.coins==0 and Profile.weapons.pistol==2,"insufficient funds do not upgrade")
	Profile.coins=expected_balance
	catalog._refresh()
	await select_item_by_pad("basic")
	check(catalog.entries[catalog.selected_index].id=="basic" and catalog.display_model.name=="Model_basic" and not catalog.upgrade_action.visible,"basic suit uses exact GLB and no weapon upgrade")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(catalog.entries[catalog.selected_index].id=="reinforced" and catalog.action.text==("COMPRAR · %d" % reinforced_cost),"reinforced price")
	await click(catalog.action)
	expected_balance-=reinforced_cost
	check(Profile.coins==expected_balance and Profile.equipped_suit=="reinforced","touch-emulated click completes suit purchase")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(catalog.entries[catalog.selected_index].id=="elite" and catalog.display_model.name=="Model_elite" and catalog.action.text==("COMPRAR · %d" % elite_cost),"elite exact model and price")
	check(catalog.scroll.scroll_vertical>0,"TV focus scroll follows last card")
	check(catalog.turntable.get_child_count()==1,"only one preview model after all products")
	# New fantasy tools follow the same real shop purchase/equip/save path.
	for new_id in RKVisuals.virtual_trap_ids():
		await select_item_by_pad(new_id)
		var cost: int=RKRules.traps()[new_id].price
		check(catalog.entries[catalog.selected_index].id==new_id and catalog.display_model.name=="Model_"+new_id and catalog.action.text==("COMPRAR · %d" % cost),"new virtual tool offered "+new_id)
		var model:=catalog.display_model.get_child(0)
		check(model.get_meta("rk_arcade_trap","")==new_id and model.find_children("*","MeshInstance3D",true,false).size()>=10 and load("res://assets/traps/icon_%s.png" % new_id)!=null,"distinct new 3D exterior and icon "+new_id)
		await click(catalog.action)
		expected_balance-=cost
		check(Profile.traps.has(new_id) and Profile.equipped_trap==new_id and Profile.coins==expected_balance and catalog.action.disabled,"actual purchase and equip "+new_id)
		catalog._buy_or_equip()
		check(Profile.coins==expected_balance and not Profile.buy_trap(new_id),"duplicate purchase cannot charge "+new_id)
	await select_item_by_pad("elite")
	Profile.coins=elite_cost-0.5
	catalog._refresh()
	check(catalog.action.disabled and catalog.notice.text.contains("0,5"),"true insufficient suit funds shown")
	var preview_id:=catalog.preview.get_instance_id()
	await pad(JOY_BUTTON_B)
	await tick(6)
	check(game.state=="lobby" and game.world.visible and not is_instance_id_valid(preview_id),"back destroys preview and restores lobby")
	check(Profile.load_profile() and Profile.coins==expected_balance and Profile.equipped_suit=="reinforced" and Profile.equipped_weapon=="shotgun","purchases and upgrades persisted without extra cost")
	check(Profile.weapons.broom==2 and Profile.weapons.pistol==2 and Profile.weapons.shotgun==RKRules.MAX_WEAPON_LEVEL,"all three weapon upgrades persist on reload")
	check(Profile.traps==["snap","arcade_bomb","toxic_bait","toxic_cloud"] and Profile.equipped_trap=="toxic_cloud","all three new virtual items persist without affecting starter")
	Profile.quality=2
	for i in 4:
		game.show_shop()
		await tick()
		catalog=game.screen.get_node("ShopCatalog")
		check(catalog.preview_container.stretch_shrink==1,"full quality preview "+str(i))
		var old_id:=catalog.preview.get_instance_id()
		game.show_lobby()
		await tick(4)
		check(not is_instance_id_valid(old_id) and game.world.visible,"preview freed after repeated visit "+str(i))
	print("RK CATALOG CHECKS ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
