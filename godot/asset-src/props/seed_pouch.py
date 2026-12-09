"""Seed Pouch: a small drawstring leather pouch with a few seeds spilled beside it.

blender -b -P asset-src/props/seed_pouch.py -- [out.glb] [preview.png] [--blend <path>]
Z up, front -Y, rests on Z=0.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("props", "seed_pouch")
lp.reset()


leather = lp.mat("Leather", "#7a4f2e")
cord = lp.mat("Rope", "#c9a46a")
seed = lp.mat("Seed", "#d1b064")
lp.part("sphere", "pouch", (0, 0, 0.07), (0.08, 0.08, 0.075), segments=8, rings=5, mat=leather)
lp.part("cone", "gather", (0, 0, 0.16), radius=0.035, radius2=0.05, depth=0.05, segments=8, mat=leather)
lp.part("torus", "string", (0, 0, 0.145), radius=0.036, radius2=0.008, segments=6, mat=cord)
rng = random.Random(5)
for n in range(5):
    lp.part("ico", "seed_%d" % n, (0.11 + rng.uniform(0, 0.06), rng.uniform(-0.05, 0.05), 0.008), (0.012, 0.007, 0.006), rot=(0, 0, rng.uniform(0, 180)), mat=seed)

lp.finish(OUT, PREVIEW, BLEND)
