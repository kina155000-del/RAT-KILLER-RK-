//! Strict schema-11 normalization for stable RK save snapshots.
//! Rust storage and profile_json own the byte IO and JSON parser boundary.
use crate::{array_from_variant, catalog::*, domain, encode, profile::ProfileState};
use godot::prelude::*;
const SCHEMA: i64 = 11;

fn numeric(v: &Variant) -> Option<f64> {
    let value = match v.get_type() {
        VariantType::INT => v.try_to::<i64>().ok()? as f64,
        VariantType::FLOAT => v.try_to::<f64>().ok()?,
        _ => return None,
    };
    value.is_finite().then_some(value)
}
fn whole(v: Variant, fallback: i64, lo: i64, hi: i64) -> i64 {
    numeric(&v).map_or(fallback, |n| n.clamp(lo as f64, hi as f64) as i64)
}
fn number(raw: &VarDictionary, key: &str, fallback: i64, lo: i64, hi: i64) -> i64 {
    whole(raw.get_or_nil(key), fallback, lo, hi)
}
fn string(raw: &VarDictionary, key: &str, fallback: &str) -> String {
    let v = raw.get_or_nil(key);
    if v.get_type() == VariantType::STRING {
        v.try_to::<GString>()
            .map_or_else(|_| fallback.into(), |v| v.to_string())
    } else {
        fallback.into()
    }
}
fn flag(raw: &VarDictionary, key: &str, fallback: bool) -> bool {
    let v = raw.get_or_nil(key);
    if v.get_type() == VariantType::BOOL {
        v.try_to::<bool>().unwrap_or(fallback)
    } else {
        fallback
    }
}
fn dict(raw: &VarDictionary, key: &str) -> VarDictionary {
    raw.get_or_nil(key)
        .try_to::<VarDictionary>()
        .unwrap_or_default()
}
fn rows(raw: &VarDictionary, key: &str, upper: i64) -> domain::Career {
    let mut result = domain::Career::default();
    let array = array_from_variant(&raw.get_or_nil(key));
    for (d, row) in array.iter_shared().take(5).enumerate() {
        for (m, v) in array_from_variant(&row).iter_shared().take(3).enumerate() {
            result[d][m] = whole(v, 0, 0, upper);
        }
    }
    result
}
fn strings(raw: &VarDictionary, key: &str) -> Vec<String> {
    array_from_variant(&raw.get_or_nil(key))
        .iter_shared()
        .filter(|v| v.get_type() == VariantType::STRING)
        .filter_map(|v| v.try_to::<GString>().ok().map(|s| s.to_string()))
        .collect()
}
fn status(message: &str) -> VarDictionary {
    let mut r = VarDictionary::new();
    r.set("status", message);
    r
}
pub fn normalize(
    raw: &VarDictionary,
    defaults: &VarDictionary,
    controls: VarDictionary,
) -> VarDictionary {
    let version_value = raw.get("schema_version").unwrap_or(1_i64.to_variant());
    let Some(version) = numeric(&version_value) else {
        return status("invalid");
    };
    if version > SCHEMA as f64 {
        return status("future");
    }
    if version.fract() != 0.0 || version < 1.0 {
        return status("invalid");
    }
    let version = version as i64;
    let Some(coins) = raw.get("coins").and_then(|v| numeric(&v)) else {
        return status("invalid");
    };
    if raw.get_or_nil("weapons").get_type() != VariantType::DICTIONARY
        || raw.get_or_nil("suits").get_type() != VariantType::ARRAY
    {
        return status("invalid");
    }
    let mut p = ProfileState::default();
    p.coins = domain::half(coins);
    p.total_kills = number(raw, "total_kills", 0, 0, MAX_COUNTER);
    p.matches = number(raw, "matches", 0, 0, MAX_COUNTER);
    p.wins = number(raw, "wins", 0, 0, MAX_COUNTER).min(p.matches);
    p.career = rows(raw, "career", 1_000_000);
    p.all_missions_unlocked = version >= 10 && flag(raw, "all_missions_unlocked", false);
    if version >= 9 {
        p.mastery = rows(raw, "mastery", MAX_COUNTER);
    } else {
        for d in 0..5 {
            for m in 0..3 {
                if p.career[d][m] > 0 {
                    p.mastery[d][m] = domain::career_goal(d as i64);
                }
            }
        }
    }
    let owned = dict(raw, "weapons");
    for id in WEAPON_ORDER {
        if let Some(v) = owned.get(id) {
            if numeric(&v).is_some() {
                p.weapons
                    .insert(id.into(), whole(v, 1, 1, MAX_WEAPON_LEVEL));
            }
        }
    }
    if version >= 9 {
        let seals = dict(raw, "weapon_seals");
        for id in p.weapons.keys() {
            if let Some(v) = seals.get(id.as_str()) {
                if let Some(n) = numeric(&v) {
                    if n.fract() == 0.0 && n > 0.0 && n <= MAX_FIELD_MASK as f64 {
                        p.weapon_seals.insert(id.clone(), n as i64);
                    }
                }
            }
        }
    }
    let upgrades = dict(raw, "equipment");
    for e in EQUIPMENT {
        if let Some(v) = upgrades.get(e.id) {
            p.equipment
                .insert(e.id.into(), whole(v, 1, 1, e.values.len() as i64));
        }
    }
    if version >= 11 {
        let helpers = dict(raw, "helper_slots");
        for role in HELPER_ROLES {
            if p.equipment_level(role) <= 1 {
                continue;
            }
            let array = array_from_variant(&helpers.get_or_nil(role));
            let mut extra = [0, 0];
            for i in 0..array.len().min(2) {
                if i > 0 && extra[i - 1] == 0 {
                    break;
                }
                extra[i] = whole(array.get(i).unwrap(), 0, 0, 3);
            }
            if extra[0] > 0 {
                p.helper_slots.insert(role.into(), extra);
            }
        }
    }
    let suits = strings(raw, "suits");
    p.suits = SUIT_ORDER
        .iter()
        .filter(|s| **s == "basic" || suits.iter().any(|x| x == **s))
        .map(|s| s.to_string())
        .collect();
    let traps = strings(raw, "traps");
    p.traps = TRAP_ORDER
        .iter()
        .filter(|s| **s == "snap" || traps.iter().any(|x| x == **s))
        .map(|s| s.to_string())
        .collect();
    let equipped = string(raw, "equipped_weapon", "broom");
    if p.weapons.contains_key(&equipped) {
        p.equipped_weapon = equipped;
    }
    let equipped = string(raw, "equipped_suit", "basic");
    if p.suits.contains(&equipped) {
        p.equipped_suit = equipped;
    }
    let equipped = string(raw, "equipped_trap", "snap");
    if p.traps.contains(&equipped) {
        p.equipped_trap = equipped;
    }
    p.last_settled_session = number(raw, "last_settled_session", 0, 0, MAX_COUNTER);
    if version >= 5 {
        let session = number(raw, "cargo_session", 0, 0, MAX_COUNTER);
        if session == p.last_settled_session + 1 {
            p.cargo_session = session;
            p.cargo_reward = domain::half(numeric(&raw.get_or_nil("cargo_reward")).unwrap_or(0.0));
            p.cargo_delivered = number(raw, "cargo_delivered", 0, 0, MAX_COUNTER);
        }
    }
    let mut data = encode(&p, defaults);
    if let Some(n) = numeric(&raw.get_or_nil("sensitivity")) {
        data.set("sensitivity", n.clamp(0.3, 2.5));
    }
    let quality = number(defaults, "quality", 1, 0, 2);
    data.set("quality", number(raw, "quality", quality, 0, 2));
    data.set("controls", &controls);
    data.set("performance_mode", flag(raw, "performance_mode", true));
    let fps = number(raw, "fps_limit", 60, 0, 240);
    data.set(
        "fps_limit",
        if [0, 30, 60, 90, 120, 144].contains(&fps) {
            fps
        } else {
            60
        },
    );
    let scale = number(raw, "render_percent", 0, 0, 100);
    data.set(
        "render_percent",
        if [0, 50, 60, 70, 80, 90, 100].contains(&scale) {
            scale
        } else {
            0
        },
    );
    data.set(
        "performance_overlay",
        flag(raw, "performance_overlay", false),
    );
    data.set("vsync_enabled", flag(raw, "vsync_enabled", true));
    data.set("violence", number(raw, "violence", 2, 0, 2));
    data.set("touch", flag(raw, "touch", flag(defaults, "touch", false)));
    let mut result = status("valid");
    result.set("data", &data);
    result
}
