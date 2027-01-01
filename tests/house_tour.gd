extends Node
## Real Godot cinematic map tour. No fabricated gameplay frames or user inputs.
## Godot Movie Writer: --fixed-fps 30 --write-movie tour.avi
var game: Node
var stage: RKHouse
var p: RKPlayer
var cam: Camera3D
var title: Label
var detail: Label
var shots: Array[Dictionary]=[]
var fps:=30
var frame:=0
var total:=0
var current:=-1
var previous_camera:=Vector3.ZERO
var collisions:=0
var route_collisions:=0
var problems:=0
var ready_to_record:=false
var rat: RKRat
var rat_success: Dictionary={}
var area_seen: Dictionary={}
var mode:="tour"
var expected_rat_actions:=4
var neutral_target:Node3D
var roam_origin:=Vector3.ZERO
var roam_distance:=0.0
var roam_last:=Vector3.ZERO
var roam_visible:=0
var roam_camera:=Vector3.ZERO

func roam_shots()->void:
	# The only staged input is where the live rat starts. Its normal physics,
	# gait, direction choices and obstacle avoidance remain in control.
	for spec in [
		["sala","SALA · Rata común",Vector3(-4.7,0,3.6),"common"],
		["cocina","COCINA · Ratón",Vector3(7.25,0,3.4),"mouse"],
		["dormitorio","DORMITORIO · Rata veloz",Vector3(-3.2,0,-.8),"fast"],
		["pasillo","PASILLO · Rata común",Vector3(0,0,-2.8),"common"],
		["sotano","SÓTANO · Rata común",Vector3(9.23,RKBasement.floor_y(),-5.22),"common"],
		["servicio","LAVANDERÍA · Ratón",Vector3(4.45,0,-1.9),"mouse"]]:
		var point:Vector3=spec[2]
		shot("roam_"+str(spec[0]),spec[1],5.8,point,point,point,point,65,"lower" if spec[0]=="sotano" else "ground")
		shots[-1]["species"]=spec[3]

func start_roam(item:Dictionary)->void:
	var point:Vector3=item.a
	var species:String=item.species
	var size:float=RKRules.species()[species].size
	if not stage.rat_clear_at(point,size):
		for angle in 16:
			var try_point:=point+Vector3(cos(angle*TAU/16),0,sin(angle*TAU/16))*.55
			if stage.rat_clear_at(try_point,size):point=try_point;break
	rat=RKRat.new()
	game.world.add_child(rat)
	rat.position=point
	rat.setup(species,stage,neutral_target,1.0)
	rat.rng.seed=2461+current*37
	rat.add_to_group("rats")
	roam_origin=point
	roam_last=point
	roam_distance=0.0
	roam_visible=0
	roam_camera=Vector3.ZERO

func choose_roam_camera(target:Vector3,cut:bool)->Vector3:
	var best:=Vector3.ZERO
	var score:float=INF
	var world:=stage.get_world_3d().direct_space_state
	for i in 16:
		var ang:=TAU*float(i)/16.0
		for dist in [1.45,1.0,.72]:
			var at:=target+Vector3(cos(ang)*dist,.62,sin(ang)*dist)
			if not clear_camera(at):continue
			if not world.intersect_ray(PhysicsRayQueryParameters3D.create(at,target,1)).is_empty():continue
			if not cut and not rail_clear(roam_camera,at):continue
			var cost:=absf(dist-1.45) if cut else roam_camera.distance_to(at)
			if cost<score:score=cost;best=at
	if score==INF:return roam_camera
	if cut:return best
	var blend:=roam_camera.lerp(best,.28)
	return blend if rail_clear(roam_camera,blend) and world.intersect_ray(PhysicsRayQueryParameters3D.create(blend,target,1)).is_empty() else best


func shot(id: String,caption: String,seconds: float,a: Vector3,b: Vector3,look_a: Vector3,look_b: Vector3,lens: float=72.0,level: String="ground") -> void:
	shots.append({"id":id,"caption":caption,"frames":roundi(seconds*fps*.84),"a":a,"b":b,"look_a":look_a,"look_b":look_b,"lens":lens,"level":level})

func clear_camera(pos:Vector3)->bool:
	var q:=PhysicsPointQueryParameters3D.new();q.position=pos;q.collision_mask=1
	return stage.get_world_3d().direct_space_state.intersect_point(q,1).is_empty()

func rail_clear(a:Vector3,b:Vector3)->bool:
	return clear_camera(a) and clear_camera(b) and stage.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1)).is_empty()

func inspect_item(item:Dictionary)->void:
	var id:String=item.id
	# Small rooms have doors that can obscure attractive detail angles.
	# Use verified in-room viewpoints for these two pieces, instead of
	# accepting a tangent that crosses an open door's visual face.
	# Keep the bedroom lamp bases and nearby accessories in unobstructed view.
	if id=="mesilla_izq":
		var a:=Vector3(-9.27,1.30,-1.48);var b:=Vector3(-9.18,1.34,-1.42)
		var target:=Vector3(-8.86,.74,-2.47)
		if rail_clear(a,b):
			shot("furniture_"+id,"DORMITORIO · Mesilla izquierda",2.55,a,b,target,target,56)
			return
	if id=="comoda":
		var a:=Vector3(-7.78,1.45,.04);var b:=Vector3(-7.64,1.45,.00)
		var target:=Vector3(-8.70,1.02,.64)
		if rail_clear(a,b):
			shot("furniture_"+id,"DORMITORIO · Cómoda y accesorios",2.55,a,b,target,target,66)
			return
	if id=="biblioteca":
		var a:=Vector3(-5.54,1.55,2.85);var b:=Vector3(-5.66,1.55,2.87)
		var target:=Vector3(-6.60,1.35,1.85)
		if rail_clear(a,b):
			shot("furniture_"+id,"SALA · Biblioteca y adornos",2.55,a,b,target,target,67)
			return
	if id=="estante_invitados":
		var a:=Vector3(-9.55,1.57,-6.25);var b:=Vector3(-9.45,1.57,-6.25)
		var target:=Vector3(-9.35,.80,-5.30)
		if rail_clear(a,b):
			shot("furniture_"+id,"INVITADOS · Estante",2.55,a,b,target,target,64)
			return
	if id=="lavabo":
		var a:=Vector3(-3.75,1.55,-6.75);var b:=Vector3(-3.61,1.55,-6.75)
		var target:=Vector3(-3.75,.86,-5.39)
		if rail_clear(a,b):
			shot("furniture_"+id,"BAÑO · Lavabo",2.55,a,b,target,target,64)
			return
	var lo:=RKHouseLayout.vec(item.lo);var hi:=RKHouseLayout.vec(item.hi)
	var target:Vector3=(lo+hi)*.5
	target.y=maxf(.18,target.y)
	var r:Rect2=RKHouseLayout.rooms().get(item.room,Rect2(-12.8,-12.7,25.6,25.4))
	if item.room=="jardin":r=Rect2(-12.8,6.5,25.6,6.2)
	elif item.room=="patio":r=Rect2(-12.8,-12.7,25.6,3.6)
	var prefer:=Vector2.ZERO
	if id=="sofa":prefer=Vector2.RIGHT
	if id=="mueble_tv":prefer=Vector2.LEFT
	if id in ["encimera","estufa","refrigerador","lavadora","secadora","lavadero","limpieza","armario","armario_invitados"]:prefer=Vector2.DOWN
	if id in ["fregadero","despensa","buffet","almacen_servicio"]:prefer=Vector2.UP
	var best:=Vector3.ZERO;var best_score:float=-INF
	var world:=stage.get_world_3d().direct_space_state
	for i in 24:
		var direction:=Vector2(cos(TAU*i/24.0),sin(TAU*i/24.0))
		for dist in [2.6,2.25,1.90,1.55,1.22,.94]:
			var candidate:=target+Vector3(direction.x*dist,0,direction.y*dist)
			candidate.y=clampf(maxf(1.33,target.y+.40),1.33,1.80)
			if not r.grow(-.18).has_point(Vector2(candidate.x,candidate.z)) or not clear_camera(candidate):continue
			var hit:=world.intersect_ray(PhysicsRayQueryParameters3D.create(candidate,target,1))
			if not hit.is_empty() and hit.collider.get_meta("furniture_id","")!=id:continue
			var score:float=-(absf(dist-clampf((hi-lo).length()*.86,1.35,2.4)))+prefer.dot(direction)*1.7
			if score>best_score:best_score=score;best=candidate
	if best_score==-INF:
		print("HOUSE_TOUR_DETAIL_NO_VIEW ",id)
		# A small flat accent can be seen in its containing room's overview.
		if not item.flat:problems+=1
		return
	var tangent:=Vector3(-(best.z-target.z),0,best.x-target.x).normalized()*.18
	var b:=best+tangent
	if not rail_clear(best,b):b=best
	var label:String=id.replace("_"," ").capitalize()
	shot("furniture_"+id,item.room.to_upper()+" · "+label,2.55,best,b,target,target,64,"outside" if item.room in ["patio","jardin"] else "ground")

func inspect_picture(item:Dictionary)->void:
	var id:String=item.id
	var target:Vector3=item.front
	var normal:Vector3=item.normal
	var up:=Vector3.UP if absf(normal.y)<.5 else Vector3.FORWARD
	var right:=up.cross(normal).normalized()
	var is_small:bool=item.kind in ["cover","label"]
	var best:=Vector3.ZERO;var found:=false
	var world:=stage.get_world_3d().direct_space_state
	# Stay on the correct face of the actual image. For a small printed
	# surface a short oblique camera view keeps it legible without stretching.
	for dist in ([.46,.58,.72,.90,1.10] if is_small else [.90,1.05,1.22,1.45,1.65]):
		for lateral in [0.0,-.15,.15,-.28,.28]:
			var at:=target+normal*float(dist)+right*float(lateral)
			if absf(normal.y)>.5:at+=Vector3(0,0,.22)
			if not clear_camera(at):continue
			var hit:=world.intersect_ray(PhysicsRayQueryParameters3D.create(at,target,1))
			if not hit.is_empty() and (not is_small or hit.position.distance_to(target)>.12):continue
			best=at;found=true;break
		if found:break
	if not found:
		print("HOUSE_TOUR_PICTURE_NO_VIEW ",id)
		problems+=1
		return
	var b:=best+right*.065
	if not rail_clear(best,b):b=best
	shot("picture_"+id,item.room.to_upper()+" · "+id.replace("_"," ").capitalize(),2.0,best,b,target,target,48 if is_small else 55,"lower" if item.layer==2 else "ground")

func build_shots() -> void:
	shot("neighborhood","VECINDARIO · Fachada y calle",3.5,Vector3(17,4.8,25),Vector3(12.9,3.8,20.2),Vector3(0,1.6,2),Vector3(0,1.5,4),70,"outside")
	shot("facade","EXTERIOR · Fachada y ventanas",3.2,Vector3(11.7,2.6,11.6),Vector3(10.5,2.55,10.6),Vector3(0,1.7,.5),Vector3(0,1.6,3),75,"outside")
	shot("entry","ENTRADA · Pasillo central independiente",3.7,Vector3(0,1.56,7.6),Vector3(0,1.56,4.9),Vector3(0,1.47,-2.0),Vector3(0,1.47,-6.8),78)
	shot("hall","PASILLO · Circulación hacia el patio",4.0,Vector3(0,1.55,3.7),Vector3(0,1.55,-7.5),Vector3(0,1.4,-7.1),Vector3(0,1.4,-9.2),76)
	shot("cross_hall","DISTRIBUCIÓN · Pasillo de dormitorios",3.0,Vector3(-.6,1.55,-3.9),Vector3(-5.2,1.55,-3.9),Vector3(-8.7,1.4,-3.9),Vector3(-7.8,1.4,-4.80),76)
	for data in [
		["sala",Vector3(-4.5,1.58,4.30),Vector3(-4.9,1.58,3.55),Vector3(-8.7,.95,3.65)],
		["cocina",Vector3(2.8,1.58,3.55),Vector3(3.4,1.58,3.60),Vector3(7.8,1.05,3.8)],
		["dormitorio",Vector3(-3.2,1.58,-.76),Vector3(-4.05,1.58,-.90),Vector3(-7.4,.95,-1.6)],
		["invitados",Vector3(-7.10,1.53,-6.35),Vector3(-7.10,1.53,-6.50),Vector3(-8.45,.85,-7.23)],
		["bano",Vector3(-2.35,1.53,-6.45),Vector3(-2.55,1.51,-6.65),Vector3(-4.45,1.02,-7.3)],
		["servicio",Vector3(3.3,1.55,-1.8),Vector3(4.4,1.55,-1.8),Vector3(8.10,1.0,-3.82)],
		["bodega",Vector3(2.6,1.55,-6.95),Vector3(4.35,1.55,-6.95),Vector3(7.2,-.7,-6.95)],
		["patio",Vector3(-2.75,1.62,-10.9),Vector3(-3.2,1.62,-11.15),Vector3(-5.9,.9,-10.85)],
		["jardin",Vector3(0,1.65,10.8),Vector3(0,1.65,8.8),Vector3(-4.1,.9,8.15)]]:
		var id:String=data[0]
		if rail_clear(data[1],data[2]):shot("overview_"+id,id.to_upper()+" · Vista general",3.4,data[1],data[2],data[3],data[3],76,"outside" if id in ["patio","jardin"] else "ground")
		else:print("HOUSE_TOUR_OVERVIEW_BLOCK ",id)
		for item in stage.furniture_geometry:
			if item.room==id and not item.flat:inspect_item(item)
		for item in stage.picture_records:
			if item.room==id:inspect_picture(item)
	for item in stage.picture_records:
		if item.room=="pasillo":inspect_picture(item)
	# Detailed review of the redesigned physical books, vinyl figures and lamps.
	for data in [
		["collector_library_full","SALA · Repisa de colección",Vector3(-6.60,1.47,3.38),Vector3(-6.43,1.48,3.30),Vector3(-6.60,1.07,1.85),62.0],
		["collector_library_bottom","SALA · Lomos, páginas y figura",Vector3(-6.58,.64,2.75),Vector3(-6.47,.66,2.75),Vector3(-6.60,.35,1.85),59.0],
		["collector_library_middle","SALA · Novelas y lámpara de lava",Vector3(-6.61,1.15,2.79),Vector3(-6.49,1.17,2.79),Vector3(-6.60,.91,1.85),60.0],
		["collector_library_upper","SALA · Portadas, figuras y vinilos",Vector3(-6.62,1.68,2.79),Vector3(-6.49,1.70,2.79),Vector3(-6.60,1.48,1.85),60.0],
		["collector_wall_shelves","DORMITORIO · Repisas de pared",Vector3(-4.95,1.79,-.86),Vector3(-4.80,1.79,-.83),Vector3(-4.95,1.89,.82),59.0],
		["collector_wall_detail","DORMITORIO · Manga y decoración",Vector3(-4.98,1.85,-.20),Vector3(-4.84,1.87,-.20),Vector3(-4.95,1.72,.82),58.0],
		["collector_flat_bed","DORMITORIO · Cama y textiles más lisos",Vector3(-5.89,1.65,-.10),Vector3(-6.06,1.67,-.19),Vector3(-7.35,.86,-1.58),65.0],
		["collector_guest_shelf","INVITADOS · Libros y figuras",Vector3(-9.43,1.44,-6.40),Vector3(-9.45,1.46,-6.31),Vector3(-9.35,.94,-5.30),62.0],
		["collector_guest_bed","INVITADOS · Ropa de cama lisa",Vector3(-7.10,1.53,-6.35),Vector3(-7.10,1.53,-6.50),Vector3(-8.45,.85,-7.23),72.0]]:
		if rail_clear(data[2],data[3]):
			shot(data[0],data[1],3.9,data[2],data[3],data[4],data[4],data[5])
		else:print("HOUSE_TOUR_COLLECTOR_BLOCK ",data[0]);problems+=1
	var curtain:RKCurtain=stage.curtains["dormitorio_lateral"]
	var ca:=curtain.to_global(Vector3(-.08,curtain.height*.55,2.35))
	var cb:=curtain.to_global(Vector3(.08,curtain.height*.55,2.35))
	var look:=curtain.to_global(Vector3(0,curtain.height*.55,RKCurtain.aim_plane()))
	if rail_clear(ca,cb):shot("collector_curtain","CORTINAS · Abierta / cerrada / abierta",8.6,ca,cb,look,look,63.0)
	else:print("HOUSE_TOUR_CURTAIN_BLOCK");problems+=1
	# Both real species and genuine hiding locations shown clearly at floor height.
	shot("sofa_refuge","SALA · Rata se esconde bajo el sofá",4.2,Vector3(-7.4,.34,3.10),Vector3(-7.65,.26,3.25),Vector3(-9.03,.20,3.70),Vector3(-9.03,.20,3.70),72)
	shot("bed_refuge","DORMITORIO · Refugio bajo la cama",4.2,Vector3(-5.74,.33,-.35),Vector3(-5.78,.27,-.47),Vector3(-7.35,.24,-1.20),Vector3(-7.35,.22,-1.20),70)
	var arch:Dictionary=stage.rat_passages[1]
	var c:Vector3=arch.center
	shot("arch","MURO · Paso arqueado, rata común",4.2,c+Vector3(-.02,.48,1.10),c+Vector3(.03,.35,1.0),c+Vector3.UP*.16,c+Vector3.UP*.16,64)
	var mouse:Dictionary=stage.rat_passages[0]
	c=mouse.center
	shot("mouse_arch","MURO · Hueco pequeño para ratones",4.2,c+Vector3(1.05,.38,-.12),c+Vector3(.95,.27,.13),c+Vector3.UP*.12,c+Vector3.UP*.12,62)
	for name in ["porche","sala","cocina","dormitorio","invitados","servicio","bano","bodega","pasillo"]:
		var sw:Dictionary=stage.switches[name]
		var pos:Vector3=sw.pos;var norm:Vector3=sw.normal
		var right:=norm.cross(Vector3.UP)
		var a:=pos+norm*.78+right*.09+Vector3.UP*.12
		var b:=pos+norm*.68-right*.06+Vector3.UP*.05
		if rail_clear(a,b):shot("switch_"+name,"ILUMINACIÓN · Interruptor "+name.capitalize(),1.55,a,b,pos+norm*.07,pos+norm*.07,52,"outside" if name=="porche" else "ground")
	shot("stair_top","SÓTANO · Acceso propio desde el pasillo",3.2,Vector3(3.8,1.55,RKBasement.stair_z()),Vector3(4.45,1.45,RKBasement.stair_z()),Vector3(7.5,-.8,RKBasement.stair_z()),Vector3(8.2,-1.6,RKBasement.stair_z()),76)
	shot("stair_descent","SÓTANO · Descenso real",4.4,Vector3(RKBasement.stair_x0()-.20,1.40,RKBasement.stair_z()),Vector3(RKBasement.stair_x1()+.30,RKBasement.floor_y()+1.4,RKBasement.stair_z()),Vector3(9.1,-1.6,RKBasement.stair_z()),Vector3(9.6,-2.15,-5.5),73,"stair")
	for data in [
		["cellar_wide","Vista general y pasillo central",Vector3(9.5,-1.77,-4.5),Vector3(9.5,-1.77,-3.9),Vector3(3.3,-2.25,-2.8)],
		["cellar_north","Estantes y cajas",Vector3(5.8,-1.72,-6.55),Vector3(4.5,-1.72,-6.6),Vector3(1.25,-2.15,-7.15)],
		["cellar_boiler","Caldera, tubos y válvulas",Vector3(6.5,-1.78,-1.2),Vector3(6.55,-1.78,-.65),Vector3(7.85,-2.1,-.52)],
		["cellar_middle","Estantería central y refugios",Vector3(5.2,-1.75,-1.15),Vector3(5.2,-1.75,.95),Vector3(3.25,-2.55,.1)],
		["cellar_south","Banco de trabajo y trastos",Vector3(4.8,-1.64,1.60),Vector3(5.1,-1.77,2.35),Vector3(4.55,-2.27,3.85)],
		["cellar_east","Contenedores y estantes",Vector3(6.8,-1.76,3.3),Vector3(6.9,-1.76,3.5),Vector3(9.35,-2.13,3.75)]]:
		if rail_clear(data[2],data[3]):shot(data[0],"SÓTANO · "+data[1],3.1,data[2],data[3],data[4],data[4],74,"lower")
		else:print("HOUSE_TOUR_LOWER_BLOCK ",data[0])
	for item in stage.picture_records:
		if item.room=="sotano":inspect_picture(item)
	var sw:Dictionary=stage.switches.sotano
	var pos:Vector3=sw.pos;var norm:Vector3=sw.normal
	shot("switch_sotano","SÓTANO · Interruptor independiente",3.0,pos+norm*.86+Vector3.UP*.10,pos+norm*.72+Vector3.UP*.06,pos+norm*.07,pos+norm*.07,52,"lower")
	shot("cellar_exit","SÓTANO · Regreso por la escalera",3.4,Vector3(RKBasement.stair_x1()+.30,RKBasement.floor_y()+1.4,RKBasement.stair_z()),Vector3(RKBasement.stair_x0()-.20,1.4,RKBasement.stair_z()),Vector3(5.0,.55,RKBasement.stair_z()),Vector3(3.5,1.3,RKBasement.stair_z()),73,"stair")

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	Engine.max_physics_steps_per_frame=2
	fps=clampi(int(OS.get_environment("RK_REVIEW_FPS")),1,60) if OS.has_environment("RK_REVIEW_FPS") else 30
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=1
	Profile.touch=false
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.mode=0
	game.start_match()
	game.vehicle.set_process(false)
	for i in 210:
		if game.state!="arrival":break
		game.vehicle._process(1.0/60.0)
	if game.state!="playing":get_tree().quit(3);return
	stage=game.stage
	p=game.player
	p.suspend()
	p.collision_layer=0;p.collision_mask=0
	p.hide()
	game.hud_root.hide()
	game.set_process(false)
	for other in get_tree().get_nodes_in_group("rats"):
		other.set_physics_process(false)
		other.collision_layer=0;other.collision_mask=0
		other.hide()
	for value in stage.doors.values():
		value.target_open=true
		for i in 30:value.update_motion(1.0/60.0)
	cam=Camera3D.new()
	cam.name="HouseTourCamera"
	cam.near=.06
	cam.cull_mask=3
	game.world.add_child(cam)
	cam.make_current()
	var overlay:=CanvasLayer.new()
	overlay.layer=90;add_child(overlay)
	var panel:=PanelContainer.new()
	panel.position=Vector2(28,633)
	panel.custom_minimum_size=Vector2(280,60)
	var style:=StyleBoxFlat.new();style.bg_color=Color(.035,.052,.054,.88)
	style.content_margin_left=16;style.content_margin_right=16;style.content_margin_top=8;style.content_margin_bottom=8
	style.border_width_left=3;style.border_color=Color(.94,.73,.28)
	panel.add_theme_stylebox_override("panel",style)
	overlay.add_child(panel)
	var col:=VBoxContainer.new();panel.add_child(col)
	title=Label.new();title.add_theme_font_size_override("font_size",13);title.modulate=Color(.94,.73,.28)
	title.text="RK   /   HOUSE TOUR · RECORRIDO CINEMÁTICO"
	col.add_child(title)
	detail=Label.new();detail.add_theme_font_size_override("font_size",20)
	col.add_child(detail)
	await get_tree().physics_frame
	await get_tree().physics_frame
	build_shots()
	mode=OS.get_environment("RK_REVIEW_MODE") if OS.has_environment("RK_REVIEW_MODE") else "tour"
	if mode=="roaming":
		var refuge_shots:=shots.filter(func(item:Dictionary):return item.id in ["arch","mouse_arch","bed_refuge","sofa_refuge"])
		shots.clear()
		roam_shots()
		shots.append_array(refuge_shots)
		expected_rat_actions=10
		title.text="RK   /   RODENT WATCH · IA REAL"
		neutral_target=Node3D.new()
		game.world.add_child(neutral_target)
		neutral_target.position=Vector3(0,40,0)
	elif mode=="rats":
		shots.assign(shots.filter(func(item:Dictionary):return item.id in ["arch","mouse_arch","bed_refuge","sofa_refuge"]))
	elif mode=="collectors":
		shots.assign(shots.filter(func(item:Dictionary):return item.id.begins_with("collector_") or item.id in ["overview_sala","overview_dormitorio","overview_invitados"]))
		expected_rat_actions=0
	elif mode=="ambient":
		# Short revision reel: bedroom lamp, details on real table surfaces,
		# and every newly decorated room; the full tour remains unchanged.
		shots.assign(shots.filter(func(item:Dictionary):return item.id.begins_with("overview_") or item.id in ["furniture_escritorio","furniture_mesilla_izq","furniture_mesilla_der","furniture_comoda","furniture_mesa_sala","furniture_aparador_sala","furniture_biblioteca","furniture_encimera","furniture_mesa_cocina","furniture_mesilla_invitados","furniture_lavabo","furniture_almacen_servicio","furniture_banco_acceso","furniture_mesa_patio"]))
		expected_rat_actions=0
	elif mode=="overview":
		shots.assign(shots.filter(func(item:Dictionary):return item.id.begins_with("overview_") or item.id in ["neighborhood","facade","entry","hall","cross_hall","stair_top","stair_descent","cellar_wide","cellar_exit"]))
		expected_rat_actions=0
	for item in shots:total+=int(item.frames)
	await get_tree().physics_frame
	ready_to_record=true
	print("HOUSE_TOUR_CLIP_START rendered_frame=",Engine.get_frames_drawn()," process_frame=",Engine.get_process_frames()," frames=",total," fps=",fps," sections=",shots.size())

func create_demo(species: String,point: Vector3,target: Vector3,passage: bool) -> void:
	if is_instance_valid(rat):rat.queue_free()
	rat=RKRat.new()
	game.world.add_child(rat);rat.position=point
	rat.setup(species,stage,p,1.0);rat.add_to_group("rats")
	rat.refuge_path.assign(stage.rat_navigation.route(point,target,float(rat.data.size)))
	rat.refuge_point=target;rat.refuge_id="tour";rat.refuge_is_passage=passage;rat.hide_cooldown=30.0

func start_shot(item: Dictionary) -> void:
	if is_instance_valid(rat):rat.queue_free();rat=null
	detail.text=item.caption
	cam.fov=item.lens
	area_seen[item.id]=true
	print("HOUSE_TOUR_SEGMENT id=",item.id," time=",float(frame)/fps," frame=",frame," rendered_frame=",Engine.get_frames_drawn())
	if item.id.begins_with("roam_"):
		start_roam(item)
		return
	match item.id:
		"sofa_refuge":create_demo("common",Vector3(-7.8,0,3.7),Vector3(-9.03,0,3.7),false)
		"bed_refuge":create_demo("common",Vector3(-5.95,0,-.8),stage.rat_hideouts[0].point,false)
		"arch":create_demo("common",stage.rat_passages[1].a,stage.rat_passages[1].b,true)
		"mouse_arch":create_demo("mouse",stage.rat_passages[0].a,stage.rat_passages[0].b,true)

func _process(_delta: float) -> void:
	if not ready_to_record:return
	if frame>=total:
		ready_to_record=false
		var pass_check:=collisions==0 and route_collisions==0 and area_seen.size()==shots.size() and rat_success.size()==expected_rat_actions and problems==0
		print("HOUSE_TOUR_CLIP_END rendered_frame=",Engine.get_frames_drawn()," process_frame=",Engine.get_process_frames()," frames=",frame," sections=",area_seen.size()," point_collisions=",collisions," route_collisions=",route_collisions," real_rat_actions=",rat_success.size()," result=",("PASS" if pass_check else "FAIL"))
		get_tree().quit(0 if pass_check else 1)
		return
	var local:=frame
	var index:=0
	while index<shots.size()-1 and local>=int(shots[index].frames):
		local-=int(shots[index].frames);index+=1
	var item: Dictionary=shots[index]
	var cut:=index!=current
	if cut:
		current=index
		start_shot(item)
	var t:=smoothstep(0.0,1.0,float(local)/float(maxi(1,int(item.frames)-1)))
	var pos: Vector3=(item.a as Vector3).lerp(item.b,t)
	var aim:Vector3=(item.look_a as Vector3).lerp(item.look_b,t)
	if item.id.begins_with("roam_"):
		aim=rat.global_position+Vector3.UP*.22*float(rat.data.size)
		roam_distance+=rat.global_position.distance_to(roam_last)
		roam_last=rat.global_position
		roam_camera=choose_roam_camera(aim,cut or roam_camera==Vector3.ZERO)
		# An independently exploring rat can pass a doorway or duck beneath a
		# table faster than the spectator can follow. Make a real camera cut
		# rather than crossing masonry or altering the rat simulation.
		var view_world:=stage.get_world_3d().direct_space_state
		if roam_camera==Vector3.ZERO or not view_world.intersect_ray(PhysicsRayQueryParameters3D.create(roam_camera,aim,1)).is_empty():
			var backup:=choose_roam_camera(aim,true)
			if backup!=Vector3.ZERO and view_world.intersect_ray(PhysicsRayQueryParameters3D.create(backup,aim,1)).is_empty():
				roam_camera=backup;cut=true
			else:
				# Low viewpoint inside a legitimate open furniture gap.
				for h in [.22,.10,.85]:
					var found:=false
					for i in 16:
						var angle:=TAU*float(i)/16.0
						var at:=aim+Vector3(cos(angle)*.95,h,sin(angle)*.95)
						if clear_camera(at) and view_world.intersect_ray(PhysicsRayQueryParameters3D.create(at,aim,1)).is_empty():
							roam_camera=at;cut=true;found=true;break
					if found:break
		pos=roam_camera
		if pos==Vector3.ZERO:problems+=1
		if stage.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pos,aim,1)).is_empty():roam_visible+=1
		if local==int(item.frames)-1:
			print("ROAM ",item.id," walked_m=",roam_distance," visible=",roam_visible,"/",item.frames)
			if roam_distance>1.5 and roam_visible>=int(item.frames)*.70:rat_success[item.id]=true
	if item.level=="stair":
		pos.y=stage.basement.stair_surface(pos.x)+1.4
	cam.global_position=pos
	cam.look_at(aim,Vector3.UP)
	# Follow actual stage lighting state; the spectator itself is invisible.
	var floor_y:=RKBasement.floor_y() if item.level=="lower" else (stage.basement.stair_surface(pos.x) if item.level=="stair" else 0.0)
	p.global_position=Vector3(pos.x,floor_y,pos.z)
	if cut:stage._process(.8)
	if item.id=="collector_curtain":
		var curtain:RKCurtain=stage.curtains["dormitorio_lateral"]
		if local==roundi(float(item.frames)*.15):
			curtain.toggle()
			detail.text="CORTINAS · Cerrando"
		if local==roundi(float(item.frames)*.43):
			if curtain.openness>.025:problems+=1
			detail.text="CORTINAS · Cerrada"
		if local==roundi(float(item.frames)*.57):
			curtain.toggle()
			detail.text="CORTINAS · Abriendo"
		if local==roundi(float(item.frames)*.93):
			if curtain.openness<.975:problems+=1
			detail.text="CORTINAS · Abierta"
	if item.id=="switch_sotano" and local==roundi(float(item.frames)*.30):
		if not stage.set_room_light("sotano",false) or stage.room_lights.sotano.on:problems+=1
	if item.id=="switch_sotano" and local==roundi(float(item.frames)*.65):
		if not stage.set_room_light("sotano",true) or not stage.room_lights.sotano.on:problems+=1
	var world:=stage.get_world_3d().direct_space_state
	var query:=PhysicsPointQueryParameters3D.new();query.position=pos;query.collision_mask=1
	if not world.intersect_point(query,1).is_empty():
		if collisions==0 or local==0:print("HOUSE_TOUR_COLLISION ",item.id," frame=",frame," pos=",pos)
		collisions+=1
	if not cut and pos.distance_to(previous_camera)>.001:
		var hit:=world.intersect_ray(PhysicsRayQueryParameters3D.create(previous_camera,pos,1))
		if not hit.is_empty():
			if route_collisions==0:print("HOUSE_TOUR_RAIL_COLLISION ",item.id," frame=",frame," pos=",pos)
			route_collisions+=1
	previous_camera=pos
	if is_instance_valid(rat):
		if item.id=="arch" and rat.position.distance_to(stage.rat_passages[1].b)<.38:rat_success[item.id]=true
		if item.id=="mouse_arch" and rat.position.distance_to(stage.rat_passages[0].b)<.38:rat_success[item.id]=true
		if item.id in ["bed_refuge","sofa_refuge"] and rat.hiding:rat_success[item.id]=true
	frame+=1
