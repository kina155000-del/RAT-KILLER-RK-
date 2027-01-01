class_name RKDistantRatBatches
extends Node3D
## Near/animated rats keep their original individual rigs. For already-baked
## distant LODs, instance the exact same mesh, materials, transform and layer.
## Spatial groups keep broadphase bounds local. Physics never uses this node.
const CELL:=10.0
const MIN_GROUP:=3
var house:Node3D
var batches:Dictionary={}
var hidden:Array[MeshInstance3D]=[]
var source_count:=0
var batch_surfaces:=0
var individual_surfaces:=0

func setup(stage:Node3D)->void:
	house=stage
	name="DistantRatBatches"
	stage.add_child(self)

func _process(_delta:float)->void:
	if DisplayServer.get_name()!="headless":refresh()

func refresh()->void:
	var previous:=hidden
	hidden=[]
	source_count=0
	batch_surfaces=0
	individual_surfaces=0
	var pending:Dictionary={}
	var kept:Dictionary={}
	if Profile.performance_mode:
		for value in get_tree().get_nodes_in_group("rats"):
			if not value is RKRat:continue
			var rat:=value as RKRat
			if rat.house!=house or rat.dead or rat.visual_lod!=2 or not rat.is_visible_in_tree():continue
			if not is_instance_valid(rat.visual_figure):continue
			var part:=rat.visual_figure.get_node_or_null("DistantMesh") as MeshInstance3D
			if part==null or part.mesh==null or not rat.visual_figure.is_visible_in_tree():continue
			var at:=part.global_position
			var cell:=Vector2i(floori(at.x/CELL),floori(at.z/CELL))
			var key:=[rat.species,part.layers,cell]
			if not pending.has(key):pending[key]=[]
			pending[key].append(part)
	var used:Dictionary={}
	for key in pending:
		var parts:Array=pending[key]
		if parts.size()<MIN_GROUP:continue
		var first:MeshInstance3D=parts[0]
		var batch:MultiMeshInstance3D
		if not batches.has(key):
			batch=MultiMeshInstance3D.new()
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=first.mesh
			batch.multimesh=mm
			batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			batch.layers=first.layers
			add_child(batch)
			batches[key]=batch
		else:batch=batches[key]
		var multi:=batch.multimesh
		if multi.instance_count<parts.size():
			var capacity:=4
			while capacity<parts.size():capacity*=2
			multi.instance_count=capacity
		multi.visible_instance_count=parts.size()
		var inverse:=global_transform.affine_inverse()
		var bounds:AABB
		for i in parts.size():
			var part:MeshInstance3D=parts[i]
			var tx:=inverse*part.global_transform
			multi.set_instance_transform(i,tx)
			var aabb:=tx*part.mesh.get_aabb()
			bounds=aabb if i==0 else bounds.merge(aabb)
			if part.visible:part.hide()
			hidden.append(part)
			kept[part.get_instance_id()]=true
		multi.custom_aabb=bounds
		if not batch.visible:batch.show()
		used[key]=true
		source_count+=parts.size()
		batch_surfaces+=first.mesh.get_surface_count()
		individual_surfaces+=parts.size()*first.mesh.get_surface_count()
	for key in batches:
		if not used.has(key) and batches[key].visible:batches[key].hide()
	for part in previous:
		if is_instance_valid(part) and not kept.has(part.get_instance_id()):part.show()
