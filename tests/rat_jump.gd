extends Node
const Mission=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
func _ready()->void:call_deferred("run")
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:fails+=1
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
	return r
func jump_case(type:String,point:Vector3,label:String)->RKRat:
	var r:=make_rat(type,point)
	var p:RKPlayer=game.player
	var chosen:=r.vertical.choose(p.global_position,label)
	check(chosen,type+" selects "+label+" via actual shape-clear path")
	if not chosen:
		print("ANCHORS ",r.vertical.surfaces()," pos=",point)
		r.set_physics_process(false)
		return r
	var max_y:=r.position.y
	var seen_air:=false
	var support_ok:=true
	for i in 160:
		await ticks(1)
		seen_air=seen_air or r.vertical.state==r.vertical.State.AIR
		max_y=maxf(max_y,r.position.y)
		if r.vertical.state==r.vertical.State.PERCH:break
		support_ok=support_ok and r.position.y>=r.vertical.floor_y()-.04
	check(seen_air and max_y>r.vertical.landing.y,mstr(type,label,"physics arc above real top"))
	check(support_ok and r.vertical.state==r.vertical.State.PERCH and absf(r.position.y-r.vertical.landing.y)<.08,mstr(type,label,"landed on actual solid top"))
	print("LAND ",r.position," target=",r.vertical.landing," max=",max_y," fail=",r.vertical.failed_jumps)
	return r
func mstr(type:String,label:String,desc:String)->String:return type+" "+label+" "+desc
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0;Profile.touch=false;Profile.equipped_weapon="broom"
	game=load("res://main.tscn").instantiate();add_child(game)
	await get_tree().process_frame
	game.mode=0;game.duration=180;game.start_match()
	await Mission.arrival(game)
	game.mode=1
	for r in get_tree().get_nodes_in_group("rats"):
		r.set_physics_process(false)
		r.position=Vector3(2.5,RKBasement.floor_y(),2) if r.basement_level else Vector3(-12,0,-10)
	game.player.global_position=Vector3(-4.6,0,-1.2)
	await ticks(3)
	var bed:=await jump_case("common",Vector3(-5.65,0,-.85),"cama")
	if bed.vertical.state==bed.vertical.State.PERCH:
		check(bed.vertical.start_down(),"bed jump down shape checked")
		await ticks(100)
		check(bed.vertical.downs==1 and absf(bed.position.y)<.06,"bed returns to actual ground")
	bed.set_physics_process(false)
	game.player.global_position=Vector3(-4.4,0,3.65)
	await ticks(3)
	var sofa:=await jump_case("fast",Vector3(-7.65,0,3.7),"sofa")
	sofa.set_physics_process(false)
	if sofa.vertical.state==sofa.vertical.State.PERCH:
		var p:RKPlayer=game.player
		p.global_position=Vector3(-7.86,0,3.7)
		await ticks(3)
		var aim:=sofa.global_position+Vector3(0,.23*float(sofa.data.size),0)-p.camera.global_position
		p.rotation.y=atan2(-aim.x,-aim.z);p.pitch=atan2(aim.y,Vector2(aim.x,aim.z).length());p.pivot.rotation.x=p.pitch
		await ticks(2)
		var id:=sofa.get_instance_id()
		p.cooldown=0.0
		p.attack()
		await ticks(2)
		check(sofa.dead and game.cleanup.records.has(id),"actual player attack hits elevated rat")
		if game.cleanup.records.has(id):
			check(float(game.cleanup.records[id].position.y)>.65,"corpse/stain remains on real sofa")
			check(game.cleanup.collect(id),"elevated corpse collectible from actual floor")

	var table:=await jump_case("mouse",Vector3(-5.02,0,3.65),"mesa_sala")
	table.set_physics_process(false)
	var tank:=make_rat("tank",Vector3(-5.65,0,-.85))
	check(not tank.vertical.choose(game.player.global_position,"cama"),"heavy tank cannot jump bed height")
	tank.set_physics_process(false)
	# A natural threat reaction must independently choose a jump rather than
	# rely solely on the explicit deterministic demonstration API above.
	game.player.global_position=Vector3(-4.5,0,-1.0)
	await ticks(3)
	var natural:=make_rat("fast",Vector3(-5.65,0,-.85))
	natural.vertical.cooldown=0.0
	natural.rng.seed=1
	# A seeded rat's own decision still reacts to real threat location.
	await ticks(120)
	check(natural.vertical.jumps>0,"natural threat AI chooses a physical furniture jump")
	natural.set_physics_process(false)

	print("RK RAT JUMP ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
