//! Full physical rodent ramp controller. Godot remains the collision engine;
//! routing state, support, swept movement, reversal and floor transitions are Rust.
use godot::classes::{Node3D, Object};
use godot::prelude::*;

const FLOOR_Y: f32 = -3.25;
const STAIR_X0: f32 = 5.05;
const STAIR_X1: f32 = 9.0;
const STAIR_Z: f32 = -6.95;
const UPPER_X: f32 = 4.40;
const LOWER_X: f32 = 9.50;

fn prop<T: FromGodot>(obj: &Gd<Object>, property: &str) -> T {
    obj.get(property).to::<T>()
}
fn obj(v: Variant) -> Option<Gd<Object>> {
    v.try_to::<Gd<Object>>()
        .ok()
        .filter(|o| o.is_instance_valid())
}
fn child(owner: &Gd<Object>, field: &str) -> Option<Gd<Object>> {
    obj(owner.get(field))
}
fn call_bool(object: &mut Gd<Object>, method: &str, args: &[Variant]) -> bool {
    object.call(method, args).try_to::<bool>().unwrap_or(false)
}
fn number(v: Variant) -> f64 {
    v.try_to::<f64>()
        .or_else(|_| v.try_to::<i64>().map(|n| n as f64))
        .unwrap_or(0.0)
}
fn set<T: ToGodot>(object: &mut Gd<Object>, key: &str, value: T) {
    object.set(key, &value.to_variant());
}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
pub struct RKRustRatStairs {
    rat: Option<Gd<Node3D>>,
    #[var]
    pub(crate) active: bool,
    #[var]
    aligned: bool,
    #[var]
    retreating: bool,
    #[var]
    entry: Vector3,
    #[var]
    exit: Vector3,
    #[var]
    destination_lower: bool,
    #[var]
    source_lower: bool,
    #[var]
    cooldown: f64,
    #[var]
    stalled: f64,
    #[var]
    down_count: i64,
    #[var]
    up_count: i64,
    #[var]
    failed_count: i64,
    #[var]
    physics_frames: i64,
    #[var]
    source_kind: GString,
    #[var]
    last_kind: GString,
}
impl RKRustRatStairs {
    fn owner(&self) -> Option<Gd<Object>> {
        self.rat
            .as_ref()
            .filter(|r| r.is_instance_valid())
            .map(|r| r.clone().upcast())
    }
    fn house(rat: &Gd<Object>) -> Option<Gd<Object>> {
        child(rat, "house")
    }
    fn basement(rat: &Gd<Object>) -> Option<Gd<Object>> {
        child(&Self::house(rat)?, "basement")
    }
    fn navigation(rat: &Gd<Object>) -> Option<Gd<Object>> {
        child(&Self::house(rat)?, "rat_navigation")
    }
    fn route(rat: &Gd<Object>) -> Array<Vector3> {
        prop(rat, "refuge_path")
    }
    fn lower(rat: &Gd<Object>) -> bool {
        prop(rat, "basement_level")
    }
    fn position(&self) -> Vector3 {
        self.rat
            .as_ref()
            .map_or(Vector3::ZERO, |r| r.get_global_position())
    }
    fn finish_impl(&mut self, rat: &mut Gd<Object>) {
        self.active = false;
        set(rat, "motion_mode", 1_i64);
        set(rat, "velocity", Vector3::ZERO);
        if let Some(mut model) = rat.get("model").try_to::<Gd<Node3D>>().ok() {
            let mut r = model.get_rotation();
            r.x = 0.0;
            model.set_rotation(r);
        }
        if self.retreating {
            self.failed_count += 1;
            set(rat, "basement_level", self.source_lower);
            rat.call("leave_refuge", &[0.5_f64.to_variant()]);
            self.cooldown = 2.0;
        } else {
            set(rat, "basement_level", self.destination_lower);
            if self.destination_lower {
                self.down_count += 1;
            } else {
                self.up_count += 1;
            }
            self.last_kind = self.source_kind.clone();
            let mut route = Self::route(rat);
            if route
                .get(0)
                .is_some_and(|p| p.distance_to(self.exit) < 0.035)
            {
                route.pop_front();
            }
            if route.is_empty() {
                rat.call("leave_refuge", &[0.25_f64.to_variant()]);
            }
            if let Some(mut rng) = child(rat, "rng") {
                self.cooldown = number(rng.call(
                    "randf_range",
                    &[8.0_f64.to_variant(), 13.0_f64.to_variant()],
                ));
            }
        }
        let floor = if Self::lower(rat) { 2_i64 } else { 1_i64 };
        rat.call("sync_visual_floor", &[floor.to_variant()]);
        set(rat, "recalc", 0.0_f64);
        set(rat, "ground_probe_clock", 0.25_f64);
        if let Some(mut vertical) = child(rat, "vertical") {
            let cooldown = number(vertical.get("cooldown")).max(1.2);
            set(&mut vertical, "cooldown", cooldown);
        }
        if let Some(mut escape) = child(rat, "escape") {
            set(&mut escape, "stuck_origin", self.position());
            set(&mut escape, "stuck_clock", 0.0_f64);
            set(&mut escape, "route_age", 0.0_f64);
        }
        if let Some(mut explore) = child(rat, "explore") {
            set(&mut explore, "probe_point", self.position());
            set(&mut explore, "probe_time", 0.0_f64);
        }
    }
}
#[godot_api]
impl RKRustRatStairs {
    #[func]
    fn bind_owner(&mut self, rat: Gd<Node3D>) {
        self.rat = Some(rat);
    }
    #[func]
    fn available(&self) -> bool {
        !self.active
            && self.cooldown <= 0.0
            && self.owner().and_then(|r| Self::basement(&r)).is_some()
    }
    #[func]
    fn own_portal(&self) -> Vector3 {
        let Some(rat) = self.owner() else {
            return Vector3::ZERO;
        };
        let Some(mut nav) = Self::navigation(&rat) else {
            return Vector3::ZERO;
        };
        nav.call("portal", &[Self::lower(&rat).to_variant()])
            .to::<Vector3>()
    }
    #[func]
    fn other_goal(&self) -> Vector3 {
        let Some(rat) = self.owner() else {
            return Vector3::ZERO;
        };
        let Some(mut nav) = Self::navigation(&rat) else {
            return Vector3::ZERO;
        };
        nav.call("other_floor_goal", &[Self::lower(&rat).to_variant()])
            .to::<Vector3>()
    }
    #[func]
    pub(crate) fn is_alignment(&self) -> bool {
        let Some(rat) = self.owner() else {
            return false;
        };
        if Self::basement(&rat).is_none() {
            return false;
        }
        let route = Self::route(&rat);
        let (Some(a), Some(b)) = (route.get(0), route.get(1)) else {
            return false;
        };
        let Some(mut nav) = Self::navigation(&rat) else {
            return false;
        };
        let args = [a.to_variant(), b.to_variant()];
        call_bool(&mut nav, "portal_pair", &args) || call_bool(&mut nav, "landing_alignment", &args)
    }
    #[func]
    pub(crate) fn begin_if_needed(&mut self) -> bool {
        if self.active {
            return true;
        }
        let Some(mut rat) = self.owner() else {
            return false;
        };
        if Self::basement(&rat).is_none() {
            return false;
        }
        let Some(target) = Self::route(&rat).get(0) else {
            return false;
        };
        let from = self.own_portal();
        let Some(mut nav) = Self::navigation(&rat) else {
            return false;
        };
        if !call_bool(
            &mut nav,
            "portal_pair",
            &[from.to_variant(), target.to_variant()],
        ) || self.position().distance_to(from) > 0.30
        {
            return false;
        }
        self.source_lower = Self::lower(&rat);
        self.destination_lower = !self.source_lower;
        self.entry = from;
        self.exit = target;
        self.active = true;
        self.aligned = false;
        self.retreating = false;
        self.stalled = 0.0;
        self.source_kind =
            if child(&rat, "explore").is_some_and(|v| prop::<bool>(&v, "active_route")) {
                "explore".into()
            } else if let Some(escape) =
                child(&rat, "escape").filter(|v| prop::<bool>(v, "managed_route"))
            {
                prop(&escape, "escape_kind")
            } else {
                "route".into()
            };
        set(&mut rat, "motion_mode", 0_i64);
        set(&mut rat, "floor_snap_length", 0.22_f64);
        set(&mut rat, "floor_max_angle", 55_f64.to_radians());
        set(&mut rat, "floor_constant_speed", true);
        set(&mut rat, "floor_stop_on_slope", true);
        rat.call("sync_visual_floor", &[3_i64.to_variant()]);
        true
    }
    #[func]
    fn physical_floor_y(&self, p: Vector3) -> f64 {
        if p.x <= STAIR_X0 {
            return 0.0;
        }
        if p.x >= STAIR_X1 {
            return f64::from(FLOOR_Y);
        }
        let Some(mut basement) = self.owner().and_then(|r| Self::basement(&r)) else {
            return 0.0;
        };
        number(basement.call("stair_surface", &[f64::from(p.x).to_variant()]))
    }
    #[func]
    fn supported(&self, p: Vector3) -> bool {
        let Some(rat) = self.owner() else {
            return false;
        };
        if !self.active {
            return (p.y - if Self::lower(&rat) { FLOOR_Y } else { 0.0 }).abs() < 0.065;
        }
        let data: VarDictionary = prop(&rat, "data");
        let tolerance = 0.43 * number(data.get_or_nil("size")) + 0.08;
        p.x >= UPPER_X - 0.20
            && p.x <= LOWER_X + 0.20
            && (p.z - STAIR_Z).abs() < 0.44
            && (f64::from(p.y) - self.physical_floor_y(p)).abs() < tolerance
    }
    #[func]
    fn finish(&mut self) {
        if let Some(mut rat) = self.owner() {
            self.finish_impl(&mut rat);
        }
    }
    #[func]
    pub(crate) fn tick(&mut self, delta: f64) -> bool {
        self.cooldown = (self.cooldown - delta).max(0.0);
        if !self.active {
            return false;
        }
        let Some(mut rat) = self.owner() else {
            return false;
        };
        self.physics_frames += 1;
        let p = self.position();
        let mut goal = if !self.aligned || self.retreating {
            self.entry
        } else {
            self.exit
        };
        let flat_to = |dest: Vector3| Vector3::new(dest.x - p.x, 0.0, dest.z - p.z);
        let mut flat = flat_to(goal);
        if flat.length() < 0.055 {
            if !self.aligned {
                self.aligned = true;
                goal = self.exit;
                flat = flat_to(goal);
            } else if (p.y - goal.y).abs() < 0.085 && call_bool(&mut rat, "is_on_floor", &[]) {
                self.finish_impl(&mut rat);
                return true;
            }
        }
        let data: VarDictionary = prop(&rat, "data");
        let mut pace = number(data.get_or_nil("speed")) * number(rat.get("speed_factor"));
        if let (Some(explore), Some(mut escape)) = (child(&rat, "explore"), child(&rat, "escape")) {
            if prop::<bool>(&explore, "active_route") && !call_bool(&mut escape, "awake", &[]) {
                pace *= 0.64;
            } else if call_bool(&mut escape, "frantic", &[]) {
                pace *= number(escape.call("pace_multiplier", &[]));
            }
        }
        let dir = if flat.length() > 0.001 {
            flat.normalized()
        } else {
            prop(&rat, "direction")
        };
        let held_time = number(rat.get("held_time"));
        let held = held_time > 0.0;
        if held {
            set(&mut rat, "held_time", (held_time - delta).max(0.0));
            pace = 0.0;
        } else {
            set(&mut rat, "direction", dir);
            if let Some(body) = self.rat.as_mut() {
                let mut rotation = body.get_rotation();
                rotation.y = (-dir.x).atan2(-dir.z);
                body.set_rotation(rotation);
            }
        }
        let step = dir * pace.min(f64::from(flat.length()) / delta.max(0.001)) as f32;
        let mut rise = if call_bool(&mut rat, "is_on_floor", &[]) {
            -0.12
        } else {
            -3.0
        };
        if !held
            && step.x < -0.001
            && p.x > STAIR_X0 - 0.12
            && p.x < STAIR_X0 + 0.36
            && p.y > -0.09
            && p.y < 0.03
        {
            rise = 0.95;
        }
        set(&mut rat, "velocity", Vector3::new(step.x, rise, step.z));
        rat.call("move_and_slide", &[]);
        let after = self.position();
        let travelled = Vector2::new(after.x - p.x, after.z - p.z).length();
        if held || pace <= 0.001 {
            self.stalled = 0.0;
        } else if travelled < 0.001 && flat.length() > 0.055 {
            self.stalled += delta;
        } else {
            self.stalled = (self.stalled - delta * 2.0).max(0.0);
        }
        if self.stalled > 1.8 {
            self.retreating = !self.retreating;
            self.aligned = true;
            self.stalled = 0.0;
        }
        if call_bool(&mut rat, "is_on_floor", &[]) {
            if let (Some(body), Ok(mut model)) =
                (&self.rat, rat.get("model").try_to::<Gd<Node3D>>())
            {
                let normal = body.get_global_basis().inverse()
                    * rat.call("get_floor_normal", &[]).to::<Vector3>();
                let pitch = if normal.y > 0.55 {
                    normal.z.atan2(normal.y)
                } else {
                    0.0
                };
                let mut rotation = model.get_rotation();
                rotation.x += (pitch - rotation.x) * (delta * 11.0).min(1.0) as f32;
                model.set_rotation(rotation);
            }
        }
        rat.call(
            "animate_gait",
            &[
                delta.to_variant(),
                (f64::from(travelled) / delta.max(0.001)).to_variant(),
            ],
        );
        true
    }
}
