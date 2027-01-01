class_name RKShopCatalog
extends Control

# One showroom world and one displayed in-game asset, not six simultaneous
# viewports. No changes to the combat model, prices, or profile transactions.
const GOLD:=Color(0.96,0.76,0.28)
const MUTED:=Color(0.68,0.76,0.76)
const INK:=Color(0.045,0.07,0.08,0.98)
const PANEL:=Color(0.075,0.105,0.115,0.98)
const BORDER:=Color(0.21,0.28,0.29)
const TEXT:=Color(0.94,0.96,0.93)
var game: Node
var entries: Array[Dictionary]=[]
var cards: Array[Button]=[]
var selected_index:=0
var selection_locked:=false
var robot_buy_frame:int=-1
var robot_buy_id:String=""
var scroll: ScrollContainer
var preview: SubViewport
var preview_container: SubViewportContainer
var scene: Node3D
var turntable: Node3D
var display_model: Node3D
var camera: Camera3D
var orbit_yaw:=0.0
var orbit_pitch:=0.16
var orbit_touch: int=-1
var orbit_mouse:=false
var orbit_stick:=Vector2.ZERO
var stick_device: int=-1
var title: Label
var code: Label
var description: Label
var ownership: Label
var price_label: Label
var stats: Label
var balance: Label
var notice: Label
var price_coin: TextureRect
var notice_coin: TextureRect
var action: Button
var upgrade_action: Button
var displayed_level: int=1
var back_button: Button
var armory_button: Button
var equipment_button: Button
var list: VBoxContainer

func open(owner: Node, previous_id: String = "") -> void:
	game=owner
	# Use the real screen wallet so purchase feedback cannot leave a stale
	# duplicate balance in the header.
	for candidate in get_parent().find_children("*","Label",true,false):
		if candidate.text.ends_with(" MONEDAS"):
			balance=candidate
			break
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left=24;offset_top=102;offset_right=-24;offset_bottom=-16
	for id in RKRules.weapon_order():
		entries.append({"id":id,"kind":"weapon"})
	for id in RKRules.suit_order():
		entries.append({"id":id,"kind":"suit"})
	for id in RKRules.trap_order():
		entries.append({"id":id,"kind":"trap"})
	entries.append({"id":"slot","kind":"slot"})
	for role in RKRules.helper_roles():
		for slot in RKRules.HELPER_SLOT_COUNT:
			var id:String=role if slot==0 else role+"_slot"+str(slot+1)
			entries.append({"id":id,"kind":"robot","role":role,"slot":slot})
	for i in entries.size():
		if entries[i].id==previous_id:
			selected_index=i
	_build()
	Input.joy_connection_changed.connect(func(device: int, connected: bool):
		if not connected and device==stick_device: orbit_stick=Vector2.ZERO)
	# Selection by focus is immediate; click/touch and accept select as well.
	_select(selected_index)
	cards[selected_index].grab_focus()

func box(parent: Node, color: Color=PANEL, edge: Color=BORDER, pad: int=12) -> PanelContainer:
	var p:=PanelContainer.new()
	var sb:=StyleBoxFlat.new()
	sb.bg_color=color;sb.border_color=edge;sb.set_border_width_all(1);sb.set_corner_radius_all(8)
	sb.content_margin_left=pad;sb.content_margin_right=pad;sb.content_margin_top=pad;sb.content_margin_bottom=pad
	p.add_theme_stylebox_override("panel",sb)
	parent.add_child(p)
	return p

func column(parent: Node, sep: int=8) -> VBoxContainer:
	var v:=VBoxContainer.new()
	v.add_theme_constant_override("separation",sep)
	parent.add_child(v)
	return v

func row(parent: Node, sep: int=10) -> HBoxContainer:
	var h:=HBoxContainer.new()
	h.add_theme_constant_override("separation",sep)
	parent.add_child(h)
	return h

func text(parent: Node, value: String, font: int=19, color: Color=TEXT) -> Label:
	var l:=Label.new()
	l.text=value
	l.add_theme_font_size_override("font_size",font)
	l.add_theme_color_override("font_color",color)
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func btn(parent: Node, label: String, callback: Callable, accent: bool=false) -> Button:
	var b: Button=game.button(parent,label,callback,accent)
	b.custom_minimum_size.y=48
	return b

func _build() -> void:
	var base:=box(self,INK,BORDER,14)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var body:=column(base,12)
	var top:=row(body)
	var intro:=column(top,0)
	intro.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	text(intro,"RK / SUMINISTROS",14,GOLD)
	text(intro,"CATÁLOGO 3D",30)
	var items_label:=text(top,"%d ARTÍCULOS" % entries.size(),17,MUTED)
	items_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if balance==null:
		balance=text(top,"",20,GOLD)
		RKCoin.wrap(balance,28)
		balance.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	back_button=btn(top,"VOLVER",func(): game.show_lobby())
	back_button.custom_minimum_size.x=132
	var content:=row(body,12)
	content.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var left:=box(content)
	left.custom_minimum_size.x=286
	var left_col:=column(left,6)
	text(left_col,"EQUIPO DISPONIBLE",15,MUTED)
	scroll=ScrollContainer.new()
	scroll.name="CatalogScroll"
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	left_col.add_child(scroll)
	list=column(scroll,7)
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for i in entries.size():
		if i==0 or i==RKRules.weapon_order().size():
			text(list,"01   ARMAS" if i==0 else "02   TRAJES",13,GOLD)
		elif i==RKRules.weapon_order().size()+RKRules.suit_order().size():
			text(list,"03   TRAMPAS",13,GOLD)
		elif entries[i].kind=="robot" and (entries[i-1].kind!="robot" or entries[i-1].get("role","")!=entries[i].role):
			var names:Dictionary={"collector":"04   RECOLECTORES","assistant":"05   TRANSPORTE","combat_assistant":"06   COMBATE"}
			text(list,names[entries[i].role],13,GOLD)
		var item:=entries[i]
		var b:=btn(list,"",func(): _select(i))
		b.name="Catalog_"+item.id
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y=77
		b.add_theme_font_size_override("font_size",17)
		b.focus_entered.connect(func(): _select(i))
		cards.append(b)
	armory_button=btn(list,"ABRIR ARMERÍA",func(): game.show_armory())
	armory_button.custom_minimum_size.y=50
	equipment_button=btn(list,"MEJORAS DE EQUIPO",func(): game.show_equipment_upgrades())
	var center:=box(content,Color(0.025,0.041,0.05),BORDER,10)
	center.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	center.custom_minimum_size.x=312
	var showroom:=column(center,8)
	var strip:=row(showroom)
	text(strip,"VISTA 3D / INSPECCIÓN",14,MUTED)
	var spacer:=Control.new()
	spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	strip.add_child(spacer)
	text(strip,"RK",19,GOLD)
	preview_container=SubViewportContainer.new()
	preview_container.name="Showroom"
	preview_container.stretch=true
	preview_container.stretch_shrink=2 if Profile.quality==0 else 1
	preview_container.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	preview_container.size_flags_vertical=Control.SIZE_EXPAND_FILL
	preview_container.custom_minimum_size=Vector2(280,220)
	preview_container.mouse_filter=Control.MOUSE_FILTER_IGNORE
	showroom.add_child(preview_container)
	preview=SubViewport.new()
	preview.name="ProductViewport"
	preview.own_world_3d=true
	preview.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	preview.msaa_3d=Viewport.MSAA_DISABLED
	preview.gui_disable_input=true
	preview_container.add_child(preview)
	_build_world()
	var hint:=text(showroom,"ARRASTRA EL MODELO PARA GIRAR  /  STICK DERECHO EN MANDO",13,MUTED)
	hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

	var right:=box(content,Color(0.08,0.12,0.13),BORDER,14)
	right.custom_minimum_size.x=302
	var details_shell:=column(right,10)
	var details_scroll:=ScrollContainer.new()
	details_scroll.name="ProductDetailsScroll"
	details_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	details_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	details_scroll.mouse_filter=Control.MOUSE_FILTER_PASS
	details_shell.add_child(details_scroll)
	var detail:=column(details_scroll,8)
	detail.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	code=text(detail,"",14,GOLD)
	title=text(detail,"",28)
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	ownership=text(detail,"",16,GOLD)
	description=text(detail,"",16,MUTED)
	description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var divider:=HSeparator.new()
	detail.add_child(divider)
	text(detail,"DATOS EN EL JUEGO",13,MUTED)
	stats=text(detail,"",19)
	stats.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	notice=text(detail,"",14,MUTED)
	notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	notice_coin=RKCoin.wrap(notice,20)
	price_label=text(details_shell,"",22,GOLD)
	price_coin=RKCoin.wrap(price_label,28)
	action=btn(details_shell,"COMPRAR",_buy_or_equip,true)
	upgrade_action=btn(details_shell,"MEJORAR",_upgrade_weapon,true)
	upgrade_action.name="UpgradeWeapon"
	upgrade_action.add_theme_font_size_override("font_size",17)
	# Focus neighbors are explicit: D-pad never falls into the 3D viewport.
	for i in cards.size():
		var b:=cards[i]
		b.focus_neighbor_top=b.get_path_to(back_button if i==0 else cards[i-1])
		b.focus_neighbor_bottom=b.get_path_to(armory_button if i==cards.size()-1 else cards[i+1])
		b.focus_neighbor_left=b.get_path_to(b)
		b.focus_neighbor_right=b.get_path_to(action)
	armory_button.focus_neighbor_top=armory_button.get_path_to(cards.back())
	armory_button.focus_neighbor_bottom=armory_button.get_path_to(equipment_button)
	equipment_button.focus_neighbor_top=equipment_button.get_path_to(armory_button)
	equipment_button.focus_neighbor_bottom=equipment_button.get_path_to(back_button)
	equipment_button.focus_neighbor_right=equipment_button.get_path_to(action)
	armory_button.focus_neighbor_right=armory_button.get_path_to(action)
	back_button.focus_neighbor_bottom=back_button.get_path_to(cards[0])
	back_button.focus_neighbor_top=back_button.get_path_to(equipment_button)
	back_button.focus_neighbor_left=back_button.get_path_to(cards[0])
	action.focus_neighbor_right=action.get_path_to(action)
	upgrade_action.focus_neighbor_right=upgrade_action.get_path_to(upgrade_action)

func _build_world() -> void:
	scene=Node3D.new()
	scene.name="ShowroomWorld"
	preview.add_child(scene)
	var env_node:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color(0.045,0.071,0.083)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color(0.65,0.75,0.79)
	env.ambient_light_energy=0.77
	env_node.environment=env
	scene.add_child(env_node)
	var key:=DirectionalLight3D.new()
	key.rotation_degrees=Vector3(-35,-40,0)
	key.light_color=Color(1.0,0.95,0.83)
	key.light_energy=1.55
	scene.add_child(key)
	var rim:=DirectionalLight3D.new()
	rim.rotation_degrees=Vector3(-28,137,0)
	rim.light_color=Color(0.44,0.84,1.0)
	rim.light_energy=1.3
	scene.add_child(rim)
	# Neutral product pedestal with thin gold rim and soft stage ring.
	RKVisuals.shape(scene,"cylinder",Vector3(0,-1.36,0),Vector3(2.78,0.12,2.78),Color(0.09,0.14,0.16))
	RKVisuals.shape(scene,"cylinder",Vector3(0,-1.29,0),Vector3(2.69,0.025,2.69),Color(0.76,0.59,0.24),Vector3.ZERO,0.18)
	RKVisuals.shape(scene,"cylinder",Vector3(0,-1.265,0),Vector3(2.61,0.028,2.61),Color(0.13,0.18,0.19))
	turntable=Node3D.new()
	turntable.name="Turntable"
	scene.add_child(turntable)
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=3.25
	camera.position=Vector3(0,0.8,6.0)
	scene.add_child(camera)
	camera.look_at(Vector3(0,-0.18,0))
	camera.current=true

func _slots() -> int:
	return int(Profile.equipment_value("trap_slots"))

func _slot_limit() -> int:
	return int(RKRules.equipment_upgrades().trap_slots.values.back())

func _slot_price() -> int:
	var costs: Array=RKRules.equipment_upgrades().trap_slots.costs
	var level:int =Profile.equipment_level("trap_slots")
	return costs[level-1] if level<=costs.size() else 0

func _robot_price(item:Dictionary)->int:
	return Profile.helper_upgrade_price(str(item.role),int(item.slot))

func _lock(item: Dictionary) -> String:
	if item.kind=="robot":return Profile.helper_lock(str(item.role),int(item.slot)) if _robot_price(item)>0 else ""
	if item.kind in ["weapon","suit"]:
		return RKRules.locked_by(_entry_data(item),Profile.total_kills,Profile.unlocked_difficulty())
	return ""

func _entry_data(item: Dictionary) -> Dictionary:
	if item.kind=="robot":
		var role:String=item.role
		var number:=int(item.slot)+1
		var suffix:=" #%d" % number
		if role=="combat_assistant":return {"name":"Robot de combate RK-T"+suffix,"price":_robot_price(item),"description":"Ayudante ficticio individual: pulsa energía contra roedores activos. No recoge ni entrega bolsas."}
		return {"name":("Robot recolector RK-C" if role=="collector" else "Robot logístico RK-L")+suffix,"price":_robot_price(item),"description":"Recoge los roedores ya abatidos, llena bolsas y las deja en el suelo. No genera monedas sin entrega." if role=="collector" else "Recoge bolsas del suelo y las transporta a la camioneta. No recoge roedores."}
	if item.kind=="slot":
		return {"name":"Trampa adicional","price":_slot_price(),"description":"Lleva una trampa más a la casa, del tipo que quieras. Cada una cuesta igual o más que la anterior."}
	if item.kind=="trap":
		return RKRules.traps()[item.id]
	return RKRules.weapons()[item.id] if item.kind=="weapon" else RKRules.suits()[item.id]

func _owned(item: Dictionary) -> bool:
	if item.kind=="robot":return Profile.helper_level(str(item.role),int(item.slot))>=3
	if item.kind=="slot":
		return _slots()>=_slot_limit()
	if item.kind=="trap":
		return item.id in Profile.traps
	return Profile.weapons.has(item.id) if item.kind=="weapon" else item.id in Profile.suits

func _equipped(item: Dictionary) -> bool:
	if item.kind=="robot":return false
	if item.kind=="slot":
		return false
	if item.kind=="trap":
		return Profile.equipped_trap==item.id
	return (Profile.equipped_weapon if item.kind=="weapon" else Profile.equipped_suit)==item.id

func _select(index: int) -> void:
	if index<0 or index>=entries.size():
		return
	var changed:=index!=selected_index or not is_instance_valid(display_model)
	selected_index=index
	if changed:
		# Flat traps need a higher starting view than weapons and suits.
		orbit_yaw=0.0;orbit_pitch=0.42 if entries[index].kind=="robot" else (0.50 if entries[index].kind in ["trap","slot"] else 0.16)
		_show_model(entries[index])
		notice.text=""
	_refresh()

func _show_model(item: Dictionary) -> void:
	if is_instance_valid(display_model):
		turntable.remove_child(display_model)
		display_model.queue_free()
	display_model=Node3D.new()
	display_model.name="Model_"+item.id
	turntable.add_child(display_model)
	var product: Node3D
	if item.kind=="weapon":
		product=RKVisuals.weapon(display_model,item.id)
		product.rotation.y=PI/2
	elif item.kind=="robot":
		product=Node3D.new()
		display_model.add_child(product)
		var art=preload("res://scripts/robot_art.gd")
		if item.role=="collector":art.collector(product)
		elif item.role=="combat_assistant":art.combat(product,mini(Profile.helper_level(str(item.role),int(item.slot))+1,3))
		else:art.logistics(product)
		product.rotation.y=PI*.78
	elif item.kind in ["trap","slot"]:
		product=RKVisuals.trap_model("snap" if item.kind=="slot" else item.id)
		display_model.add_child(product)
		product.rotation.y=PI*0.8
		var arcs:=product.find_child("Arcs",true,false) as Node3D
		if arcs!=null:
			arcs.free()
	else:
		var packed:=RKVisuals.character_scene("res://assets/characters/exterminator.glb")
		if packed==null:
			return
		product=packed.instantiate() as Node3D
		display_model.add_child(product)
		RKVisuals.apply_suit_color(product,item.id)
		product.rotation.y=PI
	# Frame from the true mesh bounds; no invented image, no clipping.
	var inverse:=display_model.global_transform.affine_inverse()
	var bounds:=AABB()
	var found:=false
	for mesh: MeshInstance3D in product.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh==null:
			continue
		var a: AABB=(inverse*mesh.global_transform)*mesh.get_aabb()
		bounds=a if not found else bounds.merge(a)
		found=true
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if found:
		var size:=maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z))
		var factor:=2.62/maxf(size,0.001)
		var center:=bounds.get_center()
		product.scale*=factor
		product.position-=center*factor
		# Suit feet sit on the display; weapons hover at center as a holographic display.
		display_model.position.y=0.0 if item.kind=="suit" else 0.16
	_apply_orbit()

func _refresh() -> void:
	for i in entries.size():
		var x:=entries[i];var data:=_entry_data(x)
		var indicator: String="EQUIPADO" if _equipped(x) else ("EN INVENTARIO" if _owned(x) else "%d MONEDAS" % data.price)
		RKCoin.mark_button(cards[i],not _owned(x))
		if not _owned(x) and not _lock(x).is_empty():
			indicator="BLOQUEADO · %d" % data.price
		if x.kind=="slot":
			indicator="MÁXIMO" if _owned(x) else "%d MONEDAS · LLEVAS %d" % [data.price,_slots()]
		elif x.kind=="robot":
			indicator="MÁXIMO" if _owned(x) else ("%d MONEDAS · NIVEL %d/3" % [data.price,Profile.helper_level(str(x.role),int(x.slot))] if _lock(x).is_empty() else "BLOQUEADO · %d MONEDAS" % data.price)
		cards[i].text="%s\n%s%s" % [data.name,(">  " if i==selected_index else ""),indicator]
		var frame:=StyleBoxFlat.new()
		frame.bg_color=Color(0.19,0.22,0.17) if i==selected_index else Color(0.095,0.145,0.15)
		frame.border_color=GOLD if i==selected_index else BORDER
		frame.set_border_width_all(2 if i==selected_index else 1)
		frame.set_corner_radius_all(6)
		frame.content_margin_left=10
		cards[i].add_theme_stylebox_override("normal",frame)
	var item:=entries[selected_index];var item_data:=_entry_data(item)
	var owned:=_owned(item);var equipped:=_equipped(item)
	balance.text="%s MONEDAS" % RKRules.money(Profile.coins)
	code.text=("%02d / " % (selected_index+1))+("ARMA RK" if item.kind=="weapon" else ("TRAMPA RK" if item.kind in ["trap","slot"] else ("SERVICIO RK" if item.kind=="robot" else "VESTUARIO RK")))
	title.text=item_data.name
	ownership.text="EQUIPADO" if equipped else ("EN INVENTARIO" if owned else "DISPONIBLE")
	if item.kind=="weapon":
		var level: int=Profile.weapons.get(item.id,1)
		displayed_level=level
		var w:Dictionary =Profile.effective_weapon_stats(item.id,level)
		# Display only abstract in-game statistics, not real firearm specifications.
		description.text="Equipo ficticio de exterminio. "+str(w.description)
		stats.text="NIVEL    %d / %d\nDAÑO    %d\nCADENCIA    %.2fs\n%s" % [level,RKRules.MAX_WEAPON_LEVEL,w.damage,w.cooldown,RKMastery.field_text(Profile.field_mask(item.id))]
	elif item.kind=="trap":
		description.text=item_data.description
		stats.text="LLEVAS    %d TRAMPAS" % _slots()
		if item.id in RKVisuals.virtual_trap_ids():
			var style: String="PULSO" if item.id=="arcade_bomb" else ("ESTADO" if item.id=="toxic_bait" else "ÁREA")
			stats.text+="\nEFECTO     %s" % style
	elif item.kind=="slot":
		description.text=item_data.description
		stats.text="LLEVAS    %d\nLÍMITE    %d" % [_slots(),_slot_limit()]
	elif item.kind=="robot":
		description.text=item_data.description
		var tier:int =Profile.helper_level(str(item.role),int(item.slot))
		var display_tier:=mini(tier+1,3)
		var worker:Dictionary=RKRules.collectors()[display_tier] if item.role=="collector" else (RKRules.combat_assistants()[display_tier] if item.role=="combat_assistant" else RKRules.assistants()[display_tier])
		stats.text="EVOLUCIÓN    %d / 3\n%s    %s\nVELOCIDAD    %.2f m/s" % [tier,"ACTUAL" if tier==3 else "SIGUIENTE",worker.name,worker.speed]
		if item.role=="collector":
			stats.text+="\nRECOGIDA    %.2f s\nBOLSAS    AL SUELO" % worker.delay
		elif item.role=="combat_assistant":
			stats.text+="\nDAÑO    %d\nINTERVALO    %.2f s" % [worker.damage,worker.interval]
		else:
			stats.text+="\nCARGA    %d bolsas" % worker.bags
			if tier<3:stats.text+="\nVISTA    ROBOT FINAL"
	else:
		description.text="Traje de protección del exterminador."
		stats.text="SALUD MÁXIMA    %d\nPROTECCIÓN    %s" % [Profile.effective_health(item.id),item_data.name.replace("Traje ","").to_upper()]
	price_label.text="ADQUIRIDO" if owned else "%d MONEDAS" % item_data.price
	price_coin.visible=not owned
	RKCoin.mark_button(action,not owned)
	action.text="EQUIPADO" if equipped else ("EQUIPAR" if owned else "COMPRAR · %d" % item_data.price)
	action.disabled=equipped or (not owned and Profile.coins<item_data.price) or Profile.write_blocked
	if item.kind=="slot":
		ownership.text="LÍMITE ALCANZADO" if owned else "DISPONIBLE"
		price_label.text="MÁXIMO" if owned else "%d MONEDAS" % item_data.price
		action.text="MÁXIMO" if owned else "COMPRAR · %d" % item_data.price
		action.disabled=owned or Profile.coins<item_data.price or Profile.write_blocked
	if item.kind=="robot":
		var tier:int =Profile.helper_level(str(item.role),int(item.slot))
		ownership.text="AYUDANTE #%d · EVOLUCIÓN %d / 3" % [int(item.slot)+1,tier] if tier>0 else "AYUDANTE #%d · SIN ADQUIRIR" % (int(item.slot)+1)
		price_label.text="MÁXIMO" if owned else "%d MONEDAS" % item_data.price
		action.text="MÁXIMO" if owned else ("%s · %d" % [("ADQUIRIR" if item.role=="collector" else "CONTRATAR") if tier==0 else "EVOLUCIONAR",item_data.price])
		action.disabled=owned or Profile.coins<item_data.price or Profile.write_blocked
	var lock:=_lock(item)
	if not owned and not lock.is_empty():
		ownership.text="BLOQUEADO"
		action.text="BLOQUEADO · %d" % item_data.price if item.kind=="robot" else "BLOQUEADO"
		action.disabled=true
	upgrade_action.visible=item.kind=="weapon" and owned
	var upgrade_cost:=0
	if upgrade_action.visible:
		upgrade_cost=RKRules.upgrade_price(item.id,displayed_level)
		var maxed:=displayed_level>=RKRules.MAX_WEAPON_LEVEL
		upgrade_action.text="NIVEL MÁXIMO" if maxed else "MEJORAR · %d" % upgrade_cost
		RKCoin.mark_button(upgrade_action,not maxed)
		upgrade_action.disabled=maxed or Profile.coins<upgrade_cost or Profile.write_blocked
	else:
		upgrade_action.disabled=true
	if Profile.write_blocked:
		notice.text="Guardado local no disponible."
	elif not owned and not lock.is_empty():
		notice.text=lock
	elif not owned and Profile.coins<item_data.price:
		notice.text="Te faltan %s monedas." % RKRules.money(item_data.price-Profile.coins)
	elif upgrade_action.visible and displayed_level<RKRules.MAX_WEAPON_LEVEL and Profile.coins<upgrade_cost:
		notice.text="Te faltan %s monedas para mejorar." % RKRules.money(upgrade_cost-Profile.coins)
	elif not Profile.save_error.is_empty():
		notice.text=Profile.save_error
	else:
		notice.text=""
	notice_coin.visible=notice.text.begins_with("Te faltan ")
	var destination: Button=action if not action.disabled else (upgrade_action if not upgrade_action.disabled else back_button)
	for b in cards:
		b.focus_neighbor_right=b.get_path_to(destination)
	armory_button.focus_neighbor_right=armory_button.get_path_to(destination)
	action.focus_neighbor_left=action.get_path_to(cards[selected_index])
	action.focus_neighbor_top=action.get_path_to(back_button)
	action.focus_neighbor_bottom=action.get_path_to(upgrade_action if not upgrade_action.disabled else action)
	upgrade_action.focus_neighbor_left=upgrade_action.get_path_to(cards[selected_index])
	upgrade_action.focus_neighbor_top=upgrade_action.get_path_to(action if not action.disabled else back_button)
	upgrade_action.focus_neighbor_bottom=upgrade_action.get_path_to(upgrade_action)

func _buy_or_equip() -> void:
	if selection_locked or action.disabled:
		return
	selection_locked=true
	var item:=entries[selected_index]
	var result:=false
	if item.kind=="slot":
		result=Profile.upgrade_equipment("trap_slots",Profile.equipment_level("trap_slots"))
	elif item.kind=="robot":
		# A queued duplicate press from the same UI frame must not buy the next tier.
		var frame:=Engine.get_process_frames()
		if robot_buy_frame==frame and robot_buy_id==item.id:
			selection_locked=false
			return
		robot_buy_frame=frame;robot_buy_id=item.id
		result=Profile.upgrade_helper(str(item.role),int(item.slot),Profile.helper_level(str(item.role),int(item.slot)))
	elif item.kind=="trap":
		result=Profile.equip_trap(item.id) if _owned(item) else Profile.buy_trap(item.id)
	elif item.kind=="weapon":
		result=Profile.equip_weapon(item.id) if _owned(item) else Profile.buy_weapon(item.id)
	else:
		result=Profile.equip_suit(item.id) if _owned(item) else Profile.buy_suit(item.id)
	if result:
		game.refresh_avatar()
		if item.kind=="robot" and item.role=="combat_assistant":_show_model(item)
	_refresh()
	if result:
		notice.text="Equipo listo. Guardado en tu perfil."
	if action.disabled:
		cards[selected_index].grab_focus()
	selection_locked=false

func _upgrade_weapon() -> void:
	if selection_locked or upgrade_action.disabled or not upgrade_action.visible:
		return
	var item:=entries[selected_index]
	if item.kind!="weapon" or not _owned(item):
		return
	selection_locked=true
	var old_level:=displayed_level
	var improved: bool=Profile.upgrade_weapon(item.id,old_level)
	_refresh()
	if improved:
		notice.text="Mejorado al nivel %d. Guardado en tu perfil." % displayed_level
	# A second intentional press can buy the next level, at its new exact
	# price. Focus moves away on max level or insufficient balance.
	if upgrade_action.disabled:
		cards[selected_index].grab_focus()
	selection_locked=false

func _apply_orbit() -> void:
	if not is_instance_valid(turntable) or not is_instance_valid(camera):
		return
	turntable.rotation.y=orbit_yaw
	var target:=Vector3(0,-0.15,0)
	camera.position=target+Vector3(0,sin(orbit_pitch)*6.0,cos(orbit_pitch)*6.0)
	camera.look_at(target)

func _orbit_delta(relative: Vector2) -> void:
	var dimensions:=preview_container.size
	orbit_yaw=wrapf(orbit_yaw-relative.x/maxf(dimensions.x,1.0)*TAU, -PI, PI)
	orbit_pitch=clampf(orbit_pitch+relative.y/maxf(dimensions.y,1.0)*1.7,-0.16,0.56)
	_apply_orbit()

func _clear_orbit_input() -> void:
	orbit_touch=-1
	orbit_mouse=false
	orbit_stick=Vector2.ZERO
	stick_device=-1

func _input(event: InputEvent) -> void:
	if not is_instance_valid(preview_container) or not is_visible_in_tree():
		return
	var handled:=false
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled and orbit_touch==-1 and preview_container.get_global_rect().has_point(event.position):
			orbit_touch=event.index
			handled=true
		elif event.index==orbit_touch and (not event.pressed or event.canceled):
			orbit_touch=-1
			handled=true
	elif event is InputEventScreenDrag and event.index==orbit_touch:
		_orbit_delta(event.relative)
		handled=true
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		var inside:=preview_container.get_global_rect().has_point(event.position)
		if event.device==InputEvent.DEVICE_ID_EMULATION:
			# Touch has its own index/drag path. Never turn twice from mouse emulation.
			handled=inside or orbit_touch!=-1
		elif event.pressed and inside and orbit_touch==-1:
			orbit_mouse=true
			handled=true
		elif not event.pressed and orbit_mouse:
			orbit_mouse=false
			handled=true
	elif event is InputEventMouseMotion:
		if event.device==InputEvent.DEVICE_ID_EMULATION:
			handled=orbit_touch!=-1 or preview_container.get_global_rect().has_point(event.position)
		elif orbit_mouse:
			_orbit_delta(event.relative)
			handled=true
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y]:
		var value: float=event.axis_value if absf(event.axis_value)>=0.21 else 0.0
		stick_device=event.device
		if event.axis==JOY_AXIS_RIGHT_X:
			orbit_stick.x=value
		else:
			orbit_stick.y=value
		handled=true
	if handled:
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_EXIT_TREE]:
		_clear_orbit_input()

func _process(delta: float) -> void:
	if not is_instance_valid(turntable) or not is_visible_in_tree():
		return
	if orbit_touch!=-1 or orbit_mouse:
		return
	if orbit_stick.length_squared()>0.0:
		orbit_yaw=wrapf(orbit_yaw-orbit_stick.x*delta*2.4,-PI,PI)
		orbit_pitch=clampf(orbit_pitch+orbit_stick.y*delta*1.2,-0.16,0.56)
		_apply_orbit()
