"""Rig and animate Stoneback, the Dam-King (Blender, headless).

    blender -b -P asset-src/creatures/stoneback.py -- [out.glb] [preview.png]

The rocks are modelled in Sculta (asset-src/creatures/stoneback_sculta.py,
rebuilt here when missing or older than the builder). Every part is named
"<bone>__<n>" and bound rigidly to that bone: a golem of stones hinged at the
joints. Animations match what scripts/enemy/stoneback.gd plays:

  Idle, Walk           loops
  Raise                slam windup: both fists overhead (held)
  Attack               the slam lands: fists hammer the ground
  HitReact             stuck after the slam, roots exposed, straining (~2.7 s)
  Punch                Rising Earth: one fist drives into the ground
  Wave                 Stone Cage: a roar, arms flung wide, then a double slam
  Death                buckles to its knees and slumps forward onto its fists
"""

import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import lowpoly as lp  # noqa: E402

BUILDER = os.path.join(HERE, "stoneback_sculta.py")
PARTS = os.path.join(HERE, "..", "sculta-out", "stoneback_parts.glb")

out, preview_path, blend_path = lp.cli("characters", "stoneback")

if not os.path.exists(PARTS) or os.path.getmtime(PARTS) < os.path.getmtime(BUILDER):
    subprocess.run([sys.executable, BUILDER], check=True)

lp.reset()


def bone_of(name):
    base = name.split("__")[0].split(".")[0]
    if base.endswith("_L") or base.endswith("_R"):
        base = base[:-2] + "." + base[-1]
    return base


# Read the part names straight from the GLB's JSON chunk, then bind every
# part rigidly to the bone its name starts with.
import json  # noqa: E402
import struct  # noqa: E402

with open(PARTS, "rb") as fh:
    fh.seek(12)
    size, _kind = struct.unpack("<II", fh.read(8))
    gltf = json.loads(fh.read(size))
names = [n["name"] for n in gltf["nodes"] if "mesh" in n]
print("parts", len(names), "meshes", len(gltf["meshes"]))
lp.import_sculta(PARTS, rigid={n: bone_of(n) for n in names}, auto=())

B = [
    ("hips", (0, 0, 1.05), (0, 0, 1.28), None),
    ("spine", (0, 0, 1.28), (0, 0.02, 1.65), "hips"),
    ("chest", (0, 0.02, 1.65), (0, 0, 2.2), "spine"),
    ("head", (0, -0.30, 2.2), (0, -0.32, 2.55), "chest"),
]
for s, t in ((1, "L"), (-1, "R")):
    B += [
        ("upperarm." + t, (0.92 * s, 0.02, 2.08), (1.10 * s, 0.0, 1.50), "chest"),
        ("forearm." + t, (1.10 * s, 0.0, 1.50), (1.14 * s, -0.04, 0.98), "upperarm." + t),
        ("hand." + t, (1.14 * s, -0.04, 0.98), (1.15 * s, -0.08, 0.55), "forearm." + t),
        ("thigh." + t, (0.42 * s, 0.0, 1.08), (0.45 * s, 0.0, 0.72), "hips"),
        ("shin." + t, (0.45 * s, 0.0, 0.72), (0.47 * s, 0.0, 0.24), "thigh." + t),
        ("foot." + t, (0.47 * s, 0.0, 0.24), (0.47 * s, -0.40, 0.08), "shin." + t),
    ]
arm = lp.rig(B, "Stoneback")
lp.bind(arm, "StonebackBody")

# Local axes (roll 0): +X on spine/chest/head leans forward, Y twists and Z
# tilts sideways; -X on arm and leg bones swings them forward; on arms -Z (left) / +Z (right) lifts them out to
# the side. Hips location is local: (x, up, back) -> loc[1] raises the body.


def both(pose, bone, rot, mirror_side=True):
    """Set a bone on both sides; side-axis (Y, Z) angles mirror on the right."""
    pose[bone + ".L"] = rot
    pose[bone + ".R"] = (rot[0], -rot[1], -rot[2]) if mirror_side else rot
    return pose


def flat_foot(pose, t, thigh, shin):
    pose["foot." + t] = (-(thigh + shin), 0, 0)


def legs(pose, lt, ls, rt, rs):
    pose["thigh.L"], pose["shin.L"] = (lt, 0, 0), (ls, 0, 0)
    pose["thigh.R"], pose["shin.R"] = (rt, 0, 0), (rs, 0, 0)
    flat_foot(pose, "L", lt, ls)
    flat_foot(pose, "R", rt, rs)
    return pose


def crouch(depth, lean, extra=None):
    """Knees bent by `depth` degrees, hips dropped to match, chest leaning."""
    drop = -0.0042 * depth
    pose = {"hips": {"rot": (0, 0, 0), "loc": (0, drop, 0)}, "chest": (lean, 0, 0)}
    legs(pose, -depth * 0.55, depth, -depth * 0.55, depth)
    pose.update(extra or {})
    return pose


# --- loops -------------------------------------------------------------------

def idle_pose(breath, sway):
    pose = {
        "hips": {"rot": (0, 0, 0), "loc": (0, -0.03 - 0.02 * breath, 0)},
        "spine": (3 + 2 * breath, 0, sway * 2),
        "chest": (4 + 3 * breath, 0, -sway * 2),
        "head": (-6 - 2 * breath, sway * 6, 0),
    }
    both(pose, "upperarm", (4 + 3 * breath, 0, -6 - 2 * breath))
    both(pose, "forearm", (-10 - 3 * breath, 0, 0))
    legs(pose, -6, 12, -6, 12)
    return pose


lp.anim(arm, "Idle", 72, {0: idle_pose(0, 0), 24: idle_pose(1, 0.6), 48: idle_pose(0.3, -0.6)})


def walk_key(phase):
    """phase 0: left foot lands forward; 1: passing; 2: right lands; 3: passing."""
    lead = 1 if phase in (0, 1) else -1
    if phase in (0, 2):
        f, b = -24, 18          # front / back thigh
        fs, bs = 8, 14          # shins
        y = -0.07               # heavy landing
    else:
        f, b = -2, 6
        fs, bs = 6, 46          # back leg swings through, knee high
        y = 0.0
    pose = {"hips": {"rot": (0, 0, 5 * lead), "loc": (0, y, 0)},
            "spine": (6, 0, 0), "chest": (6, -8 * lead, 0), "head": (-8, 6 * lead, 0)}
    if lead == 1:
        legs(pose, f, fs, b, bs)
    else:
        legs(pose, b, bs, f, fs)
    swing = 16 if phase in (0, 2) else 4
    pose["upperarm.L"] = (swing * lead, 0, -8)
    pose["upperarm.R"] = (-swing * lead, 0, 8)
    both(pose, "forearm", (-14, 0, 0))
    return pose


lp.anim(arm, "Walk", 40, {0: walk_key(0), 10: walk_key(1), 20: walk_key(2), 30: walk_key(3)})

# --- slam --------------------------------------------------------------------

def raised():
    pose = {"hips": {"rot": (0, 0, 0), "loc": (0, 0.03, 0)}, "spine": (-6, 0, 0), "chest": (-14, 0, 0), "head": (-12, 0, 0)}
    both(pose, "upperarm", (-165, 0, -14))
    both(pose, "forearm", (-30, 0, 0))
    both(pose, "hand", (-10, 0, 0))
    legs(pose, -4, 8, -4, 8)
    return pose


def smashed(shake=0.0):
    pose = crouch(48, 34, {"spine": (14, 0, shake), "head": (-24, 0, -shake * 2)})
    both(pose, "upperarm", (-62, 0, -6))
    both(pose, "forearm", (-8, 0, 0))
    both(pose, "hand", (16, 0, 0))
    return pose


lp.anim(arm, "Raise", 18, {0: idle_pose(0, 0), 18: raised()}, loop=False)
lp.anim(arm, "Attack", 36, {0: raised(), 4: smashed(), 18: smashed(), 36: idle_pose(0, 0)}, loop=False)

# Stuck: fists buried, straining to tear free -- the roots on its back face the sky.
# The boss plays this the moment the slam lands, so it opens with the blow itself.
stuck = {0: raised(), 4: smashed()}
for k, fr in enumerate(range(10, 58, 6)):
    stuck[fr] = smashed(6 if k % 2 else -6)
    stuck[fr]["hips"]["loc"] = (0, -0.20 - (0.02 if k % 2 else 0), 0)
stuck[66] = idle_pose(0, 0)
lp.anim(arm, "HitReact", 66, stuck, loop=False)

# --- Rising Earth: one fist drives a line of pillars out of the ground ----------
def punch_wind():
    pose = {"hips": {"rot": (0, -8, 0), "loc": (0, 0.0, 0)}, "chest": (-10, -22, 0), "head": (-10, 14, 0)}
    pose["upperarm.R"] = (-150, 0, 20)
    pose["forearm.R"] = (-40, 0, 0)
    pose["upperarm.L"] = (20, 0, -12)
    legs(pose, -10, 14, -2, 10)
    return pose


def punch_hit():
    pose = crouch(40, 30, {"spine": (12, 10, 0)})
    pose["chest"] = (30, 16, 0)
    pose["upperarm.R"] = (-70, 0, 0)
    pose["forearm.R"] = (-6, 0, 0)
    pose["hand.R"] = (18, 0, 0)
    pose["upperarm.L"] = (14, 0, -10)
    return pose


lp.anim(arm, "Punch", 34, {0: idle_pose(0, 0), 10: punch_wind(), 15: punch_hit(), 24: punch_hit(), 34: idle_pose(0, 0)}, loop=False)

# --- Stone Cage: a roar, arms flung wide, then both hands slam down -------------
def roar():
    pose = {"hips": {"rot": (0, 0, 0), "loc": (0, 0.02, 0)}, "spine": (-8, 0, 0), "chest": (-20, 0, 0), "head": (-26, 0, 0)}
    both(pose, "upperarm", (-40, 0, -72))
    both(pose, "forearm", (-36, 0, 0))
    legs(pose, -8, 14, -8, 14)
    return pose


lp.anim(arm, "Wave", 40, {0: idle_pose(0, 0), 10: roar(), 20: roar(), 25: smashed(), 32: smashed(), 40: idle_pose(0, 0)}, loop=False)

# --- Death: buckles to its knees, then slumps forward onto its fists -------------
def kneel(lean, arms, drop):
    pose = {"hips": {"rot": (8, 0, 0), "loc": (0, drop, 0.06)}, "spine": (lean * 0.4, 0, 0), "chest": (lean, 0, 0), "head": (lean * 0.3, 0, 0)}
    legs(pose, -78, 118, -78, 118)
    both(pose, "upperarm", (arms, 0, -6))
    both(pose, "forearm", (-12, 0, 0))
    return pose


stagger = {"hips": {"rot": (-6, 0, 0), "loc": (0, 0.0, 0)}, "chest": (-18, 0, 8), "head": (-20, 0, 10)}
both(stagger, "upperarm", (14, 0, -18))
legs(stagger, 6, 10, -16, 20)
lp.anim(arm, "Death", 60, {0: idle_pose(0, 0), 10: stagger, 26: kneel(16, -6, -0.52), 44: kneel(58, -70, -0.62), 60: kneel(62, -74, -0.64)}, loop=False)

lp.finish(out, preview_path, blend_path)
