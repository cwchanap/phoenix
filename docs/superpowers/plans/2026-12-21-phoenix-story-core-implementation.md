# HPA-957: Story core, shared scene player and Messages app (implementation plan)

**Linear:** [HPA-957: Story core: shared scene player, Messages phone app, and the chapter 1 openers S1 and S2](https://linear.app/cwchanap/issue/HPA-957/story-core-shared-scene-player-messages-phone-app-and-the-chapter-1)
**Spec:** [2026-12-21-phoenix-story-core-design.md](../specs/2026-12-21-phoenix-story-core-design.md)
**Baseline:** main `eec95ff9c3028a1305dbe7fc3b8cf8f824d714db`
**Branch:** `jack65786656/hpa-957-story-core-shared-scene-player-messages`
**Scope:** one PR. It adds four files (`StoryRules`, `LinePlayer`, `StoryScenePanel`, `MessagesPanel`) and two root-only scenes, and changes the session, the save schema, the HUD and the phone home.

Work test-first, in this order. Run GUT the way CLAUDE.md "Headless workflow" says, with `HOME` set to a temp directory. Each step leaves the full suite green. Sizes, copy and rules are in the spec and are not repeated here.

## 0. Precondition

- [x] Restore `assets/ui/portraits/kenta-avatar.png`. Only its `.dvc` and `.import` files were present in the planning checkout. Run `dvc checkout`; if the object is not in the shared cache, run an authorized `dvc pull` after `dvc status` shows no pending edits.

## 1. Story table and copy

- [x] Add `tests/unit/test_story_rules.gd`. It checks:
  - the three ids in order, with their triggers, hours and `after`;
  - `is_due()` for S1 at 17:59 and 18:00, for S2 with a Turnip and with a Potato, and that a played beat is never due;
  - `after`, `from_day`, `seasons`, `cooldown` (9 and 10 days) and `lapsed_by`, each with a row written in the test;
  - `chats()` order when S1 and S2's chat arrive on the same day;
  - `unread_count()`;
  - that each row's `kind` matches its content;
  - that `banner_preview()` is a non-empty Kenta text for every chat, and for `s2_chat` is "Whoa, those look way too good...", not Kenji's photo or text;
  - that S1 names `MoneyText.yen(GameRules.STARTING_MONEY)`;
  - that every `after` and `lapsed_by` id exists.
- [x] Add `scripts/game/story_rules.gd` with `Kind`, `Sender`, `Trigger`, `BEATS`, `COOLDOWN_DAYS`, `is_due()`, `beat()`, `chats()`, `unread_count()` and `banner_preview()`.
- [x] Add every story and interface row from the spec to `assets/i18n/strings.csv`.
- [x] In `tests/unit/test_localisation.gd`:
  - Add all `StoryRules` texts to `_rules_strings()`, skipping messages that have only a photo.
  - S1's "4G" trips `test_no_g_money_text_is_left`, which reads it as an old money amount. Move the pattern, now written twice, into one constant and narrow it to `%dG|(?<!\\d)(?!4G)\\d+G\\b` (as a GDScript string). Extend the guard test: "4G" passes, while "14G", "40G" and "44G" are still caught. Do not change the dialogue.

## 2. Session, commands and save

- [x] Extend `tests/unit/test_game_session.gd`:
  - Entering the house at 17:59 plays nothing. At 18:00 it plays S1 with day 1. Leaving the house never plays a chat.
  - Sleeping on Day 1 without an evening visit records S1 on day 1, not day 2.
  - The first Turnip harvest sets `pending_scene` and records the day. A second Turnip or a Potato does not.
  - A refused harvest, door or sleep changes neither `story` nor `pending_scene`.
  - With a scene waiting, sleep and travel still work.
  - `acknowledge_scene()` clears the scene once and then returns `NO_SCENE`. `state()` is the same before and after it.
  - S2's chat arrives from 21:00 at the door, or at bedtime, and never before the harvest.
  - After a Harvest Market night, S2's chat arrives the next evening.
  - `read_messages()` sets the marker, and a later chat makes the count 1 again.
- [x] `scripts/game/game_rules.gd`: append `SCENE_ACKNOWLEDGED`, `NO_SCENE` and `MESSAGES_READ` to `CommandCode`.
- [x] `scripts/game/game_session.gd`: add the three fields, `_play_beats()` with its calls in `harvest()`, `use_door()` and `sleep()`, the two commands, and the `state()`, `snapshot()` and `restore_state()` entries. `restore_state()` clears `pending_scene`.
- [x] `scripts/game/session_state_validator.gd`: check `story` and `messages_read`. Test a missing field, an unknown id, day 0, a day after today, and a marker above the chat count.
- [x] `scripts/persistence/save_file.gd`: `SCHEMA_VERSION` 13. Update the five tests that pin 12: `test_save_file.gd`, `test_house_session.gd`, `test_crafting.gd`, `test_hills_gathering.gd` and `test_app_launch.gd`.
- [x] `test_market_and_bed_routes_reach_the_same_next_morning` compares the full state of both routes, and only the bed would now play S1. Give `_market_day_session_from()` a state where S1 was played on day 1 and read. Do the same in `_market_day_state()` in `tests/integration/test_persistence_flow.gd`, where `test_market_and_bed_routes_save_once_and_reach_the_same_report` makes the same comparison.
- [x] Do not edit the two balance routes, `test_representative_reinvestment_route_reaches_promising` and `test_real_command_route_reaches_heart_of_the_harvest`. They must pass as they are.
- [x] `GameHud`: list the three codes in `feedback_text()`, and in `_sfx_for_code()` with the codes that return null. Without this they would play the cancel sound.

## 3. Extract `LinePlayer`

This step changes no behaviour. Commit it on its own.

- [x] Run the prologue tests in `test_vn_surfaces.gd`, `test_gameplay_shell.gd` and `test_app_launch.gd` first and note that they pass.
- [x] Add `scripts/ui/line_player.gd` and **move** the code listed in the spec's table into it. Leave no second copy of the typing, portrait, note or tween code.
- [x] `OnboardingOverlay`: make `_opening_panel` a `LinePlayer` still named `OpeningPanel`. Build it with `Mode.PROLOGUE`, put Begin Day 1 in `dock_footer()`, and append the bars, header and fade after the player's own nodes. Call `move_child()` on none of the player's nodes. Run the overlay's own tweens through the player's keyed helpers, so `stop()` cancels them too. Keep the public methods: `page_count()`, `current_page()`, `is_changing_scene()`, `is_line_revealed()` and `animate`.
- [x] Two existing tests press Esc during a scene fade and must pass unedited: `test_escape_during_a_scene_fade_acknowledges_once_and_stays_closed` in `test_vn_surfaces.gd` and `test_esc_mid_typing_and_mid_fade_leave_the_same_day_one_snapshot` in `test_gameplay_shell.gd`. They cover one acknowledgement, no Pause and no late reopen. Add the same check for a click on Skip during a fade.
- [x] Rerun the same tests. The only test edits allowed are for names that moved: `test_vn_surfaces.gd` reads `SCRIM_HEIGHT`, `INNER_VOICE_INK` and `INNER_VOICE_BODY` from `OnboardingOverlay`, and now reads them from `LinePlayer`. `FADE_OUT_SECONDS` stays on the overlay. In `mcp_acceptance_driver.gd`, `_prologue_caption()` uses `visible_text()` instead of `_narration`, `_body` and `_note_text`.
- [x] Add `tests/unit/test_line_player.gd`: the first Enter finishes a typing line and the second advances; a click does the same; the last line emits `finished(by_click)`; Esc emits `skipped`; `advance()` and `skip()` do the same as the keys; a repeated key event does nothing; `locked` blocks Enter, Space, click and `advance()` but not Esc or `skip()`; a hidden player ignores input; `typing_delay` delays only the first line; `Mode.STORY` builds no scrim, floating narration or note card.

## 4. Story scene

- [x] Add the `Mode.STORY` look to `LinePlayer`, and the slanted font variation to `UiStyle`.
- [x] Move `TruckPanel.NAMES` to `GameRules.MAP_NAMES` and add "Farmhouse", so every `MapId` has a name. Update `TruckPanel` and `test_localisation.gd`, and test that the list is as long as `MapId`.
- [x] Add `scripts/ui/story_scene_panel.gd` and `scenes/ui/story_scene_panel.tscn`. It takes the beat, the day, the time and the map, and emits `scene_acknowledged` on finish and on skip.
- [x] `GameHud`: build the panel, add it to `_primary_modals`, and add it to the guards in `_open_modal()` and `close_modals()`. In `render()`, choose one session modal (month report, then morning summary, then story scene) and hide the others before opening it. Leave it out of `_tip_visible_modals`. Three assertions in `test_gameplay_shell.gd` pin `_primary_modals.size()` at 17; make them 18.
- [x] `WorldShell`: connect `scene_acknowledged` to `acknowledge_scene()` through `_finish_command()`.
- [x] Tests in `tests/integration/test_story_scene.gd`:
  - A real harvest through `WorldShell` opens the scene, stops input and the clock, and still finishes the harvest pose.
  - With `clock_running` false, finishing all 12 lines and pressing Esc on line 1 leave the same `state()` and an open world.
  - A re-render or a language change keeps the current line.
  - A night that ends while the scene is showing opens the morning summary, or the month report on a market day. The scene shows again after they are closed.
  - J, Esc-to-Pause and the other app keys do not replace the scene.
  - Narration has no name tag; thoughts have the violet tag and the parentheses.
  - All 12 lines fit in the box in the three languages.
- [x] Two tests in `test_gameplay_shell.gd` harvest a Turnip and then use the live HUD: `test_bin_contact_panel_submit_deposits_into_the_canonical_bin` and `test_modal_submit_reuses_saved_interact_target_even_if_player_moves_or_turns`. Acknowledge the scene right after each harvest. The GdUnit4 tests use a bare `GameSession` and the e2e route harvests Komatsuna, so neither needs a change.

## 5. Messages app, badges and banner

- [x] `project.godot`: add `toggle_messages` on J (`physical_keycode` 74), like `toggle_kumo_mart`.
- [x] `AppShortcuts`: add the `messages` row, set `controls` to `phone: false`, and add `entry(id)` and `set_unread(tile, count)`. Update `test_app_shortcuts.gd` for the new orders, the J action, and the unread circle not touching the key badge on either surface. Add Messages to the exact tile lists in `test_gameplay_shell.gd` (`test_shortcuts_hold_hud_tiles_in_table_order_and_decorate_shows_only_in_the_house`) and `test_decorate_mode.gd`.
- [x] `PausePanel`: put the Controls tile beside a 348 px Resume and hide it in the Controls view. Update the paths in `test_phone_surfaces.gd` and `test_gameplay_shell.gd`, and the 414 px Resume assertion in `test_phone_surfaces.gd`.
- [x] `mcp_acceptance_driver.gd`: `HudState` also reads the phone's `Actions` row when it lists shortcut tiles, because Controls is now there. Update the two exact tile lists in `test_mcp_acceptance_driver.gd`. This belongs in this step, or that test fails until step 6.
- [x] Check that `?`, `/`, Esc, Back and Resume work as before.
- [x] Add `scripts/ui/messages_panel.gd` and `scenes/ui/messages_panel.tscn` on `PhoneFrame`, with a `CloseButton` in the footer that emits `close_requested`.
- [x] `GameHud`:
  - register the panel in `_primary_modals`, `_tip_visible_modals` and `_esc_close_order`, make the three modal-count assertions 19, and connect `close_requested`;
  - add the `_toggle_app()` case, the status time and the `messages_read_requested` signal, sent after `open_panel()` and only when something is unread;
  - pass `StoryRules.unread_count()` to both tiles on each render;
  - show the banner when a chat arrived, by the spec's rule.
- [x] `HudChrome`: keep the Messages tile for its badge, and add the banner and its placement. Dismiss the banner when the unread count is 0.
- [x] `WorldShell`: connect `messages_read_requested` to `read_messages()`.
- [x] Tests in `tests/integration/test_messages.gd`:
  - Walking in at 18:00 shows the banner with Kenta's first message, and 1 on both tiles.
  - With the banner up, the clock ticks, the farmer moves and `has_blocking_modal()` is false.
  - After sleeping early there is no banner, and 1 on both tiles in the morning.
  - The app opens with J and with a tile click, from the world and from the phone home. It closes with J and with a click on `CloseButton`. Opening clears both badges.
  - NEW and the "1 new" pill are still there after the read command has re-rendered the panel. They stay until the app closes and are gone the next time.
  - Opening and closing the app while the banner is up does not bring the banner back.
  - S2's banner shows Kenta's first text.
  - W and S scroll and stop at both ends. The app opens at the first unread chat.
  - The date pill reads "Mon 1 Mar · 18:00". The photo bubble shows three Turnips.
  - No bubble, pill or header clips in the three languages.
  - With ¥1,000,000 and a pending payout, the banner does not touch the clock card or the wallet.
- [x] `tests/integration/test_persistence_flow.gd`: an unread chat and a read chat both survive save and Continue, and Continue shows no banner.

## 6. MCP harness (test-only)

- [x] `tests/native_tour/seed_save.gd`: add `TOUR_STORY`, seeded through the real session, validator and repository. Each fixture starts just before its beat, on the farm:

  | Value | State |
  | --- | --- |
  | `s1_early` | Day 1, 12:00, nothing played |
  | `s1` | Day 1, 18:00, nothing played |
  | `s2` | Day 4, 09:00, one ripe Turnip in the field, S1 played and read |
  | `s2_chat` | Day 4, 21:00, `s2_harvest` played today, S1 read |

- [x] `tests/native_tour/mcp_acceptance_driver.gd`:
  - add `Messages`, which taps `toggle_messages`;
  - add `WalkRipeTurnip`, which walks to face the seeded Turnip;
  - extend `HudState` with the session's unread count, both tiles' badge text and visibility, the banner's text and visibility, the story scene's visibility and line number, and the Messages panel;
  - add the Messages panel and the story scene to `_panel_caption()`, so a language switch on them logs a real caption.
- [x] Cover all of these in `tests/integration/test_mcp_acceptance_driver.gd`.

## 7. Docs

- [x] `CLAUDE.md`: J and the Messages app, the six-tile grid and the moved Controls tile, `StoryRules` and the played-beat rule, `LinePlayer` and its two users, `StoryScenePanel` as a session-driven modal, the banner, and schema 13.
- [x] `README.md`: J in the controls table, the lists of phone apps, and the story scene keys.

## 8. Gates

- [x] `./tools/verify-clean.sh` passes on committed HEAD.
- [x] The GdUnit4 lane, the godot-e2e lane, the macOS export and the pack smoke pass, as in CLAUDE.md "Release gates".
- [x] CI is green on the pushed head (`verify`, `unit-tests` and `e2e-tests` at `1ec2e47`; later commits must stay green too).

## E2E acceptance criteria (MCP)

An agent runs every check through the Godot MCP runtime bridge on one platform; nothing here is platform-specific. Planned for macOS, run on Linux (Xvfb and openbox, 2026-12-22). Launch `tests/native_tour/mcp_acceptance_driver.tscn`. Keys come from the driver's buttons, which send real Input actions. Clicks press the real `Button` nodes by path. Read results from `HudState` and from captures of the rendered viewport.

Save evidence in `test_output/mcp_acceptance/hpa-957/` and attach it to the PR; do not commit it. Before each language capture, press the language button and check that the logged locale matches. If the bridge cannot connect, mark these criteria unverified in the PR; CI output does not replace them.

**A. Prologue unchanged**

1. With no save, choose New Game. Step through the prologue with `Enter` and capture one narration, one resident, one inner-voice, one note and the last page. Capture the same pages on the baseline commit. Each pair matches in layout, text and colour, apart from the moving stage effects.
2. Start again and press `SkipIntro`; start once more and press `Cancel`. Both reach Day 1.

**B. S1 at the door** (`TOUR_STORY=s1`)

1. Continue, press `ClockOff`, `WalkHouseDoor`, then `Interact`. `HudState` shows the banner with Kenta's first message, and an unread count of 1 on the J tile. Capture at once.
2. Relaunch from the same fixture with the clock on and enter again. While the banner is up, `HudState` read twice shows the time rising and the money unchanged, and a movement button changes the player's position.
3. Press `Cancel`. The phone home shows 1 on Messages. Capture it. Click `ControlsShortcut`, then Back, then `Resume`; each works.
4. With Pause closed, click `MessagesShortcut` on the HUD. The app opens on S1 with its NEW tag, and both badges are gone. Capture it. `Down` and `Up` scroll. Click the app's `CloseButton`; the app closes.
5. Sleep, then relaunch without reseeding, Continue and close the restored summary. There is no badge and no banner. `Messages` still shows the whole chat.

**C. S1 at bedtime** (`TOUR_STORY=s1_early`)

1. Enter the house at 12:00. There is no banner and no badge.
2. Sleep and close the summary. The badge shows 1 and no banner appears.
3. Relaunch without reseeding, Continue and close the restored summary. The badge still shows 1. Open the app with the `Messages` key; the date pill reads "Mon 1 Mar · 18:00" and the badge clears. Close it with the same key.
4. Sleep again, so the read is saved. Relaunch without reseeding, Continue and close the restored summary. The unread count is 0 on the HUD and on the phone home. The app still shows the whole chat, with no NEW tag.

**D. S2 at the field** (`TOUR_STORY=s2`)

1. `WalkRipeTurnip`, then `Action`. The scene opens on line 1 of 12. Capture a narration line and a thought.
2. Leave the clock on and wait 3 s. The time and the player's position do not change.
3. Note the time, press `ClockOff`, then press `Enter` until the scene closes. The time has not changed. The world is live, the Bag holds one Turnip, and no scene returns.
4. Relaunch from the same fixture and harvest. With the scene open, note the time, press `ClockOff`, then `Cancel` on line 1. The time has not changed. The scene state, unread count, wallet and Bag match step 3. Do not compare the clock between the two runs, because the walk to the field takes a slightly different time in each.
5. Enter the house before 21:00: no chat. Sleep: the badge shows 1 in the morning, and the chat is dated 4 March, 21:00.

**E. S2 chat at the door** (`TOUR_STORY=s2_chat`)

1. Enter the house. The badge shows, and the banner shows Kenta's first text ("Whoa, those look way too good..."). Open and close the app at once: the banner does not come back. Relaunch from the same fixture and enter again. Open the app: the photo bubble with three Turnips and the NEW tag are visible. Capture it.

**F. Visual parity**

Capture the HUD with banner and badge, the phone home, the Messages app and the S2 scene, at 1920×1080 and at 960×540 (`SmallWindow`), in English, Chinese and Japanese. Compare with the spec's visual targets:

- places and sizes from the spec;
- the unread circle and the key badge do not touch;
- the banner leaves the clock card and the wallet clear;
- the scene box, name tag, chapter pill, dots and buttons sit as in the mockup;
- no text clips, and nothing shows in the wrong language.

Expected differences: the copy and dates follow the ticket, the banner shows Kenta's real message, and Kenji's name tag uses the prologue's "KENJI".

## Acceptance traceability

| Ticket acceptance | Covered by |
| --- | --- |
| Prologue looks and plays as before | Step 3, A |
| Day 1 evening chat, banner, 1 unread, early bedtime | Steps 2 and 5, B, C |
| Reading clears the badge and survives Continue | Step 5, B, C |
| Unread → read → save → Continue by click and key | B (click to open and close), C (key to open and close); each reads, sleeps, relaunches and Continues |
| Parity at both sizes; Controls and Resume reachable | B, F |
| Banner leaves the clock, money and controls usable | Step 5, B |
| S2 thought plays once; photo chat by the evening rule | Steps 2 and 4, D, E |
| Esc ends in the same state as finishing | Steps 2 and 4, D |
| Fixtures start just before each beat | Step 6 |
| Three languages | Step 1, F |
| GUT and headless smokes pass | Step 8 |
| Screenshots of the HUD, the app and the S2 scene in the PR | B, D, E, F |
| PR flags Turnip against "any spring crop" | The spec's "Points for the owner" |
