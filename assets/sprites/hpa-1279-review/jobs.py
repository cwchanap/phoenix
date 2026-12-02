#!/usr/bin/env python3
"""HPA-1279: write guides/, refs/ and jobs.json, the Image API jobs for the house interior.

    python jobs.py        # needs numpy and Pillow; imports Guide from ../hpa-1363-review/guides.py

Twenty-five jobs (twenty, plus five `iconm-*` icon redraws made from the built sprites).
Furniture is drawn over a flat massing guide in the game's 2:1 projection at the piece's exact footprint (the HPA-1363 recipe: the model follows the guide closely). Flat things
are drawn from above and projected, walls are drawn straight-on and sheared, so their geometry
is exact; build.py does the projection.

    floor         seamless top-down wooden plank floor                      ref-ground      1024x1024
    tatami        top-down two-mat 2x2 tatami                               guide + ground  1024x1024
    wall-right    10-cell back wall, plaster between dark timber posts      guide + house   1536x1024
    wall-left     8-cell back wall with one window                          guide + house   1536x1024
    door          one 2-cell bay holding a sliding front door               guide + house   1024x1024
    futon, low-table, floor-cushion, bamboo-shelf, paper-lantern,
    folding-screen, clay-brazier    iso furniture over a massing guide      guide + props   1024 / 1536
    icon-<piece>  eight 64x64 bag icons (the stone lantern too)             ref-icons       1024x1024
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(HERE, "..", "hpa-1363-review"))
from guides import Guide, shade  # noqa: E402  (HPA-1363 massing-guide renderer)

MAGENTA = (255, 0, 255)
FACE_H = 144          # wall height in 2x texels (72 world px); build.py and sheets.py use the same
F = FACE_H / 112      # the wall layout below was drawn for 112 texels
COMPRESS = 2 / math.sqrt(5)
NAT = 64 / COMPRESS   # elevation pixels per cell along a wall, at the 2x texel scale

WOOD = (150, 98, 58)
DARK = (70, 50, 40)
INDIGO = (52, 72, 124)
CREAM = (238, 228, 196)
PLASTER = (224, 206, 170)
BEAM = (62, 42, 32)
POST = (84, 58, 42)
SKIRT = (110, 76, 50)
STONE = (150, 146, 140)
BAMBOO = (196, 190, 96)
RUSH = (176, 190, 120)


# ---------------------------------------------------------------- iso guides

def cyl(g, x, y, z0, z1, r, col):
    """A vertical cylinder: ellipse base, side rectangle, ellipse top (guide units)."""
    rx, ry = 45.25 * r, 22.63 * r
    cx, base = (x - y) * 32.0, (x + y) * 16.0
    g.ops.append(("poly", [(cx - rx, base - z0), (cx + rx, base - z0), (cx + rx, base - z1), (cx - rx, base - z1)], shade(col, 1.0)))
    g.ops.append(("ell", cx, base - z0, rx, ry, shade(col, 1.0)))
    g.ops.append(("ell", cx, base - z1, rx, ry, shade(col, 1.15)))


def low_table():
    g = Guide(2, 1)
    for x, y in ((0.2, 0.2), (1.7, 0.2), (0.2, 0.72), (1.7, 0.72)):
        g.box(x, y, x + 0.1, y + 0.08, 0, 12, DARK)
    g.box(0.06, 0.08, 1.94, 0.92, 12, 16, WOOD)
    return g


def floor_cushion():
    g = Guide(1, 1)
    g.box(0.2, 0.2, 0.8, 0.8, 0, 7, INDIGO)
    return g


def bamboo_shelf():
    g = Guide(1, 1)
    for x, y in ((0.18, 0.28), (0.82, 0.28)):
        g.pole(x, y, 0, 42, 3, BAMBOO)
    for z in (4, 16, 28, 40):
        g.box(0.12, 0.22, 0.88, 0.78, z, z + 2, (214, 200, 130))
    g.box(0.3, 0.4, 0.5, 0.6, 18, 26, (190, 110, 80))     # a pot
    g.box(0.55, 0.4, 0.8, 0.62, 6, 12, INDIGO)             # a folded cloth
    g.box(0.3, 0.4, 0.6, 0.6, 30, 34, (196, 170, 120))     # a tray
    for x, y in ((0.18, 0.72), (0.82, 0.72)):
        g.pole(x, y, 0, 42, 3, BAMBOO)
    return g


def paper_lantern():
    g = Guide(1, 1)
    g.box(0.26, 0.26, 0.74, 0.74, 0, 8, DARK)
    g.box(0.3, 0.3, 0.7, 0.7, 8, 36, (246, 222, 140))
    g.box(0.25, 0.25, 0.75, 0.75, 36, 40, DARK)
    return g


def folding_screen():
    g = Guide(2, 1)
    xs = [0.06, 0.53, 1.0, 1.47, 1.94]
    ys = [0.4, 0.6, 0.4, 0.6, 0.4]
    for i in range(4):
        col = CREAM if i % 2 == 0 else shade(CREAM, 0.82)
        g.poly([(xs[i], ys[i], 0), (xs[i + 1], ys[i + 1], 0), (xs[i + 1], ys[i + 1], 42), (xs[i], ys[i], 42)], col)
        g.line((xs[i], ys[i], 42), (xs[i + 1], ys[i + 1], 42), 2, DARK)
        g.line((xs[i], ys[i], 0), (xs[i + 1], ys[i + 1], 0), 2, DARK)
    for x, y in zip(xs, ys):
        g.pole(x, y, 0, 42, 2, DARK)
    return g


def clay_brazier():
    g = Guide(1, 1)
    cyl(g, 0.5, 0.5, 0, 20, 0.34, (176, 108, 72))
    g.ell(0.5, 0.5, 19, 15, 7, (200, 80, 40))
    return g


def futon():
    g = Guide(2, 1)
    g.box(0.06, 0.1, 1.94, 0.9, 0, 5, (236, 232, 220))     # mattress
    g.box(0.56, 0.12, 1.92, 0.88, 5, 9, INDIGO)             # duvet
    g.box(0.1, 0.2, 0.5, 0.8, 5, 12, (250, 248, 240))      # pillow
    return g


IMAGE_NOTE = (
    "The first image is a flat-shaded massing guide drawn in this game's exact 2:1 isometric projection. It fixes "
    "the subject's footprint, position on the canvas, size and height. Paint the finished subject over it: keep "
    "the same base corners on the same ground diamond and the same outline and proportions within a few pixels. "
    "The guide's flat colours only hint at the intended colours and shapes; replace its flat shading with full "
    "pixel-art detail and texture, and do not draw the guide's dark construction lines."
)
STYLE = (
    "Style: refined 16-bit Japanese farming-RPG pixel art that matches the farmhouse and props in the second image "
    "exactly in palette, outline weight, shading and light direction (light from the top left, so the lower-left "
    "faces are lit and the lower-right faces are in soft shade): warm earthy saturated colours, dark brown outlines "
    "about one art pixel wide, crisp square pixel clusters on one regular grid, shading in flat colour steps, no "
    "anti-aliasing, no blur, no soft gradients, no painterly brushwork. The second image is a contact sheet on a "
    "grey backdrop, so copy its style only, not its subjects or its backdrop. No text, letters or numbers."
)
KEY = (
    "Background: one flat solid pure magenta (#FF00FF) fill everywhere outside the subject, exactly like the guide. "
    "No ground, floor, grass or base tile, no cast shadow, no gradient, no frame. Do not use magenta or hot pink "
    "anywhere in the subject itself."
)
MIRROR = (
    "The game also shows this sprite mirrored left to right, so keep the lighting soft and the design free of "
    "text and of details that would look wrong when flipped."
)
ROOM = (
    "It is indoor furniture for the inside of an old Japanese farmhouse, in warm honey-brown wood, cream paper and "
    "indigo cloth that match the farmhouse in the second image. "
)

# id: (guide builder, canvas, subject text)
PIECES = {
    "low-table": (low_table, (1536, 1024),
        "A low Japanese tea table (chabudai) on a 2 by 1 cell footprint, its long side running toward the lower "
        "right: a plain rectangular tabletop of warm honey-brown wood with visible wood grain and a slightly darker "
        "edge, on four short chunky square legs, about knee height. Nothing on top of it."),
    "floor-cushion": (floor_cushion, (1024, 1024),
        "A square floor cushion (zabuton) on a 1 by 1 cell footprint: a plump flat square cushion of indigo-blue "
        "cotton with tidy piped edges, a small tufted button at the centre and cream stitching, resting directly "
        "on the floor."),
    "bamboo-shelf": (bamboo_shelf, (1024, 1024),
        "A small free-standing open bamboo shelving unit on a 1 by 1 cell footprint: four pale yellow-green bamboo "
        "poles with clear segment nodes as corner posts and four flat shelves of split bamboo slats, with a few "
        "small things on the shelves: a little terracotta pot with a green sprout, a folded indigo cloth and a "
        "wooden tray. Open at the front and the sides."),
    "paper-lantern": (paper_lantern, (1024, 1024),
        "A Japanese floor paper lantern (andon) on a 1 by 1 cell footprint: a tall square lantern with a dark wood "
        "base and a dark wood frame, every side panel glowing warm cream-yellow washi paper with fine wooden "
        "lattice lines, and a flat dark wooden cap on top. It is lit, with a soft yellow glow inside the paper "
        "only and no light cast on the floor."),
    "folding-screen": (folding_screen, (1536, 1024),
        "A four-panel Japanese folding screen (byobu) on a 2 by 1 cell footprint, standing in a zigzag as the guide "
        "shows, the long side running toward the lower right. Dark wood frame, cream washi paper panels painted "
        "with a simple pine and distant mountain landscape in muted blue, green and gold. No text."),
    "clay-brazier": (clay_brazier, (1024, 1024),
        "A Japanese clay brazier (hibachi) on a 1 by 1 cell footprint: a round squat terracotta-brown clay pot with "
        "a thick rim, a bed of glowing orange-red charcoal and grey ash inside it, and a pair of iron tongs "
        "leaning on the rim. Knee height. No flames and no smoke."),
    "futon": (futon, (1536, 1024),
        "A Japanese futon bed laid directly on the floor, a 2 by 1 cell footprint with the head end at the upper "
        "left: a thick white mattress with a visible edge, a rumpled indigo-blue quilted duvet covering the "
        "lower-right two thirds, a white sheet folded over the duvet's top edge, and a plump white pillow at the "
        "head end. Soft and inviting."),
}

# --------------------------------------------------------------- flat guides


def elevation(cells, canvas, window_bay=None, door=False, fill=0.94):
    """Straight-on guide of an inside wall `cells` long (the strip fills `fill` of the width)."""
    W, H = canvas
    cw = W * fill
    ch = cw * FACE_H / (NAT * cells)
    x0, y0 = (W - cw) / 2, (H - ch) / 2
    im = Image.new("RGB", canvas, MAGENTA)
    d = ImageDraw.Draw(im)
    u = ch / FACE_H                      # canvas pixels per texel of wall height
    cell = cw / cells                    # canvas pixels per cell along the wall
    d.rectangle([x0, y0, x0 + cw, y0 + ch], fill=PLASTER)
    d.rectangle([x0, y0, x0 + cw, y0 + 12 * F * u], fill=BEAM)                # top beam
    d.rectangle([x0, y0 + ch - 10 * F * u, x0 + cw, y0 + ch], fill=SKIRT)     # skirting
    half = 0.095 * cell
    for i in range(0, cells + 1, 2):                                          # posts on every bay edge
        cx = x0 + i * cell
        d.rectangle([max(x0, cx - half), y0, min(x0 + cw, cx + half), y0 + ch], fill=POST)
    if window_bay is not None:
        cx = x0 + (2 * window_bay + 1) * cell
        wx0, wx1 = cx - 0.7 * cell, cx + 0.7 * cell
        wy0, wy1 = y0 + (FACE_H - 92 * F) * u, y0 + (FACE_H - 40 * F) * u
        d.rectangle([wx0 - 4 * F * u, wy0 - 4 * F * u, wx1 + 4 * F * u, wy1 + 6 * F * u], fill=DARK)
        d.rectangle([wx0, wy0, wx1, wy1], fill=(240, 232, 205))
        for k in (1, 2):                                                      # lattice
            d.line([wx0 + k * (wx1 - wx0) / 3, wy0, wx0 + k * (wx1 - wx0) / 3, wy1], fill=DARK, width=max(2, int(2 * u)))
        d.line([wx0, (wy0 + wy1) / 2, wx1, (wy0 + wy1) / 2], fill=DARK, width=max(2, int(2 * u)))
    if door:
        cx = x0 + cw / 2
        dx0, dx1 = cx - 0.78 * cell, cx + 0.78 * cell
        dy0, dy1 = y0 + (FACE_H - 98 * F) * u, y0 + ch - 8 * F * u
        d.rectangle([dx0 - 5 * F * u, dy0 - 5 * F * u, dx1 + 5 * F * u, dy1], fill=DARK)
        for a, b in ((dx0, cx), (cx, dx1)):                                   # two sliding panels
            d.rectangle([a + 2 * u, dy0, b - 2 * u, dy1], fill=WOOD)
            d.rectangle([a + 8 * u, dy0 + 8 * u, b - 8 * u, (dy0 + dy1) / 2 - 3 * u], fill=CREAM)
            d.rectangle([a + 8 * u, (dy0 + dy1) / 2 + 3 * u, b - 8 * u, dy1 - 8 * u], fill=(190, 150, 100))
        d.rectangle([dx0 - 8 * F * u, dy1, dx1 + 8 * F * u, y0 + ch], fill=STONE) # stone step
    return im


def tatami_guide(size=1024):
    im = Image.new("RGB", (size, size), MAGENTA)
    d = ImageDraw.Draw(im)
    m = int(size * 0.12)
    s = size - 2 * m
    for k, col in enumerate(((176, 190, 120), (166, 182, 112))):
        x0 = m + k * s // 2
        d.rectangle([x0, m, x0 + s // 2, m + s], fill=col, outline=(40, 40, 70), width=6)
    return im


# ------------------------------------------------------------------ ref sheets

def refs():
    C = os.path.join(REPO, "assets/sprites/world-v2/cutouts/")
    U = os.path.join(REPO, "assets/ui/")
    G = os.path.join(REPO, "assets/sprites/world-v2/ground/")
    os.makedirs(os.path.join(HERE, "refs"), exist_ok=True)

    def load(p):
        return Image.open(p).convert("RGBA")

    def scaled(im, k):
        return im.resize((int(im.width * k), int(im.height * k)), Image.NEAREST)

    def row_sheet(rows, size, name):
        sheet = Image.new("RGB", size, (150, 150, 150))
        y = 24
        for row in rows:
            ims = [scaled(load(C + n + ".png"), k) for n, k in row]
            x = (size[0] - sum(i.width for i in ims) - 24 * (len(ims) - 1)) // 2
            h = max(i.height for i in ims)
            for im in ims:
                sheet.paste(im, (x, y + h - im.height), im)
                x += im.width + 24
            y += h + 24
        sheet.save(os.path.join(HERE, "refs", name))

    row_sheet([[("farmhouse", 1.0), ("laundry", 1.5), ("build-board", 1.5), ("stone-lantern", 1.5)],
               [("bench", 1.5), ("barrel", 1.5), ("crates", 1.5), ("mailbox", 1.5)]], (1536, 1024), "ref-props.png")
    row_sheet([[("farmhouse", 2.6)]], (1536, 1024), "ref-house.png")
    sheet = Image.new("RGB", (1536, 1024), (150, 150, 150))
    for i, n in enumerate(["paving-phases", "gravel-phases", "grass-phases"]):
        im = scaled(load(G + n + ".png"), 5)
        sheet.paste(im, (48, 48 + i * 200), im)
    pier = scaled(load(C + "pier.png"), 2.5)
    sheet.paste(pier, (800, 440), pier)
    sheet.save(os.path.join(HERE, "refs", "ref-ground.png"))

    icons = ["icons/light-hoe", "icons/harvest-basket", "icons/parcel",
             "crops/turnip", "crops/potato", "crops/pumpkin", "crops/komatsuna", "crops/eggplant", "crops/melon"]
    tiles = [scaled(load(U + i + ".png"), 6) for i in icons]
    cw = max(t.width for t in tiles)
    pad = 32
    sheet = Image.new("RGB", (3 * (cw + pad) + pad,) * 2, (170, 170, 170))
    for i, t in enumerate(tiles):
        sheet.paste(t, (pad + (i % 3) * (cw + pad), pad + (i // 3) * (cw + pad)), t)
    sheet.save(os.path.join(HERE, "refs", "ref-icons.png"))


# ----------------------------------------------------------------------- jobs

WALL = (
    "The inside face of one wall of an old Japanese farmhouse for a cozy isometric farming game, seen STRAIGHT ON "
    "(a flat front elevation: no perspective, nothing drawn on a diagonal, no floor, no ceiling, no room). "
    "The first image is a flat colour guide of the wall: a thick dark timber beam along the top, a low wooden "
    "skirting board along the bottom, sand-cream plaster between, and dark timber posts at regular intervals "
    "(the posts at the two ends are cut in half by the canvas edge of the strip). Paint the finished wall over it "
    "with the strip in exactly the same position and size, and keep every post, the beam and the skirting where "
    "the guide has them. The plaster is a warm cream with subtle trowel texture, a few hairline cracks and faint "
    "stains; the timber is dark brown with wood grain and a few nail heads; it matches the farmhouse walls and "
    "timber in the second image in palette and detail. Lit evenly, no cast shadows. "
)


def jobs():
    out = []
    os.makedirs(os.path.join(HERE, "guides"), exist_ok=True)
    meta = {}

    def save_guide(name, im):
        im.save(os.path.join(HERE, "guides", name + ".png"))

    out.append(dict(
        id="floor", images=["refs/ref-ground.png"], size="1024x1024",
        prompt="A seamless tileable texture of old wooden plank flooring seen from directly above (top-down, "
               "orthographic, no perspective): about eleven straight boards of warm honey-brown wood running "
               "horizontally, each a little different in tone with visible wood grain, knots, pale joints where "
               "board ends meet staggered between rows, a few nail heads and fine dark gaps between boards. Worn "
               "and polished like an old farmhouse floor. The texture fills the whole canvas edge to edge with no "
               "border, no vignette, no shadow, no objects and no lighting gradient. Pixel art in the same palette "
               "and texture style as the ground tiles in the second image (copy their style only), crisp square "
               "pixel clusters, flat colour steps, no anti-aliasing."))

    save_guide("tatami", tatami_guide())
    out.append(dict(
        id="tatami", images=["guides/tatami.png", "refs/ref-ground.png"], size="1024x1024",
        prompt="The first image is a flat guide: two tatami mats side by side forming a square, seen from "
               "directly above on a magenta background. Paint the finished tatami over it, keeping the same square "
               "and the same two mats (top-down, orthographic, no perspective): each mat is a long rectangle "
               "running up and down, woven rush in pale green-gold with fine lengthwise weave lines and slight "
               "tone variation, with a dark indigo cloth border (heri) along both long edges of each mat and a "
               "neat seam between the two mats. Pixel art in the same style as the ground tiles in the second "
               "image (copy their palette and texture style only). Crisp square pixel clusters, flat colour "
               "steps, no anti-aliasing, no shadow, no text. Background: one flat solid pure magenta (#FF00FF) "
               "fill outside the square, exactly like the guide."))

    wall_style = STYLE.replace("the farmhouse and props", "the farmhouse")
    for name, cells, bay, text in (
        ("wall-right", 10, None,
         "This wall is 10 cells long. It is plain between the posts, with no window and no door, so furniture can "
         "stand against it."),
        ("wall-left", 8, 1,
         "This wall is 8 cells long and has exactly one window, in the second bay as the guide shows: a "
         "wooden-framed shoji window of cream paper panels with a lattice, a thin wooden sill, and nothing "
         "visible outside it. Everywhere else it is plain plaster between the posts."),
    ):
        save_guide(name, elevation(cells, (1536, 1024), window_bay=bay))
        out.append(dict(id=name, images=["guides/%s.png" % name, "refs/ref-house.png"], size="1536x1024",
                        prompt=WALL + text + " " + wall_style + " " + KEY))
    save_guide("door", elevation(2, (1024, 1024), door=True, fill=0.82))
    out.append(dict(
        id="door", images=["guides/door.png", "refs/ref-house.png"], size="1024x1024",
        prompt=WALL.replace("one wall of", "one two-cell bay of a wall of") +
               "This bay holds the front door, seen from inside: a pair of wooden sliding doors (hikido) in a dark "
               "timber frame, each panel a warm wood lattice with a cream frosted washi paper pane above and "
               "solid wood boards below, a heavy lintel just under the top beam, and a worn grey stone step "
               "across the bottom as the guide shows. " + wall_style + " " + KEY))

    for name, (build, canvas, text) in PIECES.items():
        g = build()
        im, m = g.render(canvas, 0.8 if g.w + g.h > 2 else 0.72, MAGENTA)
        save_guide(name, im)
        m.update({"footprint": [g.w, g.h], "canvas": list(canvas)})
        meta[name] = m
        out.append(dict(id=name, images=["guides/%s.png" % name, "refs/ref-props.png"],
                        size="%dx%d" % canvas,
                        prompt=" ".join([text, ROOM, IMAGE_NOTE, STYLE, KEY, MIRROR])))

    ICON_NOTE = (
        "This is a 64 by 64 pixel inventory item icon with the same framing, size on canvas, detail level and "
        "highlight as the reference icons (the Light Hoe, the Harvest Basket, the Parcel and the six crops), drawn "
        "slightly from above like them. Draw ONE subject, centred, filling about 80 percent of the canvas with "
        "empty space all round. ")
    ICON_STYLE = (
        "Style: refined 16-bit Japanese farming-RPG pixel art that matches the reference image exactly in palette, "
        "outline weight, shading and light direction (light from the top left): warm earthy saturated colours, "
        "dark brown outlines about one art pixel wide, crisp square pixel clusters on one regular grid, shading in "
        "flat colour steps, no anti-aliasing, no blur, no soft gradients, no painterly brushwork. The reference "
        "image is a contact sheet of art already in the game on a grey backdrop, so copy its style only, never its "
        "subjects, its layout or its backdrop. No text, letters, numbers, frame, border or cast shadow.")
    icons = {
        "tatami": "Item: tatami mat. A single woven rush tatami mat seen from above at a slight angle: pale "
                  "green-gold weave with a dark indigo cloth border along its long edges, lying flat.",
        "low-table": "Item: low table. A low rectangular honey-brown wooden tea table on four short chunky legs, "
                     "plain top, seen from slightly above.",
        "floor-cushion": "Item: floor cushion. One plump square indigo-blue zabuton cushion with a small tufted "
                         "button at the centre and cream piping.",
        "bamboo-shelf": "Item: bamboo shelf. A small open shelving unit of pale yellow-green bamboo poles with "
                        "three slatted shelves holding a tiny terracotta pot with a green sprout and a folded "
                        "indigo cloth.",
        "paper-lantern": "Item: paper lantern. A tall square Japanese floor lantern (andon) with a dark wood frame "
                         "and glowing warm cream-yellow paper panels.",
        "folding-screen": "Item: folding screen. A four-panel Japanese folding screen (byobu) in a zigzag, dark "
                          "wood frame, cream paper panels with a simple blue-green mountain painting.",
        "stone-lantern": "Item: stone lantern. A small grey granite Japanese garden lantern (tourou) with a flat "
                         "cap, a lit warm-yellow window and a stacked stone base, in the style of the one in the "
                         "farm scenery.",
        "clay-brazier": "Item: clay brazier. A round squat terracotta clay hibachi pot with a thick rim, glowing "
                        "orange-red charcoal inside and iron tongs resting on the rim.",
    }
    for key, text in icons.items():
        out.append(dict(id="icon-" + key, images=["refs/ref-icons.png"], size="1024x1024",
                        prompt=ICON_NOTE + text + " " + ICON_STYLE + " " + KEY.replace("exactly like the guide", "")))
    # Second pass: the icons that did not match their placed sprite are redrawn from the built sprite.
    # Needs the sprites to exist (python build.py first), so it only runs when they do.
    for key in ("tatami-mat", "low-table", "bamboo-shelf", "paper-lantern", "clay-brazier"):
        src = os.path.join(REPO, "assets/sprites/world-v2/cutouts/%s.png" % key)
        if not os.path.exists(src):
            continue
        sprite = Image.open(src).convert("RGBA")
        k = min(900 / sprite.width, 900 / sprite.height)
        sprite = sprite.resize((round(sprite.width * k), round(sprite.height * k)), Image.LANCZOS)
        sheet = Image.new("RGB", (1024, 1024), (150, 150, 150))
        sheet.paste(sprite, ((1024 - sprite.width) // 2, (1024 - sprite.height) // 2), sprite)
        sheet.save(os.path.join(HERE, "refs", "sprite-%s.png" % key))
        extra = (" The piece is a patch of two woven tatami mats side by side forming a square: draw that whole "
                 "two-mat patch, not a single mat." if key == "tatami-mat" else "")
        out.append(dict(
            id="iconm-" + key, images=["refs/sprite-%s.png" % key, "refs/ref-icons.png"], size="1024x1024",
            prompt="The first image is the finished in-game sprite of a piece of furniture for a cozy isometric "
                   "farming game, on a grey backdrop. Draw the bag inventory icon of exactly that piece: the same "
                   "object with the same design, shape, colours and details, redrawn as a 64 by 64 pixel icon with "
                   "the same framing, size on canvas, detail level and highlight as the reference icons in the "
                   "second image (the Light Hoe, the Harvest Basket, the Parcel and the six crops), drawn slightly "
                   "from above like them. Draw ONE subject, centred, filling about 80 percent of the canvas with "
                   "empty space all round." + extra + " " + ICON_STYLE.replace("the reference image", "the second image") +
                   " " + KEY.replace("exactly like the guide", "")))
    json.dump(meta, open(os.path.join(HERE, "guides", "meta.json"), "w"), indent=1)
    return out


def main():
    refs()
    data = jobs()
    with open(os.path.join(HERE, "jobs.json"), "w", encoding="utf-8") as fh:
        json.dump(data, fh, ensure_ascii=False, indent=1)
        fh.write("\n")
    print("wrote %d jobs" % len(data))


if __name__ == "__main__":
    main()
