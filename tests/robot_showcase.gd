extends Node
# Real Godot movie writer preview: actual catalog and actual cleanup/transport logic.
var game:Node
var camera:Camera3D
var caption:Label
var layer:CanvasLayer
func _ready()->void:call_deferred("run")
func ticks(n:int)->void:
	for i in n:await get_tree().process_frame
func text(value:String)->void:caption.text=value
func set_view(at:Vector3,look:Vector3)->void:
	camera.global_position=at
	camera.look_at(look)
func defeated(point:Vector3)->void:
	var rat:=RKRat.new()
	game.world.add_child(rat)
	rat.global_position=point
	rat.setup("common",game.stage,game.player,1.0)
	rat.set_physics_process(false)
	rat.impact_fx=game.cleanup.effects
	rat.add_to_group("rats")
	game.active_rats+=1
	rat.eliminated.connect(game.on_rat_eliminated)
	rat.hit(999)

func run()->void:
	Profile.quality=1
	Profile.performance_mode=true
	Profile.violence=0
	Profile.coins=100000
	Profile.equipment["collector"]=4
	Profile.equipment["assistant"]=4
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await ticks(2)
	game.show_shop()
	await ticks(4)
	var catalog:RKShopCatalog=game.screen.get_node("ShopCatalog")
	for id in ["collector","assistant"]:
		for i in catalog.entries.size():
			if catalog.entries[i].id==id:
				catalog.cards[i].grab_focus()
				catalog._select(i)
		await ticks(12)
		var shown:=catalog.display_model.get_child(0)
		assert(shown.get_meta("rk_robot_art","")!= "")
		for frame in 90:
			var yaw:=.8+sin(float(frame)/90.0*TAU)*.60
			catalog._orbit_delta(Vector2(4.0,0))
			catalog.orbit_pitch=.36+yaw*.10
			catalog._apply_orbit()
			await ticks(1)
		print("RK ROBOT SHOWCASE catalog ",id)
	game.show_lobby()
	await ticks(3)
	game.mode=0;game.duration=600
	game.start_match()
	game.vehicle.set_process(false)
	for i in 210:
		if game.state!="arrival":break
		game.vehicle._process(1.0/60.0)
	assert(game.state=="playing")
	game.vehicle.set_process(true)
	for other in get_tree().get_nodes_in_group("rats"):other.queue_free()
	game.player.suspend()
	game.player.collision_layer=0
	game.player.collision_mask=0
	game.player.global_position=Vector3(5,0,15.6)
	game.hud_root.hide()
	camera=Camera3D.new()
	camera.fov=52
	camera.near=.04
	game.world.add_child(camera)
	camera.make_current()
	layer=CanvasLayer.new()
	layer.layer=80
	add_child(layer)
	var bg:=ColorRect.new()
	bg.color=Color(.025,.05,.055,.88)
	bg.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bg.offset_top=-78
	layer.add_child(bg)
	caption=Label.new()
	bg.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size",26)
	caption.add_theme_color_override("font_color",Color(.96,.85,.60))
	var clean:RKCleanup=game.cleanup
	var robot=clean.collector
	var carrier=clean.assistant
	robot.set_physics_process(false)
	carrier.set_physics_process(false)
	robot.global_position=Vector3(.65,.05,15.1)
	robot.rotation.y=-PI/2
	set_view(Vector3(2.2,1.26,13.2),Vector3(.35,.30,15.1))
	await ticks(6)
	for i in 6:
		defeated(Vector3(.03+float(i%3)*.12,.05,15.08+float(i/3)*.10))
	text("RK-C · RECOLECTOR  |  6 roedores por bolsa estándar")
	robot.set_physics_process(true)
	var seen_flight:=false
	for frame in 155:
		for flight in clean.flying.values():
			if flight.get("collector",false):
				seen_flight=true
				text("RK-C · LANZAMIENTO REAL  |  Bolsa lista para recoger")
		if robot.dropped_bags>0:text("RK-C · BOLSA EN EL SUELO  |  Aún no genera monedas")
		set_view(Vector3(2.1+sin(float(frame)/155.0*PI)*.2,1.24,13.48),Vector3(.40,.35,15.10))
		await ticks(1)
	assert(seen_flight and robot.dropped_bags==1 and clean.delivered==0)
	print("RK ROBOT SHOWCASE actual collector flight and floor bag")
	carrier.set_physics_process(true)
	text("RK-L3 · TRANSPORTE  |  Recoge la bolsa que dejó RK-C")
	for frame in 350:
		var at:Vector3=carrier.global_position
		set_view(at+Vector3(2.1,1.75,-2.4),at+Vector3(0,.38,0))
		if carrier.cargo.size()>0:text("RK-L3 · CARGA  |  Lleva la bolsa a la camioneta")
		if clean.delivered==6:
			text("ENTREGA CONFIRMADA  |  6 roedores registrados, sin pago anticipado")
			await ticks(36)
			break
		await ticks(1)
	assert(clean.delivered==6 and Profile.cargo_delivered==6)
	print("RK ROBOT SHOWCASE actual delivery ",clean.delivered)
	get_tree().quit(0)
