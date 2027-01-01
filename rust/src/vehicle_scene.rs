//! Native pickup scene and camera lifecycle. The existing Rust contract
//! state remains authoritative; Godot executes actual transforms/collisions.
use crate::RKRustVehicle;
use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use godot::classes::{
    BoxShape3D, Camera3D, CollisionShape3D, CylinderMesh, Engine, INode3D, Label3D, MeshInstance3D, Node,
    Node3D, PackedScene, PhysicsRayQueryParameters3D, ResourceLoader, SceneTree, Script, SphereMesh,
    StandardMaterial3D, StaticBody3D, Window,
};
use godot::prelude::*;
const PARK: Vector3 = Vector3::new(0., 0.075, 18.5);
const ENTRY: Vector3 = Vector3::new(-24., 0.075, 18.5);
const EXIT: Vector3 = Vector3::new(27., 0.075, 18.5);
const YAW: f32 = -std::f32::consts::PI / 2.;
const CAB_SEAT: Vector3 = Vector3::new(-0.47, 1.78, -0.02);
const LOAD_MARK: Vector3 = Vector3::new(-1.25, 0., 2.50);
const BOARD_MARK: Vector3 = Vector3::new(-1.45, 0., -0.38);
const REACH: f32 = 1.55;
const MODEL_PATH: &str = "res://assets/vehicles/rk_extraction_pickup.glb";
const MODEL_CACHE_KEY: &str = "rk_extraction_pickup_model_cache";
fn model_cache_root() -> Option<Gd<Window>> {
    Engine::singleton().get_main_loop().and_then(|m| m.try_cast::<SceneTree>().ok()).and_then(|t| t.get_root())
}

fn script(path: &str) -> Gd<Script> {
    ResourceLoader::singleton()
        .load(path)
        .expect("RK asset script")
        .cast()
}
fn num(v: Variant) -> f64 {
    v.try_to::<f64>()
        .or_else(|_| v.try_to::<i64>().map(|n| n as f64))
        .unwrap_or(0.)
}
fn int(v: Variant) -> i64 {
    v.try_to::<i64>().unwrap_or_else(|_| num(v) as i64)
}
fn profile(this: &Gd<Node3D>) -> Gd<Node> {
    this.get_tree()
        .get_root()
        .and_then(|r| r.get_node_or_null("Profile"))
        .expect("Profile")
}
fn camera_of(p: &Gd<Node3D>) -> Gd<Camera3D> {
    p.get("camera").to::<Gd<Camera3D>>()
}
fn ease(t: f64) -> f64 {
    t * t * (3. - 2. * t)
}
fn shape(root: &Gd<Node3D>, pos: Vector3, size: Vector3, color: Color) {
    crate::visuals_native::visual_object().call(
        "shape",
        &[
            root.to_variant(),
            "box".to_variant(),
            pos.to_variant(),
            size.to_variant(),
            color.to_variant(),
        ],
    );
}
fn add_box(body: &mut Gd<StaticBody3D>, at: Vector3, dimensions: Vector3) {
    let mut col = CollisionShape3D::new_alloc();
    let mut box_shape = BoxShape3D::new_gd();
    box_shape.set_size(dimensions);
    col.set_shape(&box_shape);
    col.set_position(at);
    body.add_child(&col);
}
#[allow(dead_code)] // Getter-only properties are registered with Godot.
#[derive(GodotClass)]
#[class(base=Node3D,init)]
pub struct RKExtractionVehicle {
    base: Base<Node3D>,
    #[init(val=RKRustVehicle::new_gd())]
    native_vehicle: Gd<RKRustVehicle>,
    #[var(get=get_state,no_set)]
    state: GString,
    #[var]
    player: Option<Gd<Node3D>>,
    #[var]
    house: Option<Gd<Node3D>>,
    #[var]
    truck: Option<Gd<Node3D>>,
    #[var]
    model: Option<Gd<Node3D>>,
    #[var]
    cargo: Option<Gd<Node3D>>,
    #[var]
    collision: Option<Gd<StaticBody3D>>,
    #[var]
    throw_collision: Option<Gd<StaticBody3D>>,
    #[var]
    camera: Option<Gd<Camera3D>>,
    #[var]
    wheels: Array<Gd<Node3D>>,
    #[var(get=get_loaded,no_set)]
    loaded_bags: i64,
    #[var(get=get_capacity,set=set_capacity)]
    cargo_capacity: i64,
    #[var]
    #[init(val = 1)]
    truck_level: i64,
    #[var(get=get_progress,no_set)]
    progress: f64,
    #[var(get=get_boarding,no_set)]
    boarding_progress: f64,
    #[var]
    boarding_from: Transform3D,
    #[var(get=get_depart_queued,no_set)]
    depart_queued: bool,
    #[var(get=get_arrived_emitted,no_set)]
    arrived_emitted: bool,
    #[var(get=get_departed_emitted,no_set)]
    departed_emitted: bool,
    #[var]
    old_position: Vector3,
    #[var]
    spin: f64,
    #[var]
    bag_material: Option<Gd<StandardMaterial3D>>,
    #[var]
    tie_material: Option<Gd<StandardMaterial3D>>,
}
impl RKExtractionVehicle {
    fn elements(this: &Gd<Self>) -> Option<(Gd<Node3D>, Gd<Node3D>, Gd<Camera3D>)> {
        let s = this.bind();
        Some((s.truck.clone()?, s.player.clone()?, s.camera.clone()?))
    }
    fn query(this: &Gd<Self>, view: &Gd<Camera3D>, reach: f32) -> Option<VarDictionary> {
        let player = this.bind().player.clone()?;
        let rid = player.clone().call("get_rid", &[]).to::<Rid>();
        let mut exclude = Array::new();
        exclude.push(rid);
        let start = view.get_global_position();
        let query = PhysicsRayQueryParameters3D::create_ex(
            start,
            start - view.get_global_basis().col_c() * reach,
        )
        .collision_mask(1)
        .exclude(&exclude)
        .done()?;
        this.get_world_3d()?
            .get_direct_space_state()
            .map(|mut s| s.intersect_ray(&query))
    }
    fn hit_local(this: &Gd<Self>, view: &Gd<Camera3D>, reach: f32) -> Option<Vector3> {
        let hit = Self::query(this, view, reach)?;
        let (truck, collision) = {
            let s = this.bind();
            (s.truck.clone()?, s.collision.clone()?)
        };
        let collider = hit
            .get_or_nil("collider")
            .try_to::<Gd<StaticBody3D>>()
            .ok()?;
        if collider.instance_id() != collision.instance_id() {
            return None;
        }
        Some(truck.to_local(hit.get_or_nil("position").to::<Vector3>()))
    }
}
#[godot_api]
impl RKExtractionVehicle {
    #[signal]
    fn arrived();
    #[signal]
    fn departed();
    #[signal]
    fn driver_ready();
    #[func]
    fn get_state(&self) -> GString {
        self.native_vehicle.bind().get_state()
    }
    #[func]
    fn get_loaded(&self) -> i64 {
        self.native_vehicle.bind().get_loaded_bags()
    }
    #[func]
    fn get_capacity(&self) -> i64 {
        self.native_vehicle.bind().get_capacity()
    }
    #[func]
    fn set_capacity(&mut self, value: i64) {
        self.native_vehicle.bind_mut().set_capacity(value);
    }
    #[func]
    fn get_progress(&self) -> f64 {
        self.native_vehicle.bind().get_progress()
    }
    #[func]
    fn get_boarding(&self) -> f64 {
        self.native_vehicle.bind().get_boarding()
    }
    #[func]
    fn get_depart_queued(&self) -> bool {
        self.native_vehicle.bind().get_depart_queued()
    }
    #[func]
    fn get_arrived_emitted(&self) -> bool {
        self.native_vehicle.bind().get_arrived_emitted()
    }
    #[func]
    fn get_departed_emitted(&self) -> bool {
        self.native_vehicle.bind().get_departed_emitted()
    }
    #[func]
    fn park() -> Vector3 {
        PARK
    }
    #[func]
    fn entry() -> Vector3 {
        ENTRY
    }
    #[func]
    fn exit_position() -> Vector3 {
        EXIT
    }
    #[func]
    fn cab_seat() -> Vector3 {
        CAB_SEAT
    }
    // A native static accessor preserves the former script's lazy static scene
    // cache. Root metadata owns a strong reference for the lifetime of the game.
    #[func]
    fn model_cache() -> Option<Gd<PackedScene>> {
        model_cache_root().and_then(|r| {
            if !r.has_meta(MODEL_CACHE_KEY) { return None; }
            r.get_meta(MODEL_CACHE_KEY).try_to::<Gd<PackedScene>>().ok()
        }).filter(|scene| scene.is_instance_valid())
    }
    #[func(gd_self)]
    fn configure(mut this: Gd<Self>, stage: Gd<Node3D>, player: Gd<Node3D>) {
        let initial = {
            let s = this.bind();
            s.get_state().to_string() == "idle" && s.truck.is_none()
        };
        assert!(initial);
        this.set_name("ExtractionVehicle");
        let mut truck = Node3D::new_alloc();
        truck.set_name("RKPickup");
        this.add_child(&truck);
        truck.set_rotation(Vector3::new(0., YAW, 0.));
        let scene = Self::model_cache().unwrap_or_else(|| {
            let scene = ResourceLoader::singleton().load(MODEL_PATH).expect("pickup model").cast::<PackedScene>();
            if let Some(mut root) = model_cache_root() { root.set_meta(MODEL_CACHE_KEY, &scene.to_variant()); }
            scene
        });
        let mut model = scene
            .instantiate()
            .expect("pickup instance")
            .cast::<Node3D>();
        model.set_name("PickupModel");
        truck.add_child(&model);
        let mut wheels = Array::new();
        for part in ["Wheel_FL", "Wheel_FR", "Wheel_BL", "Wheel_BR"] {
            if let Some(n) = model
                .find_child_ex(part)
                .recursive(true)
                .owned(false)
                .done()
                .and_then(|n| n.try_cast::<Node3D>().ok())
            {
                wheels.push(&n);
            }
        }
        let mut cargo = Node3D::new_alloc();
        cargo.set_name("CargoBags");
        truck.add_child(&cargo);
        let mut profile = profile(&this.clone().upcast());
        let level = int(profile.call("equipment_level", &["truck".to_variant()]));
        let cap = int(profile.call("equipment_value", &["truck".to_variant()]));
        {
            let mut s = this.bind_mut();
            s.house = Some(stage);
            s.player = Some(player);
            s.truck = Some(truck.clone());
            s.model = Some(model);
            s.wheels = wheels;
            s.cargo = Some(cargo);
            s.truck_level = level;
            s.set_capacity(cap);
        }
        Self::build_capacity_upgrade(this.clone());
        let mut collision = StaticBody3D::new_alloc();
        collision.set_name("ParkedPickupCollider");
        collision.set_collision_layer(0);
        collision.set_collision_mask(0);
        truck.add_child(&collision);
        add_box(
            &mut collision,
            Vector3::UP * 1.085,
            Vector3::new(2.13, 2.17, 5.45),
        );
        let mut throw_collision = StaticBody3D::new_alloc();
        throw_collision.set_collision_layer(0);
        throw_collision.set_collision_mask(0);
        truck.add_child(&throw_collision);
        for (at, size) in [
            (Vector3::new(0., 0.94, 1.46), Vector3::new(2.02, 0.18, 2.45)),
            (
                Vector3::new(-0.97, 1.36, 1.46),
                Vector3::new(0.17, 0.69, 2.45),
            ),
            (
                Vector3::new(0.97, 1.36, 1.46),
                Vector3::new(0.17, 0.69, 2.45),
            ),
            (Vector3::new(0., 1.36, 2.61), Vector3::new(2.02, 0.69, 0.18)),
            (
                Vector3::new(0., 1.10, -1.20),
                Vector3::new(2.13, 2.20, 3.12),
            ),
        ] {
            add_box(&mut throw_collision, at, size);
        }
        let mut camera = Camera3D::new_alloc();
        camera.set_name("ExtractionCamera");
        camera.set_fov(67.);
        camera.set_near(0.065);
        this.add_child(&camera);
        truck.set_global_position(ENTRY);
        this.set_process(false);
        let mut s = this.bind_mut();
        s.collision = Some(collision);
        s.throw_collision = Some(throw_collision);
        s.camera = Some(camera);
        s.old_position = ENTRY;
    }
    #[func(gd_self)]
    fn build_capacity_upgrade(this: Gd<Self>) {
        let (level, cap, truck) = {
            let s = this.bind();
            (s.truck_level, s.get_capacity(), s.truck.clone())
        };
        if level <= 1 {
            return;
        }
        let Some(mut truck) = truck else {
            return;
        };
        let mut frame = Node3D::new_alloc();
        frame.set_name("CargoUpgrade");
        truck.add_child(&frame);
        let steel = Color::from_rgb(0.16, 0.22, 0.25);
        let trim = Color::from_rgb(0.93, 0.65, 0.15);
        let h = 0.13 + 0.075 * (level - 1) as f32;
        for x in [-0.92, 0.92] {
            shape(
                &frame,
                Vector3::new(x, 1.56 + h * 0.5, 1.60),
                Vector3::new(0.085, h, 2.12),
                steel,
            );
            shape(
                &frame,
                Vector3::new(x, 1.58 + h, 1.60),
                Vector3::new(0.13, 0.065, 2.22),
                trim,
            );
            for z in [0.65, 1.62, 2.55] {
                shape(
                    &frame,
                    Vector3::new(x, 1.52 + h * 0.45, z),
                    Vector3::new(0.14, h + 0.13, 0.11),
                    steel,
                );
            }
        }
        let mut plate = Label3D::new_alloc();
        plate.set_text(&GString::from(&format!("RK · {} BOLSAS", cap)));
        plate.set_font_size(28);
        plate.set_pixel_size(0.0045);
        plate.set_modulate(Color::from_rgb(0.98, 0.81, 0.38));
        plate.set_position(Vector3::new(0., 1.36, 2.73));
        frame.add_child(&plate);
        for mesh in frame
            .find_children_ex("*")
            .type_("MeshInstance3D")
            .recursive(true)
            .owned(false)
            .done()
            .iter_shared()
        {
            if let Ok(mut m) = mesh.try_cast::<MeshInstance3D>() {
                m.set_cast_shadows_setting(ShadowCastingSetting::OFF);
            }
        }
    }
    #[func]
    fn free_bags(&self) -> i64 {
        self.native_vehicle.bind().free_bags()
    }
    #[func(gd_self)]
    fn aimed_zone(this: Gd<Self>, view: Gd<Camera3D>) -> GString {
        if this.bind().get_state().to_string() != "parked" {
            return "".into();
        }
        let Some(p) = Self::hit_local(&this, &view, 3.2) else {
            return "".into();
        };
        if p.z > 0.45 {
            "cargo".into()
        } else if p.x < -0.8 && (-1.65..=0.45).contains(&p.z) {
            "board".into()
        } else {
            "".into()
        }
    }
    #[func(gd_self)]
    fn aimed_cargo_target(this: Gd<Self>, view: Gd<Camera3D>, strength: f64) -> Vector3 {
        if this.bind().get_state().to_string() != "parked" {
            return Vector3::INF;
        }
        let Some(local) = Self::hit_local(&this, &view, (strength * 1.25) as f32) else {
            return Vector3::INF;
        };
        if local.z < 0.45 {
            return Vector3::INF;
        }
        this.bind().truck.as_ref().map_or(Vector3::INF, |t| {
            t.to_global(Vector3::new(0., 1.38, local.z.clamp(1.25, 1.55)))
        })
    }
    #[func]
    fn accepts_thrown(&self, point: Vector3, velocity: Vector3) -> bool {
        self.truck.as_ref().is_some_and(|t| {
            self.native_vehicle
                .bind()
                .accepts_bag_point(t.to_local(point), f64::from(velocity.y))
        })
    }
    #[func]
    fn accepts_thrown_segment(&self, previous: Vector3, point: Vector3, velocity: Vector3) -> bool {
        self.truck.as_ref().is_some_and(|t| {
            self.native_vehicle.bind().accepts_bag_segment(
                t.to_local(previous),
                t.to_local(point),
                f64::from(velocity.y),
            )
        })
    }
    #[func(gd_self)]
    fn begin_arrival(mut this: Gd<Self>) -> bool {
        let Some((_, mut player, mut camera)) = Self::elements(&this) else {
            return false;
        };
        let mut native = this.bind().native_vehicle.clone();
        if !native.bind_mut().begin_arrival() {
            return false;
        }
        player.call("suspend", &[]);
        camera.make_current();
        Self::follow_arrival(this.clone(), 0.);
        this.set_process(true);
        true
    }
    fn near(&self, from: Vector3, marker: Vector3) -> bool {
        self.truck.as_ref().is_some_and(|t| {
            let at = t.to_global(marker);
            Vector2::new(from.x - at.x, from.z - at.z).length() <= REACH
                && (from.y - at.y).abs() < 1.8
        })
    }
    #[func]
    fn can_load(&self, from: Vector3) -> bool {
        self.get_state().to_string() == "parked" && self.near(from, LOAD_MARK)
    }
    #[func]
    fn can_board(&self, from: Vector3) -> bool {
        self.get_state().to_string() == "parked" && self.near(from, BOARD_MARK)
    }
    #[func]
    fn load_position(&self) -> Vector3 {
        self.truck
            .as_ref()
            .map_or(Vector3::INF, |t| t.to_global(LOAD_MARK))
    }
    #[func]
    fn board_position(&self) -> Vector3 {
        self.truck
            .as_ref()
            .map_or(Vector3::INF, |t| t.to_global(BOARD_MARK))
    }
    #[func]
    fn helper_parking_position(&self, role: GString, #[opt(default = 0)] slot: i64) -> Vector3 {
        let p = self
            .truck
            .as_ref()
            .map_or(PARK, |t| t.get_global_position());
        let role = role.to_string();
        let row = if role == "transport" {
            -3.70
        } else if role == "collector" {
            -2.10
        } else {
            -0.50
        };
        p + if slot == 0 {
            Vector3::new(5.20, 0., row)
        } else if slot == 1 {
            Vector3::new(-5.20, 0., row)
        } else if role == "transport" {
            Vector3::new(5.20, 0., 1.10)
        } else if role == "collector" {
            Vector3::new(-5.20, 0., 1.10)
        } else {
            Vector3::new(0., 0., 1.90)
        }
    }
    #[func]
    fn helper_spawn_position(&self, role: GString, slot: i64) -> Vector3 {
        let name = role.to_string();
        if slot == 0 {
            return self.load_position()
                + if name == "transport" {
                    Vector3::new(-0.65, 0.12, -0.55)
                } else if name == "collector" {
                    Vector3::new(0.65, 0.12, -0.55)
                } else {
                    Vector3::new(-0.65, 0.12, 0.70)
                };
        }
        let spot = self.helper_parking_position(role, slot);
        spot + if spot.x.abs() > 1. {
            Vector3::new(-spot.x.signum() * 1.1, 0.10, 0.)
        } else {
            Vector3::new(3.6, 0.10, 0.)
        }
    }
    #[func(gd_self)]
    fn board(mut this: Gd<Self>, mut p: Gd<Node3D>) -> bool {
        let Some((_, player, mut camera)) = Self::elements(&this) else {
            return false;
        };
        if p.instance_id() != player.instance_id()
            || !this.bind().can_board(p.get_global_position())
        {
            return false;
        }
        let mut native = this.bind().native_vehicle.clone();
        if !native.bind_mut().begin_board() {
            return false;
        }
        p.call("suspend", &[]);
        let source = camera_of(&p);
        let from = source.get_global_transform();
        this.bind_mut().boarding_from = from;
        camera.set_global_transform(from);
        camera.set_fov(source.get_fov());
        camera.make_current();
        this.set_process(true);
        true
    }
    #[func(gd_self)]
    fn begin_departure(this: Gd<Self>) -> bool {
        let mut native = this.bind().native_vehicle.clone();
        let decision = native.bind_mut().request_departure();
        if decision == 0 {
            return false;
        }
        if decision == 2 {
            Self::start_departure(this);
        }
        true
    }
    #[func(gd_self)]
    fn start_departure(mut this: Gd<Self>) {
        let (col, throw, camera) = {
            let s = this.bind();
            (
                s.collision.clone(),
                s.throw_collision.clone(),
                s.camera.clone(),
            )
        };
        if let Some(mut c) = col {
            c.set_collision_layer(0);
        }
        if let Some(mut c) = throw {
            c.set_collision_layer(0);
        }
        if let Some(mut c) = camera {
            c.set_fov(67.);
        }
        Self::follow_departure(this.clone(), 0.);
        this.set_process(true);
    }
    #[func(gd_self)]
    fn add_cargo(this: Gd<Self>, count: i64) -> bool {
        let mut native = this.bind().native_vehicle.clone();
        if !native.bind_mut().add_cargo(count) {
            return false;
        }
        let loaded = native.bind().get_loaded_bags().min(12);
        let cargo = this.bind().cargo.clone();
        let Some(cargo) = cargo else {
            return false;
        };
        while i64::from(cargo.get_child_count()) < loaded {
            Self::make_bag(this.clone(), i64::from(cargo.get_child_count()));
        }
        true
    }
    #[func(gd_self)]
    fn make_bag(mut this: Gd<Self>, index: i64) {
        let (material, tie, mut cargo) = {
            let mut s = this.bind_mut();
            if s.bag_material.is_none() {
                let mut b = StandardMaterial3D::new_gd();
                b.set_albedo(Color::from_rgb(0.12, 0.15, 0.14));
                b.set_roughness(0.88);
                let mut t = StandardMaterial3D::new_gd();
                t.set_albedo(Color::from_rgb(0.86, 0.65, 0.25));
                t.set_roughness(0.78);
                s.bag_material = Some(b);
                s.tie_material = Some(t);
            }
            (
                s.bag_material.clone().unwrap(),
                s.tie_material.clone().unwrap(),
                s.cargo.clone().expect("cargo node"),
            )
        };
        let mut bag = Node3D::new_alloc();
        bag.set_name(&GString::from(&format!("CargoBag{:02}", index)));
        let slot = index % 6;
        let tier = index / 6;
        bag.set_position(Vector3::new(
            -0.43 + (slot % 2) as f32 * 0.86,
            1.23 + tier as f32 * 0.30,
            0.69 + (slot / 2) as f32 * 0.55,
        ));
        bag.set_rotation(Vector3::new(0., 0.39 * index as f32, 0.));
        cargo.add_child(&bag);
        let mut mesh = MeshInstance3D::new_alloc();
        let mut sphere = SphereMesh::new_gd();
        sphere.set_radius(0.29);
        sphere.set_height(0.43);
        sphere.set_radial_segments(9);
        sphere.set_rings(5);
        mesh.set_mesh(&sphere);
        mesh.set_material_override(&material);
        mesh.set_scale(Vector3::new(1.08, 0.88, 0.92));
        bag.add_child(&mesh);
        let mut knot = MeshInstance3D::new_alloc();
        let mut cap = CylinderMesh::new_gd();
        cap.set_top_radius(0.065);
        cap.set_bottom_radius(0.075);
        cap.set_height(0.08);
        cap.set_radial_segments(8);
        knot.set_mesh(&cap);
        knot.set_material_override(&tie);
        knot.set_position(Vector3::new(0.04, 0.22, 0.));
        bag.add_child(&knot);
    }
    #[func(gd_self)]
    fn pose_truck(mut this: Gd<Self>, pos: Vector3) {
        let (truck, wheels, spin) = {
            let mut s = this.bind_mut();
            let distance = pos.distance_to(s.old_position);
            s.spin -= f64::from(distance) / 0.47;
            s.old_position = pos;
            (s.truck.clone(), s.wheels.clone(), s.spin)
        };
        for mut wheel in wheels.iter_shared() {
            let mut r = wheel.get_rotation();
            r.x = spin as f32;
            wheel.set_rotation(r);
        }
        if let Some(mut truck) = truck {
            truck.set_global_position(pos);
        }
    }
    #[func(gd_self)]
    fn follow_arrival(this: Gd<Self>, t: f64) {
        let Some((truck, _, mut camera)) = Self::elements(&this) else {
            return;
        };
        let p = truck.get_global_position();
        camera.set_global_position(
            p + Vector3::new((6.1 - 9. * t) as f32, (2.9 - 0.42 * t) as f32, -6.5),
        );
        camera
            .look_at_ex(p + Vector3::UP * 1.08)
            .up(Vector3::UP)
            .done();
    }
    #[func(gd_self)]
    fn follow_departure(this: Gd<Self>, t: f64) {
        let Some((truck, _, mut camera)) = Self::elements(&this) else {
            return;
        };
        let p = truck.get_global_position();
        let moving = p + Vector3::new(-5.6, 2.7, -5.6);
        let parked = PARK + Vector3::new(-2.4, 3.4, -7.5);
        let smooth = ease(((t - 0.35) / (0.82 - 0.35)).clamp(0., 1.)) as f32;
        camera.set_global_position(moving.lerp(parked, smooth));
        camera
            .look_at_ex(p + Vector3::UP * 1.05)
            .up(Vector3::UP)
            .done();
    }
}
#[godot_api]
impl INode3D for RKExtractionVehicle {
    #[func(gd_self)]
    fn process(mut this: Gd<Self>, delta: f64) {
        let mut native = this.bind().native_vehicle.clone();
        let phase = native.bind().get_state().to_string();
        let event = native.bind_mut().tick(delta);
        let progress = native.bind().get_progress();
        let Some((truck, mut player, mut camera)) = Self::elements(&this) else {
            return;
        };
        match phase.as_str() {
            "arrival" => {
                Self::pose_truck(
                    this.clone(),
                    ENTRY.lerp(PARK, (1. - (1. - progress).powi(2)) as f32),
                );
                Self::follow_arrival(this.clone(), progress);
                if event == 1 {
                    let (collision, throw) = {
                        let s = this.bind();
                        (s.collision.clone(), s.throw_collision.clone())
                    };
                    if let Some(mut c) = collision {
                        c.set_collision_layer(1);
                    }
                    if let Some(mut c) = throw {
                        c.set_collision_layer(64);
                    }
                    player.set_global_position(Vector3::new(0.65, 0.10, 16.05));
                    let mut r = player.get_rotation();
                    r.y = 0.;
                    player.set_rotation(r);
                    player.set("pitch", &(-0.10_f64).to_variant());
                    if let Ok(mut pivot) = player.get("pivot").try_to::<Gd<Node3D>>() {
                        let mut r = pivot.get_rotation();
                        r.x = -0.10;
                        pivot.set_rotation(r);
                    }
                    camera_of(&player).make_current();
                    this.set_process(false);
                    this.emit_signal("arrived", &[]);
                }
            }
            "driver" => {
                let seat = Transform3D::new(truck.get_global_basis(), truck.to_global(CAB_SEAT));
                let factor = ease(native.bind().get_boarding() / crate::vehicle::BOARD_SECONDS);
                let from = this.bind().boarding_from;
                camera.set_global_transform(from.interpolate_with(&seat, factor as f32));
                camera.set_fov((80. - 4. * factor) as f32);
                if event == 2 || event == 3 {
                    player.set_global_position(truck.to_global(Vector3::new(-0.47, 1.10, -0.02)));
                    let mut r = player.get_rotation();
                    r.y = YAW;
                    player.set_rotation(r);
                    player.set("collision_layer", &0_i64.to_variant());
                    player.set("collision_mask", &0_i64.to_variant());
                    if event == 3 {
                        Self::start_departure(this.clone());
                    } else {
                        this.set_process(false);
                    }
                    this.emit_signal("driver_ready", &[]);
                }
            }
            "departure" => {
                Self::pose_truck(this.clone(), PARK.lerp(EXIT, progress.powf(1.42) as f32));
                player.set_global_position(truck.to_global(Vector3::new(-0.47, 1.10, -0.02)));
                Self::follow_departure(this.clone(), progress);
                if event == 4 {
                    this.set_process(false);
                    this.emit_signal("departed", &[]);
                }
            }
            _ => {}
        }
    }
}
