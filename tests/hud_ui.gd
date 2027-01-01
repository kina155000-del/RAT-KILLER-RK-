extends Node
const Mission=preload("res://tests/mission_helper.gd")
var game: Node
var checks:=0
var fails:=0

func check(ok: bool,msg: String) -> void:
	checks+=1
	if ok:print("PASS: ",msg)
	else:
		fails+=1
		push_error("FAIL: "+msg)

func _ready() -> void:call_deferred("run")
func ticks(n: int=4) -> void:
	for i in n:await get_tree().process_frame

func touch(id: int,point: Vector2,pressed: bool,cancelled: bool=false) -> void:
	var ev:=InputEventScreenTouch.new()
	ev.index=id;ev.position=point;ev.pressed=pressed;ev.canceled=cancelled
	get_viewport().push_input(ev,true)
	await ticks()

func drag(id: int,point: Vector2,delta: Vector2) -> void:
	var ev:=InputEventScreenDrag.new()
	ev.index=id;ev.position=point;ev.relative=delta
	get_viewport().push_input(ev,true)
	await ticks()

func start(tactile: bool,tv: bool) -> void:
	if game.state=="playing" or game.state=="paused":await Mission.depart(game)
	Profile.touch=tactile
	game.tv_mode=tv
	Profile.weapons["pistol"]=1
	Profile.equipped_weapon="pistol"
	Profile.traps=["snap","glue"]
	Profile.equipped_trap="snap"
	game.mode=0
	game.difficulty=0
	game.start_match()
	await Mission.arrival(game)
	await ticks()
	for rat in get_tree().get_nodes_in_group("rats"):
		rat.set_physics_process(false)

func run() -> void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_hud_qa"):
		get_tree().quit(2);return
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await ticks()
	await start(false,false)
	var h: RKGameHUD=game.hud_ui
	var p: RKPlayer=game.player
	var screen:=get_viewport().get_visible_rect()
	check(is_instance_valid(h) and h.touch==false and game.attack_control==null,"PC HUD, no touch controls")
	check(screen.encloses(h.objective_rect) and screen.encloses(h.coins_rect) and screen.encloses(h.health_rect) and screen.encloses(h.weapon_rect) and screen.encloses(h.trap_rect),"HUD panels inside 16:9")
	check(not h.objective_rect.intersects(h.coins_rect) and not h.health_rect.intersects(h.weapon_rect) and not h.trap_rect.intersects(h.weapon_rect),"status cards do not collide")
	check(h.health.max_value==p.max_hp and h.health.value==p.hp,"segmented health reads actual player HP")
	p.damage(37);game.update_hud()
	check(h.health.value==p.hp and h.health_label.text==("%d / %d" % [p.hp,p.max_hp]),"damage updates segmented health and numeric value")
	game.earned=0.5;game.kills=2;game.remaining_time=95;game.gold_time=7;game.update_hud()
	check(h.info.text=="01:35" and h.kill_label.text=="2 BAJAS","actual timer and kills rendered separately")
	check(h.coins.text==RKRules.money(0.5) and h.gold.text.contains("7"),"fractional currency and true gold timer visible")
	game.mode=1;game.update_hud();check(h.info.text.contains("/") and h.kill_label.text=="BAJAS","contract objective switches")
	game.mode=2;game.update_hud();check(h.info.text==str(game.active_rats) and h.kill_label.text=="FALTAN","extermination remaining objective switches")
	game.mode=0
	check(h.weapon.text.contains("Pistola") and h.trap.text.contains(RKRules.traps()[game.trap_kit.selected].name),"real current weapon and selected trap labels")
	var aim:=h.find_child("AimReticle",true,false) as Label
	check(is_instance_valid(aim) and aim.get_global_rect().get_center().distance_to(screen.get_center())<1,"reticle exactly centered")
	await start(true,true);h=game.hud_ui
	check(not h.touch and game.attack_control==null and game.reload_control==null and game.trap_control==null and game.pause_control==null,"TV profile hides all touch controls")
	await start(true,false);h=game.hud_ui;p=game.player
	check(h.touch and is_instance_valid(game.attack_control) and is_instance_valid(game.reload_control) and is_instance_valid(game.trap_control) and is_instance_valid(game.trap_next_control) and is_instance_valid(game.pause_control),"phone shows all five native action buttons")
	var controls: Array[Button]=[game.attack_control,game.reload_control,game.trap_control,game.trap_next_control,game.pause_control]
	var no_overlap:=true
	for i in controls.size():
		no_overlap=no_overlap and screen.encloses(controls[i].get_global_rect())
		for j in range(i+1,controls.size()):
			no_overlap=no_overlap and not controls[i].get_global_rect().intersects(controls[j].get_global_rect())
	check(no_overlap,"all touch hit areas inside viewport and independent")
	var left:=screen.size*Vector2(.17,.65)
	var fire: Vector2=game.attack_control.get_global_rect().get_center()
	await touch(1,left,true);await drag(1,left+Vector2(45,-50),Vector2(45,-50))
	check(p.move_touch==1 and p.touch_move.length()>0.5,"left thumb moves and HUD joystick tracks real axis")
	await touch(2,fire,true)
	check(game.attack_touch==2 and p.touch_fire and h.attack.held and p.move_touch==1,"right thumb attack has pressed feedback without interrupting movement")
	var yaw: float=p.rotation.y
	await drag(2,fire+Vector2(45,-15),Vector2(45,-15))
	check(not is_equal_approx(p.rotation.y,yaw),"holding attack and dragging aims")
	await touch(2,game.trap_control.get_global_rect().get_center(),false)
	check(not p.touch_fire and game.attack_touch==-1 and not h.attack.held and p.move_touch==1,"release across trap clears attack only, pressed state resets")
	p.ammo=1
	await touch(3,game.reload_control.get_global_rect().get_center(),true)
	game.update_hud()
	check(p.reloading>0 and p.move_touch==1 and h.reload.held and h.ammo_tag.text=="RECARGA","reload while walking: visual and real state")
	await touch(3,fire,false)
	check(not h.reload.held and p.move_touch==1,"reload release outside clears own feedback")
	await touch(1,fire,false)
	check(p.move_touch==-1 and p.touch_move==Vector2.ZERO,"movement released over attack clears only movement")
	var old_trap: String=game.trap_kit.selected
	await touch(4,game.trap_next_control.get_global_rect().get_center(),true)
	game.update_hud()
	check(game.trap_kit.selected!=old_trap and h.cycle.held and h.trap.text.contains(RKRules.traps()[game.trap_kit.selected].name),"trap cycle shows actual selected trap")
	await touch(4,fire,false)
	check(not h.cycle.held,"trap cycle release clears visual state")
	p.position=Vector3(0,0,7.5)
	p.rotation.y=0
	p.pitch=-0.12
	p.pivot.rotation.x=p.pitch
	await get_tree().create_timer(.15).timeout
	check(game.stage.current_switch=="door:entrada" and game.stage.light_prompt.visible and screen.encloses(game.stage.light_prompt.get_global_rect()),"real contextual door prompt visible and within screen")
	if game.stage.current_switch=="door:entrada":
		var door: RKDoor=game.stage.doors.entrada
		var was_open:=door.target_open
		await touch(5,game.stage.light_prompt.get_global_rect().get_center(),true)
		await get_tree().create_timer(.08).timeout
		check(door.target_open!=was_open and p.look_touch==-1 and not p.touch_fire,"actual contextual door action independent of aim/fire")
		await touch(5,fire,false)
		check(not h.pressed_interaction,"interaction pressed state clears outside")
	await touch(6,fire,true)
	game.pause_match()
	check(not p.touch_fire and game.attack_touch==-1,"pause clears all held action input")
	game.resume_match();await ticks()
	check(is_instance_valid(game.hud_ui) and game.hud_ui!=h and not game.hud_ui.attack.held,"rebuilt HUD no stuck visual or action")
	var new_hud: RKGameHUD=game.hud_ui
	check(new_hud.weapon_rect.position.y<screen.size.y*.34 and new_hud.attack.get_global_rect().position.y>screen.size.y*.72,"mobile ammo above, attack under thumb")
	check(not new_hud.weapon_rect.intersects(new_hud.trap_rect) and not new_hud.weapon_rect.intersects(new_hud.attack.get_global_rect()),"redistributed ammo and trap never obstruct action buttons")
	check(is_instance_valid(RKCoin.texture()) and RKCoin.texture().get_size()==Vector2(80,80),"one rat coin source texture")
	await Mission.depart(game)
	await ticks()
	check(game.screen.find_children("RatCoin","TextureRect",true,false).size()>=3,"result reward, saved wallet and header coins")
	game.build_lobby();game.show_lobby();await ticks()
	check(game.screen.find_children("RatCoin","TextureRect",true,false).size()>=1,"lobby wallet displays rat coin")
	Profile.coins=0.5
	game.show_shop();await ticks()
	var catalog: Node=game.screen.get_node("ShopCatalog")
	check(catalog.balance.text.contains(RKRules.money(Profile.coins)) and catalog.balance.get_parent().has_node("RatCoin"),"shop fractional wallet with shared rat coin")
	check(catalog.upgrade_action.icon==RKCoin.texture() and catalog.notice_coin.visible,"upgrade cost and insufficient funds show rat coin")
	for idx in range(catalog.entries.size()):
		catalog._select(idx);await ticks(1)
		if not catalog._owned(catalog.entries[idx]):
			check(catalog.cards[idx].icon==RKCoin.texture() and catalog.action.icon==RKCoin.texture() and catalog.price_coin.visible,"unowned product cost uses rat coin: "+catalog.entries[idx].id)
	game.show_stats();await ticks()
	check(game.screen.find_children("RatCoin","TextureRect",true,false).size()>=2,"stats wallet and reward list use currency art")
	print("RK HUD CHECKS ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
