"""Lined channel: one metre of plank-lined channel between low earth banks.

Tiles along +X. Z up, ground at Z=0.
blender -b -P asset-src/buildings/channel_lined.py -- [out.glb] [preview.png] [--blend <path>]
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("buildings", "channel_lined")
lp.reset()

plank = lp.mat("Plank", "#a07446")
post = lp.mat("Timber", "#6e4a2a")
bank = lp.mat("Soil", "#6b4a2e")
lp.part("cube", "floor", (0, 0, 0.015), scale=(1.0, 0.6, 0.03), mat=plank)
for side in (-1, 1):
    lp.part("cube", "board_%d" % side, (0, side * 0.31, 0.13), scale=(0.98, 0.04, 0.22), mat=plank)
    lp.part("cube", "post_%d" % side, (0.0, side * 0.35, 0.15), scale=(0.06, 0.06, 0.3), mat=post)
    lp.part("cylinder", "bank_%d" % side, (0, side * 0.62, 0.0), scale=(0.26, 0.5, 1.0),
            rot=(0, 90, 0), radius=0.5, depth=1.0, segments=7, mat=bank)
lp.part("cube", "seam", (0.49, 0, 0.032), scale=(0.02, 0.58, 0.005), mat=post)

lp.finish(OUT, PREVIEW, BLEND)
