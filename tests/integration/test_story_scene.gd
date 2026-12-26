extends GutTest

## HPA-957 step 4: the story scene. A real harvest opens StoryScenePanel over
## the live game — the world and clock stop, the harvest pose still finishes
## under the box, and one session modal wins at a time (month report, then
## morning summary, then the scene). The panel plays the beat through the
## shared LinePlayer in Mode.STORY and WorldShell acknowledges it.

const LOCALES := ["en", "zh_TW", "ja"]
const SCENE_BEAT := &"s2_harvest"
const LINE_COUNT := 12

func after_each() -> void:
	TranslationServer.set_locale("en")


func _spawn_world() -> WorldShell:
	var packed := load("res://scenes/world/world.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return null
	var world := packed.instantiate() as WorldShell
	assert_not_null(world)
	if world == null:
		return null
	world.clock_running = false
	world.action_animations_enabled = false
	add_child_autoqfree(world)
	# Like clock_running: fixtures page the prologue one whole page per Enter.
	(world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay).animate = false
	var accepted := InputEventAction.new()
	accepted.action = &"ui_cancel"
	accepted.pressed = true
	world.get_viewport().push_input(accepted)
	var released := InputEventAction.new()
	released.action = &"ui_cancel"
	released.pressed = false
	world.get_viewport().push_input(released)
	return world


func _story_panel(hud: GameHud) -> StoryScenePanel:
	return hud.get_node("HudRoot/StoryScenePanel") as StoryScenePanel


func _session_panel(hud: GameHud, name: String) -> Control:
	return hud.get_node("HudRoot/" + name) as Control


func _place_target(
	world: WorldShell,
	target: Vector2i,
	facing := WorldMath.Facing.RIGHT,
) -> void:
	var player := world.player
	assert_not_null(player)
	if player == null:
		return
	var target_offset: Vector2i = WorldMath.TARGET_OFFSETS[facing]
	var logical_position := Vector2(target - target_offset) + Vector2.ONE * 0.5
	player.global_position = WorldMath.grid_to_world(logical_position)
	player.facing = facing
	player.velocity = Vector2.ZERO
	await get_tree().physics_frame


func _grow_mature_turnip(world: WorldShell, cell: Vector2i) -> void:
	var session := world._session
	assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
	assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
	var state := session.state()
	var index := WorldContract.farm_cells().find(cell)
	state["farm"][index]["crop"]["growth"] = GameRules.growth_nights(
		GameRules.CropKind.TURNIP,
	)
	assert_true(session.restore_state(state))
	world._refresh_from_session()


func _press_key(keycode: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = pressed
		get_viewport().push_input(key)
	await get_tree().process_frame


func _press_app(action: StringName) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	get_viewport().push_input(press)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	get_viewport().push_input(release)
	await get_tree().process_frame


func _harvest_opening_scene(world: WorldShell) -> StoryScenePanel:
	var cell: Vector2i = WorldContract.farm_cells()[0]
	_grow_mature_turnip(world, cell)
	await _place_target(world, cell)
	world.use_target_action()
	world._process(0.0)
	var panel := _story_panel(world.hud)
	assert_true(panel.visible, "the first Turnip harvest opens the story scene")
	if not panel.visible:
		return null
	panel.animate = false
	return panel


func _only_visible_primary_modal_is(hud: GameHud, panel: Control) -> void:
	var visible_count := 0
	for registered in hud._primary_modals:
		if registered.visible:
			visible_count += 1
			assert_same(registered, panel, "the scene is the one visible session modal")
	assert_eq(visible_count, 1)


func test_a_real_harvest_opens_the_scene_stops_the_world_and_still_finishes_the_pose() -> void:
	var world := _spawn_world()
	if world == null:
		return
	var hud := world.hud
	var session := world._session
	world.action_animations_enabled = true
	var panel := await _harvest_opening_scene(world)
	if panel == null:
		return
	assert_true(hud._primary_modals.has(panel), "the scene is a primary modal")
	assert_eq(String(session.snapshot()["pending_scene"]), String(SCENE_BEAT))
	assert_eq(int(session.snapshot()["harvested"].get(&"turnip", 0)), 1)
	assert_true(hud.has_blocking_modal(), "the scene blocks the world")
	assert_false(world._world_input_enabled, "input stops, so the clock stops with it")
	assert_true(world.player.is_action_playing(), "the harvest pose is playing")

	# The fixture switch stays off, so the test drives the clock through the
	# real _process path the way production ticks. With the scene open the
	# clock gate must freeze it: ~2.0 s of frames would be 13 game minutes
	# ungated, and must leave the session time exactly where it was.
	world.clock_running = true
	world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	assert_true(world._clock_window_focused)
	var minutes := int(session.snapshot()["time_minutes"])
	for _frame in 20:
		world._process(0.1)
	assert_eq(
		int(session.snapshot()["time_minutes"]),
		minutes,
		"the open scene stops the clock",
	)

	var frames := 0
	while world.player.is_action_playing() and frames < 120:
		await get_tree().physics_frame
		frames += 1
	assert_false(world.player.is_action_playing(), "the pose still finishes under the box")
	assert_true(panel.visible, "the scene still waits after the pose")

	# Control: the same ticks advance the clock once the scene is gone, so
	# the frozen-clock assertion above is known to be live.
	await _press_key(KEY_ESCAPE)
	assert_false(panel.visible)
	world._process(0.1)
	world._process(0.1)
	assert_eq(
		int(session.snapshot()["time_minutes"]),
		minutes + 1,
		"the clock ticks again after the scene is acknowledged",
	)


func test_finishing_all_12_lines_acknowledges_and_leaves_the_world_open() -> void:
	var world := _spawn_world()
	if world == null:
		return
	var hud := world.hud
	var session := world._session
	var panel := await _harvest_opening_scene(world)
	if panel == null:
		return
	var state_after_harvest := session.state()
	for index in LINE_COUNT:
		assert_eq(panel.line_counter_text(), "%d / %d" % [index + 1, LINE_COUNT])
		await _press_key(KEY_ENTER)
	assert_eq(String(session.snapshot()["pending_scene"]), "", "the last line acknowledges")
	assert_eq(session.state(), state_after_harvest, "finishing changes no state")
	assert_false(panel.visible, "the scene closes")
	assert_false(hud.has_blocking_modal(), "the world opens")
	assert_true(world._world_input_enabled, "input resumes")


func test_esc_on_line_one_skips_leaving_the_same_state_and_an_open_world() -> void:
	var world := _spawn_world()
	if world == null:
		return
	var hud := world.hud
	var session := world._session
	var panel := await _harvest_opening_scene(world)
	if panel == null:
		return
	var state_after_harvest := session.state()
	await _press_key(KEY_ESCAPE)
	assert_eq(String(session.snapshot()["pending_scene"]), "", "Esc skips")
	assert_eq(session.state(), state_after_harvest, "skipping changes no state")
	assert_false(panel.visible)
	assert_false(hud._pause_panel.visible, "Esc skips, it never opens Pause")
	assert_false(hud.has_blocking_modal())
	assert_true(world._world_input_enabled)


func test_a_re_render_or_a_language_change_keeps_the_current_line() -> void:
	var world := _spawn_world()
	if world == null:
		return
	var panel := await _harvest_opening_scene(world)
	if panel == null:
		return
	var player := panel.find_child("LinePlayer", true, false) as LinePlayer
	assert_not_null(player)
	if player == null:
		return
	await _press_key(KEY_ENTER)
	await _press_key(KEY_ENTER)
	await _press_key(KEY_ENTER)
	assert_eq(panel.line_counter_text(), "4 / %d" % LINE_COUNT)
	var line_text := player.visible_text()

	world._refresh_from_session()
	assert_true(panel.visible, "a re-render keeps the scene")
	assert_eq(panel.line_counter_text(), "4 / %d" % LINE_COUNT)
	assert_eq(player.visible_text(), line_text, "a re-render keeps the current line")

	TranslationServer.set_locale("zh_TW")
	world._refresh_from_session()
	assert_true(panel.visible)
	assert_eq(panel.line_counter_text(), "4 / %d" % LINE_COUNT)
	assert_ne(player.visible_text(), line_text, "the line reads in the new language")
	var thought: Dictionary = StoryRules.beat(SCENE_BEAT)["lines"][3]
	assert_eq(player.visible_text(), tr("(%s)") % tr(String(thought["text"])))


func test_a_night_that_ends_while_the_scene_shows_opens_the_summary_then_returns_the_scene() -> void:
	var world := _spawn_world()
	if world == null:
		return
	var hud := world.hud
	var session := world._session
	var panel := await _harvest_opening_scene(world)
	if panel == null:
		return
	await _press_key(KEY_ENTER)

	world._use_door(WorldContract.HOUSE_DOOR_CELL)
	assert_eq(session.snapshot()["location"], GameRules.MapId.HOUSE)
	assert_true(panel.visible, "a map swap does not close the scene")
	assert_eq(panel.line_counter_text(), "2 / %d" % LINE_COUNT, "a swap never restarts the scene")

	assert_eq(
		session.sleep(HouseContract.BED_CELL),
		GameRules.CommandCode.DAY_ADVANCED,
	)
	world._refresh_from_session()
	var summary := _session_panel(hud, "MorningSummaryPanel")
	assert_true(summary.visible, "the night's summary wins over the scene")
	assert_false(panel.visible, "the scene hides before the summary opens")
	assert_true(hud.has_blocking_modal())

	hud.morning_summary_acknowledged.emit()
	assert_true(panel.visible, "the scene shows again after the summary")
	assert_false(summary.visible)
	assert_eq(panel.line_counter_text(), "2 / %d" % LINE_COUNT, "on its current line")
	assert_eq(String(session.snapshot()["pending_scene"]), String(SCENE_BEAT))


func test_a_market_day_night_opens_the_month_report_then_returns_the_scene() -> void:
	var world := _spawn_world()
	if world == null:
		return
	var hud := world.hud
	var session := world._session
	var state := session.state()
	state["day"] = 31
	var history: Array = []
	for _day in 31:
		history.append(&"sunny")
	state["weather_history"] = history
	assert_true(session.restore_state(state))
	world._refresh_from_session()

	var panel := await _harvest_opening_scene(world)
	if panel == null:
		return
	await _press_key(KEY_ENTER)
	world._use_door(WorldContract.HOUSE_DOOR_CELL)
	assert_eq(
		session.sleep(HouseContract.BED_CELL),
		GameRules.CommandCode.DAY_ADVANCED,
		"the night ends the month",
	)
	world._refresh_from_session()

	var report := _session_panel(hud, "MonthReportPanel")
	var summary := _session_panel(hud, "MorningSummaryPanel")
	assert_true(report.visible, "the month report wins on a market-day night")
	assert_false(summary.visible)
	assert_false(panel.visible, "the scene hides before the report opens")

	hud.month_report_acknowledged.emit()
	assert_true(summary.visible, "the morning summary follows the report")
	assert_false(panel.visible, "the scene still waits")

	hud.morning_summary_acknowledged.emit()
	assert_true(panel.visible, "the scene shows again after both cards")
	assert_eq(panel.line_counter_text(), "2 / %d" % LINE_COUNT)


func test_a_held_space_does_not_skip_lines() -> void:
	var panel := await _present_scene()
	if panel == null:
		return
	var player := panel.find_child("LinePlayer", true, false) as LinePlayer
	assert_not_null(player)
	if player == null:
		return
	# A held key repeats as echo events; the player ignores them, so holding
	# Space skips nothing.
	var echo_press := InputEventKey.new()
	echo_press.keycode = KEY_SPACE
	echo_press.physical_keycode = KEY_SPACE
	echo_press.pressed = true
	echo_press.echo = true
	get_viewport().push_input(echo_press)
	await get_tree().process_frame
	assert_eq(panel.line_counter_text(), "1 / %d" % LINE_COUNT)
	await _press_key(KEY_SPACE)
	assert_eq(panel.line_counter_text(), "2 / %d" % LINE_COUNT)


func test_app_keys_do_not_replace_the_scene() -> void:
	var world := _spawn_world()
	if world == null:
		return
	var hud := world.hud
	var session := world._session
	var panel := await _harvest_opening_scene(world)
	if panel == null:
		return
	for entry in [
		{"action": &"toggle_bag", "name": "BagPanel"},
		{"action": &"toggle_almanac", "name": "AlmanacPanel"},
		{"action": &"toggle_calendar", "name": "CalendarPanel"},
		{"action": &"toggle_kumo_mart", "name": "KumoMartPanel"},
		{"action": &"toggle_messages", "name": "MessagesPanel"},
	]:
		await _press_app(entry["action"])
		assert_false(_session_panel(hud, entry["name"]).visible, "the app key opens nothing")
		_only_visible_primary_modal_is(hud, panel)

	# The physical J key, not only its action: it neither opens nor advances.
	await _press_key(KEY_J)
	assert_eq(
		panel.line_counter_text(),
		"1 / %d" % LINE_COUNT,
		"J neither opens an app nor advances a line",
	)
	_only_visible_primary_modal_is(hud, panel)

	await _press_key(KEY_ESCAPE)
	assert_false(hud._pause_panel.visible, "Esc skips instead of opening Pause")
	assert_eq(String(session.snapshot()["pending_scene"]), "")
	assert_false(panel.visible)


func test_narration_has_no_name_tag_and_thoughts_get_the_violet_tag_and_parentheses() -> void:
	var panel := await _present_scene()
	if panel == null:
		return
	var player := panel.find_child("LinePlayer", true, false) as LinePlayer
	var name_row := player.find_child("NameRow", true, false) as Control
	var band := (
		(player.find_child("Band", true, false) as Control)
		.find_child("Gradient", true, false) as TextureRect
	)
	var body := (
		(player.find_child("Content", true, false) as Control).get_node("Body") as Label
	)
	var lines: Array = StoryRules.beat(SCENE_BEAT)["lines"]

	assert_eq(panel.scene_tag_text(), "Farm · 09:40")
	assert_eq(panel.chapter_text(), "CHAPTER 1 · SPRING")
	assert_eq(panel.line_counter_text(), "1 / %d" % LINE_COUNT)

	assert_true(name_row.visible == false, "narration has no name tag")
	assert_eq(player.visible_text(), String(lines[0]["text"]))
	var narration_band := band.texture

	player.advance()
	assert_true(name_row.visible, "a thought shows the name tag")
	var tag := player.find_child("NameTag", true, false) as SlantTag
	assert_eq((tag.get_node("Text") as Label).text, ContentRules.OPENING_SPEAKER)
	assert_eq(tag._colors, LinePlayer.THOUGHT_GRADIENT, "the thought tag is violet to blue")
	assert_ne(band.texture, narration_band, "the box's top line turns violet too")
	var role := player.find_child("RolePill", true, false) as PanelContainer
	assert_eq((role.get_node("Role") as Label).text, "Thinking")
	assert_eq(body.text, tr("(%s)") % tr(String(lines[1]["text"])))
	assert_eq(
		body.get_theme_color("font_color"),
		LinePlayer.INNER_VOICE_BODY,
		"the thought reads in violet",
	)
	# The x axis carries the shear, so the tops lean right of a level baseline
	# (the other axis tilts the baseline and leaves the stems upright). The CJK
	# fallbacks draw their own glyphs, so each needs the same transform.
	var slant := Transform2D(Vector2(1.0, 0.2), Vector2(0.0, 1.0), Vector2.ZERO)
	var slanted := body.get_theme_font("font") as FontVariation
	assert_eq(slanted.variation_transform, slant, "the thought text is slanted")
	assert_eq(slanted.fallbacks.size(), 2, "the Noto JP and TC fallbacks")
	for fallback in slanted.fallbacks:
		assert_eq(
			(fallback as FontVariation).variation_transform, slant, "the fallbacks lean too",
		)

	player.advance()
	assert_eq(
		(body.get_theme_font("font") as FontVariation).variation_transform,
		Transform2D(),
		"the narration after a thought is upright again",
	)


func test_all_12_lines_fit_the_box_in_the_three_languages() -> void:
	for locale in LOCALES:
		var panel := await _present_scene(locale)
		if panel == null:
			return
		assert_eq(panel.dot_count(), LINE_COUNT, "one dot per line")
		var player := panel.find_child("LinePlayer", true, false) as LinePlayer
		var box := player.find_child("Box", true, false) as Control
		assert_not_null(box)
		if box == null:
			return
		var content := player.find_child("Content", true, false) as Control
		assert_not_null(content)
		if content == null:
			return
		var body := content.get_node("Body") as Label
		assert_not_null(body)
		if body == null:
			return
		var footer := player.dock_footer()
		var footer_y := 0.0
		for index in LINE_COUNT:
			var line: Dictionary = StoryRules.beat(SCENE_BEAT)["lines"][index]
			# What THIS line must show, built with the same templates the story
			# dock uses: narration is the translated line; a thought is the
			# translated (%s) around the translated thought.
			var expected := (
				tr(String(line["text"]))
				if int(line["kind"]) == ContentRules.LineKind.NARRATION
				else tr("(%s)") % tr(String(line["text"]))
			)
			assert_eq(panel.line_counter_text(), "%d / %d" % [index + 1, LINE_COUNT])
			assert_true(
				body.is_visible_in_tree(),
				"the body of line %d is visible (%s)" % [index + 1, locale],
			)
			assert_eq(
				body.atr(body.text),
				expected,
				"the body of line %d shows its translated line (%s)" % [index + 1, locale],
			)
			# Full reveal is a precondition too: the player types a line by
			# tweening visible_ratio 0→1 at 30 chars/s, and _settle_line() (the
			# fixture's animate=false path) pins it at 1.0. "All 12 lines fit" is
			# only judgeable on a line whose characters are all on screen; if the
			# reveal never converges the test fails here and never measures.
			var revealed := false
			for _frame in 10:
				await get_tree().process_frame
				if body.visible_ratio >= 1.0 or player.is_line_revealed():
					revealed = true
					break
			if not revealed:
				fail_test(
					"the body of line %d never revealed fully (%s)" % [index + 1, locale]
				)
				return
			assert_true(
				is_equal_approx(body.visible_ratio, 1.0),
				"the body of line %d shows every character (%s)" % [index + 1, locale],
			)
			assert_eq(
				body.get_visible_line_count(),
				body.get_line_count(),
				"the body of line %d draws every laid-out line (%s)" % [index + 1, locale],
			)
			# The story dock sets neither clip_text nor text_overrun_behavior on
			# the body, so the intact defaults are what applies — pin them.
			assert_false(
				body.clip_text,
				"the body of line %d does not clip its text (%s)" % [index + 1, locale],
			)
			assert_eq(
				body.text_overrun_behavior,
				TextServer.OVERRUN_NO_TRIMMING,
				"the body of line %d does not trim its text (%s)" % [index + 1, locale],
			)
			# The layout wait is a precondition, not a courtesy: the body's
			# height assignment trails its text swap by a frame or two, so the
			# wait continues until the minimum is stable AND fits its size, and
			# an unconverged body fails the test instead of being measured.
			var last_height := -1.0
			var converged := false
			for _frame in 10:
				await get_tree().process_frame
				var minimum := body.get_combined_minimum_size().y
				converged = (
					is_equal_approx(minimum, last_height)
					and minimum <= body.size.y + 0.5
				)
				last_height = minimum
				if converged:
					break
			if not converged:
				fail_test(
					"the body of line %d never settled its layout (%s)" % [index + 1, locale]
				)
				return
			var rect := box.get_global_rect()
			assert_eq(rect.size.x, 1680.0, "the box is 1680 px wide")
			assert_gte(rect.size.y, 300.0, "the box is at least 300 px tall")
			assert_gte(rect.position.y, 0.0, "the box stays on screen")
			assert_lte(rect.end.y, 1080.0, "the box stays on screen")
			assert_lte(
				_body_text_height(body),
				body.size.y + 1.0,
				"the rendered body of line %d fits the label's area" % (index + 1),
			)
			var footer_rect := footer.get_global_rect()
			if index == 0:
				footer_y = footer_rect.position.y
			assert_eq(
				footer_rect.position.y,
				footer_y,
				"the footer of line %d stays where line 1 had it (%s)" % [index + 1, locale],
			)
			assert_eq(
				rect.end.y - footer_rect.end.y,
				22.0,
				"the footer of line %d sits on the box's bottom margin (%s)" % [index + 1, locale],
			)
			player.advance()
		panel.queue_free()
	TranslationServer.set_locale("en")


## The box grows with a line too long for it, so every line of every scene (both
## 1 June openings included) must leave it at its one height, and the pill and
## button of the last line must stay on it.
func test_every_scene_line_keeps_the_box_its_size_in_the_three_languages() -> void:
	for locale in LOCALES:
		var panel := await _present_scene(locale)
		if panel == null:
			return
		var player := panel.find_child("LinePlayer", true, false) as LinePlayer
		var box := player.find_child("Box", true, false) as Control
		var body := player.find_child("Content", true, false).get_node("Body") as Label
		var pill := panel.find_child("ChapterPill", true, false) as Control
		var next := panel.find_child("Next", true, false) as Button
		var box_rect := box.get_global_rect()
		for row in StoryRules.BEATS:
			if row["kind"] != StoryRules.Kind.SCENE:
				continue
			panel.present(row, 93, 6 * 60, GameRules.MapId.FARM)
			var count: int = (row["lines"] as Array).size()
			for index in count:
				# The label's height trails its text by a frame or two.
				for _frame in 3:
					await get_tree().process_frame
				var where := "%s line %d (%s)" % [row["id"], index + 1, locale]
				assert_eq(box.get_global_rect(), box_rect, where)
				assert_lte(_body_text_height(body), body.size.y + 1.0, where)
				if index < count - 1:
					player.advance()
			for chrome: Control in [pill, next]:
				var rect := chrome.get_global_rect()
				assert_gte(rect.position.x, box_rect.position.x, "%s (%s)" % [chrome.name, locale])
				assert_lte(rect.end.x, box_rect.end.x, "%s (%s)" % [chrome.name, locale])
		panel.queue_free()
	TranslationServer.set_locale("en")


func test_the_last_line_offers_close_and_the_1_june_scene_ends_the_chapter() -> void:
	var endings := {"en": "END OF CHAPTER 1", "zh_TW": "第1章・完", "ja": "第1章・完"}
	var row := StoryRules.beat(&"s5_withered")
	var withered := row.merged(
		{"lines": StoryRules.scene_lines(row, {"last_season_withered": 2, "story": {}})}, true
	)
	for locale in LOCALES:
		var panel := await _present_scene(locale)
		if panel == null:
			return
		var player := panel.find_child("LinePlayer", true, false) as LinePlayer
		var next := panel.find_child("Next", true, false) as Button
		var caption := next.find_child("Text", true, false) as Label
		var spring := panel.chapter_text()
		for index in LINE_COUNT:
			assert_eq(
				caption.atr(caption.text),
				tr("Close") if index == LINE_COUNT - 1 else tr("Next"),
				"line %d (%s)" % [index + 1, locale],
			)
			assert_eq(panel.chapter_text(), spring, "an ordinary scene keeps its pill")
			if index < LINE_COUNT - 1:
				player.advance()

		panel.present(withered, 93, 6 * 60, GameRules.MapId.FARM)
		var summer := tr("CHAPTER %d · %s") % [1, tr("Summer").to_upper()]
		var lines: int = (withered["lines"] as Array).size()
		for index in lines - 1:
			assert_eq(panel.chapter_text(), summer, "line %d (%s)" % [index + 1, locale])
			assert_eq(caption.atr(caption.text), tr("Next"))
			player.advance()
		assert_eq(panel.line_counter_text(), "%d / %d" % [lines, lines])
		assert_eq(panel.chapter_text(), endings[locale])
		assert_eq(caption.atr(caption.text), tr("Close"))
		panel.present(withered, 93, 6 * 60, GameRules.MapId.FARM)
		assert_eq(panel.chapter_text(), endings[locale], "a re-render keeps the ending")
		panel.queue_free()


func test_the_skip_hint_reads_on_the_white_box() -> void:
	var panel := await _present_scene()
	if panel == null:
		return
	var skip := panel.find_child("StorySkip", true, false) as Button
	var captions: Array[String] = []
	for node in skip.find_children("*", "Label", true, false):
		var caption := node as Label
		if caption.name != "Key":
			captions.append(caption.text)
			assert_eq(
				caption.get_theme_color("font_color"),
				UiStyle.INK_MUTED,
				"a white caption would vanish into the white box",
			)
	assert_eq(captions, ["skip"] as Array[String])


func test_the_top_line_stays_rounded_and_follows_each_line_kind() -> void:
	var panel := await _present_scene()
	if panel == null:
		return
	var player := panel.find_child("LinePlayer", true, false) as LinePlayer
	# Narration, thought, narration, thought: the line's kind picks the colours.
	for index in 4:
		var line: Dictionary = StoryRules.beat(SCENE_BEAT)["lines"][index]
		await _assert_band(player, int(line["kind"]) == ContentRules.LineKind.INNER_VOICE)
		player.advance()

	# Coming back after a session card keeps the thought's colours.
	assert_eq(panel.line_counter_text(), "5 / %d" % LINE_COUNT)
	panel.visible = false
	await get_tree().process_frame
	panel.visible = true
	panel.present(StoryRules.beat(SCENE_BEAT), 1, 9 * 60 + 40, GameRules.MapId.FARM)
	await _assert_band(player, true)


func test_a_scene_that_opens_on_a_thought_has_the_violet_top_line() -> void:
	var panel := await _present_scene()
	if panel == null:
		return
	panel.present(
		{
			"id": &"thought_first",
			"chapter": 1,
			"lines": [{"kind": ContentRules.LineKind.INNER_VOICE, "text": "..."}],
		},
		1,
		9 * 60,
		GameRules.MapId.FARM,
	)
	await _assert_band(panel.find_child("LinePlayer", true, false) as LinePlayer, true)


func test_passed_dots_are_tinted_apart_from_the_ones_to_come() -> void:
	var panel := await _present_scene()
	if panel == null:
		return
	var player := panel.find_child("LinePlayer", true, false) as LinePlayer
	player.advance()
	player.advance()
	var dots := panel.find_child("Dots", true, false)
	var fills: Array[Color] = []
	for index in 4:
		var dot := dots.get_child(index) as PanelContainer
		fills.append((dot.get_theme_stylebox("panel") as StyleBoxFlat).bg_color)
	assert_eq(
		fills,
		[Color("ffb3cb"), Color("ffb3cb"), UiStyle.ACCENT, Color("f0d6e0")] as Array[Color],
		"passed, passed, current, to come",
	)


func test_an_acknowledged_scene_stops_its_line_player() -> void:
	for keycode in [KEY_ESCAPE, KEY_ENTER]:
		var panel := await _present_scene()
		if panel == null:
			return
		var player := panel.find_child("LinePlayer", true, false) as LinePlayer
		watch_signals(panel)
		panel.animate = true
		if keycode == KEY_ENTER:
			# Onto the last line, still typing: Enter finishes it, then the scene.
			for _line in LINE_COUNT - 2:
				player.advance()
				player.advance()
			player.advance()
		else:
			# Coming back from behind another card types the current line again.
			panel.visible = false
			panel.visible = true
			_present_beat(panel)
			assert_true(player.is_processing(), "a playing scene processes")
		assert_false(player.is_line_revealed(), "the line is still typing")
		await _press_key(keycode)
		if keycode == KEY_ENTER:
			await _press_key(keycode)
		assert_signal_emit_count(panel, "scene_acknowledged", 1)
		assert_false(player.is_running(&"reveal"), "no reveal outlives the scene")
		assert_false(player.is_processing(), "the hidden scene stops processing")
		_present_beat(panel)
		assert_eq(
			panel.line_counter_text(), "1 / %d" % LINE_COUNT,
			"the same beat presented after an acknowledge starts over",
		)
		panel.queue_free()


func test_a_scene_hidden_by_another_card_stops_and_keeps_its_line() -> void:
	var panel := await _present_scene()
	if panel == null:
		return
	var player := panel.find_child("LinePlayer", true, false) as LinePlayer
	panel.animate = true
	player.advance()
	assert_true(player.is_processing())
	assert_true(player.is_running(&"reveal"), "line 2 is typing")
	panel.visible = false
	assert_false(player.is_processing(), "a hidden scene does not process")
	assert_false(player.is_running(&"reveal"), "nor type")
	watch_signals(player)
	panel.animate = false
	assert_signal_not_emitted(player, "line_shown", "turning motion off redraws nothing hidden")
	panel.visible = true
	_present_beat(panel)
	assert_eq(panel.line_counter_text(), "2 / %d" % LINE_COUNT, "it comes back on its line")


func test_only_a_line_with_a_name_tag_pops_the_tag_in() -> void:
	var panel := await _present_scene()
	if panel == null:
		return
	var player := panel.find_child("LinePlayer", true, false) as LinePlayer
	panel.animate = true
	var kinds := {}
	for index in range(1, LINE_COUNT):
		# The last line's pop may still run; only this line's counts.
		player.kill_tween(&"name")
		player.advance()
		var kind := int(StoryRules.beat(SCENE_BEAT)["lines"][index]["kind"])
		kinds[kind] = true
		assert_eq(
			player.is_running(&"name"), kind != ContentRules.LineKind.NARRATION, "line %d" % (index + 1)
		)
		player.advance()
	assert_true(kinds.has(ContentRules.LineKind.NARRATION), "both kinds were played")
	assert_gt(kinds.size(), 1, "both kinds were played")


## The band is a texture built for its own size (so its corners follow the
## card's), in the thought gradient or the accent one.
func _assert_band(player: LinePlayer, thought: bool) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var band := player.find_child("Band", true, false) as Control
	var fill := band.find_child("Gradient", true, false) as TextureRect
	var image := fill.texture.get_image()
	assert_eq(image.get_size(), Vector2i(band.size), "the texture is built for the band")
	assert_eq(image.get_pixel(0, 0).a, 0.0, "the left corner is rounded away")
	assert_eq(image.get_pixel(image.get_width() - 1, 0).a, 0.0, "and the right one")
	var colors: Array[Color] = (
		LinePlayer.THOUGHT_GRADIENT if thought else UiStyle.HEADER_GRADIENT
	)
	var expected := colors[1] if colors.size() == 3 else colors[0].lerp(colors[1], 0.5)
	var middle := image.get_pixel(image.get_width() / 2, image.get_height() / 2)
	for channel in 3:
		assert_almost_eq(middle[channel], expected[channel], 0.02, "the band's colour")


func _body_text_height(body: Label) -> float:
	# The height the rendered body needs at the width the label is given,
	# measured with the label's own font (the slanted thought font included).
	# The label auto-translates its text, so measure the atr() string the
	# engine really lays out, not the English source in `body.text`. The box
	# grows with the wrapped text, so a converged label always holds its full
	# text; this catches one that has been squeezed below its need.
	return (
		body.get_theme_font("font")
			.get_multiline_string_size(
				body.atr(body.text),
				HORIZONTAL_ALIGNMENT_LEFT,
				body.size.x,
				body.get_theme_font_size("font_size"),
			)
			.y
	)


func _present_beat(panel: StoryScenePanel) -> void:
	panel.present(StoryRules.beat(SCENE_BEAT), 1, 9 * 60 + 40, GameRules.MapId.FARM)


func _present_scene(locale := "en") -> StoryScenePanel:
	get_window().size = UiSettings.WINDOW_SIZE
	TranslationServer.set_locale(locale)
	var panel := (
		load("res://scenes/ui/story_scene_panel.tscn") as PackedScene
	).instantiate() as StoryScenePanel
	assert_not_null(panel)
	if panel == null:
		return null
	var top := CanvasLayer.new()
	top.layer = 128
	add_child_autoqfree(top)
	top.add_child(panel)
	panel.visible = true
	panel.animate = false
	await get_tree().process_frame
	_present_beat(panel)
	await get_tree().process_frame
	return panel
