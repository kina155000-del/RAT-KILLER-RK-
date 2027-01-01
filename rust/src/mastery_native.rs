//! Native public mastery interface. The exact domain rules stay centralized.
use crate::{RKRustCore,domain,to_career};
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct RKMastery{}
#[godot_api]
impl RKMastery{
    #[constant] const MAX_FIELD_MASK:i64=(1<<15)-1;
    #[func] pub(crate) fn medal_names()->Array<GString>{["Sin medalla","Bronce","Plata","Oro"].into_iter().map(GString::from).collect()}
    #[func] pub(crate) fn skill_order()->Array<GString>{["armor_padding","bite_resistance","reload_training","melee_training","crouch_training","lure_training"].into_iter().map(GString::from).collect()}
    #[func] pub(crate) fn groups()->Array<GString>{["Protección","Armería","Operaciones"].into_iter().map(GString::from).collect()}
    #[func] fn empty()->VarArray{to_career(&domain::Career::default())}
    #[func] pub(crate) fn goals(d:i64,m:i64)->Array<i64>{RKRustCore::goals(d,m)}
    #[func] pub(crate) fn medal(d:i64,m:i64,delivered:i64)->i64{RKRustCore::medal(d,m,delivered)}
    #[func] fn stars(records:VarArray)->i64{RKRustCore::stars(records)}
    #[func] pub(crate) fn title(count:i64)->GString{RKRustCore::title(count)}
    #[func] pub(crate) fn required_personal(d:i64,m:i64)->i64{RKRustCore::required_personal(d,m)}
    #[func] fn seal_bit(d:i64,m:i64)->i64{RKRustCore::seal_bit(d,m)}
    #[func] fn seals(mask:i64)->i64{RKRustCore::seals(mask)}
    #[func] pub(crate) fn field_rank(mask:i64)->i64{RKRustCore::field_rank(mask)}
    #[func] pub(crate) fn field_text(mask:i64)->GString{RKRustCore::field_text(mask)}
    #[func] fn apply_field(stats:VarDictionary,mask:i64)->VarDictionary{RKRustCore::apply_field(stats,mask)}
}
