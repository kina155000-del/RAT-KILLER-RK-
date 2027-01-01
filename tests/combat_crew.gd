extends Node
const Mission=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
func check(ok:bool,title:String)->void:
	checks+=1
	if ok:print("PASS ",title)
	else:
		fails+=1;push_error("FAIL: "+title)
func _ready()->void:call_deferred("run")
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
func controlled(at:Vector3,hp:int=1000)->RKRat:
	var r:=RKRat.new();game.world.add_child(r);r.global_position=at
	r.setup("common",game.stage,game.player,1.0);r.hp=hp;r.set_physics_process(false)
	r.add_to_group("rats");r.eliminated.connect(game.on_rat_eliminated);game.active_rats+=1
	return r
func wipe()->void:
	for r in get_tree().get_nodes_in_group("rats"):r.queue_free()
	game.active_rats=0;await ticks(2)

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Mission.certify_qa_licenses()
	Profile.total_kills=2500;Profile.coins=100000;Profile.quality=0;Profile.violence=0
	game=load("res://main.tscn").instantiate();add_child(game);await ticks(3)
	var previous_speed:=0.0;var previous_damage:=0
	for tier in range(1,4):
		check(Profile.upgrade_equipment("combat_assistant",tier),"purchase fighter evolution "+str(tier))
		game.mode=0;game.difficulty=0;game.duration=600;game.start_match();await Mission.arrival(game)
		var helper:RKCombatAssistant=game.combat_helper
		check(is_instance_valid(helper) and helper.tier==tier and helper.art.get_meta("rk_robot_art","")=="combat" and int(helper.art.get_meta("rk_robot_tier",0))==tier and helper.wheels.size()==(4 if tier==1 else 6) and helper.spec.speed>previous_speed and helper.spec.damage>previous_damage,"visible evolution and improved stats "+str(tier))
		previous_speed=helper.spec.speed;previous_damage=helper.spec.damage
		helper.set_physics_process(false);await wipe()
		helper.global_position=Vector3(0,.12,10.5)
		game.player.global_position=Vector3(0,.12,9.0)
		var target:=controlled(Vector3(0,0,8.0 if tier==1 else 6.8),int(helper.spec.damage))
		await ticks(4)
		var from:=helper.global_position
		var wallet:float=Profile.coins
		helper.set_physics_process(true)
		for i in 1000:
			await ticks(1)
			if helper.kills>0:break
		check(helper.kills==1 and target.dead and game.kills==1 and game.cleanup.records.has(target.get_instance_id()),"autonomous attack credited exactly once "+str(tier))
		check(Profile.coins==wallet and game.cleanup.delivered==0,"combat employee does not bypass bag delivery "+str(tier))
		if tier==1:check(helper.global_position.distance_to(from)>.2 and helper.navigation.prepared,"wheeled tier-one robot physically routes into close-range reach")
		helper.set_physics_process(false)
		helper.global_position=Vector3(0,.05,10.5)
		helper.attack_clock=0
		var protected:=controlled(Vector3(0,0,9.3))
		var wall:=StaticBody3D.new();var c:=CollisionShape3D.new();var b:=BoxShape3D.new();b.size=Vector3(2,2,.23);c.shape=b;wall.add_child(c);game.world.add_child(wall);wall.global_position=Vector3(0,1,9.9)
		await ticks(3)
		check(not helper.attack(protected) and protected.hp==1000,"physical wall blocks crew damage "+str(tier))
		wall.queue_free();await ticks(3)
		check(helper.attack(protected) and protected.hp==1000-int(helper.spec.damage) and helper.pulse_count==helper.attacks and game.world.find_child("RKCombatPulse",true,false)!=null and not helper.attack(protected), "exact damage, visible fictional pulse and cooldown "+str(tier))
		var before:=helper.attacks
		game.enter_cleanup(false,"QA cleanup")
		check(helper.stopped and not helper.attack(protected) and helper.attacks==before,"cleanup stops combat helper "+str(tier))
		await Mission.depart(game)
	# New items must have unique models, real purchase, stat upgrades and attack.
	Profile.equipment.erase("combat_assistant")
	for id in RKExpandedArsenal.ids():
		check(Profile.buy_weapon(id) and Profile.upgrade_weapon(id,1),"new item purchase and stat improvement "+id)
		game.mode=0;game.difficulty=0;game.start_match();await Mission.arrival(game);await wipe()
		var p:RKPlayer=game.player
		p.global_position=Vector3(0,.12,9.7)
		var target:=controlled(Vector3(0,0,8.25 if p.stats.type=="melee" else 7.3))
		await ticks(4)
		Mission.aim(game,target.global_position+Vector3.UP*.23*float(target.data.size))
		await ticks(2)
		check(p.weapon_model.get_meta("rk_original_modular",false) and p.weapon_model.find_child("GripPrimary",true,false)!=null and p.weapon_model.find_children("*","MeshInstance3D",true,false).size()>=6,"authored original model and grip "+id)
		var before_ammo:=p.ammo
		p.attack()
		if id=="nova_launcher":
			check(game.world.find_child("RKNovaOrb",true,false)!=null and target.hp==1000,"Nova launches visible projectile, not immediate damage")
			await ticks(110)
		else:await ticks(3)
		check(target.hp<1000 and p.ammo==before_ammo-(0 if p.stats.mag==0 else 1),"actual attack effect and per-use resource "+id)
		if p.stats.has("hold"):check(target.held_time>0,"distinct immobilizing effect "+id)
		await Mission.depart(game)
	check(Profile.load_profile() and Profile.weapons.size()==6 and Profile.weapons.nova_launcher==2,"expanded arsenal persists with exact upgrades")
	print("RK COMBAT CREW ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
