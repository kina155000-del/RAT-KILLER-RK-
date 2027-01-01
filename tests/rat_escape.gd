extends Node
var stage:RKHouse
var target:Node3D
var tests:=0
var failures:=0
func _ready()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	tests+=1
	print("PASS: " if ok else "FAIL: ",label)
	if not ok:failures+=1
func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
func make(type:String,point:Vector3)->RKRat:
	var r:=RKRat.new()
	stage.add_child(r)
	r.position=point
	r.setup(type,stage,target,1.0)
	r.add_to_group("rats")
	r.rng.seed=1337
	r.vertical.cooldown=60.0
	r.escape.awareness_clock=0.0
	r.set_physics_process(false)
	return r
func release(r:RKRat)->void:
	r.queue_free()
	await ticks(2)
func run()->void:
	Profile.quality=0
	stage=RKHouse.new()
	add_child(stage);stage.build(false,0)
	target=Node3D.new();add_child(target)
	target.position=Vector3(-4.7,0,-1.1)
	await ticks(3)
	var r:=make("common",Vector3(-5.95,0,-.80))
	r.set_physics_process(true)
	await ticks(12)
	check(r.escape.awake() and r.escape.frantic(),"nearby threat is detected automatically")
	check(r.escape.escapes>0 and r.escape.managed_route,"autonomous bounded tactical route")
	check(r.refuge_id=="cama","prioritizes real bed cover rather than fleeing blindly")
	await ticks(100)
	check(r.hiding and r.position.distance_to(stage.rat_hideouts[0].point)<.45,"rodent physically enters terrain refuge")
	check(r.collision_layer==4 and r.visible,"refuge keeps rat visible and hittable")
	var before:=r.hp
	r.hit(1)
	check(not r.hiding and r.hp==before-1 and r.escape.panic>.8,"hit breaks hiding and triggers panic")
	await release(r)
	# Noise on the same storey can be heard even without sight.
	target.position=Vector3(0,0,4.9)
	r=make("fast",Vector3(-4.3,0,-3.94))
	target.set_meta("rk_rat_noise",{"position":target.position,"radius":12.0,"frame":Engine.get_physics_frames()})
	r.escape.tick(.25)
	check(r.escape.alarms==1 and r.escape.awake(),"accepted attack alarm heard in nearby room")
	check(r.escape.pace_multiplier()>1.1,"panic produces a bounded burst")
	var remembered:Vector3=r.escape.threat
	target.position=Vector3(8.5,RKBasement.floor_y(),-6.0)
	r.escape.awareness_clock=0
	r.escape.tick(.25)
	check(r.escape.threat==remembered and not r.escape.visible_threat,"cannot track player crossing storeys")
	r.escape.tick(6.0)
	check(not r.escape.awake() and r.escape.pace_multiplier()==1.0,"danger memory expires and speed returns to normal")
	await release(r)
	# Refuge history reduces repeated circles and route interception causes replan.
	target.remove_meta("rk_rat_noise")
	target.position=Vector3(-4.7,0,-1.1)
	r=make("mouse",Vector3(-5.95,0,-.80))
	r.escape.remember(target.position,4.0,1.0)
	var a:=r.escape.estimate(stage.rat_hideouts[0].point,r.position,"hide","cama")
	r.escape.last_refuge="cama"
	var b:=r.escape.estimate(stage.rat_hideouts[0].point,r.position,"hide","cama")
	check(b<a-2.0,"recently used shelter is penalized")
	r.escape.managed_route=true;r.escape.escape_kind="run";r.escape.route_age=1
	r.refuge_path.assign([Vector3(-4.5,0,-1.0)])
	r.escape.remember(Vector3(-4.5,0,-1.0),3,1)
	check(r.escape.route_unsafe(),"intercepted route is invalidated")
	r.escape.record_goal()
	check(not r.escape.managed_route and r.escape.recent.size()==1,"visited destination is remembered")
	await release(r)
	# Explicit per-frame budget, including dense populations.
	r=make("common",Vector3(-4.6,0,3.6))
	stage.set_meta("rat_escape_frame",-1)
	check(r.escape.reserve_route() and r.escape.reserve_route() and not r.escape.reserve_route(),"at most two tactical plans per house per physics frame")
	await ticks(1)
	check(r.escape.reserve_route(),"next frame grants a new route token")
	await release(r)
	var lower:=make("common",Vector3(2.65,RKBasement.floor_y(),-7.15))
	target.position=Vector3(3.0,0,-7.15)
	target.set_meta("rk_rat_noise",{"position":target.position,"radius":12.0,"frame":Engine.get_physics_frames()})
	lower.escape.tick(.3)
	check(not lower.escape.awake() and lower.escape.alarms==0,"noise is scoped to current floor")
	target.position=Vector3(3.5,RKBasement.floor_y(),-7.15)
	lower.escape.awareness_clock=0
	lower.escape.tick(.3)
	check(lower.escape.awake() and lower.escape.choose_route(),"lower rat chooses real tactical cellar route")
	var correct:=true
	for p in lower.refuge_path:correct=correct and absf(p.y-RKBasement.floor_y())<.01
	check(correct,"every cellar waypoint stays on lower floor")
	await release(lower)
	var hostile:=make("mutant",Vector3(-5,0,2.6))
	hostile.escape.remember(Vector3(-5,0,-3.4),3,1)
	check(hostile.escape.pace_multiplier()==1.0 and not hostile.escape.choose_route(),"aggressive mutant retains its combat role")
	await release(hostile)
	# Actual imported full/lite models have shared organic maps; emissive
	# mutation accents and gold remain recognizable. No per-instance materials.
	var art_ok:=true
	for id in RKRules.species():
		for lite in [false,true]:
			var first:=RKVisuals.rat_model(id,lite)
			var second:=RKVisuals.rat_model(id,lite)
			var body:MeshInstance3D=first.find_child("RatBody",true,false)
			var body2:MeshInstance3D=second.find_child("RatBody",true,false)
			var tail:MeshInstance3D=first.find_child("TailBase",true,false)
			var mat:=body.get_surface_override_material(0) as StandardMaterial3D
			var tm:=tail.get_surface_override_material(0) as StandardMaterial3D
			art_ok=art_ok and mat!=null and tm!=null and mat.albedo_texture!=null and tm.albedo_texture!=null and mat.albedo_texture!=tm.albedo_texture and mat.uv1_triplanar and mat==body2.get_surface_override_material(0)
			first.free();second.free()
	check(art_ok,"seven species full/lite share new dirty fur and distinct tail textures")
	print("RK RAT ESCAPE ",tests-failures,"/",tests)
	get_tree().quit(1 if failures else 0)
