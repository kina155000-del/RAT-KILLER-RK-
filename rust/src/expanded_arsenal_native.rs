//! Existing fictional arcade exterior model artwork. No functional device
//! construction: these are decorative primitive game meshes and grip markers.
use godot::prelude::*;
use godot::classes::{Node3D,Marker3D};
use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use crate::{visuals_native::RKVisuals,rules_native::RKRules};
const IDS:[&str;5]=["shock_baton","net_launcher","burst_repeater","cryo_projector","nova_launcher"];
fn v(x:f32,y:f32,z:f32)->Vector3{Vector3::new(x,y,z)}
fn c(r:f32,g:f32,b:f32)->Color{Color::from_rgb(r,g,b)}
const PI:f32=std::f32::consts::PI;
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub struct RKExpandedArsenal{}
#[godot_api]
impl RKExpandedArsenal{
 #[func] fn ids()->Array<GString>{IDS.into_iter().map(GString::from).collect()}
 #[func] fn marker(mut w:Gd<Node3D>,id:GString,pos:Vector3){let mut m=Marker3D::new_alloc();m.set_name(&id.to_string());m.set_position(pos);w.add_child(&m);}
 #[func] fn piece(w:Gd<Node3D>,kind:GString,pos:Vector3,size:Vector3,color:Color,#[opt(default=Vector3::ZERO)]rot:Vector3,#[opt(default=0.0)]emission:f64){RKVisuals::shape(w,kind,pos,size,color,rot,emission).set_cast_shadows_setting(ShadowCastingSetting::OFF);}
 #[func] pub(crate) fn build(mut parent:Gd<Node3D>,id:GString)->Gd<Node3D>{
  let mut w=Node3D::new_alloc();w.set_name(&format!("Weapon_{id}"));parent.add_child(&w);w.set_meta("rk_original_modular",&true.to_variant());let metal=c(0.19,0.24,0.28);let dark=c(0.075,0.10,0.12);let light=c(0.52,0.60,0.63);let accent=RKRules::weapons().get_or_nil(&id).to::<VarDictionary>().get_or_nil("color").to::<Color>();
  macro_rules! p{($kind:literal,$at:expr,$size:expr,$color:expr)=>{Self::piece(w.clone(),$kind.into(),$at,$size,$color,Vector3::ZERO,0.)};($kind:literal,$at:expr,$size:expr,$color:expr,$rot:expr)=>{Self::piece(w.clone(),$kind.into(),$at,$size,$color,$rot,0.)};($kind:literal,$at:expr,$size:expr,$color:expr,$rot:expr,$e:expr)=>{Self::piece(w.clone(),$kind.into(),$at,$size,$color,$rot,$e)}}
  Self::marker(w.clone(),"GripPrimary".into(),Vector3::ZERO);
  if id=="shock_baton"{
   p!("cylinder",v(0.,0.,-0.10),v(0.095,0.31,0.095),dark,v(PI/2.,0.,0.));
   for i in 0..5{p!("cylinder",v(0.,0.,-0.02-0.055*i as f32),v(0.108,0.025,0.108),light,v(PI/2.,0.,0.));}
   p!("cylinder",v(0.,0.,-0.49),v(0.10,0.58,0.10),metal,v(PI/2.,0.,0.));
   for side in [-1.,1.]{p!("box",v(side*0.047,0.,-0.49),v(0.025,0.045,0.54),accent,Vector3::ZERO,0.8);p!("box",v(side*0.055,0.,-0.81),v(0.045,0.065,0.13),light);}
   p!("cylinder",v(0.,0.,-0.28),v(0.15,0.065,0.15),metal,v(PI/2.,0.,0.));return w;
  }
  p!("box",v(0.,0.045,-0.17),v(0.18,0.19,0.43),metal);p!("box",v(0.,-0.12,-0.035),v(0.115,0.26,0.16),dark,v(-0.20,0.,0.));p!("box",v(0.,0.15,-0.16),v(0.13,0.04,0.35),light);
  Self::marker(w.clone(),"GripSupport".into(),v(0.,-0.065,-0.44));
  for side in [-1.,1.]{p!("box",v(side*0.096,0.047,-0.18),v(0.027,0.105,0.26),accent);for i in 0..3{p!("box",v(side*0.113,0.06,-0.10-0.075*i as f32),v(0.015,0.072,0.027),dark);}}
  match id.to_string().as_str(){
   "net_launcher"=>{p!("cylinder",v(0.,0.06,-0.43),v(0.29,0.23,0.29),metal,v(PI/2.,0.,0.));for side in [-1.,1.]{p!("box",v(side*0.19,0.065,-0.54),v(0.09,0.12,0.33),accent,v(0.,side*0.12,0.));p!("sphere",v(side*0.19,0.065,-0.72),v(0.11,0.11,0.11),accent,Vector3::ZERO,0.5);}p!("box",v(0.,-0.065,-0.43),v(0.16,0.10,0.25),dark);},
   "burst_repeater"=>{p!("box",v(0.,0.07,-0.56),v(0.18,0.17,0.40),dark);for x in [-0.053,0.,0.053]{p!("cylinder",v(x,0.06,-0.78),v(0.038,0.40,0.038),light,v(PI/2.,0.,0.));}p!("box",v(0.,-0.18,-0.29),v(0.14,0.28,0.19),dark,v(0.10,0.,0.));p!("box",v(0.,0.035,0.16),v(0.14,0.18,0.32),metal);p!("box",v(0.,0.21,-0.14),v(0.10,0.085,0.17),accent);},
   "cryo_projector"=>{p!("cylinder",v(0.,0.045,-0.56),v(0.23,0.48,0.23),metal,v(PI/2.,0.,0.));p!("cylinder",v(0.,0.04,-0.81),v(0.29,0.12,0.29),accent,v(PI/2.,0.,0.),0.3);for side in [-1.,1.]{p!("cylinder",v(side*0.17,0.045,-0.32),v(0.11,0.44,0.11),accent,v(PI/2.,0.,0.),0.35);p!("box",v(side*0.17,0.045,-0.18),v(0.15,0.14,0.075),light);}p!("box",v(0.,-0.10,-0.44),v(0.19,0.085,0.28),dark);},
   "nova_launcher"=>{p!("cylinder",v(0.,0.07,-0.46),v(0.35,0.51,0.35),metal,v(PI/2.,0.,0.));p!("cylinder",v(0.,0.07,-0.74),v(0.40,0.11,0.40),accent,v(PI/2.,0.,0.));p!("sphere",v(0.,0.07,-0.79),v(0.23,0.23,0.09),accent,Vector3::ZERO,1.0);for side in [-1.,1.]{p!("box",v(side*0.16,-0.02,-0.43),v(0.10,0.14,0.34),dark);}p!("box",v(0.,0.04,0.17),v(0.20,0.20,0.33),dark);p!("box",v(0.,0.26,-0.16),v(0.115,0.075,0.19),accent);},
   _=>{}
  }w
 }
}
