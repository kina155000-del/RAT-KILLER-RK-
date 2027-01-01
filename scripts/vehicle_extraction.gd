class_name RKExtractionVehicle
extends Node3D
## Original RK pickup and camera transitions. Mission and settlement are owned by Main.
signal arrived
signal departed
signal driver_ready

const MODEL_PATH: String="res://assets/vehicles/rk_extraction_pickup.glb"
static var model_cache: PackedScene
const PARK:=Vector3(0,0.075,18.5)
const ENTRY:=Vector3(-24,0.075,18.5)
const EXIT:=Vector3(27,0.075,18.5)
const YAW: float=-PI*0.5
const ARRIVE_SECONDS:=3.4
const BOARD_SECONDS:=0.72
const DEPART_SECONDS:=3.8
const CAB_SEAT:=Vector3(-0.47,1.78,-0.02)
const LOAD_MARK:=Vector3(-1.25,0,2.50)
const BOARD_MARK:=Vector3(-1.45,0,-0.38)
const REACH:=1.55
const MAX_VISIBLE_BAGS:=12

var state: String="idle"
var player: RKPlayer
var house: RKHouse
var truck: Node3D
var model: Node3D
var cargo: Node3D
var collision: StaticBody3D
var throw_collision: StaticBody3D
var camera: Camera3D
var wheels: Array[Node3D]=[]
var loaded_bags:=0
var cargo_capacity:=8
var truck_level:=1
var progress:=0.0
var boarding_progress:=0.0
var boarding_from: Transform3D
var depart_queued:=false
var arrived_emitted:=false
var departed_emitted:=false
var old_position:=Vector3.ZERO
var spin:=0.0
var bag_material: StandardMaterial3D
var tie_material: StandardMaterial3D

func configure(stage: RKHouse,p: RKPlayer) -> void:
	assert(state=="idle" and truck==null)
	house=stage
	player=p
	name="ExtractionVehicle"
	truck=Node3D.new()
	truck.name="RKPickup"
	add_child(truck)
	truck.rotation.y=YAW
	if model_cache==null:model_cache=ResourceLoader.load(MODEL_PATH,"PackedScene") as PackedScene
	model=model_cache.instantiate() as Node3D
	model.name="PickupModel"
	truck.add_child(model)
	for part in ["Wheel_FL","Wheel_FR","Wheel_BL","Wheel_BR"]:
		var wheel:=model.find_child(part,true,false) as Node3D
		if is_instance_valid(wheel):wheels.append(wheel)
	cargo=Node3D.new()
	cargo.name="CargoBags"
	truck.add_child(cargo)
	truck_level=Profile.equipment_level("truck")
	cargo_capacity=int(Profile.equipment_value("truck"))
	build_capacity_upgrade()
	collision=StaticBody3D.new()
	collision.name="ParkedPickupCollider"
	collision.collision_layer=0
	collision.collision_mask=0
	truck.add_child(collision)
	var col:=CollisionShape3D.new()
	var s:=BoxShape3D.new()
	s.size=Vector3(2.13,2.17,5.45)
	col.shape=s;col.position.y=1.085
	collision.add_child(col)
	throw_collision=StaticBody3D.new()
	throw_collision.collision_layer=0
	throw_collision.collision_mask=0
	truck.add_child(throw_collision)
	_throw_box(Vector3(0,.94,1.46),Vector3(2.02,.18,2.45))
	_throw_box(Vector3(-.97,1.36,1.46),Vector3(.17,.69,2.45))
	_throw_box(Vector3(.97,1.36,1.46),Vector3(.17,.69,2.45))
	_throw_box(Vector3(0,1.36,2.61),Vector3(2.02,.69,.18))
	_throw_box(Vector3(0,1.10,-1.20),Vector3(2.13,2.20,3.12))
	camera=Camera3D.new()
	camera.name="ExtractionCamera"
	camera.fov=67
	camera.near=0.065
	add_child(camera)
	truck.global_position=ENTRY
	old_position=ENTRY
	set_process(false)

func build_capacity_upgrade()->void:
	# The vehicle keeps the same accessible loading footprint. Higher tiers
	# gain visible reinforced bed rails, straps and a cargo-capacity placard.
	if truck_level<=1:return
	var frame:=Node3D.new()
	frame.name="CargoUpgrade"
	truck.add_child(frame)
	var steel:=Color(.16,.22,.25)
	var trim:=Color(.93,.65,.15)
	var h:=.13+.075*float(truck_level-1)
	for x in [-.92,.92]:
		RKVisuals.shape(frame,"box",Vector3(x,1.56+h*.5,1.60),Vector3(.085,h,2.12),steel)
		RKVisuals.shape(frame,"box",Vector3(x,1.58+h,1.60),Vector3(.13,.065,2.22),trim)
		for z in [.65,1.62,2.55]:
			RKVisuals.shape(frame,"box",Vector3(x,1.52+h*.45,z),Vector3(.14,h+.13,.11),steel)
	var plate:=Label3D.new()
	plate.text="RK · "+str(cargo_capacity)+" BOLSAS"
	plate.font_size=28;plate.pixel_size=.0045;plate.modulate=Color(.98,.81,.38)
	plate.position=Vector3(0,1.36,2.73)
	frame.add_child(plate)
	for mesh in frame.find_children("*","MeshInstance3D",true,false):mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func free_bags()->int:
	return maxi(0,cargo_capacity-loaded_bags)

func _throw_box(at: Vector3, dimensions: Vector3) -> void:
	var col:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=dimensions
	col.shape=box
	col.position=at
	throw_collision.add_child(col)

func aimed_zone(view: Camera3D) -> String:
	if state!="parked":return ""
	var start:=view.global_position
	var query:=PhysicsRayQueryParameters3D.create(start,start-view.global_basis.z*3.2,1,[player.get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(query)
	if hit.get("collider")!=collision:return ""
	var local:=truck.to_local(hit.position)
	if local.z>.45:return "cargo"
	if local.x<-.8 and local.z>=-1.65 and local.z<=.45:return "board"
	return ""

func aimed_cargo_target(view: Camera3D, strength: float) -> Vector3:
	if state!="parked":return Vector3.INF
	var start:=view.global_position
	var query:=PhysicsRayQueryParameters3D.create(start,start-view.global_basis.z*strength*1.25,1,[player.get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(query)
	if hit.get("collider")!=collision:return Vector3.INF
	var local:=truck.to_local(hit.position)
	if local.z<.45:return Vector3.INF
	# The broad vehicle collider is struck on its outer rail, not at the
	# intended landing point. Aim a loft into the unobstructed bed centre
	# so it clears the tailgate even when the player throws from farther back.
	return truck.to_global(Vector3(0,1.38,clampf(local.z,1.25,1.55)))

func accepts_thrown(point: Vector3, velocity: Vector3) -> bool:
	if state!="parked" or velocity.y>=0:return false
	var local:=truck.to_local(point)
	return absf(local.x)<.69 and local.z>.63 and local.z<2.30 and local.y>=1.23 and local.y<=1.60

# Only inspect the segment the collision solver actually moved through.
# At low frame rates or after a bounce the bag may cross the bed opening
# between two samples. Never count a segment stopped outside a rail.
func accepts_thrown_segment(previous:Vector3,point:Vector3,velocity:Vector3)->bool:
	if state!="parked" or velocity.y>=0.0:return false
	if accepts_thrown(point,velocity):return true
	var a:=truck.to_local(previous)
	var b:=truck.to_local(point)
	if a.y<1.60 or b.y>1.60 or a.y<=b.y:return false
	var at:=a.lerp(b,(a.y-1.60)/(a.y-b.y))
	return absf(at.x)<.69 and at.z>.63 and at.z<2.30

func begin_arrival() -> bool:
	if state!="idle" or not is_instance_valid(player):return false
	state="arrival"
	progress=0
	player.suspend()
	camera.make_current()
	_follow_arrival(0)
	set_process(true)
	return true

func can_load(from: Vector3) -> bool:
	return state=="parked" and _near(from,LOAD_MARK)

func can_board(from: Vector3) -> bool:
	return state=="parked" and _near(from,BOARD_MARK)

func _near(from: Vector3,marker: Vector3) -> bool:
	var at:=truck.to_global(marker)
	return Vector2(from.x-at.x,from.z-at.z).length()<=REACH and absf(from.y-at.y)<1.8

func load_position() -> Vector3:
	return truck.to_global(LOAD_MARK)

func board_position() -> Vector3:
	return truck.to_global(BOARD_MARK)

# Three off-lane waiting positions beyond the hood, well clear of the
# gate, loading marker and driver's door. Relative to the actual truck.
func helper_parking_position(role:String,slot:int=0)->Vector3:
	# Nine unique curb spaces. The first three are unchanged, three more
	# mirror them across the bay, and the final three use the outer ends.
	var row:float=-3.70 if role=="transport" else (-2.10 if role=="collector" else -.50)
	if slot==0:return truck.global_position+Vector3(5.20,0,row)
	if slot==1:return truck.global_position+Vector3(-5.20,0,row)
	if role=="transport":return truck.global_position+Vector3(5.20,0,1.10)
	if role=="collector":return truck.global_position+Vector3(-5.20,0,1.10)
	return truck.global_position+Vector3(0,0,1.90)

func helper_spawn_position(role:String,slot:int)->Vector3:
	if slot==0:
		var offset:=Vector3(-.65,.12,-.55) if role=="transport" else (Vector3(.65,.12,-.55) if role=="collector" else Vector3(-.65,.12,.70))
		return load_position()+offset
	var spot:=helper_parking_position(role,slot)
	var inward:=Vector3(-signf(spot.x)*1.1,.10,0) if absf(spot.x)>1.0 else Vector3(3.6,.10,0)
	return spot+inward

func board(p: RKPlayer) -> bool:
	if p!=player or not can_board(p.global_position):return false
	state="driver"
	player.suspend()
	boarding_progress=0.0
	boarding_from=player.camera.global_transform
	camera.global_transform=boarding_from
	camera.fov=player.camera.fov
	camera.make_current()
	set_process(true)
	return true

func begin_departure() -> bool:
	if state!="driver" or depart_queued or departed_emitted:return false
	depart_queued=true
	if boarding_progress>=BOARD_SECONDS:_start_departure()
	return true

func _start_departure() -> void:
	state="departure"
	progress=0.0
	collision.collision_layer=0
	throw_collision.collision_layer=0
	camera.fov=67
	_follow_departure(0)
	set_process(true)

func add_cargo(count: int) -> bool:
	if count<=0 or state!="parked" or count>free_bags():return false
	loaded_bags+=count
	# A limited representative physical stack bounds GPU cost regardless of mission length.
	while cargo.get_child_count()<mini(loaded_bags,MAX_VISIBLE_BAGS):
		_make_bag(cargo.get_child_count())
	return true

func _make_bag(i: int) -> void:
	if bag_material==null:
		bag_material=StandardMaterial3D.new()
		bag_material.albedo_color=Color(0.12,0.15,0.14)
		bag_material.roughness=0.88
		tie_material=StandardMaterial3D.new()
		tie_material.albedo_color=Color(0.86,0.65,0.25)
		tie_material.roughness=0.78
	var bag:=Node3D.new()
	bag.name="CargoBag%02d"%i
	var slot:=i%6
	var tier:=floori(float(i)/6.0)
	bag.position=Vector3(-0.43+float(slot%2)*0.86,1.23+float(tier)*0.30,0.69+floorf(float(slot)/2.0)*0.55)
	bag.rotation.y=0.39*float(i)
	cargo.add_child(bag)
	var m:=MeshInstance3D.new()
	var sphere:=SphereMesh.new()
	sphere.radius=0.29;sphere.height=0.43;sphere.radial_segments=9;sphere.rings=5
	m.mesh=sphere;m.material_override=bag_material
	m.scale=Vector3(1.08,0.88,0.92)
	bag.add_child(m)
	var knot:=MeshInstance3D.new()
	var cap:=CylinderMesh.new()
	cap.top_radius=0.065;cap.bottom_radius=0.075;cap.height=0.08;cap.radial_segments=8
	knot.mesh=cap;knot.material_override=tie_material;knot.position=Vector3(0.04,0.22,0)
	bag.add_child(knot)

func _ease(t: float) -> float:
	return t*t*(3.0-2.0*t)

func _pose_truck(pos: Vector3) -> void:
	var d: float=pos.distance_to(old_position)
	spin-=d/0.47
	for wheel in wheels:wheel.rotation.x=spin
	truck.global_position=pos
	old_position=pos

func _follow_arrival(t: float) -> void:
	# Three-quarter side view: the road leads toward the house, pickup in full frame.
	var p:=truck.global_position
	camera.global_position=p+Vector3(6.1-9.0*t,2.9-0.42*t,-6.5)
	camera.look_at(p+Vector3(0,1.08,0),Vector3.UP)

func _follow_departure(t: float) -> void:
	# Low rear three-quarter chase shot transitions to a stationary roadside farewell.
	var p:=truck.global_position
	var moving:=p+Vector3(-5.6,2.7,-5.6)
	var parked:=PARK+Vector3(-2.4,3.4,-7.5)
	camera.global_position=moving.lerp(parked,smoothstep(0.35,0.82,t))
	camera.look_at(p+Vector3(0,1.05,0),Vector3.UP)

func _process(delta: float) -> void:
	match state:
		"arrival":
			progress=minf(1,progress+delta/ARRIVE_SECONDS)
			_pose_truck(ENTRY.lerp(PARK,1.0-pow(1.0-progress,2.0)))
			_follow_arrival(progress)
			if progress>=1.0:
				state="parked"
				collision.collision_layer=1
				throw_collision.collision_layer=64
				player.global_position=Vector3(0.65,0.10,16.05)
				player.rotation.y=0
				player.pitch=-0.10
				player.pivot.rotation.x=player.pitch
				player.camera.make_current()
				set_process(false)
				if not arrived_emitted:
					arrived_emitted=true
					arrived.emit()
		"driver":
			boarding_progress=minf(BOARD_SECONDS,boarding_progress+delta)
			var seat:=Transform3D(truck.global_basis,truck.to_global(CAB_SEAT))
			camera.global_transform=boarding_from.interpolate_with(seat,_ease(boarding_progress/BOARD_SECONDS))
			camera.fov=lerpf(80.0,76.0,_ease(boarding_progress/BOARD_SECONDS))
			if boarding_progress>=BOARD_SECONDS:
				player.global_position=truck.to_global(Vector3(-0.47,1.10,-0.02))
				player.rotation.y=YAW
				player.collision_layer=0
				player.collision_mask=0
				if depart_queued:_start_departure()
				else:
					set_process(false)
					driver_ready.emit()
		"departure":
			progress=minf(1,progress+delta/DEPART_SECONDS)
			_pose_truck(PARK.lerp(EXIT,pow(progress,1.42)))
			player.global_position=truck.to_global(Vector3(-0.47,1.10,-0.02))
			_follow_departure(progress)
			if progress>=1.0:
				state="departed"
				set_process(false)
				if not departed_emitted:
					departed_emitted=true
					departed.emit()
