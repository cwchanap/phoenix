# HPA-1363 town art: generation record

The buildings, street props and ground decals for the bigger town live in
`assets/sprites/world-v2/town/` (contract in `assets/sprites/world-v2/README.md`).
This folder keeps how they were made. It is `.gdignore`d and export-excluded;
nothing here may be referenced at runtime.

## Model and route

- OpenAI Image API, model `gpt-image-2`, `POST /v1/images/edits`, quality
  `high`, `output_format=png`, two candidates per job (`n=2`), 29–30 Nov 2026
  (UTC timestamps in `raw/*.json`). The API rejects `input_fidelity` for this
  model, so every request went without it.
- Called from codex on the owner's Mac (`codex exec --model gpt-6-luna -c
  model_reasoning_effort=xhigh`): codex wrote `gen.py` from `CODEX-BRIEF.md`
  and ran it. `gen.py` reads `jobs.json` and saves each image untouched as
  `raw/<id>-<k>.png` with a JSON record beside it (model, size, images sent,
  full prompt, usage).
- Only the picked candidate of each item is kept in `raw/`; `picks.json`
  names it.

## Prompts and reference images

`guides.py` writes every job into `jobs.json`; the exact prompt sent is also in
each `raw/<id>-<k>.json`. Each building or prop job sends two images:

1. `guides/<id>.png`: a flat-shaded massing guide in the game's 2:1 projection
   at the item's exact footprint, on flat magenta (cyan for the cherry tree,
   whose blossom is magenta-adjacent). `guides/meta.json` holds each guide's
   footprint and content box. The guides are what keep footprints, heights and
   entrance faces right; the model followed them closely.
2. `refs/ref-buildings.png` or `refs/ref-props.png`: style sheets built by
   `guides.py` from the existing world-v2 cutouts (farmhouse, storehouse,
   today's town buildings, kei truck, trees and small props).

The prompt is the item's subject text (`ITEMS` in `guides.py`), then shared
blocks: the building scale note (Showa/Heisei rural town, farmhouse scale,
bigger than the kei truck), the guide instructions, the style block (match the
second image's palette, outline, flat colour steps, top-left light, no
anti-aliasing), the flat-background block (no ground, no shadow, no readable
text, blank sign boards), and for the houses and shop-houses a note that the
sprite is also used mirrored.

The railway track job sends only `refs/ref-ground.png` and asks for a seamless
top-down track on magenta (`raw/railway-track-2.json`).

The crosswalk job never reached the Image API: the account ran out of credits
(HTTP 429, "no credits remaining") just before it. It was generated on 1 Dec
2026 with codex's built-in image generation tool instead (as HPA-1338 was), with
the same prompt and `refs/ref-ground.png`; that tool does not report its model
id. Two candidates came back; `raw/crosswalk-2.png` (warm cream paint) was
picked over a colder white one. `raw/crosswalk-2.json` records the tool, the
prompt and the source file.

## Post-processing

`post.py` (buildings and props), for each pick in `picks.json`:

1. Key out the background: pixels within a summed RGB distance of 110 of the
   corner colour (the model returns about `#EE0BEE`, not pure magenta) go
   transparent, and specks under 60 source pixels are dropped.
2. Alpha keeps the whole keyed silhouette; inside a 4 px edge band, pixels
   tinted toward the key take the colour of the nearest clean pixel, so no
   fringe survives the average.
3. Scale so the content is as wide as the guide's content (the street lamp
   ×1.45, to stand taller than the farmer), area-average it (premultiplied
   BOX, never nearest-neighbour), bottom-align it on the frame's last row and
   centre it on the guide's content centre.
4. Ramp alpha from 0.25 to 0.75 (as the HPA-1362 cutouts), giving the linear
   filter a one-pixel edge with no halo.

`decals.py` (1x ground decals): keys the railway generation, measures the
sleeper period by autocorrelation, cuts two sleepers per cell starting on a
gap, and projects it onto a 1×2 footprint. For the crosswalk it lays out bars
about 0.19 cells wide with equal gaps across 2- and 3-cell roads, each bar one
of the eight generated stripes in turn, so the wear and chips are the model's. Each output pixel is the
area average of 4×4 samples and belongs to exactly one footprint cell, so
repeated decals tile without gaps or overlap.

## Rebuild

From this folder, with numpy, scipy, Pillow and requests installed:

```bash
python guides.py                           # guides/, refs/, jobs.json
OPENAI_API_KEY=... python gen.py <ids>     # new candidates into raw/ (costs credits)
python post.py                             # buildings and props -> ../world-v2/town/
python decals.py raw/railway-track-2.png raw/crosswalk-2.png   # decals -> ../world-v2/town/
```

`post.py` and `decals.py` reproduce the committed town PNGs byte for byte.

## Contact sheets

`sheets/*.webp` (lossless) show every item at in-game scale (camera zoom 3,
2x art at half scale with the linear filter, decals 1x nearest) on paving and
on grass, beside the farmhouse, the kei truck, the player and a villager, with
the houses and shop-houses both as drawn and mirrored. `layout.py` writes
`layout.json` and `contact_sheet.gd` renders it in a windowed Godot:

```bash
python layout.py
mkdir -p <out_dir>
godot --path ../../.. --script "$PWD/contact_sheet.gd" -- "$PWD/layout.json" <out_dir>
```
