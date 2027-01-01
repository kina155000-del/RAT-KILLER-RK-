class_name RKHouseLayout
extends RefCounted
## Single architectural plan. Room bounds, circulation, fixtures, and the
## imported furniture's measured meshes all share the same world coordinates.
const ROOMS:Dictionary={
	"sala":Rect2(-10.2,1.4,8.6,4.4),
	"cocina":Rect2(1.6,1.4,8.6,4.4),
	"dormitorio":Rect2(-10.2,-3.0,8.6,4.0),
	"invitados":Rect2(-10.2,-8.6,4.3,3.6),
	"bano":Rect2(-5.5,-8.6,3.9,3.6),
	"servicio":Rect2(1.6,-4.6,8.6,5.6),
	"bodega":Rect2(1.6,-8.6,8.6,3.6),
	"pasillo":Rect2(-1.2,-8.6,2.4,14.4),
	"pasillo_oeste":Rect2(-10.2,-4.6,9.0,1.2)
}
const GOALS:Dictionary={
	"vestibulo":Vector3(0,0,4.9),"sala":Vector3(-4.7,0,3.6),
	"cocina":Vector3(7.25,0,3.4),"dormitorio":Vector3(-3.2,0,-.8),
	"invitados":Vector3(-7.65,0,-5.4),"bano":Vector3(-2.65,0,-6.35),
	"servicio":Vector3(4.45,0,-1.9),"servicio_fondo":Vector3(8.45,0,-1.9),"bodega":Vector3(4.45,0,-6.95),
	"pasillo_oeste":Vector3(-7.9,0,-3.9),"patio":Vector3(0,0,-10.5),
	"jardin":Vector3(0,0,10.5)
}
const WALL:=Color(.66,.67,.61)
const INSIDE:=Color(.62,.65,.60)
const TRIM:=Color(.31,.37,.34)
const FLOOR_COLORS:Dictionary={
	"pasillo":Color(.53,.43,.33),"pasillo_oeste":Color(.53,.43,.33),
	"sala":Color(.53,.42,.33),"dormitorio":Color(.48,.40,.33),"invitados":Color(.51,.44,.37),
	"cocina":Color(.72,.69,.60),"bano":Color(.73,.77,.74),
	"servicio":Color(.59,.63,.60),"bodega":Color(.51,.49,.44)
}
var house:Node3D
func _init(root:Node3D)->void:house=root

func floors()->void:
	for id in ROOMS:
		var r:Rect2=ROOMS[id]
		var center:=r.get_center()
		var key:="oak_floor" if id in ["sala","dormitorio","invitados","pasillo","pasillo_oeste"] else ("concrete_floor" if id=="bodega" else "tile_floor")
		house.floor_section(Vector3(center.x,.015,center.y),Vector3(r.size.x,.03,r.size.y),FLOOR_COLORS[id],false,key)
	# Patio has a deliberately placed outdoor dining terrace, connected to the rear walk.
	var p:MeshInstance3D=house.box(Vector3(-5.9,.005,-10.8),Vector3(4.6,.045,3.15),Color(.55,.53,.45),false,false)
	p.material_override=RKHouseMaterials.surface("tile_floor",.85)
	p=house.box(Vector3(0,.005,-10.9),Vector3(1.75,.045,3.4),Color(.55,.53,.45),false,false)
	p.material_override=RKHouseMaterials.surface("concrete_floor",.85)

func shell()->void:
	var h=house
	# Outer structural walls: windows are cut into real masonry, with sills
	# and panes. Both front and rear doors align with the central hall.
	h.window_wall_x(-10.4,-1.0,6,-6.6,2.4,1.13,1.42,WALL,"sala_frente",1)
	h.window_wall_x(1.0,10.4,6,5.9,2.4,1.16,1.42,WALL,"cocina_frente",1)
	h.window_wall_x(-10.4,-1.0,-8.8,-8.05,2.1,1.23,1.28,WALL,"invitados_patio",-1)
	h.window_wall_x(1.0,10.4,-8.8,6.8,1.70,1.34,1.17,WALL,"bodega_patio",-1)
	h.window_wall_z(-8.8,-4.8,-10.4,-6.65,1.5,1.17,1.36,WALL,"invitados_lateral",-1)
	h.window_wall_z(-4.8,1.2,-10.4,-1.2,2.15,1.10,1.45,WALL,"dormitorio_lateral",-1)
	h.window_wall_z(1.2,6,-10.4,3.60,1.95,1.10,1.44,WALL,"sala_lateral",-1)
	h.window_wall_z(-8.8,-4.8,10.4,-6.95,1.5,1.42,1.15,WALL,"bodega_lateral",1)
	h.window_wall_z(-4.8,1.2,10.4,-1.8,2.0,1.12,1.35,WALL,"lavanderia_lateral",1)
	h.window_wall_z(1.2,6,10.4,3.4,2.0,1.12,1.36,WALL,"cocina_lateral",1)
	# A true hall replaces the former zigzag between oversized rooms. Every
	# room has independent access, never through another bedroom or laundry.
	h.wall_z(-8.8,-7.20,-1.4,INSIDE)
	h.wall_z_hole(-7.20,-4.8,-1.4,-6.5,.34,.24,INSIDE,"raton_bano_pasillo")
	h.wall_z(-3.2,-1.45,-1.4,INSIDE)
	h.wall_z(-.05,4.15,-1.4,INSIDE)
	h.wall_z(5.55,6,-1.4,INSIDE)
	h.wall_z(-8.8,-7.65,1.4,INSIDE)
	h.wall_z(-6.25,-2.50,1.4,INSIDE)
	h.wall_z(-1.10,2.65,1.4,INSIDE)
	h.wall_z(4.05,6,1.4,INSIDE)
	# West branch remains open at the hall junction. No incongruous dead end:
	# separate guest room and bathroom doors face each other across a short aisle.
	h.wall_x_hole(-10.4,-1.6,1.2,-3.8,.60,.40,INSIDE,"sala_dormitorio")
	h.wall_x(-10.4,-1.6,-3.2,INSIDE)
	h.wall_x(-10.4,-8.3,-4.8,INSIDE)
	h.wall_x(-6.9,-3.05,-4.8,INSIDE)
	h.wall_x(-1.65,-1.4,-4.8,INSIDE)
	h.wall_z(-8.8,-4.8,-5.7,INSIDE)
	h.wall_x_hole(1.6,10.4,1.2,3.35,.60,.40,INSIDE,"cocina_servicio")
	h.wall_x_hole(1.6,10.4,-4.8,2.85,.60,.40,INSIDE,"servicio_bodega")
	# Door leaves rotate away from each clear approach area.
	h.add_door("entrada","entrada",Vector3(0,0,6),2,0,-1,false,TRIM)
	h.add_door("patio","patio",Vector3(0,0,-8.8),2,0,1,true,TRIM)
	h.add_door("interior","sala",Vector3(-1.4,0,4.85),1.4,-PI/2,-1,true,TRIM)
	h.add_door("cocina","cocina",Vector3(1.4,0,3.35),1.4,-PI/2,1,true,TRIM)
	h.add_door("dormitorio","dormitorio principal",Vector3(-1.4,0,-.75),1.4,-PI/2,-1,true,TRIM)
	h.add_door("servicio","lavandería",Vector3(1.4,0,-1.8),1.4,-PI/2,1,true,TRIM)
	h.add_door("bodega","acceso al sótano",Vector3(1.4,0,-6.95),1.4,-PI/2,1,true,TRIM)
	h.add_door("invitados","dormitorio de invitados",Vector3(-7.6,0,-4.8),1.4,0,1,true,TRIM)
	h.add_door("bano","baño",Vector3(-2.35,0,-4.8),1.4,0,1,true,TRIM)
	# Tiled wainscoting mounted onto real bathroom walls, never across doorways.
	for item in [[Vector3(-5.48,.62,-6.8),Vector3(.025,1.22,3.45)],[Vector3(-1.62,.62,-7.67),Vector3(.025,1.22,1.72)],[Vector3(-1.62,.62,-5.58),Vector3(.025,1.22,1.08)],[Vector3(-3.55,.62,-8.57),Vector3(3.80,1.22,.025)]]:
		var v:MeshInstance3D=h.box(item[0],item[1],Color(.82,.84,.8),false,false)
		v.material_override=RKHouseMaterials.surface("tile_floor",.82)
	# Exterior porch cladding and rain gutters. Decorative parts do not alter paths.
	for x in [-10.62,10.62]:
		h.box(Vector3(x,.17,-1.4),Vector3(.07,.30,15.2),TRIM,false,false)
		h.box(Vector3(x,3.20,-1.4),Vector3(.12,.12,15.4),TRIM,false,false)
	for z in [-9.02,6.22]:
		for side in [-1,1]:
			h.box(Vector3(side*5.72,.17,z),Vector3(9.44,.30,.07),TRIM,false,false)
		h.box(Vector3(0,3.2,z),Vector3(21.25,.13,.14),TRIM,false,false)
	h.box(Vector3(0,2.83,6.65),Vector3(3.45,.14,1.4),Color(.30,.23,.17),false,false)
	for x in [-1.54,1.54]:
		h.box(Vector3(x,2.58,6.48),Vector3(.10,.52,.10),TRIM,false,false,Vector3(.55,0,0))

func exterior_details(decor:RKHouseDecor)->void:
	var h=house
	decor.zone="ExteriorNuevo"
	# The physical entry gate matches the street-facing fence. The mission
	# leaves are parked along the sides of the actual pedestrian path.
	for side:float in [-1.0,1.0]:
		var hinge:=Vector3(side*1.43,.64,13.1)
		decor.piece(hinge,Vector3(.18,1.28,.20),TRIM)
		if h.is_lobby:
			var cx:=side*.72
			for z in [.24,.92]:decor.piece(Vector3(cx,z,13.10),Vector3(1.30,.085,.08),TRIM)
			for i in 6:decor.piece(Vector3(cx-.53+float(i)*.212,.59,13.10),Vector3(.11,1.03,.07),Color(.36,.29,.21))
		else:
			var x:=side*1.43
			for y in [.24,.92]:decor.piece(Vector3(x,y,12.44),Vector3(.08,.085,1.28),TRIM)
			for i in 6:decor.piece(Vector3(x,.59,11.91+float(i)*.212),Vector3(.07,1.03,.11),Color(.36,.29,.21))
			h.collider(Vector3(x,.55,12.44),Vector3(.085,1.10,1.28))
	# Two realistic shallow planted borders alongside the facade rather
	# than scattered objects in the middle of the player route.
	for side:float in [-1.0,1.0]:
		var x:=side*6.65
		decor.piece(Vector3(x,.105,6.95),Vector3(3.15,.21,1.05),Color(.38,.31,.24))
		decor.piece(Vector3(x,.22,6.95),Vector3(3.02,.035,.92),Color(.29,.20,.13))
		for i in 5:
			var c:=Vector3(x-1.20+float(i)*.60,.43,6.95)
			decor.piece(c,Vector3(.46,.44,.46),Color(.31,.46,.29),"sphere")
			for f in [-1,1]:
				decor.piece(c+Vector3(float(f)*.10,.19,.05),Vector3(.11,.075,.11),Color(.75,.53,.30),"sphere")
		h.collider(Vector3(x,.105,6.95),Vector3(3.15,.21,1.05))
	# House number adjacent to entry, with no collision in the walkway.
	decor.piece(Vector3(1.40,2.16,6.235),Vector3(.33,.28,.045),TRIM)
	decor.piece(Vector3(1.34,2.16,6.263),Vector3(.055,.15,.015),Color(.88,.83,.70))
	decor.piece(Vector3(1.46,2.16,6.263),Vector3(.055,.15,.015),Color(.88,.83,.70))

func furnishing(decor:RKHouseDecor)->void:
	for label in ["sala","cocina","dormitorio","invitados","bano","servicio","bodega","pasillo","patio","jardin"]:
		decor.load_art("rebuild_"+label)
	var entries:Array=RKHouseGeometry.groups().duplicate(true)
	# The same declared geometry supplies colliders, jumps and hideouts. No
	# hand-maintained list of old world coordinates.
	for item in entries:
		for box in item.boxes:
			var pos:=vec(box[0]);var dims:=vec(box[1])
			house.collider(pos,dims)
			house.get_child(-1).set_meta("furniture_id",item.id)
		for perch in item.perches:
			var r:Array=perch.rect
			house.upper_perches.append({"name":perch.name,"rect":Rect2(r[0],r[1],r[2],r[3]),"top":perch.top})
		if item.hide is Dictionary and not item.hide.is_empty():
			var hide:Dictionary=item.hide.duplicate(true)
			hide.point=vec(hide.point)
			house.rat_hideouts.append(hide)
	house.furniture_geometry=entries
	house.rat_hideouts.append({"id":"tras_sofa","point":Vector3(-9.83,0,3.7),"height":1.4,"radius":.30})

static func vec(a:Array)->Vector3:return Vector3(a[0],a[1],a[2])

func lights()->void:
	var h=house
	h.add_room_light("sala","Sala",Vector3(-5.8,2.98,3.65),Vector3(-1.64,1.35,3.93),Vector3.LEFT)
	h.add_room_light("cocina","Cocina",Vector3(6.0,2.98,3.7),Vector3(1.64,1.35,4.63),Vector3.RIGHT)
	h.add_room_light("dormitorio","Dormitorio principal",Vector3(-6.1,2.98,-.8),Vector3(-1.64,1.35,.50),Vector3.LEFT)
	h.add_room_light("invitados","Dormitorio de invitados",Vector3(-8.0,2.98,-6.8),Vector3(-6.70,1.35,-5.04),Vector3(0,0,-1))
	h.add_room_light("bano","Baño",Vector3(-3.55,2.98,-6.8),Vector3(-4.88,1.35,-5.04),Vector3(0,0,-1))
	h.add_room_light("servicio","Lavandería",Vector3(6.0,2.98,-1.8),Vector3(1.64,1.35,-.55),Vector3.RIGHT)
	h.add_room_light("bodega","Acceso al sótano",Vector3(4.45,2.98,-6.9),Vector3(1.64,1.35,-5.60),Vector3.RIGHT)
	h.add_room_light("pasillo","Pasillo",Vector3(0,2.98,1.4),Vector3(-1.16,1.35,3.93),Vector3.RIGHT)
	h.add_hall_fixture(Vector3(0,2.98,-5.8))
	h.add_hall_fixture(Vector3(-6.80,2.98,-3.90))
	h.add_porch_light()

static func room_at(p:Vector3)->String:
	if p.y<-1.6:return "sotano"
	for id in ROOMS:
		if ROOMS[id].has_point(Vector2(p.x,p.z)):
			return "pasillo" if id=="pasillo_oeste" else id
	return "pasillo" if absf(p.x)<1.4 else ""
