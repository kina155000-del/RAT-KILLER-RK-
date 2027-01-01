class_name RKBasement
extends Node3D
## A separate physical lower storey. Main-house nav coordinates remain y=0;
## lower rodents use their own floor and footprints; the physical stair is a separate portal.
const DEPTH:float=3.25
const FLOOR_Y:float=-DEPTH
const STAIR_X0:float=5.05
const STAIR_X1:float=9.0
const STAIR_Z:float=-6.95
const APERTURE:=Rect2(Vector2(5.0,-7.72),Vector2(4.58,1.54))
const ROOM:=Rect2(Vector2(0.10,-8.55),Vector2(10.05,13.95))
var obstacles:Array[Rect2]=[]
var obstacle_index:=RKSpatialRectIndex.new()
var overhead_index:=RKSpatialRectIndex.new()
var perches:Array[Dictionary]=[]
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

func stair_surface(x:float)->float:
	return -DEPTH*clampf((x-STAIR_X0)/(STAIR_X1-STAIR_X0),0.0,1.0)

# The last part of the opening is a genuine flat landing beyond the
# sloping collider. Permit floor routes here, not beneath/along its side.
func lower_rat_landing(p:Vector3,radius:float)->bool:
	return p.y<FLOOR_Y+.20 and p.x>=STAIR_X1+radius+.07 and p.x<ROOM.end.x-radius-.19

func on_stair_surface(p:Vector3)->bool:
	return is_stair(p) and absf(p.y-stair_surface(p.x))<.27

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

func prop(p:Vector3,dims:Vector3,blocking:bool=true,climbable:bool=false)->void:
	solid(p,dims)
	var rect:=Rect2(Vector2(p.x-dims.x*.5,p.z-dims.z*.5),Vector2(dims.x,dims.z))
	if blocking:obstacles.append(rect)
	if climbable:perches.append({"rect":rect,"top":p.y+dims.y*.5,"bottom":p.y-dims.y*.5,"name":"sotano_prop_"+str(perches.size())})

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
	var ramp_size:=Vector3(sqrt(length*length+DEPTH*DEPTH),.16,1.44)
	solid(top_center-normal*.08,ramp_size,Vector3(0,0,slope))
	var steps:=17
	for i in steps:
		var x0:=STAIR_X0+float(i)*length/steps
		var x1:=STAIR_X0+float(i+1)*length/steps
		var y1:float=-float(i+1)*DEPTH/steps
		var riser:=DEPTH/steps
		mesh(Vector3((x0+x1)*.5,y1-riser*.5,STAIR_Z),Vector3(x1-x0+.018,riser,1.44),WOOD,"oak_floor")
		art.piece(Vector3(x0+.035,y1+.005,STAIR_Z),Vector3(.035,.025,1.42),Color(.53,.52,.45))
	# Stair stringers and descending hardwood handrail read as a real
	# staircase rather than a bare slope. Posts do not obstruct the tread.
	for side in [-1.0,1.0]:
		var rail_z:float=STAIR_Z+side*.73
		art.piece(top_center+Vector3(0,-.19,side*.72),Vector3(ramp_size.x,.22,.10),DARK,"box",Vector3(0,0,slope))
		art.piece(top_center+Vector3(0,.76,side*.73),Vector3(ramp_size.x,.085,.085),WOOD,"box",Vector3(0,0,slope))
		for i in 5:
			var t:=float(i)/4.0
			art.piece(Vector3(lerpf(STAIR_X0,STAIR_X1,t),-DEPTH*t+.35,rail_z),Vector3(.07,.80,.07),STEEL)
	# Faced concrete on the exposed slab edges, so the garden's grass
	# texture is never visible inside the stair opening. This is visual
	# cladding only; preserve the exact stair and railing collision.
	for edge:float in [-1.0,1.0]:
		var edge_z:=APERTURE.get_center().y+edge*(APERTURE.size.y*.5-.012)
		mesh(Vector3(APERTURE.get_center().x,-.286,edge_z),Vector3(APERTURE.size.x,.574,.025),Color(.52,.51,.47),"concrete_floor")
	mesh(Vector3(APERTURE.end.x-.012,-.286,STAIR_Z),Vector3(.025,.574,APERTURE.size.y),Color(.52,.51,.47),"concrete_floor")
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
	shelf(Vector3(1.25,FLOOR_Y,1.25),2.60)
	shelf(Vector3(9.35,FLOOR_Y,3.75),2.60)
	for p in [Vector3(3.65,FLOOR_Y,-7.82),Vector3(4.80,FLOOR_Y,-7.82),Vector3(7.30,FLOOR_Y,-3.10),Vector3(2.35,FLOOR_Y,4.70),Vector3(6.8,FLOOR_Y,4.66)]:
		crate(p,Vector3(.78,.66,.75))
		crate(p+Vector3(.10,.66,-.02),Vector3(.62,.46,.64),false)
	# Boiler with curved tank, pipe connections, valve and dial inset.
	var b:=Vector3(7.85,FLOOR_Y,-.52)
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
	var table:=Vector3(4.55,FLOOR_Y,3.85)
	art.piece(table+Vector3(0,.92,0),Vector3(2.0,.13,.90),WOOD)
	prop(table+Vector3(0,.92,0),Vector3(2.0,.13,.90),false,true)
	for x in [-.86,.86]:
		for z in [-.34,.34]:
			art.piece(table+Vector3(x,.43,z),Vector3(.10,.86,.10),STEEL)
			prop(table+Vector3(x,.43,z),Vector3(.10,.86,.10))
	for x in [-.82,.1,.64]:
		art.piece(table+Vector3(x,1.06,.1),Vector3(.20,.20,.20),Color(.28,.39,.40),"cylinder")
	hideouts.append({"id":"mesa_sotano","point":table,"height":.84})
	# Stored possessions fill irregular corners while a continuous landing
	# and two walking aisles remain free. Every substantial object has matching
	# collision/rodent navigation; small tools are attached to occupied surfaces.
	shelf(Vector3(1.10,FLOOR_Y,-3.65),1.92)
	shelf(Vector3(8.50,FLOOR_Y,-3.0),1.45)
	crate(Vector3(2.50,FLOOR_Y,-5.8),Vector3(.98,.57,.85))
	crate(Vector3(2.55,FLOOR_Y,-4.74),Vector3(.80,.44,.70))
	crate(Vector3(4.90,FLOOR_Y,-5.45),Vector3(1.05,.78,.85))
	crate(Vector3(5.02,FLOOR_Y,-5.42)+Vector3(0,.78,0),Vector3(.72,.52,.72),false)
	barrel(Vector3(8.02,FLOOR_Y,1.16),.65,.95,Color(.28,.42,.40))
	barrel(Vector3(8.86,FLOOR_Y,1.19),.54,.69,Color(.42,.33,.24))
	barrel(Vector3(1.30,FLOOR_Y,3.25),.72,.78,Color(.33,.45,.48))
	barrel(Vector3(1.43,FLOOR_Y,4.20),.55,.58,Color(.45,.38,.25))
	crate(Vector3(7.75,FLOOR_Y,2.50),Vector3(.92,.53,.77))
	crate(Vector3(7.89,FLOOR_Y,2.52)+Vector3(0,.53,0),Vector3(.64,.47,.58),false)
	# A low bench with open underside gives another genuine refuge.
	var bench:=Vector3(3.25,FLOOR_Y,.1)
	art.piece(bench+Vector3(0,.72,0),Vector3(1.50,.11,.62),WOOD)
	prop(bench+Vector3(0,.72,0),Vector3(1.50,.11,.62),false,true)
	for x in [-.64,.64]:
		for z in [-.24,.24]:
			art.piece(bench+Vector3(x,.34,z),Vector3(.085,.68,.085),STEEL)
			prop(bench+Vector3(x,.34,z),Vector3(.085,.68,.085))
	overheads.append({"rect":Rect2(Vector2(bench.x-.75,bench.z-.31),Vector2(1.50,.62)),"height":.665})
	hideouts.append({"id":"banco_sotano","point":bench,"height":.665})
	for x in [-.45,.15,.48]:
		art.piece(bench+Vector3(x,.86,.07),Vector3(.18,.17,.16),Color(.54,.49,.34),"cylinder")
	# Old tool chest, coiled hose, small tins, scattered papers and wall tools.
	var chest:=Vector3(4.55,FLOOR_Y,5.0)
	crate(chest,Vector3(.95,.45,.56))
	for i in 3:
		art.piece(chest+Vector3(0,.12+float(i)*.11,-.29),Vector3(.69,.018,.025),STEEL)
		art.piece(chest+Vector3(0,.15+float(i)*.11,-.31),Vector3(.26,.04,.05),DARK)
	for i in 12:
		var angle:=float(i)*TAU/12.0
		art.piece(Vector3(2.1+cos(angle)*.35,FLOOR_Y+.045,4.6+sin(angle)*.35),Vector3(.16,.075,.075),DARK,"cylinder",Vector3(0,angle,PI/2))
	for i in 5:
		var q:=Vector3(4.95+float(i%3)*.27,FLOOR_Y+.012,4.85+float(i/3)*.22)
		art.piece(q,Vector3(.26,.012,.18),Color(.66,.64,.53),"box",Vector3(0,float(i)*.37,0))
	for i in 4:
		var tool:=Vector3(4.1+float(i)*.35,FLOOR_Y+1.58,5.20)
		art.piece(tool,Vector3(.06,.62,.06),WOOD,"cylinder",Vector3(0,0,.1*float(i-2)))
		art.piece(tool+Vector3(0,.31,0),Vector3(.24,.12,.075),STEEL)
	# Horizontal pipes fixed to walls.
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
	var architecture:=RKStaticBatches.new()
	architecture.build(self,[])

func shelf(base:Vector3,length:float)->void:
	for yy in [.62,1.35,2.00]:
		art.piece(base+Vector3(0,yy,0),Vector3(.82,.10,length),WOOD)
		prop(base+Vector3(0,yy,0),Vector3(.82,.10,length),false)
		if yy==.62:overheads.append({"rect":Rect2(Vector2(base.x-.41,base.z-length*.5),Vector2(.82,length)),"height":.57})
		# Cardboard cartons, paint cans and jars: varied silhouette by shelf,
		# with lids, taped seams and worn paper labels rather than identical cubes.
		for j in 3:
			var z:float=length*.32*float(j-1)
			if j==1:
				var h:=.25 if yy<1.0 else .32
				var color:=Color(.44,.51,.43) if yy<1.0 else Color(.32,.39,.44)
				art.piece(base+Vector3(-.04,yy+.05+h*.5,z),Vector3(.33,h,.33),color,"cylinder")
				art.piece(base+Vector3(-.04,yy+.06+h,z),Vector3(.36,.045,.36),STEEL,"cylinder")
				art.piece(base+Vector3(.132,yy+.13,z),Vector3(.012,.10,.17),Color(.80,.76,.64))
			else:
				var width:=minf(.49,length*.26)
				var height:=.27+float(j)*.035
				var q:=base+Vector3(.015*float(j-1),yy+.05+height*.5,z)
				art.piece(q,Vector3(.48,height,width),Color(.47,.39,.27) if j==0 else Color(.55,.48,.35),"box",Vector3(0,.08*float(j-1),0))
				art.piece(q+Vector3(0,height*.5+.008,0),Vector3(.105,.018,width*.98),Color(.72,.64,.44))
				art.piece(q+Vector3(.247,.04,0),Vector3(.013,.10,width*.52),Color(.80,.76,.64))
	for x in [-.38,.38]:
		for z in [-length*.46,length*.46]:
			art.piece(base+Vector3(x,1.05,z),Vector3(.085,2.1,.085),STEEL)
			prop(base+Vector3(x,1.05,z),Vector3(.085,2.1,.085))
	hideouts.append({"id":"estante_"+str(hideouts.size()),"point":base+Vector3(.08,0,0),"height":.57})

func barrel(base:Vector3,d:float,h:float,color:Color)->void:
	var p:=base+Vector3(0,h*.5,0)
	art.piece(p,Vector3(d,h,d),color,"cylinder")
	for yy in [.09,h*.40,h*.78,h-.05]:
		art.piece(base+Vector3(0,yy,0),Vector3(d*1.035,.055,d*1.035),STEEL,"cylinder")
	art.piece(base+Vector3(0,h+.016,0),Vector3(d*.87,.035,d*.87),DARK,"cylinder")
	art.piece(base+Vector3(d*.14,h+.04,0),Vector3(.13,.045,.13),STEEL,"cylinder")
	prop(p,Vector3(d,h,d),true,true)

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
	prop(p,dims,blocking,true)

func clear_at(p:Vector3,radius:float=.42,exclude_stair:bool=true,body_height:float=0.0)->bool:
	var xy:=Vector2(p.x,p.z)
	if not ROOM.grow(-radius-.19).has_point(xy):return false
	if exclude_stair and is_stair(p,radius) and not lower_rat_landing(p,radius):return false
	for i in obstacle_index.candidates(obstacles,xy,radius):
		if obstacles[i].grow(radius).has_point(xy):return false
	for i in overhead_index.candidates(overheads,xy,radius,"rect"):
		var headroom:Dictionary=overheads[i]
		if body_height>float(headroom.height) and (headroom.rect as Rect2).grow(radius).has_point(xy):return false
	return true

func spawn_point(size:float,away:Vector3)->Vector3:
	var radius:=.36*size
	for i in 160:
		var point:=Vector3(rng.randf_range(ROOM.position.x+.55,ROOM.end.x-.55),FLOOR_Y,rng.randf_range(ROOM.position.y+.55,ROOM.end.y-.55))
		if clear_at(point,radius,true,.455*size) and not is_stair(point,radius) and point.distance_to(away)>2.2:return point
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
