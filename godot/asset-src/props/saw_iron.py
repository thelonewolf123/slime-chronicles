"""Iron Frame Saw: a 0.9 m two-handled saw lying flat on the ground.

blender -b -P asset-src/props/saw_iron.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the saw rests on Z=0.

A thin iron blade tensioned in a light timber frame, with a turned handle at
each end. It lies in the XY plane, blade toward -Y. Every rebuild is identical.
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
    HERE, "..", "..", "assets", "models", "props", "saw_iron.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "props", "saw_iron.blend")
V = mathutils.Vector

lp.reset()

timber = lp.mat("Timber", "#9a6a42", roughness=0.85)
iron = lp.mat("Iron", "#6f7378", roughness=0.45, metallic=0.6)

# --- side rails running in Y at each end of the frame -------------------------
for sx in (-1, 1):
    lp.part("cube", "side_rail_%d" % sx, (sx * 0.36, 0, 0.045),
            (0.040, 0.48, 0.045), mat=timber)

# --- top rail (back) and thin blade (front) ----------------------------------
lp.part("cube", "top_rail", (0, 0.235, 0.050), (0.76, 0.045, 0.050), mat=timber)
lp.part("cube", "blade", (0, -0.235, 0.006), (0.88, 0.055, 0.012), mat=iron)

# --- turned handles at each end, sticking out past the frame -----------------
for sx in (-1, 1):
    lp.part("cylinder", "handle_%d" % sx, (sx * 0.36, 0.335, 0.055),
            radius=0.026, depth=0.19, rot=(90, 0, 0), segments=6, mat=timber)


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
