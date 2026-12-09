"""Brakewood Sapling: a 1.2 m young tree (faceted low-poly nature).

blender -b -P asset-src/nature/brakewood_sapling.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the sapling stands on Z=0.

A thin leaning stem, one small branch, and two faceted canopy clumps in the
two leaf greens. Every rebuild is identical.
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
    HERE, "..", "..", "assets", "models", "nature", "brakewood_sapling.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "nature", "brakewood_sapling.blend")
V = mathutils.Vector

lp.reset()

bark = lp.mat("Bark", "#5a3a24", roughness=0.9)
leaf = lp.mat("Leaf", "#5f8a3a", roughness=0.9)
leaf_light = lp.mat("LeafLight", "#89a856", roughness=0.9)

rng = random.Random(3)

# --- stem: thin, slightly leaning, with one small branch -----------------------
lp.limb("stem", (0, 0, 0), (0.05, 0.01, 0.82), 0.050, 0.022,
        mat=bark, segments=6, smooth=False)
lp.limb("branch", (0.03, 0.01, 0.56), (0.20, 0.04, 0.86), 0.022, 0.010,
        mat=bark, segments=4, smooth=False)

# --- two small faceted canopy clumps ------------------------------------------
for name, centre, radii, material in (
        ("canopy_main", (0.06, 0.00, 1.00), (0.25, 0.23, 0.21), leaf),
        ("canopy_side", (-0.10, 0.04, 0.88), (0.18, 0.17, 0.15), leaf_light)):
    obj = lp.part("sphere", name, centre, radii,
                  segments=6, rings=4, mat=material)
    lp.deform(obj, lambda v: V((
        v.x + rng.uniform(-0.02, 0.02),
        v.y + rng.uniform(-0.02, 0.02),
        v.z + rng.uniform(-0.02, 0.02))))

# --- a couple of pale leaf tufts for silhouette -------------------------------
for name, loc, radii in (
        ("tuft_0", (0.18, -0.02, 1.13), (0.12, 0.11, 0.09)),
        ("tuft_1", (-0.12, 0.10, 1.00), (0.10, 0.09, 0.08))):
    lp.part("ico", name, loc, radii, mat=leaf_light)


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
