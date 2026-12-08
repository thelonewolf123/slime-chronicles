"""Goblin: a small, hunched forest goblin in a smooth anime style.

blender -b -P asset-src/goblin.py -- <out.glb> [preview.png]
Run from godot/. Animations: Idle, Walk, Run, Attack, HitReact, Death.

Body = one fused, smooth skin (lp.skin) with automatic weights; face details,
ears, clothes and the club are smooth subdivided parts rigidly bound to bones.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", ".claude", "skills", "blender-assets", "scripts"))
import lowpoly as lp  # noqa: E402
import mathutils  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(args[0] if args else os.path.join(HERE, "..", "assets", "models", "characters", "goblin.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
V = mathutils.Vector

lp.reset()

# Material names are the tint keys for story.mjs (`tint: { Skin: '=#hex' }`).
skin = lp.mat("Skin", "#5f9838", roughness=0.7)
skin_dark = lp.mat("SkinDark", "#46732a", roughness=0.7)
leather = lp.mat("Leather", "#6e4a2e", roughness=0.75)
cloth = lp.mat("Cloth", "#8a5a34")
scarf = lp.mat("Scarf", "#c8442f", roughness=0.8)
rope = lp.mat("Rope", "#c9a868")
wrap = lp.mat("Wrap", "#e2d6b4")
eye_white = lp.mat("EyeWhite", "#fff8e8", roughness=0.25)
iris = lp.mat("Iris", "#f2a51a", roughness=0.2, emission="#ffb000", strength=0.35)
pupil = lp.mat("Pupil", "#1d1208", roughness=0.2)
shine = lp.mat("Shine", "#ffffff", roughness=0.1, emission="#ffffff", strength=1.5)
tooth = lp.mat("Tooth", "#fbf5e4", roughness=0.4)
mouth = lp.mat("Mouth", "#3a1e1a")
wood = lp.mat("Wood", "#8a5c34")
wood_dark = lp.mat("WoodDark", "#5e3c22")
bone_mat = lp.mat("Bone", "#efe6cf", roughness=0.5)

S = dict(smooth=True)
SUB = dict(smooth=True, subdiv=2)

# --- body: one fused skin -------------------------------------------------------
HEAD_C, HEAD_R = (0, -0.05, 1.06), (0.235, 0.215, 0.215)
pieces = [
    lp.part("sphere", "s_head", HEAD_C, HEAD_R, segments=24, rings=16, **S),
    lp.part("sphere", "s_cheeks", (0, -0.11, 0.98), (0.19, 0.14, 0.12), segments=20, rings=12, **S),
    lp.part("sphere", "s_nose", (0, -0.285, 1.02), (0.035, 0.075, 0.035), rot=(28, 0, 0), segments=12, rings=8, **S),
    lp.limb("s_neck", (0, -0.03, 0.82), (0, -0.04, 0.95), 0.07, 0.065),
    lp.part("sphere", "s_chest", (0, -0.01, 0.75), (0.165, 0.135, 0.15), segments=20, rings=12, **S),
    lp.part("sphere", "s_belly", (0, -0.05, 0.645), (0.155, 0.14, 0.12), segments=20, rings=12, **S),
    lp.part("sphere", "s_pelvis", (0, 0, 0.55), (0.14, 0.11, 0.085), segments=16, rings=10, **S),
]
for x in (1, -1):
    sh, el, wr = V((0.165 * x, 0, 0.84)), V((0.205 * x, -0.01, 0.645)), V((0.225 * x, -0.04, 0.465))
    hip, kn, an = V((0.08 * x, 0, 0.52)), V((0.09 * x, 0, 0.30)), V((0.09 * x, 0.01, 0.085))
    pieces += [
        lp.part("sphere", "s_shoulder", tuple(sh), (0.058, 0.058, 0.058), segments=12, rings=8, **S),
        lp.limb("s_upper", tuple(sh), tuple(el), 0.052, 0.042),
        lp.part("sphere", "s_elbow", tuple(el), (0.043, 0.043, 0.043), segments=12, rings=8, **S),
        lp.limb("s_fore", tuple(el), tuple(wr), 0.046, 0.036),
        lp.part("sphere", "s_hand", (0.235 * x, -0.05, 0.415), (0.058, 0.05, 0.062), segments=14, rings=10, **S),
        lp.part("sphere", "s_thumb", (0.215 * x, -0.095, 0.43), (0.022, 0.03, 0.02), rot=(20, 0, 0), segments=10, rings=6, **S),
        lp.limb("s_thigh", tuple(hip), tuple(kn), 0.068, 0.05),
        lp.part("sphere", "s_knee", tuple(kn), (0.05, 0.05, 0.05), segments=12, rings=8, **S),
        lp.limb("s_shin", tuple(kn), tuple(an), 0.048, 0.04),
        lp.part("sphere", "s_foot", (0.09 * x, -0.05, 0.045), (0.065, 0.125, 0.048), segments=16, rings=10, **S),
    ]
lp.skin("GoblinSkin", pieces, skin, voxel=0.007, smooth_iter=8, tris=7000)

# --- face -----------------------------------------------------------------------
for x in (1, -1):
    d = V((0.42 * x, -1.0, 0.18))  # eyes sit forward, a little apart and up
    p = lp.ellipsoid_point(HEAD_C, HEAD_R, d)
    yaw = math.degrees(math.atan2(d.x, -d.y))
    n = (p - V(HEAD_C)).normalized()
    side = "L" if x > 0 else "R"
    lp.part("sphere", "eye_" + side, tuple(p - n * 0.012), (0.062, 0.022, 0.072), rot=(-8, 0, yaw), mat=eye_white, bone="head", segments=16, rings=10, **S)
    lp.part("sphere", "iris_" + side, tuple(p + n * 0.006 + V((-0.006 * x, 0, -0.004))), (0.042, 0.012, 0.052), rot=(-8, 0, yaw), mat=iris, bone="head", segments=16, rings=10, **S)
    lp.part("sphere", "pupil_" + side, tuple(p + n * 0.012 + V((-0.006 * x, 0, -0.004))), (0.02, 0.008, 0.04), rot=(-8, 0, yaw), mat=pupil, bone="head", segments=12, rings=8, **S)
    lp.part("sphere", "shine_" + side, tuple(p + n * 0.017 + V((0.012 * x, 0, 0.022))), (0.011, 0.005, 0.011), rot=(-8, 0, yaw), mat=shine, bone="head", segments=10, rings=6, **S)
    # brows: soft tilted capsules give the mischievous look
    bp = lp.ellipsoid_point(HEAD_C, HEAD_R, V((0.42 * x, -1.0, 0.52)))
    lp.part("sphere", "brow_" + side, tuple(bp), (0.055, 0.016, 0.014), rot=(0, -20 * x, yaw), mat=skin_dark, bone="head", segments=12, rings=6, **S)
    # fang poking up from the lower lip
    lp.part("cone", "fang_" + side, (0.055 * x, -0.255, 0.925), radius=0.014, depth=0.04, rot=(-8, 0, 0), mat=tooth, bone="head", segments=8, smooth=True)

# mouth: a thin dark grin following the jaw
lp.part("torus", "mouth", (0, -0.13, 0.95), (1, 0.95, 0.55), radius=0.13, radius2=0.008, rot=(8, 0, 0), mat=mouth, bone="head", segments=16, smooth=True)
# hide the back half of the grin inside the head by squashing it forward
for o in [o for o in lp._parts if o.name == "mouth"]:
    lp.deform(o, lambda v: V((v.x, min(v.y, -0.2), v.z)) if abs(v.x) < 0.11 else V((v.x, -0.2 + (v.y + 0.2) * 0.2, v.z)))


# ears: long curved leaves, thin at the tip, rising and sweeping back
def leaf_ear(name, mat, length, width, thick, offset, bone, x):
    e = lp.part("sphere", name, (length / 2, 0, 0), (length / 2, thick, width), mat=mat, bone=bone, segments=20, rings=12, **S)

    def shape(v):
        t = max(0.0, min(1.0, v.x / length))
        k = (1 - t) ** 0.85 * (0.55 + 0.45 * math.sin(math.pi * min(1.0, t * 1.6 + 0.2)))
        v = V((v.x, v.y * k, v.z * k + 0.10 * t * t))      # taper + upward curve
        v = mathutils.Matrix.Rotation(math.radians(-18), 3, "Z") @ v  # sweep back
        v = V((v.x * x, v.y, v.z))
        return v + V(offset)
    lp.deform(e, shape)
    return e


for x, side in ((1, "L"), (-1, "R")):
    leaf_ear("ear_" + side, skin, 0.36, 0.09, 0.03, (0.18 * x, -0.03, 1.10), "ear_" + side, x)
    leaf_ear("ear_in_" + side, skin_dark, 0.24, 0.05, 0.012, (0.25 * x, -0.06, 1.105), "ear_" + side, x)
lp.part("cone", "tuft", (0, 0.0, 1.29), radius=0.05, depth=0.14, rot=(-35, 0, 0), mat=skin_dark, bone="head", segments=10, smooth=True, subdiv=1)

# --- clothes --------------------------------------------------------------------
lp.part("sphere", "vest", (0, -0.005, 0.76), (0.178, 0.148, 0.135), mat=leather, bone="chest", segments=20, rings=12, **S)
lp.part("torus", "scarf", (0, -0.035, 0.885), (1, 0.92, 1), radius=0.118, radius2=0.05, rot=(-12, 0, 0), mat=scarf, bone="chest", segments=16, **S)
tail = lp.part("sphere", "scarf_tail", (0, 0, 0), (0.05, 0.012, 0.13), mat=scarf, bone="chest", segments=14, rings=10, **S)
lp.deform(tail, lambda v: V((v.x * (1.0 - 0.3 * (v.z + 0.13) / 0.26) + 0.09 + 0.03 * v.z, 0.12 + v.y - 0.08 * v.z, 0.78 + v.z)))
lp.part("torus", "belt", (0, -0.01, 0.585), (1, 0.84, 1), radius=0.155, radius2=0.022, mat=rope, bone="hips", segments=16, **S)
lp.part("sphere", "buckle", (0, -0.155, 0.585), (0.03, 0.014, 0.03), mat=bone_mat, bone="hips", segments=12, rings=8, **S)
for y, sgn, nm in ((-0.13, 1, "loin_front"), (0.095, -1, "loin_back")):
    panel = lp.part("sphere", nm, (0, 0, 0), (0.12, 0.018, 0.12), mat=cloth, bone="hips", segments=16, rings=10, **S)
    lp.deform(panel, lambda v, y=y, sgn=sgn: V((v.x * (0.75 + 0.25 * (v.z + 0.12) / 0.24), y - sgn * 0.04 * ((v.z + 0.12) / 0.24) ** 2 + v.y, 0.50 + v.z)))
lp.part("sphere", "pauldron_L", (0.17, 0.0, 0.87), (0.085, 0.085, 0.055), rot=(0, 18, 0), mat=leather, bone="chest", segments=16, rings=10, **S)
for x in (1, -1):
    for z in (0.15, 0.22):
        lp.part("torus", "wrap", (0.09 * x, 0.005, z), radius=0.048, radius2=0.012, mat=wrap, bone="shin_" + ("L" if x > 0 else "R"), segments=10, smooth=True)
    lp.part("torus", "cuff", (0.222 * x, -0.035, 0.49), (1, 1, 1.2), radius=0.045, radius2=0.016, rot=(-10, 6 * x, 0), mat=leather, bone="forearm_" + ("L" if x > 0 else "R"), segments=10, smooth=True)

# --- club: a knobbly branch with bone spikes, held forward-down ----------------
hand = V((-0.235, -0.05, 0.415))
d = V((0, -0.766, -0.643))
lp.limb("club_handle", tuple(hand - d * 0.05), tuple(hand + d * 0.30), 0.022, 0.03, mat=wood, bone="forearm_R")
head_c = hand + d * 0.40
lp.part("sphere", "club_head", tuple(head_c), (0.068, 0.068, 0.11), rot=(130, 0, 0), mat=wood_dark, bone="forearm_R", segments=16, rings=10, **S)
up = V((0, -0.643, 0.766))
for i, (off, nrm) in enumerate([(V((0.065, 0, 0)), V((1, 0, 0))), (V((-0.065, 0, 0)), V((-1, 0, 0))),
                                 (up * 0.065, up), (-up * 0.065, -up), (d * 0.1, d)]):
    p = head_c + off + d * 0.02
    lp.limb("spike_%d" % i, tuple(p - nrm * 0.01), tuple(p + nrm * 0.045), 0.014, 0.002, mat=bone_mat, bone="forearm_R", segments=8)

# --- rig --------------------------------------------------------------------
B = [
    ("root", (0, 0, 0), (0, 0, 0.25), None),
    ("hips", (0, 0, 0.50), (0, 0, 0.60), "root"),
    ("spine", (0, 0, 0.60), (0, -0.01, 0.72), "hips"),
    ("chest", (0, -0.01, 0.72), (0, -0.03, 0.90), "spine"),
    ("head", (0, -0.03, 0.90), (0, -0.05, 1.25), "chest"),
]
for s, x in (("L", 1), ("R", -1)):
    B += [
        ("ear_" + s, (0.19 * x, -0.03, 1.10), (0.50 * x, 0.06, 1.20), "head"),
        ("upper_arm_" + s, (0.165 * x, 0, 0.84), (0.205 * x, -0.01, 0.645), "chest"),
        ("forearm_" + s, (0.205 * x, -0.01, 0.645), (0.235 * x, -0.05, 0.415), "upper_arm_" + s),
        ("thigh_" + s, (0.08 * x, 0, 0.52), (0.09 * x, 0, 0.30), "hips"),
        ("shin_" + s, (0.09 * x, 0, 0.30), (0.09 * x, 0.01, 0.085), "thigh_" + s),
        ("foot_" + s, (0.09 * x, 0.01, 0.085), (0.09 * x, -0.15, 0.03), "shin_" + s),
    ]
arm = lp.rig(B, "Goblin")
lp.bind(arm, "GoblinBody")

# --- animation --------------------------------------------------------------
# Up-pointing bones (spine/chest/head): +X leans forward. Down-pointing limbs:
# -X swings forward. Hips location Y is up/down (bone-local).
HUNCH = {"chest": (14, 0, 0), "head": (-12, 0, 0), "upper_arm_L": (0, 0, 6), "upper_arm_R": (0, 0, -6),
         "forearm_L": (-15, 0, 0), "forearm_R": (-25, 0, 0),
         "hips": {"loc": (0, -0.03, 0)}, "thigh_L": (-14, 0, 4), "thigh_R": (-14, 0, -4),
         "shin_L": (24, 0, 0), "shin_R": (24, 0, 0), "foot_L": (-10, 0, 0), "foot_R": (-10, 0, 0)}


def pose(**over):
    p = dict(HUNCH)
    for k, v in over.items():
        p[k] = v
    return p


lp.anim(arm, "Idle", 48, {
    0: pose(),
    24: pose(chest=(18, 0, 0), head=(-14, 4, 0), ear_L=(0, 0, 8), ear_R=(0, 0, -8),
             hips={"loc": (0, -0.01, 0)}, upper_arm_L=(-4, 0, 8), upper_arm_R=(-4, 0, -8)),
})


def stride(length, swing, knee, arm_swing, bob, lean):
    half = length // 2
    q = length // 4

    def step(sign, up):
        return pose(
            hips={"loc": (0, bob if up else 0, 0), "rot": (0, 6 * sign, 0)},
            chest=(14 + lean, -6 * sign, 0),
            thigh_L=(-swing * sign, 0, 0), thigh_R=(swing * sign, 0, 0),
            shin_L=(knee if sign < 0 else 5, 0, 0), shin_R=(knee if sign > 0 else 5, 0, 0),
            upper_arm_L=(arm_swing * sign, 0, 6), upper_arm_R=(-arm_swing * sign, 0, -6),
        )
    return {0: step(1, False), q: step(0.0001, True), half: step(-1, False), half + q: step(-0.0001, True)}


lp.anim(arm, "Walk", 24, stride(24, 26, 35, 22, 0.03, 4))
lp.anim(arm, "Run", 16, stride(16, 42, 70, 40, 0.06, 18))

lp.anim(arm, "Attack", 20, {
    0: pose(),
    7: pose(chest=(-8, 18, 0), head=(-4, -10, 0), upper_arm_R=(-160, 0, -20), forearm_R=(-40, 0, 0),
            upper_arm_L=(-20, 0, 20)),
    11: pose(chest=(34, -14, 0), head=(-26, 8, 0), upper_arm_R=(-55, 0, -10), forearm_R=(-5, 0, 0),
             hips={"loc": (0, -0.04, 0)}, thigh_L=(-25, 0, 0), shin_L=(20, 0, 0)),
    15: pose(chest=(28, -10, 0), upper_arm_R=(-45, 0, -8), forearm_R=(-10, 0, 0)),
    20: pose(),
}, loop=False)

lp.anim(arm, "HitReact", 12, {
    0: pose(),
    3: pose(chest=(-14, 8, 0), head=(-24, -10, 0), spine=(-8, 0, 0), ear_L=(0, 0, 25), ear_R=(0, 0, -25),
            upper_arm_L=(-30, 0, 30), upper_arm_R=(-30, 0, -30)),
    12: pose(),
}, loop=False)

lp.anim(arm, "Death", 30, {
    0: pose(),
    6: pose(chest=(-20, 0, 0), head=(-30, 0, 0), upper_arm_L=(-60, 0, 40), upper_arm_R=(-60, 0, -40)),
    18: pose(root={"rot": (-80, 0, 0), "loc": (0, 0, 0.05)}, chest=(-10, 0, 0), head=(-20, 15, 0),
             thigh_L=(-40, 0, 0), thigh_R=(-25, 0, 0), shin_L=(40, 0, 0),
             upper_arm_L=(-110, 0, 50), upper_arm_R=(-100, 0, -50)),
    30: pose(root={"rot": (-90, 0, 0), "loc": (0, 0, 0.0)}, chest=(-4, 0, 0), head=(-10, 25, 0),
             thigh_L=(-30, 0, 0), thigh_R=(-20, 0, 0), shin_L=(30, 0, 0),
             upper_arm_L=(-120, 0, 60), upper_arm_R=(-110, 0, -55), ear_L=(0, 0, -15)),
}, loop=False)

os.makedirs(os.path.dirname(OUT), exist_ok=True)
lp.export_glb(OUT)
print("EXPORTED", OUT)
if PREVIEW:
    for name, frame in (("Idle", 0), ("Attack", 7), ("Walk", 0), ("Death", 30)):
        lp.preview(PREVIEW.replace(".png", "_%s.png" % name), name, frame)
    print("PREVIEW", PREVIEW)
