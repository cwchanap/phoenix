#!/usr/bin/env python3
"""Re-cut the world-v2 prop cutouts at 2x from the HPA-861 source sheets.

The shipped 1x cutouts were nearest-neighbour downscales of the AI source
sheets (the farmhouse is 6.2x smaller than its source), which turns detail into
jagged noise. This rebuilds every cutout from the same source region at twice
the resolution with area averaging (box filter on premultiplied alpha), keeping
each prop's frame layout: the 2x frame is exactly double the 1x frame and the
prop sits at double its 1x position, so bottom-centre anchors are unchanged.

    python3 recut_2x.py [output_dir]

Reads `recut_2x_map.json` (source sheet, source region, flip, 1x frame size and
the prop's 1x box inside it) and the sheets in this folder. Needs numpy, scipy
and Pillow. Writes `<output_dir>/<name>.png`, by default
`../world-v2/cutouts/`.
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
SCALE = 2
# Alpha below LOW is dropped, above HIGH is opaque, in between ramps: it keeps
# a one-pixel antialiased edge for the linear filter without a halo.
LOW, HIGH = 0.25, 0.75
# Pixels within this many source pixels of the background that look like the
# magenta key (or its blend with the art) are removed instead of averaged in.
EDGE_BAND = 3


def source_mask(rgba):
    """Foreground mask and alpha of a sheet: its alpha channel when it has one,
    otherwise a colour key against the flat magenta background."""
    alpha = rgba[..., 3].astype(float) / 255.0
    if rgba[..., 3].min() < 255:
        return alpha > 0.5, alpha
    rgb = rgba[..., :3].astype(int)
    key = np.abs(rgb - np.array([255, 0, 255])).sum(axis=2) > 120
    return key, key.astype(float)


def magenta_like(rgb, keyed):
    """Pixels that are the magenta key or a blend of it with the art. A keyed
    sheet (no alpha channel) leaves purple-ish blends all along its edges, so
    it gets a looser test than a sheet with true alpha."""
    r, g, b = (rgb[..., i].astype(int) for i in range(3))
    if keyed:
        return (r - g > 35) & (b - g > 35)
    return (r > 150) & (b > 150) & (g < 130) & (r - g > 80) & (b - g > 80)


def recut(sheet_path, comp, flip, frame, box):
    """Re-cut one prop: `frame` and `box` are in 1x pixels, the result is 2x."""
    return recut_px(sheet_path, comp, flip, [v * SCALE for v in frame], [v * SCALE for v in box])


def recut_px(sheet_path, comp, flip, frame, box):
    """Area-average the source `comp` into `box` (output pixels) inside a
    transparent `frame` (output pixels)."""
    sheet = np.array(Image.open(sheet_path).convert("RGBA"))
    mask, alpha = source_mask(sheet)
    keyed = sheet[..., 3].min() == 255
    x0, y0, x1, y1 = comp
    rgba = sheet[y0:y1, x0:x1].copy()
    m = mask[y0:y1, x0:x1]
    a = alpha[y0:y1, x0:x1].copy()
    # Drop the key colour from the edge band only, so pink flowers survive.
    band = EDGE_BAND + (1 if keyed else 0)
    edge = m & ~ndimage.binary_erosion(m, iterations=band)
    a[edge & magenta_like(rgba[..., :3], keyed)] = 0.0
    a[~m] = 0.0
    rgba[..., 3] = np.round(a * 255).astype(np.uint8)
    crop = Image.fromarray(rgba, "RGBA")
    if flip:
        crop = crop.transpose(Image.FLIP_LEFT_RIGHT)
    bx, by, bw, bh = box
    # Premultiplied alpha so transparent pixels never bleed into the average.
    small = crop.convert("RGBa").resize((bw, bh), Image.BOX).convert("RGBA")
    arr = np.array(small).astype(float)
    ramp = np.clip((arr[..., 3] / 255.0 - LOW) / (HIGH - LOW), 0.0, 1.0)
    arr[..., 3] = ramp * 255.0
    out = Image.new("RGBA", (frame[0], frame[1]), (0, 0, 0, 0))
    out.paste(Image.fromarray(np.round(arr).astype(np.uint8), "RGBA"), (bx, by))
    return out


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "world-v2", "cutouts")
    os.makedirs(out_dir, exist_ok=True)
    table = json.load(open(os.path.join(HERE, "recut_2x_map.json")))
    for name, row in sorted(table.items()):
        out = recut(os.path.join(HERE, row["source"]), row["comp"], row["flip"], row["frame"], row["box"])
        out.save(os.path.join(out_dir, name + ".png"))
        print(name, out.size)


if __name__ == "__main__":
    main()
