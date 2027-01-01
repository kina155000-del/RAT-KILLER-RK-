//! Native resource and primitive renderer. Authored exterior GLB assets,
//! original texture overrides and visual-only LOD meshes are preserved.
use godot::prelude::*;
use godot::classes::{Node,Node3D,Object,Engine,SceneTree,Window,ResourceLoader,PackedScene,MeshInstance3D,Mesh,PrimitiveMesh,StandardMaterial3D,Texture2D,BoxMesh,SphereMesh,CylinderMesh,ArrayMesh,SurfaceTool,Script};
use godot::classes::base_material_3d::{Flags,Feature,TextureParam,TextureFilter};
use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use godot::classes::mesh::PrimitiveType;
use crate::rules_native::RKRules;
use std::f32::consts::{PI,TAU};
fn v(x:f32,y:f32,z:f32)->Vector3{Vector3::new(x,y,z)}
fn c(r:f32,g:f32,b:f32)->Color{Color::from_rgb(r,g,b)}
fn root()->Option<Gd<Window>>{Engine::singleton().get_main_loop().and_then(|m|m.try_cast::<SceneTree>().ok()).and_then(|t|t.get_root())}
fn cache(name:&str)->VarDictionary{if let Some(mut root)=root(){let key=format!("rk_visual_{name}");if root.has_meta(&key){return root.get_meta(&key).to::<VarDictionary>();}let d=VarDictionary::new();root.set_meta(&key,&d.to_variant());d}else{VarDictionary::new()}}
fn asset<T:GodotClass+godot::obj::Inherits<godot::classes::Resource>>(path:&str)->Option<Gd<T>>{ResourceLoader::singleton().load(path).and_then(|r|r.try_cast::<T>().ok())}
fn texture(key:&str,path:&str)->Gd<Texture2D>{let mut cache=cache("rat_texture");if let Some(v)=cache.get(key){return v.to::<Gd<Texture2D>>();}let tex=asset::<Texture2D>(path).expect("RK authored texture");cache.set(key,&tex);tex}
fn duplicate(m:&Gd<StandardMaterial3D>)->Gd<StandardMaterial3D>{m.duplicate().unwrap().cast()}
fn find(root:&Gd<Node3D>,name:&str)->Option<Gd<Node3D>>{root.find_child_ex(name).recursive(true).owned(false).done().and_then(|n|n.try_cast::<Node3D>().ok())}
fn coats(id:&str)->Option<Color>{match id{"fast"=>Some(c(0.30,0.36,0.45)),"mutant"=>Some(c(0.49,0.30,0.43)),"radio"=>Some(c(0.44,0.62,0.27)),"tank"=>Some(c(0.42,0.48,0.53)),"gold"=>Some(c(0.79,0.57,0.25)),_=>None}}
fn faces(id:&str)->Option<Color>{match id{"fast"=>Some(c(0.15,0.19,0.27)),"mutant"=>Some(c(0.43,0.18,0.23)),"radio"=>Some(c(0.42,0.67,0.20)),"tank"=>Some(c(0.15,0.24,0.31)),"gold"=>Some(c(0.65,0.46,0.14)),_=>None}}
const PROP_IDS:[&str;8]=["broom","bat","pistol","hammer","shotgun","carbine","precision","pulse_launcher"];
const EXTRA_IDS:[&str;5]=["shock_baton","net_launcher","burst_repeater","cryo_projector","nova_launcher"];
const VIRTUAL_IDS:[&str;3]=["arcade_bomb","toxic_bait","toxic_cloud"];
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub struct RKVisuals{}
pub fn visual_object()->Gd<Object>{RKVisuals::new_gd().upcast()}
#[godot_api]
impl RKVisuals{
 #[func] fn character_scenes()->VarDictionary{cache("character_scenes")}
 #[func] fn weapon_scenes()->VarDictionary{cache("weapon_scenes")}
 #[func] pub(crate) fn virtual_trap_ids()->Array<GString>{VIRTUAL_IDS.into_iter().map(GString::from).collect()}
 #[func] fn common_torso_extent()->Vector3{v(0.524,0.42304435,0.78)}
 #[func] pub(crate) fn material(color:Color,#[opt(default=0.8)] roughness:f64,#[opt(default=0.0)] emission:f64)->Gd<StandardMaterial3D>{
  let key=format!("{}{}{}",color.to_variant().stringify(),roughness.to_variant().stringify(),emission.to_variant().stringify());let mut cache=cache("materials");
  if let Some(value)=cache.get(key.as_str()){return value.to::<Gd<StandardMaterial3D>>();}
  let mut mat=StandardMaterial3D::new_gd();mat.set_albedo(color);mat.set_roughness(roughness as f32);if emission>0.{mat.set_feature(Feature::EMISSION,true);mat.set_emission(color);mat.set_emission_energy_multiplier(emission as f32);}cache.set(key.as_str(),&mat);mat
 }
 #[func] pub(crate) fn shape(mut parent:Gd<Node3D>,kind:GString,pos:Vector3,size:Vector3,color:Color,#[opt(default=Vector3::ZERO)] rotation:Vector3,#[opt(default=0.0)] emission:f64)->Gd<MeshInstance3D>{
  let mut cache=cache("meshes");let kind=kind.to_string();let mesh=if let Some(x)=cache.get(kind.as_str()){x.to::<Gd<PrimitiveMesh>>()}else{
   let m=match kind.as_str(){"sphere"=>{let mut s=SphereMesh::new_gd();s.set_radial_segments(10);s.set_rings(5);s.upcast::<PrimitiveMesh>()},"cylinder"|"cone"=>{let mut s=CylinderMesh::new_gd();s.set_radial_segments(10);if kind=="cone"{s.set_top_radius(0.);}s.upcast::<PrimitiveMesh>()},_=>BoxMesh::new_gd().upcast::<PrimitiveMesh>()};cache.set(kind.as_str(),&m);m};
  let mut mi=MeshInstance3D::new_alloc();mi.set_mesh(&mesh);mi.set_material_override(&Self::material(color,0.78,emission));mi.set_position(pos);mi.set_scale(size);mi.set_rotation(rotation);mi.set_cast_shadows_setting(if kind=="sphere"{ShadowCastingSetting::OFF}else{ShadowCastingSetting::ON});parent.add_child(&mi);mi
 }
 #[func] pub(crate) fn weapon(mut parent:Gd<Node3D>,id:GString)->Gd<Node3D>{
  let key=id.to_string();if EXTRA_IDS.contains(&key.as_str()){return crate::expanded_arsenal_native::RKExpandedArsenal::build(parent,id);}
  if PROP_IDS.contains(&key.as_str()){let path=format!("res://assets/arsenal/weapon_{key}.glb");let mut cache=Self::weapon_scenes();if !cache.contains_key(key.as_str())&&ResourceLoader::singleton().exists(&path){if let Some(packed)=asset::<PackedScene>(&path){cache.set(key.as_str(),&packed);}}
   if let Some(scene)=cache.get(key.as_str()){let mut w=Node3D::new_alloc();w.set_name(&format!("Weapon_{key}"));parent.add_child(&w);if let Some(visual)=scene.to::<Gd<PackedScene>>().instantiate().and_then(|n|n.try_cast::<Node3D>().ok()){w.add_child(&visual);w.set_meta("rk_weapon_asset",&path.to_variant());return w;}w.free();}
  }
  godot_warn!("RK weapon art missing, using explicit fallback: {}",key);
  Self::_fallback_weapon(parent,id)
 }
 #[func] fn _fallback_weapon(mut parent:Gd<Node3D>,id:GString)->Gd<Node3D>{
  // Existing simple, clearly nonfunctional visual placeholders for absent game assets.
  let w=Node3D::new_alloc();parent.add_child(&w);let dark=c(0.12,0.16,0.18);let grip=c(0.39,0.25,0.13);
  macro_rules! p{($kind:expr,$at:expr,$size:expr,$color:expr)=>{Self::shape(w.clone(),$kind.into(),$at,$size,$color,Vector3::ZERO,0.)};($kind:expr,$at:expr,$size:expr,$color:expr,$rot:expr)=>{Self::shape(w.clone(),$kind.into(),$at,$size,$color,$rot,0.)}}
  match id.to_string().as_str(){
   "broom"=>{p!("cylinder",v(0.,0.,-0.65),v(0.055,1.35,0.055),c(0.67,0.44,0.22),v(PI/2.,0.,0.));p!("box",v(0.,0.,-1.30),v(0.38,0.09,0.18),c(0.78,0.42,0.13));p!("box",v(0.,-0.09,-1.30),v(0.42,0.14,0.23),c(0.87,0.68,0.24));for i in 0..7{p!("box",v((i-3) as f32*0.055,-0.16,-1.3),v(0.025,0.12,0.20),grip);}},
   "pistol"=>{p!("box",v(0.,0.,-0.23),v(0.15,0.14,0.46),dark);p!("box",v(0.,0.075,-0.27),v(0.14,0.065,0.48),c(0.32,0.38,0.4));p!("box",v(0.,-0.16,-0.06),v(0.12,0.26,0.14),dark,v(-0.18,0.,0.));p!("box",v(0.,0.13,-0.46),v(0.024,0.04,0.04),c(0.95,0.79,0.35));},
   "shotgun"=>{p!("box",v(0.,0.,-0.32),v(0.17,0.18,0.60),dark);p!("cylinder",v(0.,0.05,-0.95),v(0.11,0.90,0.11),dark,v(PI/2.,0.,0.));p!("box",v(0.,-0.065,-0.7),v(0.20,0.12,0.31),grip);p!("box",v(0.,-0.04,0.19),v(0.17,0.18,0.39),grip);},
   _=>{p!("box",v(0.,0.,-0.22),v(0.13,0.13,0.50),c(0.94,0.40,0.08));}
  }w
 }
 #[func] pub(crate) fn character_scene(path:GString)->Option<Gd<PackedScene>>{
  let key=path.to_string();let mut cache=Self::character_scenes();if let Some(v)=cache.get(key.as_str()){return Some(v.to::<Gd<PackedScene>>());}
  let scene=asset::<PackedScene>(&key);if let Some(s)=scene.clone(){cache.set(key.as_str(),&s);}else{godot_error!("RK missing character scene: {key}");}scene
 }
 #[func] fn virtual_trap_model(id:GString)->Option<Gd<Node3D>>{
  let key=id.to_string();if !VIRTUAL_IDS.contains(&key.as_str()){return None;}
  let mut model=Node3D::new_alloc();model.set_name(&format!("ArcadeProp_{key}"));model.set_meta("rk_arcade_trap",&id.to_variant());
  let shell=c(0.085,0.12,0.18);let trim=c(0.27,0.33,0.43);let accent=match key.as_str(){"arcade_bomb"=>c(1.,0.35,0.075),"toxic_bait"=>c(0.18,1.,0.50),_=>c(0.65,0.30,1.)};
  macro_rules! p{($parent:ident,$kind:expr,$at:expr,$size:expr,$color:expr)=>{Self::shape($parent.clone(),$kind.into(),$at,$size,$color,Vector3::ZERO,0.)};($parent:ident,$kind:expr,$at:expr,$size:expr,$color:expr,$rot:expr,$e:expr)=>{Self::shape($parent.clone(),$kind.into(),$at,$size,$color,$rot,$e)}}
  p!(model,"cylinder",v(0.,0.045,0.),v(0.86,0.045,0.86),shell);p!(model,"cylinder",v(0.,0.104,0.),v(0.76,0.022,0.76),trim);p!(model,"cylinder",v(0.,0.132,0.),v(0.63,0.013,0.63),accent,Vector3::ZERO,0.55);
  for i in 0..5{let a=TAU*i as f32/5.;p!(model,"box",v(a.cos()*0.30,0.085,a.sin()*0.30),v(0.10,0.10,0.12),trim,v(0.,-a,0.),0.);}
  let mut lamp=Node3D::new_alloc();lamp.set_name("Lamp");model.add_child(&lamp);
  match key.as_str(){
   "arcade_bomb"=>{p!(model,"sphere",v(0.,0.35,0.),v(0.52,0.36,0.52),shell);p!(lamp,"sphere",v(0.,0.39,0.),v(0.35,0.35,0.35),accent,Vector3::ZERO,1.15);for i in 0..5{let a=TAU*i as f32/5.;p!(model,"box",v(a.cos()*0.26,0.30,a.sin()*0.26),v(0.10,0.31,0.09),trim,v(0.,-a+PI*0.5,0.30),0.);}p!(lamp,"cylinder",v(0.,0.47,0.),v(0.39,0.014,0.39),c(1.,0.84,0.40),Vector3::ZERO,0.85);},
   "toxic_bait"=>{let mut bait=Node3D::new_alloc();bait.set_name("Bait");model.add_child(&bait);p!(bait,"cone",v(0.,0.33,0.),v(0.39,0.15,0.39),accent,Vector3::ZERO,0.68);p!(bait,"cone",v(0.,0.18,0.),v(0.39,0.075,0.39),c(0.07,0.62,0.38),v(PI,0.,0.),0.32);for i in 0..3{let a=TAU*i as f32/3.;p!(lamp,"sphere",v(a.sin()*0.23,0.31,a.cos()*0.23),v(0.10,0.10,0.10),accent,Vector3::ZERO,0.72);}p!(model,"cylinder",v(0.,0.16,0.),v(0.52,0.015,0.52),c(0.15,0.30,0.23));},
   _=>{p!(model,"sphere",v(0.,0.23,0.),v(0.55,0.20,0.55),shell);p!(lamp,"sphere",v(0.,0.36,0.),v(0.33,0.25,0.33),accent,Vector3::ZERO,0.95);for i in 0..4{let a=TAU*i as f32/4.;p!(lamp,"sphere",v(a.cos()*0.18,0.45+0.045*a.sin(),a.sin()*0.18),v(0.18,0.16,0.18),c(0.81,0.62,1.),Vector3::ZERO,0.42);}p!(lamp,"sphere",v(0.,0.59,0.),v(0.22,0.16,0.22),c(0.88,0.73,1.),Vector3::ZERO,0.36);}
  }Some(model)
 }
 #[func] pub(crate) fn trap_model(id:GString)->Gd<Node3D>{
  if VIRTUAL_IDS.contains(&id.to_string().as_str()){return Self::virtual_trap_model(id).unwrap();}
  Self::character_scene(format!("res://assets/traps/trap_{id}.glb").as_str().into()).and_then(|s|s.instantiate()).and_then(|n|n.try_cast::<Node3D>().ok()).unwrap_or_else(Node3D::new_alloc)
 }
 #[func] fn rat_model(species:GString,low_detail:bool)->Gd<Node3D>{
  let id=if RKRules::species().contains_key(&species){species.to_string()}else{"common".to_string()};let suffix=if low_detail{"_lite"}else{""};
  let Some(mut figure)=Self::character_scene(format!("res://assets/characters/rat_{id}{suffix}.glb").as_str().into()).and_then(|s|s.instantiate()).and_then(|n|n.try_cast::<Node3D>().ok())else{return Node3D::new_alloc();};
  let mut wrapper=Node3D::new_alloc();wrapper.set_name(&format!("RatVisual_{id}"));wrapper.add_child(&figure);wrapper.set_meta("rk_rat_rig",&id.to_variant());wrapper.set_meta("rk_rat_variant",&id.to_variant());
  if id!="mouse"{if let Some(body)=find(&figure,"RatBody").and_then(|n|n.try_cast::<MeshInstance3D>().ok()){let bounds=body.get_aabb().size;if bounds.x>0.001&&bounds.y>0.001&&bounds.z>0.001{figure.set_scale(Self::common_torso_extent()/bounds);}}}
  wrapper.set_meta("rk_torso_normalization",&figure.get_scale().to_variant());Self::apply_rat_surfaces(figure,id.as_str().into(),low_detail);wrapper
 }
 #[func] fn rat_distant_model(id:GString)->Gd<Node3D>{
  let mut cache=cache("distant_rat_meshes");let key=id.to_string();
  let merged=if let Some(m)=cache.get(key.as_str()){m.to::<Gd<ArrayMesh>>()}else{
   let rig=Self::rat_model(id.clone(),true);let mut builders:Vec<(i64,Gd<SurfaceTool>)>=Vec::new();
   for node in rig.find_children_ex("*").type_("MeshInstance3D").recursive(true).owned(false).done().iter_shared(){let part=node.cast::<MeshInstance3D>();let Some(mesh)=part.get_mesh()else{continue;};
    let mut tx=Transform3D::IDENTITY;let mut cursor=part.clone().upcast::<Node3D>();while cursor!=rig{tx=cursor.get_transform()*tx;cursor=cursor.get_parent().unwrap().cast();}
    for index in 0..mesh.get_surface_count(){let material=part.get_active_material(index);let key=material.as_ref().map_or(0,|m|m.instance_id().to_i64());let i=if let Some(i)=builders.iter().position(|(id,_)|*id==key){i}else{let mut b=SurfaceTool::new_gd();b.begin(PrimitiveType::TRIANGLES);b.set_material(material.as_ref());builders.push((key,b));builders.len()-1};builders[i].1.append_from(&mesh,index,tx);}
   }
   let merged=ArrayMesh::new_gd();for (_,mut b) in builders{b.commit_ex().existing(&merged).done();}rig.free();cache.set(key.as_str(),&merged);merged
  };
  let mut figure=Node3D::new_alloc();figure.set_name(&format!("RatDistant_{key}"));figure.set_meta("rk_rat_rig",&id.to_variant());let mut view=MeshInstance3D::new_alloc();view.set_mesh(&merged);view.set_name("DistantMesh");figure.add_child(&view);figure
 }
 #[func] fn apply_rat_surfaces(figure:Gd<Node3D>,species:GString,#[opt(default=false)] low_detail:bool){
  let id=species.to_string();let mut cache=cache("rat_surfaces");
  for node in figure.find_children_ex("*").type_("MeshInstance3D").recursive(true).owned(false).done().iter_shared(){
   let mut mesh=node.cast::<MeshInstance3D>();let tail=mesh.get_name().to_string().starts_with("Tail");let Some(data)=mesh.get_mesh()else{continue;};
   for index in 0..data.get_surface_count(){let Some(original)=data.surface_get_material(index).and_then(|m|m.try_cast::<StandardMaterial3D>().ok())else{continue;};let name=original.get_name().to_string();
    if original.get_feature(Feature::EMISSION)||!name.starts_with("RK_Rat_"){continue;}
    if name.contains("EyeNose"){if let Some(face)=faces(&id){
      let key=format!("{}:face:{id}",original.instance_id().to_i64());let mat=if let Some(m)=cache.get(key.as_str()){m.to::<Gd<StandardMaterial3D>>()}else{let mut m=duplicate(&original);m.set_flag(Flags::ALBEDO_FROM_VERTEX_COLOR,false);m.set_albedo(face);m.set_roughness(0.42);if id=="radio"||id=="gold"{m.set_feature(Feature::EMISSION,true);m.set_emission(face);m.set_emission_energy_multiplier(0.16);}cache.set(key.as_str(),&m);m};mesh.set_surface_override_material(index,&mat);
    }continue;}
    if name.contains("Keratin"){continue;}let skin=tail||name.contains("BareSkin");let key=format!("{}:{skin}:{id}:{low_detail}",original.instance_id().to_i64());
    let mat=if let Some(m)=cache.get(key.as_str()){m.to::<Gd<StandardMaterial3D>>()}else{
     let mut m=duplicate(&original);let tid=if skin{"tail"}else{"fur"};let (coat_key,coat_path)=if !skin&&coats(&id).is_some(){(format!("coat_{id}"),format!("res://assets/characters/rat_{id}_coat.png"))}else{(tid.to_string(),format!("res://assets/characters/rat_{tid}_grimy.png"))};
     m.set_texture(TextureParam::ALBEDO,&texture(&coat_key,&coat_path));m.set_flag(Flags::ALBEDO_FROM_VERTEX_COLOR,true);
     if let Some(coat)=coats(&id){m.set_flag(Flags::ALBEDO_FROM_VERTEX_COLOR,false);m.set_albedo(if skin{c(0.55,0.37,0.32).lerp(coat,0.22)}else{coat});}
     m.set_flag(Flags::UV1_USE_TRIPLANAR,true);m.set_flag(Flags::UV1_USE_WORLD_TRIPLANAR,false);
     let uv=if !skin&&["tank","mutant","radio"].contains(&id.as_str()){v(1.2,1.2,1.5)}else if tail{v(2.9,2.3,4.2)}else{v(2.2,2.2,2.8)};m.set_uv1_scale(uv);
     m.set_texture_filter(TextureFilter::LINEAR_WITH_MIPMAPS);m.set_roughness(if id=="gold"{0.53}else if skin{0.74}else{0.93});
     if !low_detail{let normal=format!("{tid}_normal");m.set_feature(Feature::NORMAL_MAPPING,true);m.set_texture(TextureParam::NORMAL,&texture(&normal,&format!("res://assets/characters/rat_{normal}.png")));m.set_normal_scale(if tail{0.60}else if skin{0.28}else{0.48});}
     m.set_name(&format!("RK_Rat_Grimy_{tid}"));cache.set(key.as_str(),&m);m
    };mesh.set_surface_override_material(index,&mat);
   }
  }
 }
 #[func] pub(crate) fn apply_suit_color(node:Gd<Node>,suit_id:GString){
  if let Ok(mut mesh)=node.clone().try_cast::<MeshInstance3D>(){if let Some(data)=mesh.get_mesh(){let mut cache=cache("suit_materials");for index in 0..data.get_surface_count(){let Some(original)=data.surface_get_material(index).and_then(|m|m.try_cast::<StandardMaterial3D>().ok())else{continue;};if original.get_name()!="RK_SuitFabric"{continue;}
   let key=format!("{suit_id}:RK_SuitFabric");let mat=if let Some(m)=cache.get(key.as_str()){m.to::<Gd<StandardMaterial3D>>()}else{let mut m=duplicate(&original);let suit=RKRules::suits().get_or_nil(&suit_id).to::<VarDictionary>();m.set_albedo(suit.get_or_nil("color").to::<Color>());m.set_flag(Flags::ALBEDO_FROM_VERTEX_COLOR,true);cache.set(key.as_str(),&m);m};mesh.set_surface_override_material(index,&mat);
  }}}
  for child in node.get_children().iter_shared(){Self::apply_suit_color(child,suit_id.clone());}
 }
 #[func] pub(crate) fn exterminator(mut parent:Gd<Node3D>,suit_id:GString,weapon_id:GString)->Gd<Node3D>{
  let mut p=Node3D::new_alloc();p.set_name("Exterminator");parent.add_child(&p);
  if let Some(mut fig)=Self::character_scene("res://assets/characters/exterminator.glb".into()).and_then(|s|s.instantiate()).and_then(|n|n.try_cast::<Node3D>().ok()){fig.set_name("CharacterRig");p.add_child(&fig);Self::apply_suit_color(fig.clone().upcast(),suit_id);if let Some(h)=find(&fig,"Head"){p.set_meta("rk_head",&h.to_variant());}if let Some(t)=find(&fig,"Torso"){p.set_meta("rk_torso",&t.to_variant());}}
  let mut w=Self::weapon(p.clone(),weapon_id.clone());w.set_name("EquippedWeapon");w.set_position(v(0.24,1.235,-0.46));w.set_rotation(v(if weapon_id=="broom"{-0.48}else{-0.035},1.05,0.03));w.set_scale(Vector3::ONE*if weapon_id=="broom"{0.82}else{0.9});p
 }
 #[func] pub(crate) fn animate_exterminator(avatar:Gd<Node3D>,time:f64){
  if avatar.has_meta("rk_head"){if let Ok(mut head)=avatar.get_meta("rk_head").try_to::<Gd<Node3D>>(){if head.is_instance_valid(){let mut r=head.get_rotation();r.y=((time*0.72).sin()*0.055) as f32;r.x=((time*0.95).sin()*0.027) as f32;head.set_rotation(r);}}}
  if avatar.has_meta("rk_torso"){if let Ok(mut torso)=avatar.get_meta("rk_torso").try_to::<Gd<Node3D>>(){if torso.is_instance_valid(){let breath=((time*1.65).sin()*0.008) as f32;torso.set_scale(v(1.+breath,1.,1.+breath));}}}
 }
}
