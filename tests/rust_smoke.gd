extends Node
## Independent cross-language parity using the original stable calculations.
var checks:=0
var failures:=0
func _ready():call_deferred("run")
func check(ok:bool,description:String)->void:
	checks+=1
	print("PASS: " if ok else "FAIL: ",description)
	if not ok:failures+=1
func reference_species(difficulty:int,rng:RandomNumberGenerator)->String:
	if rng.randf()<RKRules.gold_chance():return "gold"
	if rng.randf()<RKRules.difficulties()[difficulty].mutants:
		var n:=rng.randf()
		if difficulty>=3 and n<.24:return "tank"
		if difficulty>=2 and n<.48:return "radio"
		return "mutant"
	if rng.randf()<.12+difficulty*.035:return "fast"
	return "mouse" if rng.randf()<RKRules.mouse_chance() else "common"
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	check(RKRustCore.native_version()=="rk-native 0.1.0","native extension loaded, no GDScript fallback")
	var contract:=RKRustMission.new()
	contract.reset(180.0)
	for i in 20:contract.spawn()
	var gold:Dictionary=contract.eliminate("gold",0.0,0,0,true)
	var mouse:Dictionary=contract.eliminate("mouse",0.0,0,0,false)
	var step:Vector2i=contract.advance(.02,true,0)
	contract.spawn()
	check(gold.reward==500.0 and mouse.reward==1.0 and step.y==1 and contract.get_active_rats()==19 and contract.get_respawn_queue()==1 and contract.get_kills()==2,"native contract state preserves gold reward, exact lower-floor respawn and live population")
	var motion:=RKRustLocomotion.new()
	motion.queue_jump(true)
	var jump:Dictionary=motion.step(Basis.IDENTITY,Vector2(1,0),false,true,0.0,.016,1.0,1.0,1.0)
	motion.toggle(true)
	motion.posture(1.0,true)
	check(is_equal_approx(float(jump.velocity.y),4.5) and motion.get_jump_count()==1 and is_equal_approx(motion.get_crouch_height(),1.05) and is_equal_approx(motion.eye(),.94),"native player owns jump buffer, posture and camera height")
	var pickup:=RKRustVehicle.new()
	var arrival:=pickup.begin_arrival()
	var arrived:=pickup.tick(4.0)
	var loaded:=pickup.add_cargo(8)
	var overflow:=pickup.add_cargo(1)
	var boarded:=pickup.begin_board()
	var go:=pickup.request_departure()
	var start_departure:=pickup.tick(.8)
	var departed:=pickup.tick(4.0)
	check(arrival and arrived==1 and loaded and not overflow and boarded and go==1 and start_departure==3 and departed==4 and pickup.tick(1.0)==0,"native pickup lifecycle accepts only one departure and respects real cargo capacity")
	var future:Dictionary =Profile._defaults()
	future.schema_version=12
	var bad:Dictionary =Profile._defaults()
	bad.coins="not money"
	check(RKRustCore.normalize_profile(future,Profile._defaults(),{}).status=="future" and RKRustCore.normalize_profile(bad,Profile._defaults(),{}).status=="invalid","Rust save validator rejects future schemas and corrupt value types")

	var same:=true
	for id in RKRules.weapon_order():
		for level in range(1,11):
			var old:Dictionary=RKRules.weapons()[id]
			var got:=RKRules.weapon_stats(id,level)
			var n:=level-1
			same=same and int(got.damage)==roundi(old.damage*(1+n*.12)) and is_equal_approx(got.cooldown,old.cooldown*pow(.965,n))
			same=same and int(got.mag)==int(old.mag)+(floori(n/3.0) if int(old.mag)>0 else 0)
			var expected:=roundi(maxf(float(old.price),100.0)*.15*pow(1.25,n))
			same=same and RKRules.upgrade_price(id,level)==expected
	check(same,"all 13 item level curves and prices have exact stable parity")
	same=true
	for id in RKRules.equipment_upgrades():
		var values:Array=RKRules.equipment_upgrades()[id].values
		for level in range(1,values.size()+1):
			same=same and is_equal_approx(float(RKRules.equipment_value(id,level)),float(values[level-1]))
	check(same,"all twenty progression tracks preserve values")
	same=true
	for d in 5:
		var old:=RandomNumberGenerator.new();old.seed=91071+d
		var native:=RandomNumberGenerator.new();native.seed=91071+d
		for i in 5000:
			if reference_species(d,old)!=RKRules.roll_species(d,native):same=false;break
		same=same and old.state==native.state
	check(same,"25,000 identical seeded population selections and RNG state")
	var raw:Dictionary =Profile._defaults()
	var result:Dictionary=RKRustCore.redeem(raw,"RKMAX")
	check(raw.weapons.size()==1 and result.weapons.size()==13 and result.career==raw.career and result.mastery==raw.mastery,"Rust returns a new transaction without inventing credentials")
	# A real save/reload normalizes the extra-helper list to Array[int].
	var typed:Array[int]=[1,0]
	var owned:Dictionary =Profile._defaults()
	owned.coins=10000.5
	owned.career[0][1]=2
	owned.equipment["collector"]=3
	owned.helper_slots["collector"]=typed
	var changed:Dictionary=RKRustCore.change_profile(owned,"upgrade_helper","collector",1,1,0)
	check(not changed.is_empty() and changed.coins==7040.5 and changed.helper_slots.collector==[2,0] and owned.helper_slots.collector==[1,0],"typed helper arrays survive native transaction after normalized reload")
	Profile._apply(owned)
	check(Profile.save_profile() and Profile.load_profile() and Profile.upgrade_helper("collector",1,1) and Profile.helper_levels("collector")==[2,2,0] and Profile.coins==7040.5 and not Profile.upgrade_helper("collector",1,1),"real normalized save, native upgrade and duplicate rejection preserve exact roster and wallet")
	var bag_data:Dictionary={1:{"ids":[10,11],"units":3,"state":"carried"},2:{"ids":[12],"units":4,"state":"carried"}}
	var records:Dictionary={10:{"state":"bag","reward":0.5},11:{"state":"bag","reward":1.0},12:{"state":"bag","reward":5.0}}
	var ids:Array[int]=[1,2]
	var plan:=RKRustCore.plan_deposit(ids,bag_data,records,"carried",2)
	check(plan.count==3 and is_equal_approx(plan.amount,6.5) and plan.manifest==[10,11,12],"Rust cargo manifest retains count, value and stable record order")
	ids=[1,1]
	check(RKRustCore.plan_deposit(ids,bag_data,records,"carried",2).is_empty(),"duplicate virtual cargo rejected")
	var index:=RKSpatialRectIndex.new()
	var footprints:Array[Dictionary]=[
		{"rect":Rect2(-3.15,-0.77,2.2,1.3),"bottom":0.0,"top":0.5},
		{"rect":Rect2(.8,1.5,.33,4.0),"bottom":.6,"top":1.0},
		{"rect":Rect2(4.5,-3.5,2.4,2.1),"bottom":-.2,"top":.4}]
	var rng:=RandomNumberGenerator.new();rng.seed=9919
	same=true
	for i in 20000:
		var p:=Vector2(rng.randf_range(-7,7),rng.randf_range(-7,7))
		var radius:=rng.randf_range(.05,1.8)
		var height:=rng.randf_range(.15,.8)
		var expected:=false
		for obstacle:Dictionary in footprints:
			if float(obstacle.bottom)>=height+.015 or float(obstacle.top)<.015:continue
			if (obstacle.rect as Rect2).grow(radius).has_point(p):expected=true;break
		same=same and expected==index.blocks_height(footprints,p,radius,height)
	check(same,"20,000 independent exact Rust height-and-footprint decisions")
	print("RK NATIVE PARITY ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
