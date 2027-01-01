extends Node
const Mission=preload("res://tests/mission_helper.gd")
var checks:=0
var fails:=0
func check(ok: bool,title: String) -> void:
	checks+=1
	if ok:print("PASS ",title)
	else:
		fails+=1
		push_error("FAIL "+title)

func _ready() -> void:call_deferred("run")
func run() -> void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_startup_qa"):
		get_tree().quit(2);return
	Profile.quality=1
	check(ProjectSettings.get_setting("application/run/main_scene")=="res://startup.tscn","project opens with lightweight startup scene")
	var init:=Time.get_ticks_usec()
	var boot: Node=load("res://startup.tscn").instantiate()
	boot.auto_enter=false
	add_child(boot)
	check(boot.pending and boot.progress.visible and not boot.retry.visible,"real loading screen requests threaded equipped art")
	var packed: PackedScene=await boot.loaded
	check(is_instance_valid(packed) and boot.progress.value==100,"threaded art finished and actual main scene is ready")
	var before:=Time.get_ticks_usec()
	var game: Node=packed.instantiate()
	add_child(game)
	var build_ms:=float(Time.get_ticks_usec()-before)/1000.0
	var scene_nodes: int=game.stage.find_children("*","Node",true,false).size()
	print("RK STARTUP METRICS total_ms=",float(Time.get_ticks_usec()-init)/1000.0," lobby_build_ms=",build_ms," preview_nodes=",scene_nodes)
	boot.queue_free()
	check(game.state=="lobby" and game.stage.get_meta("rk_lightweight_preview",false),"fast lobby ready")
	check(scene_nodes<250 and game.stage.find_children("*","CollisionObject3D",true,false).is_empty(),"bounded exterior shell without gameplay physics")
	check(game.stage.room_lights.is_empty() and game.stage.rat_navigation==null and game.stage.basement==null,"no indoor circuits, navigation, basement or gameplay processing")
	check(RKHouseDecor.art_cache().is_empty() and RKExtractionVehicle.model_cache()==null and RKVisuals.character_scenes().size()==1,"no room models, pickup or rat assets loaded at boot")
	check(is_instance_valid(game.lobby_avatar) and game.lobby_avatar.has_node("EquippedWeapon") and game.lobby_camera.current,"equipped avatar and facade remain live 3D")
	check(not game.stage.lighting.shadow_enabled,"static lobby does not allocate shadow maps")
	game.show_match_setup()
	game.request_match()
	check(game.state=="loading" and game.player==null,"mission displays loading state before building")
	game.request_match()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	check(game.state=="arrival" and game.stage.get_meta("rk_lightweight_preview",false)==false and game.stage.basement!=null,"full map only loaded for actual contract")
	check(game.stage.find_children("*","CollisionObject3D",true,false).size()>100 and not RKHouseDecor.art_cache().is_empty() and RKExtractionVehicle.model_cache()!=null,"mission retains models, collisions and pickup")
	await Mission.arrival(game)
	check(game.state=="playing" and game.active_rats==20 and game.stage.lighting.shadow_enabled,"full mission population and chosen quality")
	await Mission.depart(game)
	game.build_lobby()
	game.show_lobby()
	check(game.state=="lobby" and game.stage.get_meta("rk_lightweight_preview",false) and game.stage.find_children("*","CollisionObject3D",true,false).is_empty(),"return uses same lightweight preview")
	game.queue_free()
	packed=null
	await get_tree().process_frame
	await get_tree().process_frame
	print("RK STARTUP ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
