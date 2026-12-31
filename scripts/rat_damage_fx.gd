extends Node3D
# All effects are visual and mission-local. Detached parts never enter the
# rats group, have no loot, and collide only with level geometry.
const MARK_TEXTURE=preload("res://assets/characters/rat_impact_mark.png")
var fragments:Array[Dictionary]=[]
var marks:Array[Dictionary]=[]
var particles:Array[Dictionary]=[]
var tumbles:Array[Tween]=[]
var rng:=RandomNumberGenerator.new()
var mark_material:StandardMaterial3D
var drop_mesh:SphereMesh

func _ready()->void:
	rng.randomize()
	mark_material=StandardMaterial3D.new()
	mark_material.albedo_texture=MARK_TEXTURE
	mark_material.albedo_color=Color(.49,.22,.19,.90)
	mark_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mark_material.roughness=.68
	mark_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	drop_mesh=SphereMesh.new()
	drop_mesh.radius=.018
	drop_mesh.height=.036
	drop_mesh.radial_segments=5
	drop_mesh.rings=3
	drop_mesh.material=RKVisuals.material(Color(.32,.045,.034),.65,0)

func style(source:String)->Dictionary:
	match source:
		"cage","shock","shock_baton","net_launcher","cryo_projector":return {"radius":0.0,"parts":0,"drops":0,"force":.12}
		"broom","snap":return {"radius":.10,"parts":0,"drops":0,"force":.16}
		"bat","hammer":return {"radius":.18,"parts":0,"drops":3,"force":.30}
		"pistol","carbine","burst_repeater":return {"radius":.31,"parts":1,"drops":8,"force":.54}
		"shotgun","precision":return {"radius":.41,"parts":2,"drops":12,"force":.75}
		"pulse_launcher","blast","nova_launcher":return {"radius":.50,"parts":3,"drops":14,"force":1.0}
		_:return {"radius":.12,"parts":0,"drops":0,"force":.18}

func budget(kind:String)->int:
	var q:=clampi(Profile.quality,0,2)
	match kind:
		"parts":return [12,24,40][q]
		"marks":return [45,85,130][q]
		"particles":return [6,12,20][q]
		_:return [12,24,40][q]

func limit(entries:Array[Dictionary],maximum:int)->void:
	while entries.size()>=maximum:
		var old:Dictionary=entries.pop_front()
		if is_instance_valid(old.node):old.node.queue_free()

func remove_owner(owner:int)->void:
	for entries in [fragments,marks,particles]:
		for i in range(entries.size()-1,-1,-1):
			if entries[i].owner==owner:
				if is_instance_valid(entries[i].node):entries[i].node.queue_free()
				entries.remove_at(i)

func floor_layer(node:Node3D)->void:
	var layer:=2 if node.global_position.y < -1.6 else 1
	if node.get_meta("rk_effect_layer",0)==layer:return
	node.set_meta("rk_effect_layer",layer)
	if node is VisualInstance3D:node.layers=layer
	for view in node.find_children("*","VisualInstance3D",true,false):view.layers=layer

func make_mark(owner:int,p:Vector3,radius:float)->MeshInstance3D:
	limit(marks,budget("marks"))
	var mark:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(radius*2,radius*2)
	mark.mesh=plane
	mark.material_override=mark_material
	mark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)
	var q:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.20,p-Vector3.UP*.28,1)
	var hit:=get_world_3d().direct_space_state.intersect_ray(q)
	var normal:=Vector3.UP
	mark.global_position=p-Vector3.UP*.028
	if not hit.is_empty() and hit.normal.y>.45:
		normal=hit.normal
		mark.global_position=hit.position+normal*.012
	var tangent:=Vector3.RIGHT.slide(normal).normalized()
	mark.global_basis=Basis(tangent,normal,tangent.cross(normal)).rotated(normal,rng.randf_range(0,TAU))
	floor_layer(mark)
	marks.append({"owner":owner,"node":mark})
	return mark

func spray(owner:int,p:Vector3,direction:Vector3,size:float,count:int)->void:
	if count<=0:return
	limit(particles,budget("particles"))
	var burst:=CPUParticles3D.new()
	burst.emitting=false
	burst.one_shot=true
	burst.amount=mini(count,5) if Profile.quality==0 else count
	burst.lifetime=.42
	burst.explosiveness=1.0
	burst.direction=(direction+Vector3.UP*.65).normalized()
	burst.spread=48
	burst.initial_velocity_min=.45
	burst.initial_velocity_max=2.2
	burst.gravity=Vector3(0,-8,0)
	burst.scale_amount_min=.45*size
	burst.scale_amount_max=1.0*size
	burst.mesh=drop_mesh
	burst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(burst)
	burst.global_position=p
	floor_layer(burst)
	burst.emitting=true
	particles.append({"owner":owner,"node":burst,"age":0.0})

func detach(rat:RKRat,owner:int,point:Vector3,direction:Vector3,count:int,force:float)->void:
	var candidates:Array[Node3D]=[]
	for part in [rat.head,rat.tail_base]+rat.legs:
		if is_instance_valid(part) and rat.model.is_ancestor_of(part):candidates.append(part)
	candidates.sort_custom(func(a:Node3D,b:Node3D):return a.global_position.distance_squared_to(point)<b.global_position.distance_squared_to(point))
	for i in mini(count,candidates.size()):
		limit(fragments,budget("parts"))
		var part:=candidates[i]
		var body:=RigidBody3D.new()
		body.name="RatFragment"
		body.collision_layer=0
		body.collision_mask=1
		body.mass=.08
		body.linear_damp=1.6
		body.angular_damp=1.8
		var hitbox:=CollisionShape3D.new()
		var ball:=SphereShape3D.new()
		ball.radius=.08*float(rat.data.size)
		hitbox.shape=ball
		body.add_child(hitbox)
		add_child(body)
		body.global_position=part.global_position
		part.reparent(body,true)
		body.linear_velocity=(direction*1.65+Vector3.UP*rng.randf_range(.55,1.2)+Vector3(rng.randf_range(-.5,.5),0,rng.randf_range(-.5,.5)))*force
		body.angular_velocity=Vector3(rng.randf_range(-5,5),rng.randf_range(-5,5),rng.randf_range(-5,5))
		floor_layer(body)
		fragments.append({"owner":owner,"node":body,"age":0.0})

func live_impact(rat:RKRat,impact:Dictionary)->void:
	if Profile.violence==0:return
	var info:=style(impact.source)
	if int(info.drops)>0:
		spray(rat.get_instance_id(),impact.point,impact.direction,float(rat.data.size),2 if Profile.violence==1 else mini(5,int(info.drops)))

func death(rat:RKRat,owner:int,position_at:Vector3)->MeshInstance3D:
	var impact:Dictionary=rat.last_impact
	var source:String=impact.get("source","generic")
	var info:=style(source)
	var direction:Vector3=impact.get("direction",Vector3.FORWARD)
	var point:Vector3=impact.get("point",position_at)
	var size:=float(rat.data.size)
	var force:=float(info.force)
	# Preserve the supported pickup root, even for a rat killed in a jump.
	if Profile.violence==2 and int(info.parts)>0:
		detach(rat,owner,point,direction,int(info.parts),force)
	var roll:=PI*.5*(-1.0 if rat.global_basis.x.dot(direction)<0 else 1.0)
	for leg in rat.legs:
		if is_instance_valid(leg) and rat.model.is_ancestor_of(leg):leg.rotation.x=rng.randf_range(-.7,.7)
	if is_instance_valid(rat.head) and rat.model.is_ancestor_of(rat.head):rat.head.rotation.x=-.25
	if is_instance_valid(rat.tail_base) and rat.model.is_ancestor_of(rat.tail_base):rat.tail_base.rotation.y=rng.randf_range(-.5,.5)
	var rest:=Vector3(0,.13*size,0)
	for i in range(tumbles.size()-1,-1,-1):
		if not tumbles[i].is_valid() or not tumbles[i].is_running():tumbles.remove_at(i)
	var target_rotation:=Vector3(0,0,roll)
	if tumbles.size()<budget("tumbles"):
		var tween:=rat.model.create_tween().set_parallel(true)
		tween.tween_property(rat.model,"rotation",target_rotation,.15+force*.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(rat.model,"position",rest+Vector3.UP*force*.10,.09)
		tween.chain().tween_property(rat.model,"position",rest,.13)
		tumbles.append(tween)
	else:
		rat.model.rotation=target_rotation
		rat.model.position=rest
	if Profile.violence==0:return null
	var count:=int(info.drops)
	if count>0:spray(owner,position_at+Vector3.UP*.20*size,direction,size,count if Profile.violence==2 else mini(3,count))
	var radius:=float(info.radius)*size*(.65 if Profile.violence==1 else 1.0)
	return make_mark(owner,position_at,radius) if radius>0.0 else null

func _physics_process(delta:float)->void:
	for entries in [particles,fragments]:
		for i in range(entries.size()-1,-1,-1):
			var item:Dictionary=entries[i]
			if not is_instance_valid(item.node):
				entries.remove_at(i)
				continue
			item.age+=delta
			if item.age>(10.0 if item.node is RigidBody3D else .68) or item.node.global_position.y < -9:
				item.node.queue_free()
				entries.remove_at(i)
			elif item.node is RigidBody3D:
				floor_layer(item.node)
				if item.age>2.0 and item.node.sleeping:item.node.freeze=true
