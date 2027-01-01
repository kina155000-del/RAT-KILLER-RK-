//! Native rodent body, movement, animation, hit/retention lifecycle and
//! virtual status effects. The four behavior controllers are native Rust too.
use crate::rat_escape::RKRustRatEscape;
use crate::rat_explore::RKRustRatExplore;
use crate::rat_stairs::RKRustRatStairs;
use crate::rat_vertical::RKRustRatVertical;
use godot::classes::base_material_3d::ShadingMode;
use godot::classes::character_body_3d::MotionMode;
use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use godot::classes::{
    BoxShape3D, CharacterBody3D, CollisionShape3D, Engine, ICharacterBody3D, MeshInstance3D, Node,
    Node3D, Object, PrismMesh, RandomNumberGenerator, ResourceLoader, Script, StandardMaterial3D,
    VisualInstance3D,
};
use godot::prelude::*;
use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering};
static LOD_FRAME: AtomicU64 = AtomicU64::new(u64::MAX);
static LOD_SWAPS: AtomicUsize = AtomicUsize::new(0);

fn number(v: Variant) -> f64 {
    v.try_to::<f64>()
        .or_else(|_| v.try_to::<i64>().map(|n| n as f64))
        .unwrap_or(0.0)
}
fn whole(v: Variant) -> i64 {
    v.try_to::<i64>().unwrap_or_else(|_| number(v) as i64)
}
fn flag(v: Variant) -> bool {
    v.try_to::<bool>().unwrap_or(false)
}
fn valid<T: GodotClass>(o: &Option<Gd<T>>) -> bool {
    o.as_ref().is_some_and(|v| v.is_instance_valid())
}
fn script(path: &str) -> Gd<Script> {
    ResourceLoader::singleton()
        .load(path)
        .expect("required RK script")
        .cast()
}
fn constants(world: &str) -> VarDictionary {
    script(world).get_script_constant_map()
}
fn object(v: Variant) -> Option<Gd<Object>> {
    v.try_to::<Gd<Object>>()
        .ok()
        .filter(|o| o.is_instance_valid())
}
fn call_bool(o: &mut Gd<Object>, method: &str, args: &[Variant]) -> bool {
    flag(o.call(method, args))
}
fn prop_obj(o: &Gd<Object>, key: &str) -> Option<Gd<Object>> {
    object(o.get(key))
}
fn approach(value: f32, target: f32, delta: f32) -> f32 {
    value + (target - value).clamp(-delta, delta)
}

#[derive(GodotClass)]
#[class(base=CharacterBody3D,init)]
pub struct RKRat {
    base: Base<CharacterBody3D>,
    #[var]
    #[init(val=GString::from("common"))]
    species: GString,
    #[var]
    #[init(val = 1)]
    hp: i64,
    #[var]
    data: VarDictionary,
    #[var]
    house: Option<Gd<Node3D>>,
    #[var]
    player: Option<Gd<Node3D>>,
    #[var]
    #[init(val = 1.0)]
    speed_factor: f64,
    #[var]
    model: Option<Gd<Node3D>>,
    #[var]
    legs: Array<Gd<Node3D>>,
    #[var]
    tail_base: Option<Gd<Node3D>>,
    #[var]
    tail_tip: Option<Gd<Node3D>>,
    #[var]
    head: Option<Gd<Node3D>>,
    #[var]
    #[init(val=Vector3::FORWARD)]
    direction: Vector3,
    #[var]
    recalc: f64,
    #[var]
    bite_timer: f64,
    #[var]
    held_time: f64,
    #[var]
    lure_time: f64,
    #[var]
    lure_point: Vector3,
    #[var]
    phase: f64,
    #[var]
    dead: bool,
    #[var]
    arcade_statuses: VarDictionary,
    #[var]
    status_badge: Option<Gd<MeshInstance3D>>,
    #[var]
    retained: bool,
    #[var]
    last_impact: VarDictionary,
    #[var]
    impact_fx: Option<Gd<Node>>,
    #[var]
    basement_level: bool,
    #[var]
    #[init(val = 1)]
    visual_floor_layer: i64,
    #[var]
    stairs: Option<Gd<RKRustRatStairs>>,
    #[var]
    refuge_path: Array<Vector3>,
    #[var]
    refuge_point: Vector3,
    #[var]
    refuge_id: GString,
    #[var]
    refuge_is_passage: bool,
    #[var]
    hiding: bool,
    #[var]
    hide_time: f64,
    #[var]
    hide_cooldown: f64,
    #[var]
    route_clock: f64,
    #[var]
    shortcut_clock: f64,
    #[var]
    gait_elapsed: f64,
    #[var(rename=visual_lod,get=get_lod_value,set=set_lod_value)]
    lod_level: i64,
    #[var]
    adaptive_visuals: bool,
    #[var]
    visual_figure: Option<Gd<Node3D>>,
    #[var]
    lod_clock: f64,
    #[var]
    #[init(val=RandomNumberGenerator::new_gd())]
    rng: Gd<RandomNumberGenerator>,
    #[var]
    vertical: Option<Gd<RKRustRatVertical>>,
    #[var]
    ground_probe_clock: f64,
    #[var]
    escape: Option<Gd<RKRustRatEscape>>,
    #[var]
    explore: Option<Gd<RKRustRatExplore>>,
    profile: Option<Gd<Node>>,
}

// Keep native state borrows short and release them before Godot calls that
// may re-enter the owner's properties or methods from the behavior controllers.
impl RKRat {
    fn profile_bool(this: &Gd<Self>, key: &str) -> bool {
        this.bind()
            .profile
            .as_ref()
            .is_some_and(|p| flag(p.get(key)))
    }
    fn quality(this: &Gd<Self>) -> i64 {
        this.bind()
            .profile
            .as_ref()
            .map_or(1, |p| whole(p.get("quality")))
    }
    fn size(this: &Gd<Self>) -> f64 {
        number(this.bind().data.get_or_nil("size"))
    }
    fn damage(this: &Gd<Self>) -> i64 {
        whole(this.bind().data.get_or_nil("damage"))
    }
    fn rng_range(this: &Gd<Self>, a: f64, b: f64) -> f64 {
        this.bind()
            .rng
            .clone()
            .randf_range(a as f32, b as f32)
            .into()
    }
    fn house_object(this: &Gd<Self>) -> Option<Gd<Object>> {
        this.bind()
            .house
            .clone()
            .filter(|p| p.is_instance_valid())
            .map(|p| p.upcast())
    }
    fn clear_at(this: &Gd<Self>, p: Vector3) -> bool {
        Self::house_object(this).is_some_and(|mut h| {
            call_bool(
                &mut h,
                "rat_clear_at",
                &[p.to_variant(), Self::size(this).to_variant()],
            )
        })
    }
    fn set_yaw(this: &mut Gd<Self>, angle: f32) {
        let mut rot = this.get_rotation();
        rot.y = angle;
        this.set_rotation(rot);
    }
    fn turn_model_axis(model: &mut Gd<Node3D>, axis: usize, value: f32) {
        let mut rot = model.get_rotation();
        match axis {
            0 => rot.x = value,
            1 => rot.y = value,
            _ => rot.z = value,
        };
        model.set_rotation(rot);
    }
}
#[godot_api]
impl RKRat {
    #[func]
    fn get_lod_value(&self) -> i64 {
        self.lod_level
    }
    #[func]
    fn set_lod_value(&mut self, value: i64) {
        self.lod_level = value;
    }
    #[signal]
    fn eliminated(rat: Gd<RKRat>);
    #[signal]
    fn bite(amount: i64);
    #[func(gd_self)]
    fn setup(
        mut this: Gd<Self>,
        id: GString,
        stage: Gd<Node3D>,
        target: Gd<Node3D>,
        factor: f64,
        #[opt(default = false)] adaptive: bool,
    ) {
        let dict = constants("res://scripts/rules.gd")
            .get_or_nil("SPECIES")
            .to::<VarDictionary>();
        let data = dict.get_or_nil(&id).to::<VarDictionary>();
        let pos = this.get_position();
        let profile = this
            .get_tree()
            .get_root()
            .and_then(|root| root.get_node_or_null("Profile"));
        let mut vertical = RKRustRatVertical::new_gd();
        let mut stairs = RKRustRatStairs::new_gd();
        let mut escape = RKRustRatEscape::new_gd();
        let mut explore = RKRustRatExplore::new_gd();
        {
            let mut s = this.bind_mut();
            s.species = id;
            s.hp = whole(data.get_or_nil("hp"));
            s.data = data;
            s.house = Some(stage);
            s.player = Some(target);
            s.basement_level = s.basement_level || pos.y < -1.60;
            s.visual_floor_layer = if s.basement_level { 2 } else { 1 };
            s.profile = profile;
            s.speed_factor = factor;
            s.vertical = Some(vertical.clone());
            s.stairs = Some(stairs.clone());
            s.escape = Some(escape.clone());
            s.explore = Some(explore.clone());
        }
        let owner = this.to_variant();
        vertical.call("bind_owner", &[owner.clone()]);
        stairs.call("bind_owner", &[owner.clone()]);
        this.bind().rng.clone().randomize();
        escape.call("bind_owner", &[owner.clone()]);
        let layout = constants("res://scripts/house_layout.gd");
        explore.call(
            "bind_owner",
            &[
                owner,
                layout.get_or_nil("ROOMS"),
                layout.get_or_nil("GOALS"),
                Self::profile_bool(&this, "performance_mode").to_variant(),
            ],
        );
        vertical.set("cooldown", &Self::rng_range(&this, 2.0, 4.0).to_variant());
        let probe = Self::rng_range(&this, 0.0, 0.4);
        let shortcut = Self::rng_range(&this, 0.0, 0.12);
        let phase = Self::rng_range(&this, 0.0, std::f64::consts::TAU);
        {
            let mut s = this.bind_mut();
            s.ground_probe_clock = probe;
            s.shortcut_clock = shortcut;
            s.phase = phase;
            s.direction = Vector3::new(phase.sin() as f32, 0.0, phase.cos() as f32);
        }
        this.set_collision_layer(4);
        this.set_collision_mask(1);
        this.set_motion_mode(MotionMode::FLOATING);
        let size = Self::size(&this) as f32;
        let mut col = CollisionShape3D::new_alloc();
        let mut shape = BoxShape3D::new_gd();
        shape.set_size(Vector3::new(0.55, 0.43, 0.82) * size);
        col.set_position(Vector3::UP * 0.24 * size);
        col.set_shape(&shape);
        this.add_child(&col);
        let mut model = Node3D::new_alloc();
        model.set_scale(Vector3::ONE * size);
        this.add_child(&model);
        let lod = Self::rng_range(&this, 0.04, 0.24);
        {
            let mut s = this.bind_mut();
            s.model = Some(model);
            s.adaptive_visuals = adaptive;
            s.lod_clock = lod;
        }
        let mut initial = if Self::quality(&this) == 0 { 1 } else { 0 };
        if adaptive && Self::profile_bool(&this, "performance_mode") && valid(&this.bind().player) {
            initial = Self::desired_visual_lod(this.clone(), initial);
        }
        Self::set_visual_lod(this, initial);
    }
    #[func(gd_self)]
    fn desired_visual_lod(this: Gd<Self>, previous: i64) -> i64 {
        let minimum = if Self::quality(&this) == 0 { 1 } else { 0 };
        if !this.bind().adaptive_visuals || !Self::profile_bool(&this, "performance_mode") {
            return minimum;
        }
        let player = {
            let guard = this.bind();
            let value = guard.player.clone();
            drop(guard);
            value
        };
        let Some(player) = player.filter(|p| p.is_instance_valid()) else {
            return minimum;
        };
        let offset = player.get_global_position() - this.get_global_position();
        let dist = offset.length_squared();
        let other = offset.y.abs() > 2.2;
        if dist > if previous == 2 { 81.0 } else { 121.0 } || other && dist > 36.0 {
            return 2;
        }
        if minimum == 1 {
            return 1;
        }
        if dist > if previous != 0 { 20.25 } else { 36.0 } || other {
            return 1;
        }
        0
    }
    #[func(gd_self)]
    fn set_visual_lod(mut this: Gd<Self>, level: i64) {
        let (old, mut model, species, layer) = {
            let s = this.bind();
            (
                s.visual_figure.clone(),
                s.model.clone().expect("rat model"),
                s.species.clone(),
                s.visual_floor_layer,
            )
        };
        if let Some(figure) = old.filter(|p| p.is_instance_valid()) {
            model.remove_child(&figure);
            figure.free();
        }
        let mut assets = script("res://scripts/visuals.gd");
        let figure = if level == 2 {
            assets.call("rat_distant_model", &[species.to_variant()])
        } else {
            assets.call(
                "rat_model",
                &[species.to_variant(), (level == 1).to_variant()],
            )
        }
        .to::<Gd<Node3D>>();
        model.add_child(&figure);
        let mut legs = Array::new();
        let find = |name: &str| {
            figure
                .find_child_ex(name)
                .recursive(true)
                .owned(false)
                .done()
                .and_then(|n| n.try_cast::<Node3D>().ok())
        };
        if level != 2 {
            for name in ["LegFrontL", "LegRearL", "LegFrontR", "LegRearR"] {
                if let Some(leg) = find(name) {
                    legs.push(&leg);
                }
            }
        }
        let (tail_base, tail_tip, head) = if level != 2 {
            (find("TailBase"), find("TailTip"), find("RatHead"))
        } else {
            (None, None, None)
        };
        for n in figure
            .find_children_ex("*")
            .type_("MeshInstance3D")
            .recursive(true)
            .owned(false)
            .done()
            .iter_shared()
        {
            if let Ok(mut mesh) = n.try_cast::<MeshInstance3D>() {
                mesh.set_cast_shadows_setting(ShadowCastingSetting::OFF);
                mesh.set_layer_mask(layer as u32);
            }
        }
        let mut s = this.bind_mut();
        s.lod_level = level;
        s.visual_figure = Some(figure);
        s.legs = legs;
        s.tail_base = tail_base;
        s.tail_tip = tail_tip;
        s.head = head;
    }
    #[func(gd_self)]
    fn sync_visual_floor(mut this: Gd<Self>, value: i64) {
        let (model, status) = {
            let mut s = this.bind_mut();
            if s.visual_floor_layer == value {
                return;
            }
            s.visual_floor_layer = value;
            (s.model.clone(), s.status_badge.clone())
        };
        if let Some(model) = model {
            for n in model
                .find_children_ex("*")
                .type_("VisualInstance3D")
                .recursive(true)
                .owned(false)
                .done()
                .iter_shared()
            {
                if let Ok(mut view) = n.try_cast::<VisualInstance3D>() {
                    view.set_layer_mask(value as u32);
                }
            }
        }
        if let Some(mut badge) = status.filter(|v| v.is_instance_valid()) {
            badge.set_layer_mask(value as u32);
        }
    }
    #[func(gd_self)]
    fn refresh_visual_lod(mut this: Gd<Self>, delta: f64) {
        let instance = this.instance_id().to_i64();
        let old = {
            let mut s = this.bind_mut();
            if !s.adaptive_visuals {
                return;
            }
            s.lod_clock -= delta;
            if s.lod_clock > 0.0 {
                return;
            }
            s.lod_clock = 0.18 + (instance % 11) as f64 * 0.011;
            s.lod_level
        };
        let desired = Self::desired_visual_lod(this.clone(), old);
        if desired == old {
            return;
        }
        let frame = Engine::singleton().get_physics_frames();
        if LOD_FRAME.swap(frame, Ordering::Relaxed) != frame {
            LOD_SWAPS.store(0, Ordering::Relaxed);
        }
        if LOD_SWAPS.load(Ordering::Relaxed) >= 5 {
            this.bind_mut().lod_clock = 0.035 + (this.instance_id().to_i64() % 7) as f64 * 0.01;
            return;
        }
        LOD_SWAPS.fetch_add(1, Ordering::Relaxed);
        Self::set_visual_lod(this, desired);
    }
    #[func(gd_self)]
    fn is_passage_alignment(this: Gd<Self>) -> bool {
        let (lower, path) = {
            let s = this.bind();
            (s.basement_level, s.refuge_path.clone())
        };
        if lower || path.len() < 2 {
            return false;
        }
        let Some(mut nav) = Self::house_object(&this).and_then(|h| prop_obj(&h, "rat_navigation"))
        else {
            return false;
        };
        call_bool(
            &mut nav,
            "passage_alignment",
            &[
                path.get(0).unwrap().to_variant(),
                path.get(1).unwrap().to_variant(),
            ],
        )
    }
    #[func(gd_self)]
    fn refuge_segment_clear(this: Gd<Self>, a: Vector3, b: Vector3) -> bool {
        if (a.y - b.y).abs() > 0.4 {
            return false;
        }
        let Some(house) = Self::house_object(&this) else {
            return false;
        };
        let lower = this.bind().basement_level;
        let args = [
            a.to_variant(),
            b.to_variant(),
            Self::size(&this).to_variant(),
        ];
        if lower {
            if let Some(mut basement) = prop_obj(&house, "basement") {
                return call_bool(&mut basement, "segment_clear", &args);
            }
        }
        prop_obj(&house, "rat_navigation")
            .is_some_and(|mut n| call_bool(&mut n, "segment_clear", &args))
    }
    #[func(gd_self)]
    fn leave_refuge(this: Gd<Self>, #[opt(default = 3.2)] cooldown: f64) {
        let explore = this.bind().explore.clone();
        if let Some(mut explore) = explore {
            explore.call("finish", &[]);
        }
        Self::leave_refuge_after_explore(this, cooldown);
    }
    #[func(gd_self)]
    fn leave_refuge_after_explore(mut this: Gd<Self>, cooldown: f64) {
        let escape = this.bind().escape.clone();
        if let Some(mut e) = escape {
            e.call("record_goal", &[]);
        }
        let mut s = this.bind_mut();
        s.hiding = false;
        s.hide_time = 0.0;
        s.refuge_path.clear();
        s.refuge_id = "".into();
        s.refuge_is_passage = false;
        s.hide_cooldown = cooldown;
        s.recalc = 0.0;
    }
    #[func]
    fn hold(&mut self, seconds: f64) {
        if !self.dead {
            self.held_time = self.held_time.max(seconds);
        }
    }
    #[func(gd_self)]
    fn lure(mut this: Gd<Self>, point: Vector3, seconds: f64) {
        if (point.y - this.get_global_position().y).abs() > 0.85 {
            return;
        }
        let mut s = this.bind_mut();
        s.lure_point = point;
        s.lure_time = seconds;
    }
    #[func(gd_self)]
    fn animate_gait(mut this: Gd<Self>, delta: f64, pace: f64) {
        let (explore, escape) = {
            let s = this.bind();
            (s.explore.clone(), s.escape.clone())
        };
        let pause = explore.as_ref().map_or(0.0, |e| number(e.get("pause")));
        let awake = escape.map_or(false, |mut e| flag(e.call("awake", &[])));
        let peaceful = pause > 0.0 && !awake;
        let (phase, legs, head, tail_base, tail_tip, model) = {
            let mut s = this.bind_mut();
            s.phase += if peaceful {
                delta * 3.0
            } else {
                delta * pace.max(0.2) * 7.5
            };
            (
                s.phase,
                s.legs.clone(),
                s.head.clone(),
                s.tail_base.clone(),
                s.tail_tip.clone(),
                s.model.clone(),
            )
        };
        if peaceful {
            for mut leg in legs.iter_shared() {
                let old = leg.get_rotation().x;
                Self::turn_model_axis(
                    &mut leg,
                    0,
                    old + (0.0 - old) * (delta * 14.0).min(1.0) as f32,
                );
            }
            if let Some(mut head) = head.filter(|n| n.is_instance_valid()) {
                Self::turn_model_axis(&mut head, 0, ((phase * 2.3).sin() * 0.065) as f32);
                let pause_phase = explore
                    .as_ref()
                    .map_or(0.0, |e| number(e.get("pause_phase")));
                Self::turn_model_axis(
                    &mut head,
                    1,
                    ((phase * 0.8 + pause_phase).sin() * 0.14) as f32,
                );
            }
            if let Some(mut tail) = tail_base.filter(|n| n.is_instance_valid()) {
                Self::turn_model_axis(&mut tail, 1, ((phase * 0.72).sin() * 0.12) as f32);
            }
            if let Some(mut model) = model {
                let mut p = model.get_position();
                p.y = approach(p.y, 0.0, (delta * 0.15) as f32);
                model.set_position(p);
            }
            return;
        }
        let amplitude = (pace / 2.0).min(1.0);
        if let Some(mut head) = head.filter(|n| n.is_instance_valid()) {
            let old = head.get_rotation().y;
            Self::turn_model_axis(&mut head, 1, approach(old, 0.0, (delta * 3.0) as f32));
            Self::turn_model_axis(
                &mut head,
                0,
                ((phase * 2.0).sin() * 0.035 * amplitude) as f32,
            );
        }
        for (i, mut leg) in legs.iter_shared().enumerate() {
            let offset = if i == 0 || i == 3 {
                0.0
            } else {
                std::f64::consts::PI
            };
            let old = leg.get_rotation().x;
            let target = ((phase + offset).sin() * 0.45 * amplitude) as f32;
            Self::turn_model_axis(
                &mut leg,
                0,
                old + (target - old) * (delta * 14.0).min(1.0) as f32,
            );
        }
        if let Some(mut tail) = tail_base.filter(|n| n.is_instance_valid()) {
            Self::turn_model_axis(&mut tail, 1, ((phase * 0.56).sin() * 0.20) as f32);
        }
        if let Some(mut tail) = tail_tip.filter(|n| n.is_instance_valid()) {
            Self::turn_model_axis(&mut tail, 1, ((phase * 0.56 - 0.65).sin() * 0.26) as f32);
        }
        if let Some(mut model) = model {
            let mut p = model.get_position();
            p.y = (phase.sin().abs() * 0.018 * amplitude) as f32;
            model.set_position(p);
        }
    }
    #[func(gd_self)]
    fn can_bite_player(this: Gd<Self>) -> bool {
        use godot::classes::PhysicsRayQueryParameters3D;
        let player = {
            let guard = this.bind();
            let value = guard.player.clone();
            drop(guard);
            value
        };
        let Some(player) = player.filter(|p| p.is_instance_valid()) else {
            return false;
        };
        let from = this.get_global_position();
        let to = player.get_global_position();
        if (from.y - to.y).abs() > 0.65 {
            return false;
        }
        let Some(query) = PhysicsRayQueryParameters3D::create_ex(
            from + Vector3::UP * 0.22,
            to + Vector3::UP * 0.25,
        )
        .collision_mask(1)
        .done() else {
            return false;
        };
        this.get_world_3d()
            .and_then(|w| w.get_direct_space_state())
            .is_some_and(|mut space| space.intersect_ray(&query).is_empty())
    }
    #[func(gd_self)]
    fn seek_refuge(mut this: Gd<Self>) -> bool {
        if this.bind().dead || Self::damage(&this) > 0 {
            return false;
        }
        let Some(house) = Self::house_object(&this) else {
            return false;
        };
        let Some(nav) = prop_obj(&house, "rat_navigation") else {
            return false;
        };
        let player = {
            let guard = this.bind();
            let value = guard.player.clone();
            drop(guard);
            value
        };
        let Some(player) = player else {
            return false;
        };
        let mut source = if this.bind().basement_level {
            prop_obj(&house, "basement").unwrap_or(nav)
        } else {
            nav
        };
        let chosen = source
            .call(
                "choose_refuge",
                &[
                    this.get_global_position().to_variant(),
                    player.get_global_position().to_variant(),
                    Self::size(&this).to_variant(),
                ],
            )
            .try_to::<VarDictionary>()
            .unwrap_or_default();
        if chosen.is_empty() {
            return false;
        }
        let mut s = this.bind_mut();
        s.refuge_id = chosen.get_or_nil("id").to::<GString>();
        s.refuge_point = chosen.get_or_nil("point").to::<Vector3>();
        s.refuge_is_passage = flag(chosen.get_or_nil("passage"));
        s.refuge_path.clear();
        s.refuge_path
            .extend_array(&chosen.get_or_nil("path").to::<Array<Vector3>>());
        s.hiding = false;
        !s.refuge_path.is_empty()
    }
    #[func(gd_self)]
    fn apply_arcade_status(mut this: Gd<Self>, kind: GString, total: i64) {
        if total <= 0 || !["toxic_bait", "toxic_cloud"].contains(&kind.to_string().as_str()) {
            return;
        }
        let (layer, old) = {
            let mut s = this.bind_mut();
            if s.dead || s.arcade_statuses.contains_key(&kind) {
                return;
            }
            let mut status = VarDictionary::new();
            status.set("steps", 4_i64);
            status.set("left", total);
            status.set("clock", 0.40_f64);
            s.arcade_statuses.set(&kind, &status);
            (s.visual_floor_layer, s.status_badge.clone())
        };
        let mut badge = if let Some(old) = old.filter(|n| n.is_instance_valid()) {
            old
        } else {
            let mut badge = MeshInstance3D::new_alloc();
            let mut mesh = PrismMesh::new_gd();
            let ratio =
                number(constants("res://scripts/rules.gd").get_or_nil("RODENT_SCALE_RATIO")) as f32;
            mesh.set_size(Vector3::new(0.13, 0.19, 0.09) * ratio);
            badge.set_mesh(&mesh);
            badge.set_position(Vector3::UP * 0.54 * (Self::size(&this) as f32));
            badge.set_cast_shadows_setting(ShadowCastingSetting::OFF);
            badge.set_layer_mask(layer as u32);
            this.add_child(&badge);
            this.bind_mut().status_badge = Some(badge.clone());
            badge
        };
        let mut tint = StandardMaterial3D::new_gd();
        tint.set_shading_mode(ShadingMode::UNSHADED);
        tint.set_albedo(if kind.to_string() == "toxic_bait" {
            Color::from_rgb(0.25, 0.95, 0.58)
        } else {
            Color::from_rgb(0.63, 0.24, 0.92)
        });
        badge.set_material_override(&tint);
    }
    #[func(gd_self)]
    fn advance_arcade_status(mut this: Gd<Self>, delta: f64) {
        let keys = this.bind().arcade_statuses.keys_array();
        if keys.is_empty() && !valid(&this.bind().status_badge) {
            return;
        }
        for key in keys.iter_shared() {
            let status_value = {
                let guard = this.bind();
                let value = guard
                    .arcade_statuses
                    .get(&key)
                    .and_then(|v| v.try_to::<VarDictionary>().ok());
                drop(guard);
                value
            };
            let Some(mut status) = status_value else {
                continue;
            };
            let mut clock = number(status.get_or_nil("clock")) - delta;
            let mut steps = whole(status.get_or_nil("steps"));
            let mut left = whole(status.get_or_nil("left"));
            while clock <= 0.0 && steps > 0 && !this.bind().dead {
                let amount = (left as f64 / steps as f64).ceil() as i64;
                left -= amount;
                steps -= 1;
                clock += 0.42;
                status.set("left", left);
                status.set("steps", steps);
                status.set("clock", clock);
                let point = this.get_global_position() + Vector3::UP * 0.15;
                Self::hit(
                    this.clone(),
                    amount,
                    key.to::<GString>(),
                    point,
                    Vector3::ZERO,
                );
            }
            status.set("clock", clock);
            if steps <= 0 || this.bind().dead {
                this.bind_mut().arcade_statuses.remove(&key);
            }
            if this.bind().dead {
                break;
            }
        }
        let badge = this.bind().status_badge.clone();
        if let Some(mut badge) = badge.filter(|n| n.is_instance_valid()) {
            let mut r = badge.get_rotation();
            r.y += (delta * 3.0) as f32;
            badge.set_rotation(r);
            if this.bind().arcade_statuses.is_empty() || this.bind().dead {
                badge.hide();
                badge.queue_free();
                this.bind_mut().status_badge = None;
            }
        }
    }
    #[func(gd_self)]
    fn hit(
        mut this: Gd<Self>,
        amount: i64,
        #[opt(default = "generic")] source: GString,
        #[opt(default=Vector3::INF)] point: Vector3,
        #[opt(default=Vector3::ZERO)] impulse: Vector3,
    ) {
        if this.bind().dead {
            return;
        }
        let center = this.get_global_position() + Vector3::UP * (0.23 * Self::size(&this)) as f32;
        let direction = if impulse.is_finite() && impulse.length_squared() > 0.0001 {
            impulse.normalized()
        } else {
            -this.get_global_basis().col_c()
        };
        let mut impact = VarDictionary::new();
        impact.set("source", &source);
        impact.set("point", if point.is_finite() { point } else { center });
        impact.set("direction", direction);
        let leave = {
            let mut s = this.bind_mut();
            s.last_impact = impact.clone();
            s.hp -= amount;
            s.hiding || !s.refuge_path.is_empty()
        };
        if leave {
            Self::leave_refuge(this.clone(), 0.12);
        }
        let escape = this.bind().escape.clone();
        if let Some(mut escape) = escape {
            escape.call("alert_from_hit", &[]);
        }
        let defeated = { this.bind().hp <= 0 };
        if defeated {
            let distant = { this.bind().lod_level == 2 };
            if distant {
                Self::set_visual_lod(this.clone(), 1);
            }
            let stair_active = this
                .bind()
                .stairs
                .as_ref()
                .is_some_and(|s| flag(s.get("active")));
            let lower = this.get_global_position().y < -1.60;
            let (status, vertical) = {
                let mut s = this.bind_mut();
                if stair_active {
                    s.basement_level = lower;
                }
                s.dead = true;
                s.arcade_statuses.clear();
                (s.status_badge.take(), s.vertical.clone())
            };
            if let Some(mut badge) = status.filter(|v| v.is_instance_valid()) {
                badge.hide();
                badge.queue_free();
            }
            if let Some(mut v) = vertical {
                let p = v.call("corpse_support", &[]).to::<Vector3>();
                this.set_global_position(p);
            }
            this.set_physics_process(false);
            this.set_velocity(Vector3::ZERO);
            this.set_deferred("collision_layer", &0_i64.to_variant());
            this.set_deferred("collision_mask", &0_i64.to_variant());
            this.remove_from_group("rats");
            let own = this.to_variant();
            this.emit_signal("eliminated", &[own]);
            if !this.bind().retained {
                this.hide();
                this.queue_free();
            }
        } else {
            if let Some(mut model) = this.bind().model.clone() {
                Self::turn_model_axis(
                    &mut model,
                    2,
                    (this.get_global_basis().col_a().dot(direction) * 0.32).clamp(-0.32, 0.32),
                );
            }
            let fx = this.bind().impact_fx.clone();
            if let Some(mut fx) = fx.filter(|v| v.is_instance_valid()) {
                fx.call("live_impact", &[this.to_variant(), impact.to_variant()]);
            }
            this.bind_mut().recalc = 0.0;
        }
    }
}

fn angle_delta(from: f32, to: f32) -> f32 {
    (to - from + std::f32::consts::PI).rem_euclid(std::f32::consts::TAU) - std::f32::consts::PI
}
fn lerp_angle(from: f32, to: f32, t: f32) -> f32 {
    from + angle_delta(from, to) * t
}

#[godot_api]
impl ICharacterBody3D for RKRat {
    #[func(gd_self)]
    fn physics_process(mut this: Gd<Self>, delta: f64) {
        macro_rules! get {
            ($field:ident) => {{
                let guard = this.bind();
                let value = guard.$field.clone();
                drop(guard);
                value
            }};
        }
        macro_rules! put {
            ($field:ident,$value:expr) => {{
                let value = $value;
                this.bind_mut().$field = value;
            }};
        }
        let Some(player) = get!(player).filter(|p| p.is_instance_valid()) else {
            return;
        };
        if get!(dead) {
            return;
        }
        Self::advance_arcade_status(this.clone(), delta);
        if get!(dead) {
            return;
        }
        Self::refresh_visual_lod(this.clone(), delta);
        if let Some(mut model) = get!(model) {
            let rot = model.get_rotation().z;
            Self::turn_model_axis(&mut model, 2, approach(rot, 0.0, (delta * 2.5) as f32));
        }
        {
            let mut s = this.bind_mut();
            s.recalc -= delta;
            s.bite_timer -= delta;
            s.lure_time = (s.lure_time - delta).max(0.0);
            s.hide_cooldown = (s.hide_cooldown - delta).max(0.0);
            s.route_clock = (s.route_clock - delta).max(0.0);
            s.shortcut_clock -= delta;
        }
        let Some(mut esc) = get!(escape) else {
            return;
        };
        esc.call("tick", &[delta.to_variant()]);
        let Some(mut stairs) = get!(stairs) else {
            return;
        };
        if flag(stairs.call("tick", &[delta.to_variant()])) {
            return;
        }
        let pos = this.get_global_position();
        let target = player.get_global_position();
        let flat_threat = f64::from(Vector2::new(target.x - pos.x, target.z - pos.z).length());
        let visible_level = (target.y - pos.y).abs() < 1.5;
        let Some(mut vertical) = get!(vertical) else {
            return;
        };
        if flag(
            vertical.call(
                "tick",
                &[
                    delta.to_variant(),
                    target.to_variant(),
                    (if visible_level {
                        flat_threat
                    } else {
                        f64::INFINITY
                    })
                    .to_variant(),
                    (get!(held_time) > 0.0).to_variant(),
                ],
            ),
        ) {
            if get!(held_time) > 0.0 {
                put!(held_time, (get!(held_time) - delta).max(0.0));
            }
            return;
        }
        if get!(held_time) > 0.0 {
            let (phase, held) = {
                let mut s = this.bind_mut();
                s.held_time -= delta;
                s.phase += delta * 18.0;
                (s.phase, s.held_time)
            };
            this.set_velocity(Vector3::ZERO);
            if let Some(mut model) = get!(model) {
                Self::turn_model_axis(
                    &mut model,
                    2,
                    if held <= 0.0 {
                        0.0
                    } else {
                        (phase.sin() * 0.07) as f32
                    },
                );
            }
            return;
        }
        let mut toward = target - this.get_global_position();
        toward.y = 0.0;
        let distance = if (target.y - this.get_global_position().y).abs() < 1.25 {
            f64::from(toward.length())
        } else {
            f64::INFINITY
        };
        let probe = get!(ground_probe_clock) - delta;
        put!(ground_probe_clock, probe);
        if probe <= 0.0 {
            let clock = 0.35 + Self::rng_range(&this, 0.0, 0.20);
            put!(ground_probe_clock, clock);
            let transform = this.get_global_transform();
            if this
                .test_move_ex(transform, Vector3::ZERO)
                .safe_margin(0.001)
                .recovery_as_collision(true)
                .done()
            {
                this.move_and_collide_ex(Vector3::ZERO)
                    .safe_margin(0.001)
                    .recovery_as_collision(true)
                    .done();
                if get!(hiding) {
                    Self::leave_refuge(this.clone(), 0.9);
                }
                put!(recalc, 0.0);
            }
        }
        if get!(hiding) {
            let timer = get!(hide_time) - delta;
            put!(hide_time, timer);
            if timer <= 0.0
                || get!(lure_time) > 0.0
                || (distance > 9.0 && !flag(esc.call("awake", &[])))
                || (flag(esc.get("managed_route"))
                    && distance < 0.95
                    && flag(esc.get("visible_threat")))
            {
                Self::leave_refuge(this.clone(), 3.2);
            } else {
                this.set_velocity(Vector3::ZERO);
                let phase = get!(phase) + delta * 2.0;
                put!(phase, phase);
                if let Some(mut head) = get!(head).filter(|n| n.is_instance_valid()) {
                    Self::turn_model_axis(&mut head, 0, (phase.sin() * 0.025) as f32);
                }
                return;
            }
        }
        let performance = Self::profile_bool(&this, "performance_mode");
        let mut explore = get!(explore);
        if let Some(e) = explore.as_mut() {
            e.call("tick", &[delta.to_variant(), performance.to_variant()]);
        }
        if flag(esc.call("route_unsafe", &[])) {
            Self::leave_refuge(this.clone(), 0.12);
            put!(route_clock, 0.0);
        }
        let damage = Self::damage(&this);
        if number(vertical.get("cooldown")) <= 0.0
            && !get!(hiding)
            && get!(lure_time) <= 0.0
            && distance < 5.2
            && flag(esc.call("awake", &[]))
            && get!(route_clock) <= 0.0
            && get!(refuge_path).is_empty()
        {
            vertical.set(
                "cooldown",
                &(2.0 + Self::rng_range(&this, 0.0, 1.2)).to_variant(),
            );
            let rand = get!(rng).randf();
            if rand < 0.62 {
                if flag(vertical.call("reserve_plan", &[])) {
                    if flag(vertical.call("choose", &[target.to_variant(), "".to_variant()])) {
                        return;
                    }
                } else {
                    vertical.set(
                        "cooldown",
                        &(0.12 + Self::rng_range(&this, 0.0, 0.08)).to_variant(),
                    );
                }
            }
        }
        if damage == 0
            && get!(lure_time) <= 0.0
            && flag(esc.call("awake", &[]))
            && get!(hide_cooldown) <= 0.0
            && get!(route_clock) <= 0.0
            && get!(refuge_path).is_empty()
        {
            if flag(esc.call("reserve_route", &[])) {
                put!(route_clock, 0.85 + Self::rng_range(&this, 0.0, 0.55));
                esc.call("choose_route", &[]);
            } else {
                put!(route_clock, 0.07 + Self::rng_range(&this, 0.0, 0.07));
            }
        }
        if damage > 0
            && get!(lure_time) <= 0.0
            && flag(esc.call("awake", &[]))
            && {
                let p = esc.call("predicted_threat", &[]);
                number(esc.call("separation", &[this.get_global_position().to_variant(), p])) < 12.0
            }
            && (!flag(esc.get("visible_threat")) || flag(esc.call("cross_floor_threat", &[])))
            && get!(route_clock) <= 0.0
            && get!(refuge_path).is_empty()
        {
            if flag(esc.call("reserve_route", &[])) {
                put!(route_clock, 1.1 + Self::rng_range(&this, 0.0, 0.6));
                esc.call("choose_hunt", &[]);
            } else {
                put!(route_clock, 0.09);
            }
        }
        if get!(lure_time) > 0.0 && !get!(refuge_path).is_empty() {
            Self::leave_refuge(this.clone(), 3.2);
        }
        let mut route = get!(refuge_path);
        let mut following = !route.is_empty();
        if following {
            while let Some(point) = route.get(0) {
                let tolerance = if Self::is_passage_alignment(this.clone())
                    || flag(stairs.call("is_alignment", &[]))
                {
                    0.045
                } else {
                    0.22
                };
                if this.get_global_position().distance_to(point) >= tolerance {
                    break;
                }
                route.pop_front();
            }
            if route.is_empty() {
                let active = explore
                    .as_ref()
                    .is_some_and(|e| flag(e.get("active_route")));
                let kind = esc.get("escape_kind").to::<GString>().to_string();
                if active
                    || get!(refuge_is_passage)
                    || (flag(esc.get("managed_route"))
                        && ["run", "hunt", "stairs"].contains(&kind.as_str()))
                {
                    Self::leave_refuge(this.clone(), 0.2);
                } else if this.get_global_position().distance_to(get!(refuge_point)) < 0.38 {
                    let timer = if !flag(esc.get("managed_route")) {
                        Self::rng_range(&this, 2.0, 4.2)
                    } else {
                        Self::rng_range(&this, 2.2, 4.8)
                    };
                    put!(hiding, true);
                    put!(hide_time, timer);
                    this.set_velocity(Vector3::ZERO);
                    return;
                } else {
                    Self::leave_refuge(this.clone(), 3.2);
                }
                following = false;
            } else {
                if flag(stairs.call("begin_if_needed", &[])) {
                    stairs.call("tick", &[delta.to_variant()]);
                    return;
                }
                if !performance || get!(shortcut_clock) <= 0.0 {
                    put!(
                        shortcut_clock,
                        if flat_threat < 5.0 && visible_level {
                            0.07
                        } else {
                            0.17
                        }
                    );
                    for _ in 0..3 {
                        if route.len() < 2
                            || Self::is_passage_alignment(this.clone())
                            || flag(stairs.call("is_alignment", &[]))
                            || !Self::refuge_segment_clear(
                                this.clone(),
                                this.get_global_position(),
                                route.get(1).unwrap(),
                            )
                        {
                            break;
                        }
                        route.pop_front();
                    }
                }
                if let Some(point) = route.get(0) {
                    let mut direction = (point - this.get_global_position()).normalized();
                    direction.y = 0.0;
                    put!(direction, direction);
                }
            }
        }
        if !following && get!(recalc) <= 0.0 {
            put!(recalc, Self::rng_range(&this, 0.20, 0.50));
            let mut desired =
                get!(direction).rotated(Vector3::UP, Self::rng_range(&this, -0.85, 0.85) as f32);
            if flag(esc.call("frantic", &[])) {
                let mut away =
                    this.get_global_position() - esc.call("predicted_threat", &[]).to::<Vector3>();
                away.y = 0.0;
                if away.length() > 0.01 {
                    desired = away
                        .normalized()
                        .rotated(Vector3::UP, Self::rng_range(&this, -0.25, 0.25) as f32);
                }
            } else if flag(esc.call("awake", &[])) {
                let mut remembered =
                    esc.call("predicted_threat", &[]).to::<Vector3>() - this.get_global_position();
                remembered.y = 0.0;
                if remembered.length() > 0.05 {
                    desired = (if damage > 0 {
                        remembered.normalized()
                    } else {
                        -remembered.normalized()
                    })
                    .rotated(Vector3::UP, Self::rng_range(&this, -0.25, 0.25) as f32);
                }
            }
            if get!(lure_time) > 0.0 && distance > 3.0 {
                let mut bait = get!(lure_point) - this.get_global_position();
                bait.y = 0.0;
                if bait.length() > 0.05 {
                    desired = bait.normalized();
                }
            }
            let mut viable = false;
            if flag(esc.call("frantic", &[])) && (get!(lure_time) <= 0.0 || distance <= 3.0) {
                put!(
                    direction,
                    esc.call("local_direction", &[desired.to_variant()])
                        .to::<Vector3>()
                );
                viable = true;
            }
            for offset in [
                0.0_f32,
                0.7,
                -0.7,
                1.5,
                -1.5,
                2.3,
                -2.3,
                std::f32::consts::PI,
            ] {
                if viable {
                    break;
                }
                let candidate = desired.rotated(Vector3::UP, offset);
                if Self::clear_at(&this, this.get_global_position() + candidate * 0.85) {
                    if explore.as_mut().is_some_and(|e| flag(e.call("calm", &[]))) {
                        let bend = get!(direction).lerp(candidate, 0.58).normalized();
                        put!(
                            direction,
                            if bend.length_squared() > 0.1
                                && Self::clear_at(&this, this.get_global_position() + bend * 0.60)
                            {
                                bend
                            } else {
                                candidate
                            }
                        );
                    } else {
                        put!(direction, candidate);
                    }
                    viable = true;
                    break;
                }
            }
            if !viable {
                put!(direction, -get!(direction));
            }
        }
        let mut pace = number(get!(data).get_or_nil("speed"))
            * get!(speed_factor)
            * if get!(lure_time) <= 0.0 && !Self::is_passage_alignment(this.clone()) {
                number(esc.call("pace_multiplier", &[]))
            } else {
                1.0
            };
        if let Some(e) = explore.as_mut() {
            if flag(e.call("calm", &[]))
                && !flag(esc.get("managed_route"))
                && (!following || flag(e.get("active_route")))
            {
                pace = number(e.call("pace", &[delta.to_variant(), pace.to_variant()]));
                if number(e.get("pause")) > 0.0 {
                    pace = 0.0;
                }
            }
        }
        if following {
            if let Some(wp) = get!(refuge_path).get(0) {
                pace = pace
                    .min(f64::from(this.get_global_position().distance_to(wp)) / delta.max(0.0001));
            }
        }
        if damage > 0 && distance < 0.8 * Self::size(&this) && Self::can_bite_player(this.clone()) {
            pace = 0.0;
            if get!(bite_timer) <= 0.0 {
                put!(bite_timer, 1.0);
                this.emit_signal("bite", &[damage.to_variant()]);
            }
        }
        let direction = get!(direction);
        let exact = (-direction.x).atan2(-direction.z);
        if following {
            if explore
                .as_ref()
                .is_none_or(|e| !flag(e.get("active_route")))
                || get!(refuge_is_passage)
                || Self::is_passage_alignment(this.clone())
                || flag(stairs.call("is_alignment", &[]))
            {
                Self::set_yaw(&mut this, exact);
            } else {
                let eased = lerp_angle(this.get_rotation().y, exact, (delta * 9.0).min(1.0) as f32);
                let proposed = Transform3D::new(
                    Basis::from_axis_angle(Vector3::UP, eased),
                    this.get_global_position(),
                );
                if !this
                    .test_move_ex(proposed, Vector3::ZERO)
                    .safe_margin(0.001)
                    .recovery_as_collision(true)
                    .done()
                {
                    Self::set_yaw(&mut this, eased);
                }
            }
        }
        this.set_velocity(direction * pace as f32);
        let next = this.get_global_position() + this.get_velocity() * delta as f32;
        if let Some(mut basement) = Self::house_object(&this).and_then(|h| prop_obj(&h, "basement"))
        {
            let size = Self::size(&this);
            let lower = get!(basement_level);
            let blocked = if lower {
                !call_bool(
                    &mut basement,
                    "clear_at",
                    &[
                        next.to_variant(),
                        (size * 0.35).to_variant(),
                        true.to_variant(),
                        (size * 0.455).to_variant(),
                    ],
                )
            } else {
                call_bool(
                    &mut basement,
                    "is_stair",
                    &[next.to_variant(), (size * 0.35).to_variant()],
                )
            };
            if blocked {
                this.set_velocity(Vector3::ZERO);
                put!(recalc, 0.0);
                put!(direction, -get!(direction));
            }
        }
        this.move_and_slide();
        if this.get_slide_collision_count() > 0 {
            put!(recalc, 0.0);
            if following {
                Self::leave_refuge(
                    this.clone(),
                    if flag(esc.get("managed_route")) {
                        0.32
                    } else {
                        0.7
                    },
                );
            }
            put!(direction, get!(direction).rotated(Vector3::UP, 1.5));
        }
        let mut pos = this.get_position();
        pos.y = if get!(basement_level) { -3.25 } else { 0.0 };
        this.set_position(pos);
        let calm = explore.as_mut().is_some_and(|e| flag(e.call("calm", &[])));
        let direction = get!(direction);
        let rotation = this.get_rotation().y;
        let turned = lerp_angle(
            rotation,
            (-direction.x).atan2(-direction.z),
            (delta * if calm { 6.0 } else { 10.0 }).min(1.0) as f32,
        );
        if angle_delta(rotation, turned).abs() > 0.025 {
            let proposed = Transform3D::new(
                Basis::from_axis_angle(Vector3::UP, turned),
                this.get_global_position(),
            );
            if !this
                .test_move_ex(proposed, Vector3::ZERO)
                .safe_margin(0.001)
                .recovery_as_collision(true)
                .done()
            {
                Self::set_yaw(&mut this, turned);
            }
        } else {
            Self::set_yaw(&mut this, turned);
        }
        if flag(esc.call("movement_probe", &[delta.to_variant()])) {
            Self::leave_refuge(this.clone(), 0.12);
        }
        let elapsed = get!(gait_elapsed) + delta;
        put!(gait_elapsed, elapsed);
        let mut interval = 0.05_f64;
        if get!(adaptive_visuals) && performance {
            interval = if get!(lod_level) == 2 || !visible_level {
                0.13
            } else if get!(lod_level) == 1 {
                0.05
            } else {
                0.0
            };
            if valid(&get!(model)) && player.has_method("suspend") && flat_threat > 3.0 {
                if let Ok(camera) = player
                    .get("camera")
                    .try_to::<Gd<godot::classes::Camera3D>>()
                {
                    if camera.is_instance_valid()
                        && camera.is_position_behind(this.get_global_position())
                    {
                        interval = interval.max(0.15);
                    }
                }
            }
        }
        if !performance
            || elapsed >= interval
            || (!get!(adaptive_visuals) && visible_level && flat_threat < 8.0)
        {
            Self::animate_gait(this.clone(), elapsed, pace);
            put!(gait_elapsed, 0.0);
        }
    }
}
