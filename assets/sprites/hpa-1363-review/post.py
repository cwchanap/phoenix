#!/usr/bin/env python3
"""HPA-1363 post-processing: cut the picked raw generations into 2x cutouts.

    python post.py [out_dir] [--debug debug_dir]    (out_dir defaults to ../world-v2/town)

Reads `picks.json` ({id: {"raw": "raw/<id>-<k>.png", optional "scale", "dx",
"dy", "frame_h"}}) and `guides/meta.json` (each guide's footprint and its
content box in 1x pixels around the frame anchor). For each building or prop:

1. Key out the flat background (magenta, or cyan for the cherry tree): pixels
   within a summed RGB distance of KEY_DIST of the corner colour go
   transparent everywhere, and specks under SPECK source pixels are dropped.
2. Alpha keeps the whole keyed silhouette, so outlines keep their width.
   Colour comes only from clean pixels: inside an EDGE-pixel band, pixels
   tinted toward the key take the colour of the nearest clean pixel, so no
   fringe survives the average.
3. Scale so the content is as wide as the guide's content (times the pick's
   "scale"), area-average it (premultiplied BOX), and place it in the frame
   with its lowest opaque row on the frame's bottom row and its centre on the
   guide's content centre (plus "dx"/"dy" in output pixels). The frame's
   bottom centre is the anchor the build uses: the footprint's horizontal
   centre on the south corner's row.
4. Alpha ramps from 0.25 to 0.75 like the HPA-1362 cutouts, which gives the
   linear filter a one-pixel antialiased edge without a halo.

Frames are (w + h) * 64 + 64 wide at 2x, the farm's multi-cell rule.
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
KEY_DIST = 110
SPECK = 60
EDGE = 4
LOW, HIGH = 0.25, 0.75
MIN_FRAME_H = {(3, 3): 384, (2, 2): 288, (1, 1): 192}


def key_out(rgb, key):
    dist = np.abs(rgb.astype(int) - np.array(key)).sum(axis=2)
    mask = dist > KEY_DIST
    lab, n = ndimage.label(mask)
    if n:
        sizes = ndimage.sum(mask, lab, range(1, n + 1))
        keep = np.zeros(n + 1, bool)
        keep[1:] = sizes >= SPECK
        mask = keep[lab]
    return mask


def tinted(rgb, key):
    r, g, b = (rgb[..., i].astype(int) for i in range(3))
    if key[1] < 128:  # magenta
        return (r - g > 40) & (b - g > 40)
    return (g - r > 40) & (b - r > 40)  # cyan


def clean_colours(rgb, mask, key):
    edge = mask & ~ndimage.binary_erosion(mask, iterations=EDGE)
    bad = edge & tinted(rgb, key)
    good = mask & ~bad
    if bad.any() and good.any():
        _, (iy, ix) = ndimage.distance_transform_edt(~good, return_indices=True)
        rgb = rgb.copy()
        rgb[bad] = rgb[iy[bad], ix[bad]]
    return rgb


def cut(raw_path, footprint, content_1x, pick):
    src = np.array(Image.open(os.path.join(HERE, raw_path)).convert("RGB"))
    corners = np.array([src[0, 0], src[0, -1], src[-1, 0], src[-1, -1]])
    key = tuple(int(v) for v in np.median(corners, axis=0))
    mask = key_out(src, key)
    rgb = clean_colours(src, mask, key)
    ys, xs = np.nonzero(mask)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    rgba = np.dstack([rgb, mask.astype(np.uint8) * 255])[y0:y1, x0:x1]

    w, h = footprint
    cx0, cy0, cx1, cy1 = content_1x
    target_w = (cx1 - cx0) * 2 * pick.get("scale", 1.0)
    k = target_w / (x1 - x0)
    bw, bh = max(1, round((x1 - x0) * k)), max(1, round((y1 - y0) * k))
    small = Image.fromarray(rgba, "RGBA").convert("RGBa").resize((bw, bh), Image.BOX).convert("RGBA")
    arr = np.array(small).astype(float)
    arr[..., 3] = np.clip((arr[..., 3] / 255.0 - LOW) / (HIGH - LOW), 0, 1) * 255
    small = Image.fromarray(np.round(arr).astype(np.uint8), "RGBA")

    fw = (w + h) * 64 + 64
    # At least the farm's frame for the footprint (farmhouse 448x384, shrine
    # 320x288, single props 192x192), taller when the art needs it.
    fh = pick.get("frame_h") or max(int(math.ceil((bh + 24) / 32.0) * 32), MIN_FRAME_H.get((w, h), 0))
    out = Image.new("RGBA", (fw, fh), (0, 0, 0, 0))
    px = round(fw / 2 + (cx0 + cx1) - bw / 2 + pick.get("dx", 0))
    py = fh - bh + pick.get("dy", 0)
    out.alpha_composite(small, (px, py))
    return out, {"key": key, "scale": k, "box": [px, py, bw, bh], "frame": [fw, fh]}


def footprint_overlay(im, footprint):
    """Debug view: the sprite on grey with its footprint diamond in red."""
    w, h = footprint
    W, H = im.size
    bg = Image.new("RGBA", im.size, (110, 130, 100, 255))
    bg.alpha_composite(im)
    d = ImageDraw.Draw(bg)
    sx, sy = W / 2 + (w - h) * 32, H - 1
    S = (sx, sy)
    L = (sx - w * 64, sy - w * 32)
    R = (sx + h * 64, sy - h * 32)
    T = (sx - w * 64 + h * 64, sy - (w + h) * 32)
    d.line([S, L, T, R, S], fill=(255, 0, 0, 255), width=2)
    return bg


def main():
    args = sys.argv[1:]
    debug = None
    if "--debug" in args:
        i = args.index("--debug")
        debug = args[i + 1]
        del args[i:i + 2]
    out_dir = args[0] if args else os.path.join(HERE, "..", "world-v2", "town")
    os.makedirs(out_dir, exist_ok=True)
    if debug:
        os.makedirs(debug, exist_ok=True)
    meta = json.load(open(os.path.join(HERE, "guides", "meta.json")))
    picks = json.load(open(os.path.join(HERE, "picks.json")))
    report = {}
    for name, pick in sorted(picks.items()):
        if name not in meta:
            continue
        m = meta[name]
        im, info = cut(pick["raw"], m["footprint"], m["content_1x"], pick)
        im.save(os.path.join(out_dir, name + ".png"))
        report[name] = info
        print(name, info["frame"], "box", info["box"], "k=%.3f" % info["scale"])
        if debug:
            footprint_overlay(im, m["footprint"]).save(os.path.join(debug, name + ".png"))
    json.dump(report, open(os.path.join(HERE, "post-report.json"), "w"), indent=1)


if __name__ == "__main__":
    main()
