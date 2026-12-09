"""Dried Meat: dark strips of jerky bundled with twine.

blender -b -P asset-src/props/dried_meat.py -- [out.glb] [preview.png] [--blend <path>]
Z up, front -Y, rests on Z=0.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("props", "dried_meat")
lp.reset()


jerky = lp.mat("Jerky", "#5a2a1c", roughness=0.9)
twine = lp.mat("Rope", "#c9a46a")
for n in range(5):
    lp.part("cube", "strip_%d" % n, (0, -0.06 + n * 0.03, 0.012 + (n % 2) * 0.01), (0.26, 0.028, 0.01), rot=(0, (n % 3 - 1) * 4, (n - 2) * 3), mat=jerky)
lp.part("torus", "tie", (0, 0, 0.022), (0.3, 1.0, 1.0), radius=0.1, radius2=0.007, rot=(0, 90, 0), segments=6, mat=twine)

lp.finish(OUT, PREVIEW, BLEND)
