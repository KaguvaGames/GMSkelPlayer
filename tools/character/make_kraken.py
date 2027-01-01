"""Writes the kraken and the boat of the demo's first page: <name>.json (format 4.2), <name>.atlas, the pictures of each skin,
and <name>_n.png, which says how the surface leans (red, green) and where it glows (blue). Everything is drawn by code: no outside art.

Usage: python make_kraken.py <output folder> [preview.png]
"""
import json, math, os, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

OUT = sys.argv[1] if len(sys.argv) > 1 else "out"
SS = 2                                        # points of a picture for each unit of the scene: sharp close up
INK = np.array([16, 14, 34], float)
rng = np.random.default_rng(7)
PARTS = {}                                    # name -> dict of maps


def units(name):
    """Height and width of a picture in units."""
    h, w = PARTS[name]["alpha"].shape
    return h // SS, w // SS


# ---- drawing ------------------------------------------------------------------------------------------------------------------

def noise(h, w, cell, seed, octaves=3):
    r = np.random.default_rng(seed)
    out, amp, total = np.zeros((h, w)), 1.0, 0
    for _ in range(octaves):
        a = r.random((int(h / cell) + 4, int(w / cell) + 4))
        out += amp * nd.zoom(a, cell, order=3)[int(cell):int(cell) + h, int(cell):int(cell) + w]
        total += amp
        amp *= 0.5
        cell = max(2, cell / 2)
    return out / total


def space(w, h):
    """x to the right and y down, in final pixels, for a picture of w by h."""
    y, x = np.mgrid[0:h * SS, 0:w * SS]
    return (x + 0.5) / SS, (y + 0.5) / SS


def raster(w, h, draw):
    im = Image.new("L", (w * SS * 2, h * SS * 2))
    draw(ImageDraw.Draw(im), SS * 2)
    return np.asarray(im.resize((w * SS, h * SS), Image.LANCZOS), float) / 255


def curve(points, closed=True, n=14):
    """A smooth line through the points (Catmull-Rom)."""
    p = np.array(points, float)
    out, m = [], len(p)
    for i in range(m if closed else m - 1):
        g = (lambda k: p[k % m]) if closed else (lambda k: p[max(0, min(m - 1, k))])
        a, b, c, d = g(i - 1), g(i), g(i + 1), g(i + 2)
        for t in np.arange(n) / n:
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return [tuple(q) for q in out]


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def round_height(mask, depth):
    """A cushion: how high the surface stands over the paper, from the distance to the edge."""
    d = nd.distance_transform_edt(mask > 0.5) / SS
    t = np.clip(d / depth, 0, 1)
    return np.sqrt(1 - (1 - t) ** 2) * depth, d


def put(name, mask, height, tone, belly, glow=None, line=3.0, edge=None, fixed=None, power=1.0):
    """tone: 0 dark to 1 light skin; belly: 0 skin to 1 pale; fixed: own colours instead of the skin's."""
    d = nd.distance_transform_edt(mask > 0.5) / SS
    hh = nd.gaussian_filter(height, 1.2)
    gy, gx = np.gradient(hh, 1 / SS)
    gx, gy = gx * power, gy * power
    n = np.sqrt(gx * gx + gy * gy + 1)
    hollow = np.clip((nd.gaussian_filter(height, 9 * SS / 2) - height) / 9, 0, 1)      # dirt in the folds
    ink = 1 - smooth(line - 0.8, line + 0.8, d if edge is None else edge)
    small = lambda a: a.astype(np.float32)
    PARTS[name] = dict(alpha=small(mask), nx=small(-gx / n), ny=small(-gy / n), tone=small(np.clip(tone, 0, 1)), belly=small(np.clip(belly, 0, 1)),
                       shade=small(1 - 0.6 * hollow), ink=small(ink), glow=small(np.zeros_like(mask) if glow is None else np.clip(glow, 0, 1) * (1 - ink)),
                       own_light=fixed is not None and name != "maw", fixed=None if fixed is None else np.stack([small(fixed[..., i]) for i in range(3)], -1))


def tentacle(name, length, radius, seed):
    pad = 10
    w, h = length + 2 * pad, 2 * (radius + pad)
    x, y = space(w, h)
    u, cy = np.clip((x - pad) / length, 0, 1), h / 2
    r = radius * ((1 - u) ** 0.72 * 0.93 + 0.07)
    v = (y - cy) / r                                          # -1 the back, 1 the side of the suckers
    end = np.where(x < pad, 0, np.sqrt(np.clip(1 - (np.maximum(0, x - pad - length) / (radius * 0.07)) ** 2, 0, 1)))
    mask = np.clip((r * end - np.abs(y - cy)) * SS + 0.5, 0, 1) * (x > 1)
    height = np.sqrt(np.clip(1 - v * v, 0, 1)) * r
    rough = noise(*x.shape, 26, seed) - 0.5
    height += rough * 3 * (1 - np.abs(v)) + np.sin(x / 9 + rough * 7) * 0.7 * smooth(0.3, -0.5, v)
    belly = smooth(0.12, 0.34, v + rough * 0.25)
    tone = 0.42 + rough * 1.0 + 0.3 * smooth(0.0, -0.8, v) - 0.12 * u
    glow = np.zeros_like(x)
    # suckers: two rows, smaller towards the tip
    px, k = pad + radius * 0.55, 0
    while px < pad + length * 0.97:
        uu = (px - pad) / length
        rr = radius * ((1 - uu) ** 0.72 * 0.93 + 0.07)
        for row, (side, size) in enumerate(((0.36, 0.25), (0.78, 0.20))):
            ox = px + (rr * 0.33 if row else 0)
            s = rr * size
            q = np.hypot((x - ox) / s, (y - cy - rr * side) / (s * (0.95 - 0.35 * row)))
            if s > 1.2:
                height += np.where(q < 1.15, 0, 0) + s * 0.55 * np.exp(-((q - 0.78) / 0.24) ** 2) - s * 0.5 * np.exp(-(q / 0.5) ** 2)
                belly = np.maximum(belly, np.exp(-((q - 0.78) / 0.3) ** 2))
                tone -= 0.55 * np.exp(-(q / 0.55) ** 2)
        px += rr * 0.60
        k += 1
    # glowing spots on the back
    px = pad + radius * 1.2
    while px < pad + length * 0.95:
        rr = radius * ((1 - (px - pad) / length) ** 0.72 * 0.93 + 0.07)
        s = max(1.6, rr * 0.105)
        q = np.hypot(x - px, y - cy + rr * 0.42) / s
        glow += np.exp(-(q / 0.95) ** 4) + 0.30 * np.exp(-(q / 2.3) ** 2)
        q = np.hypot(x - px - rr * 0.42, y - cy + rr * 0.05) / (s * 0.55)
        glow += 0.8 * np.exp(-(q / 0.95) ** 4)
        px += rr * 0.95
    put(name, mask, height, tone, belly, glow, line=2.6)


HEAD_W, HEAD_H, WATER = 620, 640, 520         # the picture's row that lies on the water line
EYE = (122, 190)                              # from the middle, above the water


def head():
    w, h, cx = HEAD_W, HEAD_H, HEAD_W / 2
    side = [(226, -110), (238, -30), (232, 50), (214, 112), (236, 168), (250, 226), (243, 286), (216, 346), (172, 400), (118, 446), (62, 482)]
    up = lambda s: [(cx + s * a, WATER - b) for a, b in side]
    outline = curve(up(1) + [(cx + 4, WATER - 500)] + up(-1)[::-1])
    horns = []
    for s in (-1, 1):
        for a, b, lean, size in ((238, 262, 24, 46), (214, 338, 38, 52), (160, 404, 52, 50), (92, 462, 68, 42)):
            t = math.radians(lean)
            dx, dy = math.cos(t) * s, -math.sin(t)
            bx, by = cx + s * (a - 14), WATER - b + 6
            horns.append([(bx - dy * size * 0.34 * s, by + dx * size * 0.34 * s), (bx + dx * size + dy * 6 * s, by + dy * size - 6), (bx + dy * size * 0.34 * s, by - dx * size * 0.34 * s)])

    def draw(d, k):
        d.polygon([(a * k, b * k) for a, b in outline], fill=255)
        for t in horns:
            d.polygon([(a * k, b * k) for a, b in t], fill=255)
    mask = raster(w, h, draw)
    horn = nd.gaussian_filter(raster(w, h, lambda d, k: [d.polygon([(a * k, b * k) for a, b in t], fill=255) for t in horns]), 1.5) * (1 - raster(w, h, lambda d, k: d.polygon([(a * k, b * k) for a, b in outline], fill=255)))
    x, y = space(w, h)
    height, d = round_height(mask, 150)
    X, Y = x - cx, WATER - y                                  # from the middle, up
    rough, fine = noise(*x.shape, 60, 3) - 0.5, noise(*x.shape, 14, 4) - 0.5
    top = smooth(235, 330, Y)
    # long ridges that meet at the tip
    spread = X / np.maximum(20, 250 * np.sqrt(np.clip(1 - (np.maximum(0, Y - 200) / 310) ** 2, 0.004, 1)))
    ridge = np.abs(np.sin(np.arcsin(np.clip(spread, -1, 1)) * 3.5 + math.pi / 2))
    height += top * 19 * ridge ** 1.4 + rough * 13 + fine * 2.2
    # brows, the bridge of the nose, wrinkles round the mouth
    for s in (-1, 1):
        ax, ay = X * s - EYE[0], Y - EYE[1]
        t = math.radians(-20)
        bx, by = ax * math.cos(t) + ay * math.sin(t), -ax * math.sin(t) + ay * math.cos(t)
        height += 34 * np.exp(-((by - 62 + bx * bx / 500) / 21) ** 2 - (bx / 92) ** 4)
        height -= 26 * np.exp(-(np.hypot(ax / 74, ay / 62)) ** 4)
        height += 13 * np.exp(-((by + 66 - bx * bx / 420) / 13) ** 2 - (bx / 80) ** 4)
    height += 22 * np.exp(-(X / 34) ** 2) * smooth(95, 150, Y) * smooth(330, 240, Y)
    ring = np.hypot(X / 118, (Y - 52) / 84)
    height += 16 * np.exp(-((ring - 1.0) / 0.13) ** 2) + 9 * np.exp(-((ring - 1.36) / 0.09) ** 2) - 14 * np.exp(-(ring / 0.8) ** 6)
    belly = smooth(1.75, 1.0, ring + rough * 0.6) * 0.75
    tone = 0.36 + rough * 1.1 + fine * 0.35 + 0.22 * top * (ridge - 0.45)
    glow = np.zeros_like(x)
    r = np.random.default_rng(11)
    spots = []
    for s in (-1, 1):                                         # lines of lights along the ridges
        for lane, (n, a0) in enumerate(((9, 0.24), (9, 0.60), (7, 0.88))):
            for i in range(n):
                yy = 262 + i * (222 - lane * 26) / n
                half = 250 * math.sqrt(max(0.004, 1 - (max(0, yy - 200) / 310) ** 2))
                spots.append((s * half * a0, yy, 8.5 - i * 0.55 - lane * 0.9))
        for i in range(7):                                    # and round the mouth
            a = math.radians(-12 + i * 17)
            spots.append((s * math.cos(a) * 158, 52 + math.sin(a) * 118, 5.6))
    for a, b, s in spots:
        q = np.hypot(X - a, Y - b) / s
        glow += np.exp(-(q / 0.95) ** 4) + 0.26 * np.exp(-(q / 2.4) ** 2)
        height -= 5 * np.exp(-(q / 1.2) ** 4)
    for _ in range(46):                                       # barnacles
        s, yy = r.choice((-1, 1)), r.uniform(230, 470)
        a = s * r.uniform(0.45, 0.93) * 250 * math.sqrt(max(0.01, 1 - (max(0, yy - 200) / 310) ** 2))
        size = r.uniform(4, 11)
        q = np.hypot(X - a, Y - yy) / size
        height += size * 0.9 * np.exp(-((q - 0.75) / 0.3) ** 2) - size * 0.8 * np.exp(-(q / 0.42) ** 2)
        belly = np.maximum(belly, 0.8 * np.exp(-((q - 0.72) / 0.36) ** 2))
    # an old scar over one eye
    sx, sy = X - 150 - (Y - 250) * 0.35, Y
    cut = np.exp(-(sx / 4) ** 2) * smooth(222, 240, sy) * smooth(372, 340, sy)
    height -= 12 * cut
    belly = np.maximum(belly, 0.9 * np.exp(-(sx / 8) ** 2) * smooth(222, 240, sy) * smooth(372, 340, sy))
    belly = np.maximum(belly, horn * 0.95)
    put("head", mask, height, tone, belly, glow, line=3.6)


def fin():
    """The ear on the right side; it hangs on its left edge."""
    w, h = 210, 250
    line = curve([(6, 92), (54, 40), (120, 10), (196, 14), (178, 58), (202, 104), (166, 134), (172, 188), (118, 186), (72, 226), (34, 176)])
    mask = raster(w, h, lambda d, k: d.polygon([(a * k, b * k) for a, b in line], fill=255))
    x, y = space(w, h)
    height, _ = round_height(mask, 16)
    a = np.arctan2(y - 118, x + 16)
    bones = np.abs(np.sin(a * 5.2 + 0.4))
    rough = noise(*x.shape, 30, 21) - 0.5
    height += (1 - bones) ** 2 * 26 * smooth(0, 60, x) + rough * 6
    q = np.hypot(x + 16, y - 118)
    glow = 0.75 * (1 - bones) ** 5 * smooth(110, 200, q)
    put("fin", mask, height, 0.46 + rough * 0.8 - 0.15 * bones, 0.75 * bones * smooth(40, 130, q), glow, line=3.0)


def eyes():
    w, h = 124, 108
    x, y = space(w, h)
    X, Y = x - w / 2, y - h / 2
    q = np.hypot(X / 58, Y / 50)
    mask = np.clip((1 - q) * 50 * SS + 0.5, 0, 1)
    a = np.arctan2(Y, X)
    lines = 0.5 + 0.5 * np.sin(a * 46 + 3 * noise(*x.shape, 20, 31))
    iris = np.stack([255 - 60 * q, 214 - 150 * q ** 1.6, 70 - 50 * q], -1) * (0.80 + 0.28 * lines * smooth(0.25, 0.6, q))[..., None]
    iris = iris * (1 - 0.65 * smooth(0.74, 1.0, q))[..., None]
    put("eye", mask, np.sqrt(np.clip(1.02 - q * q, 0, 2)) * 44, q * 0, q * 0, 0.60 * smooth(0.95, 0.35, q), line=3.4, fixed=iris)
    w, h = 44, 92
    x, y = space(w, h)
    X, Y = x - w / 2, y - h / 2
    slit = np.abs(X) / (15 * np.sqrt(np.clip(1 - (Y / 42) ** 2, 1e-4, 1))) + 0 * Y
    mask = np.clip((1 - slit) * 14 * SS + 0.5, 0, 1) * (np.abs(Y) < 42)
    put("pupil", mask, x * 0, x * 0, x * 0, None, line=0, fixed=np.zeros(x.shape + (3,)) + np.array([10, 8, 20]))
    w, h = 30, 24
    x, y = space(w, h)
    q = np.hypot((x - 15) / 12, (y - 12) / 9)
    put("shine", np.clip((1 - q) * 9 * SS + 0.5, 0, 1), x * 0, x * 0, x * 0, x * 0 + 1, line=0, fixed=np.zeros(x.shape + (3,)) + 255)
    # lids: half domes of skin; the free edge is the dark one
    for name, w, h, flip in (("lid", 158, 98, 1), ("lid_low", 146, 60, -1)):
        x, y = space(w, h)
        X, Y = (x - w / 2) / (w / 2 - 4), (y if flip > 0 else h - y) / (h - 4)
        shape = np.sqrt(np.clip(1 - X * X, 0, 1))
        low = 0.80 + 0.17 * shape
        mask = np.clip((shape - (1 - Y) * 1.0) * 60 * SS + 0.5, 0, 1) * np.clip((low - Y) * h * SS + 0.5, 0, 1)
        rough = noise(*x.shape, 24, 41 + w) - 0.5
        dome = np.sqrt(np.clip(1.05 - X * X * 0.8 - (0.75 - Y) ** 2, 0, 2)) * 46
        put(name, mask, dome + 2.2 * np.sin(Y * 15 + rough * 2) * smooth(1, 0.4, np.abs(X)) + rough * 3, 0.46 + rough * 0.8, 0.12 + 0 * X, None, line=3.2)


def mouth():
    w, h = 210, 160
    x, y = space(w, h)
    X, Y = (x - w / 2) / 100, (y - h / 2) / 74
    q, a = np.hypot(X, Y), np.arctan2(Y, X)
    mask = np.clip((1 - q) * 74 * SS + 0.5, 0, 1)
    colour = np.zeros(x.shape + (3,)) + np.array([44, 10, 30.0])
    rings = 0.5 + 0.5 * np.cos(q * 26)
    colour += (rings * smooth(1.0, 0.5, q))[..., None] * np.array([110, 24, 40])
    height = rings * 9 - 30 * (1 - q)
    glow = 0.95 * smooth(0.52, 0.0, q)
    for n, r0, r1, turn in ((26, 0.97, 0.66, 0), (20, 0.70, 0.46, 0.5)):        # two rows of teeth
        k = ((a / (2 * math.pi) * n + turn) % 1 - 0.5) * 2
        t = np.clip((r0 - q) / (r0 - r1), 0, 1.0)
        tooth = np.clip((1 - t - np.abs(k) * 1.05) * 9 + 0.5, 0, 1) * (q < r0)
        colour = colour * (1 - tooth[..., None]) + tooth[..., None] * (np.array([250, 238, 206]) * (0.62 + 0.38 * t)[..., None])
        height += tooth * 12
        glow *= 1 - tooth
    put("maw", mask, height, x * 0, x * 0, glow, line=4, fixed=colour)
    for name, w, h, line in (("beak", 124, 96, [(6, 34), (30, 8), (62, 2), (94, 8), (118, 34), (104, 58), (80, 66), (68, 92), (58, 92), (46, 66), (20, 58)]),
                             ("beak_low", 104, 66, [(8, 30), (24, 12), (44, 20), (52, 6), (60, 20), (80, 12), (96, 30), (80, 54), (52, 62), (24, 54)])):
        line = curve(line)
        mask = raster(w, h, lambda d, k: d.polygon([(a * k, b * k) for a, b in line], fill=255))
        x, y = space(w, h)
        height, _ = round_height(mask, 30)
        rough = noise(*x.shape, 18, 51 + w) - 0.5
        height += np.sin(y * 0.5 + rough * 6) * 1.6
        k = smooth(0, h, y) if name == "beak" else smooth(h, 0, y)
        colour = np.array([92, 66, 62.0]) * (1 - k[..., None]) + np.array([244, 214, 160.0]) * k[..., None]
        put(name, mask, height, x * 0, x * 0, None, line=3.4, fixed=colour * (0.9 + rough[..., None] * 0.6))


def boat_parts():
    wood = lambda x, y, seed, a, b, step: (np.array(a, float) + (np.array(b, float) - a) * np.clip(0.5 + 1.3 * (noise(*x.shape, 40, seed) - 0.5) + 0.22 * np.sin(y * 1.1 + 5 * noise(*x.shape, 70, seed + 1)), 0, 1)[..., None]) * (1 - 0.72 * np.exp(-(((y % step) - step / 2) / 1.3) ** 2))[..., None]
    w, h = 420, 150
    line = curve([(4, 14), (46, 30), (150, 44), (270, 42), (352, 26), (404, 2), (416, 10), (392, 62), (352, 106), (290, 134), (120, 138), (52, 112), (20, 62)], n=10)
    mask = raster(w, h, lambda d, k: d.polygon([(a * k, b * k) for a, b in line], fill=255))
    x, y = space(w, h)
    height, d = round_height(mask, 60)
    sheer = np.interp(x[0], [4, 46, 150, 270, 352, 410], [14, 30, 44, 42, 26, 4])[None, :]
    below = y - sheer
    colour = wood(x, below, 61, (104, 58, 36), (160, 98, 58), 22)
    rail = smooth(15, 12, below)
    colour = colour * (1 - rail[..., None]) + rail[..., None] * np.array([222, 82, 64])
    trim = np.exp(-((below - 20) / 3.2) ** 4)
    colour = colour * (1 - trim[..., None]) + trim[..., None] * np.array([246, 206, 124])
    height += 9 * rail - 3 * np.exp(-(((below % 22) - 11) / 1.6) ** 2)
    put("hull", mask, height, x * 0, x * 0, None, line=3.4, fixed=colour)
    w, h = 26, 340
    x, y = space(w, h)
    mask = np.clip((9 - 2.5 * (1 - y / h) - np.abs(x - 13)) * SS + 0.5, 0, 1) * (y > 2)
    put("mast", mask, np.sqrt(np.clip(81 - (x - 13) ** 2, 0, 99)), x * 0, x * 0, None, line=2.6, fixed=wood(x, x * 3, 63, (96, 58, 40), (150, 98, 60), 400))
    w, h = 250, 240
    line = curve([(6, 8), (110, 4), (238, 10), (246, 100), (238, 196), (212, 214), (190, 198), (160, 226), (128, 208), (92, 232), (62, 210), (26, 226), (8, 200), (2, 100)], n=8)
    hole = curve([(170, 150), (184, 138), (196, 156), (186, 176), (174, 170)], n=6)
    mask = raster(w, h, lambda d, k: (d.polygon([(a * k, b * k) for a, b in line], fill=255), d.polygon([(a * k, b * k) for a, b in hole], fill=0)))
    x, y = space(w, h)
    height = 26 * np.sin(np.clip(x / w, 0, 1) * math.pi) + 10 * np.sin(y / h * math.pi) + 5 * np.sin(x / 13 + 3 * noise(*x.shape, 60, 65))
    stripe = (np.sin(x / w * math.pi * 7) > 0).astype(float)
    colour = np.array([244, 230, 200.0]) * (1 - stripe[..., None]) + stripe[..., None] * np.array([214, 70, 62])
    # the K, in cubes
    for j, row in enumerate(("X..X", "X.X.", "XX..", "X.X.", "X..X")):
        for i, c in enumerate(row):
            if c == "X":
                q = np.maximum(np.abs(x - 78 - i * 27), np.abs(y - 58 - j * 27))
                t = np.clip((12.6 - q) * SS + 0.5, 0, 1)[..., None]
                colour = colour * (1 - t) + t * np.array([40, 34, 60])
    colour *= (0.86 + 0.26 * noise(*x.shape, 30, 66))[..., None]
    put("sail", mask, height, x * 0, x * 0, None, line=3.0, fixed=colour)
    w, h = 130, 44
    line = [(2, 6), (128, 4), (96, 22), (126, 40), (2, 38)]
    mask = raster(w, h, lambda d, k: d.polygon([(a * k, b * k) for a, b in line], fill=255))
    x, y = space(w, h)
    put("flag", mask, 6 * np.sin(x / 12), x * 0, x * 0, None, line=2.6, fixed=np.zeros(x.shape + (3,)) + np.array([250, 190, 84]))
    w, h = 44, 66
    x, y = space(w, h)
    box = np.maximum(np.abs(x - 22) - 12, np.abs(y - 38) - 17)
    cap = np.maximum(np.abs(x - 22) - 17 + np.maximum(0, 21 - y) * 0.9, np.abs(y - 15) - 7)
    foot = np.maximum(np.abs(x - 22) - 16, np.abs(y - 58) - 4)
    hook = np.abs(np.hypot(x - 22, y - 6) - 4) - 1.5
    mask = np.clip(0.5 - np.minimum.reduce([box, cap, foot, hook]) * SS, 0, 1)
    lit = np.clip(0.5 - (box + 3) * SS, 0, 1)
    colour = np.array([54, 44, 62.0]) * (1 - lit[..., None]) + lit[..., None] * np.array([255, 214, 120])
    bar = np.exp(-((x - 22) / 1.6) ** 4) * lit
    put("lamp", mask, x * 0, x * 0, x * 0, lit * (1 - bar), line=1.6, fixed=colour * (1 - 0.8 * bar)[..., None])


SKINS = {   # skin dark, middle, light, pale side, light of the spots
    "abyss": ((10, 36, 70), (22, 104, 128), (74, 190, 172), (255, 150, 128), (110, 255, 240)),
    "magma": ((70, 10, 18), (206, 44, 26), (255, 122, 44), (255, 190, 92), (255, 190, 60)),
    "pearl": ((58, 50, 122), (122, 116, 186), (184, 184, 228), (236, 186, 210), (196, 110, 255)),
}


def painted(p, skin):
    dark, mid, light, pale, lights = (np.array(c, float) for c in SKINS.get(skin) or SKINS["abyss"])
    t = p["tone"][..., None]
    c = np.where(t < 0.5, dark + (mid - dark) * t * 2, mid + (light - mid) * (t * 2 - 1))
    c = c + (pale - c) * p["belly"][..., None]
    if p["fixed"] is not None:
        c = p["fixed"]
        if skin == "pearl" and c.shape[:2] == (108 * SS, 124 * SS): c = c[..., [2, 1, 0]]       # violet eyes
    c = c * p["shade"][..., None]
    if p["own_light"] is False: c = c + (lights - c) * smooth(0.12, 0.55, p["glow"])[..., None]
    return np.clip(c + (INK - c) * p["ink"][..., None], 0, 255)


def pack(names, width):
    """Largest first, each as high up as it fits."""
    rects, bottom = {}, 0
    for n in sorted(names, key=lambda n: (-PARTS[n]["alpha"].size, n)):
        h, w = units(n)
        xs = sorted({2} | {r[0] + r[2] + 2 for r in rects.values()})
        ys = sorted({2} | {r[1] + r[3] + 2 for r in rects.values()})
        free = lambda x, y: x + w + 2 <= width and all(x + w + 2 <= r[0] or r[0] + r[2] + 2 <= x or y + h + 2 <= r[1] or r[1] + r[3] + 2 <= y for r in rects.values())
        x, y = next((x, y) for y in ys for x in xs if free(x, y))
        rects[n] = (x, y, w, h)
        bottom = max(bottom, y + h + 2)
    height = 1
    while height < bottom:
        height *= 2
    return rects, height


def spread(page, alpha):
    """The colour of the nearest solid point goes into the empty ones: no dark halo."""
    i = nd.distance_transform_edt(alpha < 0.5, return_distances=False, return_indices=True)
    return page[i[0], i[1]]


def write_pages(file, names, width, skins):
    rects, height = pack(names, width)
    rects, width, height = {n: tuple(v * SS for v in r) for n, r in rects.items()}, width * SS, height * SS
    alpha, nrm = np.zeros((height, width)), np.zeros((height, width, 3))
    nrm[..., :2] = 0.5
    pages = {s: np.zeros((height, width, 3)) for s in skins}
    for n, (x, y, w, h) in rects.items():
        p = PARTS[n]
        s = np.s_[y:y + h, x:x + w]
        alpha[s] = p["alpha"]
        nrm[s] = np.stack([p["nx"] * 0.5 + 0.5, p["ny"] * 0.5 + 0.5, p["glow"]], -1)
        for k in skins:
            pages[k][s] = painted(p, k)
    a = np.clip(alpha * 255, 0, 255)
    for k in skins:
        im = np.dstack([spread(pages[k], alpha), a]).round().astype(np.uint8)
        Image.fromarray(im, "RGBA").save(os.path.join(OUT, f"{file}_{k}.png" if len(skins) > 1 else f"{file}.png"), optimize=True)
    glow = nrm[..., 2].copy()
    nrm = spread(nrm, alpha)
    nrm[..., 2] = glow
    Image.fromarray((np.clip(nrm, 0, 1) * 255).round().astype(np.uint8), "RGB").save(os.path.join(OUT, f"{file}_n.png"), optimize=True)
    with open(os.path.join(OUT, f"{file}.atlas"), "w", newline="\n") as f:
        for i, k in enumerate(skins):
            f.write(("\n" if i else "") + (f"{file}_{k}.png" if len(skins) > 1 else f"{file}.png") + f"\nsize: {width}, {height}\nfilter: Linear, Linear\n")
            for n, r in sorted(rects.items()):
                f.write((f"{k}/{n}" if len(skins) > 1 else n) + f"\nbounds: {r[0]}, {r[1]}, {r[2]}, {r[3]}\n")
    print(file, width, height, "pictures", len(rects))
    return pages, nrm, alpha


# ---- skeleton -----------------------------------------------------------------------------------------------------------------

class Rig:
    def __init__(self):
        self.bones, self.index, self.world = [], {}, []

    def bone(self, name, parent=None, x=0, y=0, rotation=0, length=0, sx=1, sy=1):
        b = dict(name=name)
        for k, v, d in (("parent", parent, None), ("x", x, 0), ("y", y, 0), ("rotation", rotation, 0), ("length", length, 0), ("scaleX", sx, 1), ("scaleY", sy, 1)):
            if v != d: b[k] = round(v, 3) if isinstance(v, float) else v
        r = math.radians(rotation)
        m = np.array([[math.cos(r) * sx, -math.sin(r) * sy, x], [math.sin(r) * sx, math.cos(r) * sy, y], [0, 0, 1]])
        self.index[name] = len(self.bones)
        self.bones.append(b)
        self.world.append(self.world[self.index[parent]] @ m if parent else m)

    def mesh(self, cols, rows, place, weigh, picture):
        """place(u, v) -> point in the space of the skeleton, weigh(u, v) -> {bone: weight}. The points of the edge come first."""
        inv = [np.linalg.inv(m) for m in self.world]
        edge = [(i, 0) for i in range(cols)] + [(cols, j) for j in range(rows)] + [(i, rows) for i in range(cols, 0, -1)] + [(0, j) for j in range(rows, 0, -1)]
        order = edge + [(i, j) for j in range(1, rows) for i in range(1, cols)]
        at = {p: k for k, p in enumerate(order)}
        uvs, verts, tris = [], [], []
        for i, j in order:
            u, v = i / cols, j / rows
            uvs += [round(u, 5), round(v, 5)]
            ws = {b: w for b, w in weigh(u, v).items() if w > 0.002}
            total = sum(ws.values())
            verts.append(len(ws))
            p = np.array([*place(u, v), 1.0])
            for b, w in ws.items():
                q = inv[self.index[b]] @ p
                verts += [self.index[b], round(q[0], 3), round(q[1], 3), round(w / total, 4)]
        for j in range(rows):
            for i in range(cols):
                a, b, c, d = at[i, j], at[i + 1, j], at[i + 1, j + 1], at[i, j + 1]
                tris += [a, b, c, a, c, d]
        h, w = units(picture)
        return dict(type="mesh", uvs=uvs, triangles=tris, vertices=verts, hull=len(edge), width=w, height=h)


def region(n, **more):
    h, w = units(n)
    return {**more, "width": w, "height": h}


def sampled(f, length, field="value", rate=10, zero=0.0):
    """Keys on a function of time, with curves that have its slope."""
    n = max(1, round(length * rate))
    e = 1e-3
    out = []
    for i in range(n + 1):
        t = length * i / n
        k = {"time": round(t, 4)} if i else {}
        k[field] = round(f(t), 3)
        if i < n:
            t2 = length * (i + 1) / n
            d = (t2 - t) / 3
            k["curve"] = [round(v, 4) for v in (t + d, f(t) + (f(t + e) - f(t)) / e * d, t2 - d, f(t2) - (f(t2) - f(t2 - e)) / e * d)]
        out.append(k)
    return out


def pair(fx, fy, length, rate=10):
    a, b = sampled(fx, length, "x", rate), sampled(fy, length, "y", rate)
    for p, q in zip(a, b):
        p["y"] = q["y"]
        if "curve" in p: p["curve"] = p["curve"] + q["curve"]
    return a


ease = lambda a, b, t: float(smooth(a, b, t))
JOINTS = 14
LONG = 940
# name, side (-1 left), foot on the water line, size, lean, turn of the wave, picture
ARMS = [("back1", -1, -235, 0.80, 10, 0.0, "arm_b"), ("back2", 1, 250, 0.84, 12, 1.7, "arm_a"), ("back3", 1, 60, 0.70, -4, 3.1, "arm_b"),
        ("far_l", -1, -430, 0.86, 26, 2.2, "arm_a"), ("far_r", 1, 440, 0.90, 26, 4.0, "arm_b"),
        ("near_l", -1, -300, 1.0, 15, 5.1, "arm_b"), ("near_r", 1, 320, 1.0, 13, 0.9, "arm_a"), ("mid_r", 1, 150, 0.72, 34, 2.9, "arm_b"), ("mid_l", -1, -150, 0.72, 34, 4.6, "arm_a")]


def arm_shape(i, j, t, period=4.0):
    """How much joint j of arm i is bent, in the calm loop."""
    k = j / (JOINTS - 1)
    base = -4.5 * math.exp(-((j - 3) / 2.2) ** 2) + 4.0 * smooth(0.3, 0.6, k) + (19 + 3 * math.sin(i * 2.1)) * smooth(0.55, 1.0, k)
    wave = (2.2 + 4.6 * k) * math.sin(2 * math.pi * t / period - 0.52 * j + ARMS[i][5])
    return float(base + wave)


def kraken():
    g = Rig()
    g.bone("root")
    g.bone("body", "root")
    g.bone("neck", "body", y=10, rotation=90, length=150)
    g.bone("skull", "neck", x=150, length=170)
    g.bone("crown", "skull", x=170, length=170)
    for s, n in ((-1, "l"), (1, "r")):
        g.bone(f"ear_{n}", "skull", x=66, y=-s * 214, rotation=-90 * s, length=190, sy=float(s))
        g.bone(f"eye_{n}", "skull", x=EYE[1] - 160, y=-s * EYE[0], rotation=-90, sx=1.1, sy=1.1)
        g.bone(f"look_{n}", f"eye_{n}")
        g.bone(f"lid_{n}", f"eye_{n}", x=s * 3, y=50, rotation=s * 17)
        g.bone(f"low_{n}", f"eye_{n}", x=0, y=-52, rotation=s * 5)
    g.bone("maw", "neck", x=44, rotation=-90)
    g.bone("jaw_up", "neck", x=64, rotation=-90, sx=1.42, sy=1.42)
    g.bone("jaw_low", "neck", x=20, rotation=-90, sx=1.42, sy=1.42)
    step = LONG / JOINTS
    for name, s, foot, size, lean, _, _ in ARMS:
        g.bone(f"{name}_foot", "body", x=foot, y=-70)
        for j in range(JOINTS):
            if j == 0: g.bone(f"{name}_0", f"{name}_foot", rotation=90 - s * lean, length=round(step, 2), sx=size, sy=size * s)
            else: g.bone(f"{name}_{j}", f"{name}_{j - 1}", x=round(step, 3), length=round(step, 2))
    slots, base = [], {}

    def slot(name, bone, attachment):
        slots.append(dict(name=name, bone=bone, attachment=attachment[0]))
        base[name] = attachment

    def arm(i):
        name, s, *_, picture = ARMS[i]
        m0 = g.world[g.index[f"{name}_0"]]
        h, w = units(picture)

        def place(u, v):
            p = m0 @ np.array([u * w - 10, (v - 0.5) * h, 1])
            return p[0], p[1]

        def weigh(u, v):
            q = (u * w - 10) / step
            j = int(min(JOINTS - 1, max(0, q)))
            f, out = q - j, {}
            if f < 0.5 and j > 0: b = float(smooth(-0.5, 0.5, f)); out = {f"{name}_{j - 1}": 1 - b, f"{name}_{j}": b}
            elif f >= 0.5 and j < JOINTS - 1: b = float(smooth(0.5, 1.5, f)); out = {f"{name}_{j}": 1 - b, f"{name}_{j + 1}": b}
            else: out = {f"{name}_{j}": 1}
            return out
        slot(name, f"{name}_0", (picture, g.mesh(34, 2, place, weigh, picture)))
    for i in range(3): arm(i)
    for n in "lr": slot(f"ear_{n}", f"ear_{n}", ("fin", region("fin", x=96, y=6)))
    top = lambda v: WATER - v * HEAD_H

    def head_weigh(u, v):
        y = top(v)
        a, b, c = smooth(-60, 90, y), smooth(110, 230, y), smooth(270, 420, y)
        return {"body": 1 - a, "neck": a * (1 - b), "skull": a * b * (1 - c), "crown": a * b * c}
    slot("head", "body", ("head", g.mesh(8, 12, lambda u, v: ((u - 0.5) * HEAD_W, top(v)), head_weigh, "head")))
    slot("maw", "maw", ("maw", region("maw")))
    slot("beak_low", "jaw_low", ("beak_low", region("beak_low", y=-6)))
    slot("beak", "jaw_up", ("beak", region("beak", y=2)))
    for s, n in ((-1, "l"), (1, "r")):
        slot(f"eye_{n}", f"eye_{n}", ("eye", region("eye")))
        slot(f"pupil_{n}", f"look_{n}", ("pupil", region("pupil")))
        slot(f"shine_{n}", f"eye_{n}", ("shine", region("shine", x=-20, y=22)))
        slot(f"low_{n}", f"low_{n}", ("lid_low", region("lid_low", y=20)))
        slot(f"lid_{n}", f"lid_{n}", ("lid", region("lid", y=-33)))
    for i in range(3, len(ARMS)): arm(i)
    slots += [dict(name="box_head", bone="skull", attachment="box_head"), dict(name="box_crown", bone="crown", attachment="box_crown")]
    skins = [{"name": "default", "attachments": {
        "box_head": {"box_head": dict(type="boundingbox", vertexCount=6, vertices=[-170, -230, 40, -245, 150, -200, 150, 200, 40, 245, -170, 230])},
        "box_crown": {"box_crown": dict(type="boundingbox", vertexCount=4, vertices=[-20, -200, 170, -30, 170, 30, -20, 200])}}}]
    first = next(iter(SKINS))
    for skin in SKINS:
        a = {}
        for name, (picture, data) in base.items():
            if data.get("type") == "mesh" and skin != first:      # the same mesh with another picture
                data = dict(type="linkedmesh", skin=first, parent=picture, width=data["width"], height=data["height"])
            a[name] = {picture: {**data, "path": f"{skin}/{picture}"}}
        skins.append({"name": skin, "attachments": a})

    # ---- animations: functions of time, written down as keys
    A = {}
    turn = lambda f, d, rate=10: {"rotate": sampled(f, d, rate=rate)}
    T = 4.0
    wave = lambda a, turns, shift: lambda t: a * math.sin(2 * math.pi * (t / T * turns + shift))
    lids = lambda f, d: {f"lid_{n}": {"scale": pair(lambda t: 1.0, f, d, 15)} for n in "lr"}
    HALF = 0.45                                                      # the angry eye
    mouth_at = lambda f, d: {"maw": {"scale": pair(lambda t: 0.80 + 0.40 * f(t), lambda t: 0.46 + 0.74 * f(t), d)},
                             "jaw_up": {"translate": pair(lambda t: 62 * f(t), lambda t: 0.0, d)}, "jaw_low": {"translate": pair(lambda t: -54 * f(t), lambda t: 0.0, d)}}
    calm = {"body": {"translate": pair(wave(5, 1, 0.1), wave(9, 1, 0), T)}, "neck": turn(wave(1.6, 1, 0.15), T), "skull": turn(wave(2.0, 1, 0.0), T), "crown": turn(wave(2.6, 1, 0.8), T),
            "ear_l": turn(wave(9, 2, 0.1), T), "ear_r": turn(wave(9, 2, 0.6), T), **lids(lambda t: HALF, T), **mouth_at(lambda t: 0.10 + 0.05 * math.sin(math.pi * t), T)}
    for i, (name, *_) in enumerate(ARMS):
        for j in range(1, JOINTS): calm[f"{name}_{j}"] = turn(lambda t, i=i, j=j: arm_shape(i, j, t), T, 6 if j < 6 else 8)
    A["calm"] = {"bones": calm}

    def arms(d, f):
        """f(i, j, t, calm bend) -> bend."""
        return {f"{ARMS[i][0]}_{j}": turn(lambda t, i=i, j=j: f(i, j, t, arm_shape(i, j, t)), d, 10) for i in range(len(ARMS)) for j in range(1, JOINTS)}

    def lift(d, f):
        return {f"{a[0]}_foot": {"translate": pair(lambda t: 0.0, lambda t, i=i: f(i, t), d)} for i, a in enumerate(ARMS)}
    # out of the water: first the tips, one after the other, then the head
    start = [0.9, 1.15, 1.4, 0.35, 0.6, 0.0, 0.2, 1.3, 1.45]
    D = 4.0
    up = lambda i, t: ease(start[i], start[i] + 1.9, t)
    body_up = lambda t: ease(1.3, 3.3, t) + 0.05 * math.sin(math.pi * ease(3.0, 3.9, t))
    tight = lambda i, j: 3.0 if j < 4 else 27.0
    A["rise"] = {"bones": {**arms(D, lambda i, j, t, c: c + (tight(i, j) - c) * (1 - ease(start[i] + 0.7, start[i] + 2.5, t))),
                           **lift(D, lambda i, t: -760 * (1 - up(i, t)) + 640 * (1 - body_up(t))),
                           "body": {"translate": pair(lambda t: wave(5, 1, 0.1)(t), lambda t: -640 * (1 - body_up(t)) + wave(9, 1, 0)(t), D)},
                           "neck": turn(wave(1.6, 1, 0.15), D), "skull": turn(wave(2.0, 1, 0), D), "crown": turn(wave(2.6, 1, 0.8), D),
                           **lids(lambda t: 1.12 + (HALF - 1.12) * ease(3.0, 3.35, t), D), **mouth_at(lambda t: 0.10, D)}}
    A["sink"] = {"bones": {**arms(2.6, lambda i, j, t, c: c + (tight(i, j) * 0.8 - c) * ease(0.2, 1.6, t)),
                           **lift(2.6, lambda i, t: -800 * ease(0.3 + start[i] * 0.35, 2.3, t) + 660 * ease(0.2, 2.0, t)),
                           "body": {"translate": pair(lambda t: 0.0, lambda t: -660 * ease(0.2, 2.0, t), 2.6)}, **lids(lambda t: HALF + 0.67 * ease(0.1, 0.5, t), 2.6), **mouth_at(lambda t: 0.1, 2.6)}}
    # the roar: arms thrown up and out, everything shakes
    D = 2.4
    hold = lambda t: ease(0.15, 0.55, t) * (1 - ease(1.7, 2.35, t))
    shake = lambda t: math.sin(t * 41) * hold(t)
    A["roar"] = {"bones": {**arms(D, lambda i, j, t, c: c + (((-3.4 if j < 9 else 9.0) + 1.5 * math.sin(t * 24 - j)) - c) * hold(t)),
                           "body": {"translate": pair(lambda t: 3 * shake(t), lambda t: -16 * ease(0, 0.18, t) * (1 - ease(0.18, 0.4, t)) + 42 * hold(t), D, 20)},
                           "neck": {"rotate": sampled(lambda t: 1.6 * shake(t), D, rate=20), "scale": pair(lambda t: 1 + 0.07 * hold(t), lambda t: 1 + 0.05 * hold(t), D)},
                           "skull": turn(lambda t: -4 * hold(t) + 1.2 * shake(t), D, 20), "crown": turn(lambda t: 6 * hold(t), D),
                           "ear_l": turn(lambda t: 34 * hold(t), D), "ear_r": turn(lambda t: 34 * hold(t), D),
                           **lids(lambda t: HALF - 0.27 * hold(t), D), **mouth_at(lambda t: 0.1 + 1.0 * hold(t) + 0.08 * shake(t), D)},
                 "events": [{"time": 0.3, "name": "roar"}]}
    # one arm winds up and comes down over its side
    for name in ("near_l", "near_r"):
        i = [a[0] for a in ARMS].index(name)
        D = 3.2

        def bend(i, j, t, c):
            k = j / (JOINTS - 1)
            back, down = ease(0.0, 0.7, t) * (1 - ease(0.72, 1.0, t)), ease(0.70 + 0.06 * k, 0.98 + 0.10 * k, t) * (1 - ease(2.15, 3.15, t))
            v = c + ((10.5 if j < 8 else 15) - c) * back
            return v + ((-12.4 if j > 1 else -9) - v) * down
        A[f"slam_{name[-1]}"] = {"bones": {f"{name}_{j}": turn(lambda t, j=j: bend(i, j, t, arm_shape(i, j, t)), D, 14) for j in range(1, JOINTS)}, "events": [{"time": 1.16, "name": "slam", "string": name}],
                                 # a blow is stiff: the physics comes back when the arm is up again
                                 "physics": {f"{name}_{j}": {"mix": [{"time": 0, "value": 0.75}, {"time": 0.6, "value": 0.12}, {"time": 1.5, "value": 0.12}, {"time": 2.4, "value": 0.75}]} for j in range(6, JOINTS)}}
    blink = lambda t: HALF + 0.67 * ease(0, 0.09, t) * (1 - ease(0.14, 0.30, t))
    A["blink"] = {"bones": {f"lid_{n}": {"scale": pair(lambda t: 1.0, blink, 0.3, 30)} for n in "lr"}}
    ouch = lambda t: ease(0, 0.07, t) * (1 - ease(0.25, 0.8, t))
    A["hurt"] = {"bones": {**{f"lid_{n}": {"scale": pair(lambda t: 1.0, lambda t: HALF + 0.67 * ouch(t), 0.8, 15)} for n in "lr"}, "neck": turn(lambda t: -5 * ouch(t), 0.8, 15), "skull": turn(lambda t: -9 * ouch(t), 0.8, 15),
                           **mouth_at(lambda t: 0.1 + 0.6 * ouch(t), 0.8)}}
    # ---- physics: the outer half of each arm, the ears and the tip of the head trail behind every movement
    order, physics = 0, []
    for a in ARMS:
        for j in range(6, JOINTS):
            physics.append(dict(name=f"{a[0]}_{j}", order=order, bone=f"{a[0]}_{j}", rotate=1, inertia=0.55, strength=70 - 3 * (j - 6), damping=0.80, mix=0.75))
            order += 1
    for b, k in (("ear_l", 120), ("ear_r", 120), ("crown", 150)):
        physics.append(dict(name=b, order=order, bone=b, rotate=1, inertia=0.5, strength=k, damping=0.82, mix=0.8))
        order += 1
    return dict(skeleton=dict(hash="", spine="4.2.0", x=-520, y=-120, width=1040, height=1000, fps=30), bones=g.bones, slots=slots, physics=physics, skins=skins, events={"roar": {}, "slam": {}}, animations=A)


def boat():
    g = Rig()
    g.bone("root")
    g.bone("hull", "root")
    g.bone("deck", "hull", x=-92, y=14)
    g.bone("mast", "hull", x=66, y=-4, rotation=90, length=320)
    for i in range(4): g.bone(f"sail{i + 1}", "mast" if i == 0 else f"sail{i}", x=292 if i == 0 else 56, y=0, rotation=180 if i == 0 else 0, length=56)
    for i in range(4): g.bone(f"flag{i + 1}", "mast" if i == 0 else f"flag{i}", x=326 if i == 0 else 30, y=0 if i else -4, rotation=-90 if i == 0 else 0, length=30)
    g.bone("pole", "hull", x=182, y=46)
    g.bone("lamp", "pole", rotation=-90, length=50)
    m = g.world[g.index["sail1"]]

    def chain(prefix, step, n, along):
        def weigh(u, v):
            q = along(u, v) / step
            j = int(min(n - 1, max(0, q)))
            f = q - j
            if f < 0.5 and j > 0: b = float(smooth(-0.5, 0.5, f)); return {f"{prefix}{j}": 1 - b, f"{prefix}{j + 1}": b}
            if f >= 0.5 and j < n - 1: b = float(smooth(0.5, 1.5, f)); return {f"{prefix}{j + 1}": 1 - b, f"{prefix}{j + 2}": b}
            return {f"{prefix}{j + 1}": 1}
        return weigh
    top, fx = m[1, 2], g.world[g.index["flag1"]]
    sail = g.mesh(5, 8, lambda u, v: (m[0, 2] + (u - 0.5) * 214, top + 6 - v * 240), chain("sail", 56, 4, lambda u, v: v * 240 - 6), "sail")
    flag = g.mesh(8, 1, lambda u, v: (fx[0, 2] + u * 130, fx[1, 2] + (0.5 - v) * 44), chain("flag", 30, 4, lambda u, v: u * 130), "flag")
    slots = [dict(name="mast", bone="mast", attachment="mast"), dict(name="flag", bone="flag1", attachment="flag"), dict(name="sail", bone="sail1", attachment="sail"),
             dict(name="hull", bone="hull", attachment="hull"), dict(name="lamp", bone="lamp", attachment="lamp")]
    skins = [{"name": "default", "attachments": {}}, {"name": "rig", "attachments": {"mast": {"mast": region("mast", x=160, rotation=-90)}, "sail": {"sail": sail}, "flag": {"flag": flag}}},
             {"name": "hull", "attachments": {"hull": {"hull": region("hull", y=-28)}, "lamp": {"lamp": region("lamp", x=28, rotation=90)}}}]
    phys = [dict(name=f"sail{i}", order=i - 1, bone=f"sail{i}", rotate=1, inertia=0.6, strength=50, damping=0.86, wind=-5, gravity=4) for i in range(1, 5)]
    phys += [dict(name=f"flag{i}", order=3 + i, bone=f"flag{i}", rotate=1, inertia=0.7, strength=36, damping=0.88, wind=9, gravity=5) for i in range(1, 5)]
    phys += [dict(name="lamp", order=8, bone="lamp", rotate=1, inertia=0.9, strength=30, damping=0.93, gravity=6)]
    T = 3.0
    s = lambda a, n, p: lambda t: a * math.sin(2 * math.pi * (t * n / T + p))
    anim = {"sail": {"bones": {**{f"sail{i}": {"rotate": sampled(s(1.6 + 0.6 * i, 1, -0.12 * i), T)} for i in range(1, 5)}, **{f"flag{i}": {"rotate": sampled(s(9 + 3 * i, 3, -0.2 * i), T, rate=16)} for i in range(1, 5)}}}}
    return dict(skeleton=dict(hash="", spine="4.2.0", x=-210, y=-110, width=420, height=480, fps=30), bones=g.bones, slots=slots, physics=phys, skins=skins, animations=anim)


def main():
    tentacle("arm_a", LONG, 62, 5)
    tentacle("arm_b", LONG, 58, 9)
    head()
    fin()
    eyes()
    mouth()
    body = [n for n in PARTS]
    boat_parts()
    os.makedirs(OUT, exist_ok=True)
    pages, nrm, alpha = write_pages("kraken", body, 1024, list(SKINS))
    write_pages("boat", [n for n in PARTS if n not in body], 1024, [""])
    for name, data in (("kraken", kraken()), ("boat", boat())):
        with open(os.path.join(OUT, name + ".json"), "w", newline="\n") as f:
            json.dump(data, f, separators=(",", ":"))
        points = sum(len(a["uvs"]) // 2 for s in data["skins"] for t in s["attachments"].values() for a in t.values() if a.get("type") == "mesh")
        print(name, len(data["bones"]), "bones", len(data["slots"]), "slots", len(data["physics"]), "physics", points, "mesh points", os.path.getsize(os.path.join(OUT, name + ".json")) // 1024, "KB")
    if len(sys.argv) > 2:                         # the three skins, lit from the top left
        L = np.array([-0.5, -0.6, 0.62])
        N = np.dstack([nrm[..., 0] * 2 - 1, nrm[..., 1] * 2 - 1])
        z = np.sqrt(np.clip(1 - (N ** 2).sum(-1), 0, 1))
        k = np.clip(N[..., 0] * L[0] + N[..., 1] * L[1] + z * L[2], 0, 1)[..., None]
        lit = [pages[s] * (0.25 + 0.95 * k + 1.2 * nrm[..., 2:]) + 255 * k ** 30 * 0.25 for s in SKINS]
        a = alpha[..., None]
        Image.fromarray(np.clip(np.hstack([c * a + 26 * (1 - a) for c in lit]), 0, 255).astype(np.uint8)).save(sys.argv[2])


if __name__ == "__main__":
    main()
