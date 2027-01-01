//! Native virtual trap and kit presentation/lifecycle. All effects and values
//! are the existing fictional game mechanics and stylized audio/visuals.
use crate::rat_body::RKRat;
use godot::classes::audio_stream_wav::Format;
use godot::classes::base_material_3d::{ShadingMode, Transparency};
use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use godot::classes::{
    AudioStreamPlayer3D, AudioStreamWav, Camera3D, INode3D, MeshInstance3D, Node, Node3D,
    PackedScene, PhysicsRayQueryParameters3D, RandomNumberGenerator, ResourceLoader, Script,
    SphereMesh, StandardMaterial3D, TorusMesh, VisualInstance3D,
};
use godot::prelude::*;
const SIZE: f32 = 0.75;
fn script(path: &str) -> Gd<Script> {
    ResourceLoader::singleton()
        .load(path)
        .expect("RK resource")
        .cast()
}
fn rules() -> VarDictionary {
    script("res://scripts/rules.gd").get_script_constant_map()
}
fn traps() -> VarDictionary {
    rules().get_or_nil("TRAPS").to::<VarDictionary>()
}
fn trap_data(kind: &GString) -> VarDictionary {
    traps().get_or_nil(kind).to::<VarDictionary>()
}
fn trap_name(kind: &GString) -> GString {
    trap_data(kind).get_or_nil("name").to::<GString>()
}
fn n(v: Variant) -> f64 {
    v.try_to::<f64>()
        .or_else(|_| v.try_to::<i64>().map(|n| n as f64))
        .unwrap_or(0.)
}
fn i(v: Variant) -> i64 {
    v.try_to::<i64>().unwrap_or_else(|_| n(v) as i64)
}
fn flag(v: Variant) -> bool {
    v.try_to::<bool>().unwrap_or(false)
}
fn profile(this: &Gd<Node3D>) -> Option<Gd<Node>> {
    this.get_tree()
        .get_root()
        .and_then(|r| r.get_node_or_null("Profile"))
}
fn current_rat_data(r: &Gd<RKRat>) -> VarDictionary {
    r.get("data").to::<VarDictionary>()
}
fn arcade(kind: &GString) -> bool {
    ["arcade_bomb", "toxic_bait", "toxic_cloud"].contains(&kind.to_string().as_str())
}
fn layer(p: Vector3) -> u32 {
    if p.y < -1.60 { 2 } else { 1 }
}
fn set_visual_layer(root: &Gd<Node3D>, value: u32) {
    for node in root
        .find_children_ex("*")
        .type_("VisualInstance3D")
        .recursive(true)
        .owned(false)
        .done()
        .iter_shared()
    {
        if let Ok(mut v) = node.try_cast::<VisualInstance3D>() {
            v.set_layer_mask(value);
        }
    }
}
fn ray_clear(owner: &Gd<Node3D>, from: Vector3, to: Vector3) -> bool {
    let Some(query) = PhysicsRayQueryParameters3D::create_ex(from, to)
        .collision_mask(1)
        .done()
    else {
        return false;
    };
    owner
        .get_world_3d()
        .and_then(|w| w.get_direct_space_state())
        .is_some_and(|mut s| s.intersect_ray(&query).is_empty())
}
fn rats(owner: &Gd<Node3D>) -> Vec<Gd<RKRat>> {
    owner
        .get_tree()
        .get_nodes_in_group("rats")
        .iter_shared()
        .filter_map(|n| n.try_cast::<RKRat>().ok())
        .filter(|r| !flag(r.get("dead")))
        .collect()
}
fn rat_id(r: &Gd<RKRat>) -> i64 {
    r.instance_id().to_i64()
}
fn hide_node(v: Option<Gd<Node3D>>) {
    if let Some(mut v) = v.filter(|v| v.is_instance_valid()) {
        v.hide();
    }
}
fn child(root: &Gd<Node3D>, name: &str) -> Option<Gd<Node3D>> {
    root.find_child_ex(name)
        .recursive(true)
        .owned(false)
        .done()
        .and_then(|n| n.try_cast::<Node3D>().ok())
}
#[derive(GodotClass)]
#[class(base=Node3D,init)]
pub struct RKTrap {
    base: Base<Node3D>,
    #[var]
    #[init(val=GString::from("snap"))]
    kind: GString,
    #[var]
    data: VarDictionary,
    #[var]
    uses: i64,
    #[var]
    cooldown: f64,
    #[var]
    spent: bool,
    #[var]
    scan: f64,
    #[var]
    flash: f64,
    #[var]
    clock: f64,
    #[var]
    caught: VarDictionary,
    #[var]
    model: Option<Gd<Node3D>>,
    #[var]
    hammer: Option<Gd<Node3D>>,
    #[var]
    door: Option<Gd<Node3D>>,
    #[var]
    arcs: Option<Gd<Node3D>>,
    #[var]
    lamp: Option<Gd<Node3D>>,
    #[var]
    bait: Option<Gd<Node3D>>,
    #[var]
    cloud_remaining: f64,
    #[var]
    cloud_scan: f64,
    #[var]
    effect_view: Option<Gd<Node3D>>,
    #[var]
    arcane_ring: Option<Gd<MeshInstance3D>>,
}
#[godot_api]
impl RKTrap {
    #[signal]
    fn state_changed();
    #[func]
    fn is_arcade(&self) -> bool {
        arcade(&self.kind)
    }
    #[func(gd_self)]
    fn setup(mut this: Gd<Self>, id: GString) {
        let mut data = trap_data(&id).duplicate_shallow();
        let node = this.clone().upcast::<Node3D>();
        let profile = profile(&node);
        let lure = profile.as_ref().map_or(1., |p| {
            n(p.clone()
                .call("equipment_value", &["lure_training".to_variant()]))
        });
        data.set("lure", n(data.get_or_nil("lure")) * lure);
        let mut uses = i(data.get_or_nil("uses"));
        if uses > 1 && !arcade(&id) {
            uses += profile.as_ref().map_or(0, |p| {
                i(p.clone()
                    .call("equipment_value", &["trap_power".to_variant()]))
            });
        }
        this.add_to_group("traps");
        let mut model = if arcade(&id) {
            script("res://scripts/visuals.gd")
                .call("virtual_trap_model", &[id.to_variant()])
                .to::<Gd<Node3D>>()
        } else {
            let path = format!("res://assets/traps/trap_{}.glb", id);
            let scene = script("res://scripts/visuals.gd")
                .call("character_scene", &[path.to_variant()])
                .try_to::<Gd<PackedScene>>()
                .ok();
            scene
                .and_then(|s| s.instantiate())
                .and_then(|n| n.try_cast::<Node3D>().ok())
                .unwrap_or_else(Node3D::new_alloc)
        };
        model.set_scale(Vector3::ONE * SIZE);
        this.add_child(&model);
        set_visual_layer(&model, layer(this.get_global_position()));
        let hammer = child(&model, "Hammer");
        let mut door = child(&model, "Door");
        let mut arcs = child(&model, "Arcs");
        let lamp = child(&model, "Lamp");
        let bait = child(&model, "Bait");
        if let Some(d) = door.as_mut() {
            let mut p = d.get_position();
            p.y += 0.36;
            d.set_position(p);
        }
        if let Some(a) = arcs.as_mut() {
            a.hide();
        }
        let mut s = this.bind_mut();
        s.kind = id;
        s.data = data;
        s.uses = uses;
        s.model = Some(model);
        s.hammer = hammer;
        s.door = door;
        s.arcs = arcs;
        s.lamp = lamp;
        s.bait = bait;
    }
    #[func(gd_self)]
    fn arcade_effect(mut this: Gd<Self>, color: Color, radius: f64, duration: f64) {
        let node = this.clone().upcast::<Node3D>();
        let mut view = Node3D::new_alloc();
        this.add_child(&view);
        let mut ring = TorusMesh::new_gd();
        ring.set_inner_radius(0.78);
        ring.set_outer_radius(1.);
        let mut mat = StandardMaterial3D::new_gd();
        mat.set_shading_mode(ShadingMode::UNSHADED);
        mat.set_transparency(Transparency::ALPHA);
        mat.set_albedo(color);
        let mut ring_view = MeshInstance3D::new_alloc();
        ring_view.set_mesh(&ring);
        ring_view.set_position(Vector3::UP * 0.055);
        ring_view.set_scale(Vector3::new(radius as f32, 0.08, radius as f32));
        ring_view.set_material_override(&mat);
        ring_view.set_cast_shadows_setting(ShadowCastingSetting::OFF);
        view.add_child(&ring_view);
        let quality = profile(&node).map_or(0, |p| i(p.get("quality")));
        let count = if quality > 0 { 12 } else { 6 };
        let cloud = this.bind().kind.to_string() == "toxic_cloud";
        for index in 0..count {
            let mut bubble = MeshInstance3D::new_alloc();
            let mut ball = SphereMesh::new_gd();
            let r = if cloud { 0.25 } else { 0.055 };
            ball.set_radius(r);
            ball.set_height(r * 2.);
            ball.set_radial_segments(8);
            ball.set_rings(5);
            bubble.set_mesh(&ball);
            bubble.set_material_override(&mat);
            bubble.set_cast_shadows_setting(ShadowCastingSetting::OFF);
            let angle = std::f64::consts::TAU * f64::from(index) / f64::from(count);
            let offset = Vector3::new(
                angle.cos() as f32,
                (0.35 + 0.18 * (angle * 2.).sin()) as f32,
                angle.sin() as f32,
            ) * (radius * 0.65) as f32;
            bubble.set_position(offset);
            view.add_child(&bubble);
            if let Some(mut tw) = bubble.create_tween() {
                tw.set_parallel();
                tw.tween_property(
                    &bubble,
                    "position",
                    &(offset + Vector3::UP * 0.34).to_variant(),
                    duration,
                );
                tw.tween_property(
                    &bubble,
                    "scale",
                    &(Vector3::ONE * 1.45).to_variant(),
                    duration,
                );
            }
        }
        set_visual_layer(&view, layer(this.get_global_position()));
        if let Some(mut fade) = view.create_tween() {
            fade.tween_property(&mat, "albedo_color:a", &0.0_f64.to_variant(), duration);
            fade.tween_callback(&view.callable("queue_free"));
        }
        let mut s = this.bind_mut();
        s.effect_view = Some(view);
        s.arcane_ring = Some(ring_view);
    }
    #[func(gd_self)]
    fn reachable(this: Gd<Self>, rat: Gd<RKRat>) -> bool {
        let p = this.get_global_position();
        let q = rat.get_global_position();
        (p.y - q.y).abs() <= 0.85
            && ray_clear(&this.upcast(), p + Vector3::UP * 0.2, q + Vector3::UP * 0.2)
    }
    #[func]
    fn accepts(&self, rat: Gd<RKRat>) -> bool {
        match self.kind.to_string().as_str() {
            "cage" => rat.get("species").to::<GString>().to_string() != "tank",
            "glue" => !self.caught.contains_key(rat_id(&rat)),
            _ => true,
        }
    }
    #[func(gd_self)]
    fn expose_cloud(mut this: Gd<Self>) {
        let (kind, data, caught) = {
            let s = this.bind();
            (s.kind.clone(), s.data.clone(), s.caught.clone())
        };
        let radius = n(data.get_or_nil("radius"));
        let damage = i(data.get_or_nil("damage"));
        let p = this.get_global_position();
        for mut rat in rats(&this.clone().upcast()) {
            let id = rat_id(&rat);
            if caught.contains_key(id)
                || f64::from(rat.get_global_position().distance_to(p)) > radius
                || !Self::reachable(this.clone(), rat.clone())
            {
                continue;
            }
            this.bind_mut().caught.set(id, true);
            rat.call(
                "apply_arcade_status",
                &[kind.to_variant(), damage.to_variant()],
            );
        }
    }
    #[func]
    fn finish(&mut self) {
        self.spent = true;
    }
    #[func(gd_self)]
    fn swing_hammer(mut this: Gd<Self>) {
        let hammer = this.bind().hammer.clone();
        if let Some(hammer) = hammer {
            if let Some(mut tw) = this.create_tween() {
                tw.tween_property(
                    &hammer,
                    "rotation:x",
                    &(std::f64::consts::PI - 0.12).to_variant(),
                    0.07,
                );
            }
        }
    }
    #[func(gd_self)]
    fn close_door(mut this: Gd<Self>) {
        let door = this.bind().door.clone();
        if let Some(door) = door {
            let y = door.get_position().y - 0.36;
            if let Some(mut tw) = this.create_tween() {
                tw.tween_property(&door, "position:y", &y.to_variant(), 0.12);
            }
        }
    }
    #[func(gd_self)]
    fn show_captive(mut this: Gd<Self>, species: GString) {
        hide_node(this.bind().bait.clone());
        let mut captive = script("res://scripts/visuals.gd")
            .call("rat_model", &[species.to_variant(), true.to_variant()])
            .to::<Gd<Node3D>>();
        let size = n(rules()
            .get_or_nil("SPECIES")
            .to::<VarDictionary>()
            .get_or_nil(&species)
            .to::<VarDictionary>()
            .get_or_nil("size"));
        captive.set_scale(Vector3::ONE * ((size * 0.75).min(0.75) as f32) * SIZE);
        captive.set_position(Vector3::new(0., 0.045, 0.03) * SIZE);
        this.add_child(&captive);
        set_visual_layer(&captive, layer(this.get_global_position()));
    }
    #[func]
    fn make_sound(id: GString) -> Gd<AudioStreamWav> {
        const RATE: i32 = 22050;
        let key = id.to_string();
        let length = match key.as_str() {
            "snap" => 0.14,
            "glue" => 0.25,
            "cage" => 0.45,
            "shock" => 0.40,
            _ => 0.12,
        };
        let mut rng = RandomNumberGenerator::new_gd();
        rng.set_seed(u64::from(id.hash_u32()));
        let count = (f64::from(RATE) * length) as usize;
        let mut pcm = Vec::with_capacity(count * 2);
        for k in 0..count {
            let t = k as f64 / f64::from(RATE);
            let fade = 1. - t / length;
            let tau = std::f64::consts::TAU;
            let sample = match key.as_str() {
                "snap" => {
                    (f64::from(rng.randf_range(-1., 1.)) * 0.8 + (tau * 190. * t).sin())
                        * fade.powi(4)
                }
                "glue" => {
                    (tau * (170. - 380. * t) * t).sin() * fade
                        + f64::from(rng.randf_range(-0.15, 0.15)) * fade
                }
                "cage" => {
                    ((tau * 620. * t).sin()
                        + 0.6 * (tau * 934. * t).sin()
                        + 0.3 * (tau * 1480. * t).sin())
                        * fade.powi(3)
                        * 0.6
                }
                "shock" => {
                    (tau * 105. * t).sin().signum() * 0.35 * fade
                        + f64::from(rng.randf_range(-0.6, 0.6))
                            * fade
                            * if t % 0.05 < 0.02 { 1. } else { 0.15 }
                }
                _ => (tau * 330. * t).sin() * fade.powi(2) * 0.6,
            };
            pcm.extend_from_slice(&((sample.clamp(-1., 1.) * 16000.) as i16).to_le_bytes());
        }
        let mut wav = AudioStreamWav::new_gd();
        wav.set_format(Format::FORMAT_16_BITS);
        wav.set_mix_rate(RATE);
        wav.set_data(&PackedByteArray::from(pcm.as_slice()));
        wav
    }
    #[func(gd_self)]
    fn play_sound(mut this: Gd<Self>, id: GString) {
        let root = this.get_tree().get_root();
        let key = format!("rk_virtual_trap_sfx_{}", id);
        let stream = root
            .as_ref()
            .and_then(|r| {
                r.get_meta_ex(key.as_str())
                    .default(&Variant::nil())
                    .done()
                    .try_to::<Gd<AudioStreamWav>>()
                    .ok()
            })
            .unwrap_or_else(|| {
                let stream = Self::make_sound(id);
                if let Some(mut r) = root {
                    r.set_meta(key.as_str(), &stream.to_variant());
                }
                stream
            });
        let mut voice = AudioStreamPlayer3D::new_alloc();
        voice.set_stream(&stream);
        voice.set_unit_size(6.);
        this.add_child(&voice);
        let cb = voice.callable("queue_free");
        voice.connect("finished", &cb);
        voice.play();
    }
    #[func(gd_self)]
    fn trigger(mut this: Gd<Self>, targets: Array<Gd<RKRat>>) {
        let Some(mut first) = targets.get(0) else {
            return;
        };
        let (kind, data, uses, bait) = {
            let mut s = this.bind_mut();
            s.uses -= 1;
            (s.kind.clone(), s.data.clone(), s.uses, s.bait.clone())
        };
        let damage = i(data.get_or_nil("damage"));
        let hold = n(data.get_or_nil("hold"));
        let p = this.get_global_position();
        match kind.to_string().as_str() {
            "snap" => {
                Self::swing_hammer(this.clone());
                Self::play_sound(this.clone(), "snap".into());
                this.bind_mut().finish();
                first.call("hold", &[hold.to_variant()]);
                let point = first.get_global_position() + Vector3::UP * 0.15;
                first.call(
                    "hit",
                    &[
                        damage.to_variant(),
                        kind.to_variant(),
                        point.to_variant(),
                        Vector3::UP.to_variant(),
                    ],
                );
            }
            "glue" => {
                this.bind_mut().caught.set(rat_id(&first), true);
                let held = hold
                    * if first.get("species").to::<GString>().to_string() == "tank" {
                        0.3
                    } else {
                        1.
                    };
                first.call("hold", &[held.to_variant()]);
                Self::play_sound(this.clone(), "glue".into());
                hide_node(bait);
                if uses <= 0 {
                    this.bind_mut().finish();
                }
            }
            "cage" => {
                let species = first.get("species").to::<GString>();
                Self::show_captive(this.clone(), species);
                Self::close_door(this.clone());
                Self::play_sound(this.clone(), "cage".into());
                this.bind_mut().finish();
                let hp = first.get("hp");
                let point = first.get_global_position().to_variant();
                first.call(
                    "hit",
                    &[hp, kind.to_variant(), point, Vector3::ZERO.to_variant()],
                );
            }
            "arcade_bomb" => {
                this.bind_mut().finish();
                Self::arcade_effect(
                    this.clone(),
                    Color::from_rgba(0.98, 0.46, 0.12, 0.94),
                    n(data.get_or_nil("radius")),
                    0.52,
                );
                for mut rat in targets.iter_shared() {
                    let pos = rat.get_global_position();
                    rat.call(
                        "hit",
                        &[
                            damage.to_variant(),
                            kind.to_variant(),
                            (pos + Vector3::UP * 0.15).to_variant(),
                            (pos - p).to_variant(),
                        ],
                    );
                }
            }
            "toxic_bait" => {
                this.bind_mut().finish();
                hide_node(bait);
                Self::arcade_effect(
                    this.clone(),
                    Color::from_rgba(0.25, 0.95, 0.58, 0.86),
                    0.38,
                    0.85,
                );
                first.call(
                    "apply_arcade_status",
                    &[kind.to_variant(), damage.to_variant()],
                );
            }
            "toxic_cloud" => {
                {
                    let mut s = this.bind_mut();
                    s.finish();
                    s.cloud_remaining = 3.;
                    s.cloud_scan = 0.;
                }
                Self::arcade_effect(
                    this.clone(),
                    Color::from_rgba(0.65, 0.30, 1., 0.55),
                    n(data.get_or_nil("radius")),
                    3.,
                );
                Self::expose_cloud(this.clone());
            }
            "shock" => {
                {
                    let mut s = this.bind_mut();
                    s.flash = 0.45;
                    s.cooldown = n(data.get_or_nil("cooldown"));
                    if uses <= 0 {
                        s.finish();
                    }
                }
                Self::play_sound(this.clone(), "shock".into());
                for mut rat in targets.iter_shared() {
                    rat.call("hold", &[hold.to_variant()]);
                    let pos = rat.get_global_position();
                    rat.call(
                        "hit",
                        &[
                            damage.to_variant(),
                            kind.to_variant(),
                            (pos + Vector3::UP * 0.15).to_variant(),
                            Vector3::UP.to_variant(),
                        ],
                    );
                }
            }
            _ => {}
        }
        this.emit_signal("state_changed", &[]);
    }
}
#[godot_api]
impl INode3D for RKTrap {
    #[func(gd_self)]
    fn physics_process(mut this: Gd<Self>, delta: f64) {
        let (old_flash, clock, flash, arcs, lamp, spent, cooldown, expose) = {
            let mut s = this.bind_mut();
            s.clock += delta;
            s.cooldown = (s.cooldown - delta).max(0.);
            let old = s.flash;
            if s.flash > 0. {
                s.flash -= delta;
            }
            let mut expose = false;
            if s.cloud_remaining > 0. {
                s.cloud_remaining = (s.cloud_remaining - delta).max(0.);
                s.cloud_scan -= delta;
                if s.cloud_scan <= 0. && s.cloud_remaining > 0. {
                    s.cloud_scan = 0.25;
                    expose = true;
                }
            }
            (
                old,
                s.clock,
                s.flash,
                s.arcs.clone(),
                s.lamp.clone(),
                s.spent,
                s.cooldown,
                expose,
            )
        };
        if old_flash > 0. {
            if let Some(mut arcs) = arcs {
                arcs.set_visible(flash > 0. && clock % 0.10 < 0.07);
                let mut r = arcs.get_rotation();
                r.y = ((clock * 20.) as i64 % 4) as f32 * std::f32::consts::PI * 0.5;
                arcs.set_rotation(r);
            }
        }
        if let Some(mut lamp) = lamp {
            lamp.set_visible(!spent && cooldown <= 0.);
        }
        if expose {
            Self::expose_cloud(this.clone());
        }
        if spent {
            return;
        }
        let (near, data) = {
            let mut s = this.bind_mut();
            s.scan -= delta;
            let near = s.scan <= 0.;
            if near {
                s.scan = 0.3;
            }
            (near, s.data.clone())
        };
        let p = this.get_global_position();
        let radius = n(data.get_or_nil("radius"));
        let lure = n(data.get_or_nil("lure"));
        let mut targets = Array::new();
        for mut rat in rats(&this.clone().upcast()) {
            let offset = rat.get_global_position() - p;
            if offset.y.abs() > 0.85 {
                continue;
            }
            let distance = f64::from(offset.length());
            if distance <= radius + 0.25 * n(current_rat_data(&rat).get_or_nil("size")) {
                let accepts = {
                    let s = this.bind();
                    s.accepts(rat.clone())
                };
                if accepts && Self::reachable(this.clone(), rat.clone()) {
                    targets.push(&rat);
                }
            } else if near
                && distance <= lure
                && n(rat.get("held_time")) <= 0.
                && Self::reachable(this.clone(), rat.clone())
            {
                rat.call("lure", &[p.to_variant(), 0.6_f64.to_variant()]);
            }
        }
        if !targets.is_empty() && cooldown <= 0. {
            Self::trigger(this, targets);
        }
    }
}

#[derive(GodotClass)]
#[class(base=Node3D,init)]
pub struct RKTrapKit {
    base: Base<Node3D>,
    #[var]
    stage: Option<Gd<Node3D>>,
    #[var]
    player: Option<Gd<Node3D>>,
    #[var]
    owned: VarArray,
    #[var]
    #[init(val = 3)]
    capacity: i64,
    #[var]
    #[init(val=GString::from("snap"))]
    selected: GString,
    #[var]
    marker: Option<Gd<MeshInstance3D>>,
}
impl RKTrapKit {
    fn ready_to_use(this: &Gd<Self>) -> bool {
        let player = this.bind().player.clone();
        this.can_process()
            && player
                .as_ref()
                .is_some_and(|p| p.is_instance_valid() && flag(p.get("enabled")))
    }
    fn player(this: &Gd<Self>) -> Option<Gd<Node3D>> {
        let player = this.bind().player.clone();
        player.filter(|p| p.is_instance_valid())
    }
    fn stage(this: &Gd<Self>) -> Option<Gd<Node3D>> {
        let stage = this.bind().stage.clone();
        stage.filter(|p| p.is_instance_valid())
    }
    fn camera(player: &Gd<Node3D>) -> Option<Gd<Camera3D>> {
        player
            .get("camera")
            .try_to::<Gd<Camera3D>>()
            .ok()
            .filter(|c| c.is_instance_valid())
    }
    fn inform(this: &mut Gd<Self>, text: String) {
        this.emit_signal("notice", &[text.to_variant()]);
    }
}
#[godot_api]
impl RKTrapKit {
    #[signal]
    fn changed();
    #[signal]
    fn notice(text: GString);
    #[func(gd_self)]
    fn setup(
        mut this: Gd<Self>,
        house: Gd<Node3D>,
        who: Gd<Node3D>,
        traps: godot::builtin::AnyArray,
        equipped: GString,
        slots: i64,
    ) {
        let mut owned = VarArray::new();
        for value in traps.iter_shared() {
            owned.push(&value);
        }
        let selected = if owned.contains(&equipped.to_variant()) {
            equipped
        } else {
            "snap".into()
        };
        let mut marker = MeshInstance3D::new_alloc();
        let mut mesh = TorusMesh::new_gd();
        mesh.set_inner_radius(0.26);
        mesh.set_outer_radius(0.29);
        marker.set_mesh(&mesh);
        let mut scale = marker.get_scale();
        scale.y = 0.2;
        marker.set_scale(scale);
        marker.set_cast_shadows_setting(ShadowCastingSetting::OFF);
        this.add_child(&marker);
        let mut s = this.bind_mut();
        s.stage = Some(house);
        s.player = Some(who);
        s.owned = owned;
        s.selected = selected;
        s.capacity = slots;
        s.marker = Some(marker);
    }
    #[func(gd_self)]
    fn placed(this: Gd<Self>) -> Array<Gd<RKTrap>> {
        this.get_children()
            .iter_shared()
            .filter_map(|n| n.try_cast::<RKTrap>().ok())
            .filter(|t| !t.is_queued_for_deletion())
            .collect()
    }
    #[func(gd_self)]
    fn in_bag(this: Gd<Self>) -> i64 {
        let capacity = this.bind().capacity;
        capacity - Self::placed(this).len() as i64
    }
    #[func(gd_self)]
    fn summary(this: Gd<Self>) -> GString {
        let (selected, capacity) = {
            let s = this.bind();
            (s.selected.clone(), s.capacity)
        };
        GString::from(&format!(
            "{}\nTrampas en la mochila {}/{}",
            trap_name(&selected),
            Self::in_bag(this),
            capacity
        ))
    }
    #[func(gd_self)]
    fn focused_trap(this: Gd<Self>) -> Option<Gd<RKTrap>> {
        let player = Self::player(&this)?;
        let aim = Self::target_point(this.clone());
        let mut best = None;
        let mut best_distance = 0.65_f32;
        for trap in Self::placed(this.clone()).iter_shared() {
            let mut flat = trap.get_global_position() - aim;
            flat.y = 0.;
            let mut feet = trap.get_global_position() - player.get_global_position();
            feet.y = 0.;
            let distance = flat.length().min(feet.length());
            if (trap.get_global_position().y - player.get_global_position().y).abs() < 1.25
                && distance < best_distance
                && Self::reachable(this.clone(), trap.get_global_position())
            {
                best = Some(trap);
                best_distance = distance;
            }
        }
        best
    }
    #[func(gd_self)]
    fn reachable(this: Gd<Self>, point: Vector3) -> bool {
        let Some(player) = Self::player(&this) else {
            return false;
        };
        ray_clear(
            &this.upcast(),
            player.get_global_position() + Vector3::UP * 0.5,
            point + Vector3::UP * 0.2,
        )
    }
    #[func(gd_self)]
    fn target_point(this: Gd<Self>) -> Vector3 {
        let (Some(player), Some(mut stage)) = (Self::player(&this), Self::stage(&this)) else {
            return Vector3::INF;
        };
        let origin = player.get_global_position();
        let forward = -player.get_global_basis().col_c();
        let mut point = origin + forward * 1.5;
        if let Some(camera) = Self::camera(&player) {
            let look = -camera.get_global_basis().col_c();
            if look.y < -0.2 {
                let start = camera.get_global_position();
                let hit = start + look * ((start.y - origin.y) / -look.y);
                let mut flat = hit - origin;
                flat.y = 0.;
                if (0.7..=2.8).contains(&flat.length()) {
                    point = hit;
                }
            }
        }
        stage
            .call(
                "ground_support",
                &[
                    point.to_variant(),
                    origin.y.to_variant(),
                    origin.to_variant(),
                ],
            )
            .to::<Vector3>()
    }
    #[func(gd_self)]
    fn can_place_at(this: Gd<Self>, point: Vector3) -> bool {
        let (Some(player), Some(mut stage)) = (Self::player(&this), Self::stage(&this)) else {
            return false;
        };
        if !point.is_finite()
            || (point.y - player.get_global_position().y).abs() > 1.25
            || !flag(stage.call(
                "clear_floor_item",
                &[point.to_variant(), 0.24_f64.to_variant()],
            ))
            || !Self::reachable(this.clone(), point)
        {
            return false;
        }
        !Self::placed(this)
            .iter_shared()
            .any(|trap| trap.get_global_position().distance_to(point) < 0.7)
    }
    #[func(gd_self,rename=use)]
    fn use_trap(this: Gd<Self>) -> bool {
        if !Self::ready_to_use(&this) {
            return false;
        }
        if let Some(trap) = Self::focused_trap(this.clone()) {
            Self::pick_up(this, trap)
        } else {
            Self::place(this)
        }
    }
    #[func(gd_self)]
    fn pick_up(mut this: Gd<Self>, mut trap: Gd<RKTrap>) -> bool {
        if trap.bind().cloud_remaining > 0. {
            return false;
        }
        let kind = trap.bind().kind.clone();
        this.remove_child(&trap);
        trap.queue_free();
        Self::inform(&mut this, format!("{} retirada", trap_name(&kind)));
        this.emit_signal("changed", &[]);
        true
    }
    #[func(gd_self)]
    fn place(mut this: Gd<Self>) -> bool {
        if !Self::ready_to_use(&this) {
            return false;
        }
        if Self::in_bag(this.clone()) <= 0 {
            Self::inform(
                &mut this,
                "Mochila vacía: retira una trampa o compra más en la tienda".into(),
            );
            return false;
        }
        let point = Self::target_point(this.clone());
        if !Self::can_place_at(this.clone(), point) {
            Self::inform(&mut this, "Aquí no cabe la trampa".into());
            return false;
        }
        let Some(player) = Self::player(&this) else {
            return false;
        };
        let selected = this.bind().selected.clone();
        let mut trap = RKTrap::new_alloc();
        this.add_child(&trap);
        trap.set_global_position(point);
        let mut rotation = trap.get_rotation();
        rotation.y = player.get_rotation().y;
        trap.set_rotation(rotation);
        RKTrap::setup(trap.clone(), selected.clone());
        trap.connect("state_changed", &this.callable("trap_changed"));
        RKTrap::play_sound(trap, "place".into());
        Self::inform(&mut this, format!("{} colocada", trap_name(&selected)));
        this.emit_signal("changed", &[]);
        true
    }
    #[func(gd_self)]
    fn trap_changed(mut this: Gd<Self>) {
        this.emit_signal("changed", &[]);
    }
    #[func(gd_self)]
    fn cycle(mut this: Gd<Self>) {
        if !Self::ready_to_use(&this) {
            return;
        }
        let (selected, count) = {
            let mut s = this.bind_mut();
            let count = s.owned.len();
            if count == 0 {
                return;
            }
            let old = s
                .owned
                .find(&s.selected.to_variant(), None)
                .map_or(0, |idx| (idx + 1) % count);
            s.selected = s.owned.get(old).unwrap_or_default().to::<GString>();
            (s.selected.clone(), count)
        };
        Self::inform(
            &mut this,
            if count > 1 {
                format!("Trampa: {}", trap_name(&selected))
            } else {
                "Compra más trampas en la tienda".into()
            },
        );
        this.emit_signal("changed", &[]);
    }
}
#[godot_api]
impl INode3D for RKTrapKit {
    #[func(gd_self)]
    fn physics_process(this: Gd<Self>, _delta: f64) {
        let marker = this.bind().marker.clone();
        let Some(mut marker) = marker.filter(|n| n.is_instance_valid()) else {
            return;
        };
        let Some(player) = Self::player(&this) else {
            marker.hide();
            return;
        };
        if !flag(player.get("enabled")) {
            marker.hide();
            return;
        }
        let trap = Self::focused_trap(this.clone());
        let looking =
            Self::camera(&player).is_some_and(|c| (-c.get_global_basis().col_c()).y < -0.35);
        marker.set_visible(trap.is_some() || (looking && Self::in_bag(this.clone()) > 0));
        if !marker.is_visible() {
            return;
        }
        let mut color = Color::from_rgb(0.96, 0.76, 0.28);
        if let Some(trap) = trap {
            marker.set_global_position(trap.get_global_position() + Vector3::UP * 0.03);
        } else {
            let point = Self::target_point(this.clone());
            if !point.is_finite() {
                marker.hide();
                return;
            }
            marker.set_global_position(point + Vector3::UP * 0.02);
            color = if Self::can_place_at(this, point) {
                Color::from_rgb(0.35, 0.85, 0.45)
            } else {
                Color::from_rgb(0.90, 0.25, 0.20)
            };
        }
        let mat = script("res://scripts/visuals.gd")
            .call(
                "material",
                &[
                    color.to_variant(),
                    0.8_f64.to_variant(),
                    0.8_f64.to_variant(),
                ],
            )
            .to::<Gd<StandardMaterial3D>>();
        marker.set_material_override(&mat);
    }
}
