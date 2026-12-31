class_name RKCurtain
extends Node3D
## Two opaque linen panels sliding along the real window rail. A lightweight
## shared pleated mesh is stretched/gathered rather than moving a flat rectangle;
## no collisions, path obstacles or per-frame mesh allocations are introduced.

const MOUNT_DEPTH:=0.39
const AIM_PLANE:=0.055
const OUTER_MARGIN:=0.085
const OPEN_PANEL_WIDTH:=0.30
const CLOSED_OVERLAP:=0.018
const SLIDE_TIME:=0.82

static var fabric_mesh: ArrayMesh
static var fabric_texture: ImageTexture
static var fabrics: Dictionary={}

var width:float
var height:float
var curtain_id:String
var target_open:=true
var openness:=1.0
var panels:Array[MeshInstance3D]=[]

func setup(id:String,origin:Vector3,window_width:float,window_height:float,outward:Vector3,quality:int)->void:
	curtain_id=id
	name="Cortina_"+id
	width=window_width
	height=window_height
	# Local x is the horizontal rod axis; positive local z faces indoors.
	var inward:Vector3=-outward
	transform=Transform3D(Basis(Vector3.UP.cross(inward),Vector3.UP,inward),origin+inward*MOUNT_DEPTH)
	var rail:=CylinderMesh.new()
	rail.height=width+0.28
	rail.top_radius=.024;rail.bottom_radius=.024
	rail.radial_segments=12
	rail.rings=1
	var pole:=MeshInstance3D.new()
	pole.mesh=rail
	pole.rotation.z=PI*.5
	pole.position.y=height+.155
	pole.material_override=RKVisuals.material(Color(.28,.22,.17),.62)
	pole.name="Barra"
	pole.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pole)
	for side:float in [-1.0,1.0]:
		# Brackets really connect the rod to the masonry; a finial rests on
		# each rod end instead of leaving the textile floating in the opening.
		var hook:=RKVisuals.shape(self,"box",Vector3(side*(width*.5+.06),height+.155,-.085),Vector3(.038,.048,.17),Color(.28,.22,.17))
		hook.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var anchor:=RKVisuals.shape(self,"box",Vector3(side*(width*.5+.06),height+.155,-.178),Vector3(.074,.102,.026),Color(.28,.22,.17))
		anchor.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var finial:=RKVisuals.shape(self,"sphere",Vector3(side*(width*.5+.135),height+.155,0),Vector3(.085,.085,.085),Color(.43,.34,.24))
		finial.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cloth_color:=Color(.28,.43,.42)
	if id.begins_with("dormitorio"):cloth_color=Color(.42,.53,.57)
	elif id.begins_with("invitados"):cloth_color=Color(.54,.47,.39)
	elif id.begins_with("cocina"):cloth_color=Color(.53,.58,.51)
	elif id.begins_with("lavanderia") or id.begins_with("bodega"):cloth_color=Color(.49,.51,.46)
	for side:float in [-1.0,1.0]:
		var panel:=MeshInstance3D.new()
		panel.name="Tela_izquierda" if side<0.0 else "Tela_derecha"
		panel.mesh=pleated_mesh()
		panel.material_override=fabric(cloth_color)
		# A two-sided opaque sheet is also a real shadow caster when enabled;
		# low quality keeps all dynamic house shadows disabled as before.
		panel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if quality>=1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(panel)
		panels.append(panel)
	_apply_panels()

static func fabric(color:Color)->StandardMaterial3D:
	var key:=str(color)
	if fabrics.has(key):return fabrics[key]
	if not is_instance_valid(fabric_texture):
		var weave:=Image.create(32,32,false,Image.FORMAT_RGB8)
		for y in 32:
			for x in 32:
				var tone:=.91+.055*sin(float(x)*PI*.5)+.035*cos(float(y)*PI*.5)
				if (x+y)%2==0:tone-=.032
				weave.set_pixel(x,y,Color(tone,tone,tone))
		weave.generate_mipmaps()
		fabric_texture=ImageTexture.create_from_image(weave)
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.albedo_texture=fabric_texture
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo=true
	mat.roughness=.95
	fabrics[key]=mat
	return mat

static func pleated_mesh()->ArrayMesh:
	if is_instance_valid(fabric_mesh):return fabric_mesh
	# The fabric remains pleated in every state, including halfway through a
	# reverse. Six vertical bands and forty-eight intervals are sufficient for
	# soft silhouettes, stitched hems and actual 3-D folds at mobile cost.
	var columns:=48
	var rows:Array[float]=[0.0,.018,.065,.32,.66,.94,.982,1.0]
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	var uv:=PackedVector2Array()
	var indices:=PackedInt32Array()
	for r in rows.size():
		var v:float=rows[r]
		for i in columns+1:
			var u:=float(i)/columns
			var phase:=u*TAU*6.0
			var depth:=sin(phase)*.031*(.9+.1*sin(v*PI))
			# Slightly shaped bottom edge; the stitched header stays straight.
			var y:=v+.014*(1.0-v)*(0.5+0.5*cos(phase))
			vertices.append(Vector3(u-.5,y,depth))
			var dz:=cos(phase)*.031*TAU*6.0*(.9+.1*sin(v*PI))
			normals.append(Vector3(-dz,0.0,1.0).normalized())
			var shade:=.96+.035*sin(phase)
			if r in [1,6]:shade*=.88
			if i in [1,columns-1]:shade*=.91
			colors.append(Color(shade,shade,shade,1))
			uv.append(Vector2(u*13,v*20))
	for r in rows.size()-1:
		for i in columns:
			var a:=r*(columns+1)+i
			var b:=a+columns+1
			indices.append_array(PackedInt32Array([a,b,a+1,a+1,b,b+1]))
	var arrays:Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_INDEX]=indices
	fabric_mesh=ArrayMesh.new()
	fabric_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return fabric_mesh

func toggle()->void:
	target_open=not target_open

func update_motion(delta:float)->void:
	var next:=move_toward(openness,1.0 if target_open else 0.0,maxf(0.0,delta)/SLIDE_TIME)
	if is_equal_approx(next,openness):
		return
	openness=next
	_apply_panels()

func _apply_panels()->void:
	var slide:=smoothstep(0.0,1.0,openness)
	var span:=lerpf(width*.5+OUTER_MARGIN+CLOSED_OVERLAP,OPEN_PANEL_WIDTH,slide)
	var outer_edge:=width*.5+OUTER_MARGIN
	for i in panels.size():
		var side:float=-1.0 if i==0 else 1.0
		var panel:MeshInstance3D=panels[i]
		panel.scale=Vector3(span,height+.205,lerpf(.64,1.0,slide))
		# The fabric starts just above the sill and meets the real rod at its
		# upper edge. The two closed panels overlap at the centre by 3.6 cm.
		panel.position=Vector3(side*(outer_edge-span*.5),-.05,0.0 if i==0 else .005)

func exposed_width()->float:
	# Exposed actual glazing width, independent of the outside rod overhang.
	var span:=panels[0].scale.x if not panels.is_empty() else OPEN_PANEL_WIDTH
	return clampf(width-2.0*maxf(0.0,span-OUTER_MARGIN),0.0,width)

func aim_distance(ray_origin:Vector3,ray_direction:Vector3,max_reach:float)->float:
	# A pointer-only plane immediately on the indoor side of the cloth; it
	# works on fabric and exposed glass while never accepting behind the wall.
	var start:=to_local(ray_origin)
	var toward:=global_basis.inverse()*ray_direction
	if start.z<AIM_PLANE+.05 or toward.z>=-.05:return -1.0
	var t:=(AIM_PLANE-start.z)/toward.z
	if t<.07 or t>max_reach:return -1.0
	var point:=start+toward*t
	if absf(point.x)>width*.5+OUTER_MARGIN or point.y<-.05 or point.y>height+.155:return -1.0
	return t
