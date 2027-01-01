class_name RKHouse
extends Node3D

var blocked: Array[Rect2] = []
# Navigation distinguishes true floor-level obstacles from overhead furniture.
var rat_obstacles: Array[Dictionary]=[]
var rat_obstacle_index:=RKSpatialRectIndex.new()
var blocked_index:=RKSpatialRectIndex.new()
var rat_passages: Array[Dictionary]=[]
var rat_hideouts: Array[Dictionary]=[]
var upper_perches: Array[Dictionary]=[]
var furniture_geometry: Array=[]
var picture_records:Array[Dictionary]=[]
var windows: Array[Dictionary]=[]
var curtains: Dictionary={}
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
var navigation_doors:Array[RKDoor]=[]
var door_footprints:Array[Rect2]=[]
var door_index:=RKSpatialRectIndex.new()
var light_prompt: Button
var current_switch := ""
var interaction_guard: Callable
var pending_light_toggle := false
var resident: RKPlayer
var indoor_blend := 0.0
var is_lobby := false
var render_quality:=1
var active_shadow_room:=""
var shadow_policy:=""
var original_shadow_lights:Dictionary={}
var architecture_batches:RKStaticBatches
var rat_batches:RKDistantRatBatches
const LIGHT_ACTION := "rk_light_switch"
const SWITCH_REACH := 2.15
# Broad window fabric is reachable over fixed furniture and stair rails,
# but the same exact pointer ray, indoor-side and occlusion checks apply.
const CURTAIN_REACH := 2.85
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
	var layout:=RKHouseLayout.new(self)
	layout.floors()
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
	layout.shell()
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
	var decor:=RKHouseDecor.new(self,quality)
	decor.street(RKBasement.APERTURE if not lobby else Rect2())
	layout.furnishing(decor)
	layout.exterior_details(decor)
	decor.finish()
	var pictures:=RKHousePictures.new(self,1)
	pictures.upper()
	picture_records.append_array(pictures.records)
	# Trees and garden border are arranged outside the actual paved routes.
	for p in [Vector3(-12.0,0.0,2.7),Vector3(12.0,0.0,-4.2),Vector3(-12.0,0.0,-9.3)]:
		RKVisuals.shape(self,"cylinder",p+Vector3(0,1.15,0),Vector3(0.40,2.3,0.40),wood)
		RKVisuals.shape(self,"sphere",p+Vector3(0,2.75,0),Vector3(3,2.6,3),Color(0.28,0.43,0.25))
		collider(p+Vector3(0,.6,0),Vector3(.55,1.2,.55))
	layout.lights()
	if not lobby:add_stair_sconce("bodega",Vector3(10.15,1.92,RKBasement.STAIR_Z),1)
	if not lobby:
		basement=RKBasement.new()
		add_child(basement)
		basement.build(quality)
		var cellar_pictures:=RKHousePictures.new(basement,2)
		cellar_pictures.lower()
		picture_records.append_array(cellar_pictures.records)
		add_room_light("sotano","Sótano",Vector3(5.3,-.73,-4.65),Vector3(9.95,-1.90,-4.15),Vector3.LEFT)
		add_basement_fixture(Vector3(5.3,-.73,2.50))
		add_stair_sconce("sotano",Vector3(9.98,-1.08,RKBasement.STAIR_Z),2)
	var mutable:Array=[]
	for circuit in room_lights.values():mutable.append_array(circuit.fixtures)
	architecture_batches=RKStaticBatches.new()
	architecture_batches.build(self,mutable)
	if not lobby:
		rat_batches=RKDistantRatBatches.new()
		rat_batches.setup(self)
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
	navigation_doors.append(door)
	# The square encloses the entire swing, including maximum small-query
	# expansion. Actual pose/leaf clearance is still tested below.
	var reach:=door.leaf_width+RKDoor.THICKNESS*.5+.6
	var hinge:=Vector2(center.x,center.z)
	door_footprints.append(Rect2(hinge-Vector2.ONE*reach,Vector2.ONE*reach*2.0))

func floor_section(pos:Vector3,size:Vector3,color:Color,collision:bool,material_key:String="") -> void:
	var footprint:=Rect2(Vector2(pos.x-size.x*.5,pos.z-size.z*.5),Vector2(size.x,size.z))
	if is_lobby or not footprint.intersects(RKBasement.APERTURE):
		var surface:=box(pos,size,color,collision,false)
		if not material_key.is_empty():surface.material_override=RKHouseMaterials.surface(material_key,.65)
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

func add_hall_fixture(fixture:Vector3)->void:
	var base:=box(fixture+Vector3(0,.08,0),Vector3(.58,.12,.58),Color(.25,.29,.29),false,false)
	base.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow:=box(fixture,Vector3(.47,.12,.47),LAMP_ON,false,false)
	glow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lamp:=OmniLight3D.new()
	lamp.name="Luz_pasillo_aux"
	lamp.position=fixture-Vector3(0,.20,0)
	lamp.light_cull_mask=1
	lamp.light_color=Color(.99,.89,.73)
	lamp.light_energy=1.55
	lamp.omni_range=4.5
	lamp.omni_attenuation=1.5
	lamp.shadow_enabled=false
	add_child(lamp)
	room_lights.pasillo.lights.append(lamp)
	room_lights.pasillo.fixtures.append(glow)
	set_room_light("pasillo",room_lights.pasillo.on)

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
	# Draw the real fabric along the existing window: no added collision or
	# second interaction system.
	var curtain:=RKCurtain.new()
	add_child(curtain)
	curtain.setup(id,origin,width,height,normal,render_quality)
	curtains[id]=curtain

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

func nearby_curtain(camera:Camera3D)->String:
	if not is_instance_valid(camera):return ""
	var start:=camera.global_position
	var forward:Vector3=-camera.global_basis.z
	var shortest:=CURTAIN_REACH+.001
	var chosen:=""
	for id in curtains:
		var curtain:RKCurtain=curtains[id]
		var t:=curtain.aim_distance(start,forward,CURTAIN_REACH)
		if t<0.0 or t>=shortest:continue
		var query:=PhysicsRayQueryParameters3D.create(start,start+forward*t,1)
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():continue
		shortest=t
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
	var switch_id:=nearby_switch(camera)
	if switch_id!="":return switch_id
	var curtain_id:=nearby_curtain(camera)
	return "curtain:"+curtain_id if curtain_id!="" else ""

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
	elif id.begins_with("curtain:"):
		var curtain:RKCurtain=curtains[id.trim_prefix("curtain:")]
		curtain.toggle()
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
	var control := "Toca" if touch else RKInputBindings.label_for(Profile.controls,"interact","gamepad" if not Input.get_connected_joypads().is_empty() else "keyboard")
	if id.begins_with("door:"):
		var door: RKDoor=doors[id.trim_prefix("door:")]
		light_prompt.text="%s · %s puerta de %s" % [control,"Cerrar" if door.target_open else "Abrir",door.title]
	elif id.begins_with("curtain:"):
		var curtain:RKCurtain=curtains[id.trim_prefix("curtain:")]
		light_prompt.text="%s · %s cortinas" % [control,"Cerrar" if curtain.target_open else "Abrir"]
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
	for curtain in curtains.values():
		curtain.update_motion(delta)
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
	var old_indoor:=indoor_blend
	var old_basement:=basement_blend
	indoor_blend=move_toward(indoor_blend,1.0 if indoors else 0.0,delta*2.2)
	var beneath:=clampf((-p.y-.40)/1.4,0.0,1.0) if is_instance_valid(basement) else 0.0
	basement_blend=move_toward(basement_blend,beneath,delta*2.5)
	var env := environment_node.environment
	refresh_local_shadow(p,indoors)
	if old_indoor==indoor_blend and old_basement==basement_blend:return
	# Soft twilight outdoors; dimmer interiors, without global fog in a small room.
	env.fog_density=lerpf(0.033,0.006,indoor_blend)
	env.ambient_light_energy=lerpf(0.48,0.26,indoor_blend)
	env.ambient_light_color=Color(0.69,0.77,0.91).lerp(Color(0.85,0.88,0.91),indoor_blend)
	lighting.light_energy=lerpf(0.83,0.19,indoor_blend)
	if basement_blend>0.0:
		lighting.light_energy=lerpf(lighting.light_energy,.0,basement_blend)
		env.ambient_light_energy=lerpf(env.ambient_light_energy,.065,basement_blend)
		env.fog_density=lerpf(env.fog_density,.009,basement_blend)

func refresh_local_shadow(p:Vector3,indoors:bool)->void:
	# Keep the sun outdoors and one relevant local shadow indoors in optimized
	# mode. All fixtures retain light/color/emission and the high-quality
	# authored shadow budget is recoverable without rebuilding the house.
	if render_quality==0:return
	var id:=""
	if p.y<-1.6:id="sotano"
	elif indoors:id=RKHouseLayout.room_at(p)
	var policy:="local" if Profile.performance_mode or render_quality==1 else "authored"
	if policy==shadow_policy and id==active_shadow_room:return
	if original_shadow_lights.is_empty():
		for circuit in room_lights.values():
			for lamp in circuit.lights:original_shadow_lights[lamp]=lamp.shadow_enabled
	for room in room_lights:
		var lamps:Array=room_lights[room].lights
		for i in lamps.size():
			var lamp:Light3D=lamps[i]
			lamp.shadow_enabled=(room==id and i==0) if policy=="local" else original_shadow_lights.get(lamp,false)
	shadow_policy=policy
	active_shadow_room=id
	lighting.shadow_enabled=not (Profile.performance_mode and indoors and id!="")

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
			# Only the visual cap is slightly proud of the wall. Keep the
			# collision hull exact and stop its visible face at the header.
			var front_shift:Vector3=shift+normal*side*.0015
			arch_quad(masonry,low0+front_shift,low1+front_shift,top1+front_shift-Vector3.UP*.004,top0+front_shift-Vector3.UP*.004,normal*side)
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
	var wash:=Color(.94,.93,.89)
	if color==Color(.66,.67,.61):wash=Color(.87,.90,.90)
	elif c.x<-.20 and c.z<-.2:wash=Color(.94,.88,.81)
	elif c.x>.20 and c.z<-.2:wash=Color(.86,.91,.90)
	var wall_mat: StandardMaterial3D=RKHouseMaterials.surface("wall_plaster",.8,wash).duplicate()
	wall_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	masonry.set_material(wall_mat)
	# Deep shadow only on the true interior surfaces of the opening.
	var inner:=StandardMaterial3D.new()
	inner.albedo_color=Color(.22,.19,.16);inner.roughness=1.0
	inner.cull_mode=BaseMaterial3D.CULL_DISABLED
	reveal.set_material(inner)
	for edge in [-1.0,1.0]:
		var foot: Vector3=c+tangent*(w*.5*edge-edge*.0025)
		arch_quad(reveal,foot-normal*depth,foot+normal*depth,foot+normal*depth+Vector3.UP*shoulder,foot-normal*depth+Vector3.UP*shoulder,-tangent*edge)
	var model:=MeshInstance3D.new()
	model.name="RodentArchReveal"
	var mesh:=masonry.commit()
	reveal.commit(mesh)
	model.mesh=mesh
	add_child(model)

func arch_quad(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,n: Vector3) -> void:
	# Godot expects clockwise front faces. Consistent winding avoids
	# back-face normal flipping on the two masonry faces and jambs.
	var corners:Array[Vector3]=[a,b,c,a,c,d]
	if (b-a).cross(c-a).dot(n)>0.0:corners=[a,c,b,a,d,c]
	for p in corners:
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
	for i in rat_obstacle_index.candidates(rat_obstacles,spot,radius,"rect"):
		var obstacle:Dictionary=rat_obstacles[i]
		if float(obstacle.bottom)>=height+0.015 or float(obstacle.top)<0.015:continue
		if (obstacle.rect as Rect2).grow(radius).has_point(spot):return false
	for i in door_index.candidates(door_footprints,spot,radius if radius<=.6 else 2.0):
		var door:RKDoor=navigation_doors[i]
		if Profile.performance_mode and not door.near_footprint(p,radius):continue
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
	var spot:=Vector2(p.x,p.z)
	for i in blocked_index.candidates(blocked,spot,radius):
		if blocked[i].grow(radius).has_point(spot):
			return false
	for i in door_index.candidates(door_footprints,spot,radius if radius<=.6 else 2.0):
		var door:RKDoor=navigation_doors[i]
		if Profile.performance_mode and not door.near_footprint(p,radius):continue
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
