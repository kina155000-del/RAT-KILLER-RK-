extends Node
# Native Movie Writer capture only. Setup cut occurs before logged start;
# all featured movement uses actual FPS controls and world collision.
var game:Node
var checks:=0
var fails:=0
func _ready()->void:call_deferred("run")
func frames(n:int)->void:
	for i in n:await get_tree().physics_frame
func press(code:Key,down:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=code;e.pressed=down
	Input.parse_input_event(e)
	await frames(2)
func check(ok:bool,msg:String)->void:
	checks+=1;print("BASEMENT_MOVIE_CHECK ",ok," ",msg," pos=",game.player.global_position)
	if not ok:fails+=1
func turn(yaw:float,pitch:float,n:int)->void:
	var p:RKPlayer=game.player
	var y0:=p.rotation.y
	var p0:=p.pitch
	for i in n:
		var t:=float(i+1)/float(n)
		t=t*t*(3.0-2.0*t)
		p.rotation.y=lerp_angle(y0,yaw,t)
		p.pitch=lerpf(p0,pitch,t)
		p.pivot.rotation.x=p.pitch
		await frames(1)
func look_at(point:Vector3,n:int)->void:
	var diff:Vector3=point-game.player.camera.global_position
	await turn(atan2(-diff.x,-diff.z),atan2(diff.y,Vector2(diff.x,diff.z).length()),n)
func walk(yaw:float,n:int,pitch:float=-.10)->void:
	await turn(yaw,pitch,20)
	await press(KEY_W,true);await frames(n);await press(KEY_W,false)
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=1;Profile.touch=false
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.mode=0
	Profile.career[0][1]=RKRules.career_required()[0]
	game.difficulty=1 # Actual 40 population; 22 in basement, not doubled.
	game.rng.seed=372773
	game.start_match()
	while game.state=="arrival":await get_tree().process_frame
	var p:RKPlayer=game.player
	var stage:RKHouse=game.stage
	# Set opening shot before the clip start. From here, no position changes.
	p.global_position=Vector3(0,.10,RKBasement.stair_z())
	await turn(-PI/2,-.20,1)
	await frames(8)
	print("BASEMENT_CLIP_START process_frame=",Engine.get_process_frames()," rendered_frame=",Engine.get_frames_drawn())
	var lower:=0
	for r in get_tree().get_nodes_in_group("rats"):
		if r.basement_level:lower+=1
	check(lower==22 and game.active_rats==40,"real lower population 22/40")
	await frames(25)
	await walk(-PI/2,68,-.08)
	check(p.global_position.x>3.0 and p.global_position.y>-.2,"walks from independent hall into rear stair vestibule")
	await walk(-PI/2,97,-.36)
	check(p.global_position.y<-3.0 and p.global_position.y>-3.5,"walk down actual ramp")
	await frames(16)
	# Walk along landing to original seventh physical circuit.
	await walk(PI,116,-.05)
	await turn(PI/2,-.12,35)
	await frames(35)
	await walk(0,25,-.10)
	await walk(PI/2,29,-.14)
	await turn(PI/2,-.10,25)
	await frames(45)
	check(p.global_position.y<-3.0 and p.global_position.x<8.4,"walks into cluttered lower aisle")
	await walk(-PI/2,29,-.08)
	await walk(0,40,-.05)
	await walk(PI/2,13,-.06)
	var sw:Dictionary=stage.switches.sotano
	await look_at(sw.pos+sw.normal*.08,20)
	await frames(10)
	check(stage.current_switch=="sotano","cellar wall switch actual reach")
	await press(KEY_E,true);await press(KEY_E,false)
	await frames(22)
	check(not stage.room_lights.sotano.on,"actual cellar switch extinguishes fixtures")
	await turn(PI/2,-.10,36)
	await frames(25)
	await look_at(sw.pos+sw.normal*.08,36)
	await press(KEY_E,true);await press(KEY_E,false)
	await frames(18)
	check(stage.room_lights.sotano.on,"actual cellar switch restores fixtures")
	await walk(-PI/2,13,-.05)
	await walk(0,46,-.08)
	# Actual short steep stairs back to upper corner.
	await turn(PI/2,-.10,30)
	await frames(20)
	check(p.global_position.y<-3.0 and p.enabled,"explores real lower room")
	await walk(PI/2,139,-.08)
	await frames(25)
	check(p.global_position.y>-.20,"walks back upstairs without teleport")
	print("BASEMENT_CLIP_END process_frame=",Engine.get_process_frames()," rendered_frame=",Engine.get_frames_drawn())
	print("RK BASEMENT MOVIE ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
