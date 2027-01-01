use crate::{
    array_from_variant,
    controls::{self, Kind, Spec},
};
use godot::classes::Os;
use godot::prelude::*;
fn exact_int(value: Variant) -> Option<i64> {
    match value.get_type() {
        VariantType::INT => value.try_to::<i64>().ok(),
        VariantType::FLOAT => {
            let n = value.try_to::<f64>().ok()?;
            if n.is_finite() && n.fract() == 0.0 && n >= i64::MIN as f64 && n < i64::MAX as f64 {
                Some(n as i64)
            } else {
                None
            }
        }
        _ => None,
    }
}
fn key_valid(code: i64) -> bool {
    let mut os = Os::singleton();
    os.call("get_keycode_string", &[code.to_variant()])
        .try_to::<GString>()
        .is_ok_and(|s| !s.is_empty())
}
fn parse(v: Variant) -> Option<Spec> {
    let dict = v.try_to::<VarDictionary>().ok()?;
    let kind = dict.get("type")?.try_to::<GString>().ok()?;
    let kind = Kind::parse(&kind.to_string())?;
    let code = exact_int(dict.get("code")?)?;
    let direction = exact_int(dict.get_or_nil("dir")).unwrap_or(0);
    Some(Spec {
        kind,
        code,
        direction,
    })
}
fn to_dict(s: &Spec) -> VarDictionary {
    let mut d = VarDictionary::new();
    d.set("type", s.kind.name());
    d.set("code", s.code);
    if s.kind == Kind::Axis {
        d.set("dir", s.direction);
    }
    d
}
pub fn valid(v: Variant, family: &str, button_max: i64, axis_max: i64) -> bool {
    parse(v).is_some_and(|s| s.valid(family, button_max, axis_max, key_valid))
}
pub fn normalize(v: VarDictionary) -> VarDictionary {
    parse(v.to_variant()).map_or_else(VarDictionary::new, |s| to_dict(&s.normalized()))
}
pub fn identity(v: VarDictionary) -> GString {
    parse(v.to_variant()).map_or_else(GString::new, |s| GString::from(&s.identity()))
}
pub fn sanitize(raw: Variant, rows: VarArray, button_max: i64, axis_max: i64) -> VarDictionary {
    let Ok(raw) = raw.try_to::<VarDictionary>() else {
        return VarDictionary::new();
    };
    let mut result = VarDictionary::new();
    for row in rows.iter_shared() {
        let row = array_from_variant(&row);
        let Some(id) = row.get(0).and_then(|v| v.try_to::<GString>().ok()) else {
            continue;
        };
        let Some(overrides) = raw.get(&id).and_then(|v| v.try_to::<VarDictionary>().ok()) else {
            continue;
        };
        let mut clean_row = VarDictionary::new();
        for family in ["keyboard", "gamepad"] {
            let values = overrides.get_or_nil(family);
            if values.get_type() != VariantType::ARRAY {
                continue;
            }
            let values = array_from_variant(&values);
            let empty = values.is_empty();
            let clean = controls::clean(
                values.iter_shared().map(parse),
                family,
                button_max,
                axis_max,
                key_valid,
            );
            if !empty && clean.is_empty() {
                continue;
            }
            let mut array = VarArray::new();
            for item in clean {
                array.push(&to_dict(&item));
            }
            clean_row.set(family, &array);
        }
        if !clean_row.is_empty() {
            result.set(&id, &clean_row);
        }
    }
    result
}
fn bindings(
    overrides: &VarDictionary,
    defaults: &VarDictionary,
    id: &GString,
    family: &str,
) -> VarArray {
    if let Some(row) = overrides
        .get(id)
        .and_then(|v| v.try_to::<VarDictionary>().ok())
    {
        if let Some(v) = row.get(family) {
            return array_from_variant(&v);
        }
    }
    if let Some(row) = defaults
        .get(id)
        .and_then(|v| v.try_to::<VarDictionary>().ok())
    {
        return array_from_variant(&row.get_or_nil(family));
    }
    VarArray::new()
}
pub fn conflict(
    overrides: VarDictionary,
    defaults: VarDictionary,
    rows: VarArray,
    id: GString,
    family: GString,
    spec: VarDictionary,
) -> GString {
    let Some(spec) = parse(spec.to_variant()) else {
        return GString::new();
    };
    for row in rows.iter_shared() {
        let row = array_from_variant(&row);
        let Some(other) = row.get(0).and_then(|v| v.try_to::<GString>().ok()) else {
            continue;
        };
        if other == id {
            continue;
        }
        for item in bindings(&overrides, &defaults, &other, &family.to_string()).iter_shared() {
            if parse(item).is_some_and(|s| s == spec) {
                return row
                    .get(1)
                    .and_then(|v| v.try_to::<GString>().ok())
                    .unwrap_or_default();
            }
        }
    }
    GString::new()
}
