"""Crate: a 0.6 m slatted wooden crate with dark corner posts (faceted low-poly prop).

blender -b -P asset-src/props/crate.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the crate rests on Z=0.

Four corner posts, top and bottom rails on each side, and three horizontal
slats per side leave the corners and gaps reading as a built crate.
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
    HERE, "..", "..", "assets", "models", "props", "crate.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "props", "crate.blend")
V = mathutils.Vector

lp.reset()

timber = lp.mat("Timber", "#9a6a42", roughness=0.85)
timber_dark = lp.mat("TimberDark", "#5a3a24", roughness=0.9)

# --- corner posts: dark verticals at all four corners -------------------------
for sx in (-1, 1):
    for sy in (-1, 1):
        lp.part("cube", "post_%d_%d" % (sx, sy),
                (sx * 0.275, sy * 0.275, 0.3),
                (0.05, 0.05, 0.6), mat=timber_dark)

# --- slats: three horizontal boards per side ----------------------------------
for z in (0.10, 0.30, 0.50):
    for sy in (-1, 1):
        lp.part("cube", "slat_y_%d_%d" % (int(z * 100), sy),
                (0, sy * 0.295, z), (0.6, 0.022, 0.115), mat=timber)
    for sx in (-1, 1):
        lp.part("cube", "slat_x_%d_%d" % (int(z * 100), sx),
                (sx * 0.295, 0, z), (0.022, 0.6, 0.115), mat=timber)

# --- top and bottom rails around the rim --------------------------------------
for z in (0.025, 0.575):
    for sy in (-1, 1):
        lp.part("cube", "rail_y_%d_%d" % (int(z * 1000), sy),
                (0, sy * 0.275, z), (0.6, 0.05, 0.05), mat=timber)
    for sx in (-1, 1):
        lp.part("cube", "rail_x_%d_%d" % (int(z * 1000), sx),
                (sx * 0.275, 0, z), (0.05, 0.6, 0.05), mat=timber)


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
