"""Cooked Meal: a clay bowl of steaming stew.

blender -b -P asset-src/props/cooked_meal.py -- [out.glb] [preview.png] [--blend <path>]
Z up, front -Y, rests on Z=0.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("props", "cooked_meal")
lp.reset()


clay = lp.mat("Clay", "#a45b3a")
stew = lp.mat("Stew", "#8a4f26", roughness=0.4)
bits = lp.mat("Veg", "#d8a040")
lp.part("cone", "bowl", (0, 0, 0.06), radius=0.07, radius2=0.13, depth=0.12, segments=10, mat=clay)
lp.part("torus", "lip", (0, 0, 0.12), radius=0.13, radius2=0.012, segments=10, mat=clay)
lp.part("cylinder", "surface", (0, 0, 0.11), radius=0.12, depth=0.01, segments=10, mat=stew)
rng = random.Random(3)
for n in range(5):
    a = rng.uniform(0, 6.28)
    lp.part("cube", "chunk_%d" % n, (0.06 * math.cos(a), 0.06 * math.sin(a), 0.118), (0.025, 0.02, 0.012), rot=(0, 0, rng.uniform(0, 90)), mat=bits)

lp.finish(OUT, PREVIEW, BLEND)
