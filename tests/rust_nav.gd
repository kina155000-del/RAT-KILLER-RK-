extends Node
var checks:=0
var failures:=0
func _ready():call_deferred("run")
func check(ok:bool,desc:String)->void:
	checks+=1;print("PASS: " if ok else "FAIL: ",desc)
	if not ok:failures+=1
func length2(path:Array)->float:
	var total:=0.0
	for i in range(1,path.size()):total+=Vector2(path[i]-path[i-1]).length()
	return total
func length3(path:PackedVector3Array)->float:
	var total:=0.0
	for i in range(1,path.size()):total+=path[i-1].distance_to(path[i])
	return total
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	var rng:=RandomNumberGenerator.new();rng.seed=56892
	var region:=Rect2i(-10,-10,21,21)
	var reference:=AStarGrid2D.new()
	reference.region=region
	reference.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	reference.update()
	var native:=RKRustNavGrid.new();native.configure(region)
	for y in range(region.position.y,region.end.y):
		for x in range(region.position.x,region.end.x):
			var closed:=rng.randf()<.27
			var p:=Vector2i(x,y)
			reference.set_point_solid(p,closed);native.set_point_solid(p,closed)
	var equal_cost:=true
	var safe:=true
	var routes:=0
	for i in 1600:
		var a:=Vector2i(rng.randi_range(-10,10),rng.randi_range(-10,10))
		var b:=Vector2i(rng.randi_range(-10,10),rng.randi_range(-10,10))
		var old:=reference.get_id_path(a,b)
		var new:=native.get_id_path(a,b)
		if old.is_empty()!=new.is_empty():
			print("GRID MISMATCH ",a," ",b," solid=",reference.is_point_solid(a)," ",reference.is_point_solid(b)," old=",old," new=",new)
			equal_cost=false;break
		if new.is_empty():continue
		routes+=1
		if absf(length2(old)-length2(new))>.001:
			print("GRID LENGTH MISMATCH ",a," ",b," old=",length2(old)," new=",length2(new))
			equal_cost=false
		if new.front()!=a or new.back()!=b:safe=false
		for k in range(1,new.size()):
			if reference.is_point_solid(new[k]):safe=false
		for j in range(1,new.size()):
			var delta:Vector2i=new[j]-new[j-1]
			if abs(delta.x)+abs(delta.y)>2:safe=false
			if delta.x!=0 and delta.y!=0:
				if reference.is_point_solid(new[j-1]+Vector2i(delta.x,0)) or reference.is_point_solid(new[j-1]+Vector2i(0,delta.y)):safe=false
	check(equal_cost and routes>100,"1,600 seeded grid routes match Godot reachability and shortest length")
	check(safe,"no blocked cells or diagonal corner cutting")
	var old_graph:=AStar3D.new()
	var new_graph:=RKRustServiceGraph.new()
	for id in 100:
		var point:=Vector3(float(id%10),0,float(id/10))
		old_graph.add_point(id,point);new_graph.add_point(id,point)
	for id in 100:
		for offset in [1,10]:
			if id+offset>=100 or (offset==1 and id%10==9):continue
			old_graph.connect_points(id,id+offset);new_graph.connect_points(id,id+offset)
	for id in [12,22,32,42,52,62,72,82,15,25,35,45,55]:
		old_graph.set_point_disabled(id,true);new_graph.set_point_disabled(id,true)
	var graph_parity:=true
	for i in 300:
		var a:=rng.randi_range(0,99);var b:=rng.randi_range(0,99)
		if old_graph.is_point_disabled(a) or old_graph.is_point_disabled(b):continue
		var old:=old_graph.get_point_path(a,b)
		var new:=new_graph.get_point_path(a,b)
		if old.is_empty()!=new.is_empty() or absf(length3(old)-length3(new))>.001:graph_parity=false
	check(graph_parity,"300 seeded service graph routes preserve physical path costs and disabled reservations")
	check(new_graph.get_available_point_id()==100,"native graph allocates stable unique IDs")
	print("RK NATIVE NAV ",checks-failures,"/",checks," routes=",routes)
	get_tree().quit(1 if failures else 0)
