"""Sculpted head + neck as one radial-displacement loft.

The skull and neck come from a base table of horizontal superellipse sections
(front and back half-widths differ, so the jaw can be wider than the neck).
Facial anatomy is added as smooth displacement fields in Python: anisotropic
Gaussians and Gaussian ridges along segments (brow, nose bridge, lips), dents
for sockets, temples and the mouth line, and an almond aperture where the
skin sinks behind the eyeball so the lids frame a real eye. Everything stays
one closed loft, so Sculta gets a single watertight surface with no seams.

Hair, lips and brows reuse the same surface: a shell offset outward inside
their zone and inward (hidden) outside it, giving a soft natural hairline.
Head frame: origin at the skull centre, face toward -y, z up, metres.
"""
import math

from anatomy import L, f

# z, front half-width, back half-width, front y, back y
KEYS = [
    (-0.235, 0.060, 0.062, -0.040, 0.066),
    (-0.200, 0.054, 0.056, -0.037, 0.064),
    (-0.160, 0.049, 0.052, -0.031, 0.062),
    (-0.125, 0.046, 0.050, -0.027, 0.064),
    (-0.104, 0.046, 0.050, -0.030, 0.068),
    (-0.097, 0.046, 0.051, -0.048, 0.070),
    (-0.091, 0.052, 0.052, -0.070, 0.072),
    (-0.084, 0.058, 0.053, -0.081, 0.074),
    (-0.072, 0.062, 0.056, -0.085, 0.076),
    (-0.055, 0.064, 0.060, -0.087, 0.078),
    (-0.035, 0.066, 0.066, -0.087, 0.082),
    (-0.012, 0.069, 0.072, -0.087, 0.087),
    (0.010, 0.071, 0.076, -0.086, 0.092),
    (0.030, 0.072, 0.078, -0.085, 0.096),
    (0.052, 0.073, 0.079, -0.083, 0.097),
    (0.076, 0.072, 0.077, -0.078, 0.095),
    (0.100, 0.066, 0.071, -0.066, 0.087),
    (0.120, 0.054, 0.058, -0.049, 0.071),
    (0.136, 0.036, 0.040, -0.028, 0.046),
    (0.146, 0.016, 0.018, -0.011, 0.020),
    (0.150, 0.003, 0.003, -0.002, 0.004),
]
Z0, Z1 = KEYS[0][0], KEYS[-1][0]
EYE = (0.032, -0.0650, 0.025)
EYE_R = 0.0118
EAR = (0.074, 0.012, 0.010)


def _catmull(keys, z):
    zs = [k[0] for k in keys]
    i = max(0, min(len(keys) - 2, next((j for j in range(len(zs) - 1) if zs[j] <= z <= zs[j + 1]), len(zs) - 2)))
    p0, p1, p2, p3 = (keys[max(i - 1, 0)], keys[i], keys[i + 1], keys[min(i + 2, len(keys) - 1)])
    t = (z - p1[0]) / (p2[0] - p1[0])
    out = []
    for c in range(1, len(p1)):
        a, b, cc, d = p0[c], p1[c], p2[c], p3[c]
        v = 0.5 * ((2 * b) + (-a + cc) * t + (2 * a - 5 * b + 4 * cc - d) * t * t + (-a + 3 * b - 3 * cc + d) * t ** 3)
        out.append(v)
    return out


def base_point(z, th, p=2.4):
    """th = 0 faces front (-y), increases toward +x (the left side)."""
    wf, wb, yf, yb = _catmull(KEYS, z)
    cy = (yf + yb) / 2
    s = -math.cos(th)            # -1 front .. +1 back
    c = math.sin(th)             # +x side
    ce = math.copysign(abs(c) ** (2 / p), c)
    se = math.copysign(abs(s) ** (2 / p), s)
    w = (wf + wb) / 2 + (wb - wf) / 2 * s
    rf, rb = cy - yf, yb - cy
    y = se * (rf + rb) / 2 + se * se * (rb - rf) / 2
    return (ce * w, cy + y, z), (0.0, cy, z)


def _g(p, c, s):
    return math.exp(-sum(((a - b) / w) ** 2 for a, b, w in zip(p, c, s)) / 2)


def _seg(p, a, b, w0, w1):
    ab = [y - x for x, y in zip(a, b)]
    ap = [y - x for x, y in zip(a, p)]
    ll = sum(v * v for v in ab) or 1e-12
    t = max(0.0, min(1.0, sum(x * y for x, y in zip(ap, ab)) / ll))
    q = [x + v * t for x, v in zip(a, ab)]
    d2 = sum((x - y) ** 2 for x, y in zip(p, q))
    w = w0 + (w1 - w0) * t
    return t, math.exp(-d2 / (2 * w * w))


def _sig(x):
    return 1.0 / (1.0 + math.exp(-max(-40.0, min(40.0, x))))


def displacement(p):
    x, y, z = p
    ax = abs(x)
    q = (ax, y, z)                # features mirrored across x
    d = 0.0
    # --- skull / jaw / cheeks
    d += 0.0045 * _g(q, (0.050, -0.07, 0.006), (0.014, 0.03, 0.010))      # cheekbones
    d -= 0.0040 * _g(q, (0.050, -0.06, -0.030), (0.014, 0.03, 0.014))     # cheek hollows
    d -= 0.0030 * _g(q, (0.070, -0.03, 0.040), (0.010, 0.03, 0.014))      # temples
    d += 0.0040 * _g(q, (0.058, 0.02, -0.066), (0.010, 0.03, 0.014))      # jaw angle
    d += 0.0050 * _g(q, (0.000, -0.09, -0.083), (0.016, 0.03, 0.009))     # chin
    d -= 0.0025 * _g(q, (0.000, -0.09, -0.069), (0.014, 0.03, 0.0035))    # mentolabial fold
    # --- brow
    t, g = _seg(q, (0.006, -0.085, 0.044), (0.056, -0.075, 0.047), 0.0065, 0.0055)
    d += 0.0048 * g * (1 - 0.4 * t)
    d += 0.0020 * _g(q, (0.000, -0.09, 0.040), (0.008, 0.03, 0.008))      # glabella
    # --- eyes: broad socket, lid crease, almond aperture behind the eyeball
    ex, ez = EYE[0], EYE[2]
    d -= 0.0035 * _g(q, (ex, -0.08, ez + 0.002), (0.016, 0.04, 0.012))
    d -= 0.0012 * _g(q, (ex, -0.08, ez + 0.0085), (0.012, 0.04, 0.0016))  # upper-lid crease
    d += 0.0010 * _g(q, (ex, -0.08, ez - 0.0075), (0.010, 0.04, 0.0025))  # lower lid
    dx = (ax - ex) / 0.0135
    dz = (z - ez + 0.0004 + 0.0008 * (ax - ex) / 0.0135) / (0.0039 * max(0.05, 1 - 0.35 * dx * dx))
    e = dx * dx + dz * dz
    d -= 0.0085 * _sig((1.0 - e) * 10.0) * _g(q, (ex, -0.08, ez), (0.02, 0.05, 0.02))
    # --- nose
    t, g = _seg(q, (0.0, -0.09, 0.034), (0.0, -0.09, -0.004), 0.0072, 0.0105)
    d += (0.0030 + 0.0145 * t ** 1.5) * g * _sig((z + 0.019) / 0.0045)
    d += 0.0068 * _g(q, (0.000, -0.09, -0.010), (0.0095, 0.03, 0.0085)) * _sig((z + 0.020) / 0.0040)
    d += 0.0075 * _g(q, (0.0120, -0.09, -0.0150), (0.0056, 0.03, 0.0058)) * _sig((z + 0.022) / 0.0035)
    d -= 0.0020 * _g(q, (0.0175, -0.09, -0.012), (0.0025, 0.03, 0.004))   # alar groove
    # --- mouth
    d -= 0.0012 * _g(q, (0.0045, -0.09, -0.031), (0.0022, 0.03, 0.006))   # philtrum columns (inverse)
    d += 0.0022 * _g(q, (0.000, -0.09, -0.036), (0.012, 0.03, 0.006))     # upper lip skin
    t, g = _seg(q, (0.0, -0.09, -0.0445), (0.024, -0.09, -0.0485), 0.0030, 0.0018)
    d += 0.0060 * g * (1 - 0.55 * t)                                     # upper vermilion
    t, g = _seg(q, (0.0, -0.09, -0.0555), (0.022, -0.09, -0.0505), 0.0036, 0.0018)
    d += 0.0068 * g * (1 - 0.55 * t)                                     # lower vermilion
    d -= 0.0040 * _g(q, (0.000, -0.09, -0.0502), (0.020, 0.03, 0.0010))   # mouth line
    d -= 0.0025 * _g(q, (0.025, -0.08, -0.0495), (0.003, 0.03, 0.004))    # corners
    d -= 0.0018 * _g(q, (0.027, -0.08, -0.030), (0.004, 0.03, 0.016)) * _sig((ax - 0.018) / 0.003)  # nasolabial
    # --- neck: SCM ridges, larynx, nape hollow
    t, g = _seg(q, (0.058, 0.028, -0.062), (0.012, -0.030, -0.225), 0.008, 0.009)
    d += 0.0040 * g
    d += 0.0050 * _g(q, (0.000, -0.03, -0.150), (0.009, 0.03, 0.012))
    d -= 0.0025 * _g(q, (0.000, 0.07, -0.110), (0.012, 0.03, 0.030))
    return d


def lip_zone(p):
    x, y, z = p
    ax = abs(x)
    upper = _seg((ax, y, z), (0.0, y, -0.0448), (0.023, y, -0.0488), 0.0030, 0.0016)[1]
    lower = _seg((ax, y, z), (0.0, y, -0.0555), (0.021, y, -0.0505), 0.0036, 0.0016)[1]
    front = _sig((-y - 0.04) / 0.004)
    return max(upper, lower) * front


def hair_zone(th, z, soft=0.0065):
    """1 where hair grows: hairline height varies around the head."""
    a = abs(math.degrees(math.atan2(math.sin(th), math.cos(th))))   # 0 front .. 180 back
    pts = [(0, 0.080), (30, 0.072), (55, 0.060), (72, 0.040), (82, 0.004), (95, 0.034),
           (112, 0.000), (140, -0.050), (180, -0.075)]
    for (a0, z0), (a1, z1) in zip(pts, pts[1:]):
        if a0 <= a <= a1:
            zh = z0 + (z1 - z0) * (a - a0) / (a1 - a0)
            break
    else:
        zh = pts[-1][1]
    zone = _sig((z - zh) / soft)
    # keep the ear root clear
    ear = math.exp(-(((a - 90) / 10.0) ** 2) - (((z - EAR[2]) / 0.020) ** 2))
    return zone * (1 - 0.95 * ear)


def z_levels():
    zs, z = [], Z0
    while z < Z1 - 1e-9:
        zs.append(z)
        fine = (-0.105 < z < -0.075) or (-0.060 < z < -0.008) or (0.012 < z < 0.040)
        z += 0.0010 if fine else 0.0022
    zs.append(Z1)
    return zs


def shell(kind="skin", n=160):
    """Return Sculta loft text for skin, hair, lips (head frame)."""
    secs = []
    for z in z_levels():
        pts = []
        for i in range(n):
            th = 2 * math.pi * i / n
            b, c = base_point(z, th)
            r = displacement(b)
            dirx, diry = b[0] - c[0], b[1] - c[1]
            ln = math.hypot(dirx, diry) or 1e-9
            dirx, diry = dirx / ln, diry / ln
            if kind == "hair":
                zone = hair_zone(th, z)
                body = hair_zone(th, z - 0.012, soft=0.010)
                strands = (0.0022 * math.sin(38 * th + 60 * z) + 0.0010 * math.sin(91 * th - 85 * z)
                           + 0.0006 * math.sin(171 * th + 30 * z)) * zone
                top = 0.0075 * _sig((z - 0.05) / 0.025) + 0.004 * _sig((-math.cos(th) - 0.2) / 0.3) * _sig((z - 0.02) / 0.02)
                r += -0.003 + 0.0045 * zone + (0.0080 + top) * body + strands
            elif kind == "lips":
                r += -0.0025 + 0.0031 * lip_zone(b)
            r = max(r, -0.6 * ln)
            pts.append((b[0] + dirx * r, b[1] + diry * r))
        secs.append((z, pts))
    return "loft([" + ", ".join("(%s, %s)" % (f(z), L(p)) for z, p in secs) + "], segs=128)"


def surface(x_side, th, z, lift=0.0):
    b, c = base_point(z, th)
    r = displacement(b) + lift
    dx, dy = b[0] - c[0], b[1] - c[1]
    ln = math.hypot(dx, dy) or 1e-9
    return (b[0] + dx / ln * r, b[1] + dy / ln * r, z)


def theta_for_x(x, z, front=True):
    """Angle whose base point has the given x on the front (or back) half."""
    lo, hi = (0.0, math.pi / 2) if front else (math.pi / 2, math.pi)
    for _ in range(40):
        mid = (lo + hi) / 2
        bx = base_point(z, mid)[0][0]
        if (bx < x) == front:
            lo = mid
        else:
            hi = mid
    return (lo + hi) / 2
