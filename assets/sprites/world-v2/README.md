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
- `cutouts/*.png`: 50 accepted single-prop cutouts at **2x**: 192×192 frames
  unless the review README states a larger multi-cell frame (its sizes, doubled).
  Drawn at `WorldContract.PROP_ART_SCALE` (0.5) with the linear filter, so
  every frame covers the same world pixels as before and the bottom-centre
  anchors do not move; `Sprite2D.offset` is in texture pixels, so it is double
  the old value. Re-cut from the HPA-861 source sheets with
  `hpa-861-review/recut_2x.py` (area average, not nearest-neighbour).
- `crops.png`: 256×576 crop atlas at 2x, 64×96 frames (drawn at half scale like
  the cutouts, `FarmView.CROP_OFFSET`), rows Turnip/Potato/Pumpkin/
  Komatsuna/Eggplant/Melon and columns growth stages 1–4
  (`FarmView.CROP_TEXTURE`). Rows 4–6 are the HPA-1338 specialty crops;
  rebuilt by `hpa-861-review/recut_crops_2x.py` (rows 1–3 from the HPA-861
  sheets, rows 4–6 from the HPA-1338 raw generations, which live in the project
  files). The original 1x recipe is in `assets/ui/KUMO-MART-ART.md`.
- `soil.png`: 128×32 tilled/wet soil atlas, 64×32 frames.

HPA-863 pruned the superseded review scaffolding from
`assets/sprites/hpa-861-review/`: the redundant `ground-v2/*-00..11.png`
splits, `tiles/`, individual `cutouts/crop-*.png` stages, candidate atlases,
previews, review scenes and stale `.import` sidecars are gone. Only the
generation source sheets, the prompt record and `.gdignore` remain there.
The legacy starting-farm and town source sheets/prompt record moved to
`assets/sprites/provenance/`, which is also `.gdignore`d and export-excluded.
Nothing under either provenance folder may be referenced at runtime.
`tools/stamp_farm_ground.gd` is the only writer of the farm ground TileSet
and cell data; `town_tileset.tres` carries the standalone town sources.
