"""Channel trench: one metre of freshly dug ditch with spoil banks either side.

Tiles along +X. Z up, ground at Z=0 (the bed reads as sunk by the banks).
blender -b -P asset-src/buildings/channel_trench.py -- [out.glb] [preview.png] [--blend <path>]
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("buildings", "channel_trench")
lp.reset()

bed = lp.mat("WetSoil", "#3d2a1c")
bank = lp.mat("Soil", "#6b4a2e")
lp.part("cube", "bed", (0, 0, 0.01), scale=(1.0, 0.7, 0.02), mat=bed)
for side in (-1, 1):
    lp.part("cylinder", "bank_%d" % side, (0, side * 0.62, 0.0), scale=(0.32, 0.55, 1.0),
            rot=(0, 90, 0), radius=0.5, depth=1.0, segments=7, mat=bank)
    lp.part("cube", "wall_%d" % side, (0, side * 0.36, 0.06), scale=(1.0, 0.03, 0.12), rot=(side * 18, 0, 0), mat=bed)
random.seed(7)
for i in range(4):
    x = -0.4 + i * 0.27
    lp.part("ico", "clod_%d" % i, (x, random.choice((-1, 1)) * random.uniform(0.75, 0.9), 0.09),
            scale=(0.07, 0.06, 0.05), mat=bank)

lp.finish(OUT, PREVIEW, BLEND)
