# HPA-1280 farmer action poses and tool overlays: generation record

Art for the action animations (HPA-1276): three two-handed/one-handed action poses for the
farmer and four tool overlays that sit on top of them. This folder keeps how they were made.
It is `.gdignore`d and export-excluded; nothing here may be referenced at runtime. No game code
changes in this ticket.

| Output | File | Layout |
| --- | --- | --- |
| Action poses | `assets/sprites/player-actions-2x.png` | 768x384: three 256x384 blocks side by side, **Swing, Pour, Crouch** |
| Tool overlays | `assets/sprites/tool-overlays-2x.png` | 1024x384: four 256x384 blocks side by side, **hoe, axe, pickaxe, watering can** |

Every block is laid out exactly like `player-walk-2x.png`: 4 rows by 4 columns of 64x96 frames,
rows in the walk sheet's facing order (`WorldMath.Facing`: **UP/back, RIGHT, DOWN/front, LEFT**),
columns are the four key frames of the action. Frame `(row, col)` of an overlay lines up with
frame `(row, col)` of its pose: Swing carries the hoe, axe and pickaxe, Pour carries the can,
Crouch has no overlay. In game: same `Sprite2D` setup as the player (scale 0.5,
`offset (0, -40)`, linear filter), overlay frame index = pose frame index, overlay drawn above
the farmer (it is a top layer; the fists are the gripping point).

| Pose | Frames, left to right |
| --- | --- |
| Swing | raise (fists at hat height) / swing down / strike (tool low in front) / recover |
| Pour | lean (fist at the waist) / tip / hold (fist at chest height, wrist turned) / return |
| Crouch | bend / reach (deep crouch, hand to the ground) / pull / stand |

Contact sheets and looping GIFs are on the Linear ticket and in the project files
(`next-mechanics/art/hpa-1280/`), not in git. The raw generations are there too
(`next-mechanics/art/hpa-1280/raw/`): every candidate PNG with the JSON record beside it (model,
size, images sent, full prompt, usage).

## Model and route

- OpenAI Image API, model `gpt-image-2.6-sunburst` (the id the owner supplied for "gpt image
  2.6"), `POST /v1/images/edits`, quality `high`, `output_format=png`, `n=2`, 1024x1536 canvas
  (a 4x4 grid of 256x384 cells = 4x the 64x96 frames), 2 Dec 2026.
- Run from the cloud sandbox through the environment's proxy (`gen.py`, jobs from `jobs.py`).
  The model returns real RGBA transparency, so no magenta keying is needed even though every
  prompt still asks for a flat magenta background.

## Jobs and references

`jobs.py` writes `jobs.json` (not committed); the exact prompt of every call is also in its
`raw/<id>-<k>.json`. `refs.py` and `build.py refs` build the reference images in `refs/`.

| Job | Output | References sent |
| --- | --- | --- |
| `pose-swing`, `pose-pour`, `pose-crouch` | a 4x4 sheet of the farmer in the action, empty hands (closed fists around an invisible handle) | `ref-walk.png`: the existing walk sheet at 4x |
| `tool-hoe`, `tool-axe`, `tool-pickaxe` | a 4x4 sheet with only the tool, in the farmer's hands | the picked Swing sheet at 4x (`ref-pose-swing.png`), the tool's icon (`ref-tool-<tool>.png`, from the game's inventory icons) |
| `can-sheet` | a 4x4 sheet of one bare watering can (level / tipping / pouring, four views) | `ref-tool-can.png` |

Every prompt is a job note, a grid description (cell size, row order, figure size and boot
baseline copied from the walk sheet), a character description, the four key frames, a shared
style block (the reference's palette, outline and flat colour steps, light from the top left) and
a shared key block (flat magenta, no ground, no shadow). The pose jobs say the figure must be drawn
at exactly the reference's size with the boots on the reference's baseline; the model holds the
size to within 2%.

## Post-processing (`build.py`)

1. Key on the alpha channel (`post_common.key_out`), dropping specks; every connected component
   goes to the grid cell its centre is in.
2. **Poses.** One scale per sheet: 1/4, corrected by the ratio of the sheet's median hat width to
   the walk sheet's (0.99 to 1.02 here), premultiplied area average (never nearest-neighbour).
   Each frame is then placed by its boots: the lowest row at least 6 px wide on row 87 (8 clear
   rows below, like the walk sheet) and the boots' centre column on x = 32, so a pose frame
   replaces a walk frame with no jump in size or position and the body does not slide between
   the frames of one pose. A reaching arm that would cross the frame edge slides the figure back
   inside.
3. **Overlays.** The picked pose sheet enlarged 4x was the layout reference, so the hoe, axe and
   pickaxe sheets are reduced by exactly 4 with no per-frame placement. The watering can is the
   exception, see below.
4. **Outline match.** The 2.6 model draws softer outlines than the sheet HPA-1361 made (median
   outline luminance 38 against 28). The one-pixel silhouette outline of every pose and overlay
   frame is darkened by a gain of 0.78 (`post_common.darken_ring`, alpha untouched) so a pose
   frame does not read lighter than the walk frame it replaces.
5. `post_common._key_alpha` recolours only rim pixels below alpha 160 (`SOFT_ALPHA`). The earlier
   sheets used 255, which recoloured whole one-pixel outlines with the fill colour here.

## Watering can: drawn bare, hung on the fist in code

Asked to draw the can in the farmer's hand, the model ignored both the pose and a cyan marker
dot on the fist and put a large can across the chest and face. So `can-sheet` draws only the
can, and `build.py can_block` scales each can by 0.7 (area average) and hangs it under the fist of
its Pour frame (`CAN_BELOW`, `CAN_OUT`; the fist is the far end of the arm in the band between
the chin and the boots, `fist_markers`). It is kept inside the frame. The first Pour candidates
stretched the arm out, which left no room for a can in a 64 px frame, so the Pour pose was
regenerated with a bent, compact arm.

## Picks

| Job | Pick | Why |
| --- | --- | --- |
| `pose-swing` | 2 | raise frame keeps the face visible in the front view (candidate 1 covered it with the fists) |
| `pose-pour` | 5 | candidates 1 to 4 stretched the arm to the frame edge; of the compact ones 5 holds the stance (6 drifted into a walking stride) |
| `pose-crouch` | 2 | the stand frame is the most upright, so it flows back into idle |
| `tool-hoe` | 3 | round two: a flat blade at a right angle on a thin handle in every frame (round one read as a hammer or pick) |
| `tool-axe` | 3 | round two: consistent head, thin handle, head down at the ground in the strike frames |
| `tool-pickaxe` | 3 | round two: consistent pick head, handle sloping through the fists |
| `can-sheet` | 5 | the finest pixels (4 px outline); 1 to 4 were coarse (8 px) or the same size |

Round one of the overlays (candidates 1 and 2) drew thick 6 px handles that covered the face in the
front and back views and a hoe that looked like a pick; round two added a size, a face-clearance
line and an explicit hoe description. Candidates not picked are in the project files.

## Rebuild

From this folder, with numpy, scipy, Pillow and `requests`:

```bash
python refs.py                                   # refs/ from the game's art (axe, pickaxe icons from PR #64's branch until it merges)
python jobs.py                                   # jobs.json
OPENAI_API_KEY=... python gen.py --model gpt-image-2.6-sunburst --n 2 pose-swing pose-pour pose-crouch   # costs credits
python build.py poses && python build.py refs    # picks.json + raw/ -> player-actions-2x.png, refs/ref-pose-*.png
OPENAI_API_KEY=... python gen.py --model gpt-image-2.6-sunburst --n 2 tool-hoe tool-axe tool-pickaxe can-sheet
python build.py overlays                         # -> tool-overlays-2x.png
python sheets.py                                 # contact sheets and GIFs in sheets/
```

`raw/` (the generations) is not in git; pull the picked files from the project files first.
