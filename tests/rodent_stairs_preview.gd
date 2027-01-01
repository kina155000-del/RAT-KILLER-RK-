extends Node
const H=preload("res://tests/mission_helper.gd")
var game:Node
var camera:Camera3D
var title:Label
func _ready():call_deferred("run")
func ticks(n:int):
	for i in n:await get_tree().physics_frame
func spawn(species:String,p:Vector3,n:int)->RKRat:
	var r:=RKRat.new();game.world.add_child(r);r.position=p
	r.setup(species,game.stage,game.player,1.0)
	r.rng.seed=520+n*89;r.direction=Vector3.FORWARD
	r.explore.planning_clock=.10+n*.04
	r.escape.awareness_clock=.1;r.ground_probe_clock=.25
	r.add_to_group("rats")
	return r
func shot(pos:Vector3,at:Vector3,label:String):
	camera.position=pos;camera.look_at(at);title.text=label
func run():
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=1;Profile.violence=0;Profile.touch=false
	game=load("res://main.tscn").instantiate();add_child(game);await ticks(2)
	game.mode=1;game.duration=600;game.start_match();await H.arrival(game)
	for r in get_tree().get_nodes_in_group("rats"):r.queue_free()
	for d in game.stage.doors.values():d.target_open=true
	game.player.suspend();game.player.global_position=Vector3(0,40,0)
	await ticks(38)
	if is_instance_valid(game.hud_root):game.hud_root.hide()
	camera=Camera3D.new();camera.cull_mask=3;camera.fov=65;game.world.add_child(camera);camera.current=true
	var canvas:=CanvasLayer.new();canvas.layer=20;add_child(canvas)
	title=Label.new();title.position=Vector2(28,25);title.add_theme_font_size_override("font_size",26);title.add_theme_color_override("font_color",Color("#ffcf50"));title.add_theme_color_override("font_shadow_color",Color.BLACK);title.add_theme_constant_override("shadow_offset_x",2);title.add_theme_constant_override("shadow_offset_y",2);canvas.add_child(title)
	shot(Vector3(3.72,1.12,-6.95),Vector3(7.15,-1.4,-6.95),"RK · IA de ratas | Bajando")
	var down:Array[RKRat]=[]
	for i in 3:
		down.append(spawn(["mouse","common","fast"][i],Vector3(4.35,0,-6.95+i*.12),i*2))
	await ticks(6)
	print("CLIP_START rendered_frame=",Engine.get_frames_drawn())
	await ticks(720)
	var desc:=0
	for r in down:
		desc+=r.stairs.down_count;r.queue_free()
	shot(Vector3(9.84,-2.25,-6.85),Vector3(6.05,-.70,-6.95),"RK · IA de ratas | Subiendo")
	var up:Array[RKRat]=[]
	for i in 3:
		up.append(spawn(["common","mutant","tank"][i],Vector3(9.5,-3.25,-5.6-i*.10),i*2+1))
	await ticks(900)
	var asc:=0
	for r in up:asc+=r.stairs.up_count
	print("CLIP_END rendered_frame=",Engine.get_frames_drawn()," down=",desc," up=",asc)
	get_tree().quit(0 if desc>0 and asc>0 else 1)
