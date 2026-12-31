extends Node
# Actual Godot Movie Writer; previous-scale figures are explicitly labeled
# visual references in the first shot, then actual physical gameplay actors.
const Mission=preload("res://tests/mission_helper.gd")
var game:Node
var caption:Label
var checks:=0
var fails:=0
var references:Array[Node3D]=[]
func _ready()->void:call_deferred("run")
func ticks(n:int=1)->void:
	for i in n:await get_tree().process_frame
func check(ok:bool,label:String)->void:
	checks+=1
	if ok:print("PASS: ",label)
	else:fails+=1;push_error("FAIL: "+label)
func marker(kind:String,id:String)->void:
	print("RK_SIZE_",kind," id=",id," rendered_frame=",Engine.get_frames_drawn())
func key(code:Key,pressed:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=code;e.keycode=code;e.pressed=pressed
	Input.parse_input_event(e)
func label3d(parent:Node3D,text:String,size:float)->void:
	var l:=Label3D.new()
	l.text=text;l.font_size=32;l.outline_size=6;l.pixel_size=.008
	l.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	l.position=Vector3.UP*(.42*size)
	parent.add_child(l)
func spawn(kind:String,point:Vector3)->RKRat:
	var r:=RKRat.new()
	game.world.add_child(r)
	r.position=point
	r.setup(kind,game.stage,game.player,1.0)
	r.set_physics_process(false)
	r.impact_fx=game.cleanup.effects
	r.add_to_group("rats")
	r.eliminated.connect(game.on_rat_eliminated)
	game.active_rats+=1
	return r
func reference(kind:String,point:Vector3)->Node3D:
	var model:=RKVisuals.rat_model(kind,false)
	game.world.add_child(model)
	model.position=point
	var old_size:float=float(RKRules.SPECIES[kind].size)*.82/RKRules.RODENT_SCALE_RATIO
	model.scale=Vector3.ONE*old_size
	references.append(model)
	return model
func clear_rats()->void:
	for r in get_tree().get_nodes_in_group("rats"):
		r.set_physics_process(false);r.remove_from_group("rats");r.queue_free()
	for model in references:
		if is_instance_valid(model):model.queue_free()
	references.clear()
	game.active_rats=0
	await ticks(2)
func overlay()->void:
	var layer:=CanvasLayer.new()
	layer.layer=20
	add_child(layer)
	var panel:=PanelContainer.new()
	panel.position=Vector2(260,12)
	panel.custom_minimum_size=Vector2(760,58)
	var background:=StyleBoxFlat.new()
	background.bg_color=Color(.03,.05,.06,.93)
	background.border_color=Color(.86,.66,.25)
	background.border_width_bottom=3
	background.content_margin_top=9
	background.content_margin_bottom=9
	panel.add_theme_stylebox_override("panel",background)
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layer.add_child(panel)
	caption=Label.new()
	caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size",19)
	caption.add_theme_color_override("font_color",Color(.98,.81,.35))
	panel.add_child(caption)
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile._apply(Profile._defaults())
	Profile.quality=1
	Profile.violence=2
	Profile.touch=false
	Profile.weapons["pistol"]=1
	Profile.equipped_weapon="pistol"
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await ticks(3)
	game.mode=1
	game.start_match()
	await Mission.arrival(game)
	await clear_rats()
	overlay()
	var p:RKPlayer=game.player
	p.global_position=Vector3(0,.06,10.4)
	p.rotation.y=0
	key(KEY_C,true);await ticks(2);key(KEY_C,false);await ticks(16)
	var before:=reference("common",Vector3(-.62,0,8.65))
	var now:=spawn("common",Vector3(.62,0,8.65))
	var old_mouse:=reference("mouse",Vector3(-.62,0,9.42))
	var mouse:=spawn("mouse",Vector3(.62,0,9.42))
	# No floating labels obscure the actual silhouettes.
	for n in [before,now,old_mouse,mouse]:
		n.rotation.y=-PI*.5
	caption.text="ANTES izq. | AHORA der. −15% · Común arriba, ratón abajo"
	Mission.aim(game,Vector3(0,.09,8.98))
	await ticks(3)
	check(is_equal_approx(now.model.scale.x/before.scale.x,.70/.82) and is_equal_approx(mouse.model.scale.x/old_mouse.scale.x,.70/.82),"actual paired scale ratio")
	marker("START","scale_small")
	await ticks(92)
	marker("END","scale_small")
	await clear_rats()

	# The two largest classes retain their original shape and relative
	# differences, but the comparison uses the actual previous version.
	p.global_position=Vector3(0,.06,10.8)
	var old_mutant:=reference("mutant",Vector3(-.85,0,8.1))
	var mutant:=spawn("mutant",Vector3(.85,0,8.1))
	var old_tank:=reference("tank",Vector3(-.85,0,9.12))
	var tank:=spawn("tank",Vector3(.85,0,9.12))
	for n in [old_mutant,mutant,old_tank,tank]:n.rotation.y=-PI*.5
	caption.text="ANTES izq. | AHORA der. −15% · Mutante arriba, tanque abajo"
	Mission.aim(game,Vector3(0,.15,8.6))
	await ticks(4)
	check(is_equal_approx(mutant.model.scale.x/old_mutant.scale.x,.70/.82) and is_equal_approx(tank.model.scale.x/old_tank.scale.x,.70/.82),"larger species previous/current comparison")
	marker("START","scale_large")
	await ticks(92)
	marker("END","scale_large")
	await clear_rats()

	# Real interior path, not an animated mockup: command a real route and
	# observe the small actor reach the actual furniture refuge using physics.
	p.global_position=Vector3(-4.7,0,-1.1)
	Mission.aim(game,Vector3(-7.15,.15,-.8))
	var bed:Dictionary=game.stage.rat_hideouts[0]
	var hiding_rat:=spawn("common",Vector3(-5.95,0,-.8))
	var path:Array[Vector3]=game.stage.rat_navigation.route(hiding_rat.global_position,bed.point,float(hiding_rat.data.size))
	hiding_rat.refuge_path.assign(path)
	hiding_rat.refuge_point=bed.point
	hiding_rat.refuge_id="cama"
	hiding_rat.hide_cooldown=20
	hiding_rat.route_clock=20
	await ticks(3)
	caption.text="Refugios · desplazamiento real bajo la cama"
	check(not path.is_empty(),"real smaller route")
	marker("START","roaming")
	await ticks(12)
	hiding_rat.set_physics_process(true)
	var reached:=false
	for i in 100:
		await ticks()
		if hiding_rat.hiding:reached=true;break
	check(reached,"actual smaller rat reaches refuge")
	await ticks(55)
	marker("END","roaming")
	await clear_rats()

	# Real attack input and original effects at the revised scale.
	p.global_position=Vector3(0,.06,9.35)
	p.rotation.y=0
	var subject:=spawn("common",Vector3(.15,0,8.15))
	subject.rotation.y=-PI*.5
	await ticks(4)
	Mission.aim(game,subject.global_position+Vector3.UP*.23*float(subject.data.size))
	caption.text="Impacto real · mismo efecto y recogida"
	marker("START","effects")
	await ticks(18)
	key(KEY_F,true);await ticks(2);key(KEY_F,false)
	await ticks(4)
	var id:=subject.get_instance_id()
	check(subject.dead and subject.model.visible and game.cleanup.records.has(id) and game.cleanup.records[id].source=="pistol" and game.earned==0.0,"real impact and original ledger at revised size")
	await ticks(20)
	game.hud_ui.cargo_action.modulate.a=0
	p.camera.fov=55
	Mission.aim(game,subject.global_position+Vector3.UP*.04)
	await ticks(58)
	marker("END","effects")
	print("RK RAT SIZE MOVIE ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
