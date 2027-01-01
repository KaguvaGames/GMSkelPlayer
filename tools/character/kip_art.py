"""Kip's pictures, drawn by code. Our own work: no outside art is used."""
import math, os
from PIL import Image, ImageDraw, ImageFilter, ImageChops

S = 8 if os.environ.get("KIP_BIG") else 4            # drawn at 8x or 4x, then made 4 times smaller
K = S // 4                # points of a picture for each unit
INK = (43, 38, 66, 255)   # outline
LINE = 3.2                # outline width in pixels
SKIN = (255, 205, 168, 255)
HAIR = (122, 62, 44, 255)
ARM, FORE, THIGH, SHIN = 33, 30, 46, 44
TORSO_W, TORSO_H = 66, 92
OUTFITS = {
    "explorer": dict(body=(86, 168, 110, 255), trim=(246, 214, 120, 255), leg=(150, 112, 78, 255), boot=(98, 66, 52, 255), sleeve=0.62),
    "knight": dict(body=(150, 166, 192, 255), trim=(224, 84, 84, 255), leg=(104, 118, 150, 255), boot=(70, 80, 108, 255), sleeve=1.0),
    "pajama": dict(body=(118, 146, 226, 255), trim=(250, 246, 226, 255), leg=(118, 146, 226, 255), boot=(250, 150, 170, 255), sleeve=1.0),
}
PARTS = {}                # name -> (picture, x, y, rotation) in the bone's space (Y up)


def canvas(w, h):
    return Image.new("RGBA", (int(w * S), int(h * S)), (0, 0, 0, 0))


def finish(im):
    """Smaller, with the colour of the edge carried into the transparent pixels (no dark halo)."""
    w, h = im.width * K // S, im.height * K // S
    r, g, b, a = im.split()
    px = Image.merge("RGBA", [ImageChops.multiply(c, a) for c in (r, g, b)] + [a]).resize((w, h), Image.LANCZOS).load()
    out = Image.new("RGBA", (w, h))
    o = out.load()
    for y in range(h):
        for x in range(w):
            pr, pg, pb, pa = px[x, y]
            o[x, y] = (min(255, pr * 255 // pa), min(255, pg * 255 // pa), min(255, pb * 255 // pa), pa) if pa else INK[:3] + (0,)
    return out


def shade(im, light=34, dark=38):
    """Light from above over the filled part, kept off the outline."""
    grad = Image.linear_gradient("L").resize(im.size)
    inside = ImageChops.multiply(im.split()[3], im.convert("L").point(lambda v: 255 if v > 62 else 0))
    top = Image.new("RGBA", im.size, (255, 255, 255, 0))
    top.putalpha(ImageChops.multiply(grad.point(lambda v: max(0, int((110 - v) / 110 * light))), inside))
    low = Image.new("RGBA", im.size, (40, 20, 80, 0))
    low.putalpha(ImageChops.multiply(grad.point(lambda v: max(0, int((v - 120) / 135 * dark))), inside))
    return Image.alpha_composite(Image.alpha_composite(im, top), low)


def dim(col, k):
    return tuple(int(v * k) for v in col[:3]) + (255,)


def blob(d, pts, r, fill):
    for (x, y), rr in zip(pts, r):
        d.ellipse([(x - rr) * S, (y - rr) * S, (x + rr) * S, (y + rr) * S], fill=fill)
    for i in range(len(pts) - 1):
        (ax, ay), (bx, by), ra, rb = pts[i], pts[i + 1], r[i], r[i + 1]
        n = math.hypot(bx - ax, by - ay) or 1
        nx, ny = -(by - ay) / n, (bx - ax) / n
        d.polygon([((ax + nx * ra) * S, (ay + ny * ra) * S), ((bx + nx * rb) * S, (by + ny * rb) * S),
                   ((bx - nx * rb) * S, (by - ny * rb) * S), ((ax - nx * ra) * S, (ay - ny * ra) * S)], fill=fill)


def ell(d, x0, y0, x1, y1, fill):
    d.ellipse([x0 * S, y0 * S, x1 * S, y1 * S], fill=fill)


def poly(d, pts, fill):
    d.polygon([(x * S, y * S) for x, y in pts], fill=fill)


def box(d, x0, y0, x1, y1, r, fill):
    d.rounded_rectangle([x0 * S, y0 * S, x1 * S, y1 * S], r * S, fill=fill)


def limb(name, length, r0, r1, colours):
    """A limb along the bone's X axis. colours: [(from 0..1, to 0..1, colour)]."""
    pad = max(r0, r1) + LINE + 1
    h = round(2 * pad)
    im = canvas(round(length + 2 * pad), h)
    d = ImageDraw.Draw(im)
    p = lambda t: (pad + length * t, h / 2)
    rr = lambda t: r0 + (r1 - r0) * t
    blob(d, [p(0), p(1)], [r0 + LINE, r1 + LINE], INK)
    for t0, t1, col in colours:
        blob(d, [p(t0), p(t1)], [rr(t0), rr(t1)], col)
    PARTS[name] = (finish(shade(im)), length / 2, 0, 0)


def torso(outfit, c):
    im = canvas(TORSO_W, TORSO_H)
    d = ImageDraw.Draw(im)
    blob(d, [(33, 25), (33, 62)], [19 + LINE, 24 + LINE], INK)
    blob(d, [(33, 25), (33, 62)], [19, 24], c["body"])
    if outfit == "explorer":
        poly(d, [(25, 8), (41, 8), (36, 30), (33, 37), (30, 30)], SKIN)
        box(d, 10.5, 64, 55.5, 71, 2, c["boot"])
        box(d, 27, 62, 39, 73, 2, c["trim"])
        box(d, 13, 42, 26, 55, 3, (70, 142, 92, 255))
        box(d, 13, 42, 26, 46, 2, c["trim"])
    elif outfit == "knight":
        poly(d, [(33, 8), (50, 22), (47, 46), (33, 56), (19, 46), (16, 22)], (194, 208, 228, 255))
        poly(d, [(33, 15), (36, 30), (33, 50), (30, 30)], c["trim"])
        poly(d, [(22, 29), (33, 26), (44, 29), (33, 32)], c["trim"])
        box(d, 10.5, 64, 55.5, 71, 2, c["boot"])
    else:
        for x, y in [(21, 26), (43, 20), (23, 44), (47, 47), (17, 62), (44, 69)]:
            ell(d, x - 3.5, y - 3.5, x + 3.5, y + 3.5, (250, 226, 130, 255))
        box(d, 31, 8, 35, 84, 1, c["trim"])
        for y in (24, 41, 58, 74):
            ell(d, 30, y - 3, 36, y + 3, INK)
    return finish(shade(im, 30, 44))


def clothes():
    for name, c in OUTFITS.items():
        PARTS[f"{name}/torso"] = (torso(name, c), 0, 0, 0)
        for side, k in (("f", 1.0), ("b", 0.80)):
            m = lambda col: dim(col, k)
            limb(f"{name}/arm_{side}", ARM, 9.5, 8.5, [(0, 1, m(SKIN)), (0, c["sleeve"], m(c["body"]))])
            limb(f"{name}/fore_{side}", FORE, 8.5, 7.5, [(0, 1, m(SKIN))] if name == "explorer" else [(0, 1, m(c["body"])), (0.75, 1, m(c["trim"]))])
            limb(f"{name}/thigh_{side}", THIGH, 12.5, 10.5, [(0, 1, m(c["leg"]))])
            limb(f"{name}/shin_{side}", SHIN, 10.5, 9, [(0, 1, m(c["leg"]))] + ([] if name == "pajama" else [(0.5, 1, m(c["boot"]))]))
            im = canvas(48, 28)              # the ankle is the bone's origin, the toes point along +X
            d = ImageDraw.Draw(im)
            col = m(c["boot"])
            blob(d, [(15, 12), (33, 17)], [9.5 + LINE, 7 + LINE], INK)
            box(d, 3, 15, 45, 26.8, 5, INK)
            blob(d, [(15, 12), (33, 17)], [9.5, 7], col)
            box(d, 6, 15, 42, 23.6, 4, col)
            box(d, 6, 21, 42, 23.8, 1.4, dim(col, 0.6))
            PARTS[f"{name}/foot_{side}"] = (finish(shade(im, 30, 10)), 9, -2, 0)


def face():
    for side, k in (("f", 1.0), ("b", 0.80)):
        im = canvas(26, 26)
        d = ImageDraw.Draw(im)
        ell(d, 2, 2, 24, 24, INK)
        ell(d, 2 + LINE, 2 + LINE, 24 - LINE, 24 - LINE, dim(SKIN, k))
        PARTS[f"hand_{side}"] = (finish(shade(im)), 6, 0, 0)
    im = canvas(108, 104)
    d = ImageDraw.Draw(im)
    ell(d, 9, 10, 99, 98, INK)
    ell(d, 5, 46, 27, 70, INK)
    ell(d, 9 + LINE, 10 + LINE, 99 - LINE, 98 - LINE, SKIN)
    ell(d, 5 + LINE, 46 + LINE, 27, 70 - LINE, SKIN)
    ell(d, 12, 53, 20, 63, (236, 160, 130, 255))
    ell(d, 34, 66, 48, 75, (255, 168, 150, 255))
    ell(d, 85, 65, 95, 74, (255, 168, 150, 255))
    PARTS["head"] = (finish(shade(im, 20, 30)), 44, -4, -90)
    im = canvas(112, 66)
    d = ImageDraw.Draw(im)
    out = [(8, 60), (3, 34), (14, 14), (36, 4), (62, 2), (86, 8), (102, 22), (108, 40), (96, 34), (90, 44), (78, 32), (68, 42), (54, 30), (44, 42), (32, 36), (30, 60), (20, 52)]
    poly(d, out, INK)
    poly(d, [(56 + (x - 56) * 0.94, 31 + (y - 31) * 0.88) for x, y in out], HAIR)
    PARTS["hair"] = (finish(shade(im, 50, 20)), 72, -2, -90)
    flat = im.copy()                         # under a hat: only the part below it
    flat.paste((0, 0, 0, 0), (0, 0, flat.width, 34 * S))
    flat.paste((0, 0, 0, 0), (0, 0, 15 * S, flat.height))
    flat.paste((0, 0, 0, 0), (42 * S, 0, flat.width, flat.height))
    PARTS["hair_flat"] = (finish(shade(flat, 50, 20)), 72, -2, -90)
    im = canvas(40, 34)
    d = ImageDraw.Draw(im)
    poly(d, [(0, 5), (14, 1), (39, 14), (20, 22), (22, 32), (2, 27)], INK)
    poly(d, [(3, 9), (13, 5), (31, 13), (15, 19), (16, 26), (4, 23)], HAIR)
    PARTS["tuft"] = (finish(im), 14, 0, 0)
    im = canvas(26, 34)
    d = ImageDraw.Draw(im)
    ell(d, 1, 1, 25, 33, INK)
    ell(d, 3.2, 3.2, 22.8, 30.8, (255, 255, 255, 255))
    PARTS["eye"] = (finish(im), 0, 0, -90)
    im = canvas(18, 22)
    d = ImageDraw.Draw(im)
    ell(d, 1, 1, 17, 21, (52, 70, 130, 255))
    ell(d, 4, 5, 14, 18, INK)
    ell(d, 9, 3, 15, 9, (255, 255, 255, 255))
    PARTS["pupil"] = (finish(im), 0, 0, -90)
    im = canvas(28, 14)
    ImageDraw.Draw(im).arc([2 * S, -14 * S, 26 * S, 11 * S], 25, 155, fill=INK, width=int(3.2 * S))
    PARTS["eye_shut"] = (finish(im), 0, 0, -90)
    im = canvas(34, 20)                      # a mesh: its keys move the vertices
    d = ImageDraw.Draw(im)
    d.pieslice([2 * S, -14 * S, 32 * S, 18 * S], 0, 180, fill=INK)
    d.pieslice([5 * S, -10 * S, 29 * S, 15 * S], 0, 180, fill=(196, 66, 78, 255))
    PARTS["mouth"] = (finish(im), 0, 0, 0)


def scarf():
    red = (240, 96, 92, 255)
    im = canvas(56, 26)
    d = ImageDraw.Draw(im)
    box(d, 1, 2, 55, 24, 11, INK)
    box(d, 1 + LINE, 2 + LINE, 55 - LINE, 24 - LINE, 8, red)
    PARTS["collar"] = (finish(shade(im)), 33, 0, -90)
    im = canvas(92, 28)
    d = ImageDraw.Draw(im)
    box(d, 1, 3, 91, 25, 8, INK)
    box(d, 1 + LINE, 3 + LINE, 91 - LINE, 25 - LINE, 5, red)
    for x in (52, 66):
        poly(d, [(x, 3 + LINE), (x + 6, 3 + LINE), (x + 6, 25 - LINE), (x, 25 - LINE)], (255, 222, 170, 255))
    PARTS["scarf"] = (finish(shade(im)), 0, 0, 0)


def hats():
    im = canvas(118, 62)
    d = ImageDraw.Draw(im)
    straw = (226, 180, 106, 255)
    ell(d, 1, 34, 117, 60, INK)
    d.pieslice([24 * S, 2 * S, 92 * S, 90 * S], 180, 360, fill=INK)
    ell(d, 1 + LINE, 34 + LINE, 117 - LINE, 60 - LINE, straw)
    d.pieslice([(24 + LINE) * S, (2 + LINE) * S, (92 - LINE) * S, 88 * S], 180, 360, fill=straw)
    box(d, 27, 36, 89, 45, 2, (150, 88, 60, 255))
    PARTS["hat/explorer"] = (finish(shade(im, 40, 20)), 88, -2, -90)
    im = canvas(116, 96)
    d = ImageDraw.Draw(im)
    poly(d, [(30, 30), (14, 4), (44, 3), (76, 14)], INK)
    poly(d, [(34, 24), (22, 8), (43, 7), (66, 14)], (224, 84, 84, 255))
    ell(d, 6, 10, 108, 110, INK)
    ell(d, 6 + LINE, 10 + LINE, 108 - LINE, 110 - LINE, (178, 192, 216, 255))
    d.rounded_rectangle([40 * S, 43 * S, 121 * S, 130 * S], 16 * S, fill=INK)
    hole = Image.new("L", im.size, 255)      # the opening for the face
    ImageDraw.Draw(hole).rounded_rectangle([44 * S, 47 * S, 130 * S, 130 * S], 13 * S, fill=0)
    im = shade(im, 44, 20)
    im.putalpha(ImageChops.multiply(im.split()[3], hole))
    PARTS["hat/knight"] = (finish(im), 53, 1, -90)
    im = canvas(120, 74)
    d = ImageDraw.Draw(im)
    cream = (250, 246, 226, 255)
    poly(d, [(14, 60), (20, 26), (2, 28), (34, 1), (70, 8), (100, 34), (104, 60)], INK)
    poly(d, [(18, 56), (25, 26), (20, 22), (36, 5), (68, 12), (95, 36), (99, 56)], (118, 146, 226, 255))
    ell(d, 0, 22, 26, 48, INK)
    ell(d, LINE, 22 + LINE, 26 - LINE, 48 - LINE, cream)
    box(d, 8, 50, 110, 70, 10, INK)
    box(d, 8 + LINE, 50 + LINE, 110 - LINE, 70 - LINE, 7, cream)
    PARTS["hat/pajama"] = (finish(shade(im, 30, 20)), 82, -3, -90)


def props():
    im = canvas(70, 44)
    d = ImageDraw.Draw(im)
    box(d, 10, 18, 26, 43, 4, INK)
    box(d, 13, 20, 23, 40, 2, (250, 190, 84, 255))
    ell(d, 14, 0, 38, 18, INK)
    ell(d, 14 + LINE, LINE, 38 - LINE, 18, (186, 240, 250, 255))
    box(d, 4, 9, 56, 28, 8, INK)
    box(d, 4 + LINE, 9 + LINE, 56 - LINE, 28 - LINE, 5, (84, 190, 214, 255))
    box(d, 50, 7, 68, 30, 5, INK)
    box(d, 50 + LINE, 7 + LINE, 68 - LINE, 30 - LINE, 2, (250, 190, 84, 255))
    PARTS["blaster"] = (finish(shade(im)), 24, 4, 0)
    for i, r in enumerate((14, 24, 30)):
        glow = canvas(72, 72)
        ell(ImageDraw.Draw(glow), 36 - r, 36 - r, 36 + r, 36 + r, (255, 190, 90, 150 - 40 * i))
        im = Image.alpha_composite(canvas(72, 72), glow.filter(ImageFilter.GaussianBlur(5 * S)))
        star = canvas(72, 72)
        pts = []
        for k in range(16):
            q = r if k % 2 == 0 else r * (0.5 + 0.14 * i)
            pts.append((36 + math.cos(math.pi * k / 8) * q, 36 + math.sin(math.pi * k / 8) * q))
        poly(ImageDraw.Draw(star), pts, (255, 214, 110, 230 - 60 * i))
        im = Image.alpha_composite(im, star)
        core = canvas(72, 72)
        ell(ImageDraw.Draw(core), 36 - r * 0.45, 36 - r * 0.45, 36 + r * 0.45, 36 + r * 0.45, (255, 255, 230, 255 - 70 * i))
        PARTS[f"flash{i + 1}"] = (finish(Image.alpha_composite(im, core)), 0, 0, 0)
    im = canvas(96, 24)
    ImageDraw.Draw(im).ellipse([8 * S, 5 * S, 88 * S, 19 * S], fill=(20, 16, 44, 120))
    PARTS["shadow"] = (finish(im.filter(ImageFilter.GaussianBlur(2 * S))), 0, 0, 0)


def build():
    clothes()
    face()
    scarf()
    hats()
    props()
    return PARTS
