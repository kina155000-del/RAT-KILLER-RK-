//! Native animated opaque curtains. Shared scene-owned resources retain the
//! authored rail, 672-triangle pleated textile and woven material.
use godot::classes::base_material_3d::{CullMode, Flags, TextureFilter, TextureParam};
use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use godot::classes::image::Format;
use godot::classes::mesh::PrimitiveType;
use godot::classes::{
    ArrayMesh, CylinderMesh, Engine, Image, ImageTexture, MeshInstance3D, Node3D, ResourceLoader,
    SceneTree, Script, StandardMaterial3D, Window,
};
use godot::prelude::*;
const MOUNT_DEPTH: f32 = 0.39;
const AIM_PLANE: f32 = 0.055;
const OUTER_MARGIN: f32 = 0.085;
const OPEN_PANEL_WIDTH: f32 = 0.30;
const CLOSED_OVERLAP: f32 = 0.018;
const SLIDE_TIME: f64 = 0.82;
fn root() -> Option<Gd<Window>> {
    Engine::singleton()
        .get_main_loop()
        .and_then(|m| m.try_cast::<SceneTree>().ok())
        .and_then(|t| t.get_root())
}
fn cached<T: GodotClass>(key: &str) -> Option<Gd<T>> {
    root()
        .and_then(|r| {
            r.get_meta_ex(key)
                .default(&Variant::nil())
                .done()
                .try_to::<Gd<T>>()
                .ok()
        })
        .filter(|v| v.is_instance_valid())
}
fn cache<T: GodotClass>(key: &str, resource: &Gd<T>) {
    if let Some(mut r) = root() {
        r.set_meta(key, &resource.to_variant());
    }
}
fn fabric_texture() -> Gd<ImageTexture> {
    if let Some(texture) = cached("rk_curtain_weave") {
        return texture;
    }
    let mut image = Image::create_empty(32, 32, false, Format::RGB8).expect("linen image");
    for y in 0..32 {
        for x in 0..32 {
            let mut tone = 0.91
                + 0.055 * (f64::from(x) * std::f64::consts::PI * 0.5).sin()
                + 0.035 * (f64::from(y) * std::f64::consts::PI * 0.5).cos();
            if (x + y) % 2 == 0 {
                tone -= 0.032;
            }
            image.set_pixel(x, y, Color::from_rgb(tone as f32, tone as f32, tone as f32));
        }
    }
    image.generate_mipmaps();
    let tex = ImageTexture::create_from_image(&image).expect("linen texture");
    cache("rk_curtain_weave", &tex);
    tex
}
fn material(color: Color) -> Gd<StandardMaterial3D> {
    let key = format!(
        "rk_curtain_fabric_{:08x}_{:08x}_{:08x}_{:08x}",
        color.r.to_bits(),
        color.g.to_bits(),
        color.b.to_bits(),
        color.a.to_bits()
    );
    if let Some(m) = cached(&key) {
        return m;
    }
    let mut mat = StandardMaterial3D::new_gd();
    mat.set_albedo(color);
    mat.set_texture(TextureParam::ALBEDO, &fabric_texture());
    mat.set_texture_filter(TextureFilter::LINEAR_WITH_MIPMAPS);
    mat.set_cull_mode(CullMode::DISABLED);
    mat.set_flag(Flags::ALBEDO_FROM_VERTEX_COLOR, true);
    mat.set_roughness(0.95);
    cache(&key, &mat);
    mat
}
fn mesh() -> Gd<ArrayMesh> {
    if let Some(m) = cached("rk_curtain_pleated_mesh") {
        return m;
    }
    let columns = 48_i32;
    let rows = [0., 0.018, 0.065, 0.32, 0.66, 0.94, 0.982, 1.];
    let mut vertices = PackedVector3Array::new();
    let mut normals = PackedVector3Array::new();
    let mut colors = PackedColorArray::new();
    let mut uv = PackedVector2Array::new();
    let mut indices = PackedInt32Array::new();
    for (r, &v) in rows.iter().enumerate() {
        for i in 0..=columns {
            let u = f64::from(i) / f64::from(columns);
            let phase = u * std::f64::consts::TAU * 6.;
            let depth = phase.sin() * 0.031 * (0.9 + 0.1 * (v * std::f64::consts::PI).sin());
            let y = v + 0.014 * (1. - v) * (0.5 + 0.5 * phase.cos());
            vertices.push(Vector3::new((u - 0.5) as f32, y as f32, depth as f32));
            let dz = phase.cos()
                * 0.031
                * std::f64::consts::TAU
                * 6.
                * (0.9 + 0.1 * (v * std::f64::consts::PI).sin());
            normals.push(Vector3::new(-dz as f32, 0., 1.).normalized());
            let mut shade = 0.96 + 0.035 * phase.sin();
            if [1, 6].contains(&r) {
                shade *= 0.88;
            }
            if i == 1 || i == columns - 1 {
                shade *= 0.91;
            }
            colors.push(Color::from_rgba(
                shade as f32,
                shade as f32,
                shade as f32,
                1.,
            ));
            uv.push(Vector2::new((u * 13.) as f32, (v * 20.) as f32));
        }
    }
    for r in 0..rows.len() - 1 {
        for i in 0..columns {
            let a = r as i32 * (columns + 1) + i;
            let b = a + columns + 1;
            for index in [a, b, a + 1, a + 1, b, b + 1] {
                indices.push(index);
            }
        }
    }
    let mut arrays = VarArray::new();
    arrays.resize(13, &Variant::nil());
    arrays.set(0, &vertices.to_variant());
    arrays.set(1, &normals.to_variant());
    arrays.set(3, &colors.to_variant());
    arrays.set(4, &uv.to_variant());
    arrays.set(12, &indices.to_variant());
    let mut mesh = ArrayMesh::new_gd();
    mesh.add_surface_from_arrays(PrimitiveType::TRIANGLES, &arrays);
    cache("rk_curtain_pleated_mesh", &mesh);
    mesh
}
fn visuals() -> Gd<Script> {
    ResourceLoader::singleton()
        .load("res://scripts/visuals.gd")
        .expect("visual material")
        .cast()
}
fn shape(
    v: &mut Gd<Script>,
    root: &Gd<Node3D>,
    kind: &str,
    p: Vector3,
    s: Vector3,
    c: Color,
) -> Gd<MeshInstance3D> {
    v.call(
        "shape",
        &[
            root.to_variant(),
            kind.to_variant(),
            p.to_variant(),
            s.to_variant(),
            c.to_variant(),
        ],
    )
    .to::<Gd<MeshInstance3D>>()
}
#[derive(GodotClass)]
#[class(base=Node3D,init)]
pub struct RKCurtain {
    base: Base<Node3D>,
    #[var]
    width: f64,
    #[var]
    height: f64,
    #[var]
    curtain_id: GString,
    #[var]
    #[init(val = true)]
    target_open: bool,
    #[var]
    #[init(val = 1.0)]
    openness: f64,
    #[var]
    panels: Array<Gd<MeshInstance3D>>,
}
impl RKCurtain {
    fn apply_panels(&self) {
        let x = self.openness.clamp(0., 1.);
        let slide = (x * x * (3. - 2. * x)) as f32;
        let w = self.width as f32;
        let h = self.height as f32;
        let closed = w * 0.5 + OUTER_MARGIN + CLOSED_OVERLAP;
        let span = closed + (OPEN_PANEL_WIDTH - closed) * slide;
        let edge = w * 0.5 + OUTER_MARGIN;
        for (i, mut panel) in self.panels.iter_shared().enumerate() {
            let side = if i == 0 { -1. } else { 1. };
            panel.set_scale(Vector3::new(span, h + 0.205, 0.64 + (1. - 0.64) * slide));
            panel.set_position(Vector3::new(
                side * (edge - span * 0.5),
                -0.05,
                if i == 0 { 0. } else { 0.005 },
            ));
        }
    }
}
#[godot_api]
impl RKCurtain {
    #[func]
    fn aim_plane() -> f64 {
        0.055
    }
    #[func]
    fn pleated_mesh() -> Gd<ArrayMesh> {
        mesh()
    }
    #[func]
    fn fabric(color: Color) -> Gd<StandardMaterial3D> {
        material(color)
    }
    #[func(gd_self)]
    fn setup(
        mut this: Gd<Self>,
        id: GString,
        origin: Vector3,
        window_width: f64,
        window_height: f64,
        outward: Vector3,
        quality: i64,
    ) {
        {
            let mut s = this.bind_mut();
            s.curtain_id = id.clone();
            s.width = window_width;
            s.height = window_height;
        }
        this.set_name(&GString::from(&format!("Cortina_{}", id)));
        let w = window_width as f32;
        let h = window_height as f32;
        let inward = -outward;
        this.set_transform(Transform3D::new(
            Basis::from_cols(Vector3::UP.cross(inward), Vector3::UP, inward),
            origin + inward * MOUNT_DEPTH,
        ));
        let mut rail = CylinderMesh::new_gd();
        rail.set_height(w + 0.28);
        rail.set_top_radius(0.024);
        rail.set_bottom_radius(0.024);
        rail.set_radial_segments(12);
        rail.set_rings(1);
        let mut pole = MeshInstance3D::new_alloc();
        pole.set_mesh(&rail);
        pole.set_rotation(Vector3::new(0., 0., std::f32::consts::PI * 0.5));
        pole.set_position(Vector3::UP * (h + 0.155));
        let mut v = visuals();
        let rail_mat = v
            .call(
                "material",
                &[
                    Color::from_rgb(0.28, 0.22, 0.17).to_variant(),
                    0.62_f64.to_variant(),
                ],
            )
            .to::<Gd<StandardMaterial3D>>();
        pole.set_material_override(&rail_mat);
        pole.set_name("Barra");
        pole.set_cast_shadows_setting(ShadowCastingSetting::OFF);
        this.add_child(&pole);
        let parent = this.clone().upcast::<Node3D>();
        let dark = Color::from_rgb(0.28, 0.22, 0.17);
        for side in [-1., 1.] {
            let mut hook = shape(
                &mut v,
                &parent,
                "box",
                Vector3::new(side * (w * 0.5 + 0.06), h + 0.155, -0.085),
                Vector3::new(0.038, 0.048, 0.17),
                dark,
            );
            hook.set_cast_shadows_setting(ShadowCastingSetting::OFF);
            let mut anchor = shape(
                &mut v,
                &parent,
                "box",
                Vector3::new(side * (w * 0.5 + 0.06), h + 0.155, -0.178),
                Vector3::new(0.074, 0.102, 0.026),
                dark,
            );
            anchor.set_cast_shadows_setting(ShadowCastingSetting::OFF);
            let mut finial = shape(
                &mut v,
                &parent,
                "sphere",
                Vector3::new(side * (w * 0.5 + 0.135), h + 0.155, 0.),
                Vector3::new(0.085, 0.085, 0.085),
                Color::from_rgb(0.43, 0.34, 0.24),
            );
            finial.set_cast_shadows_setting(ShadowCastingSetting::OFF);
        }
        let id = id.to_string();
        let color = if id.starts_with("dormitorio") {
            Color::from_rgb(0.42, 0.53, 0.57)
        } else if id.starts_with("invitados") {
            Color::from_rgb(0.54, 0.47, 0.39)
        } else if id.starts_with("cocina") {
            Color::from_rgb(0.53, 0.58, 0.51)
        } else if id.starts_with("lavanderia") || id.starts_with("bodega") {
            Color::from_rgb(0.49, 0.51, 0.46)
        } else {
            Color::from_rgb(0.28, 0.43, 0.42)
        };
        let mut panels = Array::new();
        for name in ["Tela_izquierda", "Tela_derecha"] {
            let mut panel = MeshInstance3D::new_alloc();
            panel.set_name(name);
            panel.set_mesh(&mesh());
            panel.set_material_override(&material(color));
            panel.set_cast_shadows_setting(if quality >= 1 {
                ShadowCastingSetting::DOUBLE_SIDED
            } else {
                ShadowCastingSetting::OFF
            });
            this.add_child(&panel);
            panels.push(&panel);
        }
        this.bind_mut().panels = panels;
        this.bind().apply_panels();
    }
    #[func]
    fn toggle(&mut self) {
        self.target_open = !self.target_open;
    }
    #[func]
    fn update_motion(&mut self, delta: f64) {
        let target = if self.target_open { 1. } else { 0. };
        let d = delta.max(0.) / SLIDE_TIME;
        let next = self.openness + (target - self.openness).clamp(-d, d);
        if (next - self.openness).abs() <= 1e-5 {
            return;
        }
        self.openness = next;
        self.apply_panels();
    }
    #[func]
    fn _apply_panels(&self) {
        self.apply_panels();
    }
    #[func]
    fn exposed_width(&self) -> f64 {
        let span = self
            .panels
            .get(0)
            .map_or(OPEN_PANEL_WIDTH, |p| p.get_scale().x);
        (self.width - 2. * f64::from((span - OUTER_MARGIN).max(0.))).clamp(0., self.width)
    }
    #[func(gd_self)]
    fn aim_distance(
        this: Gd<Self>,
        ray_origin: Vector3,
        ray_direction: Vector3,
        max_reach: f64,
    ) -> f64 {
        let start = this.to_local(ray_origin);
        let toward = this.get_global_basis().inverse() * ray_direction;
        if start.z < AIM_PLANE + 0.05 || toward.z >= -0.05 {
            return -1.;
        }
        let t = (AIM_PLANE - start.z) / toward.z;
        if t < 0.07 || f64::from(t) > max_reach {
            return -1.;
        }
        let point = start + toward * t;
        let s = this.bind();
        if point.x.abs() > s.width as f32 * 0.5 + OUTER_MARGIN
            || point.y < -0.05
            || point.y > s.height as f32 + 0.155
        {
            return -1.;
        }
        f64::from(t)
    }
}
