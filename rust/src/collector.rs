//! Native collector helper, packages only records already present in the
//! existing virtual cleanup ledger. All claims, physical navigation and bag
//! manifests keep the current contract semantics.
use godot::classes::{
    CapsuleShape3D, CharacterBody3D, CollisionShape3D, ICharacterBody3D, MeshInstance3D, Node3D,
    Object, ResourceLoader, Script, VisualInstance3D,
};
use godot::prelude::*;
const PARKING_TARGET: i64 = -2;
const PARKED_TARGET: i64 = -3;
fn num(v: Variant) -> f64 {
    v.try_to::<f64>()
        .or_else(|_| v.try_to::<i64>().map(|v| v as f64))
        .unwrap_or(0.)
}
fn int(v: Variant) -> i64 {
    v.try_to::<i64>().unwrap_or_else(|_| num(v) as i64)
}
fn boolean(v: Variant) -> bool {
    v.try_to::<bool>().unwrap_or(false)
}
fn dict(o: &Gd<Node3D>, field: &str) -> VarDictionary {
    o.get(field).to::<VarDictionary>()
}
fn script(path: &str) -> Gd<Script> {
    ResourceLoader::singleton()
        .load(path)
        .expect("RK script")
        .cast()
}
fn role() -> Variant {
    "collector".to_variant()
}
fn rec_state(rec: &VarDictionary) -> String {
    rec.get_or_nil("state").to::<GString>().to_string()
}
fn rec_position(rec: &VarDictionary) -> Vector3 {
    rec.get_or_nil("position").to::<Vector3>()
}
fn vec3(v: Variant) -> Vector3 {
    v.to::<Vector3>()
}
fn route(v: Variant) -> PackedVector3Array {
    v.try_to::<PackedVector3Array>().unwrap_or_default()
}
fn set_rot(n: &mut Gd<Node3D>, axis: usize, value: f32) {
    let mut r = n.get_rotation();
    match axis {
        0 => r.x = value,
        1 => r.y = value,
        _ => r.z = value,
    }
    n.set_rotation(r);
}
fn get_node(d: &VarDictionary, key: &str) -> Option<Gd<Node3D>> {
    d.get_or_nil(key).try_to::<Gd<Node3D>>().ok()
}
fn set_layer(n: &Gd<Node3D>, layer: i64) {
    for view in n
        .find_children_ex("*")
        .type_("VisualInstance3D")
        .recursive(true)
        .owned(false)
        .done()
        .iter_shared()
    {
        if let Ok(mut v) = view.try_cast::<VisualInstance3D>() {
            v.set_layer_mask(layer as u32);
        }
    }
}
#[derive(GodotClass)]
#[class(base=CharacterBody3D,init)]
pub struct RKCollectorRobot {
    base: Base<CharacterBody3D>,
    #[var]
    cleanup: Option<Gd<Node3D>>,
    #[var]
    stage: Option<Gd<Node3D>>,
    #[var]
    vehicle: Option<Gd<Node3D>>,
    #[var]
    navigation: Option<Gd<Object>>,
    #[var]
    #[init(val = 1)]
    tier: i64,
    #[var]
    slot: i64,
    #[var]
    spec: VarDictionary,
    #[var]
    active_bag: i64,
    #[var]
    pending_bag: i64,
    #[var]
    dropped_bags: i64,
    #[var]
    collected_rods: i64,
    #[var]
    body_art: Option<Gd<Node3D>>,
    #[var]
    cargo_art: Option<Gd<Node3D>>,
    #[var]
    chassis: Option<Gd<Node3D>>,
    #[var]
    wheels: Array<Gd<Node3D>>,
    #[var]
    arm: Option<Gd<Node3D>>,
    #[var]
    head: Option<Gd<Node3D>>,
    #[var]
    lamp: Option<Gd<MeshInstance3D>>,
    #[var]
    path: PackedVector3Array,
    #[var]
    path_index: i64,
    #[var]
    target_id: i64,
    #[var]
    clock: f64,
    #[var]
    action_delay: f64,
    #[var]
    decision_delay: f64,
    #[var]
    idle_since: f64,
    #[var]
    blocked_time: f64,
    #[var]
    retry: VarDictionary,
    #[var]
    #[init(val = 1)]
    floor_layer: i64,
    #[var]
    gesture: f64,
    #[var]
    #[init(val = true)]
    gesture_pick: bool,
    #[var]
    #[init(val=-1.0)]
    idle_start: f64,
    #[var]
    park_retry: f64,
    #[var]
    parked_count: i64,
    #[var]
    rotate_home: bool,
    #[var]
    rotation_bags: i64,
}
impl RKCollectorRobot {
    fn context(this: &Gd<Self>) -> Option<(Gd<Node3D>, Gd<Node3D>, Gd<Node3D>, Gd<Object>)> {
        let s = this.bind();
        Some((
            s.cleanup.clone()?,
            s.stage.clone()?,
            s.vehicle.clone()?,
            s.navigation.clone()?,
        ))
    }
    fn set_route(this: &mut Gd<Self>, route: PackedVector3Array, target: i64) {
        let mut s = this.bind_mut();
        s.path = route;
        s.path_index = 0;
        s.target_id = target;
        s.blocked_time = 0.;
    }
    fn clear_target(this: &mut Gd<Self>) {
        let mut s = this.bind_mut();
        s.target_id = 0;
        s.path.clear();
    }
}
#[godot_api]
impl RKCollectorRobot {
    #[constant]
    const PARKING_TARGET: i64 = crate::collector::PARKING_TARGET;
    #[constant]
    const PARKED_TARGET: i64 = crate::collector::PARKED_TARGET;
    #[func(gd_self)]
    fn has_work(this: Gd<Self>) -> bool {
        let (active, pending) = {
            let s = this.bind();
            (s.active_bag, s.pending_bag)
        };
        if active != 0 || pending != 0 {
            return true;
        }
        let Some((cleanup, _, _, mut nav)) = Self::context(&this) else {
            return false;
        };
        let own = this.to_variant();
        for (_, v) in dict(&cleanup, "records").iter_shared() {
            let rec = v.to::<VarDictionary>();
            if rec_state(&rec) != "floor" {
                continue;
            }
            let p = rec_position(&rec).to_variant();
            if boolean(nav.call("dispatch_available", &[own.clone(), role(), p.clone()]))
                && boolean(nav.call("basement_available", &[own.clone(), p]))
            {
                return true;
            }
        }
        false
    }
    #[func(gd_self)]
    fn idle_parking(mut this: Gd<Self>) {
        let work = Self::has_work(this.clone());
        {
            let mut s = this.bind_mut();
            if work && !s.rotate_home {
                s.idle_start = -1.;
                return;
            }
            if s.idle_start < 0. {
                s.idle_start = s.clock;
            }
            if s.clock - s.idle_start < 1.4 || s.clock < s.park_retry {
                return;
            }
        }
        let Some((_, _, vehicle, mut nav)) = Self::context(&this) else {
            return;
        };
        if !boolean(nav.get("prepared")) {
            nav.call("prepare_step", &[128_i64.to_variant()]);
            return;
        }
        let slot = this.bind().slot;
        let next = route(nav.call(
            "parking_route",
            &[
                this.get_global_position().to_variant(),
                vehicle.to_variant(),
                role(),
                slot.to_variant(),
            ],
        ));
        if next.is_empty() {
            let mut s = this.bind_mut();
            s.park_retry = s.clock + 1.1;
            return;
        }
        Self::set_route(&mut this, next, PARKING_TARGET);
    }
    #[func(gd_self)]
    fn setup(
        mut this: Gd<Self>,
        manager: Gd<Node3D>,
        house: Gd<Node3D>,
        mut truck: Gd<Node3D>,
        level: i64,
        mut shared: Gd<Object>,
        #[opt(default = 0)] position_slot: i64,
    ) {
        let tier = level.clamp(1, 3);
        let slot = position_slot.clamp(0, 2);
        let constants = script("res://scripts/rules.gd").get_script_constant_map();
        let spec = constants
            .get_or_nil("COLLECTORS")
            .to::<godot::builtin::AnyArray>()
            .at(tier as usize)
            .to::<VarDictionary>();
        {
            let mut s = this.bind_mut();
            s.cleanup = Some(manager);
            s.stage = Some(house);
            s.vehicle = Some(truck.clone());
            s.tier = tier;
            s.slot = slot;
            s.spec = spec;
            s.navigation = Some(shared.clone());
        }
        shared.call("configure_parking", &[truck.to_variant()]);
        shared.call(
            "register_worker",
            &[this.to_variant(), slot.to_variant(), role()],
        );
        this.set_name(&GString::from(&if slot == 0 {
            "CollectorRobot".to_owned()
        } else {
            format!("CollectorRobot{}", slot + 1)
        }));
        this.set_collision_layer(2);
        this.set_collision_mask(1);
        this.set_floor_snap_length(0.32);
        this.set_floor_max_angle(55_f32.to_radians());
        let mut capsule = CapsuleShape3D::new_gd();
        capsule.set_radius(0.22);
        capsule.set_height(1.20);
        let mut shape = CollisionShape3D::new_alloc();
        shape.set_shape(&capsule);
        shape.set_position(Vector3::UP * (capsule.get_height() * 0.5 + 0.025));
        this.add_child(&shape);
        let spawn = vec3(truck.call("helper_spawn_position", &[role(), slot.to_variant()]));
        this.set_global_position(spawn);
        let body = Node3D::new_alloc();
        this.add_child(&body);
        let model = script("res://scripts/robot_art.gd")
            .call("collector", &[body.to_variant()])
            .to::<VarDictionary>();
        let mut s = this.bind_mut();
        s.body_art = Some(body);
        s.chassis = get_node(&model, "chassis");
        s.wheels = model
            .get_or_nil("wheels")
            .try_to::<Array<Gd<Node3D>>>()
            .unwrap_or_default();
        s.arm = get_node(&model, "arm");
        s.head = get_node(&model, "head");
        s.lamp = model.get_or_nil("lamp").try_to::<Gd<MeshInstance3D>>().ok();
        drop(s);
        Self::refresh_bag(this);
    }
    #[func(gd_self)]
    fn refresh_bag(mut this: Gd<Self>) {
        let (old, active, body, layer) = {
            let mut s = this.bind_mut();
            (
                s.cargo_art.take(),
                s.active_bag,
                s.body_art.clone(),
                s.floor_layer,
            )
        };
        if let Some(mut old) = old.filter(|o| o.is_instance_valid()) {
            old.queue_free();
        }
        let Some((mut cleanup, _, _, _)) = Self::context(&this) else {
            return;
        };
        let bags = dict(&cleanup, "bags");
        if active == 0 || !bags.contains_key(active) {
            return;
        }
        let Some(body) = body else {
            return;
        };
        let mut art = cleanup
            .call("bag_mesh", &[body.to_variant()])
            .to::<Gd<Node3D>>();
        art.set_position(Vector3::new(0., 0.68, 0.19));
        let fraction = num(bags
            .get_or_nil(active)
            .to::<VarDictionary>()
            .get_or_nil("units"))
            / num(cleanup.get("capacity"));
        art.set_scale(Vector3::ONE * (0.40 + (0.72 - 0.40) * fraction) as f32);
        set_layer(&art, layer);
        this.bind_mut().cargo_art = Some(art);
    }
    #[func(gd_self)]
    fn remaining(this: Gd<Self>) -> i64 {
        let Some((cleanup, _, _, _)) = Self::context(&this) else {
            return 0;
        };
        let capacity = int(cleanup.get("capacity"));
        let active = this.bind().active_bag;
        let bags = dict(&cleanup, "bags");
        if active != 0 {
            if let Some(bag) = bags.get(active) {
                return capacity - int(bag.to::<VarDictionary>().get_or_nil("units"));
            }
        }
        capacity
    }
    #[func(gd_self)]
    fn collect_nearby(mut this: Gd<Self>) -> bool {
        let (delay, pending) = {
            let s = this.bind();
            (s.action_delay, s.pending_bag)
        };
        let remaining = Self::remaining(this.clone());
        if delay > 0. || remaining == 0 || pending != 0 {
            return false;
        }
        let Some((mut cleanup, _, _, mut nav)) = Self::context(&this) else {
            return false;
        };
        let records = dict(&cleanup, "records");
        let own = this.to_variant();
        let pos = this.get_global_position();
        let mut nearest = 0_i64;
        let mut dist = 1000_f32;
        for (key, v) in records.iter_shared() {
            let id = int(key);
            let rec = v.to::<VarDictionary>();
            let point = rec_position(&rec);
            if rec_state(&rec) != "floor"
                || int(rec.get_or_nil("volume")) > remaining
                || !boolean(nav.call(
                    "dispatch_available",
                    &[own.clone(), role(), point.to_variant()],
                ))
            {
                continue;
            }
            let distance = pos.distance_to(point);
            if distance < dist
                && boolean(cleanup.call("collector_reachable", &[id.to_variant(), own.clone()]))
            {
                nearest = id;
                dist = distance;
            }
        }
        if nearest == 0 {
            return false;
        }
        if !boolean(nav.call(
            "reserve_dispatch",
            &[
                own.clone(),
                role(),
                rec_position(&records.get_or_nil(nearest).to::<VarDictionary>()).to_variant(),
            ],
        )) {
            return false;
        }
        let bag = int(cleanup.call("collector_pickup", &[nearest.to_variant(), own.clone()]));
        if bag == 0 {
            return false;
        }
        {
            let mut s = this.bind_mut();
            s.active_bag = bag;
            s.collected_rods += 1;
        }
        cleanup.call("clear_claim", &[role(), own.clone()]);
        {
            let mut s = this.bind_mut();
            s.target_id = 0;
            s.path.clear();
            s.idle_since = s.clock;
            s.idle_start = -1.;
            s.action_delay = num(s.spec.get_or_nil("delay"));
            s.gesture = 0.32;
            s.gesture_pick = true;
        }
        Self::refresh_bag(this);
        true
    }
    #[func(gd_self)]
    fn toss_working_bag(mut this: Gd<Self>) -> bool {
        let (bag, delay) = {
            let s = this.bind();
            (s.active_bag, s.action_delay)
        };
        if bag == 0 || delay > 0. {
            return false;
        }
        let Some((mut cleanup, _, _, _)) = Self::context(&this) else {
            return false;
        };
        if !boolean(cleanup.call("collector_throw", &[bag.to_variant(), this.to_variant()])) {
            return false;
        }
        {
            let mut s = this.bind_mut();
            s.pending_bag = bag;
            s.active_bag = 0;
            s.action_delay = 0.34;
            s.gesture = 0.32;
            s.gesture_pick = false;
        }
        Self::refresh_bag(this);
        true
    }
    #[func(gd_self)]
    fn choose_work(mut this: Gd<Self>) {
        let (delay, pending, rotate) = {
            let s = this.bind();
            (s.action_delay, s.pending_bag, s.rotate_home)
        };
        if delay > 0. || pending != 0 {
            return;
        }
        if rotate {
            Self::idle_parking(this.clone());
            this.bind_mut().decision_delay = 0.35;
            return;
        }
        if Self::has_work(this.clone()) {
            this.bind_mut().idle_start = -1.;
        }
        let remaining = Self::remaining(this.clone());
        if remaining == 0 {
            if !Self::toss_working_bag(this.clone()) {
                Self::plan_drop_area(this.clone());
                this.bind_mut().decision_delay = 0.4;
            }
            return;
        }
        let Some((mut cleanup, _, _, mut nav)) = Self::context(&this) else {
            return;
        };
        let (clock, retry) = {
            let s = this.bind();
            (s.clock, s.retry.clone())
        };
        let own = this.to_variant();
        let pos = this.get_global_position();
        let mut targets = Vec::new();
        for (key, v) in dict(&cleanup, "records").iter_shared() {
            let id = int(key);
            let rec = v.to::<VarDictionary>();
            let point = rec_position(&rec);
            if rec_state(&rec) != "floor"
                || int(rec.get_or_nil("volume")) > remaining
                || num(retry.get_or_nil(id)) > clock
                || !boolean(cleanup.call(
                    "claim_zone_available",
                    &[role(), id.to_variant(), own.clone()],
                ))
                || !boolean(nav.call("basement_available", &[own.clone(), point.to_variant()]))
                || !boolean(nav.call(
                    "dispatch_available",
                    &[own.clone(), role(), point.to_variant()],
                ))
            {
                continue;
            }
            targets.push((pos.distance_to(point), id, point));
        }
        if !targets.is_empty() && !boolean(nav.get("prepared")) {
            nav.call("prepare_step", &[64_i64.to_variant()]);
            return;
        }
        targets.sort_by(|a, b| a.0.total_cmp(&b.0));
        for (_, id, point) in targets.into_iter().take(5) {
            let next = route(nav.call(
                "route",
                &[pos.to_variant(), point.to_variant(), false.to_variant()],
            ));
            if next.is_empty() {
                this.bind_mut().retry.set(id, clock + 8.);
                continue;
            }
            if !boolean(cleanup.call("claim_work", &[role(), id.to_variant(), own.clone()])) {
                continue;
            }
            if !boolean(nav.call("reserve_basement", &[own.clone(), point.to_variant()]))
                || !boolean(nav.call(
                    "reserve_dispatch",
                    &[own.clone(), role(), point.to_variant()],
                ))
            {
                continue;
            }
            Self::set_route(&mut this, next, id);
            return;
        }
        let (active, idle_since) = {
            let s = this.bind();
            (s.active_bag, s.idle_since)
        };
        if active != 0 && clock - idle_since > 0.75 && !Self::toss_working_bag(this.clone()) {
            Self::plan_drop_area(this.clone());
        }
        let (active, pending) = {
            let s = this.bind();
            (s.active_bag, s.pending_bag)
        };
        if active == 0 && pending == 0 {
            let mut next = route(nav.call("retreat_upstairs", &[own.clone()]));
            if next.is_empty() {
                next = route(nav.call("idle_stair_exit", &[own.clone()]));
            }
            if !next.is_empty() {
                Self::set_route(&mut this, next, -1);
            } else {
                Self::idle_parking(this.clone());
            }
        }
        this.bind_mut().decision_delay = 0.4;
    }
    #[func(gd_self)]
    fn plan_drop_area(mut this: Gd<Self>) {
        let Some((mut cleanup, mut stage, _, mut nav)) = Self::context(&this) else {
            return;
        };
        if !boolean(nav.get("prepared")) {
            nav.call("prepare_step", &[64_i64.to_variant()]);
            return;
        }
        let p = this.get_global_position();
        let bag = this.bind().active_bag;
        let items = nav
            .call(
                "_nearby",
                &[p.to_variant(), 2.8_f64.to_variant(), 0.55_f64.to_variant()],
            )
            .to::<godot::builtin::AnyArray>();
        for candidate in items.iter_shared().take(24) {
            let point = candidate
                .to::<VarDictionary>()
                .get_or_nil("point")
                .to::<Vector3>();
            if p.distance_to(point) < 0.65 {
                continue;
            }
            let mut room = false;
            for offset in [
                Vector3::new(0.8, 0., 0.),
                Vector3::new(-0.8, 0., 0.),
                Vector3::new(0., 0., 0.8),
                Vector3::new(0., 0., -0.8),
            ] {
                let ground = stage.call(
                    "ground_support",
                    &[
                        (point + offset).to_variant(),
                        point.y.to_variant(),
                        point.to_variant(),
                    ],
                );
                if boolean(cleanup.call("collector_drop_safe", &[ground, bag.to_variant()])) {
                    room = true;
                    break;
                }
            }
            if !room {
                continue;
            }
            let next = route(nav.call(
                "route",
                &[p.to_variant(), point.to_variant(), true.to_variant()],
            ));
            if next.is_empty() {
                continue;
            }
            Self::set_route(&mut this, next, -1);
            return;
        }
    }
    #[func(gd_self)]
    fn open_door(this: Gd<Self>, next: Vector3) -> bool {
        let p = this.get_global_position();
        if p.y < -0.45 {
            return false;
        }
        let Some(stage) = this.bind().stage.clone() else {
            return false;
        };
        let doors = stage.get("doors").to::<VarDictionary>();
        for (_, v) in doors.iter_shared() {
            let Ok(mut door) = v.try_to::<Gd<Node3D>>() else {
                continue;
            };
            let center = door.get_global_position()
                + Basis::from_axis_angle(Vector3::UP, num(door.get("closed_y")) as f32)
                    * Vector3::new((num(door.get("leaf_width")) * 0.5) as f32, 0., 0.);
            if p.distance_to(center) < 2.65 && next.distance_to(center) < 2.65 {
                door.set("target_open", &true.to_variant());
                if (num(door.get("angle")) - num(door.get("swing"))).abs() > 0.09 {
                    return true;
                }
            }
        }
        false
    }
    #[func(gd_self)]
    fn animate(mut this: Gd<Self>, delta: f64, moving: bool) {
        let (
            wheels,
            chassis,
            arm,
            head,
            lamp,
            art,
            mut nav,
            clock,
            gesture,
            pick,
            target,
            speed,
            layer,
        ) = {
            let mut s = this.bind_mut();
            s.gesture = (s.gesture - delta).max(0.);
            (
                s.wheels.clone(),
                s.chassis.clone(),
                s.arm.clone(),
                s.head.clone(),
                s.lamp.clone(),
                s.body_art.clone(),
                s.navigation.clone(),
                s.clock,
                s.gesture,
                s.gesture_pick,
                s.target_id,
                num(s.spec.get_or_nil("speed")),
                s.floor_layer,
            )
        };
        if moving {
            for mut wheel in wheels.iter_shared() {
                let x = (wheel.get_rotation().x - (speed * delta / 0.135) as f32
                    + std::f32::consts::PI)
                    .rem_euclid(std::f32::consts::TAU)
                    - std::f32::consts::PI;
                set_rot(&mut wheel, 0, x);
            }
        }
        if let Some(mut ch) = chassis {
            let mut p = ch.get_position();
            p.y = if moving {
                ((clock * 18.).sin() * 0.003) as f32
            } else {
                0.
            };
            ch.set_position(p);
        }
        let bend = if gesture > 0. {
            (gesture / 0.32 * std::f64::consts::PI).sin()
        } else {
            0.
        };
        if let Some(mut arm) = arm {
            let x = arm.get_rotation().x;
            let target = (if pick { -0.70 * bend } else { 0.80 * bend }) as f32;
            set_rot(&mut arm, 0, x + (target - x) * (delta * 17.).min(1.) as f32);
        }
        if let Some(mut head) = head {
            set_rot(
                &mut head,
                1,
                if target == 0 {
                    ((clock * 2.4).sin() * 0.12) as f32
                } else {
                    0.
                },
            );
        }
        if let Some(mut lamp) = lamp {
            lamp.set_visible(gesture > 0. || clock % 1.2 < 0.8);
        }
        if let (Some(art), Some(nav)) = (art, nav.as_mut()) {
            nav.call(
                "align_robot_art",
                &[this.to_variant(), art.to_variant(), delta.to_variant()],
            );
            let new = int(nav.call("visual_layer", &[this.get_global_position().to_variant()]));
            if new != layer {
                this.bind_mut().floor_layer = new;
                set_layer(&art, new);
            }
        }
    }
}

#[godot_api]
impl ICharacterBody3D for RKCollectorRobot {
    #[func(gd_self)]
    fn physics_process(mut this: Gd<Self>, delta: f64) {
        macro_rules! get {
            ($field:ident) => {{
                let s = this.bind();
                let value = s.$field.clone();
                drop(s);
                value
            }};
        }
        macro_rules! put {
            ($field:ident,$expr:expr) => {{
                let value = $expr;
                this.bind_mut().$field = value;
            }};
        }
        let own = this.to_variant();
        let vehicle = get!(vehicle);
        if vehicle.as_ref().is_none_or(|v| {
            !v.is_instance_valid() || v.get("state").to::<GString>().to_string() != "parked"
        }) {
            if let Some(mut nav) = get!(navigation) {
                nav.call("release_stair", &[own.clone()]);
                nav.call("release_basement", &[own.clone()]);
                nav.call("release_dispatch", &[own.clone(), role()]);
            }
            if let Some(mut cleanup) = get!(cleanup).filter(|v| v.is_instance_valid()) {
                cleanup.call("clear_claim", &[role(), own]);
            }
            return;
        }
        let Some((mut cleanup, _, _, mut nav)) = Self::context(&this) else {
            return;
        };
        put!(clock, get!(clock) + delta);
        nav.call(
            "maintain_basement",
            &[
                own.clone(),
                get!(path).to_variant(),
                get!(path_index).to_variant(),
            ],
        );
        nav.call(
            "maintain_dispatch",
            &[
                own.clone(),
                role(),
                get!(path).to_variant(),
                get!(path_index).to_variant(),
            ],
        );
        if boolean(nav.get("multi_workers"))
            && get!(dropped_bags) - get!(rotation_bags) >= 2
            && get!(active_bag) == 0
            && get!(pending_bag) == 0
        {
            put!(rotation_bags, get!(dropped_bags));
            let owner = nav.call("indoor_owner", &[role()]);
            if owner
                .try_to::<Gd<Object>>()
                .is_ok_and(|n| n.instance_id() == this.instance_id())
            {
                put!(rotate_home, true);
                put!(idle_start, get!(clock) - 2.);
                cleanup.call("clear_claim", &[role(), own.clone()]);
                Self::clear_target(&mut this);
                put!(decision_delay, 0.);
            }
        }
        {
            let mut s = this.bind_mut();
            s.action_delay = (s.action_delay - delta).max(0.);
            s.decision_delay = (s.decision_delay - delta).max(0.);
        }
        let y = if this.is_on_floor() { -0.1 } else { -3. };
        this.set_velocity(Vector3::new(0., y, 0.));
        let target = get!(target_id);
        let records = dict(&cleanup, "records");
        if target > 0
            && (!records.contains_key(target)
                || rec_state(&records.get_or_nil(target).to::<VarDictionary>()) != "floor"
                || !boolean(cleanup.call(
                    "claim_available",
                    &[role(), target.to_variant(), own.clone()],
                )))
        {
            cleanup.call("clear_claim", &[role(), own.clone(), target.to_variant()]);
            Self::clear_target(&mut this);
        }
        if [PARKING_TARGET, PARKED_TARGET].contains(&get!(target_id)) && get!(decision_delay) <= 0.
        {
            put!(decision_delay, 0.28);
            if Self::has_work(this.clone()) && !get!(rotate_home) {
                Self::clear_target(&mut this);
                put!(decision_delay, 0.);
                put!(idle_start, -1.);
            }
        }
        let collected = if get!(rotate_home) {
            false
        } else {
            Self::collect_nearby(this.clone())
        };
        if !collected && get!(target_id) == 0 && get!(decision_delay) <= 0. {
            Self::choose_work(this.clone());
        }
        let stair_waiting = boolean(nav.call(
            "stair_wait",
            &[
                own.clone(),
                get!(path).to_variant(),
                get!(path_index).to_variant(),
            ],
        ));
        if !collected && !stair_waiting {
            let path = get!(path);
            let idx = get!(path_index) as usize;
            let target = get!(target_id);
            if idx < path.len() && target != 0 {
                let next = path.as_slice()[idx];
                let offset = next - this.get_global_position();
                let flat = Vector3::new(offset.x, 0., offset.z);
                if flat.length() < 0.10 && offset.y.abs() < 0.55 {
                    put!(path_index, get!(path_index) + 1);
                    put!(blocked_time, 0.);
                } else {
                    let waiting = Self::open_door(this.clone(), next);
                    let walk = flat.normalized()
                        * num(get!(spec).get_or_nil("speed"))
                            .min(f64::from(flat.length()) / delta.max(0.001))
                            as f32;
                    if !waiting {
                        let mut v = this.get_velocity();
                        v.x = walk.x;
                        v.z = walk.z;
                        this.set_velocity(v);
                    } else {
                        put!(blocked_time, get!(blocked_time) + delta * 0.45);
                    }
                    nav.call(
                        "face_step",
                        &[own.clone(), next.to_variant(), delta.to_variant()],
                    );
                }
            } else if target == PARKING_TARGET {
                let mut s = this.bind_mut();
                s.target_id = PARKED_TARGET;
                s.path.clear();
                s.parked_count += 1;
                s.decision_delay = 0.28;
                s.rotate_home = false;
            } else if target != 0 && target != PARKED_TARGET {
                if target > 0 {
                    let clock = get!(clock);
                    this.bind_mut().retry.set(target, clock + 6.);
                    cleanup.call("clear_claim", &[role(), own.clone(), target.to_variant()]);
                }
                Self::clear_target(&mut this);
                put!(decision_delay, 0.2);
            }
        }
        let v = vec3(nav.call(
            "peer_motion",
            &[
                own.clone(),
                this.get_velocity().to_variant(),
                delta.to_variant(),
                stair_waiting.to_variant(),
            ],
        ));
        this.set_velocity(v);
        let before = this.get_global_position();
        let path = get!(path);
        let idx = get!(path_index) as usize;
        let following = idx < path.len() && get!(target_id) != 0;
        let trying = !stair_waiting
            && (Vector2::new(v.x, v.z).length() > 0.08
                || (following && (path.as_slice()[idx].y - before.y).abs() >= 0.55));
        let progress = if following {
            before.distance_to(path.as_slice()[idx])
        } else {
            0.
        };
        this.move_and_slide();
        let after = this.get_global_position();
        let moving = Vector2::new(after.x - before.x, after.z - before.z).length() > 0.002;
        if stair_waiting {
            put!(blocked_time, 0.);
        } else if trying
            && (!moving
                || (following && progress - after.distance_to(path.as_slice()[idx]) < 0.002))
        {
            put!(blocked_time, get!(blocked_time) + delta);
        } else if moving {
            put!(blocked_time, (get!(blocked_time) - delta * 2.).max(0.));
        }
        if get!(blocked_time) > 2.6 {
            let failed = path.as_slice().get(idx).copied().unwrap_or(Vector3::INF);
            let retreat = route(nav.call("retreat_stair", &[own.clone(), failed.to_variant()]));
            let target = get!(target_id);
            if target > 0 {
                let clock = get!(clock);
                this.bind_mut().retry.set(target, clock + 6.);
                cleanup.call("clear_claim", &[role(), own.clone(), target.to_variant()]);
            }
            if !retreat.is_empty() {
                Self::set_route(&mut this, retreat, -1);
            } else {
                if target == PARKING_TARGET {
                    put!(park_retry, get!(clock) + 1.1);
                }
                Self::clear_target(&mut this);
                put!(decision_delay, 0.7);
            }
            put!(blocked_time, 0.);
        }
        Self::animate(this, delta, moving);
    }
}
