//! Original exterior-only fictional service robot artwork. The same
//! decorative chamfered mesh panels, independent wheels and visual indicators.
use godot::prelude::*;
use godot::classes::{Node3D,Object,Engine,SceneTree,MeshInstance3D,StandardMaterial3D,SurfaceTool,TorusMesh,Label3D,Material,Mesh};
use godot::classes::base_material_3d::Feature;
use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use godot::classes::mesh::PrimitiveType;
use crate::visuals_native::RKVisuals;
use std::f32::consts::{PI,TAU};
const DARK:Color=Color::from_rgb(0.045,0.061,0.072);
const RUBBER:Color=Color::from_rgb(0.035,0.041,0.046);
const FRAME:Color=Color::from_rgb(0.14,0.19,0.23);
const STEEL:Color=Color::from_rgb(0.54,0.64,0.69);
const GOLD:Color=Color::from_rgb(0.94,0.62,0.095);
const GOLD_DARK:Color=Color::from_rgb(0.60,0.35,0.065);
const IVORY:Color=Color::from_rgb(0.79,0.85,0.83);
const TEAL:Color=Color::from_rgb(0.12,0.62,0.57);
const GLASS:Color=Color::from_rgb(0.025,0.115,0.15);
const CYAN:Color=Color::from_rgb(0.10,0.88,1.0);
const RED:Color=Color::from_rgb(0.95,0.17,0.10);
const WHITE:Color=Color::from_rgb(1.,0.94,0.76);
fn v(x:f32,y:f32,z:f32)->Vector3{Vector3::new(x,y,z)}
fn c(r:f32,g:f32,b:f32)->Color{Color::from_rgb(r,g,b)}
fn cache(name:&str)->VarDictionary{if let Some(mut root)=Engine::singleton().get_main_loop().and_then(|l|l.try_cast::<SceneTree>().ok()).and_then(|t|t.get_root()){let key=format!("rk_robot_{name}");if root.has_meta(&key){return root.get_meta(&key).to::<VarDictionary>();}let d=VarDictionary::new();root.set_meta(&key,&d.to_variant());d}else{VarDictionary::new()}}
fn mat(col:Color,metal:f32,emission:f64)->Gd<StandardMaterial3D>{
 let key=format!("{}{}{}",col.to_variant().stringify(),(metal as f64).to_variant().stringify(),emission.to_variant().stringify());let mut cache=cache("surfaces");
 if let Some(m)=cache.get(key.as_str()){return m.to::<Gd<StandardMaterial3D>>();}
 let mut m=StandardMaterial3D::new_gd();m.set_albedo(col);m.set_metallic(metal);m.set_roughness(if metal>0.3{0.45}else{0.72});if emission>0.{m.set_feature(Feature::EMISSION,true);m.set_emission(col);m.set_emission_energy_multiplier(emission as f32);}cache.set(key.as_str(),&m);m
}
fn part(parent:&Gd<Node3D>,kind:&str,p:Vector3,s:Vector3,c:Color,r:Vector3,e:f64,metal:f32)->Gd<MeshInstance3D>{let mut mesh=RKVisuals::shape(parent.clone(),kind.into(),p,s,c,r,0.);mesh.set_material_override(&mat(c,metal,e));mesh.set_cast_shadows_setting(ShadowCastingSetting::OFF);mesh}
fn ring(hx:f32,hz:f32,y:f32,b:f32)->[Vector3;8]{[v(-hx+b,y,-hz),v(hx-b,y,-hz),v(hx,y,-hz+b),v(hx,y,hz-b),v(hx-b,y,hz),v(-hx+b,y,hz),v(-hx,y,hz-b),v(-hx,y,-hz+b)]}
fn triangle(st:&mut Gd<SurfaceTool>,a:Vector3,mut b:Vector3,mut c:Vector3,out:Vector3){
 let mut normal=(b-a).cross(c-a).normalized_or_zero();if normal.dot(out)<0.{std::mem::swap(&mut b,&mut c);normal=-normal;}
 for p in [a,c,b]{st.set_normal(normal);st.add_vertex(p);}
}
fn panel(parent:&Gd<Node3D>,p:Vector3,s:Vector3,c:Color,b:f32,r:Vector3,metal:f32)->Gd<MeshInstance3D>{
 let b=b.min(s.x.min(s.y).min(s.z)*0.30);let key=format!("{}{}",s.to_variant().stringify(),(b as f64).to_variant().stringify());let mut cache=cache("bevel");
 let mesh=if let Some(m)=cache.get(key.as_str()){m.to::<Gd<Mesh>>()}else{
  let mut st=SurfaceTool::new_gd();st.begin(PrimitiveType::TRIANGLES);let (x,y,z)=(s.x*0.5,s.y*0.5,s.z*0.5);let rings=[ring(x-b*0.65,z-b*0.65,-y,b*0.52),ring(x,z,-y+b,b),ring(x,z,y-b,b),ring(x-b*0.65,z-b*0.65,y,b*0.52)];
  for h in 0..3{for i in 0..8{let n=(i+1)%8;let (a,d,k,j)=(rings[h][i],rings[h+1][n],rings[h][n],rings[h+1][i]);let out=(a+d)*0.5;triangle(&mut st,a,k,d,out);triangle(&mut st,a,d,j,out);}}
  for i in 0..8{triangle(&mut st,v(0.,y,0.),rings[3][i],rings[3][(i+1)%8],Vector3::UP);triangle(&mut st,v(0.,-y,0.),rings[0][i],rings[0][(i+1)%8],Vector3::DOWN);}
  let m=st.commit().unwrap().upcast::<Mesh>();cache.set(key.as_str(),&m);m
 };
 let mut m=MeshInstance3D::new_alloc();m.set_mesh(&mesh);m.set_material_override(&mat(c,metal,0.));m.set_position(p);m.set_rotation(r);m.set_cast_shadows_setting(ShadowCastingSetting::OFF);parent.clone().add_child(&m);m
}
fn direct_batch(parent:&Gd<Node3D>){
 let mut groups:Vec<(Option<Gd<Material>>,Gd<SurfaceTool>)>=Vec::new();
 for child in parent.get_children().iter_shared(){let Ok(mi)=child.try_cast::<MeshInstance3D>()else{continue;};if mi.has_meta("dynamic"){continue;}let Some(mesh)=mi.get_mesh()else{continue;};let m=mi.get_material_override();
  let i=if let Some(i)=groups.iter().position(|(mat,_)|*mat==m){i}else{let mut st=SurfaceTool::new_gd();st.begin(PrimitiveType::TRIANGLES);st.set_material(m.as_ref());groups.push((m.clone(),st));groups.len()-1};let tx=mi.get_transform();for surface in 0..mesh.get_surface_count(){groups[i].1.append_from(&mesh,surface,tx);}mi.free();
 }
 for (mat,mut st) in groups{let mut m=MeshInstance3D::new_alloc();m.set_mesh(&st.commit().unwrap());m.set_material_override(mat.as_ref());m.set_cast_shadows_setting(ShadowCastingSetting::OFF);parent.clone().add_child(&m);}
}
fn pivot(parent:&Gd<Node3D>,p:Vector3,name:&str)->Gd<Node3D>{let mut n=Node3D::new_alloc();n.set_name(name);parent.clone().add_child(&n);n.set_position(p);n}
fn torus(parent:&Gd<Node3D>,p:Vector3,r:f32,width:f32,col:Color)->Gd<MeshInstance3D>{
 let key=format!("torus{}{}",(r as f64).to_variant().stringify(),(width as f64).to_variant().stringify());let mut cache=cache("bevel");
 let mesh=if let Some(m)=cache.get(key.as_str()){m.to::<Gd<TorusMesh>>()}else{let mut m=TorusMesh::new_gd();m.set_inner_radius(r-width);m.set_outer_radius(r);m.set_rings(20);m.set_ring_segments(10);cache.set(key.as_str(),&m);m};
 let mut mi=MeshInstance3D::new_alloc();mi.set_mesh(&mesh);mi.set_material_override(&mat(col,0.,0.));mi.set_rotation(v(0.,0.,PI/2.));mi.set_position(p);mi.set_cast_shadows_setting(ShadowCastingSetting::OFF);parent.clone().add_child(&mi);mi
}
fn wheel(parent:&Gd<Node3D>,x:f32,z:f32,r:f32,index:usize,side:f32)->Gd<Node3D>{
 let node=pivot(parent,v(x,r,z),&format!("Wheel{index}"));let width=0.10;
 part(&node,"cylinder",Vector3::ZERO,v(r*1.70,width,r*1.70),RUBBER,v(0.,0.,PI/2.),0.,0.);torus(&node,Vector3::ZERO,r,0.031,RUBBER);
 for side in [-1.,1.]{torus(&node,v(side*0.027,0.,0.),r*0.92,0.025,RUBBER);}
 part(&node,"cylinder",v(side*0.052,0.,0.),v(r*1.16,0.018,r*1.16),STEEL,v(0.,0.,PI/2.),0.,0.58);
 part(&node,"cylinder",v(side*0.064,0.,0.),v(r*0.86,0.026,r*0.86),FRAME,v(0.,0.,PI/2.),0.,0.35);
 part(&node,"cylinder",v(side*0.080,0.,0.),v(r*0.47,0.03,r*0.47),STEEL,v(0.,0.,PI/2.),0.,0.63);
 for i in 0..10{let a=TAU*i as f32/10.;let radial=v(0.,a.cos(),a.sin());part(&node,"box",radial*r*0.94,v(width,0.018,0.025),FRAME,v(a,0.,0.),0.,0.);}
 for i in 0..6{let a=TAU*i as f32/6.;part(&node,"cylinder",v(side*0.082,a.cos()*r*0.34,a.sin()*r*0.34),v(0.018,0.017,0.018),GOLD_DARK,v(0.,0.,PI/2.),0.,0.5);}
 direct_batch(&node);node
}
fn light(parent:&Gd<Node3D>,p:Vector3,s:Vector3,c:Color,r:Vector3)->Gd<MeshInstance3D>{part(parent,"box",p,s,c,r,1.3,0.1)}
fn badge(parent:&Gd<Node3D>,p:Vector3,text:&str,side:f32,c:Color){let mut l=Label3D::new_alloc();l.set_text(text);l.set_font_size(36);l.set_pixel_size(0.0016);l.set_modulate(c);l.set_outline_size(0);l.set("no_depth_test",&false.to_variant());l.set_rotation(v(0.,side*PI/2.,0.));parent.clone().add_child(&l);l.set_position(p);}
macro_rules! pan{($parent:ident,$p:expr,$s:expr,$c:expr,$b:expr)=>{panel(&$parent,$p,$s,$c,$b,Vector3::ZERO,0.25)};($parent:ident,$p:expr,$s:expr,$c:expr,$b:expr,$r:expr)=>{panel(&$parent,$p,$s,$c,$b,$r,0.25)};($parent:ident,$p:expr,$s:expr,$c:expr,$b:expr,$r:expr,$m:expr)=>{panel(&$parent,$p,$s,$c,$b,$r,$m)}}
macro_rules! prt{($parent:ident,$k:expr,$p:expr,$s:expr,$c:expr)=>{part(&$parent,$k,$p,$s,$c,Vector3::ZERO,0.,0.20)};($parent:ident,$k:expr,$p:expr,$s:expr,$c:expr,$r:expr)=>{part(&$parent,$k,$p,$s,$c,$r,0.,0.20)};($parent:ident,$k:expr,$p:expr,$s:expr,$c:expr,$r:expr,$e:expr,$m:expr)=>{part(&$parent,$k,$p,$s,$c,$r,$e,$m)}}
macro_rules! lt{($parent:ident,$p:expr,$s:expr,$c:expr)=>{light(&$parent,$p,$s,$c,Vector3::ZERO)}}
macro_rules! d{($($k:literal:$v:expr),*$(,)?)=>{{let mut d=VarDictionary::new();$(d.set($k,&($v).to_variant());)*d}}}
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub struct RKRobotArt{}
pub fn art_object()->Gd<Object>{RKRobotArt::new_gd().upcast()}
#[godot_api]
impl RKRobotArt{
 #[func] pub(crate) fn logistics(mut root:Gd<Node3D>)->VarDictionary{
root.set_meta("rk_robot_art",&("logistics").to_variant());
let chassis=pivot(&root,Vector3::ZERO,"CargoRover");
pan!(chassis,v(0.,0.265,0.),v(0.49,0.18,1.04),FRAME,0.05);
pan!(chassis,v(0.,0.41,-0.33),v(0.575,0.32,0.36),GOLD,0.06,v(-0.16,0.,0.));
pan!(chassis,v(0.,0.66,-0.32),v(0.51,0.29,0.34),GOLD,0.06);
pan!(chassis,v(0.,0.76,-0.29),v(0.43,0.09,0.30),STEEL,0.025,v(-0.07,0.,0.),0.65);
pan!(chassis,v(0.,0.65,-0.515),v(0.49,0.18,0.035),DARK,0.012);
pan!(chassis,v(0.,0.65,-0.537),v(0.43,0.115,0.014),GLASS,0.004);
for x in [-0.13,0.13]{
lt!(chassis,v(x,0.65,-0.547),v(0.14,0.034,0.012),CYAN);
pan!(chassis,v(x,0.49,-0.525),v(0.14,0.08,0.06),DARK,0.02);
lt!(chassis,v(x,0.49,-0.557),v(0.11,0.035,0.012),WHITE);
}
pan!(chassis,v(0.,0.305,-0.57),v(0.59,0.12,0.09),FRAME,0.025);
prt!(chassis,"box",v(0.,0.29,-0.625),v(0.36,0.035,0.012),STEEL);
pan!(chassis,v(0.,0.43,0.175),v(0.62,0.10,0.78),STEEL,0.022,Vector3::ZERO,0.55);
for i in 0..7{
prt!(chassis,"box",v(((i-3) as f32)*0.077,0.488,0.175),v(0.027,0.013,0.68),FRAME);
}
for side in [-1.0,1.0]{
pan!(chassis,v(side*0.30,0.56,0.175),v(0.065,0.18,0.77),GOLD,0.019);
pan!(chassis,v(side*0.306,0.67,0.175),v(0.058,0.034,0.80),FRAME,0.01);
for z in [-0.14,0.12,0.39]{
pan!(chassis,v(side*0.337,0.58,z),v(0.024,0.13,0.065),GOLD_DARK,0.006);
}
for z in [-0.13,0.44]{
prt!(chassis,"cylinder",v(side*0.302,0.689,z),v(0.045,0.025,0.045),STEEL);
}
pan!(chassis,v(side*0.294,0.36,-0.19),v(0.075,0.10,0.19),GOLD_DARK,0.02);
for i in 0..4{
prt!(chassis,"box",v(side*0.280,0.56,-0.31+(i as f32)*0.042),v(0.014,0.055,0.018),FRAME,v(-0.28,0.,0.));
}
badge(&chassis,v(side*0.345,0.595,0.181),"RK–L3",side,DARK);
}
pan!(chassis,v(0.,0.56,0.575),v(0.64,0.19,0.055),GOLD,0.018);
prt!(chassis,"box",v(0.,0.61,0.608),v(0.43,0.055,0.016),FRAME);
for x in [-0.23,0.23]{
lt!(chassis,v(x,0.51,0.610),v(0.11,0.034,0.012),RED);
}
pan!(chassis,v(0.,0.64,-0.19),v(0.61,0.33,0.05),FRAME,0.016);
let mut wheels=Array::<Gd<Node3D>>::new();
for side in [-1.0,1.0]{
for z in [-0.34,0.10,0.42]{
wheels.push(&wheel(&root,side*0.31,z,0.145,wheels.len(),side));
pan!(chassis,v(side*0.316,0.325,z),v(0.17,0.065,0.29),GOLD,0.018);
}
}
let beacon_base=pivot(&chassis,v(0.,0.835,-0.31),"SensorTurret");
prt!(beacon_base,"cylinder",Vector3::ZERO,v(0.17,0.055,0.17),FRAME);
pan!(beacon_base,v(0.,0.047,0.),v(0.122,0.06,0.11),GLASS,0.015);
let mut beacon=lt!(beacon_base,v(0.,0.083,0.),v(0.08,0.02,0.08),GOLD);
beacon.set_meta("dynamic",&(true).to_variant());
direct_batch(&beacon_base);
let mut status=Array::<Gd<MeshInstance3D>>::new();
for i in 0..5{
let mut m=prt!(chassis,"box",v(((i-2) as f32)*0.065,0.792,-0.445),v(0.043,0.022,0.031),STEEL);
m.set_meta("dynamic",&(true).to_variant());
status.push(&m);
}
direct_batch(&chassis);
d!{"chassis":chassis,"wheels":wheels,"beacon":beacon,"status":status}
}
 #[func] pub(crate) fn collector(mut root:Gd<Node3D>)->VarDictionary{
root.set_meta("rk_robot_art",&("collector").to_variant());
let chassis=pivot(&root,Vector3::ZERO,"CollectorChassis");
pan!(chassis,v(0.,0.30,0.035),v(0.53,0.23,0.91),FRAME,0.055);
pan!(chassis,v(0.,0.49,0.13),v(0.57,0.28,0.63),TEAL,0.068);
pan!(chassis,v(0.,0.61,0.22),v(0.48,0.14,0.40),IVORY,0.039);
pan!(chassis,v(0.,0.47,-0.26),v(0.55,0.27,0.26),IVORY,0.04,v(-0.22,0.,0.));
pan!(chassis,v(0.,0.29,-0.45),v(0.59,0.13,0.12),FRAME,0.03);
pan!(chassis,v(0.,0.43,-0.405),v(0.42,0.105,0.045),DARK,0.013);
for x in [-0.19,0.19]{
lt!(chassis,v(x,0.46,-0.434),v(0.08,0.034,0.017),WHITE);
}
pan!(chassis,v(0.,0.42,0.20),v(0.50,0.08,0.41),STEEL,0.021);
for side in [-1.0,1.0]{
pan!(chassis,v(side*0.26,0.55,0.23),v(0.052,0.13,0.41),IVORY,0.014);
pan!(chassis,v(side*0.28,0.66,0.24),v(0.043,0.027,0.42),FRAME,0.008);
for j in 0..4{
prt!(chassis,"box",v(side*0.295,0.49,-0.025+(j as f32)*0.054),v(0.015,0.052,0.022),FRAME,v(0.22,0.,0.));
}
badge(&chassis,v(side*0.31,0.59,0.154),"RK–C",side,IVORY);
}
pan!(chassis,v(0.,0.51,0.47),v(0.48,0.16,0.055),TEAL,0.016);
lt!(chassis,v(0.,0.55,0.505),v(0.26,0.025,0.013),RED);
let mut wheels=Array::<Gd<Node3D>>::new();
for side in [-1.0,1.0]{
for z in [-0.265,0.29]{
wheels.push(&wheel(&root,side*0.293,z,0.135,wheels.len(),side));
pan!(chassis,v(side*0.31,0.31,z),v(0.16,0.066,0.26),TEAL,0.022);
}
}
pan!(chassis,v(0.,0.76,-0.18),v(0.14,0.29,0.15),FRAME,0.026);
let head=pivot(&chassis,v(0.,0.89,-0.18),"OpticalHead");
pan!(head,Vector3::ZERO,v(0.34,0.21,0.21),IVORY,0.05);
pan!(head,v(0.,0.002,-0.122),v(0.29,0.12,0.033),GLASS,0.010);
prt!(head,"sphere",v(0.,0.004,-0.148),v(0.10,0.10,0.035),CYAN,Vector3::ZERO,0.7,0.1);
for x in [-0.095,0.095]{
lt!(head,v(x,0.004,-0.144),v(0.038,0.022,0.009),CYAN);
}
let mut lamp=lt!(head,v(0.,0.117,0.),v(0.085,0.018,0.035),TEAL);
lamp.set_meta("dynamic",&(true).to_variant());
direct_batch(&head);
let arm=pivot(&chassis,v(0.,0.47,-0.25),"ServiceFork");
for side in [-1.0,1.0]{
prt!(arm,"cylinder",v(side*0.215,0.,0.),v(0.13,0.08,0.13),STEEL,v(0.,0.,PI/2.),0.,0.56);
pan!(arm,v(side*0.215,-0.12,-0.125),v(0.06,0.09,0.34),FRAME,0.022,v(-0.46,0.,0.),0.56);
pan!(arm,v(side*0.18,-0.22,-0.29),v(0.07,0.055,0.19),IVORY,0.014,v(0.,side*0.20,0.),0.35);
pan!(arm,v(side*0.125,-0.225,-0.38),v(0.10,0.065,0.10),TEAL,0.022,v(0.,-side*0.23,0.));
}
prt!(arm,"cylinder",v(0.,-0.16,-0.26),v(0.05,0.36,0.05),STEEL,v(0.,0.,PI/2.),0.,0.64);
direct_batch(&arm);
direct_batch(&chassis);
d!{"chassis":chassis,"wheels":wheels,"arm":arm,"head":head,"lamp":lamp}
}
 #[func] pub(crate) fn combat(mut root:Gd<Node3D>,tier:i64)->VarDictionary{
root.set_meta("rk_robot_art",&("combat").to_variant());
root.set_meta("rk_robot_tier",&(tier).to_variant());
let armor=[c(0.60,0.26,0.14),c(0.90,0.47,0.12),c(0.56,0.22,0.40)][(tier-1) as usize];
let accent=[c(0.30,0.92,0.85),c(0.42,0.82,1.0),c(0.90,0.44,1.0)][(tier-1) as usize];
let chassis=pivot(&root,Vector3::ZERO,"TankRoverChassis");
pan!(chassis,v(0.,0.265,0.),v(0.56,0.22,0.99),FRAME,0.052);
pan!(chassis,v(0.,0.425,0.015),v(0.61,0.28,0.92),armor,0.075);
pan!(chassis,v(0.,0.555,-0.05),v(0.50,0.13,0.72),STEEL,0.033,Vector3::ZERO,0.52);
pan!(chassis,v(0.,0.38,-0.49),v(0.59,0.18,0.09),DARK,0.035,v(-0.18,0.,0.));
for x in [-0.19,0.19]{
lt!(chassis,v(x,0.405,-0.548),v(0.10,0.035,0.013),WHITE);
}
pan!(chassis,v(0.,0.30,-0.54),v(0.60,0.085,0.075),FRAME,0.025);
for side in [-1.,1.]{
pan!(chassis,v(side*0.325,0.485,0.),v(0.10,0.14,0.80),FRAME,0.03);
for z in [-0.31,-0.05,0.22]{
pan!(chassis,v(side*0.374,0.49,z),v(0.028,0.108,0.21),armor,0.012,v(0.,0.,side*0.08));
}
if tier>=2{
for z in [-0.20,0.18]{
pan!(chassis,v(side*0.37,0.58,z),v(0.045,0.095,0.27),STEEL,0.018,v(0.,0.,side*0.20),0.56);
}
}
badge(&chassis,v(side*0.403,0.505,0.06),&format!("RK–T{tier}"),side,IVORY);
}
pan!(chassis,v(0.,0.39,0.49),v(0.56,0.15,0.045),FRAME,0.015);
for x in [-0.20,0.20]{
lt!(chassis,v(x,0.41,0.519),v(0.12,0.034,0.014),RED);
}
let mut wheels=Array::<Gd<Node3D>>::new();
let zs:Vec<f32>=if tier==1{vec![-0.31,0.31]}else{vec![-0.35,0.,0.35]};
for side in [-1.,1.]{
for z in zs.iter().copied(){
wheels.push(&wheel(&root,side*0.315,z,0.145,wheels.len(),side));
}
}
prt!(chassis,"cylinder",v(0.,0.64,0.),v(0.43,0.11,0.43),DARK,Vector3::ZERO,0.,0.40);
let turret=pivot(&chassis,v(0.,0.72,0.),"EnergyTurret");
pan!(turret,v(0.,0.045,0.07),v(0.47,0.24,0.40),armor,0.058);
pan!(turret,v(0.,0.16,0.10),v(0.41,0.075,0.32),FRAME,0.022,Vector3::ZERO,0.42);
pan!(turret,v(0.,0.043,-0.155),v(0.34,0.13,0.04),GLASS,0.011);
for x in [-0.10,0.10]{
lt!(turret,v(x,0.052,-0.180),v(0.07,0.027,0.012),accent);
}
let emitter=pivot(&turret,v(0.,0.053,-0.14),"ArcadePulseEmitter");
pan!(emitter,v(0.,0.,-0.12),v(0.23,0.23,0.32),FRAME,0.056);
prt!(emitter,"cylinder",v(0.,0.,-0.27),v(0.19,0.10,0.19),STEEL,v(PI/2.,0.,0.),0.,0.50);
prt!(emitter,"cylinder",v(0.,0.,-0.33),v(0.22,0.09,0.22),armor,v(PI/2.,0.,0.));
prt!(emitter,"sphere",v(0.,0.,-0.392),v(0.14,0.14,0.065),accent,Vector3::ZERO,1.4,0.1);
let muzzle=pivot(&emitter,v(0.,0.,-0.44),"PulseOrigin");
if tier==3{
for side in [-1.,1.]{
pan!(turret,v(side*0.25,0.045,0.08),v(0.09,0.19,0.30),FRAME,0.023);
lt!(turret,v(side*0.305,0.075,0.08),v(0.018,0.03,0.19),accent);
}
}
direct_batch(&emitter);
direct_batch(&turret);
direct_batch(&chassis);
d!{"chassis":chassis,"wheels":wheels,"turret":turret,"emitter":emitter,"muzzle":muzzle,"color":accent}
}
}
