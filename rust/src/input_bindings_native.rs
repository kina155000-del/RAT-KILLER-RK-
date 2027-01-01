//! Native semantic key and controller binding catalog. Exact rows and base
//! device defaults, independent menu navigation and existing Rust validation.
use crate::RKRustCore;
use godot::classes::{InputEvent,Os};
use godot::global::{JoyAxis,JoyButton,Key,MouseButton};
use godot::prelude::*;
const ROWS:[[&str;4];20]=[
 ["forward","Avanzar","rk_forward","rk_pad_up"],["back","Retroceder","rk_back","rk_pad_down"],
 ["left","Mover a la izquierda","rk_left","rk_pad_left"],["right","Mover a la derecha","rk_right","rk_pad_right"],
 ["aim_left","Mirar a la izquierda","rk_aim_left","rk_aim_left"],["aim_right","Mirar a la derecha","rk_aim_right","rk_aim_right"],
 ["aim_up","Mirar arriba","rk_aim_up","rk_aim_up"],["aim_down","Mirar abajo","rk_aim_down","rk_aim_down"],
 ["attack","Atacar","rk_attack","rk_attack_pad_rb"],["reload","Recargar","rk_reload","rk_reload"],
 ["jump","Saltar","rk_jump","rk_jump"],["crouch","Agacharse","rk_crouch","rk_crouch"],
 ["sprint","Correr","rk_sprint","rk_sprint"],["interact","Interactuar / recoger","rk_light_switch","rk_light_switch"],
 ["trap","Colocar / retirar trampa","rk_trap","rk_trap"],["trap_next","Cambiar trampa","rk_trap_next","rk_trap_next"],
 ["drop","Dejar bolsa","rk_drop_bag","rk_drop_bag"],["throw","Lanzar bolsa","rk_throw_bag","rk_throw_bag"],
 ["bag_combo","Bolsa: pulsar / mantener","rk_bag_pad","rk_bag_pad"],["pause","Pausa","rk_pause","rk_pause"]
];
fn list(items:impl IntoIterator<Item=VarDictionary>)->VarArray{items.into_iter().map(|d|d.to_variant()).collect()}
fn strings(items:impl IntoIterator<Item=&'static str>)->VarArray{items.into_iter().map(|s|s.to_variant()).collect()}
fn spec(kind:&str,code:i64,direction:Option<i64>)->VarDictionary{let mut d=VarDictionary::new();d.set("type",kind);d.set("code",code);if let Some(v)=direction{d.set("dir",v);}d}
fn k(code:Key)->VarDictionary{spec("key",code.ord() as i64,None)}
fn p(code:JoyButton)->VarDictionary{spec("pad",code.ord() as i64,None)}
fn a(code:JoyAxis,direction:i64)->VarDictionary{spec("axis",code.ord() as i64,Some(direction))}
fn entry(out:&mut VarDictionary,id:&str,keys:impl IntoIterator<Item=VarDictionary>,pads:impl IntoIterator<Item=VarDictionary>){let mut d=VarDictionary::new();d.set("keyboard",&list(keys));d.set("gamepad",&list(pads));out.set(id,&d);}
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct RKInputBindings{}
#[godot_api]
impl RKInputBindings{
 #[func] pub(crate) fn rows()->VarArray{ROWS.into_iter().map(|r|strings(r).to_variant()).collect()}
 #[func] fn key(code:i64)->VarDictionary{spec("key",code,None)}
 #[func] fn mouse(code:i64)->VarDictionary{spec("mouse",code,None)}
 #[func] fn pad(code:i64)->VarDictionary{spec("pad",code,None)}
 #[func] fn axis(code:i64,direction:i64)->VarDictionary{spec("axis",code,Some(direction))}
 #[func] fn defaults()->VarDictionary{
    let mut d=VarDictionary::new();
    entry(&mut d,"forward",[k(Key::W),k(Key::UP)],[p(JoyButton::DPAD_UP),a(JoyAxis::LEFT_Y,-1)]);
    entry(&mut d,"back",[k(Key::S),k(Key::DOWN)],[p(JoyButton::DPAD_DOWN),a(JoyAxis::LEFT_Y,1)]);
    entry(&mut d,"left",[k(Key::A),k(Key::LEFT)],[p(JoyButton::DPAD_LEFT),a(JoyAxis::LEFT_X,-1)]);
    entry(&mut d,"right",[k(Key::D),k(Key::RIGHT)],[p(JoyButton::DPAD_RIGHT),a(JoyAxis::LEFT_X,1)]);
    entry(&mut d,"aim_left",[],[a(JoyAxis::RIGHT_X,-1)]);entry(&mut d,"aim_right",[],[a(JoyAxis::RIGHT_X,1)]);
    entry(&mut d,"aim_up",[],[a(JoyAxis::RIGHT_Y,-1)]);entry(&mut d,"aim_down",[],[a(JoyAxis::RIGHT_Y,1)]);
    entry(&mut d,"attack",[k(Key::F),k(Key::ENTER),Self::mouse(MouseButton::LEFT.ord() as i64)],[p(JoyButton::RIGHT_SHOULDER),a(JoyAxis::TRIGGER_RIGHT,1)]);
    entry(&mut d,"reload",[k(Key::R)],[p(JoyButton::X)]);entry(&mut d,"jump",[k(Key::SPACE)],[p(JoyButton::A)]);
    entry(&mut d,"crouch",[k(Key::C),k(Key::CTRL)],[p(JoyButton::RIGHT_STICK)]);entry(&mut d,"sprint",[k(Key::SHIFT)],[a(JoyAxis::TRIGGER_LEFT,1)]);
    entry(&mut d,"interact",[k(Key::E)],[p(JoyButton::Y)]);entry(&mut d,"trap",[k(Key::G)],[p(JoyButton::LEFT_SHOULDER)]);
    entry(&mut d,"trap_next",[k(Key::Q)],[p(JoyButton::BACK)]);
    entry(&mut d,"drop",[k(Key::T)],[]);entry(&mut d,"throw",[k(Key::V)],[]);entry(&mut d,"bag_combo",[],[p(JoyButton::LEFT_STICK)]);
    entry(&mut d,"pause",[k(Key::ESCAPE),k(Key::BACKSPACE)],[p(JoyButton::START),p(JoyButton::B)]);d
 }
 #[func] pub(crate) fn row_for(id:GString)->VarArray{ROWS.into_iter().find(|r|id==r[0]).map(strings).unwrap_or_default()}
 #[func] pub(crate) fn valid_spec(value:Variant,family:GString)->bool{RKRustCore::valid_input_spec(value,family,JoyButton::MAX.ord() as i64,JoyAxis::MAX.ord() as i64)}
 #[func] pub(crate) fn normalize(value:VarDictionary)->VarDictionary{RKRustCore::normalize_input_spec(value)}
 #[func] fn identity(value:VarDictionary)->GString{RKRustCore::input_identity(value)}
 #[func] fn sanitize(raw:Variant)->VarDictionary{RKRustCore::sanitize_controls(raw,Self::rows(),JoyButton::MAX.ord() as i64,JoyAxis::MAX.ord() as i64)}
 #[func] pub(crate) fn bindings(overrides:VarDictionary,id:GString,family:GString)->VarArray{
    if let Some(v)=overrides.get(&id).and_then(|v|v.try_to::<VarDictionary>().ok()).and_then(|d|d.get(&family)){return v.to::<VarArray>();}
    Self::defaults().get_or_nil(&id).to::<VarDictionary>().get_or_nil(&family).to::<VarArray>()
 }
 #[func] pub(crate) fn conflict(overrides:VarDictionary,id:GString,family:GString,spec:VarDictionary)->GString{RKRustCore::input_conflict(overrides,Self::defaults(),Self::rows(),id,family,spec)}
 #[func] pub(crate) fn capture(event:Gd<InputEvent>,family:GString)->VarDictionary{RKRustCore::capture_input_event(event,family,InputEvent::DEVICE_ID_EMULATION as i64)}
 #[func] pub(crate) fn install(overrides:VarDictionary){
    let pairs=[("ui_accept",JoyButton::A),("ui_cancel",JoyButton::B),("ui_up",JoyButton::DPAD_UP),("ui_down",JoyButton::DPAD_DOWN),("ui_left",JoyButton::DPAD_LEFT),("ui_right",JoyButton::DPAD_RIGHT)];
    let ui_pairs:VarArray=pairs.into_iter().map(|(s,b)|{let mut a=VarArray::new();a.push(s);a.push(b.ord() as i64);a.to_variant()}).collect();
    if !RKRustCore::install_input_bindings(overrides,Self::defaults(),Self::rows(),strings(["rk_attack_enter","rk_attack_pad_a","rk_attack_trigger","rk_mouse_attack"]),ui_pairs,Key::ENTER.ord() as i64){godot_error!("Motor nativo de entradas no disponible");}
 }
 #[func] fn spec_label(d:VarDictionary)->GString{
    let code=d.get_or_nil("code").to::<i64>();let kind=d.get_or_nil("type").to::<GString>();
    let s=match kind.to_string().as_str(){
      "key"=>Os::singleton().call("get_keycode_string",&[code.to_variant()]).to::<GString>().to_string().replace("Space","Espacio"),
      "mouse"=>match code{1=>"Clic izq.".into(),2=>"Clic der.".into(),3=>"Clic central".into(),8=>"Ratón 4".into(),9=>"Ratón 5".into(),_=>format!("Ratón {code}")},
      "pad"=>{let labels=[(JoyButton::A,"A"),(JoyButton::B,"B"),(JoyButton::X,"X"),(JoyButton::Y,"Y"),(JoyButton::LEFT_SHOULDER,"LB"),(JoyButton::RIGHT_SHOULDER,"RB"),(JoyButton::START,"Start"),(JoyButton::BACK,"Select"),(JoyButton::LEFT_STICK,"L3"),(JoyButton::RIGHT_STICK,"R3"),(JoyButton::DPAD_UP,"Cruceta ↑"),(JoyButton::DPAD_DOWN,"Cruceta ↓"),(JoyButton::DPAD_LEFT,"Cruceta ←"),(JoyButton::DPAD_RIGHT,"Cruceta →")];labels.into_iter().find(|(b,_)|b.ord() as i64==code).map_or_else(||format!("Botón {code}"),|(_,s)|s.into())},
      "axis"=>{
        if code==JoyAxis::TRIGGER_LEFT.ord() as i64{"LT".into()}else if code==JoyAxis::TRIGGER_RIGHT.ord() as i64{"RT".into()}else{
          let vertical=[JoyAxis::LEFT_Y,JoyAxis::RIGHT_Y].iter().any(|a|a.ord() as i64==code);let left=[JoyAxis::LEFT_X,JoyAxis::LEFT_Y].iter().any(|a|a.ord() as i64==code);let neg=d.get_or_nil("dir").to::<i64>()<0;
          let dir=match (vertical,neg){(true,true)=>"↑",(true,false)=>"↓",(false,true)=>"←",(false,false)=>"→"};
          format!("{} {dir}",if left{"Stick izq."}else{"Stick der."})
        }
      },_=>"?".into()
    };GString::from(&s)
 }
 #[func] pub(crate) fn label_for(overrides:VarDictionary,id:GString,family:GString)->GString{
    let names:Vec<String>=Self::bindings(overrides,id,family).iter_shared().map(|v|Self::spec_label(v.to::<VarDictionary>()).to_string()).collect();
    if names.is_empty(){"Sin asignar".into()}else{GString::from(&names.join(" / "))}
 }
}
