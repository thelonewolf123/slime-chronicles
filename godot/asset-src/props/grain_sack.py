"""Grain Sack: a tied burlap sack with a tuft of wheat at its neck.

blender -b -P asset-src/props/grain_sack.py -- [out.glb] [preview.png] [--blend <path>]
Z up, front -Y, rests on Z=0.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("props", "grain_sack")
lp.reset()


burlap = lp.mat("Burlap", "#b08d5a", roughness=0.95)
rope = lp.mat("Rope", "#6e5536")
wheat = lp.mat("Wheat", "#d8b44a", roughness=0.8)
lp.part("sphere", "body", (0, 0, 0.2), (0.2, 0.17, 0.21), segments=10, rings=6, mat=burlap)
lp.part("cone", "neck", (0, 0, 0.44), radius=0.08, radius2=0.05, depth=0.1, segments=8, mat=burlap)
lp.part("torus", "tie", (0, 0, 0.43), radius=0.07, radius2=0.015, segments=6, mat=rope)
for n in range(5):
    a = n * 1.2566
    lp.part("cone", "stalk_%d" % n, (0.02 * math.cos(a), 0.02 * math.sin(a), 0.53), radius=0.014, radius2=0.0, depth=0.12, rot=(14 * math.cos(a), 14 * math.sin(a), 0), segments=4, mat=wheat)

lp.finish(OUT, PREVIEW, BLEND)
