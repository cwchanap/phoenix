extends GutTest

const LOCALES := ["en", "zh_TW", "ja"]
const SHOP_SCENE := "res://scenes/ui/shop_panel.tscn"
const SHIPPING_SCENE := "res://scenes/ui/shipping_panel.tscn"

func after_each() -> void:
	TranslationServer.set_locale("en")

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

func _counts(partial: Dictionary) -> Dictionary:
	var result := ItemRules.empty_sellable_counts()
	for key in partial:
		result[key] = partial[key]
	return result

func _shop_snapshot(money: int, seeds: Dictionary = {}, upgraded := false, day := 1) -> Dictionary:
	var session := GameSession.new()
	var state := session.state()
	SeasonFixture.on_day(state, day)
	state["money"] = money
	BagFixture.seeds(state, _counts(seeds))
	state["owned_tools"] = [&"efficient_can"] if upgraded else []
	assert_true(session.restore_state(state))
	return session.snapshot()

func _shipping_snapshot(
	harvested: Dictionary, day := 1, pending: Dictionary = {}, money := -1
) -> Dictionary:
	var session := GameSession.new()
	var state := session.state()
	state["day"] = day
	state["weather_history"] = []
	for _index in CalendarRules.day_of_month(day):
		state["weather_history"].append(&"sunny")
	if money >= 0:
		state["money"] = money
	BagFixture.harvested(state, _counts(harvested))
	state["pending_shipment"] = _counts(pending)
	assert_true(session.restore_state(state))
	return session.snapshot()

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

func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

func _card(panel: Control) -> Control:
	return panel.find_child("Card", true, false) as Control

func _row(panel: Control, index: int) -> Control:
	return panel.find_child("Row_%d" % index, true, false) as Control

func _row_part(row: Control, node_name: String) -> Control:
	return row.find_child(node_name, true, false) as Control

func _meta(row: Control) -> Control:
	return _row_part(row, "Meta")

func _meta_caption(row: Control) -> Label:
	var meta := _meta(row)
	if meta == null:
		return _row_part(row, "Caption") as Label
	return meta.get_node_or_null("Caption") as Label

func _meta_value(row: Control) -> Label:
	var meta := _meta(row)
	if meta == null:
		return null
	return meta.get_node_or_null("Value") as Label

func _font_size(control: Control) -> int:
	return control.get_theme_font_size("font_size")

func _font_color(label: Label) -> Color:
	return label.get_theme_color("font_color")

func test_shop_action_pill_names_quantity_and_total() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(15000, {&"turnip": 3}))
	await _settle()
	assert_eq(
		shop.selected_action_text(),
		"Buy 1 · ¥2,000",
		"pill names the exact purchase: quantity and total",
	)
	await _press("move_right")
	assert_eq(shop.selected_action_text(), "Buy 2 · ¥4,000")
	await _press("panel_max")
	assert_eq(shop.selected_quantity(), 7)
	assert_eq(shop.selected_action_text(), "Buy 7 · ¥14,000")
	await _press("move_left")
	await _press("move_left")
	assert_eq(shop.selected_action_text(), "Buy 5 · ¥10,000")

func test_shop_action_pill_at_zero_and_unaffordable() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(1500, {}))
	await _settle()
	assert_eq(shop.selected_quantity(), 0)
	assert_eq(shop.selected_action_text(), "Buy 0 · ¥0")
	assert_true(
		(shop.stepper_button(0, &"minus") as Button).disabled,
		"cannot step below zero",
	)
	assert_true(
		(shop.stepper_button(0, &"plus") as Button).disabled,
		"cannot afford one turnip at ¥1,500",
	)
	assert_true((shop.stepper_button(0, &"max") as Button).disabled)

func test_shipping_action_pill_names_quantity_and_total() -> void:
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shipping == null:
		return
	shipping.open_panel(
		_shipping_snapshot({&"turnip": 7, &"potato": 0, &"pumpkin": 2, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
	)
	await _settle()
	assert_eq(shipping.shown_items(), [&"turnip", &"pumpkin"], "only items in the bag get a row")
	assert_false(_row(shipping, GameRules.CropKind.POTATO).visible)
	assert_eq(shipping.selected_action_text(), "Ship 1 · ¥3,500")
	await _press("move_right")
	assert_eq(shipping.selected_action_text(), "Ship 2 · ¥7,000")
	await _press("panel_max")
	assert_eq(shipping.selected_quantity(), 7)
	assert_eq(shipping.selected_action_text(), "Ship 7 · ¥24,500")
	await _press("move_down")
	assert_eq(shipping.selected_item(), &"pumpkin", "W/S skip crops the bag lacks")
	assert_eq(shipping.selected_quantity(), 2)
	assert_eq(shipping.selected_action_text(), "Ship 2 · ¥28,000")
	await _press("move_down")
	assert_eq(shipping.selected_item(), &"turnip", "the list wraps")

func _assert_gradient_header_band(panel: Control) -> void:
	var card := _card(panel)
	assert_not_null(card, "card exists")
	if card == null:
		return
	var band := card.find_child("HeaderBand", true, false) as Control
	assert_not_null(band, "a full-width HeaderBand carries the header")
	if band == null:
		return
	var card_rect := card.get_global_rect()
	var band_rect := band.get_global_rect()
	assert_almost_eq(
		band_rect.size.x, card_rect.size.x, 4.0,
		"header band spans the full card width",
	)
	assert_almost_eq(
		band_rect.position.y, card_rect.position.y, 4.0,
		"header band sits flush against the card top",
	)
	assert_gt(band_rect.size.y, 90.0, "header band is a large band, not a row")
	var gradient := band.find_child("Gradient", true, false) as TextureRect
	assert_not_null(gradient, "the band renders a gradient texture")
	if gradient == null:
		return
	assert_not_null(
		gradient.texture, "the gradient TextureRect carries a baked texture"
	)
	if gradient.texture == null:
		return
	assert_true(
		gradient.texture is ImageTexture,
		"gradient is a baked rounded ImageTexture, not a clip mask",
	)
	var image := (gradient.texture as ImageTexture).get_image()
	assert_not_null(image)
	if image == null:
		return
	assert_almost_eq(
		image.get_pixel(0, 0).a, 0.0, 0.05,
		"top-left corner stays transparent (rounded)",
	)
	assert_almost_eq(
		image.get_pixel(image.get_width() - 1, 0).a, 0.0, 0.05,
		"top-right corner stays transparent (rounded)",
	)
	assert_gt(
		image.get_pixel(image.get_width() / 2, 0).a, 0.9,
		"top middle of the band is opaque gradient",
	)
	assert_gt(
		image.get_pixel(0, image.get_height() - 1).a, 0.9,
		"bottom edge is square, not rounded",
	)

func _assert_header_text_on_gradient(band: Control, title_name: String) -> void:
	var title := band.find_child(title_name, true, false) as Label
	assert_not_null(title)
	if title == null:
		return
	assert_eq(_font_color(title), UiStyle.CARD, "title reads white on gradient")
	assert_gte(_font_size(title), 30, "title is a large 30px+ header")
	var chip := band.find_child("IconChip", true, false) as Control
	assert_not_null(chip, "translucent icon chip sits in the band")
	if chip != null:
		assert_gte(chip.get_global_rect().size.x, 60.0, "icon chip ~64px")

func test_shop_header_is_a_large_gradient_band() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(15000, {&"turnip": 3}))
	await _settle()
	_assert_gradient_header_band(shop)
	var band := _card(shop).find_child("HeaderBand", true, false) as Control
	assert_not_null(band)
	if band == null:
		return
	_assert_header_text_on_gradient(band, "Title")
	var title := band.find_child("Title", true, false) as Label
	assert_not_null(title)
	if title == null:
		return
	assert_eq(title.text, "Seed shop", "localized seed shop title stays truthful")
	var sub := band.find_child("Sub", true, false) as Label
	assert_not_null(sub, "a subtitle line rides under the title")
	if sub != null:
		assert_eq(sub.text, "Seeds and tools", "subtitle describes real stock")
	assert_eq(shop.money_text(), "¥15,000")
	var money := band.find_child("Money", true, false) as Control
	assert_not_null(money, "the money chip rides in the header")
	if money != null:
		var value := money.find_child("Value", true, false) as Label
		assert_not_null(value)
		if value != null:
			assert_eq(value.text, "¥15,000", "money pill reads like the reference")

func test_shop_title_and_subtitle_render_translated_in_each_locale() -> void:
	var expected := {
		"en": ["Seed shop", "Seeds and tools"],
		"zh_TW": ["種子行", "種子與工具"],
		"ja": ["種屋", "種と道具"],
	}
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
		assert_not_null(shop)
		if shop == null:
			continue
		shop.open_panel(_shop_snapshot(15000, {&"turnip": 3}))
		await _settle()
		var band := _card(shop).find_child("HeaderBand", true, false) as Control
		assert_not_null(band)
		if band == null:
			continue
		var title := band.find_child("Title", true, false) as Label
		var sub := band.find_child("Sub", true, false) as Label
		assert_not_null(title)
		assert_not_null(sub)
		if title == null or sub == null:
			continue
		assert_eq(
			title.atr(title.text),
			expected[locale][0],
			"%s displays the translated shop title" % locale,
		)
		assert_eq(
			sub.text,
			expected[locale][1],
			"%s stores the translated shop subtitle" % locale,
		)
		assert_eq(
			sub.atr(sub.text),
			expected[locale][1],
			"%s displays the translated shop subtitle" % locale,
		)
		var rendered_size := title.get_minimum_size()
		shop.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		await _settle()
		assert_eq(
			title.atr(title.text),
			"Seed shop",
			"%s title falls back to source text with translation disabled" % locale,
		)
		if locale == "en":
			assert_eq(title.get_minimum_size(), rendered_size)
		else:
			assert_ne(
				title.get_minimum_size(),
				rendered_size,
				"%s shaped title differs from the English source" % locale,
			)
		shop.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT
		await _settle()
		assert_eq(
			title.atr(title.text),
			expected[locale][0],
			"%s title retranslates with the panel" % locale,
		)
		assert_eq(title.get_minimum_size(), rendered_size)

func test_shipping_header_is_a_large_gradient_band() -> void:
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shipping == null:
		return
	shipping.open_panel(
		_shipping_snapshot(
			{&"turnip": 7}, 1, {&"turnip": 4, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
		)
	)
	await _settle()
	_assert_gradient_header_band(shipping)
	var band := _card(shipping).find_child("HeaderBand", true, false) as Control
	assert_not_null(band)
	if band == null:
		return
	_assert_header_text_on_gradient(band, "Title")
	var title := band.find_child("Title", true, false) as Label
	assert_not_null(title)
	if title == null:
		return
	assert_eq(title.text, "Shipping bin")
	var sub := band.find_child("Sub", true, false) as Label
	assert_not_null(sub)
	if sub != null:
		assert_eq(
			sub.text, "Pays out tomorrow morning",
			"subtitle states the normal-day payout rule",
		)
	var pending := band.find_child("Value", true, false) as Label
	assert_not_null(pending, "the in-bin pill lives in the header")
	if pending != null:
		assert_eq(pending.text, "¥14,000", "4 turnips in the bin pend ¥14,000")

func test_shipping_title_translates_as_the_sentence_case_bin_label() -> void:
	var expected := {"en": "Shipping bin", "zh_TW": "出貨箱", "ja": "出荷箱"}
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
		if shipping == null:
			continue
		shipping.open_panel(
			_shipping_snapshot({&"turnip": 7}, 1, {&"turnip": 4})
		)
		await _settle()
		var title := _card(shipping).find_child("Title", true, false) as Label
		assert_not_null(title)
		if title == null:
			continue
		assert_eq(title.text, "Shipping bin")
		assert_eq(
			title.atr(title.text), expected[locale],
			"%s displays the translated shipping bin title" % locale,
		)
		shipping.hide()

## HPA-1271: the market day bin still pays out the next morning, and the
## warning says only shipped crops count in the month's report.
func test_shipping_subtitle_and_warning_are_truthful_on_the_market_day() -> void:
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shipping == null:
		return
	shipping.open_panel(
		_shipping_snapshot({&"turnip": 2}, 31)
	)
	await _settle()
	var band := _card(shipping).find_child("HeaderBand", true, false) as Control
	assert_not_null(band)
	if band == null:
		return
	var sub := band.find_child("Sub", true, false) as Label
	assert_not_null(sub)
	if sub != null:
		assert_eq(sub.text, "Pays out tomorrow morning")
	assert_true(shipping.market_warning_visible(), "the market day warning shows")
	assert_true(shipping.market_warning_text().contains("this month's report"))
	shipping.open_panel(_shipping_snapshot({&"turnip": 2}, 30))
	await _settle()
	assert_false(shipping.market_warning_visible(), "no warning the day before")

func test_commerce_cards_match_reference_width_and_rows() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shop == null or shipping == null:
		return
	shop.open_panel(_shop_snapshot(15000, {&"turnip": 3}))
	shipping.open_panel(
		_shipping_snapshot({&"turnip": 7, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
	)
	await _settle()
	for panel in [shop, shipping]:
		var card := _card(panel)
		assert_gte(
			card.size.x, 1040.0,
			"%s card is the reference 1040px wide" % panel.name,
		)
	for index in range(3):
		for panel in [shop, shipping]:
			var row := _row(panel, index)
			assert_not_null(row, "row %d exists" % index)
			if row == null:
				continue
			var tile := _row_part(row, "Tile")
			assert_not_null(tile)
			if tile != null:
				assert_gte(
					tile.get_global_rect().size.x, 76.0,
					"icon tile is the reference 76px",
				)
			var name_label := _row_part(row, "Name") as Label
			assert_not_null(name_label)
			if name_label != null:
				assert_gte(
					_font_size(name_label), 26,
					"row name is the reference 26px",
				)
			var meta_value := _meta_value(row)
			assert_not_null(meta_value)
			if meta_value != null:
				assert_gte(
					_font_size(meta_value), 28,
					"right column value is the reference 30px class",
				)

func test_selected_row_uses_reference_border_and_stepper_box() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(15000, {&"turnip": 3}))
	await _settle()
	var row := _row(shop, 0)
	var box := row.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(box)
	if box != null:
		assert_eq(box.bg_color, UiStyle.ACCENT_SOFT)
		assert_eq(box.border_color, UiStyle.ACCENT)
		assert_gte(
			box.get_border_width(SIDE_TOP), 3,
			"selected row carries the reference 3px accent border",
		)
	var quantity := _row_part(row, "Quantity") as PanelContainer
	assert_not_null(quantity)
	if quantity == null:
		return
	assert_gte(
		quantity.get_global_rect().size.x, 90.0,
		"quantity box is the reference 90px min width",
	)
	var qbox := quantity.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(qbox)
	if qbox != null:
		assert_eq(qbox.bg_color, UiStyle.CARD, "q box is white like the mockup")
		assert_eq(
			qbox.border_color, UiStyle.ACCENT,
			"selected q box is accent-bordered",
		)
		assert_gte(qbox.get_border_width(SIDE_LEFT), 2)
	var qtext := quantity.get_node_or_null("Value") as Label
	assert_not_null(qtext)
	if qtext != null:
		assert_eq(_font_color(qtext), UiStyle.ACCENT_DEEP)
		assert_gte(_font_size(qtext), 24, "q box text is the reference 28px class")

func test_shop_rows_list_price_nights_and_held() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(
		_shop_snapshot(15000, {&"turnip": 3, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
	)
	await _settle()
	assert_eq(
		shop.display_price_for_row(0),
		"2000",
		"display_price_for_row keeps its numeric contract",
	)
	assert_eq(shop.display_price_for_row(1), "3000")
	assert_eq(shop.display_price_for_row(2), "20000", "spring stocks two seeds, then the can")
	for entry in [
		[0, "¥2,000 each · 3 nights · 3 held"],
		[1, "¥3,000 each · 5 nights · 0 held"],
	]:
		var sub := _row_part(_row(shop, entry[0]), "Sub") as Label
		assert_not_null(sub)
		if sub != null:
			assert_eq(
				sub.text, entry[1],
				"sub line names price, nights and held like the reference",
			)
	var selected := _row(shop, 0)
	var selected_caption := _meta_caption(selected)
	var selected_value := _meta_value(selected)
	assert_not_null(selected_caption)
	assert_not_null(selected_value)
	if selected_caption != null and selected_value != null:
		assert_eq(selected_caption.text, "TOTAL")
		assert_eq(
			selected_value.text, "¥2,000",
			"selected row total carries the yen unit",
		)
	var idle := _row(shop, 1)
	var idle_caption := _meta_caption(idle)
	var idle_value := _meta_value(idle)
	assert_not_null(idle_caption)
	assert_not_null(idle_value)
	if idle_caption != null and idle_value != null:
		assert_eq(
			idle_caption.text, "EACH",
			"unselected rows show the unit price",
		)
		assert_eq(idle_value.text, "¥3,000")

## HPA-1272: the counter holds only the season's two town seeds and the can,
## and its header chip names the season.
func test_shop_stocks_only_the_seasons_seeds() -> void:
	var expected := {
		SeasonFixture.SPRING_START: ["Spring stock", &"turnip_seeds", &"potato_seeds"],
		SeasonFixture.SUMMER_START: ["Summer stock", &"tomato_seeds", &"corn_seeds"],
		SeasonFixture.AUTUMN_START: ["Autumn stock", &"pumpkin_seeds", &"sweet_potato_seeds"],
		SeasonFixture.WINTER_START: ["Winter stock", &"daikon_seeds", &"napa_cabbage_seeds"],
	}
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	for day in expected:
		var row: Array = expected[day]
		shop.open_panel(_shop_snapshot(50000, {}, false, day))
		await _settle()
		assert_eq(shop.season_stock_text(), row[0])
		assert_eq(shop.items(), [row[1], row[2], &"efficient_can"], row[0])
		assert_eq(shop.selected_kind(), CatalogRules.crop_for(row[1]), row[0])
		var card := _card(shop)
		assert_true(
			card.get_global_rect().encloses(_row(shop, 2).get_global_rect()),
			"%s: the can row stays on the card" % row[0],
		)

## Every sellable item in the bag, the twelve crops and the three crafted
## goods: six rows show at a time and W/S scrolls the selected one into view,
## inside the 1080p screen (HPA-1272, HPA-1274). The last row, the clay pot,
## ships the shown quantity at its own price.
func test_shipping_with_every_sellable_item_scrolls_six_rows_at_a_time() -> void:
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shipping == null:
		return
	var sellable := ItemRules.sellable_ids()
	assert_eq(sellable.size(), 15, "twelve crops and three goods")
	var session := GameSession.new()
	var state := session.state()
	state["day"] = CalendarRules.next_month_start(1) - 1
	state["weather_history"] = []
	for _index in CalendarRules.day_of_month(state["day"]):
		state["weather_history"].append(&"sunny")
	var bag := {}
	for index in sellable.size():
		bag[sellable[index]] = index + 1
	bag[&"turnip"] = 300
	state["money"] = 1000000
	state["bag"] = bag
	assert_true(session.restore_state(state))
	shipping.open_panel(session.snapshot())
	await _settle()
	assert_eq(shipping.shown_items(), sellable)
	assert_true(shipping.market_warning_visible(), "the market-day warning shows too")
	var card := _card(shipping)
	assert_true(
		Rect2(Vector2.ZERO, Vector2(UiSettings.WINDOW_SIZE)).encloses(card.get_global_rect()),
		"the card fits the 1080p screen",
	)
	var scroll := shipping.find_child("Scroll", true, false) as ScrollContainer
	assert_not_null(scroll)
	assert_almost_eq(
		scroll.size.y,
		float(ShippingPanel.VISIBLE_ROWS * ShippingPanel.ROW_HEIGHT + (ShippingPanel.VISIBLE_ROWS - 1) * ShippingPanel.ROW_GAP),
		1.0,
	)
	for _step in sellable.size() - 1:
		await _press("move_down")
	await _settle()
	assert_eq(shipping.selected_item(), &"clay_pot")
	var last := _row(shipping, sellable.size() - 1)
	assert_true(
		scroll.get_global_rect().grow(0.5).encloses(last.get_global_rect()),
		"the clay pot scrolled fully into view",
	)
	await _press("panel_max")
	await _settle()
	var held := int(bag[&"clay_pot"])
	assert_eq(shipping.selected_quantity(), held)
	var value := _meta_value(last)
	assert_not_null(value)
	if value != null:
		assert_eq(value.text, MoneyText.yen(held * ItemRules.sale_value(&"clay_pot")))
	var action := _action_button(shipping)
	if action == null:
		return
	watch_signals(shipping)
	await _click(action)
	assert_signal_emitted_with_parameters(shipping, "ship_requested", [&"clay_pot", held])
	assert_signal_emit_count(shipping, "ship_requested", 1)

	# HPA-955: the full card (market warning, all sellable rows, a
	# multi-stack selection and a ¥1,000,000 wallet) still fits in every
	# language, and its largest action fits its button.
	var expected_ship := {
		"en": "Ship 300 · ¥1,050,000",
		"zh_TW": "出貨 300 · ¥1,050,000",
		"ja": "出荷 300 · ¥1,050,000",
	}
	var viewport := Rect2(Vector2.ZERO, Vector2(UiSettings.WINDOW_SIZE))
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		shipping.open_panel(session.snapshot())
		await _settle()
		var where := "%s full ¥1,000,000 shipping card" % locale
		assert_eq(shipping.shown_items(), sellable, "%s: all sellable rows show" % locale)
		assert_true(shipping.market_warning_visible(), "%s: the market warning shows" % locale)
		await _press("panel_max")
		await _settle()
		assert_eq(shipping.selected_quantity(), 300, "%s: the multi-stack row at max" % locale)
		assert_eq(shipping.selected_action_text(), expected_ship[locale], where)
		_assert_action_text_fits(_action_button(shipping), where)
		var full_card := _card(shipping)
		assert_true(viewport.encloses(full_card.get_global_rect()), "%s: the card fits the viewport" % locale)
		var full_card_rect := full_card.get_global_rect().grow(0.5)
		var action_button := _action_button(shipping)
		_assert_action_text_fits(action_button, where)
		assert_true(
			full_card_rect.encloses(action_button.get_global_rect()),
			"%s: the action button fits the card" % locale,
		)
		var warning := shipping.find_child("Warning", true, false) as Control
		assert_true(warning.visible, "%s: the warning is visible" % locale)
		assert_true(
			full_card_rect.encloses(warning.get_global_rect()),
			"%s: the warning fits the card" % locale,
		)
		var full_scroll := shipping.find_child("Scroll", true, false) as ScrollContainer
		assert_true(full_card_rect.encloses(full_scroll.get_global_rect()), "%s: the scroll fits the card" % locale)
		var first_row := _row(shipping, 0)
		assert_true(
			full_scroll.get_global_rect().grow(0.5).encloses(first_row.get_global_rect()),
			"%s: the selected first row shows in the scroll" % locale,
		)
		var first_value := _meta_value(first_row)
		assert_not_null(first_value)
		if first_value != null:
			assert_eq(first_value.text, "¥1,050,000", "%s: the row value at max" % locale)
			_assert_text_fits_label(first_value, "%s first row value" % locale)
			assert_true(
				first_row.get_global_rect().grow(0.5).encloses(first_value.get_global_rect()),
				"%s: the row value fits its row" % locale,
			)
	TranslationServer.set_locale("en")

func test_shop_upgrade_row_matches_reference() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(15000))
	await _settle()
	for _i in range(2):
		await _press("move_down")
	assert_eq(shop.selected_row(), 2)
	assert_eq(
		shop.selected_action_text(), "Buy 1 · ¥20,000",
		"upgrade pill names the one-time purchase",
	)
	var row := _row(shop, 2)
	var sub := _row_part(row, "Sub") as Label
	if sub == null:
		sub = _row_part(row, "Note") as Label
	assert_not_null(sub)
	if sub != null:
		assert_eq(
			sub.text,
			"Watering costs 1 stamina instead of 2. One-time.",
		)
	var need := _row_part(row, "NeedChip") as Control
	assert_not_null(need, "an unaffordable upgrade names its price")
	if need != null:
		assert_true(need.is_visible_in_tree())
		var text := need.find_child("Text", true, false) as Label
		assert_not_null(text)
		if text != null:
			assert_eq(text.text, "Need ¥20,000")
	var meta_value := _meta_value(row)
	assert_not_null(meta_value)
	if meta_value != null:
		assert_eq(meta_value.text, "¥20,000", "upgrade row shows its price")
	assert_eq(
		shop.display_price_for_row(2),
		"20000",
		"display_price_for_row keeps its numeric contract on the upgrade row",
	)

func test_shop_upgrade_row_affordable_and_owned_states() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(25500))
	await _settle()
	var row := _row(shop, 2)
	var need := _row_part(row, "NeedChip") as Control
	assert_not_null(need, "NeedChip exists in the upgrade row")
	if need != null:
		assert_false(
			need.is_visible_in_tree(),
			"a funded upgrade hides the Need chip",
		)
	var owned_shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if owned_shop == null:
		return
	owned_shop.open_panel(_shop_snapshot(5500, {}, true))
	await _settle()
	for _i in range(2):
		await _press("move_down")
	assert_eq(owned_shop.selected_action_text(), "OWNED")

func test_unaffordable_and_empty_rows_dim_like_the_reference() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shop == null or shipping == null:
		return
	shop.open_panel(_shop_snapshot(1500))
	shipping.open_panel(
		_shipping_snapshot({&"turnip": 7, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
	)
	await _settle()
	var seed_row := _row(shop, 0)
	assert_lt(
		seed_row.modulate.a, 1.0,
		"a seed row the wallet cannot afford dims like .item.off",
	)
	var empty_row := _row(shipping, 1)
	assert_lt(
		empty_row.modulate.a, 1.0,
		"an empty shipping row dims like .item.off",
	)

func test_off_rows_fade_pale_like_the_reference_not_dark_tint() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shop == null or shipping == null:
		return
	shop.open_panel(_shop_snapshot(1500))
	shipping.open_panel(
		_shipping_snapshot({&"turnip": 7, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
	)
	await _settle()
	for entry in [
		[_row(shop, 0), "unaffordable seed row"],
		[_row(shop, 2), "unaffordable upgrade row"],
	]:
		var row: Control = entry[0]
		var tag: String = entry[1]
		assert_not_null(row, tag)
		if row == null:
			continue
		assert_almost_eq(
			row.modulate.a, 0.45, 0.06,
			"%s fades to the reference .item.off translucency" % tag,
		)
		for channel in [row.modulate.r, row.modulate.g, row.modulate.b]:
			assert_gte(
				channel, 0.9,
				"%s stays a pale multiply, not a dark tint" % tag,
			)
	var need := _row_part(_row(shop, 2), "NeedChip") as Control
	assert_not_null(need, "the off upgrade row still names its price")
	if need != null:
		assert_true(need.is_visible_in_tree())

func _footer_hint_labels(footer: Control) -> Array[Label]:
	var result: Array[Label] = []
	for node in footer.find_children("*", "Label", true, false):
		result.append(node as Label)
	return result

func _assert_footer_matches_reference(panel: Control, max_hint: String) -> void:
	var card := _card(panel)
	var bar := card.find_child("FooterBar", true, false) as Control
	assert_not_null(bar, "a FooterBar anchors the card bottom")
	if bar == null:
		return
	var bar_box := bar.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(bar_box)
	if bar_box != null:
		assert_gte(
			bar_box.get_border_width(SIDE_TOP), 1,
			"the footer carries the reference top hairline",
		)
	var footer := bar.find_child("Footer", true, false) as Control
	assert_not_null(footer)
	if footer == null:
		return
	var captions: Array[String] = []
	for hint in _footer_hint_labels(footer):
		captions.append(hint.text)
	assert_true(
		captions.has(max_hint),
		"footer names the M %s shortcut" % max_hint,
	)
	assert_true(captions.has("leave"))
	var keys: Array[String] = []
	for node in footer.find_children("*", "Label", true, false):
		var label := node as Label
		if label.name == "Key":
			keys.append(label.text)
	assert_true(keys.has("M"), "an M keycap sits in the footer")
	var smallest_hint := 999
	for hint in _footer_hint_labels(footer):
		if hint.name == "Key":
			continue
		smallest_hint = mini(smallest_hint, _font_size(hint))
	assert_gte(smallest_hint, 16, "footer hints are a readable 16px+")
	var action := footer.find_child("Action", true, false) as Control
	assert_not_null(action, "the gradient action pill exists")
	if action == null:
		return
	var enter: Node = null
	for node in action.find_children("*", "Label", true, false):
		if (node as Label).text == "Enter":
			enter = node
	assert_not_null(
		enter, "the Enter keycap rides inside the gradient pill",
	)
	var text := action.find_child("Text", true, false) as Label
	assert_not_null(text)
	if text != null:
		assert_gte(_font_size(text), 20, "action text is a readable 20px+")

func test_shop_footer_matches_reference() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(15000))
	await _settle()
	_assert_footer_matches_reference(shop, "max")

func test_shipping_footer_matches_reference() -> void:
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shipping == null:
		return
	shipping.open_panel(_shipping_snapshot({&"turnip": 7}))
	await _settle()
	_assert_footer_matches_reference(shipping, "all")

func _assert_descendants_inside_card(panel: Control, context: String) -> void:
	var card := _card(panel)
	var card_rect := card.get_global_rect()
	var checked := 0
	for node in card.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		if not control.get_global_rect().has_area():
			continue
		checked += 1
		assert_true(
			card_rect.grow(2.0).encloses(control.get_global_rect()),
			"%s escapes the card at %s" % [control.get_path(), context],
		)
	assert_gt(checked, 0, "rect containment checked real descendants")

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

func _assert_action_text_fits(action: Button, context: String) -> void:
	assert_not_null(action, "%s: action button exists" % context)
	if action == null:
		return
	var text := action.find_child("Text", true, false) as Label
	assert_not_null(text, "%s: action text exists" % context)
	if text == null:
		return
	_assert_text_fits_label(text, "%s action text" % context)
	assert_true(
		action.get_global_rect().grow(0.5).encloses(text.get_global_rect()),
		"%s: action text %s fits its button" % [context, text.text],
	)

func test_commerce_cards_stay_contained_in_all_locales() -> void:
	var viewport := Rect2(Vector2.ZERO, Vector2(UiSettings.WINDOW_SIZE))
	var expected_buy := {
		"en": "Buy 500 · ¥1,000,000",
		"zh_TW": "購買 500 · ¥1,000,000",
		"ja": "買う 500 · ¥1,000,000",
	}
	var expected_ship := {
		"en": "Ship 300 · ¥1,050,000",
		"zh_TW": "出貨 300 · ¥1,050,000",
		"ja": "出荷 300 · ¥1,050,000",
	}
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
		var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
		if shop == null or shipping == null:
			return
		shop.open_panel(_shop_snapshot(15000, {&"turnip": 3}))
		shipping.open_panel(
			_shipping_snapshot(
				{&"turnip": 7, &"potato": 2, &"pumpkin": 1, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}, 31
			)
		)
		await _settle()
		_assert_descendants_inside_card(shop, "%s shop" % locale)
		_assert_descendants_inside_card(shipping, "%s shipping" % locale)

		# HPA-955: a ¥1,000,000 wallet fills the largest affordable action.
		shipping.visible = false
		shop.open_panel(_shop_snapshot(1000000, {&"turnip": 3}))
		await _settle()
		await _press("panel_max")
		await _settle()
		assert_eq(
			shop.selected_action_text(), expected_buy[locale],
			"%s: the largest Turnip purchase names its total" % locale,
		)
		var buy_action := _action_button(shop)
		_assert_action_text_fits(buy_action, "%s shop" % locale)
		assert_true(
			viewport.encloses(_card(shop).get_global_rect()),
			"%s: the shop card fits the viewport" % locale,
		)
		_assert_descendants_inside_card(shop, "%s ¥1,000,000 shop" % locale)

		# Shipping uses the same wallet, with a multi-stack row at max.
		shop.visible = false
		shipping.visible = true
		shipping.open_panel(
			_shipping_snapshot(
				{&"turnip": 300}, 1, {&"turnip": 300}, 1000000
			)
		)
		await _settle()
		await _press("panel_max")
		await _settle()
		assert_eq(
			shipping.selected_action_text(), expected_ship[locale],
			"%s: the multi-stack shipment names its total" % locale,
		)
		var ship_action := _action_button(shipping)
		_assert_action_text_fits(ship_action, "%s shipping" % locale)
		var pending := shipping.find_child("Pending", true, false) as Control
		assert_not_null(pending, "%s: the pending bin pill exists" % locale)
		if pending != null:
			var amount := pending.find_child("Value", true, false) as Label
			assert_not_null(amount)
			if amount != null:
				assert_eq(amount.text, "¥1,050,000", "%s: pending bin payout" % locale)
				_assert_text_fits_label(amount, "%s pending payout" % locale)
				assert_true(
					pending.get_global_rect().grow(0.5).encloses(amount.get_global_rect()),
					"%s: pending payout fits its pill" % locale,
				)
		var row := _row(shipping, 0)
		var row_value := _meta_value(row)
		assert_not_null(row_value)
		if row_value != null:
			assert_eq(row_value.text, "¥1,050,000", "%s: row value at max" % locale)
			_assert_text_fits_label(row_value, "%s shipping row value" % locale)
			assert_true(
				row.get_global_rect().grow(0.5).encloses(row_value.get_global_rect()),
				"%s: row value fits its card" % locale,
			)
		assert_true(
			viewport.encloses(_card(shipping).get_global_rect()),
			"%s: the shipping card fits the viewport" % locale,
		)
		_assert_descendants_inside_card(shipping, "%s ¥1,000,000 shipping" % locale)

func test_action_pills_translate_in_all_locales() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
		var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
		if shop == null or shipping == null:
			return
		shop.open_panel(_shop_snapshot(15000))
		shipping.open_panel(_shipping_snapshot({&"turnip": 7}))
		await _settle()
		var buy_text := shop.selected_action_text()
		var ship_text := shipping.selected_action_text()
		match locale:
			"en":
				assert_eq(buy_text, "Buy 1 · ¥2,000")
				assert_eq(ship_text, "Ship 1 · ¥3,500")
			"zh_TW":
				assert_eq(buy_text, "購買 1 · ¥2,000")
				assert_eq(ship_text, "出貨 1 · ¥3,500")
			"ja":
				assert_eq(buy_text, "買う 1 · ¥2,000")
				assert_eq(ship_text, "出荷 1 · ¥3,500")
		var band := _card(shop).find_child("HeaderBand", true, false) as Control
		if band == null:
			continue
		var sub := band.find_child("Sub", true, false) as Label
		if sub != null and locale != "en":
			assert_ne(
				sub.text, "Seeds and tools",
				"%s subtitle is localized, not English fallback" % locale,
			)

func _action_button(panel: Control) -> Button:
	var action := _card(panel).find_child("Action", true, false) as Button
	assert_not_null(action, "the painted action pill is a native Button")
	return action

func test_shop_action_pill_is_a_native_button_over_the_painted_pill() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(15000, {&"turnip": 3}))
	await _settle()
	var action := _action_button(shop)
	if action == null:
		return
	var pill := action.find_child("Pill", true, false) as Control
	assert_not_null(pill, "the gradient pill paints inside the button")
	var text := action.find_child("Text", true, false) as Label
	assert_not_null(text, "the quantity/total label still renders")
	var enter := action.find_child("Enter", true, false) as Control
	assert_not_null(enter, "the Enter keycap still renders")
	if pill == null or text == null:
		return
	assert_almost_eq(
		action.get_global_rect().size.x,
		pill.get_global_rect().size.x,
		1.0,
		"the hitbox spans the whole painted pill",
	)
	assert_almost_eq(
		action.get_global_rect().size.y,
		pill.get_global_rect().size.y,
		1.0,
		"the hitbox is as tall as the painted pill",
	)

func test_shop_action_button_click_buys_the_shown_quantity() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(15000, {&"turnip": 3}))
	await _settle()
	var action := _action_button(shop)
	if action == null:
		return
	watch_signals(shop)
	await _click(action)
	assert_signal_emitted_with_parameters(
		shop,
		"buy_requested",
		[GameRules.CropKind.TURNIP, 1],
	)
	assert_signal_emit_count(shop, "buy_requested", 1)
	await _press("move_right")
	await _press("move_right")
	await _click(action)
	assert_signal_emitted_with_parameters(
		shop,
		"buy_requested",
		[GameRules.CropKind.TURNIP, 3],
	)
	assert_signal_emit_count(shop, "buy_requested", 2)

func test_shipping_action_button_click_deposits_the_shown_quantity() -> void:
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shipping == null:
		return
	shipping.open_panel(
		_shipping_snapshot({&"turnip": 7, &"potato": 2, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
	)
	await _settle()
	var action := _action_button(shipping)
	if action == null:
		return
	watch_signals(shipping)
	await _press("panel_max")
	await _click(action)
	assert_signal_emitted_with_parameters(
		shipping,
		"ship_requested",
		[&"turnip", 7],
	)
	assert_signal_emit_count(shipping, "ship_requested", 1)
	await _press("move_down")
	await _press("panel_max")
	await _click(action)
	assert_signal_emitted_with_parameters(
		shipping,
		"ship_requested",
		[&"potato", 2],
	)

func test_shop_action_button_release_outside_cancels() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(15000, {&"turnip": 3}))
	await _settle()
	var action := _action_button(shop)
	if action == null:
		return
	watch_signals(shop)
	await _press_and_release_outside(action)
	assert_signal_not_emitted(shop, "buy_requested")
	await _click(action)
	assert_signal_emitted(shop, "buy_requested")

func test_shipping_action_button_release_outside_cancels() -> void:
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shipping == null:
		return
	shipping.open_panel(_shipping_snapshot({&"turnip": 7}))
	await _settle()
	var action := _action_button(shipping)
	if action == null:
		return
	watch_signals(shipping)
	await _press_and_release_outside(action)
	assert_signal_not_emitted(shipping, "ship_requested")
	await _click(action)
	assert_signal_emitted(shipping, "ship_requested")

func test_shop_action_button_click_outside_does_not_buy() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(15000, {&"turnip": 3}))
	await _settle()
	var action := _action_button(shop)
	if action == null:
		return
	watch_signals(shop)
	var rect := action.get_global_rect()
	await _click_at(rect.position + Vector2(-6.0, rect.size.y * 0.5))
	assert_signal_not_emitted(shop, "buy_requested")
	await _click_at(rect.position + Vector2(6.0, rect.size.y * 0.5))
	assert_signal_emitted(shop, "buy_requested")
	await _click_at(
		Vector2(rect.end.x - 6.0, rect.position.y + 4.0)
	)
	assert_signal_emit_count(shop, "buy_requested", 2)

func test_shop_action_button_zero_quantity_stays_inert() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(1500))
	await _settle()
	assert_eq(shop.selected_quantity(), 0)
	var action := _action_button(shop)
	if action == null:
		return
	assert_true(action.disabled, "a zero-quantity buy cannot be committed")
	watch_signals(shop)
	await _click(action)
	assert_signal_not_emitted(shop, "buy_requested")
	await _press("ui_accept")
	assert_signal_not_emitted(
		shop, "buy_requested", "Enter never emits a zero-quantity buy"
	)

func test_shipping_action_button_zero_quantity_stays_inert() -> void:
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shipping == null:
		return
	shipping.open_panel(
		_shipping_snapshot({&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
	)
	await _settle()
	assert_eq(shipping.selected_quantity(), 0)
	var action := _action_button(shipping)
	if action == null:
		return
	assert_true(action.disabled, "a zero-quantity deposit cannot be committed")
	watch_signals(shipping)
	await _click(action)
	assert_signal_not_emitted(shipping, "ship_requested")
	await _press("ui_accept")
	assert_signal_not_emitted(
		shipping, "ship_requested", "Enter never emits a zero-quantity deposit"
	)

func test_shop_action_button_upgrade_click_emits_upgrade() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(25500))
	await _settle()
	for _i in range(2):
		await _press("move_down")
	assert_eq(shop.selected_row(), 2)
	var action := _action_button(shop)
	if action == null:
		return
	watch_signals(shop)
	await _click(action)
	assert_signal_emitted(shop, "tool_requested")
	assert_signal_emit_count(shop, "tool_requested", 1)
	assert_signal_not_emitted(shop, "buy_requested")

func test_shop_action_button_owned_upgrade_click_emits_nothing() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(5500, {}, true))
	await _settle()
	for _i in range(2):
		await _press("move_down")
	assert_eq(shop.selected_action_text(), "OWNED")
	var action := _action_button(shop)
	if action == null:
		return
	watch_signals(shop)
	await _click(action)
	assert_signal_not_emitted(shop, "tool_requested")
	assert_signal_not_emitted(shop, "buy_requested")

func test_action_buttons_do_nothing_while_the_panel_is_hidden() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shop == null or shipping == null:
		return
	shop.open_panel(_shop_snapshot(15000))
	shipping.open_panel(_shipping_snapshot({&"turnip": 7}))
	await _settle()
	var shop_action := _action_button(shop)
	var shipping_action := _action_button(shipping)
	if shop_action == null or shipping_action == null:
		return
	var shop_center := shop_action.get_global_rect().get_center()
	var ship_center := shipping_action.get_global_rect().get_center()
	watch_signals(shop)
	watch_signals(shipping)
	shop.visible = false
	shipping.visible = false
	await _settle()
	await _click_at(shop_center)
	assert_signal_not_emitted(shop, "buy_requested")
	await _click_at(ship_center)
	assert_signal_not_emitted(shipping, "ship_requested")
	await _press("ui_accept")
	assert_signal_not_emitted(shop, "buy_requested")
	assert_signal_not_emitted(shipping, "ship_requested")

func test_shop_enter_activates_the_focused_button_exactly_once() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(15000, {&"turnip": 3}))
	await _settle()
	var action := _action_button(shop)
	if action == null:
		return
	watch_signals(shop)
	await _click(action)
	assert_signal_emit_count(shop, "buy_requested", 1)
	assert_eq(
		get_viewport().gui_get_focus_owner(),
		action,
		"the click gives the native button focus",
	)
	await _press("ui_accept")
	assert_signal_emit_count(
		shop,
		"buy_requested",
		2,
		"Enter on the focused button dispatches once, not through both paths",
	)
	action.release_focus()
	await _settle()
	await _press("ui_accept")
	assert_signal_emit_count(
		shop,
		"buy_requested",
		3,
		"unfocused Enter still dispatches once through the panel path",
	)

func test_shipping_enter_activates_the_focused_button_exactly_once() -> void:
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shipping == null:
		return
	shipping.open_panel(_shipping_snapshot({&"turnip": 7}))
	await _settle()
	var action := _action_button(shipping)
	if action == null:
		return
	watch_signals(shipping)
	await _click(action)
	assert_signal_emit_count(shipping, "ship_requested", 1)
	assert_eq(get_viewport().gui_get_focus_owner(), action)
	await _press("ui_accept")
	assert_signal_emit_count(
		shipping,
		"ship_requested",
		2,
		"Enter on the focused button dispatches once, not through both paths",
	)

func test_shop_disabled_steppers_ignore_clicks() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(1500))
	await _settle()
	var minus := shop.stepper_button(0, &"minus")
	var plus := shop.stepper_button(0, &"plus")
	var max_button := shop.stepper_button(0, &"max")
	assert_true(minus.disabled)
	assert_true(plus.disabled)
	assert_true(max_button.disabled)
	await _click(minus)
	await _click(plus)
	await _click(max_button)
	assert_eq(
		shop.selected_quantity(),
		0,
		"disabled steppers keep their native no-op semantics",
	)

func test_action_button_click_works_in_all_locales() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		for size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
			var context := "%s %s" % [size, locale]
			var shop := _spawn_panel_at(SHOP_SCENE, size) as ShopPanel
			if shop == null:
				return
			shop.open_panel(_shop_snapshot(15000, {&"turnip": 3}))
			await _settle()
			assert_eq(
				get_window().size, size,
				"%s: the test runs on the requested native window" % context,
			)
			var shop_action := _action_button(shop)
			if shop_action == null:
				return
			watch_signals(shop)
			await _click_at(
				_window_point(shop_action.get_global_rect().get_center())
			)
			assert_signal_emitted(shop, "buy_requested", "%s shop click" % context)
			shop.visible = false
			var shipping := _spawn_panel_at(SHIPPING_SCENE, size) as ShippingPanel
			if shipping == null:
				return
			shipping.open_panel(_shipping_snapshot({&"turnip": 7}))
			await _settle()
			var shipping_action := _action_button(shipping)
			if shipping_action == null:
				return
			watch_signals(shipping)
			await _click_at(
				_window_point(shipping_action.get_global_rect().get_center())
			)
			assert_signal_emitted(
				shipping, "ship_requested", "%s shipping click" % context
			)
			shipping.visible = false
			await _settle()
	get_window().size = UiSettings.WINDOW_SIZE

func test_action_button_edges_cancel_and_enter_at_both_sizes() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		for size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
			var context := "%s %s" % [size, locale]
			var shop := _spawn_panel_at(SHOP_SCENE, size) as ShopPanel
			if shop == null:
				return
			shop.open_panel(_shop_snapshot(15000, {&"turnip": 3}))
			await _settle()
			assert_eq(
				get_window().size, size,
				"%s: the test runs on the requested native window" % context,
			)
			var expected := 0.5 if size == UiSettings.MIN_WINDOW_SIZE else 1.0
			assert_almost_eq(
				get_window().get_final_transform().x.x, expected, 0.01,
				"%s: the canvas transform scales to the native window" % context,
			)
			var action := _action_button(shop)
			if action == null:
				return
			var rect := action.get_global_rect()
			var mid := rect.size.y * 0.5
			watch_signals(shop)
			await _click_at(
				_window_point(rect.position + Vector2(4, mid))
			)
			assert_signal_emitted_with_parameters(
				shop, "buy_requested", [GameRules.CropKind.TURNIP, 1]
			)
			await _click_at(
				_window_point(rect.end - Vector2(4, mid))
			)
			assert_signal_emit_count(
				shop, "buy_requested", 2,
				"%s: both painted edges dispatch the request" % context,
			)
			await _press_at_release_outside_at(
				_window_point(rect.get_center())
			)
			assert_signal_emit_count(
				shop, "buy_requested", 2,
				"%s: release outside cancels" % context,
			)
			await _press_outside_release_at(
				_window_point(rect.get_center())
			)
			assert_signal_emit_count(
				shop, "buy_requested", 2,
				"%s: a press starting outside never arms the button" % context,
			)
			assert_eq(
				get_viewport().gui_get_focus_owner(), action,
				"%s: the edge clicks focused the native button" % context,
			)
			await _press("ui_accept")
			assert_signal_emit_count(
				shop, "buy_requested", 3,
				"%s: focused Enter dispatches exactly once" % context,
			)
			action.release_focus()
			await _settle()
			await _press("ui_accept")
			assert_signal_emit_count(
				shop, "buy_requested", 4,
				"%s: unfocused Enter dispatches once via the panel" % context,
			)
			shop.visible = false
			await _settle()
	get_window().size = UiSettings.WINDOW_SIZE

func test_shipping_action_button_edges_and_cancel_at_both_sizes() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		for size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
			var context := "%s %s" % [size, locale]
			var shipping := _spawn_panel_at(SHIPPING_SCENE, size) as ShippingPanel
			if shipping == null:
				return
			shipping.open_panel(_shipping_snapshot({&"turnip": 7}))
			await _settle()
			assert_eq(
				get_window().size, size,
				"%s: the test runs on the requested native window" % context,
			)
			var action := _action_button(shipping)
			if action == null:
				return
			var rect := action.get_global_rect()
			var mid := rect.size.y * 0.5
			watch_signals(shipping)
			await _click_at(
				_window_point(rect.position + Vector2(4, mid))
			)
			assert_signal_emitted_with_parameters(
				shipping, "ship_requested", [&"turnip", 1]
			)
			await _click_at(
				_window_point(rect.end - Vector2(4, mid))
			)
			assert_signal_emit_count(
				shipping, "ship_requested", 2,
				"%s: both painted edges dispatch the request" % context,
			)
			await _press_at_release_outside_at(
				_window_point(rect.get_center())
			)
			assert_signal_emit_count(
				shipping, "ship_requested", 2,
				"%s: release outside cancels" % context,
			)
			await _press_outside_release_at(
				_window_point(rect.get_center())
			)
			assert_signal_emit_count(
				shipping, "ship_requested", 2,
				"%s: a press starting outside never arms the button" % context,
			)
			assert_eq(
				get_viewport().gui_get_focus_owner(), action,
				"%s: the edge clicks focused the native button" % context,
			)
			await _press("ui_accept")
			assert_signal_emit_count(
				shipping, "ship_requested", 3,
				"%s: focused Enter dispatches exactly once" % context,
			)
			action.release_focus()
			await _settle()
			await _press("ui_accept")
			assert_signal_emit_count(
				shipping, "ship_requested", 4,
				"%s: unfocused Enter dispatches once via the panel" % context,
			)
			shipping.visible = false
			await _settle()
	get_window().size = UiSettings.WINDOW_SIZE

func test_freeing_a_commerce_panel_before_first_frame_skips_deferred_pill_sync() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.free()
	await _settle()
	pass_test("the deferred pill hitbox sync skipped its freed captures")

func _tile(row: Control) -> Control:
	return _row_part(row, "Tile")

func test_shop_row_click_selects_the_clicked_crop() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(25500, {&"turnip": 3}))
	await _settle()
	watch_signals(shop)
	var potato := _row(shop, 1)
	assert_not_null(potato, "the potato row exists")
	if potato == null:
		return
	await _click(_tile(potato))
	assert_eq(shop.selected_row(), 1, "the click selects the potato row")
	assert_eq(shop.selected_kind(), GameRules.CropKind.POTATO)
	assert_eq(
		shop.selected_action_text(), "Buy 1 · ¥3,000",
		"the action pill follows the clicked crop",
	)
	var action := _action_button(shop)
	if action == null:
		return
	await _click(action)
	assert_signal_emitted_with_parameters(
		shop, "buy_requested", [GameRules.CropKind.POTATO, 1]
	)
	assert_signal_emit_count(shop, "buy_requested", 1)

func test_shop_upgrade_row_click_selects_the_efficient_can() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	if shop == null:
		return
	shop.open_panel(_shop_snapshot(25500))
	await _settle()
	watch_signals(shop)
	var upgrade := _row(shop, shop.row_for(&"efficient_can"))
	assert_not_null(upgrade, "the upgrade row exists")
	if upgrade == null:
		return
	await _click(_tile(upgrade))
	assert_eq(
		shop.selected_row(), shop.row_for(&"efficient_can"),
		"the click selects the Efficient Can row",
	)
	assert_eq(
		shop.selected_action_text(), "Buy 1 · ¥20,000",
		"the action pill paints the one-time can purchase",
	)
	var action := _action_button(shop)
	if action == null:
		return
	await _click(action)
	assert_signal_emitted(shop, "tool_requested")
	assert_signal_emit_count(shop, "tool_requested", 1)
	assert_signal_not_emitted(shop, "buy_requested")

func test_shipping_row_click_selects_the_clicked_crop() -> void:
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shipping == null:
		return
	shipping.open_panel(
		_shipping_snapshot({&"turnip": 7, &"potato": 2, &"pumpkin": 1, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
	)
	await _settle()
	watch_signals(shipping)
	var potato := _row(shipping, 1)
	assert_not_null(potato, "the potato row exists")
	if potato == null:
		return
	await _click(_tile(potato))
	assert_eq(shipping.selected_item(), &"potato")
	assert_eq(
		shipping.selected_action_text(), "Ship 1 · ¥7,500",
		"the action pill follows the clicked crop",
	)
	var action := _action_button(shipping)
	if action == null:
		return
	await _click(action)
	assert_signal_emitted_with_parameters(
		shipping, "ship_requested", [&"potato", 1]
	)
	assert_signal_emit_count(shipping, "ship_requested", 1)

func test_commerce_row_clicks_do_nothing_while_the_panels_are_hidden() -> void:
	var shop := _spawn_panel(SHOP_SCENE) as ShopPanel
	var shipping := _spawn_panel(SHIPPING_SCENE) as ShippingPanel
	if shop == null or shipping == null:
		return
	shop.open_panel(_shop_snapshot(25500))
	shipping.open_panel(_shipping_snapshot({&"turnip": 7, &"potato": 2}))
	await _settle()
	var shop_tile := _tile(_row(shop, 2))
	var shipping_tile := _tile(_row(shipping, 1))
	if shop_tile == null or shipping_tile == null:
		return
	var shop_center := shop_tile.get_global_rect().get_center()
	var shipping_center := shipping_tile.get_global_rect().get_center()
	shop.visible = false
	shipping.visible = false
	await _settle()
	await _click_at(shop_center)
	assert_eq(
		shop.selected_kind(), GameRules.CropKind.TURNIP,
		"a hidden shop row cannot be clicked",
	)
	await _click_at(shipping_center)
	assert_eq(
		shipping.selected_item(), &"turnip",
		"a hidden shipping row cannot be clicked",
	)

func _dry_crop_snapshot(dry: int, watered: int, weather := &"sunny") -> Dictionary:
	var session := GameSession.new()
	var state := session.state()
	SeasonFixture.on_day(state, 1)
	state["weather"] = weather
	state["weather_history"] = [weather]
	for index in dry + watered:
		var tile: Dictionary = state["farm"][index]
		tile["tilled"] = true
		tile["crop"] = {
			"kind": &"turnip", "growth": 0, "dry_nights": 0, "watered_today": index >= dry,
		}
	assert_true(session.restore_state(state))
	return session.snapshot()

## HPA-992: the market card warns, in its own row, about crops still dry when
## the day ends on the spot. Enter still opens the market either way.
func test_market_card_counts_the_crops_that_still_need_water() -> void:
	var panel := _spawn_panel("res://scenes/ui/market_confirm_panel.tscn") as MarketConfirmPanel
	var row := panel.find_child("DryCropWarning", true, false) as Control
	var lead := row.find_child("Lead", true, false) as Label
	panel.present(_dry_crop_snapshot(4, 2))
	assert_true(row.visible)
	assert_eq(lead.text, "4 crops on the farm still need water today.")
	assert_eq((row.find_child("Tail", true, false) as Label).text, "They dry out if the day ends now.")
	panel.present(_dry_crop_snapshot(1, 0))
	assert_eq(lead.text, "1 crop on the farm still needs water today.")
	assert_eq((row.find_child("Tail", true, false) as Label).text, "It dries out if the day ends now.")
	# The bag warning stays as it was, above it.
	assert_true(panel.find_child("Warning", true, false).visible)

func test_market_card_hides_the_dry_crop_row_when_nothing_is_dry() -> void:
	var panel := _spawn_panel("res://scenes/ui/market_confirm_panel.tscn") as MarketConfirmPanel
	var row := panel.find_child("DryCropWarning", true, false) as Control
	panel.present(_dry_crop_snapshot(0, 0))
	assert_false(row.visible, "nothing planted")
	panel.present(_dry_crop_snapshot(0, 3))
	assert_false(row.visible, "every crop watered")
	panel.present(_dry_crop_snapshot(3, 0, &"rainy"))
	assert_false(row.visible, "the rain waters the crops")
	panel.present(_dry_crop_snapshot(2, 0))
	assert_true(row.visible, "back to dry crops on a sunny day")

func test_market_card_dry_crop_row_translates() -> void:
	var panel := _spawn_panel("res://scenes/ui/market_confirm_panel.tscn") as MarketConfirmPanel
	var lead := panel.find_child("Lead", true, false) as Label
	var tail := panel.find_child("Tail", true, false) as Label
	var expected := {
		"zh_TW": ["農場上還有 4 株作物今天需要澆水。", "若現在就結束今天，它們會缺水。"],
		"ja": ["畑にまだ今日の水やりが必要な作物が 4 株あります。", "このまま一日を終えると乾いてしまいます。"],
	}
	var expected_one := {
		"zh_TW": ["農場上還有 1 株作物今天需要澆水。", "若現在就結束今天，它會缺水。"],
		"ja": ["畑にまだ今日の水やりが必要な作物が 1 株あります。", "このまま一日を終えると乾いてしまいます。"],
	}
	for locale in LOCALES.slice(1):
		TranslationServer.set_locale(locale)
		panel.present(_dry_crop_snapshot(4, 0))
		assert_eq(lead.text, expected[locale][0], "%s lead" % locale)
		# Plain text assigned to a Label translates when it draws.
		assert_eq(tail.atr(tail.text), expected[locale][1], "%s tail" % locale)
		# The singular rows are their own CSV keys, so a missing one shows here.
		panel.present(_dry_crop_snapshot(1, 0))
		assert_eq(lead.text, expected_one[locale][0], "%s singular lead" % locale)
		assert_eq(tail.atr(tail.text), expected_one[locale][1], "%s singular tail" % locale)
