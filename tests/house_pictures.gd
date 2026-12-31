extends Node
var checks:=0
var failures:=0
func verify(ok:bool,msg:String)->void:
	checks+=1
	if ok:print("PASS ",msg)
	else:failures+=1;push_error("FAIL: "+msg)
func _ready()->void:call_deferred("run")
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	var house:=RKHouse.new()
	add_child(house)
	house.build(false,1)
	await get_tree().physics_frame
	await get_tree().physics_frame
	verify(house.picture_records.size()==23,"23 original picture/print placements on real objects")
	var used:Dictionary={}
	var sources:Array[Dictionary]=[]
	var all_mounted:=true
	var all_separate:=true
	var world:=house.get_world_3d().direct_space_state
	for item:Dictionary in house.picture_records:
		var mesh:MeshInstance3D=item.node
		var mat:=mesh.material_override as StandardMaterial3D
		var tex:=mat.albedo_texture if mat!=null else null
		var normal:Vector3=item.normal
		var front:Vector3=item.front
		var surface:Vector3=item.surface
		var actual:=mesh.global_basis.z.normalized()
		verify(is_instance_valid(tex) and tex.resource_path.ends_with(item.texture+".png") and tex.get_width()==354 and tex.get_height()==354 and mesh.mesh is QuadMesh and actual.dot(normal)>.999 and mesh.layers==item.layer,"actual original PNG surface "+item.id)
		used[item.texture]=true
		if item.kind in ["frame","existing","paper"]:
			sources.append(item)
			var q:=PhysicsRayQueryParameters3D.create(front+normal*.10,surface-normal*.15,1)
			var hit:=world.intersect_ray(q)
			var mounted:=not hit.is_empty()
			if mounted:mounted=front.distance_to(hit.position)<.30
			if not mounted:print("MOUNT_NOT_ON_WALL ",item.id," ",surface," front=",front," hit=",hit)
			all_mounted=all_mounted and mounted
		else:
			# Covers and labels remain within the declared furniture surface;
			# they are not physics objects and do not modify player/rat nav.
			verify(mesh.get_parent().find_children("*","CollisionObject3D",true,false).is_empty(),"no new pickup or obstacle "+item.id)
	for i in sources.size():
		var a:Dictionary=sources[i]
		var an:Vector3=a.normal
		var ar:=Vector3.UP.cross(an).normalized()
		for j in range(i+1,sources.size()):
			var b:Dictionary=sources[j]
			var bn:Vector3=b.normal
			var delta:Vector3=b.surface-a.surface
			if an.dot(bn)<.999 or absf(delta.dot(an))>.12:continue
			var ad:Vector2=a.outer
			var bd:Vector2=b.outer
			if absf(delta.dot(ar))<(ad.x+bd.x)*.5-.01 and absf(delta.y)<(ad.y+bd.y)*.5-.01:
				print("PICTURE_OVERLAP ",a.id," ",b.id)
				all_separate=false
	verify(used.size()==12,"all 12 distinct generated art PNGs are used")
	verify(all_mounted,"all wall artwork actually mounts on solid wall")
	verify(all_separate,"no intersecting frames on same wall surface")
	verify(house.furniture_geometry.size()==64 and house.doors.size()==9 and house.rat_passages.size()==4,"approved geometry and gameplay layout unchanged")
	# Actual evaluated Blender vertices must sit on each declared real tabletop.
	var support_path:="res://assets/house/ambient_support.json"
	var support_data:Variant=JSON.parse_string(FileAccess.get_file_as_string(support_path))
	verify(support_data is Array and support_data.size()==33,"ambient surface checks exported from evaluated meshes")
	if support_data is Array:
		for entry:Dictionary in support_data:
			var lo:=RKHouseLayout.vec(entry.lo);var hi:=RKHouseLayout.vec(entry.hi)
			var u:Array=entry.surface
			var grounded:=absf(lo.y-float(u[1]))<.012
			var fits:=lo.x>=float(u[0])-float(u[3])*.5-.002 and hi.x<=float(u[0])+float(u[3])*.5+.002 and lo.z>=float(u[2])-float(u[4])*.5-.002 and hi.z<=float(u[2])+float(u[4])*.5+.002
			verify(grounded and fits,"evaluated ambient geometry supported "+entry.id)
			if entry.id=="lampara_escritorio":
				var c:Vector3=(lo+hi)*.5
				var q:=PhysicsRayQueryParameters3D.create(Vector3(c.x,.80,c.z),Vector3(c.x,.68,c.z),1)
				var hit:=world.intersect_ray(q)
				verify(not hit.is_empty() and hit.collider.get_meta("furniture_id","")=="escritorio" and absf(hit.position.y-.76)<.01,"desk lamp rests directly on physical desktop, no floating")
	# A single external 1024px atlas is shared by printed spine/cover meshes.
	# Inspect actual GLB-loaded mesh materials, not dummy texture references.
	var books_model_count:=0
	var atlas_paths:Dictionary={}
	var pages_count:=0
	var lava_count:=0
	for room_name in ["sala","dormitorio","invitados","bodega"]:
		var models:=house.get_node("RK_Furniture_Art/Art_rebuild_"+room_name)
		var room_has_print:=false
		for child:MeshInstance3D in models.find_children("*","MeshInstance3D",true,false):
			for i in child.mesh.get_surface_count():
				var mat:=child.mesh.surface_get_material(i) as StandardMaterial3D
				if not is_instance_valid(mat):continue
				if mat.resource_name.contains("Printed collector"):
					var tex:=mat.albedo_texture
					if is_instance_valid(tex):
						atlas_paths[tex.resource_path]=true
						room_has_print=room_has_print or (tex.get_width()==1024 and tex.get_height()==1024 and child.mesh.surface_get_arrays(i)[Mesh.ARRAY_TEX_UV]!=null)
				if mat.resource_name.contains("Book pages ivory"):pages_count+=1
				if mat.resource_name.contains("Glowing amber lava"):lava_count+=1
		if room_has_print:books_model_count+=1
	verify(books_model_count==4 and atlas_paths.size()==1,"four imported book collections share one printed cover/spine atlas")
	verify(pages_count>=4,"bound ivory page blocks exist in every book room")
	verify(lava_count==3,"three assembled shelf lava lamps have real glowing wax")
	var lower:=0
	for item in house.picture_records:
		if item.layer==2:lower+=1
	verify(lower==3,"lower-storey art receives only lower-storey lighting")
	var geo:Dictionary={}
	for item in house.furniture_geometry:geo[item.id]=item
	var f:Dictionary=geo["cuadro_bodega"];var rack:Dictionary=geo["perchero_bodega"]
	verify(float(f.lo[1])>float(rack.hi[1])+.10,"stair-vestibule frame is physically above all coat hooks")
	var g:Dictionary=geo["cuadro_invitados"]
	var door:RKDoor=house.doors.invitados
	var jamb_inner:=door.position.x+door.leaf_width+.085
	verify(float(g.lo[0])>jamb_inner+.01 and float(g.hi[0])<-5.90,"guest picture clears door trim and adjacent wall")
	print("RK HOUSE PICTURES ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
