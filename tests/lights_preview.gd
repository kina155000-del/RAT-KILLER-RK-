extends Node
# Movie Writer-only scene. Setup occurs before the logged clip boundary.
# Every visible interaction uses the original E key and live room light.
var game:Node
var checks:=0
var fails:=0
func _ready()->void:call_deferred("run")
func frames(n:int)->void:
	for i in n:await get_tree().physics_frame
func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=code;e.pressed=down
	Input.parse_input_event(e)
	await frames(2)
func check(ok:bool,msg:String)->void:
	checks+=1
	print("LIGHTS_MOVIE_CHECK ",ok," ",msg)
	if not ok:fails+=1
func turn_to(target:Vector3,n:int)->void:
	var p:RKPlayer=game.player
	var diff:=target-p.camera.global_position
	var yaw:=atan2(-diff.x,-diff.z)
	var pitch:=atan2(diff.y,Vector2(diff.x,diff.z).length())
	var from_yaw:=p.rotation.y
	var from_pitch:=p.pitch
	for i in n:
		var t:=float(i+1)/float(n)
		t=t*t*(3.0-2.0*t)
		p.rotation.y=lerp_angle(from_yaw,yaw,t)
		p.pitch=lerpf(from_pitch,pitch,t)
		p.pivot.rotation.x=p.pitch
		await frames(1)
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=1;Profile.touch=false
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.mode=0;game.start_match()
	while game.state=="arrival":await get_tree().process_frame
	for rat in get_tree().get_nodes_in_group("rats"):rat.set_physics_process(false)
	var p:RKPlayer=game.player
	var stage:RKHouse=game.stage
	var sw:Dictionary=stage.switches.sala
	var target:Vector3=sw.pos+sw.normal*.09
	var fixture:Vector3=stage.room_lights.sala.fixtures[0].global_position
	# Initial room cut before clip begins. Actual camera moves thereafter.
	p.global_position=Vector3(-1.8,.10,4.10)
	await frames(8)
	await turn_to(target,1)
	await frames(3)
	print("LIGHTS_CLIP_START process_frame=",Engine.get_process_frames()," rendered_frame=",Engine.get_frames_drawn())
	check(stage.room_lights.sala.on,"room starts lit")
	await frames(20)
	await key(KEY_W,true);await frames(10);await key(KEY_W,false)
	await turn_to(target,12)
	await frames(8)
	check(stage.current_switch=="sala" and stage.light_prompt.visible,"physical switch visible and reachable")
	await key(KEY_E,true);await key(KEY_E,false)
	await frames(25)
	check(not stage.room_lights.sala.on and not stage.room_lights.sala.lights[0].visible,"actual E extinguishes room")
	await turn_to(fixture,44)
	await frames(35)
	await turn_to(target,44)
	await frames(12)
	await key(KEY_E,true);await key(KEY_E,false)
	await frames(24)
	check(stage.room_lights.sala.on and stage.room_lights.sala.lights[0].visible,"actual E restores room")
	await turn_to(fixture,44)
	await frames(36)
	print("LIGHTS_CLIP_END process_frame=",Engine.get_process_frames()," rendered_frame=",Engine.get_frames_drawn())
	print("RK LIGHTS MOVIE ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
