extends GutTest
## HPA-1337 Kumo Mart: the phone store, its order sheet, the morning parcel
## card, and the K shortcut through GameHud.

const KUMO_SCENE := "res://scenes/ui/kumo_mart_panel.tscn"
const MORNING_SCENE := "res://scenes/ui/morning_summary_panel.tscn"
const LOCALES := ["en", "zh_TW", "ja"]

func after_each() -> void:
	TranslationServer.set_locale("en")

func _spawn(scene: String) -> Control:
	get_window().size = UiSettings.WINDOW_SIZE
	var panel := (load(scene) as PackedScene).instantiate() as Control
	assert_not_null(panel)
	if panel == null:
		return null
	var top := CanvasLayer.new()
	top.layer = 128
	add_child_autoqfree(top)
	top.add_child(panel)
	return panel

func _snapshot(fields: Dictionary = {}) -> Dictionary:
	var session := GameSession.new(func() -> float: return 0.9)
	var state := session.state()
	state["money"] = 40000
	for key in fields:
		state[key] = fields[key]
	if fields.has("day"):
		var history: Array = []
		for _day in CalendarRules.day_of_month(int(fields["day"])):
			history.append(&"sunny")
		state["weather_history"] = history
	assert_eq(SessionStateValidator.state_error(state), "")
	assert_true(session.restore_state(state))
	return session.snapshot()

func _store(fields: Dictionary = {}) -> KumoMartPanel:
	var store := _spawn(KUMO_SCENE) as KumoMartPanel
	if store == null:
		return null
	store.open_panel(_snapshot(fields))
	await _settle()
	return store

## Browse opens on the first seed; the tools shelf is one row down.
func _to_tools() -> void:
	await _press(&"move_down")

func _settle() -> void:
	await get_tree().process_frame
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

func _press_key(keycode: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = pressed
		get_viewport().push_input(key)
	await get_tree().process_frame

func _screen_rect(panel: Control) -> Rect2:
	var frame := panel.find_child("PhoneFrame", true, false) as PhoneFrame
	return (frame.get_node("Screen") as Control).get_global_rect()

func _assert_inside_phone(panel: Control, context: String) -> void:
	var frame := panel.find_child("PhoneFrame", true, false) as PhoneFrame
	assert_eq(
		frame.size, PhoneFrame.PHONE_SIZE,
		"%s: the phone keeps its exact 560x920 bounds" % context,
	)
	var screen_rect := _screen_rect(panel)
	var checked := 0
	for control in panel.find_children("*", "Control", true, false) as Array[Control]:
		if not control.is_visible_in_tree() or not control.get_global_rect().has_area():
			continue
		if control is PhoneFrame or control.name in ["Center", "PhoneFrame", "Screen", "Bezel"]:
			continue
		if not (panel.find_child("Screen", true, false) as Control).is_ancestor_of(control):
			continue
		checked += 1
		assert_true(
			screen_rect.grow(0.5).encloses(control.get_global_rect()),
			"%s: %s paints outside the phone at %s" % [
				context, control.get_path(), control.get_global_rect(),
			],
		)
	assert_gt(checked, 0, context)

func _labels_at_least_12px(panel: Control, context: String) -> void:
	for label in panel.find_children("*", "Label", true, false) as Array[Label]:
		if label.is_visible_in_tree() and label.text != "":
			assert_gte(
				label.get_theme_font_size("font_size"), 12,
				"%s: %s is under 12px" % [context, label.get_path()],
			)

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

func test_browse_is_a_picture_grid_with_one_facts_row_and_an_empty_parcel() -> void:
	var store := await _store()
	if store == null:
		return
	assert_eq(store.wallet_text(), "¥40,000")
	assert_eq(store.selected_item(), &"komatsuna_seeds")
	assert_eq(store.facts_texts(), ["2 nights", "Sells ¥2,600", "0 held"])
	assert_not_null(store.find_child("SeedsShelf", true, false))
	assert_not_null(store.find_child("ToolsShelf", true, false))
	await _press(&"move_right")
	assert_eq(store.selected_item(), &"strawberry_seeds")
	assert_eq(store.facts_texts(), ["6 nights", "Sells ¥11,000", "0 held"])
	await _press(&"move_right")
	assert_eq(store.selected_item(), &"komatsuna_seeds", "seed columns wrap")

	await _to_tools()
	assert_eq(store.selected_item(), &"light_hoe")
	var hoe := store.tile_state(&"light_hoe")
	assert_eq(hoe["price"], "¥18,000")
	assert_false(hoe["price_red"])
	assert_false(hoe["in_parcel"])
	assert_false(hoe["owned"])
	assert_true(hoe["selected"])
	assert_eq(store.facts_texts(), ["Till 3 → 2", "One only"])
	var parcel := store.parcel_state()
	assert_eq(parcel["kicker"], "TOMORROW")
	assert_true(parcel["empty"])
	assert_eq(parcel["items"], [])
	assert_eq(parcel["chip"], "¥1,000 delivery")
	assert_eq(store.buy_text(), "Buy")
	assert_true(store.buy_enabled())
	_labels_at_least_12px(store, "browse")

	await _press(&"move_right")
	assert_eq(store.selected_item(), &"harvest_basket")
	assert_eq(store.facts_texts(), ["Harvest 20 → 10 min", "One only"])
	await _press(&"move_right")
	assert_eq(store.selected_item(), &"light_hoe", "columns wrap")

func test_enter_opens_the_order_sheet_enter_orders_and_esc_goes_back() -> void:
	var store := await _store()
	if store == null:
		return
	watch_signals(store)
	await _to_tools()
	await _press_key(KEY_ENTER)
	assert_true(store.is_sheet_open())
	var receipt := store.receipt_state()
	assert_eq(receipt["item"], "Light Hoe")
	assert_eq(receipt["item_value"], "¥18,000")
	assert_true(receipt["delivery"], "the first order of the day shows the fee")
	assert_eq(receipt["total"], "¥19,000")
	assert_eq(receipt["chips"], ["Till 3 → 2", "One only"])
	assert_eq(store.order_text(), "Order · ¥19,000")
	var sheet := store.find_child("Sheet", true, false) as Control
	assert_true(sheet.is_visible_in_tree())
	assert_true(_screen_rect(store).grow(0.5).encloses(sheet.get_global_rect()))
	_labels_at_least_12px(store, "order sheet")

	# WASD does nothing under the sheet; Esc returns to the grid unchanged.
	await _press(&"move_right")
	assert_eq(store.selected_item(), &"light_hoe")
	await _press(&"ui_cancel")
	assert_false(store.is_sheet_open())
	assert_true(store.visible, "Esc only closes the sheet")
	assert_signal_not_emitted(store, "order_requested")

	await _press_key(KEY_ENTER)
	await _press_key(KEY_ENTER)
	assert_signal_emit_count(store, "order_requested", 1)
	assert_signal_emitted_with_parameters(store, "order_requested", [&"light_hoe", 1])
	store.order_placed()
	assert_false(store.is_sheet_open())

func test_space_never_opens_the_sheet_or_orders_and_keypad_enter_does() -> void:
	var store := await _store()
	if store == null:
		return
	watch_signals(store)
	await _to_tools()
	await _press_key(KEY_SPACE)
	assert_false(store.is_sheet_open(), "Space is the farming key, not Enter")
	await _press_key(KEY_KP_ENTER)
	assert_true(store.is_sheet_open())
	await _press_key(KEY_SPACE)
	assert_signal_not_emitted(store, "order_requested", "Space never places an order")
	assert_true(store.is_sheet_open())
	await _press_key(KEY_KP_ENTER)
	assert_signal_emitted_with_parameters(store, "order_requested", [&"light_hoe", 1])

func test_the_fee_counts_when_money_is_short() -> void:
	var store := await _store({"money": 18500})
	if store == null:
		return
	await _to_tools()
	var hoe := store.tile_state(&"light_hoe")
	assert_true(hoe["price_red"])
	assert_eq(store.buy_text(), "Need ¥19,000")
	assert_false(store.buy_enabled())
	await _press_key(KEY_ENTER)
	assert_false(store.is_sheet_open(), "an unaffordable tile has no order sheet")
	var basket := store.tile_state(&"harvest_basket")
	assert_false(basket["price_red"])

func test_a_started_parcel_badges_the_tile_and_skips_the_fee() -> void:
	var store := await _store({"money": 27000, "parcel": {&"harvest_basket": 1}})
	if store == null:
		return
	assert_true(store.tile_state(&"harvest_basket")["in_parcel"])
	var parcel := store.parcel_state()
	assert_false(parcel["empty"])
	assert_eq(parcel["items"], [&"harvest_basket"])
	assert_eq(parcel["chip"], "Paid ¥13,000")
	await _to_tools()
	await _press(&"move_right")
	assert_eq(store.buy_text(), "Ordered")
	assert_false(store.buy_enabled())
	await _press(&"move_left")
	await _press_key(KEY_ENTER)
	var receipt := store.receipt_state()
	assert_false(receipt["delivery"])
	assert_eq(receipt["total"], "¥18,000")
	assert_eq(store.order_text(), "Order · ¥18,000")

func test_owned_tools_show_a_check_and_cannot_be_ordered() -> void:
	var store := await _store({"owned_tools": [&"light_hoe"]})
	if store == null:
		return
	await _to_tools()
	var hoe := store.tile_state(&"light_hoe")
	assert_true(hoe["owned"])
	assert_false(hoe["in_parcel"])
	assert_eq(store.buy_text(), "Owned")
	assert_false(store.buy_enabled())

## HPA-1271: Kumo Mart never closes, so the market day orders like any
## other day and the parcel still arrives tomorrow.
func test_the_market_day_still_takes_orders() -> void:
	var store := await _store({"day": 31})
	if store == null:
		return
	assert_eq(store.parcel_state()["kicker"], "TOMORROW")
	await _to_tools()
	assert_eq(store.buy_text(), "Buy")
	assert_true(store.buy_enabled())
	await _press_key(KEY_ENTER)
	assert_true(store.is_sheet_open())

## HPA-1339 seed tiles: a seed in the parcel shows a blue "+N" badge and
## stays orderable; a second order of the same seed adds to it.
func test_seed_tiles_badge_the_parcel_count_and_stay_orderable() -> void:
	var store := await _store({"money": 30000, "parcel": {&"komatsuna_seeds": 6}})
	if store == null:
		return
	var komatsuna := store.tile_state(&"komatsuna_seeds")
	assert_true(komatsuna["in_parcel"])
	assert_eq(komatsuna["parcel_count"], "+6")
	assert_false(komatsuna["price_red"])
	assert_eq(store.facts_texts(), ["2 nights", "Sells ¥2,600", "0 held"])
	assert_eq(store.buy_text(), "Buy", "a seed already in the parcel can be ordered again")
	assert_true(store.buy_enabled())
	assert_false(store.tile_state(&"eggplant_seeds")["in_parcel"])

	await _to_tools()
	assert_eq(store.tile_state(&"light_hoe")["parcel_count"], "", "tools carry no count")

## The order sheet steps a seed's quantity with A/D, M picks the most the
## wallet affords (fee included on an empty parcel), and Enter orders it.
func test_the_seed_sheet_steps_quantity_and_orders_that_many() -> void:
	var store := await _store({"money": 10000, "day": SeasonFixture.SUMMER_START})
	if store == null:
		return
	watch_signals(store)
	assert_eq(store.selected_item(), &"eggplant_seeds", "summer's first seed")
	await _press_key(KEY_ENTER)
	assert_true(store.is_sheet_open())
	var receipt := store.receipt_state()
	assert_eq(receipt["quantity"], "×1")
	assert_eq(receipt["item"], "¥4,500 × 1")
	assert_eq(receipt["total"], "¥5,500")
	assert_eq(receipt["chips"], ["4 nights", "Sells ¥8,000"])
	assert_eq(store.order_text(), "Order · ¥5,500")

	await _press(&"move_left")
	assert_eq(store.selected_quantity(), 1, "the stepper never drops below one")
	await _press(&"move_right")
	assert_eq(store.selected_quantity(), 2)
	assert_eq(store.receipt_state()["item"], "¥4,500 × 2")
	assert_eq(store.receipt_state()["item_value"], "¥9,000")
	assert_eq(store.order_text(), "Order · ¥10,000")
	await _press(&"move_right")
	assert_eq(store.selected_quantity(), 2, "¥10,000 affords two Eggplant seeds plus the fee")
	await _press(&"move_left")
	await _press(&"panel_max")
	assert_eq(store.selected_quantity(), 2)
	_labels_at_least_12px(store, "seed sheet")

	await _press_key(KEY_ENTER)
	assert_signal_emitted_with_parameters(store, "order_requested", [&"eggplant_seeds", 2])

## Tools keep the one-only sheet: no stepper, quantity one.
func test_the_tool_sheet_has_no_stepper() -> void:
	var store := await _store()
	if store == null:
		return
	await _to_tools()
	await _press_key(KEY_ENTER)
	assert_eq(store.receipt_state()["quantity"], "")
	await _press(&"move_right")
	assert_eq(store.selected_quantity(), 1)

## HPA-1272: the shelves hold only the season's seeds; the tools stay.
func test_the_shelves_stock_only_the_seasons_seeds() -> void:
	var expected := {
		SeasonFixture.SPRING_START: [&"komatsuna_seeds", &"strawberry_seeds"],
		SeasonFixture.SUMMER_START: [&"eggplant_seeds", &"melon_seeds"],
		SeasonFixture.AUTUMN_START: [&"komatsuna_seeds"],
		SeasonFixture.WINTER_START: [&"komatsuna_seeds"],
	}
	for day in expected:
		var store := await _store({"day": day})
		if store == null:
			return
		var stock: Array = expected[day] + [&"light_hoe", &"harvest_basket"]
		assert_eq(store.stocked_items(), stock, DateText.short(day))
		assert_eq(store.selected_item(), stock[0], DateText.short(day))
		for item_id in CatalogRules.items_for(CatalogRules.Store.KUMO_MART):
			assert_eq(store.tile_state(item_id)["in_stock"], stock.has(item_id), String(item_id))
		var heading := store.find_child("SeedsShelf", true, false).find_child("Heading", true, false)
		var season_chips := heading.find_children("Season_*", "", true, false)
		var shown: Array[String] = []
		for chip in season_chips:
			if (chip as Control).visible:
				shown.append(String(chip.name))
		assert_eq(shown, ["Season_%s" % CalendarRules.season_name(CalendarRules.season_of_day(day))])

## HPA-1272: a seed that can no longer ripen before its season ends still
## orders, with an amber flag on its tile and a "Too late to harvest" chip.
func test_a_seed_too_late_for_its_season_is_flagged_but_still_orders() -> void:
	# 28 May: Komatsuna (2 nights) still ripens by 31 May; Strawberry (6) does not.
	var store := await _store({"day": 89})
	if store == null:
		return
	assert_eq(store.selected_item(), &"komatsuna_seeds")
	assert_false(store.tile_state(&"komatsuna_seeds")["too_late"])
	assert_eq(store.facts_texts(), ["2 nights", "Sells ¥2,600", "0 held"])
	await _press(&"move_right")
	assert_eq(store.selected_item(), &"strawberry_seeds")
	assert_true(store.tile_state(&"strawberry_seeds")["too_late"])
	assert_eq(store.facts_texts(), ["6 nights", "Too late to harvest"])
	assert_eq(store.buy_text(), "Buy")
	assert_true(store.buy_enabled())
	await _press_key(KEY_ENTER)
	assert_true(store.is_sheet_open())
	assert_eq(store.receipt_state()["chips"], ["6 nights", "Too late to harvest"])
	_labels_at_least_12px(store, "late seed sheet")

## Every kind in the parcel and the stepper all fit the phone; a
## ¥1,000,000 wallet fills the seed sheet's largest order too.
func test_a_full_parcel_and_the_seed_sheet_stay_inside_the_phone_in_every_language() -> void:
	var full := {
		&"komatsuna_seeds": 12, &"eggplant_seeds": 2, &"melon_seeds": 1,
		&"light_hoe": 1, &"harvest_basket": 1,
	}
	var expected_order := {
		"en": "Order · ¥1,000,000",
		"zh_TW": "下單 · ¥1,000,000",
		"ja": "注文 · ¥1,000,000",
	}
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var store := await _store({"day": 5, "money": 99900, "parcel": full})
		if store == null:
			return
		assert_eq(store.parcel_state()["items"].size(), 5)
		await _press(&"move_left")
		_assert_inside_phone(store, "%s full parcel" % locale)
		_labels_at_least_12px(store, "%s full parcel" % locale)
		await _press_key(KEY_ENTER)
		await _press(&"panel_max")
		assert_true(store.is_sheet_open())
		_assert_inside_phone(store, "%s seed sheet" % locale)

		# HPA-955: an empty parcel with a ¥1,000,000 wallet: 666 Komatsuna
		# seeds at ¥1,500, ¥999,000 of seed, the ¥1,000 fee, ¥1,000,000 total.
		store = await _store({"day": 5, "money": 1000000})
		if store == null:
			return
		assert_eq(store.selected_item(), &"komatsuna_seeds")
		assert_eq(store.wallet_text(), "¥1,000,000", "%s wallet" % locale)
		var wallet := store.find_child("Wallet", true, false) as Control
		var wallet_value := wallet.find_child("Value", true, false) as Label
		_assert_text_fits_label(wallet_value, "%s wallet" % locale)
		assert_true(
			wallet.get_global_rect().grow(0.5).encloses(wallet_value.get_global_rect()),
			"%s wallet text fits its pill" % locale,
		)
		await _press_key(KEY_ENTER)
		assert_true(store.is_sheet_open())
		await _press(&"panel_max")
		await _settle()
		assert_eq(store.selected_quantity(), 666, "%s: 666 seeds fill ¥999,000" % locale)
		var receipt := store.receipt_state()
		assert_eq(receipt["quantity"], "×666")
		assert_eq(receipt["item"], "¥1,500 × 666")
		assert_eq(receipt["item_value"], "¥999,000")
		assert_true(receipt["delivery"], "the empty parcel pays the ¥1,000 fee")
		assert_eq(receipt["total"], "¥1,000,000")
		assert_eq(store.order_text(), expected_order[locale])
		var delivery_value := (
			store.find_child("DeliveryLine", true, false).find_child("Value", true, false) as Label
		)
		assert_eq(delivery_value.text, "¥1,000", "%s delivery fee" % locale)
		var receipt_card := store.find_child("Receipt", true, false) as Control
		assert_not_null(receipt_card)
		if receipt_card != null:
			var receipt_rect := receipt_card.get_global_rect().grow(0.5)
			for node in receipt_card.find_children("*", "Label", true, false) as Array[Label]:
				if node.is_visible_in_tree():
					_assert_text_fits_label(node, "%s receipt label" % locale)
					assert_true(
						receipt_rect.encloses(node.get_global_rect()),
						"%s: %s (%s) fits the receipt" % [locale, node.name, node.text],
					)
		var order_button := store.find_child("OrderButton", true, false) as Control
		assert_not_null(order_button)
		if order_button != null:
			var order_text := order_button.find_child("Text", true, false) as Label
			assert_not_null(order_text)
			if order_text != null:
				_assert_text_fits_label(order_text, "%s order text" % locale)
				assert_true(
					order_button.get_global_rect().grow(0.5).encloses(order_text.get_global_rect()),
					"%s: order text fits its button" % locale,
				)
		_assert_inside_phone(store, "%s ¥1,000,000 seed sheet" % locale)
		_labels_at_least_12px(store, "%s ¥1,000,000 seed sheet" % locale)

func test_the_store_keeps_one_height_whatever_the_parcel_holds() -> void:
	var rects: Array[Rect2] = []
	for fields in [
		{},
		{"money": 9000, "parcel": {&"light_hoe": 1, &"harvest_basket": 1}},
		{"day": 31},
	]:
		var store := await _store(fields)
		if store == null:
			return
		var bar := store.find_child("ParcelBar", true, false) as Control
		var buy := store.find_child("BuyButton", true, false) as Control
		rects.append(Rect2(bar.get_global_rect().position, Vector2(bar.size.y, buy.get_global_rect().position.y)))
		_assert_inside_phone(store, "parcel %s" % fields)
	assert_eq(rects[1], rects[0], "both tools ordered keeps the empty-parcel layout")
	assert_eq(rects[2], rects[0], "the market day keeps the parcel bar height")

func test_store_and_sheet_stay_inside_the_phone_in_every_language() -> void:
	var expected_title := {"en": "Kumo Mart", "zh_TW": "雲朵商城", "ja": "くもマート"}
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var store := await _store({"money": 27000, "parcel": {&"harvest_basket": 1}})
		if store == null:
			return
		var title := store.find_child("AppTitle", true, false) as Label
		assert_eq(title.text, expected_title[locale])
		_assert_inside_phone(store, "%s store" % locale)
		await _press_key(KEY_ENTER)
		assert_true(store.is_sheet_open())
		_assert_inside_phone(store, "%s order sheet" % locale)
		for name in ["OrderButton", "BuyButton"]:
			var button := store.find_child(name, true, false) as Control
			var text := button.find_child("Text", true, false) as Label
			if text.is_visible_in_tree():
				assert_true(
					button.get_global_rect().grow(0.5).encloses(text.get_global_rect()),
					"%s %s text fits its pill" % [locale, name],
				)

# The fullest mornings: every crop shipped as dense count chips, or exactly
# six as three named rows (MorningFixture), plus a five-kind parcel (three
# seed quantities and both tools, HPA-1339).
const FULLEST_DELIVERY := [
	{"item": &"komatsuna_seeds", "quantity": 6, "warehoused": 4},
	{"item": &"eggplant_seeds", "quantity": 2, "warehoused": 2},
	{"item": &"melon_seeds", "quantity": 1, "warehoused": 0},
	{"item": &"light_hoe", "quantity": 1, "warehoused": 0},
	{"item": &"harvest_basket", "quantity": 1, "warehoused": 0},
]
const FULLEST_DELIVERED_STATE := [
	"komatsuna_seeds ×6", "eggplant_seeds ×2", "melon_seeds ×1",
	"light_hoe", "harvest_basket",
]

func _morning(
	delivered: Array,
	completed_day: int = 5,
	shipments: Array = MorningFixture.shipments(MorningFixture.DENSE_COUNTS),
) -> Dictionary:
	var income := MorningFixture.income(shipments)
	return {
		"completed_day": completed_day,
		"next_day": completed_day + 1,
		"crops_advanced": 6,
		"crops_withered": 2,
		"season_withered": 3 if CalendarRules.is_season_start(completed_day + 1) else 0,
		"next_weather": GameRules.weather_key(GameRules.Weather.SUNNY),
		"stamina_restored": GameRules.MAX_STAMINA,
		"shipments": shipments,
		"shipping_income": income,
		"money_after_shipping": income + 42000,
		"delivered": delivered,
	}

func test_the_morning_parcel_card_shows_only_when_a_parcel_came() -> void:
	var summary := _spawn(MORNING_SCENE) as MorningSummaryPanel
	if summary == null:
		return
	summary.present(_morning([]))
	await _settle()
	var card := summary.find_child("KumoMartCard", true, false) as Control
	assert_not_null(card)
	assert_false(card.visible)
	assert_false(summary.summary_state()["delivery_visible"])

	summary.present(_morning([
		{"item": &"light_hoe", "quantity": 1},
		{"item": &"harvest_basket", "quantity": 1},
	]))
	await _settle()
	assert_true(card.visible)
	var state := summary.summary_state()
	assert_eq(state["delivered"], ["light_hoe", "harvest_basket"])
	var header := card.find_child("Header", true, false) as Label
	assert_eq(header.text, "KUMO MART · DELIVERED")
	assert_false((card.find_child("Headline", true, false) as Label).visible)

	summary.present(_morning([{"item": &"melon_seeds", "quantity": 1}]))
	await _settle()
	assert_eq(summary.summary_state()["delivered"], ["melon_seeds ×1"], "a single seed packet still shows ×1")
	assert_eq(summary.summary_state()["delivery_overflow"], "")

	# HPA-1270: a parcel that did not fit the bag says where the rest went.
	summary.present(_morning([{"item": &"melon_seeds", "quantity": 5, "warehoused": 3}]))
	await _settle()
	assert_eq(summary.summary_state()["delivery_overflow"], "Bag full: 3 went to the warehouse")
	assert_true((card.find_child("Headline", true, false) as Label).visible)

func test_each_delivered_item_gets_one_line_with_icon_name_and_count() -> void:
	var summary := _spawn(MORNING_SCENE) as MorningSummaryPanel
	if summary == null:
		return
	var expected := [
		[&"komatsuna_seeds", "Komatsuna seeds", "×1"],
		[&"strawberry_seeds", "Strawberry seeds", "×4"],
		[&"light_hoe", "Light Hoe", ""],
	]
	summary.present(_morning([
		{"item": &"komatsuna_seeds", "quantity": 1, "warehoused": 0},
		{"item": &"strawberry_seeds", "quantity": 4, "warehoused": 0},
		{"item": &"light_hoe", "quantity": 1, "warehoused": 0},
	]))
	await _settle()
	var lines := summary.find_child("DeliveredLines", true, false) as Control
	assert_not_null(lines)
	if lines == null:
		return
	assert_eq(lines.get_child_count(), 3, "one line per delivered item")
	assert_eq(summary.summary_state()["delivered"], ["komatsuna_seeds ×1", "strawberry_seeds ×4", "light_hoe"])
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		summary.present(_morning([
			{"item": &"komatsuna_seeds", "quantity": 1, "warehoused": 0},
			{"item": &"strawberry_seeds", "quantity": 4, "warehoused": 0},
			{"item": &"light_hoe", "quantity": 1, "warehoused": 0},
		]))
		await _settle()
		for index in expected.size():
			var line := lines.get_child(index) as Control
			var item_id: StringName = expected[index][0]
			assert_eq(line.name, String(item_id))
			var icon := line.get_child(0) as TextureRect
			assert_eq(icon.texture.resource_path, CatalogRules.icon_path(item_id), "%s icon" % item_id)
			var item_name := line.get_node("Name") as Label
			var source: String = expected[index][1]
			var shown := (
				tr(source) if CatalogRules.is_tool_item(item_id)
				else tr("%s seeds") % tr(source.trim_suffix(" seeds"))
			)
			assert_eq(item_name.text, shown, "%s name in %s" % [item_id, locale])
			if locale != "en":
				# A missing CSV row would fall back to the English source and
				# still equal `shown`, so the translation must differ from it.
				assert_ne(item_name.text, source, "%s is translated in %s" % [item_id, locale])
			var count := line.get_node_or_null("Count") as Label
			if expected[index][2] == "":
				assert_null(count, "a tool shows its name only")
			else:
				assert_not_null(count)
				if count != null:
					assert_eq(count.text, expected[index][2], "%s count" % item_id)
	TranslationServer.set_locale("en")

func test_the_fullest_morning_stays_inside_the_phone_in_every_language() -> void:
	var summary := _spawn(MORNING_SCENE) as MorningSummaryPanel
	if summary == null:
		return
	# Every crop shipped, two withered, a five-kind parcel, and Day 6's
	# two-line diary entry: everything the morning can carry at once. A
	# season's first morning swaps the diary for the season card (HPA-1272),
	# and exactly six crops take three named rows instead of count chips.
	var mornings := [
		_morning(FULLEST_DELIVERY),
		_morning(FULLEST_DELIVERY, SeasonFixture.SUMMER_START - 1),
		_morning(
			FULLEST_DELIVERY,
			SeasonFixture.SUMMER_START - 1,
			MorningFixture.shipments(MorningFixture.SIX_COUNTS),
		),
	]
	var season_card := summary.find_child("SeasonCard", true, false) as Control
	assert_not_null(season_card)
	var diary := summary.find_child("DiaryCard", true, false) as Control
	var diary_line := summary.find_child("DiaryLine", true, false) as Label
	var actions := summary.find_child("Actions", true, false) as Control
	var acknowledge := summary.find_child("Acknowledge", true, false) as Control
	var parcel_card := summary.find_child("KumoMartCard", true, false) as Control
	var delivered_lines := summary.find_child("DeliveredLines", true, false) as Control
	var lock_clock := summary.find_child("LockTime", true, false) as Control
	for node in [diary, diary_line, actions, acknowledge, parcel_card, delivered_lines, lock_clock]:
		assert_not_null(node)
	if [diary, diary_line, actions, acknowledge, parcel_card, delivered_lines, lock_clock].has(null):
		return
	for case in mornings.size() * LOCALES.size():
		var fullest: Dictionary = mornings[case / LOCALES.size()]
		var locale: String = LOCALES[case % LOCALES.size()]
		var season_morning := int(fullest["season_withered"]) > 0
		TranslationServer.set_locale(locale)
		summary.present(fullest)
		summary.set_save_status(&"saved")
		summary.visible = true
		await _settle()
		var shipped := (fullest["shipments"] as Array).size()
		var dense := shipped > MorningSummaryPanel.COMPACT_SHIPMENTS
		var where := "%s fullest %s %d-crop morning" % [
			locale, "season" if season_morning else "diary", shipped,
		]
		_assert_inside_phone(summary, where)
		var screen := _screen_rect(summary).grow(0.5)
		var state := summary.summary_state()
		assert_eq(state["shipment_mode"], "dense" if dense else "compact", where)
		assert_eq((state["shipments"] as Array).size(), shipped, where)
		for index in shipped:
			var row := summary.find_child("Row_%d" % index, true, false) as Control
			assert_true(row.is_visible_in_tree(), "%s: shipment row %d shows" % [where, index])
			assert_true(screen.encloses(row.get_global_rect()), "%s: shipment row %d fits" % [where, index])
			var row_rect := row.get_global_rect().grow(0.5)
			for part in ["Row/Name", "Row/Amount"]:
				var label := row.get_node(part) as Label
				if label.is_visible_in_tree():
					assert_true(
						row_rect.encloses(label.get_global_rect()),
						"%s: shipment row %d %s stays inside its row" % [where, index, part],
					)
			assert_eq(
				(row.get_node("Row/Amount") as Label).is_visible_in_tree(), not dense,
				"%s: shipment row %d shows its amount only in named rows" % [where, index],
			)
		assert_true(state["withered_visible"], "%s: the withered warning shows" % where)
		assert_eq(state["delivered"], FULLEST_DELIVERED_STATE, where)
		var card_rect := parcel_card.get_global_rect().grow(0.5)
		# HPA-1270: the bag-full line rides the same card.
		assert_ne(state["delivery_overflow"], "", "%s: the overflow line shows" % where)
		var overflow := parcel_card.find_child("Headline", true, false) as Control
		assert_true(
			card_rect.encloses(overflow.get_global_rect()),
			"%s: the overflow line stays inside the parcel card" % where,
		)
		for slot in delivered_lines.get_children() as Array[Control]:
			assert_true(slot.is_visible_in_tree(), "%s: %s shows" % [where, slot.name])
			assert_true(
				card_rect.encloses(slot.get_global_rect()),
				"%s: %s stays inside the parcel card" % [where, slot.name],
			)
		assert_true(lock_clock.is_visible_in_tree(), "%s: a saved morning keeps the lock clock" % where)
		assert_eq(diary.visible, not season_morning, where)
		assert_eq(season_card.visible, season_morning, where)
		var last_card := season_card if season_morning else diary
		if season_morning:
			assert_ne(state["season_withered"], "", "%s: the season's withered line shows" % where)
			assert_true(screen.encloses(season_card.get_global_rect()), "%s: the season card fits" % where)
		else:
			assert_eq(
				diary_line.get_visible_line_count(), diary_line.get_line_count(),
				"%s: every diary line shows" % where,
			)
		assert_true(
			parcel_card.get_global_rect().end.y <= actions.get_global_rect().position.y,
			"%s: the last card clears the save chip and Start button" % where,
		)
		assert_true(
			last_card.get_global_rect().end.y <= actions.get_global_rect().position.y,
			"%s: %s clears the save chip and Start button" % [where, last_card.name],
		)
		assert_true(acknowledge.is_visible_in_tree(), "%s: Start day shows" % where)
		assert_true(screen.encloses(acknowledge.get_global_rect()), "%s: Start day fits" % where)
		_labels_at_least_12px(summary, "%s morning" % locale)
