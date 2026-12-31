extends Node
# Native Godot Movie Writer harness; separate from game entry. The first
# scene setup cut is explicitly marked in logs for trimming. All movement
# after CROUCH_CLIP_START uses actual gameplay inputs and physical geometry.
var game: Node
var fails:=0
var checks:=0
func _ready()->void:call_deferred("run")
func frames(n:int)->void:
	for i in n:await get_tree().physics_frame
func key(code:Key,pressed:bool)->void:
	var event:=InputEventKey.new()
	event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event)
	await frames(2)
func toggle()->void:
	await key(KEY_C,true);await key(KEY_C,false)
func check(ok:bool,tag:String)->void:
	checks+=1
	print("CROUCH_MOVIE_CHECK ",ok," ",tag," x=",game.player.position.x," eye=",game.player.pivot.position.y)
	if not ok:fails+=1
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":
		get_tree().quit(2);return
	Profile.quality=1
	Profile.touch=true
	Profile.weapons={"broom":1}
	Profile.equipped_weapon="broom"
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.tv_mode=false
	game.mode=0
	game.difficulty=0
	game.start_match()
	while game.state=="arrival":await get_tree().process_frame
	for rat in get_tree().get_nodes_in_group("rats"):rat.set_physics_process(false)
	var p:RKPlayer=game.player
	# Setup shot only: start outside the actual shelf, not behind any collider.
	# Trim everything before the marker (road arrival remains useful separately).
	p.global_position=Vector3(7.5,0.1,-7.15)
	p.rotation.y=-PI/2
	p.pitch=-0.13
	p.pivot.rotation.x=p.pitch
	await frames(8)
	game.update_hud()
	print("CROUCH_CLIP_START process_frame=",Engine.get_process_frames()," rendered_frame=",Engine.get_frames_drawn())
	check(not p.is_crouching(),"standing outside shelf")
	await frames(30)
	await key(KEY_W,true)
	await frames(25)
	await key(KEY_W,false)
	check(p.position.x<8.35,"stand collision at shelf")
	await frames(20)
	await toggle()
	await frames(20)
	check(p.is_crouching(),"smooth lowering")
	await frames(15)
	await key(KEY_W,true)
	await frames(34)
	await key(KEY_W,false)
	check(p.position.x>8.70 and p.position.x<10.0,"walk physically inside shelf")
	await frames(24)
	await toggle()
	await frames(45)
	check(p.is_crouching() and not p.crouch_requested and not p.can_stand(),"stand blocked by real overhead geometry")
	await key(KEY_S,true)
	await frames(60)
	await key(KEY_S,false)
	await frames(30)
	check(p.position.x<8.2 and not p.is_crouching(),"walks backward into clear headroom and stands")
	print("CROUCH_CLIP_END process_frame=",Engine.get_process_frames()," rendered_frame=",Engine.get_frames_drawn())
	print("RK CROUCH MOVIE ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
