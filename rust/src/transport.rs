//! Native logistics helper. It only moves already sealed virtual bag
//! manifests through the cleanup journal and real scene navigation.
use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use godot::classes::{
    CapsuleShape3D, CharacterBody3D, CollisionShape3D, ICharacterBody3D, MeshInstance3D, Node3D,
    Object, PackedScene, PhysicsRayQueryParameters3D, ResourceLoader, Script, SpotLight3D,
    StandardMaterial3D, VisualInstance3D,
};
use godot::prelude::*;
fn n(v: Variant) -> f64 {
    v.try_to::<f64>()
        .or_else(|_| v.try_to::<i64>().map(|v| v as f64))
        .unwrap_or(0.)
}
fn i(v: Variant) -> i64 {
    v.try_to::<i64>().unwrap_or_else(|_| n(v) as i64)
}
fn b(v: Variant) -> bool {
    v.try_to::<bool>().unwrap_or(false)
}
fn role() -> Variant {
    "transport".to_variant()
}
fn script(path: &str) -> Gd<Script> {
    ResourceLoader::singleton()
        .load(path)
        .expect("RK visual resource")
        .cast()
}
fn dict(obj: &Gd<Node3D>, key: &str) -> VarDictionary {
    obj.get(key).to::<VarDictionary>()
}
fn state(d: &VarDictionary) -> String {
    d.get_or_nil("state").to::<GString>().to_string()
}
fn pos(d: &VarDictionary) -> Vector3 {
    d.get_or_nil("position").to::<Vector3>()
}
fn route(v: Variant) -> PackedVector3Array {
    v.try_to::<PackedVector3Array>().unwrap_or_default()
}
fn layer(root: &Gd<Node3D>, value: i64) {
    for n in root
        .find_children_ex("*")
        .type_("VisualInstance3D")
        .recursive(true)
        .owned(false)
        .done()
        .iter_shared()
    {
        if let Ok(mut v) = n.try_cast::<VisualInstance3D>() {
            v.set_layer_mask(value as u32);
        }
    }
}
fn mat(color: Color, r: f64, e: f64) -> Gd<StandardMaterial3D> {
    script("res://scripts/visuals.gd")
        .call(
            "material",
            &[color.to_variant(), r.to_variant(), e.to_variant()],
        )
        .to::<Gd<StandardMaterial3D>>()
}
#[derive(GodotClass)]
#[class(base=CharacterBody3D,init)]
pub struct RKLogisticsAssistant {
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
    cargo: Array<i64>,
    #[var]
    completed_trips: i64,
    #[var]
    path: PackedVector3Array,
    #[var]
    path_index: i64,
    #[var]
    target_id: i64,
    #[var]
    #[init(val=GString::from("idle"))]
    destination: GString,
    #[var]
    retry: VarDictionary,
    #[var]
    clock: f64,
    #[var]
    decide_in: f64,
    #[var]
    action_delay: f64,
    #[var]
    blocked_time: f64,
    #[var]
    walking_phase: f64,
    #[var]
    body_art: Option<Gd<Node3D>>,
    #[var]
    carry_art: Option<Gd<Node3D>>,
    #[var]
    rig: VarDictionary,
    #[var]
    #[init(val = 1)]
    floor_layer: i64,
    #[var]
    status_lights: Array<Gd<MeshInstance3D>>,
    #[var]
    beacon: Option<Gd<Node3D>>,
    #[var]
    wheels: Array<Gd<Node3D>>,
    #[var]
    chassis: Option<Gd<Node3D>>,
    #[var]
    #[init(val=-1.0)]
    idle_start: f64,
    #[var]
    park_retry: f64,
    #[var]
    parked_count: i64,
}
impl RKLogisticsAssistant {
    fn ctx(this: &Gd<Self>) -> Option<(Gd<Node3D>, Gd<Node3D>, Gd<Node3D>, Gd<Object>)> {
        let s = this.bind();
        Some((
            s.cleanup.clone()?,
            s.stage.clone()?,
            s.vehicle.clone()?,
            s.navigation.clone()?,
        ))
    }
    fn set_route(this: &mut Gd<Self>, path: PackedVector3Array, kind: &str, target: i64) {
        let mut s = this.bind_mut();
        s.path = path;
        s.path_index = 0;
        s.destination = kind.into();
        s.target_id = target;
        s.blocked_time = 0.;
    }
    fn idle(this: &mut Gd<Self>, delay: f64) {
        let mut s = this.bind_mut();
        s.destination = "idle".into();
        s.path.clear();
        s.decide_in = delay;
    }
}
#[godot_api]
impl RKLogisticsAssistant {
    #[func(gd_self)]
    fn setup(
        mut this: Gd<Self>,
        manager: Gd<Node3D>,
        house: Gd<Node3D>,
        mut truck: Gd<Node3D>,
        level: i64,
        shared: Option<Gd<Object>>,
        #[opt(default = 0)] position_slot: i64,
    ) {
        let tier = level.clamp(1, 3);
        let slot = position_slot.clamp(0, 2);
        let spec = script("res://scripts/rules.gd")
            .get_script_constant_map()
            .get_or_nil("ASSISTANTS")
            .to::<godot::builtin::AnyArray>()
            .at(tier as usize)
            .to::<VarDictionary>();
        let mut nav = shared.unwrap_or_else(|| {
            let mut nav=crate::logistics_navigation::RKLogisticsNavigation::new_gd();
            nav.bind_mut().configure(house.clone());
            nav.upcast::<Object>()
        });
        {
            let mut s = this.bind_mut();
            s.cleanup = Some(manager);
            s.stage = Some(house);
            s.vehicle = Some(truck.clone());
            s.tier = tier;
            s.slot = slot;
            s.spec = spec;
            s.navigation = Some(nav.clone());
        }
        this.set_name(&GString::from(&if slot == 0 {
            "LogisticsAssistant".to_owned()
        } else {
            format!("LogisticsAssistant{}", slot + 1)
        }));
        this.set_collision_layer(2);
        this.set_collision_mask(1);
        this.set_floor_snap_length(0.32);
        this.set_floor_max_angle(55_f32.to_radians());
        let mut capsule = CapsuleShape3D::new_gd();
        capsule.set_radius(0.22);
        capsule.set_height(1.43);
        let mut col = CollisionShape3D::new_alloc();
        col.set_shape(&capsule);
        col.set_position(Vector3::UP * (capsule.get_height() * 0.5 + 0.025));
        this.add_child(&col);
        let spawn = truck
            .call("helper_spawn_position", &[role(), slot.to_variant()])
            .to::<Vector3>();
        this.set_global_position(spawn);
        nav.call("configure_parking", &[truck.to_variant()]);
        nav.call(
            "register_worker",
            &[this.to_variant(), slot.to_variant(), role()],
        );
        Self::build_model(this.clone());
        Self::refresh_cargo(this);
    }
    #[func(gd_self)]
    fn build_robot(mut this: Gd<Self>) {
        let Some(body) = this.bind().body_art.clone() else {
            return;
        };
        let model = script("res://scripts/robot_art.gd")
            .call("logistics", &[body.to_variant()])
            .to::<VarDictionary>();
        let mut chassis = model.get_or_nil("chassis").to::<Gd<Node3D>>();
        {
            let mut s = this.bind_mut();
            s.chassis = Some(chassis.clone());
            s.wheels = model.get_or_nil("wheels").to::<Array<Gd<Node3D>>>();
            s.status_lights = model.get_or_nil("status").to::<Array<Gd<MeshInstance3D>>>();
            s.beacon = model.get_or_nil("beacon").try_to::<Gd<Node3D>>().ok();
        }
        let mut lamp = SpotLight3D::new_alloc();
        lamp.set_position(Vector3::new(0., 0.55, -0.56));
        lamp.set_color(Color::from_rgb(0.82, 0.95, 1.));
        lamp.set_param(godot::classes::light_3d::Param::ENERGY, 1.4);
        lamp.set_param(godot::classes::light_3d::Param::RANGE, 5.);
        lamp.set_param(godot::classes::light_3d::Param::SPOT_ANGLE, 38.);
        lamp.set_shadow(false);
        lamp.set_cull_mask(3);
        chassis.add_child(&lamp);
    }
    #[func(gd_self)]
    fn build_model(mut this: Gd<Self>) {
        let mut art = Node3D::new_alloc();
        this.add_child(&art);
        this.bind_mut().body_art = Some(art.clone());
        let tier = this.bind().tier;
        if tier < 3 {
            let mut visual = script("res://scripts/visuals.gd");
            let scene = visual
                .call(
                    "character_scene",
                    &["res://assets/characters/exterminator.glb".to_variant()],
                )
                .to::<Gd<PackedScene>>();
            let mut model = scene.instantiate().expect("worker mesh").cast::<Node3D>();
            art.add_child(&model);
            model.set_scale(Vector3::ONE * 0.85);
            visual.call(
                "apply_suit_color",
                &[
                    model.to_variant(),
                    (if tier == 1 { "basic" } else { "reinforced" }).to_variant(),
                ],
            );
            let mut rig = VarDictionary::new();
            for key in [
                "ThighL",
                "ThighR",
                "ShinL",
                "ShinR",
                "UpperArmL",
                "UpperArmR",
            ] {
                if let Some(n) = model.find_child_ex(key).recursive(true).owned(false).done() {
                    rig.set(key, &n);
                }
            }
            this.bind_mut().rig = rig;
            visual.call(
                "shape",
                &[
                    art.to_variant(),
                    "box".to_variant(),
                    Vector3::new(0., 1.23, -0.23).to_variant(),
                    Vector3::new(0.18, 0.12, 0.035).to_variant(),
                    Color::from_rgb(0.18, 0.88, 0.76).to_variant(),
                ],
            );
        } else {
            Self::build_robot(this.clone());
        }
        for n in art
            .find_children_ex("*")
            .type_("MeshInstance3D")
            .recursive(true)
            .owned(false)
            .done()
            .iter_shared()
        {
            if let Ok(mut v) = n.try_cast::<MeshInstance3D>() {
                v.set_cast_shadows_setting(ShadowCastingSetting::OFF);
            }
        }
    }
    #[func(gd_self)]
    fn refresh_cargo(mut this: Gd<Self>) {
        let (old, body, cargo, tier, floor, lights) = {
            let mut s = this.bind_mut();
            (
                s.carry_art.take(),
                s.body_art.clone(),
                s.cargo.clone(),
                s.tier,
                s.floor_layer,
                s.status_lights.clone(),
            )
        };
        if let Some(mut old) = old.filter(|v| v.is_instance_valid()) {
            old.queue_free();
        }
        let Some(mut body) = body else {
            return;
        };
        let Some((mut cleanup, _, _, _)) = Self::ctx(&this) else {
            return;
        };
        let art = Node3D::new_alloc();
        body.add_child(&art);
        for index in 0..cargo.len() {
            let mut bag = cleanup
                .call("bag_mesh", &[art.to_variant()])
                .to::<Gd<Node3D>>();
            bag.set_position(Vector3::new(
                if index % 2 == 0 { -0.33 } else { 0.33 },
                0.30 + (index / 2) as f32 * 0.25,
                0.26 + (index / 2) as f32 * 0.10,
            ));
            bag.set_scale(Vector3::ONE * 0.72);
            if tier == 3 {
                bag.set_scale(Vector3::ONE * 0.66);
                bag.set_position(if index == 4 {
                    Vector3::new(0., 0.81, 0.18)
                } else {
                    Vector3::new(
                        if index % 2 == 0 { -0.13 } else { 0.13 },
                        0.49,
                        0.02 + 0.31 * (index / 2) as f32,
                    )
                });
            }
        }
        layer(&art, floor);
        for (idx, mut light) in lights.iter_shared().enumerate() {
            let lit = idx < cargo.len();
            light.set_material_override(&mat(
                if lit {
                    Color::from_rgb(0.20, 1., 0.45)
                } else {
                    Color::from_rgb(0.20, 0.25, 0.28)
                },
                0.5,
                if lit { 1.5 } else { 0. },
            ));
        }
        this.bind_mut().carry_art = Some(art);
    }
    #[func(gd_self)]
    fn has_work(this: Gd<Self>) -> bool {
        if !this.bind().cargo.is_empty() {
            return true;
        }
        let Some((mut cleanup, _, _, mut nav)) = Self::ctx(&this) else {
            return false;
        };
        let own = this.to_variant();
        if i(cleanup.call("free_for_assistant", &[own.clone()])) == 0 {
            return false;
        }
        for (_, entry) in dict(&cleanup, "bags").iter_shared() {
            let bag = entry.to::<VarDictionary>();
            if state(&bag) != "floor" {
                continue;
            }
            let p = pos(&bag).to_variant();
            if b(nav.call("dispatch_available", &[own.clone(), role(), p.clone()]))
                && b(nav.call("basement_available", &[own.clone(), p]))
            {
                return true;
            }
        }
        false
    }
    #[func(gd_self)]
    fn idle_parking(mut this: Gd<Self>) {
        if Self::has_work(this.clone()) {
            this.bind_mut().idle_start = -1.;
            return;
        }
        {
            let mut s = this.bind_mut();
            if s.idle_start < 0. {
                s.idle_start = s.clock;
            }
            if s.clock - s.idle_start < 1.4 || s.clock < s.park_retry {
                return;
            }
        }
        let Some((_, _, vehicle, mut nav)) = Self::ctx(&this) else {
            return;
        };
        if !b(nav.get("prepared")) {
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
        Self::set_route(&mut this, next, "parking", 0);
    }
    #[func(gd_self)]
    fn grab_nearby(mut this: Gd<Self>) {
        let (spec, delay, length, retry, clock) = {
            let s = this.bind();
            (
                s.spec.clone(),
                s.action_delay,
                s.cargo.len() as i64,
                s.retry.clone(),
                s.clock,
            )
        };
        let Some((mut cleanup, _, _, _)) = Self::ctx(&this) else {
            return;
        };
        let own = this.to_variant();
        if !spec.contains_key("reach")
            || delay > 0.
            || length
                >= i(spec.get_or_nil("bags"))
                    .min(i(cleanup.call("free_for_assistant", &[own.clone()])))
        {
            return;
        }
        for (key, value) in dict(&cleanup, "bags").iter_shared() {
            let id = i(key);
            let bag = value.to::<VarDictionary>();
            if state(&bag) != "floor"
                || n(retry.get_or_nil(id)) > clock
                || !b(cleanup.call("claim_available", &[role(), id.to_variant(), own.clone()]))
            {
                continue;
            }
            if b(cleanup.call("assistant_pickup", &[id.to_variant(), own.clone()])) {
                this.bind_mut().cargo.push(id);
                Self::refresh_cargo(this.clone());
                this.bind_mut().action_delay = n(spec.get_or_nil("delay"));
                let dest = this.bind().destination.to_string();
                if ["bag", "parking", "parked"].contains(&dest.as_str()) {
                    cleanup.call("clear_claim", &[role(), own.clone()]);
                    let mut s = this.bind_mut();
                    s.idle_start = -1.;
                    s.destination = "idle".into();
                    s.path.clear();
                }
                return;
            }
        }
    }
    #[func(gd_self)]
    fn plan(mut this: Gd<Self>, to: Vector3, kind: GString, #[opt(default = 0)] id: i64) -> bool {
        let Some((mut cleanup, _, _, mut nav)) = Self::ctx(&this) else {
            return false;
        };
        let own = this.to_variant();
        let point = to.to_variant();
        let kind = kind.to_string();
        if !b(nav.call("basement_available", &[own.clone(), point.clone()]))
            || !b(nav.call("dispatch_available", &[own.clone(), role(), point.clone()]))
        {
            return false;
        }
        let next = route(nav.call(
            "route",
            &[
                this.get_global_position().to_variant(),
                point.clone(),
                (kind == "truck").to_variant(),
            ],
        ));
        if next.is_empty() {
            return false;
        }
        if kind == "bag" && !b(cleanup.call("claim_work", &[role(), id.to_variant(), own.clone()]))
        {
            return false;
        }
        if !b(nav.call("reserve_basement", &[own.clone(), point.clone()]))
            || !b(nav.call("reserve_dispatch", &[own.clone(), role(), point]))
        {
            return false;
        }
        if kind != "bag" {
            cleanup.call("clear_claim", &[role(), own]);
        }
        Self::set_route(&mut this, next, &kind, id);
        true
    }
    #[func(gd_self)]
    fn choose_work(mut this: Gd<Self>) {
        if this.bind().action_delay > 0. {
            return;
        }
        if Self::has_work(this.clone()) {
            this.bind_mut().idle_start = -1.;
        }
        let Some((mut cleanup, _, mut truck, mut nav)) = Self::ctx(&this) else {
            return;
        };
        let own = this.to_variant();
        let pos0 = this.get_global_position();
        if i(truck.call("free_bags", &[])) == 0 {
            if !this.bind().cargo.is_empty() {
                Self::return_cargo(this.clone());
            }
            let next = route(nav.call("idle_stair_exit", &[own.clone()]));
            if !next.is_empty() {
                Self::set_route(&mut this, next, "stair_exit", 0);
            } else {
                Self::idle(&mut this, 0.55);
                Self::idle_parking(this.clone());
            }
            return;
        }
        let (length, spec, retry, clock) = {
            let s = this.bind();
            (
                s.cargo.len() as i64,
                s.spec.clone(),
                s.retry.clone(),
                s.clock,
            )
        };
        let mut candidates = Vec::new();
        if length
            < i(spec.get_or_nil("bags")).min(i(cleanup.call("free_for_assistant", &[own.clone()])))
        {
            for (key, v) in dict(&cleanup, "bags").iter_shared() {
                let id = i(key);
                let bag = v.to::<VarDictionary>();
                let p = pos(&bag);
                if state(&bag) != "floor"
                    || n(retry.get_or_nil(id)) > clock
                    || !b(cleanup.call(
                        "claim_zone_available",
                        &[role(), id.to_variant(), own.clone()],
                    ))
                    || !b(nav.call("basement_available", &[own.clone(), p.to_variant()]))
                    || !b(nav.call("dispatch_available", &[own.clone(), role(), p.to_variant()]))
                {
                    continue;
                }
                let distance = pos0.distance_to(p);
                if length > 0 && distance > 9. {
                    continue;
                }
                candidates.push((distance, id, p));
            }
            if !candidates.is_empty() && !b(nav.get("prepared")) {
                nav.call("prepare_step", &[]);
                return;
            }
            candidates.sort_by(|a, b| a.0.total_cmp(&b.0));
            for (_, id, point) in candidates.into_iter().take(6) {
                if Self::plan(this.clone(), point, "bag".into(), id) {
                    return;
                }
                this.bind_mut().retry.set(id, clock + 5.);
            }
        }
        if !this.bind().cargo.is_empty() {
            let point = truck.call("load_position", &[]).to::<Vector3>();
            if Self::plan(this.clone(), point, "truck".into(), 0) {
                return;
            }
            Self::return_cargo(this.clone());
        }
        let mut next = route(nav.call("retreat_upstairs", &[own.clone()]));
        if next.is_empty() {
            next = route(nav.call("idle_stair_exit", &[own]));
        }
        if !next.is_empty() {
            Self::set_route(&mut this, next, "stair_exit", 0);
            return;
        }
        let mut s = this.bind_mut();
        s.destination = "idle".into();
        s.decide_in = 0.55;
        drop(s);
        Self::idle_parking(this);
    }
    #[func(gd_self)]
    fn return_cargo(mut this: Gd<Self>) {
        let Some((mut cleanup, mut stage, _, _)) = Self::ctx(&this) else {
            return;
        };
        let own = this.to_variant();
        let cargo = this.bind().cargo.duplicate_shallow();
        let p = this.get_global_position();
        for id in cargo.iter_shared() {
            for offset in [
                Vector3::ZERO,
                Vector3::new(0.48, 0., 0.),
                Vector3::new(-0.48, 0., 0.),
                Vector3::new(0., 0., 0.48),
                Vector3::new(0., 0., -0.48),
                Vector3::new(0.72, 0., 0.48),
                Vector3::new(-0.72, 0., -0.48),
                Vector3::new(1., 0., 0.),
                Vector3::new(-1., 0., 0.),
                Vector3::new(0., 0., 1.),
                Vector3::new(0., 0., -1.),
                Vector3::new(0.9, 0., 0.9),
                Vector3::new(-0.9, 0., -0.9),
            ] {
                let ground = stage
                    .call(
                        "ground_support",
                        &[(p + offset).to_variant(), p.y.to_variant(), p.to_variant()],
                    )
                    .to::<Vector3>();
                if !ground.is_finite() {
                    continue;
                }
                let clear = PhysicsRayQueryParameters3D::create_ex(
                    p + Vector3::UP * 0.5,
                    ground + Vector3::UP * 0.25,
                )
                .collision_mask(1)
                .done()
                .is_some_and(|q| {
                    this.get_world_3d()
                        .and_then(|w| w.get_direct_space_state())
                        .is_some_and(|mut state| state.intersect_ray(&q).is_empty())
                });
                if clear
                    && b(cleanup.call(
                        "assistant_return",
                        &[id.to_variant(), ground.to_variant(), own.clone()],
                    ))
                {
                    let mut s = this.bind_mut();
                    s.cargo.erase(id);
                    let clock = s.clock;
                    s.retry.set(id, clock + 8.);
                    break;
                }
            }
        }
        Self::refresh_cargo(this);
    }
    #[func(gd_self)]
    fn open_door_ahead(this: Gd<Self>, next: Vector3) -> bool {
        let p = this.get_global_position();
        if p.y < -0.45 {
            return false;
        }
        let Some(stage) = this.bind().stage.clone() else {
            return false;
        };
        for (_, v) in stage.get("doors").to::<VarDictionary>().iter_shared() {
            let Ok(mut door) = v.try_to::<Gd<Node3D>>() else {
                continue;
            };
            let center = door.get_global_position()
                + Basis::from_axis_angle(Vector3::UP, n(door.get("closed_y")) as f32)
                    * Vector3::new((n(door.get("leaf_width")) * 0.5) as f32, 0., 0.);
            if p.distance_to(center) < 2.65 && next.distance_to(center) < 2.65 {
                door.set("target_open", &true.to_variant());
                if (n(door.get("angle")) - n(door.get("swing"))).abs() > 0.09 {
                    return true;
                }
            }
        }
        false
    }
    #[func(gd_self)]
    fn animate(mut this: Gd<Self>, delta: f64, moving: bool) {
        let (speed, wheels, chassis, clock, walk, rig, empty, tier, art, mut nav, floor) = {
            let mut s = this.bind_mut();
            let speed = n(s.spec.get_or_nil("speed"));
            if moving {
                s.walking_phase += delta * speed * 3.6;
            }
            (
                speed,
                s.wheels.clone(),
                s.chassis.clone(),
                s.clock,
                s.walking_phase,
                s.rig.clone(),
                s.cargo.is_empty(),
                s.tier,
                s.body_art.clone(),
                s.navigation.clone(),
                s.floor_layer,
            )
        };
        if moving {
            for mut wheel in wheels.iter_shared() {
                let mut r = wheel.get_rotation();
                r.x = (r.x - (speed * delta / 0.145) as f32 + std::f32::consts::PI)
                    .rem_euclid(std::f32::consts::TAU)
                    - std::f32::consts::PI;
                wheel.set_rotation(r);
            }
        }
        if let Some(mut chassis) = chassis.filter(|v| v.is_instance_valid()) {
            let mut p = chassis.get_position();
            p.y = if moving {
                ((clock * 19.).sin() * 0.004) as f32
            } else {
                0.
            };
            chassis.set_position(p);
        }
        for index in 0..2 {
            let tag = if index == 0 { "L" } else { "R" };
            let gait = if moving {
                (walk + f64::from(index) * std::f64::consts::PI).sin() * 0.48
            } else {
                0.
            };
            for joint in ["Thigh", "Shin", "UpperArm"] {
                let key = format!("{}{}", joint, tag);
                if let Ok(mut n) = rig.get_or_nil(key.as_str()).try_to::<Gd<Node3D>>() {
                    if !n.is_instance_valid() {
                        continue;
                    }
                    let target = if joint == "Thigh" {
                        gait
                    } else if joint == "Shin" {
                        (-gait).max(0.) * 0.62
                    } else if empty {
                        -gait * 0.7
                    } else {
                        -0.20
                    };
                    let mut r = n.get_rotation();
                    r.x += (target as f32 - r.x) * (delta * 12.).min(1.) as f32;
                    n.set_rotation(r);
                }
            }
        }
        if let (Some(art), Some(nav)) = (art, nav.as_mut()) {
            if tier == 3 {
                nav.call(
                    "align_robot_art",
                    &[this.to_variant(), art.to_variant(), delta.to_variant()],
                );
            }
            let new = i(nav.call("visual_layer", &[this.get_global_position().to_variant()]));
            if new != floor {
                this.bind_mut().floor_layer = new;
                layer(&art, new);
            }
        }
    }
}
#[godot_api]
impl ICharacterBody3D for RKLogisticsAssistant {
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
                nav.call("release_load", &[own.clone()]);
                nav.call("release_basement", &[own.clone()]);
                nav.call("release_dispatch", &[own.clone(), role()]);
            }
            if let Some(mut cleanup) = get!(cleanup).filter(|p| p.is_instance_valid()) {
                cleanup.call("clear_claim", &[role(), own]);
            }
            this.set_velocity(Vector3::ZERO);
            return;
        }
        let Some((mut cleanup, _, mut vehicle, mut nav)) = Self::ctx(&this) else {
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
        {
            let mut s = this.bind_mut();
            s.action_delay = (s.action_delay - delta).max(0.);
            s.decide_in = (s.decide_in - delta).max(0.);
        }
        let y = if this.is_on_floor() { -0.1 } else { -3. };
        this.set_velocity(Vector3::new(0., y, 0.));
        Self::grab_nearby(this.clone());
        if let Some(mut beacon) = get!(beacon).filter(|p| p.is_instance_valid()) {
            beacon.set_visible(get!(clock) % 0.7 < 0.45);
        }
        let target = get!(target_id);
        let bags = dict(&cleanup, "bags");
        if get!(destination).to_string() == "bag"
            && (i(cleanup.call("free_for_assistant", &[own.clone()])) <= get!(cargo).len() as i64
                || !bags.contains_key(target)
                || state(&bags.get_or_nil(target).to::<VarDictionary>()) != "floor"
                || !b(cleanup.call(
                    "claim_available",
                    &[role(), target.to_variant(), own.clone()],
                )))
        {
            cleanup.call("clear_claim", &[role(), own.clone(), target.to_variant()]);
            let mut s = this.bind_mut();
            s.destination = "idle".into();
            s.path.clear();
        }
        if ["parking", "parked"].contains(&get!(destination).to_string().as_str())
            && get!(decide_in) <= 0.
        {
            put!(decide_in, 0.28);
            if Self::has_work(this.clone()) {
                Self::idle(&mut this, 0.);
                put!(idle_start, -1.);
            }
        }
        if get!(destination).to_string() == "idle" && get!(decide_in) <= 0. {
            Self::choose_work(this.clone());
        }
        let stair_waiting = b(nav.call(
            "stair_wait",
            &[
                own.clone(),
                get!(path).to_variant(),
                get!(path_index).to_variant(),
            ],
        ));
        let load_waiting = b(nav.call(
            "loading_wait",
            &[
                own.clone(),
                vehicle.to_variant(),
                (get!(destination).to_string() == "truck" && !get!(cargo).is_empty()).to_variant(),
            ],
        ));
        let waiting = stair_waiting || load_waiting;
        if b(nav.get("multi_workers"))
            && get!(destination).to_string() == "truck"
            && !waiting
            && b(vehicle.call("can_load", &[this.get_global_position().to_variant()]))
        {
            put!(path_index, get!(path).len() as i64);
        }
        let path = get!(path);
        let idx = get!(path_index) as usize;
        let destination = get!(destination).to_string();
        if idx < path.len() && destination != "idle" && !waiting {
            let next = path.as_slice()[idx];
            let offset = next - this.get_global_position();
            let flat = Vector3::new(offset.x, 0., offset.z);
            if flat.length() < 0.095 && offset.y.abs() < 0.55 {
                put!(path_index, get!(path_index) + 1);
                put!(blocked_time, 0.);
            } else {
                let door = Self::open_door_ahead(this.clone(), next);
                let walk = flat.normalized()
                    * n(get!(spec).get_or_nil("speed"))
                        .min(f64::from(flat.length()) / delta.max(0.001))
                        as f32;
                if !door {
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
        } else if destination != "idle" && !waiting && get!(action_delay) <= 0. {
            if destination == "parking" {
                let mut s = this.bind_mut();
                s.destination = "parked".into();
                s.path.clear();
                s.parked_count += 1;
            }
            if destination == "stair_exit" {
                Self::idle(&mut this, 0.2);
            }
            if destination == "bag" {
                let target = get!(target_id);
                if b(cleanup.call("assistant_pickup", &[target.to_variant(), own.clone()])) {
                    this.bind_mut().cargo.push(target);
                    Self::refresh_cargo(this.clone());
                    put!(action_delay, n(get!(spec).get_or_nil("delay")));
                } else {
                    let clock = get!(clock);
                    this.bind_mut().retry.set(target, clock + 5.);
                }
                cleanup.call("clear_claim", &[role(), own.clone(), target.to_variant()]);
                let delay = get!(action_delay);
                Self::idle(&mut this, delay);
            } else if destination == "truck" {
                let cargo = get!(cargo);
                if b(cleanup.call("assistant_deposit", &[cargo.to_variant(), own.clone()])) {
                    put!(completed_trips, get!(completed_trips) + 1);
                    let bags = dict(&cleanup, "bags");
                    for id in cargo.duplicate_shallow().iter_shared() {
                        if state(&bags.get_or_nil(id).to::<VarDictionary>()) == "delivered" {
                            this.bind_mut().cargo.erase(id);
                        }
                    }
                    Self::refresh_cargo(this.clone());
                    let mut s = this.bind_mut();
                    s.action_delay = n(s.spec.get_or_nil("delay"));
                    s.destination = "idle".into();
                    s.path.clear();
                } else if i(vehicle.call("free_bags", &[])) == 0 {
                    Self::return_cargo(this.clone());
                    Self::idle(&mut this, 0.55);
                } else {
                    put!(action_delay, 0.8);
                }
            }
        }
        let v = nav
            .call(
                "peer_motion",
                &[
                    own.clone(),
                    this.get_velocity().to_variant(),
                    delta.to_variant(),
                    waiting.to_variant(),
                ],
            )
            .to::<Vector3>();
        this.set_velocity(v);
        let before = this.get_global_position();
        let path = get!(path);
        let idx = get!(path_index) as usize;
        let following = idx < path.len() && get!(destination).to_string() != "idle";
        let trying = !waiting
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
        if waiting {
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
            let dest = get!(destination).to_string();
            let target = get!(target_id);
            if dest == "bag" {
                let clock = get!(clock);
                this.bind_mut().retry.set(target, clock + 6.);
                cleanup.call("clear_claim", &[role(), own.clone(), target.to_variant()]);
            }
            if !retreat.is_empty() {
                Self::set_route(&mut this, retreat, "stair_exit", target);
            } else {
                if dest == "parking" {
                    put!(park_retry, get!(clock) + 1.1);
                }
                if dest != "bag"
                    && !get!(cargo).is_empty()
                    && !b(nav.call("in_stair_lane", &[this.get_global_position().to_variant()]))
                {
                    Self::return_cargo(this.clone());
                }
                Self::idle(&mut this, 0.7);
                put!(blocked_time, 0.);
            }
        }
        Self::animate(this, delta, moving);
    }
}
