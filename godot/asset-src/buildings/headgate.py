"""Headgate: stone cheeks, a plank sluice board in grooves and a lifting bar.

Sits across a channel running along +X (the board spans Y). Z up, rests on Z=0.
blender -b -P asset-src/buildings/headgate.py -- [out.glb] [preview.png] [--blend <path>]
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("buildings", "headgate")
lp.reset()

stone = lp.mat("Stone", "#8d8a83")
wood = lp.mat("Timber", "#7a5232")
plank = lp.mat("Plank", "#a07446")
iron = lp.mat("Iron", "#5b5f66", roughness=0.45, metallic=0.6)
random.seed(3)
for side in (-1, 1):
    for k in range(3):
        z = 0.12 + k * 0.22
        lp.part("cube", "block_%d_%d" % (side, k), (random.uniform(-0.02, 0.02), side * 0.5, z),
                scale=(0.5, 0.34, 0.22), rot=(0, 0, random.uniform(-4, 4)), mat=stone)
    lp.part("cube", "cap_%d" % side, (0, side * 0.5, 0.74), scale=(0.56, 0.4, 0.06), mat=stone)
    lp.part("cube", "groove_%d" % side, (0.05, side * 0.31, 0.38), scale=(0.04, 0.04, 0.7), mat=wood)
lp.part("cube", "board", (0.05, 0, 0.3), scale=(0.05, 0.6, 0.42), mat=plank)
lp.part("cube", "board_rail", (0.08, 0, 0.42), scale=(0.02, 0.6, 0.05), mat=wood)
lp.part("cube", "beam", (0.05, 0, 0.86), scale=(0.1, 1.3, 0.1), mat=wood)
lp.part("cylinder", "rod", (0.05, 0, 0.64), radius=0.018, depth=0.44, segments=6, mat=iron)
lp.part("cube", "handle", (0.05, 0, 0.96), scale=(0.05, 0.3, 0.04), mat=wood)
lp.part("cube", "sill", (0, 0, 0.03), scale=(0.6, 0.66, 0.06), mat=stone)

lp.finish(OUT, PREVIEW, BLEND)
