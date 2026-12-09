"""Plank Bundle: six sawn planks stacked 3x2 and bound with two rope bands.

blender -b -P asset-src/props/plank_bundle.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the bundle rests on Z=0.

Each plank is 1.4 x 0.18 x 0.04 m. Three layers of two planks, with rope straps
wrapping top, bottom and both long sides at either end. Deterministic.
"""
import os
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
    HERE, "..", "..", "assets", "models", "props", "plank_bundle.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "props", "plank_bundle.blend")
V = mathutils.Vector

lp.reset()

timber = lp.mat("Timber", "#9a6a42", roughness=0.85)
rope = lp.mat("Rope", "#c9a25a", roughness=0.9)

# --- planks: 2 across (Y) x 3 layers (Z) ---------------------------------------
for layer in range(3):
    for side in (-1, 1):
        lp.part("cube", "plank_%d_%d" % (layer, side),
                (0, side * 0.09, 0.02 + layer * 0.04),
                (1.4, 0.18, 0.04), mat=timber)

# --- rope bands: four strips wrapping each end ---------------------------------
for band, x in enumerate((-0.42, 0.42)):
    lp.part("cube", "rope_%d_top" % band, (x, 0, 0.128),
            (0.05, 0.38, 0.016), mat=rope)
    lp.part("cube", "rope_%d_bottom" % band, (x, 0, 0.008),
            (0.05, 0.38, 0.016), mat=rope)
    for side in (-1, 1):
        lp.part("cube", "rope_%d_side_%d" % (band, side), (x, side * 0.19, 0.068),
                (0.05, 0.016, 0.136), mat=rope)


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
