extends Node
# Native Movie Writer: isolated setup cuts between actual room shots; the
# featured rats use their real colliders, gravity, AI controller, and combat.
const Mission=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
func _ready()->void:call_deferred("run")
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
func check(ok:bool,label:String)->void:
	checks+=1;print("RAT_JUMP_MOVIE_CHECK ",ok," ",label)
	if not ok:fails+=1
func frame_label(label:String)->void:
	print(label," process_frame=",Engine.get_process_frames()," rendered_frame=",Engine.get_frames_drawn())
func aim(at:Vector3)->void:
	var p:RKPlayer=game.player
	var d:=at-p.camera.global_position
	p.rotation.y=atan2(-d.x,-d.z)
	p.pitch=atan2(d.y,Vector2(d.x,d.z).length())
	p.pivot.rotation.x=p.pitch
func make_rat(type:String,point:Vector3)->RKRat:
	var r:=RKRat.new()
	game.world.add_child(r)
	r.position=point
	r.setup(type,game.stage,game.player,1.0)
	r.add_to_group("rats")
	r.eliminated.connect(game.on_rat_eliminated)
	r.bite.connect(game.player.damage)
	game.active_rats+=1
	r.rng.seed=21
	r.set_physics_process(false)
	return r
func show_leap(r:RKRat,label:String,down:bool)->void:
	check(r.vertical.choose(game.player.global_position,label),"planned on actual "+label)
	r.set_physics_process(true)
	var landed:=false
	for i in 140:
		await ticks(1)
		if r.vertical.state==r.vertical.State.PERCH:
			landed=true;r.vertical.timer=1.5;break
	check(landed,"landed on real "+label)
	r.vertical.timer=2.0
	for i in 35:
		# Pause the decision only; real support and hitbox remain alive.
		if r.vertical.state!=r.vertical.State.PERCH:break
		r.vertical.timer=1.0
		await ticks(1)
	if down:
		if r.vertical.state==r.vertical.State.PERCH:r.vertical.start_down()
		await ticks(82)
		check(r.vertical.downs>0,"jumped back to real floor")
	r.set_physics_process(false)
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=1;Profile.touch=false;Profile.equipped_weapon="broom"
	game=load("res://main.tscn").instantiate();add_child(game)
	await get_tree().process_frame
	game.mode=0;game.duration=180;game.start_match()
	await Mission.arrival(game)
	game.mode=1
	for r in get_tree().get_nodes_in_group("rats"):
		r.set_physics_process(false)
		r.position=Vector3(2.5,RKBasement.FLOOR_Y,2) if r.basement_level else Vector3(-12,0,-10)
	var p:RKPlayer=game.player
	p.global_position=Vector3(-5.7,0,-3.95)
	aim(Vector3(-7.55,.66,-5.2))
	var bed:=make_rat("common",Vector3(-7.55,0,-4.20))
	await ticks(10)
	frame_label("RAT_JUMP_CLIP_START")
	await ticks(24)
	await show_leap(bed,"cama",true)
	await ticks(20)
	frame_label("RAT_JUMP_SHOT_SOFA")
	p.global_position=Vector3(-9.45,0,3.72)
	aim(Vector3(-8.15,.85,4.15))
	var sofa:=make_rat("fast",Vector3(-8.512,0,3.197))
	await ticks(12)
	await show_leap(sofa,"sofa",false)
	aim(sofa.global_position+Vector3.UP*.15)
	await ticks(12)
	p.cooldown=0.0;p.attack()
	await ticks(30)
	check(sofa.dead and game.cleanup.records.has(sofa.get_instance_id()),"actual attack on sofa")
	if sofa.dead:
		check(game.cleanup.collect(sofa.get_instance_id()),"actual elevated pickup")
	await ticks(28)
	frame_label("RAT_JUMP_SHOT_TABLE")
	p.global_position=Vector3(-5.65,0,2.0)
	aim(Vector3(-7.25,.45,2.9))
	var mouse:=make_rat("mouse",Vector3(-7.25,0,2))
	await ticks(12)
	await show_leap(mouse,"mesa_sala",true)
	await ticks(30)
	frame_label("RAT_JUMP_CLIP_END")
	print("RK RAT JUMP MOVIE ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
