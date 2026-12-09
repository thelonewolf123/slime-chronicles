#!/usr/bin/env python3
"""Sculta anatomy builder for Marrowborn citizens.

Python computes the anatomy (cross-sections, joint chains, and vein paths
projected onto the skin surface) and emits one Sculta-Pipe script per
citizen. Sculta does all of the modelling: lofts, sweeps, booleans, voxel
fusing, subdivision smoothing and QEM decimation. The result is a multi-part
GLB (skin, eyes, nails, hair, clothes) that the Blender generator in
`citizens/citizen_<id>.py` rigs, weights and animates.

    python3 asset-src/citizens/sculta/anatomy.py human [--preview]

Run from godot/. Output: asset-src/sculta-out/<id>.glb (+ <id>.sculta, <id>.png).
Coordinates match the Blender rigs: Z up, metres, front is -Y, feet on Z=0.
The left side (x > 0) is built and mirrored.
"""
import hashlib
import json
import math
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.normpath(os.path.join(HERE, "..", "..", "sculta-out"))
sys.path.insert(0, HERE)


# --------------------------------------------------------------------------
# small vector helpers
def lerp(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def mul(a, k):
    return tuple(x * k for x in a)


def norm(a):
    n = math.sqrt(sum(x * x for x in a)) or 1.0
    return tuple(x / n for x in a)


def f(v):
    return ("%.5f" % v).rstrip("0").rstrip(".") if abs(v) > 1e-9 else "0"


def P(p):
    return "(" + ", ".join(f(x) for x in p) + ")"


def L(points):
    return "[" + ", ".join(P(p) for p in points) + "]"


# --------------------------------------------------------------------------
# cross-sections
def oval_point(sec, t):
    """Point on an asymmetric oval at angle t (0 = +x lateral, pi/2 = +y back).

    sec = (cx, cy, rin, rout, rf, rb[, ripple, freq, phase, p])
    rin/rout: half-widths toward -x / +x; rf/rb: half-depths toward -y / +y.
    """
    cx, cy, rin, rout, rf, rb = sec[:6]
    ripple = sec[6] if len(sec) > 6 else 0.0
    freq = sec[7] if len(sec) > 7 else 0
    phase = sec[8] if len(sec) > 8 else 0.0
    p = sec[9] if len(sec) > 9 else 2.0
    c, s = math.cos(t), math.sin(t)
    ce = math.copysign(abs(c) ** (2.0 / p), c)
    se = math.copysign(abs(s) ** (2.0 / p), s)
    x = ce * (rin + rout) / 2 + ce * ce * (rout - rin) / 2
    y = se * (rf + rb) / 2 + se * se * (rb - rf) / 2
    k = 1.0 + ripple * math.sin(freq * t + phase)
    return (cx + x * k, cy + y * k)


def oval(sec, n=32):
    return [oval_point(sec, 2 * math.pi * i / n) for i in range(n)]


def loft_expr(sections, n=32):
    """sections: list of (z, sec). Sorted by z for Sculta's loft."""
    secs = sorted(sections, key=lambda s: s[0])
    return "loft([" + ", ".join("(%s, %s)" % (f(z), L(oval(sec, n))) for z, sec in secs) + "], segs=%d)" % min(128, max(32, n))


def limb_sections(a, b, rows):
    """rows: (u, rin, rout, rf, rb[, extras]) along joint a->b (u may leave 0..1)."""
    out = []
    for row in rows:
        u = row[0]
        c = lerp(a, b, u)
        out.append((c[2], (c[0], c[1]) + tuple(row[1:])))
    return out


def surface_on(sections, z, t, inset=0.0):
    """Point on a loft surface at height z and angle t (linear between sections)."""
    secs = sorted(sections, key=lambda s: s[0])
    for (z0, s0), (z1, s1) in zip(secs, secs[1:]):
        if z0 <= z <= z1:
            k = (z - z0) / (z1 - z0)
            p0, p1 = oval_point(s0, t), oval_point(s1, t)
            c0, c1 = s0[:2], s1[:2]
            p = lerp(p0, p1, k)
            c = lerp(c0, c1, k)
            d = norm(sub(p, c))
            return (p[0] - d[0] * inset, p[1] - d[1] * inset, z)
    raise ValueError("z %.3f outside loft" % z)


# --------------------------------------------------------------------------
# Sculta expression builders
def ell(c, r, rot=None, segs=24):
    e = "sphere(1, segs=%d) | scale(%s, %s, %s)" % (segs, f(r[0]), f(r[1]), f(r[2]))
    if rot:
        e += " | rot(%s, %s, %s)" % tuple(f(a) for a in rot)
    return "(" + e + " | move(%s, %s, %s))" % tuple(f(x) for x in c)


def ball(c, r, segs=20):
    return "sphere(%s, segs=%d, at=%s)" % (f(r), segs, P(c))


def circle(r, n=14):
    return L([(r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n)) for i in range(n)])


def taper(a, b, ra, rb, n=14):
    """Tapered round segment a->b with a ball on each end (a capsule cone)."""
    return union(["sweep(%s, [%s, %s], scale_end=%s)" % (circle(ra, n), P(a), P(b), f(rb / ra)),
                  ball(a, ra, 16), ball(b, rb, 16)])


def chain(points, radii, bulge=1.0, n=14):
    """Joint chain (fingers, toes): tapered segments, knuckle balls slightly proud."""
    parts = []
    for i in range(len(points) - 1):
        parts.append("sweep(%s, [%s, %s], scale_end=%s)" % (
            circle(radii[i], n), P(points[i]), P(points[i + 1]), f(radii[i + 1] / radii[i])))
    for i, (p, r) in enumerate(zip(points, radii)):
        parts.append(ball(p, r * (bulge if 0 < i < len(points) - 1 else 1.0), 16))
    return union(parts)


def vein(points, r0, r1=None, n=10):
    r1 = r1 if r1 is not None else r0 * 0.7
    if len(points) < 2:
        return None
    return union(["sweep(%s, %s, scale_end=%s)" % (circle(r0, n), L(points), f(r1 / r0)),
                  ball(points[0], r0, 10), ball(points[-1], r1, 10)])


def union(items):
    """Boolean union as a chained add(): this Sculta build does not take lists as meshes."""
    items = [i for i in items if i]
    if len(items) == 1:
        return items[0]
    return "(" + items[0] + "".join(" | add(%s)" % i for i in items[1:]) + ")"


def bezier_pts(ctrl, n=16):
    """Cubic/any-order Bezier sampled in Python (keeps paths exact for projection)."""
    out = []
    for i in range(n + 1):
        t = i / n
        pts = list(ctrl)
        while len(pts) > 1:
            pts = [lerp(pts[j], pts[j + 1], t) for j in range(len(pts) - 1)]
        out.append(pts[0])
    return out


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def mat(name, hexv, roughness=0.6, **kw):
    r, g, b = rgb(hexv)
    extra = "".join(", %s=%s" % (k, f(v) if isinstance(v, float) else v) for k, v in kw.items())
    return 'mat("%s", color=(%s, %s, %s), roughness=%s%s)' % (name, f(r), f(g), f(b), f(roughness), extra)


# --------------------------------------------------------------------------
class Script:
    def __init__(self):
        self.lines = []
        self.regions = []      # (name, target_tris)
        self.post = []         # lines run after decimation (unions, renames)

    def let(self, name, expr):
        self.lines.append("%s = %s" % (name, expr))

    def text(self, decim=None):
        out = list(self.lines)
        if decim is not None:
            for name, ratio in decim.items():
                out.append("%s = %s | decimate(ratio=%s) | smooth(angle=80)" % (name, name, f(min(1.0, ratio))))
            out += self.post
        return "\n".join(out) + "\n"


def run_sculta(script_text, path_base, render=False, out=True):
    src = path_base + ".sculta"
    with open(src, "w") as fh:
        fh.write(script_text)
    cmd = ["sculta", "eval", "--no-strict", "--json", "--scene"]
    if out:
        cmd += ["--out", path_base + ".glb"]
    if render:
        cmd += ["--render", path_base + ".png", "--size", "900"]
    cmd.append(src)
    proc = subprocess.run(cmd, capture_output=True, text=True)
    line = proc.stdout.strip().splitlines()[-1] if proc.stdout.strip() else ""
    try:
        data = json.loads(line)
    except ValueError:
        sys.stderr.write(proc.stdout + proc.stderr)
        raise SystemExit("sculta failed (%d)" % proc.returncode)
    if not data.get("ok") and (data.get("error") or not data.get("parts")):
        sys.stderr.write(json.dumps(data, indent=1)[:4000] + "\n")
        raise SystemExit("sculta reported an error")
    # --no-strict tolerates voxel-scale self-intersections (nostrils, finger
    # webs); we still insist every part is closed and manifold.
    bad = [k for k, v in data["parts"].items()
           if not v["watertight"] or v["non_manifold_edges"] or v["boundary_edges"]]
    if bad:
        raise NotClosed("not watertight/manifold: %s" % ", ".join(bad))
    return data


class NotClosed(Exception):
    pass


def build(species, preview=False, only=None):
    mod = __import__("species_" + species)
    sc = mod.script(only)
    os.makedirs(OUT_DIR, exist_ok=True)
    base = os.path.join(OUT_DIR, "citizen_" + species + ("" if only is None else "_" + "_".join(only)))
    raw = sc.text()
    digest = hashlib.sha1(raw.encode()).hexdigest()
    cache_path = base + ".faces.json"
    faces = None
    if os.path.exists(cache_path):
        with open(cache_path) as fh:
            cached = json.load(fh)
        if cached.get("sha") == digest:
            faces = cached["faces"]
    if faces is None:
        print("pass 1: measuring regions ...", flush=True)
        data = run_sculta(raw, base + "_pass1", out=False)
        faces = {k: v["tris"] for k, v in data["parts"].items()}
        with open(cache_path, "w") as fh:
            json.dump({"sha": digest, "faces": faces}, fh, indent=1)
        os.remove(base + "_pass1.sculta")
    decim = {}
    for name, target in sc.regions:
        if name in faces and faces[name] > target:
            decim[name] = target / faces[name]
    print("pass 2: decimating + exporting ...", flush=True)
    # Exact booleans between decimated regions occasionally leave an open seam;
    # nudging the skin ratios changes the seam topology, so retry a few times.
    for attempt in range(6):
        jitter = {k: v * (1.0 + 0.013 * attempt * (1 if i % 2 else -1)) if k.startswith("skin_") else v
                  for i, (k, v) in enumerate(sorted(decim.items()))}
        try:
            data = run_sculta(sc.text(jitter), base, render=preview)
            break
        except NotClosed as err:
            print("  retry %d (%s)" % (attempt + 1, err), flush=True)
    else:
        raise SystemExit("could not get a closed skin")
    total = 0
    for name, p in sorted(data["parts"].items()):
        total += p["tris"]
        print("  %-14s tris=%-7d WT=%s" % (name, p["tris"], p["watertight"]))
    print("EXPORTED %s.glb tris=%d" % (base, total))
    return base + ".glb"


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    only = None
    for a in sys.argv[1:]:
        if a.startswith("--only="):
            only = a.split("=", 1)[1].split(",")
    build(args[0] if args else "human", preview="--preview" in sys.argv, only=only)
