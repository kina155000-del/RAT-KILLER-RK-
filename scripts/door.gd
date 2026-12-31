class_name RKDoor
extends AnimatableBody3D

var door_id: String
var title: String
var target_open := false
var closed_y := 0.0
var swing := 0.0
var angle := 0.0
var leaf_width := 1.0
var leaf_shape: BoxShape3D
const HEIGHT := 2.42
const THICKNESS := 0.12

func setup(id: String, label: String, center: Vector3, width: float, yaw: float, direction: float, opened: bool) -> void:
	door_id=id
	title=label
	name="Puerta_"+id
	closed_y=yaw
	leaf_width=width-0.09
	swing=direction*PI/2
	target_open=opened
	angle=swing if opened else 0.0
	sync_to_physics=false
	collision_layer=1
	collision_mask=0
	position=center-Basis(Vector3.UP,yaw)*Vector3(leaf_width/2,0,0)
	rotation.y=closed_y+angle
	leaf_shape=BoxShape3D.new()
	leaf_shape.size=Vector3(leaf_width,HEIGHT,THICKNESS)
	var col:=CollisionShape3D.new()
	col.shape=leaf_shape
	col.position=Vector3(leaf_width/2,HEIGHT/2,0)
	add_child(col)
	var wood:=Color(0.30,0.19,0.11) if id=="entrada" or id=="patio" else Color(0.47,0.33,0.21)
	RKVisuals.shape(self,"box",col.position,leaf_shape.size,wood)
	for y in [0.63,1.77]:
		for side in [-1,1]:
			RKVisuals.shape(self,"box",Vector3(leaf_width/2,y,side*0.066),Vector3(leaf_width-0.24,0.88,0.025),wood.lightened(0.13))
	for side in [-1,1]:
		RKVisuals.shape(self,"box",Vector3(leaf_width-0.17,1.08,side*0.085),Vector3(0.10,0.22,0.04),Color(0.57,0.48,0.28))
		RKVisuals.shape(self,"box",Vector3(leaf_width-0.22,1.08,side*0.14),Vector3(0.20,0.055,0.09),Color(0.75,0.63,0.36))

func toggle() -> void:
	target_open=not target_open

func update_motion(delta: float) -> void:
	var next:=move_toward(angle,swing if target_open else 0.0,delta*4.5)
	if is_equal_approx(next,angle):
		return
	# Pause the swing if a character occupies the next pose rather than crushing it.
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=leaf_shape
	query.collision_mask=2|4
	query.margin=0.025
	query.transform=Transform3D(Basis(Vector3.UP,closed_y+next),global_position)*Transform3D(Basis.IDENTITY,Vector3(leaf_width/2,HEIGHT/2,0))
	if not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
		return
	angle=next
	rotation.y=closed_y+angle

func near_footprint(point:Vector3,radius:float)->bool:
	# Hinge-centered bound covers the leaf in every open/closed orientation.
	var d:=point-global_position
	var reach:=leaf_width+radius+THICKNESS*.5+radius
	return d.x*d.x+d.z*d.z<=reach*reach

func blocks_point(point: Vector3,radius: float) -> bool:
	var p:=to_local(point)
	return p.x>=-radius and p.x<=leaf_width+radius and absf(p.z)<=THICKNESS/2+radius
