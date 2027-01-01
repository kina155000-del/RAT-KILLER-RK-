extends Node
var checks:=0
var fails:=0
var arrived_count:=0
var departed_count:=0
var ready_count:=0
var stage: RKHouse
var p: RKPlayer
var v: RKExtractionVehicle

func ck(ok: bool,msg: String) -> void:
	checks+=1
	if ok:print("PASS: ",msg)
	else:
		fails+=1
		push_error("FAIL: "+msg)

func _ready() -> void:call_deferred("run")
func ticks(n: int) -> void:
	for i in n:await get_tree().physics_frame

func run() -> void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or not OS.get_environment("XDG_DATA_HOME").contains("rk_vehicle_qa"):
		get_tree().quit(2);return
	Profile.quality=0
	RKPlayer.bind_inputs()
	stage=RKHouse.new();add_child(stage);stage.build(false,0)
	p=RKPlayer.new();add_child(p);p.setup();p.position=Vector3(0,0.1,8.7)
	v=RKExtractionVehicle.new();add_child(v);v.configure(stage,p)
	v.arrived.connect(func():arrived_count+=1)
	v.departed.connect(func():departed_count+=1)
	v.driver_ready.connect(func():ready_count+=1)
	ck(v.model!=null and v.wheels.size()==4,"real GLB pickup and all four wheel pivots")
	ck(v.truck.global_position==RKExtractionVehicle.entry(),"arrival begins on actual street")
	ck(not v.begin_departure() and not v.board(p),"cannot depart or board before parking")
	ck(v.begin_arrival() and not v.begin_arrival(),"arrival explicit and single")
	ck(not p.enabled and v.camera.current and v.collision.collision_layer==0,"arrival camera and suspended player, no moving collision")
	await get_tree().create_timer(1.1).timeout
	ck(v.truck.global_position.x>RKExtractionVehicle.entry().x and v.truck.global_position.x<RKExtractionVehicle.park().x,"pickup travels along road before parking")
	ck(absf(v.truck.global_position.z-RKExtractionVehicle.park().z)<0.001 and absf(v.spin)>0.1,"straight road route and wheel rotation")
	await v.arrived
	ck(arrived_count==1 and v.state=="parked" and v.truck.global_position.is_equal_approx(RKExtractionVehicle.park()),"actual arrival event only after parked")
	ck(v.collision.collision_layer==1 and p.camera.current and not p.enabled,"arrival restores player view, main owns resume")
	ck(not stage.clear_at(Vector3(0,0,16.0)),"rat spawn/navigation bounds unchanged beyond yard")
	ck(p.position.x<1.1 and p.position.z>15.0,"player disembarks onto curb within actual gate opening")
	# Real player movement crosses opening, not teleporting through collider.
	p.resume_inputs()
	var z:=p.position.z
	Input.action_press("rk_forward")
	await ticks(155)
	Input.action_release("rk_forward")
	ck(p.position.z<12.7 and p.position.z<z-2 and p.position.y>-.20,"real walking from truck through gate onto yard")
	Input.action_press("rk_back")
	await ticks(145)
	Input.action_release("rk_back")
	ck(p.position.z>14.6 and p.position.y>-.2,"real walking back from yard to pickup curb")
	# Physical bay boundary prevents falling off the extension.
	p.position=Vector3(5.4,.1,16.0);p.rotation.y=0
	Input.action_press("rk_right")
	await ticks(90);Input.action_release("rk_right")
	ck(p.position.x<6.2 and p.position.y>-.2,"roadside bay boundary keeps player on supported ground")
	p.position=v.load_position()+Vector3(0,0,-0.30);await ticks(4)
	ck(v.can_load(p.position) and not v.can_board(p.position),"rear cargo reach independent of driver reach")
	ck(not v.can_load(Vector3(0,0,6)) and not v.can_board(Vector3(0,0,6)),"interaction cannot happen from house")
	v.add_cargo(1);v.add_cargo(3);v.add_cargo(-1)
	ck(v.loaded_bags==4 and v.cargo.get_child_count()==4,"physical tied bag stack reflects actual deposits")
	ck(not v.add_cargo(100) and v.loaded_bags==4 and v.free_bags()==4 and v.add_cargo(4) and v.loaded_bags==8 and not v.add_cargo(1),"actual eight-bag limit rejects overflow")
	p.position=v.board_position();await ticks(3)
	ck(v.can_board(p.position) and not v.can_load(p.position),"driver reach distinct")
	ck(v.board(p) and v.state=="driver" and not p.enabled,"explicit boarding suspends walking and firing")
	await v.driver_ready
	ck(ready_count==1 and v.camera.current and v.camera.global_position.distance_to(v.truck.to_global(RKExtractionVehicle.cab_seat()))<0.05,"camera actually enters modeled cab")
	ck(p.collision_layer==0 and p.global_position.distance_to(v.truck.global_position)<2.0,"player physically aboard without collider conflict")
	ck(departed_count==0 and v.state=="driver","no result/departure before explicit go")
	ck(v.begin_departure() and not v.begin_departure(),"explicit go accepted once")
	await get_tree().create_timer(.8).timeout
	ck(v.state=="departure" and v.truck.global_position.x>0 and departed_count==0,"truck moving before callback")
	await v.departed
	ck(departed_count==1 and v.state=="departed" and v.truck.global_position.is_equal_approx(RKExtractionVehicle.exit_position()),"departure event after actual road motion")
	ck(not v.begin_departure() and departed_count==1,"no duplicate settlement signal")
	ck(p.global_position.distance_to(v.truck.global_position)<2.0,"player follows pickup departure")
	print("RK VEHICLE CHECKS ",checks-fails,"/",checks)
	get_tree().quit(1 if fails else 0)
