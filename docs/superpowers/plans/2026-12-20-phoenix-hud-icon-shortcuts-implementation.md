# HPA-1113: Farm HUD and phone home with shared icon shortcuts (implementation plan)

**Linear:** [HPA-1113: Simplify the farm HUD and phone home with shared icon shortcuts](https://linear.app/cwchanap/issue/HPA-1113/simplify-the-farm-hud-and-phone-home-with-shared-icon-shortcuts)
**Spec:** [2026-12-20-phoenix-hud-icon-shortcuts-design.md](../specs/2026-12-20-phoenix-hud-icon-shortcuts-design.md)
**Baseline:** main `d0336753034640a58509a1eb9cc0fd84fc6b912e`
**Branch:** `jack65786656/hpa-1113-simplify-the-farm-hud-and-phone-home`
**Scope:** one PR. It rebuilds two views (`HudChrome`, `PausePanel`), adds one small table file, changes the `GameHud` routing and one `WorldShell` hookup, and updates the tests and harness.

Work test-first in the order below. Run GUT the way CLAUDE.md "Headless workflow" says, with `HOME` set to a temp directory. Every step leaves the full suite green.

## 0. Precondition

- [ ] HPA-1115 is merged. Its three icons are on main with `.import` and `.dvc` sidecars, and `dvc checkout` restores them.
- [ ] Note their real paths. This plan assumes `assets/ui/icons/phone.png`, `cycle.png` and `play.png`. If they differ, change only the preload constants named below.
- [ ] Rebase the branch on that main before step 1.

## 1. `AppShortcuts` table and tile (test first)

- [ ] Add `tests/unit/test_app_shortcuts.gd`. It pins:
  - the table order and each entry's `key` and `action`, as in the spec table;
  - that every `action` exists in `InputMap`;
  - the HUD subset: Bag, Almanac, Calendar, Kumo Mart, Decorate (house only) and Phone;
  - the phone subset and its 3×2 order: Bag, Almanac, Calendar / Kumo Mart, Controls, Settings;
  - for `tile()`: a `Button` named `<Id>Shortcut`, with `focus_mode == FOCUS_NONE`, `tooltip_text` set to the caption, a keycap badge whose label does not auto-translate, and the icon at two thirds of the tile size.
- [ ] Add `scripts/ui/app_shortcuts.gd` (`class_name AppShortcuts extends RefCounted`). It has:
  - `const APPS: Array[Dictionary]`, with the fields `id`, `caption`, `key`, `action`, `icon`, `hue`, `hud`, `phone` and `house_only`;
  - `static func hud_entries()` and `static func phone_entries()`;
  - `static func tile(entry, size: int, hue: Color, badge_top: bool) -> Button`.
- [ ] Add `UiStyle.CREAM` (`#fff2df`), `UiStyle.BADGE` (`#412444`) and `UiStyle.badge_keycap(key)`: 36 px tall, radius 12, plum fill, 3 px white border, 18 px white label, not translated.
- [ ] In `project.godot`, add the input action `toggle_controls` with one key event, `/` (keycode Slash), next to `toggle_kumo_mart`.

## 2. One input route in `GameHud` (test first)

- [ ] In `tests/integration/test_gameplay_shell.gd`, add tests that:
  - press each HUD tile once and see exactly its app open and the world gate close; press it again from the app (by key) and see the app close;
  - check that a click on the Phone tile opens Pause;
  - check that the Decorate tile emits `decorate_requested` and, in a `WorldShell` fixture inside the house, opens decorate mode, while on the farm the tile is hidden;
  - press `toggle_bag`, `toggle_almanac`, `toggle_calendar` and `toggle_kumo_mart` and see the same behaviour as before, from the world and from Pause (keep the existing tests; they must still pass unchanged).
- [ ] In `game_hud.gd`:
  - Add `signal decorate_requested` and `func _toggle_app(id: StringName)`, routed as the spec says.
  - Replace the four copied toggle blocks in `_unhandled_input` with one loop over the `AppShortcuts` entries whose action is a `toggle_*` app action. Keep the Esc branch as it is.
  - Connect `_chrome.app_requested` and `_pause_panel.app_requested` to `_toggle_app`. Remove the five old pause app connections.
- [ ] In `world_shell.gd`, connect `hud.decorate_requested` to `open_decorate()` where the other HUD signals are wired. `open_decorate()` stays the one place that checks for the house map.

## 3. HUD rebuild (`HudChrome`)

- [ ] Update the HUD tests in `test_gameplay_shell.gd` first, to the new node paths and rules:
  - `ClockCard`: `Row/Date/Day`, `Row/Date/Season`, the `Weather` icon texture (sun or rain), `Fieldwork` as `HudChrome.Bar`, and `tooltip_text` equal to "Sunny · Fieldwork until 22:00" (and "Rainy · …").
  - `Wallet/Money/Value` reads "¥15,000". `Wallet/Bag/Value` reads "1 / 40" and turns `UiStyle.BAD` at 40 stacks. `Wallet/Market/Value` reads "30d", "1d" or "Today", with the sun chip on market day, and its `tooltip_text` is the "Market · …" line. `Wallet/Bin` is visible only with a pending sellable shipment and reads "+¥7,000".
  - `SeedCard` is a `Button` whose press advances to the next held seed once. `SeedCard/Row/Info/Name` reads "Turnip" and `…/Count` reads "×3". The card has a `2` keycap and the cycle icon.
  - `Shortcuts` holds the HUD tiles in table order. `DecorateShortcut` is visible only in the house.
  - Replace the existing `TopRight`/`SubInfo` paths (lines ~729–767), the `SeedCard/Row/Tile/Badge/Count` and `Info/Name` paths (~200), the `ClockCard/Surface/Body…` paths (~799–828) and the seed-card signal test (~3213).
  - Keep the existing ¥1,000,000 HUD containment test (~761), retargeted: the wallet strip and clock card stay on screen and apart, and the Bag and Market segments are visible, in all three locales.
  - Add one geometry test at 1920×1080 that checks the spec's places and sizes within ±2 px: `ClockCard` (32, 28, 453×104), `Stamina` (32, 148, 384×52), `Wallet` 68 px tall pinned 32/28 from the top right, `SeedCard` 96 px tall pinned 32/28 from the bottom left, and `Shortcuts` tiles 96 px with 16 px gaps pinned 38/33 from the bottom right.
- [ ] Rebuild `scripts/ui/hud_chrome.gd`:
  - Change `_build_clock_card()`, `_build_stamina()` and `_build_seed_card()`. Replace `_build_top_right()` with `_build_wallet()` and `_build_keys()` with `_build_shortcuts()`. `render()` updates the fields above.
  - Delete `KEY_PILLS`, `SEED_COLORS`, the dots, the weather chip, the fieldwork label and the MARKET tag.
  - Add `signal app_requested(id: StringName)`. Keep `seed_card_pressed`, `show_prompt`/`hide_prompt`, `prompt_text()`, `prompt_icon()`, `bag_meter_text()`, `MARGIN`, `PROMPT_LIFT`, `POINTER_SIZE` and `Bar`.
  - The cycle icon is a preload constant, `CYCLE_ICON`, pointing at the HPA-1115 file.
- [ ] Update `tests/integration/test_decorate_mode.gd` (~685–695): `HudRoot/Chrome/Shortcuts/DecorateShortcut` is visible in the house and hidden outside.
- [ ] Update the e2e paths: `DAY` in `tests/e2e/app_launch_test.gd` and `tests/e2e/world_readability_test.gd` becomes `…/Chrome/ClockCard/Row/Date/Day`; the money and seed count paths in `app_launch_test.gd` (~128–135) become `Wallet/Money/Value` and `SeedCard/Row/Info/Count`.

## 4. Phone rebuild (`PausePanel`, `PhoneFrame`, `UiStyle`)

- [ ] Update `tests/integration/test_phone_surfaces.gd` first:
  - The tile badge map (~430) becomes the six-tile grid: `BagShortcut` I, `AlmanacShortcut` B, `CalendarShortcut` C, `KumoMartShortcut` K, `ControlsShortcut` ?, `SettingsShortcut` O, in two rows of three, inside the phone.
  - The Controls card tests (~469–496): `ControlsCard` is hidden on open and shown after `show_controls()`. It has four rows with the spec's captions, keys and hover hints, and it fits inside the phone in all three locales.
  - The resume tests (~570–583, ~1768): the `Resume` button reads "Resume" with the play icon on the grid, and "Back" with the mirrored icon in Controls. Back returns to the grid and does not emit `resume_requested`; Resume emits it.
  - The day/weather seam (~416, and `test_gameplay_shell.gd` ~4351–4357) still reads "Wed 3 Mar · Sunny" and "Thu 4 Mar · Rainy".
  - Add an input test: with Pause visible, a `/` key event and a Shift+`/` key event each toggle Controls. Esc in Controls shows the grid and leaves Pause open; the next Esc closes Pause. `open_pause()` after leaving from Controls opens on the grid. `O` still opens Settings, and Esc from Settings returns to the grid.
- [ ] Add `PhoneFrame.set_status_paused(paused: bool)`, which hides `_status_time` and shows a two-bar pause mark (two 7×20 rounded bars, 6 px apart).
- [ ] In `UiStyle.primary_action_pill()` and `primary_action()`, add an optional `icon: Texture2D = null` drawn before the caption, and a `flip_icon` setter used for Back. Existing callers pass nothing and do not change.
- [ ] Rebuild `scripts/ui/pause_panel.gd`:
  - The lock block, the `AppGrid` from `AppShortcuts.phone_entries()` and the `ControlsCard` view, as the spec says. Delete `_app_tile`, `_click_area`, `_control_row` and the old `_controls_card`.
  - Signals: `app_requested(id)` and `resume_requested`.
  - Add `show_controls()`, `show_home()` and `is_showing_controls()`. `_input` handles `toggle_controls` and, in Controls, `ui_cancel`, and marks both handled. `open_settings` handling stays.
  - `PLAY_ICON` is a preload constant pointing at the HPA-1115 file.
- [ ] In `GameHud.open_pause()`, call `_pause_panel.show_home()` before showing the panel.

## 5. Copy

- [ ] In `assets/i18n/strings.csv`, add the eight new rows from the spec with zh_TW (Taiwan wording) and ja:

  | en | zh_TW | ja |
  | --- | --- | --- |
  | Controls | 操作說明 | 操作方法 |
  | Move & face | 移動與面向 | 移動・向き |
  | Work (hold) | 工作（長按） | 作業（長押し） |
  | Interact | 互動 | 調べる |
  | Resume | 繼續 | 再開 |
  | Back | 返回 | 戻る |
  | Cycle through seeds in your bag. | 依序切換背包裡的種子。 | かばんの種を順に切り替える。 |
  | %dd | %d天 | %d日 |

- [ ] Grep for "CONTROLS", "Back to the game", "Paused", "%s seeds" and "switch" across `scripts/` and `tests/`. Delete each row nothing references any more.
- [ ] Run `godot --headless --path . --import` with `HOME` set to a temp directory. Commit only `strings.csv`. `tests/unit/test_localisation.gd` must pass.

## 6. MCP harness additions (test-only)

- [ ] `tests/native_tour/mcp_acceptance_driver.gd`: add three key buttons next to `Bag`/`Calendar`/`KumoMart`. Each taps a real Input action like the others:
  - `Almanac` taps `toggle_almanac`;
  - `Controls` taps `toggle_controls`;
  - `Settings` taps `open_settings`.

  Add `ClockOn`, the presentation-only twin of `ClockOff`, which sets `clock_running` back to true.

  Add one read-only button, `HudState`. It writes these HUD and Pause values to the action log:
  - the clock text, each `Wallet` segment's text and visibility, and the active seed name and count;
  - which app panels are visible, and `PausePanel.is_showing_controls()`;
  - the translated hover text (`tr()` of `tooltip_text`) of `ClockCard`, `Market`, `Bin` and every visible shortcut tile;
  - the session `time_minutes` and the player's `global_position`.

  Update the header comment.
- [ ] Extend `tests/integration/test_mcp_acceptance_driver.gd` to cover the five new buttons, the same way it covers `KumoMart`.
- [ ] `tests/native_tour/seed_save.gd`: add a `TOUR_HUD=1` fixture, seeded through the real `GameSession`, `SessionStateValidator` and `SaveRepository` like the others:
  - day 31 (31 March, a market day) at 19:30, rainy weather and 31 `weather_history` entries;
  - 3 stamina (low) and `intro_acknowledged` true;
  - a bag of exactly 40 stacks (full) that holds Turnip and Potato seeds, so `2` has somewhere to go;
  - a `pending_shipment` of Turnip ×2.

  Document it in the file header.

## 7. Docs

- [ ] `CLAUDE.md`, in the same commit as the code:
  - **Runtime section:** `?` and `/` open Controls from the phone; HUD icons can be clicked.
  - **HPA-681 HUD bullet:** the clock card, wallet strip, seed card and `Shortcuts` tiles replace the pills and `KEY_PILLS`.
  - **HPA-682 menus bullet:** the phone home's 3×2 grid, Controls view and Resume/Back.
  - **HPA-1275 decorate bullet:** "the F Decorate key pill" becomes "the house-only Decorate shortcut tile".
  - **New bullet:** `AppShortcuts` is the one shortcut table and tile, and `_toggle_app()` is the one route for clicks and keys.
- [ ] `README.md`: update the controls list if it names the old key pills or the CONTROLS card.

## 8. Gates

- [ ] Run `./tools/verify-clean.sh` on committed HEAD: GUT, the four headless smokes and the audio check.
- [ ] Run the GdUnit4 lane and the godot-e2e lane locally as in CLAUDE.md "Release gates". Confirm CI is green on the pushed head.
- [ ] Run the macOS export and the export pack smoke as in CLAUDE.md.

## E2E acceptance criteria (MCP)

Every check runs through MCP on **macOS only**; the change is shared UI with nothing platform-specific. Launch `tests/native_tour/mcp_acceptance_driver.tscn` through the Godot MCP runtime bridge and capture the rendered viewport through the bridge.

- **Keys:** use only the driver's buttons, which send real Input actions.
- **Clicks:** press the HUD and phone `Button`s directly by node path through the bridge. The `SeedCard`, the `*Shortcut` tiles and `Resume` are all BaseButtons.
- **Evidence:** save it in `test_output/mcp_acceptance/hpa-1113/` and attach it to the PR; do not commit it.
- **If the bridge cannot connect,** mark the MCP criteria unverified in the PR. Do not substitute CI or shell output for them.

**Before every language capture,** press the target language button and read the language log back through the bridge. Its locale must match and its caption must come from the visible surface; otherwise the step fails and nothing is captured (the HPA-955 rule).

**Parity targets:** `hud.png`, `phone.png` and `help.png` from the ticket, and `Phoenix.html` (Esc switches views). For each capture, compare:
- the layout, spacing and the spec's places and sizes;
- icon and key badge placement: bottom right on the HUD, top right on the phone;
- contrast, and that captions are readable and do not clip.

Expected differences: the money reads in yen (HPA-955), and the strip shows the real days to market.

**Launch A: new run (tips, parity, input)**

1. Make sure no file is at the driver's playtest save path. Launch the driver, press `Enter` on the title (New Game), then `SkipIntro`, `ClockOff` and `EnglishUI`.
2. **Tips stay usable.** With the first tip visible, capture the HUD. The tip card must not overlap the wallet strip or the shortcuts, and its dismiss control must be visible. Press `DismissTutorial`; `HudState` shows the tip is gone.
3. **HUD parity.** Capture the HUD at 1920×1080 in `EnglishUI`, `ChineseUI` and `JapaneseUI`. Press `SmallWindow` and capture the three again at 960×540. Press `SmallWindow` and `EnglishUI` to return. Compare with `hud.png`. The bridge cannot hover, so after each language capture press `HudState`: every shortcut's hover name and the clock card's hover line must be in that locale and match `strings.csv`.
4. **Phone and Controls parity.** Press `Cancel` (Esc): Pause opens on the grid. Capture it in the three locales at both sizes and compare with `phone.png`. Press `Controls`: the Controls view shows with Back. Capture it the same way and compare with `help.png`.
5. **Esc backs out one level.** In Controls, press `Cancel`. `HudState` shows Pause visible with Controls off. Press `Cancel` again: Pause is closed and the world is live. Then click `ControlsShortcut` from a fresh Pause, click `Resume` (it reads Back) and see the grid; click `Resume` again and the game resumes.
6. **Settings and app shortcuts from the grid.** Open Pause, press `Settings`: Settings shows. `Cancel` returns to the grid. Click `SettingsShortcut`, then `Cancel`. From the grid press `Bag`, `Almanac`, `Calendar` and `KumoMart` in turn (`Cancel` after each). Each time `HudState` shows exactly that app open.
7. **HUD clicks and keys, one action per input.** From the live world:
   - Click each of `BagShortcut`, `AlmanacShortcut`, `CalendarShortcut`, `KumoMartShortcut` and `PhoneShortcut` once. `HudState` shows exactly that app (or Pause) open; `Cancel` closes it.
   - Press `Bag`, `Almanac`, `Calendar` and `KumoMart` and check the same.
   - Press `SpaceKey` right after a click-and-close. It must not reopen anything; the HUD stays as it was.
8. **Clock and movement stop in the phone.**
   - Press `ClockOn` and read `HudState` twice, 3 s apart: `time_minutes` rises.
   - Open Pause with `Cancel`. Read `HudState`, press `Up` three times, wait 3 s and read again: `time_minutes` and `global_position` do not change.
   - `Cancel`, wait 3 s and read again: the time rises again.
   - Press `ClockOff` to stop the clock for the rest of the run.
9. **Decorate only in the house.** `HudState` shows no `DecorateShortcut` on the farm. Press `WalkHouseDoor` and `Interact`: `DecorateShortcut` shows. Click it: decorate mode opens. `Cancel` closes it. Capture the house HUD. Stop the driver.

**Launch B: HUD states (`TOUR_HUD=1`)**

1. Run `seed_save.gd` headless with `TOUR_HUD=1` and `PHOENIX_SAVE_PATH` set to the driver's playtest save, then relaunch. Press `Enter` (Continue), `DismissTutorial` if a tip shows, then `ClockOff`.
2. **All warning states at once.** Capture the HUD at 1920×1080 and 960×540 in all three locales. Check each:
   - **Rain:** the clock card shows the rain icon, and `HudState` gives its hover as "Rainy · Fieldwork until 22:00".
   - **Late fieldwork:** the bar is amber and almost full.
   - **Low stamina:** the pill is red.
   - **Full bag:** "40 / 40" in red.
   - **Market day:** "Today" on the sun chip, and `HudState` gives the full market line as its hover.
   - **Pending payout:** the Bin segment reads "+¥7,000".

   The strip stays on one line, does not clip and stays clear of the clock card.
3. **Seed cycle, one per input.** Click `SeedCard` once: `HudState` shows the seed went from Turnip to Potato, with the right count. Press `Seed` once: it goes back to Turnip. Capture both.
4. **Payout clears after settlement.** Press `WalkHouseDoor`, `Interact`, `WalkBed`, `Interact` and `Enter` (sleep). Dismiss the month report and morning summary with `Enter`. `HudState` shows the Bin segment hidden and the money up by ¥7,000. Capture the HUD.

**Automated lanes, already in the PR**

- The GUT tests from steps 1–4 cover:
  - the table and tiles;
  - the click and key routes;
  - the HUD and phone geometry and states;
  - `/` and Shift+`/`;
  - Esc one level at a time;
  - fitting in all three locales.
- The godot-e2e scenarios read the new HUD paths with real input.

## Acceptance traceability

| Ticket acceptance | Covered by |
| --- | --- |
| Compare HUD, phone and Controls with the mockup at 1920×1080 and 960×540: layout, spacing, icons, keys, contrast, readable captions in en/zh_TW/ja | MCP A3, A4, B2; step 3 geometry test; step 4 fit test |
| Hide optional tips for parity; tips and target prompts stay usable | MCP A2; existing tip and prompt tests stay green |
| Clicks and keys change the seed and open each shortcut; one action per input; correct crop and count; Decorate only in the house | MCP A7, A9, B3; step 2 tests |
| Movement and time stop in the phone and resume on exit | MCP A8; existing modal-gate tests |
| Controls → Back → Resume, Settings and app shortcuts from the grid; Esc backs out one level | MCP A5, A6; step 4 input test |
| Rain, late fieldwork, low stamina, full bag, market day, pending payout; payout clears after settlement | MCP B2, B4; step 3 state tests |
| Godot regression tests pass; parity screenshots in the PR | step 8; MCP evidence attached to the PR |
