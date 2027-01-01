extends Node
const Mission=preload("res://tests/mission_helper.gd")
var checks:=0
var failures:=0
var game:Node

func check(ok:bool,msg:String)->void:
	checks+=1
	if ok:print("PASS: ",msg)
	else:failures+=1;push_error("FAIL: "+msg)

func _ready()->void:call_deferred("run")

func label_contains(part:String)->bool:
	for item in game.screen.find_children("*","Label",true,false):
		if item.text.contains(part):return true
	return false

func retry_button()->Button:
	for b in game.screen.find_children("*","Button",true,false):
		if b.text=="REINTENTAR GUARDADO":return b
	return null

func slider(value:float)->void:
	game.show_settings()
	await get_tree().process_frame
	var control:=game.screen.find_children("*","HSlider",true,false)[0] as HSlider
	control.value=value
	await get_tree().process_frame

func complete_contract()->void:
	game.mode=2
	game.difficulty=0
	game.start_match()
	await Mission.arrival(game)
	check(game.state=="playing" and game.active_rats==20,"easy extermination starts with twenty real rats")
	var rats:=get_tree().get_nodes_in_group("rats")
	for rat in rats:
		rat.hit(9999)
	check(game.cleanup_mode and game.pending_success and game.kills==20 and game.active_rats==0,"20 real elimination callbacks complete the objective")
	check(game.cleanup.delivered==0 and game.cleanup.delivered_reward==0.0 and game.earned==0.0,"no bodies delivered or paid before departure")

func run()->void:
	var isolated:=OS.get_environment("XDG_DATA_HOME").contains("rk_result_precision_qa") or (OS.has_feature("windows") and OS.get_environment("APPDATA").contains("rk_result_precision_qa"))
	if not isolated or OS.get_environment("RK_ISOLATED_TEST")!="1" or OS.get_environment("RK_RESULT_QA")!="1":
		get_tree().quit(2);return
	var fresh:=not FileAccess.file_exists(Profile.SAVE_PATH) and not FileAccess.file_exists(Profile.SAVE_PATH+".bak") and not FileAccess.file_exists(Profile.SAVE_PATH+".tmp")
	print("RK RESULT PRECISION ENV ",OS.get_name()," debug=",OS.is_debug_build()," fresh=",fresh)
	check(fresh and Profile.coins==0.0 and Profile.total_kills==0,"fresh zero balance")
	if not fresh:get_tree().quit(1);return
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	await slider(.9)
	check(Profile.save_error.is_empty(),"actual sensitivity slider 0.9 persisted")
	await complete_contract()
	await Mission.depart(game)
	check(game.state=="result" and game.settled and game.earned==15.0,"actual departure settles 15 contract coins, exactly the reported scenario")
	check(label_contains("Eliminados: 20 · Entregados: 0") and label_contains("Incluye pago por contrato: +15") and label_contains("Saldo guardado: 15"),"real result UI replaced pending warning with saved saldo")
	check(Profile.coins==15.0 and Profile.total_kills==20 and Profile.matches==1 and Profile.wins==1,"result updates balance and stats")
	check(Profile.career==RKRules.career_empty() and Profile.unlocked_difficulty()==0,"zero delivered does not certify the next license")
	var first:int=game.mission_id
	check(Profile.load_profile() and Profile.last_settled_session==first and Profile.coins==15.0,"contract survives reload")
	game.finish_match(true,"duplicate")
	check(Profile.coins==15.0 and Profile.matches==1,"duplicate first result cannot pay")
	game.build_lobby()
	game.show_lobby()
	await slider(1.4)
	check(Profile.save_error.is_empty(),"actual sensitivity slider 1.4 persisted")
	await complete_contract()
	var second:int=game.mission_id
	var fault:=ProjectSettings.globalize_path(Profile.SAVE_PATH+".tmp")
	check(DirAccess.make_dir_absolute(fault)==OK,"simulate an independent real disk write failure")
	await Mission.depart(game)
	check(game.state=="result" and not game.settled and game.earned==15.0 and retry_button()!=null and label_contains("Tus ganancias siguen pendientes"),"pending result retains exact contract and retry button")
	check(Profile.coins==15.0 and Profile.total_kills==20 and Profile.matches==1 and Profile.active_session==second,"failed transaction keeps existing balance and active session")
	game.start_match()
	check(game.state=="result" and game.mission_id==second,"pending result cannot be replaced by new mission")
	check(DirAccess.remove_absolute(fault)==OK,"restore test disk")
	var retry:=retry_button()
	if retry==null:get_tree().quit(1);return
	retry.pressed.emit()
	await get_tree().process_frame
	check(game.settled and game.earned==15.0 and Profile.coins==30.0 and Profile.total_kills==40 and Profile.matches==2 and Profile.wins==2,"real Retry button settles promised contract once")
	check(label_contains("Saldo guardado: 30") and not label_contains("Tus ganancias siguen pendientes"),"retry updates real result UI")
	game.finish_match(true,"duplicate")
	check(not Profile.settle(15.0,20,true,second,0,2) and Profile.coins==30.0 and Profile.matches==2,"duplicate result and direct repeat rejected")
	var saved:=Profile._snapshot()
	check(Profile.load_profile() and Profile._snapshot()==saved and Profile.last_settled_session==second and Profile.career==RKRules.career_empty(),"retried result persists, career honest and no double")
	print("RK RESULT PRECISION ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
