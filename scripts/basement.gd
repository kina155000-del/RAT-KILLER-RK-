class_name RKBasement
extends Node3D
## A separate physical lower storey. Main-house nav coordinates remain y=0;
## lower rodents use their own floor and footprints, never the stairwell.
const DEPTH:float=3.25
const FLOOR_Y:float=-DEPTH
const STAIR_X0:float=3.2
const STAIR_X1:float=9.18
const STAIR_Z:float=-2.575
const APERTURE:=Rect2(Vector2(3.15,-3.50),Vector2(6.55,1.85))
const ROOM:=Rect2(Vector2(0.10,-8.55),Vector2(10.05,13.95))
var obstacles:Array[Rect2]=[]
var overheads:Array[Dictionary]=[]
var hideouts:Array[Dictionary]=[]
var rng:=RandomNumberGenerator.new()
const NAV_CELL:=.40
const NAV_REGION:=Rect2i(0,-22,27,37)
var nav_grids:Dictionary={}
var art:RKHouseDecor
const WALL:=Color(.39,.43,.41)
const STEEL:=Color(.22,.30,.31)
const WOOD:=Color(.47,.36,.23)
const DARK:=Color(.14,.19,.20)

func is_stair(point:Vector3,radius:float=0.0)->bool:
	return APERTURE.grow(radius).has_point(Vector2(point.x,point.z))

func is_lower(point:Vector3)->bool:
	return point.y < -1.60

func solid(pos:Vector3,size:Vector3,rot:Vector3=Vector3.ZERO)->void:
	var body:=StaticBody3D.new()
	body.position=pos
	body.rotation=rot
	body.collision_layer=1
	body.collision_mask=0
	var shape:=CollisionShape3D.new()
	var box_shape:=BoxShape3D.new()
	box_shape.size=size
	shape.shape=box_shape
	body.add_child(shape)
	add_child(body)

func mesh(pos:Vector3,size:Vector3,color:Color,material_key:String="",rot:Vector3=Vector3.ZERO)->MeshInstance3D:
	var m:=RKVisuals.shape(self,"box",pos,size,color,rot)
	if not material_key.is_empty():m.material_override=RKHouseMaterials.surface(material_key,.85)
	return m

func built_wall(pos:Vector3,size:Vector3)->void:
	mesh(pos,size,WALL,"wall_plaster")
	solid(pos,size)

func prop(p:Vector3,dims:Vector3,blocking:bool=true)->void:
	solid(p,dims)
	if blocking:
		obstacles.append(Rect2(Vector2(p.x-dims.x*.5,p.z-dims.z*.5),Vector2(dims.x,dims.z)))

func build(quality:int)->void:
	name="Sotano"
	rng.randomize()
	art=RKHouseDecor.new(self,quality)
	art.zone="Sotano"
	# Concrete floor and reinforced walls make a real lower room beneath the
	# ground slab. The only opening to the upper floor is the stairwell.
	var center:=ROOM.get_center()
	mesh(Vector3(center.x,FLOOR_Y-.09,center.y),Vector3(ROOM.size.x,.18,ROOM.size.y),WALL,"concrete_floor")
	solid(Vector3(center.x,FLOOR_Y-.09,center.y),Vector3(ROOM.size.x,.18,ROOM.size.y))
	for x in [ROOM.position.x,ROOM.end.x]:
		built_wall(Vector3(x,FLOOR_Y+1.42,center.y),Vector3(.28,2.84,ROOM.size.y+.28))
	for z in [ROOM.position.y,ROOM.end.y]:
		built_wall(Vector3(center.x,FLOOR_Y+1.42,z),Vector3(ROOM.size.x+.28,2.84,.28))
	# Smooth walkable stair collision, with independently modelled stair risers
	# below the continuous plane. No staircase teleport or artificial y changes.
	var length:=STAIR_X1-STAIR_X0
	var slope:float=-atan(DEPTH/length)
	var normal:=Vector3(-sin(slope),cos(slope),0)
	var top_center:=Vector3((STAIR_X0+STAIR_X1)*.5,-DEPTH*.5,STAIR_Z)
	var ramp_size:=Vector3(sqrt(length*length+DEPTH*DEPTH),.16,1.72)
	solid(top_center-normal*.08,ramp_size,Vector3(0,0,slope))
	var steps:=19
	for i in steps:
		var x0:=STAIR_X0+float(i)*length/steps
		var x1:=STAIR_X0+float(i+1)*length/steps
		var y1:float=-float(i+1)*DEPTH/steps
		var riser:=DEPTH/steps
		mesh(Vector3((x0+x1)*.5,y1-riser*.5,STAIR_Z),Vector3(x1-x0+.018,riser,1.70),WOOD,"oak_floor")
		art.piece(Vector3(x0+.035,y1+.005,STAIR_Z),Vector3(.035,.025,1.68),Color(.53,.52,.45))
	# Physical upper balustrade, open only at the top entrance. Guard rails
	# prevent stepping sideways into the opening; lower landing is wide.
	for z in [APERTURE.position.y-.045,APERTURE.end.y+.045]:
		var middle:float=(APERTURE.position.x+APERTURE.end.x)*.5
		solid(Vector3(middle,.48,z),Vector3(APERTURE.size.x,.96,.10))
		for i in 7:
			var x:=APERTURE.position.x+float(i)*APERTURE.size.x/6.0
			art.piece(Vector3(x,.48,z),Vector3(.08,.96,.08),STEEL)
		art.piece(Vector3(middle,.97,z),Vector3(APERTURE.size.x+.12,.10,.13),WOOD)
		art.piece(Vector3(middle,.08,z),Vector3(APERTURE.size.x,.12,.09),STEEL)
	solid(Vector3(APERTURE.end.x+.06,.48,STAIR_Z),Vector3(.10,.96,APERTURE.size.y))
	art.piece(Vector3(APERTURE.end.x+.06,.97,STAIR_Z),Vector3(.13,.10,APERTURE.size.y+.18),WOOD)
	for z in [APERTURE.position.y,STAIR_Z,APERTURE.end.y]:
		art.piece(Vector3(APERTURE.end.x+.06,.48,z),Vector3(.08,.96,.08),STEEL)
	# Three banks of shelving, packed slatted crates, an old water boiler,
	# pipework, workbench and jars/bins. Matching collision below furniture.
	shelf(Vector3(1.25,FLOOR_Y,-7.15),2.60)
	shelf(Vector3(1.25,FLOOR_Y,1.1),2.60)
	shelf(Vector3(8.95,FLOOR_Y,3.75),2.60)
	for p in [Vector3(3.5,FLOOR_Y,-7.70),Vector3(5.0,FLOOR_Y,-7.70),Vector3(8.2,FLOOR_Y,-7.65),Vector3(2.0,FLOOR_Y,4.35),Vector3(6.8,FLOOR_Y,4.45)]:
		crate(p,Vector3(.78,.66,.75))
		crate(p+Vector3(.10,.66,-.02),Vector3(.62,.46,.64),false)
	# Boiler with curved tank, pipe connections, valve and dial inset.
	var b:=Vector3(8.85,FLOOR_Y,-5.90)
	art.piece(b+Vector3(0,.90,0),Vector3(.95,1.72,.95),Color(.46,.53,.53),"cylinder")
	art.piece(b+Vector3(0,1.76,0),Vector3(.95,.20,.95),Color(.34,.41,.41),"sphere")
	art.piece(b+Vector3(0,.12,0),Vector3(1.02,.22,1.02),DARK,"cylinder")
	for yy in [.45,1.46]:art.piece(b+Vector3(0,yy,0),Vector3(1.00,.06,1.00),STEEL,"cylinder")
	art.piece(b+Vector3(0,1.91,0),Vector3(.14,.42,.14),STEEL,"cylinder")
	art.piece(b+Vector3(-.62,2.10,0),Vector3(1.25,.13,.13),STEEL,"cylinder",Vector3(0,0,PI/2))
	art.piece(b+Vector3(0,1.25,.49),Vector3(.24,.055,.24),DARK,"cylinder",Vector3(PI/2,0,0))
	art.piece(b+Vector3(0,1.25,.54),Vector3(.19,.025,.19),Color(.81,.79,.70),"cylinder",Vector3(PI/2,0,0))
	art.piece(b+Vector3(.02,1.27,.56),Vector3(.011,.07,.009),DARK,"box",Vector3(0,0,-.82))
	prop(b+Vector3(0,.91,0),Vector3(1.05,1.82,1.05))
	# Worn worktable, functional open rat refuge under its top.
	var table:=Vector3(4.25,FLOOR_Y,3.85)
	art.piece(table+Vector3(0,.92,0),Vector3(2.0,.13,.90),WOOD)
	prop(table+Vector3(0,.92,0),Vector3(2.0,.13,.90),false)
	for x in [-.86,.86]:
		for z in [-.34,.34]:
			art.piece(table+Vector3(x,.43,z),Vector3(.10,.86,.10),STEEL)
			prop(table+Vector3(x,.43,z),Vector3(.10,.86,.10))
	for x in [-.82,.1,.64]:
		art.piece(table+Vector3(x,1.06,.1),Vector3(.20,.20,.20),Color(.28,.39,.40),"cylinder")
	hideouts.append({"id":"mesa_sotano","point":table,"height":.84})
	# Horizontal pipes fixed to walls, readable cellar detail without clutter.
	for yy in [2.05,2.36]:
		art.piece(Vector3(.30,FLOOR_Y+yy,center.y),Vector3(.10,ROOM.size.y,.10),STEEL,"cylinder",Vector3(PI/2,0,0))
		for z in [-6.6,-2.0,2.5]:
			art.piece(Vector3(.30,FLOOR_Y+yy,z),Vector3(.18,.09,.18),DARK,"cylinder",Vector3(PI/2,0,0))
	art.finish()
	var duplicate_shadows:=find_child("FurnitureContactShadows",true,false)
	if is_instance_valid(duplicate_shadows):duplicate_shadows.queue_free()
	# Dedicated below-grade light layer: upper non-shadowed lights cannot
	# leak through the floor. An actual ceiling facing covers the foundation
	# underside; omit its stair opening so headroom remains visibly real.
	var cut:=ROOM.intersection(APERTURE)
	var ceiling_parts:Array[Rect2]=[
		Rect2(ROOM.position,Vector2(cut.position.x-ROOM.position.x,ROOM.size.y)),
		Rect2(Vector2(cut.end.x,ROOM.position.y),Vector2(ROOM.end.x-cut.end.x,ROOM.size.y)),
		Rect2(Vector2(cut.position.x,ROOM.position.y),Vector2(cut.size.x,cut.position.y-ROOM.position.y)),
		Rect2(Vector2(cut.position.x,cut.end.y),Vector2(cut.size.x,ROOM.end.y-cut.end.y))]
	for rect in ceiling_parts:
		if rect.size.x>.01 and rect.size.y>.01:
			var c:=rect.get_center()
			mesh(Vector3(c.x,-.59,c.y),Vector3(rect.size.x,.035,rect.size.y),WALL,"wall_plaster")
	for node in find_children("*","VisualInstance3D",true,false):
		node.layers=2

func shelf(base:Vector3,length:float)->void:
	for yy in [.62,1.35,2.00]:
		art.piece(base+Vector3(0,yy,0),Vector3(.82,.10,length),WOOD)
		prop(base+Vector3(0,yy,0),Vector3(.82,.10,length),false)
		if yy==.62:overheads.append({"rect":Rect2(Vector2(base.x-.41,base.z-length*.5),Vector2(.82,length)),"height":.57})
		for z in [-.84,0,.84]:
			art.piece(base+Vector3(0,yy+.20,z),Vector3(.48,.30,.50),Color(.47,.39,.27))
			art.piece(base+Vector3(0,yy+.25,z+.26),Vector3(.21,.11,.015),Color(.80,.76,.64))
	for x in [-.38,.38]:
		for z in [-length*.46,length*.46]:
			art.piece(base+Vector3(x,1.05,z),Vector3(.085,2.1,.085),STEEL)
			prop(base+Vector3(x,1.05,z),Vector3(.085,2.1,.085))
	hideouts.append({"id":"estante_"+str(hideouts.size()),"point":base+Vector3(.08,0,0),"height":.57})

func crate(base:Vector3,dims:Vector3,blocking:bool=true)->void:
	var p:=base+Vector3(0,dims.y*.5,0)
	art.piece(p,dims,WOOD)
	for x in [-dims.x*.42,dims.x*.42]:
		for z in [-dims.z*.51,dims.z*.51]:
			art.piece(p+Vector3(x,0,z),Vector3(.08,dims.y+.04,.04),Color(.31,.22,.12))
	for z in [-dims.z*.51,dims.z*.51]:
		art.piece(p+Vector3(0,dims.y*.37,z),Vector3(dims.x+.035,.06,.04),Color(.31,.22,.12))
		art.piece(p+Vector3(0,-dims.y*.36,z),Vector3(dims.x+.035,.06,.04),Color(.31,.22,.12))
	art.piece(p+Vector3(0,.05,dims.z*.52),Vector3(.22,.09,.018),Color(.84,.79,.65))
	prop(p,dims,blocking)

func clear_at(p:Vector3,radius:float=.42,exclude_stair:bool=true,body_height:float=0.0)->bool:
	var xy:=Vector2(p.x,p.z)
	if not ROOM.grow(-radius-.19).has_point(xy):return false
	if exclude_stair and is_stair(p,radius):return false
	for rect in obstacles:
		if rect.grow(radius).has_point(xy):return false
	for headroom in overheads:
		if body_height>float(headroom.height) and (headroom.rect as Rect2).grow(radius).has_point(xy):return false
	return true

func spawn_point(size:float,away:Vector3)->Vector3:
	var radius:=.36*size
	for i in 160:
		var point:=Vector3(rng.randf_range(ROOM.position.x+.55,ROOM.end.x-.55),FLOOR_Y,rng.randf_range(ROOM.position.y+.55,ROOM.end.y-.55))
		if clear_at(point,radius,true,.455*size) and point.distance_to(away)>2.2:return point
	# Guaranteed clear lower aisle between shelves and ramp, not a floor jump.
	return Vector3(4.8,FLOOR_Y,-.25)

func segment_clear(a:Vector3,b:Vector3,size:float)->bool:
	var count:=maxi(1,ceili(a.distance_to(b)/.24))
	for i in range(count+1):
		if not clear_at(a.lerp(b,float(i)/count),size*.35,true,.455*size):return false
	return true

func nav_point(id:Vector2i)->Vector3:
	return Vector3(float(id.x)*NAV_CELL,FLOOR_Y,float(id.y)*NAV_CELL)

func grid_for(size:float)->AStarGrid2D:
	var key:=roundi(size*100)
	if nav_grids.has(key):return nav_grids[key]
	var grid:=AStarGrid2D.new()
	grid.region=NAV_REGION
	grid.cell_size=Vector2(NAV_CELL,NAV_CELL)
	grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for y in range(NAV_REGION.position.y,NAV_REGION.end.y):
		for x in range(NAV_REGION.position.x,NAV_REGION.end.x):
			var id:=Vector2i(x,y)
			grid.set_point_solid(id,not clear_at(nav_point(id),size*.35,true,size*.455))
	nav_grids[key]=grid
	return grid

func nearest(grid:AStarGrid2D,p:Vector3,size:float)->Variant:
	var base:=Vector2i(roundi(p.x/NAV_CELL),roundi(p.z/NAV_CELL))
	var winner:Variant=null
	var best:=INF
	for y in range(-2,3):
		for x in range(-2,3):
			var cell:=base+Vector2i(x,y)
			if not NAV_REGION.has_point(cell) or grid.is_point_solid(cell):continue
			var at:=nav_point(cell)
			var distance:=p.distance_squared_to(at)
			if distance<best and segment_clear(p,at,size):
				best=distance
				winner=cell
	return winner

func route(from:Vector3,to:Vector3,size:float)->Array[Vector3]:
	var path:Array[Vector3]=[]
	from.y=FLOOR_Y;to.y=FLOOR_Y
	if segment_clear(from,to,size):
		path.append(to)
		return path
	var grid:=grid_for(size)
	var first:Variant=nearest(grid,from,size)
	var last:Variant=nearest(grid,to,size)
	if first==null or last==null:return path
	for cell in grid.get_id_path(first,last):
		var point:=nav_point(cell)
		if point.distance_to(from)>.12:path.append(point)
	if not path.is_empty() and segment_clear(path.back(),to,size):path.append(to)
	return path

func choose_refuge(from:Vector3,player:Vector3,size:float)->Dictionary:
	var candidates:Array[Dictionary]=[]
	for info in hideouts:
		var point:Vector3=info.point
		if float(info.height)<.455*size or point.distance_to(from)>8.0 or point.distance_to(player)<1.20:continue
		if not clear_at(point,size*.35,true,.455*size):continue
		candidates.append({"data":info,"score":point.distance_to(from)-point.distance_to(player)*.15})
	candidates.sort_custom(func(a:Dictionary,b:Dictionary):return a.score<b.score)
	for i in mini(3,candidates.size()):
		var info:Dictionary=candidates[i].data
		var path:=route(from,info.point,size)
		if not path.is_empty():return {"id":info.id,"point":info.point,"passage":false,"path":path}
	return {}
