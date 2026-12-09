"""Shared builder for 2 x 2 m field tiles (MultiMesh instanced: keep cheap).

Soil slab with four furrow ridges along X, then optional plant rows.
"""
import math
import random

import lowpoly as lp


def soil(tone="#4a3324", ridge="#5c4030"):
    dirt = lp.mat("Soil", tone, roughness=1.0)
    hump = lp.mat("SoilRidge", ridge, roughness=1.0)
    lp.part("cube", "slab", (0, 0, 0.015), (2.0, 2.0, 0.03), mat=dirt)
    for n in range(4):
        y = -0.75 + n * 0.5
        lp.part("cylinder", "ridge_%d" % n, (0, y, 0.03), (0.35, 1.0, 1.0), radius=0.13,
                depth=1.96, rot=(0, 90, 0), segments=4, mat=hump)


def rows(name, mat, height, lean=0.0, head=None, per_row=5, seed=1, width=0.03, droop=0.0):
    """Plant tufts on the four ridges: a cone per plant (+ optional head)."""
    rng = random.Random(seed)
    for r in range(4):
        y = -0.75 + r * 0.5
        for k in range(per_row):
            x = -0.8 + k * (1.6 / max(1, per_row - 1)) + rng.uniform(-0.06, 0.06)
            tilt = lean + rng.uniform(-8, 8)
            yaw = rng.uniform(0, 360)
            h = height * rng.uniform(0.85, 1.1)
            lp.part("cone", "%s_%d_%d" % (name, r, k), (x, y, 0.05 + h / 2), radius=width,
                    radius2=0.0, depth=h, rot=(tilt + droop, 0, yaw), segments=3, mat=mat)
            if head is not None:
                # A slim spindle ear on the stalk tip: the cone is rotated
                # about its centre, so the tip is centre + dir * h/2 where
                # dir = Rz(yaw) * Rx(tilt) * +Z.
                t = math.radians(tilt + droop)
                yw = math.radians(yaw)
                d = (math.sin(yw) * math.sin(t), -math.cos(yw) * math.sin(t), math.cos(t))
                cz = 0.05 + h / 2
                lp.part("ico", "%s_head_%d_%d" % (name, r, k),
                        (x + d[0] * h * 0.47, y + d[1] * h * 0.47, cz + d[2] * h * 0.47),
                        (width * 0.9, width * 0.9, h * 0.11),
                        rot=(tilt + droop, 0, yaw), mat=head)
