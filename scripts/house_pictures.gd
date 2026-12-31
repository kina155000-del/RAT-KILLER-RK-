class_name RKHousePictures
extends RefCounted
## Original ImageGen artwork and paper ephemera. A texture is applied to
## each individual physical print; there is no world-facing HUD overlay.
## Wall prints are flush to actual wall planes and have no new collision.
const FOLDER:="res://assets/house/pictures/"
const WOOD:=Color(.29,.18,.095)
const OAK:=Color(.56,.40,.23)
const MAT:=Color(.84,.79,.66)
const PAPER:=Color(.82,.76,.63)
static var texture_cache:Dictionary={}
static var material_cache:Dictionary={}
var root:Node3D
var records:Array[Dictionary]=[]
var layer:int

func _init(parent:Node3D,visual_layer:int)->void:
	layer=visual_layer
	root=Node3D.new()
	root.name="CuadrosYTexturasPNG"
	parent.add_child(root)

func textured_material(id:String)->StandardMaterial3D:
	if material_cache.has(id):return material_cache[id]
	var path:=FOLDER+id+".png"
	var tex:Texture2D=load(path)
	assert(is_instance_valid(tex),"Missing original house picture "+path)
	texture_cache[id]=tex
	var mat:=StandardMaterial3D.new()
	mat.albedo_texture=tex
	mat.albedo_color=Color.WHITE
	mat.roughness=.82
	mat.metallic=0
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	material_cache[id]=mat
	return mat

func flat_box(parent:Node3D,at:Vector3,dims:Vector3,color:Color)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	var b:=BoxMesh.new()
	b.size=dims
	node.mesh=b
	node.position=at
	node.material_override=RKVisuals.material(color,.82)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers=layer
	parent.add_child(node)
	return node

func picture(id:String,texture:String,room:String,surface:Vector3,normal:Vector3,outer:Vector2,image_size:Vector2,kind:String="frame",caption:String="")->void:
	var holder:=Node3D.new()
	holder.name=id
	var up:=Vector3.UP if absf(normal.y)<.5 else Vector3(0,0,-1)
	var right:=up.cross(normal).normalized()
	holder.transform=Transform3D(Basis(right,up,normal),surface)
	root.add_child(holder)
	var front:=.003
	match kind:
		"frame":
			# Back touches the physical wall, wooden perimeter and paper mat
			# sit in front. The artwork remains fully inside the mat.
			flat_box(holder,Vector3(0,0,.022),Vector3(outer.x,outer.y,.044),WOOD)
			flat_box(holder,Vector3(0,0,.046),Vector3(outer.x-.035,outer.y-.035,.008),OAK)
			flat_box(holder,Vector3(0,0,.052),Vector3(outer.x-.082,outer.y-.082,.006),MAT)
			front=.056
		"existing":
			# Existing authored beveled frames have their mat/print at .058 m
			# from the original centre. Overlay only the old plain artwork.
			front=.069
		"paper":
			flat_box(holder,Vector3(0,0,.0015),Vector3(outer.x,outer.y,.003),PAPER)
			front=.004
		"cover","label":
			front=.003
	var quad:=QuadMesh.new()
	quad.size=image_size
	var print_mesh:=MeshInstance3D.new()
	print_mesh.name="PNG_"+texture
	print_mesh.mesh=quad
	print_mesh.position=Vector3(0,0,front)
	print_mesh.material_override=textured_material(texture)
	print_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print_mesh.layers=layer
	holder.add_child(print_mesh)
	if not caption.is_empty():
		# Real printed text on one paper label, not a UI hint or billboard.
		var label:=Label3D.new()
		label.name="TextoImpresso"
		label.text=caption
		label.font_size=24
		label.pixel_size=.0019
		label.outline_size=0
		label.modulate=Color(.23,.14,.075)
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		label.position=Vector3(0,0,front+.0008)
		label.layers=layer
		holder.add_child(label)
	records.append({"id":id,"texture":texture,"room":room,"surface":surface,"normal":normal,"front":surface+normal*front,"image_size":image_size,"outer":outer,"kind":kind,"node":print_mesh,"layer":layer})

func upper()->void:
	var zplus:=Vector3.BACK
	var zminus:=Vector3.FORWARD
	# Reuse four real frames already modelled into the approved GLB assets.
	picture("paisaje_andino","andes","sala",Vector3(-4.90,2.0,1.46),zplus,Vector2(.82,.60),Vector2(.455,.455),"existing")
	picture("mar_dormitorio","mar","dormitorio",Vector3(-7.35,1.90,-2.96),zplus,Vector2(.82,.60),Vector2(.455,.455),"existing")
	picture("calle_invitados","calle_lluvia","invitados",Vector3(-6.36,1.92,-5.04),zminus,Vector2(.82,.60),Vector2(.455,.455),"existing")
	picture("abstracto_escalera","abstracto","bodega",Vector3(3.15,2.24,-8.55),zplus,Vector2(.82,.60),Vector2(.455,.455),"existing")
	# New wall hangings: deliberate locations away from windows, doors,
	# practical switches, real rodent passages and furniture envelopes.
	picture("cuadro_calle_sala","calle_lluvia","sala",Vector3(-8.85,1.92,1.40),zplus,Vector2(.88,.72),Vector2(.59,.59))
	picture("foto_familiar","foto_lago","sala",Vector3(-3.85,1.92,5.80),zminus,Vector2(.62,.68),Vector2(.49,.49))
	picture("bodegon_comedor","bodegon","cocina",Vector3(3.0,1.88,5.80),zminus,Vector2(.78,.71),Vector2(.58,.58))
	picture("receta_cocina","receta","cocina",Vector3(3.85,1.84,1.40),zplus,Vector2(.56,.64),Vector2(.51,.51),"paper")
	picture("gato_dormitorio","gato","dormitorio",Vector3(-3.20,1.92,1.0),zminus,Vector2(.66,.62),Vector2(.51,.51))
	picture("botanica_dormitorio","botanica","dormitorio",Vector3(-10.20,1.92,.48),Vector3.RIGHT,Vector2(.58,.66),Vector2(.49,.49))
	picture("foto_invitados","foto_lago","invitados",Vector3(-9.65,1.92,-8.60),zplus,Vector2(.64,.64),Vector2(.51,.51))
	picture("botanica_bano","botanica","bano",Vector3(-3.48,1.78,-8.60),zplus,Vector2(.58,.66),Vector2(.49,.49))
	picture("cartel_lavado","lavado","servicio",Vector3(8.70,1.90,1.0),zminus,Vector2(.70,.70),Vector2(.65,.65),"paper")
	picture("cartel_herramientas","taller","servicio",Vector3(2.85,1.82,-4.60),zplus,Vector2(.60,.62),Vector2(.51,.51))
	picture("cuadro_pasillo","abstracto","pasillo",Vector3(-1.20,1.88,1.70),Vector3.RIGHT,Vector2(.66,.68),Vector2(.53,.53))
	picture("paisaje_pasillo","andes","pasillo",Vector3(-1.20,1.88,-2.45),Vector3.RIGHT,Vector2(.66,.68),Vector2(.53,.53))
	picture("mar_pasillo","mar","pasillo",Vector3(1.20,1.88,-4.25),Vector3.LEFT,Vector2(.66,.68),Vector2(.53,.53))
	# PNGs also serve as real textures on furnishings and as printed labels.
	# The cover follows the measured top of the actual notebook (.7975 m).
	picture("portada_cuaderno","botanica","dormitorio",Vector3(-4.94,.7975,.69),Vector3.UP,Vector2(.20,.20),Vector2(.20,.20),"cover")
	picture("portada_revista","calle_lluvia","sala",Vector3(-6.56,.7475,3.58),Vector3.UP,Vector2(.17,.17),Vector2(.17,.17),"cover")
	# Exact panel depth of the cabinet (front face at 4.9375); below the
	# upper trim, away from its curved handle.
	picture("rotulo_despensa","etiqueta","cocina",Vector3(9.52,1.52,4.937),zminus,Vector2(.20,.20),Vector2(.20,.20),"label","HARINA")

func lower()->void:
	var y:=RKBasement.FLOOR_Y
	# Actual lower wall face at z=5.26, left wall at x=.24.
	picture("cartel_taller_sotano","taller","sotano",Vector3(6.10,y+1.77,5.26),Vector3.FORWARD,Vector2(.70,.70),Vector2(.65,.65),"paper")
	picture("cartel_almacen_sotano","etiqueta","sotano",Vector3(.24,y+1.72,-5.45),Vector3.RIGHT,Vector2(.58,.58),Vector2(.52,.52),"paper","ALMACÉN")
	# The lower crate has a crate-front paper plaque. Apply a small PNG to
	# the already modelled plaque, not a new floating box or pickup item.
	picture("rotulo_caja","etiqueta","sotano",Vector3(3.65,y+.38,-7.421),Vector3.BACK,Vector2(.08,.08),Vector2(.08,.08),"label")
