# world-v2 runtime art

Accepted HPA-861 art, promoted once for HPA-863. Generation prompts, processing
notes and the review conclusions stay with the source sheets in
`assets/sprites/hpa-861-review/README.md` (that folder is `.gdignore`d and
export-excluded; nothing under it may be referenced at runtime).

- `ground/<material>-phases.png`: 12 four-phase material sheets, four 64×32
  cells ordered `(0,0),(1,0),(0,1),(1,1)`; pick by cell parity
  `posmod(x,2) + 2*posmod(y,2)`.
- `ground/A-to-B.png`: 23 two-material transition sheets, 16 corner masks by
  four phase rows; mask bits are corner `(0,0),(1,0),(0,1),(1,1)`.
- `ground/multi-junctions.png` + `multi-junctions.json`: the indexed
  three-material corner tiles for the farm layout.
- `cutouts/*.png`: 50 accepted single-prop cutouts (HPA-861, plus the seven HPA-1279 house pieces below) at **2x**: 192×192 frames
  unless the review README states a larger multi-cell frame (its sizes, doubled).
  Drawn at `WorldContract.PROP_ART_SCALE` (0.5) with the linear filter, so
  every frame covers the same world pixels as before and the bottom-centre
  anchors do not move; `Sprite2D.offset` is in texture pixels, so it is double
  the old value. Re-cut from the HPA-861 source sheets with
  `hpa-861-review/recut_2x.py` (area average, not nearest-neighbour).
- `crops.png`: 256×1152 crop atlas at 2x, 64×96 frames (drawn at half scale like
  the cutouts, `FarmView.CROP_OFFSET`), rows Turnip/Potato/Pumpkin/
  Komatsuna/Eggplant/Melon/Strawberry/Tomato/Corn/Sweet potato/Daikon/Napa
  cabbage and columns growth stages 1–4 (`FarmView.CROP_TEXTURE`, 12 `vframes`).
  Rows 1–6 are the historical six-row atlas: rows 4–6 are the HPA-1338 specialty
  crops, rebuilt by `hpa-861-review/recut_crops_2x.py` (rows 1–3 from the HPA-861
  sheets, rows 4–6 from the HPA-1338 raw generations, which live in the project
  files). That script writes a 256×576 six-row atlas to `world-v2/crops.png` by
  default, so running it now would overwrite the 12-row atlas: always pass an
  explicit scratch output path. The original 1x recipe is in
  `assets/ui/KUMO-MART-ART.md`. Rows 7–12 are the HPA-1277 seasonal crops
  (Strawberry spring; Tomato and Corn summer; Sweet potato autumn; Daikon and
  Napa cabbage winter), appended by a one-off build script that leaves rows 1–6
  untouched. The picked sources, prompts and that script are not in git: they
  are in the project files under `next-mechanics/art/hpa-1277/` (`raw/` the
  picked generations with their JSON records, `recipe/` the jobs, reference
  sheets, `picks.json` and `build.py`, run as `python build.py --raw ../raw --out
  <repo>/assets`). Their UI icons,
  Almanac pictures and seed packets are `assets/ui/crops/<crop>*.png`
  (`strawberry`, `tomato`, `corn`, `sweet-potato`, `daikon`, `napa-cabbage`).
  The game draws them once HPA-1272 adds the crops.
- `soil.png`: 128×32 tilled/wet soil atlas, 64×32 frames.
- `town/`: the HPA-1363 buildings, street props and ground decals for the
  bigger town (generation record in `assets/sprites/hpa-1363-review/README.md`).
  Buildings and props are 2x art like `cutouts/`: draw each `Sprite2D` at
  `WorldContract.PROP_ART_SCALE` with the linear filter and
  `offset = (0, -frame height / 2)` under a root at
  `WorldMath.footprint_ground_anchor()` (the footprint's horizontal centre on
  its south corner's row); frames are `(w + h) * 64 + 64` wide. Entrances and
  shop fronts face the lower left (+y face); the market hall's open front
  faces the lower right (+x face). `house-*` and `shop-house-*` also work
  mirrored (`flip_h`, same square footprint and anchor). Small overhangs
  outside the footprint are art, not footprint: the cafe's hanging sign, the
  market hall's eaves and the station's track-side canopy. `TownContract.PROPS`
  places them and `TownMap` builds them at `_ready()`; the earlier
  `cutouts/station.png`, `cafe.png` and `seed-shop.png` placeholders are gone,
  and `cutouts/market.png` stays as the produce stall.

  | Sprite | Footprint (x × y) | Frame |
  | --- | --- | --- |
  | `station.png` (canopy on the −y track side) | 7 × 3 | 704 × 480 |
  | `school.png` | 7 × 3 | 704 × 576 |
  | `market-hall.png` | 3 × 4 | 512 × 384 |
  | `seed-shop.png`, `cafe.png`, `post-office.png`, `house-a.png`, `house-b.png` | 3 × 3 | 448 × 384 |
  | `shop-house-a.png` / `shop-house-b.png` | 3 × 3 | 448 × 448 / 448 × 480 |
  | `koban.png`, `sandbox.png` | 2 × 2 | 320 × 288 |
  | `bus-stop.png`, `swing.png` | 2 × 1 | 256 × 192 |
  | `slide.png` | 1 × 2 | 256 × 192 |
  | `cherry-tree.png`, `bicycle-rack.png`, `nobori.png`, `curve-mirror.png` | 1 × 1 | 192 × 192 |
  | `street-lamp.png` | 1 × 1 | 192 × 224 |

  The decals stay 1x like the ground: scale 1, nearest filter, the same
  anchor and `offset = (0, -frame height / 2)`, drawn below actors.
  `railway-track.png` (96 × 48) is one cell of track along x on a 2-cell bed
  (footprint 1 × 2); repeat it every cell, or `flip_h` it for a track along y
  (footprint 2 × 1). `crosswalk-road-x-<n>.png` crosses an n-cell road that
  runs along x (footprint 2 × n), `crosswalk-road-y-<n>.png` one along y
  (footprint n × 2), for n = 2 (128 × 64) and 3 (160 × 80).

HPA-1278 added the hills and mine art. The picked sources, prompts and build
script are not in git: they are in the project files under
`next-mechanics/art/hpa-1278/` (`raw/` the picked generations with their JSON
records, `recipe/` the jobs, reference sheets, `picks.json` and `build.py`, run
as `python build.py --raw ../raw --out <repo>/assets`):

- `cutouts/{cedar,boulder,ore-vein,bamboo-clump,reed-bed,clay-bank}.png` and
  `<spot>-used.png`: 192x192 spot props, ready and used-up frames sharing one
  canvas and ground contact (bottom-centre), so a spot swaps its texture in
  place.
- `cutouts/cliff-left.png`, `cliff-mid.png`, `cliff-right.png` and
  `mine-mouth.png`: the quarry wall, sheared to the 2:1 projection. One cell
  along the wall is 64 texels across and 32 down, the face is 112 texels tall.
  A piece's base edge runs from `(0, 112)` to `(64 * cells, 112 + 32 * cells)`;
  place each piece so that edge lies on the wall's base line along +x and
  chain the next one where it ends. `cliff-left` is 1 cell (64x144),
  `cliff-mid` 2 cells and repeats seamlessly (128x176), `cliff-right` is 1
  cell (128x144): its darker one-cell side face rises from the end of the
  base edge, so the canvas is wider than `64 * cells`. The
  mine mouth is an overlay (79x136): its left post stands at `(0, 96)` on its
  canvas and its base follows the same slope.
- `assets/ui/icons/{wood,stone,iron-ore,bamboo,reed,clay,bamboo-basket,
  charcoal,clay-pot,axe,sharp-axe,pickaxe,sturdy-pickaxe}.png`: 64x64 item
  icons.

- `house/` and seven more `cutouts/` pieces: the HPA-1279 house interior
  (generation record in `assets/sprites/hpa-1279-review/README.md`). Nothing
  loads them yet. Cell `(0,0)` is the room's north corner, +x runs down the
  right and +y down the left, and both back walls stand on the north corner:
  - `floor-phases.png` (256 × 32, 1x, nearest) is the plank floor in the
    ground's four-phase layout, pick by cell parity `posmod(x,2) + 2*posmod(y,2)`
    from the room's own `(0,0)`; the board seams wrap, so any size tiles.
  - The walls and the door are 2x art at `PROP_ART_SCALE`, one cell along a
    wall = 64 texels across and 32 down, face 144 texels (72 px) tall.
    `wall-right.png` (640 × 464) covers 10 cells along the `y = 0` edge with
    its top-left at `(corner.x, corner.y - 72)`; `wall-left.png`
    (512 × 400) covers 8 cells along the `x = 0` edge with its top-right at
    `(corner.x, corner.y - 72)` (world pixels) and has a window two cells from the
    corner. Posts fall on every second cell. Both are drawn behind everything
    in the room; the left wall is the right-hand art mirrored and 14% darker.
  - `door-right.png` / `door-left.png` (128 × 208) are a sliding front door
    for one two-cell bay, drawn on top of the wall over cells `c` and `c + 1`
    (even `c` from the corner). In world pixels at `PROP_ART_SCALE` 0.5 (top-left
    coordinates, `centered = false`), right: `(corner.x + 32c, corner.y - 72 + 16c)`;
    left: `(corner.x - 32(c + 2), corner.y - 72 + 16c)`. For example, right `c = 6`
    sits `(+192, +96)` from the wall's top-left. Its threshold stands on the wall's
    foot line.
  - Furniture is cut like the `town/` props (frame `(w + h) * 64 + 64` wide,
    anchor on the footprint's south corner row): `house/futon.png` 2 × 1
    (256 × 192; `flip_h` with the footprint turned 1 × 2 to lie along the
    other wall), `cutouts/tatami-mat.png` 2 × 2 (320 × 192, flat: draw it
    below actors like a decal), `low-table.png` and `folding-screen.png`
    2 × 1 (256 × 192), `floor-cushion.png`, `bamboo-shelf.png`,
    `paper-lantern.png` and `clay-brazier.png` 1 × 1 (192 × 192). The
    existing `stone-lantern.png` is reused, only its icon is new.
  - Bag icons are `assets/ui/icons/<piece>.png`, 64 × 64, one per cutout
    above plus `stone-lantern` (eight in all; the futon has none).

- `cutouts/boundary-stone-ring.png` and `cutouts/boundary-stone-cracked.png`:
  the HPA-956 chapter boundary marker (generation record in
  `assets/sprites/hpa-956-review/README.md`), drawn by `farm_map.tscn`
  (HPA-958): the stone on `Entities/BoundaryStone` once its scene has closed
  and the ring as the flat `StoneRing`. Both
  are 2x art at `PROP_ART_SCALE` with linear filtering. The 192 × 96 ring is
  a flat bare-soil decal centred on the ground beneath the player and marker;
  its filled 184 × 92 oval spans about two cells across the isometric grid.
  The 192 × 192 stone shares the same ground position, bottom-centre anchor
  and one-cell footprint; the visible stone occupies 34 × 37 texture pixels.

HPA-863 pruned the superseded review scaffolding from
`assets/sprites/hpa-861-review/`: the redundant `ground-v2/*-00..11.png`
splits, `tiles/`, individual `cutouts/crop-*.png` stages, candidate atlases,
previews, review scenes and stale `.import` sidecars are gone. Only the
generation source sheets, the prompt record and `.gdignore` remain there.
The legacy starting-farm and town source sheets/prompt record moved to
`assets/sprites/provenance/`, which is also `.gdignore`d and export-excluded.
Nothing under either provenance folder may be referenced at runtime.
`tools/stamp_farm_ground.gd` is the only writer of the one ground TileSet
(`scenes/world/terrain_tileset.tres`, 36 sources) and of the farm, hills and
town `Ground`/`Backdrop` cell data; the town has no tileset of its own.
