extends GutTest
## Rendered WCAG 4.5:1 contrast coverage across every phone screen, world card,
## overlay, title screen, and HUD element after a real refresh (PHX-83).

const WORLD_BACKDROP := Color("3f5f35")
const DARK_BACKDROP := Color("141a2b")
const TITLE_BACKDROP := Color("1a1528")

func _spawn(scene_path: String) -> Control:
	get_window().size = UiSettings.WINDOW_SIZE
	var node := (load(scene_path) as PackedScene).instantiate() as Control
	assert_not_null(node, scene_path)
	add_child_autoqfree(node)
	node.visible = true
	return node

func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

func _assert_contrast(
	root: Control,
	label_name: String,
	backdrop: Color = UiStyle.PAGE,
	exempt_paths: Array[String] = [],
	skip_dimmed_rows: bool = false,
) -> void:
	var failures := ContrastCheck.audit(
		root, backdrop, ContrastCheck.MIN_RATIO, exempt_paths, skip_dimmed_rows
	)
	if not failures.is_empty():
		var lines: Array[String] = []
		for f in failures:
			lines.append(
				"%s (%s) fg=%s bg=%s ratio=%.2f"
				% [f["path"], f["text"], f["fg"], f["bg"], float(f["ratio"])]
			)
		assert_true(false, "%s contrast < 4.5:1:\n%s" % [label_name, "\n".join(lines)])
	else:
		assert_true(true, "%s contrast >= 4.5:1" % label_name)

func _rich_session() -> GameSession:
	var session := GameSession.new(func() -> float: return 0.9)
	var state := session.state()
	state["day"] = 31
	state["time_minutes"] = 18 * 60
	state["money"] = 25000
	state["intro_acknowledged"] = true
	state["weather_history"] = []
	for _i in 31:
		state["weather_history"].append(GameRules.weather_key(GameRules.Weather.SUNNY))
	state["bag"] = {
		&"turnip_seeds": 5,
		&"tomato_seeds": 4,
		&"turnip": 3,
		&"potato": 2,
		&"wood": 10,
		&"stone": 10,
	}
	state["warehouse"] = {
		&"corn_seeds": 4,
		&"wood": 20,
		&"stone": 12,
	}
	state["seed_slots"] = [
		&"turnip_seeds", &"potato_seeds", &"tomato_seeds", &"", &"", &"", &"", &"",
	]
	state["picked_slot"] = 0
	state["pending_shipment"][&"turnip"] = 3
	state["shipped"][&"turnip"] = 5
	state["shipped"][&"potato"] = 2
	state["month_shipped"][&"turnip"] = 5
	state["month_shipped"][&"potato"] = 2
	state["story"] = {&"s1_chat": 1, &"s2_chat": 1}
	state["messages_read"] = 0
	state["parcel"] = {&"komatsuna_seeds": 2}
	state["farm"][0]["tilled"] = true
	state["farm"][0]["crop"] = {
		"kind": &"turnip", "growth": 2, "dry_nights": 0, "watered_today": true,
	}
	assert_eq(SessionStateValidator.state_error(state), "")
	assert_true(session.restore_state(state))
	return session

## The checker itself: a label on a Button is measured against the Button's own
## fill, and one over a painting against the painting's pixels.
func test_checker_sees_button_fills_and_textures() -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.CARD))
	add_child_autoqfree(card)
	var button := Button.new()
	button.custom_minimum_size = Vector2(200, 60)
	button.add_theme_stylebox_override("normal", UiStyle.card(UiStyle.INK))
	button.add_child(UiStyle.label("On a button", 20, UiStyle.INK))
	card.add_child(button)
	await _settle()
	assert_eq(ContrastCheck.audit(card).size(), 1, "ink text on an ink button fails")
	button.disabled = true
	assert_eq(ContrastCheck.audit(card).size(), 0, "a disabled button is exempt")

	var screen := Control.new()
	add_child_autoqfree(screen)
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(UiStyle.CARD)
	var painting := TextureRect.new()
	painting.texture = ImageTexture.create_from_image(image)
	painting.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	painting.size = Vector2(400, 200)
	screen.add_child(painting)
	screen.add_child(UiStyle.label("On a painting", 20, UiStyle.CARD))
	await _settle()
	assert_eq(
		ContrastCheck.audit(screen, UiStyle.INK).size(), 1, "white text on a white painting fails"
	)

func test_pause_home_and_controls_contrast() -> void:
	var panel := _spawn("res://scenes/ui/pause_panel.tscn") as PausePanel
	panel.set_status_time("18:00")
	panel.set_day_weather(1, &"sunny")
	panel.set_unread(2)
	await _settle()
	_assert_contrast(panel, "PausePanel home", DARK_BACKDROP)
	panel.show_controls()
	await _settle()
	_assert_contrast(panel, "PausePanel controls", DARK_BACKDROP)

func test_settings_panel_contrast() -> void:
	var panel := _spawn("res://scenes/ui/settings_panel.tscn") as SettingsPanel
	panel.present(UiSettings.new())
	await _settle()
	_assert_contrast(panel, "SettingsPanel")

func test_bag_panel_tabs_and_sheet_contrast() -> void:
	var session := _rich_session()
	var panel := _spawn("res://scenes/ui/bag_panel.tscn") as BagPanel
	panel.present(session.snapshot())
	await _settle()
	_assert_contrast(panel, "BagPanel Bag tab")
	panel.open_sheet()
	await _settle()
	_assert_contrast(panel, "BagPanel sheet")
	panel.close_sheet()
	panel.select_tab(BagPanel.Tab.WAREHOUSE)
	await _settle()
	_assert_contrast(panel, "BagPanel Warehouse tab")

func test_almanac_panel_contrast() -> void:
	var session := _rich_session()
	var panel := _spawn("res://scenes/ui/almanac_panel.tscn") as AlmanacPanel
	panel.present(session.snapshot())
	await _settle()
	_assert_contrast(panel, "AlmanacPanel")

func test_calendar_panel_contrast() -> void:
	var session := _rich_session()
	var panel := _spawn("res://scenes/ui/calendar_panel.tscn") as CalendarPanel
	panel.present(session.snapshot())
	await _settle()
	_assert_contrast(panel, "CalendarPanel market today + past days")

func test_kumo_mart_panel_and_sheet_contrast() -> void:
	var session := _rich_session()
	var panel := _spawn("res://scenes/ui/kumo_mart_panel.tscn") as KumoMartPanel
	panel.present(session.snapshot())
	await _settle()
	_assert_contrast(panel, "KumoMartPanel grid", UiStyle.KUMO_PAGE)
	panel.open_sheet()
	await _settle()
	_assert_contrast(panel, "KumoMartPanel sheet", UiStyle.KUMO_PAGE)

func test_messages_panel_contrast() -> void:
	var session := _rich_session()
	var panel := _spawn("res://scenes/ui/messages_panel.tscn") as MessagesPanel
	panel.present(session.snapshot())
	await _settle()
	_assert_contrast(panel, "MessagesPanel")

func test_sleep_and_morning_summary_contrast() -> void:
	var session := _rich_session()
	var sleep := _spawn("res://scenes/ui/sleep_panel.tscn") as SleepPanel
	sleep.present(session.snapshot())
	await _settle()
	_assert_contrast(sleep, "SleepPanel", DARK_BACKDROP)

	var summary := _spawn("res://scenes/ui/morning_summary_panel.tscn") as MorningSummaryPanel
	summary.present({
		"completed_day": 1,
		"next_day": 2,
		"next_weather": &"sunny",
		"crops_advanced": 1,
		"crops_matured": 0,
		"crops_withered": 1,
		"shipments": [{"item": &"turnip", "quantity": 3, "amount": 240}],
		"delivered": [{"item": &"turnip_seeds", "quantity": 2, "warehoused": 0}],
		"total_earned": 240,
		"money_after": 25240,
	})
	summary.set_save_status(&"saved")
	await _settle()
	_assert_contrast(summary, "MorningSummaryPanel saved")
	summary.set_save_status(&"error", "Disk full")
	await _settle()
	_assert_contrast(summary, "MorningSummaryPanel error")

func test_world_cards_contrast() -> void:
	var session := _rich_session()
	var snap := session.snapshot()

	var shop := _spawn("res://scenes/ui/shop_panel.tscn") as ShopPanel
	shop.present(snap)
	await _settle()
	_assert_contrast(shop, "ShopPanel", WORLD_BACKDROP, [], true)

	var shipping := _spawn("res://scenes/ui/shipping_panel.tscn") as ShippingPanel
	shipping.present(snap)
	await _settle()
	_assert_contrast(shipping, "ShippingPanel", WORLD_BACKDROP, [], true)

	var workbench := _spawn("res://scenes/ui/workbench_panel.tscn") as WorkbenchPanel
	workbench.present(snap)
	await _settle()
	_assert_contrast(workbench, "WorkbenchPanel", WORLD_BACKDROP, [], true)

	var truck := _spawn("res://scenes/ui/truck_panel.tscn") as TruckPanel
	truck.open_panel(snap)
	await _settle()
	_assert_contrast(truck, "TruckPanel", WORLD_BACKDROP)

	var market := _spawn("res://scenes/ui/market_confirm_panel.tscn") as MarketConfirmPanel
	market.present(snap)
	await _settle()
	_assert_contrast(market, "MarketConfirmPanel", WORLD_BACKDROP)

	var decorate := _spawn("res://scenes/ui/decorate_panel.tscn") as DecoratePanel
	decorate.present(snap)
	await _settle()
	_assert_contrast(decorate, "DecoratePanel", WORLD_BACKDROP)

func test_dialogue_story_report_prologue_travel_title_contrast() -> void:
	var session := _rich_session()
	var snap := session.snapshot()

	var dialogue := _spawn("res://scenes/ui/dialogue_panel.tscn") as DialoguePanel
	dialogue.present(
		VillagerRules.VillagerId.FARMER,
		{"lines": ["Fresh from the soil."], "points_gained": 1},
		snap,
	)
	await _settle()
	assert_string_contains(dialogue.current_line_text(), "Fresh from the soil.")
	assert_ne(dialogue.feedback_text(), "")
	_assert_contrast(dialogue, "DialoguePanel", WORLD_BACKDROP)

	var report_snap := snap.duplicate(true)
	report_snap["pending_morning_summary"] = {
		"completed_day": 31,
		"next_day": 32,
		"month_shipped": snap["month_shipped"],
	}
	var report := _spawn("res://scenes/ui/month_report_panel.tscn") as MonthReportPanel
	report.present(ContentRules.build_month_report(report_snap))
	await _settle()
	_assert_contrast(report, "MonthReportPanel", DARK_BACKDROP)

	var story := _spawn("res://scenes/ui/story_scene_panel.tscn") as StoryScenePanel
	story.animate = false
	story.present(
		{
			"id": &"contrast_test",
			"chapter": 1,
			"lines": [
				{"kind": ContentRules.LineKind.DIALOGUE, "speaker": 0, "text": "Morning."},
				{"kind": ContentRules.LineKind.INNER_VOICE, "speaker": -1, "text": "Quiet here."},
			],
		},
		1,
		360,
		GameRules.MapId.FARM,
	)
	await _settle()
	_assert_contrast(story, "StoryScenePanel speech", WORLD_BACKDROP)
	story._player.advance()
	await _settle()
	_assert_contrast(story, "StoryScenePanel thought", WORLD_BACKDROP)

	var onboarding := _spawn("res://scenes/ui/onboarding_overlay.tscn") as OnboardingOverlay
	onboarding.animate = false
	var intro_snap := snap.duplicate(true)
	intro_snap["intro_acknowledged"] = false
	onboarding.render(intro_snap)
	await _settle()
	_assert_contrast(onboarding, "OnboardingOverlay prologue", DARK_BACKDROP)
	for _i in 80:
		if onboarding._is_last_page():
			break
		onboarding._opening_panel.advance()
	await _settle()
	_assert_contrast(onboarding, "OnboardingOverlay final page", DARK_BACKDROP)

	var travel := _spawn("res://scenes/ui/travel_overlay.tscn") as TravelOverlay
	travel.play(GameRules.MapId.TOWN, 360, 390, func() -> void: pass)
	if travel._tween != null:
		travel._tween.custom_step(0.5)
	await _settle()
	_assert_contrast(travel, "TravelOverlay", DARK_BACKDROP)

	var title := _spawn("res://scenes/ui/title_screen.tscn") as TitleScreen
	title.set_continue_state(true)
	await _settle()
	_assert_contrast(title, "TitleScreen", TITLE_BACKDROP)

func test_hud_chrome_slots_and_notices_contrast() -> void:
	get_window().size = UiSettings.WINDOW_SIZE
	var session := _rich_session()
	var hud := (load("res://scenes/ui/game_hud.tscn") as PackedScene).instantiate() as GameHud
	add_child_autoqfree(hud)
	hud.render(session.snapshot())
	hud._chrome.show_banner("Hey. I saw you quit the work chat yesterday.")
	if hud._chrome._banner_tween != null:
		hud._chrome._banner_tween.custom_step(0.5)
	hud._chrome.show_prompt(Vector2(960, 540), "Space", null, "Water Turnip")
	await _settle()
	_assert_contrast(hud.get_node("HudRoot") as Control, "GameHud crowded", WORLD_BACKDROP)
