//! Exact native décor batching and authored fallback pieces captured from the
//! original deterministic design functions. Existing GLB artwork remains primary.
use godot::prelude::*;
use godot::classes::{Node3D,Engine,SceneTree,Window,ResourceLoader,PackedScene,MeshInstance3D,PrimitiveMesh,BoxMesh,SphereMesh,CylinderMesh,PlaneMesh,MultiMesh,MultiMeshInstance3D,StandardMaterial3D,Script};
use godot::classes::{base_material_3d::Flags,geometry_instance_3d::ShadowCastingSetting,multi_mesh::TransformFormat};
use crate::{visuals_native::RKVisuals,house_materials_native::RKHouseMaterials};
use serde_json::Value;
use std::sync::OnceLock;
fn root()->Option<Gd<Window>>{Engine::singleton().get_main_loop().and_then(|m|m.try_cast::<SceneTree>().ok()).and_then(|t|t.get_root())}
fn cache()->VarDictionary{if let Some(mut tree)=root(){if tree.has_meta("rk_house_decor_art"){return tree.get_meta("rk_house_decor_art").to::<VarDictionary>();}let d=VarDictionary::new();tree.set_meta("rk_house_decor_art",&d.to_variant());d}else{VarDictionary::new()}}
fn optimized()->bool{root().and_then(|r|r.get_node_or_null("Profile")).is_some_and(|p|p.get("performance_mode").to::<bool>())}
fn v(x:f32,y:f32,z:f32)->Vector3{Vector3::new(x,y,z)}
fn vec(a:&Value)->Vector3{v(a[0].as_f64().unwrap() as f32,a[1].as_f64().unwrap() as f32,a[2].as_f64().unwrap() as f32)}
fn color(a:&Value)->Color{Color::from_rgba(a[0].as_f64().unwrap() as f32,a[1].as_f64().unwrap() as f32,a[2].as_f64().unwrap() as f32,a[3].as_f64().unwrap() as f32)}
fn authored()->&'static Value{static DATA:OnceLock<Value>=OnceLock::new();DATA.get_or_init(||serde_json::from_str(include_str!("house_decor_authored.json")).expect("exact authored decorative fallback records"))}
fn instance_material()->Gd<StandardMaterial3D>{if let Some(mut root)=root(){if root.has_meta("rk_decor_instance_material"){return root.get_meta("rk_decor_instance_material").to::<Gd<StandardMaterial3D>>();}let material=make_instance();root.set_meta("rk_decor_instance_material",&material.to_variant());material}else{make_instance()}}
fn make_instance()->Gd<StandardMaterial3D>{let mut m=StandardMaterial3D::new_gd();m.set_albedo(Color::WHITE);m.set("vertex_color_use_as_albedo",&true.to_variant());m.set_flag(Flags::SRGB_VERTEX_COLOR,true);m.set_roughness(0.82);m}
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct RKHouseDecor{
 #[var] parent:Option<Gd<Node3D>>,
 #[var] quality:i64,
 #[var] batches:VarDictionary,
 #[var] primitive_meshes:VarDictionary,
 #[var] artwork_loaded:VarDictionary,
 #[var] art_root:Option<Gd<Node3D>>,
 #[var] #[init(val="Exterior".into())] zone:GString,
 #[var] offset:Vector3,
}
#[godot_api]
impl RKHouseDecor{
 #[func] pub(crate) fn configure(&mut self,parent:Gd<Node3D>,quality:i64){self.parent=Some(parent);self.quality=quality;}
 #[func] fn art_cache()->VarDictionary{cache()}
 #[func] fn piece(&mut self,pos:Vector3,size:Vector3,col:Color,#[opt(default="box")] kind:GString,#[opt(default=Vector3::ZERO)] rot:Vector3,#[opt(default=0.)] emission:f64){let grass=self.zone=="Avenida"&&kind=="box"&&col==Color::from_rgb(0.24,0.33,0.29);let colored=optimized()&&emission==0.&&!grass&&col.a==1.;let key=if colored{format!("{}|{kind}|instance_color",self.zone)}else{format!("{}|{kind}|{}|{}",self.zone,col.to_variant().stringify(),emission.to_variant().stringify())};
 if !self.batches.contains_key(key.as_str()){let mut row=VarDictionary::new();row.set("zone",&self.zone);row.set("kind",&kind);row.set("color",col);row.set("emission",emission);row.set("transforms",&VarArray::new());row.set("colors",&VarArray::new());row.set("colored",colored);self.batches.set(key.as_str(),&row);}
 let data=self.batches.get_or_nil(key.as_str()).to::<VarDictionary>();let mut transforms=data.get_or_nil("transforms").to::<VarArray>();let mut colors=data.get_or_nil("colors").to::<VarArray>();transforms.push(&Transform3D::new(Basis::from_euler(EulerOrder::YXZ,rot)*Basis::from_scale(size),pos+self.offset).to_variant());colors.push(&col.to_variant());
 }
 #[func] fn mesh_for(&mut self,kind:GString)->Gd<PrimitiveMesh>{if let Some(x)=self.primitive_meshes.get(&kind){return x.to::<Gd<PrimitiveMesh>>();}let mesh:Gd<PrimitiveMesh>=match kind.to_string().as_str(){"sphere"=>{let mut m=SphereMesh::new_gd();m.set_radial_segments(10);m.set_rings(5);m.upcast()},"cylinder"|"cone"=>{let mut m=CylinderMesh::new_gd();m.set_radial_segments(10);if kind=="cone"{m.set_top_radius(0.);}m.upcast()},_=>BoxMesh::new_gd().upcast()};self.primitive_meshes.set(&kind,&mesh);mesh}
 #[func] fn load_art(&mut self,name:GString)->bool{if let Some(x)=self.artwork_loaded.get(&name){return x.to::<bool>();}let path=format!("res://assets/house/{name}.glb");if !ResourceLoader::singleton().exists(&path){godot_error!("RK missing custom room model: {path}");self.artwork_loaded.set(&name,false);return false;}
 let mut cache=cache();let scene=if let Some(x)=cache.get(&name){x.to::<Gd<PackedScene>>()}else{let Some(x)=ResourceLoader::singleton().load(&path)else{self.artwork_loaded.set(&name,false);return false;};let scene=x.cast::<PackedScene>();cache.set(&name,&scene);scene};
 if self.art_root.as_ref().is_none_or(|r|!r.is_instance_valid()){let mut node=Node3D::new_alloc();node.set_name("RK_Furniture_Art");self.parent.as_mut().unwrap().add_child(&node);self.art_root=Some(node);}
 let Some(mut model)=scene.instantiate().and_then(|n|n.try_cast::<Node3D>().ok())else{self.artwork_loaded.set(&name,false);return false;};model.set_name(&format!("Art_{name}"));self.art_root.as_mut().unwrap().add_child(&model);for child in model.find_children_ex("*").type_("MeshInstance3D").owned(false).done().iter_shared(){let mut mesh=child.cast::<MeshInstance3D>();let shadow=self.quality>=1&&mesh.get_name().to_string().starts_with("Shadow_");mesh.set_cast_shadows_setting(if shadow{ShadowCastingSetting::ON}else{ShadowCastingSetting::OFF});}self.artwork_loaded.set(&name,true);true}
 #[func] fn finish(&mut self){let mut node=Node3D::new_alloc();node.set_name("DecoracionEstatica");self.parent.as_mut().unwrap().add_child(&node);for (_,data) in self.batches.clone().iter_shared(){let d=data.to::<VarDictionary>();let kind=d.get_or_nil("kind").to::<GString>();let zone=d.get_or_nil("zone").to::<GString>();let col=d.get_or_nil("color").to::<Color>();let colored=d.get_or_nil("colored").to::<bool>();let transforms=d.get_or_nil("transforms").to::<VarArray>();let colors=d.get_or_nil("colors").to::<VarArray>();let mut mesh=MultiMesh::new_gd();mesh.set_transform_format(TransformFormat::TRANSFORM_3D);mesh.set_mesh(&self.mesh_for(kind.clone()));mesh.set_use_colors(colored);mesh.set_instance_count(transforms.len() as i32);for (i,tx) in transforms.iter_shared().enumerate(){mesh.set_instance_transform(i as i32,tx.to::<Transform3D>());if colored{mesh.set_instance_color(i as i32,colors.at(i).to::<Color>());}}
 let mut batch=MultiMeshInstance3D::new_alloc();batch.set_name(&format!("{zone}_{}",node.get_child_count()));batch.set_multimesh(&mesh);batch.set_material_override(&if colored{instance_material()}else{RKVisuals::material(col,0.82,d.get_or_nil("emission").to::<f64>())});if zone=="Avenida"&&kind=="box"&&col==Color::from_rgb(0.24,0.33,0.29){batch.set_material_override(&RKHouseMaterials::surface("garden_grass".into(),0.65,Color::WHITE));}batch.set_cast_shadows_setting(ShadowCastingSetting::OFF);node.add_child(&batch);}
 self.contact_shadows(node.clone());if self.parent.as_ref().unwrap().is_class("RKHouse"){self.floor_wear(node);}self.batches.clear();}
 fn plane_batch(mut root:Gd<Node3D>,name:&str,rows:&[Transform3D],material:Gd<StandardMaterial3D>){if rows.is_empty(){return;}let mut plane=PlaneMesh::new_gd();plane.set_size(Vector2::ONE);let mut mesh=MultiMesh::new_gd();mesh.set_transform_format(TransformFormat::TRANSFORM_3D);mesh.set_mesh(&plane);mesh.set_instance_count(rows.len() as i32);for(i,tx)in rows.iter().enumerate(){mesh.set_instance_transform(i as i32,*tx);}let mut node=MultiMeshInstance3D::new_alloc();node.set_name(name);node.set_multimesh(&mesh);node.set_material_override(&material);node.set_cast_shadows_setting(ShadowCastingSetting::OFF);root.add_child(&node);}
 #[func] fn floor_wear(&self,root:Gd<Node3D>){let mut rows=Vec::new();for(i,p)in [v(0.,0.045,5.4),v(-2.1,0.045,4.85),v(2.1,0.045,3.35),v(-2.1,0.045,-0.75),v(2.1,0.045,-1.8),v(2.1,0.045,-6.95),v(-7.6,0.045,-5.6),v(-2.35,0.045,-5.6),v(0.,0.045,-8.0)].into_iter().enumerate(){rows.push(Transform3D::new(Basis::from_axis_angle(Vector3::UP,i as f32*0.73)*Basis::from_scale(v(0.9,1.,0.7)),p));}Self::plane_batch(root,"DesgastePisos",&rows,RKHouseMaterials::wear());}
 #[func] fn contact_shadows(&self,root:Gd<Node3D>){let parent=self.parent.as_ref().unwrap();let mut rows=Vec::new();if parent.is_class("RKHouse"){for item in parent.get("furniture_geometry").to::<VarArray>().iter_shared(){let d=item.to::<VarDictionary>();if d.get_or_nil("flat").to::<bool>()||d.get_or_nil("boxes").to::<VarArray>().is_empty(){continue;}let lo=crate::house_layout_native::RKHouseLayout::vec(d.get_or_nil("lo").to::<VarArray>());let hi=crate::house_layout_native::RKHouseLayout::vec(d.get_or_nil("hi").to::<VarArray>());if lo.y>0.12{continue;}let at=(lo+hi)*0.5;rows.push(Transform3D::new(Basis::from_scale(v(hi.x-lo.x+0.10,1.,hi.z-lo.z+0.10)),v(at.x,0.047,at.z)));}}Self::plane_batch(root,"FurnitureContactShadows",&rows,RKHouseMaterials::contact());}
 fn fallback(&mut self,name:&str){let lobby=self.parent.as_ref().is_some_and(|p|p.is_class("RKHouse")&&p.get("is_lobby").to::<bool>());let data=authored();let key=format!("{name}:{}:{}",self.quality.clamp(0,2),i32::from(lobby));let idx=data["variants"][&key].as_u64().unwrap() as usize;let row=&data["data"][idx];let last=self.offset;self.offset=Vector3::ZERO;for p in row["pieces"].as_array().unwrap(){self.zone=p[0].as_str().unwrap().into();self.piece(vec(&p[1]),vec(&p[2]),color(&p[3]),p[4].as_str().unwrap().into(),vec(&p[5]),p[6].as_f64().unwrap());}self.zone=row["zone"].as_str().unwrap().into();self.offset=if ["living","kitchen"].contains(&name){vec(&row["offset"])}else{last};}
 #[func] fn house_trim(&mut self){self.fallback("house_trim");}
 #[func] fn living(&mut self){if !self.load_art("living".into()){self.fallback("living");}}
 #[func] fn kitchen(&mut self){if !self.load_art("kitchen".into()){self.fallback("kitchen");}}
 #[func] fn bedroom(&mut self){if !self.load_art("bedroom".into()){self.fallback("bedroom");}}
 #[func] fn utility(&mut self){if !self.load_art("laundry".into()){self.fallback("utility");}}
 #[func] fn storage(&mut self){if !self.load_art("storage".into()){self.fallback("storage");}}
 #[func] fn furnishing_details(&mut self){if !["living","kitchen","bedroom","laundry","storage"].iter().all(|id|self.artwork_loaded.get(*id).is_some_and(|v|v.to::<bool>())){self.fallback("furnishing_details");}}
 #[func] fn garden(&mut self){if !self.load_art("garden".into()){self.fallback("garden");}}
 #[func] fn street(&mut self,#[opt(default=Rect2::default())] aperture:Rect2){self.zone="Avenida".into();let grass=Color::from_rgb(0.24,0.33,0.29);let large=Rect2::from_components(-68.,-59.,136.,126.);if let Some(cut)=large.intersect(aperture).filter(|r|r.size.x>0.&&r.size.y>0.){let end=large.end();let ce=cut.end();for strip in [Rect2::new(large.position,Vector2::new(cut.position.x-large.position.x,large.size.y)),Rect2::from_components(ce.x,large.position.y,end.x-ce.x,large.size.y),Rect2::from_components(cut.position.x,large.position.y,cut.size.x,cut.position.y-large.position.y),Rect2::from_components(cut.position.x,ce.y,cut.size.x,end.y-ce.y)]{if strip.size.x<=0.||strip.size.y<=0.{continue;}let p=strip.center();self.piece(v(p.x,-0.37,p.y),v(strip.size.x,0.55,strip.size.y),grass,"box".into(),Vector3::ZERO,0.);}}else{self.piece(v(0.,-0.37,4.),v(136.,0.55,126.),grass,"box".into(),Vector3::ZERO,0.);}
 let mut district=crate::neighborhood_native::RKNeighborhood::new_alloc();self.parent.as_mut().unwrap().add_child(&district);district.call("build",&[self.quality.to_variant()]);}
}
