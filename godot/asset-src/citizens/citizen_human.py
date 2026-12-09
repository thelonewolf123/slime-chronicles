"""Human citizen: a 1.75 m frontier adult in a belted tunic, trousers and boots.

blender -b -P asset-src/citizens/citizen_human.py -- <out.glb> [preview.png] [--blend <path>]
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
    HERE, "..", "..", "assets", "models", "citizens", "citizen_human.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "citizens", "citizen_human.blend")
V = mathutils.Vector

lp.reset()

# Material names are the tint keys for story.mjs (`tint: { Skin: '=#hex' }`).
skin = lp.mat("Skin", "#d9a27a", roughness=0.75)
hair = lp.mat("Hair", "#5a3a24", roughness=0.85)
tunic = lp.mat("Tunic", "#9a6a42", roughness=0.85)
trouser = lp.mat("Trousers", "#6b5340", roughness=0.85)
boot = lp.mat("Boots", "#3b2e24", roughness=0.8)
belt = lp.mat("Belt", "#5a3a24", roughness=0.8)
eye_white = lp.mat("EyeWhite", "#f6efe2", roughness=0.3)
eye_dark = lp.mat("EyeDark", "#2a2018", roughness=0.25)

S = dict(smooth=True)
SUB = dict(smooth=True, subdiv=1)

# --- body: one fused skin -------------------------------------------------------
HEAD_C, HEAD_R = (0, -0.02, 1.60), (0.105, 0.11, 0.135)
pieces = [
    lp.part("sphere", "s_head", HEAD_C, HEAD_R, segments=20, rings=14, **S),
    lp.part("sphere", "s_jaw", (0, -0.055, 1.52), (0.085, 0.085, 0.075), segments=16, rings=10, **S),
    lp.part("sphere", "s_nose", (0, -0.128, 1.585), (0.024, 0.032, 0.03), rot=(18, 0, 0), segments=10, rings=8, **S),
    lp.limb("s_neck", (0, -0.01, 1.40), (0, -0.02, 1.50), 0.052, 0.046, **S),
    lp.part("sphere", "s_chest", (0, 0, 1.27), (0.155, 0.105, 0.16), segments=18, rings=12, **S),
    lp.part("sphere", "s_belly", (0, -0.005, 1.09), (0.135, 0.10, 0.13), segments=18, rings=12, **S),
    lp.part("sphere", "s_pelvis", (0, 0, 0.95), (0.125, 0.095, 0.085), segments=16, rings=10, **S),
]
for x in (1, -1):
    sh, el, wr = V((0.16 * x, 0, 1.40)), V((0.195 * x, -0.005, 1.17)), V((0.215 * x, -0.02, 0.955))
    pieces += [
        lp.part("sphere", "s_shoulder", tuple(sh), (0.055, 0.055, 0.055), segments=12, rings=8, **S),
        lp.limb("s_upper", tuple(sh), tuple(el), 0.05, 0.04, **S),
        lp.part("sphere", "s_elbow", tuple(el), (0.04, 0.04, 0.04), segments=12, rings=8, **S),
        lp.limb("s_fore", tuple(el), tuple(wr), 0.04, 0.033, **S),
        lp.part("sphere", "s_hand", (0.222 * x, -0.035, 0.905), (0.048, 0.045, 0.06), segments=14, rings=10, **S),
        lp.part("sphere", "s_thumb", (0.20 * x, -0.075, 0.93), (0.02, 0.026, 0.032), rot=(18, 0, 0),
                segments=10, rings=6, **S),
    ]
lp.skin("HumanSkin", pieces, skin, voxel=0.009, smooth_iter=6, tris=2500)

# --- face -----------------------------------------------------------------------
for x in (1, -1):
    d = V((0.42 * x, -1.0, 0.15))
    p = lp.ellipsoid_point(HEAD_C, HEAD_R, d)
    yaw = math.degrees(math.atan2(d.x, -d.y))
    n = (p - V(HEAD_C)).normalized()
    side = "L" if x > 0 else "R"
    lp.part("sphere", "eye_" + side, tuple(p - n * 0.008), (0.026, 0.014, 0.02), rot=(0, 0, yaw),
            mat=eye_white, bone="head", segments=12, rings=8, **S)
    lp.part("sphere", "pupil_" + side, tuple(p + n * 0.004), (0.013, 0.008, 0.014), rot=(0, 0, yaw),
            mat=eye_dark, bone="head", segments=10, rings=6, **S)
    bp = lp.ellipsoid_point(HEAD_C, HEAD_R, V((0.40 * x, -1.0, 0.5)))
    lp.part("sphere", "brow_" + side, tuple(bp), (0.042, 0.012, 0.012), rot=(0, -8 * x, yaw),
            mat=hair, bone="head", segments=10, rings=6, **S)

# mouth: a small soft line
lp.part("sphere", "mouth", (0, -0.118, 1.505), (0.032, 0.008, 0.007), mat=eye_dark, bone="head",
        segments=10, rings=6, **S)

# hair: a simple cap with a short fringe and a nape lock
lp.part("sphere", "hair_cap", (0, 0.008, 1.655), (0.112, 0.112, 0.10), mat=hair, bone="head",
        segments=18, rings=12, **S)
lp.part("sphere", "hair_fringe", (0, -0.085, 1.665), (0.09, 0.045, 0.055), rot=(20, 0, 0),
        mat=hair, bone="head", segments=14, rings=8, **S)
lp.part("sphere", "hair_nape", (0, 0.075, 1.545), (0.07, 0.05, 0.07), mat=hair, bone="head",
        segments=12, rings=8, **S)

# --- clothes --------------------------------------------------------------------
# tunic: one continuous garment built as a lathe from the shoulders down past the
# hips. Two shells share the same silhouette (upper bound to the chest, lower to
# the hips); their seam is hidden under the belt. The hem overlaps the trousers
# top by ~4 cm, so no bare skin shows at the waist.
TUNIC_PROFILE = [
    (0.89, 0.192), (0.95, 0.188), (1.02, 0.176), (1.09, 0.168), (1.16, 0.168),
    (1.23, 0.174), (1.29, 0.174), (1.34, 0.161), (1.38, 0.135), (1.40, 0.100),
    (1.41, 0.030),
]


def tunic_radius(z):
    for (z0, r0), (z1, r1) in zip(TUNIC_PROFILE, TUNIC_PROFILE[1:]):
        if z0 <= z <= z1:
            return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
    return TUNIC_PROFILE[-1][1]


def tunic_shell(name, z_bot, z_top, bone, grow=0.0):
    obj = lp.part("sphere", name, (0, 0, 0), (1, 1, 1), mat=tunic, bone=bone,
                  segments=14, rings=11, **S)

    def shape(v):
        t = math.acos(max(-1.0, min(1.0, v.z))) / math.pi  # uniform per ring
        z = z_top - t * (z_top - z_bot)
        if abs(v.x) < 1e-9 and abs(v.y) < 1e-9:
            return V((0.0, 0.0, z))
        ang = math.atan2(v.y, v.x)
        r = tunic_radius(z) + grow
        return V((math.cos(ang) * r, math.sin(ang) * r * 0.76, z))

    lp.deform(obj, shape)
    return obj


tunic_shell("tunic_upper", 1.02, 1.41, "chest")
tunic_shell("tunic_skirt", 0.89, 1.07, "hips", grow=0.003)

# dark belt ring sitting proud on the tunic at the waist, hiding the shell seam
lp.part("torus", "belt", (0, 0, 1.05), (1, 0.80, 1), radius=0.181, radius2=0.022, mat=belt,
        bone="hips", segments=16, **S)
lp.part("sphere", "buckle", (0, -0.168, 1.05), (0.028, 0.012, 0.026), mat=belt, bone="hips",
        segments=10, rings=6, **S)
# simple collar
lp.part("torus", "collar", (0, -0.005, 1.415), (1, 0.85, 1), radius=0.088, radius2=0.018, mat=tunic,
        bone="chest", segments=12, **S)

for x in (1, -1):
    side = "L" if x > 0 else "R"
    hip = (0.085 * x, 0, 0.95)
    lp.limb("trouser_thigh_" + side, hip, (0.09 * x, 0, 0.52), 0.085, 0.062, mat=trouser,
            bone="thigh_" + side, segments=12)
    lp.limb("trouser_shin_" + side, (0.09 * x, 0, 0.52), (0.09 * x, 0.008, 0.13), 0.062, 0.05,
            mat=trouser, bone="shin_" + side, segments=12)
    # boots: shaft + rounded foot, base exactly on Z=0
    lp.limb("boot_shaft_" + side, (0.09 * x, 0.004, 0.30), (0.09 * x, 0.004, 0.07), 0.062, 0.068,
            mat=boot, bone="shin_" + side, segments=12)
    lp.part("sphere", "boot_foot_" + side, (0.09 * x, -0.055, 0.055), (0.07, 0.135, 0.055),
            mat=boot, bone="foot_" + side, segments=14, rings=10, **S)

# --- rig --------------------------------------------------------------------
B = [
    ("root", (0, 0, 0), (0, 0, 0.3), None),
    ("hips", (0, 0, 0.90), (0, 0, 1.02), "root"),
    ("spine", (0, 0, 1.02), (0, 0, 1.18), "hips"),
    ("chest", (0, 0, 1.18), (0, 0, 1.40), "spine"),
    ("head", (0, 0, 1.40), (0, -0.01, 1.70), "chest"),
]
for s, x in (("L", 1), ("R", -1)):
    B += [
        ("upper_arm_" + s, (0.16 * x, 0, 1.40), (0.195 * x, -0.005, 1.17), "chest"),
        ("forearm_" + s, (0.195 * x, -0.005, 1.17), (0.215 * x, -0.02, 0.955), "upper_arm_" + s),
        ("thigh_" + s, (0.085 * x, 0, 0.95), (0.09 * x, 0, 0.52), "hips"),
        ("shin_" + s, (0.09 * x, 0, 0.52), (0.09 * x, 0.008, 0.12), "thigh_" + s),
        ("foot_" + s, (0.09 * x, 0.008, 0.12), (0.09 * x, -0.17, 0.035), "shin_" + s),
    ]
arm = lp.rig(B, "CitizenHuman")
lp.bind(arm, "CitizenHumanBody")

# --- animation --------------------------------------------------------------
# Up-pointing bones (spine/chest/head): +X leans forward. Down-pointing limbs:
# -X swings forward. Hips location Y is up/down (bone-local).
REST = {
    "upper_arm_L": (0, 0, 4), "upper_arm_R": (0, 0, -4),
    "forearm_L": (-6, 0, 0), "forearm_R": (-6, 0, 0),
}


def pose(**over):
    p = dict(REST)
    for k, v in over.items():
        p[k] = v
    return p


lp.anim(arm, "Idle", 60, {
    0: pose(),
    30: pose(chest=(2, 0, 0), head=(2, 5, 0), hips={"loc": (0, 0.008, 0)},
             upper_arm_L=(3, 0, 6), upper_arm_R=(3, 0, -6), forearm_L=(-10, 0, 0), forearm_R=(-10, 0, 0)),
})


def stride(length, swing, knee, arm_swing, bob, lean):
    half = length // 2
    q = length // 4

    def step(sign, up):
        return pose(
            hips={"loc": (0, bob if up else 0, 0), "rot": (0, 5 * sign, 0)},
            chest=(3 + lean, -5 * sign, 0),
            head=(-1, 4 * sign, 0),
            thigh_L=(-swing * sign, 0, 0), thigh_R=(swing * sign, 0, 0),
            shin_L=(knee if sign < 0 else 4, 0, 0), shin_R=(knee if sign > 0 else 4, 0, 0),
            foot_L=(-8 if sign < 0 else 0, 0, 0), foot_R=(-8 if sign > 0 else 0, 0, 0),
            upper_arm_L=(arm_swing * sign, 0, 5), upper_arm_R=(-arm_swing * sign, 0, -5),
            forearm_L=(-12 - max(0, arm_swing * sign) * 0.4, 0, 0),
            forearm_R=(-12 - max(0, -arm_swing * sign) * 0.4, 0, 0),
        )
    return {0: step(1, False), q: step(0.0001, True), half: step(-1, False), half + q: step(-0.0001, True)}


lp.anim(arm, "Walk", 28, stride(28, 24, 34, 20, 0.022, 3))
lp.anim(arm, "Run", 18, stride(18, 40, 66, 36, 0.05, 12))

# two-handed overhead chop, loop
lp.anim(arm, "Work", 32, {
    0: pose(hips={"loc": (0, -0.03, 0)}, chest=(14, 0, 0), head=(-8, 0, 0),
            upper_arm_L=(-28, 0, 18), upper_arm_R=(-28, 0, -18),
            forearm_L=(-45, 0, 0), forearm_R=(-45, 0, 0),
            thigh_L=(-10, 0, 0), thigh_R=(-10, 0, 0), shin_L=(16, 0, 0), shin_R=(16, 0, 0)),
    10: pose(hips={"loc": (0, 0.01, 0)}, chest=(-6, 0, 0), head=(6, 0, 0),
             upper_arm_L=(-150, 0, 14), upper_arm_R=(-150, 0, -14),
             forearm_L=(-30, 0, 0), forearm_R=(-30, 0, 0)),
    14: pose(hips={"loc": (0, -0.02, 0)}, chest=(26, 0, 0), head=(-18, 0, 0),
             upper_arm_L=(-58, 0, 16), upper_arm_R=(-58, 0, -16),
             forearm_L=(-18, 0, 0), forearm_R=(-18, 0, 0),
             thigh_L=(-16, 0, 0), thigh_R=(-16, 0, 0), shin_L=(24, 0, 0), shin_R=(24, 0, 0)),
    20: pose(hips={"loc": (0, -0.04, 0)}, chest=(30, 0, 0), head=(-22, 0, 0),
             upper_arm_L=(-40, 0, 18), upper_arm_R=(-40, 0, -18),
             forearm_L=(-26, 0, 0), forearm_R=(-26, 0, 0),
             thigh_L=(-18, 0, 0), thigh_R=(-18, 0, 0), shin_L=(26, 0, 0), shin_R=(26, 0, 0)),
})

# right hand carries food to the mouth, loop
lp.anim(arm, "Eat", 40, {
    0: pose(hips={"loc": (0, -0.01, 0)}, chest=(5, 0, 0),
            upper_arm_R=(-42, 0, -16), forearm_R=(-64, 0, 0), head=(2, 0, 0)),
    12: pose(hips={"loc": (0, -0.01, 0)}, chest=(5, 0, 0),
             upper_arm_R=(-64, 0, -34), forearm_R=(-112, 0, 0), head=(6, -6, 0)),
    20: pose(hips={"loc": (0, -0.01, 0)}, chest=(3, 0, 0),
             upper_arm_R=(-70, 0, -38), forearm_R=(-128, 0, 0), head=(9, -8, 0)),
    28: pose(hips={"loc": (0, -0.01, 0)}, chest=(5, 0, 0),
             upper_arm_R=(-58, 0, -28), forearm_R=(-100, 0, 0), head=(4, -4, 0)),
})

# lying on the ground, rolled onto one side; the root lays the body down and
# rolls it ~80 degrees so the front faces the camera side. Arms rest along the
# body with the forearms folded in front of the chest; the spine breathes slowly.
SLEEP_ROOT = {"rot": (-88, 0, 80), "loc": (0, 0.02, 0.0)}


def sleep(chest, spine, head_turn, breath):
    return pose(
        root=SLEEP_ROOT, hips={"loc": (0, 0.01, 0)},
        spine=(spine, 0, 0), chest=(chest, 0, 0), head=(2, head_turn, 0),
        thigh_L=(-12, 0, 6), thigh_R=(-17, 0, -4),
        shin_L=(26, 0, 0), shin_R=(32, 0, 0),
        upper_arm_L=(-8, 0, 10), upper_arm_R=(-12, 0, -9),
        forearm_L=(-118 - breath, 0, 0), forearm_R=(-108 - breath, 0, 0),
        foot_L=(-6, 0, 0), foot_R=(-6, 0, 0))


lp.anim(arm, "Sleep", 72, {
    0: sleep(chest=8, spine=4, head_turn=16, breath=0),
    18: sleep(chest=11, spine=6, head_turn=16, breath=2),
    36: sleep(chest=13, spine=8, head_turn=16, breath=0),
    54: sleep(chest=10, spine=6, head_turn=16, breath=2),
})

# conversational gestures
lp.anim(arm, "Talk", 48, {
    0: pose(chest=(2, 0, 0), head=(0, 4, 0),
            upper_arm_L=(-18, 0, 14), upper_arm_R=(-10, 0, -8),
            forearm_L=(-48, 0, 0), forearm_R=(-24, 0, 0)),
    12: pose(chest=(3, -4, 0), head=(3, -8, 0),
             upper_arm_L=(-34, 0, 22), upper_arm_R=(-8, 0, -8),
             forearm_L=(-62, 0, 0), forearm_R=(-20, 0, 0)),
    24: pose(chest=(2, 4, 0), head=(-2, 9, 0),
             upper_arm_L=(-14, 0, 12), upper_arm_R=(-30, 0, -24),
             forearm_L=(-36, 0, 0), forearm_R=(-58, 0, 0)),
    36: pose(chest=(3, -2, 0), head=(2, -4, 0),
             upper_arm_L=(-26, 0, 18), upper_arm_R=(-20, 0, -14),
             forearm_L=(-54, 0, 0), forearm_R=(-46, 0, 0)),
})

lp.anim(arm, "Death", 36, {
    0: pose(),
    6: pose(chest=(-16, 0, 0), head=(-22, 0, 0),
            upper_arm_L=(-40, 0, 26), upper_arm_R=(-40, 0, -26)),
    18: pose(root={"rot": (-55, 0, 0), "loc": (0, 0.04, 0.0)}, chest=(-8, 0, 0), head=(-16, 12, 0),
             thigh_L=(-26, 0, 0), thigh_R=(-16, 0, 0), shin_L=(30, 0, 0),
             upper_arm_L=(-90, 0, 40), upper_arm_R=(-84, 0, -40)),
    36: pose(root={"rot": (-90, 0, 0), "loc": (0, 0.02, 0.0)}, chest=(-2, 0, 0), head=(-6, 20, 0),
             thigh_L=(-18, 0, 0), thigh_R=(-10, 0, 0), shin_L=(20, 0, 0),
             upper_arm_L=(-96, 0, 46), upper_arm_R=(-88, 0, -44)),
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
        for name, frame in (("Idle", 0), ("Walk", 7), ("Work", 14), ("Sleep", 0)):
            lp.preview(PREVIEW.replace(".png", "_%s.png" % name), name, frame)
    print("PREVIEW", PREVIEW)
