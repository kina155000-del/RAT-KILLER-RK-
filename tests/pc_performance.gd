extends Node3D

var checks:=0
var failures:=0
func _ready()->void:call_deferred("run")
func check(ok:bool,what:String)->void:
	checks+=1
	if ok:print("PASS ",what)
	else:
		failures+=1
		push_error("FAIL: "+what)

func geometry(root:Node3D)->Vector3i:
	var surfaces:=0
	var tris:=0
	var pieces:=0
	for n in root.find_children("*","MeshInstance3D",true,false):
		var m:MeshInstance3D=n
		if m.mesh==null:continue
		pieces+=1
		for i in m.mesh.get_surface_count():
			surfaces+=1
			var a:=m.mesh.surface_get_arrays(i)
			var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
			var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			tris+=int((ids.size() if not ids.is_empty() else verts.size())/3.0)
	return Vector3i(surfaces,tris,pieces)

func material_triangles(root:Node3D)->Dictionary:
	var result:Dictionary={}
	for n in root.find_children("*","MeshInstance3D",true,false):
		var m:MeshInstance3D=n
		for i in m.mesh.get_surface_count():
			var mat:=m.get_active_material(i)
			var key:=mat.get_instance_id() if mat!=null else 0
			var a:=m.mesh.surface_get_arrays(i)
			var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
			result[key]=int(result.get(key,0))+int((indices.size() if not indices.is_empty() else a[Mesh.ARRAY_VERTEX].size())/3.0)
	return result

func signature_entry(tx:Transform3D,kind:String,color:Color)->String:
	return str(tx)+"|"+kind+"|"+color.to_html()

func make_decor(optimized:bool)->Dictionary:
	Profile.performance_mode=optimized
	var root:=Node3D.new()
	add_child(root)
	var decor:=RKHouseDecor.new()
	decor.configure(root,1)
	decor.street(RKBasement.aperture())
	decor.furnishing_details()
	decor.garden()
	var source:Array[String]=[]
	for data in decor.batches.values():
		for i in data.transforms.size():
			source.append(signature_entry(data.transforms[i],data.kind,data.colors[i]))
	source.sort()
	decor.finish()
	var actual_count:=0
	var actual:Dictionary={}
	for n in root.get_node("DecoracionEstatica").get_children():
		if not n is MultiMeshInstance3D:continue
		var mm:MultiMesh=n.multimesh
		actual_count+=mm.instance_count
		if DisplayServer.get_name()=="headless":continue
		for i in mm.instance_count:
			var color:Color=mm.get_instance_color(i) if mm.use_colors else n.material_override.albedo_color
			var key:=str(mm.get_instance_transform(i))+"|"+mm.mesh.get_class()
			if not actual.has(key):actual[key]=[]
			actual[key].append(color)
	return {"root":root,"source":source,"count":actual_count,"actual":actual}

func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=1
	var full_surfaces:=0
	var far_surfaces:=0
	var full_triangles:=0
	var far_triangles:=0
	var all_equivalent:=true
	var all_shared:=true
	for id in RKRules.species():
		var full:=RKVisuals.rat_model(id,false)
		var lite:=RKVisuals.rat_model(id,true)
		var distant:=RKVisuals.rat_distant_model(id)
		var reused:=RKVisuals.rat_distant_model(id)
		var f:=geometry(full)
		var l:=geometry(lite)
		var d:=geometry(distant)
		full_surfaces+=f.x
		far_surfaces+=d.x
		full_triangles+=f.y
		far_triangles+=d.y
		all_equivalent=all_equivalent and l.y==d.y and d.x<l.x and d.z==1 and material_triangles(lite)==material_triangles(distant)
		all_shared=all_shared and distant.get_child(0).mesh==reused.get_child(0).mesh
		print("RK LOD ",id," full=",f," lite=",l," baked=",d)
		full.free();lite.free();distant.free();reused.free()
	check(all_equivalent,"all seven distant rigs preserve every lite triangle and material, consolidating surfaces")
	check(all_shared,"one cached baked mesh per species")
	check(far_surfaces<full_surfaces*.60 and far_triangles<full_triangles*.65,"substantial reductions in potential rat submissions and triangles")
	print("RK PC VISUALS surfaces_full=",full_surfaces," surfaces_far=",far_surfaces," tris_full=",full_triangles," tris_far=",far_triangles)
	var baseline:=make_decor(false)
	var optimized:=make_decor(true)
	var before:int=baseline.root.get_node("DecoracionEstatica").get_child_count()
	var after:int=optimized.root.get_node("DecoracionEstatica").get_child_count()
	# Dummy headless RenderingServer does not return instance transforms.
	# Always compare authored records/counts; a real rendering backend also
	# checks the submitted instance transform/material colour readback.
	var same:bool=baseline.source==optimized.source and baseline.count==optimized.count and baseline.count==baseline.source.size()
	if DisplayServer.get_name()!="headless":
		same=same and baseline.actual.size()==optimized.actual.size()
		for key in baseline.actual:
			if not optimized.actual.has(key):
				same=false
				continue
			var colors:Array=optimized.actual[key].duplicate()
			for c in baseline.actual[key]:
				var match_index:=-1
				for i in colors.size():
					var d:Color=colors[i]
					if absf(c.r-d.r)<.012 and absf(c.g-d.g)<.012 and absf(c.b-d.b)<.012:
						match_index=i
						break
				if match_index<0:same=false
				else:colors.remove_at(match_index)
			if not colors.is_empty():same=false
	check(same,"decor retains every transform, primitive and instance colour")
	check(after<before*.65,"static decor substantially reduces material batches")
	print("RK PC DECOR batches_before=",before," batches_after=",after," instances=",baseline.count)
	baseline.root.free();optimized.root.free()
	Profile.performance_mode=false
	var old_stage:=RKHouse.new()
	add_child(old_stage)
	old_stage.build(false,1)
	var map_before:=old_stage.get_node("DecoracionEstatica").get_child_count()+old_stage.basement.get_node("DecoracionEstatica").get_child_count()
	old_stage.free()
	Profile.performance_mode=true
	var stage:=RKHouse.new()
	add_child(stage)
	stage.build(false,1)
	var map_after:=stage.get_node("DecoracionEstatica").get_child_count()+stage.basement.get_node("DecoracionEstatica").get_child_count()
	check(map_after<map_before,"complete mission map has fewer static decor submissions")
	print("RK PC MAP decor_before=",map_before," decor_after=",map_after)
	var target:=Node3D.new()
	add_child(target)
	target.position=Vector3(0,0,8)
	var rat:=RKRat.new()
	add_child(rat)
	rat.position=Vector3(0,0,-5)
	rat.setup("common",stage,target,1.0,true)
	rat.set_physics_process(false)
	var hp:=rat.hp
	var hitbox:BoxShape3D
	for n in rat.get_children():
		if n is CollisionShape3D:hitbox=n.shape
	var box_size:=hitbox.size
	check(rat.visual_lod==2 and rat.legs.is_empty() and rat.collision_layer==4,"distant live rat uses baked mesh but retains hitbox")
	target.position=rat.position+Vector3(0,0,3)
	rat.lod_clock=0
	rat.refresh_visual_lod(1)
	check(rat.visual_lod==0 and rat.legs.size()==4 and is_instance_valid(rat.head),"approaching restores original articulated rig")
	target.position=rat.position+Vector3(0,0,5)
	check(rat.desired_visual_lod(0)==0 and rat.desired_visual_lod(1)==1,"hysteresis prevents switching at boundary")
	target.position=rat.position+Vector3(0,0,15)
	rat.lod_clock=0
	rat.refresh_visual_lod(1)
	check(rat.visual_lod==2 and rat.hp==hp and hitbox.size==box_size and rat.collision_layer==4,"distance changes never alter stats or physical shape")
	Profile.performance_mode=false
	rat.lod_clock=0
	rat.refresh_visual_lod(1)
	check(rat.visual_lod==0,"turning off optimization restores authored graphics")
	Profile.performance_mode=true
	rat.lod_clock=0
	rat.refresh_visual_lod(1)
	rat.retained=true
	rat.hit(999,"pistol")
	check(rat.dead and rat.visual_lod==1 and rat.legs.size()==4 and is_instance_valid(rat.head),"elimination restores exterior articulated rig before effects")
	var raw:Dictionary =Profile._defaults()
	raw.render_percent=80
	raw.vsync_enabled=false
	raw.performance_overlay=true
	Profile._apply(raw)
	var snap:Dictionary =Profile._snapshot()
	check(snap.render_percent==80 and not snap.vsync_enabled and snap.performance_overlay,"performance preferences round trip")
	print("RK PC PERFORMANCE ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
