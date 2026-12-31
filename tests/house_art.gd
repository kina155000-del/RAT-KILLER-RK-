extends Node
const Mission=preload("res://tests/mission_helper.gd")
var game: Node
var checks:=0
var failures:=0
func ck(ok: bool,msg: String) -> void:
	checks+=1
	if ok:print("PASS: ",msg)
	else:
		failures+=1
		push_error("FAIL: "+msg)
func _ready() -> void:call_deferred("run")
func verify(stage: RKHouse,quality: int) -> void:
	var art:=stage.get_node_or_null("RK_Furniture_Art")
	ck(is_instance_valid(art) and art.get_child_count()==10,"seven actual imported room and dressing art scenes quality "+str(quality))
	if not is_instance_valid(art):return
	var triangles:=0
	var surfaces:=0
	var shadow_major:=0
	var shadow_wrong:=0
	for name in ["rebuild_sala","rebuild_cocina","rebuild_dormitorio","rebuild_invitados","rebuild_bano","rebuild_servicio","rebuild_bodega","rebuild_pasillo","rebuild_patio","rebuild_jardin"]:
		var room:=art.get_node_or_null("Art_"+name)
		ck(is_instance_valid(room) and room.find_children("*","MeshInstance3D",true,false).size()>3,"actual custom GLB geometry "+name)
		if not is_instance_valid(room):continue
		for child in room.find_children("*","MeshInstance3D",true,false):
			var mesh: MeshInstance3D=child
			for j in mesh.mesh.get_surface_count():
				surfaces+=1
				var arrays:=mesh.mesh.surface_get_arrays(j)
				var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
				triangles+=floori(float(indices.size())/3.0) if not indices.is_empty() else floori(float((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())/3.0)
			if mesh.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				if mesh.name.begins_with("Shadow_") and quality>=1:shadow_major+=1
				else:shadow_wrong+=1
	print("RK ART GEOMETRY quality=",quality," triangles=",triangles," surfaces=",surfaces," shadow_major=",shadow_major)
	ck(triangles>=90000 and triangles<300000 and surfaces<=260,"bounded authored geometry and material batches")
	ck(shadow_wrong==0 and (shadow_major>0 if quality>=1 else shadow_major==0),"only major custom furniture shadows on medium, none on low")
	var legacy:=stage.get_node_or_null("DecoracionEstatica")
	var duplicates:=0
	for child in legacy.get_children():
		if child.name.begins_with("Sala") or child.name.begins_with("Cocina") or child.name.begins_with("Dormitorio") or child.name.begins_with("Servicio") or child.name.begins_with("Bodega") or child.name.begins_with("Jardin"):duplicates+=1
	ck(duplicates==0,"old furniture not drawn alongside new models")
	ck(legacy.has_node("FurnitureContactShadows"),"one instanced soft furniture contact-shadow batch")
	for id in ["oak_floor","tile_floor","concrete_floor","wall_plaster","roof_slate","garden_grass"]:
		ck(is_instance_valid(RKHouseMaterials.surface(id).albedo_texture),"original textured house surface "+id)
	for id in ["oak_floor","tile_floor","concrete_floor","wall_plaster"]:
		var mat:=RKHouseMaterials.surface(id)
		ck(mat.normal_enabled and is_instance_valid(mat.normal_texture) and mat.albedo_texture.get_width()>=512,"high-resolution diffuse and normal map "+id)
func run() -> void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_art_qa"):
		get_tree().quit(2);return
	Profile.quality=1
	game=load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	# Medium-detail art is validated on the actual map, not the fast menu facade.
	var medium:=RKHouse.new()
	add_child(medium)
	medium.build(false,1)
	verify(medium,1)
	medium.queue_free()
	await get_tree().process_frame
	Profile.quality=0
	game.start_match()
	await Mission.arrival(game)
	verify(game.stage,0)
	ck(game.stage.windows.size()==10 and game.stage.room_lights.size()==(9 if game.stage.is_lobby else 10) and game.stage.rat_passages.size()==4,"window, switch, hole topology maintained")
	ck(is_equal_approx(float(game.stage.rat_hideouts[0].height),0.44),"real lowered bed clearance unchanged")
	await Mission.depart(game)
	print("RK HOUSE ART ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
