"""Stockpile Marker: a staked claim with a cloth pennant and a coil of rope.

blender -b -P asset-src/props/stockpile_marker.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the marker rests on Z=0.

A single 0.9 m wooden stake carries a red pennant, with two rope loops coiled
at its foot. The pennant is tapered to a point with a deterministic deform.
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
    HERE, "..", "..", "assets", "models", "props", "stockpile_marker.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "props", "stockpile_marker.blend")
V = mathutils.Vector

lp.reset()

timber = lp.mat("Timber", "#9a6a42", roughness=0.85)
cloth = lp.mat("Cloth", "#a8452f", roughness=0.75)
rope = lp.mat("Rope", "#c9a25a", roughness=0.9)

# --- stake: 0.9 m tapered wooden post -----------------------------------------
lp.part("cone", "stake", (0, 0, 0.45), radius=0.05, radius2=0.032,
        depth=0.9, segments=6, mat=timber)

# --- pennant: flat cloth tapering to a point on the free (+X) end --------------
flag = lp.part("cube", "pennant", (0.175, 0, 0.74), (0.32, 0.014, 0.20),
               mat=cloth)


def taper(v):
    # 1.0 at the pole, 0.35 at the free end: a simple triangular pennant.
    t = (v.x - 0.015) / 0.32
    t = max(0.0, min(1.0, t))
    factor = 1.0 - 0.65 * t
    return V((v.x, v.y, 0.74 + (v.z - 0.74) * factor))


lp.deform(flag, taper)

# --- rope coil at the foot: two flat loops ------------------------------------
lp.part("torus", "coil_low", (0, 0, 0.018), radius=0.095, radius2=0.018,
        segments=8, mat=rope)
lp.part("torus", "coil_high", (0, 0, 0.048), radius=0.072, radius2=0.016,
        segments=8, mat=rope)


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
