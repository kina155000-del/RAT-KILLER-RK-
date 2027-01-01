extends Node3D

const LOBBY_BACKDROP=preload("res://scripts/lobby_backdrop.gd")
const GOLD = Color(0.96,0.76,0.28)
const INK = Color(0.055,0.085,0.095,0.96)
const MUTED = Color(0.68,0.76,0.76)
var world: Node3D
var stage: RKHouse
var lobby_avatar: Node3D
var lobby_camera: Camera3D
var player: RKPlayer
var trap_kit: RKTrapKit
var cleanup: RKCleanup
var vehicle: RKExtractionVehicle
var combat_helper:RKCombatAssistant
var combat_helpers:Array[RKCombatAssistant]=[]
var active_helper_slots:Dictionary={}
# Choices belong to the current contract preparation, never the save file.
const MISSION_HELPER_IDS=["combat_assistant","collector","assistant"]
var helper_selection:Dictionary={}
var mission_helpers:Dictionary={}
var cleanup_mode:=false
var mission_defeat:=false
var departure_confirmed:=false
var paused_state:="playing"
var interact_control: Button
var drop_control: Button
var throw_control: Button
var bag_pad_time:=-1.0
var crouch_control: Button
var jump_control:Button
var controls_open:=false
var controls_paused:=false
var binding_family:="keyboard"
var capture_id:=""
var capture_append:=false
var capture_button:Button
var controls_status:Label
var capture_since:=0
var hud_trap: Label
var trap_control: Button
var trap_next_control: Button
var layer: CanvasLayer
var screen: Control
var ui_theme: Theme
var state := "lobby"
var difficulty := 0
var mode := 0
var duration := 180
var rng := RandomNumberGenerator.new()
# The live contract counters, timing and respawn journal live in native Rust.
# Properties remain a compatibility view for HUD, scene actions and old tests.
var native_mission:=RKRustMission.new()
var active_rats:int:
	get:return native_mission.get_active_rats()
	set(value):native_mission.set_active_rats(value)
var kills:int:
	get:return native_mission.get_kills()
	set(value):native_mission.set_kills(value)
var earned := 0.0
var remaining_time:float:
	get:return native_mission.get_remaining_time()
	set(value):native_mission.set_remaining_time(value)
var gold_time:float:
	get:return native_mission.get_gold_time()
	set(value):native_mission.set_gold_time(value)
var respawn_queue:int:
	get:return native_mission.get_respawn_queue()
	set(value):native_mission.set_respawn_queue(value)
var respawn_floors:Array[bool]:
	get:return native_mission.get_respawn_floors()
var spawn_cooldown:float:
	get:return native_mission.get_spawn_cooldown()
	set(value):native_mission.set_spawn_cooldown(value)
var hud_tick := 0.0
var perf_label:Label
var perf_clock:=0.0
var clock := 0.0
var settled := false
var mission_id := 0
var credited_rats: Dictionary = {}
var pending_success := false
var result_reason := ""
var result_success := false
var status_line := ""
var status_time := 0.0
var hud_info: Label
var hud_coins: Label
var hud_health: ProgressBar
var hud_health_label: Label
var hud_weapon: Label
var hud_notice: Label
var hud_gold: Label
var hud_root: Control
var hud_ui: RKGameHUD
var tv_mode := OS.has_feature("android_tv")
var attack_control: Button
var reload_control: Button
var pause_control: Button
var attack_touch := -1
var button_touches: Dictionary = {}
var prior_focus_text := ""

func _ready() -> void:
	get_tree().auto_accept_quit=false
	rng.randomize()
	RKPlayer.bind_inputs()
	Input.joy_connection_changed.connect(_joy_connection_changed)
	get_tree().set_quit_on_go_back(false)
	ui_theme = create_theme()
	apply_quality()
	layer = CanvasLayer.new()
	add_child(layer)
	setup_performance_overlay()
	build_lobby()
	show_lobby()
	if get_tree().root.has_meta("rk_boot_art"):get_tree().root.remove_meta("rk_boot_art")
	print("RK NATIVE ACTIVE ",RKRustCore.native_version())
	print("RK LOBBY READY")

func apply_quality() -> void:
	if DisplayServer.get_name()!="headless":
		Engine.max_fps=Profile.fps_limit
		if not OS.has_feature("mobile") and not tv_mode:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if Profile.vsync_enabled else DisplayServer.VSYNC_DISABLED)
	get_viewport().scaling_3d_scale = float(Profile.render_percent)/100.0 if Profile.render_percent>0 else [0.70,0.88,1.0][Profile.quality]
	if is_instance_valid(stage) and is_instance_valid(stage.lighting):
		stage.lighting.shadow_enabled = Profile.quality > 0 and not stage.is_lobby

func setup_performance_overlay()->void:
	var overlay:=CanvasLayer.new()
	overlay.layer=20
	add_child(overlay)
	perf_label=Label.new()
	perf_label.name="PCPerformanceOverlay"
	perf_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	perf_label.add_theme_color_override("font_color",Color(.86,1,.79))
	perf_label.add_theme_color_override("font_outline_color",Color(.025,.045,.035))
	perf_label.add_theme_constant_override("outline_size",5)
	perf_label.add_theme_font_size_override("font_size",14)
	overlay.add_child(perf_label)
	perf_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	perf_label.offset_left=-285
	perf_label.offset_top=8
	perf_label.offset_right=-8
	perf_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	perf_label.hide()

func update_performance_overlay(delta:float)->void:
	if not is_instance_valid(perf_label):return
	perf_label.visible=Profile.performance_overlay
	if not perf_label.visible:return
	perf_clock-=delta
	if perf_clock>0:return
	perf_clock=.5
	perf_label.text="%d FPS · proceso %.1f ms · física %.1f ms\n%d llamadas de dibujo · %d roedores" % [
		Engine.get_frames_per_second(),Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),active_rats]

func create_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 19
	t.set_color("font_color","Label",Color(0.92,0.94,0.92))
	for kind in ["Button","OptionButton","CheckButton"]:
		t.set_color("font_color",kind,Color(0.94,0.95,0.91))
		t.set_color("font_hover_color",kind,GOLD)
		t.set_color("font_pressed_color",kind,GOLD)
		t.set_color("font_disabled_color",kind,Color(0.42,0.47,0.46))
		t.set_stylebox("normal",kind,style(Color(0.10,0.15,0.16,0.93),Color(0.23,0.33,0.34),1,6))
		t.set_stylebox("hover",kind,style(Color(0.18,0.24,0.23,0.98),GOLD,1,6))
		t.set_stylebox("pressed",kind,style(Color(0.24,0.26,0.18),GOLD,2,6))
		t.set_stylebox("focus",kind,style(Color(0,0,0,0),GOLD,2,6))
		t.set_stylebox("disabled",kind,style(Color(0.08,0.11,0.12,0.7),Color(0.17,0.22,0.22),1,5))
	t.set_stylebox("panel","PopupMenu",style(INK,Color(0.3,0.4,0.4),1,6))
	t.set_color("font_color","PopupMenu",Color(0.92,0.94,0.92))
	t.set_stylebox("background","ProgressBar",style(Color(0.13,0.17,0.18),Color(0.30,0.38,0.39),1,4))
	t.set_stylebox("fill","ProgressBar",style(Color(0.29,0.68,0.44),Color(0.29,0.68,0.44),0,4))
	return t

func style(bg: Color,border: Color,width: int = 1,radius: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 7
	s.content_margin_bottom = 7
	return s

func reset_world() -> void:
	if is_instance_valid(world):
		remove_child(world)
		world.queue_free()
	world = Node3D.new()
	add_child(world)
	player = null
	combat_helper=null
	combat_helpers.clear()
	lobby_avatar = null

func build_lobby() -> void:
	reset_world()
	stage = LOBBY_BACKDROP.new()
	world.add_child(stage)
	stage.build(true,Profile.quality)
	lobby_avatar = RKVisuals.exterminator(world,Profile.equipped_suit,Profile.equipped_weapon)
	lobby_avatar.position = Vector3(2.7,0,10.2)
	lobby_avatar.rotation.y = PI-0.24
	lobby_avatar.scale = Vector3.ONE*1.15
	lobby_camera = Camera3D.new()
	world.add_child(lobby_camera)
	lobby_camera.position = Vector3(0.5,2.5,14.7)
	lobby_camera.look_at(Vector3(0.85,1.68,7.20))
	lobby_camera.fov = 58
	lobby_camera.current = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func touch_controls_enabled() -> bool:
	return Profile.touch and not tv_mode

func reset_touch_controls() -> void:
	attack_touch = -1
	button_touches.clear()
	attack_control = null
	reload_control = null
	pause_control = null
	trap_control = null
	trap_next_control = null
	interact_control=null
	drop_control=null
	throw_control=null
	bag_pad_time=-1.0
	crouch_control=null
	if is_instance_valid(player):
		player.clear_touch()

func new_screen() -> Control:
	reset_touch_controls()
	var old_focus := get_viewport().gui_get_focus_owner()
	prior_focus_text = old_focus.text if old_focus is Button else ""
	if is_instance_valid(screen):
		screen.hide()
		layer.remove_child(screen)
		screen.queue_free()
	var c := Control.new()
	layer.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.theme = ui_theme
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen = c
	return c

func label(parent: Node,content: String,size: int=19,color: Color=Color(0.95,0.96,0.93)) -> Label:
	var l := Label.new()
	l.text = content
	l.add_theme_font_size_override("font_size",size)
	l.add_theme_color_override("font_color",color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func coin_label(parent: Node,content: String,size: int=19,color: Color=GOLD) -> Label:
	var l:=label(parent,content,size,color)
	RKCoin.wrap(l,roundi(size*1.15))
	return l

func button(parent: Node,content: String,action: Callable,primary: bool=false) -> Button:
	var b := Button.new()
	b.text = content
	b.custom_minimum_size.y = 48
	if primary:
		b.add_theme_stylebox_override("normal",style(GOLD,GOLD,0,6))
		b.add_theme_stylebox_override("hover",style(Color(1,0.87,0.45),GOLD,2,6))
		b.add_theme_color_override("font_color",Color(0.08,0.11,0.11))
		b.add_theme_color_override("font_hover_color",Color(0.08,0.11,0.11))
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func vbox(parent: Node,sep: int=9) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation",sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b

func panel(parent: Node,anchors: Vector4,offsets: Vector4,transparent: bool=false) -> VBoxContainer:
	var p := PanelContainer.new()
	parent.add_child(p)
	p.anchor_left = anchors.x
	p.anchor_top = anchors.y
	p.anchor_right = anchors.z
	p.anchor_bottom = anchors.w
	p.offset_left=offsets.x
	p.offset_top=offsets.y
	p.offset_right=offsets.z
	p.offset_bottom=offsets.w
	p.add_theme_stylebox_override("panel",style(Color(0.035,0.055,0.065,0.77) if transparent else INK,Color(0.26,0.34,0.34,0.8),1,9))
	return vbox(p,8)

func header(parent: Control) -> void:
	var top := panel(parent,Vector4(0,0,1,0),Vector4(22,20,-22,94),true)
	var row := HBoxContainer.new()
	top.add_child(row)
	label(row,"RK",39,GOLD)
	var names := vbox(row,0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label(names,"RAT KILLER",25)
	label(names,"División de exterminio · v0.1",14,MUTED)
	var wallet := vbox(row,0)
	var c := coin_label(wallet,"%s MONEDAS" % RKRules.money(Profile.coins),23,GOLD)
	c.name="WalletAmount"
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var stat := label(wallet,"%s bajas totales" % Profile.total_kills,14,MUTED)
	stat.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var warning: String = Profile.save_error if not Profile.save_error.is_empty() else Profile.profile_warning
	if not warning.is_empty():
		var warning_label:=label(names,warning,13,GOLD)
		warning_label.name="ProfileWarning"

func page(title_text: String,subtitle: String = "",back:Callable=Callable()) -> VBoxContainer:
	state = "menu"
	var r := new_screen()
	header(r)
	var outer := panel(r,Vector4(0.08,0.17,0.92,0.94),Vector4(0,0,0,0))
	var h := HBoxContainer.new()
	outer.add_child(h)
	var title_holder := vbox(h,1)
	title_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label(title_holder,title_text,30,GOLD)
	if subtitle != "":
		label(title_holder,subtitle,15,MUTED)
	button(h,"VOLVER",back if back.is_valid() else show_lobby)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	outer.add_child(scroll)
	var list := vbox(scroll,12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return list

func focus_menu(list: VBoxContainer) -> void:
	# Prefer the control that was activated if a purchase/selection rebuilt this page.
	# Never focus a disabled purchase or leave the gamepad trapped at the bottom.
	var controls: Array[Control] = []
	for node in list.find_children("*","Control",true,false):
		if node.focus_mode != Control.FOCUS_NONE and node.is_visible_in_tree():
			if not (node is BaseButton and node.disabled):
				controls.append(node)
	var target: Control = null
	for node in controls:
		if node is Button and node.text == prior_focus_text:
			target = node
			break
	if target == null and not controls.is_empty():
		target = controls[0]
	if target == null:
		for node in screen.find_children("*","Button",true,false):
			if not node.disabled:
				target = node
				break
	if target != null:
		target.grab_focus()

func show_lobby() -> void:
	helper_selection.clear()
	state = "lobby"
	if not is_instance_valid(lobby_avatar):
		build_lobby()
	var r := new_screen()
	header(r)
	var nav := panel(r,Vector4(0,0.23,0.30,0.82),Vector4(22,0,0,0),true)
	label(nav,"TU PRÓXIMO CONTRATO",14,MUTED)
	label(nav,"LA CASA",32,GOLD)
	label(nav,"Mapa 01 · Residencial",15,MUTED)
	var first := button(nav,"JUGAR  →",open_match_setup,true)
	button(nav,"ARMERÍA",show_armory)
	button(nav,"TIENDA",show_shop)
	button(nav,"CARRERA / ESTADÍSTICAS",show_stats)
	button(nav,"CONFIGURACIÓN",show_settings)
	first.grab_focus()
	var equipment := panel(r,Vector4(0.66,1,1,1),Vector4(0,-116,-22,-20),true)
	label(equipment,RKRules.weapons()[Profile.equipped_weapon].name,23,GOLD)
	label(equipment,"%s  ·  Nivel %s" % [RKRules.suits()[Profile.equipped_suit].name,Profile.weapons[Profile.equipped_weapon]],16)
	label(equipment,"Equipo equipado",13,MUTED)

func options(parent: Node,items: Array,selected: int,change: Callable) -> OptionButton:
	var opt := OptionButton.new()
	for item in items:
		opt.add_item(str(item))
	opt.select(selected)
	opt.custom_minimum_size.y = 46
	opt.item_selected.connect(change)
	parent.add_child(opt)
	return opt

func helper_available(id:String,slot:int=0)->bool:
	return id in MISSION_HELPER_IDS and slot>=0 and slot<RKRules.HELPER_SLOT_COUNT and Profile.helper_level(id,slot)>0

func helper_slot_key(id:String,slot:int)->String:
	return id if slot==0 else "%s:%d" % [id,slot]

func helper_selected(id:String,slot:int=0)->bool:
	return helper_available(id,slot) and bool(helper_selection.get(helper_slot_key(id,slot),true))

func set_helper_selection(id:String,enabled:bool,slot:int=0)->bool:
	if not helper_available(id,slot):return false
	helper_selection[helper_slot_key(id,slot)]=enabled
	return true

func open_match_setup()->void:
	# Every new contract defaults to all purchased helpers, even after a solo
	# mission. Rebuilding the same setup (mode/difficulty/duration) preserves edits.
	helper_selection.clear()
	show_match_setup()

func repeat_match_setup()->void:
	if state!="result" or not settled:return
	build_lobby()
	open_match_setup()

func build_helper_chooser(list:VBoxContainer)->void:
	label(list,"AYUDANTES PARA ESTA MISIÓN",18,GOLD)
	var hint:=label(list,"Elige hasta tres de cada tipo. Los comprados empiezan activos; tus compras no cambian.",15,MUTED)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var data:Dictionary={
		"combat_assistant":{"name":"Combate","tiers":RKRules.combat_assistants()},
		"collector":{"name":"Recolector","tiers":RKRules.collectors()},
		"assistant":{"name":"Transporte","tiers":RKRules.assistants()}
	}
	# Keep the first three legacy controls in their established keyboard/TV order.
	# Extra slots are shown by number; every owned helper has its own toggle.
	for slot in RKRules.HELPER_SLOT_COUNT:
		for id:String in MISSION_HELPER_IDS:
			var tier:int =Profile.helper_level(id,slot)
			var toggle:=CheckButton.new()
			toggle.name="MissionHelper_"+id+("" if slot==0 else "_"+str(slot))
			toggle.text="%s #%d  ·  %s" % [data[id].name,slot+1,data[id].tiers[tier].name if tier>0 else "NO CONTRATADO"]
			toggle.custom_minimum_size.y=48
			toggle.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			toggle.disabled=not helper_available(id,slot)
			toggle.focus_mode=Control.FOCUS_NONE if toggle.disabled else Control.FOCUS_ALL
			toggle.button_pressed=helper_selected(id,slot)
			toggle.toggled.connect(func(value:bool):set_helper_selection(id,value,slot))
			list.add_child(toggle)

func show_match_setup() -> void:
	var list := page("PREPARAR CONTRATO","La casa · Cocina, sala, dormitorio, cuarto de servicio y jardín")
	label(list,"Dificultad",18,MUTED)
	var highest:int =Profile.available_difficulty()
	difficulty=clampi(difficulty,0,highest)
	mode=clampi(mode,0,2)
	var names: Array = []
	for i in RKRules.difficulties().size():
		names.append(RKRules.difficulties()[i].name+(" · BLOQUEADO" if i>highest else ""))
	var diff_select:=options(list,names,difficulty,func(i: int): difficulty=i; show_match_setup())
	for i in range(highest+1,RKRules.difficulties().size()):diff_select.set_item_disabled(i,true)
	if Profile.all_missions_unlocked and Profile.unlocked_difficulty()<RKRules.difficulties().size()-1:
		label(list,"Acceso por código: todas las misiones. Las licencias del equipo se consiguen jugando.",16,GOLD).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	elif highest<RKRules.difficulties().size()-1:
		var career_text:=label(list,RKRules.difficulty_requirement(Profile.career,highest+1),16,GOLD)
		career_text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	else:label(list,"Licencia máxima: Infestación",16,GOLD)
	label(list,"Modo de juego",18,MUTED)
	options(list,RKRules.modes(),mode,func(i: int): mode=i; show_match_setup())
	var d: Dictionary = RKRules.difficulties()[difficulty]
	var description := ""
	if mode == 0:
		label(list,"Duración",18,MUTED)
		options(list,["3 minutos","5 minutos","10 minutos"],[180,300,600].find(duration),func(i: int): duration=[180,300,600][i]; show_match_setup())
		description = "Elimina al menos %d roedores y consigue más antes de que termine el tiempo. Reaparecen hasta agotar el reloj." % RKRules.career_goal(difficulty)
	elif mode == 1:
		description = "Elimina %s roedores para completar el contrato." % RKRules.target(difficulty,mode)
	else:
		description = "Elimina los %s roedores. No reaparecen." % d.population
	var detail := label(list,description,20)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label(list,"%s roedores iniciales   ·   Mutantes: hasta %.0f%% (condicionales)" % [d.population,d.mutants*100],16,MUTED)
	var medal_goals:=RKMastery.goals(difficulty,mode)
	var record:int=Profile.mastery[difficulty][mode]
	label(list,"Maestría: %s · Récord acreditado: %d entregados" % [RKMastery.medal_names()[RKMastery.medal(difficulty,mode,record)],record],17,GOLD)
	label(list,"Entrega para medallas: Bronce %d · Plata %d · Oro %d. Cumple el objetivo y sal con la carga." % medal_goals,15,MUTED).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var mask:int =Profile.field_mask(Profile.equipped_weapon)
	label(list,"%s: %s. Para un sello nuevo: %d bajas personales con esta arma y certificación." % [RKRules.weapons()[Profile.equipped_weapon].name,RKMastery.field_text(mask),RKMastery.required_personal(difficulty,mode)],15,MUTED).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label(list,"Las recompensas NO aumentan por dificultad. Solo una rata dorada activa ×2.",15,GOLD)
	label(list,"Rango: %s  ·  %d bajas  ·  Siguiente: %s\nBolsa: %s unidades  ·  %d trampas  ·  +%s por rata" % [RKRules.ranks()[RKRules.rank_index(Profile.total_kills)].name,Profile.total_kills,RKRules.next_rank_text(Profile.total_kills),RKRules.money(float(Profile.equipment_value("bag"))*.5),int(Profile.equipment_value("trap_slots")),RKRules.money(float(Profile.equipment_value("bounty")))],16,MUTED)
	label(list,"%d bolsas en mano · camioneta %d bolsas" % [int(Profile.equipment_value("carry")),int(Profile.equipment_value("truck"))],15,MUTED)
	build_helper_chooser(list)
	button(list,"MEJORAR EQUIPO",show_equipment_upgrades)
	button(list,"EXPEDIENTE DE MAESTRÍA",show_mastery)
	button(list,"INICIAR MISIÓN",request_match,true)
	focus_menu(list)

func refresh_avatar() -> void:
	if is_instance_valid(lobby_avatar):
		lobby_avatar.queue_free()
	lobby_avatar = RKVisuals.exterminator(world,Profile.equipped_suit,Profile.equipped_weapon)
	lobby_avatar.position = Vector3(2.7,0,10.2)
	lobby_avatar.rotation.y = PI-0.24
	lobby_avatar.scale = Vector3.ONE*1.15

func show_armory() -> void:
	var list := page("ARMERÍA","Equipa y mejora las armas que ya tienes.")
	button(list,"MEJORAS DE EQUIPO  →",show_equipment_upgrades,true)
	for id in RKRules.weapon_order():
		if not Profile.weapons.has(id):
			continue
		var level: int = Profile.weapons[id]
		var w:Dictionary = Profile.effective_weapon_stats(id,level)
		var row := item_row(list,w.name,"Nivel %d/%d · Daño %d%s · Intervalo %.2fs" % [level,RKRules.MAX_WEAPON_LEVEL,w.damage,(" → %d" % Profile.effective_weapon_stats(id,level+1).damage) if level<RKRules.MAX_WEAPON_LEVEL else "",w.cooldown]+"\n"+RKMastery.field_text(Profile.field_mask(id)))
		var equip := button(row,"EQUIPADA" if Profile.equipped_weapon==id else "EQUIPAR",func(): Profile.equip_weapon(id); refresh_avatar(); show_armory())
		equip.disabled = Profile.equipped_weapon==id
		var price := RKRules.upgrade_price(id,level)
		var upgrade := button(row,"MÁXIMO" if level>=RKRules.MAX_WEAPON_LEVEL else "MEJORAR · %d" % price,func(): Profile.upgrade_weapon(id,level); show_armory(),true)
		RKCoin.mark_button(upgrade,level<RKRules.MAX_WEAPON_LEVEL)
		upgrade.disabled = level>=RKRules.MAX_WEAPON_LEVEL or Profile.coins<price
	label(list,"TRAMPAS · la elegida es la primera que colocas",18,MUTED)
	for id in Profile.traps:
		var t: Dictionary = RKRules.traps()[id]
		var row := item_row(list,t.name,t.description,trap_icon(id))
		var equip := button(row,"EQUIPADA" if Profile.equipped_trap==id else "EQUIPAR",func(): Profile.equip_trap(id); show_armory())
		equip.disabled = Profile.equipped_trap==id
	button(list,"ABRIR TIENDA",show_shop)
	focus_menu(list)

func show_equipment_upgrades() -> void:
	var list:=page("MEJORAS DE EQUIPO","Compras permanentes: ganancias, logística, trampas y equipo.")
	button(list,"ACADEMIA RK · ESPECIALIZACIONES",show_specializations,true)
	for id in RKRules.equipment_upgrades():
		if RKRules.equipment_upgrades()[id].get("academy",false):continue
		if id in RKRules.helper_roles():
			for slot in RKRules.HELPER_SLOT_COUNT:helper_upgrade_row(list,id,slot,show_equipment_upgrades)
		else:equipment_upgrade_row(list,id,show_equipment_upgrades)
	button(list,"VOLVER A ARMERÍA",show_armory)
	focus_menu(list)

func helper_upgrade_row(list:Node,role:String,slot:int,refresh:Callable)->void:
	var tier:int =Profile.helper_level(role,slot)
	var price:int =Profile.helper_upgrade_price(role,slot)
	var lock:String =Profile.helper_lock(role,slot)
	var suffix:="%s #%d" % [RKRules.equipment_upgrades()[role].name,slot+1]
	var desc:="Evolución %d/3 · %s" % [tier,RKRules.equipment_description(role,tier+1)]
	if tier<3:desc+=" → "+RKRules.equipment_description(role,tier+2)
	if not lock.is_empty():desc+=" · "+lock
	var row:=item_row(list,suffix,desc)
	var verb:="ADQUIRIR" if tier==0 else "EVOLUCIONAR"
	var purchase:=button(row,"MÁXIMO" if tier>=3 else "%s · %d" % [verb,price],func(): Profile.upgrade_helper(role,slot,tier); refresh.call(),true)
	purchase.name="Equipment_"+role+("" if slot==0 else "_"+str(slot))
	RKCoin.mark_button(purchase,tier<3)
	purchase.disabled=tier>=3 or Profile.coins<price or Profile.write_blocked or not lock.is_empty()

func equipment_upgrade_row(list:Node,id:String,refresh:Callable)->void:
	var data: Dictionary=RKRules.equipment_upgrades()[id]
	var level:int =Profile.equipment_level(id)
	var maximum: int=data.values.size()
	var desc: String="Nivel %d/%d · %s" % [level,maximum,RKRules.equipment_description(id,level)]
	if id in ["assistant","combat_assistant","collector"]:desc="Evolución %d/3 · %s" % [level-1,RKRules.equipment_description(id,level)]
	var price: int=0
	if level<maximum:
		price=data.costs[level-1]
		desc+=" → "+RKRules.equipment_description(id,level+1)
	var lock:String =Profile.equipment_lock(id,level) if level<maximum else ""
	if not lock.is_empty():desc+=" · "+lock
	var row:=item_row(list,data.name,desc)
	var verb:="ADQUIRIR" if id=="collector" and level==1 else ("CONTRATAR" if id in ["assistant","combat_assistant"] and level==1 else ("EVOLUCIONAR" if id in ["assistant","combat_assistant","collector"] else "MEJORAR"))
	var upgrade:=button(row,"MÁXIMO" if level>=maximum else "%s · %d" % [verb,price],func(): Profile.upgrade_equipment(id,level); refresh.call(),true)
	upgrade.name="Equipment_"+id
	RKCoin.mark_button(upgrade,level<maximum)
	upgrade.disabled=level>=maximum or Profile.coins<price or Profile.write_blocked or not lock.is_empty()

func show_specializations()->void:
	var list:=page("ACADEMIA RK","Entrenamiento permanente · licencias, estrellas y monedas.",show_mastery)
	var stars:int =Profile.mastery_stars()
	label(list,"%s · %d/45 estrellas de maestría" % [RKMastery.title(stars),stars],24,GOLD)
	label(list,"Las estrellas acreditan experiencia y no se gastan. Cada nivel cuesta monedas y exige demostrar dominio.",16,MUTED).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for i in RKMastery.skill_order().size():
		if i%2==0:label(list,RKMastery.groups()[int(i/2.0)],20,GOLD)
		equipment_upgrade_row(list,RKMastery.skill_order()[i],show_specializations)
	button(list,"VER MEDALLAS Y CONTRATOS",show_mastery)
	button(list,"MEJORAS GENERALES",show_equipment_upgrades)
	focus_menu(list)

func show_mastery()->void:
	var list:=page("CARRERA · MAESTRÍA","Expediente de campo · 15 desafíos y dominio del arsenal.",show_stats)
	var stars:int =Profile.mastery_stars()
	label(list,"%s · %d / 45 estrellas" % [RKMastery.title(stars),stars],25,GOLD)
	var bar:=ProgressBar.new()
	bar.max_value=45
	bar.value=stars
	bar.custom_minimum_size.y=27
	list.add_child(bar)
	button(list,"ACADEMIA RK · 6 ESPECIALIZACIONES",show_specializations,true)
	label(list,"Cada medalla exige completar una misión y entregar la carga. El récord nunca retrocede. Repetir una medalla no suma estrellas.",16,MUTED).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for d in 5:
		var available:bool =d<=Profile.available_difficulty()
		label(list,RKRules.difficulties()[d].name+(" · DISPONIBLE" if available else " · BLOQUEADA"),21,GOLD)
		for m in 3:
			var amount:int=Profile.mastery[d][m]
			var level:=RKMastery.medal(d,m,amount)
			var goals:=RKMastery.goals(d,m)
			var desc:="%s · %d entregados acreditados · %d/3 estrellas\nBronce %d · Plata %d · Oro %d" % [RKMastery.medal_names()[level],amount,level,goals[0],goals[1],goals[2]]
			var row:=item_row(list,RKRules.modes()[m],desc)
			var select_contract:=button(row,"PREPARAR" if available else "BLOQUEADO",func(): difficulty=d;mode=m;open_match_setup())
			select_contract.disabled=not available
	label(list,"DOMINIO DEL ARSENAL",21,GOLD)
	label(list,"Consigue un sello único por dificultad y modo con cada arma: elimina personalmente al menos el 35% del objetivo, certifica y entrega. Los sellos desbloquean cinco niveles de eficacia; no se compran.",16,MUTED).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for id in RKRules.weapon_order():
		if not Profile.weapons.has(id):continue
		var mask:int =Profile.field_mask(id)
		var rank:=RKMastery.field_rank(mask)
		item_row(list,RKRules.weapons()[id].name,RKMastery.field_text(mask)+" · +%d%% daño · -%.1f%% intervalo" % [2*rank,2.5*rank])
	button(list,"ARMERÍA",show_armory)
	focus_menu(list)

func trap_icon(id: String) -> Texture2D:
	return load("res://assets/traps/icon_%s.png" % id) as Texture2D

func item_row(parent: Node,title_text: String,description: String,icon: Texture2D=null) -> HBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel",style(Color(0.09,0.14,0.15),Color(0.22,0.32,0.33),1,6))
	parent.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	p.add_child(row)
	if icon != null:
		var picture := TextureRect.new()
		picture.texture = icon
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size = Vector2(34,34) if icon==RKCoin.texture() else Vector2(104,104)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(picture)
	var holder := vbox(row,3)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label(holder,title_text,22,GOLD)
	var desc := label(holder,description,15,MUTED)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = 190
	return row

func show_shop() -> void:
	state="menu"
	var r:=new_screen()
	header(r)
	var catalog:=RKShopCatalog.new()
	catalog.name="ShopCatalog"
	r.add_child(catalog)
	# The opaque showroom needs no second rendered 3D world behind it.
	var lobby_world:=world
	if is_instance_valid(lobby_world):
		lobby_world.hide()
		catalog.tree_exiting.connect(func():
			if is_instance_valid(lobby_world): lobby_world.show())
	catalog.open(self)

func show_stats() -> void:
	var list := page("ESTADÍSTICAS","Tu historial local de exterminador.")
	for pair in [["Monedas disponibles",RKRules.money(Profile.coins)],["Roedores eliminados",Profile.total_kills],["Misiones jugadas",Profile.matches],["Misiones completadas",Profile.wins]]:
		var row := item_row(list,pair[0],str(pair[1]),RKCoin.texture() if pair[0]=="Monedas disponibles" else null)
		row.custom_minimum_size.y = 55
	button(list,"EXPEDIENTE DE MAESTRÍA · %d/45 ESTRELLAS" % Profile.mastery_stars(),show_mastery,true)
	label(list,"LICENCIAS DE CARRERA",19,GOLD)
	if Profile.all_missions_unlocked:
		label(list,"Todas las misiones disponibles por código. Estas licencias reflejan tu progreso real.",16,GOLD).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for d in 5:
		var total:=RKRules.career_total(Profile.career,d)
		var progress:="%d misiones certificadas" % total
		if d<4:progress+=" / %d para la licencia siguiente" % RKRules.career_required()[d]
		item_row(list,RKRules.difficulties()[d].name+(" · BLOQUEADA" if d>Profile.unlocked_difficulty() else " · DISPONIBLE"),progress)
	coin_label(list,"Recompensa base: Ratón 0,5 · Común 1 · Veloz 2 · Mutante 5 · Radiactiva 10 · Tanque 20 · Dorada 500",16,GOLD).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button(list,"VOLVER AL LOBBY",show_lobby)
	focus_menu(list)

func show_settings() -> void:
	var list := page("CONFIGURACIÓN","Ajustes de rendimiento y controles.")
	label(list,"Calidad gráfica",18,MUTED)
	options(list,["Rendimiento · sin sombras","Equilibrada","Alta"],Profile.quality,func(i: int): Profile.quality=i; Profile.save_profile(); apply_quality())
	var optimize:=CheckButton.new()
	optimize.text="Optimización avanzada de hordas y escenario"
	optimize.button_pressed=Profile.performance_mode
	optimize.toggled.connect(func(value:bool):Profile.performance_mode=value; Profile.save_profile())
	list.add_child(optimize)
	if not OS.has_feature("mobile") and not tv_mode:
		label(list,"Resolución interna 3D (el HUD conserva su resolución)",18,MUTED)
		var scales:=[0,50,60,70,80,90,100]
		options(list,["Automática","50%","60%","70%","80%","90%","100%"],scales.find(Profile.render_percent),func(i:int):Profile.render_percent=scales[i];Profile.save_profile();apply_quality())
		var sync:=CheckButton.new()
		sync.text="Sincronización vertical (VSync)"
		sync.button_pressed=Profile.vsync_enabled
		sync.toggled.connect(func(value:bool):Profile.vsync_enabled=value;Profile.save_profile();apply_quality())
		list.add_child(sync)
	var monitor:=CheckButton.new()
	monitor.text="Mostrar FPS, tiempos y llamadas de dibujo"
	monitor.button_pressed=Profile.performance_overlay
	monitor.toggled.connect(func(value:bool):Profile.performance_overlay=value;Profile.save_profile())
	list.add_child(monitor)
	label(list,"Límite de FPS",18,MUTED)
	var caps:=[30,60,90,120,144,0]
	options(list,["30","60","90","120","144","Sin límite"],caps.find(Profile.fps_limit),func(i:int):Profile.fps_limit=caps[i];Profile.save_profile();apply_quality())
	button(list,"PERSONALIZAR CONTROLES",func():show_controls(false),true)
	label(list,"Efectos visuales de impacto",18,MUTED)
	options(list,["Sin sangre","Reducidos","Completos"],Profile.violence,func(i: int): Profile.violence=i; Profile.save_profile())
	label(list,"Sensibilidad de cámara",18,MUTED)
	var slider := HSlider.new()
	slider.min_value = 0.3
	slider.max_value = 2.5
	slider.step = 0.1
	slider.value = Profile.sensitivity
	slider.custom_minimum_size.y = 40
	slider.value_changed.connect(func(value: float): Profile.sensitivity=value; Profile.save_profile())
	list.add_child(slider)
	var touch_toggle := CheckButton.new()
	touch_toggle.text = "Controles táctiles"
	touch_toggle.button_pressed = touch_controls_enabled()
	touch_toggle.disabled = tv_mode
	if tv_mode:
		touch_toggle.text = "Controles táctiles (no disponibles en TV)"
	touch_toggle.toggled.connect(func(value: bool): Profile.touch=value; Profile.save_profile())
	list.add_child(touch_toggle)
	button(list,"CÓDIGOS SECRETOS  →",show_secret_codes)
	label(list,"Salto inicial: Espacio / A del mando. El ataque del mando conserva RT y RB. En el menú puedes cambiar cada entrada y añadir alternativas.",16).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label(list,"Táctil: arrastra izquierda para moverte, derecha para mirar y usa los botones de ataque, salto, postura y acciones contextuales.",16).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	button(list,"GUARDAR Y VOLVER",show_lobby,true)
	focus_menu(list)

func show_controls(from_pause:bool=false)->void:
	controls_open=true
	controls_paused=from_pause
	capture_id=""
	var list:=page("CONTROLES PERSONALIZADOS","Elige el dispositivo. Asigna, añade o borra entradas; se guardan al instante.",close_controls)
	if from_pause:state="paused"
	options(list,["Teclado y ratón","Mando"],0 if binding_family=="keyboard" else 1,func(i:int):binding_family="keyboard" if i==0 else "gamepad";show_controls(controls_paused))
	controls_status=label(list,"Escape cancela. La captura caduca en 15 segundos; también puedes volver con el ratón al configurar el mando.",15,MUTED)
	controls_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for info in RKInputBindings.rows():
		var id:String=info[0]
		var row:=HBoxContainer.new()
		row.add_theme_constant_override("separation",8)
		list.add_child(row)
		var title:=label(row,info[1],17)
		title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		title.custom_minimum_size.x=185
		var assign:=Button.new()
		assign.name="Bind_"+id
		assign.text=RKInputBindings.label_for(Profile.controls,id,binding_family)
		assign.custom_minimum_size=Vector2(290,46)
		assign.clip_text=true
		row.add_child(assign)
		assign.pressed.connect(func():begin_capture(id,assign,false))
		var more:=button(row,"＋",func():begin_capture(id,assign,true))
		more.tooltip_text="Añadir entrada alternativa (máximo cuatro)"
		var clear:=button(row,"×",func():
			cancel_capture()
			if Profile.clear_control(id,binding_family):assign.text=RKInputBindings.label_for(Profile.controls,id,binding_family))
		clear.tooltip_text="Borrar las entradas de este dispositivo"
	button(list,"RESTAURAR CONTROLES PREDETERMINADOS",func():
		if Profile.reset_controls():show_controls(controls_paused),true)
	focus_menu(list)

func close_controls()->void:
	cancel_capture()
	controls_open=false
	if controls_paused:show_pause_screen()
	else:show_settings()

func begin_capture(id:String,target:Button,append:bool)->void:
	cancel_capture()
	capture_id=id
	capture_append=append
	capture_button=target
	capture_since=Time.get_ticks_msec()
	target.text="PULSA UNA TECLA / BOTÓN" if binding_family=="keyboard" else "PULSA O MUEVE EL MANDO"
	controls_status.text="Capturando "+id+" · "+("añadir" if append else "reemplazar")+". Escape cancela; tiempo límite 15 s."

func cancel_capture()->void:
	if capture_id!="" and is_instance_valid(capture_button):
		capture_button.text=RKInputBindings.label_for(Profile.controls,capture_id,binding_family)
	capture_id=""
	capture_button=null

func capture_control(event:InputEvent)->bool:
	if capture_id=="":return false
	if event is InputEventKey and event.pressed and event.physical_keycode==KEY_ESCAPE:
		# Escape is the universal cancel; restoring defaults recovers it for pause.
		cancel_capture()
		return true
	if Time.get_ticks_msec()-capture_since<100:return event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion
	# Let mouse GUI navigation reach the Back button when capturing a gamepad.
	if binding_family=="gamepad" and (event is InputEventMouse or event is InputEventScreenTouch):return false
	var spec:=RKInputBindings.capture(event,binding_family)
	if spec.is_empty():return event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion
	var result:String =Profile.change_control(capture_id,binding_family,spec,capture_append)
	if result.is_empty():
		cancel_capture()
		controls_status.text="Asignación guardada."
	else:
		controls_status.text=result+" Prueba otra entrada o Escape."
		if is_instance_valid(capture_button):capture_button.text=result
	return true



# Keep code entry in its own lobby-only menu: no player input is routed here.
# The on-screen alphabet works with directional focus, including TV remotes.
func show_secret_codes() -> void:
	var list:=page("CÓDIGOS SECRETOS","Introduce un código especial para canjear sus beneficios.")
	var entry:=LineEdit.new()
	entry.name="SecretCodeEntry"
	entry.placeholder_text="Introduce tu código"
	entry.max_length=24
	entry.custom_minimum_size.y=54
	entry.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	entry.add_theme_font_size_override("font_size",24)
	entry.add_theme_stylebox_override("normal",style(Color(0.09,0.14,0.15),Color(0.25,0.34,0.34),1,6))
	entry.add_theme_stylebox_override("focus",style(Color(0.09,0.14,0.15),GOLD,2,6))
	entry.virtual_keyboard_enabled=not tv_mode
	list.add_child(entry)
	var grid:=GridContainer.new()
	grid.columns=12
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",6)
	list.add_child(grid)
	var keys:Array[Button]=[]
	for character in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789":
		var key:=button(grid,character,func():
			if entry.text.length()<entry.max_length:
				entry.text+=character
				entry.caret_column=entry.text.length()
		)
		key.name="SecretKey"+character
		key.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		keys.append(key)
	var action_row:=HBoxContainer.new()
	list.add_child(action_row)
	var backspace:=button(action_row,"BORRAR ÚLTIMO",func():
		if not entry.text.is_empty():
			entry.text=entry.text.left(entry.text.length()-1)
			entry.caret_column=entry.text.length()
	)
	var clear:=button(action_row,"LIMPIAR",func():entry.clear())
	var submit:=func():
		var feedback:=list.get_node("SecretFeedback") as Label
		_submit_secret_code(entry,feedback)
	var redeem:=button(action_row,"CANJEAR",submit,true)
	redeem.name="SecretRedeem"
	for control in [backspace,clear,redeem]:
		control.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var result:=label(list,"Puedes escribir con el teclado o usar los botones.",18,MUTED)
	result.name="SecretFeedback"
	result.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	result.custom_minimum_size.y=36
	entry.text_submitted.connect(func(_text: String):_submit_secret_code(entry,result))
	button(list,"VOLVER A CONFIGURACIÓN",show_settings)
	# Explicit vertical focus connections keep pad/remote navigation reliable.
	entry.focus_neighbor_bottom=entry.get_path_to(keys[0])
	for i in keys.size():
		if i<12:keys[i].focus_neighbor_top=keys[i].get_path_to(entry)
		else:keys[i].focus_neighbor_top=keys[i].get_path_to(keys[i-12])
		if i<keys.size()-12:keys[i].focus_neighbor_bottom=keys[i].get_path_to(keys[i+12])
		else:keys[i].focus_neighbor_bottom=keys[i].get_path_to(backspace if i%12<4 else (clear if i%12<8 else redeem))
	if tv_mode or not Input.get_connected_joypads().is_empty():
		keys[0].grab_focus()
	else:
		entry.grab_focus()

func _submit_secret_code(entry: LineEdit,result: Label) -> void:
	# Clear before processing so a duplicate queued activation is harmless.
	var attempt:=entry.text.strip_edges()
	if attempt.is_empty():return
	entry.clear()
	var reply:Dictionary=Profile.redeem_secret_code(attempt)
	result.text=str(reply.message)
	result.add_theme_color_override("font_color",GOLD if reply.ok else Color(1.0,0.61,0.44))
	if not reply.ok:return
	var previous_warning:=screen.find_child("ProfileWarning",true,false) as Label
	if is_instance_valid(previous_warning):previous_warning.hide()
	var wallet:=screen.find_child("WalletAmount",true,false) as Label
	if is_instance_valid(wallet):
		wallet.text="%s MONEDAS" % RKRules.money(Profile.coins)

# Paint a real loading state before constructing the heavy playable scene.
# The existing synchronous mission API remains deterministic for tests/tools.
func request_match() -> void:
	if state not in ["lobby","menu","result"] or (state=="result" and not settled):return
	if not Profile.can_play(difficulty,mode):
		show_match_setup()
		return
	state="loading"
	var r:=new_screen()
	var cover:=ColorRect.new()
	cover.color=INK
	r.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center:=panel(r,Vector4(.27,.36,.73,.64),Vector4.ZERO)
	label(center,"CARGANDO LA CASA",27,GOLD)
	label(center,"Preparando escenario y equipo…",17,MUTED)
	await get_tree().process_frame
	await get_tree().process_frame
	if state=="loading":start_match()

func start_match() -> void:
	if state in ["arrival","playing","driver","departure","paused"] or (state=="result" and not settled):
		return
	if not Profile.can_play(difficulty,mode):
		show_match_setup()
		return
	var new_id: int = Profile.begin_mission()
	if new_id==0:
		show_match_setup()
		return
	mission_id=new_id
	mission_helpers.clear()
	active_helper_slots.clear()
	for id:String in MISSION_HELPER_IDS:
		var slots:Array[int]=[]
		for slot in 3:
			var selected:bool=call("helper_selected",id,slot) if Profile.has_method("helper_levels") else (slot==0 and helper_selected(id))
			if selected:slots.append(slot)
		active_helper_slots[id]=slots
		mission_helpers[id]=not slots.is_empty()
	helper_selection.clear()
	credited_rats.clear()
	pending_success=false
	cleanup_mode=false
	mission_defeat=false
	departure_confirmed=false
	reset_world()
	stage = RKHouse.new()
	world.add_child(stage)
	stage.build(false,Profile.quality)
	stage.set_meta("mission_interaction_managed",true)
	player = RKPlayer.new()
	world.add_child(player)
	player.position = Vector3(0,0.12,8.7)
	player.setup()
	player.touch_enabled=touch_controls_enabled()
	player.suspend()
	player.defeated.connect(func(): mission_defeat=true; enter_cleanup(false,"Has caído. Regresa al vehículo con la carga."))
	player.health_changed.connect(update_hud)
	player.weapon_changed.connect(update_hud)
	trap_kit = RKTrapKit.new()
	world.add_child(trap_kit)
	trap_kit.setup(stage,player,Profile.traps,Profile.equipped_trap,int(Profile.equipment_value("trap_slots")))
	trap_kit.changed.connect(update_hud)
	trap_kit.notice.connect(func(text: String): status_line=text; status_time=2.0; update_hud())
	player.trap_requested.connect(func():
		if not cleanup_mode:trap_kit.use())
	player.trap_cycle_requested.connect(func():
		if not cleanup_mode:trap_kit.cycle())
	settled=false
	native_mission.reset(float(duration))
	earned=0.0
	status_line=""
	status_time=0
	cleanup=RKCleanup.new()
	world.add_child(cleanup)
	cleanup.configure(player,stage,mission_id)
	stage.interaction_guard=func(): return not cleanup.aimed_item().is_empty()
	cleanup.changed.connect(func(): earned=cleanup.delivered_reward; update_hud())
	cleanup.notice.connect(func(_message: String): update_hud())
	vehicle=RKExtractionVehicle.new()
	world.add_child(vehicle)
	vehicle.configure(stage,player)
	cleanup.vehicle=vehicle
	vehicle.arrived.connect(_on_arrived)
	vehicle.departed.connect(_on_departed)
	state="arrival"
	build_hud()
	vehicle.begin_arrival()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func mission_helper_tier(role:String,slot:int)->int:
	return int(Profile.call("helper_level",role,slot)) if Profile.has_method("helper_level") else (int(Profile.equipment_value(role)) if slot==0 else 0)

func cease_combat_helpers()->void:
	for fighter in combat_helpers:
		if is_instance_valid(fighter):fighter.cease()

func combat_helper_kills()->int:
	var result:=0
	for fighter in combat_helpers:
		if is_instance_valid(fighter):result+=fighter.kills
	return result

func _on_arrived() -> void:
	if state!="arrival":return
	state="playing"
	player.resume_inputs()
	for slot:int in active_helper_slots.get("assistant",[]):
		cleanup.start_assistant(slot,mission_helper_tier("assistant",slot))
	for slot:int in active_helper_slots.get("collector",[]):
		cleanup.start_collector(slot,mission_helper_tier("collector",slot))
	for slot:int in active_helper_slots.get("combat_assistant",[]):
		var fighter_tier:=mission_helper_tier("combat_assistant",slot)
		if fighter_tier<=0:continue
		var fighter:=RKCombatAssistant.new()
		world.add_child(fighter)
		combat_helpers.append(fighter)
		fighter.setup(self,fighter_tier,slot)
		if not is_instance_valid(combat_helper):combat_helper=fighter
	var population:int=int(RKRules.difficulties()[difficulty].population)
	var downstairs:int=roundi(population*.55)
	for i in population:
		spawn_rat(i<downstairs)
	status_line=""
	status_time=0
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if touch_controls_enabled() else Input.MOUSE_MODE_CAPTURED
	update_hud()

func enter_cleanup(success: bool, reason: String) -> void:
	if state!="playing" or cleanup_mode:return
	cleanup_mode=true
	pending_success=success
	result_reason=reason
	native_mission.clear_queue()
	player.combat_enabled=false
	player.clear_touch()
	trap_kit.process_mode=Node.PROCESS_MODE_DISABLED
	cease_combat_helpers()
	# End scoring immediately, but retain every registered corpse and bag.
	for rat in get_tree().get_nodes_in_group("rats"):
		if rat.get_parent()==world and not rat.dead:
			rat.set_physics_process(false)
			rat.queue_free()
	active_rats=0
	status_line=""
	status_time=0
	update_hud()

func interaction_action() -> Dictionary:
	if state=="driver":
		return {"kind":"depart","label":"PARTIR"}
	if state!="playing" or not is_instance_valid(cleanup):return {}
	var item:=cleanup.aimed_item()
	if not item.is_empty():
		if item.kind=="pickup" and cleanup.can_pickup():
			return {"kind":"pickup","id":item.id,"label":"BOLSA"}
		if item.kind=="collect" and cleanup.can_collect(int(cleanup.records[item.id].volume)):
			return {"kind":"collect","id":item.id,"label":"RECOGER"}
		return {"kind":"blocked","label":"MANOS OCUPADAS" if item.kind=="pickup" else "BOLSAS LLENAS"}
	var zone:=vehicle.aimed_zone(player.camera)
	var point:=player.global_position
	if zone=="cargo" and vehicle.can_load(point):
		if vehicle.free_bags()==0:return {"kind":"blocked","label":"CAMIONETA LLENA · %d/%d" % [vehicle.loaded_bags,vehicle.cargo_capacity]}
		if cleanup.carried!=0:
			var count:=mini(cleanup.hand.size(),vehicle.free_bags())
			return {"kind":"deposit","label":"CARGAR %d/%d BOLSAS" % [count,cleanup.hand.size()] if cleanup.hand.size()>1 else "CARGAR"}
	if cleanup.carried==0 and cleanup.flying.is_empty() and zone=="board" and vehicle.can_board(point):
		return {"kind":"blocked","label":"ASISTENTE DESCARGANDO"} if cleanup.assistant_busy() and vehicle.free_bags()>0 else {"kind":"board","label":"SUBIR"}
	return {}

func interact() -> void:
	var action:=interaction_action()
	match action.get("kind",""):
		"deposit":cleanup.deposit()
		"board":
			if vehicle.board(player):
				cease_combat_helpers()
				player.suspend()
				state="driver"
				status_line=""
				status_time=0
		"depart":
			if vehicle.begin_departure():
				state="departure"
		"collect":cleanup.collect(int(action.id),true)
		"pickup":cleanup.pickup(int(action.id),true)
		"blocked":pass
		_:
			if state=="playing":stage.request_light_toggle()
	update_hud()

func _on_departed() -> void:
	if state!="departure" or departure_confirmed:return
	departure_confirmed=true
	finish_match(pending_success and not mission_defeat,result_reason if pending_success else "Misión finalizada")

func _physics_process(delta: float) -> void:
	if state in ["playing","driver"] and Input.is_action_just_pressed(RKHouse.LIGHT_ACTION) and (state=="driver" or player.action_ready(RKHouse.LIGHT_ACTION)):
		interact()
	if state!="playing":
		bag_pad_time=-1.0
		return
	if player.action_ready("rk_drop_bag") and Input.is_action_just_pressed("rk_drop_bag"):
		cleanup.drop()
	if player.action_ready("rk_throw_bag") and Input.is_action_just_pressed("rk_throw_bag"):
		cleanup.throw_bag()
	if Input.is_action_just_pressed("rk_bag_pad") and player.action_ready("rk_bag_pad"):bag_pad_time=0.0
	if bag_pad_time>=0.0:
		if Input.is_action_pressed("rk_bag_pad"):bag_pad_time+=delta
		else:
			if bag_pad_time>=.35:cleanup.throw_bag()
			else:cleanup.drop()
			bag_pad_time=-1.0

func spawn_rat(lower:bool=false) -> RKRat:
	var id := RKRules.roll_species(difficulty,rng)
	var rat := RKRat.new()
	world.add_child(rat)
	rat.basement_level=lower and is_instance_valid(stage.basement)
	rat.position=stage.basement.spawn_point(float(RKRules.species()[id].size),player.global_position) if rat.basement_level else stage.spawn_point(player.position,0.34*float(RKRules.species()[id].size),difficulty>1)
	rat.setup(id,stage,player,RKRules.difficulties()[difficulty].speed,true)
	rat.impact_fx=cleanup.effects
	rat.add_to_group("rats")
	rat.eliminated.connect(on_rat_eliminated)
	rat.bite.connect(player.damage)
	native_mission.spawn()
	return rat

func on_rat_eliminated(rat: RKRat) -> void:
	if state!="playing" or cleanup_mode or not is_instance_valid(rat) or not rat.dead or rat.get_parent()!=world:
		return
	var instance_id:=rat.get_instance_id()
	if credited_rats.has(instance_id):
		return
	credited_rats[instance_id]=true
	var event:Dictionary=native_mission.eliminate(rat.species,float(Profile.equipment_value("bounty")),difficulty,mode,rat.basement_level)
	cleanup.register_death(rat,float(event.reward))
	status_line=""
	status_time=0
	match int(event.completion):
		1:
			pending_success=true
			enter_cleanup(true,"Contrato completado")
		2:
			pending_success=true
			enter_cleanup(true,"Exterminio total completado")
	update_hud()

func build_hud() -> void:
	var r := new_screen()
	hud_root=r
	hud_ui=RKGameHUD.new()
	hud_ui.name="GameHUD"
	r.add_child(hud_ui)
	hud_ui.open(self,touch_controls_enabled())
	hud_info=hud_ui.info
	hud_coins=hud_ui.coins
	hud_health=hud_ui.health
	hud_health_label=hud_ui.health_label
	hud_weapon=hud_ui.weapon
	hud_notice=hud_ui.notice
	hud_gold=hud_ui.gold
	hud_trap=hud_ui.trap
	attack_control=hud_ui.attack
	reload_control=hud_ui.reload
	trap_control=hud_ui.place
	trap_next_control=hud_ui.cycle
	pause_control=hud_ui.pause
	interact_control=hud_ui.cargo_action
	drop_control=hud_ui.drop_action
	throw_control=hud_ui.throw_action
	crouch_control=hud_ui.crouch
	jump_control=hud_ui.jump
	update_hud()

func update_hud() -> void:
	if is_instance_valid(hud_ui) and is_instance_valid(player):
		hud_ui.refresh()

func pause_match() -> void:
	if state not in ["playing","driver"]:
		return
	paused_state=state
	state="paused"
	player.suspend()
	world.process_mode=Node.PROCESS_MODE_DISABLED
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	show_pause_screen()

func show_pause_screen()->void:
	state="paused"
	controls_open=false
	var r := new_screen()
	var p := panel(r,Vector4(0.28,0.25,0.72,0.75),Vector4(0,0,0,0))
	label(p,"MISIÓN EN PAUSA",30,GOLD)
	button(p,"CONTINUAR",resume_match,true).grab_focus()
	button(p,"PERSONALIZAR CONTROLES",func():show_controls(true))
	label(p,"Para terminar, vuelve al vehículo y confirma la salida.",18).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func resume_match() -> void:
	if state!="paused":
		return
	controls_open=false
	cancel_capture()
	state=paused_state
	world.process_mode=Node.PROCESS_MODE_INHERIT
	build_hud()
	if state=="playing":player.resume_inputs()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if touch_controls_enabled() else Input.MOUSE_MODE_CAPTURED

func finish_if_current(session_id: int, reason: String) -> void:
	if session_id==mission_id:
		enter_cleanup(true,reason)

func finish_match(success: bool, reason: String) -> void:
	if settled or state not in ["departure","result"] or not departure_confirmed:
		return
	if state=="result":
		success=result_success
		reason=result_reason
	result_success=success
	result_reason=reason
	state="result"
	player.suspend()
	world.process_mode=Node.PROCESS_MODE_DISABLED
	earned=cleanup.delivered_reward
	var contract:=RKRules.contract_bonus(int(Profile.equipment_value("contract")),difficulty) if success else 0
	earned+=contract
	var rank_before:=RKRules.rank_index(Profile.total_kills)
	var license_before:int =Profile.unlocked_difficulty()
	var completed_before:=RKRules.career_total(Profile.career,difficulty)
	var mastery_before:=RKMastery.medal(difficulty,mode,int(Profile.mastery[difficulty][mode]))
	var marks_before:int =Profile.field_mask(player.weapon_id)
	settled=Profile.settle(earned,kills,success,mission_id,difficulty,mode,player.weapon_id,player.personal_kills)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	var r := new_screen()
	header(r)
	# The result now reports certificates as well as payment. Give it a
	# scrollable body so the exit buttons remain reachable on every screen.
	var outer:=panel(r,Vector4(0.18,0.16,0.82,0.94),Vector4(0,0,0,0))
	var result_scroll:=ScrollContainer.new()
	result_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	result_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	result_scroll.follow_focus=true
	outer.add_child(result_scroll)
	var p:=vbox(result_scroll,8)
	p.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label(p,reason,30,GOLD)
	label(p,"Eliminados: %d · Entregados: %d" % [kills,cleanup.delivered],23)
	if cleanup.assisted_bags>0 or not combat_helpers.is_empty():
		label(p,"Logística: %d bolsas · Ayudantes combate: %d bajas" % [cleanup.assisted_bags,combat_helper_kills()],17,MUTED)
	coin_label(p,"Monedas obtenidas: +%s" % RKRules.money(earned),26,GOLD)
	if contract>0:
		coin_label(p,"Incluye pago por contrato: +%d" % contract,18,GOLD)
	if settled:
		var career_result:="Siguiente rango: "+RKRules.next_rank_text(Profile.total_kills)
		if Profile.unlocked_difficulty()>license_before:career_result="NUEVA LICENCIA: "+RKRules.difficulties()[Profile.unlocked_difficulty()].name
		elif RKRules.career_total(Profile.career,difficulty)>completed_before:career_result="Misión certificada · "+str(RKRules.career_total(Profile.career,difficulty))+" completadas en "+RKRules.difficulties()[difficulty].name
		elif success:career_result="Sin certificación: entrega al menos %d roedores y cumple el objetivo." % RKRules.career_goal(difficulty)
		var medal_now:=RKMastery.medal(difficulty,mode,int(Profile.mastery[difficulty][mode]))
		if medal_now>mastery_before:career_result+="\nNueva medalla: %s · +%d estrellas" % [RKMastery.medal_names()[medal_now],medal_now-mastery_before]
		if Profile.field_mask(player.weapon_id)!=marks_before:career_result+="\nNuevo sello de arma · "+RKMastery.field_text(Profile.field_mask(player.weapon_id))
		label(p,career_result,16,GOLD).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if settled and RKRules.rank_index(Profile.total_kills)>rank_before:
		var rank: Dictionary=RKRules.ranks()[RKRules.rank_index(Profile.total_kills)]
		label(p,"Nuevo rango: %s (recompensa incluida en el saldo)" % rank.name,18,GOLD)
	if settled:
		coin_label(p,"Saldo guardado: %s" % RKRules.money(Profile.coins),18,MUTED)
		button(p,"VOLVER AL LOBBY",func(): build_lobby(); show_lobby(),true).grab_focus()
		button(p,"REPETIR MISIÓN",repeat_match_setup)
	else:
		coin_label(p,"No se guardó el resultado. Tus ganancias siguen pendientes.",18,GOLD).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		button(p,"REINTENTAR GUARDADO",func(): finish_match(success,reason),true).grab_focus()

func _process(delta: float) -> void:
	update_performance_overlay(delta)
	if controls_open and capture_id!="" and Time.get_ticks_msec()-capture_since>=15000:
		cancel_capture()
		if is_instance_valid(controls_status):controls_status.text="Captura cancelada por tiempo. Selecciona otra acción."
	clock+=delta
	if is_instance_valid(lobby_avatar):
		RKVisuals.animate_exterminator(lobby_avatar,clock)
	if state in ["playing","driver"]:
		status_time=maxf(0.0,status_time-delta)
		var step:Vector2i=native_mission.advance(delta,state=="playing" and not cleanup_mode and mode==0,difficulty)
		if step.x==3 or step.x==4:
			var enough:=step.x==3
			enter_cleanup(enough,"Tiempo agotado · objetivo cumplido" if enough else "Tiempo agotado · objetivo mínimo no alcanzado")
			return
		if step.y>=0:spawn_rat(step.y==1)
		hud_tick+=delta
		if hud_tick>=0.1:
			hud_tick=0
			update_hud()

func _input(event: InputEvent) -> void:
	if controls_open and capture_control(event):
		get_viewport().set_input_as_handled()
		return
	# Route genuine multitouch independently of the mouse emulation used by menus.
	if state not in ["playing","driver"] or not is_instance_valid(player) or not touch_controls_enabled():
		return
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.canceled:
			if is_instance_valid(interact_control) and interact_control.visible and interact_control.get_global_rect().has_point(event.position):
				button_touches[event.index]=interact_control
				interact()
			elif is_instance_valid(drop_control) and drop_control.visible and drop_control.get_global_rect().has_point(event.position):
				button_touches[event.index]=drop_control
				cleanup.drop()
			elif is_instance_valid(throw_control) and throw_control.visible and throw_control.get_global_rect().has_point(event.position):
				button_touches[event.index]=throw_control
				cleanup.throw_bag()
			elif state=="playing" and is_instance_valid(jump_control) and jump_control.visible and jump_control.get_global_rect().has_point(event.position):
				button_touches[event.index]=jump_control
				player.queue_jump()
			elif state=="playing" and is_instance_valid(crouch_control) and crouch_control.visible and crouch_control.get_global_rect().has_point(event.position):
				button_touches[event.index]=crouch_control
				player.toggle_crouch()
			elif state=="playing" and not cleanup_mode and is_instance_valid(attack_control) and attack_control.visible and attack_control.get_global_rect().has_point(event.position):
				if attack_touch == -1:
					attack_touch = event.index
					player.touch_fire = true
					player.queue_attack()
				button_touches[event.index] = attack_control
			elif is_instance_valid(reload_control) and reload_control.visible and reload_control.get_global_rect().has_point(event.position):
				button_touches[event.index] = reload_control
				player.reload_weapon()
			elif state=="playing" and not cleanup_mode and is_instance_valid(trap_control) and trap_control.visible and trap_control.get_global_rect().has_point(event.position):
				button_touches[event.index] = trap_control
				trap_kit.use()
			elif state=="playing" and not cleanup_mode and is_instance_valid(trap_next_control) and trap_next_control.visible and trap_next_control.get_global_rect().has_point(event.position):
				button_touches[event.index] = trap_next_control
				trap_kit.cycle()
			elif is_instance_valid(pause_control) and pause_control.visible and pause_control.get_global_rect().has_point(event.position):
				pause_match()
			elif is_instance_valid(stage) and stage.accepts_light_touch(event.position):
				button_touches[event.index] = stage.light_prompt
				interact()
			else:
				player.handle_touch(event)
		else:
			if event.index == attack_touch:
				attack_touch = -1
				player.touch_fire = false
			button_touches.erase(event.index)
			# A release must still reach the owner, even over another control.
			player.handle_touch(event)
	elif event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
		if event.index == attack_touch and player.look_touch == -1:
			# Two-thumb phone play: move with the left thumb, hold & drag fire
			# with the right thumb to aim. A third dedicated look finger still works.
			player.look(event.relative,0.0035*Profile.sensitivity)
		elif not button_touches.has(event.index):
			player.handle_touch(event)

func handle_back() -> void:
	if controls_open:
		if capture_id!="":cancel_capture()
		else:close_controls()
		return
	match state:
		"playing","driver": pause_match()
		"paused": resume_match()
		"menu": show_lobby()
		"result":
			# A failed disk save must remain on the retry screen; returning
			# to the lobby would discard the only pending mission result.
			if settled:
				build_lobby()
				show_lobby()

func _unhandled_input(event: InputEvent) -> void:
	# Popups consume ui_cancel themselves before the game receives unhandled input.
	if not event.is_echo() and (event.is_action_pressed("rk_pause") or (state not in ["playing","driver"] and event.is_action_pressed("ui_cancel"))):
		if state != "lobby":
			get_viewport().set_input_as_handled()
			handle_back()

func _joy_connection_changed(_device: int, connected: bool) -> void:
	if not connected and state in ["playing","driver"]:
		pause_match()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED] and state in ["playing","driver"]:
		pause_match()
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST:
		handle_back()
	elif what==NOTIFICATION_WM_CLOSE_REQUEST:
		if state in ["arrival","playing","driver","departure","paused","result"] and not settled:
			# OS-close is not an in-game exit; persist delivered cargo once.
			settled=Profile.settle(cleanup.delivered_reward,kills,false,mission_id)
			if not settled:return
		get_tree().quit()
