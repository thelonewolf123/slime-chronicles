"""Spring pool: the brook intake, a rock-ringed pool with reeds and an outflow lip.

Z up, ground at Z=0, about 2.6 m across; the outflow faces +X.
blender -b -P asset-src/nature/spring_pool.py -- [out.glb] [preview.png] [--blend <path>]
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("nature", "spring_pool")
lp.reset()

water = lp.mat("Water", "#3f8fa6", roughness=0.08)
rock = lp.mat("Stone", "#7e7b74")
moss = lp.mat("Moss", "#5f7f3a")
reed = lp.mat("Reed", "#7f9a48")
lp.part("cylinder", "pool", (0, 0, 0.05), radius=1.15, depth=0.04, segments=14, mat=water)
lp.part("cylinder", "bed", (0, 0, 0.01), radius=1.3, depth=0.02, segments=14, mat=lp.mat("WetSoil", "#3d2a1c"))
random.seed(11)
n = 13
for i in range(n):
    a = math.tau * i / n
    if abs(math.atan2(math.sin(a), math.cos(a))) < 0.35:
        continue   # the outflow gap faces +X
    r = 1.25 + random.uniform(-0.06, 0.08)
    s = random.uniform(0.16, 0.26)
    lp.part("ico", "rock_%d" % i, (math.cos(a) * r, math.sin(a) * r, s * 0.45),
            scale=(s * 1.3, s, s * 0.8), rot=(0, 0, math.degrees(a)), mat=moss if i % 4 == 0 else rock)
for i in range(7):
    a = random.uniform(1.2, 5.1)
    r = random.uniform(0.85, 1.05)
    h = random.uniform(0.35, 0.6)
    lp.part("cone", "reed_%d" % i, (math.cos(a) * r, math.sin(a) * r, h * 0.5), radius=0.02, radius2=0.004,
            depth=h, rot=(random.uniform(-8, 8), random.uniform(-8, 8), 0), segments=4, mat=reed)

lp.finish(OUT, PREVIEW, BLEND)
