extends Node
const Mission=preload("res://tests/mission_helper.gd")
var game: Node
var stage: RKHouse
var p: RKPlayer
var checks:=0
var failures:=0
func ck(ok: bool,message: String) -> void:
	checks+=1
	if ok:print("PASS: ",message)
	else:
		failures+=1
		push_error("FAIL: "+message)
func _ready() -> void:call_deferred("run")
func ticks(n: int=4) -> void:
	for i in n:await get_tree().physics_frame
func ray(a: Vector3,b: Vector3) -> Dictionary:
	return stage.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1))
func make_rat(species: String,point: Vector3) -> RKRat:
	var r:=RKRat.new()
	game.world.add_child(r)
	r.position=point
	r.setup(species,stage,p,1.0)
	r.add_to_group("rats")
	return r
func command_rat(r: RKRat,dest: Vector3,id: String,passage: bool) -> bool:
	var route:=stage.rat_navigation.route(r.position,dest,float(r.data.size))
	r.refuge_path.assign(route)
	r.refuge_point=dest
	r.refuge_id=id
	r.refuge_is_passage=passage
	r.hide_cooldown=20.0
	return not route.is_empty()
func run() -> void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_house_qa"):
		get_tree().quit(2);return
	Profile.quality=0
	Profile.touch=false
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_match()
	await Mission.arrival(game)
	stage=game.stage
	p=game.player
	p.position=Vector3(0,0.1,10)
	for r in get_tree().get_nodes_in_group("rats"):
		r.position=Vector3(-12.5,0,-11.8)
		r.set_physics_process(false)
	await ticks()
	ck(RKHouse.HALF_WIDTH*2>20.0 and RKHouse.FRONT_Z-RKHouse.REAR_Z>14.5 and stage.doors.size()==9,"larger real footprint and fifth-room door")
	ck(stage.room_lights.size()==10 and stage.room_lights.has("bodega") and stage.room_lights.has("sotano"),"fifth room and cellar have independent lights")
	ck(stage.clear_at(Vector3(0,0,4.25)) and stage.clear_at(Vector3(-2.25,0,4.85)) and stage.clear_at(Vector3(1.95,0,3.35)),"vestibule has two side routes and solid central wall")
	ck(stage.clear_at(Vector3(3.1,0,-6.6)) and stage.clear_at(Vector3(-7.65,0,-5.4)),"new rear area is actual supported and clear floor")
	ck(stage.rat_passages.size()==4 and stage.rat_hideouts.size()>=11,"four smaller real passages and eight refuge anchors")
	ck(stage.windows.size()==10,"eight realized front, side and rear windows")
	for item in stage.windows:
		var pane: MeshInstance3D=item.glass
		var center: Vector3=item.center
		var normal: Vector3=item.normal
		var mat: StandardMaterial3D=pane.material_override
		ck(is_instance_valid(pane) and mat.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA and mat.albedo_color.a<0.25,"transparent framed pane "+str(item.id))
		ck(not ray(center-normal*.34,center+normal*.34).is_empty(),"solid physical window glass "+str(item.id))

	for hole in stage.rat_passages:
		var a: Vector3=hole.a
		var b: Vector3=hole.b
		a.y=0.12;b.y=0.12
		ck(ray(a,b).is_empty(),"low ray passes genuine hole: "+str(hole.id))
		a.y=1.0;b.y=1.0
		ck(not ray(a,b).is_empty(),"upper masonry physically blocks: "+str(hole.id))
		ck(float(hole.width)<=0.60 and float(hole.height)<=0.40,"discreet smaller opening dimensions "+str(hole.id))
		var center: Vector3=hole.center
		var across: Vector3=(hole.b-hole.a).normalized()
		var lateral:=across.cross(Vector3.UP)
		var crest:=center+Vector3.UP*float(hole.height)*.92
		var corner:=crest+lateral*float(hole.width)*.46
		ck(ray(crest-across*.6,crest+across*.6).is_empty() and ray(crest+across*.6,crest-across*.6).is_empty(),"open physical arch crown both ways "+str(hole.id))
		ck(not ray(corner-across*.6,corner+across*.6).is_empty() and not ray(corner+across*.6,corner-across*.6).is_empty(),"curved upper corner is solid masonry both ways "+str(hole.id))
		ck(stage.rat_clear_at(center,float(RKRules.SPECIES.mouse.size)),"mouse collision fits "+str(hole.id))
		if hole.height<0.30:
			ck(not stage.rat_clear_at(center,float(RKRules.SPECIES.common.size)),"normal rat cannot fit narrow mouse hole")
		else:
			ck(stage.rat_clear_at(center,float(RKRules.SPECIES.common.size)) and not stage.rat_clear_at(center,float(RKRules.SPECIES.tank.size)) and not stage.rat_clear_at(center,1.16),"standard rat fits; tank and old mutant dimensions remain blocked")
		ck(not stage.clear_at(center),"generic body/trap map never treats hole as player doorway")
	# Closed ordinary door forces height-aware route via adjacent wall opening.
	var door: RKDoor=stage.doors.dormitorio
	door.target_open=false
	await ticks(45)
	var passage: Dictionary=stage.rat_passages[1]
	var from:Vector3=passage.a
	var goal:Vector3=passage.b
	var path:=stage.rat_navigation.route(from,goal,float(RKRules.SPECIES.common.size))
	ck(not path.is_empty(),"cached route finds valid floor path through hole beside closed door")
	var common:=make_rat("common",passage.a)
	common.set_physics_process(false)
	await ticks(2)
	ck(command_rat(common,passage.b,"test_passage",true),"actual rat accepts route")
	common.set_physics_process(true)
	var crossed:=false
	for i in 95:
		await ticks(1)
		if common.position.distance_to(passage.b)<.35:crossed=true;break
	ck(crossed,"common rat physically traverses thick wall opening")
	common.queue_free()
	await ticks(2)
	for passage_index in [2,3]:
		var other_hole: Dictionary=stage.rat_passages[passage_index]
		var other_rat:=make_rat("common",other_hole.a)
		other_rat.set_physics_process(false)
		await ticks(2)
		ck(command_rat(other_rat,other_hole.b,"test_"+str(other_hole.id),true),"route through smaller "+str(other_hole.id))
		other_rat.set_physics_process(true)
		var reached:=false
		for i in 110:
			await ticks(1)
			if other_rat.position.distance_to(other_hole.b)<.35:reached=true;break
		ck(reached,"real common rat crosses smaller "+str(other_hole.id))
		other_rat.queue_free()
		await ticks(2)
	var mouse_hole: Dictionary=stage.rat_passages[0]
	var mouse:=make_rat("mouse",mouse_hole.a)
	mouse.set_physics_process(false)
	await ticks(2)
	ck(command_rat(mouse,mouse_hole.b,"test_mouse",true),"actual mouse accepts narrow passage route")
	mouse.set_physics_process(true)
	var mouse_crossed:=false
	for i in 95:
		await ticks(1)
		if mouse.position.distance_to(mouse_hole.b)<.35:mouse_crossed=true;break
	ck(mouse_crossed and absf(mouse.position.z-float(mouse_hole.center.z))<0.55,"mouse physically traverses smaller hole")
	mouse.queue_free()
	await ticks(2)
	for reverse_hole in stage.rat_passages:
		var species: String="mouse" if reverse_hole.height<.30 else "common"
		var reverse_rat:=make_rat(species,reverse_hole.b)
		reverse_rat.set_physics_process(false)
		await ticks(2)
		ck(command_rat(reverse_rat,reverse_hole.a,"reverse_"+str(reverse_hole.id),true),"reverse route "+str(reverse_hole.id))
		reverse_rat.set_physics_process(true)
		var reverse_crossed:=false
		for i in 125:
			await ticks(1)
			if reverse_rat.position.distance_to(reverse_hole.a)<.35:reverse_crossed=true;break
		ck(reverse_crossed,"actual reverse traversal through curved arch "+str(reverse_hole.id))
		reverse_rat.queue_free()
		await ticks(2)
	# Repeat each real passage from off-axis starting points, without setting
	# the body's heading or teleporting along the path; the rat aligns itself.
	for hole in stage.rat_passages:
		var species: String="mouse" if hole.height<.30 else "common"
		var axis: Vector3=(hole.b-hole.a).normalized()
		var lateral:=axis.cross(Vector3.UP)
		for offset in [-.10,.10]:
			for reverse in [false,true]:
				var start: Vector3=hole.b if reverse else hole.a
				var offset_goal: Vector3=hole.a if reverse else hole.b
				var spawn:=start+lateral*float(offset)
				var species_size: float=RKRules.SPECIES[species].size
				# Do not instantiate inside furniture: the original sala mouth is
				# close to a bookcase. Test that same lateral offset at the first
				# clear position towards the real hole if needed.
				for attempt in 5:
					if stage.rat_clear_at(spawn,species_size):break
					spawn+=(offset_goal-start).normalized()*.05
				ck(stage.rat_clear_at(spawn,species_size),"valid off-axis spawn "+str(hole.id)+" offset="+str(offset)+" reverse="+str(reverse))
				var off_axis_rat:=make_rat(species,spawn)
				# Suspend just the setup tick, then command a genuine route from the
				# requested offset, preventing random pre-test wander.
				off_axis_rat.set_physics_process(false)
				await ticks(2)
				var has_path:=command_rat(off_axis_rat,offset_goal,"offset_"+str(hole.id),true)
				var centered: bool=off_axis_rat.refuge_path.size()>=2 and stage.rat_navigation.passage_alignment(off_axis_rat.refuge_path[-2],off_axis_rat.refuge_path[-1])
				off_axis_rat.set_physics_process(true)
				var reached:=false
				for i in 125:
					await ticks(1)
					if off_axis_rat.position.distance_to(offset_goal)<.35:reached=true;break
				ck(has_path and centered and reached,"real self-aligned arch crossing "+str(hole.id)+" offset="+str(offset)+" reverse="+str(reverse))
				off_axis_rat.queue_free()
				await ticks(2)
	var bed: Dictionary=stage.rat_hideouts[0]
	ck(is_equal_approx(float(bed.height),0.44) and stage.rat_clear_at(bed.point,float(RKRules.SPECIES.common.size)) and stage.rat_clear_at(bed.point,float(RKRules.SPECIES.mutant.size)) and not stage.rat_clear_at(bed.point,float(RKRules.SPECIES.tank.size)),"smaller common and mutant fit low bed, tank remains blocked")
	ck(ray(Vector3(-5.95,.30,-.80),Vector3(-7.35,.30,-.80)).is_empty() and not ray(Vector3(-5.95,.50,-.80),Vector3(-7.35,.50,-.80)).is_empty(),"actual low bed opening and solid frame")
	var small:=make_rat("common",Vector3(-5.95,0,-.80))
	await ticks(2)
	ck(command_rat(small,bed.point,"cama",false),"route reaches lowered bed underside")
	for i in 110:
		await ticks(1)
		if small.hiding:break
	ck(small.hiding and small.position.distance_to(bed.point)<0.45,"actual rat moves underneath bed and hides")
	ck(small.visible and small.collision_layer==4 and stage.rat_clear_at(bed.point,float(RKRules.SPECIES.common.size)) and not stage.clear_at(bed.point),"hidden rat remains physical, visible, hittable; bed blocks player")
	var hp:=small.hp
	small.hit(1)
	ck(small.hp==hp-1 and not small.hiding,"hiding never creates invulnerability")
	small.queue_free()
	var natural:=make_rat("common",Vector3(-5.95,0,-.80))
	p.position=Vector3(-4.7,0.1,-1.1)
	await ticks(2)
	# Use the same automatic threat behavior rather than assigning a synthetic route.
	natural.hide_cooldown=0;natural.route_clock=0
	for i in 120:
		await ticks(1)
		if natural.hiding:break
	ck(natural.hiding and natural.refuge_id=="cama","fleeing rat independently chooses real nearby cover")
	natural.queue_free()
	# Real additional shelter geometry and routes, not merely extra destinations.
	for fixture in [{"id":"sofa","from":Vector3(-7.8,0,3.7),"point":Vector3(-9.03,0,3.70),"bottom":0.40},{"id":"mueble_tv","from":Vector3(-3.15,0,2.65),"point":Vector3(-2.25,0,2.65),"bottom":0.41}]:
		var start: Vector3=fixture.from
		var point: Vector3=fixture.point
		ck(ray(start+Vector3.UP*0.30,point+Vector3.UP*0.30).is_empty() and not ray(start+Vector3.UP*0.55,point+Vector3.UP*0.55).is_empty(),"floor remains open beneath actual overhead "+str(fixture.id))
		var mutant_fits:=stage.rat_clear_at(point,float(RKRules.SPECIES.mutant.size))
		ck(stage.rat_clear_at(point,float(RKRules.SPECIES.common.size)) and mutant_fits==(fixture.id!="sofa") and not stage.rat_clear_at(point,float(RKRules.SPECIES.tank.size)) and not stage.clear_at(point),"actual smaller classes respect sofa posts and TV cover "+str(fixture.id))
		var shelter_rat:=make_rat("common",start)
		await ticks(2)
		ck(command_rat(shelter_rat,point,fixture.id,false),"route to new cover "+str(fixture.id))
		for i in 110:
			await ticks(1)
			if shelter_rat.hiding:break
		ck(shelter_rat.hiding and shelter_rat.position.distance_to(point)<.45,"physical rat hides beneath "+str(fixture.id))
		shelter_rat.queue_free()
		await ticks(2)
	ck(stage.rat_clear_at(Vector3(-9.83,0,3.7),float(RKRules.SPECIES.common.size)),"behind wider sofa remains genuine rodent hideout")
	ck(stage.rat_clear_at(Vector3(-4.95,0,.55),float(RKRules.SPECIES.common.size)),"writing desk underside is traversable")
	var shelf:=Vector3(3.15,0,-8.15)
	ck(ray(Vector3(4.2,0.35,-8.15),shelf+Vector3(0,0.35,0)).is_empty() and not ray(Vector3(4.2,.54,-8.15),shelf+Vector3(0,.54,0)).is_empty(),"entry bench has real low crawl clearance")
	var safe:=true
	for i in 120:
		var spot:=stage.spawn_point(Vector3(0,0,16.05),0.35,false)
		safe=safe and stage.clear_at(spot,0.35) and spot.x>=-9.9 and spot.x<=9.9 and spot.z>=-8.3 and spot.z<=5.5
	ck(safe,"expanded room spawning stays clear of all obstacles")
	ck(not stage.clear_at(Vector3(0,0,16)),"rodents cannot navigate to vehicle road bay")
	ck(stage.rat_navigation.grids.size()<=4,"shared navigation cache bounded per rodent size")
	await Mission.depart(game)
	print("RK HOUSE REMASTER: ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
