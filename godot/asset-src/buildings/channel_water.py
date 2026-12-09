"""Channel water: one metre of moving water that sits inside a lined channel.

Tiles along +X. Z up; the surface sits at Z=0.17 inside channel_lined.
blender -b -P asset-src/buildings/channel_water.py -- [out.glb] [preview.png] [--blend <path>]
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("buildings", "channel_water")
lp.reset()

water = lp.mat("Water", "#3f8fa6", roughness=0.08)
foam = lp.mat("Foam", "#cfe9ef", roughness=0.3)
lp.part("cube", "surface", (0, 0, 0.17), scale=(1.0, 0.56, 0.02), mat=water)
for i, (x, y) in enumerate(((-0.3, -0.12), (0.1, 0.15), (0.35, -0.05))):
    lp.part("cube", "ripple_%d" % i, (x, y, 0.182), scale=(0.18, 0.03, 0.006), mat=foam)

lp.finish(OUT, PREVIEW, BLEND)
