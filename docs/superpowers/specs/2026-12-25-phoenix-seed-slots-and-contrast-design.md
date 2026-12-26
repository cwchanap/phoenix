# PHX-83: Seed slots and clearer phone and HUD colours (design)

**Status:** owner review of 2026-12-25 folded in
**Plane:** [PHX-83: Add seed slots to the HUD and give the phone and HUD clearer colours](https://app.plane.so/cwchanap/browse/PHX-83/)
**Mockup:** [HTML](https://drive.google.com/file/d/1rFIOpSpZ-HRjZoDKvFIwi8D1QnNSTUU6/view), plus four images attached to the ticket: `hud-before-after`, `phone-before-after`, `seed-slots-assign`, `seed-slots-states`
**Baseline:** main `13f5c20177666be395447b65f98369eb682c3480`
**Plan:** [2026-12-25-phoenix-seed-slots-and-contrast-implementation.md](../plans/2026-12-25-phoenix-seed-slots-and-contrast-implementation.md)

Where the ticket and the mockup differ, the ticket wins. One case is known: the mockup gives a slot that was just filled a yellow glow. That glow is dropped, because yellow now means "main action".

## Goal and scope

The player should see which key picks which seed, nothing in the HUD should overlap, and the important option on each screen should stand out.

### In scope

1. Eight seed slots on keys 1 to 8, in place of the seed card and the `2` key.
2. HUD layout: app keys on their own tiles, and one column for tips and the message banner.
3. One colour per job, set in `UiStyle` and used by every phone screen, card and the title.
4. Save schema 15, new copy in three languages, tests, and the MCP acceptance steps.

### Non-goals

- Slots for tools, food or other items; dragging; a second row; slots per season.
- New art or sound.
- Any change to the layout of the clock, energy bar, wallet or the cards outside the phone.
- PHX-80's Status app. It comes after this ticket and uses the new colours.
- Migration of schema 14 saves. They stop loading, like every earlier schema change.
- Remappable keys, gamepad support and themes.

## Today

- `GameSession._selected_seed` is one stored crop kind. `2` and a click on the seed card move to the next held seed (`GameRules.next_held_seed()`), so the player cannot see or choose the order.
- `AppShortcuts.tile()` anchors the key badge before the badge knows its size. That is why the letters sit 9 to 31 px off and cover the next tile. The phone home uses the same builder.
- The tip card is pinned at the top right and the message banner is squeezed between the clock and the wallet. Neither knows about the other.
- `ACCENT_GRADIENT`, `HEADER_GRADIENT` and `KUMO_ACTION_GRADIENT` mark actions, selections, headers and decoration alike. White on the main pink `#FF3D7F` has a contrast of 3.4 to 1, and on the Messages green 2.5 to 1.

## 1. Seed slots

### State and rules

A new stateless module, `scripts/game/seed_slots.gd` (`SeedSlots`), holds the rules: the slot count (8), auto-fill, assign, swap, take out, and what state a slot is in. It works on a plain list and never touches the session.

`GameSession` owns two values, both saved:

| Field | Value |
| --- | --- |
| `seed_slots` | eight entries, each a seed item id or empty; no seed twice |
| `picked_slot` | 0 to 7 |

`_selected_seed` goes away. `snapshot()["selected_seed"]` stays, derived from the picked slot, and stays a **crop key** (`&"turnip"`), not the item id the slots hold. When the picked slot is empty:

- `snapshot()["selected_seed"]` is `&""` and the planting preview's crop is `null`, never `-1`, which would index the last crop in the tables;
- planting answers `NO_SELECTED_SEEDS`, as it does for a seed that has run out;
- an out-of-season refusal from a shop keeps its plain line, because there is no seed to name.

Two commands replace `select_seed()`. Neither costs time or stamina.

| Command | Rule | Returns |
| --- | --- | --- |
| `pick_slot(index)` | Picks a slot whose seed is in the Bag. An out-of-season seed can be picked. | `SEED_SELECTED` when the pick moves; `SLOT_UNCHANGED` for an empty, run-out or already picked slot |
| `assign_slot(seed, index)` | Works on a seed the Bag holds. Same slot: takes the seed out. Seed already in another slot: the two slots swap, also when the target is empty. Seed with no slot: takes the target's place. | `SLOT_ASSIGNED`; `SLOT_UNCHANGED` when the item is not a seed in the Bag |

Both refuse with `DAY_SUMMARY_PENDING` like every other daytime command. `SLOT_ASSIGNED` plays the same sound as `SEED_SELECTED`. `SLOT_UNCHANGED` is silent: no toast and no sound, mapped like `NO_SCENE`.

**The pick belongs to the slot number, not to the seed.** Swapping, taking out or refilling the picked slot can change the selected seed, but the lit number never moves by itself.

**Auto-fill** runs only when seeds enter the Bag: buying, the overnight parcel and taking from the warehouse. All three go through one "add to Bag" step in `GameSession`, so a new source cannot forget it. The step fills slots for seed items only, since the warehouse also hands back crops, materials and furniture. A seed that already has a slot keeps it. Otherwise it takes the first empty slot, then the first run-out one, and waits in the Bag when all eight slots hold seeds. A parcel fills slots in delivery order, and seeds that land only in the warehouse fill none. Auto-fill never runs on other changes, or a seed taken out by hand would jump straight back.

A new run has Turnip in slot 1, picked.

### What a slot shows

A slot is in exactly one state, a closed `SeedSlots.State`. Being picked is a separate flag, because a slot in any state can be the picked one.

| State | Look | Can be picked |
| --- | --- | --- |
| `READY` | seed packet, dark count pill | yes |
| `OUT_OF_SEASON` | faded packet, tag with the next season it grows in | yes |
| `RUN_OUT` | grey packet, grey pill with 0 | no, but stays picked if it was |
| `EMPTY` | dark translucent tile with an outline | no, but stays picked if it was |

The picked slot adds a white tile, a thick pink ring and the seed's name above; its count pill is pink unless the seed has run out. Run out wins over out of season. The next season comes from a small `GameRules` helper over `CROP_SEASONS`. Counts are the Bag's only.

### One row, two uses

`scripts/ui/seed_slot_row.gd` (`SeedSlotRow`) draws the eight tiles from a snapshot and emits `slot_pressed(index)`. There is one instance, owned by `GameHud`. It sits above the panels, so it can be clicked while the Bag is open, and below the prologue, which covers it as it covers the rest of the HUD today.

`GameHud` handles both number keys and clicks in one slot handler, so they cannot behave differently. The handler asks for a pick or an assign, and `WorldShell` runs the session command.

- **In the world,** a number key or a click picks. `WorldShell` gates it like farming input, and a change cancels a held action, as today.
- **With the Bag open,** the row stays lit beside the phone and a number key or a click assigns the selected seed. `BagPanel` answers which seed can be assigned now, or none. This works only on the Bag tab, with the send sheet closed and a seed selected. On the Warehouse tab the row is shown but does nothing.
- **With any other panel, a story scene or the truck ride on screen,** the row is hidden. The prologue covers it and blocks its keys and clicks.

`BagPanel` reads the same slot list to put a slot number on each seed tile, and its footer names the 1 to 8 keys. Reading a number key is one small `UiStyle` helper beside `is_enter_key()`, shared with the dialogue's gift keys, so no new input actions are needed. The dialogue still takes its number keys first. The `select_seeds` action, `next_held_seed()`, the seed card and `cycle.svg` are deleted.

## 2. HUD layout

- **App keys:** `AppShortcuts.tile()` anchors the badge by its centre, so its size cannot move it. The HUD puts it on the middle of the tile's bottom edge. The phone home keeps it in the top right corner. The unread count moves to the top right on the HUD and stays top left on the phone home.
- **Notices:** `GameHud` owns one `Notices` column under the wallet, 480 px wide on the right edge, with the tip first and the banner below it. When the tip goes, the banner moves up. `OnboardingOverlay` and `HudChrome` still build their card, decide when it shows and run its timer; they only mount it in the column.
- **Layers:** from back to front, the HUD, the panels, the slot row and `Notices`, the prologue, the truck ride, the toast. The tip needs this to show over the phone menus. The banner used to hide with the HUD behind it, so `GameHud` now hides it itself while any panel is open. Its 5 s timer runs on, as today.
- **Banner look:** it fills the 480 px column instead of its own 496 px. It fades in inside its place instead of dropping from the top. The tip card loses its "TIP / now" line, as in the mockup.
- **Nothing else moves.** At 1920x1080 the slot row covers x 32 to 664, the phone 680 to 1240, and the seven HUD tiles (with Decorate) start at x 1120, so the row meets neither.

## 3. One colour per job

`UiStyle` gets named roles, and screens use a role instead of a gradient or a local colour. Colours that fail today are **replaced in place**: `ACCENT`, `BAD` and `INK_MUTED` take the new values below. No old value stays beside a new one, so PHX-80 cannot pick a failing colour.

| Role | Colour | Used for |
| --- | --- | --- |
| Action | `#FFBF1A`, text `#23142B`, darker bottom edge | the one main button on a screen, and Space in the world prompt |
| Key on an action or selected button | `#23142B` cap, white text | the Enter and Esc caps inside them |
| Action, unusable | today's flat grey | a button that cannot be used now |
| Selected | `#D81F62`, white text | rows, tabs, chips, segments, today in the Calendar |
| Selected, Kumo Mart | `#1D5FE0`, white text | the same in Kumo Mart |
| Selected picture tile | thick ring in the selected colour | Bag and Kumo Mart tiles |
| Header | `#C4165A` to `#D81F62` to `#CF3A16`; Kumo `#1D5FE0` to `#4A35D0` | phone headers and card headers |
| Page | `#F6DFE6`; Kumo Mart `#DBE5F8`, set through `PhoneFrame` | behind white cards |
| Small text | `#6A4F66` | captions and hints |
| Count | `#412444`, white text | count pills |
| Chip on a header | black at 30%, white text | the Bag's meter, the Almanac's page number and every other pill on a coloured header |
| On | `#0A7F50` | a switch that is on |
| Alert | `#C81E2E`, white text | unread circles, refusal toast, warnings |

- **Phone home** tiles take the deep hues from the mockup, and an unread Messages tile gets a yellow ring. That ring is the one yellow mark that is not a button, and the ticket asks for it.
- **Other yellow marks** (market day, late flags, warning borders, kicker tags) move to the alert colour or a soft amber, so bright yellow only means "press this". The wallet's market chip stays, because the wallet does not change.
- **Messages** keeps its green, darkened until white passes. Season chips and name tags with white text are darkened the same way.
- **Truck and workbench** drop their own yellow headers and use the shared one.
- **One action button.** The shop, shipping bin and workbench footer builds its own button today and fades it to 45% when it cannot be used. It moves to the shared `primary_action()` and its flat grey. The unused `action_button()` is deleted.
- **Marks on yellow.** White vanishes on yellow, so the translucent white keycap is replaced by the dark one everywhere, and the play icon on Resume is drawn in dark ink.
- **Title screen:** the lit row is the selected item in a list, so it is pink, not yellow. The glow under Begin Day 1 takes the action button's edge colour.
- `primary_action()` loses its colour argument and `ACCENT_GRADIENT`, `KUMO_ACTION_GRADIENT` and `PausePanel`'s `ACTION_GRADIENT` are deleted, so no screen can bring back a second action colour.

**Contrast rule:** text on a coloured button, tab, header or bubble is at least 4.5 to 1. The values in the table pass (the lowest is white on `#D81F62`, at 4.9), but only with solid white and no light layer between. Two things in today's code would break them, so both go:

- **Faded white text,** such as header subtitles and the count on the Bag's selected tab, is 3.9 to 1 on the new pink. It becomes solid white.
- **Light chips on a header,** such as a 22% white pill, drop white text to 3.5 to 1. They take the darkening chip from the table, which is the mockup's.

Tests therefore measure the colour a player sees: the text over its fill with every layer in between, at each gradient stop, after the panel has refreshed. A role table alone would miss both cases. The rule covers real text on a fill, key caps included. The grey unusable button and the phone home's app tiles, which hold only an icon, are exempt.

## 4. Save

`SaveFile.SCHEMA_VERSION` becomes 15. `state()` gains `seed_slots` and `picked_slot` and loses `selected_seed`. `SessionStateValidator` checks for eight entries, known seed ids, no seed twice and a picked slot in range. Restoring a save never runs auto-fill. The slots ride the overnight save like everything else, so quitting before bed rolls back the day's arranging too.

## 5. Copy

New or changed text goes into `strings.csv` with zh_TW and ja in the same commit: the planting tip, the Controls row for the seed keys (now `1-8`) and its hint, and the Bag's slot hint. The old `2` key rows are deleted. Season names already exist.

## Trade-offs

| Choice | Instead of | Why |
| --- | --- | --- |
| A small `SeedSlots` module | rules inside `GameSession` | The session is already the largest file, and the fill rules are easy to test alone. |
| Slots hold seed item ids | crop kinds | The Bag, parcel and warehouse already use item ids, and the save stays readable. |
| One row that `GameHud` shows in both places | a second row inside the Bag | The ticket asks for one drawing, and two would drift apart. |
| Role names in `UiStyle` | a theme resource or new colours per screen | Every screen already builds from `UiStyle`. |

## Owner decisions

The ticket left these open. The owner kept all four in the review of 2026-12-25.

1. The pick stays on the slot number when seeds move. Taking out the picked seed leaves nothing selected until another slot is picked.
2. A new seed may take over a run-out slot that is still picked. It is then the selected seed.
3. The clock, energy bar and wallet keep their layout and main colours, but their small text and red marks follow the shared tokens.
4. Moving a seed to an empty slot counts as a swap, so its old slot becomes empty.
