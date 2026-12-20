# godot-e2e smoke: launch the app, start a new game from the title screen,
# and confirm the live World appears.
extends GdUnitE2ETestSuite

const DAY := (
	"/root/AppRoot/World/GameHud/HudRoot/Chrome/ClockCard/Surface/Body/Row/Meta/DayTag/DayRow/Day"
)

func test_new_game_reaches_world() -> void:
	var options := E2ELaunchOptions.new()
	options.scene_path = "res://scenes/app/app.tscn"
	# gdUnit's click_node coordinates are logical viewport coordinates. Keep
	# this fixture windowed so the 1920x1080 window matches the base viewport
	# 1:1 (CI's xvfb screen is 1920x1080, so the window never shrinks).
	var settings_path := create_temp_dir("phoenix-settings-e2e") + "/settings.cfg"
	var settings := ConfigFile.new()
	settings.set_value("ui", "fullscreen", false)
	assert_int(settings.save(settings_path)).is_equal(OK)
	OS.set_environment("PHOENIX_SETTINGS_PATH", settings_path)
	var game := await launch_game(options)
	OS.unset_environment("PHOENIX_SETTINGS_PATH")
	if game == null or is_failure():
		return

	assert_bool(await game.wait_for_node("/root/AppRoot/TitleScreen", 10.0)).is_true()
	if is_failure():
		return

	assert_bool(await game.click_node("/root/AppRoot/TitleScreen/Menu/NewGame")).is_true()
	if is_failure():
		return

	assert_bool(await game.wait_for_node("/root/AppRoot/World", 10.0)).is_true()


func test_unfinished_save_enter_resumes_seeded_day() -> void:
	var save_path := create_temp_dir("phoenix-save-e2e") + "/save.json"
	var session := GameSession.new()
	var seeded := session.state()
	seeded["day"] = 5
	seeded["weather"] = &"sunny"
	seeded["weather_history"] = []
	for _index in 5:
		seeded["weather_history"].append(&"sunny")
	seeded["intro_acknowledged"] = true
	assert_str(SessionStateValidator.state_error(seeded)).is_empty()
	assert_bool(session.restore_state(seeded)).is_true()
	assert_int(SaveRepository.new(save_path).save(session.state())).is_equal(OK)

	var options := E2ELaunchOptions.new()
	options.scene_path = "res://scenes/app/app.tscn"
	var settings_path := create_temp_dir("phoenix-settings-e2e") + "/settings.cfg"
	var settings := ConfigFile.new()
	settings.set_value("ui", "fullscreen", false)
	settings.set_value("ui", "language", "en")
	assert_int(settings.save(settings_path)).is_equal(OK)
	OS.set_environment("PHOENIX_SAVE_PATH", save_path)
	OS.set_environment("PHOENIX_SETTINGS_PATH", settings_path)
	var game := await launch_game(options)
	OS.unset_environment("PHOENIX_SAVE_PATH")
	OS.unset_environment("PHOENIX_SETTINGS_PATH")
	if game == null or is_failure():
		return

	assert_bool(
		await game.wait_for_node("/root/AppRoot/TitleScreen", 10.0)
	).is_true()
	assert_str(
		await game.call_method("/root/AppRoot/TitleScreen", "selected_action")
	).is_equal("continue")
	assert_bool(await game.input_key(KEY_ENTER, true)).is_true()
	assert_bool(await game.input_key(KEY_ENTER, false)).is_true()
	assert_bool(await game.wait_for_node("/root/AppRoot/World", 10.0)).is_true()
	assert_bool(await game.wait_for_property(DAY, "text", "Fri 5 Mar", 10.0)).is_true()

	var reread := SaveRepository.new(save_path).load()
	assert_str(String(reread["status"])).is_equal("loaded")
	assert_int(int(reread["state"]["day"])).is_equal(5)


# HPA-1137: real keys through the live app. One Enter advances exactly one
# page (the prologue stays up), then Esc skips straight to a normal Day 1
# without opening Pause, and the world input gate is open again.
func test_new_game_enter_advances_a_typed_page_and_escape_skips_to_day_one() -> void:
	var hud := "/root/AppRoot/World/GameHud/HudRoot"
	var overlay := hud + "/OnboardingOverlay"
	var chrome := hud + "/Chrome"
	var options := E2ELaunchOptions.new()
	options.scene_path = "res://scenes/app/app.tscn"
	var save_path := create_temp_dir("phoenix-save-e2e") + "/save.json"
	var settings_path := create_temp_dir("phoenix-settings-e2e") + "/settings.cfg"
	var settings := ConfigFile.new()
	settings.set_value("ui", "fullscreen", false)
	settings.set_value("ui", "language", "en")
	assert_int(settings.save(settings_path)).is_equal(OK)
	OS.set_environment("PHOENIX_SAVE_PATH", save_path)
	OS.set_environment("PHOENIX_SETTINGS_PATH", settings_path)
	var game := await launch_game(options)
	OS.unset_environment("PHOENIX_SAVE_PATH")
	OS.unset_environment("PHOENIX_SETTINGS_PATH")
	if game == null or is_failure():
		return

	assert_bool(await game.click_node("/root/AppRoot/TitleScreen/Menu/NewGame")).is_true()
	assert_bool(await game.wait_for_node("/root/AppRoot/World", 10.0)).is_true()
	assert_bool(
		await game.wait_for_property(overlay + "/OpeningPanel", "visible", true, 10.0)
	).is_true()
	assert_int(int(await game.get_property(overlay, "_line_index"))).is_equal(0)

	# HPA-1250: page 1 types itself out, then one Enter advances. The
	# finish-first Enter is timing-sensitive over the bridge, so
	# test_vn_surfaces.gd covers it deterministically instead.
	assert_bool(await _wait_for_call_value(game, overlay, "is_line_revealed", true, 10.0)).is_true()
	assert_bool(await game.input_key(KEY_ENTER, true)).is_true()
	assert_bool(await game.input_key(KEY_ENTER, false)).is_true()
	assert_bool(await game.wait_for_property(overlay, "_line_index", 1, 10.0)).is_true()
	assert_bool(await game.get_property(overlay + "/OpeningPanel", "visible")).is_true()

	assert_bool(await game.input_key(KEY_ESCAPE, true)).is_true()
	assert_bool(await game.input_key(KEY_ESCAPE, false)).is_true()
	assert_bool(
		await game.wait_for_property(overlay + "/OpeningPanel", "visible", false, 10.0)
	).is_true()
	assert_bool(await game.get_property(hud + "/PausePanel", "visible")).is_false()
	assert_str(
		await game.get_property(
			chrome + "/ClockCard/Surface/Body/Row/Meta/DayTag/DayRow/Day", "text"
		)
	).is_equal("Mon 1 Mar")
	assert_str(
		await game.get_property(chrome + "/TopRight/Money/Row/Value", "text")
	).is_equal("¥15,000")
	assert_str(
		await game.get_property(chrome + "/SeedCard/Row/Tile/Badge/Count", "text")
	).is_equal("×3")

	# The shell's single input gate is open again, with no timed wait to flake on
	# a loaded host; real movement is covered by gameplay_day_one_test.
	assert_bool(
		await game.wait_for_property("/root/AppRoot/World", "_world_input_enabled", true, 5.0)
	).is_true()


func _wait_for_call_value(game, path: String, method: String, expected: Variant, timeout := 5.0) -> Variant:
	var deadline_msec := Time.get_ticks_msec() + int(timeout * 1000.0)
	var value: Variant = await game.call_method(path, method)
	while value != expected and Time.get_ticks_msec() < deadline_msec:
		await game.wait_seconds(0.1)
		value = await game.call_method(path, method)
	return value
