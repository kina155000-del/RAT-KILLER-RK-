extends Node
# Native Movie Writer route for the fictional RK in-game equipment catalog.
# No transactions are made: all controls are actual menu input events.
var game:Node
var catalog:RKShopCatalog
var checks:=0
var fails:=0
const ROTATION_SPEED:=.90
func _ready()->void:call_deferred("run")

func tick(n:int=1)->void:
	for i in n:await get_tree().process_frame

func check(ok:bool,msg:String)->void:
	checks+=1
	print("ARSENAL_MOVIE_CHECK ",ok," ",msg)
	if not ok:fails+=1

func press_key(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=code;e.keycode=code;e.pressed=down
	Input.parse_input_event(e)
	await tick(2)

func tap_key(code:Key)->void:
	await press_key(code,true);await press_key(code,false)

func pad(code:JoyButton)->void:
	for down in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.device=0;e.button_index=code;e.pressed=down
		Input.parse_input_event(e)
		await tick(2)

func axis(which:JoyAxis,value:float)->void:
	var e:=InputEventJoypadMotion.new()
	e.device=0;e.axis=which;e.axis_value=value
	Input.parse_input_event(e)

func wheel(scroll:ScrollContainer,down:bool,factor:float=1.0)->void:
	var center:=scroll.get_global_rect().get_center()
	var e:=InputEventMouseButton.new()
	e.position=center;e.global_position=center
	e.button_index=MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP
	e.pressed=true;e.factor=factor
	get_viewport().push_input(e,true)
	await tick(2)

func show_detail(scroll:ScrollContainer)->bool:
	# The real shop intentionally has a scrollable detail panel. At 720p
	# compact cards cannot fit all rows at once. Scroll through the authored
	# description and hold every complete stat row in view during the clip.
	var seen:Dictionary={}
	for i in 42:
		var panel:=scroll.get_global_rect()
		var label:=catalog.stats.get_global_rect()
		var row_h:=label.size.y/3.0
		var current_visible:=0
		var newly_visible:=false
		for j in 3:
			var row_top:=label.position.y+row_h*float(j)
			var row_bottom:=row_top+row_h
			if row_top>=panel.position.y-.5 and row_bottom<=panel.end.y+.5:
				current_visible+=1
				if not seen.has(j):
					seen[j]=true
					newly_visible=true
		if newly_visible:await tick(12)
		if current_visible==3:return true
		var old:=scroll.scroll_vertical
		await wheel(scroll,true,.65)
		if scroll.scroll_vertical==old:
			# Native scrolling has reached its end. Some layouts (starter
			# with Upgrade) need two views to display all three complete rows.
			return seen.size()==3
	return seen.size()==3

func orbit_one(id:String)->void:
	var stats:Dictionary=RKRules.weapon_stats(id,1)
	var product:=catalog.display_model.find_child("Weapon_"+id,true,false)
	check(catalog.entries[catalog.selected_index].id==id and catalog.display_model.name=="Model_"+id and is_instance_valid(product) and str(product.get_meta("rk_weapon_asset",""))=="res://assets/arsenal/weapon_%s.glb"%id and product.find_children("*","MeshInstance3D",true,false).size()>0,"exact original in-game GLB "+id)
	check(catalog.title.text==stats.name and catalog.stats.text.contains("NIVEL    1 / %d"%RKRules.MAX_WEAPON_LEVEL) and catalog.stats.text.contains("DAÑO    %d"%stats.damage) and catalog.stats.text.contains("CADENCIA    %.2fs"%stats.cooldown),"actual game-only stats "+id)
	check(id=="broom" or catalog.price_label.text=="%d MONEDAS"%RKRules.weapons()[id].price,"actual virtual price "+id)
	var scroll:=catalog.find_child("ProductDetailsScroll",true,false) as ScrollContainer
	# Return to top using actual mouse wheel so the title and cost enter the
	# frame, then show all data instead of silently clipping it.
	for i in 12:
		if scroll.scroll_vertical==0:break
		await wheel(scroll,false,5.0)
	print("ARSENAL_ITEM_BEGIN ",id," process_frame=",Engine.get_process_frames()," rendered_frame=",Engine.get_frames_drawn())
	await tick(22)
	check(await show_detail(scroll),"all authored gameplay stat rows shown via native scroll "+id)
	# Real controller-axis input turns the same production showroom turntable.
	# Track unwrapped angular travel, with small tilt sweeps to show high and
	# low aspects; no direct model transform or synthetic frame.
	var previous:=catalog.orbit_yaw
	var sweep:=0.0
	var min_pitch:=catalog.orbit_pitch
	var max_pitch:=catalog.orbit_pitch
	var phase:=0
	axis(JOY_AXIS_RIGHT_X,ROTATION_SPEED)
	axis(JOY_AXIS_RIGHT_Y,.65)
	for i in 180:
		await tick()
		sweep+=absf(angle_difference(previous,catalog.orbit_yaw))
		previous=catalog.orbit_yaw
		min_pitch=minf(min_pitch,catalog.orbit_pitch)
		max_pitch=maxf(max_pitch,catalog.orbit_pitch)
		if phase==0 and sweep>=1.30:
			axis(JOY_AXIS_RIGHT_Y,-.80);phase=1
		elif phase==1 and sweep>=3.70:
			axis(JOY_AXIS_RIGHT_Y,.65);phase=2
		elif phase==2 and sweep>=5.10:
			axis(JOY_AXIS_RIGHT_Y,0.0);phase=3
		if sweep>=TAU:break
	axis(JOY_AXIS_RIGHT_X,0.0);axis(JOY_AXIS_RIGHT_Y,0.0)
	await tick(2)
	check(sweep>=TAU-.01 and max_pitch>=.43 and min_pitch<=-.12 and absf(angle_difference(catalog.turntable.rotation.y,catalog.orbit_yaw))<.001,"real 360° with upper/lower angles "+id)
	var stopped:=catalog.orbit_yaw
	await tick(18)
	check(is_equal_approx(catalog.orbit_yaw,stopped) and catalog.entries[catalog.selected_index].id==id and catalog.turntable.get_child_count()==1,"neutral stops orbit, selection stable "+id)
	print("ARSENAL_ITEM_END ",id," sweep_rad=",sweep," pitch=",min_pitch,",",max_pitch," process_frame=",Engine.get_process_frames()," rendered_frame=",Engine.get_frames_drawn())

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=2
	Profile.touch=false
	Profile.coins=10000
	Profile.weapons={"broom":1}
	Profile.equipped_weapon="broom"
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await tick(8)
	# Actual primary lobby keyboard selection enters the game's shop.
	await tap_key(KEY_DOWN)
	await tap_key(KEY_DOWN)
	await tap_key(KEY_ENTER)
	catalog=game.screen.get_node_or_null("ShopCatalog") as RKShopCatalog
	check(is_instance_valid(catalog) and game.state=="menu","real lobby opens live shop")
	if not is_instance_valid(catalog):get_tree().quit(1);return
	await tick(6)
	check(RKRules.weapon_order().size()==13 and catalog.entries.size()>=13,"all thirteen fictional weapon entries")
	print("ARSENAL_CLIP_START process_frame=",Engine.get_process_frames()," rendered_frame=",Engine.get_frames_drawn())
	for index in RKRules.weapon_order().size():
		if index>0:
			await pad(JOY_BUTTON_DPAD_DOWN)
			await tick(5)
		await orbit_one(RKRules.weapon_order()[index])
	check(Profile.coins==10000 and Profile.weapons=={"broom":1} and Profile.equipped_weapon=="broom","no purchases, upgrades, or wallet changes")
	print("ARSENAL_CLIP_END process_frame=",Engine.get_process_frames()," rendered_frame=",Engine.get_frames_drawn())
	print("RK ARSENAL MOVIE ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
