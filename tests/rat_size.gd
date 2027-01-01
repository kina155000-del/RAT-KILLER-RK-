extends Node
# Validate the exact world-size change through real mission actors,
# colliders, navigation and the actual cleanup ledger.
const Mission=preload("res://tests/mission_helper.gd")
const BASE={
	"mouse":[.37,12,3.3,.5,0,1],"common":[.72,26,2.8,1,0,2],
	"fast":[.60,20,4.4,2,0,2],"mutant":[1.16,110,2.5,5,9,4],
	"radio":[1.02,95,2.8,10,13,4],"tank":[1.52,210,1.7,20,18,6],
	"gold":[.65,30,4.5,500,0,2]
}
var game:Node
var checks:=0
var fails:=0
func _ready()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if ok:print("PASS: ",label)
	else:fails+=1;push_error("FAIL: "+label)

func ticks(n:int=3)->void:
	for i in n:await get_tree().physics_frame
	await get_tree().process_frame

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

func free_shape(p:Vector3,size:float)->bool:
	var shape:=BoxShape3D.new()
	shape.size=Vector3(.55,.43,.82)*size
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=shape
	q.transform=Transform3D(Basis.IDENTITY,p+Vector3.UP*.24*size)
	q.collision_mask=1
	return game.stage.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()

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
	await ticks()
	game.mode=1
	game.start_match()
	await Mission.arrival(game)
	for r in get_tree().get_nodes_in_group("rats"):
		r.remove_from_group("rats");r.queue_free()
	game.active_rats=0
	await ticks()
	var i:=0
	var adult_meshes:Array[Mesh]=[]
	var adult_textures:Array[Texture2D]=[]
	var adult_coats:Array[Color]=[]
	var fitted_adult_rigs:=true
	var low_detail_fits:=true
	for id in BASE:
		var prev:Array=BASE[id]
		var stats:Dictionary=RKRules.species()[id]
		var size:float=stats.size
		var expected:float=.37*.70 if id=="mouse" else .72*.70
		check(is_equal_approx(size,expected),"same adult body size; mouse smaller "+id)
		check(stats.hp==prev[1] and is_equal_approx(float(stats.speed),float(prev[2])) and is_equal_approx(float(stats.reward),float(prev[3])) and stats.damage==prev[4] and RKCleanup.volume()[id]==prev[5],"original stats and cargo volume "+id)
		var r:=spawn(id,Vector3(-2.4+float(i)*.8,0,8.4))
		i+=1
		var box:=r.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if box==null:
			for child in r.get_children():
				if child is CollisionShape3D:box=child;break
		check(r.model.scale.is_equal_approx(Vector3.ONE*size) and box!=null and (box.shape as BoxShape3D).size.is_equal_approx(Vector3(.55,.43,.82)*size) and is_equal_approx(box.position.y,.24*size),"visual and physical dimensions agree "+id)
		var figure:Node3D=r.model.get_child(0)
		var body:=figure.find_child("RatBody",true,false) as MeshInstance3D
		if id=="mouse":
			fitted_adult_rigs=fitted_adult_rigs and figure.get_meta("rk_rat_rig","")=="mouse"
		else:
			fitted_adult_rigs=fitted_adult_rigs and figure.get_meta("rk_rat_rig","")==id and body!=null
			if body!=null:
				if not adult_meshes.has(body.mesh):adult_meshes.append(body.mesh)
				var mat:=body.get_surface_override_material(0) as StandardMaterial3D
				if mat!=null:
					if not adult_coats.has(mat.albedo_color):adult_coats.append(mat.albedo_color)
					if mat.albedo_texture!=null and not adult_textures.has(mat.albedo_texture):adult_textures.append(mat.albedo_texture)
				var torso:AABB=body.global_transform*body.get_aabb()
				fitted_adult_rigs=fitted_adult_rigs and torso.size.is_equal_approx(RKVisuals.common_torso_extent()*size)
				# Verify exterior fit (tail excluded as in the original rig);
				# subtle ear/crest/leg shapes may differ within the envelope.
				var envelope:=torso
				for child_name in ["RatHead","LegFrontL","LegFrontR","LegRearL","LegRearR"]:
					var part:=figure.find_child(child_name,true,false) as MeshInstance3D
					if part!=null:envelope=envelope.merge(part.global_transform*part.get_aabb())
				fitted_adult_rigs=fitted_adult_rigs and envelope.size.x<=.57*size+.005 and envelope.size.y<=.55*size+.005 and envelope.size.z<=1.08*size+.005
				print("RK VARIANT BOUNDS ",id," torso=",torso.size," exterior=",envelope.size)
			var lite:=RKVisuals.rat_model(id,true)
			var lite_body:=lite.find_child("RatBody",true,false) as MeshInstance3D
			low_detail_fits=low_detail_fits and lite_body!=null and (lite_body.get_aabb().size*Vector3(lite.get_meta("rk_torso_normalization",Vector3.ONE))).is_equal_approx(RKVisuals.common_torso_extent())
			lite.free()
		r.remove_from_group("rats")
		r.queue_free()
	check(fitted_adult_rigs and adult_meshes.size()==6 and adult_coats.size()==6 and adult_textures.size()==6,"six distinct sculpted adult meshes and textures within one real body envelope")
	check(low_detail_fits,"all six low-detail variants retain the same normalised body extent")
	game.active_rats=0
	await ticks()
	var stage:RKHouse=game.stage
	var old:float=float(BASE.tank[0])*.70
	var current:float=RKRules.species().common.size
	var expanded:=0
	var monotonic:=true
	var physically_new:=false
	for x in range(-38,39):
		for z in range(-32,25):
			var p:=Vector3(float(x)*.25,0,float(z)*.25)
			var before:=stage.rat_clear_at(p,old,true)
			var after:=stage.rat_clear_at(p,current,true)
			if before and not after:monotonic=false
			if after and not before:expanded+=1
			# Navigation uses a conservative radial envelope while the
			# actual collider is a box: sample both separately.
			if after and not physically_new and free_shape(p,current) and not free_shape(p,old):physically_new=true
	check(monotonic and expanded>0 and physically_new,"smaller clearance opens real navigable and physical floor positions")
	print("RK SIZE NEW CLEAR POSITIONS ",expanded," monotonic=",monotonic," physical_gain=",physically_new)
	var mouse_size:float=RKRules.species().mouse.size
	var hole:Dictionary=stage.rat_passages[0]
	check(stage.rat_clear_at(hole.center,mouse_size) and not stage.clear_at(hole.center),"smaller mouse can use authored arch, player still blocked")
	check(not stage.rat_navigation.route(hole.a,hole.b,mouse_size).is_empty(),"actual size-aware navigation route")
	var rat:=spawn("common",Vector3(0,0,8))
	game.player.global_position=Vector3(0,.06,9.25)
	Mission.aim(game,rat.global_position+Vector3.UP*.23*current)
	await ticks()
	check(game.player.ray(game.player.camera.global_position,rat.global_position+Vector3.UP*.23*current).get("collider")==rat,"smaller hitbox genuinely hittable")
	game.player.attack()
	await ticks(6)
	var id:=rat.get_instance_id()
	check(rat.dead and game.cleanup.records.has(id) and game.cleanup.records[id].source=="pistol" and game.cleanup.records[id].reward==1.0 and rat.model.visible,"new scale preserves original combat and exterior effect ledger")
	Mission.aim(game,game.cleanup.records[id].position+Vector3.UP*.13*current)
	await ticks()
	check(game.cleanup.collect(id,true) and not game.cleanup.collect(id,true) and game.earned==0.0,"scaled pickup volume and no duplicate reward")
	print("RK RAT SIZE ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
