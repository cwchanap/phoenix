extends GutTest

const LOCALES := ["en", "zh_TW", "ja"]

func after_each() -> void:
	TranslationServer.set_locale("en")

func _spawn_panel(scene: String) -> Control:
	get_window().size = UiSettings.WINDOW_SIZE
	var panel := (load(scene) as PackedScene).instantiate() as Control
	assert_not_null(panel)
	if panel == null:
		return null
	var top := CanvasLayer.new()
	top.layer = 128
	add_child_autoqfree(top)
	top.add_child(panel)
	panel.visible = true
	return panel

func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

func _stylebox(control: Control) -> StyleBoxFlat:
	return control.get_theme_stylebox("panel") as StyleBoxFlat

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

func _dialogue_snapshot() -> Dictionary:
	var snapshot := GameSession.new().snapshot()
	snapshot["harvested"] = {&"turnip": 7, &"potato": 2, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
	var relationship: Dictionary = snapshot["relationships"][&"shopkeeper"]
	relationship["points"] = 13
	relationship["level"] = VillagerRules.relationship_key(
		VillagerRules.relationship_level(13)
	)
	return snapshot

func _present_dialogue(result: Dictionary, snapshot: Dictionary) -> DialoguePanel:
	var panel := _spawn_panel("res://scenes/ui/dialogue_panel.tscn") as DialoguePanel
	if panel == null:
		return null
	panel.present(VillagerRules.VillagerId.SHOPKEEPER, result, snapshot)
	return panel

func _dialogue() -> DialoguePanel:
	return _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": [
				"You stopped asking which seeds are best. Now you ask which are right.",
			],
			"points_gained": 1,
			"gift_reaction": &"",
			"close_friend_sequence": false,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		_dialogue_snapshot(),
	)

## The prologue with its HPA-1250 motion off: each Enter shows the next whole page at once.
func _intro() -> OnboardingOverlay:
	return _prologue(false)

## The prologue as players see it: lines type out and scenes fade through black.
func _animated_intro() -> OnboardingOverlay:
	return _prologue(true)

func _prologue(animate: bool) -> OnboardingOverlay:
	var overlay := _spawn_panel(
		"res://scenes/ui/onboarding_overlay.tscn"
	) as OnboardingOverlay
	if overlay == null:
		return null
	overlay.animate = animate
	overlay.render(GameSession.new().snapshot())
	return overlay

## The prologue mounted inside a real GameHud, above GUT's own layer so the
## pointer tests exercise the production sibling order instead of a bare canvas.
func _hud_intro() -> OnboardingOverlay:
	get_window().size = UiSettings.WINDOW_SIZE
	var hud := (load("res://scenes/ui/game_hud.tscn") as PackedScene).instantiate() as GameHud
	assert_not_null(hud)
	if hud == null:
		return null
	hud.layer = 140
	add_child_autoqfree(hud)
	var overlay := hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
	assert_not_null(overlay)
	if overlay == null:
		return null
	# Match the standalone intro fixture when prologue animation is available.
	if "animate" in overlay:
		overlay.set("animate", false)
	overlay.render(GameSession.new().snapshot())
	return overlay

func _title() -> TitleScreen:
	return _spawn_panel("res://scenes/ui/title_screen.tscn") as TitleScreen

func _report_snapshot(shipped: Dictionary, money: int, points: Array) -> Dictionary:
	var snapshot := GameSession.new().snapshot()
	snapshot["money"] = money
	snapshot["pending_morning_summary"] = {
		"completed_day": 31,
		"next_day": 32,
		"month_shipped": shipped,
	}
	for id in range(VillagerRules.VillagerId.size()):
		snapshot["relationships"][VillagerRules.villager_key(id)]["points"] = points[id]
	return snapshot

func _report_data() -> Dictionary:
	return ContentRules.build_month_report(_report_snapshot(
		{&"turnip": 4, &"potato": 3, &"pumpkin": 2, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0},
		50500,
		[VillagerRules.FRIEND_POINTS, 0, VillagerRules.CLOSE_FRIEND_POINTS],
	))

func _tier_report_data(tier: StringName) -> Dictionary:
	var none := {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
	match tier:
		&"promising_farmer":
			return ContentRules.build_month_report(_report_snapshot(
				{&"turnip": 4, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0},
				15000,
				[VillagerRules.FRIEND_POINTS, 0, 0],
			))
		&"heart_of_harvest":
			return _report_data()
	return ContentRules.build_month_report(_report_snapshot(none, 15000, [0, 0, 0]))

func _report() -> MonthReportPanel:
	var screen := _spawn_panel("res://scenes/ui/month_report_panel.tscn") as MonthReportPanel
	if screen == null:
		return null
	screen.present(_report_data())
	screen.visible = true
	return screen

func _vn_card(panel: Control) -> PanelContainer:
	return panel.find_child("Card", true, false) as PanelContainer

func _canvas(panel: Control) -> Rect2:
	return panel.get_global_rect()

func test_dialogue_card_is_a_wide_white_box_docked_above_the_bottom() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var card := _vn_card(panel)
	assert_not_null(card, "the VN card is a single PanelContainer")
	if card == null:
		return
	var rect := card.get_global_rect()
	assert_almost_eq(rect.position.x, 120.0, 2.0, "card docks to the 120px margin")
	assert_almost_eq(rect.end.x, 1800.0, 2.0, "card spans to the right margin")
	assert_almost_eq(rect.end.y, 1040.0, 2.0, "card bottom floats 40px off screen")
	var box := _stylebox(card)
	assert_eq(box.bg_color, UiStyle.CARD, "card is the opaque white from the mockup")
	assert_true(box.corner_radius_top_left >= 30, "card keeps the 30px radius")
	assert_true(box.shadow_size > 0, "card keeps the deep drop shadow")
	assert_true(
		_canvas(panel).encloses(rect),
		"whole VN box stays inside the canvas",
	)

func test_dialogue_card_opens_with_a_header_gradient_band() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var card := _vn_card(panel)
	assert_not_null(card)
	if card == null:
		return
	var band := card.find_child("Band", true, false) as PanelContainer
	assert_not_null(band, "the 8px gradient strip caps the card")
	if band == null:
		return
	var card_rect := card.get_global_rect()
	var band_rect := band.get_global_rect()
	assert_lte(band_rect.size.y, 12.0, "band is a thin strip, not a header row")
	assert_almost_eq(band_rect.position.y, card_rect.position.y, 2.0)
	assert_almost_eq(band_rect.size.x, card_rect.size.x, 2.0)

func test_dialogue_name_slant_and_relationship_pill_overhang_the_card() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var card := _vn_card(panel)
	var name_tag := panel.find_child("NameTag", true, false) as SlantTag
	var role := panel.find_child("RolePill", true, false) as PanelContainer
	var rel := panel.find_child("RelPill", true, false) as PanelContainer
	assert_not_null(name_tag, "slanted name tag overhangs the card's top edge")
	assert_not_null(role, "role pill rides beside the name tag")
	assert_not_null(rel, "relationship pill overhangs the card's top-right")
	if card == null or name_tag == null or role == null or rel == null:
		return
	var top := card.get_global_rect().position.y
	assert_lt(name_tag.get_global_rect().position.y, top - 10.0)
	assert_lt(rel.get_global_rect().position.y, top - 10.0)
	assert_almost_eq(
		rel.get_global_rect().end.x,
		card.get_global_rect().end.x - 40.0,
		4.0,
		"relationship pill pins 40px in from the right edge",
	)
	assert_eq(panel.villager_name_text(), "Sato-san")
	assert_eq(panel.relationship_text(), "FRIEND  ·  13/18")
	assert_eq(panel.role_text(), "SEED-SHOP KEEPER")
	var hearts := rel.find_children("Heart_*", "TextureRect", true, false)
	assert_eq(hearts.size(), 3, "three hearts ride inside the pill")

func test_dialogue_line_uses_the_big_vn_typography() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var line := panel.find_child("Line", true, false) as Label
	assert_not_null(line)
	if line == null:
		return
	assert_true(line.get_theme_font_size("font_size") >= 30, "line reads at 32px")
	assert_true(line.autowrap_mode != TextServer.AUTOWRAP_OFF, "long lines wrap")
	var card := _vn_card(panel)
	if card != null:
		assert_true(
			card.get_global_rect().encloses(line.get_global_rect()),
			"the line stays inside the card",
		)

func test_dialogue_portrait_stands_at_the_left_edge_full_height() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var portrait := panel.find_child("Portrait", true, false) as TextureRect
	assert_not_null(portrait)
	if portrait == null:
		return
	var rect := portrait.get_global_rect()
	assert_true(rect.size.y >= 900.0, "portrait stands ~940px tall like the mockup")
	assert_almost_eq(rect.end.y, 1080.0, 2.0, "portrait feet touch the screen bottom")
	assert_true(rect.position.x >= 100.0 and rect.position.x <= 180.0)
	assert_not_null(portrait.texture)

func test_dialogue_gift_chips_show_tile_name_count_and_value() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var selected := panel.gift_chip(GameRules.CropKind.POTATO)
	var tile := selected.find_child("Tile", true, false) as PanelContainer
	assert_not_null(tile, "each chip carries a white icon tile")
	if tile != null:
		var tile_rect := tile.get_global_rect()
		assert_true(tile_rect.size.x <= 66.0 and tile_rect.size.x >= 56.0)
		assert_true(tile_rect.size.y <= 66.0 and tile_rect.size.y >= 56.0)
	assert_eq(panel.gift_chip_count_text(GameRules.CropKind.POTATO), "2")
	assert_eq(panel.gift_chip_value_text(GameRules.CropKind.POTATO), "+5 ♥")
	var name_label := selected.find_child("Name", true, false) as Label
	assert_not_null(name_label, "chip names the crop next to the count")
	if name_label != null:
		assert_eq(name_label.text, "Potato")
	var box := selected.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(box.border_color, UiStyle.ACCENT, "selected chip borders accent")
	assert_eq(box.bg_color, UiStyle.ACCENT_SOFT, "selected chip tints accent-soft")
	var empty := panel.gift_chip(GameRules.CropKind.PUMPKIN)
	assert_false(empty.visible, "a crop the bag does not hold has no chip (HPA-992)")

## The dialogue fixture with the bag holding exactly `held` (crop kind -> count).
func _dialogue_holding(held: Dictionary) -> DialoguePanel:
	var snapshot := _dialogue_snapshot()
	var bag: Dictionary = snapshot["harvested"]
	for key in bag.keys():
		bag[key] = 0
	for kind in held:
		bag[GameRules.crop_key(int(kind))] = int(held[kind])
	var selected := GameRules.CropKind.TURNIP
	for kind in held:
		selected = int(kind)
		break
	return _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["Morning."],
			"points_gained": 1,
			"gift_reaction": &"",
			"close_friend_sequence": false,
			"selected_crop_kind": selected,
		},
		snapshot,
	)

func _all_crops(count: int) -> Dictionary:
	var held := {}
	for kind in GameRules.CropKind.size():
		held[kind] = count
	return held

func _key_text(chip: Button) -> String:
	return (chip.find_child("Keycap", true, false).find_child("Key", true, false) as Label).text

func test_dialogue_gift_row_lists_only_the_crops_the_bag_holds() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	for kind in GameRules.CropKind.size():
		var held := kind == GameRules.CropKind.TURNIP or kind == GameRules.CropKind.POTATO
		assert_eq(
			panel.gift_chip(kind).visible,
			held,
			"%s is listed only while held" % GameRules.crop_key(kind),
		)
	assert_eq(_key_text(panel.gift_chip(GameRules.CropKind.TURNIP)), "1")
	assert_eq(_key_text(panel.gift_chip(GameRules.CropKind.POTATO)), "2")
	var empty := panel.find_child("GiftEmpty", true, false) as Control
	assert_not_null(empty)
	assert_false(empty.visible, "the empty-bag line is for an empty bag only")

func test_dialogue_number_keys_follow_the_listed_gifts_not_the_crop_order() -> void:
	var panel := _dialogue_holding({
		GameRules.CropKind.POTATO: 2,
		GameRules.CropKind.STRAWBERRY: 4,
	})
	if panel == null:
		return
	await _settle()
	assert_eq(_key_text(panel.gift_chip(GameRules.CropKind.POTATO)), "1")
	assert_eq(_key_text(panel.gift_chip(GameRules.CropKind.STRAWBERRY)), "2")
	watch_signals(panel)
	await _press_keycode(KEY_3)
	assert_signal_not_emitted(panel, "gift_requested", "only two gifts are listed")
	await _press_keycode(KEY_2)
	assert_signal_emitted_with_parameters(
		panel,
		"gift_requested",
		[VillagerRules.VillagerId.SHOPKEEPER, GameRules.CropKind.STRAWBERRY],
	)

func test_dialogue_key_one_gives_the_first_listed_gift() -> void:
	var panel := _dialogue_holding({
		GameRules.CropKind.PUMPKIN: 1,
		GameRules.CropKind.DAIKON: 3,
	})
	if panel == null:
		return
	await _settle()
	watch_signals(panel)
	await _press_keycode(KEY_1)
	assert_signal_emitted_with_parameters(
		panel,
		"gift_requested",
		[VillagerRules.VillagerId.SHOPKEEPER, GameRules.CropKind.PUMPKIN],
	)

func test_dialogue_empty_bag_shows_one_line_and_no_chips() -> void:
	var panel := _dialogue_holding({})
	if panel == null:
		return
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		await _settle()
		for kind in GameRules.CropKind.size():
			assert_false(panel.gift_chip(kind).visible, "no chip for an empty bag in %s" % locale)
		var empty := panel.find_child("GiftEmpty", true, false) as Control
		assert_not_null(empty)
		if empty == null:
			continue
		assert_true(empty.visible, "the empty-bag line shows in %s" % locale)
		var line := empty.find_child("Text", true, false) as Label
		assert_eq(line.text, "No crops in your bag yet. Harvest some to bring a gift.")
		if locale != "en":
			assert_ne(tr(line.text), line.text, "the line is translated in %s" % locale)
		assert_false(
			(panel.find_child("GiftButtons", true, false) as Control).visible,
			"the chip grid is gone",
		)
		assert_eq(panel.action_text(), "Close", "nothing to give leaves Close as the action")
		var card := _vn_card(panel)
		assert_true(
			card.get_global_rect().encloses(empty.get_global_rect()),
			"the line sits inside the card in %s" % locale,
		)
		assert_true(
			line.get_line_count() <= 2,
			"the line stays short in %s" % locale,
		)
	watch_signals(panel)
	await _press_keycode(KEY_1)
	assert_signal_not_emitted(panel, "gift_requested", "nothing is listed to give")

func test_dialogue_card_shrinks_with_fewer_gifts_so_the_face_shows() -> void:
	var tops := {}
	for case in [0, 2, 12]:
		var held := {}
		var added := 0
		for kind in GameRules.CropKind.size():
			if added < case:
				held[kind] = 3
				added += 1
		var panel := _dialogue_holding(held)
		if panel == null:
			return
		await _settle()
		tops[case] = _vn_card(panel).get_global_rect().position.y
		panel.queue_free()
		await get_tree().process_frame
	assert_true(
		float(tops[0]) > float(tops[12]),
		"an empty bag's card is shorter than twelve chips' (%s vs %s)" % [tops[0], tops[12]],
	)
	# The mockup's card top is ~688; lower than that and the card hides the face.
	assert_gte(float(tops[0]), 690.0, "an empty bag's card leaves the portrait's face showing (%s)" % tops[0])
	assert_true(
		float(tops[2]) > float(tops[12]),
		"two chips' card is shorter than twelve chips' (%s vs %s)" % [tops[2], tops[12]],
	)

func test_dialogue_gifted_today_hides_the_gift_row_even_with_an_empty_bag() -> void:
	var snapshot := _dialogue_snapshot()
	var relationship: Dictionary = snapshot["relationships"][&"shopkeeper"]
	relationship["gifted_today"] = true
	for key in snapshot["harvested"].keys():
		snapshot["harvested"][key] = 0
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["Morning."],
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": false,
			"selected_crop_kind": GameRules.CropKind.TURNIP,
		},
		snapshot,
	)
	if panel == null:
		return
	await _settle()
	assert_false((panel.find_child("GiftEmpty", true, false) as Control).visible)
	assert_false((panel.find_child("GiftButtons", true, false) as Control).visible)
	assert_eq((panel.find_child("GiftStatus", true, false) as Label).text, "GIFT GIVEN TODAY")

func test_dialogue_only_the_first_nine_listed_gifts_carry_number_keys() -> void:
	var held := _all_crops(1)
	held.erase(GameRules.CropKind.TURNIP)
	var panel := _dialogue_holding(held)
	if panel == null:
		return
	await _settle()
	# Eleven gifts are listed, so the numbers 1-9 sit on the first nine of them
	# (Potato to Sweet potato) and the last two carry no number.
	for kind in GameRules.CropKind.size():
		var chip := panel.gift_chip(kind)
		if kind == GameRules.CropKind.TURNIP:
			assert_false(chip.visible, "Turnip is not held")
			continue
		var position := kind - 1
		assert_true(chip.visible)
		var keycap := chip.find_child("Keycap", true, false) as Control
		assert_eq(keycap.visible, position < 9, "keycap on %s" % GameRules.crop_key(kind))
		if position < 9:
			assert_eq(_key_text(chip), "%d" % (position + 1))
	watch_signals(panel)
	await _press_keycode(KEY_9)
	assert_signal_emitted_with_parameters(
		panel,
		"gift_requested",
		[VillagerRules.VillagerId.SHOPKEEPER, GameRules.CropKind.size() - 3],
	)
	# The key after 9 in keycode order would have been the tenth gift's.
	await _press_keycode(KEY_COLON)
	assert_signal_emit_count(panel, "gift_requested", 1, "only 1-9 pick a gift")
	panel._selected_gift_kind = GameRules.CropKind.POTATO
	await _press(&"move_left")
	assert_eq(
		panel._selected_gift_kind,
		GameRules.CropKind.NAPA_CABBAGE,
		"A wraps back to the last listed gift, which has no number key",
	)
	await _press(&"move_right")
	assert_eq(panel._selected_gift_kind, GameRules.CropKind.POTATO)

func test_dialogue_footer_has_choose_hint_esc_and_primary_pill() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var choose := panel.find_child("ChooseGift", true, false) as Label
	assert_not_null(choose, "the A/D choose-gift hint sits in the footer")
	if choose != null:
		assert_eq(choose.text, "choose gift")
		assert_true(
			choose.visible,
			"the choose-gift hint shows while a gift is available",
		)
	var pill := panel.find_child("ActionPill", true, false) as PanelContainer
	assert_not_null(pill, "the Enter action is the gradient primary pill")
	if pill == null:
		return
	var key := pill.find_child("Key", true, false) as PanelContainer
	assert_not_null(key, "primary pill keeps its translucent Enter cap")
	var card := _vn_card(panel)
	if card != null:
		assert_true(
			card.get_global_rect().encloses(pill.get_global_rect()),
			"action pill sits inside the card",
		)
	assert_eq(panel.action_text(), "Give Potato")

func test_dialogue_scrim_is_the_light_mockup_veil() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var dim := panel.find_child("Dim", true, false) as ColorRect
	assert_not_null(dim)
	if dim == null:
		return
	assert_lte(dim.color.a, 0.3, "scrim stays light enough to read the farm")

func test_dialogue_chip_click_emits_and_release_outside_cancels() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	watch_signals(panel)
	var turnip := panel.gift_chip(GameRules.CropKind.TURNIP)
	await _press_and_release_outside(turnip)
	assert_signal_not_emitted(panel, "gift_requested")
	await _click(turnip)
	assert_signal_emitted(panel, "gift_requested")

func test_dialogue_everything_stays_inside_at_min_window_in_all_locales() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	var window := get_window()
	for window_size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
		window.size = window_size
		for locale in LOCALES:
			TranslationServer.set_locale(locale)
			await _settle()
			var where := "%s %s" % [window_size, locale]
			var card := _vn_card(panel)
			assert_not_null(card)
			if card == null:
				continue
			var canvas := _canvas(panel)
			var rect := card.get_global_rect()
			assert_true(
				canvas.encloses(rect),
				"%s: card %s stays inside the canvas" % [where, rect],
			)
			var line := panel.find_child("Line", true, false) as Label
			if line != null:
				assert_true(
					rect.encloses(line.get_global_rect()),
					"%s: line stays inside the card" % where,
				)
			var rel := panel.find_child("RelPill", true, false) as PanelContainer
			if rel != null:
				assert_true(
					rel.get_global_rect().end.x <= canvas.end.x + 1.0,
					"%s: rel pill stays on the card" % where,
				)

func _opening(overlay: OnboardingOverlay) -> Control:
	return overlay.get_node("OpeningPanel") as Control

func _background(overlay: OnboardingOverlay) -> TextureRect:
	return overlay.find_child("IntroBackground", true, false) as TextureRect

func _dock_body(overlay: OnboardingOverlay) -> Label:
	return _opening(overlay).find_child("Content", true, false).get_node("Body") as Label

func _scene_start_page(scene_index: int) -> int:
	var page := 1
	for index in scene_index:
		page += (ContentRules.PROLOGUE_SCENES[index]["lines"] as Array).size()
	return page

func _page_of(scene_index: int, line_index: int) -> int:
	return _scene_start_page(scene_index) + line_index

## Presses Enter up to the page; bounded so a stuck overlay fails instead of hanging.
func _go_to_page(overlay: OnboardingOverlay, page_number: int) -> void:
	for _press_index in overlay.page_count():
		if int(overlay.current_page()["page_number"]) >= page_number:
			return
		await _press(&"ui_accept")
	assert_gte(int(overlay.current_page()["page_number"]), page_number, "Enter reaches page %d" % page_number)

func _acknowledged_snapshot() -> Dictionary:
	var snapshot := GameSession.new().snapshot()
	snapshot["intro_acknowledged"] = true
	return snapshot

func _dismiss_intro(overlay: OnboardingOverlay) -> void:
	overlay.render(_acknowledged_snapshot())

func _active_dot_indices(dots: HBoxContainer) -> Array:
	var active: Array = []
	for index in dots.get_child_count():
		if (dots.get_child(index) as Control).custom_minimum_size.x > 20.0:
			active.append(index)
	return active

func test_prologue_bars_tag_dots_and_skip_frame_the_first_page() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	var opening := _opening(overlay)
	var top := opening.find_child("LetterboxTop", true, false) as ColorRect
	var bottom := opening.find_child("LetterboxBottom", true, false) as ColorRect
	assert_not_null(top)
	assert_not_null(bottom)
	if top == null or bottom == null:
		return
	assert_eq(top.color, Color.BLACK, "letterbox bars are pure black")
	assert_eq(bottom.color, Color.BLACK)
	assert_almost_eq(top.get_global_rect().size.y, 90.0, 1.0)
	assert_almost_eq(bottom.get_global_rect().size.y, 90.0, 1.0)
	assert_almost_eq(bottom.get_global_rect().end.y, 1080.0, 2.0)
	var prologue := opening.find_child("Prologue", true, false) as Label
	assert_not_null(prologue)
	if prologue != null:
		assert_eq(prologue.text, "Prologue")
	var skip := opening.find_child("Skip", true, false) as Button
	assert_not_null(skip)
	if skip != null:
		assert_true(top.is_ancestor_of(skip), "Skip is a hit target inside the top bar")
		assert_true(top.get_global_rect().encloses(skip.get_global_rect()))
		assert_gt(skip.get_global_rect().position.x, 1500.0, "Skip hugs the top right")
	var tag := opening.find_child("SceneTag", true, false) as SlantTag
	assert_not_null(tag)
	if tag != null:
		assert_eq((tag.get_node("Text") as Label).text, ContentRules.PROLOGUE_SCENES[0]["tag"])
		assert_gt(tag.get_global_rect().position.y, top.get_global_rect().end.y, "tag sits below the top bar")
	var dots := opening.find_child("ProgressDots", true, false) as HBoxContainer
	assert_not_null(dots)
	if dots == null:
		return
	assert_eq(dots.get_child_count(), 6, "one progress dot per scene")
	assert_eq(_active_dot_indices(dots), [0], "scene one is the only elongated dot")
	var header := opening.find_child("Header", true, false) as Control
	var portrait := opening.find_child("Portrait", true, false) as Control
	assert_gt(header.get_index(), portrait.get_index(), "the tag and dots draw above the portrait art")

func test_narration_page_has_no_dock_or_portrait_and_keeps_continue() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	var opening := _opening(overlay)
	assert_eq(overlay.current_page()["kind"], ContentRules.LineKind.NARRATION)
	var narration := opening.find_child("Narration", true, false) as Label
	assert_true(narration.visible)
	assert_eq(narration.text, ContentRules.PROLOGUE_SCENES[0]["lines"][0]["text"])
	assert_false((opening.find_child("Dock", true, false) as Control).visible, "narration has no VN dock")
	assert_false((opening.find_child("Portrait", true, false) as Control).visible)
	var scrim := opening.find_child("Scrim", true, false) as Control
	assert_true(scrim.visible, "narration darkens the lower painting")
	assert_eq(scrim.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the scrim never takes clicks")
	assert_eq(scrim.get_global_rect(), Rect2(0, 1080.0 - LinePlayer.SCRIM_HEIGHT, 1920, LinePlayer.SCRIM_HEIGHT), "the scrim fills the bottom 560 px")
	assert_true((opening.find_child("Continue", true, false) as Control).is_visible_in_tree())
	assert_false((opening.find_child("Accept", true, false) as Control).visible)

func test_dialogue_shows_the_speaker_role_and_a_full_strength_portrait() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, _page_of(1, 0))
	var opening := _opening(overlay)
	assert_eq(overlay.current_page()["kind"], ContentRules.LineKind.DIALOGUE)
	var resident := VillagerRules.VillagerId.RESIDENT
	assert_eq((opening.find_child("NameTag", true, false) as SlantTag).get_node("Text").text, VillagerRules.display_name(resident))
	assert_eq((opening.find_child("Role", true, false) as Label).text, VillagerRules.role_label(resident))
	var portrait := opening.find_child("Portrait", true, false) as TextureRect
	assert_true(portrait.visible)
	assert_eq(portrait.texture.resource_path, "res://assets/ui/portraits/hana.png")
	assert_eq(portrait.modulate, Color.WHITE, "the speaking villager is at full strength")
	assert_true((opening.find_child("Dock", true, false) as Control).visible)
	assert_eq(_dock_body(overlay).text, "“%s”" % ContentRules.PROLOGUE_SCENES[1]["lines"][0]["text"], "spoken lines are quoted")

func test_kenji_speaking_dims_the_scene_portrait_as_the_listener() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, _page_of(2, 1))
	var opening := _opening(overlay)
	assert_eq(overlay.current_page()["kind"], ContentRules.LineKind.DIALOGUE)
	assert_eq((opening.find_child("NameTag", true, false) as SlantTag).get_node("Text").text, ContentRules.OPENING_SPEAKER)
	assert_eq((opening.find_child("Role", true, false) as Label).text, ContentRules.OPENING_ROLE)
	var portrait := opening.find_child("Portrait", true, false) as TextureRect
	assert_true(portrait.visible)
	assert_eq(portrait.texture.resource_path, "res://assets/ui/portraits/gen.png")
	assert_eq(portrait.modulate, DialoguePanel.DIMMED, "Gen-san listens dimmed while Kenji speaks")

func test_inner_voice_uses_the_kenji_tag_and_inner_voice_pill_without_a_portrait() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, _page_of(0, 1))
	var opening := _opening(overlay)
	assert_eq(overlay.current_page()["kind"], ContentRules.LineKind.INNER_VOICE)
	assert_true((opening.find_child("Dock", true, false) as Control).visible)
	assert_eq((opening.find_child("NameTag", true, false) as SlantTag).get_node("Text").text, ContentRules.OPENING_SPEAKER)
	var role := opening.find_child("Role", true, false) as Label
	assert_eq(role.text, ContentRules.INNER_VOICE_LABEL)
	assert_eq(role.get_theme_color("font_color"), LinePlayer.INNER_VOICE_INK)
	assert_eq(_dock_body(overlay).get_theme_color("font_color"), LinePlayer.INNER_VOICE_BODY)
	assert_eq(_dock_body(overlay).get_theme_font_size("font_size"), 34, "inner voice runs at the mockup's 34px")
	assert_false((opening.find_child("Portrait", true, false) as Control).visible, "Kenji alone has no portrait")

func test_truck_appears_only_in_the_country_road_scene() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	for scene_index in ContentRules.PROLOGUE_SCENES.size():
		await _go_to_page(overlay, _scene_start_page(scene_index))
		var truck := overlay.find_child("Truck", true, false) as Node2D
		assert_eq(truck != null, scene_index == 2, "truck in scene %d" % (scene_index + 1))
		if truck != null:
			var frame := (truck.find_child("Sprite", true, false) as Sprite2D).texture as AtlasTexture
			assert_eq(frame.region, Rect2(96, 0, 96, 96), "the rear-view frame of the kei truck sheet")
			assert_false(_opening(overlay).is_ancestor_of(truck), "the truck drives in the painting, under the UI")

func test_night_grade_tints_only_the_farm_and_house_paintings() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	var background := _background(overlay)
	var opening := _opening(overlay)
	for scene_index in ContentRules.PROLOGUE_SCENES.size():
		await _go_to_page(overlay, _scene_start_page(scene_index))
		var night := scene_index == 3 or scene_index == 4
		assert_eq(background.modulate, PrologueStage.NIGHT_GRADE if night else Color.WHITE, "grade in scene %d" % (scene_index + 1))
		assert_eq((opening.find_child("LetterboxTop", true, false) as ColorRect).modulate, Color.WHITE)
		assert_eq((opening.find_child("Dock", true, false) as Control).modulate, Color.WHITE)

func test_note_card_stays_through_the_next_page_and_clears_at_the_scene_change() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, _page_of(4, 4) - 1)
	var opening := _opening(overlay)
	var card := opening.find_child("NoteCard", true, false) as PanelContainer
	var dock := opening.find_child("Dock", true, false) as Control
	assert_false(card.visible, "no note before its line")
	await _press(&"ui_accept")
	var note_text: String = ContentRules.PROLOGUE_SCENES[4]["lines"][4]["text"]
	assert_eq(overlay.current_page()["kind"], ContentRules.LineKind.NOTE)
	assert_true(card.visible)
	assert_false(dock.visible, "the note page hides the dock")
	assert_eq((card.find_child("NoteText", true, false) as Label).text, note_text)
	assert_eq(note_text.count("Moriyama"), 1, "the signature appears once, inside the note text")
	await _press(&"ui_accept")
	assert_eq(overlay.current_page()["kind"], ContentRules.LineKind.INNER_VOICE)
	assert_true(card.visible, "the note persists through the next page of its scene")
	assert_true(dock.visible, "Kenji's reply sits in the dock below the note")
	assert_eq(_dock_body(overlay).text, ContentRules.PROLOGUE_SCENES[4]["lines"][5]["text"])
	await _press(&"ui_accept")
	assert_false(card.visible, "the note clears at the scene change")

func test_background_left_click_advances_exactly_one_page() -> void:
	var overlay := _hud_intro()
	if overlay == null:
		return
	await _settle()
	await _click_at(Vector2(960, 300))
	assert_eq(overlay.current_page()["page_number"], 2)

func test_continue_hit_target_advances_a_dock_hidden_narration_page() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	var continue_button := _opening(overlay).find_child("Continue", true, false) as Button
	assert_false((_opening(overlay).find_child("Dock", true, false) as Control).visible)
	await _click(continue_button)
	assert_eq(overlay.current_page()["page_number"], 2, "one page, not two")

func test_continue_hit_target_advances_a_dock_hidden_note_page() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, _page_of(4, 4))
	var continue_button := _opening(overlay).find_child("Continue", true, false) as Button
	assert_eq(overlay.current_page()["kind"], ContentRules.LineKind.NOTE)
	await _click(continue_button)
	assert_eq(overlay.current_page()["page_number"], _page_of(4, 4) + 1)

func test_skip_hit_target_acknowledges_from_a_dock_hidden_page() -> void:
	var overlay := _hud_intro()
	if overlay == null:
		return
	await _settle()
	watch_signals(overlay)
	await _click(_opening(overlay).find_child("Skip", true, false) as Button)
	assert_signal_emit_count(overlay, "intro_acknowledged", 1)
	assert_eq(overlay.current_page()["page_number"], 1, "Skip does not also step the page")

func test_hud_prologue_enter_advances_and_esc_acknowledges() -> void:
	var overlay := _hud_intro()
	if overlay == null:
		return
	await _settle()
	watch_signals(overlay)
	await _press(&"ui_accept")
	assert_eq(overlay.current_page()["page_number"], 2)
	assert_true(_opening(overlay).visible)
	await _press(&"ui_cancel")
	assert_signal_emit_count(overlay, "intro_acknowledged", 1)
	assert_eq(overlay.current_page()["page_number"], 2, "Esc acknowledges without advancing")

func test_clicking_continue_or_skip_never_also_advances_through_the_background() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	watch_signals(overlay)
	await _click(_opening(overlay).find_child("Continue", true, false) as Button)
	assert_eq(overlay.current_page()["page_number"], 2, "Continue advances once")
	await _click(_opening(overlay).find_child("Skip", true, false) as Button)
	assert_signal_emit_count(overlay, "intro_acknowledged", 1)
	assert_eq(overlay.current_page()["page_number"], 2, "Skip does not advance")

func test_accept_shows_only_on_the_last_page_and_continue_hides_there() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	var opening := _opening(overlay)
	var accept := opening.find_child("Accept", true, false) as Button
	var continue_button := opening.find_child("Continue", true, false) as Button
	assert_false(accept.visible)
	assert_true(continue_button.visible)
	await _go_to_page(overlay, overlay.page_count() - 1)
	assert_false(accept.visible, "page 57 still continues")
	await _press(&"ui_accept")
	assert_eq(overlay.current_page()["page_number"], 58)
	assert_true(accept.visible, "Begin Day 1 appears on the last page")
	assert_false(continue_button.visible, "Continue hides on the last page")
	assert_eq(accept.get_parent().name, "Footer", "Begin Day 1 lives in the dialogue footer")

func test_clicking_accept_on_the_last_page_acknowledges_once_without_advancing() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, overlay.page_count())
	watch_signals(overlay)
	var accept := _opening(overlay).find_child("Accept", true, false) as Button
	await _press_and_release_outside(accept)
	assert_signal_not_emitted(overlay, "intro_acknowledged", "press-then-release outside Accept does not acknowledge")
	await _click(accept)
	assert_signal_emit_count(overlay, "intro_acknowledged", 1)
	assert_eq(overlay.current_page()["page_number"], 58)

func test_enter_advances_one_line_and_only_the_last_page_acknowledges() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	watch_signals(overlay)
	await _press(&"ui_accept")
	assert_eq(overlay.current_page()["page_number"], 2)
	assert_signal_not_emitted(overlay, "intro_acknowledged")
	await _go_to_page(overlay, overlay.page_count())
	assert_signal_not_emitted(overlay, "intro_acknowledged", "page 58 has not been acknowledged yet")
	await _press(&"ui_accept")
	assert_signal_emit_count(overlay, "intro_acknowledged", 1)

func test_repeated_enter_after_acknowledgement_does_not_signal_again() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	overlay.intro_acknowledged.connect(_dismiss_intro.bind(overlay))
	watch_signals(overlay)
	await _go_to_page(overlay, overlay.page_count())
	await _press(&"ui_accept")
	assert_false(overlay.is_opening_visible())
	await _press(&"ui_accept")
	await _press(&"ui_cancel")
	assert_signal_emit_count(overlay, "intro_acknowledged", 1)

func test_escape_acknowledges_from_the_first_middle_and_last_page() -> void:
	for target in [1, 30, 58]:
		var overlay := _intro()
		if overlay == null:
			return
		await _settle()
		await _go_to_page(overlay, target)
		watch_signals(overlay)
		await _press(&"ui_cancel")
		assert_signal_emit_count(overlay, "intro_acknowledged", 1, "Esc from page %d" % target)
		_dismiss_intro(overlay)

func test_render_without_acknowledgement_keeps_the_current_page() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, 10)
	overlay.render(GameSession.new().snapshot())
	assert_eq(overlay.current_page()["page_number"], 10)
	assert_true(overlay.is_opening_visible())

## The first page whose line Gen-san speaks, or -1 when the table has none.
func _first_page_spoken_by(villager: int) -> int:
	var page := 0
	for scene in ContentRules.PROLOGUE_SCENES:
		for line in scene["lines"]:
			page += 1
			if int(line["kind"]) == ContentRules.LineKind.DIALOGUE and int(line.get("villager", -1)) == villager:
				return page
	return -1

func test_each_of_the_six_scenes_paints_its_own_background() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	var background := _background(overlay)
	for scene_index in ContentRules.PROLOGUE_SCENES.size():
		await _go_to_page(overlay, _scene_start_page(scene_index))
		assert_eq(background.texture.resource_path, ContentRules.PROLOGUE_SCENES[scene_index]["background"], "background of scene %d" % (scene_index + 1))

func test_active_progress_dot_marks_the_scene_on_its_first_and_last_page() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	var dots := _opening(overlay).find_child("ProgressDots", true, false) as HBoxContainer
	for scene_index in ContentRules.PROLOGUE_SCENES.size():
		var last_line: int = (ContentRules.PROLOGUE_SCENES[scene_index]["lines"] as Array).size() - 1
		await _go_to_page(overlay, _scene_start_page(scene_index))
		assert_eq(_active_dot_indices(dots), [scene_index], "first page of scene %d" % (scene_index + 1))
		await _go_to_page(overlay, _page_of(scene_index, last_line))
		assert_eq(_active_dot_indices(dots), [scene_index], "last page of scene %d" % (scene_index + 1))

## Documents the click-anywhere rule: the dock text is a passive target that advances one page.
func test_clicking_the_dialogue_dock_advances_one_page() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, _page_of(1, 0))
	await _click(_dock_body(overlay))
	assert_eq(overlay.current_page()["page_number"], _page_of(1, 0) + 1, "a click on the dock advances one page")

## Documents the click-anywhere rule: the portrait is a passive target that advances one page.
func test_clicking_the_portrait_advances_one_page() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, _page_of(1, 0))
	await _click(_opening(overlay).find_child("Portrait", true, false) as Control)
	assert_eq(overlay.current_page()["page_number"], _page_of(1, 0) + 1, "a click on the portrait advances one page")

func test_gen_san_speaking_shows_his_name_role_and_full_strength_portrait() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	var farmer := VillagerRules.VillagerId.FARMER
	var page := _first_page_spoken_by(farmer)
	assert_gt(page, 0, "the table has a Gen-san line")
	await _go_to_page(overlay, page)
	var opening := _opening(overlay)
	assert_eq(overlay.current_page()["kind"], ContentRules.LineKind.DIALOGUE)
	assert_eq((opening.find_child("NameTag", true, false) as SlantTag).get_node("Text").text, VillagerRules.display_name(farmer))
	assert_eq((opening.find_child("Role", true, false) as Label).text, VillagerRules.role_label(farmer))
	var portrait := opening.find_child("Portrait", true, false) as TextureRect
	assert_eq(portrait.texture.resource_path, "res://assets/ui/portraits/gen.png")
	assert_eq(portrait.modulate, Color.WHITE, "the speaking Gen-san is at full strength")

func test_prologue_and_skip_captions_auto_translate_in_each_locale() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	var opening := _opening(overlay)
	var prologue := opening.find_child("Prologue", true, false) as Label
	var skip := opening.find_child("Skip", true, false) as Button
	var role := opening.find_child("Role", true, false) as Label
	var skip_caption: Label = null
	for label in skip.find_children("*", "Label", true, false):
		if (label as Label).text == "Skip intro":
			skip_caption = label
	assert_not_null(skip_caption)
	if skip_caption == null:
		return
	await _go_to_page(overlay, _page_of(1, 2))
	var line_key := String(ContentRules.PROLOGUE_SCENES[1]["lines"][2]["text"])
	assert_eq(role.text, ContentRules.OPENING_ROLE)
	TranslationServer.set_locale("zh_TW")
	assert_eq(prologue.atr(prologue.text), "序章")
	assert_eq(skip_caption.atr(skip_caption.text), "跳過開場")
	assert_eq(role.atr(role.text), "前軟體工程師")
	assert_eq(_dock_body(overlay).text, tr("“%s”") % tr(line_key))
	TranslationServer.set_locale("ja")
	assert_eq(prologue.atr(prologue.text), "プロローグ")
	assert_eq(skip_caption.atr(skip_caption.text), "イントロをスキップ")
	assert_eq(role.atr(role.text), "元ソフトウェアエンジニア")
	assert_eq(_dock_body(overlay).text, tr("“%s”") % tr(line_key))
	TranslationServer.set_locale("en")
	assert_eq(_dock_body(overlay).text, "“%s”" % line_key)

func test_acknowledged_render_keeps_prologue_textures_unloaded() -> void:
	var overlay := _spawn_panel("res://scenes/ui/onboarding_overlay.tscn") as OnboardingOverlay
	if overlay == null:
		return
	overlay.animate = false
	var background := _background(overlay)
	var portrait := _opening(overlay).find_child("Portrait", true, false) as TextureRect
	assert_null(background.texture, "ready does not pre-load scene 1 before render")
	overlay.render(_acknowledged_snapshot())
	assert_null(background.texture, "an acknowledged save never loads prologue background art")
	assert_null(portrait.texture)
	overlay.render(GameSession.new().snapshot())
	await _go_to_page(overlay, _page_of(1, 0))
	assert_not_null(background.texture)
	assert_not_null(portrait.texture)
	overlay.render(_acknowledged_snapshot())
	assert_null(background.texture, "acknowledging releases prologue background art")
	assert_null(portrait.texture, "acknowledging releases prologue portrait art")

# === HPA-1250 prologue motion ===

func _stage(overlay: OnboardingOverlay) -> PrologueStage:
	return overlay.find_child("Stage", true, false) as PrologueStage

func _fade(overlay: OnboardingOverlay) -> ColorRect:
	return _opening(overlay).find_child("Fade", true, false) as ColorRect

## The page carrying the scene cue, as [page number, scene index, line index].
func _cue(cue: StringName) -> Array:
	for scene_index in ContentRules.PROLOGUE_SCENES.size():
		var lines: Array = ContentRules.PROLOGUE_SCENES[scene_index]["lines"]
		for line_index in lines.size():
			if (lines[line_index] as Dictionary).get("cue", &"") == cue:
				return [_page_of(scene_index, line_index), scene_index, line_index]
	return []

func test_enter_finishes_a_typing_line_before_advancing() -> void:
	var overlay := _animated_intro()
	if overlay == null:
		return
	await _settle()
	var narration := _opening(overlay).find_child("Narration", true, false) as Label
	assert_false(overlay.is_line_revealed(), "page 1 is still typing")
	assert_lt(narration.visible_ratio, 1.0)
	await _press(&"ui_accept")
	assert_eq(int(overlay.current_page()["page_number"]), 1, "the first Enter only finishes the line")
	assert_true(overlay.is_line_revealed())
	assert_eq(narration.visible_ratio, 1.0)
	await _press(&"ui_accept")
	assert_eq(int(overlay.current_page()["page_number"]), 2, "the second Enter advances")
	assert_false(overlay.is_line_revealed(), "the next line types out in turn")
	assert_lt(_dock_body(overlay).visible_ratio, 1.0)

func test_a_line_types_at_about_thirty_characters_a_second() -> void:
	var overlay := _animated_intro()
	if overlay == null:
		return
	await _go_to_page(overlay, 2)
	var body := _dock_body(overlay)
	var characters := body.get_total_character_count()
	assert_gt(characters, 30, "page 2 is long enough to time")
	await get_tree().create_timer(0.5).timeout
	var shown := body.visible_ratio * characters
	assert_between(shown, 8.0, 22.0, "about 15 characters show after half a second")
	assert_false(overlay.is_line_revealed())

func test_house_windows_light_on_gen_sans_power_line() -> void:
	var cue := _cue(&"windows")
	assert_eq(cue.size(), 3, "one line cues the house windows")
	if cue.size() != 3:
		return
	assert_string_contains(String(ContentRules.PROLOGUE_SCENES[cue[1]]["lines"][cue[2]]["text"]), "Power's on")
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, cue[0] - 1)
	var windows := _stage(overlay).find_child("Windows", true, false) as Node2D
	assert_not_null(windows, "the farm scene builds its house windows")
	if windows == null:
		return
	assert_false(_stage(overlay).windows_lit(), "the windows are dark before Gen-san's line")
	assert_eq(windows.modulate.a, 0.0)
	await _press(&"ui_accept")
	assert_true(_stage(overlay).windows_lit(), "the windows light on Gen-san's line")
	assert_eq(windows.modulate.a, 1.0)
	await _press(&"ui_accept")
	assert_true(_stage(overlay).windows_lit(), "the windows stay lit for the rest of the scene")
	assert_eq(windows.modulate.a, 1.0)
	overlay.animate = false
	var rebuilt := _stage(overlay).find_child("Windows", true, false) as Node2D
	assert_true(_stage(overlay).windows_lit(), "settling the scene in place keeps the windows lit")
	assert_eq(rebuilt.modulate.a if rebuilt != null else 0.0, 1.0)

func test_house_windows_fade_up_over_their_cue_line() -> void:
	var cue := _cue(&"windows")
	if cue.size() != 3:
		fail_test("no windows cue")
		return
	var stage := PrologueStage.new()
	add_child_autofree(stage)
	var scene: Dictionary = ContentRules.PROLOGUE_SCENES[cue[1]]
	stage.show_scene(scene)
	stage.show_line(scene["lines"][0])
	var windows := stage.find_child("Windows", true, false) as Node2D
	assert_false(stage.windows_lit())
	stage.show_line(scene["lines"][cue[2]])
	assert_true(stage.windows_lit())
	assert_lt(windows.modulate.a, 1.0, "the windows fade up rather than snap on")
	await get_tree().create_timer(PrologueStage.WINDOW_FADE_SECONDS + 0.2).timeout
	assert_eq(windows.modulate.a, 1.0)

func test_escape_during_a_scene_fade_acknowledges_once_and_stays_closed() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, _page_of(1, 0) - 1)
	overlay.animate = true
	await _press(&"ui_accept")
	await _settle()
	assert_true(overlay.is_changing_scene(), "Enter on a scene's last line fades through black")
	assert_gt(_fade(overlay).modulate.a, 0.0)
	watch_signals(overlay)
	await _press(&"ui_cancel")
	assert_signal_emit_count(overlay, "intro_acknowledged", 1, "Esc mid-fade acknowledges once")
	_dismiss_intro(overlay)
	assert_false(overlay.is_opening_visible())
	assert_false(overlay.is_changing_scene(), "acknowledging stops the fade")
	assert_eq(_fade(overlay).modulate.a, 0.0, "no black veil is left behind")
	await get_tree().create_timer(OnboardingOverlay.FADE_OUT_SECONDS + 0.3).timeout
	assert_false(overlay.is_opening_visible(), "the stopped fade never brings the next scene up")
	assert_null(_background(overlay).texture)
	assert_eq(_stage(overlay).find_child("Effects", true, false).get_child_count(), 0, "the stage is emptied")
	assert_signal_emit_count(overlay, "intro_acknowledged", 1)

func test_clicking_skip_during_a_scene_fade_acknowledges_once_and_stays_closed() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, _page_of(1, 0) - 1)
	overlay.animate = true
	await _press(&"ui_accept")
	await _settle()
	assert_true(overlay.is_changing_scene(), "Enter on a scene's last line fades through black")
	watch_signals(overlay)
	await _click(_opening(overlay).find_child("Skip", true, false) as Button)
	assert_signal_emit_count(overlay, "intro_acknowledged", 1, "Skip mid-fade acknowledges once")
	_dismiss_intro(overlay)
	assert_false(overlay.is_opening_visible())
	assert_false(overlay.is_changing_scene(), "acknowledging stops the fade")
	assert_eq(_fade(overlay).modulate.a, 0.0, "no black veil is left behind")
	await get_tree().create_timer(OnboardingOverlay.FADE_OUT_SECONDS + 0.3).timeout
	assert_false(overlay.is_opening_visible(), "the stopped fade never brings the next scene up")
	assert_null(_background(overlay).texture)
	assert_eq(_stage(overlay).find_child("Effects", true, false).get_child_count(), 0, "the stage is emptied")
	assert_signal_emit_count(overlay, "intro_acknowledged", 1)

func test_a_click_on_a_scene_ending_line_carries_into_the_next_scene() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, _page_of(1, 0) - 1)
	overlay.animate = true
	watch_signals(overlay)
	await _click(_opening(overlay))
	assert_true(overlay.is_changing_scene(), "a click on a scene's last line fades through black")
	await get_tree().create_timer(OnboardingOverlay.FADE_OUT_SECONDS + 0.3).timeout
	assert_eq(int(overlay.current_page()["scene"]), 1, "the click enters the next scene")
	assert_signal_not_emitted(overlay, "intro_acknowledged", "only the last page's click does nothing")

func test_escape_mid_typing_acknowledges_once_and_settles_the_page() -> void:
	var overlay := _animated_intro()
	if overlay == null:
		return
	await _settle()
	assert_false(overlay.is_line_revealed())
	watch_signals(overlay)
	await _press(&"ui_cancel")
	assert_signal_emit_count(overlay, "intro_acknowledged", 1, "Esc mid-typing acknowledges once")
	_dismiss_intro(overlay)
	assert_false(overlay.is_opening_visible())
	assert_true(overlay.is_line_revealed(), "acknowledging stops the typing")
	assert_eq(_fade(overlay).modulate.a, 0.0)

func test_begin_day_one_finishes_the_last_line_before_starting_day_one() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	await _go_to_page(overlay, overlay.page_count() - 1)
	overlay.animate = true
	await _press(&"ui_accept")
	assert_eq(int(overlay.current_page()["page_number"]), overlay.page_count(), "the last page")
	assert_false(overlay.is_line_revealed(), "the last line is still typing")
	var accept := _opening(overlay).find_child("Accept", true, false) as Button
	watch_signals(overlay)
	await _click(accept)
	assert_true(overlay.is_line_revealed(), "the first click finishes the line")
	assert_signal_emit_count(overlay, "intro_acknowledged", 0, "and does not start Day 1")
	await _click(accept)
	assert_signal_emit_count(overlay, "intro_acknowledged", 1, "the second click starts Day 1")

func test_motion_off_shows_each_page_whole_and_still() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	assert_true(overlay.is_line_revealed())
	assert_eq((_opening(overlay).find_child("Narration", true, false) as Label).visible_ratio, 1.0)
	for particles in _stage(overlay).find_children("*", "CPUParticles2D", true, false):
		assert_false((particles as CPUParticles2D).emitting, "%s stays still" % particles.name)
	await _press(&"ui_accept")
	assert_eq(int(overlay.current_page()["page_number"]), 2, "one Enter, one page")

func test_enter_plays_all_58_pages_in_order_and_acknowledges_once_on_the_last() -> void:
	var overlay := _intro()
	if overlay == null:
		return
	await _settle()
	var opening := _opening(overlay)
	var background := _background(overlay)
	var tag_text := opening.find_child("SceneTag", true, false).get_node("Text") as Label
	var dots := opening.find_child("ProgressDots", true, false) as HBoxContainer
	var dock := opening.find_child("Dock", true, false) as Control
	var narration := opening.find_child("Narration", true, false) as Label
	var scrim := opening.find_child("Scrim", true, false) as Control
	var note_card := opening.find_child("NoteCard", true, false) as Control
	var note_label := note_card.find_child("NoteText", true, false) as Label
	var portrait := opening.find_child("Portrait", true, false) as TextureRect
	var continue_button := opening.find_child("Continue", true, false) as Control
	var accept := opening.find_child("Accept", true, false) as Control
	var name_tag := opening.find_child("NameTag", true, false) as SlantTag
	var role := opening.find_child("Role", true, false) as Label
	watch_signals(overlay)
	var lengths: Array = []
	for scene in ContentRules.PROLOGUE_SCENES:
		lengths.append((scene["lines"] as Array).size())
	assert_eq(lengths, [7, 10, 20, 12, 6, 3], "authored lines per scene")
	var page_count := overlay.page_count()
	var page_number := 0
	var shown_tag := ""
	var tag_changes: Array = []
	for scene_index in ContentRules.PROLOGUE_SCENES.size():
		var scene: Dictionary = ContentRules.PROLOGUE_SCENES[scene_index]
		var lines: Array = scene["lines"]
		var note_text := ""
		for line_index in lines.size():
			page_number += 1
			var line: Dictionary = lines[line_index]
			var kind := int(line["kind"])
			var speaker := int(line.get("villager", -1))
			var where := "page %d" % page_number
			assert_eq(overlay.current_page(), {"scene": scene_index, "line": line_index, "kind": kind, "text": line["text"], "page_number": page_number}, where)
			if tag_text.text != shown_tag:
				shown_tag = tag_text.text
				tag_changes.append(page_number)
			assert_eq(tag_text.text, scene["tag"], where + " scene tag")
			assert_eq(background.texture.resource_path, scene["background"], where + " background")
			assert_eq(background.modulate, PrologueStage.NIGHT_GRADE if bool(scene["night"]) else Color.WHITE, where + " night grade")
			assert_eq(overlay.find_child("Truck", true, false) != null, (scene["motion"] as Dictionary).has("truck"), where + " truck")
			assert_eq(_active_dot_indices(dots), [scene_index], where + " progress dot")
			assert_eq(continue_button.visible, page_number < page_count, where + " Continue")
			assert_eq(accept.visible, page_number == page_count, where + " Begin Day 1")
			assert_eq(narration.visible, kind == ContentRules.LineKind.NARRATION, where + " narration")
			assert_eq(scrim.visible, narration.visible, where + " scrim follows narration")
			assert_eq(dock.visible, kind == ContentRules.LineKind.DIALOGUE or kind == ContentRules.LineKind.INNER_VOICE, where + " VN dock")
			if kind == ContentRules.LineKind.NOTE:
				note_text = line["text"]
			assert_eq(note_card.visible, note_text != "", where + " note stays up until its scene changes")
			if note_text != "":
				assert_eq(note_label.text, note_text, where + " note text")
			var villager := speaker if speaker >= 0 else int(scene["portrait"])
			var shows_portrait := villager >= 0 and kind != ContentRules.LineKind.NARRATION and kind != ContentRules.LineKind.NOTE
			assert_eq(portrait.visible, shows_portrait, where + " portrait")
			if shows_portrait:
				assert_eq(portrait.texture.resource_path, "res://assets/ui/portraits/%s.png" % VillagerRules.PORTRAIT_NAMES[villager], where + " portrait art")
				assert_eq(portrait.modulate, Color.WHITE if speaker >= 0 else DialoguePanel.DIMMED, where + " speaker or listener")
			if kind == ContentRules.LineKind.NARRATION:
				assert_eq(narration.text, line["text"], where + " narration text")
			elif kind == ContentRules.LineKind.DIALOGUE:
				var expected_name := VillagerRules.display_name(speaker) if speaker >= 0 else ContentRules.OPENING_SPEAKER
				var expected_role := VillagerRules.role_label(speaker) if speaker >= 0 else ContentRules.OPENING_ROLE
				assert_eq(name_tag.get_node("Text").text, expected_name, where + " speaker name")
				assert_eq(role.text, expected_role, where + " speaker role")
				assert_eq(_dock_body(overlay).text, "“%s”" % line["text"], where + " quoted line")
			elif kind == ContentRules.LineKind.INNER_VOICE:
				assert_eq(name_tag.get_node("Text").text, ContentRules.OPENING_SPEAKER, where + " inner voice speaker")
				assert_eq(role.text, ContentRules.INNER_VOICE_LABEL, where + " inner voice pill")
				assert_eq(_dock_body(overlay).text, line["text"], where + " inner voice line")
			if page_number < page_count:
				await _press(&"ui_accept")
				assert_signal_not_emitted(overlay, "intro_acknowledged", where + " Enter only advances")
	assert_eq(tag_changes, [1, 8, 18, 38, 50, 56], "the scene tag changes only at the six scene starts")
	assert_eq(page_number, page_count)
	await _press(&"ui_accept")
	assert_signal_emit_count(overlay, "intro_acknowledged", 1, "the 58th Enter acknowledges exactly once")

func test_all_58_pages_fit_the_1080p_frame_in_english() -> void:
	await _assert_every_page_fits("en")

func test_all_58_pages_fit_the_1080p_frame_in_traditional_chinese() -> void:
	await _assert_every_page_fits("zh_TW")

func test_all_58_pages_fit_the_1080p_frame_in_japanese() -> void:
	await _assert_every_page_fits("ja")

## Walks every page with real Enter presses in one locale, checking the layout after each render.
func _assert_every_page_fits(locale: String) -> void:
	var original := TranslationServer.get_locale()
	TranslationServer.set_locale(locale)
	var overlay := _intro()
	if overlay != null:
		await _settle()
		if locale != "en":
			assert_ne(tr("Prologue"), "Prologue", "%s translations are live" % locale)
		for page_number in range(1, overlay.page_count() + 1):
			assert_eq(
				int(overlay.current_page()["page_number"]), page_number,
				"[%s] Enter reached page %d" % [locale, page_number]
			)
			_assert_page_fits(overlay, "[%s page %d]" % [locale, page_number])
			if page_number < overlay.page_count():
				await _press(&"ui_accept")
				await _settle()
	TranslationServer.set_locale(original)

## Layout checks on one rendered page: the frame, the dock above the tag, the bars, and label fit.
func _assert_page_fits(overlay: OnboardingOverlay, tag: String) -> void:
	var opening := _opening(overlay)
	var frame := Rect2(Vector2.ZERO, Vector2(1920, 1080))
	assert_eq(opening.get_global_rect(), frame, "%s the overlay fills the frame" % tag)
	for node in opening.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		assert_true(_inside(control.get_global_rect(), frame), "%s %s stays inside the frame" % [tag, control.name])
		if control is Label:
			var label := control as Label
			if label.text != "":
				assert_eq(label.get_visible_line_count(), label.get_line_count(), "%s %s shows every line of its text" % [tag, label.name])
				assert_true(label.size.y + 0.5 >= label.get_minimum_size().y, "%s %s is tall enough for its text" % [tag, label.name])
		if control is Label or control is Button:
			assert_true(_inside(control.get_global_rect(), control.get_parent_control().get_global_rect()), "%s %s stays inside its container" % [tag, control.name])
	var header := opening.find_child("Header", true, false) as Control
	var header_bottom := header.get_global_rect().end.y
	var dock := opening.find_child("Dock", true, false) as Control
	if dock.is_visible_in_tree():
		var card := opening.find_child("Card", true, false) as Control
		var name_row := opening.find_child("NameRow", true, false) as Control
		assert_gt(card.get_global_rect().position.y, header_bottom, "%s the dock top sits below the tag and dots" % tag)
		assert_gt(name_row.get_global_rect().position.y, header_bottom, "%s the name tag sits below the tag and dots" % tag)
		assert_true(_inside(_dock_body(overlay).get_global_rect(), card.get_global_rect()), "%s the dock text sits inside the dock" % tag)
		var accept := opening.find_child("Accept", true, false) as Control
		if accept.is_visible_in_tree():
			assert_true(_inside(accept.get_global_rect(), card.get_global_rect()), "%s Begin Day 1 sits inside the dock" % tag)
	var narration := opening.find_child("Narration", true, false) as Control
	if narration.is_visible_in_tree():
		var lines := narration.get_global_rect()
		assert_true(lines.position.y >= 90.0 and lines.end.y <= 990.0, "%s narration sits between the letterbox bars" % tag)
	var note_card := opening.find_child("NoteCard", true, false) as Control
	if note_card.is_visible_in_tree():
		var paper := Rect2(Vector2.ZERO, note_card.size)
		for corner: Vector2 in [paper.position, Vector2(paper.end.x, paper.position.y), paper.end, Vector2(paper.position.x, paper.end.y)]:
			var point: Vector2 = note_card.get_global_transform() * corner
			assert_true(point.y >= 90.0 and point.y <= 990.0, "%s the note card sits between the letterbox bars" % tag)
			if dock.is_visible_in_tree():
				var dock_top := (opening.find_child("Card", true, false) as Control).get_global_rect().position.y
				assert_true(point.y <= dock_top, "%s the note card stays above the dock" % tag)
		var note_text := note_card.find_child("NoteText", true, false) as Control
		assert_true(_inside(Rect2(note_text.position, note_text.size), paper), "%s the note text sits inside its card" % tag)
	var top_bar := opening.find_child("LetterboxTop", true, false) as Control
	var bottom_bar := opening.find_child("LetterboxBottom", true, false) as Control
	var skip := opening.find_child("Skip", true, false) as Control
	var continue_button := opening.find_child("Continue", true, false) as Control
	assert_true(_inside(skip.get_global_rect(), top_bar.get_global_rect()), "%s Skip sits inside the top bar" % tag)
	var targets: Array[Control] = [skip, opening.find_child("Prologue", true, false) as Control, opening.find_child("SceneTag", true, false) as Control]
	if continue_button.is_visible_in_tree():
		assert_true(_inside(continue_button.get_global_rect(), bottom_bar.get_global_rect()), "%s Continue sits inside the bottom bar" % tag)
		targets.append(continue_button)
	for first in targets.size():
		for second in range(first + 1, targets.size()):
			var shared := targets[first].get_global_rect().intersection(targets[second].get_global_rect())
			assert_false(shared.has_area(), "%s %s and %s do not overlap" % [tag, targets[first].name, targets[second].name])

## True when inner lies inside outer, with half a pixel of slack for layout rounding.
func _inside(inner: Rect2, outer: Rect2) -> bool:
	return (
		inner.position.x >= outer.position.x - 0.5
		and inner.position.y >= outer.position.y - 0.5
		and inner.end.x <= outer.end.x + 0.5
		and inner.end.y <= outer.end.y + 0.5
	)

func test_title_menu_rows_match_the_mockup_measurements() -> void:
	var title := _title()
	if title == null:
		return
	await _settle()
	var menu := title.get_node("Menu") as Control
	assert_not_null(menu)
	if menu == null:
		return
	var rect := menu.get_global_rect()
	assert_almost_eq(rect.position.x, 140.0, 2.0)
	assert_almost_eq(rect.position.y, 470.0, 4.0)
	assert_almost_eq(rect.size.x, 520.0, 2.0)
	var new_game := title.get_node("Menu/NewGame") as Button
	assert_not_null(new_game)
	if new_game == null:
		return
	var row_rect := new_game.get_global_rect()
	assert_true(row_rect.size.y <= 84.0 and row_rect.size.y >= 72.0, "rows read ~80px")
	var icon := new_game.get_node("Icon") as TextureRect
	assert_not_null(icon)
	if icon != null:
		assert_true(icon.get_global_rect().size.x <= 48.0, "icon reads at 48px")
	var label := new_game.get_node("Label") as Label
	assert_not_null(label)
	if label != null:
		assert_true(label.get_theme_font_size("font_size") >= 28, "menu text is 30px")
		assert_eq(label.get_theme_color("font_color"), UiStyle.CARD)
		assert_eq(label.text, "New game", "title action reads sentence case")
	var continue_label := title.get_node("Menu/Continue/Label") as Label
	assert_not_null(continue_label)
	if continue_label != null:
		assert_eq(continue_label.text, "Continue")

func test_title_rows_stay_transparent_until_selected() -> void:
	var title := _title()
	if title == null:
		return
	await _settle()
	var new_game := title.get_node("Menu/NewGame") as Button
	var continue_button := title.get_node("Menu/Continue") as Button
	assert_not_null(new_game)
	assert_not_null(continue_button)
	if new_game == null or continue_button == null:
		return
	var continue_box := continue_button.get_theme_stylebox("normal") as StyleBoxFlat
	assert_not_null(continue_box)
	if continue_box != null:
		assert_lte(
			continue_box.bg_color.a, 0.05,
			"unselected rows keep the art visible through them",
		)
	var gradient := new_game.find_child("Gradient", true, false) as Control
	assert_not_null(gradient)
	if gradient != null:
		assert_true(gradient.visible, "the selected row fills with the accent gradient")

func test_title_disabled_continue_fades_to_mockup_opacity() -> void:
	var title := _title()
	if title == null:
		return
	title.set_continue_state(false, "Save is incompatible; start a New Game.")
	await _settle()
	var continue_button := title.get_node("Menu/Continue") as Button
	assert_not_null(continue_button)
	if continue_button == null:
		return
	assert_true(continue_button.disabled)
	var label := continue_button.get_node("Label") as Label
	assert_not_null(label)
	if label != null:
		var color := label.get_theme_color("font_color")
		assert_true(
			color.a < 0.6 and color.r > 0.8,
			"disabled row fades toward the mockup's white-45",
		)

func test_title_error_status_is_the_amber_warnbar() -> void:
	var title := _title()
	if title == null:
		return
	title.set_continue_state(false, "Save is incompatible; start a New Game.")
	await _settle()
	var status := title.get_node("Menu/Status") as PanelContainer
	assert_not_null(status)
	if status == null:
		return
	assert_true(status.visible)
	var box := _stylebox(status)
	assert_not_null(box)
	if box != null:
		assert_eq(box.bg_color, UiStyle.WARN, "error reads on the amber warnbar")
	var label := status.get_node("Row/Label") as Label
	assert_not_null(label)
	if label != null:
		assert_eq(label.get_theme_color("font_color"), UiStyle.WARN_INK)
		assert_eq(label.text, "Save is incompatible; start a New Game.")

func test_title_selected_row_keycap_is_the_translucent_cap() -> void:
	var title := _title()
	if title == null:
		return
	await _settle()
	var keycap := title.get_node("Menu/NewGame/Keycap") as PanelContainer
	assert_not_null(keycap)
	if keycap == null:
		return
	assert_true(keycap.visible)
	var box := _stylebox(keycap)
	assert_not_null(box)
	if box != null:
		assert_eq(box.bg_color, UiStyle.INK, "selected keycap is the dark action keycap")
		assert_eq((keycap.get_child(0) as Label).get_theme_color("font_color"), UiStyle.CARD)

func test_title_footer_sits_at_the_screen_bottom_left() -> void:
	var title := _title()
	if title == null:
		return
	await _settle()
	var footer := title.get_node_or_null("Footer") as Control
	assert_not_null(footer, "version footer is a screen-level row, not menu text")
	if footer == null:
		return
	var rect := footer.get_global_rect()
	assert_true(rect.end.y >= 1020.0, "footer anchors to the screen bottom")
	assert_almost_eq(rect.position.x, 160.0, 4.0)
	var version := footer.find_child("Version", true, false) as Label
	assert_not_null(version)

func test_title_new_game_click_and_release_outside_cancellation() -> void:
	var title := _title()
	if title == null:
		return
	await _settle()
	var new_game := title.get_node("Menu/NewGame") as Button
	assert_not_null(new_game)
	if new_game == null:
		return
	watch_signals(title)
	await _press_and_release_outside(new_game)
	assert_signal_not_emitted(title, "new_game_requested")
	await _click(new_game)
	assert_signal_emitted(title, "new_game_requested")

func test_title_disabled_continue_click_does_not_emit() -> void:
	var title := _title()
	if title == null:
		return
	title.set_continue_state(false, "Save is incompatible; start a New Game.")
	await _settle()
	var continue_button := title.get_node("Menu/Continue") as Button
	assert_not_null(continue_button)
	if continue_button == null:
		return
	watch_signals(title)
	await _click(continue_button)
	assert_signal_not_emitted(title, "continue_requested")

func test_sentence_case_title_and_dialogue_copy_translates() -> void:
	var expected := {
		"New game": {"zh_TW": "新遊戲", "ja": "ニューゲーム"},
		"Continue": {"zh_TW": "繼續", "ja": "つづける"},
		"Title": {"zh_TW": "標題畫面", "ja": "タイトル"},
		"Close": {"zh_TW": "關閉", "ja": "閉じる"},
	}
	for locale in ["zh_TW", "ja"]:
		TranslationServer.set_locale(locale)
		for key in expected:
			assert_eq(
				tr(key), expected[key][locale], "%s translates %s" % [locale, key]
			)
		var title := _title()
		var panel := _dialogue()
		if title == null or panel == null:
			continue
		await _settle()
		var title_new := title.get_node("Menu/NewGame/Label") as Label
		var title_continue := title.get_node("Menu/Continue/Label") as Label
		assert_eq(title_new.text, "New game")
		assert_eq(title_new.atr(title_new.text), expected["New game"][locale])
		assert_eq(title_continue.text, "Continue")
		assert_eq(title_continue.atr(title_continue.text), expected["Continue"][locale])
		assert_eq(
			panel.action_text(),
			tr("Give %s") % tr("Potato"),
			"%s names the gift in sentence case without uppercasing the crop"
				% locale,
		)
		assert_eq(
			panel.action_text(),
			"送出馬鈴薯" if locale == "zh_TW" else "ジャガイモを贈る",
			"%s renders the explicit localized gift caption" % locale,
		)
		title.hide()
		panel.hide()

func test_report_header_stats_and_cards_match_the_mockup() -> void:
	var result := _report()
	if result == null:
		return
	await _settle()
	var kicker := result.find_child("Kicker", true, false) as SlantTag
	assert_not_null(kicker, "the market kicker keeps the slanted tag")
	var title_label := result.find_child("Title", true, false) as Label
	assert_not_null(title_label)
	if title_label != null:
		assert_true(
			title_label.get_theme_font_size("font_size") >= 72,
			"the report title reads at ~84px",
		)
	for index in 3:
		var card := result.find_child("Card_%d" % index, true, false) as Control
		assert_not_null(card, "stat card %d exists" % index)
		if card == null:
			continue
		var stat_rect := card.get_global_rect()
		assert_true(
			stat_rect.size.x >= 260.0,
			"stat cards are wide like the mockup rstat",
		)
		var value := card.find_child("Value", true, false) as Label
		assert_not_null(value)
		if value != null:
			assert_true(value.get_theme_font_size("font_size") >= 40, "stat value ~44px")
	var featured := result.find_child("Card_Resident", true, false) as PanelContainer
	assert_not_null(featured)
	if featured != null:
		var box := _stylebox(featured)
		assert_eq(box.border_color, UiStyle.ACCENT, "featured card outlines accent")
		assert_true(box.get_border_width(SIDE_LEFT) >= 4, "best card takes a 4px ring")

func test_report_stat_card_highlight_uses_the_gradient() -> void:
	var result := _report()
	if result == null:
		return
	await _settle()
	var highlight := result.find_child("Card_1", true, false) as Control
	assert_not_null(highlight)
	if highlight == null:
		return
	var gradient := highlight.find_child("Gradient", true, false) as TextureRect
	assert_not_null(gradient, "the shipped-value card is the gradient highlight")
	var value := highlight.find_child("Value", true, false) as Label
	assert_not_null(value)
	if value != null:
		assert_eq(value.get_theme_color("font_color"), UiStyle.CARD)

func test_report_portrait_backplates_crop_faces_intentionally() -> void:
	var result := _report()
	if result == null:
		return
	await _settle()
	for key in [&"shopkeeper", &"farmer", &"resident"]:
		var card := result.find_child(
			"Card_%s" % String(key).capitalize(), true, false
		) as PanelContainer
		assert_not_null(card, "%s card exists" % key)
		if card == null:
			continue
		var clip := card.find_child("PortraitClip", true, false) as Control
		assert_not_null(clip)
		if clip == null:
			continue
		var clip_rect := clip.get_global_rect()
		assert_true(clip_rect.size.y <= 210.0, "band height ~200 like the mockup ph")
		var backdrop := clip.find_child("Backdrop", true, false) as TextureRect
		assert_not_null(backdrop, "portrait rides a gradient backplate")
		var portrait := clip.find_child("Portrait", true, false) as TextureRect
		assert_not_null(portrait)
		if portrait == null:
			continue
		var portrait_rect := portrait.get_global_rect()
		assert_true(
			portrait_rect.end.y > clip_rect.end.y + 20.0,
			"the portrait is intentionally cropped at the band bottom",
		)
		var name_label := card.find_child("Name", true, false) as Label
		assert_not_null(name_label)
		if name_label != null:
			assert_true(
				name_label.get_theme_font_size("font_size") >= 24, "name reads 26px"
			)

## HPA-1271: one action, Start 1 April, in place of New game and Title.
func test_report_start_pill_is_a_native_button() -> void:
	var report := _report()
	if report == null:
		return
	await _settle()
	assert_null(report.find_child("NewGame", true, false), "the run never ends")
	assert_null(report.find_child("ReturnToTitle", true, false))
	assert_null(report.find_child("SavePill", true, false))
	var start := report.get_node("Actions/Start") as Button
	assert_not_null(start)
	if start == null:
		return
	assert_not_null(start.find_child("Pill", true, false), "Start is the gradient primary pill")
	assert_eq(report.report_state()["start"], "Start 1 April")
	watch_signals(report)
	await _press_and_release_outside(start)
	assert_signal_not_emitted(report, "acknowledged")
	await _click(start)
	assert_signal_emitted(report, "acknowledged")

func test_report_names_the_month_in_its_kicker_and_captions() -> void:
	var report := _report()
	if report == null:
		return
	var expected := {
		"en": ["Harvest Market · March, Year 1", ["Items shipped in March", "March earnings", "Balance"], "Start 1 April"],
		"zh_TW": ["豐收市集 · 第 1 年 3月", ["3月出貨的品項", "3月收入", "餘額"], "開始 4月1日"],
		"ja": ["収穫市 · 1年目 3月", ["3月に出荷した品物", "3月の売上", "残高"], "4月1日を始める"],
	}
	for locale in expected:
		TranslationServer.set_locale(locale)
		report.present(_report_data())
		await _settle()
		var state := report.report_state()
		assert_eq(state["kicker"], expected[locale][0], "%s kicker" % locale)
		assert_eq(state["captions"], expected[locale][1], "%s captions" % locale)
		assert_eq(state["start"], expected[locale][2], "%s start" % locale)

func test_report_enter_acknowledges() -> void:
	var report := _report()
	if report == null:
		return
	await _settle()
	watch_signals(report)
	await _press(&"ui_accept")
	assert_signal_emitted(report, "acknowledged")

func test_report_empty_stats_still_render_the_layout() -> void:
	var screen := _spawn_panel("res://scenes/ui/month_report_panel.tscn") as MonthReportPanel
	if screen == null:
		return
	screen.present(_tier_report_data(&"new_beginning"))
	screen.visible = true
	await _settle()
	var state := screen.report_state()
	assert_eq(state["stats"].size(), 3)
	var title_label := screen.find_child("Title", true, false) as Label
	assert_not_null(title_label)
	if title_label != null:
		assert_ne(title_label.text, "")

func test_report_tier_line_shows_each_title_epilogue() -> void:
	for tier in [&"new_beginning", &"promising_farmer", &"heart_of_harvest"]:
		var expected := _tier_report_data(tier)
		assert_eq(expected["tier"], tier, "fixture reaches the %s tier" % tier)
		var screen := _spawn_panel(
			"res://scenes/ui/month_report_panel.tscn"
		) as MonthReportPanel
		if screen == null:
			return
		screen.present(expected)
		screen.visible = true
		await _settle()
		var tier_line := screen.find_child("TierLine", true, false) as Label
		assert_not_null(tier_line, "%s: the result adds a tier epilogue" % tier)
		if tier_line == null:
			continue
		var state := screen.report_state()
		assert_eq(
			state["title"],
			ContentRules.RESULT_TIERS[tier]["title"],
			"%s: the existing title is unchanged" % tier,
		)
		assert_eq(
			state["tier_line"],
			ContentRules.RESULT_TIERS[tier]["epilogue"],
			"%s: the rendered epilogue comes from the tier table" % tier,
		)
		assert_ne(
			tier_line.autowrap_mode,
			TextServer.AUTOWRAP_OFF,
			"%s: the epilogue can wrap instead of clipping" % tier,
		)
		assert_eq(
			tier_line.get_visible_line_count(),
			tier_line.get_line_count(),
			"%s: the epilogue is fully displayed" % tier,
		)
		screen.visible = false

func _action_button(panel: Control) -> Button:
	var pill := panel.find_child("ActionPill", true, false) as Control
	if pill == null:
		return null
	return pill.get_parent() as Button

func _external_button() -> Button:
	var button := Button.new()
	button.name = "ExternalButton"
	button.text = "External"
	button.position = Vector2(12, 12)
	button.size = Vector2(220, 64)
	button.focus_mode = Control.FOCUS_ALL
	add_child_autoqfree(button)
	return button

func _press_keycode(
	keycode: Key,
	ctrl := false,
	alt := false,
	shift := false,
	meta := false,
) -> void:
	var press := InputEventKey.new()
	press.keycode = keycode
	press.physical_keycode = keycode
	press.pressed = true
	press.ctrl_pressed = ctrl
	press.alt_pressed = alt
	press.shift_pressed = shift
	press.meta_pressed = meta
	get_viewport().push_input(press)
	var release := InputEventKey.new()
	release.keycode = keycode
	release.physical_keycode = keycode
	release.pressed = false
	get_viewport().push_input(release)
	await get_tree().process_frame

func test_dialogue_action_pill_is_a_native_button_painting_full_hitbox() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var pill := panel.find_child("ActionPill", true, false) as Control
	assert_not_null(pill, "the painted action is still the gradient pill")
	if pill == null:
		return
	var action := _action_button(panel)
	assert_not_null(action, "the visible action is a real Button, not paint only")
	if action == null:
		return
	assert_almost_eq(
		action.get_global_rect().position,
		pill.get_global_rect().position,
		Vector2(1, 1),
		"the native hitbox covers the whole painted pill",
	)
	assert_almost_eq(
		action.get_global_rect().size,
		pill.get_global_rect().size,
		Vector2(1, 1),
		"the native hitbox covers the whole painted pill",
	)

func test_dialogue_action_pill_click_center_and_edges_gifts() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var pill := panel.find_child("ActionPill", true, false) as Control
	assert_not_null(pill)
	if pill == null:
		return
	var rect := pill.get_global_rect()
	watch_signals(panel)
	await _click_at(rect.get_center())
	assert_signal_emitted(panel, "gift_requested", "pill centre gifts")
	await _click_at(rect.position + Vector2(4, rect.size.y / 2.0))
	await _click_at(rect.end - Vector2(4, rect.size.y / 2.0))
	assert_signal_emit_count(panel, "gift_requested", 3, "both painted edges gift")

func test_dialogue_action_pill_click_emits_gift_for_selected_crop() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var pill := panel.find_child("ActionPill", true, false) as Control
	assert_not_null(pill)
	if pill == null:
		return
	watch_signals(panel)
	await _click_at(pill.get_global_rect().get_center())
	assert_signal_emitted_with_parameters(
		panel,
		"gift_requested",
		[VillagerRules.VillagerId.SHOPKEEPER, GameRules.CropKind.POTATO],
	)

func test_dialogue_action_pill_release_outside_cancels() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var pill := panel.find_child("ActionPill", true, false) as Control
	assert_not_null(pill)
	if pill == null:
		return
	watch_signals(panel)
	await _press_and_release_outside(pill)
	assert_signal_not_emitted(panel, "gift_requested")
	assert_signal_not_emitted(panel, "close_requested")
	await _click(pill)
	assert_signal_emitted(panel, "gift_requested")

func test_dialogue_action_pill_continues_lines_then_gifts() -> void:
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["First line.", "Second line."],
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": false,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		_dialogue_snapshot(),
	)
	if panel == null:
		return
	await _settle()
	assert_eq(panel.action_text(), "Continue", "multi-line Enter caption is continue")
	var pill := panel.find_child("ActionPill", true, false) as Control
	watch_signals(panel)
	await _click(pill)
	assert_eq(panel._line_index, 1, "click advances the line like Enter")
	assert_signal_not_emitted(panel, "gift_requested")
	assert_signal_not_emitted(panel, "close_requested")
	assert_eq(panel.action_text(), "Give Potato", "last line caption becomes the gift")
	await _click(pill)
	assert_signal_emitted(panel, "gift_requested")

func test_dialogue_focused_chip_caption_and_enter_agree_mid_lines() -> void:
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["First line.", "Second line."],
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": false,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		_dialogue_snapshot(),
	)
	if panel == null:
		return
	await _settle()
	var turnip := panel.gift_chip(GameRules.CropKind.TURNIP)
	turnip.grab_focus()
	await _settle()
	assert_eq(
		panel.action_text(),
		"Give Turnip",
		"the caption names the focused chip even with lines remaining",
	)
	watch_signals(panel)
	await _press_keycode(KEY_ENTER)
	assert_signal_emitted_with_parameters(
		panel,
		"gift_requested",
		[VillagerRules.VillagerId.SHOPKEEPER, GameRules.CropKind.TURNIP],
	)
	assert_signal_emit_count(panel, "gift_requested", 1)
	assert_signal_not_emitted(panel, "close_requested")

func test_dialogue_action_pill_continues_locked_sequence_while_escape_gated() -> void:
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["One.", "Two.", "Three."],
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": true,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		_dialogue_snapshot(),
	)
	if panel == null:
		return
	await _settle()
	assert_eq(panel.action_text(), "Continue")
	var pill := panel.find_child("ActionPill", true, false) as Control
	watch_signals(panel)
	await _press(&"ui_cancel")
	assert_true(panel.visible, "escape stays gated mid close-friend sequence")
	assert_signal_not_emitted(panel, "close_requested")
	await _click(pill)
	assert_eq(panel._line_index, 1)
	await _click(pill)
	assert_eq(panel._line_index, 2)
	await _press(&"ui_cancel")
	assert_signal_emitted(panel, "close_requested", "escape closes on the last line")

func test_dialogue_action_pill_closes_when_gift_already_given() -> void:
	var snapshot := _dialogue_snapshot()
	snapshot["relationships"][&"shopkeeper"]["gifted_today"] = true
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["Thanks again for earlier."],
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": false,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		snapshot,
	)
	if panel == null:
		return
	await _settle()
	assert_eq(panel.action_text(), "Close", "already-gifted Enter closes")
	var pill := panel.find_child("ActionPill", true, false) as Control
	watch_signals(panel)
	await _click(pill)
	assert_signal_emitted(panel, "close_requested")
	assert_signal_not_emitted(panel, "gift_requested")

func test_dialogue_action_pill_closes_with_zero_inventory() -> void:
	var snapshot := _dialogue_snapshot()
	snapshot["harvested"] = {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["Nothing in the bag today."],
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": false,
		},
		snapshot,
	)
	if panel == null:
		return
	await _settle()
	assert_eq(panel.action_text(), "Close", "no eligible crop means Enter closes")
	var pill := panel.find_child("ActionPill", true, false) as Control
	watch_signals(panel)
	await _click(pill)
	assert_signal_emitted(panel, "close_requested")
	assert_signal_not_emitted(panel, "gift_requested")

func test_dialogue_focus_anchors_never_intercept_mouse() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var continue_control := panel.continue_control()
	var close_control := panel.close_control()
	assert_eq(
		continue_control.mouse_filter,
		Control.MOUSE_FILTER_IGNORE,
		"the continue focus anchor cannot eat clicks",
	)
	assert_eq(
		close_control.mouse_filter,
		Control.MOUSE_FILTER_IGNORE,
		"the close focus anchor cannot eat clicks",
	)
	var pill := panel.find_child("ActionPill", true, false) as Control
	assert_not_null(pill)
	if pill == null:
		return
	watch_signals(panel)
	await _click(pill)
	assert_signal_emitted(panel, "gift_requested")
	assert_signal_not_emitted(panel, "close_requested")

func test_dialogue_action_pill_click_works_in_all_locales() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var panel := _dialogue()
		if panel == null:
			continue
		await _settle()
		var pill := panel.find_child("ActionPill", true, false) as Control
		assert_not_null(pill, "%s action pill" % locale)
		if pill == null:
			continue
		assert_ne(panel.action_text(), "", "%s caption is set" % locale)
		watch_signals(panel)
		await _click(pill)
		assert_signal_emitted(panel, "gift_requested", "%s click gifts" % locale)
		panel.hide()

func test_dialogue_final_close_friend_line_repaints_focused_chip() -> void:
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": VillagerRules.close_friend_dialogue_lines(
				VillagerRules.VillagerId.SHOPKEEPER,
			),
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": true,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		_dialogue_snapshot(),
	)
	if panel == null:
		return
	await _settle()
	var turnip := panel.gift_chip(GameRules.CropKind.TURNIP)
	var potato := panel.gift_chip(GameRules.CropKind.POTATO)
	assert_false(turnip.visible, "gifts stay suppressed on locked lines")
	var pill := panel.find_child("ActionPill", true, false) as Control
	await _click(pill)
	assert_eq(panel._line_index, 1, "last close-friend line reached")
	assert_true(turnip.visible, "the final line reopens gifts")
	turnip.grab_focus()
	await _settle()
	assert_eq(panel._selected_gift_kind, GameRules.CropKind.TURNIP)
	assert_eq(
		panel.action_text(),
		"Give Turnip",
		"caption follows the focused chip on the final line",
	)
	var turnip_box := turnip.get_theme_stylebox("normal") as StyleBoxFlat
	assert_not_null(turnip_box)
	if turnip_box != null:
		assert_eq(
			turnip_box.border_color,
			UiStyle.ACCENT,
			"focused chip repaints its accent ring",
		)
	watch_signals(panel)
	await _click(pill)
	assert_signal_emitted_with_parameters(
		panel,
		"gift_requested",
		[VillagerRules.VillagerId.SHOPKEEPER, GameRules.CropKind.TURNIP],
	)
	assert_signal_emit_count(panel, "gift_requested", 1)
	potato.grab_focus()
	await _settle()
	assert_eq(panel.action_text(), "Give Potato")

func test_dialogue_caption_and_click_follow_the_focused_action() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	assert_eq(panel.action_text(), "Give Potato")
	var pill := panel.find_child("ActionPill", true, false) as Control
	for step in range(4):
		if get_viewport().gui_get_focus_owner() == panel.close_control():
			break
		await _press(&"ui_focus_next")
	assert_eq(
		get_viewport().gui_get_focus_owner(),
		panel.close_control(),
		"Tab can reach the close anchor",
	)
	assert_eq(
		panel.action_text(),
		"Close",
		"caption tracks the anchored action once it owns focus",
	)
	watch_signals(panel)
	await _click(pill)
	assert_signal_emitted(panel, "close_requested")
	assert_signal_emit_count(panel, "close_requested", 1)
	assert_signal_not_emitted(panel, "gift_requested")
	await _press(&"ui_accept")
	assert_signal_emit_count(panel, "close_requested", 2)
	for step in range(4):
		if (
			get_viewport().gui_get_focus_owner()
			== panel.gift_chip(GameRules.CropKind.TURNIP)
		):
			break
		await _press(&"ui_focus_next")
	assert_eq(
		get_viewport().gui_get_focus_owner(),
		panel.gift_chip(GameRules.CropKind.TURNIP),
		"Tab wraps back to the first chip",
	)
	assert_eq(panel.action_text(), "Give Turnip")
	assert_eq(panel._selected_gift_kind, GameRules.CropKind.TURNIP)

func test_dialogue_disabled_chips_never_take_focus() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var pumpkin := panel.gift_chip(GameRules.CropKind.PUMPKIN)
	assert_true(pumpkin.disabled, "empty stock disables the chip")
	assert_eq(
		pumpkin.focus_mode,
		Control.FOCUS_NONE,
		"sold-out chips leave the keyboard focus chain",
	)
	for step in range(6):
		await _press_keycode(KEY_TAB)
		assert_ne(
			get_viewport().gui_get_focus_owner(),
			pumpkin,
			"Tab never lands on the sold-out chip (stop %d)" % step,
		)

func test_dialogue_enter_click_and_caption_agree_at_each_tab_stop() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var panel := _dialogue()
		if panel == null:
			continue
		await _settle()
		watch_signals(panel)
		var seen: Array = []
		for step in range(7):
			var owner := get_viewport().gui_get_focus_owner()
			if owner == null or seen.has(owner):
				break
			seen.append(owner)
			var where := "%s stop %d %s" % [locale, step, owner.name]
			var chip_index := -1
			if owner is Button and String(owner.name).begins_with("Gift_"):
				chip_index = String(owner.name).trim_prefix("Gift_").to_int()
			var gifts_before: int = get_signal_emit_count(panel, "gift_requested")
			var closes_before: int = get_signal_emit_count(panel, "close_requested")
			await _press_keycode(KEY_ENTER)
			if owner == panel.close_control():
				assert_eq(
					panel.action_text(), "Close",
					"%s caption matches the anchored action" % where,
				)
				assert_eq(
					get_signal_emit_count(panel, "close_requested"),
					closes_before + 1,
					"%s Enter closes once" % where,
				)
				assert_eq(
					get_signal_emit_count(panel, "gift_requested"),
					gifts_before,
					"%s Enter never gifts" % where,
				)
			elif chip_index >= 0:
				var expected := (
					tr("Give %s")
					% tr(GameRules.crop_display_name(chip_index))
				)
				assert_eq(
					panel.action_text(), expected,
					"%s caption names the focused crop" % where,
				)
				var gifts_after: int = get_signal_emit_count(
					panel, "gift_requested"
				)
				assert_eq(
					gifts_after, gifts_before + 1,
					"%s Enter gifts exactly once" % where,
				)
				var params: Array = get_signal_parameters(
					panel, "gift_requested", gifts_after - 1
				)
				assert_eq(
					params,
					[VillagerRules.VillagerId.SHOPKEEPER, chip_index],
					"%s Enter gifts the focused crop" % where,
				)
				assert_eq(
					get_signal_emit_count(panel, "close_requested"),
					closes_before,
					"%s Enter never closes" % where,
				)
			await _press_keycode(KEY_TAB)
		panel.hide()

func test_dialogue_stock_change_releases_focus_from_a_disabled_chip() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var turnip := panel.gift_chip(GameRules.CropKind.TURNIP)
	turnip.grab_focus()
	await _settle()
	assert_eq(get_viewport().gui_get_focus_owner(), turnip)
	var snapshot := _dialogue_snapshot()
	snapshot["harvested"] = {&"turnip": 0, &"potato": 2, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
	panel.present(
		VillagerRules.VillagerId.SHOPKEEPER,
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": [
				"You stopped asking which seeds are best. Now you ask which are right.",
			],
			"points_gained": 1,
			"gift_reaction": &"",
			"close_friend_sequence": false,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		snapshot,
	)
	await _settle()
	assert_true(turnip.disabled, "empty stock disables the chip")
	var owner := get_viewport().gui_get_focus_owner()
	assert_ne(owner, turnip, "focus cannot linger on the now-disabled chip")
	assert_eq(
		owner,
		panel.gift_chip(GameRules.CropKind.POTATO),
		"focus lands on the next live gift",
	)
	assert_eq(panel.action_text(), "Give Potato")
	watch_signals(panel)
	await _press_keycode(KEY_ENTER)
	assert_signal_emitted_with_parameters(
		panel,
		"gift_requested",
		[VillagerRules.VillagerId.SHOPKEEPER, GameRules.CropKind.POTATO],
	)

func test_dialogue_zero_inventory_enter_closes_from_the_anchor() -> void:
	var snapshot := _dialogue_snapshot()
	snapshot["harvested"] = {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["Nothing in the bag today."],
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": false,
		},
		snapshot,
	)
	if panel == null:
		return
	await _settle()
	assert_eq(
		get_viewport().gui_get_focus_owner(),
		panel.close_control(),
		"empty bag focuses the close anchor",
	)
	assert_eq(panel.action_text(), "Close")
	for step in range(4):
		await _press_keycode(KEY_TAB)
		var owner := get_viewport().gui_get_focus_owner()
		for kind in GameRules.CropKind.size():
			assert_ne(
				owner,
				panel.gift_chip(kind),
				"no disabled chip is reachable (stop %d)" % step,
			)
	watch_signals(panel)
	await _press_keycode(KEY_ENTER)
	assert_signal_emitted(panel, "close_requested")
	assert_signal_not_emitted(panel, "gift_requested")

func test_dialogue_released_close_intent_keeps_pill_click_congruent() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var panel := _dialogue()
		if panel == null:
			continue
		await _settle()
		var anchor := panel.close_control()
		for step in range(4):
			if get_viewport().gui_get_focus_owner() == anchor:
				break
			await _press_keycode(KEY_TAB)
		assert_eq(
			get_viewport().gui_get_focus_owner(),
			anchor,
			"%s Tab reaches the Close anchor" % locale,
		)
		assert_eq(panel.action_text(), "Close")
		anchor.release_focus()
		await _settle()
		assert_ne(
			get_viewport().gui_get_focus_owner(),
			anchor,
			"%s focus is really released" % locale,
		)
		assert_eq(
			panel.action_text(),
			"Close",
			"%s the painted caption keeps the chosen intent" % locale,
		)
		watch_signals(panel)
		await _click(_action_button(panel))
		assert_eq(
			get_signal_emit_count(panel, "close_requested"),
			1,
			"%s clicking the CLOSE pill closes exactly once" % locale,
		)
		assert_eq(
			get_signal_emit_count(panel, "gift_requested"),
			0,
			"%s no crop is consumed by a CLOSE caption" % locale,
		)
		panel.hide()

func test_dialogue_released_focus_enter_dispatches_the_painted_action() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	panel.close_control().grab_focus()
	await _settle()
	assert_eq(panel.action_text(), "Close")
	panel.close_control().release_focus()
	await _settle()
	watch_signals(panel)
	await _press_keycode(KEY_ENTER)
	assert_eq(
		get_signal_emit_count(panel, "close_requested"),
		1,
		"Enter with no focus still performs the painted action",
	)
	assert_eq(
		get_signal_emit_count(panel, "gift_requested"),
		0,
		"Enter with no focus never gifts",
	)

func test_dialogue_released_gift_choice_keeps_pill_click_congruent() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	panel.close_control().grab_focus()
	await _settle()
	panel.close_control().release_focus()
	var turnip := panel.gift_chip(GameRules.CropKind.TURNIP)
	turnip.grab_focus()
	await _settle()
	assert_eq(panel.action_text(), "Give Turnip")
	turnip.release_focus()
	await _settle()
	assert_eq(
		panel.action_text(),
		"Give Turnip",
		"the newest chosen action survives focus release",
	)
	watch_signals(panel)
	await _click(_action_button(panel))
	assert_signal_emitted_with_parameters(
		panel,
		"gift_requested",
		[VillagerRules.VillagerId.SHOPKEEPER, GameRules.CropKind.TURNIP],
	)
	assert_signal_not_emitted(panel, "close_requested")

func test_dialogue_window_focus_out_keeps_caption_click_and_enter_congruent() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	panel.close_control().grab_focus()
	await _settle()
	assert_eq(panel.action_text(), "Close")
	get_window().propagate_notification(NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	await _settle()
	assert_eq(
		panel.action_text(),
		"Close",
		"the caption survives a window focus transition",
	)
	watch_signals(panel)
	await _click(_action_button(panel))
	assert_eq(
		get_signal_emit_count(panel, "close_requested"),
		1,
		"click still performs the painted action after the transition",
	)
	assert_eq(get_signal_emit_count(panel, "gift_requested"), 0)

func test_dialogue_close_friend_locked_line_released_enter_continues() -> void:
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": VillagerRules.close_friend_dialogue_lines(
				VillagerRules.VillagerId.SHOPKEEPER,
			),
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": true,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		_dialogue_snapshot(),
	)
	if panel == null:
		return
	await _settle()
	assert_eq(panel.action_text(), "Continue")
	panel.continue_control().release_focus()
	await _settle()
	assert_eq(
		panel.action_text(),
		"Continue",
		"released focus keeps the locked-line continue intent",
	)
	watch_signals(panel)
	await _press_keycode(KEY_ENTER)
	assert_eq(panel._line_index, 1, "no-focus Enter advances the locked line")
	assert_signal_not_emitted(panel, "close_requested", "Esc gating is not bypassed")
	assert_signal_not_emitted(panel, "gift_requested")

func test_dialogue_hidden_panel_ignores_released_focus_enter() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	panel.close_control().grab_focus()
	await _settle()
	panel.close_control().release_focus()
	panel.visible = false
	watch_signals(panel)
	await _press_keycode(KEY_ENTER)
	assert_signal_not_emitted(panel, "close_requested")
	assert_signal_not_emitted(panel, "gift_requested")

func test_dialogue_external_focus_enter_dispatches_remembered_close() -> void:
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		var panel := _dialogue()
		if panel == null:
			continue
		await _settle()
		panel.close_control().grab_focus()
		await _settle()
		assert_eq(panel.action_text(), "Close")
		var external := _external_button()
		external.grab_focus()
		await _settle()
		assert_eq(
			get_viewport().gui_get_focus_owner(),
			external,
			"%s external button owns focus" % locale,
		)
		watch_signals(panel)
		watch_signals(external)
		await _press_keycode(KEY_ENTER)
		assert_eq(
			get_signal_emit_count(external, "pressed"),
			0,
			"%s external button never fires under the modal" % locale,
		)
		assert_eq(
			get_signal_emit_count(panel, "close_requested"),
			1,
			"%s Enter performs the painted CLOSE exactly once" % locale,
		)
		assert_eq(get_signal_emit_count(panel, "gift_requested"), 0)
		external.hide()
		panel.hide()

func test_dialogue_external_focus_enter_dispatches_remembered_gift() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var turnip := panel.gift_chip(GameRules.CropKind.TURNIP)
	turnip.grab_focus()
	await _settle()
	assert_eq(panel.action_text(), "Give Turnip")
	var external := _external_button()
	external.grab_focus()
	await _settle()
	watch_signals(panel)
	watch_signals(external)
	await _press_keycode(KEY_ENTER)
	assert_eq(
		get_signal_emit_count(external, "pressed"),
		0,
		"external button never fires under the modal",
	)
	var gifts: int = get_signal_emit_count(panel, "gift_requested")
	assert_eq(gifts, 1, "Enter performs the painted gift exactly once")
	var params: Array = get_signal_parameters(panel, "gift_requested", gifts - 1)
	assert_eq(
		params,
		[VillagerRules.VillagerId.SHOPKEEPER, GameRules.CropKind.TURNIP],
		"Enter gifts the chosen crop",
	)
	assert_eq(get_signal_emit_count(panel, "close_requested"), 0)

func test_dialogue_external_focus_enter_continues_locked_line() -> void:
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": VillagerRules.close_friend_dialogue_lines(
				VillagerRules.VillagerId.SHOPKEEPER,
			),
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": true,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		_dialogue_snapshot(),
	)
	if panel == null:
		return
	await _settle()
	assert_eq(panel.action_text(), "Continue")
	assert_eq(
		get_viewport().gui_get_focus_owner(),
		panel.continue_control(),
		"locked line focuses the continue anchor",
	)
	var external := _external_button()
	external.grab_focus()
	await _settle()
	assert_eq(
		get_viewport().gui_get_focus_owner(),
		external,
		"external button owns focus",
	)
	watch_signals(panel)
	watch_signals(external)
	await _press_keycode(KEY_ENTER)
	assert_eq(
		get_signal_emit_count(external, "pressed"),
		0,
		"external button never fires under the modal",
	)
	assert_eq(panel._line_index, 1, "Enter advances the locked line")
	assert_signal_not_emitted(panel, "close_requested", "Esc gating is not bypassed")
	assert_signal_not_emitted(panel, "gift_requested")

func test_dialogue_internal_focus_still_activates_native_button() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var turnip := panel.gift_chip(GameRules.CropKind.TURNIP)
	turnip.grab_focus()
	await _settle()
	var external := _external_button()
	turnip.grab_focus()
	await _settle()
	assert_eq(get_viewport().gui_get_focus_owner(), turnip)
	watch_signals(panel)
	watch_signals(external)
	await _press_keycode(KEY_ENTER)
	var gifts: int = get_signal_emit_count(panel, "gift_requested")
	assert_eq(gifts, 1, "Enter still presses the focused chip natively")
	var params: Array = get_signal_parameters(
		panel, "gift_requested", gifts - 1
	)
	assert_eq(
		params,
		[VillagerRules.VillagerId.SHOPKEEPER, GameRules.CropKind.TURNIP],
		"Enter gifts the focused chip",
	)
	assert_eq(get_signal_emit_count(external, "pressed"), 0)
	assert_signal_not_emitted(panel, "close_requested")

func test_dialogue_hidden_panel_lets_external_button_take_enter() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	var external := _external_button()
	external.grab_focus()
	await _settle()
	panel.visible = false
	watch_signals(panel)
	watch_signals(external)
	await _press_keycode(KEY_ENTER)
	assert_eq(
		get_signal_emit_count(external, "pressed"),
		1,
		"a hidden dialogue releases Enter to the outside world",
	)
	assert_signal_not_emitted(panel, "close_requested")
	assert_signal_not_emitted(panel, "gift_requested")

func test_dialogue_gift_number_keys_ignore_modifiers() -> void:
	var panel := _dialogue()
	if panel == null:
		return
	await _settle()
	watch_signals(panel)
	await _press_keycode(KEY_1, true)
	await _press_keycode(KEY_1, false, true)
	await _press_keycode(KEY_1, false, false, true)
	await _press_keycode(KEY_1, false, false, false, true)
	assert_signal_not_emitted(panel, "gift_requested", "modified number keys do not gift")
	await _press_keycode(KEY_1)
	assert_signal_emitted(panel, "gift_requested", "plain number key gifts")

func test_title_warning_label_is_20px_and_stays_clear_of_menu() -> void:
	var title := _title()
	if title == null:
		return
	var window := get_window()
	for window_size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
		window.size = window_size
		for locale in LOCALES:
			TranslationServer.set_locale(locale)
			title.set_continue_state(
				false, "Save is incompatible; start a New Game."
			)
			await _settle()
			var where := "%s %s" % [window_size, locale]
			var status := title.find_child("Status", true, false) as PanelContainer
			assert_not_null(status, "%s: warnbar exists" % where)
			var label := (
				status.find_child("Label", true, false) as Label if status != null else null
			)
			assert_not_null(label, "%s: warning label exists" % where)
			if label == null:
				continue
			assert_gte(
				label.get_theme_font_size("font_size"), 20,
				"%s: warning type is at least 20px native" % where,
			)
			assert_ne(
				label.autowrap_mode,
				TextServer.AUTOWRAP_OFF,
				"%s: long warnings wrap inside the pill" % where,
			)
			var canvas := _canvas(title)
			var pill_rect := status.get_global_rect()
			var label_rect := label.get_global_rect()
			assert_true(
				canvas.encloses(pill_rect),
				"%s: warnbar stays inside the screen" % where,
			)
			assert_true(
				pill_rect.encloses(label_rect),
				"%s: warning text stays inside the pill" % where,
			)
			for row_name in ["NewGame", "Continue"]:
				var row := title.find_child(row_name, true, false) as Control
				if row != null:
					assert_false(
						pill_rect.intersects(row.get_global_rect()),
						"%s: warnbar stays clear of %s" % [where, row_name],
					)
	window.size = UiSettings.WINDOW_SIZE
	await _settle()

func test_report_featured_card_paints_its_ring_over_the_portrait_band() -> void:
	var screen := _report()
	if screen == null:
		return
	await _settle()
	var state := screen.report_state()
	var featured: Dictionary = state["featured"]
	var featured_key := ""
	for key in featured.keys():
		if featured[key]:
			featured_key = String(key)
	assert_ne(featured_key, "", "one card is featured")
	for id in range(VillagerRules.VillagerId.size()):
		var key := VillagerRules.villager_key(id)
		var card := screen.find_child(
			"Card_%s" % String(key).capitalize(), true, false
		) as PanelContainer
		assert_not_null(card, "%s card exists" % key)
		if card == null:
			continue
		var frame := card.find_child("Frame", true, false) as PanelContainer
		var where := "card %s" % key
		if key == featured_key:
			assert_not_null(
				frame,
				"%s: the featured accent ring survives the portrait band" % where,
			)
			if frame == null:
				continue
			assert_true(frame.visible, "%s: ring is painted" % where)
			assert_almost_eq(
				frame.get_global_rect().position,
				card.get_global_rect().position,
				Vector2(1, 1),
				"%s: ring hugs the card edge" % where,
			)
			assert_almost_eq(
				frame.get_global_rect().size,
				card.get_global_rect().size,
				Vector2(1, 1),
				"%s: ring hugs the card edge" % where,
			)
			var clip := card.find_child("PortraitClip", true, false) as Control
			if clip != null:
				var band_top := clip.get_global_rect().position.y + 2.0
				assert_true(
					frame.get_global_rect().has_point(
						Vector2(card.get_global_rect().get_center().x, band_top)
					),
					"%s: ring spans the band that used to hide it" % where,
				)
			var frame_box := frame.get_theme_stylebox("panel") as StyleBoxFlat
			assert_not_null(frame_box)
			if frame_box != null:
				assert_gte(
					frame_box.border_width_top, 4,
					"%s: ring keeps the accent weight" % where,
				)
				assert_eq(
					frame_box.border_color, UiStyle.ACCENT,
					"%s: ring keeps the accent colour" % where,
				)
		elif frame != null:
			assert_false(
				frame.visible,
				"%s: non-featured cards keep the plain border only" % where,
			)

func test_report_start_pill_stays_clear_of_the_cards() -> void:
	var screen := _report()
	if screen == null:
		return
	var window := get_window()
	for window_size in [UiSettings.WINDOW_SIZE, UiSettings.MIN_WINDOW_SIZE]:
		window.size = window_size
		for locale in LOCALES:
			TranslationServer.set_locale(locale)
			screen.present(_report_data())
			await _settle()
			var where := "%s %s" % [window_size, locale]
			var canvas := _canvas(screen)
			var actions := screen.find_child("Actions", true, false) as Control
			var cards := screen.find_child("Cards", true, false) as Control
			assert_not_null(actions, "%s: actions exist" % where)
			assert_not_null(cards, "%s: villager cards exist" % where)
			if actions == null or cards == null:
				continue
			assert_true(canvas.encloses(actions.get_global_rect()), "%s: Start stays on screen" % where)
			assert_false(
				cards.get_global_rect().intersects(actions.get_global_rect()),
				"%s: villager cards stay clear of the Start pill" % where,
			)
	window.size = UiSettings.WINDOW_SIZE
	await _settle()

func test_dialogue_locked_close_friend_hides_the_gated_esc_hint() -> void:
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["One.", "Two.", "Three."],
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": true,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		_dialogue_snapshot(),
	)
	if panel == null:
		return
	await _settle()
	var leave_row := panel.find_child("LeaveRow", true, false) as Control
	var esc_text := panel.find_child("EscText", true, false) as Label
	assert_not_null(leave_row, "the Esc leave hint row exists")
	assert_not_null(esc_text, "the Esc hint label exists")
	if leave_row == null or esc_text == null:
		return
	assert_false(
		leave_row.is_visible_in_tree(),
		"Esc is gated on locked close-friend lines, so its hint must not show",
	)
	watch_signals(panel)
	await _press(&"ui_cancel")
	assert_signal_not_emitted(
		panel, "close_requested", "Esc stays gated on the locked line"
	)
	var pill := panel.find_child("ActionPill", true, false) as Control
	await _click(pill)
	assert_eq(panel._line_index, 1)
	assert_false(
		leave_row.is_visible_in_tree(),
		"the middle line keeps the gated Esc hint hidden",
	)
	await _press(&"ui_cancel")
	assert_signal_not_emitted(panel, "close_requested")
	await _click(pill)
	assert_eq(panel._line_index, 2)
	assert_true(
		leave_row.is_visible_in_tree(),
		"the final line restores the leave hint",
	)
	assert_eq(
		esc_text.text, "leave",
		"the restored hint names Esc's real behavior",
	)
	await _press(&"ui_cancel")
	assert_signal_emitted(
		panel, "close_requested", "Esc really leaves on the final line"
	)

func test_dialogue_unlocked_lines_keep_the_truthful_leave_hint() -> void:
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["One.", "Two."],
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": false,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		_dialogue_snapshot(),
	)
	if panel == null:
		return
	await _settle()
	var leave_row := panel.find_child("LeaveRow", true, false) as Control
	var esc_text := panel.find_child("EscText", true, false) as Label
	assert_not_null(leave_row)
	assert_not_null(esc_text)
	if leave_row == null or esc_text == null:
		return
	assert_true(
		leave_row.is_visible_in_tree(),
		"unlocked lines keep the leave hint, and Esc works there",
	)
	assert_eq(esc_text.text, "leave")
	watch_signals(panel)
	await _press(&"ui_cancel")
	assert_signal_emitted(
		panel, "close_requested", "the hint is truthful: Esc closes"
	)

func test_freeing_dialogue_before_first_frame_skips_deferred_chip_sync() -> void:
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["First line.", "Second line."],
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": false,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		_dialogue_snapshot(),
	)
	if panel == null:
		return
	panel.free()
	await _settle()
	pass_test("the deferred gift-chip size sync skipped its freed captures")

func test_dialogue_gift_hint_hides_after_todays_gift() -> void:
	var snapshot := _dialogue_snapshot()
	snapshot["relationships"][&"shopkeeper"]["gifted_today"] = true
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["Already got yours."],
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": false,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		snapshot,
	)
	if panel == null:
		return
	await _settle()
	var keys := panel.find_child("GiftKeys", true, false) as Control
	var choose := panel.find_child("ChooseGift", true, false) as Control
	assert_not_null(keys)
	assert_not_null(choose)
	if keys != null:
		assert_false(keys.visible, "a spent gift day hides the A/D hint")
	if choose != null:
		assert_false(choose.visible, "a spent gift day hides choose gift")

func test_dialogue_gift_hint_hides_on_locked_close_friend_lines() -> void:
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["Locked first.", "Locked second."],
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": true,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		_dialogue_snapshot(),
	)
	if panel == null:
		return
	await _settle()
	var keys := panel.find_child("GiftKeys", true, false) as Control
	var choose := panel.find_child("ChooseGift", true, false) as Control
	assert_not_null(keys)
	assert_not_null(choose)
	if keys != null:
		assert_false(keys.visible, "locked lines hide the A/D hint")
	if choose != null:
		assert_false(choose.visible, "locked lines hide choose gift")

func test_dialogue_gift_hint_hides_with_zero_inventory() -> void:
	var snapshot := _dialogue_snapshot()
	snapshot["harvested"] = {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
	var panel := _present_dialogue(
		{
			"code": GameRules.CommandCode.VILLAGER_TALKED,
			"lines": ["Nothing to offer."],
			"points_gained": 0,
			"gift_reaction": &"",
			"close_friend_sequence": false,
			"selected_crop_kind": GameRules.CropKind.POTATO,
		},
		snapshot,
	)
	if panel == null:
		return
	await _settle()
	var keys := panel.find_child("GiftKeys", true, false) as Control
	var choose := panel.find_child("ChooseGift", true, false) as Control
	assert_not_null(keys)
	assert_not_null(choose)
	if keys != null:
		assert_false(keys.visible, "empty hands hide the A/D hint")
	if choose != null:
		assert_false(choose.visible, "empty hands hide choose gift")
