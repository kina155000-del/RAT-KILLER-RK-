extends Node
const Mission=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
func _ready()->void:call_deferred("run")
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
	await get_tree().process_frame
func check(ok:bool,msg:String)->void:
	checks+=1
	if ok:print("PASS ",msg)
	else:
		fails+=1
		push_error("FAIL: "+msg)
func press(code:Key,down:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=code;e.pressed=down
	Input.parse_input_event(e)
	await ticks(2)
func tap(code:Key)->void:
	await press(code,true);await press(code,false)
func walk(yaw:float,n:int)->void:
	game.player.rotation.y=yaw
	await press(KEY_W,true);await ticks(n);await press(KEY_W,false)
func aim(target:Vector3)->void:
	var p:RKPlayer=game.player
	var diff:=target-p.camera.global_position
	p.rotation.y=atan2(-diff.x,-diff.z)
	p.pitch=atan2(diff.y,Vector2(diff.x,diff.z).length())
	p.pivot.rotation.x=p.pitch
	await ticks(2)
func rat(id:String,where:Vector3)->RKRat:
	var r:=RKRat.new()
	game.world.add_child(r)
	r.position=where
	r.setup(id,game.stage,game.player,1.0)
	r.add_to_group("rats")
	r.eliminated.connect(game.on_rat_eliminated)
	r.bite.connect(game.player.damage)
	game.active_rats+=1
	r.set_physics_process(false)
	return r
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0;Profile.touch=false;Profile.equipped_weapon="broom"
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	check(game.stage.basement==null and game.stage.room_lights.is_empty(),"lightweight lobby loads no house")
	game.mode=0
	game.duration=180
	game.start_match()
	await Mission.arrival(game)
	var p:RKPlayer=game.player
	var b:RKBasement=game.stage.basement
	check(is_instance_valid(b) and game.stage.room_lights.size()==10,"actual basement + seventh circuit present")
	# The distant decorative grass is also split, rather than leaving a
	# floating render-only sheet across an otherwise traversable aperture.
	var visual_aperture_clear:=true
	var grass_instances:=0
	for batch in game.stage.get_node("DecoracionEstatica").get_children():
		if not batch is MultiMeshInstance3D or not batch.name.begins_with("Avenida"):continue
		var mat:StandardMaterial3D=batch.material_override as StandardMaterial3D
		if mat==null or mat.albedo_texture==null or not mat.albedo_texture.resource_path.ends_with("garden_grass.png"):continue
		for i in batch.multimesh.instance_count:
			var tx:Transform3D=batch.multimesh.get_instance_transform(i)
			var scale_v:=tx.basis.get_scale()
			var footprint:=Rect2(Vector2(tx.origin.x-scale_v.x*.5,tx.origin.z-scale_v.z*.5),Vector2(scale_v.x,scale_v.z))
			visual_aperture_clear=visual_aperture_clear and not footprint.intersects(RKBasement.aperture())
			grass_instances+=1
	check(visual_aperture_clear and grass_instances==4,"decorative street grass has a real render opening for stairs")
	check(RKBasement.stair_x1()-RKBasement.stair_x0()<4.1 and rad_to_deg(atan(RKBasement.depth()/(RKBasement.stair_x1()-RKBasement.stair_x0())))>38.0 and RKBasement.aperture().position.x>4.9 and RKBasement.aperture().position.y>-8.55 and RKBasement.aperture().end.y<-5.8,"compact corner stairs with steep walkable angle")
	check(b.perches.size()>=19 and b.hideouts.size()>=5,"substantial clutter and genuine open hiding spaces")
	var low:=0
	var upper:=0
	var floors_ok:=true
	var lower_move:Dictionary={}
	for r in get_tree().get_nodes_in_group("rats"):
		if r.basement_level:
			low+=1
			floors_ok=floors_ok and absf(r.position.y-RKBasement.floor_y())<.05
			lower_move[r.get_instance_id()]=r.position
		else:
			upper+=1
			floors_ok=floors_ok and absf(r.position.y)<.05 and not b.is_stair(r.position)
	check(low==11 and upper==9 and game.active_rats==20 and floors_ok,"55% downstairs, population preserved, correct floor")
	await ticks(60)
	var moved:=0
	floors_ok=true
	for r in get_tree().get_nodes_in_group("rats"):
		if r.stairs.active:
			floors_ok=floors_ok and r.stairs.supported(r.position)
		elif r.basement_level:
			floors_ok=floors_ok and absf(r.position.y-RKBasement.floor_y())<.05 and (not b.is_stair(r.position) or b.lower_rat_landing(r.position,0.0))
			if lower_move.has(r.get_instance_id()) and r.position.distance_to(lower_move[r.get_instance_id()])>.1:moved+=1
		else:floors_ok=floors_ok and absf(r.position.y)<.05 and not b.is_stair(r.position)
		r.set_physics_process(false)
	check(moved>0 and floors_ok,"rats explore actual floors or physically supported stairs")
	# Natural spawn/movement is verified above. Park only the frozen initial
	# population away from this deterministic extraction fixture so an unrelated
	# randomly spawned mouse cannot be killed/picked instead of its target.
	for initial in get_tree().get_nodes_in_group("rats"):
		initial.position=Vector3(2.5,RKBasement.floor_y(),2.0) if initial.basement_level else Vector3(-12.0,0,-10.0)
	# Contract mode avoids random timed replacements during the fixture's
	# exact one-rodent accounting; actual population was asserted above.
	game.mode=1
	# Verify old stair footprint is now solid, unobstructed laundry flooring.
	p.global_position=Vector3(6.2,.1,-2.08)
	await ticks(6)
	await walk(-PI/2,30)
	check(p.is_on_floor() and p.global_position.x>7.6 and absf(p.global_position.y)<.12,"laundry former stair opening is fully walkable")
	# Enter the rear storage through its ordinary doorway by actual movement.
	p.global_position=Vector3(0,.10,RKBasement.stair_z())
	await ticks(6)
	await walk(-PI/2,68)
	print("STORAGE_ENTRY ",p.global_position)
	check(p.global_position.x>3.0 and absf(p.global_position.y)<.12,"walks through storage doorway to basement entrance")
	p.global_position=Vector3(RKBasement.stair_x0()-.45,.10,RKBasement.stair_z())
	p.pitch=0.0;p.pivot.rotation.x=0.0
	await ticks(5)
	check(p.is_on_floor() and p.global_position.y>-.15,"upper rear storage floor supports player")
	await walk(-PI/2,45)
	print("MID_STAIR ",p.global_position)
	check(p.global_position.y<-.8 and p.global_position.y>-2.6,"physically descends smooth stair mid-point")
	await walk(-PI/2,52)
	print("BOTTOM_STAIR ",p.global_position)
	check(p.global_position.y<-3.0 and p.global_position.y>-3.4,"actual lower landing supports player")
	await walk(PI,116)
	print("CELLAR ",p.global_position)
	check(p.global_position.y<-3.0 and p.global_position.z>-.15,"walks off landing into lower room")
	check(game.stage.basement_blend>.80 and game.stage.lighting.light_energy<.05,"lower ambient darkens")
	check(game.stage.room_lights.sotano.lights[0].light_cull_mask==2 and game.stage.room_lights.sala.lights[0].light_cull_mask==1,"light layers prevent cross-storey light leakage")
	# Actual same-X/Z upper rodent cannot bite or be collected through floor.
	var upper_rat:=rat("mutant",Vector3(p.position.x,0,p.position.z))
	check(not upper_rat.can_bite_player(),"no bite from upper room through ceiling")
	upper_rat.hit(9999)
	var upper_id:=upper_rat.get_instance_id()
	check(not game.cleanup.collect(upper_id),"cannot collect upper corpse through ceiling")
	# Controlled real lower virtual melee attack and persistent lower corpse.
	var where:=p.global_position+Vector3(-.95,.02,.05)
	where.y=RKBasement.floor_y()
	var target:=rat("common",where)
	var target_id:=target.get_instance_id()
	await aim(where+Vector3(0,.16,0))
	p.attack()
	await ticks(3)
	check(target.dead and game.cleanup.records.has(target_id),"actual melee hits downstairs rodent")
	check(game.cleanup.records[target_id].position.y<-3.10 and game.cleanup.records[target_id].stain.global_position.y<-3.10 and game.earned==0,"corpse/decal remain below, no kill payout")
	await tap(KEY_E)
	check(game.cleanup.carried!=0 and game.cleanup.load_units()==2 and game.cleanup.bags[game.cleanup.carried].ids==[target_id],"collect actual lower corpse through E")
	await tap(KEY_T)
	print("DROP ",game.cleanup.bags)
	check(game.cleanup.carried==0 and game.cleanup.bags[1].position.y<-3.0,"drop remains on lower floor")
	await tap(KEY_E)
	check(game.cleanup.carried==1,"pick up same lower bag")
	# Trap can be placed on actual floor; no other-floor reach or lure.
	p.rotation.y=PI;p.pitch=0;p.pivot.rotation.x=0
	await ticks(3)
	var trap_point:Vector3=game.trap_kit.target_point()
	print("TRAP TARGET ",trap_point)
	check(trap_point.is_finite() and trap_point.y<-3.0 and game.trap_kit.can_place_at(trap_point),"trap sampled correct lower floor")
	var placed:bool=game.trap_kit.place()
	check(placed,"places native trap downstairs")
	var trap:RKTrap=get_tree().get_nodes_in_group("traps")[-1]
	var high:=rat("common",Vector3(trap.global_position.x,0,trap.global_position.z))
	check(not trap.reachable(high),"trap cannot trigger or lure across ceiling")
	high.lure(trap.global_position,1)
	check(high.lure_time==0,"different-floor bait ignored")
	var captive:=rat("mouse",Vector3(trap.global_position.x,RKBasement.floor_y(),trap.global_position.z))
	var captive_id:=captive.get_instance_id()
	await ticks(9)
	check(captive.dead and game.cleanup.records.has(captive_id) and game.cleanup.records[captive_id].position.y<-3.0,"native lower trap eliminates but pays only if collected")
	# Check actual fixture switch with an unobstructed floor approach.
	await walk(0,65)
	await walk(PI/2,13)
	print("SWITCH_APPROACH ",p.global_position)
	var sw:Dictionary=game.stage.switches.sotano
	await aim(sw.pos+sw.normal*.08)
	check(game.stage.current_switch=="sotano","physical cellar switch reachable")
	await tap(KEY_E)
	check(not game.stage.room_lights.sotano.on and not game.stage.room_lights.sotano.lights[0].visible and not game.stage.room_lights.sotano.lights[1].visible,"E extinguishes both actual basement fixtures")
	await tap(KEY_E)
	check(game.stage.room_lights.sotano.on and game.stage.room_lights.sotano.lights[0].visible,"switch restores cellar light")
	var shelter:Vector3=b.hideouts[0].point
	check(b.clear_at(shelter,float(RKRules.species().common.size)*.35,true,float(RKRules.species().common.size)*.455) and b.clear_at(shelter,float(RKRules.species().tank.size)*.35,true,float(RKRules.species().tank.size)*.455) and not b.clear_at(shelter,1.52*.35,true,1.52*.455),"smaller common and tank fit shelf; former tank dimensions blocked")
	var nav:=b.grid_for(float(RKRules.species().common.size))
	check(not nav.is_point_solid(Vector2i(roundi(shelter.x/RKBasement.nav_cell()),roundi(shelter.z/RKBasement.nav_cell()))) and b.grid_for(float(RKRules.species().common.size))==nav,"independent basement grid cache, shelter on correct floor")
	var fleeing:=rat("common",Vector3(2.65,RKBasement.floor_y(),-7.15))
	fleeing.set_physics_process(true)
	check(fleeing.seek_refuge(),"actual lower rodent chooses a cellar refuge")
	for i in 90:
		await ticks(1)
		if fleeing.hiding:break
	check(fleeing.hiding and is_equal_approx(fleeing.position.y,RKBasement.floor_y()),"actual lower rodent enters shelf and hides without floor change")
	fleeing.set_physics_process(false)
	await walk(-PI/2,13)
	await walk(0,46)
	# Actual return to stairs with bag: walk back toward lower landing then up.
	p.pitch=0;p.pivot.rotation.x=0
	print("RETURN_LAND ",p.global_position)
	await walk(PI/2,43)
	check(p.global_position.y<-.8 and p.global_position.y>-2.7 and b.on_stair_surface(p.global_position),"carrying bag on actual stair")
	var stair_trap:Vector3=game.trap_kit.target_point()
	check(stair_trap.is_finite() and b.on_stair_surface(stair_trap) and game.trap_kit.can_place_at(stair_trap),"trap query follows steep stair support uphill")
	await tap(KEY_T)
	check(game.cleanup.carried==0 and game.cleanup.bags[1].position.y<-.25 and game.cleanup.bags[1].position.y>-3.0,"bag can be set down on real sloped stair")
	Mission.aim(game,game.cleanup.bags[1].position+Vector3(0,.27,0))
	await tap(KEY_E)
	check(game.cleanup.carried==1,"same bag picked up on ramp")
	await walk(PI/2,94)
	print("UPPER_RETURN ",p.global_position)
	check(p.global_position.y>-.20 and p.global_position.x<RKBasement.stair_x0()+.05 and game.cleanup.carried==1,"walks upstairs carrying same bag")
	check(game.earned==0,"no payout until actual delivery")
	# Guard rail resists sideways approach from upper utility floor.
	p.global_position=Vector3(7.0,.08,RKBasement.aperture().position.y-.46)
	await ticks(5)
	await walk(PI,28)
	check(p.global_position.y>-.18 and p.global_position.z<RKBasement.aperture().position.y,"upper corner railing physically blocks lateral fall")
	# Separate existing extraction route harness starts at the truck's reach.
	p.global_position=game.vehicle.load_position()+Vector3(0,.1,0)
	await ticks(3)
	Mission.aim_load(game)
	await tap(KEY_E)
	check(game.cleanup.delivered==1 and game.earned==1 and Profile.coins==0,"lower-floor bag delivered once, profile still unpaid")
	await Mission.depart(game)
	check(game.settled and Profile.coins==1,"actual departure settles delivered lower rat only")
	print("RK BASEMENT ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
