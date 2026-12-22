extends GutTest

const MARKET_DAY := 31
const TITLE_ART := preload("res://assets/ui/backgrounds/title.png")
const LOCALES := ["en", "zh_TW", "ja"]

func after_each() -> void:
	TranslationServer.set_locale("en")
	get_window().size = UiSettings.WINDOW_SIZE

class UnhandledSpy:
	extends Node
	var presses: Array[StringName] = []

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventAction and event.pressed:
			presses.append(event.action)

func _spawn_panel(scene: String) -> Control:
	get_window().size = UiSettings.WINDOW_SIZE
	var panel := (load(scene) as PackedScene).instantiate() as Control
	assert_not_null(panel)
	if panel == null:
		return null
	add_child_autoqfree(panel)
	panel.visible = true
	return panel

func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

func _relative_luminance(color: Color) -> float:
	var linear: Array[float] = []
	for channel in [color.r, color.g, color.b]:
		linear.append(
			channel / 12.92 if channel <= 0.04045
			else pow((channel + 0.055) / 1.055, 2.4)
		)
	return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]

func _contrast_ratio(first: Color, second: Color) -> float:
	var first_luminance := _relative_luminance(first)
	var second_luminance := _relative_luminance(second)
	return (
		(maxf(first_luminance, second_luminance) + 0.05)
		/ (minf(first_luminance, second_luminance) + 0.05)
	)

func _frame(panel: Control) -> PhoneFrame:
	if panel is PhoneFrame:
		return panel as PhoneFrame
	return panel.find_child("PhoneFrame", true, false) as PhoneFrame

func _screen(panel: Control) -> Control:
	var frame := _frame(panel)
	assert_not_null(frame)
	if frame == null:
		return null
	return frame.get_node("Screen") as Control

func _screen_rect(panel: Control) -> Rect2:
	var screen := _screen(panel)
	assert_not_null(screen)
	if screen == null:
		return Rect2()
	return screen.get_global_rect()

func _scroll_clip(control: Control) -> ScrollContainer:
	var ancestor := control.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			return ancestor as ScrollContainer
		ancestor = ancestor.get_parent()
	return null

func _containment_report(panel: Control) -> Dictionary:
	var report := {"offenders": [] as Array[String], "checked": 0}
	var screen := _screen(panel)
	if screen == null:
		return report
	var screen_rect := screen.get_global_rect()
	for control in panel.find_children("*", "Control", true, false) as Array[Control]:
		if control == screen or control.is_ancestor_of(screen):
			continue
		if not control.is_visible_in_tree():
			continue
		var rect := control.get_global_rect()
		if screen.is_ancestor_of(control):
			var clip := _scroll_clip(control)
			if clip != null and screen_rect.encloses(clip.get_global_rect()):
				continue
			if not rect.has_area():
				continue
			report["checked"] += 1
			if not screen_rect.encloses(rect):
				(report["offenders"] as Array[String]).append(
					"%s(%s) %s outside %s" % [
						control.name, control.get_class(), rect, screen_rect,
					]
				)
		elif (control is Button or control is Label) and rect.has_area():
			report["checked"] += 1
			(report["offenders"] as Array[String]).append(
				"%s(%s) detached at %s" % [control.name, control.get_class(), rect]
			)
	return report

func _assert_controls_inside(panel: Control, context: String) -> void:
	var report := _containment_report(panel)
	assert_gt(
		report["checked"] as int, 0, "%s found no visible controls to check" % context
	)
	assert_eq(
		report["offenders"] as Array[String],
		[] as Array[String],
		"%s has controls painting outside the phone screen" % context,
	)

func _click_at(global_pos: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = global_pos
	get_viewport().push_input(press)
	await get_tree().process_frame
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = global_pos
	get_viewport().push_input(release)
	await get_tree().process_frame

func _click(control: Control) -> void:
	await _click_at(control.get_global_rect().get_center())

func _press_at_release_outside(global_pos: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = global_pos
	get_viewport().push_input(press)
	await get_tree().process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(40, 40)
	get_viewport().push_input(motion)
	await get_tree().process_frame
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = Vector2(40, 40)
	get_viewport().push_input(release)
	await get_tree().process_frame

func _press(action: StringName) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	get_viewport().push_input(press)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	get_viewport().push_input(release)
	await get_tree().process_frame

func _press_physical_key(keycode: Key, shift := false) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = pressed
		key.shift_pressed = shift
		get_viewport().push_input(key)
	await get_tree().process_frame

func _press_and_release_outside(control: Control) -> void:
	var center := control.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = center
	get_viewport().push_input(press)
	await get_tree().process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(40, 40)
	get_viewport().push_input(motion)
	await get_tree().process_frame
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = Vector2(40, 40)
	get_viewport().push_input(release)
	await get_tree().process_frame

func _morning_summary() -> Dictionary:
	return {
		"completed_day": 3,
		"next_day": 4,
		"crops_advanced": 2,
		"crops_withered": 0,
		"next_weather": GameRules.weather_key(GameRules.Weather.RAINY),
		"stamina_restored": GameRules.MAX_STAMINA,
		"shipments": [{"item": &"turnip", "quantity": 2, "amount": 7000}],
		"shipping_income": 7000,
		"money_after_shipping": 22000,
	}

func _sleep_panel(day: int = 4) -> SleepPanel:
	var sleep := _spawn_panel("res://scenes/ui/sleep_panel.tscn") as SleepPanel
	if sleep == null:
		return null
	sleep.present({"day": day})
	return sleep

func _morning_panel(summary: Dictionary = {}) -> MorningSummaryPanel:
	var panel := _spawn_panel(
		"res://scenes/ui/morning_summary_panel.tscn"
	) as MorningSummaryPanel
	if panel == null:
		return null
	panel.present(_morning_summary() if summary.is_empty() else summary)
	return panel

func _pause_panel() -> PausePanel:
	var pause := _spawn_panel("res://scenes/ui/pause_panel.tscn") as PausePanel
	if pause == null:
		return null
	pause.set_status_time("09:20")
	pause.set_day_weather(3, GameRules.weather_key(GameRules.Weather.SUNNY))
	return pause

func _stylebox(control: Control) -> StyleBoxFlat:
	return control.get_theme_stylebox("panel") as StyleBoxFlat

func _bottom_box(panel: Control) -> StyleBoxFlat:
	var bottom := _frame(panel).find_child("BottomBar", true, false) as PanelContainer
	assert_not_null(bottom)
	if bottom == null:
		return null
	return _stylebox(bottom)

func _home_bar_box(panel: Control) -> StyleBoxFlat:
	var bar := _frame(panel).find_child("Bar", true, false) as Panel
	assert_not_null(bar)
	if bar == null:
		return null
	return _stylebox(bar)

func _status_time_label(panel: Control) -> Label:
	return _frame(panel).find_child("Time", true, false) as Label

func test_phone_frame_backplate_covers_status_row_and_home_indicator() -> void:
	var frame := PhoneFrame.new()
	add_child_autoqfree(frame)
	assert_true(frame.has_method("set_screen_backplate"), "backplate mount API")
	if not frame.has_method("set_screen_backplate"):
		return
	frame.call("set_screen_backplate", TITLE_ART)
	await _settle()
	var backplate := frame.get_node_or_null("Backplate") as TextureRect
	assert_not_null(backplate, "backplate texture rect mounts on the frame")
	if backplate == null:
		return
	assert_true(backplate.visible)
	assert_eq(backplate.texture, TITLE_ART)
	var screen := frame.get_node("Screen") as Control
	var screen_rect := screen.get_global_rect()
	assert_almost_eq(backplate.get_global_rect().position.x, screen_rect.position.x, 0.5)
	assert_almost_eq(backplate.get_global_rect().position.y, screen_rect.position.y, 0.5)
	assert_almost_eq(backplate.get_global_rect().end.x, screen_rect.end.x, 0.5)
	assert_almost_eq(backplate.get_global_rect().end.y, screen_rect.end.y, 0.5)
	var status := frame.find_child("StatusBar", true, false) as Control
	var home := frame.find_child("HomeIndicator", true, false) as Control
	assert_true(
		backplate.get_global_rect().encloses(status.get_global_rect())
		and backplate.get_global_rect().encloses(home.get_global_rect()),
		"wallpaper runs behind the status row and home indicator",
	)
	var screen_box := _stylebox(screen)
	assert_true(screen_box.bg_color.a < 0.05, "screen clears so wallpaper shows")
	var time := _status_time_label(frame)
	assert_eq(
		time.get_theme_color("font_color"),
		UiStyle.CARD,
		"status ink turns light over wallpaper",
	)

func test_phone_frame_flat_backplate_tints_whole_screen_for_alarm_surface() -> void:
	var frame := PhoneFrame.new()
	add_child_autoqfree(frame)
	assert_true(frame.has_method("set_screen_backplate"), "flat fill API")
	if not frame.has_method("set_screen_backplate"):
		return
	var alarm_ink := Color("141a2b")
	frame.call("set_screen_backplate", null, alarm_ink, UiStyle.CARD, Color("5a6584"))
	await _settle()
	var screen := frame.get_node("Screen") as Control
	assert_eq(_stylebox(screen).bg_color, alarm_ink, "flat fill tints the whole screen")
	var backplate := frame.get_node_or_null("Backplate") as TextureRect
	if backplate != null:
		assert_false(backplate.visible, "flat fill needs no texture")
	var bottom := frame.find_child("BottomBar", true, false) as PanelContainer
	var bottom_box := _stylebox(bottom)
	assert_true(bottom_box.bg_color.a < 0.05, "home strip stays on the dark surface")
	var home_bar := frame.find_child("Bar", true, false) as Panel
	assert_eq(_stylebox(home_bar).bg_color, Color("5a6584"), "slate home bar")
	var time := _status_time_label(frame)
	assert_eq(time.get_theme_color("font_color"), UiStyle.CARD)

func test_phone_frame_clear_backplate_restores_light_chrome() -> void:
	var frame := PhoneFrame.new()
	add_child_autoqfree(frame)
	assert_true(
		frame.has_method("set_screen_backplate")
		and frame.has_method("clear_screen_backplate"),
		"backplate lifecycle API",
	)
	if not frame.has_method("clear_screen_backplate"):
		return
	frame.call("set_screen_backplate", null, Color("141a2b"))
	frame.call("clear_screen_backplate")
	await _settle()
	var screen := frame.get_node("Screen") as Control
	assert_eq(_stylebox(screen).bg_color, UiStyle.SOFT, "screen returns to light surface")
	var bottom := frame.find_child("BottomBar", true, false) as PanelContainer
	var bottom_box := _stylebox(bottom)
	assert_eq(bottom_box.bg_color, UiStyle.CARD, "bottom bar restores the card fill")
	assert_eq(bottom_box.get_border_width(SIDE_TOP), 1, "hairline returns")
	var home_bar := frame.find_child("Bar", true, false) as Panel
	assert_eq(_stylebox(home_bar).bg_color, UiStyle.LINE, "home bar restores light")
	var time := _status_time_label(frame)
	assert_eq(time.get_theme_color("font_color"), UiStyle.INK)

func test_phone_frame_status_time_can_hide_on_lock_surfaces() -> void:
	var frame := PhoneFrame.new()
	add_child_autoqfree(frame)
	frame.set_status_time("06:00")
	assert_true(frame.has_method("set_status_time_visible"), "lock clock toggle")
	if not frame.has_method("set_status_time_visible"):
		return
	frame.call("set_status_time_visible", false)
	await _settle()
	var time := _status_time_label(frame)
	assert_false(time.visible, "lock surfaces hide the redundant status clock")
	assert_eq(frame.status_time_text(), "06:00", "time still tracked for tests")
	frame.call("set_status_time_visible", true)
	assert_true(time.visible)

func test_phone_frame_status_paused_replaces_the_clock_with_two_bars() -> void:
	var frame := PhoneFrame.new()
	add_child_autoqfree(frame)
	frame.set_status_time("06:00")
	await _settle()
	assert_true(frame.has_method("set_status_paused"), "status pause toggle")
	if not frame.has_method("set_status_paused"):
		return
	var pause_mark := frame.find_child("PauseMark", true, false) as Control
	var time := _status_time_label(frame)
	assert_not_null(pause_mark, "status bar carries the pause mark")
	assert_not_null(time)
	if pause_mark == null or time == null:
		return
	assert_false(pause_mark.visible, "a fresh frame shows the clock")
	assert_true(time.visible)
	frame.call("set_status_paused", true)
	await _settle()
	assert_true(pause_mark.visible, "paused frame shows the pause mark")
	assert_false(time.visible, "paused frame hides the status clock")
	assert_eq(frame.status_time_text(), "06:00", "the status clock text is kept")
	var bars := pause_mark.find_children("*", "Panel", true, false) as Array[Node]
	assert_eq(bars.size(), 2, "pause mark is two bars")
	if bars.size() == 2:
		var first := bars[0] as Panel
		var second := bars[1] as Panel
		assert_eq(first.size, Vector2(7, 20), "first pause bar is 7x20")
		assert_eq(second.size, Vector2(7, 20), "second pause bar is 7x20")
		assert_almost_eq(
			second.get_global_rect().position.x - first.get_global_rect().end.x,
			6.0,
			0.5,
			"pause bars sit 6 px apart",
		)
		for bar in bars:
			var box := _stylebox(bar as Control)
			assert_eq(box.bg_color, UiStyle.INK, "pause bars start in ink")
			assert_gt(box.corner_radius_top_left, 0, "pause bars are rounded")
		frame.call("set_screen_backplate", TITLE_ART)
		await _settle()
		for bar in bars:
			assert_eq(
				_stylebox(bar as Control).bg_color,
				UiStyle.CARD,
				"pause bars take the white status tint over a backplate",
			)
	frame.call("set_status_paused", false)
	await _settle()
	assert_true(time.visible, "unpausing restores the clock")
	assert_false(pause_mark.visible)
	assert_eq(frame.status_time_text(), "06:00")

func test_unheaded_phone_frame_keeps_hidden_header_and_status_row_across_locales() -> void:
	var frame := PhoneFrame.new()
	add_child_autoqfree(frame)
	frame.set_status_time("06:00")
	await _settle()
	var app_bar := frame.find_child("AppBar", true, false) as Control
	var jp := frame.find_child("JpSubtitle", true, false) as Control
	var gradient := frame.find_child("Gradient", true, false) as Control
	var time := _status_time_label(frame)
	assert_not_null(app_bar)
	assert_not_null(jp)
	assert_not_null(gradient)
	assert_not_null(time)
	if app_bar == null or jp == null or gradient == null or time == null:
		return
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		await _settle()
		assert_false(
			app_bar.visible,
			"%s: a wallpaper-only surface never grows an app header" % locale,
		)
		assert_false(
			jp.visible,
			"%s: no decorative JP kicker without an app header" % locale,
		)
		assert_false(gradient.visible, "%s: no header gradient without a header" % locale)
		assert_eq(time.text, "06:00", "%s: the status clock is untouched" % locale)
		assert_eq(
			time.get_theme_color("font_color"),
			UiStyle.INK,
			"%s: the light status ink is untouched" % locale,
		)

func test_pause_wallpaper_runs_behind_status_row_and_home_indicator() -> void:
	var pause := _pause_panel()
	if pause == null:
		return
	await _settle()
	var frame := _frame(pause)
	var backplate := frame.get_node_or_null("Backplate") as TextureRect
	assert_not_null(backplate, "pause mounts a wallpaper backplate")
	if backplate == null:
		return
	assert_true(backplate.visible)
	assert_not_null(backplate.texture)
	var status := frame.find_child("StatusBar", true, false) as Control
	var home := frame.find_child("HomeIndicator", true, false) as Control
	assert_true(
		backplate.get_global_rect().encloses(status.get_global_rect()),
		"wallpaper runs behind the status row",
	)
	assert_true(
		backplate.get_global_rect().encloses(home.get_global_rect()),
		"wallpaper runs behind the home indicator",
	)
	var clipped: Array[String] = []
	for control in pause.find_children("*", "Control", true, false) as Array[Control]:
		if control.clip_children == CanvasItem.CLIP_CHILDREN_DISABLED:
			continue
		for child in control.find_children("*", "Control", true, false) as Array[Control]:
			if child.clip_children != CanvasItem.CLIP_CHILDREN_DISABLED:
				clipped.append("%s>%s" % [control.name, child.name])
	assert_eq(clipped, [], "no nested clip masks on the home screen")

func test_pause_lock_block_shows_clock_day_and_weather_icon_only() -> void:
	var pause := _pause_panel()
	if pause == null:
		return
	await _settle()
	var clock := pause.find_child("LockTime", true, false) as Label
	assert_not_null(clock, "big lock clock on the home screen")
	if clock == null:
		return
	assert_eq(clock.text, "09:20")
	assert_true(clock.get_theme_font_size("font_size") >= 80, "lock clock reads at glance")
	assert_eq(clock.get_theme_color("font_color"), UiStyle.CARD)
	assert_eq(clock.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "clock is centred")
	assert_eq(pause.day_weather_text(), "Wed 3 Mar · Sunny")
	assert_null(pause.find_child("PausedTail", true, false), "no paused tail trails the day line")
	assert_null(pause.find_child("Weather", true, false), "no weather word on the lock block")
	var day := pause.find_child("Day", true, false) as Label
	assert_not_null(day, "the date line carries the day")
	if day != null:
		assert_eq(day.text, "Wed 3 Mar")
	var weather := pause.find_child("WeatherIcon", true, false) as TextureRect
	assert_not_null(weather, "the date line carries the weather icon")
	if weather != null:
		assert_eq(weather.tooltip_text, "Sunny", "the weather icon tooltip names the weather")
		assert_eq(weather.mouse_filter, Control.MOUSE_FILTER_PASS)
		assert_eq(weather.custom_minimum_size, Vector2(42, 42), "weather icon is 42 px")
	var day_line := pause.find_child("DayLine", true, false) as Control
	assert_not_null(day_line)
	if day_line != null:
		var visible_children := day_line.get_children().filter(
			func(child: Node) -> bool: return (child as Control).visible
		)
		assert_eq(visible_children.size(), 2, "date line shows the day and weather icon only")
	var pause_mark := pause.find_child("PauseMark", true, false) as Control
	assert_not_null(pause_mark, "status bar shows the pause mark")
	if pause_mark != null:
		assert_true(pause_mark.visible, "Pause shows the pause mark")
		for bar in pause_mark.find_children("*", "Panel", true, false) as Array[Panel]:
			assert_eq(
				_stylebox(bar).bg_color,
				UiStyle.CARD,
				"pause bars carry the white status tint",
			)
	var status := _status_time_label(pause)
	assert_false(status.visible, "the status bar hides the clock on Pause")
	assert_eq(pause.status_time_text(), "09:20", "status time still reads the clock")
	pause.set_day_weather(3, GameRules.weather_key(GameRules.Weather.RAINY))
	await _settle()
	assert_eq(pause.day_weather_text(), "Wed 3 Mar · Rainy")
	if weather != null:
		assert_eq(weather.tooltip_text, "Rainy")
		assert_eq(weather.texture, PausePanel.RAIN_ICON)

func test_pause_app_grid_shows_six_shortcut_tiles_in_two_rows_of_three() -> void:
	var pause := _pause_panel()
	if pause == null:
		return
	await _settle()
	var grid := pause.find_child("AppGrid", true, false) as Control
	assert_not_null(grid, "AppGrid holds the phone shortcuts")
	if grid == null:
		return
	var entries := AppShortcuts.phone_entries()
	assert_eq(entries.size(), 6, "the phone lists six shortcuts")
	var tiles: Array[Button] = []
	for entry in entries:
		var tile_name := "%sShortcut" % String(entry["caption"]).replace(" ", "")
		var tile := grid.find_child(tile_name, true, false) as Button
		assert_not_null(tile, tile_name)
		if tile == null:
			continue
		tiles.append(tile)
		var surface := tile.get_node_or_null("Surface") as Panel
		assert_not_null(surface, "%s keeps its rounded Surface" % tile_name)
		if surface != null:
			assert_eq(_stylebox(surface).bg_color, entry["hue"], "%s uses its table hue" % tile_name)
			assert_gt(_stylebox(surface).corner_radius_top_left, 0, "%s is rounded" % tile_name)
		var icon := tile.find_child("Icon", true, false) as TextureRect
		assert_not_null(icon, "%s holds its icon" % tile_name)
		if icon != null:
			assert_eq(icon.texture, entry["icon"], "%s draws the table icon" % tile_name)
		assert_eq(tile.tooltip_text, entry["caption"], "%s names its app on hover" % tile_name)
		assert_eq(tile.focus_mode, Control.FOCUS_NONE, "%s never takes focus" % tile_name)
		var badge := tile.find_child("KeyBadge", true, false) as Control
		assert_not_null(badge, "%s badges its keycap" % tile_name)
		if badge == null:
			continue
		var key := badge.find_child("Key", true, false) as Label
		assert_not_null(key)
		if key != null:
			assert_eq(key.text, entry["key"])
		var tile_rect := tile.get_global_rect()
		var badge_rect := badge.get_global_rect()
		assert_true(badge_rect.position.y < tile_rect.get_center().y, "%s badge sits on top" % tile_name)
		assert_true(
			badge_rect.get_center().x > tile_rect.get_center().x,
			"%s badge sits on the right" % tile_name,
		)
		var cell := tile.get_parent() as Control
		var caption: Label = null
		if cell != null:
			caption = cell.find_child("Caption", true, false) as Label
		assert_not_null(caption, "%s keeps a caption under the tile" % tile_name)
		if caption != null:
			assert_eq(caption.text, entry["caption"])
			assert_eq(caption.get_theme_font_size("font_size"), 21)
			assert_eq(caption.get_theme_color("font_color"), UiStyle.CARD)
	if tiles.size() != 6:
		return
	var screen_rect := _screen_rect(pause)
	var grid_rect := grid.get_global_rect()
	assert_almost_eq(
		grid_rect.position.x - screen_rect.position.x,
		screen_rect.end.x - grid_rect.end.x,
		1.0,
		"grid is centred across the screen",
	)
	var frame_rect := _frame(pause).get_global_rect()
	assert_almost_eq(
		grid_rect.position.y - frame_rect.position.y,
		342.0,
		1.0,
		"grid starts 342 px from the phone top",
	)
	for tile in tiles:
		assert_true(
			screen_rect.encloses(tile.get_global_rect()),
			"%s sits inside the phone" % tile.name,
		)
	for row in 2:
		var row_tiles: Array[Button] = [tiles[row * 3], tiles[row * 3 + 1], tiles[row * 3 + 2]]
		for index in 3:
			assert_almost_eq(
				row_tiles[index].get_global_rect().position.y,
				row_tiles[0].get_global_rect().position.y,
				0.5,
				"row %d tile %d lines up" % [row, index],
			)
		assert_almost_eq(
			row_tiles[1].get_global_rect().position.x - row_tiles[0].get_global_rect().end.x,
			34.0,
			1.0,
			"row %d first column gap" % row,
		)
		assert_almost_eq(
			row_tiles[2].get_global_rect().position.x - row_tiles[1].get_global_rect().end.x,
			34.0,
			1.0,
			"row %d second column gap" % row,
		)
	assert_gt(tiles[3].get_global_rect().position.y, tiles[0].get_global_rect().end.y, "second row below first")
	assert_almost_eq(tiles[3].get_global_rect().position.x, tiles[0].get_global_rect().position.x, 0.5, "columns line up")
	assert_almost_eq(tiles[4].get_global_rect().position.x, tiles[1].get_global_rect().position.x, 0.5, "columns line up")
	assert_almost_eq(tiles[5].get_global_rect().position.x, tiles[2].get_global_rect().position.x, 0.5, "columns line up")
	var row_one_cell := tiles[0].get_parent() as Control
	var row_two_cell := tiles[3].get_parent() as Control
	if row_one_cell != null and row_two_cell != null:
		assert_almost_eq(
			row_two_cell.get_global_rect().position.y - row_one_cell.get_global_rect().end.y,
			32.0,
			1.0,
			"32 px between grid rows",
		)

func test_pause_app_tile_stays_square_and_centred_when_caption_runs_wide() -> void:
	var pause := _pause_panel()
	if pause == null:
		return
	await _settle()
	var grid := pause.find_child("AppGrid", true, false) as Control
	assert_not_null(grid)
	if grid == null:
		return
	var tile := grid.find_child("KumoMartShortcut", true, false) as Button
	assert_not_null(tile)
	if tile == null:
		return
	var cell := tile.get_parent() as Control
	var caption := cell.find_child("Caption", true, false) as Label
	assert_not_null(caption)
	if caption == null:
		return
	caption.text = "A very long localized caption that runs beyond the tile"
	await _settle()
	assert_gt(
		cell.get_global_rect().size.x,
		float(PausePanel.TILE_SIZE),
		"precondition: the wide caption expands its grid cell",
	)
	assert_almost_eq(
		tile.get_global_rect().size.x,
		float(PausePanel.TILE_SIZE),
		0.5,
		"the tile width stays square instead of filling the wide cell",
	)
	assert_almost_eq(
		tile.get_global_rect().size.y,
		float(PausePanel.TILE_SIZE),
		0.5,
		"the tile height stays square",
	)
	assert_almost_eq(
		tile.get_global_rect().get_center().x,
		cell.get_global_rect().get_center().x,
		1.0,
		"the tile stays centred over its wide caption",
	)

func test_pause_controls_card_hidden_on_open_then_lists_four_rows() -> void:
	var pause := _pause_panel()
	if pause == null:
		return
	await _settle()
	var controls := pause.find_child("ControlsCard", true, false) as PanelContainer
	assert_not_null(controls, "ControlsCard sits inside the phone")
	if controls == null:
		return
	var grid := pause.find_child("AppGrid", true, false) as Control
	assert_not_null(grid)
	assert_false(controls.visible, "ControlsCard is hidden on open")
	assert_false(pause.is_showing_controls())
	if grid != null:
		assert_true(grid.visible, "the grid is the opening view")
	pause.show_controls()
	await _settle()
	assert_true(controls.visible, "show_controls reveals the card")
	assert_true(pause.is_showing_controls())
	if grid != null:
		assert_false(grid.visible, "the grid hides while Controls shows")
	var box := _stylebox(controls)
	assert_true(box.bg_color.a > 0.8, "controls card is a readable near-white card")
	var title := controls.find_child("Title", true, false) as Label
	assert_not_null(title)
	if title != null:
		assert_eq(title.text, "Controls")
		assert_eq(title.get_theme_font_size("font_size"), 24)
	var expected_rows := [
		{
			"name": "MoveRow", "caption": "Move & face", "keys": ["W", "A", "S", "D"],
			"icon": "res://assets/ui/icons/movement.png",
			"hint": "Walk; you face the tile you'll work",
		},
		{
			"name": "WorkRow", "caption": "Work (hold)", "keys": ["Space"],
			"icon": "res://assets/ui/icons/hoe.png",
			"hint": "Till, plant, water, harvest or gather. Hold to keep going.",
		},
		{
			"name": "SwitchRow", "caption": "Switch seed", "keys": ["2"],
			"icon": "res://assets/ui/icons/seeds.png",
			"hint": "Cycle through seeds in your bag.",
		},
		{
			"name": "InteractRow", "caption": "Interact", "keys": ["E"],
			"icon": "res://assets/ui/icons/dialogue.png",
			"hint": "Talk, shop, bin, door, bed, truck, workbench",
		},
	]
	var visible_texts: Array[String] = []
	for item in controls.find_children("*", "Label", true, false) as Array[Label]:
		if item.is_visible_in_tree():
			visible_texts.append(item.atr(item.text))
	assert_false(visible_texts.has("Till, plant, water, harvest or gather. Hold to keep going."))
	assert_false(visible_texts.has("Talk, shop, bin, door, bed, truck, workbench"))
	for spec in expected_rows:
		var row := controls.find_child(spec["name"], true, false) as Control
		assert_not_null(row, "%s row" % spec["caption"])
		if row == null:
			continue
		assert_eq(
			row.mouse_filter,
			Control.MOUSE_FILTER_PASS,
			"%s takes the mouse for its hint" % spec["caption"],
		)
		assert_eq(row.tooltip_text, spec["hint"], "%s carries its hover hint" % spec["caption"])
		var icon := row.find_child("Icon", true, false) as TextureRect
		assert_not_null(icon, "%s row icon" % spec["caption"])
		if icon != null:
			assert_eq(icon.texture.resource_path, spec["icon"], "%s icon art" % spec["caption"])
		var caption := row.find_child("Caption", true, false) as Label
		assert_not_null(caption, "%s caption" % spec["caption"])
		if caption != null:
			assert_eq(caption.text, spec["caption"])
			assert_eq(caption.get_theme_font_size("font_size"), 20)
		var keys: Array[String] = []
		for item in row.find_children("*", "Label", true, false) as Array[Label]:
			if item.name == "Caption":
				continue
			keys.append(item.text)
		assert_eq(keys, spec["keys"], "%s keys" % spec["caption"])

func test_pause_e_key_help_renders_translated_in_each_locale() -> void:
	var expected := {
		"en": {
			"caption": "Interact",
			"hint": "Talk, shop, bin, door, bed, truck, workbench",
		},
		"zh_TW": {
			"caption": "互動",
			"hint": "對話、商店、出貨箱、門、床、貨車、工作台",
		},
		"ja": {
			"caption": "調べる",
			"hint": "話す・店・出荷箱・ドア・ベッド・トラック・作業台",
		},
	}
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var pause := _pause_panel()
		assert_not_null(pause)
		if pause == null:
			continue
		await _settle()
		pause.show_controls()
		await _settle()
		var controls := pause.find_child("ControlsCard", true, false) as PanelContainer
		assert_not_null(controls)
		if controls == null:
			continue
		var row := controls.find_child("InteractRow", true, false) as Control
		assert_not_null(row, "%s keeps the Interact row" % locale)
		if row == null:
			continue
		var caption := row.find_child("Caption", true, false) as Label
		assert_not_null(caption, "%s Interact row keeps its caption" % locale)
		if caption == null:
			continue
		assert_eq(
			caption.atr(caption.text),
			expected[locale]["caption"],
			"%s displays the translated Interact caption" % locale,
		)
		assert_eq(
			row.tr(row.tooltip_text),
			expected[locale]["hint"],
			"%s translates the Interact hover hint" % locale,
		)
		var labels: Array[String] = []
		for item in row.find_children("*", "Label", true, false) as Array[Label]:
			labels.append(item.atr(item.text))
		assert_false(
			labels.has("Talk, shop, bin, door, bed, truck, workbench"),
			"%s keeps the long copy off a visible label" % locale,
		)
		var font := caption.get_theme_font("font")
		var font_size := caption.get_theme_font_size("font_size")
		pause.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		await _settle()
		assert_eq(
			caption.atr(caption.text),
			"Interact",
			"%s Interact caption falls back to source text with translation disabled"
				% locale,
		)
		var source_width := font.get_string_size(
			caption.atr(caption.text), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
		).x
		pause.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT
		await _settle()
		assert_eq(
			caption.atr(caption.text),
			expected[locale]["caption"],
			"%s Interact caption retranslates with the panel" % locale,
		)
		var rendered_width := font.get_string_size(
			caption.atr(caption.text), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
		).x
		if locale == "en":
			assert_eq(rendered_width, source_width)
		else:
			assert_ne(
				rendered_width,
				source_width,
				"%s shaped caption differs from the English source" % locale,
			)
		pause.visible = false

func test_pause_controls_card_is_centred_and_fits_in_each_locale() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var pause := _pause_panel()
		if pause == null:
			continue
		await _settle()
		pause.show_controls()
		await _settle()
		var controls := pause.find_child("ControlsCard", true, false) as Control
		assert_not_null(controls, "%s ControlsCard exists" % locale)
		if controls == null:
			continue
		var screen_rect := _screen_rect(pause)
		var frame_rect := _frame(pause).get_global_rect()
		var card_rect := controls.get_global_rect()
		assert_almost_eq(card_rect.size.x, 456.0, 1.0, "%s card is 456 px wide" % locale)
		assert_almost_eq(
			card_rect.position.y - frame_rect.position.y,
			342.0,
			1.0,
			"%s card sits at the grid's position" % locale,
		)
		assert_almost_eq(
			card_rect.position.x - screen_rect.position.x,
			screen_rect.end.x - card_rect.end.x,
			1.0,
			"%s card is centred across the screen" % locale,
		)
		assert_true(screen_rect.encloses(card_rect), "%s card sits inside the phone" % locale)
		_assert_controls_inside(pause, "pause controls %s" % locale)
		pause.visible = false

func test_pause_input_toggles_controls_and_esc_backs_out_one_level() -> void:
	var pause := _pause_panel()
	if pause == null:
		return
	await _settle()
	assert_false(pause.is_showing_controls())
	await _press_physical_key(KEY_SLASH)
	assert_true(pause.is_showing_controls(), "a physical / opens Controls from Pause")
	await _press_physical_key(KEY_SLASH)
	assert_false(pause.is_showing_controls(), "a physical / toggles Controls back")
	await _press_physical_key(KEY_SLASH, true)
	assert_true(pause.is_showing_controls(), "Shift+/ opens Controls too")
	var spy := UnhandledSpy.new()
	add_child_autoqfree(spy)
	await _press(&"ui_cancel")
	assert_false(pause.is_showing_controls(), "Esc in Controls returns to the grid")
	assert_true(pause.visible, "Esc in Controls leaves Pause open")
	assert_eq(spy.presses, [] as Array[StringName], "Esc in Controls is marked handled")
	await _press(&"ui_cancel")
	assert_eq(
		spy.presses,
		[&"ui_cancel"] as Array[StringName],
		"Esc on the grid falls through to the HUD",
	)
	var requested: Array = []
	pause.app_requested.connect(func(id: StringName) -> void: requested.append(id))
	await _press(&"open_settings")
	assert_eq(requested, [&"settings"], "O still emits the settings app request")

func test_pause_resume_pill_sits_inside_the_phone_and_emits() -> void:
	var pause := _pause_panel()
	if pause == null:
		return
	await _settle()
	var resume := pause.find_child("Resume", true, false) as Button
	assert_not_null(resume, "resume is a real button inside the phone")
	if resume == null:
		return
	assert_eq(resume.focus_mode, Control.FOCUS_NONE, "resume never takes focus")
	var screen_rect := _screen_rect(pause)
	assert_true(
		screen_rect.encloses(resume.get_global_rect()),
		"resume pill sits inside the phone screen",
	)
	assert_true(
		resume.get_global_rect().get_center().y > screen_rect.get_center().y,
		"resume anchors the bottom of the home screen",
	)
	assert_almost_eq(resume.get_global_rect().size.x, 348.0, 1.0, "resume button is 348 px wide")
	assert_almost_eq(resume.get_global_rect().size.y, 78.0, 1.0, "resume button is 78 px tall")
	assert_not_null(resume.find_child("Pill", true, false), "resume keeps its Pill")
	var caption := resume.find_child("Text", true, false) as Label
	assert_not_null(caption, "resume keeps its Text")
	if caption != null:
		assert_eq(caption.text, "Resume")
		assert_eq(caption.get_theme_font_size("font_size"), 32, "resume caption is 32 px")
		assert_eq(UiStyle.primary_action_text(resume), "Resume")
	var icon := resume.find_child("Icon", true, false) as TextureRect
	assert_not_null(icon, "resume shows the play icon")
	if icon != null:
		assert_eq(icon.texture, PausePanel.PLAY_ICON)
		assert_eq(icon.custom_minimum_size, Vector2(36, 36), "play icon is 36 px")
		assert_false(icon.flip_h, "the grid play icon points forward")
	var pill := resume.find_child("Pill", true, false) as Control
	if pill != null:
		var gradient_rect := pill.find_child("Gradient", true, false) as TextureRect
		assert_not_null(gradient_rect, "resume pill carries its gradient fill")
		if gradient_rect != null:
			var gradient_tex := gradient_rect.texture as GradientTexture2D
			assert_not_null(gradient_tex)
			if gradient_tex != null:
				assert_eq(
					gradient_tex.gradient.colors,
					PackedColorArray([Color("ff4888"), Color("ff9262")]),
					"resume uses the spec's pink-to-orange gradient",
				)
	var esc_key := resume.find_child("Key", true, false) as Control
	assert_not_null(esc_key, "resume keeps its Esc badge")
	if esc_key != null:
		var esc_labels := esc_key.find_children("*", "Label", true, false)
		assert_eq(esc_labels.size(), 1, "Esc badge draws one label")
		if esc_labels.size() == 1:
			assert_eq((esc_labels[0] as Label).text, "Esc")
	assert_eq(pause._action_label, caption)
	assert_eq(pause._action_icon, icon)
	watch_signals(pause)
	await _click(resume)
	assert_signal_emitted(pause, "resume_requested")

func test_pause_controls_back_button_returns_to_grid_without_resuming() -> void:
	var pause := _pause_panel()
	if pause == null:
		return
	await _settle()
	var resume := pause.find_child("Resume", true, false) as Button
	assert_not_null(resume)
	if resume == null:
		return
	var caption := resume.find_child("Text", true, false) as Label
	var icon := resume.find_child("Icon", true, false) as TextureRect
	assert_not_null(caption)
	assert_not_null(icon)
	if caption == null or icon == null:
		return
	assert_eq(caption.text, "Resume")
	assert_false(icon.flip_h)
	watch_signals(pause)
	pause.show_controls()
	await _settle()
	assert_eq(UiStyle.primary_action_text(resume), "Back")
	assert_true(icon.flip_h, "Back mirrors the play icon")
	await _click(resume)
	assert_signal_not_emitted(pause, "resume_requested", "Back returns to the grid")
	assert_false(pause.is_showing_controls())
	assert_eq(UiStyle.primary_action_text(resume), "Resume")
	assert_false(icon.flip_h, "Resume restores the play icon")
	var grid := pause.find_child("AppGrid", true, false) as Control
	var controls := pause.find_child("ControlsCard", true, false) as Control
	if grid != null:
		assert_true(grid.visible)
	if controls != null:
		assert_false(controls.visible)
	await _click(resume)
	assert_signal_emitted(pause, "resume_requested")

## HPA-957: the Controls tile left the grid for a place beside Resume.
func test_pause_controls_tile_sits_beside_resume_and_hides_in_controls() -> void:
	var pause := _pause_panel()
	if pause == null:
		return
	await _settle()
	var resume := pause.find_child("Resume", true, false) as Button
	var tile := pause.find_child("ControlsShortcut", true, false) as Button
	assert_not_null(tile)
	if resume == null or tile == null:
		return
	assert_null(
		(pause.find_child("AppGrid", true, false) as Control).find_child(
			"ControlsShortcut", true, false
		),
		"Controls is not a grid app",
	)
	var resume_rect := resume.get_global_rect()
	var tile_rect := tile.get_global_rect()
	assert_eq(tile_rect.size, Vector2(80, 80), "the Controls tile is 80 px")
	assert_almost_eq(tile_rect.position.x - resume_rect.end.x, 20.0, 1.0, "20 px after Resume")
	assert_almost_eq(tile_rect.get_center().y, resume_rect.get_center().y, 1.5, "one row")
	assert_almost_eq(
		(resume_rect.position.x + tile_rect.end.x) / 2.0,
		_screen_rect(pause).get_center().x,
		1.0,
		"the row is centred",
	)
	var badge := tile.find_child("KeyBadge", true, false) as Control
	assert_eq((badge.find_child("Key", true, false) as Label).text, "?")
	assert_lt(badge.get_global_rect().position.y, tile_rect.get_center().y, "badge on top")
	var surface := tile.get_node("Surface") as Panel
	assert_eq(_stylebox(surface).bg_color, AppShortcuts.entry(&"controls")["hue"])
	var requested: Array = []
	pause.app_requested.connect(func(id: StringName) -> void: requested.append(id))
	await _click(tile)
	assert_eq(requested, [&"controls"])
	pause.show_controls()
	await _settle()
	assert_false(tile.visible, "the tile hides in the Controls view")
	assert_eq(resume.get_global_rect().size, Vector2(348, 78), "Back keeps Resume's size")
	assert_almost_eq(
		resume.get_global_rect().get_center().x,
		_screen_rect(pause).get_center().x,
		1.0,
		"Back is centred alone",
	)
	pause.show_home()
	await _settle()
	assert_true(tile.visible, "and returns with the grid")

func test_pause_release_outside_the_resume_pill_cancels_the_click() -> void:
	var pause := _pause_panel()
	if pause == null:
		return
	await _settle()
	var resume := pause.find_child("Resume", true, false) as Button
	assert_not_null(resume)
	if resume == null:
		return
	watch_signals(pause)
	await _press_and_release_outside(resume)
	assert_signal_not_emitted(pause, "resume_requested")

func test_pause_everything_stays_inside_the_screen() -> void:
	var pause := _pause_panel()
	if pause == null:
		return
	await _settle()
	_assert_controls_inside(pause, "pause home")

func test_sleep_alarm_surface_fills_the_whole_screen_in_dark_ink() -> void:
	var sleep := _sleep_panel(4)
	if sleep == null:
		return
	await _settle()
	var screen := _screen(sleep)
	if screen == null:
		return
	var box := _stylebox(screen)
	assert_true(box.bg_color.a > 0.9, "alarm surface is opaque")
	assert_true(
		box.bg_color.v < 0.25 and box.bg_color.s > 0.3,
		"alarm surface is the dark ink from the reference",
	)
	var bottom_box := _bottom_box(sleep)
	assert_true(bottom_box.bg_color.a < 0.05, "home strip rides on the dark surface")
	var time := _status_time_label(sleep)
	assert_eq(
		time.get_theme_color("font_color"),
		UiStyle.CARD,
		"status clock stays readable on dark",
	)
	var app_title := _frame(sleep).find_child("AppTitle", true, false) as Label
	assert_not_null(app_title, "sleep keeps the shared app header")
	if app_title != null:
		assert_eq(app_title.text, "Alarm")

func test_sleep_alarm_card_shows_toggle_and_the_wake_day() -> void:
	var sleep := _sleep_panel(4)
	if sleep == null:
		return
	await _settle()
	var card := sleep.find_child("AlarmCard", true, false) as Control
	assert_not_null(card)
	if card == null:
		return
	var card_box := _stylebox(card)
	assert_true(
		card_box.bg_color.v < 0.3 and card_box.bg_color.a > 0.9,
		"alarm card is a slightly lifted dark slab",
	)
	var alarm := card.find_child("AlarmTime", true, false) as Label
	assert_not_null(alarm)
	if alarm != null:
		assert_eq(alarm.text, GameRules.format_time(GameRules.DAY_START_MINUTES))
		assert_true(alarm.get_theme_font_size("font_size") >= 64, "alarm target reads huge")
		assert_eq(alarm.get_theme_color("font_color"), UiStyle.CARD)
	var wake := card.find_child("WakeDay", true, false) as Label
	assert_not_null(wake, "the wake day line sits under the alarm time")
	if wake != null:
		assert_true(wake.text.contains("wake up"), "wake day reads like the alarm app")
	var toggle := card.find_child("AlarmSwitch", true, false) as Control
	assert_not_null(toggle, "the always-on alarm switch from the reference")
	if toggle != null:
		var knob := toggle.find_child("Knob", true, false) as Control
		assert_not_null(knob)
		if knob != null:
			assert_true(
				knob.get_global_rect().get_center().x
					> toggle.get_global_rect().get_center().x,
				"alarm switch reads ON",
			)

func test_sleep_confirm_and_ghost_row_sit_inside_the_phone() -> void:
	var sleep := _sleep_panel(4)
	if sleep == null:
		return
	await _settle()
	var screen_rect := _screen_rect(sleep)
	var confirm := sleep.find_child("Confirm", true, false) as Button
	assert_not_null(confirm, "sleep keeps a primary confirm button")
	if confirm == null:
		return
	assert_true(
		screen_rect.encloses(confirm.get_global_rect()),
		"confirm pill sits inside the phone screen",
	)
	assert_true(
		confirm.get_global_rect().get_center().y > screen_rect.get_center().y,
		"confirm anchors the bottom of the alarm screen",
	)
	var ghost := sleep.find_child("CancelRow", true, false) as Control
	assert_not_null(ghost, "esc ghost hint under the confirm pill")
	if ghost != null:
		assert_true(
			screen_rect.encloses(ghost.get_global_rect()),
			"ghost hint stays inside the phone",
		)
		var texts: Array[String] = []
		for item in ghost.find_children("*", "Label", true, false):
			texts.append((item as Label).text)
		assert_true(texts.has("Esc"))
		assert_true(texts.has("not yet"))
	watch_signals(sleep)
	await _click(confirm)
	assert_signal_emitted(sleep, "sleep_requested")

func test_sleep_market_day_warning_stays_inside_the_phone() -> void:
	var sleep := _sleep_panel(MARKET_DAY)
	if sleep == null:
		return
	await _settle()
	assert_true(sleep.market_warning_visible())
	assert_true(
		sleep.market_warning_text().contains("this month's report"),
		"the market day warning names the report",
	)
	var warning := sleep.find_child("Warning", true, false) as Control
	assert_not_null(warning)
	if warning != null:
		assert_true(
			_screen_rect(sleep).encloses(warning.get_global_rect()),
			"warning banner stays inside the phone",
		)
	_assert_controls_inside(sleep, "sleep market day")

func test_sleep_screen_keeps_everything_inside_on_a_normal_day() -> void:
	var sleep := _sleep_panel(4)
	if sleep == null:
		return
	await _settle()
	_assert_controls_inside(sleep, "sleep alarm")

func test_morning_wallpaper_runs_behind_status_row_and_home() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	await _settle()
	var frame := _frame(summary)
	var backplate := frame.get_node_or_null("Backplate") as TextureRect
	assert_not_null(backplate, "morning mounts a wallpaper backplate")
	if backplate == null:
		return
	assert_true(backplate.visible)
	assert_not_null(backplate.texture)
	var status := frame.find_child("StatusBar", true, false) as Control
	var home := frame.find_child("HomeIndicator", true, false) as Control
	assert_true(
		backplate.get_global_rect().encloses(status.get_global_rect())
		and backplate.get_global_rect().encloses(home.get_global_rect()),
		"wallpaper runs behind status row and home indicator",
	)

func test_morning_lock_header_hides_the_status_clock() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	summary.set_status_time("06:00")
	await _settle()
	var status := _status_time_label(summary)
	assert_false(
		status.visible,
		"lock screen hides the redundant status clock",
	)
	assert_eq(summary.status_time_text(), "06:00", "time still tracked")
	var clock := summary.find_child("LockTime", true, false) as Label
	assert_not_null(clock, "big lock clock")
	if clock != null:
		assert_eq(clock.text, GameRules.format_time(GameRules.DAY_START_MINUTES))
		assert_eq(clock.get_theme_font_size("font_size"), 44, "lock clock is 44px so a five-item parcel listed by name fits")
	var day_line := summary.find_child("DayLine", true, false) as Label
	assert_not_null(day_line)
	if day_line != null:
		assert_eq(day_line.text, "3 Mar → 4 Mar")
	var weather := summary.find_child("WeatherTail", true, false) as Label
	assert_not_null(weather, "weather trails the lock day line")
	if weather != null:
		assert_true(weather.text.contains("Rainy"))

func test_morning_notification_cards_carry_real_facts() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	await _settle()
	var weather_card := summary.find_child("WeatherCard", true, false) as Control
	assert_not_null(weather_card, "weather notification card")
	var farm_card := summary.find_child("FarmCard", true, false) as Control
	assert_not_null(farm_card, "farm notification card")
	var bank_card := summary.find_child("BankCard", true, false) as Control
	assert_not_null(bank_card, "bank notification card")
	if weather_card == null or farm_card == null or bank_card == null:
		return
	for card in [weather_card, farm_card, bank_card]:
		var header := card.find_child("Header", true, false) as Label
		var stamp := card.find_child("Stamp", true, false) as Label
		var headline := card.find_child("Headline", true, false) as Label
		var sub := card.find_child("Sub", true, false) as Label
		assert_not_null(header)
		assert_not_null(stamp)
		assert_not_null(headline)
		assert_not_null(sub)
		var tile := card.find_child("Tile", true, false) as Control
		assert_not_null(tile, "%s keeps an app tile" % card.name)
		assert_true(
			_screen_rect(summary).encloses(card.get_global_rect()),
			"%s inside the phone" % card.name,
		)
	assert_eq(
		(weather_card.find_child("Headline", true, false) as Label).text,
		"Rain all day",
	)
	assert_eq(
		(weather_card.find_child("Sub", true, false) as Label).text,
		"No watering needed today.",
	)
	assert_eq(
		(farm_card.find_child("Headline", true, false) as Label).text,
		"2 crops grew overnight",
	)
	assert_eq(
		(farm_card.find_child("Sub", true, false) as Label).text,
		"Stamina is back to 20.",
	)
	assert_eq(
		(bank_card.find_child("Headline", true, false) as Label).text,
		"Shipping payout +¥7,000",
	)
	assert_eq(
		(bank_card.find_child("Header", true, false) as Label).text, "BANK"
	)
	assert_eq(
		(farm_card.find_child("Header", true, false) as Label).text, "FARM"
	)
	assert_eq(
		(weather_card.find_child("Header", true, false) as Label).text, "WEATHER"
	)

## HPA-1272: a season's first morning adds the season card: the new season,
## the crops now in stock (town first), and last season's withered count.
func test_morning_season_card_shows_only_on_a_seasons_first_morning() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	await _settle()
	assert_false(summary.summary_state()["season_visible"], "an ordinary morning has no season card")
	var summer := _morning_summary()
	summer["completed_day"] = SeasonFixture.SUMMER_START - 1
	summer["next_day"] = SeasonFixture.SUMMER_START
	summer["season_withered"] = 3
	summary.present(summer)
	await _settle()
	var state := summary.summary_state()
	assert_true(state["season_visible"])
	assert_eq(state["season_headline"], "Summer begins")
	assert_eq(state["season_crops"], [&"tomato", &"corn", &"eggplant", &"melon"])
	assert_eq(state["season_withered"], "3 SPRING CROPS WITHERED")
	var card := summary.find_child("SeasonCard", true, false) as Control
	assert_true(_screen_rect(summary).encloses(card.get_global_rect()))
	assert_eq((card.find_child("Header", true, false) as Label).text, "SEASON")
	summer["season_withered"] = 0
	TranslationServer.set_locale("zh_TW")
	summary.present(summer)
	await _settle()
	state = summary.summary_state()
	assert_eq(state["season_headline"], "夏季開始了")
	assert_eq(state["season_withered"], "", "nothing withered, no red line")
	TranslationServer.set_locale("ja")
	summer["completed_day"] = SeasonFixture.WINTER_START - 1
	summer["next_day"] = SeasonFixture.WINTER_START
	summer["season_withered"] = 1
	summary.present(summer)
	await _settle()
	state = summary.summary_state()
	assert_eq(state["season_headline"], "冬が始まった")
	assert_eq(state["season_crops"], [&"daikon", &"napa_cabbage", &"komatsuna"])
	assert_eq(state["season_withered"], "秋の作物が 1 株枯れた")
	TranslationServer.set_locale("en")

func test_morning_bank_card_renders_empty_and_three_shipments() -> void:
	var empty := _morning_summary()
	empty["shipments"] = []
	empty["shipping_income"] = 0
	var summary := _morning_panel(empty)
	if summary == null:
		return
	await _settle()
	var bank_card := summary.find_child("BankCard", true, false) as Control
	assert_not_null(bank_card)
	if bank_card == null:
		return
	var headline := bank_card.find_child("Headline", true, false) as Label
	assert_eq(headline.text, "No shipping payout")
	var empty_label := summary.find_child("EmptyShipment", true, false) as Label
	assert_not_null(empty_label)
	if empty_label != null:
		assert_true(empty_label.visible)
		assert_eq(empty_label.text, "Nothing shipped.")

	var full := _morning_summary()
	full["shipments"] = [
		{"item": &"turnip", "quantity": 2, "amount": 7000},
		{"item": &"potato", "quantity": 1, "amount": 8000},
		{"item": &"pumpkin", "quantity": 3, "amount": 30000},
	]
	full["shipping_income"] = 45000
	var packed := _morning_panel(full)
	if packed == null:
		return
	await _settle()
	var compact := packed.find_child("CompactShipmentRows", true, false) as Control
	assert_not_null(compact)
	if compact == null:
		return
	assert_true(compact.visible)
	var state := packed.summary_state()
	assert_eq(state["shipment_mode"], "compact")
	assert_eq(state["shipments"].size(), 3)
	_assert_controls_inside(packed, "morning three shipments")

func test_morning_acknowledge_pill_sits_inside_the_phone_and_emits() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	await _settle()
	var acknowledge := summary.find_child("Acknowledge", true, false) as Button
	assert_not_null(acknowledge, "acknowledge is a real button inside the phone")
	if acknowledge == null:
		return
	var screen_rect := _screen_rect(summary)
	assert_true(
		screen_rect.encloses(acknowledge.get_global_rect()),
		"start-day pill sits inside the phone screen",
	)
	assert_true(
		acknowledge.get_global_rect().get_center().y > screen_rect.get_center().y,
		"acknowledge anchors the bottom of the lock screen",
	)
	var state := summary.summary_state()
	assert_eq(state["action_text"], "Start 4 March")
	watch_signals(summary)
	await _click(acknowledge)
	assert_signal_emitted(summary, "acknowledged")

func test_morning_diary_rides_a_warm_localized_card() -> void:
	var full := _morning_summary()
	full["completed_day"] = 1
	full["next_day"] = 2
	var summary := _morning_panel(full)
	if summary == null:
		return
	await _settle()
	var card := summary.find_child("DiaryCard", true, false) as PanelContainer
	var heading := summary.find_child("DiaryHeading", true, false) as Label
	var diary := summary.find_child("DiaryLine", true, false) as Label
	assert_not_null(card, "the diary sits on its own warm card")
	assert_not_null(heading, "the diary card carries its day heading")
	assert_not_null(diary)
	if card == null or heading == null or diary == null:
		return
	var box := _stylebox(card)
	assert_eq(box.bg_color, UiStyle.SOFT, "the diary card is warm cream")
	assert_eq(
		[
			box.content_margin_left, box.content_margin_top,
			box.content_margin_right, box.content_margin_bottom,
		],
		[12.0, 8.0, 12.0, 8.0],
		"the diary card keeps its compact padding",
	)
	assert_gt(box.corner_radius_top_left, 0, "the diary card is rounded")
	var column := card.get_node_or_null("Column") as VBoxContainer
	assert_not_null(column)
	if column != null:
		assert_eq(column.get_theme_constant("separation"), 2)
		assert_eq(column.get_child_count(), 2, "one heading and one body")
		assert_eq(column.get_child(0), heading)
		assert_eq(column.get_child(1), diary)
	assert_eq(card.find_children("*", "TextureRect", true, false).size(), 0,
		"the diary card has no icon tile")
	assert_null(card.find_child("Tile", true, false))
	assert_null(card.find_child("Stamp", true, false))
	assert_eq(heading.get_theme_font_size("font_size"), 13)
	var heading_ink := heading.get_theme_color("font_color")
	var heading_ratio := _contrast_ratio(heading_ink, box.bg_color)
	assert_gte(
		heading_ratio, 4.5,
		"the diary heading meets WCAG AA contrast on its warm card (%.2f:1)"
			% heading_ratio,
	)
	var heading_font := heading.get_theme_font("font") as FontVariation
	assert_not_null(heading_font)
	if heading_font != null:
		var weight_tag := TextServerManager.get_primary_interface().name_to_tag("wght")
		assert_almost_eq(
			float(heading_font.variation_opentype.get(weight_tag, 0.0)), 900.0, 0.01,
			"the diary heading uses the 900-weight notification typography",
		)
	var expected := {
		"en": "Diary · 2 Mar",
		"zh_TW": "日記 · 3月2日",
		"ja": "日記 · 3月2日",
	}
	var expected_action := {
		"en": "Start 2 March",
		"zh_TW": "開始 3月2日",
		"ja": "3月2日を始める",
	}
	var acknowledge := summary.find_child("Acknowledge", true, false) as Button
	assert_not_null(acknowledge)
	if acknowledge == null:
		return
	var action_text := acknowledge.find_child("Text", true, false) as Label
	assert_not_null(action_text)
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		summary.present(full)
		summary.set_save_status(&"saved")
		await _settle()
		var where := "%s first morning" % locale
		assert_eq(heading.text, expected[locale], "%s diary heading" % where)
		if action_text != null:
			assert_eq(action_text.text, expected_action[locale], "%s action" % where)
		assert_eq(
			diary.text, ContentRules.diary_line(2),
			"%s keeps the stable English diary source key" % where,
		)
		assert_eq(
			diary.atr(diary.text), tr(ContentRules.diary_line(2)),
			"%s displays the translated diary" % where,
		)
		assert_eq(diary.get_theme_font_size("font_size"), 16)
		assert_eq(diary.get_theme_color("font_color"), UiStyle.INK)
		assert_false(
			diary.has_theme_color_override("font_shadow_color"),
			"%s diary is ink on the card, not white shadowed wallpaper text" % where,
		)
		assert_ne(diary.autowrap_mode, TextServer.AUTOWRAP_OFF)
		assert_eq(
			diary.get_visible_line_count(), diary.get_line_count(),
			"%s displays every wrapped diary line" % where,
		)
		var screen_rect := _screen_rect(summary)
		assert_true(
			screen_rect.encloses(card.get_global_rect()),
			"%s diary card stays inside the phone screen" % where,
		)
		assert_true(
			card.get_global_rect().encloses(diary.get_global_rect()),
			"%s diary body stays inside its card" % where,
		)
		assert_true(
			heading.get_global_rect().end.y <= diary.get_global_rect().position.y,
			"%s heading sits above the diary body" % where,
		)
		assert_true(heading.is_visible_in_tree(), "%s heading is visible" % where)

func test_morning_save_chip_and_error_stay_inside_the_phone() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	summary.set_save_status(&"saved")
	await _settle()
	var badge := summary.find_child("SaveBadge", true, false) as Control
	var card := summary.find_child("SaveStatusCard", true, false) as Control
	var caption := summary.find_child("Caption", true, false) as Label
	var status := summary.find_child("SaveStatus", true, false) as Label
	var scroll := summary.find_child("SaveStatusScroll", true, false) as ScrollContainer
	var hint := summary.find_child("ScrollHint", true, false) as Label
	assert_not_null(badge)
	assert_not_null(card)
	assert_not_null(caption)
	assert_not_null(status)
	assert_not_null(scroll)
	assert_not_null(hint)
	if (
		badge == null or card == null or caption == null or status == null
		or scroll == null or hint == null
	):
		return
	assert_true(badge.visible)
	assert_true(card.visible)
	assert_true(
		_screen_rect(summary).encloses(badge.get_global_rect()),
		"save chip sits inside the phone",
	)
	assert_eq(summary.save_status_text(), "Progress saved")
	assert_eq(caption.text, "Progress saved")
	assert_eq(caption.get_theme_color("font_color"), UiStyle.LEAF_DEEP)
	assert_eq(status.text, "", "saved has no separate body line")
	assert_false(status.is_visible_in_tree(), "the body line stays hidden")
	assert_false(scroll.visible, "the saved state hides the scroll body")
	assert_false(hint.visible, "the saved state hides the scroll hint")
	assert_almost_eq(
		badge.get_global_rect().get_center().x,
		card.get_global_rect().get_center().x,
		1.0,
		"the single saved line is centered",
	)
	var visible_copies: Array[Label] = []
	for label in summary.find_children("*", "Label", true, false) as Array[Label]:
		if label.is_visible_in_tree() and label.atr(label.text) == "Progress saved":
			visible_copies.append(label)
	assert_eq(
		visible_copies.size(), 1,
		"exactly one visible success line, with no duplicate",
	)
	# A stale deferred height sync from an error must not restore the hint.
	summary.set_save_status(
		&"error",
		(
			"Save failed — this morning is not persisted. The storage card is "
			+ "full after the long festival season and the ledger could not be "
			+ "written; keep playing and try again."
		),
	)
	summary.set_save_status(&"saved")
	await _settle()
	assert_false(hint.visible, "a stale deferred sync never restores the hint")
	assert_eq(summary.save_status_text(), "Progress saved")
	summary.set_save_status(&"error", "Save failed — this morning is not persisted.")
	await _settle()
	assert_eq(status.text, "Save failed — this morning is not persisted.")
	assert_eq(status.get_theme_color("font_color"), UiStyle.BAD, "errors read red")
	assert_eq(caption.text, "SAVE ERROR")
	assert_eq(caption.get_theme_color("font_color"), UiStyle.BAD)
	assert_true(status.is_visible_in_tree())
	assert_true(scroll.visible, "the error shows its scroll body")
	assert_eq(
		summary.save_status_text(), "Save failed — this morning is not persisted.",
	)
	assert_not_null(card, "error rides a backed card")
	if card != null:
		assert_true(
			_screen_rect(summary).encloses(card.get_global_rect()),
			"backed error surface stays inside the phone",
		)
	_assert_controls_inside(summary, "morning save error")
	summary.set_save_status(&"idle")
	await _settle()
	assert_false(card.visible, "idle hides the status card")
	assert_false(badge.visible, "idle hides the save badge")
	assert_false(scroll.visible, "idle hides the scroll body")
	assert_false(hint.visible, "idle hides the scroll hint")
	assert_eq(status.text, "", "idle clears the body")
	assert_eq(summary.save_status_text(), "")
	assert_false(summary.summary_state()["save_badge_visible"])

func test_morning_progress_saved_caption_translates() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	var caption := summary.find_child("Caption", true, false) as Label
	assert_not_null(caption)
	if caption == null:
		return
	summary.set_save_status(&"saved")
	await _settle()
	assert_eq(caption.text, "Progress saved")
	var expected := {
		"en": "Progress saved",
		"zh_TW": "進度已儲存",
		"ja": "セーブしました",
	}
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		assert_eq(
			caption.atr(caption.text), expected[locale],
			"%s displays the translated single saved line" % locale,
		)

func test_morning_progress_saved_line_meets_wcag_contrast() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	summary.set_save_status(&"saved")
	await _settle()
	var caption := summary.find_child("Caption", true, false) as Label
	var badge := summary.find_child("SaveBadge", true, false) as PanelContainer
	var card := summary.find_child("SaveStatusCard", true, false) as PanelContainer
	assert_not_null(caption)
	assert_not_null(badge)
	assert_not_null(card)
	if caption == null or badge == null or card == null:
		return
	var badge_box := badge.get_theme_stylebox("panel") as StyleBoxFlat
	var card_box := card.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(badge_box)
	assert_not_null(card_box)
	if badge_box == null or card_box == null:
		return
	var badge_tint := badge_box.bg_color
	var background := Color(
		card_box.bg_color.r * (1.0 - badge_tint.a) + badge_tint.r * badge_tint.a,
		card_box.bg_color.g * (1.0 - badge_tint.a) + badge_tint.g * badge_tint.a,
		card_box.bg_color.b * (1.0 - badge_tint.a) + badge_tint.b * badge_tint.a,
		1.0,
	)
	var ink := caption.get_theme_color("font_color")
	var ratio := _contrast_ratio(ink, background)
	assert_gte(
		ratio, 4.5,
		"Progress saved needs WCAG AA contrast over its rendered badge (%.2f:1)"
			% ratio,
	)
	assert_eq(ink, UiStyle.LEAF_DEEP, "success ink is the dark system green")
	assert_eq(badge_box.bg_color, UiStyle.MINT, "the badge keeps a green tint")
	assert_eq(caption.get_theme_font_size("font_size"), 15)
	assert_gt(background.g, background.r, "badge tint reads green")
	assert_gt(background.g, background.b, "badge tint reads green")

func test_morning_long_save_error_wraps_bounded_inside_the_phone() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	var long_message := (
		"Save failed — this morning is not persisted. "
		+ "The storage card is full after the long festival season and the "
		+ "ledger could not be written; keep playing and try again."
	)
	summary.set_save_status(&"error", long_message)
	await _settle()
	var status := summary.find_child("SaveStatus", true, false) as Label
	assert_not_null(status)
	if status == null:
		return
	var screen_rect := _screen_rect(summary)
	var status_rect := status.get_global_rect()
	var card := summary.find_child("SaveStatusCard", true, false) as Control
	assert_not_null(card, "long error rides a backed card")
	if card != null:
		assert_true(
			screen_rect.encloses(card.get_global_rect()),
			"long error's backed surface stays inside the phone",
		)
		assert_true(
			status_rect.size.x <= card.get_global_rect().size.x,
			"long error wraps inside the backed surface",
		)
	assert_true(
		status.autowrap_mode != TextServer.AUTOWRAP_OFF,
		"long error wraps instead of clipping",
	)
	assert_true(
		status.get_theme_font_size("font_size") >= 15,
		"error stays readable at 960x540",
	)
	assert_eq(summary.save_status_text(), long_message, "full message preserved")
	_assert_controls_inside(summary, "morning long error")

func test_morning_save_error_rides_a_backed_legible_surface() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	summary.set_save_status(&"error", "Save failed — this morning is not persisted.")
	await _settle()
	var card := summary.find_child("SaveStatusCard", true, false) as PanelContainer
	assert_not_null(card, "error rides a backed surface, not bare wallpaper text")
	var status := summary.find_child("SaveStatus", true, false) as Label
	assert_not_null(status)
	if card == null or status == null:
		return
	var box := _stylebox(card)
	assert_true(box.bg_color.a >= 0.85, "backing is opaque over the busy wallpaper")
	assert_true(
		(box.bg_color.r + box.bg_color.g + box.bg_color.b) / 3.0 > 0.7,
		"backing stays light so the red error ink reads",
	)
	assert_gte(
		status.get_theme_font_size("font_size"),
		20,
		"error text is legible at native scale",
	)
	assert_eq(
		status.get_theme_color("font_color"), UiStyle.BAD, "errors still read red"
	)
	assert_true(
		card.get_global_rect().encloses(status.get_global_rect())
		or card.find_child("SaveStatusScroll", true, false) != null,
		"backing wraps the error text",
	)
	assert_true(
		_screen_rect(summary).encloses(card.get_global_rect()),
		"backed error stays inside the phone",
	)

func test_morning_long_localized_errors_wrap_fully_without_silent_loss() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	var status := summary.find_child("SaveStatus", true, false) as Label
	assert_not_null(status)
	if status == null:
		return
	await _settle()
	var screen_rect := _screen_rect(summary)
	var messages: Array[String] = [
		(
			"Save failed — this morning is not persisted. The storage card is "
			+ "full after the long festival season and the ledger could not be "
			+ "written; keep playing and try again."
		),
		"存檔失敗——今天早上的進度沒有保存。儲存卡在漫長的祭典季節之後已滿，帳目無法寫入；請繼續遊戲並再試一次，請不要關閉電源。",
		"セーブに失敗しました——今朝の進行は保存されていません。長い祭りの季節のあとでセーブ領域がいっぱいになり、帳簿を書き込めませんでした。そのまま遊んで、もう一度お試しください。",
	]
	for message in messages:
		summary.set_save_status(&"error", message)
		await _settle()
		assert_eq(
			status.max_lines_visible,
			-1,
			"failure detail is never silently capped",
		)
		assert_true(
			status.get_line_count() > 3,
			"long localized errors keep every wrapped line",
		)
		assert_eq(summary.save_status_text(), message, "full message preserved")
		var card := summary.find_child("SaveStatusCard", true, false) as Control
		assert_not_null(card)
		if card != null:
			assert_true(
				screen_rect.encloses(card.get_global_rect()),
				"backed error card stays inside the phone",
			)

func test_morning_full_content_long_error_keeps_acknowledge_reachable() -> void:
	var full := _morning_summary()
	full["crops_withered"] = 2
	# HPA-1339: a five-kind Kumo Mart parcel (three seed quantities plus
	# both tools). HPA-1270: the bag was full, so some seeds overflowed into
	# the warehouse and the overflow headline shows. HPA-1272: every sellable
	# item (HPA-1274 adds the three goods) as dense count chips or exactly six as three named rows, at real
	# multi-stack counts, and a season's first morning adds its card.
	var shipment_sets := [
		MorningFixture.shipments(MorningFixture.DENSE_COUNTS),
		MorningFixture.shipments(MorningFixture.SIX_COUNTS),
	]
	full["delivered"] = [
		{"item": &"komatsuna_seeds", "quantity": 6, "warehoused": 4},
		{"item": &"eggplant_seeds", "quantity": 2, "warehoused": 2},
		{"item": &"melon_seeds", "quantity": 1, "warehoused": 1},
		{"item": &"light_hoe", "quantity": 1, "warehoused": 0},
		{"item": &"harvest_basket", "quantity": 1, "warehoused": 0},
	]
	var warehoused := 7
	var delivered_state := [
		"komatsuna_seeds ×6", "eggplant_seeds ×2", "melon_seeds ×1",
		"light_hoe", "harvest_basket",
	]
	var shipped_kinds := ItemRules.sellable_ids().size()
	full["shipments"] = shipment_sets[0]
	var summary := _morning_panel(full)
	if summary == null:
		return
	var long_message := (
		"Save failed — this morning is not persisted. The storage card is "
		+ "full after the long festival season and the ledger could not be "
		+ "written; keep playing and try again."
	)
	var acknowledge := summary.find_child("Acknowledge", true, false) as Button
	var diary := summary.find_child("DiaryLine", true, false) as Label
	var diary_card := summary.find_child("DiaryCard", true, false) as Control
	var diary_heading := summary.find_child("DiaryHeading", true, false) as Label
	var frame := summary.find_child("PhoneFrame", true, false) as PhoneFrame
	var save_status := summary.find_child("SaveStatus", true, false) as Label
	var save_card := summary.find_child("SaveStatusCard", true, false) as Control
	var save_hint := summary.find_child("ScrollHint", true, false) as Label
	var parcel_card := summary.find_child("KumoMartCard", true, false) as Control
	var lock_clock := summary.find_child("LockTime", true, false) as Control
	var delivered_lines := summary.find_child("DeliveredLines", true, false) as Control
	var overflow_line: Label = null
	if parcel_card != null:
		overflow_line = parcel_card.find_child("Headline", true, false) as Label
	var shipment_rows: Array[Control] = []
	for index in shipped_kinds:
		shipment_rows.append(
			summary.find_child("Row_%d" % index, true, false) as Control
		)
	assert_not_null(acknowledge)
	assert_not_null(diary, "the morning summary carries the new day's diary")
	assert_not_null(diary_card, "the diary rides its own card")
	assert_not_null(diary_heading, "the diary card carries its day heading")
	assert_not_null(frame, "the morning summary keeps the shared phone chrome")
	assert_not_null(save_status)
	assert_not_null(save_card)
	assert_not_null(save_hint)
	assert_not_null(parcel_card, "the morning summary carries the parcel card")
	assert_not_null(lock_clock)
	assert_not_null(delivered_lines)
	assert_not_null(overflow_line, "the parcel card carries the overflow headline")
	for row in shipment_rows:
		assert_not_null(row, "every compact shipment row exists")
	if (
		acknowledge == null or diary == null or diary_card == null
		or diary_heading == null or frame == null
		or save_status == null or save_card == null or save_hint == null
		or parcel_card == null or lock_clock == null or delivered_lines == null
		or overflow_line == null or shipment_rows.has(null)
	):
		return
	assert_eq(diary.get_theme_font_size("font_size"), 16)
	assert_ne(diary.autowrap_mode, TextServer.AUTOWRAP_OFF)
	assert_eq(
		get_window().size,
		UiSettings.WINDOW_SIZE,
		"the matrix runs on the native 1920x1080 canvas",
	)
	assert_almost_eq(
		get_window().get_final_transform().x.x,
		1.0,
		0.01,
		"the native canvas draws at 1:1",
	)
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		# The diary keeps fourteen entries; check its first, middle and last,
		# then summer's first morning, which shows the season card instead.
		for case in shipment_sets.size() * 4:
			var lines: Array = shipment_sets[case / 4]
			var day: int = [2, 7, 14, SeasonFixture.SUMMER_START][case % 4]
			var shipped := lines.size()
			var dense := shipped > MorningSummaryPanel.COMPACT_SHIPMENTS
			full["shipments"] = lines
			full["shipping_income"] = MorningFixture.income(lines)
			full["money_after_shipping"] = MorningFixture.income(lines) + 42000
			full["completed_day"] = day - 1
			full["next_day"] = day
			full["season_withered"] = 3 if CalendarRules.is_season_start(day) else 0
			summary.present(full)
			summary.set_save_status(&"error", long_message)
			await _settle()
			var where := "%s day %d, %d crops" % [locale, day, shipped]
			var screen_rect := _screen_rect(summary)
			assert_eq(
				frame.size,
				PhoneFrame.PHONE_SIZE,
				"%s: the phone keeps its exact 560x920 bounds" % where,
			)
			var shipment_state := summary.summary_state()["shipments"] as Array
			assert_eq(
				shipment_state.size(), shipped,
				"%s: every shipment stays listed" % where,
			)
			assert_eq(
				summary.summary_state()["shipment_mode"],
				"dense" if dense else "compact",
				where,
			)
			for index in shipped_kinds:
				if index >= shipped:
					assert_false(
						shipment_rows[index].visible,
						"%s: unused shipment row %d hides" % [where, index],
					)
					continue
				var row := shipment_rows[index]
				assert_true(
					row.is_visible_in_tree(),
					"%s: shipment row %d stays visible" % [where, index],
				)
				assert_true(
					screen_rect.encloses(row.get_global_rect()),
					"%s: shipment row %d stays inside the phone"
						% [where, index],
				)
			assert_eq(
				summary.save_status_text(), long_message,
				"%s: the full save error survives present()" % where,
			)
			assert_false(
				lock_clock.is_visible_in_tree(),
				"%s: the save error takes the lock clock's height" % where,
			)
			assert_true(
				parcel_card.is_visible_in_tree(),
				"%s: the parcel card shows all five delivered kinds" % where,
			)
			assert_eq(
				summary.summary_state()["delivered"],
				delivered_state,
				"%s: all five delivered kinds are listed" % where,
			)
			for slot in delivered_lines.get_children() as Array[Control]:
				assert_true(
					slot.is_visible_in_tree()
						and parcel_card.get_global_rect().grow(0.5).encloses(
							slot.get_global_rect()
						),
					"%s: delivered %s shows inside its card" % [where, slot.name],
				)
			assert_eq(
				summary.summary_state()["delivery_overflow"],
				tr("Bag full: %d went to the warehouse") % warehoused,
				"%s: the overflow headline counts the warehoused seeds" % where,
			)
			assert_true(
				overflow_line.is_visible_in_tree()
					and parcel_card.get_global_rect().grow(0.5).encloses(
						overflow_line.get_global_rect()
					),
				"%s: the overflow headline shows inside its card" % where,
			)
			assert_eq(
				overflow_line.get_visible_line_count(),
				overflow_line.get_line_count(),
				"%s: the overflow headline keeps every wrapped line" % where,
			)
			assert_true(
				screen_rect.encloses(parcel_card.get_global_rect()),
				"%s: the parcel card stays inside the phone" % where,
			)
			assert_true(
				parcel_card.get_global_rect().end.y
					<= save_card.get_global_rect().position.y,
				"%s: the parcel card sits above the save error" % where,
			)
			assert_true(
				save_card.is_visible_in_tree(),
				"%s: the save error card stays visible" % where,
			)
			assert_eq(
				save_status.get_visible_line_count(),
				save_status.get_line_count(),
				"%s: the save error label keeps every wrapped line" % where,
			)
			assert_true(
				save_hint.visible,
				"%s: the long save error exposes its scroll hint" % where,
			)
			assert_true(
				screen_rect.encloses(save_card.get_global_rect()),
				"%s: the save error card stays inside the phone" % where,
			)
			assert_true(
				save_card.get_global_rect().end.y
					<= acknowledge.get_global_rect().position.y,
				"%s: the save error never covers acknowledge" % where,
			)
			if CalendarRules.is_season_start(day):
				var season_card := summary.find_child("SeasonCard", true, false) as Control
				assert_false(diary_card.visible, "%s: no diary on a season morning" % where)
				assert_true(season_card.is_visible_in_tree(), "%s: the season card shows" % where)
				assert_ne(summary.summary_state()["season_withered"], "", where)
				assert_true(
					screen_rect.encloses(season_card.get_global_rect()),
					"%s: the season card stays inside the phone" % where,
				)
			else:
				assert_eq(
					summary.summary_state()["diary_line"],
					ContentRules.diary_line(day),
					"%s: the diary shows that day's stable English source key" % where,
				)
				assert_eq(
					diary_heading.text,
					tr("Diary · %s") % DateText.short(day),
					"%s: the diary heading binds the new day" % where,
				)
				assert_eq(
					summary.summary_state()["action_text"],
					tr("Start %s") % DateText.long(day),
					"%s: the action caption reads sentence case" % where,
				)
				assert_true(
					screen_rect.encloses(diary_card.get_global_rect()),
					"%s: the diary card stays inside the phone" % where,
				)
				assert_true(
					diary_card.get_global_rect().encloses(diary.get_global_rect()),
					"%s: the diary body stays inside its card" % where,
				)
				assert_gte(
					diary.get_line_count(), 1,
					"%s: the diary is displayed" % where,
				)
				assert_lte(
					diary.get_line_count(), 2,
					"%s: the diary wraps to one or two lines" % where,
				)
				assert_eq(
					diary.get_visible_line_count(), diary.get_line_count(),
					"%s: the wrapped diary is fully displayed, not clipped" % where,
				)
				var diary_font := diary.get_theme_font("font")
				var diary_font_size := diary.get_theme_font_size("font_size")
				var wrapped := diary_font.get_multiline_string_size(
					diary.atr(diary.text),
					HORIZONTAL_ALIGNMENT_LEFT,
					diary.size.x,
					diary_font_size,
				)
				assert_true(
					diary.size.y >= wrapped.y - 0.5 and diary.size.x >= wrapped.x - 0.5,
					"%s: the Label's rect fits every wrapped line (%s vs %s)"
						% [where, diary.size, wrapped],
				)
				assert_true(
					screen_rect.encloses(diary.get_global_rect()),
					"%s: the diary stays inside the phone screen" % where,
				)
				assert_true(
					diary.get_global_rect().end.y
						<= acknowledge.get_global_rect().position.y,
					"%s: the diary stays above acknowledge" % where,
				)
			assert_true(
				screen_rect.encloses(acknowledge.get_global_rect()),
				"%s: acknowledge stays inside the phone" % where,
			)
			assert_true(
				acknowledge.get_global_rect().get_center().y
					> screen_rect.get_center().y,
				"%s: acknowledge stays reachable at the bottom" % where,
			)
			_assert_controls_inside(summary, "morning %s" % where)
	summary.set_save_status(&"saved")
	await _settle()
	assert_true(lock_clock.is_visible_in_tree(), "a good save brings the lock clock back")
	summary.set_save_status(&"error", long_message)
	await _settle()
	watch_signals(summary)
	await _click(acknowledge)
	assert_signal_emitted(summary, "acknowledged")

	# A lightweight smaller-window legibility spot check, not a second matrix.
	get_window().size = UiSettings.MIN_WINDOW_SIZE
	TranslationServer.set_locale("zh_TW")
	full["completed_day"] = 13
	full["next_day"] = 14
	summary.present(full)
	await _settle()
	assert_eq(
		summary.summary_state()["diary_line"],
		ContentRules.diary_line(14),
		"960x540 keeps the last diary source key",
	)
	assert_eq(
		diary_heading.text,
		tr("Diary · %s") % DateText.short(14),
		"960x540 keeps the last diary heading",
	)
	assert_eq(
		summary.summary_state()["action_text"],
		tr("Start %s") % DateText.long(14),
		"960x540 keeps the sentence-case Start caption",
	)
	assert_eq(diary.get_theme_font_size("font_size"), 16)
	assert_eq(
		diary.get_visible_line_count(), diary.get_line_count(),
		"960x540 displays the whole last diary line",
	)
	assert_eq(
		get_window().size,
		UiSettings.MIN_WINDOW_SIZE,
		"the smaller-window check runs on a real 960x540 window",
	)
	var window_scale := get_window().get_final_transform().x.x
	assert_almost_eq(
		window_scale, 0.5, 0.01,
		"the 1080p canvas scales to the 960x540 window",
	)
	assert_eq(
		frame.size, PhoneFrame.PHONE_SIZE,
		"the phone keeps its 560x920 logical bounds when scaled",
	)
	var window_rect := Rect2(Vector2.ZERO, Vector2(get_window().size))
	var scaled_phone := get_window().get_final_transform() * frame.get_global_rect()
	assert_almost_eq(
		scaled_phone.size.x, PhoneFrame.PHONE_SIZE.x * window_scale, 0.01,
		"the phone lands at its scaled physical size",
	)
	assert_almost_eq(
		scaled_phone.size.y, PhoneFrame.PHONE_SIZE.y * window_scale, 0.01,
		"the phone's full height fits the scaled window",
	)
	assert_true(
		window_rect.encloses(scaled_phone),
		"the scaled phone %s stays inside the 960x540 window" % scaled_phone,
	)
	_assert_controls_inside(summary, "morning day 14 at 960x540")
	get_window().size = UiSettings.WINDOW_SIZE
	await _settle()

func test_morning_long_error_scrolls_with_move_keys_and_shows_hint() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	summary.set_save_status(
		&"error",
		(
			"Save failed — this morning is not persisted. The storage card is "
			+ "full after the long festival season and the ledger could not be "
			+ "written; keep playing and try again."
		),
	)
	await _settle()
	var scroll := summary.find_child(
		"SaveStatusScroll", true, false
	) as ScrollContainer
	assert_not_null(scroll)
	var hint := summary.find_child("ScrollHint", true, false) as Label
	assert_not_null(hint, "a keyboard scroll hint exists")
	if scroll == null or hint == null:
		return
	assert_true(hint.visible, "hint shows only while the detail overflows")
	assert_false(hint.text.is_empty(), "hint is a real localized caption")
	assert_eq(scroll.scroll_vertical, 0, "a fresh error starts at the top")
	var spy := UnhandledSpy.new()
	add_child_autoqfree(spy)
	_press("move_down")
	await _settle()
	assert_gt(scroll.scroll_vertical, 0, "move_down reveals more detail")
	for _press_index in 6:
		_press("move_down")
	await _settle()
	var bottom := scroll.scroll_vertical
	assert_gt(bottom, 0)
	_press("move_down")
	await _settle()
	assert_eq(
		scroll.scroll_vertical, bottom, "move_down clamps at the last line"
	)
	_press("move_up")
	await _settle()
	assert_lt(scroll.scroll_vertical, bottom, "move_up scrolls back")
	assert_eq(spy.presses, [], "scrolling keys never leak into the world")
	watch_signals(summary)
	_press("ui_accept")
	await _settle()
	assert_signal_emitted(summary, "acknowledged")

func test_morning_short_status_hides_scroll_hint_and_ignores_move_keys() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	var scroll := summary.find_child(
		"SaveStatusScroll", true, false
	) as ScrollContainer
	assert_not_null(scroll)
	var hint := summary.find_child("ScrollHint", true, false) as Label
	assert_not_null(hint)
	if scroll == null or hint == null:
		return
	summary.set_save_status(&"saved")
	await _settle()
	assert_false(hint.visible, "no scroll affordance when the line fits")
	_press("move_down")
	await _settle()
	assert_eq(scroll.scroll_vertical, 0, "move_down is a no-op without overflow")
	summary.set_save_status(&"error", "Save failed — this morning is not persisted.")
	await _settle()
	assert_false(hint.visible, "the real localized message fits unclipped")
	_press("move_down")
	await _settle()
	assert_eq(scroll.scroll_vertical, 0, "short error still scrolls nowhere")
	summary.set_save_status(&"idle")
	await _settle()
	assert_false(hint.visible, "idle hides every save surface")

func test_market_day_morning_summary_stays_inside_the_phone() -> void:
	var market_eve := _morning_summary()
	market_eve["completed_day"] = MARKET_DAY - 1
	market_eve["next_day"] = MARKET_DAY
	market_eve["shipments"] = [
		{"item": &"turnip", "quantity": 2, "amount": 7000},
		{"item": &"potato", "quantity": 1, "amount": 8000},
		{"item": &"pumpkin", "quantity": 3, "amount": 30000},
	]
	var summary := _morning_panel(market_eve)
	if summary == null:
		return
	summary.set_save_status(&"saved")
	await _settle()
	_assert_controls_inside(summary, "morning market day")
	var state := summary.summary_state()
	assert_eq(state["action_text"], "Start 31 March")
	assert_eq(state["diary_line"], "", "the diary stops after fourteen entries")

func _primary_pill(button: Button) -> Control:
	assert_not_null(button)
	if button == null:
		return null
	return button.find_child("Pill", true, false) as Control

func _primary_specs() -> Array[Dictionary]:
	return [
		{"kind": "pause", "button": "Resume", "signal": &"resume_requested"},
		{"kind": "morning", "button": "Acknowledge", "signal": &"acknowledged"},
		{"kind": "sleep", "button": "Confirm", "signal": &"sleep_requested"},
	]

func _primary_panel(kind: String) -> Control:
	match kind:
		"pause":
			return _pause_panel()
		"morning":
			return _morning_panel()
		"sleep":
			return _sleep_panel(4)
	return null

func test_primary_action_pills_paint_exactly_over_their_native_hitboxes() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		for spec in _primary_specs():
			var panel := _primary_panel(spec["kind"])
			assert_not_null(panel, "%s %s panel" % [locale, spec["button"]])
			if panel == null:
				continue
			await _settle()
			var button := panel.find_child(
				spec["button"], true, false
			) as Button
			var pill := _primary_pill(button)
			assert_not_null(pill, "%s %s paints a pill" % [locale, spec["button"]])
			if pill == null:
				continue
			var pill_rect := pill.get_global_rect()
			var button_rect := button.get_global_rect()
			assert_almost_eq(
				pill_rect.position.x, button_rect.position.x, 0.5,
				"%s %s painted pill starts where the hitbox starts"
					% [locale, spec["button"]],
			)
			assert_almost_eq(
				pill_rect.end.x, button_rect.end.x, 0.5,
				"%s %s painted pill right edge is clickable"
					% [locale, spec["button"]],
			)
			assert_almost_eq(
				pill_rect.position.y, button_rect.position.y, 0.5,
				"%s %s painted pill top edge is clickable"
					% [locale, spec["button"]],
			)
			assert_almost_eq(
				pill_rect.end.y, button_rect.end.y, 0.5,
				"%s %s painted pill bottom edge is clickable"
					% [locale, spec["button"]],
			)
			assert_almost_eq(
				pill_rect.get_center().x, button_rect.get_center().x, 0.5,
				"%s %s paint and hitbox share a center"
					% [locale, spec["button"]],
			)
			panel.visible = false

func test_primary_action_pill_painted_edges_take_native_presses() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		for spec in _primary_specs():
			var panel := _primary_panel(spec["kind"])
			assert_not_null(panel, "%s %s panel" % [locale, spec["button"]])
			if panel == null:
				continue
			await _settle()
			var button := panel.find_child(
				spec["button"], true, false
			) as Button
			var pill := _primary_pill(button)
			assert_not_null(pill, "%s %s paints a pill" % [locale, spec["button"]])
			if pill == null:
				continue
			var pill_rect := pill.get_global_rect()
			var mid := pill_rect.size.y * 0.5
			watch_signals(panel)
			await _click_at(pill_rect.position + Vector2(4, mid))
			await _click_at(pill_rect.end - Vector2(4, mid))
			assert_signal_emit_count(
				panel, spec["signal"], 2,
				(
					"%s %s presses at both painted edges of the pill"
					% [locale, spec["button"]]
				),
			)
			panel.visible = false

func test_primary_action_pill_release_outside_cancels_the_press() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		for spec in _primary_specs():
			var panel := _primary_panel(spec["kind"])
			assert_not_null(panel, "%s %s panel" % [locale, spec["button"]])
			if panel == null:
				continue
			await _settle()
			var button := panel.find_child(
				spec["button"], true, false
			) as Button
			var pill := _primary_pill(button)
			if pill == null:
				continue
			var pill_rect := pill.get_global_rect()
			var mid := pill_rect.size.y * 0.5
			watch_signals(panel)
			await _press_at_release_outside(
				pill_rect.end - Vector2(4, mid)
			)
			assert_signal_not_emitted(
				panel, spec["signal"],
				(
					"%s %s release outside cancels the painted right edge press"
					% [locale, spec["button"]]
				),
			)
			panel.visible = false

func test_morning_acknowledge_hitbox_tracks_caption_changes() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	await _settle()
	var acknowledge := summary.find_child(
		"Acknowledge", true, false
	) as Button
	var pill := _primary_pill(acknowledge)
	assert_not_null(pill)
	if pill == null:
		return
	assert_almost_eq(
		pill.get_global_rect().size.x,
		acknowledge.get_global_rect().size.x,
		0.5,
		"present() lands the caption inside the hitbox",
	)
	var caption := pill.find_child("Text", true, false) as Label
	assert_not_null(caption)
	if caption == null:
		return
	caption.text = (
		"Save failed — this morning is not persisted. The storage card is full"
	)
	await _settle()
	assert_almost_eq(
		pill.get_global_rect().size.x,
		acknowledge.get_global_rect().size.x,
		0.5,
		"a longer caption keeps the hitbox synced to the paint",
	)
	assert_almost_eq(
		pill.get_global_rect().get_center().x,
		acknowledge.get_global_rect().get_center().x,
		0.5,
		"paint and hitbox stay centered after the caption changes",
	)

## HPA-1271: there is always a next morning, so the alarm always names it,
## the market day included.
func test_sleep_wake_day_names_tomorrows_date() -> void:
	for day in [1, 13, MARKET_DAY]:
		var sleep := _sleep_panel(day)
		if sleep == null:
			continue
		await _settle()
		var wake := sleep.find_child("WakeDay", true, false) as Label
		assert_not_null(wake)
		if wake == null:
			continue
		assert_true(
			wake.is_visible_in_tree(),
			"day %d alarm names tomorrow" % day,
		)
		assert_eq(
			wake.text,
			tr("%s · wake up") % DateText.with_weekday(day + 1),
			"day %d names day %d as the wake day" % [day, day + 1],
		)
		assert_eq(sleep.wake_day_text(), wake.text)
		assert_eq(
			sleep.market_warning_visible(),
			day == MARKET_DAY,
			"day %d shows the market warning only on the market day" % day,
		)
		var alarm := sleep.find_child("AlarmTime", true, false) as Label
		assert_not_null(alarm)
		if alarm != null:
			assert_eq(alarm.text, GameRules.format_time(GameRules.DAY_START_MINUTES))
	var market_eve := _sleep_panel(MARKET_DAY)
	if market_eve != null:
		await _settle()
		assert_eq(market_eve.wake_day_text(), "Thu 1 Apr · wake up")

func test_containment_assertion_checks_real_rects_not_ancestry() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	await _settle()
	var healthy := _containment_report(summary)
	assert_gt(
		int(healthy["checked"]),
		0,
		"the check inspects visible controls, not just ancestry",
	)
	assert_eq(
		healthy["offenders"], [],
		"a healthy lock screen has no out-of-screen controls",
	)
	var screen_rect := _screen_rect(summary)
	var lock := summary.find_child("LockTime", true, false) as Control
	assert_not_null(lock)
	if lock == null:
		return
	lock.global_position = Vector2(
		screen_rect.end.x - 6.0, lock.global_position.y
	)
	var flagged := _containment_report(summary)
	var names := ""
	for offender in flagged["offenders"] as Array[String]:
		names += offender + ";"
	assert_true(
		names.contains("LockTime"),
		"a screen descendant protruding the edge must be flagged",
	)

func test_containment_assertion_exempts_only_clipped_scroll_content() -> void:
	var summary := _morning_panel()
	if summary == null:
		return
	summary.set_save_status(
		&"error",
		(
			"Save failed — this morning is not persisted. The storage card is "
			+ "full after the long festival season and the ledger could not be "
			+ "written; keep playing and try again."
		),
	)
	await _settle()
	var scroll := summary.find_child(
		"SaveStatusScroll", true, false
	) as ScrollContainer
	var status := summary.find_child("SaveStatus", true, false) as Label
	assert_not_null(scroll)
	assert_not_null(status)
	if scroll == null or status == null:
		return
	var screen_rect := _screen_rect(summary)
	assert_true(
		screen_rect.encloses(scroll.get_global_rect()),
		"the scroll viewport itself is inside the screen",
	)
	assert_true(
		status.get_global_rect().size.y > scroll.get_global_rect().size.y,
		"the long label is genuinely clipped by the scroll viewport",
	)
	var report := _containment_report(summary)
	var names := ""
	for offender in report["offenders"] as Array[String]:
		names += offender + ";"
	assert_false(
		names.contains("SaveStatus"),
		"content clipped inside a verified viewport is exempt",
	)
	assert_gt(int(report["checked"]), 0, "the check really ran")

func test_sleep_market_day_shows_truthful_prompt_copy() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		for day in [1, 13]:
			var sleep := _sleep_panel(day)
			assert_not_null(sleep, "%s day %d sleep panel" % [locale, day])
			if sleep == null:
				continue
			await _settle()
			var question := sleep.find_child(
				"Question", true, false
			) as Label
			var hint := sleep.find_child("Hint", true, false) as Label
			assert_not_null(question)
			assert_not_null(hint)
			if question == null or hint == null:
				continue
			var context := "%s day %d" % [locale, day]
			assert_eq(
				question.tr(question.text),
				tr("Sleep until morning?"),
				"%s keeps the truthful normal-day question" % context,
			)
			assert_true(
				hint.is_visible_in_tree(),
				"%s keeps the overnight-growth hint" % context,
			)
			assert_eq(
				hint.tr(hint.text),
				tr("Crops you watered today grow overnight."),
				"%s keeps the overnight-growth copy" % context,
			)
			assert_false(
				sleep.market_warning_visible(),
				"%s keeps the market warning hidden" % context,
			)
			sleep.visible = false
		var market_sleep := _sleep_panel(MARKET_DAY)
		assert_not_null(market_sleep, "%s market day sleep panel" % locale)
		if market_sleep == null:
			continue
		await _settle()
		var question := market_sleep.find_child("Question", true, false) as Label
		var hint := market_sleep.find_child("Hint", true, false) as Label
		assert_not_null(question)
		assert_not_null(hint)
		if question == null or hint == null:
			continue
		var context := "%s market day" % locale
		assert_eq(
			question.tr(question.text),
			tr("Sleep through the market?"),
			"%s asks whether to sleep through the market" % context,
		)
		if locale != "en":
			assert_ne(
				question.tr(question.text),
				"Sleep through the market?",
				"%s market question is localized, not raw English" % context,
			)
		assert_true(
			hint.is_visible_in_tree(),
			"%s crops still grow over the market night" % context,
		)
		assert_true(
			market_sleep.market_warning_visible(),
			"%s shows the market day warning" % context,
		)
		var alarm := market_sleep.find_child("AlarmTime", true, false) as Label
		assert_not_null(alarm)
		if alarm != null:
			assert_eq(
				alarm.text,
				GameRules.format_time(GameRules.DAY_START_MINUTES),
				"%s keeps the 06:00 alarm target" % context,
			)
		var confirm := market_sleep.find_child("Confirm", true, false) as Button
		var pill := _primary_pill(confirm)
		assert_not_null(pill)
		if pill != null:
			assert_almost_eq(
				pill.get_global_rect().size.x,
				confirm.get_global_rect().size.x,
				0.5,
				"%s native hitbox still matches the wide painted pill" % context,
			)
			watch_signals(market_sleep)
			await _click(confirm)
			assert_signal_emitted(
				market_sleep,
				&"sleep_requested",
				"%s confirm still emits the sleep request" % context,
			)
		market_sleep.visible = false

func test_sleep_prompt_copy_restores_when_present_moves_between_days() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var sleep := _sleep_panel(4)
		assert_not_null(sleep, "%s sleep panel" % locale)
		if sleep == null:
			continue
		await _settle()
		var question := sleep.find_child("Question", true, false) as Label
		var hint := sleep.find_child("Hint", true, false) as Label
		assert_not_null(question)
		assert_not_null(hint)
		if question == null or hint == null:
			continue
		var context := "%s" % locale
		assert_eq(
			question.tr(question.text),
			tr("Sleep until morning?"),
			"%s starts on the normal question" % context,
		)
		sleep.present({"day": MARKET_DAY})
		await _settle()
		assert_eq(
			question.tr(question.text),
			tr("Sleep through the market?"),
			"%s re-present on the market day swaps the question" % context,
		)
		assert_true(sleep.market_warning_visible())
		sleep.present({"day": 4})
		await _settle()
		assert_eq(
			question.tr(question.text),
			tr("Sleep until morning?"),
			"%s re-present on day 4 restores the normal question" % context,
		)
		assert_true(
			hint.is_visible_in_tree(),
			"%s day 4 restores the overnight-growth hint" % context,
		)
		assert_eq(
			hint.tr(hint.text),
			tr("Crops you watered today grow overnight."),
			"%s day 4 restores the overnight-growth copy" % context,
		)
		sleep.present({"day": MARKET_DAY})
		await _settle()
		assert_eq(
			question.tr(question.text),
			tr("Sleep through the market?"),
			"%s second market present still tells the truth" % context,
		)
		sleep.visible = false

func _window_point(logical: Vector2) -> Vector2:
	return get_window().get_final_transform() * logical

func _sleep_panel_at(window_size: Vector2i, day: int) -> SleepPanel:
	var sleep := _sleep_panel(day)
	if sleep == null:
		return null
	get_window().size = window_size
	return sleep

func test_sleep_confirm_pill_spans_the_phone_interior() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		for window_size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
			for day in [4, MARKET_DAY]:
				var sleep := _sleep_panel_at(window_size, day)
				assert_not_null(
					sleep,
					"%s %s day %d sleep panel" % [locale, window_size, day],
				)
				if sleep == null:
					continue
				await _settle()
				var screen_rect := _screen_rect(sleep)
				var confirm := sleep.find_child(
					"Confirm", true, false
				) as Button
				var pill := _primary_pill(confirm)
				assert_not_null(
					pill,
					"%s %s day %d paints a confirm pill"
						% [locale, window_size, day],
				)
				if pill == null:
					continue
				var context := "%s %s day %d" % [locale, window_size, day]
				var pill_rect := pill.get_global_rect()
				var button_rect := confirm.get_global_rect()
				assert_almost_eq(
					pill_rect.position.x, button_rect.position.x, 0.5,
					"%s native click rect starts where the paint starts"
						% context,
				)
				assert_almost_eq(
					pill_rect.end.x, button_rect.end.x, 0.5,
					"%s native click rect ends where the paint ends" % context,
				)
				assert_almost_eq(
					pill_rect.size.x, button_rect.size.x, 0.5,
					"%s click rect is exactly as wide as the paint" % context,
				)
				var pill_ratio := pill_rect.size.x / screen_rect.size.x
				assert_almost_eq(
					pill_ratio, 0.9, 0.05,
					(
						"%s confirm pill spans ~90%% of the phone interior "
						+ "(ratio %.3f)"
					) % [context, pill_ratio],
				)
				var button_ratio := button_rect.size.x / screen_rect.size.x
				assert_almost_eq(
					button_ratio, 0.9, 0.05,
					(
						"%s confirm hitbox spans ~90%% of the phone interior "
						+ "(ratio %.3f)"
					) % [context, button_ratio],
				)
				assert_almost_eq(
					pill_rect.get_center().x, screen_rect.get_center().x, 0.5,
					"%s pill is centered on the screen" % context,
				)
				assert_true(
					screen_rect.encloses(pill_rect),
					"%s wide pill stays inside the phone screen" % context,
				)
				sleep.visible = false
		get_window().size = UiSettings.WINDOW_SIZE

func test_sleep_confirm_edges_take_native_presses_at_both_sizes() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		for window_size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
			for day in [4, MARKET_DAY]:
				var sleep := _sleep_panel_at(window_size, day)
				assert_not_null(
					sleep,
					"%s %s day %d sleep panel" % [locale, window_size, day],
				)
				if sleep == null:
					continue
				await _settle()
				var confirm := sleep.find_child(
					"Confirm", true, false
				) as Button
				var pill := _primary_pill(confirm)
				if pill == null:
					continue
				var pill_rect := pill.get_global_rect()
				var mid := pill_rect.size.y * 0.5
				watch_signals(sleep)
				await _click_at(
					_window_point(pill_rect.position + Vector2(4, mid))
				)
				await _click_at(
					_window_point(pill_rect.end - Vector2(4, mid))
				)
				assert_signal_emit_count(
					sleep,
					&"sleep_requested",
					2,
					(
						"%s %s day %d presses at both painted edges of the "
						+ "wide pill"
					) % [locale, window_size, day],
				)
				sleep.visible = false
		get_window().size = UiSettings.WINDOW_SIZE

func test_sleep_confirm_release_outside_cancels_at_both_sizes() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		for window_size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
			for day in [4, MARKET_DAY]:
				var sleep := _sleep_panel_at(window_size, day)
				assert_not_null(
					sleep,
					"%s %s day %d sleep panel" % [locale, window_size, day],
				)
				if sleep == null:
					continue
				await _settle()
				var confirm := sleep.find_child(
					"Confirm", true, false
				) as Button
				var pill := _primary_pill(confirm)
				if pill == null:
					continue
				var pill_rect := pill.get_global_rect()
				var mid := pill_rect.size.y * 0.5
				watch_signals(sleep)
				await _press_at_release_outside(
					_window_point(pill_rect.end - Vector2(4, mid))
				)
				assert_signal_not_emitted(
					sleep,
					&"sleep_requested",
					(
						"%s %s day %d release outside cancels the painted "
						+ "right edge press"
					) % [locale, window_size, day],
				)
				sleep.visible = false
		get_window().size = UiSettings.WINDOW_SIZE
