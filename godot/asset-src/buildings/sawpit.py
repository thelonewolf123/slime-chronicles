"""Sawpit: a frontier pit-sawing station (faceted low-poly building).

blender -b -P asset-src/buildings/sawpit.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the whole station rests on Z=0.

A 3 x 1.2 m pit framed in timber, two trestles carrying a barked log with pale
sawn ends, a long two-man pit saw leaning on the log, and a little sawdust
heap. About 3.5 x 2 x 1.25 m. Every rebuild is identical.
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import bpy  # noqa: E402
import lowpoly as lp  # noqa: E402
import mathutils  # noqa: E402

RAW = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

# Pull out the optional "--blend <path>" pair from anywhere in the arguments.
BLEND = None
args = []
i = 0
while i < len(RAW):
    a = RAW[i]
    if a == "--blend":
        i += 1
        if i >= len(RAW):
            raise SystemExit("--blend needs a path")
        BLEND = RAW[i]
    elif a.startswith("--blend="):
        BLEND = a.split("=", 1)[1]
    else:
        args.append(a)
    i += 1

OUT = os.path.abspath(args[0] if args else os.path.join(
    HERE, "..", "..", "assets", "models", "buildings", "sawpit.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "buildings", "sawpit.blend")
V = mathutils.Vector

lp.reset()

timber = lp.mat("Timber", "#9a6a42", roughness=0.85)
timber_dark = lp.mat("TimberDark", "#5a3a24", roughness=0.9)
bark = lp.mat("Bark", "#5a3a24", roughness=0.9)
heartwood = lp.mat("Heartwood", "#c9a25a", roughness=0.85)
iron = lp.mat("Iron", "#6f7378", roughness=0.45, metallic=0.6)
sawdust = lp.mat("Sawdust", "#c9a25a", roughness=0.95)

rng = random.Random(17)

# --- pit: 3.0 x 1.2 m rim of heavy beams around a dark, recessed interior ------
lp.part("cube", "pit_shadow", (0, 0, 0.020), (2.90, 1.02, 0.040),
        mat=timber_dark)

for sy in (-1, 1):
    lp.part("cube", "pit_long_%d" % sy, (0, sy * 0.66, 0.070),
            (3.20, 0.140, 0.140), mat=timber_dark)
for sx in (-1, 1):
    lp.part("cube", "pit_end_%d" % sx, (sx * 1.53, 0, 0.070),
            (0.140, 1.20, 0.140), mat=timber_dark)

# Light cap rails sit proud of the dark rim.
for sy in (-1, 1):
    lp.part("cube", "cap_long_%d" % sy, (0, sy * 0.70, 0.160),
            (3.30, 0.100, 0.050), mat=timber)
for sx in (-1, 1):
    lp.part("cube", "cap_end_%d" % sx, (sx * 1.60, 0, 0.160),
            (0.100, 1.30, 0.050), mat=timber)

# Corner posts hold the frame together.
for sx in (-1, 1):
    for sy in (-1, 1):
        lp.part("cube", "corner_%d_%d" % (sx, sy),
                (sx * 1.58, sy * 0.70, 0.095), (0.110, 0.110, 0.190),
                mat=timber)

# --- two trestles straddling the pit ------------------------------------------
for sx in (-1, 1):
    x = sx * 0.78
    for sy in (-1, 1):
        lp.limb("trestle_leg_%d_%d" % (sx, sy),
                (x, sy * 0.72, 0.0), (x, sy * 0.13, 0.80),
                0.055, 0.042, mat=timber_dark, segments=5, smooth=False)
        # A low foot keeps the splayed leg planted.
        lp.part("cube", "trestle_foot_%d_%d" % (sx, sy),
                (x, sy * 0.72, 0.035), (0.130, 0.090, 0.070),
                mat=timber_dark)
    lp.part("cube", "trestle_top_%d" % sx, (x, 0, 0.80),
            (0.100, 1.02, 0.100), mat=timber)
    # A diagonal brace under the top rail.
    lp.limb("trestle_brace_%d" % sx, (x, -0.46, 0.30), (x, 0.10, 0.76),
            0.028, 0.022, mat=timber_dark, segments=4, smooth=False)

# --- log: barked, tapered, resting in the trestle saddles ----------------------
lp.part("cone", "log", (0, 0, 1.045), radius=0.210, radius2=0.185,
        depth=2.50, rot=(0, 90, 0), segments=10, mat=bark)
for name, x in (("log_end_neg", -1.251), ("log_end_pos", 1.251)):
    lp.part("cylinder", name, (x, 0, 1.045), radius=0.140, depth=0.014,
            rot=(0, 90, 0), segments=10, mat=heartwood)

# --- long two-man pit saw leaning against the log ------------------------------
# Built lying along X around the origin, then rotated about Y and pivoted.
saw_parts = []
saw_parts.append(lp.part("cube", "pit_saw_blade", (0, 0, 0.014),
                         (1.50, 0.050, 0.014), mat=iron))
saw_parts.append(lp.part("cube", "pit_saw_rail", (0, 0, 0.100),
                         (1.28, 0.050, 0.050), mat=timber))
for sx in (-1, 1):
    saw_parts.append(lp.part("cube", "pit_saw_post_%d" % sx,
                             (sx * 0.60, 0, 0.058),
                             (0.042, 0.042, 0.090), mat=timber))
    saw_parts.append(lp.part("cylinder", "pit_saw_handle_%d" % sx,
                             (sx * 0.82, 0.060, 0.070),
                             radius=0.030, depth=0.20, rot=(90, 0, 0),
                             segments=6, mat=timber))
saw_xform = (mathutils.Matrix.Translation((1.32, -0.40, 0.520)) @
             mathutils.Matrix.Rotation(math.radians(42), 4, "Y"))
for obj in saw_parts:
    obj.data.transform(saw_xform)
    obj.data.update()

# --- sawdust: two faceted mounds at the pit edge ------------------------------
for name, (x, y), radii, seed in (
        ("sawdust_0", (-0.55, -0.95), (0.34, 0.25, 0.15), 61),
        ("sawdust_1", (0.20, -1.02), (0.22, 0.18, 0.10), 62)):
    obj = lp.part("ico", name, (x, y, radii[2] * 0.55), radii, mat=sawdust)
    r = random.Random(seed)
    lp.deform(obj, lambda v, _r=r: V((
        v.x + _r.uniform(-0.02, 0.02),
        v.y + _r.uniform(-0.02, 0.02),
        v.z + _r.uniform(-0.01, 0.01))))

# --- sawdust scatter along the cut line ---------------------------------------
for k in range(3):
    lp.part("cube", "sawdust_chip_%d" % k,
            (rng.uniform(-1.3, 1.3), rng.uniform(-0.35, -0.10),
             0.012 + 0.002 * k),
            (0.09, 0.06, 0.018), rot=(0, 0, rng.uniform(0, 60)), mat=sawdust)


def drop_to_ground():
    lo = min(v.co.z for o in bpy.context.scene.objects
             if o.type == "MESH" for v in o.data.vertices)
    for o in [x for x in bpy.context.scene.objects if x.type == "MESH"]:
        lp.deform(o, lambda v: V((v.x, v.y, v.z - lo)))


drop_to_ground()


# --- triangle count of the evaluated meshes ------------------------------------
def triangle_count():
    depsgraph = bpy.context.evaluated_depsgraph_get()
    total = 0
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        ev = obj.evaluated_get(depsgraph)
        mesh = ev.to_mesh()
        mesh.calc_loop_triangles()
        total += len(mesh.loop_triangles)
        ev.to_mesh_clear()
    return total


os.makedirs(os.path.dirname(OUT), exist_ok=True)
lp.save_blend(BLEND_PATH)
lp.export_glb(OUT)
print("EXPORTED", OUT, "tris=%d" % triangle_count())
if PREVIEW:
    lp.preview(PREVIEW)
