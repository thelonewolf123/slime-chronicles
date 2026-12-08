"""Stone Block: a quarried, roughly cut stone block item (faceted low-poly prop).

blender -b -P asset-src/props/stone_block.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the block sits on Z=0.

Starts from a cube, bevels its edges, then jitters the vertices with a seeded
random generator so every rebuild is identical.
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
    HERE, "..", "..", "assets", "models", "props", "stone_block.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "props", "stone_block.blend")
V = mathutils.Vector

lp.reset()

stone = lp.mat("Stone", "#9a958c", roughness=0.9)
stone_dark = lp.mat("StoneDark", "#6f6a62", roughness=0.9)

# --- block: bevelled cube with an irregular hand-cut silhouette -----------------
block = lp.part("cube", "stone_block", (0, 0, 0.21), (0.5, 0.45, 0.42), mat=stone)
bevel = block.modifiers.new("Bevel", "BEVEL")
bevel.width = 0.03
bevel.segments = 1
lp._apply_mod(block, bevel)

rng = random.Random(7)


def jitter(v):
    return V((v.x + rng.uniform(-0.015, 0.015),
              v.y + rng.uniform(-0.015, 0.015),
              v.z + rng.uniform(-0.015, 0.015)))


lp.deform(block, jitter)
# Keep the base on Z=0 after jittering.
min_z = min(v.co.z for v in block.data.vertices)
lp.deform(block, lambda v: V((v.x, v.y, v.z - min_z)))

# --- chisel marks: two thin dark boxes on the front (-Y) face -------------------
for name, loc, scale, rot in (
        ("chisel_1", (-0.08, -0.226, 0.14), (0.13, 0.018, 0.014), (0, 18, 0)),
        ("chisel_2", (0.05, -0.226, 0.28), (0.10, 0.018, 0.012), (0, -12, 0))):
    lp.part("cube", name, loc, scale, rot=rot, mat=stone_dark)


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
