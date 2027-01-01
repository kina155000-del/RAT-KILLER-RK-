class_name RKGameHUD
extends Control

const GOLD:=Color(0.96,0.76,0.28)
const MUTED:=Color(0.69,0.77,0.77)
const PAPER:=Color(0.96,0.96,0.92)
const SLATE:=Color(0.045,0.075,0.083,0.88)
const EDGE:=Color(0.36,0.45,0.43,0.78)
var game: Node
var touch:=false
var scale_ui:=1.0
var objective_tag: Label
var info: Label
var kill_label: Label
var coin_tag: Label
var coins: Label
var gold: Label
var health_tag: Label
var health_label: Label
var health: RKHudHealth
var weapon: Label
var ammo: Label
var ammo_tag: Label
var trap: Label
var notice: Label
var attack: RKHudAction
var reload: RKHudAction
var place: RKHudAction
var cycle: RKHudAction
var pause: RKHudAction
var crouch: RKHudAction
var jump:RKHudAction
var interact_hint:=""
var reticle_container: CenterContainer
var interaction: Button
var cargo_action: Button
var drop_action: Button
var throw_action: Button
var bag_hint: Label
var cargo_label: Label
var pressed_interaction:=false
var objective_rect:=Rect2()
var coins_rect:=Rect2()
var health_rect:=Rect2()
var weapon_rect:=Rect2()
var trap_rect:=Rect2()
var gold_rect:=Rect2()
var notice_rect:=Rect2()
var reload_progress:=0.0
var ui_font: Font

func open(owner: Node, is_touch: bool) -> void:
	game=owner
	touch=is_touch
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_font=get_theme_default_font()
	objective_tag=make_label("MissionMode",13,MUTED)
	info=make_label("ObjectiveValue",32,PAPER)
	kill_label=make_label("KillCount",17,GOLD)
	coin_tag=make_label("MoneyLabel",13,MUTED)
	coin_tag.text="CARGA REGISTRADA"
	coins=make_label("MissionCoins",30,GOLD)
	gold=make_label("GoldBonus",16,GOLD)
	cargo_label=make_label("CargoStatus",13,GOLD)
	health_tag=make_label("HealthTag",14,MUTED);health_tag.text="SALUD"
	health_label=make_label("HealthValue",23,PAPER)
	health=RKHudHealth.new();health.name="HealthSegments";add_child(health)
	weapon=make_label("WeaponName",16,PAPER)
	ammo=make_label("CurrentAmmo",29,PAPER)
	ammo_tag=make_label("AmmoType",12,MUTED)
	trap=make_label("TrapStatus",14,GOLD)
	notice=make_label("MissionNotice",18,GOLD)
	notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var center:=CenterContainer.new()
	reticle_container=center
	center.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var reticle:=Label.new()
	reticle.name="AimReticle";reticle.text="+"
	reticle.mouse_filter=Control.MOUSE_FILTER_IGNORE
	reticle.add_theme_font_size_override("font_size",19)
	reticle.add_theme_color_override("font_color",Color(1,1,.94,.94))
	reticle.add_theme_color_override("font_shadow_color",Color(0,0,0,.75))
	reticle.add_theme_constant_override("shadow_offset_x",1)
	reticle.add_theme_constant_override("shadow_offset_y",1)
	center.add_child(reticle)
	if touch:
		attack=make_action("attack","ATACAR")
		reload=make_action("reload","RECARGA")
		place=make_action("place","TRAMPA")
		cycle=make_action("cycle","CAMBIAR")
		pause=make_action("pause","PAUSA")
		crouch=make_action("crouch","")
		jump=make_action("jump","SALTO")
		jump.pressed.connect(func():game.player.queue_jump())
		crouch.tooltip_text="Agacharse / levantarse"
		attack.button_down.connect(func():
			if is_instance_valid(game.player) and game.state=="playing":
				game.player.touch_fire=true
				game.player.queue_attack())
		attack.button_up.connect(func():
			if is_instance_valid(game.player):game.player.touch_fire=false)
		reload.pressed.connect(func():game.player.reload_weapon())
		place.pressed.connect(func():game.trap_kit.use())
		cycle.pressed.connect(func():game.trap_kit.cycle())
		pause.pressed.connect(game.pause_match)
		crouch.pressed.connect(func():
			if game.state=="playing":game.player.toggle_crouch())
	cargo_action=Button.new()
	cargo_action.name="CargoInteract"
	add_child(cargo_action)
	cargo_action.focus_mode=Control.FOCUS_NONE
	cargo_action.pressed.connect(game.interact)
	drop_action=Button.new()
	drop_action.name="DropBag"
	drop_action.focus_mode=Control.FOCUS_NONE
	drop_action.text="DEJAR"
	add_child(drop_action)
	drop_action.pressed.connect(func():game.cleanup.drop())
	throw_action=Button.new()
	throw_action.name="ThrowBag"
	throw_action.focus_mode=Control.FOCUS_NONE
	throw_action.text="LANZAR"
	add_child(throw_action)
	throw_action.pressed.connect(func():game.cleanup.throw_bag())
	bag_hint=make_label("BagControls",15,GOLD)
	bag_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var family:="gamepad" if not Input.get_connected_joypads().is_empty() else "keyboard"
	interact_hint=RKInputBindings.label_for(Profile.controls,"interact",family)
	var hints:PackedStringArray=[]
	for pair in [["drop","Dejar"],["throw","Lanzar"],["bag_combo","Pulsar / mantener"]]:
		if not RKInputBindings.bindings(Profile.controls,pair[0],family).is_empty():
			hints.append(RKInputBindings.label_for(Profile.controls,pair[0],family)+" · "+pair[1])
	bag_hint.text="   ".join(hints)
	interaction=game.stage.light_prompt if is_instance_valid(game.stage) and is_instance_valid(game.stage.light_prompt) else null
	if interaction!=null:
		style_interaction(false)
	resized.connect(_layout)
	_layout()
	refresh()

func make_label(node_name: String, font_size: int, color: Color) -> Label:
	var l:=Label.new()
	l.name=node_name
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	l.clip_text=true
	l.add_theme_font_size_override("font_size",font_size)
	l.set_meta("base_font",font_size)
	l.add_theme_color_override("font_color",color)
	l.add_theme_color_override("font_shadow_color",Color(0,0,0,.65))
	l.add_theme_constant_override("shadow_offset_x",1)
	l.add_theme_constant_override("shadow_offset_y",1)
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	add_child(l)
	return l

func make_action(kind: String,title: String) -> RKHudAction:
	var b:=RKHudAction.new()
	b.name="Action_"+kind
	add_child(b)
	b.configure(kind,title)
	return b

func _rect(x: float,y: float,w: float,h: float) -> Rect2:
	return Rect2(Vector2(x,y)*scale_ui,Vector2(w,h)*scale_ui)

func place_rect(c: Control,r: Rect2) -> void:
	if c==null:return
	c.position=r.position
	c.size=r.size
	if c is Label:
		c.add_theme_font_size_override("font_size",maxi(10,roundi(float(c.get_meta("base_font",16))*scale_ui)))

func _layout() -> void:
	if objective_tag==null:return
	var s:=size
	if s.x<100 or s.y<100:s=get_viewport_rect().size
	scale_ui=clampf(minf(s.x/1280.0,s.y/720.0),0.62,1.25)
	var w:=s.x/scale_ui
	var h:=s.y/scale_ui
	objective_rect=_rect(22,18,286,100)
	coins_rect=_rect(w-226,18,204,82)
	health_rect=_rect(22,h-94,252,72)
	weapon_rect=_rect(w-286,112,264,83) if touch else _rect(w-286,h-105,264,83)
	trap_rect=_rect(22,166,252,48) if touch else _rect(w-286,h-161,264,48)
	gold_rect=_rect(22,124,218,32)
	notice_rect=_rect(w*.5-222,22,444,37)
	place_rect(objective_tag,_rect(37,26,256,24))
	place_rect(info,_rect(37,50,157,47))
	place_rect(kill_label,_rect(199,56,98,34))
	kill_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	place_rect(coin_tag,_rect(w-178,25,144,22))
	place_rect(coins,_rect(w-178,49,144,39))
	coins.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	place_rect(gold,_rect(55,125,176,30))
	place_rect(cargo_label,_rect(w-292,103 if not touch else 197,270,42))
	place_rect(cargo_action,_rect(w-350,h-321,328,54) if touch else _rect(w*.5-216,h*.57,432,48))
	place_rect(drop_action,_rect(w-350,h-382,158,48))
	place_rect(throw_action,_rect(w-184,h-382,162,48))
	place_rect(bag_hint,_rect(w*.5-240,h*.57+53,480,30))
	place_rect(health_tag,_rect(51,h-88,83,24))
	place_rect(health_label,_rect(140,h-90,118,29))
	health_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	place_rect(health,_rect(36,h-53,224,19))
	place_rect(weapon,Rect2(weapon_rect.position+Vector2(15,4)*scale_ui,Vector2(235,25)*scale_ui))
	place_rect(ammo,Rect2(weapon_rect.position+Vector2(15,31)*scale_ui,Vector2(153,39)*scale_ui))
	place_rect(ammo_tag,Rect2(weapon_rect.position+Vector2(172,40)*scale_ui,Vector2(76,26)*scale_ui))
	ammo_tag.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	place_rect(trap,Rect2(trap_rect.position+Vector2(44,6)*scale_ui,Vector2(194,35)*scale_ui))
	place_rect(notice,notice_rect)
	if touch:
		place_rect(attack,_rect(w-154,h-155,128,128))
		place_rect(reload,_rect(w-252,h-120,82,82))
		place_rect(place,_rect(w-130,h-253,82,82))
		place_rect(cycle,_rect(w-227,h-212,66,66))
		place_rect(crouch,_rect(w-321,h-208,70,70))
		place_rect(jump,_rect(w-328,h-127,72,72))
		place_rect(pause,_rect(w*.5-25,66,50,50))
	if interaction!=null and is_instance_valid(interaction):
		interaction.anchor_left=1.0 if touch else 0.5
		interaction.anchor_right=interaction.anchor_left
		interaction.anchor_top=1.0 if touch else 0.57
		interaction.anchor_bottom=interaction.anchor_top
		interaction.offset_left=(-350 if touch else -205)*scale_ui
		interaction.offset_right=(-22 if touch else 205)*scale_ui
		interaction.offset_top=(-321 if touch else 0)*scale_ui
		interaction.offset_bottom=(-267 if touch else 48)*scale_ui
		interaction.add_theme_font_size_override("font_size",roundi((15 if touch else 17)*scale_ui))
		interaction.clip_text=true
	queue_redraw()

func style_interaction(active: bool) -> void:
	if interaction==null or not is_instance_valid(interaction):
		return
	for kind in ["normal","hover","pressed","disabled","focus"]:
		var sb:=StyleBoxFlat.new()
		sb.bg_color=GOLD if (active or kind=="pressed") else Color(0.055,0.085,0.09,.93)
		sb.border_color=GOLD
		sb.set_border_width_all(1)
		sb.border_width_left=5
		sb.set_corner_radius_all(8)
		sb.content_margin_left=10;sb.content_margin_right=10
		interaction.add_theme_stylebox_override(kind,sb)
	for kind in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		interaction.add_theme_color_override(kind,Color(0.09,0.12,0.12) if active or kind=="font_pressed_color" else PAPER)
	interaction.focus_mode=Control.FOCUS_NONE

func refresh() -> void:
	if game==null or not is_instance_valid(game.player):return
	var p: RKPlayer=game.player
	visible=game.state not in ["arrival","departure"]
	var in_driver:bool=game.state=="driver"
	for node in [objective_tag,info,kill_label,health_tag,health_label,health,weapon,ammo,ammo_tag,trap,gold,notice,reticle_container]:
		node.visible=not in_driver
	objective_tag.text=RKRules.difficulties()[game.difficulty].name.to_upper()+"  /  "+RKRules.modes()[game.mode].to_upper()
	match game.mode:
		0:
			var t:=ceili(game.remaining_time)
			info.text="%02d:%02d" % [t/60,t%60]
			kill_label.text="%d BAJAS" % game.kills
		1:
			info.text="%d / %d" % [game.kills,RKRules.target(game.difficulty,game.mode)]
			kill_label.text="BAJAS"
		2:
			info.text=str(game.active_rats)
			kill_label.text="FALTAN"
	coins.text=RKRules.money(game.earned)
	if is_instance_valid(game.cleanup):
		var units:float=float(game.cleanup.load_units())*0.5
		cargo_label.text="BOLSAS %d/%d · %s/%s u.\nCAMIÓN %d/%d · ENTREGADOS %d" % [game.cleanup.hand.size(),game.cleanup.carry_limit,RKRules.money(units),RKRules.money(float(game.cleanup.capacity)*.5),game.vehicle.loaded_bags,game.vehicle.cargo_capacity,game.cleanup.delivered]
		if game.vehicle.free_bags()==0:cargo_label.add_theme_color_override("font_color",Color(1,.5,.24))
		else:cargo_label.add_theme_color_override("font_color",GOLD)
		var action: Dictionary=game.interaction_action()
		cargo_action.visible=not action.is_empty()
		cargo_action.text=("%s · " % ("Toca" if touch else interact_hint))+str(action.get("label",""))
		cargo_action.mouse_filter=Control.MOUSE_FILTER_STOP if touch else Control.MOUSE_FILTER_IGNORE
		cargo_action.disabled=action.get("kind","")=="blocked"
		var carrying: bool=game.state=="playing" and game.cleanup.carried!=0
		drop_action.visible=touch and carrying
		throw_action.visible=touch and carrying
		bag_hint.visible=not touch and carrying
		if is_instance_valid(interaction) and not action.is_empty():interaction.hide()
		var targeted: bool=not action.is_empty() or (is_instance_valid(interaction) and interaction.visible)
		reticle_container.get_node("AimReticle").add_theme_color_override("font_color",GOLD if targeted else Color(1,1,.94,.94))
		if game.cleanup_mode:
			objective_tag.text="RECOGIDA"
		if touch:
			attack.visible=game.state=="playing" and not game.cleanup_mode
			place.visible=attack.visible
			cycle.visible=attack.visible
			pause.visible=game.state in ["playing","driver"]
			crouch.visible=game.state=="playing"
			jump.visible=game.state=="playing"
	gold.text="BONO ×2  ·  %ds" % ceili(game.gold_time) if game.gold_time>0 else ""
	health.max_value=p.max_hp
	health.value=p.hp
	health_label.text="%d / %d" % [p.hp,p.max_hp]
	weapon.text="%s  ·  NIVEL %d" % [p.stats.name,Profile.weapons[p.weapon_id]]
	ammo.text="CUERPO A CUERPO" if p.stats.mag==0 else ("%d / %d" % [p.ammo,p.stats.mag])
	ammo_tag.text="RECARGA" if p.reloading>0 else ("GOLPE" if p.stats.mag==0 else "MUNICIÓN")
	if p.stats.mag==0:
		ammo.add_theme_font_size_override("font_size",roundi(16*scale_ui))
	else:
		ammo.add_theme_font_size_override("font_size",roundi(29*scale_ui))
	reload_progress=1.0-clampf(p.reloading/maxf(float(p.stats.reload),0.001),0.0,1.0) if p.reloading>0 else 0.0
	if touch and is_instance_valid(reload):
		reload.visible=p.stats.mag>0 and game.state=="playing" and not game.cleanup_mode
	if is_instance_valid(game.trap_kit):
		var picking: bool=game.trap_kit.focused_trap()!=null
		trap.text="Retirar trampa" if picking else game.trap_kit.summary()
		if is_instance_valid(place):
			place.caption="RETIRAR" if picking else "TRAMPA"
			place.text=place.caption
			place.tooltip_text=place.caption
			place.queue_redraw()
	notice.text=game.status_line if game.status_time>0 else ""
	queue_redraw()

func panel_poly(r: Rect2,accent: Color=GOLD) -> void:
	var p:=r.position
	var e:=r.end
	var cut:=8*scale_ui
	var shape:=PackedVector2Array([p+Vector2(cut,0),Vector2(e.x-cut,p.y),Vector2(e.x,p.y+cut),Vector2(e.x,e.y-cut),e-Vector2(cut,0),Vector2(p.x+cut,e.y),Vector2(p.x,e.y-cut),Vector2(p.x,p.y+cut)])
	draw_colored_polygon(shape,SLATE)
	shape.append(shape[0])
	draw_polyline(shape,EDGE,maxf(1,scale_ui),true)
	draw_line(p+Vector2(cut,0),p+Vector2(cut+44*scale_ui,0),accent,2*scale_ui,true)
	draw_line(Vector2(e.x-cut-16*scale_ui,e.y),Vector2(e.x-cut,e.y),accent,1.5*scale_ui,true)

func _draw() -> void:
	if objective_rect.size.x<=0:return
	if game.state=="driver":
		panel_poly(coins_rect)
		draw_texture_rect(RKCoin.texture(),Rect2(coins_rect.position+Vector2(8,27)*scale_ui,Vector2(35,35)*scale_ui),false)
		return
	panel_poly(objective_rect)
	panel_poly(coins_rect)
	panel_poly(health_rect,Color(0.40,0.77,0.64))
	panel_poly(weapon_rect)
	panel_poly(trap_rect,Color(0.74,0.60,0.31))
	var hc:=health_rect.position+Vector2(16,20)*scale_ui
	draw_line(hc-Vector2(7,0)*scale_ui,hc+Vector2(7,0)*scale_ui,Color(0.43,0.86,0.69),2.5*scale_ui,true)
	draw_line(hc-Vector2(0,7)*scale_ui,hc+Vector2(0,7)*scale_ui,Color(0.43,0.86,0.69),2.5*scale_ui,true)
	draw_texture_rect(RKCoin.texture(),Rect2(coins_rect.position+Vector2(8,27)*scale_ui,Vector2(35,35)*scale_ui),false)
	var tc:=trap_rect.position+Vector2(21,24)*scale_ui
	draw_polyline(PackedVector2Array([tc+Vector2(-10,-7)*scale_ui,tc+Vector2(10,-7)*scale_ui,tc+Vector2(13,6)*scale_ui,tc+Vector2(-13,6)*scale_ui,tc+Vector2(-10,-7)*scale_ui]),GOLD,1.7*scale_ui,true)
	draw_line(tc+Vector2(0,-10)*scale_ui,tc+Vector2(0,0)*scale_ui,GOLD,1.7*scale_ui,true)
	if gold!=null and not gold.text.is_empty():
		panel_poly(gold_rect,GOLD)
		draw_texture_rect(RKCoin.texture(),Rect2(gold_rect.position+Vector2(3,3)*scale_ui,Vector2(26,26)*scale_ui),false)
	if notice!=null and not notice.text.is_empty():
		panel_poly(notice_rect,GOLD)
		if notice.text.begins_with("+") or notice.text.contains("MONEDAS"):
			draw_texture_rect(RKCoin.texture(),Rect2(notice_rect.position+Vector2(7,4)*scale_ui,Vector2(29,29)*scale_ui),false)
	if reload_progress>0.0:
		var rr:=Rect2(weapon_rect.position+Vector2(13,73)*scale_ui,Vector2(220*reload_progress,3)*scale_ui)
		draw_rect(rr,GOLD)
	if touch and is_instance_valid(game.player):
		var player: RKPlayer=game.player
		var center:=Vector2(124*scale_ui,size.y-178*scale_ui)
		var active:=player.move_touch!=-1
		if active:center=player.move_origin
		var rad:=53*scale_ui
		draw_circle(center,rad,Color(0.05,0.07,0.08,0.33))
		draw_arc(center,rad,0,TAU,40,Color(0.90,0.91,0.83,.48 if not active else .90),1.6*scale_ui,true)
		draw_arc(center,rad-6*scale_ui,-2.5,-.64,20,GOLD,1.5*scale_ui,true)
		var knob:=center+player.touch_move*rad*.74
		draw_circle(knob,20*scale_ui,Color(0.85,0.87,0.82,.30 if not active else .58))
		draw_arc(knob,20*scale_ui,0,TAU,28,GOLD,1.7*scale_ui,true)
		if not active:
			draw_string(ui_font,center+Vector2(-48,rad/scale_ui+19)*scale_ui,"MOVER",HORIZONTAL_ALIGNMENT_CENTER,96*scale_ui,roundi(12*scale_ui),MUTED)

func _process(_delta: float) -> void:
	if not touch or not is_instance_valid(game.player):return
	attack.indicate(game.attack_touch!=-1)
	reload.indicate(reload in game.button_touches.values())
	place.indicate(place in game.button_touches.values())
	cycle.indicate(cycle in game.button_touches.values())
	crouch.indicate(game.player.crouch_requested or game.player.is_crouching())
	jump.indicate(jump in game.button_touches.values())
	var state: bool=is_instance_valid(interaction) and interaction in game.button_touches.values()
	if state!=pressed_interaction:
		pressed_interaction=state
		style_interaction(state)
	queue_redraw()
