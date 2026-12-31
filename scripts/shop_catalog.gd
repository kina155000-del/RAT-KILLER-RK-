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
var scroll: ScrollContainer
var preview: SubViewport
var preview_container: SubViewportContainer
var scene: Node3D
var turntable: Node3D
var display_model: Node3D
var camera: Camera3D
var rotation_base:=0.0
var rotation_time:=0.0
var rotating:=true
var title: Label
var code: Label
var description: Label
var ownership: Label
var price_label: Label
var stats: Label
var balance: Label
var notice: Label
var action: Button
var rotate_left: Button
var rotate_right: Button
var toggle_spin: Button
var back_button: Button
var armory_button: Button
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
	for id in RKRules.WEAPON_ORDER:
		entries.append({"id":id,"kind":"weapon"})
	for id in RKRules.SUIT_ORDER:
		entries.append({"id":id,"kind":"suit"})
	for i in entries.size():
		if entries[i].id==previous_id:
			selected_index=i
	_build()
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
		if i==0 or i==RKRules.WEAPON_ORDER.size():
			text(list,"01   ARMAS" if i==0 else "02   TRAJES",13,GOLD)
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
	var buttons:=row(showroom,6)
	rotate_left=btn(buttons,"GIRAR IZQ.",func(): _turn(-PI/4))
	toggle_spin=btn(buttons,"PAUSAR GIRO",func(): rotating=not rotating; toggle_spin.text="PAUSAR GIRO" if rotating else "GIRAR AUTO")
	rotate_right=btn(buttons,"GIRAR DER.",func(): _turn(PI/4))
	for b in [rotate_left,toggle_spin,rotate_right]:
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size",14)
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
	price_label=text(details_shell,"",22,GOLD)
	action=btn(details_shell,"COMPRAR",_buy_or_equip,true)
	# Focus neighbors are explicit: D-pad never falls into the 3D viewport.
	for i in cards.size():
		var b:=cards[i]
		b.focus_neighbor_top=b.get_path_to(back_button if i==0 else cards[i-1])
		b.focus_neighbor_bottom=b.get_path_to(armory_button if i==cards.size()-1 else cards[i+1])
		b.focus_neighbor_left=b.get_path_to(b)
		b.focus_neighbor_right=b.get_path_to(rotate_left)
	armory_button.focus_neighbor_top=armory_button.get_path_to(cards.back())
	armory_button.focus_neighbor_bottom=armory_button.get_path_to(back_button)
	armory_button.focus_neighbor_right=armory_button.get_path_to(rotate_left)
	back_button.focus_neighbor_bottom=back_button.get_path_to(cards[0])
	back_button.focus_neighbor_top=back_button.get_path_to(armory_button)
	back_button.focus_neighbor_left=back_button.get_path_to(cards[0])
	rotate_left.focus_neighbor_right=rotate_left.get_path_to(toggle_spin)
	toggle_spin.focus_neighbor_left=toggle_spin.get_path_to(rotate_left)
	toggle_spin.focus_neighbor_right=toggle_spin.get_path_to(rotate_right)
	rotate_right.focus_neighbor_left=rotate_right.get_path_to(toggle_spin)
	action.focus_neighbor_top=action.get_path_to(back_button)
	action.focus_neighbor_bottom=action.get_path_to(rotate_right)
	action.focus_neighbor_right=action.get_path_to(action)
	rotate_right.focus_neighbor_top=rotate_right.get_path_to(back_button)
	rotate_left.focus_neighbor_top=rotate_left.get_path_to(back_button)
	toggle_spin.focus_neighbor_top=toggle_spin.get_path_to(back_button)
	for b in [rotate_left,toggle_spin,rotate_right]:
		b.focus_neighbor_bottom=b.get_path_to(b)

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

func _entry_data(item: Dictionary) -> Dictionary:
	return RKRules.WEAPONS[item.id] if item.kind=="weapon" else RKRules.SUITS[item.id]

func _owned(item: Dictionary) -> bool:
	return Profile.weapons.has(item.id) if item.kind=="weapon" else item.id in Profile.suits

func _equipped(item: Dictionary) -> bool:
	return (Profile.equipped_weapon if item.kind=="weapon" else Profile.equipped_suit)==item.id

func _select(index: int) -> void:
	if index<0 or index>=entries.size():
		return
	var changed:=index!=selected_index or not is_instance_valid(display_model)
	selected_index=index
	if changed:
		rotation_base=0.0;rotation_time=0.0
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
	turntable.rotation.y=rotation_base

func _refresh() -> void:
	for i in entries.size():
		var x:=entries[i];var data:=_entry_data(x)
		var indicator: String="EQUIPADO" if _equipped(x) else ("EN INVENTARIO" if _owned(x) else "%d MONEDAS" % data.price)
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
	balance.text="%d MONEDAS" % Profile.coins
	code.text=("%02d / " % (selected_index+1))+("ARMA RK" if item.kind=="weapon" else "VESTUARIO RK")
	title.text=item_data.name
	ownership.text="EQUIPADO" if equipped else ("EN INVENTARIO" if owned else "DISPONIBLE")
	if item.kind=="weapon":
		var level: int=Profile.weapons.get(item.id,1)
		var w:=RKRules.weapon_stats(item.id,level)
		# Display only abstract in-game statistics, not real firearm specifications.
		description.text="Equipo ficticio de exterminio. "+("Ataque de proximidad." if w.type=="melee" else ("Ataque de dispersión." if w.type=="spread" else "Ataque a distancia."))
		stats.text="NIVEL    %d / %d\nDAÑO    %d\nCADENCIA    %.2fs" % [level,RKRules.MAX_WEAPON_LEVEL,w.damage,w.cooldown]
	else:
		description.text="Traje de protección del exterminador."
		stats.text="SALUD MÁXIMA    %d\nPROTECCIÓN    %s" % [item_data.health,item_data.name.replace("Traje ","").to_upper()]
	price_label.text="ADQUIRIDO" if owned else "%d MONEDAS" % item_data.price
	action.text="EQUIPADO" if equipped else ("EQUIPAR" if owned else "COMPRAR · %d" % item_data.price)
	action.disabled=equipped or (not owned and Profile.coins<item_data.price) or Profile.write_blocked
	if Profile.write_blocked:
		notice.text="Guardado local no disponible."
	elif not owned and Profile.coins<item_data.price:
		notice.text="Te faltan %d monedas." % (item_data.price-Profile.coins)
	elif not Profile.save_error.is_empty():
		notice.text=Profile.save_error
	else:
		notice.text=""
	rotate_left.focus_neighbor_left=rotate_left.get_path_to(cards[selected_index])
	action.focus_neighbor_left=action.get_path_to(rotate_right)
	rotate_right.focus_neighbor_right=rotate_right.get_path_to(back_button if action.disabled else action)

func _buy_or_equip() -> void:
	if selection_locked or action.disabled:
		return
	selection_locked=true
	var item:=entries[selected_index]
	var result:=false
	if item.kind=="weapon":
		result=Profile.equip_weapon(item.id) if _owned(item) else Profile.buy_weapon(item.id)
	else:
		result=Profile.equip_suit(item.id) if _owned(item) else Profile.buy_suit(item.id)
	if result:
		game.refresh_avatar()
	_refresh()
	if result:
		notice.text="Equipo listo. Guardado en tu perfil."
	if action.disabled:
		cards[selected_index].grab_focus()
	selection_locked=false

func _turn(amount: float) -> void:
	rotating=false
	rotation_base=turntable.rotation.y+amount
	rotation_time=0.0
	toggle_spin.text="GIRAR AUTO"

func _process(delta: float) -> void:
	if not is_instance_valid(turntable) or not is_visible_in_tree():
		return
	if rotating:
		rotation_time+=delta*0.55
	turntable.rotation.y=lerp_angle(turntable.rotation.y,rotation_base+rotation_time,minf(1.0,delta*10))
