#!/usr/bin/env python3
"""Build the reference images for the HPA-1280 jobs from art already in the game.

  refs/ref-walk.png          the farmer's walk sheet (256x384) enlarged 4x on flat magenta
  refs/ref-tool-<tool>.png   one existing tool icon on magenta, for the overlay jobs

The overlay jobs also send a reference built from the *picked* pose sheet; `build.py refs`
makes that one once the poses are chosen.
"""
import io
import subprocess
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parents[2]
MAGENTA = (255, 0, 255, 255)

# the repo's icon for each tool and the enlargement that gives a 512 px reference
TOOLS = {
    "hoe": ("assets/ui/icons/hoe.png", 16),
    "axe": ("assets/ui/icons/axe.png", 8),  # HPA-1278
    "pickaxe": ("assets/ui/icons/pickaxe.png", 8),  # HPA-1278
    "can": ("assets/ui/icons/watering-can.png", 16),
}
HPA_1278_BRANCH = "origin/claude/hpa-1278-art"  # holds axe/pickaxe until PR #64 merges


def load_icon(rel: str) -> Image.Image:
    path = REPO / rel
    if path.is_file():
        return Image.open(path).convert("RGBA")
    data = subprocess.run(["git", "show", f"{HPA_1278_BRANCH}:{rel}"], cwd=REPO, check=True, capture_output=True).stdout
    return Image.open(io.BytesIO(data)).convert("RGBA")


def on_magenta(img: Image.Image, size) -> Image.Image:
    out = Image.new("RGBA", size, MAGENTA)
    out.alpha_composite(img.convert("RGBA"), ((size[0] - img.width) // 2, (size[1] - img.height) // 2))
    return out.convert("RGB")


def main() -> None:
    (ROOT / "refs").mkdir(exist_ok=True)
    walk = Image.open(REPO / "assets/sprites/player-walk-2x.png").convert("RGBA")
    big = walk.resize((walk.width * 4, walk.height * 4), Image.NEAREST)
    on_magenta(big, big.size).save(ROOT / "refs/ref-walk.png")
    for tool, (rel, k) in TOOLS.items():
        icon = load_icon(rel)
        on_magenta(icon.resize((icon.width * k, icon.height * k), Image.NEAREST), (512, 512)).save(
            ROOT / f"refs/ref-tool-{tool}.png"
        )


if __name__ == "__main__":
    main()
