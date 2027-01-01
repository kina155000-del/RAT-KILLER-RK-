extends Node3D

var checks:=0
var failures:=0

func check(ok: bool, message: String) -> void:
	checks+=1
	if ok:
		print("PASS: ",message)
	else:
		failures+=1
		push_error("FAIL: "+message)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	var metadata: Array=JSON.parse_string(FileAccess.get_file_as_string("res://assets/arsenal/arsenal_geometry.json"))
	for item in metadata:
		var id: String=item.id
		var prop:=RKVisuals.weapon(self,id)
		check(prop.get_meta("rk_weapon_asset","")=="res://assets/arsenal/weapon_%s.glb" % id,id+" original GLB loaded; no fallback")
		var primary:=prop.find_child("GripPrimary",true,false) as Node3D
		check(is_instance_valid(primary) and primary.global_position.distance_to(prop.global_position)<0.0001,id+" primary grip exactly pivot")
		var support:=prop.find_child("GripSupport",true,false) as Node3D
		var support_expected: Variant=item.grip_support
		if support_expected==null:
			check(support==null,id+" one grip as authored")
		else:
			check(is_instance_valid(support) and support.global_position.distance_to(Vector3(support_expected[0],support_expected[1],support_expected[2]))<0.0002,id+" support grip exact")
		var meshes:=prop.find_children("*","MeshInstance3D",true,false)
		check(meshes.size()==1,id+" one exterior mesh instance")
		var bounds:=AABB()
		var triangles:=0
		var surfaces:=0
		for m: MeshInstance3D in meshes:
			var a: AABB=(prop.global_transform.affine_inverse()*m.global_transform)*m.get_aabb()
			bounds=a if bounds.size==Vector3.ZERO else bounds.merge(a)
			surfaces+=m.mesh.get_surface_count()
			for i in m.mesh.get_surface_count():
				var arrays:=m.mesh.surface_get_arrays(i)
				var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
				triangles+=indices.size()/3 if not indices.is_empty() else arrays[Mesh.ARRAY_VERTEX].size()/3
		var expected_lo:=Vector3(item.bounds_min_game[0],item.bounds_min_game[1],item.bounds_min_game[2])
		var expected_hi:=Vector3(item.bounds_max_game[0],item.bounds_max_game[1],item.bounds_max_game[2])
		check(bounds.position.distance_to(expected_lo)<0.001 and bounds.end.distance_to(expected_hi)<0.001,id+" bounds exact in Godot coordinate system")
		check(triangles==int(item.triangles) and triangles<6000,id+" triangle count exact "+str(triangles))
		check(surfaces==int(item.material_surfaces) and surfaces<=8,id+" material surface budget exact "+str(surfaces))
		var second:=RKVisuals.weapon(self,id)
		check(second.find_children("*","MeshInstance3D",true,false)[0].mesh==meshes[0].mesh,id+" cached scene shares mesh resource")
		second.free()
		prop.free()
	check(RKVisuals.weapon_scenes().size()==8,"only eight cached production prop scenes")
	print("RK ARSENAL VISUALS ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
