//! Shared native house materials: exact textures, tint, UV and render flags.
//! SceneTree-root cache keeps resources shared and releases them at shutdown.
use godot::classes::base_material_3d::{CullMode,DepthDrawMode,Feature,Flags,ShadingMode,TextureParam,Transparency};
use godot::classes::{Engine,ResourceLoader,SceneTree,StandardMaterial3D,Texture2D,Window};
use godot::prelude::*;
const CACHE:&str="rk_house_material_cache";
fn root()->Option<Gd<Window>>{Engine::singleton().get_main_loop().and_then(|m|m.try_cast::<SceneTree>().ok()).and_then(|t|t.get_root())}
fn cached(key:&str,make:impl FnOnce()->Gd<StandardMaterial3D>)->Gd<StandardMaterial3D>{
    let Some(mut root)=root() else{return make();};
    let mut cache=if root.has_meta(CACHE){root.get_meta(CACHE).to::<VarDictionary>()}else{VarDictionary::new()};
    if let Some(v)=cache.get(key){return v.to::<Gd<StandardMaterial3D>>();}
    let material=make();cache.set(key,&material);root.set_meta(CACHE,&cache.to_variant());material
}
fn texture(path:&str)->Gd<Texture2D>{ResourceLoader::singleton().load(path).expect("Authored house texture").cast()}
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct RKHouseMaterials{}
#[godot_api]
impl RKHouseMaterials{
    #[func]
    pub(crate) fn surface(id:GString,#[opt(default=1.0)] scale_value:f64,#[opt(default=Color::WHITE)] tint:Color)->Gd<StandardMaterial3D>{
        let key=format!("{}|{:016x}|{:08x}{:08x}{:08x}{:08x}",id,scale_value.to_bits(),tint.r.to_bits(),tint.g.to_bits(),tint.b.to_bits(),tint.a.to_bits());
        cached(&key,||{
            let mut m=StandardMaterial3D::new_gd();m.set_albedo(tint);
            m.set_texture(TextureParam::ALBEDO,&texture(&format!("res://assets/house/{id}.png")));
            m.set_roughness(if id=="oak_floor"{0.70}else if id=="tile_floor"{0.56}else{0.89});
            let normal=format!("res://assets/house/{id}_normal.png");
            if ResourceLoader::singleton().exists(&normal){m.set_feature(Feature::NORMAL_MAPPING,true);m.set_texture(TextureParam::NORMAL,&texture(&normal));m.set_normal_scale(if id=="oak_floor"{0.64}else{0.48});}
            m.set_flag(Flags::UV1_USE_TRIPLANAR,true);m.set_flag(Flags::UV1_USE_WORLD_TRIPLANAR,true);m.set_uv1_scale(Vector3::ONE*scale_value as f32);m
        })
    }
    #[func]
    pub(crate) fn contact()->Gd<StandardMaterial3D>{
        cached("contact",||{let mut m=StandardMaterial3D::new_gd();m.set_texture(TextureParam::ALBEDO,&texture("res://assets/house/contact_shadow.png"));m.set_transparency(Transparency::ALPHA);m.set_shading_mode(ShadingMode::UNSHADED);m.set_cull_mode(CullMode::DISABLED);m.set_depth_draw_mode(DepthDrawMode::DISABLED);m})
    }
    #[func]
    pub(crate) fn wear()->Gd<StandardMaterial3D>{
        cached("wear",||{let mut m=StandardMaterial3D::new_gd();m.set_texture(TextureParam::ALBEDO,&texture("res://assets/house/floor_wear.png"));m.set_transparency(Transparency::ALPHA);m.set_cull_mode(CullMode::DISABLED);m.set_depth_draw_mode(DepthDrawMode::DISABLED);m.set_roughness(0.98);m})
    }
}
