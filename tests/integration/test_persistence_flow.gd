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
const MARKET_DAY := 31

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
        assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
        assert_eq(
            session.acknowledge_morning_summary(),
            GameRules.CommandCode.DAY_STARTED,
        )

    assert_eq(session.harvest(first), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(session.harvest(second), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(
        session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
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
        session.travel(TownContract.TRUCK_CELL, GameRules.MapId.FARM),
        GameRules.CommandCode.TRAVELLED,
    )
    assert_eq(
        session.ship_item(&"turnip",
            1,
            WorldContract.SHIPPING_CELL,
        ),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    return session.state()

func _target_bed(world: WorldShell) -> void:
    # HPA-1275: sleeping is indoors. The farm door walks in (the map swaps at
    # once; the shell's own door handler, as E at the door calls it), then the
    # farmer stands at the futon's foot facing it.
    if world._session.snapshot()["location"] == GameRules.MapId.FARM:
        world._use_door(WorldContract.HOUSE_DOOR_CELL)
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.HOUSE)
    world.player.global_position = WorldMath.grid_to_world(Vector2(3.5, 1.3))
    world.player.facing = WorldMath.Facing.UP
    world.player.velocity = Vector2.ZERO
    world.player.refresh_target()

func _target_market(world: WorldShell) -> void:
    # Facing UP offsets the target by (-1, -1): stand one cell south-east of
    # the market's walkable door cell, outside the hall.
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[WorldMath.Facing.UP]
    world.player.global_position = WorldMath.grid_to_world(
        Vector2(TownContract.MARKET_CELL - offset) + Vector2(0.5, 0.5)
    )
    world.player.facing = WorldMath.Facing.UP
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
    # HPA-1273: E opens the truck card, whose first row is Town.
    world.interact()
    var card := world.hud.get_node("HudRoot/TruckPanel") as TruckPanel
    assert_eq(card.selected_destination(), GameRules.MapId.TOWN)
    card._drive_selected()
    _finish_travel(world.hud)
    assert_not_null(world.get_node_or_null("TownMap"))

func _market_day_state() -> Dictionary:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    seeded["day"] = MARKET_DAY
    seeded["weather_history"] = []
    for _day in MARKET_DAY:
        seeded["weather_history"].append(&"sunny")
    seeded["intro_acknowledged"] = true
    seeded["story"] = {&"s1_chat": 1}
    seeded["messages_read"] = 1
    BagFixture.harvested(seeded, {&"turnip": 3, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
    seeded["pending_shipment"] = {&"turnip": 2, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}
    seeded["shipped"] = {&"turnip": 1, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}
    seeded["month_shipped"] = {&"turnip": 1, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}
    assert_eq(SessionStateValidator.state_error(seeded), "")
    assert_true(session.restore_state(seeded))
    return session.state()

func _report_panel(world: WorldShell) -> MonthReportPanel:
    return world.hud.get_node("HudRoot/MonthReportPanel") as MonthReportPanel

func _summary_panel(world: WorldShell) -> MorningSummaryPanel:
    return world.hud.get_node("HudRoot/MorningSummaryPanel") as MorningSummaryPanel

func _launch_continued(repository: SaveRepository) -> AppRoot:
    var app := APP_SCENE.instantiate() as AppRoot
    app.configure(repository)
    add_child_autoqfree(app)
    (app.get_node("TitleScreen") as TitleScreen).continue_requested.emit()
    var world := app.get_node("World") as WorldShell
    # Fixture opt-out: a live World must never tick between assertions.
    world.clock_running = false
    # A fixed sunny roll keeps overnight weather comparable across runs.
    world._session._weather_roll = func() -> float: return 0.9
    await get_tree().process_frame
    return app

func _seed_slot(state: Dictionary) -> void:
    assert_eq(SaveRepository.new(TEST_PATH).save(state), OK)

func test_save_load_preserves_ordered_weather_history() -> void:
    var session := GameSession.new(func() -> float: return 0.0)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.state()["weather_history"], [&"sunny", &"rainy"])

    var repository := SaveRepository.new(TEST_PATH)
    assert_eq(repository.save(session.state()), OK)
    var loaded := repository.load()
    assert_eq(loaded["status"], &"loaded")
    assert_eq(loaded["state"]["weather_history"], ["sunny", "rainy"])

    var restored := GameSession.new(func() -> float: return 0.9)
    assert_true(restored.restore_state(loaded["state"]))
    assert_eq(restored.state()["weather_history"], [&"sunny", &"rainy"])

## HPA-1271: both routes out of the month's last day save once and reach
## the same 1 April morning with the same report in front of it.
func test_market_and_bed_routes_save_once_and_reach_the_same_report() -> void:
    var market_day := _market_day_state()

    _seed_slot(market_day)
    var market_repository := CountingSaveRepository.new(TEST_PATH)
    var market_app := await _launch_continued(market_repository)
    var market_world := market_app.get_node("World") as WorldShell
    _drive_to_town(market_world)
    _target_market(market_world)
    var state_before_open := market_world._session.state()
    market_world.interact()
    var market_panel := market_world.hud.get_node("HudRoot/MarketConfirmPanel") as Control
    assert_true(market_panel.visible)
    assert_eq(market_world._session.state(), state_before_open)
    assert_eq(market_repository.save_calls, 0)
    market_world.hud.market_confirmed.emit()
    assert_eq(market_repository.save_calls, 1)
    var market_state := market_world._session.state()

    # The day ended in town; the farmer wakes at home behind the report.
    assert_true(market_app.get_node("World") == market_world, "the run goes on")
    assert_not_null(market_world.get_node_or_null("FarmMap"))
    assert_null(market_world.get_node_or_null("TownMap"))
    assert_false(market_panel.visible)
    assert_true(_report_panel(market_world).visible)
    assert_false(_summary_panel(market_world).visible, "the report comes first")
    assert_true(market_world.hud.has_blocking_modal())

    # A duplicate market request cannot add a save.
    market_world.hud.market_confirmed.emit()
    assert_eq(market_repository.save_calls, 1)

    var loaded := market_repository.load()
    assert_eq(loaded["status"], &"loaded")
    assert_eq(SessionStateValidator.state_error(loaded["state"]), "")
    var canonical := GameSession.new(func() -> float: return 0.9)
    assert_true(canonical.restore_state(loaded["state"]))
    assert_eq(canonical.state(), market_state)

    _seed_slot(market_day)
    var bed_repository := CountingSaveRepository.new(TEST_PATH)
    var bed_app := await _launch_continued(bed_repository)
    var bed_world := bed_app.get_node("World") as WorldShell
    _target_bed(bed_world)
    bed_world.hud.open_sleep_confirmation()
    bed_world.hud.sleep_requested.emit()
    assert_eq(bed_repository.save_calls, 1)
    var bed_state := bed_world._session.state()
    assert_true(_report_panel(bed_world).visible)
    assert_false((bed_world.hud.get_node("HudRoot/SleepPanel") as Control).visible)

    # Only the bed teaches the sleep tip; everything else matches.
    market_state.erase("tutorial")
    bed_state.erase("tutorial")
    assert_eq(market_state, bed_state)
    assert_eq(
        _report_panel(market_world).report_state(),
        _report_panel(bed_world).report_state(),
    )

func test_the_report_cue_plays_once_when_the_report_opens() -> void:
    _seed_slot(_market_day_state())
    var repository := CountingSaveRepository.new(TEST_PATH)
    var app := await _launch_continued(repository)
    var world := app.get_node("World") as WorldShell
    _target_bed(world)
    world.hud.open_sleep_confirmation()
    world.hud.sleep_requested.emit()
    var sfx := world.hud.get_node("SfxPlayer") as AudioStreamPlayer
    assert_eq(sfx.stream, world.hud.FINALE_SFX)
    assert_true(sfx.playing, "the market cue plays as the report opens")

    # Re-rendering the open report does not restart the cue.
    sfx.stream = null
    world.hud.render(world._session.snapshot())
    assert_null(sfx.stream)

    # Esc cannot open Pause over the report.
    var pause_panel := world.hud.get_node("HudRoot/PausePanel") as Control
    var cancel := InputEventAction.new()
    cancel.action = &"ui_cancel"
    cancel.pressed = true
    get_viewport().push_input(cancel)
    await get_tree().process_frame
    assert_false(pause_panel.visible)
    assert_true(_report_panel(world).visible)

func test_market_settles_the_bin_once_and_keeps_carried_crops() -> void:
    _seed_slot(_market_day_state())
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
    assert_eq(int(state["money"]), GameRules.STARTING_MONEY + 2 * 3500)
    assert_eq(state["shipped"], {&"turnip": 3, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0})
    assert_eq(state["pending_shipment"], {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0})
    assert_eq(state["bag"], {&"turnip_seeds": 3, &"turnip": 3}, "carried crops stay in the bag")
    var expected := ContentRules.build_month_report(world._session.snapshot())
    assert_eq(int(expected["shipped_count"]), 3)
    var report := _report_panel(world).report_state()
    assert_eq(
        report["stats"],
        [
            "%d" % int(expected["shipped_count"]),
            MoneyText.yen(int(expected["shipped_value"])),
            MoneyText.yen(int(expected["final_money"])),
        ],
    )
    assert_eq(report["start"], "Start 1 April")

func test_market_save_failure_still_shows_the_report_then_flags_the_morning() -> void:
    var failure_dir := ProjectSettings.globalize_path(FAILURE_DIR)
    DirAccess.make_dir_recursive_absolute(failure_dir)
    var repository := SaveRepository.new(FAILURE_PATH)
    assert_eq(repository.save(_market_day_state()), OK)

    var app := APP_SCENE.instantiate() as AppRoot
    app.configure(repository)
    add_child_autoqfree(app)
    (app.get_node("TitleScreen") as TitleScreen).continue_requested.emit()
    await get_tree().process_frame
    var world := app.get_node("World") as WorldShell
    world.clock_running = false
    _drive_to_town(world)
    _target_market(world)

    assert_eq(DirAccess.remove_absolute(ProjectSettings.globalize_path(FAILURE_PATH)), OK)
    assert_eq(DirAccess.remove_absolute(failure_dir), OK)

    world.interact()
    world.hud.market_confirmed.emit()
    assert_eq(int(world._session.state()["day"]), MARKET_DAY + 1)
    assert_true(_report_panel(world).visible)

    world.hud.month_report_acknowledged.emit()
    assert_false(_report_panel(world).visible)
    assert_true(_summary_panel(world).visible)
    assert_eq(
        _summary_panel(world).save_status_text(),
        "Save failed — this morning is not persisted.",
    )

func test_continue_after_the_market_reopens_the_report_then_starts_1_april() -> void:
    _seed_slot(_market_day_state())
    var repository := CountingSaveRepository.new(TEST_PATH)
    var app := await _launch_continued(repository)
    var world := app.get_node("World") as WorldShell
    _drive_to_town(world)
    _target_market(world)
    world.interact()
    world.hud.market_confirmed.emit()
    assert_eq(repository.save_calls, 1)

    # Quit here and Continue: the saved morning still opens on the report.
    var next_repository := CountingSaveRepository.new(TEST_PATH)
    var next_app := await _launch_continued(next_repository)
    var next_world := next_app.get_node("World") as WorldShell
    assert_eq(int(next_world._session.state()["day"]), MARKET_DAY + 1)
    assert_true(_report_panel(next_world).visible)

    next_world.hud.month_report_acknowledged.emit()
    assert_false(_report_panel(next_world).visible)
    assert_true(_summary_panel(next_world).visible)
    next_world.hud.morning_summary_acknowledged.emit()
    assert_false(_summary_panel(next_world).visible)
    assert_false(next_world.hud.has_blocking_modal())
    var april := CalendarRules.date(int(next_world._session.snapshot()["day"]))
    assert_eq([april["month"], april["day"]], [4, 1])
    assert_eq(next_repository.save_calls, 0, "acknowledging writes nothing")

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

## HPA-957: an unread chat and then the same chat read both survive the
## overnight save and a Continue, which shows the badge only, never the banner.
func test_unread_and_read_chats_survive_continue_without_a_banner() -> void:
    var seeded := GameSession.new(func() -> float: return 0.9).state()
    seeded["intro_acknowledged"] = true
    seeded["time_minutes"] = 18 * 60
    assert_eq(SessionStateValidator.state_error(seeded), "")
    _seed_slot(seeded)
    var repository := SaveRepository.new(TEST_PATH)

    # Day 1 evening: walking in brings S1; bed saves it unread.
    var app := await _launch_continued(repository)
    var world := app.get_node("World") as WorldShell
    _target_bed(world)
    world.hud.sleep_requested.emit()
    app.queue_free()
    await get_tree().process_frame

    app = await _launch_continued(repository)
    world = app.get_node("World") as WorldShell
    var tile := world.hud.get_node("HudRoot/Chrome/Shortcuts/MessagesShortcut")
    assert_eq(world._session.state()["story"], {&"s1_chat": 1})
    assert_eq(world._session.state()["messages_read"], 0)
    assert_eq(world.hud.banner_text(), "", "Continue shows no banner")
    assert_true((tile.get_node("Unread") as Control).visible, "only the badge")

    # Read it, then sleep: the next Continue holds it as read.
    world.hud.morning_summary_acknowledged.emit()
    world.hud.open_messages()
    assert_eq(world._session.state()["messages_read"], 1)
    world.hud.close_messages()
    _target_bed(world)
    world.hud.sleep_requested.emit()
    app.queue_free()
    await get_tree().process_frame

    app = await _launch_continued(repository)
    world = app.get_node("World") as WorldShell
    tile = world.hud.get_node("HudRoot/Chrome/Shortcuts/MessagesShortcut")
    assert_eq(world._session.state()["story"], {&"s1_chat": 1})
    assert_eq(world._session.state()["messages_read"], 1)
    assert_eq(world.hud.banner_text(), "")
    var circle := tile.get_node_or_null("Unread") as Control
    assert_true(circle == null or not circle.visible, "a read chat has no badge")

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
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    var morning := session.state()
    assert_eq(SessionStateValidator.state_error(morning), "")
    _seed_slot(morning)
    return morning

## HPA-1337 keeps the one overnight save point: an order made during the day
## lives in that day's state. Quitting before bed rolls the whole day back,
## payment included, exactly like a town purchase; sleeping delivers the
## parcel and the morning save keeps the delivered tool, charged once.
func test_kumo_order_rides_the_sleep_save_and_arrives_once_after_continue() -> void:
    var slot := _day_two_morning_slot(40000)
    var repository := CountingSaveRepository.new(TEST_PATH)

    # Day 2: acknowledge the saved morning, order, then quit before bed.
    var app := await _launch_continued(repository)
    var world := app.get_node("World") as WorldShell
    world.hud.morning_summary_acknowledged.emit()
    await _order_light_hoe_by_keys(world)
    var ordered := world._session.state()
    assert_eq(int(ordered["money"]), 40000 - 18000 - CatalogRules.DELIVERY_FEE)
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
    assert_eq(int(rolled_back["money"]), 40000, "quitting before bed refunds nothing it kept")
    assert_eq(rolled_back["parcel"], {})
    assert_eq(rolled_back["owned_tools"], [])

    # Order again and sleep: the one overnight save carries the delivery.
    await _order_light_hoe_by_keys(world)
    _target_bed(world)
    world.hud.sleep_requested.emit()
    assert_eq(repository.save_calls, 1)
    var saved := _slot_state(repository)
    assert_eq(int(saved["day"]), 3)
    assert_eq(int(saved["money"]), 21000, "price plus one fee, charged once")
    assert_eq(saved["parcel"], {})
    assert_eq(saved["owned_tools"], [&"light_hoe"])
    assert_eq(
        saved["pending_morning_summary"]["delivered"],
        [{"item": &"light_hoe", "quantity": 1, "warehoused": 0}],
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
    assert_eq(int(day_three["money"]), 21000)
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
    assert_eq(int(day_four["money"]), 21000)
    assert_false(summary.summary_state()["delivery_visible"])
