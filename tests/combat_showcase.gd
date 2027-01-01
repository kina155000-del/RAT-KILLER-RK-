extends Node
const Helper=preload("res://tests/mission_helper.gd")
var game:Node
func _ready()->void:call_deferred("run")
func ticks(n:int)->void:
	for i in n:await get_tree().process_frame

func run()->void:
	Profile.quality=1
	Profile.violence=0
	Profile.coins=100000
	Profile.equipment["collector"]=4
	Profile.equipment["assistant"]=4
	Helper.certify_qa_licenses()
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await ticks(2)
	game.show_shop()
	await ticks(4)
	var catalog:RKShopCatalog=game.screen.get_node("ShopCatalog")
	for i in catalog.entries.size():
		if catalog.entries[i].id=="combat_assistant":
			catalog.cards[i].grab_focus()
			catalog._select(i)
	for tier in range(1,4):
		await ticks(10)
		var model:=catalog.display_model.get_child(0)
		assert(model.get_meta("rk_robot_art","")=="combat" and model.get_meta("rk_robot_tier",0)==tier)
		for i in 42:
			catalog._orbit_delta(Vector2(6.0,0))
			await ticks(1)
		assert(not catalog.action.disabled)
		catalog.action.pressed.emit()
		await ticks(4)
		print("RK COMBAT SHOWCASE actual catalog tier ",tier)
	await ticks(10)
	game.show_lobby()
	game.open_match_setup()
	await ticks(4)
	var collector:CheckButton=game.screen.find_child("MissionHelper_collector",true,false)
	var logistics:CheckButton=game.screen.find_child("MissionHelper_assistant",true,false)
	collector.button_pressed=false
	logistics.button_pressed=false
	collector.grab_focus()
	await ticks(40)
	assert(game.helper_selected("combat_assistant") and not game.helper_selected("collector") and not game.helper_selected("assistant"))
	print("RK COMBAT SHOWCASE actual per-contract chooser")
	game.mode=0;game.duration=600
	game.start_match()
	game.vehicle.set_process(false)
	for i in 210:
		if game.state!="arrival":break
		game.vehicle._process(1.0/60.0)
	assert(game.state=="playing" and is_instance_valid(game.combat_helper) and game.cleanup.collector==null and game.cleanup.assistant==null)
	game.vehicle.set_process(true)
	for r in get_tree().get_nodes_in_group("rats"):r.queue_free()
	game.player.suspend()
	game.player.collision_layer=0
	game.player.collision_mask=0
	game.player.global_position=Vector3(4,0,10.0)
	game.hud_root.hide()
	var camera:=Camera3D.new()
	camera.fov=58
	game.world.add_child(camera)
	camera.make_current()
	var robot:RKCombatAssistant=game.combat_helper
	robot.set_physics_process(false)
	robot.global_position=Vector3(0,.05,9.9)
	robot.rotation.y=0
	var rat:=RKRat.new()
	game.world.add_child(rat)
	rat.global_position=Vector3(0,.045,7.8)
	rat.setup("common",game.stage,game.player,1.0)
	rat.hp=3000
	rat.set_physics_process(false)
	rat.impact_fx=game.cleanup.effects
	rat.add_to_group("rats")
	rat.eliminated.connect(game.on_rat_eliminated)
	game.active_rats+=1
	var layer:=CanvasLayer.new()
	layer.layer=80
	add_child(layer)
	var bg:=ColorRect.new()
	bg.color=Color(.025,.05,.055,.89)
	bg.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bg.offset_top=-65
	layer.add_child(bg)
	var caption:=Label.new()
	bg.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size",25)
	caption.add_theme_color_override("font_color",Color(.96,.85,.60))
	caption.text="RK-T3  |  Ayudante de combate con ruedas y pulsos de energía"
	camera.global_position=Vector3(2.4,1.45,10.6)
	camera.look_at(Vector3(0,.40,8.95))
	await ticks(4)
	robot.set_physics_process(true)
	for i in 135:
		camera.global_position=Vector3(2.4-.35*sin(float(i)/135.0*PI),1.45,10.6-.4*float(i)/135.0)
		camera.look_at(Vector3(0,.40,8.95))
		await ticks(1)
	assert(robot.attacks>=3 and robot.pulse_count==robot.attacks and rat.hp<3000)
	print("RK COMBAT SHOWCASE actual pulse visuals ",robot.pulse_count)
	get_tree().quit(0)
