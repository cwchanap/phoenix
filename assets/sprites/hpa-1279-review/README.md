# HPA-1279 house interior art: generation record

The empty room, the two back walls, the door and the nine pieces of furniture
live in `assets/sprites/world-v2/house/` and `.../cutouts/`, with their bag
icons in `assets/ui/icons/` (placement contract in
`assets/sprites/world-v2/README.md`). This folder keeps how they were made. It
is `.gdignore`d and export-excluded; nothing here may be referenced at runtime.

The raw generations (112 files: every candidate PNG plus its JSON record) are
not in git. They live in the project files at
`next-mechanics/art/hpa-1279/raw/`; copy that folder here as `raw/` to rebuild.
`raw/`, `refs/`, `guides/`, `sheets/` and `out/` are git-ignored.

## Model and route

- OpenAI Image API, model `gpt-image-2.6-sunburst`, `POST /v1/images/edits`,
  quality `high`, `output_format=png`, two candidates per job (`n=2`), run from
  the cloud session on 2 Dec 2026 (UTC timestamps in `raw/*.json`). The model
  often returns real RGBA transparency even though the prompts ask for flat
  magenta, so `post_common.key_out` handles both.
- `gen.py` and `post_common.py` are the HPA-1278 pipeline copied unchanged.
  `gen.py` reads `jobs.json`, requires `--model`, and saves each image
  untouched as `raw/<id>-<k>.png` with a JSON record beside it (model, size,
  images sent, full prompt, usage). New candidates continue the numbering.
- The wall and door jobs were run a second time (candidates 3 and 4) after the
  first walls read low next to the farmer; the prompts did not change, the
  guides did (wall height 112 → 144 texels).

## Prompts and reference images

`jobs.py` writes every job into `jobs.json` (id, images sent, size, exact
prompt) and builds the images it sends:

- `guides/<id>.png`: a flat-shaded massing guide on flat magenta. Furniture
  uses the HPA-1363 `Guide` renderer (imported from `../hpa-1363-review`) in
  the game's 2:1 projection at the piece's exact footprint; the walls and the
  door use a straight-on elevation guide (post and rail layout, the window
  bay, the door bay). `guides/meta.json` holds each footprint and content box.
- `refs/` style sheets cut from the existing art on a grey backdrop:
  `ref-props.png` (farmhouse, laundry, build board, stone lantern, bench,
  barrel, crates, mailbox), `ref-house.png` (the farmhouse large),
  `ref-ground.png` (paving, gravel and grass phase sheets and the pier) and
  `ref-icons.png` (the Kumo Mart tool, parcel and crop bag icons). The `iconm-*`
  jobs also send `refs/sprite-<piece>.png`, the built sprite on grey.

Image 1 fixes the footprint and the pose, image 2 is the palette and outline
style. The prompt is the subject, then shared blocks: the image note, the
style block (match the style sheet, flat colour steps, top-left light, no
anti-aliasing, no text), the transparent-background block, and for the walls
the room layout.

Jobs: `floor` and `tatami` are drawn from directly above (the floor from the
ground sheet); `wall-right` (10 cells), `wall-left` (8 cells, one window) and
`door` (one two-cell bay) are drawn straight-on; `futon`, `low-table`,
`floor-cushion`, `bamboo-shelf`, `paper-lantern`, `folding-screen` and
`clay-brazier` are drawn in the iso view over their guide; `icon-<piece>` are
the eight bag icons from `ref-icons.png`. The `iconm-*` jobs redraw five icons
(tatami, table, shelf, paper lantern, brazier) from the built sprite so the
icon matches the piece that is placed; they exist only after `build.py` has
run once.

## Post-processing

`build.py` reads `picks.json` (the candidate chosen by eye per job, plus a few
options) and writes the runtime PNGs. Every resample is an area average; the
alpha ramps from 0.25 to 0.75 like the HPA-1362 cutouts so the linear filter
sees a one-pixel edge with no halo. Never nearest-neighbour, never AI art
shrunk to 32 px.

- **Floor**: the plank picture is cut between two board joints (six boards, so
  the rows wrap) and its columns cross-faded over an eighth of the width, giving
  a patch that tiles. Each of the four phases is the 4×4 supersampled
  projection of one cell of the 2×2-cell patch onto the 64×32 diamond.
  Candidate 2. The patch is only two cells wide, so a faint repeating knot
  shows across a large room; a bigger patch would need the 2-cell frame
  contract changed.
- **Tatami**: the top-down picture projected at 2x onto the 2×2 footprint,
  with a 6-texel edge (lit lower-left, shaded lower-right). Candidate 1.
- **Walls and door**: the straight-on art is shear-mapped into the 2:1
  projection (premultiplied, column shifts, box filter): one cell along the
  wall becomes 64 texels across and 32 down, the face 144 texels tall.
  `wall-right` candidate 4, `wall-left` candidate 3, `door` candidate 4. The
  left wall and the left door are the right-hand art mirrored and darkened by
  0.86, since that face turns from the light. A see-through window is filled
  with the nearest wall colour before the shear.
- **Furniture**: cut like the HPA-1363 buildings. The scale makes the content
  as wide as the guide's content, the lowest opaque row sits on the frame's
  last row, the frame is `(w + h) * 64 + 64` wide. Low table 1, floor cushion
  1, bamboo shelf 1, paper lantern 2, folding screen 1, futon 1, clay brazier 1
  (scaled to 0.85 of its guide).
- **Icons**: the keyed art fitted into a 58 px box on a 64×64 canvas with
  binary alpha. Floor cushion, folding screen and stone lantern use the first
  `icon-*` candidates; tatami, table, shelf, paper lantern and brazier use the
  matched `iconm-*` ones. The stone lantern is the existing cutout; only its
  icon is new.

## Reading "front door seen from inside"

The ticket asks for a front door seen from inside. The room's two visible
faces are the back walls, so the door is a sliding double door in one wall
bay, with `door-right.png` for the right wall and `door-left.png` for the
left. It is an overlay on the wall piece, not a separate room face. The
code ticket picks the bay.

## Rebuild

From this folder, with numpy, scipy, Pillow and requests installed:

```bash
python jobs.py                              # guides/, refs/, jobs.json
OPENAI_API_KEY=... python gen.py --model gpt-image-2.6-sunburst <ids>   # new candidates (costs credits)
python build.py                             # runtime PNGs -> ../world-v2, ../../ui/icons
python sheets.py [out_dir]                  # review contact sheets (not in git)
```

`build.py` reproduces the committed PNGs from the raws in the project files.
The contact sheets (empty room, furnished room, every piece, the icons) are
kept with the raws and on the Linear ticket, not in git.
