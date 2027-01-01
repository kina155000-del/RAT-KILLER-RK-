//! Native lower-storey room, smooth physical stairway, authored shelving and
//! refuge geometry. The route cache uses the same native A* grid as before.
use godot::prelude::*;
use godot::classes::{Object,ResourceLoader,Script,MeshInstance3D,VisualInstance3D,StaticBody3D,CollisionShape3D,BoxShape3D,RandomNumberGenerator};
use crate::{RKRustNavGrid,scene_helpers::RKSpatialRectIndex,render_batches::RKStaticBatches,house_materials_native::RKHouseMaterials};
use std::f32::consts::{PI,TAU};
const DEPTH:f64=3.25;
const FLOOR:f32=-3.25;
const X0:f64=5.05;
const X1:f64=9.0;
const Z:f32=-6.95;
const CELL:f64=0.40;
const WALL:Color=Color::from_rgb(0.39,0.43,0.41);
const STEEL:Color=Color::from_rgb(0.22,0.30,0.31);
const WOOD:Color=Color::from_rgb(0.47,0.36,0.23);
const DARK:Color=Color::from_rgb(0.14,0.19,0.20);
fn aperture()->Rect2{Rect2::from_components(5.,-7.72,4.58,1.54)}
fn room()->Rect2{Rect2::from_components(0.10,-8.55,10.05,13.95)}
fn region()->Rect2i{Rect2i::from_components(0,-22,27,37)}
fn v(x:f32,y:f32,z:f32)->Vector3{Vector3::new(x,y,z)}
fn c(r:f32,g:f32,b:f32)->Color{Color::from_rgb(r,g,b)}
fn n(v:Variant)->f64{v.try_to::<f64>().or_else(|_|v.try_to::<i64>().map(|n|n as f64)).unwrap_or(0.)}
fn script(path:&str)->Gd<Script>{ResourceLoader::singleton().load(path).expect("RK visual helper").cast()}
macro_rules! get{($t:ident,$f:ident)=>{{let g=$t.bind();g.$f.clone()}}}
macro_rules! dict{($($k:literal:$v:expr),*$(,)?)=>{{let mut d=VarDictionary::new();$(d.set($k,&($v).to_variant());)*d}}}
fn piece(art:&mut Gd<Object>,p:Vector3,size:Vector3,color:Color,kind:&str,rot:Vector3){art.call("piece",&[p.to_variant(),size.to_variant(),color.to_variant(),kind.to_variant(),rot.to_variant()]);}
fn box_art(art:&mut Gd<Object>,p:Vector3,size:Vector3,color:Color){piece(art,p,size,color,"box",Vector3::ZERO);}
#[derive(GodotClass)]
#[class(base=Node3D,init)]
pub struct RKBasement {
 #[var] obstacles:Array<Rect2>,
 #[var] #[init(val=RKSpatialRectIndex::new_gd())] obstacle_index:Gd<RKSpatialRectIndex>,
 #[var] #[init(val=RKSpatialRectIndex::new_gd())] overhead_index:Gd<RKSpatialRectIndex>,
 #[var] perches:Array<VarDictionary>,
 #[var] overheads:Array<VarDictionary>,
 #[var] hideouts:Array<VarDictionary>,
 #[var] #[init(val=RandomNumberGenerator::new_gd())] rng:Gd<RandomNumberGenerator>,
 #[var] nav_grids:VarDictionary,
 #[var] art:Option<Gd<Object>>,
}
#[godot_api]
impl RKBasement{
 #[func] fn nav_cell()->f64{CELL}
 #[func] fn depth()->f64{DEPTH}
 #[func] fn floor_y()->f64{FLOOR as f64}
 #[func] fn stair_x0()->f64{X0}
 #[func] fn stair_x1()->f64{X1}
 #[func] fn stair_z()->f64{-6.95}
 #[func] fn aperture()->Rect2{aperture()}
 #[func] fn room()->Rect2{room()}
 #[func] fn is_stair(&self,p:Vector3,#[opt(default=0.0)] radius:f64)->bool{aperture().grow(radius as f32).contains_point(Vector2::new(p.x,p.z))}
 #[func] fn stair_surface(&self,x:f64)->f64{-DEPTH*((x-X0)/(X1-X0)).clamp(0.,1.)}
 #[func] fn lower_rat_landing(&self,p:Vector3,radius:f64)->bool{p.y<FLOOR+0.20&&(p.x as f64)>=X1+radius+0.07&&(p.x as f64)<room().end().x as f64-radius-0.19}
 #[func] fn on_stair_surface(&self,p:Vector3)->bool{self.is_stair(p,0.)&&(p.y as f64-self.stair_surface(p.x as f64)).abs()<0.27}
 #[func] fn is_lower(&self,p:Vector3)->bool{p.y< -1.60}
 #[func(gd_self)] fn solid(mut this:Gd<Self>,p:Vector3,size:Vector3,#[opt(default=Vector3::ZERO)] rotation:Vector3){
  let mut body=StaticBody3D::new_alloc();body.set_position(p);body.set_rotation(rotation);body.set_collision_layer(1);body.set_collision_mask(0);let mut cs=CollisionShape3D::new_alloc();let mut sh=BoxShape3D::new_gd();sh.set_size(size);cs.set_shape(&sh);body.add_child(&cs);this.add_child(&body);
 }
 #[func(gd_self)] fn mesh(this:Gd<Self>,p:Vector3,size:Vector3,color:Color,#[opt(default="")] material_key:GString,#[opt(default=Vector3::ZERO)] rotation:Vector3)->Gd<MeshInstance3D>{
  let mut m=crate::visuals_native::visual_object().call("shape",&[this.to_variant(),"box".to_variant(),p.to_variant(),size.to_variant(),color.to_variant(),rotation.to_variant()]).to::<Gd<MeshInstance3D>>();if !material_key.is_empty(){m.set_material_override(&RKHouseMaterials::surface(material_key,0.85,Color::WHITE));}m
 }
 #[func(gd_self)] fn built_wall(this:Gd<Self>,p:Vector3,size:Vector3){Self::mesh(this.clone(),p,size,WALL,"wall_plaster".into(),Vector3::ZERO);Self::solid(this,p,size,Vector3::ZERO);}
 #[func(gd_self)] fn prop(mut this:Gd<Self>,p:Vector3,dims:Vector3,#[opt(default=true)] blocking:bool,#[opt(default=false)] climbable:bool){
  Self::solid(this.clone(),p,dims,Vector3::ZERO);let rect=Rect2::from_components(p.x-dims.x*0.5,p.z-dims.z*0.5,dims.x,dims.z);
  let mut a=this.bind_mut();if blocking{a.obstacles.push(rect);}if climbable{let name=format!("sotano_prop_{}",a.perches.len());a.perches.push(&dict!{"rect":rect,"top":(p.y+dims.y*0.5) as f64,"bottom":(p.y-dims.y*0.5) as f64,"name":name});}
 }
 #[func(gd_self)] fn build(mut this:Gd<Self>,quality:i64){
  this.set_name("Sotano");get!(this,rng).randomize();let mut decor=crate::house_decor_native::RKHouseDecor::new_gd();decor.bind_mut().configure(this.clone().upcast(),quality);let mut art=decor.upcast::<Object>();art.set("zone",&"Sotano".to_variant());this.bind_mut().art=Some(art.clone());
  let room=room();let ap=aperture();let center=room.center();let end=room.end();let a_end=ap.end();
  let p=v(center.x,FLOOR-0.09,center.y);let size=v(room.size.x,0.18,room.size.y);Self::mesh(this.clone(),p,size,WALL,"concrete_floor".into(),Vector3::ZERO);Self::solid(this.clone(),p,size,Vector3::ZERO);
  for x in [room.position.x,end.x]{Self::built_wall(this.clone(),v(x,FLOOR+1.42,center.y),v(0.28,2.84,room.size.y+0.28));}
  for z in [room.position.y,end.y]{Self::built_wall(this.clone(),v(center.x,FLOOR+1.42,z),v(room.size.x+0.28,2.84,0.28));}
  let length=(X1-X0) as f32;let slope=-(DEPTH/(X1-X0)).atan() as f32;let normal=v(-slope.sin(),slope.cos(),0.);let top=v(((X0+X1)*0.5) as f32,-DEPTH as f32*0.5,Z);let ramp=v((length*length+FLOOR*FLOOR).sqrt(),0.16,1.44);
  Self::solid(this.clone(),top-normal*0.08,ramp,v(0.,0.,slope));
  for i in 0..17{let x0=X0 as f32+i as f32*length/17.;let x1=X0 as f32+(i+1) as f32*length/17.;let y1=-(i+1) as f32*DEPTH as f32/17.;let riser=DEPTH as f32/17.;Self::mesh(this.clone(),v((x0+x1)*0.5,y1-riser*0.5,Z),v(x1-x0+0.018,riser,1.44),WOOD,"oak_floor".into(),Vector3::ZERO);box_art(&mut art,v(x0+0.035,y1+0.005,Z),v(0.035,0.025,1.42),c(0.53,0.52,0.45));}
  for side in [-1.,1.]{let rail=Z+side*0.73;piece(&mut art,top+v(0.,-0.19,side*0.72),v(ramp.x,0.22,0.10),DARK,"box",v(0.,0.,slope));piece(&mut art,top+v(0.,0.76,side*0.73),v(ramp.x,0.085,0.085),WOOD,"box",v(0.,0.,slope));for i in 0..5{let t=i as f32/4.;box_art(&mut art,v(X0 as f32+length*t,FLOOR*t+0.35,rail),v(0.07,0.80,0.07),STEEL);}}
  for edge in [-1.,1.]{let z=ap.center().y+edge*(ap.size.y*0.5-0.012);Self::mesh(this.clone(),v(ap.center().x,-0.286,z),v(ap.size.x,0.574,0.025),c(0.52,0.51,0.47),"concrete_floor".into(),Vector3::ZERO);}
  Self::mesh(this.clone(),v(a_end.x-0.012,-0.286,Z),v(0.025,0.574,ap.size.y),c(0.52,0.51,0.47),"concrete_floor".into(),Vector3::ZERO);
  for z in [ap.position.y-0.045,a_end.y+0.045]{let middle=(ap.position.x+a_end.x)*0.5;Self::solid(this.clone(),v(middle,0.48,z),v(ap.size.x,0.96,0.10),Vector3::ZERO);for i in 0..7{let x=ap.position.x+i as f32*ap.size.x/6.;box_art(&mut art,v(x,0.48,z),v(0.08,0.96,0.08),STEEL);}box_art(&mut art,v(middle,0.97,z),v(ap.size.x+0.12,0.10,0.13),WOOD);box_art(&mut art,v(middle,0.08,z),v(ap.size.x,0.12,0.09),STEEL);}
  Self::solid(this.clone(),v(a_end.x+0.06,0.48,Z),v(0.10,0.96,ap.size.y),Vector3::ZERO);box_art(&mut art,v(a_end.x+0.06,0.97,Z),v(0.13,0.10,ap.size.y+0.18),WOOD);for z in [ap.position.y,Z,a_end.y]{box_art(&mut art,v(a_end.x+0.06,0.48,z),v(0.08,0.96,0.08),STEEL);}
  Self::shelf(this.clone(),v(1.25,FLOOR,-7.15),2.60);Self::shelf(this.clone(),v(1.25,FLOOR,1.25),2.60);Self::shelf(this.clone(),v(9.35,FLOOR,3.75),2.60);
  for p in [v(3.65,FLOOR,-7.82),v(4.80,FLOOR,-7.82),v(7.30,FLOOR,-3.10),v(2.35,FLOOR,4.70),v(6.8,FLOOR,4.66)]{Self::crate_(this.clone(),p,v(0.78,0.66,0.75),true);Self::crate_(this.clone(),p+v(0.10,0.66,-0.02),v(0.62,0.46,0.64),false);}
  let b=v(7.85,FLOOR,-0.52);
  piece(&mut art,b+v(0.,0.90,0.),v(0.95,1.72,0.95),c(0.46,0.53,0.53),"cylinder",Vector3::ZERO);
  piece(&mut art,b+v(0.,1.76,0.),v(0.95,0.20,0.95),c(0.34,0.41,0.41),"sphere",Vector3::ZERO);
  piece(&mut art,b+v(0.,0.12,0.),v(1.02,0.22,1.02),DARK,"cylinder",Vector3::ZERO);
  for yy in [0.45,1.46]{piece(&mut art,b+v(0.,yy,0.),v(1.00,0.06,1.00),STEEL,"cylinder",Vector3::ZERO);}
  piece(&mut art,b+v(0.,1.91,0.),v(0.14,0.42,0.14),STEEL,"cylinder",Vector3::ZERO);piece(&mut art,b+v(-0.62,2.10,0.),v(1.25,0.13,0.13),STEEL,"cylinder",v(0.,0.,PI/2.));
  piece(&mut art,b+v(0.,1.25,0.49),v(0.24,0.055,0.24),DARK,"cylinder",v(PI/2.,0.,0.));piece(&mut art,b+v(0.,1.25,0.54),v(0.19,0.025,0.19),c(0.81,0.79,0.70),"cylinder",v(PI/2.,0.,0.));piece(&mut art,b+v(0.02,1.27,0.56),v(0.011,0.07,0.009),DARK,"box",v(0.,0.,-0.82));Self::prop(this.clone(),b+v(0.,0.91,0.),v(1.05,1.82,1.05),true,false);
  let table=v(4.55,FLOOR,3.85);box_art(&mut art,table+v(0.,0.92,0.),v(2.,0.13,0.90),WOOD);Self::prop(this.clone(),table+v(0.,0.92,0.),v(2.,0.13,0.90),false,true);
  for x in [-0.86,0.86]{for z in [-0.34,0.34]{box_art(&mut art,table+v(x,0.43,z),v(0.10,0.86,0.10),STEEL);Self::prop(this.clone(),table+v(x,0.43,z),v(0.10,0.86,0.10),true,false);}}
  for x in [-0.82,0.1,0.64]{piece(&mut art,table+v(x,1.06,0.1),v(0.20,0.20,0.20),c(0.28,0.39,0.40),"cylinder",Vector3::ZERO);}
  this.bind_mut().hideouts.push(&dict!{"id":"mesa_sotano","point":table,"height":0.84_f64});
  Self::shelf(this.clone(),v(1.10,FLOOR,-3.65),1.92);Self::shelf(this.clone(),v(8.50,FLOOR,-3.),1.45);
  Self::crate_(this.clone(),v(2.50,FLOOR,-5.8),v(0.98,0.57,0.85),true);Self::crate_(this.clone(),v(2.55,FLOOR,-4.74),v(0.80,0.44,0.70),true);Self::crate_(this.clone(),v(4.90,FLOOR,-5.45),v(1.05,0.78,0.85),true);Self::crate_(this.clone(),v(5.02,FLOOR,-5.42)+v(0.,0.78,0.),v(0.72,0.52,0.72),false);
  for (p,d,h,col) in [(v(8.02,FLOOR,1.16),0.65,0.95,c(0.28,0.42,0.40)),(v(8.86,FLOOR,1.19),0.54,0.69,c(0.42,0.33,0.24)),(v(1.30,FLOOR,3.25),0.72,0.78,c(0.33,0.45,0.48)),(v(1.43,FLOOR,4.20),0.55,0.58,c(0.45,0.38,0.25))]{Self::barrel(this.clone(),p,d,h,col);}
  Self::crate_(this.clone(),v(7.75,FLOOR,2.50),v(0.92,0.53,0.77),true);Self::crate_(this.clone(),v(7.89,FLOOR,2.52)+v(0.,0.53,0.),v(0.64,0.47,0.58),false);
  let bench=v(3.25,FLOOR,0.1);box_art(&mut art,bench+v(0.,0.72,0.),v(1.50,0.11,0.62),WOOD);Self::prop(this.clone(),bench+v(0.,0.72,0.),v(1.50,0.11,0.62),false,true);
  for x in [-0.64,0.64]{for z in [-0.24,0.24]{box_art(&mut art,bench+v(x,0.34,z),v(0.085,0.68,0.085),STEEL);Self::prop(this.clone(),bench+v(x,0.34,z),v(0.085,0.68,0.085),true,false);}}
  this.bind_mut().overheads.push(&dict!{"rect":Rect2::from_components(bench.x-0.75,bench.z-0.31,1.50,0.62),"height":0.665_f64});this.bind_mut().hideouts.push(&dict!{"id":"banco_sotano","point":bench,"height":0.665_f64});
  for x in [-0.45,0.15,0.48]{piece(&mut art,bench+v(x,0.86,0.07),v(0.18,0.17,0.16),c(0.54,0.49,0.34),"cylinder",Vector3::ZERO);}
  let chest=v(4.55,FLOOR,5.0);Self::crate_(this.clone(),chest,v(0.95,0.45,0.56),true);
  for i in 0..3{box_art(&mut art,chest+v(0.,0.12+i as f32*0.11,-0.29),v(0.69,0.018,0.025),STEEL);box_art(&mut art,chest+v(0.,0.15+i as f32*0.11,-0.31),v(0.26,0.04,0.05),DARK);}
  for i in 0..12{let a=i as f32*TAU/12.;piece(&mut art,v(2.1+a.cos()*0.35,FLOOR+0.045,4.6+a.sin()*0.35),v(0.16,0.075,0.075),DARK,"cylinder",v(0.,a,PI/2.));}
  for i in 0..5{let q=v(4.95+(i%3) as f32*0.27,FLOOR+0.012,4.85+(i/3) as f32*0.22);piece(&mut art,q,v(0.26,0.012,0.18),c(0.66,0.64,0.53),"box",v(0.,i as f32*0.37,0.));}
  for i in 0..4{let tool=v(4.1+i as f32*0.35,FLOOR+1.58,5.20);piece(&mut art,tool,v(0.06,0.62,0.06),WOOD,"cylinder",v(0.,0.,0.1*(i-2) as f32));box_art(&mut art,tool+v(0.,0.31,0.),v(0.24,0.12,0.075),STEEL);}
  for yy in [2.05,2.36]{piece(&mut art,v(0.30,FLOOR+yy,center.y),v(0.10,room.size.y,0.10),STEEL,"cylinder",v(PI/2.,0.,0.));for z in [-6.6,-2.0,2.5]{piece(&mut art,v(0.30,FLOOR+yy,z),v(0.18,0.09,0.18),DARK,"cylinder",v(PI/2.,0.,0.));}}
  art.call("finish",&[]);if let Some(mut shadows)=this.find_child_ex("FurnitureContactShadows").recursive(true).owned(false).done(){shadows.queue_free();}
  let cut=room.intersect(ap).expect("stair opening inside room");let ce=cut.end();
  for r in [Rect2::new(room.position,Vector2::new(cut.position.x-room.position.x,room.size.y)),Rect2::from_components(ce.x,room.position.y,end.x-ce.x,room.size.y),Rect2::from_components(cut.position.x,room.position.y,cut.size.x,cut.position.y-room.position.y),Rect2::from_components(cut.position.x,ce.y,cut.size.x,end.y-ce.y)]{if r.size.x>0.01&&r.size.y>0.01{let center=r.center();Self::mesh(this.clone(),v(center.x,-0.59,center.y),v(r.size.x,0.035,r.size.y),WALL,"wall_plaster".into(),Vector3::ZERO);}}
  for child in this.find_children_ex("*").type_("VisualInstance3D").recursive(true).owned(false).done().iter_shared(){if let Ok(mut child)=child.try_cast::<VisualInstance3D>(){child.set_layer_mask(2);}}
  let mut batches=RKStaticBatches::new_alloc();batches.call("build",&[this.to_variant(),VarArray::new().to_variant()]);
 }
 #[func(gd_self)] fn shelf(mut this:Gd<Self>,base:Vector3,length:f64){
  let length=length as f32;let mut art=get!(this,art).unwrap();
  for yy in [0.62,1.35,2.00]{
   box_art(&mut art,base+v(0.,yy,0.),v(0.82,0.10,length),WOOD);Self::prop(this.clone(),base+v(0.,yy,0.),v(0.82,0.10,length),false,false);
   if yy==0.62{this.bind_mut().overheads.push(&dict!{"rect":Rect2::from_components(base.x-0.41,base.z-length*0.5,0.82,length),"height":0.57_f64});}
   for j in 0..3{let z=length*0.32*(j-1) as f32;if j==1{
    let h=if yy<1.{0.25}else{0.32};let col=if yy<1.{c(0.44,0.51,0.43)}else{c(0.32,0.39,0.44)};
    piece(&mut art,base+v(-0.04,yy+0.05+h*0.5,z),v(0.33,h,0.33),col,"cylinder",Vector3::ZERO);
    piece(&mut art,base+v(-0.04,yy+0.06+h,z),v(0.36,0.045,0.36),STEEL,"cylinder",Vector3::ZERO);
    box_art(&mut art,base+v(0.132,yy+0.13,z),v(0.012,0.10,0.17),c(0.80,0.76,0.64));
   }else{let width=0.49_f32.min(length*0.26);let height=0.27+j as f32*0.035;let q=base+v(0.015*(j-1) as f32,yy+0.05+height*0.5,z);
    piece(&mut art,q,v(0.48,height,width),if j==0{c(0.47,0.39,0.27)}else{c(0.55,0.48,0.35)},"box",v(0.,0.08*(j-1) as f32,0.));box_art(&mut art,q+v(0.,height*0.5+0.008,0.),v(0.105,0.018,width*0.98),c(0.72,0.64,0.44));box_art(&mut art,q+v(0.247,0.04,0.),v(0.013,0.10,width*0.52),c(0.80,0.76,0.64));
   }}
  }
  for x in [-0.38,0.38]{for z in [-length*0.46,length*0.46]{box_art(&mut art,base+v(x,1.05,z),v(0.085,2.1,0.085),STEEL);Self::prop(this.clone(),base+v(x,1.05,z),v(0.085,2.1,0.085),true,false);}}
  let mut a=this.bind_mut();let name=format!("estante_{}",a.hideouts.len());a.hideouts.push(&dict!{"id":name,"point":base+v(0.08,0.,0.),"height":0.57_f64});
 }
 #[func(gd_self)] fn barrel(this:Gd<Self>,base:Vector3,d:f64,h:f64,color:Color){
  let (d,h)=(d as f32,h as f32);let mut art=get!(this,art).unwrap();let p=base+v(0.,h*0.5,0.);piece(&mut art,p,v(d,h,d),color,"cylinder",Vector3::ZERO);
  for yy in [0.09,h*0.40,h*0.78,h-0.05]{piece(&mut art,base+v(0.,yy,0.),v(d*1.035,0.055,d*1.035),STEEL,"cylinder",Vector3::ZERO);}
  piece(&mut art,base+v(0.,h+0.016,0.),v(d*0.87,0.035,d*0.87),DARK,"cylinder",Vector3::ZERO);piece(&mut art,base+v(d*0.14,h+0.04,0.),v(0.13,0.045,0.13),STEEL,"cylinder",Vector3::ZERO);Self::prop(this,p,v(d,h,d),true,true);
 }
 // GDScript never calls crate() externally; the Rust helper keeps the same
 // authored dimensions and physical prop registration.
 #[func(gd_self,rename=crate)] fn crate_(this:Gd<Self>,base:Vector3,dims:Vector3,#[opt(default=true)] blocking:bool){
  let mut art=get!(this,art).unwrap();let p=base+v(0.,dims.y*0.5,0.);box_art(&mut art,p,dims,WOOD);for x in [-dims.x*0.42,dims.x*0.42]{for z in [-dims.z*0.51,dims.z*0.51]{box_art(&mut art,p+v(x,0.,z),v(0.08,dims.y+0.04,0.04),c(0.31,0.22,0.12));}}
  for z in [-dims.z*0.51,dims.z*0.51]{box_art(&mut art,p+v(0.,dims.y*0.37,z),v(dims.x+0.035,0.06,0.04),c(0.31,0.22,0.12));box_art(&mut art,p+v(0.,-dims.y*0.36,z),v(dims.x+0.035,0.06,0.04),c(0.31,0.22,0.12));}
  box_art(&mut art,p+v(0.,0.05,dims.z*0.52),v(0.22,0.09,0.018),c(0.84,0.79,0.65));Self::prop(this,p,dims,blocking,true);
 }
 #[func] fn clear_at(&self,p:Vector3,#[opt(default=0.42)] radius:f64,#[opt(default=true)] exclude_stair:bool,#[opt(default=0.0)] body_height:f64)->bool{
  let xy=Vector2::new(p.x,p.z);if !room().grow(-radius as f32-0.19).contains_point(xy){return false;}if exclude_stair&&self.is_stair(p,radius)&&!self.lower_rat_landing(p,radius){return false;}
  if self.obstacle_index.clone().bind_mut().blocks_rect(self.obstacles.to_variant().to::<godot::builtin::AnyArray>(),xy,radius,"".into()){return false;}
  !self.overhead_index.clone().bind_mut().blocks_overhead(self.overheads.to_variant().to::<godot::builtin::AnyArray>(),xy,radius,body_height)
 }
 #[func] fn spawn_point(&mut self,size:f64,away:Vector3)->Vector3{
  let radius=0.36*size;let r=room();let end=r.end();for _ in 0..160{let p=v(self.rng.randf_range(r.position.x+0.55,end.x-0.55),FLOOR,self.rng.randf_range(r.position.y+0.55,end.y-0.55));if self.clear_at(p,radius,true,0.455*size)&&!self.is_stair(p,radius)&&p.distance_to(away)>2.2{return p;}}v(4.8,FLOOR,-0.25)
 }
 #[func] fn segment_clear(&self,a:Vector3,b:Vector3,size:f64)->bool{
  let count=((a.distance_to(b) as f64/0.24).ceil() as i64).max(1);(0..=count).all(|i|self.clear_at(a.lerp(b,i as f32/count as f32),size*0.35,true,0.455*size))
 }
 #[func] fn nav_point(&self,id:Vector2i)->Vector3{v((id.x as f64*CELL) as f32,FLOOR,(id.y as f64*CELL) as f32)}
 #[func] fn grid_for(&mut self,size:f64)->Gd<RKRustNavGrid>{
  let key=(size*100.).round() as i64;if let Some(g)=self.nav_grids.get(key){return g.to::<Gd<RKRustNavGrid>>();}
  let mut grid=RKRustNavGrid::new_gd();{let mut g=grid.bind_mut();let r=region();g.configure(r);for y in r.position.y..r.end().y{for x in r.position.x..r.end().x{let id=Vector2i::new(x,y);g.set_point_solid(id,!self.clear_at(self.nav_point(id),size*0.35,true,size*0.455));}}}
  self.nav_grids.set(key,&grid);grid
 }
 #[func] fn nearest(&self,grid:Gd<RKRustNavGrid>,p:Vector3,size:f64)->Variant{
  let base=Vector2i::new((p.x as f64/CELL).round() as i32,(p.z as f64/CELL).round() as i32);let mut winner=Variant::nil();let mut best=f32::INFINITY;let g=grid.bind();
  for y in -2..=2{for x in -2..=2{let cell=base+Vector2i::new(x,y);if !region().contains_point(cell)||g.is_point_solid(cell){continue;}let at=self.nav_point(cell);let d=p.distance_squared_to(at);if d<best&&self.segment_clear(p,at,size){best=d;winner=cell.to_variant();}}}winner
 }
 #[func] fn route(&mut self,mut from:Vector3,mut to:Vector3,size:f64)->Array<Vector3>{
  let mut path=Array::new();from.y=FLOOR;to.y=FLOOR;if self.segment_clear(from,to,size){path.push(to);return path;}
  let grid=self.grid_for(size);let first=self.nearest(grid.clone(),from,size);let last=self.nearest(grid.clone(),to,size);if first.is_nil()||last.is_nil(){return path;}
  for cell in grid.bind().get_id_path(first.to::<Vector2i>(),last.to::<Vector2i>()).iter_shared(){let p=self.nav_point(cell);if p.distance_to(from)>0.12{path.push(p);}}
  if path.back().is_some_and(|b|self.segment_clear(b,to,size)){path.push(to);}path
 }
 #[func] fn choose_refuge(&mut self,from:Vector3,player:Vector3,size:f64)->VarDictionary{
  let mut candidates=Vec::new();for info in self.hideouts.iter_shared(){let p=info.get_or_nil("point").to::<Vector3>();if n(info.get_or_nil("height"))<0.455*size||p.distance_to(from)>8.||p.distance_to(player)<1.20||!self.clear_at(p,size*0.35,true,0.455*size){continue;}candidates.push((p.distance_to(from)-p.distance_to(player)*0.15,info));}
  candidates.sort_by(|a,b|a.0.total_cmp(&b.0));for (_,info) in candidates.into_iter().take(3){let p=info.get_or_nil("point").to::<Vector3>();let path=self.route(from,p,size);if !path.is_empty(){return dict!{"id":info.get_or_nil("id"),"point":p,"passage":false,"path":path};}}VarDictionary::new()
 }
}
