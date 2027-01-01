//! Native lightweight startup, with the same limited asynchronous art
//! prefetch and main-thread scene load. No world construction at startup.
use godot::classes::{Button,Control,IControl,Label,PackedScene,ProgressBar,ResourceLoader};
use godot::global::Error;
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=Control,init)]
struct RKStartup{
    base:Base<Control>,
    #[var] #[init(val=true)] auto_enter:bool,
    #[var] pending:bool,
    #[var] paths:Array<GString>,
    #[var] warm_assets:VarDictionary,
    #[var] progress:Option<Gd<ProgressBar>>,
    #[var] status:Option<Gd<Label>>,
    #[var] retry:Option<Gd<Button>>,
    finishing:bool,
}
macro_rules! get{($t:ident,$f:ident)=>{{let s=$t.bind();let v=s.$f.clone();drop(s);v}};}
#[godot_api]
impl IControl for RKStartup{
    #[func(gd_self)]
    fn ready(mut this:Gd<Self>){
        let progress=this.get_node_as::<ProgressBar>("Center/Column/Progress");
        let status=this.get_node_as::<Label>("Center/Column/Status");
        let mut retry=this.get_node_as::<Button>("Center/Column/Retry");
        retry.connect("pressed",&this.callable("_begin"));
        {let mut s=this.bind_mut();s.progress=Some(progress);s.status=Some(status);s.retry=Some(retry);}
        Self::_begin(this);
    }
    #[func(gd_self)]
    fn process(mut this:Gd<Self>,_delta:f64){
        if get!(this,finishing){Self::finish(this);return;}
        if !get!(this,pending){return;}
        let paths=get!(this,paths);let mut warm=get!(this,warm_assets);let mut total=0.;
        let mut loader=ResourceLoader::singleton();
        for (index,path) in paths.iter_shared().enumerate(){
            if index>warm.len(){break;}
            if warm.contains_key(&path){total+=1.;continue;}
            let values=VarArray::new();
            let result=loader.call("load_threaded_get_status",&[path.to_variant(),values.to_variant()]).to::<i64>();
            if result==1{
                if let Some(val)=values.get(0){total+=val.try_to::<f64>().unwrap_or(0.).clamp(0.,1.);}
                continue;
            }
            if result!=3{Self::_failed(this);return;}
            let Ok(packed)=loader.call("load_threaded_get",&[path.to_variant()]).try_to::<Gd<PackedScene>>() else{Self::_failed(this);return;};
            warm.set(&path,&packed);total+=1.;
            // Compatibility renderer resources can share RID storage. Keep
            // one asynchronous import active at a time instead of racing two
            // GLB material initializations on worker threads.
            if index+1<paths.len(){
                let next=paths.at(index+1);
                if !warm.contains_key(&next)&&loader.call("load_threaded_request",&[next.to_variant(),"PackedScene".to_variant()]).to::<i64>()!=0{Self::_failed(this);return;}
                break;
            }
        }
        let ready=warm.len()==paths.len();
        this.bind_mut().warm_assets=warm;
        get!(this,progress).unwrap().set_value(total/paths.len() as f64*100.);
        if ready{
            {let mut s=this.bind_mut();s.pending=false;s.finishing=true;}
            get!(this,status).unwrap().set_text("Abriendo el lobby…");
            // Next actual process frame performs the main-thread scene load.
        }
    }
}
#[godot_api]
impl RKStartup{
    #[signal] fn loaded(scene:Gd<PackedScene>);
    #[func(gd_self)]
    fn _begin(mut this:Gd<Self>){
        get!(this,retry).unwrap().hide();get!(this,progress).unwrap().set_value(0.);get!(this,status).unwrap().set_text("Cargando el equipo…");
        let mut paths=Array::<GString>::new();paths.push("res://assets/characters/exterminator.glb");
        let profile=this.get_tree().get_root().and_then(|r|r.get_node_or_null("Profile")).expect("Profile");
        let equipped=profile.get("equipped_weapon").to::<GString>();let path=GString::from(&format!("res://assets/arsenal/weapon_{equipped}.glb"));let mut loader=ResourceLoader::singleton();
        if loader.exists_ex(&path).type_hint("PackedScene").done(){paths.push(&path);}
        {let mut s=this.bind_mut();s.paths=paths.clone();s.warm_assets.clear();s.finishing=false;}
        for p in paths.iter_shared(){
            if !loader.exists_ex(&p).type_hint("PackedScene").done(){Self::_failed(this);return;}
        }
        let first=paths.at(0);
        if loader.call("load_threaded_request",&[first.to_variant(),"PackedScene".to_variant()]).to::<i64>()!=0{Self::_failed(this);return;}
        this.bind_mut().pending=true;this.set_process(true);
    }
    fn finish(mut this:Gd<Self>){
        this.bind_mut().finishing=false;this.set_process(false);
        let Some(scene)=ResourceLoader::singleton().load_ex("res://main.tscn").type_hint("PackedScene").done().and_then(|r|r.try_cast::<PackedScene>().ok()) else{Self::_failed(this);return;};
        let mut tree=this.get_tree();
        if let Some(mut root)=tree.get_root(){root.set_meta("rk_boot_art",&get!(this,warm_assets).duplicate_shallow().to_variant());}
        get!(this,status).unwrap().set_text("Lobby listo");
        this.emit_signal("loaded",&[scene.to_variant()]);
        if this.is_instance_valid()&&get!(this,auto_enter)&&tree.change_scene_to_packed(&scene)!=Error::OK{Self::_failed(this);}
    }
    #[func(gd_self)]
    fn _failed(mut this:Gd<Self>){
        {let mut s=this.bind_mut();s.pending=false;s.finishing=false;}
        if let Some(mut root)=this.get_tree().get_root(){if root.has_meta("rk_boot_art"){root.remove_meta("rk_boot_art");}}
        get!(this,status).unwrap().set_text("No se pudo abrir el juego. Intenta de nuevo.");
        let mut retry=get!(this,retry).unwrap();retry.show();retry.grab_focus();this.set_process(false);
    }
}
