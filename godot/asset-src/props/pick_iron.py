"""Iron Pick: a 0.8 m double-pointed pick lying on the ground, haft along X.

blender -b -P asset-src/props/pick_iron.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the pick rests flat on Z=0.

A tapered timber haft, a small iron eye socket and two long tapered points
swept along +/-Y. Every rebuild is identical.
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
    HERE, "..", "..", "assets", "models", "props", "pick_iron.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "props", "pick_iron.blend")
V = mathutils.Vector

lp.reset()

timber = lp.mat("Timber", "#9a6a42", roughness=0.85)
iron = lp.mat("Iron", "#6f7378", roughness=0.45, metallic=0.6)

# --- haft: 6-sided shaft lying along X -----------------------------------------
lp.part("cone", "haft", (-0.045, 0, 0.030), radius=0.030, radius2=0.022,
        depth=0.75, rot=(0, 90, 0), segments=6, mat=timber)

# --- eye socket ----------------------------------------------------------------
lp.part("cube", "pick_eye", (0.26, 0, 0.055), (0.085, 0.090, 0.075), mat=iron)

# --- two points: cones swept along +/-Y, tips ground sharp ---------------------
for name, sy, rot_x in (("point_pos", 1, -90), ("point_neg", -1, 90)):
    lp.part("cone", name, (0.26, sy * 0.20, 0.060),
            radius=0.058, radius2=0.007, depth=0.40,
            rot=(rot_x, 0, 0), segments=5, mat=iron)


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
