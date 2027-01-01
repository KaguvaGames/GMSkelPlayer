"""Writes two more characters of the demo, drawn by code like the kraken: the walker (a machine on six legs, each leg with IK)
and the jellyfish (arms and threads with physics). Files: walker.* and walker_n.png, jelly.*.

Usage: python make_walker.py <output folder> [preview.png]
"""
import json, math, os, sys
import numpy as np
from PIL import Image
import make_kraken as mk
from make_kraken import PARTS, SS, Rig, curve, ease, noise, pair, put, raster, region, round_height, sampled, smooth, space

OUT = sys.argv[1] if len(sys.argv) > 1 else "out"
mk.OUT = OUT
TEAL, BRASS, IRON, RUST = (44, 138, 140), (226, 160, 70), (92, 98, 122), (150, 78, 48)


def shape(w, h, pts, smoothed=True):
    line = curve(pts, n=12) if smoothed else pts
    return raster(w, h, lambda d, k: d.polygon([(a * k, b * k) for a, b in line], fill=255))


def paint(x, y, base, seed, wear=0.5):
    """Painted metal: cloudy, with rust and bright scratches."""
    n, f = noise(*x.shape, 70, seed), noise(*x.shape, 16, seed + 1)
    c = np.array(base, float) * (0.80 + 0.45 * n)[..., None]
    r = smooth(0.60, 0.74, n * 0.45 + f * 0.62) * wear
    c = c + (np.array(RUST, float) * (0.7 + 0.5 * f)[..., None] - c) * r[..., None]
    s = smooth(0.74, 0.80, noise(x.shape[0], x.shape[1], 9, seed + 2)) * 0.35 * wear
    return c + (np.array((236, 226, 200.0)) - c) * s[..., None]


def mix(c, to, k):
    return c + (np.array(to, float) - c) * np.clip(k, 0, 1)[..., None]


def rivets(x, y, height, colour, at, r=3.6):
    for a, b in at:
        q = np.hypot(x - a, y - b) / r
        height = height + 3.4 * np.sqrt(np.clip(1 - q * q, 0, 1))
        colour = mix(colour, (250, 206, 130), 0.8 * smooth(1.05, 0.8, q))
        colour = colour * (1 - 0.45 * np.exp(-((q - 1.25) / 0.22) ** 2))[..., None]
    return height, colour


def disc(name, r, colour, seed, glow=None):
    w = 2 * r + 8
    x, y = space(w, w)
    q = np.hypot(x - w / 2, y - w / 2) / r
    mask = np.clip((1 - q) * r * SS + 0.5, 0, 1)
    h = 9 * np.exp(-((q - 0.82) / 0.13) ** 2) + 7 * np.sqrt(np.clip(1 - (q / 0.42) ** 2, 0, 1))
    c = paint(x, y, colour, seed, 0.4)
    c = mix(c, (52, 50, 70), 0.8 * smooth(0.10, 0.02, np.abs(q - 0.56)))
    a = np.arange(8) * math.pi / 4
    h, c = rivets(x, y, h, c, [(w / 2 + math.cos(t) * r * 0.80, w / 2 + math.sin(t) * r * 0.80) for t in a], max(2.2, r * 0.085))
    put(name, mask, h, x * 0, x * 0, None, line=2.8, fixed=c)


HULL_W, HULL_H = 400, 236


def hull():
    w, h = HULL_W, HULL_H
    mask = shape(w, h, [(10, 128), (26, 76), (74, 36), (150, 14), (236, 8), (312, 26), (364, 66), (392, 120), (384, 158), (342, 190), (262, 216), (150, 222), (66, 200), (22, 166)])
    x, y = space(w, h)
    height, d = round_height(mask, 92)
    c = paint(x, y, TEAL, 101)
    # plates of the shell: curved seams
    for k in (0.24, 0.47, 0.70):
        sx = w * k + (y - 110) ** 2 / 900 * (1 if k > 0.4 else -1)
        s = np.exp(-((x - sx) / 1.7) ** 2) * (y < 146)
        height -= 5 * s
        c = c * (1 - 0.6 * s)[..., None]
        height, c = rivets(x, y, height, c, [(w * k + 9 + (b - 110) ** 2 / 900 * (1 if k > 0.4 else -1), b) for b in range(36, 140, 21)], 2.8)
    # a cream stripe, the brass belt, the iron belly
    line = 146 + 9 * np.sin(x / w * math.pi)
    c = mix(c, (246, 226, 180), 0.9 * smooth(9, 7.5, np.abs(y - line + 26)))
    belt = smooth(13, 11.5, np.abs(y - line - 4))
    low = smooth(line + 14, line + 17, y)
    c = c * (1 - low[..., None]) + paint(x, y, IRON, 111, 0.8) * low[..., None]
    c = c * (1 - belt[..., None]) + paint(x, y, BRASS, 107, 0.2) * belt[..., None]
    height += 9 * belt - 3 * low * (np.sin(x / 7.5) > 0.75)
    height, c = rivets(x, y, height, c, [(a, 150 + 9 * math.sin(a / w * math.pi)) for a in range(26, 384, 23)], 4.0)
    # side windows with warm light
    glow = x * 0
    for a, r in ((66, 15), (124, 19), (190, 19)):
        q = np.hypot(x - a, y - 88) / r
        ring = np.exp(-((q - 1.12) / 0.16) ** 4)
        height += 7 * ring - 6 * smooth(1, 0.9, q)
        c = c * (1 - ring[..., None]) + paint(x, y, BRASS, 113, 0.1) * ring[..., None]
        glass = smooth(0.98, 0.90, q) * (1 - 0.9 * np.exp(-((x - a) / 1.7) ** 4)) * (1 - 0.9 * np.exp(-((y - 88) / 1.7) ** 4))
        c = mix(c, (255, 204, 110), glass) * (1 - 0.35 * smooth(0.98, 0.90, q) * smooth(-0.6, 0.9, (y - 88) / r))[..., None]
        glow = np.maximum(glow, glass * 0.9)
    # a number plate: three bars
    for i in range(3):
        k = smooth(5.5, 4.5, np.abs(x - 244 - i * 17)) * smooth(22, 21, np.abs(y - 84))
        c = mix(c, (246, 226, 180), 0.85 * k)
    put("hull", mask, height, x * 0, x * 0, glow, line=3.4, fixed=c, power=0.9)


def eye():
    r = 50
    w = 2 * r + 10
    x, y = space(w, w)
    X, Y = x - w / 2, y - w / 2
    q = np.hypot(X, Y) / r
    mask = np.clip((1 - q) * r * SS + 0.5, 0, 1)
    ring = smooth(0.72, 0.77, q)
    glass = 1 - ring
    c = np.array((255, 214, 128.0)) * (1.05 - 0.42 * (q / 0.74) ** 2)[..., None]
    a = np.arctan2(Y, X)
    c = c * (1 - 0.18 * smooth(0.3, 0.9, np.sin(a * 12)) * smooth(0.25, 0.5, q))[..., None]
    c = c * glass[..., None] + paint(x, y, BRASS, 131, 0.3) * ring[..., None]
    h = 12 * np.exp(-((q - 0.87) / 0.11) ** 2) + 10 * np.sqrt(np.clip(1 - (q / 0.74) ** 2, 0, 1))
    h, c = rivets(x, y, h, c, [(w / 2 + math.cos(t) * r * 0.87, w / 2 + math.sin(t) * r * 0.87) for t in np.arange(10) * math.pi / 5], 3.0)
    put("eye", mask, h, x * 0, x * 0, glass * 0.80, line=3.0, fixed=c)
    w = 44
    x, y = space(w, w)
    q = np.hypot(x - 22, y - 22) / 19
    c = np.zeros(x.shape + (3,)) + np.array((34, 26, 44.0))
    shine = smooth(1, 0.6, np.hypot(x - 15, y - 14) / 6.5)
    put("pupil", np.clip((1 - q) * 19 * SS + 0.5, 0, 1), x * 0, x * 0, x * 0, shine, line=0, fixed=mix(c, (255, 250, 230), shine))
    w, h = 92, 50
    x, y = space(w, h)
    q = np.hypot((x - 46) / 42, (y - 46) / 42)
    mask = np.clip((1 - q) * 42 * SS + 0.5, 0, 1) * np.clip((46 - y) * SS + 0.5, 0, 1)
    put("lid", mask, np.sqrt(np.clip(1.02 - q * q, 0, 2)) * 30, x * 0, x * 0, None, line=3.0, fixed=mix(paint(x, y, TEAL, 137, 0.6), (30, 60, 70), 0.6 * smooth(39, 43, y)))


THIGH, SHIN = 196, 300


def beam(name, length, r0, r1, colour, seed, style):
    """A part of a leg along X: from the joint at x = 30 to the next one."""
    pad = 30
    w, h = int(length + 2 * pad), int(2 * max(r0, r1) + (36 if style == "shin" else 16))
    w, h = w + w % 2, h + h % 2
    x, y = space(w, h)
    u = np.clip((x - pad) / length, 0, 1)
    belly = np.sin(u * math.pi)
    r = r0 + (r1 - r0) * u + (7 * belly if style == "shin" else 3 * belly)
    off = (-10 * belly if style == "shin" else 0)
    v = (y - h / 2 - off) / r
    far = np.maximum(pad - x, x - pad - length)
    mask = np.clip((r - np.hypot(np.maximum(0, far), y - h / 2 - off)) * SS + 0.5, 0, 1) if style != "shin" else np.clip((1 - np.hypot(np.maximum(0, far) / r, v)) * r * SS + 0.5, 0, 1)
    height = np.sqrt(np.clip(1.02 - v * v, 0, 2)) * r * 0.8
    c = paint(x, y, colour, seed)
    if style == "thigh":                       # a frame with a piston inside
        slot = smooth(0.50, 0.42, np.abs(v)) * smooth(0.10, 0.13, u) * smooth(0.90, 0.87, u)
        c = mix(c, (30, 30, 48), slot * 0.9)
        height -= 12 * slot
        rod = smooth(0.26, 0.20, np.abs(v)) * slot * smooth(0.45, 0.47, u)
        tube = smooth(0.40, 0.34, np.abs(v)) * slot * smooth(0.56, 0.54, u)
        for k, col in ((rod, (224, 228, 236)), (tube, BRASS)):
            c = mix(c, col, k)
            height = height * (1 - k) + k * (12 + 8 * np.sqrt(np.clip(1 - (v / 0.4) ** 2, 0, 1)))
        height, c = rivets(x, y, height, c, [(pad + length * k, h / 2 + s * r0 * 0.74) for k in (0.16, 0.38, 0.62, 0.84) for s in (-1, 1)], 2.5)
    else:                                      # a blade with a brass edge and a hose
        edge = smooth(0.34, 0.46, v)
        c = c * (1 - edge[..., None]) + paint(x, y, BRASS, seed + 5, 0.3) * edge[..., None]
        stripe = smooth(0.07, 0.05, np.abs(u - 0.20)) + smooth(0.02, 0.014, np.abs(u - 0.31))
        c = mix(c, (246, 226, 180), 0.9 * stripe * (1 - edge))
        hose = np.exp(-((y - h / 2 - off + r * 0.52 - 4 * np.sin(u * 9)) / 3.4) ** 2) * smooth(0.06, 0.09, u) * smooth(0.76, 0.72, u)
        c = mix(c, (52, 46, 66), hose)
        height += 7 * hose
    put(name, mask, height, x * 0, x * 0, None, line=3.0, fixed=c)


def paw():
    w, h = 116, 50
    mask = shape(w, h, [(40, 4), (76, 4), (84, 20), (108, 32), (112, 46), (60, 45), (4, 46), (8, 32), (32, 20)])
    x, y = space(w, h)
    height, _ = round_height(mask, 20)
    c = paint(x, y, IRON, 151, 0.9)
    c = mix(c, (236, 178, 88), smooth(28, 31, y) * smooth(44, 41, y))
    for a in (36, 80):
        s = np.exp(-((x - a - (y - 30) * (0.5 if a > 50 else -0.5)) / 2) ** 2) * (y > 20)
        c, height = c * (1 - 0.7 * s)[..., None], height - 5 * s
    put("paw", mask, height, x * 0, x * 0, None, line=3.0, fixed=c)


def extras():
    w, h = 46, 128
    x, y = space(w, h)
    r = 13 + 6 * smooth(26, 8, y) + 4 * smooth(100, 122, y)
    mask = np.clip((r - np.abs(x - 23)) * SS + 0.5, 0, 1) * (y > 3) * (y < h - 2)
    c = paint(x, y, BRASS, 161, 0.9)
    c = mix(c, (40, 34, 50), 0.8 * smooth(14, 4, y))
    for b in (30, 62, 94):
        c = c * (1 - 0.5 * np.exp(-((y - b) / 2) ** 2))[..., None]
    put("pipe", mask, np.sqrt(np.clip(r * r - (x - 23) ** 2, 0, 1e4)) + 4 * np.exp(-((y - 16) / 5) ** 2), x * 0, x * 0, None, line=3.0, fixed=c)
    w, h = 214, 74                             # the deck with its rail
    x, y = space(w, h)
    floor = np.maximum(np.abs(x - w / 2) - 102, np.abs(y - 60) - 8)
    bars = np.minimum.reduce([np.maximum(np.abs(x - a) - 2.6, np.abs(y - 30) - 26) for a in (12, 58, 156, 202)])
    rail = np.maximum(np.abs(x - w / 2) - 99, np.abs(y - 8) - 3.6)
    mask = np.clip(0.5 - np.minimum.reduce([floor, bars, rail]) * SS, 0, 1)
    c = paint(x, y, BRASS, 167, 0.3)
    wood = mk.noise(*x.shape, 20, 168)
    c = np.where((floor < 0)[..., None], np.array((150, 94, 56.0)) * (0.7 + 0.6 * wood)[..., None] * (1 - 0.6 * np.exp(-(((x % 26) - 13) / 1.2) ** 2))[..., None], c)
    put("deck", mask, np.where(floor < 0, 4, 6 - np.minimum(np.abs(bars), np.abs(rail))), x * 0, x * 0, None, line=2.0, fixed=c)
    w, h = 150, 14                             # the aerial, along X, with a red light at its end
    x, y = space(w, h)
    q = np.hypot(x - 142, y - 7) / 6.2
    mask = np.maximum(np.clip((2.6 - 1.0 * x / w - np.abs(y - 7)) * SS + 0.5, 0, 1) * (x > 1) * (x < 140), np.clip((1 - q) * 6 * SS + 0.5, 0, 1))
    k = (q < 1).astype(float)
    put("aerial", mask, x * 0, x * 0, x * 0, k, line=1.2, fixed=mix(np.zeros(x.shape + (3,)) + np.array((70, 66, 90.0)), (255, 70, 60), k))
    w, h = 126, 42                             # a pennant
    mask = shape(w, h, [(2, 3), (124, 12), (94, 21), (124, 31), (2, 39)], False)
    x, y = space(w, h)
    c = np.zeros(x.shape + (3,)) + np.array((232, 78, 66.0))
    c = mix(c, (252, 222, 150), (np.abs(x - 34) < 9) | (np.abs(x - 62) < 4))
    put("flag", mask, 5 * np.sin(x / 11), x * 0, x * 0, None, line=2.6, fixed=c)
    w, h = 44, 64                              # a lantern that hangs on its ring
    x, y = space(w, h)
    box = np.maximum(np.abs(x - 22) - 12, np.abs(y - 36) - 16)
    cap = np.maximum(np.abs(x - 22) - 16 + np.maximum(0, 20 - y), np.abs(y - 15) - 6)
    foot = np.maximum(np.abs(x - 22) - 15, np.abs(y - 55) - 4)
    hook = np.abs(np.hypot(x - 22, y - 6) - 4) - 1.5
    mask = np.clip(0.5 - np.minimum.reduce([box, cap, foot, hook]) * SS, 0, 1)
    lit = np.clip(0.5 - (box + 3) * SS, 0, 1) * (1 - np.exp(-((x - 22) / 1.6) ** 4))
    put("lantern", mask, x * 0, x * 0, x * 0, lit, line=1.6, fixed=mix(np.zeros(x.shape + (3,)) + np.array((60, 50, 66.0)), (255, 212, 120), lit))


# name, foot from the middle, hip, which way the knee points, far side
LEGS = [("far_r", -150, -96, -1, 1), ("far_m", 40, 16, 1, 1), ("far_f", 226, 128, 1, 1), ("near_r", -214, -132, -1, 0), ("near_m", -36, -14, -1, 0), ("near_f", 178, 110, 1, 0)]
STAND = 318                                    # from the ground to the middle of the hull


def walker():
    g = Rig()
    g.bone("root")
    g.bone("body", "root", y=STAND, length=120)
    g.bone("head", "body", x=132, y=14)
    g.bone("eye", "head", x=14, y=8)
    g.bone("look", "eye")
    g.bone("lid", "eye", y=3)
    g.bone("deck", "body", x=-16, y=112)
    for i in range(4): g.bone(f"aerial{i + 1}", "body" if i == 0 else f"aerial{i}", x=96 if i == 0 else 36, y=100 if i == 0 else 0, rotation=74 if i == 0 else 0, length=36)
    g.bone("pole", "deck", x=-98, y=62)
    for i in range(4): g.bone(f"flag{i + 1}", "pole" if i == 0 else f"flag{i}", x=0 if i == 0 else 29, y=-4 if i == 0 else 0, rotation=180 if i == 0 else 0, length=29)
    for i, (x, y) in enumerate(((-176, -22), (186, -40))): g.bone(f"lantern{i + 1}", "body", x=x, y=y, rotation=-90, length=52)
    for name, foot, hip, side, far in LEGS:
        g.bone(f"{name}_foot", "root", x=foot, y=40 + 14 * far)
        # the knee is found here only for the start pose; in the game IK finds it
        dx, dy = foot - hip, 54 + 14 * far - STAND + 20
        d = math.hypot(dx, dy)
        a = math.acos(max(-1, min(1, (THIGH ** 2 + d * d - SHIN ** 2) / (2 * THIGH * d))))
        t = math.atan2(dy, dx) + side * a
        kx, ky = THIGH * math.cos(t), THIGH * math.sin(t)
        s = math.atan2(dy - ky, dx - kx)
        g.bone(f"{name}_thigh", "body", x=hip, y=-20 + 10 * far, rotation=math.degrees(t), length=THIGH)
        g.bone(f"{name}_shin", f"{name}_thigh", x=THIGH, rotation=(math.degrees(s - t) + 540) % 360 - 180, length=SHIN)
    slots, base = [], {}

    def slot(name, bone, picture, data, colour=None):
        slots.append({"name": name, "bone": bone, "attachment": picture, **({"color": colour} if colour else {})})
        base[name] = {picture: data}

    def leg(i):
        name, _, _, side, far = LEGS[i]
        dark = "7d86a8ff" if far else None
        slot(f"{name}_thigh", f"{name}_thigh", "thigh", region("thigh", x=THIGH / 2), dark)
        flip = dict(scaleY=-1) if side > 0 else {}
        slot(f"{name}_paw", f"{name}_foot", "paw", region("paw", y=-16), dark)
        slot(f"{name}_shin", f"{name}_shin", "shin", region("shin", x=SHIN / 2, **flip), dark)
        slot(f"{name}_knee", f"{name}_shin", "knee", region("knee"), dark)
        slot(f"{name}_ankle", f"{name}_foot", "ankle", region("ankle"), dark)
        slot(f"{name}_hip", f"{name}_thigh", "hip", region("hip"), dark)

    def chain(prefix, step, n, length, picture, start=0):
        m = g.world[g.index[f"{prefix}1"]]
        hh, ww = mk.units(picture)

        def place(u, v):
            p = m @ np.array([start + u * ww, (0.5 - v) * hh, 1])
            return p[0], p[1]

        def weigh(u, v):
            q = (u * ww + start) / step
            j = int(min(n - 1, max(0, q)))
            f = q - j
            if f < 0.5 and j > 0: b = float(smooth(-0.5, 0.5, f)); return {f"{prefix}{j}": 1 - b, f"{prefix}{j + 1}": b}
            if f >= 0.5 and j < n - 1: b = float(smooth(0.5, 1.5, f)); return {f"{prefix}{j + 1}": 1 - b, f"{prefix}{j + 2}": b}
            return {f"{prefix}{j + 1}": 1}
        return g.mesh(10, 1, place, weigh, picture)
    for i in range(3): leg(i)
    slot("lantern1", "lantern1", "lantern", region("lantern", x=26, rotation=90))
    slot("pipe", "body", "pipe", region("pipe", x=-108, y=120, rotation=8))
    slot("aerial", "aerial1", "aerial", chain("aerial", 36, 4, 150, "aerial"))
    slot("flag", "flag1", "flag", chain("flag", 29, 4, 116, "flag"))
    slot("deck", "deck", "deck", region("deck", y=18))
    slot("hull", "body", "hull", region("hull"))
    slot("eye", "eye", "eye", region("eye"))
    slot("pupil", "look", "pupil", region("pupil"))
    slot("lid", "lid", "lid", region("lid", y=22))
    slot("lantern2", "lantern2", "lantern", region("lantern", x=26, rotation=90))
    for i in range(3, 6): leg(i)
    ik = [dict(name=n, order=i, bones=[f"{n}_thigh", f"{n}_shin"], target=f"{n}_foot", bendPositive=side < 0) for i, (n, _, _, side, _) in enumerate(LEGS)]
    physics = [dict(name=f"aerial{i}", order=5 + i, bone=f"aerial{i}", rotate=1, inertia=0.7, strength=90, damping=0.90) for i in range(1, 5)]
    physics += [dict(name=f"flag{i}", order=9 + i, bone=f"flag{i}", rotate=1, inertia=0.7, strength=26, damping=0.88, wind=-14, gravity=5) for i in range(1, 5)]
    physics += [dict(name=f"lantern{i}", order=13 + i, bone=f"lantern{i}", rotate=1, inertia=0.9, strength=26, damping=0.94, gravity=6) for i in (1, 2)]
    T = 2.4
    s = lambda a, n, p: lambda t: a * math.sin(2 * math.pi * (t * n / T + p))
    shut = lambda t: 0.06 + 0.94 * ease(0, 0.08, t) * (1 - ease(0.14, 0.30, t))
    A = {"idle": {"bones": {"head": {"translate": pair(s(0, 1, 0), s(3, 1, 0.2), T)}, "lid": {"scale": pair(lambda t: 1.0, lambda t: 0.06, T, 1)},
                            **{f"flag{i}": {"rotate": sampled(s(7 + 3 * i, 3, -0.2 * i), T, rate=14)} for i in range(1, 5)}}},
         "blink": {"bones": {"lid": {"scale": pair(lambda t: 1.0, shut, 0.3, 30)}}}}
    return dict(skeleton=dict(hash="", spine="4.2.0", x=-400, y=0, width=800, height=620, fps=30), bones=g.bones, slots=slots, ik=ik, physics=physics,
                skins=[{"name": "default", "attachments": base}], animations=A)


# ---- the jellyfish: pale pictures that let light through; the game gives each slot its colour -------------------------------------------

def soft(name, alpha, light):
    """A picture without an outline: alpha 0 to 1 and a grey to white paint."""
    c = np.clip(light, 0, 1)[..., None] * 255 * np.ones(3)
    PARTS[name] = dict(alpha=np.clip(alpha, 0, 1).astype(np.float32), fixed=c.astype(np.float32), own_light=True, **{k: np.zeros_like(alpha, np.float32) for k in ("nx", "ny", "tone", "belly", "ink", "glow")}, shade=np.ones_like(alpha, np.float32))


BELL_W, BELL_H = 330, 230
THREAD, FRILL = 560, 380
THREADS = [(-128, 0.80), (-96, 1.0), (-62, 0.9), (-26, 1.06), (18, 0.94), (54, 1.04), (92, 0.86), (126, 0.96)]
FRILLS = [(-44, 0.9), (-12, 1.08), (24, 0.98), (50, 0.84)]


def jelly_art():
    w, h = BELL_W, BELL_H
    x, y = space(w, h)
    X = (x - w / 2) / 158
    top = 1 - np.sqrt(np.clip(1 - X * X, 0, 1)) ** 1.15                  # 0 at the middle, 1 at the sides
    hem = 190 + 10 * np.cos(X * math.pi * 6) * (1 - 0.3 * np.abs(X))      # the scalloped edge
    y0 = 8 + 150 * top
    inside = smooth(-1.0, 1.0, y - y0) * smooth(1.2, -1.2, y - hem) * (np.abs(X) < 1)
    v = np.clip((y - y0) / np.maximum(1, hem - y0), 0, 1)
    edge = np.minimum(y - y0, (1 - np.abs(X)) * 90)
    rim = np.exp(-np.clip(edge, 0, 999) / 9)
    ribs = np.abs(np.sin(np.arcsin(np.clip(X, -1, 1)) * 8)) ** 10 * smooth(0.10, 0.35, v)
    n = noise(*x.shape, 44, 201)
    alpha = inside * np.clip(0.30 + 0.42 * rim + 0.26 * v ** 3 + 0.22 * ribs + 0.16 * (n - 0.5), 0, 0.95)
    light = 0.45 + 0.55 * rim + 0.35 * v ** 4 + 0.25 * ribs + 0.5 * (n - 0.5)
    soft("bell", alpha, light)
    q = np.hypot(X + 0.34, (y - 66) / 120)                               # the wet shine
    soft("shine", inside * 0.85 * np.exp(-((q - 0.34) / 0.07) ** 2) * smooth(0.1, -0.5, X) * smooth(128, 60, y), x * 0 + 1)
    a = np.zeros_like(x)                                                 # the light inside: four loops and spots on the hem
    for k in range(4):
        cx = (k - 1.5) * 46
        r = np.hypot((x - w / 2 - cx) / (25 - 3 * abs(k - 1.5)), (y - 108 - 5 * abs(k - 1.5)) / 25)
        a += 0.95 * np.exp(-((r - 0.72) / 0.20) ** 2) + 0.30 * np.exp(-(r / 1.1) ** 2)
    for k in range(25):
        t = -1 + 2 * (k + 0.5) / 25
        px, py = w / 2 + 158 * math.sin(t * 1.50), 180 + 10 * math.cos(math.sin(t * 1.5) * math.pi * 6) * 0.7
        r = np.hypot(x - px, y - py)
        a += np.exp(-(r / 3.3) ** 4) + 0.35 * np.exp(-(r / 9) ** 2)
    a += 0.22 * np.exp(-((np.hypot(X, (y - 120) / 100)) / 0.62) ** 2)
    frame = smooth(0, 26, x) * smooth(w, w - 26, x) * smooth(0, 20, y) * smooth(h, h - 20, y)      # no light reaches the edge of the picture
    soft("organs", np.clip(a, 0, 1) * np.maximum(frame, np.clip(a - 0.5, 0, 1) * smooth(0, 5, x) * smooth(w, w - 5, x)), x * 0 + 1)
    w, h = THREAD, 14                                                    # a thread along X with beads of light
    x, y = space(w, h)
    u = x / w
    r = 3.0 * (1 - 0.65 * u)
    core = np.exp(-((y - 7) / r) ** 2)
    beads = np.zeros_like(x)
    p = 12.0
    while p < w - 8:
        beads += np.exp(-(np.hypot(x - p, (y - 7)) / (4.6 * (1 - 0.5 * p / w))) ** 2)
        p += 15 + 10 * p / w
    soft("thread", (0.62 * core + 0.8 * beads) * smooth(1.0, 0.72, u), 0.7 + 0.3 * beads)
    w, h = FRILL, 74                                                     # an arm with a curly hem on both sides
    x, y = space(w, h)
    u = x / w
    size = (0.35 + 0.65 * smooth(0, 0.16, u)) * (1 - u) ** 0.55 * 33
    curl = np.sin(x / 9.5 + 2.4 * np.sin(x / 41)) * 0.5 + np.sin(x / 5.1) * 0.2
    v = (y - h / 2) / np.maximum(1, size * (0.80 + 0.28 * curl * np.sign(y - h / 2)))
    body = np.clip((1 - np.abs(v)) * size / 2, 0, 1)
    fold = 0.5 + 0.5 * np.sin(x / 9.5 + 2.4 * np.sin(x / 41) + np.abs(v) * 3.2)
    lace = np.exp(-((np.abs(v) - 0.88) / 0.10) ** 2)
    soft("frill", body * np.clip(0.22 + 0.50 * lace + 0.34 * np.exp(-(v / 0.16) ** 2) + 0.24 * fold * np.abs(v), 0, 0.95), 0.50 + 0.5 * lace + 0.3 * fold * np.abs(v) + 0.35 * np.exp(-(v / 0.16) ** 2))


def jelly():
    g = Rig()
    g.bone("root")
    g.bone("bell", "root", length=60)
    g.bone("crown", "bell", y=40, rotation=90, length=80)
    for n, x in (("l", -140), ("m", 0), ("r", 140)): g.bone(f"hem_{n}", "bell", x=x, y=-66)
    N, STEP = 9, THREAD / 9
    M, FSTEP = 7, FRILL / 7
    for i, (x, k) in enumerate(THREADS):
        hem = "hem_l" if x < -70 else ("hem_r" if x > 70 else "hem_m")
        hx = {"hem_l": -140, "hem_r": 140, "hem_m": 0}[hem]
        for j in range(N): g.bone(f"t{i}_{j}", hem if j == 0 else f"t{i}_{j - 1}", x=x - hx if j == 0 else STEP, y=-4 if j == 0 else 0, rotation=-90 + x * 0.05 if j == 0 else 0, length=STEP, sx=k if j == 0 else 1)
    for i, (x, k) in enumerate(FRILLS):
        for j in range(M): g.bone(f"f{i}_{j}", "bell" if j == 0 else f"f{i}_{j - 1}", x=x if j == 0 else FSTEP, y=-30 if j == 0 else 0, rotation=-90 + x * 0.08 if j == 0 else 0, length=FSTEP, sx=k if j == 0 else 1)
    slots, base = [], {}

    def slot(name, bone, picture, data, **more):
        slots.append(dict(name=name, bone=bone, attachment=picture, **more))
        base[name] = {picture: data}

    def strip(prefix, n, step, picture, cols):
        m = g.world[g.index[f"{prefix}_0"]]
        hh, ww = mk.units(picture)

        def place(u, v):
            p = m @ np.array([u * ww, (0.5 - v) * hh, 1])
            return p[0], p[1]

        def weigh(u, v):
            q = u * ww / step
            j = int(min(n - 1, max(0, q)))
            f = q - j
            if f < 0.5 and j > 0: b = float(smooth(-0.5, 0.5, f)); return {f"{prefix}_{j - 1}": 1 - b, f"{prefix}_{j}": b}
            if f >= 0.5 and j < n - 1: b = float(smooth(0.5, 1.5, f)); return {f"{prefix}_{j}": 1 - b, f"{prefix}_{j + 1}": b}
            return {f"{prefix}_{j}": 1}
        return g.mesh(cols, 1, place, weigh, picture)

    def bell_mesh(picture):
        def weigh(u, v):
            x, y = (u - 0.5) * BELL_W, 110 - v * BELL_H
            low = float(smooth(10, -60, y))
            up = float(smooth(10, 90, y)) * (1 - low)
            l, r = float(smooth(-10, -120, x)), float(smooth(10, 120, x))
            return {"bell": (1 - low) * (1 - up), "crown": up, "hem_l": low * l, "hem_r": low * r, "hem_m": low * (1 - l - r)}
        return g.mesh(12, 8, lambda u, v: ((u - 0.5) * BELL_W, 110 - v * BELL_H), weigh, picture)
    for i in (0, 2, 4, 6): slot(f"thread{i}", f"t{i}_0", "thread", strip(f"t{i}", N, STEP, "thread", 27), blend="additive")
    for i in range(len(FRILLS)): slot(f"frill{i}", f"f{i}_0", "frill", strip(f"f{i}", M, FSTEP, "frill", 28))
    for i in (1, 3, 5, 7): slot(f"thread{i}", f"t{i}_0", "thread", strip(f"t{i}", N, STEP, "thread", 27), blend="additive")
    slot("bell", "bell", "bell", bell_mesh("bell"))
    slot("organs", "bell", "organs", bell_mesh("organs"), blend="additive")
    slot("shine", "bell", "shine", bell_mesh("shine"), blend="additive")
    physics, order = [], 0
    for i in range(len(THREADS)):
        for j in range(N):
            physics.append(dict(name=f"t{i}_{j}", order=order, bone=f"t{i}_{j}", rotate=1, inertia=0.92 if j else 0.6, strength=(16 if j else 40) - j * 0.8, damping=0.90, gravity=1.6, mix=1))
            order += 1
    for i in range(len(FRILLS)):
        for j in range(M):
            physics.append(dict(name=f"f{i}_{j}", order=order, bone=f"f{i}_{j}", rotate=1, inertia=0.85 if j else 0.5, strength=(24 if j else 60) - j, damping=0.90, gravity=1.6, mix=1))
            order += 1
    T = 1.8                                                               # one beat: a quick squeeze, a slow opening
    squeeze = lambda t: ease(0, 0.42, t) * (1 - ease(0.42, 1.65, t))
    late = lambda t: ease(0.12, 0.55, t) * (1 - ease(0.55, 1.75, t))
    bones = {"bell": {"scale": pair(lambda t: 1 - 0.13 * squeeze(t), lambda t: 1 + 0.15 * squeeze(t), T)}, "crown": {"scale": pair(lambda t: 1 + 0.10 * squeeze(t), lambda t: 1 - 0.05 * squeeze(t), T)},
             "hem_l": {"translate": pair(lambda t: 44 * late(t), lambda t: -14 * late(t) + 8 * squeeze(t), T), "rotate": sampled(lambda t: 16 * late(t), T)},
             "hem_r": {"translate": pair(lambda t: -44 * late(t), lambda t: -14 * late(t) + 8 * squeeze(t), T), "rotate": sampled(lambda t: -16 * late(t), T)},
             "hem_m": {"translate": pair(lambda t: 0.0, lambda t: -16 * late(t), T)}}
    wave = lambda a, j, i: lambda t: a * math.sin(2 * math.pi * t / T - j * 0.75 + i * 1.9)
    for i in range(len(THREADS)):
        for j in range(1, N): bones[f"t{i}_{j}"] = {"rotate": sampled(wave(3.5 + 0.9 * j, j, i), T, rate=5)}
    for i in range(len(FRILLS)):
        for j in range(1, M): bones[f"f{i}_{j}"] = {"rotate": sampled(wave(4 + 1.0 * j, j, i + 3), T, rate=5)}
    return dict(skeleton=dict(hash="", spine="4.2.0", x=-170, y=-640, width=340, height=760, fps=30), bones=g.bones, slots=slots, physics=physics,
                skins=[{"name": "default", "attachments": base}], animations={"swim": {"bones": bones}})


def main():
    hull()
    eye()
    beam("thigh", THIGH, 21, 17, TEAL, 141, "thigh")
    beam("shin", SHIN, 20, 8, TEAL, 145, "shin")
    disc("hip", 31, BRASS, 155)
    disc("knee", 25, BRASS, 157)
    disc("ankle", 14, BRASS, 159)
    paw()
    extras()
    names = list(PARTS)
    os.makedirs(OUT, exist_ok=True)
    pages, nrm, alpha = mk.write_pages("walker", names, 512, [""])
    jelly_art()
    mk.write_pages("jelly", [n for n in PARTS if n not in names], 1024, [""])
    os.remove(os.path.join(OUT, "jelly_n.png"))
    for name, data in (("walker", walker()), ("jelly", jelly())):
        with open(os.path.join(OUT, name + ".json"), "w", newline="\n") as f:
            json.dump(data, f, separators=(",", ":"))
        print(name, len(data["bones"]), "bones", len(data["slots"]), "slots", len(data["physics"]), "physics", os.path.getsize(os.path.join(OUT, name + ".json")) // 1024, "KB")
    if len(sys.argv) > 2:
        L = np.array([-0.5, -0.6, 0.62])
        N = np.dstack([nrm[..., 0] * 2 - 1, nrm[..., 1] * 2 - 1])
        z = np.sqrt(np.clip(1 - (N ** 2).sum(-1), 0, 1))
        k = np.clip(N[..., 0] * L[0] + N[..., 1] * L[1] + z * L[2], 0, 1)[..., None]
        lit = pages[""] * (0.25 + 0.95 * k + 1.2 * nrm[..., 2:]) + 255 * k ** 30 * 0.25
        a = alpha[..., None]
        Image.fromarray(np.clip(lit * a + 90 * (1 - a), 0, 255).astype(np.uint8)).save(sys.argv[2])


if __name__ == "__main__":
    main()
