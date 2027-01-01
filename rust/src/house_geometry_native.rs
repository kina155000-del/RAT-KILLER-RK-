//! Immutable exact authored Blender-derived measurements embedded at compile
//! time. Native Variant conversion preserves numbers, keys and the group order.
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
struct RKHouseGeometry{}
#[godot_api]
impl RKHouseGeometry{
    #[func]
    fn groups()->VarArray{
        crate::profile_json::as_variant(serde_json::from_str(include_str!("house_geometry.json")).expect("Authored house geometry")).to::<VarArray>()
    }
}
