#!/usr/bin/env python3
"""HPA-1279 contact sheets from the built runtime art.

    python sheets.py [out_dir] [assets_dir]       (default: ./sheets and ../..)

empty-room.png      the 10x8 floor, both back walls and the door at in-game scale (camera zoom 3: the 2x
                    art drawn at half scale with a smooth filter, 1.5 screen pixels per texel; the 1x
                    floor with nearest, 3 screen pixels per texel), with the farmer for scale.
furnished-room.png  the same room with the futon, all eight furniture pieces and the farmer.
pieces.png          every piece alone on the floor, with its footprint outlined.
icons.png           the eight bag icons at 4x (nearest) on a grey and on a dark backdrop.
Review captures live in the project files / Linear, not in git (this script is here so they can be remade).
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "..", "..")
FACE_H = 144
Z = 3                  # camera zoom
K = Z / 2.0            # screen pixels per texel of 2x art
FONT = ImageFont.load_default(size=22)
BACK = (24, 22, 30, 255)
CELLS = (10, 8)
# name: (folder, footprint w x h, cell x, cell y, flip)
FURNITURE = {
    "futon": ("house", (2, 1), 4, 0, False),
    "tatami-mat": ("cutouts", (2, 2), 3, 3, False),
    "low-table": ("cutouts", (2, 1), 3, 3, False),
    "floor-cushion": ("cutouts", (1, 1), 3, 4, False),
    "floor-cushion-2": ("cutouts", (1, 1), 4, 4, False),
    "bamboo-shelf": ("cutouts", (1, 1), 0, 2, False),
    "paper-lantern": ("cutouts", (1, 1), 0, 0, False),
    "folding-screen": ("cutouts", (2, 1), 2, 0, False),
    "stone-lantern": ("cutouts", (1, 1), 9, 4, False),
    "clay-brazier": ("cutouts", (1, 1), 7, 5, False),
}
ICONS = ["tatami-mat", "low-table", "floor-cushion", "bamboo-shelf", "paper-lantern", "folding-screen",
         "stone-lantern", "clay-brazier"]


def load(rel):
    return Image.open(os.path.join(ASSETS, rel)).convert("RGBA")


def smooth(im, flip=False):
    im = im.transpose(Image.FLIP_LEFT_RIGHT) if flip else im
    return im.resize((round(im.width * K), round(im.height * K)), Image.BILINEAR)


def P(x, y):
    """Screen position (1x world px, relative to the room's north corner) of floor point (x, y)."""
    return ((x - y) * 32.0, (x + y) * 16.0)


class Room:
    def __init__(self, cells=CELLS, margin=(40, 40)):
        self.cells = cells
        w, h = cells
        self.width = int(((w + h) * 32 + 64) * Z) + 2 * margin[0]
        self.height = int(((w + h) * 16 + FACE_H // 2 + 40) * Z) + 2 * margin[1]
        self.origin = (margin[0] + h * 32 * Z + 32 * Z, margin[1] + (FACE_H // 2 + 8) * Z)
        self.img = Image.new("RGBA", (self.width, self.height), BACK)
        self.later = []

    def screen(self, x, y):
        px, py = P(x, y)
        return self.origin[0] + px * Z, self.origin[1] + py * Z

    def floor(self):
        sheet = load("sprites/world-v2/house/floor-phases.png")
        tiles = [sheet.crop((k * 64, 0, k * 64 + 64, 32)).resize((64 * Z, 32 * Z), Image.NEAREST) for k in range(4)]
        for cy in range(self.cells[1]):
            for cx in range(self.cells[0]):
                sx, sy = self.screen(cx, cy)
                self.img.alpha_composite(tiles[(cx % 2) + 2 * (cy % 2)], (round(sx - 32 * Z), round(sy)))

    def walls(self, door_bay=3):
        w, h = self.cells
        nx, ny = self.screen(0, 0)
        right = smooth(load("sprites/world-v2/house/wall-right.png"))
        left = smooth(load("sprites/world-v2/house/wall-left.png"))
        self.img.alpha_composite(left, (round(nx - left.width), round(ny - FACE_H * K)))
        self.img.alpha_composite(right, (round(nx), round(ny - FACE_H * K)))
        if door_bay is not None:
            door = smooth(load("sprites/world-v2/house/door-right.png"))
            c = 2 * door_bay
            self.img.alpha_composite(door, (round(nx + 64 * c * K), round(ny - FACE_H * K + 32 * c * K)))

    def anchor(self, footprint, cell):
        (fw, fh), (cx, cy) = footprint, cell
        sx, sy = self.screen(cx + fw, cy + fh)
        return sx - (fw - fh) * 16 * Z, sy

    def add(self, name, folder, footprint, cell, flip=False, flat=False):
        im = smooth(load("sprites/world-v2/%s/%s.png" % (folder, name.split("-2")[0] if name.endswith("-2") else name)), flip)
        fp = footprint[::-1] if flip else footprint
        ax, ay = self.anchor(fp, cell)
        self.later.append((0 if flat else 1, ay, im, (round(ax - im.width / 2), round(ay - im.height))))

    def farmer(self, x, y):
        sheet = load("sprites/player-walk-2x.png")
        frame = sheet.crop((0, 0, 64, 96))
        im = smooth(frame)
        sx, sy = self.screen(x, y)
        self.later.append((1, sy, im, (round(sx - im.width / 2), round(sy + 8 * K - im.height))))

    def draw(self):
        for _, _, im, pos in sorted(self.later, key=lambda t: (t[0], t[1])):
            self.img.alpha_composite(im, pos)
        return self.img.convert("RGB")


def empty_room():
    r = Room()
    r.floor()
    r.walls()
    r.farmer(4.5, 5.5)
    return r.draw()


def furnished_room():
    r = Room()
    r.floor()
    r.walls()
    for name, (folder, fp, cx, cy, flip) in FURNITURE.items():
        r.add(name, folder, fp, (cx, cy), flip, flat=name == "tatami-mat")
    r.add("futon", "house", (2, 1), (0, 5), flip=True)  # mirrored: 1x2, head toward the back
    r.farmer(5.5, 6.5)
    return r.draw()


def pieces():
    names = ["futon", "tatami-mat", "low-table", "floor-cushion", "bamboo-shelf", "paper-lantern",
             "folding-screen", "stone-lantern", "clay-brazier"]
    cols = 3
    cw, ch = 560, 470
    sheet = Image.new("RGBA", (cols * cw, 3 * ch), (150, 120, 90, 255))
    d = ImageDraw.Draw(sheet)
    for i, name in enumerate(names):
        folder, fp, *_ = FURNITURE[name]
        im = smooth(load("sprites/world-v2/%s/%s.png" % (folder, name)))
        ox, oy = (i % cols) * cw + cw // 2, (i // cols) * ch + ch - 70
        w, h = fp
        sx, sy = ox + (w - h) * 16 * Z, oy
        pts = [(sx, sy), (sx - w * 32 * Z, sy - w * 16 * Z), (sx - w * 32 * Z + h * 32 * Z, sy - (w + h) * 16 * Z),
               (sx + h * 32 * Z, sy - h * 16 * Z)]
        d.polygon(pts, outline=(255, 255, 255, 200))
        sheet.alpha_composite(im, (round(ox - im.width / 2), round(oy - im.height)))
        d.text((i % cols * cw + 14, (i // cols) * ch + 10), name, fill=(250, 246, 232, 255), font=FONT)
    return sheet.convert("RGB")


def icons():
    scale, pad, cols = 4, 28, 4
    rows = (len(ICONS) + cols - 1) // cols
    cell = 64 * scale + pad
    sheet = Image.new("RGBA", (cols * cell + pad, rows * (cell + 34) + pad), (150, 150, 150, 255))
    d = ImageDraw.Draw(sheet)
    for i, name in enumerate(ICONS):
        x, y = pad + (i % cols) * cell, pad + (i // cols) * (cell + 34)
        d.rectangle((x - 4, y - 4, x + 64 * scale + 3, y + 64 * scale + 3), fill=(40, 44, 58, 255))
        sheet.alpha_composite(load("ui/icons/%s.png" % name).resize((64 * scale, 64 * scale), Image.NEAREST), (x, y))
        d.text((x, y + 64 * scale + 6), name, fill=(20, 20, 20, 255), font=FONT)
    return sheet


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "sheets")
    os.makedirs(out, exist_ok=True)
    empty_room().save(os.path.join(out, "empty-room.png"))
    furnished_room().save(os.path.join(out, "furnished-room.png"))
    pieces().save(os.path.join(out, "pieces.png"))
    icons().convert("RGB").save(os.path.join(out, "icons.png"))


if __name__ == "__main__":
    main()
