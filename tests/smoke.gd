extends Node
const Mission=preload("res://tests/mission_helper.gd")

var failures: int = 0

func check(condition: bool,message: String) -> void:
	if not condition:
		failures+=1
		push_error("FAIL: "+message)
	else:
		print("PASS: "+message)

func _ready() -> void:
	# Never run with a real profile; see README.
	call_deferred("run")

func triangle_count(root: Node) -> int:
	var count := 0
	for mesh_node in root.find_children("*","MeshInstance3D",true,false):
		if mesh_node.mesh != null:
			count += mesh_node.mesh.get_faces().size() / 3
	return count

func has_suit_tint(root: Node, suit_id: String) -> bool:
	var expected: Color = RKRules.suits()[suit_id].color
	for mesh_node in root.find_children("*","MeshInstance3D",true,false):
		for surface in mesh_node.mesh.get_surface_count():
			var tint: Material = mesh_node.get_surface_override_material(surface)
			if tint is StandardMaterial3D and tint.vertex_color_use_as_albedo and tint.albedo_color.is_equal_approx(expected):
				return true
	return false

func check_character_models() -> void:
	var holder := Node3D.new()
	add_child(holder)
	for id in RKRules.species():
		var full := RKVisuals.rat_model(id,false)
		var lite := RKVisuals.rat_model(id,true)
		holder.add_child(full)
		holder.add_child(lite)
		var rig_ok := true
		for joint in ["RatBody","RatHead","LegFrontL","LegFrontR","LegRearL","LegRearR","TailBase","TailTip"]:
			rig_ok = rig_ok and full.find_child(joint,true,false)!=null and lite.find_child(joint,true,false)!=null
		check(rig_ok,"articulated GLB model (standard and lite) "+id)
		var full_triangles := triangle_count(full)
		var lite_triangles := triangle_count(lite)
		check(full_triangles>100 and lite_triangles>100 and lite_triangles<full_triangles,"lighter geometry "+id)
		full.free()
		lite.free()
	for id in RKRules.suit_order():
		var avatar := RKVisuals.exterminator(holder,id,"broom")
		check(avatar.find_child("Head",true,false)!=null and avatar.find_child("ForearmR",true,false)!=null and avatar.find_child("ShinL",true,false)!=null and avatar.find_child("EquippedWeapon",true,false)!=null,"exterminator articulated model and equipped weapon "+id)
		check(has_suit_tint(avatar,id),"equipped suit tint "+id)
		avatar.free()
	holder.free()

func run() -> void:
	check_character_models()
	var expected := [0.5,1,2,5,10,20,500]
	var ids := ["mouse","common","fast","mutant","radio","tank","gold"]
	for i in ids.size():
		check(RKRules.reward_for(ids[i],false)==expected[i],"base reward "+ids[i])
		check(RKRules.reward_for(ids[i],true)==(expected[i]*2 if ids[i]!="gold" else 500),"gold-only bonus "+ids[i])
	var random := RandomNumberGenerator.new()
	random.seed=99
	var gold_count:=0
	var mouse_count:=0
	for i in 100000:
		var rolled:=RKRules.roll_species(0,random)
		gold_count+=int(rolled=="gold")
		mouse_count+=int(rolled=="mouse")
	check(RKRules.gold_chance()==0.0005 and gold_count>20 and gold_count<90,"gold chance 0.05 percent per spawn")
	check(mouse_count>20000 and mouse_count<24000,"mice appear in ordinary population")
	check(RKRules.species().mouse.size<RKRules.species().fast.size and is_equal_approx(float(RKRules.species().common.size),.72*.70),"small rodents have smaller gameplay scale")
	var mutant_counts := []
	for difficulty in 5:
		var count := 0
		for i in 10000:
			if RKRules.roll_species(difficulty,random) in ["mutant","radio","tank"]:
				count+=1
		mutant_counts.append(count)
	check(mutant_counts[0]==0 and mutant_counts[1]<mutant_counts[2] and mutant_counts[2]<mutant_counts[3] and mutant_counts[3]<mutant_counts[4],"difficulty increases mutant frequency")
	print("Mutant sample: ",mutant_counts)
	var game = load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	check(game.state=="lobby" and is_instance_valid(game.lobby_avatar),"lobby with 3D avatar")
	game.show_match_setup()
	await get_tree().process_frame
	game.show_armory()
	await get_tree().process_frame
	game.show_shop()
	await get_tree().process_frame
	game.show_settings()
	await get_tree().process_frame
	game.show_stats()
	await get_tree().process_frame
	game.show_lobby()
	game.mode=2
	game.difficulty=0
	game.start_match()
	await Mission.arrival(game)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(game.active_rats==20,"easy population")
	check(game.player.stats.type=="melee","starter weapon")
	# Test an actual melee strike on a controlled common rat in clear space.
	var target := RKRat.new()
	game.world.add_child(target)
	target.position=game.player.position+Vector3(0,0,-1.6)
	target.position.y=0.0
	target.setup("common",game.stage,game.player,1.0)
	target.add_to_group("rats")
	target.eliminated.connect(game.on_rat_eliminated)
	target.set_physics_process(false)
	game.active_rats+=1
	game.player.pitch=-0.68
	game.player.pivot.rotation.x=-0.68
	await get_tree().physics_frame
	await get_tree().physics_frame
	game.player.attack()
	await get_tree().process_frame
	check(game.kills==1 and game.earned==0 and Mission.pending_reward(game)==1,"actual broom collision and reward")
	var gold := RKRat.new()
	game.world.add_child(gold)
	gold.position=Vector3(0.5,0,8.0)
	gold.setup("gold",game.stage,game.player,1.0)
	gold.set_physics_process(false)
	game.active_rats+=1
	gold.eliminated.connect(game.on_rat_eliminated)
	gold.hit(10000)
	check(game.gold_time>0 and game.earned==0 and Mission.pending_reward(game)==501,"gold activation, base 500")
	var ordinary := RKRat.new()
	game.world.add_child(ordinary)
	ordinary.position=Vector3(-0.5,0,8.0)
	ordinary.setup("common",game.stage,game.player,1.0)
	game.active_rats+=1
	ordinary.eliminated.connect(game.on_rat_eliminated)
	ordinary.hit(10000)
	check(game.earned==0 and Mission.pending_reward(game)==503,"gold multiplier applies to subsequent kills")
	await Mission.collect_all(game)
	check(game.earned==503,"actual collected bag delivery registers 503")
	game.pause_match()
	check(game.state=="paused","pause")
	game.resume_match()
	check(game.state=="playing","resume")
	for rat in get_tree().get_nodes_in_group("rats"):
		if not rat.dead:
			rat.hit(10000)
	await get_tree().process_frame
	await get_tree().process_frame
	check(game.state=="playing" and game.cleanup_mode and game.active_rats==0,"extermination enters cleanup with no rats")
	await Mission.depart(game)
	var balance: float = Profile.coins
	game.finish_match(true,"duplicate")
	check(Profile.coins==balance,"settlement is idempotent")
	Profile.total_kills=50
	check(Profile.buy_weapon("pistol"),"buy pistol")
	check(Profile.upgrade_weapon("pistol") and Profile.weapons.pistol==2,"weapon upgrade")
	Profile.save_profile()
	var saved_coins: float = Profile.coins
	Profile.coins=0
	Profile.load_profile()
	check(Profile.coins==saved_coins and Profile.weapons.pistol==2,"save and reload")
	game.mode=1
	game.start_match()
	await Mission.arrival(game)
	for rat in get_tree().get_nodes_in_group("rats").slice(0,RKRules.target(0,1)):
		rat.hit(10000)
	await get_tree().process_frame
	await get_tree().process_frame
	check(game.state=="playing" and game.cleanup_mode,"contract enters cleanup")
	await Mission.depart(game)
	game.mode=0
	Mission.certify_qa_licenses()
	game.difficulty=4
	Profile.quality=0
	game.start_match()
	await Mission.arrival(game)
	check(game.active_rats==200,"infestation population with light models")
	await get_tree().physics_frame
	var first: RKRat = get_tree().get_nodes_in_group("rats")[0]
	first.hit(10000)
	await get_tree().create_timer(0.5).timeout
	check(game.active_rats==200,"timed mode respawns")
	game.remaining_time=0.01
	await get_tree().create_timer(0.1).timeout
	check(game.state=="playing" and game.cleanup_mode,"timed mode enters cleanup")
	await Mission.depart(game)
	print("RK smoke tests failures: ",failures)
	get_tree().quit(1 if failures else 0)
