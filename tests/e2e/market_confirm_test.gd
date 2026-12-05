extends GdUnitE2ETestSuite

const WORLD := "/root/AppRoot/World"
const GAME_HUD := WORLD + "/GameHud"
const HUD := GAME_HUD + "/HudRoot"
const MARKET_PANEL := HUD + "/MarketConfirmPanel"
const PLAYER := WORLD + "/%Player"
const REPORT := HUD + "/MonthReportPanel"
const SUMMARY := HUD + "/MorningSummaryPanel"
## 31 March, the first Harvest Market day.
const MARKET_DAY := 31
const RIGHT := WorldMath.Facing.RIGHT
const DOWN := WorldMath.Facing.DOWN

var _save_path := ""

func _seed_market_day_save(path: String) -> void:
	var session := GameSession.new(func() -> float: return 0.9)
	var seeded := session.state()
	seeded["day"] = MARKET_DAY
	seeded["weather_history"] = []
	for _day in MARKET_DAY:
		seeded["weather_history"].append(&"sunny")
	seeded["intro_acknowledged"] = true
	assert_str(SessionStateValidator.state_error(seeded)).is_empty()
	assert_bool(session.restore_state(seeded)).is_true()
	assert_int(SaveRepository.new(path).save(session.state())).is_equal(OK)

func _stand_at_target(game, target: Vector2i, facing: int) -> void:
	var offset: Vector2i = WorldMath.TARGET_OFFSETS[facing]
	var grid := Vector2(target - offset) + Vector2(0.5, 0.5)
	assert_bool(
		await game.set_property(
			PLAYER, "global_position", WorldMath.grid_to_world(grid)
		)
	).is_true()
	assert_bool(await game.set_property(PLAYER, "facing", facing)).is_true()
	assert_that(
		await game.call_method(PLAYER, "current_target_cell")
	).is_equal(target)

func _tap_key(game, keycode: Key, physical := true) -> void:
	assert_bool(await game.input_key(keycode, true, physical)).is_true()
	assert_bool(await game.input_key(keycode, false, physical)).is_true()

func test_market_day_cancel_then_confirm_shows_the_report_and_wakes_on_april_first() -> void:
	var options := E2ELaunchOptions.new()
	options.scene_path = "res://scenes/app/app.tscn"
	_save_path = create_temp_dir("phoenix-save-e2e") + "/save.json"
	_seed_market_day_save(_save_path)
	var settings_path := create_temp_dir("phoenix-settings-e2e") + "/settings.cfg"
	var settings := ConfigFile.new()
	settings.set_value("ui", "fullscreen", false)
	settings.set_value("ui", "language", "en")
	assert_int(settings.save(settings_path)).is_equal(OK)
	OS.set_environment("PHOENIX_SAVE_PATH", _save_path)
	OS.set_environment("PHOENIX_SETTINGS_PATH", settings_path)
	var game := await launch_game(options)
	OS.unset_environment("PHOENIX_SAVE_PATH")
	OS.unset_environment("PHOENIX_SETTINGS_PATH")
	if game == null or is_failure():
		return

	assert_bool(await game.click_node("/root/AppRoot/TitleScreen/Menu/Continue")).is_true()
	assert_bool(await game.wait_for_node(WORLD, 10.0)).is_true()
	assert_bool(await game.set_property(WORLD, "clock_running", false)).is_true()

	await _stand_at_target(game, WorldContract.TRUCK_CELL, RIGHT)
	await _tap_key(game, KEY_E)
	# HPA-1273: E opens the truck card with Town first; a real Enter drives.
	assert_bool(
		await game.wait_for_property(HUD + "/TruckPanel", "visible", true, 5.0)
	).is_true()
	await _tap_key(game, KEY_ENTER, false)
	assert_bool(await game.wait_for_node(WORLD + "/TownMap", 5.0)).is_true()
	var deadline_msec := Time.get_ticks_msec() + 10000
	while bool(await game.call_method(GAME_HUD, "has_blocking_modal")):
		if Time.get_ticks_msec() >= deadline_msec:
			break
		await game.wait_seconds(0.1)
	assert_bool(await game.call_method(GAME_HUD, "has_blocking_modal")).is_false()

	await _stand_at_target(game, TownContract.MARKET_CELL, DOWN)
	await _tap_key(game, KEY_E)
	assert_bool(
		await game.wait_for_property(MARKET_PANEL, "visible", true, 5.0)
	).is_true()
	var seeded_reread := SaveRepository.new(_save_path).load()
	assert_int(int(seeded_reread["state"]["day"])).is_equal(MARKET_DAY)

	await _tap_key(game, KEY_ESCAPE, false)
	assert_bool(
		await game.wait_for_property(MARKET_PANEL, "visible", false, 5.0)
	).is_true()
	assert_bool(await game.get_property(WORLD, "_world_input_enabled")).is_true()
	assert_that(SaveRepository.new(_save_path).load()).is_equal(seeded_reread)

	await _tap_key(game, KEY_E)
	assert_bool(
		await game.wait_for_property(MARKET_PANEL, "visible", true, 5.0)
	).is_true()
	await _tap_key(game, KEY_ENTER, false)
	assert_bool(
		await game.wait_for_property(REPORT, "visible", true, 15.0)
	).is_true()
	assert_bool(await game.wait_for_node(WORLD + "/FarmMap", 5.0)).is_true()
	# The market saves the next morning once, with the report still to show.
	var market_save := SaveRepository.new(_save_path).load()
	assert_int(int(market_save["state"]["day"])).is_equal(MARKET_DAY + 1)
	assert_that(
		market_save["state"]["pending_morning_summary"]["month_shipped"]
	).is_not_null()

	# Enter starts 1 April: the report gives way to the morning summary,
	# and a second Enter opens the day.
	await _tap_key(game, KEY_ENTER, false)
	assert_bool(
		await game.wait_for_property(REPORT, "visible", false, 5.0)
	).is_true()
	assert_bool(
		await game.wait_for_property(SUMMARY, "visible", true, 5.0)
	).is_true()
	await _tap_key(game, KEY_ENTER, false)
	assert_bool(
		await game.wait_for_property(SUMMARY, "visible", false, 5.0)
	).is_true()
	assert_bool(await game.get_property(WORLD, "_world_input_enabled")).is_true()
