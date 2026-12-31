extends Node
const Mission=preload("res://tests/mission_helper.gd")
const NEW_IDS=["arcade_bomb","toxic_bait","toxic_cloud"]
var game:Node
var checks:=0
var fails:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if ok:print("PASS: ",label)
	else:fails+=1;push_error("FAIL: "+label)

func ticks(n:int=4)->void:
	for i in n:await get_tree().physics_frame
	await get_tree().process_frame

func _ready()->void:call_deferred("run")
func start(id:String)->RKTrap:
	if game.state in ["playing","paused"]:await Mission.depart(game)
	check(Profile.equip_trap(id),"equipped "+id)
	game.mode=1
	game.difficulty=0
	game.start_match()
	await Mission.arrival(game)
	for r in get_tree().get_nodes_in_group("rats"):
		r.remove_from_group("rats")
		r.queue_free()
	game.active_rats=0
	game.player.global_position=Vector3(0,.06,10.5)
	game.player.rotation.y=0
	Mission.aim(game,Vector3(0,0,8.2))
	await ticks()
	check(game.trap_kit.use(),"actual placement action "+id)
	var list:Array[RKTrap]=game.trap_kit.placed()
	check(list.size()==1 and list[0].kind==id and game.trap_kit.in_bag()==2,"one virtual item placed "+id)
	return list[0]

func spawn(p:Vector3,kind:String="common",hold_target:bool=true)->RKRat:
	var r:=RKRat.new()
	game.world.add_child(r)
	r.global_position=p
	r.setup(kind,game.stage,game.player,1.0)
	r.impact_fx=game.cleanup.effects
	r.eliminated.connect(game.on_rat_eliminated)
	game.active_rats+=1
	r.add_to_group("rats")
	if hold_target:r.hold(5)
	return r

func owned(entries:Array,id:int)->int:
	var count:=0
	for entry in entries:
		if entry.owner==id:count+=1
	return count

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":
		get_tree().quit(2);return
	Profile._apply(Profile._defaults())
	Profile.quality=1
	Profile.violence=2
	Profile.coins=100000
	Profile.total_kills=1000
	Profile.touch=false
	for id in NEW_IDS:check(Profile.buy_trap(id),"purchase "+id)
	check(Profile.save_profile() and Profile.load_profile(),"profile persists")
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await ticks()
	var trap:=await start("arcade_bomb")
	var r:=spawn(trap.global_position+Vector3(.20,0,.12))
	var k:=r.get_instance_id()
	await ticks(8)
	var fx=game.cleanup.effects
	check(r.dead and r.retained and trap.spent and game.kills==1 and game.earned==0,"one explosive arcade defeat")
	check(game.cleanup.records[k].source=="arcade_bomb" and game.cleanup.records[k].reward==1.0 and game.cleanup.records[k].total_burst,"original ledger, no extra reward")
	check(r.get_meta("rk_total_burst",false) and r.model.visible and r.model.find_child("RatBody",true,false)!=null and r.has_node("ArcadeRemnant"),"full mode shows exterior remnant and one pickup token")
	check(owned(fx.fragments,k)==10 and owned(fx.marks,k)>1 and owned(fx.particles,k)==2,"bounded explosion visual effects")
	r.hit(999,"arcade_bomb")
	check(game.kills==1,"no repeated elimination")
	game.player.global_position=r.global_position+Vector3(0,.06,.6)
	Mission.aim(game,game.cleanup.records[k].position+Vector3.UP*.06)
	check(game.cleanup.collect(k) and not game.cleanup.collect(k) and owned(fx.fragments,k)==0,"single collection clears all fragments")
	game.player.global_position=game.vehicle.load_position()+Vector3(0,.12,0)
	Mission.aim_load(game)
	game.interact()
	check(game.cleanup.delivered==1 and game.cleanup.delivered_reward==1.0 and game.earned==1.0,"truck delivery pending once")
	await Mission.depart(game)
	check(game.state=="result","settlement after actual departure")

	for mode:int in [0,1]:
		Profile.violence=mode
		trap=await start("arcade_bomb")
		r=spawn(trap.global_position+Vector3(.2,0,.1))
		k=r.get_instance_id()
		await ticks(8)
		fx=game.cleanup.effects
		check(r.dead and r.model.visible and not r.has_meta("rk_total_burst") and owned(fx.fragments,k)==0,"filtered mode retains silhouette "+str(mode))
		check(owned(fx.marks,k)==mode and owned(fx.particles,k)==mode,"filtered visual effects "+str(mode))
	Profile.violence=2
	trap=await start("toxic_bait")
	r=spawn(trap.global_position+Vector3(.1,0,.08))
	k=r.get_instance_id()
	await ticks(8)
	check(not r.dead and r.hp==26 and r.arcade_statuses.has("toxic_bait") and trap.spent,"bait applies timed fictional state, not instant defeat")
	var previous:Dictionary=r.arcade_statuses["toxic_bait"].duplicate()
	r.apply_arcade_status("toxic_bait",999)
	check(r.arcade_statuses["toxic_bait"]==previous,"same status cannot stack while active")
	await ticks(40)
	check(not r.dead and r.hp<26,"bait damage progresses")
	await ticks(100)
	check(r.dead and game.kills==1 and game.cleanup.records[k].source=="toxic_bait" and r.arcade_statuses.is_empty(),"timed state emits one death ledger")

	trap=await start("toxic_cloud")
	r=spawn(trap.global_position+Vector3(.12,0,.06))
	k=r.get_instance_id()
	await ticks(8)
	check(trap.cloud_remaining>0 and not r.dead and r.arcade_statuses.has("toxic_cloud"),"cloud activates timed field")
	check(not game.trap_kit.pick_up(trap),"active field cannot be removed prematurely")
	var late:=spawn(trap.global_position+Vector3(.5,0,.1))
	var other:=spawn(trap.global_position+Vector3(.1,-2.8,.1))
	other.set_physics_process(false)
	await ticks(30)
	check(late.arcade_statuses.has("toxic_cloud") and not other.arcade_statuses.has("toxic_cloud"),"late entrant affected, other storey unaffected")
	await ticks(120)
	check(r.dead and late.dead and game.kills==2 and game.cleanup.records[k].source=="toxic_cloud" and not other.dead,"cloud kills once per subject")
	await ticks(70)
	check(trap.cloud_remaining==0 and game.trap_kit.pick_up(trap) and game.trap_kit.in_bag()==3,"expired field returns kit slot")
	print("RK ARCADE ITEMS ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
