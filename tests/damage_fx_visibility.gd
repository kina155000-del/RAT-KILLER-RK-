extends Node
const Helper=preload("res://tests/mission_helper.gd")
var game:Node
var checks:=0
var fails:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if ok:print("PASS ",label)
	else:
		fails+=1
		push_error("FAIL: "+label)
func _ready()->void:call_deferred("run")
func die(point:Vector3,source:String="pistol")->int:
	var r:=RKRat.new()
	game.world.add_child(r)
	r.global_position=point
	r.setup("common",game.stage,game.player,1.0)
	r.set_physics_process(false)
	r.impact_fx=game.cleanup.effects
	r.add_to_group("rats")
	game.active_rats+=1
	r.eliminated.connect(game.on_rat_eliminated)
	var id:=r.get_instance_id()
	r.hit(999,source,r.head.global_position,Vector3.FORWARD)
	return id
func mark_check(label:String,point:Vector3,top:float,layer:int)->void:
	var id:=die(point)
	var stain:MeshInstance3D=game.cleanup.records[id].stain
	var y:=stain.global_position.y if is_instance_valid(stain) else -999.0
	print("VISIBILITY ",label," y=",y," measured=",top)
	check(is_instance_valid(stain) and y>=top+.008 and y<top+.09 and stain.layers==layer,label+" mark above receiver with bounded gap")
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1":get_tree().quit(2);return
	Profile.quality=1;Profile.violence=2
	game=load("res://main.tscn").instantiate();add_child(game)
	await get_tree().process_frame
	game.mode=0;game.start_match();await Helper.arrival(game)
	for r in get_tree().get_nodes_in_group("rats"):r.set_physics_process(false)
	var fx=game.cleanup.effects
	check(fx.visual_receivers.size()>12,"cached authored receivers")
	mark_check("front path",Vector3(.35,0,8),.03,1)
	mark_check("oak floor",Vector3(-4.7,0,3.6),.03,1)
	mark_check("tile floor",Vector3(7.25,0,3.4),.03,1)
	mark_check("rug",Vector3(-6.8,0,3.5),.065,1)
	mark_check("garden",Vector3(4.7,0,10.4),-.025,1)
	mark_check("patio",Vector3(-.45,0,-10.9),.0275,1)
	mark_check("cellar",Vector3(5.7,RKBasement.floor_y(),0),RKBasement.floor_y(),2)
	var perch:Dictionary={}
	for entry in game.stage.upper_perches:
		if entry.name=="mesa_sala":perch=entry;break
	check(not perch.is_empty(),"real furniture perch registered")
	if not perch.is_empty():
		var center:Vector2=(perch.rect as Rect2).get_center()
		mark_check("elevated furniture",Vector3(center.x,perch.top,center.y),perch.top,1)
	var id:=die(Vector3(.35,0,8),"pulse_launcher")
	var anchor:Vector3=game.cleanup.records[id].stain.global_position
	check(Vector2(anchor.x-.35,anchor.z-8.0).length()>.10,"existing mark has exposed edge on same support")
	var parts:Array[RigidBody3D]=[]
	for entry in fx.fragments:
		if entry.owner==id:parts.append(entry.node)
	check(parts.size()==8,"full configured mesh and abstract piece count")
	var model:RKRat=game.cleanup.records[id].rat
	for part in parts:
		check(part.collision_layer==0 and part.collision_mask==1 and not part.is_in_group("rats") and part.find_children("*","MeshInstance3D",true,false).size()>0,"existing visual piece, world-only")
	for i in 24:await get_tree().physics_frame
	var separated:=0
	for part in parts:
		if is_instance_valid(part) and part.global_position.distance_to(part.get_meta("rk_piece_origin"))>.28:separated+=1
	check(separated==8,"all pieces separate readably from original pivots")
	check(game.cleanup.records[id].rat==model and game.cleanup.records[id].reward==1.0 and game.earned==0.0,"effect does not alter pickup or payout")
	check(fx.mark_material.albedo_color.r>.92 and fx.mark_material.albedo_color.a>.9,"existing texture no longer double darkened")
	var abstracts:=0
	for part in parts:
		if part.get_meta("rk_abstract_piece",false):abstracts+=1
	check(abstracts==6 and model.model.visible and model.has_node("ArcadeRemnant"),"abstract arcade pieces and visible fur-covered remnant")
	var full_stain:MeshInstance3D=game.cleanup.records[id].stain
	check(full_stain.material_override==fx.full_mark_material and absf((full_stain.mesh as PlaneMesh).size.x-2.0*.50*float(RKRules.species().common.size)*1.65)<.002,"full mark visibly larger on receiving surface")
	print("RK DAMAGE VISIBILITY ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
