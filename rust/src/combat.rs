//! Native fictional combat helper. Existing virtual damage accounting and
//! cosmetic pulse effects only; shared cleanup and navigation are unchanged.
use crate::rat_body::RKRat;
use godot::classes::{
    CapsuleShape3D, CharacterBody3D, CollisionShape3D, ICharacterBody3D, Node, Node3D, Object,
    PhysicsRayQueryParameters3D, ResourceLoader, Script, VisualInstance3D,
};
use godot::prelude::*;
fn n(v: Variant) -> f64 {
    v.try_to::<f64>()
        .or_else(|_| v.try_to::<i64>().map(|n| n as f64))
        .unwrap_or(0.)
}
fn i(v: Variant) -> i64 {
    v.try_to::<i64>().unwrap_or_else(|_| n(v) as i64)
}
fn b(v: Variant) -> bool {
    v.try_to::<bool>().unwrap_or(false)
}
fn role() -> Variant {
    "combat".to_variant()
}
fn route(v: Variant) -> PackedVector3Array {
    v.try_to::<PackedVector3Array>().unwrap_or_default()
}
fn script(path: &str) -> Gd<Script> {
    ResourceLoader::singleton()
        .load(path)
        .expect("RK script")
        .cast()
}
fn id(r: &Gd<RKRat>) -> i64 {
    r.instance_id().to_i64()
}
fn target(v: Variant) -> Option<Gd<RKRat>> {
    v.try_to::<Gd<RKRat>>()
        .ok()
        .filter(|v| v.is_instance_valid())
}
fn child(g: &Gd<Node>, key: &str) -> Option<Gd<Node3D>> {
    g.get(key)
        .try_to::<Gd<Node3D>>()
        .ok()
        .filter(|v| v.is_instance_valid())
}
fn lerp_angle(a: f32, b: f32, t: f32) -> f32 {
    a + ((b - a + std::f32::consts::PI).rem_euclid(std::f32::consts::TAU) - std::f32::consts::PI)
        * t
}
fn set_layer(root: &Gd<Node3D>, layer: i64) {
    for node in root
        .find_children_ex("*")
        .type_("VisualInstance3D")
        .recursive(true)
        .owned(false)
        .done()
        .iter_shared()
    {
        if let Ok(mut n) = node.try_cast::<VisualInstance3D>() {
            n.set_layer_mask(layer as u32);
        }
    }
}
#[derive(GodotClass)]
#[class(base=CharacterBody3D,init)]
pub struct RKCombatAssistant {
    base: Base<CharacterBody3D>,
    #[var]
    game: Option<Gd<Node>>,
    #[var]
    stage: Option<Gd<Node3D>>,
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
    target: Option<Gd<RKRat>>,
    #[var]
    path: PackedVector3Array,
    #[var]
    waypoint: i64,
    #[var]
    think_clock: f64,
    #[var]
    attack_clock: f64,
    #[var]
    plan_clock: f64,
    #[var]
    blocked: f64,
    #[var]
    phase: f64,
    #[var]
    swing: f64,
    #[var]
    kills: i64,
    #[var]
    attacks: i64,
    #[var]
    stopped: bool,
    #[var]
    art: Option<Gd<Node3D>>,
    #[var]
    tool: Option<Gd<Node3D>>,
    #[var]
    wheels: Array<Gd<Node3D>>,
    #[var]
    chassis: Option<Gd<Node3D>>,
    #[var]
    turret: Option<Gd<Node3D>>,
    #[var]
    muzzle: Option<Gd<Node3D>>,
    #[var]
    #[init(val=Color::from_rgb(0.30,0.92,0.85))]
    pulse_color: Color,
    #[var]
    pulse_count: i64,
    #[var]
    #[init(val = 1)]
    floor_layer: i64,
    #[var]
    retry: VarDictionary,
    #[var]
    #[init(val=-1.0)]
    idle_start: f64,
    #[var]
    park_retry: f64,
    #[var]
    parking: bool,
    #[var]
    parked: bool,
    #[var]
    parked_count: i64,
    #[var]
    clearing_lane: bool,
    #[var]
    rotate_home: bool,
    #[var]
    rotation_kills: i64,
}
impl RKCombatAssistant {
    fn ctx(this: &Gd<Self>) -> Option<(Gd<Node>, Gd<Node3D>, Gd<Object>, Gd<Node3D>)> {
        let (game, stage, nav) = {
            let s = this.bind();
            (s.game.clone()?, s.stage.clone()?, s.navigation.clone()?)
        };
        if !game.is_instance_valid() {
            return None;
        }
        let cleanup = child(&game, "cleanup")?;
        Some((game, stage, nav, cleanup))
    }
    fn valid(this: &Gd<Self>, rat: Option<&Gd<RKRat>>) -> bool {
        let Some(rat) = rat.filter(|r| r.is_instance_valid()) else {
            return false;
        };
        if b(rat.get("dead")) {
            return false;
        }
        let game = {
            let s = this.bind();
            s.game.clone()
        };
        let Some(world) = game.as_ref().and_then(|g| child(g, "world")) else {
            return false;
        };
        rat.get_parent()
            .is_some_and(|p| p.instance_id() == world.instance_id())
    }
    fn aim(r: &Gd<RKRat>) -> Vector3 {
        r.get_global_position()
            + Vector3::UP
                * (0.23 * n(r.get("data").to::<VarDictionary>().get_or_nil("size"))) as f32
    }
    fn local_range(this: &Gd<Self>, rat: Option<&Gd<RKRat>>) -> bool {
        let Some(rat) = rat else {
            return false;
        };
        Self::valid(this, Some(rat))
            && f64::from(
                this.get_global_position()
                    .distance_to(rat.get_global_position()),
            ) <= n(this.bind().spec.get_or_nil("range"))
            && Self::line_clear(this.clone(), rat.clone())
    }
    fn choices(this: &Gd<Self>) -> Vec<(f32, Gd<RKRat>)> {
        let p = this.get_global_position();
        let mut list = Vec::new();
        for obj in this.get_tree().get_nodes_in_group("rats").iter_shared() {
            if let Ok(r) = obj.try_cast::<RKRat>() {
                if Self::valid(this, Some(&r)) {
                    list.push((p.distance_squared_to(r.get_global_position()), r));
                }
            }
        }
        list.sort_by(|a, b| a.0.total_cmp(&b.0));
        list
    }
    fn clear_target(this: &mut Gd<Self>) {
        let mut s = this.bind_mut();
        s.target = None;
        s.path.clear();
        s.waypoint = 0;
    }
}
#[godot_api]
impl RKCombatAssistant {
    #[func(gd_self)]
    fn setup(
        mut this: Gd<Self>,
        owner: Gd<Node>,
        level: i64,
        #[opt(default = 0)] position_slot: i64,
    ) {
        let tier = level.clamp(1, 3);
        let slot = position_slot.clamp(0, 2);
        let spec = script("res://scripts/rules.gd")
            .get_script_constant_map()
            .get_or_nil("COMBAT_ASSISTANTS")
            .to::<godot::builtin::AnyArray>()
            .at(tier as usize)
            .to::<VarDictionary>();
        let stage = child(&owner, "stage").expect("RK house");
        let mut vehicle = child(&owner, "vehicle").expect("RK vehicle");
        let mut cleanup = child(&owner, "cleanup").expect("RK cleanup");
        let mut nav = cleanup.call("shared_navigation", &[]).to::<Gd<Object>>();
        {
            let mut s = this.bind_mut();
            s.game = Some(owner);
            s.stage = Some(stage);
            s.tier = tier;
            s.slot = slot;
            s.spec = spec;
            s.navigation = Some(nav.clone());
        }
        this.set_name(&GString::from(&if slot == 0 {
            "CombatAssistant".into()
        } else {
            format!("CombatAssistant{}", slot + 1)
        }));
        this.set_collision_layer(2);
        this.set_collision_mask(1);
        this.set_floor_snap_length(0.32);
        this.set_floor_max_angle(55_f32.to_radians());
        let mut capsule = CapsuleShape3D::new_gd();
        capsule.set_radius(0.22);
        capsule.set_height(1.43);
        let mut shape = CollisionShape3D::new_alloc();
        shape.set_shape(&capsule);
        shape.set_position(Vector3::UP * 0.74);
        this.add_child(&shape);
        let spawn = vehicle
            .call("helper_spawn_position", &[role(), slot.to_variant()])
            .to::<Vector3>();
        this.set_global_position(spawn);
        nav.call("configure_parking", &[vehicle.to_variant()]);
        nav.call(
            "register_worker",
            &[this.to_variant(), slot.to_variant(), role()],
        );
        Self::make_model(this);
    }
    #[func(gd_self)]
    fn make_model(mut this: Gd<Self>) {
        let mut art = Node3D::new_alloc();
        art.set_name("FighterArt");
        this.add_child(&art);
        let tier = this.bind().tier;
        let model = script("res://scripts/robot_art.gd")
            .call("combat", &[art.to_variant(), tier.to_variant()])
            .to::<VarDictionary>();
        let mut s = this.bind_mut();
        s.art = Some(art);
        s.wheels = model.get_or_nil("wheels").to::<Array<Gd<Node3D>>>();
        s.chassis = model.get_or_nil("chassis").try_to::<Gd<Node3D>>().ok();
        s.turret = model.get_or_nil("turret").try_to::<Gd<Node3D>>().ok();
        s.tool = model.get_or_nil("emitter").try_to::<Gd<Node3D>>().ok();
        s.muzzle = model.get_or_nil("muzzle").try_to::<Gd<Node3D>>().ok();
        s.pulse_color = model.get_or_nil("color").to::<Color>();
    }
    #[func]
    fn cancel_parking(&mut self) {
        if self.parking || self.parked {
            self.parking = false;
            self.parked = false;
            self.path.clear();
            self.waypoint = 0;
            self.plan_clock = 0.;
        }
        self.idle_start = -1.;
    }
    #[func(gd_self)]
    fn idle_parking(mut this: Gd<Self>) {
        {
            let mut s = this.bind_mut();
            if s.parking || s.parked {
                return;
            }
            if s.idle_start < 0. {
                s.idle_start = s.phase;
            }
            if s.phase - s.idle_start < 1.4 || s.phase < s.park_retry {
                return;
            }
        }
        let Some((game, _, mut nav, _)) = Self::ctx(&this) else {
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
                game.get("vehicle"),
                role(),
                slot.to_variant(),
            ],
        ));
        let mut s = this.bind_mut();
        if next.is_empty() {
            s.park_retry = s.phase + 1.1;
            return;
        }
        s.path = next;
        s.waypoint = 0;
        s.parking = true;
        s.parked = false;
        s.blocked = 0.;
    }
    #[func]
    fn finish_parking(&mut self) {
        if self.parking && self.waypoint >= self.path.len() as i64 {
            self.parking = false;
            self.parked = true;
            self.path.clear();
            self.waypoint = 0;
            self.parked_count += 1;
            self.rotate_home = false;
        }
    }
    #[func(gd_self)]
    fn point_emitter(this: Gd<Self>, point: Vector3) {
        let (Some(art), Some(mut turret), Some(mut tool)) = ({
            let s = this.bind();
            (s.art.clone(), s.turret.clone(), s.tool.clone())
        }) else {
            return;
        };
        let local = art.to_local(point);
        let mut r = turret.get_rotation();
        r.y = (-local.x).atan2(-local.z);
        turret.set_rotation(r);
        let aim = turret.to_local(point);
        let horizontal = Vector2::new(aim.x, aim.z).length();
        let mut r = tool.get_rotation();
        r.x = aim.y.atan2(horizontal).clamp(-0.30, 0.30);
        tool.set_rotation(r);
    }
    #[func(gd_self)]
    fn show_arcade_pulse(mut this: Gd<Self>, point: Vector3) {
        Self::point_emitter(this.clone(), point);
        let (game, muzzle, color, layer) = {
            let s = this.bind();
            (
                s.game.clone(),
                s.muzzle.clone(),
                s.pulse_color,
                s.floor_layer,
            )
        };
        let (Some(game), Some(muzzle)) = (game, muzzle) else {
            return;
        };
        let Some(mut world) = child(&game, "world") else {
            return;
        };
        let mut pulse = Node3D::new_alloc();
        pulse.set_name("RKCombatPulse");
        pulse.set_meta("rk_virtual_only", &true.to_variant());
        world.add_child(&pulse);
        pulse.set_global_position(muzzle.get_global_position());
        let mut vis = script("res://scripts/visuals.gd");
        vis.call(
            "shape",
            &[
                pulse.to_variant(),
                "sphere".to_variant(),
                Vector3::ZERO.to_variant(),
                (Vector3::ONE * 0.14).to_variant(),
                color.to_variant(),
                Vector3::ZERO.to_variant(),
                2.0_f64.to_variant(),
            ],
        );
        vis.call(
            "shape",
            &[
                pulse.to_variant(),
                "sphere".to_variant(),
                Vector3::ZERO.to_variant(),
                (Vector3::ONE * 0.085).to_variant(),
                Color::WHITE.to_variant(),
                Vector3::ZERO.to_variant(),
                2.6_f64.to_variant(),
            ],
        );
        set_layer(&pulse, layer);
        this.bind_mut().pulse_count += 1;
        if let Some(mut tween) = pulse.create_tween() {
            tween.tween_property(&pulse, "global_position", &point.to_variant(), 0.13);
            tween.tween_property(&pulse, "scale", &(Vector3::ONE * 0.15).to_variant(), 0.07);
            tween.tween_callback(&pulse.callable("queue_free"));
        }
    }
    #[func(gd_self)]
    fn cease(mut this: Gd<Self>) {
        {
            let mut s = this.bind_mut();
            s.stopped = true;
            s.target = None;
            if !s.parking && !s.parked {
                s.path.clear();
                s.waypoint = 0;
            }
        }
        this.set_velocity(Vector3::ZERO);
        if let Some((_, _, _, mut cleanup)) = Self::ctx(&this) {
            cleanup.call("clear_claim", &[role(), this.to_variant()]);
        }
    }
    #[func(gd_self)]
    fn valid_target(this: Gd<Self>, rat: Variant) -> bool {
        let rat = target(rat);
        Self::valid(&this, rat.as_ref())
    }
    #[func]
    fn aim_point(&self, rat: Gd<RKRat>) -> Vector3 {
        Self::aim(&rat)
    }
    #[func(gd_self)]
    fn line_clear(this: Gd<Self>, rat: Gd<RKRat>) -> bool {
        if !Self::valid(&this, Some(&rat))
            || (rat.get_global_position().y - this.get_global_position().y).abs() > 1.5
        {
            return false;
        }
        let eye = this.get_global_position()
            + Vector3::UP * if this.bind().tier == 3 { 0.68 } else { 0.94 };
        let mut exclude = Array::<Rid>::new();
        exclude.push(this.get_rid());
        let Some(query) = PhysicsRayQueryParameters3D::create_ex(eye, Self::aim(&rat))
            .collision_mask(1)
            .exclude(&exclude)
            .done()
        else {
            return false;
        };
        this.get_world_3d()
            .and_then(|w| w.get_direct_space_state())
            .is_some_and(|mut s| s.intersect_ray(&query).is_empty())
    }
    #[func(gd_self)]
    fn in_range(this: Gd<Self>, rat: Variant) -> bool {
        let r = target(rat);
        Self::local_range(&this, r.as_ref())
    }
    #[func(gd_self)]
    fn face(mut this: Gd<Self>, point: Vector3, delta: f64) {
        let mut flat = point - this.get_global_position();
        flat.y = 0.;
        if flat.length_squared() > 0.002 {
            let mut r = this.get_rotation();
            r.y = lerp_angle(r.y, (-flat.x).atan2(-flat.z), (delta * 15.).min(1.) as f32);
            this.set_rotation(r);
        }
    }
    #[func(gd_self)]
    fn attack(mut this: Gd<Self>, mut rat: Gd<RKRat>) -> bool {
        let Some((game, _, mut nav, mut cleanup)) = Self::ctx(&this) else {
            return false;
        };
        let (stopped, clock, spec) = {
            let s = this.bind();
            (s.stopped, s.attack_clock, s.spec.clone())
        };
        if stopped
            || game.get("state").to::<GString>().to_string() != "playing"
            || b(game.get("cleanup_mode"))
            || clock > 0.
            || !Self::local_range(&this, Some(&rat))
        {
            return false;
        }
        {
            let mut s = this.bind_mut();
            s.attack_clock = n(spec.get_or_nil("interval"));
            s.swing = 0.27;
            s.attacks += 1;
        }
        let point = Self::aim(&rat);
        rat.call(
            "hit",
            &[
                i(spec.get_or_nil("damage")).to_variant(),
                spec.get_or_nil("source"),
                point.to_variant(),
                (point - this.get_global_position())
                    .normalized()
                    .to_variant(),
            ],
        );
        if b(rat.get("dead")) {
            this.bind_mut().kills += 1;
            cleanup.call(
                "clear_claim",
                &[role(), this.to_variant(), id(&rat).to_variant()],
            );
            let count = {
                let s = this.bind();
                s.kills - s.rotation_kills
            };
            if b(nav.get("multi_workers"))
                && nav
                    .call("indoor_owner", &[role()])
                    .try_to::<Gd<Object>>()
                    .is_ok_and(|o| o.instance_id() == this.instance_id())
                && count >= 3
            {
                let mut s = this.bind_mut();
                s.rotation_kills = s.kills;
                s.rotate_home = true;
                s.idle_start = s.phase - 2.;
                s.target = None;
                s.path.clear();
                s.waypoint = 0;
                s.think_clock = 0.;
            }
        } else if let Ok(mut esc) = rat.get("escape").try_to::<Gd<Object>>() {
            esc.call(
                "remember",
                &[
                    this.get_global_position().to_variant(),
                    3.5_f64.to_variant(),
                    0.85_f64.to_variant(),
                ],
            );
        }
        Self::show_arcade_pulse(this, point);
        true
    }
    #[func(gd_self)]
    fn candidates(this: Gd<Self>) -> Array<VarDictionary> {
        let mut out = Array::new();
        for (dist, rat) in Self::choices(&this) {
            let mut d = VarDictionary::new();
            d.set("rat", &rat);
            d.set("distance", dist);
            out.push(&d);
        }
        out
    }
    #[func(gd_self)]
    fn choose_target(mut this: Gd<Self>) {
        if this.bind().rotate_home {
            Self::idle_parking(this);
            return;
        }
        let Some((game, _, mut nav, mut cleanup)) = Self::ctx(&this) else {
            return;
        };
        let own = this.to_variant();
        let pos = this.get_global_position();
        let mut choices = Self::choices(&this);
        if b(nav.get("multi_workers")) {
            choices.retain(|(_, r)| {
                b(nav.call(
                    "dispatch_available",
                    &[own.clone(), role(), r.get_global_position().to_variant()],
                )) && b(nav.call(
                    "basement_available",
                    &[own.clone(), r.get_global_position().to_variant()],
                ))
            });
        }
        if choices.is_empty() {
            cleanup.call("clear_claim", &[role(), own]);
            let mut s = this.bind_mut();
            s.target = None;
            if !s.parking && !s.parked {
                if s.idle_start < 0. {
                    s.path.clear();
                    s.waypoint = 0;
                }
                drop(s);
                Self::idle_parking(this);
            }
            return;
        }
        this.bind_mut().cancel_parking();
        let range = n(this.bind().spec.get_or_nil("range"));
        for (dist, rat) in &choices {
            if f64::from(*dist) > range * range {
                break;
            }
            if Self::local_range(&this, Some(rat))
                && b(cleanup.call("claim_work", &[role(), id(rat).to_variant(), own.clone()]))
                && b(nav.call(
                    "reserve_dispatch",
                    &[own.clone(), role(), rat.get_global_position().to_variant()],
                ))
            {
                let mut s = this.bind_mut();
                s.target = Some(rat.clone());
                s.path.clear();
                s.waypoint = 0;
                return;
            }
        }
        let (target, waypoint, plen, clock) = {
            let s = this.bind();
            (s.target.clone(), s.waypoint, s.path.len(), s.plan_clock)
        };
        if Self::valid(&this, target.as_ref()) && (waypoint as usize) < plen && clock > 0. {
            return;
        }
        if !b(nav.get("prepared")) {
            nav.call("prepare_step", &[]);
            return;
        }
        if clock > 0. {
            return;
        }
        this.bind_mut().plan_clock = 0.65;
        let (retry, phase) = {
            let s = this.bind();
            (s.retry.clone(), s.phase)
        };
        for (_, rat) in choices.into_iter().take(8) {
            let id = id(&rat);
            let p = rat.get_global_position();
            if n(retry.get_or_nil(id)) > phase
                || !b(cleanup.call(
                    "claim_zone_available",
                    &[role(), id.to_variant(), own.clone()],
                ))
                || !b(nav.call("basement_available", &[own.clone(), p.to_variant()]))
            {
                continue;
            }
            let next = route(nav.call("route", &[pos.to_variant(), p.to_variant()]));
            if !next.is_empty()
                && b(cleanup.call("claim_work", &[role(), id.to_variant(), own.clone()]))
                && b(nav.call("reserve_basement", &[own.clone(), p.to_variant()]))
                && b(nav.call("reserve_dispatch", &[own.clone(), role(), p.to_variant()]))
            {
                let mut s = this.bind_mut();
                s.target = Some(rat);
                s.path = next;
                s.waypoint = 0;
                s.blocked = 0.;
                return;
            }
            this.bind_mut().retry.set(id, phase + 3.5);
        }
        cleanup.call("clear_claim", &[role(), own.clone()]);
        Self::clear_target(&mut this);
        if b(nav.get("multi_workers"))
            && nav
                .call("expedition_owner", &[])
                .try_to::<Gd<Object>>()
                .is_ok_and(|o| o.instance_id() == this.instance_id())
            && pos.y < -1.6
        {
            let next = route(nav.call("retreat_upstairs", &[own]));
            let nonempty = !next.is_empty();
            this.bind_mut().path = next;
            if nonempty {
                return;
            }
        }
        if let Some(player) = child(&game, "player") {
            if pos.distance_to(player.get_global_position()) > 3. {
                let next = route(nav.call(
                    "route",
                    &[pos.to_variant(), player.get_global_position().to_variant()],
                ));
                let mut s = this.bind_mut();
                s.path = next;
                s.waypoint = 0;
            }
        }
    }
    #[func(gd_self)]
    fn door_wait(this: Gd<Self>, next: Vector3) -> bool {
        let p = this.get_global_position();
        if p.y < -0.45 {
            return false;
        }
        let Some(stage) = this.bind().stage.clone() else {
            return false;
        };
        for (_, value) in stage.get("doors").to::<VarDictionary>().iter_shared() {
            if let Ok(mut door) = value.try_to::<Gd<Node3D>>() {
                let center = door.get_global_position()
                    + Basis::from_axis_angle(Vector3::UP, n(door.get("closed_y")) as f32)
                        * Vector3::new((n(door.get("leaf_width")) * 0.5) as f32, 0., 0.);
                if p.distance_to(center) < 2.4 && next.distance_to(center) < 2.4 {
                    door.set("target_open", &true.to_variant());
                    if (n(door.get("angle")) - n(door.get("swing"))).abs() > 0.09 {
                        return true;
                    }
                }
            }
        }
        false
    }
    #[func(gd_self)]
    fn update_art(mut this: Gd<Self>, delta: f64, moving: bool) {
        let (speed, wheels, chassis, phase, target, turret, tool, art, mut nav, floor) = {
            let s = this.bind();
            (
                n(s.spec.get_or_nil("speed")),
                s.wheels.clone(),
                s.chassis.clone(),
                s.phase,
                s.target.clone(),
                s.turret.clone(),
                s.tool.clone(),
                s.art.clone(),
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
                ((phase * 18.).sin() * 0.003) as f32
            } else {
                0.
            };
            chassis.set_position(p);
        }
        if Self::valid(&this, target.as_ref()) {
            Self::point_emitter(this.clone(), Self::aim(&target.unwrap()));
        } else {
            if let Some(mut turret) = turret {
                let mut r = turret.get_rotation();
                r.y = lerp_angle(r.y, 0., (delta * 8.).min(1.) as f32);
                turret.set_rotation(r);
            }
            if let Some(mut tool) = tool {
                let mut r = tool.get_rotation();
                r.x += (0. - r.x) * (delta * 8.).min(1.) as f32;
                tool.set_rotation(r);
            }
        }
        if let (Some(art), Some(nav)) = (art, nav.as_mut()) {
            nav.call(
                "align_robot_art",
                &[this.to_variant(), art.to_variant(), delta.to_variant()],
            );
            let new = i(nav.call("visual_layer", &[this.get_global_position().to_variant()]));
            if new != floor {
                this.bind_mut().floor_layer = new;
                set_layer(&art, new);
            }
        }
    }
}
#[godot_api]
impl ICharacterBody3D for RKCombatAssistant {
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
        let game = get!(game);
        if game.as_ref().is_none_or(|g| {
            !g.is_instance_valid() || g.get("state").to::<GString>().to_string() != "playing"
        }) {
            if let Some(mut nav) = get!(navigation) {
                nav.call("release_stair", &[own.clone()]);
                nav.call("release_basement", &[own.clone()]);
                nav.call("release_dispatch", &[own.clone(), role()]);
            }
            this.set_velocity(Vector3::ZERO);
            return;
        }
        let Some((game, _, mut nav, mut cleanup)) = Self::ctx(&this) else {
            return;
        };
        nav.call(
            "maintain_basement",
            &[
                own.clone(),
                get!(path).to_variant(),
                get!(waypoint).to_variant(),
            ],
        );
        nav.call(
            "maintain_dispatch",
            &[
                own.clone(),
                role(),
                get!(path).to_variant(),
                get!(waypoint).to_variant(),
            ],
        );
        let target = get!(target);
        if target.as_ref().is_none_or(|r| !r.is_instance_valid()) {
            cleanup.call("clear_claim", &[role(), own.clone()]);
            put!(target, None);
        } else if !b(cleanup.call(
            "claim_available",
            &[
                role(),
                id(target.as_ref().unwrap()).to_variant(),
                own.clone(),
            ],
        )) {
            Self::clear_target(&mut this);
            put!(think_clock, 0.);
            put!(plan_clock, 0.);
        }
        if get!(stopped) || b(game.get("cleanup_mode")) {
            put!(phase, get!(phase) + delta);
            this.bind_mut().finish_parking();
            if get!(waypoint) as usize >= get!(path).len() && !get!(parked) {
                Self::idle_parking(this.clone());
                if !get!(parking) {
                    put!(path, route(nav.call("idle_stair_exit", &[own.clone()])));
                    put!(waypoint, 0);
                }
            }
            let waiting = b(nav.call(
                "stair_wait",
                &[
                    own.clone(),
                    get!(path).to_variant(),
                    get!(waypoint).to_variant(),
                ],
            ));
            let y = if this.is_on_floor() { -0.1 } else { -3. };
            this.set_velocity(Vector3::new(0., y, 0.));
            let path = get!(path);
            let idx = get!(waypoint) as usize;
            if !waiting && idx < path.len() {
                let next = path.as_slice()[idx];
                let offset = next - this.get_global_position();
                let flat = Vector3::new(offset.x, 0., offset.z);
                if flat.length() < 0.12 && offset.y.abs() < 0.55 {
                    put!(waypoint, get!(waypoint) + 1);
                } else if !Self::door_wait(this.clone(), next) {
                    let step = flat.normalized()
                        * n(get!(spec).get_or_nil("speed"))
                            .min(f64::from(flat.length()) / delta.max(0.001))
                            as f32;
                    let mut v = this.get_velocity();
                    v.x = step.x;
                    v.z = step.z;
                    this.set_velocity(v);
                    nav.call(
                        "face_step",
                        &[own.clone(), next.to_variant(), delta.to_variant()],
                    );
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
            this.move_and_slide();
            let moved = this.get_global_position().distance_to(before);
            let after_v = this.get_velocity();
            if get!(parking)
                && !waiting
                && Vector2::new(after_v.x, after_v.z).length() > 0.05
                && moved < 0.001
            {
                put!(blocked, get!(blocked) + delta);
            } else {
                put!(blocked, (get!(blocked) - delta * 2.).max(0.));
            }
            if get!(blocked) > 1.6 {
                let mut s = this.bind_mut();
                s.parking = false;
                s.path.clear();
                s.waypoint = 0;
                s.blocked = 0.;
                s.park_retry = s.phase + 1.1;
            }
            this.bind_mut().finish_parking();
            Self::update_art(this, delta, moved > 0.003);
            return;
        }
        {
            let mut s = this.bind_mut();
            s.phase += delta;
            s.think_clock -= delta;
            s.attack_clock = (s.attack_clock - delta).max(0.);
            s.plan_clock = (s.plan_clock - delta).max(0.);
            s.swing = (s.swing - delta).max(0.);
        }
        if get!(clearing_lane)
            && !b(nav.call("_service_zone", &[this.get_global_position().to_variant()]))
        {
            put!(clearing_lane, false);
            put!(think_clock, 0.);
        }
        if get!(think_clock) <= 0. && !get!(clearing_lane) {
            put!(
                think_clock,
                if b(nav.get("prepared")) { 0.16 } else { 0.04 }
            );
            Self::choose_target(this.clone());
        }
        let y = if this.is_on_floor() { -0.1 } else { -3. };
        this.set_velocity(Vector3::new(0., y, 0.));
        this.bind_mut().finish_parking();
        if get!(waypoint) as usize >= get!(path).len()
            && !Self::valid(&this, get!(target).as_ref())
            && !get!(parked)
        {
            put!(path, route(nav.call("idle_stair_exit", &[own.clone()])));
            put!(waypoint, 0);
        }
        let waiting = b(nav.call(
            "stair_wait",
            &[
                own.clone(),
                get!(path).to_variant(),
                get!(waypoint).to_variant(),
            ],
        ));
        let mut reachable = Self::local_range(&this, get!(target).as_ref());
        if b(nav.get("multi_workers"))
            && reachable
            && b(nav.call("_service_zone", &[this.get_global_position().to_variant()]))
        {
            if !get!(clearing_lane) && !waiting {
                let exit = route(nav.call("idle_stair_exit", &[own.clone()]));
                if !exit.is_empty() {
                    put!(path, exit);
                    put!(waypoint, 0);
                    put!(clearing_lane, true);
                }
            }
            reachable = false;
        }
        if get!(clearing_lane) {
            reachable = false;
        }
        let path = get!(path);
        let idx = get!(waypoint) as usize;
        if reachable {
            if let Some(target) = get!(target) {
                Self::face(this.clone(), target.get_global_position(), delta);
                Self::attack(this.clone(), target);
            }
        } else if idx < path.len() && !waiting {
            let next = path.as_slice()[idx];
            let offset = next - this.get_global_position();
            let flat = Vector3::new(offset.x, 0., offset.z);
            if flat.length() < 0.12 && offset.y.abs() < 0.55 {
                put!(waypoint, get!(waypoint) + 1);
                put!(blocked, 0.);
            } else if !Self::door_wait(this.clone(), next) {
                let step = flat.normalized()
                    * n(get!(spec).get_or_nil("speed"))
                        .min(f64::from(flat.length()) / delta.max(0.001))
                        as f32;
                let mut v = this.get_velocity();
                v.x = step.x;
                v.z = step.z;
                this.set_velocity(v);
                nav.call(
                    "face_step",
                    &[own.clone(), next.to_variant(), delta.to_variant()],
                );
            }
        }
        let velocity = nav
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
        this.set_velocity(velocity);
        let before = this.get_global_position();
        let path = get!(path);
        let idx = get!(waypoint) as usize;
        let following = idx < path.len() && !reachable;
        let trying = !waiting
            && (Vector2::new(velocity.x, velocity.z).length() > 0.05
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
            put!(blocked, 0.);
        } else if trying
            && (!moving
                || (following && progress - after.distance_to(path.as_slice()[idx]) < 0.002))
        {
            put!(blocked, get!(blocked) + delta);
        } else if moving {
            put!(blocked, (get!(blocked) - delta * 2.).max(0.));
        }
        if get!(blocked) > 1.6 {
            let failed = path.as_slice().get(idx).copied().unwrap_or(Vector3::INF);
            let retreat = route(nav.call("retreat_stair", &[own.clone(), failed.to_variant()]));
            if let Some(t) = get!(target).filter(|r| Self::valid(&this, Some(r))) {
                let phase = get!(phase);
                this.bind_mut().retry.set(id(&t), phase + 3.);
            }
            cleanup.call("clear_claim", &[role(), own]);
            let mut s = this.bind_mut();
            s.target = None;
            s.clearing_lane = false;
            if s.parking {
                s.parking = false;
                s.park_retry = s.phase + 1.1;
            }
            let nonempty = !retreat.is_empty();
            s.path = retreat;
            s.waypoint = 0;
            s.blocked = 0.;
            s.plan_clock = 0.;
            if nonempty {
                s.think_clock = 1.2;
            }
        }
        Self::update_art(this, delta, moving);
    }
}
