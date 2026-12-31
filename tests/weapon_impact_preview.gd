extends Node
# Native Movie Writer review fixture. All outcomes come from the production
# input, attack, trap, collision, cleanup and ledger code. Controlled virtual
# targets and local camera cuts make each distinct result easy to inspect.
const Mission=preload("res://tests/mission_helper.gd")
var game:Node
var caption:Label
var result:Label
var overlay:CanvasLayer
var checks:=0
var fails:=0
var recorded:Array[String]=[]

func _ready()->void:
	call_deferred("run")

func tick(n:int=1)->void:
	for i in n:
		await get_tree().process_frame

func check(ok:bool,msg:String)->void:
	checks+=1
	if ok:
		print("PASS: ",msg)
	else:
		fails+=1
		push_error("FAIL: "+msg)

func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=down
	Input.parse_input_event(e)

func print_frame(marker:String,id:String)->void:
	print("RK_IMPACT_",marker," id=",id," process_frame=",Engine.get_process_frames()," rendered_frame=",Engine.get_frames_drawn())

func build_overlay()->void:
	overlay=CanvasLayer.new()
	overlay.layer=20
	add_child(overlay)
	var panel:=PanelContainer.new()
	panel.position=Vector2(350,16)
	panel.size=Vector2(580,74)
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(.036,.060,.068,.91)
	style.border_color=Color(.88,.68,.22,.9)
	style.border_width_bottom=3
	style.corner_radius_top_left=8
	style.corner_radius_top_right=8
	style.corner_radius_bottom_left=8
	style.corner_radius_bottom_right=8
	style.content_margin_top=7
	style.content_margin_bottom=8
	style.content_margin_left=12
	style.content_margin_right=12
	panel.add_theme_stylebox_override("panel",style)
	overlay.add_child(panel)
	var col:=VBoxContainer.new()
	col.add_theme_constant_override("separation",2)
	panel.add_child(col)
	caption=Label.new()
	caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size",23)
	caption.add_theme_color_override("font_color",Color(.98,.80,.30))
	col.add_child(caption)
	result=Label.new()
	result.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	result.add_theme_font_size_override("font_size",15)
	result.add_theme_color_override("font_color",Color(.93,.96,.94))
	col.add_child(result)
	overlay.hide()

func clear_rats()->void:
	for r in get_tree().get_nodes_in_group("rats"):
		r.set_physics_process(false)
		r.remove_from_group("rats")
		r.queue_free()
	game.active_rats=0
	await tick(2)

func prepare(id:String,trap_id:String="snap")->void:
	overlay.hide()
	if game.state in ["playing","paused"]:
		await Mission.depart(game)
	check(Profile.equip_weapon(id),"profile equipped "+id)
	check(Profile.equip_trap(trap_id),"profile equipped trap "+trap_id)
	game.mode=1 # A contract: no artificial respawning during a controlled shot.
	game.duration=180
	game.difficulty=0
	game.start_match()
	await Mission.arrival(game)
	await clear_rats()
	var p:RKPlayer=game.player
	p.global_position=Vector3(0,.06,9.45)
	p.rotation.y=0
	p.pitch=-.35
	p.pivot.rotation.x=p.pitch
	# Use the real crouch input, giving a close player-height view of the subject.
	key(KEY_C,true)
	await tick(2)
	key(KEY_C,false)
	await tick(16)
	check(p.is_crouching() and game.state=="playing","live game and real crouched viewpoint "+id)
	check(p.weapon_id==id and p.weapon_model.find_child("GripPrimary",true,false)!=null,"original equipped viewmodel "+id)

func create_rat(point:Vector3)->RKRat:
	var r:=RKRat.new()
	game.world.add_child(r)
	r.position=point
	r.setup("common",game.stage,game.player,1.0)
	r.impact_fx=game.cleanup.effects
	r.add_to_group("rats")
	r.eliminated.connect(game.on_rat_eliminated)
	r.bite.connect(game.player.damage)
	game.active_rats+=1
	r.rng.seed=445
	r.set_physics_process(false)
	return r

func aim(r:RKRat)->void:
	Mission.aim(game,r.global_position+Vector3.UP*.23*float(r.data.size))

func begin_moving(r:RKRat,dir:Vector3)->void:
	# Choose the initial direction only, then the regular character physics
	# moves the actual rat at its authored speed. Never teleport during a shot.
	r.direction=dir.normalized()
	r.rotation.y=atan2(-r.direction.x,-r.direction.z)
	r.recalc=2.0
	r.hide_cooldown=2.0
	r.route_clock=2.0
	r.set_physics_process(true)

func actual_outcome(r:RKRat,id:String)->bool:
	var k:=r.get_instance_id()
	return r.dead and r.retained and game.cleanup.records.has(k) and game.cleanup.records[k].source==id and game.cleanup.records[k].state=="floor"

func weapon_demo(id:String,index:int)->void:
	await prepare(id)
	var p:RKPlayer=game.player
	var near:bool=p.stats.type=="melee"
	var rat:=create_rat(Vector3(-.45,0,8.25 if near else 7.95))
	rat.rotation.y=-PI*.5
	var targets:Array[RKRat]=[rat]
	if id=="pulse_launcher":
		targets.append(create_rat(Vector3(-.72,0,7.68)))
		targets.append(create_rat(Vector3(.71,0,7.86)))
	await tick(3)
	aim(rat)
	await tick(2)
	check(not rat.dead and rat.hp==RKRules.SPECIES.common.hp,"unaltered live virtual target "+id)
	caption.text="%02d / %02d  ·  %s"%[index+1,RKRules.WEAPON_ORDER.size(),RKRules.WEAPONS[id].name]
	result.text="Prueba controlada · objetivo vivo"
	overlay.show()
	print_frame("START",id)
	await tick(16)
	var initial:=rat.global_position
	begin_moving(rat,Vector3.RIGHT)
	# Follow a short authentic moving pass with the normal camera. The actual
	# F input drives attack, cooldown, ammunition, hit detection and animation.
	for j in 6:
		aim(rat)
		await tick()
	aim(rat)
	var before_ammo:=p.ammo
	var before_kills:int=game.kills
	var los:bool=p.ray(p.camera.global_position,rat.global_position+Vector3.UP*.23*float(rat.data.size)).get("collider")==rat
	check(los and rat.global_position.distance_to(initial)>.05,"moving visible target "+id)
	key(KEY_F,true)
	await tick(2)
	key(KEY_F,false)
	await tick(2)
	check(p.cooldown>.0 and p.attack_anim>.0 and p.ammo==before_ammo-(0 if near else 1),"real attack input and animation "+id)
	var eliminated:=0
	for r in targets:
		if actual_outcome(r,id):eliminated+=1
	check(eliminated==targets.size() and game.kills-before_kills==eliminated and game.earned==0.0,"verified unique recorded outcome "+id)
	result.text="%d baja%s registrada%s · efecto del juego"%[eliminated,"s" if eliminated!=1 else "","s" if eliminated!=1 else ""]
	print("RK_WEAPON_OUTCOME id=",id," targets=",targets.size()," kills=",eliminated," source=",rat.last_impact.get("source","")," retained=",rat.retained)
	var record:Dictionary=game.cleanup.records[rat.get_instance_id()]
	var stain:MeshInstance3D=record.stain
	if is_instance_valid(stain):
		check(stain.global_position.y>.037,"visible impact mark above actual path "+id)
		check(stain.material_override==game.cleanup.effects.full_mark_material,"full contrast decal active "+id)
	var expected_abstract:int=game.cleanup.effects.defeat_piece_budget(id)-game.cleanup.effects.exterior_count(id)
	if expected_abstract>0:
		var actual_abstract:=0
		var actual_exterior:=0
		for entry in game.cleanup.effects.fragments:
			if entry.owner!=rat.get_instance_id() or not is_instance_valid(entry.node):continue
			if entry.node.get_meta("rk_abstract_piece",false):actual_abstract+=1
			if entry.node.get_meta("rk_exterior_piece",false):actual_exterior+=1
		check(actual_abstract==expected_abstract and actual_exterior==game.cleanup.effects.exterior_count(id),"bounded curved tokens plus exterior pieces "+id)
		check(rat.model.visible and rat.model.find_child("RatBody",true,false)!=null and rat.has_node("ArcadeRemnant") and record.total_burst,"fur-covered body and distinct fragments; one collectable token "+id)
		result.text="Cuerpo residual + %d piezas · recogida intacta"%game.cleanup.effects.defeat_piece_budget(id)
	# Follow-up detail from the real player's crouched camera. Do not replace
	# the defeated mesh or touch the original effect. The normal camera
	# reframes the ground slightly away from the collection prompt.
	await tick(16)
	# Only this camera fixture hides the contextual prompt for review.
	game.hud_ui.cargo_action.modulate.a=0.0
	if expected_abstract>0:
		# Review-only reframe around the original collectible location to
		# keep outward fragment motion and persistent marks in view.
		var center:Vector3=rat.global_position
		if targets.size()>1:
			center=Vector3.ZERO
			for r in targets:center+=r.global_position
			center/=float(targets.size())
		Mission.aim(game,center+Vector3.UP*.03)
	elif is_instance_valid(stain):
		Mission.aim(game,stain.global_position+Vector3.UP*.035)
	if expected_abstract>0:
		await tick(27)
		# A review-only close-up after the regular camera view. Keep the
		# verified collectible pile at the centre rather than crop the spray.
		p.camera.fov=55.0
		Mission.aim(game,rat.global_position+Vector3.UP*.045)
		await tick(40)
	else:
		await tick(33)
	print_frame("END",id)
	recorded.append(id)

func trap_demo(id:String,index:int)->void:
	await prepare("broom",id)
	var p:RKPlayer=game.player
	p.global_position=Vector3(0,.06,10.5)
	await tick(3)
	Mission.aim(game,Vector3(0,0,8.15))
	await tick(3)
	key(KEY_G,true)
	await tick(2)
	key(KEY_G,false)
	await tick(3)
	var list:Array[RKTrap]=game.trap_kit.placed()
	check(list.size()==1 and list[0].kind==id,"real place input "+id)
	if list.size()!=1:return
	var trap:RKTrap=list[0]
	var is_arcade:=id in RKTrap.ARCADE_ITEMS
	var start:=trap.global_position+Vector3(0,0,1.8 if is_arcade else 1.3)
	start.y=0
	var rat:=create_rat(start)
	rat.rotation.y=0
	await tick(2)
	Mission.aim(game,trap.global_position+Vector3.UP*.19)
	caption.text="%02d / %02d  ·  %s"%[index+1,RKRules.TRAP_ORDER.size(),RKRules.TRAPS[id].name]
	result.text="Equipo de apoyo · prueba controlada"
	overlay.show()
	print_frame("START",id)
	await tick(15)
	begin_moving(rat,(trap.global_position-rat.global_position)*Vector3(1,0,1))
	var saw_status:=false
	for i in (115 if is_arcade else 25):
		if is_arcade and not rat.dead:aim(rat)
		await tick()
		if not rat.dead and not rat.arcade_statuses.is_empty():
			saw_status=true
			result.text="Estado arcade activo · efecto temporal"
		if rat.dead or rat.held_time>.1:break
	if id=="glue":
		check(not rat.dead and rat.held_time>.1 and game.kills==0,"actual nonlethal restraint "+id)
		result.text="Inmovilización real · no provoca una baja"
		print("RK_TRAP_OUTCOME id=",id," captured=",rat.held_time>.1," kills=",game.kills)
	elif id=="cage":
		check(actual_outcome(rat,id) and trap.spent and game.kills==1,"actual live capture ledger "+id)
		result.text="Captura registrada · jaula cerrada"
		print("RK_TRAP_OUTCOME id=",id," captured=",trap.spent," kills=",game.kills)
	else:
		check(actual_outcome(rat,id) and game.kills==1,"actual trap elimination "+id)
		if id in ["toxic_bait","toxic_cloud"]:
			check(saw_status and rat.arcade_statuses.is_empty(),"temporary status and one elimination "+id)
		if id=="arcade_bomb":
			check(rat.get_meta("rk_total_burst",false) and rat.model.visible and rat.model.find_child("RatBody",true,false)!=null and rat.has_node("ArcadeRemnant"),"visible exterior remnant and pickup token")
			var pieces:=0
			for entry in game.cleanup.effects.fragments:
				if entry.owner==rat.get_instance_id() and is_instance_valid(entry.node) and entry.node.get_meta("rk_total_burst",false):pieces+=1
			check(pieces==10,"bounded visible full-mode debris")
			result.text="Cuerpo residual + piezas curvas · recogida conservada"
		if id!="arcade_bomb":result.text="Baja registrada · efecto del juego"
		print("RK_TRAP_OUTCOME id=",id," kills=",game.kills)
	if is_arcade and rat.dead:
		await tick(12)
		game.hud_ui.cargo_action.modulate.a=0.0
		Mission.aim(game,rat.global_position+Vector3.UP*.05)
	if id=="arcade_bomb":
		await tick(33)
		p.camera.fov=55.0
		Mission.aim(game,rat.global_position+Vector3.UP*.045)
		await tick(40)
	else:
		await tick(65 if is_arcade else 45)
	print_frame("END",id)
	recorded.append(id)

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":
		get_tree().quit(2)
		return
	Profile._apply(Profile._defaults())
	Profile.quality=1
	Profile.violence=2 # Existing full game effect mode; no added anatomy.
	Profile.touch=false
	Profile.coins=100000
	Profile.total_kills=1000
	for id:String in RKRules.WEAPON_ORDER:
		Profile.weapons[id]=1
	Profile.traps=RKRules.TRAP_ORDER.duplicate()
	Profile.equipped_weapon="broom"
	Profile.equipped_trap="snap"
	Profile.save_profile()
	game=load("res://main.tscn").instantiate()
	add_child(game)
	build_overlay()
	await tick(3)
	for i in RKRules.WEAPON_ORDER.size():
		await weapon_demo(RKRules.WEAPON_ORDER[i],i)
	for i in RKRules.TRAP_ORDER.size():
		await trap_demo(RKRules.TRAP_ORDER[i],i)
	check(recorded.size()==RKRules.WEAPON_ORDER.size()+RKRules.TRAP_ORDER.size(),"all authored in-game items reviewed")
	print("RK IMPACT MOVIE ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
