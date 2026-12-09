"""Wed citizen: a 1.85 m slender lichen-grown elder in a long robe.

blender -b -P asset-src/citizens/citizen_wed.py -- <out.glb> [preview.png] [--blend <path>]
Run from godot/. Front is -Y; feet on Z=0.
Animations: Idle, Walk, Run, Work, Eat, Sleep, Talk, Death.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import bpy  # noqa: E402
import lowpoly as lp  # noqa: E402
import mathutils  # noqa: E402

RAW = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

BLEND = None
args = []
i = 0
while i < len(RAW):
    a = RAW[i]
    if a == "--blend":
        i += 1
        if i >= len(RAW):
            raise SystemExit("--blend needs a path")
        BLEND = RAW[i]
    elif a.startswith("--blend="):
        BLEND = a.split("=", 1)[1]
    else:
        args.append(a)
    i += 1

OUT = os.path.abspath(args[0] if args else os.path.join(
    HERE, "..", "..", "assets", "models", "citizens", "citizen_wed.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "citizens", "citizen_wed.blend")
V = mathutils.Vector

lp.reset()

# Material names are the tint keys for story.mjs (`tint: { Skin: '=#hex' }`).
skin = lp.mat("Skin", "#a8b88a", roughness=0.8)
hair = lp.mat("Hair", "#6fa8a0", roughness=0.85)
tunic = lp.mat("Tunic", "#6fa8a0", roughness=0.85)
trouser = lp.mat("Trousers", "#4f6e5a", roughness=0.85)
boot = lp.mat("Boots", "#3b2e24", roughness=0.8)
lichen = lp.mat("Lichen", "#a8b88a", roughness=0.9)
eye_white = lp.mat("EyeWhite", "#eef2df", roughness=0.3)
eye_dark = lp.mat("EyeDark", "#2c3226", roughness=0.25)

S = dict(smooth=True)

# --- body: one fused skin -------------------------------------------------------
HEAD_C, HEAD_R = (0, -0.015, 1.70), (0.095, 0.10, 0.15)
pieces = [
    lp.part("sphere", "s_head", HEAD_C, HEAD_R, segments=20, rings=14, **S),
    lp.part("sphere", "s_jaw", (0, -0.06, 1.60), (0.072, 0.075, 0.07), segments=16, rings=10, **S),
    lp.part("sphere", "s_nose", (0, -0.118, 1.685), (0.022, 0.03, 0.034), rot=(14, 0, 0),
            segments=10, rings=8, **S),
    lp.limb("s_neck", (0, -0.005, 1.46), (0, -0.01, 1.60), 0.045, 0.04, **S),
    lp.part("sphere", "s_chest", (0, 0, 1.31), (0.14, 0.095, 0.17), segments=18, rings=12, **S),
    lp.part("sphere", "s_belly", (0, -0.005, 1.11), (0.12, 0.09, 0.14), segments=18, rings=12, **S),
    lp.part("sphere", "s_pelvis", (0, 0, 0.96), (0.115, 0.085, 0.09), segments=16, rings=10, **S),
]
for x in (1, -1):
    sh, el, wr = V((0.145 * x, 0, 1.44)), V((0.175 * x, -0.005, 1.20)), V((0.19 * x, -0.02, 0.97))
    pieces += [
        lp.part("sphere", "s_shoulder", tuple(sh), (0.045, 0.045, 0.045), segments=12, rings=8, **S),
        lp.limb("s_upper", tuple(sh), tuple(el), 0.04, 0.033, **S),
        lp.part("sphere", "s_elbow", tuple(el), (0.033, 0.033, 0.033), segments=12, rings=8, **S),
        lp.limb("s_fore", tuple(el), tuple(wr), 0.033, 0.028, **S),
        lp.part("sphere", "s_hand", (0.196 * x, -0.03, 0.925), (0.04, 0.038, 0.055), segments=14,
                rings=10, **S),
        lp.part("sphere", "s_thumb", (0.178 * x, -0.063, 0.945), (0.018, 0.024, 0.03), rot=(16, 0, 0),
                segments=10, rings=6, **S),
    ]
lp.skin("WedSkin", pieces, skin, voxel=0.008, smooth_iter=6, tris=1800)

# --- face -----------------------------------------------------------------------
for x in (1, -1):
    d = V((0.40 * x, -1.0, 0.10))
    p = lp.ellipsoid_point(HEAD_C, HEAD_R, d)
    yaw = math.degrees(math.atan2(d.x, -d.y))
    n = (p - V(HEAD_C)).normalized()
    side = "L" if x > 0 else "R"
    lp.part("sphere", "eye_" + side, tuple(p - n * 0.007), (0.026, 0.014, 0.018), rot=(0, 0, yaw),
            mat=eye_white, bone="head", segments=12, rings=8, **S)
    lp.part("sphere", "pupil_" + side, tuple(p + n * 0.004), (0.013, 0.008, 0.012), rot=(0, 0, yaw),
            mat=eye_dark, bone="head", segments=10, rings=6, **S)
    bp = lp.ellipsoid_point(HEAD_C, HEAD_R, V((0.38 * x, -1.0, 0.44)))
    lp.part("sphere", "brow_" + side, tuple(bp), (0.036, 0.011, 0.01), rot=(0, -6 * x, yaw),
            mat=lichen, bone="head", segments=10, rings=6, **S)

lp.part("sphere", "mouth", (0, -0.108, 1.60), (0.028, 0.008, 0.007), mat=eye_dark, bone="head",
        segments=10, rings=6, **S)

# --- lichen crown: irregular growths on the crown and temples -------------------
CROWN = [
    ("crown_1", (0.00, 0.01, 1.845), (0.065, 0.06, 0.045), 8, hair),
    ("crown_2", (0.06, 0.04, 1.825), (0.045, 0.05, 0.035), -12, lichen),
    ("crown_3", (-0.05, 0.05, 1.835), (0.05, 0.045, 0.038), 16, hair),
    ("crown_4", (0.02, 0.085, 1.80), (0.05, 0.045, 0.032), 0, lichen),
    ("temple_L", (0.085, 0.01, 1.75), (0.035, 0.04, 0.05), -14, hair),
    ("temple_R", (-0.085, 0.02, 1.73), (0.032, 0.038, 0.045), 12, lichen),
]
for name, loc, scale, tilt, m in CROWN:
    lp.part("sphere", name, loc, scale, rot=(0, tilt, 0), mat=m, bone="head", segments=10, rings=6, **S)

# lichen growths on the shoulders and upper back
for x in (1, -1):
    for n, (dx, dy, dz, s) in enumerate(((0.0, 0.0, 0.045, 0.055), (0.05, 0.01, 0.0, 0.04),
                                        (-0.03, 0.04, 0.01, 0.035))):
        lp.part("sphere", "shoulder_lichen_%d_%s" % (n, "L" if x > 0 else "R"),
                (0.145 * x + dx * x, dy, 1.445 + dz), (s, s * 0.9, s * 0.6),
                rot=(0, 18 * x, 0), mat=lichen if n % 2 == 0 else hair, bone="chest",
                segments=8, rings=5, **S)
for n, (dx, dz, s) in enumerate(((-0.04, 0.05, 0.045), (0.03, 0.07, 0.038), (0.0, 0.03, 0.03))):
    lp.part("sphere", "back_lichen_%d" % n, (dx, 0.095, 1.28 + dz), (s, s * 0.6, s),
            mat=lichen if n % 2 == 0 else hair, bone="chest", segments=8, rings=5, **S)

# sparse pale strands at the nape
lp.part("sphere", "hair_nape", (0, 0.085, 1.61), (0.065, 0.045, 0.09), mat=hair, bone="head",
        segments=12, rings=8, **S)

# --- clothes: long grown robe ---------------------------------------------------
lp.part("sphere", "tunic_chest", (0, -0.002, 1.29), (0.152, 0.108, 0.195), mat=tunic, bone="chest",
        segments=18, rings=12, **S)
lp.limb("robe_upper", (0, 0, 1.08), (0, 0, 0.90), 0.135, 0.17, mat=tunic, bone="hips",
        segments=18, **S)
lp.limb("robe_skirt", (0, 0, 0.92), (0, 0, 0.20), 0.17, 0.235, mat=tunic, bone="hips",
        segments=20, **S)
lp.part("torus", "robe_hem", (0, 0, 0.21), (1, 1, 1), radius=0.232, radius2=0.018, mat=trouser,
        bone="hips", segments=16, **S)
lp.part("torus", "sash", (0, 0, 1.03), (1, 0.78, 1), radius=0.16, radius2=0.02, mat=trouser,
        bone="hips", segments=14, **S)
lp.part("sphere", "sash_knot", (0.055, -0.125, 1.02), (0.035, 0.025, 0.04), mat=trouser, bone="hips",
        segments=10, rings=6, **S)

for x in (1, -1):
    side = "L" if x > 0 else "R"
    lp.limb("trouser_thigh_" + side, (0.08 * x, 0, 0.96), (0.085 * x, 0, 0.52), 0.07, 0.05,
            mat=trouser, bone="thigh_" + side, segments=12)
    lp.limb("trouser_shin_" + side, (0.085 * x, 0, 0.52), (0.085 * x, 0.006, 0.12), 0.05, 0.04,
            mat=trouser, bone="shin_" + side, segments=12)
    lp.limb("boot_shaft_" + side, (0.085 * x, 0.004, 0.24), (0.085 * x, 0.004, 0.07), 0.052, 0.058,
            mat=boot, bone="shin_" + side, segments=12)
    lp.part("sphere", "boot_foot_" + side, (0.085 * x, -0.05, 0.055), (0.058, 0.125, 0.055),
            mat=boot, bone="foot_" + side, segments=14, rings=10, **S)

# --- rig --------------------------------------------------------------------
B = [
    ("root", (0, 0, 0), (0, 0, 0.3), None),
    ("hips", (0, 0, 0.90), (0, 0, 1.04), "root"),
    ("spine", (0, 0, 1.04), (0, 0, 1.20), "hips"),
    ("chest", (0, 0, 1.20), (0, 0, 1.44), "spine"),
    ("head", (0, 0, 1.44), (0, -0.01, 1.84), "chest"),
]
for s, x in (("L", 1), ("R", -1)):
    B += [
        ("upper_arm_" + s, (0.145 * x, 0, 1.44), (0.175 * x, -0.005, 1.20), "chest"),
        ("forearm_" + s, (0.175 * x, -0.005, 1.20), (0.19 * x, -0.02, 0.97), "upper_arm_" + s),
        ("thigh_" + s, (0.08 * x, 0, 0.96), (0.085 * x, 0, 0.52), "hips"),
        ("shin_" + s, (0.085 * x, 0, 0.52), (0.085 * x, 0.006, 0.12), "thigh_" + s),
        ("foot_" + s, (0.085 * x, 0.006, 0.12), (0.085 * x, -0.16, 0.035), "shin_" + s),
    ]
arm = lp.rig(B, "CitizenWed")
lp.bind(arm, "CitizenWedBody")

# --- animation --------------------------------------------------------------
REST = {
    "upper_arm_L": (0, 0, 5), "upper_arm_R": (0, 0, -5),
    "forearm_L": (-6, 0, 0), "forearm_R": (-6, 0, 0),
    "chest": (1, 0, 0), "head": (2, 0, 0),
}


def pose(**over):
    p = dict(REST)
    for k, v in over.items():
        p[k] = v
    return p


lp.anim(arm, "Idle", 72, {
    0: pose(),
    36: pose(chest=(3, 0, 0), head=(0, 8, 0), hips={"loc": (0, 0.012, 0)},
             upper_arm_L=(3, 0, 8), upper_arm_R=(3, 0, -8),
             forearm_L=(-12, 0, 0), forearm_R=(-12, 0, 0)),
})


def stride(length, swing, knee, arm_swing, bob, lean):
    half = length // 2
    q = length // 4

    def step(sign, up):
        return pose(
            hips={"loc": (0, bob if up else 0, 0), "rot": (0, 4 * sign, 0)},
            chest=(1 + lean, -4 * sign, 0),
            head=(2, 3 * sign, 0),
            thigh_L=(-swing * sign, 0, 0), thigh_R=(swing * sign, 0, 0),
            shin_L=(knee if sign < 0 else 4, 0, 0), shin_R=(knee if sign > 0 else 4, 0, 0),
            foot_L=(-7 if sign < 0 else 0, 0, 0), foot_R=(-7 if sign > 0 else 0, 0, 0),
            upper_arm_L=(arm_swing * sign, 0, 6), upper_arm_R=(-arm_swing * sign, 0, -6),
            forearm_L=(-10 - max(0, arm_swing * sign) * 0.4, 0, 0),
            forearm_R=(-10 - max(0, -arm_swing * sign) * 0.4, 0, 0),
        )
    return {0: step(1, False), q: step(0.0001, True), half: step(-1, False), half + q: step(-0.0001, True)}


lp.anim(arm, "Walk", 32, stride(32, 22, 30, 16, 0.018, 1))
lp.anim(arm, "Run", 20, stride(20, 36, 60, 30, 0.045, 8))

# slow two-handed chopping swing, loop
lp.anim(arm, "Work", 36, {
    0: pose(hips={"loc": (0, -0.02, 0)}, chest=(10, 0, 0), head=(-4, 0, 0),
            upper_arm_L=(-24, 0, 16), upper_arm_R=(-24, 0, -16),
            forearm_L=(-44, 0, 0), forearm_R=(-44, 0, 0),
            thigh_L=(-8, 0, 0), thigh_R=(-8, 0, 0), shin_L=(12, 0, 0), shin_R=(12, 0, 0)),
    10: pose(hips={"loc": (0, 0.008, 0)}, chest=(-6, 0, 0), head=(6, 0, 0),
             upper_arm_L=(-150, 0, 12), upper_arm_R=(-150, 0, -12),
             forearm_L=(-28, 0, 0), forearm_R=(-28, 0, 0)),
    16: pose(hips={"loc": (0, -0.02, 0)}, chest=(24, 0, 0), head=(-16, 0, 0),
             upper_arm_L=(-56, 0, 14), upper_arm_R=(-56, 0, -14),
             forearm_L=(-16, 0, 0), forearm_R=(-16, 0, 0),
             thigh_L=(-14, 0, 0), thigh_R=(-14, 0, 0), shin_L=(22, 0, 0), shin_R=(22, 0, 0)),
    24: pose(hips={"loc": (0, -0.03, 0)}, chest=(28, 0, 0), head=(-18, 0, 0),
             upper_arm_L=(-38, 0, 16), upper_arm_R=(-38, 0, -16),
             forearm_L=(-22, 0, 0), forearm_R=(-22, 0, 0),
             thigh_L=(-15, 0, 0), thigh_R=(-15, 0, 0), shin_L=(24, 0, 0), shin_R=(24, 0, 0)),
})

# right hand carries food to the mouth, loop
lp.anim(arm, "Eat", 40, {
    0: pose(hips={"loc": (0, -0.01, 0)}, chest=(2, 0, 0),
            upper_arm_R=(-40, 0, -16), forearm_R=(-62, 0, 0), head=(4, 0, 0)),
    12: pose(hips={"loc": (0, -0.01, 0)}, chest=(2, 0, 0),
             upper_arm_R=(-62, 0, -34), forearm_R=(-110, 0, 0), head=(8, -6, 0)),
    20: pose(hips={"loc": (0, -0.01, 0)}, chest=(1, 0, 0),
             upper_arm_R=(-68, 0, -38), forearm_R=(-126, 0, 0), head=(11, -8, 0)),
    28: pose(hips={"loc": (0, -0.01, 0)}, chest=(2, 0, 0),
             upper_arm_R=(-58, 0, -28), forearm_R=(-98, 0, 0), head=(6, -4, 0)),
})

# curled on the ground, rolled onto one side; the root lays the body down and
# rolls it ~80 degrees so the front faces the camera side. Arms rest along the
# body with the forearms folded in front of the chest; the spine breathes slowly.
SLEEP_ROOT = {"rot": (-88, 0, 80), "loc": (0, 0.02, 0.0)}


def sleep(chest, spine, head_turn, breath):
    return pose(
        root=SLEEP_ROOT, hips={"loc": (0, 0.01, 0)},
        spine=(spine, 0, 0), chest=(chest, 0, 0), head=(2, head_turn, 0),
        thigh_L=(-12, 0, 5), thigh_R=(-17, 0, -4),
        shin_L=(26, 0, 0), shin_R=(32, 0, 0),
        upper_arm_L=(-8, 0, 8), upper_arm_R=(-12, 0, -8),
        forearm_L=(-114 - breath, 0, 0), forearm_R=(-104 - breath, 0, 0),
        foot_L=(-6, 0, 0), foot_R=(-6, 0, 0))


lp.anim(arm, "Sleep", 72, {
    0: sleep(chest=8, spine=4, head_turn=16, breath=0),
    18: sleep(chest=11, spine=6, head_turn=16, breath=2),
    36: sleep(chest=13, spine=8, head_turn=16, breath=0),
    54: sleep(chest=10, spine=6, head_turn=16, breath=2),
})

# measured, open-handed gestures
lp.anim(arm, "Talk", 52, {
    0: pose(chest=(3, 0, 0), head=(2, 4, 0),
            upper_arm_L=(-16, 0, 14), upper_arm_R=(-10, 0, -10),
            forearm_L=(-46, 0, 0), forearm_R=(-24, 0, 0)),
    14: pose(chest=(4, -4, 0), head=(5, -8, 0),
             upper_arm_L=(-32, 0, 22), upper_arm_R=(-8, 0, -10),
             forearm_L=(-60, 0, 0), forearm_R=(-20, 0, 0)),
    28: pose(chest=(2, 4, 0), head=(0, 9, 0),
             upper_arm_L=(-14, 0, 12), upper_arm_R=(-30, 0, -24),
             forearm_L=(-36, 0, 0), forearm_R=(-56, 0, 0)),
    40: pose(chest=(4, -2, 0), head=(4, -4, 0),
             upper_arm_L=(-24, 0, 18), upper_arm_R=(-18, 0, -16),
             forearm_L=(-52, 0, 0), forearm_R=(-44, 0, 0)),
})

lp.anim(arm, "Death", 40, {
    0: pose(),
    7: pose(chest=(-14, 0, 0), head=(-18, 0, 0),
            upper_arm_L=(-38, 0, 24), upper_arm_R=(-38, 0, -24)),
    20: pose(root={"rot": (-55, 0, 0), "loc": (0, 0.04, 0.0)}, chest=(-8, 0, 0), head=(-14, 10, 0),
             thigh_L=(-20, 0, 0), thigh_R=(-12, 0, 0), shin_L=(26, 0, 0),
             upper_arm_L=(-88, 0, 40), upper_arm_R=(-82, 0, -40)),
    40: pose(root={"rot": (-90, 0, 0), "loc": (0, 0.02, 0.0)}, chest=(-2, 0, 0), head=(-6, 16, 0),
             thigh_L=(-12, 0, 0), thigh_R=(-6, 0, 0), shin_L=(16, 0, 0),
             upper_arm_L=(-94, 0, 44), upper_arm_R=(-86, 0, -42)),
}, loop=False)


# --- triangle count of the evaluated meshes ------------------------------------
def triangle_count():
    depsgraph = bpy.context.evaluated_depsgraph_get()
    total = 0
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        ev = obj.evaluated_get(depsgraph)
        mesh = ev.to_mesh()
        mesh.calc_loop_triangles()
        total += len(mesh.loop_triangles)
        ev.to_mesh_clear()
    return total


os.makedirs(os.path.dirname(OUT), exist_ok=True)
lp.save_blend(BLEND_PATH)
lp.export_glb(OUT)
print("EXPORTED", OUT, "tris=%d" % triangle_count())
if PREVIEW:
    if os.environ.get("POSE"):
        lp.preview(PREVIEW, pose_action=os.environ["POSE"],
                   frame=int(os.environ.get("POSE_FRAME", "8")))
    else:
        lp.preview(PREVIEW)
        for name, frame in (("Idle", 0), ("Walk", 7), ("Work", 16), ("Sleep", 0)):
            lp.preview(PREVIEW.replace(".png", "_%s.png" % name), name, frame)
    print("PREVIEW", PREVIEW)
