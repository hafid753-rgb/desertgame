"""The meteor storm. One list of events drives the lamps in the scene, the
streaks in the sky, the reflections in his eyes and on the blade, the stars'
reveal, and the sound. Azimuth: 0 north, + toward the east (his right).
"""
import numpy as np
CUTF = 305; CUT = CUTF / 24.                                                                  # first frame seen from behind: he is just about to turn to the sword


def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def unit(v): v = np.asarray(v, float); return v / np.linalg.norm(v, axis=-1, keepdims=True)
def dirn(az, alt): a, e = np.radians(az), np.radians(alt); return np.stack([-np.sin(a) * np.cos(e), -np.cos(a) * np.cos(e), np.sin(e)], -1)


WHITE, GOLD, ROSE, VIOLET, EMBER, ICE, BLUE = (1., .88, .70), (1., .58, .19), (1., .23, .40), (.62, .28, 1.), (1., .21, .045), (.40, .72, 1.), (.10, .22, 1.)
MOON = dirn(60, 23); MOONC = (.42, .64, 1.)
# start, length, (az, alt) -> (az, alt), colour, peak, softness (rad), partner light, name
GAIN = .23                                                                                   # the storm over the dunes: strong enough to colour them, never to turn night into day
EV = [
    # on his face: the lights of the owner's clip, in the clip's order (states.py, eyelook.py), handing over to one another without a gap; twice it goes dark and
    # only his eyes and the stars under his skin give light
    dict(t=1.30, d=.32, s="flash", k=1.00, sw=8, at=.05, rl=.10),
    dict(t=1.62, d=.78, s="pearl", k=1.00, sw=26, at=.07, rl=.10),
    dict(t=2.40, d=.98, s="ice", k=1.00, sw=-22, at=.07, rl=.10),
    dict(t=3.38, d=.58, s="midnight", k=1.15, sw=16, at=.07, rl=.22),
    dict(t=4.28, d=.94, s="violet", k=1.00, sw=-26, at=.06, rl=.10),
    dict(t=5.22, d=.76, s="rose", k=1.10, sw=20, at=.07, rl=.10),
    dict(t=5.98, d=.52, s="gold", k=1.12, sw=18, at=.07, rl=.10),
    dict(t=6.50, d=.26, s="ember", k=1.05, sw=10, at=.06, rl=.16),
    dict(t=7.10, d=1.08, s="flash", k=1.00, sw=6, at=.08, rl=.08),
    dict(t=8.18, d=.36, s="dim", k=1.05, sw=12, at=.06, rl=.09),
    dict(t=8.54, d=.32, s="gold", k=1.12, sw=16, at=.06, rl=.09),
    dict(t=8.86, d=.20, s="violet", k=1.00, sw=-12, at=.06, rl=.08),
    dict(t=9.06, d=.20, s="flash", k=1.00, sw=8, at=.05, rl=.08),
    dict(t=9.26, d=.62, s="pearl", k=1.00, sw=20, at=.07, rl=.22),
    dict(t=10.62, d=2.25, s="cool", k=1.15, sw=40, at=.30, rl=.30, die=.62),
    # behind him
    dict(t=13.05, d=1.15, a=(-5, 24), b=(17, 7), c=GOLD, p=3.4, soft=.06),
    dict(t=14.95, d=1.10, a=(-21, 25), b=(-47, 8), c=ROSE, p=3.4, soft=.06),
    dict(t=16.75, d=1.05, a=(-2, 26), b=(18, 9), c=ICE, p=3.0, soft=.06),
    dict(t=18.35, d=.80, a=(-41, 21), b=(-22, 9), c=VIOLET, p=2.6, soft=.06),
    dict(t=19.62, d=1.35, a=(-8, 25.5), b=(25, 4.5), c=(1., .42, .10), p=5.0, soft=.05),
    dict(t=21.25, d=.75, a=(-43, 19), b=(-25, 9), c=ICE, p=2.4, soft=.06),
    dict(t=22.30, d=2.75, a=(-41, 6), b=(33, 12), via=(-5, 21.5), c=(.40, .74, 1.), cs=((0., (.40, .74, 1.)), (.30, (.42, .70, 1.)), (.47, (.62, .40, 1.)), (.59, (1., .42, .58)), (.72, (1., .60, .22)), (1., (1., .38, .10))), p=4.6, soft=.035, great=True)]   # it carries every light that crossed his face


import states as ST
for _e in EV:
    if "s" in _e:
        (az, alt, c, e_, an, _k) = next(q for q in ST.S[_e["s"]]["lamps"] if q[5] == "key"); _e.update(a=(az + _e["sw"] * .5, alt + 9), b=(az - _e["sw"] * .5, alt - 3), c=c, p=3.2 * _e["k"] * e_ / .8, soft=.2)
_f = [e for e in EV if "s" in e]
for _a, _b in zip(_f, _f[1:]):
    if abs(_a["t"] + _a["d"] - _b["t"]) < .03: _b.update(pre=.45 * _a["rl"], at=.55 * _a["rl"])                                          # one light rises exactly as the last one goes
SHARE = dict(pearl=.92, cool=.92, ice=.80, flash=.86, violet=.88, rose=.62, gold=.46, ember=.46, dim=.62, midnight=.42, dark=1.)      # key, fill and rim, as metered against the clip
LUM = dict(pearl=1., cool=1., ice=.95, flash=1.0, violet=.9, rose=.60, gold=.58, ember=.35, dim=.50, midnight=.42)


# the owner's note, 22 Dec: it is night. The lights keep their colours and their order, but they are big, soft and low: one wide source from the side, most of him left to the dark
NIGHT = dict(key=.29, fill=.26, acc=.34, rim=.40); SOFT = dict(key=1.25, fill=1.5, acc=.15, rim=.40)                    # level, size (rad)
SIDE = dict(pearl=38, cool=36, ice=46, violet=46, flash=8, rose=60, gold=72, ember=78, dim=54, midnight=84)           # where the wide source stands


def night(lamps):
    out = []
    for az, alt, c, e, an, kind, st in lamps:
        if st != "dark":
            if kind == "key": az = az + SIDE[st] - next(q[0] for q in ST.S[st]["lamps"] if q[5] == "key"); alt = alt + 6
            e, an = e * NIGHT[kind] * (.80 if st == "flash" else 1.), max(an, SOFT[kind] * (.55 if st == "flash" and kind == "key" else 1.))
        out.append((az, alt, c, e, an, kind, st))
    return out


def path(e, u):
    u = np.asarray(u, float); a, b = np.array(e["a"], float), np.array(e["b"], float)
    if "via" in e: m = 2 * np.array(e["via"], float) - (a + b) / 2; q = (1 - u)[..., None] ** 2 * a + 2 * (u * (1 - u))[..., None] * m + (u * u)[..., None] * b
    else: q = a + (b - a) * u[..., None]
    return dirn(q[..., 0], q[..., 1])


def prog(e, t):
    """how far along its path the head is (it slows a little as it burns out)"""
    x = np.clip((np.asarray(t, float) - e["t"]) / e["d"], 0, 1); return x if e.get("great") else 1 - (1 - x) ** 1.35


def power(e, t):
    """light curve: a one-frame strike, flutter, then a glide down"""
    x = np.asarray(t, float) - e["t"]; d = e["d"]; s = hash(round(e["t"] * 100)) % 97
    if "s" in e:
        at, rl = e.get("at", .10), e.get("rl", .40); r = ss(-e.get("pre", .03), at, x) * (1 - ss(d - rl * .45, d + rl * .55, x)); r = r * (1 + .045 * np.sin(x * 23 + s) + .03 * np.sin(x * 41 + 2 * s)) + .16 * np.exp(-((x - at) / .045) ** 2) * (at < .2)
        if "die" in e: r = r * (1 - e["die"] * ss(.38 * d, .97 * d, x))
        if "strobe" in e: f, k = e["strobe"]; r = r * (1 - k * (.5 - .5 * np.tanh(2.6 * np.cos(2 * np.pi * f * (x - .10)))) * ss(.12, .30, x))
        return np.where(x > -.03, r, 0.)
    if e.get("great"):
        f = lambda c, w: np.exp(-((x - c) / w) ** 2); base = .34 * ss(0, .30, x) * ss(d + .30, d - .35, x); r = base + .55 * f(.62, .10) + .30 * np.exp(-np.clip(x - .62, 0, None) / .30) * (x > .62) + 1.0 * f(1.42, .085) + .62 * np.exp(-np.clip(x - 1.42, 0, None) / .42) * (x > 1.42) + .22 * f(2.05, .06) + .16 * f(2.3, .05)
        return r * (1 + .07 * np.sin(x * 61) + .05 * np.sin(x * 97 + 1)) * (x > 0)
    up = ss(-.02, .055, x); r = up * np.exp(-np.clip(x - .07, 0, None) / (d * .42)) * ss(d + .16, d * .72, x); r = r * (1 + .16 * np.sin(x * 47 + s) * np.exp(-x / .3)) + .34 * np.exp(-((x - d * .40) / .045) ** 2) * (d > .6); return np.where(x > -.02, r, 0.)


def colour(e, t):
    c = np.array(e["c"], float)
    if "cs" in e: x = np.clip((t - e["t"]) / e["d"], 0, 1); k = [q[0] for q in e["cs"]]; v = np.array([q[1] for q in e["cs"]]); c = np.array([np.interp(x, k, v[:, i]) for i in range(3)])
    return c


def active(t): return [e for e in EV if e["t"] - .05 < t < e["t"] + e["d"] + .45 and float(power(e, t)) > 1e-3]


def level(t): return sum(e["p"] * float(power(e, t)) for e in active(t))


# ------------------------------------------------------------- what the light does to him, close up
def lit(t): return sum(LUM[e["s"]] * e["k"] * float(power(e, t)) for e in EV if "s" in e)


def face(t):
    """everything that lights the close-up at time t: states.mix() of the running states over the dark one, the key and mirror lamps swept along"""
    act = [(e, float(power(e, t))) for e in EV if "s" in e and e["t"] - .05 < t < e["t"] + e["d"] + .5]; act = [(e, p) for e, p in act if p > 2e-3]; L = min(1., lit(t)); out = ST.mix([("dark", 1. - .45 * L)] + [(e["s"], e["k"] * p) for e, p in act]); lamps = [(*q[:3], q[3] * (1. - .45 * L), *q[4:], "dark") for q in ST.mix([("dark", 1.)])["lamps"]]
    for e, p in act:
        u = float(prog(e, t)) - .5
        for az, alt, c, en, an, kind in ST.S[e["s"]]["lamps"]: mv = kind in ("key", "acc"); lamps.append((az - e["sw"] * u * mv, alt - 9 * u * mv, np.array(c), en * e["k"] * p, an, kind, e["s"]))
    out["full"] = lamps; out["lamps"] = night(lamps); out["level"] = lit(t); return out


def on_eyes(m, v):
    """light falling square on something that faces v (world), from the mix m = face(t)"""
    E = np.zeros(3)
    for az, alt, c, e, an, kind, st in m["lamps"]:
        if kind in ("key", "fill", "rim"): x = float(dirn(az, alt) @ v); s = min(an, 1.5) * .5; E += np.array(c) * e * SHARE[st] * max(x, 0.) if s < .3 else np.array(c) * e * SHARE[st] * max(.25 * (1 + x) ** 2 * s + max(x, 0.) * (1 - s), 0.)
    return E


def mirrored(m, share=.15):
    """the soft lamps as the wet eye mirrors them: [(direction, rgb, half angle)], and the ruling direction (length 0..1). A cornea gives back a fortieth; share keeps it a sheen beside the clip's pinpoints"""
    o, k = [], np.zeros(3); tot = 1e-6
    for az, alt, c, e, an, kind, st in m["lamps"]:
        if kind not in ("key", "fill"): continue
        e = e * SHARE[st]; d = dirn(az, alt); L = e / (2 * np.pi * (1 - np.cos(an / 2))) * .025 * share; o.append((d, np.array(c) * L / (1 + L / .035), an / 2)); w = e * np.mean(c); tot += w; k += w * d * (kind == "key")
    return sorted(o, key=lambda q: -q[1].max())[:5], k / tot


class Rig:
    """suns for the moon and the storm, and ribbons of fire that only mirrors can see"""
    N = 5
    def __init__(s, film, shot):
        import bpy; from mathutils import Vector
        s.bpy, s.Vec, s.film, s.shot, s.sc = bpy, Vector, film, shot, film.sc; s.moon = s.sun("moon", MOON, MOONC, .8, .03); s.fl = [s.sun("flash%d" % i, MOON, (1, 1, 1), 0., .1) for i in range(s.N)]; s.rb = []; s.land = []; s.rim = None
        if shot == "back":                                                                     # a breath of sky on his back so the blue never dies
            boy = bpy.data.collections.new("BOY"); [boy.objects.link(o) for o in list(s.sc.objects) if o.type in ("MESH", "CURVES") and not o.name.startswith("terr")]; s.fill = s.sun("fill", dirn(-140, 35), (.40, .60, 1.), .11, .8); s.fill.light_linking.receiver_collection = boy
        if shot == "face": s.face_rig(); return
        for i in range(3):
            n = 24; me = bpy.data.meshes.new("streak%d" % i); me.from_pydata([(0, 0, 0)] * (2 * n), [], [(2 * j, 2 * j + 1, 2 * j + 3, 2 * j + 2) for j in range(n - 1)]); o = bpy.data.objects.new("streak%d" % i, me); s.sc.collection.objects.link(o); m = bpy.data.materials.new("streak%d" % i); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); em = nt.nodes.new("ShaderNodeEmission"); at = nt.nodes.new("ShaderNodeAttribute"); at.attribute_name = "fire"; ou = nt.nodes.new("ShaderNodeOutputMaterial"); nt.links.new(at.outputs["Color"], em.inputs[0]); nt.links.new(em.outputs[0], ou.inputs[0]); em.inputs[1].default_value = 1.; m.cycles.emission_sampling = "NONE"; me.materials.append(m); me.attributes.new("fire", "FLOAT_COLOR", "POINT"); o.visible_camera = False; o.visible_diffuse = False; o.visible_shadow = False; o.visible_volume_scatter = False; o.visible_glossy = True; o.visible_transmission = True; s.rb.append(o)

    def face_rig(s):
        """pools of suns with flags: him, the pearl film, his eyes, the near sand and the far dunes each take their own share"""
        O = [o for o in list(s.sc.objects) if o.type in ("MESH", "CURVES")]; col = {n: s.bpy.data.collections.new(n) for n in ("REST", "SKIN", "FILM", "EYES", "NEAR", "FAR")}                                   # every surface belongs to one group only, and every lamp serves one group only: Cycles keeps the lamps of a group as one run in a sorted list, and groups that overlap can lose lamps from it (white sparks, new ones every session)
        col["CLOTH"] = s.bpy.data.collections.new("CLOTH")
        for o in O:
            n = o.name
            if n == "terr_near": col["NEAR"].objects.link(o); continue
            if n == "terr_far": col["FAR"].objects.link(o); continue
            if n.startswith(("daraa", "hawli", "serwal")): col["CLOTH"].objects.link(o); continue
            if n.startswith(("pupil", "glint", "stars")): continue                                          # they carry their own light
            if n.startswith(("eyecoat", "iris")): col["EYES"].objects.link(o); continue
            col["FILM" if n.startswith("film") else "SKIN" if n.startswith(("skin", "tear")) else "REST"].objects.link(o)
        s.pool = {}
        for kind, n, c in (("key", 4, "REST"), ("fill", 4, "REST"), ("rim", 6, "REST"), ("skey", 4, "SKIN"), ("sfill", 4, "SKIN"), ("srim", 6, "SKIN"), ("sacc", 5, "SKIN"), ("ckey", 4, "CLOTH"), ("crim", 5, "CLOTH"), ("acc", 5, "FILM"), ("eye", 6, "EYES"), ("near", 4, "NEAR"), ("far", 3, "FAR")):
            L = [s.sun("%s%d" % (kind, i), MOON, (1, 1, 1), 0., .1) for i in range(n)]; s.pool[kind] = L
            for o in L:
                o.light_linking.receiver_collection = col[c]
                if kind in ("acc", "sacc"): o.visible_diffuse = False
                if kind == "eye": o.visible_glossy = False
        s.moonland = [s.sun("mooN", dirn(104, 16), MOONC, .55, .02), s.sun("mooF", MOON, MOONC, .09, .03)]
        for o, c in zip(s.moonland, ("NEAR", "FAR")): o.light_linking.receiver_collection = col[c]
        s.moon.data.energy = 0.; s.moon.hide_render = True; s.sc.world.cycles.sampling_method = "NONE"
        for o in s.fl: o.data.energy = 0.; o.hide_render = True

    def set_face(s, f, ambient=.22):
        t = f / 24.; m = s.m = face(t); s.film.bg.inputs[1].default_value = ambient; use = {k: [] for k in s.pool}; far = float(ss(10.4, 11.6, t))
        for az, alt, c, e, an, kind, st in m["lamps"]:
            d = dirn(az, alt); sh = 1. if kind == "acc" else SHARE[st]; e = e * sh; use[kind].append((d, c, e, an))
            if kind in ("key", "fill", "rim"): use["eye"].append((d, c, e, an))
            if kind == "key":                                                                  # the cloth is flagged so his face stays the brightest thing; the sand gets the same light from low down, along the ripples
                use["ckey"].append((d, c, e * (.17 + .05 * far), an)); rk = np.copysign(max(abs(az), 64.), az) if far < .01 else max(abs(az), 64.) + (103. - max(abs(az), 64.)) * far; use["near"].append((dirn(rk, 13 + 3 * far), c, e * (.60 + 1.1 * far), .06 - .03 * far)); use["far"].append((dirn(rk, 14), c, e * (.05 + .05 * far), .06))
            if kind == "fill": use["ckey"].append((d, c, e * .40, an))
            if kind == "rim": use["crim"].append((d, c, e * (.8 if st == "dark" else .34), an))
            if kind == "rim" and st != "dark": use["near"].append((d, c, e * .06, an))
        if far > 0:                                                                            # the moon takes over as the last meteor dies: low, cold, from his right and a little behind him
            for k, d, c, e, an in (("rim", dirn(118, 26), MOONC, 1.6, .06), ("crim", dirn(118, 26), MOONC, 1.1, .06), ("ckey", dirn(76, 27), (.56, .74, 1.), .52, .10), ("key", dirn(66, 24), (.62, .78, 1.), .50, .14)): use[k].append((d, np.array(c), e * far, an))
        s.moonland[0].data.energy = .20 + .82 * far; s.moonland[1].data.energy = .05 + .17 * far
        for k in ("key", "fill", "rim", "acc"): use["s" + k] = use[k]
        for k, L in s.pool.items():
            q = sorted(use[k], key=lambda x: -x[2])[:len(L)]
            for i, o in enumerate(L):
                on = i < len(q) and q[i][2] > 2e-3; o.hide_render = not on; o.data.energy = q[i][2] if on else 0.
                if on: d, c, e, an = q[i]; o.rotation_quaternion = s.Vec(d).to_track_quat("Z", "Y"); o.data.color = [float(x) for x in c]; o.data.angle = an
        s.film.air(np.array(m["glow"]) * .010 * (1 + far))

    def sun(s, name, d, col, e, ang):
        l = s.bpy.data.lights.new(name, "SUN"); l.energy = e; l.color = col; l.angle = ang; o = s.bpy.data.objects.new(name, l); s.sc.collection.objects.link(o); o.rotation_mode = "QUATERNION"; o.rotation_quaternion = s.Vec(d).to_track_quat("Z", "Y"); return o

    def set(s, f, ambient=.44, moon=None):
        if s.shot == "face": return s.set_face(f)
        t = f / 24.; s.film.bg.inputs[1].default_value = ambient; s.moon.data.energy = (.72 if s.shot == "back" else .16) if moon is None else moon; use = []
        for e in active(t):
            p = float(power(e, t)); d = path(e, prog(e, t)); use.append((d, colour(e, t), e["p"] * p * (GAIN if s.shot == "back" else 1.) * (.45 if "s" in e else 1.), e["soft"]))
            if "fill" in e and s.shot == "face": (az, alt), c, k = e["fill"]; use.append((dirn(az, alt), np.array(c), e["p"] * p * k, .5))
        use = sorted(use, key=lambda q: -q[2])[:s.N]
        for i, o in enumerate(s.fl):
            if i < len(use): d, c, p, a = use[i]; o.rotation_quaternion = s.Vec(d).to_track_quat("Z", "Y"); o.data.color = c; o.data.energy = p; o.data.angle = a; o.hide_render = False
            else: o.data.energy = 0.; o.hide_render = True
            for L_, k in s.land: q = L_[i]; q.rotation_quaternion = o.rotation_quaternion; q.data.color = o.data.color; q.data.energy = o.data.energy * k; q.data.angle = o.data.angle; q.hide_render = o.hide_render
        glow = sum((np.array(c) * p for d, c, p, a in use), np.zeros(3)); s.film.air(glow * (.0040 if s.shot == 'back' else .0016))
        ev = sorted(active(t), key=lambda e: -e["p"] * float(power(e, t)))[:3]; c0 = np.array(s.film.camview["c"]) if s.shot == "back" else np.array([0, -.2, .6])
        for i, o in enumerate(s.rb):
            o.hide_render = i >= len(ev)
            if i < len(ev):
                e = ev[i]; u1 = float(prog(e, t)); n = 24; u = np.linspace(max(u1 - .55, 0), max(u1, 1e-3), n); P = path(e, u); T = unit(np.gradient(P, axis=0)); N = unit(np.cross(P, T)); k = np.linspace(0, 1, n); w = .0065 * (.12 + .88 * k ** 1.5); Rr = 420.; V = np.stack([P - N * w[:, None], P + N * w[:, None]], 1).reshape(-1, 3) * Rr + c0; o.data.vertices.foreach_set("co", V.astype(np.float32).ravel()); r = 420. * e["p"] / 4 * float(power(e, t)) * k ** 2.2; col = np.concatenate([np.repeat(r[:, None] * colour(e, t)[None] * .8 + r[:, None] * .2, 2, 0), np.ones((2 * n, 1))], 1); o.data.attributes["fire"].data.foreach_set("color", col.astype(np.float32).ravel()); o.data.update()
