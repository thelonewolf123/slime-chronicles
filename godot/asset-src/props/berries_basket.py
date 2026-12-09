"""Berries Basket: a shallow woven basket heaped with small berries and leaves.

blender -b -P asset-src/props/berries_basket.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the basket rests on Z=0.

A 10-sided tapered cylinder with its top cap removed forms the open basket,
finished with a rolled rim and one weave band. Fourteen faceted berries and
three leaves are scattered with a fixed seed so every rebuild is identical.
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import bmesh  # noqa: E402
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
    HERE, "..", "..", "assets", "models", "props", "berries_basket.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "props", "berries_basket.blend")
V = mathutils.Vector

lp.reset()

wicker = lp.mat("Wicker", "#9a6a42", roughness=0.9)
berry = lp.mat("Berry", "#a8452f", roughness=0.65)
leaf = lp.mat("Leaf", "#5f8a3a", roughness=0.8)


def open_top(obj, cutoff):
    """Delete the cap faces above `cutoff` so the cylinder reads as a basket."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    caps = [f for f in bm.faces if f.calc_center_median().z > cutoff]
    bmesh.ops.delete(bm, geom=caps, context="FACES_ONLY")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


# --- basket: open-top 10-sided tapered cylinder --------------------------------
basket = lp.part("cone", "basket_body", (0, 0, 0.09), radius=0.14, radius2=0.20,
                 depth=0.18, segments=10, mat=wicker)
open_top(basket, 0.17)

# Rolled rim and one weave band around the outside.
lp.part("torus", "basket_rim", (0, 0, 0.18), radius=0.20, radius2=0.016,
        segments=10, mat=wicker)
lp.part("torus", "basket_weave", (0, 0, 0.085), radius=0.172, radius2=0.012,
        segments=10, mat=wicker)

# --- berries: fourteen faceted icospheres heaped above the rim ----------------
rng = random.Random(23)
for n in range(14):
    angle = rng.uniform(0.0, 6.283185307)
    r = 0.12 * (rng.random() ** 0.5)
    z = 0.15 + 0.06 * (1.0 - (r / 0.12) ** 2) + rng.uniform(-0.006, 0.006)
    s = rng.uniform(0.036, 0.048)
    lp.part("ico", "berry_%02d" % n,
            (r * math.cos(angle), r * math.sin(angle), z),
            (s, s, s * rng.uniform(0.85, 1.0)), mat=berry)

# --- leaves: three small flat leaves resting on the heap ---------------------
for n, (angle, tilt) in enumerate(((0.4, 18), (2.6, -14), (4.7, 9))):
    lp.part("ico", "leaf_%d" % n,
            (0.055 * math.cos(angle), 0.055 * math.sin(angle),
             0.205 + 0.012 * n),
            (0.055, 0.028, 0.012), rot=(0, tilt, 12 + n * 40), mat=leaf)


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
