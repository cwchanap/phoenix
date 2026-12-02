#!/usr/bin/env python3
"""Contact sheets and looping previews for review (written to sheets/, not committed).

  python sheets.py            poses-vs-walk.png, overlays-on-poses.png, <pose>.gif, <tool>.gif
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent
SPRITES = ROOT.parent
FW, FH = 64, 96
GREEN = (112, 152, 108, 255)
FACINGS = ["up (back)", "right", "down (front)", "left"]  # row order of the walk sheet
POSES = ["swing", "pour", "crouch"]
TOOLS = ["hoe", "axe", "pickaxe", "can"]
TOOL_POSE = {"hoe": 0, "axe": 0, "pickaxe": 0, "can": 1}
OUT = ROOT / "sheets"


def block(sheet, i):
    return sheet.crop((i * FW * 4, 0, (i + 1) * FW * 4, FH * 4))


def frame(img, r, c):
    return img.crop((c * FW, r * FH, (c + 1) * FW, (r + 1) * FH))


def paste(canvas, img, xy, scale):
    big = img.resize((img.width * scale, img.height * scale), Image.NEAREST)
    canvas.alpha_composite(big, xy)


def guides(d, x, y, scale):
    d.line([(x + FW * scale // 2, y), (x + FW * scale // 2, y + FH * scale)], fill=(80, 120, 80, 255))  # x = 32
    d.line([(x, y + 88 * scale), (x + FW * scale, y + 88 * scale)], fill=(200, 60, 60, 255))  # boot soles end here


def poses_vs_walk(walk, actions, s=2):
    cols = [("walk", block(walk, 0))] + [(p, block(actions, i)) for i, p in enumerate(POSES)]
    pad = 6
    W = len(cols) * (4 * FW * s + pad * 3) + pad
    H = 4 * (FH * s + pad) + pad + 14
    out = Image.new("RGBA", (W, H), GREEN)
    d = ImageDraw.Draw(out)
    for ci, (name, img) in enumerate(cols):
        x0 = pad + ci * (4 * FW * s + pad * 3)
        d.text((x0, 2), name.upper(), fill=(255, 255, 255, 255))
        for r in range(4):
            for c in range(4):
                x, y = x0 + c * FW * s, 14 + pad + r * (FH * s + pad)
                guides(d, x, y, s)
                paste(out, frame(img, r, c), (x, y), s)
    return out


def composite(pose_img, tool_img):
    out = pose_img.copy()
    out.alpha_composite(tool_img)
    return out


def overlays_on_poses(actions, tools, s=2):
    pad = 6
    W = len(TOOLS) * (4 * FW * s + pad * 3) + pad
    H = 4 * (FH * s + pad) + pad + 14
    out = Image.new("RGBA", (W, H), GREEN)
    d = ImageDraw.Draw(out)
    for ti, tool in enumerate(TOOLS):
        pose = block(actions, TOOL_POSE[tool])
        comp = composite(pose, block(tools, ti))
        x0 = pad + ti * (4 * FW * s + pad * 3)
        d.text((x0, 2), tool.upper(), fill=(255, 255, 255, 255))
        for r in range(4):
            for c in range(4):
                paste(out, frame(comp, r, c), (x0 + c * FW * s, 14 + pad + r * (FH * s + pad)), s)
    return out


def gif(name, img, s=3, ms=140):
    """The four facings side by side, the four key frames looping."""
    steps = []
    for c in range(4):
        canvas = Image.new("RGBA", (4 * FW * s + 5 * 4, FH * s + 8), GREEN)
        for r in range(4):
            paste(canvas, frame(img, r, c), (4 + r * (FW * s + 4), 4), s)
        steps.append(canvas.convert("RGB").convert("P", palette=Image.ADAPTIVE))
    steps[0].save(OUT / f"{name}.gif", save_all=True, append_images=steps[1:], duration=ms, loop=0)


def main():
    OUT.mkdir(exist_ok=True)
    walk = Image.open(SPRITES / "player-walk-2x.png").convert("RGBA")
    actions = Image.open(SPRITES / "player-actions-2x.png").convert("RGBA")
    poses_vs_walk(walk, actions).save(OUT / "poses-vs-walk.png")
    for i, p in enumerate(POSES):
        gif(p, block(actions, i))
    tools_path = SPRITES / "tool-overlays-2x.png"
    if tools_path.exists():
        tools = Image.open(tools_path).convert("RGBA")
        overlays_on_poses(actions, tools).save(OUT / "overlays-on-poses.png")
        for ti, tool in enumerate(TOOLS):
            gif(f"{tool}-on-pose", composite(block(actions, TOOL_POSE[tool]), block(tools, ti)))


if __name__ == "__main__":
    main()
