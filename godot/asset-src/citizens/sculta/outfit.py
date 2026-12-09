"""Shared Sculta outfit + assembly for citizens (tunic, belt, trousers, skin union)."""
from anatomy import Script, ell, f, loft_expr, mat, union
from body import Body


def tunic(body, sc, color, hem=0.80, flare=0.040, belt_z=None, belt_color="#4a3020", collar=True):
    s = body.s
    z0, z1 = s["torso_z"]
    secs = body.torso_sections(grow=0.013)
    waist = z0 + (1.06 - 0.86) / (1.47 - 0.86) * (z1 - z0)
    top = z1 - 0.015
    tun = []
    for z, sec in secs:
        if z > top:
            continue
        fl = max(0.0, (waist - z) / (waist - z0)) ** 2 * flare   # slim at the hands, opens at the hem
        rip = (0.035 if z < waist + 0.04 else 0.012) * min(1.0, 0.15 / max(0.15, sec[2]))
        tun.append((z, sec[:2] + tuple(v + fl for v in sec[2:6]) + (rip, 11, 0.6)))
    # hem rows below the torso: keep flaring straight down to the hem
    last = tun[0][1]
    extra = []
    if hem < tun[0][0] - 0.01:
        n = max(1, int((tun[0][0] - hem) / 0.08))
        for i in range(1, n + 1):
            z = tun[0][0] - (tun[0][0] - hem) * i / n
            g = 0.012 + 0.03 * i / n
            extra.append((z, last[:2] + tuple(v + g for v in last[2:6]) + (0.045 * min(1.0, 0.15 / max(0.15, last[2])), 11, 0.6)))
    sc.let("tunic", "%s | remesh(voxel_size=0.004) | smooth(angle=80) | %s" % (
        loft_expr(extra + tun, 66), mat("Tunic", color, 0.9)))
    if belt_z is None:
        belt_z = waist - 0.01
    # belt ring sized from the tunic section at that height
    near = min(tun, key=lambda q: abs(q[0] - belt_z))[1]
    rx = (near[2] + near[3]) / 2 + 0.002
    ry = (near[4] + near[5]) / 2 + 0.002
    sc.let("belt", "(torus(%s, 0.011, segs=48) | scale(1, %s, 1) | move(0, %s, %s)) | add(box(0.034, 0.012, 0.030, at=(0, %s, %s))) | %s"
           % (f(rx), f(ry / rx), f(near[1]), f(belt_z), f(near[1] - ry - 0.003), f(belt_z), mat("Belt", belt_color, 0.7)))
    if collar:
        neck = secs[-1][1]
        sc.let("collar", "torus(%s, 0.0095, segs=40) | scale(1, 0.93, 1) | move(0, %s, %s) | %s"
               % (f(neck[2] + 0.008), f(neck[1]), f(top + 0.002), mat("Tunic", color, 0.9)))


def trousers(body, sc, color, upto=0.56, top=None):
    """top: highest z of the trouser legs (keep it a little above the tunic hem
    so the waist stays hidden inside the tunic)."""
    H = body.s["H"]
    top = H[2] + 0.005 if top is None else top
    thigh = [q for q in body.thigh_sections(grow=0.009, ripple=0.03, freq=7) if q[0] < top]
    shin = body.shin_sections(grow=0.016, ripple=0.04, freq=7, upto=upto)
    leg = loft_expr([q for q in thigh if q[0] > shin[0][0] + 0.005] + shin, 48)
    hem = shin[-1]
    cuff = "(torus(%s, 0.008, segs=40) | scale(1.0, 1.15, 1) | move(%s, %s, %s))" % (
        f((hem[1][2] + hem[1][3]) / 2 + 0.004), f(hem[1][0]), f(hem[1][1] + 0.005), f(hem[0] + 0.004))
    sc.let("trousers", "(%s | mirror(x)) | remesh(voxel_size=0.004) | smooth(angle=80) | %s" % (
        union([leg, cuff]), mat("Trousers", color, 0.9)))


def assemble(spec, colors, budget, dress, only=None):
    """Common citizen script: anatomy regions, eyes, lips, hair, outfit, union."""
    sc = Script()
    body = Body(spec, sc)
    want = (lambda n: only is None or n in only)
    if want("core"):
        body.core()
    if want("head"):
        body.head()
        w, i, p = body.eyes
        sc.let("eye_white", "%s | %s" % (w, mat("EyeWhite", colors["EyeWhite"], 0.15)))
        sc.let("iris", "%s | %s" % (i, mat("Iris", colors["Iris"], 0.2)))
        sc.let("pupil", "%s | %s" % (p, mat("EyeDark", colors["EyeDark"], 0.1)))
        sc.let("lips", "%s | %s" % (body.lips, mat("Lips", colors["Lips"], 0.45)))
        sc.let("hair", "%s | smooth(angle=70) | %s" % (body.hair(), mat("Hair", colors["Hair"], 0.7)))
    if want("arms"):
        body.arms()
    if want("legs"):
        body.legs()
    if want("clothes"):
        dress(body, sc)
    skins = [n for n in ("skin_core", "skin_head", "skin_arms", "skin_legs") if want(n.split("_")[1])]
    sc.regions = list(budget.items())
    post = []
    if skins:
        expr = skins[0] + "".join(" | add(%s)" % n for n in skins[1:])
        post.append("Skin = %s | smooth(angle=80) | %s" % (expr, mat("Skin", colors["Skin"], 0.55)))
        post += ['del("%s")' % n for n in skins]
    text = "\n".join(sc.lines)
    nails = [n for n in ("nails_hands", "nails_feet") if n + " =" in text]
    if nails:
        post.append("Nails = %s | smooth(angle=60) | %s" % (
            nails[0] + "".join(" | add(%s)" % n for n in nails[1:]), mat("Nails", colors["Nails"], 0.3)))
        post += ['del("%s")' % n for n in nails]
    sc.post = post
    return sc
