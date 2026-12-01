#!/usr/bin/env python3
"""HPA-1363 contact sheet layout: rows of sprites whose footprints' south
corners share a screen row, for contact_sheet.gd."""
import json, math, os, sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "world-v2", "town")
META = json.load(open(os.path.join(HERE, "guides", "meta.json")))
RES = "res://assets/sprites/"
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))


def town(name, flip=False):
    w, h = META[name]["footprint"]
    return {"png": os.path.join(OUT, name + ".png"), "w": w, "h": h, "flip": flip}


FARMHOUSE = {"png": RES + "world-v2/cutouts/farmhouse.png", "w": 3, "h": 3, "offset": [-56, -192]}
BROADLEAF = {"png": RES + "world-v2/cutouts/broadleaf-tree.png", "w": 1, "h": 1}
TRUCK = {"png": RES + "kei-truck.png", "w": 1, "h": 1, "region": [0, 0, 96, 96], "scale": 1.0, "offset": [0, -48], "flip": True}
PLAYER = {"png": RES + "player-walk-2x.png", "w": 1, "h": 1, "region": [0, 0, 64, 96], "offset": [0, -40]}
VILLAGER = {"png": RES + "villagers-2x.png", "w": 1, "h": 1, "region": [64, 0, 64, 96], "offset": [0, -40]}


def size(it):
    if "region" in it:
        return it["region"][2], it["region"][3]
    p = it["png"]
    if p.startswith("res://"):
        p = os.path.join(REPO, p[6:])
    return Image.open(p).size


def bounds(it, ax, ay):
    s = it.get("scale", 0.5)
    W, H = size(it)
    off = it.get("offset", [0, -H / 2])
    cx, cy = ax + off[0] * s, ay + off[1] * s
    return cx - W * s / 2, cy - H * s / 2, cx + W * s / 2, cy + H * s / 2


def rows(spec, gap=24):
    """spec: list of rows (lists of items). Returns placed items and view."""
    placed, S, lo, hi = [], 0, [1e9, 1e9], [-1e9, -1e9]
    for r, row in enumerate(spec):
        # Row height: tallest sprite, so this row sits below the previous one.
        tall = max(-bounds(it, 0, 0)[1] for it in row)
        if r:
            S = math.ceil((S * 16 + tall + 24) / 16)
        xcur = 0
        for it in row:
            w, h = it["w"], it["h"]
            # south corner screen x = D * 32; anchor x = D*32 - (w - h) * 16
            x0, _, x1, _ = bounds(it, 0, 0)
            left = min(-w * 32, x0 - (w - h) * 16)  # relative to south x
            D = math.ceil((xcur - left) / 32)
            if (S + D) % 2:
                D += 1
            sx = D * 32
            right = max(h * 32, x1 - (w - h) * 16)
            xcur = sx + right + gap
            gx, gy = (S + D) // 2 - w, (S - D) // 2 - h
            ax, ay = sx - (w - h) * 16, S * 16
            b = bounds(it, ax, ay)
            lo = [min(lo[0], b[0], sx - w * 32), min(lo[1], b[1])]
            hi = [max(hi[0], b[2], sx + h * 32), max(hi[1], ay)]
            p = {k: v for k, v in it.items() if k in ("png", "flip", "offset", "region", "scale", "decal")}
            p["fp"] = [gx, gy, w, h]
            placed.append(p)
    m = 24
    view = [lo[0] - m, lo[1] - m, hi[0] - lo[0] + 2 * m, hi[1] - lo[1] + 2 * m]
    return placed, view


civic = [
    [town("station"), town("school"), town("market-hall")],
    [FARMHOUSE, TRUCK, town("seed-shop"), town("cafe")],
    [town("post-office"), town("koban"), PLAYER, VILLAGER, TRUCK],
]
homes = [
    [town("house-a"), town("house-a", True), town("house-b"), town("house-b", True), FARMHOUSE],
    [town("shop-house-a"), town("shop-house-a", True), town("shop-house-b"), town("shop-house-b", True), TRUCK, PLAYER],
    [town("bus-stop"), town("swing"), town("slide"), town("sandbox"), town("cherry-tree"), BROADLEAF],
    [town("street-lamp"), town("bicycle-rack"), town("nobori"), town("curve-mirror"), PLAYER, VILLAGER, TRUCK],
]
sheets = []
for name, spec in (("civic", civic), ("homes-props", homes)):
    items, view = rows(spec)
    for ground in ("paving", "grass"):
        sheets.append({"name": f"{name}-{ground}", "ground": ground, "view": view, "items": items})

# Decals: track along x behind the station and along y; crosswalks on a
# 3-cell road along x and a 2-cell road along y.
mats, items = {}, []
for x in range(-4, 12):
    for y in (-2, -1):
        mats[f"{x},{y}"] = "gravel"
    items.append({"png": os.path.join(OUT, "railway-track.png"), "fp": [x, -2, 1, 2], "decal": True})
for y in range(-4, 11):
    for x in (17, 18):
        mats[f"{x},{y}"] = "gravel"
    items.append({"png": os.path.join(OUT, "railway-track.png"), "fp": [17, y, 2, 1], "decal": True, "flip": True})
for x in range(-4, 12):
    for y in (5, 6, 7):
        mats[f"{x},{y}"] = "road"
for y in range(-4, 11):
    for x in (13, 14):
        mats[f"{x},{y}"] = "road"
items += [
    {"png": os.path.join(OUT, "crosswalk-road-x-3.png"), "fp": [4, 5, 2, 3], "decal": True},
    {"png": os.path.join(OUT, "crosswalk-road-y-2.png"), "fp": [13, 1, 2, 2], "decal": True},
    {"png": os.path.join(OUT, "station.png"), "fp": [0, 0, 7, 3]},
    {"png": os.path.join(OUT, "koban.png"), "fp": [8, 2, 2, 2]},
    {"png": os.path.join(OUT, "curve-mirror.png"), "fp": [12, 4, 1, 1]},
    {"png": os.path.join(OUT, "street-lamp.png"), "fp": [7, 4, 1, 1]},
    dict(PLAYER, fp=[5, 4, 1, 1]),
    dict(TRUCK, fp=[9, 6, 1, 1]),
]
for it in items:
    it.pop("w", None); it.pop("h", None)
sheets.append({"name": "decals-paving", "ground": "paving", "materials": mats,
               "view": [-420, -40, 1000, 470], "items": items})
for s in sheets:
    print(s["name"], [round(v) for v in s["view"]])
json.dump({"sheets": sheets}, open(os.path.join(HERE, "layout.json"), "w"), indent=1)
