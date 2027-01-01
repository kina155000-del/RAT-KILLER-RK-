extends Node
# Movie writer: controlled starts only; all following traversal/cargo is
# production game movement, actual house colliders and shared lane.
const Helper=preload("res://tests/mission_helper.gd")
var game:Node
var camera:Camera3D
var caption:Label
func _ready()->void:call_deferred("run")
func ticks(n:int)->void:
	for i in n:await get_tree().process_frame
func defeated(p:Vector3,species:String)->int:
	var r:=RKRat.new();game.world.add_child(r);r.global_position=p
	r.setup(species,game.stage,game.player,1.0);r.set_physics_process(false)
	r.impact_fx=game.cleanup.effects;r.add_to_group("rats")
	game.active_rats+=1;r.eliminated.connect(game.on_rat_eliminated)
	var id:=r.get_instance_id()
	r.hit(999)
	return id
func active_rodent(p:Vector3)->void:
	var r:=RKRat.new();game.world.add_child(r);r.global_position=p
	r.setup("common",game.stage,game.player,1.0);r.hp=90;r.set_physics_process(false)
	r.impact_fx=game.cleanup.effects;r.add_to_group("rats")
	game.active_rats+=1;r.eliminated.connect(game.on_rat_eliminated)
func make_bag(point:Vector3)->void:
	game.player.global_position=point+Vector3(0,.12,.55)
	await ticks(2)
	for i in 8:assert(game.cleanup.collect(defeated(point,"tank")))
	Helper.aim(game,point)
	assert(game.cleanup.drop())
func top_view()->void:
	camera.global_position=Vector3(4.03,1.60,-7.42)
	camera.look_at(Vector3(7.4,-1.65,-6.86))
func lower_view()->void:
	camera.global_position=Vector3(9.55,-1.72,-5.62)
	camera.look_at(Vector3(7.53,-2.02,-6.83))
func run()->void:
	Profile.quality=1;Profile.violence=0;Profile.coins=100000
	Profile.equipment["assistant"]=4;Profile.equipment["collector"]=4;Profile.equipment["combat_assistant"]=4
	Profile.equipment["bag"]=RKRules.EQUIPMENT_UPGRADES.bag.values.size()
	Profile.equipment["truck"]=RKRules.EQUIPMENT_UPGRADES.truck.values.size()
	game=load("res://main.tscn").instantiate();add_child(game);await ticks(2)
	game.mode=0;game.duration=600;game.start_match()
	game.vehicle.set_process(false)
	for i in 210:
		if game.state!="arrival":break
		game.vehicle._process(1.0/60.0)
	assert(game.state=="playing")
	game.vehicle.set_process(true)
	game.spawn_cooldown=100000.0
	for r in get_tree().get_nodes_in_group("rats"):r.queue_free()
	var carrier=game.cleanup.assistant
	var collector=game.cleanup.collector
	var combat=game.combat_helper
	var robots:Array[Node3D]=[carrier,collector,combat]
	for robot in robots:robot.set_physics_process(false)
	await ticks(3)
	for point:Vector3 in [Vector3(6.0,-3.25,-1.7),Vector3(6.0,-3.25,-.6),Vector3(6.0,-3.25,.5),Vector3(6.0,-3.25,1.6),Vector3(5.6,-3.25,2.5)]:await make_bag(point)
	defeated(Vector3(8.9,-3.25,-7.95),"common")
	active_rodent(Vector3(6.3,-3.25,1.0))
	game.player.global_position=Vector3(3.6,.12,-6.8)
	game.player.suspend();game.player.collision_layer=0;game.player.collision_mask=0
	game.stage.set_room_light("sotano",true)
	game.stage.set_room_light("bodega",true)
	game.hud_root.hide()
	camera=Camera3D.new();camera.fov=68;camera.near=.045;camera.cull_mask=3
	game.world.add_child(camera);camera.make_current()
	var layer:=CanvasLayer.new();layer.layer=80;add_child(layer)
	var bg:=ColorRect.new();bg.color=Color(.025,.055,.062,.90);bg.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE);bg.offset_top=-64;layer.add_child(bg)
	caption=Label.new();bg.add_child(caption);caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;caption.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;caption.add_theme_font_size_override("font_size",25);caption.add_theme_color_override("font_color",Color(.97,.86,.65))
	carrier.global_position=Vector3(6.6,-3.205,-.35)
	collector.global_position=Vector3(3.65,.06,-6.8)
	combat.global_position=Vector3(2.65,.06,-6.8)
	var nav:RefCounted=carrier.navigation
	while not nav.prepared:
		nav.prepare_step(256)
		await ticks(1)
	top_view()
	caption.text="ESCALERA REAL  |  Ruta recta entre ambas plantas"
	for robot in robots:robot.set_physics_process(true)
	var descending_seen:=[false,false,false]
	var hit_full:=false
	var full_ascent:=false
	var max_simultaneous:=0
	var hold:=0
	for frame in 660:
		var owner:Node3D=nav._owner()
		var slope_count:=0
		for i in robots.size():
			var robot:=robots[i]
			if nav.on_ramp(robot.global_position):
				slope_count+=1
				if robot!=carrier:descending_seen[i]=true
		max_simultaneous=maxi(max_simultaneous,slope_count)
		if is_instance_valid(owner) and owner==carrier and nav.on_ramp(carrier.global_position):
			lower_view()
			caption.text="RK-L3  |  Sube con %d bolsas; las ruedas siguen la pendiente" % carrier.cargo.size()
			if carrier.cargo.size()==5:hit_full=true
		elif is_instance_valid(owner) and owner==collector:
			top_view()
			caption.text="RK-C  |  Baja por la escalera, sin entrar por el costado"
		elif is_instance_valid(owner) and owner==combat:
			top_view()
			caption.text="RK-T  |  Espera su turno y cruza el mismo carril"
		else:
			top_view()
			caption.text="PASO COMPARTIDO  |  Los ayudantes se alternan sin atascarse"
		if hit_full and carrier.global_position.y>-.20:
			full_ascent=true
			top_view()
			caption.text="CARGA COMPLETA  |  Cinco bolsas suben sin atravesar las barandillas"
			hold+=1
			if hold>24 and descending_seen[1] and descending_seen[2]:break
		await ticks(1)
	assert(hit_full and full_ascent and max_simultaneous==1 and descending_seen[1] and descending_seen[2])
	print("RK STAIRS SHOWCASE exact real slope max robots=",max_simultaneous," full ascent=",full_ascent," collector/combat=",descending_seen," waits=",nav.stair_wait_count)
	get_tree().quit(0)
