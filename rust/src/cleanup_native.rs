//! Native runtime manifest, collection, floor cargo and assisted logistics.
//! Existing game-only visual effects and the exact durable cargo checkpoint
//! remain independent of presentation. No credit before confirmed delivery.
use crate::{RKRustCore, rules_native::RKRules, collector::RKCollectorRobot, transport::RKLogisticsAssistant, logistics_navigation::RKLogisticsNavigation, rat_body::RKRat};
use godot::classes::{Node3D, Node, INode3D, ResourceLoader, Script, Camera3D, CharacterBody3D, PhysicsBody3D, CollisionShape3D, SphereShape3D, BoxShape3D, Shape3D, PhysicsRayQueryParameters3D, PhysicsShapeQueryParameters3D, PhysicsDirectSpaceState3D, VisualInstance3D, MeshInstance3D, Engine};
use godot::prelude::*;
use godot::obj::InstanceId;
use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use std::f32::consts::PI;
macro_rules! get{($t:ident,$f:ident)=>{{let s=$t.bind();s.$f.clone()}}}
macro_rules! put{($t:ident,$f:ident,$x:expr)=>{{let value=$x;$t.bind_mut().$f=value;}}}
macro_rules! d{($($k:literal:$v:expr),* $(,)?)=>{{let mut x=VarDictionary::new();$(x.set($k,&($v).to_variant());)*x}}}
fn n(v:Variant)->f64{v.try_to::<f64>().or_else(|_|v.try_to::<i64>().map(|v|v as f64)).unwrap_or(0.)}
fn i(v:Variant)->i64{v.try_to::<i64>().unwrap_or_else(|_|n(v) as i64)}
fn b(v:Variant)->bool{v.try_to::<bool>().unwrap_or(false)}
fn s(v:Variant)->String{v.try_to::<GString>().unwrap_or_default().to_string()}
fn state(d:&VarDictionary)->String{s(d.get_or_nil("state"))}
fn pos(d:&VarDictionary)->Vector3{d.get_or_nil("position").try_to::<Vector3>().unwrap_or(Vector3::INF)}
fn id<T:GodotClass>(o:&Gd<T>)->i64{o.instance_id().to_i64()}
fn entry(d:&VarDictionary,key:i64)->VarDictionary{d.get_or_nil(key).try_to::<VarDictionary>().unwrap_or_default()}
fn node(v:Variant)->Option<Gd<Node3D>>{v.try_to::<Gd<Node3D>>().ok().filter(|n|n.is_instance_valid())}
fn object_at(id:i64)->Option<Gd<Node3D>>{Gd::<Node3D>::try_from_instance_id(InstanceId::try_from_i64(id)?).ok().filter(|n|n.is_instance_valid())}
fn valid<T:GodotClass>(o:Option<Gd<T>>)->Option<Gd<T>>{o.filter(|n|n.is_instance_valid())}
fn script(path:&str)->Gd<Script>{ResourceLoader::singleton().load(path).expect("RK script").cast()}
fn profile(this:&Gd<RKCleanup>)->Gd<Node>{this.get_tree().get_root().unwrap().get_node_or_null("Profile").unwrap()}
fn equip(this:&Gd<RKCleanup>,key:&str)->f64{n(profile(this).call("equipment_value",&[key.to_variant()]))}
fn shape(parent:&Gd<Node3D>,kind:&str,at:Vector3,size:Vector3,color:Color,rotation:Vector3)->Gd<MeshInstance3D>{
 crate::visuals_native::visual_object().call("shape",&[parent.to_variant(),kind.to_variant(),at.to_variant(),size.to_variant(),color.to_variant(),rotation.to_variant()]).to::<Gd<MeshInstance3D>>()
}
fn color(r:f32,g:f32,b:f32)->Color{Color::from_rgb(r,g,b)}
fn v(x:f32,y:f32,z:f32)->Vector3{Vector3::new(x,y,z)}
fn visuals(p:&Gd<Node3D>)->Array<Gd<Node>>{p.find_children_ex("*").type_("VisualInstance3D").recursive(true).owned(false).done()}
fn set_layers(nodes:&Array<Gd<Node>>,layer:i64){for view in nodes.iter_shared(){if view.is_instance_valid(){if let Ok(mut v)=view.try_cast::<VisualInstance3D>(){v.set_layer_mask(layer as u32);}}}}
fn layer(p:Vector3)->i64{if p.y< -1.60{2}else{1}}
fn camera(p:&Gd<Node3D>)->Option<Gd<Camera3D>>{valid(p.get("camera").try_to::<Gd<Camera3D>>().ok())}
fn space(this:&Gd<RKCleanup>)->Gd<PhysicsDirectSpaceState3D>{this.get_world_3d().unwrap().get_direct_space_state().unwrap()}
fn ray(this:&Gd<RKCleanup>,a:Vector3,z:Vector3,mask:u32,player:Option<&Gd<Node3D>>)->VarDictionary{
 let mut excludes=Array::<Rid>::new();if let Some(p)=player{if let Ok(body)=p.clone().try_cast::<PhysicsBody3D>(){excludes.push(body.get_rid());}}
 let Some(q)=PhysicsRayQueryParameters3D::create_ex(a,z).collision_mask(mask).exclude(&excludes).done()else{return VarDictionary::new();};
 space(this).intersect_ray(&q)
}
fn shape_clear(this:&Gd<RKCleanup>,shape:&Gd<Shape3D>,p:Vector3,mask:u32)->bool{
 let mut q=PhysicsShapeQueryParameters3D::new_gd();q.set_shape(shape);q.set_transform(Transform3D::new(Basis::IDENTITY,p));q.set_collision_mask(mask);space(this).intersect_shape_ex(&q).max_results(1).done().is_empty()
}
fn sphere(radius:f32)->Gd<SphereShape3D>{let mut s=SphereShape3D::new_gd();s.set_radius(radius);s}
fn floor_clear(this:&Gd<RKCleanup>,p:Vector3,r:f64)->bool{get!(this,stage).is_some_and(|mut h|b(h.call("clear_floor_item",&[p.to_variant(),r.to_variant(),true.to_variant()])))}
fn support(this:&Gd<RKCleanup>,p:Vector3,y:f32,fallback:Vector3)->Vector3{get!(this,stage).map_or(Vector3::INF,|mut h|h.call("ground_support",&[p.to_variant(),(y as f64).to_variant(),fallback.to_variant()]).to::<Vector3>())}
fn vehicle_call(this:&Gd<RKCleanup>,method:&str,args:&[Variant])->Variant{valid(get!(this,vehicle)).map_or(Variant::nil(),|mut v|v.call(method,args))}
fn free(this:&Gd<RKCleanup>)->i64{i(vehicle_call(this,"free_bags",&[]))}
fn parked(this:&Gd<RKCleanup>)->bool{valid(get!(this,vehicle)).is_some_and(|v|s(v.get("state"))=="parked")}
fn parked_member(workers:&Array<Gd<Node3D>>,who:&Gd<Node3D>)->bool{workers.iter_shared().any(|w|w.is_instance_valid()&&w==*who)}
fn species(id:&str)->VarDictionary{RKRules::species().get_or_nil(id).to::<VarDictionary>()}
fn notice(this:&mut Gd<RKCleanup>,text:&str){this.emit_signal("notice",&[text.to_variant()]);}
fn changed(this:&mut Gd<RKCleanup>){this.emit_signal("changed",&[]);}
#[derive(GodotClass)]
#[class(base=Node3D,init)]
pub struct RKCleanup {
 base:Base<Node3D>,
 #[var] #[init(val=12)] capacity:i64,
 #[var] flying:VarDictionary,
 #[var] records:VarDictionary,
 #[var] bags:VarDictionary,
 #[var] hand:Array<i64>,
 #[var(get=get_carried,no_set)] carried:i64,
 #[var] #[init(val=1)] carry_limit:i64,
 #[var] #[init(val=2.5)] reach:f64,
 #[var] assistant:Option<Gd<Node3D>>,
 #[var] collector:Option<Gd<Node3D>>,
 #[var] assistants:Array<Gd<Node3D>>,
 #[var] collectors:Array<Gd<Node3D>>,
 #[var] helper_navigation:Option<Gd<RKLogisticsNavigation>>,
 #[var] bag_claims:VarDictionary,
 #[var] corpse_claims:VarDictionary,
 #[var] combat_claims:VarDictionary,
 #[var] claim_motion:VarDictionary,
 #[var] assisted_bags:i64,
 #[var] #[init(val=1)] next_bag:i64,
 #[var] delivered:i64,
 #[var] delivered_reward:f64,
 #[var] mission_id:i64,
 #[var] player:Option<Gd<Node3D>>,
 #[var] stage:Option<Gd<Node3D>>,
 #[var] vehicle:Option<Gd<Node3D>>,
 #[var] effects:Option<Gd<Node3D>>,
 #[var] carrying_visual:Option<Gd<Node3D>>,
}
#[godot_api]
impl RKCleanup {
 #[constant] const BAG_MAX:i64=12;
 #[signal] fn changed();
 #[signal] fn notice(text:GString);
 #[func] fn volume()->VarDictionary{d!{"mouse":1_i64,"common":2_i64,"fast":2_i64,"gold":2_i64,"mutant":4_i64,"radio":4_i64,"tank":6_i64}}
 #[func] fn get_carried(&self)->i64{self.hand.back().unwrap_or(0)}
 #[func(gd_self)] fn configure(mut this:Gd<Self>,mut who:Gd<Node3D>,house:Gd<Node3D>,session:i64){
  let capacity=equip(&this,"bag") as i64;let carry_limit=(equip(&this,"carry") as i64).clamp(1,5);let reach=equip(&this,"reach");
  let mut fx=script("res://scripts/rat_damage_fx.gd").call("new",&[]).to::<Gd<Node3D>>();
  {let mut a=this.bind_mut();a.player=Some(who.clone());a.stage=Some(house.clone());a.mission_id=session;a.capacity=capacity;a.carry_limit=carry_limit;a.reach=reach;a.effects=Some(fx.clone());}
  who.set("cargo_speed_factor",&1.0.to_variant());this.add_child(&fx);fx.call("prepare_receivers",&[house.to_variant()]);
 }
 #[func(gd_self)] fn register_death(mut this:Gd<Self>,mut rat:Gd<RKRat>,reward:f64)->bool{
  let rid=id(&rat);let mut records=get!(this,records);if records.contains_key(rid){return false;}
  rat.set("retained",&true.to_variant());let p=rat.get_global_position()+Vector3::UP*0.045;rat.set_global_position(p);
  let mut fx=get!(this,effects).unwrap();let stain=fx.call("death",&[rat.to_variant(),rid.to_variant(),p.to_variant()]);
  let kind=s(rat.get("species"));let impact=rat.get("last_impact").to::<VarDictionary>();let source=impact.get("source").unwrap_or("generic".to_variant());
  let burst=rat.has_meta("rk_total_burst")&&b(rat.get_meta("rk_total_burst"));
  records.set(rid,&d!{"species":kind.as_str(),"reward":reward,"volume":i(Self::volume().get_or_nil(kind.as_str())),"state":"floor","rat":rat,"stain":stain,"position":p,"source":source,"total_burst":burst});
  Self::reduce_floor_detail(this.clone());changed(&mut this);true
 }
 #[func(gd_self)] fn reduce_floor_detail(mut this:Gd<Self>){
  let records=get!(this,records);let budget=[65,120,200][(i(profile(&this).get("quality"))).clamp(0,2) as usize];
  let detailed=records.iter_shared().filter(|(_,r)|{let r=r.to::<VarDictionary>();state(&r)=="floor"&&r.get_or_nil("rat").try_to::<Gd<RKRat>>().ok().is_some_and(|r|r.is_instance_valid())}).count();
  if detailed<=budget{return;}
  for (rid,rec) in records.iter_shared(){let mut rec=rec.to::<VarDictionary>();if state(&rec)!="floor"{continue;}let Some(mut rat)=valid(rec.get_or_nil("rat").try_to::<Gd<RKRat>>().ok())else{continue;};
   let p=pos(&rec);let mut proxy=Node3D::new_alloc();this.add_child(&proxy);proxy.set_global_position(p);proxy.set_rotation(v(0.,rat.get_rotation().y,0.));
   let data=species(&s(rec.get_or_nil("species")));let h=n(data.get_or_nil("size")) as f32;let col=data.get_or_nil("color").to::<Color>();
   shape(&proxy,"sphere",v(0.,0.09,0.)*h,v(0.42,0.20,0.70)*h,col,Vector3::ZERO);
   shape(&proxy,"sphere",v(0.025,0.08,-0.36)*h,v(0.22,0.15,0.34)*h,col.darkened(0.15),Vector3::ZERO);
   if b(rec.get_or_nil("total_burst"))&&s(rec.get_or_nil("source"))!="pistol"{shape(&proxy,"sphere",v(0.28,0.06,0.)*h,v(0.16,0.13,0.19)*h,color(0.38,0.11,0.12),v(0.,0.4,0.));}
   else{shape(&proxy,"cylinder",v(0.04,0.04,0.48)*h,v(0.052,0.44,0.052)*h,color(0.34,0.24,0.21),v(PI/2.,0.,-0.24)).set_cast_shadows_setting(ShadowCastingSetting::OFF);}
   get!(this,effects).unwrap().call("remove_owner",&[rid]);rec.set("stain",&Variant::nil());set_layers(&visuals(&proxy),layer(p));rat.queue_free();rec.set("rat",&proxy);return;
  }
 }
 #[func(gd_self)] fn visible_reachable(this:Gd<Self>,point:Vector3)->bool{
  let Some(player)=valid(get!(this,player))else{return false;};if !b(player.get("enabled")){return false;}
  let offset=point-player.get_global_position();if offset.length()>get!(this,reach) as f32||offset.y.abs()>1.45{return false;}
  let origin=player.get_global_position()+Vector3::UP*0.65;let dest=point+Vector3::UP*0.25;
  if ray(&this,origin,dest,1,Some(&player)).is_empty(){return true;}
  offset.y>0.42&&camera(&player).is_some_and(|cam|ray(&this,cam.get_global_position(),dest,1,Some(&player)).is_empty())
 }
 #[func] fn _ray_volume(&self,origin:Vector3,direction:Vector3,center:Vector3,radii:Vector3)->f64{ray_volume(origin,direction,center,radii)}
 #[func(gd_self)] fn aimed_item(this:Gd<Self>)->VarDictionary{
  let Some(p)=valid(get!(this,player))else{return VarDictionary::new();};let (bags,records,reach)=(get!(this,bags),get!(this,records),get!(this,reach) as f32);
  if !b(p.get("enabled"))||(bags.is_empty()&&records.is_empty()){return VarDictionary::new();}
  let Some(cam)=camera(&p)else{return VarDictionary::new();};let at=p.get_global_position();let origin=cam.get_global_position();let direction=-cam.get_global_basis().col_c();
  let hit=ray(&this,origin,origin+direction*(reach+0.6),5,Some(&p));let mut best=if hit.is_empty(){(reach+0.6) as f64}else{(origin.distance_to(pos(&hit))+0.02) as f64};
  let mut selected=VarDictionary::new();
  for (key,bag) in bags.iter_shared(){let bag=bag.to::<VarDictionary>();let pt=pos(&bag);if state(&bag)!="floor"||at.distance_to(pt)>reach||(at.y-pt.y).abs()>1.45{continue;}
   let t=ray_volume(origin,direction,pt+Vector3::UP*0.27,v(0.27,0.30,0.24));if t<best{best=t;selected=d!{"kind":"pickup","id":key};}}
  for (key,rec) in records.iter_shared(){let rec=rec.to::<VarDictionary>();let pt=pos(&rec);if state(&rec)!="floor"||at.distance_to(pt)>reach||(at.y-pt.y).abs()>1.45{continue;}
   let h=n(species(&s(rec.get_or_nil("species"))).get_or_nil("size")) as f32;let t=ray_volume(origin,direction,pt+Vector3::UP*0.13*h,v(0.30,0.22,0.55)*h);if t<best{best=t;selected=d!{"kind":"collect","id":key};}}
  selected
 }
 #[func(gd_self)] fn nearby_corpse(this:Gd<Self>)->i64{let d=Self::aimed_item(this);if s(d.get_or_nil("kind"))=="collect"{i(d.get_or_nil("id"))}else{0}}
 #[func(gd_self)] fn nearby_bag(this:Gd<Self>)->i64{let d=Self::aimed_item(this);if s(d.get_or_nil("kind"))=="pickup"{i(d.get_or_nil("id"))}else{0}}
 #[func] fn bag_mesh(&self,parent:Gd<Node3D>)->Gd<Node3D>{bag_mesh(parent)}
 #[func(gd_self)] fn shared_navigation(mut this:Gd<Self>)->Gd<RKLogisticsNavigation>{
  if let Some(nav)=get!(this,helper_navigation){return nav;}let mut nav=RKLogisticsNavigation::new_gd();nav.bind_mut().configure(get!(this,stage).unwrap());nav.call("configure_parking",&[get!(this,vehicle).unwrap().to_variant()]);put!(this,helper_navigation,Some(nav.clone()));nav
 }
 #[func(gd_self)] fn start_assistant(mut this:Gd<Self>,#[opt(default=0)] slot:i64,#[opt(default=-1)] tier:i64){
  let tier=if tier<0{if slot==0{equip(&this,"assistant") as i64}else{0}}else{tier};
  if tier<=0||!(0..=2).contains(&slot)||get!(this,assistants).iter_shared().any(|w|i(w.get("slot"))==slot){return;}
  let mut worker=RKLogisticsAssistant::new_alloc();this.add_child(&worker);let w=worker.clone().upcast::<Node3D>();this.bind_mut().assistants.push(&w);
  let nav=Self::shared_navigation(this.clone());worker.call("setup",&[this.to_variant(),get!(this,stage).unwrap().to_variant(),get!(this,vehicle).unwrap().to_variant(),tier.to_variant(),nav.to_variant(),slot.to_variant()]);
  if valid(get!(this,assistant)).is_none(){put!(this,assistant,Some(w));}
 }
 #[func(gd_self)] fn start_collector(mut this:Gd<Self>,#[opt(default=0)] slot:i64,#[opt(default=-1)] tier:i64){
  let tier=if tier<0{if slot==0{equip(&this,"collector") as i64}else{0}}else{tier};if tier<=0||!(0..=2).contains(&slot)||get!(this,collectors).iter_shared().any(|w|i(w.get("slot"))==slot){return;}
  let mut worker=RKCollectorRobot::new_alloc();this.add_child(&worker);let w=worker.clone().upcast::<Node3D>();this.bind_mut().collectors.push(&w);
  let nav=Self::shared_navigation(this.clone());worker.call("setup",&[this.to_variant(),get!(this,stage).unwrap().to_variant(),get!(this,vehicle).unwrap().to_variant(),tier.to_variant(),nav.to_variant(),slot.to_variant()]);
  if valid(get!(this,collector)).is_none(){put!(this,collector,Some(w));}
 }
 #[func(gd_self)] fn assistant_busy(this:Gd<Self>)->bool{get!(this,assistants).iter_shared().any(|w|w.is_instance_valid()&&!w.get("cargo").to::<Array<i64>>().is_empty())}
 #[func(gd_self)] fn free_for_assistant(this:Gd<Self>,who:Gd<Node3D>)->i64{
  (free(&this)-get!(this,assistants).iter_shared().filter(|w|w.is_instance_valid()&&*w!=who).map(|w|w.get("cargo").to::<Array<i64>>().len() as i64).sum::<i64>()).max(0)
 }
 #[func] fn _claims(&self,role:GString)->VarDictionary{match role.to_string().as_str(){"transport"=>self.bag_claims.clone(),"collector"=>self.corpse_claims.clone(),_=>self.combat_claims.clone()}}
 #[func] fn _claim_key(&self,role:GString,id:i64)->GString{GString::from(&format!("{role}:{id}"))}
 #[func(gd_self)] fn clear_claim(this:Gd<Self>,role:GString,who:Gd<Node3D>,#[opt(default=0)] rid:i64){
  let mut claims=this.bind()._claims(role.clone());let mut motion=get!(this,claim_motion);let own=id(&who);
  for key in claims.keys_array().iter_shared(){let k=i(key.clone());if (rid==0||k==rid)&&i(claims.get_or_nil(k))==own{claims.remove(k);motion.remove(format!("{role}:{k}").as_str());}}
 }
 #[func(gd_self)] fn claim_available(this:Gd<Self>,role:GString,rid:i64,who:Gd<Node3D>)->bool{
  let mut claims=this.bind()._claims(role.clone());if !claims.contains_key(rid){return true;}let mut motion=get!(this,claim_motion);let key=format!("{role}:{rid}");
  let Some(owner)=object_at(i(claims.get_or_nil(rid))).filter(|o|o.is_physics_processing())else{claims.remove(rid);motion.remove(key.as_str());return true;};
  let frame=Engine::singleton().get_physics_frames() as i64;let at=owner.get_global_position();let mut stamp=motion.get(key.as_str()).map_or_else(||d!{"at":at,"frame":frame},|x|x.to::<VarDictionary>());
  if at.distance_to(stamp.get_or_nil("at").to::<Vector3>())>0.50{stamp=d!{"at":at,"frame":frame};}motion.set(key.as_str(),&stamp);
  if owner!=who&&frame-i(stamp.get_or_nil("frame"))>420{claims.remove(rid);motion.remove(key.as_str());return true;}owner==who
 }
 #[func(gd_self)] fn _claim_point(this:Gd<Self>,role:GString,rid:i64)->Vector3{
  let role=role.to_string();let rec=match role.as_str(){"collector"=>entry(&get!(this,records),rid),"transport"=>entry(&get!(this,bags),rid),_=>return object_at(rid).and_then(|n|n.try_cast::<RKRat>().ok()).filter(|r|!b(r.get("dead"))).map_or(Vector3::INF,|r|r.get_global_position())};
  if state(&rec)=="floor"{pos(&rec)}else{Vector3::INF}
 }
 #[func(gd_self)] fn claim_zone_available(this:Gd<Self>,role:GString,rid:i64,who:Gd<Node3D>)->bool{
  if !Self::claim_available(this.clone(),role.clone(),rid,who.clone()){return false;}let workers=match role.to_string().as_str(){"collector"=>get!(this,collectors).len(),"transport"=>get!(this,assistants).len(),_=>3};if workers<2{return true;}
  let point=Self::_claim_point(this.clone(),role.clone(),rid);if !point.is_finite(){return false;}let claims=this.bind()._claims(role.clone());
  for key in claims.keys_array().iter_shared(){let k=i(key.clone());if i(claims.get_or_nil(k))==id(&who)||Self::claim_available(this.clone(),role.clone(),k,who.clone()){continue;}let pt=Self::_claim_point(this.clone(),role.clone(),k);if pt.is_finite()&&(point.y-pt.y).abs()<1.&&point.distance_to(pt)<2.25{return false;}}true
 }
 #[func(gd_self)] fn claim_work(this:Gd<Self>,role:GString,rid:i64,who:Gd<Node3D>)->bool{
  if !Self::claim_available(this.clone(),role.clone(),rid,who.clone()){return false;}let mut claims=this.bind()._claims(role.clone());if claims.contains_key(rid)&&i(claims.get_or_nil(rid))==id(&who){return true;}
  Self::clear_claim(this.clone(),role.clone(),who.clone(),0);claims.set(rid,id(&who));get!(this,claim_motion).set(format!("{role}:{rid}").as_str(),&d!{"at":who.get_global_position(),"frame":Engine::singleton().get_physics_frames() as i64});true
 }
 #[func] fn can_pickup(&self)->bool{(self.hand.len() as i64)<self.carry_limit}
 #[func] fn can_collect(&self,volume:i64)->bool{RKRustCore::working_bag(self.hand.clone(),self.bags.clone(),volume,self.capacity,self.carry_limit)!=0}
 #[func] fn _working_bag(&mut self,volume:i64)->i64{
  let choice=RKRustCore::working_bag(self.hand.clone(),self.bags.clone(),volume,self.capacity,self.carry_limit);
  if choice>0{self.hand.erase(choice);self.hand.push(choice);return choice;}if choice==0{return 0;}
  let rid=self.next_bag;self.next_bag+=1;self.bags.set(rid,&d!{"ids":VarArray::new(),"units":0_i64,"state":"carried","object":Variant::nil(),"position":Vector3::ZERO});self.hand.push(rid);rid
 }
 #[func(gd_self)] fn refresh_hand(mut this:Gd<Self>){
  if let Some(mut old)=valid(get!(this,carrying_visual)){old.queue_free();}put!(this,carrying_visual,None);
  let hand=get!(this,hand);let Some(mut p)=valid(get!(this,player))else{return;};p.set("cargo_speed_factor",&(1.-(hand.len().saturating_sub(1) as f64)*equip(&this,"handling")).max(0.65).to_variant());if hand.is_empty(){return;}
  let Some(mut cam)=camera(&p)else{return;};let cv=Node3D::new_alloc();cam.add_child(&cv);put!(this,carrying_visual,Some(cv.clone()));
  for index in 0..hand.len(){let mut view=bag_mesh(cv.clone());view.set_position(v(-0.47-0.10*(index%3) as f32,-0.86-0.11*(index/3) as f32,-0.80-0.14*(index%2) as f32));view.set_scale(Vector3::ONE*if index==0{0.65}else{0.48});}
  set_layers(&visuals(&cv),i(p.get("visual_floor_layer")));
 }
 #[func] fn load_units(&self)->i64{i(entry(&self.bags,self.get_carried()).get_or_nil("units"))}
 #[func] fn total_units(&self)->i64{self.hand.iter_shared().map(|rid|i(entry(&self.bags,rid).get_or_nil("units"))).sum()}
 #[func(gd_self)] fn collect(mut this:Gd<Self>,rid:i64,#[opt(default=false)] require_aim:bool)->bool{
  let rec=entry(&get!(this,records),rid);if state(&rec)!="floor"||if require_aim{Self::nearby_corpse(this.clone())!=rid}else{!Self::visible_reachable(this.clone(),pos(&rec))}{return false;}
  let previous=get!(this,hand).len();let bag_id=this.bind_mut()._working_bag(i(rec.get_or_nil("volume")));
  if bag_id==0{notice(&mut this,"Todas las bolsas están llenas. Déjalas o cárgalas.");return false;}
  if get!(this,hand).len()!=previous{Self::refresh_hand(this.clone());}
  Self::_collect_record_into(this.clone(),rid,bag_id);notice(&mut this,&format!("Recogido: {}",s(species(&s(rec.get_or_nil("species"))).get_or_nil("name"))));changed(&mut this);true
 }
 #[func(gd_self)] fn _collect_record_into(this:Gd<Self>,rid:i64,bag_id:i64){
  let mut rec=entry(&get!(this,records),rid);let mut bag=entry(&get!(this,bags),bag_id);
  rec.set("state","bag");let mut ids=bag.get_or_nil("ids").to::<VarArray>();ids.push(&rid.to_variant());bag.set("units",i(bag.get_or_nil("units"))+i(rec.get_or_nil("volume")));
  if let Some(mut r)=node(rec.get_or_nil("rat")){r.queue_free();}get!(this,effects).unwrap().call("remove_owner",&[rid.to_variant()]);rec.set("rat",&Variant::nil());rec.set("stain",&Variant::nil());
 }
 #[func(gd_self)] fn collector_reachable(this:Gd<Self>,rid:i64,who:Gd<Node3D>)->bool{
  if !who.is_instance_valid()||!parked_member(&get!(this,collectors),&who)||!Self::claim_available(this.clone(),"collector".into(),rid,who.clone())||!parked(&this){return false;}
  let rec=entry(&get!(this,records),rid);if state(&rec)!="floor"{return false;}let pt=pos(&rec);let offset=pt-who.get_global_position();
  offset.length()<=n(who.get("spec").to::<VarDictionary>().get_or_nil("reach")) as f32&&offset.y.abs()<=0.9&&ray(&this,who.get_global_position()+Vector3::UP*0.45,pt+Vector3::UP*0.13,1,None).is_empty()
 }
 #[func(gd_self)] fn collector_pickup(mut this:Gd<Self>,rid:i64,who:Gd<Node3D>)->i64{
  if !Self::collector_reachable(this.clone(),rid,who.clone())||i(who.get("pending_bag"))!=0{return 0;}
  let volume=i(entry(&get!(this,records),rid).get_or_nil("volume"));let mut bag_id=i(who.get("active_bag"));let mut bags=get!(this,bags);let capacity=get!(this,capacity);
  if bag_id==0{if volume>capacity{return 0;}bag_id=get!(this,next_bag);put!(this,next_bag,bag_id+1);bags.set(bag_id,&d!{"ids":VarArray::new(),"units":0_i64,"state":"collector","object":Variant::nil(),"position":Vector3::ZERO,"owner":id(&who)});}
  else{let bag=entry(&bags,bag_id);if state(&bag)!="collector"||i(bag.get_or_nil("owner"))!=id(&who)||i(bag.get_or_nil("units"))+volume>capacity{return 0;}}
  Self::_collect_record_into(this.clone(),rid,bag_id);get!(this,corpse_claims).remove(rid);changed(&mut this);bag_id
 }
 #[func(gd_self)] fn collector_drop_safe(this:Gd<Self>,p:Vector3,ignore:i64)->bool{p.is_finite()&&floor_clear(&this,p,0.29)&&Self::bag_space_clear(this.clone(),p,ignore)&&shape_clear(&this,&sphere(0.265).upcast(),p+Vector3::UP*0.29,1|64)}
 #[func(gd_self)] fn collector_throw(mut this:Gd<Self>,rid:i64,who:Gd<Node3D>)->bool{
  let mut bag=entry(&get!(this,bags),rid);if !parked_member(&get!(this,collectors),&who)||state(&bag)!="collector"||i(bag.get_or_nil("owner"))!=id(&who)||i(who.get("pending_bag"))!=0||!parked(&this){return false;}
  let at=who.get_global_position();let start=at+Vector3::UP*0.77;let direction=-who.get_global_basis().col_c();let mut phys=space(&this);let ball=sphere(0.26);let mut scan=PhysicsShapeQueryParameters3D::new_gd();scan.set_shape(&ball);scan.set_collision_mask(1|64);
  let mut chosen=Vector3::INF;let mut launch=Vector3::ZERO;
  'search:for distance in [0.85,1.15,1.45,0.58]{for angle in [0.,PI*0.5,-PI*0.5,PI,PI*0.25,-PI*0.25,PI*0.75,-PI*0.75]{
   let pt=support(&this,at+direction.rotated(Vector3::UP,angle)*distance,at.y,at);if !Self::collector_drop_safe(this.clone(),pt,rid){continue;}
   let time=0.54;let vel=(pt+Vector3::UP*0.29-start)/time+Vector3::UP*4.9*time;let mut prev=start;let mut clear=true;
   for step in 1..8{let t=time*step as f32/7.;let p=start+vel*t-Vector3::UP*4.9*t*t;scan.set_transform(Transform3D::new(Basis::IDENTITY,prev));scan.set_motion(p-prev);let sweep=phys.cast_motion(&scan);if sweep.is_empty()||sweep[0]<0.999{clear=false;break;}prev=p;}
   if clear{chosen=pt;launch=vel;break 'search;}
  }}
  if !chosen.is_finite(){return false;}let (body,views)=spawn_flight(&mut this,start,launch,None);
  bag.set("state","collector_flying");bag.set("object",&body);get!(this,flying).set(rid,&d!{"body":body,"age":0.0,"fallback":at,"visuals":views,"floor_layer":layer(start),"collector":true,"target":chosen,"owner":id(&who)});changed(&mut this);true
 }
 #[func(gd_self)] fn _land_collector(mut this:Gd<Self>,rid:i64,p:Vector3){
  let flight=entry(&get!(this,flying),rid);let grounded=if p.is_finite(){support(&this,p,p.y,p)}else{Vector3::INF};let safe=Self::collector_drop_safe(this.clone(),grounded,rid);
  let owner=object_at(i(flight.get_or_nil("owner"))).filter(|o|parked_member(&get!(this,collectors),o));
  if let Some(mut body)=node(flight.get_or_nil("body")){body.queue_free();}get!(this,flying).remove(rid);
  if safe{Self::place_floor_bag(this.clone(),rid,grounded);if let Some(mut owner)=owner.clone(){let n=i(owner.get("dropped_bags"))+1;owner.set("dropped_bags",&n.to_variant());}}
  else{let mut bag=entry(&get!(this,bags),rid);bag.set("state","collector");bag.set("object",&Variant::nil());if let Some(mut own)=owner.clone(){own.set("active_bag",&rid.to_variant());own.call("refresh_bag",&[]);}else{let p=flight.get_or_nil("fallback").to::<Vector3>();let rec=support(&this,p,p.y,p);if rec.is_finite(){Self::place_floor_bag(this.clone(),rid,rec);}}}
  if let Some(mut owner)=owner{owner.set("pending_bag",&0_i64.to_variant());}changed(&mut this);
 }
 #[func(gd_self)] fn drop(mut this:Gd<Self>)->bool{
  let rid=this.bind().get_carried();let Some(p)=valid(get!(this,player))else{return false;};if rid==0||!b(p.get("enabled")){return false;}
  let basis=p.get_global_basis();let at=p.get_global_position();let origin=at-basis.col_c()*0.9;
  for offset in [Vector3::ZERO,basis.col_a()*0.52,-basis.col_a()*0.52,-basis.col_c()*0.52,basis.col_c()*0.40]{
   let pt=support(&this,origin+offset,at.y,at);if !floor_clear(&this,pt,0.28)||!Self::visible_reachable(this.clone(),pt)||!Self::bag_space_clear(this.clone(),pt,0){continue;}
   Self::place_floor_bag(this.clone(),rid,pt);this.bind_mut().hand.erase(rid);Self::refresh_hand(this.clone());changed(&mut this);return true;
  }notice(&mut this,"No hay espacio para dejar la bolsa aquí.");false
 }
 #[func(gd_self)] fn bag_space_clear(this:Gd<Self>,point:Vector3,#[opt(default=0)] ignore:i64)->bool{
  for (key,bag) in get!(this,bags).iter_shared(){let bag=bag.to::<VarDictionary>();if i(key)!=ignore&&state(&bag)=="floor"&&point.distance_to(pos(&bag))<0.48{return false;}}
  for (key,flight) in get!(this,flying).iter_shared(){let f=flight.to::<VarDictionary>();if i(key)!=ignore&&b(f.get_or_nil("collector"))&&point.distance_to(f.get_or_nil("target").to::<Vector3>())<0.48{return false;}}true
 }
 #[func(gd_self)] fn place_floor_bag(this:Gd<Self>,rid:i64,pt:Vector3){let mut bag=entry(&get!(this,bags),rid);let mut object=bag_mesh(this.upcast());object.set_global_position(pt);set_layers(&visuals(&object),layer(pt));bag.set("state","floor");bag.set("owner",0_i64);bag.set("position",pt);bag.set("object",&object);}
 #[func(gd_self)] fn assistant_pickup(mut this:Gd<Self>,rid:i64,who:Gd<Node3D>)->bool{
  let mut bag=entry(&get!(this,bags),rid);let spec=who.get("spec").to::<VarDictionary>();
  if !parked_member(&get!(this,assistants),&who)||state(&bag)!="floor"||!Self::claim_available(this.clone(),"transport".into(),rid,who.clone())||!parked(&this)||i(spec.get_or_nil("bags")).min(Self::free_for_assistant(this.clone(),who.clone()))<=who.get("cargo").to::<Array<i64>>().len() as i64{return false;}
  let pt=pos(&bag);let at=who.get_global_position();if at.distance_to(pt)>n(spec.get("reach").unwrap_or(1.28.to_variant())) as f32||(at.y-pt.y).abs()>1.||!ray(&this,at+Vector3::UP*0.50,pt+Vector3::UP*0.23,1,None).is_empty(){return false;}
  if let Some(mut object)=node(bag.get_or_nil("object")){object.queue_free();}bag.set("object",&Variant::nil());bag.set("state","assistant");bag.set("owner",id(&who));get!(this,bag_claims).remove(rid);changed(&mut this);true
 }
 #[func(gd_self)] fn assistant_return(mut this:Gd<Self>,rid:i64,pt:Vector3,who:Gd<Node3D>)->bool{
  let bag=entry(&get!(this,bags),rid);if !parked_member(&get!(this,assistants),&who)||state(&bag)!="assistant"||i(bag.get_or_nil("owner"))!=id(&who)||!floor_clear(&this,pt,0.26)||!Self::bag_space_clear(this.clone(),pt,rid){return false;}
  let mut box_shape=BoxShape3D::new_gd();box_shape.set_size(v(0.40,0.26,0.40));if !shape_clear(&this,&box_shape.upcast(),pt+Vector3::UP*0.24,1){return false;}Self::place_floor_bag(this.clone(),rid,pt);changed(&mut this);true
 }
 #[func(gd_self)] fn assistant_deposit(this:Gd<Self>,ids:Array<i64>,who:Gd<Node3D>)->bool{
  let count=free(&this);if !parked_member(&get!(this,assistants),&who)||!b(vehicle_call(&this,"can_load",&[who.get_global_position().to_variant()]))||count==0{return false;}
  let bags=get!(this,bags);if ids.iter_shared().any(|rid|i(entry(&bags,rid).get_or_nil("owner"))!=id(&who)){return false;}
  Self::_deposit_bags(this,ids.iter_shared().take(count as usize).collect(),"assistant".into())
 }
 #[func(gd_self)] fn pickup(mut this:Gd<Self>,rid:i64,#[opt(default=false)] require_aim:bool)->bool{
  if !this.bind().can_pickup(){return false;}let mut bag=entry(&get!(this,bags),rid);
  if state(&bag)!="floor"||if require_aim{Self::nearby_bag(this.clone())!=rid}else{!Self::visible_reachable(this.clone(),pos(&bag))}{return false;}
  bag.set("state","carried");get!(this,bag_claims).remove(rid);if let Some(mut object)=node(bag.get_or_nil("object")){object.queue_free();}bag.set("object",&Variant::nil());this.bind_mut().hand.push(rid);Self::refresh_hand(this.clone());changed(&mut this);true
 }
 #[func(gd_self)] fn throw_bag(mut this:Gd<Self>)->bool{
  let rid=this.bind().get_carried();let Some(p)=valid(get!(this,player))else{return false;};if rid==0||!b(p.get("enabled")){return false;}let Some(cam)=camera(&p)else{return false;};
  let origin=cam.get_global_position();let direction=-cam.get_global_basis().col_c();let strength=equip(&this,"throw") as f32;
  let vehicle=valid(get!(this,vehicle));let target=if vehicle.is_some(){vehicle_call(&this,"aimed_cargo_target",&[cam.to_variant(),(strength as f64).to_variant()]).to::<Vector3>()}else{Vector3::INF};
  let mut start=origin+direction*0.15;
  if target.is_finite(){if let Some(truck)=vehicle.as_ref().and_then(|v|node(v.get("truck"))){let above=truck.to_global(v(0.,2.08,0.)).y;start=origin+Vector3::UP*(above-origin.y).max(0.30);}}
  if !ray(&this,origin,start,1|64,Some(&p)).is_empty(){return false;}
  let mut velocity=direction*strength+Vector3::UP*1.6;if target.is_finite(){let time=(start.distance_to(target)/strength).clamp(1.10,1.80);velocity=(target-start)/time+Vector3::UP*4.9*time;}
  let except=vehicle.and_then(|v|v.get("collision").try_to::<Gd<PhysicsBody3D>>().ok());let (body,views)=spawn_flight(&mut this,start,velocity,except);
  let mut bag=entry(&get!(this,bags),rid);bag.set("state","flying");bag.set("object",&body);get!(this,flying).set(rid,&d!{"body":body,"age":0.0,"fallback":p.get_global_position(),"visuals":views,"floor_layer":layer(start)});
  this.bind_mut().hand.erase(rid);Self::refresh_hand(this.clone());changed(&mut this);true
 }
 #[func(gd_self)] fn _landing_safe(this:Gd<Self>,pt:Vector3)->bool{
  if !pt.is_finite()||pt.y>1.40{return false;}if floor_clear(&this,pt,0.26){return true;}
  let yard=pt.x.abs()<13.&&pt.z.abs()<12.25;let road=pt.x.abs()<5.85&&pt.z>=12.5&&pt.z<20.8;
  (yard||road)&&pt.y>= -1.60&&shape_clear(&this,&sphere(0.25).upcast(),pt+Vector3::UP*0.28,1)
 }
 #[func(gd_self)] fn _land(mut this:Gd<Self>,rid:i64,pt:Vector3){
  let flight=entry(&get!(this,flying),rid);let mut grounded=support(&this,pt,pt.y,pt);
  if !Self::_landing_safe(this.clone(),grounded){let fb=flight.get_or_nil("fallback").to::<Vector3>();grounded=support(&this,fb,fb.y,fb);if !grounded.is_finite(){grounded=fb;}}
  if let Some(mut body)=node(flight.get_or_nil("body")){body.queue_free();}get!(this,flying).remove(rid);Self::place_floor_bag(this.clone(),rid,grounded);changed(&mut this);
 }
 #[func(gd_self)] fn deposit(mut this:Gd<Self>)->bool{
  let hand=get!(this,hand);let Some(p)=valid(get!(this,player))else{return false;};if hand.is_empty()||!b(vehicle_call(&this,"can_load",&[p.get_global_position().to_variant()]))||!b(p.get("enabled")){return false;}
  let count=free(&this);if count==0{notice(&mut this,"Camioneta llena. Regresa al volante para finalizar.");return false;}
  Self::_deposit_bags(this,hand.iter_shared().take(count as usize).collect(),"carried".into())
 }
 #[func(gd_self)] fn _deposit_bag(this:Gd<Self>,rid:i64)->bool{Self::_deposit_bags(this,[rid].into_iter().collect(),"flying".into())}
 #[func(gd_self)] fn _deposit_bags(mut this:Gd<Self>,ids:Array<i64>,source:GString)->bool{
  let free=free(&this);if ids.is_empty()||!parked(&this)||ids.len() as i64>free{return false;}
  let (bags,records)=(get!(this,bags),get!(this,records));let plan=RKRustCore::plan_deposit(ids,bags.clone(),records.clone(),source.clone(),free);if plan.is_empty(){return false;}
  let (amount,count)=(n(plan.get_or_nil("amount")),i(plan.get_or_nil("count")));let manifest=plan.get_or_nil("manifest").to::<Array<i64>>();let unique=plan.get_or_nil("unique").to::<Array<i64>>();
  let (mission_id,delivered_reward,delivered)=(get!(this,mission_id),get!(this,delivered_reward),get!(this,delivered));
  if !b(profile(&this).call("checkpoint_cargo",&[mission_id.to_variant(),(delivered_reward+amount).to_variant(),(delivered+count).to_variant()])){notice(&mut this,"No se pudo registrar la carga. Inténtalo otra vez.");return false;}
  {let mut a=this.bind_mut();for rid in manifest.iter_shared(){entry(&records,rid).set("state","delivered");a.corpse_claims.remove(rid);}
   for rid in unique.iter_shared(){let mut bag=entry(&bags,rid);bag.set("state","delivered");bag.set("owner",0_i64);bag.set("object",&Variant::nil());a.bag_claims.remove(rid);a.hand.erase(rid);}
   a.delivered+=count;a.delivered_reward+=amount;if source=="assistant"{a.assisted_bags+=unique.len() as i64;}}
  if source=="carried"{Self::refresh_hand(this.clone());}vehicle_call(&this,"add_cargo",&[(unique.len() as i64).to_variant()]);
  let rendered=format!("{amount:.1}");let money=rendered.strip_suffix(".0").unwrap_or(&rendered).replace('.',",");notice(&mut this,&format!("Carga registrada: {money}"));changed(&mut this);true
 }
}
fn ray_volume(o:Vector3,d:Vector3,c:Vector3,r:Vector3)->f64{
 let o=(o-c)/r;let d=d/r;let a=d.dot(d) as f64;let b=o.dot(d) as f64;let c=o.dot(o) as f64-1.;let disc=b*b-a*c;if disc<0.||a==0.{return f64::INFINITY;}let t=(-b-disc.sqrt())/a;if (-b+disc.sqrt())/a>=0.{t.max(0.)}else{f64::INFINITY}
}
fn bag_mesh(mut parent:Gd<Node3D>)->Gd<Node3D>{let bag=Node3D::new_alloc();parent.add_child(&bag);shape(&bag,"sphere",v(0.,0.27,0.),v(0.53,0.57,0.45),color(0.10,0.13,0.14),Vector3::ZERO);shape(&bag,"sphere",v(0.,0.56,0.),v(0.14,0.12,0.14),color(0.21,0.28,0.29),Vector3::ZERO);bag}
fn spawn_flight(this:&mut Gd<RKCleanup>,p:Vector3,velocity:Vector3,except:Option<Gd<PhysicsBody3D>>)->(Gd<CharacterBody3D>,Array<Gd<Node>>){
 let mut body=CharacterBody3D::new_alloc();body.set_collision_layer(0);body.set_collision_mask(1|64);this.add_child(&body);if let Some(other)=except.filter(|o|o.is_instance_valid()){body.add_collision_exception_with(&other);}
 let mut cs=CollisionShape3D::new_alloc();cs.set_shape(&sphere(0.26));body.add_child(&cs);bag_mesh(body.clone().upcast()).set_position(v(0.,-0.27,0.));body.set_global_position(p);body.set_velocity(velocity);
 let views=visuals(&body.clone().upcast());set_layers(&views,layer(p));(body,views)
}
#[godot_api]
impl INode3D for RKCleanup {
 #[func(gd_self)] fn physics_process(this:Gd<Self>,delta:f64){
  let keys=get!(this,flying).keys_array();for key in keys.iter_shared(){
   let rid=i(key);let mut flight=entry(&get!(this,flying),rid);let Some(mut body)=valid(flight.get_or_nil("body").try_to::<Gd<CharacterBody3D>>().ok())else{continue;};
   let age=n(flight.get_or_nil("age"))+delta;flight.set("age",age);let before=body.get_global_position();
   let vel=body.get_velocity()-Vector3::UP*(4.9*delta) as f32;body.set_velocity(vel);let contact=body.move_and_collide(vel*delta as f32);let vel=body.get_velocity()-Vector3::UP*(4.9*delta) as f32;body.set_velocity(vel);
   let pt=body.get_global_position();let floor=layer(pt);if floor!=i(flight.get_or_nil("floor_layer")){flight.set("floor_layer",floor);set_layers(&flight.get_or_nil("visuals").to::<Array<Gd<Node>>>(),floor);}
   if b(flight.get_or_nil("collector")){
    if contact.as_ref().is_some_and(|c|c.get_normal().y>0.55)&&body.get_velocity().y<0.{Self::_land_collector(this.clone(),rid,pt-Vector3::UP*0.26);}
    else if contact.is_some()||age>1.3{Self::_land_collector(this.clone(),rid,Vector3::INF);}continue;
   }
   if b(vehicle_call(&this,"accepts_thrown_segment",&[before.to_variant(),pt.to_variant(),body.get_velocity().to_variant()])){
    if Self::_deposit_bag(this.clone(),rid){body.queue_free();get!(this,flying).remove(rid);continue;}
    Self::_land(this.clone(),rid,flight.get_or_nil("fallback").to::<Vector3>());continue;
   }
   if let Some(contact)=contact{let normal=contact.get_normal();if normal.y>0.55&&body.get_velocity().y<0.{Self::_land(this.clone(),rid,pt-Vector3::UP*0.26);continue;}let vel=body.get_velocity().bounce(normal)*0.38;body.set_velocity(vel);}
   if age>6.||pt.y< -9.||pt.x.abs()>20.||pt.z.abs()>25.{Self::_land(this.clone(),rid,flight.get_or_nil("fallback").to::<Vector3>());}
  }
 }
}
