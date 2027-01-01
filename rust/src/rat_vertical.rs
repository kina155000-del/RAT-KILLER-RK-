//! Complete furniture-leap controller for virtual rodents: the real
//! collision sweeps, landing bodies, support and locomotion are unchanged.
#![allow(non_snake_case)] // State is the existing public Godot enum-compatibility property.
use godot::classes::{ClassDb, Engine, Node3D, Object};
use godot::prelude::*;
const GROUND: i64 = 0;
const APPROACH: i64 = 1;
const AIR: i64 = 2;
const PERCH: i64 = 3;
const GRAVITY: f64 = 12.0;
fn prop<T: FromGodot>(obj: &Gd<Object>, key: &str) -> T {
    obj.get(key).to::<T>()
}
fn set<T: ToGodot>(obj: &mut Gd<Object>, key: &str, value: T) {
    obj.set(key, &value.to_variant());
}
fn object(v: Variant) -> Option<Gd<Object>> {
    v.try_to::<Gd<Object>>()
        .ok()
        .filter(|o| o.is_instance_valid())
}
fn child(obj: &Gd<Object>, key: &str) -> Option<Gd<Object>> {
    object(obj.get(key))
}
fn bool_call(obj: &mut Gd<Object>, method: &str, args: &[Variant]) -> bool {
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
fn floor(r: &Gd<Object>) -> f32 {
    if prop::<bool>(r, "basement_level") {
        -3.25
    } else {
        0.0
    }
}
fn data(r: &Gd<Object>) -> VarDictionary {
    prop(r, "data")
}
fn size(r: &Gd<Object>) -> f64 {
    number(data(r).get_or_nil("size"))
}
fn rand(r: &Gd<Object>, a: f64, b: f64) -> f64 {
    child(r, "rng").map_or(a, |mut rng| {
        number(rng.call("randf_range", &[a.to_variant(), b.to_variant()]))
    })
}
fn orientation(p: Vector3) -> Basis {
    Basis::from_axis_angle(Vector3::UP, (-p.x).atan2(-p.z))
}
fn test_move(r: &mut Gd<Object>, transform: Transform3D, motion: Vector3) -> bool {
    bool_call(
        r,
        "test_move",
        &[
            transform.to_variant(),
            motion.to_variant(),
            Variant::nil(),
            0.001_f64.to_variant(),
            false.to_variant(),
        ],
    )
}
fn clear(r: &Gd<Object>, p: Vector3, size: f64) -> bool {
    child(r, "house").is_some_and(|mut h| {
        bool_call(&mut h, "rat_clear_at", &[p.to_variant(), size.to_variant()])
    })
}
fn limit_height(r: &Gd<Object>) -> f64 {
    match prop::<GString>(r, "species").to_string().as_str() {
        "mouse" => 1.30,
        "fast" | "gold" => 1.36,
        "common" => 1.22,
        "radio" => 0.80,
        "mutant" => 0.68,
        _ => 0.40,
    }
}
fn surfaces(r: &Gd<Object>) -> Array<VarDictionary> {
    let Some(house) = child(r, "house") else {
        return Array::new();
    };
    if prop::<bool>(r, "basement_level") {
        child(&house, "basement").map_or_else(Array::new, |b| {
            b.get("perches")
                .try_to::<Array<VarDictionary>>()
                .unwrap_or_default()
        })
    } else {
        house
            .get("upper_perches")
            .try_to::<Array<VarDictionary>>()
            .unwrap_or_default()
    }
}
fn clipped(v: f32, lo: f32, hi: f32) -> f32 {
    v.max(lo).min(hi)
}
fn route_arc(
    r: &mut Gd<Object>,
    from: Vector3,
    to: Vector3,
    up: f64,
    duration: f64,
    basis: Basis,
) -> bool {
    let horizontal = Vector3::new(to.x - from.x, 0.0, to.z - from.z) / duration as f32;
    let mut prev = from;
    for i in 1..=8 {
        let t = duration * f64::from(i) / 8.0;
        let mut pos =
            from + horizontal * t as f32 + Vector3::UP * (up * t - 0.5 * GRAVITY * t * t) as f32;
        if i == 8 {
            pos.y += 0.055;
        }
        if test_move(r, Transform3D::new(basis, prev), pos - prev) {
            return false;
        }
        prev = pos;
    }
    true
}
fn rise(height: f64) -> (f64, f64) {
    let v = (2.0 * GRAVITY * (height + 0.34)).sqrt();
    let t = (v + (v * v - 2.0 * GRAVITY * height).max(0.0).sqrt()) / GRAVITY;
    (v, t)
}
fn get_model(r: &Gd<Object>) -> Option<Gd<Node3D>> {
    r.get("model")
        .try_to::<Gd<Node3D>>()
        .ok()
        .filter(|m| m.is_instance_valid())
}
fn zero_model_y(r: &Gd<Object>) {
    if let Some(mut m) = get_model(r) {
        let mut p = m.get_position();
        p.y = 0.0;
        m.set_position(p);
    }
}
fn phase_rotation(r: &Gd<Object>, name: &str, axis: usize, value: f32) {
    if let Ok(mut n) = r.get(name).try_to::<Gd<Node3D>>() {
        if n.is_instance_valid() {
            let mut rot = n.get_rotation();
            if axis == 0 {
                rot.x = value;
            } else {
                rot.y = value;
            }
            n.set_rotation(rot);
        }
    }
}
#[allow(non_snake_case)]
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub struct RKRustRatVertical {
    rat: Option<Gd<Node3D>>,
    #[var]
    State: VarDictionary,
    #[var]
    pub(crate) state: i64,
    #[var]
    pub(crate) cooldown: f64,
    #[var]
    approach: Vector3,
    #[var]
    landing: Vector3,
    #[var]
    anchor: VarDictionary,
    #[var]
    heading: Vector3,
    #[var]
    flight_velocity: Vector3,
    #[var]
    timer: f64,
    #[var]
    descending: bool,
    #[var]
    last_landed: GString,
    #[var]
    jumps: i64,
    #[var]
    downs: i64,
    #[var]
    was_airborne: bool,
    #[var]
    failed_jumps: i64,
    #[var]
    next_candidates: i64,
}
impl RKRustRatVertical {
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
    fn turn(&mut self, heading: Vector3) {
        if let Some(body) = self.rat.as_mut() {
            let mut rot = body.get_rotation();
            rot.y = (-heading.x).atan2(-heading.z);
            body.set_rotation(rot);
        }
    }
    fn plan_impl(
        &self,
        r: &mut Gd<Object>,
        p: &VarDictionary,
        threat: Vector3,
        max: f64,
    ) -> VarDictionary {
        let top = number(p.get_or_nil("top"));
        let height = top - f64::from(floor(r));
        if height < 0.27 || height > limit_height(r) {
            return VarDictionary::new();
        }
        let rect = p.get_or_nil("rect").to::<Rect2>();
        let size = size(r);
        let half = (0.43 * size + 0.04) as f32;
        if rect.size.x.min(rect.size.y) < half * 2.0 {
            return VarDictionary::new();
        }
        let current = self.position();
        let spot = Vector2::new(current.x, current.z);
        let center = rect.center();
        let end = rect.position + rect.size;
        let mut out = VarDictionary::new();
        let mut best = f64::INFINITY;
        for side in [Vector2::RIGHT, Vector2::LEFT, Vector2::DOWN, Vector2::UP] {
            let mut edge = center + side * (rect.size * 0.5);
            if side.x != 0.0 {
                edge.y = clipped(spot.y, rect.position.y + half, end.y - half);
            } else {
                edge.x = clipped(spot.x, rect.position.x + half, end.x - half);
            }
            let start_uv = edge + side * (0.58 + half);
            let dest_uv = edge - side * (half + 0.035);
            let start = Vector3::new(start_uv.x, floor(r), start_uv.y);
            let dest = Vector3::new(dest_uv.x, top as f32, dest_uv.y);
            let travel = f64::from(current.distance_to(start));
            if travel > max || !clear(r, start, size) {
                continue;
            }
            if !bool_call(
                r,
                "refuge_segment_clear",
                &[current.to_variant(), start.to_variant()],
            ) {
                continue;
            }
            let mut ground_dir = start - current;
            ground_dir.y = 0.0;
            if ground_dir.length() > 0.06
                && test_move(
                    r,
                    Transform3D::new(
                        orientation(ground_dir.normalized()),
                        current + Vector3::UP * 0.018,
                    ),
                    ground_dir,
                )
            {
                continue;
            }
            let score = travel - 0.16 * f64::from(start.distance_to(threat));
            if score >= best {
                continue;
            }
            let dir = Vector3::new(-side.x, 0.0, -side.y);
            let (v, d) = rise(height);
            if f64::from(start.distance_to(Vector3::new(dest.x, start.y, dest.z))) / d > 4.0 {
                continue;
            }
            if !route_arc(
                r,
                start + Vector3::UP * 0.018,
                dest + Vector3::UP * 0.018,
                v,
                d,
                orientation(dir),
            ) {
                continue;
            }
            out.set("approach", start);
            out.set("landing", dest);
            out.set("heading", dir);
            out.set("v", v);
            out.set("duration", d);
            out.set("anchor", p);
            best = score;
        }
        out
    }
    fn begin_impl(&mut self, r: &Gd<Object>, up: f64, duration: f64, target: Vector3) {
        let pos = self.position();
        let motion = Vector3::new(target.x - pos.x, 0.0, target.z - pos.z);
        self.heading = motion.normalized();
        self.turn(self.heading);
        self.flight_velocity = motion / duration as f32 + Vector3::UP * up as f32;
        self.state = AIR;
        self.timer = duration + 0.9;
        self.was_airborne = true;
        zero_model_y(r);
    }
    fn descend(&mut self, r: &mut Gd<Object>) -> bool {
        let p = self.position();
        let size = size(r);
        let h = f64::from(p.y - floor(r));
        if h < 0.12 {
            return false;
        }
        let mut destinations = vec![self.approach];
        for surface in surfaces(r).iter_shared() {
            let rect = surface.get_or_nil("rect").to::<Rect2>();
            let end = rect.position + rect.size;
            if (number(surface.get_or_nil("top")) - f64::from(p.y)).abs() > 0.10
                || !rect.contains_point(Vector2::new(p.x, p.z))
            {
                continue;
            }
            let half = (0.43 * size + 0.08) as f32;
            for side in [Vector2::RIGHT, Vector2::LEFT, Vector2::DOWN, Vector2::UP] {
                let mut edge = rect.center() + side * rect.size * 0.5 + side * (half + 0.58);
                if side.x != 0.0 {
                    edge.y = clipped(p.z, rect.position.y + half, end.y - half);
                } else {
                    edge.x = clipped(p.x, rect.position.x + half, end.x - half);
                }
                destinations.push(Vector3::new(edge.x, floor(r), edge.y));
            }
        }
        if let Some(mut esc) = child(r, "escape") {
            if bool_call(&mut esc, "frantic", &[]) {
                let danger = esc.call("predicted_threat", &[]).to::<Vector3>();
                destinations.sort_by(|a, b| {
                    b.distance_squared_to(danger)
                        .total_cmp(&a.distance_squared_to(danger))
                });
            }
        }
        for dest in destinations {
            let dir = Vector3::new(dest.x - p.x, 0.0, dest.z - p.z).normalized();
            let v = 3.15_f64;
            let d = (v + (v * v + 2.0 * GRAVITY * h).sqrt()) / GRAVITY;
            if p.distance_to(dest) > 2.8 || !clear(r, dest, size) {
                continue;
            }
            if !route_arc(
                r,
                p + Vector3::UP * 0.018,
                dest + Vector3::UP * 0.018,
                v,
                d,
                orientation(dir),
            ) {
                continue;
            }
            self.descending = true;
            self.begin_impl(r, v, d, dest);
            return true;
        }
        false
    }
}
#[godot_api]
impl RKRustRatVertical {
    #[func]
    fn bind_owner(&mut self, rat: Gd<Node3D>) {
        self.rat = Some(rat);
        self.state = GROUND;
        self.cooldown = 1.8;
        self.State.set("GROUND", GROUND);
        self.State.set("APPROACH", APPROACH);
        self.State.set("AIR", AIR);
        self.State.set("PERCH", PERCH);
    }
    #[func]
    fn floor_y(&self) -> f64 {
        self.owner().map_or(0.0, |r| f64::from(floor(&r)))
    }
    #[func]
    fn max_height(&self) -> f64 {
        self.owner().map_or(0.0, |r| limit_height(&r))
    }
    #[func]
    fn surfaces(&self) -> Array<VarDictionary> {
        self.owner().map_or_else(Array::new, |r| surfaces(&r))
    }
    #[func]
    fn orient(&self, p: Vector3) -> Basis {
        orientation(p)
    }
    #[func]
    fn clear_arc(&self, from: Vector3, to: Vector3, up: f64, duration: f64, basis: Basis) -> bool {
        self.owner()
            .is_some_and(|mut r| route_arc(&mut r, from, to, up, duration, basis))
    }
    #[func]
    fn plan(&self, p: VarDictionary, threat: Vector3, max: f64) -> VarDictionary {
        self.owner().map_or_else(VarDictionary::new, |mut r| {
            self.plan_impl(&mut r, &p, threat, max)
        })
    }
    #[func]
    pub(crate) fn reserve_plan(&self) -> bool {
        let Some(mut house) = self.owner().and_then(|r| child(&r, "house")) else {
            return false;
        };
        let frame = Engine::singleton().get_physics_frames() as i64;
        let read = |h: &Gd<Object>, key: &str, d: i64| {
            integer(h.get_meta_ex(key).default(&d.to_variant()).done())
        };
        if read(&house, "rat_perch_plan_frame", -1) != frame {
            house.set_meta("rat_perch_plan_frame", &frame.to_variant());
            house.set_meta("rat_perch_plan_count", &0_i64.to_variant());
        }
        let n = read(&house, "rat_perch_plan_count", 0);
        if n >= 1 {
            return false;
        }
        house.set_meta("rat_perch_plan_count", &(n + 1).to_variant());
        true
    }
    #[func]
    pub(crate) fn choose(&mut self, threat: Vector3, only_name: GString) -> bool {
        if self.state != GROUND {
            return false;
        }
        let Some(mut r) = self.owner() else {
            return false;
        };
        let pos = self.position();
        let flat = Vector2::new(pos.x, pos.z);
        let half = (0.43 * size(&r) + 0.04) as f32;
        let mut nearby = Vec::new();
        for surface in surfaces(&r).iter_shared() {
            if !only_name.is_empty() && surface.get_or_nil("name").to::<GString>() != only_name {
                continue;
            }
            let rect = surface.get_or_nil("rect").to::<Rect2>();
            let end = rect.position + rect.size;
            let h = number(surface.get_or_nil("top")) - f64::from(floor(&r));
            if h < 0.27
                || h > limit_height(&r)
                || rect.size.x.min(rect.size.y) < half * 2.0
                || rect.center().distance_to(flat) > 4.0
            {
                continue;
            }
            let nearest = Vector2::new(
                clipped(flat.x, rect.position.x, end.x),
                clipped(flat.y, rect.position.y, end.y),
            );
            nearby.push((nearest.distance_squared_to(flat), surface));
        }
        nearby.sort_by(|a, b| a.0.total_cmp(&b.0));
        let offset = if only_name.is_empty() && !nearby.is_empty() {
            (self.next_candidates as usize).min(nearby.len() - 1)
        } else {
            0
        };
        let mut best = VarDictionary::new();
        let mut score = f64::INFINITY;
        for (_, surface) in nearby.iter().skip(offset).take(4) {
            let c = self.plan_impl(&mut r, surface, threat, 2.5);
            if c.is_empty() {
                continue;
            }
            let a = c.get_or_nil("approach").to::<Vector3>();
            let l = c.get_or_nil("landing").to::<Vector3>();
            let val = f64::from(pos.distance_to(a)) - 0.2 * f64::from(l.distance_to(threat));
            if val < score {
                score = val;
                best = c;
            }
        }
        if best.is_empty() {
            self.next_candidates = if offset + 4 < nearby.len() {
                (offset + 4) as i64
            } else {
                0
            };
            self.cooldown = 2.0;
            return false;
        }
        self.next_candidates = 0;
        self.approach = best.get_or_nil("approach").to::<Vector3>();
        self.landing = best.get_or_nil("landing").to::<Vector3>();
        self.heading = best.get_or_nil("heading").to::<Vector3>();
        self.anchor = best.get_or_nil("anchor").to::<VarDictionary>();
        r.call("leave_refuge", &[2.0_f64.to_variant()]);
        self.state = APPROACH;
        self.timer = 1.6;
        true
    }
    #[func]
    fn begin(&mut self, up: f64, duration: f64, target: Vector3) {
        if let Some(r) = self.owner() {
            self.begin_impl(&r, up, duration, target);
        }
    }
    #[func]
    fn start_down(&mut self) -> bool {
        self.owner().is_some_and(|mut r| self.descend(&mut r))
    }
    #[func]
    pub(crate) fn tick(&mut self, delta: f64, _threat: Vector3, distance: f64, held: bool) -> bool {
        self.cooldown = (self.cooldown - delta).max(0.0);
        if self.state == GROUND {
            return false;
        }
        self.timer -= delta;
        let Some(mut r) = self.owner() else {
            return false;
        };
        if self.state == APPROACH {
            if held || self.timer <= 0.0 || number(r.get("lure_time")) > 0.0 {
                self.state = GROUND;
                self.cooldown = 2.5;
                return false;
            }
            let pos = self.position();
            let mut diff = self.approach - pos;
            diff.y = 0.0;
            if diff.length() < 0.075 {
                let height = f64::from(self.landing.y - pos.y);
                let (v, t) = rise(height);
                if !route_arc(
                    &mut r,
                    pos + Vector3::UP * 0.018,
                    self.landing + Vector3::UP * 0.018,
                    v,
                    t,
                    orientation(self.heading),
                ) {
                    self.state = GROUND;
                    self.cooldown = 2.8;
                    return false;
                }
                self.descending = false;
                self.begin_impl(&r, v, t, self.landing);
                self.jumps += 1;
                return true;
            }
            let dir = diff.normalized();
            self.turn(dir);
            set(&mut r, "direction", dir);
            let pace = number(data(&r).get_or_nil("speed")) * number(r.get("speed_factor"));
            set(
                &mut r,
                "velocity",
                dir * pace.min(f64::from(diff.length()) / delta) as f32,
            );
            r.call("move_and_slide", &[]);
            if integer(r.call("get_slide_collision_count", &[])) > 0 {
                self.state = GROUND;
                self.cooldown = 2.5;
            }
            let velocity: Vector3 = prop(&r, "velocity");
            r.call(
                "animate_gait",
                &[
                    delta.to_variant(),
                    f64::from(velocity.length()).to_variant(),
                ],
            );
            return true;
        }
        if self.state == PERCH {
            set(&mut r, "velocity", Vector3::ZERO);
            zero_model_y(&r);
            if held {
                return true;
            }
            let phase = number(r.get("phase")) + delta * 3.0;
            set(&mut r, "phase", phase);
            phase_rotation(&r, "head", 0, (phase.sin() * 0.08) as f32);
            phase_rotation(&r, "tail_base", 1, ((phase * 0.7).sin() * 0.18) as f32);
            if (self.timer <= 0.0 || distance < 1.6 || number(r.get("lure_time")) > 0.0)
                && !self.descend(&mut r)
            {
                self.timer = 0.65;
            }
            return true;
        }
        let motion = self.flight_velocity * delta as f32
            - Vector3::UP * (GRAVITY * 0.5 * delta * delta) as f32;
        self.flight_velocity.y -= (GRAVITY * delta) as f32;
        if self.timer <= 0.0 {
            self.flight_velocity.x = 0.0;
            self.flight_velocity.z = 0.0;
        }
        let collision = object(r.call(
            "move_and_collide",
            &[
                motion.to_variant(),
                false.to_variant(),
                0.001_f64.to_variant(),
                false.to_variant(),
            ],
        ));
        set(&mut r, "velocity", self.flight_velocity);
        if !prop::<bool>(&r, "basement_level") {
            if let Some(mut basement) = child(&r, "house").and_then(|h| child(&h, "basement")) {
                if bool_call(
                    &mut basement,
                    "is_stair",
                    &[self.position().to_variant(), (0.35 * size(&r)).to_variant()],
                ) {
                    let mut back = self.approach - self.position();
                    back.y = 0.0;
                    back = back.normalized() * 4.0;
                    self.flight_velocity.x = back.x;
                    self.flight_velocity.z = back.z;
                }
            }
        }
        r.call("animate_gait", &[delta.to_variant(), 1.4_f64.to_variant()]);
        zero_model_y(&r);
        let legs = r.get("legs").to::<Array<Gd<Node3D>>>();
        for mut leg in legs.iter_shared() {
            let mut rot = leg.get_rotation();
            let target = if self.flight_velocity.y > 0.0 {
                -0.45
            } else {
                0.25
            };
            rot.x += (target - rot.x) * (delta * 14.0).min(1.0) as f32;
            leg.set_rotation(rot);
        }
        if let Some(mut c) = collision {
            let normal = c.call("get_normal", &[]).to::<Vector3>();
            if normal.y > 0.62 && self.flight_velocity.y <= 0.0 {
                set(&mut r, "velocity", Vector3::ZERO);
                if self.position().y > floor(&r) + 0.20 {
                    self.state = PERCH;
                    self.timer = rand(&r, 1.1, 2.6);
                    self.last_landed = self
                        .anchor
                        .get_or_nil("name")
                        .try_to::<GString>()
                        .unwrap_or_default();
                } else {
                    if self.descending {
                        self.downs += 1;
                    } else {
                        self.failed_jumps += 1;
                    }
                    self.state = GROUND;
                    self.cooldown = rand(&r, 3.5, 6.0);
                    set(&mut r, "recalc", 0.0_f64);
                }
                return true;
            }
            if normal.y < -0.5 {
                self.flight_velocity.y = self.flight_velocity.y.min(0.0);
            }
            self.flight_velocity.x = 0.0;
            self.flight_velocity.z = 0.0;
        }
        if self.position().y < floor(&r) - 0.18 {
            if let Some(body) = self.rat.as_mut() {
                body.set_global_position(self.approach);
            }
            self.state = GROUND;
            self.cooldown = 4.0;
            self.failed_jumps += 1;
        }
        true
    }
    #[func]
    pub(crate) fn corpse_support(&self) -> Vector3 {
        let mut p = self.position();
        if self.state != AIR && self.state != PERCH {
            return p;
        }
        let Some(mut r) = self.owner() else {
            return p;
        };
        let Some(mut query) =
            object(ClassDb::singleton().instantiate("PhysicsRayQueryParameters3D"))
        else {
            return p;
        };
        set(&mut query, "from", p + Vector3::UP * 0.08);
        set(&mut query, "to", Vector3::new(p.x, floor(&r) - 0.05, p.z));
        set(&mut query, "collision_mask", 1_i64);
        let mut exclude = Array::<Rid>::new();
        exclude.push(r.call("get_rid", &[]).to::<Rid>());
        set(&mut query, "exclude", exclude);
        if let Some(world) = object(r.call("get_world_3d", &[])) {
            if let Some(mut space) = child(&world, "direct_space_state") {
                let hit = space
                    .call("intersect_ray", &[query.to_variant()])
                    .try_to::<VarDictionary>()
                    .unwrap_or_default();
                if !hit.is_empty() && hit.get_or_nil("normal").to::<Vector3>().y > 0.5 {
                    p.y = hit.get_or_nil("position").to::<Vector3>().y;
                }
            }
        }
        p
    }
}
