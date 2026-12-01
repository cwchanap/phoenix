#!/usr/bin/env python3
"""HPA-1363 ground decals: project top-down generations onto the 64x32 grid.

    python decals.py <railway raw> <crosswalk raw> [out_dir]

Both raws are top-down on flat magenta with the subject running up and down.
Decals stay 1x (one texel per world pixel, nearest filter) like the ground.

- railway-track.png: one cell of track along +x on a 2-cell bed (footprint
  1 x 2, frame 96 x 48). The source is cut to a whole number of sleeper
  periods, so the decal tiles seamlessly when repeated every cell along x.
  Mirror it left to right for a track along y.
- crosswalk-road-x-<n>.png: stripes across a road of n cells (2 or 3) that runs
  along x (footprint 2 x n); crosswalk-road-y-<n>.png is the same decal
  mirrored for a road along y (footprint n x 2).

Every output pixel is assigned to the footprint cell that contains its centre
(half-open intervals), so neighbouring decals never overlap or leave a gap,
and is the area average of 4 x 4 samples of the source (premultiplied).
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
SS = 4


def keyed(path):
    rgb = np.array(Image.open(path).convert("RGB")).astype(float)
    dist = np.abs(rgb - np.array([255, 0, 255])).sum(axis=2)
    a = (dist > 110).astype(float)
    lab, n = ndimage.label(a > 0)
    if n:
        sizes = ndimage.sum(a > 0, lab, range(1, n + 1))
        keep = np.zeros(n + 1, bool)
        keep[1:] = sizes >= 40
        a = a * keep[lab]
    # Colour of keyed-out neighbours must not bleed into the average.
    good = (a > 0) & ~((rgb[..., 0] - rgb[..., 1] > 40) & (rgb[..., 2] - rgb[..., 1] > 40))
    _, (iy, ix) = ndimage.distance_transform_edt(~good, return_indices=True)
    rgb = rgb[iy, ix]
    return rgb, a


def project(rgb, a, w, h, sample):
    """Render a w x h footprint (cells) as a 1x decal. `sample(u, v)` maps
    footprint coordinates (u along x in [0, w), v along y in [0, h)) to
    source pixel coordinates (sx, sy)."""
    W, H = (w + h) * 32, (w + h) * 16
    out = np.zeros((H, W, 4))
    offs = (np.arange(SS) + 0.5) / SS
    for py in range(H):
        for px in range(W):
            cx, cy = px + 0.5, py + 0.5
            # screen relative to the footprint's north corner, which sits at (h * 32, 0)
            sx, sy = cx - h * 32, cy
            u = (sx / 32 + sy / 16) / 2
            v = (sy / 16 - sx / 32) / 2
            if not (0 <= u < w and 0 <= v < h):
                continue
            acc = np.zeros(4)
            for oy in offs:
                for ox in offs:
                    qx, qy = px + ox - h * 32, py + oy
                    uu = (qx / 32 + qy / 16) / 2
                    vv = (qy / 16 - qx / 32) / 2
                    X, Y = sample(uu, vv)
                    X = int(np.clip(X, 0, rgb.shape[1] - 1))
                    Y = int(np.clip(Y, 0, rgb.shape[0] - 1))
                    al = a[Y, X]
                    acc[:3] += rgb[Y, X] * al
                    acc[3] += al
            if acc[3] > 0:
                out[py, px, :3] = acc[:3] / acc[3]
                out[py, px, 3] = acc[3] / (SS * SS)
    out[..., 3] = np.where(out[..., 3] >= 0.5, 255, 0)
    return Image.fromarray(np.round(out).astype(np.uint8), "RGBA")


def sleeper_period(a, x0, x1):
    """Row period of the sleepers from the autocorrelation of row coverage."""
    prof = a[:, x0:x1].mean(axis=1)
    prof = prof - prof.mean()
    ac = np.correlate(prof, prof, mode="full")[len(prof) - 1:]
    lo = 20
    return lo + int(np.argmax(ac[lo:len(prof) // 3]))


def railway(path, out_dir, sleepers_per_cell=2, bed_cover=0.78):
    rgb, a = keyed(path)
    cols = np.nonzero(a.mean(axis=0) > 0.05)[0]
    x0, x1 = cols.min(), cols.max() + 1
    period = sleeper_period(a, x0, x1)
    length = period * sleepers_per_cell
    # Start the repeat on a gap between sleepers so the seam never cuts one.
    prof = a[:, x0:x1].mean(axis=1)
    mid = len(prof) // 2
    start = mid + int(np.argmin(prof[mid:mid + period]))
    across = x1 - x0

    def sample(u, v):
        sy = start + (u % 1.0) * length
        sx = x0 + across / 2 + (v / 2 - 0.5) * across / bed_cover
        return sx, sy

    im = project(rgb, a, 1, 2, sample)
    im.save(os.path.join(out_dir, "railway-track.png"))
    print("railway: period", period, "start", start, "across", across)


def crosswalk(path, out_dir, stripe_len=1.6, margin=0.12, stripe_w=0.19):
    """Bars of about stripe_w cells, as many as fit across the road with equal
    gaps, starting and ending on a bar. Each bar is one generated stripe
    (in turn), stretched to the bar, so the wear and chips are the model's."""
    rgb, a = keyed(path)
    lab, n = ndimage.label(a.mean(axis=0) > 0.3)
    stripes = []
    for i in range(1, n + 1):
        cols = np.nonzero(lab == i)[0]
        x0, x1 = cols.min(), cols.max() + 1
        if x1 - x0 < 8:
            continue
        rows = np.nonzero(a[:, x0:x1].mean(axis=1) > 0.3)[0]
        stripes.append((x0, x1, rows.min(), rows.max() + 1))
    a = a.copy()
    a[0, 0] = 0  # off-bar samples clip to the corner pixel; keep it transparent
    for cells in (2, 3):
        k = int(round(((cells - 2 * margin) / stripe_w + 1) / 2))
        w = (cells - 2 * margin) / (2 * k - 1)

        def sample(u, v, k=k, w=w):
            # u: along the road (x), the bar's length; v: across the road (y).
            t = (u - (2 - stripe_len) / 2) / stripe_len
            s = (v - margin) / w
            i = int(np.floor(s))
            if not (0 <= t < 1) or s < 0 or i >= 2 * k - 1 or i % 2:
                return -1, -1
            x0, x1, y0, y1 = stripes[(i // 2) % len(stripes)]
            return x0 + (s - i) * (x1 - x0), y0 + t * (y1 - y0)

        im = project(rgb, a, 2, cells, sample)
        im.save(os.path.join(out_dir, f"crosswalk-road-x-{cells}.png"))
        im.transpose(Image.FLIP_LEFT_RIGHT).save(os.path.join(out_dir, f"crosswalk-road-y-{cells}.png"))
        print(f"crosswalk {cells}: {k} bars of {w:.3f} cells from {len(stripes)} generated stripes")


def main():
    rail, cross = sys.argv[1], sys.argv[2]
    out_dir = sys.argv[3] if len(sys.argv) > 3 else os.path.join(HERE, "..", "world-v2", "town")
    os.makedirs(out_dir, exist_ok=True)
    railway(rail, out_dir)
    crosswalk(cross, out_dir)


if __name__ == "__main__":
    main()
