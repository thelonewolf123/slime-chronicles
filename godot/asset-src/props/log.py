"""Log: a felled log, debarked at the ends, lying along X (faceted low-poly prop).

blender -b -P asset-src/props/log.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the log rests on Z=0.

An 8-sided, slightly tapered cylinder with lighter heartwood discs on the sawn
end caps. Every rebuild is identical.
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
    HERE, "..", "..", "assets", "models", "props", "log.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "props", "log.blend")
V = mathutils.Vector

lp.reset()

bark = lp.mat("Bark", "#5a3a24", roughness=0.9)
heartwood = lp.mat("Heartwood", "#c9a25a", roughness=0.85)

# --- log: 8-sided tapered cylinder lying along X, radius 0.16 m ------------------
# The cone points +Z before rotation; rotating 90 deg about Y lays it along +X,
# so the wider base stays at -X and the log tapers toward +X.
lp.part("cone", "log_body", (0, 0, 0.16), radius=0.16, radius2=0.145,
        depth=1.6, rot=(0, 90, 0), segments=8, mat=bark)

# --- sawn end caps: lighter heartwood discs inside the bark ring ----------------
for name, x in (("end_neg", -0.801), ("end_pos", 0.801)):
    lp.part("cylinder", name, (x, 0, 0.16), radius=0.108, depth=0.012,
            rot=(0, 90, 0), segments=8, mat=heartwood)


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
