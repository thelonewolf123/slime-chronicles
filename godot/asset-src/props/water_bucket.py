"""Water Bucket: a stave bucket with iron bands, a rope handle and water inside.

blender -b -P asset-src/props/water_bucket.py -- [out.glb] [preview.png] [--blend <path>]
Z up, front -Y, rests on Z=0.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("props", "water_bucket")
lp.reset()


wood = lp.mat("Timber", "#8a5a34")
iron = lp.mat("Iron", "#5b5f66", roughness=0.45, metallic=0.6)
water = lp.mat("Water", "#3f8fa6", roughness=0.15)
lp.part("cone", "body", (0, 0, 0.14), radius=0.13, radius2=0.16, depth=0.28, segments=10, mat=wood)
for z in (0.05, 0.23):
    lp.part("torus", "band_%d" % int(z * 100), (0, 0, z), radius=0.13 + z * 0.11, radius2=0.01, segments=10, mat=iron)
lp.part("cylinder", "water", (0, 0, 0.25), radius=0.145, depth=0.01, segments=10, mat=water)
lp.part("torus", "handle", (0, 0, 0.28), (1.0, 1.0, 1.0), radius=0.16, radius2=0.008, rot=(90, 0, 0), segments=8, mat=iron)

lp.finish(OUT, PREVIEW, BLEND)
