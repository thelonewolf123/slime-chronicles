"""Wed citizen (1.85 m): slender, lichen-grown elder. Long limbs and fingers,
a long teal robe to mid-shin with a sash, lichen growing on the shoulders.
Barefoot.

Joints mirror citizen_wed.py's rig exactly.
"""
import math

from anatomy import ell, mat, oval_point, union
from outfit import assemble, tunic

SPEC = dict(
    S=(0.145, 0.0, 1.44), E=(0.175, -0.005, 1.20), W=(0.19, -0.02, 0.97),
    H=(0.08, 0.0, 0.96), K=(0.085, 0.0, 0.52), A=(0.085, 0.006, 0.12),
    torso_z=(0.87, 1.51), torso_k=(0.90, 0.92),
    limb_k=0.95, leg_k=0.95, hand_k=1.06, foot_k=(0.95, 1.05, 1.0),
    head_at=(0.0, -0.015, 1.70), head_k=(0.90, 0.92, 1.05),
)

COLORS = dict(Skin="#a8b88a", Hair="#6fa8a0", Tunic="#6fa8a0", Belt="#4f6e5a",
              Lichen="#a8b88a", EyeWhite="#eef2df", Iris="#4f6e5a", EyeDark="#141a12",
              Nails="#c8d0b0", Lips="#7f8f6a")

BUDGET = dict(skin_core=5000, skin_head=17000, skin_arms=15000, skin_legs=10000,
              hair=8000, tunic=9000, lichen=2500, lips=1300, nails_hands=3000, nails_feet=2200)


def dress(body, sc):
    tunic(body, sc, COLORS["Tunic"], hem=0.34, flare=0.022, belt_color=COLORS["Belt"])
    # lichen: flattened rosettes seated on the robe's shoulders and upper back
    secs = body.torso_sections(grow=0.013)
    blobs = []
    for i, (zf, ang, r) in enumerate(((0.93, 70, 0.026), (0.90, 105, 0.022), (0.86, 40, 0.018),
                                       (0.80, 120, 0.020), (0.95, 88, 0.016), (0.75, 60, 0.015))):
        z0, z1 = SPEC["torso_z"]
        z = z0 + (z1 - z0) * zf
        sec = min(secs, key=lambda q: abs(q[0] - z))[1]
        for side in (1, -1):
            a = math.radians(ang if side > 0 else 180 - ang)
            x, y = oval_point(sec, a)
            blobs.append(ell((x * 1.015, y * 1.015, z), (r * 1.5, r * 1.35, r * 0.6),
                             rot=(0, 25 * side * (1 if zf > 0.85 else 0.4), 0)))
    sc.let("lichen", "%s | remesh(voxel_size=0.003) | smooth(angle=70) | %s" % (
        union(blobs), mat("Lichen", COLORS["Lichen"], 0.95)))


def script(only=None):
    return assemble(SPEC, COLORS, BUDGET, dress, only)
