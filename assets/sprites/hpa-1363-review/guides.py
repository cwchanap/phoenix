#!/usr/bin/env python3
"""HPA-1363: render isometric massing guides and write jobs.json for codex.

Geometry is in game units: x/y in cells, z in 1x screen pixels. The game
projects (x, y, z) to ((x - y) * 32, (x + y) * 16 - z). Every guide is drawn
relative to the frame anchor the build uses: the footprint's horizontal centre
on the south corner's row.
"""
import json
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.environ.get("REPO", os.path.abspath(os.path.join(HERE, "..", "..", "..")))
MAGENTA = (255, 0, 255)
CYAN = (0, 255, 255)


def P(x, y, z):
    return ((x - y) * 32.0, (x + y) * 16.0 - z)


def shade(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c)


class Guide:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.ops = []  # ("poly", pts2d, col) | ("ell", cx, cy, rx, ry, col) | ("line", p, q, width, col)

    def poly(self, pts, col):
        self.ops.append(("poly", [P(*p) for p in pts], col))

    def box(self, x0, y0, x1, y1, z0, z1, col):
        self.poly([(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)], shade(col, 1.0))
        self.poly([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], shade(col, 0.72))
        self.poly([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], shade(col, 1.12))

    def face_y(self, y, x0, x1, z0, z1, col):  # rectangle on a +y facing wall
        self.poly([(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)], col)

    def face_x(self, x, y0, y1, z0, z1, col):  # rectangle on a +x facing wall
        self.poly([(x, y0, z0), (x, y1, z0), (x, y1, z1), (x, y0, z1)], shade(col, 0.8))

    def hip(self, x0, y0, x1, y1, z, rise, col):
        zr = z + rise
        if x1 - x0 >= y1 - y0:
            d = (y1 - y0) / 2
            ry = (y0 + y1) / 2
            r0, r1 = (x0 + d, ry, zr), (x1 - d, ry, zr)
        else:
            d = (x1 - x0) / 2
            rx = (x0 + x1) / 2
            r0, r1 = (rx, y0 + d, zr), (rx, y1 - d, zr)
        a, b, c, e = (x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)
        if x1 - x0 >= y1 - y0:
            self.poly([a, b, r1, r0], shade(col, 1.2))   # back slope
            self.poly([a, e, r0], shade(col, 1.1))       # west end
            self.poly([e, c, r1, r0], shade(col, 1.0))   # front (+y) slope
            self.poly([b, c, r1], shade(col, 0.78))      # east (+x) end
        else:
            self.poly([a, e, r1, r0], shade(col, 1.1))   # west slope
            self.poly([a, b, r0], shade(col, 1.2))       # north end
            self.poly([e, c, r1], shade(col, 1.0))       # south (+y) end
            self.poly([b, c, r1, r0], shade(col, 0.78))  # east (+x) slope

    def gable_x(self, x0, y0, x1, y1, z, rise, col, wall=None):
        """Ridge along x; the triangular gable faces +x."""
        ry, zr = (y0 + y1) / 2, z + rise
        self.poly([(x0, y0, z), (x1, y0, z), (x1, ry, zr), (x0, ry, zr)], shade(col, 1.2))
        if wall:
            wx = x1 - 0.12
            self.poly([(wx, y0 + 0.1, z), (wx, y1 - 0.1, z), (wx, ry, zr - 4)], shade(wall, 0.72))
        self.poly([(x0, y1, z), (x1, y1, z), (x1, ry, zr), (x0, ry, zr)], shade(col, 1.0))
        self.poly([(x1, y0, z), (x1, ry, zr), (x1, ry, zr + 3), (x1, y0, z + 3)], shade(col, 0.6))
        self.poly([(x1, y1, z), (x1, ry, zr), (x1, ry, zr + 3), (x1, y1, z + 3)], shade(col, 0.6))

    def pole(self, x, y, z0, z1, width, col):
        self.ops.append(("line", P(x, y, z0), P(x, y, z1), width, col))

    def line(self, p, q, width, col):
        self.ops.append(("line", P(*p), P(*q), width, col))

    def ell(self, x, y, z, rx, ry, col):
        cx, cy = P(x, y, z)
        self.ops.append(("ell", cx, cy, rx, ry, col))

    def bbox(self):
        xs, ys = [], []
        for op in self.ops:
            if op[0] == "poly":
                xs += [p[0] for p in op[1]]
                ys += [p[1] for p in op[1]]
            elif op[0] == "ell":
                xs += [op[1] - op[3], op[1] + op[3]]
                ys += [op[2] - op[4], op[2] + op[4]]
            else:
                xs += [op[1][0] - op[3] / 2, op[2][0] + op[3] / 2]
                ys += [op[1][1], op[2][1]]
        ax, ay = (self.w - self.h) * 16.0, (self.w + self.h) * 16.0
        return min(xs) - ax, min(ys) - ay, max(xs) - ax, max(ys) - ay

    def render(self, size, fill, bg):
        """Fit the guide into `size` (canvas px), filling `fill` of it. Returns
        the image and the transform: canvas = (ox, oy) + s * (screen - anchor)."""
        W, H = size
        x0, y0, x1, y1 = self.bbox()
        s = min(W * fill / (x1 - x0), H * fill / (y1 - y0))
        ox = W / 2 - s * (x0 + x1) / 2
        oy = H / 2 - s * (y0 + y1) / 2
        ax, ay = (self.w - self.h) * 16.0, (self.w + self.h) * 16.0

        def T(p):
            return (ox + s * (p[0] - ax), oy + s * (p[1] - ay))

        im = Image.new("RGB", size, bg)
        d = ImageDraw.Draw(im)
        outline = (40, 28, 24)
        for op in self.ops:
            if op[0] == "poly":
                d.polygon([T(p) for p in op[1]], fill=op[2], outline=outline)
            elif op[0] == "ell":
                cx, cy = T((op[1], op[2]))
                rx, ry = op[3] * s, op[4] * s
                d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=op[5], outline=outline)
            else:
                d.line([T(op[1]), T(op[2])], fill=op[4], width=max(1, int(op[3] * s)))
        meta = {"scale": s, "anchor": [ox, oy], "content_1x": [x0, y0, x1, y1]}
        return im, meta


STONE = (150, 146, 140)
CREAM = (226, 212, 180)
WHITE = (238, 236, 228)
WOOD = (150, 98, 58)
DARK = (70, 50, 40)
GLASS = (150, 186, 206)


def windows_y(g, y, xs, z0, z1, w=0.55, col=GLASS):
    for x in xs:
        g.face_y(y, x, x + w, z0, z1, col)


def windows_x(g, x, ys, z0, z1, w=0.55, col=GLASS):
    for y in ys:
        g.face_x(x, y, y + w, z0, z1, col)


def station():
    g = Guide(7, 3)
    g.box(1.0, -0.75, 6.0, -0.7, 34, 38, (120, 120, 126))  # platform canopy (track side)
    for x in (1.2, 3.5, 5.8):
        g.pole(x, -0.6, 0, 34, 2, (90, 90, 96))
    g.box(0, 0, 7, 3, 0, 5, STONE)
    g.box(0.15, 0.15, 6.85, 2.85, 5, 52, CREAM)
    windows_y(g, 2.85, [0.6, 1.6, 4.9, 5.9], 18, 40)
    windows_x(g, 6.85, [0.6, 1.6], 18, 40)
    g.face_y(2.85, 2.9, 4.1, 5, 42, DARK)  # entrance
    g.hip(-0.05, -0.05, 7.05, 3.05, 52, 54, (78, 92, 128))
    g.box(2.7, 2.55, 4.3, 3.0, 44, 48, (78, 92, 128))  # entrance porch roof
    g.face_y(2.6, 2.6, 4.4, 62, 74, (236, 226, 200))  # blank name board
    g.ell(3.5, 2.95, 54, 6, 6, (245, 245, 235))  # clock
    return g


def school():
    g = Guide(7, 3)
    g.box(0, 0, 7, 3, 0, 4, STONE)
    g.box(0.1, 0.1, 6.9, 2.9, 4, 100, WHITE)
    xs = [0.4, 1.1, 1.8, 2.5, 4.0, 4.7, 5.4, 6.1]
    windows_y(g, 2.9, xs, 14, 40, 0.45)
    windows_y(g, 2.9, xs + [3.25], 58, 86, 0.45)
    windows_x(g, 6.9, [0.4, 1.2, 2.0], 14, 40, 0.45)
    windows_x(g, 6.9, [0.4, 1.2, 2.0], 58, 86, 0.45)
    g.face_y(2.9, 3.1, 3.9, 4, 40, DARK)  # entrance
    g.hip(-0.05, -0.05, 7.05, 3.05, 100, 50, (156, 66, 54))
    g.box(3.0, 2.7, 4.0, 2.95, 96, 122, WHITE)  # clock parapet
    g.ell(3.5, 2.95, 110, 7, 7, (245, 245, 235))
    return g


def market_hall():
    g = Guide(3, 4)
    g.box(0, 0, 3, 4, 0, 4, STONE)
    g.box(0.1, 0.1, 2.9, 3.9, 4, 54, (176, 122, 74))
    windows_y(g, 3.9, [0.5, 1.7], 18, 40, 0.7)
    g.face_x(2.9, 0.25, 3.75, 4, 48, (80, 58, 44))  # open front
    for i, col in enumerate([(214, 120, 40), (120, 170, 70), (200, 80, 60), (230, 200, 90), (150, 110, 170)]):
        y = 0.35 + i * 0.68
        g.face_x(2.9, y, y + 0.5, 6, 18, col)  # produce on tables
    for y in (0.15, 1.3, 2.45, 3.6):
        g.face_x(2.9, y, y + 0.12, 4, 54, WOOD)  # posts
    g.poly([(2.9, 0.1, 54), (2.9, 3.9, 54), (3.05, 3.9, 46), (3.05, 0.1, 46)], (226, 220, 190))  # valance
    g.hip(-0.05, -0.05, 3.05, 4.05, 54, 54, (72, 124, 72))
    return g


def seed_shop():
    g = Guide(3, 3)
    g.box(0, 0, 3, 3, 0, 4, STONE)
    g.box(0.1, 0.1, 2.9, 2.7, 4, 52, CREAM)
    g.face_y(2.7, 0.3, 1.35, 12, 40, GLASS)  # display window
    g.face_y(2.7, 1.6, 2.3, 4, 40, WOOD)  # door
    windows_x(g, 2.9, [0.6, 1.6], 18, 40)
    g.box(0.3, 2.75, 1.3, 2.95, 4, 14, (110, 150, 70))  # seedling trays
    g.poly([(0.15, 2.7, 48), (2.85, 2.7, 48), (2.85, 3.0, 38), (0.15, 3.0, 38)], (64, 112, 196))  # awning
    g.hip(-0.05, -0.05, 3.05, 2.85, 52, 52, (70, 78, 98))
    g.face_y(2.75, 0.6, 2.4, 56, 66, (236, 226, 200))  # blank sign
    return g


def cafe():
    g = Guide(3, 3)
    g.box(0, 0, 3, 3, 0, 4, STONE)
    g.box(0.1, 2.25, 2.9, 2.95, 4, 7, (168, 112, 66))  # terrace deck
    g.box(0.1, 0.1, 2.9, 2.25, 4, 50, CREAM)
    g.face_y(2.25, 0.35, 1.35, 14, 38, GLASS)
    g.face_y(2.25, 1.65, 2.25, 4, 38, WOOD)
    windows_x(g, 2.9, [0.5, 1.4], 16, 38)
    g.poly([(0.15, 2.25, 46), (2.85, 2.25, 46), (2.85, 2.8, 34), (0.15, 2.8, 34)], (200, 56, 50))  # awning
    for x in (0.6, 1.5):
        g.box(x, 2.45, x + 0.3, 2.75, 7, 18, (240, 236, 226))  # tables
    g.hip(-0.05, -0.05, 3.05, 2.4, 50, 50, (186, 66, 50))
    g.ell(2.75, 2.4, 40, 4, 4, (90, 60, 40))  # hanging sign
    return g


def post_office():
    g = Guide(3, 3)
    g.box(0, 0, 3, 3, 0, 4, STONE)
    g.box(0.1, 0.1, 2.9, 2.9, 4, 50, WHITE)
    g.face_y(2.9, 0.1, 2.9, 40, 46, (200, 40, 36))  # red band
    g.face_x(2.9, 0.1, 2.9, 40, 46, (200, 40, 36))
    g.face_y(2.9, 1.2, 2.0, 4, 34, GLASS)  # doors
    windows_y(g, 2.9, [0.35], 14, 34, 0.6)
    windows_x(g, 2.9, [0.5, 1.5], 14, 34, 0.6)
    g.face_y(2.9, 2.3, 2.7, 22, 34, (210, 40, 36))  # 〒 sign plate
    g.box(0.4, 2.5, 0.7, 2.8, 4, 24, (214, 40, 36))  # post box
    g.hip(-0.05, -0.05, 3.05, 3.05, 50, 50, (184, 52, 44))
    return g


def koban():
    g = Guide(2, 2)
    g.box(0, 0, 2, 2, 0, 3, STONE)
    g.box(0.1, 0.1, 1.9, 1.9, 3, 44, WHITE)
    g.face_y(1.9, 0.55, 1.45, 3, 34, GLASS)
    windows_x(g, 1.9, [0.6], 14, 32, 0.7)
    g.face_y(1.9, 0.6, 1.4, 36, 41, (230, 226, 210))  # blank sign
    g.hip(-0.05, -0.05, 2.05, 2.05, 44, 24, (82, 86, 96))
    g.ell(1.0, 2.0, 47, 3.5, 3.5, (220, 36, 30))  # red lamp
    return g


def house_a():
    g = Guide(3, 3)
    g.box(0, 0, 3, 3, 0, 4, STONE)
    g.box(0.12, 0.12, 2.88, 2.88, 4, 50, CREAM)
    g.face_y(2.88, 0.9, 1.7, 4, 38, WOOD)  # genkan door
    windows_y(g, 2.88, [2.0], 16, 36, 0.6, (226, 220, 200))
    windows_x(g, 2.88, [0.5, 1.6], 16, 36, 0.7, (226, 220, 200))
    g.box(0.8, 2.88, 1.8, 3.0, 40, 43, (58, 64, 82))  # porch roof
    g.hip(-0.05, -0.05, 3.05, 3.05, 50, 52, (58, 64, 82))
    return g


def house_b():
    g = Guide(3, 3)
    g.box(0, 0, 3, 3, 0, 4, STONE)
    g.box(0.12, 0.12, 2.88, 2.88, 4, 48, (122, 82, 56))
    g.face_y(2.88, 0.45, 1.15, 4, 38, (196, 170, 130))
    windows_y(g, 2.88, [1.5, 2.2], 16, 36, 0.5)
    windows_x(g, 2.88, [0.6, 1.7], 16, 36, 0.6)
    g.gable_x(-0.05, -0.05, 3.05, 3.05, 48, 56, (122, 70, 48), wall=(122, 82, 56))
    return g


def shop_house(awning, roof, upper):
    g = Guide(3, 3)
    g.box(0, 0, 3, 3, 0, 4, STONE)
    g.box(0.1, 0.1, 2.9, 2.6, 4, 96, upper)
    g.face_y(2.6, 0.2, 2.8, 4, 40, (196, 160, 110))  # shop front
    g.face_y(2.6, 0.4, 1.4, 6, 36, GLASS)
    windows_y(g, 2.6, [0.55, 1.75], 60, 84, 0.6)
    windows_x(g, 2.9, [0.5, 1.5], 60, 84, 0.6)
    windows_x(g, 2.9, [0.5, 1.5], 14, 36, 0.6)
    g.poly([(0.15, 2.6, 46), (2.85, 2.6, 46), (2.85, 3.0, 34), (0.15, 3.0, 34)], awning)
    g.face_y(2.6, 0.35, 2.65, 48, 58, (236, 226, 200))  # blank sign board
    g.hip(-0.05, -0.05, 3.05, 2.75, 96, 46, roof)
    return g


def bus_stop():
    g = Guide(2, 1)
    g.box(0.15, 0.1, 1.55, 0.2, 0, 34, (150, 170, 176))  # back panel
    g.box(0.3, 0.3, 1.4, 0.5, 9, 12, WOOD)  # bench
    for x in (0.18, 1.52):
        g.pole(x, 0.85, 0, 38, 2, (90, 96, 104))
    g.poly([(0.1, 0.05, 40), (1.6, 0.05, 40), (1.6, 0.95, 35), (0.1, 0.95, 35)], (96, 120, 150))
    g.pole(1.85, 0.6, 0, 46, 2, (110, 110, 116))
    g.ell(1.85, 0.6, 50, 7, 7, (236, 236, 236))
    return g


def swing():
    g = Guide(2, 1)
    frame = (60, 110, 190)
    for x in (0.1, 1.9):
        g.line((x, 0.1, 0), (x, 0.5, 44), 2.5, frame)
        g.line((x, 0.9, 0), (x, 0.5, 44), 2.5, frame)
    g.line((0.1, 0.5, 44), (1.9, 0.5, 44), 2.5, (230, 190, 50))
    for x in (0.6, 1.4):
        g.line((x, 0.5, 44), (x, 0.5, 12), 1, (120, 120, 120))
        g.box(x - 0.15, 0.42, x + 0.15, 0.58, 10, 12, (200, 60, 50))
    return g


def slide():
    g = Guide(1, 2)
    for y in (0.1, 0.4):
        for x in (0.25, 0.75):
            g.pole(x, y, 0, 30, 2, (60, 110, 190))
    for z in range(6, 30, 6):
        g.line((0.25, 0.1, z), (0.75, 0.1, z), 1.5, (230, 190, 50))
    g.box(0.22, 0.05, 0.78, 0.45, 28, 31, (230, 190, 50))
    g.poly([(0.3, 0.45, 30), (0.7, 0.45, 30), (0.7, 1.9, 2), (0.3, 1.9, 2)], (214, 60, 52))
    return g


def sandbox():
    g = Guide(2, 2)
    g.box(0.1, 0.1, 1.9, 1.9, 0, 6, (168, 118, 70))
    g.box(0.25, 0.25, 1.75, 1.75, 0, 5, (232, 214, 160))
    g.box(0.7, 0.7, 1.1, 1.1, 5, 12, (220, 196, 140))
    g.box(1.3, 1.3, 1.45, 1.45, 5, 10, (214, 50, 44))
    return g


def cherry_tree():
    g = Guide(1, 1)
    g.pole(0.5, 0.5, 0, 34, 6, (110, 72, 44))
    g.ell(0.5, 0.5, 44, 33, 28, (242, 168, 196))
    return g


def street_lamp():
    g = Guide(1, 1)
    g.box(0.42, 0.42, 0.58, 0.58, 0, 4, (70, 80, 76))
    g.pole(0.5, 0.5, 0, 62, 3, (70, 80, 76))
    g.ell(0.5, 0.5, 66, 5, 6, (246, 232, 180))
    return g


def bicycle_rack():
    import math
    g = Guide(1, 1)
    g.box(0.12, 0.62, 0.88, 0.7, 0, 9, (150, 150, 150))  # rack rail
    for x, col in [(0.2, (200, 200, 205)), (0.5, (190, 60, 56)), (0.8, (70, 110, 180))]:
        for yc in (0.22, 0.78):
            ring = [(x, yc + 0.16 * math.cos(t / 8 * math.pi), 9 + 9 * math.sin(t / 8 * math.pi)) for t in range(16)]
            g.poly(ring, (50, 50, 50))
            g.poly([(x, yc + 0.11 * math.cos(t / 8 * math.pi), 9 + 6 * math.sin(t / 8 * math.pi)) for t in range(16)], MAGENTA)
        g.line((x, 0.22, 9), (x, 0.5, 18), 1.5, col)
        g.line((x, 0.5, 18), (x, 0.78, 9), 1.5, col)
        g.line((x, 0.72, 9), (x, 0.7, 22), 1.5, col)
        g.line((x - 0.08, 0.72, 22), (x + 0.08, 0.72, 22), 1.5, (60, 60, 60))
    return g


def nobori():
    g = Guide(1, 1)
    g.box(0.4, 0.4, 0.6, 0.6, 0, 4, (90, 90, 90))
    g.pole(0.5, 0.5, 0, 64, 2, (210, 210, 210))
    g.poly([(0.5, 0.5, 60), (0.85, 0.5, 60), (0.85, 0.5, 18), (0.5, 0.5, 18)], (206, 42, 40))
    return g


def curve_mirror():
    g = Guide(1, 1)
    g.pole(0.5, 0.5, 0, 50, 2.5, (236, 120, 36))
    g.ell(0.5, 0.5, 56, 9, 9, (236, 120, 36))
    g.ell(0.5, 0.5, 56, 7, 7, (180, 214, 230))
    return g


STYLE = (
    "Style: refined 16-bit Japanese farming-RPG pixel art that matches the buildings and props in the "
    "second image exactly in palette, outline weight, shading and light direction (light from the top "
    "left, so the lower-left faces are lit and the lower-right faces are in soft shade): warm earthy "
    "saturated colours, dark brown outlines about one art pixel wide, crisp square pixel clusters on "
    "one regular grid, shading in flat colour steps, no anti-aliasing, no blur, no soft gradients, no "
    "painterly brushwork. The second image is a contact sheet on a grey backdrop, so copy its style "
    "only, not its subjects or its backdrop."
)

GUIDE = (
    "The first image is a flat-shaded massing guide drawn in this game's exact 2:1 isometric projection. "
    "It fixes the subject's footprint, position on the canvas, size, height, roof shape and which face "
    "carries the entrance. Paint the finished subject over it: keep the same base corners on the same "
    "ground diamond, the same outline and proportions within a few pixels, and put the details where "
    "the guide marks them. The guide's flat colours hint at the intended colours; replace its flat "
    "shading with full pixel-art detail and texture. Do not draw the guide's dark construction lines."
)


def output(bg):
    name = "pure magenta (#FF00FF)" if bg == MAGENTA else "pure cyan (#00FFFF)"
    return (
        f"Background: one flat solid {name} fill everywhere outside the subject, exactly like the guide. "
        "No ground, grass, pavement or base tile, no cast shadow, no gradient, no frame, no labels, and "
        "no letters, numbers or readable text anywhere; sign boards stay blank or carry a simple symbol."
    )


MIRROR = (
    "The sprite is also used mirrored left to right, so keep it free of text and of details that would "
    "look wrong when flipped."
)

BUILDING_STYLE_NOTE = (
    "It is a building of a quiet rural Japanese town in the Showa or Heisei era, drawn at the same scale "
    "and detail as the farmhouse in the second image, and it must read as clearly bigger than the small "
    "kei truck there."
)

# id: (guide builder, canvas size, background, style ref, subject text, mirror)
ITEMS = {
    "station": (station, (1536, 1024), MAGENTA, "ref-buildings.png",
        "A small rural Japanese railway station, one storey, a 7 by 3 cell footprint, its long front facing "
        "the lower left onto the station plaza. A wide central entrance with glazed wooden sliding doors "
        "under a small porch roof, a round white analogue clock above the porch, and a long plain cream "
        "name board with no letters on the roof front above the entrance. Cream plaster walls with dark "
        "timber posts and beams, wooden-framed windows, a small ticket window, a low stone plinth, and a "
        "hipped roof of slate-blue glazed kawara tiles like today's small station in the bottom row of "
        "the second image. On the far side (upper right, the track side) the edge of a long platform "
        "canopy on thin posts shows behind the roof.", False),
    "school": (school, (1536, 1024), MAGENTA, "ref-buildings.png",
        "A Japanese elementary school, two storeys, a 7 by 3 cell footprint, its long front facing the "
        "lower left onto the schoolyard. White painted walls, long regular rows of tall windows with "
        "pale blue glass on both floors, a central entrance with glass doors under a small porch, a round "
        "white clock on a small white parapet above the entrance, a red-brown hipped tiled roof and a low "
        "grey plinth. Tidy and modest.", False),
    "market-hall": (market_hall, (1536, 1024), MAGENTA, "ref-buildings.png",
        "The town's covered Harvest Market hall, one storey, a 3 by 4 cell footprint. Its long lower-right "
        "face (the dark opening in the guide) is an open front with no wall, only timber posts and a "
        "cream valance, so you can see inside: wooden tables with crates and baskets of turnips, "
        "pumpkins, potatoes, leafy greens and persimmons, and paper lanterns hanging from the beams. "
        "Wooden walls with a couple of windows on the lower-left face, and a green tiled hipped roof like "
        "today's produce stall in the bottom row of the second image.", False),
    "seed-shop": (seed_shop, (1024, 1024), MAGENTA, "ref-buildings.png",
        "Sato-san's seed and garden shop, one storey, a 3 by 3 cell footprint, shop front on the lower-left "
        "face: a big display window full of rows of colourful seed packets, a glazed wooden sliding door, "
        "a blue and white striped awning over the front, a low stand of seedling trays with small green "
        "sprouts outside, a couple of sacks and potted plants. A plain sign board with a small green "
        "sprout symbol and no letters. Cream plaster and wood walls, a dark slate-blue tiled hipped roof, "
        "like today's small seed shop in the bottom row of the second image.", False),
    "cafe": (cafe, (1024, 1024), MAGENTA, "ref-buildings.png",
        "Hana's cafe, one storey, a 3 by 3 cell footprint, front on the lower-left face: a red and white "
        "striped awning over a small wooden terrace deck with two little round tables and chairs and "
        "flower planters, big wooden-framed front windows, a glazed door, and a small round hanging sign "
        "with a coffee-cup symbol and no letters. Cream walls with timber framing and a red tiled hipped "
        "roof, like today's small cafe in the bottom row of the second image.", False),
    "post-office": (post_office, (1024, 1024), MAGENTA, "ref-buildings.png",
        "A small Japanese post office, one storey, a 3 by 3 cell footprint, entrance on the lower-left "
        "face: white walls with a red band under the eaves, glass entrance doors, a red plate with the "
        "white Japan Post symbol 〒 (the only symbol, no other letters), a red cylindrical post box beside "
        "the entrance, and a red hipped tiled roof.", False),
    "koban": (koban, (1024, 1024), MAGENTA, "ref-buildings.png",
        "A small Japanese police box (koban), a 2 by 2 cell footprint: a compact white building with dark "
        "grey trim, a wide glazed door on the lower-left face, a round red lamp mounted over the door, a "
        "small blank sign board, and a low dark grey hipped roof.", False),
    "house-a": (house_a, (1024, 1024), MAGENTA, "ref-buildings.png",
        "A one-storey Japanese family home, a 3 by 3 cell footprint: a hipped roof of dark charcoal-blue "
        "glazed kawara tiles, cream plaster walls with dark wooden posts and beams, a wooden lattice "
        "sliding entrance door under a small porch roof on the lower-left face, paper-screen windows with "
        "wooden lattice, a stone step and a low stone plinth.", True),
    "house-b": (house_b, (1024, 1024), MAGENTA, "ref-buildings.png",
        "A one-storey Japanese home with a different look, a 3 by 3 cell footprint: a brown tiled gable "
        "roof with its ridge running toward the lower right and the triangular gable on the lower-right "
        "face, walls of dark brown horizontal wooden boards with pale window frames, a front door with a "
        "small canopy on the lower-left face, a low stone plinth and a potted plant.", True),
    "shop-house-a": (lambda: shop_house((230, 140, 40), (64, 64, 74), CREAM), (1024, 1024), MAGENTA, "ref-buildings.png",
        "A two-storey shop-house on a Japanese shotengai shopping street, a 3 by 3 cell footprint. The "
        "ground floor is a small greengrocer and general store open on the lower-left face, with an "
        "orange and cream striped awning, crates of produce and goods at the front, and a plain coloured "
        "sign board above the awning with a simple shape and no letters. The upper floor is living space "
        "with windows and a small balcony rail with a potted plant. Cream plaster walls and a dark grey "
        "tiled hipped roof.", True),
    "shop-house-b": (lambda: shop_house((40, 150, 140), (110, 66, 48), (200, 206, 208)), (1024, 1024), MAGENTA, "ref-buildings.png",
        "A two-storey shop-house on a Japanese shotengai shopping street with a different look, a 3 by 3 "
        "cell footprint. The ground floor is a small bakery and sundries shop open on the lower-left face, "
        "with a teal and white striped awning, a wooden shop front with a glass door and a display window, "
        "and a plain sign board above the awning with a simple shape and no letters. The upper floor is "
        "pale blue-grey siding with windows and a small balcony. A brown tiled hipped roof.", True),
    "bus-stop": (bus_stop, (1024, 1024), MAGENTA, "ref-props.png",
        "A rural Japanese bus stop on a 2 by 1 cell footprint: a small open shelter on thin metal posts "
        "with a slanted roof and a back panel, a wooden bench inside, open toward the lower left, and a "
        "round bus stop sign on a pole at the right end (a white disc with a simple bus symbol and no "
        "letters).", False),
    "swing": (swing, (1024, 1024), MAGENTA, "ref-props.png",
        "A children's playground swing set on a 2 by 1 cell footprint: a painted steel A-frame at each "
        "end and a top bar running toward the lower right, with two swings hanging on thin chains, blue "
        "frame and yellow top bar, red seats.", False),
    "slide": (slide, (1024, 1024), MAGENTA, "ref-props.png",
        "A children's playground slide on a 1 by 2 cell footprint: a short ladder and a small platform at "
        "the far (upper-right) end, and a red slide chute with side rails running down toward the lower "
        "left, blue and yellow frame.", False),
    "sandbox": (sandbox, (1024, 1024), MAGENTA, "ref-props.png",
        "A children's sandbox on a 2 by 2 cell footprint: a low square wooden frame filled with pale "
        "sand, a small sand castle, and a red bucket and spade.", False),
    "cherry-tree": (cherry_tree, (1024, 1024), CYAN, "ref-props.png",
        "A Japanese cherry tree (sakura) in full bloom on a 1 by 1 cell footprint, the same size, shape, "
        "trunk and level of detail as the round broadleaf tree in the second image: a rounded canopy of "
        "clustered blossoms in pale and mid pink with a few white highlights and deeper pink shading, a "
        "few dark branches showing, and a brown trunk.", False),
    "street-lamp": (street_lamp, (1024, 1024), MAGENTA, "ref-props.png",
        "A Japanese town street lamp on a 1 by 1 cell footprint: a slim dark grey-green metal pole on a "
        "small base, with a small lantern-shaped lamp head at the top with warm cream glass.", False),
    "bicycle-rack": (bicycle_rack, (1024, 1024), MAGENTA, "ref-props.png",
        "A bicycle rack on a 1 by 1 cell footprint: a low steel rack holding three parked bicycles side by "
        "side, pointing toward the lower left: a silver city bike with a front basket, a red bike and a "
        "blue bike, with thin wheels and handlebars.", False),
    "nobori": (nobori, (1024, 1024), MAGENTA, "ref-props.png",
        "A Japanese nobori flag on a 1 by 1 cell footprint: a tall narrow vertical cloth banner hung on a "
        "white pole with a short crossbar at the top, red with a white border and simple white abstract "
        "shapes instead of letters, standing in a small weighted base.", False),
    "curve-mirror": (curve_mirror, (1024, 1024), MAGENTA, "ref-props.png",
        "A Japanese road corner traffic mirror on a 1 by 1 cell footprint: an orange steel pole with a "
        "round convex mirror in an orange rim at the top, the mirror pale sky blue with a bright "
        "highlight.", False),
}

DECALS = {
    "railway-track": ("ref-ground.png", (1024, 1536),
        "A seamless straight railway track seen from directly above (top-down, orthographic, no "
        "perspective), running straight up and down from the top edge to the bottom edge of the image: "
        "two parallel steel rails with bright top highlights, evenly spaced dark brown wooden sleepers "
        "crossing under them, and small metal tie plates. The track fills about 60 percent of the width. "
        "Pixel art in the same palette and texture style as the ground tiles in the image. Background: "
        "one flat solid pure magenta (#FF00FF) fill between the sleepers and outside the track, with no "
        "gravel, ballast, ground or shadow."),
    "crosswalk": ("ref-ground.png", (1536, 1024),
        "Zebra crosswalk stripes seen from directly above (top-down, orthographic, no perspective): eight "
        "parallel white painted road stripes, evenly spaced, each running straight up and down, slightly "
        "worn and chipped at the edges with a few small paint cracks. Pixel art in the same palette and "
        "texture style as the ground tiles in the image. Background: one flat solid pure magenta (#FF00FF) "
        "fill between and around the stripes, with no road, asphalt, ground or shadow."),
}



def refs():
    C = os.path.join(REPO, "assets/sprites/world-v2/cutouts/")
    os.makedirs(os.path.join(HERE, "refs"), exist_ok=True)

    def place(rows, size, name):
        sheet = Image.new("RGB", size, (128, 128, 128))
        y = 24
        for row in rows:
            ims = []
            for n, k in row:
                p = n if n.startswith("/") else C + n + ".png"
                im = Image.open(p).convert("RGBA")
                ims.append(im.resize((int(im.width * k), int(im.height * k)), Image.NEAREST))
            x = (size[0] - sum(i.width for i in ims) - 24 * (len(ims) - 1)) // 2
            h = max(i.height for i in ims)
            for im in ims:
                sheet.paste(im, (x, y + h - im.height), im)
                x += im.width + 24
            y += h + 24
        sheet.save(os.path.join(HERE, "refs", name))

    truck = os.path.join(REPO, "assets/sprites/kei-truck.png")
    tr = Image.open(truck).convert("RGBA").crop((0, 0, 96, 96))
    tr.save(os.path.join(HERE, "refs", "truck-frame.png"))
    tpath = os.path.join(HERE, "refs", "truck-frame.png")
    place([[("farmhouse", 1), ("storehouse", 0.85), ("shrine", 1)],
           [("station", 1.6), ("seed-shop", 1.6), ("cafe", 1.6), ("market", 1.6), (tpath, 2)]],
          (1536, 1024), "ref-buildings.png")
    place([[("broadleaf-tree", 1.5), ("conifer-tree", 1.5), ("stone-lantern", 1.5), ("vending-machine", 1.5)],
           [("bench", 1.5), ("utility-pole", 1.5), ("mailbox", 1.5), ("torii", 1.5)]],
          (1536, 1024), "ref-props.png")
    G = os.path.join(REPO, "assets/sprites/world-v2/ground/")
    gs = Image.new("RGB", (1536, 1024), (128, 128, 128))
    for i, n in enumerate(["paving-phases", "road-phases", "gravel-phases", "grass-phases"]):
        im = Image.open(G + n + ".png").convert("RGBA")
        im = im.resize((im.width * 5, im.height * 5), Image.NEAREST)
        gs.paste(im, (48, 48 + i * 240), im)
    gs.save(os.path.join(HERE, "refs", "ref-ground.png"))


def main():
    refs()
    os.makedirs(os.path.join(HERE, "guides"), exist_ok=True)
    jobs, meta = [], {}
    for name, (build, size, bg, ref, subject, mirror) in ITEMS.items():
        g = build()
        im, m = g.render(size, 0.8 if g.w + g.h > 2 else 0.72, bg)
        im.save(os.path.join(HERE, "guides", name + ".png"))
        m.update({"footprint": [g.w, g.h], "canvas": list(size), "bg": list(bg)})
        meta[name] = m
        parts = [subject]
        if ref == "ref-buildings.png":
            parts.append(BUILDING_STYLE_NOTE)
        parts += [GUIDE, STYLE, output(bg)]
        if mirror:
            parts.append(MIRROR)
        jobs.append({"id": name, "images": ["guides/" + name + ".png", "refs/" + ref],
                     "size": f"{size[0]}x{size[1]}", "prompt": " ".join(parts)})
    for name, (ref, size, prompt) in DECALS.items():
        jobs.append({"id": name, "images": ["refs/" + ref], "size": f"{size[0]}x{size[1]}", "prompt": prompt})
    json.dump(jobs, open(os.path.join(HERE, "jobs.json"), "w"), indent=1, ensure_ascii=False)
    json.dump(meta, open(os.path.join(HERE, "guides", "meta.json"), "w"), indent=1)
    print(len(jobs), "jobs")


if __name__ == "__main__":
    main()
