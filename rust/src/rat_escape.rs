//! Native tactical state for fictional rodents: nearby perception, short
//! memory, budgeted navigation and collision-aware retreat. No world or
//! combat model is replaced; the engine continues to execute scene queries.
use crate::{RKRustCore, brain};
use godot::classes::{ClassDb, Engine, Node3D, Object};
use godot::prelude::*;

fn prop<T: FromGodot>(obj: &Gd<Object>, property: &str) -> T {
    obj.get(property).to::<T>()
}
fn object(v: Variant) -> Option<Gd<Object>> {
    v.try_to::<Gd<Object>>()
        .ok()
        .filter(|o| o.is_instance_valid())
}
fn child(obj: &Gd<Object>, key: &str) -> Option<Gd<Object>> {
    object(obj.get(key))
}
fn call_bool(obj: &mut Gd<Object>, method: &str, args: &[Variant]) -> bool {
    obj.call(method, args).try_to::<bool>().unwrap_or(false)
}
fn number(v: Variant) -> f64 {
    v.try_to::<f64>()
        .or_else(|_| v.try_to::<i64>().map(|n| n as f64))
        .unwrap_or(0.0)
}
fn integer(v: Variant) -> i64 {
    v.try_to::<i64>().unwrap_or_else(|_| number(v) as i64)
}
fn set<T: ToGodot>(obj: &mut Gd<Object>, key: &str, value: T) {
    obj.set(key, &value.to_variant())
}
fn distance(a: Vector3, b: Vector3) -> f64 {
    f64::from(Vector2::new(a.x - b.x, a.z - b.z).length())
}
fn rand_range(rng: &mut Gd<Object>, a: f64, b: f64) -> f64 {
    number(rng.call("randf_range", &[a.to_variant(), b.to_variant()]))
}
fn meta(obj: &Gd<Object>, key: &str, default: i64) -> i64 {
    integer(obj.get_meta_ex(key).default(&default.to_variant()).done())
}
fn floor(rat: &Gd<Object>) -> f32 {
    if prop::<bool>(rat, "basement_level") {
        -3.25
    } else {
        0.0
    }
}
fn flat(rat: &Gd<Object>, p: Vector3) -> Vector3 {
    Vector3::new(p.x, floor(rat), p.z)
}
fn data(rat: &Gd<Object>) -> VarDictionary {
    prop(rat, "data")
}
fn size(rat: &Gd<Object>) -> f64 {
    number(data(rat).get_or_nil("size"))
}
fn coward(rat: &Gd<Object>) -> bool {
    integer(data(rat).get_or_nil("damage")) == 0
}
fn position_of(obj: &Gd<Object>) -> Vector3 {
    prop(obj, "global_position")
}
fn actual_nav(rat: &Gd<Object>, from: Vector3, to: Vector3) -> Array<Vector3> {
    let Some(house) = child(rat, "house") else {
        return Array::new();
    };
    let size = size(rat);
    let args = [from.to_variant(), to.to_variant(), size.to_variant()];
    if (from.y < -1.6) != (to.y < -1.6) {
        if let Some(mut nav) = child(&house, "rat_navigation") {
            return nav
                .call("cross_floor_route", &args)
                .try_to::<Array<Vector3>>()
                .unwrap_or_default();
        }
    } else if prop::<bool>(rat, "basement_level") {
        if let Some(mut basement) = child(&house, "basement") {
            return basement
                .call("route", &args)
                .try_to::<Array<Vector3>>()
                .unwrap_or_default();
        }
    }
    if let Some(mut nav) = child(&house, "rat_navigation") {
        return nav
            .call("route", &args)
            .try_to::<Array<Vector3>>()
            .unwrap_or_default();
    }
    Array::new()
}
fn valid(rat: &Gd<Object>, point: Vector3) -> bool {
    child(rat, "house").is_some_and(|mut h| {
        call_bool(
            &mut h,
            "rat_clear_at",
            &[
                point.to_variant(),
                size(rat).to_variant(),
                true.to_variant(),
            ],
        )
    })
}
fn assign(rat: &Gd<Object>, path: &Array<Vector3>) {
    let mut existing: Array<Vector3> = prop(rat, "refuge_path");
    existing.clear();
    existing.extend_array(path);
}
struct Candidate {
    point: Vector3,
    id: GString,
    kind: &'static str,
    score: f64,
}
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub struct RKRustRatEscape {
    rat: Option<Gd<Node3D>>,
    #[var]
    awareness_clock: f64,
    #[var]
    pub(crate) memory: f64,
    #[var]
    pub(crate) panic: f64,
    #[var]
    pub(crate) threat: Vector3,
    #[var]
    pub(crate) threat_motion: Vector3,
    #[var]
    heard_frame: i64,
    #[var]
    pub(crate) visible_threat: bool,
    #[var]
    pub(crate) managed_route: bool,
    #[var]
    route_age: f64,
    #[var]
    last_refuge: GString,
    #[var]
    previous_goal: Vector3,
    #[var]
    recent: Array<Vector3>,
    #[var]
    stuck_clock: f64,
    #[var]
    stuck_origin: Vector3,
    #[var]
    replans: i64,
    #[var]
    escapes: i64,
    #[var]
    alarms: i64,
    #[var]
    detours: i64,
    #[var]
    pub(crate) escape_kind: GString,
}
impl RKRustRatEscape {
    fn owner(&self) -> Option<Gd<Object>> {
        self.rat
            .as_ref()
            .filter(|r| r.is_instance_valid())
            .map(|r| r.clone().upcast())
    }
    fn position(&self) -> Vector3 {
        self.rat
            .as_ref()
            .map_or(Vector3::ZERO, |r| r.get_global_position())
    }
    fn frantic_impl(&self, rat: &Gd<Object>) -> bool {
        coward(rat) && self.panic > 0.20 && self.awake()
    }
    fn cross(&self, rat: &Gd<Object>) -> bool {
        (self.threat.y < -1.6) != prop::<bool>(rat, "basement_level")
    }
    fn remember_impl(&mut self, point: Vector3, seconds: f64, intensity: f64, motion: Vector3) {
        self.threat = Vector3::new(point.x, if point.y < -1.6 { -3.25 } else { 0.0 }, point.z);
        self.memory = self.memory.max(seconds);
        self.panic = self.panic.max(intensity);
        self.threat_motion = Vector3::new(motion.x, 0.0, motion.z).limit_length(Some(4.5));
    }
    fn occluded_impl(rat: &Gd<Object>, from: Vector3, to: Vector3) -> bool {
        if from.distance_squared_to(to) < 0.001 {
            return false;
        }
        let Some(mut query) =
            object(ClassDb::singleton().instantiate("PhysicsRayQueryParameters3D"))
        else {
            return true;
        };
        set(&mut query, "from", from);
        set(&mut query, "to", to);
        set(&mut query, "collision_mask", 1_i64);
        let mut owner = rat.clone();
        let rid = owner.call("get_rid", &[]).to::<Rid>();
        let mut exclude = Array::<Rid>::new();
        exclude.push(rid);
        set(&mut query, "exclude", exclude);
        let Some(world) = object(owner.call("get_world_3d", &[])) else {
            return true;
        };
        let Some(mut space) = child(&world, "direct_space_state") else {
            return true;
        };
        !space
            .call("intersect_ray", &[query.to_variant()])
            .try_to::<VarDictionary>()
            .unwrap_or_default()
            .is_empty()
    }
    fn estimate_impl(
        &self,
        rat: &Gd<Object>,
        point: Vector3,
        from: Vector3,
        kind: &str,
        id: &GString,
    ) -> f64 {
        let mut d = distance(point, self.predicted_threat());
        let mut travel = distance(from, point);
        let mut bonus = if kind == "hide" {
            3.3
        } else if kind == "passage" {
            2.15
        } else {
            0.0
        };
        if kind == "stairs" {
            d = f64::from(point.distance_to(self.predicted_threat()));
            travel = child(rat, "stairs").map_or(2.0, |mut s| {
                f64::from(
                    self.position()
                        .distance_to(s.call("own_portal", &[]).to::<Vector3>()),
                ) + 2.0
            });
            bonus = 4.8;
        }
        brain::escape_score(
            d,
            travel,
            bonus,
            self.history_cost(point),
            id == &self.last_refuge && !id.is_empty(),
        )
    }
    fn make_candidate(
        &self,
        rat: &Gd<Object>,
        mut point: Vector3,
        from: Vector3,
        kind: &'static str,
        id: GString,
    ) -> Option<Candidate> {
        if kind != "stairs" {
            point = flat(rat, point);
        }
        if point.distance_to(from) < 0.38
            || !valid(rat, point)
            || point.distance_to(self.threat) < 1.0
        {
            return None;
        }
        let score = self.estimate_impl(rat, point, from, kind, &id);
        Some(Candidate {
            point,
            id,
            kind,
            score,
        })
    }
    fn build_candidates(&self, rat: &Gd<Object>) -> Vec<Candidate> {
        let Some(house) = child(rat, "house") else {
            return Vec::new();
        };
        let from = flat(rat, self.position());
        let size = size(rat);
        let lower = prop::<bool>(rat, "basement_level");
        let mut candidates = Vec::new();
        let mut add = |point, kind, id| {
            if let Some(c) = self.make_candidate(rat, point, from, kind, id) {
                candidates.push(c);
            }
        };
        let shelters = if lower {
            child(&house, "basement")
                .map(|b| b.get("hideouts"))
                .unwrap_or_default()
        } else {
            house.get("rat_hideouts")
        };
        for info in shelters
            .try_to::<Array<VarDictionary>>()
            .unwrap_or_default()
            .iter_shared()
        {
            let spot = info.get_or_nil("point").to::<Vector3>();
            if number(info.get_or_nil("height")) < 0.455 * size + 0.012
                || distance(spot, from) > 8.2
            {
                continue;
            }
            add(spot, "hide", info.get_or_nil("id").to::<GString>());
        }
        if !lower {
            for info in house
                .get("rat_passages")
                .to::<Array<VarDictionary>>()
                .iter_shared()
            {
                if number(info.get_or_nil("width")) < size * 0.60 + 0.02
                    || number(info.get_or_nil("height")) < size * 0.455 + 0.015
                {
                    continue;
                }
                let a = info.get_or_nil("a").to::<Vector3>();
                let b = info.get_or_nil("b").to::<Vector3>();
                let near = if distance(a, from) < distance(b, from) {
                    a
                } else {
                    b
                };
                let far = if near == a { b } else { a };
                if distance(near, from) > 5.5
                    || distance(far, self.threat) < distance(near, self.threat)
                {
                    continue;
                }
                add(far, "passage", info.get_or_nil("id").to::<GString>());
            }
        }
        if let Some(mut stairs) = child(rat, "stairs") {
            if call_bool(&mut stairs, "available", &[])
                && !self.cross(rat)
                && from.distance_to(stairs.call("own_portal", &[]).to::<Vector3>()) < 6.0
            {
                add(
                    stairs.call("other_goal", &[]).to::<Vector3>(),
                    "stairs",
                    "floor_transition".into(),
                );
            }
        }
        let mut away = (from - self.predicted_threat()).normalized();
        if away.length_squared() < 0.01 {
            away = prop(rat, "direction");
        }
        let bias = if rat.instance_id().to_i64() % 2 == 0 {
            1.0_f32
        } else {
            -1.0_f32
        };
        for angle in [
            0.0,
            0.8 * bias,
            -0.8 * bias,
            1.55 * bias,
            -1.55 * bias,
            2.2 * bias,
            -2.2 * bias,
        ] {
            let dir = away.rotated(Vector3::UP, angle);
            let mut destination = from + dir * 3.5;
            if !valid(rat, destination) {
                destination = from + dir * 1.85;
            }
            add(destination, "run", "".into());
        }
        drop(add);
        candidates.sort_by(|a, b| b.score.total_cmp(&a.score));
        candidates
    }
}
#[godot_api]
impl RKRustRatEscape {
    #[func]
    fn bind_owner(&mut self, rat: Gd<Node3D>) {
        self.rat = Some(rat);
        self.stuck_origin = self.position();
        self.heard_frame = -1;
        self.previous_goal = Vector3::new(f32::INFINITY, 0.0, f32::INFINITY);
        if let Some(mut rng) = self.owner().and_then(|r| child(&r, "rng")) {
            self.awareness_clock = rand_range(&mut rng, 0.0, 0.16);
        }
    }
    #[func]
    fn floor_y(&self) -> f64 {
        self.owner().map_or(0.0, |r| f64::from(floor(&r)))
    }
    #[func]
    fn flat(&self, p: Vector3) -> Vector3 {
        self.owner().map_or(p, |r| flat(&r, p))
    }
    #[func]
    pub(crate) fn separation(&self, a: Vector3, b: Vector3) -> f64 {
        distance(a, b)
    }
    #[func]
    fn coward(&self) -> bool {
        self.owner().is_some_and(|r| coward(&r))
    }
    #[func]
    pub(crate) fn awake(&self) -> bool {
        self.memory > 0.0
    }
    #[func]
    pub(crate) fn frantic(&self) -> bool {
        self.owner().is_some_and(|r| self.frantic_impl(&r))
    }
    #[func]
    fn remember(&mut self, point: Vector3, seconds: f64, intensity: f64) {
        self.remember_impl(point, seconds, intensity, Vector3::ZERO);
    }
    #[func]
    pub(crate) fn alert_from_hit(&mut self) {
        if let Some(mut rat) = self.owner() {
            if let Some(player) = child(&rat, "player") {
                self.remember_impl(position_of(&player), 4.8, 1.0, Vector3::ZERO);
                set(&mut rat, "route_clock", 0.0_f64);
                set(&mut rat, "hide_cooldown", 0.0_f64);
            }
        }
    }
    #[func]
    fn occluded(&self, from: Vector3, to: Vector3) -> bool {
        self.owner()
            .is_none_or(|rat| Self::occluded_impl(&rat, from, to))
    }
    #[func]
    pub(crate) fn tick(&mut self, delta: f64) {
        self.memory = (self.memory - delta).max(0.0);
        self.panic = (self.panic - delta * 0.22).max(0.0);
        self.route_age += delta;
        self.awareness_clock -= delta;
        if self.awareness_clock > 0.0 {
            return;
        }
        let Some(mut rat) = self.owner() else {
            return;
        };
        let Some(mut rng) = child(&rat, "rng") else {
            return;
        };
        self.awareness_clock = rand_range(&mut rng, 0.18, 0.30);
        let Some(player) = child(&rat, "player") else {
            return;
        };
        let p = position_of(&player);
        let pos = self.position();
        let same = (p.y - pos.y).abs() < 1.45;
        let d = distance(p, pos);
        self.visible_threat = false;
        let motion = if player.is_class("CharacterBody3D") {
            prop(&player, "velocity")
        } else {
            Vector3::ZERO
        };
        let eye = pos + Vector3::UP * (0.26 * size(&rat)) as f32;
        if same && d < 10.0 {
            self.visible_threat = !Self::occluded_impl(&rat, eye, p + Vector3::UP * 0.65);
            if d < 2.5 || (self.visible_threat && d < 8.6) || (motion.length() > 3.1 && d < 5.2) {
                self.remember_impl(
                    p,
                    if d > 3.5 { 3.0 } else { 4.3 },
                    (1.16 - d * 0.12).clamp(0.27, 1.0),
                    motion,
                );
            }
        } else if let (Some(house), Some(mut stairs)) =
            (child(&rat, "house"), child(&rat, "stairs"))
        {
            if let (Some(mut basement), Some(mut nav)) =
                (child(&house, "basement"), child(&house, "rat_navigation"))
            {
                if pos.distance_to(stairs.call("own_portal", &[]).to::<Vector3>()) < 6.0 && d < 8.6
                {
                    let opposite = nav
                        .call(
                            "portal",
                            &[(!prop::<bool>(&rat, "basement_level")).to_variant()],
                        )
                        .to::<Vector3>();
                    if call_bool(
                        &mut basement,
                        "is_stair",
                        &[p.to_variant(), 0.35_f64.to_variant()],
                    ) || p.distance_to(opposite) < 3.0
                    {
                        self.visible_threat =
                            !Self::occluded_impl(&rat, eye, p + Vector3::UP * 0.65);
                        if self.visible_threat {
                            self.remember_impl(p, 4.3, 0.75, motion);
                        }
                    }
                }
            }
        }
        let empty = VarDictionary::new().to_variant();
        let noise = player
            .get_meta_ex("rk_rat_noise")
            .default(&empty)
            .done()
            .try_to::<VarDictionary>()
            .unwrap_or_default();
        let frame = integer(noise.get_or_nil("frame"));
        if !noise.is_empty() && frame != self.heard_frame {
            self.heard_frame = frame;
            let src = noise.get_or_nil("position").to::<Vector3>();
            if Engine::singleton().get_physics_frames() as i64 - self.heard_frame <= 24
                && (src.y - floor(&rat)).abs() < 1.45
                && distance(src, pos) <= number(noise.get_or_nil("radius"))
            {
                self.remember_impl(src, 4.6, 0.95, Vector3::ZERO);
                self.alarms += 1;
                if coward(&rat)
                    && !prop::<bool>(&rat, "hiding")
                    && (!self.managed_route || self.route_age > 0.65)
                {
                    let clock = number(rat.get("route_clock")).min(0.12);
                    set(&mut rat, "route_clock", clock);
                }
            }
        }
        if self.memory <= 0.0 {
            self.threat_motion = Vector3::ZERO;
        }
    }
    #[func]
    pub(crate) fn predicted_threat(&self) -> Vector3 {
        self.threat + self.threat_motion * 0.32
    }
    #[func]
    pub(crate) fn cross_floor_threat(&self) -> bool {
        self.owner().is_some_and(|r| self.cross(&r))
    }
    #[func]
    pub(crate) fn reserve_route(&self) -> bool {
        let Some(mut house) = self.owner().and_then(|r| child(&r, "house")) else {
            return false;
        };
        let frame = Engine::singleton().get_physics_frames() as i64;
        if meta(&house, "rat_escape_frame", -1) != frame {
            house.set_meta("rat_escape_frame", &frame.to_variant());
            house.set_meta("rat_escape_count", &0_i64.to_variant());
        }
        let used = meta(&house, "rat_escape_count", 0);
        if used >= 2 {
            return false;
        }
        house.set_meta("rat_escape_count", &(used + 1).to_variant());
        true
    }
    #[func]
    fn route(&self, from: Vector3, to: Vector3) -> Array<Vector3> {
        self.owner()
            .map_or_else(Array::new, |r| actual_nav(&r, from, to))
    }
    #[func]
    fn valid(&self, p: Vector3) -> bool {
        self.owner().is_some_and(|r| valid(&r, p))
    }
    #[func]
    fn history_cost(&self, p: Vector3) -> f64 {
        RKRustCore::escape_history(p, self.recent.clone())
    }
    #[func]
    fn estimate(&self, point: Vector3, from: Vector3, kind: GString, id: GString) -> f64 {
        self.owner().map_or(0.0, |r| {
            self.estimate_impl(&r, point, from, &kind.to_string(), &id)
        })
    }
    #[func]
    pub(crate) fn choose_route(&mut self) -> bool {
        let Some(mut rat) = self.owner() else {
            return false;
        };
        if !coward(&rat) || !self.awake() {
            return false;
        }
        let from = flat(&rat, self.position());
        let mut best = f64::NEG_INFINITY;
        let mut winner = None;
        for candidate in self.build_candidates(&rat).into_iter().take(4) {
            let path = actual_nav(&rat, from, candidate.point);
            if path.is_empty()
                || path
                    .get(path.len().saturating_sub(1))
                    .is_none_or(|p| p.distance_to(candidate.point) > 0.24)
            {
                continue;
            }
            let mut length = 0.0_f64;
            let mut nearest = f64::INFINITY;
            let mut prev = from;
            for p in path.iter_shared() {
                length += f64::from(prev.distance_to(p));
                nearest = nearest.min(f64::from(p.distance_to(self.predicted_threat())));
                prev = p;
            }
            let exposure = (distance(from, self.threat).min(3.0) - 0.38 - nearest).max(0.0);
            let shelter = Self::occluded_impl(
                &rat,
                candidate.point + Vector3::UP * 0.18,
                self.threat + Vector3::UP * 0.65,
            );
            let score =
                candidate.score - length * 0.25 - exposure * 2.5 + if shelter { 1.2 } else { 0.0 };
            if score > best {
                best = score;
                winner = Some((candidate, path));
            }
        }
        let Some((choice, path)) = winner else {
            return false;
        };
        set(&mut rat, "refuge_point", choice.point);
        set(
            &mut rat,
            "refuge_id",
            if choice.id.is_empty() {
                GString::from("escape")
            } else {
                choice.id
            },
        );
        set(&mut rat, "refuge_is_passage", choice.kind == "passage");
        assign(&rat, &path);
        set(&mut rat, "hiding", false);
        self.managed_route = true;
        self.route_age = 0.0;
        self.escape_kind = choice.kind.into();
        self.escapes += 1;
        if choice.kind == "run" {
            self.detours += 1;
        }
        true
    }
    #[func]
    pub(crate) fn record_goal(&mut self) {
        if self.managed_route {
            if let Some(rat) = self.owner() {
                let id: GString = prop(&rat, "refuge_id");
                self.last_refuge = if id.to_string() == "escape" {
                    "".into()
                } else {
                    id
                };
                self.previous_goal = prop(&rat, "refuge_point");
                self.recent.push(self.previous_goal);
                if self.recent.len() > 3 {
                    self.recent.pop_front();
                }
            }
        }
        self.managed_route = false;
        self.escape_kind = "".into();
        self.route_age = 0.0;
    }
    #[func]
    pub(crate) fn route_unsafe(&self) -> bool {
        if !self.managed_route || self.route_age < 0.65 || !self.awake() {
            return false;
        }
        let Some(mut rat) = self.owner() else {
            return false;
        };
        let Some(mut stairs) = child(&rat, "stairs") else {
            return false;
        };
        if prop::<bool>(&stairs, "active") || call_bool(&mut stairs, "is_alignment", &[]) {
            return false;
        }
        if self.escape_kind.to_string() == "hunt" {
            return distance(prop(&rat, "refuge_point"), self.predicted_threat()) > 2.0;
        }
        let path: Array<Vector3> = prop(&rat, "refuge_path");
        let Some(wp) = path.get(0) else {
            return false;
        };
        if call_bool(&mut rat, "is_passage_alignment", &[])
            || call_bool(&mut stairs, "is_alignment", &[])
            || prop::<bool>(&stairs, "active")
        {
            return false;
        }
        let risk = distance(wp, self.predicted_threat());
        risk < 1.12 && distance(self.position(), self.predicted_threat()) > risk + 0.45
    }
    #[func]
    pub(crate) fn choose_hunt(&mut self) -> bool {
        let Some(mut rat) = self.owner() else {
            return false;
        };
        if coward(&rat) || !self.awake() || (self.visible_threat && !self.cross(&rat)) {
            return false;
        }
        let from = flat(&rat, self.position());
        let target = self.predicted_threat();
        let mut away = from - target;
        away.y = 0.0;
        away = away.normalized();
        let Some(mut stairs) = child(&rat, "stairs") else {
            return false;
        };
        if self.cross(&rat) && !call_bool(&mut stairs, "available", &[]) {
            return false;
        }
        for angle in [0.0_f32, 0.75, -0.75, 1.6] {
            let mut goal = target + away.rotated(Vector3::UP, angle) * 0.90;
            if self.cross(&rat) {
                if let Some(mut basement) = child(&rat, "house").and_then(|h| child(&h, "basement"))
                {
                    if call_bool(
                        &mut basement,
                        "is_stair",
                        &[goal.to_variant(), 0.3_f64.to_variant()],
                    ) {
                        goal = stairs.call("other_goal", &[]).to::<Vector3>();
                    }
                }
            }
            if !valid(&rat, goal) {
                continue;
            }
            let path = actual_nav(&rat, from, goal);
            if path.is_empty()
                || path
                    .get(path.len().saturating_sub(1))
                    .is_none_or(|p| p.distance_to(goal) > 0.24)
            {
                continue;
            }
            assign(&rat, &path);
            set(&mut rat, "refuge_point", goal);
            set(&mut rat, "refuge_id", "pursuit");
            set(&mut rat, "refuge_is_passage", false);
            self.managed_route = true;
            self.escape_kind = "hunt".into();
            self.route_age = 0.0;
            return true;
        }
        false
    }
    #[func]
    pub(crate) fn local_direction(&self, desired: Vector3) -> Vector3 {
        let Some(rat) = self.owner() else {
            return desired;
        };
        let Some(house) = child(&rat, "house") else {
            return desired;
        };
        RKRustCore::local_direction(
            house,
            flat(&rat, self.position()),
            desired,
            prop(&rat, "direction"),
            size(&rat),
            number(data(&rat).get_or_nil("speed")),
            self.predicted_threat(),
            self.frantic_impl(&rat) && number(rat.get("lure_time")) <= 0.0,
            self.recent.clone(),
        )
    }
    #[func]
    pub(crate) fn movement_probe(&mut self, delta: f64) -> bool {
        self.stuck_clock += delta;
        if self.stuck_clock < 0.68 {
            return false;
        }
        self.stuck_clock = 0.0;
        let moved = distance(self.stuck_origin, self.position());
        self.stuck_origin = self.position();
        let Some(mut rat) = self.owner() else {
            return false;
        };
        let Some(mut stairs) = child(&rat, "stairs") else {
            return false;
        };
        if !self.frantic_impl(&rat)
            || prop::<bool>(&rat, "hiding")
            || number(rat.get("held_time")) > 0.0
            || call_bool(&mut rat, "is_passage_alignment", &[])
            || call_bool(&mut stairs, "is_alignment", &[])
            || prop::<bool>(&stairs, "active")
        {
            return false;
        }
        if moved > 0.28 {
            return false;
        }
        self.replans += 1;
        set(&mut rat, "route_clock", 0.0_f64);
        set(&mut rat, "recalc", 0.0_f64);
        self.managed_route
    }
    #[func]
    pub(crate) fn pace_multiplier(&self) -> f64 {
        self.owner().map_or(1.0, |rat| {
            brain::pace_multiplier(
                self.frantic_impl(&rat),
                self.panic,
                prop::<GString>(&rat, "species").to_string() == "gold",
            )
        })
    }
}
