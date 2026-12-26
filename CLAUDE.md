# Phoenix handoff

## Runtime

Phoenix is a Godot 4.7.2 project using the standard non-.NET editor and
statically typed GDScript. Open the repository in Godot and run
`scenes/app/app.tscn`; WASD moves, `1`–`8` pick a seed slot (or assign, swap,
replace, or take out the selected seed while the Bag tab is open), Space
automatically tills, plants, waters, or harvests the faced farm cell (in the
hills it chops, mines, cuts or digs the faced gathering spot), and E
interacts — physical near-contact first, exact raw cell only as the
fixture/legacy fallback — with the farmhouse door, the shipping bin, farm
workbench, the three trucks, town Seed Shop, Harvest Market, or faced
villager. E at the farm door goes inside (HPA-1275, no game time), E at the
futon in the house opens the sleep card (the only place to sleep), and E at
the house's own door comes out again. E at any truck opens the
`TruckPanel` destination card (HPA-1273): W/S pick one of the other two
places, Enter drives (30 game minutes), Esc stays. A new run opens on the
skippable six-scene prologue: Enter, Space or a click finishes a line still
typing, then advances one line, and Esc or Skip acknowledges at any moment.
Chapter 1 (HPA-957, HPA-958) then runs over the live game: the story scene
takes the same Enter, Space or click per line, and Esc skips it. From 1 April
E at the bush between the yard gate and the field looks into the brush.
There is no JavaScript or Tauri runtime in the current checkout.

- I/B/C/K/J open and close Bag, Almanac, Calendar, Kumo Mart, and Messages
  while the world is available; each panel gates movement and closes on its
  matching key, and the same keys also open that app while Pause is up. HUD
  icons can be clicked, and `?` or `/` (or the tile beside Resume) toggles
  Controls from the phone home (Esc backs out of Controls first).
- Messages (HPA-957) is Kenta's chat: W/S scroll (held keys repeat), and J
  or the footer's close button leaves. Opening it reads every chat.
- Kumo Mart is the online phone shop (HPA-1337): WASD moves between picture
  tiles, Enter opens the order sheet, Enter there orders, Esc backs out of
  the sheet. Only Enter/keypad Enter open and order (never Space, the
  farming key). Orders work on either map at any hour with no clock cost.
  On a seed's sheet (HPA-1339) A/D step the quantity and M picks the most
  the wallet affords.
- The Bag app (HPA-1270) has two tabs, Bag and Warehouse: Q and E switch
  them, WASD moves over the stack grid, R cycles the sort (Type, Count,
  Value, Name), `1`–`8` (or clicking the `SeedSlotRow` beside the phone)
  assign, swap, replace, or take out the selected Bag seed stack, and Enter
  (never Space) opens the send sheet for the selected stack, where A/D step
  the amount, M takes all that fits, Enter moves it and Esc backs out.
  Sending to the warehouse works on any map with no clock cost; bringing
  items back works only at home (the farm or the farmhouse).
- The Calendar app (HPA-1271) is one month page: a Mon-first 6x7 grid with
  today, the month-end Harvest Market, known weather and one readiness
  icon per day (plus "+N"), a twelve-month strip, and a Coming Up list.
  Q and E turn the page through the year and W/S scroll Coming Up. Once a
  month has closed, the page before the current one (Q) is last month, with
  its weather (HPA-958).
- E at the farm workbench (HPA-1274) opens the `WorkbenchPanel` crafting
  card: W/S pick a recipe, A/D and M set how many goods (tools and the
  warehouse shelves make one), Enter (never Space) crafts and the card
  stays open, Esc leaves. A row that cannot be made now is dimmed, and
  Enter on it lets the session's refusal toast say why.
- F inside the farmhouse (HPA-1275) switches decorate mode on and off; on
  any other map, or over another modal, it does nothing. The farmer stops
  and the clock pauses like under any modal, and a cursor moves over the
  floor grid: W/A/S/D step it one cell along the grid's axes (held keys
  repeat), Q/E pick a piece from the furniture in the Bag, R flips it,
  Enter (never Space) places it, X picks up the piece under the cursor, and
  F or Esc leaves. Green means the piece fits; red means it overlaps,
  leaves the floor, or covers the bed, a door cell or (a standing piece)
  the farmer's feet.
- `scripts/game/seed_slots.gd` (`SeedSlots`, PHX-83) owns the pure eight-slot
  quick-bar rules (`SLOT_COUNT = 8`, `State` enum, `auto_fill()`, `assign()`,
  `pick_allowed()`, `canonical_slots()`); `scripts/ui/seed_slot_row.gd`
  (`SeedSlotRow`) draws the shared bottom-left row used both in the world and
  beside the Bag app (the retired `SeedCard`, `2` key, `select_seeds` action,
  `GameRules.next_held_seed()`, and `cycle.svg` are removed). `GameHud` mounts
  both the tip card and message arrival banner inside one 480 px right-edge
  `Notices` column under the wallet (layering: HUD, modals, `SeedSlotRow` and
  `Notices`, prologue, travel, toast; the banner hides under modals with its
  5 s timer still running). `UiStyle` replaces failing colours in place and
  exposes named WCAG >=4.5:1 roles (`ACTION`/`ACTION_EDGE`, `ACCENT`/
  `ACCENT_DEEP`, `PAGE`/`HOME_BAR`, `KUMO_PAGE`/`KUMO_LINE`/`KUMO_HOME_BAR`,
  `INK_MUTED`, `HEADER_CHIP`, `TAG_BLUE`, `VIOLET_DEEP`, `LEAF_DEEP`, `BAD`)
  plus `action_keycap()` and shared `primary_action()`/`set_primary_action()`,
  enforced across every built screen by `tests/support/contrast_check.gd` and
  `tests/integration/test_ui_contrast.gd`.
- M chooses the maximum quantity in the Seed Shop, Shipping, the
  Workbench, a Kumo Mart seed sheet, or the Bag send sheet; O opens Settings
  from Pause only; Tab dismisses the visible contextual tip (it stays visible
  over Pause/Settings/Bag/Almanac/Calendar/Kumo Mart/Messages and is masked
  by the other modals).

## Architecture

- `scripts/world/world_contract.gd` is the single source for fixed world
  constants: 48x40 map, projection, spawn, movement, footprints, anchors,
  farm/path cells, the ordered last-writer terrain table, fences, and
  perimeter (camera bounds derive from `MAP_SIZE` and `CAMERA_TOP_PADDING` via
  `WorldMath.map_camera_bounds()`). Do not duplicate those values in scene
  checks or gameplay code.
- `scripts/world/world_math.gd` is framework-free pure math for projection,
  inverse projection, cell lookup, diamonds, facing, targets, projected
  logical footprints, and `view_above()`, the camera view that centres a
  point above a panel covering the bottom of the screen (decorate mode and a
  field story scene). It does not own nodes, input, physics, or gameplay state.
- `scenes/world/world.tscn` and `scripts/world/world_shell.gd` own the world
  shell: the one authored `Player` instance, the shell-owned `RainLayer`
  (persistent rain at `z_index = 6`, drawn above ground/soil/effects and
  below farm `HomesteadAmbience` at `z_index = 7`, `TargetHighlight` at
  `z_index = 10`, and each map's Y-sorted `Entities` at `z_index = 20`), the
  shell-owned `TargetHighlight`, and the `GameHud`.
- HPA-1273 hills: `scripts/world/hills_contract.gd` (`HillsContract`) is the
  single source for the 34x28 hills map (layout draft 1): its ordered
  terrain (stamped on the farm `terrain_tileset.tres`, so farm ground tiles
  and the shell `RainLayer` show there), the quarry cliff and mine mouth,
  the truck `(16,21)` with arrival `(17,22)`, the 40 gathering spots in
  save order, scenery, camera bounds, work/interact regions, and the
  front-face sort proxies (every spot, the truck and occluding scenery).
  `scenes/world/hills_map.tscn` + `scripts/world/hills_map.gd` (`HillsMap`)
  build the props and collisions from it at `_ready()` and swap a spot to
  its `-used` art from the snapshot. `GatherRules` is the one stateless
  gathering table: six `SpotKind`s with hits, pieces per hit and regrow
  nights, each mapped to a bag item and a `FarmingAction` (`CHOP`, `MINE`,
  `CUT`, `DIG`, after the farm four) whose minutes and stamina sit in
  `GameRules` like any farming action, so `_cost_for()` stays the one cost
  seam. `GameSession.gather()` works a spot through
  `apply_target_action()`: same day rules as farming, `SPOT_USED_UP` with
  no cost once used up, `BAG_FULL` when its material does not fit, and
  `NOTHING_TO_GATHER` (neutral, no prompt) when Space faces no spot; spots
  regrow in `_end_day()` and persist as the `spots` list. The six materials
  are unsellable `ItemRules` rows. Space in the hills works the raw target
  when it is a spot, so the highlighted diamond always wins, even over a
  nearer spot's contact (owner's call, 2026-12-05); only when the raw
  target is not a spot does `WorldShell._work_target()` fall back to the
  nearest faced contact within E's reach (it shares `_nearest_faced_cell()`
  with E's resolver), so a probe that slides past a one-cell spot still
  answers; the farm stays tile-exact. Farming and
  the bin refuse off the farm as before, and the bed works only in the
  farmhouse. The quarry `Cliff` draws
  at z 15, over `TargetHighlight` and rain and under `Entities`. Every
  gathering hit shares `MATERIAL_GATHERED`, which `_sfx_for_code()` leaves
  silent: `WorldShell._attempt_target_action()` passes the previewed spot's
  kind to `GameHud.play_gather_sfx()` after `_finish_command()`, and
  `GameHud.GATHER_SFX` (one entry per `SpotKind`) picks the stream. Like the
  farming sounds it plays at the command commit, as the pose starts.
- `scenes/world/farm_map.tscn` and `scripts/world/farm_map.gd` (`FarmMap`)
  own the authored 48x40 farm map: the stamped `Ground`/`Backdrop`
  `TileMapLayer`s, `FarmSoil`, `FarmActionEffects`, `HomesteadAmbience`
  (`z_index = 7`, river ripples only — rain rendering lives in the shell
  `RainLayer` at `z_index = 6` so ripples remain over rain streaks), the
  farm `StaticCollision` bodies, the below-actor `PierDeck`, and the
  `Entities` Y-sort root. `FarmMap` derives its collision geometry from
  `WorldContract` and `WorldMath` at `_ready()`, defines its `SPAWN` from
  `WorldContract`, and derives `camera_bounds()` via
  `WorldMath.map_camera_bounds(MAP_SIZE)`. Its `Ground` and camera `Backdrop`
  cells are authored data stamped by `tools/stamp_farm_ground.gd` from the
  ordered `WorldContract.TERRAIN_RECTS` table, so the camera corners show
  continuous grass/water/road rather than grey. The parked kei truck stands
  at `TRUCK_CELL`/`TRUCK_ARRIVAL`.
- `scripts/world/terrain_table.gd` (`TerrainTable`, HPA-1364) is the one
  stateless terrain helper the three map contracts share: `material_at(rects,
  map_size, cell)` is the ordered last-writer lookup (clamping every queried
  cell to the map edge, defaulting to grass) behind `WorldContract`,
  `HillsContract` and `TownContract` `.material_at()`, and
  `collision_rects(map_size, blocks)` merges a map's blocking cells into
  horizontal runs for `GameMap._add_terrain_collisions()`. A contract still
  owns its own `TERRAIN_RECTS` and its blocking-material set.
- `scenes/world/town_map.tscn` and `scripts/world/town_map.gd` (`TownMap`)
  own the authored 64x52 town (HPA-1364, layout draft 2: the station plaza on
  the railway, a street grid with sidewalks, the market square, the
  shotengai, the children's park, the school, the riverside cherry park, the
  shrine grove and the east rice paddies). Its `Backdrop` and `Ground`
  `TileMapLayer`s are stamped from `TownContract.TERRAIN_RECTS` onto the
  shared `terrain_tileset.tres`, a `Decals` node (z 5, below actors) draws
  the railway track and the two crosswalks from `TownContract.decals()`, and
  its own `Entities` Y-sort root holds one root per `TownContract.PROPS` row
  (270 of them: id, art, footprint, blocks, flip), the three residents and
  the parked truck (`GameMap._truck()`, shared with the hills) at
  `TownContract.TRUCK_CELL`/`TRUCK_ARRIVAL`. `TownMap` builds all of it, and
  its `StaticCollision` (terrain blockers, props, the truck, the three
  `0.6x0.6` villager footprints and the perimeter bands), at `_ready()` from
  the tables; every prop wider or deeper than a cell gets a
  `<Id>SortProxy` through `multi_cell_occluders()`, and every prop except the
  low `LOW_ART` (benches, bushes, crates...) joins `player_occluder`
  (`NO_SHADOW_ART`, the nobori banners and the river reeds, are the only art
  without a ground shadow).
  `TownContract` is the single source for the map size, terrain (blocking
  `paddy`, `rail` and `water`), props, decals, the truck and door cells, the
  villager cells and footprints, and the derived camera bounds — parallel
  constants stay banned. The shop and the market hall are entered like the
  farmhouse door: `SHOP_CELL` `(22,9)` and `MARKET_CELL` `(25,18)` are
  walkable door cells in front of their building, and their E contact
  footprints are thin slices of the building face
  (`WorldContract.door_contact_footprint()`, the helper the farm door slice
  uses too; HPA-992 stretched the hall's slice over its whole +x produce
  front, still keyed to `MARKET_CELL`, since the hall shows no door).
  Building art spills past its footprint (crates, sacks, awnings),
  so `TownContract.ART_APRONS` records per multi-cell `town/` art how far its
  lowest pixels reach past the +x/+y faces and `prop_collision()` grows the
  blocking footprint by it (swapped when the sprite is mirrored): collision
  only, as sorting, fading and the sprite anchor keep the art footprint, and
  the shop and market slices are cut from the grown face. The shared
  `cutouts/` buildings (shrine, kura, greenhouse, tool shed, camphor) have no
  apron, on purpose: they keep their overhang on both maps, and growing them
  is a cross-map follow-up.
- `tools/stamp_farm_ground.gd` stamps all three maps in one pass
  (`stamped_maps()`: farm, hills, town), onto the one 36-source
  `terrain_tileset.tres` (12 four-phase materials, 23 transitions, the
  multi-junction atlas; `paving` joined the materials and `rail` aliases
  `gravel`), and fails on any cell of any `Ground` or camera `Backdrop` that
  resolves to no tile, so a town ground hole cannot be committed. A corner
  takes its vertex majority (alphabetic ties), which blends a material's rim
  into its neighbours, so a cell of a `WHOLE_MATERIALS` material (`soil`, the
  farm's `field`) is always its own pure tile (HPA-992): all 30 farmable cells
  read as soil and the grass starts just outside them, while every other edge
  on the three maps stamps as before. Re-run the stamper after touching
  `tile_for()` or a contract's terrain; `terrain_stamp_smoke.gd` and
  `test_ground_stamp.gd` fail on a stale scene.
- HPA-1275 farmhouse: `scripts/world/house_contract.gd` (`HouseContract`)
  is the single source for the 10x8 room (cell (0,0) is its north corner,
  the same projection as every map), the two-cell door bay `DOOR_CELLS`
  `(6,0)`/`(7,0)` in the right-hand wall with `DOOR_ARRIVAL` just inside,
  the fixed futon `BED_RECT` `Rect2i(3,0,2,1)` with `BED_CELL` `(3,0)`,
  the camera bounds (centred on the room, never smaller than one view),
  its two E regions (bed, then door) and the one furniture placement rule
  `can_place(layout, item, cell, flipped, standing_cells)`: the piece must
  lie wholly on the floor and never touch the futon or a door cell; a flat
  piece (only the tatami mat) may not overlap another flat piece and a
  standing piece may not overlap another standing piece, but a standing
  piece may sit on a mat (and a mat may go under one); a standing piece
  may not cover the cells under the farmer's feet (`standing_cells()`),
  a mat may. `footprint()` swaps width and height when flipped, so a 2x1
  lies 1x2 and the 2x2 mat stays 2x2. `GameSession` and
  `SessionStateValidator` both ask `can_place()` (the validator through
  `layout_is_valid()`), so a layout the game refuses is a layout a save
  refuses; `piece_at()` is the pick-up order (the standing piece over a
  cell first, then the mat under it). `scenes/world/house_map.tscn` +
  `scripts/world/house_map.gd` (`HouseMap`) build the plank floor
  (`house_tileset.tres`, four phases by cell parity), the two walls, the
  door bay, the futon and the perimeter collisions from it at `_ready()`
  inside a dark void, and draw the placed furniture from
  `snapshot["furniture"]` in `refresh()`: standing pieces are `Furniture<n>`
  `Entities` children with a footprint collision in `FurnitureCollision`,
  the tatami mat lies in the below-actor `FlatPieces` (z 5) with no
  collision or shadow, and every standing piece wider than one cell gets a
  `<Name>SortProxy` and an entry in `multi_cell_occluders()`. `refresh()`
  runs every game minute and rebuilds only when the list changed, and
  `WorldShell._refresh_from_session()` re-reads `multi_cell_occluders()`
  after every refresh because placing or picking up changes them at
  runtime. The shared prop helper (`_prop()`, `_art_sprite()`, the shadow)
  lives on `GameMap`. The house shows no rain streaks (`RainLayer` hides
  while `location == HOUSE`), no weather or season tint, and plays its own
  `music-house.wav` loop at every hour. `scripts/game/game_rules.gd` gives
  `MapId` a fourth value `HOUSE` that no truck lists (`TRUCK_MAPS` are the
  three truck maps and `travel_destinations()` is empty for the house) and
  `is_home()` (farm or house), which opens the warehouse for taking items
  out.
- `WorldShell.load_map(arrival)` is the only map load/replace path, and it reads
  the destination exclusively from `GameSession.snapshot()["location"]`
  (no independent map ID): the shell binds `player.target_highlight`
  once before the first call, then each swap cancels the held gesture,
  hides the prompt, closes user-opened modals via `hud.close_modals()`
  while preserving the morning summary and opening overlay, clears the
  target tint, detaches the persistent `Player`, frees the old map,
  instances the new one from `MAP_SCENES[location]` as the first `World`
  child (runtime order `FarmMap`/`TownMap`/`HillsMap`/`HouseMap`, `RainLayer`,
  `TargetHighlight`, `GameHud`; the same
  shell-owned `RainLayer` instance persists across swaps), reparents the same
  `Player` under the active `Entities` root at index 0 with `owner`
  restored so `World/%Player` keeps resolving, and places it via
  `player.enter_map()` at the map's `spawn_position(arrival)`, where
  `GameMap.Arrival` is `SPAWN` (a new run, a Continue, the Harvest Market's
  night), `TRUCK` (the parked truck's `TRUCK_ARRIVAL`) or `DOOR` (inside:
  `DOOR_ARRIVAL`; outside: the farm door's step `HOUSE_DOOR_CELL`, facing
  away from the house). The swap is presentation-only — `GameSession`, the
  `Camera2D`, `GameHud`, and its signal connections survive untouched.
  E at the active truck (`GameMap.truck_cell()`) opens the `TruckPanel`
  card listing `GameRules.travel_destinations()`; its Enter previews the
  chosen trip with `GameSession.preview_travel()`, opens `TravelOverlay` via
  `GameHud.play_travel()` (a registered blocking modal), and defers both
  `GameSession.travel()` and `load_map(GameMap.Arrival.TRUCK)` to the
  mid-beat opaque-scrim swap so session, map, and clock agree throughout;
  farm-only `FarmView`/effects/ambience calls are gated behind an active
  `FarmMap` cast. The doors have no overlay: E at the farm door or the
  house door calls `GameSession.use_door()` (`DOOR_USED`, no clock cost, any
  hour, legal over a pending morning summary, `NOT_AT_DOOR` anywhere else)
  and then `load_map(GameMap.Arrival.DOOR)`.
- HPA-743 E resolution is contact-first: `WorldContract.interact_regions()`,
  `TownContract.interact_regions()` and `HouseContract.interact_regions()`
  pair each canonical interactable cell with its collision footprint (the
  farm door, the town Seed Shop and the Harvest Market regions are the
  door-face slices `WorldContract.door_contact_footprint()` cuts from their
  buildings, the market's running the hall's whole front), and
  `WorldShell._resolve_interactable()` is the single
  resolver for E hints, `interact()`, and every modal submit handler. It
  picks the nearest footprint contact within the inclusive
  `WorldContract.INTERACT_REACH_PIXELS` (14 px) with a strictly positive
  screen facing dot (contract order breaks ties), refuses when an in-reach
  region is unfaced, and only falls back to the exact raw target cell when
  no region is nearby and that cell's own contact is faced (the target can
  be the walkable door step under the feet) — Space/hold farming stays
  tile-exact. The farm's
  boundary-stone region (HPA-958) exists only while S3 waits
  (`FarmMap.stone_waits`), so `_refresh_from_session()` re-reads
  `interact_regions()` after every refresh and `_interactable()` refuses the
  cell otherwise. Static props
  opted into the `player_occluder` group fade their own
  `Sprite2D.self_modulate.a` toward `FADE_ALPHA` (0.45) through
  `WorldShell._update_occluder_fade()` at the top of `_process` before every
  early return, restoring to 1.0 when clear; shadows, crops, villagers and
  FX stay out, and no stored references survive map swaps. HPA-992: a prop
  fades only while its art is really drawn over the farmer's
  (`scripts/world/art_cover.gd`, `ArtCover.covers()`: an opaque pixel of the
  prop over an opaque pixel of the farmer, sampled through each sprite's own
  `Sprite2D.is_pixel_opaque()`, so the engine's frame, region, flip and alpha
  rules apply and there is no image cache; not the two drawn boxes), sampled
  every `SAMPLE_STEP` (2) world pixels with `covers_over()` taking the
  farmer's bounds once per frame, and
  a prop in `GameMap.LOW_PROP_GROUP` never fades however it sits against him
  (the farm's mailbox is one too, like every `TownContract.LOW_ART` art; a
  farm test holds the farm's props to that list).
  The farm's 85 fence pieces are occluders too, so a post in front of the
  farmer (the field gate) fades instead of hiding him.
- `scripts/game/game_rules.gd` is the closed rules/content source: crop
  economy, action time/stamina budgets, day/pacing/stamina/weather constants
  including `DRY_NIGHTS_TO_WITHER`, payout math, and the `CommandCode` enum
  returned by every command. It is stateless.
- VillagerRules owns frozen HPA-595 content and pure relationship policy.
- `scripts/game/content_rules.gd` (`ContentRules`) owns the frozen HPA-597
  content policy: `TUTORIALS` is the one tutorial identity/copy/completion
  table, plus prompt relevance and the harvest result tiers/totals. HPA-684
  adds the authored one-per-day `DIARY_LINES`/`diary_line()` sequence (Day 1's
  entry stays in the 14-entry table but is no longer shown, since the prologue
  replaced the old opening card) and the
  single `RESULT_TIERS` table holding each tier's title and epilogue; views
  render both as plain auto-translated Labels and never duplicate the copy.
  It is stateless.
- `scripts/game/game_session.gd` is the only mutable gameplay authority. All
  commands go through it; existing farming/economy commands return `GameRules.CommandCode`;
  social commands `talk_to`/`gift_crop` return one narrow result Dictionary local to those methods; `advance_clock()` is the passive-clock command, returning bool and clamping at the cutoff with no commit; views read the immutable `snapshot()` dictionaries and never session internals.
- Farming preview and every farming guard/budget check route through
  `GameSession._cost_for()`; rules-owned effective cost changes (HPA-460) land
  at that one seam, never at call sites. `_cost_for()` reads
  `CatalogRules.effective_action_cost()` with the persisted `owned_tools`
  list: the ¥20,000 Efficient Can (town, `buy_tool()` at the Seed Shop cell)
  waters for 1 stamina, the Kumo Mart Light Hoe tills for 2, the Harvest
  Basket harvests in 10 minutes, and the workbench's Sharp axe and Sturdy
  pickaxe (HPA-1274) chop and mine for 1.
- `scripts/game/item_rules.gd` (`ItemRules`, HPA-1270) is the one stateless
  table of everything holdable (seeds keep their `CatalogRules` ids, crops
  their crop keys; later tickets add rows here). A store is a map of item id
  to count; stacks are derived at `STACK_SIZE` (99) apiece, never stored.
  `room_for()` is the one limit check: the bag holds `BAG_STACKS` (40), the
  warehouse `warehouse_stacks(level)` from `WAREHOUSE_SIZES` (100, then 150,
  200 and 300 after each HPA-1274 shelf upgrade; the session's one saved
  `warehouse_level` number), and a store already over its limit may
  top up a stack it holds but never open one. HPA-1275's eight
  `ItemType.FURNITURE` rows carry a `size` (floor cells, x by y, unflipped),
  a `flat` flag (only the tatami mat) and, for the pieces too low to hide
  the farmer (low table, floor cushion, stone lantern, clay brazier), a
  `low` flag that puts them in `GameMap.LOW_PROP_GROUP` so they never fade,
  are drawn from the world cutout of their `icon`'s name, and cannot be sold. Every sellable row (the twelve
  crops and HPA-1274's three `GOODS`) is a shipping-bin item:
  `sellable_ids()` keys the `pending_shipment`/`shipped`/`month_shipped`
  tallies and `shipment_payout()` itemizes them in table order. It also owns `sorted_stacks()`
  for the four `SortOrder`s (unsellable items last by Value; Name sorts by
  the shown, translated name the view passes in).
- `GameSession` keeps one `bag` and one `warehouse` map in `state()` (they
  replaced the per-crop `seeds`/`harvested` counts); `snapshot()` still
  derives `seeds` and `harvested` crop-key views from the bag for the older
  panels. Everything that adds to the bag checks room first and refuses with
  `BAG_FULL` and nothing changed: harvest (also in the preview, so the
  blocked prompt says so), the Seed Shop, and taking from the warehouse.
  `send_to_warehouse()` works on any map, `take_from_warehouse()` only at
  home (the farm or the farmhouse, `GameRules.is_home()`; `NOT_AT_HOME`
  elsewhere); neither costs clock or stamina. The parcel
  fills the bag first and overflows into the warehouse, which may then go
  past its limit; each `delivered` line records its `warehoused` count and
  the morning card says how many went home. The HUD's wallet strip `Bag`
  segment shows stacks used and turns red at 40.
- `scripts/game/craft_rules.gd` (`CraftRules`, HPA-1274) is the one
  stateless recipe table: three goods (Bamboo basket, Charcoal, Clay pot)
  that sell at the bin, two tools, the three-step Warehouse shelves
  upgrade whose later steps cost more of the same wood, stone and money,
  and (HPA-1275) eight furniture recipes at 30 minutes each that make
  `ItemType.FURNITURE` items, which are unsellable (`NOT_SOLD_HERE` at the
  bin or Kumo Mart) and are placed in the farmhouse. The workbench panel
  therefore lists 14 rows, six at a time, scrolling to keep the selected
  one in view.
  `GameSession.craft(recipe, quantity, target)` works only at
  `WorldContract.WORKBENCH_CELL` on the farm: it counts the bag and the
  warehouse together and takes from the bag first, costs the recipe's
  minutes per craft and no stamina (refused past the 22:00 cutoff), puts
  goods and furniture in the bag and the rest in the warehouse, and refuses with
  `STORAGE_FULL` and nothing changed when neither has room. Tools join
  `owned_tools`; the upgrade raises `warehouse_level`. The Bag app's
  Warehouse tab shows the next size and its cost in an upgrade card.
- HPA-1275 farmhouse commands on `GameSession`: `use_door(target)` (above),
  `sleep(target)` works only at `HouseContract.BED_CELL` while
  `location == HOUSE` (`NOT_AT_BED` anywhere else; the farmer wakes where
  he lay down, so the map never changes — only the Harvest Market's night
  wakes him on the farm), `place_furniture(item, cell, flipped,
  standing_cells)` (`FURNITURE_PLACED`; `NOT_IN_HOUSE`, `NOT_FURNITURE`,
  `INSUFFICIENT_ITEMS` for a piece not in the bag, `CANNOT_PLACE_THERE`
  from the placement rule, `DAY_SUMMARY_PENDING`),
  `pick_up_furniture(cell)` (`FURNITURE_PICKED_UP`, `NO_FURNITURE_THERE`,
  `BAG_FULL` with nothing changed) and the side-effect-free
  `preview_place()` that answers what `place_furniture()` would. None of
  them costs clock or stamina. The layout is `furniture` in `state()` and
  `snapshot()`: an ordered list of `{item, cell, flipped}`.
- HPA-1275 decorate mode: `scripts/ui/decorate_panel.gd` (`DecoratePanel`)
  is a native, undimmed `GameHud` primary modal, so `has_blocking_modal()`
  gates the world as for any other. It owns only transient state, the
  cursor cell, the chosen piece and its flip, plus the tray of the Bag's
  furniture, and speaks through `GameHud` signals (`cursor_changed`, place
  and pick-up requests, `closed`); the HUD never touches the session.
  `WorldShell.open_decorate()` (F, only while the active map is a `HouseMap`)
  is the wiring: every cursor change asks `GameSession.preview_place()` (with
  the farmer's `HouseContract.standing_cells()`) and tells
  `HouseMap.show_decorate_cursor()` whether the piece fits, while place and
  pick-up requests become `place_furniture()`/`pick_up_furniture()` through
  `_finish_command()` (refusals toast, successes show no toast) and the map
  redraws. The room draws the cursor (`DecorateCursor`: grid lines and the
  footprint filled green or red under the room, the footprint's outline over
  it at absolute z 30 so the futon or a piece never hides it, a dashed
  one-cell outline on the cell X picks up from (the footprint's north
  corner; alone when nothing is chosen), and a translucent ghost of the piece, mirrored when flipped); closing
  the mode or swapping the map hides it. While it is open the farmer's own
  target highlight (`PlayerController.highlight_enabled`) and prompts are
  hidden and the camera zooms out to the whole-number
  `HouseContract.DECORATE_ZOOM` (2) and pins on
  `HouseContract.decorate_view(DecoratePanel.COVERED_HEIGHT)`
  (`PlayerController.frame_camera()`; `unframe_camera()` puts the world zoom
  and the room's limits back on close), so the whole room, back-wall pieces
  included, shows centred above the tray and key hints;
  `GameHud` keeps its refusal toast above the same height. The house-only
  Decorate shortcut tile in `HudChrome` (a `house_only` `AppShortcuts`
  entry) shows only while `location == HOUSE`.
- `scripts/game/catalog_rules.gd` (`CatalogRules`, HPA-1337) is the one
  stateless tool-and-seed table. Every item has exactly one source
  (`Store.SEED_SHOP`, `Store.KUMO_MART`, or HPA-1274's `Store.WORKBENCH`,
  whose two tools carry no price and are crafted, never sold); the town Seed Shop rows come
  from it (the town seeds and the Efficient Can) and Kumo Mart sells only
  what town never stocks: the specialty seeds (Komatsuna, Strawberry,
  Eggplant, Melon) and the two tools. It owns prices, icons, tool effects
  and fact-chip copy, and the ¥1,000 `DELIVERY_FEE`. Kumo Mart never closes
  (HPA-1271). HPA-1272 made both stores seasonal: `stock_for(store, day)`
  lists only the seeds whose crop grows that day's season (tools always),
  the panels rebuild their rows when the season turns, and
  `too_late_to_harvest()` flags, never blocks, a Kumo seed that could not
  ripen from tomorrow's delivery before its season ends.
- HPA-1272 grew `GameRules.CropKind` to twelve crops, each growing only in
  the seasons of `GameRules.CROP_SEASONS`. Town: Turnip, Potato (spring),
  Tomato 4 nights ¥3,000→¥6,000, Corn 7 nights ¥7,000→¥14,500 (summer),
  Sweet potato 5 nights ¥3,500→¥8,000, Pumpkin (autumn), Daikon 4 nights
  ¥2,500→¥5,500, Napa cabbage 6 nights ¥5,000→¥11,000 (winter). Kumo Mart:
  Komatsuna (spring, autumn and winter), Strawberry 6 nights
  ¥6,000→¥11,000 (spring), Eggplant and Melon
  (summer). Every crop table, `CROP_NOTES` (the Bag detail line), the
  `crops.png` atlas rows and every crop list in the UI key off
  `CropKind.size()`; no specialty crop beats every town crop on profit per
  night (`test_no_specialty_crop_beats_every_town_crop_on_profit_per_night`).
  A crop with no villager fan shows where its seeds are sold in the Bag and
  Almanac (`UiStyle.store_tag()`: a blue Kumo Mart or green Seed Shop pill),
  and the Almanac shows one `UiStyle.season_chip()` per growing season. Twelve crops fit by layout:
  the Bag grid is six 68 px stack tiles a row, the dialogue's gift chips
  (HPA-992) list only the crops the bag holds, wrap three a row and number
  the first nine listed (number keys 1-9 pick the Nth chip, not crop kind N;
  A/D still reach the rest; an empty bag shows one `GiftEmpty` line instead
  of chips, which also lets the card shrink so the portrait's face shows),
  the shipping bin lists only held sellable items and scrolls six rows at a
  time, the morning's shipment lines span the Bank card's full width and
  more than six turn into five-column count chips (as tall as six named
  rows), a Calendar day shows its first crop and counts the rest, and the
  Kumo parcel bar fits all five kinds. The morning's Kumo Mart card lists one
  line per delivered item in `DeliveredLines` (icon, name and, for seeds, a
  `×N` count even at 1; tools show the name only), one column up to three
  items and two beyond; its row sizes and the lock-screen clock (44 px) are
  what keep the fullest morning inside the 560x920 phone.
- `GameSession.order_online()` places a Kumo Mart order: pay at once (the
  first item into an empty parcel also pays the delivery fee, counted toward
  funds), no clock cost, tools one each and never when owned or already in
  the parcel, no cancel or refund. The day's
  `parcel` (item id -> quantity) is in `state()`, and `sleep()` delivers it
  next to the shipping payout: seeds into the Bag (the rest into the
  warehouse when the bag is full), tools into `owned_tools`,
  and the saved `delivered` list drives the morning summary's Kumo Mart
  card. Seeds may be ordered again into the same parcel (the tile shows a
  blue "+N"). Orders ride the one overnight save like every other daytime command
  (a deliberate choice, 2026-11-28; no save-on-order checkpoint): that save
  runs after delivery, so normal play only ever writes `parcel` empty, and
  quitting before bed rolls the day back, payment and order together.
- Map-owned commands enforce the active `location`: farming/shipping
  commands refuse off the farm (`_farm_index` returns -1 while
  `location != FARM`), sleeping and the furniture commands refuse off the
  house (`location != HOUSE`), `buy_seeds`/`buy_tool` and
  `visit_harvest_market` require the town shop/market cells, and
  `talk_to`/`gift_crop` require `location == TOWN` while `WorldShell`
  resolves which villager is faced from town interactables, and `gather()`
  requires `location == HILLS`. `travel(target, destination)` requires the
  exact active truck cell and a destination other than the current map,
  adds `TRAVEL_MINUTES` (30, clamped at the 22:00 cutoff), and sets the
  location — it stays legal after 22:00
  so a late drive cannot strand the player.
- GameSession owns relationship points, daily talk/gift flags, and close_friend_dialogue_seen.
- GameSession derives tutorial completion only inside `_commit()` via
  `ContentRules.tutorial_for_code()`; guard failures never complete a tutorial.
- HPA-957 story: `scripts/game/story_rules.gd` (`StoryRules`) is the one
  stateless table of story beats, `SCENE` rows with `lines` and `CHAT` rows
  with `messages` (`Sender.KENJI`/`KENTA`, text or a crop `photo`). Chapter 1
  has `s1_chat` (from 18:00), `s2_harvest` (the first Turnip harvest) and
  `s2_chat` (from 21:00, after it). `GameSession` keeps `story` (beat id ->
  the running day it played) and `messages_read` in `state()`, and
  `pending_scene` in `snapshot()` only. A beat plays once and counts as
  played the moment it fires, not when it is read or closed: `_play_beats()`
  runs after all refusals in `harvest()` (the crop), `use_door()` on the way
  in (the clock) and `sleep()` before the day ends (24:00, so a chat is dated
  the evening Kenji lay down). While one scene waits, another scene beat
  stays unplayed until its next trigger. A waiting scene refuses only
  `inspect_stone()` (`NOTHING_TO_INTERACT`, HPA-958), whose beat could not
  play then.
  `acknowledge_scene()` (`SCENE_ACKNOWLEDGED`/`NO_SCENE`) and
  `read_messages()` (`MESSAGES_READ`) cost no time and are silent. Chats are
  read by count (`StoryRules.unread_count()`, which both badges and the
  banner share), and the overnight save is the only save.
- HPA-958 finished chapter 1. A row may limit itself with `from_day`,
  `to_day`, `seasons`, `cooldown` (10 days, `COOLDOWN_DAYS`, since the latest
  beat of any kind) and `lapsed_by` (never once that beat has played).
  `s3_stone` (from 1 April) plays from `inspect_stone()` at
  `WorldContract.STONE_CELL` (`STONE_FOUND`, free and silent); `s3_gen_san`
  (after the stone), `s35_cafe` (after the first harvest, in spring) and
  `s4_ledger` (after the stone, 15 to 31 May) play from `talk_to()`, which
  then gives the talk's point and flag but no daily lines, so WorldShell
  opens no dialogue card, and it leaves the close-friend talk for later.
  `s5_withered` (from 1 June) plays when Kenji is on the farm with no morning
  summary pending: walking out of the house, or closing the summary there.
  The S2 rows, Gen-san's talk, S3.5 and S4 lapse with it. A scene line may
  carry `field` (`FieldOpening.WITHERED` or `CLEAN`, by
  `last_season_withered`), `after` (a beat that must have played) or
  `lapsed_by` (S3's "I'll ask Gen-san", dropped once his talk has lapsed);
  `StoryRules.scene_lines()` picks the lines the panel plays. A row's
  `sound` (`SceneSound`, HPA-959) is what plays while its scene waits or is up:
  `MYSTERY` (Gen-san's talk and S4) swaps the map's loop for
  `music-mystery.wav`, `WIND` (S5) stops the music and loops `story-wind.wav`
  on `GameHud`'s `StoryWind` player at the Sound level (its file is quiet, so
  it skips the ambience headroom) with the river paused, and a row without one
  keeps the map's music. S5 is also
  `shows_field`: `WorldShell` frames the field above the text box with
  `player.frame_camera()` and hides the target highlight until it closes.
  The stone is the `Entities/BoundaryStone` prop, a bush until `s3_stone`'s
  line flagged `uncovers_stone` shows (`StoryScenePanel.stone_uncovered` ->
  `FarmMap.uncover_stone()`, PHX-77; a skip before it uncovers it on close),
  then the cracked stone in the flat `StoneRing` (z 5). The beat counts as
  played when it fires, so `FarmMap` reads `pending_scene` too. While the stone
  waits, and until its scene uncovers it, `BoundaryStone/Peek` (its cutout
  behind the bush) shows a corner of it; at any other time it is an ordinary
  bush. The prop stays out of `player_occluder`, or a faded bush would
  leave that corner floating.
- The persisted HPA-597 fields (`intro_acknowledged`, `tutorial`, `shipped`)
  and HPA-1271's `month_shipped` are copied through `state()` and
  `snapshot()`; old saves missing them are intentionally incompatible.
- `_settle_pending_shipment()` pays the pending bin once and records both
  the lifetime `shipped` and this month's `month_shipped` counts; items
  carried in the bag are never auto-shipped. `ship_item(item, quantity,
  target)` (`ITEMS_SHIPPED`) takes any sellable bag item; materials refuse
  with `NOT_SOLD_HERE`.
- HPA-1271 endless year: `scripts/game/calendar_rules.gd` (`CalendarRules`)
  turns the session's one running `day` counter into the date — 365 days of
  the 12 real months, no leap day, Day 1 = Monday 1 March, Year 1, the year
  number going up from 28 February to 1 March; Spring Mar–May, Summer
  Jun–Aug, Autumn Sep–Nov, Winter Dec–Feb; weekdays are display only. The
  last day of every month is the Harvest Market (`is_market_day()`,
  `days_to_market()`). `scripts/ui/date_text.gd` (`DateText`) builds every
  shown date from translated templates with named placeholders ("Mon 1 Mar",
  "3月1日（月）"); views never format dates by hand. Nothing ends: sleep
  always advances, Kumo Mart never closes, and `ContentRules.diary_line()`
  returns "" after the 14 authored entries.
- `scripts/ui/money_text.gd` (`MoneyText`, HPA-955) draws every amount
  ("¥15,000", the same in all three languages); views never format money by hand.
- HPA-992 market warning: the market confirm card shows a second warning row
  (`DryCropWarning`) when `ContentRules.dry_crop_count(snapshot)` is above
  zero — immature crops not watered today, never on a rainy day, never ripe
  ones, and never a crop tomorrow's new season clears (`_end_day()` removes it
  before it checks water, so watering cannot save it). It informs only; Enter
  still opens the market.
- HPA-1272 seasons: `CalendarRules.season_of_day()`/`season_end()`/
  `is_season_start()` drive every season rule. Planting a seed outside its
  seasons refuses with `OUT_OF_SEASON` (the prompt and toast read
  "Turnip grows in spring."); the town shop and Kumo Mart stock only
  in-season seeds. The first morning of a season clears every crop on the
  field that does not grow in it, mature or not, counted as
  `season_withered` in the morning summary (a 12th summary key), whose
  Season card shows on each season's first morning with the crops now in
  season; `MorningSummaryPanel.shows_season()` is that one condition, and
  `GameHud.render()` plays `season-change.wav` once as the summary opens with
  the card (right after the month report closes, whose close is silent), on
  its own `JinglePlayer` at the Sound level, so dismissing the summary at once
  (the day-start sound on the shared `SfxPlayer`) never cuts it short. While
  a farm scene is still to show what the night did (`due_beat(ON_FARM)` on
  the new day: the 1 June morning), the card leaves out its withered count and
  the jingle stays silent (PHX-77).
  Tomorrow's weather rolls against `GameRules.RAIN_CHANCES` for
  tomorrow's season, except that the first and last days of every season are
  sunny
  (`GameRules.weather_for_day()`, HPA-958). What a season change clears stays
  one day as `husks` (`{cell, kind, growth}`), drawn by `FarmView` in the
  crop's own frame through `husk.gdshader` (grey; no sparkle or prompt):
  planting on one drops it, the next night empties them, and
  `last_season_withered` keeps the count. When Kenji sleeps through 1 June
  indoors they stay, and the days stay sunny, until S5 has played; they go as
  its scene closes. Calendar readiness markers stop at the crop's season
  end. `GameHud` lays a light `SeasonTint` (`SEASON_TINTS`) over the world.
- HPA-992 evening and night light: `scripts/world/night_light.gd`
  (`NightLight`) is the one stateless curve, a multiplier colour per clock
  minute (white until 17:00, warm orange at 18:00, cool and darkest from
  20:00, straight-line blends between the keys). `GameHud` draws it as
  `HudRoot/NightTint`, a `ColorRect` with a multiply `CanvasItemMaterial`
  placed after the season and weather washes and before the chrome, the
  phone apps, the cards and the prologue, so only the world is darkened; the
  farmhouse (`NightLight.world_light()`) is white at every hour. The target
  diamond is a world `Line2D` the tint darkens with the ground; it stays
  readable because its green/red/yellow keep their hue under the multiply.
  Never lift its `modulate` above white: `gl_compatibility` is RGBA8, so the
  value clamps per pixel before the multiply and only the weaker channels
  rise, turning green teal and red mauve (measured at 21:30). Prompt bubbles
  are HUD and never tinted. No lanterns, windows or night sounds.
- Both routes to tomorrow share `GameSession._end_day()`: sleeping, or on a
  market day `visit_harvest_market()` at the town market (`MARKET_HELD`,
  wakes at home on the farm). On a month's last day `_end_day()` also puts
  that month's counts in `pending_morning_summary["month_shipped"]` and
  starts `month_shipped` and the month-local `weather_history` over, keeping
  the closed month's as `last_month_weather` (the validator holds
  `weather_history` to `day_of_month(day)` entries, `last_month_weather` to
  the whole of the previous month and `month_shipped` in a summary to a
  market day). `GameHud` shows
  `MonthReportPanel` (`ContentRules.build_month_report()`, the result tiers
  per month) before the morning summary; `acknowledge_month_report()`
  (`MONTH_REPORT_CLOSED`) clears only `month_shipped`, and the summary then
  shows as on any morning; `acknowledge_morning_summary()` refuses with
  `DAY_SUMMARY_PENDING` while the report is still pending. WorldShell saves once after either route.
- `FarmSoil` in `scenes/world/farm_map.tscn` holds the non-Y-sorted farm
  ground decals. `Entities` (scripted as `scripts/world/farm_view.gd`,
  `FarmView`, a `FarmMap` child) remains the one Y-sort owner and renders
  crop sprites from session snapshots; it owns no gameplay state. House and
  player roots are bottom-center ground-contact positions
  with child sprites offset upward; they share a z-index and retain
  scene-tree order for exact-Y ties. Multi-cell occluders sit beneath runtime
  `<Name>SortProxy` nodes so the proxy can carry a temporary Y-sort key while
  the logical root stays on its contracted ground contact.
- `scripts/world/farm_action_effects.gd` (`FarmActionEffects`, a direct
  non-Y-sorted `FarmMap` child at z=5) renders transient farming success FX —
  cell strips under itself, the seed drop, the harvest pop under `Entities`.
  HPA-1276 retired the floating `ToolFx` sprites that rode the Player root;
  the action pose carries the tool now. `FarmMap._ready()` binds its
  `FarmView` via `effects.setup(entities)` — there is no `bind_player`.
  It owns no gameplay state; sprites/tweens free on completion.
- `scripts/ui/game_hud.gd` and `scenes/ui/game_hud.tscn` own presentation and
  modal state only. The HUD emits request signals and renders snapshots; it
  never touches `GameSession`.
- HPA-681 City Pop HUD: `HudRoot` is native 1920x1080. `HudChrome`
  (`scripts/ui/hud_chrome.gd`, code-built as `HudRoot/Chrome`) draws the
  clock card, the leaf stamina pill, the cream `Wallet` strip (money, bag
  stacks, market days, pending payout), the floating target prompt, the
  seed card, the clickable `Shortcuts` tiles, and the HPA-957 banner; HPA-1113
  replaced the money/MARKET/Bin pills and the `KEY_PILLS` with the wallet
  strip and `AppShortcuts` tiles. It owns no gameplay state and hides under
  modals.
  WorldShell picks the prompt per frame
  (`show_farming_prompt`/`show_blocked_prompt`/`show_interact_prompt`/
  `hide_prompt`) and passes the target cell centre in screen coordinates;
  GameHud owns the copy. `prompt_text()`, `prompt_icon()`, `action_icon()`,
  and `toast_text()` are the test seams. Only refusals raise the red toast,
  the last `HudRoot` child so it shows over modals; successes show no HUD
  text. The toast comes from `feedback_text()` alone, never from the sound:
  most refusals play CANCEL_SFX, while `BAG_FULL`, `STORAGE_FULL` and
  `WAREHOUSE_FULL` ("no room") play `bag-full.wav` and still toast. The one
  refusal that raises no toast is `SPOT_USED_UP` (HPA-992): a used-up
  gathering spot keeps the cancel sound, and the prompt bubble already says
  when it is back (`feedback_text()` still holds its line for the bubble's
  fallback).
- HPA-957 banner and badges: `GameHud.render()` puts the unread count on the
  HUD and phone Messages tiles (`AppShortcuts.set_unread()`), and shows the
  banner (Kenta's avatar and `StoryRules.banner_preview()` cut at a word,
  top centre, moved left of a wide wallet, 5 s) only when the number of
  arrived chats grew since the last snapshot with no morning summary waiting,
  so a Continue and a chat found on waking show only the badges. It is not a
  modal, and it goes as soon as nothing is unread. Each banner plays
  `message-ping.wav` once (HPA-959) on its own `PingPlayer`, so the door sound
  of the same moment is not cut.
- HPA-1113 `scripts/ui/app_shortcuts.gd` (`AppShortcuts`) is the one ordered
  shortcut table and the one `tile()` builder both surfaces use
  (`hud_entries()` and `phone_entries()`, with `global_toggle_entries()`
  naming the keys that toggle from world and phone), and
  `GameHud._toggle_app(id)` is the one route for shortcut clicks and global
  app-toggle keys. HPA-957 added the `messages` row (J) on both surfaces and
  took `controls` off the phone grid (`phone: false`); `PausePanel` builds
  that tile beside Resume with `AppShortcuts.entry()`.
- `UiStyle` is the City Pop design system: the mockup's tokens plus the
  HUD's widget hues (night clock card, mint stamina, cream wallet, seed card
  and shortcut tiles, coloured keycaps), the `CREAM` and `BADGE` tokens
  (HPA-1113), rounded `card()` styleboxes with shadows,
  `gradient_surface()` (a rounded box masking a GradientTexture2D via
  `clip_children`; Godot does not nest clips, so keep gradient surfaces out
  of another clip parent), `keycap()`, `badge_keycap()`, `pin()`, and
  `SlantTag`. One font, M PLUS 1, with the Noto JP/TC fallbacks. A keycap
  names its key as printed on the keyboard in every language:
  `keycap()`/`translucent_keycap()`/`badge_keycap()` labels never
  auto-translate (`test_ui_keycaps.gd`), so the CSV holds no rows for Space,
  Enter, Esc or Tab, while the caption beside a key (`Give %s`, `leave`)
  still translates.
- HPA-682 City Pop menus: every non-HUD surface is a native 1920x1080
  code-built control tree on a root-plus-script `.tscn`, HudChrome-style —
  no authored contents with runtime stylers, no 3x canvas scale. The nine
  phone-app panels (Pause, Settings, Bag, Almanac, Calendar, Kumo Mart,
  Messages, Sleep, and the morning summary) mount their content in the shared
  `PhoneFrame` (`scripts/ui/phone_frame.gd`): bezel, status-bar time, home
  indicator, app-header band, footer row, one content mount, and an
  `overlay_mount()` above the content for bottom sheets (Kumo Mart's order
  sheet); panels configure header content and accessories, add footer
  controls, and build body rows in the mount. HPA-1113 rebuilt `PausePanel`
  (`scripts/ui/pause_panel.gd`) as the phone home: the lock clock and
  weather/date line over a 3x2 `AppShortcuts` grid (Bag, Almanac, Calendar,
  Kumo Mart, Messages, Settings), a Controls view with four rows, one
  Resume/Back action button (Resume on the grid, Back with a mirrored play
  icon in Controls) and the Controls tile beside Resume, hidden in Controls.
  Shop, shipping, dialogue, `MarketConfirmPanel`, `MonthReportPanel`,
  `TruckPanel`, `WorkbenchPanel`, `StoryScenePanel`, `TravelOverlay`, title,
  and the intro overlay are native without the frame. `GameHud`
  remains the modal owner — no navigation framework or second session holder.
- DialoguePanel owns transient line/focus/gift-choice presentation only.
- HPA-957 `scripts/ui/line_player.gd` (`LinePlayer`) is the one line playback,
  moved out of `OnboardingOverlay`, with two users: the prologue
  (`Mode.PROLOGUE`, still the node named `OpeningPanel`) and the story scene
  (`Mode.STORY`). It owns the dock, name tag, role pill and body, the
  portrait, narration, scrim and note card (prologue only), typing and motion,
  the line index, the Enter/Space/click/Esc handling and the keyed tween
  helpers; the owner adds its own controls through `dock_footer()` and
  `dock_overlay()` and drives it with `play()`, `reshow()`, `advance()`,
  `skip()` and `stop()`. `locked` holds back only `advance()`. In `STORY`,
  narration sits in the white box with no name tag, and Kenji's thoughts get a
  violet-to-blue tag and top line, a "Thinking" pill and slanted violet text
  in parentheses (a `FontVariation` on each font of the fallback chain).
- HPA-957 `StoryScenePanel` (`scripts/ui/story_scene_panel.gd`) draws the
  waiting scene over the live game view. It is a session-driven modal like the
  morning summary: the snapshot's `pending_scene` opens and closes it, no other
  panel replaces it, a map swap does not restart it, and `WorldShell` turns
  `scene_acknowledged` (finish or skip) into `acknowledge_scene()`.
  `GameHud.render()` shows one session modal at a time (month report, then
  morning summary, then story scene) and hides the others before opening the
  winner; presenting the same beat again keeps the current line. Its place tag
  reads `GameRules.MAP_NAMES`, one name per `MapId`, which the truck card
  shares. A talk scene's row names its `villager`, who stays up while Kenji
  speaks, darkened but opaque (`LinePlayer.STORY_LISTENER_TINT`, HPA-958; the
  prologue's listener stays see-through); `COVERED_HEIGHT` is what the text
  box hides. On a scene's last line the button reads "Close" instead of
  "Next", and a row with `ends_chapter` (S5) turns the chapter pill into
  "END OF CHAPTER 1".
- HPA-957 `MessagesPanel` (`scripts/ui/messages_panel.gd`) is Kenta's chat on
  `PhoneFrame`: the whole history, a date pill per chat, and one NEW tag, on
  Kenta's first message, for each chat unread when it opened (`GameHud` sends
  `messages_read_requested` only after `open_panel()` has stored that count). It opens at the first unread
  chat, or at the end.
- OnboardingOverlay is code-built under `GameHud` (like DialoguePanel) and
  forwards opening/tutorial visibility through the existing
  `modal_state_changed` signal; it owns no gameplay state.
- `ContentRules.PROLOGUE_SCENES` (with `LineKind`) is the single prologue
  story table: six scenes, 58 lines, English source text translated through
  the CSV. `OnboardingOverlay` renders it through its `LinePlayer`, keeps only
  the transient scene index (the player holds the line) and has no save state;
  `intro_acknowledged` stays the only flag, and `SlantTag.set_tag()` retitles
  the scene tag in place.
  Enter or Space (`ui_accept`) and a click on the passive panel advance one
  line, the last page's Begin Day 1 acknowledges once, and Esc or Skip
  acknowledges from any page without opening Pause. Narration pages draw a
  bottom `Scrim` gradient behind the text.
- HPA-1250 animates the prologue with stock nodes only (no shaders, no new
  art). Each scene's `motion` dictionary in `PROLOGUE_SCENES` sits beside its
  background and holds its camera drift and effect positions in 1920x1080
  stage space; a line's `cue` (`&"windows"` on Gen-san's "Power's on" line)
  triggers a stage beat. `PrologueStage` (`scripts/ui/prologue_stage.gd`,
  code-built beside `OpeningPanel` and drawn beneath it) owns the painting,
  the eased camera drift, and every scene effect (glow sprites,
  `CPUParticles2D`, beams, tints, the `kei-truck.png` truck); the UI around it
  never moves with the camera.
  `LinePlayer` owns typing at 30 characters a second (the first Enter
  finishes the line, the next advances), the portrait slide and breathing, the
  listener dim, the name tag entrance and the note drop; `OnboardingOverlay`
  owns the fade through black, the scene tag entrance, the Continue bob and
  the Begin Day 1 pulse, run through the player's keyed helpers. The keyed
  tweens are transient; acknowledging kills them all and
  empties the stage, so Esc mid-fade or mid-typing ends in the same state as
  finishing. `OnboardingOverlay.animate` is the fixture opt-out, like
  `WorldShell.clock_running`: false shows every page whole and still, one
  page per Enter.
- The prologue's music is `GameHud`'s, not the overlay's: `music-prologue.wav`
  plays on its own `PrologueMusic` player while the snapshot's
  `intro_acknowledged` is false (2 s fade-in from silence; the in-game
  `MusicPlayer` stays stopped but holds the Music-setting level). The first
  render after Day 1 begins — Begin Day 1, Skip or Esc alike — crossfades it
  into the in-game loop over 2.5 s, equal-power. `apply_settings()` caches the
  configured Music level and, only when that level changes, kills any fade in
  flight and settles both players at it; Sound, Window, Tips and Language
  updates leave a running fade alone. A Continue into an already acknowledged
  run never starts the prologue loop.
- GameHud.has_blocking_modal() remains the single world-input gate.
- `scripts/world/world_shell.gd` is the only production session holder and
  coordinator: it owns the `GameSession` instance, wires HUD signals to
  session commands, refreshes the shell `RainLayer` unconditionally plus
  the active farm map's `FarmView` and `GameHud` from snapshots, and gates
  world input while a modal blocks.
  Do not create a second session holder.
- Hold-to-work is transient `WorldShell` state (`ACTION_HOLD_DWELL_SECONDS`,
  0.15s): a fresh press fires the target once and dwelling on eligible cells
  works one at a time. Each gesture locks the action from its starting farm
  tile, or from the first farm tile reached while walking in; release before
  using a newly resolved action on that same hold. While a gesture is locked,
  a farm tile resolving a different action previews neutral with no hint —
  the preview must never advertise work the hold will not do.
  Seed/focus/modal/day changes cancel the hold immediately. HPA-1276 poses
  pace that cadence: one dispatch guard at the top of
  `_attempt_target_action()` covers the fresh press, the held repeat and the
  one-shot, so the ~0.333 s pose freezes movement, facing and new work until
  it ends. The press still arms the gesture during a pose — a press held
  through unlock dispatches once after the normal dwell (stable-target dwell
  accumulates under the pose, uncapped, checked only after the bound-action
  check in `_advance_action_hold()`), while a released tap never queues.
  Modal disable, `load_map()` and travel clear pose and hold together; the
  passive clock keeps ticking under a pose.
- `WorldShell` runs the HPA-263 passive day clock: `_process` calls
  `_advance_passive_clock(minf(delta, CLOCK_DELTA_CLAMP))` only while
  `clock_running` and the window-focus flag hold — the flag seeds from
  `Window.has_focus()` at `_ready()`, is set only by
  `NOTIFICATION_WM_WINDOW_FOCUS_IN` while any focus-out flavor clears it,
  because application focus-in can arrive while the window is still
  hidden — and the helper
  itself gates on `_world_input_enabled`, so every blocking modal and
  window focus-out pauses the clock with no catch-up on resume. The
  per-frame delta clamp (0.1 s, mirroring `RainLayer.RAIN_DELTA_CLAMP`)
  keeps a hitched or stalled frame from banking game minutes. Whole minutes
  tick at `GameRules.REAL_SECONDS_PER_GAME_MINUTE` (0.15 s/min, the
  UAT-derived modeled pacing rate) into `GameSession.advance_clock()`, which
  clamps at the 22:00 cutoff — farming is refused there while movement,
  the truck, town shopping, shipping, and sleep stay open. `clock_running` is the
  deterministic test opt-out checked only at the `_process` call site;
  fixtures set it false so frames never tick.
- `scripts/player/player_controller.gd` owns input sampling for
  movement/facing/targeting plus the `player-walk-2x.png` walk cycle
  (4x4 facing rows, idle column 0, strides `1→2→3→2` at 8 poses/second
  gated on real velocity with one pose of rest grace), on a
  `CharacterBody2D` carrying the one `Camera2D`. `WorldShell` reparents it
  into the active map's `Entities` per load and calls
  `enter_map(spawn, camera_bounds, map_size)`, which applies the map's
  placement, camera limits, and perimeter bounds, resets the walk to DOWN
  idle, and repaints the bound `target_highlight` immediately.
  `move_and_slide()` supplies Godot-native response against projected
  logical collision polygons; do not port the old grid-axis resolver.
  `WorldMath.target_cell()` returns the cell under a probe
  `TARGET_REACH` (0.5) of the facing's `TARGET_OFFSETS` ahead of the
  feet (32 px sideways, 16 px up/down): the target is always the tile
  directly in front, at most one tile ahead, and a quarter turn or a step
  moves it to an edge-adjacent tile. A probe exactly on a cell edge
  resolves toward the facing, so a player on a cell centre still targets
  the facing's corner neighbour; only the exact centre lines let a turn
  move corner to corner. Farming prompts anchor on that
  cell but never sit lower than `WorldShell.PROMPT_PLAYER_CLEARANCE`
  above the feet, so the bubble clears the farmer's hat.
  Physics interpolation is on project-wide but scoped to the player:
  `AppRoot` opts out, `Player` opts in (its `Camera2D` runs on the
  physics callback), so the player moves every rendered frame on
  high-refresh displays while UI and FX tweens stay uninterpolated;
  `enter_map()`, `frame_camera()` and `unframe_camera()` share
  `_snap_camera()`, which resets interpolation around `reset_smoothing()`
  so a map entry or a decorate framing snaps.
  The renderer Y-sorts the interpolated, snapped player, so front-face sort
  proxies sort `WorldShell.FRONT_SORT_MARGIN` (3 px) above the physics
  pose, clearing a full physics tick of movement plus snap.
- HPA-1276 action poses extend that sprite: `play_action(action,
  action_facing)` assigns the one existing `facing` field (no duplicate
  pose-facing), zeroes velocity/walk grace and paints column 0; while
  `_pose_block >= 0`, `_physics_process` advances columns 0..3 at
  `ACTION_FPS` (12, ~0.333 s) and returns before input sampling, facing
  updates and `move_and_slide()` (the target highlight still refreshes).
  `is_action_playing()` reports the lock;
  `cancel_action()` restores the walk texture, disables the body region,
  hides `ToolOverlay` and repaints idle through `_update_visuals()` —
  completion, `set_input_enabled(false)` and `enter_map()` all funnel
  through it, and a repeated `set_input_enabled(true)` never restarts a
  pose. The sheets are `player-actions-2x.png` (768x384: Swing|Pour|Crouch
  256x384 blocks) and `tool-overlays-2x.png` (1024x384: hoe|axe|pickaxe|can);
  each block is its own 4x4 grid of 64x96 frames in the walk sheet's facing
  order, selected by `region_rect = Rect2(256*block, 0, 256, 384)` while
  `hframes`/`vframes` stay 4, so body and the hidden `ToolOverlay` sibling
  Sprite2D (same position/offset/scale/filter, no y-sort or collision
  change) share `frame = int(facing) * 4 + column` when the overlay is
  shown. `ACTION_POSES` is a total const table over
  `GameRules.FarmingAction` to [pose block, tool block] (`-1` = bare
  hands); a missing entry `push_error`s rather than
  falling back. `WorldShell.action_animations_enabled` is the fixture
  opt-out like `clock_running`: false skips only the pose and its dispatch
  lock — dispatch, feedback and cell FX are unchanged.
- scripts/app/app_root.gd owns title/load/launch lifecycle and one concrete SaveRepository.
- There is no result screen or completed run (HPA-1271): Continue always
  enters the world, and a report morning reopens the month report in game.
- scripts/persistence/save_file.gd owns schema-v15 JSON transport only; older
  schema versions are intentionally incompatible and there is no migration.
  PHX-83 moved to schema 15 for the eight `seed_slots` and `picked_slot`
  (replacing `selected_seed`). HPA-958 earlier moved to schema 14 for `husks`, `last_season_withered` and
  `last_month_weather`. HPA-957 earlier moved to schema 13 for `story` (beat id -> day played) and
  `messages_read`. HPA-955 earlier moved to schema 12 for the yen values
  (every amount times 100).
  HPA-1275 earlier moved to schema 11 for the farmhouse's `furniture` layout
  (`{item, cell, flipped}` per piece, validated against
  `HouseContract.layout_is_valid()`). HPA-1274 earlier moved to schema 10
  for `warehouse_level` and the shipping
  tallies keyed by every sellable item. HPA-1273 earlier moved to schema 9
  for the hills `spots` list. HPA-1272 earlier
  moved to schema 8 for the twelve crops (six-crop saves fail
  validation). HPA-1271 earlier moved to schema 7 for `month_shipped` and the month-local
  `weather_history` (dropping `finale_triggered`).
  HPA-1270 earlier moved to schema 6 for `bag` and `warehouse` (replacing `seeds`
  and `harvested`), so a schema 5 save leaves Continue disabled. HPA-1337
  earlier moved to schema 5 for `owned_tools` and `parcel` (replacing the
  `watering_can_upgraded` bit).
  HPA-863 earlier moved the authored farm cells: a pre-v2 save with
  the retired `24x20` cell order decodes and then fails
  `SessionStateValidator` against `WorldContract.farm_cells()`, so Continue
  stays disabled and the file is left untouched (never migrated).
- scripts/persistence/save_repository.gd writes user://phoenix-save.json with FileAccess.
- `scripts/ui/ui_settings.gd` owns the separate preference file and its
  Music/Sound `0..10`, Window `1080p/FULL`, Tutorial Cards `ON/OFF`,
  and Language `en/zh_TW/ja` settings (first run follows the OS locale),
  plus the Bag app's sort order (HPA-1270, saved by name, shared by both
  tabs); UI preferences never enter farm state.
- Localisation (HPA-713): English source text is the key in
  `assets/i18n/strings.csv` (`keys,zh_TW,ja`, Taiwan wording for zh_TW).
  Rules tables keep English; views translate. Plain text assigned to a
  Control auto-translates; formatted text uses `tr(template) % args` with each
  argument translated, and HUD re-renders on a language change. Every new or
  changed player-facing string goes into the CSV with both translations in
  the same commit. `tests/unit/test_localisation.gd` checks that every CSV
  row has both translations and that rules-table strings are translated; it
  does not detect UI strings missing from the CSV, so add those by hand.
  `UiStyle.font()` is M PLUS 1 with Noto Sans JP/TC fallbacks; M PLUS 1 and
  Noto Sans JP exclude `zh` and Noto Sans TC excludes `ja` in their import
  settings, so zh_TW Han text renders in Noto Sans TC and Japanese keeps
  Japanese glyph forms.
- GameSession.state()/restore_state() own mutable-state export and canonical restore; SessionStateValidator.state_error() owns all persisted-state validation; snapshot() remains the view read model.
- `location` is deliberately transient: `snapshot()` carries it so views
  and `load_map()` track the live map, but `state()` never persists it, so
  every save/Continue restores to the authored farm spawn `(23.5,11.5)`
  regardless of where the session last stood (a night's sleep saved indoors
  continues in the yard).
- WorldShell remains the only live production session holder and synchronously writes once after successful overnight advancement.
- Player position/facing/camera/UI state remain transient/authored.
- HPA-599 delivered the release closeout: truthful farm preview/target tint
  and feedback table, code-built pause help with real Esc propagation, weather
  tint + ground shadows, placeholder audio with import-time music looping, the
  deterministic 5-Turnip/¥17,500 Promising GUT route, and pinned-SHA CI with
  import + unsigned macOS ZIP export; final docs live in README/CLAUDE.
- There is no screenshot-golden gate (removed 2026-11-01): UI changes are
  checked by eye in the running game; CI covers behavior only.

## Locked world contract

The logical map is `48x40` with `64x32` ground diamonds and projection origin
`(768, 0)`. Player spawn is `(23.5, 11.5)`, half extent is `0.18`, speed is
`96` projected pixels/second, and player centers stay in `[0.18, 47.82]` on x
and `[0.18, 39.82]` on y. The farm patch is `FARM_PATCH Rect2i(15, 19, 6, 5)`
(`x=15..20`, `y=19..23`, 30 cells). The ordered, last-writer
`TERRAIN_RECTS` table holds 28 terrain strokes (grass base, forest, water,
reeds, bamboo, road, paddy, yard, lot, path, gravel, field, three fallow
plots, and the pier); `WorldContract.material_at()` clamps every queried
cell to the map edge, so backdrop overdraw never invents a shore or rim.
The farm-side path runs from the house south through the yard; the gravel
east drive continues off-map.

The house footprint is `(22,7,3,3)` with derived bottom-center ground anchor
`(1248,560)`; the `448x384` farmhouse cutout (2x art, drawn at half scale)
draws its stone base/doorway 28 world px right of frame centre, so
`House/Sprite2D.offset` is `(-56,-192)` in texture pixels. Farm
interactable cells are the farmhouse door `(23,10)` (HPA-1275; it was the
bed before the bed moved indoors) with contact slice
`(23,9.75,1,0.25)`, the shipping bin `(22,19)` with the full-cell footprint
`(22,19,1,1)`, the workbench `(27,10)` with footprint `(27,10,1,1)`
(HPA-1274), the boundary stone `(21,16)` with footprint `(21,16,1,1)`
(HPA-958, an E target only while S3 waits), and the truck `(33,12)` with footprint `(33,12,1,1)` and
arrival `(32,13)`; the world-shell smoke pins cells, footprints, anchors,
collisions, sprite frames, and detour coverage. Blocking props are
`WorldContract.blocking_props()`, the 12 fence runs / 85 blocking fence
sprites, and the perimeter bands; the terrain grid contributes the
`bamboo`/`forest`/`paddy`/`reeds`/`water` blockers. The three pier planks
are a below-actor `PierDeck` at `z_index = 5`, not `Entities` children.
The two approved 3x3 `bamboo` terrain groves are dressed by 18
`BambooGroveA1..9`/`BambooGroveB1..9` clump roots (one per blocked grove cell)
using `world-v2/cutouts/bamboo.png`; they are visual-only (no collision polygon)
and the terrain grid remains the sole blocker.
The retired `TREE_*`, `BUILDING_*`, `PATH_ROW`, `path_cells()`, seed-box,
farm-market, `BACKDROP_*`, and `GameMap._fill_backdrop()` representations
must not return.

The town is `TownContract`: `64x52` logical cells on the same projection,
camera bounds `Rect2(-896,-96,3712,1952)` (derived through
`WorldMath.map_camera_bounds()`), and table-derived collisions matching the
farm model. Its interactable cells are the Seed Shop door `(22,9)` (contact
slice `(22,9.15,1,0.25)` of the `Rect2i(21,6,3,3)` building's `3.65x3.4`
collision), the Harvest Market door `(25,18)` (slice `(25.1,16,0.25,4.14)`, the whole +x
front of the `Rect2i(22,16,3,4)` hall's `3.35x4.14` collision), the truck `(23,12)` with
arrival `(23,11)` on the county road, and the villager cells
`(25,10)`/`(28,19)`/`(28,9)` for Sato-san, Gen-san, and Hana. Blocking
terrain is `paddy`, `rail` and `water`; 270 props, the truck and the three
`0.6x0.6` villager footprints block movement unless a prop row says it does
not. The ground is stamped on the shared `terrain_tileset.tres` and the
railway track and crosswalks are `Decals`. `tests/unit/test_town_contract.gd`
pins the key cells, that no authored blocking footprint overlaps another or
covers a door, the arrival or a villager (the seed shop's collision apron does
overlap Shoptray and reach into its door cell, by design), that each apron
matches its art's measured overhang, that every E region and every walkable
cell between the rail bed and the river is reachable from the arrival, and
that every daily stop is at most 3.5 s of walking from it.

Farm camera bounds are `Rect2(-512,-96,2816,1504)` with `96` pixels of top
padding. The hills are `HillsContract`: `34x28` cells on the same
projection, with camera bounds from `WorldMath.map_camera_bounds()`; both
its `Ground` and `Backdrop` are stamped by `tools/stamp_farm_ground.gd` from
`HillsContract.material_at()`, which keeps the county road running on past
the side edges and shows grass beyond the top and bottom.
The project renders at a single 1080p: a `1920x1080` base viewport with
`canvas_items`/`keep` stretching, fractional scale, 2D transform pixel snap,
nearest filtering, and a minimum `960x540` window (`UiSettings`). The world
Camera2D zooms by `WorldContract.CAMERA_ZOOM` (`3`), so the camera still frames
a `640x360` world view (`WorldContract.VIEW_SIZE`) and one ground/character art pixel is `3x3` screen
pixels. Props and crops are drawn at twice that density (see the art contract
below). Every UI surface is native on the
1920x1080 canvas — the HPA-681 gameplay HUD plus the HPA-682 title,
introduction, and modal panels all draw at scale 1; the HPA-680 3x stopgap
and its `fit_legacy_*` helpers are gone.

## Current boundary

HPA-590 authored the rendered shell: authored ground, movement, facing,
target highlight, camera follow, collision, perimeter clamping, reachability,
and front/behind depth ordering. HPA-589 is done: farming, the crop economy,
the daily clock/stamina rhythm, weather, shipping, and the morning-summary
gate all exist as Godot gameplay, with `GameRules`/`GameSession` as the
authority and house door `(23,10)` / shipping `(22,19)` / truck `(33,12)`
cells wired into the shell. HPA-1271 made the year endless: the Harvest Market opens on
the last day of every month and nothing ends. HPA-594 provides the social rules domain —
identities, relationship policy, dialogue and finale lines in
`VillagerRules` plus mutable relationship state in `GameSession` — and
HPA-686 made it reachable: the three residents stand at their authored town
cells, E opens the dialogue panel for the daily talk plus one crop gift,
the Seed Shop and Harvest Market live on the town map, and the trucks drive
between the maps for `GameRules.TRAVEL_MINUTES` each way. Map ownership is
enforced at the session: farm commands refuse in town and town
commerce/social/market commands refuse on the farm. HPA-1275 added the
farmhouse as a fourth location behind the farm door: the bed lives there,
sleeping works only there, and F opens decorate mode to place, flip and
pick up the furniture that decorates it. HPA-1364 grew the town into a
64x52 small Japanese town (station plaza, shotengai, market square, park,
school, shrine and paddies) with the same six E targets. HPA-860 moved rain
streaks into the shell-owned `RainLayer`, so rainy weather renders over the
town too; the river ripples stay farm-only in `HomesteadAmbience`, and town
weather still reads through the HUD rainy tint plus the existing rain/river
audio and music — the town's river is water ground with no ripples, an
accepted limitation, not parity with the farm's.
HPA-743 made E contact-first (footprint-derived interact regions with a
14 px reach, refusal instead of raw fallback when an in-reach region is
unfaced), fades occluding props per sprite while the player walks behind
them, and authors both maps' camera backdrops at build time so the farm and
town camera edges show continuous ground instead of grey void.
HPA-597 is done: the blocking introduction with contextual dismissible help
and the harvest market shipped; HPA-1271 turned its one-off result into the
monthly report.
HPA-263 makes the day clock a real constraint: it ticks passively during
unblocked focused play, pauses on modals and focus-out, and clamps at the
22:00 farming cutoff. HPA-775 set the rate to 0.15 s/min as a modeled
estimate from the 15 Nov UAT: ~48.5 active UAT farming seconds plus a
town round trip give a stated 75-second active-play assumption over a
~240-action, 60-travel-minute day, landing at a modeled 19:20 inside the
18:00–22:00 window. HPA-1276's ~0.333 s action poses keep the clock
running and stay inside that model: stamina caps the poses at
`MAX_STAMINA`/minimum-cost (~20), adding at most ~45 modeled minutes, so
the reference bedtime stays ≤ 20:05 — pinned by the extended
`test_passive_clock_rate_models_the_uat_reference_day`.
`tests/native_tour/hpa_775_day_tour.gd` records a scripted day's real
timing and focus flags as diagnostics only —
automation cannot prove subjective human pacing, so the constant is not
iterated to match any bot's wall-clock speed. An earlier agent-operated
native playtest (see below) observed ticking, modal freeze, the cutoff,
and late interactions end to end on the pre-seeding build.
- Native evidence:
  `docs/superpowers/validation/2026-10-22-phoenix-passive-day-clock-native-playtest.md`
  is agent-operated, not human, evidence, recorded at `2119495` before the
  `has_focus()` flag seeding landed (`221e653`). Its locked-session console
  could not produce a real OS focus transition (`Window.has_focus()` never
  true), so under the current code that session could not tick at all: the
  run exercised the pre-seeding always-true flag. The focus-seeded path
  is now covered by the deterministic GUT notification dispatch
  (`test_gameplay_shell.gd`) and by a focused native startup whose
  ticking was observed across `hpa_775_day_tour.gd` milestones
  (`window_focus`/`clock_focused`) — but a real OS defocus/refocus
  transition has still never been observed. The modeled 0.15 s/min rate
  stays an estimate: a human-run defocus check on an unlocked desktop
  and human subjective pace evidence remain open.
- HPA-598 owns serialization; HPA-594 defines no save schema.
- HPA-599 owns balance/polish/export.
- HPA-685 extracted the authored farm into `scenes/world/farm_map.tscn`
  (`FarmMap`) so `WorldShell.load_map()` can swap maps without re-instancing
  the session, Player/Camera2D, or HUD. HPA-686 owns the delivered
  town/travel/location system: `TownContract`, the authored `TownMap`, the
  30-minute truck drive, town commerce/social/market cells, and transient
  `location` semantics. HPA-1364 replaced its 16x12 proof with the 64x52
  table-driven town (props, decals and ground from `TownContract`, the shared
  `TerrainTable`, one stamper and tileset for all three maps) and changed
  nothing else: the six E targets, the economy, dialogue, villager behaviour
  and the save schema are untouched.
- HPA-957 delivered chapter 1's first two beats on a small story core:
  `StoryRules`, the shared `LinePlayer`, the story scene, the Messages app,
  the unread badges and the arrival banner. HPA-958 delivered S3, S3.5, S4
  and S5 and their triggers, and HPA-959 the ping, the wind and the mystery loop.
- HPA-682 rebuilt every non-HUD surface natively — title, result, intro,
  Pause, Settings, Bag, Almanac, Calendar, Sleep, morning summary, Shop,
  Shipping, and Dialogue — with the seven phone apps on the shared
  `PhoneFrame`; HPA-684 owns diary/result copy and HPA-687 new art.
- The starting-farm expansion replaced the HPA-590 `12x12` proof ground with
  a `24x20` homestead; HPA-863 replaced that with the current `48x40`
  world-v2 map — the approved `6x5` field, farmhouse/kura/tool-shed yard,
  river/forest/paddy/PierDeck, and gravel/road east drive — rendered from the
  promoted `assets/sprites/world-v2/` art. The v2 contract above and
  `docs/superpowers/specs/2026-11-21-phoenix-farm-v2-world-art-design.md`
  are the reference; HPA-863 validation lives in
  `docs/superpowers/validation/2026-11-23-hpa-863-native-tour.md`; its
  generated capture folder is archived at the record's pinned pre-cleanup
  revision. Old `24x20` saves are rejected by farm-cell validation,
  with no migration.

## DVC assets

Binary assets under `assets/` (PNG/WebP/WAV/TTF, 356 files at migration)
live in DVC, not Git: each file has an explicit per-file `.dvc` pointer next
to its tracked `.import` sidecar, and the bytes sit in the `gdrive_storage`
remote (`.dvc/config`). A fresh checkout has pointer stubs until assets are
restored. Text, `.import`/`.uid` sidecars, prompts, JSON and licenses stay
tracked in Git. Generated validation captures under
`docs/superpowers/validation/` stay out of Git; written validation records,
source mockups under `docs/superpowers/validation/source/`, and curated
reference evidence under `tests/visual/` stay in Git.

Install the pinned tooling once per machine (never `pip`; uv only):

```bash
uv venv --python 3.12 "$HOME/.cache/phoenix/dvc-venv"
uv pip install --python "$HOME/.cache/phoenix/dvc-venv/bin/python" -r requirements-dvc.txt
export PATH="$HOME/.cache/phoenix/dvc-venv/bin:$PATH"   # optional, for interactive dvc
```

Recreate/reinstall the venv when the pins in `requirements-dvc.txt` change.
The venv and the shared cache below live outside every Git worktree; never
commit them, and never copy auth files (`.dvc/config.local`, OAuth caches)
into Git.

In the primary checkout **and every new clean worktree**, from the repo
root:

```bash
dvc cache dir --local "$HOME/.cache/phoenix/dvc-cache"
dvc checkout
```

Worktrees share the venv and this one cache, but never a writable asset
workspace: DVC's default reflink/copy cache type keeps each worktree's
files isolated (no hardlinks/symlinks). The first checkout seeds the cache
with an authorized `dvc pull -j 4` (developer OAuth is configured locally
with `dvc remote modify --local ...`, never committed). On a cache miss in
a later worktree, restore from cache needs no credentials; if objects are
missing, configure local OAuth in that worktree — or fetch the revision
from an authorized checkout — and pull only after `dvc status` shows no
pending edits that a pull/checkout would lose. Git status cannot see asset
edits, so check `dvc status` before any restore. In active development:
intentional edits can be previewed with a direct Godot launch; otherwise
`dvc add <file>`, commit the pointer sidecars, and `dvc push` the bytes
**before** pushing the Git pointers.

`just run` preflights with a read-only `dvc status -q` (PATH `dvc` first,
else the venv fallback above): `dvc not installed; see CLAUDE.md` when
neither executable exists, and `DVC assets missing or out of sync; see
CLAUDE.md (direct Godot launch for intentional edits)` when status is
nonzero — that includes intentional pending edits, which are reported,
never overwritten, pulled over, or auto-added.

**No developer/shared-cache GC.** `dvc gc` against the shared cache can
destroy unpushed objects another worktree created, so local GC is
prohibited; only CI garbage-collects its disposable runner-local cache.
Remote GC is likewise prohibited: every retained revision stays
restorable.

Troubleshooting: a missing cache directory or checkout failure names the
cache and asks you to fetch the committed revision into it (see above);
`tools/verify-clean.sh` never pulls from Drive or forces a checkout over
your worktree. In CI, a fork PR with a cold cache fails at restore — forks
cannot read repository secrets — and passes once the default-branch cache
is warm. Cache keys are immutable (`dvc-cache-v1-<hash>`): if an exact-hit
cache entry is corrupt and fallback only repaired a single run, delete
that one cache entry (GitHub Actions caches UI or `gh cache delete`) and
rerun so a fresh entry is saved.

## Headless workflow

Godot's `user://` data is shared across Phoenix checkouts. Tests can write
the default `phoenix-settings.cfg` and remove fixture files there.
`tools/verify-clean.sh` isolates `HOME` inside its temporary clone so the
verifier never touches real player files. When running Godot test commands
directly on macOS, set `HOME` to a separate temporary directory to protect
the real player settings and saves.

Run the one clean Godot verifier from the repository root:

```bash
./tools/verify-clean.sh
```

It clones committed `HEAD` (`--shared --no-checkout`, then a detached
checkout of the captured SHA — never the worktree, never the caller's
`.dvc/config.local`) after isolating `HOME`/XDG, runs the tracked-binary
guard over the clone's `assets/` (any tracked media binary fails closed),
points the clone's cache at the caller's absolute parent cache resolved
from the source repo, and restores assets with a local `dvc checkout`
verified by a clean `dvc status --json` plus `tools/check_dvc_hashes.py`
(every materialized file hashed against its pointer's `md5`, since DVC
trusts a corrupt object at its MD5 cache path and can report a clean
status over wrong bytes) — no Drive pull, no GC. With that
same isolated `HOME`, it runs exactly:

```bash
git fetch --depth 1 .../bitwes/Gut aeb5d4f   # GUT v9.7.1 by pinned commit into the temp clone; GUT lives in no git tree
godot --headless --path . --editor --quit
godot --headless --path . -s addons/gut/gut_cmdln.gd \
  -gdir=res://tests/unit,res://tests/integration -gexit
godot --headless --path . --script res://tests/headless/project_smoke.gd
godot --headless --path . --script res://tests/headless/world_math_smoke.gd
godot --headless --path . --script res://tests/headless/terrain_stamp_smoke.gd
godot --headless --path . --script res://tests/headless/world_shell_smoke.gd
python3 tools/check_audio_sources.py
```

Run the verifier on committed `HEAD` before pushing to catch binary
re-entry under `assets/`; staged-only binaries are intentionally invisible
to it because it tests the committed tree only. GUT 9.7.1 is not committed:
`tools/verify-clean.sh` fetches the pinned upstream commit (v9.7.1) with git into
its temp clone before running the suite, so clean verifications need network
access.
Only the `.godot/` import cache is ignored; the source-adjacent `.import`
and `.uid` sidecars are committed so asset import settings and resource
UIDs survive clean clones and CI. Git history and historical
`docs/superpowers/` documents are the behavior reference; no dormant second
runtime or TypeScript rules tree is maintained.

## Release gates

A release candidate passes four automated gates: the GUT/headless verifier
above, the GdUnit4 lane, the godot-e2e lane, and the import + unsigned macOS
export. CI wraps the two GdUnit4 lanes in `xvfb-run`; locally on macOS run
them without the wrapper after `./tools/bootstrap-gdunit.sh`:

```bash
./tools/verify-clean.sh
GODOT_BIN=$(command -v godot) ./addons/gdUnit4/runtest.sh -a tests/gdunit -c
GODOT_BIN=$(command -v godot) ./addons/gdUnit4/runtest.sh -a tests/e2e -c
godot --headless --path . --import
mkdir -p build/pack-gate/home
godot --headless --path . --export-release "macOS" build/Phoenix.zip
unzip -l build/Phoenix.zip | grep -F "Phoenix.app/Contents/MacOS/Phoenix"
unzip -p build/Phoenix.zip Phoenix.app/Contents/Resources/Phoenix.pck > build/pack-gate/Phoenix.pck
cd build/pack-gate
HOME="$PWD/home" godot --headless --main-pack Phoenix.pck \
  --script res://tools/export_pack_smoke.gd
```

The deterministic Promising route is pinned by
`test_representative_reinvestment_route_reaches_promising()`:
five Turnips (3 starter + 2 reinvested through real town shop trips from
the first ¥10,500 shipment) settle ¥17,500 and reach the `promising_farmer` tier
at the 31 March town market, with drive-time minutes pinned.
`test_real_command_route_reaches_heart_of_the_harvest()`
pins the Heart route: three town days of Hana talk plus a favourite Turnip
gift (18 Close Friend points) and ¥32,500 shipped through real commands, ending
at the 31 March town market; both then start 1 April, and the Promising
route goes on to ship one April Potato and sleep through 30 April into a
1 May report that counts April alone. Do not retune balance or social values without
updating both routes and their exact-value assertions in the same commit.

Sprite-isometric art contract
- Ground diamonds are 64×32.
- Entity roots are bottom-center ground contacts.
- Visible sprites offset upward from the root. The 64x96 player and
  villager frames (2x art, below) carry 8 px of transparent padding under
  the boots, so their `Sprite2D.offset` is `(0, -40)` texture pixels and the
  soles touch the root.
- World props, crops, the player and the villagers are 2x art (HPA-1362,
  HPA-1361/HPA-1384): every `cutouts/*.png` frame and `crops.png` frame
  (64x96) is exactly double its old world-pixel size,
  area-averaged from the source sheets rather than nearest-neighbour sampled.
  Each such `Sprite2D` is drawn at `WorldContract.PROP_ART_SCALE` (0.5) with
  `texture_filter = LINEAR`, so a frame still covers the same world pixels,
  bottom-centre anchors are unchanged, and the offset is in texture pixels
  (double the 1x value). A child that must stay 1x pixel art (the crop
  sparkle) counter-scales and sets `TEXTURE_FILTER_NEAREST`
  (`FarmView.keep_sparkle_pixel_art()`). The player (`player-walk-2x.png`,
  256x384, 4x4 frames of 64x96) and the three villagers (`villagers-2x.png`,
  192x96, 3 frames of 64x96) follow the same rule, so they still cover a
  32x48 world-pixel frame. Ground, soil and the trucks are still 1x and still
  nearest-filtered.
- Shadows are child sprites on the ground plane, never Y-sort roots.
- Entities remains the sole Y-sort owner for foreground/occluding world objects;
  the three pier planks are a below-actor `PierDeck` child.
- Nearest filtering is mandatory for 1x art (ground, soil, trucks, UI); world
  art scales by the integer `WorldContract.CAMERA_ZOOM` on the 1080p canvas.
  The 2x props, crops and characters above are the one exception: they use
  the linear filter at `PROP_ART_SCALE`, which is 1.5 screen pixels per texel.
- Accepted world-v2 runtime art lives under `assets/sprites/world-v2/`:
  `ground/*-phases.png`, `ground/<a>-to-<b>.png`,
  `ground/multi-junctions.png`, `cutouts/*.png`, `town/*.png` (HPA-1363, the
  town's buildings, street props and the track and crosswalk decals; the
  decals stay 1x), `crops.png`, and `soil.png`.
  `assets/sprites/world-v2/README.md` records the phase/corner/frame
  contract. The HPA-861 generation sources and prompt record remain in the
  `.gdignore`d, export-excluded `assets/sprites/hpa-861-review/` folder; the
  legacy starting-farm sheets, `town-art-source.webp`, its transparent
  intermediates and `town-art-source.md` were moved to the equally
  `.gdignore`d, export-excluded `assets/sprites/provenance/`. No runtime file
  may reference either folder.
- `player-walk-2x.png` is the active player sprite (a 4x4 walk-cycle sheet);
  `player-actions-2x.png`/`tool-overlays-2x.png` are the HPA-1276 pose and
  tool sheets (256x384 blocks of the same 64x96 frames, region-selected per
  the PlayerController bullet);
  `proof-shadow.png` remains the shared ground-shadow texture;
  `villagers-2x.png` renders the three town residents; `kei-truck.png` renders both trucks.
  Only provably unreferenced proof/starting-farm resources were deleted.

Audio generation convention
- New Phoenix audio assets are generated through the ElevenLabs MCP
  sound-effects tools (`eleven_text_to_sound_v2`, or v3 where a v2 round
  failed), not hand-written synthesis
  scripts. Background music is the exception: the `music-*.wav` loops
  come from Eleven Music (`POST /v1/music`, `music_v2_5`), which has no loop
  option, so each take is cut on a whole bar at 30 s with the next bar
  crossfaded into the opening (recipe in `assets/audio/README.md`).
  `GameHud.music_for()` picks farm day/night (18:00), town, hills or farmhouse
  from the snapshot (the last three keep one loop at every hour), or the
  mystery loop under a `MYSTERY` story scene, or none under a `WIND` one; `AppRoot`
  plays the title loop on the title screen;
  `GameHud` plays `music-prologue.wav` under the opening prologue.
  The committed WAV is the artifact of record; record the prompt,
  model id, plan tier/license terms, and any loop post-processing in
  `assets/audio/README.md`. Byte-identical regeneration gates do not apply to
  MCP-generated audio.
