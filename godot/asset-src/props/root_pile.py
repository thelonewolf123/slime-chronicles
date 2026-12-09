"""Root Pile: four knobbly tubers heaped together.

blender -b -P asset-src/props/root_pile.py -- [out.glb] [preview.png] [--blend <path>]
Z up, front -Y, rests on Z=0.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("props", "root_pile")
lp.reset()


skin = lp.mat("Root", "#b8692e")
dark = lp.mat("RootDark", "#7b4a26")
top = lp.mat("Leaf", "#5f8a3a")
rng = random.Random(11)
spots = [(0, 0, 0.05, 0), (0.1, 0.04, 0.045, 40), (-0.08, 0.06, 0.04, -30), (0.02, -0.02, 0.12, 80)]
for n, (x, y, z, r) in enumerate(spots):
    lp.part("ico", "root_%d" % n, (x, y, z), (0.09, 0.045, 0.045), rot=(0, rng.uniform(-10, 10), r), mat=skin if n % 2 == 0 else dark)
    lp.part("cone", "tip_%d" % n, (x + 0.1 * math.cos(math.radians(r)), y + 0.1 * math.sin(math.radians(r)), z), radius=0.02, depth=0.07, rot=(0, 90, r), segments=5, mat=dark)
lp.part("cone", "leaves", (0.02, -0.02, 0.19), radius=0.04, radius2=0.0, depth=0.1, segments=5, mat=top)

lp.finish(OUT, PREVIEW, BLEND)
