extends Node
const Mission=preload("res://tests/mission_helper.gd")
var checks:=0
var failures:=0
var game:Node
func _ready()->void:call_deferred("run")
func check(ok:bool,desc:String)->void:
	checks+=1
	if ok:print("PASS ",desc)
	else:
		failures+=1
		push_error("FAIL: "+desc)

func certification(d:int,m:int,kills:int,cargo:int,personal:int=0,success:bool=true,weapon:String="broom")->bool:
	var session:int =Profile.begin_mission()
	if session<=0:return false
	if cargo>0 and not Profile.checkpoint_cargo(session,0.0,cargo):return false
	return Profile.settle(0.0,kills,success,session,d,m,weapon,personal)

func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame

func field_rat()->RKRat:
	var r:=RKRat.new()
	game.world.add_child(r)
	r.global_position=Vector3(0,0,8.8)
	r.setup("common",game.stage,game.player,1.0)
	r.set_physics_process(false)
	r.add_to_group("rats")
	r.eliminated.connect(game.on_rat_eliminated)
	game.active_rats+=1
	return r

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile._apply(Profile._defaults())
	Profile.coins=100000
	Profile.quality=0
	Profile.touch=false
	check(RKMastery.goals(0,0)==[10,16,20] and RKMastery.goals(0,1)==[10,13,15] and RKMastery.goals(4,2)==[100,160,200],"medal thresholds account for actual mode objective and population")
	check(RKMastery.medal(0,1,9)==0 and RKMastery.medal(0,1,10)==1 and RKMastery.medal(0,1,13)==2 and RKMastery.medal(0,1,15)==3,"all threshold boundaries are exact")
	check(Profile.mastery_stars()==0 and Profile.field_mask("broom")==0 and Profile.effective_health("basic")==100,"new profile begins without credentials or bonus stats")
	check(not Profile.upgrade_equipment("armor_padding") and not Profile.upgrade_equipment("reload_training") and Profile.coins==100000,"wealth alone cannot unlock academy")
	check(certification(0,0,20,20,20,false) and Profile.mastery_stars()==0 and Profile.field_mask("broom")==0,"failed mission grants neither medal nor weapon seal")
	check(certification(0,0,10,0,10) and Profile.mastery_stars()==0,"kill count without delivered cargo never grants mastery")
	check(certification(0,2,10,10,10) and Profile.mastery_stars()==0,"forged complete flag with incomplete objective does not certify")
	var balance:float=Profile.coins
	var old_kills:int=Profile.total_kills
	check(certification(0,0,10,10,4) and Profile.mastery_stars()==1 and Profile.field_mask("broom")==1,"certified bronze plus sufficient personal contribution earns one unique seal")
	check(Profile.coins==balance+RKRules.rank_bonus(old_kills,old_kills+10),"stars and seals never add coins or multipliers")
	check(Profile.effective_weapon_stats("broom",1).damage>RKRules.weapon_stats("broom",1).damage and Profile.effective_weapon_stats("broom",1).cooldown<RKRules.weapon_stats("broom",1).cooldown,"weapon field rank changes actual damage and cooldown")
	check(certification(0,0,10,10,10) and Profile.mastery_stars()==1 and RKMastery.seals(Profile.field_mask("broom"))==1,"repeating same mode cannot farm stars or seals")
	check(certification(0,0,16,16,0) and Profile.mastery_stars()==2 and Profile.mastery[0][0]==16,"better delivery promotes medal without personal-kill stamp farming")
	check(certification(0,0,10,10,3) and Profile.mastery[0][0]==16,"worse mission never reduces best delivery")
	check(certification(0,1,15,15,0) and Profile.mastery_stars()==5 and Profile.unlocked_difficulty()==1 and Profile.field_mask("broom")==1,"gold contract plus earlier timed certificates opens next licence; helper-only kills earn no weapon stamp")
	check(certification(0,1,15,15,16) and Profile.field_mask("broom")==1,"personal kills cannot exceed all credited kills")
	check(certification(0,2,20,20,7,true,"pistol") and Profile.field_mask("pistol")==0,"unowned or unequipped weapon cannot receive seal")
	check(certification(0,1,15,15,6) and RKMastery.seals(Profile.field_mask("broom"))==2,"second distinct challenge adds exactly one new field seal")
	check(certification(0,2,20,20,7) and RKMastery.field_rank(Profile.field_mask("broom"))==2,"three distinct challenges earn field rank two")
	balance=Profile.coins
	check(Profile.upgrade_equipment("armor_padding",1) and Profile.coins==balance-180 and Profile.effective_health("basic")==108,"first academy purchase costs exact displayed price and adds health")
	check(not Profile.upgrade_equipment("armor_padding",1) and Profile.upgrade_equipment("armor_padding",2) and Profile.effective_health("basic")==116,"stale purchase rejected; second level requires silver credentials and licence")
	check(not Profile.upgrade_equipment("armor_padding",3),"next level still locked until higher licence")
	check(Profile.upgrade_equipment("reload_training") and Profile.upgrade_equipment("melee_training") and Profile.upgrade_equipment("crouch_training") and Profile.upgrade_equipment("lure_training") and Profile.upgrade_equipment("bite_resistance"),"all six skill branches have real purchase paths")
	check(Profile.effective_weapon_stats("pistol",1).reload<RKRules.weapon_stats("pistol",1).reload,"reload training changes real equipped weapon timing")
	var player:=RKPlayer.new()
	add_child(player)
	player.setup()
	check(player.max_hp==116 and player.hp==116 and is_equal_approx(player.stats.cooldown,float(Profile.effective_weapon_stats("broom",1).cooldown)),"mission player consumes trained health and melee timing")
	player.damage(25)
	check(player.hp==93,"bite protection reduces real incoming damage")
	player.free()
	var trap:=RKTrap.new()
	add_child(trap)
	trap.setup("snap")
	check(is_equal_approx(float(trap.data.lure),float(RKRules.traps().snap.lure)*1.08) and trap.data.radius==RKRules.traps().snap.radius and trap.data.damage==RKRules.traps().snap.damage,"trap attraction increases without enlarging hit radius or damage")
	trap.free()
	var session:int =Profile.begin_mission()
	check(Profile.checkpoint_cargo(session,0.0,30),"journal stores pending medium delivery")
	var before:Dictionary =Profile._snapshot()
	var blocked_path:=ProjectSettings.globalize_path(Profile.SAVE_PATH+".tmp")
	DirAccess.make_dir_absolute(blocked_path)
	check(not Profile.settle(0.0,30,true,session,1,1,"broom",11) and Profile.mastery==before.mastery and Profile.weapon_seals==before.weapon_seals,"failed settlement rolls back medal and seal atomically")
	DirAccess.remove_absolute(blocked_path)
	check(Profile.settle(0.0,30,true,session,1,1,"broom",11) and Profile.mastery[1][1]==30 and not Profile.settle(0.0,30,true,session,1,1,"broom",11),"retry commits both exactly once")
	var saved:Dictionary =Profile._snapshot()
	check(Profile.save_profile() and Profile.load_profile() and Profile._snapshot()==saved,"current schema fully persists academy, medals and weapon seals")
	var full:=RKMastery.empty()
	for d in 5:
		for m in 3:full[d][m]=RKMastery.goals(d,m)[2]
	check(RKMastery.stars(full)==45 and RKMastery.title(45)=="Leyenda de campo" and RKMastery.field_rank(RKMastery.MAX_FIELD_MASK)==5,"all fifteen missions allow 45 stars and max weapon mastery")
	# Migrate an actual version-eight profile: retain licences, inventory
	# and cash, grant only the bronze guaranteed by its old certification.
	var legacy:Dictionary =Profile._defaults()
	legacy.schema_version=8
	legacy.erase("mastery");legacy.erase("weapon_seals")
	legacy.career[0]=[1,1,0]
	legacy.coins=1234.5
	legacy.weapons.broom=3
	legacy.total_kills=80
	var f:=FileAccess.open(Profile.SAVE_PATH,FileAccess.WRITE)
	f.store_string(JSON.stringify(legacy));f.close()
	check(Profile.load_profile() and Profile.coins==1234.5 and Profile.weapons.broom==3 and Profile.unlocked_difficulty()==1,"version eight migration preserves coins, purchases, rank and licence")
	check(Profile.mastery_stars()==2 and Profile.mastery[0]==[10,10,0] and Profile.weapon_seals.is_empty(),"old certifications establish only guaranteed bronze, not invented weapon seals")
	check(Profile.save_profile() and JSON.parse_string(FileAccess.get_file_as_string(Profile.SAVE_PATH)).schema_version==Profile.SCHEMA_VERSION,"migration saves current schema")
	# Actual mission, actual player kill method, actual bags and actual exit.
	Profile._apply(Profile._defaults())
	Profile.coins=500;Profile.quality=0;Profile.touch=false
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await ticks(2)
	game.show_mastery()
	await ticks(2)
	var available:=0
	var locked:=0
	for node in game.screen.find_children("*","Button",true,false):
		if node.text=="PREPARAR" and not node.disabled:available+=1
		elif node.text=="BLOQUEADO" and node.disabled:locked+=1
	check(available==3 and locked==12,"mastery menu displays fifteen contracts and respects licence locks")
	game.show_specializations()
	await ticks(2)
	var academy_buttons:=0
	var academy_locked:=true
	for node in game.screen.find_children("Equipment_*","Button",true,false):
		academy_buttons+=1
		academy_locked=academy_locked and node.disabled
	check(academy_buttons==6 and academy_locked,"academy shows six gated training choices")
	game.difficulty=0;game.mode=1;game.start_match()
	await Mission.arrival(game)
	for rat in get_tree().get_nodes_in_group("rats"):rat.queue_free()
	game.active_rats=0
	await ticks(2)
	for i in 15:
		var rat:=field_rat()
		if i<6:game.player.apply_weapon_hit(rat,999,rat.global_position,Vector3.FORWARD)
		else:rat.hit(999,"snap")
	check(game.cleanup_mode and game.kills==15 and game.player.personal_kills==6,"real player attack tracks six personal eliminations, not nine other eliminations")
	await Mission.collect_all(game)
	check(game.cleanup.delivered==15 and Profile.cargo_delivered==15,"all fifteen delivered by actual cleanup journal")
	await Mission.depart(game)
	check(game.settled and game.result_success and Profile.mastery[0][1]==15 and Profile.mastery_stars()==3 and Profile.field_mask("broom")==2,"real departure earns gold and one stamp")
	var result_text:=""
	for node in game.screen.find_children("*","Label",true,false):result_text+=" "+node.text
	check(result_text.contains("Nueva medalla") and result_text.contains("Nuevo sello de arma"),"results disclose the newly earned mastery credentials")
	print("RK MASTERY ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
