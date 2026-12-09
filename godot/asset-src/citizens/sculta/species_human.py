"""Human citizen (1.75 m frontier adult): realistic anatomy, belted tunic,
rolled trousers, barefoot so the toes and foot veins read.

Joints mirror citizen_human.py's rig exactly.
"""
from outfit import assemble, trousers, tunic

SPEC = dict(
    S=(0.16, 0.0, 1.40), E=(0.195, -0.005, 1.17), W=(0.215, -0.02, 0.955),
    H=(0.085, 0.0, 0.95), K=(0.09, 0.0, 0.52), A=(0.09, 0.008, 0.12),
    torso_z=(0.86, 1.47), torso_k=(1.0, 1.0),
    limb_k=1.12, leg_k=1.05, hand_k=1.0, foot_k=1.0,
    head_at=(0.0, -0.02, 1.60), head_k=(1.0, 1.0, 1.0),
)

COLORS = dict(Skin="#c99272", Hair="#4a2f1e", Tunic="#9a6a42", Trousers="#6b5340",
              Belt="#4a3020", EyeWhite="#ece6dc", Iris="#5a4028", EyeDark="#0e0a08",
              Nails="#e2b7a0", Lips="#a8655a")

BUDGET = dict(skin_core=5000, skin_head=18000, skin_arms=16000, skin_legs=11000,
              hair=8000, tunic=7000, trousers=5000, lips=1500, nails_hands=3000, nails_feet=2200)


def dress(body, sc):
    tunic(body, sc, COLORS["Tunic"], hem=0.80, flare=0.018, belt_z=1.05, belt_color=COLORS["Belt"])
    trousers(body, sc, COLORS["Trousers"], upto=0.56, top=0.87)


def script(only=None):
    return assemble(SPEC, COLORS, BUDGET, dress, only)
