class_name RKHouse
extends Node3D

var blocked: Array[Rect2] = []
# Navigation distinguishes true floor-level obstacles from overhead furniture.
var rat_obstacles: Array[Dictionary]=[]
var rat_passages: Array[Dictionary]=[]
var rat_hideouts: Array[Dictionary]=[]
var windows: Array[Dictionary]=[]
var rat_navigation: RKRatNavigation
var basement:RKBasement
var basement_blend:=0.0
const WALL_THICKNESS:=0.40
const HALF_WIDTH:=10.4
const FRONT_Z:=6.0
const REAR_Z:=-8.8
var rng := RandomNumberGenerator.new()
var lighting: DirectionalLight3D
var environment_node: WorldEnvironment
var room_lights: Dictionary = {}
var switches: Dictionary = {}
var doors: Dictionary = {}
var light_prompt: Button
var current_switch := ""
var interaction_guard: Callable
var pending_light_toggle := false
var resident: RKPlayer
var indoor_blend := 0.0
var is_lobby := false
var render_quality:=1
var active_shadow_room:=""
const LIGHT_ACTION := "rk_light_switch"
const SWITCH_REACH := 2.15
const LAMP_ON := Color(1.0,0.86,0.59)
const LAMP_OFF := Color(0.25,0.26,0.25)

func build(lobby: bool, quality: int) -> void:
	rng.randomize()
	is_lobby=lobby
	render_quality=quality
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.19,0.26,0.33)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.69,0.77,0.91)
	env.ambient_light_energy = 0.48
	# Ordinary distance fog, compatible with GL on mobile/TV. No volumetric fog.
	env.fog_enabled = true
	env.fog_light_color = Color(0.32,0.40,0.46)
	env.fog_density = 0.033
	env.fog_sky_affect = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment_node = WorldEnvironment.new()
	environment_node.environment = env
	add_child(environment_node)
	lighting = DirectionalLight3D.new()
	lighting.rotation_degrees = Vector3(-29,-42,0)
	lighting.light_color = Color(0.85,0.89,1.0)
	lighting.light_energy = 0.83
	lighting.directional_shadow_max_distance = 36.0
	lighting.light_cull_mask=1
	lighting.shadow_enabled = quality >= 1
	add_child(lighting)
	var wall := Color(0.66,0.67,0.61)
	var interior := Color(0.62,0.65,0.60)
	var trim := Color(0.31,0.37,0.34)
	var wood := Color(0.40,0.29,0.20)
	var concrete := Color(0.44,0.47,0.46)
	floor_section(Vector3(0,-0.3,0),Vector3(30,0.55,28),Color(0.25,0.36,0.26),true,"garden_grass")
	floor_section(Vector3(0,-0.06,-1.4),Vector3(20.8,0.12,14.8),concrete,true)
	box(Vector3(0,-0.02,9.8),Vector3(3.2,0.10,7.6),Color(0.53,0.53,0.48),false,false)
	# Five connected room zones; no dead-end vestibule.
	for data in [[Vector3(-5.2,0.015,3),Vector3(10.0,0.03,5.7),Color(0.52,0.39,0.27)],
		[Vector3(5.2,0.015,3),Vector3(10.0,0.03,5.7),Color(0.51,0.57,0.54)],
		[Vector3(-5.2,0.015,-4.4),Vector3(10.0,0.03,8.5),Color(0.43,0.46,0.39)],
		[Vector3(5.2,0.015,-2.85),Vector3(10.0,0.03,5.4),Color(0.39,0.40,0.37)],
		[Vector3(5.2,0.015,-7.3),Vector3(10.0,0.03,2.7),Color(0.43,0.39,0.33)]]:
		floor_section(data[0],data[1],data[2],false)
	# The authored timber and stone textures now provide true surface seams,
	# avoiding oversized dark grid lines over the furniture.
	for x in [-13.8,13.8]:
		box(Vector3(x,0.58,0),Vector3(0.18,1.2,26.5),wood,true)
	box(Vector3(0,0.58,-13.1),Vector3(27.8,1.2,0.18),wood,true)
	# Extraction access: only the already visible gate opening is passable.
	# The curb bay is a bounded player path; rat navigation/spawn bounds remain unchanged.
	for side in [-1,1]:
		box(Vector3(side*7.665,0.58,13.1),Vector3(12.47,1.2,0.18),wood,not lobby,false)
	if lobby:
		collider(Vector3(0,0.58,13.1),Vector3(27.8,1.2,0.18))
	else:
		# Overlap the existing ground, continue under the visible sidewalk and road.
		collider(Vector3(0,-0.20,16.95),Vector3(12.5,0.35,8.50),false)
		for side in [-1,1]:
			collider(Vector3(side*6.15,0.60,17.1),Vector3(0.20,1.20,8.2),false)
		collider(Vector3(0,0.60,21.15),Vector3(12.5,1.2,0.20),false)
		# Prevent stepping sideways off the playable extension by the existing fence.
		for side in [-1,1]:
			collider(Vector3(side*3.80,0.60,13.25),Vector3(4.80,1.20,0.20),false)
	# Thick masonry, real passages and a front vestibule that branches on both sides.
	window_wall_x(-HALF_WIDTH,-1,FRONT_Z,-5.6,2.58,1.10,1.44,wall,"sala_frente",1.0)
	window_wall_x(1,HALF_WIDTH,FRONT_Z,5.6,2.58,1.10,1.44,wall,"cocina_frente",1.0)
	window_wall_x(-HALF_WIDTH,5,REAR_Z,-6.0,2.40,1.18,1.30,wall,"dormitorio_patio",-1.0)
	window_wall_x(7,HALF_WIDTH,REAR_Z,8.65,1.65,1.32,1.15,wall,"bodega_patio",-1.0)
	window_wall_z(REAR_Z,-1.2,-HALF_WIDTH,-5.0,2.25,1.02,1.44,wall,"dormitorio_lateral",-1.0)
	window_wall_z(-1.2,FRONT_Z,-HALF_WIDTH,2.8,2.25,1.02,1.44,wall,"sala_lateral",-1.0)
	window_wall_z(REAR_Z,-0.2,HALF_WIDTH,-2.7,2.20,1.12,1.32,wall,"lavanderia_lateral",1.0)
	window_wall_z(-0.2,FRONT_Z,HALF_WIDTH,3.0,2.15,1.22,1.26,wall,"cocina_lateral",1.0)
	wall_z(-4.0,-2.9,0,interior); wall_z(-1.1,2.0,0,interior); wall_z(3.8,4.25,0,interior)
	wall_x(-1.35,1.35,4.25,interior)
	# Holes are open collision geometry, not painted black decals.
	wall_x_hole(-HALF_WIDTH,-6,0,-9.2,0.60,0.40,interior,"sala_dormitorio")
	wall_x(-4,0,0,interior)
	wall_x(0,3,0,interior)
	wall_x_hole(5,HALF_WIDTH,0,8.0,0.60,0.40,interior,"cocina_servicio")
	wall_z_hole(-8.8,-4.0,0,-6.8,0.34,0.24,interior,"raton_dormitorio_bodega")
	# Convert the oversized rear bedroom corner into a real bathroom.
	# 3.45×3.2m, door facing bedroom, wall tunnel remains open on east side.
	wall_z(REAR_Z,-5.6,-3.45,interior)
	wall_x(-3.45,-2.85,-5.6,interior)
	wall_x(-1.35,0,-5.6,interior)
	var bathroom_floor:=box(Vector3(-1.725,.034,-7.2),Vector3(3.05,.018,2.81),Color(.75,.77,.73),false,false)
	bathroom_floor.material_override=RKHouseMaterials.surface("tile_floor",.76,Color(.88,.94,.91))
	# Tiled lower walls are visual cladding, not extra collision or hole blockage.
	for data in [[Vector3(-3.218,.665,-7.2),Vector3(.025,1.20,2.74)],[Vector3(-1.725,.665,-8.568),Vector3(3.02,1.20,.025)],[Vector3(-2.96,.665,-5.832),Vector3(.37,1.20,.025)],[Vector3(-.78,.665,-5.832),Vector3(.73,1.20,.025)]]:
		var cladding:=box(data[0],data[1],Color(.78,.81,.78),false,false)
		cladding.material_override=RKHouseMaterials.surface("tile_floor",.85,Color(.89,.96,.93))
	add_door("bano","baño",Vector3(-2.10,0,-5.6),1.50,0.0,-1.0,true,trim)
	# Rear annex is now the separate stair vestibule.
	wall_x_hole(0,3.8,-5.6,2.8,0.60,0.40,interior,"servicio_bodega")
	wall_x(5.6,HALF_WIDTH,-5.6,interior)
	add_door("entrada","entrada",Vector3(0,0,6),2.0,0.0,-1.0,false,trim)
	add_door("patio","patio",Vector3(6,0,REAR_Z),2.0,0.0,1.0,true,trim)
	add_door("dormitorio","dormitorio",Vector3(-5,0,0),2.0,0.0,1.0,true,trim)
	add_door("servicio","servicio",Vector3(4,0,0),2.0,0.0,1.0,true,trim)
	add_door("trasera","pasillo trasero",Vector3(0,0,-2),1.8,-PI/2,1.0,true,trim)
	add_door("interior","sala y cocina",Vector3(0,0,2.9),1.8,-PI/2,1.0,true,trim)
	add_door("bodega","acceso al sótano",Vector3(4.7,0,-5.6),1.8,0.0,1.0,true,trim)
	for x in [-HALF_WIDTH,HALF_WIDTH]:
		box(Vector3(x,3.08,-1.4),Vector3(0.40,0.2,15.1),trim,false,false)
	for z in [REAR_Z,FRONT_Z]:
		box(Vector3(0,3.08,z),Vector3(21.2,0.20,0.40),trim,false,false)
	# A real finished roof is visible in the mission too, with a separate
	# interior ceiling. Exterior surfaces do not cast an expensive extra shadow.
	for side in [-1,1]:
		var roof:=box(Vector3(side*5.2,3.76,-1.4),Vector3(11.9,0.20,15.5),Color(0.24,0.30,0.32),false,false,Vector3(0,0,-side*0.17))
		roof.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for z in [REAR_Z-0.10,FRONT_Z+0.10]:roof_gable(z,wall)
	if not lobby:
		var ceiling := box(Vector3(0,3.25,-1.4),Vector3(21.2,0.14,15.2),Color(0.61,0.64,0.59),false,false)
		ceiling.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Metal door frame, porch lights and existing planters stay accessible.
	for x in [-2.0,2.0]:
		box(Vector3(x,0.23,7.0),Vector3(0.9,0.44,0.7),wood,true)
		RKVisuals.shape(self,"sphere",Vector3(x,0.61,7.0),Vector3(0.9,0.55,0.7),Color(0.28,0.54,0.25))
	# Furniture is arranged as functional groups. Collisions match their visible frame.
	# Wider, solid high-legged sofa; the upholstered body is overhead, not a solid cube.
	collider(Vector3(-7.5,0.79,4.6),Vector3(2.62,0.78,1.05))
	collider(Vector3(-7.5,1.18,4.985),Vector3(2.62,0.66,0.28))
	for x in [-8.65,-6.35]:
		for z in [4.21,4.99]:collider(Vector3(x,0.20,z),Vector3(0.14,0.40,0.14))
	collider(Vector3(-7.25,0.615,3.1),Vector3(1.85,0.13,0.95))
	for x in [-8.02,-6.48]:
		for z in [2.76,3.44]:collider(Vector3(x,0.28,z),Vector3(0.11,0.56,0.11))
	collider(Vector3(-7.25,0.80,1.05),Vector3(2.2,0.78,0.66))
	for x in [-8.19,-6.31]:
		for z in [0.82,1.28]:collider(Vector3(x,0.21,z),Vector3(0.12,0.42,0.12))
	collider(Vector3(-4.60,0.39,3.75),Vector3(0.95,0.78,0.98))
	collider(Vector3(-9.75,0.90,1.6),Vector3(0.58,1.8,1.45))
	collider(Vector3(9.15,0.49,4.55),Vector3(1.65,0.98,2.4))
	collider(Vector3(9.05,0.98,1.1),Vector3(1.2,1.96,0.95))
	collider(Vector3(5.35,0.70,3.15),Vector3(1.6,0.12,1.25))
	for x in [4.67,6.03]:
		for z in [2.64,3.66]:collider(Vector3(x,0.31,z),Vector3(0.12,0.62,0.12))
	for z in [1.95,4.35]:
		collider(Vector3(5.35,0.46,z),Vector3(0.50,0.92,0.52))
	# Low realistic bed, mattress top 0.83m and 0.44m true rat clearance.
	var bed:=Vector3(-7.55,0,-6.25)
	collider(bed+Vector3(0,0.51,0),Vector3(2.35,0.14,2.35))
	collider(bed+Vector3(0,0.705,0),Vector3(2.23,0.25,2.25))
	collider(bed+Vector3(0,0.65,-1.16),Vector3(2.35,1.10,0.13))
	for x in [-1.02,1.02]:
		for z in [-0.99,0.99]:collider(bed+Vector3(x,0.22,z),Vector3(0.13,0.44,0.13))
	rat_hideouts.append({"id":"cama","point":bed+Vector3(0,0,0.30),"height":0.44,"radius":0.65})
	rat_hideouts.append({"id":"mesa_sala","point":Vector3(-7.25,0,3.1),"height":0.55,"radius":0.45})
	rat_hideouts.append({"id":"mesa_cocina","point":Vector3(5.35,0,3.15),"height":0.64,"radius":0.46})
	rat_hideouts.append({"id":"sofa","point":Vector3(-7.5,0,4.6),"height":0.40,"radius":0.45})
	rat_hideouts.append({"id":"tras_sofa","point":Vector3(-7.5,0,5.52),"height":1.50,"radius":0.32})
	rat_hideouts.append({"id":"mueble_tv","point":Vector3(-7.25,0,1.05),"height":0.41,"radius":0.33})
	rat_hideouts.append({"id":"escritorio","point":Vector3(-9.60,0,-3.0),"height":0.64,"radius":0.28})
	collider(Vector3(-4.75,0.90,-7.77),Vector3(2.1,1.8,0.92))
	for p in [Vector3(8.9,0.48,-4.25),Vector3(7.45,0.49,-4.25),Vector3(1.65,0.45,-4.5)]:
		collider(p,Vector3(1.12,p.y*2,1.05))
	# Former storage is now a clear stair vestibule, with only a shallow
	# wall-side bench. Its underside remains a genuine small-rodent refuge.
	collider(Vector3(2.4,.695,-7.85),Vector3(1.72,.13,.84))
	for x in [1.65,3.15]:
		for z in [-8.18,-7.52]:collider(Vector3(x,.315,z),Vector3(.10,.63,.10))
	rat_hideouts.append({"id":"banco_acceso","point":Vector3(2.4,0,-7.85),"height":.63,"radius":.40})
	# New solid low-profile fixtures match the corresponding visual props.
	collider(Vector3(-5.70,0.34,4.98),Vector3(0.50,0.68,0.55))
	collider(Vector3(-9.55,0.065,4.40),Vector3(0.40,0.13,0.40))
	for x in [-5.90,-9.20]:collider(Vector3(x,0.31,-6.85),Vector3(0.62,0.62,0.66))
	collider(Vector3(-9.60,0.70,-3.0),Vector3(0.78,0.12,1.36))
	for x in [-9.91,-9.29]:
		for z in [-3.58,-2.42]:collider(Vector3(x,0.32,z),Vector3(0.10,0.64,0.10))
	collider(Vector3(-8.57,0.45,-3.0),Vector3(0.53,0.90,0.53))
	collider(Vector3(2.25,0.36,-3.30),Vector3(0.62,0.72,0.62))
	collider(Vector3(9.77,0.44,-1.25),Vector3(0.55,0.88,0.67))
	for side in [-1,1]:
		collider(Vector3(side*4.05,0.25,8.25),Vector3(0.86,0.50,0.76))
		collider(Vector3(side*8.25,0.36,10.5),Vector3(1.58,0.72,0.65))
	# Domestic dressing is placed against real walls/furniture clusters, not
	# scattered into circulation. Every major object has its solid footprint.
	collider(Vector3(0,.53,4.54),Vector3(1.38,.09,.28))
	collider(Vector3(0,.22,4.54),Vector3(1.38,.065,.28))
	for x in [-.63,.63]:
		for z in [4.43,4.65]:collider(Vector3(x,.245,z),Vector3(.052,.49,.052))
	collider(Vector3(-2.55,.45,.57),Vector3(1.65,.90,.63))
	collider(Vector3(-9.72,.03,5.34),Vector3(.40,.06,.40))
	collider(Vector3(-9.72,.75,5.34),Vector3(.055,1.50,.055))
	collider(Vector3(1.48,.49,.58),Vector3(1.26,.98,.64))
	collider(Vector3(3.20,.61,5.31),Vector3(1.25,1.22,.61))
	collider(Vector3(-2.95,.53,-.57),Vector3(1.72,1.06,.65))
	collider(Vector3(-4.30,.33,-3.75),Vector3(.60,.66,.60))
	collider(Vector3(5.95,.29,-4.38),Vector3(.66,.58,.66))
	collider(Vector3(9.91,1.54,-3.20),Vector3(.48,.085,1.20))
	# Bathroom fixtures: realistic solid porcelain, open shower entrance.
	collider(Vector3(-.87,.30,-7.98),Vector3(.68,.60,.68))
	collider(Vector3(-.87,.83,-8.43),Vector3(.69,.65,.29))
	collider(Vector3(-2.99,.38,-6.45),Vector3(.38,.76,.38))
	collider(Vector3(-2.99,.78,-6.45),Vector3(.62,.17,.62))
	# Outdoor patio furniture and bins; rear door/gate route remains clear.
	for x in [9.15,10.04]:collider(Vector3(x,.56,-10.05),Vector3(.69,1.12,.71))
	collider(Vector3(3.25,.46,-10.8),Vector3(.50,.92,.52))
	collider(Vector3(4.55,.67,-10.8),Vector3(.85,.09,.70))
	for x in [4.25,4.85]:
		for z in [-11.04,-10.56]:collider(Vector3(x,.31,z),Vector3(.09,.62,.09))
	var decor := RKHouseDecor.new(self,quality)
	decor.house_trim()
	decor.street(RKBasement.APERTURE if not lobby else Rect2())
	decor.living()
	decor.kitchen()
	decor.bedroom()
	decor.utility()
	decor.storage()
	decor.furnishing_details()
	decor.load_art("habitation")
	decor.garden()
	decor.finish()
	for p in [Vector3(-12.0,0.0,2.7),Vector3(12.0,0.0,-4.2),Vector3(-12.0,0.0,-9.3)]:
		RKVisuals.shape(self,"cylinder",p+Vector3(0,1.15,0),Vector3(0.40,2.3,0.40),wood)
		RKVisuals.shape(self,"sphere",p+Vector3(0,2.75,0),Vector3(3,2.6,3),Color(0.28,0.43,0.25))
		box(p+Vector3(0,0.6,0),Vector3(0.55,1.2,0.55),wood,true)
	# Each independent circuit has a physical switch and emissive fixture.
	add_room_light("sala","Sala",Vector3(-5.2,2.98,3),Vector3(-1.8,1.35,5.76),Vector3(0,0,-1))
	add_room_light("cocina","Cocina",Vector3(5.2,2.98,3),Vector3(1.8,1.35,5.76),Vector3(0,0,-1))
	add_room_light("dormitorio","Dormitorio",Vector3(-5.2,2.98,-4.4),Vector3(-3.65,1.35,-0.24),Vector3(0,0,-1))
	add_room_light("servicio","Servicio",Vector3(5.2,2.98,-2.85),Vector3(2.65,1.35,-0.24),Vector3(0,0,-1))
	add_room_light("bano","Baño",Vector3(-1.725,2.98,-7.15),Vector3(-.82,1.35,-5.84),Vector3(0,0,-1))
	add_room_light("bodega","Acceso al sótano",Vector3(4.5,2.98,-7.15),Vector3(3.42,1.35,-5.84),Vector3(0,0,-1))
	add_porch_light()
	if not lobby:add_stair_sconce("bodega",Vector3(10.15,1.92,RKBasement.STAIR_Z),1)
	if not lobby:
		basement=RKBasement.new()
		add_child(basement)
		basement.build(quality)
		add_room_light("sotano","Sótano",Vector3(5.3,-.73,-4.65),Vector3(9.95,-1.90,-4.15),Vector3.LEFT)
		add_basement_fixture(Vector3(5.3,-.73,2.50))
		add_stair_sconce("sotano",Vector3(9.98,-1.08,RKBasement.STAIR_Z),2)
	rat_navigation=RKRatNavigation.new(self)
	if not lobby:
		create_light_prompt()
		bind_light_input()
	else:
		set_physics_process(false)
		set_process(false)

func add_door(id: String,title: String,center: Vector3,width: float,yaw: float,swing: float,opened: bool,trim: Color) -> void:
	var frame_basis:=Basis(Vector3.UP,yaw)
	for side in [-1,1]:
		box(center+frame_basis*Vector3(side*(width/2+0.035),1.22,0),Vector3(0.10,2.44,0.48),trim,false,false,Vector3(0,yaw,0))
	box(center+Vector3(0,2.50,0),Vector3(width+0.17,0.16,0.48),trim,false,false,Vector3(0,yaw,0))
	box(center+Vector3(0,2.81,0),Vector3(width,0.46,WALL_THICKNESS),Color(0.62,0.65,0.60),true,false,Vector3(0,yaw,0))
	var door:=RKDoor.new()
	add_child(door)
	door.setup(id,title,center,width,yaw,swing,opened)
	doors[id]=door

func floor_section(pos:Vector3,size:Vector3,color:Color,collision:bool,material_key:String="") -> void:
	var footprint:=Rect2(Vector2(pos.x-size.x*.5,pos.z-size.z*.5),Vector2(size.x,size.z))
	if is_lobby or not footprint.intersects(RKBasement.APERTURE):
		box(pos,size,color,collision,false)
		return
	var cut:=footprint.intersection(RKBasement.APERTURE)
	# Exactly subtract stair aperture from each floor surface and its collider.
	var pieces:Array[Rect2]=[
		Rect2(footprint.position,Vector2(cut.position.x-footprint.position.x,footprint.size.y)),
		Rect2(Vector2(cut.end.x,footprint.position.y),Vector2(footprint.end.x-cut.end.x,footprint.size.y)),
		Rect2(Vector2(cut.position.x,footprint.position.y),Vector2(cut.size.x,cut.position.y-footprint.position.y)),
		Rect2(Vector2(cut.position.x,cut.end.y),Vector2(cut.size.x,footprint.end.y-cut.end.y))]
	for rect in pieces:
		if rect.size.x<=.001 or rect.size.y<=.001:continue
		var c:=rect.get_center()
		var piece:=box(Vector3(c.x,pos.y,c.y),Vector3(rect.size.x,size.y,rect.size.y),color,collision,false)
		if not material_key.is_empty():piece.material_override=RKHouseMaterials.surface(material_key,.65)
		elif not collision and absf(pos.y-.015)<.02:
			var mat_key:="oak_floor" if pos.x<0 else ("tile_floor" if pos.z>-5.6 else "concrete_floor")
			piece.material_override=RKHouseMaterials.surface(mat_key,.65)

func add_basement_fixture(fixture:Vector3)->void:
	var base:=box(fixture+Vector3(0,.08,0),Vector3(.83,.13,.83),Color(.25,.29,.29),false,false)
	base.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow:=box(fixture,Vector3(.70,.14,.70),LAMP_ON,false,false)
	glow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lamp:=OmniLight3D.new()
	lamp.position=fixture-Vector3(0,.20,0)
	lamp.light_cull_mask=2
	base.layers=2
	glow.layers=2
	lamp.light_color=Color(1,.85,.68)
	lamp.light_energy=2.25
	lamp.omni_range=6.5
	lamp.omni_attenuation=1.15
	lamp.shadow_enabled=render_quality>=2
	add_child(lamp)
	room_lights.sotano.lights.append(lamp)
	room_lights.sotano.fixtures.append(glow)
	set_room_light("sotano",room_lights.sotano.on)

func ground_support(point:Vector3,reference_y:float,reference_point:Vector3=Vector3.INF)->Vector3:
	# Sample only the local floor/ramp, never another storey via a long ray.
	var high:=reference_y+.62
	var low:=reference_y-1.2
	# On the compact stair only, solve the target's known local support.
	# Do not extend the ray to another floor when standing below the stair.
	if is_instance_valid(basement) and reference_point.is_finite() and basement.on_stair_surface(reference_point) and basement.is_stair(point):
		var surface:=basement.stair_surface(point.x)
		if absf(surface-reference_y)<=1.25:
			high=surface+.20
			low=surface-.20
	var a:=Vector3(point.x,high,point.z)
	var b:=Vector3(point.x,low,point.z)
	var query:=PhysicsRayQueryParameters3D.create(a,b,1)
	var hit:=get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or (hit.normal as Vector3).y<.55:return Vector3(INF,INF,INF)
	var ground:Vector3=hit.position
	return ground+Vector3(0,.045,0)

func clear_floor_item(point:Vector3,radius:float,allow_curb:bool=false)->bool:
	if not point.is_finite():return false
	if is_instance_valid(basement) and (basement.is_stair(point,radius) or point.y < -1.60):
		# A small actual volume on the sampled surface guards shelves and rails;
		# on a ramp the support is slanted, so leave a small clearance below.
		if point.y < -1.60 and not RKBasement.ROOM.grow(-radius-.15).has_point(Vector2(point.x,point.z)):return false
		if point.y < -1.60 and not basement.is_stair(point,radius) and absf(point.y-RKBasement.FLOOR_Y)>.16:return false
		var shape:=BoxShape3D.new()
		shape.size=Vector3(radius*2.0,.26,radius*2.0)
		var q:=PhysicsShapeQueryParameters3D.new()
		q.shape=shape
		# A level test volume must clear the uphill corner of the steeper tread.
		var clearance:=.25
		if basement.on_stair_surface(point):
			clearance+=maxf(0.0,radius*RKBasement.DEPTH/(RKBasement.STAIR_X1-RKBasement.STAIR_X0)-.09)
		q.transform=Transform3D(Basis.IDENTITY,point+Vector3(0,clearance,0))
		q.collision_mask=1
		return get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()
	return clear_at(point,radius) or (allow_curb and absf(point.x)<5.0 and point.z>=12.5 and point.z<18.0)

func box(pos: Vector3, size: Vector3, color: Color, collision: bool, obstacle: bool = true, rotation_value: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := RKVisuals.shape(self,"box",pos,size,color,rotation_value)
	# Per-house material enrichment only; physics and object scale unchanged.
	if size.y<0.08 and size.x>5.0 and size.z>2.0 and absf(pos.y-0.015)<0.02:
		if pos.x<0:
			m.material_override=RKHouseMaterials.surface("oak_floor",0.45,Color(1.0,0.98,0.94) if pos.z>0 else Color(0.88,0.87,0.83))
		elif pos.z>-5.6:
			m.material_override=RKHouseMaterials.surface("tile_floor",0.45,Color(1,1,0.99) if pos.z>0 else Color(0.87,0.92,0.91))
		else:m.material_override=RKHouseMaterials.surface("concrete_floor",0.65)
	elif pos.y<0 and size.x>20 and size.z>20 and color==Color(0.25,0.36,0.26):
		m.material_override=RKHouseMaterials.surface("garden_grass",0.65)
	elif absf(pos.y-3.76)<0.04 and size.x>10.0 and size.z>14.0:
		m.material_override=RKHouseMaterials.surface("roof_slate",0.55)
	elif color==Color(0.66,0.67,0.61) or color==Color(0.62,0.65,0.60):
		var wash:=Color(.94,.93,.89)
		if color==Color(.66,.67,.61):wash=Color(.87,.90,.90)
		elif pos.x<-.20 and pos.z<-.2:wash=Color(.94,.88,.81)
		elif pos.x>.20 and pos.z<-.2:wash=Color(.86,.91,.90)
		m.material_override=RKHouseMaterials.surface("wall_plaster",0.80,wash)
	elif pos.y>3.1 and size.x>15.0 and size.z>13.0:
		m.material_override=RKHouseMaterials.surface("wall_plaster",0.65,Color(1.00,0.98,0.95))
	if collision:
		collider(pos,size,obstacle,rotation_value)
	return m

func collider(pos: Vector3,size: Vector3,obstacle: bool=true,rotation_value: Vector3=Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	body.position=pos
	body.rotation=rotation_value
	body.collision_layer=1
	body.collision_mask=0
	var col := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size=size
	col.shape=s
	body.add_child(col)
	add_child(body)
	if obstacle:
		var footprint:=Rect2(Vector2(pos.x-size.x/2,pos.z-size.z/2),Vector2(size.x,size.z))
		blocked.append(footprint)
		rat_obstacles.append({"rect":footprint,"bottom":pos.y-size.y*0.5,"top":pos.y+size.y*0.5})

func roof_gable(z: float,color: Color) -> void:
	var mesh:=ArrayMesh.new()
	var coords:=PackedVector3Array([Vector3(-10.8,3.12,z),Vector3(10.8,3.12,z),Vector3(0,4.59,z)])
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=coords
	arrays[Mesh.ARRAY_NORMAL]=PackedVector3Array([Vector3(0,0,signf(z)),Vector3(0,0,signf(z)),Vector3(0,0,signf(z))])
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array([0,2,1,0,1,2])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var visual:=MeshInstance3D.new()
	visual.mesh=mesh;visual.material_override=RKHouseMaterials.surface("wall_plaster",0.8,Color(0.96,0.96,0.93))
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)

func window_wall_x(a: float,b: float,z: float,mid: float,width: float,bottom: float,height: float,color: Color,id: String,outward: float) -> void:
	var lo:=mid-width*0.5;var hi:=mid+width*0.5
	wall_x(a,lo,z,color);wall_x(hi,b,z,color)
	box(Vector3(mid,bottom*0.5,z),Vector3(width,bottom,WALL_THICKNESS),color,true)
	var top:=bottom+height
	box(Vector3(mid,(top+3.04)*0.5,z),Vector3(width,3.04-top,WALL_THICKNESS),color,true)
	build_window(Vector3(mid,bottom,z),width,height,false,id,outward)

func window_wall_z(a: float,b: float,x: float,mid: float,width: float,bottom: float,height: float,color: Color,id: String,outward: float) -> void:
	var lo:=mid-width*0.5;var hi:=mid+width*0.5
	wall_z(a,lo,x,color);wall_z(hi,b,x,color)
	box(Vector3(x,bottom*0.5,mid),Vector3(WALL_THICKNESS,bottom,width),color,true)
	var top:=bottom+height
	box(Vector3(x,(top+3.04)*0.5,mid),Vector3(WALL_THICKNESS,3.04-top,width),color,true)
	build_window(Vector3(x,bottom,mid),width,height,true,id,outward)

func _window_box(origin: Vector3,u: float,y: float,v: float,width: float,height: float,depth: float,side_axis: bool,color: Color,solid: bool=false) -> MeshInstance3D:
	var pos:=origin+Vector3(v,y,u) if side_axis else origin+Vector3(u,y,v)
	var dims:=Vector3(depth,height,width) if side_axis else Vector3(width,height,depth)
	return box(pos,dims,color,solid)

func build_window(origin: Vector3,width: float,height: float,side_axis: bool,id: String,outward: float) -> void:
	# Genuine aperture separated from its solid translucent pane, sill and reveals.
	var outer_color:=Color(0.42,0.36,0.28)
	var frame_color:=Color(0.78,0.76,0.67)
	for u in [-width*0.5+0.037,width*0.5-0.037]:
		_window_box(origin,u,height*0.5,0,0.074,height,0.44,side_axis,outer_color)
	for y in [0.045,height-0.045]:
		_window_box(origin,0,y,0,width,0.09,0.44,side_axis,outer_color)
	# Inner glazing beads, thin-cross mullions and inside/outside ledges.
	for face in [-1,1]:
		for u in [-width*0.5+0.10,width*0.5-0.10]:
			_window_box(origin,u,height*0.5,face*0.19,0.08,height-0.08,0.07,side_axis,frame_color)
		for y in [0.08,height-0.08]:
			_window_box(origin,0,y,face*0.19,width-0.12,0.075,0.07,side_axis,frame_color)
		_window_box(origin,0,-0.025,face*0.22,width+0.22,0.09,0.24,side_axis,frame_color)
	_window_box(origin,0,height*0.5,0,0.055,height-0.19,0.11,side_axis,frame_color)
	_window_box(origin,0,height*0.50,0,width-0.14,0.055,0.11,side_axis,frame_color)
	var glass:=_window_box(origin,0,height*0.5,0,width,height,0.07,side_axis,Color(0.43,0.61,0.72),true)
	glass.name="WindowGlass_"+id
	var glazing:=StandardMaterial3D.new()
	glazing.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	glazing.albedo_color=Color(0.50,0.68,0.79,0.17)
	glazing.roughness=0.22
	glass.material_override=glazing
	glass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var normal:=Vector3(outward,0,0) if side_axis else Vector3(0,0,outward)
	windows.append({"id":id,"center":origin+Vector3(0,height*0.5,0),"origin":origin,"normal":normal,"glass":glass,"width":width,"height":height})
	# Fabric side curtains on inside face only, leaving a real visible opening.
	for side in [-1,1]:
		var curtain_color:=Color(0.29,0.43,0.43).lightened(0.12 if id.begins_with("dormitorio") else 0.0)
		for k in 3:
			_window_box(origin,side*(width*0.5+0.025-float(k)*0.088),height*0.5,-outward*0.33,0.10,height+0.14,0.085,side_axis,curtain_color.lightened(k*0.026))
	_window_box(origin,0,height+0.16,-outward*0.33,width+0.18,0.065,0.065,side_axis,outer_color)

func add_room_light(id: String,title: String,fixture: Vector3,switch_pos: Vector3,normal: Vector3) -> void:
	var base := box(fixture+Vector3(0,0.08,0),Vector3(0.83,0.13,0.83),Color(0.25,0.29,0.29),false,false)
	base.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := box(fixture,Vector3(0.70,0.14,0.70),LAMP_ON,false,false)
	glow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lamp := OmniLight3D.new()
	lamp.light_cull_mask=2 if id=="sotano" else 1
	if id=="sotano":
		base.layers=2
		glow.layers=2
	lamp.name="Luz_"+id
	lamp.position=fixture-Vector3(0,0.20,0)
	# Individual room warmth/coverage; stronger local pools rather than
	# flattening the whole house with ambient light. Quality 2 has bounded
	# shadow-casting fixtures; low and medium retain cheap local lighting.
	var warm:=id in ["sala","dormitorio","bodega"]
	lamp.light_color=Color(1.0,.80,.59) if warm else Color(.96,.91,.82)
	lamp.light_energy=2.25 if id=="sotano" else (2.30 if warm else 2.10)
	lamp.omni_range=6.5 if id in ["sala","dormitorio","sotano"] else 5.3
	lamp.omni_attenuation=1.15 if id=="sotano" else 1.35
	lamp.shadow_enabled=render_quality>=2 and id in ["sala","cocina","dormitorio","sotano","bano"]
	add_child(lamp)
	room_lights[id]={"lights":[lamp],"fixtures":[glow],"on":true,"title":title}
	add_switch(id,switch_pos,normal)
	set_room_light(id,true)

func add_stair_sconce(id:String,p:Vector3,layer:int)->void:
	var back:=box(p,Vector3(.10,.36,.28),Color(.16,.20,.21),false,false)
	var hood:=box(p+Vector3(-.10,.14,0),Vector3(.27,.07,.34),Color(.20,.25,.26),false,false)
	var diffuser:=box(p+Vector3(-.12,-.02,0),Vector3(.15,.22,.25),LAMP_ON,false,false)
	for mesh in [back,hood,diffuser]:
		mesh.layers=layer
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lamp:=SpotLight3D.new()
	lamp.name="Luz_escalera_"+id
	lamp.position=p+Vector3(-.24,-.10,0)
	lamp.rotation_degrees=Vector3(-48,90,0)
	lamp.light_cull_mask=layer
	lamp.light_color=Color(1.0,.79,.54)
	lamp.light_energy=1.70
	lamp.spot_range=4.2
	lamp.spot_angle=65
	lamp.spot_attenuation=1.2
	lamp.shadow_enabled=false
	add_child(lamp)
	room_lights[id].lights.append(lamp)
	room_lights[id].fixtures.append(diffuser)
	set_room_light(id,room_lights[id].on)

func add_porch_light() -> void:
	var glows: Array[MeshInstance3D]=[]
	var lamps: Array[OmniLight3D]=[]
	for x in [-2.0,2.0]:
		var p := Vector3(x,2.49,6.25)
		box(p+Vector3(0,0,-0.07),Vector3(0.31,0.48,0.13),Color(0.12,0.16,0.17),false,false)
		box(p+Vector3(0,0.22,0.04),Vector3(0.37,0.10,0.28),Color(0.12,0.16,0.17),false,false)
		var glow := box(p+Vector3(0,0,0.05),Vector3(0.23,0.30,0.20),LAMP_ON,false,false)
		glow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glows.append(glow)
		var light := OmniLight3D.new()
		light.light_cull_mask=1
		light.name="Luz_porche"
		light.position=p+Vector3(0,-0.09,0.35)
		light.light_color=Color(1,0.76,0.44)
		light.light_energy=1.4
		light.omni_range=5.8
		light.shadow_enabled=false
		add_child(light)
		lamps.append(light)
	room_lights["porche"]={"lights":lamps,"fixtures":glows,"on":true,"title":"Porche"}
	add_switch("porche",Vector3(-1.44,1.35,6.25),Vector3(0,0,1))
	set_room_light("porche",true)

func switch_part(parent:Node3D,kind:String,pos:Vector3,dims:Vector3,color:Color,rot:Vector3=Vector3.ZERO,emission:float=0.0) -> MeshInstance3D:
	var part:=RKVisuals.shape(parent,kind,pos,dims,color,rot,emission)
	part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part

func add_switch(id: String,pos: Vector3,normal: Vector3) -> void:
	# Physical wall-mounted switch, one consistent face normal and a real
	# moving rocker. The low-energy pilot is distinguishable even when its
	# own lamp is off. Pure visual meshes never block player or rat movement.
	var unit:=Node3D.new()
	unit.name="Interruptor_"+id
	unit.position=pos
	unit.rotation.y=atan2(normal.x,normal.z)
	add_child(unit)
	var mount:=switch_part(unit,"box",Vector3(0,0,-0.015),Vector3(0.258,0.354,0.055),Color(0.24,0.27,0.27))
	mount.name="Base"
	var plate:=switch_part(unit,"box",Vector3(0,0,0.027),Vector3(0.237,0.330,0.055),Color(0.94,0.93,0.86))
	plate.name="Placa"
	switch_part(unit,"box",Vector3(0,0,0.055),Vector3(0.165,0.221,0.026),Color(0.30,0.33,0.32))
	for yy in [-0.138,0.138]:
		switch_part(unit,"cylinder",Vector3(0,yy,0.057),Vector3(0.027,0.006,0.027),Color(0.30,0.32,0.31),Vector3(PI/2,0,0))
		switch_part(unit,"box",Vector3(0,yy,0.062),Vector3(0.018,0.004,0.004),Color(0.10,0.12,0.12))
	var rocker:=Node3D.new()
	rocker.name="Balancin"
	rocker.position=Vector3(0,0,0.070)
	unit.add_child(rocker)
	switch_part(rocker,"box",Vector3.ZERO,Vector3(0.126,0.175,0.047),Color(0.77,0.80,0.75))
	switch_part(rocker,"box",Vector3(0,0.048,0.026),Vector3(0.012,0.028,0.005),Color(0.18,0.23,0.21))
	switch_part(rocker,"cylinder",Vector3(0,-0.046,0.026),Vector3(0.024,0.005,0.024),Color(0.22,0.25,0.23),Vector3(PI/2,0,0))
	switch_part(rocker,"cylinder",Vector3(0,-0.046,0.030),Vector3(0.014,0.005,0.014),Color(0.77,0.80,0.75),Vector3(PI/2,0,0))
	switch_part(unit,"box",Vector3(0.084,0.10,0.061),Vector3(0.034,0.034,0.022),Color(0.20,0.22,0.20))
	var dot:=switch_part(unit,"box",Vector3(0.084,0.10,0.077),Vector3(0.022,0.022,0.015),Color(0.36,0.79,0.48),Vector3.ZERO,0.75)
	dot.name="Piloto"
	switches[id]={"pos":pos,"normal":normal,"rocker":rocker,"dot":dot,"plate":plate,"unit":unit}
	if id=="sotano":
		for node in unit.find_children("*","VisualInstance3D",true,false):node.layers=2

func set_room_light(id: String,on: bool) -> bool:
	if not room_lights.has(id):
		return false
	var data: Dictionary=room_lights[id]
	data.on=on
	for lamp in data.lights:
		lamp.visible=on
	for mesh in data.fixtures:
		mesh.material_override=RKVisuals.material(LAMP_ON if on else LAMP_OFF,0.55,1.1 if on else 0.0)
	var sw: Dictionary=switches[id]
	sw.rocker.rotation.x=-0.24 if on else 0.24
	sw.dot.material_override=RKVisuals.material(Color(0.36,0.79,0.48) if on else Color(0.77,0.50,0.20),0.8,0.75 if on else 0.25)
	return true

func bind_light_input() -> void:
	if InputMap.has_action(LIGHT_ACTION):
		return
	InputMap.add_action(LIGHT_ACTION)
	var key := InputEventKey.new()
	key.physical_keycode=KEY_E
	InputMap.action_add_event(LIGHT_ACTION,key)
	var pad := InputEventJoypadButton.new()
	pad.button_index=JOY_BUTTON_Y
	InputMap.action_add_event(LIGHT_ACTION,pad)

func create_light_prompt() -> void:
	var ui := CanvasLayer.new()
	ui.name="InteraccionLuces"
	ui.layer=3
	add_child(ui)
	var holder := Control.new()
	ui.add_child(holder)
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter=Control.MOUSE_FILTER_IGNORE
	light_prompt=Button.new()
	holder.add_child(light_prompt)
	light_prompt.anchor_left=0.5
	light_prompt.anchor_right=0.5
	light_prompt.anchor_top=0.61
	light_prompt.anchor_bottom=0.61
	light_prompt.offset_left=-165
	light_prompt.offset_right=165
	light_prompt.offset_top=0
	light_prompt.offset_bottom=50
	light_prompt.focus_mode=Control.FOCUS_NONE
	light_prompt.add_theme_font_size_override("font_size",19)
	var style := StyleBoxFlat.new()
	style.bg_color=Color(0.04,0.06,0.075,0.93)
	style.border_color=Color(0.84,0.69,0.34)
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	for kind in ["normal","hover","pressed","disabled"]:
		light_prompt.add_theme_stylebox_override(kind,style)
	light_prompt.pressed.connect(request_light_toggle)
	light_prompt.hide()

func find_resident() -> RKPlayer:
	if is_instance_valid(resident):
		return resident
	for n in get_parent().get_children():
		if n is RKPlayer:
			resident=n
			break
	return resident

func nearby_switch(camera: Camera3D) -> String:
	if not is_instance_valid(camera):
		return ""
	var start := camera.global_position
	var forward := -camera.global_basis.z
	var chosen := ""
	var best := -1.0
	for id in switches:
		var data: Dictionary=switches[id]
		var point: Vector3=to_global(data.pos+data.normal*0.08)
		var diff := point-start
		if diff.length()>SWITCH_REACH or diff.length()<0.07:
			continue
		# Approach the face of this specific switch; walls are never toggled through.
		if (start-point).dot(global_basis*data.normal)<0.05:
			continue
		var normal: Vector3=global_basis*data.normal
		var facing:=forward.dot(normal)
		if facing>=-.05:continue
		var t:=(point-start).dot(normal)/facing
		if t<0 or t>SWITCH_REACH:continue
		var aim_point:=start+forward*t
		var local: Vector3=data.unit.to_local(aim_point)
		if absf(local.x)>.135 or absf(local.y)>.18:continue
		var score:=1.0/(1.0+t)
		if score<=best:continue
		var query := PhysicsRayQueryParameters3D.create(start,aim_point,1)
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			continue
		best=score
		chosen=id
	return chosen

func nearby_interactable(camera: Camera3D) -> String:
	if interaction_guard.is_valid() and interaction_guard.call():return ""
	if not is_instance_valid(camera):
		return ""
	var start:=camera.global_position
	var query:=PhysicsRayQueryParameters3D.create(start,start-camera.global_basis.z*SWITCH_REACH,1)
	var hit:=get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit.collider is RKDoor:
		return "door:"+hit.collider.door_id
	return nearby_switch(camera)

func accepts_light_touch(at: Vector2) -> bool:
	return is_instance_valid(light_prompt) and light_prompt.visible and is_instance_valid(resident) and resident.touch_enabled and light_prompt.get_global_rect().has_point(at)

func request_light_toggle() -> void:
	if can_process() and is_instance_valid(resident) and resident.enabled:
		pending_light_toggle=true

func toggle_nearby_light() -> void:
	var p := find_resident()
	if not is_instance_valid(p) or not p.enabled or not can_process():
		return
	var id := nearby_interactable(p.camera)
	if id.begins_with("door:"):
		var door: RKDoor=doors[id.trim_prefix("door:")]
		door.toggle()
		update_light_prompt(id)
	elif id!="":
		set_room_light(id,not room_lights[id].on)
		update_light_prompt(id)

func update_light_prompt(id: String) -> void:
	current_switch=id
	if id=="":
		light_prompt.hide()
		return
	var touch := is_instance_valid(resident) and resident.touch_enabled
	var control := "Toca" if touch else ("Y" if not Input.get_connected_joypads().is_empty() else "E")
	if id.begins_with("door:"):
		var door: RKDoor=doors[id.trim_prefix("door:")]
		light_prompt.text="%s · %s puerta de %s" % [control,"Cerrar" if door.target_open else "Abrir",door.title]
	else:
		var data: Dictionary=room_lights[id]
		light_prompt.text="%s · %s luz de %s" % [control,"Apagar" if data.on else "Prender",data.title.to_lower()]
	light_prompt.mouse_filter=Control.MOUSE_FILTER_STOP if touch else Control.MOUSE_FILTER_IGNORE
	light_prompt.show()

func _physics_process(delta: float) -> void:
	if is_lobby:
		return
	for door in doors.values():
		door.update_motion(delta)
	var p := find_resident()
	if not is_instance_valid(p) or not p.enabled:
		update_light_prompt("")
		return
	update_light_prompt(nearby_interactable(p.camera))
	if pending_light_toggle or (not has_meta("mission_interaction_managed") and Input.is_action_just_pressed(LIGHT_ACTION)):
		pending_light_toggle=false
		toggle_nearby_light()

func _process(delta: float) -> void:
	if is_lobby or not is_instance_valid(resident):
		return
	var p := resident.position
	var indoors := absf(p.x)<HALF_WIDTH-0.20 and p.z>REAR_Z+0.20 and p.z<FRONT_Z-0.20
	indoor_blend=move_toward(indoor_blend,1.0 if indoors else 0.0,delta*2.2)
	var env := environment_node.environment
	refresh_local_shadow(p,indoors)
	# Soft twilight outdoors; dimmer interiors, without global fog in a small room.
	env.fog_density=lerpf(0.033,0.006,indoor_blend)
	env.ambient_light_energy=lerpf(0.48,0.26,indoor_blend)
	env.ambient_light_color=Color(0.69,0.77,0.91).lerp(Color(0.85,0.88,0.91),indoor_blend)
	lighting.light_energy=lerpf(0.83,0.19,indoor_blend)
	var beneath:=clampf((-p.y-.40)/1.4,0.0,1.0) if is_instance_valid(basement) else 0.0
	basement_blend=move_toward(basement_blend,beneath,delta*2.5)
	if basement_blend>0.0:
		lighting.light_energy=lerpf(lighting.light_energy,.0,basement_blend)
		env.ambient_light_energy=lerpf(env.ambient_light_energy,.065,basement_blend)
		env.fog_density=lerpf(env.fog_density,.009,basement_blend)

func refresh_local_shadow(p:Vector3,indoors:bool)->void:
	# Medium: one actual nearby shadow-casting light, dynamically chosen.
	# High retains the authored multiple-room budget; low keeps all cheap.
	if render_quality!=1:return
	var id:=""
	if p.y<-1.6:id="sotano"
	elif indoors:
		if p.x<0.0:
			if p.z>=0.0:id="sala"
			elif p.x>-3.45 and p.z<-5.6:id="bano"
			else:id="dormitorio"
		elif p.z>=0.0:id="cocina"
		elif p.z<-5.6:id="bodega"
		else:id="servicio"
	if id==active_shadow_room:return
	if room_lights.has(active_shadow_room):room_lights[active_shadow_room].lights[0].shadow_enabled=false
	active_shadow_room=id
	if room_lights.has(id):room_lights[id].lights[0].shadow_enabled=true

func _notification(what: int) -> void:
	if what==NOTIFICATION_DISABLED:
		pending_light_toggle=false
		if is_instance_valid(light_prompt):
			light_prompt.hide()

func wall_x(a: float,b: float,z: float,color: Color) -> void:
	box(Vector3((a+b)/2,1.52,z),Vector3(b-a,3.04,WALL_THICKNESS),color,true)
	for side in [-1,1]:
		box(Vector3((a+b)*0.5,0.075,z+side*(WALL_THICKNESS*0.5+.018)),Vector3(b-a,.13,.045),Color(.34,.24,.16),false,false)

func wall_z(a: float,b: float,x: float,color: Color) -> void:
	box(Vector3(x,1.52,(a+b)/2),Vector3(WALL_THICKNESS,3.04,b-a),color,true)
	for side in [-1,1]:
		box(Vector3(x+side*(WALL_THICKNESS*0.5+.018),.075,(a+b)*0.5),Vector3(.045,.13,b-a),Color(.34,.24,.16),false,false)

# Height-aware navigation: physical underpasses remain blocked to the player,
# but a rodent fits only if its exact hitbox height and width fit the gap.
func wall_x_hole(a: float,b: float,z: float,mid: float,width: float,height: float,color: Color,id: String) -> void:
	var left:=mid-width*0.5
	var right:=mid+width*0.5
	wall_x(a,left,z,color)
	wall_x(right,b,z,color)
	box(Vector3(mid,(height+3.04)*0.5,z),Vector3(width,3.04-height,WALL_THICKNESS),color,true)
	rat_passages.append({"id":id,"center":Vector3(mid,0,z),"a":Vector3(mid,0,z-0.85),"b":Vector3(mid,0,z+0.85),"width":width,"height":height})
	rodent_hole_arch(Vector3(mid,0,z),width,height,false,color)


func wall_z_hole(a: float,b: float,x: float,mid: float,width: float,height: float,color: Color,id: String) -> void:
	var low:=mid-width*0.5
	var high:=mid+width*0.5
	wall_z(a,low,x,color)
	wall_z(high,b,x,color)
	box(Vector3(x,(height+3.04)*0.5,mid),Vector3(WALL_THICKNESS,3.04-height,width),color,true)
	rat_passages.append({"id":id,"center":Vector3(x,0,mid),"a":Vector3(x-0.85,0,mid),"b":Vector3(x+0.85,0,mid),"width":width,"height":height})
	rodent_hole_arch(Vector3(x,0,mid),width,height,true,color)

# Real arched masonry: the top crown is built from shallow convex
# extrusions matching the curved visible reveal. The throat stays open;
# no dark decal, chipped overlay, false wall or decorative collision.
func rodent_hole_arch(c: Vector3,w: float,h: float,along_z: bool,color: Color) -> void:
	var tangent:=Vector3.BACK if along_z else Vector3.RIGHT
	var normal:=Vector3.RIGHT if along_z else Vector3.BACK
	var depth:=WALL_THICKNESS*.5
	var shoulder:=h*.66
	var sections:=20
	var body:=StaticBody3D.new()
	body.name="RodentArchMasonry"
	body.collision_layer=1;body.collision_mask=0
	add_child(body)
	var masonry:=SurfaceTool.new();masonry.begin(Mesh.PRIMITIVE_TRIANGLES)
	var reveal:=SurfaceTool.new();reveal.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in sections:
		var x0: float=-w*.5+w*float(i)/sections
		var x1: float=-w*.5+w*float(i+1)/sections
		var y0:=shoulder+(h-shoulder)*sqrt(maxf(0,1-pow(2*x0/w,2)))
		var y1:=shoulder+(h-shoulder)*sqrt(maxf(0,1-pow(2*x1/w,2)))
		var low0:=c+tangent*x0+Vector3.UP*y0
		var low1:=c+tangent*x1+Vector3.UP*y1
		var top0:=c+tangent*x0+Vector3.UP*(h+.004)
		var top1:=c+tangent*x1+Vector3.UP*(h+.004)
		var hull:=PackedVector3Array()
		for side in [-1.0,1.0]:
			var shift: Vector3=normal*depth*side
			arch_quad(masonry,low0+shift,low1+shift,top1+shift,top0+shift,normal*side)
			for vertex in [low0,low1,top0,top1]:hull.append(vertex+shift)
		var collision:=CollisionShape3D.new()
		var shape:=ConvexPolygonShape3D.new();shape.points=hull
		collision.shape=shape;body.add_child(collision)
		# Conservative nav strips use the same minimum arch height as the
		# convex slice. The ordinary size-aware AStar grid remains unchanged.
		var center:=c+tangent*((x0+x1)*.5)
		var size:=Vector2(WALL_THICKNESS,x1-x0) if along_z else Vector2(x1-x0,WALL_THICKNESS)
		rat_obstacles.append({"rect":Rect2(Vector2(center.x,center.z)-size*.5,size),"bottom":minf(y0,y1),"top":h})
		var underside: Vector3=(Vector3.UP*(-(x1-x0))+tangent*(y1-y0)).normalized()
		arch_quad(reveal,low0-normal*depth,low1-normal*depth,low1+normal*depth,low0+normal*depth,underside)
	# Match the smooth existing wall surface exactly, using world-triplanar
	# plaster instead of a contrasting white border.
	var wall_mat: StandardMaterial3D=RKHouseMaterials.surface("wall_plaster",.8,Color(.96,.96,.93)).duplicate()
	wall_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	masonry.set_material(wall_mat)
	# Deep shadow only on the true interior surfaces of the opening.
	var inner:=StandardMaterial3D.new()
	inner.albedo_color=Color(.22,.19,.16);inner.roughness=1.0
	inner.cull_mode=BaseMaterial3D.CULL_DISABLED
	reveal.set_material(inner)
	for edge in [-1.0,1.0]:
		var foot: Vector3=c+tangent*(w*.5*edge)
		arch_quad(reveal,foot-normal*depth,foot+normal*depth,foot+normal*depth+Vector3.UP*shoulder,foot-normal*depth+Vector3.UP*shoulder,-tangent*edge)
	var model:=MeshInstance3D.new()
	model.name="RodentArchReveal"
	var mesh:=masonry.commit()
	reveal.commit(mesh)
	model.mesh=mesh
	add_child(model)

func arch_quad(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,n: Vector3) -> void:
	for p in [a,b,c,a,c,d]:
		surface.set_normal(n)
		surface.add_vertex(p)

func rat_clear_at(p: Vector3,rodent_size: float,predict_doors: bool=false) -> bool:
	if is_instance_valid(basement):
		if p.y < -1.60:return basement.clear_at(p,.35*rodent_size,true,.455*rodent_size)
		if basement.is_stair(p,.35*rodent_size):return false
	if absf(p.x)>13.25 or absf(p.z)>12.50:return false
	var radius:=0.30*rodent_size
	var height:=0.455*rodent_size
	var spot:=Vector2(p.x,p.z)
	for obstacle in rat_obstacles:
		if float(obstacle.bottom)>=height+0.015 or float(obstacle.top)<0.015:continue
		if (obstacle.rect as Rect2).grow(radius).has_point(spot):return false
	for value in doors.values():
		var door: RKDoor=value
		if predict_doors:
			var local:=Basis(Vector3.UP,door.closed_y+(door.swing if door.target_open else 0.0)).inverse()*(p-door.global_position)
			if local.x>=-radius and local.x<=door.leaf_width+radius and absf(local.z)<=RKDoor.THICKNESS*0.5+radius:return false
		elif door.blocks_point(p,radius):return false
	return true

func clear_at(p: Vector3, radius: float = 0.42) -> bool:
	if is_instance_valid(basement):
		if p.y < -1.60:return basement.clear_at(p,radius)
		if basement.is_stair(p,radius):return false
	if absf(p.x) > 13.25 or absf(p.z) > 12.50:
		return false
	for r in blocked:
		if r.grow(radius).has_point(Vector2(p.x,p.z)):
			return false
	for door in doors.values():
		if door.blocks_point(p,radius):
			return false
	return true

func spawn_point(away: Vector3, radius: float = 0.5, anywhere: bool = false) -> Vector3:
	for i in 120:
		var p := Vector3(rng.randf_range(-9.9,9.9),0.0,rng.randf_range(-8.3,5.5))
		if anywhere and rng.randf() < 0.25:
			p = Vector3(rng.randf_range(-12.5,12.5),0,rng.randf_range(-12.0,12.0))
		if clear_at(p,radius) and p.distance_to(away) > 3.0:
			return p
	return Vector3(1.5,0,8.5)
