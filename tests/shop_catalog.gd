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

func run() -> void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_catalog_qa"):
		get_tree().quit(2)
		return
	var initial_coins:=10000
	var pistol_cost: int=RKRules.WEAPONS.pistol.price
	var reinforced_cost: int=RKRules.SUITS.reinforced.price
	var elite_cost: int=RKRules.SUITS.elite.price
	Profile.coins=initial_coins
	Profile.quality=0
	Profile.save_profile()
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await tick()
	# Actual lobby menu, actual keyboard navigation.
	await key(KEY_DOWN);await key(KEY_DOWN);await key(KEY_ENTER)
	catalog=game.screen.get_node_or_null("ShopCatalog")
	check(is_instance_valid(catalog) and game.state=="menu","lobby keyboard opens real showroom")
	if not is_instance_valid(catalog):
		get_tree().quit(1);return
	check(get_viewport().get_visible_rect().encloses(catalog.action.get_global_rect()),"purchase button remains within 16:9 viewport")
	check(catalog.entries.size()==6 and catalog.cards.size()==6,"all six original products")
	check(catalog.preview.own_world_3d and catalog.preview_container.stretch_shrink==2,"isolated viewport reduced on low quality")
	check(not game.world.visible and catalog.turntable.get_child_count()==1,"lobby hidden; exactly one live display model")
	check(catalog.display_model.name=="Model_broom" and catalog.action.disabled,"starter item selected, already equipped")
	check(catalog.display_model.find_children("*","MeshInstance3D",true,false).size()>0,"starter has actual 3D mesh")
	var before:=catalog.turntable.rotation.y
	await get_tree().create_timer(0.18).timeout
	check(catalog.turntable.rotation.y!=before,"actual automatic rotation")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(catalog.selected_index==1 and catalog.display_model.name=="Model_pistol" and catalog.action.text==("COMPRAR · %d" % pistol_cost),"D-pad selects pistol and exact price")
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(get_viewport().gui_get_focus_owner()==catalog.rotate_left,"D-pad explicitly enters rotation row")
	await pad(JOY_BUTTON_A)
	check(not catalog.rotating,"manual rotation pauses auto")
	await pad(JOY_BUTTON_DPAD_RIGHT);await pad(JOY_BUTTON_A)
	check(catalog.rotating,"controller toggles auto")
	await pad(JOY_BUTTON_DPAD_RIGHT);await pad(JOY_BUTTON_DPAD_RIGHT)
	check(get_viewport().gui_get_focus_owner()==catalog.action,"controller reaches purchase")
	await pad(JOY_BUTTON_A)
	check(Profile.coins==initial_coins-pistol_cost and Profile.weapons.has("pistol") and Profile.equipped_weapon=="pistol","real purchase and automatic equip exact")
	check(catalog.action.disabled and catalog.action.text=="EQUIPADO","equipped button disabled after purchase")
	check(get_viewport().gui_get_focus_owner()==catalog.cards[1],"purchase focus stays on item")
	catalog._buy_or_equip()
	check(Profile.coins==initial_coins-pistol_cost,"repeated buy cannot charge twice")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(catalog.selected_index==2 and catalog.display_model.name=="Model_shotgun","second weapon actual model")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(catalog.selected_index==3 and catalog.display_model.name=="Model_basic" and catalog.display_model.find_children("*","MeshInstance3D",true,false).size()>0,"basic suit uses exact character GLB")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(catalog.selected_index==4 and catalog.action.text==("COMPRAR · %d" % reinforced_cost),"reinforced price")
	# Mouse/emulated touchscreen route operates the real purchase button.
	await click(catalog.action)
	check(Profile.coins==initial_coins-pistol_cost-reinforced_cost and Profile.equipped_suit=="reinforced","touch-emulated click completes suit purchase")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(catalog.selected_index==5 and catalog.display_model.name=="Model_elite" and catalog.action.text==("COMPRAR · %d" % elite_cost),"elite 3D with correct price")
	check(catalog.scroll.scroll_vertical>0,"TV focus scroll follows last card")
	check(catalog.turntable.get_child_count()==1,"only one preview model after all products")
	Profile.coins=10
	catalog._refresh()
	check(catalog.action.disabled and catalog.notice.text.contains(str(elite_cost-10)),"true insufficient funds shown")
	var preview_id:=catalog.preview.get_instance_id()
	await pad(JOY_BUTTON_B)
	await tick(6)
	check(game.state=="lobby" and game.world.visible and not is_instance_id_valid(preview_id),"back destroys preview and restores lobby")
	check(Profile.load_profile() and Profile.coins==initial_coins-pistol_cost-reinforced_cost and Profile.equipped_suit=="reinforced" and Profile.equipped_weapon=="pistol","purchases persisted without extra cost")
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
