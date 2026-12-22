# HPA-957: Story core, shared scene player and Messages app (implementation plan)

**Linear:** [HPA-957: Story core: shared scene player, Messages phone app, and the chapter 1 openers S1 and S2](https://linear.app/cwchanap/issue/HPA-957/story-core-shared-scene-player-messages-phone-app-and-the-chapter-1)
**Spec:** [2026-12-21-phoenix-story-core-design.md](../specs/2026-12-21-phoenix-story-core-design.md)
**Baseline:** main `eec95ff9c3028a1305dbe7fc3b8cf8f824d714db`
**Branch:** `jack65786656/hpa-957-story-core-shared-scene-player-messages`
**Scope:** one PR. It adds four files (`StoryRules`, `LinePlayer`, `StoryScenePanel`, `MessagesPanel`) and two root-only scenes, and changes the session, the save schema, the HUD and the phone home.

Work test-first, in this order. Run GUT the way CLAUDE.md "Headless workflow" says, with `HOME` set to a temp directory. Each step leaves the full suite green. Sizes, copy and rules are in the spec and are not repeated here.

## 0. Precondition

- [ ] Restore `assets/ui/portraits/kenta-avatar.png`. Only its `.dvc` and `.import` files were present in the planning checkout. Run `dvc checkout`; if the object is not in the shared cache, run an authorized `dvc pull` after `dvc status` shows no pending edits.

## 1. Story table and copy

- [ ] Add `tests/unit/test_story_rules.gd`. It checks:
  - the three ids in order, with their triggers, hours and `after`;
  - `is_due()` for S1 at 17:59 and 18:00, for S2 with a Turnip and with a Potato, and that a played beat is never due;
  - `after`, `from_day`, `seasons`, `cooldown` (9 and 10 days) and `lapsed_by`, each with a row written in the test;
  - `chats()` order when S1 and S2's chat arrive on the same day;
  - `unread_count()`;
  - that S1 names `MoneyText.yen(GameRules.STARTING_MONEY)`;
  - that every `after` and `lapsed_by` id exists.
- [ ] Add `scripts/game/story_rules.gd` with `Trigger`, `BEATS`, `COOLDOWN_DAYS`, `is_due()`, `beat()`, `chats()` and `unread_count()`.
- [ ] Add every story and interface row from the spec to `assets/i18n/strings.csv`.
- [ ] In `tests/unit/test_localisation.gd`, add all `StoryRules` texts to `_rules_strings()`.

## 2. Session, commands and save

- [ ] Extend `tests/unit/test_game_session.gd`:
  - Entering the house at 17:59 plays nothing. At 18:00 it plays S1 with day 1. Leaving the house never plays a chat.
  - Sleeping on Day 1 without an evening visit records S1 on day 1, not day 2.
  - The first Turnip harvest sets `pending_scene` and records the day. A second Turnip or a Potato does not.
  - A refused harvest, door or sleep changes neither `story` nor `pending_scene`.
  - With a scene waiting, sleep and travel still work.
  - `acknowledge_scene()` clears the scene once and then returns `NO_SCENE`. `state()` is the same before and after it.
  - S2's chat arrives from 21:00 at the door, or at bedtime, and never before the harvest.
  - After a Harvest Market night, S2's chat arrives the next evening.
  - `read_messages()` sets the marker, and a later chat makes the count 1 again.
- [ ] `scripts/game/game_rules.gd`: append `SCENE_ACKNOWLEDGED`, `NO_SCENE` and `MESSAGES_READ` to `CommandCode`.
- [ ] `scripts/game/game_session.gd`: add the three fields, `_play_beats()` with its calls in `harvest()`, `use_door()` and `sleep()`, the two commands, and the `state()`, `snapshot()` and `restore_state()` entries. `restore_state()` clears `pending_scene`.
- [ ] `scripts/game/session_state_validator.gd`: check `story` and `messages_read`. Test a missing field, an unknown id, day 0, a day after today, and a marker above the chat count.
- [ ] `scripts/persistence/save_file.gd`: `SCHEMA_VERSION` 13. Update the five tests that pin 12: `test_save_file.gd`, `test_house_session.gd`, `test_crafting.gd`, `test_hills_gathering.gd` and `test_app_launch.gd`.
- [ ] `test_market_and_bed_routes_reach_the_same_next_morning` compares the full state of both routes, and only the bed would now play S1. Give `_market_day_session_from()` a state where S1 was played on day 1 and read.
- [ ] Do not edit the two balance routes, `test_representative_reinvestment_route_reaches_promising` and `test_real_command_route_reaches_heart_of_the_harvest`. They must pass as they are.
- [ ] `GameHud`: list the three codes in `feedback_text()`, and in `_sfx_for_code()` with the codes that return null. Without this they would play the cancel sound.

## 3. Extract `LinePlayer`

This step changes no behaviour. Commit it on its own.

- [ ] Run the prologue tests in `test_vn_surfaces.gd`, `test_gameplay_shell.gd` and `test_app_launch.gd` first and note that they pass.
- [ ] Add `scripts/ui/line_player.gd` and **move** the code listed in the spec's table into it. Leave no second copy of the typing, portrait, note or tween code.
- [ ] `OnboardingOverlay`: make `_opening_panel` a `LinePlayer` still named `OpeningPanel`. Keep the draw order: scrim, bars, line content, header, fade. Keep the public methods: `page_count()`, `current_page()`, `is_changing_scene()`, `is_line_revealed()` and `animate`.
- [ ] Rerun the same tests. Change a test only where it reads a private field that moved. `mcp_acceptance_driver.gd` reads `_narration`, `_body` and `_note_text`; point it at the player.
- [ ] Add `tests/unit/test_line_player.gd`: the first Enter finishes a typing line and the second advances; a click does the same; the last line emits `finished(by_click)`; Esc emits `skipped`; a repeated key event and `locked` do nothing; a hidden player ignores input.

## 4. Story scene

- [ ] Add the story look to `LinePlayer`, and the slanted font variation to `UiStyle`.
- [ ] Add `scripts/ui/story_scene_panel.gd` and `scenes/ui/story_scene_panel.tscn`. It takes the beat, the day, the time and the map, and emits `scene_acknowledged` on finish and on skip.
- [ ] `GameHud`: build the panel, add it to `_primary_modals`, show it from `render()`, and add it to the guards in `_open_modal()` and `close_modals()`. Leave it out of `_tip_visible_modals`.
- [ ] `WorldShell`: connect `scene_acknowledged` to `acknowledge_scene()` through `_finish_command()`.
- [ ] Tests in `tests/integration/test_story_scene.gd`:
  - A real harvest through `WorldShell` opens the scene, stops input and the clock, and still finishes the harvest pose.
  - Finishing all 12 lines and pressing Esc on line 1 leave the same `state()` and an open world.
  - A re-render or a language change keeps the current line.
  - J, Esc-to-Pause and the other app keys do not replace the scene.
  - Narration has no name tag; thoughts have the violet tag and the parentheses.
  - All 12 lines fit in the box in the three languages.
- [ ] Fix the existing shell, GdUnit4 and e2e tests that harvest a Turnip and then keep playing. They either acknowledge the scene or start with `s2_harvest` already played.

## 5. Messages app, badges and banner

- [ ] `project.godot`: add `toggle_messages` on J (`physical_keycode` 74), like `toggle_kumo_mart`.
- [ ] `AppShortcuts`: add the `messages` row, set `controls` to `phone: false`, and add `entry(id)` and `set_unread(tile, count)`. Update `test_app_shortcuts.gd` for the new orders, the J action, and the unread circle not touching the key badge on either surface.
- [ ] `PausePanel`: put the Controls tile beside a 348 px Resume and hide it in the Controls view. Update the paths in `test_phone_surfaces.gd` and `test_gameplay_shell.gd`. Check that `?`, `/`, Esc, Back and Resume work as before.
- [ ] Add `scripts/ui/messages_panel.gd` and `scenes/ui/messages_panel.tscn` on `PhoneFrame`.
- [ ] `GameHud`:
  - register the panel in `_primary_modals`, `_tip_visible_modals` and `_esc_close_order`;
  - add the `_toggle_app()` case, the status time and the `messages_read_requested` signal, sent on open only when something is unread;
  - pass `StoryRules.unread_count()` to both tiles on each render;
  - show the banner when a chat arrived, by the spec's rule.
- [ ] `HudChrome`: keep the Messages tile for its badge, and add the banner and its placement.
- [ ] `WorldShell`: connect `messages_read_requested` to `read_messages()`.
- [ ] Tests in `tests/integration/test_messages.gd`:
  - Walking in at 18:00 shows the banner with Kenta's first message, and 1 on both tiles.
  - With the banner up, the clock ticks, the farmer moves and `has_blocking_modal()` is false.
  - After sleeping early there is no banner, and 1 on both tiles in the morning.
  - J and a click each open and close the app, from the world and from the phone home. Opening clears both badges.
  - NEW stays until the app closes and is gone the next time.
  - W and S scroll and stop at both ends. The app opens at the first unread chat.
  - The date pill reads "Mon 1 Mar · 18:00". The photo bubble shows three Turnips.
  - No bubble, pill or header clips in the three languages.
  - With ¥1,000,000 and a pending payout, the banner does not touch the clock card or the wallet.
- [ ] `tests/integration/test_persistence_flow.gd`: an unread chat and a read chat both survive save and Continue, and Continue shows no banner.

## 6. MCP harness (test-only)

- [ ] `tests/native_tour/seed_save.gd`: add `TOUR_STORY`, seeded through the real session, validator and repository. Each fixture starts just before its beat, on the farm:

  | Value | State |
  | --- | --- |
  | `s1_early` | Day 1, 12:00, nothing played |
  | `s1` | Day 1, 18:00, nothing played |
  | `s2` | Day 4, 09:00, one ripe Turnip in the field, S1 played and read |
  | `s2_chat` | Day 4, 21:00, `s2_harvest` played today, S1 read |

- [ ] `tests/native_tour/mcp_acceptance_driver.gd`:
  - add `Messages`, which taps `toggle_messages`;
  - add `WalkRipeTurnip`, which walks to face the seeded Turnip;
  - extend `HudState` with the session's unread count, both tiles' badge text and visibility, the banner's text and visibility, the story scene's visibility and line number, and the Messages panel;
  - include the phone's `Actions` row when it lists shortcut tiles, because Controls is now there.
- [ ] Cover both in `tests/integration/test_mcp_acceptance_driver.gd`.

## 7. Docs

- [ ] `CLAUDE.md`: J and the Messages app, the six-tile grid and the moved Controls tile, `StoryRules` and the played-beat rule, `LinePlayer` and its two users, `StoryScenePanel` as a session-driven modal, the banner, and schema 13.
- [ ] `README.md`: J in the controls table, the lists of phone apps, and the story scene keys.

## 8. Gates

- [ ] `./tools/verify-clean.sh` passes on committed HEAD.
- [ ] The GdUnit4 lane, the godot-e2e lane, the macOS export and the pack smoke pass, as in CLAUDE.md "Release gates".
- [ ] CI is green on the pushed head.

## E2E acceptance criteria (MCP)

An agent runs every check through the Godot MCP runtime bridge on **macOS only**; nothing here is platform-specific. Launch `tests/native_tour/mcp_acceptance_driver.tscn`. Keys come from the driver's buttons, which send real Input actions. Clicks press the real `Button` nodes by path. Read results from `HudState` and from captures of the rendered viewport.

Save evidence in `test_output/mcp_acceptance/hpa-957/` and attach it to the PR; do not commit it. Before each language capture, press the language button and check that the logged locale matches. If the bridge cannot connect, mark these criteria unverified in the PR; CI output does not replace them.

**A. Prologue unchanged**

1. With no save, choose New Game. Step through the prologue with `Enter` and capture one narration, one resident, one inner-voice, one note and the last page. Capture the same pages on the baseline commit. Each pair matches in layout, text and colour, apart from the moving stage effects.
2. Start again and press `SkipIntro`; start once more and press `Cancel`. Both reach Day 1.

**B. S1 at the door** (`TOUR_STORY=s1`)

1. Continue, press `ClockOff`, `WalkHouseDoor`, then `Interact`. `HudState` shows the banner with Kenta's first message, and an unread count of 1 on the J tile. Capture at once.
2. Relaunch from the same fixture with the clock on and enter again. While the banner is up, `HudState` read twice shows the time rising and the money unchanged, and a movement button changes the player's position.
3. Press `Cancel`. The phone home shows 1 on Messages. Capture it. Click `ControlsShortcut`, then Back, then `Resume`; each works.
4. Click `MessagesShortcut` on the HUD. The app opens on S1 and both badges are gone. Capture it. `Down` and `Up` scroll. Press `Messages`; the app closes.
5. Sleep, close the summary, then relaunch and Continue. There is no badge and no banner. `Messages` still shows the whole chat.

**C. S1 at bedtime** (`TOUR_STORY=s1_early`)

1. Enter the house at 12:00. There is no banner and no badge.
2. Sleep and close the summary. The badge shows 1 and no banner appears.
3. Relaunch and Continue. The badge still shows 1. Open the app with the `Messages` key; the date pill reads "Mon 1 Mar · 18:00" and the badge clears.

**D. S2 at the field** (`TOUR_STORY=s2`)

1. `WalkRipeTurnip`, then `Action`. The scene opens on line 1 of 12. Capture a narration line and a thought.
2. Wait 3 s. The time and the player's position do not change.
3. Press `Enter` until the scene closes. The world is live, the Bag holds one Turnip, and no scene returns.
4. Relaunch from the same fixture, harvest, and press `Cancel` on line 1. `HudState` matches step 3 for the scene, unread count, wallet and time.
5. Enter the house before 21:00: no chat. Sleep: the badge shows 1 in the morning, and the chat is dated 4 March, 21:00.

**E. S2 chat at the door** (`TOUR_STORY=s2_chat`)

1. Enter the house. The banner and the badge show. Open the app: the photo bubble with three Turnips and the NEW tag are visible. Capture it.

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
| Unread → read → save → Continue by click and key | B (click), C (key) |
| Parity at both sizes; Controls and Resume reachable | B, F |
| Banner leaves the clock, money and controls usable | Step 5, B |
| S2 thought plays once; photo chat by the evening rule | Steps 2 and 4, D, E |
| Esc ends in the same state as finishing | Steps 2 and 4, D |
| Fixtures start just before each beat | Step 6 |
| Three languages | Step 1, F |
| GUT and headless smokes pass | Step 8 |
| Screenshots of the HUD, the app and the S2 scene in the PR | B, D, E, F |
| PR flags Turnip against "any spring crop" | The spec's "Points for the owner" |
