extends Node
const Helper=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if ok:print("PASS ",label)
	else:fails+=1;push_error("FAIL: "+label)
func _ready()->void:call_deferred("run")
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
func rat_at(point:Vector3)->int:
	var rat:=RKRat.new()
	game.world.add_child(rat)
	rat.position=point
	rat.setup("tank",game.stage,game.player,1.0)
	rat.set_physics_process(false)
	rat.add_to_group("rats")
	game.active_rats+=1
	rat.eliminated.connect(game.on_rat_eliminated)
	rat.hit(99999)
	return rat.get_instance_id()
func collect_bag()->int:
	game.player.global_position=Vector3(0,.12,8.7)
	await ticks(2)
	for i in 2:
		var id:=rat_at(Vector3(.35,0,8.0))
		check(game.cleanup.collect(id),"collect real tank "+str(id))
	return game.cleanup.carried
func throw_at(stand:Vector3,aim:Vector3,id:int)->bool:
	game.player.global_position=game.vehicle.truck.to_global(stand)
	await ticks(3)
	Helper.aim(game,game.vehicle.truck.to_global(aim))
	print("TRACE aim ",stand," ",aim," origin ",game.vehicle.truck.to_local(game.player.camera.global_position)," target ",game.vehicle.aimed_cargo_target(game.player.camera,6.8))
	var before:int=game.vehicle.loaded_bags
	Input.action_press("rk_throw_bag")
	await ticks(2)
	Input.action_release("rk_throw_bag")
	var started:bool=game.cleanup.flying.has(id)
	check(started,"mapped throw starts flight")
	for i in 240:
		if not game.cleanup.flying.has(id):break
		var body:CharacterBody3D=game.cleanup.flying[id].body
		if i%10==0:print("TRACE flight ",i," local ",game.vehicle.truck.to_local(body.global_position)," v ",body.velocity)
		await ticks(1)
	print("TRACE result ",game.cleanup.bags[id].state," position ",game.cleanup.bags[id].position," count ",game.vehicle.loaded_bags)
	return started and game.cleanup.bags[id].state=="delivered" and game.vehicle.loaded_bags==before+1
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0
	Profile.violence=0
	Profile.coins=10000
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.show_settings()
	await get_tree().process_frame
	var sliders:Array[Node]=game.find_children("*","HSlider",true,false)
	check(sliders.size()==1,"settings sensitivity slider present")
	if sliders.size()==1:sliders[0].value=0.9
	check(Profile.load_profile() and absf(Profile.sensitivity-.9)<.000001,"sensitivity 0.9 survives actual save/reload")
	game.mode=0
	game.duration=600
	game.start_match()
	await Helper.arrival(game)
	var trials:=[
		[Vector3(-1.48,.06,1.55),Vector3(0,1.32,1.55)],
		[Vector3(-2.7,.06,1.55),Vector3(0,1.32,1.55)],
		[Vector3(1.48,.06,1.55),Vector3(0,1.32,1.55)],
		[Vector3(0,.06,3.2),Vector3(0,1.32,1.55)],
		[Vector3(0,.06,4.4),Vector3(0,1.32,1.55)]
	]
	for i in trials.size():
		var id:=await collect_bag()
		check(await throw_at(trials[i][0],trials[i][1],id),"cargo throw "+str(i))
	print("RK CARGO THROW ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)

# Regression fixture for real truck throws.
