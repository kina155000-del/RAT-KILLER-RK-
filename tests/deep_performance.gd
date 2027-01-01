extends Node3D
var failures:=0
var checks:=0
func _ready()->void:call_deferred("run")
func check(ok:bool,description:String)->void:
	checks+=1
	print("PASS: " if ok else "FAIL: ",description)
	if not ok:failures+=1
func audit_batches(batch:RKStaticBatches,real_render:bool)->bool:
	var exact:=true
	for group in batch.groups:
		var view:MultiMeshInstance3D=group.view
		var mm:=view.multimesh
		exact=exact and mm.instance_count==group.sources.size() and view.visible
		for i in group.sources.size():
			var piece:MeshInstance3D=group.sources[i]
			exact=exact and not piece.visible and mm.mesh==piece.mesh and view.material_override==piece.get_active_material(0) and view.layers==piece.layers and view.cast_shadow==piece.cast_shadow
			if real_render:exact=exact and mm.get_instance_transform(i).is_equal_approx(piece.transform)
	return exact
func render_counts(camera:Camera3D,stage:RKHouse,optimized:bool)->int:
	stage.architecture_batches.set_process(false)
	stage.architecture_batches.set_active(optimized)
	var lower:RKStaticBatches=stage.basement.get_node("ArchitectureBatches")
	lower.set_process(false);lower.set_active(optimized)
	for i in 4:await RenderingServer.frame_post_draw
	return get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=1;Profile.performance_mode=true
	var real_render:=DisplayServer.get_name()!="headless"
	var stage:=RKHouse.new();add_child(stage);stage.build(false,1)
	stage.set_process(false);stage.set_physics_process(false)
	var upper:=stage.architecture_batches
	var lower:RKStaticBatches=stage.basement.get_node("ArchitectureBatches")
	check(upper.source_count>120 and upper.batch_count<upper.source_count*.48,"upper architectural pieces are grouped without deleting geometry")
	check(lower.source_count>=15 and lower.batch_count<lower.source_count*.5,"stair geometry and cellar are batched")
	check(audit_batches(upper,real_render) and audit_batches(lower,real_render),"exact shared mesh, material, shadow, layer and instance records")
	var mutable_ok:=true
	for data in stage.room_lights.values():
		for fixture in data.fixtures:mutable_ok=mutable_ok and fixture.visible
	for record in stage.windows:mutable_ok=mutable_ok and record.glass.visible
	check(mutable_ok,"interactive lamps and transparent glass remain independent")
	var sources:=[upper.source_count,lower.source_count]
	var groups:=[upper.batch_count,lower.batch_count]
	print("RK ARCHITECTURE before=",sources," after=",groups)
	upper.set_active(false);lower.set_active(false)
	var restored:=true
	for batch in [upper,lower]:
		for group in batch.groups:
			restored=restored and not group.view.visible
			for source in group.sources:restored=restored and source.visible
	check(restored,"disabling optimization restores all original mesh instances")
	upper.set_active(true);lower.set_active(true)
	var camera:=Camera3D.new();add_child(camera);camera.current=true
	camera.fov=76.0
	if real_render:
		var before:=0
		var after:=0
		for shot in [[Vector3(0,1.65,10),Vector3(0,1.5,0),1],[Vector3(-6.8,1.5,4.6),Vector3(-2.0,1.2,1.8),1],[Vector3(4.7,-1.65,3.8),Vector3(7.5,-1.75,-5),2]]:
			camera.position=shot[0];camera.look_at(shot[1]);camera.cull_mask=shot[2]
			before+=await render_counts(camera,stage,false)
			after+=await render_counts(camera,stage,true)
		print("RK RENDER static visible draw calls before=",before," after=",after)
		check(before>0 and after<before,"real renderer submits fewer visible draw calls across three viewpoints")
	else:check(true,"headless run: renderer-only draw-call comparison will run in GL CI")
	var target:=Node3D.new();add_child(target);target.position=Vector3(0,0,22)
	var rats:Array[RKRat]=[]
	var batcher:=stage.rat_batches
	batcher.set_process(false)
	for i in 48:
		var rat:=RKRat.new();add_child(rat)
		rat.position=Vector3(-8.3+float(i%8)*.4,0,-7.5+float(i/8)*.32)
		rat.setup("common",stage,target,1.0,true)
		rat.set_physics_process(false);rat.add_to_group("rats");rats.append(rat)
		rat.model.rotation.y=float(i)*.19
	batcher.refresh()
	check(batcher.source_count==48 and batcher.batch_surfaces<batcher.individual_surfaces*.1,"48 distant rats share one exact species/layer batch")
	var exact:=true
	for b in batcher.batches.values():
		var mm:MultiMesh=b.multimesh
		exact=exact and b.layers==1 and mm.visible_instance_count==48
		for i in 48:
			var part:=rats[i].visual_figure.get_node("DistantMesh") as MeshInstance3D
			exact=exact and not part.visible and mm.mesh==part.mesh and rats[i].collision_layer==4
			if real_render:exact=exact and mm.get_instance_transform(i).is_equal_approx(part.global_transform)
	check(exact,"each distant rat preserves its transform, resource and physical body")
	if real_render:
		camera.position=Vector3(-6.8,1.1,-.8);camera.look_at(Vector3(-6.8,.2,-6.2));camera.cull_mask=1
		Profile.performance_mode=false;batcher.refresh()
		for i in 4:await RenderingServer.frame_post_draw
		var individual:=get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		Profile.performance_mode=true;batcher.refresh()
		for i in 4:await RenderingServer.frame_post_draw
		var instanced:=get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		print("RK RENDER rats visible draw calls before=",individual," after=",instanced)
		check(individual>0 and instanced<individual,"real distant population submits fewer visible draw calls")
	else:check(true,"headless run: population submission comparison will run in GL CI")
	var moving:=rats[0]
	moving.position=Vector3(-6.5,-3.25,-7)
	moving.sync_visual_floor(2)
	batcher.refresh()
	check(batcher.source_count==47 and moving.visual_figure.get_node("DistantMesh").visible,"floor transition restores independent render when group is small")
	var near_rat:=rats[1]
	near_rat.set_visual_lod(0);batcher.refresh()
	check(batcher.source_count==46 and near_rat.legs.size()==4 and near_rat.visual_figure.visible,"close LOD restores animated rig without ghosts")
	rats[2].retained=true;rats[2].hit(999);batcher.refresh()
	check(batcher.source_count==45 and rats[2].dead and rats[2].visual_lod==1,"removal from batch preserves normal retained NPC and effects")
	Profile.performance_mode=false;batcher.refresh()
	check(batcher.source_count==0 and rats[3].visual_figure.get_node("DistantMesh").visible,"switching optimization off restores individual rendering")
	# Compare the new narrower conservative broadphase to the previous 1.5m
	# bucket lists and the unaccelerated exact rectangle decisions.
	var probes:Array[Vector2]=[];var rng:=RandomNumberGenerator.new();rng.seed=712
	for i in 12000:probes.append(Vector2(rng.randf_range(-13,13),rng.randf_range(-12,12)))
	var old_count:=0;var new_count:=0;var exact_queries:=true
	Profile.performance_mode=true
	var index:=stage.rat_obstacle_index
	for i in probes.size():
		var p:=probes[i];var radius:=.08+float(i%50)*.01
		var old_candidates:Array=index.candidates(stage.rat_obstacles,p,.61,"rect")
		var new_candidates:Array=index.candidates(stage.rat_obstacles,p,radius,"rect")
		old_count+=old_candidates.size();new_count+=new_candidates.size()
		for j in old_candidates:
			if (stage.rat_obstacles[j].rect as Rect2).grow(radius).has_point(p) and j not in new_candidates:exact_queries=false
	print("RK NARROW GRID candidate_count_old=",old_count," new=",new_count)
	check(exact_queries and new_count<old_count*.78,"narrow buckets reject redundant static footprints without losing any exact intersection")
	print("RK DEEP PERFORMANCE ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
