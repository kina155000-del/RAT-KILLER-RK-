//! Native authored house geometry, room lighting, interaction and lobby rendering.
use godot::prelude::*;
use godot::classes::{Node3D,Object,Node,Engine,SceneTree,RandomNumberGenerator,DirectionalLight3D,WorldEnvironment,Button,StaticBody3D,CollisionShape3D,BoxShape3D,ConvexPolygonShape3D,MeshInstance3D,StandardMaterial3D,ArrayMesh,SurfaceTool,PhysicsRayQueryParameters3D,PhysicsShapeQueryParameters3D};
use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use godot::classes::base_material_3d::{CullMode,Transparency};
use godot::classes::mesh::PrimitiveType;
use crate::{scene_helpers::{RKDoor,RKSpatialRectIndex},basement_native::RKBasement,rat_navigation_native::RKRatNavigation,render_batches::{RKStaticBatches,RKDistantRatBatches},player_scene::RKPlayer,visuals_native::RKVisuals,house_materials_native::RKHouseMaterials,curtain::RKCurtain};
use godot::builtin::AnyArray;
const WALL_THICKNESS:f32=0.40;
const HALF_WIDTH:f32=10.4;
const FRONT_Z:f32=6.;
const REAR_Z:f32=-8.8;
const SWITCH_REACH:f64=2.15;
const CURTAIN_REACH:f64=2.85;
const LAMP_ON:Color=Color::from_rgb(1.,0.86,0.59);
const LAMP_OFF:Color=Color::from_rgb(0.25,0.26,0.25);
fn v(x:f32,y:f32,z:f32)->Vector3{Vector3::new(x,y,z)}
fn c(r:f32,g:f32,b:f32)->Color{Color::from_rgb(r,g,b)}
fn n(v:Variant)->f64{v.try_to::<f64>().or_else(|_|v.try_to::<i64>().map(|i|i as f64)).unwrap_or(0.)}
fn b(v:Variant)->bool{v.try_to::<bool>().unwrap_or(false)}
fn s(v:Variant)->String{v.try_to::<GString>().unwrap_or_default().to_string()}
fn profile()->Option<Gd<Node>>{Engine::singleton().get_main_loop().and_then(|t|t.try_cast::<SceneTree>().ok()).and_then(|t|t.get_root()).and_then(|r|r.get_node_or_null("Profile"))}
fn optimized()->bool{profile().is_none_or(|p|b(p.get("performance_mode")))}
macro_rules! get{($t:ident,$f:ident)=>{{let a=$t.bind();a.$f.clone()}}}
macro_rules! put{($t:ident,$f:ident,$val:expr)=>{{let x=$val;$t.bind_mut().$f=x;}}}
macro_rules! d{($($k:literal:$v:expr),*$(,)?)=>{{let mut d=VarDictionary::new();$(d.set($k,&($v).to_variant());)*d}}}
#[derive(GodotClass)]
#[class(base=Node3D,init)]
pub struct RKHouse{
 #[var] blocked:Array<Rect2>,
 #[var] rat_obstacles:Array<VarDictionary>,
 #[var] #[init(val=RKSpatialRectIndex::new_gd())] rat_obstacle_index:Gd<RKSpatialRectIndex>,
 #[var] #[init(val=RKSpatialRectIndex::new_gd())] blocked_index:Gd<RKSpatialRectIndex>,
 #[var] rat_passages:Array<VarDictionary>,
 #[var] rat_hideouts:Array<VarDictionary>,
 #[var] upper_perches:Array<VarDictionary>,
 #[var] furniture_geometry:VarArray,
 #[var] picture_records:Array<VarDictionary>,
 #[var] windows:Array<VarDictionary>,
 #[var] curtains:VarDictionary,
 #[var] rat_navigation:Option<Gd<RKRatNavigation>>,
 #[var] basement:Option<Gd<RKBasement>>,
 #[var] basement_blend:f64,
 #[var] #[init(val=RandomNumberGenerator::new_gd())] rng:Gd<RandomNumberGenerator>,
 #[var] lighting:Option<Gd<DirectionalLight3D>>,
 #[var] environment_node:Option<Gd<WorldEnvironment>>,
 #[var] room_lights:VarDictionary,
 #[var] switches:VarDictionary,
 #[var] doors:VarDictionary,
 #[var] navigation_doors:Array<Gd<RKDoor>>,
 #[var] door_footprints:Array<Rect2>,
 #[var] #[init(val=RKSpatialRectIndex::new_gd())] door_index:Gd<RKSpatialRectIndex>,
 #[var] light_prompt:Option<Gd<Button>>,
 #[var] current_switch:GString,
 #[var] #[init(val=Callable::invalid())] interaction_guard:Callable,
 #[var] pending_light_toggle:bool,
 #[var] resident:Option<Gd<RKPlayer>>,
 #[var] indoor_blend:f64,
 #[var] is_lobby:bool,
 #[var] #[init(val=1)] render_quality:i64,
 #[var] active_shadow_room:GString,
 #[var] shadow_policy:GString,
 #[var] original_shadow_lights:VarDictionary,
 #[var] architecture_batches:Option<Gd<RKStaticBatches>>,
 #[var] rat_batches:Option<Gd<RKDistantRatBatches>>,
 // Native lightweight lobby mode replaces the original GDScript subclass.
 lightweight:bool,
}
#[godot_api]
impl RKHouse{
 #[func] fn wall_thickness()->f64{0.40}
 #[func] fn half_width()->f64{10.4}
 #[func] fn front_z()->f64{6.0}
 #[func] fn rear_z()->f64{-8.8}
 #[func] fn curtain_reach()->f64{CURTAIN_REACH}
 #[func] fn switch_reach()->f64{SWITCH_REACH}
 #[func(gd_self)] fn add_door(mut this:Gd<Self>,id:GString,title:GString,center:Vector3,width:f64,yaw:f64,swing:f64,opened:bool,trim:Color){
  let (w,angle)=(width as f32,yaw as f32);let basis=Basis::from_axis_angle(Vector3::UP,angle);let rot=v(0.,angle,0.);
  for side in [-1.,1.]{Self::box_(this.clone(),center+basis*v(side*(w/2.+0.035),1.22,0.),v(0.10,2.44,0.48),trim,false,false,rot);}
  Self::box_(this.clone(),center+v(0.,2.50,0.),v(w+0.17,0.16,0.48),trim,false,false,rot);
  Self::box_(this.clone(),center+v(0.,2.81,0.),v(w,0.46,WALL_THICKNESS),c(0.62,0.65,0.60),true,false,rot);
  let mut door=RKDoor::new_alloc();this.add_child(&door);door.call("setup",&[id.to_variant(),title.to_variant(),center.to_variant(),width.to_variant(),yaw.to_variant(),swing.to_variant(),opened.to_variant()]);
  let reach=(n(door.get("leaf_width"))+0.12*0.5+0.6) as f32;let h=Vector2::new(center.x,center.z);
  let mut a=this.bind_mut();a.doors.set(&id,&door);a.navigation_doors.push(&door);a.door_footprints.push(Rect2::new(h-Vector2::ONE*reach,Vector2::ONE*reach*2.));
 }
 #[func(gd_self)] fn floor_section(this:Gd<Self>,p:Vector3,size:Vector3,col:Color,collision:bool,#[opt(default="")] key:GString){
  let f=Rect2::from_components(p.x-size.x*0.5,p.z-size.z*0.5,size.x,size.z);let ap=Rect2::from_components(5.,-7.72,4.58,1.54);
  if get!(this,is_lobby)||!f.intersects(ap){let mut m=Self::box_(this,p,size,col,collision,false,Vector3::ZERO);if !key.is_empty(){m.set_material_override(&RKHouseMaterials::surface(key,0.65,Color::WHITE));}return;}
  let cut=f.intersect(ap).unwrap();let end=f.end();let ce=cut.end();
  for rect in [Rect2::new(f.position,Vector2::new(cut.position.x-f.position.x,f.size.y)),Rect2::from_components(ce.x,f.position.y,end.x-ce.x,f.size.y),Rect2::from_components(cut.position.x,f.position.y,cut.size.x,cut.position.y-f.position.y),Rect2::from_components(cut.position.x,ce.y,cut.size.x,end.y-ce.y)]{
   if rect.size.x<=0.001||rect.size.y<=0.001{continue;}let at=rect.center();let mut m=Self::box_(this.clone(),v(at.x,p.y,at.y),v(rect.size.x,size.y,rect.size.y),col,collision,false,Vector3::ZERO);
   if !key.is_empty(){m.set_material_override(&RKHouseMaterials::surface(key.clone(),0.65,Color::WHITE));}
   else if !collision&&(p.y-0.015).abs()<0.02{let key=if p.x<0.{"oak_floor"}else if p.z> -5.6{"tile_floor"}else{"concrete_floor"};m.set_material_override(&RKHouseMaterials::surface(key.into(),0.65,Color::WHITE));}
  }
 }
 #[func(gd_self)] fn ground_support(this:Gd<Self>,point:Vector3,reference_y:f64,#[opt(default=Vector3::INF)] reference_point:Vector3)->Vector3{
  let (mut high,mut low)=(reference_y+0.62,reference_y-1.2);
  if let Some(mut base)=get!(this,basement).filter(|b|b.is_instance_valid()){if reference_point.is_finite()&&b(base.call("on_stair_surface",&[reference_point.to_variant()]))&&b(base.call("is_stair",&[point.to_variant()])){let surface=n(base.call("stair_surface",&[(point.x as f64).to_variant()]));if (surface-reference_y).abs()<=1.25{high=surface+0.20;low=surface-0.20;}}}
  let q=PhysicsRayQueryParameters3D::create_ex(v(point.x,high as f32,point.z),v(point.x,low as f32,point.z)).collision_mask(1).done().unwrap();
  let hit=this.get_world_3d().unwrap().get_direct_space_state().unwrap().intersect_ray(&q);if hit.is_empty()||hit.get_or_nil("normal").to::<Vector3>().y<0.55{return Vector3::INF;}
  hit.get_or_nil("position").to::<Vector3>()+Vector3::UP*0.045
 }
 #[func(gd_self)] fn clear_floor_item(this:Gd<Self>,point:Vector3,radius:f64,#[opt(default=false)] allow_curb:bool)->bool{
  if !point.is_finite(){return false;}
  if let Some(mut base)=get!(this,basement).filter(|b|b.is_instance_valid()){let stair=b(base.call("is_stair",&[point.to_variant(),radius.to_variant()]));if stair||point.y< -1.60{
   let room=Rect2::from_components(0.10,-8.55,10.05,13.95);if point.y< -1.60&&!room.grow(-radius as f32-0.15).contains_point(Vector2::new(point.x,point.z)){return false;}
   if point.y< -1.60&&!stair&&(point.y+3.25).abs()>0.16{return false;}
   let mut shape=BoxShape3D::new_gd();shape.set_size(v((radius*2.) as f32,0.26,(radius*2.) as f32));let mut q=PhysicsShapeQueryParameters3D::new_gd();q.set_shape(&shape);let mut clearance=0.25;
   if b(base.call("on_stair_surface",&[point.to_variant()])){clearance+=(radius*3.25/(9.0-5.05)-0.09).max(0.);}
   q.set_transform(Transform3D::new(Basis::IDENTITY,point+Vector3::UP*clearance as f32));q.set_collision_mask(1);return this.get_world_3d().unwrap().get_direct_space_state().unwrap().intersect_shape_ex(&q).max_results(1).done().is_empty();
  }}
  Self::clear_at(this,point,radius)||(allow_curb&&point.x.abs()<5.&&point.z>=12.5&&point.z<18.)
 }
 #[func(gd_self,rename="box")] fn box_(this:Gd<Self>,p:Vector3,size:Vector3,col:Color,collision:bool,#[opt(default=true)] obstacle:bool,#[opt(default=Vector3::ZERO)] rotation:Vector3)->Gd<MeshInstance3D>{
  let mut m=RKVisuals::shape(this.clone().upcast(),"box".into(),p,size,col,rotation,0.);
  let mat=if size.y<0.08&&size.x>5.&&size.z>2.&&(p.y-0.015).abs()<0.02{
   if p.x<0.{Some(RKHouseMaterials::surface("oak_floor".into(),0.45,if p.z>0.{c(1.,0.98,0.94)}else{c(0.88,0.87,0.83)}))}
   else if p.z> -5.6{Some(RKHouseMaterials::surface("tile_floor".into(),0.45,if p.z>0.{c(1.,1.,0.99)}else{c(0.87,0.92,0.91)}))}
   else{Some(RKHouseMaterials::surface("concrete_floor".into(),0.65,Color::WHITE))}
  }else if p.y<0.&&size.x>20.&&size.z>20.&&col==c(0.25,0.36,0.26){Some(RKHouseMaterials::surface("garden_grass".into(),0.65,Color::WHITE))}
  else if (p.y-3.76).abs()<0.04&&size.x>10.&&size.z>14.{Some(RKHouseMaterials::surface("roof_slate".into(),0.55,Color::WHITE))}
  else if col==c(0.66,0.67,0.61)||col==c(0.62,0.65,0.60){let wash=if col==c(0.66,0.67,0.61){c(0.87,0.90,0.90)}else if p.x< -0.20&&p.z< -0.2{c(0.94,0.88,0.81)}else if p.x>0.20&&p.z< -0.2{c(0.86,0.91,0.90)}else{c(0.94,0.93,0.89)};Some(RKHouseMaterials::surface("wall_plaster".into(),0.80,wash))}
  else if p.y>3.1&&size.x>15.&&size.z>13.{Some(RKHouseMaterials::surface("wall_plaster".into(),0.65,c(1.,0.98,0.95)))}else{None};
  if let Some(mat)=mat{m.set_material_override(&mat);}if collision{Self::collider(this,p,size,obstacle,rotation);}m
 }
 #[func(gd_self)] fn collider(mut this:Gd<Self>,p:Vector3,size:Vector3,#[opt(default=true)] obstacle:bool,#[opt(default=Vector3::ZERO)] rotation:Vector3){
  if get!(this,lightweight){return;}
  let mut body=StaticBody3D::new_alloc();body.set_position(p);body.set_rotation(rotation);body.set_collision_layer(1);body.set_collision_mask(0);
  let mut col=CollisionShape3D::new_alloc();let mut sh=BoxShape3D::new_gd();sh.set_size(size);col.set_shape(&sh);body.add_child(&col);this.add_child(&body);
  if obstacle{let rect=Rect2::from_components(p.x-size.x*0.5,p.z-size.z*0.5,size.x,size.z);let mut a=this.bind_mut();a.blocked.push(rect);a.rat_obstacles.push(&d!{"rect":rect,"bottom":(p.y-size.y*0.5) as f64,"top":(p.y+size.y*0.5) as f64});}
 }
 #[func(gd_self)] fn roof_gable(mut this:Gd<Self>,z:f64,_color:Color){
  let z=z as f32;let mut mesh=ArrayMesh::new_gd();let mut arrays=VarArray::new();arrays.resize(13,&Variant::nil());let coords:PackedVector3Array=[v(-10.8,3.12,z),v(10.8,3.12,z),v(0.,4.59,z)].into_iter().collect();arrays.set(0,&coords.to_variant());
  let norms:PackedVector3Array=[v(0.,0.,z.signum());3].into_iter().collect();arrays.set(1,&norms.to_variant());let indices:PackedInt32Array=[0,2,1,0,1,2].into_iter().collect();arrays.set(12,&indices.to_variant());mesh.add_surface_from_arrays(PrimitiveType::TRIANGLES,&arrays);
  let mut visual=MeshInstance3D::new_alloc();visual.set_mesh(&mesh);visual.set_material_override(&RKHouseMaterials::surface("wall_plaster".into(),0.8,c(0.96,0.96,0.93)));visual.set_cast_shadows_setting(ShadowCastingSetting::OFF);this.add_child(&visual);
 }
 #[func(gd_self)] fn window_wall_x(this:Gd<Self>,a:f64,b:f64,z:f64,mid:f64,width:f64,bottom:f64,height:f64,color:Color,id:GString,outward:f64){
  Self::wall_x(this.clone(),a,mid-width*0.5,z,color);Self::wall_x(this.clone(),mid+width*0.5,b,z,color);let (z,mid,width,bottom,height)=(z as f32,mid as f32,width as f32,bottom as f32,height as f32);
  Self::box_(this.clone(),v(mid,bottom*0.5,z),v(width,bottom,WALL_THICKNESS),color,true,true,Vector3::ZERO);let top=bottom+height;
  Self::box_(this.clone(),v(mid,(top+3.04)*0.5,z),v(width,3.04-top,WALL_THICKNESS),color,true,true,Vector3::ZERO);Self::build_window(this,v(mid,bottom,z),width as f64,height as f64,false,id,outward);
 }
 #[func(gd_self)] fn window_wall_z(this:Gd<Self>,a:f64,b:f64,x:f64,mid:f64,width:f64,bottom:f64,height:f64,color:Color,id:GString,outward:f64){
  Self::wall_z(this.clone(),a,mid-width*0.5,x,color);Self::wall_z(this.clone(),mid+width*0.5,b,x,color);let (x,mid,width,bottom,height)=(x as f32,mid as f32,width as f32,bottom as f32,height as f32);
  Self::box_(this.clone(),v(x,bottom*0.5,mid),v(WALL_THICKNESS,bottom,width),color,true,true,Vector3::ZERO);let top=bottom+height;
  Self::box_(this.clone(),v(x,(top+3.04)*0.5,mid),v(WALL_THICKNESS,3.04-top,width),color,true,true,Vector3::ZERO);Self::build_window(this,v(x,bottom,mid),width as f64,height as f64,true,id,outward);
 }
 #[func(gd_self)] fn _window_box(this:Gd<Self>,origin:Vector3,u:f64,y:f64,depth_pos:f64,width:f64,height:f64,depth:f64,side_axis:bool,col:Color,#[opt(default=false)] solid:bool)->Gd<MeshInstance3D>{
  let (u,y,z,w,h,d)=(u as f32,y as f32,depth_pos as f32,width as f32,height as f32,depth as f32);
  Self::box_(this,origin+if side_axis{v(z,y,u)}else{v(u,y,z)},if side_axis{v(d,h,w)}else{v(w,h,d)},col,solid,true,Vector3::ZERO)
 }
 #[func(gd_self)] fn build_window(mut this:Gd<Self>,origin:Vector3,width:f64,height:f64,axis:bool,id:GString,outward:f64){
  let outer=c(0.42,0.36,0.28);let frame=c(0.78,0.76,0.67);
  macro_rules! w{($u:expr,$y:expr,$z:expr,$width:expr,$height:expr,$depth:expr,$col:expr)=>{Self::_window_box(this.clone(),origin,$u,$y,$z,$width,$height,$depth,axis,$col,false)}}
  for u in [-width*0.5+0.037,width*0.5-0.037]{w!(u,height*0.5,0.,0.074,height,0.44,outer);}
  for y in [0.045,height-0.045]{w!(0.,y,0.,width,0.09,0.44,outer);}
  for face in [-1.,1.]{for u in [-width*0.5+0.10,width*0.5-0.10]{w!(u,height*0.5,face*0.19,0.08,height-0.08,0.07,frame);}for y in [0.08,height-0.08]{w!(0.,y,face*0.19,width-0.12,0.075,0.07,frame);}w!(0.,-0.025,face*0.22,width+0.22,0.09,0.24,frame);}
  w!(0.,height*0.5,0.,0.055,height-0.19,0.11,frame);w!(0.,height*0.50,0.,width-0.14,0.055,0.11,frame);
  let mut glass=Self::_window_box(this.clone(),origin,0.,height*0.5,0.,width,height,0.07,axis,c(0.43,0.61,0.72),true);glass.set_name(&format!("WindowGlass_{id}"));
  let mut mat=StandardMaterial3D::new_gd();mat.set_transparency(Transparency::ALPHA);mat.set_albedo(Color::from_rgba(0.50,0.68,0.79,0.17));mat.set_roughness(0.22);glass.set_material_override(&mat);glass.set_cast_shadows_setting(ShadowCastingSetting::OFF);
  let normal=if axis{v(outward as f32,0.,0.)}else{v(0.,0.,outward as f32)};this.bind_mut().windows.push(&d!{"id":id.clone(),"center":origin+Vector3::UP*(height*0.5) as f32,"origin":origin,"normal":normal,"glass":glass,"width":width,"height":height});
  let mut curtain=RKCurtain::new_alloc();this.add_child(&curtain);curtain.call("setup",&[id.to_variant(),origin.to_variant(),width.to_variant(),height.to_variant(),normal.to_variant(),get!(this,render_quality).to_variant()]);this.bind_mut().curtains.set(&id,&curtain);
 }
 #[func(gd_self)] fn wall_x(this:Gd<Self>,a:f64,b:f64,z:f64,col:Color){let(a,b,z)=(a as f32,b as f32,z as f32);Self::box_(this.clone(),v((a+b)/2.,1.52,z),v(b-a,3.04,WALL_THICKNESS),col,true,true,Vector3::ZERO);for side in [-1.,1.]{Self::box_(this.clone(),v((a+b)*0.5,0.075,z+side*(WALL_THICKNESS*0.5+0.018)),v(b-a,0.13,0.045),c(0.34,0.24,0.16),false,false,Vector3::ZERO);}}
 #[func(gd_self)] fn wall_z(this:Gd<Self>,a:f64,b:f64,x:f64,col:Color){let(a,b,x)=(a as f32,b as f32,x as f32);Self::box_(this.clone(),v(x,1.52,(a+b)/2.),v(WALL_THICKNESS,3.04,b-a),col,true,true,Vector3::ZERO);for side in [-1.,1.]{Self::box_(this.clone(),v(x+side*(WALL_THICKNESS*0.5+0.018),0.075,(a+b)*0.5),v(0.045,0.13,b-a),c(0.34,0.24,0.16),false,false,Vector3::ZERO);}}
 #[func(gd_self)] fn wall_x_hole(mut this:Gd<Self>,a:f64,b:f64,z:f64,mid:f64,w:f64,h:f64,col:Color,id:GString){
  Self::wall_x(this.clone(),a,mid-w*0.5,z,col);Self::wall_x(this.clone(),mid+w*0.5,b,z,col);let p=v(mid as f32,0.,z as f32);Self::box_(this.clone(),p+Vector3::UP*((h+3.04)*0.5) as f32,v(w as f32,(3.04-h) as f32,WALL_THICKNESS),col,true,true,Vector3::ZERO);
  this.bind_mut().rat_passages.push(&d!{"id":id,"center":p,"a":p+Vector3::FORWARD*0.85,"b":p+Vector3::BACK*0.85,"width":w,"height":h});Self::rodent_hole_arch(this,p,w,h,false,col);
 }
 #[func(gd_self)] fn wall_z_hole(mut this:Gd<Self>,a:f64,b:f64,x:f64,mid:f64,w:f64,h:f64,col:Color,id:GString){
  Self::wall_z(this.clone(),a,mid-w*0.5,x,col);Self::wall_z(this.clone(),mid+w*0.5,b,x,col);let p=v(x as f32,0.,mid as f32);Self::box_(this.clone(),p+Vector3::UP*((h+3.04)*0.5) as f32,v(WALL_THICKNESS,(3.04-h) as f32,w as f32),col,true,true,Vector3::ZERO);
  this.bind_mut().rat_passages.push(&d!{"id":id,"center":p,"a":p+Vector3::LEFT*0.85,"b":p+Vector3::RIGHT*0.85,"width":w,"height":h});Self::rodent_hole_arch(this,p,w,h,true,col);
 }
 #[func(gd_self)] fn rodent_hole_arch(mut this:Gd<Self>,p:Vector3,w:f64,h:f64,along_z:bool,col:Color){
  let tangent=if along_z{Vector3::BACK}else{Vector3::RIGHT};let normal=if along_z{Vector3::RIGHT}else{Vector3::BACK};let depth=WALL_THICKNESS*0.5;let shoulder=h*0.66;
  let mut body=StaticBody3D::new_alloc();body.set_name("RodentArchMasonry");body.set_collision_layer(1);body.set_collision_mask(0);this.add_child(&body);
  let mut masonry=SurfaceTool::new_gd();masonry.begin(PrimitiveType::TRIANGLES);let mut reveal=SurfaceTool::new_gd();reveal.begin(PrimitiveType::TRIANGLES);
  for i in 0..20{let x0=-w*0.5+w*i as f64/20.;let x1=-w*0.5+w*(i+1) as f64/20.;let y0=shoulder+(h-shoulder)*(1.-(2.*x0/w).powi(2)).max(0.).sqrt();let y1=shoulder+(h-shoulder)*(1.-(2.*x1/w).powi(2)).max(0.).sqrt();
   let l0=p+tangent*x0 as f32+Vector3::UP*y0 as f32;let l1=p+tangent*x1 as f32+Vector3::UP*y1 as f32;let t0=p+tangent*x0 as f32+Vector3::UP*(h+0.004) as f32;let t1=p+tangent*x1 as f32+Vector3::UP*(h+0.004) as f32;let mut hull=PackedVector3Array::new();
   for side in [-1.,1.]{let shift=normal*depth*side;let front=shift+normal*side*0.0015;arch_quad(&mut masonry,l0+front,l1+front,t1+front-Vector3::UP*0.004,t0+front-Vector3::UP*0.004,normal*side);for v in [l0,l1,t0,t1]{hull.push(v+shift);}}
   let mut shape=ConvexPolygonShape3D::new_gd();shape.set_points(&hull);let mut collision=CollisionShape3D::new_alloc();collision.set_shape(&shape);body.add_child(&collision);
   let center=p+tangent*((x0+x1)*0.5) as f32;let size=if along_z{Vector2::new(WALL_THICKNESS,(x1-x0) as f32)}else{Vector2::new((x1-x0) as f32,WALL_THICKNESS)};let rect=Rect2::new(Vector2::new(center.x,center.z)-size*0.5,size);this.bind_mut().rat_obstacles.push(&d!{"rect":rect,"bottom":y0.min(y1),"top":h});
   let under=(Vector3::UP*(-(x1-x0) as f32)+tangent*(y1-y0) as f32).normalized_or_zero();arch_quad(&mut reveal,l0-normal*depth,l1-normal*depth,l1+normal*depth,l0+normal*depth,under);
  }
  let wash=if col==c(0.66,0.67,0.61){c(0.87,0.90,0.90)}else if p.x< -0.20&&p.z< -0.2{c(0.94,0.88,0.81)}else if p.x>0.20&&p.z< -0.2{c(0.86,0.91,0.90)}else{c(0.94,0.93,0.89)};
  let mut mat=RKHouseMaterials::surface("wall_plaster".into(),0.8,wash).duplicate().unwrap().cast::<StandardMaterial3D>();mat.set_cull_mode(CullMode::DISABLED);masonry.set_material(&mat);
  let mut inner=StandardMaterial3D::new_gd();inner.set_albedo(c(0.22,0.19,0.16));inner.set_roughness(1.);inner.set_cull_mode(CullMode::DISABLED);reveal.set_material(&inner);
  for edge in [-1.,1.]{let foot=p+tangent*((w*0.5) as f32*edge-edge*0.0025);arch_quad(&mut reveal,foot-normal*depth,foot+normal*depth,foot+normal*depth+Vector3::UP*shoulder as f32,foot-normal*depth+Vector3::UP*shoulder as f32,-tangent*edge);}
  let mut model=MeshInstance3D::new_alloc();model.set_name("RodentArchReveal");let mesh=masonry.commit().unwrap();reveal.commit_ex().existing(&mesh).done();model.set_mesh(&mesh);this.add_child(&model);
 }
 #[func] fn arch_quad(&self,mut surface:Gd<SurfaceTool>,a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3){arch_quad(&mut surface,a,b,c,d,n);}
 #[func(gd_self)] fn rat_clear_at(this:Gd<Self>,p:Vector3,size:f64,#[opt(default=false)] predict:bool)->bool{
  if let Some(mut base)=get!(this,basement).filter(|b|b.is_instance_valid()){if p.y< -1.60{return b(base.call("clear_at",&[p.to_variant(),(0.35*size).to_variant(),true.to_variant(),(0.455*size).to_variant()]));}if b(base.call("is_stair",&[p.to_variant(),(0.35*size).to_variant()])){return false;}}
  if p.x.abs()>13.25||p.z.abs()>12.50{return false;}let radius=0.30*size;let height=0.455*size;let spot=Vector2::new(p.x,p.z);
  if b(get!(this,rat_obstacle_index).call("blocks_height",&[get!(this,rat_obstacles).to_variant(),spot.to_variant(),radius.to_variant(),height.to_variant()])){return false;}
  !door_blocked(&this,p,spot,radius,predict)
 }
 #[func(gd_self)] fn clear_at(this:Gd<Self>,p:Vector3,#[opt(default=0.42)] radius:f64)->bool{
  if let Some(mut base)=get!(this,basement).filter(|b|b.is_instance_valid()){if p.y< -1.60{return b(base.call("clear_at",&[p.to_variant(),radius.to_variant()]));}if b(base.call("is_stair",&[p.to_variant(),radius.to_variant()])){return false;}}
  if p.x.abs()>13.25||p.z.abs()>12.50{return false;}let spot=Vector2::new(p.x,p.z);
  if b(get!(this,blocked_index).call("blocks_rect",&[get!(this,blocked).to_variant(),spot.to_variant(),radius.to_variant()])){return false;}
  !door_blocked(&this,p,spot,radius,false)
 }
 #[func(gd_self)] fn spawn_point(this:Gd<Self>,away:Vector3,#[opt(default=0.5)] radius:f64,#[opt(default=false)] anywhere:bool)->Vector3{
  let mut rng=get!(this,rng);for _ in 0..120{let mut p=v(rng.randf_range(-9.9,9.9),0.,rng.randf_range(-8.3,5.5));if anywhere&&rng.randf()<0.25{p=v(rng.randf_range(-12.5,12.5),0.,rng.randf_range(-12.,12.));}if Self::clear_at(this.clone(),p,radius)&&p.distance_to(away)>3.{return p;}}v(1.5,0.,8.5)
 }

 #[func(gd_self)] fn build(mut this:Gd<Self>,lobby:bool,quality:i64){
  get!(this,rng).randomize();put!(this,is_lobby,lobby);put!(this,render_quality,quality);Self::environment(this.clone(),false,quality);
  let wall=c(0.66,0.67,0.61);let trim=c(0.31,0.37,0.34);let wood=c(0.40,0.29,0.20);let concrete=c(0.44,0.47,0.46);
  Self::floor_section(this.clone(),v(0.,-0.3,0.),v(30.,0.55,28.),c(0.25,0.36,0.26),true,"garden_grass".into());
  Self::floor_section(this.clone(),v(0.,-0.06,-1.4),v(20.8,0.12,14.8),concrete,true,"".into());Self::box_(this.clone(),v(0.,-0.02,9.8),v(3.2,0.10,7.6),c(0.53,0.53,0.48),false,false,Vector3::ZERO);
  let mut layout=crate::house_layout_native::RKHouseLayout::new_gd();layout.call("configure",&[this.to_variant()]);layout.call("floors",&[]);
  for x in [-13.8,13.8]{Self::box_(this.clone(),v(x,0.58,0.),v(0.18,1.2,26.5),wood,true,true,Vector3::ZERO);}Self::box_(this.clone(),v(0.,0.58,-13.1),v(27.8,1.2,0.18),wood,true,true,Vector3::ZERO);
  for side in [-1.,1.]{Self::box_(this.clone(),v(side*7.665,0.58,13.1),v(12.47,1.2,0.18),wood,!lobby,false,Vector3::ZERO);}
  if lobby{Self::collider(this.clone(),v(0.,0.58,13.1),v(27.8,1.2,0.18),true,Vector3::ZERO);}else{
   Self::collider(this.clone(),v(0.,-0.20,16.95),v(12.5,0.35,8.50),false,Vector3::ZERO);
   for side in [-1.,1.]{Self::collider(this.clone(),v(side*6.15,0.60,17.1),v(0.20,1.20,8.2),false,Vector3::ZERO);}
   Self::collider(this.clone(),v(0.,0.60,21.15),v(12.5,1.2,0.20),false,Vector3::ZERO);for side in [-1.,1.]{Self::collider(this.clone(),v(side*3.80,0.60,13.25),v(4.80,1.20,0.20),false,Vector3::ZERO);}
  }
  layout.call("shell",&[]);
  for x in [-HALF_WIDTH,HALF_WIDTH]{Self::box_(this.clone(),v(x,3.08,-1.4),v(0.40,0.2,15.1),trim,false,false,Vector3::ZERO);}for z in [REAR_Z,FRONT_Z]{Self::box_(this.clone(),v(0.,3.08,z),v(21.2,0.20,0.40),trim,false,false,Vector3::ZERO);}
  for side in [-1.,1.]{Self::box_(this.clone(),v(side*5.2,3.76,-1.4),v(11.9,0.20,15.5),c(0.24,0.30,0.32),false,false,v(0.,0.,-side*0.17)).set_cast_shadows_setting(ShadowCastingSetting::OFF);}for z in [REAR_Z-0.10,FRONT_Z+0.10]{Self::roof_gable(this.clone(),z as f64,wall);}
  if !lobby{Self::box_(this.clone(),v(0.,3.25,-1.4),v(21.2,0.14,15.2),c(0.61,0.64,0.59),false,false,Vector3::ZERO).set_cast_shadows_setting(ShadowCastingSetting::OFF);}
  let mut decor=godot::classes::ResourceLoader::singleton().load("res://scripts/house_decor.gd").unwrap().cast::<godot::classes::Script>().call("new",&[this.to_variant(),quality.to_variant()]).to::<Gd<Object>>();
  decor.call("street",&[if !lobby{Rect2::from_components(5.,-7.72,4.58,1.54).to_variant()}else{Rect2::default().to_variant()}]);layout.call("furnishing",&[decor.to_variant()]);layout.call("exterior_details",&[decor.to_variant()]);decor.call("finish",&[]);
  let parent=this.clone().upcast();Self::pictures(&mut this,parent,1,false);
  for p in [v(-12.,0.,2.7),v(12.,0.,-4.2),v(-12.,0.,-9.3)]{RKVisuals::shape(this.clone().upcast(),"cylinder".into(),p+v(0.,1.15,0.),v(0.40,2.3,0.40),wood,Vector3::ZERO,0.);RKVisuals::shape(this.clone().upcast(),"sphere".into(),p+v(0.,2.75,0.),v(3.,2.6,3.),c(0.28,0.43,0.25),Vector3::ZERO,0.);Self::collider(this.clone(),p+v(0.,0.6,0.),v(0.55,1.2,0.55),true,Vector3::ZERO);}
  layout.call("lights",&[]);
  if !lobby{this.call("add_stair_sconce",&["bodega".to_variant(),v(10.15,1.92,-6.95).to_variant(),1_i64.to_variant()]);let mut base=RKBasement::new_alloc();this.add_child(&base);put!(this,basement,Some(base.clone()));base.call("build",&[quality.to_variant()]);Self::pictures(&mut this,base.clone().upcast(),2,true);this.call("add_room_light",&["sotano".to_variant(),"Sótano".to_variant(),v(5.3,-0.73,-4.65).to_variant(),v(9.95,-1.90,-4.15).to_variant(),Vector3::LEFT.to_variant()]);this.call("add_basement_fixture",&[v(5.3,-0.73,2.50).to_variant()]);this.call("add_stair_sconce",&["sotano".to_variant(),v(9.98,-1.08,-6.95).to_variant(),2_i64.to_variant()]);}
  let mut mutable=VarArray::new();for (_,circuit) in get!(this,room_lights).iter_shared(){for fixture in circuit.to::<VarDictionary>().get_or_nil("fixtures").to::<AnyArray>().iter_shared(){mutable.push(&fixture);}}
  let mut arch=RKStaticBatches::new_alloc();arch.call("build",&[this.to_variant(),mutable.to_variant()]);put!(this,architecture_batches,Some(arch));
  if !lobby{let mut batches=RKDistantRatBatches::new_alloc();batches.call("setup",&[this.to_variant()]);put!(this,rat_batches,Some(batches));}
  let mut nav=RKRatNavigation::new_gd();nav.call("configure",&[this.to_variant()]);put!(this,rat_navigation,Some(nav));
  if !lobby{this.call("create_light_prompt",&[]);Self::bind_light_input();}else{this.set_physics_process(false);this.set_process(false);}
 }
 fn pictures(this:&mut Gd<Self>,parent:Gd<Node3D>,layer:i64,lower:bool){
  let mut art=godot::classes::ClassDb::singleton().instantiate("RKHousePictures").to::<Gd<Object>>();art.call("configure",&[parent.to_variant(),layer.to_variant()]);art.call(if lower{"lower"}else{"upper"},&[]);let records=art.get("records").to::<Array<VarDictionary>>();let mut a=this.bind_mut();for r in records.iter_shared(){a.picture_records.push(&r);}
 }
 fn environment(mut this:Gd<Self>,lightweight:bool,quality:i64){
  use godot::classes::{Environment,environment::{BgMode,AmbientSource,ToneMapper}};
  let mut env=Environment::new_gd();env.set_background(BgMode::COLOR);env.set_bg_color(c(0.19,0.26,0.33));env.set_ambient_source(AmbientSource::COLOR);env.set_ambient_light_color(if lightweight{c(0.72,0.79,0.91)}else{c(0.69,0.77,0.91)});env.set_ambient_light_energy(if lightweight{0.65}else{0.48});
  env.set_fog_enabled(true);env.set_fog_light_color(c(0.32,0.40,0.46));env.set_fog_density(0.033);env.set_fog_sky_affect(0.6);env.set_tonemapper(ToneMapper::FILMIC);
  let mut node=WorldEnvironment::new_alloc();node.set_environment(&env);this.add_child(&node);put!(this,environment_node,Some(node));
  let mut light=DirectionalLight3D::new_alloc();light.set_rotation_degrees(v(-29.,-42.,0.));light.set_color(c(0.85,0.89,1.));light.set_param(godot::classes::light_3d::Param::ENERGY,0.83);if !lightweight{light.set("directional_shadow_max_distance",&36.0_f64.to_variant());light.set_cull_mask(1);}light.set_shadow(!lightweight&&quality>=1);this.add_child(&light);put!(this,lighting,Some(light));
 }
 #[func(gd_self)] fn build_lightweight(mut this:Gd<Self>,quality:i64){
  this.set_name("LobbyBackdrop");put!(this,is_lobby,true);put!(this,lightweight,true);put!(this,render_quality,quality);this.set_meta("rk_lightweight_preview",&true.to_variant());this.set_process(false);this.set_physics_process(false);Self::environment(this.clone(),true,quality);
  let wall=c(0.66,0.67,0.61);let trim=c(0.31,0.37,0.34);let wood=c(0.40,0.29,0.20);let dark=c(0.13,0.18,0.20);let glass=c(0.15,0.22,0.25);
  macro_rules! bx{($p:expr,$s:expr,$c:expr)=>{Self::box_(this.clone(),$p,$s,$c,false,false,Vector3::ZERO).set_cast_shadows_setting(ShadowCastingSetting::OFF)};($p:expr,$s:expr,$c:expr,$r:expr)=>{Self::box_(this.clone(),$p,$s,$c,false,false,$r).set_cast_shadows_setting(ShadowCastingSetting::OFF)}}
  bx!(v(0.,-0.30,0.),v(30.,0.55,28.),c(0.25,0.36,0.26));bx!(v(0.,-0.04,9.8),v(3.2,0.10,7.6),c(0.53,0.53,0.48));
  Self::window_wall_x(this.clone(),-10.4,-1.,6.,-6.6,2.40,1.13,1.42,wall,"sala_preview".into(),1.);Self::window_wall_x(this.clone(),1.,10.4,6.,5.9,2.40,1.16,1.42,wall,"cocina_preview".into(),1.);
  for side in [-1.,1.]{let wx=if side<0.{-6.6}else{5.9};bx!(v(side*HALF_WIDTH,1.52,-1.4),v(0.40,3.04,14.8),wall);bx!(v(wx,1.85,FRONT_Z-0.45),v(2.68,1.58,0.10),glass);bx!(v(side*5.2,3.76,-1.4),v(11.9,0.20,15.5),c(0.24,0.30,0.32),v(0.,0.,-side*0.17));bx!(v(side*5.7,0.18,FRONT_Z+0.23),v(9.4,0.29,0.07),c(0.38,0.40,0.36));bx!(v(side*10.4,3.08,-1.4),v(0.4,0.2,15.1),trim);bx!(v(side*13.8,0.58,0.),v(0.18,1.2,26.5),wood);bx!(v(side*7.665,0.58,13.1),v(12.47,1.2,0.18),wood);
   for x in [wx-1.45,wx+1.45]{bx!(v(x,1.80,FRONT_Z+0.21),v(0.40,1.55,0.09),c(0.24,0.39,0.38));}
   bx!(v(side*2.,0.23,7.),v(0.9,0.44,0.7),wood);RKVisuals::shape(this.clone().upcast(),"sphere".into(),v(side*2.,0.61,7.),v(0.9,0.55,0.7),c(0.28,0.54,0.25),Vector3::ZERO,0.);bx!(v(side*2.,2.49,6.25),v(0.31,0.48,0.13),dark);RKVisuals::shape(this.clone().upcast(),"box".into(),v(side*2.,2.49,6.34),v(0.23,0.30,0.20),c(1.,0.86,0.59),Vector3::ZERO,0.9).set_cast_shadows_setting(ShadowCastingSetting::OFF);
  }
  bx!(v(0.,3.08,FRONT_Z),v(21.2,0.20,0.40),trim);Self::roof_gable(this.clone(),6.10,wall);bx!(v(0.,1.21,FRONT_Z),v(1.91,2.42,0.12),c(0.30,0.19,0.11));
  for y in [0.63,1.77]{bx!(v(0.,y,FRONT_Z+0.08),v(1.67,0.88,0.025),c(0.39,0.28,0.20));}for x in [-1.035,1.035]{bx!(v(x,1.22,FRONT_Z),v(0.10,2.44,0.48),trim);}
  bx!(v(0.,2.50,FRONT_Z),v(2.17,0.16,0.48),trim);bx!(v(0.,2.81,FRONT_Z),v(2.,0.46,0.40),wall);bx!(v(0.73,1.08,FRONT_Z+0.14),v(0.20,0.055,0.09),c(0.75,0.63,0.36));bx!(v(0.,2.83,6.65),v(3.45,0.14,1.40),wood);
  for x in [-1.54,1.54]{bx!(v(x,2.58,6.48),v(0.10,0.52,0.10),wood,v(0.55,0.,0.));}
  bx!(v(0.,-0.15,19.6),v(70.,0.20,10.),c(0.18,0.21,0.23));bx!(v(0.,-0.03,14.35),v(70.,0.10,1.85),c(0.48,0.50,0.49));
  for side in [-1.,1.]{bx!(v(side*21.,1.55,-0.8),v(11.,3.1,10.5),c(0.43,0.47,0.49));bx!(v(side*21.,3.34,-0.8),v(11.6,0.30,11.1),c(0.24,0.28,0.30));bx!(v(side*17.4,1.77,4.49),v(1.8,1.14,0.08),glass);bx!(v(side*12.,1.15,2.7),v(0.4,2.3,0.4),wood);RKVisuals::shape(this.clone().upcast(),"sphere".into(),v(side*12.,2.75,2.7),v(3.,2.6,3.),c(0.28,0.43,0.25),Vector3::ZERO,0.);}
  for i in 0..9{bx!(v(-1.19+i as f32*0.30,0.66,13.1),v(0.075,1.12,0.07),dark);}bx!(v(0.,0.98,13.1),v(2.65,0.09,0.07),dark);bx!(v(0.,0.38,13.1),v(2.65,0.65,0.071),dark);
  let mut light=godot::classes::OmniLight3D::new_alloc();light.set_position(v(0.,2.45,7.));light.set_color(c(1.,0.76,0.44));light.set_param(godot::classes::light_3d::Param::ENERGY,1.2);light.set_param(godot::classes::light_3d::Param::RANGE,5.8);light.set_shadow(false);this.add_child(&light);
 }
 const LIGHT_ACTION:&'static str="rk_light_switch";
 #[func] fn light_action()->GString{Self::LIGHT_ACTION.into()}
 #[func(gd_self)] fn add_hall_fixture(this:Gd<Self>,fixture:Vector3){Self::extra_fixture(this,fixture,false);}
 #[func(gd_self)] fn add_basement_fixture(this:Gd<Self>,fixture:Vector3){Self::extra_fixture(this,fixture,true);}
 fn fixture(this:Gd<Self>,p:Vector3,size:Vector3,col:Color,layer:u32)->Gd<MeshInstance3D>{let mut m=Self::box_(this,p,size,col,false,false,Vector3::ZERO);m.set_cast_shadows_setting(ShadowCastingSetting::OFF);m.set_layer_mask(layer);m}
 fn extra_fixture(mut this:Gd<Self>,p:Vector3,lower:bool){
  let (id,layer,base,glow,color,energy,range,atten)=if lower{("sotano",2,v(0.83,0.13,0.83),v(0.70,0.14,0.70),c(1.,0.85,0.68),2.25,6.5,1.15)}else{("pasillo",1,v(0.58,0.12,0.58),v(0.47,0.12,0.47),c(0.99,0.89,0.73),1.55,4.5,1.5)};
  Self::fixture(this.clone(),p+v(0.,0.08,0.),base,c(0.25,0.29,0.29),layer);let glow=Self::fixture(this.clone(),p,glow,LAMP_ON,layer);
  let mut lamp=godot::classes::OmniLight3D::new_alloc();lamp.set_name(if lower{"OmniLight3D"}else{"Luz_pasillo_aux"});lamp.set_position(p-v(0.,0.20,0.));lamp.set_cull_mask(layer);lamp.set_color(color);lamp.set_param(godot::classes::light_3d::Param::ENERGY,energy);lamp.set_param(godot::classes::light_3d::Param::RANGE,range);lamp.set_param(godot::classes::light_3d::Param::ATTENUATION,atten);lamp.set_shadow(lower&&get!(this,render_quality)>=2);this.add_child(&lamp);Self::append_circuit(this,id,lamp.to_variant(),glow);
 }
 fn append_circuit(this:Gd<Self>,id:&str,lamp:Variant,glow:Gd<MeshInstance3D>){
  let row=get!(this,room_lights).get_or_nil(id).to::<VarDictionary>();let mut lamps=row.get_or_nil("lights").to::<VarArray>();lamps.push(&lamp);let mut fixtures=row.get_or_nil("fixtures").to::<VarArray>();fixtures.push(&glow.to_variant());let on=b(row.get_or_nil("on"));Self::set_room_light(this,id.into(),on);
 }
 #[func(gd_self)] fn add_room_light(mut this:Gd<Self>,id:GString,title:GString,fixture:Vector3,switch_pos:Vector3,normal:Vector3){
  let name=id.to_string();let lower=name=="sotano";let layer=if lower{2}else{1};
  Self::fixture(this.clone(),fixture+v(0.,0.08,0.),v(0.83,0.13,0.83),c(0.25,0.29,0.29),layer);let glow=Self::fixture(this.clone(),fixture,v(0.70,0.14,0.70),LAMP_ON,layer);
  let warm=["sala","dormitorio","bodega"].contains(&name.as_str());
  let mut lamp=godot::classes::OmniLight3D::new_alloc();lamp.set_name(&format!("Luz_{name}"));lamp.set_position(fixture-v(0.,0.20,0.));lamp.set_cull_mask(layer);lamp.set_color(if warm{c(1.,0.80,0.59)}else{c(0.96,0.91,0.82)});lamp.set_param(godot::classes::light_3d::Param::ENERGY,if lower{2.25}else if warm{2.30}else{2.10});lamp.set_param(godot::classes::light_3d::Param::RANGE,if ["sala","dormitorio","sotano"].contains(&name.as_str()){6.5}else{5.3});lamp.set_param(godot::classes::light_3d::Param::ATTENUATION,if lower{1.15}else{1.35});lamp.set_shadow(get!(this,render_quality)>=2&&["sala","cocina","dormitorio","sotano","bano"].contains(&name.as_str()));this.add_child(&lamp);
  let mut lamps=VarArray::new();lamps.push(&lamp.to_variant());let mut fixtures=VarArray::new();fixtures.push(&glow.to_variant());this.bind_mut().room_lights.set(&id,&d!{"lights":lamps,"fixtures":fixtures,"on":true,"title":title});Self::add_switch(this.clone(),id.clone(),switch_pos,normal);Self::set_room_light(this,id,true);
 }
 #[func(gd_self)] fn add_stair_sconce(mut this:Gd<Self>,id:GString,p:Vector3,layer:i64){
  let l=layer as u32;Self::fixture(this.clone(),p,v(0.10,0.36,0.28),c(0.16,0.20,0.21),l);Self::fixture(this.clone(),p+v(-0.10,0.14,0.),v(0.27,0.07,0.34),c(0.20,0.25,0.26),l);let diffuser=Self::fixture(this.clone(),p+v(-0.12,-0.02,0.),v(0.15,0.22,0.25),LAMP_ON,l);
  let mut light=godot::classes::SpotLight3D::new_alloc();light.set_name(&format!("Luz_escalera_{id}"));light.set_position(p+v(-0.24,-0.10,0.));light.set_rotation_degrees(v(-48.,90.,0.));light.set_cull_mask(l);light.set_color(c(1.,0.79,0.54));light.set_param(godot::classes::light_3d::Param::ENERGY,1.70);light.set_param(godot::classes::light_3d::Param::RANGE,4.2);light.set_param(godot::classes::light_3d::Param::SPOT_ANGLE,65.);light.set_param(godot::classes::light_3d::Param::SPOT_ATTENUATION,1.2);light.set_shadow(false);this.add_child(&light);Self::append_circuit(this,&id.to_string(),light.to_variant(),diffuser);
 }
 #[func(gd_self)] fn add_porch_light(mut this:Gd<Self>){
  let mut lamps=VarArray::new();let mut glows=VarArray::new();for x in [-2.,2.] {let p=v(x,2.49,6.25);Self::box_(this.clone(),p+v(0.,0.,-0.07),v(0.31,0.48,0.13),c(0.12,0.16,0.17),false,false,Vector3::ZERO);Self::box_(this.clone(),p+v(0.,0.22,0.04),v(0.37,0.10,0.28),c(0.12,0.16,0.17),false,false,Vector3::ZERO);let glow=Self::fixture(this.clone(),p+v(0.,0.,0.05),v(0.23,0.30,0.20),LAMP_ON,1);glows.push(&glow.to_variant());
  let mut light=godot::classes::OmniLight3D::new_alloc();light.set_name("Luz_porche");light.set_position(p+v(0.,-0.09,0.35));light.set_cull_mask(1);light.set_color(c(1.,0.76,0.44));light.set_param(godot::classes::light_3d::Param::ENERGY,1.4);light.set_param(godot::classes::light_3d::Param::RANGE,5.8);light.set_shadow(false);this.add_child(&light);lamps.push(&light.to_variant());}
  this.bind_mut().room_lights.set("porche",&d!{"lights":lamps,"fixtures":glows,"on":true,"title":"Porche"});Self::add_switch(this.clone(),"porche".into(),v(-1.44,1.35,6.25),Vector3::BACK);Self::set_room_light(this,"porche".into(),true);
 }
 #[func] fn switch_part(parent:Gd<Node3D>,kind:GString,pos:Vector3,dims:Vector3,col:Color,#[opt(default=Vector3::ZERO)] rot:Vector3,#[opt(default=0.0)] emission:f64)->Gd<MeshInstance3D>{let mut part=RKVisuals::shape(parent,kind,pos,dims,col,rot,emission);part.set_cast_shadows_setting(ShadowCastingSetting::OFF);part}
 #[func(gd_self)] fn add_switch(mut this:Gd<Self>,id:GString,pos:Vector3,normal:Vector3){
  let mut unit=Node3D::new_alloc();unit.set_name(&format!("Interruptor_{id}"));unit.set_position(pos);unit.set_rotation(v(0.,normal.x.atan2(normal.z),0.));this.add_child(&unit);
  macro_rules! part{($parent:expr,$kind:expr,$p:expr,$d:expr,$c:expr)=>{Self::switch_part($parent.clone(),$kind.into(),$p,$d,$c,Vector3::ZERO,0.)};($parent:expr,$kind:expr,$p:expr,$d:expr,$c:expr,$r:expr)=>{Self::switch_part($parent.clone(),$kind.into(),$p,$d,$c,$r,0.)}}
  let mut mount=part!(unit,"box",v(0.,0.,-0.015),v(0.258,0.354,0.055),c(0.24,0.27,0.27));mount.set_name("Base");
  let mut plate=part!(unit,"box",v(0.,0.,0.027),v(0.237,0.330,0.055),c(0.94,0.93,0.86));plate.set_name("Placa");part!(unit,"box",v(0.,0.,0.055),v(0.165,0.221,0.026),c(0.30,0.33,0.32));
  let rot=v(std::f32::consts::FRAC_PI_2,0.,0.);for yy in [-0.138,0.138]{part!(unit,"cylinder",v(0.,yy,0.057),v(0.027,0.006,0.027),c(0.30,0.32,0.31),rot);part!(unit,"box",v(0.,yy,0.062),v(0.018,0.004,0.004),c(0.10,0.12,0.12));}
  let mut rocker=Node3D::new_alloc();rocker.set_name("Balancin");rocker.set_position(v(0.,0.,0.070));unit.add_child(&rocker);part!(rocker,"box",Vector3::ZERO,v(0.126,0.175,0.047),c(0.77,0.80,0.75));part!(rocker,"box",v(0.,0.048,0.026),v(0.012,0.028,0.005),c(0.18,0.23,0.21));part!(rocker,"cylinder",v(0.,-0.046,0.026),v(0.024,0.005,0.024),c(0.22,0.25,0.23),rot);part!(rocker,"cylinder",v(0.,-0.046,0.030),v(0.014,0.005,0.014),c(0.77,0.80,0.75),rot);part!(unit,"box",v(0.084,0.10,0.061),v(0.034,0.034,0.022),c(0.20,0.22,0.20));let mut dot=Self::switch_part(unit.clone(),"box".into(),v(0.084,0.10,0.077),v(0.022,0.022,0.015),c(0.36,0.79,0.48),Vector3::ZERO,0.75);dot.set_name("Piloto");
  if id=="sotano"{for child in unit.find_children_ex("*").type_("VisualInstance3D").owned(false).done().iter_shared(){if let Ok(mut visual)=child.try_cast::<godot::classes::VisualInstance3D>(){visual.set_layer_mask(2);}}}
  this.bind_mut().switches.set(&id,&d!{"pos":pos,"normal":normal,"rocker":rocker,"dot":dot,"plate":plate,"unit":unit});
 }
 #[func(gd_self)] fn set_room_light(this:Gd<Self>,id:GString,on:bool)->bool{
  let mut data=match get!(this,room_lights).get(&id){Some(x)=>x.to::<VarDictionary>(),None=>return false};data.set("on",on);
  for lamp in data.get_or_nil("lights").to::<AnyArray>().iter_shared(){lamp.to::<Gd<godot::classes::Light3D>>().set_visible(on);}
  for mesh in data.get_or_nil("fixtures").to::<AnyArray>().iter_shared(){mesh.to::<Gd<MeshInstance3D>>().set_material_override(&RKVisuals::material(if on{LAMP_ON}else{LAMP_OFF},0.55,if on{1.1}else{0.}));}
  let row=get!(this,switches).get_or_nil(&id).to::<VarDictionary>();let mut rocker=row.get_or_nil("rocker").to::<Gd<Node3D>>();let mut rot=rocker.get_rotation();rot.x=if on{-0.24}else{0.24};rocker.set_rotation(rot);row.get_or_nil("dot").to::<Gd<MeshInstance3D>>().set_material_override(&RKVisuals::material(if on{c(0.36,0.79,0.48)}else{c(0.77,0.50,0.20)},0.8,if on{0.75}else{0.25}));true
 }
 #[func] fn bind_light_input(){use godot::classes::{InputMap,InputEventKey,InputEventJoypadButton};use godot::global::{Key,JoyButton};let mut map=InputMap::singleton();if map.has_action(Self::LIGHT_ACTION){return;}map.add_action(Self::LIGHT_ACTION);let mut key=InputEventKey::new_gd();key.set_physical_keycode(Key::E);map.action_add_event(Self::LIGHT_ACTION,&key);let mut pad=InputEventJoypadButton::new_gd();pad.set_button_index(JoyButton::Y);map.action_add_event(Self::LIGHT_ACTION,&pad);}
 #[func(gd_self)] fn create_light_prompt(mut this:Gd<Self>){
  use godot::classes::{CanvasLayer,Control,StyleBoxFlat,control::{LayoutPreset,MouseFilter,FocusMode}};
  let mut ui=CanvasLayer::new_alloc();ui.set_name("InteraccionLuces");ui.set_layer(3);this.add_child(&ui);let mut holder=Control::new_alloc();ui.add_child(&holder);holder.set_anchors_and_offsets_preset(LayoutPreset::FULL_RECT);holder.set_mouse_filter(MouseFilter::IGNORE);let mut prompt=Button::new_alloc();holder.add_child(&prompt);
  for (side,anchor,offset) in [("left",0.5,-165.),("right",0.5,165.),("top",0.61,0.),("bottom",0.61,50.)]{prompt.set(&format!("anchor_{side}"),&anchor.to_variant());prompt.set(&format!("offset_{side}"),&offset.to_variant());}
  prompt.set_focus_mode(FocusMode::NONE);prompt.add_theme_font_size_override("font_size",19);let mut style=StyleBoxFlat::new_gd();style.set_bg_color(Color::from_rgba(0.04,0.06,0.075,0.93));style.set_border_color(c(0.84,0.69,0.34));style.set_border_width_all(1);style.set_corner_radius_all(7);for kind in ["normal","hover","pressed","disabled"]{prompt.add_theme_stylebox_override(kind,&style);}prompt.connect("pressed",&this.callable("request_light_toggle"));prompt.hide();put!(this,light_prompt,Some(prompt));
 }
 #[func(gd_self)] fn find_resident(mut this:Gd<Self>)->Option<Gd<RKPlayer>>{if let Some(p)=get!(this,resident).filter(|p|p.is_instance_valid()){return Some(p);}if let Some(parent)=this.get_parent(){for child in parent.get_children().iter_shared(){if let Ok(p)=child.try_cast::<RKPlayer>(){put!(this,resident,Some(p.clone()));return Some(p);}}}None}
 fn ray(this:&Gd<Self>,a:Vector3,z:Vector3)->VarDictionary{let q=PhysicsRayQueryParameters3D::create_ex(a,z).collision_mask(1).done().unwrap();this.get_world_3d().unwrap().get_direct_space_state().unwrap().intersect_ray(&q)}
 #[func(gd_self)] fn nearby_switch(this:Gd<Self>,camera:Option<Gd<godot::classes::Camera3D>>)->GString{
  let Some(camera)=camera.filter(|c|c.is_instance_valid()) else{return "".into()};let start=camera.get_global_position();let forward=-camera.get_global_basis().col_c();let mut chosen=GString::new();let mut best=-1.;
  for (id,row) in get!(this,switches).iter_shared(){let d=row.to::<VarDictionary>();let normal=d.get_or_nil("normal").to::<Vector3>();let point=this.to_global(d.get_or_nil("pos").to::<Vector3>()+normal*0.08);let diff=point-start;if diff.length()>SWITCH_REACH as f32||diff.length()<0.07{continue;}let world_normal=this.get_global_basis()*normal;if (start-point).dot(world_normal)<0.05{continue;}let face=forward.dot(world_normal);if face>=-0.05{continue;}let t=diff.dot(world_normal)/face;if t<0.||t>SWITCH_REACH as f32{continue;}let aim=start+forward*t;let local=d.get_or_nil("unit").to::<Gd<Node3D>>().to_local(aim);if local.x.abs()>0.135||local.y.abs()>0.18{continue;}let score=1./(1.+t);if score<=best||!Self::ray(&this,start,aim).is_empty(){continue;}best=score;chosen=id.to::<GString>();}chosen
 }
 #[func(gd_self)] fn nearby_curtain(this:Gd<Self>,camera:Option<Gd<godot::classes::Camera3D>>)->GString{let Some(camera)=camera.filter(|c|c.is_instance_valid()) else{return "".into()};let start=camera.get_global_position();let forward=-camera.get_global_basis().col_c();let mut shortest=CURTAIN_REACH+0.001;let mut chosen=GString::new();for (id,curtain) in get!(this,curtains).iter_shared(){let mut c=curtain.to::<Gd<RKCurtain>>();let t=n(c.call("aim_distance",&[start.to_variant(),forward.to_variant(),CURTAIN_REACH.to_variant()]));if t<0.||t>=shortest||!Self::ray(&this,start,start+forward*t as f32).is_empty(){continue;}shortest=t;chosen=id.to::<GString>();}chosen}
 #[func(gd_self)] fn nearby_interactable(this:Gd<Self>,camera:Option<Gd<godot::classes::Camera3D>>)->GString{let guard=get!(this,interaction_guard);if guard.is_valid()&&b(guard.call(&[])){return "".into();}let Some(c)=camera.filter(|x|x.is_instance_valid()) else{return "".into()};let start=c.get_global_position();let hit=Self::ray(&this,start,start-c.get_global_basis().col_c()*SWITCH_REACH as f32);if let Ok(door)=hit.get_or_nil("collider").try_to::<Gd<RKDoor>>(){return GString::from(&format!("door:{}",door.get("door_id").to::<GString>()));}let id=Self::nearby_switch(this.clone(),Some(c.clone()));if !id.is_empty(){return id;}let id=Self::nearby_curtain(this,Some(c));if id.is_empty(){id}else{GString::from(&format!("curtain:{id}"))}}
 #[func(gd_self)] fn accepts_light_touch(this:Gd<Self>,at:Vector2)->bool{get!(this,light_prompt).filter(|p|p.is_instance_valid()).is_some_and(|p|p.is_visible()&&p.get_global_rect().contains_point(at))&&get!(this,resident).filter(|p|p.is_instance_valid()).is_some_and(|p|b(p.get("touch_enabled")))}
 #[func(gd_self)] fn request_light_toggle(mut this:Gd<Self>){if this.can_process()&&get!(this,resident).filter(|p|p.is_instance_valid()).is_some_and(|p|b(p.get("enabled"))){put!(this,pending_light_toggle,true);}}
 #[func(gd_self)] fn toggle_nearby_light(this:Gd<Self>){let Some(p)=Self::find_resident(this.clone()) else{return};if !b(p.get("enabled"))||!this.can_process(){return;}let id=Self::nearby_interactable(this.clone(),p.get("camera").try_to().ok());let key=id.to_string();if let Some(k)=key.strip_prefix("door:"){get!(this,doors).get_or_nil(k).to::<Gd<RKDoor>>().call("toggle",&[]);}else if let Some(k)=key.strip_prefix("curtain:"){get!(this,curtains).get_or_nil(k).to::<Gd<RKCurtain>>().call("toggle",&[]);}else if !key.is_empty(){let on=b(get!(this,room_lights).get_or_nil(&id).to::<VarDictionary>().get_or_nil("on"));Self::set_room_light(this.clone(),id.clone(),!on);}if !key.is_empty(){Self::update_light_prompt(this,id);}}
 #[func(gd_self)] fn update_light_prompt(mut this:Gd<Self>,id:GString){put!(this,current_switch,id.clone());let Some(mut prompt)=get!(this,light_prompt).filter(|p|p.is_instance_valid()) else{return};if id.is_empty(){prompt.hide();return;}let touch=get!(this,resident).filter(|p|p.is_instance_valid()).is_some_and(|p|b(p.get("touch_enabled")));let control=if touch{"Toca".into()}else{crate::input_bindings_native::RKInputBindings::label_for(profile().map(|p|p.get("controls").to::<VarDictionary>()).unwrap_or_default(),"interact".into(),if !godot::classes::Input::singleton().get_connected_joypads().is_empty(){"gamepad".into()}else{"keyboard".into()})};
  let text=if let Some(k)=id.to_string().strip_prefix("door:"){let door=get!(this,doors).get_or_nil(k).to::<Gd<RKDoor>>();format!("{control} · {} puerta de {}",if b(door.get("target_open")){"Cerrar"}else{"Abrir"},door.get("title").to::<GString>())}else if let Some(k)=id.to_string().strip_prefix("curtain:"){let curtain=get!(this,curtains).get_or_nil(k).to::<Gd<RKCurtain>>();format!("{control} · {} cortinas",if b(curtain.get("target_open")){"Cerrar"}else{"Abrir"})}else{let row=get!(this,room_lights).get_or_nil(&id).to::<VarDictionary>();format!("{control} · {} luz de {}",if b(row.get_or_nil("on")){"Apagar"}else{"Prender"},s(row.get_or_nil("title")).to_lowercase())};prompt.set_text(&text);prompt.set_mouse_filter(if touch{godot::classes::control::MouseFilter::STOP}else{godot::classes::control::MouseFilter::IGNORE});prompt.show();
 }
 #[func(gd_self)] fn refresh_local_shadow(mut this:Gd<Self>,p:Vector3,indoors:bool){let quality=get!(this,render_quality);if quality==0{return;}let id=if p.y< -1.6{"sotano".into()}else if indoors{crate::house_layout_native::RKHouseLayout::room_at(p)}else{"".into()};let perf=optimized();let policy=if perf||quality==1{"local"}else{"authored"};if get!(this,shadow_policy)==policy&&get!(this,active_shadow_room)==id{return;}let mut originals=get!(this,original_shadow_lights);let rows=get!(this,room_lights);if originals.is_empty(){for (_,row) in rows.iter_shared(){for lamp in row.to::<VarDictionary>().get_or_nil("lights").to::<AnyArray>().iter_shared(){originals.set(&lamp,lamp.to::<Gd<godot::classes::Light3D>>().has_shadow());}}}
  for (room,row) in rows.iter_shared(){for (i,lamp) in row.to::<VarDictionary>().get_or_nil("lights").to::<AnyArray>().iter_shared().enumerate(){let on=if policy=="local"{room.to::<GString>()==id&&i==0}else{b(originals.get_or_nil(&lamp))};lamp.to::<Gd<godot::classes::Light3D>>().set_shadow(on);}}put!(this,shadow_policy,policy.into());put!(this,active_shadow_room,id.clone());if let Some(mut light)=get!(this,lighting){light.set_shadow(!(perf&&indoors&&!id.is_empty()));}
 }
}
#[godot_api]
impl godot::classes::INode3D for RKHouse{
 fn on_notification(&mut self,what:godot::classes::notify::Node3DNotification){if i32::from(what)==28{self.pending_light_toggle=false;if let Some(mut prompt)=self.light_prompt.clone().filter(|p|p.is_instance_valid()){prompt.hide();}}}
 #[func(gd_self)] fn physics_process(mut this:Gd<Self>,delta:f64){if get!(this,is_lobby){return;}for (_,door) in get!(this,doors).iter_shared(){door.to::<Gd<RKDoor>>().call("update_motion",&[delta.to_variant()]);}for (_,curtain) in get!(this,curtains).iter_shared(){curtain.to::<Gd<RKCurtain>>().call("update_motion",&[delta.to_variant()]);}let Some(p)=Self::find_resident(this.clone()).filter(|p|b(p.get("enabled"))) else{Self::update_light_prompt(this,"".into());return;};let id=Self::nearby_interactable(this.clone(),p.get("camera").try_to().ok());Self::update_light_prompt(this.clone(),id);if get!(this,pending_light_toggle)||(!this.has_meta("mission_interaction_managed")&&godot::classes::Input::singleton().is_action_just_pressed(Self::LIGHT_ACTION)){put!(this,pending_light_toggle,false);Self::toggle_nearby_light(this);}}
 #[func(gd_self)] fn process(mut this:Gd<Self>,delta:f64){if get!(this,is_lobby){return;}let Some(resident)=get!(this,resident).filter(|p|p.is_instance_valid())else{return;};let p=resident.get_position();let indoors=p.x.abs()<HALF_WIDTH-0.20&&p.z>REAR_Z+0.20&&p.z<FRONT_Z-0.20;let old=get!(this,indoor_blend);let old_b=get!(this,basement_blend);let toward=|a:f64,z:f64,d:f64|a+(z-a).clamp(-d,d);let indoor=toward(old,if indoors{1.}else{0.},delta*2.2);let beneath=if get!(this,basement).is_some(){((-p.y as f64-0.40)/1.4).clamp(0.,1.)}else{0.};let lower=toward(old_b,beneath,delta*2.5);put!(this,indoor_blend,indoor);put!(this,basement_blend,lower);Self::refresh_local_shadow(this.clone(),p,indoors);if old==indoor&&old_b==lower{return;}let Some(mut env)=get!(this,environment_node).and_then(|x|x.get_environment())else{return;};let lerp=|a:f64,z:f64,t:f64|(a+(z-a)*t) as f32;let mut energy=lerp(0.83,0.19,indoor);let mut ambient=lerp(0.48,0.26,indoor);let mut fog=lerp(0.033,0.006,indoor);env.set_ambient_light_color(c(0.69,0.77,0.91).lerp(c(0.85,0.88,0.91),indoor));if lower>0.{energy=lerp(energy as f64,0.,lower);ambient=lerp(ambient as f64,0.065,lower);fog=lerp(fog as f64,0.009,lower);}env.set_fog_density(fog);env.set_ambient_light_energy(ambient);if let Some(mut light)=get!(this,lighting){light.set_param(godot::classes::light_3d::Param::ENERGY,energy);}}
}

fn arch_quad(surface:&mut Gd<SurfaceTool>,a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3){let corners=if (b-a).cross(c-a).dot(n)>0.{[a,c,b,a,d,c]}else{[a,b,c,a,c,d]};for p in corners{surface.set_normal(n);surface.add_vertex(p);}}
fn door_blocked(this:&Gd<RKHouse>,p:Vector3,spot:Vector2,radius:f64,predict:bool)->bool{
 let doors=get!(this,navigation_doors);let candidates=get!(this,door_index).call("candidates",&[get!(this,door_footprints).to_variant(),spot.to_variant(),(if radius<=0.6{radius}else{2.}).to_variant()]).to::<Array<i64>>();let optimized=optimized();
 for idx in candidates.iter_shared(){let mut door=doors.at(idx as usize);if optimized&&!b(door.call("near_footprint",&[p.to_variant(),radius.to_variant()])){continue;}
  if predict{let yaw=n(door.get("closed_y"))+if b(door.get("target_open")){n(door.get("swing"))}else{0.};let local=Basis::from_axis_angle(Vector3::UP,yaw as f32).inverse()*(p-door.get_global_position());if local.x as f64>=-radius&&(local.x as f64)<=n(door.get("leaf_width"))+radius&&(local.z.abs() as f64)<=0.12*0.5+radius{return true;}}
  else if b(door.call("blocks_point",&[p.to_variant(),radius.to_variant()])){return true;}
 }false
}
