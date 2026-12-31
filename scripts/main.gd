extends Node3D

const GOLD = Color(0.96,0.76,0.28)
const INK = Color(0.055,0.085,0.095,0.96)
const MUTED = Color(0.68,0.76,0.76)
var world: Node3D
var stage: RKHouse
var lobby_avatar: Node3D
var lobby_camera: Camera3D
var player: RKPlayer
var trap_kit: RKTrapKit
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
var active_rats := 0
var kills := 0
var earned := 0.0
var remaining_time := 0.0
var gold_time := 0.0
var respawn_queue := 0
var spawn_cooldown := 0.0
var hud_tick := 0.0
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
	build_lobby()
	show_lobby()

func apply_quality() -> void:
	get_viewport().scaling_3d_scale = [0.70,0.88,1.0][Profile.quality]
	if is_instance_valid(stage) and is_instance_valid(stage.lighting):
		stage.lighting.shadow_enabled = Profile.quality > 0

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
	lobby_avatar = null

func build_lobby() -> void:
	reset_world()
	stage = RKHouse.new()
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
	var c := label(wallet,"%s MONEDAS" % RKRules.money(Profile.coins),23,GOLD)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var stat := label(wallet,"%s bajas totales" % Profile.total_kills,14,MUTED)
	stat.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var warning: String = Profile.save_error if not Profile.save_error.is_empty() else Profile.profile_warning
	if not warning.is_empty():
		label(names,warning,13,GOLD)

func page(title_text: String,subtitle: String = "") -> VBoxContainer:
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
	button(h,"VOLVER",show_lobby)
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
	state = "lobby"
	if not is_instance_valid(lobby_avatar):
		build_lobby()
	var r := new_screen()
	header(r)
	var nav := panel(r,Vector4(0,0.23,0.30,0.82),Vector4(22,0,0,0),true)
	label(nav,"TU PRÓXIMO CONTRATO",14,MUTED)
	label(nav,"LA CASA",32,GOLD)
	label(nav,"Mapa 01 · Residencial",15,MUTED)
	var first := button(nav,"JUGAR  →",show_match_setup,true)
	button(nav,"ARMERÍA",show_armory)
	button(nav,"TIENDA",show_shop)
	button(nav,"ESTADÍSTICAS",show_stats)
	button(nav,"CONFIGURACIÓN",show_settings)
	first.grab_focus()
	var equipment := panel(r,Vector4(0.66,1,1,1),Vector4(0,-116,-22,-20),true)
	label(equipment,RKRules.WEAPONS[Profile.equipped_weapon].name,23,GOLD)
	label(equipment,"%s  ·  Nivel %s" % [RKRules.SUITS[Profile.equipped_suit].name,Profile.weapons[Profile.equipped_weapon]],16)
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

func show_match_setup() -> void:
	var list := page("PREPARAR CONTRATO","La casa · Cocina, sala, dormitorio, cuarto de servicio y jardín")
	label(list,"Dificultad",18,MUTED)
	var names: Array = []
	for d in RKRules.DIFFICULTIES:
		names.append(d.name)
	options(list,names,difficulty,func(i: int): difficulty=i; show_match_setup())
	label(list,"Modo de juego",18,MUTED)
	options(list,RKRules.MODES,mode,func(i: int): mode=i; show_match_setup())
	var d: Dictionary = RKRules.DIFFICULTIES[difficulty]
	var description := ""
	if mode == 0:
		label(list,"Duración",18,MUTED)
		options(list,["3 minutos","5 minutos","10 minutos"],[180,300,600].find(duration),func(i: int): duration=[180,300,600][i]; show_match_setup())
		description = "Extermina tantos roedores como puedas. Reaparecen hasta que se agote el tiempo."
	elif mode == 1:
		description = "Elimina %s roedores para completar el contrato." % RKRules.target(difficulty,mode)
	else:
		description = "Elimina los %s roedores. No reaparecen." % d.population
	var detail := label(list,description,20)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label(list,"%s roedores iniciales   ·   Mutantes: hasta %.0f%% (condicionales)" % [d.population,d.mutants*100],16,MUTED)
	label(list,"Las recompensas NO aumentan por dificultad. Solo una rata dorada activa ×2.",15,GOLD)
	button(list,"INICIAR MISIÓN",start_match,true)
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
	for id in RKRules.WEAPON_ORDER:
		if not Profile.weapons.has(id):
			continue
		var level: int = Profile.weapons[id]
		var w := RKRules.weapon_stats(id,level)
		var row := item_row(list,w.name,"Nivel %d/%d · Daño %d · Intervalo %.2fs" % [level,RKRules.MAX_WEAPON_LEVEL,w.damage,w.cooldown])
		var equip := button(row,"EQUIPADA" if Profile.equipped_weapon==id else "EQUIPAR",func(): Profile.equip_weapon(id); refresh_avatar(); show_armory())
		equip.disabled = Profile.equipped_weapon==id
		var price := RKRules.upgrade_price(id,level)
		var upgrade := button(row,"MÁXIMO" if level>=RKRules.MAX_WEAPON_LEVEL else "MEJORAR · %d" % price,func(): Profile.upgrade_weapon(id,level); show_armory(),true)
		upgrade.disabled = level>=RKRules.MAX_WEAPON_LEVEL or Profile.coins<price
	label(list,"TRAMPAS · la elegida es la primera que colocas",18,MUTED)
	for id in Profile.traps:
		var t: Dictionary = RKRules.TRAPS[id]
		var row := item_row(list,t.name,t.description,trap_icon(id))
		var equip := button(row,"EQUIPADA" if Profile.equipped_trap==id else "EQUIPAR",func(): Profile.equip_trap(id); show_armory())
		equip.disabled = Profile.equipped_trap==id
	button(list,"ABRIR TIENDA",show_shop)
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
		picture.custom_minimum_size = Vector2(104,104)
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
		var row := item_row(list,pair[0],str(pair[1]))
		row.custom_minimum_size.y = 55
	label(list,"Recompensa base: Común 1 · Veloz 5 · Mutante 30 · Radiactiva 50 · Tanque 75 · Dorada 500",16,GOLD).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button(list,"VOLVER AL LOBBY",show_lobby)
	focus_menu(list)

func show_settings() -> void:
	var list := page("CONFIGURACIÓN","Ajustes de rendimiento y controles.")
	label(list,"Calidad gráfica",18,MUTED)
	options(list,["Baja · sin sombras","Media","Alta"],Profile.quality,func(i: int): Profile.quality=i; Profile.save_profile(); apply_quality())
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
	label(list,"PC: WASD / flechas · ratón para mirar · clic / F / Enter para atacar · R para recargar · E para interruptores · G coloca o retira trampa · Q cambia de trampa · Esc para pausa.",16).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label(list,"Mando: sticks para mover y mirar · RT, RB o A atacar · X recargar · Y interruptores · LB coloca o retira trampa · Back/Select cambia de trampa · Start/B pausa. TV: para apuntar se necesita mando con stick derecho.",16).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label(list,"Táctil: arrastra izquierda para moverte, derecha para mirar; usa los botones de ataque, recarga, trampa, cambio de trampa e interruptor cuando aparezca.",16).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button(list,"GUARDAR Y VOLVER",show_lobby,true)
	focus_menu(list)

func start_match() -> void:
	if state in ["playing","paused"] or (state=="result" and not settled):
		return
	var new_id: int = Profile.begin_mission()
	if new_id==0:
		show_match_setup()
		return
	mission_id=new_id
	credited_rats.clear()
	pending_success=false
	reset_world()
	stage = RKHouse.new()
	world.add_child(stage)
	stage.build(false,Profile.quality)
	player = RKPlayer.new()
	world.add_child(player)
	player.position = Vector3(0,0.12,8.7)
	player.setup()
	player.touch_enabled=touch_controls_enabled()
	player.resume_inputs()
	player.defeated.connect(func(): finish_match(false,"El exterminador ha caído"))
	player.health_changed.connect(update_hud)
	player.weapon_changed.connect(update_hud)
	trap_kit = RKTrapKit.new()
	world.add_child(trap_kit)
	trap_kit.setup(stage,player,Profile.traps,Profile.equipped_trap,Profile.trap_slots)
	trap_kit.changed.connect(update_hud)
	trap_kit.notice.connect(func(text: String): status_line=text; status_time=2.0; update_hud())
	player.trap_requested.connect(trap_kit.use)
	player.trap_cycle_requested.connect(trap_kit.cycle)
	settled=false
	kills=0
	earned=0.0
	gold_time=0
	active_rats=0
	respawn_queue=0
	spawn_cooldown=0
	remaining_time=float(duration)
	status_line="MISIÓN ACTIVA"
	status_time=3
	state="playing"
	for i in int(RKRules.DIFFICULTIES[difficulty].population):
		spawn_rat()
	build_hud()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if touch_controls_enabled() else Input.MOUSE_MODE_CAPTURED

func spawn_rat() -> RKRat:
	var id := RKRules.roll_species(difficulty,rng)
	var rat := RKRat.new()
	world.add_child(rat)
	rat.position = stage.spawn_point(player.position,0.34*float(RKRules.SPECIES[id].size),difficulty>1)
	rat.setup(id,stage,player,RKRules.DIFFICULTIES[difficulty].speed)
	rat.add_to_group("rats")
	rat.eliminated.connect(on_rat_eliminated)
	rat.bite.connect(player.damage)
	active_rats+=1
	return rat

func on_rat_eliminated(rat: RKRat) -> void:
	if state!="playing" or not is_instance_valid(rat) or not rat.dead or rat.get_parent()!=world:
		return
	var instance_id:=rat.get_instance_id()
	if credited_rats.has(instance_id):
		return
	credited_rats[instance_id]=true
	active_rats=maxi(0,active_rats-1)
	kills+=1
	var reward := RKRules.reward_for(rat.species,gold_time>0)
	earned+=reward
	status_line="+%s  ·  %s" % [RKRules.money(reward),rat.data.name]
	status_time=1.8
	if rat.species=="gold":
		gold_time=RKRules.GOLD_DURATION
		status_line="¡RATA DORADA! +500 · MONEDAS ×2"
		status_time=4.0
	if mode==0:
		respawn_queue+=1
	elif mode==1 and kills>=RKRules.target(difficulty,mode):
		pending_success=true
		call_deferred("finish_if_current",mission_id,"Contrato completado")
	elif mode==2 and active_rats==0:
		pending_success=true
		call_deferred("finish_if_current",mission_id,"Exterminio total completado")
	update_hud()

func build_hud() -> void:
	var r := new_screen()
	hud_root = r
	var left := panel(r,Vector4(0,0,0,0),Vector4(18,16,360,124),true)
	label(left,RKRules.DIFFICULTIES[difficulty].name.to_upper()+"  /  "+RKRules.MODES[mode].to_upper(),14,GOLD)
	hud_info=label(left,"",24)
	hud_gold=label(left,"",16,GOLD)
	var right := panel(r,Vector4(1,0,1,0),Vector4(-248,16,-18,102),true)
	label(right,"MONEDAS DE MISIÓN",13,MUTED)
	hud_coins=label(right,"",30,GOLD)
	var bottom := panel(r,Vector4(0,1,0,1),Vector4(18,-115,265,-18),true)
	hud_health_label=label(bottom,"",17)
	hud_health=ProgressBar.new()
	hud_health.max_value=player.max_hp
	hud_health.custom_minimum_size.y=16
	hud_health.show_percentage=false
	bottom.add_child(hud_health)
	var right_bottom := panel(r,Vector4(1,1,1,1),Vector4(-285,-140,-18,-18),true)
	hud_weapon=label(right_bottom,"",16)
	hud_trap=label(right_bottom,"",15,GOLD)
	var aim_center := CenterContainer.new()
	aim_center.mouse_filter=Control.MOUSE_FILTER_IGNORE
	r.add_child(aim_center)
	aim_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var crosshair := label(aim_center,"+",31,Color(1,0.96,0.75))
	crosshair.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var notice := label(r,"",22,GOLD)
	notice.anchor_left=0.5
	notice.anchor_right=0.5
	notice.anchor_top=0.12
	notice.offset_left=-250
	notice.offset_right=250
	notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hud_notice=notice
	if touch_controls_enabled():
		var attack_button := Button.new()
		attack_button.text="ATACAR"
		r.add_child(attack_button)
		attack_button.anchor_left=1
		attack_button.anchor_top=1
		attack_button.anchor_right=1
		attack_button.anchor_bottom=1
		attack_button.offset_left=-150
		attack_button.offset_right=-20
		attack_button.offset_top=-250
		attack_button.offset_bottom=-150
		attack_button.focus_mode=Control.FOCUS_NONE
		attack_control = attack_button
		attack_button.button_down.connect(func():
			if is_instance_valid(player) and state=="playing":
				player.touch_fire=true
				player.queue_attack())
		attack_button.button_up.connect(func():
			if is_instance_valid(player): player.touch_fire=false)
		var reload_button := button(r,"RECARGAR",func(): player.reload_weapon())
		reload_button.anchor_left=1
		reload_button.anchor_top=1
		reload_button.offset_left=-290
		reload_button.offset_top=-205
		reload_button.offset_right=-156
		reload_button.offset_bottom=-150
		reload_button.focus_mode=Control.FOCUS_NONE
		reload_control = reload_button
		# Trap buttons sit above the reload button, clear of the look area centre.
		var trap_button := button(r,"TRAMPA",func(): trap_kit.use())
		var next_button := button(r,"CAMBIAR",func(): trap_kit.cycle())
		var slot := 0
		for b in [trap_button,next_button]:
			b.anchor_left=1
			b.anchor_top=1
			b.anchor_right=1
			b.anchor_bottom=1
			b.offset_left=-290 if slot==0 else -150
			b.offset_right=-156 if slot==0 else -20
			b.offset_top=-315
			b.offset_bottom=-260
			b.focus_mode=Control.FOCUS_NONE
			slot+=1
		trap_control = trap_button
		trap_next_control = next_button
		var pause_button := button(r,"PAUSA",pause_match)
		pause_button.position=Vector2(24,142)
		pause_button.focus_mode=Control.FOCUS_NONE
		pause_control = pause_button
	update_hud()

func update_hud() -> void:
	if not is_instance_valid(hud_info) or not is_instance_valid(player):
		return
	match mode:
		0:
			var t := ceili(remaining_time)
			hud_info.text="%02d:%02d  ·  %d bajas" % [t/60,t%60,kills]
		1:
			hud_info.text="%d / %d bajas" % [kills,RKRules.target(difficulty,mode)]
		2:
			hud_info.text="%d roedores restantes" % active_rats
	hud_coins.text=RKRules.money(earned)
	hud_gold.text="BONO DORADO ×2  ·  %ds" % ceili(gold_time) if gold_time>0 else ""
	hud_health_label.text="SALUD  %d / %d" % [player.hp,player.max_hp]
	hud_health.value=player.hp
	hud_notice.text=status_line if status_time>0 else ""
	var ammo_text := "CUERPO A CUERPO" if player.stats.mag==0 else ("RECARGANDO" if player.reloading>0 else "%d / %d" % [player.ammo,player.stats.mag])
	hud_weapon.text="%s  ·  Nv.%d\n%s" % [player.stats.name,Profile.weapons[player.weapon_id],ammo_text]
	if is_instance_valid(trap_kit) and is_instance_valid(hud_trap):
		var picking := trap_kit.focused_trap() != null
		var key := "Toca RETIRAR" if touch_controls_enabled() else ("LB" if not Input.get_connected_joypads().is_empty() else "G")
		hud_trap.text=trap_kit.summary()+("\n%s para retirar" % key if picking and not touch_controls_enabled() else "")
		if is_instance_valid(trap_control):
			trap_control.text="RETIRAR" if picking else "TRAMPA"

func pause_match() -> void:
	if state!="playing":
		return
	state="paused"
	player.suspend()
	world.process_mode=Node.PROCESS_MODE_DISABLED
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	var r := new_screen()
	var p := panel(r,Vector4(0.28,0.25,0.72,0.75),Vector4(0,0,0,0))
	label(p,"MISIÓN EN PAUSA",30,GOLD)
	button(p,"CONTINUAR",resume_match,true).grab_focus()
	button(p,"FINALIZAR Y CONSERVAR MONEDAS",func(): finish_match(false,"Misión abandonada"))

func resume_match() -> void:
	if state!="paused":
		return
	state="playing"
	world.process_mode=Node.PROCESS_MODE_INHERIT
	build_hud()
	player.resume_inputs()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if touch_controls_enabled() else Input.MOUSE_MODE_CAPTURED

func finish_if_current(session_id: int, reason: String) -> void:
	if session_id==mission_id:
		finish_match(true,reason)

func finish_match(success: bool, reason: String) -> void:
	if settled or state not in ["playing","paused","result"]:
		return
	if state=="result":
		success=result_success
		reason=result_reason
	elif pending_success and not success:
		success=true
		reason="Objetivo completado"
	result_success=success
	result_reason=reason
	state="result"
	player.suspend()
	world.process_mode=Node.PROCESS_MODE_DISABLED
	settled=Profile.settle(earned,kills,success,mission_id)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	var r := new_screen()
	header(r)
	var p := panel(r,Vector4(0.22,0.21,0.78,0.83),Vector4(0,0,0,0))
	label(p,reason,30,GOLD)
	label(p,"Roedores eliminados: %d" % kills,23)
	label(p,"Monedas obtenidas: +%s" % RKRules.money(earned),26,GOLD)
	if settled:
		label(p,"Saldo guardado: %s" % RKRules.money(Profile.coins),18,MUTED)
		button(p,"VOLVER AL LOBBY",func(): build_lobby(); show_lobby(),true).grab_focus()
		button(p,"REPETIR MISIÓN",start_match)
	else:
		label(p,"No se guardó el resultado. Tus ganancias siguen pendientes.",18,GOLD).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		button(p,"REINTENTAR GUARDADO",func(): finish_match(success,reason),true).grab_focus()

func _process(delta: float) -> void:
	clock+=delta
	if is_instance_valid(lobby_avatar):
		RKVisuals.animate_exterminator(lobby_avatar,clock)
	if state=="playing":
		gold_time=maxf(0.0,gold_time-delta)
		status_time=maxf(0.0,status_time-delta)
		if mode==0:
			remaining_time=maxf(0.0,remaining_time-delta)
			if remaining_time<=0:
				finish_match(true,"Tiempo agotado")
				return
			spawn_cooldown-=delta
			if respawn_queue>0 and spawn_cooldown<=0:
				respawn_queue-=1
				spawn_cooldown=0.15
				spawn_rat()
		hud_tick+=delta
		if hud_tick>=0.1:
			hud_tick=0
			update_hud()

func _input(event: InputEvent) -> void:
	# Route genuine multitouch independently of the mouse emulation used by menus.
	if state != "playing" or not is_instance_valid(player) or not touch_controls_enabled():
		return
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.canceled:
			if is_instance_valid(attack_control) and attack_control.get_global_rect().has_point(event.position):
				if attack_touch == -1:
					attack_touch = event.index
					player.touch_fire = true
					player.queue_attack()
				button_touches[event.index] = true
			elif is_instance_valid(reload_control) and reload_control.get_global_rect().has_point(event.position):
				button_touches[event.index] = true
				player.reload_weapon()
			elif is_instance_valid(trap_control) and trap_control.get_global_rect().has_point(event.position):
				button_touches[event.index] = true
				trap_kit.use()
			elif is_instance_valid(trap_next_control) and trap_next_control.get_global_rect().has_point(event.position):
				button_touches[event.index] = true
				trap_kit.cycle()
			elif is_instance_valid(pause_control) and pause_control.get_global_rect().has_point(event.position):
				pause_match()
			elif is_instance_valid(stage) and stage.accepts_light_touch(event.position):
				button_touches[event.index] = true
				stage.request_light_toggle()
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
	match state:
		"playing": pause_match()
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
	if not event.is_echo() and (event.is_action_pressed("rk_pause") or event.is_action_pressed("ui_cancel")):
		if state != "lobby":
			get_viewport().set_input_as_handled()
			handle_back()

func _joy_connection_changed(_device: int, connected: bool) -> void:
	if not connected and state == "playing":
		pause_match()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED] and state=="playing":
		pause_match()
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST:
		handle_back()
	elif what==NOTIFICATION_WM_CLOSE_REQUEST:
		if state in ["playing","paused","result"] and not settled:
			finish_match(pending_success,"Misión cerrada")
			if not settled:
				return
		get_tree().quit()
