# HPA-955: Money in yen (implementation plan)

**Linear:** [HPA-955: Show all money in yen (every amount times 100)](https://linear.app/cwchanap/issue/HPA-955/show-all-money-in-yen-every-amount-times-100)
**Spec:** [2026-12-19-phoenix-yen-money-design.md](../specs/2026-12-19-phoenix-yen-money-design.md)
**Baseline:** main `2e21ddde072db3f8d72d2b0ae8c5e3823cba17af`
**Branch:** `jack65786656/hpa-955-show-all-money-in-yen-every-amount`
**Scope:** one PR. The work is mechanical and fits one PR: about 10 views, 5 rules tables, 11 CSV rows, and exact-value test updates.

Work test-first in the order below; each step leaves the suite green. Run GUT the way CLAUDE.md "Headless workflow" says, with `HOME` set to a temp directory.

## 1. `MoneyText` (test first)

- [ ] Add `tests/unit/test_money_text.gd`. It checks `MoneyText.yen()` for 0 → "¥0", 999 → "¥999", 1000 → "¥1,000", 15000 → "¥15,000", 1000000 → "¥1,000,000" and -500 → "-¥500", and `MoneyText.gain()` for 7000 → "+¥7,000", 0 → "+¥0" and -500 → "-¥500" (no plus sign). It checks that the output is the same under the `en`, `zh_TW` and `ja` locales.
- [ ] Add `scripts/ui/money_text.gd` (`class_name MoneyText extends RefCounted`) with `yen()` and `gain()`. Group the digits with a small loop; no translation, no `TextServer`.

## 2. Rules values × 100

- [ ] Write literal whole yen into each table:
  - `GameRules.STARTING_MONEY` (15000), `SEED_PRICES` and `SALE_VALUES`.
  - `CatalogRules.DELIVERY_FEE` (1000) and the three tool `price`s (20000, 18000, 12000).
  - `CraftRules` upgrade `money` (20000, 40000, 80000).
  - `ItemRules` goods `value` (2500, 4500, 2000).
  - `ContentRules.PROMISING_SHIPPED_VALUE` (15000) and `HEART_SHIPPED_VALUE` (30000).
  - Update each doc comment that quotes a G amount.
- [ ] Multiply by 100 every exact money value in these unit and gdunit tests: `test_game_rules.gd`, `test_catalog_rules.gd`, `test_crafting.gd` (including the `max_crafts(…, 199, …)` money argument → 19900, and the "15G per gathering stamina" bound → 1500), `test_content_rules.gd`, `test_kumo_orders.gd`, `test_game_session.gd`, `test_bag_warehouse.gd`, `test_session_state_validator.gd`, `test_villager_rules.gd`, `test_house_session.gd` and `tests/gdunit/test_game_session_flows.gd`. Comments that quote G now quote yen.
  - Where a test pins a constant the rules already expose, derive the value from the constant instead of writing a new literal (for example `CatalogRules.price(&"efficient_can")`).
- [ ] Keep both route tests' routes and steps; multiply only their amounts:
  - `test_representative_reinvestment_route_reaches_promising()`: the ¥10,500 first shipment, ¥25,500 → ¥5,500 → ¥1,500 purchase seam, ¥17,500 settled, `promising_farmer`.
  - `test_real_command_route_reaches_heart_of_the_harvest()`: ¥32,500 shipped.
  - Also scale the Efficient Can advantage pins: +¥56,000 shipped, +¥36,000 final.
  - Ratio tests (`test_no_specialty_crop_beats_every_town_crop_on_profit_per_night`, M maximums) stay unchanged and must pass as they are.

## 3. Views and copy use `MoneyText`

- [ ] Replace every hand-built money string with `MoneyText.yen()` or `MoneyText.gain()`:
  - `hud_chrome.gd`: wallet, bin "+¥", the "0G" placeholder.
  - `shop_panel.gd`: header, rows, action, "Need", the OWNED tool row. `money_text()` returns `_money.text`.
  - `shipping_panel.gd`: pending, action, row sub-line and meta.
  - `kumo_mart_panel.gd`: wallet, tile price, fact chip, receipt lines, "%s × %d", parcel chip, order button, "Need".
  - `bag_panel.gd`: "Sells" chip, info value "+¥".
  - `almanac_panel.gd`: seed and sell values.
  - `workbench_panel.gd`: header, "Sells for".
  - `morning_summary_panel.gd`: payout line, money, shipment amounts.
  - `month_report_panel.gd`: shipped value, final money.
  - `ui_style.gd`: the `need_chips()` cost chip.
- [ ] In `assets/i18n/strings.csv`:
  - Re-key the 11 live rows per the spec table, keeping each zh_TW and ja translation with `%s` in place of `%dG`.
  - Delete the 3 dead rows.
  - Change the ja "種代1G" to "種代1円".
  - Run `godot --headless --path . --import` with `HOME` set to a temp directory. It regenerates the untracked `strings.ja.translation` and `strings.zh_TW.translation` build files; only `strings.csv` is committed.
- [ ] Multiply by 100 every exact money string in these integration tests, written as yen: `test_gameplay_shell.gd`, `test_commerce_panels.gd` (the `money_text()` assertion becomes "¥15,000", without the "numeric contract" message), `test_kumo_mart.gd`, `test_workbench.gd`, `test_phone_panels.gd`, `test_phone_surfaces.gd`, `test_persistence_flow.gd`, `test_app_launch.gd`, `test_vn_surfaces.gd` and `test_house_shell.gd`. Where a test builds the expected text with `"%dG" % x`, build it with `MoneyText.yen(x)`.
- [ ] Multiply by 100 the yen strings in `tests/e2e/gameplay_day_one_test.gd` ("130G" → "¥13,000", "Buy 1 · ¥20,000", "Order · ¥25,000", "Paid ¥25,000", "¥500", "Ship 2 · ¥5,200", "¥5,700") and `tests/e2e/app_launch_test.gd` ("¥15,000"). Multiply the seeded 255G save by 100 too (25500). `_seed_upgrade_save` writes through `SaveRepository`, so its schema follows `SCHEMA_VERSION` with no edit. The `money_text` seam wait for `"55"` becomes `"¥5,500"`. Rename `test_kumo_komatsuna_order_survives_continue_and_ships_for_26g` to `…_ships_for_2600_yen`.

## 4. Guard: no G is left

- [ ] In `tests/unit/test_localisation.gd`, add one test that fails if either holds:
  - Any `strings.csv` cell, in any column, matches `%dG` or a digit run followed by `G` as a word (`\d+G\b`).
  - Any quoted string literal in `res://scripts/**/*.gd` matches `"[^"\n]*(%dG|\d+G\b)[^"\n]*"`. That catches `"%dG"`, `"+%dG"`, `"%dG × %d"` and `"0G"`. Comments are not string literals, so they never trip it.
  - Read the files with `FileAccess` and match with `RegEx`; no allow-list.
  - Scenes are not scanned: every surface is built in code, and no `scenes/**/*.tscn` holds a `text =` entry.

## 5. Large balances fit (automated)

- [ ] Add one integration test, for example `tests/integration/test_money_fit.gd`. For each locale in `en`, `zh_TW` and `ja`, render a snapshot with ¥1,000,000 money, the largest realistic amounts and a non-zero pending bin, and check the surfaces below:
  - The HUD: the wallet and bin pills are on screen, the top-right column does not overlap the clock card, and the Bag and Market pills are visible.
  - The Seed Shop: header, rows, a 99-quantity action.
  - Shipping: pending, action, rows.
  - Kumo Mart: wallet, tiles, receipt with the fee, parcel chip.
  - The Bag info and "Sells" chip.
  - The Almanac values.
  - The workbench: header, "Sells for", the shelves chip at ¥80,000.
  - The warehouse upgrade card.
  - The morning summary's Bank card: named rows and the five-column chips.
  - The month report stats.

  Assert that each money label's global rect is enclosed by its card or panel. The pattern is in `test_gameplay_shell.gd:2929` and `test_kumo_mart.gd::_assert_inside_phone`. Reuse the existing panel fixtures; build no new harness.
- [ ] Only where this test fails, shrink that label's font size or spacing. Record each change in the PR. No layout redesign.

## 6. Save schema 12

- [ ] Change `SaveFileCodec.SCHEMA_VERSION` from 11 to 12. Update the pins in `test_save_file.gd`, `test_house_session.gd`, `test_crafting.gd`, `test_hills_gathering.gd` and `test_app_launch.gd` (`== 12`, encoded `12.0`). The existing "schema − 1 is refused" tests now cover v11.

## 7. MCP harness additions (test-only)

- [ ] `tests/native_tour/seed_save.gd`: with `TOUR_YEN=1`, seed the following, through the real `GameSession`, `SessionStateValidator` and `SaveRepository` as today:
  - day 31 (31 March, a market day) at day start;
  - 31 sunny `weather_history` entries;
  - `money` 1000000;
  - `turnip` ×2 in the bag;
  - `intro_acknowledged` true.
- [ ] `tests/native_tour/mcp_acceptance_driver.gd`: add four presentation-only buttons beside `EnglishUI`:
  - `ChineseUI` and `JapaneseUI` (`TranslationServer.set_locale`);
  - `SmallWindow`, which toggles the window between 1920×1080 and 960×540;
  - `KumoMart`, which taps `toggle_kumo_mart`.

  Update the header comment. Nothing else in the driver changes.

## 8. Docs

- [ ] `CLAUDE.md`: replace every G amount with yen: the ¥20,000 Efficient Can, the ¥1,000 `DELIVERY_FEE`, the crop price lines, the 5-Turnip/¥17,500 route, the ¥10,500 first shipment, ¥32,500 Heart. Add one Architecture bullet: "`scripts/ui/money_text.gd` (`MoneyText`, HPA-955) draws every amount ("¥15,000", the same in all three languages); views never format money by hand", and note schema 12 in the persistence bullet.
- [ ] `README.md`: replace the G amounts at lines 184–200 and 277–278 with yen.

## 9. Gates

- [ ] Run `./tools/verify-clean.sh` on committed HEAD: GUT, the four headless smokes and the audio check.
- [ ] Run the GdUnit4 lane and the godot-e2e lane locally as in CLAUDE.md "Release gates", and confirm CI is green on the pushed head.
- [ ] Run the macOS export and the export pack smoke as in CLAUDE.md.

## E2E acceptance criteria (MCP)

Every check below is automated and runs through MCP on **macOS only**. The change is shared logic, with nothing platform-specific. Launch `tests/native_tour/mcp_acceptance_driver.tscn` through the Godot MCP runtime bridge. Drive it only with the driver's buttons, which send real Input actions; capture the rendered viewport through the bridge. Save the evidence in `test_output/mcp_acceptance/hpa-955/` and attach it to the PR; do not commit it. If the bridge cannot connect, mark the MCP criteria unverified in the PR. Do not substitute CI or shell output for them.

1. **New run starts in yen.** New Game, `SkipIntro`, `DismissTutorial`, `ClockOff`. The HUD wallet reads **¥15,000**. Capture it at 1920×1080.
2. **Large balance, HUD parity.** Run `seed_save.gd` headless with `TOUR_YEN=1` and `PHOENIX_SAVE_PATH` set to the driver's playtest save. Then Continue.
   - Capture the HUD at 1920×1080 in each of `EnglishUI`, `ChineseUI` and `JapaneseUI`. Press `SmallWindow` and capture the three locales again at 960×540. Then press `SmallWindow` again to return to 1920×1080, and `EnglishUI`. That makes six captures, and steps 3–6 run at 1920×1080 in English unless a step names a locale.
   - Compare each with Yen.png and the HTML study (`stages/1-hud.html`, Y toggles the balance). Check that the coin is followed by **¥1,000,000** with separators, that the text does not clip, and that the Bag pill (stacks used / 40) and the market countdown ("today …") stay fully visible.
   - The overall HUD layout is expected to differ, because HPA-1113 owns it.
3. **Buy debits in yen.** `WalkFarmTruck`, `Interact`, `Enter` (drive to town). Then `WalkShop`, `Interact`.
   - Capture the Seed Shop rows and header in all three locales.
   - Then `Enter` buys one Turnip seed. The wallet reads **¥998,000**: a debit of exactly ¥2,000.
   - `Cancel` closes the shop. `KumoMart` opens Kumo Mart: capture the wallet and tiles. `Enter` opens the selected tile's order sheet: capture the receipt (item, delivery fee and total in yen). `Cancel` backs out of the sheet, and `KumoMart` closes the app.
4. **Ship shows the pending payout.** `WalkTownTruck`, `Interact`, `Enter` (drive home). Then `WalkBin`, `Interact`, `Max`, `Enter`, which ships Turnip ×2.
   - The action read **"Ship 2 · ¥7,000"** before Enter. Afterwards the HUD bin pill reads **"+¥7,000 tomorrow"**. Capture both and compare the pill with Yen.png.
5. **Workbench and warehouse card.** `WalkWorkbench`, `Interact`: capture the header money and the "Sells for ¥…" rows. `Cancel`. Then `Bag`, `TabRight`: capture the warehouse upgrade card's **¥20,000** chip. `Cancel`.
6. **Sleep credits next morning.** `WalkHouseDoor`, `Interact`, `WalkBed`, `Interact`, `Enter`.
   - The month report shows shipped **¥7,000** and final money **¥1,005,000**. Capture it in English and Japanese, then `Enter`.
   - The morning summary's Bank card shows **Turnip ×2 · ¥7,000** and **¥1,005,000**. Capture it in English, Chinese and Japanese.
   - After dismissing it, the HUD wallet reads ¥1,005,000 and the bin pill is hidden.
7. **Automated lanes, already in the PR.**
   - The godot-e2e scenarios `test_day_one_town_trip_farming_loop_and_sleep` and `test_shop_purchase_updates_money` debit in yen with real input. `test_kumo_komatsuna_order_survives_continue_and_ships_for_2600_yen` orders, ships and credits next morning with real input. `test_new_game_reaches_world` reads ¥15,000.
   - The step 5 fit test proves every money surface fits in all three locales.
   - The step 4 guard proves no G is left.

## Acceptance traceability

| Ticket acceptance | Covered by |
| --- | --- |
| No G money label anywhere, in all three languages | step 4 guard test; MCP captures 1–6 |
| Wider labels fit everywhere money shows, ¥1,000,000 in all three languages | step 5 fit test; MCP 2, 3, 6 |
| MCP: start a run, buy seeds, ship a crop and sleep; debit, pending and credit in yen | MCP 1, 3, 4, 6; the godot-e2e scenarios in MCP 7 |
| Large-balance HUD versus Yen.png and the HTML study at 1920×1080 and 960×540; bag and market visible | MCP 2, 4 |
| Both route tests keep their routes, amounts × 100 | step 2 |
| GUT suite and headless smokes pass | step 9 |
| The PR shows screenshots of those screens | MCP evidence attached to the PR |
| Save schema +1, old saves refused | step 6 |
