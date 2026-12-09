"""Outcrop: a low cluster of slate boulders with a freshly cut face (nature).

blender -b -P asset-src/nature/outcrop.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the outcrop rests on Z=0.

Five faceted boulders in two slate greys, jittered from seeded noise, with a
pale quarry-cut patch on the front face. Every rebuild is identical.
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
    HERE, "..", "..", "assets", "models", "nature", "outcrop.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "nature", "outcrop.blend")
V = mathutils.Vector

lp.reset()

stone = lp.mat("Stone", "#6f7378", roughness=0.9)
stone_dark = lp.mat("StoneDark", "#4f5358", roughness=0.9)
stone_cut = lp.mat("StoneCut", "#d8d0bc", roughness=0.8)


def boulder(name, centre, radii, material, seed, jitter=0.06):
    """A faceted, jittered boulder, then lifted so its base sits near Z=0."""
    obj = lp.part("sphere", name, centre, radii,
                  segments=7, rings=4, mat=material)
    r = random.Random(seed)

    def wobble(v):
        return V((v.x + r.uniform(-jitter, jitter),
                  v.y + r.uniform(-jitter, jitter),
                  v.z + r.uniform(-jitter, jitter)))

    lp.deform(obj, wobble)
    return obj


# --- boulders: five chunks, the tallest toward the back (+Y) --------------------
boulder("boulder_0", (-0.58, 0.10, 0.30), (0.48, 0.44, 0.40), stone, 21)
boulder("boulder_1", (0.12, -0.06, 0.44), (0.58, 0.50, 0.55), stone, 22)
boulder("boulder_2", (0.70, 0.14, 0.26), (0.40, 0.36, 0.34), stone_dark, 23)
boulder("boulder_3", (-0.18, 0.34, 0.22), (0.36, 0.30, 0.28), stone_dark, 24)
boulder("boulder_4", (0.34, 0.40, 0.34), (0.34, 0.30, 0.32), stone, 25)

# --- rubble at the skirt -------------------------------------------------------
boulder("rubble_0", (-0.98, -0.18, 0.11), (0.15, 0.13, 0.12), stone_dark, 26, 0.03)
boulder("rubble_1", (0.98, -0.08, 0.12), (0.16, 0.14, 0.13), stone, 27, 0.03)
boulder("rubble_2", (0.02, 0.56, 0.10), (0.14, 0.13, 0.11), stone_dark, 28, 0.03)

# --- freshly quarried face: a pale flat patch proud of the front boulder -------
patch = lp.part("sphere", "cut_face", (0.12, -0.50, 0.46),
                (0.40, 0.055, 0.36), segments=7, rings=4, mat=stone_cut)
patch_rng = random.Random(31)
lp.deform(patch, lambda v: V((
    v.x + patch_rng.uniform(-0.03, 0.03),
    v.y,
    v.z + 0.02 * abs(v.x))))

# --- pale chips knocked off the cut face ---------------------------------------
for name, loc, radii, seed in (
        ("chip_0", (-0.20, -0.56, 0.09), (0.09, 0.07, 0.06), 41),
        ("chip_1", (0.36, -0.55, 0.08), (0.07, 0.06, 0.05), 42)):
    boulder(name, loc, radii, stone_cut, seed, 0.015)


def drop_to_ground():
    lo = min(v.co.z for o in bpy.context.scene.objects
             if o.type == "MESH" for v in o.data.vertices)
    for o in [x for x in bpy.context.scene.objects if x.type == "MESH"]:
        lp.deform(o, lambda v: V((v.x, v.y, v.z - lo)))


drop_to_ground()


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
