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
# LIFO working bag, with a list of independent manifests. Existing callers
# can still inspect carried (the active bag) without losing other bags.
var hand:Array[int]=[]
var carried:int:
	get:return hand.back() if not hand.is_empty() else 0
var carry_limit:=1
var reach:=REACH
var assistant:Node3D
var collector:Node3D
var assistants:Array[Node3D]=[]
var collectors:Array[Node3D]=[]
var helper_navigation:LogisticsNavigation
var bag_claims:Dictionary={}
var corpse_claims:Dictionary={}
var combat_claims:Dictionary={}
var claim_motion:Dictionary={}

const Collector=preload("res://scripts/collector_robot.gd")
const LogisticsNavigation=preload("res://scripts/logistics_navigation.gd")
var assisted_bags:=0
const Transporter=preload("res://scripts/logistics_assistant.gd")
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
	carry_limit=clampi(int(Profile.equipment_value("carry")),1,5)
	reach=float(Profile.equipment_value("reach"))
	player.cargo_speed_factor=1.0
	effects=ImpactFX.new()
	add_child(effects)
	effects.prepare_receivers(stage)

func register_death(rat: RKRat, reward: float) -> bool:
	var id:=rat.get_instance_id()
	if records.has(id):return false
	rat.retained=true
	var position_at:=rat.global_position
	position_at.y+=0.045
	rat.global_position=position_at
	var stain:=effects.death(rat,id,position_at)
	records[id]={"species":rat.species,"reward":reward,"volume":VOLUME[rat.species],"state":"floor","rat":rat,"stain":stain,"position":position_at,"source":rat.last_impact.get("source","generic"),"total_burst":rat.get_meta("rk_total_burst",false)}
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
			# Even the budget proxy remains a recognisable stylized exterior
			# silhouette. Avoid recreating a previously detached tail.
			RKVisuals.shape(proxy,"sphere",Vector3(0,0.09,0)*scale_body,Vector3(0.42,0.20,0.70)*scale_body,data.color)
			RKVisuals.shape(proxy,"sphere",Vector3(0.025,.08,-.36)*scale_body,Vector3(.22,.15,.34)*scale_body,data.color.darkened(.15))
			if rec.get("total_burst",false) and rec.source!="pistol":
				RKVisuals.shape(proxy,"sphere",Vector3(.28,.06,0)*scale_body,Vector3(.16,.13,.19)*scale_body,Color(.38,.11,.12),Vector3(0,.4,0))
			else:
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
	if offset.length()>reach or absf(offset.y)>1.45:return false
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
	if not is_instance_valid(player) or not player.enabled or (bags.is_empty() and records.is_empty()):return {}
	var player_position:=player.global_position
	var origin:=player.camera.global_position
	var direction:=-player.camera.global_basis.z
	var ray:=PhysicsRayQueryParameters3D.create(origin,origin+direction*(reach+.6),5,[player.get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	var best:=reach+.6 if hit.is_empty() else origin.distance_to(hit.position)+.02
	var selected: Dictionary={}
	for id in bags:
		var bag: Dictionary=bags[id]
		if bag.state!="floor" or player_position.distance_to(bag.position)>reach or absf(player_position.y-bag.position.y)>1.45:continue
		var t:=_ray_volume(origin,direction,bag.position+Vector3(0,.27,0),Vector3(.27,.30,.24))
		if t<best:
			best=t
			selected={"kind":"pickup","id":id}
	for id in records:
		var rec: Dictionary=records[id]
		if rec.state!="floor" or player_position.distance_to(rec.position)>reach or absf(player_position.y-rec.position.y)>1.45:continue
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

func shared_navigation()->LogisticsNavigation:
	if helper_navigation==null:
		helper_navigation=LogisticsNavigation.new(stage)
		helper_navigation.configure_parking(vehicle)
	return helper_navigation

func start_assistant(slot:int=0,tier:int=-1)->void:
	if tier<0:tier=int(Profile.equipment_value("assistant")) if slot==0 else 0
	if tier<=0 or slot<0 or slot>2:return
	for worker in assistants:
		if worker.slot==slot:return
	var worker:=Transporter.new()
	add_child(worker)
	assistants.append(worker)
	worker.setup(self,stage,vehicle,tier,shared_navigation(),slot)
	if not is_instance_valid(assistant):assistant=worker

func start_collector(slot:int=0,tier:int=-1)->void:
	if tier<0:tier=int(Profile.equipment_value("collector")) if slot==0 else 0
	if tier<=0 or slot<0 or slot>2:return
	for worker in collectors:
		if worker.slot==slot:return
	var worker:=Collector.new()
	add_child(worker)
	collectors.append(worker)
	worker.setup(self,stage,vehicle,tier,shared_navigation(),slot)
	if not is_instance_valid(collector):collector=worker

func assistant_busy()->bool:
	for worker in assistants:
		if is_instance_valid(worker) and not worker.cargo.is_empty():return true
	return false

func free_for_assistant(who:Node3D)->int:
	var free:=vehicle.free_bags()
	for worker in assistants:
		if is_instance_valid(worker) and worker!=who:free-=worker.cargo.size()
	return maxi(0,free)

# Claims coordinate planning only; the state + bag owner checks below are
# the final atomic authority. Stale workers cannot lock a target forever.
func _claims(role:String)->Dictionary:
	return bag_claims if role=="transport" else (corpse_claims if role=="collector" else combat_claims)

func _claim_key(role:String,id:int)->String:return role+":"+str(id)

func clear_claim(role:String,who:Node3D,id:int=0)->void:
	var claims:=_claims(role)
	for key in claims.keys():
		if (id==0 or key==id) and int(claims[key])==who.get_instance_id():
			claims.erase(key)
			claim_motion.erase(_claim_key(role,key))

func claim_available(role:String,id:int,who:Node3D)->bool:
	var claims:=_claims(role)
	if not claims.has(id):return true
	var owner:=instance_from_id(int(claims[id]))
	var key:=_claim_key(role,id)
	if not is_instance_valid(owner) or not owner.is_physics_processing():
		claims.erase(id);claim_motion.erase(key);return true
	var stamp:Dictionary=claim_motion.get(key,{"at":owner.global_position,"frame":Engine.get_physics_frames()})
	if owner.global_position.distance_to(stamp.at)>.50:
		stamp={"at":owner.global_position,"frame":Engine.get_physics_frames()}
	claim_motion[key]=stamp
	# A stuck worker cannot hold another task forever. Only actual movement
	# or a fresh assignment extends this lease, not repeated decisions.
	if owner!=who and Engine.get_physics_frames()-int(stamp.frame)>420:
		claims.erase(id);claim_motion.erase(key);return true
	return owner==who

# Send workers to different local jobs instead of having three large
# bodies converge on the same tiny furniture corner. Exact claims are
# still used for the final pickup and allow nearby opportunistic work.
func _claim_point(role:String,id:int)->Vector3:
	if role=="collector":return records[id].position if records.has(id) and records[id].state=="floor" else Vector3.INF
	if role=="transport":return bags[id].position if bags.has(id) and bags[id].state=="floor" else Vector3.INF
	var target:=instance_from_id(id)
	return target.global_position if is_instance_valid(target) and target is RKRat and not target.dead else Vector3.INF

func claim_zone_available(role:String,id:int,who:Node3D)->bool:
	if not claim_available(role,id,who):return false
	var members:=collectors.size() if role=="collector" else (assistants.size() if role=="transport" else 3)
	if members<2:return true
	var point:=_claim_point(role,id)
	if not point.is_finite():return false
	var claims:=_claims(role)
	for other in claims.keys():
		if int(claims[other])==who.get_instance_id():continue
		if claim_available(role,other,who):continue
		var assigned:=_claim_point(role,other)
		if assigned.is_finite() and absf(point.y-assigned.y)<1.0 and point.distance_to(assigned)<2.25:return false
	return true

func claim_work(role:String,id:int,who:Node3D)->bool:
	if not claim_available(role,id,who):return false
	var claims:=_claims(role)
	if claims.has(id) and int(claims[id])==who.get_instance_id():return true
	clear_claim(role,who)
	claims[id]=who.get_instance_id()
	claim_motion[_claim_key(role,id)]={"at":who.global_position,"frame":Engine.get_physics_frames()}
	return true

func can_pickup()->bool:
	return hand.size()<carry_limit

func can_collect(volume:int)->bool:
	for id in hand:
		if int(bags[id].units)+volume<=capacity:return true
	return can_pickup() and volume<=capacity

func _working_bag(volume:int)->int:
	for i in range(hand.size()-1,-1,-1):
		var id:=hand[i]
		if int(bags[id].units)+volume<=capacity:
			hand.remove_at(i)
			hand.append(id)
			return id
	if not can_pickup() or volume>capacity:return 0
	var id:=next_bag
	next_bag+=1
	bags[id]={"ids":[],"units":0,"state":"carried","object":null,"position":Vector3.ZERO}
	hand.append(id)
	return id

func refresh_hand() -> void:
	if is_instance_valid(carrying_visual):carrying_visual.queue_free()
	carrying_visual=null
	player.cargo_speed_factor=maxf(.65,1.0-maxi(0,hand.size()-1)*float(Profile.equipment_value("handling")))
	if hand.is_empty():return
	carrying_visual=Node3D.new()
	player.camera.add_child(carrying_visual)
	for i in hand.size():
		var view:=bag_mesh(carrying_visual)
		# Keep the reticle and weapon unobstructed; the lower-left cluster grows
		# visibly with the number of independent bags.
		view.position=Vector3(-.47-.10*float(i%3),-.86-.11*float(i/3),-.80-.14*float(i%2))
		view.scale=Vector3.ONE*(.65 if i==0 else .48)
	for node in carrying_visual.find_children("*","VisualInstance3D",true,false):node.layers=player.visual_floor_layer

func load_units() -> int:
	return int(bags[carried].units) if carried!=0 else 0

func total_units()->int:
	var units:=0
	for id in hand:units+=int(bags[id].units)
	return units

func collect(id: int, require_aim: bool=false) -> bool:
	if not records.has(id):return false
	var rec: Dictionary=records[id]
	if rec.state!="floor" or (nearby_corpse()!=id if require_aim else not visible_reachable(rec.position)):return false
	var previous_count:=hand.size()
	var id_bag:=_working_bag(int(rec.volume))
	if id_bag==0:
		notice.emit("Todas las bolsas están llenas. Déjalas o cárgalas.")
		return false
	if hand.size()!=previous_count:refresh_hand()
	_collect_record_into(id,id_bag)
	notice.emit("Recogido: "+str(RKRules.SPECIES[rec.species].name))
	changed.emit()
	return true

func _collect_record_into(id:int,bag_id:int)->void:
	var rec:Dictionary=records[id]
	rec.state="bag"
	bags[bag_id].ids.append(id)
	bags[bag_id].units+=int(rec.volume)
	if is_instance_valid(rec.rat):rec.rat.queue_free()
	effects.remove_owner(id)
	rec.rat=null
	rec.stain=null

func collector_reachable(id:int,who:Node3D)->bool:
	if not is_instance_valid(who) or who not in collectors or not claim_available("collector",id,who) or not records.has(id) or records[id].state!="floor" or vehicle.state!="parked":return false
	var point:Vector3=records[id].position
	var offset:=point-who.global_position
	if offset.length()>float(who.spec.reach) or absf(offset.y)>.9:return false
	var query:=PhysicsRayQueryParameters3D.create(who.global_position+Vector3.UP*.45,point+Vector3.UP*.13,1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func collector_pickup(id:int,who:Node3D)->int:
	if not collector_reachable(id,who) or int(who.pending_bag)!=0:return 0
	var volume:int=records[id].volume
	var bag_id:int=who.active_bag
	if bag_id==0:
		if volume>capacity:return 0
		bag_id=next_bag
		next_bag+=1
		bags[bag_id]={"ids":[],"units":0,"state":"collector","object":null,"position":Vector3.ZERO,"owner":who.get_instance_id()}
	elif not bags.has(bag_id) or bags[bag_id].state!="collector" or int(bags[bag_id].get("owner",0))!=who.get_instance_id() or int(bags[bag_id].units)+volume>capacity:
		return 0
	_collect_record_into(id,bag_id)
	corpse_claims.erase(id)
	changed.emit()
	return bag_id

func collector_drop_safe(point:Vector3,ignore:int)->bool:
	if not point.is_finite():return false
	if not stage.clear_floor_item(point,.29,true) or not bag_space_clear(point,ignore):return false
	var volume:=SphereShape3D.new()
	volume.radius=.265
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=volume
	query.transform=Transform3D(Basis.IDENTITY,point+Vector3.UP*.29)
	query.collision_mask=1|64
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func collector_throw(id:int,who:Node3D)->bool:
	if who not in collectors or not bags.has(id) or bags[id].state!="collector" or int(bags[id].get("owner",0))!=who.get_instance_id() or who.pending_bag!=0 or vehicle.state!="parked":return false
	# Short low arc onto nearby walkable ground, never into the cargo ledger.
	# Use the actual physical floor, check the entire swept arc before releasing.
	var position:Vector3=who.global_position
	var start:Vector3=position+Vector3.UP*.77
	var direction:Vector3=-who.global_basis.z
	var space:=get_world_3d().direct_space_state
	var ball:=SphereShape3D.new()
	ball.radius=.26
	var scan:=PhysicsShapeQueryParameters3D.new()
	scan.shape=ball
	scan.collision_mask=1|64
	var chosen:=Vector3.INF
	var launch:=Vector3.ZERO
	for distance:float in [.85,1.15,1.45,.58]:
		for angle:float in [0.0,PI*.5,-PI*.5,PI,PI*.25,-PI*.25,PI*.75,-PI*.75]:
			var point:=stage.ground_support(position+direction.rotated(Vector3.UP,angle)*distance,position.y,position)
			if not collector_drop_safe(point,id):continue
			var end:=point+Vector3.UP*.29
			var time:=.54
			var velocity:=(end-start)/time+Vector3.UP*4.9*time
			var prev:=start
			var clear:=true
			for step in range(1,8):
				var t:=time*float(step)/7.0
				var at:=start+velocity*t-Vector3.UP*4.9*t*t
				scan.transform=Transform3D(Basis.IDENTITY,prev)
				scan.motion=at-prev
				var sweep:=space.cast_motion(scan)
				if sweep.is_empty() or sweep[0]<.999:
					clear=false
					break
				prev=at
			if clear:
				chosen=point
				launch=velocity
				break
		if chosen.is_finite():break
	if not chosen.is_finite():return false
	var body:=CharacterBody3D.new()
	body.collision_layer=0
	body.collision_mask=1|64
	add_child(body)
	var shape:=CollisionShape3D.new()
	shape.shape=ball;body.add_child(shape)
	var view:=bag_mesh(body)
	view.position.y=-.27
	body.global_position=start
	body.velocity=launch
	var visuals:=body.find_children("*","VisualInstance3D",true,false)
	var floor_layer:=2 if start.y<-1.60 else 1
	for node in visuals:node.layers=floor_layer
	bags[id].state="collector_flying"
	bags[id].object=body
	flying[id]={"body":body,"age":0.0,"fallback":position,"visuals":visuals,"floor_layer":floor_layer,"collector":true,"target":chosen,"owner":who.get_instance_id()}
	changed.emit()
	return true

func _land_collector(id:int,point:Vector3)->void:
	var flight:Dictionary=flying[id]
	var body:CharacterBody3D=flight.body
	var grounded:=stage.ground_support(point,point.y,point) if point.is_finite() else Vector3.INF
	var safe:=collector_drop_safe(grounded,id)
	var owner:=instance_from_id(int(flight.get("owner",0)))
	body.queue_free()
	flying.erase(id)
	if safe:
		place_floor_bag(id,grounded)
		if is_instance_valid(owner) and owner in collectors:owner.dropped_bags+=1
	else:
		# New obstacles or competing bag placement can spoil a throw.
		# Retain the manifest in the robot rather than teleport or lose it.
		bags[id].state="collector"
		bags[id].object=null
		if is_instance_valid(owner) and owner in collectors:
			owner.active_bag=id
			owner.refresh_bag()
		else:
			# A mission teardown frees all records together; if one worker
			# disappears while playing, recover its manifest on nearby ground.
			var fallback:Vector3=flight.fallback
			var recovered:=stage.ground_support(fallback,fallback.y,fallback)
			if recovered.is_finite():place_floor_bag(id,recovered)
	if is_instance_valid(owner) and owner in collectors:owner.pending_bag=0
	changed.emit()

func drop() -> bool:
	if carried==0 or not player.enabled:return false
	# Spread bags across several nearby safe positions instead of stacking
	# them at the same point or refusing an otherwise valid adjacent spot.
	var origin:=player.global_position+(-player.global_basis.z)*0.9
	var point:=Vector3.INF
	var found:=false
	for offset in [Vector3.ZERO,player.global_basis.x*.52,-player.global_basis.x*.52,-player.global_basis.z*.52,player.global_basis.z*.40]:
		point=stage.ground_support(origin+offset,player.global_position.y,player.global_position)
		if not stage.clear_floor_item(point,.28,true) or not visible_reachable(point) or not bag_space_clear(point):continue
		found=true
		break
	if not found:
		notice.emit("No hay espacio para dejar la bolsa aquí.")
		return false
	var id:=carried
	place_floor_bag(id,point)
	hand.erase(id)
	refresh_hand()
	changed.emit()
	return true

func bag_space_clear(point:Vector3,ignore:int=0)->bool:
	for id in bags:
		if id!=ignore and bags[id].state=="floor" and point.distance_to(bags[id].position)<.48:return false
	for id in flying:
		if id!=ignore and flying[id].get("collector",false) and point.distance_to(flying[id].target)<.48:return false
	return true

func place_floor_bag(id:int,point:Vector3)->void:
	var bag:Dictionary=bags[id]
	bag.state="floor"
	bag.owner=0
	bag.position=point
	bag.object=bag_mesh(self)
	bag.object.global_position=point
	for node in bag.object.find_children("*","VisualInstance3D",true,false):node.layers=2 if point.y < -1.60 else 1

func assistant_pickup(id:int,who:Node3D)->bool:
	if who not in assistants or not bags.has(id) or bags[id].state!="floor" or not claim_available("transport",id,who) or vehicle.state!="parked" or mini(int(who.spec.bags),free_for_assistant(who))<=who.cargo.size():return false
	var bag:Dictionary=bags[id]
	if who.global_position.distance_to(bag.position)>float(who.spec.get("reach",1.28)) or absf(who.global_position.y-bag.position.y)>1.0:return false
	var query:=PhysicsRayQueryParameters3D.create(who.global_position+Vector3.UP*.50,bag.position+Vector3.UP*.23,1)
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():return false
	if is_instance_valid(bag.object):bag.object.queue_free()
	bag.object=null
	bag.state="assistant"
	bag.owner=who.get_instance_id()
	bag_claims.erase(id)
	changed.emit()
	return true

func assistant_return(id:int,point:Vector3,who:Node3D)->bool:
	if who not in assistants or not bags.has(id) or bags[id].state!="assistant" or int(bags[id].get("owner",0))!=who.get_instance_id():return false
	if not stage.clear_floor_item(point,.26,true) or not bag_space_clear(point,id):return false
	var volume:=BoxShape3D.new();volume.size=Vector3(.40,.26,.40)
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=volume;q.transform=Transform3D(Basis.IDENTITY,point+Vector3.UP*.24);q.collision_mask=1
	if not get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():return false
	place_floor_bag(id,point)
	changed.emit()
	return true

func assistant_deposit(ids:Array[int],who:Node3D)->bool:
	if who not in assistants or not vehicle.can_load(who.global_position):return false
	if vehicle.free_bags()==0:return false
	for id in ids:
		if not bags.has(id) or int(bags[id].get("owner",0))!=who.get_instance_id():return false
	return _deposit_bags(ids.slice(0,vehicle.free_bags()),"assistant")

func pickup(id: int, require_aim: bool=false) -> bool:
	if not can_pickup() or not bags.has(id):return false
	var bag: Dictionary=bags[id]
	if bag.state!="floor" or (nearby_bag()!=id if require_aim else not visible_reachable(bag.position)):return false
	bag.state="carried"
	bag_claims.erase(id)
	if is_instance_valid(bag.object):bag.object.queue_free()
	bag.object=null
	hand.append(id)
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
	var start:=origin+direction*.15
	if target.is_finite():
		# An overhead release clears the near rail even when crouched.
		# A real obstacle between the hand and that point still prevents it.
		var above_rail:=vehicle.truck.to_global(Vector3(0,2.08,0)).y
		start=origin+Vector3.UP*maxf(.30,above_rail-origin.y)
	var query:=PhysicsRayQueryParameters3D.create(origin,start,1|64,[player.get_rid()])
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
		var time:=clampf(start.distance_to(target)/strength,1.10,1.80)
		body.velocity=(target-start)/time+Vector3.UP*4.9*time
	var id:=carried
	var bag: Dictionary=bags[id]
	bag.state="flying"
	bag.object=body
	var visuals:=body.find_children("*","VisualInstance3D",true,false)
	var floor_layer:=2 if start.y < -1.60 else 1
	for node in visuals:node.layers=floor_layer
	flying[id]={"body":body,"age":0.0,"fallback":player.global_position,"visuals":visuals,"floor_layer":floor_layer}
	hand.erase(id)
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
	place_floor_bag(id,grounded)
	changed.emit()

func _physics_process(delta: float) -> void:
	for id in flying.keys():
		var flight: Dictionary=flying[id]
		var body: CharacterBody3D=flight.body
		flight.age+=delta
		var previous:=body.global_position
		# Integrate constant gravity at the half step; the calculated
		# ballistic target is independent of physics step size.
		body.velocity.y-=4.9*delta
		var contact:=body.move_and_collide(body.velocity*delta)
		body.velocity.y-=4.9*delta
		var at:=body.global_position
		var floor_layer:=2 if at.y < -1.60 else 1
		if floor_layer!=flight.floor_layer:
			flight.floor_layer=floor_layer
			for node in flight.visuals:
				if is_instance_valid(node):node.layers=floor_layer
		if flight.get("collector",false):
			if contact and contact.get_normal().y>.55 and body.velocity.y<0:
				_land_collector(id,at-Vector3.UP*.26)
			elif contact or flight.age>1.3:
				_land_collector(id,Vector3.INF)
			continue
		if is_instance_valid(vehicle) and vehicle.accepts_thrown_segment(previous,at,body.velocity):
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
	if hand.is_empty() or not is_instance_valid(vehicle) or not vehicle.can_load(player.global_position) or not player.enabled:return false
	if vehicle.free_bags()==0:
		notice.emit("Camioneta llena. Regresa al volante para finalizar.")
		return false
	return _deposit_bags(hand.slice(0,vehicle.free_bags()),"carried")

func _deposit_bag(bag_id:int)->bool:
	return _deposit_bags([bag_id],"flying")

# One durable checkpoint for an entire delivered batch (player, assistant,
# or thrown bag). No effect or new coin if the actual save fails.
func _deposit_bags(ids:Array[int],source:String)->bool:
	if ids.is_empty() or not is_instance_valid(vehicle) or vehicle.state!="parked" or ids.size()>vehicle.free_bags():return false
	var amount:=0.0
	var count:=0
	var manifest:Array[int]=[]
	var unique:Array[int]=[]
	for bag_id in ids:
		if not bags.has(bag_id) or bag_id in unique:return false
		var bag:Dictionary=bags[bag_id]
		if bag.state!=source:return false
		unique.append(bag_id)
		for id in bag.ids:
			if id in manifest or not records.has(id) or records[id].state!="bag":return false
			manifest.append(id)
			amount+=float(records[id].reward)
			count+=1
	if count==0:return false
	if not Profile.checkpoint_cargo(mission_id,delivered_reward+amount,delivered+count):
		notice.emit("No se pudo registrar la carga. Inténtalo otra vez.")
		return false
	for id in manifest:
		records[id].state="delivered"
		corpse_claims.erase(id)
	for bag_id in unique:
		bags[bag_id].state="delivered"
		bags[bag_id].owner=0
		bag_claims.erase(bag_id)
		bags[bag_id].object=null
		hand.erase(bag_id)
	delivered+=count
	delivered_reward+=amount
	if source=="assistant":assisted_bags+=unique.size()
	if source=="carried":refresh_hand()
	vehicle.add_cargo(unique.size())
	notice.emit("Carga registrada: "+RKRules.money(amount))
	changed.emit()
	return true
