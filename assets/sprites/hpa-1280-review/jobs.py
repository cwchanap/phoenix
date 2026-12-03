#!/usr/bin/env python3
"""Write jobs.json: the Image API jobs for HPA-1280 (three action poses, four tool overlays).

Pose jobs send the walk sheet as the only reference. Overlay jobs send the picked pose
sheet (`refs/ref-pose-<pose>.png`, made by `build.py refs`) and one tool icon.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent

KEY = (
    "Background: one flat solid pure magenta (#FF00FF) fill everywhere outside the drawing. "
    "No gradient, no cast shadow, no ground, no grid lines, no frame, no labels, no text."
)
STYLE = (
    "Style: refined 16-bit Japanese farming-RPG pixel art in exactly the reference's palette, outline weight "
    "and shading, with light from the top-left. Crisp square pixel clusters on one regular grid, no "
    "anti-aliasing, no blur, no soft gradients, no painterly brushwork; shade in flat colour steps. Dark brown "
    "outlines one art pixel wide, the same pixel size as the reference."
)

GRID = (
    "The sheet is a 4 by 4 grid of cells, each 256 by 384 canvas pixels (the game draws each cell as a 64 by 96 "
    "pixel frame). Rows from the top: the farmer seen from behind, walking away from the viewer (back view, no "
    "face); facing screen right; facing the viewer; facing screen left. Every row shows the same four key "
    "frames of the action, left to right, in the order described below. Every figure stays inside its own cell "
    "with clear magenta around it, drawn at exactly the size of the reference's figures (same head, same body, "
    "same hat width), with the planted boot soles on the same baseline as the reference's boots in every cell. "
    "Nothing crosses a cell edge."
)
FARMER = (
    "It is the same character as the reference: straw hat with a teal band, tousled chestnut-brown hair, warm tan "
    "skin, teal work shirt with rolled cream sleeves, dark indigo overalls with straps and buckles, brown laced "
    "work boots, the same face, the same proportions and outline. Keep him in the same chibi proportions as the "
    "walk frames. No shadows, no ground, no dust, no effects."
)

POSES = {
    "swing": (
        "Draw a NEW sprite sheet of the player farmer of Phoenix, a cozy isometric farming game, doing a two-handed "
        "SWING, as used with a hoe, an axe or a pickaxe. The reference image is his existing walk-cycle sheet: the "
        "same 4 by 4 grid, enlarged 4 times. " + GRID + " " + FARMER + " The four key frames, left to right: "
        "(1) raise: both fists together above the head, at about the top of the hat, elbows bent and out, torso "
        "leaning slightly back, weight on the back foot; (2) swing: the fists coming down past the face to chest "
        "height in front of him, torso starting to lean forward; (3) strike: the arms stretched out and down so "
        "the fists are low, near knee height, in front of him in the facing direction, torso bent well forward, "
        "front knee bent; (4) recover: straightening up, the fists back at belt height in front of him, arms "
        "bent. In the side views the swing happens in front of his face; in the front view toward the viewer. "
        "BACK VIEW (top row) must read as clearly as the others even though there is no face: in (1) both arms "
        "are raised overhead with the elbows out wide, so the forearms and both fists show above and beside "
        "the hat; in (2) the arms are swinging down with the elbows out to the sides and the fists beside his "
        "head at about hat height, the hat tipping forward; in (3) he is bent far forward from the hips, the "
        "back rounded, the hat dropped low, both arms reaching down and forward with the elbows showing at his "
        "sides; in (4) he is straightening up, the elbows bent out at the sides and the hands near his belt. "
        "Each of the four back-view frames must look clearly different from standing still. His hands are EMPTY "
        "but each pair of fists is shaped as a closed grip around an invisible handle (fists one above the other "
        "along the handle's line). No tool, no object anywhere."
    ),
    "pour": (
        "Draw a NEW sprite sheet of the player farmer of Phoenix, a cozy isometric farming game, WATERING plants "
        "with a watering can held in one hand. The reference image is his existing walk-cycle sheet: the same 4 by "
        "4 grid, enlarged 4 times. " + GRID + " " + FARMER + " The motion must be clearly visible from one frame "
        "to the next in every row: the whole upper body bows forward and comes back up, the head tips down "
        "toward the ground in front of him and the hat tilts with it. The four key frames, left to right: "
        "(1) carry: standing nearly upright, head level, the arm on the near side bent with the fist held "
        "close in front of him at waist level as if carrying a can by its handle, the other arm hanging "
        "relaxed; (2) lift: bowing forward about 20 degrees from the hips, head tipped down, the fist raised "
        "to chest height close in front of him, the free hand swung back a little for balance, front knee "
        "slightly bent; (3) pour: bowed forward about 35 degrees, head tipped well down so the hat brim points "
        "at the ground ahead, the fist at chest height with the wrist turned over as if pouring, the free hand "
        "resting on his thigh just above the knee, both knees slightly bent; (4) rise: coming back up to about "
        "10 degrees of lean, the fist dropping to waist height, the free arm swinging down. The boots stay "
        "planted exactly on the baseline in every frame; only the upper body moves. The arm always stays BENT "
        "and compact: the fist never goes further from the body than the width of his hat brim, never "
        "stretched out. In the side views the fist is on the side the farmer faces; in the front view it is "
        "in front of his belly or chest; in the back view it is hidden or just visible at his side and the "
        "bow shows as the back rounding and the hat tipping forward. His hands are EMPTY: the front fist is a "
        "closed grip around an invisible handle. "
        "No can, no water, no object anywhere."
    ),
    "crouch": (
        "Draw a NEW sprite sheet of the player farmer of Phoenix, a cozy isometric farming game, CROUCHING to plant "
        "or pick something low to the ground. The reference image is his existing walk-cycle sheet: the same 4 by "
        "4 grid, enlarged 4 times. " + GRID + " " + FARMER + " The four key frames, left to right: "
        "(1) bend: knees bending, torso leaning forward, both hands reaching down to knee height in front of "
        "him; (2) reach: a deep crouch, thighs nearly level, head lowered, boots planted flat, one hand "
        "reaching down to the ground in front of him, the other hand resting on the knee; (3) pull: the same deep "
        "crouch, the reaching hand closed and pulled back up to knee height as if lifting a plant, elbow "
        "bent; (4) stand: rising back up, knees still slightly bent, both hands at belt height in front of him. "
        "The crouch keeps the boots exactly where the standing figure's boots are, so the body drops down onto "
        "them. His hands are EMPTY; no plant, no soil, no tool, no object anywhere."
    ),
}

TOOLS = {
    "hoe": (
        "a farming hoe: a long straight wooden handle with a flat, roughly rectangular grey iron blade (about 56 "
        "canvas pixels wide and 40 tall) fixed at the end of the handle and bent to about a right angle to it, "
        "like a garden hoe, so that the blade hangs from the handle's end like the flat of a spade turned "
        "sideways. It must not look like an axe, a pickaxe or a hammer: no wedge head, no pointed tips, no "
        "crossbar, no cross-shaped head"
    ),
    "axe": (
        "a woodcutter's axe: a long straight wooden handle with a heavy grey iron axe head (about 64 canvas "
        "pixels across) with a sharp curved cutting edge on one side and a small flat poll on the other"
    ),
    "pickaxe": (
        "a pickaxe: a long straight wooden handle with a curved grey iron pick head that tapers to a point at "
        "both ends (about 96 canvas pixels across), mounted at the handle's end"
    ),
    "can": (
        "a SMALL metal watering can: a grey-blue steel can body (about 72 canvas pixels wide and 64 tall) with "
        "an arched carrying handle on top and a long spout (about 40 canvas pixels long) ending in a round "
        "sprinkler rose. The whole can, spout included, is smaller than the farmer's head with its hat (the hat "
        "is 136 canvas pixels wide)"
    ),
}
USED_WITH = {"hoe": "swing", "axe": "swing", "pickaxe": "swing", "can": "pour"}

OVERLAY = (
    "Draw the TOOL LAYER for a sprite sheet. The first image is the finished sheet of the player farmer of "
    "Phoenix, a cozy isometric farming game, in a {pose} action: a 4 by 4 grid of cells, each 256 by 384 canvas "
    "pixels, rows (from the top) back view, facing right, facing the viewer, facing left; the same four action "
    "frames across each row. The second image shows the tool's design and palette. On a new sheet of exactly the "
    "same size and grid, draw ONLY the tool: {tool_desc}. It is in the farmer's hands in each of the 16 cells. "
    "{hold} {motion} "
    "{size} The tool is drawn at the same pixel scale as the farmer and is the SAME tool in all 16 cells, only "
    "turned and foreshortened to match each view. Do NOT draw the farmer, his hat, his arms, his body, or "
    "anything else: only the tool in each cell, with everything else flat magenta. Keep the whole tool inside "
    "its cell, with clear magenta between neighbouring cells."
)
HOLD = {
    "swing": (
        "The handle passes through the farmer's two gripping fists exactly where they are in the first image, so "
        "it appears he is holding it; where his fingers would wrap round the handle, leave the handle visible, "
        "because this layer is drawn on top of the farmer. Keep his face visible: in the row facing the viewer "
        "and in the back-view row, do not run the handle straight up in front of his face or hat; tilt it "
        "about 30 degrees so it rises beside his head."
    ),
    "pour": (
        "The third image is the same sheet with a cyan dot on the farmer's front fist in every cell (the arm "
        "stretched out away from his body). The can's carrying handle passes through the cyan dot of its cell: "
        "the dot is where he holds the can, so the can is held at the end of his outstretched arm, out beside "
        "him in the facing direction, never in front of his torso, face or hat. Do not draw the dots. The spout "
        "points in the facing direction (to the right in the row facing right, to the left in the row facing "
        "left, toward the viewer in the front row, away from the viewer in the back row)."
    ),
}
MOTION = {
    "swing": (
        "Frame 1: the tool raised, the handle slanting up and backward from the fists, the tool head above and "
        "behind the hat but inside the cell; frame 2: the tool coming down, the handle slanting forward and "
        "down, the head in front of the farmer at about face height; frame 3: the handle sloping down and "
        "forward from the fists, the tool head touching the ground in front of his boots; frame 4: the handle "
        "still sloping down and forward from the fists, the head just above the ground in front of him."
    ),
    "pour": (
        "Frame 1: the can held level; frame 2: the can tipping, the spout rising; frame 3: the can tilted right "
        "over, the spout pointing forward and down with the rose lowest, as if pouring (no water); frame 4: the "
        "can coming back level."
    ),
}
SIZE = {
    "swing": (
        "Size: the handle is about 150 canvas pixels long (about 38 art pixels, a little over half the farmer's "
        "height) and only 12 canvas pixels (3 art pixels) thick."
    ),
    "pour": "",
}


CAN_SHEET = (
    "Draw a sprite sheet of ONE small metal watering can, no farmer, no hands, as a 4 by 4 grid of cells, each 256 "
    "by 384 canvas pixels, the can centred in each cell with clear magenta all round it. The reference image shows "
    "the can's design and palette: a grey-blue steel body, an arched carrying handle on top, a long spout ending in "
    "a round sprinkler rose. Draw the can SMALL and in FINE pixels: every art pixel is a 4 by 4 canvas block (the "
    "outline is only 4 canvas pixels wide, not 8), like the pixel size of the farmer's hat and boots in the "
    "other sheets. With its spout the can is about 112 canvas pixels wide and about 76 canvas pixels tall (28 "
    "by 19 art pixels), about a quarter of a cell's width. The same can in all 16 cells. Rows from the top: (1) seen from behind, the spout pointing away from the viewer, so mostly "
    "the back of the body and the handle arch show and the spout is foreshortened, rising behind the body; (2) "
    "seen from the side with the spout pointing to the right; (3) seen from the front, the spout pointing toward "
    "the viewer, so the round rose faces the viewer; (4) seen from the side with the spout pointing to the left. "
    "Columns, the same in every row: (1) level; (2) tipping a little, the back of the can lifting so the spout "
    "dips slightly; (3) tilted about 40 degrees forward, the rose lower than the body, as if pouring (no water, "
    "no drops); (4) level again."
)


def jobs() -> list[dict]:
    out = []
    for pose, text in POSES.items():
        out.append(
            {
                "id": f"pose-{pose}",
                "size": "1024x1536",
                "images": ["refs/ref-walk.png"],
                "prompt": text + " " + STYLE + " " + KEY,
            }
        )
    out.append(
        {
            "id": "can-sheet",
            "size": "1024x1536",
            "images": ["refs/ref-tool-can.png"],
            "prompt": CAN_SHEET + " " + STYLE + " " + KEY,
        }
    )
    for tool, desc in TOOLS.items():
        if tool == "can":
            continue  # drawn as a bare can (can-sheet) and placed on the fists by build.py
        pose = USED_WITH[tool]
        out.append(
            {
                "id": f"tool-{tool}",
                "size": "1024x1536",
                "images": [f"refs/ref-pose-{pose}.png", f"refs/ref-tool-{tool}.png"]
                + (["refs/ref-pose-pour-marked.png"] if tool == "can" else []),
                "prompt": OVERLAY.format(pose=pose, tool_desc=desc, hold=HOLD[pose], motion=MOTION[pose], size=SIZE[pose]) + " " + STYLE + " " + KEY,
            }
        )
    return out


if __name__ == "__main__":
    (ROOT / "jobs.json").write_text(json.dumps(jobs(), indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print("wrote", len(jobs()), "jobs")
