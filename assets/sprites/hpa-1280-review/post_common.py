"""Keying and downscaling helpers shared by build.py (the HPA-1338 / HPA-1362 / HPA-1277 / HPA-1278 recipe).

1. key_out: the Image API returns RGB on a flat near-magenta key (about #F10CEF, not pure
   magenta). Pixels within a summed RGB distance of KEY_DIST of the corner colour go
   transparent, specks under SPECK pixels are dropped, and rim pixels tinted toward the key
   take the colour of the nearest clean pixel so no fringe survives the average.
2. solid_alpha: binarise alpha, optionally erode the rim (in proportion to the downscale),
   drop specks.
3. box_down / fit: premultiplied box filter (LANCZOS to 4x first so thin outlines survive),
   never nearest-neighbour; colour from opaque pixels only. ramp=False gives the binary
   0/255 alpha of the 1x UI icons, ramp=True the 0.25-0.75 alpha ramp of the
   linear-filtered 2x cutouts (HPA-1362).
"""
import numpy as np
from PIL import Image
from scipy import ndimage

KEY_DIST = 110
SPECK = 60
EDGE = 4
LOW, HIGH = 0.25, 0.75
SOFT_ALPHA = 160  # HPA-1280: a mask pixel below this has an unreliable colour; 255 recoloured whole outlines


def key_out(path):
    """Load a raw generation and return RGBA (uint8) with the background removed.

    A file with real transparency (RGBA whose four corners are clear, as the gpt-image-2.6
    model returns) is keyed on its alpha channel; anything else on the flat key colour.
    """
    im = Image.open(path)
    if im.mode == "RGBA":
        rgba = np.array(im)
        corners = rgba[[0, 0, -1, -1], [0, -1, 0, -1], 3]
        if corners.max() < 16:
            return _key_alpha(rgba)
    src = np.array(im.convert("RGB"))
    corners = np.array([src[0, 0], src[0, -1], src[-1, 0], src[-1, -1]])
    key = np.median(corners, axis=0).astype(int)
    mask = np.abs(src.astype(int) - key).sum(axis=2) > KEY_DIST
    lab, n = ndimage.label(mask, structure=np.ones((3, 3)))
    if n:
        sizes = ndimage.sum(mask, lab, range(1, n + 1))
        keep = np.zeros(n + 1, bool)
        keep[1:] = sizes >= SPECK
        mask = keep[lab]
    r, g, b = (src[..., i].astype(int) for i in range(3))
    tinted = (r - g > 40) & (b - g > 40)
    edge = mask & ~ndimage.binary_erosion(mask, iterations=EDGE)
    bad = edge & tinted
    good = mask & ~bad
    rgb = src.copy()
    if bad.any() and good.any():
        _, (iy, ix) = ndimage.distance_transform_edt(~good, return_indices=True)
        rgb[bad] = rgb[iy[bad], ix[bad]]
    return np.dstack([rgb, mask.astype(np.uint8) * 255])


def _key_alpha(rgba):
    """Real-transparency path: binarise alpha, drop specks, bleed clean colour into the rim."""
    mask = rgba[..., 3] >= 128
    lab, n = ndimage.label(mask, structure=np.ones((3, 3)))
    if n:
        sizes = ndimage.sum(mask, lab, range(1, n + 1))
        keep = np.zeros(n + 1, bool)
        keep[1:] = sizes >= SPECK
        mask = keep[lab]
    rgb = rgba[..., :3].copy()
    edge = mask & ~ndimage.binary_erosion(mask, iterations=EDGE)
    # colour under a soft rim is unreliable (premultiplied halo): take the nearest interior colour
    soft = edge & (rgba[..., 3] < SOFT_ALPHA)
    good = mask & ~soft
    if soft.any() and good.any():
        _, (iy, ix) = ndimage.distance_transform_edt(~good, return_indices=True)
        rgb[soft] = rgb[iy[soft], ix[soft]]
    return np.dstack([rgb, mask.astype(np.uint8) * 255])


def solid_alpha(arr, erode=0, min_frac=0.0015):
    """Binarise alpha, optionally erode the rim, drop specks."""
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


def erode_for(scale):
    """Rim erosion in source pixels for a downscale of `scale` (hides key fringe)."""
    return int(min(6, max(1, round(0.35 / scale))))


def box_down(arr, size, ramp=False):
    """Area-average an RGBA array to `size` with colour taken from opaque pixels only."""
    w, h = size
    im = Image.fromarray(arr, "RGBA")
    if im.width > w * 4:
        im = im.resize((w * 4, h * 4), Image.LANCZOS)
    small = np.array(im.convert("RGBa").resize((w, h), Image.BOX).convert("RGBA")).astype(float)
    a = small[..., 3] / 255.0
    if ramp:
        a = np.clip((a - LOW) / (HIGH - LOW), 0.0, 1.0)
        small[..., 3] = a * 255.0
    else:
        small[..., 3] = (a > 0.5) * 255.0
    small[small[..., 3] == 0, :3] = 0
    return np.round(small).astype(np.uint8)


def fit(arr, box, canvas, anchor="center", ramp=False, scale=None):
    """Crop to content, scale to fit `box` (or by `scale`), paste on a transparent `canvas`."""
    x0, y0, x1, y1 = bbox(arr)
    s = scale or min(box[0] / (x1 - x0), box[1] / (y1 - y0))
    nw, nh = max(1, round((x1 - x0) * s)), max(1, round((y1 - y0) * s))
    crop = arr[y0:y1, x0:x1]
    small = box_down(crop, (nw, nh), ramp)
    out = Image.new("RGBA", canvas, (0, 0, 0, 0))
    ox = (canvas[0] - nw) // 2
    oy = (canvas[1] - nh) // 2 if anchor == "center" else canvas[1] - nh
    out.alpha_composite(Image.fromarray(small, "RGBA"), (ox, oy))
    return out


def split_row(arr, n=2, min_gap=6):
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
    assert len(groups) == n, "row split into %d parts, wanted %d" % (len(groups), n)
    return [arr[:, g0:g1] for g0, g1 in groups]


RING_GAIN = 0.78  # HPA-1280: the 2.6 model draws softer outlines than the walk sheet; see README


def darken_ring(arr, gain=RING_GAIN):
    """Scale the colour of the one-pixel silhouette outline by `gain` (alpha untouched)."""
    solid = arr[..., 3] > 0
    inner = ndimage.binary_erosion(solid, structure=ndimage.generate_binary_structure(2, 1), border_value=0)
    ring = solid & ~inner
    out = arr.copy()
    out[ring, :3] = np.round(arr[ring, :3] * gain).astype(np.uint8)
    return out
