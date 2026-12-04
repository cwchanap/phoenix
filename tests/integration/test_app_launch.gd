extends GutTest

const TEST_PATH := "user://phoenix-hpa-598-app-launch-test.json"
const SETTINGS_PATH := "user://phoenix-ui-settings-app-launch-test.cfg"
const SAVE_OVERRIDE_PATH := "user://phoenix-task9-save-override.json"

func _clean() -> void:
    for path in [TEST_PATH, SETTINGS_PATH]:
        if FileAccess.file_exists(path):
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func before_each() -> void:
    OS.unset_environment("PHOENIX_SETTINGS_PATH")
    OS.unset_environment("PHOENIX_SAVE_PATH")
    _clean()

func after_each() -> void:
    OS.unset_environment("PHOENIX_SETTINGS_PATH")
    OS.unset_environment("PHOENIX_SAVE_PATH")
    TranslationServer.set_locale("en")
    get_window().size = UiSettings.WINDOW_SIZE
    _clean()

func _push_action(node: Node, action: StringName) -> void:
    var pressed := InputEventAction.new()
    pressed.action = action
    pressed.pressed = true
    node.get_viewport().push_input(pressed)
    var released := InputEventAction.new()
    released.action = action
    released.pressed = false
    node.get_viewport().push_input(released)

func test_settings_panel_hides_save_paths_under_save_override() -> void:
    OS.set_environment("PHOENIX_SAVE_PATH", SAVE_OVERRIDE_PATH)
    OS.set_environment("PHOENIX_SETTINGS_PATH", SETTINGS_PATH)
    var packed := load("res://scenes/app/app.tscn") as PackedScene
    assert_not_null(packed)
    if packed == null:
        return
    var app := packed.instantiate() as AppRoot
    assert_not_null(app)
    if app == null:
        return
    add_child_autoqfree(app)
    await get_tree().process_frame
    (app.get_node("TitleScreen") as TitleScreen).new_game_requested.emit()
    await get_tree().process_frame

    var world := _stop_world_clock(app)
    var hud := world.hud
    assert_eq(
        (world._save_repository as SaveRepository)._path,
        SAVE_OVERRIDE_PATH,
        "the save override is active while Settings is inspected",
    )
    assert_eq(
        hud._settings._path,
        SETTINGS_PATH,
        "the settings override is active while Settings is inspected",
    )
    # The prologue owns input until acknowledged; Esc acknowledges anywhere.
    _push_action(hud, &"ui_cancel")
    await get_tree().process_frame
    assert_false(
        (hud.get_node("HudRoot/OnboardingOverlay/OpeningPanel") as Control).visible
    )
    hud.open_pause()
    hud.open_settings()
    await get_tree().process_frame
    await get_tree().process_frame
    var panel := hud.get_node("HudRoot/SettingsPanel") as SettingsPanel
    assert_true(panel.visible, "Settings opens under the save override")
    assert_null(panel.find_child("SavePath", true, false), "no developer save-path node")
    for node in panel.find_children("*", "Label", true, false):
        var label := node as Label
        if not label.is_visible_in_tree():
            continue
        assert_false(
            label.text.contains(SaveRepository.DEFAULT_PATH),
            "Settings must not render the canonical save path: %s" % label.text,
        )
        assert_false(
            label.text.contains(SAVE_OVERRIDE_PATH),
            "Settings must not render the overridden save path: %s" % label.text,
        )

func _spawn_app(
    repository: SaveRepository,
    settings: UiSettings = null,
    use_environment_settings := false,
) -> AppRoot:
    var packed := load("res://scenes/app/app.tscn") as PackedScene
    assert_not_null(packed)
    if packed == null:
        return null
    var app := packed.instantiate() as AppRoot
    assert_not_null(app)
    if app == null:
        return null
    app.configure(
        repository,
        settings if settings != null or use_environment_settings else UiSettings.new(),
    )
    add_child_autoqfree(app)
    return app

func _stop_world_clock(app: AppRoot) -> WorldShell:
    # Fixture opt-out: a live World must never tick between assertions.
    var world := app.get_node("World") as WorldShell
    world.clock_running = false
    return world

func test_new_game_propagates_settings_and_tutorial_toggle_to_world_hud() -> void:
    var settings := UiSettings.load(SETTINGS_PATH)
    assert_eq(settings.set_music(0), OK)
    assert_eq(settings.set_sound(10), OK)
    assert_eq(settings.set_fullscreen(false), OK)
    assert_eq(settings.set_tutorial_cards(false), OK)

    var app := _spawn_app(SaveRepository.new(TEST_PATH), settings)
    if app == null:
        return
    (app.get_node("TitleScreen") as TitleScreen).new_game_requested.emit()
    await get_tree().process_frame

    var world := _stop_world_clock(app)
    var hud := world.hud
    assert_eq(world._settings, settings)
    assert_eq(hud._settings, settings)
    assert_eq((hud.get_node("MusicPlayer") as AudioStreamPlayer).volume_db, -80.0)
    assert_eq((hud.get_node("SfxPlayer") as AudioStreamPlayer).volume_db, 0.0)
    var river := hud.get_node_or_null("RiverAmbience") as AudioStreamPlayer
    var rain := hud.get_node_or_null("RainAmbience") as AudioStreamPlayer
    assert_not_null(river)
    assert_not_null(rain)
    if river != null and rain != null:
        # Startup Sound 10 keeps the ambience headroom on both players.
        var full_db := maxf(
            hud._settings.db_for_level(10) + GameHud.AMBIENCE_HEADROOM_DB,
            -80.0,
        )
        assert_eq(river.volume_db, full_db)
        assert_eq(rain.volume_db, full_db)
        assert_false(river.stream_paused)
        assert_false(rain.stream_paused)

    var opening := hud.get_node("HudRoot/OnboardingOverlay/OpeningPanel") as Control
    var card := hud.get_node("HudRoot/OnboardingOverlay/TutorialCard") as Control
    assert_true(opening.visible)
    assert_false(card.visible)
    var tutorial_before: Dictionary = world._session.snapshot()["tutorial"].duplicate(true)

    var accepted := InputEventAction.new()
    accepted.action = &"ui_cancel"
    accepted.pressed = true
    hud.get_viewport().push_input(accepted)
    var released := InputEventAction.new()
    released.action = &"ui_cancel"
    released.pressed = false
    hud.get_viewport().push_input(released)
    assert_false(opening.visible)
    assert_false(card.visible)
    assert_eq(world._session.snapshot()["tutorial"], tutorial_before)

    assert_eq(settings.set_tutorial_cards(true), OK)
    hud.apply_settings()
    assert_true(card.visible)
    assert_eq(world._session.snapshot()["tutorial"], tutorial_before)

func test_title_music_plays_on_title_and_stops_in_game() -> void:
    var settings := UiSettings.load(SETTINGS_PATH)
    assert_eq(settings.set_music(5), OK)
    var app := _spawn_app(SaveRepository.new(TEST_PATH), settings)
    if app == null:
        return
    var title_music := app.get_node("TitleMusic") as AudioStreamPlayer
    assert_eq(title_music.stream, AppRoot.MUSIC_TITLE)
    assert_true(title_music.playing)
    assert_eq(title_music.volume_db, settings.db_for_level(5))

    (app.get_node("TitleScreen") as TitleScreen).new_game_requested.emit()
    await get_tree().process_frame
    _stop_world_clock(app)
    assert_false(title_music.playing)

func test_settings_environment_path_is_loaded_without_using_save_override() -> void:
    var settings := UiSettings.load(SETTINGS_PATH)
    assert_eq(settings.set_music(0), OK)
    assert_eq(settings.set_sound(0), OK)
    assert_eq(settings.set_tutorial_cards(false), OK)
    OS.set_environment("PHOENIX_SETTINGS_PATH", SETTINGS_PATH)

    var app := _spawn_app(SaveRepository.new(TEST_PATH), null, true)
    if app == null:
        return
    (app.get_node("TitleScreen") as TitleScreen).new_game_requested.emit()
    await get_tree().process_frame

    var world := _stop_world_clock(app)
    var hud := world.hud
    assert_eq(hud._settings._path, SETTINGS_PATH)
    assert_eq((hud.get_node("MusicPlayer") as AudioStreamPlayer).volume_db, -80.0)
    var river := hud.get_node_or_null("RiverAmbience") as AudioStreamPlayer
    var rain := hud.get_node_or_null("RainAmbience") as AudioStreamPlayer
    assert_not_null(river)
    assert_not_null(rain)
    if river != null and rain != null:
        # Startup Sound 0 mutes both ambience players at the -80 dB floor.
        var muted_db := maxf(
            hud._settings.db_for_level(0) + GameHud.AMBIENCE_HEADROOM_DB,
            -80.0,
        )
        assert_eq(river.volume_db, muted_db)
        assert_eq(rain.volume_db, muted_db)
        assert_true(river.stream_paused)
        # Under Sound 0 a rainy render must not start decoding the rain bed.
        var rainy := world._session.snapshot()
        rainy["weather"] = GameRules.weather_key(GameRules.Weather.RAINY)
        hud.render(rainy)
        assert_false(rain.playing)
        assert_false(rain.stream_paused)
        # From a non-muted volume, apply_settings must drive the floor back.
        river.volume_db = -40.0
        river.stream_paused = false
        rain.volume_db = -40.0
        rain.stream_paused = false
        hud.apply_settings()
        assert_eq(river.volume_db, muted_db)
        assert_eq(rain.volume_db, muted_db)
        # River keeps its running playback paused; idle Rain simply never ran.
        assert_true(river.stream_paused)
        assert_false(rain.stream_paused)
    assert_false((hud.get_node("HudRoot/OnboardingOverlay/TutorialCard") as Control).visible)

func test_continue_restores_state_and_uses_authored_spawn() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    var saved_session := GameSession.new(func() -> float: return 0.9)
    assert_eq(saved_session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    var saved_state := saved_session.state()
    assert_eq(repository.save(saved_state), OK)

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    var continue_button := title.get_node("Menu/Continue") as Button
    assert_false(continue_button.disabled)
    title.continue_requested.emit()
    await get_tree().process_frame

    var world := _stop_world_clock(app)
    assert_eq(world._session.state(), saved_state)
    assert_true(
        WorldMath.world_to_grid(world.player.global_position).distance_to(
            WorldContract.PLAYER_SPAWN
        ) <= 0.0001
    )

func test_v2_save_continues_at_new_farm_spawn() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    var session := GameSession.new(func() -> float: return 0.9)
    var state := session.state()
    assert_eq(state["farm"][0]["cell"], Vector2i(15, 19))
    assert_eq(state["farm"][29]["cell"], Vector2i(20, 23))
    assert_eq(repository.save(state), OK)

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    assert_false((title.get_node("Menu/Continue") as Button).disabled)
    title.continue_requested.emit()
    await get_tree().process_frame

    var world := _stop_world_clock(app)
    assert_eq(world._session.state(), state)
    assert_eq(WorldContract.MAP_SIZE, Vector2i(48, 40))
    assert_eq(WorldContract.PLAYER_SPAWN, Vector2(23.5, 11.5))
    assert_true(
        WorldMath.world_to_grid(world.player.global_position).distance_to(
            Vector2(23.5, 11.5)
        ) <= 0.0001
    )
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.FARM)

func test_pre_v2_farm_cells_are_rejected_without_migration() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    var legacy := GameSession.new(func() -> float: return 0.9).state()
    var legacy_cells: Array[Vector2i] = []
    for y in range(10, 15):
        for x in range(4, 10):
            legacy_cells.append(Vector2i(x, y))
    assert_eq(legacy_cells.size(), legacy["farm"].size())
    for index in legacy_cells.size():
        legacy["farm"][index]["cell"] = legacy_cells[index]
    assert_eq(repository.save(legacy), OK)

    # The codec is geometry-blind, so the save still decodes; the
    # current WorldContract farm order is the deterministic rejection seam.
    var loaded := repository.load()
    assert_eq(loaded["status"], &"loaded")
    assert_eq(
        SessionStateValidator.state_error(loaded["state"]),
        "farm[0].cell does not match the authored farm order",
    )

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    assert_true((title.get_node("Menu/Continue") as Button).disabled)
    assert_eq(title.selected_action(), &"new_game")
    assert_eq(title.status_text(), "Save is incompatible; start a New Game.")
    title.continue_requested.emit()
    await get_tree().process_frame
    assert_null(app.get_node_or_null("World"))
    assert_eq(
        repository.load()["state"]["farm"][0]["cell"],
        Vector2i(4, 10),
        "rejection must not migrate or rewrite the old farm geometry",
    )

func test_continue_restores_one_dry_night_and_wither_summary() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    var session := GameSession.new(func() -> float: return 0.9)
    var cells := WorldContract.farm_cells()
    assert_eq(session.hoe(cells[0]), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(cells[0]), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(session.hoe(cells[1]), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(cells[1]), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)

    var saved_state := session.state()
    assert_null(saved_state["farm"][0]["crop"])
    assert_eq(saved_state["farm"][1]["crop"]["dry_nights"], 1)
    assert_eq(saved_state["pending_morning_summary"]["crops_withered"], 1)
    assert_eq(SaveFileCodec.SCHEMA_VERSION, 6)
    assert_eq(repository.save(saved_state), OK)
    var save_file := FileAccess.open(TEST_PATH, FileAccess.READ)
    assert_not_null(save_file)
    if save_file == null:
        return
    var encoded_save := JSON.parse_string(save_file.get_as_text()) as Dictionary
    save_file.close()
    assert_eq(encoded_save["schema_version"], 6.0)
    var loaded := repository.load()
    assert_eq(loaded["status"], &"loaded")
    assert_eq(loaded["state"]["pending_morning_summary"]["crops_withered"], 1)

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    assert_false((title.get_node("Menu/Continue") as Button).disabled)
    title.continue_requested.emit()
    await get_tree().process_frame

    var world := _stop_world_clock(app)
    var restored := world._session.state()
    assert_eq(restored, saved_state)
    assert_null(restored["farm"][0]["crop"])
    assert_eq(restored["farm"][1]["crop"]["dry_nights"], 1)
    assert_eq(restored["pending_morning_summary"]["crops_withered"], 1)
    var summary := world.hud.get_node(
        "HudRoot/MorningSummaryPanel"
    ) as MorningSummaryPanel
    assert_true(summary.visible)
    assert_eq(
        summary.summary_state()["diary_line"],
        ContentRules.diary_line(int(restored["pending_morning_summary"]["next_day"])),
        "the restored pending summary renders the next day's diary",
    )

func test_continue_with_completed_finale_shows_result_screen() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    seeded["day"] = GameRules.MAX_DAY
    seeded["weather_history"] = []
    for _day in GameRules.MAX_DAY:
        seeded["weather_history"].append(&"sunny")
    seeded["shipped"] = {&"turnip": 4, &"potato": 3, &"pumpkin": 2, &"komatsuna": 0, &"eggplant": 0, &"melon": 0}
    seeded["pending_shipment"] = {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0}
    seeded["pending_morning_summary"] = null
    seeded["money"] = 505
    seeded["relationships"][&"shopkeeper"]["points"] = VillagerRules.FRIEND_POINTS
    seeded["relationships"][&"resident"]["points"] = VillagerRules.CLOSE_FRIEND_POINTS
    seeded["finale_triggered"] = true
    assert_true(session.restore_state(seeded))
    var completed := session.state()
    assert_eq(SessionStateValidator.state_error(completed), "")
    var expected := ContentRules.build_harvest_result(completed)
    assert_eq(expected["shipped_count"], 9)
    assert_eq(expected["shipped_value"], 645)
    assert_eq(expected["tier"], &"heart_of_harvest")
    assert_eq(expected["villager"], "Hana")
    assert_eq(repository.save(completed), OK)

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    assert_false((title.get_node("Menu/Continue") as Button).disabled)
    title.continue_requested.emit()

    assert_null(app.get_node_or_null("World"))
    var result := app.get_node("ResultScreen") as ResultScreen
    assert_true(result.visible)
    assert_eq(result.featured_villager_name(), expected["villager"])
    var result_state := result.result_state()
    assert_eq(result_state["hearts"][&"shopkeeper"], [true, true, false])
    assert_eq(result_state["hearts"][&"farmer"], [false, false, false])
    assert_eq(result_state["hearts"][&"resident"], [true, true, true])
    assert_eq(result_state["title"], expected["title"])
    assert_eq(
        result_state["tier_line"],
        expected["epilogue"],
        "completed-run Continue renders the tier epilogue",
    )
    assert_eq(
        result_state["stats"],
        [
            "%d" % int(expected["shipped_count"]),
            "%dG" % int(expected["shipped_value"]),
            "%dG" % int(expected["final_money"]),
        ],
    )
    var villagers: Dictionary = expected["villagers"]
    for id in range(VillagerRules.VillagerId.size()):
        var villager: Dictionary = villagers[VillagerRules.villager_key(id)]
        var key := VillagerRules.villager_key(id)
        var level_name: String = VillagerRules.RELATIONSHIP_DISPLAY_NAMES[
            VillagerRules.RELATIONSHIP_KEYS.find(villager["level"])
        ]
        assert_eq(result_state["names"][key], String(villager["name"]))
        assert_eq(result_state["levels"][key], level_name)
        assert_eq(result_state["quotes"][key], "“%s”" % String(villager["line"]))
        assert_eq(result_state["featured"][key], String(villager["name"]) == expected["villager"])
    assert_eq(result_state["save_status"], "")

func _seed_unfinished_day(repository: SaveRepository, day: int) -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    seeded["day"] = day
    seeded["weather"] = &"sunny"
    seeded["weather_history"] = []
    for _index in day:
        seeded["weather_history"].append(&"sunny")
    seeded["intro_acknowledged"] = true
    assert_eq(SessionStateValidator.state_error(seeded), "")
    assert_true(session.restore_state(seeded))
    assert_eq(repository.save(session.state()), OK)

func test_unfinished_day_five_save_defaults_to_continue_and_enter_resumes() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    _seed_unfinished_day(repository, 5)
    var existing_before: Dictionary = repository.load()["state"]

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    var continue_button := title.get_node("Menu/Continue") as Button
    var new_gradient := title.get_node("Menu/NewGame/Gradient") as Control
    var continue_gradient := title.get_node("Menu/Continue/Gradient") as Control
    var new_keycap := title.get_node("Menu/NewGame/Keycap") as Control
    var continue_keycap := title.get_node("Menu/Continue/Keycap") as Control
    assert_false(continue_button.disabled)
    assert_eq(title.selected_action(), &"continue")
    assert_false(new_gradient.visible)
    assert_true(continue_gradient.visible)
    assert_false(new_keycap.visible)
    assert_true(continue_keycap.visible)

    _push_action(title, &"ui_accept")
    await get_tree().process_frame

    var world := _stop_world_clock(app)
    assert_eq(world._session.state()["day"], 5)
    var still_saved := repository.load()
    assert_eq(still_saved["status"], &"loaded")
    assert_eq(still_saved["state"], existing_before)

func test_unfinished_save_explicit_new_game_still_launches_day_one() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    _seed_unfinished_day(repository, 5)
    var existing_before: Dictionary = repository.load()["state"]

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    assert_eq(title.selected_action(), &"continue")

    _push_action(title, &"move_down")
    assert_eq(title.selected_action(), &"new_game")
    _push_action(title, &"ui_accept")
    await get_tree().process_frame

    var world := _stop_world_clock(app)
    assert_eq(world._session.state()["day"], 1)
    var still_saved := repository.load()
    assert_eq(still_saved["status"], &"loaded")
    assert_eq(still_saved["state"], existing_before)

func test_completed_save_defaults_to_new_game_and_enter_starts_day_one() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    _seed_completed_save(repository)

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    var continue_button := title.get_node("Menu/Continue") as Button
    assert_false(continue_button.disabled)
    assert_eq(title.selected_action(), &"new_game")

    _push_action(title, &"ui_accept")
    await get_tree().process_frame

    assert_false((app.get_node("ResultScreen") as ResultScreen).visible)
    var world := _stop_world_clock(app)
    assert_eq(world._session.state()["day"], 1)

func test_completed_save_return_to_title_does_not_reenter_result() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    _seed_completed_save(repository)

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    var result := app.get_node("ResultScreen") as ResultScreen
    assert_eq(title.selected_action(), &"new_game")

    _push_action(title, &"move_up")
    assert_eq(title.selected_action(), &"continue")
    _push_action(title, &"ui_accept")
    await get_tree().process_frame
    assert_true(result.visible)
    assert_null(app.get_node_or_null("World"))

    _push_action(result, &"ui_cancel")
    await get_tree().process_frame
    assert_false(result.visible)
    assert_true(title.visible)
    assert_eq(title.selected_action(), &"new_game")

    _push_action(title, &"ui_accept")
    await get_tree().process_frame
    assert_false(result.visible)
    var world := _stop_world_clock(app)
    assert_eq(world._session.state()["day"], 1)

func _seed_completed_save(repository: SaveRepository) -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    seeded["day"] = GameRules.MAX_DAY
    seeded["weather_history"] = []
    for _day in GameRules.MAX_DAY:
        seeded["weather_history"].append(&"sunny")
    seeded["shipped"] = {&"turnip": 4, &"potato": 3, &"pumpkin": 2, &"komatsuna": 0, &"eggplant": 0, &"melon": 0}
    seeded["pending_shipment"] = {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0}
    seeded["pending_morning_summary"] = null
    seeded["money"] = 505
    seeded["finale_triggered"] = true
    assert_true(session.restore_state(seeded))
    assert_eq(repository.save(session.state()), OK)

func test_result_screen_keyboard_enter_and_esc_drive_app_flow() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    _seed_completed_save(repository)
    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    title.continue_requested.emit()
    await get_tree().process_frame
    var result := app.get_node("ResultScreen") as ResultScreen
    assert_true(result.visible)

    # Esc returns to the title without launching a world.
    _push_action(result, &"ui_cancel")
    await get_tree().process_frame
    assert_false(result.visible)
    assert_true((app.get_node("TitleScreen") as TitleScreen).visible)
    assert_null(app.get_node_or_null("World"))

    # Continue back to the result, then Enter starts a new game world.
    title.continue_requested.emit()
    await get_tree().process_frame
    assert_true((app.get_node("ResultScreen") as ResultScreen).visible)
    _push_action(result, &"ui_accept")
    await get_tree().process_frame
    assert_false((app.get_node("ResultScreen") as ResultScreen).visible)
    var world := _stop_world_clock(app)
    assert_not_null(world)
    assert_eq(world._session.state()["day"], 1)

func test_native_ui_roots_fill_the_1080p_canvas() -> void:
    # HPA-682 native roots draw at scale 1 on the full 1920x1080 canvas.
    var app := _spawn_app(SaveRepository.new(TEST_PATH))
    if app == null:
        return
    var canvas := Rect2(Vector2.ZERO, Vector2(UiSettings.WINDOW_SIZE))
    var title := app.get_node("TitleScreen") as TitleScreen
    var result := app.get_node("ResultScreen") as ResultScreen
    for root in [title, result] as Array[Control]:
        assert_eq(root.scale, Vector2.ONE)
        assert_eq(root.get_global_rect(), canvas)

    title.new_game_requested.emit()
    await get_tree().process_frame
    var world := _stop_world_clock(app)
    # HPA-681: the HUD layer is native; only its modal panels stay 3x.
    var hud_root := world.hud.get_node("HudRoot") as Control
    assert_eq(hud_root.scale, Vector2.ONE)
    assert_eq(hud_root.get_global_rect(), canvas)
    # HPA-682: Pause is rebuilt natively inside its code-built phone frame.
    # HPA-682 Phase 2: the Bag/Almanac/Calendar phone apps are native too.
    for panel_name in [
        "OnboardingOverlay",
        "PausePanel",
        "BagPanel",
        "AlmanacPanel",
        "CalendarPanel",
        "ShopPanel",
        "ShippingPanel",
        "DialoguePanel",
        "SettingsPanel",
        "SleepPanel",
        "MorningSummaryPanel",
        "MarketConfirmPanel",
        "TravelOverlay",
    ]:
        var modal := world.hud.get_node("HudRoot/%s" % panel_name) as Control
        assert_eq(modal.scale, Vector2.ONE)
        assert_eq(modal.get_global_rect(), canvas)
    var opening := world.hud.get_node("HudRoot/OnboardingOverlay/OpeningPanel") as Control
    assert_eq(opening.scale, Vector2.ONE)
    assert_eq(opening.get_global_rect(), canvas)

func test_save_warning_label_fills_its_row_and_stays_contained() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    var incompatible := GameSession.new(func() -> float: return 0.9).state()
    incompatible["day"] = GameRules.MAX_DAY + 1
    assert_eq(repository.save(incompatible), OK)

    var window := get_window()
    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    var status_pill := title.get_node("Menu/Status") as Control
    var status_row := title.get_node("Menu/Status/Row") as Control
    var status_label := title.get_node("Menu/Status/Row/Label") as Label
    var footer := title.get_node("Footer") as Control
    var continue_button := title.get_node("Menu/Continue") as Button
    assert_true(continue_button.disabled)
    assert_true(status_pill.visible)

    for window_size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
        window.size = window_size
        for locale in UiSettings.LANGUAGES:
            TranslationServer.set_locale(locale)
            for status in [
                "Save is incompatible; start a New Game.",
                "Save unavailable; start a New Game.",
            ]:
                title.set_continue_state(false, status)
                await get_tree().process_frame
                await get_tree().process_frame
                var where := "%s %s %s" % [window_size, locale, status]
                var canvas := title.get_global_rect()
                assert_true(
                    status_label.size.x > 400.0,
                    "%s: warning width %s must fill the row, not wrap one word" % [
                        where, status_label.size.x,
                    ],
                )
                assert_lte(
                    status_label.get_line_count(), 3,
                    "%s: %d lines must stay readable" % [
                        where, status_label.get_line_count(),
                    ],
                )
                assert_lte(
                    status_pill.get_global_rect().size.y, 160.0,
                    "%s: pill height %s must not displace the footer" % [
                        where, status_pill.get_global_rect().size.y,
                    ],
                )
                assert_true(
                    canvas.encloses(status_row.get_global_rect()),
                    "%s: warning row %s must stay inside the canvas" % [
                        where, status_row.get_global_rect(),
                    ],
                )
                assert_true(
                    canvas.encloses(footer.get_global_rect()),
                    "%s: footer %s must stay inside the canvas" % [
                        where, footer.get_global_rect(),
                    ],
                )
                assert_true(continue_button.disabled, "%s: Continue stays disabled" % where)
                assert_ne(title.status_text(), "")

func test_title_enter_keycap_marks_only_the_selected_action() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    var saved_session := GameSession.new(func() -> float: return 0.9)
    assert_eq(saved_session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(repository.save(saved_session.state()), OK)

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    var new_keycap := title.get_node_or_null("Menu/NewGame/Keycap") as Control
    var continue_keycap := title.get_node_or_null("Menu/Continue/Keycap") as Control
    assert_not_null(new_keycap)
    assert_not_null(continue_keycap)
    if new_keycap == null or continue_keycap == null:
        return
    assert_eq(title.selected_action(), &"continue")
    assert_false(new_keycap.visible)
    assert_true(continue_keycap.visible)

    _push_action(title, &"move_down")
    assert_eq(title.selected_action(), &"new_game")
    assert_true(new_keycap.visible)
    assert_false(continue_keycap.visible)

    _push_action(title, &"move_down")
    assert_eq(title.selected_action(), &"continue")
    assert_false(new_keycap.visible)
    assert_true(continue_keycap.visible)

func test_title_keyboard_skips_disabled_continue_and_enter_starts_new_game() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    var incompatible := GameSession.new(func() -> float: return 0.9).state()
    incompatible["day"] = GameRules.MAX_DAY + 1
    assert_eq(repository.save(incompatible), OK)

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    assert_eq(title.selected_action(), &"new_game")
    assert_eq(title.status_text(), "Save is incompatible; start a New Game.")
    _push_action(title, &"move_down")
    assert_eq(title.selected_action(), &"new_game")
    _push_action(title, &"ui_accept")
    await get_tree().process_frame
    assert_eq((app.get_node("World") as WorldShell)._session.state()["day"], 1)

func test_incompatible_slot_refuses_continue_but_new_game_still_launches() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    var incompatible := GameSession.new(func() -> float: return 0.9).state()
    incompatible["day"] = GameRules.MAX_DAY + 1
    assert_eq(repository.save(incompatible), OK)

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    var continue_button := title.get_node("Menu/Continue") as Button
    assert_true(continue_button.disabled)
    assert_ne(title.status_text(), "")

    # Bypass the disabled Button and prove AppRoot itself refuses the launch.
    title.continue_requested.emit()
    await get_tree().process_frame
    assert_null(app.get_node_or_null("World"))

    title.new_game_requested.emit()
    await get_tree().process_frame
    var world := _stop_world_clock(app)
    assert_eq(world._session.state()["day"], 1)

    var still_incompatible := repository.load()
    assert_eq(still_incompatible["status"], &"loaded")
    assert_ne(SessionStateValidator.state_error(still_incompatible["state"]), "")

func test_schema_4_save_is_unavailable_and_new_game_still_launches() -> void:
    var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
    assert_not_null(file)
    if file == null:
        return
    file.store_string(JSON.stringify({
        "schema_version": SaveFileCodec.SCHEMA_VERSION - 1,
        "state": GameSession.new(func() -> float: return 0.9).state(),
    }))
    file.close()

    var repository := SaveRepository.new(TEST_PATH)
    var loaded := repository.load()
    assert_eq(loaded["status"], &"invalid")
    assert_eq(loaded["error"], "Unsupported save schema")

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    assert_true((title.get_node("Menu/Continue") as Button).disabled)
    assert_eq(title.selected_action(), &"new_game")
    assert_eq(title.status_text(), "Save unavailable; start a New Game.")
    title.continue_requested.emit()
    await get_tree().process_frame
    assert_null(app.get_node_or_null("World"))

    title.new_game_requested.emit()
    await get_tree().process_frame
    assert_eq(_stop_world_clock(app)._session.state()["day"], 1)

func test_save_missing_ownership_disables_continue_and_refuses_launch() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    var missing := GameSession.new(func() -> float: return 0.9).state()
    missing.erase("owned_tools")
    assert_eq(repository.save(missing), OK)

    # The codec is field-blind, so the slot still loads...
    var loaded := repository.load()
    assert_eq(loaded["status"], &"loaded")
    assert_ne(SessionStateValidator.state_error(loaded["state"]), "")

    # ...and AppRoot classifies the rejection as incompatible, never as
    # the "Save unavailable" codec/I/O failure.
    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    var continue_button := title.get_node("Menu/Continue") as Button
    assert_true(continue_button.disabled)
    assert_eq(title.selected_action(), &"new_game")
    assert_eq(title.status_text(), "Save is incompatible; start a New Game.")

    # Bypass the disabled Button and prove AppRoot itself refuses the launch.
    title.continue_requested.emit()
    await get_tree().process_frame
    assert_null(app.get_node_or_null("World"))

func test_unknown_owned_tool_takes_the_same_incompatible_path() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    var non_boolean := GameSession.new(func() -> float: return 0.9).state()
    non_boolean["owned_tools"] = ["golden_hoe"]
    assert_eq(repository.save(non_boolean), OK)
    var loaded := repository.load()
    assert_eq(loaded["status"], &"loaded")
    assert_ne(SessionStateValidator.state_error(loaded["state"]), "")

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    assert_true((title.get_node("Menu/Continue") as Button).disabled)
    assert_eq(title.status_text(), "Save is incompatible; start a New Game.")

    title.continue_requested.emit()
    await get_tree().process_frame
    assert_null(app.get_node_or_null("World"))

func test_missing_save_disables_continue_and_refuses_launch() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    var continue_button := title.get_node("Menu/Continue") as Button
    assert_true(continue_button.disabled)
    assert_eq(title.selected_action(), &"new_game")

    title.continue_requested.emit()
    await get_tree().process_frame
    assert_null(app.get_node_or_null("World"))

func test_malformed_file_disables_continue_and_refuses_launch() -> void:
    var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
    assert_not_null(file)
    if file == null:
        return
    file.store_string("{broken")
    file.close()

    var repository := SaveRepository.new(TEST_PATH)
    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    var continue_button := title.get_node("Menu/Continue") as Button
    assert_true(continue_button.disabled)
    assert_eq(title.selected_action(), &"new_game")
    assert_ne(title.status_text(), "")

    title.continue_requested.emit()
    await get_tree().process_frame
    assert_null(app.get_node_or_null("World"))

func test_new_game_keeps_valid_existing_slot_unchanged() -> void:
    var repository := SaveRepository.new(TEST_PATH)
    var saved_session := GameSession.new(func() -> float: return 0.9)
    assert_eq(saved_session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    var saved_state := saved_session.state()
    assert_eq(repository.save(saved_state), OK)
    var existing_before: Dictionary = repository.load()["state"]

    var app := _spawn_app(repository)
    if app == null:
        return
    var title := app.get_node("TitleScreen") as TitleScreen
    title.new_game_requested.emit()
    await get_tree().process_frame

    var world := _stop_world_clock(app)
    assert_eq(world._session.state()["day"], 1)
    var existing := repository.load()
    assert_eq(existing["status"], &"loaded")
    assert_eq(existing["state"], existing_before)

func test_title_result_and_opening_render_as_native_1080p_controls() -> void:
    var app := _spawn_app(SaveRepository.new(TEST_PATH))
    if app == null:
        return
    var canvas := Rect2(Vector2.ZERO, Vector2(UiSettings.WINDOW_SIZE))
    var title := app.get_node("TitleScreen") as TitleScreen
    var result := app.get_node("ResultScreen") as ResultScreen
    for root in [title, result] as Array[Control]:
        assert_eq(root.scale, Vector2.ONE)
        assert_eq(root.get_global_rect(), canvas)

    var new_game := title.get_node_or_null("Menu/NewGame") as Button
    var continue_button := title.get_node_or_null("Menu/Continue") as Button
    assert_not_null(new_game)
    assert_not_null(continue_button)
    if new_game != null and continue_button != null:
        assert_false(new_game.disabled)
        assert_true(continue_button.disabled)
    assert_not_null(title.get_node_or_null("Menu/Status/Row/Label") as Label)
    assert_not_null(result.get_node_or_null("Actions/NewGame") as Button)
    assert_not_null(result.get_node_or_null("Actions/ReturnToTitle") as Button)

    title.new_game_requested.emit()
    await get_tree().process_frame
    var world := _stop_world_clock(app)
    var overlay := world.hud.get_node("HudRoot/OnboardingOverlay") as Control
    assert_eq(overlay.scale, Vector2.ONE)
    assert_eq(overlay.get_global_rect(), canvas)
    var opening := overlay.get_node("OpeningPanel") as Control
    assert_true(opening.visible)
    assert_eq(opening.scale, Vector2.ONE)
    assert_eq(opening.get_global_rect(), canvas)
