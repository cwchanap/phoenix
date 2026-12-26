# PHX-83: Seed slots and clearer phone and HUD colours (implementation plan)

**Plane:** [PHX-83: Add seed slots to the HUD and give the phone and HUD clearer colours](https://app.plane.so/cwchanap/browse/PHX-83/)
**Spec:** [2026-12-25-phoenix-seed-slots-and-contrast-design.md](../specs/2026-12-25-phoenix-seed-slots-and-contrast-design.md)
**Baseline:** main `13f5c20177666be395447b65f98369eb682c3480`
**Branch:** `phx-83-seed-slots-and-contrast`
**Scope:** one PR. It adds two scripts (`SeedSlots`, `SeedSlotRow`) and changes the session, the save schema, the HUD, the Bag and the shared colours. No new art or sound, and nothing waits on another ticket.

Work test-first, in this order, with one commit per step. Rules, sizes and colours are in the spec and are not repeated here.

**Every step ends green:** a test, fixture or MCP driver read that depends on something a step replaces changes in that same step, not later. Before each commit, run GUT and the headless smokes with a temporary `HOME`, as in CLAUDE.md "Headless workflow".

## 1. Slot rules and session state

- [ ] Add `scripts/game/seed_slots.gd` with its unit test: auto-fill order, no seed twice, assign, swap, move to an empty slot, take out, and the closed `State` with the picked flag apart from it.
- [ ] `GameRules`: add the "next season it grows in" helper, and the `SLOT_ASSIGNED` and `SLOT_UNCHANGED` codes. Map both in `GameHud`'s feedback and sound tables, or the first press trips the unmapped-code assert.
- [ ] `GameSession`: replace `_selected_seed` with `seed_slots` and `picked_slot`, and add `pick_slot()` and `assign_slot()` with the spec's return codes. Derive `selected_seed` as a crop key in `snapshot()`. Handle an empty picked slot in planting, its preview and the out-of-season toast.
- [ ] Keep `select_seed()` only as a two-line stand-in that picks the slot holding that seed, so the `2` key and the seed card still work after this commit. Step 2 deletes it.
- [ ] Fix the tests this breaks. A fresh run holds only Turnip, so tests that select Potato must first put it in the Bag and in a slot, and the run-out guard is reached by using up a picked seed. The seed-cycle fixture in `test_gameplay_shell.gd` restores Bag counts only, so it must set the slots too.
- [ ] Route buying, the overnight parcel and taking from the warehouse through one "add to Bag" step that runs auto-fill for seed items only.
- [ ] Session tests:
  - a new run has Turnip in slot 1, picked;
  - each of the three sources fills an empty slot, then a run-out one, and leaves a seed waiting when all eight are held;
  - in autumn, with eight used-up spring and summer seeds, a bought Pumpkin and a Sweet potato from the warehouse take the first run-out slots, while a Komatsuna parcel refills the slot it already has;
  - with eight used-up seeds that do not include Komatsuna (Daikon in its place), a Komatsuna parcel takes the first run-out slot and no other slot changes. Komatsuna is the only autumn seed Kumo Mart sells, so no other parcel can test this;
  - restoring a state fills nothing;
  - a parcel that lands wholly in the warehouse fills nothing;
  - a seed taken out by hand stays out until more of it enters the Bag;
  - each command's return code, including the pending morning summary, the slot already picked and an item that is not a held seed;
  - with an empty picked slot, `selected_seed` is `&""`, the preview's crop is `null`, and an out-of-season purchase still gives its plain toast;
  - taking a crop or furniture out of the warehouse fills nothing;
  - picking an empty or run-out slot changes nothing; planting from a run-out or out-of-season pick is refused as before.
- [ ] Validator and `SaveFile`: schema 15, with the checks from the spec. Update the tests that pin 14.
- [ ] Do not edit the values in the two balance routes (Promising and Heart of the Harvest). Only their seed selection call may change.

## 2. The slot row and its input

- [ ] Move the "number key to index" code out of `DialoguePanel` into a `UiStyle` helper beside `is_enter_key()`.
- [ ] Add `scripts/ui/seed_slot_row.gd` and mount one instance in `GameHud`, above the panels and below the prologue. Show it when no panel is open, or when the Bag is.
- [ ] `GameHud`: one handler takes number keys and slot clicks and asks for a pick. `WorldShell` gates it like farming input, and a change cancels a held action.
- [ ] Delete `select_seed()`, `GameRules.next_held_seed()`, the `select_seeds` input action, the seed card, `cycle.svg` with its import file, and the old signal and handlers.
- [ ] `tests/headless/world_shell_smoke.gd`: move `select_seeds` from the required actions to the retired ones.
- [ ] Move the MCP driver's seed caption, its HUD state and its `Seed` step to the slot row, with `test_mcp_acceptance_driver.gd`, and do the same in `hpa_775_tour.gd`. GUT already runs the driver's tests.
- [ ] Tests: every slot state draws as in the spec; keys and clicks do the same thing; the row hides under every panel except the Bag, and during the truck ride; the prologue covers it and blocks its keys and clicks, and it is usable as soon as Day 1 starts; number keys in a dialogue still pick gifts and never a slot. Replace the old seed-cycle and seed-card tests.

## 3. Arranging in the Bag

- [ ] `BagPanel` says which seed can be assigned now, or none. The slot handler from step 2 turns a press into an assign request for it while the Bag is open.
- [ ] `BagPanel`: slot number on each seed tile, and the slot hint in the footer.
- [ ] Tests: assign, swap, replace and take out, each by key and by click; nothing happens on the Warehouse tab, with the sheet open, or with a crop selected; the row and the tile numbers update at once; the Bag's selection does not move.

## 4. HUD layout

- [ ] `AppShortcuts.tile()`: anchor the key badge by its centre, bottom middle on the HUD and top right on the phone home. `set_unread()` puts the count top right on the HUD and top left on the phone home. Update `test_app_shortcuts.gd`, which pins both corners.
- [ ] `GameHud`: add the `Notices` column in the layer the spec gives, and mount the tip card and the banner in it. Hide the banner while any panel is open, with its timer running on.
- [ ] Update the `OnboardingOverlay/TutorialCard` path in the integration tests, the e2e specs and the MCP driver, and the banner path in `test_messages.gd` and the driver.
- [ ] Rewrite the banner test in `test_messages.gd` that expects a 496 px card sliding in at the top centre: it is now 480 px wide, in the column, and fades. Keep its five-second check.
- [ ] Tests: a tip stays over the phone menus while the banner hides under them; a banner that is still inside its 5 s comes back when the panel closes.
- [ ] Tests on real rectangles, in the three languages: each badge is centred on its own tile and touches no other tile; with a tip, a banner, a ¥99,999,999 wallet with a pending payout, and the Decorate tile, no two HUD elements overlap.

## 5. Colours

- [ ] `UiStyle`: replace the failing colours in place and add the missing roles. Remove the colour argument from `primary_action()`, and delete `ACCENT_GRADIENT`, `KUMO_ACTION_GRADIENT`, `PausePanel`'s `ACTION_GRADIENT` and the unused `action_button()`.
- [ ] Replace `translucent_keycap()` with the dark cap in the action buttons, Pause and the title, and draw the play icon on Resume in dark ink.
- [ ] Build the shop, shipping bin and workbench footer's button with `primary_action()`, and disable it with `set_primary_action()` instead of the 45% fade.
- [ ] `PhoneFrame`: a page colour, with the shared page as the default, that Kumo Mart sets. Clearing a backplate returns to it.
- [ ] Make faded white text on coloured fills solid, and move every light chip on a header to the header chip role. Check the panels' refresh code too: the Bag's selected tab sets its faded count there.
- [ ] Add a contrast test on the built panels, after a refresh, that fails under 4.5. It blends every layer between the text and its fill, at each gradient stop. Move the ratio and blending helpers out of `test_phone_surfaces.gd` and share them. Include key caps on buttons, header chips and subtitles, selected tabs with their counts, season chips, name tags and Messages bubbles. Leave out the icon-only app tiles and the grey unusable button.
- [ ] Move the phone screens to the roles: home and Controls, Settings, Bag, Almanac, Calendar, Kumo Mart, Messages, Sleep and the morning summary.
- [ ] Move the cards outside the phone: shop, shipping bin, dialogue, truck, workbench, market, month report, story scene, prologue, decorate tray and title. Layouts stay as they are.
- [ ] Move yellow marks that are not actions to the alert colour or soft amber, except the wallet's market chip. The unread ring on the phone home is the one new yellow mark.
- [ ] Search `scripts/ui/` for colour literals and leave only ones with no role, such as weather and portrait art.
- [ ] Update the colour checks in the existing panel tests. Do not loosen the layout checks.

## 6. Copy and docs

- [ ] `strings.csv`: the new and changed rows in zh_TW and ja, with the old `2` key rows removed. Update the planting tip and the Controls page.
- [ ] `CLAUDE.md` and `README.md`: keys 1 to 8, `SeedSlots`, `SeedSlotRow`, the notice column, the colour roles and schema 15. Remove the `2` key and seed card text.

## 7. MCP harness (test-only)

The reads that steps 2 and 4 break are fixed there. This step only adds what the new scenarios need.

- [ ] `mcp_acceptance_driver.gd`: add a step for each of the eight number keys. Extend the logged state with the slots, the picked slot, the selected seed, and the visibility and rectangles of the slot row, app tiles, badges, tip, banner, wallet, clock and energy bar. Cover it in `test_mcp_acceptance_driver.gd`.
- [ ] `seed_save.gd`: add `TOUR_SLOTS` with these fixtures, built through the real session, validator and repository.

  | Value | State |
  | --- | --- |
  | `states` | Spring. Ready Turnip in slot 1, run-out Potato in 2, out-of-season Tomato in 3 and the rest empty, with held Corn waiting outside them. Exactly one Turnip seed. Two tilled empty cells, the ones `WalkField` and `WalkRipeTurnip` face. The planting tip next, and money for a Kumo Mart order. |
  | `autumn` | 1 September. All eight spring and summer seeds in the slots, used up, with Komatsuna in slot 8. Sweet potato seeds in the warehouse, money for the shop. |
  | `autumn_parcel` | The same, with a used-up Daikon in place of Komatsuna |
  | `crowded` | Day 1, 18:00, ¥99,999,999 and a payout in the bin. One watered crop and the earlier tips done, so the sleep tip shows indoors too. Kenta's first chat waits at the door. |

- [ ] Update the e2e specs that click or read the seed card, `app_launch_test.gd` included, and add one that arranges, sleeps and Continues.

## 8. Gates

- [ ] `./tools/verify-clean.sh` passes on the committed head.
- [ ] The GdUnit4 lane, the godot-e2e lane, the macOS export and the pack smoke pass, as in CLAUDE.md "Release gates".
- [ ] CI is green on the pushed head.

## E2E acceptance criteria (MCP)

An agent runs every check through the Godot MCP runtime bridge, on one platform; nothing here is platform-specific. Launch `tests/native_tour/mcp_acceptance_driver.tscn` at 1920x1080 from a scratch worktree. Keys come from the driver's steps, which send real input events. Clicks press the real buttons by path. Results come from the logged state and from captured frames. Evidence goes to the project files under `phx-83/`, not to git.

**A. Pick and plant** (`TOUR_SLOTS=states`)

1. Press each number in turn. Ready and out-of-season slots become the picked slot; the run-out and empty ones change nothing and raise no toast. Clicking the slots gives the same results.
2. Pick Turnip, `WalkField`, and plant the only seed. The slot shows 0, turns grey and stays picked.
3. `WalkRipeTurnip` to the second tilled cell, because Space on the planted cell would water it. Press Space: planting is refused for lack of seeds.
4. On the same cell, pick Tomato and press Space. It is refused with the "grows in" text, and its slot names the next season it grows in. The cell is still empty after both refusals.

**B. Arrange, save and Continue** (`TOUR_SLOTS=states`)

1. Open the Bag. The row is lit beside the phone and each slotted seed shows its number.
2. By key, in this order, checking all eight logged slots after each:
   - put Corn in the empty slot 4;
   - swap Turnip and Tomato, so Tomato is in slot 1 and Turnip in slot 3;
   - take Corn out with its own number;
   - put Corn, which has no slot again, over Tomato in slot 1. Tomato stays in the Bag with no slot number.

   Relaunch from the same fixture and repeat all four by click.
3. On the Warehouse tab, and with the send sheet open, a number key and a click change nothing.
4. Close the Bag and pick slot 3, so the pick is not the default. Sleep, stop the game, relaunch without reseeding and Continue. The picked slot is still 3, the selected seed is Turnip, and all eight slots are the same.

**C. Auto-fill**

1. `TOUR_SLOTS=autumn`: buy Pumpkin seeds in town. Pumpkin takes slot 1.
2. At home, take the Sweet potato seeds out of the warehouse. Sweet potato takes slot 2.
3. Order Komatsuna from Kumo Mart and sleep. In the morning slot 8 is lit again, and no other slot has changed.
4. `TOUR_SLOTS=autumn_parcel`: order Komatsuna and sleep. In the morning it is in slot 1, and no other slot has changed.
5. `TOUR_SLOTS=states`: order Strawberry from Kumo Mart and sleep. In the morning it is in the first empty slot.

**D. No overlap** (`TOUR_SLOTS=crowded`, in English, Traditional Chinese and Japanese)

1. Enter the farmhouse with the tip showing, so the banner arrives and the Decorate tile appears, and read the logged rectangles. No two HUD elements overlap, the banner is below the tip, and every key badge is centred on its own tile. Capture it.
2. Dismiss the tip. The banner moves up under the wallet.
3. Open Pause. No key badge on the phone home touches another tile or the unread count.

**E. Visual parity**

Capture each surface and compare it side by side with the ticket's images and the HTML mockup.

| Capture | Compare with |
| --- | --- |
| HUD with a picked slot, tip and banner | `hud-before-after` |
| Every slot state; the Bag while arranging | `seed-slots-states`, `seed-slots-assign` |
| Phone home, Bag, Kumo Mart with its order sheet, Settings, Sleep | `phone-before-after` |
| Controls, Almanac, Calendar, Messages, morning summary | the spec's colour table |
| Shop, shipping bin, dialogue, truck, workbench, market, month report, story scene, prologue, title | the spec's colour table, and a baseline capture for unchanged layout |

For every capture: at most one yellow action button; the selected item is solid pink, or blue in Kumo Mart, or a thick ring on picture tiles; an unusable button is grey; headers, page, small text and count pills use their roles; no text is clipped. Capture the HUD, Bag and Controls in all three languages too, and check that the planting tip (`TOUR_SLOTS=states`) and Controls name the 1 to 8 keys.

## Acceptance traceability

| Ticket "Done when" | Covered by |
| --- | --- |
| Fill, swap, clear and pick with keys and mouse; slots come back after Continue | Steps 1 to 3, A, B |
| Buying, a delivery and the warehouse fill slots, including in autumn | Step 1, C |
| No HUD overlap with a tip, message, large wallet and Decorate tile, in three languages | Step 4, D |
| Planting tip and Controls explain the new keys, in three languages | Step 6, E |
| Every phone screen and card follows the colour rules (the ticket says "by eye"; here an agent checks captures) | Step 5's contrast test, E |
