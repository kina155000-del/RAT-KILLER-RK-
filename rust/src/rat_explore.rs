//! Complete calm exploration controller for fictional rodents.
//! Path queries and collision geometry remain the real Godot scene data.
use crate::brain;
use godot::classes::{Engine, Node3D, Object};
use godot::prelude::*;

fn prop<T: FromGodot>(object: &Gd<Object>, field: &str) -> T {
    object.get(field).to::<T>()
}
fn child(object: &Gd<Object>, field: &str) -> Option<Gd<Object>> {
    object
        .get(field)
        .try_to::<Gd<Object>>()
        .ok()
        .filter(|v| v.is_instance_valid())
}
fn number(v: Variant) -> f64 {
    v.try_to::<f64>()
        .or_else(|_| v.try_to::<i64>().map(|n| n as f64))
        .unwrap_or(0.0)
}
fn integer(v: Variant) -> i64 {
    v.try_to::<i64>().unwrap_or_else(|_| number(v) as i64)
}
fn set<T: ToGodot>(object: &mut Gd<Object>, key: &str, value: T) {
    object.set(key, &value.to_variant());
}
fn call_bool(object: &mut Gd<Object>, method: &str, args: &[Variant]) -> bool {
    object.call(method, args).try_to::<bool>().unwrap_or(false)
}
fn rand_range(rng: &mut Gd<Object>, low: f64, high: f64) -> f64 {
    number(rng.call("randf_range", &[low.to_variant(), high.to_variant()]))
}
fn append_bounded(points: &mut Array<Vector3>, p: Vector3, limit: usize) {
    points.push(p);
    if points.len() > limit {
        points.pop_front();
    }
}
struct Candidate {
    point: Vector3,
    id: GString,
    passage: bool,
    score: f64,
}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
pub struct RKRustRatExplore {
    rat: Option<Gd<Node3D>>,
    layout_rooms: VarDictionary,
    layout_goals: VarDictionary,
    performance_mode: bool,
    #[var]
    planning_clock: f64,
    #[var]
    pub(crate) active_route: bool,
    #[var]
    pub(crate) pause: f64,
    #[var]
    pub(crate) pause_phase: f64,
    #[var]
    goal: Vector3,
    #[var]
    goal_id: GString,
    #[var]
    recent: Array<Vector3>,
    #[var]
    failed: Array<Vector3>,
    #[var]
    rooms: VarDictionary,
    #[var]
    last_room: GString,
    #[var]
    probe_time: f64,
    #[var]
    probe_point: Vector3,
    #[var]
    route_time: f64,
    #[var]
    plans: i64,
    #[var]
    visits: i64,
    #[var]
    sniffs: i64,
    #[var]
    detours: i64,
    #[var]
    room_changes: i64,
    #[var]
    movement_speed: f64,
    #[var]
    calm_time: f64,
}
impl RKRustRatExplore {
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
    fn floor(rat: &Gd<Object>) -> f32 {
        if prop::<bool>(rat, "basement_level") {
            -3.25
        } else {
            0.0
        }
    }
    fn calm_impl(rat: &Gd<Object>) -> bool {
        let awake = child(rat, "escape").is_some_and(|mut esc| call_bool(&mut esc, "awake", &[]));
        !awake
            && number(rat.get("lure_time")) <= 0.0
            && number(rat.get("held_time")) <= 0.0
            && !prop::<bool>(rat, "hiding")
            && !prop::<bool>(rat, "dead")
    }
    fn alignment(rat: &mut Gd<Object>) -> bool {
        call_bool(rat, "is_passage_alignment", &[])
            || child(rat, "stairs").is_some_and(|mut s| call_bool(&mut s, "is_alignment", &[]))
    }
    fn reserve(rat: &Gd<Object>) -> bool {
        let Some(mut house) = child(rat, "house") else {
            return false;
        };
        let frame = Engine::singleton().get_physics_frames() as i64;
        let meta = |house: &Gd<Object>, key: &str, fallback: i64| {
            integer(
                house
                    .get_meta_ex(key)
                    .default(&fallback.to_variant())
                    .done(),
            )
        };
        if meta(&house, "rat_escape_frame", -1_i64) == frame
            && meta(&house, "rat_escape_count", 0_i64) >= 2
        {
            return false;
        }
        if meta(&house, "rat_explore_frame", -1_i64) == frame {
            return false;
        }
        house.set_meta("rat_explore_frame", &frame.to_variant());
        house.set_meta("rat_explore_count", &1_i64.to_variant());
        true
    }
    fn finish_impl(&mut self, rat: &Gd<Object>, rng: &mut Gd<Object>) {
        if !self.active_route {
            return;
        }
        self.active_route = false;
        self.route_time = 0.0;
        if self.position().distance_to(self.goal) < 0.36 {
            append_bounded(&mut self.recent, self.goal, 8);
            self.visits += 1;
            if Self::calm_impl(rat) {
                self.pause = rand_range(rng, 0.40, 1.05);
                self.pause_phase = rand_range(rng, 0.0, std::f64::consts::TAU);
                self.sniffs += 1;
                self.planning_clock = self.pause;
            }
        } else {
            append_bounded(&mut self.failed, self.goal, 5);
            self.planning_clock = rand_range(rng, 0.18, 0.42);
        }
    }
    // Avoid re-entering this native controller through GDScript leave_refuge.
    fn leave(&mut self, rat: &mut Gd<Object>, rng: &mut Gd<Object>, cooldown: f64) {
        self.finish_impl(rat, rng);
        rat.call("leave_refuge_after_explore", &[cooldown.to_variant()]);
    }
    #[allow(clippy::too_many_arguments)]
    fn candidate(
        &self,
        rat: &Gd<Object>,
        house: &mut Gd<Object>,
        rng: &mut Gd<Object>,
        from: Vector3,
        size: f64,
        mut p: Vector3,
        id: GString,
        passage: bool,
        cross_floor: bool,
    ) -> Option<Candidate> {
        if !cross_floor {
            p.y = Self::floor(rat);
        }
        let distance = f64::from(from.distance_to(p));
        if !(1.10..=8.7).contains(&distance) {
            return None;
        }
        if !call_bool(
            house,
            "rat_clear_at",
            &[p.to_variant(), size.to_variant(), true.to_variant()],
        ) {
            return None;
        }
        let room = self.room_of(p);
        let direction: Vector3 = prop(rat, "direction");
        let heading = f64::from(direction.dot((p - from).normalized()));
        let portal_distance = if cross_floor {
            child(rat, "stairs").map_or(0.0, |mut s| {
                f64::from(from.distance_to(s.call("own_portal", &[]).to::<Vector3>()))
            })
        } else {
            0.0
        };
        let score = brain::explore_score(
            distance,
            heading,
            integer(self.rooms.get_or_nil(&room)),
            room != self.last_room,
            passage,
            self.memory_penalty(p),
            rand_range(rng, -0.25, 0.25),
            cross_floor,
            portal_distance,
        );
        Some(Candidate {
            point: p,
            id,
            passage,
            score,
        })
    }
    fn pick(&mut self, rat: &mut Gd<Object>, rng: &mut Gd<Object>) -> bool {
        let Some(mut house) = child(rat, "house") else {
            return false;
        };
        let from = self.position();
        let lower: bool = prop(rat, "basement_level");
        let data: VarDictionary = prop(rat, "data");
        let size = number(data.get_or_nil("size"));
        let mut candidates = Vec::new();
        let mut add = |p, id, passage, cross_floor| {
            if let Some(c) = self.candidate(
                rat,
                &mut house,
                rng,
                from,
                size,
                p,
                id,
                passage,
                cross_floor,
            ) {
                candidates.push(c);
            }
        };
        if lower {
            for x in [2.65, 4.65, 6.5, 9.2] {
                for z in [-6.55, -3.9, -0.9, 2.3, 4.55] {
                    add(
                        Vector3::new(x, Self::floor(rat), z),
                        "cellar".into(),
                        false,
                        false,
                    );
                }
            }
        } else {
            for (id, p) in self.layout_goals.iter_shared() {
                if let (Ok(id), Ok(p)) = (id.try_to::<GString>(), p.try_to::<Vector3>()) {
                    add(p, id, false, false);
                }
            }
        }
        // Release the closure borrow before reading room passages and RNG.
        drop(add);
        if !lower {
            let openings = house.get("rat_passages").to::<Array<VarDictionary>>();
            for opening in openings.iter_shared() {
                if number(opening.get_or_nil("width")) < size * 0.60 + 0.02
                    || number(opening.get_or_nil("height")) < size * 0.455 + 0.015
                {
                    continue;
                }
                let a = opening.get_or_nil("a").to::<Vector3>();
                let b = opening.get_or_nil("b").to::<Vector3>();
                let near = if from.distance_to(a) < from.distance_to(b) {
                    a
                } else {
                    b
                };
                if near.distance_to(from) > 3.5 {
                    continue;
                }
                let target = if near == a { b } else { a };
                if let Some(c) = self.candidate(
                    rat,
                    &mut house,
                    rng,
                    from,
                    size,
                    target,
                    opening.get_or_nil("id").to::<GString>(),
                    true,
                    false,
                ) {
                    candidates.push(c);
                }
            }
        }
        if let Some(mut stairs) = child(rat, "stairs") {
            if call_bool(&mut stairs, "available", &[])
                && from.distance_to(stairs.call("own_portal", &[]).to::<Vector3>()) < 6.3
            {
                let p = stairs.call("other_goal", &[]).to::<Vector3>();
                if let Some(c) = self.candidate(
                    rat,
                    &mut house,
                    rng,
                    from,
                    size,
                    p,
                    "stairs".into(),
                    false,
                    true,
                ) {
                    candidates.push(c);
                }
            }
        }
        for i in 0..6 {
            let angle = std::f64::consts::TAU * f64::from(i) / 6.0 + rand_range(rng, -0.25, 0.25);
            let range = rand_range(rng, 1.65, 3.4) as f32;
            let point = from + Vector3::new(angle.cos() as f32, 0.0, angle.sin() as f32) * range;
            if let Some(c) = self.candidate(
                rat,
                &mut house,
                rng,
                from,
                size,
                point,
                "local".into(),
                false,
                false,
            ) {
                candidates.push(c);
            }
        }
        candidates.sort_by(|a, b| b.score.total_cmp(&a.score));
        let Some(choice) = candidates.first() else {
            return false;
        };
        let target = choice.point;
        let Some(mut esc) = child(rat, "escape") else {
            return false;
        };
        let path = esc
            .call("route", &[from.to_variant(), target.to_variant()])
            .try_to::<Array<Vector3>>()
            .unwrap_or_default();
        let failed = path.is_empty()
            || path
                .get(path.len().saturating_sub(1))
                .is_none_or(|p| p.distance_to(target) > 0.12);
        let mut total = 0.0_f64;
        let mut old = from;
        if !failed {
            for p in path.iter_shared() {
                total += f64::from(old.distance_to(p));
                old = p;
            }
        }
        if failed || total > 15.0 {
            append_bounded(&mut self.failed, target, 5);
            self.detours += 1;
            return false;
        }
        self.goal = target;
        self.goal_id = choice.id.clone();
        set(rat, "refuge_point", self.goal);
        set(rat, "refuge_id", format!("explore_{}", self.goal_id));
        set(rat, "refuge_is_passage", choice.passage);
        let mut existing: Array<Vector3> = prop(rat, "refuge_path");
        existing.clear();
        existing.extend_array(&path);
        self.active_route = true;
        self.route_time = 0.0;
        self.probe_time = 0.0;
        self.probe_point = from;
        self.plans += 1;
        true
    }
}
#[godot_api]
impl RKRustRatExplore {
    #[func]
    fn bind_owner(
        &mut self,
        rat: Gd<Node3D>,
        rooms: VarDictionary,
        goals: VarDictionary,
        performance_mode: bool,
    ) {
        self.rat = Some(rat);
        self.layout_rooms = rooms;
        self.layout_goals = goals;
        self.performance_mode = performance_mode;
        if let Some(mut rng) = self.owner().and_then(|r| child(&r, "rng")) {
            self.planning_clock = rand_range(&mut rng, 0.4, 1.1);
        }
        self.probe_point = self.position();
        self.last_room = self.room_of(self.probe_point);
        self.rooms.set(&self.last_room, 1_i64);
    }
    #[func]
    fn floor_y(&self) -> f64 {
        self.owner().map_or(0.0, |r| f64::from(Self::floor(&r)))
    }
    #[func]
    fn room_of(&self, p: Vector3) -> GString {
        if p.y < -1.6 {
            return GString::from(&format!(
                "cellar_{}_{}",
                (f64::from(p.x) / 3.3).floor() as i64,
                (f64::from(p.z) / 3.5).floor() as i64
            ));
        }
        let flat = Vector2::new(p.x, p.z);
        if self.performance_mode
            && self
                .layout_rooms
                .get_or_nil(&self.last_room)
                .try_to::<Rect2>()
                .is_ok_and(|r| r.contains_point(flat))
        {
            return self.last_room.clone();
        }
        for (id, rect) in self.layout_rooms.iter_shared() {
            if rect.try_to::<Rect2>().is_ok_and(|r| r.contains_point(flat)) {
                let id = id.to::<GString>();
                return if id.to_string() == "pasillo_oeste" {
                    "pasillo".into()
                } else {
                    id
                };
            }
        }
        if p.x.abs() < 1.4 {
            return "pasillo".into();
        }
        if p.x.abs() < 10.4 && p.z > -8.8 && p.z < 6.0 {
            return if self.last_room.is_empty() {
                "hall".into()
            } else {
                self.last_room.clone()
            };
        }
        if p.z < -8.8 {
            "patio".into()
        } else if p.z > 6.0 {
            "garden".into()
        } else {
            "outside".into()
        }
    }
    #[func]
    pub(crate) fn calm(&self) -> bool {
        self.owner().is_some_and(|r| Self::calm_impl(&r))
    }
    #[func]
    fn reserve_plan(&self) -> bool {
        self.owner().is_some_and(|r| Self::reserve(&r))
    }
    #[func]
    fn memory_penalty(&self, p: Vector3) -> f64 {
        let n = self.recent.len() as f64;
        self.recent
            .iter_shared()
            .enumerate()
            .map(|(i, q)| {
                (2.6 - f64::from(q.distance_to(p))).max(0.0)
                    * 0.8
                    * (0.45 + 0.55 * (i + 1) as f64 / n)
            })
            .sum::<f64>()
            + self
                .failed
                .iter_shared()
                .map(|q| (1.65 - f64::from(q.distance_to(p))).max(0.0) * 2.1)
                .sum::<f64>()
    }
    #[func]
    fn pick_path(&mut self) -> bool {
        let Some(mut rat) = self.owner() else {
            return false;
        };
        let Some(mut rng) = child(&rat, "rng") else {
            return false;
        };
        self.pick(&mut rat, &mut rng)
    }
    #[func]
    pub(crate) fn tick(&mut self, delta: f64, performance_mode: bool) {
        self.performance_mode = performance_mode;
        self.planning_clock = (self.planning_clock - delta).max(0.0);
        self.pause = (self.pause - delta).max(0.0);
        let Some(mut rat) = self.owner() else {
            return;
        };
        let Some(mut rng) = child(&rat, "rng") else {
            return;
        };
        if !Self::calm_impl(&rat) {
            self.pause = 0.0;
            self.calm_time = 0.0;
            self.movement_speed = 0.0;
            if self.active_route {
                self.leave(&mut rat, &mut rng, 0.10);
            }
            return;
        }
        self.calm_time += delta;
        let room = self.room_of(self.position());
        if room != self.last_room {
            self.last_room = room.clone();
            let visits = integer(self.rooms.get_or_nil(&room));
            self.rooms.set(&room, (visits + 1).min(12));
            self.room_changes += 1;
        }
        if self.active_route {
            self.route_time += delta;
            self.probe_time += delta;
            if self.probe_time >= 0.95 && !Self::alignment(&mut rat) {
                if self.probe_point.distance_to(self.position()) < 0.18 {
                    self.detours += 1;
                    self.leave(&mut rat, &mut rng, 0.15);
                }
                self.probe_time = 0.0;
                self.probe_point = self.position();
            }
            if self.active_route && self.route_time > 15.0 && !Self::alignment(&mut rat) {
                self.detours += 1;
                self.leave(&mut rat, &mut rng, 0.15);
            }
            return;
        }
        let route: Array<Vector3> = prop(&rat, "refuge_path");
        if self.pause > 0.0 || self.planning_clock > 0.0 || !route.is_empty() {
            return;
        }
        if !Self::reserve(&rat) {
            self.planning_clock = rand_range(&mut rng, 0.06, 0.18);
            return;
        }
        self.planning_clock = if self.pick(&mut rat, &mut rng) {
            rand_range(&mut rng, 0.6, 1.3)
        } else {
            rand_range(&mut rng, 0.38, 0.75)
        };
    }
    #[func]
    pub(crate) fn finish(&mut self) {
        if let Some(rat) = self.owner() {
            if let Some(mut rng) = child(&rat, "rng") {
                self.finish_impl(&rat, &mut rng);
            }
        }
    }
    #[func]
    pub(crate) fn pace(&mut self, delta: f64, normal: f64) -> f64 {
        if let Some(rat) = self.owner() {
            let species: GString = prop(&rat, "species");
            let data: VarDictionary = prop(&rat, "data");
            let damage = integer(data.get_or_nil("damage"));
            let path: Array<Vector3> = prop(&rat, "refuge_path");
            self.movement_speed = brain::calm_pace(
                self.movement_speed,
                delta,
                normal,
                &species.to_string(),
                damage,
                self.active_route,
                path.len() <= 1,
                f64::from(self.position().distance_to(self.goal)),
                self.pause > 0.0,
            );
        }
        self.movement_speed
    }
}
