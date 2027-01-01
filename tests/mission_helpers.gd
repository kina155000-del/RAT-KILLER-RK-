extends Node
const Helper=preload("res://tests/mission_helper.gd")
const IDS=["combat_assistant","collector","assistant"]
var game:Node
var checks:=0
var fails:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if ok:print("PASS ",label)
	else:
		fails+=1
		push_error("FAIL: "+label)
func _ready()->void:call_deferred("run")
func tick(n:int=3)->void:
	for i in n:await get_tree().process_frame
func toggle(id:String)->CheckButton:
	return game.screen.find_child("MissionHelper_"+id,true,false) as CheckButton
func btn(text_value:String)->Button:
	for button:Button in game.screen.find_children("*","Button",true,false):
		if button.text==text_value:return button
	return null
func key(code:Key)->void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=code;e.physical_keycode=code;e.pressed=down
		Input.parse_input_event(e)
		await tick(2)
func pad(code:JoyButton)->void:
	for down in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.device=0;e.button_index=code;e.pressed=down
		Input.parse_input_event(e)
		await tick(2)
func click(control:Control)->void:
	control.grab_focus()
	await tick()
	var at:=control.get_global_rect().get_center()
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.position=at;e.global_position=at
		e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down
		get_viewport().push_input(e,true)
		await tick(2)
func all_on()->bool:
	for id in IDS:
		var b:=toggle(id)
		if b==null or b.disabled or not b.button_pressed or not game.helper_selected(id):return false
	return true
func all_off()->bool:
	for id in IDS:
		if toggle(id).button_pressed or game.helper_selected(id):return false
	return true

func start_selected()->void:
	btn("INICIAR MISIÓN").grab_focus()
	await tick()
	await key(KEY_ENTER)
	await tick(4)
	assert(game.state=="arrival")
	await Helper.arrival(game)
func actual_subset(expected:Array)->bool:
	return is_instance_valid(game.combat_helper)==("combat_assistant" in expected) and is_instance_valid(game.cleanup.collector)==("collector" in expected) and is_instance_valid(game.cleanup.assistant)==("assistant" in expected)
func finish_and_repeat()->void:
	# Use the real board/departure and retry controls; keep a deterministic
	# test fixture by preventing unrelated random kills while inspecting spawns.
	if is_instance_valid(game.combat_helper):game.combat_helper.cease()
	if is_instance_valid(game.cleanup.collector):game.cleanup.collector.set_physics_process(false)
	if is_instance_valid(game.cleanup.assistant):game.cleanup.assistant.set_physics_process(false)
	for r in get_tree().get_nodes_in_group("rats"):r.queue_free()
	await tick(2)
	await Helper.depart(game)
	assert(game.state=="result" and game.settled)
	btn("REPETIR MISIÓN").grab_focus()
	await tick()
	await pad(JOY_BUTTON_A)
	await tick(3)
	assert(game.state=="menu" and toggle("collector")!=null)

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=0
	Profile.violence=0
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await tick()
	game.open_match_setup()
	await tick()
	var disabled:=true
	for id in IDS:
		var b:=toggle(id)
		disabled=disabled and b!=null and b.disabled and b.focus_mode==Control.FOCUS_NONE and not b.button_pressed and b.text.contains("NO CONTRATADO")
	check(disabled,"all three unowned helpers are disabled and clearly labelled")
	check(not game.set_helper_selection("collector",true) and not game.set_helper_selection("assistant",true) and not game.set_helper_selection("combat_assistant",true),"direct attempt cannot select unowned helpers")
	await start_selected()
	check(actual_subset([]),"unowned helpers never spawn through actual mission entry")
	await finish_and_repeat()
	# Purchase via existing max code in a disposable profile; retain exact upgrades.
	game.show_lobby()
	check(Profile.redeem_secret_code("RKMAX").ok,"existing upgrade code buys all helpers")
	var equipment:=Profile.equipment.duplicate()
	game.open_match_setup()
	await tick()
	check(all_on(),"fresh prepare contract enables all owned helpers by default")
	toggle("combat_assistant").grab_focus()
	await tick()
	await key(KEY_SPACE)
	check(not toggle("combat_assistant").button_pressed and not game.helper_selected("combat_assistant"),"real keyboard toggles combat helper")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(get_viewport().gui_get_focus_owner()==toggle("collector"),"TV D-pad reaches collector toggle")
	await pad(JOY_BUTTON_A)
	check(not toggle("collector").button_pressed and not game.helper_selected("collector"),"TV A toggles collector")
	await click(toggle("assistant"))
	check(all_off(),"touch-emulated mouse click independently toggles transport")
	var opts:Array=game.screen.find_children("*","OptionButton",true,false)
	opts[1].select(1)
	opts[1].item_selected.emit(1)
	await tick(3)
	check(all_off() and game.mode==1,"same preparation preserves all choices across mode rebuild")
	# Opt out of the assisted contract entirely.
	await start_selected()
	check(actual_subset([]),"all-off opted-out mission spawns neither robot nor combat assistant")
	check(Profile.equipment==equipment,"mission options never sell or downgrade equipment")
	await finish_and_repeat()
	check(all_on(),"repeat opens fresh selectable contract with default owned crew")
	# Each independent selection must produce exactly one mission helper.
	for only in IDS:
		for id in IDS:
			toggle(id).button_pressed=id==only
		var exact:=true
		for id in IDS:exact=exact and game.helper_selected(id)==(id==only)
		check(exact,"selected exactly "+only)
		await start_selected()
		check(actual_subset([only]),"actual mission spawns only "+only)
		await finish_and_repeat()
		check(all_on(),"next preparation defaults again after "+only)
	# Back to lobby discards unlaunched choices, not equipment.
	toggle("assistant").button_pressed=false
	game.show_lobby()
	await tick()
	var lobby:=btn("JUGAR  →")
	lobby.grab_focus()
	await key(KEY_ENTER)
	await tick()
	check(all_on(),"back to lobby resets only abandoned preparation choices")
	await start_selected()
	check(actual_subset(IDS),"default mission retains historical all-owned behavior")
	await finish_and_repeat()
	check(Profile.equipment==equipment and Profile.load_profile() and Profile.equipment==equipment,"all purchases intact after selections, departure and profile reload")
	print("RK MISSION HELPERS ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
