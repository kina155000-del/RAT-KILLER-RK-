extends Node
## Native movie-writer review. Run this test scene with --fixed-fps 30
## --write-movie <clip.avi>; RK_REVIEW_MODE=overview or rats.
## Uses actual game stage/camera and real physics; no synthesized video frames.
var game: Node
var stage: RKHouse
var p: RKPlayer
var camera: Camera3D
var fps:=30
var mode:="overview"
var segments: Array[Dictionary]=[]
var frame:=0
var count:=0
var busy:=false
var started:=false
var clip_index:=-1
var rat: RKRat
var rat_crossed:=false
var bed_hidden:=false
var sofa_hidden:=false
var reverse_rat_crossed:=false
var reverse_mouse_crossed:=false
var mouse_crossed:=false
var camera_collisions:=0

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	Engine.max_physics_steps_per_frame=2
	mode=OS.get_environment("RK_REVIEW_MODE") if OS.has_environment("RK_REVIEW_MODE") else "overview"
	fps=clampi(int(OS.get_environment("RK_REVIEW_FPS")),1,60) if OS.has_environment("RK_REVIEW_FPS") else 30
	Profile.quality=1
	Profile.touch=false
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.mode=0
	game.start_match()
	# Actual production arrival logic and signal, advanced in exact 60Hz steps.
	game.vehicle.set_process(false)
	for i in 210:
		if game.state!="arrival":break
		game.vehicle._process(1.0/60.0)
	assert(game.state=="playing")
	stage=game.stage
	p=game.player
	p.suspend()
	p.collision_layer=0;p.collision_mask=0
	game.hud_root.hide()
	for other in get_tree().get_nodes_in_group("rats"):
		other.position=Vector3(-12.8,0,-11.9)
		other.set_physics_process(false)
	for value in stage.doors.values():
		value.target_open=true
		for i in 30:value.update_motion(1.0/60.0)
	camera=Camera3D.new()
	camera.name="HouseReviewCamera"
	camera.fov=75;camera.near=.06
	game.world.add_child(camera)
	camera.make_current()
	if mode=="arches":
		segments=[
			{"id":"hole_rat","duration":2.5,"a":Vector3(-8.77,.53,1.48),"b":Vector3(-8.93,.42,1.24),"look_a":Vector3(-9.2,.22,0),"look_b":Vector3(-9.2,.20,.06)},
			{"id":"hole_rat_reverse","duration":2.5,"a":Vector3(-8.81,.48,-1.53),"b":Vector3(-8.95,.38,-1.28),"look_a":Vector3(-9.2,.21,0),"look_b":Vector3(-9.2,.19,-.06)},
			{"id":"hole_mouse","duration":2.5,"a":Vector3(1.38,.36,-6.37),"b":Vector3(1.14,.28,-6.55),"look_a":Vector3(0,.12,-6.8),"look_b":Vector3(.03,.12,-6.8)},
			{"id":"hole_mouse_reverse","duration":2.5,"a":Vector3(-1.4,.35,-6.40),"b":Vector3(-1.16,.28,-6.56),"look_a":Vector3(0,.12,-6.8),"look_b":Vector3(-.04,.10,-6.8)}
		]
	elif mode=="rats":
		# Two true traversal demonstrations, bed and newly accessible sofa refuge.
		segments=[
			{"id":"hole_rat","duration":2.5,"a":Vector3(-8.7,.65,1.78),"b":Vector3(-8.9,.48,1.48),"look_a":Vector3(-9.2,.24,0),"look_b":Vector3(-9.2,.22,.15)},
			{"id":"hole_mouse","duration":2.5,"a":Vector3(1.65,.49,-6.3),"b":Vector3(1.25,.40,-6.5),"look_a":Vector3(0,.15,-6.8),"look_b":Vector3(.1,.15,-6.8)},
			{"id":"bed","duration":4.0,"a":Vector3(-6.1,.48,-4.65),"b":Vector3(-7.45,.30,-4.40),"look_a":Vector3(-7.55,.23,-5.42),"look_b":Vector3(-7.55,.23,-6.05)},
			{"id":"sofa_hide","duration":3.5,"a":Vector3(-6.02,.40,3.92),"b":Vector3(-6.03,.23,4.13),"look_a":Vector3(-7.5,.27,4.4),"look_b":Vector3(-7.5,.24,4.62)}
		]
	else:
		# Real in-engine camera rails with intentional cuts at room boundaries.
		segments=[
			{"id":"fachada_lateral","duration":2.5,"a":Vector3(12.4,2.65,11.5),"b":Vector3(11.8,2.55,10.7),"look_a":Vector3(2.5,1.7,-.5),"look_b":Vector3(3.5,1.7,1.0)},
			{"id":"exterior","duration":2.5,"a":Vector3(0,1.66,11.4),"b":Vector3(0,1.64,7.3),"look_a":Vector3(0,1.48,6),"look_b":Vector3(0,1.44,4.8)},
			{"id":"vestibulo","duration":2.2,"a":Vector3(0,1.57,5.25),"b":Vector3(-2.25,1.57,5.15),"look_a":Vector3(0,1.32,4.25),"look_b":Vector3(-6.2,1.1,3.8)},
			{"id":"sala","duration":3.0,"a":Vector3(-3.15,1.58,2.6),"b":Vector3(-3.7,1.58,1.4),"look_a":Vector3(-7.4,.95,3.2),"look_b":Vector3(-7.6,1.0,3.8)},
			{"id":"sala_detalle","duration":2.4,"a":Vector3(-4.2,1.24,2.65),"b":Vector3(-5.45,1.26,2.15),"look_a":Vector3(-7.42,.64,4.55),"look_b":Vector3(-7.25,.68,3.4)},
			{"id":"cocina","duration":3.0,"a":Vector3(2.7,1.58,2.0),"b":Vector3(3.7,1.58,3.5),"look_a":Vector3(7.6,1.05,3.2),"look_b":Vector3(9.0,1.05,4.4)},
			{"id":"cocina_detalle","duration":2.0,"a":Vector3(7.0,1.40,2.8),"b":Vector3(7.22,1.38,4.3),"look_a":Vector3(9.1,1.04,3.95),"look_b":Vector3(9.15,1.10,5.1)},
			{"id":"dormitorio","duration":3.0,"a":Vector3(-4.9,1.58,-1.45),"b":Vector3(-5.6,1.58,-3.6),"look_a":Vector3(-7.55,1.0,-6.25),"look_b":Vector3(-7.55,.95,-6.25)},
			{"id":"cama_detalle","duration":2.3,"a":Vector3(-6.05,1.22,-4.65),"b":Vector3(-6.18,1.20,-5.05),"look_a":Vector3(-7.55,.87,-6.2),"look_b":Vector3(-7.55,.82,-6.65)},
			{"id":"lavanderia","duration":3.0,"a":Vector3(3.7,1.58,-1.5),"b":Vector3(4.5,1.58,-3.8),"look_a":Vector3(8.85,1.0,-4.25),"look_b":Vector3(8.85,1.1,-4.25)},
			{"id":"lavanderia_detalle","duration":2.0,"a":Vector3(6.15,1.28,-2.65),"b":Vector3(6.45,1.15,-2.65),"look_a":Vector3(8.2,.58,-4.25),"look_b":Vector3(8.9,.62,-4.25)},
			{"id":"bodega","duration":2.6,"a":Vector3(4.7,1.58,-6.6),"b":Vector3(6.4,1.58,-7.1),"look_a":Vector3(8.8,1.0,-7.15),"look_b":Vector3(9.1,1.0,-7.15)}
		]
	var duration:=0.0
	for segment in segments:duration+=float(segment.duration)
	count=ceili(duration*fps)
	started=true
	print("RK HOUSE PREVIEW START mode=",mode," seconds=",duration," fps=",fps," frames=",count," draw_frame=",Engine.get_frames_drawn()," process_frame=",Engine.get_process_frames())

func _new_rat(id: String,from: Vector3,to: Vector3,passage: bool) -> void:
	if is_instance_valid(rat):rat.queue_free()
	rat=RKRat.new()
	game.world.add_child(rat)
	rat.position=from
	rat.setup(id,stage,p,1.0)
	rat.add_to_group("rats")
	rat.refuge_path.assign(stage.rat_navigation.route(from,to,float(rat.data.size)))
	rat.refuge_point=to
	rat.refuge_id="actual_review"
	rat.refuge_is_passage=passage
	rat.hide_cooldown=20.0
	print("RK review actual rat route ",id," ",from," -> ",to," points=",rat.refuge_path.size())

func _process(_delta: float) -> void:
	if not started:return
	if frame>=count:
		started=false
		var pass_check:=camera_collisions==0 and (mode!="rats" or (rat_crossed and mouse_crossed and bed_hidden and sofa_hidden)) and (mode!="arches" or (rat_crossed and mouse_crossed and reverse_rat_crossed and reverse_mouse_crossed))
		print("RK HOUSE PREVIEW END mode=",mode," frames=",frame," camera_collisions=",camera_collisions," rat=",rat_crossed," mouse=",mouse_crossed," bed=",bed_hidden," sofa=",sofa_hidden," reverse_rat=",reverse_rat_crossed," reverse_mouse=",reverse_mouse_crossed," result=",("PASS" if pass_check else "FAIL")," draw_frame=",Engine.get_frames_drawn()," process_frame=",Engine.get_process_frames())
		get_tree().quit(0 if pass_check else 1)
		return
	var local_time:=float(frame)/float(fps)
	var index:=0
	while index<segments.size()-1 and local_time>=float(segments[index].duration):
		local_time-=float(segments[index].duration)
		index+=1
	var seg: Dictionary=segments[index]
	if index!=clip_index:
		clip_index=index
		print("RK review segment ",seg.id," frame=",frame)
		match seg.id:
			"hole_rat":
				var hole: Dictionary=stage.rat_passages[0]
				_new_rat("common",hole.a,hole.b,true)
			"hole_mouse":
				var hole: Dictionary=stage.rat_passages[2]
				_new_rat("mouse",hole.a,hole.b,true)
			"hole_rat_reverse":
				var hole: Dictionary=stage.rat_passages[0]
				_new_rat("common",hole.b,hole.a,true)
			"hole_mouse_reverse":
				var hole: Dictionary=stage.rat_passages[2]
				_new_rat("mouse",hole.b,hole.a,true)
			"bed":
				_new_rat("common",Vector3(-7.55,0,-4.65),stage.rat_hideouts[0].point,false)
			"sofa_hide":
				_new_rat("common",Vector3(-7.5,0,3.9),Vector3(-7.5,0,4.6),false)
	var t:=smoothstep(0.0,1.0,clampf(local_time/float(seg.duration),0,1))
	camera.global_position=(seg.a as Vector3).lerp(seg.b,t)
	camera.look_at((seg.look_a as Vector3).lerp(seg.look_b,t),Vector3.UP)
	p.global_position=Vector3(camera.global_position.x,0,camera.global_position.z)
	var q:=PhysicsPointQueryParameters3D.new()
	q.position=camera.global_position;q.collision_mask=1
	if not stage.get_world_3d().direct_space_state.intersect_point(q,1).is_empty():camera_collisions+=1
	if is_instance_valid(rat):
		if seg.id=="hole_rat" and rat.position.z>0.55:rat_crossed=true
		if seg.id=="hole_mouse" and rat.position.x>0.55:mouse_crossed=true
		if seg.id=="hole_rat_reverse" and rat.position.z<-.55:reverse_rat_crossed=true
		if seg.id=="hole_mouse_reverse" and rat.position.x<-.55:reverse_mouse_crossed=true
		if seg.id=="bed" and rat.hiding:bed_hidden=true
		if seg.id=="sofa_hide" and rat.hiding:sofa_hidden=true
	frame+=1
