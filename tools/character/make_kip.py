"""Writes Kip, the demo character: kip.json (format 4.2), kip.atlas, kip.png and the loose pictures.

Usage: python make_kip.py <output folder>
With KIP_BIG=1 in the environment it writes only kip_big.atlas and kip_big.png: the same pictures at twice the size, for kip.json.
"""
import json, math, os, sys
from PIL import Image
from kip_art import ARM, FORE, INK, OUTFITS, K, SHIN, THIGH, TORSO_H, TORSO_W, build

OUT = sys.argv[1] if len(sys.argv) > 1 else "out"
PARTS = build()
HIP, ANKLE = 103, 13
EASE = (0.42, 0, 0.58, 1)


def pack(width=512 * K):
    """A simple shelf packer. Returns the page and the rectangles."""
    x = y = 2
    shelf = 0
    rects = {}
    for n in sorted(PARTS, key=lambda n: (-PARTS[n][0].height, n)):
        w, h = PARTS[n][0].size
        if x + w + 2 > width:
            x, y, shelf = 2, y + shelf + 2, 0
        rects[n] = (x, y, w, h)
        x += w + 2
        shelf = max(shelf, h)
    height = 1
    while height < y + shelf + 2:
        height *= 2
    page = Image.new("RGBA", (width, height), INK[:3] + (0,))
    for n, r in rects.items():
        page.paste(PARTS[n][0], r[:2])
    return page, rects


def keys(rows, fields, default):
    """rows: (time, value, ...). Curves are the format's absolute control points."""
    out = []
    for i, (t, *vals) in enumerate(rows):
        k = {"time": round(t, 4)} if t else {}
        k.update({f: round(v, 4) for f, v in zip(fields, vals) if v != default})
        if i + 1 < len(rows):
            nt, *nv = rows[i + 1]
            c = []
            for a, b in zip(vals, nv):
                c += [t + EASE[0] * (nt - t), a + EASE[1] * (b - a), t + EASE[2] * (nt - t), a + EASE[3] * (b - a)]
            k["curve"] = [round(v, 4) for v in c]
        out.append(k)
    return out


rot = lambda *r: {"rotate": keys(r, ["value"], 0)}
mov = lambda *r: {"translate": keys(r, ["x", "y"], 0)}
scl = lambda *r: {"scale": keys(r, ["x", "y"], 1)}

BONES = [
    dict(name="root"),
    dict(name="hip", parent="root", y=HIP),
    dict(name="torso", parent="hip", rotation=90, length=36),
    dict(name="chest", parent="torso", x=36, length=34),
    dict(name="head", parent="chest", x=36, length=86),
    dict(name="tuft", parent="head", x=90, y=-2, rotation=62, length=30),
    dict(name="scarf1", parent="chest", x=33, y=16, rotation=74, length=28),
    dict(name="scarf2", parent="scarf1", x=28, length=28),
    dict(name="scarf3", parent="scarf2", x=28, length=28),
    dict(name="arm_b", parent="chest", x=24, y=-11, rotation=-172, length=ARM),
    dict(name="fore_b", parent="arm_b", x=ARM, rotation=16, length=FORE),
    dict(name="hand_b", parent="fore_b", x=FORE, length=14),
    dict(name="arm_f", parent="chest", x=24, y=12, rotation=172, length=ARM),
    dict(name="fore_f", parent="arm_f", x=ARM, rotation=20, length=FORE),
    dict(name="hand_f", parent="fore_f", x=FORE, length=14),
    dict(name="muzzle", parent="hand_f", x=58, y=7),
    dict(name="thigh_b", parent="hip", x=9, y=-2, rotation=-84, length=THIGH),
    dict(name="shin_b", parent="thigh_b", x=THIGH, rotation=-12, length=SHIN),
    dict(name="thigh_f", parent="hip", x=-9, y=-2, rotation=-84, length=THIGH),
    dict(name="shin_f", parent="thigh_f", x=THIGH, rotation=-12, length=SHIN),
    dict(name="foot_b", parent="root", x=11, y=ANKLE, length=26),
    dict(name="foot_f", parent="root", x=-7, y=ANKLE, length=26),
    dict(name="aim", parent="root", x=220, y=150),
    dict(name="pupils", parent="head", x=45, y=-17),
    dict(name="shadow", parent="root"),
]
BI = {b["name"]: i for i, b in enumerate(BONES)}


def world():
    """Setup pose matrices, for the weighted vertices."""
    out = []
    for b in BONES:
        r = math.radians(b.get("rotation", 0))
        m = (math.cos(r), math.sin(r), -math.sin(r), math.cos(r), b.get("x", 0), b.get("y", 0))
        if "parent" in b:
            p = out[BI[b["parent"]]]
            m = (p[0] * m[0] + p[2] * m[1], p[1] * m[0] + p[3] * m[1], p[0] * m[2] + p[2] * m[3], p[1] * m[2] + p[3] * m[3],
                 p[0] * m[4] + p[2] * m[5] + p[4], p[1] * m[4] + p[3] * m[5] + p[5])
        out.append(m)
    return out


W = world()


def local(m, x, y):
    det = m[0] * m[3] - m[1] * m[2]
    x, y = x - m[4], y - m[5]
    return (m[3] * x - m[2] * y) / det, (-m[1] * x + m[0] * y) / det


def grid(cols, rows, place, weigh, width, height):
    """A grid mesh: place(u, v) -> point in the skeleton, weigh(u, v) -> {bone: weight}."""
    uvs, verts, tris = [], [], []
    for j in range(rows + 1):
        for i in range(cols + 1):
            u, v = i / cols, j / rows
            uvs += [round(u, 4), round(v, 4)]
            x, y = place(u, v)
            ws = {b: w for b, w in weigh(u, v).items() if w > 0.001}
            total = sum(ws.values())
            verts.append(len(ws))
            for b, w in ws.items():
                lx, ly = local(W[BI[b]], x, y)
                verts += [BI[b], round(lx, 3), round(ly, 3), round(w / total, 4)]
    for j in range(rows):
        for i in range(cols):
            a = j * (cols + 1) + i
            tris += [a, a + 1, a + cols + 2, a, a + cols + 2, a + cols + 1]
    return dict(type="mesh", uvs=uvs, triangles=tris, vertices=verts, hull=2 * (cols + rows), width=width, height=height)


def smooth(t):
    t = max(0, min(1, t))
    return t * t * (3 - 2 * t)


def torso_mesh(outfit):
    def weigh(u, v):
        h = (1 - v) * TORSO_H - 15
        c = smooth((h - 18) / 34)
        p = 1 - smooth((h + 8) / 22)
        return {"hip": p, "torso": (1 - p) * (1 - c), "chest": (1 - p) * c}
    m = grid(2, 6, lambda u, v: ((u - 0.5) * TORSO_W, HIP - 15 + (1 - v) * TORSO_H), weigh, TORSO_W, TORSO_H)
    m["path"] = f"{outfit}/torso"
    return m


def scarf_mesh():
    m = W[BI["scarf1"]]

    def place(u, v):
        x, y = u * 92 - 5, (0.5 - v) * 28
        return m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]

    def weigh(u, v):
        a, b = smooth((u * 92 - 23) / 20), smooth((u * 92 - 51) / 20)
        return {"scarf1": 1 - a, "scarf2": a * (1 - b), "scarf3": b}
    return grid(6, 1, place, weigh, 92, 28)


def mouth_mesh():
    """Not weighted: the 'deform' keys move these points in the head bone's space."""
    uvs, verts, tris = [], [], []
    for j in range(3):
        for i in range(5):
            uvs += [i / 4, j / 2]
            verts += [round(22 - (j / 2 - 0.5) * 20, 3), round(-18 - (i / 4 - 0.5) * 34, 3)]
    for j in range(2):
        for i in range(4):
            a = j * 5 + i
            tris += [a, a + 1, a + 6, a, a + 6, a + 5]
    return dict(type="mesh", uvs=uvs, triangles=tris, vertices=verts, hull=12, width=34, height=20)


def mouth_shape(width, opening, smile):
    """Vertex offsets; the picture itself is wide and fully open."""
    out = []
    for j in range(3):
        for i in range(5):
            u, v = i / 4 - 0.5, j / 2
            out += [round(v * 20 * (1 - opening) - smile * (0.25 - u * u) * 10, 2), round(u * 34 * (1 - width), 2)]
    return out


def region(name, **more):
    im, x, y, r = PARTS[name]
    a = {"x": x, "y": y, "rotation": r, "width": im.width // K, "height": im.height // K, **more}
    return {k: v for k, v in a.items() if v != 0 or k in ("width", "height")}


def ring(cx, cy, rx, ry, n):
    return [(round(cx + math.cos(2 * math.pi * k / n) * rx, 3), round(cy + math.sin(2 * math.pi * k / n) * ry, 3)) for k in range(n)]


flat = lambda pts: [v for p in pts for v in p]

# Back to front. (slot, bone, attachment shown in the setup pose)
SLOTS = [("shadow", "shadow", "shadow"), ("scarf", "scarf1", "scarf"), ("arm_b", "arm_b", "arm"), ("hand_b", "hand_b", "hand"), ("fore_b", "fore_b", "fore"),
         ("thigh_b", "thigh_b", "thigh"), ("shin_b", "shin_b", "shin"), ("foot_b", "foot_b", "foot"), ("thigh_f", "thigh_f", "thigh"),
         ("shin_f", "shin_f", "shin"), ("foot_f", "foot_f", "foot"), ("torso", "hip", "torso"), ("tuft", "tuft", "tuft"), ("head", "head", "head"), ("collar", "chest", "collar"),
         ("mouth", "head", "mouth"), ("eye_l", "head", "eye"), ("eye_r", "head", "eye"), ("eye_clip", "head", "eye_clip"), ("pupil_l", "pupils", "pupil"),
         ("pupil_r", "pupils", "pupil"), ("shut_l", "head", None), ("shut_r", "head", None), ("hair", "head", "hair"), ("hat", "head", "hat"),
         ("blaster", "hand_f", None), ("flash", "muzzle", None), ("hand_f", "hand_f", "hand"), ("fore_f", "fore_f", "fore"), ("arm_f", "arm_f", "arm"),
         ("box_body", "torso", "body"), ("box_head", "head", "head")]
EYE_L, EYE_R = (44, -8), (44, -33)


def skins():
    d = {"shadow": {"shadow": region("shadow")}, "scarf": {"scarf": scarf_mesh()}, "collar": {"collar": region("collar")}, "head": {"head": region("head")},
         "hair": {"hair": region("hair")}, "mouth": {"mouth": mouth_mesh()}, "blaster": {"blaster": region("blaster")}}
    for s in ("f", "b"):
        d[f"hand_{s}"] = {"hand": region(f"hand_{s}", path=f"hand_{s}")}
    for s, (ex, ey) in (("l", EYE_L), ("r", EYE_R)):
        d[f"eye_{s}"] = {"eye": region("eye", x=ex, y=ey)}
        d[f"pupil_{s}"] = {"pupil": region("pupil", x=ex - 45, y=ey + 17 - 2)}
        d[f"shut_{s}"] = {"shut": region("eye_shut", path="eye_shut", x=ex - 4, y=ey)}
    # One mask for both eyes: two rings joined by a thin bridge (a concave polygon).
    a, b = ring(*EYE_L, 14, 10, 12), ring(*EYE_R, 14, 10, 12)
    loop = a[9:] + a[:9] + [(a[9][0] - 0.02, a[9][1]), (b[3][0] - 0.02, b[3][1])] + b[4:] + b[:4]
    d["eye_clip"] = {"eye_clip": dict(type="clipping", end="pupil_r", vertexCount=len(loop), vertices=flat(loop))}
    d["flash"] = {"flash": {**region("flash1"), "path": "flash", "sequence": dict(count=3, start=1, digits=1, setup=0)}}
    d["box_body"] = {"body": dict(type="boundingbox", vertexCount=6, vertices=[-22, -24, 30, -27, 64, -18, 64, 18, 30, 27, -22, 24])}
    d["box_head"] = {"head": dict(type="boundingbox", vertexCount=10, vertices=flat(ring(44, -2, 48, 48, 10)))}
    out = [{"name": "default", "attachments": d}]
    for o in OUTFITS:
        # The other outfits use the same mesh with another picture.
        link = dict(type="linkedmesh", path=f"{o}/torso", skin="outfit/explorer", parent="torso", width=TORSO_W, height=TORSO_H)
        a = {"torso": {"torso": torso_mesh(o) if o == "explorer" else link}}
        for part in ("arm", "fore", "thigh", "shin", "foot"):
            for s in ("f", "b"):
                a[f"{part}_{s}"] = {part: region(f"{o}/{part}_{s}", path=f"{o}/{part}_{s}")}
        out.append({"name": f"outfit/{o}", "attachments": a})
    for h in OUTFITS:
        out.append({"name": f"hat/{h}", "attachments": {"hat": {"hat": region(f"hat/{h}", path=f"hat/{h}")}, "hair": {"hair": region("hair_flat", path="hair_flat")}}})
    out.append({"name": "hat/none", "attachments": {"tuft": {"tuft": region("tuft")}}})
    return out


def feet(period, path, turn):
    """The same foot path for both feet, half a cycle apart. A key must fall on the half cycle."""
    def shifted(rows):
        moved = sorted((round((t + period / 2) % period, 4), *v) for t, *v in rows[:-1])
        assert moved[0][0] == 0
        return moved + [(period, *moved[0][1:])]
    return {"foot_f": {**mov(*path), **rot(*turn)}, "foot_b": {**mov(*shifted(path)), **rot(*shifted(turn))}}


def mouth(*rows):
    ks = []
    for i, (t, v) in enumerate(rows):
        k = {"time": t} if t else {}
        k["vertices"] = v
        if i + 1 < len(rows):
            n = rows[i + 1][0]
            k["curve"] = [round(t + 0.42 * (n - t), 4), 0, round(t + 0.58 * (n - t), 4), 1]
        ks.append(k)
    return {"default": {"mouth": {"mouth": {"deform": ks}}}}


def animations():
    calm, happy, small = mouth_shape(0.6, 0.24, 1), mouth_shape(0.9, 0.95, 0), mouth_shape(0.45, 0.5, 0)
    blink = {}
    for s in ("l", "r"):
        blink[f"shut_{s}"] = {"attachment": [{"time": 2.2, "name": "shut"}, {"time": 2.32}]}
        for n in ("eye", "pupil"):
            blink[f"{n}_{s}"] = {"attachment": [{"name": n}, {"time": 2.2}, {"time": 2.32, "name": n}]}
    A = {"idle": {
        "slots": blink,
        "bones": {
            "hip": mov((0, 0, 0), (1.5, 0, -3), (3, 0, 0)), "torso": rot((0, 0), (1.5, -1.5), (3, 0)),
            "chest": {**rot((0, 0), (1.5, 2), (3, 0)), **scl((0, 1, 1), (1.5, 1.015, 1.03), (3, 1, 1))},
            "head": rot((0, 0), (0.9, 1.5), (1.9, -2.5), (3, 0)),
            "arm_f": rot((0, 0), (1.5, -5), (3, 0)), "fore_f": rot((0, 0), (1.6, 6), (3, 0)),
            "arm_b": rot((0, 0), (1.5, 5), (3, 0)), "fore_b": rot((0, 0), (1.6, 5), (3, 0)),
            "pupils": mov((0, 0, 0), (0.8, 0, 0), (0.95, 0, -3), (1.9, 0, -3), (2.05, 1, 3), (2.7, 1, 3), (3, 0, 0)),
        },
        "attachments": mouth((0, calm)),
    }}
    A["walk"] = {"bones": {
        "hip": {**mov((0, 0, -6), (0.2, 0, 1), (0.4, 0, -6), (0.6, 0, 1), (0.8, 0, -6)), **rot((0, 2), (0.4, -2), (0.8, 2))},
        "torso": rot((0, -4), (0.2, -2), (0.4, -4), (0.6, -2), (0.8, -4)), "chest": rot((0, 3), (0.4, -3), (0.8, 3)),
        "head": rot((0, 1), (0.2, 3), (0.4, 1), (0.6, 3), (0.8, 1)),
        "arm_f": rot((0, -34), (0.4, 32), (0.8, -34)), "fore_f": rot((0, 4), (0.4, 34), (0.8, 4)),
        "arm_b": rot((0, 32), (0.4, -34), (0.8, 32)), "fore_b": rot((0, 34), (0.4, 4), (0.8, 34)),
        **feet(0.8, [(0, 36, 2), (0.1, 24, 0), (0.4, -34, 2), (0.5, -38, 12), (0.65, 4, 17), (0.8, 36, 2)],
               [(0, 16), (0.1, 0), (0.4, -18), (0.5, -44), (0.65, -8), (0.8, 16)]),
    }, "attachments": mouth((0, calm)), "events": [{"time": 0.06, "name": "step", "string": "front"}, {"time": 0.46, "name": "step", "string": "back"}]}
    A["run"] = {"bones": {
        "hip": {**mov((0, 0, -10), (0.13, 0, 4), (0.26, 0, -10), (0.39, 0, 4), (0.52, 0, -10)), **rot((0, 3), (0.26, -3), (0.52, 3))},
        "torso": rot((0, -15), (0.13, -11), (0.26, -15), (0.39, -11), (0.52, -15)), "chest": rot((0, 5), (0.26, -5), (0.52, 5)),
        "head": rot((0, 12), (0.13, 15), (0.26, 12), (0.39, 15), (0.52, 12)),
        "arm_f": rot((0, -62), (0.26, 50), (0.52, -62)), "fore_f": rot((0, 72), (0.26, 84), (0.52, 72)),
        "arm_b": rot((0, 50), (0.26, -62), (0.52, 50)), "fore_b": rot((0, 84), (0.26, 72), (0.52, 84)),
        **feet(0.52, [(0, 40, 6), (0.07, 26, 0), (0.26, -44, 14), (0.33, -50, 38), (0.43, 10, 36), (0.52, 40, 6)],
               [(0, 14), (0.07, 0), (0.26, -50), (0.33, -78), (0.43, -22), (0.52, 14)]),
    }, "attachments": mouth((0, small)), "events": [{"time": 0.04, "name": "step", "string": "front", "volume": 1}, {"time": 0.3, "name": "step", "string": "back"}]}
    up = [(0, 0, 0), (0.18, 0, 0), (0.5, 0, 110), (0.82, 0, 0), (1.1, 0, 0)]
    A["jump"] = {"bones": {
        "root": mov(*up), "shadow": mov(*[(t, x, -y) for t, x, y in up]),        # the shadow stays on the ground
        "hip": mov((0, 0, 0), (0.16, 0, -30), (0.26, 0, 4), (0.5, 0, 0), (0.8, 0, 0), (0.9, 0, -26), (1.1, 0, 0)),
        "torso": rot((0, 0), (0.16, -16), (0.3, 4), (0.8, -4), (0.9, -14), (1.1, 0)), "head": rot((0, 0), (0.16, 10), (0.3, -6), (0.8, 4), (0.9, 8), (1.1, 0)),
        "arm_f": rot((0, 0), (0.16, 40), (0.36, -120), (0.75, -80), (0.92, 12), (1.1, 0)), "arm_b": rot((0, 0), (0.16, -40), (0.36, 120), (0.75, 80), (0.92, -12), (1.1, 0)),
        "foot_f": {**mov((0, 0, 0), (0.2, 0, 0), (0.45, -14, 20), (0.8, 0, 0)), **rot((0, 0), (0.2, 0), (0.4, -36), (0.8, 0))},
        "foot_b": {**mov((0, 0, 0), (0.2, 0, 0), (0.45, 12, 8), (0.8, 0, 0)), **rot((0, 0), (0.2, 0), (0.4, -24), (0.8, 0))},
    }, "slots": {"shadow": {"rgba": [{"color": "ffffffff"}, {"time": 0.18, "color": "ffffffff"}, {"time": 0.5, "color": "ffffff60"}, {"time": 0.82, "color": "ffffffff"}]}},
        "attachments": mouth((0, calm), (0.2, happy), (0.8, happy), (1.1, calm)), "events": [{"time": 0.2, "name": "jump"}, {"time": 0.82, "name": "land"}]}
    names = [s[0] for s in SLOTS]
    front = names.index("arm_f")
    A["wave"] = {"bones": {
        "arm_b": rot((0, 0), (0.3, 96), (1.3, 96), (1.6, 0)), "fore_b": rot((0, 0), (0.3, 30), (0.5, 72), (0.7, 30), (0.9, 72), (1.1, 30), (1.3, 60), (1.6, 0)),
        "head": rot((0, 0), (0.4, 7), (1.2, 7), (1.6, 0)),
    }, "drawOrder": [{"time": 0.16, "offsets": [{"slot": n, "offset": front - names.index(n) - 2 + i} for i, n in enumerate(("arm_b", "hand_b", "fore_b"))]}, {"time": 1.48}],
        "attachments": mouth((0, calm), (0.3, happy), (1.3, happy), (1.6, calm))}
    # Upper body layers: played on track 1, over any walk.
    A["aim"] = {"slots": {"blaster": {"attachment": [{"name": "blaster"}]}}, "ik": {"aim_arm": [{"mix": 1}]}}
    A["shoot"] = {"slots": {"blaster": {"attachment": [{"name": "blaster"}]}, "flash": {"attachment": [{"name": "flash"}, {"time": 0.15}]}},
                  "bones": {"hand_f": rot((0, 0), (0.05, 20), (0.25, 0)), "muzzle": scl((0, 0.8, 0.8), (0.15, 1.3, 1.3))}, "ik": {"aim_arm": [{"mix": 1}]},
                  "attachments": {"default": {"flash": {"flash": {"sequence": [{"mode": "once", "index": 0, "delay": 0.05}]}}}}, "events": [{"name": "shoot"}]}
    # The whole body turns white, then red, then back: two-colour tint.
    dark = [{"light": "ffffffff", "dark": "ffffff"}, {"time": 0.12, "light": "ffffffff", "dark": "ff4040"}, {"time": 0.35, "light": "ffffffff", "dark": "000000"}]
    A["hurt"] = {"slots": {n: {"rgba2": dark} for n in names if not n.startswith(("box", "eye_clip", "shadow", "flash"))},
                 "bones": {"torso": rot((0, 0), (0.06, 14), (0.35, 0)), "head": rot((0, 0), (0.06, 16), (0.35, 0))}}
    return A


def machines():
    """The graph of the demo: walking by speed, jumping, and the arms on a layer of their own."""
    arm = {b: 1 for b in ("arm_f", "fore_f", "hand_f", "muzzle")}
    return {"version": 1, "markers": {"walk": [{"time": 0.06, "name": "front"}, {"time": 0.46, "name": "back"}], "run": [{"time": 0.04, "name": "front"}, {"time": 0.3, "name": "back"}]}, "machines": [{
        "name": "hero",
        "inputs": [{"name": "speed", "type": "number", "default": 0, "min": 0, "max": 2}, {"name": "jump", "type": "trigger"}, {"name": "wave", "type": "trigger"},
                   {"name": "aim", "type": "bool"}, {"name": "shoot", "type": "trigger"}],
        "layers": [
            {"name": "body", "entry": "stand", "states": [
                {"name": "stand", "type": "animation", "animation": "idle"},
                {"name": "move", "type": "blend1d", "input": "speed", "sync": "markers", "points": [{"animation": "walk", "at": 1}, {"animation": "run", "at": 2}]},
                {"name": "jump", "type": "animation", "animation": "jump", "loop": False},
                {"name": "wave", "type": "animation", "animation": "wave", "loop": False}],
             "transitions": [
                {"from": "any", "to": "jump", "conditions": [{"input": "jump"}], "duration": 0.08},
                {"from": "jump", "to": "stand", "exitTime": 0.95, "duration": 0.15, "curve": "smooth"},
                {"from": "stand", "to": "wave", "conditions": [{"input": "wave"}], "duration": 0.1},
                {"from": "wave", "to": "stand", "exitTime": 1, "duration": 0.1},
                {"from": "wave", "to": "move", "conditions": [{"input": "speed", "op": ">", "value": 0.1}], "duration": 0.15},
                {"from": "stand", "to": "move", "conditions": [{"input": "speed", "op": ">", "value": 0.1}], "duration": 0.2, "mode": "inertialize"},
                {"from": "move", "to": "stand", "conditions": [{"input": "speed", "op": "<=", "value": 0.1}], "duration": 0.25, "interrupt": "target"}]},
            {"name": "arm", "entry": "free", "mask": {"default": 0, "bones": arm, "slots": {"blaster": 1, "flash": 1}, "constraints": {"aim_arm": 1}}, "states": [
                {"name": "free", "type": "empty"}, {"name": "aiming", "type": "animation", "animation": "aim"}, {"name": "firing", "type": "animation", "animation": "shoot", "loop": False}],
             "transitions": [
                {"from": "free", "to": "aiming", "conditions": [{"input": "aim"}], "duration": 0.15},
                {"from": "aiming", "to": "free", "conditions": [{"input": "aim", "value": False}], "duration": 0.2},
                {"from": "aiming", "to": "firing", "conditions": [{"input": "shoot"}], "duration": 0},
                {"from": "firing", "to": "firing", "conditions": [{"input": "shoot"}], "duration": 0},
                {"from": "firing", "to": "aiming", "exitTime": 1, "duration": 0.05}]}]}]}


def skeleton():
    legs = [{"name": f"leg_{s}", "order": i, "bones": [f"thigh_{s}", f"shin_{s}"], "target": f"foot_{s}", "bendPositive": False} for i, s in enumerate("fb")]
    loose = dict(rotate=1, damping=0.86, gravity=12, wind=-8)
    return {
        "skeleton": {"hash": "", "spine": "4.2.0", "x": -70, "y": -20, "width": 160, "height": 300, "fps": 30},
        "bones": BONES,
        "slots": [{"name": n, "bone": b, **({"attachment": a} if a else {}), **({"blend": "additive"} if n == "flash" else {})} for n, b, a in SLOTS],
        "ik": legs + [{"name": "aim_arm", "order": 2, "bones": ["arm_f", "fore_f"], "target": "aim", "mix": 0}],
        "physics": [
            {"name": "scarf1", "order": 3, "bone": "scarf1", "inertia": 0.6, "strength": 60, **loose},
            {"name": "scarf2", "order": 4, "bone": "scarf2", "inertia": 0.7, "strength": 55, **loose},
            {"name": "scarf3", "order": 5, "bone": "scarf3", "inertia": 0.8, "strength": 50, **loose},
            {"name": "tuft", "order": 6, "bone": "tuft", "rotate": 1, "inertia": 0.5, "strength": 160, "damping": 0.84},
        ],
        "skins": skins(),
        "events": {"step": {"audio": "step.ogg", "volume": 0.6}, "jump": {}, "land": {}, "shoot": {}},
        "animations": animations(),
        "stateMachines": machines(),
    }


page, rects = pack()
os.makedirs(OUT, exist_ok=True)
NAME = "kip_big" if K > 1 else "kip"
page.save(os.path.join(OUT, NAME + ".png"), optimize=True)
with open(os.path.join(OUT, NAME + ".atlas"), "w", newline="\n") as f:
    f.write(f"{NAME}.png\nsize: {page.width}, {page.height}\nfilter: Linear, Linear\n")
    for n, r in sorted(rects.items()):
        f.write(f"{n}\nbounds: {r[0]}, {r[1]}, {r[2]}, {r[3]}\n")
if K > 1:
    sys.exit()
for n, p in PARTS.items():
    path = os.path.join(OUT, "images", n + ".png")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    p[0].save(path, optimize=True)
with open(os.path.join(OUT, "kip.json"), "w", newline="\n") as f:
    json.dump(skeleton(), f, separators=(",", ":"))
print("page", page.size, "pictures", len(PARTS))
