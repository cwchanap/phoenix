extends GutTest

class CountingSaveRepository:
    extends SaveRepository

    var save_calls := 0

    func save(state: Dictionary) -> Error:
        save_calls += 1
        return super.save(state)

const APP_SCENE := preload("res://scenes/app/app.tscn")
const TEST_PATH := "user://phoenix-hpa-598-flow-test.json"
const FAILURE_PATH := "user://missing-hpa-598-flow-dir/save.json"
const FAILURE_DIR := "user://missing-hpa-598-flow-dir"

func _clean() -> void:
    for path in [TEST_PATH, FAILURE_PATH]:
        if FileAccess.file_exists(path):
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
    var failure_dir := ProjectSettings.globalize_path(FAILURE_DIR)
    if DirAccess.dir_exists_absolute(failure_dir):
        DirAccess.remove_absolute(failure_dir)

func before_each() -> void:
    _clean()

func after_each() -> void:
    _clean()

func _command_driven_pre_save_state() -> Dictionary:
    var session := GameSession.new(func() -> float: return 0.9)
    var first: Vector2i = WorldContract.farm_cells()[0]
    var second: Vector2i = WorldContract.farm_cells()[1]

    for cell in [first, second]:
        assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
        assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)

    for _night in GameRules.growth_nights(GameRules.CropKind.TURNIP):
        assert_eq(session.water(first), GameRules.CommandCode.CROP_WATERED)
        assert_eq(session.water(second), GameRules.CommandCode.CROP_WATERED)
        assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
        assert_eq(
            session.acknowledge_morning_summary(),
            GameRules.CommandCode.DAY_STARTED,
        )

    assert_eq(session.harvest(first), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(session.harvest(second), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(
        session.travel(WorldContract.TRUCK_CELL),
        GameRules.CommandCode.TRAVELLED,
    )
    var june := VillagerRules.VillagerId.RESIDENT
    assert_eq(
        session.talk_to(june)["code"],
        GameRules.CommandCode.VILLAGER_TALKED,
    )
    assert_eq(
        session.gift_crop(
            june,
            GameRules.CropKind.TURNIP,
        )["code"],
        GameRules.CommandCode.CROP_GIFTED,
    )
    assert_eq(
        session.travel(TownContract.TRUCK_CELL),
        GameRules.CommandCode.TRAVELLED,
    )
    assert_eq(
        session.deposit_crop(
            GameRules.CropKind.TURNIP,
            1,
            WorldContract.SHIPPING_CELL,
        ),
        GameRules.CommandCode.CROP_DEPOSITED,
    )
    return session.state()

func _target_bed(world: WorldShell) -> void:
    # Face UP from the cell diagonally south-east of the bed so the target
    # resolves to the authored bed cell and the stand stays clear of the house.
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[WorldMath.Facing.UP]
    world.player.global_position = WorldMath.grid_to_world(
        Vector2(WorldContract.BED_CELL - offset) + Vector2(0.5, 0.5)
    )
    world.player.facing = WorldMath.Facing.UP
    assert_eq(world.player.current_target_cell(), WorldContract.BED_CELL)

func _target_market(world: WorldShell) -> void:
    # Facing DOWN offsets the target by (+1, +1): stand one cell north-west of
    # the authored town market cell.
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[WorldMath.Facing.DOWN]
    world.player.global_position = WorldMath.grid_to_world(
        Vector2(TownContract.MARKET_CELL - offset) + Vector2(0.5, 0.5)
    )
    world.player.facing = WorldMath.Facing.DOWN
    assert_eq(world.player.current_target_cell(), TownContract.MARKET_CELL)

func _finish_travel(hud: GameHud) -> void:
    var overlay := hud.get_node("HudRoot/TravelOverlay") as TravelOverlay
    var steps := 0
    while (
        overlay.visible
        and overlay._tween != null
        and overlay._tween.is_valid()
        and steps < 16
    ):
        overlay._tween.custom_step(0.5)
        steps += 1

func _drive_to_town(world: WorldShell) -> void:
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[WorldMath.Facing.RIGHT]
    world.player.global_position = WorldMath.grid_to_world(
        Vector2(WorldContract.TRUCK_CELL - offset) + Vector2(0.5, 0.5)
    )
    world.player.facing = WorldMath.Facing.RIGHT
    assert_eq(world.player.current_target_cell(), WorldContract.TRUCK_CELL)
    world.interact()
    _finish_travel(world.hud)
    assert_not_null(world.get_node_or_null("TownMap"))

func _day14_pre_final_state() -> Dictionary:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    seeded["day"] = GameRules.MAX_DAY
    seeded["weather_history"] = []
    for _day in GameRules.MAX_DAY:
        seeded["weather_history"].append(&"sunny")
    seeded["intro_acknowledged"] = true
    seeded["harvested"] = {&"turnip": 3, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0}
    seeded["pending_shipment"] = {&"turnip": 2, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0}
    seeded["shipped"] = {&"turnip": 1, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0}
    assert_eq(SessionStateValidator.state_error(seeded), "")
    assert_true(session.restore_state(seeded))
    return session.state()

func _await_world_teardown(app: AppRoot) -> void:
    # The finale cue holds the live world for a beat before finale_completed
    # fires and AppRoot tears it down; wait (bounded) for that handoff.
    for _frame in 120:
        if app.get_node_or_null("World") == null:
            return
        await get_tree().process_frame
    fail_test("World was never torn down after the finale cue")

func _launch_continued(repository: SaveRepository) -> AppRoot:
    var app := APP_SCENE.instantiate() as AppRoot
    app.configure(repository)
    add_child_autoqfree(app)
    (app.get_node("TitleScreen") as TitleScreen).continue_requested.emit()
    # Fixture opt-out: a live World must never tick between assertions.
    (app.get_node("World") as WorldShell).clock_running = false
    await get_tree().process_frame
    return app

func _seed_slot(state: Dictionary) -> void:
    assert_eq(SaveRepository.new(TEST_PATH).save(state), OK)

func test_save_load_preserves_ordered_weather_history() -> void:
    var session := GameSession.new(func() -> float: return 0.0)
    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.state()["weather_history"], [&"sunny", &"rainy"])

    var repository := SaveRepository.new(TEST_PATH)
    assert_eq(repository.save(session.state()), OK)
    var loaded := repository.load()
    assert_eq(loaded["status"], &"loaded")
    assert_eq(loaded["state"]["weather_history"], ["sunny", "rainy"])

    var restored := GameSession.new(func() -> float: return 0.9)
    assert_true(restored.restore_state(loaded["state"]))
    assert_eq(restored.state()["weather_history"], [&"sunny", &"rainy"])

func test_market_and_bed_finalizations_save_once_and_reach_identical_result() -> void:
    var pre_final := _day14_pre_final_state()

    _seed_slot(pre_final)
    var market_repository := CountingSaveRepository.new(TEST_PATH)
    var market_app := await _launch_continued(market_repository)
    var market_world := market_app.get_node("World") as WorldShell
    var finale_emits: Array = []
    market_world.finale_completed.connect(func(_state: Dictionary, save_error: int) -> void:
        finale_emits.append(save_error)
    )
    _drive_to_town(market_world)
    _target_market(market_world)
    var state_before_open := market_world._session.state()
    market_world.interact()
    var market_panel := market_world.hud.get_node("HudRoot/MarketConfirmPanel") as Control
    assert_true(market_panel.visible)
    assert_eq(market_world._session.state(), state_before_open)
    assert_eq(market_repository.save_calls, 0)
    market_world.hud.market_confirmed.emit()
    # The save stays synchronous; only the emit/teardown wait out the cue.
    assert_eq(market_repository.save_calls, 1)
    var market_state := market_world._session.state()

    # A duplicate terminal attempt during the cue cannot add a save.
    market_world.hud.market_confirmed.emit()
    assert_eq(market_repository.save_calls, 1)

    await _await_world_teardown(market_app)
    assert_eq(finale_emits, [OK])
    var market_result := market_app.get_node("ResultScreen") as ResultScreen
    assert_true(market_result.visible)

    var loaded := market_repository.load()
    assert_eq(loaded["status"], &"loaded")
    assert_eq(SessionStateValidator.state_error(loaded["state"]), "")
    var canonical := GameSession.new(func() -> float: return 0.9)
    assert_true(canonical.restore_state(loaded["state"]))
    assert_eq(canonical.state(), market_state)

    _seed_slot(pre_final)
    var bed_repository := CountingSaveRepository.new(TEST_PATH)
    var bed_app := await _launch_continued(bed_repository)
    var bed_world := bed_app.get_node("World") as WorldShell
    _target_bed(bed_world)
    bed_world.hud.sleep_requested.emit()
    assert_eq(bed_repository.save_calls, 1)
    var bed_state := bed_world._session.state()
    await _await_world_teardown(bed_app)
    assert_null(bed_app.get_node_or_null("World"))
    assert_true((bed_app.get_node("ResultScreen") as ResultScreen).visible)

    var market_compare := market_state.duplicate(true)
    assert_eq(
        int(market_compare["time_minutes"]) - int(bed_state["time_minutes"]),
        GameRules.TRAVEL_MINUTES,
        "the market route only adds the truck trip",
    )
    market_compare["time_minutes"] = bed_state["time_minutes"]
    assert_eq(market_compare, bed_state)
    assert_eq(
        ContentRules.build_harvest_result(market_state),
        ContentRules.build_harvest_result(bed_state),
    )

func test_duplicate_sleep_during_finale_does_not_restart_cue() -> void:
    _seed_slot(_day14_pre_final_state())
    var repository := CountingSaveRepository.new(TEST_PATH)
    var app := await _launch_continued(repository)
    var world := app.get_node("World") as WorldShell
    _target_bed(world)
    # First sleep on Day 14 triggers the finale and starts the cue.
    world.hud.sleep_requested.emit()
    assert_eq(repository.save_calls, 1)
    var sfx := world.hud.get_node("SfxPlayer") as AudioStreamPlayer
    assert_eq(sfx.stream.resource_path, "res://assets/audio/finale.wav")
    # The sleep confirmation modal stays open during the cue, so a duplicate
    # sleep request can still reach _on_sleep_requested. It must be ignored:
    # without the guard it would resolve to FINALE_ALREADY_TRIGGERED, whose
    # show_feedback() restarts FINALE_SFX and cuts the original cue. Clearing
    # the stream makes any second _play_sfx() observable.
    sfx.stream = null
    world.hud.sleep_requested.emit()
    assert_null(sfx.stream, "a duplicate sleep must not restart the finale cue")
    assert_eq(repository.save_calls, 1)
    await _await_world_teardown(app)

func test_sleep_modal_close_paths_do_not_cut_finale_cue() -> void:
    _seed_slot(_day14_pre_final_state())
    var repository := CountingSaveRepository.new(TEST_PATH)
    var app := await _launch_continued(repository)
    var world := app.get_node("World") as WorldShell
    _target_bed(world)
    # Open the sleep confirmation modal as the player would (E at the bed),
    # then confirm sleep to trigger the finale cue.
    var sleep_panel := world.hud.get_node("HudRoot/SleepPanel") as Control
    world.hud.open_sleep_confirmation()
    assert_true(sleep_panel.visible)
    world.hud.sleep_requested.emit()
    assert_eq(repository.save_calls, 1)
    var sfx := world.hud.get_node("SfxPlayer") as AudioStreamPlayer
    assert_eq(sfx.stream, world.hud.FINALE_SFX)
    assert_true(sfx.playing, "finale cue should be playing")
    # The sleep modal must be hidden before the cue starts, and the HUD
    # finale lock suppresses CONFIRM_SFX, so neither the Cancel button nor
    # Esc (which route to close_sleep_confirmation → _close_modal) can
    # replace FINALE_SFX mid-play.
    assert_false(sleep_panel.visible, "sleep modal should be hidden before the cue")
    # Cancel button path: close_sleep_confirmation is a no-op (panel hidden
    # → _close_modal early-returns), and CONFIRM_SFX is suppressed by the
    # finale lock regardless, so the finale stream is untouched.
    world.hud.close_sleep_confirmation()
    assert_eq(sfx.stream, world.hud.FINALE_SFX)
    assert_true(sfx.playing, "Cancel must not cut the finale cue")
    # Esc path: with the sleep panel hidden, the first ui_cancel opens the
    # pause panel (no SFX). A second ui_cancel closes it via
    # close_pause(), which would normally play
    # CONFIRM_SFX; the finale lock suppresses it, so the cue survives.
    var pause_panel := world.hud.get_node("HudRoot/PausePanel") as Control
    var cancel_open := InputEventAction.new()
    cancel_open.action = &"ui_cancel"
    cancel_open.pressed = true
    get_viewport().push_input(cancel_open)
    await get_tree().process_frame
    assert_true(pause_panel.visible, "first Esc should open pause")
    assert_eq(sfx.stream, world.hud.FINALE_SFX)
    assert_true(sfx.playing, "opening pause must not cut the cue")
    var cancel_close := InputEventAction.new()
    cancel_close.action = &"ui_cancel"
    cancel_close.pressed = true
    get_viewport().push_input(cancel_close)
    await get_tree().process_frame
    assert_false(pause_panel.visible, "second Esc should close pause")
    assert_eq(sfx.stream, world.hud.FINALE_SFX)
    assert_true(sfx.playing, "closing pause must not cut the finale cue")
    # Dialogue close path: the finale lock suppresses CONFIRM_SFX in
    # close_dialogue too, so even an explicit close leaves the cue intact.
    world.hud.close_dialogue()
    assert_eq(sfx.stream, world.hud.FINALE_SFX)
    assert_true(sfx.playing, "dialogue close must not cut the finale cue")
    await _await_world_teardown(app)

func test_terminal_settlement_pays_pending_once_and_keeps_carried_crops() -> void:
    _seed_slot(_day14_pre_final_state())
    var repository := CountingSaveRepository.new(TEST_PATH)
    var app := await _launch_continued(repository)
    var world := app.get_node("World") as WorldShell
    _drive_to_town(world)
    _target_market(world)
    world.interact()
    assert_true(
        (world.hud.get_node("HudRoot/MarketConfirmPanel") as Control).visible
    )
    world.hud.market_confirmed.emit()

    var state := world._session.state()
    assert_eq(int(state["money"]), GameRules.STARTING_MONEY + 2 * 35)
    assert_eq(state["shipped"], {&"turnip": 3, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0})
    assert_eq(state["pending_shipment"], {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0})
    assert_eq(state["harvested"], {&"turnip": 3, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0})
    var expected_result := ContentRules.build_harvest_result(state)
    assert_eq(int(expected_result["shipped_count"]), 3)
    await _await_world_teardown(app)
    var result := app.get_node("ResultScreen") as ResultScreen
    assert_eq(
        result.result_state()["stats"],
        [
            "%d" % int(expected_result["shipped_count"]),
            "%dG" % int(expected_result["shipped_value"]),
            "%dG" % int(expected_result["final_money"]),
        ],
    )

func test_finale_save_failure_still_completes_and_shows_unsaved_result() -> void:
    var failure_dir := ProjectSettings.globalize_path(FAILURE_DIR)
    DirAccess.make_dir_recursive_absolute(failure_dir)
    var repository := SaveRepository.new(FAILURE_PATH)
    assert_eq(repository.save(_day14_pre_final_state()), OK)

    var app := APP_SCENE.instantiate() as AppRoot
    app.configure(repository)
    add_child_autoqfree(app)
    (app.get_node("TitleScreen") as TitleScreen).continue_requested.emit()
    await get_tree().process_frame
    var world := app.get_node("World") as WorldShell
    var finale_errors: Array = []
    world.finale_completed.connect(func(_state: Dictionary, save_error: int) -> void:
        finale_errors.append(save_error)
    )
    _drive_to_town(world)
    _target_market(world)

    assert_eq(DirAccess.remove_absolute(ProjectSettings.globalize_path(FAILURE_PATH)), OK)
    assert_eq(DirAccess.remove_absolute(failure_dir), OK)

    world.interact()
    world.hud.market_confirmed.emit()
    assert_true(bool(world._session.state()["finale_triggered"]))

    await _await_world_teardown(app)
    assert_eq(finale_errors.size(), 1)
    assert_ne(int(finale_errors[0]), OK)
    assert_null(app.get_node_or_null("World"))
    var result := app.get_node("ResultScreen") as ResultScreen
    assert_true(result.visible)
    assert_eq(result.result_state()["save_status"], "Final result was not saved.")

func test_result_return_to_title_reloads_save_and_new_game_keeps_slot() -> void:
    _seed_slot(_day14_pre_final_state())
    var repository := CountingSaveRepository.new(TEST_PATH)
    var app := await _launch_continued(repository)
    var world := app.get_node("World") as WorldShell
    _drive_to_town(world)
    _target_market(world)
    world.interact()
    world.hud.market_confirmed.emit()
    assert_eq(repository.save_calls, 1)
    await _await_world_teardown(app)
    var result := app.get_node("ResultScreen") as ResultScreen
    assert_true(result.visible)

    (result.get_node("Actions/ReturnToTitle") as Button).pressed.emit()
    var title := app.get_node("TitleScreen") as TitleScreen
    assert_true(title.visible)
    assert_false(result.visible)
    assert_false((title.get_node("Menu/Continue") as Button).disabled)

    title.continue_requested.emit()
    assert_null(app.get_node_or_null("World"))
    assert_true(result.visible)

    # The old World was removed before queue_free(), so the guard already
    # cleared and a same-frame New Game launches a fresh run.
    (result.get_node("Actions/NewGame") as Button).pressed.emit()
    var fresh_world := app.get_node("World") as WorldShell
    assert_eq(fresh_world._session.state()["day"], 1)
    assert_false(fresh_world._session.state()["finale_triggered"])

    var existing := repository.load()
    assert_eq(existing["status"], &"loaded")
    assert_true(bool(existing["state"]["finale_triggered"]))

func test_sleep_writes_once_and_continue_restores_complete_morning() -> void:
    var prepared := _command_driven_pre_save_state()
    assert_eq(SaveRepository.new(TEST_PATH).save(prepared), OK)

    var repository := CountingSaveRepository.new(TEST_PATH)
    var app := APP_SCENE.instantiate() as AppRoot
    app.configure(repository)
    add_child_autoqfree(app)
    var title := app.get_node("TitleScreen") as TitleScreen
    title.continue_requested.emit()
    await get_tree().process_frame

    var world := app.get_node("World") as WorldShell
    assert_eq(world._session.state(), prepared)
    _target_bed(world)

    # Synchronous handler: the second signal sees the pending summary and cannot save again.
    world.hud.sleep_requested.emit()
    world.hud.sleep_requested.emit()

    assert_eq(repository.save_calls, 1)
    var saved_result := repository.load()
    assert_eq(saved_result["status"], &"loaded")
    var saved_state: Dictionary = saved_result["state"]
    assert_eq(SessionStateValidator.state_error(saved_state), "")
    assert_eq(int(saved_state["day"]), int(prepared["day"]) + 1)

    var canonical_saved := GameSession.new(func() -> float: return 0.9)
    assert_true(canonical_saved.restore_state(saved_state))
    assert_eq(canonical_saved.state(), world._session.state())
    assert_eq(canonical_saved.state()["pending_shipment"][&"turnip"], 0)
    assert_true(int(canonical_saved.state()["money"]) > int(prepared["money"]))
    assert_false(canonical_saved.state()["relationships"][&"resident"]["talked_today"])
    assert_false(canonical_saved.state()["relationships"][&"resident"]["gifted_today"])
    assert_not_null(canonical_saved.state()["pending_morning_summary"])

    app.queue_free()
    await get_tree().process_frame

    var restored_app := APP_SCENE.instantiate() as AppRoot
    restored_app.configure(repository)
    add_child_autoqfree(restored_app)
    var restored_title := restored_app.get_node("TitleScreen") as TitleScreen
    restored_title.continue_requested.emit()
    await get_tree().process_frame

    var restored_world := restored_app.get_node("World") as WorldShell
    assert_eq(restored_world._session.state(), canonical_saved.state())
    assert_true(
        WorldMath.world_to_grid(restored_world.player.global_position).distance_to(
            WorldContract.PLAYER_SPAWN
        ) <= 0.0001
    )

    restored_world.hud.morning_summary_acknowledged.emit()
    assert_null(restored_world._session.state()["pending_morning_summary"])
    # Resume on a cell clearly outside the old 3x3 footprint.
    var resumed_cell: Vector2i = WorldContract.FARM_PATCH.position + Vector2i(4, 3)
    assert_eq(
        restored_world._session.hoe(resumed_cell),
        GameRules.CommandCode.SOIL_TILLED,
    )

func test_sleep_keeps_morning_and_reports_save_failure() -> void:
    var repository := SaveRepository.new(FAILURE_PATH)
    var app := APP_SCENE.instantiate() as AppRoot
    app.configure(repository)
    add_child_autoqfree(app)
    var title := app.get_node("TitleScreen") as TitleScreen
    title.new_game_requested.emit()
    await get_tree().process_frame

    var world := app.get_node("World") as WorldShell
    _target_bed(world)
    world.hud.sleep_requested.emit()

    var state := world._session.state()
    assert_eq(int(state["day"]), 2)
    assert_not_null(state["pending_morning_summary"])
    var summary := world.hud.get_node("HudRoot/MorningSummaryPanel") as MorningSummaryPanel
    assert_eq(summary.save_status_text(), "Save failed — this morning is not persisted.")

func _press_key(keycode: Key) -> void:
    for pressed in [true, false]:
        var key := InputEventKey.new()
        key.keycode = keycode
        key.physical_keycode = keycode
        key.pressed = pressed
        get_viewport().push_input(key)
    await get_tree().process_frame

## K opens Kumo Mart on the Light Hoe tile, Enter opens its order sheet,
## Enter orders, and K closes the app: the real keys a player presses.
func _order_light_hoe_by_keys(world: WorldShell) -> void:
    await _press_key(KEY_K)
    var store := world.hud.get_node("HudRoot/KumoMartPanel") as KumoMartPanel
    assert_true(store.visible, "K opens Kumo Mart")
    assert_eq(store.selected_item(), &"komatsuna_seeds", "browse opens on the seeds")
    await _press_key(KEY_S)
    assert_eq(store.selected_item(), &"light_hoe")
    await _press_key(KEY_ENTER)
    assert_true(store.is_sheet_open())
    await _press_key(KEY_ENTER)
    assert_false(store.is_sheet_open(), "the order is placed")
    await _press_key(KEY_K)
    assert_false(store.visible)

## The slot as GameSession reads it back (decoded JSON carries Strings).
func _slot_state(repository: SaveRepository) -> Dictionary:
    var loaded := repository.load()
    assert_eq(loaded["status"], &"loaded")
    var session := GameSession.new(func() -> float: return 0.9)
    assert_true(session.restore_state(loaded["state"]))
    return session.state()

func _day_two_morning_slot(money: int) -> Dictionary:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    seeded["money"] = money
    seeded["intro_acknowledged"] = true
    assert_true(session.restore_state(seeded))
    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    var morning := session.state()
    assert_eq(SessionStateValidator.state_error(morning), "")
    _seed_slot(morning)
    return morning

## HPA-1337 keeps the one overnight save point: an order made during the day
## lives in that day's state. Quitting before bed rolls the whole day back,
## payment included, exactly like a town purchase; sleeping delivers the
## parcel and the morning save keeps the delivered tool, charged once.
func test_kumo_order_rides_the_sleep_save_and_arrives_once_after_continue() -> void:
    var slot := _day_two_morning_slot(400)
    var repository := CountingSaveRepository.new(TEST_PATH)

    # Day 2: acknowledge the saved morning, order, then quit before bed.
    var app := await _launch_continued(repository)
    var world := app.get_node("World") as WorldShell
    world.hud.morning_summary_acknowledged.emit()
    await _order_light_hoe_by_keys(world)
    var ordered := world._session.state()
    assert_eq(int(ordered["money"]), 400 - 180 - CatalogRules.DELIVERY_FEE)
    assert_eq(ordered["parcel"], {&"light_hoe": 1})
    assert_eq(repository.save_calls, 0, "an order writes nothing")
    app.queue_free()
    await get_tree().process_frame
    assert_eq(_slot_state(repository), slot, "the slot still holds the Day 2 morning")

    # Continue: the unsaved day is gone, payment and parcel together.
    app = await _launch_continued(repository)
    world = app.get_node("World") as WorldShell
    world.hud.morning_summary_acknowledged.emit()
    var rolled_back := world._session.state()
    assert_eq(int(rolled_back["money"]), 400, "quitting before bed refunds nothing it kept")
    assert_eq(rolled_back["parcel"], {})
    assert_eq(rolled_back["owned_tools"], [])

    # Order again and sleep: the one overnight save carries the delivery.
    await _order_light_hoe_by_keys(world)
    _target_bed(world)
    world.hud.sleep_requested.emit()
    assert_eq(repository.save_calls, 1)
    var saved := _slot_state(repository)
    assert_eq(int(saved["day"]), 3)
    assert_eq(int(saved["money"]), 210, "price plus one fee, charged once")
    assert_eq(saved["parcel"], {})
    assert_eq(saved["owned_tools"], [&"light_hoe"])
    assert_eq(
        saved["pending_morning_summary"]["delivered"],
        [{"item": &"light_hoe", "quantity": 1}],
    )
    app.queue_free()
    await get_tree().process_frame

    # Continue into Day 3: the card shows the hoe and the hoe works.
    app = await _launch_continued(repository)
    world = app.get_node("World") as WorldShell
    var summary := world.hud.get_node("HudRoot/MorningSummaryPanel") as MorningSummaryPanel
    assert_true(summary.visible)
    assert_true(summary.summary_state()["delivery_visible"])
    assert_eq(summary.summary_state()["delivered"], ["light_hoe"])
    world.hud.morning_summary_acknowledged.emit()
    var day_three := world._session.state()
    assert_eq(int(day_three["money"]), 210)
    assert_eq(day_three["owned_tools"], [&"light_hoe"])
    var cell: Vector2i = WorldContract.farm_cells()[0]
    var stamina := int(day_three["stamina"])
    assert_eq(world._session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(int(world._session.state()["stamina"]), stamina - 2, "the Light Hoe tills for 2")

    # The next night delivers nothing more.
    _target_bed(world)
    world.hud.sleep_requested.emit()
    assert_eq(repository.save_calls, 2)
    var day_four := _slot_state(repository)
    assert_eq(day_four["pending_morning_summary"]["delivered"], [])
    assert_eq(day_four["owned_tools"], [&"light_hoe"])
    assert_eq(int(day_four["money"]), 210)
    assert_false(summary.summary_state()["delivery_visible"])
