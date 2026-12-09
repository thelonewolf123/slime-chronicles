"""Tollen citizen: a 1.35 m broad, stocky digger in a leather apron with a copper ear ring.

blender -b -P asset-src/citizens/citizen_tollen.py -- <out.glb> [preview.png] [--blend <path>]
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
    HERE, "..", "..", "assets", "models", "citizens", "citizen_tollen.glb"))
PREVIEW = os.path.abspath(args[1]) if len(args) > 1 else None
BLEND_PATH = os.path.abspath(BLEND) if BLEND else os.path.join(
    HERE, "..", "blend", "citizens", "citizen_tollen.blend")
V = mathutils.Vector

lp.reset()

# Material names are the tint keys for story.mjs (`tint: { Skin: '=#hex' }`).
skin = lp.mat("Skin", "#8a6a4a", roughness=0.8)
hair = lp.mat("Hair", "#2e2a2a", roughness=0.9)
tunic = lp.mat("Tunic", "#6f7378", roughness=0.85)
trouser = lp.mat("Trousers", "#5a3a24", roughness=0.85)
boot = lp.mat("Boots", "#3b2e24", roughness=0.8)
apron = lp.mat("Apron", "#b08a5a", roughness=0.75)
copper = lp.mat("Copper", "#b87333", roughness=0.35, metallic=0.85)
eye_white = lp.mat("EyeWhite", "#f6efe2", roughness=0.3)
eye_dark = lp.mat("EyeDark", "#241a12", roughness=0.25)

S = dict(smooth=True)

# --- body: one fused skin -------------------------------------------------------
HEAD_C, HEAD_R = (0, -0.015, 1.19), (0.125, 0.12, 0.115)
pieces = [
    lp.part("sphere", "s_head", HEAD_C, HEAD_R, segments=20, rings=12, **S),
    lp.part("sphere", "s_jaw", (0, -0.055, 1.115), (0.10, 0.09, 0.07), segments=16, rings=10, **S),
    lp.part("sphere", "s_brow", (0, -0.10, 1.235), (0.10, 0.05, 0.035), segments=16, rings=8, **S),
    lp.part("sphere", "s_nose", (0, -0.135, 1.15), (0.035, 0.04, 0.035), rot=(12, 0, 0),
            segments=12, rings=8, **S),
    lp.limb("s_neck", (0, -0.005, 1.02), (0, -0.01, 1.13), 0.075, 0.065, **S),
    lp.part("sphere", "s_chest", (0, 0, 1.00), (0.21, 0.14, 0.15), segments=18, rings=12, **S),
    lp.part("sphere", "s_belly", (0, -0.015, 0.83), (0.20, 0.15, 0.13), segments=18, rings=12, **S),
    lp.part("sphere", "s_pelvis", (0, 0, 0.68), (0.175, 0.125, 0.09), segments=16, rings=10, **S),
]
for x in (1, -1):
    sh, el, wr = V((0.225 * x, 0, 1.04)), V((0.255 * x, -0.01, 0.78)), V((0.265 * x, -0.03, 0.53))
    pieces += [
        lp.part("sphere", "s_shoulder", tuple(sh), (0.075, 0.07, 0.065), segments=12, rings=8, **S),
        lp.limb("s_upper", tuple(sh), tuple(el), 0.065, 0.052, **S),
        lp.part("sphere", "s_elbow", tuple(el), (0.052, 0.052, 0.052), segments=12, rings=8, **S),
        lp.limb("s_fore", tuple(el), tuple(wr), 0.055, 0.048, **S),
        lp.part("sphere", "s_hand", (0.272 * x, -0.045, 0.475), (0.062, 0.052, 0.068), segments=14,
                rings=10, **S),
        lp.part("sphere", "s_thumb", (0.245 * x, -0.085, 0.50), (0.025, 0.03, 0.038), rot=(16, 0, 0),
                segments=10, rings=6, **S),
    ]
lp.skin("TollenSkin", pieces, skin, voxel=0.011, smooth_iter=6, tris=2150)

# --- face -----------------------------------------------------------------------
for x in (1, -1):
    d = V((0.42 * x, -1.0, 0.05))
    p = lp.ellipsoid_point(HEAD_C, HEAD_R, d)
    yaw = math.degrees(math.atan2(d.x, -d.y))
    n = (p - V(HEAD_C)).normalized()
    side = "L" if x > 0 else "R"
    lp.part("sphere", "eye_" + side, tuple(p - n * 0.006), (0.03, 0.015, 0.023), rot=(0, 0, yaw),
            mat=eye_white, bone="head", segments=12, rings=8, **S)
    lp.part("sphere", "pupil_" + side, tuple(p + n * 0.005), (0.015, 0.008, 0.016), rot=(0, 0, yaw),
            mat=eye_dark, bone="head", segments=10, rings=6, **S)
    # heavy overhanging brow, the Tollen's signature
    bp = lp.ellipsoid_point(HEAD_C, HEAD_R, V((0.42 * x, -1.0, 0.42)))
    lp.part("sphere", "brow_" + side, tuple(bp - V((0, 0.005, 0))), (0.058, 0.03, 0.022),
            rot=(0, -10 * x, yaw), mat=hair, bone="head", segments=12, rings=8, **S)

lp.part("sphere", "mouth", (0, -0.112, 1.075), (0.045, 0.01, 0.009), mat=eye_dark, bone="head",
        segments=10, rings=6, **S)

# short hair cap, low over the skull
lp.part("sphere", "hair_cap", (0, 0.012, 1.255), (0.13, 0.115, 0.085), mat=hair, bone="head",
        segments=16, rings=10, **S)
lp.part("sphere", "hair_nape", (0, 0.085, 1.13), (0.09, 0.055, 0.075), mat=hair, bone="head",
        segments=12, rings=8, **S)

# copper ear ring on the left ear
lp.part("torus", "ear_ring", (0.128, -0.01, 1.13), radius=0.038, radius2=0.009, rot=(0, 90, 0),
        mat=copper, bone="head", segments=14, **S)

# --- clothes --------------------------------------------------------------------
# slate tunic over the broad chest; leather apron hangs in front
lp.part("sphere", "tunic_chest", (0, -0.002, 0.99), (0.225, 0.15, 0.175), mat=tunic, bone="chest",
        segments=18, rings=12, **S)
lp.limb("tunic_skirt", (0, 0, 0.80), (0, 0, 0.62), 0.20, 0.215, mat=tunic, bone="hips",
        segments=16, **S)

# leather work apron: a curved lower panel from the waist to just above the
# knees, a narrower bib up to mid-chest, and two thin straps over the shoulders.
def _grid(obj, cuts):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


apron_panel = lp.part("cube", "apron", (0, -0.225, 0.61), scale=(0.44, 0.04, 0.38), mat=apron,
                      bone="hips")
_grid(apron_panel, 4)


def _apron_shape(v):
    t = (v.z - 0.42) / 0.38  # 0 at the hem, 1 at the waist
    taper = 0.84 + 0.16 * t
    wrap = 0.075 * (v.x / 0.22) ** 2  # sides curve back around the belly
    hang = 0.012 * (1.0 - t) ** 2  # hem drifts slightly forward
    return V((v.x * taper, v.y + wrap + hang, v.z))


lp.deform(apron_panel, _apron_shape)

apron_bib = lp.part("cube", "apron_bib", (0, -0.155, 0.89), scale=(0.22, 0.03, 0.24),
                    mat=apron, bone="spine")
_grid(apron_bib, 3)


def _bib_shape(v):
    t = (v.z - 0.77) / 0.24
    return V((v.x, v.y - 0.075 * (1.0 - t) + 0.03 * (v.x / 0.11) ** 2, v.z))


lp.deform(apron_bib, _bib_shape)

for x in (1, -1):
    lp.limb("apron_strap_front", (0.08 * x, -0.17, 1.00), (0.125 * x, -0.07, 1.125),
            0.015, 0.015, mat=apron, bone="chest", segments=8, smooth=False)
    lp.limb("apron_strap_shoulder", (0.125 * x, -0.07, 1.125), (0.125 * x, 0.07, 1.125),
            0.015, 0.015, mat=apron, bone="chest", segments=8, smooth=False)
    lp.limb("apron_strap_back", (0.125 * x, 0.07, 1.125), (0.10 * x, 0.13, 0.95),
            0.015, 0.015, mat=apron, bone="chest", segments=8, smooth=False)
lp.part("sphere", "apron_pocket", (0, -0.248, 0.58), (0.06, 0.014, 0.045), mat=apron,
        bone="hips", segments=12, rings=8, **S)

for x in (1, -1):
    side = "L" if x > 0 else "R"
    lp.limb("trouser_thigh_" + side, (0.10 * x, 0, 0.68), (0.11 * x, 0, 0.38), 0.10, 0.082,
            mat=trouser, bone="thigh_" + side, segments=12)
    lp.limb("trouser_shin_" + side, (0.11 * x, 0, 0.38), (0.11 * x, 0.006, 0.12), 0.082, 0.065,
            mat=trouser, bone="shin_" + side, segments=12)
    lp.limb("boot_shaft_" + side, (0.11 * x, 0.004, 0.26), (0.11 * x, 0.004, 0.07), 0.078, 0.082,
            mat=boot, bone="shin_" + side, segments=12)
    lp.part("sphere", "boot_foot_" + side, (0.11 * x, -0.06, 0.058), (0.082, 0.145, 0.058),
            mat=boot, bone="foot_" + side, segments=14, rings=10, **S)

# --- rig --------------------------------------------------------------------
B = [
    ("root", (0, 0, 0), (0, 0, 0.3), None),
    ("hips", (0, 0, 0.63), (0, 0, 0.76), "root"),
    ("spine", (0, 0, 0.76), (0, 0, 0.90), "hips"),
    ("chest", (0, 0, 0.90), (0, 0, 1.06), "spine"),
    ("head", (0, 0, 1.06), (0, -0.01, 1.32), "chest"),
]
for s, x in (("L", 1), ("R", -1)):
    B += [
        ("upper_arm_" + s, (0.225 * x, 0, 1.04), (0.255 * x, -0.01, 0.78), "chest"),
        ("forearm_" + s, (0.255 * x, -0.01, 0.78), (0.265 * x, -0.03, 0.53), "upper_arm_" + s),
        ("thigh_" + s, (0.10 * x, 0, 0.68), (0.11 * x, 0, 0.38), "hips"),
        ("shin_" + s, (0.11 * x, 0, 0.38), (0.11 * x, 0.006, 0.12), "thigh_" + s),
        ("foot_" + s, (0.11 * x, 0.006, 0.12), (0.11 * x, -0.18, 0.04), "shin_" + s),
    ]
arm = lp.rig(B, "CitizenTollen")
lp.bind(arm, "CitizenTollenBody")

# --- animation --------------------------------------------------------------
REST = {
    "upper_arm_L": (0, 0, 8), "upper_arm_R": (0, 0, -8),
    "forearm_L": (-8, 0, 0), "forearm_R": (-8, 0, 0),
    "chest": (3, 0, 0), "head": (-2, 0, 0),
}


def pose(**over):
    p = dict(REST)
    for k, v in over.items():
        p[k] = v
    return p


lp.anim(arm, "Idle", 60, {
    0: pose(),
    30: pose(chest=(5, 0, 0), head=(-4, 6, 0), hips={"loc": (0, 0.01, 0)},
             upper_arm_L=(2, 0, 11), upper_arm_R=(2, 0, -11),
             forearm_L=(-14, 0, 0), forearm_R=(-14, 0, 0)),
})


def stride(length, swing, knee, arm_swing, bob, lean):
    half = length // 2
    q = length // 4

    def step(sign, up):
        return pose(
            hips={"loc": (0, bob if up else 0, 0), "rot": (0, 5 * sign, 0)},
            chest=(3 + lean, -5 * sign, 0),
            head=(-2, 4 * sign, 0),
            thigh_L=(-swing * sign, 0, 0), thigh_R=(swing * sign, 0, 0),
            shin_L=(knee if sign < 0 else 5, 0, 0), shin_R=(knee if sign > 0 else 5, 0, 0),
            foot_L=(-8 if sign < 0 else 0, 0, 0), foot_R=(-8 if sign > 0 else 0, 0, 0),
            upper_arm_L=(arm_swing * sign, 0, 8), upper_arm_R=(-arm_swing * sign, 0, -8),
            forearm_L=(-12 - max(0, arm_swing * sign) * 0.4, 0, 0),
            forearm_R=(-12 - max(0, -arm_swing * sign) * 0.4, 0, 0),
        )
    return {0: step(1, False), q: step(0.0001, True), half: step(-1, False), half + q: step(-0.0001, True)}


lp.anim(arm, "Walk", 30, stride(30, 22, 32, 16, 0.018, 2))
lp.anim(arm, "Run", 20, stride(20, 36, 62, 30, 0.042, 10))

# two-handed digging swing, loop
lp.anim(arm, "Work", 36, {
    0: pose(hips={"loc": (0, -0.04, 0)}, chest=(18, 0, 0), head=(-10, 0, 0),
            upper_arm_L=(-30, 0, 22), upper_arm_R=(-30, 0, -22),
            forearm_L=(-50, 0, 0), forearm_R=(-50, 0, 0),
            thigh_L=(-12, 0, 0), thigh_R=(-12, 0, 0), shin_L=(18, 0, 0), shin_R=(18, 0, 0)),
    10: pose(hips={"loc": (0, 0.005, 0)}, chest=(-8, 0, 0), head=(8, 0, 0),
             upper_arm_L=(-155, 0, 16), upper_arm_R=(-155, 0, -16),
             forearm_L=(-28, 0, 0), forearm_R=(-28, 0, 0)),
    16: pose(hips={"loc": (0, -0.03, 0)}, chest=(30, 0, 0), head=(-22, 0, 0),
             upper_arm_L=(-62, 0, 18), upper_arm_R=(-62, 0, -18),
             forearm_L=(-16, 0, 0), forearm_R=(-16, 0, 0),
             thigh_L=(-18, 0, 0), thigh_R=(-18, 0, 0), shin_L=(28, 0, 0), shin_R=(28, 0, 0)),
    24: pose(hips={"loc": (0, -0.05, 0)}, chest=(34, 0, 0), head=(-24, 0, 0),
             upper_arm_L=(-42, 0, 20), upper_arm_R=(-42, 0, -20),
             forearm_L=(-24, 0, 0), forearm_R=(-24, 0, 0),
             thigh_L=(-20, 0, 0), thigh_R=(-20, 0, 0), shin_L=(30, 0, 0), shin_R=(30, 0, 0)),
})

# right hand carries food to the mouth, loop
lp.anim(arm, "Eat", 40, {
    0: pose(hips={"loc": (0, -0.01, 0)}, chest=(6, 0, 0),
            upper_arm_R=(-38, 0, -18), forearm_R=(-58, 0, 0), head=(2, 0, 0)),
    12: pose(hips={"loc": (0, -0.01, 0)}, chest=(6, 0, 0),
             upper_arm_R=(-60, 0, -36), forearm_R=(-104, 0, 0), head=(6, -6, 0)),
    20: pose(hips={"loc": (0, -0.01, 0)}, chest=(4, 0, 0),
             upper_arm_R=(-66, 0, -40), forearm_R=(-120, 0, 0), head=(9, -8, 0)),
    28: pose(hips={"loc": (0, -0.01, 0)}, chest=(6, 0, 0),
             upper_arm_R=(-56, 0, -30), forearm_R=(-92, 0, 0), head=(4, -4, 0)),
})

# lying on the ground, rolled onto one side; the root lays the body down and
# rolls it ~80 degrees so the front faces the camera side. Arms rest along the
# body with the forearms folded in front of the chest; the spine breathes slowly.
SLEEP_ROOT = {"rot": (-88, 0, 80), "loc": (0, 0.02, 0.0)}


def sleep(chest, spine, head_turn, breath):
    return pose(
        root=SLEEP_ROOT, hips={"loc": (0, 0.01, 0)},
        spine=(spine, 0, 0), chest=(chest, 0, 0), head=(2, head_turn, 0),
        thigh_L=(-14, 0, 6), thigh_R=(-19, 0, -4),
        shin_L=(28, 0, 0), shin_R=(34, 0, 0),
        upper_arm_L=(-8, 0, 10), upper_arm_R=(-12, 0, -9),
        forearm_L=(-114 - breath, 0, 0), forearm_R=(-104 - breath, 0, 0),
        foot_L=(-6, 0, 0), foot_R=(-6, 0, 0))


lp.anim(arm, "Sleep", 72, {
    0: sleep(chest=8, spine=4, head_turn=16, breath=0),
    18: sleep(chest=11, spine=6, head_turn=16, breath=2),
    36: sleep(chest=13, spine=8, head_turn=16, breath=0),
    54: sleep(chest=10, spine=6, head_turn=16, breath=2),
})

# broad conversational gestures
lp.anim(arm, "Talk", 48, {
    0: pose(chest=(4, 0, 0), head=(0, 4, 0),
            upper_arm_L=(-20, 0, 22), upper_arm_R=(-10, 0, -14),
            forearm_L=(-52, 0, 0), forearm_R=(-26, 0, 0)),
    12: pose(chest=(5, -5, 0), head=(3, -8, 0),
             upper_arm_L=(-38, 0, 30), upper_arm_R=(-8, 0, -14),
             forearm_L=(-68, 0, 0), forearm_R=(-22, 0, 0)),
    24: pose(chest=(3, 5, 0), head=(-2, 9, 0),
             upper_arm_L=(-16, 0, 20), upper_arm_R=(-34, 0, -32),
             forearm_L=(-40, 0, 0), forearm_R=(-62, 0, 0)),
    36: pose(chest=(5, -2, 0), head=(2, -4, 0),
             upper_arm_L=(-28, 0, 26), upper_arm_R=(-22, 0, -22),
             forearm_L=(-58, 0, 0), forearm_R=(-50, 0, 0)),
})

lp.anim(arm, "Death", 36, {
    0: pose(),
    6: pose(chest=(-16, 0, 0), head=(-20, 0, 0),
            upper_arm_L=(-44, 0, 32), upper_arm_R=(-44, 0, -32)),
    18: pose(root={"rot": (-55, 0, 0), "loc": (0, 0.04, 0.0)}, chest=(-8, 0, 0), head=(-14, 12, 0),
             thigh_L=(-22, 0, 0), thigh_R=(-14, 0, 0), shin_L=(28, 0, 0),
             upper_arm_L=(-92, 0, 42), upper_arm_R=(-86, 0, -42)),
    36: pose(root={"rot": (-90, 0, 0), "loc": (0, 0.02, 0.0)}, chest=(-2, 0, 0), head=(-6, 18, 0),
             thigh_L=(-14, 0, 0), thigh_R=(-8, 0, 0), shin_L=(18, 0, 0),
             upper_arm_L=(-98, 0, 48), upper_arm_R=(-90, 0, -46)),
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
