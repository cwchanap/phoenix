extends GutTest

const LOCALES := ["en", "zh_TW", "ja"]
const SETTINGS_TEST_PATH := "user://phoenix-phone-panels-settings.cfg"
const UNWRITABLE_SETTINGS_DIR := "user://phoenix-phone-panels-unwritable"

func after_each() -> void:
	TranslationServer.set_locale("en")
	if FileAccess.file_exists(SETTINGS_TEST_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_TEST_PATH))
	var unwritable := ProjectSettings.globalize_path(UNWRITABLE_SETTINGS_DIR)
	if DirAccess.dir_exists_absolute(unwritable):
		DirAccess.remove_absolute(unwritable)

func _spawn_panel(scene: String) -> Control:
	return _spawn_panel_at(scene, UiSettings.WINDOW_SIZE)

func _spawn_panel_at(scene: String, window_size: Vector2i) -> Control:
	get_window().size = window_size
	var panel := (load(scene) as PackedScene).instantiate() as Control
	assert_not_null(panel)
	if panel == null:
		return null
	var top := CanvasLayer.new()
	top.layer = 128
	add_child_autoqfree(top)
	top.add_child(panel)
	return panel

func _window_point(logical: Vector2) -> Vector2:
	return get_window().get_final_transform() * logical

func _snapshot(fields: Dictionary = {}) -> Dictionary:
	var session := GameSession.new()
	var state := session.state()
	BagFixture.seeds(state, {&"turnip": 3, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
	BagFixture.harvested(state, {&"turnip": 7, &"potato": 2, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
	state["pending_shipment"] = {&"turnip": 1, &"potato": 2, &"pumpkin": 1, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}
	for key in fields:
		state[key] = fields[key]
	assert_true(session.restore_state(state))
	return session.snapshot()

## HPA-955: a bin payout over ¥1,000,000 (150 Pumpkins at ¥14,000).
func _large_pending_shipment() -> Dictionary:
	var pending := ItemRules.empty_sellable_counts()
	pending[&"pumpkin"] = 150
	return pending

func _empty_bin_snapshot() -> Dictionary:
	var session := GameSession.new()
	var state := session.state()
	state["pending_shipment"] = {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}
	assert_true(session.restore_state(state))
	return session.snapshot()

func _crop(kind: StringName, growth: int) -> Dictionary:
	return {
		"kind": kind,
		"growth": growth,
		"dry_nights": 0,
		"watered_today": false,
	}

func _calendar_snapshot() -> Dictionary:
	var session := GameSession.new()
	var state := session.state()
	state["day"] = 3
	state["weather"] = &"sunny"
	state["weather_history"] = [&"sunny", &"rainy", &"sunny"]
	var farm: Array = state["farm"]
	farm[0]["tilled"] = true
	farm[0]["crop"] = _crop(&"turnip", 0)
	farm[1]["tilled"] = true
	farm[1]["crop"] = _crop(&"potato", 2)
	farm[2]["tilled"] = true
	farm[2]["crop"] = _crop(&"strawberry", 0)
	state["farm"] = farm
	assert_true(session.restore_state(state))
	return session.snapshot()

func _busy_calendar_snapshot() -> Dictionary:
	var session := GameSession.new()
	var state := session.state()
	state["day"] = 1
	state["weather"] = &"sunny"
	state["weather_history"] = [&"sunny"]
	var farm: Array = state["farm"]
	var crops: Array[Dictionary] = [
		_crop(&"turnip", 3),
		_crop(&"turnip", 2),
		_crop(&"turnip", 1),
		_crop(&"turnip", 0),
		_crop(&"potato", 1),
		_crop(&"potato", 0),
		_crop(&"strawberry", 0),
		_crop(&"strawberry", 0),
	]
	for index in crops.size():
		farm[index]["tilled"] = true
		farm[index]["crop"] = crops[index]
	state["farm"] = farm
	assert_true(session.restore_state(state))
	return session.snapshot()

func _three_kind_snapshot() -> Dictionary:
	var session := GameSession.new()
	var state := session.state()
	state["day"] = 10
	state["weather"] = &"sunny"
	state["weather_history"] = []
	for _day in 10:
		state["weather_history"].append(&"sunny")
	var farm: Array = state["farm"]
	farm[0]["tilled"] = true
	farm[0]["crop"] = _crop(&"turnip", 0)
	farm[1]["tilled"] = true
	farm[1]["crop"] = _crop(&"potato", 2)
	farm[2]["tilled"] = true
	farm[2]["crop"] = _crop(&"strawberry", 3)
	state["farm"] = farm
	assert_true(session.restore_state(state))
	return session.snapshot()

func _max_rows_snapshot() -> Dictionary:
	var session := GameSession.new()
	var state := session.state()
	state["day"] = 10
	state["weather"] = &"sunny"
	state["weather_history"] = []
	for _day in 10:
		state["weather_history"].append(&"sunny")
	var growths: Array[Array] = [
		[&"turnip", 2], [&"turnip", 1], [&"turnip", 0],
		[&"potato", 4], [&"potato", 3], [&"potato", 2], [&"potato", 1],
		[&"strawberry", 5], [&"strawberry", 4], [&"strawberry", 3],
	]
	var farm: Array = state["farm"]
	for index in growths.size():
		farm[index]["tilled"] = true
		farm[index]["crop"] = _crop(growths[index][0], growths[index][1])
	state["farm"] = farm
	assert_true(session.restore_state(state))
	return session.snapshot()

## 31 March, the market day: a ripe Turnip and a fresh Strawberry that will
## be ready in April.
func _market_day_snapshot() -> Dictionary:
	var session := GameSession.new()
	var state := session.state()
	state["day"] = 31
	state["weather"] = &"sunny"
	state["weather_history"] = []
	for _day in 31:
		state["weather_history"].append(&"sunny")
	var farm: Array = state["farm"]
	farm[0]["tilled"] = true
	farm[0]["crop"] = _crop(&"turnip", GameRules.growth_nights(GameRules.CropKind.TURNIP))
	farm[1]["tilled"] = true
	farm[1]["crop"] = _crop(&"strawberry", 0)
	state["farm"] = farm
	assert_true(session.restore_state(state))
	return session.snapshot()

## 1 May, Year 1 is a Saturday, so May's 31 days need all six grid rows.
func _may_snapshot() -> Dictionary:
	var session := GameSession.new()
	var state := session.state()
	state["day"] = 62
	state["weather"] = &"sunny"
	state["weather_history"] = [&"sunny"]
	var farm: Array = state["farm"]
	for index in GameRules.CropKind.size():
		farm[index]["tilled"] = true
		farm[index]["crop"] = _crop(GameRules.crop_key(index), 0)
	state["farm"] = farm
	assert_true(session.restore_state(state))
	return session.snapshot()

func _screen_descendants(panel: Control) -> Array:
	var screen := _frame(panel).get_node("Screen") as Control
	return screen.find_children("*", "Control", true, false)

func _assert_descendants_inside_screen(panel: Control, context: String) -> void:
	var screen := _frame(panel).get_node("Screen") as Control
	var screen_rect := screen.get_global_rect()
	for node in _screen_descendants(panel):
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		if control.get_global_rect().has_area() == false:
			continue
		assert_true(
			screen_rect.encloses(control.get_global_rect()),
			"%s escapes the phone screen at %s" % [control.get_path(), context],
		)

func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

func _text_fit_error(label: Label) -> String:
	if label == null:
		return "missing label"
	if not label.is_visible_in_tree():
		return "label is hidden"
	var rendered := label.atr(label.text)
	if label.uppercase:
		rendered = rendered.to_upper()
	var rendered_chars := rendered.length()
	var visible_chars := label.get_visible_characters()
	if visible_chars >= 0 and visible_chars < rendered_chars:
		return "visible_characters %d hides %d of %d characters" % [
			visible_chars, rendered_chars - visible_chars, rendered_chars,
		]
	if label.visible_ratio < 1.0 - 0.0001:
		return "visible_ratio %.3f hides characters" % label.visible_ratio
	if label.get_lines_skipped() > 0:
		return "lines_skipped %d hides lines" % label.get_lines_skipped()
	var box := label.get_theme_stylebox("normal")
	var insets := box.get_minimum_size() if box != null else Vector2.ZERO
	var available := Vector2(
		label.size.x - insets.x,
		label.size.y - insets.y,
	)
	if available.x <= 0.0 or available.y <= 0.0:
		return "label has no text area (%s inside %s)" % [available, label.size]
	var font := label.get_theme_font("font")
	if font == null:
		return "missing font"
	var paragraph := TextParagraph.new()
	paragraph.width = (
		available.x if label.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
	)
	paragraph.alignment = label.horizontal_alignment
	paragraph.line_spacing = float(label.get_theme_constant("line_spacing"))
	match label.autowrap_mode:
		TextServer.AUTOWRAP_ARBITRARY:
			paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_GRAPHEME_BOUND
		TextServer.AUTOWRAP_WORD:
			paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND
		TextServer.AUTOWRAP_WORD_SMART:
			paragraph.break_flags = (
				TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
			)
		_:
			paragraph.break_flags = TextServer.BREAK_MANDATORY
	paragraph.add_string(rendered, font, label.get_theme_font_size("font_size"))
	var lines := paragraph.get_line_count()
	for index in lines:
		var line_width := paragraph.get_line_size(index).x
		if line_width > available.x + 1.0:
			return "line %d of \"%s\" needs %.1fpx width, label has %.1fpx" % [
				index, rendered, line_width, available.x,
			]
	var needed := paragraph.get_size()
	if needed.x > available.x + 1.0:
		return "text \"%s\" needs %.1fpx width, label has %.1fpx" % [
			rendered, needed.x, available.x,
		]
	if needed.y > available.y + 1.0:
		return "text \"%s\" needs %.1fpx height, label has %.1fpx" % [
			rendered, needed.y, available.y,
		]
	if label.get_line_count() != lines:
		return "label shapes %d lines but wrapped text needs %d" % [
			label.get_line_count(), lines,
		]
	if label.get_max_lines_visible() >= 0 and lines > label.get_max_lines_visible():
		return "max_lines_visible %d hides %d of %d lines" % [
			label.get_max_lines_visible(), lines - label.get_max_lines_visible(), lines,
		]
	if label.get_visible_line_count() < lines:
		return "only %d of %d lines visible" % [label.get_visible_line_count(), lines]
	return ""

func _assert_text_fits_label(label: Label, context: String) -> void:
	var error := _text_fit_error(label)
	assert_eq(error, "", "%s: %s" % [context, error])

func test_text_fit_helper_rejects_truncation_and_translated_overflow() -> void:
	TranslationServer.set_locale("en")
	var label := UiStyle.label("¥1,000,000", 28, UiStyle.INK, 900)
	add_child_autofree(label)
	label.size = Vector2(400, 80)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(_text_fit_error(label), "", "a fitting ¥1,000,000 label passes")
	label.visible_characters = 2
	await get_tree().process_frame
	assert_ne(_text_fit_error(label), "", "visible_characters=2 is rejected")
	label.visible_characters = -1
	await get_tree().process_frame
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.clip_text = true
	label.text = "Supercalifragilisticexpialidocious"
	label.size = Vector2(40, 40)
	await get_tree().process_frame
	assert_ne(_text_fit_error(label), "", "a clipped unbreakable wrapped line is rejected")
	label.clip_text = false
	await get_tree().process_frame
	assert_ne(_text_fit_error(label), "", "an overflowing wrapped line is rejected")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = "Ship 300 · ¥1,050,000"
	label.size = Vector2(180, 160)
	await get_tree().process_frame
	assert_eq(_text_fit_error(label), "", "wrapped text that fits passes")
	TranslationServer.set_locale("ja")
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.clip_text = true
	label.text = "Bag"
	await get_tree().process_frame
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var source_width := font.get_string_size(
		"Bag", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
	).x
	var translated_width := font.get_string_size(
		label.atr("Bag"), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
	).x
	assert_gt(translated_width, source_width + 2.0, "ja translation is wider than the source")
	label.size = Vector2(source_width + 4.0, 80)
	await get_tree().process_frame
	assert_ne(_text_fit_error(label), "", "the wider translated text is measured")
	label.size = Vector2(translated_width + 4.0, 80)
	await get_tree().process_frame
	assert_eq(_text_fit_error(label), "", "the translated text fits when wide enough")
	# A 90px label with 30px side margins has only 30px of inner width:
	# 89px text fits the outer box but must fail against the content box.
	TranslationServer.set_locale("en")
	label.add_theme_font_size_override("font_size", 14)
	label.text = "¥1,000,000."
	var box := StyleBoxFlat.new()
	box.content_margin_left = 30.0
	box.content_margin_right = 30.0
	label.add_theme_stylebox_override("normal", box)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.clip_text = true
	label.size = Vector2(90, 60)
	await get_tree().process_frame
	var outer_font := label.get_theme_font("font")
	assert_almost_eq(
		outer_font.get_string_size("¥1,000,000.", 0, -1, 14).x, 89.0, 0.5,
		"the probe text measures 89px",
	)
	assert_ne(
		_text_fit_error(label), "",
		"a stylebox content margin of 30px shrinks the text area to 30px",
	)
	TranslationServer.set_locale("en")

func _frame(panel: Control) -> Control:
	return panel.get_node("Center/PhoneFrame") as Control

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

func _release_outside_then_inside(control: Control) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(40, 40)
	get_viewport().push_input(press)
	await get_tree().process_frame
	var center := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = center
	get_viewport().push_input(motion)
	await get_tree().process_frame
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = center
	get_viewport().push_input(release)
	await get_tree().process_frame

func _press_at_release_outside_at(global_pos: Vector2) -> void:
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

func _press_outside_release_at(global_pos: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(40, 40)
	get_viewport().push_input(press)
	await get_tree().process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = global_pos
	get_viewport().push_input(motion)
	await get_tree().process_frame
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = global_pos
	get_viewport().push_input(release)
	await get_tree().process_frame

func _drag_at(from_pos: Vector2, to_pos: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = from_pos
	get_viewport().push_input(press)
	await get_tree().process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = to_pos
	get_viewport().push_input(motion)
	await get_tree().process_frame
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = to_pos
	get_viewport().push_input(release)
	await get_tree().process_frame

func test_phone_frame_matches_reference_shell_geometry() -> void:
	var bag := _spawn_panel("res://scenes/ui/bag_panel.tscn") as BagPanel
	if bag == null:
		return
	bag.open_panel(_snapshot())
	await _settle()
	var frame := _frame(bag)
	assert_not_null(frame)
	if frame == null:
		return
	assert_eq(PhoneFrame.PHONE_SIZE, Vector2(560, 920))
	assert_almost_eq(frame.size.x, 560.0, 1.0, "phone stays 560 wide")
	assert_almost_eq(frame.size.y, 920.0, 1.0, "phone stays 920 tall")
	var screen := frame.get_node("Screen") as Control
	var island := frame.find_child("Island", true, false) as Control
	assert_not_null(island, "notch island must exist")
	assert_not_null(screen)
	if island == null or screen == null:
		return
	var island_rect := island.get_global_rect()
	assert_almost_eq(island_rect.size.x, 130.0, 2.0, "notch island width")
	assert_almost_eq(island_rect.size.y, 36.0, 2.0, "notch island height")
	assert_almost_eq(
		island_rect.get_center().x,
		screen.get_global_rect().get_center().x,
		2.0,
		"notch centres on the screen",
	)
	assert_almost_eq(
		island_rect.position.y - screen.get_global_rect().position.y,
		14.0,
		2.0,
		"notch sits 14px under the screen top",
	)
	var bars := frame.find_child("Bars", true, false) as Control
	var battery := frame.find_child("Battery", true, false) as Control
	assert_not_null(bars, "signal bars cluster")
	assert_not_null(battery, "battery indicator")
	if bars != null:
		assert_eq(bars.get_child_count(), 4, "four signal bars")
	var home := frame.find_child("HomeIndicator", true, false) as Control
	assert_not_null(home, "home indicator strip")
	if home != null:
		assert_almost_eq(home.size.y, 26.0, 2.0, "home strip height")
		var bar := home.find_child("Bar", true, false) as Control
		assert_not_null(bar)
		if bar != null:
			assert_almost_eq(bar.size.x, 160.0, 2.0, "home bar width")
			assert_almost_eq(bar.size.y, 6.0, 1.0, "home bar height")

func test_app_header_band_shows_gradient_jp_subtitle_and_light_status() -> void:
	var bag := _spawn_panel("res://scenes/ui/bag_panel.tscn") as BagPanel
	if bag == null:
		return
	bag.open_panel(_snapshot())
	bag.set_status_time("09:20")
	await _settle()
	var frame := _frame(bag)
	var band := frame.find_child("HeaderBand", true, false) as Control
	assert_not_null(band, "integrated app header band")
	if band == null:
		return
	assert_true(band.size.y >= 150.0, "band covers status row and app bar")
	var gradient := band.find_child("Gradient", true, false) as TextureRect
	assert_not_null(gradient, "band carries the header gradient")
	if gradient != null:
		assert_true(gradient.visible)
		assert_true(
			gradient.get_global_rect().size.x >= band.get_global_rect().size.x - 1.0,
			"gradient fills the band",
		)
	var jp := frame.find_child("JpSubtitle", true, false) as Label
	assert_not_null(jp, "Japanese app subtitle")
	if jp != null:
		assert_eq(jp.text, "かばん")
		assert_true(jp.visible, "English shows the Japanese kicker over the gradient band")
	var title := frame.find_child("AppTitle", true, false) as Label
	assert_not_null(title, "app title")
	if title != null:
		assert_eq(title.text, "Bag")
		assert_true(title.get_theme_font_size("font_size") >= 34, "app title font")
	var time := frame.find_child("Time", true, false) as Label
	assert_not_null(time)
	if time != null:
		assert_eq(time.text, "09:20")
		assert_eq(
			time.get_theme_color("font_color"),
			UiStyle.CARD,
			"status ink turns light on the gradient band",
		)

func _bag_slots(bag: BagPanel) -> Array[Control]:
	var grid := bag.find_child("Grid", true, false) as GridContainer
	var slots: Array[Control] = []
	if grid == null:
		return slots
	for child in grid.get_children():
		if child is Panel and (child as Control).visible:
			slots.append(child as Control)
	return slots

func test_bag_grid_shows_one_tile_per_stack_and_the_stack_meter() -> void:
	var bag := _spawn_panel("res://scenes/ui/bag_panel.tscn") as BagPanel
	if bag == null:
		return
	bag.open_panel(_snapshot())
	await _settle()
	assert_eq(bag.meter_text(), "3 / 40")
	assert_eq(bag.tab_text(BagPanel.Tab.BAG), "Bag 3 / 40")
	assert_eq(bag.tab_text(BagPanel.Tab.WAREHOUSE), "Warehouse 0 / 100")
	assert_eq(
		bag.stacks(),
		[
			{"item": &"turnip_seeds", "count": 3},
			{"item": &"turnip", "count": 7},
			{"item": &"potato", "count": 2},
		],
		"Type order: seeds first, then crops, each in table order",
	)
	assert_eq(bag.selected_stack(), {"item": &"turnip_seeds", "count": 3})
	var screen := _frame(bag).get_node("Screen") as Control
	var slots := _bag_slots(bag)
	assert_eq(slots.size(), 3, "one tile per stack, no blank slots")
	var counts := ["3", "7", "2"]
	for index in slots.size():
		var slot := slots[index]
		var slot_rect := slot.get_global_rect()
		assert_true(slot.size.x >= 68.0, "slots are thumb-sized")
		assert_almost_eq(slot.size.x, slot.size.y, 3.0, "slots stay square")
		assert_true(screen.get_global_rect().encloses(slot_rect))
		var icon := slot.find_child("Icon", false, false) as TextureRect
		assert_not_null(icon.texture)
		assert_true(icon.size.x >= 48.0, "slot icon is readable")
		assert_true(slot_rect.encloses(icon.get_global_rect()), "icon stays inside its slot")
		assert_almost_eq(icon.get_global_rect().get_center(), slot_rect.get_center(), Vector2.ONE)
		var count := slot.find_child("Count", false, false) as Label
		assert_eq(count.text, counts[index])
		assert_true(slot_rect.encloses(count.get_global_rect()), "count stays inside its slot")

func test_bag_detail_preserves_rules_content() -> void:
	var bag := _spawn_panel("res://scenes/ui/bag_panel.tscn") as BagPanel
	if bag == null:
		return
	var session := GameSession.new()
	var state := session.state()
	state["bag"] = {&"turnip_seeds": 3, &"komatsuna_seeds": 4, &"turnip": 7, &"melon": 1}
	state["warehouse"] = {&"turnip": 12}
	state["money"] = 1000000
	assert_true(session.restore_state(state))
	bag.open_panel(session.snapshot())
	await _settle()
	assert_eq(bag.detail_title_text(), "Turnip seeds")
	assert_eq(bag.detail_type_text(), "Seeds")
	assert_eq(bag.detail_favourite_text(), "Hana's favourite")
	assert_eq(bag.detail_description_text(), "Cheapest and fastest of the town seeds.")
	assert_eq(bag.detail_chip_texts(), ["In bag 3", "Stored 0", "3 nights"])
	assert_false(bag.detail_store_tag_visible(), "town seeds carry no store tag")
	assert_eq(bag.action_text(), "Send to warehouse")
	assert_true(bag.action_enabled())

	# HPA-1339: a Kumo Mart seed names its store and, with no fan, no favourite.
	await _press("move_right")
	assert_eq(bag.detail_title_text(), "Komatsuna seeds")
	assert_eq(
		bag.detail_description_text(),
		"Fastest crop: two nights from seed to harvest. A good late planting.",
	)
	assert_true(bag.detail_store_tag_visible())
	assert_eq(bag.detail_favourite_text(), "")

	await _press("move_right")
	assert_eq(bag.detail_title_text(), "Turnip")
	assert_eq(bag.detail_type_text(), "Crop")
	assert_eq(bag.detail_chip_texts(), ["In bag 7", "Stored 12", "Sells ¥3,500"])
	await _press("move_right")
	assert_eq(bag.detail_title_text(), "Melon")
	assert_eq(bag.detail_chip_texts(), ["In bag 1", "Stored 0", "Sells ¥20,000"])

	# HPA-955: the highest crop value's Sells chip fits its card and phone.
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		bag.open_panel(session.snapshot())
		await _settle()
		for _step in 3:
			await _press("move_right")
		await _settle()
		assert_eq(bag.detail_title_text(), tr("Melon"), "%s: Melon detail" % locale)
		var sells := tr("Sells %s") % MoneyText.yen(ItemRules.sale_value(&"melon"))
		assert_eq(sells, tr("Sells %s") % "¥20,000")
		assert_true(
			bag.detail_chip_texts().has(sells),
			"%s: Sells chip reads %s, got %s" % [locale, sells, bag.detail_chip_texts()],
		)
		var detail := bag.find_child("Detail", true, false) as Control
		assert_not_null(detail, "%s: the Detail card exists" % locale)
		if detail == null:
			continue
		var sold_label: Label = null
		for node in detail.find_children("*", "Label", true, false) as Array[Label]:
			if node.text == sells and node.is_visible_in_tree():
				sold_label = node
		assert_not_null(sold_label, "%s: the Sells chip label renders" % locale)
		if sold_label != null:
			_assert_text_fits_label(sold_label, "%s Bag Sells chip" % locale)
			var chip := sold_label.get_parent().get_parent() as Control
			assert_not_null(chip, "%s: the Sells chip wraps its label" % locale)
			if chip != null:
				assert_true(
					chip.get_global_rect().grow(0.5).encloses(sold_label.get_global_rect()),
					"%s: the Sells text fits its chip" % locale,
				)
				assert_true(
					detail.get_global_rect().grow(0.5).encloses(chip.get_global_rect()),
					"%s: the Sells chip fits the Detail card" % locale,
				)
		var screen := _frame(bag).get_node("Screen") as Control
		assert_true(
			screen.get_global_rect().grow(0.5).encloses(detail.get_global_rect()),
			"%s: the Detail card fits the phone" % locale,
		)
		_assert_descendants_inside_screen(bag, "%s Melon Sells chip" % locale)
	TranslationServer.set_locale("en")

func test_bag_info_row_shows_the_shipping_bin() -> void:
	var bag := _spawn_panel("res://scenes/ui/bag_panel.tscn") as BagPanel
	if bag == null:
		return
	bag.open_panel(_snapshot())
	await _settle()
	assert_eq(bag.info_title_text(), "4 items in the bin")
	assert_eq(bag.info_note_text(), "Pays out tomorrow morning")
	assert_eq(bag.info_value_text(), "+¥32,500")

	bag.present(_empty_bin_snapshot())
	await _settle()
	assert_true(bag.visible, "present never closes the panel")
	assert_eq(bag.info_value_text(), "", "an empty bin shows no payout")
	var title := bag.find_child("Info", true, false).find_child("Title", true, false) as Label
	assert_ne(
		title.auto_translate_mode,
		Node.AUTO_TRANSLATE_MODE_DISABLED,
		"the empty line is auto-translated, not baked English",
	)
	var expected_copy := {
		"en": "The bin is empty",
		"zh_TW": "出貨箱是空的",
		"ja": "出荷箱は空です",
	}
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		await _settle()
		assert_eq(title.atr(title.text), expected_copy[locale], "%s: the empty bin line" % locale)
	TranslationServer.set_locale("en")

	# HPA-955: a bin payout over ¥1,000,000 fits its info card and the phone.
	var large := _snapshot({
		"money": 1000000,
		"pending_shipment": _large_pending_shipment(),
	})
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		bag.open_panel(large)
		await _settle()
		assert_eq(bag.info_title_text(), tr("%d items in the bin") % 150, "%s: bin count" % locale)
		assert_eq(bag.info_value_text(), "+¥2,100,000", "%s: large bin payout" % locale)
		var info := bag.find_child("Info", true, false) as Control
		assert_not_null(info, "%s: the Info card exists" % locale)
		if info == null:
			continue
		var info_rect := info.get_global_rect().grow(0.5)
		for part in ["Title", "Value", "Note"]:
			var label := info.find_child(part, true, false) as Label
			assert_not_null(label, "%s: Info %s exists" % [locale, part])
			if label != null:
				_assert_text_fits_label(label, "%s Bag info %s" % [locale, part])
				assert_true(
					info_rect.encloses(label.get_global_rect()),
					"%s: Info %s fits its card" % [locale, part],
				)
		var screen := _frame(bag).get_node("Screen") as Control
		assert_true(
			screen.get_global_rect().grow(0.5).encloses(info.get_global_rect()),
			"%s: the Info card fits the phone" % locale,
		)
		_assert_descendants_inside_screen(bag, "%s ¥1,000,000 Bag info" % locale)
	TranslationServer.set_locale("en")

func test_bag_slot_click_selects_and_a_second_click_opens_the_sheet() -> void:
	var bag := _spawn_panel("res://scenes/ui/bag_panel.tscn") as BagPanel
	if bag == null:
		return
	bag.open_panel(_snapshot())
	await _settle()
	var slots := _bag_slots(bag)
	assert_eq(slots.size(), 3)
	if slots.size() < 3:
		return
	await _click(slots[2])
	assert_eq(bag.selected_stack(), {"item": &"potato", "count": 2})
	assert_eq(bag.detail_title_text(), "Potato")
	assert_false(bag.is_sheet_open())
	await _click(slots[2])
	assert_true(bag.is_sheet_open(), "clicking the selected tile opens its sheet")
	assert_eq(bag.selected_quantity(), 2, "the sheet starts on the whole stack")

func test_bag_clicks_do_nothing_while_hidden() -> void:
	var bag := _spawn_panel("res://scenes/ui/bag_panel.tscn") as BagPanel
	if bag == null:
		return
	bag.open_panel(_snapshot())
	await _settle()
	var slots := _bag_slots(bag)
	if slots.size() < 3:
		return
	var center := slots[2].get_global_rect().get_center()
	bag.visible = false
	await _settle()
	await _click_at(center)
	assert_eq(bag.selected_stack()["item"], &"turnip_seeds", "a hidden tile cannot be clicked")

func test_bag_hints_live_in_the_phone_footer() -> void:
	var bag := _spawn_panel("res://scenes/ui/bag_panel.tscn") as BagPanel
	if bag == null:
		return
	bag.open_panel(_snapshot())
	await _settle()
	var frame := _frame(bag)
	var footer := frame.find_child("Footer", true, false) as Control
	assert_not_null(footer, "frame footer bar")
	if footer == null:
		return
	assert_true(footer.visible, "footer shows once hints mount")
	var screen := frame.get_node("Screen") as Control
	assert_true(
		screen.get_global_rect().encloses(footer.get_global_rect()),
		"footer stays inside the phone screen",
	)
	var home := frame.find_child("HomeIndicator", true, false) as Control
	assert_not_null(home)
	if home != null:
		assert_almost_eq(
			footer.get_global_rect().end.y,
			home.get_global_rect().position.y,
			2.0,
			"footer sits directly above the home indicator",
		)
	var hints := footer.find_children("*", "Label", true, false)
	var texts: Array[String] = []
	for hint in hints:
		texts.append((hint as Label).text)
	assert_true(texts.has("move"), "footer keeps the move hint")
	assert_true(texts.has("close"), "footer keeps the close hint")

func test_phone_bottom_bar_is_a_rounded_surface_tall_enough_for_its_corners() -> void:
	var bag := _spawn_panel("res://scenes/ui/bag_panel.tscn") as BagPanel
	if bag == null:
		return
	bag.open_panel(_snapshot())
	await _settle()
	var frame := _frame(bag)
	var screen := frame.get_node("Screen") as Control
	var bottom := frame.find_child("BottomBar", true, false) as PanelContainer
	assert_not_null(bottom, "one bottom surface owns the rounded corners")
	if bottom == null or screen == null:
		return
	assert_true(
		bottom.size.y >= 112.0,
		"bottom bar spans enough height for the 56px screen corners",
	)
	assert_true(
		screen.get_global_rect().encloses(bottom.get_global_rect()),
		"bottom bar stays inside the screen",
	)
	var box := bottom.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(box)
	if box == null:
		return
	assert_eq(
		box.corner_radius_bottom_left,
		PhoneFrame.SCREEN_RADIUS,
		"bottom-left matches screen corner",
	)
	assert_eq(
		box.corner_radius_bottom_right,
		PhoneFrame.SCREEN_RADIUS,
		"bottom-right matches screen corner",
	)
	var footer := frame.find_child("Footer", true, false) as PanelContainer
	var home := frame.find_child("HomeIndicator", true, false) as PanelContainer
	assert_not_null(footer)
	assert_not_null(home)
	if footer != null:
		var footer_box := footer.get_theme_stylebox("panel") as StyleBoxFlat
		assert_true(
			footer_box == null or footer_box.bg_color.a < 0.05,
			"footer paints no background of its own",
		)
	if home != null:
		var home_box := home.get_theme_stylebox("panel") as StyleBoxFlat
		assert_true(
			home_box == null or home_box.bg_color.a < 0.05,
			"home indicator paints no background of its own",
		)

func test_almanac_art_is_composited_inside_the_rounded_artbox() -> void:
	var almanac := _spawn_panel("res://scenes/ui/almanac_panel.tscn") as AlmanacPanel
	if almanac == null:
		return
	almanac.open_panel(_snapshot())
	await _settle()
	var art := almanac.find_child("Art", true, false) as TextureRect
	assert_not_null(art)
	if art == null:
		return
	var texture := art.texture as ImageTexture
	assert_not_null(texture, "art surface is a composited image, not the raw PNG")
	if texture == null:
		return
	var image := texture.get_image()
	assert_not_null(image)
	if image == null:
		return
	assert_eq(
		image.get_size(), Vector2i(488, 300),
		"composite covers the whole artbox (sky plus art)",
	)
	for corner in [
		Vector2i(0, 0), Vector2i(487, 0), Vector2i(0, 299), Vector2i(487, 299)
	]:
		assert_almost_eq(
			image.get_pixelv(corner).a,
			0.0,
			0.01,
			"composite corner %s stays transparent" % corner,
		)
	assert_true(
		image.get_pixel(244, 150).a > 0.5,
		"composite centre is opaque",
	)

func test_growth_pips_and_page_dots_render_rounded_gradient_pills() -> void:
	var almanac := _spawn_panel("res://scenes/ui/almanac_panel.tscn") as AlmanacPanel
	if almanac == null:
		return
	almanac.open_panel(_snapshot())
	await _settle()
	var pips := almanac.find_child("GrowthPips", true, false) as Control
	assert_not_null(pips)
	if pips != null:
		var on := pips.get_child(0).get_node("On") as TextureRect
		assert_not_null(on)
		if on != null:
			var pip_texture := on.texture as ImageTexture
			assert_not_null(
				pip_texture, "growth pip on-state is a baked rounded pill"
			)
			if pip_texture != null:
				var pip_image := pip_texture.get_image()
				assert_almost_eq(
					pip_image.get_pixel(0, 0).a, 0.0, 0.05,
					"pip corner stays transparent",
				)
				assert_true(
					pip_image.get_pixel(
						int(pip_image.get_width() / 2.0),
						int(pip_image.get_height() / 2.0),
					).a > 0.9,
					"pip centre stays opaque",
				)
	var dots := almanac.find_child("PageDots", true, false) as Control
	assert_not_null(dots)
	if dots != null:
		var dot_on := dots.get_child(0).get_node("On") as TextureRect
		assert_not_null(dot_on)
		if dot_on != null:
			var dot_texture := dot_on.texture as ImageTexture
			assert_not_null(
				dot_texture, "page marker on-state is a baked rounded pill"
			)
			if dot_texture != null:
				var dot_image := dot_texture.get_image()
				assert_almost_eq(
					dot_image.get_pixel(0, 0).a, 0.0, 0.05,
					"page marker corner stays transparent",
				)

func test_almanac_composes_each_crop_art_once_for_the_panel_lifetime() -> void:
	var almanac := _spawn_panel("res://scenes/ui/almanac_panel.tscn") as AlmanacPanel
	if almanac == null:
		return
	almanac.open_panel(_snapshot())
	await _settle()
	var art := almanac.find_child("Art", true, false) as TextureRect
	assert_not_null(art)
	if art == null:
		return
	var turnip := art.texture
	almanac.present(_snapshot())
	assert_same(
		art.texture, turnip, "re-presenting the same page reuses the texture"
	)
	await _press("move_right")
	await _settle()
	var potato := art.texture
	assert_true(potato != null and potato != turnip, "page turn swaps texture")
	await _press("move_right")
	await _settle()
	var pumpkin := art.texture
	assert_true(pumpkin != turnip and pumpkin != potato)
	await _press("move_left")
	await _settle()
	assert_same(art.texture, potato, "revisiting a page reuses its cached texture")
	await _press("move_left")
	await _settle()
	assert_same(art.texture, turnip, "first page keeps its cached texture")

func test_almanac_renders_reference_surface() -> void:
	var almanac := _spawn_panel("res://scenes/ui/almanac_panel.tscn") as AlmanacPanel
	if almanac == null:
		return
	almanac.open_panel(_snapshot())
	await _settle()
	var frame := _frame(almanac)
	var jp := frame.find_child("JpSubtitle", true, false) as Label
	assert_not_null(jp)
	if jp != null:
		assert_eq(jp.text, "作物図鑑")
	var chip := frame.find_child("PageChip", true, false) as Label
	assert_not_null(chip, "page indicator chip")
	if chip != null:
		assert_eq(chip.text, "1 of 12")
	var artbox := almanac.find_child("ArtBox", true, false) as Control
	assert_not_null(artbox, "full-size crop art region")
	if artbox == null:
		return
	assert_true(artbox.size.x >= 460.0, "artbox spans the app content")
	assert_true(artbox.size.y >= 290.0, "artbox is full-size, not a thumbnail")
	var art := artbox.find_child("Art", true, false) as TextureRect
	assert_not_null(art)
	if art != null:
		assert_not_null(art.texture)
	var name_label := almanac.find_child("Name", true, false) as Label
	assert_not_null(name_label)
	if name_label != null:
		assert_true(name_label.get_theme_font_size("font_size") >= 30)
	assert_eq(almanac.crop_name_text(), "Turnip")
	assert_eq(almanac.crop_seed_text(), "¥2,000")
	assert_eq(almanac.crop_sell_text(), "¥3,500")
	assert_eq(almanac.crop_margin_text(), "+¥1,500")
	var pips := almanac.find_child("GrowthPips", true, false) as Control
	assert_not_null(pips)
	if pips != null:
		assert_eq(pips.get_child_count(), GameRules.max_growth_nights())
	var dots := almanac.find_child("PageDots", true, false) as Control
	assert_not_null(dots)
	if dots != null:
		assert_eq(dots.get_child_count(), GameRules.CropKind.size())
		var active := dots.get_child(0) as Control
		assert_true(active.size.x >= 24.0, "active page marker is a pill, not a dot")
		var idle := dots.get_child(1) as Control
		assert_true(idle.size.x <= 12.0, "idle page marker is a dot")

func test_almanac_still_pages_with_move_keys() -> void:
	var almanac := _spawn_panel("res://scenes/ui/almanac_panel.tscn") as AlmanacPanel
	if almanac == null:
		return
	almanac.open_panel(_snapshot())
	await _settle()
	await _press("move_right")
	assert_eq(almanac.selected_kind(), GameRules.CropKind.POTATO)
	assert_eq(almanac.crop_name_text(), "Potato")
	assert_eq(almanac.crop_seed_text(), "¥3,000")
	assert_eq(almanac.crop_sell_text(), "¥7,500")
	assert_eq(almanac.crop_margin_text(), "+¥4,500")
	var chip := _frame(almanac).find_child("PageChip", true, false) as Label
	assert_not_null(chip)
	if chip != null:
		assert_eq(chip.text, "2 of 12")
	assert_false(almanac.store_tag_visible())

	# Past the town crops come the Kumo Mart pages.
	for _step in 4:
		await _press("move_right")
	assert_eq(almanac.selected_kind(), GameRules.CropKind.MELON)
	assert_eq(almanac.crop_name_text(), "Melon")
	assert_eq(almanac.crop_seed_text(), "¥11,000")
	assert_eq(almanac.crop_sell_text(), "¥20,000")
	assert_eq(almanac.crop_margin_text(), "+¥9,000")
	assert_true(almanac.store_tag_visible())
	assert_eq(almanac.store_tag_text(), "Kumo Mart")
	assert_eq(almanac.season_chip_names(), ["Summer"])
	assert_eq(almanac.crop_favourite_text(), "")
	if chip != null:
		assert_eq(chip.text, "6 of 12")
	await _press("move_left")
	await _press("move_left")
	assert_eq(almanac.selected_kind(), GameRules.CropKind.KOMATSUNA)
	assert_eq(almanac.season_chip_names(), ["Spring", "Autumn", "Winter"])

	# HPA-1272: a town crop nobody favours names the Seed Shop instead.
	for _step in 4:
		await _press("move_right")
	assert_eq(almanac.selected_kind(), GameRules.CropKind.TOMATO)
	assert_eq(almanac.crop_name_text(), "Tomato")
	assert_eq(almanac.store_tag_text(), "Seed Shop")
	assert_eq(almanac.season_chip_names(), ["Summer"])
	await _press("move_left")
	assert_eq(almanac.store_tag_text(), "Kumo Mart", "Strawberry comes from Kumo Mart")
	assert_eq(almanac.season_chip_names(), ["Spring"])
	if chip != null:
		assert_eq(chip.text, "7 of 12")
	_assert_descendants_inside_screen(almanac, "almanac with three season chips")

	# HPA-955: the highest seed and sell values fit their stat cells and phone.
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		almanac.open_panel(_snapshot({"money": 1000000}))
		await _settle()
		for _step in 5:
			await _press("move_right")
		await _settle()
		assert_eq(almanac.selected_kind(), GameRules.CropKind.MELON, "%s: Melon page" % locale)
		assert_eq(almanac.crop_name_text(), "Melon", "%s: Melon name" % locale)
		assert_eq(almanac.crop_seed_text(), "¥11,000", "%s: seed value" % locale)
		assert_eq(almanac.crop_sell_text(), "¥20,000", "%s: sell value" % locale)
		for cell_name in ["SeedCell", "SellCell"]:
			var cell := almanac.find_child(cell_name, true, false) as Control
			assert_not_null(cell, "%s: %s exists" % [locale, cell_name])
			if cell == null:
				continue
			var value := cell.find_child("Value", true, false) as Label
			assert_not_null(value)
			if value != null:
				_assert_text_fits_label(value, "%s Almanac %s" % [locale, cell_name])
				assert_true(
					cell.get_global_rect().grow(0.5).encloses(value.get_global_rect()),
					"%s: %s value fits its cell" % [locale, cell_name],
				)
			var screen := _frame(almanac).get_node("Screen") as Control
			assert_true(
				screen.get_global_rect().grow(0.5).encloses(cell.get_global_rect()),
				"%s: %s fits the phone" % [locale, cell_name],
			)
		_assert_descendants_inside_screen(almanac, "%s ¥11,000/¥20,000 almanac" % locale)
	TranslationServer.set_locale("en")

func test_almanac_page_dots_page_with_a_pointer() -> void:
	var almanac := _spawn_panel("res://scenes/ui/almanac_panel.tscn") as AlmanacPanel
	if almanac == null:
		return
	almanac.open_panel(_snapshot())
	await _settle()
	var dots := almanac.find_child("PageDots", true, false) as Control
	assert_not_null(dots)
	if dots == null:
		return
	await _click(dots.get_child(2) as Control)
	assert_eq(almanac.selected_kind(), GameRules.CropKind.PUMPKIN)
	assert_eq(almanac.crop_name_text(), "Pumpkin")
	var chip := _frame(almanac).find_child("PageChip", true, false) as Label
	if chip != null:
		assert_eq(chip.text, "3 of 12")
	await _click(dots.get_child(0) as Control)
	assert_eq(almanac.selected_kind(), GameRules.CropKind.TURNIP)
	assert_eq(almanac.crop_name_text(), "Turnip")

func test_phone_apps_keep_localized_titles_and_fixed_jp_subtitles() -> void:
	TranslationServer.set_locale("en")
	var bag := _spawn_panel("res://scenes/ui/bag_panel.tscn") as BagPanel
	var almanac := _spawn_panel("res://scenes/ui/almanac_panel.tscn") as AlmanacPanel
	assert_not_null(bag)
	assert_not_null(almanac)
	if bag == null or almanac == null:
		return
	bag.open_panel(_snapshot())
	almanac.open_panel(_snapshot())
	await _settle()
	var bag_frame := _frame(bag)
	var a_frame := _frame(almanac)
	var title := bag_frame.find_child("AppTitle", true, false) as Label
	var jp := bag_frame.find_child("JpSubtitle", true, false) as Label
	var a_title := a_frame.find_child("AppTitle", true, false) as Label
	var a_jp := a_frame.find_child("JpSubtitle", true, false) as Label
	assert_not_null(title)
	assert_not_null(jp)
	assert_not_null(a_title)
	assert_not_null(a_jp)
	if title == null or jp == null or a_title == null or a_jp == null:
		return
	assert_eq(title.text, "Bag")
	assert_eq(jp.text, "かばん")
	assert_true(jp.visible, "English keeps the decorative JP subtitle")
	assert_true(a_jp.visible, "every headed app keeps the kicker in English")
	var titles := title.get_parent() as Control
	assert_not_null(titles)

	# Live switch on the frames already open: no rebuild, no stale kicker.
	TranslationServer.set_locale("ja")
	await _settle()
	assert_eq(title.text, "かばん")
	assert_eq(a_title.text, "図鑑")
	assert_false(jp.visible, "ja hides the untranslated JP subtitle")
	assert_false(a_jp.visible)
	assert_eq(jp.text, "かばん", "the hidden subtitle keeps its fixed source text")
	assert_almost_eq(
		titles.get_combined_minimum_size().y,
		title.get_combined_minimum_size().y,
		0.5,
		"a hidden JP subtitle must not reserve a blank line",
	)

	TranslationServer.set_locale("zh_TW")
	await _settle()
	assert_eq(title.text, "背包")
	assert_eq(a_title.text, "圖鑑")
	assert_false(jp.visible, "zh_TW hides the untranslated JP subtitle")
	assert_false(a_jp.visible)

	TranslationServer.set_locale("en")
	await _settle()
	assert_eq(title.text, "Bag")
	assert_true(jp.visible, "returning to English restores the existing frame's kicker")
	assert_eq(jp.text, "かばん")
	assert_true(
		titles.get_combined_minimum_size().y > title.get_combined_minimum_size().y,
		"the restored kicker reoccupies its own line",
	)

	# A frame first built outside English never paints the kicker at all.
	TranslationServer.set_locale("ja")
	var rebuilt := _spawn_panel("res://scenes/ui/bag_panel.tscn") as BagPanel
	assert_not_null(rebuilt)
	if rebuilt == null:
		return
	rebuilt.open_panel(_snapshot())
	await _settle()
	var rebuilt_jp := _frame(rebuilt).find_child("JpSubtitle", true, false) as Label
	assert_not_null(rebuilt_jp)
	if rebuilt_jp != null:
		assert_eq(rebuilt_jp.text, "かばん")
		assert_false(rebuilt_jp.visible, "reopening in ja keeps the kicker hidden")

func test_localized_phone_layouts_stay_inside_the_screen() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var large := _snapshot({
			"money": 1000000,
			"pending_shipment": _large_pending_shipment(),
		})
		for scene in [
			"res://scenes/ui/bag_panel.tscn",
			"res://scenes/ui/almanac_panel.tscn",
			"res://scenes/ui/calendar_panel.tscn",
		]:
			var panel := _spawn_panel(scene)
			assert_not_null(panel)
			if panel == null:
				continue
			panel.call("open_panel", large)
			await _settle()
			if scene == "res://scenes/ui/bag_panel.tscn":
				# HPA-955: the warehouse upgrade card's ¥80,000 chip fits too.
				var bag := panel as BagPanel
				bag.present(_snapshot({
					"bag": {&"wood": 40},
					"warehouse": {&"stone": 30},
					"money": 1000000,
					"warehouse_level": 2,
				}))
				bag.select_tab(BagPanel.Tab.WAREHOUSE)
				await _settle()
				await _settle()
				assert_true(
					bag.upgrade_card_state()["chips"].has("¥80,000"),
					"%s: the warehouse upgrade card names ¥80,000" % locale,
				)
				var upgrade_card := bag.find_child("Upgrade", true, false) as Control
				assert_not_null(upgrade_card, "%s: the warehouse upgrade card exists" % locale)
				if upgrade_card != null:
					var screen := _frame(bag).get_node("Screen") as Control
					var card_rect := upgrade_card.get_global_rect().grow(0.5)
					assert_true(
						screen.get_global_rect().grow(0.5).encloses(upgrade_card.get_global_rect()),
						"%s: the upgrade card fits the phone" % locale,
					)
					for node in upgrade_card.find_children("*", "Label", true, false) as Array[Label]:
						if node.is_visible_in_tree() and node.text != "":
							_assert_text_fits_label(node, "%s upgrade card %s" % [locale, node.name])
							assert_true(
								card_rect.encloses(node.get_global_rect()),
								"%s: upgrade %s (%s) fits its card" % [locale, node.name, node.text],
							)
			if scene == "res://scenes/ui/almanac_panel.tscn":
				var almanac := panel as AlmanacPanel
				for _step in 5:
					await _press("move_right")
				await _settle()
				assert_eq(
					almanac.selected_kind(), GameRules.CropKind.MELON,
					"%s: large-wallet Almanac shows Melon" % locale,
				)
			var screen := _frame(panel).get_node("Screen") as Control
			assert_not_null(screen)
			if screen == null:
				continue
			var screen_rect := screen.get_global_rect()
			for node in screen.find_children("*", "Control", true, false):
				var control := node as Control
				if not control.is_visible_in_tree():
					continue
				if control.get_global_rect().has_area() == false:
					continue
				assert_true(
					screen_rect.encloses(control.get_global_rect()),
					"%s escapes the phone screen at %s" % [control.get_path(), locale],
				)

func test_footer_stays_hidden_until_a_panel_mounts_hints() -> void:
	var frame := PhoneFrame.new()
	add_child_autoqfree(frame)
	var footer := frame.find_child("Footer", true, false) as Control
	assert_not_null(footer)
	if footer == null:
		return
	assert_false(footer.visible, "empty footer bar stays hidden")
	var mount := frame.call("footer_mount") as HBoxContainer
	assert_not_null(mount)
	if mount == null:
		return
	mount.add_child(UiStyle.keycap("I", true))
	await _settle()
	assert_true(footer.visible, "footer appears once a hint mounts")
	mount.get_child(0).queue_free()
	await _settle()
	await _settle()
	assert_false(footer.visible, "footer hides again when emptied")

func test_content_mount_and_status_time_keep_working_for_other_panels() -> void:
	var frame := PhoneFrame.new()
	add_child_autoqfree(frame)
	assert_not_null(frame.content_mount())
	frame.set_status_time("18:40")
	assert_eq(frame.status_time_text(), "18:40")
	var app_bar := frame.find_child("AppBar", true, false) as Control
	assert_not_null(app_bar)
	if app_bar != null:
		assert_false(app_bar.visible, "app bar stays hidden without an app header")

func test_calendar_coming_up_wraps_three_crop_names_inside_the_frame() -> void:
	var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	if calendar == null:
		return
	var crop_names := {
		"en": ["Turnip", "Potato", "Strawberry"],
		"zh_TW": ["蕪菁", "馬鈴薯", "草莓"],
		"ja": ["カブ", "ジャガイモ", "イチゴ"],
	}
	var earliest := {"en": "earliest harvest", "zh_TW": "最早收成", "ja": "最短収穫"}
	for locale in ["en", "zh_TW", "ja"]:
		TranslationServer.set_locale(locale)
		calendar.open_panel(_three_kind_snapshot())
		await _settle()
		var frame_rect := _frame(calendar).get_global_rect()
		assert_true(
			frame_rect.size.x <= 560.0,
			"%s three-crop coming-up row keeps the phone at 560 wide" % locale,
		)
		assert_true(
			frame_rect.size.y <= 920.0,
			"%s three-crop coming-up row keeps the phone at 920 tall" % locale,
		)
		var coming := calendar.find_child("ComingUp", true, false) as Control
		assert_not_null(coming)
		if coming == null:
			continue
		var text_label: Label = null
		for node in coming.find_children("Text", "Label", true, false):
			var label := node as Label
			if label.text.contains(earliest[locale]):
				text_label = label
		assert_not_null(text_label, "%s renders the three-crop readiness row" % locale)
		if text_label == null:
			continue
		for crop_name in crop_names[locale]:
			assert_true(
				text_label.text.contains(crop_name),
				"%s row keeps %s in the wrapped text" % [locale, crop_name],
			)
		var screen_rect := (
			(_frame(calendar).get_node("Screen") as Control).get_global_rect()
		)
		assert_true(
			screen_rect.encloses(text_label.get_global_rect()),
			"%s three-crop text stays inside the phone screen" % locale,
		)
		if locale == "en":
			assert_true(
				text_label.get_line_count() >= 2,
				"en three-crop text wraps instead of widening the phone",
			)

## HPA-1339: every crop of the season ready on one day (four in spring,
## HPA-1272) reads as a count in the coming-up row, inside the phone.
func test_calendar_every_spring_crop_on_one_day_reads_as_a_count() -> void:
	var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	if calendar == null:
		return
	var session := GameSession.new()
	var state := session.state()
	state["day"] = 5
	state["weather_history"] = [&"sunny", &"sunny", &"sunny", &"sunny", &"sunny"]
	var farm: Array = state["farm"]
	var spring_crops := 0
	for kind in GameRules.CropKind.size():
		if not GameRules.grows_on(kind, 5):
			continue
		farm[spring_crops]["tilled"] = true
		farm[spring_crops]["crop"] = _crop(GameRules.crop_key(kind), GameRules.growth_nights(kind))
		spring_crops += 1
	assert_eq(spring_crops, 4)
	state["farm"] = farm
	assert_true(session.restore_state(state))
	var expected := {
		"en": "4 crops ready today",
		"zh_TW": "4 種作物今日可收成",
		"ja": "4 種が今日収穫できる",
	}
	for locale in ["en", "zh_TW", "ja"]:
		TranslationServer.set_locale(locale)
		calendar.open_panel(session.snapshot())
		await _settle()
		assert_eq(calendar.coming_up_row_texts()[0], expected[locale])
		assert_eq(calendar.day_state(5)["readiness_kinds"].size(), spring_crops)
		var frame_rect := _frame(calendar).get_global_rect()
		assert_eq(frame_rect.size, Vector2(560, 920), "%s keeps the phone size" % locale)

func test_calendar_coming_up_max_rows_stay_inside_the_frame() -> void:
	var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	if calendar == null:
		return
	var crop_names := {
		"en": ["Turnip", "Potato", "Strawberry"],
		"zh_TW": ["蕪菁", "馬鈴薯", "草莓"],
		"ja": ["カブ", "ジャガイモ", "イチゴ"],
	}
	var earliest := {"en": "earliest harvest", "zh_TW": "最早收成", "ja": "最短収穫"}
	var overflow := {"en": "+1 more", "zh_TW": "還有 1", "ja": "あと 1"}
	for locale in ["en", "zh_TW", "ja"]:
		TranslationServer.set_locale(locale)
		calendar.open_panel(_max_rows_snapshot())
		await _settle()
		var frame_rect := _frame(calendar).get_global_rect()
		assert_true(
			frame_rect.size.x <= 560.0,
			"%s max-row coming-up keeps the phone at 560 wide" % locale,
		)
		assert_true(
			frame_rect.size.y <= 920.0,
			"%s max-row coming-up keeps the phone at 920 tall" % locale,
		)
		var coming := calendar.find_child("ComingUp", true, false) as Control
		assert_not_null(coming)
		if coming == null:
			continue
		assert_eq(
			calendar.coming_up_row_texts().size(),
			5,
			"%s renders three crop days plus overflow and market" % locale,
		)
		var readiness_rows := 0
		var checked := 0
		var screen_rect := (
			(_frame(calendar).get_node("Screen") as Control).get_global_rect()
		)
		var scroll := coming.find_child("ComingScroll", true, false) as Control
		assert_not_null(scroll)
		if scroll == null:
			continue
		var viewport_rect := scroll.get_global_rect()
		for node in coming.find_children("*", "Control", true, false):
			var child := node as Control
			if not child.is_visible_in_tree():
				continue
			if child.get_global_rect().has_area() == false:
				continue
			checked += 1
			# The scroll viewport clips its rows: only the part inside it is drawn.
			var drawn := child.get_global_rect()
			if scroll.is_ancestor_of(child):
				drawn = drawn.intersection(viewport_rect)
			assert_true(
				not drawn.has_area() or screen_rect.encloses(drawn),
				(
					"%s escapes the phone screen in %s"
					% [child.get_path(), locale]
				),
			)
			var label := child as Label
			if (
				label != null
				and label.text.contains(earliest[locale])
				and label.text.contains(" · ")
			):
				readiness_rows += 1
				for crop_name in crop_names[locale]:
					assert_true(
						label.text.contains(crop_name),
						(
							"%s keeps %s in wrapped readiness row %d"
							% [locale, crop_name, readiness_rows]
						),
					)
		assert_gt(checked, 0, "%s coming-up walk inspects real controls" % locale)
		assert_eq(
			readiness_rows,
			3,
			"%s renders all three three-kind readiness rows" % locale,
		)
		var all_text := " ".join(calendar.coming_up_row_texts())
		assert_true(
			all_text.contains(overflow[locale]),
			"%s keeps the +1 overflow row" % locale,
		)

func test_calendar_coming_up_scrolls_with_keys_and_pointer() -> void:
	var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	if calendar == null:
		return
	calendar.open_panel(_max_rows_snapshot())
	await _settle()
	var scroll := calendar.find_child("ComingScroll", true, false) as ScrollContainer
	assert_not_null(scroll)
	var hint := calendar.find_child("ScrollHint", true, false) as Label
	assert_not_null(hint)
	if scroll == null or hint == null:
		return
	assert_true(scroll.visible, "the bounded rows viewport is real")
	assert_true(hint.visible, "the scroll hint shows only when content overflows")
	assert_false(hint.text.is_empty(), "the scroll hint carries text")
	assert_eq(scroll.scroll_vertical, 0, "a fresh snapshot starts at the top")
	_press("move_down")
	await _settle()
	assert_gt(
		scroll.scroll_vertical,
		0,
		"move_down scrolls the hidden readiness rows into view",
	)
	for _press_index in 12:
		_press("move_down")
	await _settle()
	var bottom := scroll.scroll_vertical
	assert_gt(bottom, 0)
	var rows := scroll.find_child("Rows", false, false) as Control
	assert_not_null(rows)
	if rows == null:
		return
	var row_height := (rows.get_child(0) as Control).size.y
	for row in rows.get_children():
		assert_eq(
			(row as Control).size.y,
			row_height,
			"wrapped and one-line rows share one height, so W/S stays on row edges",
		)
	assert_eq(
		bottom % int(row_height),
		0,
		"the bottom clamp lands on a row edge",
	)
	assert_eq(
		float(bottom) + scroll.size.y,
		rows.size.y,
		"the bottom clamp shows the last row whole",
	)
	_press("move_down")
	await _settle()
	assert_eq(
		scroll.scroll_vertical,
		bottom,
		"move_down clamps at the last hidden row",
	)
	_press("move_up")
	await _settle()
	assert_lt(scroll.scroll_vertical, bottom, "move_up scrolls back up")
	var vbar := scroll.get_v_scroll_bar()
	assert_not_null(vbar, "a pointer-draggable scrollbar exists")
	if vbar == null:
		return
	assert_true(vbar.visible, "the scrollbar renders for pointer users")
	assert_gt(
		vbar.max_value - vbar.page,
		0.0,
		"the scrollbar exposes the hidden readiness rows",
	)
	var vbar_before := vbar.value
	vbar.value = minf(vbar.max_value - vbar.page, vbar.value + 40.0)
	await _settle()
	assert_gt(
		vbar.value,
		vbar_before,
		"dragging the scrollbar scrolls for pointer users",
	)
	assert_eq(
		int(vbar.value),
		scroll.scroll_vertical,
		"the scrollbar drives the same scroll position as the keys",
	)
	calendar.open_panel(_calendar_snapshot())
	await _settle()
	assert_eq(scroll.scroll_vertical, 0, "a fresh snapshot resets the scroll")
	assert_false(
		hint.visible,
		"the scroll hint hides when every row fits without scrolling",
	)
	_press("move_down")
	await _settle()
	assert_eq(
		scroll.scroll_vertical,
		0,
		"move_down is a no-op while every row is already visible",
	)

## HPA-1271: the Calendar app is one month page: header with the season
## tag, a month strip, the weekday grid with today and the market, and the
## Coming Up list.
func test_calendar_shows_the_current_month_page() -> void:
	var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	if calendar == null:
		return
	calendar.open_panel(_calendar_snapshot())
	calendar.set_status_time("09:20")
	await _settle()
	var frame := _frame(calendar)
	var title := frame.find_child("AppTitle", true, false) as Label
	assert_not_null(title)
	if title != null:
		assert_eq(title.text, "Calendar")
	assert_eq(calendar.page(), 0)
	assert_eq(calendar.page_start(), 1)
	assert_eq(calendar.season_tag_text(), "Spring · Year 1")
	assert_eq(calendar.month_title_text(), "March · Spring")
	assert_eq(calendar.market_note_text(), "Market · 31 Mar")
	assert_eq(calendar.strip_selected_text(), "March")
	var weekdays := calendar.find_child("Weekdays", true, false) as Control
	assert_not_null(weekdays)
	if weekdays != null:
		var names: Array[String] = []
		for label in weekdays.get_children():
			names.append((label as Label).text)
		assert_eq(names, ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"])
	var today := calendar.day_state(3)
	assert_true(today["today"])
	assert_false(today["past"])
	assert_true(calendar.day_state(1)["past"])
	for day in [1, 2, 3]:
		assert_true(calendar.day_state(day)["weather_known"], "day %d weather is history" % day)
	assert_false(calendar.day_state(4)["weather_known"], "no invented future weather")
	assert_true(calendar.day_state(31)["market"])
	assert_false(calendar.day_state(30)["market"])
	assert_eq(calendar.day_state(32), {}, "March has 31 days")
	assert_eq(calendar.day_state(6)["readiness_kinds"], [GameRules.CropKind.TURNIP, GameRules.CropKind.POTATO])
	assert_eq(calendar.day_state(9)["readiness_kinds"], [GameRules.CropKind.STRAWBERRY])

func test_calendar_pages_through_twelve_months_with_q_and_e() -> void:
	var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	if calendar == null:
		return
	calendar.open_panel(_market_day_snapshot())
	await _settle()
	assert_eq(calendar.month_title_text(), "March · Spring")
	assert_true(calendar.day_state(31)["today"])
	assert_true(calendar.day_state(31)["market"])

	await _press(&"panel_tab_right")
	assert_eq(calendar.page(), 1)
	assert_eq(calendar.page_start(), 32)
	assert_eq(calendar.month_title_text(), "April · Spring")
	assert_eq(calendar.market_note_text(), "Market · 30 Apr")
	assert_eq(calendar.strip_selected_text(), "April")
	assert_false(calendar.day_state(1)["today"])
	assert_false(calendar.day_state(1)["weather_known"], "April has no weather yet")
	assert_true(calendar.day_state(30)["market"])
	assert_eq(calendar.day_state(31), {}, "April has 30 days")
	assert_eq(calendar.day_state(6)["readiness_kinds"], [GameRules.CropKind.STRAWBERRY])

	await _press(&"panel_tab_left")
	await _press(&"panel_tab_left")
	assert_eq(calendar.page(), 11, "paging wraps within twelve months")
	assert_eq(calendar.month_title_text(), "February · Winter")
	assert_eq(calendar.season_tag_text(), "Winter · Year 1")
	assert_eq(calendar.market_note_text(), "Market · 28 Feb")
	assert_true(calendar.day_state(28)["market"])

	calendar.open_panel(_market_day_snapshot())
	await _settle()
	assert_eq(calendar.page(), 0, "opening again shows this month")

func test_calendar_month_page_reads_naturally_in_each_locale() -> void:
	var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	if calendar == null:
		return
	var expected := {
		"zh_TW": ["3月 · 春季", "市集 · 3月31日", "第 1 年 · 春季", "3月"],
		"ja": ["3月 · 春", "収穫市 · 3月31日", "1年目 · 春", "3月"],
	}
	for locale in expected:
		TranslationServer.set_locale(locale)
		calendar.open_panel(_calendar_snapshot())
		await _settle()
		assert_eq(
			[
				calendar.month_title_text(),
				calendar.market_note_text(),
				calendar.season_tag_text(),
				calendar.strip_selected_text(),
			],
			expected[locale],
			locale,
		)

func test_calendar_today_cell_uses_the_gradient_and_past_days_dim() -> void:
	var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	if calendar == null:
		return
	calendar.open_panel(_calendar_snapshot())
	await _settle()
	var grid := calendar.find_child("Days", true, false) as GridContainer
	assert_not_null(grid)
	if grid == null:
		return
	var today := grid.get_child(2) as PanelContainer
	var today_fill := today.find_child("TodayFill", true, false) as TextureRect
	assert_not_null(today_fill, "today paints the accent gradient, not a flat fill")
	if today_fill != null:
		assert_true(today_fill.visible)
		var fill_texture := today_fill.texture as ImageTexture
		assert_not_null(fill_texture, "gradient texture")
		if fill_texture != null:
			var mid := fill_texture.get_image().get_pixel(
				int(fill_texture.get_width() * 0.1),
				int(fill_texture.get_height() * 0.5),
			)
			var end := fill_texture.get_image().get_pixel(
				int(fill_texture.get_width() * 0.9),
				int(fill_texture.get_height() * 0.5),
			)
			assert_true(mid.r != end.r or mid.g != end.g or mid.b != end.b,
				"today fill is a real gradient")
	var other_fill := (grid.get_child(5) as PanelContainer).find_child(
		"TodayFill", true, false
	) as TextureRect
	assert_not_null(other_fill)
	if other_fill != null:
		assert_false(other_fill.visible, "only today paints the gradient")
	var past := grid.get_child(0) as PanelContainer
	assert_true(past.modulate.a < 0.99, "past days dim like the reference")
	# 1 March is a Monday, so March's day N sits in grid slot N - 1.
	var market := grid.get_child(30) as PanelContainer
	var market_box := market.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(market_box)
	if market_box != null:
		assert_eq(market_box.bg_color, UiStyle.SUN, "market day uses the sun fill")

func test_calendar_coming_up_lists_real_readiness_and_events() -> void:
	var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	if calendar == null:
		return
	calendar.open_panel(_calendar_snapshot())
	await _settle()
	var rows := calendar.coming_up_row_texts()
	assert_eq(rows, [
		"Turnip · Potato earliest harvest",
		"Strawberry earliest harvest",
		"Town harvest market",
	])
	assert_eq(calendar.coming_up_day_texts(), ["6 Mar", "9 Mar", "31 Mar"])

	# On the market day a crop due in April is listed after the market.
	calendar.open_panel(_market_day_snapshot())
	await _settle()
	assert_eq(calendar.coming_up_row_texts(), [
		"Turnip ready today",
		"Town harvest market",
		"Strawberry earliest harvest",
	])
	assert_eq(calendar.coming_up_day_texts(), ["31 Mar", "31 Mar", "6 Apr"])

func test_calendar_coming_up_row_icons_and_day_badges_render() -> void:
	var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	if calendar == null:
		return
	calendar.open_panel(_calendar_snapshot())
	await _settle()
	var card := calendar.find_child("ComingUp", true, false) as Control
	assert_not_null(card)
	if card == null:
		return
	var rows := card.find_child("Rows", true, false) as Control
	assert_not_null(rows)
	if rows == null:
		return
	var first := rows.get_child(0) as Control
	var icons := first.find_children("*", "TextureRect", true, false)
	var shown := 0
	for icon in icons:
		if (icon as TextureRect).visible and (icon as TextureRect).texture != null:
			shown += 1
	assert_eq(shown, 2, "a shared readiness day shows both crop icons")
	var day := first.find_child("Day", true, false) as Label
	assert_not_null(day)
	if day != null:
		assert_true(day.get_theme_font_size("font_size") >= 14)
		assert_true(day.custom_minimum_size.x >= 56.0, "day badge keeps its column")

func test_calendar_coming_up_caps_crop_days_with_an_overflow_row() -> void:
	var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	if calendar == null:
		return
	calendar.open_panel(_busy_calendar_snapshot())
	await _settle()
	var texts := calendar.coming_up_row_texts()
	assert_eq(texts.size(), 5, "3 crop days + overflow + market")
	if texts.size() != 5:
		return
	assert_eq(texts[3], "+4 more earliest days")
	assert_eq(texts[4], "Town harvest market")
	_assert_descendants_inside_screen(calendar, "busy day-1 calendar")

func test_calendar_coming_up_marks_today_readiness_as_factual() -> void:
	var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	if calendar == null:
		return
	calendar.open_panel(_busy_calendar_snapshot())
	await _settle()
	var texts := calendar.coming_up_row_texts()
	assert_eq(texts[0], "Turnip ready today", "a mature crop is stated, not forecast")

func test_calendar_footer_mounts_the_close_hint() -> void:
	var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	if calendar == null:
		return
	calendar.open_panel(_calendar_snapshot())
	await _settle()
	var frame := _frame(calendar)
	var footer := frame.find_child("Footer", true, false) as Control
	assert_not_null(footer)
	if footer == null:
		return
	assert_true(footer.visible)
	var home := frame.find_child("HomeIndicator", true, false) as Control
	assert_not_null(home)
	if home != null:
		assert_almost_eq(
			footer.get_global_rect().end.y,
			home.get_global_rect().position.y,
			2.0,
			"footer sits directly above the home indicator",
		)
	var labels := footer.find_children("*", "Label", true, false)
	var texts: Array[String] = []
	for label in labels:
		texts.append((label as Label).text)
	assert_true(texts.has("close"), "calendar closes with C")
	assert_true(texts.has("month"), "Q and E turn the month")
	var keycaps := footer.find_children("*", "PanelContainer", true, false)
	var keys: Array[String] = []
	for keycap in keycaps:
		var caption := (keycap as Control).find_child("Key", true, false) as Label
		if caption != null:
			keys.append(caption.text)
	assert_true(keys.has("C"), "the C keycap rides along")
	assert_true(keys.has("Q") and keys.has("E"), "the Q and E keycaps ride along")

func test_calendar_months_and_busy_farm_stay_inside_the_screen_in_all_locales() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		for snapshot in [_market_day_snapshot(), _busy_calendar_snapshot(), _may_snapshot()]:
			var calendar := _spawn_panel("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
			assert_not_null(calendar)
			if calendar == null:
				continue
			calendar.open_panel(snapshot)
			await _settle()
			_assert_descendants_inside_screen(
				calendar, "calendar %s day %d" % [locale, int(snapshot["day"])],
			)
			calendar.queue_free()
			await _settle()

func test_settings_integrated_header_and_grouped_rows() -> void:
	var settings := _spawn_panel("res://scenes/ui/settings_panel.tscn") as SettingsPanel
	if settings == null:
		return
	settings.open_panel(UiSettings.new(SETTINGS_TEST_PATH))
	await _settle()
	var frame := _frame(settings)
	var title := frame.find_child("AppTitle", true, false) as Label
	assert_not_null(title, "settings uses the shared app header")
	if title != null:
		assert_eq(title.text, "Settings")
		assert_true(title.get_theme_font_size("font_size") >= 34)
	var jp := frame.find_child("JpSubtitle", true, false) as Label
	assert_not_null(jp, "Japanese app subtitle")
	if jp != null:
		assert_eq(jp.text, "設定")
	var gradient := frame.find_child("Gradient", true, false) as TextureRect
	assert_not_null(gradient)
	if gradient != null:
		assert_true(gradient.visible)
	var sound_group := settings.find_child("SoundGroup", true, false) as Control
	var display_group := settings.find_child("DisplayGroup", true, false) as Control
	assert_not_null(sound_group, "the sound section card")
	assert_not_null(display_group, "the display section card")
	if sound_group == null or display_group == null:
		return
	var rows := sound_group.find_children("*Row", "PanelContainer", true, false)
	var row_names: Array[String] = []
	for row in rows:
		row_names.append((row as Control).name)
	assert_true(row_names.has("MusicRow"), "sound group keeps the music row")
	assert_true(row_names.has("SoundRow"), "sound group keeps the sound row")
	rows = display_group.find_children("*Row", "PanelContainer", true, false)
	row_names = []
	for row in rows:
		row_names.append((row as Control).name)
	for expected in ["WindowRow", "TipsRow", "LanguageRow"]:
		assert_true(row_names.has(expected), "display group keeps %s" % expected)

func test_settings_section_headings_clear_the_header_band() -> void:
	var settings := _spawn_panel("res://scenes/ui/settings_panel.tscn") as SettingsPanel
	if settings == null:
		return
	settings.open_panel(UiSettings.new(SETTINGS_TEST_PATH))
	await _settle()
	var frame := _frame(settings)
	var band := frame.find_child("HeaderBand", true, false) as Control
	assert_not_null(band)
	if band == null:
		return
	var band_bottom := band.get_global_rect().end.y
	for section_name in ["SoundSection", "DisplaySection"]:
		var section := settings.find_child(section_name, true, false) as Control
		assert_not_null(section, "%s heading" % section_name)
		if section == null:
			continue
		assert_true(
			section.get_global_rect().position.y >= band_bottom,
			"%s heading must start below the gradient header band, not paint over it"
			% section_name,
		)

func test_settings_sliders_render_numeric_levels_and_fill() -> void:
	var settings := _spawn_panel("res://scenes/ui/settings_panel.tscn") as SettingsPanel
	if settings == null:
		return
	var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
	ui_settings.music = 4
	ui_settings.sound = 7
	settings.open_panel(ui_settings)
	await _settle()
	for entry in [
		{"name": "Music", "level": 4},
		{"name": "Sound", "level": 7},
	]:
		var slider := settings.find_child(
			"%sSlider" % entry["name"], true, false
		) as Control
		assert_not_null(slider, "%s slider" % entry["name"])
		if slider == null:
			continue
		assert_true(
			slider.custom_minimum_size.x >= 170.0,
			"%s slider matches the reference track width" % entry["name"],
		)
		var track := slider.find_child("Track", true, false) as Control
		assert_not_null(track, "%s slider track" % entry["name"])
		var fill := slider.find_child("Fill", true, false) as Control
		assert_not_null(fill, "%s slider gradient fill" % entry["name"])
		if fill != null:
			assert_almost_eq(
				fill.anchor_right,
				float(entry["level"]) / 10.0,
				0.01,
				"%s fill tracks the stored level" % entry["name"],
			)
		var knob := slider.find_child("Knob", true, false) as Control
		assert_not_null(knob, "%s slider knob" % entry["name"])
		if knob != null:
			assert_almost_eq(
				knob.anchor_left,
				float(entry["level"]) / 10.0,
				0.01,
				"%s knob sits on the level" % entry["name"],
			)
		var level := settings.find_child(
			"%sLevel" % entry["name"], true, false
		) as Label
		assert_not_null(level, "%s numeric level" % entry["name"])
		if level != null:
			assert_eq(level.text, "%d" % entry["level"])
			assert_true(
				level.get_theme_font_size("font_size") >= 16,
				"%s level is readable" % entry["name"],
			)
	await _press("move_right")
	var music_level := settings.find_child("MusicLevel", true, false) as Label
	assert_eq(music_level.text, "5", "A/D adjusts the numeric level")
	var music_slider := settings.find_child("MusicSlider", true, false) as Control
	assert_not_null(music_slider)
	if music_slider != null:
		var fill := music_slider.find_child("Fill", true, false) as Control
		assert_not_null(fill)
		if fill != null:
			assert_almost_eq(fill.anchor_right, 0.5, 0.01)

func test_settings_window_tips_language_controls() -> void:
	var settings := _spawn_panel("res://scenes/ui/settings_panel.tscn") as SettingsPanel
	if settings == null:
		return
	var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
	ui_settings.tutorial_cards = true
	settings.open_panel(ui_settings)
	await _settle()
	var window_seg := settings.find_child("WindowSeg", true, false) as Control
	assert_not_null(window_seg, "window segmented control")
	if window_seg != null:
		var chips := window_seg.find_children("Option_*", "PanelContainer", true, false)
		assert_eq(chips.size(), 2, "1080p / Full options")
		_assert_segment_chip_structure(chips)
		var captions: Array[String] = []
		for chip in chips:
			var caption := (chip as Control).find_child("Label", true, false) as Label
			captions.append(caption.text)
		assert_eq(captions, ["1080p", "FULL"])
	var tips := settings.find_child("TipsSwitch", true, false) as Control
	assert_not_null(tips, "tips on/off switch")
	if tips != null:
		var knob := tips.find_child("Knob", true, false) as Control
		var on := tips.find_child("On", true, false) as Control
		assert_not_null(knob)
		assert_not_null(on)
		if knob != null and on != null:
			assert_true(on.visible, "tips on shows the gradient track")
			assert_true(knob.position.x > 20.0, "tips on parks the knob right")
	var language := settings.find_child("LanguageSeg", true, false) as Control
	assert_not_null(language, "the required language row keeps its options")
	if language != null:
		var chips := language.find_children("Option_*", "PanelContainer", true, false)
		assert_eq(chips.size(), 3)
		_assert_segment_chip_structure(chips)
		var captions: Array[String] = []
		for chip in chips:
			var caption := (chip as Control).find_child("Label", true, false) as Label
			captions.append(caption.text)
		assert_eq(captions, ["English", "繁體中文", "日本語"])

func _assert_segment_chip_structure(chips: Array) -> void:
	for chip_variant in chips:
		var chip := chip_variant as Control
		assert_eq(
			chip.get_child(0).name,
			"On",
			"%s keeps the On gradient as its first background child" % chip.name,
		)
		var box := chip.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(box, "%s keeps its chip stylebox" % chip.name)
		if box != null:
			assert_eq(box.content_margin_left, 0.0, "%s no longer insets its On fill" % chip.name)
			assert_eq(box.content_margin_top, 0.0)
			assert_eq(box.content_margin_right, 0.0)
			assert_eq(box.content_margin_bottom, 0.0)
		var pad := chip.find_child("Padding", true, false) as MarginContainer
		assert_not_null(pad, "%s pads its label in a MarginContainer" % chip.name)
		if pad != null:
			assert_eq(pad.get_theme_constant("margin_left"), 11)
			assert_eq(pad.get_theme_constant("margin_right"), 11)
			assert_eq(pad.get_theme_constant("margin_top"), 5)
			assert_eq(pad.get_theme_constant("margin_bottom"), 5)

func _assert_rect_almost_eq(actual: Rect2, expected: Rect2, context: String) -> void:
	assert_almost_eq(actual.position.x, expected.position.x, 0.5, "%s: x origin" % context)
	assert_almost_eq(actual.position.y, expected.position.y, 0.5, "%s: y origin" % context)
	assert_almost_eq(actual.size.x, expected.size.x, 0.5, "%s: width" % context)
	assert_almost_eq(actual.size.y, expected.size.y, 0.5, "%s: height" % context)

func test_settings_tips_switch_flips_with_the_setting() -> void:
	var settings := _spawn_panel("res://scenes/ui/settings_panel.tscn") as SettingsPanel
	if settings == null:
		return
	var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
	ui_settings.tutorial_cards = true
	settings.open_panel(ui_settings)
	await _settle()
	assert_eq(settings.selected_setting_name(), &"music")
	await _press("move_down")
	await _press("move_down")
	await _press("move_down")
	assert_eq(settings.selected_setting_name(), &"tutorial_cards")
	await _press("move_left")
	assert_false(ui_settings.tutorial_cards)
	var tips := settings.find_child("TipsSwitch", true, false) as Control
	assert_not_null(tips)
	var knob := tips.find_child("Knob", true, false) as Control
	var on := tips.find_child("On", true, false) as Control
	assert_not_null(knob)
	assert_not_null(on)
	if knob != null:
		assert_true(knob.position.x < 10.0, "tips off parks the knob left")
	if on != null:
		assert_false(on.visible, "tips off hides the gradient track")

func test_settings_selection_ring_and_footer_hints() -> void:
	var settings := _spawn_panel("res://scenes/ui/settings_panel.tscn") as SettingsPanel
	if settings == null:
		return
	settings.open_panel(UiSettings.new(SETTINGS_TEST_PATH))
	await _settle()
	var music_row := settings.find_child("MusicRow", true, false) as PanelContainer
	assert_not_null(music_row)
	if music_row != null:
		var box := music_row.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(box)
		if box != null:
			assert_eq(box.border_color, UiStyle.ACCENT, "selected row wears the ring")
			assert_true(box.get_border_width_min() >= 2)
	await _press("move_down")
	var sound_row := settings.find_child("SoundRow", true, false) as PanelContainer
	assert_not_null(sound_row)
	if sound_row != null:
		var box := sound_row.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(box)
		if box != null:
			assert_eq(box.border_color, UiStyle.ACCENT)
	var frame := _frame(settings)
	var footer := frame.find_child("Footer", true, false) as Control
	assert_not_null(footer)
	if footer == null:
		return
	assert_true(footer.visible)
	var labels := footer.find_children("*", "Label", true, false)
	var texts: Array[String] = []
	for label in labels:
		texts.append((label as Label).text)
	for hint in ["row", "change", "done"]:
		assert_true(texts.has(hint), "footer keeps the %s hint" % hint)

func test_settings_stays_inside_the_screen_in_all_locales() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var settings := _spawn_panel("res://scenes/ui/settings_panel.tscn") as SettingsPanel
		assert_not_null(settings)
		if settings == null:
			continue
		var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
		ui_settings.language = locale
		ui_settings.fullscreen = false
		settings.open_panel(ui_settings)
		await _settle()
		var context := "settings %s" % locale
		_assert_descendants_inside_screen(settings, context)
		assert_null(
			settings.find_child("SavePath", true, false),
			"%s: Settings never renders the developer save path" % locale,
		)
		assert_not_null(
			settings.find_child("Status", true, false),
			"%s: the settings-write status row remains" % locale,
		)
		for entry in [
			["WindowSeg", 0],
			["LanguageSeg", UiSettings.LANGUAGES.find(locale)],
		]:
			var seg_name: String = entry[0]
			var selected: int = entry[1]
			var seg := settings.find_child(seg_name, true, false) as Control
			assert_not_null(seg, "%s: %s" % [context, seg_name])
			if seg == null:
				continue
			var chips := seg.find_children("Option_*", "PanelContainer", true, false)
			var hits := seg.find_children("OptionHit_*", "Button", true, false)
			assert_eq(chips.size(), hits.size(), "%s: every option owns a hit cell" % context)
			for index in chips.size():
				var chip := chips[index] as Control
				var hit := hits[index] as Control
				var label := chip.find_child("Label", true, false) as Label
				var on := chip.find_child("On", true, false) as TextureRect
				assert_not_null(label, "%s: %s option %d label" % [context, seg_name, index])
				assert_not_null(on, "%s: %s option %d gradient" % [context, seg_name, index])
				if label == null or on == null:
					continue
				var chip_rect := chip.get_global_rect()
				var hit_rect := hit.get_global_rect()
				var label_rect := label.get_global_rect()
				_assert_rect_almost_eq(
					chip_rect, hit_rect,
					"%s: %s option %d chip fills its hit cell"
						% [context, seg_name, index],
				)
				assert_almost_eq(
					label_rect.get_center().x, hit_rect.get_center().x, 1.0,
					"%s: the label centers horizontally in the hit cell" % context,
				)
				assert_almost_eq(
					label_rect.get_center().y, hit_rect.get_center().y, 1.0,
					"%s: the label centers vertically in the hit cell" % context,
				)
				assert_true(
					label_rect.size.x + 0.5 >= label.get_minimum_size().x,
					"%s: %s option %d text is not clipped horizontally"
						% [context, seg_name, index],
				)
				assert_true(
					label_rect.size.y + 0.5 >= label.get_minimum_size().y,
					"%s: %s option %d text is not clipped vertically"
						% [context, seg_name, index],
				)
				assert_almost_eq(
					chip_rect.size.x, label.get_minimum_size().x + 22.0, 1.0,
					"%s: %s option %d keeps its natural width, not an equal-width rule"
						% [context, seg_name, index],
				)
				assert_eq(
					on.visible, index == selected,
					"%s: %s option %d paints the gradient only when selected"
						% [context, seg_name, index],
				)
				if on.visible:
					_assert_rect_almost_eq(
						on.get_global_rect(), hit_rect,
						"%s: the selected background spans the whole hit cell" % context,
					)
			for first in hits.size():
				for second in range(first + 1, hits.size()):
					assert_false(
						(hits[first] as Control).get_global_rect().intersects(
							(hits[second] as Control).get_global_rect()
						),
						"%s: %s hit cells never overlap" % [context, seg_name],
					)
		settings.queue_free()
		await _settle()

func test_settings_write_failure_still_shows_the_status_error() -> void:
	var directory := UNWRITABLE_SETTINGS_DIR
	var absolute := ProjectSettings.globalize_path(directory)
	DirAccess.make_dir_absolute(absolute)
	var settings := _settings_panel()
	assert_not_null(settings)
	if settings == null:
		return
	var ui_settings := UiSettings.new(directory)
	settings.open_panel(ui_settings)
	await _settle()
	await _press("move_right")
	assert_ne(ui_settings.music, UiSettings.DEFAULT_MUSIC, "the value still changes in memory")
	var status := settings.find_child("Status", true, false) as Label
	assert_not_null(status)
	if status != null:
		assert_eq(status.text, tr("Could not save settings."))
		assert_true(status.is_visible_in_tree(), "the write failure stays visible")
		assert_true(
			(_frame(settings).get_node("Screen") as Control).get_global_rect().encloses(status.get_global_rect()),
			"the write failure stays inside the phone screen",
		)

func _settings_panel() -> SettingsPanel:
	var panel := _spawn_panel("res://scenes/ui/settings_panel.tscn") as SettingsPanel
	return panel

func _settings_panel_at(window_size: Vector2i) -> SettingsPanel:
	var panel := _spawn_panel_at(
		"res://scenes/ui/settings_panel.tscn", window_size
	) as SettingsPanel
	return panel

func test_settings_spawn_window_size_is_truthful() -> void:
	for window_size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
		var settings := _settings_panel_at(window_size)
		assert_not_null(settings)
		if settings == null:
			continue
		await _settle()
		assert_eq(
			get_window().size, window_size,
			"%s: the spawned panel keeps the requested native window"
				% window_size,
		)
		var expected := 0.5 if window_size == UiSettings.MIN_WINDOW_SIZE else 1.0
		assert_almost_eq(
			get_window().get_final_transform().x.x, expected, 0.01,
			"%s: the canvas transform scales to the native window"
				% window_size,
		)
		settings.queue_free()
		await _settle()
	get_window().size = UiSettings.WINDOW_SIZE

func _slider_rect(settings: Control, slider_name: String) -> Rect2:
	var slider := settings.find_child(
		"%sSlider" % slider_name, true, false
	) as Control
	assert_not_null(slider, "%s slider exists" % slider_name)
	if slider == null:
		return Rect2()
	return slider.get_global_rect()

func _seg_chip_rect(settings: Control, seg_name: String, index: int) -> Rect2:
	var seg := settings.find_child(seg_name, true, false) as Control
	assert_not_null(seg, "%s exists" % seg_name)
	if seg == null:
		return Rect2()
	var chip := seg.find_child("Option_%d" % index, true, false) as Control
	assert_not_null(chip, "%s option %d exists" % [seg_name, index])
	if chip == null:
		return Rect2()
	return chip.get_global_rect()

func _seg_chip_hit(settings: Control, seg_name: String, index: int) -> Control:
	var seg := settings.find_child(seg_name, true, false) as Control
	assert_not_null(seg, "%s exists" % seg_name)
	if seg == null:
		return null
	var hit := seg.find_child("OptionHit_%d" % index, true, false) as Control
	assert_not_null(hit, "%s option %d hit cell exists" % [seg_name, index])
	return hit

func test_settings_music_slider_click_sets_numeric_level() -> void:
	var settings := _settings_panel()
	if settings == null:
		return
	var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
	ui_settings.music = 4
	settings.open_panel(ui_settings)
	await _settle()
	var rect := _slider_rect(settings, "Music")
	assert_true(rect.has_area())
	if not rect.has_area():
		return
	watch_signals(settings)
	await _click_at(
		rect.position + Vector2(rect.size.x * 0.7, rect.size.y * 0.5)
	)
	assert_eq(
		ui_settings.music, 7,
		"clicking 70% along the track sets level 7",
	)
	assert_eq(
		settings.selected_setting_name(), &"music",
		"clicking the track selects the music row",
	)
	assert_signal_emitted_with_parameters(settings, "settings_changed", [OK])
	var level := settings.find_child("MusicLevel", true, false) as Label
	assert_not_null(level)
	if level != null:
		assert_eq(level.text, "7")
	var slider := settings.find_child("MusicSlider", true, false) as Control
	var fill := slider.find_child("Fill", true, false) as Control
	if fill != null:
		assert_almost_eq(fill.anchor_right, 0.7, 0.01)
	var knob := slider.find_child("Knob", true, false) as Control
	if knob != null:
		assert_almost_eq(knob.anchor_left, 0.7, 0.01)
	var reloaded := UiSettings.load(SETTINGS_TEST_PATH)
	assert_eq(reloaded.music, 7, "the click persists through the settings file")

func test_settings_sound_slider_click_maps_discrete_levels() -> void:
	var settings := _settings_panel()
	if settings == null:
		return
	var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
	ui_settings.sound = 5
	settings.open_panel(ui_settings)
	await _settle()
	var rect := _slider_rect(settings, "Sound")
	if not rect.has_area():
		return
	var mid_y := rect.position.y + rect.size.y * 0.5
	await _click_at(Vector2(rect.position.x + 2.0, mid_y))
	assert_eq(ui_settings.sound, 0, "the track's left edge maps to 0")
	await _click_at(Vector2(rect.end.x - 2.0, mid_y))
	assert_eq(ui_settings.sound, 10, "the track's right edge maps to 10")
	await _click_at(rect.get_center())
	assert_eq(ui_settings.sound, 5, "the track centre maps to 5")
	assert_eq(settings.selected_setting_name(), &"sound")

func test_settings_slider_release_outside_cancels() -> void:
	var settings := _settings_panel()
	if settings == null:
		return
	var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
	ui_settings.music = 4
	settings.open_panel(ui_settings)
	await _settle()
	var rect := _slider_rect(settings, "Music")
	if not rect.has_area():
		return
	watch_signals(settings)
	var slider := settings.find_child("MusicSlider", true, false) as Control
	await _press_and_release_outside(slider)
	assert_eq(ui_settings.music, 4, "release outside cancels the slider")
	assert_signal_not_emitted(settings, "settings_changed")
	await _release_outside_then_inside(slider)
	assert_eq(
		ui_settings.music, 4,
		"a release inside without a press inside cannot set a level",
	)
	assert_signal_not_emitted(settings, "settings_changed")

func test_settings_window_chip_click_switches_mode() -> void:
	var settings := _settings_panel()
	if settings == null:
		return
	var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
	ui_settings.fullscreen = false
	settings.open_panel(ui_settings)
	await _settle()
	var full_rect := _seg_chip_rect(settings, "WindowSeg", 1)
	var windowed_rect := _seg_chip_rect(settings, "WindowSeg", 0)
	if not full_rect.has_area() or not windowed_rect.has_area():
		return
	watch_signals(settings)
	await _click_at(full_rect.get_center())
	assert_true(
		ui_settings.fullscreen, "clicking FULL applies the fullscreen option"
	)
	assert_eq(settings.selected_setting_name(), &"fullscreen")
	assert_signal_emitted_with_parameters(settings, "settings_changed", [OK])
	var reloaded := UiSettings.load(SETTINGS_TEST_PATH)
	assert_true(reloaded.fullscreen, "the click persists fullscreen")
	var window_seg := settings.find_child("WindowSeg", true, false) as Control
	var ons := window_seg.find_children("On", "TextureRect", true, false)
	assert_eq(ons.size(), 2)
	if ons.size() == 2:
		assert_false(ons[0].visible, "1080p chip reads unselected")
		assert_true(ons[1].visible, "FULL chip reads selected")
	var full_hit := _seg_chip_hit(settings, "WindowSeg", 1)
	var windowed_hit := _seg_chip_hit(settings, "WindowSeg", 0)
	# Keyboard parity: A/D adjusts the same segmented preference the click
	# selected, and the selected gradient follows on the next layout.
	await _press("move_left")
	assert_false(
		ui_settings.fullscreen,
		"A/D adjusts the fullscreen row the click selected",
	)
	assert_eq(settings.selected_setting_name(), &"fullscreen")
	await _settle()
	if ons.size() == 2:
		assert_true(ons[0].visible, "1080p gradient follows the keyboard change")
		assert_false(ons[1].visible, "FULL gradient clears with the keyboard change")
		if windowed_hit != null:
			_assert_rect_almost_eq(
				(ons[0] as Control).get_global_rect(),
				windowed_hit.get_global_rect(),
				"keyboard-selected 1080p gradient",
			)
	await _press("move_right")
	assert_true(ui_settings.fullscreen, "A/D steps the same row back to FULL")
	await _settle()
	if ons.size() == 2:
		assert_true(ons[1].visible)
		assert_false(ons[0].visible)
		if full_hit != null:
			_assert_rect_almost_eq(
				(ons[1] as Control).get_global_rect(),
				full_hit.get_global_rect(),
				"keyboard-selected FULL gradient",
			)
	await _click_at(windowed_rect.get_center())
	assert_false(ui_settings.fullscreen)
	reloaded = UiSettings.load(SETTINGS_TEST_PATH)
	assert_false(reloaded.fullscreen)

func test_settings_language_chip_click_applies_live_locale() -> void:
	var settings := _settings_panel()
	if settings == null:
		return
	var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
	ui_settings.language = "en"
	settings.open_panel(ui_settings)
	await _settle()
	var ja_rect := _seg_chip_rect(settings, "LanguageSeg", 2)
	if not ja_rect.has_area():
		return
	watch_signals(settings)
	await _click_at(ja_rect.get_center())
	assert_eq(ui_settings.language, "ja")
	assert_eq(
		TranslationServer.get_locale(), "ja",
		"clicking 日本語 applies the locale live like A/D does",
	)
	assert_eq(settings.selected_setting_name(), &"language")
	assert_signal_emitted_with_parameters(settings, "settings_changed", [OK])
	var reloaded := UiSettings.load(SETTINGS_TEST_PATH)
	assert_eq(reloaded.language, "ja")
	var zh_rect := _seg_chip_rect(settings, "LanguageSeg", 1)
	await _click_at(zh_rect.get_center())
	assert_eq(ui_settings.language, "zh_TW")
	assert_eq(TranslationServer.get_locale(), "zh_TW")
	var en_rect := _seg_chip_rect(settings, "LanguageSeg", 0)
	await _click_at(en_rect.get_center())
	assert_eq(ui_settings.language, "en")
	assert_eq(TranslationServer.get_locale(), "en")

func test_settings_tips_switch_click_toggles() -> void:
	var settings := _settings_panel()
	if settings == null:
		return
	var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
	ui_settings.tutorial_cards = true
	settings.open_panel(ui_settings)
	await _settle()
	var tips := settings.find_child("TipsSwitch", true, false) as Control
	assert_not_null(tips)
	if tips == null:
		return
	watch_signals(settings)
	await _click(tips)
	assert_false(ui_settings.tutorial_cards)
	assert_eq(settings.selected_setting_name(), &"tutorial_cards")
	assert_signal_emitted_with_parameters(settings, "settings_changed", [OK])
	var reloaded := UiSettings.load(SETTINGS_TEST_PATH)
	assert_false(reloaded.tutorial_cards, "the tap persists the switch")
	var knob := tips.find_child("Knob", true, false) as Control
	var on := tips.find_child("On", true, false) as Control
	if knob != null:
		assert_true(knob.position.x < 10.0, "switch off parks the knob left")
	if on != null:
		assert_false(on.visible, "switch off hides the gradient track")
	await _click(tips)
	assert_true(ui_settings.tutorial_cards)
	if knob != null:
		assert_true(knob.position.x > 20.0, "switch on parks the knob right")

func test_settings_tips_switch_release_outside_cancels() -> void:
	var settings := _settings_panel()
	if settings == null:
		return
	var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
	ui_settings.tutorial_cards = true
	settings.open_panel(ui_settings)
	await _settle()
	var tips := settings.find_child("TipsSwitch", true, false) as Control
	if tips == null:
		return
	watch_signals(settings)
	await _press_and_release_outside(tips)
	assert_true(ui_settings.tutorial_cards, "release outside cancels the tap")
	assert_signal_not_emitted(settings, "settings_changed")

func test_settings_clicks_do_nothing_while_hidden() -> void:
	var settings := _settings_panel()
	if settings == null:
		return
	var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
	ui_settings.music = 4
	ui_settings.tutorial_cards = true
	settings.open_panel(ui_settings)
	await _settle()
	var music_rect := _slider_rect(settings, "Music")
	var chip_rect := _seg_chip_rect(settings, "WindowSeg", 1)
	var language_rect := _seg_chip_rect(settings, "LanguageSeg", 1)
	var tips := settings.find_child("TipsSwitch", true, false) as Control
	var tips_rect := tips.get_global_rect()
	var language_before := ui_settings.language
	watch_signals(settings)
	settings.visible = false
	await _settle()
	await _click_at(music_rect.get_center())
	assert_eq(ui_settings.music, 4)
	await _click_at(chip_rect.get_center())
	assert_false(ui_settings.fullscreen)
	await _click_at(language_rect.get_center())
	assert_eq(ui_settings.language, language_before)
	await _click_at(tips_rect.get_center())
	assert_true(ui_settings.tutorial_cards)
	assert_signal_not_emitted(settings, "settings_changed")

func test_settings_keyboard_row_and_adjust_survive_pointer_clicks() -> void:
	var settings := _settings_panel()
	if settings == null:
		return
	var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
	ui_settings.music = 4
	ui_settings.sound = 5
	settings.open_panel(ui_settings)
	await _settle()
	var rect := _slider_rect(settings, "Sound")
	if not rect.has_area():
		return
	await _click_at(
		rect.position + Vector2(rect.size.x * 0.7, rect.size.y * 0.5)
	)
	assert_eq(ui_settings.sound, 7)
	assert_eq(settings.selected_setting_name(), &"sound")
	await _press("move_up")
	assert_eq(settings.selected_setting_name(), &"music")
	await _press("move_left")
	assert_eq(ui_settings.music, 3, "A/D still steps the selected row")
	await _press("move_down")
	assert_eq(settings.selected_setting_name(), &"sound")
	await _press("move_right")
	assert_eq(ui_settings.sound, 8)

func test_settings_clicks_work_in_all_locales_at_both_sizes() -> void:
	for size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
		for locale in LOCALES:
			TranslationServer.set_locale(locale)
			var context := "%s %s" % [size, locale]
			var settings := _settings_panel_at(size)
			assert_not_null(settings)
			if settings == null:
				continue
			var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
			ui_settings.music = 4
			ui_settings.sound = 4
			ui_settings.tutorial_cards = true
			ui_settings.language = locale
			settings.open_panel(ui_settings)
			await _settle()
			assert_eq(
				get_window().size, size,
				"%s: the test runs on the requested native window" % context,
			)
			var expected_scale := (
				0.5 if size == UiSettings.MIN_WINDOW_SIZE else 1.0
			)
			assert_almost_eq(
				get_window().get_final_transform().x.x, expected_scale, 0.01,
				"%s: the canvas transform scales to the native window" % context,
			)
			var rect := _slider_rect(settings, "Music")
			if not rect.has_area():
				settings.queue_free()
				await _settle()
				continue
			watch_signals(settings)
			await _click_at(
				_window_point(
					rect.position + Vector2(rect.size.x * 0.8, rect.size.y * 0.5)
				)
			)
			assert_eq(
				ui_settings.music, 8,
				"%s: slider click maps position to level" % context,
			)
			assert_signal_emit_count(
				settings, "settings_changed", 1,
				"%s: one settings_changed per pointer commit" % context,
			)
			var sound_rect := _slider_rect(settings, "Sound")
			await _click_at(
				_window_point(
					sound_rect.position
						+ Vector2(sound_rect.size.x * 0.2, sound_rect.size.y * 0.5)
				)
			)
			assert_eq(
				ui_settings.sound, 2,
				"%s: the sound track maps position to level" % context,
			)
			var reloaded := UiSettings.load(SETTINGS_TEST_PATH)
			assert_eq(
				reloaded.music, 8, "%s: the music click persists" % context
			)
			assert_eq(
				reloaded.sound, 2, "%s: the sound click persists" % context
			)
			var full_rect := _seg_chip_rect(settings, "WindowSeg", 1)
			await _click_at(
				_window_point(
					full_rect.end - Vector2(2.0, full_rect.size.y * 0.5)
				)
			)
			assert_true(
				ui_settings.fullscreen,
				"%s: the FULL chip's far edge applies" % context,
			)
			var windowed_rect := _seg_chip_rect(settings, "WindowSeg", 0)
			await _click_at(
				_window_point(
					windowed_rect.position
						+ Vector2(2.0, windowed_rect.size.y * 0.5)
				)
			)
			assert_false(
				ui_settings.fullscreen,
				"%s: the 1080p chip's far edge applies" % context,
			)
			assert_eq(
				TranslationServer.get_locale(), locale,
				"%s: the live locale is still the loop locale before tips"
					% context,
			)
			var tips := settings.find_child("TipsSwitch", true, false) as Control
			var tips_rect := tips.get_global_rect()
			await _click_at(_window_point(tips_rect.get_center()))
			assert_false(
				ui_settings.tutorial_cards,
				"%s: tips switch click toggles" % context,
			)
			reloaded = UiSettings.load(SETTINGS_TEST_PATH)
			assert_false(
				reloaded.tutorial_cards,
				"%s: the tips click persists" % context,
			)
			var languages: Array = UiSettings.LANGUAGES
			for chip in range(languages.size()):
				var lang_rect := _seg_chip_rect(settings, "LanguageSeg", chip)
				await _click_at(
					_window_point(
						lang_rect.end - Vector2(2.0, lang_rect.size.y * 0.5)
					)
				)
				assert_eq(
					ui_settings.language, languages[chip],
					"%s: language chip %d's far edge applies" % [context, chip],
				)
				assert_eq(
					TranslationServer.get_locale(), languages[chip],
					"%s: language chip %d applies the locale live"
						% [context, chip],
				)
			reloaded = UiSettings.load(SETTINGS_TEST_PATH)
			assert_eq(
				reloaded.language, languages[languages.size() - 1],
				"%s: the last language chip persists" % context,
			)
			assert_signal_emit_count(
				settings, "settings_changed", 8,
				"%s: every pointer commit emits once, no doubles" % context,
			)
	get_window().size = UiSettings.WINDOW_SIZE

func test_settings_cancel_gestures_at_both_sizes() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		for size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
			var context := "%s %s" % [size, locale]
			var settings := _settings_panel_at(size)
			assert_not_null(settings)
			if settings == null:
				continue
			var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
			ui_settings.music = 4
			ui_settings.fullscreen = false
			ui_settings.tutorial_cards = true
			settings.open_panel(ui_settings)
			await _settle()
			var slider_rect := _slider_rect(settings, "Music")
			var chip_rect := _seg_chip_rect(settings, "WindowSeg", 1)
			var tips := settings.find_child("TipsSwitch", true, false) as Control
			var tips_rect := tips.get_global_rect()
			watch_signals(settings)
			await _press_at_release_outside_at(
				_window_point(slider_rect.get_center())
			)
			await _press_at_release_outside_at(
				_window_point(chip_rect.get_center())
			)
			await _press_at_release_outside_at(
				_window_point(tips_rect.get_center())
			)
			assert_eq(ui_settings.music, 4, "%s: slider cancel-outside" % context)
			assert_false(ui_settings.fullscreen, "%s: chip cancel-outside" % context)
			assert_true(ui_settings.tutorial_cards, "%s: tips cancel-outside" % context)
			await _press_outside_release_at(
				_window_point(slider_rect.get_center())
			)
			await _press_outside_release_at(
				_window_point(chip_rect.get_center())
			)
			await _press_outside_release_at(
				_window_point(tips_rect.get_center())
			)
			assert_eq(
				ui_settings.music, 4,
				"%s: outside press never arms the slider" % context,
			)
			assert_false(
				ui_settings.fullscreen,
				"%s: outside press never arms the chip" % context,
			)
			assert_true(
				ui_settings.tutorial_cards,
				"%s: outside press never arms the switch" % context,
			)
			assert_signal_not_emitted(
				settings, "settings_changed",
				"%s: cancelled gestures emit nothing" % context,
			)
			var start := _window_point(
				chip_rect.position + Vector2(chip_rect.size.x * 0.25, chip_rect.size.y * 0.5)
			)
			var end := _window_point(
				chip_rect.position + Vector2(chip_rect.size.x * 0.75, chip_rect.size.y * 0.5)
			)
			var press := InputEventMouseButton.new()
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = true
			press.position = start
			get_viewport().push_input(press)
			await get_tree().process_frame
			var motion := InputEventMouseMotion.new()
			motion.position = end
			get_viewport().push_input(motion)
			await get_tree().process_frame
			var release := InputEventMouseButton.new()
			release.button_index = MOUSE_BUTTON_LEFT
			release.pressed = false
			release.position = end
			get_viewport().push_input(release)
			await get_tree().process_frame
			assert_true(
				ui_settings.fullscreen,
				"%s: inside-to-inside drag still commits" % context,
			)
			assert_signal_emit_count(
				settings, "settings_changed", 1,
				"%s: the drag commits once" % context,
			)
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = UiSettings.WINDOW_SIZE
	TranslationServer.set_locale("en")

func test_settings_slider_track_drag_commits_the_release_position() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		for window_size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
			var context := "%s %s" % [window_size, locale]
			var settings := _settings_panel_at(window_size)
			assert_not_null(settings)
			if settings == null:
				continue
			var ui_settings := UiSettings.new(SETTINGS_TEST_PATH)
			ui_settings.music = 5
			ui_settings.sound = 3
			settings.open_panel(ui_settings)
			await _settle()
			assert_eq(
				get_window().size, window_size,
				"%s: the test runs on the requested native window" % context,
			)
			var expected_scale := (
				0.5 if window_size == UiSettings.MIN_WINDOW_SIZE else 1.0
			)
			assert_almost_eq(
				get_window().get_final_transform().x.x, expected_scale, 0.01,
				"%s: the canvas transform scales to the native window" % context,
			)
			watch_signals(settings)
			var music_rect := _slider_rect(settings, "Music")
			await _drag_at(
				_window_point(
					music_rect.position
						+ Vector2(music_rect.size.x * 0.2, music_rect.size.y * 0.5)
				),
				_window_point(
					music_rect.position
						+ Vector2(music_rect.size.x * 0.8, music_rect.size.y * 0.5)
				)
			)
			assert_eq(
				ui_settings.music, 8,
				"%s: the music drag commits the release position" % context,
			)
			var music_slider := settings.find_child(
				"MusicSlider", true, false
			) as Control
			var music_fill := music_slider.find_child(
				"Fill", true, false
			) as Control
			assert_almost_eq(
				music_fill.anchor_right, 0.8, 0.01,
				"%s: the music fill tracks the dragged level" % context,
			)
			var reloaded := UiSettings.load(SETTINGS_TEST_PATH)
			assert_eq(
				reloaded.music, 8, "%s: the music drag persists" % context
			)
			assert_signal_emit_count(
				settings, "settings_changed", 1,
				"%s: the music drag commits exactly once" % context,
			)
			var sound_rect := _slider_rect(settings, "Sound")
			await _drag_at(
				_window_point(
					sound_rect.position
						+ Vector2(sound_rect.size.x * 0.2, sound_rect.size.y * 0.5)
				),
				_window_point(
					sound_rect.position
						+ Vector2(sound_rect.size.x * 0.8, sound_rect.size.y * 0.5)
				)
			)
			assert_eq(
				ui_settings.sound, 8,
				"%s: the sound drag commits the release position" % context,
			)
			reloaded = UiSettings.load(SETTINGS_TEST_PATH)
			assert_eq(
				reloaded.sound, 8, "%s: the sound drag persists" % context
			)
			assert_signal_emit_count(
				settings, "settings_changed", 2,
				"%s: each slider drag emits exactly one commit" % context,
			)
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = UiSettings.WINDOW_SIZE
	TranslationServer.set_locale("en")

func test_phone_app_footer_close_buttons_emit_with_a_pointer() -> void:
	for scene_path in [
		"res://scenes/ui/bag_panel.tscn",
		"res://scenes/ui/almanac_panel.tscn",
		"res://scenes/ui/calendar_panel.tscn",
	]:
		var panel := _spawn_panel(scene_path)
		if panel == null:
			continue
		panel.open_panel(_snapshot())
		await _settle()
		var close := panel.find_child("CloseButton", true, false) as Button
		assert_not_null(
			close, "%s keeps a pointer close control" % scene_path
		)
		if close == null:
			continue
		watch_signals(panel)
		await _click(close)
		assert_signal_emitted(
			panel,
			"close_requested",
			"%s: the footer close emits through the panel contract"
				% scene_path,
		)
		panel.visible = false
		await _settle()

func test_settings_footer_done_button_emits_with_a_pointer() -> void:
	var settings := _spawn_panel(
		"res://scenes/ui/settings_panel.tscn"
	) as SettingsPanel
	if settings == null:
		return
	settings.open_panel(UiSettings.new(SETTINGS_TEST_PATH))
	await _settle()
	var close := settings.find_child("CloseButton", true, false) as Button
	assert_not_null(close, "settings keeps a pointer done control")
	if close == null:
		return
	watch_signals(settings)
	await _click(close)
	assert_signal_emitted(
		settings,
		"close_requested",
		"the done footer emits through the settings contract",
	)
