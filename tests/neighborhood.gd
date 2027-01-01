extends Node
# Geometry and actual integration checks; no test-only decorative map.
var checks:=0
var failures:=0
func check(ok: bool,message: String) -> void:
	checks+=1
	if ok:print("PASS: ",message)
	else:
		failures+=1
		push_error("FAIL: "+message)
func _ready() -> void:
	call_deferred("run")
func overlap_count(items: Array[Rect2]) -> int:
	var overlaps:=0
	for i in range(items.size()):
		for j in range(i+1,items.size()):
			var overlap:=items[i].intersection(items[j])
			if overlap.size.x>.02 and overlap.size.y>.02:
				overlaps+=1
				print("Overlap: ",items[i]," ",items[j])
	return overlaps
func inside_roads(d: RKNeighborhood,p: Vector2) -> bool:
	for r in d.roads:
		if r.has_point(p):return true
	return false
func run() -> void:
	var district:=RKNeighborhood.new()
	add_child(district)
	district.build(0)
	check(district.house_count>=18 and district.structures.size()==district.house_count,"at least eighteen complete neighboring houses")
	check(overlap_count(district.lots)==0,"residential parcel footprints are not stacked")
	var placement:=true
	for r in district.lots:
		placement=placement and not RKNeighborhood.yard().intersects(r)
		for road in district.roads:
			if road.intersects(r):
				var intersection:=road.intersection(r)
				if intersection.get_area()>.05:
					placement=false
					print("Lot on asphalt ",r," ",road)
	check(placement,"houses and gardens remain outside the playable property and asphalt")
	check(overlap_count(district.roads)==0 and district.roads.size()==6,"connected roads have no coplanar overlapping road panels")
	check(inside_roads(district,Vector2(0,18.5)) and inside_roads(district,Vector2(39,21)) and inside_roads(district,Vector2(-39,-29)) and inside_roads(district,Vector2(0,-29)),"main avenue, lateral intersections and rear road connect")
	check(district.crosswalks>=12 and district.painted_lines>=170,"lane markings, crosswalks and stop lines")
	check(district.pole_count>=24 and district.parked_count>=8 and district.urban_props>=80,"lamps, parked vehicles and populated urban fixtures")
	var clear:=true
	for r in district.upright:
		if r.intersects(RKNeighborhood.extraction_lane()):
			clear=false
			print("Vehicle route obstruction: ",r)
	check(clear,"extraction travel and parking lane has no upright scenery")
	check(district.find_children("*","CollisionObject3D",true,false).is_empty() and district.find_children("*","CharacterBody3D",true,false).is_empty(),"visual-only closed buildings, no people or extra physics bodies")
	var lights:=district.find_children("*","SpotLight3D",true,false)
	var valid_lights:=lights.size()==2
	for node in lights:
		var light:SpotLight3D=node
		valid_lights=valid_lights and not light.shadow_enabled and light.light_cull_mask==1 and light.spot_range>=10.0 and (-light.basis.z).dot(Vector3.DOWN)>.99
	check(valid_lights,"low profile real downward-facing street lamps, no basement light bleed")
	var low_count:=district.total_instances
	var low_batch:=district.total_batches
	var all_colored:=true
	var sum_instances:=0
	for child in district.get_node("UrbanBatches").get_children():
		var n:MultiMeshInstance3D=child
		all_colored=all_colored and n.multimesh.use_colors and n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sum_instances+=n.multimesh.instance_count
	check(all_colored and low_count==sum_instances and low_batch<150 and low_count<4000,"low quality scenery optimized into color-instanced batches: "+str(low_count)+" instances in "+str(low_batch)+" batches")
	district.free()
	var house:=RKHouse.new()
	add_child(house)
	house.build(true,1)
	await get_tree().physics_frame
	var actual:=house.get_node_or_null("RKNeighborhood") as RKNeighborhood
	check(is_instance_valid(actual) and actual.house_count>=18,"actual house lobby has the new district")
	check(actual.total_instances>low_count and actual.total_batches<180,"medium detail adds trim and greenery without per-prop draws")
	check(actual.find_children("*","SpotLight3D",true,false).size()==4,"medium profile enables four actual street lamps")
	check(house.get_node_or_null("DecoracionEstatica")!=null and house.doors.has("entrada") and house.doors.has("patio") and house.room_lights.has("sala") and house.room_lights.has("porche"),"existing house decorative meshes, doors and lighting intact")
	house.free()
	print("RK NEIGHBORHOOD: ",checks-failures,"/",checks)
	get_tree().quit(1 if failures else 0)
