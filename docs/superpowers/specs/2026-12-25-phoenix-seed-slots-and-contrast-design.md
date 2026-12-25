# PHX-83: Seed slots and clearer phone and HUD colours (design)

**Status:** ready for review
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

`_selected_seed` goes away. `snapshot()["selected_seed"]` stays as a value derived from the picked slot, so the planting preview and the prompts keep one source. It is empty when the picked slot is empty. Planting then answers `NO_SELECTED_SEEDS`, as it does for a seed that has run out.

Two commands replace `select_seed()`. Neither costs time or stamina.

| Command | Rule |
| --- | --- |
| `pick_slot(index)` | Picks a slot whose seed is in the Bag. An empty or run-out slot changes nothing, with no toast and no sound. An out-of-season seed can be picked. |
| `assign_slot(seed, index)` | Works on a seed the Bag holds. Same slot: takes the seed out. Seed already in another slot: the two slots swap, also when the target is empty. Seed with no slot: takes the target's place. |

**The pick belongs to the slot number, not to the seed.** Swapping, taking out or refilling the picked slot can change the selected seed, but the lit number never moves by itself.

**Auto-fill** runs only when seeds enter the Bag: buying, the overnight parcel and taking from the warehouse. All three go through one "add to Bag" step in `GameSession`, so a new source cannot forget it. A seed that already has a slot keeps it. Otherwise it takes the first empty slot, then the first run-out one, and waits in the Bag when all eight slots hold seeds. A parcel fills slots in delivery order, and seeds that land only in the warehouse fill none. Auto-fill never runs on other changes, or a seed taken out by hand would jump straight back.

A new run has Turnip in slot 1, picked.

### What a slot shows

| State | Look | Pick |
| --- | --- | --- |
| Ready | seed packet, dark count pill | yes |
| Picked | white tile, thick pink ring, pink count pill, seed name above | already picked |
| Run out | grey packet, grey pill with 0; stays picked if it was | no |
| Out of season | faded packet, tag with the next season it grows in | yes |
| Empty | dark translucent tile with an outline | no |

Run out wins over out of season. The next season comes from a small `GameRules` helper over `CROP_SEASONS`. Counts are the Bag's only.

### One row, two uses

`scripts/ui/seed_slot_row.gd` (`SeedSlotRow`) draws the eight tiles from a snapshot and emits `slot_pressed(index)`. There is one instance, owned by `GameHud`. It sits above the panels and below the toast, so it can be clicked while the Bag is open.

- **In the world,** a number key or a click picks. It is gated like farming input, and a change cancels a held action, as today.
- **With the Bag open,** the row stays lit beside the phone and a number key or a click assigns the selected seed. This works only on the Bag tab, with the send sheet closed and a seed selected. On the Warehouse tab the row is shown but does nothing.
- **With any other panel, the prologue, a story scene or the truck ride on screen,** the row is hidden.

`BagPanel` reads the same slot list to put a slot number on each seed tile, and its footer names the 1 to 8 keys. Number keys go through one small helper shared with the dialogue's gift keys, so no new input actions are needed. The `select_seeds` action, `next_held_seed()`, the seed card and `cycle.svg` are deleted.

## 2. HUD layout

- **App keys:** `AppShortcuts.tile()` anchors the badge by its centre, so its size cannot move it. The HUD puts it on the middle of the tile's bottom edge. The phone home keeps it in the top right corner. The unread count moves to the top right on the HUD and stays top left on the phone home.
- **Notices:** `GameHud` owns one column under the wallet, 480 px wide on the right edge, with the tip first and the banner below it. `OnboardingOverlay` and `HudChrome` keep their own rules for when each shows. When the tip goes, the banner moves up. A tip still shows over the phone menus and a banner still hides under any panel. The banner fades in inside its place in the column instead of dropping from the top. The tip card loses its "TIP / now" line, as in the mockup.
- **Nothing else moves.** At 1920x1080 the slot row covers x 32 to 664, the phone 680 to 1240, and the seven HUD tiles (with Decorate) start at x 1120, so the row meets neither.

## 3. One colour per job

`UiStyle` gets named roles, and screens use a role instead of a gradient or a local colour.

| Role | Colour | Used for |
| --- | --- | --- |
| Action | `#FFBF1A`, text `#23142B`, darker bottom edge | the one main button on a screen, and Space in the world prompt |
| Action, unusable | today's grey | a button that cannot be used now |
| Selected | `#D81F62`, white text | rows, tabs, chips, segments, today in the Calendar |
| Selected, Kumo Mart | `#1D5FE0`, white text | the same in Kumo Mart |
| Selected picture tile | thick ring in the selected colour | Bag and Kumo Mart tiles |
| Header | `#C4165A` to `#D81F62` to `#CF3A16`; Kumo `#1D5FE0` to `#4A35D0` | phone headers and card headers |
| Page | `#F6DFE6`; Kumo Mart `#DBE5F8` | behind white cards |
| Small text | `#6A4F66` | captions and hints |
| Count | `#412444`, white text | count pills |
| On | `#0A7F50` | a switch that is on |
| Alert | `#C81E2E`, white text | unread circles, refusal toast, warnings |

- **Phone home** tiles take the deep hues from the mockup, and an unread Messages tile gets a yellow ring. That ring is the one yellow mark that is not a button, and the ticket asks for it.
- **Other yellow marks** (market day, late flags, warning borders, kicker tags) move to the alert colour or a soft amber, so bright yellow only means "press this". The wallet's market chip stays, because the wallet does not change.
- **Messages** keeps its green, darkened until white passes. Season chips, name tags and app tiles with white text are darkened the same way.
- **Truck and workbench** drop their own yellow headers and use the shared one.
- `primary_action()` loses its colour argument and `ACCENT_GRADIENT`, `KUMO_ACTION_GRADIENT` and `PausePanel`'s `ACTION_GRADIENT` are deleted, so no screen can bring back a second action colour.

**Contrast rule:** text on a coloured button, tab, header or bubble is at least 4.5 to 1. The values in the table pass (the lowest is white on `#D81F62`, at 4.9), but only with solid white: today's 85% white subtitles fail on the new headers, so they become full white. Gradients are checked at every stop. A unit test computes the ratio for each role, so a later colour change cannot break the rule silently. The grey unusable button is exempt.

## 4. Save

`SaveFile.SCHEMA_VERSION` becomes 15. `state()` gains `seed_slots` and `picked_slot` and loses `selected_seed`. `SessionStateValidator` checks for eight entries, known seed ids, no seed twice and a picked slot in range. The slots ride the overnight save like everything else, so quitting before bed rolls back the day's arranging too.

## 5. Copy

New or changed text goes into `strings.csv` with zh_TW and ja in the same commit: the planting tip, the Controls row for the seed keys (now `1-8`) and its hint, and the Bag's slot hint. The old `2` key rows are deleted. Season names already exist.

## Trade-offs

| Choice | Instead of | Why |
| --- | --- | --- |
| A small `SeedSlots` module | rules inside `GameSession` | The session is already the largest file, and the fill rules are easy to test alone. |
| Slots hold seed item ids | crop kinds | The Bag, parcel and warehouse already use item ids, and the save stays readable. |
| One row that `GameHud` shows in both places | a second row inside the Bag | The ticket asks for one drawing, and two would drift apart. |
| Role names in `UiStyle` | a theme resource or new colours per screen | Every screen already builds from `UiStyle`. |

## Points for the owner

These are my readings where the ticket leaves room. Each is easy to change in review.

1. The pick stays on the slot number when seeds move. Taking out the picked seed leaves nothing selected until another slot is picked.
2. A new seed may take over a run-out slot that is still picked. It is then the selected seed.
3. The clock, energy bar and wallet keep their layout and main colours, but their small text and red marks follow the shared tokens.
4. Moving a seed to an empty slot counts as a swap, so its old slot becomes empty.
