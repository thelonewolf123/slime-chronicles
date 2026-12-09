"""Brakewood Tree: the settlement's signature broadleaf (faceted low-poly nature).

blender -b -P asset-src/nature/brakewood_tree.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the tree stands on Z=0.

A leaning, buttressed trunk with exposed roots carries three big faceted
canopy clumps in two greens. Builds are deterministic (seeded Random).
"""
import math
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
    HERE, "..", "..", "assets", "models", "nature", "brakewood_tree.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "nature", "brakewood_tree.blend")
V = mathutils.Vector

lp.reset()

bark = lp.mat("Bark", "#5a3a24", roughness=0.9)
leaf = lp.mat("Leaf", "#5f8a3a", roughness=0.9)
leaf_light = lp.mat("LeafLight", "#89a856", roughness=0.9)

rng = random.Random(11)

# --- trunk: buttressed base, then three leaning segments ------------------------
lp.part("cone", "buttress", (0, 0, 0.5), radius=0.55, radius2=0.30,
        depth=1.0, segments=8, mat=bark)
lp.limb("trunk_low", (0, 0, 0.2), (0.08, 0, 2.0), 0.32, 0.24,
        mat=bark, segments=8, smooth=False)
lp.limb("trunk_mid", (0.08, 0, 2.0), (0.22, 0.02, 4.0), 0.24, 0.16,
        mat=bark, segments=8, smooth=False)
lp.limb("trunk_high", (0.22, 0.02, 4.0), (0.42, 0.04, 5.9), 0.16, 0.08,
        mat=bark, segments=8, smooth=False)

# --- exposed roots: five buttress roots fanned around the base ------------------
for k in range(5):
    ang = math.radians(k * 72 + 18)
    r_end = 0.72 + rng.uniform(0.0, 0.22)
    lp.limb("root_%d" % k,
            (0.24 * math.cos(ang), 0.24 * math.sin(ang), 0.22),
            (r_end * math.cos(ang), r_end * math.sin(ang), 0.03),
            0.10, 0.02, mat=bark, segments=5, smooth=False)

# --- branches reaching into the canopy ------------------------------------------
for name, a, b, ra, rb in (
        ("branch_a", (0.30, 0.00, 5.20), (0.80, 0.12, 6.10), 0.10, 0.04),
        ("branch_b", (-0.05, 0.02, 4.90), (-0.80, 0.28, 5.60), 0.09, 0.03),
        ("branch_c", (0.25, 0.00, 5.30), (1.25, -0.28, 5.60), 0.08, 0.03)):
    lp.limb(name, a, b, ra, rb, mat=bark, segments=5, smooth=False)

# --- canopy: three big faceted clumps, each a few overlapping lobes -------------


def clump(name, centre, radii, material, lobes):
    for j, (offset, k) in enumerate(lobes):
        loc = (centre[0] + offset[0] * radii[0],
               centre[1] + offset[1] * radii[1],
               centre[2] + offset[2] * radii[2])
        obj = lp.part("sphere", "%s_%d" % (name, j), loc,
                      (radii[0] * k, radii[1] * k, radii[2] * k),
                      segments=7, rings=4, mat=material)
        lp.deform(obj, lambda v: V((
            v.x + rng.uniform(-0.05, 0.05),
            v.y + rng.uniform(-0.05, 0.05),
            v.z + rng.uniform(-0.05, 0.05))))


clump("canopy_main", (0.50, 0.10, 6.20), (1.50, 1.35, 1.20), leaf,
      [((0.00, 0.00, 0.00), 1.00),
       ((0.50, 0.30, -0.10), 0.72),
       ((-0.55, -0.22, 0.08), 0.68),
       ((0.05, -0.05, 0.62), 0.55)])
clump("canopy_left", (-0.90, 0.30, 5.80), (1.20, 1.10, 1.00), leaf,
      [((0.00, 0.00, 0.00), 1.00),
       ((0.35, -0.30, 0.10), 0.66),
       ((-0.30, 0.25, 0.25), 0.55)])
clump("canopy_right", (1.35, -0.28, 5.65), (1.05, 0.98, 0.92), leaf_light,
      [((0.00, 0.00, 0.00), 1.00),
       ((-0.30, 0.25, 0.15), 0.66),
       ((0.20, -0.20, 0.40), 0.52)])

# --- pale highlight tufts catching the light on top -----------------------------
for name, loc, radii in (
        ("tuft_0", (0.55, 0.05, 7.30), (0.55, 0.50, 0.38)),
        ("tuft_1", (-1.05, 0.15, 6.55), (0.45, 0.42, 0.32)),
        ("tuft_2", (1.50, -0.35, 6.15), (0.38, 0.35, 0.28))):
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
