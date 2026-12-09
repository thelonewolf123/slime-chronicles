"""Wed citizen: a 1.85 m slender lichen-grown elder in a long robe, barefoot.

Modelled in Sculta (asset-src/citizens/sculta, realistic anatomy); rigged and animated here.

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

# --- model: sculpted in Sculta ----------------------------------------------------
# Realistic anatomy and clothes are modelled in Sculta by asset-src/citizens/sculta/
# (species_wed.py). This script only rigs, weights and animates it. Material names
# are the tint keys.
SCULTA_GLB = lp.sculta_asset("wed", os.path.join(HERE, "..", "sculta-out", "citizen_wed.glb"))
ARMS = ["upper_arm_L", "upper_arm_R", "forearm_L", "forearm_R"]
lp.import_sculta(SCULTA_GLB, rigid={'eye_white': 'head', 'iris': 'head', 'pupil': 'head'},
                 exclude={n: ARMS for n in ('tunic', 'belt', 'collar', 'lichen')})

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
