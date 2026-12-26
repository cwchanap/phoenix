extends GutTest

## HPA-957 step 5: the Messages phone app, the unread circle on both Messages
## tiles and the arrival banner. Chats arrive through the real door and bed
## routes of a live WorldShell; reading goes through the session command.

const LOCALES := ["en", "zh_TW", "ja"]
const MESSAGES := &"toggle_messages"
const S1_PREVIEW := "Hey. I saw you quit the work chat yesterday, just like that. I nearly hit the button myself."
const S2_PREVIEW := "Whoa, those look way too good. You didn't just buy seedlings in town and stick them in, did you?"
const HOUSE_BED_STAND := Vector2(3.5, 1.3)

func after_each() -> void:
	TranslationServer.set_locale("en")

## A live world continuing `overrides` over a fresh Day 1 whose intro is
## acknowledged: the HUD's first render has no earlier snapshot.
func _world(overrides: Dictionary = {}) -> WorldShell:
	var state := GameSession.new(func() -> float: return 0.9).state()
	state["intro_acknowledged"] = true
	for key in overrides:
		state[key] = overrides[key]
	var history: Array = []
	for _day in CalendarRules.day_of_month(int(state["day"])):
		history.append(&"sunny")
	state["weather_history"] = history
	assert_eq(SessionStateValidator.state_error(state), "")
	var world := (load("res://scenes/world/world.tscn") as PackedScene).instantiate() as WorldShell
	world.clock_running = false
	world.action_animations_enabled = false
	world.configure(state, null)
	add_child_autoqfree(world)
	return world

## Day 4 evening with both chats arrived and `read` of them read.
func _two_chat_world(read: int) -> WorldShell:
	return _world({
		"day": 4,
		"story": {&"s1_chat": 1, &"s2_harvest": 4, &"s2_chat": 4},
		"messages_read": read,
	})

func _chrome(world: WorldShell) -> HudChrome:
	return world.hud.get_node("HudRoot/Chrome") as HudChrome

func _banner(world: WorldShell) -> Control:
	return world.hud.get_node("HudRoot/Notices/Banner") as Control

func _ping(world: WorldShell) -> AudioStreamPlayer:
	return world.hud.get_node("PingPlayer") as AudioStreamPlayer

func _panel(world: WorldShell) -> MessagesPanel:
	return world.hud.get_node("HudRoot/MessagesPanel") as MessagesPanel

func _hud_tile(world: WorldShell) -> Button:
	return _chrome(world).get_node("Shortcuts/MessagesShortcut") as Button

func _phone_tile(world: WorldShell) -> Button:
	return (world.hud.get_node("HudRoot/PausePanel") as Control).find_child(
		"MessagesShortcut", true, false
	) as Button

## The number in a tile's unread circle, or "" when no circle shows.
func _badge(tile: Button) -> String:
	var circle := tile.get_node_or_null("Unread") as Control
	if circle == null or not circle.visible:
		return ""
	return (circle.get_node("Count") as Label).text

func _assert_badges(world: WorldShell, count: String, context: String) -> void:
	assert_eq(_badge(_hud_tile(world)), count, "%s: HUD tile" % context)
	assert_eq(_badge(_phone_tile(world)), count, "%s: phone tile" % context)

func _settle(frames := 3) -> void:
	for _frame in frames:
		await get_tree().process_frame

func _press(action: StringName) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		get_viewport().push_input(event)
	await _settle()

func _press_j() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_J
		key.pressed = pressed
		get_viewport().push_input(key)
	await _settle()

## A real left click at the control's centre.
func _click(control: Control) -> void:
	var at := control.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		get_viewport().push_input(event)
		await get_tree().process_frame
	await _settle()

## E at the farm door, through the production interact route.
func _walk_inside(world: WorldShell) -> void:
	var offset: Vector2i = WorldMath.TARGET_OFFSETS[WorldMath.Facing.UP]
	world.player.global_position = WorldMath.grid_to_world(
		Vector2(WorldContract.HOUSE_DOOR_CELL - offset) + Vector2.ONE * 0.5
	)
	world.player.facing = WorldMath.Facing.UP
	world.player.velocity = Vector2.ZERO
	await get_tree().physics_frame
	world.interact()
	assert_eq(world._session.snapshot()["location"], GameRules.MapId.HOUSE)
	await _settle()

## Sleeps through the bed's real submit route and leaves the summary open.
func _sleep(world: WorldShell) -> void:
	world.player.global_position = WorldMath.grid_to_world(HOUSE_BED_STAND)
	world.player.facing = WorldMath.Facing.UP
	world.player.refresh_target()
	world.hud.sleep_requested.emit()
	await _settle()

func _scroll(panel: MessagesPanel) -> ScrollContainer:
	return panel.find_child("Chat", true, false) as ScrollContainer

func _max_scroll(panel: MessagesPanel) -> int:
	var bar := _scroll(panel).get_v_scroll_bar()
	return int(bar.max_value - bar.page)

# --- Arrival: banner and badges ---

func test_walking_in_at_18_shows_kentas_banner_and_one_unread_on_both_tiles() -> void:
	var world := _world({"time_minutes": 18 * 60})
	_assert_badges(world, "", "before the chat")
	assert_false(_banner(world).visible)
	await _walk_inside(world)
	assert_true(_banner(world).visible, "the banner shows")
	assert_eq(world.hud.banner_text(), S1_PREVIEW)
	assert_eq((_banner(world).find_child("Name", true, false) as Label).text, "Kenta")
	var avatar := _banner(world).find_child("Avatar", true, false) as TextureRect
	assert_eq(avatar.texture.resource_path, "res://assets/ui/portraits/kenta-avatar.png")
	_assert_badges(world, "1", "one unread chat, not 22 messages")

func test_the_banner_is_no_modal_clock_and_farmer_go_on() -> void:
	var world := _world({"time_minutes": 18 * 60})
	await _walk_inside(world)
	assert_true(_banner(world).visible)
	assert_false(world.hud.has_blocking_modal())
	for node in [_banner(world)] + _banner(world).find_children("*", "Control", true, false):
		assert_eq(
			(node as Control).mouse_filter,
			Control.MOUSE_FILTER_IGNORE,
			"%s ignores the mouse" % node.name,
		)
	var minutes := int(world._session.snapshot()["time_minutes"])
	var money := int(world._session.snapshot()["money"])
	world.clock_running = true
	world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	for _step in 10:
		world._process(0.1)
	world.clock_running = false
	assert_gt(int(world._session.snapshot()["time_minutes"]), minutes, "the clock ticks")
	assert_eq(int(world._session.snapshot()["money"]), money)
	var from := world.player.global_position
	Input.action_press(&"move_down")
	for _step in 6:
		await get_tree().physics_frame
	Input.action_release(&"move_down")
	assert_ne(world.player.global_position, from, "the farmer walks under the banner")
	assert_true(_banner(world).visible)

func test_the_banner_is_480_by_80_in_notices_fades_stays_5_seconds_and_leaves() -> void:
	var world := _world({"time_minutes": 18 * 60})
	await _walk_inside(world)
	var chrome := _chrome(world)
	var banner := _banner(world)
	var notices := world.hud.get_node("HudRoot/Notices") as Control
	assert_same(banner.get_parent(), notices)
	# Shown again with no frame in between, so only custom_step moves its clock.
	chrome.show_banner(S1_PREVIEW)
	assert_almost_eq(banner.modulate.a, 0.0, 0.01, "it fades in from transparent")
	chrome._banner_tween.custom_step(0.3)
	assert_eq(banner.size, Vector2(480, 80))
	assert_almost_eq(banner.modulate.a, 1.0, 0.01, "faded in")
	chrome._banner_tween.custom_step(4.5)
	assert_true(banner.visible, "still up just before its 5 seconds end")
	assert_almost_eq(banner.modulate.a, 1.0, 0.01)
	chrome._banner_tween.custom_step(1.0)
	assert_false(banner.visible, "then it fades away")
	_assert_badges(world, "1", "the chat is still unread")

func test_each_banner_pings_once_over_the_door_sound() -> void:
	var world := _world({"time_minutes": 18 * 60})
	var ping := _ping(world)
	assert_eq(ping.volume_db, world.hud._settings.db_for_level(UiSettings.DEFAULT_SOUND))
	assert_false(ping.playing, "nothing has arrived")
	await _walk_inside(world)
	assert_true(_banner(world).visible)
	assert_true(ping.playing)
	assert_eq(ping.stream, GameHud.MESSAGE_PING_SFX)
	assert_eq(
		(world.hud.get_node("SfxPlayer") as AudioStreamPlayer).stream,
		GameHud.DOOR_SFX,
		"the ping leaves the door sound alone",
	)
	ping.stop()
	world._refresh_from_session()
	assert_false(ping.playing, "the same chat never pings twice")

func test_the_banner_hides_under_a_modal_keeps_timer_and_returns_while_tip_stays() -> void:
	var state := GameSession.new(func() -> float: return 0.9).state()
	state["tutorial"]["farm_basics"] = true
	state["tutorial"]["plant"] = true
	state["tutorial"]["water"] = true
	state["farm"][0]["tilled"] = true
	state["farm"][0]["crop"] = {
		"kind": &"turnip", "growth": 0, "dry_nights": 0, "watered_today": true,
	}
	var world := _world({
		"time_minutes": 18 * 60,
		"tutorial": state["tutorial"],
		"farm": state["farm"],
	})
	await _walk_inside(world)
	var chrome := _chrome(world)
	var tutorial := world.hud.get_node("HudRoot/Notices/TutorialCard") as Control
	assert_true(tutorial.visible, "tip is visible before opening Pause")
	chrome.show_banner(S1_PREVIEW)
	chrome._banner_tween.custom_step(0.5)
	assert_true(_banner(world).is_visible_in_tree())
	world.hud.open_pause()
	assert_true(tutorial.is_visible_in_tree(), "tip stays visible over Pause")
	assert_false(_banner(world).is_visible_in_tree(), "banner hides under Pause")
	chrome._banner_tween.custom_step(2.0)
	world.hud.close_pause()
	assert_true(_banner(world).is_visible_in_tree(), "banner returns while still inside 5 s")
	world.hud.open_pause()
	chrome._banner_tween.custom_step(4.0)
	world.hud.close_pause()
	assert_false(_banner(world).is_visible_in_tree(), "banner stays gone once its 5 s elapsed")

func test_after_an_early_night_there_is_no_banner_and_one_unread_in_the_morning() -> void:
	var world := _world({"time_minutes": 12 * 60})
	await _walk_inside(world)
	assert_false(_banner(world).visible, "noon is too early")
	_assert_badges(world, "", "noon")
	await _sleep(world)
	assert_false(_banner(world).visible, "no banner as he lies down")
	world.hud.morning_summary_acknowledged.emit()
	await _settle()
	assert_false(_banner(world).visible, "nor in the morning")
	assert_false(_ping(world).playing, "and no banner means no ping")
	_assert_badges(world, "1", "the morning")

func test_a_continued_run_shows_only_the_badge() -> void:
	var world := _world({"story": {&"s1_chat": 1}})
	await _settle()
	assert_false(_banner(world).visible)
	assert_false(_ping(world).playing)
	_assert_badges(world, "1", "Continue")

func test_s2s_banner_shows_kentas_first_text_not_kenjis_photo() -> void:
	var world := _world({
		"day": 4,
		"time_minutes": 21 * 60,
		"story": {&"s1_chat": 1, &"s2_harvest": 4},
		"messages_read": 1,
	})
	await _walk_inside(world)
	assert_true(_banner(world).visible)
	assert_eq(world.hud.banner_text(), S2_PREVIEW)

func test_the_banner_stays_clear_of_a_wide_wallet_and_the_clock_card() -> void:
	var pending: Dictionary = GameSession.new().state()["pending_shipment"]
	pending[&"turnip"] = 3
	var world := _world({
		"time_minutes": 18 * 60,
		"money": 1000000,
		"pending_shipment": pending,
	})
	await _walk_inside(world)
	var chrome := _chrome(world)
	var banner := _banner(world)
	var clock := chrome.get_node("ClockCard") as Control
	var wallet := chrome.get_node("Wallet") as Control
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		world._refresh_from_session()
		await _settle()
		chrome._banner_tween.custom_step(0.5)
		var rect := banner.get_global_rect()
		assert_eq(rect.size, Vector2(480, 80), locale)
		assert_gte(rect.position.y - wallet.get_global_rect().end.y, 12.0, "%s: below wallet" % locale)
		assert_false(rect.intersects(clock.get_global_rect()), "%s: clear of clock" % locale)

func test_the_banner_preview_is_one_line_cut_at_a_word() -> void:
	var world := _world({"time_minutes": 18 * 60})
	await _walk_inside(world)
	var preview := _banner(world).find_child("Preview", true, false) as Label
	assert_eq(preview.text_overrun_behavior, TextServer.OVERRUN_TRIM_WORD_ELLIPSIS)
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		await _settle()
		assert_eq(preview.get_line_count(), 1, locale)
		assert_true(
			_banner(world).get_global_rect().encloses(preview.get_global_rect()),
			"%s: the preview stays inside the banner" % locale,
		)
		for chat in [&"s1_chat", &"s2_chat"]:
			preview.text = StoryRules.banner_preview(chat)
			var text := preview.atr(preview.text)
			var shown := _trimmed(preview)
			var cut: int = shown["cut"]
			assert_lt(cut, text.length(), "%s %s: too long to show whole" % [locale, chat])
			if locale == "en":
				assert_eq(
					text[cut], " ",
					"%s: cut inside a word: %s|%s" % [chat, text.left(cut), text.substr(cut, 8)],
				)
			else:
				assert_gte(
					float(shown["width"]), preview.size.x * 0.85,
					"%s %s: the preview fills the line" % [locale, chat],
				)

## What `label` draws of its one line under its overrun mode: the character it
## is cut before and the width of what shows, read from the TextServer the way
## Label trims.
func _trimmed(label: Label) -> Dictionary:
	var server := TextServerManager.get_primary_interface()
	var font := label.get_theme_font("font")
	var text := label.atr(label.text)
	var line := server.create_shaped_text()
	server.shaped_text_add_string(
		line, text, font.get_rids(), label.get_theme_font_size("font_size"),
		font.get_opentype_features(), TranslationServer.get_locale(),
	)
	var flags: int = TextServer.OVERRUN_TRIM | TextServer.OVERRUN_ADD_ELLIPSIS
	if label.text_overrun_behavior == TextServer.OVERRUN_TRIM_WORD_ELLIPSIS:
		flags |= TextServer.OVERRUN_TRIM_WORD_ONLY
	server.shaped_text_overrun_trim_to_width(line, label.size.x, flags)
	var trim := server.shaped_text_get_trim_pos(line)
	var glyphs: Array = server.shaped_text_get_glyphs(line)
	var cut: int = text.length() if trim < 0 else int(glyphs[trim]["start"])
	var width := 0.0
	for index in (glyphs.size() if trim < 0 else trim):
		width += float(glyphs[index]["advance"]) * int(glyphs[index]["repeat"])
	server.free_rid(line)
	return {"cut": cut, "width": width}

# --- Opening, reading, closing ---

func test_j_opens_and_closes_from_the_world_and_reading_clears_both_badges() -> void:
	var world := _world({"story": {&"s1_chat": 1}})
	var minutes := int(world._session.snapshot()["time_minutes"])
	var stamina := int(world._session.snapshot()["stamina"])
	await _press_j()
	var panel := _panel(world)
	assert_true(panel.visible, "J opens Messages")
	assert_true(world.hud.has_blocking_modal())
	assert_eq(int(world._session.snapshot()["messages_read"]), 1, "opening reads")
	_assert_badges(world, "", "opened")
	assert_eq(int(world._session.snapshot()["time_minutes"]), minutes, "reading costs no time")
	assert_eq(int(world._session.snapshot()["stamina"]), stamina)
	assert_eq(world.hud.toast_text(), "", "no toast")
	await _press_j()
	assert_false(panel.visible, "J closes it")
	assert_false(world.hud.has_blocking_modal())

func test_opening_with_nothing_unread_sends_no_read_request() -> void:
	var world := _world({"story": {&"s1_chat": 1}, "messages_read": 1})
	watch_signals(world.hud)
	world.hud.open_messages()
	assert_signal_not_emitted(world.hud, "messages_read_requested")
	world.hud.close_messages()

## The GUT runner's own window covers the bottom of the screen and would eat
## clicks on the HUD tiles.
func _hide_runner_gui() -> Control:
	var gui := get_tree().root.get_node_or_null("GutRunner/GutLayer/GutScene/Normal") as Control
	if gui != null:
		gui.visible = false
	return gui

func test_the_hud_tile_and_the_close_button_work_by_click() -> void:
	var world := _world({"story": {&"s1_chat": 1}})
	var runner_gui := _hide_runner_gui()
	await _settle()
	await _click(_hud_tile(world))
	var panel := _panel(world)
	assert_true(panel.visible, "the HUD tile opens Messages")
	assert_false(_chrome(world).visible, "the tiles hide under the app")
	_assert_badges(world, "", "opened by click")
	var close := panel.find_child("CloseButton", true, false) as Button
	assert_not_null(close)
	await _click(close)
	assert_false(panel.visible, "J close closes it")
	assert_false(world.hud.has_blocking_modal())
	if runner_gui != null:
		runner_gui.visible = true

func test_the_app_opens_from_the_phone_home_by_key_and_by_click() -> void:
	var world := _world({"story": {&"s1_chat": 1}})
	var pause := world.hud.get_node("HudRoot/PausePanel") as PausePanel
	var panel := _panel(world)
	await _press(&"ui_cancel")
	assert_true(pause.visible)
	await _press_j()
	assert_true(panel.visible, "J opens it from the phone")
	assert_false(pause.visible)
	await _press(&"ui_cancel")
	assert_false(panel.visible, "Esc closes it")
	await _press(&"ui_cancel")
	assert_true(pause.visible)
	await _click(_phone_tile(world))
	assert_true(panel.visible, "the phone tile opens it")
	assert_false(pause.visible)
	await _click(panel.find_child("CloseButton", true, false) as Button)
	assert_false(panel.visible)

func test_other_app_modals_refuse_j() -> void:
	var world := _world({"story": {&"s1_chat": 1}})
	world.hud.open_shop()
	await _press_j()
	assert_false(_panel(world).visible)
	_assert_badges(world, "1", "still unread")

func test_new_tags_and_the_pill_survive_the_read_and_clear_on_the_next_open() -> void:
	var world := _two_chat_world(1)
	await _press_j()
	var panel := _panel(world)
	assert_eq(int(world._session.snapshot()["messages_read"]), 2, "the read ran")
	assert_eq(panel.pill_text(), "1 new", "the pill stays after the re-render")
	var marked := panel.bubbles().filter(func(bubble: Dictionary) -> bool: return bubble["new"])
	assert_eq(marked.size(), 1, "one NEW tag, on the unread chat")
	assert_eq(
		marked[0]["text"], StoryRules.banner_preview(&"s2_chat"),
		"on Kenta's first message, not on Kenji's own photo above it",
	)
	world._refresh_from_session()
	await _settle()
	assert_eq(panel.pill_text(), "1 new")
	TranslationServer.set_locale("ja")
	await _settle()
	assert_eq(panel.pill_text(), "新着1件", "a language change keeps it")
	assert_eq(
		panel.bubbles().filter(func(bubble: Dictionary) -> bool: return bubble["new"]).size(), 1
	)
	TranslationServer.set_locale("en")
	await _press_j()
	await _press_j()
	assert_eq(panel.pill_text(), "", "nothing is new the next time")
	assert_eq(
		panel.bubbles().filter(func(bubble: Dictionary) -> bool: return bubble["new"]).size(), 0
	)

func test_reading_in_the_app_dismisses_the_banner_for_good() -> void:
	var world := _world({"time_minutes": 18 * 60})
	await _walk_inside(world)
	assert_true(_banner(world).visible)
	await _press_j()
	await _press_j()
	assert_false(_banner(world).visible, "closing Messages does not bring the banner back")
	assert_eq(world.hud.banner_text(), "")

func test_before_s1_the_chat_area_says_there_are_no_messages() -> void:
	var world := _world()
	await _press_j()
	var panel := _panel(world)
	assert_eq(panel.empty_text(), "No messages yet.")
	assert_eq(panel.bubbles().size(), 0)
	assert_eq(panel.date_texts(), [] as Array[String])
	assert_eq(panel.pill_text(), "")

# --- The chat itself ---

func test_the_chat_shows_contact_dates_sides_and_the_turnip_photo() -> void:
	var world := _two_chat_world(2)
	await _press_j()
	var panel := _panel(world)
	assert_eq(panel.empty_text(), "")
	var title := panel.find_child("AppTitle", true, false) as Label
	assert_eq(title.text, "Messages")
	var contact := panel.find_child("Contact", true, false) as Control
	assert_eq((contact.find_child("Name", true, false) as Label).text, "Takahashi Kenta")
	assert_eq((contact.find_child("Role", true, false) as Label).text, "Former colleague")
	var avatar := contact.find_child("Avatar", true, false) as TextureRect
	assert_eq(avatar.size, Vector2(54, 54))
	assert_eq(avatar.texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)
	assert_eq(panel.date_texts(), ["Mon 1 Mar · 18:00", "Thu 4 Mar · 21:00"] as Array[String])

	var bubbles := panel.bubbles()
	var s1: Array = StoryRules.beat(&"s1_chat")["messages"]
	var s2: Array = StoryRules.beat(&"s2_chat")["messages"]
	assert_eq(bubbles.size(), s1.size() + s2.size(), "the whole history stays")
	assert_eq(bubbles[0]["text"], S1_PREVIEW)
	var chat_rect := _scroll(panel).get_global_rect()
	for index in bubbles.size():
		var message: Dictionary = (s1 + s2)[index]
		var bubble := bubbles[index]["node"] as Control
		assert_eq(bubbles[index]["from"], message["from"], "message %d sender" % index)
		var left := bubble.get_global_rect().position.x - chat_rect.position.x
		var right := chat_rect.end.x - bubble.get_global_rect().end.x
		if message["from"] == StoryRules.Sender.KENTA:
			assert_lt(left, right, "Kenta's bubble %d sits on the left" % index)
		else:
			assert_lt(right, left, "Kenji's bubble %d sits on the right" % index)

	var photo := bubbles[s1.size()]["node"] as Control
	var turnips := photo.find_children("Turnip*", "TextureRect", true, false)
	assert_eq(turnips.size(), 3, "three Turnips")
	for turnip in turnips:
		assert_eq((turnip as TextureRect).texture, UiStyle.crop_texture(GameRules.CropKind.TURNIP))
		assert_true(photo.get_global_rect().encloses((turnip as Control).get_global_rect()))

func test_the_app_opens_at_the_first_unread_chat_or_at_the_end() -> void:
	var world := _two_chat_world(0)
	await _press_j()
	var panel := _panel(world)
	assert_eq(_scroll(panel).scroll_vertical, 0, "both unread: the top of S1")
	await _press_j()

	await _press_j()
	assert_gt(_max_scroll(panel), 0, "the history overflows")
	assert_eq(_scroll(panel).scroll_vertical, _max_scroll(panel), "all read: the end")
	await _press_j()

	var later := _two_chat_world(1)
	await _settle()
	later.hud.open_messages()
	var second := _panel(later)
	var list := second._list
	assert_eq(list.modulate.a, 0.0, "the chat waits for its scroll position")
	await _settle()
	assert_eq(list.modulate.a, 1.0)
	var dates := second.find_children("DatePill*", "PanelContainer", true, false)
	assert_eq(dates.size(), 2)
	var anchor := int((dates[1] as Control).get_parent_control().position.y)
	assert_gt(anchor, 0)
	assert_eq(_scroll(second).scroll_vertical, mini(anchor, _max_scroll(second)), "S2's date leads")
	assert_true(
		_scroll(second).get_global_rect().grow(1.0).encloses((dates[1] as Control).get_global_rect())
	)

func test_w_and_s_scroll_repeat_while_held_and_stop_at_both_ends() -> void:
	var world := _two_chat_world(0)
	await _press_j()
	var panel := _panel(world)
	var scroll := _scroll(panel)
	await _press(&"move_up")
	assert_eq(scroll.scroll_vertical, 0, "stops at the top")
	await _press(&"move_down")
	var step := scroll.scroll_vertical
	assert_gt(step, 0, "S scrolls down")
	var held := InputEventKey.new()
	held.physical_keycode = KEY_S
	held.pressed = true
	held.echo = true
	get_viewport().push_input(held)
	await _settle()
	assert_eq(scroll.scroll_vertical, step * 2, "a held S repeats")
	await _press(&"move_up")
	assert_eq(scroll.scroll_vertical, step, "W scrolls up")
	for _press_index in 100:
		await _press(&"move_down")
	assert_eq(scroll.scroll_vertical, _max_scroll(panel), "stops at the end")

func test_no_bubble_pill_or_header_clips_in_the_three_languages() -> void:
	var world := _two_chat_world(0)
	for locale in LOCALES:
		TranslationServer.set_locale(locale)
		world._refresh_from_session()
		world.hud.open_messages()
		await _settle()
		var panel := _panel(world)
		var labels := panel.find_children("*", "Label", true, false)
		assert_gt(labels.size(), 30, locale)
		for label in labels:
			if not (label as Label).is_visible_in_tree():
				continue
			TextFit.assert_text_fits_label(self, label as Label, "%s %s" % [locale, label.name])
		var chat := _scroll(panel).get_global_rect()
		for bubble in panel.bubbles():
			var rect := (bubble["node"] as Control).get_global_rect()
			assert_true(
				rect.position.x >= chat.position.x - 0.5 and rect.end.x <= chat.end.x + 0.5,
				"%s: a bubble stays inside the chat (%s in %s)" % [locale, rect, chat],
			)
			assert_lte(rect.size.x, 340.0 + 0.5, "%s: bubbles are at most 340 px" % locale)
		var screen := panel.phone_frame().get_global_rect()
		for node_name in ["Contact", "NewPill", "CloseButton", "Chat", "AppTitle"]:
			var control := panel.find_child(node_name, true, false) as Control
			assert_true(screen.encloses(control.get_global_rect()), "%s: %s" % [locale, node_name])
		world.hud.close_messages()
		# A read chat shows no NEW tag, so give the next language unread ones again.
		var state := world._session.state()
		state["messages_read"] = 0
		assert_true(world._session.restore_state(state))
