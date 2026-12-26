# Phoenix

Phoenix is a Godot-only isometric farming game. HPA-590 provides the
authored world, movement, collision, targeting, camera, and depth-ordering
foundation; HPA-589 ports the gameplay authority — the complete farming and
economy loop — on top of it; HPA-686 adds the authored town map and the
truck that carries the run between the maps; HPA-1273 adds the hills, where
wood, stone, iron ore, bamboo, reed and clay are gathered; HPA-1275 adds the
farmhouse interior, where the bed now is and where furniture is placed.

## Prerequisite

- Godot 4.7.2, standard non-.NET edition
- uv, to install the pinned per-machine DVC venv (see below)

## Open and run

Binary assets under `assets/` live in DVC, not Git, so a fresh checkout
first needs its assets restored. Install the pinned tooling once per
machine, then point this checkout at the shared cache and check assets
out — in the primary checkout and in every new clean worktree:

```bash
uv venv --python 3.12 "$HOME/.cache/phoenix/dvc-venv"
uv pip install --python "$HOME/.cache/phoenix/dvc-venv/bin/python" -r requirements-dvc.txt
export PATH="$HOME/.cache/phoenix/dvc-venv/bin:$PATH"   # optional, for interactive dvc
dvc cache dir --local "$HOME/.cache/phoenix/dvc-cache"
dvc checkout   # first machine: configure local OAuth and use `dvc pull -j 4` instead; see CLAUDE.md
```

The venv and shared cache live outside Git; developer OAuth stays in the
gitignored `.dvc/config.local`. See `CLAUDE.md` ("DVC assets") for cache
misses, edits/`dvc add`/`dvc push`, the no-local-GC rule, and
troubleshooting. `just run` fails fast when assets are missing or out of
sync; a direct Godot launch still previews intentional uncommitted edits.

Open this repository as a project in Godot 4.7.2. The main scene is
`scenes/app/app.tscn`; press **Play** to run it. From a terminal, the same
project can be opened or run with:

```bash
godot --editor --path .
godot --path .
```

## Player contract

Phoenix opens on a title screen. New Game starts a fresh run without deleting
the current slot. Continue is enabled only for a schema-15 save accepted by
current GameSession rules at user://phoenix-save.json. Successful sleep
advances gameplay first, then synchronously writes the completed next-morning
state and pending morning summary. Continue restores gameplay at the authored
farm spawn `(23.5,11.5)`. Invalid/incompatible loads and save failures never
block New Game or roll back an already completed day.

Farm saves use schema 15 (PHX-83: the eight `seed_slots` and `picked_slot`,
replacing `selected_seed`; HPA-958: the withered field's husks, the count the
last season change cleared and last month's weather; HPA-957: the story beats
played and the chats read; HPA-955: yen values; HPA-1275: the farmhouse's furniture layout;
HPA-1274: the warehouse size and shipped counts
for crafted goods; HPA-1273: the hills gathering spots; HPA-1272:
twelve seasonal crops; HPA-1271: the
running day counter of the endless year, month-local weather history, and
the month's shipped counts) and have no migration path; older schema
versions are rejected.
Saves that still carry the retired `24x20` farm-cell order fail the current
`WorldContract.farm_cells()` validation, and Continue stays disabled. UI
preferences are stored separately in user://phoenix-settings.cfg.

A fresh run opens on a skippable six-scene prologue in Kenji's voice: he won
the lottery, left his software job in Tokyo, and bought a neglected field on
1 March, thirty days before the first monthly Harvest Market. Enter or Space
advances one line (a click does too), Esc or Skip acknowledges from any page,
and the last page's Begin Day 1 starts Monday 1 March, Year 1 at 06:00 with
¥15,000 and three Turnip seeds, followed by dismissible, contextual help for
the current step. The first fortnight's overnight advances (2–14 March) put
that day's authored diary line in the blocking morning summary; later
mornings have no diary. The game never ends: the year runs on, and 28
February rolls into 1 March of the next year.

Chapter 1 starts after the prologue (HPA-957). On Day 1, going into the house
from 18:00 (or going to bed, if he never did) brings the first chat from
Kenta, a former colleague. The first Turnip harvest plays a short scene at the
field, and Kenta answers that evening from 21:00, again at the door or at
bedtime. A new chat raises an unread badge and, if it arrives while you play,
a short banner. From 1 April, E at the brush between the yard gate and the
field turns up a cracked boundary stone (HPA-958). Talking to Gen-san (after
the stone), Hana (in spring, after the first harvest) or Sato-san (15–31 May,
after the stone) can then play a short scene in place of the daily line, and
on 1 June the field has withered overnight.

## Controls

| Input | Action |
| --- | --- |
| WASD | Move; facing selects the adjacent target cell |
| `1`–`8` | Pick a seed slot on the HUD quick-bar; with the Bag tab open, assign, swap, replace, or take out the selected seed |
| Space | Automatically till, plant, water, or harvest the faced farm cell; in the hills, chop, mine, cut or dig the faced spot |
| E | Interact from near contact with the faced door, bed, shipping, truck, shop, market, villager, or (from April) the brush by the field |
| Esc | Close the open modal; skip a story scene |
| Enter / Space / click | Advance the prologue or a story scene by one line |
| Tab | Dismiss the visible contextual tip |
| `I` / `B` / `C` / `K` / `J` | Open or close Bag / Almanac / Calendar / Kumo Mart / Messages when the world is available |
| `M` | Select the maximum quantity in Seed Shop, Shipping, a Kumo Mart seed, or the Bag send sheet |
| `O` | Open Settings from Pause |
| `?` / `/` | Toggle Controls on the phone home (Esc backs out of Controls first) |
| `F` | Switch decorate mode on or off, inside the farmhouse only |

The HUD shortcut icons can be clicked.

Every `2` press advances the selected seed, including the first press.
In the Bag app, Q and E switch between the Bag (40 stacks) and the
Warehouse (100 stacks), R changes the sort (Type, Count, Value, Name, kept
between sessions), and Enter opens the send sheet: A/D set the amount, M
takes all, Enter moves it. Items go to the warehouse from anywhere and come
back only at home on the farm.
Bag, Almanac, Calendar, Kumo Mart, and Messages each gate movement and close
with the same key; pressed while Pause is up, the same keys open that app in
the modal slot. In Messages, W and S scroll the chat; opening it reads every
chat. On the phone home, Controls sits beside Resume.
Tab dismisses the visible contextual tip, including while Pause, Settings,
Bag, Almanac, Calendar, Kumo Mart, or Messages is open; the prologue, a story
scene, travel, dialogue, shop, shipping, sleep, market confirmation, and the
morning summary mask the tip and keep Tab for their own focus.
In decorate mode the farmer stops, the clock pauses and a cursor moves over
the farmhouse floor: WASD step it one cell, Q and E pick a piece from the
furniture in the Bag, R flips it, Enter (never Space) places it, X picks up
the piece under the cursor, and F or Esc leaves. Green means the piece fits;
red means it overlaps, leaves the floor, or covers the futon, a door cell or
the farmer's feet.
Settings edits Music and Sound from `0..10`, Window at `1080p` or `FULL`,
Tutorial Cards `ON` or `OFF`, and Language (English, 繁體中文,
日本語); `O` is handled only by Pause.

## Languages

Phoenix ships in English, Traditional Chinese (Taiwan wording, `zh_TW`), and
Japanese (`ja`). English source text is the translation key: every
player-facing string lives once in `assets/i18n/strings.csv`
(`keys,zh_TW,ja`), which Godot imports into the gitignored `*.translation`
files registered in `project.godot`. Text set on a Control is auto-translated;
formatted text calls `tr("... %d ...") % args` and translates its arguments.
Any new or changed player-facing string must land in the CSV with both
translations in the same commit; `tests/unit/test_localisation.gd` fails on a
missing translation, a placeholder mismatch, or an untranslated rules string.

The target diamond is hidden when the faced cell is outside the map.
Standing in near contact with the farm house door cell `(23,10)`, shipping cell
`(22,19)`, or truck cell `(33,12)`, the town shop door cell `(22,9)`, market
door cell `(25,18)`, truck cell `(23,12)`, or a villager, or the hills truck cell
`(16,21)`, and facing it shows a contextual interaction hint (for example
`[E] Seed Shop` or `[E] Kei truck`). When an interactable is within reach but not faced,
E refuses with "Nothing to interact with." instead of falling back to a
distant cell; the exact faced cell still answers only when nothing is
nearby.

- Green farm target = its next action can run.
- Red farm target = its next action is blocked; the hint explains why.
- Gold target = neutral/non-farm interaction targeting.
- Esc opens the phone home when no blocking/closable UI owns the event.
- Phoenix includes lightweight placeholder music/SFX.

- Sato-san, Gen-san, and Hana stand at their authored town cells. Facing a
  resident and pressing E opens the dialogue panel for the daily talk and a
  crop gift; E on an ordinary non-interactable cell answers
  "Nothing to interact with."
- The first daily talk is worth 1 point, one gift per day adds 3 (5 for a
  favourite), and levels run Stranger, Friend at 12 points, Close Friend at
  18. In the last three days of each month the dialogue picks up market
  lines; the levels drive the month report's resident cards and its Heart of
  the Harvest title.

## Gameplay loop

`GameSession` is the single gameplay authority; every farming/economy command
returns a `GameRules.CommandCode` and the HUD renders the refreshed snapshot.
The social commands `talk_to` and `gift_crop` instead return a narrow result
dictionary (lines, points gained, gift reaction) that the dialogue panel
renders when a town resident is the E target.

1. **Farm.** Face a cell in the `6x5` farm patch (`x=15..20`, `y=19..23`)
   and press Space to do its next action: till bare soil, plant the selected
   seed, water growing crops, or harvest mature crops. Each success plays a
   brief farmer pose (~0.3 s) that freezes movement and new work until it
   ends; hold Space to sweep across cells at that pose-paced cadence —
   release before working the next stage, and a press released mid-pose
   queues nothing.
2. **Budget the day.** Each action costs clock minutes and stamina; the day
   runs 06:00 to 22:00 and stamina caps at 20. The clock also advances
   passively while the world accepts input — 0.15 real seconds per game
   minute — so a focused day has a real-time budget, not only a stamina
   one. Watering costs 2 stamina, or 1 with the Efficient Can. Rain
   waters every crop for
   free, so the watering can is unneeded on rainy days.
3. **Drive to town.** Face the farm truck cell `(33,12)` and press E: a card
   lists the other two places (town and the hills); W/S pick one, Enter
   drives and Esc stays. Every drive takes thirty minutes. Town is the
   authored `64x52` map with its truck on the county road at `(23,12)`; the
   hills are a `34x28` map with their truck at `(16,21)`. Any truck drives to
   either of the other two places. The Seed Shop (door cell `(22,9)`, a few
   steps from the town truck) sells the season's two town
   seeds (Turnip and Potato in spring, Tomato and Corn in summer, Sweet
   potato and Pumpkin in autumn, Daikon and Napa cabbage in winter) plus the
   ¥20,000 Efficient Can upgrade on the last row, which makes every watering
   cost 1 stamina for the rest of the run.
   Each item is sold by exactly one store (`CatalogRules`).
   Sato-san, Gen-san, and Hana stand at their own cells for the daily talk
   and one crop gift each, and the Harvest Market (door cell `(25,18)`)
   opens on the last day of every month.
4. **Order online.** Press `K` (or the fourth phone tile) anywhere, any hour,
   to open Kumo Mart. It sells what town never stocks: the season's specialty
   seeds (Komatsuna, 2 nights, ¥1,500, sells ¥2,600, in spring, autumn and
   winter; Strawberry, 6 nights, ¥6,000, sells ¥11,000, in spring; Eggplant,
   4 nights, ¥4,500, sells ¥8,000, and Melon, 9 nights, ¥11,000, sells
   ¥20,000, in summer). A seed that
   could not ripen before its season ends shows "Too late to harvest" but
   still orders. It also sells the ¥18,000 Light Hoe (till for 2 stamina
   instead of 3) and the ¥12,000 Harvest Basket (harvest in 10 minutes instead
   of 20). WASD picks a tile, Enter opens the order sheet, A/D or M set a
   seed quantity, Enter orders, Esc backs out. Orders cost no clock time and are paid at
   once; the first item in a day's parcel adds a ¥1,000 delivery fee, which
   counts toward what you can afford. Tools are one each. The parcel arrives
   at 06:00 in the same sleep that pays shipping, and the morning summary
   shows a Kumo Mart card only on mornings a parcel came. The store never
   closes, market day included. Like town
   shopping, an order is kept by that night's save: quit before bed and the
   day's orders are undone along with their payment.
5. **Gather in the hills.** Face a cedar, boulder, ore vein, bamboo clump,
   reed bed or clay bank and press Space; holding Space keeps working it,
   each hit waiting out the same pose lock and dwell as on the farm.
   Every hit takes 20 minutes and stamina like farming (2 for wood, stone
   and ore, 1 for bamboo, reeds and clay). Cedars, boulders and ore veins take
   three hits for one piece each; bamboo, reeds and clay give two pieces in
   one hit. A used-up spot shows its cut or dug look and grows back after a
   few nights (cedar 5, boulder 4, ore vein 6, bamboo and reed 2, clay 3).
   The materials go into the Bag (a full Bag refuses the hit) and cannot be
   shipped.
6. **Craft.** Press E at the workbench in the farmyard. W/S pick a recipe,
   A/D and M set how many, and Enter crafts. It uses materials from the Bag
   and the warehouse together and takes game time but no stamina. Bamboo
   baskets, charcoal and clay pots sell at the bin; the Sharp axe and Sturdy
   pickaxe cut chopping and mining to 1 stamina; Warehouse shelves grow the
   warehouse from 100 to 150, 200 and then 300 stacks. Eight furniture
   recipes (tatami mat, low table, floor cushion, bamboo shelf, paper lantern,
   folding screen, stone lantern, clay brazier) make pieces for the farmhouse
   that cannot be sold; the card lists 14 rows and scrolls.
7. **Ship.** Face the farm shipping cell and press E to open the bin: deposit
   harvested crops and crafted goods into the pending shipment.
8. **Sleep.** Face the farm house door and press E to go inside (no game
   time passes), then face the futon and press E to open a sleep confirmation;
   E at the house's own door comes out again. Sleeping pays out the pending shipment and grows watered crops. An
   immature crop withers after two consecutive nights without watering or
   rain; mature crops stay harvestable. Sleep restores stamina, rolls
   tomorrow's weather, and advances the day — then a morning summary with
   the new day's diary must be acknowledged before play resumes.

Anything that blocks world input pauses the passive clock: opening a panel
or dialogue, the sleep confirmation, Pause, the introduction, a story scene,
or the morning summary all stop it, and so does switching away from the game
window. Resuming never banks the paused time — the clock picks up from
where it stopped, with no catch-up. At 22:00 farming actions are refused
as too late, but the day is not over: moving, driving the truck, shopping,
shipping crops, and sleeping all remain possible. The 0.15 s/min
rate is a UAT-derived modeled estimate, not measured human pacing: the
15 Nov UAT session's ~97 passive minutes beside 210 Day-1 action minutes
imply ~48.5 real seconds of active farming at the old 0.5 s/min, and a
stated 75-second active-play day (farming plus the town round trip) over
~240 action and 60 travel minutes lands at a modeled 19:20 bedtime inside
the 18:00–22:00 target window. A scripted native tour
(`tests/native_tour/hpa_775_day_tour.gd`) records one played day's real
timing, game clocks, and window/clock focus flags as diagnostics only —
automated play cannot prove a person's subjective pacing, so the constant
is not iterated against any bot's wall-clock speed. An earlier
agent-operated native playtest
(`docs/superpowers/validation/2026-10-22-phoenix-passive-day-clock-native-playtest.md`)
observed the designed clock behavior end to end on a build that predates
the `Window.has_focus()` seeding, so its locked session exercised the
pre-seeding flag only — human subjective pacing and an unlocked-desktop
window-focus check remain open.

The year is 365 real days in 12 months, with no leap day (`CalendarRules`):
Spring is March–May, Summer June–August, Autumn September–November and
Winter December–February. Each crop grows only in its seasons: planting one
out of season is refused ("Turnip grows in spring."), and on a season's
first morning every crop that does not grow in the new season withers; the
morning summary's Season card names the season, the crops now in season and
how many withered. What withered stands as grey husks for that one day. The
first and last days of every season are always sunny. Rain is likeliest in
summer and rarest in winter, and a
light tint marks the season over the world. The Almanac shows each crop's
seasons and store. The HUD clock shows the date ("Mon 1 Mar") and
season, and the wallet strip's market segment counts the days to the
month's last day, when the Harvest Market opens; its Bin segment shows
tomorrow's payout while the shipping bin is loaded. On that day, pressing E at the town Harvest Market
ends the day there, and sleeping through it at home does the same. Either way
the bin pays out, the next morning (the 1st of the next month) is saved, and
an in-game month report opens before the morning summary: crops and crafted
goods shipped that month, the month's earnings, the balance, the three residents, and one of
three titles — New Beginning, Promising Farmer, or Heart of the Harvest —
from that month's shipped value and friendships (¥15,000 reaches Promising
Farmer; ¥30,000 plus at least one Close Friend reaches Heart of the Harvest).
Only items deposited in the shipping bin count — items carried in the bag do
not. The Calendar app (C) shows one month page at a time, and Q/E turn the
page through the year; once a month has closed, the page before the current
one is that month, with its weather. The exhaustive crop
economy, action-budget, and command-code tables are frozen in
`tests/unit/test_game_rules.gd`, `tests/unit/test_game_session.gd`, and
`tests/integration/test_gameplay_shell.gd`; those tests are the reference,
not this README.

## Presentation contract

The game renders at a single 1080p: a `1920x1080` base viewport with
`canvas_items` stretching, `keep` aspect, fractional scale, a minimum `960x540`
desktop window, and nearest texture filtering, so text draws at full
resolution. The world camera zooms by `WorldContract.CAMERA_ZOOM` (`3`): it
still frames a `640x360` world view and each ground art pixel is `3x3` screen
pixels. Prop, crop and character art is authored at twice that density and
drawn at `WorldContract.PROP_ART_SCALE` (`0.5`) with linear filtering, so it
shows twice the detail in the same footprint.
The windowed size is `1920x1080`, shrunk only when the screen cannot hold it.
Every UI surface draws natively on the 1920x1080 canvas — the gameplay HUD,
the title screen, the introduction, and every modal panel; no
surface is scaled up from a legacy canvas. The nine phone-app modals
(Pause, Settings, Bag, Almanac, Calendar, Kumo Mart, Messages, Sleep, and the
morning summary) build their content inside the shared code-built
`PhoneFrame` chrome —
bezel, status-bar time, home indicator, app-header band, footer row, and one
content mount. Panels that show a header call `set_app_header()` and add
accessories through `app_header_accessory()`, add footer controls through
`footer_mount()`, and build body rows inside the content mount.

## World contract

| Contract | Value |
| --- | --- |
| Farm map | `48x40` logical cells |
| Town map | `64x52` logical cells |
| Hills map | `34x28` logical cells |
| Ground diamond | `64x32` |
| Projection origin | `(768, 0)` |
| Player spawn | `(23.5, 11.5)` logical on the farm |
| Player half extent | `0.18` logical cells |
| Player speed | `96` projected pixels/second |
| Player center limits | `x in [0.18, 47.82]`, `y in [0.18, 39.82]` on the farm |
| Farm patch | `Rect2i(15, 19, 6, 5)` (`x=15..20`, `y=19..23`, 30 cells) |
| House footprint | `x=22`, `y=7`, `w=3`, `h=3` logical |
| House bottom-center anchor | `(1248, 560)` projected world |
| Farm house door | cell `(23,10)`, contact slice `(23,9.75,1,0.25)` |
| Farmhouse | `10x8` logical cells; door bay `(6,0)`/`(7,0)`, futon `Rect2i(3,0,2,1)` |
| Farm shipping bin | cell `(22,19)`, full-cell footprint `(22,19,1,1)` |
| Farm workbench | cell `(27,10)`, full-cell footprint `(27,10,1,1)` |
| Farm truck | cell `(33,12)`, arrival `(32,13)` |
| Town truck | cell `(23,12)`, arrival `(23,11)` |
| Town shop / market doors | walkable cells `(22,9)` / `(25,18)`, contact slices `(22,9.15,1,0.25)` / `(25.1,18,0.25,1)` |
| Town residents | Sato-san `(25,10)`, Gen-san `(28,19)`, Hana `(28,9)` |
| Hills truck | cell `(16,21)`, arrival `(17,22)` |
| Camera padding | `96` projected pixels above the map |
| Farm camera bounds | `Rect2(-512, -96, 2816, 1504)` |
| Town camera bounds | `Rect2(-896, -96, 3712, 1952)` |

The farm, the town and the hills author their ground at build time instead of
painting a runtime backdrop. `tools/stamp_farm_ground.gd` writes the one
ordered 36-source/1,546-tile `terrain_tileset.tres` and stamps every map's
`Ground` and camera `Backdrop` cells from its contract's last-writer terrain
table (`WorldContract`, `TownContract` and `HillsContract` `.TERRAIN_RECTS`,
read through the shared `TerrainTable` helper), failing on any cell that
resolves to no tile. The town's `64x52` `Ground` and camera `Backdrop` use the
same tileset as the farm. Phases use `posmod(x,2) + 2*posmod(y,2)`,
multi-material corners choose the indexed `multi-junctions` tile, and each
contract's `material_at()` clamps every queried cell to the map edge so
overdraw never invents a shore or grass rim.
Scenery and player roots use bottom-center ground-contact positions. Collision
polygons are projected from the logical house, blocking props, 12 fence runs,
truck, town buildings, villager, and perimeter geometry; Godot's
`CharacterBody2D` supplies the collision response. `Entities` is the single
Y-sorted container, with shared entity z-order and stable scene-tree tie
order; the three pier deck planks live in the separate below-actor `PierDeck`.
The two blocking 3x3 bamboo groves are dressed with six existing bamboo-clump
cutouts (three per grove); those roots are visual only and add no colliders.

`WorldShell.load_map()` owns the only map swap: the same `Player`,
`Camera2D`, `GameHud`, and `GameSession` survive while the authored
`FarmMap`/`TownMap` scene is replaced underneath them. Location itself is
transient — `GameSession.state()` never persists it — so Continue always
resumes on the farm at the authored spawn even though `snapshot()` reports
the current map for live views.

## Current feature boundary

HPA-590 authored the 12x12 sprite-isometric shell: WASD movement, facing,
adjacent-cell targeting, authored farm/path ground, tree/building/perimeter
collision, bounded camera follow, and front/behind depth ordering. HPA-589
added the complete single-player farming/economy loop on that shell: tilling,
planting, watering, harvesting, seed shopping, shipping, sleeping, weather,
and the morning summary, with `GameRules`/`GameSession` as the gameplay
authority. The starting-farm expansion then replaced the `12x12` proof ground
with a `24x20` homestead; HPA-863 replaced that with the current `48x40`
world-v2 map — the approved `6x5` field at `(15,19)`, farmhouse and kura
storehouse yard, river/forest/rice-paddy boundaries, the gravel/road east
drive, and a `2x3` pier — rendered from the promoted
`assets/sprites/world-v2/` atlases and cutouts. The shipping bin is one full
collide-able cell at `(22,19)`.

HPA-594 added the social systems —
the Sato-san, Gen-san, and Hana identities, the talk/gift relationship
rules above, dialogue and finale lines — with `VillagerRules`/`GameSession`
holding the frozen content and mutable relationship state. HPA-683 then
emptied the farm ahead of HPA-686's town social play, and HPA-686 landed it:
the authored town map carries the three residents, the Seed Shop,
and the Harvest Market, with the truck driving between the maps for 30
minutes each way and every farm-owned command refusing to run while the
player is in town (and vice versa). The shell-owned `RainLayer` (`z_index = 6`)
draws the rain streaks across both maps above ground/soil/effects and below
`TargetHighlight` (`z_index = 10`), each map's `Entities` (`z_index = 20`), and
farm river ripples (`z_index = 7`); the river ripples stay farm-authored, and town
keeps the rainy HUD tint, rain audio, and river audio — river sound without
river visuals there is an accepted interim difference. HPA-597 finished the
content slice: the blocking introduction with contextual help, the harvest
market, shipping-bin deposits as the only farming-result scoring, and three
encouraging titles. HPA-684 gives the opening Kenji's lottery/Tokyo premise, a
14-line authored morning diary, and one epilogue per result tier;
`ContentRules` owns that copy. HPA-1271 replaced the 14-day season and its
ending with the endless 365-day year: the market now opens on the last day of
every month, and its report is an in-game panel instead of a result screen.
HPA-957 added the story core (`StoryRules`, the shared `LinePlayer`, the story
scene and the Messages app) with chapter 1's first two beats. HPA-958 finished
chapter 1: a cracked stone found in the brush between the yard gate and the
field from April, one odd remark each from the three residents, and the field
withered on 1 June.

## Verification

The clean verifier clones committed `HEAD` into a temporary checkout
(never the worktree), fails on any tracked binary re-entering `assets/`,
restores committed assets from the parent DVC cache with a local
`dvc checkout` (no Drive pull or GC), and then runs the Godot-only import,
test, and headless smoke checks:

```bash
./tools/verify-clean.sh
```

It runs the editor/import smoke, the GUT unit and integration tests, the
project contract smoke, world-math smoke, terrain-stamp drift smoke, and
world-shell smoke in that order. There is no second JavaScript or desktop-shell
runtime in the current checkout; historical behavior references remain in Git
history and `docs/superpowers/`.

Live-World fixtures opt out of passive ticking with
`WorldShell.clock_running = false` — directly instantiated Worlds before
they enter the tree, AppRoot-launched Worlds before the blocking gate is
released — so test frames can never advance the clock nondeterministically;
clock arithmetic is verified by driving `WorldShell._advance_passive_clock()`
directly.

There is no screenshot-golden gate: UI changes are checked by eye in the
running game, and CI covers behavior through GUT, GdUnit4, and godot-e2e.

Local clean export:

```bash
godot --headless --path . --import
mkdir -p build
godot --headless --path . --export-release "macOS" build/Phoenix.zip
```

The export job then extracts `Phoenix.app/Contents/Resources/Phoenix.pck`
into an isolated directory and runs `tools/export_pack_smoke.gd` from that
directory with `--main-pack`. The gate loads the packed app/world/farm/town
scenes and the accepted `world-v2` crop, soil, ground, and cutout textures
from the PCK, rejects any resolvable checkout-only path, and checks both
`.gdignore` provenance folders with `FileAccess.file_exists()` for raw files
and `ResourceLoader.exists()` for imported resources — any packed entry
beneath them fails. Enable
`textures/vram_compression/import_s3tc_bptc` only on hosts whose exporter
cannot build the universal macOS template; CI's x86_64 runner has it on.
