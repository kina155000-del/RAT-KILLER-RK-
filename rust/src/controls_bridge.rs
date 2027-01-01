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

// Godot exposes InputMap as an engine singleton. Dynamic calls preserve the
// lean API feature set while Rust owns the binding policy and event creation.
fn event_for(spec: &Spec) -> Option<Gd<godot::classes::InputEvent>> {
    use godot::classes::ClassDb;
    let class = match spec.kind {
        Kind::Key => "InputEventKey",
        Kind::Mouse => "InputEventMouseButton",
        Kind::Pad => "InputEventJoypadButton",
        Kind::Axis => "InputEventJoypadMotion",
    };
    let mut event = ClassDb::singleton()
        .instantiate(class)
        .try_to::<Gd<godot::classes::InputEvent>>()
        .ok()?;
    match spec.kind {
        Kind::Key => event.set("physical_keycode", &spec.code.to_variant()),
        Kind::Mouse => event.set("button_index", &spec.code.to_variant()),
        Kind::Pad => {
            event.set_device(-1);
            event.set("button_index", &spec.code.to_variant());
        }
        Kind::Axis => {
            event.set_device(-1);
            event.set("axis", &spec.code.to_variant());
            event.set("axis_value", &(spec.direction as f64).to_variant());
        }
    }
    Some(event)
}

fn action_name(row: &VarArray, spec: &Spec, enter: i64) -> GString {
    let field = |i| {
        row.get(i)
            .and_then(|v| v.try_to::<GString>().ok())
            .unwrap_or_default()
    };
    let id = field(0).to_string();
    if id == "attack" {
        match spec.kind {
            Kind::Mouse => return "rk_mouse_attack".into(),
            Kind::Axis => return "rk_attack_trigger".into(),
            Kind::Pad => return "rk_attack_pad_rb".into(),
            Kind::Key if spec.code == enter => return "rk_attack_enter".into(),
            _ => {}
        }
    }
    if ["forward", "back", "left", "right"].contains(&id.as_str()) && spec.kind == Kind::Axis {
        field(3)
    } else {
        field(2)
    }
}
pub fn install(
    overrides: VarDictionary,
    defaults: VarDictionary,
    rows: VarArray,
    aliases: VarArray,
    ui_pairs: VarArray,
    enter: i64,
) -> bool {
    use godot::classes::{Engine, Input};
    let Some(mut map) = Engine::singleton().get_singleton("InputMap") else {
        return false;
    };
    let mut actions: Vec<GString> = aliases
        .iter_shared()
        .filter_map(|v| v.try_to::<GString>().ok())
        .collect();
    for row in rows.iter_shared() {
        let row = array_from_variant(&row);
        for i in [2, 3] {
            if let Some(name) = row.get(i).and_then(|v| v.try_to::<GString>().ok()) {
                if !actions.contains(&name) {
                    actions.push(name);
                }
            }
        }
    }
    let mut input = Input::singleton();
    for id in &actions {
        let name = id.to_variant();
        let present = map
            .call("has_action", &[name.clone()])
            .try_to::<bool>()
            .unwrap_or(false);
        if !present {
            map.call("add_action", &[name.clone()]);
        } else {
            input.action_release(&StringName::from(id));
            map.call("action_erase_events", &[name.clone()]);
        }
        let id = id.to_string();
        let deadzone: f64 = if id.starts_with("rk_aim") {
            0.18
        } else if id.starts_with("rk_pad_") {
            0.20
        } else {
            0.5
        };
        map.call("action_set_deadzone", &[name, deadzone.to_variant()]);
    }
    for row in rows.iter_shared() {
        let row = array_from_variant(&row);
        let Some(id) = row.get(0).and_then(|v| v.try_to::<GString>().ok()) else {
            continue;
        };
        for family in ["keyboard", "gamepad"] {
            for spec in bindings(&overrides, &defaults, &id, family)
                .iter_shared()
                .filter_map(parse)
            {
                if let Some(event) = event_for(&spec) {
                    map.call(
                        "action_add_event",
                        &[
                            action_name(&row, &spec, enter).to_variant(),
                            event.to_variant(),
                        ],
                    );
                }
            }
        }
    }
    // Navigation controls are fixed so a custom gameplay map never traps a player in menus.
    for pair in ui_pairs.iter_shared() {
        let pair = array_from_variant(&pair);
        let Some(name) = pair.get(0) else {
            continue;
        };
        let Some(code) = pair.get(1).and_then(exact_int) else {
            continue;
        };
        if let Some(event) = event_for(&Spec {
            kind: Kind::Pad,
            code,
            direction: 0,
        }) {
            let args = [name, event.to_variant()];
            if !map
                .call("action_has_event", &args)
                .try_to::<bool>()
                .unwrap_or(false)
            {
                map.call("action_add_event", &args);
            }
        }
    }
    true
}
pub fn capture(
    event: Gd<godot::classes::InputEvent>,
    family: &str,
    emulation_device: i64,
) -> VarDictionary {
    if event.is_echo() || i64::from(event.get_device()) == emulation_device {
        return VarDictionary::new();
    }
    let read = |property| exact_int(event.get(property)).unwrap_or(0);
    let make = |kind, code, direction| {
        to_dict(&Spec {
            kind,
            code,
            direction,
        })
    };
    if family == "keyboard" {
        if event.is_class("InputEventKey") && event.is_pressed() {
            let physical = read("physical_keycode");
            return make(
                Kind::Key,
                if physical != 0 {
                    physical
                } else {
                    read("keycode")
                },
                0,
            );
        }
        if event.is_class("InputEventMouseButton") && event.is_pressed() {
            let code = read("button_index");
            if [1, 2, 3, 8, 9].contains(&code) {
                return make(Kind::Mouse, code, 0);
            }
        }
    } else {
        if event.is_class("InputEventJoypadButton") && event.is_pressed() {
            return make(Kind::Pad, read("button_index"), 0);
        }
        if event.is_class("InputEventJoypadMotion") {
            let value = event.get("axis_value").try_to::<f64>().unwrap_or(0.0);
            if value.abs() > 0.72 {
                return make(Kind::Axis, read("axis"), if value > 0.0 { 1 } else { -1 });
            }
        }
    }
    VarDictionary::new()
}
