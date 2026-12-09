"""Thatch Bundle: a sheaf of reed straw bound twice with cord.

blender -b -P asset-src/props/thatch_bundle.py -- [out.glb] [preview.png] [--blend <path>]
Z up, front -Y, rests on Z=0.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("props", "thatch_bundle")
lp.reset()


straw = lp.mat("Straw", "#cfae5c", roughness=0.95)
cord = lp.mat("Rope", "#7a5a34")
lp.part("cylinder", "sheaf", (0, 0, 0.09), (1.0, 1.0, 1.0), radius=0.09, depth=0.7, rot=(0, 90, 0), segments=8, mat=straw)
lp.part("cone", "tips", (0.42, 0, 0.09), radius=0.1, radius2=0.13, depth=0.14, rot=(0, 90, 0), segments=8, mat=straw)
for x in (-0.18, 0.18):
    lp.part("torus", "tie_%d" % int(x * 100 + 50), (x, 0, 0.09), radius=0.093, radius2=0.012, rot=(0, 90, 0), segments=6, mat=cord)

lp.finish(OUT, PREVIEW, BLEND)
