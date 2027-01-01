class_name RKStaticBatches
extends Node3D
## Render-only instancing of fixed architectural pieces. Keep the original
## nodes/physics intact for inspection, and restore them if optimization is off.
const CELL:=6.0
var groups:Array[Dictionary]=[]
var source_count:=0
var batch_count:=0
var active:=false

func build(parent:Node3D,excluded:Array)->void:
	name="ArchitectureBatches"
	parent.add_child(self)
	var pending:Dictionary={}
	# Direct children only. Doors, furniture, switches, fabric, pictures,
	# and light fixtures remain independent and are never silently merged.
	for child in parent.get_children():
		if not child is MeshInstance3D or child in excluded:continue
		var part:=child as MeshInstance3D
		if not part.visible or not part.mesh is PrimitiveMesh or part.mesh.get_surface_count()!=1:continue
		var mat:=part.get_active_material(0) as StandardMaterial3D
		if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.emission_enabled:continue
		# Preserve independent culling of long walls and floor/roof slabs.
		var bounds:=part.transform*part.mesh.get_aabb()
		if maxf(bounds.size.x,bounds.size.z)>CELL or bounds.size.y>4.0:continue
		var center:=bounds.get_center()
		var cell:=Vector2i(floori(center.x/CELL),floori(center.z/CELL))
		var key:=[cell,part.layers,part.cast_shadow,part.mesh.get_instance_id(),mat.get_instance_id()]
		if not pending.has(key):pending[key]=[]
		pending[key].append(part)
	for pieces in pending.values():
		if pieces.size()<3:continue
		var first:MeshInstance3D=pieces[0]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=first.mesh
		mm.instance_count=pieces.size()
		var bounds:AABB
		for index in pieces.size():
			var part:MeshInstance3D=pieces[index]
			mm.set_instance_transform(index,part.transform)
			var aabb:=part.transform*part.mesh.get_aabb()
			bounds=aabb if index==0 else bounds.merge(aabb)
		mm.custom_aabb=bounds
		var batch:=MultiMeshInstance3D.new()
		batch.multimesh=mm
		batch.material_override=first.get_active_material(0)
		batch.cast_shadow=first.cast_shadow
		batch.layers=first.layers
		add_child(batch)
		groups.append({"view":batch,"sources":pieces})
		source_count+=pieces.size()
		batch_count+=1
		batch.hide()
	set_active(Profile.performance_mode)

func set_active(value:bool)->void:
	if active==value:return
	active=value
	for group in groups:
		for piece in group.sources:piece.visible=not active
		group.view.visible=active

func _process(_delta:float)->void:
	set_active(Profile.performance_mode)
