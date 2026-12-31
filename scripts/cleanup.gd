class_name RKCleanup
extends Node3D
# One journal record per actual death. Rat volume is measured in half-units:
# mouse=.5, common/fast/gold=1, mutant/radio=2, tank=3. Max 6 small rats.
signal changed
signal notice(text: String)
const VOLUME = {"mouse":1,"common":2,"fast":2,"gold":2,"mutant":4,"radio":4,"tank":6}
const BAG_MAX=12
const REACH=2.5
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
const MAX_DETAILED_CORPSES=200
var carrying_visual: Node3D

func configure(who: RKPlayer, house: RKHouse, session: int) -> void:
	player=who
	stage=house
	mission_id=session

func register_death(rat: RKRat, reward: float) -> bool:
	var id:=rat.get_instance_id()
	if records.has(id):return false
	rat.retained=true
	var position_at:=rat.global_position
	position_at.y+=0.045
	rat.global_position=position_at
	rat.model.rotation=Vector3(0,0,PI/2)
	rat.model.position.y=0.13*float(rat.data.size)
	var stain:=MeshInstance3D.new()
	var disk:=CylinderMesh.new()
	disk.top_radius=0.21*float(rat.data.size)
	disk.bottom_radius=disk.top_radius
	disk.height=0.008
	disk.radial_segments=14
	stain.mesh=disk
	stain.material_override=RKVisuals.material(Color(0.30,0.065,0.065),0.95,0)
	stain.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stain)
	stain.global_position=position_at+Vector3(0,-0.01,0)
	stain.layers=2 if position_at.y < -1.60 else 1
	records[id]={"species":rat.species,"reward":reward,"volume":VOLUME[rat.species],"state":"floor","rat":rat,"stain":stain,"position":position_at}
	reduce_floor_detail()
	changed.emit()
	return true

func reduce_floor_detail() -> void:
	var detailed:=0
	for id in records:
		var rec: Dictionary=records[id]
		if rec.state=="floor" and rec.rat is RKRat and is_instance_valid(rec.rat):detailed+=1
	if detailed<=MAX_DETAILED_CORPSES:return
	for id in records:
		var rec: Dictionary=records[id]
		if rec.state=="floor" and rec.rat is RKRat and is_instance_valid(rec.rat):
			var proxy:=Node3D.new()
			add_child(proxy)
			proxy.global_position=rec.position
			var data:Dictionary=RKRules.SPECIES[rec.species]
			var scale_body:=float(data.size)
			RKVisuals.shape(proxy,"sphere",Vector3(0,0.09,0)*scale_body,Vector3(0.42,0.20,0.70)*scale_body,data.color)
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

func nearby_corpse() -> int:
	var best:=REACH+0.2
	var result:=0
	for id in records:
		var rec: Dictionary=records[id]
		if rec.state!="floor" or not visible_reachable(rec.position):continue
		var dist:=player.global_position.distance_to(rec.position)
		if dist<best:
			best=dist
			result=id
	return result

func nearby_bag() -> int:
	var result:=0
	var best:=REACH+0.2
	for id in bags:
		var bag: Dictionary=bags[id]
		if bag.state!="floor" or not visible_reachable(bag.position):continue
		var dist:=player.global_position.distance_to(bag.position)
		if dist<best:
			best=dist
			result=id
	return result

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

func collect(id: int) -> bool:
	if not records.has(id):return false
	var rec: Dictionary=records[id]
	if rec.state!="floor" or not visible_reachable(rec.position):return false
	if carried==0:
		carried=next_bag
		next_bag+=1
		bags[carried]={"ids":[],"units":0,"state":"carried","object":null,"position":Vector3.ZERO}
		refresh_hand()
	if load_units()+int(rec.volume)>BAG_MAX:
		notice.emit("Bolsa llena. Déjala en el suelo o cárgala al vehículo.")
		return false
	rec.state="bag"
	bags[carried].ids.append(id)
	bags[carried].units+=int(rec.volume)
	if is_instance_valid(rec.rat):rec.rat.queue_free()
	if is_instance_valid(rec.stain):rec.stain.queue_free()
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

func pickup(id: int) -> bool:
	if carried!=0 or not bags.has(id):return false
	var bag: Dictionary=bags[id]
	if bag.state!="floor" or not visible_reachable(bag.position):return false
	bag.state="carried"
	if is_instance_valid(bag.object):bag.object.queue_free()
	bag.object=null
	carried=id
	refresh_hand()
	changed.emit()
	return true

func deposit() -> bool:
	if carried==0 or not is_instance_valid(vehicle) or not vehicle.can_load(player.global_position) or not player.enabled:return false
	var bag: Dictionary=bags[carried]
	var amount:=0.0
	var count:=0
	for id in bag.ids:
		if records[id].state=="bag":
			amount+=float(records[id].reward)
			count+=1
	if count==0:return false
	# Write cargo journal first. If disk save fails, retain the bag for retry.
	if not Profile.checkpoint_cargo(mission_id,delivered_reward+amount,delivered+count):
		notice.emit("No se pudo registrar la carga. Inténtalo otra vez.")
		return false
	for id in bag.ids:
		records[id].state="delivered"
	bag.state="delivered"
	delivered+=count
	delivered_reward+=amount
	carried=0
	refresh_hand()
	notice.emit("Carga registrada: +"+RKRules.money(amount))
	changed.emit()
	return true
