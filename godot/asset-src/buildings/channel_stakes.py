"""Channel stakes: one metre of a staked channel line (two pegs and taut cord).

Tiles along +X (the channel runs along X; Z up, rests on Z=0).
blender -b -P asset-src/buildings/channel_stakes.py -- [out.glb] [preview.png] [--blend <path>]
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("buildings", "channel_stakes")
lp.reset()

wood = lp.mat("Timber", "#9a6a3c")
cord = lp.mat("Cord", "#e6d3a3")
for y in (-0.6, 0.6):
    lp.part("cone", "peg_%d" % int(y * 10), (0, y, 0.14), radius=0.025, radius2=0.012, depth=0.28, segments=5, mat=wood)
    lp.part("cube", "cord_%d" % int(y * 10), (0, y, 0.22), scale=(1.0, 0.01, 0.01), mat=cord)
lp.part("cube", "scribe", (0, 0, 0.004), scale=(1.0, 0.05, 0.008), mat=lp.mat("Soil", "#5a3d26"))

lp.finish(OUT, PREVIEW, BLEND)
