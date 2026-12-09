"""Marrow Shard: a cluster of three glowing crystals on a small slate base.

blender -b -P asset-src/props/marrow_shard.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the base rests on Z=0.

Each crystal is a short hexagonal prism capped by a pointed tip, tilted at a
different angle. The slate base gets a seeded jitter for a chipped silhouette.
"""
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
    HERE, "..", "..", "assets", "models", "props", "marrow_shard.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "props", "marrow_shard.blend")
V = mathutils.Vector

lp.reset()

marrow = lp.mat("Marrow", "#7ff0d8", roughness=0.3,
                emission="#7ff0d8", strength=2.0)
slate = lp.mat("Slate", "#6f7378", roughness=0.9)

# --- slate base: shallow chipped disc -----------------------------------------
base = lp.part("cylinder", "slate_base", (0, 0, 0.0175), radius=0.16,
               depth=0.035, segments=7, mat=slate)
rng = random.Random(11)


def chip(v):
    return V((v.x + rng.uniform(-0.018, 0.018),
              v.y + rng.uniform(-0.018, 0.018),
              v.z))


lp.deform(base, chip)
min_z = min(v.co.z for v in base.data.vertices)
lp.deform(base, lambda v: V((v.x, v.y, v.z - min_z)))

# --- crystals: hexagonal shafts with pointed tips -----------------------------
for n, (x, y, height, tilt_x, tilt_y) in enumerate((
        (-0.055, 0.015, 0.20, 5, -8),
        (0.060, -0.030, 0.15, -7, 6),
        (0.005, 0.075, 0.11, 4, 12))):
    shaft = height * 0.6
    tip = height * 0.4
    lp.part("cylinder", "crystal_%d_shaft" % n, (x, y, 0.03 + shaft / 2),
            radius=0.042, depth=shaft, rot=(tilt_x, tilt_y, 0),
            segments=6, mat=marrow)
    lp.part("cone", "crystal_%d_tip" % n, (x, y, 0.03 + shaft + tip / 2),
            radius=0.042, radius2=0.0, depth=tip, rot=(tilt_x, tilt_y, 0),
            segments=6, mat=marrow)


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
