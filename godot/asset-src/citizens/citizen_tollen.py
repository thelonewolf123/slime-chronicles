"""Tollen citizen: a 1.35 m broad, stocky digger in a leather apron with a copper ear ring, barefoot.

Modelled in Sculta (asset-src/citizens/sculta, realistic anatomy); rigged and animated here.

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

# --- model: sculpted in Sculta ----------------------------------------------------
# Realistic anatomy and clothes are modelled in Sculta by asset-src/citizens/sculta/
# (species_tollen.py). This script only rigs, weights and animates it. Material names
# are the tint keys.
SCULTA_GLB = lp.sculta_asset("tollen", os.path.join(HERE, "..", "sculta-out", "citizen_tollen.glb"))
ARMS = ["upper_arm_L", "upper_arm_R", "forearm_L", "forearm_R"]
lp.import_sculta(SCULTA_GLB, rigid={'eye_white': 'head', 'iris': 'head', 'pupil': 'head', 'ear_ring': 'head'},
                 exclude={n: ARMS for n in ('tunic', 'belt', 'collar', 'trousers', 'apron')})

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
