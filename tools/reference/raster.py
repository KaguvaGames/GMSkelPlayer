"""Draws the lists of preview.mjs without any game engine, to compare with the game's pictures.

python raster.py page.png frames.json out.png cell_width cell_height scale columns
"""
import json, sys
import numpy as np
from PIL import Image

page = np.asarray(Image.open(sys.argv[1]).convert("RGBA")).astype(float) / 255
frames = json.load(open(sys.argv[2]))
cw, ch, sc, cols = int(sys.argv[4]), int(sys.argv[5]), float(sys.argv[6]), int(sys.argv[7])
H, W = page.shape[:2]
img = np.ones((ch * ((len(frames) + cols - 1) // cols), cw * cols, 3)) * np.array([0.62, 0.78, 0.86])


def texel(i, dx, dy):
    return page[np.clip(i[:, 1] + dy, 0, H - 1), np.clip(i[:, 0] + dx, 0, W - 1)]


for fi, f in enumerate(frames):
    r, c = divmod(fi, cols)
    view = img[r * ch:(r + 1) * ch, c * cw:(c + 1) * cw]
    for it in f["list"]:
        P = np.array(it["p"]).reshape(-1, 2) * [sc, -sc] + [cw * 0.45, ch - 30]
        U = np.array(it["uv"]).reshape(-1, 2) * [W, H] - 0.5
        light, dark = np.array(it["light"]), np.array(it["dark"] or [0, 0, 0])
        for a, b, e in np.array(it["t"]).reshape(-1, 3):
            p = P[[a, b, e]]
            x0, y0 = np.maximum(np.floor(p.min(0)).astype(int), 0)
            x1, y1 = np.minimum(np.ceil(p.max(0)).astype(int), [cw, ch])
            d = (p[1, 0] - p[0, 0]) * (p[2, 1] - p[0, 1]) - (p[2, 0] - p[0, 0]) * (p[1, 1] - p[0, 1])
            if x1 <= x0 or y1 <= y0 or abs(d) < 1e-9:
                continue
            X, Y = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
            w1 = ((X - p[0, 0]) * (p[2, 1] - p[0, 1]) - (p[2, 0] - p[0, 0]) * (Y - p[0, 1])) / d
            w2 = ((p[1, 0] - p[0, 0]) * (Y - p[0, 1]) - (X - p[0, 0]) * (p[1, 1] - p[0, 1])) / d
            w0 = 1 - w1 - w2
            m = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
            if not m.any():
                continue
            uv = w0[m][:, None] * U[a] + w1[m][:, None] * U[b] + w2[m][:, None] * U[e]
            i = np.floor(uv).astype(int)
            g = uv - i
            t = (texel(i, 0, 0) * (1 - g[:, :1]) + texel(i, 1, 0) * g[:, :1]) * (1 - g[:, 1:]) + (texel(i, 0, 1) * (1 - g[:, :1]) + texel(i, 1, 1) * g[:, :1]) * g[:, 1:]
            rgb = t[:, :3] * light[:3] + (1 - t[:, :3]) * dark
            al = t[:, 3:] * light[3]
            dst = view[y0:y1, x0:x1][m]
            view[y0:y1, x0:x1][m] = dst + rgb * al if it["blend"] == "additive" else dst * (1 - al) + rgb * al
Image.fromarray((np.clip(img, 0, 1) * 255).astype("uint8")).save(sys.argv[3])
