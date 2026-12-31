class_name RKCleanup
extends Node3D
# One journal record per actual death. Rat volume is measured in half-units:
# mouse=.5, common/fast/gold=1, mutant/radio=2, tank=3. Max 6 small rats.
signal changed
signal notice(text: String)
const VOLUME = {"mouse":1,"common":2,"fast":2,"gold":2,"mutant":4,"radio":4,"tank":6}
const BAG_MAX=12
const REACH=2.5
var capacity:=BAG_MAX
var flying: Dictionary={}
var records: Dictionary={}
var bags: Dictionary={}
var carried:=0
var next_bag:=1
var delivered:=0
var delivered_reward:=0.0
var mission_id:=0
var player: RKPlayer
var stage: RKHouse
var vehicle: RKExtractionVehicle
const ImpactFX=preload("res://scripts/rat_damage_fx.gd")
var effects:ImpactFX
const DETAILED_CORPSE_BUDGET=[65,120,200]
var carrying_visual: Node3D

func configure(who: RKPlayer, house: RKHouse, session: int) -> void:
	player=who
	stage=house
	mission_id=session
	capacity=int(Profile.equipment_value("bag"))
	effects=ImpactFX.new()
	add_child(effects)

func register_death(rat: RKRat, reward: float) -> bool:
	var id:=rat.get_instance_id()
	if records.has(id):return false
	rat.retained=true
	var position_at:=rat.global_position
	position_at.y+=0.045
	rat.global_position=position_at
	var stain:=effects.death(rat,id,position_at)
	records[id]={"species":rat.species,"reward":reward,"volume":VOLUME[rat.species],"state":"floor","rat":rat,"stain":stain,"position":position_at,"source":rat.last_impact.get("source","generic")}
	reduce_floor_detail()
	changed.emit()
	return true

func reduce_floor_detail() -> void:
	var detailed:=0
	for id in records:
		var rec: Dictionary=records[id]
		if rec.state=="floor" and rec.rat is RKRat and is_instance_valid(rec.rat):detailed+=1
	if detailed<=int(DETAILED_CORPSE_BUDGET[Profile.quality]):return
	for id in records:
		var rec: Dictionary=records[id]
		if rec.state=="floor" and rec.rat is RKRat and is_instance_valid(rec.rat):
			var proxy:=Node3D.new()
			add_child(proxy)
			proxy.global_position=rec.position
			proxy.rotation.y=rec.rat.rotation.y
			var data:Dictionary=RKRules.SPECIES[rec.species]
			var scale_body:=float(data.size)
			RKVisuals.shape(proxy,"sphere",Vector3(0,0.09,0)*scale_body,Vector3(0.42,0.20,0.70)*scale_body,data.color)
			RKVisuals.shape(proxy,"sphere",Vector3(0.025,.08,-.36)*scale_body,Vector3(.22,.15,.34)*scale_body,data.color.darkened(.15))
			var tail:=RKVisuals.shape(proxy,"cylinder",Vector3(.04,.04,.48)*scale_body,Vector3(.052,.44,.052)*scale_body,Color(.34,.24,.21),Vector3(PI/2,0,-.24))
			tail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			effects.remove_owner(id)
			rec.stain=null
			for node in proxy.find_children("*","VisualInstance3D",true,false):node.layers=2 if rec.position.y < -1.60 else 1
			rec.rat.queue_free()
			rec.rat=proxy
			return

func visible_reachable(point: Vector3) -> bool:
	if not is_instance_valid(player) or not player.enabled:return false
	var offset:=point-player.global_position
	if offset.length()>REACH or absf(offset.y)>1.45:return false
	var origin:=player.global_position+Vector3(0,0.65,0)
	var dest:=point+Vector3(0,0.25,0)
	var q:=PhysicsRayQueryParameters3D.create(origin,dest,1,[player.get_rid()])
	if get_world_3d().direct_space_state.intersect_ray(q).is_empty():return true
	# Elevated furniture remains collectible from a regular standing viewpoint.
	# Still require same-storey reach and actual clear sight to the corpse.
	if offset.y>.42 and is_instance_valid(player.camera):
		q.from=player.camera.global_position
		return get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	return false

# Exact aim ray with a small volume matching each visible object.
func _ray_volume(origin: Vector3, direction: Vector3, center: Vector3, radii: Vector3) -> float:
	var o:=(origin-center)/radii
	var d:=direction/radii
	var a:=d.dot(d)
	var b:=o.dot(d)
	var c:=o.dot(o)-1.0
	var disc:=b*b-a*c
	if disc<0.0:return INF
	var t:=(-b-sqrt(disc))/a
	return maxf(0.0,t) if (-b+sqrt(disc))/a>=0.0 else INF

func aimed_item() -> Dictionary:
	if not is_instance_valid(player) or not player.enabled:return {}
	var origin:=player.camera.global_position
	var direction:=-player.camera.global_basis.z
	var ray:=PhysicsRayQueryParameters3D.create(origin,origin+direction*3.1,5,[player.get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	var best:=3.1 if hit.is_empty() else origin.distance_to(hit.position)+.02
	var selected: Dictionary={}
	for id in bags:
		var bag: Dictionary=bags[id]
		if bag.state!="floor" or player.global_position.distance_to(bag.position)>REACH or absf(player.global_position.y-bag.position.y)>1.45:continue
		var t:=_ray_volume(origin,direction,bag.position+Vector3(0,.27,0),Vector3(.27,.30,.24))
		if t<best:
			best=t
			selected={"kind":"pickup","id":id}
	for id in records:
		var rec: Dictionary=records[id]
		if rec.state!="floor" or player.global_position.distance_to(rec.position)>REACH or absf(player.global_position.y-rec.position.y)>1.45:continue
		var size_body:=float(RKRules.SPECIES[rec.species].size)
		var t:=_ray_volume(origin,direction,rec.position+Vector3(0,.13*size_body,0),Vector3(.30,.22,.55)*size_body)
		if t<best:
			best=t
			selected={"kind":"collect","id":id}
	return selected

func nearby_corpse() -> int:
	var selection:=aimed_item()
	return int(selection.id) if selection.get("kind","")=="collect" else 0

func nearby_bag() -> int:
	var selection:=aimed_item()
	return int(selection.id) if selection.get("kind","")=="pickup" else 0

func bag_mesh(parent: Node3D) -> Node3D:
	var bag:=Node3D.new()
	parent.add_child(bag)
	RKVisuals.shape(bag,"sphere",Vector3(0,0.27,0),Vector3(0.53,0.57,0.45),Color(0.10,0.13,0.14))
	RKVisuals.shape(bag,"sphere",Vector3(0,0.56,0),Vector3(0.14,0.12,0.14),Color(0.21,0.28,0.29))
	return bag

func refresh_hand() -> void:
	if is_instance_valid(carrying_visual):carrying_visual.queue_free()
	carrying_visual=null
	if carried!=0:
		carrying_visual=bag_mesh(player.camera)
		carrying_visual.position=Vector3(-0.45,-0.82,-0.78)
		carrying_visual.scale=Vector3.ONE*0.7
		for node in carrying_visual.find_children("*","VisualInstance3D",true,false):node.layers=player.visual_floor_layer

func load_units() -> int:
	return int(bags[carried].units) if carried!=0 else 0

func collect(id: int, require_aim: bool=false) -> bool:
	if not records.has(id):return false
	var rec: Dictionary=records[id]
	if rec.state!="floor" or (nearby_corpse()!=id if require_aim else not visible_reachable(rec.position)):return false
	if carried==0:
		carried=next_bag
		next_bag+=1
		bags[carried]={"ids":[],"units":0,"state":"carried","object":null,"position":Vector3.ZERO}
		refresh_hand()
	if load_units()+int(rec.volume)>capacity:
		notice.emit("Bolsa llena. Déjala en el suelo o cárgala al vehículo.")
		return false
	rec.state="bag"
	bags[carried].ids.append(id)
	bags[carried].units+=int(rec.volume)
	if is_instance_valid(rec.rat):rec.rat.queue_free()
	effects.remove_owner(id)
	rec.rat=null
	rec.stain=null
	notice.emit("Recogido: "+str(RKRules.SPECIES[rec.species].name))
	changed.emit()
	return true

func drop() -> bool:
	if carried==0 or not player.enabled:return false
	var point:=player.global_position+(-player.global_basis.z)*0.9
	point=stage.ground_support(point,player.global_position.y,player.global_position)
	if not stage.clear_floor_item(point,.28,true) or not visible_reachable(point):
		notice.emit("No hay espacio para dejar la bolsa aquí.")
		return false
	var bag: Dictionary=bags[carried]
	bag.state="floor"
	bag.position=point
	bag.object=bag_mesh(self)
	bag.object.global_position=point
	for node in bag.object.find_children("*","VisualInstance3D",true,false):node.layers=2 if point.y < -1.60 else 1
	carried=0
	refresh_hand()
	changed.emit()
	return true

func pickup(id: int, require_aim: bool=false) -> bool:
	if carried!=0 or not bags.has(id):return false
	var bag: Dictionary=bags[id]
	if bag.state!="floor" or (nearby_bag()!=id if require_aim else not visible_reachable(bag.position)):return false
	bag.state="carried"
	if is_instance_valid(bag.object):bag.object.queue_free()
	bag.object=null
	carried=id
	refresh_hand()
	changed.emit()
	return true

# Throw in the direction of the reticle; only the open cargo bed accepts a bag.
func throw_bag() -> bool:
	if carried==0 or not player.enabled:return false
	var origin:=player.camera.global_position
	var direction:=-player.camera.global_basis.z
	var strength:=float(Profile.equipment_value("throw"))
	var target:=vehicle.aimed_cargo_target(player.camera,strength) if is_instance_valid(vehicle) else Vector3.INF
	# Raise release point when lobbing over a cargo rail. A wall/ceiling still blocks it.
	var start:=origin+Vector3.UP*.30 if target.is_finite() else origin+direction*.15
	var query:=PhysicsRayQueryParameters3D.create(origin,start,1,[player.get_rid()])
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():return false
	var body:=CharacterBody3D.new()
	body.collision_layer=0
	body.collision_mask=1|64
	add_child(body)
	if is_instance_valid(vehicle):body.add_collision_exception_with(vehicle.collision)
	var shape:=CollisionShape3D.new()
	var sphere:=SphereShape3D.new()
	sphere.radius=.26
	shape.shape=sphere
	body.add_child(shape)
	var view:=bag_mesh(body)
	view.position.y=-.27
	body.global_position=start
	body.velocity=direction*strength+Vector3.UP*1.6
	# Aimed cargo throws use a ballistic arc toward the open bed, never teleport.
	if target.is_finite():
		var time:=clampf(start.distance_to(target)/strength,1.10,1.65)
		body.velocity=(target-start)/time+Vector3.UP*4.9*time
	var id:=carried
	var bag: Dictionary=bags[id]
	bag.state="flying"
	bag.object=body
	flying[id]={"body":body,"age":0.0,"fallback":player.global_position}
	carried=0
	refresh_hand()
	changed.emit()
	return true

func _landing_safe(point: Vector3) -> bool:
	if not point.is_finite():return false
	# Recoverable yard/road and furniture-height supports, not roofs or out-of-map landings.
	if point.y>1.40:return false
	if stage.clear_floor_item(point,.26,true):return true
	var in_yard:=absf(point.x)<13.0 and absf(point.z)<12.25
	var in_road:=absf(point.x)<5.85 and point.z>=12.5 and point.z<20.8
	if not (in_yard or in_road) or point.y < -1.60:return false
	var shape:=SphereShape3D.new()
	shape.radius=.25
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=shape
	query.transform=Transform3D(Basis.IDENTITY,point+Vector3.UP*.28)
	query.collision_mask=1
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _land(id: int, point: Vector3) -> void:
	var flight: Dictionary=flying[id]
	var body: CharacterBody3D=flight.body
	var bag: Dictionary=bags[id]
	var grounded:=stage.ground_support(point,point.y,point)
	if not _landing_safe(grounded):
		var fallback: Vector3=flight.fallback
		grounded=stage.ground_support(fallback,fallback.y,fallback)
		if not grounded.is_finite():grounded=fallback
	body.queue_free()
	flying.erase(id)
	bag.state="floor"
	bag.position=grounded
	bag.object=bag_mesh(self)
	bag.object.global_position=grounded
	for node in bag.object.find_children("*","VisualInstance3D",true,false):node.layers=2 if grounded.y < -1.60 else 1
	changed.emit()

func _physics_process(delta: float) -> void:
	for id in flying.keys():
		var flight: Dictionary=flying[id]
		var body: CharacterBody3D=flight.body
		flight.age+=delta
		body.velocity.y-=9.8*delta
		var contact:=body.move_and_collide(body.velocity*delta)
		var at:=body.global_position
		for node in body.find_children("*","VisualInstance3D",true,false):node.layers=2 if at.y < -1.60 else 1
		if is_instance_valid(vehicle) and vehicle.accepts_thrown(at,body.velocity):
			if _deposit_bag(id):
				body.queue_free()
				flying.erase(id)
				continue
			_land(id,flight.fallback)
			continue
		if contact:
			var normal:=contact.get_normal()
			if normal.y>.55 and body.velocity.y<0:
				_land(id,at-Vector3.UP*.26)
				continue
			body.velocity=body.velocity.bounce(normal)*.38
		if flight.age>6.0 or at.y<-9 or absf(at.x)>20 or absf(at.z)>25:
			_land(id,flight.fallback)

func deposit() -> bool:
	if carried==0 or not is_instance_valid(vehicle) or not vehicle.can_load(player.global_position) or not player.enabled:return false
	return _deposit_bag(carried)

func _deposit_bag(bag_id: int) -> bool:
	if not bags.has(bag_id) or not is_instance_valid(vehicle) or vehicle.state!="parked":return false
	var bag: Dictionary=bags[bag_id]
	if bag.state not in ["carried","flying"]:return false
	var amount:=0.0
	var count:=0
	for id in bag.ids:
		if records[id].state=="bag":
			amount+=float(records[id].reward)
			count+=1
	if count==0:return false
	if not Profile.checkpoint_cargo(mission_id,delivered_reward+amount,delivered+count):
		notice.emit("No se pudo registrar la carga. Inténtalo otra vez.")
		return false
	for id in bag.ids:records[id].state="delivered"
	bag.state="delivered"
	bag.object=null
	delivered+=count
	delivered_reward+=amount
	if carried==bag_id:
		carried=0
		refresh_hand()
	vehicle.add_cargo(1)
	notice.emit("Carga registrada: "+RKRules.money(amount))
	changed.emit()
	return true
