//! Native player scene for the fictional arcade game. Godot handles input,
//! contact queries, camera and collision; existing Rust locomotion, virtual
//! item statistics and save logic are unchanged.
use crate::{RKRustLocomotion,player};
use crate::rat_body::RKRat;
use godot::classes::audio_stream_wav::Format;
use godot::classes::base_material_3d::{ShadingMode,Transparency};
use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use godot::classes::input::MouseMode;
use godot::classes::{AudioStreamPlayer3D,AudioStreamWav,Camera3D,CapsuleShape3D,CharacterBody3D,CollisionShape3D,Engine,ICharacterBody3D,Input,InputEvent,InputEventMouseButton,InputEventMouseMotion,InputEventScreenDrag,InputEventScreenTouch,InputMap,MeshInstance3D,Node,Node3D,PhysicsRayQueryParameters3D,PhysicsShapeQueryParameters3D,RandomNumberGenerator,ResourceLoader,SceneTree,Script,StandardMaterial3D,TorusMesh,VisualInstance3D};
use godot::prelude::*;
const BODY_RADIUS:f32=0.30;
const FOOT_CLEARANCE:f32=0.02;
const ATTACK_ACTIONS:[&str;6]=["rk_attack","rk_attack_enter","rk_attack_pad_a","rk_attack_pad_rb","rk_attack_trigger","rk_mouse_attack"];
const BLOCK_ACTIONS:[&str;23]=["rk_forward","rk_back","rk_left","rk_right","rk_reload","rk_sprint","rk_trap","rk_trap_next","rk_crouch","rk_jump","rk_light_switch","rk_pause","rk_drop_bag","rk_throw_bag","rk_bag_pad","rk_pad_left","rk_pad_right","rk_pad_up","rk_pad_down","rk_aim_left","rk_aim_right","rk_aim_up","rk_aim_down"];
fn script(path:&str)->Gd<Script>{ResourceLoader::singleton().load(path).expect("RK script").cast()}
fn root()->Option<Gd<godot::classes::Window>>{Engine::singleton().get_main_loop().and_then(|m|m.try_cast::<SceneTree>().ok()).and_then(|t|t.get_root())}
fn profile()->Gd<Node>{root().and_then(|r|r.get_node_or_null("Profile")).expect("Profile autoload")}
fn val(v:Variant)->f64{v.try_to::<f64>().or_else(|_|v.try_to::<i64>().map(|n|n as f64)).unwrap_or(0.)}
fn num(d:&VarDictionary,k:&str)->f64{val(d.get_or_nil(k))}
fn integer(d:&VarDictionary,k:&str)->i64{d.get_or_nil(k).try_to::<i64>().unwrap_or_else(|_|num(d,k) as i64)}
fn truth(v:Variant)->bool{v.try_to::<bool>().unwrap_or(false)}
fn text(d:&VarDictionary,k:&str)->String{d.get_or_nil(k).try_to::<GString>().unwrap_or_default().to_string()}
fn eq_type(d:&VarDictionary,k:&str)->bool{text(d,"type")==k}
fn equipment(id:&str)->f64{val(profile().call("equipment_value",&[id.to_variant()]))}
fn shape(parent:&Gd<Node3D>,kind:&str,at:Vector3,size:Vector3,color:Color,emission:f64)->Gd<MeshInstance3D>{
    script("res://scripts/visuals.gd").call("shape",&[parent.to_variant(),kind.to_variant(),at.to_variant(),size.to_variant(),color.to_variant(),Vector3::ZERO.to_variant(),emission.to_variant()]).to::<Gd<MeshInstance3D>>()
}
fn clamp_vec(v:Vector2)->Vector2{if v.length_squared()>1.{v.normalized_or_zero()}else{v}}
fn layers(node:&Gd<Node3D>,mask:u32){for item in node.find_children_ex("*").type_("VisualInstance3D").recursive(true).owned(false).done().iter_shared(){if let Ok(mut view)=item.try_cast::<VisualInstance3D>(){view.set_layer_mask(mask);}}}
fn camera(this:&Gd<RKPlayer>)->Gd<Camera3D>{this.bind().camera.clone().expect("player setup")}
fn body_rid(this:&Gd<RKPlayer>)->Array<Rid>{let mut v=Array::new();v.push(this.get_rid());v}
fn actual_ray(this:&Gd<RKPlayer>,start:Vector3,end:Vector3,mask:u32)->VarDictionary{
    let Some(q)=PhysicsRayQueryParameters3D::create_ex(start,end).collision_mask(mask).exclude(&body_rid(this)).done() else{return VarDictionary::new();};
    this.get_world_3d().and_then(|w|w.get_direct_space_state()).map_or_else(VarDictionary::new,|mut s|s.intersect_ray(&q))
}
fn rat_center(r:&Gd<RKRat>)->Vector3{let d=r.get("data").to::<VarDictionary>();r.get_global_position()+Vector3::UP*(num(&d,"size")*0.23) as f32}
fn alive(r:&Gd<RKRat>)->bool{r.is_instance_valid()&&!truth(r.get("dead"))}
fn collider(hit:&VarDictionary)->Option<Gd<RKRat>>{hit.get_or_nil("collider").try_to::<Gd<RKRat>>().ok().filter(|r|r.is_instance_valid())}
fn same(a:&Gd<RKRat>,b:&Option<Gd<RKRat>>)->bool{b.as_ref().is_some_and(|v|v==a)}
fn rats(this:&Gd<RKPlayer>)->Vec<Gd<RKRat>>{this.get_tree().get_nodes_in_group("rats").iter_shared().filter_map(|n|n.try_cast::<RKRat>().ok()).filter(alive).collect()}
fn profile_view(id:&str)->VarDictionary{
 let mut d=VarDictionary::new();
 let (home,scale,duration,pitch,yaw,roll,kick,reload_drop,support)=match id{
  "broom"=>(Vector3::new(0.31,-0.40,-0.46),0.58,0.46,-0.84,-0.42,-0.19,0.07,0.,Some(Vector3::new(0.,-0.025,-0.52))),
  "bat"=>(Vector3::new(0.32,-0.35,-0.43),0.61,0.33,-0.54,-0.76,-0.32,0.04,0.,None),
  "pistol"=>(Vector3::new(0.30,-0.34,-0.38),0.60,0.22,0.34,0.025,0.025,0.085,0.16,None),
  "hammer"=>(Vector3::new(0.30,-0.43,-0.50),0.58,0.60,-1.06,-0.24,0.14,0.06,0.,Some(Vector3::new(0.,-0.025,-0.38))),
  "shotgun"=>(Vector3::new(0.27,-0.39,-0.47),0.57,0.43,0.48,0.03,0.055,0.14,0.22,Some(Vector3::new(0.,-0.03,-0.65))),
  "carbine"=>(Vector3::new(0.25,-0.36,-0.45),0.58,0.17,0.21,0.015,0.015,0.055,0.20,Some(Vector3::new(0.,-0.03,-0.53))),
  "precision"=>(Vector3::new(0.24,-0.38,-0.50),0.54,0.53,0.54,0.025,0.02,0.16,0.24,Some(Vector3::new(0.,-0.03,-0.70))),
  "shock_baton"=>(Vector3::new(0.30,-0.39,-0.42),0.60,0.40,-0.75,-0.30,-0.19,0.06,0.,None),
  "net_launcher"=>(Vector3::new(0.27,-0.35,-0.44),0.62,0.35,0.23,0.03,0.025,0.07,0.20,Some(Vector3::new(0.,-0.065,-0.44))),
  "burst_repeater"=>(Vector3::new(0.25,-0.36,-0.48),0.62,0.25,0.32,0.04,0.02,0.11,0.20,Some(Vector3::new(0.,-0.065,-0.44))),
  "cryo_projector"=>(Vector3::new(0.25,-0.36,-0.44),0.59,0.47,0.31,0.02,0.08,0.09,0.20,Some(Vector3::new(0.,-0.065,-0.44))),
  "nova_launcher"=>(Vector3::new(0.23,-0.37,-0.47),0.59,0.62,0.63,0.05,0.08,0.18,0.26,Some(Vector3::new(0.,-0.065,-0.44))),
  "pulse_launcher"=>(Vector3::new(0.23,-0.41,-0.49),0.54,0.58,0.23,-0.04,0.08,0.12,0.25,Some(Vector3::new(0.,-0.05,-0.48))),
  _=>return profile_view("broom")
 };
 d.set("home",home);d.set("scale",scale);d.set("duration",duration);d.set("pitch",pitch);d.set("yaw",yaw);d.set("roll",roll);d.set("kick",kick);d.set("reload_drop",reload_drop);if let Some(s)=support{d.set("support",s);}d
}
macro_rules! get{($this:ident,$field:ident)=>{{let g=$this.bind(); let v=g.$field.clone();drop(g);v}};}
macro_rules! put{($this:ident,$field:ident,$value:expr)=>{{let v=$value;$this.bind_mut().$field=v;}};}
#[derive(GodotClass)]
#[class(base=CharacterBody3D,init)]
#[allow(dead_code)]
pub struct RKPlayer{
 base:Base<CharacterBody3D>,
 #[var] camera:Option<Gd<Camera3D>>,
 #[var] pivot:Option<Gd<Node3D>>,
 #[var] body_collision:Option<Gd<CollisionShape3D>>,
 #[var] #[init(val=RKRustLocomotion::new_gd())] native_locomotion:Gd<RKRustLocomotion>,
 #[var(get=get_crouch_requested,set=set_crouch_requested)] crouch_requested:bool,
 #[var(get=get_pending_jump,set=set_pending_jump)] pending_jump:f64,
 #[var(get=get_jump_count,set=set_jump_count)] jump_count:i64,
 #[var(get=get_crouch_height,set=set_crouch_height)] crouch_height:f64,
 #[var] stand_clearance:Option<Gd<CapsuleShape3D>>,
 #[var] weapon_model:Option<Gd<Node3D>>,
 #[var] #[init(val=Vector3::new(0.30,-0.34,-0.38))] view_home:Vector3,
 #[var] #[init(val=Vector3::new(-0.06,-0.10,0.0))] view_rotation:Vector3,
 #[var] view_profile:VarDictionary,
 #[var] #[init(val=1.0)] cargo_speed_factor:f64,
 #[var] weapon_id:GString,
 #[var] personal_kills:i64,
 #[var] stats:VarDictionary,
 #[var] #[init(val=100)] hp:i64,
 #[var] #[init(val=100)] max_hp:i64,
 #[var] ammo:i64,
 #[var] cooldown:f64,
 #[var] reloading:f64,
 #[var] #[init(val=-0.13)] pitch:f64,
 #[var] #[init(val=true)] enabled:bool,
 #[var] touch_enabled:bool,
 #[var] blocked_actions:VarDictionary,
 #[var] touch_move:Vector2,
 #[var] touch_fire:bool,
 #[var] #[init(val=-1)] move_touch:i64,
 #[var] #[init(val=-1)] look_touch:i64,
 #[var] move_origin:Vector2,
 #[var] pending_attack:f64,
 #[var] virtual_grenades:Array<VarDictionary>,
 #[var] fire_input_armed:bool,
 #[var] attack_anim:f64,
 #[var] gait:f64,
 #[var] #[init(val=true)] combat_enabled:bool,
 #[var] #[init(val=1)] visual_floor_layer:i64,
 #[var] #[init(val=RandomNumberGenerator::new_gd())] rng:Gd<RandomNumberGenerator>,
}
#[godot_api]
impl RKPlayer{
 #[signal] fn health_changed();
 #[signal] fn defeated();
 #[signal] fn weapon_changed();
 #[signal] fn trap_requested();
 #[signal] fn trap_cycle_requested();
 #[func] fn standing_height()->f64{player::STANDING_HEIGHT}
 #[func] fn crouch_height_value()->f64{player::CROUCH_HEIGHT}
 #[func] fn standing_eye()->f64{player::STANDING_EYE}
 #[func] fn crouch_eye()->f64{player::CROUCH_EYE}
 #[func] fn body_radius()->f64{0.30}
 #[func] fn get_crouch_requested(&self)->bool{self.native_locomotion.bind().get_crouch_requested()}
 #[func] fn set_crouch_requested(&mut self,value:bool){self.native_locomotion.bind_mut().set_crouch_requested(value);}
 #[func] fn get_pending_jump(&self)->f64{self.native_locomotion.bind().get_pending_jump()}
 #[func] fn set_pending_jump(&mut self,value:f64){self.native_locomotion.bind_mut().set_pending_jump(value);}
 #[func] fn get_jump_count(&self)->i64{self.native_locomotion.bind().get_jump_count()}
 #[func] fn set_jump_count(&mut self,value:i64){self.native_locomotion.bind_mut().set_jump_count(value);}
 #[func] fn get_crouch_height(&self)->f64{self.native_locomotion.bind().get_crouch_height()}
 #[func] fn set_crouch_height(&mut self,value:f64){self.native_locomotion.bind_mut().set_crouch_height(value);}
 #[func] fn add_binding(action:StringName,event:Gd<InputEvent>){
  let mut input=InputMap::singleton();if !input.has_action(&action){input.add_action(&action);}if !input.action_has_event(&action,&event){input.action_add_event(&action,&event);}
 }
 #[func] fn bind_inputs(){crate::input_bindings_native::RKInputBindings::install(profile().get("controls").to::<VarDictionary>());}
 #[func] fn block_held_inputs(&mut self){
  self.blocked_actions.clear();let input=Input::singleton();
  for action in BLOCK_ACTIONS.into_iter().chain(ATTACK_ACTIONS){if input.is_action_pressed(action){self.blocked_actions.set(action,true);}}
 }
 #[func] fn action_strength_ready(&mut self,action:StringName)->f64{
  let input=Input::singleton();let key=action.to_string();
  if self.blocked_actions.contains_key(key.as_str()){
   if !input.is_action_pressed(&action){self.blocked_actions.remove(key.as_str());}return 0.;
  }
  input.get_action_strength(&action) as f64
 }
 #[func] fn action_ready(&mut self,action:StringName)->bool{self.action_strength_ready(action)>0.}
 #[func] fn resume_inputs(&mut self){self.fire_input_armed=false;self.pending_attack=0.;self.set_pending_jump(0.);self.clear_touch();self.block_held_inputs();self.enabled=true;}
 #[func] fn clear_touch(&mut self){self.touch_move=Vector2::ZERO;self.touch_fire=false;self.move_touch=-1;self.look_touch=-1;}
 #[func(gd_self)] fn setup(mut this:Gd<Self>){
  let mut rng=get!(this,rng);rng.randomize();
  this.set_collision_layer(2);this.set_collision_mask(1);this.set_floor_snap_length(0.28);
  let mut body=CollisionShape3D::new_alloc();body.set_name("PlayerCapsule");
  let mut capsule=CapsuleShape3D::new_gd();capsule.set_height(player::STANDING_HEIGHT as f32);capsule.set_radius(BODY_RADIUS);body.set_shape(&capsule);body.set_position(Vector3::UP*(player::STANDING_HEIGHT as f32*0.5+FOOT_CLEARANCE));this.add_child(&body);
  let mut clearance=CapsuleShape3D::new_gd();clearance.set_radius(BODY_RADIUS);clearance.set_height(player::STANDING_HEIGHT as f32);
  let mut pivot=Node3D::new_alloc();pivot.set_position(Vector3::UP*player::STANDING_EYE as f32);this.add_child(&pivot);
  let mut cam=Camera3D::new_alloc();cam.set_fov(80.);cam.set_near(0.07);pivot.add_child(&cam);cam.set_current(true);pivot.set_rotation(Vector3::new(get!(this,pitch) as f32,0.,0.));
  let mut p=profile();let id=p.get("equipped_weapon").to::<GString>();let level=p.get("weapons").to::<VarDictionary>().get_or_nil(&id);
  let stats=p.call("effective_weapon_stats",&[id.to_variant(),level]).to::<VarDictionary>();let suit=p.get("equipped_suit");let max_hp=p.call("effective_health",&[suit]).to::<i64>();
  let mut weapon=script("res://scripts/visuals.gd").call("weapon",&[cam.to_variant(),id.to_variant()]).to::<Gd<Node3D>>();
  let view=profile_view(&id.to_string());let home=view.get_or_nil("home").to::<Vector3>();
  weapon.set_scale(Vector3::ONE*num(&view,"scale") as f32);weapon.set_position(home);weapon.set_rotation(get!(this,view_rotation));
  {let mut s=this.bind_mut();s.body_collision=Some(body);s.stand_clearance=Some(clearance);s.pivot=Some(pivot);s.camera=Some(cam);s.weapon_id=id;s.stats=stats;s.max_hp=max_hp;s.hp=max_hp;s.ammo=integer(&s.stats,"mag");s.weapon_model=Some(weapon);s.view_profile=view.clone();s.view_home=home;}
  let primary=Self::grip_position(this.clone(),"GripPrimary".into(),Vector3::ZERO);
  Self::add_gloved_arm(this.clone(),primary,primary+Vector3::new(0.26,-0.44,0.35),"Primary".into());
  if view.contains_key("support"){
   let support=Self::grip_position(this.clone(),"GripSupport".into(),view.get_or_nil("support").to::<Vector3>());
   Self::add_gloved_arm(this,support,support+Vector3::new(-0.38,-0.46,0.31),"Support".into());
  }
 }
 #[func(gd_self)] fn grip_position(this:Gd<Self>,marker_name:GString,fallback:Vector3)->Vector3{
  let Some(weapon)=get!(this,weapon_model) else{return fallback;};
  let Some(marker)=weapon.find_child_ex(&marker_name).recursive(true).owned(false).done().and_then(|n|n.try_cast::<Node3D>().ok()) else{return fallback;};
  weapon.to_local(marker.get_global_position())
 }
 #[func(gd_self)] fn add_gloved_arm(this:Gd<Self>,grip:Vector3,elbow:Vector3,label:GString){
  let weapon=get!(this,weapon_model).unwrap();let glove=Color::from_rgb(0.12,0.15,0.15);
  let id=profile().get("equipped_suit").to::<GString>();let suits=script("res://scripts/rules.gd").get_script_constant_map().get_or_nil("SUITS").to::<VarDictionary>();
  let cloth=suits.get_or_nil(&id).to::<VarDictionary>().get_or_nil("color").to::<Color>();let wrist=grip.lerp(elbow,0.25);
  let mut hand=shape(&weapon,"sphere",grip,Vector3::new(0.17,0.18,0.23),glove,0.);hand.set_name(&GString::from(&format!("ViewGrip{label}")));hand.set_cast_shadows_setting(ShadowCastingSetting::OFF);
  let mut cuff=shape(&weapon,"sphere",wrist,Vector3::new(0.15,0.15,0.18),glove,0.);cuff.set_cast_shadows_setting(ShadowCastingSetting::OFF);
  let direction=elbow-wrist;let mut sleeve=shape(&weapon,"cylinder",(elbow+wrist)*0.5,Vector3::ONE,cloth,0.);
  sleeve.set_basis(Basis::from_quaternion(Quaternion::from_rotation_arc(Vector3::UP,direction.normalized_or_zero()))*Basis::from_scale(Vector3::new(0.19,direction.length()*0.5,0.19)));sleeve.set_cast_shadows_setting(ShadowCastingSetting::OFF);
 }
 #[func] fn queue_attack(&mut self){if self.enabled&&self.combat_enabled&&self.fire_input_armed&&self.reloading<=0.{self.pending_attack=0.10;}}
 #[func] fn queue_jump(&mut self){self.native_locomotion.bind_mut().queue_jump(self.enabled);}
 #[func(gd_self)] fn handle_touch(mut this:Gd<Self>,event:Gd<InputEvent>){
  if !get!(this,enabled)||!get!(this,touch_enabled){return;}
  if let Ok(touch)=event.clone().try_cast::<InputEventScreenTouch>(){
   let i=touch.get_index() as i64;let width=this.get_viewport().map_or(1280.,|v|v.get_visible_rect().size.x);let mut s=this.bind_mut();
   if touch.is_pressed()&&!touch.is_canceled(){
    if touch.get_position().x<width*0.46{if s.move_touch== -1{s.move_touch=i;s.move_origin=touch.get_position();}}
    else if s.look_touch== -1{s.look_touch=i;}
   }else{
    if i==s.move_touch{s.move_touch=-1;s.touch_move=Vector2::ZERO;}
    if i==s.look_touch{s.look_touch=-1;}
   }
  }else if let Ok(drag)=event.try_cast::<InputEventScreenDrag>(){
   let i=drag.get_index() as i64;
   if i==get!(this,move_touch){let origin=get!(this,move_origin);put!(this,touch_move,clamp_vec((drag.get_position()-origin)/90.));}
   else if i==get!(this,look_touch){Self::look(this,drag.get_relative(),0.0035*val(profile().get("sensitivity")));}
  }
 }
 #[func(gd_self)] fn look(mut this:Gd<Self>,relative:Vector2,scale_factor:f64){
  let mut r=this.get_rotation();r.y-=(relative.x as f64*scale_factor) as f32;this.set_rotation(r);
  let pitch=(get!(this,pitch)-relative.y as f64*scale_factor).clamp(-1.40,1.35);put!(this,pitch,pitch);
  if let Some(mut pivot)=get!(this,pivot){let mut r=pivot.get_rotation();r.x=pitch as f32;pivot.set_rotation(r);}
 }
 #[func] fn toggle_crouch(&mut self){self.native_locomotion.bind_mut().toggle(self.enabled);}
 #[func] fn is_crouching(&self)->bool{self.native_locomotion.bind().is_crouching()}
 #[func(gd_self)] fn can_stand(this:Gd<Self>)->bool{
  if get!(this,body_collision).is_none()||!this.is_inside_tree(){return false;}
  let height=this.bind().get_crouch_height();let extension=player::STANDING_HEIGHT-height;
  if extension<=0.005{return true;}
  let Some(mut clearance)=get!(this,stand_clearance) else{return false;};
  clearance.set_height(2.*BODY_RADIUS+extension as f32);
  let center_y=FOOT_CLEARANCE as f64+height-BODY_RADIUS as f64+extension*0.5;
  let mut q=PhysicsShapeQueryParameters3D::new_gd();q.set_shape(&clearance);q.set_transform(Transform3D::new(Basis::IDENTITY,this.get_global_position()+Vector3::UP*center_y as f32));q.set_collision_mask(this.get_collision_mask());q.set_exclude(&body_rid(&this));q.set_collide_with_areas(false);
  this.get_world_3d().and_then(|w|w.get_direct_space_state()).is_some_and(|mut s|s.intersect_shape_ex(&q).max_results(1).done().is_empty())
 }
 #[func(gd_self)] fn update_posture(this:Gd<Self>,delta:f64){
  let old=this.bind().get_crouch_height();let mut clear=true;let check={let s=this.bind();!s.get_crouch_requested()&&s.is_crouching()};
  if check{clear=Self::can_stand(this.clone());}
  let mut locomotion=get!(this,native_locomotion);let next=locomotion.bind_mut().posture(delta,clear);
  if (next-old).abs()<0.00001_f64.max(old.abs()*0.00001){return;}
  if let Some(mut body)=get!(this,body_collision){
   if let Some(mut cap)=body.get_shape().and_then(|s|s.try_cast::<CapsuleShape3D>().ok()){cap.set_height(next as f32);}
   let mut p=body.get_position();p.y=next as f32*0.5+FOOT_CLEARANCE;body.set_position(p);
  }
  if let Some(mut pivot)=get!(this,pivot){let mut p=pivot.get_position();p.y=locomotion.bind().eye() as f32;pivot.set_position(p);}
 }
 #[func(gd_self)] fn reload_weapon(mut this:Gd<Self>){
  let emit={let mut s=this.bind_mut();if s.enabled&&s.combat_enabled&&integer(&s.stats,"mag")>0&&s.ammo<integer(&s.stats,"mag")&&s.reloading<=0.{s.reloading=num(&s.stats,"reload");true}else{false}};
  if emit{this.emit_signal("weapon_changed",&[]);}
 }
 #[func(gd_self)] fn damage(mut this:Gd<Self>,amount:i64){
  if !get!(this,enabled)||!get!(this,combat_enabled){return;}
  if amount>0{let hp=player::health_after(get!(this,hp),amount,equipment("bite_resistance"));put!(this,hp,hp);}
  this.emit_signal("health_changed",&[]);if get!(this,hp)==0{this.emit_signal("defeated",&[]);}
 }
 #[func(gd_self)] fn ray(this:Gd<Self>,start:Vector3,end:Vector3)->VarDictionary{actual_ray(&this,start,end,5)}
 #[func(gd_self)] fn attack(mut this:Gd<Self>){
  if !get!(this,enabled)||!get!(this,combat_enabled)||get!(this,cooldown)>0.||get!(this,reloading)>0.{return;}
  let stats=get!(this,stats);let mag=integer(&stats,"mag");
  if mag>0&&get!(this,ammo)<=0{Self::reload_weapon(this);return;}
  {let mut s=this.bind_mut();if mag>0{s.ammo-=1;}s.cooldown=num(&stats,"cooldown");s.attack_anim=1.;}
  let kind=text(&stats,"type");let radius=if kind=="melee"{3.6}else if kind=="pulse"||kind=="grenade"{11.0}else{9.5};
  let mut noise=VarDictionary::new();noise.set("position",this.get_global_position());noise.set("radius",radius);noise.set("frame",Engine::singleton().get_physics_frames() as i64);this.set_meta("rk_rat_noise",&noise.to_variant());
  let camera=camera(&this);let start=camera.get_global_position();let forward=-camera.get_global_basis().col_c();
  if kind=="melee"{
   let mut candidates:Vec<(Gd<RKRat>,f32,f32,Vector3,Vector3)>=Vec::new();
   let limit=num(&stats,"range")+0.35;let arc=stats.get("arc_cos").map_or(0.68,val);
   for rat in rats(&this){
    let aim=rat_center(&rat)-start;let dir=aim.normalized_or_zero();let angle=dir.dot(forward);
    if aim.length() as f64<=limit&&angle as f64>arc{
     let hit=actual_ray(&this,start,start+aim,5);
     if same(&rat,&collider(&hit)){
      let p=hit.get_or_nil("position").to::<Vector3>();
      if !stats.contains_key("max_targets"){Self::apply_weapon_hit(this.clone(),rat,integer(&stats,"damage"),p,dir);}
      else{candidates.push((rat,aim.length_squared(),angle,p,dir));}
     }
    }
   }
   let clustered=stats.contains_key("cluster_radius");
   candidates.sort_by(|a,b|if clustered&&(a.2-b.2).abs()>0.005{b.2.total_cmp(&a.2)}else{a.1.total_cmp(&b.1)});
   let primary=candidates.first().map_or(Vector3::ZERO,|e|e.0.get_global_position());let mut hits=0;
   for (rat,_,_,point,direction) in candidates{
    if hits>=integer(&stats,"max_targets"){break;}
    if alive(&rat){
     if clustered&&rat.get_global_position().distance_to(primary) as f64>num(&stats,"cluster_radius"){continue;}
     let dmg=int(rat.get("hp")).min(integer(&stats,"damage"));Self::apply_weapon_hit(this.clone(),rat,dmg,point,direction);hits+=1;
    }
   }
  }else if kind=="pulse"{Self::emit_virtual_pulse(this.clone(),start,forward);}
  else if kind=="grenade"{Self::launch_virtual_grenade(this.clone(),start,forward);}
  else{
   let pellets=stats.get("pellets").map_or(if kind=="spread"{5}else{1},int);
   let mut rng=get!(this,rng);
   for i in 0..pellets{
    let mut direction=forward;
    if i>0{let spread=if kind=="burst"{0.025}else{0.075};direction=(forward+camera.get_global_basis().col_a()*rng.randf_range(-spread,spread)+camera.get_global_basis().col_b()*rng.randf_range(-spread,spread)).normalized_or_zero();}
    let hit=actual_ray(&this,start,start+direction*num(&stats,"range") as f32,5);
    if let Some(rat)=collider(&hit){Self::apply_weapon_hit(this.clone(),rat,integer(&stats,"damage"),hit.get_or_nil("position").to::<Vector3>(),direction);}
   }
  }
  this.emit_signal("weapon_changed",&[]);
 }
 #[func(gd_self)] fn apply_weapon_hit(mut this:Gd<Self>,mut rat:Gd<RKRat>,damage:i64,point:Vector3,direction:Vector3){
  let was_alive=alive(&rat);rat.call("hit",&[damage.to_variant(),get!(this,weapon_id).to_variant(),point.to_variant(),direction.to_variant()]);
  if was_alive&&!alive(&rat){this.bind_mut().personal_kills+=1;}
  let stats=get!(this,stats);
  if alive(&rat)&&stats.contains_key("hold"){let hold=num(&stats,"hold")*if rat.get("species").to::<GString>().to_string()=="tank"{0.6}else{1.};rat.call("hold",&[hold.to_variant()]);}
 }
 #[func(gd_self)] fn emit_virtual_pulse(this:Gd<Self>,start:Vector3,forward:Vector3){
  let end=start+forward*num(&get!(this,stats),"range") as f32;let contact=actual_ray(&this,start,end,5);let point=contact.get_or_nil("position").try_to::<Vector3>().unwrap_or(end);
  Self::apply_virtual_area(this,point,point-forward*0.025,contact.get_or_nil("collider"));
 }
 #[func(gd_self)] fn launch_virtual_grenade(mut this:Gd<Self>,start:Vector3,forward:Vector3){
  let Some(parent)=this.get_parent().and_then(|n|n.try_cast::<Node3D>().ok()) else{return;};
  let mut orb=shape(&parent,"sphere",Vector3::ZERO,Vector3::new(0.16,0.16,0.16),Color::from_rgb(1.,0.45,0.12),1.8);orb.set_name("RKNovaOrb");orb.set_cast_shadows_setting(ShadowCastingSetting::OFF);orb.set_global_position(start+forward*0.18);
  let mut f=VarDictionary::new();f.set("node",&orb);f.set("velocity",forward*14.);f.set("remaining",1.35);this.bind_mut().virtual_grenades.push(&f);
 }
 #[func(gd_self)] fn update_virtual_grenades(mut this:Gd<Self>,delta:f64){
  let list=get!(this,virtual_grenades);
  for i in (0..list.len()).rev(){
   let mut f=list.at(i);let orb=f.get_or_nil("node").try_to::<Gd<Node3D>>().ok().filter(|o|o.is_instance_valid());
   let Some(mut orb)=orb else{this.bind_mut().virtual_grenades.remove(i);continue;};
   if !get!(this,combat_enabled){orb.queue_free();this.bind_mut().virtual_grenades.remove(i);continue;}
   let start=orb.get_global_position();let velocity=f.get_or_nil("velocity").to::<Vector3>()+Vector3::DOWN*4.*delta as f32;f.set("velocity",velocity);
   let end=start+velocity*delta as f32;let hit=actual_ray(&this,start,end,5);let remaining=num(&f,"remaining")-delta;f.set("remaining",remaining);
   if !hit.is_empty()||remaining<=0.{
    let point=hit.get_or_nil("position").try_to::<Vector3>().unwrap_or(end);Self::apply_virtual_area(this.clone(),point,point-velocity.normalized_or_zero()*0.035,hit.get_or_nil("collider"));orb.queue_free();this.bind_mut().virtual_grenades.remove(i);
   }else{orb.set_global_position(end);this.bind_mut().virtual_grenades.set(i,&f);}
  }
 }
 #[func(gd_self)] fn apply_virtual_area(this:Gd<Self>,point:Vector3,source:Vector3,direct:Variant){
  let stats=get!(this,stats);let radius=num(&stats,"area_radius") as f32;let direct=direct.try_to::<Gd<RKRat>>().ok();let mut targets=Vec::<(f32,Gd<RKRat>)>::new();
  for rat in rats(&this){let center=rat_center(&rat);let d2=center.distance_squared_to(point);let contacted=same(&rat,&direct);
   if !contacted&&d2>radius*radius{continue;}
   if contacted||actual_ray(&this,source,center,1).is_empty(){targets.push((if contacted{-1.}else{d2},rat));}
  }
  targets.sort_by(|a,b|a.0.total_cmp(&b.0));
  for (_,rat) in targets.into_iter().take(integer(&stats,"max_targets").max(0) as usize){
   if alive(&rat){let dmg=int(rat.get("hp")).min(integer(&stats,"damage"));let center=rat_center(&rat);let dir=(rat.get_global_position()-point).normalized_or_zero();Self::apply_weapon_hit(this.clone(),rat,dmg,center,dir);}
  }
  Self::show_virtual_pulse(this,point,radius as f64);
 }
 #[func] fn pulse_sound()->Gd<AudioStreamWav>{
  let cache="rk_player_pulse_audio";
  if let Some(r)=root(){if r.has_meta(cache){if let Ok(sound)=r.get_meta(cache).try_to::<Gd<AudioStreamWav>>(){return sound;}}}
  let rate=22050;let count=(rate as f64*0.20) as usize;let mut data=Vec::with_capacity(count*2);
  for i in 0..count{
   let t=i as f64/rate as f64;let envelope=(t*130.).min(1.)*(-t*22.).exp();let phase=std::f64::consts::TAU*(430.*t+1600.*t*t);let sample=(phase.sin()+(phase*1.61).sin()*0.26)*envelope*0.30;let s=(sample*32767.).round().clamp(-32767.,32767.) as i16;data.extend_from_slice(&s.to_le_bytes());
  }
  let mut stream=AudioStreamWav::new_gd();stream.set_format(Format::FORMAT_16_BITS);stream.set_mix_rate(rate);stream.set_stereo(false);stream.set_data(&PackedByteArray::from(data));
  if let Some(mut r)=root(){r.set_meta(cache,&stream.to_variant());}stream
 }
 #[func(gd_self)] fn show_virtual_pulse(this:Gd<Self>,point:Vector3,radius:f64){
  let Some(mut parent)=this.get_parent() else{return;};let mut fx=MeshInstance3D::new_alloc();fx.set_name("RKVirtualPulse");
  let mut ring=TorusMesh::new_gd();ring.set_inner_radius(0.82);ring.set_outer_radius(1.);ring.set_rings(24);ring.set_ring_segments(8);fx.set_mesh(&ring);
  let mut mat=StandardMaterial3D::new_gd();mat.set_transparency(Transparency::ALPHA);mat.set_shading_mode(ShadingMode::UNSHADED);
  let id=get!(this,weapon_id).to_string();let color=if ["cryo_projector","nova_launcher"].contains(&id.as_str()){let mut c=get!(this,stats).get_or_nil("color").to::<Color>();c.a=0.65;c}else{Color::from_rgba(0.22,0.93,1.,0.65)};
  mat.set_albedo(color);fx.set_material_override(&mat);fx.set_cast_shadows_setting(ShadowCastingSetting::OFF);parent.add_child(&fx);fx.set_global_position(point);fx.set_scale(Vector3::ONE*0.15);
  let mut sound=AudioStreamPlayer3D::new_alloc();sound.set_stream(&Self::pulse_sound());sound.set_volume_db(-12.);fx.add_child(&sound);sound.play();
  if let Some(mut tw)=fx.create_tween(){tw.set_parallel();tw.tween_property(&fx,"scale",&(Vector3::ONE*radius as f32).to_variant(),0.28);tw.tween_property(&mat,"albedo_color:a",&0.0_f64.to_variant(),0.32);if let Some(mut chained)=tw.chain(){chained.tween_callback(&fx.callable("queue_free"));}}
 }
 #[func(gd_self)] fn suspend(mut this:Gd<Self>){
  {let mut s=this.bind_mut();s.set_pending_jump(0.);s.enabled=false;s.fire_input_armed=false;s.pending_attack=0.;s.clear_touch();s.block_held_inputs();}
  this.set_velocity(Vector3::ZERO);
 }
}
fn int(v:Variant)->i64{v.try_to::<i64>().unwrap_or_else(|_|val(v) as i64)}
#[godot_api]
impl ICharacterBody3D for RKPlayer{
 #[func(gd_self)] fn input(mut this:Gd<Self>,event:Gd<InputEvent>){
  if !get!(this,enabled){return;}
  if !event.is_echo()&&event.is_action_pressed("rk_jump")&&!get!(this,blocked_actions).contains_key("rk_jump"){
   this.bind_mut().queue_jump();if let Some(mut v)=this.get_viewport(){v.set_input_as_handled();}return;
  }
  if !event.is_echo()&&event.is_action_pressed("rk_crouch"){
   if !get!(this,blocked_actions).contains_key("rk_crouch"){this.bind_mut().toggle_crouch();}
   if let Some(mut v)=this.get_viewport(){v.set_input_as_handled();}return;
  }
  if let Ok(motion)=event.clone().try_cast::<InputEventMouseMotion>(){
   if !get!(this,touch_enabled)&&Input::singleton().get_mouse_mode()==MouseMode::CAPTURED{
    Self::look(this.clone(),motion.get_relative(),0.0022*val(profile().get("sensitivity")));if let Some(mut v)=this.get_viewport(){v.set_input_as_handled();}return;
   }
  }
  let mouse=event.clone().try_cast::<InputEventMouseButton>().is_ok();
  if !event.is_echo()&&!(mouse&&(get!(this,touch_enabled)||event.get_device()== -1)){
   for action in ATTACK_ACTIONS{if !get!(this,blocked_actions).contains_key(action)&&event.is_action_pressed(action){this.bind_mut().queue_attack();break;}}
  }
 }
 #[func(gd_self)] fn physics_process(mut this:Gd<Self>,delta:f64){
  if !get!(this,enabled){this.set_velocity(Vector3::ZERO);return;}
  {let mut s=this.bind_mut();for action in s.blocked_actions.keys_array().iter_shared(){if !Input::singleton().is_action_pressed(&StringName::from(&action.to::<GString>())){s.blocked_actions.remove(&action);}}}
  Self::update_virtual_grenades(this.clone(),delta);
  let (mut move_vector,stick,aim)={let mut s=this.bind_mut();
   let v=clamp_vec(Vector2::new((s.action_ready("rk_right".into()) as i32-s.action_ready("rk_left".into()) as i32) as f32,(s.action_ready("rk_back".into()) as i32-s.action_ready("rk_forward".into()) as i32) as f32));
   let stick=Vector2::new((s.action_strength_ready("rk_pad_right".into())-s.action_strength_ready("rk_pad_left".into())) as f32,(s.action_strength_ready("rk_pad_down".into())-s.action_strength_ready("rk_pad_up".into())) as f32);
   let aim=Vector2::new((s.action_strength_ready("rk_aim_right".into())-s.action_strength_ready("rk_aim_left".into())) as f32,(s.action_strength_ready("rk_aim_down".into())-s.action_strength_ready("rk_aim_up".into())) as f32);(v,stick,aim)
  };
  if stick.length()>0.{move_vector=clamp_vec(stick);}
  if aim.length()>0.{Self::look(this.clone(),clamp_vec(aim),delta*2.4*val(profile().get("sensitivity")));}
  if get!(this,touch_enabled)&&get!(this,touch_move).length()>0.06{move_vector=get!(this,touch_move);}
  Self::update_posture(this.clone(),delta);
  let sprint=this.bind_mut().action_ready("rk_sprint".into());let mut locomotion=get!(this,native_locomotion);
  let step=locomotion.bind_mut().step(this.get_transform().basis,move_vector,sprint,this.is_on_floor(),this.get_velocity().y as f64,delta,equipment("mobility"),get!(this,cargo_speed_factor),equipment("crouch_training"));
  let pace=num(&step,"pace");this.set_velocity(step.get_or_nil("velocity").to::<Vector3>());this.move_and_slide();
  let desired=if this.get_global_position().y< -1.60{2}else{1};
  if desired!=get!(this,visual_floor_layer){put!(this,visual_floor_layer,desired);layers(&camera(&this).upcast(),desired as u32);}
  let real=this.get_real_velocity();let amount=(Vector2::new(real.x,real.z).length() as f64/pace).clamp(0.,1.);
  {let mut s=this.bind_mut();s.gait+=delta*amount*9.;s.cooldown=(s.cooldown-delta).max(0.);s.attack_anim=(s.attack_anim-delta/num(&s.view_profile,"duration").min(num(&s.stats,"cooldown")*0.90).max(0.10)).max(0.);}
  let mut reload=false;let mut changed=false;
  {let mut s=this.bind_mut();if s.reloading>0.{s.reloading-=delta;if s.reloading<=0.{s.ammo=integer(&s.stats,"mag");changed=true;}}else if s.action_ready("rk_reload".into())&&Input::singleton().is_action_just_pressed("rk_reload"){reload=true;}}
  if changed{this.emit_signal("weapon_changed",&[]);}else if reload{Self::reload_weapon(this.clone());}
  let trap=this.bind_mut().action_ready("rk_trap".into())&&Input::singleton().is_action_just_pressed("rk_trap");if trap{this.emit_signal("trap_requested",&[]);}
  let cycle=this.bind_mut().action_ready("rk_trap_next".into())&&Input::singleton().is_action_just_pressed("rk_trap_next");if cycle{this.emit_signal("trap_cycle_requested",&[]);}
  let fire_held={let mut s=this.bind_mut();let mut held=s.touch_enabled&&s.touch_fire;
   if !s.fire_input_armed{s.fire_input_armed=true;s.pending_attack=0.;for action in ATTACK_ACTIONS{if Input::singleton().is_action_pressed(action){s.blocked_actions.set(action,true);}}held=false;}
   for action in ATTACK_ACTIONS{let pressed=s.action_ready(action.into());if action!="rk_mouse_attack"||!s.touch_enabled{held|=pressed;}}held
  };
  let should_attack={let s=this.bind();(fire_held||s.pending_attack>0.)&&s.cooldown<=0.&&s.reloading<=0.};
  if should_attack{Self::attack(this.clone());put!(this,pending_attack,0.);}
  else{let mut s=this.bind_mut();s.pending_attack=(s.pending_attack-delta).max(0.);}
  let (target,pose)={let s=this.bind();let firing=fire_held||s.attack_anim>0.;let bob=if firing{0.008}else{0.016};
   let base=s.view_home+Vector3::new(((s.gait*0.5).sin()*0.008*amount) as f32,(s.gait.sin()*bob*amount) as f32,0.);
   let reload_curve=if s.reloading>0.{(std::f64::consts::PI*(s.reloading/num(&s.stats,"reload").max(0.01)).clamp(0.,1.)).sin()}else{0.};
   let motion=if eq_type(&s.stats,"melee"){(s.attack_anim*std::f64::consts::PI*0.5).sin()}else{s.attack_anim*s.attack_anim};
   let target=base+Vector3::new(0.,(-reload_curve*num(&s.view_profile,"reload_drop")) as f32,(motion*num(&s.view_profile,"kick")) as f32);
   let pose=s.view_rotation+Vector3::new((motion*num(&s.view_profile,"pitch")-reload_curve*0.32) as f32,(motion*num(&s.view_profile,"yaw")) as f32,(motion*num(&s.view_profile,"roll")-move_vector.x as f64*0.025*amount+reload_curve*0.10) as f32);(target,pose)
  };
  if let Some(mut weapon)=get!(this,weapon_model){let smoothing=(1.-(-delta*27.).exp()) as f32;let position=weapon.get_position().lerp(target,smoothing);let rotation=weapon.get_rotation().lerp(pose,smoothing);weapon.set_position(position);weapon.set_rotation(rotation);}
 }
}
