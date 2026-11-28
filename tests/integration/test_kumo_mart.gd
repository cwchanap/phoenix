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
	state["money"] = 400
	for key in fields:
		state[key] = fields[key]
	if fields.has("day"):
		var history: Array = []
		for _day in int(fields["day"]):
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

func test_browse_is_a_picture_grid_with_one_facts_row_and_an_empty_parcel() -> void:
	var store := await _store()
	if store == null:
		return
	assert_eq(store.wallet_text(), "400G")
	assert_eq(store.selected_item(), &"light_hoe")
	var hoe := store.tile_state(&"light_hoe")
	assert_eq(hoe["price"], "180G")
	assert_false(hoe["price_red"])
	assert_false(hoe["in_parcel"])
	assert_false(hoe["owned"])
	assert_true(hoe["selected"])
	assert_eq(store.facts_texts(), ["Till 3 → 2", "One only"])
	var parcel := store.parcel_state()
	assert_true(parcel["open"])
	assert_eq(parcel["kicker"], "TOMORROW")
	assert_true(parcel["empty"])
	assert_eq(parcel["items"], [])
	assert_eq(parcel["chip"], "10G delivery")
	assert_eq(store.buy_text(), "Buy")
	assert_true(store.buy_enabled())
	assert_null(store.find_child("SeedsShelf", true, false), "HPA-1339 adds the Seeds shelf")
	assert_not_null(store.find_child("ToolsShelf", true, false))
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
	await _press_key(KEY_ENTER)
	assert_true(store.is_sheet_open())
	var receipt := store.receipt_state()
	assert_eq(receipt["item"], "Light Hoe")
	assert_eq(receipt["item_value"], "180G")
	assert_true(receipt["delivery"], "the first order of the day shows the fee")
	assert_eq(receipt["total"], "190G")
	assert_eq(receipt["chips"], ["Till 3 → 2", "One only"])
	assert_eq(store.order_text(), "Order · 190G")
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
	var store := await _store({"money": 185})
	if store == null:
		return
	var hoe := store.tile_state(&"light_hoe")
	assert_true(hoe["price_red"])
	assert_eq(store.buy_text(), "Need 190G")
	assert_false(store.buy_enabled())
	await _press_key(KEY_ENTER)
	assert_false(store.is_sheet_open(), "an unaffordable tile has no order sheet")
	var basket := store.tile_state(&"harvest_basket")
	assert_false(basket["price_red"])

func test_a_started_parcel_badges_the_tile_and_skips_the_fee() -> void:
	var store := await _store({"money": 270, "parcel": {&"harvest_basket": 1}})
	if store == null:
		return
	assert_true(store.tile_state(&"harvest_basket")["in_parcel"])
	var parcel := store.parcel_state()
	assert_false(parcel["empty"])
	assert_eq(parcel["items"], [&"harvest_basket"])
	assert_eq(parcel["chip"], "Paid 130G")
	await _press(&"move_right")
	assert_eq(store.buy_text(), "Ordered")
	assert_false(store.buy_enabled())
	await _press(&"move_left")
	await _press_key(KEY_ENTER)
	var receipt := store.receipt_state()
	assert_false(receipt["delivery"])
	assert_eq(receipt["total"], "180G")
	assert_eq(store.order_text(), "Order · 180G")

func test_owned_tools_show_a_check_and_cannot_be_ordered() -> void:
	var store := await _store({"owned_tools": [&"light_hoe"]})
	if store == null:
		return
	var hoe := store.tile_state(&"light_hoe")
	assert_true(hoe["owned"])
	assert_false(hoe["in_parcel"])
	assert_eq(store.buy_text(), "Owned")
	assert_false(store.buy_enabled())

func test_day_13_is_the_last_parcel_and_day_14_closes_orders() -> void:
	var last := await _store({"day": GameRules.MAX_DAY - 1})
	if last == null:
		return
	assert_eq(last.parcel_state()["kicker"], "LAST PARCEL")
	assert_true(last.buy_enabled())

	var closed := await _store({"day": GameRules.MAX_DAY, "money": 0})
	if closed == null:
		return
	var parcel := closed.parcel_state()
	assert_false(parcel["open"])
	assert_eq(parcel["closed_text"], "Season ends today")
	assert_eq(closed.buy_text(), "Orders closed")
	assert_false(closed.buy_enabled())
	assert_false(
		closed.tile_state(&"light_hoe")["price_red"],
		"tiles stay full strength on the closed day",
	)
	await _press_key(KEY_ENTER)
	assert_false(closed.is_sheet_open())

func test_the_store_keeps_one_height_whatever_the_parcel_holds() -> void:
	var rects: Array[Rect2] = []
	for fields in [
		{},
		{"money": 90, "parcel": {&"light_hoe": 1, &"harvest_basket": 1}},
		{"day": GameRules.MAX_DAY},
	]:
		var store := await _store(fields)
		if store == null:
			return
		var bar := store.find_child("ParcelBar", true, false) as Control
		var buy := store.find_child("BuyButton", true, false) as Control
		rects.append(Rect2(bar.get_global_rect().position, Vector2(bar.size.y, buy.get_global_rect().position.y)))
		_assert_inside_phone(store, "parcel %s" % fields)
	assert_eq(rects[1], rects[0], "both tools ordered keeps the empty-parcel layout")
	assert_eq(rects[2], rects[0], "the closed bar keeps the parcel bar height")

func test_store_and_sheet_stay_inside_the_phone_in_every_language() -> void:
	var expected_title := {"en": "Kumo Mart", "zh_TW": "雲朵商城", "ja": "くもマート"}
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var store := await _store({"money": 270, "parcel": {&"harvest_basket": 1}})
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

func _morning(delivered: Array) -> Dictionary:
	return {
		"completed_day": 5,
		"next_day": 6,
		"crops_advanced": 6,
		"crops_withered": 2,
		"next_weather": GameRules.weather_key(GameRules.Weather.SUNNY),
		"stamina_restored": GameRules.MAX_STAMINA,
		"shipments": [
			{"crop": &"turnip", "quantity": 3, "amount": 105},
			{"crop": &"potato", "quantity": 2, "amount": 150},
			{"crop": &"pumpkin", "quantity": 1, "amount": 140},
		],
		"shipping_income": 395,
		"money_after_shipping": 420,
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

	summary.present(_morning([{"item": &"harvest_basket", "quantity": 3}]))
	await _settle()
	assert_eq(summary.summary_state()["delivered"], ["harvest_basket ×3"])

func test_the_fullest_morning_stays_inside_the_phone_in_every_language() -> void:
	var summary := _spawn(MORNING_SCENE) as MorningSummaryPanel
	if summary == null:
		return
	# Day 6's diary entry is the two-line one in the mockup.
	var fullest := _morning([
		{"item": &"light_hoe", "quantity": 1},
		{"item": &"harvest_basket", "quantity": 1},
	])
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		summary.present(fullest)
		summary.set_save_status(&"saved")
		summary.visible = true
		await _settle()
		_assert_inside_phone(summary, "%s fullest morning" % locale)
		var diary := summary.find_child("DiaryCard", true, false) as Control
		var actions := summary.find_child("Actions", true, false) as Control
		assert_true(
			diary.get_global_rect().end.y <= actions.get_global_rect().position.y,
			"%s diary clears the save chip and Start button" % locale,
		)
		_labels_at_least_12px(summary, "%s morning" % locale)
