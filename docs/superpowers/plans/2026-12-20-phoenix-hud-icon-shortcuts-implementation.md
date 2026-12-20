# HPA-1113: Farm HUD and phone home with shared icon shortcuts (implementation plan)

**Linear:** [HPA-1113: Simplify the farm HUD and phone home with shared icon shortcuts](https://linear.app/cwchanap/issue/HPA-1113/simplify-the-farm-hud-and-phone-home-with-shared-icon-shortcuts)
**Spec:** [2026-12-20-phoenix-hud-icon-shortcuts-design.md](../specs/2026-12-20-phoenix-hud-icon-shortcuts-design.md)
**Baseline:** main `d0336753034640a58509a1eb9cc0fd84fc6b912e`
**Branch:** `jack65786656/hpa-1113-simplify-the-farm-hud-and-phone-home`
**Scope:** one PR. It rebuilds two views (`HudChrome`, `PausePanel`), adds one small table file, changes the `GameHud` routing and one `WorldShell` hookup, and updates the tests and harness.
**Related:** HPA-955 owns yen formatting, so the wallet and the payout both use `MoneyText`. HPA-957 owns Messages (J), so this PR ships the six apps shown. The app interiors keep their HPA-844 and HPA-1337 behavior.

Work test-first in the order below. Run GUT the way CLAUDE.md "Headless workflow" says, with `HOME` set to a temp directory. Every step leaves the full suite green: the copy lands before the three-locale fit tests that measure it, the HUD route lands with the HUD, the Pause route lands with the phone, and dead copy goes last.

## 0. Precondition

- [ ] HPA-1115 is merged. Its three icons are on main with `.import` and `.dvc` sidecars, and `dvc checkout` restores them.
- [ ] Note their real paths. This plan assumes `assets/ui/icons/phone.png`, `cycle.png` and `play.png`. If they differ, change only the preload constants named below.
- [ ] Rebase the branch on that main before step 1.

## 1. Table, tokens, input action and new copy (test first)

- [ ] Add `tests/unit/test_app_shortcuts.gd`. It pins:
  - the table order and each entry's `key` and `action`, as in the spec table, and that every `action` exists in `InputMap`;
  - `hud_entries()`: Bag, Almanac, Calendar, Kumo Mart, Decorate (house only) and Phone;
  - `phone_entries()` in its 3×2 order: Bag, Almanac, Calendar / Kumo Mart, Controls, Settings;
  - `global_toggle_entries()`: exactly Bag, Almanac, Calendar and Kumo Mart. Controls and Decorate are not in it.
  - for `tile(entry, size, hue, badge_top)`:
    - it returns a `Button` named after the English caption without spaces plus `Shortcut` (`KumoMartShortcut`, `PhoneShortcut`), with `focus_mode == FOCUS_NONE` and `tooltip_text` set to the caption;
    - the badge is a `badge_keycap` at the top right when `badge_top` is true and the bottom right when it is false;
    - the icon is two thirds of the tile size.
- [ ] Add `scripts/ui/app_shortcuts.gd` (`class_name AppShortcuts extends RefCounted`):
  - `const APPS: Array[Dictionary]` with `id`, `caption`, `key`, `action`, `icon`, `hue`, `hud`, `phone` and `house_only`;
  - `hud_entries()`, `phone_entries()`, and `global_toggle_entries()` (the entries with both `hud` and `phone`). Nothing matches on the `toggle_` prefix.
  - `tile()`, built on the existing `UiStyle.hit_button()`. Its `PHONE_ICON` preload points at the HPA-1115 file.
- [ ] Add to `UiStyle`:
  - the tokens `CREAM` (`#fff2df`) and `BADGE` (`#412444`);
  - `badge_keycap(key)`: 36 px tall, radius 12, plum fill, 3 px white border, an 18 px white label that does not auto-translate.

  Add `UiStyle.badge_keycap(key)` to `_every_keycap()` in `tests/unit/test_ui_keycaps.gd`.
- [ ] In `project.godot`, add `toggle_controls` after `toggle_kumo_mart`, with one `InputEventKey` on `physical_keycode` 47 (`/`) and `keycode` 0, matching every other custom action. In `test_app_shortcuts.gd`, check that a `/` press and a Shift+`/` press both match `toggle_controls`, and that the binding uses `physical_keycode`.
- [ ] In `assets/i18n/strings.csv`, **add** the eight new rows (Taiwan wording for zh_TW). The old rows stay until step 4, because today's views still use them.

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

- [ ] In `tests/unit/test_localisation.gd` `_rules_strings()`, add every `AppShortcuts.APPS` caption. Run `godot --headless --path . --import` with `HOME` set to a temp directory. Commit only `strings.csv`.

Nothing uses the table yet, so the suite stays green.

## 2. HUD rebuild and the one input route (`HudChrome`, `GameHud`, `WorldShell`)

- [ ] Write the HUD tests first in `tests/integration/test_gameplay_shell.gd`. Each item below replaces the test that pins today's layout.
  - **`ClockCard`:**
    - `Row/Date/Day` and `Row/Date/Season`;
    - the `Weather` icon texture, sun or rain;
    - `Fieldwork` as a `HudChrome.Bar`;
    - the clock at `Row/Clock`, replacing `ClockCard/Surface/Body/Row/Clock` at ~5725;
    - `ClockCard.tooltip_text` reads "Sunny · Fieldwork until 22:00" (and "Rainy · …"), with `mouse_filter == MOUSE_FILTER_PASS`.
  - **`Stamina`:** keeps `Stamina/Row/Numbers/Value` ("20") and its "/ 20" label, so ~802 and ~817 stay as they are.
  - **`Wallet`:**
    - `Wallet/Money/Value` reads "¥15,000" and goes through `MoneyText.yen()`; no hand-built amounts.
    - `Wallet/Bag/Value` reads "1 / 40" and turns `UiStyle.BAD` at 40 stacks.
    - `Wallet/Market/Value` reads "30d", "1d" or "Today", with the sun chip on market day. The `Wallet/Market` segment (not the label) carries the "Market · …" `tooltip_text` and `MOUSE_FILTER_PASS`.
    - `Wallet/Bin` is visible only with a pending sellable shipment, reads "+¥7,000" through `MoneyText.gain()`, and carries "Bin · tomorrow".
  - **`SeedCard`:**
    - It is a `Button` with `focus_mode == FOCUS_NONE`.
    - `SeedCard/Row/Info/Name` reads "Turnip" and `…/Info/Count` reads "×3".
    - The card has a `2` keycap and the cycle icon.
    - Rewrite the seed-card test at ~3201–3216 to press the button (`pressed.emit()`) instead of emitting a raw `gui_input` event; one press advances one held seed.
  - **`Shortcuts`:** holds the HUD tiles in table order, and `DecorateShortcut` is visible only in the house.
  - **Paths:** replace the `TopRight`/`SubInfo` paths (~729–767), the `SeedCard/Row/Tile/Badge/Count` and `Info/Name` paths (~200), and the `ClockCard/Surface/Body…` paths (~799–828).
  - **Containment:** keep the ¥1,000,000 HUD test (~761), retargeted. It keeps a pending shipment visible, so all four wallet segments show at once: Money "¥1,000,000", Bag, Market and Bin (the payout). The strip and clock card stay on screen and apart, and no segment clips or covers the Bag and Market counters, in all three locales. The new CSV rows exist since step 1, so this measures real CJK text.
  - **Geometry:** add one test at 1920×1080 that checks the spec's places and sizes within ±2 px:
    - `ClockCard` at (32, 28), 453×104;
    - `Stamina` at (32, 148), 384×52;
    - `Wallet` 68 px tall, 32/28 px from the top right;
    - `SeedCard` 96 px tall, 32/28 px from the bottom left;
    - `Shortcuts`: 96 px tiles with 16 px gaps, 38/33 px from the bottom right.
  - **Routing:**
    - Clicking each HUD tile once opens exactly its app and closes the world gate. Pressing its key from the app closes it. `PhoneShortcut` opens Pause.
    - While another blocking modal is up, `_toggle_app(&"phone")` does nothing.
    - `DecorateShortcut` emits `decorate_requested`. In a `WorldShell` fixture inside the house it opens decorate mode.
    - Pressing `toggle_controls` in the live world opens nothing.
    - The existing I/B/C/K key tests, from the world and from Pause, pass unchanged.
- [ ] Rebuild `scripts/ui/hud_chrome.gd`:
  - Change `_build_clock_card()`, `_build_stamina()` and `_build_seed_card()`. The seed card uses `UiStyle.hit_button()`.
  - Replace `_build_top_right()` with `_build_wallet()` and `_build_keys()` with `_build_shortcuts()`. `render()` updates the fields above.
  - Delete `KEY_PILLS`, `SEED_COLORS`, the dots, the weather chip, the fieldwork label and the MARKET tag.
  - Add `signal app_requested(id: StringName)`.
  - Keep `seed_card_pressed`, `show_prompt`/`hide_prompt`, `prompt_text()`, `prompt_icon()`, `bag_meter_text()`, `MARGIN`, `PROMPT_LIFT`, `POINTER_SIZE` and `Bar`.
  - Its `CYCLE_ICON` preload points at the HPA-1115 file.
- [ ] In `scripts/ui/game_hud.gd`:
  - Add `signal decorate_requested` and `_toggle_app(id: StringName)`, routed and guarded as the spec says:
    - `phone` only when `has_blocking_modal()` is false;
    - `settings` through `open_settings()`;
    - `decorate` emits `decorate_requested`;
    - the four apps keep today's open and close rule.

    The `controls` branch comes in step 3. `_pause_panel` is typed, so calling `show_controls()` before that method exists would fail to parse.
  - Replace the four copied toggle blocks in `_unhandled_input` with one loop over `AppShortcuts.global_toggle_entries()`. Keep the Esc branch.
  - Connect `_chrome.app_requested` to `_toggle_app`. The five pause app signals stay wired until step 3.
- [ ] In `scripts/world/world_shell.gd`, connect `hud.decorate_requested` to `open_decorate()` where the other HUD signals are wired.
- [ ] Update the other tests that read the HUD:
  - `tests/integration/test_decorate_mode.gd` (~685–695): `HudRoot/Chrome/Shortcuts/DecorateShortcut` is visible in the house and hidden outside.
  - `tests/e2e/app_launch_test.gd`: `DAY` (line 6) becomes `…/Chrome/ClockCard/Row/Date/Day`; the money and seed-count paths (~128–135) become `Wallet/Money/Value` and `SeedCard/Row/Info/Count`.
  - `tests/e2e/world_readability_test.gd`: `DAY` (line 18), the same way.
  - `tests/e2e/gameplay_day_one_test.gd`:
    - `DAY` (10) and `MONEY` (17) change; `STAMINA` (11) does not;
    - `SEED_COUNT` (19) becomes `SeedCard/Row/Info/Count`;
    - the inline paths at 233, 261, 319, 447, 489 and 1107 change;
    - lines 807 and 809 expect "Turnip" and "Komatsuna";
    - the `SeedCard` click specs at 1184 and 1249 keep their path and now press a `Button`.

## 3. Phone rebuild (`PausePanel`, `PhoneFrame`) and the Pause route

- [ ] Write the phone tests first in `tests/integration/test_phone_surfaces.gd`:
  - **Grid:** the tile badge map (~430) becomes the six-tile grid: `BagShortcut` I, `AlmanacShortcut` B, `CalendarShortcut` C, `KumoMartShortcut` K, `ControlsShortcut` ?, `SettingsShortcut` O. They sit in two rows of three, centred in the screen (equal left and right gaps within ±1 px), inside the phone.
  - **Lock block:** the `PausedTail` check (~417–423) becomes a check that the date line shows the day and weather icon only. The weather icon carries the "Sunny" or "Rainy" `tooltip_text` with `MOUSE_FILTER_PASS`. The day/weather seam (~416) still reads "Wed 3 Mar · Sunny".
  - **Status bar:** the pause mark shows and the status time is hidden, but `status_time_text()` still reads the clock. After `set_screen_backplate()` the pause bars carry the white status tint.
  - **Controls:**
    - The card tests (~469–496): `ControlsCard` is hidden on open and shown after `show_controls()`. It has four rows with the spec's captions and keys. Each row carries its hover hint with `MOUSE_FILTER_PASS`. The card is centred and fits inside the phone in all three locales.
    - Rewrite `test_pause_e_key_help_renders_translated_in_each_locale` (~483–548) to check that the Interact row's visible caption and its hover hint (`tr()` of `tooltip_text`) are translated in each locale. The long copy is no longer a visible label.
  - **Action button:**
    - The resume tests (~570–583, ~1768–1880): `Resume` reads "Resume" with the play icon on the grid, and "Back" with the mirrored icon in Controls. Its `Pill` and `Text` children keep `UiStyle.primary_action_text()` working.
    - Back returns to the grid without emitting `resume_requested`; Resume emits it. The button has `focus_mode == FOCUS_NONE`.
  - **Input:**
    - With Pause visible, a `/` event and a Shift+`/` event each toggle Controls.
    - Esc in Controls shows the grid and leaves Pause open; the next Esc closes Pause.
    - `open_pause()` after leaving from Controls opens on the grid.
    - `O` still opens Settings, and Esc from Settings returns to the grid.
- [ ] In `tests/integration/test_gameplay_shell.gd`, change `BagTile`, `SettingsTile` and `CalendarTile` (~4279–4307) to `BagShortcut`, `SettingsShortcut` and `CalendarShortcut`. The day/weather seam (~4351–4357) still reads "Thu 4 Mar · Sunny" and "Thu 4 Mar · Rainy".
- [ ] Add `PhoneFrame.set_status_paused(paused: bool)`: two 7×20 rounded bars, 6 px apart.
  - It only toggles `_status_time.visible` and keeps its text.
  - `set_status_tint()` also tints the two bars.
- [ ] Rebuild `scripts/ui/pause_panel.gd`:
  - **Parts:** the lock block, the `AppGrid` from `AppShortcuts.phone_entries()` (badges on top), and the `ControlsCard` view, both centred with `SIZE_SHRINK_CENTER`.
  - **Resume/Back button:** build it from `UiStyle.gradient_surface()`, `UiStyle.translucent_keycap()` and `UiStyle.hit_button(pill, Vector2(414, 78))`. Keep the `Pill` and `Text` names, and hold `_action_icon` and `_action_label`. `UiStyle.primary_action()` and `primary_action_pill()` stay as they are.
  - **Delete:** `_app_tile`, `_click_area`, `_control_row`, the old `_controls_card`, `_paused_tail` and the `_weather` label.
  - **Signals:** `app_requested(id)` and `resume_requested`.
  - **View methods:** add `show_controls()`, `show_home()` and `is_showing_controls()`.
  - **Input:** `_input` handles `toggle_controls` and, in Controls, `ui_cancel`, and marks both handled. Its `open_settings` handling stays.
  - **Icon:** the `PLAY_ICON` preload points at the HPA-1115 file.
- [ ] In `game_hud.gd`:
  - Add the `controls` branch to `_toggle_app`: `_pause_panel.show_controls()`, only while `_pause_panel.visible`.
  - Replace the five pause app connections with `_pause_panel.app_requested` → `_toggle_app`.
  - `open_pause()` calls `_pause_panel.show_home()` before showing the panel.
- [ ] In `tests/native_tour/mcp_acceptance_driver.gd`, change `_panel_caption()` for Pause (~894). It must stop reading `_paused_tail` and `_weather`. It now reads the visible labels: the Controls title in Controls, otherwise the `_action_label` and `_day`.
- [ ] In `tests/integration/test_mcp_acceptance_driver.gd`, add a Pause locale check beside the Bag, Calendar and Kumo Mart checks (~1022–1097). It covers the grid and the Controls view.

## 4. Dead copy

- [ ] Grep `scripts/` and `tests/` for "CONTROLS", "Back to the game", "Paused", "%s seeds", "switch" and "MARKET". Delete each row from `strings.csv` that nothing references any more. Run the import again; `tests/unit/test_localisation.gd` must pass.

## 5. MCP harness additions (test-only)

- [ ] `tests/native_tour/mcp_acceptance_driver.gd`: add three key buttons next to `Bag`/`Calendar`/`KumoMart`. Each taps a real Input action like the others:
  - `Almanac` taps `toggle_almanac`;
  - `Controls` taps `toggle_controls`;
  - `Settings` taps `open_settings`.

  Add `ClockOn`, the presentation-only twin of `ClockOff`, which sets `clock_running` back to true.

  Add one read-only button, `HudState`. It writes these HUD and Pause values to the action log:
  - the clock text, each `Wallet` segment's text and visibility, and the active seed name and count;
  - which app panels are visible, and `PausePanel.is_showing_controls()`;
  - the translated hover text (`tr()` of `tooltip_text`) of `ClockCard`, `Wallet/Market`, `Wallet/Bin` and every visible shortcut tile;
  - the session `time_minutes` and the player's `global_position`.

  Update the header comment.
- [ ] Extend `tests/integration/test_mcp_acceptance_driver.gd` to cover the five new buttons, the same way it covers `KumoMart`.
- [ ] `tests/native_tour/seed_save.gd`: add a `TOUR_HUD=1` fixture, seeded through the real `GameSession`, `SessionStateValidator` and `SaveRepository` like the others:
  - day 31 (31 March, a market day) at 19:30, rainy weather and 31 `weather_history` entries;
  - money ¥1,000,000, so the widest wallet balance and the pending payout show together (the HPA-955 `Yen.png` state);
  - 3 stamina (low) and `intro_acknowledged` true;
  - a bag of exactly 40 stacks (full) that holds Turnip and Potato seeds, so `2` has somewhere to go;
  - a `pending_shipment` of Turnip ×2.

  Document it in the file header.

## 6. Docs

- [ ] `CLAUDE.md`, in the same commit as the code:
  - **Runtime section:** `?` and `/` open Controls from the phone; HUD icons can be clicked.
  - **HPA-681 HUD bullet:** the clock card, wallet strip, seed card and `Shortcuts` tiles replace the pills and `KEY_PILLS`.
  - **HPA-682 menus bullet:** the phone home's 3×2 grid, Controls view and Resume/Back.
  - **HPA-1275 decorate bullet:** "the F Decorate key pill" becomes "the house-only Decorate shortcut tile".
  - **New bullet:** `AppShortcuts` is the one shortcut table and tile, and `_toggle_app()` is the one route for clicks and keys.
- [ ] `README.md`: update the controls list if it names the old key pills or the CONTROLS card.

## 7. Gates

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

**Parity targets:** `hud.png`, `phone.png` and `help.png` from the ticket, `Yen.png` from HPA-955 for the wallet strip at a large balance with the pending payout, and `Phoenix.html` (Esc switches views). For each capture, compare:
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
   - **Large balance:** the Money segment reads "¥1,000,000" next to the pending payout, matching `Yen.png`.

   The strip stays on one line, does not clip, does not cover the Bag or Market counters, and stays clear of the clock card, at both sizes and in all three locales.
3. **Seed cycle, one per input.** Click `SeedCard` once: `HudState` shows the seed went from Turnip to Potato, with the right count. Press `Seed` once: it goes back to Turnip. Capture both.
4. **Payout clears after settlement.** Press `WalkHouseDoor`, `Interact`, `WalkBed`, `Interact` and `Enter` (sleep). Dismiss the month report and morning summary with `Enter`. `HudState` shows the Bin segment hidden and the money up by ¥7,000. Capture the HUD.

**Automated lanes, already in the PR**

- The GUT tests from steps 1–3 cover:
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
| Compare HUD, phone and Controls with the mockup at 1920×1080 and 960×540: layout, spacing, icons, keys, contrast, readable captions in en/zh_TW/ja | MCP A3, A4, B2; step 2 geometry and containment tests; step 3 fit test |
| Hide optional tips for parity; tips and target prompts stay usable | MCP A2; existing tip and prompt tests stay green |
| Clicks and keys change the seed and open each shortcut; one action per input; correct crop and count; Decorate only in the house | MCP A7, A9, B3; step 2 routing tests |
| Movement and time stop in the phone and resume on exit | MCP A8; existing modal-gate tests |
| Controls → Back → Resume, Settings and app shortcuts from the grid; Esc backs out one level | MCP A5, A6; step 3 input test |
| Rain, late fieldwork, low stamina, full bag, market day, pending payout; payout clears after settlement | MCP B2, B4; step 2 state tests |
| ¥1,000,000 and the pending payout fit together without clipping or hiding the Bag and Market counters, compared with `Yen.png` at 1920×1080 and 960×540 in en, zh_TW and ja | MCP B2; step 2 containment test |
| Godot regression tests pass; parity screenshots in the PR | step 7; MCP evidence attached to the PR |
