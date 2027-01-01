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
var full_mark_material:StandardMaterial3D
var drop_mesh:SphereMesh
var arcade_meshes:Array[ArrayMesh]=[]
var arcade_piece_material:StandardMaterial3D
var icon_materials:Array[StandardMaterial3D]=[]
# Render-only floor finishes sit above the gameplay collision plane. Cache
# measured horizontal receivers once per mission, not once per particle.
var visual_receivers:Array[Dictionary]=[]
const MARK_CLEARANCE:=.014
const RECEIVER_MAX_STEP:=.12

func prepare_receivers(stage:RKHouse)->void:
	visual_receivers.clear()
	var roots:Array[Node3D]=[stage]
	if is_instance_valid(stage.basement):roots.append(stage.basement)
	for root in roots:
		for item in root.get_children():
			if not item is MeshInstance3D or not item.mesh is BoxMesh:continue
			var tx:Transform3D=item.global_transform
			if absf(tx.basis.y.normalized().dot(Vector3.UP))<.999:continue
			var bounds:AABB=tx*item.get_aabb()
			if bounds.size.x<.12 or bounds.size.z<.12:continue
			visual_receivers.append({"rect":Rect2(bounds.position.x,bounds.position.z,bounds.size.x,bounds.size.z),"top":bounds.end.y})
	# Low flat rugs have no physics body. The authored furniture bounds are
	# already measured from Blender and used by the house audit.
	for item in stage.furniture_geometry:
		if not item.flat:continue
		var lo:=RKHouseLayout.vec(item.lo)
		var hi:=RKHouseLayout.vec(item.hi)
		if hi.y-lo.y>.12 or hi.y>.14:continue
		visual_receivers.append({"rect":Rect2(lo.x,lo.z,hi.x-lo.x,hi.z-lo.z),"top":hi.y})

func receiver_y(p:Vector3,physical_y:float)->float:
	var top:=physical_y
	for entry in visual_receivers:
		var height:float=entry.top
		if height<physical_y-.012 or height>physical_y+RECEIVER_MAX_STEP:continue
		if (entry.rect as Rect2).has_point(Vector2(p.x,p.z)):top=maxf(top,height)
	return top


# Tiny toy-like tokens: rounded irregular pebble, classic heart glyph,
# scalloped cloud and curved bean. These are abstract arcade silhouettes,
# deliberately without anatomical texture or internal detail.
func make_soft_token(kind:int)->ArrayMesh:
	var base:=SphereMesh.new()
	base.radius=.5
	base.height=1.0
	base.radial_segments=20
	base.rings=10
	var data:Array=base.get_mesh_arrays()
	var vertices:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		var p:=vertices[i]
		var a:=atan2(p.x,p.z)
		var planar:=Vector2(p.x,p.z).length()
		match kind:
			0:
				p*=1.0+.13*sin(a*3.0+p.y*4.0)+.07*cos(a*5.0-p.y*6.0)
				p.x+=.10*(1.0-4.0*p.y*p.y)
			1:
				# The familiar flat Valentine pictogram, not an organ model.
				# Narrow the meridians near the rounded top/bottom of the token.
				var v:=planar*2.0
				p.x=.5*pow(sin(a),3.0)*v
				p.z=(13.0*cos(a)-5.0*cos(2.0*a)-2.0*cos(3.0*a)-cos(4.0*a))*.031*v-.08*v
				p.y*=.72
			2:
				# Scallops read as a cartoon bubble/cloud icon.
				var wave:=1.0+.19*cos(5.0*a+.3)*minf(1.0,planar*2.0)
				p.x*=wave
				p.z*=wave
				p.y*=.72+.12*cos(3.0*a)
			_:
				# A bent, asymmetric jellybean silhouette.
				p.x*=.82
				p.z*=1.10
				p.x+=.20*(1.0-4.0*p.z*p.z)
				p.y*=.75
		vertices[i]=p
	data[Mesh.ARRAY_VERTEX]=vertices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	# Recompute normals once, using the deformed smooth surface.
	var tool:=SurfaceTool.new()
	tool.create_from(mesh,0)
	tool.generate_normals()
	return tool.commit()

func _ready()->void:
	rng.randomize()
	mark_material=StandardMaterial3D.new()
	mark_material.albedo_texture=MARK_TEXTURE
	# Preserve the existing original texture hues rather than multiplying
	# an already dark red image by a second very dark tint.
	mark_material.albedo_color=Color(1.0,.9,.9,.96)
	mark_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mark_material.roughness=.68
	mark_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	# Full mode deliberately reads as a clear stylized game decal, even in
	# the dim cellar. Reduced keeps exactly the preceding material.
	full_mark_material=mark_material.duplicate() as StandardMaterial3D
	full_mark_material.albedo_color=Color(1,.78,.78,1)
	full_mark_material.emission_enabled=true
	full_mark_material.emission_texture=MARK_TEXTURE
	full_mark_material.emission=Color(.55,.1,.09)
	full_mark_material.emission_energy_multiplier=.36
	# Cache four smooth token variants, never build geometry per impact.
	for kind in 4:arcade_meshes.append(make_soft_token(kind))
	arcade_piece_material=RKVisuals.material(Color(.49,.095,.084),.62,.055)
	icon_materials=[arcade_piece_material,
		RKVisuals.material(Color(.80,.20,.24),.58,.08),
		RKVisuals.material(Color(.64,.38,.51),.65,.07),
		RKVisuals.material(Color(.32,.25,.30),.72,.04)]
	drop_mesh=SphereMesh.new()
	drop_mesh.radius=.024
	drop_mesh.height=.048
	drop_mesh.radial_segments=5
	drop_mesh.rings=3
	drop_mesh.material=RKVisuals.material(Color(.50,.075,.065),.65,.08)

func style(source:String)->Dictionary:
	match source:
		"cage","shock","shock_baton","net_launcher","cryo_projector":return {"radius":0.0,"parts":0,"drops":0,"force":.12}
		"broom","snap":return {"radius":.10,"parts":0,"drops":0,"force":.16}
		"bat","hammer":return {"radius":.18,"parts":0,"drops":3,"force":.30}
		"pistol","carbine","burst_repeater":return {"radius":.31,"parts":1,"drops":8,"force":.54}
		"shotgun","precision":return {"radius":.41,"parts":2,"drops":12,"force":.75}
		"pulse_launcher","blast","nova_launcher":return {"radius":.50,"parts":3,"drops":14,"force":1.0}
		"arcade_bomb":return {"radius":.76,"parts":0,"drops":22,"force":1.25}
		"toxic_bait","toxic_cloud":return {"radius":0.0,"parts":0,"drops":0,"force":.10}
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

func mark_anchor(p:Vector3,impact:Vector3,direction:Vector3,radius:float)->Vector3:
	# Move the existing small mark toward the contact edge of the body.
	# Never move it off the actual support or across a height transition.
	var incoming:=Vector3(-direction.x,0,-direction.z).normalized()
	var contact:=Vector3(impact.x-p.x,0,impact.z-p.z)
	if incoming.length_squared()<.01:incoming=contact.normalized()
	if incoming.length_squared()<.01:return p
	var axis:=incoming
	if contact.length_squared()>.0025 and contact.normalized().dot(incoming)>.35:axis=(incoming+contact.normalized()).normalized()
	var shifted:=p+axis*radius*.95
	var space:=get_world_3d().direct_space_state
	var original:=space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*.20,p-Vector3.UP*.28,1))
	var candidate:=space.intersect_ray(PhysicsRayQueryParameters3D.create(shifted+Vector3.UP*.20,shifted-Vector3.UP*.28,1))
	if not original.is_empty() and not candidate.is_empty() and candidate.normal.y>.45 and absf(candidate.position.y-original.position.y)<.055:
		return shifted
	return p

func make_mark(owner:int,p:Vector3,radius:float)->MeshInstance3D:
	limit(marks,budget("marks"))
	var mark:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(radius*2,radius*2)
	mark.mesh=plane
	mark.material_override=full_mark_material if Profile.violence==2 else mark_material
	mark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)
	var q:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.20,p-Vector3.UP*.28,1)
	var hit:=get_world_3d().direct_space_state.intersect_ray(q)
	var normal:=Vector3.UP
	# On the same storey, lift the projection onto the actual upper visible
	# finish. This fixes invisible marks beneath the concrete path, interior
	# timber/tile overlays, and rugs, without changing colliders.
	var support:=p-Vector3.UP*.045
	if not hit.is_empty() and hit.normal.y>.45:
		normal=hit.normal
		support=hit.position
	# Full-size patches on elevated furniture may not overhang the supported
	# top. Clip the radial extent against nearby same-height collision.
	var physical_y:=support.y
	var floor_y:=RKBasement.floor_y() if physical_y < -1.6 else 0.0
	if Profile.violence==2 and physical_y-floor_y>.20:
		var space:=get_world_3d().direct_space_state
		var clipped:=radius
		for attempt in 4:
			var fits:=true
			for axis in [Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3.BACK]:
				var edge:Vector3=support+axis*clipped
				var edge_hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(edge+Vector3.UP*.10,edge-Vector3.UP*.12,1))
				if edge_hit.is_empty() or absf(edge_hit.position.y-physical_y)>.045:fits=false;break
			if fits:break
			clipped*=.60
		plane.size=Vector2.ONE*clipped*2.0
	if normal.y>.995:support.y=receiver_y(support,support.y)
	mark.global_position=support+normal*MARK_CLEARANCE
	mark.set_meta("rk_support_y",support.y)
	var tangent:=Vector3.RIGHT.slide(normal).normalized()
	mark.global_basis=Basis(tangent,normal,tangent.cross(normal)).rotated(normal,rng.randf_range(0,TAU))
	floor_layer(mark)
	marks.append({"owner":owner,"node":mark})
	return mark

# Small persistent stylized red marks complement the airborne particle burst.
# They are cosmetic, use the existing texture and share the same global mark
# budget. Raycasts keep the decals on the same physical support as the body.
func scatter_marks(owner:int,p:Vector3,direction:Vector3,radius:float,count:int)->void:
	if Profile.violence!=2 or count<=0:return
	var space:=get_world_3d().direct_space_state
	var support:=space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*.20,p-Vector3.UP*.28,1))
	if support.is_empty() or support.normal.y<.45:return
	var heading:=Vector3(direction.x,0,direction.z).normalized()
	if heading.length_squared()<.01:heading=Vector3.FORWARD
	var number:=mini(count,5 if Profile.quality==0 else (8 if Profile.quality==1 else 9))
	for i in number:
		var angle:=TAU*float(i)/float(number)+rng.randf_range(-.25,.25)
		var proposed:=p+heading.rotated(Vector3.UP,angle)*radius*rng.randf_range(1.10,2.0)
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(proposed+Vector3.UP*.20,proposed-Vector3.UP*.28,1))
		if hit.is_empty() or hit.normal.y<.45 or absf(hit.position.y-support.position.y)>.055:continue
		# Reject crossing walls or solid objects on the way to a receiving surface.
		var lift:=Vector3.UP*.11
		var line:=space.intersect_ray(PhysicsRayQueryParameters3D.create(support.position+lift,hit.position+lift,1))
		if not line.is_empty():continue
		var decal:=make_mark(owner,proposed,clampf(radius*rng.randf_range(.22,.40),.065,.23))
		decal.set_meta("rk_splash_mark",true)

func spray(owner:int,p:Vector3,direction:Vector3,size:float,count:int,full_death:bool=false)->void:
	if count<=0:return
	limit(particles,budget("particles"))
	var burst:=CPUParticles3D.new()
	burst.emitting=false
	burst.one_shot=true
	burst.amount=mini(count*2,10 if Profile.quality==0 else (26 if Profile.quality==1 else 30)) if full_death else (mini(count,5) if Profile.quality==0 else count)
	burst.lifetime=.74 if full_death else .52
	burst.explosiveness=1.0
	burst.direction=(direction+Vector3.UP*.65).normalized()
	burst.spread=68.0 if full_death else 48.0
	burst.initial_velocity_min=.70 if full_death else .45
	burst.initial_velocity_max=2.55 if full_death else 2.2
	burst.gravity=Vector3(0,-8,0)
	burst.scale_amount_min=(.82 if full_death else .60)*size
	burst.scale_amount_max=(1.45 if full_death else 1.0)*size
	burst.set_meta("rk_full_death_burst",full_death)
	burst.mesh=drop_mesh
	burst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(burst)
	burst.global_position=p
	floor_layer(burst)
	burst.emitting=true
	particles.append({"owner":owner,"node":burst,"age":0.0})

func part_bounds(part:Node3D)->AABB:
	var bound:=AABB()
	var first:=true
	var meshes:Array[Node]=part.find_children("*","MeshInstance3D",true,false)
	if part is MeshInstance3D:meshes.push_front(part)
	for item in meshes:
		var mesh:=item as MeshInstance3D
		if mesh.mesh==null:continue
		var local:AABB=mesh.global_transform*mesh.get_aabb()
		bound=local if first else bound.merge(local)
		first=false
	return bound

func detach(rat:RKRat,owner:int,point:Vector3,direction:Vector3,count:int,force:float,exterior_only:bool=false,keep_tail:bool=false)->int:
	var candidates:Array[Node3D]=[]
	var available:Array=rat.legs.duplicate() if exterior_only else [rat.head,rat.tail_base]+rat.legs
	for part in available:
		if is_instance_valid(part) and rat.model.is_ancestor_of(part):candidates.append(part)
	candidates.sort_custom(func(a:Node3D,b:Node3D):return a.global_position.distance_squared_to(point)<b.global_position.distance_squared_to(point))
	# Select only the original exterior appendage nodes, retaining the
	# familiar fur-covered body/head and some of its legs on the ground.
	if exterior_only and not keep_tail and is_instance_valid(rat.tail_base) and rat.model.is_ancestor_of(rat.tail_base):
		candidates.push_front(rat.tail_base)
	var number:=mini(count,candidates.size())
	for i in number:
		limit(fragments,budget("parts"))
		var part:=candidates[i]
		# Mesh pivots are on the joint, not the visible center. A centered
		# world-only collider keeps the original intact, stylized piece above
		# the surface and prevents it from simply slipping beneath the corpse.
		var bounds:=part_bounds(part)
		var size:float=float(rat.data.size)
		var center:Vector3=bounds.get_center() if bounds.size.length_squared()>.00001 else part.global_position
		var body:=RigidBody3D.new()
		body.name="RatFragment"
		body.collision_layer=0
		body.collision_mask=1
		body.mass=.08
		body.linear_damp=1.15
		body.angular_damp=2.0
		body.continuous_cd=true
		var hitbox:=CollisionShape3D.new()
		var ball:=SphereShape3D.new()
		# Radius encompasses the height of the rendered piece, including
		# the small visual-floor offset. Cap it by species size.
		ball.radius=clampf(bounds.size.y*.55+.055,.10*size,.26*size+.055)
		hitbox.shape=ball
		body.add_child(hitbox)
		add_child(body)
		body.global_position=center
		part.reparent(body,true)
		var travel:=Vector3(direction.x,0,direction.z).normalized()
		if travel.length_squared()<.01:travel=-rat.global_basis.z
		var side:=Vector3.UP.cross(travel).normalized()
		var fan:=(-1.0 if i%2==0 else 1.0)*(.52+.20*i)
		# A short, readable spread of existing mesh pieces. No extra
		# fragments, hitboxes, damage, anatomy or reward events.
		body.linear_velocity=travel*(1.2+force*1.55)+side*fan+Vector3.UP*(1.25+force*.65)
		body.set_meta("rk_piece_origin",center)
		body.set_meta("rk_piece_name",String(part.name))
		body.set_meta("rk_exterior_piece",exterior_only)
		body.set_meta("rk_total_burst",exterior_only)
		body.angular_velocity=Vector3(rng.randf_range(-5,5),rng.randf_range(-5,5),rng.randf_range(-5,5))
		floor_layer(body)
		fragments.append({"owner":owner,"node":body,"age":0.0})
	return number

# The shard count controls only the arcade visual silhouette. Keep the shared
# per-quality ceiling and reserve space for the three-target pulse fixture.
func defeat_shards(source:String)->int:
	match source:
		"pistol":return 6
		"carbine":return 7
		"precision":return 9
		"shotgun":return 10
		"pulse_launcher","blast":return 8
		"arcade_bomb":return 12
		_:return 0

# Split the existing visual allocation, not the gameplay health or reward.
func exterior_count(source:String)->int:
	match source:
		"pistol":return 1
		"shotgun","arcade_bomb":return 3
		"precision","carbine","pulse_launcher","blast":return 2
		_:return 0

func defeat_piece_budget(source:String)->int:
	return mini(defeat_shards(source),7 if Profile.quality==0 else (10 if Profile.quality==1 else 12))

func arcade_debris(owner:int,p:Vector3,direction:Vector3,size:float,count:int,force:float,burst_only:bool=false,visual_pattern:String="arcade_bomb")->void:
	if Profile.violence!=2 or count<=0:return
	var heading:=Vector3(direction.x,0,direction.z).normalized()
	if heading.length_squared()<.01:heading=Vector3.FORWARD
	var number:=mini(count,(7 if Profile.quality==0 else (10 if Profile.quality==1 else 12)) if burst_only else 4)
	for i in number:
		limit(fragments,budget("parts"))
		# Readable stylized patterns, independent of actual gameplay damage.
		var angle:float=(TAU*float(i)/float(number))+.52
		if visual_pattern in ["pistol","carbine","precision"]:
			var arc:float=2.65 if visual_pattern=="pistol" else (3.60 if visual_pattern=="carbine" else 1.95)
			angle=lerpf(-arc*.5,arc*.5,float(i)/maxf(1.0,float(number-1)))
		var radial:=heading.rotated(Vector3.UP,angle)
		var body:=RigidBody3D.new()
		body.name="ArcadeDebris"
		body.collision_layer=0
		body.collision_mask=1
		body.mass=.06
		body.linear_damp=1.15
		body.angular_damp=2.0
		body.continuous_cd=true
		var collider:=CollisionShape3D.new()
		var ball:=SphereShape3D.new()
		ball.radius=.10*size+.045
		collider.shape=ball
		body.add_child(collider)
		var piece:=MeshInstance3D.new()
		var token_kind:=i%arcade_meshes.size()
		piece.mesh=arcade_meshes[token_kind]
		piece.material_override=icon_materials[token_kind]
		piece.set_meta("rk_soft_token_kind",token_kind)
		var dimensions:=Vector3(.30,.17,.24) if burst_only else Vector3(.15,.11,.14)
		if visual_pattern=="precision":dimensions=Vector3(.34,.16,.20)
		elif visual_pattern=="shotgun":dimensions=Vector3(.26,.19,.26)
		piece.scale=dimensions*size*rng.randf_range(.96,1.20)
		piece.rotation=Vector3(.10,float(i)*.85,.05)
		piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(piece)
		add_child(body)
		body.global_position=p+Vector3.UP*.23*size+radial*.05
		body.linear_velocity=radial*(1.3+force*1.4)+Vector3.UP*(1.25+force*.65)
		body.angular_velocity=Vector3(3.7,-float(i+1),-2.4)
		body.set_meta("rk_piece_origin",body.global_position)
		body.set_meta("rk_abstract_piece",true)
		body.set_meta("rk_total_burst",burst_only)
		body.set_meta("rk_visual_pattern",visual_pattern)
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
	var total_burst:bool =Profile.violence==2 and defeat_shards(source)>0
	if total_burst:
		# Keep the original fur-covered model as a recognisable, stylized
		# fallen body. Some already-authored exterior pieces separate beside
		# the abstract tokens. No internal geometry or new reward sources.
		rat.set_meta("rk_total_burst",true)
		var exterior:=detach(rat,owner,point,direction,exterior_count(source),force,true,source=="pistol")
		arcade_debris(owner,position_at,direction,size,defeat_piece_budget(source)-exterior,force,true,source)
		rat.model.scale=rat.model.scale*Vector3(.88,.82,1.0)
		var remnant:=Node3D.new()
		remnant.name="ArcadeRemnant"
		rat.add_child(remnant)
		remnant.position.x=.28*size
		for i in 4:
			var piece:=MeshInstance3D.new()
			piece.mesh=arcade_meshes[i%arcade_meshes.size()]
			piece.material_override=icon_materials[i%icon_materials.size()]
			piece.position=Vector3((float(i%2)-.5)*.15,.055,float(floori(float(i)*.5))*.15-.12)*size
			piece.scale=Vector3(.21,.13,.22)*size
			piece.rotation=Vector3(.06,float(i)*.73,.05)
			piece.set_meta("rk_soft_token_kind",i)
			piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			remnant.add_child(piece)
		floor_layer(remnant)
	elif Profile.violence==2 and int(info.parts)>0:
		detach(rat,owner,point,direction,int(info.parts),force)
		arcade_debris(owner,position_at,direction,size,int(info.parts)+1,force)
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
	if count>0:spray(owner,position_at+Vector3.UP*.20*size,direction,size,count if Profile.violence==2 else mini(3,count),Profile.violence==2)
	if total_burst:
		# A second opposing arcade burst makes the effect readable from
		# either side of the prop, within the existing particle ceiling.
		spray(owner,position_at+Vector3.UP*.20*size,-direction,size,count,true)
	# Stronger full-mode splash footprint only. Melee/starter equipment
	# remain subtle and reduced/off retain the previous effect sizes.
	var factor:=.65 if Profile.violence==1 else (1.65 if count>0 else 1.0)
	var radius:=float(info.radius)*size*factor
	if source=="arcade_bomb" and Profile.violence==1:radius=.20*size
	if Profile.violence==2 and radius>0.0 and count>0:
		scatter_marks(owner,position_at,direction,radius,clampi(int(ceil(float(count)*.72)),2,9))
	return make_mark(owner,mark_anchor(position_at,point,direction,radius),radius) if radius>0.0 else null

func _physics_process(delta:float)->void:
	for entries in [particles,fragments]:
		for i in range(entries.size()-1,-1,-1):
			var item:Dictionary=entries[i]
			if not is_instance_valid(item.node):
				entries.remove_at(i)
				continue
			item.age+=delta
			var lifetime:=10.0 if item.node is RigidBody3D else (1.02 if item.node.get_meta("rk_full_death_burst",false) else .80)
			if item.age>lifetime or item.node.global_position.y < -9:
				item.node.queue_free()
				entries.remove_at(i)
			elif item.node is RigidBody3D:
				floor_layer(item.node)
				if item.age>2.0 and item.node.sleeping:item.node.freeze=true
