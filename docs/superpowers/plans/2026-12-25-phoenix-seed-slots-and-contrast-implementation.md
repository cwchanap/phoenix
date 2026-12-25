# PHX-83: Seed slots and clearer phone and HUD colours (implementation plan)

**Plane:** [PHX-83: Add seed slots to the HUD and give the phone and HUD clearer colours](https://app.plane.so/cwchanap/browse/PHX-83/)
**Spec:** [2026-12-25-phoenix-seed-slots-and-contrast-design.md](../specs/2026-12-25-phoenix-seed-slots-and-contrast-design.md)
**Baseline:** main `13f5c20177666be395447b65f98369eb682c3480`
**Branch:** `phx-83-seed-slots-and-contrast`
**Scope:** one PR. It adds two scripts (`SeedSlots`, `SeedSlotRow`) and changes the session, the save schema, the HUD, the Bag and the shared colours. No new art or sound, and nothing waits on another ticket.

Work test-first, in this order, with one commit per step. Rules, sizes and colours are in the spec and are not repeated here. Run Godot tests with a temporary `HOME`, as in CLAUDE.md "Headless workflow".

## 1. Slot rules and session state

- [ ] Add `scripts/game/seed_slots.gd` with its unit test: auto-fill order, no seed twice, assign, swap, move to an empty slot, take out, and each slot state.
- [ ] `GameRules`: add the "next season it grows in" helper. Delete `next_held_seed()` and its tests.
- [ ] `GameSession`: replace `_selected_seed` with `seed_slots` and `picked_slot`, and `select_seed()` with `pick_slot()` and `assign_slot()`. Derive `selected_seed` in `snapshot()`. Handle an empty picked slot in planting, its preview and the out-of-season toast.
- [ ] Route buying, the overnight parcel and taking from the warehouse through one "add to Bag" step that runs auto-fill.
- [ ] Session tests:
  - a new run has Turnip in slot 1, picked;
  - each of the three sources fills an empty slot, then a run-out one, and leaves a seed waiting when all eight are held;
  - in autumn, with eight used-up spring and summer seeds, an autumn seed with no slot takes the first one, from each source;
  - a parcel that lands wholly in the warehouse fills nothing;
  - a seed taken out by hand stays out until more of it enters the Bag;
  - picking an empty or run-out slot changes nothing; planting from a run-out or out-of-season pick is refused as before.
- [ ] Validator and `SaveFile`: schema 15, with the checks from the spec. Update the tests that pin 14.
- [ ] Do not edit the values in the two balance routes (Promising and Heart of the Harvest). Only their seed selection call may change.

## 2. The slot row in the world

- [ ] Add `scripts/ui/seed_slot_row.gd` and mount one instance in `GameHud`, above the panels and below the toast.
- [ ] `WorldShell`: number keys and clicks pick a slot, gated like farming input, and a change cancels a held action.
- [ ] Move the "number key to index" code out of `DialoguePanel` into one shared helper that both use.
- [ ] Delete the `select_seeds` input action, the seed card, `cycle.svg` with its import file, and the old signal and handlers.
- [ ] Tests: every slot state draws as in the spec; keys and clicks do the same thing; the row hides under every panel except the Bag, and during the prologue and the truck ride. Replace the old seed-cycle and seed-card tests.

## 3. Arranging in the Bag

- [ ] `GameHud` keeps the row visible while the Bag is open and turns a press into an assign request for the selected seed. `BagPanel` says whether an assign is allowed now.
- [ ] `BagPanel`: slot number on each seed tile, and the slot hint in the footer.
- [ ] Tests: assign, swap, replace and take out, each by key and by click; nothing happens on the Warehouse tab, with the sheet open, or with a crop selected; the row and the tile numbers update at once; the Bag's selection does not move.

## 4. HUD layout

- [ ] `AppShortcuts.tile()`: anchor the key badge by its centre, bottom middle on the HUD and top right on the phone home. Move the HUD's unread count to the top right.
- [ ] `GameHud`: one notice column under the wallet that holds the tip card and then the banner. Keep the current rules for when each shows.
- [ ] Tests on real rectangles, in the three languages: each badge is centred on its own tile and touches no other tile; with a tip, a banner, a ¥99,999,999 wallet with a pending payout, and the Decorate tile, no two HUD elements overlap.

## 5. Colours

- [ ] `UiStyle`: add the role colours. Remove the colour argument from `primary_action()`, and delete `ACCENT_GRADIENT`, `KUMO_ACTION_GRADIENT` and `PausePanel`'s `ACTION_GRADIENT`.
- [ ] Add a unit test that computes the contrast of each role's text on its fill, at every gradient stop, and fails under 4.5. Include season chips, app tiles, name tags and Messages bubbles. If the Bag tile hue lands on the limit, darken it slightly.
- [ ] Move the phone screens to the roles: home and Controls, Settings, Bag, Almanac, Calendar, Kumo Mart, Messages, Sleep and the morning summary.
- [ ] Move the cards outside the phone: shop, shipping bin, dialogue, truck, workbench, market, month report, story scene, prologue, decorate tray and title. Layouts stay as they are.
- [ ] Move yellow marks that are not actions to the alert colour or soft amber, except the wallet's market chip. The unread ring on the phone home is the one new yellow mark.
- [ ] Search `scripts/ui/` for colour literals and leave only ones with no role, such as weather and portrait art.
- [ ] Update the colour checks in the existing panel tests. Do not loosen the layout checks.

## 6. Copy and docs

- [ ] `strings.csv`: the new and changed rows in zh_TW and ja, with the old `2` key rows removed. Update the planting tip and the Controls page.
- [ ] `CLAUDE.md` and `README.md`: keys 1 to 8, `SeedSlots`, `SeedSlotRow`, the notice column, the colour roles and schema 15. Remove the `2` key and seed card text.

## 7. MCP harness (test-only)

- [ ] `mcp_acceptance_driver.gd`: replace the `Seed` step with steps for the eight number keys. Extend the logged state with the slots, the picked slot, the selected seed, and the visibility and rectangles of the slot row, app tiles, badges, tip, banner, wallet, clock and energy bar. Cover it in `test_mcp_acceptance_driver.gd`.
- [ ] `seed_save.gd`: add `TOUR_SLOTS` with these fixtures, built through the real session, validator and repository. Other tours that used the old seed key move to the new one.

  | Value | State |
  | --- | --- |
  | `states` | Spring. Ready Turnip, run-out Potato, out-of-season Tomato and empty slots, with one held seed waiting outside them. Tilled soil beside the farmer, the planting tip next, and money for a Kumo Mart order. |
  | `autumn` | 1 September. All eight spring and summer seeds in the slots, used up (Komatsuna is one of them, and it grows in autumn too). Sweet potato seeds in the warehouse, money for the shop. |
  | `crowded` | Day 1, 18:00, ¥99,999,999 and a payout in the bin. One watered crop and the earlier tips done, so the sleep tip shows indoors too. Kenta's first chat waits at the door. |

- [ ] Update the GdUnit4 e2e specs that click the seed card, and add one that arranges, sleeps and Continues.

## 8. Gates

- [ ] `./tools/verify-clean.sh` passes on the committed head.
- [ ] The GdUnit4 lane, the godot-e2e lane, the macOS export and the pack smoke pass, as in CLAUDE.md "Release gates".
- [ ] CI is green on the pushed head.

## E2E acceptance criteria (MCP)

An agent runs every check through the Godot MCP runtime bridge, on one platform; nothing here is platform-specific. Launch `tests/native_tour/mcp_acceptance_driver.tscn` at 1920x1080 from a scratch worktree. Keys come from the driver's steps, which send real input events. Clicks press the real buttons by path. Results come from the logged state and from captured frames. Evidence goes to the project files under `phx-83/`, not to git.

**A. Pick and plant** (`TOUR_SLOTS=states`)

1. Press each number in turn. Ready and out-of-season slots become the picked slot; the run-out and empty ones change nothing and raise no toast. Clicking the slots gives the same results.
2. Pick the ready seed and plant until it runs out. The slot shows 0, turns grey and stays picked. The next plant is refused.
3. Pick the out-of-season seed and plant. It is refused with the "grows in" text. The slot names the next season it grows in.

**B. Arrange, save and Continue** (`TOUR_SLOTS=states`)

1. Open the Bag. The row is lit beside the phone and each slotted seed shows its number.
2. By key: put the waiting seed in an empty slot, swap two seeds, put a seed over another one, and take a seed out with its own number. After each, the logged slots match the rule. Repeat the swap and the take-out by click.
3. On the Warehouse tab, and with the send sheet open, a number key and a click change nothing.
4. Sleep, stop the game, relaunch without reseeding and Continue. The slots and the picked slot are the same.

**C. Auto-fill**

1. `TOUR_SLOTS=autumn`: buy Pumpkin seeds in town. Pumpkin takes slot 1.
2. At home, take the Sweet potato seeds out of the warehouse. Sweet potato takes slot 2.
3. Order Komatsuna from Kumo Mart and sleep. In the morning its own slot is lit again, and no other slot has changed.
4. `TOUR_SLOTS=states`: order Strawberry from Kumo Mart and sleep. In the morning it is in the first empty slot.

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
