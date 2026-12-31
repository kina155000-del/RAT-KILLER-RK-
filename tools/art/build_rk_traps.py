#!/usr/bin/env python3
"""Original RK trap assets. Run: blender -b -P tools/art/build_rk_traps.py
Writes assets/traps/trap_<id>.glb and icon_<id>.png. +Y is forward, Z is up.
Moving parts are separate nodes: Hammer, Door, Arcs, Lamp, Bait.
"""
import math
import random
import sys
from pathlib import Path
import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_rk_characters import Mesh, col, mix, material, empty, reset  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "traps"
OUT.mkdir(parents=True, exist_ok=True)


def mats():
    return [material("RK_Trap_Matte", .82, 0.0),
            material("RK_Trap_Metal", .30, .80),
            material("RK_Trap_Gloss", .08, 0.0),
            material("RK_Trap_Glow", .40, 0.0, ("#79d8ff", 2.2))]


MATTE, METAL, GLOSS, GLOW = range(4)
STEEL = col("#b9c3c6"); DARK = col("#20292e"); RUBBER = col("#141b1f")
YELLOW = col("#e7b438"); RED = col("#b83a2e"); WOOD = col("#a9743f")
GRAIN = col("#7d5026"); CHEESE = col("#f4c63d"); HOLE = col("#c08f22")


def wire(m, pts, r=.008, c=STEEL, slot=METAL, seg=6):
    m.tube(pts, [r] * len(pts), c, seg, slot=slot)


def cheese(root, pos, s=1.0):
    """Triangular wedge with round holes, readable as bait from above."""
    x, y, z = pos
    m = Mesh()
    pts = [(-.07, -.055), (.07, -.055), (0, .085)]
    vs = [(x + a * s, y + b * s, z + h * s) for h in (0, .06) for a, b in pts]
    fs = [(2, 1, 0), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)]
    m.add(vs, fs, CHEESE, MATTE)
    for a, b, r in ((-.022, -.020, .016), (.026, -.030, .011), (.004, .028, .013)):
        m.el((x + a * s, y + b * s, z + .058 * s), (r * s, r * s, .006 * s), HOLE, 10, 5)
    m.object("Bait", root, pos, mats(), smooth=False)


def stripes(m, x0, x1, y, z, depth=.05, count=7):
    w = (x1 - x0) / count
    for i in range(count):
        m.box((x0 + w * (i + .5), y, z), (w, depth, .012), YELLOW if i % 2 == 0 else DARK, MATTE, .002)


def build_snap():
    root = empty("RKTrapSnap")
    m = Mesh()
    m.box((0, 0, .030), (.46, .80, .055), WOOD, MATTE, .018)
    rng = random.Random(7)
    for i in range(9):
        x = -.19 + i * .0475
        wire(m, [(x, -.37, .058), (x + rng.uniform(-.014, .014), 0, .058), (x, .37, .058)],
             .0028, GRAIN, MATTE, 4)
    stripes(m, -.21, .21, -.365, .064)
    # Axle, two coil springs and staples.
    wire(m, [(-.22, 0, .085), (.22, 0, .085)], .012)
    for side in (-1, 1):
        coil = [(side * (.055 + .12 * i / 60), .032 * math.cos(i * .63), .085 + .032 * math.sin(i * .63))
                for i in range(61)]
        wire(m, coil, .0075, STEEL, METAL, 6)
        wire(m, [(side * .20, -.03, .055), (side * .20, -.02, .11), (side * .20, .02, .11),
                 (side * .20, .03, .055)], .007)
    # Bait pedal and trigger catch.
    m.box((0, .23, .072), (.19, .17, .022), col("#d5a52f"), METAL, .006)
    wire(m, [(0, .31, .075), (.0, .37, .09), (0, .40, .075)], .008)
    wire(m, [(0, -.39, .062), (0, -.15, .10), (0, .15, .095)], .007)
    m.object("Base", root, (0, 0, 0), mats(), smooth=False)
    # Armed bar lies toward -Y; Godot swings it over the bait when triggered.
    h = Mesh()
    wire(h, [(-.195, 0, .085), (-.20, -.10, .095), (-.20, -.33, .085), (-.17, -.355, .085),
             (.17, -.355, .085), (.20, -.33, .085), (.20, -.10, .095), (.195, 0, .085)], .017, STEEL)
    for i in range(9):
        x = -.14 + i * .035
        h.tube([(x, -.355, .085), (x, -.355, .045)], [.008, .002], STEEL, 5, slot=METAL)
    h.box((0, -.355, .092), (.20, .034, .022), RED, MATTE, .006)
    h.object("Hammer", root, (0, 0, .085), mats())
    cheese(root, (0, .23, .083), 1.15)
    return root


def build_glue():
    root = empty("RKTrapGlue")
    m = Mesh()
    m.box((0, 0, .012), (.92, .92, .022), DARK, MATTE, .006)
    for side in (-1, 1):
        m.box((side * .435, 0, .042), (.055, .92, .045), RUBBER, MATTE, .012)
        m.box((0, side * .435, .042), (.82, .055, .045), RUBBER, MATTE, .012)
        stripes(m, -.40, .40, side * .435, .069, .05, 10)
    # Irregular amber pool with a few glossy bubbles.
    n = 40
    ring = []
    for i in range(n):
        a = math.tau * i / n
        r = .355 * (1 + .07 * math.sin(a * 5) + .05 * math.sin(a * 9 + 1))
        ring.append((r * math.cos(a), r * math.sin(a)))
    vs = [(x, y, .023) for x, y in ring] + [(x * .93, y * .93, .044) for x, y in ring] + [(0, 0, .048)]
    fs = []
    for i in range(n):
        k = (i + 1) % n
        fs += [(i, k, n + k, n + i), (n + i, n + k, 2 * n)]
    cs = [col("#b97813")] * n + [col("#e2a11f")] * n + [col("#f0bb38")]
    m.add(vs, fs, cs, GLOSS)
    rng = random.Random(3)
    for _ in range(16):
        r = rng.uniform(.012, .034)
        m.el((rng.uniform(-.25, .25), rng.uniform(-.25, .25), .044), (r, r, r * .45),
             col("#ffd35c"), 10, 5, slot=GLOSS)
    m.object("Base", root, (0, 0, 0), mats())
    cheese(root, (0, 0, .045), 1.1)
    return root


def build_cage():
    root = empty("RKTrapCage")
    W, L, H = .34, .52, .52
    m = Mesh()
    m.box((0, 0, .022), (W * 2 + .08, L * 2 + .08, .04), DARK, METAL, .010)
    stripes(m, -W, W, -L - .012, .048, .045, 8)
    for x in (-W, W):
        for z in (.05, H * .55, H):
            wire(m, [(x, -L, z), (x, L, z)], .011)
    for z in (.05, H * .55, H):
        wire(m, [(-W, -L, z), (W, -L, z)], .011)  # closed back, open front
    wire(m, [(-W, L, H), (W, L, H)], .015)
    for i in range(10):
        y = -L + i * (2 * L / 9)
        wire(m, [(-W, y, .05), (-W, y, H - .04), (-W + .04, y, H), (W - .04, y, H),
                 (W, y, H - .04), (W, y, .05)], .0075)
    for i in range(1, 6):
        x = -W + i * (2 * W / 6)
        wire(m, [(x, -L, .05), (x, -L, H)], .0075)
    # Carry handle, door guides and bait pan at the back.
    wire(m, [(0, -.17, H), (0, -.13, H + .10), (0, .13, H + .10), (0, .17, H)], .016)
    m.box((0, 0, H + .105), (.075, .20, .032), RED, MATTE, .012)
    for x in (-W - .016, W + .016):
        wire(m, [(x, L, .04), (x, L, H + .05)], .018, DARK)
    m.box((0, -.30, .055), (.24, .24, .018), col("#d5a52f"), METAL, .004)
    m.object("Base", root, (0, 0, 0), mats())
    # Door is authored closed; Godot lifts it while armed.
    d = Mesh()
    for i in range(7):
        x = -W + .02 + i * ((2 * W - .04) / 6)
        wire(d, [(x, L, .055), (x, L, H - .02)], .010)
    for z in (.06, H * .5, H - .02):
        wire(d, [(-W + .01, L, z), (W - .01, L, z)], .012)
    d.box((0, L + .014, H * .5), (.22, .016, .08), YELLOW, MATTE, .006)
    d.object("Door", root, (0, L, H), mats())
    cheese(root, (0, -.30, .066), 1.1)
    return root


def build_shock():
    root = empty("RKTrapShock")
    m = Mesh()
    m.box((0, 0, .025), (1.10, 1.10, .05), RUBBER, MATTE, .030)
    m.box((0, 0, .055), (.90, .90, .016), DARK, METAL, .008)
    for i in range(9):
        a = -.40 + i * .10
        m.box((a, 0, .069), (.030, .84, .012), STEEL, METAL, .003)
        m.box((0, a, .072), (.84, .012, .010), col("#c98a45"), METAL, .002)
    for side in (-1, 1):
        stripes(m, -.42, .42, side * .50, .054, .065, 12)
    posts = [(x, y) for x in (-.47, .47) for y in (-.47, .47)]
    for x, y in posts:
        m.tube([(x, y, .05), (x, y, .20)], [.042, .030], DARK, 12, slot=METAL)
        for j in range(4):
            z = .08 + j * .03
            m.tube([(x, y, z), (x, y, z + .014)], [.055, .055], col("#c87933"), 14, slot=METAL)
        m.el((x, y, .225), (.042, .042, .042), STEEL, 14, 8, slot=METAL)
    m.box((-.515, 0, .085), (.085, .24, .075), YELLOW, MATTE, .016)
    wire(m, [(-.515, .12, .08), (-.53, .30, .06), (-.47, .47, .09)], .014, RUBBER, MATTE)
    m.object("Base", root, (0, 0, 0), mats())
    lamp = Mesh()
    lamp.el((-.515, 0, .137), (.032, .032, .026), col("#8ee6ff"), 14, 8, slot=GLOW)
    lamp.object("Lamp", root, (-.515, 0, .137), mats())
    arcs = Mesh()
    rng = random.Random(11)
    for a, b in ((0, 1), (1, 3), (3, 2), (2, 0), (0, 3), (1, 2)):
        pa = Vector((*posts[a], .22)); pb = Vector((*posts[b], .22))
        pts = []
        for i in range(9):
            p = pa.lerp(pb, i / 8)
            if 0 < i < 8:
                p += Vector((rng.uniform(-.05, .05), rng.uniform(-.05, .05), rng.uniform(-.07, .09)))
            pts.append(tuple(p))
        arcs.tube(pts, [.009] * 9, col("#bdf0ff"), 4, slot=GLOW)
    arcs.object("Arcs", root, (0, 0, .22), mats(), smooth=False)
    return root


BUILDERS = {"snap": build_snap, "glue": build_glue, "cage": build_cage, "shock": build_shock}


def export(root, path):
    bpy.ops.object.select_all(action="DESELECT")

    def sel(o):
        o.select_set(True)
        for c in o.children:
            sel(c)
    sel(root)
    bpy.context.view_layer.objects.active = root
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_yup=True, export_texcoords=False, export_normals=True,
                              export_materials="EXPORT", export_animations=False,
                              export_vertex_color="MATERIAL")


def icon(tid, root):
    """Transparent shop picture. The shock arcs and raised cage door show the armed look."""
    for o in root.children:
        if o.name.startswith("Door"):
            o.location.z += .36
    scene = bpy.context.scene
    bpy.ops.object.camera_add(location=(1.7, 2.1, 1.9))
    cam = bpy.context.object
    target = Vector((0, 0, .28 if tid == "cage" else .06))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = {"snap": .95, "glue": 1.35, "cage": 1.55, "shock": 1.6}[tid]
    scene.camera = cam
    for loc, power, color in (((-2, 2, 3), 90, (1, .9, .75)), ((3, 0, 2), 70, (.75, .86, 1)),
                              ((0, -2, 3), 60, (1, 1, 1))):
        bpy.ops.object.light_add(type="AREA", location=loc)
        lamp = bpy.context.object
        lamp.data.energy = power
        lamp.data.size = 2.5
        lamp.data.color = color
        lamp.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    if scene.world is None:
        scene.world = bpy.data.worlds.new("w")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (.35, .38, .42, 1)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 64
    scene.cycles.use_denoising = False
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = 384
    scene.render.filepath = str(OUT / f"icon_{tid}.png")
    bpy.ops.render.render(write_still=True)


def main():
    for tid, build in BUILDERS.items():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        root = build()
        export(root, OUT / f"trap_{tid}.glb")
        icon(tid, root)
    print("RK_TRAPS_OK", len(list(OUT.glob("*.glb"))))


if __name__ == "__main__":
    main()
