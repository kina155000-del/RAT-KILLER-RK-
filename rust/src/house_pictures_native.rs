//! Native physical artwork and paper prints. Uses existing authored PNG
//! textures and the approved exact measured transforms, never a HUD overlay.
use godot::classes::{BoxMesh,Engine,Label3D,MeshInstance3D,Node3D,QuadMesh,ResourceLoader,SceneTree,Script,StandardMaterial3D,Texture2D};
use godot::classes::base_material_3d::{TextureFilter,TextureParam};
use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use godot::prelude::*;
const WOOD:Color=Color::from_rgba(0.29,0.18,0.095,1.);
const OAK:Color=Color::from_rgba(0.56,0.40,0.23,1.);
const MAT:Color=Color::from_rgba(0.84,0.79,0.66,1.);
const PAPER:Color=Color::from_rgba(0.82,0.76,0.63,1.);
const KEY:&str="rk_house_picture_materials";
fn textured(id:&str)->Gd<StandardMaterial3D>{
 let mut root=Engine::singleton().get_main_loop().and_then(|m|m.try_cast::<SceneTree>().ok()).and_then(|t|t.get_root());
 let mut cache=root.as_ref().filter(|r|r.has_meta(KEY)).map(|r|r.get_meta(KEY).to::<VarDictionary>()).unwrap_or_default();
 if let Some(v)=cache.get(id){return v.to::<Gd<StandardMaterial3D>>();}
 let path=format!("res://assets/house/pictures/{id}.png");let tex=ResourceLoader::singleton().load(&path).expect("Original artwork").cast::<Texture2D>();
 let mut mat=StandardMaterial3D::new_gd();mat.set_texture(TextureParam::ALBEDO,&tex);mat.set_albedo(Color::WHITE);mat.set_roughness(0.82);mat.set_metallic(0.);mat.set_texture_filter(TextureFilter::LINEAR_WITH_MIPMAPS);cache.set(id,&mat);
 if let Some(r)=root.as_mut(){r.set_meta(KEY,&cache.to_variant());}mat
}
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct RKHousePictures{
 #[var] root:Option<Gd<Node3D>>,
 #[var] pub(crate) records:Array<VarDictionary>,
 #[var] layer:i64,
}
#[godot_api]
impl RKHousePictures{
 #[func] pub(crate) fn configure(&mut self,mut parent:Gd<Node3D>,visual_layer:i64){
  self.layer=visual_layer;let mut root=Node3D::new_alloc();root.set_name("CuadrosYTexturasPNG");parent.add_child(&root);self.root=Some(root);
 }
 #[func] fn textured_material(&self,id:GString)->Gd<StandardMaterial3D>{textured(&id.to_string())}
 #[func] fn flat_box(&self,mut parent:Gd<Node3D>,at:Vector3,dims:Vector3,color:Color)->Gd<MeshInstance3D>{
  let mut node=MeshInstance3D::new_alloc();let mut b=BoxMesh::new_gd();b.set_size(dims);node.set_mesh(&b);node.set_position(at);
  let mut visuals=crate::visuals_native::visual_object();let material=visuals.call("material",&[color.to_variant(),0.82_f64.to_variant()]).to::<Gd<StandardMaterial3D>>();node.set_material_override(&material);
  node.set_cast_shadows_setting(ShadowCastingSetting::OFF);node.set_layer_mask(self.layer as u32);parent.add_child(&node);node
 }
 #[func] fn picture(&mut self,id:GString,texture:GString,room:GString,surface:Vector3,normal:Vector3,outer:Vector2,image_size:Vector2,#[opt(default="frame")] kind:GString,#[opt(default="")] caption:GString){
  self.place(&id.to_string(),&texture.to_string(),&room.to_string(),surface,normal,outer,image_size,&kind.to_string(),&caption.to_string());
 }
 fn place(&mut self,id:&str,texture:&str,room:&str,surface:Vector3,normal:Vector3,outer:Vector2,image_size:Vector2,kind:&str,caption:&str){
  let mut holder=Node3D::new_alloc();holder.set_name(id);let up=if normal.y.abs()<0.5{Vector3::UP}else{Vector3::FORWARD};let right=up.cross(normal).normalized_or_zero();
  holder.set_transform(Transform3D::new(Basis::from_cols(right,up,normal),surface));self.root.as_mut().unwrap().add_child(&holder);
  let front=match kind{
   "frame"=>{self.flat_box(holder.clone(),Vector3::new(0.,0.,0.022),Vector3::new(outer.x,outer.y,0.044),WOOD);
    self.flat_box(holder.clone(),Vector3::new(0.,0.,0.046),Vector3::new(outer.x-0.035,outer.y-0.035,0.008),OAK);
    self.flat_box(holder.clone(),Vector3::new(0.,0.,0.052),Vector3::new(outer.x-0.082,outer.y-0.082,0.006),MAT);0.056},
   "existing"=>0.069,
   "paper"=>{self.flat_box(holder.clone(),Vector3::new(0.,0.,0.0015),Vector3::new(outer.x,outer.y,0.003),PAPER);0.004},
   _=>0.003
  };
  let mut quad=QuadMesh::new_gd();quad.set_size(image_size);let mut print=MeshInstance3D::new_alloc();print.set_name(&format!("PNG_{texture}"));print.set_mesh(&quad);print.set_position(Vector3::new(0.,0.,front));print.set_material_override(&textured(texture));print.set_cast_shadows_setting(ShadowCastingSetting::OFF);print.set_layer_mask(self.layer as u32);holder.add_child(&print);
  if !caption.is_empty(){let mut label=Label3D::new_alloc();label.set_name("TextoImpresso");label.set_text(caption);label.set_font_size(24);label.set_pixel_size(0.0019);label.set_outline_size(0);label.set_modulate(Color::from_rgb(0.23,0.14,0.075));label.set_horizontal_alignment(godot::global::HorizontalAlignment::CENTER);label.set_vertical_alignment(godot::global::VerticalAlignment::CENTER);label.set_position(Vector3::new(0.,0.,front+0.0008));label.set_layer_mask(self.layer as u32);holder.add_child(&label);}
  let mut rec=VarDictionary::new();rec.set("id",id);rec.set("texture",texture);rec.set("room",room);rec.set("surface",surface);rec.set("normal",normal);rec.set("front",surface+normal*front);rec.set("image_size",image_size);rec.set("outer",outer);rec.set("kind",kind);rec.set("node",&print);rec.set("layer",self.layer);self.records.push(&rec);
 }
 #[func] pub(crate) fn upper(&mut self){
let zplus=Vector3::BACK;let zminus=Vector3::FORWARD;
self.place("paisaje_andino","andes","sala",Vector3::new(-4.90,2.0,1.46),zplus,Vector2::new(0.82,0.60),Vector2::new(0.455,0.455),"existing","");
self.place("mar_dormitorio","mar","dormitorio",Vector3::new(-7.35,1.90,-2.96),zplus,Vector2::new(0.82,0.60),Vector2::new(0.455,0.455),"existing","");
self.place("calle_invitados","calle_lluvia","invitados",Vector3::new(-6.36,1.92,-5.04),zminus,Vector2::new(0.82,0.60),Vector2::new(0.455,0.455),"existing","");
self.place("abstracto_escalera","abstracto","bodega",Vector3::new(3.15,2.24,-8.55),zplus,Vector2::new(0.82,0.60),Vector2::new(0.455,0.455),"existing","");
self.place("cuadro_calle_sala","calle_lluvia","sala",Vector3::new(-8.85,1.92,1.40),zplus,Vector2::new(0.88,0.72),Vector2::new(0.59,0.59),"frame","");
self.place("foto_familiar","foto_lago","sala",Vector3::new(-3.85,1.92,5.80),zminus,Vector2::new(0.62,0.68),Vector2::new(0.49,0.49),"frame","");
self.place("bodegon_comedor","bodegon","cocina",Vector3::new(3.0,1.88,5.80),zminus,Vector2::new(0.78,0.71),Vector2::new(0.58,0.58),"frame","");
self.place("receta_cocina","receta","cocina",Vector3::new(3.85,1.84,1.40),zplus,Vector2::new(0.56,0.64),Vector2::new(0.51,0.51),"paper","");
self.place("gato_dormitorio","gato","dormitorio",Vector3::new(-3.20,1.92,1.0),zminus,Vector2::new(0.66,0.62),Vector2::new(0.51,0.51),"frame","");
self.place("botanica_dormitorio","botanica","dormitorio",Vector3::new(-10.20,1.92,0.48),Vector3::RIGHT,Vector2::new(0.58,0.66),Vector2::new(0.49,0.49),"frame","");
self.place("foto_invitados","foto_lago","invitados",Vector3::new(-9.65,1.92,-8.60),zplus,Vector2::new(0.64,0.64),Vector2::new(0.51,0.51),"frame","");
self.place("botanica_bano","botanica","bano",Vector3::new(-3.48,1.78,-8.60),zplus,Vector2::new(0.58,0.66),Vector2::new(0.49,0.49),"frame","");
self.place("cartel_lavado","lavado","servicio",Vector3::new(8.70,1.90,1.0),zminus,Vector2::new(0.70,0.70),Vector2::new(0.65,0.65),"paper","");
self.place("cartel_herramientas","taller","servicio",Vector3::new(2.85,1.82,-4.60),zplus,Vector2::new(0.60,0.62),Vector2::new(0.51,0.51),"frame","");
self.place("cuadro_pasillo","abstracto","pasillo",Vector3::new(-1.20,1.88,1.70),Vector3::RIGHT,Vector2::new(0.66,0.68),Vector2::new(0.53,0.53),"frame","");
self.place("paisaje_pasillo","andes","pasillo",Vector3::new(-1.20,1.88,-2.45),Vector3::RIGHT,Vector2::new(0.66,0.68),Vector2::new(0.53,0.53),"frame","");
self.place("mar_pasillo","mar","pasillo",Vector3::new(1.20,1.88,-4.25),Vector3::LEFT,Vector2::new(0.66,0.68),Vector2::new(0.53,0.53),"frame","");
self.place("portada_cuaderno","botanica","dormitorio",Vector3::new(-4.94,0.7975,0.69),Vector3::UP,Vector2::new(0.20,0.20),Vector2::new(0.20,0.20),"cover","");
self.place("portada_revista","calle_lluvia","sala",Vector3::new(-6.56,0.7475,3.58),Vector3::UP,Vector2::new(0.17,0.17),Vector2::new(0.17,0.17),"cover","");
self.place("rotulo_despensa","etiqueta","cocina",Vector3::new(9.52,1.52,4.937),zminus,Vector2::new(0.20,0.20),Vector2::new(0.20,0.20),"label","HARINA");
}
 #[func] pub(crate) fn lower(&mut self){
let y=-3.25_f32;
self.place("cartel_taller_sotano","taller","sotano",Vector3::new(6.10,y+1.77,5.26),Vector3::FORWARD,Vector2::new(0.70,0.70),Vector2::new(0.65,0.65),"paper","");
self.place("cartel_almacen_sotano","etiqueta","sotano",Vector3::new(0.24,y+1.72,-5.45),Vector3::RIGHT,Vector2::new(0.58,0.58),Vector2::new(0.52,0.52),"paper","ALMACÉN");
self.place("rotulo_caja","etiqueta","sotano",Vector3::new(3.65,y+0.38,-7.421),Vector3::BACK,Vector2::new(0.08,0.08),Vector2::new(0.08,0.08),"label","");
}
}
