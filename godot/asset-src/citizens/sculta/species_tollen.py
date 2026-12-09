"""Tollen citizen (1.35 m): broad, stocky digger. Thick limbs, big hands and
feet, short neck; slate tunic, rolled trousers, a leather apron and a copper
ring in the left ear lobe. Barefoot.

Joints mirror citizen_tollen.py's rig exactly.
"""
from anatomy import ball, f, loft_expr, mat
from body import place
from outfit import assemble, trousers, tunic

SPEC = dict(
    S=(0.225, 0.0, 1.04), E=(0.255, -0.01, 0.78), W=(0.265, -0.03, 0.53),
    H=(0.10, 0.0, 0.68), K=(0.11, 0.0, 0.38), A=(0.11, 0.006, 0.12),
    torso_z=(0.59, 1.11), torso_k=(1.40, 1.30),
    limb_k=1.45, leg_k=1.38, hand_k=1.15, foot_k=(1.30, 1.10, 1.0),
    head_at=(0.0, -0.015, 1.19), head_k=(1.19, 1.09, 0.85),
)

COLORS = dict(Skin="#8a6a4a", Hair="#2e2a2a", Tunic="#6f7378", Trousers="#5a3a24",
              Belt="#3b2e24", Apron="#b08a5a", Copper="#b87333", EyeWhite="#e8e0d4",
              Iris="#3a2a1a", EyeDark="#0e0a08", Nails="#b8987a", Lips="#7a4a3a")

BUDGET = dict(skin_core=5000, skin_head=16000, skin_arms=15000, skin_legs=10000,
              hair=7000, tunic=6000, trousers=4500, apron=2500, lips=1300,
              nails_hands=2800, nails_feet=2000)


def dress(body, sc):
    tunic(body, sc, COLORS["Tunic"], hem=0.56, flare=0.035, belt_color=COLORS["Belt"])
    trousers(body, sc, COLORS["Trousers"], upto=0.52, top=0.63)
    # leather apron: the front half of a fuller torso shell, chest to mid-thigh
    def shell(grow):
        secs = [(z, sec) for z, sec in body.torso_sections(grow=grow) if z < 0.98]
        low = secs[0]
        hang = [(0.50, low[1][:2] + tuple(v + 0.014 for v in low[1][2:6]))]
        return loft_expr(hang + secs, 48)
    plate = "(%s | cut(%s))" % (shell(0.036), shell(0.024))      # curved 12 mm leather plate
    sc.let("apron", "%s | intersect(box(0.34, 0.30, 0.62, at=(0, -0.16, 0.73))) | remesh(voxel_size=0.003)"
           " | smooth(angle=60) | %s" % (plate, mat("Apron", COLORS["Apron"], 0.65)))
    # copper ring through the left ear lobe (head frame, then placed)
    import head as hd
    lobe = (hd.EAR[0] + 0.006, hd.EAR[1] - 0.002, hd.EAR[2] - 0.031)
    ring = "(torus(0.0065, 0.0013, segs=32) | rot(0, 90, 0) | move(%s, %s, %s))" % tuple(f(v) for v in lobe)
    sc.let("ear_ring", "%s | %s" % (place(ring, body.s["head_k"], body.s["head_at"]),
                                     mat("Copper", COLORS["Copper"], 0.3, metallic=0.85)))


def script(only=None):
    return assemble(SPEC, COLORS, BUDGET, dress, only)
