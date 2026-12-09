# HPA-1276 — Farmer action animations implementation plan

**Design:** [HPA-1276 design](../specs/2026-12-09-phoenix-action-animations-design.md)  
**Issue:** [HPA-1276](https://linear.app/cwchanap/issue/HPA-1276/action-animations-for-farming-and-gathering)  
**Delivery:** implement and verify on the same PR after design review; no separate implementation PR. Planning baseline main `a00407d`. Rebase on latest main before implementation (open #73 changes the Godot pin); use repository-pinned standard Godot and existing tools.

## 1. Characterize contracts and add the fixture opt-out first

- [ ] Read `CLAUDE.md` (AGENTS.md is its symlink), the HPA-1280 art README, PlayerController, WorldShell, FarmActionEffects and HPA-775 pacing test. Use the existing sheet size/grid pins in `tests/headless/world_shell_smoke.gd` and packed texture pins in `tools/export_pack_smoke.gd`; no duplicate asset tests. Runtime regions are 4×4 even though full sheet dimensions are checked as 12×4/16×4.
- [ ] Add `WorldShell.action_animations_enabled := true` before enabling any dispatch lock. Set false before first work in existing synchronous fixtures that require immediate successive calls (including gameplay/hills integration and headless smoke, and AppRoot fixtures where needed). The flag skips only pose/lock. Keep existing exact-state/ground FX assertions and new pose tests and real-input E2E/MCP animation-enabled.
- [ ] Identify old ToolFx tests (success, facing, redispatch, reload/travel) and old smoke pins. Replace the obsolete floating-tool assertions with pose/reset assertions as appropriate while retaining ground FX and map cleanup coverage.

## 2. Player presentation (test first)

- [ ] Add a focused GUT test in `tests/integration/test_player_actions.gd` or the existing gameplay shell suite: iterate every `GameRules.FarmingAction.values()` entry and all four facing rows × four key-frame columns; verify correct region blocks, the common `facing * 4 + column` index, tool visibility, 64×96 frame geometry and idle restoration. Fail on a missing mapping; no silent fallback.
- [ ] Assert progression on deterministic physics delta at 12 fps, movement/facing frozen despite WASD, stable ground position/zero velocity, return to idle then walking, and repeated enabled=true refresh not restarting a pose. Verify disable and map entry clear the pose. Keep existing walk and collision tests; no wall-clock sleeps for these checks.
- [ ] Add one hidden overlay Sprite2D over the body in `scenes/player/player.tscn`, same position, offset, scale and filter, no change to Y-sort/collision/shadow/camera. In `scripts/player/player_controller.gd` preload both shipped sheets, use a total const action-to-[pose,tool] table, select each 256×384 block via region_rect on its existing 4×4 grid; overlay and body use the same frame index. Keep hframes/vframes constant; restore the walk texture and disable body region at idle.
- [ ] Implement minimal play_action/is_action_playing/cancel_action API and transient elapsed-time state. Start frame 0 immediately, clear velocity/walk grace, advance physics columns 0..3 at 12 fps; skip movement/facing while active and paint idle on completion before movement resumes. Reuse set_input_enabled(false) and enter_map() to cancel; set_input_enabled(true) stays idempotent. No tweens, AnimationTree, new art or persisted state.

## 3. Wire success and held input (no extra gates)

- [ ] Add focused shell regressions with animations enabled: one successful dispatch starts correct pose and mutates once; one refused dispatch starts none. Include a hills success using captured action (MATERIAL_GATHERED alone is ambiguous); existing session tests already establish all other refusal codes and spot-kind mapping. Cover direct one-shot suppression, held re-press during a pose working once after unlock, tap-release during lock doing no queued work, stable-target repeat and no stage switching within a gesture. Preserve existing contact-priority and hold cancellation tests.
- [ ] In `scripts/world/world_shell.gd`, put one pose guard at the top of `_attempt_target_action()` so the fresh press, held repeat and one-shot use the existing common dispatch. Capture pre-mutation action/crop/facing/position; start a pose only after actual success and `_finish_command()` when the opt-out allows. Keep cell FX on farm only, pose on farm and hills. Leave fresh press handler arming the gesture even during a pose; don't guard the press or use_target_action separately.
- [ ] In `_advance_action_hold()`, check is_action_playing before resetting dwell/attempting a valid repeat; keep existing target-change resets, bound-action check, same-target dwell accumulation and release. Don't cap the dwell or add timers/queues. A fresh press held through unlock may dispatch once; a released tap never does. Maintain the 0.15 s dwell and existing stage locks. Never set the global input gate false just for posing.
- [ ] Keep E, seed cycling, focus-out and phone behavior unchanged. Modal disable or map entry already clears pose; focus-out already cancels the hold and pauses passive time, so don't add a separate focus pose reset. Verify modal/map cleanup and no ghost repeat. Verify a session refresh does not restart the active pose and passive clock remains active while posing (reuse existing clock gate tests; one focused shell assertion for the pose, no new clock-on/modal/focus E2E).
- [ ] Extend `test_passive_clock_rate_models_the_uat_reference_day` in `tests/unit/test_game_session.gd`: derive maximum poses from MAX_STAMINA/minimum positive stamina cost (including existing upgrades), use PlayerController duration (4/12 s) and REAL_SECONDS_PER_GAME_MINUTE. Current bound is 20 poses, ~44.44 additional modeled minutes (ceil to 45), 19:20 + 45 = 20:05, below 22:00. Check the modeled bound against existing day cutoff, not literal measured wall time. No global pacing retune or separate scripted tour.

## 4. Retire floating tool effects

- [ ] In `scripts/world/farm_action_effects.gd`, remove HOE_TEXTURE/CAN_TEXTURE, TOOL_FACING, TOOL_MOTION_SECONDS, TOOL_DIP, _tool_tween, _play_tool and till/water calls. Keep soil impact, seed drop, splash and harvest sparkle/pop (+1), pre-mutation crop/position, tween lifetimes and cleanup.
- [ ] Remove obsolete Player reference/setup argument; initialize FarmView in FarmMap ready and remove FarmMap.bind_player/shell binding after checking callers. Preserve Y-sort and ground FX layering.
- [ ] Search tracked live references to ToolFx and `assets/sprites/polish/hoe-overlay.png` / `watering-can-overlay.png`. Once the new overlay replaces them, delete those two unused runtime PNGs and .import sidecars and remove obsolete pins in `tests/headless/world_shell_smoke.gd`; remove any other live pins if found. Keep historical provenance and unrelated art.
- [ ] Run focused GUT controller/gameplay/hills tests and existing reload/ground FX regressions. Check both opt-out modes, no old floating sprites, dangling nodes or error logs.

## 5. Reuse E2E and MCP acceptance

- [ ] Run the existing animation-enabled real-input scenarios in `tests/e2e/gameplay_day_one_test.gd`: `test_day_one_town_trip_farming_loop_and_sleep`, `test_day_one_held_row_works_three_cells`, `test_hills_trip_works_a_boulder_with_held_space`. Add a bounded pose-idle helper using existing `_wait_for_call_value` and call before fixture reposition or next work tap (including other existing uses of shared stand/action helpers when needed). Preserve hold across row reposition, normal dwell, exact seed/stamina totals (three-cell till/plant/water ends with 2 stamina and zero seeds), and boulder three hits costing six stamina and yielding three stone, no fourth hit. Let the final pose end before the next stage/reposition. Don't add mature-save harvest, six-hills-kind or clock/focus E2E scenarios; deterministic tests cover those distinctions.
- [ ] Add one in-flight real-input observation to an existing E2E: arm existing `observe` before a work action to sample position and active pose while a movement key is held; assert position unchanged through the lock, release the movement key before fixture reposition, and verify the action is applied once. Use observable state and bounded waits, not exact xvfb wall-time assertions or a new framework.
- [ ] **MCP end-to-end + visual check:** launch actual game or `tests/native_tour/mcp_acceptance_driver.tscn` via Godot MCP on one platform, animation enabled. Reuse Action/HoldAction/Walk* and normal input; check held farm work (including moving between cells) and hills multi-hit work, sensible visible cadence, refusals/no additional action and return to idle. Capture **eight targeted in-pose screenshots**: swing+hoe, swing+axe, swing+pickaxe, pour+can, crouch, plus the other three facings of the hoe swing. Compare the actual game at its base viewport with shipped HPA-1280 sheets/contact reference; verify overlay/body/feet/shadow, back-view layering, no clipping or duplicate tool and HUD/target readability. No HPA-1276 UI mockup exists; the screenshots are the visual acceptance evidence. Check idle/refusal and ground FX in the same session; log pass/fail with evidence and use a bounded test-only capture in the existing driver only if necessary to catch short poses. Record observations, not a claim of subjective human feel. Owner feedback remains optional, not a mandatory gate; no separate pacing tour or platform matrix.

## 6. Docs and gates

- [ ] Update `CLAUDE.md` (AGENTS.md follows its symlink) and README as applicable: controls, pose region contract, movement/held gesture, cell FX, fixture opt-out and modeled pacing check. Keep HPA-1281 audio separate.
- [ ] Run `./tools/verify-clean.sh` on committed HEAD (git archive), existing GdUnit4 unit and godot-e2e lanes with the existing bootstrap/workflows, export pack smoke and CI. Confirm no import drift, runtime errors or unused old tool art. Use repository-pinned Godot (4.7.1 on planning baseline; #73 changes it).
- [ ] Self-review exact command/hold/clock/save invariants, absence of extra gates and duplicated tests, and attach MCP evidence in this same PR (temporary test_output/CI artifacts, not committed runtime images). Mark ready only once automated and MCP acceptance passes. This planning update alone does not claim runtime acceptance.

## Acceptance traceability

| Requirement | Verification |
| --- | --- |
| All action enum values, 4 facings × 4 frames, correct pose/tool | deterministic total mapping + per-block frame test, existing sheet smoke, 8 MCP captures |
| Freeze/unlock, immediate single mutation, idle restoration | focused physics/shell tests, one existing E2E observation |
| Held press/release, farming stage/row and hills hits | GUT, existing three real-input E2Es, MCP held-work scenario |
| Refusal, modal/map reset, ground FX | one focused refusal, existing integration/session regressions, MCP play check |
| Clock and pacing preserved | existing clock regressions, focused active-pose assertion and HPA-775 model bound, MCP visual cadence check |
| Import/export and CI | existing clean verifier, both GdUnit4 lanes, export smoke |
