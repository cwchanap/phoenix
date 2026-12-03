#!/usr/bin/env python3
"""HPA-1280: cut the action-pose and tool-overlay sheets from the picked raw generations.

  python build.py poses      raw/pose-*  -> ../player-actions-2x.png (Swing | Pour | Crouch, 3 x 256x384)
  python build.py refs       the picked pose blocks, enlarged 4x on magenta -> refs/ref-pose-<pose>.png
  python build.py overlays   raw/tool-*  -> ../tool-overlays-2x.png (hoe | axe | pickaxe | can, 4 x 256x384)

`picks.json` names the raw candidate used for each job ({"pose-swing": 2, ...}); the raws
are in the project files (see README.md), not in git.

Recipe (the HPA-1361 player-sheet one, plus the registration rules for poses):
- key the background on the alpha channel (`post_common.key_out`), assign every connected
  component to the grid cell its centre lies in;
- poses: one scale per sheet, 1/4 corrected by the ratio of the sheet's median hat width to the
  walk sheet's (the model keeps size to about 2%), premultiplied area average; each frame is
  then placed by its boots: the lowest wide row (>= 6 px) on row 87 (8 px clear below, like
  the walk sheet) and the centre of the boots' columns on x = 32, so a pose replaces a walk
  frame with no jump and the body does not slide between the frames of a pose;
- overlays: the pose sheet enlarged 4x was the layout reference, so each overlay sheet is just
  reduced by exactly 4 with no per-frame placement (`nudges.json` holds any whole-pixel fix
  made after looking at the composite); the tool is then erased where the farmer's head (and, facing the
  viewer, his torso) is (`behind_body`), so a handle passes behind the face and the hat instead of
  covering them.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

from post_common import box_down, darken_ring, key_out

ROOT = Path(__file__).resolve().parent
SPRITES = ROOT.parent
FW, FH = 64, 96
FOOT_Y = 87  # lowest boot row; rows 88-95 stay clear
FOOT_X = 32  # centre of the boots
RAW_W, RAW_H = 1024, 1536  # a raw sheet; each cell is 256x384 (4x a frame)
POSES = ["swing", "pour", "crouch"]
TOOLS = ["hoe", "axe", "pickaxe", "can"]
WALK = SPRITES / "player-walk-2x.png"
MAGENTA = (255, 0, 255, 255)
HAT_ROWS = 56  # raw px below the top of a figure that hold the hat brim (14 art px)


def picks():
    return json.loads((ROOT / "picks.json").read_text())


def raw_path(job):
    return ROOT / "raw" / f"{job}-{picks()[job]}.png"


def cells_of(arr):
    """16 full-size RGBA arrays, one per grid cell, holding the components whose centre is in it."""
    h, w = arr.shape[:2]
    ch, cw = h // 4, w // 4
    lab, n = ndimage.label(arr[..., 3] > 0, structure=np.ones((3, 3)))
    out = [np.zeros_like(arr) for _ in range(16)]
    for i, sl in enumerate(ndimage.find_objects(lab), 1):
        cy, cx = (sl[0].start + sl[0].stop) / 2, (sl[1].start + sl[1].stop) / 2
        k = min(3, int(cy // ch)) * 4 + min(3, int(cx // cw))
        m = lab[sl] == i
        out[k][sl][m] = arr[sl][m]
    return out


def hat_width(a):
    ys, xs = np.nonzero(a[..., 3] > 0)
    sub = a[ys.min() : ys.min() + HAT_ROWS, :, 3] > 0
    cols = np.nonzero(sub.any(0))[0]
    return cols.max() - cols.min() + 1


def walk_hat_median():
    """Median hat width of the walk sheet in raw (4x) pixels."""
    walk = np.array(Image.open(WALK).convert("RGBA"))
    big = np.array(Image.fromarray(walk).resize((walk.shape[1] * 4, walk.shape[0] * 4), Image.NEAREST))
    return float(np.median([hat_width(c) for c in cells_of(big)]))


def place_by_boots(img):
    """Put the boots of `img` on row FOOT_Y, centred on FOOT_X, in a 96x64 frame."""
    opaque = img[..., 3] > 0
    wide = np.nonzero(opaque.sum(1) >= 6)[0]
    base = wide.max()
    band = opaque[max(0, base - 5) : base + 1]
    cx = np.nonzero(band)[1].mean() + 0.5
    dx, dy = int(round(FOOT_X - cx)), FOOT_Y - base
    out = np.zeros((FH, FW, 4), np.uint8)
    ys, xs = np.nonzero(opaque)
    # a reaching arm may cross the frame edge: slide the figure back inside (never more than needed)
    dx = int(np.clip(dx, -xs.min(), FW - 1 - xs.max()))
    ny, nx = ys + dy, xs + dx
    ok = (ny >= 0) & (ny < FH) & (nx >= 0) & (nx < FW)
    out[ny[ok], nx[ok]] = img[ys[ok], xs[ok]]
    return out, (dx, dy), int((~ok).sum())


def build_pose(job, ref_hat):
    arr = key_out(raw_path(job))
    cells = cells_of(arr)
    ch, cw = arr.shape[0] // 4, arr.shape[1] // 4
    ratio = float(np.clip(np.median([hat_width(c) for c in cells]) / ref_hat, 0.95, 1.05))
    f = 0.25 / ratio
    pad = 64
    block = np.zeros((FH * 4, FW * 4, 4), np.uint8)
    for k, cell in enumerate(cells):
        r, c = divmod(k, 4)
        padded = np.pad(cell, ((pad, pad), (pad, pad), (0, 0)))
        win = padded[r * ch : (r + 1) * ch + 2 * pad, c * cw : (c + 1) * cw + 2 * pad]
        small = box_down(win, (round(win.shape[1] * f), round(win.shape[0] * f)))
        placed, (dx, dy), lost = place_by_boots(small)
        placed = darken_ring(placed)
        if lost:
            print("   warning: %s r%d c%d loses %d px outside the frame" % (job, r, c, lost))
        block[r * FH : (r + 1) * FH, c * FW : (c + 1) * FW] = placed
    print("%s: pick %d, hat ratio %.3f, scale %.4f" % (job, picks()[job], ratio, f))
    return block


def poses():
    ref_hat = walk_hat_median()
    blocks = [build_pose(f"pose-{p}", ref_hat) for p in POSES]
    Image.fromarray(np.concatenate(blocks, axis=1)).save(SPRITES / "player-actions-2x.png")


def fist_markers(block):
    """Front-fist position of every frame of a Pour block, in frame pixels: the arm's far end."""
    pts = []
    for r in range(4):
        for c in range(4):
            fr = block[r * FH : (r + 1) * FH, c * FW : (c + 1) * FW, 3] > 0
            ys, xs = np.nonzero(fr)
            top = ys.min()
            low = (ys >= top + 30) & (ys <= top + 46)  # the arm's band: below the face, above the boots
            ys, xs = ys[low], xs[low]
            s = -1 if r == 3 else 1  # the arm reaches screen left in the left-facing row, right otherwise
            far = xs.max() if s > 0 else xs.min()
            near = np.abs(xs - far) <= 3
            pts.append((r, c, far - s * 2.0 + 0.5, ys[near].mean() + 0.5))
    return pts


def refs():
    sheet = np.array(Image.open(SPRITES / "player-actions-2x.png").convert("RGBA"))
    (ROOT / "refs").mkdir(exist_ok=True)
    for i, pose in enumerate(POSES):
        block = Image.fromarray(sheet[:, i * FW * 4 : (i + 1) * FW * 4])
        big = block.resize((block.width * 4, block.height * 4), Image.NEAREST)
        bg = Image.new("RGBA", big.size, MAGENTA)
        bg.alpha_composite(big)
        bg.convert("RGB").save(ROOT / f"refs/ref-pose-{pose}.png")
        if pose == "pour":  # a cyan dot on the front fist of every cell, for the watering-can job
            from PIL import ImageDraw

            marked = bg.copy()
            draw = ImageDraw.Draw(marked)
            for r, c, x, y in fist_markers(sheet[:, i * FW * 4 : (i + 1) * FW * 4]):
                cx, cy = (c * FW + x) * 4, (r * FH + y) * 4
                draw.ellipse((cx - 14, cy - 14, cx + 14, cy + 14), fill=(0, 255, 255, 255))
            marked.convert("RGB").save(ROOT / "refs/ref-pose-pour-marked.png")


# where the bare watering can hangs from the front fist (art px): the can's centre, relative to the fist
CAN_SCALE = 0.7  # the model draws the can larger than the sheet has room for; scaled by area average
CAN_BELOW = 7  # the can hangs under the gripped handle
CAN_OUT = 6  # in the side views the spout pulls the centre of the shape forward of the body: shift back


def can_block(pour_block):
    """The bare-can sheet, each can scaled by 1/4 and hung from the front fist of its Pour frame."""
    cells = cells_of(key_out(raw_path("can-sheet")))
    fists = fist_markers(pour_block)
    block = np.zeros((FH * 4, FW * 4, 4), np.uint8)
    for k, cell in enumerate(cells):
        r, c, fx, fy = fists[k]
        ys, xs = np.nonzero(cell[..., 3] > 0)
        crop = cell[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
        k = CAN_SCALE / 4
        small = box_down(crop, (max(1, round(crop.shape[1] * k)), max(1, round(crop.shape[0] * k))))
        sy, sx = np.nonzero(small[..., 3] > 0)
        cx, cy = sx.mean() + 0.5, sy.mean() + 0.5
        s = -1 if r == 3 else 1
        tx = fx + (s * CAN_OUT if r in (1, 3) else 0)
        x0, y0 = int(round(tx - cx)), int(round(fy + CAN_BELOW - cy))
        x0 = int(np.clip(x0, 1, FW - 1 - small.shape[1]))  # a can hung from a far fist stays inside the frame,
        y0 = int(np.clip(y0, 1, FH - 1 - small.shape[0]))  # with one clear pixel at the edge
        frame = np.zeros((FH, FW, 4), np.uint8)
        sy0, sx0 = max(0, y0), max(0, x0)
        sy1, sx1 = min(FH, y0 + small.shape[0]), min(FW, x0 + small.shape[1])
        frame[sy0:sy1, sx0:sx1] = small[sy0 - y0 : sy1 - y0, sx0 - x0 : sx1 - x0]
        block[r * FH : (r + 1) * FH, c * FW : (c + 1) * FW] = frame
    return block


# How far down from the top of the silhouette the farmer hides the tool, per grid row (art px). The overlay is
# drawn above him, so a handle swung past his face would cover it. Seen from behind or from the side only
# his head hides the tool (29 px, hat to chin); facing the viewer his head, chest and arms hide it down to
# the belt (40 px), which keeps a handle from sprouting out of his chin.
BEHIND_ROWS = {0: 29, 1: 29, 2: 40, 3: 29}


def shift(fr, dx, dy):
    """Translate a frame by whole pixels; what leaves the frame is dropped, never wrapped."""
    if dx == 0 and dy == 0:
        return fr
    out = np.zeros_like(fr)
    h, w = fr.shape[:2]
    if abs(dx) >= w or abs(dy) >= h:  # shifted entirely out of the frame
        return out
    out[max(dy, 0) : h + min(dy, 0), max(dx, 0) : w + min(dx, 0)] = fr[
        max(-dy, 0) : h + min(-dy, 0), max(-dx, 0) : w + min(-dx, 0)
    ]
    return out


def behind_body(tool, pose, depth):
    """Erase the tool's pixels where the pose's body is, in the first `depth` rows of its silhouette."""
    body = pose[..., 3] > 0
    top = np.nonzero(body.any(1))[0].min()
    out = tool.copy()
    rows = slice(top, top + depth)
    out[rows][body[rows]] = 0
    return out


def overlays():
    nudges = json.loads((ROOT / "nudges.json").read_text()) if (ROOT / "nudges.json").exists() else {}
    actions = np.array(Image.open(SPRITES / "player-actions-2x.png").convert("RGBA"))
    swing = actions[:, : FW * 4]
    blocks = []
    for tool in TOOLS:
        if tool == "can":
            small = can_block(actions[:, FW * 4 : FW * 8])  # the Pour block
        else:
            arr = key_out(raw_path(f"tool-{tool}"))
            assert arr.shape[:2] == (RAW_H, RAW_W), arr.shape
            small = box_down(arr, (FW * 4, FH * 4))
        for r in range(4):  # the outline of each frame, as in the poses
            for c in range(4):
                fr = darken_ring(small[r * FH : (r + 1) * FH, c * FW : (c + 1) * FW])
                dx, dy = nudges.get(tool, {}).get(f"{r},{c}", (0, 0))
                fr = shift(fr, dx, dy)
                if tool != "can":  # the can hangs at the hip, well below the face
                    fr = behind_body(fr, swing[r * FH : (r + 1) * FH, c * FW : (c + 1) * FW], BEHIND_ROWS[r])
                small[r * FH : (r + 1) * FH, c * FW : (c + 1) * FW] = fr
        blocks.append(small)
        print("%s done" % tool)
    Image.fromarray(np.concatenate(blocks, axis=1)).save(SPRITES / "tool-overlays-2x.png")


if __name__ == "__main__":
    {"poses": poses, "refs": refs, "overlays": overlays}[sys.argv[1]]()
