class_name RKHouseMaterials
extends RefCounted
## Shared lightweight authored tiled surfaces, exclusively for the house.
static var cache: Dictionary={}
static func surface(id: String,scale_value: float=1.0,tint: Color=Color.WHITE) -> StandardMaterial3D:
	var key:=id+"|"+str(scale_value)+"|"+str(tint)
	if cache.has(key):return cache[key]
	var m:=StandardMaterial3D.new()
	m.albedo_color=tint
	m.albedo_texture=load("res://assets/house/"+id+".png") as Texture2D
	m.roughness=.70 if id=="oak_floor" else (.56 if id=="tile_floor" else .89)
	var normal_path:="res://assets/house/"+id+"_normal.png"
	if ResourceLoader.exists(normal_path):
		m.normal_enabled=true
		m.normal_texture=load(normal_path) as Texture2D
		m.normal_scale=.64 if id=="oak_floor" else .48
	m.uv1_triplanar=true
	m.uv1_world_triplanar=true
	m.uv1_scale=Vector3.ONE*scale_value
	cache[key]=m
	return m

static func contact() -> StandardMaterial3D:
	if cache.has("contact"):return cache.contact
	var m:=StandardMaterial3D.new()
	m.albedo_texture=load("res://assets/house/contact_shadow.png") as Texture2D
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
	cache.contact=m
	return m

static func wear()->StandardMaterial3D:
	if cache.has("wear"):return cache.wear
	var m:=StandardMaterial3D.new()
	m.albedo_texture=load("res://assets/house/floor_wear.png") as Texture2D
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.roughness=.98
	cache.wear=m
	return m
