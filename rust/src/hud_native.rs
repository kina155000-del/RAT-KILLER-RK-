//! Native in-match HUD with the unchanged responsive authored layout and
//! actual player, cargo, trap, interaction and multitouch state.
use godot::prelude::*;
use godot::classes::{Control,IControl,Label,Button,CenterContainer,Font,Node,Input,StyleBoxFlat};
use godot::classes::control::{FocusMode,MouseFilter,LayoutPreset};
use godot::builtin::Side;
use godot::global::{HorizontalAlignment,VerticalAlignment};
use crate::{scene_helpers::{RKHudAction,RKHudHealth,RKCoin},rules_native::RKRules,input_bindings_native::RKInputBindings};
const GOLD:Color=Color::from_rgb(0.96,0.76,0.28);
const MUTED:Color=Color::from_rgb(0.69,0.77,0.77);
const PAPER:Color=Color::from_rgb(0.96,0.96,0.92);
const SLATE:Color=Color::from_rgba(0.045,0.075,0.083,0.88);
const EDGE:Color=Color::from_rgba(0.36,0.45,0.43,0.78);
const WHITE:Color=Color::from_rgba(1.,1.,0.94,0.94);
fn v(x:f32,y:f32)->Vector2{Vector2::new(x,y)}
fn c(r:f32,g:f32,b:f32)->Color{Color::from_rgb(r,g,b)}
fn n(v:Variant)->f64{v.try_to::<f64>().or_else(|_|v.try_to::<i64>().map(|i|i as f64)).unwrap_or(0.)}
fn i(v:Variant)->i64{v.try_to::<i64>().unwrap_or_else(|_|n(v) as i64)}
fn s(v:Variant)->String{v.try_to::<GString>().unwrap_or_default().to_string()}
fn b(v:Variant)->bool{v.try_to::<bool>().unwrap_or(false)}
fn node(v:Variant)->Option<Gd<Node>>{v.try_to::<Gd<Node>>().ok().filter(|n|n.is_instance_valid())}
fn prop(o:&Gd<Node>,key:&str)->Option<Gd<Node>>{node(o.get(key))}
macro_rules! get{($t:ident,$f:ident)=>{{let a=$t.bind();a.$f.clone()}}}
macro_rules! put{($t:ident,$f:ident,$val:expr)=>{{let x=$val;$t.bind_mut().$f=x;}}}
macro_rules! call{($o:ident,$method:literal $(,$arg:expr)* $(,)?)=>{{$o.call($method,&[$($arg.to_variant()),*])}}}
fn rect(scale:f32,x:f32,y:f32,w:f32,h:f32)->Rect2{Rect2::new(v(x,y)*scale,v(w,h)*scale)}
fn text(l:Option<Gd<Label>>,s:&str){if let Some(mut l)=l{l.set_text(s);}}
fn vis<T:GodotClass+godot::obj::Inherits<Control>>(l:Option<Gd<T>>,shown:bool){if let Some(l)=l{let mut l=l.upcast::<Control>();if l.is_instance_valid(){l.set_visible(shown);}}}
fn placed<T:GodotClass+godot::obj::Inherits<Control>>(l:Option<Gd<T>>,r:Rect2,scale:f32){if let Some(l)=l{let mut l=l.upcast::<Control>();l.set_position(r.position);l.set_size(r.size);if let Ok(mut label)=l.try_cast::<Label>(){let base=if label.has_meta("base_font"){n(label.get_meta("base_font"))}else{16.};label.add_theme_font_size_override("font_size",((base*scale as f64).round() as i32).max(10));}}}
fn alignment(l:Option<Gd<Label>>,a:HorizontalAlignment){if let Some(mut l)=l{l.set_horizontal_alignment(a);}}
fn profile(this:&Gd<RKGameHUD>)->Gd<Node>{this.get_tree().get_root().unwrap().get_node_or_null("Profile").unwrap()}
fn game(this:&Gd<RKGameHUD>)->Option<Gd<Node>>{get!(this,game).filter(|g|g.is_instance_valid())}
fn player(this:&Gd<RKGameHUD>)->Option<Gd<Node>>{game(this).and_then(|g|prop(&g,"player"))}
fn state(g:&Gd<Node>)->String{s(g.get("state"))}
fn game_call(this:&Gd<RKGameHUD>,name:&str){if let Some(mut g)=game(this){g.call(name,&[]);}}
fn player_call(this:&Gd<RKGameHUD>,name:&str){if let Some(mut p)=player(this){p.call(name,&[]);}}
fn make_button(this:&mut Gd<RKGameHUD>,name:&str,label:&str)->Gd<Button>{let mut btn=Button::new_alloc();btn.set_name(name);btn.set_focus_mode(FocusMode::NONE);btn.set_text(label);this.add_child(&btn);btn}
#[derive(GodotClass)]
#[class(base=Control,init)]
pub struct RKGameHUD {
 #[var] game:Option<Gd<Node>>, #[var] touch:bool, #[var] #[init(val=1.0)] scale_ui:f64,
 #[var] objective_tag:Option<Gd<Label>>, #[var] info:Option<Gd<Label>>, #[var] kill_label:Option<Gd<Label>>,
 #[var] coin_tag:Option<Gd<Label>>, #[var] coins:Option<Gd<Label>>, #[var] gold:Option<Gd<Label>>,
 #[var] health_tag:Option<Gd<Label>>, #[var] health_label:Option<Gd<Label>>, #[var] health:Option<Gd<RKHudHealth>>,
 #[var] weapon:Option<Gd<Label>>, #[var] ammo:Option<Gd<Label>>, #[var] ammo_tag:Option<Gd<Label>>,
 #[var] trap:Option<Gd<Label>>, #[var] notice:Option<Gd<Label>>,
 #[var] attack:Option<Gd<RKHudAction>>, #[var] reload:Option<Gd<RKHudAction>>, #[var] place:Option<Gd<RKHudAction>>, #[var] cycle:Option<Gd<RKHudAction>>, #[var] pause:Option<Gd<RKHudAction>>, #[var] crouch:Option<Gd<RKHudAction>>, #[var] jump:Option<Gd<RKHudAction>>,
 #[var] interact_hint:GString, #[var] reticle_container:Option<Gd<CenterContainer>>, #[var] interaction:Option<Gd<Button>>,
 #[var] cargo_action:Option<Gd<Button>>, #[var] drop_action:Option<Gd<Button>>, #[var] throw_action:Option<Gd<Button>>, #[var] bag_hint:Option<Gd<Label>>, #[var] cargo_label:Option<Gd<Label>>, #[var] pressed_interaction:bool,
 #[var] objective_rect:Rect2, #[var] coins_rect:Rect2, #[var] health_rect:Rect2, #[var] weapon_rect:Rect2, #[var] trap_rect:Rect2, #[var] gold_rect:Rect2, #[var] notice_rect:Rect2, #[var] reload_progress:f64, #[var] ui_font:Option<Gd<Font>>,
}
#[godot_api]
impl RKGameHUD {
 #[func(gd_self)] fn open(mut this:Gd<Self>,owner:Gd<Node>,is_touch:bool){
  put!(this,game,Some(owner.clone()));put!(this,touch,is_touch);this.set_mouse_filter(MouseFilter::IGNORE);call!(this,"set_anchors_and_offsets_preset",15_i64);put!(this,ui_font,this.get_theme_default_font());
  macro_rules! label{($f:ident,$name:literal,$size:expr,$color:expr)=>{{let label=Self::make_label(this.clone(),$name.into(),$size,$color);put!(this,$f,Some(label));}}}
  label!(objective_tag,"MissionMode",13,MUTED);label!(info,"ObjectiveValue",32,PAPER);label!(kill_label,"KillCount",17,GOLD);
  label!(coin_tag,"MoneyLabel",13,MUTED);text(get!(this,coin_tag),"CARGA REGISTRADA");label!(coins,"MissionCoins",30,GOLD);label!(gold,"GoldBonus",16,GOLD);label!(cargo_label,"CargoStatus",13,GOLD);
  label!(health_tag,"HealthTag",14,MUTED);text(get!(this,health_tag),"SALUD");label!(health_label,"HealthValue",23,PAPER);let mut hp=RKHudHealth::new_alloc();hp.set_name("HealthSegments");this.add_child(&hp);put!(this,health,Some(hp));
  label!(weapon,"WeaponName",16,PAPER);label!(ammo,"CurrentAmmo",29,PAPER);label!(ammo_tag,"AmmoType",12,MUTED);label!(trap,"TrapStatus",14,GOLD);label!(notice,"MissionNotice",18,GOLD);alignment(get!(this,notice),HorizontalAlignment::CENTER);
  let mut center=CenterContainer::new_alloc();center.set_mouse_filter(MouseFilter::IGNORE);this.add_child(&center);center.set_anchors_and_offsets_preset(LayoutPreset::FULL_RECT);
  let mut reticle=Label::new_alloc();reticle.set_name("AimReticle");reticle.set_text("+");reticle.set_mouse_filter(MouseFilter::IGNORE);reticle.add_theme_font_size_override("font_size",19);reticle.add_theme_color_override("font_color",WHITE);reticle.add_theme_color_override("font_shadow_color",Color::from_rgba(0.,0.,0.,0.75));reticle.add_theme_constant_override("shadow_offset_x",1);reticle.add_theme_constant_override("shadow_offset_y",1);center.add_child(&reticle);put!(this,reticle_container,Some(center));
  if is_touch{
   macro_rules! act{($f:ident,$kind:literal,$title:literal,$signal:literal,$method:literal)=>{{let mut a=Self::make_action(this.clone(),$kind.into(),$title.into());a.connect($signal,&this.callable($method));put!(this,$f,Some(a));}}}
   act!(attack,"attack","ATACAR","button_down","attack_down");get!(this,attack).unwrap().connect("button_up",&this.callable("attack_up"));
   act!(reload,"reload","RECARGA","pressed","reload_pressed");act!(place,"place","TRAMPA","pressed","place_pressed");act!(cycle,"cycle","CAMBIAR","pressed","cycle_pressed");act!(pause,"pause","PAUSA","pressed","pause_pressed");act!(crouch,"crouch","","pressed","crouch_pressed");act!(jump,"jump","SALTO","pressed","jump_pressed");get!(this,crouch).unwrap().set_tooltip_text("Agacharse / levantarse");
  }
  let mut cargo=make_button(&mut this,"CargoInteract","");cargo.connect("pressed",&this.callable("interact_pressed"));put!(this,cargo_action,Some(cargo));
  let mut drop=make_button(&mut this,"DropBag","DEJAR");drop.connect("pressed",&this.callable("drop_pressed"));put!(this,drop_action,Some(drop));
  let mut throw=make_button(&mut this,"ThrowBag","LANZAR");throw.connect("pressed",&this.callable("throw_pressed"));put!(this,throw_action,Some(throw));
  label!(bag_hint,"BagControls",15,GOLD);alignment(get!(this,bag_hint),HorizontalAlignment::CENTER);
  let family=if Input::singleton().get_connected_joypads().is_empty(){"keyboard"}else{"gamepad"};let controls=profile(&this).get("controls").to::<VarDictionary>();let hint=RKInputBindings::label_for(controls.clone(),"interact".into(),family.into());put!(this,interact_hint,hint);
  let mut hints=Vec::new();for (key,label) in [("drop","Dejar"),("throw","Lanzar"),("bag_combo","Pulsar / mantener")]{if !RKInputBindings::bindings(controls.clone(),key.into(),family.into()).is_empty(){hints.push(format!("{} · {label}",RKInputBindings::label_for(controls.clone(),key.into(),family.into())));}}text(get!(this,bag_hint),&hints.join("   "));
  let interaction=prop(&owner,"stage").and_then(|stage|stage.get("light_prompt").try_to::<Gd<Button>>().ok()).filter(|p|p.is_instance_valid());put!(this,interaction,interaction);
  Self::style_interaction(this.clone(),false);let cb=this.callable("_layout");this.connect("resized",&cb);Self::_layout(this.clone());Self::refresh(this);
 }
 #[func(gd_self)] fn jump_pressed(this:Gd<Self>){player_call(&this,"queue_jump");}
 #[func(gd_self)] fn attack_down(this:Gd<Self>){if game(&this).is_some_and(|g|state(&g)=="playing"){if let Some(mut p)=player(&this){p.set("touch_fire",&true.to_variant());p.call("queue_attack",&[]);}}}
 #[func(gd_self)] fn attack_up(this:Gd<Self>){if let Some(mut p)=player(&this){p.set("touch_fire",&false.to_variant());}}
 #[func(gd_self)] fn reload_pressed(this:Gd<Self>){player_call(&this,"reload_weapon");}
 #[func(gd_self)] fn place_pressed(this:Gd<Self>){if let Some(mut kit)=game(&this).and_then(|g|prop(&g,"trap_kit")){kit.call("use",&[]);}}
 #[func(gd_self)] fn cycle_pressed(this:Gd<Self>){if let Some(mut kit)=game(&this).and_then(|g|prop(&g,"trap_kit")){kit.call("cycle",&[]);}}
 #[func(gd_self)] fn pause_pressed(this:Gd<Self>){game_call(&this,"pause_match");}
 #[func(gd_self)] fn crouch_pressed(this:Gd<Self>){if game(&this).is_some_and(|g|state(&g)=="playing"){player_call(&this,"toggle_crouch");}}
 #[func(gd_self)] fn interact_pressed(this:Gd<Self>){game_call(&this,"interact");}
 #[func(gd_self)] fn drop_pressed(this:Gd<Self>){if let Some(mut manager)=game(&this).and_then(|g|prop(&g,"cleanup")){manager.call("drop",&[]);}}
 #[func(gd_self)] fn throw_pressed(this:Gd<Self>){if let Some(mut manager)=game(&this).and_then(|g|prop(&g,"cleanup")){manager.call("throw_bag",&[]);}}
 #[func(gd_self)] fn make_label(mut this:Gd<Self>,name:GString,font_size:i64,color:Color)->Gd<Label>{
  let mut l=Label::new_alloc();l.set_name(&name.to_string());l.set_mouse_filter(MouseFilter::IGNORE);l.set_clip_text(true);l.add_theme_font_size_override("font_size",font_size as i32);l.set_meta("base_font",&font_size.to_variant());l.add_theme_color_override("font_color",color);l.add_theme_color_override("font_shadow_color",Color::from_rgba(0.,0.,0.,0.65));l.add_theme_constant_override("shadow_offset_x",1);l.add_theme_constant_override("shadow_offset_y",1);l.set_vertical_alignment(VerticalAlignment::CENTER);this.add_child(&l);l
 }
 #[func(gd_self)] fn make_action(mut this:Gd<Self>,kind:GString,title:GString)->Gd<RKHudAction>{let mut btn=RKHudAction::new_alloc();btn.set_name(&format!("Action_{kind}"));this.add_child(&btn);btn.call("configure",&[kind.to_variant(),title.to_variant()]);btn}
 #[func] fn _rect(&self,x:f64,y:f64,w:f64,h:f64)->Rect2{rect(self.scale_ui as f32,x as f32,y as f32,w as f32,h as f32)}
 #[func] fn place_rect(&self,c:Option<Gd<Control>>,r:Rect2){placed(c,r,self.scale_ui as f32);}
 #[func(gd_self)] fn _layout(mut this:Gd<Self>){
  if get!(this,objective_tag).is_none(){return;}let mut sz=this.get_size();if sz.x<100.||sz.y<100.{sz=this.get_viewport_rect().size;}let k=(sz.x/1280.).min(sz.y/720.).clamp(0.62,1.25);put!(this,scale_ui,k as f64);let (w,h)=(sz.x/k,sz.y/k);let touch=get!(this,touch);
  let r=|x,y,w,h|rect(k,x,y,w,h);
  let obj=r(22.,18.,286.,100.);let coins=r(w-226.,18.,204.,82.);let health=r(22.,h-94.,252.,72.);let weapon=if touch{r(w-286.,112.,264.,83.)}else{r(w-286.,h-105.,264.,83.)};let trap=if touch{r(22.,166.,252.,48.)}else{r(w-286.,h-161.,264.,48.)};let gold=r(22.,124.,218.,32.);let notice=r(w*0.5-222.,22.,444.,37.);
  {let mut a=this.bind_mut();a.objective_rect=obj;a.coins_rect=coins;a.health_rect=health;a.weapon_rect=weapon;a.trap_rect=trap;a.gold_rect=gold;a.notice_rect=notice;}
  macro_rules! pl{($f:ident,$r:expr)=>{placed(get!(this,$f),$r,k)}}
  pl!(objective_tag,r(37.,26.,256.,24.));pl!(info,r(37.,50.,157.,47.));pl!(kill_label,r(199.,56.,98.,34.));alignment(get!(this,kill_label),HorizontalAlignment::RIGHT);
  pl!(coin_tag,r(w-178.,25.,144.,22.));pl!(coins,r(w-178.,49.,144.,39.));alignment(get!(this,coins),HorizontalAlignment::RIGHT);
  pl!(gold,r(55.,125.,176.,30.));pl!(cargo_label,r(w-292.,if touch{197.}else{103.},270.,42.));
  pl!(cargo_action,if touch{r(w-350.,h-321.,328.,54.)}else{r(w*0.5-216.,h*0.57,432.,48.)});
  pl!(drop_action,r(w-350.,h-382.,158.,48.));pl!(throw_action,r(w-184.,h-382.,162.,48.));pl!(bag_hint,r(w*0.5-240.,h*0.57+53.,480.,30.));
  pl!(health_tag,r(51.,h-88.,83.,24.));pl!(health_label,r(140.,h-90.,118.,29.));alignment(get!(this,health_label),HorizontalAlignment::RIGHT);pl!(health,r(36.,h-53.,224.,19.));
  pl!(weapon,Rect2::new(weapon.position+v(15.,4.)*k,v(235.,25.)*k));pl!(ammo,Rect2::new(weapon.position+v(15.,31.)*k,v(153.,39.)*k));pl!(ammo_tag,Rect2::new(weapon.position+v(172.,40.)*k,v(76.,26.)*k));alignment(get!(this,ammo_tag),HorizontalAlignment::RIGHT);
  pl!(trap,Rect2::new(trap.position+v(44.,6.)*k,v(194.,35.)*k));pl!(notice,notice);
  if touch{pl!(attack,r(w-154.,h-155.,128.,128.));pl!(reload,r(w-252.,h-120.,82.,82.));pl!(place,r(w-130.,h-253.,82.,82.));pl!(cycle,r(w-227.,h-212.,66.,66.));pl!(crouch,r(w-321.,h-208.,70.,70.));pl!(jump,r(w-328.,h-127.,72.,72.));pl!(pause,r(w*0.5-25.,66.,50.,50.));}
  if let Some(mut p)=get!(this,interaction).filter(|p|p.is_instance_valid()){
   let (x,y)=if touch{(1.,1.)}else{(0.5,0.57)};for (side,a,offset) in [(Side::LEFT,x,if touch{-350.}else{-205.}),(Side::RIGHT,x,if touch{-22.}else{205.}),(Side::TOP,y,if touch{-321.}else{0.}),(Side::BOTTOM,y,if touch{-267.}else{48.})]{p.set_anchor(side,a);p.set_offset(side,offset*k);}p.add_theme_font_size_override("font_size",(if touch{15.}else{17.}*k).round() as i32);p.set_clip_text(true);}
  this.queue_redraw();
 }
 #[func(gd_self)] fn style_interaction(this:Gd<Self>,active:bool){
  if let Some(mut p)=get!(this,interaction).filter(|p|p.is_instance_valid()){
   for kind in ["normal","hover","pressed","disabled","focus"]{let mut sb=StyleBoxFlat::new_gd();sb.set_bg_color(if active||kind=="pressed"{GOLD}else{Color::from_rgba(0.055,0.085,0.09,0.93)});sb.set_border_color(GOLD);sb.set_border_width_all(1);sb.set_border_width(Side::LEFT,5);sb.set_corner_radius_all(8);sb.set_content_margin(Side::LEFT,10.);sb.set_content_margin(Side::RIGHT,10.);p.add_theme_stylebox_override(kind,&sb);}
   for kind in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]{p.add_theme_color_override(kind,if active||kind=="font_pressed_color"{c(0.09,0.12,0.12)}else{PAPER});}p.set_focus_mode(FocusMode::NONE);
  }
 }
 #[func(gd_self)] fn refresh(mut this:Gd<Self>){
  let Some(mut g)=game(&this)else{return;};let Some(p)=prop(&g,"player")else{return;};let mode=i(g.get("mode"));let difficulty=i(g.get("difficulty"));let state=state(&g);let driving=state=="driver";let playing=state=="playing";let touch=get!(this,touch);let cleanup_mode=b(g.get("cleanup_mode"));
  this.set_visible(state!="arrival"&&state!="departure");macro_rules! show{($f:ident,$v:expr)=>{vis(get!(this,$f),$v)}}macro_rules! txt{($f:ident,$v:expr)=>{text(get!(this,$f),&$v)}}
  show!(objective_tag,!driving);show!(info,!driving);show!(kill_label,!driving);show!(health_tag,!driving);show!(health_label,!driving);show!(health,!driving);show!(weapon,!driving);show!(ammo,!driving);show!(ammo_tag,!driving);show!(trap,!driving);show!(gold,!driving);show!(notice,!driving);show!(reticle_container,!driving);
  let d=RKRules::difficulties().at(difficulty as usize).to::<VarDictionary>();let mode_name=s(RKRules::modes().at(mode as usize));txt!(objective_tag,format!("{}  /  {}",s(d.get_or_nil("name")).to_uppercase(),mode_name.to_uppercase()));
  let kills=i(g.get("kills"));match mode{0=>{let t=n(g.get("remaining_time")).ceil() as i64;txt!(info,format!("{:02}:{:02}",t/60,t%60));txt!(kill_label,format!("{kills} BAJAS"));},1=>{txt!(info,format!("{kills} / {}",RKRules::target(difficulty,mode)));txt!(kill_label,"BAJAS");},_=>{txt!(info,i(g.get("active_rats")).to_string());txt!(kill_label,"FALTAN");}}
  txt!(coins,RKRules::money(n(g.get("earned"))).to_string());
  if let Some(mut cleanup)=prop(&g,"cleanup"){if let Some(mut vehicle)=prop(&g,"vehicle"){
   let units=n(cleanup.call("load_units",&[]))*0.5;let hand=cleanup.get("hand").to::<Array<i64>>();
   txt!(cargo_label,format!("BOLSAS {}/{} · {}/{} u.\nCAMIÓN {}/{} · ENTREGADOS {}",hand.len(),i(cleanup.get("carry_limit")),RKRules::money(units),RKRules::money(n(cleanup.get("capacity"))*0.5),i(vehicle.get("loaded_bags")),i(vehicle.get("cargo_capacity")),i(cleanup.get("delivered"))));
   get!(this,cargo_label).unwrap().add_theme_color_override("font_color",if i(vehicle.call("free_bags",&[]))==0{c(1.,0.5,0.24)}else{GOLD});
   let action=g.call("interaction_action",&[]).to::<VarDictionary>();let mut cargo=get!(this,cargo_action).unwrap();cargo.set_visible(!action.is_empty());cargo.set_text(&format!("{} · {}",if touch{"Toca".to_string()}else{get!(this,interact_hint).to_string()},s(action.get_or_nil("label"))));cargo.set_mouse_filter(if touch{MouseFilter::STOP}else{MouseFilter::IGNORE});cargo.set_disabled(s(action.get_or_nil("kind"))=="blocked");
   let carrying=playing&&i(cleanup.get("carried"))!=0;show!(drop_action,touch&&carrying);show!(throw_action,touch&&carrying);show!(bag_hint,!touch&&carrying);
   let mut interaction=get!(this,interaction).filter(|p|p.is_instance_valid());if !action.is_empty(){if let Some(p)=interaction.as_mut(){p.hide();}}
   let targeted=!action.is_empty()||interaction.is_some_and(|p|p.is_visible());if let Some(mut reticle)=get!(this,reticle_container).and_then(|p|p.get_node_or_null("AimReticle")).and_then(|p|p.try_cast::<Label>().ok()){reticle.add_theme_color_override("font_color",if targeted{GOLD}else{WHITE});}
   if cleanup_mode{txt!(objective_tag,"RECOGIDA");}if touch{show!(attack,playing&&!cleanup_mode);show!(place,playing&&!cleanup_mode);show!(cycle,playing&&!cleanup_mode);show!(pause,playing||driving);show!(crouch,playing);show!(jump,playing);}
  }}
  let gold_time=n(g.get("gold_time"));txt!(gold,if gold_time>0.{format!("BONO ×2  ·  {}s",gold_time.ceil() as i64)}else{String::new()});
  let hp=i(p.get("hp"));let max_hp=i(p.get("max_hp"));let mut health=get!(this,health).unwrap();health.set_max(max_hp as f64);health.set_value(hp as f64);txt!(health_label,format!("{hp} / {max_hp}"));
  let stats=p.get("stats").to::<VarDictionary>();let mag=i(stats.get_or_nil("mag"));let level=i(profile(&this).get("weapons").to::<VarDictionary>().get_or_nil(&p.get("weapon_id")));txt!(weapon,format!("{}  ·  NIVEL {level}",s(stats.get_or_nil("name"))));
  txt!(ammo,if mag==0{"CUERPO A CUERPO".to_string()}else{format!("{} / {mag}",i(p.get("ammo")))});let reloading=n(p.get("reloading"));txt!(ammo_tag,if reloading>0.{"RECARGA"}else if mag==0{"GOLPE"}else{"MUNICIÓN"});
  let scale=get!(this,scale_ui);get!(this,ammo).unwrap().add_theme_font_size_override("font_size",((if mag==0{16.}else{29.})*scale).round() as i32);
  put!(this,reload_progress,if reloading>0.{1.-(reloading/n(stats.get_or_nil("reload")).max(0.001)).clamp(0.,1.)}else{0.});
  if touch{show!(reload,mag>0&&playing&&!cleanup_mode);}if let Some(mut kit)=prop(&g,"trap_kit"){let picking=!kit.call("focused_trap",&[]).is_nil();txt!(trap,if picking{"Retirar trampa".to_string()}else{s(kit.call("summary",&[]))});if let Some(mut place)=get!(this,place){let label=if picking{"RETIRAR"}else{"TRAMPA"};place.set("caption",&label.to_variant());place.set_text(label);place.set_tooltip_text(label);place.queue_redraw();}}
  txt!(notice,if n(g.get("status_time"))>0.{s(g.get("status_line"))}else{String::new()});this.queue_redraw();
 }
 #[func(gd_self)] fn panel_poly(this:Gd<Self>,r:Rect2,#[opt(default=GOLD)] accent:Color){let k=get!(this,scale_ui) as f32;panel(this,r,accent,k);}
}
fn line(this:&mut Gd<RKGameHUD>,a:Vector2,b:Vector2,col:Color,w:f32){this.draw_line_ex(a,b,col).width(w).antialiased(true).done();}
fn polyline(this:&mut Gd<RKGameHUD>,pts:&[Vector2],col:Color,w:f32){let a:PackedVector2Array=pts.iter().copied().collect();this.draw_polyline_ex(&a,col).width(w).antialiased(true).done();}
fn panel(mut this:Gd<RKGameHUD>,r:Rect2,accent:Color,k:f32){
 let p=r.position;let e=r.end();let cut=8.*k;let points=[p+v(cut,0.),v(e.x-cut,p.y),v(e.x,p.y+cut),v(e.x,e.y-cut),e-v(cut,0.),v(p.x+cut,e.y),v(p.x,e.y-cut),v(p.x,p.y+cut)];let arr:PackedVector2Array=points.into_iter().collect();this.draw_colored_polygon(&arr,SLATE);let mut outline=points.to_vec();outline.push(points[0]);polyline(&mut this,&outline,EDGE,k.max(1.));line(&mut this,p+v(cut,0.),p+v(cut+44.*k,0.),accent,2.*k);line(&mut this,v(e.x-cut-16.*k,e.y),v(e.x-cut,e.y),accent,1.5*k);
}
fn coin(this:&mut Gd<RKGameHUD>,p:Vector2,sz:Vector2){this.draw_texture_rect(&RKCoin::texture(),Rect2::new(p,sz),false);}
#[godot_api]
impl IControl for RKGameHUD {
 #[func(gd_self)] fn draw(mut this:Gd<Self>){
  let objective=get!(this,objective_rect);if objective.size.x<=0.{return;}let Some(g)=game(&this)else{return;};let k=get!(this,scale_ui) as f32;let coins=get!(this,coins_rect);
  if state(&g)=="driver"{panel(this.clone(),coins,GOLD,k);coin(&mut this,coins.position+v(8.,27.)*k,v(35.,35.)*k);return;}
  let health=get!(this,health_rect);let weapon=get!(this,weapon_rect);let trap=get!(this,trap_rect);panel(this.clone(),objective,GOLD,k);panel(this.clone(),coins,GOLD,k);panel(this.clone(),health,c(0.40,0.77,0.64),k);panel(this.clone(),weapon,GOLD,k);panel(this.clone(),trap,c(0.74,0.60,0.31),k);
  let hc=health.position+v(16.,20.)*k;line(&mut this,hc-v(7.,0.)*k,hc+v(7.,0.)*k,c(0.43,0.86,0.69),2.5*k);line(&mut this,hc-v(0.,7.)*k,hc+v(0.,7.)*k,c(0.43,0.86,0.69),2.5*k);coin(&mut this,coins.position+v(8.,27.)*k,v(35.,35.)*k);
  let tc=trap.position+v(21.,24.)*k;polyline(&mut this,&[tc+v(-10.,-7.)*k,tc+v(10.,-7.)*k,tc+v(13.,6.)*k,tc+v(-13.,6.)*k,tc+v(-10.,-7.)*k],GOLD,1.7*k);line(&mut this,tc+v(0.,-10.)*k,tc,GOLD,1.7*k);
  if get!(this,gold).is_some_and(|l|!l.get_text().is_empty()){let r=get!(this,gold_rect);panel(this.clone(),r,GOLD,k);coin(&mut this,r.position+v(3.,3.)*k,v(26.,26.)*k);}
  if let Some(notice)=get!(this,notice).filter(|l|!l.get_text().is_empty()){let r=get!(this,notice_rect);panel(this.clone(),r,GOLD,k);let text=notice.get_text().to_string();if text.starts_with('+')||text.contains("MONEDAS"){coin(&mut this,r.position+v(7.,4.)*k,v(29.,29.)*k);}}
  let progress=get!(this,reload_progress) as f32;if progress>0.{this.draw_rect(Rect2::new(weapon.position+v(13.,73.)*k,v(220.*progress,3.)*k),GOLD);}
  if get!(this,touch){if let Some(player)=prop(&g,"player"){let active=i(player.get("move_touch"))!= -1;let center=if active{player.get("move_origin").to::<Vector2>()}else{v(124.*k,this.get_size().y-178.*k)};let rad=53.*k;let tau=std::f32::consts::TAU;this.draw_circle(center,rad,Color::from_rgba(0.05,0.07,0.08,0.33));
   this.draw_arc_ex(center,rad,0.,tau,40,Color::from_rgba(0.90,0.91,0.83,if active{0.90}else{0.48})).width(1.6*k).antialiased(true).done();this.draw_arc_ex(center,rad-6.*k,-2.5,-0.64,20,GOLD).width(1.5*k).antialiased(true).done();
   let knob=center+player.get("touch_move").to::<Vector2>()*rad*0.74;this.draw_circle(knob,20.*k,Color::from_rgba(0.85,0.87,0.82,if active{0.58}else{0.30}));this.draw_arc_ex(knob,20.*k,0.,tau,28,GOLD).width(1.7*k).antialiased(true).done();
   if !active{if let Some(font)=get!(this,ui_font){this.draw_string_ex(&font,center+v(-48.,rad/k+19.)*k,"MOVER").alignment(HorizontalAlignment::CENTER).width(96.*k).font_size((12.*k).round() as i32).modulate(MUTED).done();}}
  }}
 }
 #[func(gd_self)] fn process(mut this:Gd<Self>,_delta:f64){
  if !get!(this,touch){return;}let Some(g)=game(&this)else{return;};let Some(mut p)=prop(&g,"player")else{return;};
  let values=g.get("button_touches").to::<VarDictionary>().values_array();
  macro_rules! indicate{($f:ident,$state:expr)=>{if let Some(mut a)=get!(this,$f){a.call("indicate",&[($state).to_variant()]);}}}
  indicate!(attack,i(g.get("attack_touch"))!= -1);
  for a in [get!(this,reload),get!(this,place),get!(this,cycle),get!(this,jump)].into_iter().flatten(){let mut a=a;let active=values.contains(&a.to_variant());a.call("indicate",&[active.to_variant()]);}
  indicate!(crouch,b(p.get("crouch_requested"))||b(p.call("is_crouching",&[])));
  let state=get!(this,interaction).is_some_and(|p|p.is_instance_valid()&&values.contains(&p.to_variant()));
  if state!=get!(this,pressed_interaction){put!(this,pressed_interaction,state);Self::style_interaction(this.clone(),state);}this.queue_redraw();
 }
}
