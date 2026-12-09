"""Parametric realistic body for Marrowborn citizens, emitted as Sculta-Pipe.

Every measurement is human-canonical (a 1.75 m adult) and is mapped onto a
species through its rig joints (`spec`), so the mesh always lines up with the
skeleton the Blender generator builds. Regions:

  skin_core   torso + thighs (mostly under clothes), coarse voxel
  skin_head   neck, skull, face, ears, eyelids, lips, nostrils, fine voxel
  skin_arms   shoulders to fingertips, nails seated separately, veins
  skin_legs   knees to toes, Achilles, malleoli, toes, veins

Each region is fused in two Sculta passes: big forms are voxel-remeshed
coarse and Catmull-Clark subdivided (smooth anatomical transitions), then the
fine detail (fingers, toes, veins, lids, lips) is added and the region is
remeshed fine. Regions are decimated to budget and boolean-unioned into one
watertight `Skin`.
"""
import math

from anatomy import (L, P, add, ball, chain, ell, f, lerp, limb_sections, loft_expr, mat, mul,
                     norm, oval, sub, taper, union, vein)


# ---------------------------------------------------------------------------
# a tiny ray-caster over the same shapes, to seat veins on the real surface
class Surf:
    def __init__(self):
        self.lofts = []   # list of sorted (z, polygon[(x,y)])
        self.ells = []    # (c, r)

    def add_loft(self, sections, n=48):
        self.lofts.append(sorted(((z, oval(sec, n)) for z, sec in sections), key=lambda s: s[0]))

    def add_ell(self, c, r):
        self.ells.append((c, r))

    @staticmethod
    def _in_poly(x, y, poly):
        inside = False
        j = len(poly) - 1
        for i in range(len(poly)):
            xi, yi = poly[i]
            xj, yj = poly[j]
            if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi + 1e-12) + xi:
                inside = not inside
            j = i
        return inside

    def inside(self, p):
        x, y, z = p
        for c, r in self.ells:
            if ((x - c[0]) / r[0]) ** 2 + ((y - c[1]) / r[1]) ** 2 + ((z - c[2]) / r[2]) ** 2 <= 1.0:
                return True
        for secs in self.lofts:
            if not secs[0][0] <= z <= secs[-1][0]:
                continue
            for (z0, p0), (z1, p1) in zip(secs, secs[1:]):
                if z0 <= z <= z1:
                    k = (z - z0) / (z1 - z0 + 1e-12)
                    poly = [lerp(a, b, k) for a, b in zip(p0, p1)]
                    if self._in_poly(x, y, poly):
                        return True
                    break
        return False

    def cast(self, origin, direction, reach=0.2, step=0.0004):
        """March from origin + dir*reach back toward origin; first inside hit."""
        d = norm(direction)
        n = int(reach / step)
        for i in range(n + 1):
            p = add(origin, mul(d, reach - i * step))
            if self.inside(p):
                return p, d
        return origin, d

    def seat(self, origin, direction, inset):
        p, d = self.cast(origin, direction)
        return sub(p, mul(d, inset))


def xform(p, k, at):
    """Local (canonical) point -> world: per-axis scale then translate."""
    return (p[0] * k[0] + at[0], p[1] * k[1] + at[1], p[2] * k[2] + at[2])


def place(expr, k, at):
    return "(%s | scale(%s, %s, %s) | move(%s, %s, %s))" % (
        expr, f(k[0]), f(k[1]), f(k[2]), f(at[0]), f(at[1]), f(at[2]))


# ---------------------------------------------------------------------------
# canonical (human) tables
TORSO = [  # z, cy, half-width, front, back   (human z range 0.86..1.46)
    (0.86, 0.005, 0.125, 0.085, 0.090),
    (0.92, 0.010, 0.150, 0.090, 0.110),
    (0.98, 0.008, 0.145, 0.088, 0.100),
    (1.05, 0.005, 0.128, 0.085, 0.088),
    (1.12, 0.000, 0.130, 0.092, 0.085),
    (1.20, -0.005, 0.145, 0.100, 0.088),
    (1.28, -0.008, 0.155, 0.104, 0.092),
    (1.34, -0.005, 0.162, 0.098, 0.092),
    (1.39, 0.000, 0.160, 0.080, 0.085),
    (1.42, 0.005, 0.120, 0.062, 0.070),
    (1.445, 0.010, 0.075, 0.052, 0.058),
    (1.47, 0.012, 0.052, 0.046, 0.050),
]
UPPER_ARM = [  # u along shoulder->elbow: medial, lateral, front, back
    (-0.03, 0.044, 0.050, 0.049, 0.049),
    (0.0, 0.045, 0.052, 0.050, 0.050),
    (0.15, 0.044, 0.050, 0.047, 0.047),
    (0.35, 0.040, 0.044, 0.044, 0.046),
    (0.60, 0.037, 0.040, 0.042, 0.042),
    (0.85, 0.035, 0.037, 0.036, 0.036),
]
FOREARM = [  # u along elbow->wrist
    (0.0, 0.034, 0.036, 0.035, 0.038),
    (0.14, 0.035, 0.039, 0.040, 0.036),
    (0.32, 0.033, 0.037, 0.039, 0.033),
    (0.55, 0.026, 0.028, 0.033, 0.027),
    (0.80, 0.019, 0.021, 0.028, 0.023),
    (0.97, 0.016, 0.018, 0.026, 0.022),
    (1.06, 0.015, 0.017, 0.025, 0.022),
]
THIGH = [  # u along hip->knee
    (-0.15, 0.058, 0.066, 0.062, 0.075),
    (0.0, 0.066, 0.078, 0.074, 0.085),
    (0.30, 0.062, 0.072, 0.072, 0.072),
    (0.60, 0.055, 0.060, 0.062, 0.058),
    (0.85, 0.048, 0.050, 0.052, 0.050),
    (1.08, 0.044, 0.046, 0.048, 0.047),
]
SHIN = [  # u along knee->ankle
    (-0.08, 0.046, 0.048, 0.050, 0.049),
    (0.0, 0.045, 0.047, 0.050, 0.048),
    (0.12, 0.043, 0.045, 0.045, 0.052),
    (0.30, 0.041, 0.043, 0.040, 0.056),
    (0.50, 0.035, 0.037, 0.036, 0.047),
    (0.70, 0.028, 0.029, 0.032, 0.035),
    (0.88, 0.024, 0.025, 0.029, 0.030),
    (1.00, 0.026, 0.028, 0.033, 0.034),
    (1.10, 0.027, 0.029, 0.034, 0.034),
    (1.22, 0.018, 0.020, 0.022, 0.022),
]

# hand frame: wrist at origin, hangs along -z, dorsal +x, front (thumb) -y
PALM = [
    (0.014, (0.004, 0.003, 0.016, 0.018, 0.024, 0.022)),
    (0.0, (0.004, 0.0, 0.015, 0.016, 0.027, 0.024)),
    (-0.030, (0.0, -0.005, 0.015, 0.014, 0.040, 0.034)),
    (-0.060, (-0.002, -0.006, 0.013, 0.0125, 0.045, 0.036)),
    (-0.084, (-0.004, -0.006, 0.0105, 0.0105, 0.043, 0.034)),
    (-0.096, (-0.006, -0.006, 0.008, 0.008, 0.036, 0.028)),
]
FINGERS = [  # name, mcp(y, z), length, radii scale, splay deg
    ("index", -0.039, -0.089, 0.072, 1.00, -4.0),
    ("middle", -0.017, -0.091, 0.080, 1.04, 0.0),
    ("ring", 0.004, -0.089, 0.075, 0.98, 3.5),
    ("pinky", 0.023, -0.082, 0.058, 0.86, 8.0),
]
FINGER_R = (0.0088, 0.0082, 0.0070, 0.0060)
CURL = (8.0, 22.0, 14.0)   # cumulative MCP, PIP, DIP flexion toward the palm

# foot frame: ankle joint at origin, ground at z = -0.12, toes toward -y, medial -x
FOOT_ELLS = [
    ((0.0, 0.035, -0.080), (0.030, 0.038, 0.040)),     # heel
    ((0.0, -0.005, -0.048), (0.032, 0.045, 0.040)),    # talus / instep
    ((0.003, -0.050, -0.078), (0.040, 0.060, 0.030)),  # midfoot
    ((0.026, -0.040, -0.104), (0.018, 0.070, 0.016)),  # lateral border
    ((0.006, -0.103, -0.099), (0.048, 0.028, 0.021)),  # ball
    ((-0.022, -0.110, -0.100), (0.017, 0.017, 0.017)),  # big-toe joint
]
FOOT = [  # s (toward toes, world y = -s), cx, medial w, lateral w, top h, arch lift
    (-0.068, 0.000, 0.010, 0.010, -0.092, 0.000),
    (-0.060, 0.000, 0.020, 0.020, -0.070, 0.000),
    (-0.045, 0.000, 0.027, 0.026, -0.052, 0.000),
    (-0.022, 0.000, 0.029, 0.029, -0.040, 0.000),
    (0.000, 0.001, 0.030, 0.031, -0.044, 0.002),
    (0.030, 0.002, 0.033, 0.034, -0.064, 0.013),
    (0.060, 0.004, 0.037, 0.038, -0.080, 0.011),
    (0.090, 0.005, 0.042, 0.041, -0.091, 0.004),
    (0.110, 0.006, 0.046, 0.044, -0.097, 0.000),
    (0.124, 0.006, 0.042, 0.039, -0.101, 0.000),
    (0.132, 0.006, 0.030, 0.028, -0.106, 0.000),
]
GROUND = -0.12


def foot_section(row, n=48, p=2.6):
    s, cx, wm, wl, ht, arch = row
    hb = GROUND + 0.0005
    hc = (ht + hb) / 2 - 0.006
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        c, sn = math.cos(t), math.sin(t)
        ce = math.copysign(abs(c) ** (2 / p), c)
        se = math.copysign(abs(sn) ** (2 / p), sn)
        x = cx + ce * (wl if c > 0 else wm)
        if sn >= 0:
            h = hc + se * (ht - hc)
        else:
            lift = arch * max(0.0, -ce) ** 1.5
            h = hc + se * (hc - hb - lift)
        pts.append((x, h))
    return s, pts


def foot_top(x, s):
    rows = sorted(FOOT)
    for r0, r1 in zip(rows, rows[1:]):
        if r0[0] <= s <= r1[0]:
            k = (s - r0[0]) / (r1[0] - r0[0])
            s_, cx, wm, wl, ht, arch = [a + (b - a) * k for a, b in zip(r0, r1)]
            w = wl if x > cx else wm
            ce = max(-0.999, min(0.999, (x - cx) / w))
            c = abs(ce) ** (2.6 / 2)
            se = math.sqrt(max(0.0, 1 - c * c)) ** (2 / 2.6)
            hc = (ht + GROUND) / 2 - 0.006
            return hc + se * (ht - hc)
    return GROUND


def _long_toes(toes, k=1.32, rk=1.1):
    out = []
    for (b, m, t), radii in toes:
        m2 = add(b, mul(sub(m, b), k))
        t2 = add(b, mul(sub(t, b), k))
        t2 = (t2[0], t2[1], max(t2[2], GROUND + radii[2] * rk * 0.92))
        out.append(((b, (m2[0], m2[1], max(m2[2], GROUND + radii[1] * rk + 0.002)), t2),
                    tuple(r * rk for r in radii)))
    return out


def foot_loft():
    secs = [foot_section(r) for r in FOOT]
    body = "loft([" + ", ".join("(%s, %s)" % (f(s_), L(p)) for s_, p in secs) + "], segs=64)"
    heel = ell((0.0, 0.036, -0.094), (0.026, 0.030, 0.026))
    return "(%s | rot(90, 0, 0) | add(%s))" % (body, heel)


TOES = [  # points (base, mid, tip), radii
    (((-0.026, -0.115, -0.100), (-0.027, -0.142, -0.099), (-0.028, -0.160, -0.1075)), (0.0125, 0.0118, 0.0110)),
    (((-0.004, -0.115, -0.104), (-0.003, -0.137, -0.100), (-0.002, -0.152, -0.1125)), (0.0075, 0.0068, 0.0062)),
    (((0.014, -0.110, -0.105), (0.015, -0.129, -0.102), (0.016, -0.143, -0.1130)), (0.0068, 0.0062, 0.0057)),
    (((0.030, -0.102, -0.106), (0.031, -0.119, -0.104), (0.032, -0.131, -0.1135)), (0.0062, 0.0057, 0.0053)),
    (((0.045, -0.092, -0.107), (0.046, -0.106, -0.106), (0.047, -0.117, -0.1140)), (0.0058, 0.0053, 0.0050)),
]

# head frame: origin at the skull centre (human world (0, -0.02, 1.60)), face -y
HEAD = [  # z, half-width, front y, back y
    (-0.100, 0.012, -0.070, -0.055),
    (-0.093, 0.032, -0.080, -0.030),
    (-0.082, 0.048, -0.084, 0.000),
    (-0.068, 0.058, -0.086, 0.030),
    (-0.050, 0.064, -0.088, 0.055),
    (-0.030, 0.068, -0.088, 0.072),
    (-0.010, 0.072, -0.088, 0.082),
    (0.010, 0.075, -0.086, 0.090),
    (0.030, 0.077, -0.085, 0.095),
    (0.050, 0.078, -0.084, 0.097),
    (0.075, 0.077, -0.080, 0.096),
    (0.100, 0.070, -0.068, 0.088),
    (0.122, 0.056, -0.050, 0.070),
    (0.140, 0.034, -0.026, 0.042),
    (0.150, 0.010, -0.006, 0.012),
]
NECK = [  # z, cy, half-width, front, back (head frame)
    (-0.225, 0.010, 0.058, 0.050, 0.055),
    (-0.170, 0.012, 0.050, 0.046, 0.050),
    (-0.120, 0.018, 0.047, 0.043, 0.048),
    (-0.070, 0.030, 0.046, 0.040, 0.050),
    (-0.030, 0.045, 0.045, 0.040, 0.050),
]
EYE = (0.032, -0.066, 0.025)
EYE_R = 0.0118


def head_section(row, grow=0.0, ripple=0.0, freq=0, phase=0.0):
    z, w, yf, yb = row
    cy = (yf + yb) / 2
    return (z, (0.0, cy, w + grow, w + grow, cy - yf + grow, yb - cy + grow, ripple, freq, phase, 2.4))


# ---------------------------------------------------------------------------
class Body:
    """spec keys: S/E/W shoulder elbow wrist, H/K/A hip knee ankle (left side),
    torso_z (z0, z1), torso_k (width, depth), limb_k, leg_k, hand_k, foot_k,
    head_at, head_k (x, y, z)."""

    def __init__(self, spec, sc):
        self.s = spec
        self.sc = sc

    # -- mapping helpers -----------------------------------------------------
    def torso_sections(self, grow=0.0, ripple=0.0, freq=0):
        z0, z1 = self.s["torso_z"]
        wk, dk = self.s["torso_k"]
        out = []
        for z, cy, w, rf, rb in TORSO:
            zz = z0 + (z - 0.86) / (1.47 - 0.86) * (z1 - z0)
            out.append((zz, (0.0, cy * dk, w * wk + grow, w * wk + grow, rf * dk + grow, rb * dk + grow,
                             ripple, freq)))
        return out

    def rows(self, table, k, grow=0.0, ripple=0.0, freq=0, phase=0.0):
        return [(u, a * k + grow, b * k + grow, c * k + grow, d * k + grow, ripple, freq, phase)
                for u, a, b, c, d in table]

    def arm_sections(self):
        s = self.s
        k = s["limb_k"]
        return (limb_sections(s["S"], s["E"], self.rows(UPPER_ARM, k)) +
                limb_sections(s["E"], s["W"], self.rows(FOREARM, k)))

    def thigh_sections(self, grow=0.0, ripple=0.0, freq=0):
        return limb_sections(self.s["H"], self.s["K"], self.rows(THIGH, self.s["leg_k"], grow, ripple, freq))

    def shin_sections(self, grow=0.0, ripple=0.0, freq=0, upto=None):
        rows = self.rows(SHIN, self.s["leg_k"], grow, ripple, freq)
        if upto is not None:
            rows = [r for r in rows if r[0] <= upto]
        return limb_sections(self.s["K"], self.s["A"], rows)

    # -- regions ---------------------------------------------------------------
    def core(self):
        s = self.s
        torso = loft_expr(self.torso_sections(grow=-0.010), 40)   # hidden: keep clear of the tunic
        thigh = loft_expr(self.thigh_sections(grow=-0.006), 32)
        legs = "(%s | mirror(x))" % thigh      # knees stay hidden under the trousers
        self.sc.let("skin_core", "%s | remesh(voxel_size=0.004) | subsurf(levels=1)" % union([torso, legs]))

    def arms(self):
        s, sc = self.s, self.sc
        S, E, W = s["S"], s["E"], s["W"]
        k = s["limb_k"]
        surf = Surf()
        secs = self.arm_sections()
        surf.add_loft(secs)
        muscles = [
            (add(S, (0.010 * k, -0.002, -0.042 * k)), mul((0.040, 0.050, 0.070), k)),       # deltoid
            (add(S, (-0.004 * k, 0.0, -0.002)), mul((0.046, 0.047, 0.040), k)),             # shoulder cap
            (add(lerp(S, E, 0.45), (-0.002, -0.024 * k, 0)), mul((0.030, 0.026, 0.070), k)),  # biceps
            (add(lerp(S, E, 0.40), (0.004, 0.022 * k, 0)), mul((0.032, 0.030, 0.085), k)),   # triceps
            (add(E, (0.0, 0.030 * k, 0.0)), mul((0.014, 0.014, 0.016), k)),                   # olecranon
            (add(lerp(E, W, 0.28), (0.006, -0.012 * k, 0)), mul((0.032, 0.032, 0.070), k)),  # brachioradialis
            (add(lerp(E, W, 0.30), (0.004, 0.010 * k, 0)), mul((0.030, 0.028, 0.070), k)),   # extensors
            (add(W, (0.004, 0.016 * k, 0.012)), mul((0.005, 0.005, 0.006), k)),              # ulnar head
        ]
        for c, r in muscles:
            surf.add_ell(c, r)
        hk = s["hand_k"]
        kk = (hk, hk, hk)
        hand_forms = [loft_expr(PALM, 32),
                      ell((-0.010, -0.030, -0.035), (0.013, 0.017, 0.028)),   # thenar
                      ell((-0.008, 0.020, -0.050), (0.009, 0.011, 0.030))]    # hypothenar
        hsurf = Surf()
        hsurf.add_loft(PALM)
        forms = [loft_expr(secs, 40)] + [ell(c, r) for c, r in muscles] + \
                [place(union(hand_forms), kk, W)]

        # fingers, thumb, knuckles, nails (hand frame)
        fine, nails = [], []
        for name, y, z, length, rk, splay in FINGERS:
            radii = [r * rk for r in FINGER_R]
            ls = (0.46 * length, 0.30 * length, 0.24 * length - radii[3])
            p = (-0.004, y, z)
            pts = [p]
            ang = 0.0
            dirs = []
            for seg, curl in zip(ls, CURL):
                ang += curl
                th = math.radians(ang)
                d = norm((-math.sin(th), math.sin(math.radians(splay)), -math.cos(th)))
                dirs.append((d, th))
                p = add(p, mul(d, seg))
                pts.append(p)
            fine.append(chain(pts, radii, bulge=1.07))
            fine.append(ball(add(pts[0], (0.0055, 0, 0.002)), 0.0058 * rk))      # dorsal knuckle
            d3, th3 = dirs[-1]
            nrm = (math.cos(th3), 0.0, -math.sin(th3))
            nails.append(self._nail(pts[2], pts[3], radii[2], radii[3], nrm))
        tpts = [(-0.006, -0.022, -0.012), (-0.010, -0.048, -0.045), (-0.012, -0.062, -0.070),
                (-0.013, -0.069, -0.0855)]
        trad = (0.0125, 0.0105, 0.0095, 0.0085)
        fine.append(chain(tpts, trad, bulge=1.06))
        td = norm(sub(tpts[3], tpts[2]))
        n0 = norm((0.75, -0.55, 0.1))
        dot = sum(a * b for a, b in zip(n0, td))
        tn = norm(sub(n0, mul(td, dot)))
        nails.append(self._nail(tpts[2], tpts[3], trad[2], trad[3], tn))

        # dorsal hand veins + extensor tendons, seated on the palm surface
        def dorsal(y, z, inset):
            return hsurf.seat((0.0, y, z), (1, 0, 0), inset)
        hv = []
        for path, r in (
                ([(-0.012, 0.012), (-0.020, -0.012), (-0.028, -0.040), (-0.034, -0.068)], 0.0025),
                ([(0.010, 0.012), (0.012, -0.020), (0.010, -0.045), (0.006, -0.072)], 0.0023),
                ([(-0.030, -0.050), (-0.010, -0.056), (0.008, -0.052)], 0.0020),
                ([(-0.006, -0.010), (-0.004, -0.040), (-0.012, -0.070)], 0.0019)):
            pts = [dorsal(y, z, r * 0.3) for y, z in path]
            hv.append(vein(self._resample(pts, 0.006), r, r * 0.75))
        for name, y, z, length, rk, splay in FINGERS:
            pts = [dorsal(y * 0.55, -0.012, 0.0006), dorsal(y * 0.85, -0.050, 0.0006), dorsal(y, -0.082, 0.0006)]
            hv.append(vein(self._resample(pts, 0.006), 0.0016, 0.0019))
        fine = [place(union(fine + hv), kk, W)]

        # forearm and biceps veins (world), seated with the arm ray-caster
        def on_arm(z, ang, inset):
            secs_sorted = sorted(secs, key=lambda q: q[0])
            for (z0, s0), (z1, s1) in zip(secs_sorted, secs_sorted[1:]):
                if z0 <= z <= z1:
                    t = (z - z0) / (z1 - z0)
                    c = lerp(s0[:2], s1[:2], t)
                    break
            a = math.radians(ang)
            return surf.seat((c[0], c[1], z), (math.cos(a), math.sin(a), 0), inset)
        zw, ze, zs = W[2], E[2], S[2]
        fz = lambda u: ze + (zw - ze) * u     # noqa: E731
        uz = lambda u: zs + (ze - zs) * u     # noqa: E731
        av = []
        for path, r in (
                ([(fz(0.93), -40), (fz(0.7), -48), (fz(0.45), -58), (fz(0.2), -70), (fz(0.02), -85),
                  (uz(0.8), -60), (uz(0.6), -35), (uz(0.42), -25)], 0.0026),           # cephalic
                ([(fz(0.9), 70), (fz(0.6), 95), (fz(0.3), 120), (fz(0.05), 140)], 0.0023),  # basilic
                ([(fz(0.85), -95), (fz(0.55), -105), (fz(0.25), -110), (fz(0.03), -100)], 0.0021),
                ([(fz(0.15), -72), (fz(0.03), -100), (uz(0.95), -120), (uz(0.85), -135)], 0.0022),  # median cubital
                ([(fz(0.9), 10), (fz(0.65), 20), (fz(0.4), 35)], 0.0018)):
            pts = [on_arm(z, a, r * 0.45) for z, a in path]
            av.append(vein(self._resample(pts, 0.008), r, r * 0.8))
        fine += av

        nails_l = union([place(n, kk, W) for n in nails])
        expr = ("%s | remesh(voxel_size=0.003) | subsurf(levels=1) | add(%s) | remesh(voxel_size=0.001)"
                % (union(forms), union(fine)))
        sc.let("skin_arms", "(%s) | mirror(x)" % expr)
        sc.let("nails_hands", "%s | mirror(x)" % nails_l)

    def _nail(self, a, b, ra, rb, nrm, lift=0.0010):
        """Nail plate: a slightly fatter copy of the distal segment, kept only
        where it lies inside two dorsal balls (an oval patch on the back)."""
        big = taper(a, b, ra + lift, rb + lift)
        caps = []
        for u, k in ((0.10, 0.78), (0.42, 0.86), (0.74, 0.86)):
            r = ra + (rb - ra) * u
            caps.append(ball(add(lerp(a, b, u), mul(nrm, r * 1.0)), r * k, 18))
        cap = union(caps)
        return "(%s | intersect(%s))" % (big, cap)

    @staticmethod
    def _resample(pts, step):
        out = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            d = math.dist(a, b)
            n = max(1, int(d / step))
            for i in range(1, n + 1):
                out.append(lerp(a, b, i / n))
        # light Laplacian smoothing so the sweep frame does not kink
        for _ in range(2):
            out = [out[0]] + [lerp(lerp(out[i - 1], out[i + 1], 0.5), out[i], 0.5)
                              for i in range(1, len(out) - 1)] + [out[-1]]
        return out

    def legs(self):
        s, sc = self.s, self.sc
        K, A = s["K"], s["A"]
        k = s["leg_k"]
        fk = s["foot_k"] if isinstance(s["foot_k"], tuple) else (s["foot_k"],) * 3
        secs = self.shin_sections()
        surf = Surf()
        surf.add_loft(secs)
        muscles = [
            (add(lerp(K, A, 0.28), (-0.014 * k, 0.030 * k, 0)), mul((0.032, 0.030, 0.075), k)),  # medial gastroc
            (add(lerp(K, A, 0.24), (0.016 * k, 0.028 * k, 0)), mul((0.028, 0.026, 0.065), k)),   # lateral gastroc
            (add(lerp(K, A, 0.35), (0.012 * k, -0.026 * k, 0)), mul((0.018, 0.016, 0.090), k)),  # tibialis
            (add(A, (-0.021 * k, 0.004, -0.010)), mul((0.009, 0.010, 0.011), k)),               # medial malleolus
            (add(A, (0.022 * k, 0.010, -0.024)), mul((0.0085, 0.0095, 0.010), k)),              # lateral malleolus
        ]
        for c, r in muscles:
            surf.add_ell(c, r)
        foot = foot_loft()
        achilles = taper(add(lerp(K, A, 0.55), (0, 0.040 * k, 0)), add(A, (0, 0.040 * k, -0.065)),
                         0.010 * k, 0.0085 * k)
        forms = [loft_expr(secs, 36)] + [ell(c, r) for c, r in muscles] + [achilles, place(foot, fk, A)]

        fine, nails = [], []
        for pts, radii in _long_toes(TOES):
            fine.append(chain(list(pts), list(radii), bulge=1.06))
            d = norm(sub(pts[2], pts[1]))
            n0 = (0.0, 0.0, 1.0)
            dot = sum(a * b for a, b in zip(n0, d))
            nrm = norm(sub(n0, mul(d, dot)))
            nails.append(self._nail(pts[1], pts[2], radii[1], radii[2], nrm, lift=0.0009))
        fv = []
        for path, r in (([(-0.030, -0.010), (-0.020, -0.050), (0.000, -0.072), (0.024, -0.062), (0.036, -0.030)], 0.0019),
                        ([(-0.004, -0.068), (-0.012, -0.095)], 0.0014),
                        ([(0.012, -0.072), (0.016, -0.098)], 0.0013)):
            pts = [(x, y, foot_top(x, -y) - r * 0.4) for x, y in path]
            fv.append(vein(self._resample(pts, 0.006), r, r * 0.8))
        fine = [place(x, fk, A) for x in fine + fv]

        # great saphenous vein up the medial shin
        def on_shin(u, ang, inset):
            z = lerp(K, A, u)[2]
            c = lerp(K, A, u)
            a = math.radians(ang)
            return surf.seat((c[0], c[1], z), (math.cos(a), math.sin(a), 0), inset)
        sv = [on_shin(u, a, 0.0013) for u, a in ((0.86, -150), (0.74, -165), (0.62, -175), (0.52, 178))]
        fine.append(vein(self._resample(sv, 0.008), 0.0026, 0.0022))

        ground = "box(1, 1, 0.2, at=(0, 0, -0.1))"
        expr = ("%s | remesh(voxel_size=0.003) | subsurf(levels=1) | add(%s) | remesh(voxel_size=0.0011) | cut(%s)"
                % (union(forms), union(fine), ground))
        sc.let("skin_legs", "(%s) | mirror(x)" % expr)
        sc.let("nails_feet", "%s | mirror(x)" % union([place(n, fk, A) for n in nails]))

    def head(self):
        """Sculpted head + neck loft (head.py), ears fused on, then smoothed."""
        import head as hd
        s, sc = self.s, self.sc
        hk, at = s["head_k"], s["head_at"]
        ears = []
        for x in (1, -1):
            c = (x * hd.EAR[0], hd.EAR[1], hd.EAR[2])
            yaw = -18 * x
            body = ell(c, (0.0070, 0.0185, 0.0295), rot=(0, 0, yaw))
            helix = ("(torus(0.0168, 0.0034, segs=40) | scale(1.7, 1, 1) | rot(0, 90, 0) | rot(0, 0, %s)"
                     " | move(%s, %s, %s))" % (f(yaw), f(c[0] + 0.0045 * x), f(c[1] + 0.001), f(c[2] + 0.001)))
            antihelix = ("(torus(0.0095, 0.0022, segs=32) | scale(1.5, 1, 1) | rot(0, 90, 0) | rot(0, 0, %s)"
                         " | move(%s, %s, %s))" % (f(yaw), f(c[0] + 0.0055 * x), f(c[1] - 0.001), f(c[2] + 0.003)))
            lobe = ball(add(c, (0.003 * x, -0.002, -0.027)), 0.0070)
            tragus = ell(add(c, (0.004 * x, -0.014, -0.004)), (0.003, 0.004, 0.005))
            concha = ell(add(c, (0.0085 * x, -0.002, -0.004)), (0.0055, 0.0085, 0.0105))
            ears.append("(%s | cut(%s))" % (union([body, helix, antihelix, lobe, tragus]), concha))
        expr = "%s | add(%s) | remesh(voxel_size=0.001) | subsurf(levels=1)" % (hd.shell("skin"), union(ears))
        sc.let("skin_head", place("(%s)" % expr, hk, at))
        whites, irises, pupils = [], [], []
        for x in (1, -1):
            c = (x * hd.EYE[0], hd.EYE[1], hd.EYE[2])
            whites.append(ball(c, hd.EYE_R, 32))
            irises.append(ell(add(c, (0, -hd.EYE_R * 0.88, 0)), (0.0060, 0.0022, 0.0060), segs=28))
            pupils.append(ell(add(c, (0, -hd.EYE_R * 0.985, 0)), (0.0027, 0.0010, 0.0027), segs=20))
        self.eyes = [place(union(whites), hk, at), place(union(irises), hk, at), place(union(pupils), hk, at)]
        self.lips = place(hd.shell("lips", n=120), hk, at)

    def hair(self):
        """Hair shell (hairline from head.hair_zone, strand clumps) + brows."""
        import head as hd
        hk, at = self.s["head_k"], self.s["head_at"]
        brows = []
        for x in (1, -1):
            pts = []
            for i in range(9):
                u = i / 8
                bx = 0.010 + 0.046 * u
                bz = 0.0425 + 0.0085 * math.sin(math.pi * min(1.0, u * 1.25)) - 0.004 * u
                th = hd.theta_for_x(bx, bz)
                p = hd.surface(1, th, bz, lift=0.0004)
                pts.append((p[0] * x, p[1], p[2]))
            brows.append(vein(pts, 0.0036, 0.0014, n=12))
        cap = hd.shell("hair", n=176)
        return place("(%s | add(%s))" % (cap, union(brows)), hk, at)
