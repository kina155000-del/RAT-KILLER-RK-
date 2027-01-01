//! Native single architectural plan. Coordinates and order exactly preserve
//! the original authored shell, lights, floor surfaces and measured furniture.
use godot::prelude::*;
use godot::classes::{Node3D,Object,MeshInstance3D};
use crate::house_geometry_native::RKHouseGeometry;
use crate::house_materials_native::RKHouseMaterials;
const WALL:Color=Color::from_rgb(0.66,0.67,0.61);
const INSIDE:Color=Color::from_rgb(0.62,0.65,0.60);
const TRIM:Color=Color::from_rgb(0.31,0.37,0.34);
fn v(x:f32,y:f32,z:f32)->Vector3{Vector3::new(x,y,z)}
fn c(r:f32,g:f32,b:f32)->Color{Color::from_rgb(r,g,b)}
fn n(v:Variant)->f32{v.try_to::<f64>().or_else(|_|v.try_to::<i64>().map(|i|i as f64)).unwrap_or(0.) as f32}
macro_rules! call{($obj:ident,$m:literal $(,$arg:expr)* $(,)?)=>{{$obj.call($m,&[$($arg.to_variant()),*])}};}
macro_rules! dict{($($k:literal:$v:expr),*$(,)?)=>{{let mut d=VarDictionary::new();$(d.set($k,&($v).to_variant());)*d}}}
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub struct RKHouseLayout{#[var] house:Option<Gd<Node3D>>}
#[godot_api]
impl RKHouseLayout {
 #[func] fn configure(&mut self,root:Gd<Node3D>){self.house=Some(root);}
 #[func] pub(crate) fn rooms()->VarDictionary{let mut d=VarDictionary::new();d.set("sala",Rect2::from_components(-10.2,1.4,8.6,4.4));d.set("cocina",Rect2::from_components(1.6,1.4,8.6,4.4));d.set("dormitorio",Rect2::from_components(-10.2,-3.0,8.6,4.0));d.set("invitados",Rect2::from_components(-10.2,-8.6,4.3,3.6));d.set("bano",Rect2::from_components(-5.5,-8.6,3.9,3.6));d.set("servicio",Rect2::from_components(1.6,-4.6,8.6,5.6));d.set("bodega",Rect2::from_components(1.6,-8.6,8.6,3.6));d.set("pasillo",Rect2::from_components(-1.2,-8.6,2.4,14.4));d.set("pasillo_oeste",Rect2::from_components(-10.2,-4.6,9.0,1.2));d}
 #[func] pub(crate) fn goals()->VarDictionary{let mut d=VarDictionary::new();d.set("vestibulo",v(0.,0.,4.9));d.set("sala",v(-4.7,0.,3.6));d.set("cocina",v(7.25,0.,3.4));d.set("dormitorio",v(-3.2,0.,-0.8));d.set("invitados",v(-7.65,0.,-5.4));d.set("bano",v(-2.65,0.,-6.35));d.set("servicio",v(4.45,0.,-1.9));d.set("servicio_fondo",v(8.45,0.,-1.9));d.set("bodega",v(4.45,0.,-6.95));d.set("pasillo_oeste",v(-7.9,0.,-3.9));d.set("patio",v(0.,0.,-10.5));d.set("jardin",v(0.,0.,10.5));d}
 #[func] pub(crate) fn floor_colors()->VarDictionary{let mut d=VarDictionary::new();d.set("pasillo",c(0.53,0.43,0.33));d.set("pasillo_oeste",c(0.53,0.43,0.33));d.set("sala",c(0.53,0.42,0.33));d.set("dormitorio",c(0.48,0.40,0.33));d.set("invitados",c(0.51,0.44,0.37));d.set("cocina",c(0.72,0.69,0.60));d.set("bano",c(0.73,0.77,0.74));d.set("servicio",c(0.59,0.63,0.60));d.set("bodega",c(0.51,0.49,0.44));d}

 #[func] fn floors(&mut self){
  let mut h=self.house.clone().unwrap();let colors=Self::floor_colors();
  for (key,r) in Self::rooms().iter_shared(){let r=r.to::<Rect2>();let mid=r.center();let id=key.to::<GString>().to_string();let material=if ["sala","dormitorio","invitados","pasillo","pasillo_oeste"].contains(&id.as_str()){"oak_floor"}else if id=="bodega"{"concrete_floor"}else{"tile_floor"};
   call!(h,"floor_section",v(mid.x,0.015,mid.y),v(r.size.x,0.03,r.size.y),colors.get_or_nil(&key),false,material);
  }
  let mut p=call!(h,"box",v(-5.9,0.005,-10.8),v(4.6,0.045,3.15),c(0.55,0.53,0.45),false,false).to::<Gd<MeshInstance3D>>();p.set_material_override(&RKHouseMaterials::surface("tile_floor".into(),0.85,Color::WHITE));
  let mut p=call!(h,"box",v(0.,0.005,-10.9),v(1.75,0.045,3.4),c(0.55,0.53,0.45),false,false).to::<Gd<MeshInstance3D>>();p.set_material_override(&RKHouseMaterials::surface("concrete_floor".into(),0.85,Color::WHITE));
 }
 #[func] fn shell(&mut self){let mut h=self.house.clone().unwrap();
 call!(h,"window_wall_x",-10.4_f64,-1.0_f64,6.0_f64,-6.6_f64,2.4_f64,1.13_f64,1.42_f64,WALL,"sala_frente",1.0_f64);
 call!(h,"window_wall_x",1.0_f64,10.4_f64,6.0_f64,5.9_f64,2.4_f64,1.16_f64,1.42_f64,WALL,"cocina_frente",1.0_f64);
 call!(h,"window_wall_x",-10.4_f64,-1.0_f64,-8.8_f64,-8.05_f64,2.1_f64,1.23_f64,1.28_f64,WALL,"invitados_patio",-1.0_f64);
 call!(h,"window_wall_x",1.0_f64,10.4_f64,-8.8_f64,6.8_f64,1.70_f64,1.34_f64,1.17_f64,WALL,"bodega_patio",-1.0_f64);
 call!(h,"window_wall_z",-8.8_f64,-4.8_f64,-10.4_f64,-6.65_f64,1.5_f64,1.17_f64,1.36_f64,WALL,"invitados_lateral",-1.0_f64);
 call!(h,"window_wall_z",-4.8_f64,1.2_f64,-10.4_f64,-1.2_f64,2.15_f64,1.10_f64,1.45_f64,WALL,"dormitorio_lateral",-1.0_f64);
 call!(h,"window_wall_z",1.2_f64,6.0_f64,-10.4_f64,3.60_f64,1.95_f64,1.10_f64,1.44_f64,WALL,"sala_lateral",-1.0_f64);
 call!(h,"window_wall_z",-8.8_f64,-4.8_f64,10.4_f64,-6.95_f64,1.5_f64,1.42_f64,1.15_f64,WALL,"bodega_lateral",1.0_f64);
 call!(h,"window_wall_z",-4.8_f64,1.2_f64,10.4_f64,-1.8_f64,2.0_f64,1.12_f64,1.35_f64,WALL,"lavanderia_lateral",1.0_f64);
 call!(h,"window_wall_z",1.2_f64,6.0_f64,10.4_f64,3.4_f64,2.0_f64,1.12_f64,1.36_f64,WALL,"cocina_lateral",1.0_f64);
 call!(h,"wall_z",-8.8_f64,-7.20_f64,-1.4_f64,INSIDE);
 call!(h,"wall_z_hole",-7.20_f64,-4.8_f64,-1.4_f64,-6.5_f64,0.34_f64,0.24_f64,INSIDE,"raton_bano_pasillo");
 call!(h,"wall_z",-3.2_f64,-1.45_f64,-1.4_f64,INSIDE);
 call!(h,"wall_z",-0.05_f64,4.15_f64,-1.4_f64,INSIDE);
 call!(h,"wall_z",5.55_f64,6.0_f64,-1.4_f64,INSIDE);
 call!(h,"wall_z",-8.8_f64,-7.65_f64,1.4_f64,INSIDE);
 call!(h,"wall_z",-6.25_f64,-2.50_f64,1.4_f64,INSIDE);
 call!(h,"wall_z",-1.10_f64,2.65_f64,1.4_f64,INSIDE);
 call!(h,"wall_z",4.05_f64,6.0_f64,1.4_f64,INSIDE);
 call!(h,"wall_x_hole",-10.4_f64,-1.6_f64,1.2_f64,-3.8_f64,0.60_f64,0.40_f64,INSIDE,"sala_dormitorio");
 call!(h,"wall_x",-10.4_f64,-1.6_f64,-3.2_f64,INSIDE);
 call!(h,"wall_x",-10.4_f64,-8.3_f64,-4.8_f64,INSIDE);
 call!(h,"wall_x",-6.9_f64,-3.05_f64,-4.8_f64,INSIDE);
 call!(h,"wall_x",-1.65_f64,-1.4_f64,-4.8_f64,INSIDE);
 call!(h,"wall_z",-8.8_f64,-4.8_f64,-5.7_f64,INSIDE);
 call!(h,"wall_x_hole",1.6_f64,10.4_f64,1.2_f64,3.35_f64,0.60_f64,0.40_f64,INSIDE,"cocina_servicio");
 call!(h,"wall_x_hole",1.6_f64,10.4_f64,-4.8_f64,2.85_f64,0.60_f64,0.40_f64,INSIDE,"servicio_bodega");
 call!(h,"add_door","entrada","entrada",v(0.,0.,6.),2.0_f64,0.0_f64,-1.0_f64,false,TRIM);
 call!(h,"add_door","patio","patio",v(0.,0.,-8.8),2.0_f64,0.0_f64,1.0_f64,true,TRIM);
 call!(h,"add_door","interior","sala",v(-1.4,0.,4.85),1.4_f64,-std::f64::consts::PI/2.,-1.0_f64,true,TRIM);
 call!(h,"add_door","cocina","cocina",v(1.4,0.,3.35),1.4_f64,-std::f64::consts::PI/2.,1.0_f64,true,TRIM);
 call!(h,"add_door","dormitorio","dormitorio principal",v(-1.4,0.,-0.75),1.4_f64,-std::f64::consts::PI/2.,-1.0_f64,true,TRIM);
 call!(h,"add_door","servicio","lavandería",v(1.4,0.,-1.8),1.4_f64,-std::f64::consts::PI/2.,1.0_f64,true,TRIM);
 call!(h,"add_door","bodega","acceso al sótano",v(1.4,0.,-6.95),1.4_f64,-std::f64::consts::PI/2.,1.0_f64,true,TRIM);
 call!(h,"add_door","invitados","dormitorio de invitados",v(-7.6,0.,-4.8),1.4_f64,0.0_f64,1.0_f64,true,TRIM);
 call!(h,"add_door","bano","baño",v(-2.35,0.,-4.8),1.4_f64,0.0_f64,1.0_f64,true,TRIM);

 for (p,size) in [(v(-5.48,0.62,-6.8),v(0.025,1.22,3.45)),(v(-1.62,0.62,-7.67),v(0.025,1.22,1.72)),(v(-1.62,0.62,-5.58),v(0.025,1.22,1.08)),(v(-3.55,0.62,-8.57),v(3.80,1.22,0.025))]{
 let mut p=call!(h,"box",p,size,c(0.82,0.84,0.8),false,false).to::<Gd<MeshInstance3D>>();p.set_material_override(&RKHouseMaterials::surface("tile_floor".into(),0.82,Color::WHITE));}
 for x in [-10.62,10.62]{call!(h,"box",v(x,0.17,-1.4),v(0.07,0.30,15.2),TRIM,false,false);call!(h,"box",v(x,3.20,-1.4),v(0.12,0.12,15.4),TRIM,false,false);}
 for z in [-9.02,6.22]{for side in [-1.,1.]{call!(h,"box",v(side*5.72,0.17,z),v(9.44,0.30,0.07),TRIM,false,false);}call!(h,"box",v(0.,3.2,z),v(21.25,0.13,0.14),TRIM,false,false);}
 call!(h,"box",v(0.,2.83,6.65),v(3.45,0.14,1.4),c(0.30,0.23,0.17),false,false);
 for x in [-1.54,1.54]{call!(h,"box",v(x,2.58,6.48),v(0.10,0.52,0.10),TRIM,false,false,v(0.55,0.,0.));}
 }
 #[func] fn exterior_details(&mut self,mut decor:Gd<Object>){
 let mut h=self.house.clone().unwrap();decor.set("zone",&"ExteriorNuevo".to_variant());
 for side in [-1.,1.]{let hinge=v(side*1.43,0.64,13.1);call!(decor,"piece",hinge,v(0.18,1.28,0.20),TRIM);
 if h.get("is_lobby").to::<bool>(){let x=side*0.72;for z in [0.24,0.92]{call!(decor,"piece",v(x,z,13.10),v(1.30,0.085,0.08),TRIM);}for i in 0..6{call!(decor,"piece",v(x-0.53+i as f32*0.212,0.59,13.10),v(0.11,1.03,0.07),c(0.36,0.29,0.21));}}
 else{let x=side*1.43;for y in [0.24,0.92]{call!(decor,"piece",v(x,y,12.44),v(0.08,0.085,1.28),TRIM);}for i in 0..6{call!(decor,"piece",v(x,0.59,11.91+i as f32*0.212),v(0.07,1.03,0.11),c(0.36,0.29,0.21));}call!(h,"collider",v(x,0.55,12.44),v(0.085,1.10,1.28));}}
 for side in [-1.,1.]{let x=side*6.65;call!(decor,"piece",v(x,0.105,6.95),v(3.15,0.21,1.05),c(0.38,0.31,0.24));call!(decor,"piece",v(x,0.22,6.95),v(3.02,0.035,0.92),c(0.29,0.20,0.13));for i in 0..5{let center=v(x-1.20+i as f32*0.60,0.43,6.95);call!(decor,"piece",center,v(0.46,0.44,0.46),c(0.31,0.46,0.29),"sphere");for f in [-1.,1.]{call!(decor,"piece",center+v(f*0.10,0.19,0.05),v(0.11,0.075,0.11),c(0.75,0.53,0.30),"sphere");}}call!(h,"collider",v(x,0.105,6.95),v(3.15,0.21,1.05));}
 call!(decor,"piece",v(1.40,2.16,6.235),v(0.33,0.28,0.045),TRIM);call!(decor,"piece",v(1.34,2.16,6.263),v(0.055,0.15,0.015),c(0.88,0.83,0.70));call!(decor,"piece",v(1.46,2.16,6.263),v(0.055,0.15,0.015),c(0.88,0.83,0.70));
 }
 #[func] fn furnishing(&mut self,mut decor:Gd<Object>){
 let mut h=self.house.clone().unwrap();for label in ["sala","cocina","dormitorio","invitados","bano","servicio","bodega","pasillo","patio","jardin"]{call!(decor,"load_art",format!("rebuild_{label}"));}
 let entries=RKHouseGeometry::groups().duplicate_deep();
 let mut perches=h.get("upper_perches").to::<Array<VarDictionary>>();let mut hides=h.get("rat_hideouts").to::<Array<VarDictionary>>();
 for item in entries.iter_shared(){let item=item.to::<VarDictionary>();for bx in item.get_or_nil("boxes").to::<VarArray>().iter_shared(){let bx=bx.to::<VarArray>();let pos=Self::vec(bx.at(0).to::<VarArray>());let dims=Self::vec(bx.at(1).to::<VarArray>());call!(h,"collider",pos,dims);if let Some(mut child)=h.get_child(-1){child.set_meta("furniture_id",&item.get_or_nil("id"));}}
 for perch in item.get_or_nil("perches").to::<VarArray>().iter_shared(){let p=perch.to::<VarDictionary>();let r=p.get_or_nil("rect").to::<VarArray>();perches.push(&dict!{"name":p.get_or_nil("name"),"rect":Rect2::from_components(n(r.at(0)),n(r.at(1)),n(r.at(2)),n(r.at(3))),"top":p.get_or_nil("top")});}
 if let Ok(mut hide)=item.get_or_nil("hide").try_to::<VarDictionary>(){if !hide.is_empty(){hide=hide.duplicate_deep();let point=Self::vec(hide.get_or_nil("point").to::<VarArray>());hide.set("point",point);hides.push(&hide);}}}
 h.set("furniture_geometry",&entries.to_variant());hides.push(&dict!{"id":"tras_sofa","point":v(-9.83,0.,3.7),"height":1.4_f64,"radius":0.30_f64});
 }
 #[func] pub(crate) fn vec(a:VarArray)->Vector3{v(n(a.at(0)),n(a.at(1)),n(a.at(2)))}
 #[func] fn lights(&mut self){let mut h=self.house.clone().unwrap();
 call!(h,"add_room_light","sala","Sala",v(-5.8,2.98,3.65),v(-1.64,1.35,3.93),Vector3::LEFT);
 call!(h,"add_room_light","cocina","Cocina",v(6.0,2.98,3.7),v(1.64,1.35,4.63),Vector3::RIGHT);
 call!(h,"add_room_light","dormitorio","Dormitorio principal",v(-6.1,2.98,-0.8),v(-1.64,1.35,0.50),Vector3::LEFT);
 call!(h,"add_room_light","invitados","Dormitorio de invitados",v(-8.0,2.98,-6.8),v(-6.70,1.35,-5.04),v(0.,0.,-1.));
 call!(h,"add_room_light","bano","Baño",v(-3.55,2.98,-6.8),v(-4.88,1.35,-5.04),v(0.,0.,-1.));
 call!(h,"add_room_light","servicio","Lavandería",v(6.0,2.98,-1.8),v(1.64,1.35,-0.55),Vector3::RIGHT);
 call!(h,"add_room_light","bodega","Acceso al sótano",v(4.45,2.98,-6.9),v(1.64,1.35,-5.60),Vector3::RIGHT);
 call!(h,"add_room_light","pasillo","Pasillo",v(0.,2.98,1.4),v(-1.16,1.35,3.93),Vector3::RIGHT);
 call!(h,"add_hall_fixture",v(0.,2.98,-5.8));
 call!(h,"add_hall_fixture",v(-6.80,2.98,-3.90));
 call!(h,"add_porch_light");

 }
 #[func] pub(crate) fn room_at(p:Vector3)->GString{if p.y< -1.6{return "sotano".into();}for (key,room) in Self::rooms().iter_shared(){if room.to::<Rect2>().contains_point(Vector2::new(p.x,p.z)){let id=key.to::<GString>();return if id=="pasillo_oeste"{"pasillo".into()}else{id};}}if p.x.abs()<1.4{"pasillo".into()}else{"".into()}}
}
