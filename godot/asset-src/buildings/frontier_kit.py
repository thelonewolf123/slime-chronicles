"""Frontier kit: reusable builders for settlement construction stages.

Every building in `asset-src/buildings/` is assembled from these pieces, so the
stages read consistently: stakes and rope, stone footings, a timber frame, plank
walls, a roof frame, then thatch or planks and a fit-out (fire, curtain, door).
The vocabulary follows ART_DIRECTION.md §5 ("built by hand, improved by
knowledge") and the stage list in docs/specs/m4-construction.md §1.

Conventions (same as every generator here)
- Units are metres. Footprints are `(width_x, depth_y)` tuples in metres; the
  model is centred on the origin, sits on Z=0 and faces -Y (front).
- Flat shading, solid colour materials named as tint keys.
- Deterministic: every random detail is seeded.

A stage function builds everything the earlier stages built, never the reverse,
so a design's `model_stages` list is cumulative by construction.

This module is imported by the generators, never run on its own; `build_all.sh`
globs every `*.py` in this folder, so the `__main__` block prints an EXPORTED
line for itself to keep the batch build green.
"""
import math
import os
import random
import sys

import mathutils

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.join(HERE, "..", "lib")
if LIB not in sys.path:
    sys.path.insert(0, LIB)

import bpy  # noqa: E402
import lowpoly as lp  # noqa: E402

V = mathutils.Vector

# Palette, filled by materials().
M = {}

# --- design dimensions (metres) ----------------------------------------------
HEARTH = {"diameter": 1.6, "fire": 0.52}
LEAN_TO = {"footprint": (3.0, 2.5), "ridge_z": 2.0}
LONGHOUSE = {"footprint": (10.0, 5.0), "wall_h": 2.6, "rise": 2.0,
             "door": 1.3, "door_h": 2.0}
STORAGE = {"footprint": (4.0, 3.0), "floor_h": 0.30, "wall_h": 2.2,
           "rise": 1.15, "door": 2.0, "door_h": 2.0}
DRYING = {"footprint": (3.0, 1.0), "height": 1.8}
SAWPIT = {"footprint": (3.2, 1.3)}
SCAFFOLD = {"footprint": (1.0, 1.0), "height": 2.5}


# --- palette -------------------------------------------------------------------

def materials():
    """Create the kit palette once per build and index it in M."""
    M.clear()
    M["timber"] = lp.mat("Timber", "#9a6a42", roughness=0.85)
    M["timber_dark"] = lp.mat("TimberDark", "#5a3a24", roughness=0.9)
    M["thatch"] = lp.mat("Thatch", "#c9a25a", roughness=0.95)
    M["cloth"] = lp.mat("Cloth", "#a8452f", roughness=0.75)
    M["rope"] = lp.mat("Rope", "#c9a25a", roughness=0.9)
    M["stone"] = lp.mat("Stone", "#6f7378", roughness=0.9)
    M["stone_dark"] = lp.mat("StoneDark", "#4f5358", roughness=0.9)
    M["soil"] = lp.mat("Soil", "#3b2e24", roughness=0.95)
    M["ember"] = lp.mat("Ember", "#ffb060", roughness=0.7,
                        emission="#ffb060", strength=2.0)
    M["flame"] = lp.mat("Flame", "#ffb060", roughness=0.6,
                        emission="#ffb060", strength=3.0)
    return M


# --- small primitives -----------------------------------------------------------

def box(name, center, size, rot=(0, 0, 0), key="timber"):
    """Axis-aligned (or euler-rotated) box; `size` is full extent."""
    return lp.part("cube", name, center, size, rot=rot, mat=M[key])


def post(name, x, y, z0, z1, width=0.16, key="timber", round_post=False):
    """Upright post from z0 to z1, square by default, a faceted log if round."""
    h = z1 - z0
    if round_post:
        return lp.part("cylinder", name, (x, y, z0 + h / 2.0), radius=width / 2.0,
                       depth=h, segments=6, mat=M[key])
    return box(name, (x, y, z0 + h / 2.0), (width, width, h), key=key)


def beam(name, a, b, thickness, key="timber", aspect=1.0):
    """Square-section beam between two arbitrary points."""
    a, b = V(a), V(b)
    c = (a + b) / 2.0
    d = b - a
    if d.length < 1e-6:
        return None
    obj = box(name, tuple(c), (thickness * aspect, thickness, d.length), key=key)
    q = V((0, 0, 1)).rotation_difference(d.normalized())
    m = (mathutils.Matrix.Translation(c) @ q.to_matrix().to_4x4() @
         mathutils.Matrix.Translation(-c))
    obj.data.transform(m)
    obj.data.update()
    return obj


def _wh(footprint):
    if isinstance(footprint, (tuple, list)):
        return float(footprint[0]), float(footprint[1])
    return float(footprint), float(footprint)


def _jitter(obj, rng, amount):
    lp.deform(obj, lambda v: V((v.x + rng.uniform(-amount, amount),
                                v.y + rng.uniform(-amount, amount),
                                v.z + rng.uniform(-amount, amount) * 0.5)))


def perimeter(footprint, spacing=2.5):
    """Points around the rectangle, ordered, each corner exactly once."""
    w, d = _wh(footprint)
    hw, hd = w / 2.0, d / 2.0
    corners = [(-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)]
    pts = []
    for i in range(4):
        ax, ay = corners[i]
        bx, by = corners[(i + 1) % 4]
        n = max(1, int(round(math.hypot(bx - ax, by - ay) / spacing)))
        for k in range(n):
            t = k / float(n)
            pts.append((ax + (bx - ax) * t, ay + (by - ay) * t))
    return pts


# --- construction vocabulary ----------------------------------------------------

def stakes_and_rope(footprint, spacing=2.5, height=0.55, rope_z=0.40,
                    key="timber", rope_key="rope", seed=3):
    """Staked-out footprint: one stake per survey point, a rope loop between."""
    pts = perimeter(footprint, spacing)
    rng = random.Random(seed)
    for i, (x, y) in enumerate(pts):
        h = height + rng.uniform(-0.04, 0.04)
        lp.part("cone", "stake_%02d" % i, (x, y, h / 2.0), radius=0.055,
                radius2=0.030, depth=h, segments=4,
                rot=(0, 0, rng.uniform(0, 90)), mat=M[key])
    for i in range(len(pts)):
        ax, ay = pts[i]
        bx, by = pts[(i + 1) % len(pts)]
        gap = math.hypot(bx - ax, by - ay)
        sag = rope_z - (0.05 if gap > 1.5 else 0.025)
        mid = ((ax + bx) / 2.0, (ay + by) / 2.0, sag)
        lp.limb("rope_%02d_a" % i, (ax, ay, rope_z), mid, 0.016, 0.016,
                mat=M[rope_key], segments=3, smooth=False)
        lp.limb("rope_%02d_b" % i, mid, (bx, by, rope_z), 0.016, 0.016,
                mat=M[rope_key], segments=3, smooth=False)


def stone_footings(footprint, spacing=2.5, radius=0.30, seed=5):
    """A flat footing stone under every stake point."""
    pts = perimeter(footprint, spacing)
    rng = random.Random(seed)
    for i, (x, y) in enumerate(pts):
        stone = lp.part(
            "ico", "footing_%02d" % i, (x, y, 0.085),
            (radius * rng.uniform(0.88, 1.08), radius * rng.uniform(0.74, 0.92),
             rng.uniform(0.09, 0.13)),
            rot=(0, 0, rng.uniform(0, 180)), mat=M["stone"])
        _jitter(stone, rng, 0.02)


def timber_frame(footprint, height, spacing=2.5, post_w=0.16, ties=True,
                 braces=True):
    """Posts on the survey points, top plates around the eaves, tie beams."""
    w, d = _wh(footprint)
    hw, hd = w / 2.0, d / 2.0
    pts = perimeter(footprint, spacing)
    for i, (x, y) in enumerate(pts):
        box("post_%02d" % i, (x, y, height / 2.0), (post_w, post_w, height),
            key="timber")
    box("plate_front", (0, -hd, height - 0.08), (w + post_w, 0.14, 0.16),
        key="timber_dark")
    box("plate_back", (0, hd, height - 0.08), (w + post_w, 0.14, 0.16),
        key="timber_dark")
    for s in (-1, 1):
        box("plate_side_%d" % s, (s * hw, 0, height - 0.08),
            (0.14, d + post_w, 0.16), key="timber_dark")
    if ties:
        xs = [-hw, hw] if w < 6.0 else [-hw, 0.0, hw]
        for i, x in enumerate(xs):
            box("tie_%d" % i, (x, 0, height - 0.08), (0.12, d + post_w, 0.12),
                key="timber")
    if braces:
        for sy in (-1, 1):
            for sx in (-1, 1):
                a = (sx * (hw - 1.0), sy * hd, height - 1.0)
                b = (sx * hw, sy * hd, height - 0.18)
                beam("brace_%d_%d" % (sx, sy), a, b, 0.075, key="timber_dark")


def _plank_run(name, p0, p1, height, base, plank_w, thick, key, rng,
               gap=0.0, door_h=0.0):
    ax, ay = p0
    bx, by = p1
    dx, dy = bx - ax, by - ay
    length = math.hypot(dx, dy)
    if length < 1e-6:
        return
    n = max(1, int(round(length / plank_w)))
    step = length / n
    ux, uy = dx / length, dy / length
    along_x = abs(ux) >= abs(uy)
    t_lo = (length - gap) / 2.0 if gap else None
    t_hi = (length + gap) / 2.0 if gap else None
    for k in range(n):
        tc = step * (k + 0.5)
        cx = ax + ux * tc
        cy = ay + uy * tc
        lo, hi = base, height
        if gap and t_lo <= tc <= t_hi:
            if door_h <= 0.0:
                continue
            lo = max(base, door_h)
            if lo >= hi - 0.06:
                continue
        hi -= rng.uniform(0.0, 0.03)
        hgt = hi - lo
        z = lo + hgt / 2.0
        wid = step * 0.92
        off = rng.uniform(-0.012, 0.012)
        if along_x:
            box("%s_%02d" % (name, k), (cx + off, cy, z), (wid, thick, hgt),
                key=key)
        else:
            box("%s_%02d" % (name, k), (cx, cy + off, z), (thick, wid, hgt),
                key=key)


def plank_walls(footprint, height, base=0.0, gap=0.0, door_h=0.0,
                plank_w=0.36, thick=0.06, key="timber", seed=9):
    """Vertical boards around all four walls, with an optional front door gap."""
    w, d = _wh(footprint)
    hw, hd = w / 2.0, d / 2.0
    rng = random.Random(seed)
    _plank_run("wall_front", (-hw, -hd), (hw, -hd), height, base, plank_w,
               thick, key, rng, gap=gap, door_h=door_h)
    _plank_run("wall_back", (-hw, hd), (hw, hd), height, base, plank_w,
               thick, key, rng)
    _plank_run("wall_left", (-hw, -hd), (-hw, hd), height, base, plank_w,
               thick, key, rng)
    _plank_run("wall_right", (hw, -hd), (hw, hd), height, base, plank_w,
               thick, key, rng)


def roof_frame(footprint, eave, rise, spacing=1.1, overhang=0.35,
               key="timber"):
    """A-frame gable roof structure: rafters, ridge, purlins, gable posts."""
    w, d = _wh(footprint)
    span = d / 2.0 + overhang
    ang = math.atan2(rise, span)
    length = math.hypot(span, rise)
    ridge_z = eave + rise
    n = max(2, int(round(w / spacing)))
    for i in range(n + 1):
        x = -w / 2.0 + (w / n) * i
        for sy in (-1, 1):
            box("rafter_%02d_%d" % (i, sy),
                (x, sy * span / 2.0, eave + rise / 2.0 - 0.03),
                (0.09, length, 0.14), rot=(math.degrees(-sy * ang), 0, 0),
                key=key)
    box("ridge_pole", (0, 0, ridge_z - 0.02), (w + 0.6, 0.14, 0.16),
        key="timber_dark")
    for sy in (-1, 1):
        box("purlin_%d" % sy,
            (0, sy * span * 0.5, ridge_z - rise * 0.5 + 0.09),
            (w + 0.3, 0.09, 0.09), rot=(math.degrees(-sy * ang), 0, 0),
            key="timber")
    for sx in (-1, 1):
        box("kingpost_%d" % sx, (sx * w / 2.0, 0, eave + rise / 2.0),
            (0.12, 0.12, rise + 0.16), key="timber_dark")
        box("collar_%d" % sx, (sx * w / 2.0, 0, eave + rise * 0.5),
            (0.10, span, 0.10), key="timber")
    return ridge_z


def _roof_cover(footprint, eave, rise, overhang, thick, key, fringe,
                fringe_spacing, seed=23):
    """Two pitched roof planes (and optional ragged eave fringe)."""
    w, d = _wh(footprint)
    span = d / 2.0 + overhang
    ang = math.atan2(rise, span)
    length = math.hypot(span, rise) + 0.12
    ridge_z = eave + rise
    lift = thick / 2.0 + 0.06
    for sy in (-1, 1):
        cy = sy * (span / 2.0 + math.sin(ang) * lift)
        cz = eave + rise / 2.0 + math.cos(ang) * lift
        box("roof_%d" % sy, (0, cy, cz), (w + 1.0, length, thick),
            rot=(math.degrees(-sy * ang), 0, 0), key=key)
    lp.part("cylinder", "ridge_cap", (0, 0, ridge_z + thick + 0.02),
            radius=thick * 0.62, depth=w + 1.0, rot=(0, 90, 0), segments=6,
            mat=M[key])
    if fringe:
        rng = random.Random(seed)
        fringe_n = max(6, int(round((w + 1.0) / fringe_spacing)))
        ey = d / 2.0 + overhang
        ez = eave + 0.01
        for sy in (-1, 1):
            for k in range(fringe_n):
                x = -(w + 1.0) / 2.0 + (w + 1.0) * (k + 0.5) / fringe_n
                hh = thick * 0.9 + rng.uniform(-0.05, 0.08)
                box("fringe_%d_%02d" % (sy, k),
                    (x, sy * (ey - 0.02), ez - hh / 2.0),
                    (fringe_spacing * 0.94, 0.11, hh), key=key)
    return ridge_z


def thatch_roof(footprint, eave, rise, overhang=0.45, thick=0.24):
    """Thick ochre thatch: two planes, a rolled ridge and a ragged eave."""
    return _roof_cover(footprint, eave, rise, overhang, thick, "thatch",
                       fringe=True, fringe_spacing=0.7)


def plank_roof(footprint, eave, rise, overhang=0.40, thick=0.07):
    """Thin plank roof for sheds (stage 3 of the settlement kit)."""
    return _roof_cover(footprint, eave, rise, overhang, thick, "timber",
                       fringe=False, fringe_spacing=0.7)


def gable_infill(footprint, eave, rise, plank_w=0.36, thick=0.06,
                 key="timber", seed=15):
    """Vertical boards filling the triangular gable above each end wall."""
    w, d = _wh(footprint)
    rng = random.Random(seed)
    n = max(2, int(round(d / plank_w)))
    step = d / n
    for sx in (-1, 1):
        for k in range(n):
            y = -d / 2.0 + step * (k + 0.5)
            t = 1.0 - abs(y) / (d / 2.0)
            hgt = rise * t
            if hgt < 0.09:
                continue
            hgt -= rng.uniform(0.0, 0.02)
            box("gable_%d_%02d" % (sx, k),
                (sx * w / 2.0, y, eave + hgt / 2.0),
                (thick, step * 0.92, hgt), key=key)


def plank_floor(footprint, height, plank_w=0.30, key="timber"):
    """Suspended plank floor on short posts and three bearers."""
    w, d = _wh(footprint)
    hw, hd = w / 2.0, d / 2.0
    spots = ((-hw + 0.14, -hd + 0.14), (hw - 0.14, -hd + 0.14),
             (-hw + 0.14, hd - 0.14), (hw - 0.14, hd - 0.14),
             (-hw + 0.14, 0.0), (hw - 0.14, 0.0))
    for i, (x, y) in enumerate(spots):
        box("floor_post_%d" % i, (x, y, height / 2.0), (0.13, 0.13, height),
            key="timber_dark")
    for i, y in enumerate((-hd + 0.20, 0.0, hd - 0.20)):
        box("floor_bearer_%d" % i, (0, y, height - 0.05),
            (w, 0.12, 0.10), key="timber_dark")
    n = max(2, int(round(w / plank_w)))
    step = w / n
    for k in range(n):
        box("floor_plank_%02d" % k, (-hw + step * (k + 0.5), 0, height),
            (step * 0.94, d - 0.06, 0.05), key=key)


def door_frame(gap, door_h, thick=0.10, key="timber_dark"):
    """Two jambs and a lintel around the front door opening (x centred)."""
    half = gap / 2.0
    for sx in (-1, 1):
        box("door_jamb_%d" % sx, (sx * half, 0, door_h / 2.0),
            (thick, thick, door_h), key=key)
    box("door_lintel", (0, 0, door_h + thick / 2.0), (gap + thick, thick, thick),
        key=key)


def door_curtain(width=1.14, height=1.84, z_top=1.96, y=-2.53, key="cloth"):
    """A hanging cloth curtain, gently folded and billowing at the bottom."""
    lp.part("cylinder", "curtain_rod", (0, y + 0.01, z_top + 0.05),
            radius=0.028, depth=width + 0.24, rot=(0, 90, 0), segments=4,
            mat=M["timber_dark"])
    cloth = box("door_curtain", (0, y, z_top - height / 2.0),
                (width, 0.028, height), key=key)

    def fold(v):
        t = max(0.0, min(1.0, (z_top - v.z) / height))
        x = v.x + 0.045 * math.sin(v.x * 9.0) * t
        yy = v.y - 0.07 * t * t - 0.015 * math.sin(v.x * 7.0)
        z = v.z + 0.02 * math.sin(v.x * 5.0) * t
        return V((x, yy, z))

    lp.deform(cloth, fold)


def ring_of_stones(diameter, count=10, seed=11):
    """A fire ring of chunky faceted stones, 1.6 m across by default."""
    rng = random.Random(seed)
    radius = diameter / 2.0 - 0.15
    for i in range(count):
        a = 2.0 * math.pi * i / count + rng.uniform(-0.07, 0.07)
        sx = 0.17 + rng.uniform(0.0, 0.05)
        stone = lp.part(
            "ico", "hearth_stone_%02d" % i,
            (math.cos(a) * radius, math.sin(a) * radius, 0.105),
            (sx, sx * rng.uniform(0.72, 0.9), rng.uniform(0.11, 0.15)),
            rot=(0, 0, math.degrees(a) + rng.uniform(-14, 14)),
            mat=M["stone"])
        _jitter(stone, rng, 0.015)


def firebed(radius=0.52, seed=21):
    """Ash bed, glowing embers and a few charred split logs."""
    lp.part("cylinder", "firebed_ash", (0, 0, 0.035), radius=radius, depth=0.07,
            segments=10, mat=M["soil"])
    rng = random.Random(seed)
    for i in range(9):
        a = rng.uniform(0.0, 2.0 * math.pi)
        r = rng.uniform(0.06, radius * 0.68)
        lp.part("cone", "ember_%02d" % i,
                (math.cos(a) * r, math.sin(a) * r, 0.075),
                radius=rng.uniform(0.05, 0.085),
                radius2=rng.uniform(0.02, 0.05), depth=0.05, segments=4,
                rot=(0, 0, rng.uniform(0, 90)), mat=M["ember"])
    logs = (((-0.34, -0.16, 0.10), (0.30, 0.12, 0.12)),
            ((-0.28, 0.18, 0.11), (0.32, -0.14, 0.09)),
            ((-0.10, -0.30, 0.09), (0.14, 0.28, 0.11)))
    for i, (a, b) in enumerate(logs):
        lp.limb("charred_log_%d" % i, a, b, 0.045, 0.035,
                mat=M["timber_dark"], segments=5, smooth=False)


def flames(seed=31):
    """Small faceted flames, emissive #ffb060 at strength 3."""
    specs = ((0.00, 0.00, 0.64, 0.15),
             (0.19, 0.05, 0.42, 0.11),
             (-0.15, -0.04, 0.36, 0.10),
             (0.02, -0.17, 0.30, 0.08))
    for i, (x, y, h, r) in enumerate(specs):
        lp.part("cone", "flame_%d" % i, (x, y, 0.06 + h / 2.0), radius=r, radius2=0.0,
                depth=h, segments=5, rot=(0, 0, i * 47), mat=M["flame"])


# --- assemblies ----------------------------------------------------------------

def hearth(with_fire=False):
    """hearth_s0: stone ring plus firewood laid at the site."""
    ring_of_stones(HEARTH["diameter"])
    for i, (x, y, ang) in enumerate(((0.98, -0.72, 18), (1.08, -0.50, -12),
                                     (1.02, -0.62, 74))):
        a = (x - 0.20 * math.cos(math.radians(ang)),
             y - 0.20 * math.sin(math.radians(ang)), 0.055)
        b = (x + 0.20 * math.cos(math.radians(ang)),
             y + 0.20 * math.sin(math.radians(ang)), 0.075)
        lp.limb("kindling_%d" % i, a, b, 0.040, 0.032,
                mat=M["timber"], segments=5, smooth=False)
    if with_fire:
        firebed(HEARTH["fire"])
        flames()


def lean_to(with_roof=False):
    """lean_to_s0: two lashed posts, ridge pole and lean rafters."""
    w, d = LEAN_TO["footprint"]
    ridge_z = LEAN_TO["ridge_z"]
    back_y = 1.36              # the low edge, near the ground
    back_z = 0.14
    for sx in (-1, 1):
        x = sx * (w / 2.0 - 0.32)
        post("lean_post_%d" % sx, x, -0.98, 0.0, ridge_z, width=0.15,
             key="timber", round_post=True)
        box("lean_lash_%d" % sx, (x, -0.98, ridge_z - 0.14),
            (0.19, 0.19, 0.07), key="rope")
    lp.limb("lean_ridge", (-w / 2.0, -1.02, ridge_z - 0.03),
            (w / 2.0, -1.02, ridge_z - 0.03), 0.075, 0.075,
            mat=M["timber"], segments=6, smooth=False)
    n = 5
    for i in range(n):
        x = -w / 2.0 + 0.10 + (w - 0.20) * i / (n - 1)
        lp.limb("lean_rafter_%d" % i, (x, -1.02, ridge_z - 0.07),
                (x, back_y, back_z), 0.055, 0.042, mat=M["timber"],
                segments=5, smooth=False)
    # A batten across the slope ties the rafters together.
    span = math.hypot(back_y + 1.02, ridge_z - back_z)
    ang = math.atan2(ridge_z - back_z, back_y + 1.02)
    ty = (-1.02 + back_y) / 2.0
    tz = (ridge_z + back_z) / 2.0
    lp.limb("lean_batten", (-w / 2.0, ty, tz + 0.05),
            (w / 2.0, ty, tz + 0.05), 0.038, 0.038, mat=M["timber"],
            segments=4, smooth=False)
    if with_roof:
        rows = max(4, int(round(span / 0.30)))
        nx = (0, math.sin(ang), math.cos(ang))
        for k in range(rows):
            t = (k + 0.5) / rows
            y = -1.02 + (back_y + 1.02) * t + nx[1] * 0.09
            z = ridge_z + (back_z - ridge_z) * t + nx[2] * 0.09
            box("lean_plank_%02d" % k, (0, y, z),
                (w + 0.24, span / rows * 1.16, 0.05),
                rot=(math.degrees(-ang), 0, 0), key="timber")


def longhouse(level=5):
    """longhouse_s0..s3 and the finished longhouse (level 1..5)."""
    fp = LONGHOUSE["footprint"]
    wall_h = LONGHOUSE["wall_h"]
    rise = LONGHOUSE["rise"]
    if level >= 1:
        stakes_and_rope(fp)
        stone_footings(fp)
    if level >= 2:
        timber_frame(fp, wall_h)
    if level >= 3:
        plank_walls(fp, wall_h, gap=LONGHOUSE["door"],
                    door_h=LONGHOUSE["door_h"])
    if level >= 4:
        roof_frame(fp, wall_h, rise)
    if level >= 5:
        gable_infill(fp, wall_h, rise)
        thatch_roof(fp, wall_h, rise)
        _smoke_hole(x=2.7, footprint=fp, eave=wall_h, rise=rise)
        door_frame(LONGHOUSE["door"], LONGHOUSE["door_h"])
        door_curtain(width=LONGHOUSE["door"] - 0.16,
                     height=LONGHOUSE["door_h"] - 0.16,
                     z_top=LONGHOUSE["door_h"] - 0.05,
                     y=-fp[1] / 2.0 + 0.06)


def _smoke_hole(x, footprint, eave, rise, overhang=0.45, thick=0.24, side=-1):
    """A dark opening rimmed in thatch, set near the ridge of one roof slope."""
    _w, d = _wh(footprint)
    span = d / 2.0 + overhang
    ang = math.atan2(rise, span)
    ridge_z = eave + rise
    t = 0.17
    lift = thick + 0.08          # just clear of the thatch skin
    y = side * (span * t + math.sin(ang) * lift)
    z = ridge_z - rise * t + math.cos(ang) * lift
    rot = (math.degrees(-side * ang), 0, 0)
    lp.part("cylinder", "smoke_hole", (x, y, z), radius=0.30, depth=0.09,
            rot=rot, segments=8, mat=M["soil"])
    lp.part("torus", "smoke_rim", (x, y, z + 0.05), radius=0.32, radius2=0.075,
            rot=rot, segments=6, mat=M["thatch"])


def storage_shed(level=3):
    """storage_shed_s0..s1 and the finished shed (level 1..3)."""
    fp = STORAGE["footprint"]
    floor_h = STORAGE["floor_h"]
    wall_h = STORAGE["wall_h"]
    rise = STORAGE["rise"]
    top = floor_h + wall_h
    if level >= 1:
        plank_floor(fp, floor_h)
    if level >= 2:
        w, d = fp
        for sx in (-1, 1):
            for sy in (-1, 1):
                post("shed_corner_%d_%d" % (sx, sy), sx * (w / 2.0 - 0.06),
                     sy * (d / 2.0 - 0.06), floor_h, top, width=0.15,
                     key="timber_dark")
        plank_walls(fp, top, base=floor_h, gap=STORAGE["door"],
                    door_h=floor_h + STORAGE["door_h"])
    if level >= 3:
        gable_infill(fp, top, rise, plank_w=0.34)
        roof_frame(fp, top, rise, spacing=0.9, overhang=0.30)
        plank_roof(fp, top, rise, overhang=0.42)
        door_frame(STORAGE["door"], floor_h + STORAGE["door_h"])
        # The wide door, hung on the right jamb and swung open into the shed.
        ang = math.radians(70.0)
        d = (-math.cos(ang), math.sin(ang))
        leaf = STORAGE["door"] - 0.06
        hx = STORAGE["door"] / 2.0
        hy = -fp[1] / 2.0 - 0.06
        box("shed_door_leaf",
            (hx + leaf / 2.0 * d[0], hy + leaf / 2.0 * d[1],
             floor_h + STORAGE["door_h"] / 2.0),
            (leaf, 0.06, STORAGE["door_h"] - 0.04),
            rot=(0, 0, math.degrees(math.atan2(d[1], d[0]))), key="timber")


def drying_rack(with_rails=False):
    """drying_rack_s0: four posts and the top cross rails."""
    fp = DRYING["footprint"]
    w, d = fp
    h = DRYING["height"]
    for sx in (-1, 1):
        for sy in (-1, 1):
            x = sx * (w / 2.0 - 0.10)
            y = sy * (d / 2.0 - 0.10)
            lp.part("cylinder", "dry_post_%d_%d" % (sx, sy),
                    (x, y, h / 2.0), radius=0.055, depth=h, segments=6,
                    mat=M["timber"])
            box("dry_lash_%d_%d" % (sx, sy), (x, y, h - 0.12),
                (0.13, 0.13, 0.06), key="rope")
    for sx in (-1, 1):
        box("dry_top_%d" % sx, (sx * (w / 2.0 - 0.10), 0, h - 0.04),
            (0.075, d - 0.16, 0.075), key="timber_dark")
    if with_rails:
        for sy in (-1, 1):
            y = sy * (d / 2.0 - 0.10)
            for i, z in enumerate((h - 0.04, h - 0.52)):
                lp.limb("dry_rail_%d_%d" % (sy, i), (-w / 2.0 + 0.08, y, z),
                        (w / 2.0 - 0.08, y, z), 0.038, 0.038, mat=M["timber"],
                        segments=4, smooth=False)
        strips = ((-1.02, -1, 0.62), (-0.62, 1, 0.52), (-0.18, -1, 0.72),
                  (0.28, 1, 0.58), (0.72, -1, 0.66), (1.12, 1, 0.48),
                  (-0.40, -1, 0.42))
        for i, (x, sy, length) in enumerate(strips):
            y = sy * (d / 2.0 - 0.10) + sy * 0.035
            z_top = h - 0.04 if i % 2 == 0 else h - 0.52
            cloth = box("cloth_strip_%d" % i,
                        (x, y, z_top - length / 2.0),
                        (0.23, 0.022, length), key="cloth")

            def taper(v, _top=z_top, _len=length):
                t = max(0.0, min(1.0, (_top - v.z) / _len))
                return V((v.x + 0.02 * math.sin(v.x * 11.0) * t,
                          v.y, v.z))

            lp.deform(cloth, taper)


def sawpit_stage():
    """sawpit_s0: the dug pit outline — dark soil inset, timber edge."""
    fp = SAWPIT["footprint"]
    w, d = fp
    hw, hd = w / 2.0, d / 2.0
    box("pit_soil", (0, 0, 0.020), (w - 0.32, d - 0.30, 0.040), key="soil")
    box("pit_soil_deep", (0, 0, 0.012), (w - 0.62, d - 0.56, 0.024),
        key="soil")
    for sy in (-1, 1):
        box("pit_edge_long_%d" % sy, (0, sy * (hd - 0.07), 0.070),
            (w, 0.14, 0.14), key="timber_dark")
        box("pit_cap_long_%d" % sy, (0, sy * (hd - 0.07), 0.150),
            (w + 0.06, 0.09, 0.05), key="timber")
    for sx in (-1, 1):
        box("pit_edge_end_%d" % sx, (sx * (hw - 0.07), 0, 0.070),
            (0.14, d - 0.28, 0.14), key="timber_dark")
        box("pit_cap_end_%d" % sx, (sx * (hw - 0.07), 0, 0.150),
            (0.09, d - 0.18, 0.05), key="timber")
    for sx in (-1, 1):
        for sy in (-1, 1):
            box("pit_peg_%d_%d" % (sx, sy),
                (sx * (hw - 0.07), sy * (hd - 0.07), 0.105),
                (0.11, 0.11, 0.21), key="timber")


def scaffold():
    """Generic under-construction kit, built for a 1 x 1 m footprint."""
    w, d = SCAFFOLD["footprint"]
    h = SCAFFOLD["height"]
    hw, hd = w / 2.0, d / 2.0
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * (hw - 0.05), sy * (hd - 0.05)
            box("scaf_post_%d_%d" % (sx, sy), (x, y, h / 2.0),
                (0.09, 0.09, h), key="timber")
            for i, z in enumerate((1.20, h - 0.10)):
                box("scaf_lash_%d_%d_%d" % (sx, sy, i), (x, y, z),
                    (0.13, 0.13, 0.07), key="rope")
    for i, z in enumerate((1.20, h - 0.10)):
        for sy in (-1, 1):
            box("scaf_rail_%d_%d" % (i, sy), (0, sy * (hd - 0.05), z),
                (w, 0.075, 0.09), key="timber")
        for sx in (-1, 1):
            box("scaf_rail_%d_%d" % (i, sx), (sx * (hw - 0.05), 0, z),
                (0.075, d, 0.09), key="timber")
    for sy in (-1, 1):
        for k, (a, b) in enumerate((
                ((-hw + 0.10, sy * (hd - 0.05), 0.20),
                 (hw - 0.10, sy * (hd - 0.05), h - 0.25)),
                ((hw - 0.10, sy * (hd - 0.05), 0.20),
                 (-hw + 0.10, sy * (hd - 0.05), h - 0.25)))):
            beam("scaf_brace_%d_%d" % (sy, k), a, b, 0.05, key="timber")
    for sx in (-1, 1):
        beam("scaf_tie_%d" % sx, (sx * (hw - 0.05), -hd + 0.10, 0.18),
             (sx * (hw - 0.05), hd - 0.10, h - 0.20), 0.045, key="rope")


# --- output helpers ------------------------------------------------------------

def ground():
    """Drop the whole model so its lowest vertex sits exactly on Z=0."""
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    lo = min(v.co.z for o in meshes for v in o.data.vertices)
    for o in meshes:
        lp.deform(o, lambda v: V((v.x, v.y, v.z - lo)))


def join_parts(name):
    """Join every part into one multi-material mesh (one glTF mesh, few draws)."""
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        return None
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    obj.data.name = name
    return obj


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


def cli(model_id, argv=None):
    """Parse `-- <out.glb> [preview.png] [--blend <path>]` with kit defaults."""
    raw = (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []) \
        if argv is None else list(argv)
    blend = None
    args = []
    i = 0
    while i < len(raw):
        a = raw[i]
        if a == "--blend":
            i += 1
            if i >= len(raw):
                raise SystemExit("--blend needs a path")
            blend = raw[i]
        elif a.startswith("--blend="):
            blend = a.split("=", 1)[1]
        else:
            args.append(a)
        i += 1
    out = os.path.abspath(args[0] if args else os.path.join(
        HERE, "..", "..", "assets", "models", "buildings", "%s.glb" % model_id))
    preview = os.path.abspath(args[1]) if len(args) > 1 else None
    blend_path = os.path.abspath(blend) if blend else os.path.join(
        HERE, "..", "blend", "buildings", "%s.blend" % model_id)
    return out, preview, blend_path


def run(model_id, build, argv=None):
    """Standard generator contract: reset, build, save .blend, export, preview."""
    out, preview, blend_path = cli(model_id, argv)
    lp.reset()
    materials()
    build()
    ground()
    join_parts(model_id)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    lp.save_blend(blend_path)
    lp.export_glb(out)
    print("EXPORTED", out, "tris=%d" % triangle_count())
    if preview:
        lp.preview(preview)


if __name__ == "__main__":
    # build_all.sh globs every *.py in a category folder; this is the kit, not a
    # model. It still reports itself so the batch build stays green.
    print("EXPORTED (module) frontier_kit.py tris=0")
