#!/usr/bin/env python3
"""HPA-1279 post-processing: cut the picked raw generations into the runtime art.

    python build.py [--raw raw] [--out ../..]

Reads `picks.json` ({"<job id>": k} or {"<job id>": {"k": k, ...options}}, the candidate chosen by
eye, raw file `<raw>/<job id>-<k>.png`) and writes, under `<out>` (the assets/ folder):

    sprites/world-v2/house/   floor-phases.png (256x32, four 64x32 phases), wall-right.png (10 cells),
                              wall-left.png (8 cells, one window), door-right.png / door-left.png
                              (a two-cell bay), futon.png (2x1)
    sprites/world-v2/cutouts/ tatami-mat (2x2), low-table (2x1), floor-cushion, bamboo-shelf,
                              paper-lantern, folding-screen (2x1), clay-brazier
    ui/icons/                 tatami-mat, low-table, floor-cushion, bamboo-shelf, paper-lantern,
                              folding-screen, stone-lantern, clay-brazier (64x64)

Recipe (post_common.py): key out the background, binarise, area-average, never nearest-neighbour.

Floor: the plank texture is drawn from above. Its rows are cut between two board joints and its
columns made periodic by a cross-fade, so it covers exactly 2x2 cells and tiles; each phase is the
area-averaged projection of one cell of it onto the 64x32 diamond (phase = parity.x + 2 * parity.y).
Tatami: drawn from above, projected the same way at 2x onto its 2x2 footprint, with a thin edge.
Walls and door: drawn straight-on, sheared into the 2:1 projection (one cell along the wall = 64
texels across and 32 down, the face FACE_H texels tall). The left wall and door are the right-hand
art mirrored and darkened, because that face turns away from the light.
Furniture: cut like the HPA-1363 buildings (the guide's footprint gives the frame, the width and the
centre; the lowest opaque row sits on the frame's last row).
"""
import argparse
import json
import math
import os

import numpy as np
from PIL import Image
from scipy import ndimage

import post_common as pc

HERE = os.path.dirname(os.path.abspath(__file__))
FACE_H = 144                 # wall height in 2x texels (72 world px)
COMPRESS = 2 / math.sqrt(5)  # screen width per unit of elevation width along a wall
SLOPE = 0.5                  # screen drop per texel across (2:1)
LEFT_SHADE = 0.86            # the left wall faces away from the top-left light
THICK = 6                    # tatami edge thickness in 2x texels
FURNITURE = {  # job id: (output name, folder)
    "low-table": ("low-table", "cutouts"), "floor-cushion": ("floor-cushion", "cutouts"),
    "bamboo-shelf": ("bamboo-shelf", "cutouts"), "paper-lantern": ("paper-lantern", "cutouts"),
    "folding-screen": ("folding-screen", "cutouts"), "clay-brazier": ("clay-brazier", "cutouts"),
    "futon": ("futon", "house"),
}
ICONS = {  # output name: job id (the "iconm-" jobs were redrawn from the built sprite, see jobs.py)
    "tatami-mat": "iconm-tatami-mat", "low-table": "iconm-low-table", "floor-cushion": "icon-floor-cushion",
    "bamboo-shelf": "iconm-bamboo-shelf", "paper-lantern": "iconm-paper-lantern",
    "folding-screen": "icon-folding-screen", "stone-lantern": "icon-stone-lantern",
    "clay-brazier": "iconm-clay-brazier",
}


def _png(arr_or_im, path):
    im = arr_or_im if isinstance(arr_or_im, Image.Image) else Image.fromarray(arr_or_im, "RGBA")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path, optimize=True)


# ------------------------------------------------------------------- sampling

def sample(patch, cols, rows):
    """Bilinear samples of a periodic float image (H, W, 3) at fractional (cols, rows)."""
    return np.stack([ndimage.map_coordinates(patch[..., c], [rows, cols], order=1, mode="grid-wrap")
                     for c in range(3)], axis=-1)


# ----------------------------------------------------------------------- floor

def board_joints(img):
    """Rows of the dark lines between boards: rows where most pixels are among the darkest."""
    lum = img.mean(axis=2)
    dark = (lum < np.percentile(lum, 6) * 1.15).mean(axis=1)
    rows = np.nonzero(ndimage.uniform_filter1d(dark, 3) > 0.55)[0]
    groups, start, prev = [], rows[0], rows[0]
    for r in rows[1:]:
        if r - prev > 3:
            groups.append((start, prev))
            start = r
        prev = r
    groups.append((start, prev))
    return [int((a + b) // 2) for a, b in groups]


def periodic_floor(path, rows=None, boards=8):
    """Cut the plank picture into a patch that wraps in both directions."""
    img = np.array(Image.open(path).convert("RGB")).astype(np.float32)
    joints = None
    if rows is None:  # an explicit crop skips detection, which fails on a picture with no clear joints
        joints = [j for j in board_joints(img) if 24 < j < img.shape[0] - 24]
        rows = [joints[0], joints[boards]]
    print("floor: board joints at rows", joints, "-> cut", rows)
    patch = img[rows[0]:rows[1]]
    band = patch.shape[1] // 8
    wp = patch.shape[1] - band
    out = patch[:, :wp].copy()
    a = ((np.arange(band) + 0.5) / band)[None, :, None]
    out[:, :band] = a * patch[:, :band] + (1 - a) * patch[:, wp:wp + band]
    return out


def build_floor(raw, out, opts):
    patch = periodic_floor(raw("floor"), opts["floor"].get("rows"), opts["floor"].get("boards", 8))
    hp, wp = patch.shape[:2]
    sheet = np.zeros((32, 256, 4), np.uint8)
    sub = 4
    for k in range(4):
        ci, cj = k % 2, k // 2
        ys, xs = np.mgrid[0:32 * sub, 0:64 * sub]
        sx, sy = (xs + 0.5) / sub, (ys + 0.5) / sub
        a, b = (sx - 32) / 32, sy / 16
        cx, cy = (a + b) / 2, (b - a) / 2
        col = sample(patch, (ci + cx) / 2 * wp, (cj + cy) / 2 * hp)
        rgb = col.reshape(32, sub, 64, sub, 3).mean(axis=(1, 3))
        px, py = (np.arange(64) + 0.5), (np.arange(32) + 0.5)[:, None]
        a, b = (px - 32) / 32, py / 16
        inside = ((a + b) / 2 > 0) & ((a + b) / 2 < 1) & ((b - a) / 2 > 0) & ((b - a) / 2 < 1)
        tile = np.dstack([np.round(rgb), inside * 255]).astype(np.uint8)
        tile[~inside, :3] = 0
        sheet[:, k * 64:(k + 1) * 64] = tile
    _png(sheet, os.path.join(out, "sprites", "world-v2", "house", "floor-phases.png"))
    print("built floor", patch.shape)


# ---------------------------------------------------------------------- tatami

def build_tatami(raw, out, opts):
    arr = pc.solid_alpha(pc.key_out(raw("tatami")), erode=2, min_frac=0.0)
    x0, y0, x1, y1 = pc.bbox(arr)
    src = arr[y0:y1, x0:x1, :3].astype(np.float32)
    hs, ws = src.shape[:2]
    w = h = 2
    fw, fh = (w + h) * 64 + 64, 192
    nx, ny = fw / 2 - (w - h) * 32, fh - THICK - (w + h) * 32     # north vertex of the raised top
    sub = 4
    ys, xs = np.mgrid[0:fh * sub, 0:fw * sub]
    sx, sy = (xs + 0.5) / sub, (ys + 0.5) / sub

    def plan(dy):
        a, b = (sx - nx) / 64, (sy - dy - ny) / 32
        return (a + b) / 2, (b - a) / 2

    x, y = plan(0)
    inside = (x >= 0) & (x <= w) & (y >= 0) & (y <= h)
    cols = np.clip(x / w * ws, 0, ws - 1.001)
    rows = np.clip(y / h * hs, 0, hs - 1.001)
    rgb = sample(src, cols, rows)
    rgb = np.where(inside[..., None], rgb, 0)
    cov = inside.reshape(fh, sub, fw, sub).mean(axis=(1, 3))
    col = rgb.reshape(fh, sub, fw, sub, 3).sum(axis=(1, 3)) / np.maximum(inside.reshape(fh, sub, fw, sub).sum(axis=(1, 3)), 1)[..., None]
    alpha = np.clip((cov - pc.LOW) / (pc.HIGH - pc.LOW), 0, 1)
    top = alpha > 0.5
    img = np.dstack([col, alpha * 255]).astype(np.float32)
    # the edge: the top surface shifted down, the lower-left face lit and the lower-right in shade
    py, pxx = np.mgrid[0:fh, 0:fw]
    for t in range(1, THICK + 1):
        a, b = (pxx + 0.5 - nx) / 64, (py + 0.5 - t - ny) / 32
        x, y = (a + b) / 2, (b - a) / 2
        hit = (x >= 0) & (x <= w) & (y >= 0) & (y <= h) & ~top & (img[..., 3] == 0)
        left = (h - y) < (w - x)
        shade = np.where(left, 0.55, 0.42)[..., None]
        edge = np.array([118, 112, 70], np.float32)
        img[hit, :3] = (edge * shade)[hit]
        img[hit, 3] = 255
    _png(np.round(img).astype(np.uint8), os.path.join(out, "sprites", "world-v2", "cutouts", "tatami-mat.png"))
    print("built tatami", (fw, fh), "source", (ws, hs))


# ----------------------------------------------------------------------- walls

def shear(piece, k, up=False):
    """Shift column x of a premultiplied float RGBA array down by k*x rows (up by k*(w-1-x) if `up`)."""
    h, w = piece.shape[:2]
    extra = int(np.ceil(k * w)) + 1
    out = np.zeros((h + extra, w, 4), np.float32)
    for x in range(w):
        s = k * (w - 1 - x) if up else k * x
        i = int(np.floor(s))
        f = s - i
        out[i:i + h, x] += (1 - f) * piece[:, x]
        out[i + 1:i + 1 + h, x] += f * piece[:, x]
    return out


def premult(rgba):
    a = rgba[..., 3:4].astype(np.float32) / 255.0
    return np.concatenate([rgba[..., :3].astype(np.float32) * a, a * 255.0], axis=2)


def unpremult(pm):
    a = np.clip(pm[..., 3:4], 0, 255)
    rgb = np.where(a > 0, pm[..., :3] / np.maximum(a / 255.0, 1e-6), 0)
    return np.clip(np.dstack([rgb, a]), 0, 255).astype(np.uint8)


def wall_piece(path, cells):
    """A straight-on wall picture -> the right-wall piece (64*cells wide, FACE_H + 32*cells tall)."""
    arr = pc.key_out(path)
    solid = ndimage.binary_fill_holes(arr[..., 3] > 0)
    filled = solid & (arr[..., 3] == 0)
    if filled.any():  # a see-through window: take the nearest wall colour
        _, (iy, ix) = ndimage.distance_transform_edt(~(arr[..., 3] > 0), return_indices=True)
        arr[filled, :3] = arr[iy[filled], ix[filled], :3]
    arr[..., 3] = np.where(solid, 255, 0)
    arr = pc.solid_alpha(arr, erode=2, min_frac=0.0)
    x0, y0, x1, y1 = pc.bbox(arr)
    pm = premult(arr[y0:y1, x0:x1])
    hh, ww = pm.shape[:2]
    f_v, f_h = FACE_H / hh, 64 * cells / ww
    k = SLOPE * f_h / f_v
    print("  strip %dx%d, stretch %.3f (1.0 = the model drew the right aspect)" % (ww, hh, f_h / (f_v * COMPRESS)))
    final = pc.box_down(unpremult(shear(pm, k)), (64 * cells, FACE_H + 32 * cells), ramp=True)
    return final


def shaded_mirror(arr):
    out = arr[:, ::-1].copy()
    out[..., :3] = np.round(out[..., :3].astype(np.float32) * LEFT_SHADE).astype(np.uint8)
    return out


def build_walls(raw, out, opts):
    house = os.path.join(out, "sprites", "world-v2", "house")
    for job, name, cells in (("wall-right", "wall-right", 10), ("wall-left", "wall-left", 8)):
        piece = wall_piece(raw(job), cells)
        _png(piece if job == "wall-right" else shaded_mirror(piece), os.path.join(house, name + ".png"))
        print("built", name, piece.shape[1::-1])
    door = wall_piece(raw("door"), 2)
    _png(door, os.path.join(house, "door-right.png"))
    _png(shaded_mirror(door), os.path.join(house, "door-left.png"))
    print("built door", door.shape[1::-1])


# ------------------------------------------------------------------- furniture

def build_furniture(raw, out, opts):
    meta = json.load(open(os.path.join(HERE, "guides", "meta.json")))
    for job, (name, folder) in FURNITURE.items():
        m, pick = meta[job], opts.get(job, {})
        w, h = m["footprint"]
        cx0, cy0, cx1, cy1 = m["content_1x"]
        arr = pc.key_out(raw(job))
        x0, y0, x1, y1 = pc.bbox(arr)
        k = (cx1 - cx0) * 2 * pick.get("scale", 1.0) / (x1 - x0)
        arr = pc.solid_alpha(arr, erode=pc.erode_for(k), min_frac=0.0)
        x0, y0, x1, y1 = pc.bbox(arr)
        k = (cx1 - cx0) * 2 * pick.get("scale", 1.0) / (x1 - x0)
        bw, bh = max(1, round((x1 - x0) * k)), max(1, round((y1 - y0) * k))
        small = pc.box_down(arr[y0:y1, x0:x1], (bw, bh), ramp=True)
        fw = (w + h) * 64 + 64
        fh = pick.get("frame_h") or max(int(math.ceil((bh + 24) / 32.0) * 32), 192)
        frame = Image.new("RGBA", (fw, fh), (0, 0, 0, 0))
        frame.alpha_composite(Image.fromarray(small, "RGBA"),
                              (round(fw / 2 + (cx0 + cx1) - bw / 2 + pick.get("dx", 0)), fh - bh + pick.get("dy", 0)))
        sub = "sprites/world-v2/" + folder
        _png(frame, os.path.join(out, sub, name + ".png"))
        print("built", name, (fw, fh), "content %dx%d k=%.3f" % (bw, bh, k))


# ----------------------------------------------------------------------- icons

def icon(arr, box=(58, 58), canvas=(64, 64)):
    x0, y0, x1, y1 = pc.bbox(arr)
    s = min(box[0] / (x1 - x0), box[1] / (y1 - y0))
    return pc.fit(pc.solid_alpha(arr, erode=pc.erode_for(s)), box, canvas)


def build_icons(raw, out, opts):
    for name, job in ICONS.items():
        _png(icon(pc.key_out(raw(job))), os.path.join(out, "ui", "icons", name + ".png"))
    print("built icons")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw", default=os.path.join(HERE, "raw"))
    ap.add_argument("--out", default=os.path.join(HERE, "..", ".."), help="the assets/ folder")
    ap.add_argument("--only", nargs="*", choices=["floor", "tatami", "walls", "furniture", "icons"])
    args = ap.parse_args()
    picks = json.load(open(os.path.join(HERE, "picks.json")))
    opts = {j: (v if isinstance(v, dict) else {"k": v}) for j, v in picks.items()}

    def raw(job):
        return os.path.join(args.raw, "%s-%d.png" % (job, opts[job]["k"]))

    steps = {"floor": build_floor, "tatami": build_tatami, "walls": build_walls,
             "furniture": build_furniture, "icons": build_icons}
    for name, fn in steps.items():
        if not args.only or name in args.only:
            fn(raw, args.out, opts)


if __name__ == "__main__":
    main()
