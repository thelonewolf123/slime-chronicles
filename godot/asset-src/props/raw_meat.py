"""Raw Meat: a thick red slab with a fat rim and a bone end.

blender -b -P asset-src/props/raw_meat.py -- [out.glb] [preview.png] [--blend <path>]
Z up, front -Y, rests on Z=0.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("props", "raw_meat")
lp.reset()


meat = lp.mat("Meat", "#a83a34", roughness=0.6)
fat = lp.mat("Fat", "#e8d2b8")
bone = lp.mat("Bone", "#efe6d2")
lp.part("sphere", "slab", (0, 0, 0.05), (0.15, 0.1, 0.05), segments=10, rings=5, mat=meat)
lp.part("torus", "rim", (0, 0, 0.05), (1.0, 0.68, 0.9), radius=0.15, radius2=0.015, segments=8, mat=fat)
lp.part("cylinder", "bone", (0.18, 0, 0.05), radius=0.02, depth=0.14, rot=(0, 90, 0), segments=6, mat=bone)
lp.part("ico", "knob", (0.25, 0, 0.05), (0.03, 0.03, 0.03), mat=bone)

lp.finish(OUT, PREVIEW, BLEND)
