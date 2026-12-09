"""Brakewood Stump: the same species felled to a 0.5 m stump (faceted low-poly).

blender -b -P asset-src/nature/brakewood_stump.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the stump stands on Z=0.

A tapered bark cylinder, a pale heartwood cut face with a dark growth ring,
and four exposed roots. Every rebuild is identical.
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
    HERE, "..", "..", "assets", "models", "nature", "brakewood_stump.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "nature", "brakewood_stump.blend")
V = mathutils.Vector

lp.reset()

bark = lp.mat("Bark", "#5a3a24", roughness=0.9)
heartwood = lp.mat("Heartwood", "#c9a25a", roughness=0.85)

rng = random.Random(5)

# --- stump: tapered bark cylinder, 0.5 m tall ----------------------------------
lp.part("cone", "stump_body", (0, 0, 0.25), radius=0.34, radius2=0.27,
        depth=0.5, segments=10, mat=bark)

# --- cut face: pale heartwood disc with a dark growth ring ---------------------
lp.part("cylinder", "cut_face", (0, 0, 0.507), radius=0.245, depth=0.018,
        segments=10, mat=heartwood)
lp.part("torus", "growth_ring", (0, 0, 0.518), radius=0.17, radius2=0.012,
        segments=6, mat=bark)

# --- exposed roots: four tapered roots gripping the ground ---------------------
for k in range(4):
    ang = math.radians(k * 90 + 40)
    r_end = 0.58 + rng.uniform(0.0, 0.14)
    lp.limb("root_%d" % k,
            (0.26 * math.cos(ang), 0.26 * math.sin(ang), 0.14),
            (r_end * math.cos(ang), r_end * math.sin(ang), 0.02),
            0.085, 0.018, mat=bark, segments=5, smooth=False)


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
