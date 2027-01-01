extends Node
const Helper=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if ok:print("PASS ",label)
	else:
		fails+=1
		push_error("FAIL: "+label)
func _ready()->void:call_deferred("run")
func spawn(species:String="common")->RKRat:
	var rat:=RKRat.new()
	game.world.add_child(rat)
	rat.global_position=Vector3(.35,0,8.0)
	rat.setup(species,game.stage,game.player,1.0)
	rat.set_physics_process(false)
	rat.impact_fx=game.cleanup.effects
	rat.add_to_group("rats")
	game.active_rats+=1
	rat.eliminated.connect(game.on_rat_eliminated)
	return rat
func die(source:String)->int:
	var rat:=spawn()
	var id:=rat.get_instance_id()
	rat.hit(999,source,rat.head.global_position,Vector3.FORWARD)
	return id
func owned(entries:Array,id:int)->int:
	var count:=0
	for entry in entries:
		if entry.owner==id:count+=1
	return count
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":
		get_tree().quit(2);return
	Profile.quality=1
	Profile.violence=2
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.mode=0
	game.start_match()
	await Helper.arrival(game)
	var fx=game.cleanup.effects
	var ok:=true
	for name_id in RKRules.species():
		for lite in [false,true]:
			var figure:=RKVisuals.rat_model(name_id,lite)
			var body:=figure.find_child("RatBody",true,false) as MeshInstance3D
			var tail:=figure.find_child("TailBase",true,false) as MeshInstance3D
			var material:=body.get_surface_override_material(0) as StandardMaterial3D
			ok=ok and material!=null and material.normal_enabled==(not lite) and is_instance_valid(tail) and (lite or material.normal_texture!=null)
			figure.free()
	check(ok,"seven models and seven lite versions; normals only full")
	var broom:=die("broom")
	var snap:=die("snap")
	var cage:=die("cage")
	var shock:=die("shock")
	check(owned(fx.fragments,broom)==0 and owned(fx.fragments,snap)==0 and owned(fx.fragments,cage)==0 and owned(fx.fragments,shock)==0 and game.cleanup.records[cage].stain==null and game.cleanup.records[shock].stain==null,"discrete starter traps and broom")
	var gun:=die("pistol")
	var shotgun:=die("shotgun")
	var pulse:=die("pulse_launcher")
	check(owned(fx.fragments,gun)==6 and owned(fx.fragments,shotgun)==10 and owned(fx.fragments,pulse)==8,"distinct full arcade debris profiles")
	var burst_models:=true
	for id in [gun,shotgun,pulse]:
		var original:RKRat=game.cleanup.records[id].rat
		burst_models=burst_models and original.model.visible and original.model.find_child("RatBody",true,false)!=null and original.has_node("ArcadeRemnant") and game.cleanup.records[id].total_burst
	check(burst_models,"full impact retains fur-covered body and one collectable remnant")
	var full_splashes:=0
	var splash_valid:=true
	for entry in fx.marks:
		if entry.owner==pulse and is_instance_valid(entry.node) and entry.node.get_meta("rk_splash_mark",false):
			full_splashes+=1
			var pos:Vector3=entry.node.global_position
			splash_valid=splash_valid and pos.y>.037 and pos.distance_to(Vector3(.35,0,8.0))<1.35 and entry.node.layers==1
	check(full_splashes>=5 and full_splashes<=8,"full visual mode adds bounded persistent splash accents")
	check(splash_valid,"splash marks lie on actual visible receiver near the body")
	var abstract_count:=0
	for entry in fx.fragments:
		if entry.owner==pulse and entry.node.get_meta("rk_abstract_piece",false):abstract_count+=1
	check(abstract_count==6,"full mode includes simple non-anatomical arcade pieces")
	var exterior_names:Array[String]=[]
	for entry in fx.fragments:
		if entry.owner==pulse and entry.node.get_meta("rk_exterior_piece",false):
			exterior_names.append(String(entry.node.get_meta("rk_piece_name","")))
	var retained:RKRat=game.cleanup.records[pulse].rat
	var exterior_body:=retained.model.find_child("RatBody",true,false) as MeshInstance3D
	check(exterior_names.size()==2 and "TailBase" in exterior_names and (exterior_names[0].begins_with("Leg") or exterior_names[1].begins_with("Leg")) and exterior_body!=null and exterior_body.get_surface_override_material(0)!=null,"same budget includes original exterior tail and paw plus fur-covered body")
	var variants:Dictionary={}
	var smooth_only:=true
	for entry in fx.fragments:
		if entry.owner!=pulse or not entry.node.get_meta("rk_abstract_piece",false):continue
		var meshes:Array[Node]=entry.node.find_children("*","MeshInstance3D",true,false)
		smooth_only=smooth_only and meshes.size()==1 and meshes[0].mesh is ArrayMesh
		if meshes.size()==1:
			var token:MeshInstance3D=meshes[0]
			var kind:int=int(token.get_meta("rk_soft_token_kind",-1))
			variants[kind]=true
			var data:Array=token.mesh.surface_get_arrays(0)
			smooth_only=smooth_only and data[Mesh.ARRAY_VERTEX].size()>50 and data[Mesh.ARRAY_NORMAL].size()==data[Mesh.ARRAY_VERTEX].size()
	check(smooth_only and variants.size()==4 and not variants.has(-1),"four smooth cached rounded token meshes, no cubic prisms")
	var remnant:Node=game.cleanup.records[pulse].rat.get_node("ArcadeRemnant")
	var remnant_smooth:=true
	for token in remnant.find_children("*","MeshInstance3D",true,false):
		remnant_smooth=remnant_smooth and token.mesh is ArrayMesh
	check(remnant_smooth and remnant.get_child_count()==4,"rounded collectable remnant")
	var stronger_burst:=false
	for entry in fx.particles:
		if entry.owner==pulse and entry.node.get_meta("rk_full_death_burst",false):
			stronger_burst=entry.node.amount>=20 and entry.node.amount<=26
	check(stronger_burst,"full defeat burst is visible and capped at medium quality")
	var fragment:RigidBody3D=fx.fragments.back().node
	check(fragment.collision_layer==0 and fragment.collision_mask==1 and not fragment.is_in_group("rats") and fragment.linear_velocity.length()>.0,"real detached mesh, world-only physics")
	var old_position:=fragment.global_position
	var count:int=game.cleanup.records.size()
	var rat:RKRat=game.cleanup.records[gun].rat
	rat.hit(999,"pistol")
	check(game.cleanup.records.size()==count and game.cleanup.records[gun].reward==1.0,"single ledger per rat; unchanged base reward")
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(fragment.global_position.distance_to(old_position)>.001,"detached mesh moves")
	Helper.aim(game,game.cleanup.records[gun].position+Vector3(0,.1,0))
	check(game.cleanup.collect(gun) and owned(fx.fragments,gun)==0 and owned(fx.marks,gun)==0 and not game.cleanup.collect(gun),"collection clears effects, cannot double collect")
	Profile.violence=1
	var reduced:=die("precision")
	check(owned(fx.fragments,reduced)==0 and owned(fx.marks,reduced)==1 and game.cleanup.records[reduced].rat.model.visible and not game.cleanup.records[reduced].total_burst,"reduced mode retains original silhouette")
	var reduced_mark:MeshInstance3D=game.cleanup.records[reduced].stain
	check(reduced_mark.material_override==fx.mark_material and absf((reduced_mark.mesh as PlaneMesh).size.x-2.0*.41*float(RKRules.species().common.size)*.65)<.001,"reduced texture and size unchanged")
	Profile.violence=0
	var off:=die("pulse_launcher")
	check(owned(fx.fragments,off)==0 and owned(fx.marks,off)==0 and owned(fx.particles,off)==0 and game.cleanup.records[off].rat.model.visible,"no-blood mode retains original silhouette")
	check(owned(fx.marks,reduced)==1 and owned(fx.marks,off)==0,"splash accents respect reduced and off settings")
	check(Profile.save_profile(),"setting saves")
	Profile.violence=2
	check(Profile.load_profile() and Profile.violence==0,"setting reloads")
	Profile.violence=2
	Profile.quality=0
	for i in 72:die("pulse_launcher")
	check(fx.fragments.size()<=fx.budget("parts") and fx.marks.size()<=fx.budget("marks") and fx.particles.size()<=fx.budget("particles") and fx.tumbles.size()<=fx.budget("tumbles"),"bounded effects during dense infestation")
	check(game.cleanup.records.size()==count+74 and game.earned==0.0,"visual limits do not remove records or pay early")
	var detailed:=0
	for rec in game.cleanup.records.values():
		if rec.rat is RKRat:detailed+=1
	check(detailed<=65,"detailed corpse budget preserves lightweight pickup proxies")
	print("RK DAMAGE FX ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
