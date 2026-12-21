# HPA-1113: Farm HUD and phone home with shared icon shortcuts (design)

**Status:** Implemented on this PR.
**Linear:** [HPA-1113: Simplify the farm HUD and phone home with shared icon shortcuts](https://linear.app/cwchanap/issue/HPA-1113/simplify-the-farm-hud-and-phone-home-with-shared-icon-shortcuts)
**Baseline:** main `d0336753034640a58509a1eb9cc0fd84fc6b912e` (2026-12-20 planning).
**Relations:**
- HPA-1113 is blocked by [HPA-1115](https://linear.app/cwchanap/issue/HPA-1115) [Art], which adds the phone, cycle and play icons. Building starts once those files are on main.
- HPA-955 (yen) is done, so every amount uses `MoneyText` — the wallet and the pending payout both. The mockup's "150G" means ¥15,000, and the wallet strip is checked against its `Yen.png` at ¥1,000,000 with a pending payout.
- HPA-957 (Messages, J, unread state, banner) builds on the shortcut table added here. This ticket ships the six apps shown.
- HPA-844 and HPA-1337 own the phone app and Kumo Mart behavior; this ticket keeps those interiors unchanged.

**Plan:** [2026-12-20-phoenix-hud-icon-shortcuts-implementation.md](../plans/2026-12-20-phoenix-hud-icon-shortcuts-implementation.md)

## Goal and scope

Leave more of the farm visible. Show actions as the same pictures on the HUD and the phone. Keep the numbers a player needs on screen, and move explanations into hover hints and a Controls view. One PR.

**Visual targets** (attached to the ticket): `hud.png`, `phone.png` and `help.png` at 1920×1080, plus `Phoenix.html` from `Phoenix-mockup.zip`. For the wallet strip at ¥1,000,000 with a pending payout, compare with `Yen.png` from HPA-955. Esc switches the HUD and phone views; hold V to see the old layout. The sizes in this spec come from that HTML's CSS. The app interiors in the mockup are previews only.

**In scope**

- **Farm HUD:**
  - one night clock card with the weather icon, time, date, season and a thin fieldwork bar, above the leaf stamina pill;
  - one cream strip for money, bag stacks, days to market, and the pending payout (shown only when there is one);
  - a seed card showing the packet, crop name, count, the `2` key and the cycle icon;
  - clickable icon shortcuts with key badges and localized hover names.
- **Phone home:**
  - one large clock and a weather and date line;
  - a 3×2 app grid with short captions;
  - a Resume button with a play icon;
  - a Controls view with four rows and a Back button.
- **Shared parts:** one table of app shortcuts, one tile builder and one input route, used by both the HUD and the phone.
- A `toggle_controls` input action on `/`.
- New and changed copy in `strings.csv` with en, zh_TW and ja. Rows that become dead are removed.
- Test updates for the new node paths and behaviour, plus the MCP harness additions in the plan.

**Non-goals**

- Redesigning any app's interior (Bag, Almanac, Calendar, Kumo Mart, Settings).
- Changing gameplay, the economy, saves, story or sound. There is no new art beyond HPA-1115, and no image generation.
- Messages, the J key, unread badges or the banner (HPA-957).
- Changing `PhoneFrame` for the other phone apps. The only addition is a pause mark in its status bar, used by the home screen alone.
- Mouse play in the world. Clicks act only on HUD and phone controls.
- A gamepad, key rebinding or a custom tooltip theme. Godot's built-in tooltip is used.

## Today (baseline)

- `HudChrome` (`scripts/ui/hud_chrome.gd`) builds the HUD:
  - a `ClockCard` holding the clock, a day tag, a "Sunny" chip and a "Fieldwork until 22:00" bar with its label;
  - a `Stamina` pill;
  - a `TopRight` column with four separate pills: Money (pink), Bag (orange), Market (blue, with a MARKET slant tag and long copy) and Bin (green);
  - a `SeedCard` with a per-crop tinted outline and twelve seed dots;
  - six text key pills (`KEY_PILLS`) that cannot be clicked.
- `PausePanel` (`scripts/ui/pause_panel.gd`) builds the phone home:
  - a day, weather and "Paused" line over the lock clock;
  - five 88 px tiles in one row;
  - an always-visible CONTROLS card with four text rows;
  - an "Esc · Back to the game" footer button.
- `PausePanel` has six signals: `bag_requested`, `almanac_requested`, `calendar_requested`, `kumo_mart_requested`, `settings_requested` and `resume_requested`.
- `GameHud._unhandled_input` has four copy-pasted toggle blocks for I, B, C and K. Each opens its app when no blocking modal is up or the phone is up, and closes it when it is open. Esc closes the top modal in `_esc_close_order`, otherwise opens Pause.
- F reaches `WorldShell.open_decorate()` through `toggle_decorate`, inside the house only.

## Design

### One shortcut table: `AppShortcuts`

A new stateless file, `scripts/ui/app_shortcuts.gd` (`class_name AppShortcuts extends RefCounted`), sits beside `MoneyText` and `DateText`. It holds the one ordered table both surfaces read and the one tile builder they share:

| id | Caption | Key | Action | Icon | Phone hue | HUD | Phone |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `bag` | Bag | I | `toggle_bag` | `bag.png` | `#ffbf52` | yes | row 1 |
| `almanac` | Almanac | B | `toggle_almanac` | `almanac.png` | `#74e1b7` | yes | row 1 |
| `calendar` | Calendar | C | `toggle_calendar` | `calendar.png` | `#ff9eb7` | yes | row 1 |
| `kumo_mart` | Kumo Mart | K | `toggle_kumo_mart` | `kumo-mart.png` | `#70c9ff` | yes | row 2 |
| `controls` | Controls | ? | `toggle_controls` | `controls.png` | `#c2b2ff` | no | row 2 |
| `settings` | Settings | O | `open_settings` | `settings.png` | `#d1d4e1` | no | row 2 |
| `decorate` | Decorate | F | `toggle_decorate` | `folding-screen.png` | n/a | in the house only | no |
| `phone` | Phone | Esc | `ui_cancel` | HPA-1115 `phone.png` | n/a | yes | no |

- `AppShortcuts.tile(entry, size: int, hue: Color, badge_top: bool) -> Button` builds the tile with the existing `UiStyle.hit_button()`, the frameless button every panel already uses. The tile holds:
  - a rounded tile, cream on the HUD and the phone hue on the phone;
  - the icon at two thirds of the tile size;
  - a dark plum key badge (`#412444`, 3 px white border), top right when `badge_top` is true, bottom right otherwise.
- The tile's `tooltip_text` is the caption, which Godot translates.
- Its node name is the English caption without spaces plus `Shortcut`: `BagShortcut`, `KumoMartShortcut`, `PhoneShortcut`.
- `hit_button()` sets `focus_mode = FOCUS_NONE`, so a click never leaves focus on a tile. Otherwise Space (work) or Enter would press it again. That keeps it to one action per input.
- `AppShortcuts` lists entries three ways: `hud_entries()`, `phone_entries()` and `global_toggle_entries()`. The last is the apps on both surfaces (Bag, Almanac, Calendar, Kumo Mart): their keys work from the world and from the phone.
- The key badge is a keycap, so its label never auto-translates. `test_ui_keycaps.gd` covers the new `UiStyle.badge_keycap()`.
- Decorate has no icon of its own and HPA-1115 adds none, so it reuses the existing `folding-screen.png` furniture icon. The PR notes this choice.
- The table is what HPA-957 extends with Messages (J). Nothing else here is built for that ticket.

### One input route

- `HudChrome` and `PausePanel` each emit one signal, `app_requested(id: StringName)`. It replaces the pause panel's five app signals; `resume_requested` stays.
- `GameHud` owns one `_toggle_app(id)` that clicks and keys both use:
  - `bag`, `almanac`, `calendar`, `kumo_mart`: open the app if it is closed, otherwise close it. Opening is allowed when no blocking modal is up or when Pause is up, as today.
  - `settings`: `open_settings()` (it already works only from Pause).
  - `controls`: `PausePanel.show_controls()`, only while Pause is visible.
  - `phone`: `open_pause()`, only when `has_blocking_modal()` is false. That is the guard the Esc path already uses: `_open_modal()` does not stop Pause opening over the prologue or other modals by itself.
  - `decorate`: emits a new `decorate_requested` signal. `WorldShell` connects it to its existing `open_decorate()`, which stays the only place that checks for the house map.
- `GameHud._unhandled_input` loops over `AppShortcuts.global_toggle_entries()` instead of the four copied blocks. It never matches on the `toggle_` prefix: `toggle_controls` must not open anything from the world, and F stays with `WorldShell`. `GameHud` is a child of `WorldShell` and sees `_unhandled_input` first, so handling F there would take it away from `open_decorate()`. Esc keeps its `_esc_close_order` behaviour.
- `toggle_controls` is a new input action on the physical `/` key (`physical_keycode` 47, `keycode` 0), like every other custom action in `project.godot`. Godot ignores extra modifiers when matching an action, so Shift+`/` (`?` on US and JIS keyboards) also fires it; a test checks both.
- `PausePanel._input` handles `toggle_controls` and Esc while the phone is visible, as it already handles `open_settings`:
  - `?` or `/` toggles between the grid and Controls.
  - Esc in Controls goes back to the grid and marks the event handled, so `GameHud` never sees it. Esc on the grid falls through to `GameHud`, which resumes.
  - `open_pause()` always opens on the grid.
- From the HUD, only the HUD tiles open anything: Bag, Almanac, Calendar, Kumo Mart, Phone, and Decorate in the house. `?` and `O` do nothing outside the phone, as in the mockup.

### Farm HUD (`HudChrome`)

All sizes are at the native 1920×1080 canvas. At 960×540 the `canvas_items` stretch halves everything, so the layout stays the same.

| Node | Place and size | Content |
| --- | --- | --- |
| `ClockCard` | top-left (32, 28), 453×104, night `#2a1b47`, pill radius | Weather icon 56 px (sun or rain); time 54 px white; a divider; date 23 px over the season 19 px in pink `#ff83aa`; an 8 px fieldwork bar along the bottom (inset 28/30 px, 14 px up), amber from 18:00 as today. Hover: "Sunny · Fieldwork until 22:00" (`MOUSE_FILTER_PASS`). |
| `Stamina` | (32, 148), 384×52, mint with a 3 px leaf border | Leaf icon 32 px, a 228×16 bar, then the existing `Numbers/Value` label ("20") and its "/ 20" label, both 20 px. Turns red at low stamina, as today. |
| `Wallet` | top-right, 32 px from the right edge and 28 px from the top, 68 px tall, cream `#fff2df` | `Money`: coin 48 px + `MoneyText.yen()` 29 px · `Bag`: bag icon 44 px + "1 / 40" 26 px · `Market`: market icon 46 px + "30d" · `Bin`: shipping icon + `MoneyText.gain()`, only while the bin holds sellable items. Thin dividers sit between the segments. |
| `SeedCard` | bottom-left (32, 28), 96 px tall, cream | Packet 80 px; crop name 25 px over a gradient "×3" count pill (19 px); a divider; a white `2` keycap; the HPA-1115 cycle icon (26 px). The whole card is one `UiStyle.hit_button()` (so it keeps no focus) that emits `seed_card_pressed`. |
| `Shortcuts` | bottom-right, 38/33 px from the edges, 16 px gaps | 96 px `AppShortcuts` tiles with the HUD flag, in table order. Decorate shows only while `location == HOUSE`. |
| `Prompt` | unchanged | Unchanged. |

How each state shows:
- **Low stamina:** the pill turns red, as today.
- **Full bag:** the `Bag` segment's number turns `UiStyle.BAD`.
- **Market day:** the `Market` segment reads "Today" (an existing row) on a sun-yellow chip.
- **Pending payout:** the `Bin` segment appears in the strip. It hides once the bin is paid out the next morning.

Hover text reuses existing rows:
- `Market`: "Market · %s", filled with "today — ship crops, then visit the market", "tomorrow" or "in %d days".
- `Bin`: "Bin · tomorrow".
- `ClockCard`: "Sunny · Fieldwork until %s".

A hover hint needs a control that takes the mouse, and `UiStyle.icon()`, `hbox()` and today's `ClockCard` all ignore it. So the hint sits on the container that takes the mouse (`MOUSE_FILTER_PASS`):
- the `ClockCard`;
- the `Wallet/Market` and `Wallet/Bin` segments, not their value labels, so the icon and the value both show the hint;
- the phone's weather icon and each Controls row.

Removed:
- the weather chip;
- the visible fieldwork label;
- the MARKET slant tag (its "MARKET" CSV row goes too) and the four separate pills;
- the per-crop seed outline, tile hue and twelve dots (`SEED_COLORS`, used only here);
- the "seeds" and "switch" captions;
- `KEY_PILLS`.

Kept as test seams: `bag_meter_text()`, `prompt_text()`, `prompt_icon()`, `PROMPT_LIFT`, `POINTER_SIZE` and the `Bar` class.

The cream colour and the key badge's plum become `UiStyle` tokens (`CREAM`, `BADGE`) so both surfaces share them. The tip card stays at `HudChrome.MARGIN, 200` on the top right. The strip now ends at y = 96, so the tip sits clear of it.

### Phone home (`PausePanel`)

- **Frame:** `PhoneFrame` and the title wallpaper are kept. `PhoneFrame` gains one method, `set_status_paused(paused: bool)`, which shows a two-bar pause mark where the status bar time is.
  - It only toggles `_status_time.visible`, like `set_status_time_visible()`, and keeps its text, so `status_time_text()` still reads the clock.
  - `set_status_tint()` also tints the pause bars, so they turn white over the wallpaper like the signal bars and battery.
  - Only `PausePanel` calls it; the other apps keep their time.
- **Lock block:** the time is centred at 86 px. Under it, a 42 px weather icon and the date at 28 px ("Mon 1 Mar"), with no weather word and no "· Paused". The weather icon's `tooltip_text` holds "Sunny" or "Rainy". `day_weather_text()` keeps returning "Mon 1 Mar · Sunny", now built from the stored date and weather word.
- **Grid** (`AppGrid`): three columns of 128 px `AppShortcuts` tiles in the phone hues, with 34 px between columns and 32 px between rows. It starts 342 px from the phone's top edge and is centred across the screen with `SIZE_SHRINK_CENTER`, as today's tile row is. The mockup's 54 px is measured from the outer bezel; inside the 532 px screen that is 40 px a side. Each caption is 21 px white with a shadow. Row 1 is Bag, Almanac and Calendar; row 2 is Kumo Mart, Controls and Settings.
- **Controls view** (`ControlsCard`): a near-white card 456 px wide at the grid's position, centred the same way, titled "Controls" (24 px), with four 20 px rows. Each row has an icon, a short caption and its keycaps; its hover hint reuses existing long copy. Each row takes the mouse (`MOUSE_FILTER_PASS`) so the hint shows.

  | Icon | Caption | Keys | Hover hint (existing row unless noted) |
  | --- | --- | --- | --- |
  | `movement.png` | Move & face | W A S D | "Walk; you face the tile you'll work" |
  | `hoe.png` | Work (hold) | Space | "Till, plant, water, harvest or gather. Hold to keep going." |
  | `seeds.png` | Switch seed | 2 | "Cycle through seeds in your bag." (new) |
  | `dialogue.png` | Interact | E | "Talk, shop, bin, door, bed, truck, workbench" |

- **Action button** (`Resume`): 414×78 at the bottom, with the `#ff4888`→`#ff9262` gradient: play icon 36 px + "Resume" 32 px + an Esc badge. In Controls it reads "Back" and the play icon is mirrored (`flip_h`), as HPA-1115 intends.
  - `PausePanel` builds this one button itself, from `UiStyle.gradient_surface()`, `UiStyle.translucent_keycap()` and `UiStyle.hit_button(pill, Vector2(414, 78))`. It keeps the child names `Pill` and `Text`, so `UiStyle.primary_action_text()` and the phone tests still read it.
  - `UiStyle.primary_action()` and `primary_action_pill()` do not change. Their 12 other callers draw `[key][text]` at 52 px, and this button differs in order, size, colour and the mirrored icon.
- The phone stays a blocking modal on the tip allow-list. The clock and movement stop while it is open, and tips stay visible, as today.

### Copy (`strings.csv`)

- **New rows** (en, zh_TW, ja): "Controls", "Move & face", "Work (hold)", "Interact", "Resume", "Back", "Cycle through seeds in your bag." and "%dd" (zh_TW "%d天", ja "%d日").
- **Reused rows:** "Bag", "Almanac", "Calendar", "Kumo Mart", "Settings", "Decorate", "Phone", "Switch seed", "Today", "Sunny", "Rainy", "Market · %s", "Fieldwork until %s", "in %d days", "tomorrow" and "Bin".
- **Rows to delete** if nothing references them once the change is in: "CONTROLS", "Back to the game", "Paused", "%s seeds", "switch" and "MARKET".
- `tests/unit/test_localisation.gd` `_rules_strings()` adds the `AppShortcuts` captions, so every table caption must have both translations.

### Test surface

These tests pin today's node paths, signals or copy and change with this ticket:
- `test_gameplay_shell.gd`:
  - the SeedCard, TopRight and ClockCard paths, including `ClockCard/Surface/Body/Row/Clock`;
  - the `BagTile`, `SettingsTile` and `CalendarTile` lookups, which become `*Shortcut`;
  - the seed-card test that emits a raw `gui_input` press, which becomes a `Button` press;
  - `day_weather_text`.
- `test_phone_surfaces.gd`:
  - the tile key map, the Controls card and the `resume_requested` table;
  - the `PausedTail` check;
  - `test_pause_e_key_help_renders_translated_in_each_locale`: the long E-key copy moves from a visible label to the Interact row's hover hint.
- `test_decorate_mode.gd`: `Keys/Decorate`.
- `test_ui_keycaps.gd`: adds `UiStyle.badge_keycap()`.
- `test_mcp_acceptance_driver.gd`: a Pause locale check.
- `test_persistence_flow.gd` and `test_app_launch.gd`: the PausePanel name, which is kept.
- The e2e tests:
  - `app_launch_test.gd`, `world_readability_test.gd` and `gameplay_day_one_test.gd` read the ClockCard, money and seed paths;
  - `gameplay_day_one_test.gd` also expects "Turnip seeds" and "Komatsuna seeds", which become "Turnip" and "Komatsuna".
- The MCP driver's `_panel_caption()` reads `PausePanel._paused_tail` and `_weather`, which this change deletes, so it moves to the new phone labels.

New paths are short: for example `Chrome/ClockCard/Row/Date/Day`, `Chrome/Wallet/Money/Value`, `Chrome/SeedCard/Row/Info/Count` and `Chrome/Shortcuts/BagShortcut`. The plan lists each change.

## Trade-offs

- **A new file instead of more `UiStyle`.** `UiStyle` is styling, and the table maps apps to actions and signals, which is not styling. One small file both surfaces import is easier to find than rows buried in an 885-line style file. HPA-957 extends it.
- **Controls is a view inside `PausePanel`, not a new modal.** That keeps it out of the modal list, the tip allow-list and the Esc order. Esc going back one level is three lines in the panel.
- **Tiles are `UiStyle.hit_button()`s.** Clicks then work the same way everywhere, with the press dimming and hitbox sync every panel already has. The MCP bridge can press them directly, because it can only press BaseButtons. `hit_button()` turns off focus, which stops Space and Enter from pressing them again.
- **No custom tooltip.** Godot's built-in tooltip, through `tooltip_text`, is translated and needs no code. Its look is the engine default; style it later only if the parity check asks for it.
- **The HPA-1115 file names are assumed** to be `assets/ui/icons/phone.png`, `cycle.png` and `play.png`. They are referenced only as preload constants, so a different name or format (such as SVG) is a one-line change.
