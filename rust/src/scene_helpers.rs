//! Native house door, spatial obstacle adapter and shared UI primitives.
use crate::RKRustSpatialIndex;
use godot::classes::control::{FocusMode, MouseFilter, SizeFlags};
use godot::classes::texture_rect::{ExpandMode, StretchMode};
use godot::classes::{
    AnimatableBody3D, BoxShape3D, Button, CanvasItem, CollisionShape3D, Engine, HBoxContainer,
    IButton, IProgressBar, Label, Node3D, PhysicsShapeQueryParameters3D, ProgressBar,
    ResourceLoader, SceneTree, Script, StyleBoxEmpty, Texture2D, TextureRect,
};
use godot::global::HorizontalAlignment;
use godot::prelude::*;
const HEIGHT: f32 = 2.42;
const THICKNESS: f32 = 0.12;
fn move_towards(from: f64, to: f64, d: f64) -> f64 {
    from + (to - from).clamp(-d, d)
}
fn visuals() -> Gd<Script> {
    ResourceLoader::singleton()
        .load("res://scripts/visuals.gd")
        .expect("visuals")
        .cast()
}
fn shape(
    builder: &mut Gd<Script>,
    parent: &Gd<Node3D>,
    kind: &str,
    pos: Vector3,
    size: Vector3,
    color: Color,
) {
    builder.call(
        "shape",
        &[
            parent.to_variant(),
            kind.to_variant(),
            pos.to_variant(),
            size.to_variant(),
            color.to_variant(),
        ],
    );
}
fn current_profile() -> Option<Gd<godot::classes::Node>> {
    Engine::singleton()
        .get_main_loop()
        .and_then(|l| l.try_cast::<SceneTree>().ok())
        .and_then(|s| s.get_root())
        .and_then(|r| r.get_node_or_null("Profile"))
}
#[derive(GodotClass)]
#[class(base=AnimatableBody3D,init)]
pub struct RKDoor {
    base: Base<AnimatableBody3D>,
    #[var]
    door_id: GString,
    #[var]
    title: GString,
    #[var]
    target_open: bool,
    #[var]
    closed_y: f64,
    #[var]
    swing: f64,
    #[var]
    angle: f64,
    #[var]
    #[init(val = 1.0)]
    leaf_width: f64,
    #[var]
    leaf_shape: Option<Gd<BoxShape3D>>,
}
#[godot_api]
impl RKDoor {
    #[func]
    fn thickness() -> f64 {
        0.12
    }
    #[func]
    fn height() -> f64 {
        2.42
    }
    #[func(gd_self)]
    fn setup(
        mut this: Gd<Self>,
        id: GString,
        label: GString,
        center: Vector3,
        width: f64,
        yaw: f64,
        direction: f64,
        opened: bool,
    ) {
        let leaf = width - 0.09;
        let swing = direction * std::f64::consts::PI / 2.0;
        let angle = if opened { swing } else { 0.0 };
        let mut leaf_shape = BoxShape3D::new_gd();
        let dimensions = Vector3::new(leaf as f32, HEIGHT, THICKNESS);
        leaf_shape.set_size(dimensions);
        {
            let mut s = this.bind_mut();
            s.door_id = id.clone();
            s.title = label;
            s.closed_y = yaw;
            s.leaf_width = leaf;
            s.swing = swing;
            s.target_open = opened;
            s.angle = angle;
            s.leaf_shape = Some(leaf_shape.clone());
        }
        this.set_name(&GString::from(&format!("Puerta_{}", id)));
        this.set_sync_to_physics(false);
        this.set_collision_layer(1);
        this.set_collision_mask(0);
        this.set_position(
            center
                - Basis::from_axis_angle(Vector3::UP, yaw as f32)
                    * Vector3::new(leaf as f32 / 2., 0., 0.),
        );
        this.set_rotation(Vector3::new(0., (yaw + angle) as f32, 0.));
        let mut col = CollisionShape3D::new_alloc();
        col.set_shape(&leaf_shape);
        col.set_position(Vector3::new(leaf as f32 / 2., HEIGHT / 2., 0.));
        this.add_child(&col);
        let wood = if id.to_string() == "entrada" || id.to_string() == "patio" {
            Color::from_rgb(0.30, 0.19, 0.11)
        } else {
            Color::from_rgb(0.47, 0.33, 0.21)
        };
        let parent = this.upcast::<Node3D>();
        let mut v = visuals();
        shape(&mut v, &parent, "box", col.get_position(), dimensions, wood);
        for y in [0.63, 1.77] {
            for side in [-1., 1.] {
                shape(
                    &mut v,
                    &parent,
                    "box",
                    Vector3::new(leaf as f32 / 2., y, side * 0.066),
                    Vector3::new(leaf as f32 - 0.24, 0.88, 0.025),
                    wood.lightened(0.13),
                );
            }
        }
        for side in [-1., 1.] {
            shape(
                &mut v,
                &parent,
                "box",
                Vector3::new(leaf as f32 - 0.17, 1.08, side * 0.085),
                Vector3::new(0.10, 0.22, 0.04),
                Color::from_rgb(0.57, 0.48, 0.28),
            );
            shape(
                &mut v,
                &parent,
                "box",
                Vector3::new(leaf as f32 - 0.22, 1.08, side * 0.14),
                Vector3::new(0.20, 0.055, 0.09),
                Color::from_rgb(0.75, 0.63, 0.36),
            );
        }
    }
    #[func]
    fn toggle(&mut self) {
        self.target_open = !self.target_open;
    }
    #[func(gd_self)]
    fn update_motion(mut this: Gd<Self>, delta: f64) {
        let (next, old, closed, leaf, shape) = {
            let s = this.bind();
            (
                move_towards(
                    s.angle,
                    if s.target_open { s.swing } else { 0. },
                    delta * 4.5,
                ),
                s.angle,
                s.closed_y,
                s.leaf_width,
                s.leaf_shape.clone(),
            )
        };
        if (next - old).abs() <= 1e-5 {
            return;
        }
        let Some(leaf_shape) = shape else {
            return;
        };
        let mut query = PhysicsShapeQueryParameters3D::new_gd();
        query.set_shape(&leaf_shape);
        query.set_collision_mask(2 | 4);
        query.set_margin(0.025);
        query.set_transform(
            Transform3D::new(
                Basis::from_axis_angle(Vector3::UP, (closed + next) as f32),
                this.get_global_position(),
            ) * Transform3D::new(
                Basis::IDENTITY,
                Vector3::new(leaf as f32 / 2., HEIGHT / 2., 0.),
            ),
        );
        if this
            .get_world_3d()
            .and_then(|w| w.get_direct_space_state())
            .is_none_or(|mut s| {
                !s.intersect_shape_ex(&query)
                    .max_results(1)
                    .done()
                    .is_empty()
            })
        {
            return;
        }
        this.bind_mut().angle = next;
        let mut r = this.get_rotation();
        r.y = (closed + next) as f32;
        this.set_rotation(r);
    }
    #[func(gd_self)]
    fn near_footprint(this: Gd<Self>, point: Vector3, radius: f64) -> bool {
        let d = point - this.get_global_position();
        let reach = this.bind().leaf_width + radius + f64::from(THICKNESS) * 0.5 + radius;
        f64::from(d.x * d.x + d.z * d.z) <= reach * reach
    }
    #[func(gd_self)]
    fn blocks_point(this: Gd<Self>, point: Vector3, radius: f64) -> bool {
        let p = this.to_local(point);
        f64::from(p.x) >= -radius
            && f64::from(p.x) <= this.bind().leaf_width + radius
            && f64::from(p.z.abs()) <= f64::from(THICKNESS) / 2. + radius
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub struct RKSpatialRectIndex {
    #[var]
    #[init(val=-1)]
    count: i64,
    #[init(val=RKRustSpatialIndex::new_gd())]
    native: Gd<RKRustSpatialIndex>,
    profile: Option<Gd<godot::classes::Node>>,
}
fn source_count(source: &Variant) -> i64 {
    if let Ok(a) = source.try_to::<Array<Rect2>>() {
        a.len() as i64
    } else if let Ok(a) = source.try_to::<Array<VarDictionary>>() {
        a.len() as i64
    } else if let Ok(a) = source.try_to::<VarArray>() {
        a.len() as i64
    } else {
        -1
    }
}
fn source_items(source: &Variant) -> VarArray {
    if let Ok(a) = source.try_to::<VarArray>() {
        return a;
    }
    let mut result = VarArray::new();
    if let Ok(a) = source.try_to::<Array<Rect2>>() {
        for r in a.iter_shared() {
            result.push(r);
        }
    } else if let Ok(a) = source.try_to::<Array<VarDictionary>>() {
        for d in a.iter_shared() {
            result.push(&d);
        }
    }
    result
}
impl RKSpatialRectIndex {
    fn optimized(&mut self) -> bool {
        if self.profile.as_ref().is_none_or(|p| !p.is_instance_valid()) {
            self.profile = current_profile();
        }
        self.profile
            .as_ref()
            .is_none_or(|p| p.get("performance_mode").try_to::<bool>().unwrap_or(true))
    }
}
#[godot_api]
impl RKSpatialRectIndex {
    #[func]
    fn rebuild(&mut self, source: Variant, field: GString) {
        self.count = source_count(&source);
        let mut rects = Array::<Rect2>::new();
        let mut bottoms = PackedFloat64Array::new();
        let mut tops = PackedFloat64Array::new();
        for item in source_items(&source).iter_shared() {
            if field.is_empty() {
                rects.push(item.to::<Rect2>());
            } else {
                let d = item.to::<VarDictionary>();
                rects.push(d.get_or_nil(&field).to::<Rect2>());
                bottoms.push(
                    d.get("bottom")
                        .and_then(|v| {
                            v.try_to::<f64>()
                                .or_else(|_| v.try_to::<i64>().map(|n| n as f64))
                                .ok()
                        })
                        .unwrap_or(f64::NEG_INFINITY),
                );
                tops.push(
                    d.get("top")
                        .or_else(|| d.get("height"))
                        .and_then(|v| {
                            v.try_to::<f64>()
                                .or_else(|_| v.try_to::<i64>().map(|n| n as f64))
                                .ok()
                        })
                        .unwrap_or(f64::INFINITY),
                );
            }
        }
        self.native.bind_mut().rebuild(rects, bottoms, tops);
    }
    #[func]
    fn candidates(
        &mut self,
        source: Variant,
        point: Vector2,
        radius: f64,
        #[opt(default = "")] field: GString,
    ) -> Array<i64> {
        if self.count != source_count(&source) {
            self.rebuild(source, field);
        }
        let optimized = self.optimized();
        self.native.bind().candidates(point, radius, optimized)
    }
    #[func]
    fn blocks_rect(
        &mut self,
        source: Variant,
        point: Vector2,
        radius: f64,
        #[opt(default = "")] field: GString,
    ) -> bool {
        if self.count != source_count(&source) {
            self.rebuild(source, field);
        }
        let optimized = self.optimized();
        self.native.bind().blocks_rect(point, radius, optimized)
    }
    #[func]
    fn blocks_height(&mut self, source: Variant, point: Vector2, radius: f64, height: f64) -> bool {
        if self.count != source_count(&source) {
            self.rebuild(source, "rect".into());
        }
        let optimized = self.optimized();
        self.native
            .bind()
            .blocks_height(point, radius, height, optimized)
    }
    #[func]
    fn blocks_overhead(
        &mut self,
        source: Variant,
        point: Vector2,
        radius: f64,
        height: f64,
    ) -> bool {
        if self.count != source_count(&source) {
            self.rebuild(source, "rect".into());
        }
        let optimized = self.optimized();
        self.native
            .bind()
            .blocks_overhead(point, radius, height, optimized)
    }
}

#[derive(GodotClass)]
#[class(base=ProgressBar,init)]
pub struct RKHudHealth {
    base: Base<ProgressBar>,
}
#[godot_api]
impl RKHudHealth {
    #[func(gd_self)]
    fn redraw_value(mut this: Gd<Self>, _value: f64) {
        this.queue_redraw();
    }
}
#[godot_api]
impl IProgressBar for RKHudHealth {
    #[func(gd_self)]
    fn ready(mut this: Gd<Self>) {
        this.set_show_percentage(false);
        this.set_mouse_filter(MouseFilter::IGNORE);
        let empty = StyleBoxEmpty::new_gd();
        this.add_theme_stylebox_override("background", &empty);
        this.add_theme_stylebox_override("fill", &empty);
        let cb = this.callable("redraw_value");
        this.connect("value_changed", &cb);
    }
    #[func(gd_self)]
    fn draw(mut this: Gd<Self>) {
        let fraction = (this.get_value() / this.get_max().max(1.)).clamp(0., 1.);
        let color = if fraction <= 0.25 {
            Color::from_rgb(0.98, 0.31, 0.26)
        } else if fraction <= 0.5 {
            Color::from_rgb(1., 0.65, 0.25)
        } else {
            Color::from_rgb(0.32, 0.77, 0.62)
        };
        let size = this.get_size();
        let gap = 3.;
        let w = (size.x - gap * 9.) / 10.;
        if w <= 0. {
            return;
        }
        for i in 0..10 {
            let r = Rect2::new(
                Vector2::new(i as f32 * (w + gap), 1.),
                Vector2::new(w, (size.y - 2.).max(1.)),
            );
            this.draw_rect(r, Color::from_rgba(0.13, 0.18, 0.19, 0.96));
            let fill = (fraction * 10. - i as f64).clamp(0., 1.) as f32;
            if fill > 0. {
                let active = Rect2::new(r.position, Vector2::new(r.size.x * fill, r.size.y));
                this.draw_rect(active, color);
                this.draw_line_ex(
                    active.position,
                    active.position + Vector2::new(active.size.x, 0.),
                    color.lightened(0.2),
                )
                .width(1.)
                .antialiased(true)
                .done();
            }
        }
    }
}
#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub struct RKCoin {}
#[godot_api]
impl RKCoin {
    #[func]
    fn texture() -> Gd<Texture2D> {
        ResourceLoader::singleton()
            .load("res://assets/ui/rat_coin.svg")
            .expect("coin art")
            .cast()
    }
    #[func]
    fn wrap(mut label: Gd<Label>, #[opt(default = 24)] pixels: i64) -> Gd<TextureRect> {
        let mut parent = label.get_parent().expect("attached label");
        let index = label.get_index();
        let mut row = HBoxContainer::new_alloc();
        row.set_name("CurrencyRow");
        row.set_mouse_filter(MouseFilter::IGNORE);
        row.add_theme_constant_override("separation", 7);
        parent.add_child(&row);
        parent.move_child(&row, index);
        label.reparent_ex(&row).keep_global_transform(false).done();
        label.set_h_size_flags(SizeFlags::EXPAND_FILL);
        let mut icon = TextureRect::new_alloc();
        icon.set_name("RatCoin");
        icon.set_texture(&Self::texture());
        icon.set_expand_mode(ExpandMode::IGNORE_SIZE);
        icon.set_stretch_mode(StretchMode::KEEP_ASPECT_CENTERED);
        icon.set_custom_minimum_size(Vector2::new(pixels as f32, pixels as f32));
        icon.set_v_size_flags(SizeFlags::SHRINK_CENTER);
        icon.set_mouse_filter(MouseFilter::IGNORE);
        row.add_child(&icon);
        row.move_child(&icon, 0);
        icon
    }
    #[func]
    fn mark_button(mut button: Gd<Button>, monetary: bool, #[opt(default = 25)] pixels: i64) {
        if monetary {
            button.set_button_icon(&Self::texture());
        } else {
            button.set_button_icon(None::<&Gd<Texture2D>>);
        }
        button.add_theme_constant_override("icon_max_width", pixels as i32);
        button.add_theme_constant_override("h_separation", 7);
    }
}

#[derive(GodotClass)]
#[class(base=Button,init)]
pub struct RKHudAction {
    base: Base<Button>,
    #[var]
    #[init(val=GString::from("attack"))]
    action_kind: GString,
    #[var]
    caption: GString,
    #[var]
    held: bool,
}
fn line(p: &mut Gd<CanvasItem>, a: Vector2, b: Vector2, col: Color, w: f32) {
    p.draw_line_ex(a, b, col).width(w).antialiased(true).done();
}
fn arc(p: &mut Gd<CanvasItem>, c: Vector2, r: f32, a: f32, b: f32, n: i32, col: Color, w: f32) {
    p.draw_arc_ex(c, r, a, b, n, col)
        .width(w)
        .antialiased(true)
        .done();
}
fn polygon(p: &mut Gd<CanvasItem>, q: Vector2, k: f32, points: &[(f32, f32)], col: Color) {
    let arr: PackedVector2Array = points
        .iter()
        .map(|(x, y)| q + Vector2::new(*x, *y) * k)
        .collect();
    p.draw_colored_polygon(&arr, col);
}
fn polyline(p: &mut Gd<CanvasItem>, q: Vector2, k: f32, points: &[(f32, f32)], col: Color, w: f32) {
    let arr: PackedVector2Array = points
        .iter()
        .map(|(x, y)| q + Vector2::new(*x, *y) * k)
        .collect();
    p.draw_polyline_ex(&arr, col)
        .width(w)
        .antialiased(true)
        .done();
}
#[godot_api]
impl RKHudAction {
    #[func(gd_self)]
    fn configure(mut this: Gd<Self>, kind: GString, title: GString) {
        {
            let mut s = this.bind_mut();
            s.action_kind = kind;
            s.caption = title.clone();
        }
        this.set_text(&title);
        this.set_tooltip_text(&title);
        this.add_theme_font_size_override("font_size", 11);
        this.set_focus_mode(FocusMode::NONE);
        this.set_mouse_filter(MouseFilter::STOP);
        let empty = StyleBoxEmpty::new_gd();
        for key in ["normal", "hover", "pressed", "disabled", "focus"] {
            this.add_theme_stylebox_override(key, &empty);
        }
        for key in [
            "font_color",
            "font_hover_color",
            "font_pressed_color",
            "font_disabled_color",
            "font_focus_color",
        ] {
            this.add_theme_color_override(key, Color::TRANSPARENT_BLACK);
        }
        this.queue_redraw();
    }
    #[func(gd_self)]
    fn indicate(mut this: Gd<Self>, value: bool) {
        let changed = {
            let mut s = this.bind_mut();
            let old = s.held;
            s.held = value;
            old != value
        };
        if changed {
            this.queue_redraw();
        }
    }
}
#[godot_api]
impl IButton for RKHudAction {
    #[func(gd_self)]
    fn draw(this: Gd<Self>) {
        let size = this.get_size();
        let r = size.x.min(size.y) * 0.5 - 2.;
        if r < 4. {
            return;
        }
        let c = size * 0.5;
        let (held, kind, caption) = {
            let s = this.bind();
            (s.held, s.action_kind.to_string(), s.caption.clone())
        };
        let gold = Color::from_rgb(0.96, 0.76, 0.28);
        let paper = Color::from_rgb(0.95, 0.96, 0.92);
        let active = held || this.is_pressed();
        let (mut col, mut edge) = (
            Color::from_rgba(0.08, 0.12, 0.13, 0.86),
            Color::from_rgba(0.79, 0.81, 0.76, 0.64),
        );
        if kind == "attack" {
            col = Color::from_rgba(0.35, 0.24, 0.09, 0.91);
            edge = gold;
        }
        if active {
            col = gold;
            edge = Color::from_rgb(1., 0.91, 0.56);
        }
        let ink = if active {
            Color::from_rgb(0.10, 0.13, 0.13)
        } else {
            paper
        };
        let font = this.get_theme_default_font();
        let mut p = this.upcast::<CanvasItem>();
        p.draw_circle(c, r + 1.5, Color::from_rgba(0., 0., 0., 0.45));
        p.draw_circle(c, r, col);
        arc(&mut p, c, r - 1., 0., std::f32::consts::TAU, 48, edge, 2.2);
        arc(&mut p, c, r - 6., -2.40, -0.72, 22, edge.lightened(0.1), 1.);
        let mut q = c + Vector2::new(0., -r * 0.19);
        let k = (r / 45.).clamp(0.55, 1.3);
        let pt = |x, y| q + Vector2::new(x, y) * k;
        match kind.as_str() {
            "attack" => {
                arc(&mut p, q, 12. * k, 0., std::f32::consts::TAU, 32, ink, 2.1);
                for (a, b) in [
                    ((-17., 0.), (-7., 0.)),
                    ((7., 0.), (17., 0.)),
                    ((0., -17.), (0., -7.)),
                    ((0., 7.), (0., 17.)),
                ] {
                    line(&mut p, pt(a.0, a.1), pt(b.0, b.1), ink, 2.);
                }
                p.draw_circle(q, 2.5 * k, ink);
            }
            "reload" => {
                arc(&mut p, q, 12. * k, -2.4, 1.75, 24, ink, 2.2);
                polygon(&mut p, q, k, &[(-14., -9.), (-2., -13.), (-8., -1.)], ink);
            }
            "place" => {
                polyline(
                    &mut p,
                    q,
                    k,
                    &[(-13., -7.), (12., -7.), (16., 7.), (-16., 7.), (-13., -7.)],
                    ink,
                    2.,
                );
                line(&mut p, pt(-6., -2.), pt(6., -2.), ink, 2.);
                line(&mut p, pt(0., -11.), pt(0., 1.), ink, 2.);
            }
            "cycle" => {
                line(&mut p, pt(-15., -6.), pt(10., -6.), ink, 2.2);
                polygon(&mut p, q, k, &[(15., -6.), (6., -12.), (6., 0.)], ink);
                line(&mut p, pt(15., 6.), pt(-10., 6.), ink, 2.2);
                polygon(&mut p, q, k, &[(-15., 6.), (-6., 12.), (-6., 0.)], ink);
            }
            "crouch" => {
                q = c;
                p.draw_circle(q + Vector2::new(-7., -15.) * k, 4.8 * k, ink);
                polyline(
                    &mut p,
                    q,
                    k,
                    &[(-6., -8.), (-1., 2.), (10., 5.), (7., 14.), (15., 14.)],
                    ink,
                    3. * k,
                );
                polyline(
                    &mut p,
                    q,
                    k,
                    &[(-1., 2.), (-11., 10.), (-16., 10.)],
                    ink,
                    3. * k,
                );
                polyline(
                    &mut p,
                    q,
                    k,
                    &[(-5., -6.), (3., -2.), (12., 0.)],
                    ink,
                    2.4 * k,
                );
            }
            "jump" => {
                line(&mut p, pt(0., 13.), pt(0., -12.), ink, 3.);
                polyline(
                    &mut p,
                    q,
                    k,
                    &[(-10., -2.), (0., -13.), (10., -2.)],
                    ink,
                    3.,
                );
            }
            "pause" => {
                p.draw_rect(Rect2::new(pt(-7., -11.), Vector2::new(5., 22.) * k), ink);
                p.draw_rect(Rect2::new(pt(2., -11.), Vector2::new(5., 22.) * k), ink);
            }
            _ => {}
        }
        let fs = ((r * 0.3) as i32).clamp(10, 16);
        if !caption.is_empty() {
            if let Some(font) = font {
                p.draw_string_ex(&font, Vector2::new(0., c.y + r * 0.55), &caption)
                    .alignment(HorizontalAlignment::CENTER)
                    .width(size.x)
                    .font_size(fs)
                    .modulate(ink)
                    .done();
            }
        }
    }
}
