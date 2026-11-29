#!/usr/bin/env python3
"""Rebuild `world-v2/crops.png` at 2x: 256x576, 64x96 frames, 4 stages x 6 crops.

    python3 recut_crops_2x.py RAW_DIR [output.png]

Rows 1-3 (Turnip, Potato, Pumpkin) are re-cut from the HPA-861 sheets in this
folder through `recut_2x.py`, as `recut_crops_2x_map.json` says (a `box` is the
1x frame box, doubled; a `box2x` is already in 2x pixels). Rows 4-6 (Komatsuna,
Eggplant, Melon) come from the HPA-1338 raw generations
`RAW_DIR/growth-<crop>-<n>.png`, which live in the project files rather than the
repo: the same recipe as the 1x atlas (key the magenta, split the row into four
stages, one shared scale set by stage 4, bottom-aligned, selective outline and a
saturation lift) with every size doubled. Needs numpy, scipy and Pillow.
"""
import colorsys
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

import recut_2x

HERE = os.path.dirname(os.path.abspath(__file__))
FRAME = (64, 96)
STAGE4_BOX = (56, 68)  # the 1x recipe's 28x34, doubled
KEY_DISTANCE = 98  # summed RGB distance from the corner colour counted as background
MIN_SPECK = 60  # source pixels
# Per crop: growth raw pick, stage size boosts, outline strength, saturation lift
# (tuned by eye on tilled soil in HPA-1338).
GROWTH = {
    "komatsuna": (1, (1, 1, 1, 1), 0.7, 1.15),
    "eggplant": (1, (1.15, 1.4, 1.2, 1.05), 0.8, 1.4),
    "melon": (1, (1, 1.25, 1.1, 1), 0.7, 1.15),
}


def solid_alpha(arr, erode=0, min_frac=0.0015):
    """Binarise alpha, optionally erode the rim (hides key-colour fringe), drop specks."""
    solid = arr[..., 3] >= 128
    if erode:
        solid = ndimage.binary_erosion(solid, iterations=erode)
    lab, n = ndimage.label(solid, structure=np.ones((3, 3)))
    if n:
        sizes = ndimage.sum(solid, lab, range(1, n + 1))
        keep = sizes >= max(sizes.max() * 0.02, solid.sum() * min_frac)
        solid = np.isin(lab, np.nonzero(keep)[0] + 1)
    out = arr.copy()
    out[..., 3] = np.where(solid, 255, 0)
    out[~solid, :3] = 0
    return out


def bbox(arr):
    ys, xs = np.nonzero(arr[..., 3] > 0)
    return xs.min(), ys.min(), xs.max() + 1, ys.max() + 1


def key_out(path):
    arr = np.array(Image.open(path).convert("RGBA"))
    corners = np.array([arr[0, 0], arr[0, -1], arr[-1, 0], arr[-1, -1]])[:, :3]
    key = np.median(corners, axis=0).astype(int)
    arr[..., 3] = np.where(np.abs(arr[..., :3].astype(int) - key).sum(-1) >= KEY_DISTANCE, 255, 0)
    arr = solid_alpha(arr)
    lab, n = ndimage.label(arr[..., 3] > 0, structure=np.ones((3, 3)))
    if n:
        sizes = ndimage.sum(arr[..., 3] > 0, lab, range(1, n + 1))
        arr[~np.isin(lab, np.nonzero(sizes >= MIN_SPECK)[0] + 1)] = 0
    return arr


def split_row(arr, n=4, min_gap=6):
    """Split a row of sprites into n crops at its empty column gaps."""
    xs = np.nonzero((arr[..., 3] > 0).any(0))[0]
    groups, start, prev = [], xs[0], xs[0]
    for x in xs[1:]:
        if x - prev > min_gap:
            groups.append((start, prev + 1))
            start = x
        prev = x
    groups.append((start, prev + 1))
    while len(groups) > n:
        gaps = [groups[i + 1][0] - groups[i][1] for i in range(len(groups) - 1)]
        i = int(np.argmin(gaps))
        groups[i:i + 2] = [(groups[i][0], groups[i + 1][1])]
    assert len(groups) == n, "growth row did not split into %d stages" % n
    return [arr[:, g0:g1] for g0, g1 in groups]


def fit_bottom(arr, scale):
    """Crop to content, scale by `scale`, area-average, bottom-centre on a frame."""
    x0, y0, x1, y1 = bbox(arr)
    crop = Image.fromarray(arr[y0:y1, x0:x1], "RGBA")
    nw, nh = max(1, round(crop.width * scale)), max(1, round(crop.height * scale))
    if crop.width > nw * 4:  # LANCZOS to ~4x first so thin outlines survive the box filter
        crop = crop.resize((nw * 4, nh * 4), Image.LANCZOS)
    small = crop.convert("RGBa").resize((nw, nh), Image.BOX).convert("RGBA")
    px = np.array(small).astype(float)
    ramp = np.clip((px[..., 3] / 255.0 - recut_2x.LOW) / (recut_2x.HIGH - recut_2x.LOW), 0.0, 1.0)
    px[..., 3] = ramp * 255.0
    out = Image.new("RGBA", FRAME, (0, 0, 0, 0))
    out.paste(Image.fromarray(np.round(px).astype(np.uint8), "RGBA"), ((FRAME[0] - nw) // 2, FRAME[1] - nh))
    return out


def edge_darken(im, k, sat):
    """Darken opaque pixels that touch transparency and lift saturation a little."""
    arr = np.array(im).astype(np.float32)
    solid = arr[..., 3] > 0
    pad = np.pad(solid, 1, constant_values=False)
    inner = pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:]
    edge = solid & ~inner
    for y, x in zip(*np.nonzero(solid)):
        h, s, v = colorsys.rgb_to_hsv(*(arr[y, x, :3] / 255.0))
        s = min(1.0, s * sat)
        if edge[y, x]:
            v *= k
        arr[y, x, :3] = [c * 255 for c in colorsys.hsv_to_rgb(h, s, v)]
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")


def growth_row(raw_dir, crop):
    pick, boosts, k, sat = GROWTH[crop]
    keyed = key_out(os.path.join(raw_dir, "growth-%s-%d.png" % (crop, pick)))
    stages = split_row(keyed)
    x0, y0, x1, y1 = bbox(stages[3])
    scale = min(STAGE4_BOX[0] / (x1 - x0), STAGE4_BOX[1] / (y1 - y0))
    # The rim erosion follows the 1x scale so the silhouettes match the 1x atlas.
    erode = int(min(6, max(1, round(0.35 / (scale / 2)))))
    frames = []
    for stage, boost in zip(stages, boosts):
        stage = solid_alpha(stage, erode=erode, min_frac=0.0)
        frames.append(edge_darken(fit_bottom(stage, scale * boost), k, sat))
    return frames


def main():
    raw_dir = sys.argv[1]
    dest = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "..", "world-v2", "crops.png")
    table = json.load(open(os.path.join(HERE, "recut_crops_2x_map.json")))
    atlas = Image.new("RGBA", (FRAME[0] * 4, FRAME[1] * 6), (0, 0, 0, 0))
    for row, crop in enumerate(("turnip", "potato", "pumpkin")):
        for col in range(4):
            e = table["%s-%d" % (crop, col + 1)]
            box = e.get("box2x") or [v * recut_2x.SCALE for v in e["box"]]
            frame = recut_2x.recut_px(os.path.join(HERE, e["source"]), e["comp"], False, FRAME, box)
            atlas.alpha_composite(frame, (col * FRAME[0], row * FRAME[1]))
    for row, crop in enumerate(GROWTH, start=3):
        for col, frame in enumerate(growth_row(raw_dir, crop)):
            atlas.alpha_composite(frame, (col * FRAME[0], row * FRAME[1]))
    atlas.save(dest)
    print(dest, atlas.size)


if __name__ == "__main__":
    main()
