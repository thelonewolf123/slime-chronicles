"""Iron Hoe: a long ash haft with a forged blade set at a right angle.

blender -b -P asset-src/props/hoe_iron.py -- [out.glb] [preview.png] [--blend <path>]
Z up, front -Y, rests on Z=0.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("props", "hoe_iron")
lp.reset()


wood = lp.mat("Timber", "#8a5a34")
iron = lp.mat("Iron", "#5b5f66", roughness=0.45, metallic=0.6)
# Lying on the ground along X.
lp.part("cylinder", "haft", (0, 0, 0.025), radius=0.022, depth=1.25, rot=(0, 90, 0), segments=6, mat=wood)
lp.part("cylinder", "collar", (0.6, 0, 0.025), radius=0.03, depth=0.06, rot=(0, 90, 0), segments=6, mat=iron)
lp.part("cube", "blade_neck", (0.64, 0, 0.06), (0.04, 0.03, 0.08), mat=iron)
lp.part("cube", "blade", (0.66, 0, 0.1), (0.16, 0.12, 0.012), rot=(0, 75, 0), mat=iron)

lp.finish(OUT, PREVIEW, BLEND)
