//! Native RK profile scene, preserving schema 11 and transactional semantics.
//! The Godot types are the existing public scene interface; domain, JSON and
//! atomic persistence remain in the same Rust modules used by prior builds.
use crate::{RKRustCore, domain, read_array, read_dict, read_f, read_i, to_career};
use godot::classes::{
    DirAccess, DisplayServer, FileAccess, INode, Node, Os, ProjectSettings, ResourceLoader, Script,
};
use godot::global::{Error, JoyAxis, JoyButton};
use godot::prelude::*;
const PROFILE_PATH: &str = "user://rk_profile_v1.json";
const COUNTER_LIMIT: i64 = 9007199254740991;
fn empty_rows() -> VarArray {
    to_career(&domain::Career::default())
}
fn one(s: &str) -> VarArray {
    let mut a = VarArray::new();
    a.push(s);
    a
}
fn default_weapons() -> VarDictionary {
    let mut d = VarDictionary::new();
    d.set("broom", 1_i64);
    d
}
fn script(path: &str) -> Gd<Script> {
    ResourceLoader::singleton()
        .load(path)
        .expect("RK resource")
        .cast()
}
fn bindings_script() -> Gd<Script> {
    script("res://scripts/input_bindings.gd")
}
fn rules_script() -> Gd<Script> {
    script("res://scripts/rules.gd")
}
fn rows() -> VarArray {
    bindings_script()
        .get_script_constant_map()
        .get_or_nil("ROWS")
        .to::<VarArray>()
}
fn limits() -> (i64, i64) {
    (JoyButton::MAX.ord() as i64, JoyAxis::MAX.ord() as i64)
}
fn global_path(path: &str) -> GString {
    ProjectSettings::singleton().globalize_path(path)
}
fn truth(v: Variant) -> bool {
    v.try_to::<bool>().unwrap_or(false)
}
fn response(ok: bool, message: &str) -> VarDictionary {
    let mut result = VarDictionary::new();
    result.set("ok", ok);
    result.set("message", message);
    result
}
fn input_install(controls: &VarDictionary) {
    bindings_script().call("install", &[controls.to_variant()]);
}
#[derive(GodotClass)]
#[class(base=Node,init)]
pub struct RKProfile {
    base: Base<Node>,
    #[var(rename=SAVE_PATH,get=get_save_path,no_set)]
    save_path: GString,
    #[var]
    #[init(val = 0.0)]
    coins: f64,
    #[var]
    #[init(val = 0)]
    total_kills: i64,
    #[var]
    #[init(val = 0)]
    matches: i64,
    #[var]
    #[init(val = 0)]
    wins: i64,
    #[var]
    #[init(val = empty_rows())]
    career: VarArray,
    #[var]
    #[init(val = false)]
    all_missions_unlocked: bool,
    #[var]
    #[init(val = empty_rows())]
    mastery: VarArray,
    #[var]
    #[init(val = VarDictionary::new())]
    weapon_seals: VarDictionary,
    #[var]
    #[init(val = VarDictionary::new())]
    equipment: VarDictionary,
    #[var]
    #[init(val = VarDictionary::new())]
    helper_slots: VarDictionary,
    #[var]
    #[init(val = default_weapons())]
    weapons: VarDictionary,
    #[var]
    #[init(val = one("basic"))]
    suits: VarArray,
    #[var]
    #[init(val = "broom".into())]
    equipped_weapon: GString,
    #[var]
    #[init(val = "basic".into())]
    equipped_suit: GString,
    #[var]
    #[init(val = one("snap"))]
    traps: VarArray,
    #[var]
    #[init(val = "snap".into())]
    equipped_trap: GString,
    #[var]
    #[init(val = 1.0)]
    sensitivity: f64,
    #[var]
    #[init(val = if Os::singleton().has_feature("mobile") {0} else {1})]
    quality: i64,
    #[var]
    #[init(val = VarDictionary::new())]
    controls: VarDictionary,
    #[var]
    #[init(val = true)]
    performance_mode: bool,
    #[var]
    #[init(val = 60)]
    fps_limit: i64,
    #[var]
    #[init(val = 0)]
    render_percent: i64,
    #[var]
    #[init(val = false)]
    performance_overlay: bool,
    #[var]
    #[init(val = true)]
    vsync_enabled: bool,
    #[var]
    #[init(val = 2)]
    violence: i64,
    #[var]
    #[init(val = DisplayServer::singleton().is_touchscreen_available() && !Os::singleton().has_feature("android_tv"))]
    touch: bool,
    #[var]
    #[init(val = 0)]
    last_settled_session: i64,
    #[var]
    #[init(val = 0)]
    cargo_session: i64,
    #[var]
    #[init(val = 0.0)]
    cargo_reward: f64,
    #[var]
    #[init(val = 0)]
    cargo_delivered: i64,
    #[var]
    active_session: i64,
    #[var]
    profile_warning: GString,
    #[var]
    save_error: GString,
    #[var]
    write_blocked: bool,
}
#[godot_api]
impl INode for RKProfile {
    fn ready(&mut self) {
        self.load_profile();
    }
}
#[godot_api]
impl RKProfile {
    #[constant]
    const SCHEMA_VERSION: i64 = 11;
    #[constant]
    const MAX_COUNTER: i64 = COUNTER_LIMIT;
    #[func]
    fn get_save_path(&self) -> GString {
        PROFILE_PATH.into()
    }
    #[func]
    fn _defaults(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        d.set("schema_version", Self::SCHEMA_VERSION);
        d.set("coins", 0.0);
        d.set("total_kills", 0i64);
        d.set("matches", 0i64);
        d.set("wins", 0i64);
        d.set("career", &empty_rows());
        d.set("all_missions_unlocked", false);
        d.set("mastery", &empty_rows());
        d.set("weapon_seals", &VarDictionary::new());
        d.set("equipment", &VarDictionary::new());
        d.set("helper_slots", &VarDictionary::new());
        d.set("weapons", &default_weapons());
        d.set("suits", &one("basic"));
        d.set("equipped_weapon", "broom");
        d.set("equipped_suit", "basic");
        d.set("traps", &one("snap"));
        d.set("equipped_trap", "snap");
        d.set("sensitivity", 1.0);
        d.set(
            "quality",
            if Os::singleton().has_feature("mobile") {
                0_i64
            } else {
                1_i64
            },
        );
        d.set("controls", &VarDictionary::new());
        d.set("performance_mode", true);
        d.set("fps_limit", 60i64);
        d.set("render_percent", 0i64);
        d.set("performance_overlay", false);
        d.set("vsync_enabled", true);
        d.set("violence", 2i64);
        d.set(
            "touch",
            DisplayServer::singleton().is_touchscreen_available()
                && !Os::singleton().has_feature("android_tv"),
        );
        d.set("last_settled_session", 0i64);
        d.set("cargo_session", 0i64);
        d.set("cargo_reward", 0.0);
        d.set("cargo_delivered", 0i64);
        d
    }
    #[func]
    fn _snapshot(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        d.set("schema_version", Self::SCHEMA_VERSION);
        d.set("coins", self.coins);
        d.set("total_kills", self.total_kills);
        d.set("matches", self.matches);
        d.set("wins", self.wins);
        d.set("career", &self.career.duplicate_deep());
        d.set("all_missions_unlocked", self.all_missions_unlocked);
        d.set("mastery", &self.mastery.duplicate_deep());
        d.set("weapon_seals", &self.weapon_seals.duplicate_deep());
        d.set("equipment", &self.equipment.duplicate_deep());
        d.set("helper_slots", &self.helper_slots.duplicate_deep());
        d.set("weapons", &self.weapons.duplicate_deep());
        d.set("suits", &self.suits.duplicate_deep());
        d.set("equipped_weapon", &self.equipped_weapon);
        d.set("equipped_suit", &self.equipped_suit);
        d.set("traps", &self.traps.duplicate_deep());
        d.set("equipped_trap", &self.equipped_trap);
        d.set("sensitivity", self.sensitivity);
        d.set("quality", self.quality);
        d.set("controls", &self.controls.duplicate_deep());
        d.set("performance_mode", self.performance_mode);
        d.set("fps_limit", self.fps_limit);
        d.set("render_percent", self.render_percent);
        d.set("performance_overlay", self.performance_overlay);
        d.set("vsync_enabled", self.vsync_enabled);
        d.set("violence", self.violence);
        d.set("touch", self.touch);
        d.set("last_settled_session", self.last_settled_session);
        d.set("cargo_session", self.cargo_session);
        d.set("cargo_reward", self.cargo_reward);
        d.set("cargo_delivered", self.cargo_delivered);
        d
    }
    #[func]
    fn _apply(&mut self, data: VarDictionary) {
        let defaults = self._defaults();
        self.coins = read_f(
            if data.contains_key("coins") {
                &data
            } else {
                &defaults
            },
            "coins",
        );
        self.total_kills = read_i(
            if data.contains_key("total_kills") {
                &data
            } else {
                &defaults
            },
            "total_kills",
        );
        self.matches = read_i(
            if data.contains_key("matches") {
                &data
            } else {
                &defaults
            },
            "matches",
        );
        self.wins = read_i(
            if data.contains_key("wins") {
                &data
            } else {
                &defaults
            },
            "wins",
        );
        self.career = read_array(
            if data.contains_key("career") {
                &data
            } else {
                &defaults
            },
            "career",
        )
        .duplicate_deep();
        self.all_missions_unlocked = data
            .get("all_missions_unlocked")
            .unwrap_or_else(|| defaults.get_or_nil("all_missions_unlocked"))
            .to::<bool>();
        self.mastery = read_array(
            if data.contains_key("mastery") {
                &data
            } else {
                &defaults
            },
            "mastery",
        )
        .duplicate_deep();
        self.weapon_seals = read_dict(
            if data.contains_key("weapon_seals") {
                &data
            } else {
                &defaults
            },
            "weapon_seals",
        )
        .duplicate_deep();
        self.equipment = read_dict(
            if data.contains_key("equipment") {
                &data
            } else {
                &defaults
            },
            "equipment",
        )
        .duplicate_deep();
        self.helper_slots = read_dict(
            if data.contains_key("helper_slots") {
                &data
            } else {
                &defaults
            },
            "helper_slots",
        )
        .duplicate_deep();
        self.weapons = read_dict(
            if data.contains_key("weapons") {
                &data
            } else {
                &defaults
            },
            "weapons",
        )
        .duplicate_deep();
        self.suits = read_array(
            if data.contains_key("suits") {
                &data
            } else {
                &defaults
            },
            "suits",
        )
        .duplicate_deep();
        self.equipped_weapon = data
            .get("equipped_weapon")
            .unwrap_or_else(|| defaults.get_or_nil("equipped_weapon"))
            .to::<GString>();
        self.equipped_suit = data
            .get("equipped_suit")
            .unwrap_or_else(|| defaults.get_or_nil("equipped_suit"))
            .to::<GString>();
        self.traps = read_array(
            if data.contains_key("traps") {
                &data
            } else {
                &defaults
            },
            "traps",
        )
        .duplicate_deep();
        self.equipped_trap = data
            .get("equipped_trap")
            .unwrap_or_else(|| defaults.get_or_nil("equipped_trap"))
            .to::<GString>();
        self.sensitivity = read_f(
            if data.contains_key("sensitivity") {
                &data
            } else {
                &defaults
            },
            "sensitivity",
        );
        self.quality = read_i(
            if data.contains_key("quality") {
                &data
            } else {
                &defaults
            },
            "quality",
        );
        self.controls = read_dict(
            if data.contains_key("controls") {
                &data
            } else {
                &defaults
            },
            "controls",
        )
        .duplicate_deep();
        self.performance_mode = data
            .get("performance_mode")
            .unwrap_or_else(|| defaults.get_or_nil("performance_mode"))
            .to::<bool>();
        self.fps_limit = read_i(
            if data.contains_key("fps_limit") {
                &data
            } else {
                &defaults
            },
            "fps_limit",
        );
        self.render_percent = read_i(
            if data.contains_key("render_percent") {
                &data
            } else {
                &defaults
            },
            "render_percent",
        );
        self.performance_overlay = data
            .get("performance_overlay")
            .unwrap_or_else(|| defaults.get_or_nil("performance_overlay"))
            .to::<bool>();
        self.vsync_enabled = data
            .get("vsync_enabled")
            .unwrap_or_else(|| defaults.get_or_nil("vsync_enabled"))
            .to::<bool>();
        self.violence = read_i(
            if data.contains_key("violence") {
                &data
            } else {
                &defaults
            },
            "violence",
        );
        self.touch = data
            .get("touch")
            .unwrap_or_else(|| defaults.get_or_nil("touch"))
            .to::<bool>();
        self.last_settled_session = read_i(
            if data.contains_key("last_settled_session") {
                &data
            } else {
                &defaults
            },
            "last_settled_session",
        );
        self.cargo_session = read_i(
            if data.contains_key("cargo_session") {
                &data
            } else {
                &defaults
            },
            "cargo_session",
        );
        self.cargo_reward = read_f(
            if data.contains_key("cargo_reward") {
                &data
            } else {
                &defaults
            },
            "cargo_reward",
        );
        self.cargo_delivered = read_i(
            if data.contains_key("cargo_delivered") {
                &data
            } else {
                &defaults
            },
            "cargo_delivered",
        );
    }
    #[func]
    fn _whole(
        &self,
        value: Variant,
        fallback: i64,
        #[opt(default = 0)] lower: i64,
        #[opt(default=COUNTER_LIMIT)] upper: i64,
    ) -> i64 {
        let n = value
            .try_to::<f64>()
            .or_else(|_| value.try_to::<i64>().map(|n| n as f64));
        n.ok()
            .filter(|v| v.is_finite())
            .map_or(fallback, |v| v.clamp(lower as f64, upper as f64) as i64)
    }
    #[func]
    fn _half(&self, value: f64) -> f64 {
        domain::half(value)
    }
    #[func]
    fn _read_candidate(&self, path: GString) -> VarDictionary {
        let (b, a) = limits();
        RKRustCore::read_profile_candidate(
            global_path(&path.to_string()),
            self._defaults(),
            rows(),
            b,
            a,
        )
    }
    #[func]
    fn load_profile(&mut self) -> bool {
        let (b, a) = limits();
        let selected = RKRustCore::select_profile_snapshot(
            global_path(PROFILE_PATH),
            self._defaults(),
            rows(),
            b,
            a,
        );
        self.profile_warning = selected.get_or_nil("warning").to::<GString>();
        self.save_error = GString::new();
        self.write_blocked = !truth(selected.get_or_nil("ok"));
        self.active_session = 0;
        if self.write_blocked {
            godot_warn!("{}", self.profile_warning);
            return false;
        }
        self._apply(read_dict(&selected, "data"));
        if self.cargo_session > self.last_settled_session {
            self.active_session = self.cargo_session;
            if !self.settle(
                self.cargo_reward,
                self.cargo_delivered,
                false,
                self.active_session,
                -1,
                -1,
                GString::new(),
                0,
            ) {
                self.write_blocked = true;
                self.profile_warning =
                    "Carga recuperada pendiente: vuelve a abrir tras liberar almacenamiento."
                        .into();
                return false;
            }
        }
        if !self.profile_warning.is_empty() {
            godot_warn!("{}", self.profile_warning);
        }
        input_install(&self.controls);
        true
    }
    #[func]
    fn _fail(&mut self, message: GString) -> bool {
        self.save_error = message;
        godot_warn!("{}", self.save_error);
        false
    }
    #[func]
    fn _rename(&self, from: GString, to: GString) -> i64 {
        DirAccess::rename_absolute(
            &global_path(&from.to_string()),
            &global_path(&to.to_string()),
        )
        .ord() as i64
    }
    #[func]
    fn _remove(&self, path: GString) -> i64 {
        if !FileAccess::file_exists(&path) {
            return Error::OK.ord() as i64;
        }
        DirAccess::remove_absolute(&global_path(&path.to_string())).ord() as i64
    }
    #[func]
    fn _verify_written_snapshot(
        &self,
        path: GString,
        encoded: GString,
        data: VarDictionary,
        write_error: i64,
    ) -> VarDictionary {
        let (b, a) = limits();
        RKRustCore::verify_profile_snapshot(
            global_path(&path.to_string()),
            encoded,
            data,
            write_error,
            self._defaults(),
            rows(),
            b,
            a,
        )
    }
    #[func]
    fn save_profile(&mut self) -> bool {
        if self.write_blocked {
            return self._fail(self.profile_warning.clone());
        }
        let (b, a) = limits();
        let result = RKRustCore::commit_profile_snapshot(
            global_path(PROFILE_PATH),
            self._snapshot(),
            self._defaults(),
            rows(),
            b,
            a,
        );
        if !truth(result.get_or_nil("ok")) {
            if truth(result.get_or_nil("future")) {
                self.write_blocked = true;
            }
            return self._fail(result.get_or_nil("message").to::<GString>());
        }
        self.sensitivity = read_f(&result, "sensitivity");
        self.save_error = GString::new();
        self.profile_warning = GString::new();
        true
    }
    #[func]
    fn _commit(&mut self, before: VarDictionary) -> bool {
        if self.save_profile() {
            return true;
        }
        self._apply(before);
        false
    }
    #[func]
    fn change_control(
        &mut self,
        id: GString,
        family: GString,
        spec: VarDictionary,
        #[opt(default = false)] append: bool,
    ) -> GString {
        let mut bindings = bindings_script();
        let row = bindings
            .call("row_for", &[id.to_variant()])
            .to::<VarArray>();
        if row.is_empty()
            || !truth(bindings.call("valid_spec", &[spec.to_variant(), family.to_variant()]))
        {
            return "Entrada no válida.".into();
        }
        let other = bindings
            .call(
                "conflict",
                &[
                    self.controls.to_variant(),
                    id.to_variant(),
                    family.to_variant(),
                    spec.to_variant(),
                ],
            )
            .to::<GString>();
        if !other.is_empty() {
            return GString::from(&format!("Ya asignado a: {other}."));
        }
        let before = self._snapshot();
        let mut group = self
            .controls
            .get(&id)
            .and_then(|v| v.try_to::<VarDictionary>().ok())
            .unwrap_or_default();
        let mut list = if append {
            bindings
                .call(
                    "bindings",
                    &[
                        self.controls.to_variant(),
                        id.to_variant(),
                        family.to_variant(),
                    ],
                )
                .to::<VarArray>()
                .duplicate_deep()
        } else {
            VarArray::new()
        };
        if list.len() >= 4 {
            return "Máximo cuatro entradas por dispositivo.".into();
        }
        if !list.contains(&spec.to_variant()) {
            list.push(&bindings.call("normalize", &[spec.to_variant()]));
        }
        group.set(&family, &list);
        self.controls.set(&id, &group);
        if !self._commit(before) {
            return "No se pudo guardar.".into();
        }
        input_install(&self.controls);
        GString::new()
    }
    #[func]
    fn clear_control(&mut self, id: GString, family: GString) -> bool {
        if bindings_script()
            .call("row_for", &[id.to_variant()])
            .to::<VarArray>()
            .is_empty()
            || !["keyboard", "gamepad"].contains(&family.to_string().as_str())
        {
            return false;
        }
        let before = self._snapshot();
        let mut group = self
            .controls
            .get(&id)
            .and_then(|v| v.try_to::<VarDictionary>().ok())
            .unwrap_or_default();
        group.set(&family, &VarArray::new());
        self.controls.set(&id, &group);
        if !self._commit(before) {
            return false;
        }
        input_install(&self.controls);
        true
    }
    #[func]
    fn reset_controls(&mut self) -> bool {
        let before = self._snapshot();
        self.controls.clear();
        if !self._commit(before) {
            return false;
        }
        input_install(&self.controls);
        true
    }
    #[func]
    fn unlocked_difficulty(&self) -> i64 {
        RKRustCore::unlocked_difficulty(self.career.clone())
    }
    #[func]
    fn available_difficulty(&self) -> i64 {
        if self.all_missions_unlocked {
            4
        } else {
            self.unlocked_difficulty()
        }
    }
    #[func]
    fn can_play(&self, difficulty: i64, mode: i64) -> bool {
        RKRustCore::can_play(
            self.career.clone(),
            self.all_missions_unlocked,
            difficulty,
            mode,
        )
    }
    #[func]
    fn equipment_lock(&self, id: GString, level: i64) -> GString {
        RKRustCore::equipment_lock(self._snapshot(), id, level)
    }
    #[func]
    fn mastery_stars(&self) -> i64 {
        RKRustCore::stars(self.mastery.clone())
    }
    #[func]
    fn field_mask(&self, id: GString) -> i64 {
        self.weapon_seals
            .get(&id)
            .and_then(|v| v.try_to::<i64>().ok())
            .unwrap_or(0)
    }
    #[func]
    fn effective_weapon_stats(&self, id: GString, level: i64) -> VarDictionary {
        let base = rules_script()
            .call("weapon_stats", &[id.to_variant(), level.to_variant()])
            .to::<VarDictionary>();
        let mut stats = RKRustCore::apply_field(base, self.field_mask(id));
        if stats.get_or_nil("type").to::<GString>() == GString::from("melee") {
            let v = read_f(&stats, "cooldown")
                * self.equipment_value("melee_training".into()).to::<f64>();
            stats.set("cooldown", v);
        } else if read_i(&stats, "mag") > 0 {
            let v = read_f(&stats, "reload")
                * self.equipment_value("reload_training".into()).to::<f64>();
            stats.set("reload", v);
        }
        stats
    }
    #[func]
    fn effective_health(&self, id: GString) -> i64 {
        let suits = rules_script()
            .get_script_constant_map()
            .get_or_nil("SUITS")
            .to::<VarDictionary>();
        let item = suits.get_or_nil(&id).to::<VarDictionary>();
        read_i(&item, "health") + self.equipment_value("armor_padding".into()).to::<i64>()
    }
    #[func]
    fn equipment_level(&self, id: GString) -> i64 {
        self.equipment
            .get(&id)
            .and_then(|v| v.try_to::<i64>().ok())
            .unwrap_or(1)
    }
    #[func]
    fn equipment_value(&self, id: GString) -> Variant {
        rules_script().call(
            "equipment_value",
            &[id.to_variant(), self.equipment_level(id).to_variant()],
        )
    }
    #[func]
    fn helper_level(&self, role: GString, slot: i64) -> i64 {
        if !["collector", "assistant", "combat_assistant"].contains(&role.to_string().as_str())
            || !(0..3).contains(&slot)
        {
            return 0;
        }
        if slot == 0 {
            return (self.equipment_level(role) - 1).clamp(0, 3);
        }
        let extra = crate::array_from_variant(&self.helper_slots.get_or_nil(&role));
        extra
            .get((slot - 1) as usize)
            .and_then(|v| v.try_to::<i64>().ok())
            .unwrap_or(0)
            .clamp(0, 3)
    }
    #[func]
    fn helper_levels(&self, role: GString) -> Array<i64> {
        (0..3).map(|s| self.helper_level(role.clone(), s)).collect()
    }
    #[func]
    fn helper_upgrade_price(&self, role: GString, slot: i64) -> i64 {
        domain::helper_price(
            &role.to_string(),
            slot,
            self.helper_level(role.clone(), slot),
        )
    }
    #[func]
    fn helper_lock(&self, role: GString, slot: i64) -> GString {
        RKRustCore::helper_lock(self._snapshot(), role, slot)
    }
    #[func]
    fn _rust_transaction(
        &mut self,
        action: GString,
        id: GString,
        #[opt(default = 0)] slot: i64,
        #[opt(default=-1)] expected: i64,
    ) -> bool {
        let before = self._snapshot();
        let next = RKRustCore::change_profile(
            before.clone(),
            action,
            id,
            slot,
            expected,
            self.active_session,
        );
        if next.is_empty() {
            return false;
        }
        self._apply(next);
        self._commit(before)
    }
    #[func]
    fn upgrade_helper(
        &mut self,
        role: GString,
        slot: i64,
        #[opt(default=-1)] expected_tier: i64,
    ) -> bool {
        self._rust_transaction("upgrade_helper".into(), role, slot, expected_tier)
    }
    #[func]
    fn upgrade_equipment(&mut self, id: GString, #[opt(default=-1)] expected_level: i64) -> bool {
        self._rust_transaction("upgrade_equipment".into(), id, 0, expected_level)
    }
    #[func]
    fn upgrade_weapon(&mut self, id: GString, #[opt(default=-1)] expected_level: i64) -> bool {
        self._rust_transaction("upgrade_weapon".into(), id, 0, expected_level)
    }
    #[func]
    fn buy_weapon(&mut self, id: GString) -> bool {
        self._rust_transaction("buy_weapon".into(), id, 0, -1)
    }
    #[func]
    fn buy_suit(&mut self, id: GString) -> bool {
        self._rust_transaction("buy_suit".into(), id, 0, -1)
    }
    #[func]
    fn equip_weapon(&mut self, id: GString) -> bool {
        self._rust_transaction("equip_weapon".into(), id, 0, -1)
    }
    #[func]
    fn equip_suit(&mut self, id: GString) -> bool {
        self._rust_transaction("equip_suit".into(), id, 0, -1)
    }
    #[func]
    fn buy_trap(&mut self, id: GString) -> bool {
        self._rust_transaction("buy_trap".into(), id, 0, -1)
    }
    #[func]
    fn equip_trap(&mut self, id: GString) -> bool {
        self._rust_transaction("equip_trap".into(), id, 0, -1)
    }
    #[func]
    fn begin_mission(&mut self) -> i64 {
        if self.write_blocked
            || self.active_session != 0
            || self.last_settled_session >= COUNTER_LIMIT
        {
            return 0;
        }
        self.active_session = self.last_settled_session + 1;
        self.active_session
    }
    #[func]
    fn checkpoint_cargo(&mut self, session_id: i64, reward: f64, delivered: i64) -> bool {
        let before = self._snapshot();
        let next = RKRustCore::checkpoint(
            before.clone(),
            self.active_session,
            session_id,
            reward,
            delivered,
        );
        if next.is_empty() {
            return false;
        }
        self._apply(next);
        self._commit(before)
    }
    #[func]
    fn settle(
        &mut self,
        earned: f64,
        kills: i64,
        success: bool,
        session_id: i64,
        #[opt(default=-1)] difficulty: i64,
        #[opt(default=-1)] mode: i64,
        #[opt(default = "")] mission_weapon: GString,
        #[opt(default = 0)] personal_kills: i64,
    ) -> bool {
        let before = self._snapshot();
        let next = RKRustCore::settle(
            before.clone(),
            self.active_session,
            session_id,
            earned,
            kills,
            success,
            difficulty,
            mode,
            mission_weapon,
            personal_kills,
        );
        if next.is_empty() {
            return false;
        }
        self._apply(next);
        if !self._commit(before) {
            return false;
        }
        self.active_session = 0;
        true
    }
    #[func]
    fn redeem_secret_code(&mut self, raw_code: GString) -> VarDictionary {
        let code = raw_code.to_string().trim().to_uppercase();
        if !["RKMAX", "RK10000", "RKALL"].contains(&code.as_str()) {
            return response(false, "Código no reconocido.");
        }
        if self.active_session != 0 {
            return response(false, "Termina tu misión antes de canjear.");
        }
        if self.write_blocked {
            return response(
                false,
                &if self.profile_warning.is_empty() {
                    "El perfil no se puede guardar.".to_string()
                } else {
                    self.profile_warning.to_string()
                },
            );
        }
        let before = self._snapshot();
        let next = RKRustCore::redeem(before.clone(), code.as_str().into());
        if next.is_empty() {
            return response(false, "No hay espacio para otras 10.000 monedas.");
        }
        self._apply(next);
        if !self._commit(before) {
            return response(
                false,
                &if self.save_error.is_empty() {
                    "No se pudo guardar el canje.".to_string()
                } else {
                    self.save_error.to_string()
                },
            );
        }
        response(
            true,
            match code.as_str() {
                "RKALL" => "¡Todas las misiones desbloqueadas! Tu historial y equipo se conservan.",
                "RK10000" => "+10.000 monedas añadidas.",
                _ => "¡Armería, trajes, trampas y equipo al máximo!",
            },
        )
    }
}
