use godot::classes::Object;
use godot::prelude::*;
use std::collections::{BTreeMap, HashMap};
pub mod brain;
pub mod cargo;
pub mod catalog;
pub mod controls;
mod controls_bridge;
pub mod domain;
pub mod mission;
pub mod nav;
pub mod player;
pub mod profile;
mod profile_json;
mod rat_escape;
mod rat_explore;
mod rat_stairs;
mod rat_vertical;
pub mod save_normalize;
pub mod spatial;
pub mod storage;
mod storage_bridge;
pub mod vehicle;
use domain::Career;
use profile::ProfileState;

struct RkExtension;
#[gdextension]
unsafe impl ExtensionLibrary for RkExtension {}

fn read_i(d: &VarDictionary, key: &str) -> i64 {
    d.get_or_nil(key).try_to::<i64>().unwrap_or(0)
}
fn read_f(d: &VarDictionary, key: &str) -> f64 {
    let v = d.get_or_nil(key);
    v.try_to::<f64>()
        .or_else(|_| v.try_to::<i64>().map(|n| n as f64))
        .unwrap_or(0.0)
}
fn read_str(d: &VarDictionary, key: &str) -> String {
    d.get_or_nil(key)
        .try_to::<GString>()
        .unwrap_or_default()
        .to_string()
}
fn read_dict(d: &VarDictionary, key: &str) -> VarDictionary {
    d.get_or_nil(key)
        .try_to::<VarDictionary>()
        .unwrap_or_default()
}
// Godot 4 distinguishes typed Array[int]/Array[String] from untyped
// Array[Variant]. Normalized saves use typed arrays for extra helper slots.
fn array_from_variant(v: &Variant) -> VarArray {
    if let Ok(array) = v.try_to::<VarArray>() {
        return array;
    }
    let mut result = VarArray::new();
    if let Ok(array) = v.try_to::<Array<i64>>() {
        for n in array.iter_shared() {
            result.push(n);
        }
    } else if let Ok(array) = v.try_to::<Array<GString>>() {
        for entry in array.iter_shared() {
            result.push(&entry);
        }
    } else if let Ok(array) = v.try_to::<Array<bool>>() {
        for entry in array.iter_shared() {
            result.push(entry);
        }
    }
    result
}
fn read_array(d: &VarDictionary, key: &str) -> VarArray {
    array_from_variant(&d.get_or_nil(key))
}
fn read_career(rows: &VarArray) -> Career {
    let mut result = Career::default();
    for (i, row) in rows.iter_shared().take(5).enumerate() {
        {
            let row = array_from_variant(&row);
            for (j, n) in row.iter_shared().take(3).enumerate() {
                result[i][j] = n.try_to::<i64>().unwrap_or(0);
            }
        }
    }
    result
}
fn to_career(c: &Career) -> VarArray {
    let mut rows = VarArray::new();
    for row in c {
        let mut values = VarArray::new();
        for n in row {
            values.push(*n);
        }
        rows.push(&values);
    }
    rows
}
fn read_map(d: &VarDictionary) -> BTreeMap<String, i64> {
    d.iter_shared()
        .filter_map(|(k, v)| {
            Some((
                k.try_to::<GString>().ok()?.to_string(),
                v.try_to::<i64>().ok()?,
            ))
        })
        .collect()
}
fn to_map(d: &BTreeMap<String, i64>) -> VarDictionary {
    let mut values = VarDictionary::new();
    for (k, v) in d {
        values.set(k.as_str(), *v);
    }
    values
}
fn read_strings(values: VarArray) -> Vec<String> {
    values
        .iter_shared()
        .filter_map(|v| v.try_to::<GString>().ok().map(|s| s.to_string()))
        .collect()
}
fn to_strings(values: &[String]) -> VarArray {
    let mut array = VarArray::new();
    for v in values {
        array.push(v.as_str());
    }
    array
}
fn decode(d: &VarDictionary) -> ProfileState {
    let helper_slots = read_dict(d, "helper_slots")
        .iter_shared()
        .filter_map(|(k, v)| {
            let a = array_from_variant(&v);
            Some((
                k.try_to::<GString>().ok()?.to_string(),
                [
                    a.get(0)?.try_to::<i64>().ok()?,
                    a.get(1)?.try_to::<i64>().ok()?,
                ],
            ))
        })
        .collect();
    ProfileState {
        coins: read_f(d, "coins"),
        total_kills: read_i(d, "total_kills"),
        matches: read_i(d, "matches"),
        wins: read_i(d, "wins"),
        career: read_career(&read_array(d, "career")),
        mastery: read_career(&read_array(d, "mastery")),
        all_missions_unlocked: d
            .get_or_nil("all_missions_unlocked")
            .try_to::<bool>()
            .unwrap_or(false),
        weapon_seals: read_map(&read_dict(d, "weapon_seals")),
        weapons: read_map(&read_dict(d, "weapons")),
        equipment: read_map(&read_dict(d, "equipment")),
        helper_slots,
        suits: read_strings(read_array(d, "suits")),
        traps: read_strings(read_array(d, "traps")),
        equipped_weapon: read_str(d, "equipped_weapon"),
        equipped_suit: read_str(d, "equipped_suit"),
        equipped_trap: read_str(d, "equipped_trap"),
        last_settled_session: read_i(d, "last_settled_session"),
        cargo_session: read_i(d, "cargo_session"),
        cargo_reward: read_f(d, "cargo_reward"),
        cargo_delivered: read_i(d, "cargo_delivered"),
    }
}
fn encode(p: &ProfileState, source: &VarDictionary) -> VarDictionary {
    // Non-domain fields (controls, display, sensitivity, schema) remain exact.
    let mut d = source.duplicate_deep();
    d.set("coins", p.coins);
    d.set("total_kills", p.total_kills);
    d.set("matches", p.matches);
    d.set("wins", p.wins);
    d.set("career", &to_career(&p.career));
    d.set("mastery", &to_career(&p.mastery));
    d.set("all_missions_unlocked", p.all_missions_unlocked);
    d.set("weapon_seals", &to_map(&p.weapon_seals));
    d.set("weapons", &to_map(&p.weapons));
    d.set("equipment", &to_map(&p.equipment));
    let mut slots = VarDictionary::new();
    for (role, values) in &p.helper_slots {
        let mut arr = VarArray::new();
        for value in values {
            arr.push(*value);
        }
        slots.set(role.as_str(), &arr);
    }
    d.set("helper_slots", &slots);
    d.set("suits", &to_strings(&p.suits));
    d.set("traps", &to_strings(&p.traps));
    d.set("equipped_weapon", p.equipped_weapon.as_str());
    d.set("equipped_suit", p.equipped_suit.as_str());
    d.set("equipped_trap", p.equipped_trap.as_str());
    d.set("last_settled_session", p.last_settled_session);
    d.set("cargo_session", p.cargo_session);
    d.set("cargo_reward", p.cargo_reward);
    d.set("cargo_delivered", p.cargo_delivered);
    d
}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct RKRustCore;

#[godot_api]
impl RKRustCore {
    #[func]
    fn native_version() -> GString {
        "rk-native 0.1.0".into()
    }
    #[func]
    fn career_total(career: VarArray, d: i64) -> i64 {
        domain::career_total(&read_career(&career), d)
    }
    #[func]
    fn career_goal(d: i64) -> i64 {
        domain::career_goal(d)
    }
    #[func]
    fn unlocked_difficulty(career: VarArray) -> i64 {
        domain::unlocked(&read_career(&career))
    }
    #[func]
    fn can_play(career: VarArray, bypass: bool, d: i64, mode: i64) -> bool {
        domain::can_play(&read_career(&career), bypass, d, mode)
    }
    #[func]
    fn equipment_license(id: GString, level: i64) -> i64 {
        domain::equip_license(&id.to_string(), level)
    }
    #[func]
    fn equipment_value(id: GString, level: i64) -> f64 {
        domain::equip_value(&id.to_string(), level).unwrap_or(0.0)
    }
    #[func]
    fn helper_price(id: GString, slot: i64, tier: i64) -> i64 {
        domain::helper_price(&id.to_string(), slot, tier)
    }
    #[func]
    fn rank_index(kills: i64) -> i64 {
        domain::rank_index(kills)
    }
    #[func]
    fn rank_bonus(before: i64, after: i64) -> i64 {
        domain::rank_bonus(before, after)
    }
    #[func]
    fn contract_bonus(value: i64, d: i64) -> i64 {
        domain::contract_bonus(value, d)
    }
    #[func]
    fn target(d: i64, m: i64) -> i64 {
        domain::target(d, m)
    }
    #[func]
    fn reward_for(id: GString, gold: bool) -> f64 {
        domain::reward_for(&id.to_string(), gold)
    }
    #[func]
    fn upgrade_price(id: GString, level: i64) -> i64 {
        domain::upgrade_price(&id.to_string(), level)
    }
    #[func]
    fn half(value: f64) -> f64 {
        domain::half(value)
    }
    #[func]
    fn roll_species(d: i64, mut rng: Gd<Object>) -> GString {
        domain::species_roll(d, || rng.call("randf", &[]).try_to::<f64>().unwrap_or(1.0)).into()
    }
    #[func]
    fn weapon_stats(mut data: VarDictionary, level: i64) -> VarDictionary {
        let (damage, cooldown, mag) = domain::upgraded_stats(
            read_i(&data, "damage"),
            read_f(&data, "cooldown"),
            read_i(&data, "mag"),
            level,
        );
        data.set("damage", damage);
        data.set("cooldown", cooldown);
        data.set("mag", mag);
        data
    }
    #[func]
    fn goals(d: i64, m: i64) -> Array<i64> {
        domain::goals(d, m).into_iter().collect()
    }
    #[func]
    fn medal(d: i64, m: i64, delivered: i64) -> i64 {
        domain::medal(d, m, delivered)
    }
    #[func]
    fn stars(records: VarArray) -> i64 {
        domain::stars(&read_career(&records))
    }
    #[func]
    fn title(stars: i64) -> GString {
        domain::title(stars).into()
    }
    #[func]
    fn required_personal(d: i64, m: i64) -> i64 {
        domain::required_personal(d, m)
    }
    #[func]
    fn seal_bit(d: i64, m: i64) -> i64 {
        domain::seal_bit(d, m)
    }
    #[func]
    fn seals(mask: i64) -> i64 {
        domain::seals(mask)
    }
    #[func]
    fn field_rank(mask: i64) -> i64 {
        domain::field_rank(mask)
    }
    #[func]
    fn field_text(mask: i64) -> GString {
        GString::from(&domain::field_text(mask))
    }
    #[func]
    fn apply_field(mut data: VarDictionary, mask: i64) -> VarDictionary {
        let (damage, cooldown, reload) = domain::mastery_stats(
            read_i(&data, "damage"),
            read_f(&data, "cooldown"),
            read_f(&data, "reload"),
            mask,
        );
        data.set("damage", damage);
        data.set("cooldown", cooldown);
        data.set("reload", reload);
        data
    }
    #[func]
    fn equipment_lock(p: VarDictionary, id: GString, level: i64) -> GString {
        GString::from(&decode(&p).equipment_lock(&id.to_string(), level))
    }
    #[func]
    fn helper_lock(p: VarDictionary, id: GString, slot: i64) -> GString {
        GString::from(&decode(&p).helper_lock(&id.to_string(), slot))
    }
    #[func]
    fn change_profile(
        p: VarDictionary,
        action: GString,
        id: GString,
        slot: i64,
        expected: i64,
        active: i64,
    ) -> VarDictionary {
        let mut state = decode(&p);
        if state
            .action(&action.to_string(), &id.to_string(), slot, expected, active)
            .is_ok()
        {
            encode(&state, &p)
        } else {
            VarDictionary::new()
        }
    }
    #[func]
    fn redeem(p: VarDictionary, code: GString) -> VarDictionary {
        let mut state = decode(&p);
        if state.redeem(&code.to_string()).is_ok() {
            encode(&state, &p)
        } else {
            VarDictionary::new()
        }
    }
    #[func]
    fn escape_history(point: Vector3, recent: Array<Vector3>) -> f64 {
        recent
            .iter_shared()
            .map(|p| (1.6 - p.distance_to(point) as f64).max(0.0) * 0.65)
            .sum()
    }
    #[func]
    fn explore_memory(point: Vector3, recent: Array<Vector3>, failed: Array<Vector3>) -> f64 {
        let recent_len = recent.len() as f64;
        let a = recent
            .iter_shared()
            .enumerate()
            .map(|(i, p)| {
                (2.6 - p.distance_to(point) as f64).max(0.0)
                    * 0.8
                    * (0.45 + 0.55 * (i + 1) as f64 / recent_len)
            })
            .sum::<f64>();
        let b = failed
            .iter_shared()
            .map(|p| (1.65 - p.distance_to(point) as f64).max(0.0) * 2.1)
            .sum::<f64>();
        a + b
    }
    #[func]
    fn escape_score(distance: f64, travel: f64, bonus: f64, history: f64, repeated: bool) -> f64 {
        brain::escape_score(distance, travel, bonus, history, repeated)
    }
    #[func]
    fn explore_score(
        distance: f64,
        heading: f64,
        visits: i64,
        new_room: bool,
        passage: bool,
        memory: f64,
        jitter: f64,
        cross: bool,
        portal_distance: f64,
    ) -> f64 {
        brain::explore_score(
            distance,
            heading,
            visits,
            new_room,
            passage,
            memory,
            jitter,
            cross,
            portal_distance,
        )
    }
    #[func]
    fn calm_pace(
        previous: f64,
        delta: f64,
        normal: f64,
        species: GString,
        damage: i64,
        active: bool,
        last_waypoint: bool,
        distance: f64,
        paused: bool,
    ) -> f64 {
        brain::calm_pace(
            previous,
            delta,
            normal,
            &species.to_string(),
            damage,
            active,
            last_waypoint,
            distance,
            paused,
        )
    }
    #[func]
    fn pace_multiplier(frantic: bool, panic: f64, gold: bool) -> f64 {
        brain::pace_multiplier(frantic, panic, gold)
    }
    #[func]
    fn local_direction(
        mut house: Gd<Object>,
        from: Vector3,
        desired: Vector3,
        current: Vector3,
        size: f64,
        speed: f64,
        threat: Vector3,
        frantic: bool,
        recent: Array<Vector3>,
    ) -> Vector3 {
        let stride = (0.50 + speed * 0.09).clamp(0.65, 1.0) as f32;
        let separation =
            |a: Vector3, b: Vector3| Vector2::new(a.x - b.x, a.z - b.z).length() as f64;
        let mut options = Vec::with_capacity(8);
        for angle in [
            0.0_f32,
            0.65,
            -0.65,
            1.32,
            -1.32,
            2.15,
            -2.15,
            std::f32::consts::PI,
        ] {
            let direction = desired.rotated(Vector3::UP, angle).normalized();
            let near = from + direction * stride;
            let mut score =
                direction.dot(desired) as f64 * 1.2 + direction.dot(current) as f64 * 0.38;
            if frantic {
                score += (separation(near, threat) - separation(from, threat)) * 1.8;
            }
            score -= Self::escape_history(near, recent.clone()) * 0.16;
            options.push((score, direction, near));
        }
        options.sort_by(|a, b| b.0.total_cmp(&a.0));
        for (_, direction, near) in options {
            let clear = house
                .call("rat_clear_at", &[near.to_variant(), size.to_variant()])
                .try_to::<bool>()
                .unwrap_or(false);
            if clear
                && house
                    .call(
                        "rat_clear_at",
                        &[(from + direction * 0.34).to_variant(), size.to_variant()],
                    )
                    .try_to::<bool>()
                    .unwrap_or(false)
            {
                return direction;
            }
        }
        -current
    }
    #[func]
    fn working_bag(
        hand: Array<i64>,
        bags: VarDictionary,
        volume: i64,
        capacity: i64,
        limit: i64,
    ) -> i64 {
        let entries: Vec<_> = hand
            .iter_shared()
            .filter_map(|id| {
                let bag = bags.get(id)?.try_to::<VarDictionary>().ok()?;
                Some((id, read_i(&bag, "units")))
            })
            .collect();
        if entries.len() != hand.len() {
            return 0;
        }
        cargo::working_bag(&entries, volume, capacity, limit)
    }
    #[func]
    fn plan_deposit(
        ids: Array<i64>,
        bags: VarDictionary,
        records: VarDictionary,
        source: GString,
        free: i64,
    ) -> VarDictionary {
        let ids: Vec<_> = ids.iter_shared().collect();
        let mut inputs = HashMap::new();
        let mut rodents = HashMap::new();
        for id in &ids {
            let Some(bag) = bags.get(*id).and_then(|v| v.try_to::<VarDictionary>().ok()) else {
                return VarDictionary::new();
            };
            let manifest: Vec<i64> = read_array(&bag, "ids")
                .iter_shared()
                .filter_map(|v| v.try_to::<i64>().ok())
                .collect();
            if manifest.len() != read_array(&bag, "ids").len() {
                return VarDictionary::new();
            }
            for rodent in &manifest {
                let Some(rec) = records
                    .get(*rodent)
                    .and_then(|v| v.try_to::<VarDictionary>().ok())
                else {
                    return VarDictionary::new();
                };
                rodents.insert(
                    *rodent,
                    cargo::Record {
                        state: read_str(&rec, "state"),
                        reward: read_f(&rec, "reward"),
                    },
                );
            }
            inputs.insert(
                *id,
                cargo::Bag {
                    state: read_str(&bag, "state"),
                    ids: manifest,
                },
            );
        }
        let Some(plan) = cargo::plan_deposit(&ids, &inputs, &rodents, &source.to_string(), free)
        else {
            return VarDictionary::new();
        };
        let mut result = VarDictionary::new();
        let bags: Array<i64> = plan.bags.into_iter().collect();
        let manifest: Array<i64> = plan.manifest.into_iter().collect();
        result.set("count", manifest.len() as i64);
        result.set("manifest", &manifest);
        result.set("unique", &bags);
        result.set("amount", plan.reward);
        result
    }
    #[func]
    fn sanitize_controls(
        raw: Variant,
        rows: VarArray,
        button_max: i64,
        axis_max: i64,
    ) -> VarDictionary {
        controls_bridge::sanitize(raw, rows, button_max, axis_max)
    }
    #[func]
    fn valid_input_spec(raw: Variant, family: GString, button_max: i64, axis_max: i64) -> bool {
        controls_bridge::valid(raw, &family.to_string(), button_max, axis_max)
    }
    #[func]
    fn install_input_bindings(
        overrides: VarDictionary,
        defaults: VarDictionary,
        rows: VarArray,
        aliases: VarArray,
        ui_pairs: VarArray,
        enter: i64,
    ) -> bool {
        controls_bridge::install(overrides, defaults, rows, aliases, ui_pairs, enter)
    }
    #[func]
    fn capture_input_event(
        event: Gd<godot::classes::InputEvent>,
        family: GString,
        emulation_device: i64,
    ) -> VarDictionary {
        controls_bridge::capture(event, &family.to_string(), emulation_device)
    }
    #[func]
    fn normalize_input_spec(raw: VarDictionary) -> VarDictionary {
        controls_bridge::normalize(raw)
    }
    #[func]
    fn input_identity(raw: VarDictionary) -> GString {
        controls_bridge::identity(raw)
    }
    #[func]
    fn input_conflict(
        overrides: VarDictionary,
        defaults: VarDictionary,
        rows: VarArray,
        id: GString,
        family: GString,
        spec: VarDictionary,
    ) -> GString {
        controls_bridge::conflict(overrides, defaults, rows, id, family, spec)
    }
    #[func]
    fn read_profile_candidate(
        path: GString,
        defaults: VarDictionary,
        rows: VarArray,
        button_max: i64,
        axis_max: i64,
    ) -> VarDictionary {
        storage_bridge::Context::new(defaults, rows, button_max, axis_max)
            .read(std::path::Path::new(&path.to_string()))
    }
    #[func]
    fn select_profile_snapshot(
        path: GString,
        defaults: VarDictionary,
        rows: VarArray,
        button_max: i64,
        axis_max: i64,
    ) -> VarDictionary {
        storage_bridge::Context::new(defaults, rows, button_max, axis_max).load(&path.to_string())
    }
    #[func]
    fn verify_profile_snapshot(
        path: GString,
        encoded: GString,
        data: VarDictionary,
        write_error: i64,
        defaults: VarDictionary,
        rows: VarArray,
        button_max: i64,
        axis_max: i64,
    ) -> VarDictionary {
        storage_bridge::verify(
            storage_bridge::Context::new(defaults, rows, button_max, axis_max),
            path,
            encoded,
            data,
            write_error,
        )
    }
    #[func]
    fn commit_profile_snapshot(
        path: GString,
        data: VarDictionary,
        defaults: VarDictionary,
        rows: VarArray,
        button_max: i64,
        axis_max: i64,
    ) -> VarDictionary {
        storage_bridge::commit(
            storage_bridge::Context::new(defaults, rows, button_max, axis_max),
            path,
            data,
        )
    }
    #[func]
    fn normalize_profile(
        raw: VarDictionary,
        defaults: VarDictionary,
        controls: VarDictionary,
    ) -> VarDictionary {
        save_normalize::normalize(&raw, &defaults, controls)
    }
    #[func]
    fn checkpoint(
        p: VarDictionary,
        active: i64,
        session: i64,
        reward: f64,
        delivered: i64,
    ) -> VarDictionary {
        let mut state = decode(&p);
        if state.checkpoint(active, session, reward, delivered).is_ok() {
            encode(&state, &p)
        } else {
            VarDictionary::new()
        }
    }
    #[func]
    fn settle(
        p: VarDictionary,
        active: i64,
        session: i64,
        earned: f64,
        kills: i64,
        success: bool,
        d: i64,
        m: i64,
        weapon: GString,
        personal: i64,
    ) -> VarDictionary {
        let mut state = decode(&p);
        if state
            .settle(
                active,
                session,
                earned,
                kills,
                success,
                d,
                m,
                &weapon.to_string(),
                personal,
            )
            .is_ok()
        {
            encode(&state, &p)
        } else {
            VarDictionary::new()
        }
    }
}

#[derive(Default, GodotClass)]
#[class(base=RefCounted, init)]
struct RKRustSpatialIndex {
    index: spatial::Index,
    rects: Vec<Rect2>,
    bottoms: Vec<f64>,
    tops: Vec<f64>,
    all: Array<i64>,
    small: HashMap<(i32, i32), Array<i64>>,
    wide: HashMap<(i32, i32), Array<i64>>,
}
#[godot_api]
impl RKRustSpatialIndex {
    #[func]
    fn rebuild(
        &mut self,
        rects: Array<Rect2>,
        bottoms: PackedFloat64Array,
        tops: PackedFloat64Array,
    ) {
        self.rects = rects.iter_shared().collect();
        self.bottoms = bottoms.as_slice().to_vec();
        self.tops = tops.as_slice().to_vec();
        let rects: Vec<_> = self
            .rects
            .iter()
            .map(|r| spatial::Rect {
                x: r.position.x,
                y: r.position.y,
                w: r.size.x,
                h: r.size.y,
            })
            .collect();
        self.index = spatial::Index::rebuild(&rects);
        self.all = self.index.all.iter().copied().collect();
        self.small = self
            .index
            .small
            .iter()
            .map(|(k, v)| (*k, v.iter().copied().collect()))
            .collect();
        self.wide = self
            .index
            .wide
            .iter()
            .map(|(k, v)| (*k, v.iter().copied().collect()))
            .collect();
    }
    #[func]
    fn blocks_rect(&self, point: Vector2, radius: f64, optimized: bool) -> bool {
        self.index
            .candidates(point.x, point.y, radius, optimized)
            .iter()
            .any(|i| {
                self.rects[*i as usize]
                    .grow(radius as f32)
                    .contains_point(point)
            })
    }
    #[func]
    fn blocks_height(&self, point: Vector2, radius: f64, height: f64, optimized: bool) -> bool {
        self.index
            .candidates(point.x, point.y, radius, optimized)
            .iter()
            .any(|i| {
                let i = *i as usize;
                self.bottoms.get(i).copied().unwrap_or(f64::NEG_INFINITY) < height + 0.015
                    && self.tops.get(i).copied().unwrap_or(f64::INFINITY) >= 0.015
                    && self.rects[i].grow(radius as f32).contains_point(point)
            })
    }
    #[func]
    fn blocks_overhead(&self, point: Vector2, radius: f64, height: f64, optimized: bool) -> bool {
        self.index
            .candidates(point.x, point.y, radius, optimized)
            .iter()
            .any(|i| {
                let i = *i as usize;
                height > self.tops.get(i).copied().unwrap_or(f64::INFINITY)
                    && self.rects[i].grow(radius as f32).contains_point(point)
            })
    }
    #[func]
    fn candidates(&self, point: Vector2, radius: f64, optimized: bool) -> Array<i64> {
        if !optimized || radius > 1.5 {
            return self.all.clone();
        }
        let map = if radius <= 0.60 {
            &self.small
        } else {
            &self.wide
        };
        map.get(&spatial::Index::locate(point.x, point.y))
            .cloned()
            .unwrap_or_default()
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct RKRustNavGrid {
    grid: nav::Grid,
}
#[godot_api]
impl RKRustNavGrid {
    #[func]
    fn configure(&mut self, region: Rect2i) {
        self.grid.configure(
            region.position.x,
            region.position.y,
            region.size.x,
            region.size.y,
        );
    }
    #[func]
    fn set_point_solid(&mut self, pos: Vector2i, value: bool) {
        self.grid.set((pos.x, pos.y), value);
    }
    #[func]
    fn mark_bounds(&mut self, lo: Vector2i, hi: Vector2i) {
        self.grid.mark((lo.x, lo.y), (hi.x, hi.y));
    }
    #[func]
    fn is_point_solid(&self, pos: Vector2i) -> bool {
        self.grid.solid((pos.x, pos.y))
    }
    #[func]
    fn get_id_path(&self, start: Vector2i, end: Vector2i) -> Array<Vector2i> {
        self.grid
            .path((start.x, start.y), (end.x, end.y))
            .into_iter()
            .map(|(x, y)| Vector2i::new(x, y))
            .collect()
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct RKRustServiceGraph {
    graph: nav::Graph,
}
fn nav_point(v: Vector3) -> nav::Point {
    nav::Point {
        x: v.x,
        y: v.y,
        z: v.z,
    }
}
fn godot_point(p: nav::Point) -> Vector3 {
    Vector3::new(p.x, p.y, p.z)
}
#[godot_api]
impl RKRustServiceGraph {
    #[func]
    fn get_available_point_id(&self) -> i64 {
        self.graph.available()
    }
    #[func]
    fn add_point(&mut self, id: i64, p: Vector3) {
        self.graph.add(id, nav_point(p))
    }
    #[func]
    fn get_point_ids(&self) -> PackedInt64Array {
        self.graph.ids().into_iter().collect()
    }
    #[func]
    fn get_point_connections(&self, id: i64) -> PackedInt64Array {
        self.graph.connections(id).into_iter().collect()
    }
    #[func]
    fn get_point_position(&self, id: i64) -> Vector3 {
        godot_point(self.graph.position(id))
    }
    #[func]
    fn connect_points(&mut self, a: i64, b: i64) {
        self.graph.connect(a, b)
    }
    #[func]
    fn is_point_disabled(&self, id: i64) -> bool {
        self.graph.disabled(id)
    }
    #[func]
    fn set_point_disabled(&mut self, id: i64, disabled: bool) {
        self.graph.set_disabled(id, disabled)
    }
    #[func]
    fn get_point_path(&self, a: i64, b: i64) -> PackedVector3Array {
        self.graph.path(a, b).into_iter().map(godot_point).collect()
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct RKRustMission {
    state: mission::MissionState,
}
#[godot_api]
impl RKRustMission {
    #[func]
    fn reset(&mut self, duration: f64) {
        self.state.reset(duration);
    }
    #[func]
    fn spawn(&mut self) {
        self.state.spawn();
    }
    #[func]
    fn clear_queue(&mut self) {
        self.state.clear_queue();
    }
    #[func]
    fn get_active_rats(&self) -> i64 {
        self.state.active_rats
    }
    #[func]
    fn set_active_rats(&mut self, n: i64) {
        self.state.active_rats = n;
    }
    #[func]
    fn get_kills(&self) -> i64 {
        self.state.kills
    }
    #[func]
    fn set_kills(&mut self, n: i64) {
        self.state.kills = n;
    }
    #[func]
    fn get_remaining_time(&self) -> f64 {
        self.state.remaining_time
    }
    #[func]
    fn set_remaining_time(&mut self, n: f64) {
        self.state.remaining_time = n;
    }
    #[func]
    fn get_gold_time(&self) -> f64 {
        self.state.gold_time
    }
    #[func]
    fn set_gold_time(&mut self, n: f64) {
        self.state.gold_time = n;
    }
    #[func]
    fn get_respawn_queue(&self) -> i64 {
        self.state.respawn_queue
    }
    #[func]
    fn set_respawn_queue(&mut self, n: i64) {
        if n == 0 {
            self.state.clear_queue();
        } else {
            self.state.respawn_queue = n;
        }
    }
    #[func]
    fn get_respawn_floors(&self) -> Array<bool> {
        self.state.floors().into_iter().collect()
    }
    #[func]
    fn get_spawn_cooldown(&self) -> f64 {
        self.state.spawn_cooldown
    }
    #[func]
    fn set_spawn_cooldown(&mut self, n: f64) {
        self.state.spawn_cooldown = n;
    }
    #[func]
    fn eliminate(
        &mut self,
        species: GString,
        bounty: f64,
        difficulty: i64,
        mode: i64,
        lower: bool,
    ) -> VarDictionary {
        let event = self
            .state
            .eliminate(&species.to_string(), bounty, difficulty, mode, lower);
        let mut result = VarDictionary::new();
        result.set("reward", event.reward);
        result.set("completion", event.completion.code());
        result
    }
    #[func]
    fn advance(&mut self, delta: f64, timed: bool, difficulty: i64) -> Vector2i {
        let step = self.state.advance(delta, timed, difficulty);
        Vector2i::new(
            step.completion.code() as i32,
            step.respawn.map_or(-1, i32::from),
        )
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct RKRustLocomotion {
    state: player::Locomotion,
}
#[godot_api]
impl RKRustLocomotion {
    #[func]
    fn get_crouch_requested(&self) -> bool {
        self.state.crouch_requested
    }
    #[func]
    fn set_crouch_requested(&mut self, v: bool) {
        self.state.crouch_requested = v;
    }
    #[func]
    fn get_crouch_height(&self) -> f64 {
        self.state.crouch_height
    }
    #[func]
    fn set_crouch_height(&mut self, v: f64) {
        self.state.crouch_height = v;
    }
    #[func]
    fn get_pending_jump(&self) -> f64 {
        self.state.pending_jump
    }
    #[func]
    fn set_pending_jump(&mut self, v: f64) {
        self.state.pending_jump = v;
    }
    #[func]
    fn get_jump_count(&self) -> i64 {
        self.state.jump_count
    }
    #[func]
    fn set_jump_count(&mut self, v: i64) {
        self.state.jump_count = v;
    }
    #[func]
    fn is_crouching(&self) -> bool {
        self.state.is_crouching()
    }
    #[func]
    fn toggle(&mut self, enabled: bool) {
        self.state.toggle(enabled);
    }
    #[func]
    fn queue_jump(&mut self, enabled: bool) {
        self.state.queue_jump(enabled);
    }
    #[func]
    fn posture(&mut self, delta: f64, clearance: bool) -> f64 {
        self.state.posture(delta, clearance)
    }
    #[func]
    fn eye(&self) -> f64 {
        self.state.eye()
    }
    #[func]
    fn step(
        &mut self,
        basis: Basis,
        input: Vector2,
        sprint: bool,
        grounded: bool,
        vertical: f64,
        delta: f64,
        mobility: f64,
        cargo: f64,
        crouch_training: f64,
    ) -> VarDictionary {
        let pace = self.state.pace(sprint, mobility, cargo, crouch_training);
        let y = self.state.vertical(grounded, vertical, delta);
        let world = basis * Vector3::new(input.x, 0.0, input.y);
        let mut result = VarDictionary::new();
        result.set(
            "velocity",
            Vector3::new(
                (world.x as f64 * pace) as f32,
                y as f32,
                (world.z as f64 * pace) as f32,
            ),
        );
        result.set("pace", pace);
        result
    }
    #[func]
    fn health_after(hp: i64, damage: i64, mitigation: f64) -> i64 {
        player::health_after(hp, damage, mitigation)
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct RKRustVehicle {
    state: vehicle::Vehicle,
}
#[godot_api]
impl RKRustVehicle {
    #[func]
    fn get_state(&self) -> GString {
        self.state.state.name().into()
    }
    #[func]
    fn get_loaded_bags(&self) -> i64 {
        self.state.loaded
    }
    #[func]
    fn get_capacity(&self) -> i64 {
        self.state.capacity
    }
    #[func]
    fn set_capacity(&mut self, v: i64) {
        self.state.capacity = v;
    }
    #[func]
    fn get_progress(&self) -> f64 {
        self.state.progress
    }
    #[func]
    fn get_boarding(&self) -> f64 {
        self.state.boarding
    }
    #[func]
    fn get_depart_queued(&self) -> bool {
        self.state.depart_queued
    }
    #[func]
    fn get_arrived_emitted(&self) -> bool {
        self.state.arrived_emitted
    }
    #[func]
    fn get_departed_emitted(&self) -> bool {
        self.state.departed_emitted
    }
    #[func]
    fn begin_arrival(&mut self) -> bool {
        self.state.begin_arrival()
    }
    #[func]
    fn begin_board(&mut self) -> bool {
        self.state.begin_board()
    }
    #[func]
    fn request_departure(&mut self) -> i64 {
        self.state.request_departure()
    }
    #[func]
    fn tick(&mut self, delta: f64) -> i64 {
        self.state.tick(delta)
    }
    #[func]
    fn free_bags(&self) -> i64 {
        self.state.free_bags()
    }
    #[func]
    fn add_cargo(&mut self, count: i64) -> bool {
        self.state.add_cargo(count)
    }
    #[func]
    fn accepts_bag_point(&self, at: Vector3, vertical_velocity: f64) -> bool {
        self.state.state == vehicle::State::Parked
            && vertical_velocity < 0.0
            && vehicle::accepts_bag_point(at.x as f64, at.y as f64, at.z as f64)
    }
    #[func]
    fn accepts_bag_segment(&self, a: Vector3, b: Vector3, vertical_velocity: f64) -> bool {
        if self.state.state != vehicle::State::Parked || vertical_velocity >= 0.0 {
            return false;
        }
        if vehicle::accepts_bag_point(b.x as f64, b.y as f64, b.z as f64) {
            return true;
        }
        if (a.y as f64) < 1.60 || (b.y as f64) > 1.60 || a.y <= b.y {
            return false;
        }
        let at = a.lerp(b, ((a.y as f64 - 1.60) / (a.y - b.y) as f64) as f32);
        (at.x as f64).abs() < 0.69 && (at.z as f64) > 0.63 && (at.z as f64) < 2.30
    }
}

mod rat_body;

mod scene_helpers;

mod curtain;

mod traps_native;

mod collector;
mod transport;

mod combat;
mod vehicle_scene;

mod profile_native;

mod rat_navigation_native;
mod render_batches;

mod logistics_navigation;
mod player_scene;

mod house_materials_native;
mod mastery_native;
mod startup_native;

mod input_bindings_native;

mod rules_native;

mod house_pictures_native;

mod house_geometry_native;

mod cleanup_native;

mod house_layout_native;

mod basement_native;

mod hud_native;

mod visuals_native;

mod expanded_arsenal_native;

mod robot_art_native;

mod house_native;

mod house_decor_native;

mod neighborhood_native;

mod shop_native;

mod damage_fx_native;

mod main_native;
