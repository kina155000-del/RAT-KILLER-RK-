extends Node
## Real Godot cinematic map tour. No fabricated gameplay frames or user inputs.
## Godot Movie Writer: --fixed-fps 30 --write-movie tour.avi
var game: Node
var stage: RKHouse
var p: RKPlayer
var cam: Camera3D
var title: Label
var detail: Label
var shots: Array[Dictionary]=[]
var fps:=30
var frame:=0
var total:=0
var current:=-1
var previous_camera:=Vector3.ZERO
var collisions:=0
var route_collisions:=0
var problems:=0
var ready_to_record:=false
var rat: RKRat
var rat_success: Dictionary={}
var area_seen: Dictionary={}
var mode:="tour"

func shot(id: String,caption: String,seconds: float,a: Vector3,b: Vector3,look_a: Vector3,look_b: Vector3,lens: float=72.0,level: String="ground") -> void:
	shots.append({"id":id,"caption":caption,"frames":roundi(seconds*fps*.84),"a":a,"b":b,"look_a":look_a,"look_b":look_b,"lens":lens,"level":level})

func build_shots() -> void:
	# Establishing views of the exact current neighborhood and playable garden.
	shot("neighborhood","VECINDARIO · Calle y fachada",3.4,Vector3(17.0,4.8,25.0),Vector3(12.9,3.8,20.2),Vector3(0,1.6,2),Vector3(0,1.5,4),70,"outside")
	shot("facade","EXTERIOR · Fachada y ventanas",3.0,Vector3(12.4,2.65,11.5),Vector3(11.8,2.55,10.7),Vector3(2.5,1.7,-.5),Vector3(3.5,1.7,1),75,"outside")
	shot("garden","EXTERIOR · Jardín, sendero y porche",3.0,Vector3(0,1.66,11.4),Vector3(0,1.64,7.8),Vector3(0,1.3,6),Vector3(0,1.4,4.8),76,"outside")
	shot("rear","EXTERIOR · Patio trasero y lateral",2.8,Vector3(12.0,2.4,-11.4),Vector3(5.8,2.1,-11.6),Vector3(3.6,1.2,-7.0),Vector3(5.5,1.3,-8.5),75,"outside")
	shot("patio_detail","EXTERIOR · Patio, mesa y contenedores",3.1,Vector3(7.5,1.60,-11.7),Vector3(6.4,1.55,-11.55),Vector3(4.4,.65,-10.8),Vector3(3.25,.72,-10.8),72,"outside")
	shot("entrance","ENTRADA · Vestíbulo y distribución",2.8,Vector3(0,1.57,5.25),Vector3(-2.25,1.57,5.15),Vector3(0,1.32,4.25),Vector3(-6.2,1.1,3.8),75)
	shot("living","SALA · Vista general",3.0,Vector3(-3.15,1.58,2.6),Vector3(-3.7,1.58,1.4),Vector3(-7.4,.95,3.2),Vector3(-7.6,1.0,3.8),78)
	shot("sofa","SALA · Sofá, cojines y sillón",2.7,Vector3(-4.2,1.24,2.65),Vector3(-5.45,1.26,2.15),Vector3(-7.42,.86,4.55),Vector3(-7.25,.87,4.28),61)
	shot("coffee","SALA · Mesa, alfombra y objetos",2.4,Vector3(-6.02,1.42,2.2),Vector3(-6.35,1.25,2.13),Vector3(-7.25,.65,3.14),Vector3(-7.45,.66,3.10),64)
	shot("media","SALA · Televisor, mueble y biblioteca",2.7,Vector3(-6.15,1.71,2.31),Vector3(-7.23,1.64,2.24),Vector3(-8.2,1.12,1.12),Vector3(-9.65,.98,1.6),72)
	shot("console","SALA · Consola, planta, radio y libros",2.9,Vector3(-2.55,1.55,2.25),Vector3(-3.10,1.42,1.82),Vector3(-2.55,.97,.57),Vector3(-2.55,1.13,.57),64)
	shot("sofa_refuge","SALA · Refugio bajo el sofá",2.8,Vector3(-6.02,.40,3.92),Vector3(-6.03,.23,4.13),Vector3(-7.5,.27,4.4),Vector3(-7.5,.24,4.62),65)
	shot("kitchen","COCINA · Vista general y comedor",3.0,Vector3(2.7,1.58,2.0),Vector3(3.7,1.58,3.5),Vector3(7.6,1.05,3.2),Vector3(9.0,1.05,4.4),78)
	shot("counter","COCINA · Encimera, fregadero y cocina",2.8,Vector3(7.0,1.40,2.8),Vector3(7.22,1.38,4.3),Vector3(9.1,1.04,3.95),Vector3(9.15,1.10,5.1),65)
	shot("fridge","COCINA · Refrigerador y armarios",2.4,Vector3(7.1,1.57,.65),Vector3(7.02,1.57,1.32),Vector3(9.0,1.1,1.1),Vector3(9.18,1.1,1.12),60)
	shot("dining","COCINA · Sillas, mesa y vajilla",2.5,Vector3(3.58,1.50,2.83),Vector3(3.82,1.43,3.73),Vector3(5.35,.70,3.15),Vector3(5.65,.72,3.15),65)
	shot("pantry","COCINA · Almacenaje y alimentos",2.8,Vector3(2.06,1.53,2.24),Vector3(2.0,1.38,1.8),Vector3(1.48,1.0,.58),Vector3(1.48,1.13,.58),65)
	shot("pantry_front","COCINA · Despensa y recipientes",2.5,Vector3(3.1,1.55,3.9),Vector3(3.1,1.46,4.18),Vector3(3.20,1.18,5.31),Vector3(3.2,1.12,5.31),65)
	shot("arch","MUROS · Paso de rata en arco",2.8,Vector3(-8.77,.53,1.48),Vector3(-8.93,.42,1.24),Vector3(-9.2,.22,0),Vector3(-9.2,.20,.06),65)
	shot("bedroom","DORMITORIO · Vista general",3.0,Vector3(-4.9,1.58,-1.45),Vector3(-5.6,1.58,-3.6),Vector3(-7.55,1.0,-6.25),Vector3(-7.55,.95,-6.25),76)
	shot("bed","DORMITORIO · Cama, sábanas y almohadas",2.6,Vector3(-6.05,1.22,-4.65),Vector3(-6.18,1.20,-5.05),Vector3(-7.55,.87,-6.2),Vector3(-7.55,.82,-6.65),62)
	shot("bed_refuge","DORMITORIO · Espacio bajo la cama",2.8,Vector3(-6.1,.48,-4.65),Vector3(-7.45,.30,-4.40),Vector3(-7.55,.23,-5.42),Vector3(-7.55,.23,-6.05),65)
	shot("wardrobe","DORMITORIO · Armario y mesillas",2.5,Vector3(-4.4,1.52,-6.35),Vector3(-4.0,1.52,-6.15),Vector3(-4.75,1.0,-7.77),Vector3(-5.90,.65,-6.85),76)
	shot("desk","DORMITORIO · Escritorio, silla y lámpara",2.6,Vector3(-7.38,1.55,-2.3),Vector3(-7.55,1.48,-3.15),Vector3(-9.61,.80,-3.0),Vector3(-9.55,.70,-3.05),64)
	shot("dresser","DORMITORIO · Cómoda y objetos personales",2.7,Vector3(-3.5,1.56,-2.2),Vector3(-3.25,1.46,-1.8),Vector3(-2.95,1.0,-.57),Vector3(-2.95,1.08,-.57),65)
	shot("bath_entry","BAÑO · Entrada y distribución",3.4,Vector3(-2.1,1.58,-4.45),Vector3(-2.1,1.55,-6.25),Vector3(-1.8,1.0,-7.6),Vector3(-1.65,.98,-7.9),75)
	shot("bath_sink","BAÑO · Lavabo, espejo y grifería",2.8,Vector3(-1.7,1.51,-6.42),Vector3(-1.85,1.42,-6.52),Vector3(-2.99,1.22,-6.45),Vector3(-2.99,.84,-6.45),63)
	shot("bath_shower","BAÑO · Ducha y sanitario",3.0,Vector3(-1.65,1.53,-6.91),Vector3(-1.55,1.48,-7.19),Vector3(-2.63,1.03,-8.02),Vector3(-.87,.64,-7.98),72)
	shot("laundry","LAVANDERÍA · Distribución libre",3.0,Vector3(3.7,1.58,-1.5),Vector3(4.5,1.58,-3.8),Vector3(8.85,1.0,-4.25),Vector3(8.85,1.1,-4.25),76)
	shot("washers","LAVANDERÍA · Lavadora y secadora",2.6,Vector3(6.15,1.28,-2.65),Vector3(6.45,1.15,-2.65),Vector3(8.2,.58,-4.25),Vector3(8.9,.62,-4.25),63)
	shot("sink","LAVANDERÍA · Fregadero y muebles",2.4,Vector3(8.56,1.52,-.70),Vector3(8.66,1.38,-.85),Vector3(9.75,.60,-1.25),Vector3(9.77,.55,-1.15),61)
	shot("linen","LAVANDERÍA · Cesto, ropa y repisa",2.6,Vector3(5.55,1.50,-2.79),Vector3(5.36,1.40,-3.25),Vector3(5.95,.52,-4.38),Vector3(5.95,.6,-4.38),66)
	shot("storage","ACCESO AL SÓTANO · Vestíbulo y banco",2.7,Vector3(4.72,1.58,-7.28),Vector3(4.43,1.58,-7.38),Vector3(2.4,.68,-7.85),Vector3(2.4,.68,-7.85),75)
	shot("boxes","ACCESO AL SÓTANO · Paso despejado y decoración",2.7,Vector3(4.65,1.42,-6.46),Vector3(4.5,1.32,-6.27),Vector3(1.36,1.85,-8.54),Vector3(3.7,1.95,-8.53),68)
	shot("mouse_arch","MUROS · Paso pequeño para ratones",2.7,Vector3(1.38,.36,-6.37),Vector3(1.14,.28,-6.55),Vector3(0,.12,-6.8),Vector3(.03,.12,-6.8),62)
	# Real seven room switches, each with a close view. Lower light gets a
	# complete on/off cycle in its own shot.
	for name in ["porche","sala","cocina","dormitorio","servicio","bano","bodega"]:
		var sw: Dictionary=stage.switches[name]
		var pos: Vector3=sw.pos;var normal: Vector3=sw.normal
		var right:=normal.cross(Vector3.UP)
		shot("switch_"+name,"ILUMINACIÓN · Interruptor de "+name.capitalize(),1.5,pos+normal*.78+right*.09+Vector3.UP*.12,pos+normal*.64-right*.07+Vector3.UP*.05,pos+normal*.07,pos+normal*.07,52,"outside" if name=="porche" else "ground")
	# Actual compact cellar staircase. The camera follows the real slope, with
	# eye height under the aperture; no floor clipping or walls hidden.
	shot("stair_top","SÓTANO · Escalera y barandilla",2.7,Vector3(4.1,1.55,RKBasement.STAIR_Z),Vector3(4.55,1.45,RKBasement.STAIR_Z),Vector3(7.5,-.8,RKBasement.STAIR_Z),Vector3(8.2,-1.6,RKBasement.STAIR_Z),76)
	shot("stair_descent","SÓTANO · Bajada de la escalera",4.0,Vector3(RKBasement.STAIR_X0-.20,1.40,RKBasement.STAIR_Z),Vector3(RKBasement.STAIR_X1+.30,RKBasement.FLOOR_Y+1.4,RKBasement.STAIR_Z),Vector3(9.1,-1.6,RKBasement.STAIR_Z),Vector3(9.6,-2.15,-5.5),73,"stair")
	shot("cellar_wide","SÓTANO · Vista general del espacio",3.0,Vector3(9.25,-1.77,-3.38),Vector3(8.75,-1.77,-3.95),Vector3(2.1,-2.25,-5.75),Vector3(1.9,-2.05,-3.75),80,"lower")
	shot("cellar_north","SÓTANO · Estantes, cajas y recipientes",2.8,Vector3(5.5,-1.72,-6.7),Vector3(4.4,-1.77,-6.65),Vector3(1.25,-2.15,-7.15),Vector3(3.5,-2.56,-7.7),68,"lower")
	shot("cellar_boiler","SÓTANO · Caldera, tuberías y dial",2.7,Vector3(7.2,-1.78,-3.8),Vector3(7.32,-1.87,-3.50),Vector3(8.20,-2.1,-2.90),Vector3(8.20,-1.86,-2.90),65,"lower")
	shot("cellar_barrels","SÓTANO · Barriles y cajas apiladas",2.5,Vector3(5.8,-1.78,-2.35),Vector3(5.9,-1.86,-2.05),Vector3(7.1,-2.65,-1.4),Vector3(7.55,-2.1,-1.45),72,"lower")
	shot("cellar_middle","SÓTANO · Estantes, banco y pasillo",2.8,Vector3(5.1,-1.75,-1.15),Vector3(5.15,-1.78,.95),Vector3(1.25,-2.13,-.35),Vector3(3.52,-2.55,.1),77,"lower")
	shot("cellar_south","SÓTANO · Banco de trabajo y almacenaje",3.0,Vector3(4.65,-1.64,1.75),Vector3(5.2,-1.77,2.55),Vector3(4.25,-2.27,3.85),Vector3(2.0,-2.5,4.35),76,"lower")
	shot("cellar_tools","SÓTANO · Herramientas, manguera y cajas",2.8,Vector3(2.95,-1.77,3.24),Vector3(3.05,-1.87,3.55),Vector3(4.2,-2.18,4.95),Vector3(4.65,-2.1,5.20),66,"lower")
	shot("cellar_east","SÓTANO · Estanterías y bultos",2.7,Vector3(7.05,-1.76,3.28),Vector3(7.20,-1.78,3.65),Vector3(8.95,-2.13,3.75),Vector3(8.95,-2.0,3.76),65,"lower")
	var sw: Dictionary=stage.switches.sotano
	var pos: Vector3=sw.pos;var norm: Vector3=sw.normal
	shot("switch_sotano","SÓTANO · Interruptor independiente",3.0,pos+norm*.86+Vector3.UP*.10,pos+norm*.72+Vector3.UP*.06,pos+norm*.07,pos+norm*.07,52,"lower")
	shot("cellar_exit","SÓTANO · Regreso por la escalera",2.4,Vector3(9.38,-1.8,RKBasement.STAIR_Z),Vector3(9.21,-1.82,RKBasement.STAIR_Z),Vector3(5.1,.25,RKBasement.STAIR_Z),Vector3(5.15,.6,RKBasement.STAIR_Z),76,"lower")

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	Engine.max_physics_steps_per_frame=2
	fps=clampi(int(OS.get_environment("RK_REVIEW_FPS")),1,60) if OS.has_environment("RK_REVIEW_FPS") else 30
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=1
	Profile.touch=false
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.mode=0
	game.start_match()
	game.vehicle.set_process(false)
	for i in 210:
		if game.state!="arrival":break
		game.vehicle._process(1.0/60.0)
	if game.state!="playing":get_tree().quit(3);return
	stage=game.stage
	p=game.player
	p.suspend()
	p.collision_layer=0;p.collision_mask=0
	p.hide()
	game.hud_root.hide()
	game.set_process(false)
	for other in get_tree().get_nodes_in_group("rats"):
		other.set_physics_process(false)
		other.collision_layer=0;other.collision_mask=0
		other.hide()
	for value in stage.doors.values():
		value.target_open=true
		for i in 30:value.update_motion(1.0/60.0)
	cam=Camera3D.new()
	cam.name="HouseTourCamera"
	cam.near=.06
	cam.cull_mask=3
	game.world.add_child(cam)
	cam.make_current()
	var overlay:=CanvasLayer.new()
	overlay.layer=90;add_child(overlay)
	var panel:=PanelContainer.new()
	panel.position=Vector2(28,633)
	panel.custom_minimum_size=Vector2(280,60)
	var style:=StyleBoxFlat.new();style.bg_color=Color(.035,.052,.054,.88)
	style.content_margin_left=16;style.content_margin_right=16;style.content_margin_top=8;style.content_margin_bottom=8
	style.border_width_left=3;style.border_color=Color(.94,.73,.28)
	panel.add_theme_stylebox_override("panel",style)
	overlay.add_child(panel)
	var col:=VBoxContainer.new();panel.add_child(col)
	title=Label.new();title.add_theme_font_size_override("font_size",13);title.modulate=Color(.94,.73,.28)
	title.text="RK   /   HOUSE TOUR · RECORRIDO CINEMÁTICO"
	col.add_child(title)
	detail=Label.new();detail.add_theme_font_size_override("font_size",20)
	col.add_child(detail)
	build_shots()
	for item in shots:total+=int(item.frames)
	await get_tree().physics_frame
	ready_to_record=true
	print("HOUSE_TOUR_CLIP_START rendered_frame=",Engine.get_frames_drawn()," process_frame=",Engine.get_process_frames()," frames=",total," fps=",fps," sections=",shots.size())

func create_demo(species: String,point: Vector3,target: Vector3,passage: bool) -> void:
	if is_instance_valid(rat):rat.queue_free()
	rat=RKRat.new()
	game.world.add_child(rat);rat.position=point
	rat.setup(species,stage,p,1.0);rat.add_to_group("rats")
	rat.refuge_path.assign(stage.rat_navigation.route(point,target,float(rat.data.size)))
	rat.refuge_point=target;rat.refuge_id="tour";rat.refuge_is_passage=passage;rat.hide_cooldown=30.0

func start_shot(item: Dictionary) -> void:
	if is_instance_valid(rat):rat.queue_free();rat=null
	detail.text=item.caption
	cam.fov=item.lens
	area_seen[item.id]=true
	print("HOUSE_TOUR_SEGMENT id=",item.id," time=",float(frame)/fps," frame=",frame," rendered_frame=",Engine.get_frames_drawn())
	match item.id:
		"sofa_refuge":create_demo("common",Vector3(-7.5,0,3.9),Vector3(-7.5,0,4.6),false)
		"bed_refuge":create_demo("common",Vector3(-7.55,0,-4.65),stage.rat_hideouts[0].point,false)
		"arch":create_demo("common",stage.rat_passages[0].a,stage.rat_passages[0].b,true)
		"mouse_arch":create_demo("mouse",stage.rat_passages[2].a,stage.rat_passages[2].b,true)

func _process(_delta: float) -> void:
	if not ready_to_record:return
	if frame>=total:
		ready_to_record=false
		var pass_check:=collisions==0 and route_collisions==0 and area_seen.size()==shots.size() and rat_success.size()==4 and problems==0
		print("HOUSE_TOUR_CLIP_END rendered_frame=",Engine.get_frames_drawn()," process_frame=",Engine.get_process_frames()," frames=",frame," sections=",area_seen.size()," point_collisions=",collisions," route_collisions=",route_collisions," real_rat_actions=",rat_success.size()," result=",("PASS" if pass_check else "FAIL"))
		get_tree().quit(0 if pass_check else 1)
		return
	var local:=frame
	var index:=0
	while index<shots.size()-1 and local>=int(shots[index].frames):
		local-=int(shots[index].frames);index+=1
	var item: Dictionary=shots[index]
	var cut:=index!=current
	if cut:
		current=index
		start_shot(item)
	var t:=smoothstep(0.0,1.0,float(local)/float(maxi(1,int(item.frames)-1)))
	var pos: Vector3=(item.a as Vector3).lerp(item.b,t)
	if item.level=="stair":
		pos.y=stage.basement.stair_surface(pos.x)+1.4
	cam.global_position=pos
	cam.look_at((item.look_a as Vector3).lerp(item.look_b,t),Vector3.UP)
	# Follow actual stage lighting state; the spectator itself is invisible.
	var floor_y:=RKBasement.FLOOR_Y if item.level=="lower" else (stage.basement.stair_surface(pos.x) if item.level=="stair" else 0.0)
	p.global_position=Vector3(pos.x,floor_y,pos.z)
	if cut:stage._process(.8)
	if item.id=="switch_sotano" and local==roundi(float(item.frames)*.30):
		if not stage.set_room_light("sotano",false) or stage.room_lights.sotano.on:problems+=1
	if item.id=="switch_sotano" and local==roundi(float(item.frames)*.65):
		if not stage.set_room_light("sotano",true) or not stage.room_lights.sotano.on:problems+=1
	var world:=stage.get_world_3d().direct_space_state
	var query:=PhysicsPointQueryParameters3D.new();query.position=pos;query.collision_mask=1
	if not world.intersect_point(query,1).is_empty():
		if collisions==0 or local==0:print("HOUSE_TOUR_COLLISION ",item.id," frame=",frame," pos=",pos)
		collisions+=1
	if not cut and pos.distance_to(previous_camera)>.001:
		var hit:=world.intersect_ray(PhysicsRayQueryParameters3D.create(previous_camera,pos,1))
		if not hit.is_empty():
			if route_collisions==0:print("HOUSE_TOUR_RAIL_COLLISION ",item.id," frame=",frame," pos=",pos)
			route_collisions+=1
	previous_camera=pos
	if is_instance_valid(rat):
		if item.id=="arch" and rat.position.z>.55:rat_success[item.id]=true
		if item.id=="mouse_arch" and rat.position.x>.55:rat_success[item.id]=true
		if item.id in ["bed_refuge","sofa_refuge"] and rat.hiding:rat_success[item.id]=true
	frame+=1
