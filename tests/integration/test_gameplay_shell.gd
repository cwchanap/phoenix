extends GutTest

const MARKET_DAY := 31
const SETTINGS_PATH := "user://phoenix-task9-gameplay-settings.cfg"
# Inert, non-farm fixture target with an unobstructed stand cell: plain
# grass west of the approved village-sign (40,17) and vending (41,18) props.
const INERT_CELL := Vector2i(39, 17)
const OVERNIGHT_SAVE_PATH := "user://phoenix-hpa-460-overnight-ownership.json"

func before_each() -> void:
    _clean_settings()

func after_each() -> void:
    _clean_settings()

func _clean_settings() -> void:
    for path in [SETTINGS_PATH, OVERNIGHT_SAVE_PATH]:
        if FileAccess.file_exists(path):
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _spawn_world(
    acknowledge_intro: bool, settings: UiSettings = null, prologue_motion := false
) -> WorldShell:
    var packed := load("res://scenes/world/world.tscn") as PackedScene
    assert_not_null(packed)
    if packed == null:
        return null
    var world := packed.instantiate() as WorldShell
    assert_not_null(world)
    if world == null:
        return null
    if settings != null:
        world.configure(null, null, settings)
    world.clock_running = false
    world.action_animations_enabled = false
    add_child_autoqfree(world)
    # Like clock_running: fixtures page the prologue one whole page per Enter.
    (world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay).animate = prologue_motion
    if acknowledge_intro:
        var accepted := InputEventAction.new()
        accepted.action = &"ui_cancel"
        accepted.pressed = true
        world.get_viewport().push_input(accepted)
        var released := InputEventAction.new()
        released.action = &"ui_cancel"
        released.pressed = false
        world.get_viewport().push_input(released)
    return world

func _world() -> WorldShell:
    return _spawn_world(true)

## HPA-1276: the shared fixture opts animations out; pose tests opt back in
## before the world's first work dispatch, like the dedicated pose fixtures.
## The settled frames flush the acknowledged prologue's deferred effect
## frees, so pose tests add no GUT orphans on top of the fixture baseline.
func _animated_world() -> WorldShell:
    var world := _world()
    world.action_animations_enabled = true
    await get_tree().process_frame
    await get_tree().process_frame
    return world

func _settings_world() -> WorldShell:
    return _spawn_world(true, UiSettings.load(SETTINGS_PATH))

func _locked_world() -> WorldShell:
    return _spawn_world(false)

func _restore_weather(world: WorldShell, weather_key: StringName) -> void:
    var state := world._session.state()
    state["weather"] = weather_key
    var history: Array = state["weather_history"]
    history[history.size() - 1] = weather_key
    state["weather_history"] = history
    assert_true(world._session.restore_state(state))

func _players_with_stream(parent: Node, stream_path: String) -> Array:
    return parent.get_children().filter(
        func(child: Node) -> bool:
            return (
                child is AudioStreamPlayer
                and (child as AudioStreamPlayer).stream != null
                and (child as AudioStreamPlayer).stream.resource_path == stream_path
            )
    )

## The farmer's hat top sits this many world pixels above the feet.
const PLAYER_HAT_TOP := 36.0

func test_farming_prompt_never_covers_the_farmer() -> void:
    var world := _world()
    var prompt := _chrome(_hud(world)).get_node("Prompt") as Control
    var cell: Vector2i = WorldContract.farm_cells()[7]
    for facing in [
        WorldMath.Facing.UP,
        WorldMath.Facing.RIGHT,
        WorldMath.Facing.DOWN,
        WorldMath.Facing.LEFT,
    ]:
        await _place_target(world, cell, facing)
        # Let the camera apply its zoom so canvas pixels are screen pixels.
        await get_tree().process_frame
        await get_tree().process_frame
        assert_almost_eq(
            world.get_viewport().get_canvas_transform().get_scale(),
            world.player.camera.zoom,
            Vector2(0.001, 0.001),
        )
        world._process(0.0)
        assert_eq(world.player.current_target_cell(), cell)
        assert_true(prompt.visible)
        var hat := world.get_viewport().get_canvas_transform() * (
            world.player.global_position - Vector2(0, PLAYER_HAT_TOP)
        )
        assert_lt(
            prompt.position.y, hat.y,
            "facing %d: the prompt's pointer tip must sit above the hat" % facing,
        )

func test_fresh_opening_blocks_world_input() -> void:
    var world := _locked_world()
    var opening := world.hud.get_node(
        "HudRoot/OnboardingOverlay/OpeningPanel"
    ) as Control
    assert_true(opening.visible)
    assert_false(world._world_input_enabled)
    assert_false(world._session.state()["intro_acknowledged"])
    assert_eq(world.hud.prompt_text(), "")

func test_hud_draws_natively_with_the_prompt_above_the_target_cell() -> void:
    var world := _world()
    var hud := _hud(world)
    var hud_root := hud.get_node("HudRoot") as Control
    assert_eq(hud_root.size, Vector2(UiSettings.WINDOW_SIZE))
    assert_eq(hud_root.scale, Vector2.ONE)
    var cell: Vector2i = WorldContract.farm_cells()[0]
    await _place_target(world, cell)
    world._process(0.0)
    var prompt := _chrome(hud).get_node("Prompt") as Control
    assert_true(prompt.visible)
    var canvas := world.get_viewport().get_canvas_transform()
    var centre := canvas * _cell_center(cell)
    var above_hat := canvas * (
        world.player.global_position - Vector2(0, WorldShell.PROMPT_PLAYER_CLEARANCE)
    )
    assert_eq(
        prompt.position,
        Vector2(centre.x, minf(centre.y, above_hat.y)) - Vector2(0, HudChrome.PROMPT_LIFT),
    )
    assert_eq(hud.prompt_icon(), hud.action_icon(GameRules.FarmingAction.HOE))
    var bubble := prompt.get_node("Bubble") as Control
    assert_almost_eq(bubble.position.x + bubble.size.x / 2.0, 0.0, 0.5, "bubble centres on the cell")
    assert_almost_eq(bubble.position.y + bubble.size.y, -HudChrome.POINTER_SIZE, 0.5)

func test_start_releases_gate_and_tutorial_card_guides_first_actions() -> void:
    var world := _world()
    if world == null:
        return
    var overlay := world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    var card := overlay.get_parent().get_node("Notices/TutorialCard") as Control
    assert_false(overlay.is_opening_visible())
    assert_true(card.visible)
    assert_eq(_card_title(card).text, "Prepare the field")
    assert_true(world._world_input_enabled)

    await _press_physical_key(KEY_TAB)
    assert_false(card.visible)
    assert_eq(overlay._dismissed, [&"farm_basics"], "physical Tab dismisses the visible tip once")
    assert_false(
        world._session.snapshot()["tutorial"][&"farm_basics"],
        "a dismissed tip never completes the session tutorial",
    )

    var cell: Vector2i = WorldContract.farm_cells()[0]
    await _place_target(world, cell)
    world._process(0.0)
    assert_eq(world.hud.prompt_icon(), world.hud.action_icon(GameRules.FarmingAction.HOE))
    world.use_target_action()
    assert_true(world._session.snapshot()["tutorial"][&"farm_basics"])
    world._process(0.0)
    assert_eq(world.hud.prompt_icon(), world.hud.action_icon(GameRules.FarmingAction.SEEDS))
    assert_true(card.visible)
    assert_eq(_card_title(card).text, "Plant a seed")

    var dismiss := card.find_child("Dismiss", true, false) as Button
    var runner_gui := _hide_runner_gui()
    await _click_control(dismiss)
    if runner_gui != null:
        runner_gui.visible = true
    assert_false(card.visible)
    assert_eq(
        overlay._dismissed,
        [&"farm_basics", &"plant"],
        "the dismiss row records the same prompt the key did",
    )

func test_seed_slot_keys_and_clicks_pick_the_same_slots() -> void:
    var world := _world()
    var hud := _hud(world)
    var row := hud.seed_slot_row()
    assert_eq(row.picked_name_text(), "Turnip")
    assert_eq(row.slot_count_text(0), "3")
    _give_seeds(world, {&"pumpkin": 1, &"melon": 2})

    # Pressing key 2 picks Pumpkin (slot 1); pressing empty key 4 does nothing.
    var key2 := InputEventKey.new()
    key2.physical_keycode = KEY_2
    key2.pressed = true
    hud._unhandled_input(key2)
    assert_eq(world._session.snapshot()["selected_seed"], &"pumpkin")
    assert_eq(world._session.snapshot()["picked_slot"], 1)
    assert_eq(row.picked_name_text(), "Pumpkin")
    assert_eq(row.slot_count_text(1), "1")

    var key4 := InputEventKey.new()
    key4.physical_keycode = KEY_4
    key4.pressed = true
    hud._unhandled_input(key4)
    assert_eq(world._session.snapshot()["picked_slot"], 1, "empty slot ignores key press")
    assert_eq(hud.toast_text(), "")

    # Clicking slot 3 picks Melon (slot 2), matching the key path.
    row.slot_button(2).pressed.emit()
    assert_eq(world._session.snapshot()["selected_seed"], &"melon")
    assert_eq(world._session.snapshot()["picked_slot"], 2)
    assert_eq(row.picked_name_text(), "Melon")
    assert_eq(row.slot_count_text(2), "2")

    # Clicking slot 1 picks Turnip again.
    row.slot_button(0).pressed.emit()
    assert_eq(world._session.snapshot()["selected_seed"], &"turnip")
    assert_eq(world._session.snapshot()["picked_slot"], 0)
    assert_eq(row.slot_count_text(0), "3")

func _give_seeds(world: WorldShell, extra: Dictionary) -> void:
    var state := world._session.state()
    var slots := SeedSlots.canonical_slots(state["seed_slots"])
    for key in extra:
        var seed_id := StringName("%s_seeds" % key)
        state["bag"][seed_id] = extra[key]
        if int(extra[key]) > 0:
            slots = SeedSlots.auto_fill(slots, seed_id, state["bag"])
    state["seed_slots"] = slots
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()

func test_tip_follows_allowed_phone_menus_and_tab_dismisses_inside_settings() -> void:
    var world := _settings_world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var overlay := hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    var card := overlay.get_parent().get_node("Notices/TutorialCard") as Control
    assert_true(card.visible, "the undismissed tip is visible in the world")

    for entry in [
        {
            "name": "PausePanel",
            "open": Callable(hud, "open_pause"),
            "close": Callable(hud, "close_pause"),
        },
        {
            "name": "BagPanel",
            "open": Callable(hud, "open_bag"),
            "close": Callable(hud, "close_bag"),
        },
        {
            "name": "AlmanacPanel",
            "open": Callable(hud, "open_almanac"),
            "close": Callable(hud, "close_almanac"),
        },
        {
            "name": "CalendarPanel",
            "open": Callable(hud, "open_calendar"),
            "close": Callable(hud, "close_calendar"),
        },
        {
            "name": "MessagesPanel",
            "open": Callable(hud, "open_messages"),
            "close": Callable(hud, "close_messages"),
        },
    ]:
        (entry["open"] as Callable).call()
        var panel := _panel(hud, entry["name"])
        assert_true(panel.visible, entry["name"])
        assert_true(card.visible, "%s keeps the tip visible" % entry["name"])
        assert_false(world._world_input_enabled, "%s still gates the world" % entry["name"])
        assert_false(_chrome(hud).visible, "%s still hides HUD chrome" % entry["name"])
        var elapsed := world._clock_elapsed_seconds
        var minutes := int(world._session.snapshot()["time_minutes"])
        world._advance_passive_clock(3.0)
        assert_eq(world._clock_elapsed_seconds, elapsed, entry["name"])
        assert_eq(int(world._session.snapshot()["time_minutes"]), minutes, entry["name"])
        (entry["close"] as Callable).call()
        assert_false(panel.visible, entry["name"])
        assert_true(card.visible, "%s close restores the tip" % entry["name"])

    hud.open_pause()
    hud.open_settings()
    var settings := hud._settings_panel
    assert_true(settings.visible)
    assert_true(card.visible, "Settings keeps the tip visible")
    assert_false(world._world_input_enabled, "Settings still gates the world")
    var settings_elapsed := world._clock_elapsed_seconds
    var settings_minutes := int(world._session.snapshot()["time_minutes"])
    world._advance_passive_clock(3.0)
    assert_eq(world._clock_elapsed_seconds, settings_elapsed, "Settings pauses the clock")
    assert_eq(
        int(world._session.snapshot()["time_minutes"]),
        settings_minutes,
        "Settings pauses the clock",
    )
    # Adjusting a setting re-runs apply_settings -> set_tutorial_cards_enabled;
    # the allowed menu must keep the card visible across that refresh.
    settings._adjust(1)
    assert_true(settings.visible)
    assert_true(card.visible, "a settings refresh does not hide the tip")

    var state_before := world._session.snapshot()
    var music_before := hud._settings.music
    await _press_physical_key(KEY_TAB)
    assert_true(settings.visible, "Tab does not close the menu")
    assert_false(card.visible)
    assert_eq(overlay._dismissed, [&"farm_basics"])
    assert_eq(world._session.snapshot(), state_before, "Tab changes nothing but the tip")
    assert_eq(hud._settings.music, music_before, "Tab never adjusts a setting")

    hud.close_settings()
    hud.close_pause()
    assert_false(hud.has_blocking_modal())
    assert_false(card.visible, "the dismissed tip does not resurrect after close")

func test_tutorial_cards_preference_off_hides_the_tip_and_on_recomputes_it() -> void:
    var settings := UiSettings.load(SETTINGS_PATH)
    var world := _spawn_world(true, settings)
    if world == null:
        return
    var overlay := world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    var card := overlay.get_parent().get_node("Notices/TutorialCard") as Control
    assert_true(card.visible)
    settings.tutorial_cards = false
    world.hud.apply_settings()
    assert_false(card.visible)
    await _press_physical_key(KEY_TAB)
    assert_eq(overlay._dismissed.size(), 0, "a disabled tip cannot be dismissed")
    settings.tutorial_cards = true
    world.hud.apply_settings()
    assert_true(card.visible, "turning tips on recomputes the eligible prompt")
    assert_eq(_card_title(card).text, "Prepare the field")

func test_tab_ignores_the_prologue_and_masked_modals() -> void:
    var locked := _locked_world()
    if locked == null:
        return
    var locked_overlay := locked.hud.get_node(
        "HudRoot/OnboardingOverlay"
    ) as OnboardingOverlay
    var opening := locked_overlay.get_node("OpeningPanel") as Control
    var page: int = int(locked_overlay.current_page()["page_number"])
    assert_true(opening.visible)
    watch_signals(locked_overlay)
    await _press_physical_key(KEY_TAB)
    assert_eq(locked_overlay.current_page()["page_number"], page, "Tab never advances the prologue")
    assert_true(opening.visible, "Tab never dismisses the prologue")
    assert_signal_not_emitted(locked_overlay, "intro_acknowledged")
    assert_eq(locked_overlay._dismissed.size(), 0)

    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var overlay := hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    var card := overlay.get_parent().get_node("Notices/TutorialCard") as Control
    assert_true(card.visible)
    for entry in [
        {
            "name": "ShopPanel",
            "open": Callable(hud, "open_shop"),
            "close": Callable(hud, "close_shop"),
        },
        {
            "name": "ShippingPanel",
            "open": Callable(hud, "open_shipping"),
            "close": Callable(hud, "close_shipping"),
        },
        {
            "name": "SleepPanel",
            "open": Callable(hud, "open_sleep_confirmation"),
            "close": Callable(hud, "close_sleep_confirmation"),
        },
        {
            "name": "MarketConfirmPanel",
            "open": Callable(hud, "open_market_confirmation"),
            "close": Callable(hud, "close_market_confirmation"),
        },
        {
            "name": "DialoguePanel",
            "open": Callable(hud, "open_dialogue").bind(
                VillagerRules.VillagerId.RESIDENT,
                {"code": GameRules.CommandCode.VILLAGER_TALKED, "lines": ["Hello"]},
                world._session.snapshot(),
            ),
            "close": Callable(hud, "close_dialogue"),
        },
    ]:
        (entry["open"] as Callable).call()
        var panel := _panel(hud, entry["name"])
        assert_true(panel.visible, entry["name"])
        assert_false(card.visible, "%s masks the tip" % entry["name"])
        await _press_physical_key(KEY_TAB)
        assert_eq(overlay._dismissed.size(), 0, "%s keeps Tab for itself" % entry["name"])
        assert_true(panel.visible, "%s stays open on Tab" % entry["name"])
        assert_false(card.visible)
        (entry["close"] as Callable).call()
        assert_false(panel.visible, entry["name"])
        assert_true(card.visible, "%s close restores the undismissed tip" % entry["name"])

    hud.play_travel(GameRules.MapId.TOWN, 360, 390, func() -> void: pass)
    var travel := _travel_overlay(hud)
    assert_true(travel.visible)
    assert_false(card.visible, "travel masks the tip")
    await _press_physical_key(KEY_TAB)
    assert_eq(overlay._dismissed.size(), 0, "travel keeps Tab for itself")
    assert_true(travel.visible, "travel stays up on Tab")
    assert_false(card.visible)
    _finish_travel(hud)
    assert_false(travel.visible)
    assert_true(card.visible, "travel close restores the undismissed tip")

func test_tab_requires_a_fresh_unmodified_press_on_a_visible_prompt() -> void:
    var world := _world()
    if world == null:
        return
    var overlay := world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    var card := overlay.get_parent().get_node("Notices/TutorialCard") as Control
    assert_true(card.visible)

    await _press_physical_key(KEY_TAB, false, false, true)
    assert_eq(overlay._dismissed.size(), 0, "Shift+Tab never dismisses")
    assert_true(card.visible)

    var echo := InputEventKey.new()
    echo.keycode = KEY_TAB
    echo.physical_keycode = KEY_TAB
    echo.pressed = true
    echo.echo = true
    get_viewport().push_input(echo)
    await get_tree().process_frame
    assert_eq(overlay._dismissed.size(), 0, "an echoed repeat never dismisses")
    assert_true(card.visible)

    await _press_physical_key(KEY_TAB)
    assert_eq(overlay._dismissed, [&"farm_basics"])

    var cell: Vector2i = WorldContract.farm_cells()[0]
    await _place_target(world, cell)
    world._process(0.0)
    world.use_target_action()
    world._process(0.0)
    assert_true(card.visible)
    assert_eq(_card_title(card).text, "Plant a seed")

    var repeat := InputEventKey.new()
    repeat.keycode = KEY_TAB
    repeat.physical_keycode = KEY_TAB
    repeat.pressed = true
    repeat.echo = true
    get_viewport().push_input(repeat)
    await get_tree().process_frame
    assert_eq(overlay._dismissed.size(), 1, "a held Tab cannot dismiss the next tip")
    assert_true(card.visible)
    await _press_physical_key(KEY_TAB)
    assert_eq(overlay._dismissed, [&"farm_basics", &"plant"])

func test_tab_takes_focus_only_while_a_tip_is_visible() -> void:
    var world := _world()
    if world == null:
        return
    var overlay := world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    var card := overlay.get_parent().get_node("Notices/TutorialCard") as Control
    assert_true(card.visible)

    # Known focus order while the tip is up: the tip must take Tab for itself
    # (dismiss without traversal), and with no tip Tab keeps its normal order.
    var first := Button.new()
    first.name = "FocusFirst"
    first.focus_mode = Control.FOCUS_ALL
    add_child_autoqfree(first)
    var second := Button.new()
    second.name = "FocusSecond"
    second.focus_mode = Control.FOCUS_ALL
    add_child_autoqfree(second)
    first.focus_next = first.get_path_to(second)
    first.grab_focus()
    assert_same(get_viewport().gui_get_focus_owner(), first)

    await _press_physical_key(KEY_TAB)
    assert_false(card.visible)
    assert_eq(overlay._dismissed, [&"farm_basics"])
    assert_eq(overlay._current_prompt_id, &"")
    assert_same(
        get_viewport().gui_get_focus_owner(),
        first,
        "a visible tip consumes Tab before focus traversal",
    )

    await _press_physical_key(KEY_TAB)
    assert_same(
        get_viewport().gui_get_focus_owner(),
        second,
        "with no tip, Tab keeps its normal focus traversal",
    )
    assert_eq(overlay._dismissed, [&"farm_basics"], "Tab adds no second dismissal")

func test_dismiss_hitbox_covers_the_translated_caption_after_a_language_switch() -> void:
    TranslationServer.set_locale("ja")
    var settings := UiSettings.new()
    settings.language = "ja"
    var world := _spawn_world(true, settings)
    if world == null:
        TranslationServer.set_locale("en")
        return
    var overlay := world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    var card := overlay.get_parent().get_node("Notices/TutorialCard") as Control
    var dismiss := card.find_child("Dismiss", true, false) as Button
    assert_not_null(dismiss)
    if dismiss == null:
        TranslationServer.set_locale("en")
        return
    var hint := dismiss.get_child(0) as Control
    assert_not_null(hint)
    if hint == null:
        TranslationServer.set_locale("en")
        return
    await get_tree().process_frame
    await get_tree().process_frame
    var japanese_width := hint.get_combined_minimum_size().x

    settings.language = "en"
    world.hud.apply_settings()
    await get_tree().process_frame
    await get_tree().process_frame
    var english_width := hint.get_combined_minimum_size().x
    assert_gt(english_width, japanese_width, "the English caption is wider than Japanese")
    var caption_edge := Vector2(
        hint.get_global_rect().end.x - 4.0,
        hint.get_global_rect().get_center().y,
    )
    var runner_gui := _hide_runner_gui()
    await _mouse_left(caption_edge, true)
    await _mouse_left(caption_edge, false)
    if runner_gui != null:
        runner_gui.visible = true
    TranslationServer.set_locale("en")
    assert_false(card.visible, "the translated caption edge is inside the dismiss hitbox")
    assert_eq(overlay._dismissed, [&"farm_basics"])

func test_mouse_dismisses_the_tip_over_an_allowed_menu_without_blocking_it() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var hud_root := hud.get_node("HudRoot") as Control
    var overlay := hud_root.get_node("OnboardingOverlay") as OnboardingOverlay
    var card := overlay.get_parent().get_node("Notices/TutorialCard") as Control
    var dismiss := card.find_child("Dismiss", true, false) as Button
    assert_not_null(dismiss)
    if dismiss == null:
        return
    for node in card.find_children("*", "Control", true, false):
        var child := node as Control
        if child != dismiss:
            assert_eq(
                child.mouse_filter,
                Control.MOUSE_FILTER_IGNORE,
                "%s under TutorialCard must ignore pointer events" % child.name,
            )
    assert_eq(card.mouse_filter, Control.MOUSE_FILTER_IGNORE)
    hud.open_pause()
    assert_true(_panel(hud, "PausePanel").visible)
    assert_true(card.visible)
    await get_tree().process_frame
    var card_rect := card.get_global_rect()
    var probe := Button.new()
    probe.name = "ClickThroughProbe"
    probe.focus_mode = Control.FOCUS_NONE
    probe.position = card_rect.position
    probe.size = card_rect.size
    var probe_clicks := [0]
    probe.pressed.connect(func() -> void: probe_clicks[0] += 1)
    hud_root.add_child(probe)
    hud_root.move_child(probe, hud_root.get_node("Notices").get_index())
    var runner_gui := _hide_runner_gui()
    assert_false(
        dismiss.get_global_rect().has_point(card_rect.get_center()),
        "the card center hits the body, not Dismiss",
    )
    await _click_control(card)
    assert_eq(probe_clicks[0], 1, "a click on the tip body passes through to a control below")
    assert_true(card.visible, "the notification body is nonblocking paint")
    assert_true(_panel(hud, "PausePanel").visible, "a click on the tip body never closes the menu")
    await _click_control(dismiss)
    if runner_gui != null:
        runner_gui.visible = true
    probe.queue_free()
    assert_false(card.visible)
    assert_true(_panel(hud, "PausePanel").visible, "dismissing the tip leaves the menu open")
    assert_eq(overlay._dismissed, [&"farm_basics"])

func test_dismiss_tutorial_action_is_unmodified_physical_tab() -> void:
    assert_true(InputMap.has_action(&"dismiss_tutorial"))
    var events := InputMap.action_get_events(&"dismiss_tutorial")
    assert_eq(events.size(), 1)
    var key := events[0] as InputEventKey
    assert_not_null(key)
    if key == null:
        return
    assert_eq(key.physical_keycode, KEY_TAB)
    assert_eq(key.keycode, 0)
    assert_false(
        key.shift_pressed or key.ctrl_pressed or key.alt_pressed or key.meta_pressed,
        "the action is the unmodified Tab press",
    )

func test_tip_layer_sits_above_phone_menus_below_travel_and_toast() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var root := hud.get_node("HudRoot") as Control
    var notices := root.get_node("Notices") as Control
    var overlay := root.get_node("OnboardingOverlay") as Control
    var travel := root.get_node("TravelOverlay") as Control
    var toast := root.get_node("Toast") as Control
    assert_lt(notices.get_index(), overlay.get_index(), "notices sit below prologue")
    assert_lt(overlay.get_index(), travel.get_index(), "the prologue sits below travel")
    assert_lt(travel.get_index(), toast.get_index(), "travel sits below the toast")
    var card := notices.get_node("TutorialCard") as Control
    var menus := [
        {
            "name": "PausePanel",
            "open": Callable(hud, "open_pause"),
            "close": Callable(hud, "close_pause"),
        },
        {
            "name": "BagPanel",
            "open": Callable(hud, "open_bag"),
            "close": Callable(hud, "close_bag"),
        },
        {
            "name": "AlmanacPanel",
            "open": Callable(hud, "open_almanac"),
            "close": Callable(hud, "close_almanac"),
        },
        {
            "name": "CalendarPanel",
            "open": Callable(hud, "open_calendar"),
            "close": Callable(hud, "close_calendar"),
        },
        {
            "name": "MessagesPanel",
            "open": Callable(hud, "open_messages"),
            "close": Callable(hud, "close_messages"),
        },
    ]
    for entry in menus:
        assert_gt(
            notices.get_index(),
            _panel(hud, entry["name"]).get_index(),
            "%s draws below the notices layer" % entry["name"],
        )
    assert_gt(
        notices.get_index(),
        _panel(hud, "SettingsPanel").get_index(),
        "SettingsPanel draws below the notices layer",
    )
    for locale in UiSettings.LANGUAGES:
        TranslationServer.set_locale(locale)
        await get_tree().process_frame
        await get_tree().process_frame
        for entry in menus:
            (entry["open"] as Callable).call()
            await get_tree().process_frame
            assert_true(card.visible, "%s %s keeps the tip visible" % [locale, entry["name"]])
            var phone := _panel(hud, entry["name"]).find_child(
                "PhoneFrame", true, false
            ) as Control
            assert_not_null(phone, "%s has a phone frame" % entry["name"])
            if phone != null:
                var tip_rect := card.get_global_rect()
                var phone_rect := phone.get_global_rect()
                assert_false(
                    tip_rect.intersects(phone_rect),
                    "%s %s: tip %s must not overlap phone %s" % [
                        locale, entry["name"], tip_rect, phone_rect
                    ],
                )
            (entry["close"] as Callable).call()
        hud.open_pause()
        hud.open_settings()
        await get_tree().process_frame
        assert_true(card.visible, "%s Settings keeps the tip visible" % locale)
        var settings_phone := _panel(hud, "SettingsPanel").find_child(
            "PhoneFrame", true, false
        ) as Control
        assert_not_null(settings_phone, "SettingsPanel has a phone frame")
        if settings_phone != null:
            assert_false(
                card.get_global_rect().intersects(settings_phone.get_global_rect()),
                "%s SettingsPanel: the tip must not overlap the phone" % locale,
            )
        hud.close_settings()
        hud.close_pause()
    TranslationServer.set_locale("en")

func test_morning_summary_close_recomputes_the_tip_without_another_render() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var overlay := hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    var card := overlay.get_parent().get_node("Notices/TutorialCard") as Control
    assert_true(card.visible)
    var snapshot := world._session.snapshot()
    snapshot["pending_morning_summary"] = {"completed_day": 1, "next_day": 2}
    hud.render(snapshot)
    var summary := _panel(hud, "MorningSummaryPanel")
    assert_true(summary.visible)
    assert_false(card.visible)
    await _press_physical_key(KEY_TAB)
    assert_eq(overlay._dismissed.size(), 0, "the morning summary keeps Tab")
    assert_true(summary.visible)
    # The acknowledged path can reconcile after the close without a new render;
    # clearing suppression alone must recompute the last snapshot's prompt.
    hud._set_session_modal_visible(summary, false)
    assert_false(summary.visible)
    assert_true(card.visible, "closing the summary restores the undismissed tip")
    assert_eq(_card_title(card).text, "Prepare the field")
    assert_eq(overlay._current_prompt_id, &"farm_basics")

func test_wallet_market_counts_down_and_bin_shows_tomorrows_payout() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var wallet := _chrome(hud).get_node("Wallet") as Control
    var market_segment := wallet.get_node("Market") as Control
    var market := market_segment.get_node("Value") as Label
    var bin := wallet.get_node("Bin") as Control
    var bin_amount := bin.get_node("Value") as Label
    var money := wallet.get_node("Money/Value") as Label
    var bag := wallet.get_node("Bag/Value") as Label
    var snapshot := world._session.snapshot()
    snapshot["day"] = 1
    hud.render(snapshot)
    assert_eq(money.text, "¥15,000")
    assert_eq(money.text, MoneyText.yen(15000), "the wallet amount goes through MoneyText.yen()")
    assert_eq(bag.text, "1 / 40")
    assert_eq(market.text, "30d", "1 March counts to the 31st")
    assert_eq(market_segment.tooltip_text, "Market · in 30 days")
    assert_eq(market_segment.mouse_filter, Control.MOUSE_FILTER_PASS)
    assert_null(market_segment.get("box"), "an ordinary day has no sun chip")
    assert_false(bin.visible, "an empty bin shows no payout")
    snapshot["day"] = 32
    hud.render(snapshot)
    assert_eq(market.text, "29d", "1 April counts to the 30th")
    assert_eq(market_segment.tooltip_text, "Market · in 29 days")
    snapshot["day"] = 30
    snapshot["pending_shipment"] = {&"turnip": 2, &"potato": 1, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}
    hud.render(snapshot)
    assert_eq(market.text, "1d")
    assert_eq(market_segment.tooltip_text, "Market · tomorrow")
    assert_true(bin.visible)
    assert_eq(bin_amount.text, "+¥14,500")
    assert_eq(bin_amount.text, MoneyText.gain(14500), "the payout goes through MoneyText.gain()")
    assert_eq(bin.tooltip_text, "Bin · tomorrow")
    assert_eq(bin.mouse_filter, Control.MOUSE_FILTER_PASS)
    snapshot["day"] = 31
    hud.render(snapshot)
    assert_eq(market.text, "Today")
    assert_eq(
        market_segment.tooltip_text,
        "Market · today — ship crops, then visit the market",
    )
    var sun_chip: Variant = market_segment.get("box")
    assert_not_null(sun_chip, "market day adds the sun chip")
    if sun_chip != null:
        assert_eq((sun_chip as StyleBoxFlat).bg_color, UiStyle.SUN, "the chip is sun yellow")
    assert_eq(bin_amount.text, "+¥14,500", "the market day bin pays tomorrow too")

    snapshot["bag"] = {
        &"turnip_seeds": 2,
        &"potato": ItemRules.STACK_SIZE * (ItemRules.BAG_STACKS - 1),
    }
    hud.render(snapshot)
    assert_eq(bag.text, "40 / 40")
    assert_eq(bag.get_theme_color("font_color"), UiStyle.BAD, "a full bag turns the counter red")

func test_wallet_market_day_chip_keeps_divider_and_outer_spacing() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var wallet := _chrome(hud).get_node("Wallet") as Control
    var market_segment := wallet.get_node("Market") as Control
    var bag_divider := wallet.get_node("DividerBagMarket") as Control
    var bin_divider := wallet.get_node("DividerMarketBin") as Control
    var bin := wallet.get_node("Bin") as Control
    var snapshot := world._session.snapshot()
    snapshot["day"] = 31
    snapshot["pending_shipment"] = {&"turnip": 2}
    hud.render(snapshot)
    await get_tree().process_frame
    await get_tree().process_frame

    var chip_padding: Vector2 = market_segment.get("chip_padding")
    var segment_rect := market_segment.get_global_rect()
    var chip_rect := Rect2(
        segment_rect.position - Vector2(chip_padding.x, chip_padding.y),
        segment_rect.size + chip_padding * 2.0,
    )
    assert_true(bin.visible, "the pending shipment keeps Bin visible")
    assert_almost_eq(
        chip_rect.position.x - bag_divider.get_global_rect().end.x,
        HudChrome.WALLET_GAP,
        0.5,
        "the market-day chip keeps its gap from the Bag divider",
    )
    assert_almost_eq(
        bin_divider.get_global_rect().position.x - chip_rect.end.x,
        HudChrome.WALLET_GAP,
        0.5,
        "the market-day chip keeps its gap from the Bin divider",
    )

    snapshot["pending_shipment"] = {}
    hud.render(snapshot)
    await get_tree().process_frame
    await get_tree().process_frame
    segment_rect = market_segment.get_global_rect()
    chip_rect = Rect2(
        segment_rect.position - Vector2(chip_padding.x, chip_padding.y),
        segment_rect.size + chip_padding * 2.0,
    )
    assert_false(bin.visible)
    assert_almost_eq(
        wallet.get_global_rect().end.x - chip_rect.end.x,
        HudChrome.WALLET_PADDING,
        0.5,
        "the market-day chip keeps the wallet's outer padding when Bin hides",
    )

func test_wallet_strip_holds_all_segments_and_clock_card_apart_in_every_locale() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var snapshot := world._session.snapshot()
    snapshot["day"] = 31
    snapshot["money"] = 1000000
    snapshot["bag"] = {
        &"turnip_seeds": ItemRules.STACK_SIZE,
        &"potato_seeds": ItemRules.STACK_SIZE * (ItemRules.BAG_STACKS - 1),
    }
    snapshot["pending_shipment"] = {&"turnip": 2}
    var viewport := Rect2(Vector2.ZERO, Vector2(UiSettings.WINDOW_SIZE))
    for locale in ["en", "zh_TW", "ja"]:
        TranslationServer.set_locale(locale)
        hud.render(snapshot)
        await get_tree().process_frame
        await get_tree().process_frame
        var chrome := _chrome(hud)
        var wallet := chrome.get_node("Wallet") as Control
        var clock_card := chrome.get_node("ClockCard") as Control
        var money_segment := wallet.get_node("Money") as Control
        var bag_segment := wallet.get_node("Bag") as Control
        var market_segment := wallet.get_node("Market") as Control
        var bin_segment := wallet.get_node("Bin") as Control
        var money := money_segment.get_node("Value") as Label
        var bag := bag_segment.get_node("Value") as Label
        var market := market_segment.get_node("Value") as Label
        var bin := bin_segment.get_node("Value") as Label
        assert_eq(money.text, "¥1,000,000", "%s: the wallet reads yen" % locale)
        assert_eq(bin.text, "+¥7,000", "%s: the pending bin payout" % locale)
        for segment in [money_segment, bag_segment, market_segment, bin_segment]:
            assert_true(
                segment.is_visible_in_tree(),
                "%s: %s stays visible" % [locale, segment.name],
            )
        for label in [money, bag, market, bin]:
            TextFit.assert_text_fits_label(
                self, label, "%s HUD wallet %s" % [locale, label.get_parent().name]
            )
            assert_true(
                (label.get_parent() as Control).get_global_rect().grow(0.5).encloses(
                    label.get_global_rect()
                ),
                "%s: %s fits its wallet segment" % [locale, label.get_parent().name],
            )
        for control in [wallet, clock_card]:
            assert_true(
                viewport.encloses(control.get_global_rect()),
                "%s: %s stays on screen at %s" % [locale, control.name, control.get_global_rect()],
            )
        assert_false(
            wallet.get_global_rect().intersects(clock_card.get_global_rect()),
            "%s: the wallet strip clears the clock card" % locale,
        )
        var segments: Array[Control] = [money_segment, bag_segment, market_segment, bin_segment]
        for segment in segments:
            assert_true(
                wallet.get_global_rect().grow(0.5).encloses(segment.get_global_rect()),
                "%s: %s fits the wallet strip" % [locale, segment.name],
            )
        for index in segments.size():
            for other in range(index + 1, segments.size()):
                assert_false(
                    segments[index].get_global_rect().intersects(segments[other].get_global_rect()),
                    "%s: %s and %s never cover each other" % [
                        locale, segments[index].name, segments[other].name,
                    ],
                )
        for counter in [bag, market]:
            for other in [money, bag, market, bin]:
                if other == counter:
                    continue
                assert_false(
                    counter.get_global_rect().intersects(other.get_global_rect()),
                    "%s: the %s counter stays clear of %s" % [
                        locale, counter.get_parent().name, other.get_parent().name,
                    ],
                )
    TranslationServer.set_locale("en")

func test_clock_card_and_stamina_pill_render_the_snapshot() -> void:
    var world := _world()
    var hud := _hud(world)
    var chrome := _chrome(hud)
    var card := chrome.get_node("ClockCard") as Control
    var row := card.get_node("Row") as Control
    var fieldwork := card.get_node("Fieldwork") as HudChrome.Bar
    var weather := row.get_node("Weather") as TextureRect
    var clock := row.get_node("Clock") as Label
    var day_label := row.get_node("Date/Day") as Label
    var season_label := row.get_node("Date/Season") as Label
    var stamina := chrome.get_node("Stamina/Row/Bar") as HudChrome.Bar
    var stamina_value := chrome.get_node("Stamina/Row/Numbers/Value") as Label
    var snapshot := world._session.snapshot()
    snapshot["time_minutes"] = 14 * 60
    snapshot["day"] = 3
    snapshot["stamina"] = 14
    snapshot["money"] = 15000
    hud.render(snapshot)
    assert_eq(card.mouse_filter, Control.MOUSE_FILTER_PASS)
    assert_eq(card.tooltip_text, "Sunny · Fieldwork until 22:00")
    assert_eq(weather.texture, HudChrome.SUN_ICON)
    assert_eq(clock.text, "14:00")
    assert_eq(day_label.text, "Wed 3 Mar")
    assert_eq(season_label.text, "Spring")
    assert_almost_eq(fieldwork.ratio, 0.5, 0.001)
    assert_false(_fill_is(fieldwork, UiStyle.SUN), "before 18:00 the bar keeps its own hue")
    assert_almost_eq(stamina.ratio, 0.7, 0.001)
    assert_eq(stamina_value.text, "14")
    assert_eq(stamina_value.get_theme_color("font_color"), UiStyle.LEAF_DEEP)
    assert_eq((chrome.get_node("Wallet/Money/Value") as Label).text, "¥15,000")

    snapshot["time_minutes"] = 18 * 60 + 40
    snapshot["stamina"] = 1
    snapshot["weather"] = GameRules.weather_key(GameRules.Weather.RAINY)
    hud.render(snapshot)
    assert_true(_fill_is(fieldwork, UiStyle.SUN), "late in the day the bar turns amber")
    assert_true(_fill_is(stamina, UiStyle.BAD), "low stamina turns red")
    assert_eq(stamina_value.get_theme_color("font_color"), UiStyle.BAD)
    assert_eq(weather.texture, HudChrome.RAIN_ICON)
    assert_eq(card.tooltip_text, "Rainy · Fieldwork until 22:00")

func test_clock_card_row_fits_the_widest_localised_date() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var card := _chrome(hud).get_node("ClockCard") as Control
    var row := card.get_node("Row") as Control
    var snapshot := world._session.snapshot()
    snapshot["day"] = 306
    TranslationServer.set_locale("zh_TW")
    hud.render(snapshot)
    await get_tree().process_frame
    var localized_width := row.get_global_rect().size.x
    assert_true(
        row.get_global_rect().end.x <= card.get_global_rect().end.x,
        "zh_TW's 12月31日 date line stays inside the clock card",
    )
    assert_almost_eq(row.position.y, 10.0, 0.001, "the compacted row does not jump downward")
    TranslationServer.set_locale("en")
    hud.render(snapshot)
    await get_tree().process_frame
    assert_true(
        row.get_global_rect().end.x <= card.get_global_rect().end.x,
        "the English date line stays inside the clock card",
    )
    assert_lt(
        row.get_global_rect().size.x,
        localized_width,
        "switching back to English shrinks the row from its localized width",
    )
    assert_almost_eq(
        row.get_global_rect().size.x,
        row.get_combined_minimum_size().x,
        0.5,
        "the row width matches the English content again",
    )

func test_clock_card_row_is_stable_for_a_near_threshold_date() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var card := _chrome(hud).get_node("ClockCard") as Control
    var row := card.get_node("Row") as Control
    var snapshot := world._session.snapshot()
    # zh_TW's 31 March date lands near the normal/compact threshold.
    snapshot["day"] = 31
    TranslationServer.set_locale("zh_TW")
    hud.render(snapshot)
    await get_tree().process_frame
    var first_separation := row.get_theme_constant("separation")
    var first_position := row.position
    assert_true(
        row.get_global_rect().end.x <= card.get_global_rect().end.x,
        "the near-threshold date stays inside the clock card",
    )
    for _pass in 3:
        hud.render(snapshot)
        await get_tree().process_frame
        assert_eq(row.get_theme_constant("separation"), first_separation, "row gaps stay stable")
        assert_eq(row.position, first_position, "row position stays stable")
        assert_true(
            row.get_global_rect().end.x <= card.get_global_rect().end.x,
            "repeated renders keep the date inside the clock card",
        )
    TranslationServer.set_locale("en")
    hud.render(snapshot)

func test_shortcuts_hold_hud_tiles_in_table_order_and_decorate_shows_only_in_the_house() -> void:
    var world := _world()
    if world == null:
        return
    var shortcuts := _chrome(_hud(world)).get_node("Shortcuts") as Control
    assert_eq(
        shortcuts.get_children().map(func(child: Node) -> String: return String(child.name)),
        [
            "BagShortcut", "AlmanacShortcut", "CalendarShortcut", "KumoMartShortcut",
            "MessagesShortcut", "DecorateShortcut", "PhoneShortcut",
        ],
    )
    var expected_tooltips := {
        "BagShortcut": "Bag", "AlmanacShortcut": "Almanac",
        "CalendarShortcut": "Calendar", "KumoMartShortcut": "Kumo Mart",
        "MessagesShortcut": "Messages", "DecorateShortcut": "Decorate",
        "PhoneShortcut": "Phone",
    }
    for tile in shortcuts.get_children():
        assert_true(tile is Button, "%s is a Button" % tile.name)
        if tile is Button:
            assert_eq((tile as Button).focus_mode, Control.FOCUS_NONE)
            assert_eq((tile as Button).tooltip_text, expected_tooltips[String(tile.name)])
    var decorate := shortcuts.get_node("DecorateShortcut") as Control
    assert_false(decorate.visible, "Decorate is hidden outside the house")
    await _go_inside(world)
    await get_tree().process_frame
    assert_true(decorate.visible, "Decorate shows inside the house")
    world._session.use_door(HouseContract.DOOR_CELL)
    world.load_map(GameMap.Arrival.DOOR)
    await get_tree().process_frame
    assert_false(decorate.visible, "Decorate hides again outside")

func test_hud_geometry_matches_the_design() -> void:
    var world := _world()
    if world == null:
        return
    await get_tree().process_frame
    await get_tree().process_frame
    var chrome := _chrome(_hud(world))
    var screen := Vector2(UiSettings.WINDOW_SIZE)
    var clock_card := chrome.get_node("ClockCard") as Control
    var stamina := chrome.get_node("Stamina") as Control
    var wallet := chrome.get_node("Wallet") as Control
    var slot_row := _hud(world).seed_slot_row()
    var shortcuts := chrome.get_node("Shortcuts") as Control
    _assert_rect_near(clock_card.get_global_rect(), Rect2(32, 28, 453, 104), "ClockCard")
    _assert_rect_near(stamina.get_global_rect(), Rect2(32, 148, 384, 52), "Stamina")
    var wallet_rect := wallet.get_global_rect()
    assert_almost_eq(wallet_rect.position.y, 28.0, 2.0, "Wallet top")
    assert_almost_eq(wallet_rect.end.x, screen.x - 32.0, 2.0, "Wallet right edge")
    assert_almost_eq(wallet_rect.size.y, 68.0, 2.0, "Wallet height")
    var slot_rect := slot_row.get_global_rect()
    assert_almost_eq(slot_rect.position.x, 32.0, 2.0, "SeedSlotRow left edge")
    assert_almost_eq(slot_rect.end.x, 664.0, 2.0, "SeedSlotRow right edge")
    assert_almost_eq(slot_rect.end.y, screen.y - 46.0, 2.0, "SeedSlotRow bottom edge")
    assert_almost_eq(slot_rect.size.y, 72.0, 2.0, "SeedSlotRow height")
    var shortcuts_rect := shortcuts.get_global_rect()
    assert_almost_eq(shortcuts_rect.end.x, screen.x - 38.0, 2.0, "Shortcuts right edge")
    assert_almost_eq(shortcuts_rect.end.y, screen.y - 33.0, 2.0, "Shortcuts bottom edge")
    var visible_tiles := shortcuts.get_children().filter(
        func(child: Node) -> bool: return (child as Control).visible
    )
    assert_gte(visible_tiles.size(), 2, "the HUD shows its tiles")
    for index in visible_tiles.size():
        var tile := visible_tiles[index] as Control
        assert_almost_eq(tile.size.x, 96.0, 2.0, "tile %d width" % index)
        assert_almost_eq(tile.size.y, 96.0, 2.0, "tile %d height" % index)
        if index > 0:
            var previous := visible_tiles[index - 1] as Control
            assert_almost_eq(
                tile.get_global_rect().position.x - previous.get_global_rect().end.x,
                16.0,
                2.0,
                "tile %d gap" % index,
            )

func _assert_rect_near(rect: Rect2, expected: Rect2, label: String) -> void:
    assert_almost_eq(rect.position.x, expected.position.x, 2.0, "%s x" % label)
    assert_almost_eq(rect.position.y, expected.position.y, 2.0, "%s y" % label)
    assert_almost_eq(rect.size.x, expected.size.x, 2.0, "%s width" % label)
    assert_almost_eq(rect.size.y, expected.size.y, 2.0, "%s height" % label)

func test_hud_shortcut_tiles_open_their_apps_and_keys_close_them() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var shortcuts := _chrome(hud).get_node("Shortcuts") as Control
    var runner_gui := _hide_runner_gui()
    await get_tree().process_frame
    for entry in [
        {"tile": "BagShortcut", "panel": "BagPanel", "action": &"toggle_bag"},
        {"tile": "AlmanacShortcut", "panel": "AlmanacPanel", "action": &"toggle_almanac"},
        {"tile": "CalendarShortcut", "panel": "CalendarPanel", "action": &"toggle_calendar"},
        {"tile": "KumoMartShortcut", "panel": "KumoMartPanel", "action": &"toggle_kumo_mart"},
        {"tile": "MessagesShortcut", "panel": "MessagesPanel", "action": &"toggle_messages"},
    ]:
        var tile := shortcuts.get_node(entry["tile"]) as Button
        assert_not_null(tile, entry["tile"])
        await _click_control(tile)
        assert_true(_panel(hud, entry["panel"]).visible, "%s opens %s" % [entry["tile"], entry["panel"]])
        assert_false(world._world_input_enabled, "%s closes the world gate" % entry["tile"])
        var visible_count := 0
        for panel in hud._primary_modals:
            if panel.visible:
                visible_count += 1
        assert_eq(visible_count, 1, "%s opens exactly its app" % entry["tile"])
        await _press_panel_action(entry["action"])
        assert_false(_panel(hud, entry["panel"]).visible, "%s closes on its key" % entry["panel"])
        assert_true(world._world_input_enabled)

    var phone_tile := shortcuts.get_node("PhoneShortcut") as Button
    assert_not_null(phone_tile)
    await _click_control(phone_tile)
    assert_true(_panel(hud, "PausePanel").visible, "PhoneShortcut opens Pause")
    assert_false(world._world_input_enabled)
    await _press_escape()
    assert_false(_panel(hud, "PausePanel").visible)
    assert_true(world._world_input_enabled)
    if runner_gui != null:
        runner_gui.visible = true

func test_phone_toggle_is_ignored_while_another_modal_blocks() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    hud.open_bag()
    assert_true(_panel(hud, "BagPanel").visible)
    hud._toggle_app(&"phone")
    assert_false(_panel(hud, "PausePanel").visible, "the phone guard leaves the modal stack alone")
    assert_true(_panel(hud, "BagPanel").visible)
    assert_false(world._world_input_enabled)

func test_rejected_open_pause_leaves_pause_view_state_unchanged() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var pause := _panel(hud, "PausePanel") as PausePanel
    pause.show_controls()
    var snapshot := world._session.snapshot()
    snapshot["pending_morning_summary"] = {"completed_day": 1, "next_day": 2}
    hud.render(snapshot)
    assert_true(_panel(hud, "MorningSummaryPanel").visible)

    hud.open_pause()

    assert_false(pause.visible, "the morning summary still rejects Pause")
    assert_true(pause.is_showing_controls(), "the rejected open does not reset Pause's view")

func test_decorate_shortcut_emits_request_and_opens_decorate_in_the_house() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var tile := _chrome(hud).get_node("Shortcuts/DecorateShortcut") as Button
    assert_not_null(tile)
    assert_false(tile.visible, "outside the house the tile is hidden")
    var requests := [0]
    hud.decorate_requested.connect(func() -> void: requests[0] += 1)
    await _go_inside(world)
    await get_tree().process_frame
    assert_true(tile.visible, "inside the house the tile shows")
    var runner_gui := _hide_runner_gui()
    await get_tree().process_frame
    await _click_control(tile)
    if runner_gui != null:
        runner_gui.visible = true
    assert_eq(requests[0], 1, "DecorateShortcut emits decorate_requested")
    assert_true(hud.is_decorating(), "the house fixture enters decorate mode")
    assert_false(world._world_input_enabled)

func test_decorate_toggle_is_ignored_while_another_modal_blocks() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    hud.open_bag()
    assert_true(_panel(hud, "BagPanel").visible)
    var requests := [0]
    hud.decorate_requested.connect(func() -> void: requests[0] += 1)

    hud._toggle_app(&"decorate")

    assert_eq(requests[0], 0, "a blocking modal keeps decorate a no-op")
    assert_false(hud.is_decorating())
    assert_true(_panel(hud, "BagPanel").visible)

func test_toggle_controls_in_the_live_world_opens_nothing() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    await _press_panel_action(&"toggle_controls")
    assert_false(hud.has_blocking_modal(), "toggle_controls opens nothing from the HUD")
    assert_true(world._world_input_enabled)
    for panel in hud._primary_modals:
        assert_false(panel.visible, "%s stays hidden" % panel.name)
    await _press_physical_key(KEY_SLASH)
    assert_false(hud.has_blocking_modal(), "a physical / opens nothing in the live world")
    assert_true(world._world_input_enabled)

func _fill_is(bar: HudChrome.Bar, color: Color) -> bool:
    var texture := (bar.fill.get_node("Gradient") as TextureRect).texture as GradientTexture2D
    return texture.gradient.get_color(0) == color

func _cell_center(cell: Vector2i) -> Vector2:
    return WorldMath.grid_to_world(Vector2(cell) + Vector2(0.5, 0.5))

func _release_movement_actions() -> void:
    for action in ["move_up", "move_right", "move_down", "move_left"]:
        Input.action_release(action)

func test_farm_soil_is_non_y_sorted_layer() -> void:
    var world := _world()
    if world == null:
        return
    var farm_soil := world.get_node_or_null("FarmMap/FarmSoil") as Node2D
    assert_not_null(farm_soil)
    if farm_soil == null:
        return
    assert_false(farm_soil.y_sort_enabled)
    assert_eq(farm_soil.z_index, 5)

func test_thirty_soil_sprites_use_farm_cell_centers() -> void:
    var world := _world()
    if world == null:
        return
    var farm_soil := world.get_node_or_null("FarmMap/FarmSoil") as Node2D
    assert_not_null(farm_soil)
    if farm_soil == null:
        return
    var cells := WorldContract.farm_cells()
    assert_eq(farm_soil.get_child_count(), cells.size())
    for index in cells.size():
        var soil := farm_soil.get_child(index) as Sprite2D
        assert_not_null(soil)
        if soil == null:
            continue
        assert_true(
            soil.position.distance_to(_cell_center(cells[index])) <= 0.0001,
            "soil %s center" % cells[index],
        )
        assert_eq(soil.texture.resource_path, "res://assets/sprites/world-v2/soil.png")
        assert_eq(soil.hframes, 2)

func test_entities_is_farm_view_and_only_y_sort_node() -> void:
    var world := _world()
    if world == null:
        return
    var entities := world.get_node_or_null("FarmMap/Entities") as Node2D
    assert_not_null(entities)
    if entities == null:
        return
    var farm_view := entities as FarmView
    assert_not_null(farm_view)
    if farm_view == null:
        return
    assert_true(entities.y_sort_enabled)

    var enabled_y_sort_nodes: Array[CanvasItem] = []
    if world.y_sort_enabled:
        enabled_y_sort_nodes.append(world)
    for node in world.find_children("*", "CanvasItem", true, false):
        var canvas_item := node as CanvasItem
        if canvas_item != null and canvas_item.y_sort_enabled:
            enabled_y_sort_nodes.append(canvas_item)
    assert_eq(enabled_y_sort_nodes.size(), 1)
    if enabled_y_sort_nodes.size() == 1:
        assert_eq(enabled_y_sort_nodes[0], entities)

## Contract-driven runtime order: the 48 blocking-prop sort nodes in
## WorldContract.blocking_props() order (multi-cell props use SortProxy parents),
## then all 85 fence roots, then the 30 FarmView crop roots. The Player is
## reparented to index 0 at map load.
func _farm_static_entity_names() -> Array:
    var names: Array = ["Player"]
    var multi_cell := WorldContract.multi_cell_occluders()
    for entry in WorldContract.blocking_props():
        var node_name: String = entry["node"]
        if multi_cell.has(node_name):
            names.append("%sSortProxy" % node_name)
        else:
            names.append(node_name)
    var materials := {}
    for run in WorldContract.fence_runs():
        for index in int(run["length"]):
            materials[run["start"] + run["step"] * index] = run["material"]
    for cell in WorldContract.fence_cells():
        var prefix := "BambooFence" if materials[cell] == "bamboo" else "WoodFence"
        names.append("%s_%d_%d" % [prefix, cell.x, cell.y])
    # HPA-863 Task 4 passable decor, authored after the fences in scene order.
    for decor_name in [
        "Flowers1", "Flowers2", "Torii",
        "LotRope1", "LotRope2", "LotRope3", "LotRope4", "LotRope5",
    ]:
        names.append(decor_name)
    # HPA-863 review fix bamboo clumps, authored after the decor (9 per grove).
    for group_letter in ["A", "B"]:
        for number in range(1, 10):
            names.append("BambooGrove%s%d" % [group_letter, number])
    return names

func test_crop_roots_are_direct_entities_children_at_cell_centers() -> void:
    var world := _world()
    if world == null:
        return
    var entities := world.get_node_or_null("FarmMap/Entities") as Node2D
    assert_not_null(entities)
    if entities == null:
        return
    var cells := WorldContract.farm_cells()
    var static_names := _farm_static_entity_names()
    var static_count := static_names.size()
    assert_eq(entities.get_child_count(), static_count + cells.size())
    if entities.get_child_count() < static_count + cells.size():
        return
    for index in static_count:
        assert_eq(String(entities.get_child(index).name), static_names[index])
    for index in cells.size():
        var cell: Vector2i = cells[index]
        var crop_root := entities.get_child(static_count + index) as Node2D
        assert_not_null(crop_root)
        if crop_root == null:
            continue
        assert_eq(String(crop_root.name), "FarmCrop_%d_%d" % [cell.x, cell.y])
        assert_eq(crop_root.get_parent(), entities)
        assert_true(
            crop_root.position.distance_to(_cell_center(cell)) <= 0.0001,
            "crop %s center" % cell,
        )
        assert_eq(crop_root.get_child_count(), 2)
        var crop_shadow := crop_root.get_child(0) as Sprite2D
        assert_not_null(crop_shadow)
        if crop_shadow == null:
            continue
        assert_eq(String(crop_shadow.name), "Shadow")
        assert_eq(crop_shadow.texture.resource_path, "res://assets/sprites/proof-shadow.png")
        assert_false(crop_shadow.visible)
        var crop_sprite := crop_root.get_child(1) as Sprite2D
        assert_not_null(crop_sprite)
        if crop_sprite == null:
            continue
        assert_eq(crop_sprite.texture.resource_path, "res://assets/sprites/world-v2/crops.png")
        assert_eq(crop_sprite.hframes, 4)
        assert_eq(crop_sprite.vframes, 12)
        assert_eq(crop_sprite.offset, Vector2(0, -48), "64x96 frame, half a frame up")
        assert_eq(crop_sprite.scale, Vector2.ONE * WorldContract.PROP_ART_SCALE)
        assert_eq(crop_sprite.texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR)
        assert_false(crop_sprite.visible)

func test_farm_view_refresh_uses_snapshot_presentation_state() -> void:
    var world := _world()
    if world == null:
        return
    var entities := world.get_node_or_null("FarmMap/Entities") as Node2D
    assert_not_null(entities)
    if entities == null:
        return
    var farm_view := entities as FarmView
    assert_not_null(farm_view)
    if farm_view == null:
        return
    var session := GameSession.new()
    var cell := WorldContract.farm_cells()[0]
    var farm_soil := world.get_node_or_null("FarmMap/FarmSoil") as Node2D
    assert_not_null(farm_soil)
    if farm_soil == null:
        return
    var soil := farm_soil.get_child(0) as Sprite2D
    var crop := entities.get_node_or_null("FarmCrop_%d_%d/Sprite2D" % [cell.x, cell.y]) as Sprite2D
    assert_not_null(soil)
    assert_not_null(crop)
    if soil == null or crop == null:
        return

    farm_view.refresh(session.snapshot())
    assert_false(soil.visible)
    assert_false(crop.visible)

    assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    farm_view.refresh(session.snapshot())
    assert_true(soil.visible)
    assert_eq(soil.frame, 1)
    assert_true(crop.visible)
    assert_eq(crop.frame, 0)

func test_dry_crop_tint_tracks_weather_and_crop_state() -> void:
    var world := _world()
    if world == null:
        return
    var session := world._session
    var farm_view := world.farm_view
    var cell := WorldContract.farm_cells()[0]
    var crop := farm_view.get_node("FarmCrop_%d_%d/Sprite2D" % [cell.x, cell.y]) as Sprite2D
    var sparkle := _readiness_sparkle(world, cell)

    var state := session.state()
    var weather_history: Array = state["weather_history"]
    weather_history[weather_history.size() - 1] = &"sunny"
    state["weather_history"] = weather_history
    state["weather"] = &"sunny"
    var farm: Array = state["farm"]
    farm[0]["tilled"] = true
    farm[0]["crop"] = {
        "kind": &"turnip",
        "growth": 0,
        "dry_nights": 1,
        "watered_today": false,
    }
    state["farm"] = farm
    assert_true(session.restore_state(state))
    farm_view.refresh(session.snapshot())
    assert_eq(FarmView.DRY_CROP_TINT, Color("c87c56"))
    assert_eq(crop.self_modulate, FarmView.DRY_CROP_TINT)
    assert_eq(crop.modulate, Color.WHITE)

    _restore_weather(world, &"rainy")
    farm_view.refresh(session.snapshot())
    assert_eq(crop.self_modulate, Color.WHITE)
    assert_eq(session.snapshot()["farm"][0]["crop"]["dry_nights"], 1)

    _restore_weather(world, &"sunny")
    farm_view.refresh(session.snapshot())
    assert_eq(crop.self_modulate, FarmView.DRY_CROP_TINT)
    assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    farm_view.refresh(session.snapshot())
    assert_eq(crop.self_modulate, Color.WHITE)
    assert_eq(session.snapshot()["farm"][0]["crop"]["dry_nights"], 0)

    # A dry counter on a mature crop cannot be produced by play; the validator
    # rejects the restored state outright rather than the view masking it.
    state = session.state()
    farm = state["farm"]
    var crop_data: Dictionary = farm[0]["crop"]
    crop_data["growth"] = GameRules.growth_nights(GameRules.CropKind.TURNIP)
    crop_data["dry_nights"] = 1
    crop_data["watered_today"] = false
    farm[0]["crop"] = crop_data
    state["farm"] = farm
    assert_ne(SessionStateValidator.state_error(state), "")
    assert_false(session.restore_state(state))

    crop_data["dry_nights"] = 0
    farm[0]["crop"] = crop_data
    state["farm"] = farm
    assert_true(session.restore_state(state))
    farm_view.set_target_cell(cell)
    farm_view.refresh(session.snapshot())
    assert_eq(crop.self_modulate, Color.WHITE)
    assert_eq(crop.modulate, Color.WHITE)
    assert_true(sparkle.visible)
    assert_eq(sparkle.modulate, Color.WHITE)

    assert_eq(session.harvest(cell), GameRules.CommandCode.CROP_HARVESTED)
    farm_view.refresh(session.snapshot())
    assert_false(crop.visible)
    assert_eq(crop.self_modulate, Color.WHITE)
    assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
    farm_view.refresh(session.snapshot())
    assert_eq(crop.self_modulate, Color.WHITE)

    # HPA-1271: the market day is followed by a night like any other, so a
    # dry streak still warns there.
    state = session.state()
    farm = state["farm"]
    crop_data = farm[0]["crop"]
    crop_data["dry_nights"] = 1
    farm[0]["crop"] = crop_data
    state["farm"] = farm
    state["day"] = MARKET_DAY
    weather_history = []
    for _i in MARKET_DAY:
        weather_history.append(&"sunny")
    state["weather_history"] = weather_history
    assert_true(session.restore_state(state))
    farm_view.refresh(session.snapshot())
    assert_eq(crop.self_modulate, FarmView.DRY_CROP_TINT)

func test_set_input_enabled_false_zeros_and_stops_player_movement() -> void:
    _release_movement_actions()
    var world := _world()
    if world == null:
        return
    var player := world.player
    assert_not_null(player)
    if player == null:
        return
    assert_true(player.has_method("set_input_enabled"))
    if not player.has_method("set_input_enabled"):
        return
    player.velocity = Vector2(96, 0)
    player.facing = WorldMath.Facing.RIGHT
    player._update_visuals(0.125, true)
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.RIGHT) * 4 + 1,
        "a moving player stands on a walk column",
    )
    player.set_input_enabled(false)
    assert_eq(player.velocity, Vector2.ZERO)
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.RIGHT) * 4,
        "blocking input immediately restores the idle column",
    )

    var before := player.global_position
    Input.action_press("move_right")
    await get_tree().physics_frame
    Input.action_release("move_right")
    await get_tree().physics_frame
    assert_eq(player.velocity, Vector2.ZERO)
    assert_true(player.global_position.distance_to(before) <= 0.0001)

    player.set_input_enabled(true)
    player._update_visuals(0.125, true)
    assert_eq(
        player.player_sprite.frame,
        int(player.facing) * 4 + 1,
        "the next movement restarts the walk at column 1",
    )
    player._update_visuals(0.0, false)
    assert_eq(
        player.player_sprite.frame,
        int(player.facing) * 4,
        "idle restored before driving real input",
    )

    Input.action_press("move_right")
    await get_tree().physics_frame
    await get_tree().physics_frame
    Input.action_release("move_right")
    var facing_row := int(player.facing) * 4
    assert_gt(player.velocity.length(), 0.0, "re-enabled input moves the player")
    assert_gt(player.player_sprite.frame, facing_row, "real input drives a non-idle frame")
    assert_lt(player.player_sprite.frame, facing_row + 4)
    _release_movement_actions()

func test_update_visuals_walks_1_2_3_2_on_every_facing_row() -> void:
    var world := _world()
    if world == null:
        return
    var player := world.player
    assert_not_null(player)
    if player == null:
        return
    for facing in [
        WorldMath.Facing.UP,
        WorldMath.Facing.RIGHT,
        WorldMath.Facing.DOWN,
        WorldMath.Facing.LEFT,
    ]:
        player.facing = facing
        player._update_visuals(0.0, false)
        assert_eq(
            player.player_sprite.frame,
            int(facing) * 4,
            "idle stands at column 0 on the facing row",
        )
        for column in [1, 2, 3, 2, 1]:
            player._update_visuals(0.125, true)
            assert_eq(
                player.player_sprite.frame,
                int(facing) * 4 + column,
                "facing %s walks column %s" % [facing, column],
            )

func test_update_visuals_direction_change_preserves_walk_phase() -> void:
    var world := _world()
    if world == null:
        return
    var player := world.player
    assert_not_null(player)
    if player == null:
        return
    player.facing = WorldMath.Facing.DOWN
    player._update_visuals(0.125, true)
    player._update_visuals(0.125, true)

    player.facing = WorldMath.Facing.LEFT
    player._update_visuals(0.125, true)
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.LEFT) * 4 + 3,
        "turning mid-stride keeps the walk phase on the new row",
    )
    player._update_visuals(0.125, true)
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.LEFT) * 4 + 2,
    )

func test_update_visuals_stop_paints_idle_and_restart_begins_at_column_1() -> void:
    var world := _world()
    if world == null:
        return
    var player := world.player
    assert_not_null(player)
    if player == null:
        return
    player.facing = WorldMath.Facing.LEFT
    player._update_visuals(0.125, true)
    player._update_visuals(0.125, true)

    player._update_visuals(0.0, false)
    assert_eq(player.facing, WorldMath.Facing.LEFT, "stopping retains the facing")
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.LEFT) * 4,
        "stopping immediately paints the idle column",
    )
    player._update_visuals(0.125, true)
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.LEFT) * 4 + 1,
        "the next moving call restarts at column 1",
    )

func test_real_input_direction_change_across_a_still_tick_keeps_walk_phase() -> void:
    _release_movement_actions()
    var world := _world()
    if world == null:
        return
    var player := world.player
    assert_not_null(player)
    if player == null:
        return

    player.global_position = WorldMath.grid_to_world(Vector2(12.5, 12.5))
    player.velocity = Vector2.ZERO
    await get_tree().physics_frame

    Input.action_press("move_right")
    for _i in 9:
        await get_tree().physics_frame
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.RIGHT) * 4 + 2,
        "nine real input ticks stand mid-stride on the RIGHT row",
    )

    # Releasing one key then pressing another spends a tick or two at zero
    # velocity; the rest grace must carry the phase across that gap instead of
    # flashing idle and restarting the cycle.
    Input.action_release("move_right")
    for _i in 2:
        await get_tree().physics_frame
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.RIGHT) * 4 + 2,
        "a still tick inside the rest grace holds the stride frame",
    )

    Input.action_press("move_down")
    await get_tree().physics_frame
    assert_eq(player.facing, WorldMath.Facing.DOWN, "the new input turns the player")
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.DOWN) * 4 + 2,
        "the direction change continues the walk phase on the DOWN row",
    )

    Input.action_release("move_down")
    for _i in 10:
        await get_tree().physics_frame
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.DOWN) * 4,
        "a rest past the grace lands on the idle column",
    )

    Input.action_press("move_down")
    await get_tree().physics_frame
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.DOWN) * 4 + 1,
        "walking after a genuine stop restarts at column 1",
    )
    _release_movement_actions()

func test_repeated_enable_and_session_refresh_do_not_restart_walk() -> void:
    _release_movement_actions()
    var world := _world()
    if world == null:
        return
    var player := world.player
    assert_not_null(player)
    if player == null:
        return
    player.facing = WorldMath.Facing.DOWN
    player._update_visuals(0.125, true)
    player._update_visuals(0.125, true)
    var mid_stride := player.player_sprite.frame
    assert_eq(
        mid_stride,
        int(WorldMath.Facing.DOWN) * 4 + 2,
        "walk cycle stands mid-stride",
    )

    player.set_input_enabled(true)
    world._refresh_from_session()
    player.set_input_enabled(true)
    world._refresh_from_session()

    assert_eq(
        player.player_sprite.frame,
        mid_stride,
        "level-triggered refreshes leave the pose untouched",
    )
    player._update_visuals(0.125, true)
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.DOWN) * 4 + 3,
        "the next step continues the cycle instead of restarting",
    )

func _wall_fixture(center: Vector2, size: Vector2) -> StaticBody2D:
    var wall := StaticBody2D.new()
    var shape := CollisionShape2D.new()
    var rectangle := RectangleShape2D.new()
    rectangle.size = size
    shape.shape = rectangle
    wall.add_child(shape)
    wall.position = center
    add_child_autoqfree(wall)
    return wall

func test_wall_blocked_input_paints_idle_and_sliding_stays_animated() -> void:
    _release_movement_actions()
    var world := _world()
    if world == null:
        return
    var player := world.player
    assert_not_null(player)
    if player == null:
        return

    player.velocity = Vector2.ZERO
    player.global_position = WorldMath.grid_to_world(Vector2(8, 12))
    _wall_fixture(player.global_position + Vector2(34, 0), Vector2(16, 480))
    await get_tree().physics_frame

    Input.action_press("move_right")
    var previous := player.global_position
    var blocked := false
    for _i in 60:
        await get_tree().physics_frame
        if player.global_position.distance_to(previous) <= 0.0001:
            blocked = true
            break
        previous = player.global_position
    assert_true(blocked, "a real wall stops the pushed player")
    var contact := player.global_position
    # The blocked pose goes idle only after the rest grace (one 8 fps pose)
    # expires, so wait it out instead of asserting on the first still ticks.
    for _i in 10:
        await get_tree().physics_frame
        assert_true(
            player.global_position.distance_to(contact) <= 0.0001,
            "input held against the wall produces no displacement",
        )
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.RIGHT) * 4,
        "input held against the wall paints the idle column",
    )

    Input.action_press("move_up")
    var slide_start := player.global_position
    for _i in 15:
        await get_tree().physics_frame
    assert_lt(
        player.global_position.y,
        slide_start.y - 4.0,
        "diagonal input slides the player up along the wall",
    )
    assert_true(
        player.global_position.x <= contact.x + 1.0,
        "the wall keeps the sliding player pinned on x",
    )
    var slide_row := int(WorldMath.Facing.RIGHT) * 4
    assert_gt(
        player.player_sprite.frame,
        slide_row,
        "sliding along the wall keeps the walk cycle on a stride column",
    )
    assert_lt(player.player_sprite.frame, slide_row + 4)
    Input.action_release("move_up")
    Input.action_release("move_right")
    # A rest longer than WALK_GRACE_SECONDS is a genuine stop and resets the
    # phase; a shorter gap only exists inside a direction change.
    for _i in 10:
        await get_tree().physics_frame
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.RIGHT) * 4,
        "stopping past the rest grace paints the idle column",
    )

    Input.action_press("move_left")
    for _i in 3:
        await get_tree().physics_frame
    Input.action_release("move_left")
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.LEFT) * 4 + 1,
        "leaving the wall restarts the walk at column 1",
    )
    assert_lt(
        player.global_position.x,
        contact.x,
        "walking left leaves the wall",
    )
    _release_movement_actions()

func test_current_target_cell_matches_world_math() -> void:
    var world := _world()
    if world == null:
        return
    var player := world.player
    assert_not_null(player)
    if player == null:
        return
    assert_true(player.has_method("current_target_cell"))
    if not player.has_method("current_target_cell"):
        return
    var expected: Variant = WorldMath.target_cell(
        WorldMath.world_to_grid(player.global_position),
        player.facing,
        WorldContract.MAP_SIZE,
    )
    var actual: Variant = player.current_target_cell()
    assert_eq(actual, expected)

func _hud(world: WorldShell) -> GameHud:
    var hud := world.get_node_or_null("GameHud") as GameHud
    assert_not_null(hud)
    return hud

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

func _finish_travel(hud: GameHud) -> void:
    var overlay := _travel_overlay(hud) as TravelOverlay
    var steps := 0
    while (
        overlay.visible
        and overlay._tween != null
        and overlay._tween.is_valid()
        and steps < 16
    ):
        overlay._tween.custom_step(0.5)
        steps += 1

## HPA-1273: E at a truck opens the destination card; picking a row and
## pressing Enter drives there.
func _drive_from_card(world: WorldShell, destination: GameRules.MapId) -> void:
    _start_drive(world, destination)
    _finish_travel(world.hud)

## E at the faced truck, then the card's row for `destination` and Enter: the
## travel overlay starts its beat.
func _start_drive(world: WorldShell, destination: GameRules.MapId) -> void:
    world.interact()
    var card := _panel(world.hud, "TruckPanel") as TruckPanel
    assert_true(card.visible, "E at the truck opens the destination card")
    card.select(card.destinations().find(destination))
    card._drive_selected()

func _drive_to_town(world: WorldShell) -> void:
    await _place_target(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    _drive_from_card(world, GameRules.MapId.TOWN)
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.TOWN)
    assert_not_null(world.get_node_or_null("TownMap"))

func _drive_home(world: WorldShell) -> void:
    await _place_target(world, TownContract.TRUCK_CELL, WorldMath.Facing.LEFT)
    _drive_from_card(world, GameRules.MapId.FARM)
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.FARM)
    assert_not_null(world.get_node_or_null("FarmMap"))

## HPA-1275: the farmhouse is its own map and sleeping happens at its bed.
## `_go_inside()` is the real E at the farm door (the map swaps and no time
## passes); `_stand_at_bed()` puts the farmer at the futon's foot facing it.
const HOUSE_BED_STAND := Vector2(3.5, 1.3)

func _go_inside(world: WorldShell) -> void:
    await _place_target(world, WorldContract.HOUSE_DOOR_CELL, WorldMath.Facing.UP)
    world.interact()
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.HOUSE)
    assert_not_null(world.get_node_or_null("HouseMap"))
    assert_null(world.get_node_or_null("FarmMap"))

func _stand_at_bed(world: WorldShell) -> void:
    world.player.global_position = WorldMath.grid_to_world(HOUSE_BED_STAND)
    world.player.facing = WorldMath.Facing.UP
    world.player.velocity = Vector2.ZERO
    world.player.refresh_target()
    await get_tree().physics_frame

## From wherever the farmer stands on the farm (or already indoors) to the
## futon, ready for E.
func _go_to_bed(world: WorldShell) -> void:
    if world._session.snapshot()["location"] == GameRules.MapId.FARM:
        await _go_inside(world)
    await _stand_at_bed(world)

func _panel(hud: GameHud, name: String) -> Control:
    return hud.get_node("HudRoot/%s" % name) as Control

func _travel_overlay(hud: GameHud) -> Control:
    return _panel(hud, "TravelOverlay")

func _overlay_cover(overlay: Control) -> float:
    var scrim := overlay.get_node("Scrim") as ColorRect
    return overlay.modulate.a * scrim.color.a

func _chrome(hud: GameHud) -> Control:
    return hud.get_node("HudRoot/Chrome") as Control

func _card_title(card: Control) -> Label:
    return card.find_child("Title", true, false) as Label

func test_interaction_targets_open_only_their_modal() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return

    await _drive_to_town(world)
    await _place_target(world, TownContract.SHOP_CELL, WorldMath.Facing.UP)
    world.interact()
    assert_true(_panel(hud, "ShopPanel").visible)
    for panel_name in ["ShippingPanel", "SleepPanel", "MorningSummaryPanel"]:
        assert_false(_panel(hud, panel_name).visible)
    hud.close_shop()
    assert_false(hud.has_blocking_modal())
    await _drive_home(world)

    await _place_target(world, WorldContract.SHIPPING_CELL, WorldMath.Facing.DOWN)
    world.interact()
    assert_true(_panel(hud, "ShippingPanel").visible)
    for panel_name in ["ShopPanel", "SleepPanel", "MorningSummaryPanel"]:
        assert_false(_panel(hud, panel_name).visible)
    hud.close_shipping()
    assert_false(hud.has_blocking_modal())

    # The farm door opens no modal: it walks inside, where the bed asks.
    await _place_target(world, WorldContract.HOUSE_DOOR_CELL, WorldMath.Facing.UP)
    world.interact()
    assert_false(hud.has_blocking_modal(), "the door is not a modal")
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.HOUSE)
    await _stand_at_bed(world)
    world.interact()
    assert_true(_panel(hud, "SleepPanel").visible)
    for panel_name in ["ShopPanel", "ShippingPanel", "MorningSummaryPanel"]:
        assert_false(_panel(hud, panel_name).visible)
    hud.close_sleep_confirmation()
    assert_false(hud.has_blocking_modal())

func test_shop_keyboard_rows_update_quantity_max_and_enter_request() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var requests: Array[Dictionary] = []
    hud.buy_requested.connect(func(kind: int, quantity: int) -> void:
        requests.append({"kind": kind, "quantity": quantity})
    )

    var snapshot := world._session.snapshot()
    snapshot["money"] = 15000
    snapshot["seeds"] = {&"turnip": 3, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    hud.render(snapshot)
    hud.open_shop()
    var panel := _panel(hud, "ShopPanel")
    assert_true(panel.has_method("display_price_for_row"))
    assert_eq(
        String(panel.call("display_price_for_row", 0)),
        "2000",
    )
    assert_eq(
        String(panel.call("display_price_for_row", 1)),
        "3000",
    )
    assert_eq(
        String(panel.call("display_price_for_row", 2)),
        "20000",
        "spring stocks two town seeds, then the can",
    )
    assert_true(panel.has_method("selected_kind"))
    assert_true(panel.has_method("selected_quantity"))
    assert_eq(int(panel.call("selected_kind")), GameRules.CropKind.TURNIP)
    assert_eq(int(panel.call("selected_quantity")), 1)

    await _press_panel_action("move_right")
    assert_eq(int(panel.call("selected_quantity")), 2)
    await _press_panel_action("panel_max")
    assert_eq(int(panel.call("selected_quantity")), 7)
    await _press_panel_action("ui_accept")
    assert_eq(requests, [{"kind": GameRules.CropKind.TURNIP, "quantity": 7}])

func test_shop_three_row_navigation_wraps_and_selected_kind_stays_on_crops() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    hud.render(world._session.snapshot())
    hud.open_shop()
    var panel := _panel(hud, "ShopPanel")
    assert_true(panel.has_method("selected_row"))
    assert_eq(int(panel.call("selected_row")), 0)
    assert_eq(int(panel.call("selected_kind")), GameRules.CropKind.TURNIP)

    for _i in range(2):
        await _press_panel_action("move_down")
    assert_eq(int(panel.call("selected_row")), 2)
    assert_eq(
        int(panel.call("selected_kind")),
        GameRules.CropKind.POTATO,
        "the can row's selection must not leak into the crop kind",
    )

    await _press_panel_action("move_down")
    assert_eq(int(panel.call("selected_row")), 0, "S wraps the can row to Turnip")
    assert_eq(int(panel.call("selected_kind")), GameRules.CropKind.TURNIP)

    await _press_panel_action("move_up")
    assert_eq(int(panel.call("selected_row")), 2, "W wraps Turnip to the can row")
    assert_eq(int(panel.call("selected_kind")), GameRules.CropKind.TURNIP)

    await _press_panel_action("move_up")
    assert_eq(int(panel.call("selected_row")), 1)
    assert_eq(int(panel.call("selected_kind")), GameRules.CropKind.POTATO)
    hud.close_shop()

func test_shop_upgrade_row_ignores_quantity_keys_and_unaffordable_enter_requests_once() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var requests: Array[bool] = []
    hud.tool_requested.connect(func(_item: StringName) -> void: requests.append(true))
    var snapshot := world._session.snapshot()
    snapshot["money"] = 15000
    hud.render(snapshot)
    hud.open_shop()
    var panel := _panel(hud, "ShopPanel")
    for _i in range(2):
        await _press_panel_action("move_down")
    assert_eq(int(panel.call("selected_row")), 2)
    assert_true(panel.has_method("selected_action_text"))
    assert_eq(
        String(panel.call("selected_action_text")),
        "Buy 1 · %s" % MoneyText.yen(CatalogRules.price(&"efficient_can")),
    )
    var quantity_before := int(panel.call("selected_quantity"))

    await _press_panel_action("move_left")
    await _press_panel_action("move_right")
    await _press_panel_action("panel_max")
    assert_eq(int(panel.call("selected_quantity")), quantity_before, "A/D/M no-op on the can row")
    assert_eq(
        String(panel.call("selected_action_text")),
        "Buy 1 · %s" % MoneyText.yen(CatalogRules.price(&"efficient_can")),
    )

    await _press_panel_action("ui_accept")
    assert_eq(requests.size(), 1, "unaffordable Enter still emits one upgrade request")
    hud.close_shop()

func test_shop_upgrade_purchase_refreshes_open_shop_to_5500_yen_owned_and_owned_enter_emits_nothing() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var state := world._session.state()
    state["money"] = 25500
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    await _drive_to_town(world)
    await _place_target(world, TownContract.SHOP_CELL, WorldMath.Facing.UP)
    world.interact()
    var shop := _panel(hud, "ShopPanel") as ShopPanel
    assert_true(shop.visible)
    for _i in range(2):
        await _press_panel_action("move_down")
    assert_eq(int(shop.call("selected_row")), 2)

    await _press_panel_action("ui_accept")
    assert_eq(
        int(world._session.snapshot()["money"]),
        25500 - CatalogRules.price(&"efficient_can"),
    )
    assert_eq(String(shop.call("money_text")), "¥5,500")
    assert_eq(String(shop.call("selected_action_text")), "OWNED")

    var requests: Array[bool] = []
    hud.tool_requested.connect(func(_item: StringName) -> void: requests.append(true))
    await _press_panel_action("ui_accept")
    assert_eq(requests.size(), 0, "owned row Enter emits nothing")
    assert_eq(int(world._session.snapshot()["money"]), 5500)
    hud.close_shop()

func test_shop_stepper_mouse_press_cancel_and_bound_disabled_states() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return

    var snapshot := world._session.snapshot()
    snapshot["money"] = 4000
    hud.render(snapshot)
    hud.open_shop()
    var panel := _panel(hud, "ShopPanel")
    assert_true(panel.has_method("stepper_button"))
    var minus := panel.call("stepper_button", 0, &"minus") as Button
    var plus := panel.call("stepper_button", 0, &"plus") as Button
    var max_button := panel.call("stepper_button", 0, &"max") as Button
    assert_not_null(minus)
    assert_not_null(plus)
    assert_not_null(max_button)
    assert_false(minus.disabled)
    assert_false(plus.disabled)
    assert_false(max_button.disabled)

    await _press_and_release_outside(plus)
    assert_eq(int(panel.call("selected_quantity")), 1)

    await _click_control(plus)
    assert_eq(int(panel.call("selected_quantity")), 2)
    assert_true(plus.disabled)
    assert_true(max_button.disabled)
    assert_false(minus.disabled)

    await _click_control(minus)
    assert_eq(int(panel.call("selected_quantity")), 1)
    await _click_control(minus)
    assert_eq(int(panel.call("selected_quantity")), 0)
    assert_true(minus.disabled)
    assert_false(plus.disabled)
    assert_false(max_button.disabled)
    assert_eq(String(panel.call("selected_action_text")), "Buy 0 · ¥0")

    await _click_control(max_button)
    assert_eq(int(panel.call("selected_quantity")), 2)
    assert_eq(String(panel.call("selected_action_text")), "Buy 2 · ¥4,000")
    hud.close_shop()

func test_shop_stepper_disabled_and_enter_never_requests_a_zero_buy() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var requests: Array[Dictionary] = []
    hud.buy_requested.connect(func(kind: int, quantity: int) -> void:
        requests.append({"kind": kind, "quantity": quantity})
    )

    var snapshot := world._session.snapshot()
    snapshot["money"] = 1500
    hud.render(snapshot)
    hud.open_shop()
    var panel := _panel(hud, "ShopPanel")
    assert_true(panel.has_method("stepper_button"))
    var minus := panel.call("stepper_button", 0, &"minus") as Button
    var plus := panel.call("stepper_button", 0, &"plus") as Button
    var max_button := panel.call("stepper_button", 0, &"max") as Button
    assert_true(minus.disabled)
    assert_true(plus.disabled)
    assert_true(max_button.disabled)
    assert_eq(String(panel.call("selected_action_text")), "Buy 0 · ¥0")

    await get_tree().process_frame
    await _click_control(plus)
    assert_eq(int(panel.call("selected_quantity")), 0)
    await _press_panel_action("ui_accept")
    assert_eq(requests, [], "a zero-quantity buy is never requested")
    hud.close_shop()

func test_shipping_keyboard_rows_update_quantity_max_and_enter_request() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var requests: Array[Dictionary] = []
    hud.ship_requested.connect(func(item_id: StringName, quantity: int) -> void:
        requests.append({"item": item_id, "quantity": quantity})
    )

    var snapshot := world._session.snapshot()
    snapshot["day"] = MARKET_DAY
    snapshot["harvested"] = {&"turnip": 7, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    snapshot["bag"] = {&"turnip": 7}
    snapshot["pending_shipment"] = {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}
    hud.render(snapshot)
    hud.open_shipping()
    var panel := _panel(hud, "ShippingPanel")
    assert_true(panel.has_method("selected_item"))
    assert_true(panel.has_method("selected_quantity"))
    assert_true(panel.has_method("selected_action_text"))
    assert_eq(StringName(panel.call("selected_item")), &"turnip")
    assert_eq(int(panel.call("selected_quantity")), 1)
    assert_eq(String(panel.call("selected_action_text")), "Ship 1 · ¥3,500")

    await _press_panel_action("move_right")
    assert_eq(int(panel.call("selected_quantity")), 2)
    assert_eq(String(panel.call("selected_action_text")), "Ship 2 · ¥7,000")
    await _press_panel_action("panel_max")
    assert_eq(int(panel.call("selected_quantity")), 7)
    assert_eq(String(panel.call("selected_action_text")), "Ship 7 · ¥24,500")
    await _press_panel_action("ui_accept")
    assert_eq(requests, [{"item": &"turnip", "quantity": 7}])

func test_shipping_stepper_mouse_cancel_click_and_empty_stock_disabled() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return

    var snapshot := world._session.snapshot()
    snapshot["harvested"] = {&"turnip": 7, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    snapshot["bag"] = {&"turnip": 7}
    hud.render(snapshot)
    hud.open_shipping()
    var panel := _panel(hud, "ShippingPanel")
    assert_true(panel.has_method("stepper_button"))
    var minus := panel.call("stepper_button", 0, &"minus") as Button
    var plus := panel.call("stepper_button", 0, &"plus") as Button
    var max_button := panel.call("stepper_button", 0, &"max") as Button
    assert_not_null(minus)
    assert_not_null(plus)
    assert_not_null(max_button)
    assert_eq(String(panel.call("selected_action_text")), "Ship 1 · ¥3,500")

    await _press_and_release_outside(max_button)
    assert_eq(int(panel.call("selected_quantity")), 1)

    await _click_control(plus)
    assert_eq(int(panel.call("selected_quantity")), 2)
    assert_eq(String(panel.call("selected_action_text")), "Ship 2 · ¥7,000")
    assert_false(plus.disabled)
    assert_false(max_button.disabled)

    await _click_control(max_button)
    assert_eq(int(panel.call("selected_quantity")), 7)
    assert_eq(String(panel.call("selected_action_text")), "Ship 7 · ¥24,500")
    assert_true(plus.disabled)
    assert_true(max_button.disabled)
    assert_false(minus.disabled)

    # HPA-1272: only crops in the bag get a row, so W/S stay on the Turnip.
    await _press_panel_action("move_down")
    assert_eq(StringName(panel.call("selected_item")), &"turnip")
    await _press_panel_action("move_up")
    assert_eq(StringName(panel.call("selected_item")), &"turnip")
    await _click_control(max_button)
    assert_eq(int(panel.call("selected_quantity")), 7)
    assert_eq(String(panel.call("selected_action_text")), "Ship 7 · ¥24,500")
    assert_false(minus.disabled)

    snapshot["harvested"] = {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    snapshot["bag"] = {}
    hud.render(snapshot)
    assert_eq(int(panel.call("selected_quantity")), 0)
    assert_eq(String(panel.call("selected_action_text")), "Ship 0 · ¥0")
    assert_true(minus.disabled)
    assert_true(plus.disabled)
    assert_true(max_button.disabled)
    hud.close_shipping()

func test_inventory_modal_keys_are_exclusive_same_key_closes_and_gate_input() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    assert_eq(hud._primary_modals.size(), 19)
    for entry in [
        {"action": &"toggle_bag", "panel": "BagPanel"},
        {"action": &"toggle_almanac", "panel": "AlmanacPanel"},
        {"action": &"toggle_calendar", "panel": "CalendarPanel"},
        {"action": &"toggle_kumo_mart", "panel": "KumoMartPanel"},
        {"action": &"toggle_messages", "panel": "MessagesPanel"},
    ]:
        await _press_panel_action(entry["action"])
        assert_true(_panel(hud, entry["panel"]).visible)
        var visible_count := 0
        for panel in hud._primary_modals:
            if panel.visible:
                visible_count += 1
        assert_eq(visible_count, 1)
        assert_false(world._world_input_enabled)

        await _press_panel_action(entry["action"])
        assert_false(_panel(hud, entry["panel"]).visible)
        assert_true(world._world_input_enabled)

func test_market_day_confirmation_cancel_restores_identical_state() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var state := world._session.state()
    state["day"] = MARKET_DAY
    var weather_history: Array = []
    for _day in MARKET_DAY:
        weather_history.append(&"sunny")
    state["weather_history"] = weather_history
    var shipped := ItemRules.empty_sellable_counts()
    shipped[&"pumpkin"] = 150
    state["shipped"] = shipped
    state["month_shipped"] = shipped.duplicate()
    state["money"] = 1250000
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()

    await _drive_to_town(world)
    await _place_target(world, TownContract.MARKET_CELL, WorldMath.Facing.UP)
    var before := world._session.snapshot()
    world.interact()

    var market_panel := _panel(hud, "MarketConfirmPanel")
    assert_true(market_panel.visible, "market day E opens the confirmation")
    assert_false(world._world_input_enabled)
    assert_eq(world._session.snapshot(), before)

    await _press_escape()
    assert_false(market_panel.visible, "Esc closes the confirmation")
    assert_true(world._world_input_enabled, "world control returns")
    assert_eq(world._session.snapshot(), before)

    world.interact()
    assert_true(market_panel.visible, "market E reopens the confirmation")
    hud.market_confirmed.emit()
    assert_eq(int(world._session.snapshot()["day"]), MARKET_DAY + 1)
    assert_false(market_panel.visible, "the swap home closes the card")
    assert_not_null(world.get_node_or_null("FarmMap"), "the farmer wakes at home")
    var report := _panel(hud, "MonthReportPanel") as MonthReportPanel
    assert_true(report.visible, "the month report opens")
    assert_false(world._world_input_enabled)

    # HPA-955: a shipped value and final money over ¥1,000,000 stay inside
    # their stat cards and on the 1080p screen in every language.
    var expected_values := ["150", "¥2,100,000", "¥1,250,000"]
    var viewport := Rect2(Vector2.ZERO, Vector2(UiSettings.WINDOW_SIZE))
    for locale in ["en", "zh_TW", "ja"]:
        TranslationServer.set_locale(locale)
        hud.render(world._session.snapshot())
        await get_tree().process_frame
        await get_tree().process_frame
        assert_eq(report.report_state()["stats"], expected_values, "%s: report stats" % locale)
        var stats_row := report.find_child("Stats", true, false) as Control
        assert_not_null(stats_row)
        if stats_row != null:
            assert_true(viewport.encloses(stats_row.get_global_rect()), "%s: stats row fits" % locale)
        for index in 3:
            var card := report.find_child("Card_%d" % index, true, false) as Control
            assert_not_null(card, "%s: stat card %d exists" % [locale, index])
            if card == null:
                continue
            assert_true(
                viewport.encloses(card.get_global_rect()),
                "%s: stat card %d fits the viewport at %s" % [locale, index, card.get_global_rect()],
            )
            var card_rect := card.get_global_rect().grow(0.5)
            for node in card.find_children("*", "Label", true, false) as Array[Label]:
                if node.is_visible_in_tree() and node.text != "":
                    TextFit.assert_text_fits_label(self, node, "%s month report stat %d %s" % [locale, index, node.name])
                    assert_true(
                        card_rect.encloses(node.get_global_rect()),
                        "%s: stat card %d %s (%s) fits its card" % [
                            locale, index, node.name, node.text,
                        ],
                    )
    TranslationServer.set_locale("en")

## HPA-992: the card the real E opens counts the crops the day's end would
## leave dry, read from the live snapshot.
func test_market_day_e_warns_about_the_crops_not_watered_yet() -> void:
    var world := _world()
    var hud := _hud(world)
    var state := world._session.state()
    state["day"] = MARKET_DAY
    var weather_history: Array = []
    for _day in MARKET_DAY:
        weather_history.append(&"sunny")
    state["weather_history"] = weather_history
    for index in 3:
        var tile: Dictionary = state["farm"][index]
        tile["tilled"] = true
        tile["crop"] = {
            "kind": &"potato", "growth": 1, "dry_nights": 0, "watered_today": index == 2,
        }
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()

    await _drive_to_town(world)
    await _place_target(world, TownContract.MARKET_CELL, WorldMath.Facing.UP)
    world.interact()
    var market_panel := _panel(hud, "MarketConfirmPanel")
    assert_true(market_panel.visible)
    var warning := market_panel.find_child("DryCropWarning", true, false) as Control
    assert_true(warning.visible, "two potatoes are still dry")
    assert_eq(
        (warning.find_child("Lead", true, false) as Label).text,
        "2 crops on the farm still need water today.",
    )
    hud.market_confirmed.emit()
    assert_eq(int(world._session.snapshot()["day"]), MARKET_DAY + 1, "the warning never blocked the market")

func test_the_season_jingle_plays_once_when_a_season_s_first_summary_opens() -> void:
    var world := _world()
    var hud := _hud(world)
    var sfx := hud.get_node("SfxPlayer") as AudioStreamPlayer
    var jingle := hud.get_node("JinglePlayer") as AudioStreamPlayer

    # The Season card's one condition: a season's first morning, never Day 1.
    assert_false(MorningSummaryPanel.shows_season(1), "Day 1 has no summary card")
    assert_true(MorningSummaryPanel.shows_season(SeasonFixture.SUMMER_START))
    assert_false(MorningSummaryPanel.shows_season(SeasonFixture.SUMMER_START + 1))
    assert_true(MorningSummaryPanel.shows_season(366), "Year 2's first spring morning")

    # An ordinary morning, slept through the real bed hand-off: only the
    # overnight transition sounds, never the jingle.
    await _go_to_bed(world)
    hud.sleep_requested.emit()
    assert_eq(int(world._session.snapshot()["day"]), 2)
    assert_true(_panel(hud, "MorningSummaryPanel").visible)
    assert_eq(sfx.stream, GameHud.DAY_TRANSITION_SFX)
    assert_false(jingle.playing, "an ordinary morning has no jingle")
    hud.morning_summary_acknowledged.emit()

    # The night before autumn is a market night: the report opens first with
    # its own fanfare over the overnight sound, and its silent close leaves
    # the jingle to play out. Autumn, with the 1 June scene long played: while
    # that scene waits, a season morning has no jingle (PHX-77).
    var state := world._session.state()
    SeasonFixture.on_day(state, SeasonFixture.AUTUMN_START - 1)
    state["story"] = {&"s5_withered": SeasonFixture.SUMMER_START}
    assert_true(world._session.restore_state(state))
    world.load_map(GameMap.Arrival.SPAWN)
    await _go_to_bed(world)
    hud.sleep_requested.emit()
    assert_eq(int(world._session.snapshot()["day"]), SeasonFixture.AUTUMN_START)
    assert_true(_panel(hud, "MonthReportPanel").visible)
    assert_false(_panel(hud, "MorningSummaryPanel").visible)
    assert_eq(sfx.stream, GameHud.FINALE_SFX)
    hud.month_report_acknowledged.emit()
    assert_true(_panel(hud, "MorningSummaryPanel").visible)
    assert_eq(jingle.stream, GameHud.SEASON_CHANGE_SFX)
    assert_true(jingle.playing, "the jingle plays as the Season card opens")
    var playback := jingle.get_stream_playback()

    # Later refreshes of the same summary never restart it.
    world._refresh_from_session()
    hud.render(world._session.snapshot())
    assert_eq(jingle.get_stream_playback(), playback)

    # Dismissing the summary at once plays the day-start sound on the shared
    # player, and the jingle keeps going on its own.
    hud.morning_summary_acknowledged.emit()
    assert_false(_panel(hud, "MorningSummaryPanel").visible)
    assert_eq(sfx.stream, GameHud.DAY_TRANSITION_SFX)
    assert_true(jingle.playing, "an immediate dismissal does not cut the jingle")
    assert_eq(jingle.get_stream_playback(), playback)

func test_inventory_escape_closes_one_surface_and_morning_summary_guard_wins() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return

    await _press_panel_action("toggle_bag")
    assert_true(_panel(hud, "BagPanel").visible)
    await _press_escape()
    assert_false(_panel(hud, "BagPanel").visible)
    assert_false(_panel(hud, "PausePanel").visible)
    assert_true(world._world_input_enabled)

    var snapshot := world._session.snapshot()
    snapshot["pending_morning_summary"] = {"completed_day": 2, "next_day": 3}
    hud.render(snapshot)
    assert_true(_panel(hud, "MorningSummaryPanel").visible)
    await _press_panel_action("toggle_bag")
    assert_false(_panel(hud, "BagPanel").visible)
    assert_true(_panel(hud, "MorningSummaryPanel").visible)
    assert_false(world._world_input_enabled)

func test_inventory_shortcuts_respect_opening_and_close_friend_blockers() -> void:
    var locked_world := _locked_world()
    var locked_hud := _hud(locked_world)
    var opening := locked_hud.get_node("HudRoot/OnboardingOverlay/OpeningPanel") as Control
    assert_true(opening.visible)
    for action in [&"toggle_bag", &"toggle_almanac", &"toggle_calendar"]:
        await _press_panel_action(action)
        assert_true(opening.visible)
        assert_false(_panel(locked_hud, "BagPanel").visible)
        assert_false(_panel(locked_hud, "AlmanacPanel").visible)
        assert_false(_panel(locked_hud, "CalendarPanel").visible)

    var world := _world()
    var hud := _hud(world)
    var villager_id := VillagerRules.VillagerId.RESIDENT
    var lines: Array[String] = VillagerRules.close_friend_dialogue_lines(villager_id)
    var result := {
        "code": GameRules.CommandCode.VILLAGER_TALKED,
        "lines": lines,
        "points_gained": 0,
        "gift_reaction": &"",
        "close_friend_sequence": true,
    }
    hud.open_dialogue(villager_id, result, world._session.snapshot())
    var dialogue := _panel(hud, "DialoguePanel") as DialoguePanel
    assert_true(dialogue.has_method("current_line_text"))
    assert_true(dialogue.visible)
    assert_eq(String(dialogue.call("current_line_text")), "“%s”" % lines[0])
    for action in [&"toggle_bag", &"toggle_almanac", &"toggle_calendar"]:
        await _press_panel_action(action)
        assert_true(dialogue.visible)
        assert_eq(String(dialogue.call("current_line_text")), "“%s”" % lines[0])
        assert_false(_panel(hud, "BagPanel").visible)
        assert_false(_panel(hud, "AlmanacPanel").visible)
        assert_false(_panel(hud, "CalendarPanel").visible)
    hud.close_dialogue()

func test_bag_bin_line_tracks_live_snapshots_without_closing() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var state := world._session.state()
    state["pending_shipment"] = {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}
    var empty := GameSession.new()
    assert_true(empty.restore_state(state))
    hud.render(empty.snapshot())
    hud.open_bag()
    var bag := _panel(hud, "BagPanel") as BagPanel
    assert_eq(bag.info_title_text(), "The bin is empty")
    assert_eq(bag.info_value_text(), "")

    state["pending_shipment"] = {&"turnip": 1, &"potato": 2, &"pumpkin": 1, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}
    var loaded := GameSession.new()
    assert_true(loaded.restore_state(state))
    hud.render(loaded.snapshot())
    assert_true(bag.visible, "a snapshot refresh keeps the bag open")
    assert_eq(bag.info_title_text(), "4 items in the bin")
    assert_eq(bag.info_value_text(), "+¥32,500")
    assert_eq(bag.info_note_text(), "Pays out tomorrow morning")

func test_calendar_readiness_preserves_mixed_crop_kinds_per_day() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var state := world._session.state()
    state["day"] = 3
    state["weather"] = &"sunny"
    state["weather_history"] = [&"sunny", &"rainy", &"sunny"]
    var farm: Array = state["farm"]
    farm[0]["tilled"] = true
    farm[0]["crop"] = {
        "kind": &"turnip",
        "growth": 0,
        "dry_nights": 0,
        "watered_today": false,
    }
    farm[1]["tilled"] = true
    farm[1]["crop"] = {
        "kind": &"potato",
        "growth": 2,
        "dry_nights": 0,
        "watered_today": false,
    }
    farm[2]["tilled"] = true
    farm[2]["crop"] = {
        "kind": &"turnip",
        "growth": 0,
        "dry_nights": 0,
        "watered_today": false,
    }
    state["farm"] = farm
    var restored := GameSession.new()
    assert_true(restored.restore_state(state))
    hud.render(restored.snapshot())
    hud.open_calendar()
    var calendar := _panel(hud, "CalendarPanel") as CalendarPanel
    var markers: Dictionary = calendar.call("_readiness_markers", 3)
    assert_eq(markers[6], [GameRules.CropKind.TURNIP, GameRules.CropKind.POTATO])
    var day_six: Dictionary = calendar.day_state(6)
    assert_eq(day_six["readiness_kinds"], [GameRules.CropKind.TURNIP, GameRules.CropKind.POTATO])
    assert_true(
        calendar.coming_up_row_texts().has("Turnip · Potato earliest harvest"),
        "the Coming Up row paints the readiness words",
    )
    # The cell leads with the first crop and counts the rest.
    assert_eq(day_six["readiness_icon_path"], "res://assets/ui/crops/turnip.png")
    var more := (calendar._cells[5] as Dictionary)["more"] as Label
    assert_true(more.visible)
    assert_eq(more.text, "+1")

func test_calendar_market_day_readiness_shows_beside_the_market() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var state := world._session.state()
    state["day"] = MARKET_DAY
    state["weather"] = &"sunny"
    state["weather_history"] = []
    for _day in MARKET_DAY:
        state["weather_history"].append(&"sunny")
    var farm: Array = state["farm"]
    farm[0]["tilled"] = true
    farm[0]["crop"] = {
        "kind": &"turnip",
        "growth": GameRules.growth_nights(GameRules.CropKind.TURNIP),
        "dry_nights": 0,
        "watered_today": false,
    }
    farm[1]["tilled"] = true
    farm[1]["crop"] = {
        "kind": &"strawberry",
        "growth": GameRules.growth_nights(GameRules.CropKind.STRAWBERRY),
        "dry_nights": 0,
        "watered_today": false,
    }
    state["farm"] = farm
    var restored := GameSession.new()
    assert_true(restored.restore_state(state))
    hud.render(restored.snapshot())
    hud.open_calendar()
    var calendar := _panel(hud, "CalendarPanel") as CalendarPanel
    var market_day: Dictionary = calendar.day_state(MARKET_DAY)
    assert_true(market_day["today"])
    assert_true(market_day["market"])
    assert_eq(market_day["readiness_kinds"], [GameRules.CropKind.TURNIP, GameRules.CropKind.STRAWBERRY])
    assert_true(
        calendar.coming_up_row_texts().has("Turnip · Strawberry ready today"),
        "readiness on the current day paints as ready today",
    )

func test_calendar_market_day_layout_without_readiness() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var state := world._session.state()
    state["day"] = MARKET_DAY
    state["weather"] = &"sunny"
    state["weather_history"] = []
    for _day in MARKET_DAY:
        state["weather_history"].append(&"sunny")
    var restored := GameSession.new()
    assert_true(restored.restore_state(state))
    hud.render(restored.snapshot())
    hud.open_calendar()
    var calendar := _panel(hud, "CalendarPanel") as CalendarPanel
    var market_day: Dictionary = calendar.day_state(MARKET_DAY)
    assert_true(market_day["today"])
    assert_true(market_day["market"])
    assert_eq(market_day["readiness_kinds"], [])
    assert_eq(
        calendar.coming_up_row_texts(),
        ["Town harvest market"],
        "no crop rows paint without readiness markers",
    )

func test_calendar_day_state_observes_the_rendered_cell_controls() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var state := world._session.state()
    state["day"] = 3
    state["weather"] = &"sunny"
    state["weather_history"] = [&"sunny", &"rainy", &"sunny"]
    var farm: Array = state["farm"]
    farm[0]["tilled"] = true
    farm[0]["crop"] = {
        "kind": &"turnip",
        "growth": 0,
        "dry_nights": 0,
        "watered_today": false,
    }
    farm[1]["tilled"] = true
    farm[1]["crop"] = {
        "kind": &"potato",
        "growth": 2,
        "dry_nights": 0,
        "watered_today": false,
    }
    farm[2]["tilled"] = true
    farm[2]["crop"] = {
        "kind": &"strawberry",
        "growth": 0,
        "dry_nights": 0,
        "watered_today": false,
    }
    state["farm"] = farm
    var restored := GameSession.new()
    assert_true(restored.restore_state(state))
    hud.render(restored.snapshot())
    hud.open_calendar()
    var calendar := _panel(hud, "CalendarPanel") as CalendarPanel

    # 1 March is a Monday, so March's day N sits in slot N - 1.
    var day_nine_cell: Dictionary = calendar._cells[8]
    var day_nine: Dictionary = calendar.day_state(9)
    assert_eq(day_nine["readiness_kinds"], [GameRules.CropKind.STRAWBERRY])
    assert_eq(day_nine["readiness_icon_path"], "res://assets/ui/crops/strawberry.png")
    var single_icon := day_nine_cell["readiness_icon"] as TextureRect
    single_icon.texture = load("res://assets/ui/crops/turnip.png") as Texture2D
    assert_eq(calendar.day_state(9)["readiness_icon_path"], "res://assets/ui/crops/turnip.png")
    single_icon.visible = false
    assert_eq(calendar.day_state(9)["readiness_icon_path"], "")

    var day_four_cell: Dictionary = calendar._cells[3]
    var future_weather := day_four_cell["weather"] as TextureRect
    assert_false(calendar.day_state(4)["weather_known"])
    future_weather.visible = true
    future_weather.texture = null
    assert_false(
        calendar.day_state(4)["weather_known"],
        "a visible but never-textured weather icon is not rendered weather",
    )
    future_weather.visible = false
    var day_three_cell: Dictionary = calendar._cells[2]
    var known_weather := day_three_cell["weather"] as TextureRect
    assert_not_null(known_weather.texture, "Day 3 weather icon has its texture")
    assert_true(calendar.day_state(3)["weather_known"])
    known_weather.visible = false
    assert_false(calendar.day_state(3)["weather_known"])
    known_weather.visible = true
    assert_true(calendar.day_state(3)["weather_known"])

    var market_state := world._session.state()
    market_state["day"] = MARKET_DAY
    market_state["weather"] = &"sunny"
    var month_weather: Array = []
    for _day in MARKET_DAY:
        month_weather.append(&"sunny")
    market_state["weather_history"] = month_weather
    var market_session := GameSession.new()
    assert_true(market_session.restore_state(market_state))
    hud.render(market_session.snapshot())
    hud.open_calendar()
    var market_cell: Dictionary = calendar._cells[MARKET_DAY - 1]
    var market_day: Dictionary = calendar.day_state(MARKET_DAY)
    assert_true(market_day["today"])
    assert_true(market_day["market"])
    (market_cell["market"] as TextureRect).visible = false
    market_day = calendar.day_state(MARKET_DAY)
    assert_true(market_day["today"])
    assert_false(market_day["market"])

func test_read_only_panels_render_rules_and_only_known_calendar_weather() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var state := world._session.state()
    state["day"] = 3
    state["weather"] = &"sunny"
    state["weather_history"] = [&"sunny", &"rainy", &"sunny"]
    var farm: Array = state["farm"]
    farm[0]["tilled"] = true
    farm[0]["crop"] = {
        "kind": GameRules.crop_key(GameRules.CropKind.TURNIP),
        "growth": 0,
        "dry_nights": 0,
        "watered_today": false,
    }
    farm[1]["tilled"] = true
    farm[1]["crop"] = {
        "kind": GameRules.crop_key(GameRules.CropKind.STRAWBERRY),
        "growth": 0,
        "dry_nights": 0,
        "watered_today": false,
    }
    state["farm"] = farm
    state["pending_shipment"] = {&"turnip": 4, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}
    var restored := GameSession.new()
    assert_true(restored.restore_state(state))
    hud.render(restored.snapshot())

    hud.open_bag()
    var bag := _panel(hud, "BagPanel") as BagPanel
    assert_eq(bag.detail_title_text(), "Turnip seeds")
    assert_eq(bag.detail_favourite_text(), "Hana's favourite")
    assert_eq(bag.detail_description_text(), "Cheapest and fastest of the town seeds.")
    assert_eq(bag.info_title_text(), "4 items in the bin")
    assert_eq(bag.info_value_text(), "+¥14,000")
    assert_eq(bag.info_note_text(), "Pays out tomorrow morning")
    hud.close_bag()

    var market_state := state.duplicate(true)
    market_state["day"] = MARKET_DAY
    market_state["weather"] = &"sunny"
    var month_weather: Array[StringName] = []
    for _day in MARKET_DAY:
        month_weather.append(&"sunny")
    market_state["weather_history"] = month_weather
    market_state["pending_shipment"] = {&"turnip": 1, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}
    var market_pending := GameSession.new()
    assert_true(market_pending.restore_state(market_state))
    hud.render(market_pending.snapshot())
    hud.open_bag()
    assert_eq(bag.info_note_text(), "Pays out tomorrow morning", "the market day bin pays tomorrow too")
    hud.close_bag()

    state["pending_shipment"] = {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}
    var empty_pending := GameSession.new()
    assert_true(empty_pending.restore_state(state))
    hud.render(empty_pending.snapshot())
    hud.open_bag()
    assert_eq(bag.info_title_text(), "The bin is empty")
    assert_eq(bag.info_value_text(), "")
    hud.close_bag()

    hud.open_almanac()
    var almanac := _panel(hud, "AlmanacPanel") as AlmanacPanel
    assert_eq(almanac.selected_kind(), GameRules.CropKind.TURNIP)
    assert_eq(almanac.crop_name_text(), "Turnip")
    await _press_panel_action("move_right")
    assert_eq(almanac.selected_kind(), GameRules.CropKind.POTATO)
    assert_eq(almanac.crop_seed_text(), "¥3,000")
    assert_eq(almanac.crop_sell_text(), "¥7,500")
    assert_eq(almanac.crop_margin_text(), "+¥4,500")
    await _press_panel_action("move_right")
    assert_eq(almanac.selected_kind(), GameRules.CropKind.PUMPKIN)
    assert_eq(almanac.crop_margin_text(), "+¥7,000")
    hud.close_almanac()

    hud.open_calendar()
    var calendar := _panel(hud, "CalendarPanel") as CalendarPanel
    var day_six: Dictionary = calendar.day_state(6)
    assert_eq(day_six["readiness_kinds"], [GameRules.CropKind.TURNIP])
    assert_true(
        calendar.coming_up_row_texts().has("Turnip earliest harvest"),
        "the Coming Up row paints the readiness words",
    )
    assert_eq(day_six["readiness_icon_path"], "res://assets/ui/crops/turnip.png")
    var day_nine: Dictionary = calendar.day_state(9)
    assert_eq(day_nine["readiness_kinds"], [GameRules.CropKind.STRAWBERRY])
    assert_eq(day_nine["readiness_icon_path"], "res://assets/ui/crops/strawberry.png")
    assert_false(calendar.day_state(4)["weather_known"])
    assert_true(calendar.day_state(3)["weather_known"])

func _press_panel_action(action: StringName) -> void:
    var press := InputEventAction.new()
    press.action = action
    press.pressed = true
    get_viewport().push_input(press)
    var release := InputEventAction.new()
    release.action = action
    release.pressed = false
    get_viewport().push_input(release)
    await get_tree().process_frame

func _mouse_left(point: Vector2, pressed: bool) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = pressed
    event.position = point
    get_viewport().push_input(event)
    await get_tree().process_frame

func _click_control(control: Control) -> void:
    var center := control.get_global_rect().get_center()
    await _mouse_left(center, true)
    await _mouse_left(center, false)

## The GUT runner window covers the top-right tip at 1920x1080 and would eat a
## real pointer event; hide its presentation and return it for restoration.
func _hide_runner_gui() -> Control:
    var gui := get_tree().root.get_node_or_null(
        "GutRunner/GutLayer/GutScene/Normal"
    ) as Control
    if gui != null:
        gui.visible = false
    return gui

func _press_and_release_outside(control: Control) -> void:
    var center := control.get_global_rect().get_center()
    await _mouse_left(center, true)
    var outside := Vector2(40, 40)
    var motion := InputEventMouseMotion.new()
    motion.position = outside
    get_viewport().push_input(motion)
    await get_tree().process_frame
    await _mouse_left(outside, false)

func _press_physical_key(
    keycode: Key,
    ctrl := false,
    alt := false,
    shift := false,
    meta := false,
) -> void:
    for pressed in [true, false]:
        var key := InputEventKey.new()
        key.keycode = keycode
        key.physical_keycode = keycode
        key.pressed = pressed
        key.ctrl_pressed = ctrl
        key.alt_pressed = alt
        key.shift_pressed = shift
        key.meta_pressed = meta
        get_viewport().push_input(key)
    await get_tree().process_frame

func test_primary_modal_registry_keeps_surfaces_exclusive() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    assert_eq(hud._primary_modals.size(), 19)
    for entry in [
        {"name": "ShopPanel", "open": Callable(hud, "open_shop"), "close": Callable(hud, "close_shop")},
        {"name": "ShippingPanel", "open": Callable(hud, "open_shipping"), "close": Callable(hud, "close_shipping")},
        {"name": "SleepPanel", "open": Callable(hud, "open_sleep_confirmation"), "close": Callable(hud, "close_sleep_confirmation")},
        {"name": "MarketConfirmPanel", "open": Callable(hud, "open_market_confirmation"), "close": Callable(hud, "close_market_confirmation")},
        {"name": "TruckPanel", "open": Callable(hud, "open_truck"), "close": Callable(hud, "close_truck")},
        {"name": "DecoratePanel", "open": Callable(hud, "open_decorate").bind(Vector2i(2, 2)), "close": Callable(hud, "close_decorate")},
        {"name": "KumoMartPanel", "open": Callable(hud, "open_kumo_mart"), "close": Callable(hud, "close_kumo_mart")},
        {"name": "MessagesPanel", "open": Callable(hud, "open_messages"), "close": Callable(hud, "close_messages")},
        {"name": "DialoguePanel", "open": Callable(hud, "open_dialogue").bind(
            VillagerRules.VillagerId.RESIDENT,
            {"code": GameRules.CommandCode.VILLAGER_TALKED, "lines": ["Hello"]},
            world._session.snapshot(),
        ), "close": Callable(hud, "close_dialogue")},
    ]:
        (entry["open"] as Callable).call()
        var visible_count := 0
        for panel in hud._primary_modals:
            if panel.visible:
                visible_count += 1
        assert_eq(visible_count, 1, entry["name"])
        assert_true(hud.has_blocking_modal())
        (entry["close"] as Callable).call()
        assert_false(hud.has_blocking_modal())

func test_off_target_interact_reports_nothing_without_session_mutation() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var before := world._session.snapshot()
    world.interact()
    assert_eq(world._session.snapshot(), before)
    assert_eq(world._session.snapshot()["relationships"], before["relationships"])
    assert_eq(hud.toast_text(), "Nothing to interact with.")

func test_opening_shop_immediately_blocks_movement_and_world_commands() -> void:
    var world := _world()
    if world == null:
        return
    var player := world.player
    var hud := _hud(world)
    assert_not_null(player)
    if player == null or hud == null:
        return
    await _drive_to_town(world)
    await _place_target(world, TownContract.SHOP_CELL, WorldMath.Facing.UP)
    world.interact()
    assert_false(world._world_input_enabled)
    assert_eq(player.velocity, Vector2.ZERO)
    var before := world._session.snapshot()
    world.use_target_action()
    world.interact()
    assert_eq(world._session.snapshot(), before)
    hud.close_shop()
    assert_true(world._world_input_enabled)

func test_primary_shop_modal_covers_tutorial_card_and_restores_it() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var tutorial := hud.get_node("HudRoot/Notices/TutorialCard") as Control
    assert_true(tutorial.visible)

    hud.open_shop()
    assert_true(_panel(hud, "ShopPanel").visible)
    assert_false(tutorial.visible)
    assert_false(_chrome(hud).visible)

    hud.close_shop()
    assert_true(tutorial.visible)
    assert_true(_chrome(hud).visible)

func test_closing_shop_restores_input_without_session_refresh() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    await _drive_to_town(world)
    await _place_target(world, TownContract.SHOP_CELL, WorldMath.Facing.UP)
    world.interact()
    var before := world._session.snapshot()
    hud.close_shop()
    assert_true(world._world_input_enabled)
    assert_eq(world._session.snapshot(), before)

func test_successful_shop_refresh_preserves_modal_mask_until_close() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var tutorial := hud.get_node("HudRoot/Notices/TutorialCard") as Control
    var chrome := _chrome(hud)

    # Day 2 makes the town-scoped talk card the one the shop modal masks.
    var state := world._session.state()
    state["day"] = 2
    state["weather_history"] = [state["weather"], state["weather"]]
    assert_true(world._session.restore_state(state))
    await _drive_to_town(world)
    await _place_target(world, TownContract.SHOP_CELL, WorldMath.Facing.UP)
    world.interact()
    var shop := _panel(hud, "ShopPanel") as ShopPanel
    assert_true(shop.visible)
    assert_eq(shop.selected_quantity(), 1)
    assert_false(chrome.visible)
    assert_false(tutorial.visible)

    shop.buy_requested.emit(GameRules.CropKind.TURNIP, 1)

    assert_eq(
        int(world._session.snapshot()["money"]),
        15000 - GameRules.seed_price(GameRules.CropKind.TURNIP),
    )
    assert_true(shop.visible)
    assert_false(chrome.visible)
    assert_false(tutorial.visible)

    hud.close_shop()
    assert_true(chrome.visible)
    assert_true(tutorial.visible)

func test_upgrade_request_chain_gates_target_and_refreshes_hud() -> void:
    var world := _world()
    var hud := _hud(world)
    var shop := _panel(hud, "ShopPanel") as ShopPanel
    var forwarded: Array[bool] = []
    hud.tool_requested.connect(func(_item: StringName) -> void: forwarded.append(true))
    shop.tool_requested.emit(&"efficient_can")
    assert_eq(forwarded.size(), 1, "ShopPanel upgrade request must forward as GameHud signal")

    var sfx := hud.get_node("SfxPlayer") as AudioStreamPlayer

    # Wrong target: the shop guard holds and nothing mutates.
    await _place_target(world, WorldContract.farm_cells()[0])
    hud.tool_requested.emit(&"efficient_can")
    assert_eq(hud.toast_text(), "Stand at the shop.")
    assert_false(world._session.snapshot()["owned_tools"].has(&"efficient_can"))
    assert_eq(int(world._session.snapshot()["money"]), 15000)

    # Funded and standing at the shop: real command runs, HUD refreshes.
    var state := world._session.state()
    state["money"] = 25000
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    await _drive_to_town(world)
    await _place_target(world, TownContract.SHOP_CELL, WorldMath.Facing.UP)
    hud.tool_requested.emit(&"efficient_can")
    assert_true(world._session.snapshot()["owned_tools"].has(&"efficient_can"))
    assert_eq(int(world._session.snapshot()["money"]), 25000 - CatalogRules.price(&"efficient_can"))
    assert_eq(hud.toast_text(), "", "a success clears the refusal toast")
    assert_eq(sfx.stream.resource_path, "res://assets/audio/commerce.wav")
    assert_eq(
        hud.action_icon(GameRules.FarmingAction.WATERING_CAN).resource_path,
        "res://assets/ui/icons/watering-can-efficient.png",
    )

    # Repeat purchase: truthful failure text on the cancel path, money intact.
    hud.tool_requested.emit(&"efficient_can")
    assert_eq(hud.toast_text(), "You already have that tool.")
    assert_eq(sfx.stream.resource_path, "res://assets/audio/cancel.wav")
    assert_eq(int(world._session.snapshot()["money"]), 25000 - CatalogRules.price(&"efficient_can"))

func test_kumo_mart_order_chain_charges_once_and_returns_to_the_grid() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var chrome := hud.get_node("HudRoot/Chrome") as Control
    var kumo_shortcut := chrome.find_child("KumoMartShortcut", true, false) as Button
    assert_not_null(kumo_shortcut, "the K kumo mart shortcut tile sits on the HUD")
    if kumo_shortcut != null:
        assert_eq(kumo_shortcut.tooltip_text, "Kumo Mart")
    var state := world._session.state()
    state["money"] = 40000
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    var before := world._session.snapshot()

    await _press_panel_action(&"toggle_kumo_mart")
    var store := _panel(hud, "KumoMartPanel") as KumoMartPanel
    assert_true(store.visible)
    assert_false(world._world_input_enabled)
    await _press_physical_key(KEY_SPACE)
    assert_false(store.is_sheet_open(), "Space stays the farming key under the store")
    assert_eq(store.selected_item(), &"komatsuna_seeds", "browse opens on the seeds")
    await _press_panel_action("move_down")
    assert_eq(store.selected_item(), &"light_hoe")
    await _press_physical_key(KEY_ENTER)
    assert_true(store.is_sheet_open())
    await _press_physical_key(KEY_SPACE)
    assert_true(store.is_sheet_open(), "Space never places an order")
    assert_eq(int(world._session.snapshot()["money"]), 40000)
    await _press_physical_key(KEY_ENTER)
    assert_false(store.is_sheet_open(), "a placed order returns to the grid")
    assert_true(store.visible)
    var after := world._session.snapshot()
    assert_eq(int(after["money"]), 40000 - 19000)
    assert_eq(after["parcel"], {&"light_hoe": 1})
    assert_eq(after["time_minutes"], before["time_minutes"], "ordering costs no clock")
    assert_eq(after["location"], GameRules.MapId.FARM)
    assert_true(store.tile_state(&"light_hoe")["in_parcel"])
    assert_eq(store.parcel_state()["chip"], "Paid ¥19,000")
    assert_eq(store.wallet_text(), "¥21,000")
    var sfx := hud.get_node("SfxPlayer") as AudioStreamPlayer
    assert_eq(sfx.stream.resource_path, "res://assets/audio/commerce.wav")
    assert_eq(hud.toast_text(), "")

    # A refused order (the session's own guard) toasts and leaves money alone.
    hud.order_requested.emit(&"light_hoe", 1)
    assert_eq(hud.toast_text(), "You already have that tool.")
    assert_eq(int(world._session.snapshot()["money"]), 21000)

    await _press_panel_action(&"toggle_kumo_mart")
    assert_false(store.visible)
    assert_true(world._world_input_enabled)

func test_opening_shipping_immediately_gates_world_input() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    await _place_target(world, WorldContract.SHIPPING_CELL, WorldMath.Facing.UP)
    world.interact()
    assert_false(world._world_input_enabled)
    hud.close_shipping()
    assert_true(world._world_input_enabled)

func test_opening_sleep_immediately_gates_world_input() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    await _go_to_bed(world)
    world.interact()
    assert_false(world._world_input_enabled)
    hud.close_sleep_confirmation()
    assert_true(world._world_input_enabled)

func test_morning_summary_save_status_shows_saved_error_and_clears() -> void:
    var world := _world()
    if world == null:
        return
    var session := GameSession.new(func() -> float: return 0.9)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    world.hud.render(session.snapshot())

    var summary := world.hud.get_node(
        "HudRoot/MorningSummaryPanel"
    ) as MorningSummaryPanel

    world.hud.set_save_status(&"saved")
    assert_eq(summary.save_status_text(), "Progress saved")
    assert_true(summary.summary_state()["save_badge_visible"])

    world.hud.set_save_status(&"error", "Save failed — this morning is not persisted.")
    assert_eq(summary.save_status_text(), "Save failed — this morning is not persisted.")
    assert_true(summary.summary_state()["save_badge_visible"])

    world.hud.set_save_status(&"saved")
    assert_eq(summary.save_status_text(), "Progress saved", "error can recover to saved")

    world.hud.set_save_status(&"idle")
    assert_eq(summary.save_status_text(), "")
    assert_false(summary.summary_state()["save_badge_visible"])

func test_summary_snapshot_derives_morning_modal_visibility() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var snapshot := world._session.snapshot()
    snapshot["pending_morning_summary"] = {"completed_day": 1, "next_day": 2}
    hud.render(snapshot)
    assert_true(_panel(hud, "MorningSummaryPanel").visible)
    var visible_primary_count := 0
    for panel in hud._primary_modals:
        if panel.visible:
            visible_primary_count += 1
    assert_eq(visible_primary_count, 1)
    assert_true(hud.has_blocking_modal())

func test_task8_fixture_values_render_in_social_and_morning_panels() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return

    var dialogue_snapshot := world._session.snapshot()
    dialogue_snapshot["harvested"] = {&"turnip": 7, &"potato": 2, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    var relationships: Dictionary = dialogue_snapshot["relationships"]
    var mira: Dictionary = relationships[&"shopkeeper"]
    mira["points"] = 13
    mira["level"] = VillagerRules.relationship_key(VillagerRules.RelationshipLevel.FRIEND)
    mira["talked_today"] = true
    relationships[&"shopkeeper"] = mira
    dialogue_snapshot["relationships"] = relationships
    hud.open_dialogue(
        VillagerRules.VillagerId.SHOPKEEPER,
        {
            "code": GameRules.CommandCode.VILLAGER_TALKED,
            "lines": ["You stopped asking which seeds are best. Now you ask which are right."],
            "points_gained": 1,
            "gift_reaction": &"",
            "close_friend_sequence": false,
            "selected_crop_kind": GameRules.CropKind.POTATO,
        },
        dialogue_snapshot,
    )
    var dialogue := _panel(hud, "DialoguePanel") as DialoguePanel
    assert_eq(String(dialogue.call("villager_name_text")), "Sato-san")
    assert_eq(String(dialogue.call("relationship_text")), "FRIEND  ·  13/18")
    assert_eq(
        String(dialogue.call("current_line_text")),
        "“You stopped asking which seeds are best. Now you ask which are right.”",
    )
    assert_true(dialogue.has_method("gift_chip"))
    assert_eq(String(dialogue.call("gift_chip_count_text", 0)), "7")
    assert_eq(String(dialogue.call("gift_chip_count_text", 1)), "2")
    assert_eq(String(dialogue.call("gift_chip_value_text", 1)), "+5 ♥")
    assert_true((dialogue.call("gift_chip", 1) as Button).has_focus())
    assert_true((dialogue.call("gift_chip", 2) as Button).disabled)
    assert_eq(String(dialogue.call("action_text")), "Give Potato")
    hud.close_dialogue()

    var summary_snapshot := world._session.snapshot()
    summary_snapshot["day"] = 4
    summary_snapshot["pending_morning_summary"] = {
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
    hud.render(summary_snapshot)
    var summary := _panel(hud, "MorningSummaryPanel") as MorningSummaryPanel
    var state := summary.summary_state()
    assert_false(state["withered_visible"])
    assert_eq(state["day_text"], "3 Mar → 4 Mar")
    assert_eq(
        state["card_values"],
        ["Rain all day", "2 crops grew overnight", "Shipping payout +¥7,000"],
    )
    assert_eq(state["shipment_mode"], "single")
    assert_eq(state["shipments"].size(), 1)
    assert_eq(state["shipments"][0]["name"], "Turnip ×2")
    assert_eq(state["shipments"][0]["amount"], "¥7,000")
    assert_eq(state["money_text"], "¥22,000")

    summary_snapshot["pending_morning_summary"]["crops_withered"] = 1
    hud.render(summary_snapshot)
    state = summary.summary_state()
    assert_true(state["withered_visible"])
    assert_eq(state["withered_text"], "1 CROP WITHERED")

    summary_snapshot["pending_morning_summary"]["crops_withered"] = 2
    hud.render(summary_snapshot)
    state = summary.summary_state()
    assert_true(state["withered_visible"])
    assert_eq(state["withered_text"], "2 CROPS WITHERED")

    summary_snapshot["pending_morning_summary"]["crops_withered"] = 0
    hud.render(summary_snapshot)
    state = summary.summary_state()
    assert_false(state["withered_visible"])

    summary_snapshot["pending_morning_summary"]["shipments"] = [
        {"item": &"turnip", "quantity": 2, "amount": 7000},
        {"item": &"potato", "quantity": 1, "amount": 8000},
        {"item": &"pumpkin", "quantity": 3, "amount": 30000},
    ]
    hud.render(summary_snapshot)
    state = summary.summary_state()
    assert_eq(state["shipment_mode"], "compact")
    assert_eq(state["shipments"].size(), 3)
    assert_eq(state["shipments"][0]["name"], "Turnip ×2")
    assert_eq(state["shipments"][0]["amount"], "¥7,000")
    assert_eq(state["shipments"][1]["name"], "Potato ×1")
    assert_eq(state["shipments"][1]["amount"], "¥8,000")
    assert_eq(state["shipments"][2]["name"], "Pumpkin ×3")
    assert_eq(state["shipments"][2]["amount"], "¥30,000")

    await get_tree().process_frame
    await get_tree().process_frame
    var screen := summary.get_node(
        "Center/PhoneFrame/Screen"
    ) as Control
    var compact_rows := summary.find_child(
        "CompactShipmentRows", true, false
    ) as Control
    var summary_footer := summary.find_child("Footer", true, false) as Control
    var bank_card := summary.find_child("BankCard", true, false) as Control
    assert_not_null(screen)
    assert_not_null(compact_rows)
    assert_not_null(summary_footer)
    assert_not_null(bank_card)
    if screen == null or compact_rows == null or summary_footer == null or bank_card == null:
        return
    assert_true(
        screen.get_global_rect().encloses(compact_rows.get_global_rect())
        and screen.get_global_rect().encloses(bank_card.get_global_rect())
        and screen.get_global_rect().encloses(summary_footer.get_global_rect()),
        "compact payout rows and footer must stay inside the phone screen",
    )

    # HPA-955: the six named rows' money and a balance over ¥1,000,000
    # stay inside the Bank card and the phone in every language.
    var large_snapshot := world._session.snapshot()
    var shipments := MorningFixture.shipments(MorningFixture.SIX_COUNTS)
    var income := MorningFixture.income(shipments)
    var final_money := income + 1000000
    large_snapshot["pending_morning_summary"] = {
        "completed_day": 4,
        "next_day": 5,
        "crops_advanced": 6,
        "crops_withered": 0,
        "next_weather": GameRules.weather_key(GameRules.Weather.SUNNY),
        "stamina_restored": GameRules.MAX_STAMINA,
        "shipments": shipments,
        "shipping_income": income,
        "money_after_shipping": final_money,
    }
    assert_gt(final_money, 1000000, "the bank balance clears ¥1,000,000")
    for locale in ["en", "zh_TW", "ja"]:
        TranslationServer.set_locale(locale)
        hud.render(large_snapshot)
        await get_tree().process_frame
        await get_tree().process_frame
        var morning_state := summary.summary_state()
        assert_eq(morning_state["shipment_mode"], "compact", "%s: six named rows" % locale)
        assert_eq(morning_state["shipments"].size(), 6, "%s: all six amounts show" % locale)
        assert_eq(morning_state["money_text"], MoneyText.yen(final_money), "%s: balance" % locale)
        var komatsuna_name := "%s ×230" % tr(ItemRules.display_name(&"komatsuna"))
        var komatsuna_amount := MoneyText.yen(230 * ItemRules.sale_value(&"komatsuna"))
        assert_eq(komatsuna_amount, "¥598,000")
        var found_komatsuna := false
        for entry in morning_state["shipments"]:
            if entry["name"] == komatsuna_name:
                found_komatsuna = true
                assert_eq(entry["amount"], komatsuna_amount, "%s: Komatsuna row" % locale)
        assert_true(found_komatsuna, "%s: the Komatsuna ×230 row shows" % locale)
        assert_eq(
            morning_state["card_values"][2], tr("Shipping payout %s") % MoneyText.gain(income),
            "%s: Bank payout headline" % locale,
        )
        var screen_rect := screen.get_global_rect().grow(0.5)
        assert_true(screen_rect.encloses(bank_card.get_global_rect()), "%s: Bank card fits phone" % locale)
        var bank_rect := bank_card.get_global_rect().grow(0.5)
        for node in bank_card.find_children("*", "Label", true, false) as Array[Label]:
            if node.is_visible_in_tree() and node.text != "":
                TextFit.assert_text_fits_label(self, node, "%s Bank card %s" % [locale, node.name])
                assert_true(
                    bank_rect.encloses(node.get_global_rect()),
                    "%s: %s (%s) fits the Bank card" % [locale, node.name, node.text],
                )
        for row_index in 6:
            var row := summary.find_child("Row_%d" % row_index, true, false) as Control
            assert_not_null(row, "%s: named row %d shows" % [locale, row_index])
            if row == null:
                continue
            var row_rect := row.get_global_rect()
            assert_true(screen_rect.encloses(row_rect), "%s: row %d fits phone" % [locale, row_index])
            assert_true(bank_rect.encloses(row_rect), "%s: row %d fits the Bank card" % [locale, row_index])
            var row_grown := row_rect.grow(0.5)
            for part in ["Row/Name", "Row/Amount"]:
                var label := row.get_node(part) as Label
                assert_true(
                    label.is_visible_in_tree(),
                    "%s: row %d %s shows" % [locale, row_index, part],
                )
                TextFit.assert_text_fits_label(self, label, "%s named row %d %s" % [locale, row_index, part])
                assert_true(
                    row_grown.encloses(label.get_global_rect()),
                    "%s: row %d %s fits its row" % [locale, row_index, part],
                )
    TranslationServer.set_locale("en")

func test_morning_summary_fact_text_columns_fill_the_card_row() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var snapshot := world._session.snapshot()
    snapshot["pending_morning_summary"] = {
        "completed_day": 3,
        "next_day": 4,
        "next_weather": GameRules.weather_key(GameRules.Weather.RAINY),
    }
    hud.render(snapshot)
    await get_tree().process_frame
    await get_tree().process_frame
    var summary := _panel(hud, "MorningSummaryPanel")
    for card_name in ["WeatherCard", "FarmCard", "BankCard"]:
        var card := summary.find_child(card_name, true, false) as Control
        assert_not_null(card, "%s exists" % card_name)
        if card == null:
            continue
        var row := card.get_child(0) as Control
        var lines := row.find_child("Lines", true, false) as Control
        var headline := lines.find_child("Headline", true, false) as Label
        assert_not_null(lines)
        assert_not_null(headline)
        if lines == null or headline == null:
            continue
        assert_almost_eq(
            lines.get_global_rect().end.x,
            row.get_global_rect().end.x,
            0.5,
            "%s text column fills the card row beside the tile" % card_name,
        )
        assert_lte(
            headline.get_line_count(), 2,
            "%s headline keeps its authored line count" % card_name,
        )

func test_public_primary_opens_are_denied_while_morning_summary_is_visible() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var snapshot := world._session.snapshot()
    snapshot["pending_morning_summary"] = {"completed_day": 1, "next_day": 2}
    hud.render(snapshot)

    var summary := _panel(hud, "MorningSummaryPanel")
    var shop := _panel(hud, "ShopPanel")
    var shipping := _panel(hud, "ShippingPanel")
    assert_true(summary.visible)
    assert_false(shop.visible)
    assert_false(shipping.visible)
    assert_false(_chrome(hud).visible)

    hud.open_shop()
    hud.open_shipping()

    assert_true(summary.visible)
    assert_false(shop.visible)
    assert_false(shipping.visible)
    assert_false(_chrome(hud).visible)
    var visible_primary_count := 0
    for panel in hud._primary_modals:
        if panel.visible:
            visible_primary_count += 1
    assert_eq(visible_primary_count, 1)

func test_acknowledgment_clears_summary_and_restores_input() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var snapshot := world._session.snapshot()
    snapshot["pending_morning_summary"] = {"completed_day": 1, "next_day": 2}
    hud.render(snapshot)
    assert_false(world._world_input_enabled)

    hud.morning_summary_acknowledged.emit()
    assert_false(_panel(hud, "MorningSummaryPanel").visible)
    assert_true(world._world_input_enabled)

func test_blocked_routing_leaves_session_snapshot_unchanged() -> void:
    var world := _world()
    if world == null:
        return
    _give_seeds(world, {&"potato": 2})
    await _place_target(world, WorldContract.SHIPPING_CELL, WorldMath.Facing.UP)
    world.interact()
    var before := world._session.snapshot()
    var key2 := InputEventKey.new()
    key2.physical_keycode = KEY_2
    key2.pressed = true
    world.hud._unhandled_input(key2)
    world.hud.pick_slot_requested.emit(1)
    world.use_target_action()
    world.interact()
    assert_eq(world._session.snapshot(), before)
    world.hud.close_shipping()

func test_seed_slot_row_click_picks_slot_and_is_gated_under_modals() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var row := hud.seed_slot_row()
    assert_true(row.visible, "the slot row shows in the live world")
    assert_eq(row.picked_name_text(), "Turnip")
    assert_eq(row.slot_count_text(0), "3")
    var slot0 := row.slot_button(0)
    assert_eq(slot0.focus_mode, Control.FOCUS_NONE, "slot buttons never keep focus")
    var key_label := slot0.get_node("KeyBadge/Key") as Label
    assert_eq(key_label.text, "1")
    assert_eq(key_label.auto_translate_mode, Node.AUTO_TRANSLATE_MODE_DISABLED)

    _give_seeds(world, {&"potato": 1, &"pumpkin": 1})
    row.slot_button(1).pressed.emit()
    assert_eq(world._session.snapshot()["selected_seed"], &"potato")
    assert_eq(row.picked_slot(), 1)

    hud.open_shop()
    assert_false(_chrome(hud).visible)
    assert_false(row.visible, "the slot row hides under Shop")
    var before := world._session.snapshot()
    row.slot_pressed.emit(2)
    assert_eq(world._session.snapshot(), before, "a modal gates the slot row")
    hud.close_shop()
    assert_true(row.visible)
    row.slot_pressed.emit(2)
    assert_eq(world._session.snapshot()["selected_seed"], &"pumpkin")

func test_seed_slot_row_renders_every_state_and_independent_picked_flag() -> void:
    var world := _world()
    var hud := _hud(world)
    var row := hud.seed_slot_row()
    var state := world._session.state()
    state["day"] = 1  # Spring
    state["bag"] = {&"turnip_seeds": 4, &"tomato_seeds": 2}  # potato_seeds absent -> RUN_OUT
    state["seed_slots"] = [
        &"turnip_seeds", &"potato_seeds", &"tomato_seeds", &"", &"", &"", &"", &"",
    ]
    state["picked_slot"] = 0
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    await get_tree().process_frame

    assert_eq(row.slot_state(0), SeedSlots.State.READY)
    assert_eq(row.slot_state(1), SeedSlots.State.RUN_OUT)
    assert_eq(row.slot_state(2), SeedSlots.State.OUT_OF_SEASON)
    assert_eq(row.slot_state(3), SeedSlots.State.EMPTY)

    assert_eq(row.slot_count_text(0), "4")
    assert_eq(row.slot_count_text(1), "0")
    assert_eq(row.slot_count_text(2), "2")
    assert_eq(row.slot_count_text(3), "")
    assert_eq(row.slot_season_text(2), CalendarRules.season_name(CalendarRules.Season.SUMMER))
    assert_eq(row.picked_name_text(), "Turnip")
    assert_true(row.slot_button(0).get_node("PickedRing").visible)
    assert_true(row.slot_button(0).get_node("OuterRing").visible)
    assert_eq(
        (row.slot_button(0).get_node("CountPill").get_theme_stylebox("panel") as StyleBoxFlat).bg_color,
        UiStyle.ACCENT,
        "picked READY count pill is pink",
    )

    # Picked RUN_OUT keeps the ring and name pill, but its count pill stays grey.
    state["picked_slot"] = 1
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    await get_tree().process_frame
    assert_eq(row.slot_state(1), SeedSlots.State.RUN_OUT)
    assert_eq(row.picked_name_text(), "Potato")
    assert_true(row.slot_button(1).get_node("PickedRing").visible)
    assert_eq(
        (row.slot_button(1).get_node("CountPill").get_theme_stylebox("panel") as StyleBoxFlat).bg_color,
        SeedSlotRow.GREY_BADGE_FILL,
        "picked RUN_OUT count pill stays grey",
    )

    # Picked EMPTY keeps the ring while hiding packet, count, season, and name pill.
    state["picked_slot"] = 3
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    await get_tree().process_frame
    assert_eq(row.slot_state(3), SeedSlots.State.EMPTY)
    assert_eq(row.picked_name_text(), "")
    assert_true(row.slot_button(3).get_node("PickedRing").visible)
    assert_false(row.slot_button(3).get_node("Packet").visible)

    # Slot 1 and slot 8 picked pills stay inside the 632 px row bounds (never overlap phone at x 680).
    state["bag"][&"sweet_potato_seeds"] = 5
    state["seed_slots"][7] = &"sweet_potato_seeds"
    state["picked_slot"] = 7
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    await get_tree().process_frame
    var pill := row.get_node("PickedLabel") as Control
    assert_lte(pill.get_global_rect().end.x, row.get_global_rect().end.x + 1.0, "slot 8 pill stays inside row")
    assert_gte(pill.get_global_rect().position.x, row.get_global_rect().position.x - 1.0, "slot 8 pill stays inside row")

func test_seed_slot_row_hides_under_every_panel_except_bag_and_respects_prologue() -> void:
    var world := _world()
    var hud := _hud(world)
    var row := hud.seed_slot_row()
    # Prologue covers the slot row and blocks both keys and clicks.
    var intro_state := world._session.state()
    intro_state["intro_acknowledged"] = false
    intro_state["bag"][&"potato_seeds"] = 2
    intro_state["seed_slots"][1] = &"potato_seeds"
    assert_true(world._session.restore_state(intro_state))
    world._refresh_from_session()
    assert_true(hud._onboarding_overlay.is_opening_visible())
    assert_gt(
        hud._onboarding_overlay.get_index(),
        row.get_index(),
        "OnboardingOverlay draws over SeedSlotRow",
    )
    var key2 := InputEventKey.new()
    key2.physical_keycode = KEY_2
    key2.pressed = true
    hud._unhandled_input(key2)
    row.slot_pressed.emit(1)
    assert_eq(world._session.snapshot()["picked_slot"], 0, "prologue blocks keys and clicks")

    # Once Day 1 starts, the row is usable immediately.
    world._on_intro_acknowledged()
    assert_false(hud._onboarding_overlay.is_opening_visible())
    assert_true(row.visible)
    hud._unhandled_input(key2)
    assert_eq(world._session.snapshot()["picked_slot"], 1, "Day 1 immediately unlocks slots")

    # Bag keeps the slot row visible above the phone menus.
    hud.open_bag()
    assert_true(hud._bag_panel.visible)
    assert_true(row.visible, "Bag keeps SeedSlotRow visible")
    assert_gt(row.get_index(), hud._bag_panel.get_index(), "SeedSlotRow draws above Bag")
    hud.close_bag()

    # Every other primary modal hides SeedSlotRow.
    for panel in hud._primary_modals:
        if panel == hud._bag_panel:
            continue
        hud._open_modal(panel)
        assert_false(row.visible, "SeedSlotRow hides under %s" % panel.name)
        hud.close_modals()
        panel.visible = false
        hud._reconcile_modal_presentation()
    assert_true(row.visible, "SeedSlotRow returns once modals close")

func test_bag_arranges_seed_slots_by_key_and_click_and_keeps_cursor() -> void:
    var world := _world()
    var hud := _hud(world)
    var bag := hud._bag_panel
    var row := hud.seed_slot_row()
    # Start with Turnip (slot 1), Tomato (slot 3), Corn unslotted in the Bag.
    var state := world._session.state()
    state["bag"] = {&"turnip_seeds": 2, &"tomato_seeds": 2, &"corn_seeds": 3}
    state["seed_slots"] = [
        &"turnip_seeds", &"", &"tomato_seeds", &"", &"", &"", &"", &"",
    ]
    state["picked_slot"] = 0
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    hud.open_bag()
    await get_tree().process_frame

    var find_tile := func(item_id: StringName) -> int:
        var list := bag.stacks()
        for i in list.size():
            if list[i]["item"] == item_id:
                return i
        return -1

    # Select Corn (unslotted) and assign to empty slot 4 by key, then by click.
    for via_click in [false, true]:
        if via_click:
            state["bag"] = {&"turnip_seeds": 2, &"tomato_seeds": 2, &"corn_seeds": 3}
            state["seed_slots"] = [
                &"turnip_seeds", &"", &"tomato_seeds", &"", &"", &"", &"", &"",
            ]
            state["picked_slot"] = 0
            assert_true(world._session.restore_state(state))
            world._refresh_from_session()
            await get_tree().process_frame

        var corn_idx: int = find_tile.call(&"corn_seeds")
        var turnip_idx: int = find_tile.call(&"turnip_seeds")
        var tomato_idx: int = find_tile.call(&"tomato_seeds")
        assert_eq(bag.tile_slot_number(turnip_idx), 1)
        assert_eq(bag.tile_slot_number(tomato_idx), 3)
        assert_eq(bag.tile_slot_number(corn_idx), 0)

        var trigger := func(slot_index: int) -> void:
            if via_click:
                row.slot_button(slot_index).pressed.emit()
            else:
                var ev := InputEventKey.new()
                ev.physical_keycode = KEY_1 + slot_index
                ev.pressed = true
                hud._unhandled_input(ev)

        bag._cursor = corn_idx
        bag._update_view()
        var cursor_before := bag.selected_stack()
        trigger.call(3)  # Corn -> empty slot 4
        assert_eq(bag.selected_stack(), cursor_before, "cursor never moves on assign")
        assert_eq(world._session.snapshot()["seed_slots"][3], &"corn_seeds")
        assert_eq(bag.tile_slot_number(corn_idx), 4)
        assert_eq(row.slot_count_text(3), "3")

        # Swap Turnip (slot 1) with Tomato (slot 3).
        bag._cursor = turnip_idx
        bag._update_view()
        trigger.call(2)
        assert_eq(world._session.snapshot()["seed_slots"][0], &"tomato_seeds")
        assert_eq(world._session.snapshot()["seed_slots"][2], &"turnip_seeds")
        assert_eq(bag.tile_slot_number(tomato_idx), 1)
        assert_eq(bag.tile_slot_number(turnip_idx), 3)
        assert_eq(world._session.snapshot()["picked_slot"], 0, "pick stays on slot 1")
        assert_eq(row.picked_name_text(), "Tomato")

        # Move Turnip (slot 3) to empty slot 2 (swap with empty).
        trigger.call(1)
        assert_eq(world._session.snapshot()["seed_slots"][1], &"turnip_seeds")
        assert_eq(world._session.snapshot()["seed_slots"][2], &"")
        assert_eq(bag.tile_slot_number(turnip_idx), 2)

        # Take Corn (slot 4) out with its own slot number.
        bag._cursor = corn_idx
        bag._update_view()
        trigger.call(3)
        assert_eq(world._session.snapshot()["seed_slots"][3], &"")
        assert_eq(bag.tile_slot_number(corn_idx), 0)

        # Replace Tomato (slot 1) with unslotted Corn.
        trigger.call(0)
        assert_eq(world._session.snapshot()["seed_slots"][0], &"corn_seeds")
        assert_eq(bag.tile_slot_number(corn_idx), 1)
        assert_eq(bag.tile_slot_number(tomato_idx), 0)
        assert_eq(row.picked_name_text(), "Corn")

    # Bag footer stays inside the phone footer across all 3 locales.
    var footer_row := bag.phone_frame().footer_mount()
    for locale in ["en", "zh_TW", "ja"]:
        TranslationServer.set_locale(locale)
        bag.present(world._session.snapshot())
        await get_tree().process_frame
        await get_tree().process_frame
        assert_lte(
            footer_row.get_combined_minimum_size().x,
            480.0,
            "%s Bag footer fits within 480 px" % locale,
        )
    TranslationServer.set_locale("en")
    hud.close_bag()

func test_bag_slot_assignment_is_inert_on_warehouse_sheet_and_non_seeds() -> void:
    var world := _world()
    var hud := _hud(world)
    var bag := hud._bag_panel
    var row := hud.seed_slot_row()
    var state := world._session.state()
    state["bag"] = {&"turnip_seeds": 2, &"turnip": 1, &"wood": 2, &"tatami_mat": 1}
    state["warehouse"] = {&"potato_seeds": 2}
    state["seed_slots"] = [&"turnip_seeds", &"", &"", &"", &"", &"", &"", &""]
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    hud.open_bag()
    await get_tree().process_frame

    var slots_before: Array = world._session.snapshot()["seed_slots"].duplicate()
    var trigger := func(slot_index: int) -> void:
        row.slot_button(slot_index).pressed.emit()
        var ev := InputEventKey.new()
        ev.physical_keycode = KEY_1 + slot_index
        ev.pressed = true
        hud._unhandled_input(ev)

    # Non-seeds in Bag tab (crop, material, furniture).
    for non_seed in [&"turnip", &"wood", &"tatami_mat"]:
        for i in bag.stacks().size():
            if bag.stacks()[i]["item"] == non_seed:
                bag._cursor = i
                bag._update_view()
                assert_eq(bag.assignable_seed(), &"")
                trigger.call(1)
                assert_eq(world._session.snapshot()["seed_slots"], slots_before, "%s is inert" % non_seed)

    # Seed selected with send sheet open.
    for i in bag.stacks().size():
        if bag.stacks()[i]["item"] == &"turnip_seeds":
            bag._cursor = i
            bag._update_view()
    assert_eq(bag.assignable_seed(), &"turnip_seeds")
    bag.open_sheet()
    assert_true(bag.is_sheet_open())
    assert_eq(bag.assignable_seed(), &"")
    trigger.call(1)
    assert_eq(world._session.snapshot()["seed_slots"], slots_before, "open send sheet is inert")
    bag.close_sheet()

    # Warehouse tab with a seed selected.
    bag.select_tab(BagPanel.Tab.WAREHOUSE)
    assert_eq(bag.assignable_seed(), &"")
    assert_eq(bag.tile_slot_number(0), 0, "Warehouse tab hides slot numbers")
    trigger.call(1)
    assert_eq(world._session.snapshot()["seed_slots"], slots_before, "Warehouse tab is inert")
    hud.close_bag()

func test_app_badges_are_centered_on_own_tiles_and_touch_no_other_tile_in_all_locales() -> void:
    var world := _world()
    var hud := _hud(world)
    var state := world._session.state()
    state["story"] = {&"s1_chat": 1}
    state["messages_read"] = 0
    assert_true(world._session.restore_state(state))
    world._session._location = GameRules.MapId.HOUSE
    world._refresh_from_session()
    var shortcuts := _chrome(hud).get_node("Shortcuts") as Control
    for locale in ["en", "zh_TW", "ja"]:
        TranslationServer.set_locale(locale)
        world._refresh_from_session()
        await get_tree().process_frame
        await get_tree().process_frame
        var tiles: Array[Control] = []
        for child in shortcuts.get_children():
            var tile := child as Control
            if tile != null and tile.visible:
                tiles.append(tile)
        assert_eq(tiles.size(), 7, "%s shows all 7 HUD tiles inside the house" % locale)
        for tile in tiles:
            var badge := tile.find_child("KeyBadge", true, false) as Control
            var tile_rect := tile.get_global_rect()
            var badge_rect := badge.get_global_rect()
            assert_almost_eq(
                badge_rect.get_center().x, tile_rect.get_center().x, 1.5,
                "%s HUD %s badge centered horizontally" % [locale, tile.name],
            )
            assert_almost_eq(
                badge_rect.get_center().y, tile_rect.end.y, 1.5,
                "%s HUD %s badge centered on bottom edge" % [locale, tile.name],
            )
            for other in tiles:
                if other != tile:
                    assert_false(
                        badge_rect.intersects(other.get_global_rect()),
                        "%s HUD %s badge clears %s" % [locale, tile.name, other.name],
                    )
            var unread := tile.get_node_or_null("Unread") as Control
            if unread != null and unread.visible:
                var unread_rect := unread.get_global_rect()
                assert_false(
                    unread_rect.intersects(badge_rect),
                    "%s HUD %s unread clears its badge" % [locale, tile.name],
                )
                for other in tiles:
                    if other != tile:
                        assert_false(
                            unread_rect.intersects(other.get_global_rect()),
                            "%s HUD %s unread clears %s" % [locale, tile.name, other.name],
                        )

        hud.open_pause()
        await get_tree().process_frame
        await get_tree().process_frame
        var pause := _panel(hud, "PausePanel") as PausePanel
        var screen_rect := (pause.find_child("Screen", true, false) as Control).get_global_rect()
        var home_tiles: Array[Control] = []
        for node in pause.find_children("*Shortcut", "Button", true, false):
            var tile := node as Control
            if tile != null and tile.is_visible_in_tree():
                home_tiles.append(tile)
        assert_gte(home_tiles.size(), 6)
        for tile in home_tiles:
            var badge := tile.find_child("KeyBadge", true, false) as Control
            var tile_rect := tile.get_global_rect()
            var badge_rect := badge.get_global_rect()
            assert_almost_eq(
                badge_rect.get_center().x, tile_rect.end.x, 1.5,
                "%s phone %s badge centered on right edge" % [locale, tile.name],
            )
            assert_almost_eq(
                badge_rect.get_center().y, tile_rect.position.y, 1.5,
                "%s phone %s badge centered on top edge" % [locale, tile.name],
            )
            assert_true(
                screen_rect.encloses(badge_rect),
                "%s phone %s badge stays inside phone screen" % [locale, tile.name],
            )
            for other in home_tiles:
                if other != tile:
                    assert_false(
                        badge_rect.intersects(other.get_global_rect()),
                        "%s phone %s badge clears %s" % [locale, tile.name, other.name],
                    )
            var unread := tile.get_node_or_null("Unread") as Control
            if unread != null and unread.visible:
                assert_false(
                    unread.get_global_rect().intersects(badge_rect),
                    "%s phone %s unread clears its badge" % [locale, tile.name],
                )
        hud.close_pause()
    TranslationServer.set_locale("en")

func test_crowded_hud_has_no_overlapping_rects_in_all_locales() -> void:
    var world := _world()
    var hud := _hud(world)
    var chrome := _chrome(hud)
    var state := world._session.state()
    state["money"] = 99999999
    state["pending_shipment"][&"turnip"] = 3
    state["bag"] = {
        &"turnip_seeds": 99, &"potato_seeds": 12, &"pumpkin_seeds": 5, &"komatsuna_seeds": 7,
        &"eggplant_seeds": 4, &"melon_seeds": 2, &"strawberry_seeds": 9, &"sweet_potato_seeds": 8,
    }
    state["seed_slots"] = [
        &"turnip_seeds", &"potato_seeds", &"pumpkin_seeds", &"komatsuna_seeds",
        &"eggplant_seeds", &"melon_seeds", &"strawberry_seeds", &"sweet_potato_seeds",
    ]
    state["picked_slot"] = 7
    state["story"] = {&"s1_chat": 1}
    state["messages_read"] = 0
    state["tutorial"]["farm_basics"] = true
    state["tutorial"]["plant"] = true
    state["tutorial"]["water"] = true
    state["farm"][0]["tilled"] = true
    state["farm"][0]["crop"] = {
        "kind": &"turnip",
        "growth": 0,
        "dry_nights": 0,
        "watered_today": true,
    }
    assert_true(world._session.restore_state(state))
    world._session._location = GameRules.MapId.HOUSE
    world._refresh_from_session()
    var clock := chrome.get_node("ClockCard") as Control
    var stamina := chrome.get_node("Stamina") as Control
    var wallet := chrome.get_node("Wallet") as Control
    var shortcuts := chrome.get_node("Shortcuts") as Control
    var slot_row := hud.seed_slot_row()
    var picked_pill := slot_row.get_node("PickedLabel") as Control
    var tutorial := hud.get_node("HudRoot/Notices/TutorialCard") as Control
    var banner := hud.get_node("HudRoot/Notices/Banner") as Control
    for locale in ["en", "zh_TW", "ja"]:
        TranslationServer.set_locale(locale)
        world._refresh_from_session()
        chrome.show_banner("Hey. I saw you quit the work chat yesterday.")
        chrome._banner_tween.custom_step(0.5)
        await get_tree().process_frame
        await get_tree().process_frame
        assert_true(tutorial.visible, "%s tutorial visible" % locale)
        assert_true(banner.visible, "%s banner visible" % locale)
        var boxes := {
            "ClockCard": clock.get_global_rect(),
            "Stamina": stamina.get_global_rect(),
            "Wallet": wallet.get_global_rect(),
            "TutorialCard": tutorial.get_global_rect(),
            "Banner": banner.get_global_rect(),
            "SeedSlotRow": slot_row.get_global_rect(),
            "PickedLabel": picked_pill.get_global_rect(),
            "Shortcuts": shortcuts.get_global_rect(),
        }
        var names := boxes.keys()
        for i in names.size():
            for j in range(i + 1, names.size()):
                assert_false(
                    (boxes[names[i]] as Rect2).intersects(boxes[names[j]] as Rect2),
                    "%s: %s overlaps %s (%s vs %s)" % [
                        locale, names[i], names[j], boxes[names[i]], boxes[names[j]],
                    ],
                )
        assert_gte(
            tutorial.get_global_rect().position.y - wallet.get_global_rect().end.y,
            12.0,
            "%s tip sits below wallet" % locale,
        )
        assert_gte(
            banner.get_global_rect().position.y - tutorial.get_global_rect().end.y,
            8.0,
            "%s banner sits below tip" % locale,
        )
    # Dismissing the tip moves the banner up directly under the wallet.
    var dismiss := tutorial.find_child("Dismiss", true, false) as Button
    dismiss.pressed.emit()
    await get_tree().process_frame
    await get_tree().process_frame
    assert_false(tutorial.visible)
    assert_almost_eq(
        banner.get_global_rect().position.y,
        wallet.get_global_rect().end.y + 16.0,
        2.0,
        "banner moves up under wallet once tip is dismissed",
    )
    TranslationServer.set_locale("en")

func test_market_day_copy_is_explicit_about_shipped_only() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var snapshot := world._session.snapshot()
    snapshot["day"] = MARKET_DAY
    snapshot["harvested"] = {&"turnip": 2, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    hud.render(snapshot)

    hud.open_shipping()
    var shipping := _panel(hud, "ShippingPanel") as ShippingPanel
    assert_true(shipping.market_warning_visible())
    assert_true(shipping.market_warning_text().contains("Only items shipped here count"))
    hud.close_shipping()

    hud.open_sleep_confirmation()
    var sleep_panel := _panel(hud, "SleepPanel") as SleepPanel
    assert_true(sleep_panel.market_warning_visible())
    assert_true(
        sleep_panel.market_warning_text().contains(
            "Sleeping through it settles the bin"
        )
    )

func test_market_target_hint_and_before_market_day_routing() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    await _drive_to_town(world)
    await _place_target(world, TownContract.MARKET_CELL, WorldMath.Facing.UP)
    # WorldShell._process refreshes the hint after the process_frame signal
    # fires, so a single frame can still observe the pre-placement hint.
    await get_tree().process_frame
    await get_tree().process_frame
    assert_eq(hud.prompt_text(), "[E] Harvest Market")

    var before := world._session.snapshot()
    world.interact()
    assert_eq(world._session.snapshot(), before)
    assert_true(hud.toast_text().contains("last day of the month"))

func test_farm_preview_uses_green_red_reason_and_non_farm_gold() -> void:
    var world := _world()
    var hud := _hud(world)
    var cell: Vector2i = WorldContract.farm_cells()[0]

    await _place_target(world, cell)
    world._process(0.0)
    assert_eq(world.player.target_highlight.default_color, PlayerController.TARGET_VALID)
    assert_eq(hud.prompt_text(), "[Space] Till soil · 3 stamina")

    world.use_target_action()
    world._process(0.0)
    assert_eq(world.player.target_highlight.default_color, PlayerController.TARGET_VALID)
    assert_eq(hud.prompt_text(), "[Space] Plant Turnip · 1 stamina")

    await _place_target(world, WorldContract.HOUSE_DOOR_CELL, WorldMath.Facing.UP)
    world._process(0.0)
    assert_eq(world.player.target_highlight.default_color, PlayerController.TARGET_NEUTRAL)
    assert_eq(hud.prompt_text(), "[E] Go inside")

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

func test_farming_hint_copy_is_action_specific_from_structured_preview() -> void:
    var world := _world()
    var hud := _hud(world)
    var cells := WorldContract.farm_cells()

    await _place_target(world, cells[0])
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[Space] Till soil · 3 stamina")

    world.use_target_action()
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[Space] Plant Turnip · 1 stamina")

    world.use_target_action()
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[Space] Water Turnip · 2 stamina")

    _grow_mature_turnip(world, cells[1])
    await _place_target(world, cells[1])
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[Space] Harvest Turnip · 1 stamina")

## HPA-1272: a seed out of season previews its seasons and planting it
## raises the red toast; nothing is planted and the seed stays in the bag.
func test_out_of_season_seed_hints_and_toasts_its_seasons() -> void:
    var world := _world()
    if world == null:
        return
    var hud := world.hud
    var session := world._session
    var cells := WorldContract.farm_cells()
    assert_eq(session.hoe(cells[0]), GameRules.CommandCode.SOIL_TILLED)
    var state := session.state()
    state["bag"] = {&"melon_seeds": 2}
    state["seed_slots"] = [&"melon_seeds", &"", &"", &"", &"", &"", &"", &""]
    state["picked_slot"] = 0
    assert_true(session.restore_state(state))
    world._refresh_from_session()
    await _place_target(world, cells[0])
    world._process(0.0)
    assert_eq(hud.prompt_text(), "Melon grows in summer.")
    world.use_target_action()
    assert_eq(hud.toast_text(), "Melon grows in summer.")
    assert_eq(session.snapshot()["farm"][0]["crop"], null)
    assert_eq(int(session.state()["bag"][&"melon_seeds"]), 2)
    TranslationServer.set_locale("ja")
    world._process(0.0)
    assert_eq(hud.prompt_text(), "メロンは夏に育つ。")
    TranslationServer.set_locale("en")
    # A refusal that is not about the selected seed keeps the plain line.
    state = session.state()
    state["bag"] = {&"turnip_seeds": 2}
    state["seed_slots"] = [&"turnip_seeds", &"", &"", &"", &"", &"", &"", &""]
    state["picked_slot"] = 0
    assert_true(session.restore_state(state))
    world._refresh_from_session()
    hud.show_feedback(GameRules.CommandCode.OUT_OF_SEASON)
    assert_eq(hud.toast_text(), "That seed is out of season.")
    # Empty picked slot also keeps the plain line without indexing crop tables with -1.
    assert_eq(session.assign_slot(&"turnip_seeds", 0), GameRules.CommandCode.SLOT_ASSIGNED)
    world._refresh_from_session()
    hud.show_feedback(GameRules.CommandCode.OUT_OF_SEASON)
    assert_eq(hud.toast_text(), "That seed is out of season.")

func test_target_hint_explains_empty_seed_rain_and_already_watered_blocks() -> void:
    var world := _world()
    var cells := WorldContract.farm_cells()
    var hud := world.hud
    var session := world._session

    assert_eq(session.hoe(cells[0]), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(cells[0]), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(session.water(cells[0]), GameRules.CommandCode.CROP_WATERED)
    await _place_target(world, cells[0])
    world._process(0.0)
    assert_eq(world.player.target_highlight.default_color, PlayerController.TARGET_INVALID)
    assert_eq(hud.prompt_text(), "Crop is already watered.")
    assert_eq(hud.prompt_icon(), hud.action_icon(GameRules.FarmingAction.WATERING_CAN))

    _restore_weather(world, &"rainy")
    world._process(0.0)
    assert_eq(hud.prompt_text(), "Rain is watering the crops.")

    _restore_weather(world, &"sunny")
    assert_eq(session.hoe(cells[1]), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.assign_slot(&"turnip_seeds", 0), GameRules.CommandCode.SLOT_ASSIGNED)
    await _place_target(world, cells[1])
    world._process(0.0)
    assert_eq(world.player.target_highlight.default_color, PlayerController.TARGET_INVALID)
    assert_eq(hud.prompt_text(), "No selected seeds.")
    assert_eq(hud.prompt_icon(), hud.action_icon(GameRules.FarmingAction.SEEDS))

func _readiness_sparkle(world: WorldShell, cell: Vector2i) -> Sprite2D:
    var crop_root := world.farm_view.get_node(
        "FarmCrop_%d_%d" % [cell.x, cell.y],
    ) as Node2D
    return crop_root.get_node("Sprite2D/ReadinessSparkle") as Sprite2D

func _visible_readiness_cue_count(world: WorldShell) -> int:
    var count := 0
    for cell in WorldContract.farm_cells():
        if _readiness_sparkle(world, cell).visible:
            count += 1
    return count

func test_readiness_sparkle_contract_is_peak_frame_at_documented_offset() -> void:
    var world := _world()
    var sparkle := _readiness_sparkle(world, WorldContract.farm_cells()[0])
    assert_eq(FarmView.SPARKLE_CROP_OFFSET, Vector2(0, -44))
    assert_eq(sparkle.texture, preload("res://assets/sprites/polish/harvest-sparkle.png"))
    assert_eq(sparkle.hframes, 3)
    # tests/visual/hpa-458/README.md: frame 1 is the 4-point star peak.
    assert_eq(sparkle.frame, 1)
    assert_eq(sparkle.offset, FarmView.SPARKLE_CROP_OFFSET)
    # The crop sprite is half scale and linear; the 1x sparkle undoes both, so it
    # keeps its crisp 1x look and its documented -44 px hover.
    assert_eq(sparkle.scale * (sparkle.get_parent() as Sprite2D).scale, Vector2.ONE)
    assert_eq(sparkle.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
    assert_false(sparkle.visible)

func test_mature_crop_cue_targets_harvest() -> void:
    var world := _world()
    var cells := WorldContract.farm_cells()
    _grow_mature_turnip(world, cells[0])
    var sparkle := _readiness_sparkle(world, cells[0])
    assert_false(sparkle.visible)

    await _place_target(world, cells[0])
    world._process(0.0)
    assert_eq(world.player.target_highlight.default_color, PlayerController.TARGET_VALID)
    assert_eq(world.hud.prompt_text(), "[Space] Harvest Turnip · 1 stamina")
    assert_eq(world.hud.prompt_icon(), world.hud.action_icon(GameRules.FarmingAction.HANDS))
    assert_true(sparkle.visible)
    assert_eq(_visible_readiness_cue_count(world), 1)

    await _place_target(world, cells[1])
    world._process(0.0)
    assert_false(sparkle.visible)
    assert_eq(_visible_readiness_cue_count(world), 0)

func test_blocking_modal_clears_mature_readiness_cue() -> void:
    var world := _world()
    var cells := WorldContract.farm_cells()
    _grow_mature_turnip(world, cells[0])
    await _place_target(world, cells[0])
    world._process(0.0)
    assert_true(_readiness_sparkle(world, cells[0]).visible)

    world.hud.open_bag()
    world._process(0.0)
    assert_eq(_visible_readiness_cue_count(world), 0)
    assert_eq(world.hud.prompt_text(), "")

func test_blocking_intro_never_advertises_farm_action() -> void:
    var world := _locked_world()
    var hud := _hud(world)
    await _place_target(world, WorldContract.farm_cells()[0])
    world._process(0.0)
    assert_eq(world.player.target_highlight.default_color, PlayerController.TARGET_NEUTRAL)
    assert_eq(hud.prompt_text(), "")

func _farm_effects(world: WorldShell) -> Node2D:
    return (world._map as FarmMap).effects as Node2D

func _await_effects_settled() -> void:
    # Longest cell-FX chain (soil strip ~0.43 s) stays under 0.6 s.
    await get_tree().create_timer(1.0).timeout

func _fx_name(prefix: String, cell: Vector2i) -> String:
    return "%s_%d_%d" % [prefix, cell.x, cell.y]

func test_successful_till_spawns_transient_soil_effects() -> void:
    var world := _world()
    var effects := _farm_effects(world)
    assert_not_null(effects, "FarmActionEffects exists under FarmMap")
    if effects == null:
        return
    var cell: Vector2i = WorldContract.farm_cells()[0]
    await _place_target(world, cell, WorldMath.Facing.RIGHT)
    world.use_target_action()
    # Observe the real transient nodes immediately after dispatch.
    var impact := effects.get_node_or_null(_fx_name("SoilFx", cell)) as Sprite2D
    assert_not_null(impact, "cell-centered soil impact spawns at the captured cell")
    if impact != null:
        assert_eq(impact.texture.resource_path, "res://assets/sprites/polish/soil-impact.png")
        assert_eq(impact.position, WorldMath.grid_to_world(Vector2(cell) + Vector2(0.5, 0.5)))
        assert_eq(impact.frame, 0)
        assert_eq(impact.scale, Vector2(2, 2))
    await _await_effects_settled()
    assert_null(effects.get_node_or_null(_fx_name("SoilFx", cell)), "cell effect frees")

func test_plant_and_water_spawn_their_distinct_cell_effects() -> void:
    var world := _world()
    var effects := _farm_effects(world)
    assert_not_null(effects)
    if effects == null:
        return
    var cell: Vector2i = WorldContract.farm_cells()[0]
    await _place_target(world, cell)
    world.use_target_action()
    await _await_effects_settled()
    world.use_target_action()
    var seed_fx := effects.get_node_or_null(_fx_name("SeedFx", cell)) as Sprite2D
    assert_not_null(seed_fx, "plant spawns the seed drop at the captured cell")
    if seed_fx != null:
        assert_eq(seed_fx.texture.resource_path, "res://assets/sprites/polish/planting-seed.png")
    await _await_effects_settled()
    assert_null(effects.get_node_or_null(_fx_name("SeedFx", cell)))

    await _place_target(world, cell, WorldMath.Facing.RIGHT)
    world.use_target_action()
    var splash := effects.get_node_or_null(_fx_name("SplashFx", cell)) as Sprite2D
    assert_not_null(splash, "water spawns the splash at the captured cell")
    if splash != null:
        assert_eq(splash.texture.resource_path, "res://assets/sprites/polish/water-splash.png")
        assert_eq(splash.frame, 0)
        assert_eq(splash.scale, Vector2(2, 2))
    await _await_effects_settled()
    assert_null(effects.get_node_or_null(_fx_name("SplashFx", cell)))

func test_harvest_effect_keeps_premutation_crop_kind_under_entities() -> void:
    var world := _world()
    var effects := _farm_effects(world)
    assert_not_null(effects)
    if effects == null:
        return
    var cells: Array = WorldContract.farm_cells()
    var cell: Vector2i = cells[1]
    var index := cells.find(cell)
    _grow_mature_turnip(world, cell)
    assert_eq(world._session.preview_target_action(cell)["crop"], GameRules.CropKind.TURNIP)
    var rest_children := world.farm_view.get_child_count()
    await _place_target(world, cell)
    world.use_target_action()
    assert_null(world._session.snapshot()["farm"][index]["crop"], "session refresh removed the crop")
    var pop := world.farm_view.get_node_or_null(_fx_name("HarvestPop", cell)) as Node2D
    assert_not_null(pop, "harvest pop stays under the Entities Y-sort owner")
    if pop != null:
        assert_eq(pop.position, WorldMath.grid_to_world(Vector2(cell) + Vector2(0.5, 0.5)))
        var crop := pop.get_node("Sprite2D") as Sprite2D
        assert_eq(crop.texture.resource_path, "res://assets/sprites/world-v2/crops.png")
        assert_eq(crop.frame, GameRules.CropKind.TURNIP * 4 + 3, "mature turnip frame")
        assert_eq(crop.offset, FarmView.CROP_OFFSET)
        assert_eq(crop.scale, Vector2.ONE * WorldContract.PROP_ART_SCALE)
        var sparkle := crop.get_node("Sparkle") as Sprite2D
        assert_eq(sparkle.scale * crop.scale, Vector2.ONE, "sparkle stays 1x under the half-scale crop")
        assert_eq(sparkle.texture.resource_path, "res://assets/sprites/polish/harvest-sparkle.png")
        assert_eq(sparkle.offset, FarmView.SPARKLE_CROP_OFFSET)
        assert_not_null(pop.get_node_or_null("PlusOne"))
    await _await_effects_settled()
    assert_null(world.farm_view.get_node_or_null(_fx_name("HarvestPop", cell)), "pop frees")
    assert_eq(world.farm_view.get_child_count(), rest_children, "rest-state Entities list restored")

func test_blocked_farming_commands_spawn_no_effects() -> void:
    var world := _world()
    var effects := _farm_effects(world)
    assert_not_null(effects)
    if effects == null:
        return
    var cell: Vector2i = WorldContract.farm_cells()[0]
    await _place_target(world, cell)
    world.use_target_action()
    await _await_effects_settled()
    assert_eq(effects.get_child_count(), 0)

    world.use_target_action()
    await _await_effects_settled()
    assert_eq(effects.get_child_count(), 0)
    world.use_target_action()
    await _await_effects_settled()
    assert_eq(world._session.preview_target_action(cell)["code"], GameRules.CommandCode.ALREADY_WATERED)
    world.use_target_action()
    assert_eq(effects.get_child_count(), 0, "blocked watering spawns no effect")

    await _place_target(world, INERT_CELL, WorldMath.Facing.UP)
    world.use_target_action()
    assert_eq(effects.get_child_count(), 0, "non-farm target spawns no effect")

func test_farming_success_codes_resolve_to_four_distinct_streams() -> void:
    var world := _world()
    var hud := world.hud
    var hoe := hud._sfx_for_code(GameRules.CommandCode.SOIL_TILLED)
    var plant := hud._sfx_for_code(GameRules.CommandCode.CROP_PLANTED)
    var water := hud._sfx_for_code(GameRules.CommandCode.CROP_WATERED)
    var harvest := hud._sfx_for_code(GameRules.CommandCode.CROP_HARVESTED)
    for stream: AudioStream in [hoe, plant, water, harvest]:
        assert_not_null(stream)
    assert_ne(hoe, plant)
    assert_ne(hoe, water)
    assert_ne(hoe, harvest)
    assert_ne(plant, water)
    assert_ne(plant, harvest)
    assert_ne(water, harvest)
    assert_eq(
        hud._sfx_for_code(GameRules.CommandCode.SEED_SELECTED),
        GameHud.ACTION_SFX,
        "seed cycling keeps the selection cue",
    )
    assert_eq(
        hud._sfx_for_code(GameRules.CommandCode.TRAVELLED),
        GameHud.ACTION_SFX,
        "a successful drive keeps the action cue",
    )
    assert_eq(
        hud.feedback_text(GameRules.CommandCode.TRAVELLED),
        "",
        "a successful drive shows no refusal toast",
    )
    assert_eq(
        hud._sfx_for_code(GameRules.CommandCode.ALREADY_TILLED),
        hud._sfx_for_code(GameRules.CommandCode.INSUFFICIENT_STAMINA),
        "failures keep the shared cancel cue",
    )

func test_workbench_bag_house_door_and_no_room_codes_play_their_own_sounds() -> void:
    var hud := _world().hud
    var expected := {
        GameRules.CommandCode.ITEM_CRAFTED: "craft-done",
        GameRules.CommandCode.FURNITURE_PLACED: "furniture-place",
        GameRules.CommandCode.FURNITURE_PICKED_UP: "furniture-pickup",
        GameRules.CommandCode.ITEMS_STORED: "warehouse-send",
        GameRules.CommandCode.ITEMS_TAKEN: "warehouse-send",
        GameRules.CommandCode.DOOR_USED: "door",
        GameRules.CommandCode.BAG_FULL: "bag-full",
        GameRules.CommandCode.STORAGE_FULL: "bag-full",
        GameRules.CommandCode.WAREHOUSE_FULL: "bag-full",
    }
    for code: GameRules.CommandCode in expected:
        assert_eq(
            hud._sfx_for_code(code).resource_path,
            "res://assets/audio/%s.wav" % expected[code],
            "code %d" % code,
        )
    # A gathering hit is silent here: its sound follows the spot kind.
    assert_null(hud._sfx_for_code(GameRules.CommandCode.MATERIAL_GATHERED))
    # No room is still a refusal: it keeps its red toast under the new sound.
    for code in [
        GameRules.CommandCode.BAG_FULL,
        GameRules.CommandCode.STORAGE_FULL,
        GameRules.CommandCode.WAREHOUSE_FULL,
    ]:
        hud.show_feedback(code)
        assert_ne(hud.toast_text(), "", "code %d" % code)
    assert_eq(hud._sfx_for_code(GameRules.CommandCode.SOIL_TILLED), GameHud.FARM_HOE_SFX)

func _open_dialogue(world: WorldShell, villager_id: int) -> void:
    if world._session.snapshot()["location"] != GameRules.MapId.TOWN:
        await _drive_to_town(world)
    var cell := TownContract.villager_cell(villager_id)
    await _place_target(world, cell, WorldMath.Facing.UP)
    assert_eq(world.player.current_target_cell(), cell)
    world.interact()
    assert_true(_panel(world.hud, "DialoguePanel").visible)

func test_villager_interaction_opens_dialogue_and_gates_world_input() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var june := VillagerRules.VillagerId.RESIDENT
    await _open_dialogue(world, june)

    var panel := _panel(hud, "DialoguePanel") as DialoguePanel
    assert_true(panel.visible)
    assert_false(world._world_input_enabled)
    assert_eq(String(panel.call("villager_name_text")), "Hana")

    var before := world._session.snapshot()
    var key2 := InputEventKey.new()
    key2.physical_keycode = KEY_2
    key2.pressed = true
    hud._unhandled_input(key2)
    hud.pick_slot_requested.emit(1)
    world.use_target_action()
    world.interact()
    assert_eq(world._session.snapshot(), before)

    hud.close_dialogue()
    assert_true(world._world_input_enabled)
    assert_null(get_viewport().gui_get_focus_owner())

func test_town_villager_e_opens_dialogue_and_gift_chip_updates_session() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var june := VillagerRules.VillagerId.RESIDENT
    var seeded: Array[int] = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    BagFixture.set_harvested(world._session, seeded)

    await _drive_to_town(world)
    await _place_target(
        world,
        TownContract.villager_cell(june),
        WorldMath.Facing.UP,
    )
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[E] %s" % VillagerRules.display_name(june))

    world.interact()
    var panel := _panel(hud, "DialoguePanel") as DialoguePanel
    assert_true(panel.visible)
    assert_false(world._world_input_enabled)
    assert_eq(String(panel.call("villager_name_text")), "Hana")
    assert_eq(
        int(world._session.snapshot()["relationships"][&"resident"]["points"]),
        1,
    )

    var give_turnip := panel.call("gift_chip", 0) as Button
    give_turnip.pressed.emit()
    assert_eq(world._session.snapshot()["harvested"][&"turnip"], 0)
    assert_eq(
        int(world._session.snapshot()["relationships"][&"resident"]["points"]),
        6,
    )
    assert_true(String(panel.call("feedback_text")).contains("Favourite gift"))
    hud.close_dialogue()

func test_dialogue_ui_cancel_closes_and_releases_focus() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var june := VillagerRules.VillagerId.RESIDENT
    await _open_dialogue(world, june)

    var panel := _panel(hud, "DialoguePanel") as DialoguePanel
    var close_button := panel.call("close_control") as Button
    assert_not_null(close_button)
    close_button.grab_focus()
    assert_eq(get_viewport().gui_get_focus_owner(), close_button)

    var cancel := InputEventAction.new()
    cancel.action = &"ui_cancel"
    cancel.pressed = true
    get_viewport().push_input(cancel)
    await get_tree().process_frame

    assert_false(panel.visible)
    assert_true(world._world_input_enabled)
    assert_null(get_viewport().gui_get_focus_owner())

func test_close_friend_dialogue_uses_native_focus_and_cancel_progression() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var june := VillagerRules.VillagerId.RESIDENT
    var snapshot := world._session.snapshot()
    var relationships: Dictionary = snapshot["relationships"]
    var june_relationship: Dictionary = relationships[&"resident"]
    june_relationship["points"] = 18
    june_relationship["level"] = VillagerRules.relationship_key(VillagerRules.RelationshipLevel.CLOSE_FRIEND)
    relationships[&"resident"] = june_relationship
    snapshot["relationships"] = relationships
    var lines: Array[String] = VillagerRules.close_friend_dialogue_lines(june)
    var result := {
        "code": GameRules.CommandCode.VILLAGER_TALKED,
        "lines": lines,
        "points_gained": 0,
        "gift_reaction": &"",
        "close_friend_sequence": true,
    }

    hud.open_dialogue(june, result, snapshot)
    var panel := _panel(hud, "DialoguePanel") as DialoguePanel
    var continue_button := panel.call("continue_control") as Button
    var close_button := panel.call("close_control") as Button
    assert_not_null(continue_button)
    assert_not_null(close_button)
    assert_eq(get_viewport().gui_get_focus_owner(), continue_button)
    assert_eq(String(panel.call("current_line_text")), "“%s”" % lines[0])

    var cancel := InputEventAction.new()
    cancel.action = &"ui_cancel"
    cancel.pressed = true
    get_viewport().push_input(cancel)
    await get_tree().process_frame
    assert_true(panel.visible)
    assert_eq(String(panel.call("current_line_text")), "“%s”" % lines[0])

    var accept_press := InputEventAction.new()
    accept_press.action = &"ui_accept"
    accept_press.pressed = true
    get_viewport().push_input(accept_press)
    var accept_release := InputEventAction.new()
    accept_release.action = &"ui_accept"
    accept_release.pressed = false
    get_viewport().push_input(accept_release)
    await get_tree().process_frame
    assert_eq(String(panel.call("current_line_text")), "“%s”" % lines[1])
    assert_eq(panel._line_index, 1)

    close_button.pressed.emit()
    assert_false(panel.visible)
    assert_null(get_viewport().gui_get_focus_owner())

func test_close_friend_line_one_cannot_be_closed_or_gifted_early() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var june := VillagerRules.VillagerId.RESIDENT
    var seeded: Array[int] = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    BagFixture.set_harvested(world._session, seeded)
    var snapshot := world._session.snapshot()
    var lines: Array[String] = VillagerRules.close_friend_dialogue_lines(june)
    var result := {
        "code": GameRules.CommandCode.VILLAGER_TALKED,
        "lines": lines,
        "points_gained": 0,
        "gift_reaction": &"",
        "close_friend_sequence": true,
    }

    hud.open_dialogue(june, result, snapshot)
    var panel := _panel(hud, "DialoguePanel") as DialoguePanel
    var continue_button := panel.call("continue_control") as Button
    var close_button := panel.call("close_control") as Button
    assert_false(close_button.visible)
    assert_eq(_visible_gift_count(panel), 0)

    var tab := InputEventAction.new()
    tab.action = &"ui_focus_next"
    tab.pressed = true
    get_viewport().push_input(tab)
    await get_tree().process_frame
    assert_eq(get_viewport().gui_get_focus_owner(), continue_button)

    var accept_press := InputEventAction.new()
    accept_press.action = &"ui_accept"
    accept_press.pressed = true
    get_viewport().push_input(accept_press)
    var accept_release := InputEventAction.new()
    accept_release.action = &"ui_accept"
    accept_release.pressed = false
    get_viewport().push_input(accept_release)
    await get_tree().process_frame

    assert_eq(panel._line_index, 1)
    assert_true(close_button.visible)
    hud.close_dialogue()

func test_gift_button_round_trips_through_session_and_updates_open_panel() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var june := VillagerRules.VillagerId.RESIDENT
    var seeded: Array[int] = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    BagFixture.set_harvested(world._session, seeded)
    assert_eq(world._session.snapshot()["harvested"][&"turnip"], 1)

    await _open_dialogue(world, june)
    var panel := _panel(hud, "DialoguePanel") as DialoguePanel
    assert_eq(_visible_gift_count(panel), 1)
    var give_turnip := panel.call("gift_chip", 0) as Button
    assert_eq(String(panel.call("gift_chip_value_text", 0)), "+5 ♥")

    give_turnip.pressed.emit()

    assert_eq(world._session.snapshot()["harvested"][&"turnip"], 0)
    assert_eq(world._session.snapshot()["relationships"][&"resident"]["points"], 6)
    assert_eq(
        String(panel.call("current_line_text")),
        "“%s”" % VillagerRules.gift_line(june, GameRules.CropKind.TURNIP),
    )
    assert_true(String(panel.call("feedback_text")).contains("Favourite gift"))
    assert_eq(_visible_gift_count(panel), 0)

func test_gift_number_key_gives_the_numbered_chip() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var june := VillagerRules.VillagerId.RESIDENT
    var seeded: Array[int] = [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    BagFixture.set_harvested(world._session, seeded)

    await _open_dialogue(world, june)
    var panel := _panel(hud, "DialoguePanel") as DialoguePanel
    assert_eq(int(world._session.snapshot()["harvested"][&"potato"]), 1)
    var points_before := int(
        world._session.snapshot()["relationships"][&"resident"]["points"]
    )

    await _press_physical_key(KEY_3)
    assert_eq(int(world._session.snapshot()["harvested"][&"potato"]), 1)
    assert_eq(
        int(world._session.snapshot()["relationships"][&"resident"]["points"]),
        points_before,
    )

    await _press_physical_key(KEY_2)
    assert_eq(int(world._session.snapshot()["harvested"][&"potato"]), 0)
    assert_eq(
        String(panel.call("current_line_text")),
        "“%s”" % VillagerRules.gift_line(june, GameRules.CropKind.POTATO),
    )
    assert_eq(
        int(world._session.snapshot()["relationships"][&"resident"]["points"]),
        points_before + VillagerRules.gift_points(june, GameRules.CropKind.POTATO),
    )
    hud.close_dialogue()

func test_gift_number_key_ignores_modified_digit_chords() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var june := VillagerRules.VillagerId.RESIDENT
    var seeded: Array[int] = [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    BagFixture.set_harvested(world._session, seeded)

    await _open_dialogue(world, june)
    var panel := _panel(hud, "DialoguePanel") as DialoguePanel
    assert_eq(_visible_gift_count(panel), 3)
    var points_before := int(
        world._session.snapshot()["relationships"][&"resident"]["points"]
    )

    for chord in [
        [true, false, false, false],
        [false, true, false, false],
        [false, false, true, false],
        [false, false, false, true],
    ]:
        for digit in [KEY_1, KEY_2, KEY_3]:
            await _press_physical_key(
                digit, chord[0], chord[1], chord[2], chord[3]
            )

    var snapshot := world._session.snapshot()
    assert_eq(int(snapshot["harvested"][&"turnip"]), 1)
    assert_eq(int(snapshot["harvested"][&"potato"]), 1)
    assert_eq(int(snapshot["harvested"][&"pumpkin"]), 1)
    assert_eq(
        int(snapshot["relationships"][&"resident"]["points"]),
        points_before,
    )
    assert_false(bool(snapshot["relationships"][&"resident"]["gifted_today"]))

    await _press_physical_key(KEY_2)
    snapshot = world._session.snapshot()
    assert_eq(int(snapshot["harvested"][&"potato"]), 0)
    assert_eq(
        int(snapshot["relationships"][&"resident"]["points"]),
        points_before
            + VillagerRules.gift_points(june, GameRules.CropKind.POTATO),
    )
    assert_true(bool(snapshot["relationships"][&"resident"]["gifted_today"]))
    hud.close_dialogue()

func test_dialogue_number_keys_pick_gifts_and_never_seed_slots() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    _give_seeds(world, {
        &"potato": 1, &"pumpkin": 1, &"komatsuna": 1, &"eggplant": 1,
        &"melon": 1, &"strawberry": 1, &"tomato": 1,
    })
    assert_eq(world._session.snapshot()["picked_slot"], 0)
    var seeded: Array[int] = [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    BagFixture.set_harvested(world._session, seeded)
    var june := VillagerRules.VillagerId.RESIDENT
    await _open_dialogue(world, june)
    await _press_physical_key(KEY_8)
    assert_eq(world._session.snapshot()["picked_slot"], 0, "out-of-range gift key never picks slot 8")
    await _press_physical_key(KEY_2)
    assert_eq(int(world._session.snapshot()["harvested"][&"potato"]), 0, "key 2 gifts the second crop")
    assert_eq(world._session.snapshot()["picked_slot"], 0, "key 2 never picks slot 2 while Dialogue is open")
    hud.close_dialogue()


func _visible_gift_count(dialogue: DialoguePanel) -> int:
    var count := 0
    for kind in range(GameRules.CropKind.size()):
        var button := dialogue.call("gift_chip", kind) as Button
        if button != null and button.visible and not button.disabled:
            count += 1
    return count

func test_all_villagers_route_through_same_dialogue_path() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var day_one_lines := [
        "Seeds on the left, prices on the tags. I do not haggle.",
        "Water first, plan later. Soil does not read spreadsheets.",
        "I left Tokyo too. I never ask why people come out here.",
    ]
    for id in range(VillagerRules.VillagerId.size()):
        await _open_dialogue(world, id)
        var panel := _panel(hud, "DialoguePanel") as DialoguePanel
        assert_true(panel.visible)
        assert_eq(String(panel.call("villager_name_text")), VillagerRules.display_name(id))
        assert_eq(String(panel.call("role_text")), VillagerRules.role_label(id).to_upper())
        assert_eq(
            String(panel.call("current_line_text")),
            "“%s”" % day_one_lines[id],
        )
        hud.close_dialogue()
        assert_true(world._world_input_enabled)
        assert_null(get_viewport().gui_get_focus_owner())

func test_dialogue_portrait_matches_each_villager() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var expected_paths := [
        "res://assets/ui/portraits/sato.png",
        "res://assets/ui/portraits/gen.png",
        "res://assets/ui/portraits/hana.png",
    ]
    var result := {
        "code": GameRules.CommandCode.VILLAGER_TALKED,
        "lines": ["A line for the portrait regression."],
        "points_gained": 0,
        "gift_reaction": &"",
        "close_friend_sequence": false,
    }
    for id in range(VillagerRules.VillagerId.size()):
        hud.open_dialogue(id, result, world._session.snapshot())
        var panel := _panel(hud, "DialoguePanel") as DialoguePanel
        assert_eq(
            (panel.call("portrait_texture") as Texture2D).resource_path,
            expected_paths[id],
        )
        hud.close_dialogue()

func test_sleep_market_warning_only_shows_on_a_market_day() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var sleep := _panel(hud, "SleepPanel") as SleepPanel
    var snapshot := world._session.snapshot()
    for day in [1, 30, 32]:
        snapshot["day"] = day
        hud.render(snapshot)
        assert_false(sleep.market_warning_visible(), "day %d is no market day" % day)
    for day in [MARKET_DAY, 61, 365]:
        snapshot["day"] = day
        hud.render(snapshot)
        assert_true(sleep.market_warning_visible(), "day %d closes its month" % day)
    assert_eq(
        sleep.market_warning_text(),
        "Harvest Market day. Sleeping through it settles the bin and shows this month's report.",
    )

func _press_escape() -> void:
    var pressed := InputEventAction.new()
    pressed.action = &"ui_cancel"
    pressed.pressed = true
    Input.parse_input_event(pressed)
    await get_tree().process_frame

    var released := InputEventAction.new()
    released.action = &"ui_cancel"
    released.pressed = false
    Input.parse_input_event(released)
    await get_tree().process_frame

func test_escape_skips_blocking_intro_without_opening_help() -> void:
    var world := _locked_world()
    var hud := _hud(world)
    var overlay := hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    assert_true(overlay.is_opening_visible())

    await _press_escape()

    assert_false(overlay.is_opening_visible())
    assert_false(_panel(hud, "PausePanel").visible)
    assert_true(world._world_input_enabled)

func test_esc_partial_and_full_prologue_leave_the_same_day_one_snapshot() -> void:
    var esc_world := _locked_world()
    await _press_escape()
    var partial_world := _locked_world()
    for _line in 3:
        await _press_panel_action(&"ui_accept")
    await _press_escape()
    var full_world := _locked_world()
    var full_overlay := full_world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    for _press_index in full_overlay.page_count():
        await _press_panel_action(&"ui_accept")
    var worlds: Array[WorldShell] = [esc_world, partial_world, full_world]
    var snapshots: Array[Dictionary] = []
    for world in worlds:
        var hud := _hud(world)
        var overlay := hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
        assert_false(overlay.is_opening_visible())
        assert_false(_panel(hud, "PausePanel").visible)
        assert_true(world._world_input_enabled)
        snapshots.append(world._session.snapshot())
    assert_eq(snapshots[0], snapshots[2], "Esc on page 1 leaves the same session as a full playthrough")
    assert_eq(snapshots[1], snapshots[2], "Esc mid-prologue leaves the same session as a full playthrough")
    await _press_panel_action(&"ui_accept")
    assert_eq(full_world._session.snapshot(), snapshots[2], "an extra Enter after completion changes nothing")


func test_esc_mid_typing_and_mid_fade_leave_the_same_day_one_snapshot() -> void:
    var full_world := _locked_world()
    var full_overlay := full_world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    for _press_index in full_overlay.page_count():
        await _press_panel_action(&"ui_accept")
    var expected: Dictionary = full_world._session.snapshot()

    var typing_world := _spawn_world(false, null, true)
    var typing_overlay := typing_world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    await get_tree().process_frame
    assert_false(typing_overlay.is_line_revealed(), "page 1 is still typing")
    await _press_escape()

    var fade_world := _locked_world()
    var fade_overlay := fade_world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    var first_scene_lines := (ContentRules.PROLOGUE_SCENES[0]["lines"] as Array).size()
    for _press_index in first_scene_lines - 1:
        await _press_panel_action(&"ui_accept")
    fade_overlay.animate = true
    await _press_panel_action(&"ui_accept")
    assert_true(fade_overlay.is_changing_scene(), "the scene is fading through black")
    await _press_escape()

    for world in [typing_world, fade_world]:
        var hud := _hud(world)
        var overlay := hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
        assert_false(overlay.is_opening_visible())
        assert_false(overlay.is_changing_scene())
        assert_false(_panel(hud, "PausePanel").visible)
        assert_true(world._world_input_enabled)
        assert_false(hud.has_blocking_modal())
        assert_eq(world._session.snapshot(), expected, "Esc mid-motion leaves the same session as a full playthrough")
    await get_tree().create_timer(OnboardingOverlay.FADE_OUT_SECONDS + 0.3).timeout
    assert_false(fade_overlay.is_opening_visible(), "the stopped fade never reopens the prologue")
    assert_eq(fade_world._session.snapshot(), expected)


func test_escape_on_the_final_prologue_page_starts_day_one_without_opening_pause() -> void:
    var world := _locked_world()
    var hud := _hud(world)
    var overlay := hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    for _press_index in overlay.page_count() - 1:
        await _press_panel_action(&"ui_accept")
    assert_eq(overlay.current_page()["page_number"], overlay.page_count())
    await _press_escape()
    assert_false(overlay.is_opening_visible())
    assert_false(_panel(hud, "PausePanel").visible, "Esc on page 58 does not open Pause")
    assert_true(world._world_input_enabled)
    assert_true(world._session.state()["intro_acknowledged"])


func test_completed_and_skipped_prologues_both_start_day_one_at_six_with_150_gold() -> void:
    var skipped := _locked_world()
    await _press_escape()
    var completed := _locked_world()
    var overlay := completed.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    for _press_index in overlay.page_count():
        await _press_panel_action(&"ui_accept")
    var fresh_tutorial: Dictionary = GameSession.new().snapshot()["tutorial"]
    var worlds: Array[WorldShell] = [skipped, completed]
    for world in worlds:
        var snapshot: Dictionary = world._session.snapshot()
        assert_eq(snapshot["day"], 1)
        assert_eq(snapshot["time_minutes"], GameRules.DAY_START_MINUTES, "06:00")
        assert_eq(snapshot["money"], GameRules.STARTING_MONEY)
        assert_eq(int(snapshot["seeds"][&"turnip"]), 3, "three Turnip seeds")
        assert_eq(snapshot["tutorial"], fresh_tutorial, "tutorial completion is unchanged")
        assert_true(snapshot["intro_acknowledged"])


func test_escape_toggles_code_built_help_and_world_gate() -> void:
    var world := _world()
    var hud := _hud(world)
    var help := _panel(hud, "PausePanel")

    await _press_escape()
    assert_true(help.visible)
    var visible_primary_count := 0
    for panel in hud._primary_modals:
        if panel.visible:
            visible_primary_count += 1
    assert_eq(visible_primary_count, 1)
    assert_false(world._world_input_enabled)

    await _press_escape()
    assert_false(help.visible)
    assert_true(world._world_input_enabled)

func test_pause_settings_nesting_keeps_world_gated_until_pause_closes() -> void:
    var world := _settings_world()
    var hud := _hud(world)
    var pause := _panel(hud, "PausePanel")
    var settings := _panel(hud, "SettingsPanel")
    var gate_samples: Array[bool] = []
    hud.modal_state_changed.connect(func() -> void:
        gate_samples.append(world._world_input_enabled)
    )

    await _press_escape()
    assert_true(pause.visible)
    assert_false(settings.visible)
    assert_false(world._world_input_enabled)
    await _press_physical_key(KEY_ENTER)
    assert_true(pause.visible)
    assert_false(settings.visible)
    assert_false(world._world_input_enabled)

    gate_samples.clear()
    await _press_panel_action(&"open_settings")
    assert_false(pause.visible)
    assert_true(settings.visible)
    assert_false(world._world_input_enabled)
    assert_eq(gate_samples, [false])

    gate_samples.clear()
    await _press_escape()
    assert_true(pause.visible)
    assert_false(settings.visible)
    assert_false(world._world_input_enabled)
    assert_eq(gate_samples, [false])

    await _press_escape()
    assert_false(pause.visible)
    assert_false(settings.visible)
    assert_true(world._world_input_enabled)

func test_open_settings_is_only_available_from_pause() -> void:
    var world := _settings_world()
    var hud := _hud(world)
    var settings := _panel(hud, "SettingsPanel")
    hud.open_shop()
    await _press_panel_action(&"open_settings")
    assert_false(settings.visible)
    hud.close_shop()
    await _press_escape()
    await _press_panel_action(&"open_settings")
    assert_true(settings.visible)

func test_pause_app_shortcut_opens_bag_and_returns_to_world_not_pause() -> void:
    var world := _world()
    var hud := _hud(world)
    var pause := _panel(hud, "PausePanel")
    var bag := _panel(hud, "BagPanel")

    await _press_escape()
    assert_true(pause.visible)
    await _press_panel_action(&"toggle_bag")
    assert_false(pause.visible)
    assert_true(bag.visible)
    assert_false(world._world_input_enabled)
    var visible_primary_count := 0
    for panel in hud._primary_modals:
        if panel.visible:
            visible_primary_count += 1
    assert_eq(visible_primary_count, 1)

    await _press_panel_action(&"toggle_bag")
    assert_false(bag.visible)
    assert_false(pause.visible, "the app closes to the world, not back to Pause")
    assert_true(world._world_input_enabled)

func test_pause_almanac_calendar_and_kumo_mart_shortcuts_open_apps() -> void:
    var world := _world()
    var hud := _hud(world)
    for entry in [
        {"action": &"toggle_almanac", "panel": "AlmanacPanel"},
        {"action": &"toggle_calendar", "panel": "CalendarPanel"},
        {"action": &"toggle_kumo_mart", "panel": "KumoMartPanel"},
        {"action": &"toggle_messages", "panel": "MessagesPanel"},
    ]:
        await _press_escape()
        assert_true(_panel(hud, "PausePanel").visible)
        await _press_panel_action(entry["action"])
        assert_false(_panel(hud, "PausePanel").visible)
        assert_true(_panel(hud, entry["panel"]).visible)
        assert_false(world._world_input_enabled)
        await _press_panel_action(entry["action"])
        assert_false(_panel(hud, entry["panel"]).visible)
        assert_false(_panel(hud, "PausePanel").visible)
        assert_true(world._world_input_enabled)

func test_pause_app_tiles_open_their_apps() -> void:
    var world := _settings_world()
    var hud := _hud(world)
    var pause := _panel(hud, "PausePanel")

    await _press_escape()
    assert_true(pause.visible)
    var bag_tile := pause.find_child("BagShortcut", true, false) as Control
    assert_not_null(bag_tile)
    await _click_control(bag_tile)
    assert_false(pause.visible)
    assert_true(_panel(hud, "BagPanel").visible)
    assert_false(world._world_input_enabled)
    hud.close_bag()

    await _press_escape()
    assert_true(pause.visible)
    var settings_tile := pause.find_child("SettingsShortcut", true, false) as Control
    assert_not_null(settings_tile)
    await _click_control(settings_tile)
    assert_false(pause.visible)
    assert_true(_panel(hud, "SettingsPanel").visible)
    await _press_escape()
    assert_true(pause.visible)
    assert_false(_panel(hud, "SettingsPanel").visible)

    # HPA-1113: the Controls tile opens the Controls view; Back returns to the
    # home grid and Resume then emits/closes the phone.
    var pause_panel := pause as PausePanel
    var controls_tile := pause.find_child("ControlsShortcut", true, false) as Control
    assert_not_null(controls_tile)
    await _click_control(controls_tile)
    assert_true(pause_panel.is_showing_controls(), "ControlsShortcut opens the Controls view")
    assert_true(hud.has_blocking_modal(), "Controls still gates the world")
    assert_false(world._world_input_enabled)
    var resumes := [0]
    pause_panel.resume_requested.connect(func() -> void: resumes[0] += 1)
    var resume := pause.find_child("Resume", true, false) as Control
    assert_not_null(resume)
    await _click_control(resume)
    assert_true(pause.visible, "Back stays on the phone")
    assert_false(pause_panel.is_showing_controls(), "Back returns to the home grid")
    await _click_control(resume)
    assert_eq(resumes[0], 1, "Resume emits resume_requested")
    assert_false(pause.visible, "Resume closes Pause")
    assert_true(world._world_input_enabled)

func test_pause_tile_click_cancelled_when_released_outside() -> void:
    var world := _world()
    var hud := _hud(world)
    var pause := _panel(hud, "PausePanel")
    var bag := _panel(hud, "BagPanel")

    await _press_escape()
    assert_true(pause.visible)
    var bag_tile := pause.find_child("BagShortcut", true, false) as Control
    var calendar_tile := pause.find_child("CalendarShortcut", true, false) as Control
    assert_not_null(bag_tile)
    assert_not_null(calendar_tile)

    await _press_and_release_outside(bag_tile)
    assert_true(pause.visible)
    assert_false(bag.visible)
    await _press_and_release_outside(calendar_tile)
    assert_true(pause.visible)
    assert_false(_panel(hud, "CalendarPanel").visible)

    await _click_control(calendar_tile)
    assert_false(pause.visible)
    assert_true(_panel(hud, "CalendarPanel").visible)
    hud.close_calendar()

func test_pause_resume_click_cancelled_when_released_outside() -> void:
    var world := _world()
    var hud := _hud(world)
    var pause := _panel(hud, "PausePanel")

    await _press_escape()
    assert_true(pause.visible)
    var resume := pause.find_child("Resume", true, false) as Control
    assert_not_null(resume)

    await _press_and_release_outside(resume)
    assert_true(pause.visible)
    assert_false(world._world_input_enabled)

    await _click_control(resume)
    assert_false(pause.visible)
    assert_true(world._world_input_enabled)

func test_pause_controls_toggle_esc_and_settings_return_to_grid() -> void:
    var world := _settings_world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var pause := _panel(hud, "PausePanel") as PausePanel
    var settings := _panel(hud, "SettingsPanel")

    await _press_escape()
    assert_true(pause.visible)
    assert_false(pause.is_showing_controls(), "open_pause opens on the grid")

    await _press_physical_key(KEY_SLASH)
    assert_true(pause.is_showing_controls(), "a physical / opens Controls from Pause")
    assert_true(pause.visible)
    await _press_physical_key(KEY_SLASH, false, false, true)
    assert_false(pause.is_showing_controls(), "Shift+/ toggles Controls back")
    await _press_physical_key(KEY_SLASH)
    assert_true(pause.is_showing_controls(), "a physical / opens Controls again")

    await _press_escape()
    assert_true(pause.visible, "Esc in Controls leaves Pause open")
    assert_false(pause.is_showing_controls(), "Esc in Controls returns to the grid")
    assert_false(world._world_input_enabled, "Pause still gates the world")
    await _press_escape()
    assert_false(pause.visible, "the next Esc closes Pause")
    assert_true(world._world_input_enabled)

    await _press_escape()
    assert_true(pause.visible)
    await _press_physical_key(KEY_SLASH)
    assert_true(pause.is_showing_controls())
    hud.close_pause()
    hud.open_pause()
    assert_true(pause.visible)
    assert_false(pause.is_showing_controls(), "open_pause always opens on the grid")

    await _press_physical_key(KEY_SLASH)
    assert_true(pause.is_showing_controls())
    await _press_physical_key(KEY_O)
    assert_false(pause.visible)
    assert_true(settings.visible, "O still opens Settings from Pause")
    await _press_escape()
    assert_true(pause.visible, "Esc from Settings returns to Pause")
    assert_false(settings.visible)
    assert_false(pause.is_showing_controls(), "Esc from Settings returns to the grid")

func test_pause_status_bar_tracks_the_rendered_clock_and_day() -> void:
    var world := _world()
    var hud := _hud(world)
    var pause := _panel(hud, "PausePanel") as PausePanel

    var snapshot := world._session.snapshot()
    snapshot["time_minutes"] = 9 * 60 + 30
    snapshot["day"] = 4
    hud.render(snapshot)
    assert_eq(pause.status_time_text(), GameRules.format_time(9 * 60 + 30))
    assert_eq(pause.day_weather_text(), "Thu 4 Mar · Sunny")

    snapshot["time_minutes"] = GameRules.DAY_START_MINUTES
    snapshot["weather"] = GameRules.weather_key(GameRules.Weather.RAINY)
    hud.render(snapshot)
    assert_eq(pause.status_time_text(), GameRules.format_time(GameRules.DAY_START_MINUTES))
    assert_eq(pause.day_weather_text(), "Thu 4 Mar · Rainy")

func test_phone_apps_status_bar_tracks_the_rendered_clock() -> void:
    var world := _world()
    var hud := _hud(world)
    var bag := _panel(hud, "BagPanel") as BagPanel
    var almanac := _panel(hud, "AlmanacPanel") as AlmanacPanel
    var calendar := _panel(hud, "CalendarPanel") as CalendarPanel
    var settings := _panel(hud, "SettingsPanel") as SettingsPanel
    var sleep := _panel(hud, "SleepPanel") as SleepPanel
    var summary := _panel(hud, "MorningSummaryPanel") as MorningSummaryPanel

    var snapshot := world._session.snapshot()
    snapshot["time_minutes"] = 9 * 60 + 30
    hud.render(snapshot)
    var expected := GameRules.format_time(9 * 60 + 30)
    assert_eq(bag.status_time_text(), expected)
    assert_eq(almanac.status_time_text(), expected)
    assert_eq(calendar.status_time_text(), expected)
    assert_eq(settings.status_time_text(), expected)
    assert_eq(sleep.status_time_text(), expected)
    assert_eq(summary.status_time_text(), expected)
    assert_eq(sleep.alarm_time_text(), GameRules.format_time(GameRules.DAY_START_MINUTES))

    snapshot["time_minutes"] = GameRules.DAY_START_MINUTES
    hud.render(snapshot)
    expected = GameRules.format_time(GameRules.DAY_START_MINUTES)
    assert_eq(bag.status_time_text(), expected)
    assert_eq(almanac.status_time_text(), expected)
    assert_eq(calendar.status_time_text(), expected)
    assert_eq(settings.status_time_text(), expected)
    assert_eq(sleep.status_time_text(), expected)
    assert_eq(summary.status_time_text(), expected)
    assert_eq(sleep.alarm_time_text(), GameRules.format_time(GameRules.DAY_START_MINUTES))

func test_settings_adjustment_persists_in_isolated_path_and_applies_audio() -> void:
    var world := _settings_world()
    var hud := _hud(world)
    var river := hud.get_node_or_null("RiverAmbience") as AudioStreamPlayer
    var rain := hud.get_node_or_null("RainAmbience") as AudioStreamPlayer
    assert_not_null(river)
    assert_not_null(rain)
    if river == null or rain == null:
        return
    hud.open_pause()
    await _press_panel_action(&"open_settings")
    var settings := _panel(hud, "SettingsPanel") as SettingsPanel
    assert_eq(settings.selected_setting_name(), &"music")

    var river_before := river.volume_db
    var rain_before := rain.volume_db
    await _press_panel_action(&"move_right")

    assert_eq(hud._settings.music, UiSettings.DEFAULT_MUSIC + 1)
    assert_eq(
        (hud.get_node("MusicPlayer") as AudioStreamPlayer).volume_db,
        hud._settings.db_for_level(UiSettings.DEFAULT_MUSIC + 1),
    )
    # A Music-only adjustment must leave both ambience players untouched.
    assert_eq(river.volume_db, river_before)
    assert_eq(rain.volume_db, rain_before)
    var config := ConfigFile.new()
    assert_eq(config.load(SETTINGS_PATH), OK)
    assert_eq(int(config.get_value("ui", "music")), UiSettings.DEFAULT_MUSIC + 1)

    await _press_panel_action(&"move_down")
    assert_eq(settings.selected_setting_name(), &"sound")
    await _press_panel_action(&"move_right")

    assert_eq(hud._settings.sound, UiSettings.DEFAULT_SOUND + 1)
    # Sound 7 -> 8 keeps the ambience headroom on both original players.
    var expected_ambience_db := maxf(
        hud._settings.db_for_level(UiSettings.DEFAULT_SOUND + 1) + GameHud.AMBIENCE_HEADROOM_DB,
        -80.0,
    )
    assert_eq(river.volume_db, expected_ambience_db)
    assert_eq(rain.volume_db, expected_ambience_db)
    assert_eq(hud.get_node("RiverAmbience"), river)
    assert_eq(hud.get_node("RainAmbience"), rain)


func test_escape_closes_shop_before_help() -> void:
    var world := _world()
    var hud := _hud(world)
    hud.open_shop()

    await _press_escape()

    assert_false(_panel(hud, "ShopPanel").visible)
    assert_false(_panel(hud, "PausePanel").visible)


func test_escape_closes_shipping_before_help() -> void:
    var world := _world()
    var hud := _hud(world)
    hud.open_shipping()

    await _press_escape()

    assert_false(_panel(hud, "ShippingPanel").visible)
    assert_false(_panel(hud, "PausePanel").visible)


func test_escape_closes_sleep_before_help() -> void:
    var world := _world()
    var hud := _hud(world)
    hud.open_sleep_confirmation()

    await _press_escape()

    assert_false(_panel(hud, "SleepPanel").visible)
    assert_false(_panel(hud, "PausePanel").visible)


func test_dialogue_consumes_escape_before_help() -> void:
    var world := _world()
    var hud := _hud(world)
    var villager_id := VillagerRules.VillagerId.SHOPKEEPER
    await _open_dialogue(world, villager_id)

    await _press_escape()

    assert_false(_panel(hud, "DialoguePanel").visible)
    assert_false(_panel(hud, "PausePanel").visible)


func test_weather_tint_matches_rainy_and_sunny_snapshots() -> void:
    var world := _world()
    var hud := _hud(world)
    var tint := hud.get_node("HudRoot/WeatherTint") as ColorRect
    var snapshot := world._session.snapshot()
    snapshot["weather"] = GameRules.weather_key(GameRules.Weather.RAINY)
    hud.render(snapshot)
    assert_eq(tint.color, GameHud.RAINY_TINT)
    snapshot["weather"] = GameRules.weather_key(GameRules.Weather.SUNNY)
    hud.render(snapshot)
    assert_eq(tint.color, GameHud.SUNNY_TINT)


func test_rain_visibility_follows_rainy_and_sunny_snapshots() -> void:
    var world := _world()
    var rain := world.rain_layer
    var rainy := world._session.snapshot()
    rainy["weather"] = GameRules.weather_key(GameRules.Weather.RAINY)
    var sunny := world._session.snapshot()
    sunny["weather"] = GameRules.weather_key(GameRules.Weather.SUNNY)

    rain.render(rainy)
    assert_true(rain.is_rain_falling())

    rain.render(sunny)
    assert_false(rain.is_rain_falling())

    rain.render(rainy)
    assert_true(rain.is_rain_falling())


func test_refresh_from_session_renders_rainy_snapshot() -> void:
    var world := _world()
    _restore_weather(world, GameRules.weather_key(GameRules.Weather.RAINY))

    world._refresh_from_session()
    assert_true(world.rain_layer.is_rain_falling())


func _assert_live_rain_layer(
    world: WorldShell, expected_rain: RainLayer, expect_falling: bool
) -> void:
    var live_rain := world.get_node_or_null("RainLayer") as RainLayer
    assert_same(live_rain, expected_rain)
    assert_same(world.rain_layer, expected_rain)
    assert_true(expected_rain.is_inside_tree())
    assert_true(expected_rain.visible)
    assert_true(expected_rain.is_visible_in_tree())
    assert_eq(expected_rain.is_rain_falling(), expect_falling)
    assert_eq(expected_rain.is_processing(), expect_falling)


func test_rainy_travel_keeps_the_same_rain_layer_falling_across_maps() -> void:
    var world := _world()
    if world == null:
        return
    _restore_weather(world, &"rainy")
    world._refresh_from_session()

    var rain := world.get_node_or_null("RainLayer") as RainLayer
    assert_not_null(rain)
    if rain == null:
        return
    _assert_live_rain_layer(world, rain, true)

    await _drive_to_town(world)
    _assert_live_rain_layer(world, rain, true)

    await _drive_home(world)
    _assert_live_rain_layer(world, rain, true)


func test_sunny_travel_keeps_the_same_rain_layer_not_falling_across_maps() -> void:
    var world := _world()
    if world == null:
        return
    _restore_weather(world, &"sunny")
    world._refresh_from_session()

    var rain := world.get_node_or_null("RainLayer") as RainLayer
    assert_not_null(rain)
    if rain == null:
        return
    _assert_live_rain_layer(world, rain, false)

    await _drive_to_town(world)
    _assert_live_rain_layer(world, rain, false)


func test_game_hud_rain_playback_follows_world_refresh() -> void:
    var world := _world()
    var hud := _hud(world)
    var rain := hud.get_node_or_null("RainAmbience") as AudioStreamPlayer
    var river := hud.get_node_or_null("RiverAmbience") as AudioStreamPlayer
    assert_not_null(rain)
    assert_not_null(river)
    if rain == null or river == null:
        return

    var rainy_key := GameRules.weather_key(GameRules.Weather.RAINY)
    var sunny_key := GameRules.weather_key(GameRules.Weather.SUNNY)
    _restore_weather(world, rainy_key)

    world._refresh_from_session()
    assert_true(rain.playing)
    assert_true(river.playing)
    var rain_playback := rain.get_stream_playback()

    world._refresh_from_session()
    # A repeated rainy refresh must keep the same stream playing, not restart
    # it: play() would hand back a new AudioStreamPlayback.
    assert_eq(hud.get_node("RainAmbience"), rain)
    assert_same(rain.get_stream_playback(), rain_playback)
    assert_true(river.playing)

    _restore_weather(world, sunny_key)
    world._refresh_from_session()
    assert_eq(hud.get_node("RainAmbience"), rain)
    assert_false(rain.playing)
    assert_true(river.playing)

    _restore_weather(world, rainy_key)
    world._refresh_from_session()
    assert_eq(hud.get_node("RainAmbience"), rain)
    assert_true(rain.playing)
    assert_true(river.playing)
    rain_playback = rain.get_stream_playback()

    # Muting mid-rain pauses the live stream; unmuting resumes it in place.
    hud._settings.sound = 0
    hud.apply_settings()
    assert_false(rain.playing)
    assert_true(rain.stream_paused)
    hud._settings.sound = UiSettings.DEFAULT_SOUND
    hud.apply_settings()
    assert_true(rain.playing)
    assert_same(rain.get_stream_playback(), rain_playback)

    # Presenter renders fan out from a snapshot and must not mutate the session.
    assert_eq(world._session.snapshot()["weather"], rainy_key)

    # Detached-HUD guard: a rainy render off-tree must not reach play(), or
    # the engine logs "Playback can only happen inside the scene tree".
    var detached := (load("res://scenes/ui/game_hud.tscn") as PackedScene).instantiate() as GameHud
    add_child_autofree(detached)
    var detached_rain := detached.get_node_or_null("RainAmbience") as AudioStreamPlayer
    assert_not_null(detached_rain)
    if detached_rain != null:
        detached.get_parent().remove_child(detached)
        detached.render(world._session.snapshot())
        assert_engine_error_count(0, "detached rainy render must not attempt playback")


func test_hud_unmute_starts_rain_when_last_render_was_muted() -> void:
    var world := _world()
    var hud := _hud(world)
    var rain := hud.get_node_or_null("RainAmbience") as AudioStreamPlayer
    assert_not_null(rain)
    if rain == null:
        return

    _restore_weather(world, GameRules.weather_key(GameRules.Weather.RAINY))
    # A rainy render while Sound is muted leaves Rain idle; the later unmute
    # must start it, because no refresh is guaranteed before the next command.
    hud._settings.sound = 0
    hud.apply_settings()
    world._refresh_from_session()
    assert_false(rain.playing)

    hud._settings.sound = UiSettings.DEFAULT_SOUND
    hud.apply_settings()
    assert_true(rain.playing)


func test_render_without_camera_keeps_rain_state() -> void:
    var rain := RainLayer.new()
    add_child_autofree(rain)
    var rainy := {"weather": GameRules.weather_key(GameRules.Weather.RAINY)}
    rain.render(rainy)
    assert_true(rain.is_rain_falling())
    var camera := Camera2D.new()
    # Physics interpolation is on project-wide; a physics-callback camera
    # avoids the editor's IDLE-override warning, as player.tscn does.
    camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
    add_child_autofree(camera)
    rain.render(rainy)
    assert_true(rain.is_rain_falling())


func test_rain_render_does_not_mutate_session_state() -> void:
    var world := _world()
    var before := world._session.snapshot().duplicate(true)
    var rainy := world._session.snapshot()
    rainy["weather"] = GameRules.weather_key(GameRules.Weather.RAINY)
    world.rain_layer.render(rainy)
    assert_eq(world._session.snapshot(), before)


func test_music_follows_map_and_evening() -> void:
    var world := _world()
    var music := world.hud.get_node("MusicPlayer") as AudioStreamPlayer
    assert_eq(music.stream, GameHud.MUSIC_FARM_DAY)

    var evening := world._session.snapshot()
    evening["time_minutes"] = GameHud.NIGHT_MUSIC_START_MINUTES - 1
    assert_eq(GameHud.music_for(evening), GameHud.MUSIC_FARM_DAY)
    evening["time_minutes"] = GameHud.NIGHT_MUSIC_START_MINUTES
    assert_eq(GameHud.music_for(evening), GameHud.MUSIC_FARM_NIGHT)
    evening["location"] = GameRules.MapId.TOWN
    assert_eq(GameHud.music_for(evening), GameHud.MUSIC_TOWN)
    evening["location"] = GameRules.MapId.HILLS
    assert_eq(GameHud.music_for(evening), GameHud.MUSIC_HILLS)
    evening["time_minutes"] = GameHud.NIGHT_MUSIC_START_MINUTES - 1
    assert_eq(GameHud.music_for(evening), GameHud.MUSIC_HILLS, "no night loop in the hills")

    await _drive_to_town(world)
    assert_eq(music.stream, GameHud.MUSIC_TOWN)
    assert_true(music.playing)
    # A re-render on the same track keeps the loop running from where it is.
    var position := music.get_playback_position()
    world.hud.render(world._session.snapshot())
    assert_true(music.get_playback_position() >= position)
    await _drive_home(world)
    assert_eq(music.stream, GameHud.MUSIC_FARM_DAY)

func test_prologue_loop_fades_in_then_crossfades_into_the_farm_loop_on_esc() -> void:
    var settings := UiSettings.load(SETTINGS_PATH)
    assert_eq(settings.set_music(5), OK)
    var world := _spawn_world(false, settings)
    var hud := _hud(world)
    var music := hud.get_node("MusicPlayer") as AudioStreamPlayer
    var prologue := hud.get_node("PrologueMusic") as AudioStreamPlayer
    var level := settings.db_for_level(5)

    assert_eq(prologue.stream, GameHud.MUSIC_PROLOGUE)
    assert_true(prologue.playing)
    assert_false(music.playing, "the in-game loop waits for Day 1")
    assert_eq(music.volume_db, level, "the in-game player holds the Music level while silent")
    assert_eq(prologue.volume_db, GameHud.MUSIC_SILENT_DB, "the prologue fades in from silence")
    hud._music_fade.custom_step(GameHud.PROLOGUE_MUSIC_FADE_IN_SECONDS)
    assert_eq(prologue.volume_db, level, "the prologue settles at the Music setting")

    await _press_escape()

    assert_true(world._session.snapshot()["intro_acknowledged"])
    assert_eq(music.stream, GameHud.MUSIC_FARM_DAY)
    assert_true(music.playing)
    assert_true(prologue.playing, "the prologue loop is still fading out")
    assert_lt(music.volume_db, level, "the farm loop fades in from silence")
    hud._music_fade.custom_step(GameHud.PROLOGUE_MUSIC_FADE_OUT_SECONDS / 2.0)
    # Equal power: the two gains' squares add to 1, so the blend holds its level
    # and neither loop dips toward silence (a dB-linear tween sat near -28 dB).
    _assert_equal_power_blend(prologue.volume_db - level, music.volume_db - level)
    hud._music_fade.custom_step(GameHud.PROLOGUE_MUSIC_FADE_OUT_SECONDS)
    assert_false(prologue.playing, "the prologue loop ends once it has faded out")
    assert_eq(music.volume_db, level)
    assert_true(music.playing)

    # A later render never restarts the prologue or the hand-over.
    hud.render(world._session.snapshot())
    assert_false(prologue.playing)
    assert_eq(music.volume_db, level)

func _assert_equal_power_blend(outgoing_db: float, incoming_db: float) -> void:
    var outgoing := db_to_linear(outgoing_db)
    var incoming := db_to_linear(incoming_db)
    assert_almost_eq(outgoing * outgoing + incoming * incoming, 1.0, 0.02, "the gains stay equal-power")
    assert_gt(minf(outgoing_db, incoming_db), -6.0, "neither loop dips more than 6 dB mid-fade")

func test_prologue_skipped_during_the_fade_in_crossfades_from_its_actual_level() -> void:
    var settings := UiSettings.load(SETTINGS_PATH)
    assert_eq(settings.set_music(5), OK)
    var world := _spawn_world(false, settings)
    var hud := _hud(world)
    var music := hud.get_node("MusicPlayer") as AudioStreamPlayer
    var prologue := hud.get_node("PrologueMusic") as AudioStreamPlayer
    var level := settings.db_for_level(5)

    hud._music_fade.custom_step(GameHud.PROLOGUE_MUSIC_FADE_IN_SECONDS / 2.0)
    hud._music_fade.pause()  # frames elapse while Esc is pressed; keep the skip level fixed
    var skipped_db := prologue.volume_db
    assert_true(skipped_db > GameHud.MUSIC_SILENT_DB and skipped_db < level, "the fade-in is partway")

    await _press_escape()

    hud._music_fade.custom_step(GameHud.PROLOGUE_MUSIC_FADE_OUT_SECONDS / 2.0)
    # The outgoing gain is measured from where the prologue was, the incoming from the Music level.
    _assert_equal_power_blend(prologue.volume_db - skipped_db, music.volume_db - level)
    hud._music_fade.custom_step(GameHud.PROLOGUE_MUSIC_FADE_OUT_SECONDS)
    assert_false(prologue.playing)
    assert_eq(music.volume_db, level)

func test_prologue_loop_also_hands_over_after_the_last_page() -> void:
    var world := _locked_world()
    var hud := _hud(world)
    var overlay := hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    var music := hud.get_node("MusicPlayer") as AudioStreamPlayer
    var prologue := hud.get_node("PrologueMusic") as AudioStreamPlayer
    assert_true(prologue.playing)
    for _press_index in overlay.page_count():
        await _press_panel_action(&"ui_accept")
    assert_false(overlay.is_opening_visible())
    assert_eq(music.stream, GameHud.MUSIC_FARM_DAY)
    assert_true(music.playing)
    hud._music_fade.custom_step(GameHud.PROLOGUE_MUSIC_FADE_OUT_SECONDS)
    assert_false(prologue.playing)

func test_music_setting_applies_to_the_prologue_loop_and_settles_a_fade() -> void:
    var settings := UiSettings.load(SETTINGS_PATH)
    assert_eq(settings.set_music(3), OK)
    var world := _spawn_world(false, settings)
    var hud := _hud(world)
    var music := hud.get_node("MusicPlayer") as AudioStreamPlayer
    var prologue := hud.get_node("PrologueMusic") as AudioStreamPlayer

    assert_eq(settings.set_music(7), OK)
    hud.apply_settings()
    assert_eq(prologue.volume_db, settings.db_for_level(7), "Music applies to the prologue loop")
    assert_eq(music.volume_db, settings.db_for_level(7))
    assert_true(prologue.playing)

    await _press_escape()
    assert_true(prologue.playing, "the hand-over fade is running")
    assert_eq(settings.set_music(2), OK)
    hud.apply_settings()
    assert_false(prologue.playing, "a volume change settles the hand-over at once")
    assert_eq(music.volume_db, settings.db_for_level(2))
    assert_true(music.playing)

func test_unrelated_settings_updates_leave_the_music_transition_running() -> void:
    var settings := UiSettings.load(SETTINGS_PATH)
    assert_eq(settings.set_music(5), OK)
    assert_eq(settings.set_sound(5), OK)
    var world := _spawn_world(false, settings)
    var hud := _hud(world)
    var music := hud.get_node("MusicPlayer") as AudioStreamPlayer
    var prologue := hud.get_node("PrologueMusic") as AudioStreamPlayer
    var level := settings.db_for_level(5)

    # During the fade-in: Sound, Tips and a repeated Music value keep the fade.
    hud._music_fade.custom_step(GameHud.PROLOGUE_MUSIC_FADE_IN_SECONDS / 2.0)
    var fade_in := hud._music_fade
    var fading_in_db := prologue.volume_db
    assert_eq(settings.set_sound(2), OK)
    assert_eq(settings.set_tutorial_cards(not settings.tutorial_cards), OK)
    assert_eq(settings.set_music(5), OK)
    hud.apply_settings()
    assert_same(hud._music_fade, fade_in, "the fade-in tween is left alone")
    assert_true(fade_in.is_valid())
    assert_eq(prologue.volume_db, fading_in_db, "the prologue keeps its mid-fade gain")

    # During the Day 1 hand-over: the same updates keep both gains and the tween.
    hud._music_fade.custom_step(GameHud.PROLOGUE_MUSIC_FADE_IN_SECONDS)
    await _press_escape()
    hud._music_fade.custom_step(GameHud.PROLOGUE_MUSIC_FADE_OUT_SECONDS / 2.0)
    var handover := hud._music_fade
    var outgoing_db := prologue.volume_db
    var incoming_db := music.volume_db
    assert_eq(settings.set_sound(7), OK)
    assert_eq(settings.set_tutorial_cards(not settings.tutorial_cards), OK)
    assert_eq(settings.set_music(5), OK)
    hud.apply_settings()
    assert_same(hud._music_fade, handover, "the hand-over tween is left alone")
    assert_true(handover.is_valid())
    assert_true(prologue.playing, "the prologue is not cut off")
    assert_eq(prologue.volume_db, outgoing_db)
    assert_eq(music.volume_db, incoming_db, "the farm loop does not jump to full gain")

    hud._music_fade.custom_step(GameHud.PROLOGUE_MUSIC_FADE_OUT_SECONDS)
    assert_false(prologue.playing)
    assert_eq(music.volume_db, level)

func test_acknowledged_intro_starts_the_farm_loop_without_the_prologue_loop() -> void:
    var seeded := GameSession.new()
    seeded.acknowledge_intro()
    var packed := load("res://scenes/world/world.tscn") as PackedScene
    var world := packed.instantiate() as WorldShell
    world.configure(seeded.state(), null, UiSettings.load(SETTINGS_PATH))
    world.clock_running = false
    add_child_autoqfree(world)
    var hud := _hud(world)
    var music := hud.get_node("MusicPlayer") as AudioStreamPlayer
    var prologue := hud.get_node("PrologueMusic") as AudioStreamPlayer
    assert_eq(music.stream, GameHud.MUSIC_FARM_DAY)
    assert_true(music.playing)
    assert_eq(music.volume_db, hud._settings.db_for_level(hud._settings.music), "no fade-in on Continue")
    assert_false(prologue.playing)

func test_hud_audio_players_and_representative_feedback_streams() -> void:
    var world := _world()
    var sfx := world.hud.get_node("SfxPlayer") as AudioStreamPlayer
    var music := world.hud.get_node("MusicPlayer") as AudioStreamPlayer
    assert_not_null(sfx)
    assert_not_null(music)
    assert_eq(music.stream.resource_path, "res://assets/audio/music-farm-day.wav")
    for stream: AudioStreamWAV in [
        GameHud.MUSIC_FARM_DAY, GameHud.MUSIC_FARM_NIGHT, GameHud.MUSIC_TOWN,
        GameHud.MUSIC_HILLS, GameHud.MUSIC_HOUSE, GameHud.MUSIC_MYSTERY, GameHud.MUSIC_PROLOGUE,
        AppRoot.MUSIC_TITLE,
    ]:
        assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, stream.resource_path)
        assert_eq(stream.loop_begin, 0, stream.resource_path)
        assert_eq(stream.loop_end, 1323000, "full 30 s clip wraps: %s" % stream.resource_path)

    var river := world.hud.get_node_or_null("RiverAmbience") as AudioStreamPlayer
    var rain := world.hud.get_node_or_null("RainAmbience") as AudioStreamPlayer
    # Godot renames a duplicate sibling, so count players by stream, not name.
    var river_matches := _players_with_stream(world.hud, "res://assets/audio/river-ambience.wav")
    var rain_matches := _players_with_stream(world.hud, "res://assets/audio/rain-ambience.wav")
    assert_eq(river_matches.size(), 1, "exactly one RiverAmbience HUD child")
    assert_eq(rain_matches.size(), 1, "exactly one RainAmbience HUD child")
    assert_not_null(river)
    assert_not_null(rain)
    if river == null or rain == null:
        return
    assert_eq(river.stream.resource_path, "res://assets/audio/river-ambience.wav")
    assert_eq(rain.stream.resource_path, "res://assets/audio/rain-ambience.wav")
    assert_true(river.playing)
    var ambience_db := maxf(
        world.hud._settings.db_for_level(UiSettings.DEFAULT_SOUND) + GameHud.AMBIENCE_HEADROOM_DB,
        -80.0,
    )
    assert_eq(river.volume_db, ambience_db)
    assert_eq(rain.volume_db, ambience_db)

    world.hud.show_feedback(GameRules.CommandCode.SOIL_TILLED)
    assert_eq(sfx.stream.resource_path, "res://assets/audio/farm-hoe.wav")
    world.hud.show_feedback(GameRules.CommandCode.SEEDS_PURCHASED)
    assert_eq(sfx.stream.resource_path, "res://assets/audio/commerce.wav")
    world.hud.show_feedback(GameRules.CommandCode.CROP_GIFTED)
    assert_eq(sfx.stream.resource_path, "res://assets/audio/social.wav")
    world.hud.show_feedback(GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(sfx.stream.resource_path, "res://assets/audio/day-transition.wav")
    world.hud.show_feedback(GameRules.CommandCode.INSUFFICIENT_STAMINA)
    assert_eq(sfx.stream.resource_path, "res://assets/audio/cancel.wav")


func test_escape_over_morning_summary_keeps_lock_and_help_hidden() -> void:
    var world := _world()
    var hud := _hud(world)
    var snapshot := world._session.snapshot()
    snapshot["pending_morning_summary"] = {"completed_day": 1, "next_day": 2}
    hud.render(snapshot)
    assert_true(_panel(hud, "MorningSummaryPanel").visible)

    await _press_escape()

    assert_true(_panel(hud, "MorningSummaryPanel").visible)
    assert_false(_panel(hud, "PausePanel").visible)
    assert_false(world._world_input_enabled)


## Hold-to-work: deterministic hold-state contract. Hold tests drive
## _advance_action_hold() with explicit deltas and must not let a real frame
## pass while a hold is armed, so placement uses the await-free _set_target
## and presses use the synchronous push_input seam.

func _push_use_action(world: WorldShell, pressed: bool) -> void:
    var event := InputEventAction.new()
    event.action = &"use_action"
    event.pressed = pressed
    world.get_viewport().push_input(event)

func _set_target(
    world: WorldShell,
    target: Vector2i,
    facing := WorldMath.Facing.RIGHT,
) -> void:
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[facing]
    world.player.global_position = WorldMath.grid_to_world(
        Vector2(target - offset) + Vector2.ONE * 0.5
    )
    world.player.facing = facing
    world.player.velocity = Vector2.ZERO

func _hold_preview(world: WorldShell, target: Variant) -> Dictionary:
    return world._session.preview_target_action(target)

func test_hold_fresh_press_attempts_once_and_release_clears_gesture() -> void:
    var world := _world()
    var cells := WorldContract.farm_cells()
    await _place_target(world, cells[0])

    _push_use_action(world, true)
    assert_true(world._session.snapshot()["farm"][0]["tilled"])
    assert_true(world._action_hold_active)
    assert_eq(world._action_hold_target, cells[0])
    assert_eq(world._action_hold_dwell, 0.0)

    _push_use_action(world, false)
    assert_false(world._action_hold_active)
    assert_null(world._action_hold_target)

func test_hold_blocked_press_never_arms_and_unblock_needs_fresh_press() -> void:
    var world := _world()
    var cells := WorldContract.farm_cells()
    await _place_target(world, cells[0])
    world.hud.open_shop()
    assert_false(world._world_input_enabled)

    _push_use_action(world, true)
    assert_false(world._action_hold_active, "press must not touch hold while gated")
    assert_false(world._session.snapshot()["farm"][0]["tilled"])

    world.hud.close_shop()
    assert_true(world._world_input_enabled)
    assert_false(world._advance_action_hold(1.0, cells[0], _hold_preview(world, cells[0])))
    assert_false(world._session.snapshot()["farm"][0]["tilled"])

    _push_use_action(world, true)
    assert_true(world._action_hold_active)
    assert_true(world._session.snapshot()["farm"][0]["tilled"])

func test_hold_same_cell_never_repeats_and_new_target_needs_dwell() -> void:
    var world := _world()
    var cells := WorldContract.farm_cells()
    var first: Vector2i = cells[0]
    var second: Vector2i = cells[1]
    await _place_target(world, first)
    _push_use_action(world, true)
    assert_true(world._session.snapshot()["farm"][0]["tilled"])

    var worked_preview := _hold_preview(world, first)
    assert_eq(worked_preview["action"], GameRules.FarmingAction.SEEDS)
    assert_eq(worked_preview["code"], GameRules.CommandCode.CROP_PLANTED)
    for _poll in 10:
        assert_false(world._advance_action_hold(0.05, first, worked_preview))
    assert_false(world._session.snapshot()["farm"][1]["tilled"])

    _set_target(world, second)
    var fresh_preview := _hold_preview(world, second)
    assert_eq(fresh_preview["code"], GameRules.CommandCode.SOIL_TILLED)
    assert_false(world._advance_action_hold(0.14, second, fresh_preview))
    assert_false(world._session.snapshot()["farm"][1]["tilled"])
    assert_false(world._advance_action_hold(0.14, second, fresh_preview))
    assert_false(world._session.snapshot()["farm"][1]["tilled"])
    assert_true(world._advance_action_hold(0.01, second, fresh_preview))
    assert_true(world._session.snapshot()["farm"][1]["tilled"])
    assert_false(world._advance_action_hold(0.5, second, _hold_preview(world, second)))

func test_hold_revisiting_worked_cell_skips_and_later_cell_continues() -> void:
    var world := _world()
    var cells := WorldContract.farm_cells()
    await _place_target(world, cells[0])
    _push_use_action(world, true)

    _set_target(world, cells[1])
    assert_false(world._advance_action_hold(0.0, cells[1], _hold_preview(world, cells[1])))
    assert_true(world._advance_action_hold(0.15, cells[1], _hold_preview(world, cells[1])))
    assert_true(world._session.snapshot()["farm"][1]["tilled"])

    _set_target(world, cells[0])
    var worked_preview := _hold_preview(world, cells[0])
    for _poll in 6:
        assert_false(world._advance_action_hold(0.1, cells[0], worked_preview))

    _set_target(world, cells[2])
    assert_false(world._advance_action_hold(0.14, cells[2], _hold_preview(world, cells[2])))
    assert_false(world._advance_action_hold(0.14, cells[2], _hold_preview(world, cells[2])))
    assert_true(world._advance_action_hold(0.02, cells[2], _hold_preview(world, cells[2])))
    assert_true(world._session.snapshot()["farm"][2]["tilled"])

func test_hold_invalid_and_nonfarm_targets_never_dispatch_or_restart_feedback() -> void:
    var world := _world()
    var hud := _hud(world)
    var cells := WorldContract.farm_cells()
    await _place_target(world, cells[0])
    _push_use_action(world, true)
    assert_true(world._session.snapshot()["farm"][0]["tilled"])
    var sfx := hud.get_node("SfxPlayer") as AudioStreamPlayer
    assert_eq(hud.toast_text(), "")
    assert_eq(sfx.stream.resource_path, "res://assets/audio/farm-hoe.wav")

    # Invalid farm target: watering is blocked because the crop is already watered.
    assert_eq(world._session.hoe(cells[1]), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(world._session.plant(cells[1]), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(world._session.water(cells[1]), GameRules.CommandCode.CROP_WATERED)
    var invalid_preview := _hold_preview(world, cells[1])
    assert_eq(invalid_preview["code"], GameRules.CommandCode.ALREADY_WATERED)
    # Non-farm target alongside it.
    _set_target(world, INERT_CELL, WorldMath.Facing.UP)
    var sign_preview := _hold_preview(world, INERT_CELL)
    assert_eq(sign_preview["code"], GameRules.CommandCode.NOT_FARM_CELL)
    var before := world._session.snapshot()

    for _poll in 10:
        assert_false(world._advance_action_hold(0.1, cells[1], invalid_preview))
        assert_false(world._advance_action_hold(0.1, INERT_CELL, sign_preview))
    assert_eq(world._session.snapshot(), before, "hold polling must not dispatch")
    assert_eq(hud.toast_text(), "", "polling a blocked target must not raise a toast")
    assert_eq(
        sfx.stream.resource_path,
        "res://assets/audio/farm-hoe.wav",
        "SFX stream must not restart",
    )

    # A later eligible target resets dwell and continues the same hold.
    _set_target(world, cells[2])
    assert_false(world._advance_action_hold(0.14, cells[2], _hold_preview(world, cells[2])))
    assert_false(world._advance_action_hold(0.14, cells[2], _hold_preview(world, cells[2])))
    assert_true(world._advance_action_hold(0.01, cells[2], _hold_preview(world, cells[2])))
    assert_true(world._session.snapshot()["farm"][2]["tilled"])

func test_hold_seed_selection_cancels_the_gesture() -> void:
    var world := _world()
    var hud := _hud(world)
    var cells := WorldContract.farm_cells()
    await _place_target(world, cells[0])

    _push_use_action(world, true)
    assert_true(world._action_hold_active)
    assert_eq(world._action_hold_action, GameRules.FarmingAction.HOE)
    _give_seeds(world, {&"potato": 1})
    hud.pick_slot_requested.emit(1)
    assert_false(world._action_hold_active)
    assert_null(world._action_hold_action)
    assert_eq(world._session.snapshot()["selected_seed"], &"potato", "slot 2 picked Potato and cancelled hold")
    # Potato with none held (run-out slot picked): the press below binds SEEDS without planting.
    var run_out_state := world._session.state()
    run_out_state["bag"].erase(&"potato_seeds")
    run_out_state["seed_slots"][1] = &"potato_seeds"
    run_out_state["picked_slot"] = 1
    assert_true(world._session.restore_state(run_out_state))
    world._refresh_from_session()
    assert_eq(world._session.snapshot()["selected_seed"], &"potato")
    _set_target(world, cells[1])
    var cells1_preview := _hold_preview(world, cells[1])
    assert_false(world._advance_action_hold(0.5, cells[1], cells1_preview))
    # A live hold would dispatch on the second same-target dwell; a
    # cancelled gesture must leave the tile untilled.
    assert_false(world._advance_action_hold(0.5, cells[1], cells1_preview))
    assert_false(world._session.snapshot()["farm"][1]["tilled"])
    assert_null(world._session.snapshot()["farm"][1]["crop"])

    assert_eq(world._session.hoe(cells[1]), GameRules.CommandCode.SOIL_TILLED)
    _push_use_action(world, true)
    assert_true(world._action_hold_active)
    assert_eq(world._action_hold_action, GameRules.FarmingAction.SEEDS)
    assert_null(world._session.snapshot()["farm"][1]["crop"])
    hud.pick_slot_requested.emit(0)
    assert_false(world._action_hold_active)
    assert_null(world._action_hold_action)
    var cells1_plant := _hold_preview(world, cells[1])
    assert_eq(cells1_plant["action"], GameRules.FarmingAction.SEEDS)
    assert_false(world._advance_action_hold(0.5, cells[1], cells1_plant))
    assert_false(world._advance_action_hold(0.5, cells[1], cells1_plant))
    assert_null(world._session.snapshot()["farm"][1]["crop"])
    _set_target(world, cells[2])
    assert_false(world._advance_action_hold(1.0, cells[2], _hold_preview(world, cells[2])))
    assert_null(world._session.snapshot()["farm"][2]["crop"])

func test_hold_locked_action_shows_mismatched_farm_tile_as_neutral() -> void:
    var world := _world()
    var hud := world.hud
    var cells := WorldContract.farm_cells()
    assert_eq(world._session.hoe(cells[1]), GameRules.CommandCode.SOIL_TILLED)
    await _place_target(world, cells[0])

    _push_use_action(world, true)
    assert_eq(world._action_hold_action, GameRules.FarmingAction.HOE)

    # The tilled neighbour previews Seeds, but a Hoe-locked hold can never
    # plant it: the tile must read neutral with no action hint, not green.
    _set_target(world, cells[1])
    world._process(0.0)
    assert_eq(world.player.target_highlight.default_color, PlayerController.TARGET_NEUTRAL)
    assert_eq(hud.prompt_text(), "")

    # A blocked tile matching the lock still explains itself.
    assert_eq(world._session.plant(cells[1]), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(world._session.water(cells[1]), GameRules.CommandCode.CROP_WATERED)
    _push_use_action(world, false)
    _push_use_action(world, true)
    assert_eq(world._action_hold_action, GameRules.FarmingAction.WATERING_CAN)
    world._process(0.0)
    assert_eq(world.player.target_highlight.default_color, PlayerController.TARGET_INVALID)
    assert_eq(hud.prompt_text(), "Crop is already watered.")

    # A non-farm cell keeps the usual interaction hints during a hold.
    _set_target(world, WorldContract.HOUSE_DOOR_CELL, WorldMath.Facing.UP)
    world._process(0.0)
    assert_eq(world.player.target_highlight.default_color, PlayerController.TARGET_NEUTRAL)
    assert_eq(hud.prompt_text(), "[E] Go inside")
    _push_use_action(world, false)

func test_hold_action_lock_requires_fresh_gestures_for_each_farm_stage() -> void:
    var world := _world()
    var session := world._session
    var cells := WorldContract.farm_cells()
    await _place_target(world, cells[0])

    _push_use_action(world, true)
    assert_eq(world._action_hold_action, GameRules.FarmingAction.HOE)
    for cell in [cells[1], cells[2]]:
        _set_target(world, cell)
        assert_false(world._advance_action_hold(0.0, cell, _hold_preview(world, cell)))
        assert_true(world._advance_action_hold(0.15, cell, _hold_preview(world, cell)))
    for index in 3:
        assert_true(session.snapshot()["farm"][index]["tilled"])
        assert_null(session.snapshot()["farm"][index]["crop"])
    assert_false(world._advance_action_hold(1.0, cells[2], _hold_preview(world, cells[2])))
    _push_use_action(world, false)

    await _place_target(world, cells[0])
    _push_use_action(world, true)
    assert_eq(world._action_hold_action, GameRules.FarmingAction.SEEDS)
    for cell in [cells[1], cells[2]]:
        _set_target(world, cell)
        assert_false(world._advance_action_hold(0.0, cell, _hold_preview(world, cell)))
        assert_true(world._advance_action_hold(0.15, cell, _hold_preview(world, cell)))
    for index in 3:
        assert_not_null(session.snapshot()["farm"][index]["crop"])
        assert_false(session.snapshot()["farm"][index]["crop"]["watered_today"])
    _push_use_action(world, false)

    await _place_target(world, cells[0])
    _push_use_action(world, true)
    assert_eq(world._action_hold_action, GameRules.FarmingAction.WATERING_CAN)
    for cell in [cells[1], cells[2]]:
        _set_target(world, cell)
        assert_false(world._advance_action_hold(0.0, cell, _hold_preview(world, cell)))
        assert_true(world._advance_action_hold(0.15, cell, _hold_preview(world, cell)))
    for index in 3:
        assert_true(session.snapshot()["farm"][index]["crop"]["watered_today"])
    _push_use_action(world, false)

func test_hold_off_farm_and_blocked_farm_bind_their_first_resolved_action() -> void:
    var world := _world()
    var session := world._session
    var cells := WorldContract.farm_cells()
    await _place_target(world, INERT_CELL, WorldMath.Facing.UP)

    _push_use_action(world, true)
    assert_null(world._action_hold_action)
    _set_target(world, cells[0])
    var hoe_preview := _hold_preview(world, cells[0])
    assert_false(world._advance_action_hold(0.0, cells[0], hoe_preview))
    assert_eq(world._action_hold_action, GameRules.FarmingAction.HOE)
    assert_true(world._advance_action_hold(0.15, cells[0], hoe_preview))
    assert_true(session.snapshot()["farm"][0]["tilled"])
    var plant_preview := _hold_preview(world, cells[0])
    assert_eq(plant_preview["action"], GameRules.FarmingAction.SEEDS)
    assert_false(world._advance_action_hold(1.0, cells[0], plant_preview))
    assert_null(session.snapshot()["farm"][0]["crop"])
    _push_use_action(world, false)

    assert_eq(session.hoe(cells[1]), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(cells[1]), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(session.water(cells[1]), GameRules.CommandCode.CROP_WATERED)
    await _place_target(world, cells[1])
    var blocked_water := _hold_preview(world, cells[1])
    assert_eq(blocked_water["code"], GameRules.CommandCode.ALREADY_WATERED)
    _push_use_action(world, true)
    assert_eq(world._action_hold_action, GameRules.FarmingAction.WATERING_CAN)
    _set_target(world, cells[2])
    var hoe_on_next_cell := _hold_preview(world, cells[2])
    assert_false(world._advance_action_hold(0.0, cells[2], hoe_on_next_cell))
    assert_false(world._advance_action_hold(0.15, cells[2], hoe_on_next_cell))
    assert_false(session.snapshot()["farm"][2]["tilled"])
    _push_use_action(world, false)

func test_hold_blocking_modal_cancels_and_closing_does_not_resume() -> void:
    var world := _world()
    var cells := WorldContract.farm_cells()
    await _place_target(world, cells[0])
    _push_use_action(world, true)
    assert_true(world._action_hold_active)

    world.hud.open_bag()
    assert_false(world._world_input_enabled)
    assert_false(world._action_hold_active)
    _set_target(world, cells[1])
    assert_false(world._advance_action_hold(1.0, cells[1], _hold_preview(world, cells[1])))
    world.hud.close_bag()
    assert_true(world._world_input_enabled)
    assert_false(world._advance_action_hold(1.0, cells[1], _hold_preview(world, cells[1])))
    assert_null(world._session.snapshot()["farm"][1]["crop"])

func test_hold_focus_loss_and_day_gates_clear_the_gesture() -> void:
    var world := _world()
    var cells := WorldContract.farm_cells()
    await _place_target(world, cells[0])

    # Either focus-out flavor drops the gesture; the clock's flag stays
    # window-level (pinned in the passive-clock test), but a stale held
    # press is always safe to cancel.
    _push_use_action(world, true)
    world.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    assert_false(world._action_hold_active)
    _push_use_action(world, false)

    _push_use_action(world, true)
    world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
    assert_false(world._action_hold_active)
    _push_use_action(world, false)

    # Successful day transition: the morning-summary gate clears the hold.
    await _go_to_bed(world)
    _push_use_action(world, true)
    assert_true(world._action_hold_active)
    world._on_sleep_requested()
    assert_false(world._world_input_enabled)
    assert_false(world._action_hold_active)
    world.hud.morning_summary_acknowledged.emit()
    assert_true(world._world_input_enabled)
    assert_false(world._advance_action_hold(
        1.0, HouseContract.BED_CELL, _hold_preview(world, HouseContract.BED_CELL)
    ))

func test_upgraded_watering_hold_costs_one_stamina_per_cell() -> void:
    var world := _world()
    var hud := _hud(world)
    var session := world._session
    var cells := WorldContract.farm_cells()

    # Three eligible unwatered crops; prep spends stamina, so restore a full
    # 20 alongside the upgrade funds before purchasing.
    for index in 3:
        assert_eq(session.hoe(cells[index]), GameRules.CommandCode.SOIL_TILLED)
        assert_eq(session.plant(cells[index]), GameRules.CommandCode.CROP_PLANTED)
    var state := session.state()
    state["money"] = 25000
    state["stamina"] = 20
    assert_true(session.restore_state(state))
    await _drive_to_town(world)
    assert_eq(
        session.buy_tool(&"efficient_can", TownContract.SHOP_CELL),
        GameRules.CommandCode.TOOL_BOUGHT,
    )
    await _drive_home(world)
    world._refresh_from_session()
    assert_true(session.snapshot()["owned_tools"].has(&"efficient_can"))

    await _place_target(world, cells[0])
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[Space] Water Turnip · 1 stamina")
    assert_eq(hud.prompt_icon().resource_path, "res://assets/ui/icons/watering-can-efficient.png")

    assert_eq(int(session.snapshot()["stamina"]), 20)
    _push_use_action(world, true)
    assert_true(session.snapshot()["farm"][0]["crop"]["watered_today"])
    assert_eq(int(session.snapshot()["stamina"]), 19)
    _set_target(world, cells[1])
    assert_false(world._advance_action_hold(0.0, cells[1], _hold_preview(world, cells[1])))
    assert_true(world._advance_action_hold(0.15, cells[1], _hold_preview(world, cells[1])))
    assert_true(session.snapshot()["farm"][1]["crop"]["watered_today"])
    _set_target(world, cells[2])
    assert_false(world._advance_action_hold(0.0, cells[2], _hold_preview(world, cells[2])))
    assert_true(world._advance_action_hold(0.15, cells[2], _hold_preview(world, cells[2])))
    assert_true(session.snapshot()["farm"][2]["crop"]["watered_today"])
    assert_eq(int(session.snapshot()["stamina"]), 17)

## HPA-1276 action poses in the shell: these fixtures opt the animations
## back in, so the dispatch lock, pose lifecycle and hold interplay run
## against the real _attempt_target_action path. Everything stays
## synchronous — _set_target, _push_use_action, direct _advance_action_hold
## calls and manual player._physics_process ticks — so no real frame can
## advance the pose clock or the hold dwell between assertions.

## One deterministic pose-clock advance, the same seam test_player_actions
## uses: the pose reads physics delta, so this is the engine tick by hand.
func _tick_action_pose(world: WorldShell, ticks: int) -> void:
    for _i in ticks:
        world.player._physics_process(1.0 / Engine.physics_ticks_per_second)

## Pose block/tool block per PlayerController.ACTION_POSES, observed through
## the two sprites: Swing 0, Pour 1, Crouch 2 and hoe/axe/pickaxe/can, -1 bare.
func _assert_action_pose(
    world: WorldShell, pose_block: int, tool_block: int, column: int
) -> void:
    var player := world.player
    assert_true(player.is_action_playing(), "the action pose is playing")
    var sprite := player.player_sprite
    assert_eq(
        sprite.region_rect,
        Rect2(256 * pose_block, 0, 256, 384),
        "body region selects pose block %d" % pose_block,
    )
    assert_eq(
        sprite.frame,
        int(player.facing) * sprite.hframes + column,
        "body frame = facing * 4 + column",
    )
    var overlay := player.tool_overlay
    if tool_block < 0:
        assert_false(overlay.visible, "bare hands hide the tool overlay")
    else:
        assert_true(overlay.visible, "the tool overlay shows")
        assert_eq(
            overlay.region_rect,
            Rect2(256 * tool_block, 0, 256, 384),
            "overlay region selects tool block %d" % tool_block,
        )
        assert_eq(overlay.frame, sprite.frame, "overlay shares the body frame")

func test_action_pose_success_dispatch_poses_and_mutates_once() -> void:
    var world := await _animated_world()
    world.player.set_physics_process(false)
    var session := world._session
    var cells := WorldContract.farm_cells()
    var cell: Vector2i = cells[0]
    _set_target(world, cell)
    var stamina := int(session.snapshot()["stamina"])
    var minutes := int(session.snapshot()["time_minutes"])

    world.use_target_action()

    assert_true(session.snapshot()["farm"][0]["tilled"], "the till lands once")
    assert_eq(int(session.snapshot()["stamina"]), stamina - 3, "one HOE stamina cost")
    assert_eq(int(session.snapshot()["time_minutes"]), minutes + 30, "one HOE time cost")
    _assert_action_pose(world, 0, 0, 0)

    # A second dispatch while the pose plays is suppressed: no mutation,
    # and the running pose is not restarted.
    _tick_action_pose(world, 6)
    var mid_seconds := world.player._action_seconds
    world.use_target_action()
    assert_almost_eq(
        world.player._action_seconds, mid_seconds, 0.0001,
        "a suppressed dispatch does not restart the pose clock",
    )
    assert_eq(int(session.snapshot()["stamina"]), stamina - 3, "still one dispatch")
    _assert_action_pose(world, 0, 0, 1)

    _tick_action_pose(world, 14)
    assert_false(world.player.is_action_playing(), "the pose completes after 4 columns")
    assert_false(world.player.player_sprite.region_enabled, "idle restores the walk sheet")

func test_action_pose_refused_dispatch_starts_no_pose() -> void:
    var world := await _animated_world()
    world.player.set_physics_process(false)
    var session := world._session
    var cells := WorldContract.farm_cells()
    var cell: Vector2i = cells[0]
    # A watered crop makes the next Space resolve WATERING_CAN and refuse.
    assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _set_target(world, cell)
    var stamina := int(session.snapshot()["stamina"])
    var minutes := int(session.snapshot()["time_minutes"])

    world.use_target_action()

    assert_false(world.player.is_action_playing(), "a refusal starts no pose")
    assert_eq(world.hud.toast_text(), "Crop is already watered.")
    assert_eq(int(session.snapshot()["stamina"]), stamina, "a refusal spends nothing")
    assert_eq(int(session.snapshot()["time_minutes"]), minutes)
    assert_true(session.snapshot()["farm"][0]["crop"]["watered_today"])

func test_action_pose_held_repress_dispatches_once_after_unlock() -> void:
    var world := await _animated_world()
    world.player.set_physics_process(false)
    var session := world._session
    var cells := WorldContract.farm_cells()
    var cell: Vector2i = cells[0]
    _set_target(world, cell)
    var stamina := int(session.snapshot()["stamina"])

    _push_use_action(world, true)
    assert_true(session.snapshot()["farm"][0]["tilled"])
    _assert_action_pose(world, 0, 0, 0)

    # A fresh press during the pose arms the gesture but cannot dispatch;
    # the running pose is untouched.
    _push_use_action(world, false)
    _tick_action_pose(world, 6)
    _push_use_action(world, true)
    var plant_preview := _hold_preview(world, cell)
    assert_eq(plant_preview["action"], GameRules.FarmingAction.SEEDS)
    assert_null(session.snapshot()["farm"][0]["crop"], "the suppressed press plants nothing")
    assert_true(world._action_hold_active)
    assert_eq(world._action_hold_action, GameRules.FarmingAction.SEEDS)

    # Dwell may accumulate under the pose but never dispatches early; the
    # held press fires exactly once after the pose unlocks.
    assert_false(world._advance_action_hold(0.2, cell, plant_preview))
    assert_null(session.snapshot()["farm"][0]["crop"])
    _tick_action_pose(world, 14)
    assert_false(world.player.is_action_playing())
    assert_true(world._advance_action_hold(0.01, cell, plant_preview))
    assert_not_null(session.snapshot()["farm"][0]["crop"], "the held press plants after unlock")
    assert_eq(session.snapshot()["farm"][0]["crop"]["kind"], &"turnip")
    _assert_action_pose(world, 2, -1, 0)
    assert_eq(int(session.snapshot()["stamina"]), stamina - 4, "till + one plant only")

    # The gesture stays stage-locked: watering needs a fresh press.
    var water_preview := _hold_preview(world, cell)
    assert_eq(water_preview["action"], GameRules.FarmingAction.WATERING_CAN)
    assert_false(world._advance_action_hold(0.5, cell, water_preview))
    assert_false(session.snapshot()["farm"][0]["crop"]["watered_today"])
    _push_use_action(world, false)

func test_action_pose_tap_release_during_lock_queues_nothing() -> void:
    var world := await _animated_world()
    world.player.set_physics_process(false)
    var session := world._session
    var cells := WorldContract.farm_cells()
    var cell: Vector2i = cells[0]
    _set_target(world, cell)
    var stamina := int(session.snapshot()["stamina"])

    _push_use_action(world, true)
    assert_true(session.snapshot()["farm"][0]["tilled"])
    _push_use_action(world, false)  # gesture 1 ends; the pose keeps playing

    # A tap inside the pose window arms then releases the gesture: nothing
    # may dispatch after the pose unlocks.
    _push_use_action(world, true)
    _push_use_action(world, false)
    assert_false(world._action_hold_active)
    _tick_action_pose(world, 20)
    assert_false(world.player.is_action_playing())

    var plant_preview := _hold_preview(world, cell)
    assert_false(world._advance_action_hold(1.0, cell, plant_preview))
    assert_false(world._advance_action_hold(1.0, cell, plant_preview))
    assert_null(session.snapshot()["farm"][0]["crop"], "a released tap queues no work")
    assert_eq(int(session.snapshot()["stamina"]), stamina - 3, "only the first till spent")

func test_action_pose_gesture_never_switches_farm_stage() -> void:
    var world := await _animated_world()
    world.player.set_physics_process(false)
    var session := world._session
    var cells := WorldContract.farm_cells()
    # A tilled neighbour previews Seeds for the whole gesture.
    assert_eq(session.hoe(cells[1]), GameRules.CommandCode.SOIL_TILLED)
    _set_target(world, cells[0])
    _push_use_action(world, true)
    assert_eq(world._action_hold_action, GameRules.FarmingAction.HOE)
    _assert_action_pose(world, 0, 0, 0)

    _set_target(world, cells[1])
    var seeds_preview := _hold_preview(world, cells[1])
    assert_eq(seeds_preview["action"], GameRules.FarmingAction.SEEDS)
    # Even with the pose done and dwell satisfied, the Hoe-locked gesture
    # cannot plant: no stage switch inside one hold.
    _tick_action_pose(world, 20)
    assert_false(world.player.is_action_playing())
    assert_false(world._advance_action_hold(0.0, cells[1], seeds_preview))
    assert_false(world._advance_action_hold(0.5, cells[1], seeds_preview))
    assert_null(session.snapshot()["farm"][1]["crop"], "the hold never plants")
    _push_use_action(world, false)

func test_action_pose_reload_clears_pose_and_hold_without_ghost_work() -> void:
    var world := await _animated_world()
    world.player.set_physics_process(false)
    var session := world._session
    var cells := WorldContract.farm_cells()
    _set_target(world, cells[0])
    _push_use_action(world, true)
    assert_true(world.player.is_action_playing())
    assert_true(world._action_hold_active)

    world.load_map()

    # Cancellation is proven synchronously: load_map itself must reset the
    # pose and drop the hold before any frame can process them.
    assert_false(world.player.is_action_playing(), "map entry cancels the pose")
    assert_false(world.player.player_sprite.region_enabled, "idle walk sheet restored")
    assert_false(world._action_hold_active, "reload drops the held gesture")
    assert_null(world._action_hold_target)
    assert_null(world._action_hold_action)

    # Only now let real frames run — the hold is already cancelled, so they
    # cannot dispatch, and they flush the retired map's deferred free.
    await get_tree().process_frame
    await get_tree().process_frame

    # No ghost repeat: dwelling on a fresh cell does nothing until a new press.
    _set_target(world, cells[1])
    assert_false(world._advance_action_hold(1.0, cells[1], _hold_preview(world, cells[1])))
    assert_false(world._advance_action_hold(1.0, cells[1], _hold_preview(world, cells[1])))
    assert_false(session.snapshot()["farm"][1]["tilled"])

    _push_use_action(world, true)
    assert_true(session.snapshot()["farm"][1]["tilled"], "a fresh press works on the new map")
    assert_true(world.player.is_action_playing(), "the fresh press poses again")
    _push_use_action(world, false)

func test_action_pose_blocking_modal_clears_pose_and_hold() -> void:
    var world := await _animated_world()
    world.player.set_physics_process(false)
    var session := world._session
    var cells := WorldContract.farm_cells()
    _set_target(world, cells[0])
    _push_use_action(world, true)
    assert_true(world.player.is_action_playing())
    assert_true(world._action_hold_active)

    world.hud.open_bag()

    assert_false(world._world_input_enabled)
    assert_false(world.player.is_action_playing(), "modal disable cancels the pose")
    assert_false(world._action_hold_active, "modal disable cancels the hold")

    world.hud.close_bag()
    assert_true(world._world_input_enabled)
    assert_false(world._action_hold_active, "closing does not resume the gesture")

    _set_target(world, cells[1])
    assert_false(world._advance_action_hold(1.0, cells[1], _hold_preview(world, cells[1])))
    assert_false(session.snapshot()["farm"][1]["tilled"], "no ghost repeat after the modal")

    _push_use_action(world, true)
    assert_true(session.snapshot()["farm"][1]["tilled"], "a fresh press works after the modal")
    assert_true(world.player.is_action_playing())
    _push_use_action(world, false)

func test_action_pose_travel_clears_pose_and_hold_on_arrival() -> void:
    var world := await _animated_world()
    world.player.set_physics_process(false)
    var session := world._session

    # Farm -> hills, then a MINE press binds the hold to the boulder spot.
    _set_target(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    _drive_from_card(world, GameRules.MapId.HILLS)
    assert_eq(session.snapshot()["location"], GameRules.MapId.HILLS)
    assert_not_null(world.get_node_or_null("HillsMap"))

    var spot := Vector2i(20, 6)
    world.player.global_position = WorldMath.grid_to_world(Vector2(20.5, 7.25))
    world.player.facing = WorldMath.Facing.UP
    world.player.velocity = Vector2.ZERO
    await get_tree().physics_frame
    world._process(0.0)
    assert_eq(world._work_target(), spot)
    _push_use_action(world, true)
    assert_eq(int(session.snapshot()["bag"].get(&"stone", 0)), 1, "hit 1 lands")
    assert_true(world.player.is_action_playing(), "the gather poses")
    assert_true(world._action_hold_active)
    assert_eq(world._action_hold_target, spot)
    assert_eq(world._action_hold_action, GameRules.FarmingAction.MINE)

    # Hills -> farm -> hills while the pose plays and the hold stays armed.
    # The truck card's modal gate would cancel the hold before load_map ever
    # ran, so these legs take the same session.travel + load_map seam the
    # travel overlay's mid-beat callback calls — the ONLY cancellation left
    # between the press and the probe is load_map's own reset.
    assert_eq(
        session.travel(HillsContract.TRUCK_CELL, GameRules.MapId.FARM),
        GameRules.CommandCode.TRAVELLED,
    )
    world.load_map(GameMap.Arrival.TRUCK)
    assert_eq(session.snapshot()["location"], GameRules.MapId.FARM)
    assert_not_null(world.get_node_or_null("FarmMap"))
    # Cancellation is proven synchronously: load_map itself must reset the
    # pose and drop the hold before any frame can process them.
    assert_false(world.player.is_action_playing(), "travel clears the pose")
    assert_false(world._action_hold_active, "travel clears the hold")
    assert_eq(world.player.facing, WorldMath.Facing.DOWN, "arrival resets facing")
    # Only now let real frames run — the hold is already cancelled, so they
    # cannot dispatch, and they flush the two retired maps' deferred frees.
    await get_tree().process_frame
    await get_tree().process_frame

    assert_eq(
        session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.HILLS),
        GameRules.CommandCode.TRAVELLED,
    )
    world.load_map(GameMap.Arrival.TRUCK)
    assert_eq(session.snapshot()["location"], GameRules.MapId.HILLS)
    assert_not_null(world.get_node_or_null("HillsMap"))
    await get_tree().process_frame
    await get_tree().process_frame

    # The probe is not vacuous: the hold was bound to MINE on this exact
    # spot, which still previews MINE with hits left — a surviving hold
    # WOULD dispatch on the first dwell-satisfied frame (no stage lock or
    # target mismatch can save it). Advancing the shell on it must do
    # nothing without a fresh press.
    world.player.global_position = WorldMath.grid_to_world(Vector2(20.5, 7.25))
    world.player.facing = WorldMath.Facing.UP
    world.player.velocity = Vector2.ZERO
    await get_tree().physics_frame
    world._process(0.0)
    assert_eq(world._work_target(), spot)
    var preview := _hold_preview(world, spot)
    assert_eq(preview["action"], GameRules.FarmingAction.MINE)
    var stamina := int(session.snapshot()["stamina"])
    world._process(0.5)
    world._process(0.5)
    assert_false(world.player.is_action_playing(), "no ghost pose")
    assert_eq(int(session.snapshot()["bag"].get(&"stone", 0)), 1, "no ghost gather")
    assert_eq(int(session.snapshot()["stamina"]), stamina, "no ghost gather cost")

    # Fresh-press control: the same spot is genuinely workable.
    _push_use_action(world, true)
    assert_eq(
        int(session.snapshot()["bag"].get(&"stone", 0)), 2, "fresh press gathers"
    )
    assert_true(world.player.is_action_playing(), "fresh press poses")
    _push_use_action(world, false)

func test_action_pose_session_refresh_does_not_restart_the_pose() -> void:
    var world := await _animated_world()
    world.player.set_physics_process(false)
    var cells := WorldContract.farm_cells()
    _set_target(world, cells[0])
    _push_use_action(world, true)
    _tick_action_pose(world, 6)
    var seconds := world.player._action_seconds
    var frame := world.player.player_sprite.frame

    world._refresh_from_session()

    assert_true(world.player.is_action_playing(), "refresh keeps the pose")
    assert_eq(
        world.player._action_seconds, seconds, "refresh does not restart the pose clock"
    )
    assert_eq(world.player.player_sprite.frame, frame, "same column after refresh")

func test_action_pose_passive_clock_keeps_ticking_while_posing() -> void:
    var world := await _animated_world()
    world.player.set_physics_process(false)
    world.clock_running = true
    var session := world._session
    var cells := WorldContract.farm_cells()
    _set_target(world, cells[0])
    world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
    assert_true(world._clock_window_focused)

    world.use_target_action()
    assert_true(world.player.is_action_playing())
    var minutes := int(session.snapshot()["time_minutes"])

    # The pose never touches the world-input gate, so the passive clock
    # accrues game minutes exactly as it does between actions.
    world._process(0.1)
    world._process(0.1)
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        minutes + 1,
        "the passive clock ticks through the pose",
    )
    assert_true(world.player.is_action_playing(), "the pose is undisturbed")

## Passive day clock: the fixture keeps clock_running off so frames never
## tick; the test drives _advance_passive_clock directly and toggles the
## switch only for synchronous _process call-site checks.

func test_passive_clock_ticks_pauses_and_keeps_late_day_interactive() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var session := world._session
    var time_label := _chrome(hud).get_node("ClockCard/Row/Clock") as Label
    var overlay := hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    var card := overlay.get_parent().get_node("Notices/TutorialCard") as Control

    # The fixture switch stays off: the world opens unblocked behind the
    # non-blocking tutorial card, at 06:00, with an empty accumulator. The
    # focus flag mirrors the real window state at _ready (false headless).
    assert_false(world.clock_running)
    assert_eq(world._clock_window_focused, world.get_window().has_focus())
    assert_eq(world._clock_elapsed_seconds, 0.0)
    assert_true(world._world_input_enabled)
    assert_false(hud.has_blocking_modal())
    assert_eq(int(session.snapshot()["time_minutes"]), GameRules.DAY_START_MINUTES)
    assert_eq(time_label.text, "06:00")

    # Nonpositive deltas no-op before the accumulator grows.
    world._advance_passive_clock(0.0)
    world._advance_passive_clock(-1.0)
    assert_eq(world._clock_elapsed_seconds, 0.0)
    assert_eq(int(session.snapshot()["time_minutes"]), 360)

    # Fractional seconds accumulate; whole minutes tick once into the HUD.
    world._advance_passive_clock(0.1)
    assert_eq(world._clock_elapsed_seconds, 0.1)
    assert_eq(int(session.snapshot()["time_minutes"]), 360)
    assert_eq(time_label.text, "06:00")
    world._advance_passive_clock(GameRules.REAL_SECONDS_PER_GAME_MINUTE)
    assert_eq(world._clock_elapsed_seconds, 0.1)
    assert_eq(int(session.snapshot()["time_minutes"]), 361)
    assert_eq(time_label.text, "06:01")
    world._advance_passive_clock(GameRules.REAL_SECONDS_PER_GAME_MINUTE * 10)
    assert_eq(int(session.snapshot()["time_minutes"]), 371)
    assert_eq(time_label.text, "06:11")

    # A blocking modal pauses the clock: no accumulator growth while gated
    # and no banked catch-up after it closes.
    hud.open_pause()
    assert_false(world._world_input_enabled)
    world._advance_passive_clock(3.0)
    world._advance_passive_clock(1.5)
    assert_eq(int(session.snapshot()["time_minutes"]), 371)
    assert_almost_eq(world._clock_elapsed_seconds, 0.1, 0.001)
    hud.close_pause()
    assert_true(world._world_input_enabled)
    world._advance_passive_clock(0.05)
    assert_eq(int(session.snapshot()["time_minutes"]), 372)
    assert_eq(time_label.text, "06:12")

    # The tutorial card stays visible and non-blocking while time advances.
    assert_true(card.visible)
    world._advance_passive_clock(GameRules.REAL_SECONDS_PER_GAME_MINUTE * 2)
    assert_eq(int(session.snapshot()["time_minutes"]), 374)
    assert_eq(time_label.text, "06:14")

    # Focus gating lives only at the _process call site. Automatic processing
    # is disabled so each _process invocation is fully controlled. Only the
    # window-level notifications move the flag; an application FOCUS_IN with
    # the window still hidden must not resume the clock.
    world.set_process(false)
    world.clock_running = true
    world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
    assert_false(world._clock_window_focused)
    world._process(5.0)
    assert_eq(int(session.snapshot()["time_minutes"]), 374)
    assert_almost_eq(world._clock_elapsed_seconds, 0.0, 0.001)
    world.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    assert_false(world._clock_window_focused)
    world._process(5.0)
    assert_eq(int(session.snapshot()["time_minutes"]), 374)
    assert_almost_eq(world._clock_elapsed_seconds, 0.0, 0.001)
    world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
    assert_true(world._clock_window_focused)
    # A stalled frame credits only the clamped span; at 0.15 s/min each
    # normal 0.1 s frame after it then ticks a whole minute.
    world._process(20.0)
    assert_almost_eq(world._clock_elapsed_seconds, WorldShell.CLOCK_DELTA_CLAMP, 0.001)
    assert_eq(int(session.snapshot()["time_minutes"]), 374)
    world._process(0.1)
    assert_eq(int(session.snapshot()["time_minutes"]), 375)
    assert_eq(time_label.text, "06:15")
    world._process(0.1)
    assert_eq(int(session.snapshot()["time_minutes"]), 376)
    assert_eq(time_label.text, "06:16")
    world.clock_running = false
    world._process(5.0)
    assert_eq(int(session.snapshot()["time_minutes"]), 376)
    world.set_process(true)

    # With the switch off, real awaited frames can never advance the clock.
    await get_tree().process_frame
    await get_tree().process_frame
    assert_eq(int(session.snapshot()["time_minutes"]), 376)
    assert_almost_eq(world._clock_elapsed_seconds, 0.0, 0.001)

    # One long drive clamps at the 22:00 cutoff; a further tick consumes its
    # whole-minute seconds even though the session cannot advance.
    world._advance_passive_clock(500.0)
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        GameRules.ACTION_CUTOFF_MINUTES,
    )
    assert_eq(time_label.text, "22:00")
    world._advance_passive_clock(GameRules.REAL_SECONDS_PER_GAME_MINUTE)
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        GameRules.ACTION_CUTOFF_MINUTES,
    )
    assert_almost_eq(world._clock_elapsed_seconds, 0.05, 0.001)

    # Past the cutoff the farm guard rejects work but the day stays live.
    var cell: Vector2i = WorldContract.farm_cells()[0]
    _set_target(world, cell)
    world.use_target_action()
    assert_eq(hud.toast_text(), "It is too late for that action.")
    assert_false(world._session.snapshot()["farm"][0]["tilled"])
    assert_eq(session.hoe(cell), GameRules.CommandCode.ACTION_TOO_LATE)
    assert_true(world._world_input_enabled)

    await _place_target(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    _start_drive(world, GameRules.MapId.TOWN)
    var travel_overlay := _travel_overlay(hud)
    assert_true(travel_overlay.visible)
    assert_true(hud.has_blocking_modal())
    assert_false(world._world_input_enabled)
    world._advance_passive_clock(5.0)
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        GameRules.ACTION_CUTOFF_MINUTES,
    )
    _finish_travel(hud)
    assert_eq(session.snapshot()["location"], GameRules.MapId.TOWN)
    assert_not_null(world.get_node_or_null("TownMap"))
    assert_true(world._world_input_enabled)

    _set_target(world, TownContract.SHOP_CELL, WorldMath.Facing.UP)
    world.interact()
    assert_true(_panel(hud, "ShopPanel").visible)
    hud.buy_requested.emit(GameRules.CropKind.TURNIP, 1)
    assert_eq(
        int(session.snapshot()["money"]),
        GameRules.STARTING_MONEY - GameRules.seed_price(GameRules.CropKind.TURNIP),
    )
    var seeds: Dictionary = session.snapshot()["seeds"]
    assert_eq(int(seeds[&"turnip"]), 4)
    hud.close_shop()
    assert_true(world._world_input_enabled)

    await _place_target(world, TownContract.MARKET_CELL, WorldMath.Facing.UP)
    var market_before := session.snapshot()
    world.interact()
    assert_eq(hud.toast_text(), "The Harvest Market opens on the last day of the month.")
    assert_false(_panel(hud, "MarketConfirmPanel").visible)
    assert_eq(session.snapshot(), market_before)
    assert_true(world._world_input_enabled)

    session._day = MARKET_DAY
    session._time_minutes = 21 * 60
    world._refresh_from_session()
    world._advance_passive_clock(0.05)
    assert_almost_eq(world._clock_elapsed_seconds, 0.1, 0.001)
    assert_eq(int(session.snapshot()["time_minutes"]), 21 * 60)
    world.interact()
    assert_true(_panel(hud, "MarketConfirmPanel").visible)
    assert_true(hud.has_blocking_modal())
    assert_false(world._world_input_enabled)
    world._advance_passive_clock(5.0)
    world._advance_passive_clock(2.0)
    assert_eq(int(session.snapshot()["time_minutes"]), 21 * 60)
    assert_almost_eq(world._clock_elapsed_seconds, 0.1, 0.001)
    hud.close_market_confirmation()
    assert_false(_panel(hud, "MarketConfirmPanel").visible)
    assert_true(world._world_input_enabled)
    world._advance_passive_clock(0.1)
    assert_eq(int(session.snapshot()["time_minutes"]), 21 * 60 + 1)
    assert_almost_eq(world._clock_elapsed_seconds, 0.05, 0.001)
    assert_eq(time_label.text, "21:01")
    session._day = 1
    session._time_minutes = GameRules.ACTION_CUTOFF_MINUTES
    world._refresh_from_session()
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        GameRules.ACTION_CUTOFF_MINUTES,
    )
    assert_eq(time_label.text, "22:00")

    await _drive_home(world)
    _set_target(world, WorldContract.SHIPPING_CELL)
    world.interact()
    assert_true(_panel(hud, "ShippingPanel").visible)
    hud.close_shipping()
    assert_true(world._world_input_enabled)

    _set_target(world, Vector2i(23, 11))
    var moved_from := world.player.global_position
    Input.action_press("move_right")
    await get_tree().physics_frame
    await get_tree().physics_frame
    Input.action_release("move_right")
    assert_gt(world.player.velocity.length(), 0.0)
    assert_gt(world.player.global_position.x, moved_from.x)

    await _go_to_bed(world)
    world._on_sleep_requested()
    assert_eq(int(session.snapshot()["day"]), 2)
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        GameRules.DAY_START_MINUTES,
    )
    assert_true(_panel(hud, "MorningSummaryPanel").visible)
    assert_false(world._world_input_enabled)
    world._advance_passive_clock(5.0)
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        GameRules.DAY_START_MINUTES,
    )
    hud.morning_summary_acknowledged.emit()
    assert_true(world._world_input_enabled)
    world._advance_passive_clock(GameRules.REAL_SECONDS_PER_GAME_MINUTE)
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        GameRules.DAY_START_MINUTES + 1,
    )
    assert_eq(time_label.text, "06:01")
    _release_movement_actions()

func _configured_world(initial_state: Variant, repository: SaveRepository) -> WorldShell:
    var packed := load("res://scenes/world/world.tscn") as PackedScene
    assert_not_null(packed)
    if packed == null:
        return null
    var world := packed.instantiate() as WorldShell
    assert_not_null(world)
    if world == null:
        return null
    world.configure(initial_state, repository)
    world.clock_running = false
    add_child_autoqfree(world)
    # An acknowledged seeded save has no intro, and an Esc there could open Pause.
    var overlay := world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay
    if overlay.is_opening_visible():
        var accepted := InputEventAction.new()
        accepted.action = &"ui_cancel"
        accepted.pressed = true
        world.get_viewport().push_input(accepted)
        var released := InputEventAction.new()
        released.action = &"ui_cancel"
        released.pressed = false
        world.get_viewport().push_input(released)
    return world

func test_overnight_save_restores_upgrade_and_efficient_watering() -> void:
    var repository := SaveRepository.new(OVERNIGHT_SAVE_PATH)
    var world := _configured_world(null, repository)
    if world == null:
        return
    var session := world._session
    var cell: Vector2i = WorldContract.farm_cells()[0]
    # Pin the overnight roll so day 2 is sunny and the crop stays waterable.
    session._weather_roll = func() -> float: return 0.9
    assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
    var funded := session.state()
    funded["money"] = 25000
    assert_true(session.restore_state(funded))

    # Acquire through the real ownership command, then sleep at the bed so
    # the existing overnight path is the one and only save.
    await _drive_to_town(world)
    assert_eq(
        session.buy_tool(&"efficient_can", TownContract.SHOP_CELL),
        GameRules.CommandCode.TOOL_BOUGHT,
    )
    await _drive_home(world)
    assert_true(session.snapshot()["owned_tools"].has(&"efficient_can"))
    await _go_to_bed(world)
    world.hud.sleep_requested.emit()
    assert_eq(int(session.snapshot()["day"]), 2)
    assert_eq(session.snapshot()["weather"], &"sunny")

    var loaded := repository.load()
    assert_eq(loaded["status"], &"loaded")
    var saved_state: Dictionary = loaded["state"]
    assert_eq(SessionStateValidator.state_error(saved_state), "")
    assert_true(saved_state["owned_tools"].has(&"efficient_can"))

    var restored := GameSession.new(func() -> float: return 0.9)
    assert_true(restored.restore_state(saved_state))
    assert_true(restored.snapshot()["owned_tools"].has(&"efficient_can"))
    assert_eq(int(restored.snapshot()["stamina"]), GameRules.MAX_STAMINA)
    assert_eq(
        restored.acknowledge_morning_summary(),
        GameRules.CommandCode.DAY_STARTED,
    )
    var preview := restored.preview_target_action(cell)
    assert_eq(preview["code"], GameRules.CommandCode.CROP_WATERED)
    assert_eq(preview["cost"], {"minutes": 20, "stamina": 1})
    assert_eq(int(restored.snapshot()["stamina"]), GameRules.MAX_STAMINA)
    assert_eq(restored.water(cell), GameRules.CommandCode.CROP_WATERED)
    assert_eq(int(restored.snapshot()["stamina"]), GameRules.MAX_STAMINA - 1)

    # A fresh gameplay shell restores the loaded state in _ready and renders
    # the efficient icon straight from the snapshot.
    var shell := _configured_world(saved_state, null)
    if shell == null:
        return
    assert_true(shell._session.snapshot()["owned_tools"].has(&"efficient_can"))
    assert_eq(
        _hud(shell).action_icon(GameRules.FarmingAction.WATERING_CAN).resource_path,
        "res://assets/ui/icons/watering-can-efficient.png",
    )

func test_load_map_farm_reload_preserves_player_session_and_hud() -> void:
    var world := _world()
    var player := world.player
    var camera := player.camera
    var session := world._session
    var hud := world.hud

    var cells := WorldContract.farm_cells()
    var cell: Vector2i = cells[0]
    var second: Vector2i = cells[1]
    await _place_target(world, cell)
    _push_use_action(world, true)
    assert_true(world._action_hold_active, "fresh press arms the held gesture")
    assert_eq(world._action_hold_target, cell)
    assert_eq(world._action_hold_action, GameRules.FarmingAction.HOE)

    _set_target(world, second)
    world._process(0.0)
    assert_ne(hud.prompt_text(), "", "reload begins with a visible prompt")
    var target_highlight := world.get_node("TargetHighlight") as Line2D
    assert_eq(
        target_highlight.default_color,
        PlayerController.TARGET_VALID,
        "pre-reload farm target carries the valid tint",
    )

    var snapshot_before := session.snapshot()
    var buy_connections := hud.buy_requested.get_connections().size()
    var old_map := world.get_node_or_null("FarmMap")
    var old_entities := world.farm_view
    var old_effects := world.get_node_or_null("FarmMap/FarmActionEffects")
    var old_ambience := world.get_node_or_null("FarmMap/HomesteadAmbience")
    var old_collision := world.get_node_or_null("FarmMap/StaticCollision")

    player.facing = WorldMath.Facing.UP
    player.velocity = Vector2(100.0, 100.0)
    player._update_visuals(0.125, true)
    player._update_visuals(0.125, true)
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.UP) * 4 + 2,
        "reload begins mid-stride on the UP row",
    )

    world.load_map()

    assert_eq(hud.prompt_text(), "", "reload clears the old target prompt")

    assert_eq(
        player.facing,
        WorldMath.Facing.DOWN,
        "farm spawn facing reset to DOWN",
    )
    assert_eq(
        player.velocity,
        Vector2.ZERO,
        "player velocity cleared on enter_map",
    )
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.DOWN) * 4,
        "player sprite frame updated to spawn facing",
    )
    player._update_visuals(0.125, true)
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.DOWN) * 4 + 1,
        "the first moving update after reload starts column 1",
    )
    assert_false(world._action_hold_active, "reload drops the held gesture")
    assert_null(world._action_hold_target)
    assert_null(world._action_hold_action)

    assert_same(world.player, player, "same Player instance survives reload")
    assert_same(player.camera, camera, "same Camera2D survives reload")
    assert_same(world._session, session, "same GameSession survives reload")
    assert_same(world.hud, hud, "same GameHud survives reload")
    assert_same(
        world.get_node_or_null("%Player"),
        player,
        "%Player resolves to the reparented player",
    )

    assert_eq(world.get_child_count(), 4, "World keeps exactly four children")
    if world.get_child_count() == 4:
        assert_eq(String(world.get_child(0).name), "FarmMap")
        assert_eq(String(world.get_child(1).name), "RainLayer")
        assert_eq(String(world.get_child(2).name), "TargetHighlight")
        assert_eq(String(world.get_child(3).name), "GameHud")

    var map := world.get_node_or_null("FarmMap") as Node2D
    assert_not_null(map, "a fresh FarmMap is active after reload")
    if map == null:
        return
    var entities := map.get_node_or_null("Entities") as Node2D
    assert_not_null(entities)
    if entities == null:
        return
    assert_same(player.get_parent(), entities, "player rejoined the new Y-sort root")
    assert_same(entities.get_child(0), player, "player stays first for exact-Y sorting")

    assert_eq(
        player.global_position,
        WorldMath.grid_to_world(WorldContract.PLAYER_SPAWN),
        "farm spawn restored",
    )
    assert_same(
        player.target_highlight, target_highlight, "highlight bound before placement"
    )
    assert_eq(
        target_highlight.default_color,
        PlayerController.TARGET_NEUTRAL,
        "stale target tint cleared during reload",
    )
    var spawn_target: Variant = WorldMath.target_cell(
        WorldMath.world_to_grid(player.global_position), player.facing, WorldContract.MAP_SIZE
    )
    assert_eq(spawn_target, Vector2i(24, 12), "spawn target cell")
    assert_true(target_highlight.visible, "initial target drawn without a physics tick")
    assert_eq(
        target_highlight.points,
        WorldMath.cell_diamond(spawn_target),
        "initial target diamond drawn",
    )

    assert_not_same(map, old_map, "active map instance replaced")
    assert_not_same(entities, old_entities, "Y-sort root replaced")
    assert_not_same(
        map.get_node_or_null("FarmActionEffects"), old_effects, "effects replaced"
    )
    assert_not_same(
        map.get_node_or_null("HomesteadAmbience"), old_ambience, "ambience replaced"
    )
    assert_not_same(
        map.get_node_or_null("StaticCollision"), old_collision, "StaticCollision replaced"
    )

    assert_eq(session.snapshot(), snapshot_before, "session snapshot unchanged by reload")
    assert_true(
        snapshot_before["farm"][0]["tilled"], "the reload regression tills a cell"
    )
    var soil := map.get_node_or_null(
        "FarmSoil/Soil_%d_%d" % [cell.x, cell.y]
    ) as Sprite2D
    assert_not_null(soil, "replacement map builds the tilled soil decal")
    if soil != null:
        assert_true(soil.visible, "tilled soil stays visible on the replacement map")
    assert_eq(
        hud.buy_requested.get_connections().size(),
        buy_connections,
        "no duplicate HUD request connections",
    )

    await get_tree().process_frame
    assert_same(
        world.get_viewport().get_camera_2d(), camera, "viewport still uses player.camera"
    )
    await get_tree().process_frame
    var half_view := world.get_viewport().get_visible_rect().size / camera.zoom * 0.5
    var expected_center := Vector2(
        clampf(
            player.global_position.x,
            camera.limit_left + half_view.x,
            camera.limit_right - half_view.x,
        ),
        clampf(
            player.global_position.y,
            camera.limit_top + half_view.y,
            camera.limit_bottom - half_view.y,
        ),
    )
    assert_almost_eq(
        camera.get_screen_center_position().distance_to(expected_center),
        0.0,
        0.5,
        "screen center matches the bounds-clamped player after reset_smoothing",
    )
    assert_false(is_instance_valid(old_map), "old map freed")
    assert_false(is_instance_valid(old_collision), "old StaticCollision freed")

    _set_target(world, second)
    var dwell_preview := _hold_preview(world, second)
    assert_false(world._advance_action_hold(1.0, second, dwell_preview))
    assert_false(world._advance_action_hold(1.0, second, dwell_preview))
    assert_false(
        session.snapshot()["farm"][1]["tilled"],
        "held input across reload does no work without a fresh press",
    )
    assert_eq(
        session.snapshot(),
        snapshot_before,
        "dwelling after reload leaves the session untouched",
    )
    _push_use_action(world, false)

    _set_target(world, second)
    _push_use_action(world, true)
    assert_true(
        session.snapshot()["farm"][1]["tilled"],
        "a fresh press tills on the replacement map",
    )
    assert_not_null(
        map.get_node_or_null(
            "FarmActionEffects/SoilFx_%d_%d" % [second.x, second.y]
        ),
        "cell strip plays under the replacement effects node",
    )

    _grow_mature_turnip(world, cells[2])
    _set_target(world, cells[2])
    _push_use_action(world, true)
    assert_not_null(
        entities.get_node_or_null(
            "HarvestPop_%d_%d" % [cells[2].x, cells[2].y]
        ),
        "harvest pop rebinds to the replacement Entities root",
    )
    _push_use_action(world, false)

func test_truck_round_trip_swaps_maps_preserving_player_session_and_hud() -> void:
    var world := _world()
    var player := world.player
    var camera := player.camera
    var session := world._session
    var hud := world.hud
    var target_highlight := world.get_node("TargetHighlight") as Line2D
    var buy_connections := hud.buy_requested.get_connections().size()
    var farm_map := world.get_node("FarmMap")

    var cell: Vector2i = WorldContract.farm_cells()[0]
    await _place_target(world, cell)
    world.use_target_action()

    await _place_target(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[E] Kei truck")
    var before_minutes: int = session.snapshot()["time_minutes"]

    player._update_visuals(0.125, true)
    player._update_visuals(0.125, true)
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.RIGHT) * 4 + 2,
        "the drive begins mid-stride on the RIGHT row",
    )

    _drive_from_card(world, GameRules.MapId.TOWN)

    assert_eq(session.snapshot()["location"], GameRules.MapId.TOWN)
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        before_minutes + GameRules.TRAVEL_MINUTES,
        "the drive spends TRAVEL_MINUTES",
    )
    var town_map := world.get_node_or_null("TownMap") as Node2D
    assert_not_null(town_map, "a successful drive installs TownMap")
    if town_map == null:
        return
    assert_null(world.get_node_or_null("FarmMap"), "the farm map is replaced")
    assert_null(world.farm_view, "no FarmView is active in town")
    assert_same(world.player, player, "same Player instance in town")
    assert_same(player.camera, camera, "same Camera2D in town")
    assert_same(world._session, session, "same GameSession in town")
    assert_same(world.hud, hud, "same GameHud in town")
    assert_same(
        world.get_node_or_null("%Player"), player, "%Player resolves in town"
    )
    var town_entities := town_map.get_node("Entities") as Node2D
    assert_same(player.get_parent(), town_entities, "player rejoined the town Y-sort root")
    assert_same(town_entities.get_child(0), player, "player stays first for exact-Y sorting")
    assert_eq(
        player.global_position,
        WorldMath.grid_to_world(Vector2(TownContract.TRUCK_ARRIVAL) + Vector2(0.5, 0.5)),
        "town truck-side arrival",
    )
    assert_eq(player.facing, WorldMath.Facing.DOWN, "town arrival facing reset to DOWN")
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.DOWN) * 4,
        "town arrival repaints DOWN idle",
    )
    player._update_visuals(0.125, true)
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.DOWN) * 4 + 1,
        "the first moving update after the drive starts column 1",
    )
    assert_eq(
        Rect2(
            camera.limit_left,
            camera.limit_top,
            camera.limit_right - camera.limit_left,
            camera.limit_bottom - camera.limit_top,
        ),
        TownContract.camera_bounds(),
        "town camera bounds applied",
    )
    assert_eq(world.get_child_count(), 4, "World keeps exactly four children in town")
    if world.get_child_count() == 4:
        assert_eq(String(world.get_child(0).name), "TownMap")
        assert_eq(String(world.get_child(1).name), "RainLayer")
        assert_eq(String(world.get_child(2).name), "TargetHighlight")
        assert_eq(String(world.get_child(3).name), "GameHud")
    assert_eq(hud.prompt_text(), "", "map swap clears the old target prompt")
    assert_eq(
        target_highlight.default_color,
        PlayerController.TARGET_NEUTRAL,
        "map swap clears the target tint",
    )
    assert_false(hud.has_blocking_modal(), "no modal is open after the drive")
    assert_eq(
        hud.buy_requested.get_connections().size(),
        buy_connections,
        "no duplicate HUD request connections",
    )
    await get_tree().process_frame
    assert_false(is_instance_valid(farm_map), "old farm map freed")

    await _place_target(world, Vector2i(8, 8), WorldMath.Facing.DOWN)
    world._process(0.0)
    assert_eq(hud.prompt_text(), "")
    var snapshot_in_town := session.snapshot()
    world.interact()
    assert_eq(hud.toast_text(), "Nothing to interact with.")
    assert_eq(session.snapshot(), snapshot_in_town, "a refused E mutates nothing")
    assert_same(
        world.get_node_or_null("TownMap"), town_map, "a refused E keeps the town map"
    )
    assert_true(
        bool(session.snapshot()["farm"][0]["tilled"]),
        "tilled soil survives the drive",
    )

    await _place_target(world, TownContract.TRUCK_CELL, WorldMath.Facing.LEFT)
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[E] Kei truck")

    player._update_visuals(0.125, true)
    player._update_visuals(0.125, true)
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.LEFT) * 4 + 2,
        "the return drive begins mid-stride on the LEFT row",
    )

    _drive_from_card(world, GameRules.MapId.FARM)

    assert_eq(session.snapshot()["location"], GameRules.MapId.FARM)
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        before_minutes + 2 * GameRules.TRAVEL_MINUTES,
        "the return drive spends TRAVEL_MINUTES again",
    )
    var returned_farm := world.get_node_or_null("FarmMap")
    assert_not_null(returned_farm, "driving home reinstalls FarmMap")
    if returned_farm == null:
        return
    assert_null(world.get_node_or_null("TownMap"), "the town map is replaced")
    assert_same(world.player, player, "same Player instance back on the farm")
    assert_same(player.camera, camera, "same Camera2D back on the farm")
    assert_same(world._session, session, "same GameSession back on the farm")
    assert_same(world.hud, hud, "same GameHud back on the farm")
    var returned_entities := returned_farm.get_node("Entities") as Node2D
    assert_same(player.get_parent(), returned_entities, "player rejoined farm Entities")
    assert_same(returned_entities.get_child(0), player, "player first on the farm")
    assert_eq(
        player.global_position,
        WorldMath.grid_to_world(Vector2(WorldContract.TRUCK_ARRIVAL) + Vector2(0.5, 0.5)),
        "farm truck-side arrival",
    )
    assert_eq(player.facing, WorldMath.Facing.DOWN, "farm arrival facing reset to DOWN")
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.DOWN) * 4,
        "farm arrival repaints DOWN idle",
    )
    player._update_visuals(0.125, true)
    assert_eq(
        player.player_sprite.frame,
        int(WorldMath.Facing.DOWN) * 4 + 1,
        "the first moving update after the return drive starts column 1",
    )
    assert_same(
        world.farm_view,
        returned_entities,
        "farm_view resolves again on the farm",
    )
    assert_eq(hud.prompt_text(), "", "return swap clears the target prompt")
    assert_false(hud.has_blocking_modal())
    assert_eq(
        hud.buy_requested.get_connections().size(),
        buy_connections,
        "still no duplicate HUD request connections",
    )
    assert_true(
        bool(session.snapshot()["farm"][0]["tilled"]),
        "farm state persists across the round trip",
    )

func test_farm_shop_and_bed_dispatch_survive_truck_round_trip() -> void:
    var world := _world()
    var hud := world.hud
    var session := world._session

    await _place_target(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    _start_drive(world, GameRules.MapId.TOWN)
    _finish_travel(world.hud)
    assert_not_null(world.get_node_or_null("TownMap"))

    await _place_target(world, TownContract.SHOP_CELL, WorldMath.Facing.UP)
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[E] Seed Shop")
    var shop := _panel(hud, "ShopPanel")
    world.interact()
    assert_true(shop.visible)
    var money_before: int = session.snapshot()["money"]
    var turnips_before := int(session.snapshot()["seeds"].get(&"turnip", 0))
    hud.buy_requested.emit(GameRules.CropKind.TURNIP, 1)
    assert_eq(
        int(session.snapshot()["money"]),
        money_before - GameRules.seed_price(GameRules.CropKind.TURNIP),
    )
    assert_eq(
        int(session.snapshot()["seeds"].get(&"turnip", 0)),
        turnips_before + 1,
    )
    hud.close_modals()
    assert_false(shop.visible)
    assert_false(hud.has_blocking_modal())

    await _place_target(world, TownContract.TRUCK_CELL, WorldMath.Facing.LEFT)
    _start_drive(world, GameRules.MapId.FARM)
    _finish_travel(world.hud)
    assert_not_null(world.get_node_or_null("FarmMap"))

    await _place_target(world, WorldContract.HOUSE_DOOR_CELL, WorldMath.Facing.UP)
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[E] Go inside")
    world.interact()
    assert_not_null(world.get_node_or_null("HouseMap"))
    await _stand_at_bed(world)
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[E] Go to bed")
    var sleep_panel := _panel(hud, "SleepPanel")
    world.interact()
    assert_true(sleep_panel.visible)
    hud.sleep_requested.emit()
    assert_eq(int(session.snapshot()["day"]), 2)
    assert_true(_panel(hud, "MorningSummaryPanel").visible)

func test_farm_market_dispatch_survives_truck_round_trip_on_market_day() -> void:
    var world := _world()
    var session := world._session
    var hud := world.hud
    var state := session.state()
    state["day"] = MARKET_DAY
    var weather_history: Array = []
    for _day in MARKET_DAY:
        weather_history.append(&"sunny")
    state["weather_history"] = weather_history
    assert_true(session.restore_state(state))
    world._refresh_from_session()

    await _place_target(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    _start_drive(world, GameRules.MapId.TOWN)
    _finish_travel(world.hud)
    assert_not_null(world.get_node_or_null("TownMap"))
    await _place_target(world, TownContract.TRUCK_CELL, WorldMath.Facing.LEFT)
    _start_drive(world, GameRules.MapId.FARM)
    _finish_travel(world.hud)
    assert_not_null(world.get_node_or_null("FarmMap"))
    assert_eq(int(session.snapshot()["day"]), MARKET_DAY)

    await _drive_to_town(world)

    await _place_target(world, TownContract.MARKET_CELL, WorldMath.Facing.UP)
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[E] Harvest Market")
    world.interact()
    var market_panel := _panel(hud, "MarketConfirmPanel")
    assert_true(market_panel.visible)
    hud.market_confirmed.emit()
    # The market ends the day: the farmer wakes at home on 1 April behind
    # the month report.
    assert_eq(int(session.snapshot()["day"]), MARKET_DAY + 1)
    assert_eq(session.snapshot()["location"], GameRules.MapId.FARM)
    assert_not_null(world.get_node_or_null("FarmMap"))
    assert_null(world.get_node_or_null("TownMap"))
    assert_false(market_panel.visible)
    assert_true(_panel(hud, "MonthReportPanel").visible)
    assert_false(world._world_input_enabled)

func test_truck_travel_refusal_keeps_session_and_active_map() -> void:
    var world := _world()
    var hud := world.hud
    var session := world._session
    var farm_map := world.get_node("FarmMap")

    assert_eq(
        HouseFixture.sleep(session),
        GameRules.CommandCode.DAY_ADVANCED,
    )
    var snapshot_after_sleep := session.snapshot()
    assert_true(snapshot_after_sleep["pending_morning_summary"] is Dictionary)

    await _place_target(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    world._process(0.0)
    assert_eq(world.player.current_target_cell(), WorldContract.TRUCK_CELL)
    assert_eq(hud.prompt_text(), "Acknowledge the morning summary first.")

    world.interact()

    var snapshot_after_refusal := session.snapshot()
    assert_eq(snapshot_after_refusal["location"], GameRules.MapId.FARM)
    for key in snapshot_after_sleep.keys():
        assert_eq(
            snapshot_after_refusal[key],
            snapshot_after_sleep[key],
            "snapshot[%s] unchanged by refused drive" % key,
        )
    assert_same(world.get_child(0), farm_map)
    assert_null(world.get_node_or_null("TownMap"))
    assert_true(hud.toast_text().contains("morning summary"))
    assert_false(_travel_overlay(hud).visible)

func test_travel_refusal_shows_no_overlay_swap_or_clock_change() -> void:
    var world := _world()
    var hud := world.hud
    var session := world._session
    var overlay := _travel_overlay(hud)
    var farm_map := world.get_node("FarmMap")
    var before := session.snapshot()

    world._attempt_travel(Vector2i(3, 3), GameRules.MapId.TOWN)

    assert_false(overlay.visible)
    assert_false(hud.has_blocking_modal())
    assert_true(world._world_input_enabled)
    assert_same(world.get_child(0), farm_map)
    assert_null(world.get_node_or_null("TownMap"))
    assert_eq(session.snapshot(), before)
    assert_eq(hud.toast_text(), "Nothing to interact with.")

func test_travel_beat_fires_one_swap_one_signal_and_lands_on_the_destination_map() -> void:
    var world := _world()
    var hud := world.hud
    var session := world._session
    var overlay := _travel_overlay(hud)
    var swaps: Array[bool] = []
    var covers: Array[float] = []
    var finishes: Array[bool] = []
    overlay.finished.connect(func() -> void: finishes.append(true))
    var preview := session.preview_travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN)
    assert_eq(preview["code"], GameRules.CommandCode.TRAVELLED)
    var swap := func(target: Vector2i, destination: GameRules.MapId) -> void:
        swaps.append(true)
        covers.append(_overlay_cover(overlay))
        assert_eq(session.travel(target, destination), GameRules.CommandCode.TRAVELLED)
        world.load_map(GameMap.Arrival.TRUCK)

    hud.play_travel(
        preview["destination"],
        preview["departure_minutes"],
        preview["arrival_minutes"],
        swap.bind(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
    )
    assert_true(overlay.is_active())
    assert_true(hud.has_blocking_modal())

    _finish_travel(hud)
    _finish_travel(hud)

    assert_eq(swaps.size(), 1, "the swap callback fired exactly once")
    assert_eq(finishes.size(), 1, "the completion signal emitted exactly once")
    assert_almost_eq(
        covers[0],
        1.0,
        0.001,
        "the outbound swap fired under effective full-screen cover",
    )
    assert_false(overlay.is_active())
    assert_false(hud.has_blocking_modal())
    assert_true(world._world_input_enabled)
    assert_null(world.get_node_or_null("FarmMap"))
    assert_not_null(world.get_node_or_null("TownMap"))

    var home_preview := session.preview_travel(TownContract.TRUCK_CELL, GameRules.MapId.FARM)
    assert_eq(home_preview["code"], GameRules.CommandCode.TRAVELLED)
    hud.play_travel(
        home_preview["destination"],
        home_preview["departure_minutes"],
        home_preview["arrival_minutes"],
        swap.bind(TownContract.TRUCK_CELL, GameRules.MapId.FARM),
    )
    _finish_travel(hud)
    assert_eq(swaps.size(), 2, "the return swap callback fired once more")
    assert_eq(finishes.size(), 2, "the completion signal emitted again")
    assert_almost_eq(
        covers[1],
        1.0,
        0.001,
        "the return swap fired under effective full-screen cover",
    )
    assert_null(world.get_node_or_null("TownMap"))
    assert_not_null(world.get_node_or_null("FarmMap"))

func test_second_travel_beat_flushes_pending_swap_before_starting_next_beat() -> void:
    var world := _world()
    var hud := world.hud
    var session := world._session
    var overlay := _travel_overlay(hud)
    var swap_order: Array[String] = []

    var outbound := session.preview_travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN)
    hud.play_travel(
        outbound["destination"],
        outbound["departure_minutes"],
        outbound["arrival_minutes"],
        func() -> void:
            swap_order.append("outbound")
            assert_eq(
                session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
                GameRules.CommandCode.TRAVELLED,
            )
            world.load_map(GameMap.Arrival.TRUCK),
    )
    assert_eq(swap_order, [], "outbound swap waits for mid-beat")
    assert_eq(session.snapshot()["location"], GameRules.MapId.FARM)

    var return_dep := int(outbound["arrival_minutes"])
    var return_arr := mini(
        return_dep + GameRules.TRAVEL_MINUTES, GameRules.ACTION_CUTOFF_MINUTES
    )
    hud.play_travel(
        GameRules.MapId.FARM,
        return_dep,
        return_arr,
        func() -> void:
            swap_order.append("return")
            assert_eq(
                session.travel(TownContract.TRUCK_CELL, GameRules.MapId.FARM),
                GameRules.CommandCode.TRAVELLED,
            )
            world.load_map(GameMap.Arrival.TRUCK),
    )
    assert_eq(
        swap_order,
        ["outbound"],
        "starting a second drive flushes the first pending swap immediately",
    )
    assert_eq(session.snapshot()["location"], GameRules.MapId.TOWN)
    assert_not_null(world.get_node_or_null("TownMap"))
    assert_true(overlay.visible, "the second beat remains active")

    _finish_travel(hud)
    assert_eq(swap_order, ["outbound", "return"])
    assert_eq(session.snapshot()["location"], GameRules.MapId.FARM)
    assert_not_null(world.get_node_or_null("FarmMap"))
    assert_false(overlay.visible)

func test_travel_overlay_hides_chrome_and_tutorial_and_blocks_other_modals() -> void:
    var world := _world()
    var hud := world.hud
    var overlay := _travel_overlay(hud)
    var chrome := _chrome(hud)
    var tutorial := hud.get_node("HudRoot/Notices/TutorialCard") as Control
    assert_true(chrome.visible)
    assert_true(tutorial.visible)

    await _place_target(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    _start_drive(world, GameRules.MapId.TOWN)

    assert_true(overlay.visible)
    assert_false(chrome.visible, "HUD chrome hides during a drive")
    assert_false(tutorial.visible, "tutorial card hides during a drive")
    hud.open_pause()
    hud.open_bag()
    hud.open_almanac()
    hud.open_calendar()
    hud.open_shop()
    hud.open_sleep_confirmation()
    for name in [
        "PausePanel",
        "BagPanel",
        "AlmanacPanel",
        "CalendarPanel",
        "ShopPanel",
        "SleepPanel",
    ]:
        assert_false(_panel(hud, name).visible, "%s cannot open during travel" % name)
    assert_true(overlay.visible)

    _finish_travel(hud)
    assert_false(overlay.visible)
    assert_true(chrome.visible, "HUD chrome restores after the drive")

    await _place_target(world, TownContract.TRUCK_CELL, WorldMath.Facing.LEFT)
    _start_drive(world, GameRules.MapId.FARM)
    assert_true(overlay.visible)
    assert_false(chrome.visible, "HUD chrome hides during the return drive")
    assert_false(tutorial.visible, "tutorial card stays hidden during the return drive")
    _finish_travel(hud)
    assert_false(overlay.visible)
    assert_true(chrome.visible, "HUD chrome restores on the farm")
    assert_true(tutorial.visible, "tutorial card restores on the farm")

func test_market_confirm_panel_ignores_space_and_confirms_on_enter_and_kp_enter() -> void:
    var world := _world()
    var hud := world.hud
    var panel := _panel(hud, "MarketConfirmPanel") as MarketConfirmPanel
    var confirms := [0]
    panel.market_confirmed.connect(func() -> void: confirms[0] += 1)

    hud.open_market_confirmation()
    assert_true(panel.visible)

    for keycode: Key in [KEY_SPACE, KEY_KP_ENTER]:
        var press := InputEventKey.new()
        press.keycode = keycode
        press.physical_keycode = keycode
        press.pressed = true
        get_viewport().push_input(press)
        var release := InputEventKey.new()
        release.keycode = keycode
        release.physical_keycode = keycode
        release.pressed = false
        get_viewport().push_input(release)
        await get_tree().process_frame
        if keycode == KEY_SPACE:
            assert_eq(confirms[0], 0, "Space must not confirm the Harvest Market")
            assert_true(panel.visible)
        else:
            assert_eq(confirms[0], 1, "Keypad Enter confirms the Harvest Market")

    var enter_press := InputEventKey.new()
    enter_press.keycode = KEY_ENTER
    enter_press.physical_keycode = KEY_ENTER
    enter_press.pressed = true
    get_viewport().push_input(enter_press)
    var enter_release := InputEventKey.new()
    enter_release.keycode = KEY_ENTER
    enter_release.physical_keycode = KEY_ENTER
    enter_release.pressed = false
    get_viewport().push_input(enter_release)
    await get_tree().process_frame
    assert_eq(confirms[0], 2, "Enter confirms the Harvest Market")
    hud.close_market_confirmation()

func _push_probe_keys(world: WorldShell) -> void:
    for code: Key in [KEY_E, KEY_SPACE, KEY_2, KEY_I]:
        var press := InputEventKey.new()
        press.keycode = code
        press.physical_keycode = code
        press.pressed = true
        world.get_viewport().push_input(press)
        var release := InputEventKey.new()
        release.keycode = code
        release.physical_keycode = code
        world.get_viewport().push_input(release)

func _push_click(world: WorldShell, screen_point: Vector2) -> void:
    var press := InputEventMouseButton.new()
    press.button_index = MOUSE_BUTTON_LEFT
    press.pressed = true
    press.position = screen_point
    press.global_position = screen_point
    world.get_viewport().push_input(press)
    var release := InputEventMouseButton.new()
    release.button_index = MOUSE_BUTTON_LEFT
    release.position = screen_point
    release.global_position = screen_point
    world.get_viewport().push_input(release)

func test_travel_overlay_gates_input_clock_esc_and_mouse_until_the_beat_finishes() -> void:
    var world := _world()
    var hud := world.hud
    var session := world._session
    var overlay := _travel_overlay(hud)
    assert_not_null(overlay)
    if overlay == null:
        return
    assert_false(overlay.visible, "overlay starts hidden")
    assert_eq(hud._primary_modals.size(), 19, "overlay is registered in primary modals")
    assert_true(hud._primary_modals.has(overlay))
    var hud_root := hud.get_node("HudRoot")
    assert_eq(
        hud_root.get_child(hud_root.get_child_count() - 2),
        overlay,
        "overlay draws above every modal and below the toast",
    )
    assert_eq(String(hud_root.get_child(hud_root.get_child_count() - 1).name), "Toast")

    var farm_map := world.get_node("FarmMap")
    await _place_target(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    var before_minutes: int = session.snapshot()["time_minutes"]
    var snapshot_before_swap := session.snapshot()
    _start_drive(world, GameRules.MapId.TOWN)

    assert_eq(
        session.snapshot()["location"],
        GameRules.MapId.FARM,
        "session stays on FARM while FarmMap is still shown during fade-in",
    )
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        before_minutes,
        "session time matches the visible departure clock during fade-in",
    )
    assert_true(overlay.visible, "travel overlay activates synchronously")
    assert_true(hud.has_blocking_modal(), "the beat blocks like a modal")
    assert_false(world._world_input_enabled, "world input locks without a frame gap")
    assert_false(_chrome(hud).visible, "HUD chrome hides during the drive")
    assert_false(hud.seed_slot_row().visible, "SeedSlotRow hides during the drive")
    assert_same(world.get_child(0), farm_map, "the map swap defers to mid-beat")
    assert_null(world.get_node_or_null("TownMap"))
    assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_STOP)
    assert_eq(
        overlay.get_global_rect(),
        Rect2(Vector2.ZERO, Vector2(UiSettings.WINDOW_SIZE)),
        "the active overlay covers the whole canvas",
    )

    world.interact()
    world.use_target_action()
    hud.pick_slot_requested.emit(1)
    assert_eq(session.snapshot(), snapshot_before_swap)

    hud.close_modals()
    assert_true(overlay.visible, "load_map's modal teardown cannot hide the beat")

    var seed_requests := [0]
    var dismiss_presses := [0]
    hud.pick_slot_requested.connect(func(_index: int) -> void: seed_requests[0] += 1)
    var dismiss := hud.find_child("Dismiss", true, false) as Button
    if dismiss != null:
        dismiss.pressed.connect(func() -> void: dismiss_presses[0] += 1)
    var dismissed_before := hud._onboarding_overlay._dismissed.size()
    var seed_before: StringName = session.snapshot()["selected_seed"]
    var seed_slot := hud.seed_slot_row().slot_button(1)

    world.clock_running = true
    world._clock_window_focused = true
    Input.action_press("move_right")
    var esc_press := InputEventAction.new()
    esc_press.action = &"ui_cancel"
    esc_press.pressed = true
    var esc_release := InputEventAction.new()
    esc_release.action = &"ui_cancel"
    esc_release.pressed = false
    _push_probe_keys(world)
    _push_click(world, seed_slot.get_global_rect().get_center())
    if dismiss != null and dismiss.is_visible_in_tree():
        _push_click(world, dismiss.get_global_rect().get_center())
    world.get_viewport().push_input(esc_press)
    world.get_viewport().push_input(esc_release)

    var gate_gaps := 0
    var elapsed_ticks := 0
    var minute_violations := 0
    var modal_opens := 0
    var pos_changes := 0
    var illegal_moves := 0
    var swap_flips := 0
    var swap_cover := 0.0
    var post_swap_probed := false
    var last_pos: Vector2 = world.player.global_position
    var had_town := false
    var frames := 0
    var beat_deadline := Time.get_ticks_msec() + 8000
    while (
        overlay.visible
        and frames < 5000
        and Time.get_ticks_msec() < beat_deadline
    ):
        await get_tree().process_frame
        if not overlay.visible:
            break
        frames += 1
        if world._world_input_enabled or not hud.has_blocking_modal():
            gate_gaps += 1
        if world._clock_elapsed_seconds != 0.0:
            elapsed_ticks += 1
        var has_town := world.get_node_or_null("TownMap") != null
        var expected_minutes := (
            before_minutes + GameRules.TRAVEL_MINUTES
            if has_town
            else before_minutes
        )
        if int(session.snapshot()["time_minutes"]) != expected_minutes:
            minute_violations += 1
        for panel in hud._primary_modals:
            if panel != overlay and panel.visible:
                modal_opens += 1
        var flipped := has_town != had_town
        if flipped:
            swap_flips += 1
            had_town = has_town
            swap_cover = _overlay_cover(overlay)
        var pos: Vector2 = world.player.global_position
        if pos != last_pos:
            pos_changes += 1
            if not flipped:
                illegal_moves += 1
            last_pos = pos
        if has_town and not post_swap_probed:
            post_swap_probed = true
            Input.action_release("move_right")
            Input.action_press("move_left")
            _push_probe_keys(world)
            _push_click(world, seed_slot.get_global_rect().get_center())
            if dismiss != null and dismiss.is_visible_in_tree():
                _push_click(world, dismiss.get_global_rect().get_center())
            world.get_viewport().push_input(esc_press)
            world.get_viewport().push_input(esc_release)
    Input.action_release("move_right")
    Input.action_release("move_left")
    if overlay.visible:
        assert_true(false, "the live beat must complete without _finish_travel()")
        _finish_travel(hud)
    assert_gt(frames, 0, "the real tween was sampled mid-beat")
    assert_eq(gate_gaps, 0, "input gate held on every observed frame")
    assert_eq(
        elapsed_ticks,
        0,
        "the passive clock accrued nothing on any observed frame",
    )
    assert_eq(minute_violations, 0, "only the mid-beat swap changed game minutes")
    assert_eq(modal_opens, 0, "no other modal opened during the beat")
    assert_eq(swap_flips, 1, "the map swapped exactly once")
    assert_gt(
        swap_cover,
        0.85,
        "the swap fired while the scrim effectively covered the screen",
    )
    assert_eq(illegal_moves, 0, "no movement outside the swap teleport")
    assert_eq(pos_changes, 1, "exactly one position change: the teleport")
    assert_true(post_swap_probed, "the live tween reached the deferred swap")
    assert_eq(seed_requests[0], 0, "SeedSlotRow never saw a mid-beat click")
    assert_eq(dismiss_presses[0], 0, "the tutorial Dismiss never saw a mid-beat click")
    assert_eq(session.snapshot()["selected_seed"], seed_before)
    assert_eq(hud._onboarding_overlay._dismissed.size(), dismissed_before)
    assert_eq(session.snapshot()["location"], GameRules.MapId.TOWN)
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        before_minutes + GameRules.TRAVEL_MINUTES,
    )
    assert_false(_panel(hud, "PausePanel").visible, "Esc cannot open Pause mid-beat")

    assert_false(overlay.visible)
    assert_false(hud.has_blocking_modal())
    assert_true(world._world_input_enabled)
    assert_true(_chrome(hud).visible, "HUD chrome restores after the beat")
    var town_maps := world.get_children().filter(
        func(child: Node) -> bool: return child.name == "TownMap"
    )
    assert_eq(town_maps.size(), 1, "the swap callback ran exactly once")
    assert_null(world.get_node_or_null("FarmMap"))
    await get_tree().process_frame
    await get_tree().process_frame
    assert_gt(
        world._clock_elapsed_seconds,
        0.0,
        "the passive clock resumes once the gate opens",
    )

    world.get_viewport().push_input(esc_press)
    world.get_viewport().push_input(esc_release)
    await get_tree().process_frame
    assert_true(_panel(hud, "PausePanel").visible, "Esc opens Pause again once released")
    hud.close_pause()
    world.clock_running = false

func test_travel_overlay_card_shows_direction_and_exact_source_arrival_times() -> void:
    var world := _world()
    var hud := world.hud
    var session := world._session
    var overlay := _travel_overlay(hud)

    var state := session.state()
    state["time_minutes"] = 12 * 60 + 5
    assert_true(session.restore_state(state))
    world._refresh_from_session()

    await _place_target(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    _start_drive(world, GameRules.MapId.TOWN)
    var title := overlay.get_node("Center/Column/Title") as Label
    var departure := overlay.get_node("Center/Column/TimePill/Row/Departure") as Label
    var arrival := overlay.get_node("Center/Column/TimePill/Row/Arrival") as Label
    var duration := overlay.get_node("Center/Column/Duration") as Label
    assert_eq(title.text, "Driving to town")
    assert_eq(departure.text, "12:05")
    assert_eq(arrival.text, "12:35")
    assert_eq(duration.text, "+30 min")
    var truck := overlay.get_node("Center/Column/Road/Truck") as TextureRect
    var atlas := truck.texture as AtlasTexture
    assert_not_null(atlas, "one truck frame, not the raw two-frame sheet")
    if atlas != null:
        assert_eq(atlas.region, Rect2(0, 0, 96, 96))
        assert_eq(atlas.atlas.resource_path, "res://assets/sprites/kei-truck.png")
    assert_eq(truck.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
    _finish_travel(hud)

    await _place_target(world, TownContract.TRUCK_CELL, WorldMath.Facing.LEFT)
    _start_drive(world, GameRules.MapId.FARM)
    assert_eq(title.text, "Driving home")
    assert_eq(departure.text, "12:35")
    assert_eq(arrival.text, "13:05")
    _finish_travel(hud)
    assert_not_null(world.get_node_or_null("FarmMap"))

func test_travel_overlay_clamps_a_late_trip_at_the_cutoff() -> void:
    var world := _world()
    var hud := world.hud
    var session := world._session
    var overlay := _travel_overlay(hud)

    var state := session.state()
    state["time_minutes"] = 21 * 60 + 45
    assert_true(session.restore_state(state))
    world._refresh_from_session()

    await _place_target(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    _start_drive(world, GameRules.MapId.TOWN)
    assert_eq(int(session.snapshot()["time_minutes"]), 21 * 60 + 45)
    var departure := overlay.get_node("Center/Column/TimePill/Row/Departure") as Label
    var arrival := overlay.get_node("Center/Column/TimePill/Row/Arrival") as Label
    var duration := overlay.get_node("Center/Column/Duration") as Label
    assert_eq(departure.text, "21:45")
    assert_eq(arrival.text, "22:00")
    assert_eq(duration.text, "+15 min")
    _finish_travel(hud)
    assert_eq(int(session.snapshot()["time_minutes"]), GameRules.ACTION_CUTOFF_MINUTES)
    assert_not_null(world.get_node_or_null("TownMap"))

    await _place_target(world, TownContract.TRUCK_CELL, WorldMath.Facing.LEFT)
    _start_drive(world, GameRules.MapId.FARM)
    assert_eq(departure.text, "22:00")
    assert_eq(arrival.text, "22:00")
    assert_eq(duration.text, "+0 min")
    _finish_travel(hud)
    assert_not_null(world.get_node_or_null("FarmMap"))

func test_load_map_closes_open_modals() -> void:
    var world := _world()
    var hud := world.hud
    var sfx := hud.get_node("SfxPlayer") as AudioStreamPlayer
    var snapshot_before := world._session.snapshot()

    hud.open_shop()
    assert_true(hud.has_blocking_modal(), "seed shop opens as a blocking modal")
    assert_false(world._world_input_enabled)
    sfx.stream = null

    world.load_map()

    assert_false(hud.has_blocking_modal(), "map replacement closes open modals")
    assert_true(
        world._world_input_enabled,
        "input gate reopens once the modal is torn down",
    )
    assert_null(sfx.stream, "closing shop via map reload must not play CONFIRM_SFX")
    assert_eq(
        world._session.snapshot(),
        snapshot_before,
        "modal teardown leaves the session untouched",
    )

    var june := VillagerRules.VillagerId.RESIDENT
    await _open_dialogue(world, june)
    var dialogue_panel := _panel(hud, "DialoguePanel") as DialoguePanel
    assert_true(dialogue_panel.visible, "dialogue panel opens")
    assert_true(hud.has_blocking_modal())
    assert_false(world._world_input_enabled)
    sfx.stream = null

    world.load_map()

    assert_false(dialogue_panel.visible, "dialogue panel closed on map reload")
    assert_false(hud.has_blocking_modal(), "no blocking modal remains")
    assert_true(world._world_input_enabled)
    var focus_owner := world.get_viewport().gui_get_focus_owner()
    assert_true(
        focus_owner == null or not dialogue_panel.is_ancestor_of(focus_owner),
        "dialogue focus released on map reload",
    )
    assert_null(sfx.stream, "closing dialogue via map reload must not play CONFIRM_SFX")

    await _drive_home(world)
    assert_eq(
        HouseFixture.sleep(world._session),
        GameRules.CommandCode.DAY_ADVANCED,
    )
    world._refresh_from_session()
    var morning_summary := _panel(hud, "MorningSummaryPanel")
    assert_true(morning_summary.visible, "morning summary opened from sleep")
    assert_true(hud.has_blocking_modal(), "morning summary blocks input")
    assert_false(world._world_input_enabled)
    sfx.stream = null

    var visibility_changes: Array[bool] = []
    morning_summary.visibility_changed.connect(
        func() -> void: visibility_changes.append(morning_summary.visible)
    )
    hud.close_modals()
    assert_true(morning_summary.visible, "close_modals preserves the morning summary")
    assert_eq(visibility_changes.size(), 0, "summary is never hidden and reopened")

    world.load_map()

    assert_true(morning_summary.visible, "morning summary stays visible across map reload")
    assert_true(hud.has_blocking_modal(), "morning summary continues blocking input")
    assert_false(world._world_input_enabled)
    assert_null(sfx.stream, "reloading map with morning summary must not play CONFIRM_SFX")

func test_close_modals_closes_shop_without_confirm_sound() -> void:
    var world := _world()
    var hud := world.hud
    var shop := _panel(hud, "ShopPanel")
    var sfx := hud.get_node("SfxPlayer") as AudioStreamPlayer
    hud.open_shop()
    assert_true(shop.visible)
    sfx.stream = null
    var changes: Array[bool] = []
    hud.modal_state_changed.connect(func() -> void: changes.append(true))

    hud.close_modals()

    assert_false(shop.visible)
    assert_true(_chrome(hud).visible)
    assert_eq(changes.size(), 1)
    assert_null(sfx.stream)

func test_close_modals_preserves_opening() -> void:
    var world := _locked_world()
    var opening := world.hud.get_node("HudRoot/OnboardingOverlay/OpeningPanel") as Control
    assert_true(opening.visible)
    world.hud.close_modals()
    assert_true(opening.visible)
    assert_true(world.hud.has_blocking_modal())

# === HPA-743 red-first: physical contact E resolver, hints and panel submits ===
#
# The seam these tests pin (implemented by the Task 2 commit):
#   - WorldContract.interact_regions() / TownContract.interact_regions()
#     -> Array of {"cell": Vector2i, "footprint": Rect2} in contract order.
#   - WorldShell._resolve_interactable() -> {"cell", "label", "action"} or {}.
#   - The same resolver answers _process() E hints, interact() and the five
#     modal-submit handlers, preferring the nearest region within an
#     inclusive 14px (`<= 14`) near-contact reach whose inward dot is
#     positive, refusing when a region is within reach but none is faced,
#     and falling back to the exact raw target only when no region is
#     within reach.
#
# Review round 1 (finding 5): no two regions on either map ever sit within
# 2x reach of each other (the 28px budget), so no legal pose can make two regions simultaneously
# eligible — competing-candidate and equal-distance fixtures are physically
# impossible and nearest selection can never bind. The
# test_regions_stay_out_of_each_others_near_contact_reach guard pins that
# invariant so any future region moved closer forces those fixtures to be
# written.
#
# The pure-math halves of these rules live in tests/gdunit/test_world_math.gd.

const CONTACT_REACH_PX := 14.0
const _ALL_FACINGS := [
    WorldMath.Facing.UP,
    WorldMath.Facing.RIGHT,
    WorldMath.Facing.DOWN,
    WorldMath.Facing.LEFT,
]

func _screen_direction(facing: WorldMath.Facing) -> Vector2:
    match facing:
        WorldMath.Facing.UP:
            return Vector2(0, -1)
        WorldMath.Facing.RIGHT:
            return Vector2(1, 0)
        WorldMath.Facing.DOWN:
            return Vector2(0, 1)
    return Vector2(-1, 0)

## Contract-owned region table for the active map. The guard below fails
## explicitly if the API ever disappears, instead of erroring at parse time.
func _regions(map_id: GameRules.MapId) -> Array:
    var script: GDScript = load(
        "res://scripts/world/world_contract.gd"
        if map_id == GameRules.MapId.FARM
        else "res://scripts/world/town_contract.gd"
    )
    if not script.has_method("interact_regions"):
        fail_test("interact_regions() missing on %s — HPA-743 red-first seam (Task 2)" % script.resource_path)
        return []
    return script.call("interact_regions")

## Built once per map: the position probes call this for every candidate, and
## the contracts' tables never change during a run.
var _collider_cache := {}

func _collider_footprints(map_id: GameRules.MapId) -> Array:
    if not _collider_cache.has(map_id):
        _collider_cache[map_id] = _build_collider_footprints(map_id)
    return _collider_cache[map_id]

func _build_collider_footprints(map_id: GameRules.MapId) -> Array:
    if map_id == GameRules.MapId.FARM:
        var farm_rects: Array = []
        for y in WorldContract.MAP_SIZE.y:
            for x in WorldContract.MAP_SIZE.x:
                if WorldContract.blocks_movement(Vector2i(x, y)):
                    farm_rects.append(Rect2(x, y, 1, 1))
        for entry in WorldContract.blocking_props():
            farm_rects.append(entry["footprint"])
        farm_rects.append_array(WorldContract.fence_footprints())
        return farm_rects + WorldContract.perimeter_footprints(WorldContract.MAP_SIZE)
    var town_rects: Array = TerrainTable.collision_rects(
        TownContract.MAP_SIZE, Callable(TownContract, "blocks_movement")
    )
    for entry in TownContract.blocking_props():
        town_rects.append(entry["footprint"])
    return (
        town_rects
        + TownContract.villager_footprints()
        + WorldContract.perimeter_footprints(TownContract.MAP_SIZE)
    )

func _probe_collides(map_id: GameRules.MapId, position: Vector2) -> bool:
    var logical_center := WorldMath.world_to_grid(position)
    var probe := WorldMath.centered_player_footprint_polygon(logical_center)
    # The perimeter bands are finite, so a footprint that clears them is not
    # automatically free: it may stand outside the playable map entirely.
    var map_size: Vector2i = (
        WorldContract.MAP_SIZE if map_id == GameRules.MapId.FARM else TownContract.MAP_SIZE
    )
    var half := Vector2.ONE * WorldContract.PLAYER_HALF_EXTENT
    var logical_footprint := Rect2(logical_center - half, half * 2.0)
    if not Rect2(Vector2.ZERO, Vector2(map_size)).encloses(logical_footprint):
        return true
    for footprint in _collider_footprints(map_id):
        if not Geometry2D.intersect_polygons(probe, WorldMath.footprint_to_polygon(footprint)).is_empty():
            return true
    return false

## Reference nearest point on a footprint's projected boundary, edge by edge,
## exactly the way the pure WorldMath helper must be implemented.
func _closest_contact_point(footprint: Rect2, position: Vector2) -> Vector2:
    var polygon := WorldMath.footprint_to_polygon(footprint)
    var best := Vector2.ZERO
    var best_distance := INF
    for index in polygon.size():
        var candidate := Geometry2D.get_closest_point_to_segment(
            position, polygon[index], polygon[(index + 1) % polygon.size()]
        )
        var distance := position.distance_to(candidate)
        if distance < best_distance:
            best_distance = distance
            best = candidate
    return best

## One row per projected footprint edge (logical side N/E/S/W) with the
## outward screen normal and the positive/negative-dot facings for it.
func _face_rows(footprint: Rect2) -> Array:
    var polygon := WorldMath.footprint_to_polygon(footprint)
    var sides := ["N", "E", "S", "W"]
    var rows := []
    for index in 4:
        var edge_start: Vector2 = polygon[index]
        var edge_end: Vector2 = polygon[(index + 1) % 4]
        var edge_direction := (edge_end - edge_start).normalized()
        var normal := Vector2(edge_direction.y, -edge_direction.x)
        if normal.dot(WorldMath.grid_to_world(footprint.get_center()) - (edge_start + edge_end) * 0.5) > 0.0:
            normal = -normal
        var positive: Array = []
        var negative: Array = []
        for facing in _ALL_FACINGS:
            if _screen_direction(facing).dot(-normal) > 0.0:
                positive.append(facing)
            else:
                negative.append(facing)
        rows.append({
            "side": sides[index],
            "edge_start": edge_start,
            "edge_end": edge_end,
            "midpoint": (edge_start + edge_end) * 0.5,
            "normal": normal,
            "positive": positive,
            "negative": negative,
        })
    return rows

## Drives a real physics push into the face until the player collision-stops.
func _push_until_stopped(world: WorldShell, direction: Vector2, frames := 12) -> void:
    var player := world.player
    var push := direction.normalized() * 480.0
    for _frame in frames:
        await get_tree().physics_frame
        player.velocity = push
        player.move_and_slide()
    player.velocity = Vector2.ZERO

## Finds a free probe start on the face's outward ray, pushes into the face,
## and validates that the real collision stop is in near-contact reach.
func _contact_stop(world: WorldShell, map_id: GameRules.MapId, footprint: Rect2, row: Dictionary) -> Dictionary:
    var midpoint: Vector2 = row["midpoint"]
    var normal: Vector2 = row["normal"]
    for start_distance: float in [12.0, 16.0, 20.0, 26.0, 32.0, 40.0, 48.0]:
        var start := midpoint + normal * start_distance
        if _probe_collides(map_id, start):
            continue
        world.player.global_position = start
        world.player.velocity = Vector2.ZERO
        await _push_until_stopped(world, -normal)
        var stop: Vector2 = world.player.global_position
        var stop_contact := _closest_contact_point(footprint, stop)
        if stop.distance_to(stop_contact) > CONTACT_REACH_PX:
            return {"ok": false}
        # A slice set into a wall has no open side face: the push slides round
        # the building and ends against another face, so only a stop that
        # touches the pushed face itself counts for this row.
        var face_contact := Geometry2D.get_closest_point_to_segment(stop, row["edge_start"], row["edge_end"])
        if face_contact.distance_to(stop_contact) > 1.0:
            return {"ok": false}
        return {"ok": true, "stop": stop}
    return {"ok": false}

## Spec replica of Decision 1: nearest region within inclusive reach
## (distance <= 14) whose inward dot is positive (contract order breaks
## ties); empty (null) when a region is within reach but none is faced;
## exact raw-target match is the compatibility fallback only when no region
## is within reach and the raw target's own contact is faced.
func _expected_resolution(
    world: WorldShell,
    position: Vector2,
    facing: WorldMath.Facing,
    regions: Array,
) -> Variant:
    var best: Variant = null
    var best_distance := INF
    var any_within_reach := false
    for region in regions:
        var contact := _closest_contact_point(region["footprint"], position)
        var distance := position.distance_to(contact)
        if distance > CONTACT_REACH_PX:
            continue
        any_within_reach = true
        if _screen_direction(facing).dot(contact - position) > 0.0 and distance < best_distance:
            best = region["cell"]
            best_distance = distance
    if best != null:
        return best
    if any_within_reach:
        return null
    var raw: Variant = WorldMath.target_cell(
        WorldMath.world_to_grid(position), facing, world._map.map_size()
    )
    if raw == null or world._interactable(raw).is_empty():
        return null
    for region in regions:
        if region["cell"] == raw:
            var contact := _closest_contact_point(region["footprint"], position)
            if _screen_direction(facing).dot(contact - position) <= 0.0:
                return null
    return raw

func _resolver_cell(world: WorldShell) -> Variant:
    var resolved: Dictionary = world._resolve_interactable()
    return null if resolved.is_empty() else resolved["cell"]

## Synchronous pose change at an arbitrary world position: paint the raw
## diamond, then run the shell's process pass so the E-hint state is
## observable immediately (the await-free seam alongside _set_target()).
func _set_pose_and_process(world: WorldShell, position: Vector2, facing: WorldMath.Facing) -> void:
    var player := world.player
    player.global_position = position
    player.facing = facing
    player.velocity = Vector2.ZERO
    player.refresh_target()
    world._process(0.0)

func _assert_no_resolution_of(world: WorldShell, canonical: Vector2i) -> Variant:
    var got: Variant = _resolver_cell(world)
    assert_ne(got, canonical, "wrong-facing/backoff probe must not select the tested region")
    return got

## Backoff probe candidates: full-cell steps straight back along the face's
## outward direction first, then the nearest side/diagonal cells, so a
## blocked adjacent cell (neighbour props) never silently skips the
## required unobstructed empty-cell backoff.
func _backoff_offsets(outward: Vector2) -> Array:
    var offsets: Array = []
    for distance in [1, 2, 3]:
        offsets.append(outward * float(distance))
    for step in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
        if step != outward:
            offsets.append(step)
    for step in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
        offsets.append(step)
    return offsets

## First probe facing whose raw grid target misses the tested region, so the
## compatibility raw fallback can never legally select it from the backoff.
func _backoff_facing(world: WorldShell, position: Vector2, row: Dictionary, canonical: Vector2i) -> WorldMath.Facing:
    for facing: WorldMath.Facing in row["positive"] + row["negative"]:
        var raw: Variant = WorldMath.target_cell(
            WorldMath.world_to_grid(position), facing, world._map.map_size()
        )
        if raw == null or raw != canonical:
            return facing
    return row["positive"][0]

## Constant-derived region footprints — kept independent of the shipped
## interact_regions() so the separation guard below measures the contract
## constants directly (review-round-1 evidence).
func _evidence_region_footprints(map_id: GameRules.MapId) -> Array:
    if map_id == GameRules.MapId.FARM:
        return [
            WorldContract.house_door_contact_footprint(),
            WorldContract.SHIPPING_FOOTPRINT,
            WorldContract.TRUCK_FOOTPRINT,
            WorldContract.STONE_FOOTPRINT,
        ]
    return [
        TownContract.TRUCK_FOOTPRINT,
        TownContract.shop_contact_footprint(),
        TownContract.market_contact_footprint(),
    ] + Array(TownContract.villager_footprints())

## Minimum distance between two projected footprint polygons, vertex to edge
## in both directions (exact for convex polygons).
func _polygon_separation(a_footprint: Rect2, b_footprint: Rect2) -> float:
    var a := WorldMath.footprint_to_polygon(a_footprint)
    var b := WorldMath.footprint_to_polygon(b_footprint)
    var best := INF
    for pair in [[a, b], [b, a]]:
        var from: PackedVector2Array = pair[0]
        var to: PackedVector2Array = pair[1]
        for index in from.size():
            var vertex: Vector2 = from[index]
            for edge in to.size():
                var candidate := Geometry2D.get_closest_point_to_segment(
                    vertex, to[edge], to[(edge + 1) % to.size()]
                )
                best = minf(best, vertex.distance_to(candidate))
    return best

func _run_contact_table(world: WorldShell, map_id: GameRules.MapId, minimum_faces: int) -> void:
    var regions := _regions(map_id)
    var hud := world.hud
    var covered_faces := 0
    var skipped_faces := 0
    for region in regions:
        var canonical: Vector2i = region["cell"]
        var footprint: Rect2 = region["footprint"]
        var region_faces := 0
        var region_stop: Variant = null
        var region_facing: Variant = null
        for row in _face_rows(footprint):
            var stop_info := await _contact_stop(world, map_id, footprint, row)
            if not stop_info["ok"]:
                skipped_faces += 1
                continue
            var stop: Vector2 = stop_info["stop"]
            region_faces += 1
            if region_stop == null:
                region_stop = stop
                region_facing = row["positive"][0]
            for facing in row["positive"]:
                world.player.facing = facing
                world.player.velocity = Vector2.ZERO
                world.player.refresh_target()
                world._process(0.0)
                var expected: Variant = _expected_resolution(world, stop, facing, regions)
                assert_eq(
                    expected, canonical,
                    "%s %s contact must expect the canonical cell" % [canonical, row["side"]],
                )
                var got: Variant = _resolver_cell(world)
                assert_eq(got, expected, "%s %s resolver disagrees with the spec oracle" % [canonical, row["side"]])
                var label: String = world._interactable(canonical).get("label", "")
                assert_eq(
                    hud.prompt_text(), "[E] %s" % label,
                    "%s %s E hint label must agree with interact()" % [canonical, row["side"]],
                )
                var highlight := world.player.target_highlight
                assert_true(highlight.visible, "%s %s E hint diamond must be visible" % [canonical, row["side"]])
                assert_eq(highlight.points, WorldMath.cell_diamond(canonical))
                assert_eq(highlight.default_color, PlayerController.TARGET_NEUTRAL)
                var centre: Vector2 = world.get_viewport().get_canvas_transform() * WorldMath.grid_to_world(
                    Vector2(canonical) + Vector2(0.5, 0.5)
                )
                var prompt := _chrome(hud).get_node("Prompt") as Control
                assert_eq(
                    prompt.position, centre - Vector2(0, HudChrome.PROMPT_LIFT),
                    "%s %s prompt must anchor the canonical cell" % [canonical, row["side"]],
                )
            for facing in row["negative"]:
                world.player.facing = facing
                world.player.velocity = Vector2.ZERO
                world.player.refresh_target()
                world._process(0.0)
                var expected: Variant = _expected_resolution(world, stop, facing, regions)
                var got: Variant = _assert_no_resolution_of(world, canonical)
                assert_eq(got, expected, "%s %s negative facing disagrees with the spec oracle" % [canonical, row["side"]])
                if expected == null:
                    # Full-refusal pose: nothing within reach is faced.
                    var before := world._session.snapshot()
                    world.interact()
                    assert_eq(world._session.snapshot(), before, "refused E must not mutate the session")
                    assert_eq(hud.toast_text(), "Nothing to interact with.")
                    world._process(0.0)
            # Empty-cell backoff: straight back along the face's logical
            # outward direction first, then the nearest alternative empty
            # cells, so a blocked neighbour cell (Hana/market props) never
            # silently skips the required backoff probe.
            var backoff_steps := {"N": Vector2(0, -1), "E": Vector2(1, 0), "S": Vector2(0, 1), "W": Vector2(-1, 0)}
            var stop_logical: Vector2 = WorldMath.world_to_grid(stop)
            var backoff_position := Vector2.INF
            for offset: Vector2 in _backoff_offsets(backoff_steps[row["side"]]):
                var candidate := WorldMath.grid_to_world(stop_logical + offset)
                if _probe_collides(map_id, candidate):
                    continue
                # <= keeps an exactly-reachable candidate out of the backoff:
                # the mandated inclusive <=14px policy would still resolve it.
                if candidate.distance_to(_closest_contact_point(footprint, candidate)) <= CONTACT_REACH_PX:
                    continue
                backoff_position = candidate
                break
            assert_ne(
                backoff_position, Vector2.INF,
                "%s %s backoff must find an unobstructed empty cell out of the region's reach" % [canonical, row["side"]],
            )
            if backoff_position == Vector2.INF:
                continue
            var backoff_facing: WorldMath.Facing = _backoff_facing(world, backoff_position, row, canonical)
            world.player.global_position = backoff_position
            world.player.facing = backoff_facing
            world.player.velocity = Vector2.ZERO
            world.player.refresh_target()
            world._process(0.0)
            var backoff_expected: Variant = _expected_resolution(world, backoff_position, backoff_facing, regions)
            var backoff_got: Variant = _assert_no_resolution_of(world, canonical)
            assert_eq(
                backoff_got, backoff_expected,
                "%s %s backoff disagrees with the spec oracle" % [canonical, row["side"]],
            )
        assert_gt(
            region_faces, 0,
            "region %s has no physically reachable face — table is vacuous" % canonical,
        )
        covered_faces += region_faces
        # E hint agreement end to end: the anchored cell interact() opens.
        if canonical in [WorldContract.TRUCK_CELL, TownContract.TRUCK_CELL]:
            continue  # travel runs in the dedicated contact travel tests
        world.player.global_position = region_stop
        world.player.facing = region_facing
        world.player.velocity = Vector2.ZERO
        world.player.refresh_target()
        world._process(0.0)
        world.interact()
        var villager_index := TownContract.villager_at(canonical)
        if villager_index >= 0:
            assert_true(_panel(hud, "DialoguePanel").visible, "villager contact E must open dialogue")
        else:
            match canonical:
                WorldContract.HOUSE_DOOR_CELL:
                    assert_eq(
                        world._session.snapshot()["location"], GameRules.MapId.HOUSE,
                        "door contact E must walk inside",
                    )
                    assert_false(_panel(hud, "SleepPanel").visible)
                    world._use_door(HouseContract.DOOR_CELL)
                    assert_eq(world._session.snapshot()["location"], GameRules.MapId.FARM)
                WorldContract.SHIPPING_CELL:
                    assert_true(_panel(hud, "ShippingPanel").visible, "bin contact E must open shipping")
                TownContract.SHOP_CELL:
                    assert_true(_panel(hud, "ShopPanel").visible, "shop contact E must open the shop")
                TownContract.MARKET_CELL:
                    assert_true(hud.toast_text().contains("last day of the month"), "market contact E routes by day")
                    assert_false(_panel(hud, "MarketConfirmPanel").visible)
                WorldContract.STONE_CELL:
                    assert_true(_panel(hud, "StoryScenePanel").visible, "stone contact E must play its scene")
                    world._on_scene_acknowledged()
        hud.close_modals()
        assert_false(hud.has_blocking_modal())
        world._process(0.0)
    assert_gte(covered_faces, minimum_faces, "contact table must cover every reachable face")

func test_farm_contact_table_covers_every_reachable_face() -> void:
    var world := _world()
    if world == null:
        return
    # The boundary stone takes E only while its scene waits (HPA-958).
    var state := world._session.state()
    SeasonFixture.on_day(state, 32)
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    await _run_contact_table(world, GameRules.MapId.FARM, 8)

func test_town_contact_table_covers_every_reachable_face() -> void:
    var world := _world()
    if world == null:
        return
    await _drive_to_town(world)
    await _run_contact_table(world, GameRules.MapId.TOWN, 16)

func test_regions_stay_out_of_each_others_near_contact_reach() -> void:
    # Review-round-1 evidence for the nearest-candidate/tie request: no two
    # regions on either map ever sit within 2x reach of each other, so two
    # simultaneously eligible regions (nearest-wins or equal-distance tie
    # selection) are physically impossible and "nearest" cannot be
    # distinguished from "first eligible" by any legal pose. This guard
    # fails if a future region moves within the 28px budget of another,
    # which is the moment competing-candidate and equal-distance fixtures
    # must be added.
    for map_id: GameRules.MapId in [GameRules.MapId.FARM, GameRules.MapId.TOWN]:
        var footprints := _evidence_region_footprints(map_id)
        for i in footprints.size():
            for j in range(i + 1, footprints.size()):
                var separation := _polygon_separation(footprints[i], footprints[j])
                assert_gt(
                    separation, 2.0 * CONTACT_REACH_PX,
                    "%s regions %d and %d sit %.2fpx apart — two regions can share near-contact reach; add competing-candidate and equal-distance fixtures" % [
                        map_id, i, j, separation,
                    ],
                )

func test_shop_door_resolves_only_while_faced_and_never_leaks_to_a_far_villager() -> void:
    # The shop's contact slice sits in its +y face beside the door cell. At the
    # door the shop is the only region within reach: every inward facing opens
    # it and every other facing refuses. Facing LEFT the raw target is the door
    # cell under the feet (the shop's own cell), which the fallback's
    # own-contact check also refuses; DOWN's is the empty (23,9). Sato-san is
    # never a raw target here, so the dialogue check is only a guard. The
    # in-reach refusal branch itself is pinned by the unfaced-region test below.
    var world := _world()
    var hud := world.hud
    await _drive_to_town(world)
    var shop_slice := TownContract.shop_contact_footprint()
    var door_face: Dictionary = _face_rows(shop_slice)[2]
    var stop_info := await _contact_stop(world, GameRules.MapId.TOWN, shop_slice, door_face)
    assert_true(stop_info["ok"], "the shop door's street face must be physically reachable")
    if not stop_info["ok"]:
        return
    var stop: Vector2 = stop_info["stop"]
    assert_lt(
        stop.distance_to(_closest_contact_point(shop_slice, stop)), CONTACT_REACH_PX,
        "precondition: the farmer touches the shop front",
    )
    assert_gt(
        stop.distance_to(_closest_contact_point(TownContract.villager_footprint(0), stop)),
        CONTACT_REACH_PX,
        "precondition: Sato-san is beyond near-contact reach of the door",
    )
    for facing: WorldMath.Facing in door_face["positive"]:
        world.player.facing = facing
        world.player.refresh_target()
        world._process(0.0)
        assert_eq(_resolver_cell(world), TownContract.SHOP_CELL, "an inward facing resolves the shop")
    for facing: WorldMath.Facing in door_face["negative"]:
        world.player.facing = facing
        world.player.refresh_target()
        world._process(0.0)
        assert_null(_resolver_cell(world), "a facing away from the shop refuses at the door")
        var before := world._session.snapshot()
        world.interact()
        assert_eq(world._session.snapshot(), before, "the wrong-facing E must not mutate the session")
        assert_false(_panel(hud, "ShopPanel").visible)
        assert_false(_panel(hud, "DialoguePanel").visible)
        assert_eq(hud.toast_text(), "Nothing to interact with.")

func test_an_unfaced_region_in_reach_refuses_instead_of_falling_back_to_the_raw_target() -> void:
    # The resolver's refusal branch: a region within reach that the farmer does
    # not face makes E refuse, even when the raw target cell is itself a region
    # cell that would otherwise open through the fallback. At (23.5,10.5)
    # facing up the raw target is the shop's door cell, whose slice is out of
    # reach, so E opens the shop. A synthetic region just behind the farmer is
    # in reach but unfaced: E must then refuse and the shop stay closed.
    var world := _world()
    var hud := world.hud
    await _drive_to_town(world)
    var stand := WorldMath.grid_to_world(Vector2(23.5, 10.5))
    _set_pose_and_process(world, stand, WorldMath.Facing.UP)
    assert_eq(world.player.current_target_cell(), TownContract.SHOP_CELL, "precondition: the raw target is the shop door")
    assert_gt(
        stand.distance_to(_closest_contact_point(TownContract.shop_contact_footprint(), stand)),
        CONTACT_REACH_PX,
        "precondition: the shop's slice is out of reach, so only the raw-target fallback can open it",
    )
    assert_eq(_resolver_cell(world), TownContract.SHOP_CELL, "precondition: the raw-target fallback resolves the shop")

    var behind := {"cell": Vector2i(-9, -9), "footprint": Rect2(23.7, 10.7, 0.1, 0.1)}
    assert_lte(stand.distance_to(_closest_contact_point(behind["footprint"], stand)), CONTACT_REACH_PX, "precondition: the region behind is in reach")
    world._interact_regions.append(behind)
    world._process(0.0)
    assert_null(_resolver_cell(world), "an in-reach region the farmer does not face refuses instead of falling back")
    var before := world._session.snapshot()
    world.interact()
    assert_eq(world._session.snapshot(), before, "the refused E must not mutate the session")
    assert_false(_panel(hud, "ShopPanel").visible, "the raw-target shop must stay closed")
    assert_eq(hud.toast_text(), "Nothing to interact with.")

func test_hana_and_the_market_door_resolve_only_from_a_faced_contact() -> void:
    # Hana stands on the open plaza: pressed against any reachable face of hers,
    # an inward facing opens her and a facing away refuses (nothing else is in
    # reach). The market hall's door slice answers the same way.
    var world := _world()
    var hud := world.hud
    await _drive_to_town(world)

    var hana_footprint := TownContract.villager_footprint(2)
    var hana_face: Dictionary = {}
    var hana_stop := Vector2.ZERO
    for row: Dictionary in _face_rows(hana_footprint):
        var info := await _contact_stop(world, GameRules.MapId.TOWN, hana_footprint, row)
        if info["ok"]:
            hana_face = row
            hana_stop = info["stop"]
            break
    assert_false(hana_face.is_empty(), "one of Hana's faces must be physically reachable")
    if hana_face.is_empty():
        return
    world.player.global_position = hana_stop
    world.player.facing = hana_face["positive"][0]
    world.player.velocity = Vector2.ZERO
    world.player.refresh_target()
    world._process(0.0)
    assert_eq(_resolver_cell(world), TownContract.VILLAGER_CELLS[2], "an inward facing resolves Hana")
    world.interact()
    assert_true(_panel(hud, "DialoguePanel").visible, "E at Hana's contact opens Hana")
    hud.close_modals()
    world.player.facing = hana_face["negative"][0]
    world.player.refresh_target()
    world._process(0.0)
    assert_null(_resolver_cell(world), "turning away from Hana with nothing else in reach refuses")

    var market_slice := TownContract.market_contact_footprint()
    var market_face: Dictionary = _face_rows(market_slice)[1]
    var market_info := await _contact_stop(world, GameRules.MapId.TOWN, market_slice, market_face)
    assert_true(market_info["ok"], "the market door's open front must be physically reachable")
    if not market_info["ok"]:
        return
    var market_stop: Vector2 = market_info["stop"]
    for villager_index in 3:
        assert_gt(
            market_stop.distance_to(_closest_contact_point(TownContract.villager_footprint(villager_index), market_stop)),
            CONTACT_REACH_PX,
            "precondition: no resident is within reach of the market door",
        )
    world.player.facing = market_face["positive"][0]
    world.player.refresh_target()
    world._process(0.0)
    assert_eq(_resolver_cell(world), TownContract.MARKET_CELL, "an inward facing resolves the market")
    world.player.facing = market_face["negative"][0]
    world.player.refresh_target()
    world._process(0.0)
    assert_null(_resolver_cell(world), "the market within reach but faced away refuses")
    var before := world._session.snapshot()
    world.interact()
    assert_eq(world._session.snapshot(), before, "the wrong-facing market E must not mutate the session")
    assert_false(_panel(hud, "MarketConfirmPanel").visible)
    assert_eq(hud.toast_text(), "Nothing to interact with.")

func test_bin_contact_e_opens_shipping_while_space_keeps_the_raw_target() -> void:
    var world := _world()
    var hud := world.hud
    var session := world._session
    # The approved field fence at (21,19) seals the bin's west face, and the
    # bin now sits two cells from the patch, so the old E-over-farm-tile
    # overlap is geometrically impossible. Pin a real reachable face instead.
    var bin_rows := _face_rows(WorldContract.SHIPPING_FOOTPRINT)
    var stop_info := await _contact_stop(
        world, GameRules.MapId.FARM, WorldContract.SHIPPING_FOOTPRINT, bin_rows[0]
    )
    assert_true(stop_info["ok"], "the bin's north face must be physically reachable")
    if not stop_info["ok"]:
        return
    var stop: Vector2 = stop_info["stop"]
    world.player.facing = bin_rows[0]["positive"][0]
    world.player.velocity = Vector2.ZERO
    world.player.refresh_target()
    world._process(0.0)

    var contact := _closest_contact_point(WorldContract.SHIPPING_FOOTPRINT, stop)
    assert_lt(stop.distance_to(contact), CONTACT_REACH_PX, "precondition: touching the bin")
    var raw: Variant = world.player.current_target_cell()
    assert_true(raw != null, "precondition: the raw target exists")
    if raw != null:
        assert_false(
            WorldContract.FARM_PATCH.has_point(raw),
            "precondition: no farm tile overlaps this reachable bin pose",
        )

    # E owns the prompt and the diamond at the real contact, and E dispatch
    # resolves the canonical bin rather than the raw cell.
    assert_eq(hud.prompt_text(), "[E] Shipping")
    assert_eq(world.player.target_highlight.default_color, PlayerController.TARGET_NEUTRAL)
    assert_eq(
        world.player.target_highlight.points,
        WorldMath.cell_diamond(WorldContract.SHIPPING_CELL),
    )
    assert_eq(_resolver_cell(world), WorldContract.SHIPPING_CELL)
    world.interact()
    assert_true(_panel(hud, "ShippingPanel").visible, "E at the bin contact opens Shipping")
    hud.close_modals()
    assert_false(hud.has_blocking_modal())
    # Space has no farm tile at this pose: the canonical patch is elsewhere.
    var before := session.snapshot()
    world.use_target_action()
    assert_eq(session.snapshot(), before, "Space cannot farm from the bin contact")

    # Space farming stays available on a separately reachable patch cell.
    var patch_cell: Vector2i = WorldContract.farm_cells()[0]
    _set_target(world, patch_cell, WorldMath.Facing.UP)
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[Space] Till soil · 3 stamina")
    world.use_target_action()
    var index: int = WorldContract.farm_cells().find(patch_cell)
    assert_true(bool(session.snapshot()["farm"][index]["tilled"]), "Space tilled the patch cell")

func test_farm_regions_have_area_and_the_origin_never_interacts() -> void:
    var world := _world()
    var hud := world.hud
    for region in _regions(GameRules.MapId.FARM):
        assert_true(
            (region["footprint"] as Rect2).has_area(),
            "farm E region %s must keep a real footprint area" % region["cell"],
        )
    # The retired bed region was HOUSE_FOOTPRINT.intersection(bed cell), an
    # empty Rect2() at the logical origin. A pose within 14 px of the projected
    # origin, facing the zero vector, must not accidentally resolve or open the
    # bed: the real door slice lives at (23, 9.75..10).
    var origin := WorldMath.grid_to_world(Vector2.ZERO)
    _set_pose_and_process(world, origin + Vector2(0.0, 12.0), WorldMath.Facing.UP)
    assert_eq(
        WorldMath.closest_contact(origin + Vector2(0.0, 12.0), Rect2()).distance_to(
            origin + Vector2(0.0, 12.0)
        ),
        12.0,
        "precondition: the origin point would sit inside the retired empty-rect reach",
    )
    assert_null(_resolver_cell(world), "the empty origin rect must never resolve an interactable")
    var before := world._session.snapshot()
    world.interact()
    assert_eq(world._session.snapshot(), before, "the origin pose must not act on the bed")
    assert_false(_panel(hud, "SleepPanel").visible)
    assert_eq(hud.toast_text(), "Nothing to interact with.")

func test_bin_vertex_perpendicular_contact_refuses_despite_touching() -> void:
    var world := _world()
    var hud := world.hud
    # The bin's south vertex sits on the gate path with no flanking prop, so a
    # straight up-screen push stops with the contact vector pure screen-up and
    # RIGHT (screen +x) dots to exactly 0. Strict dot > 0 must refuse it — a
    # >= 0 comparison or a zero-distance acceptance path would resolve the bin
    # from this touching pose.
    # A vertex-perpendicular collision stop has an ambiguous slide normal, so
    # the physical stop would slide along one edge. The pose is placed on the
    # free gate-path cell exactly 14 px below the south vertex instead: the
    # vertex is the unique inclusive-reach contact and RIGHT is perpendicular.
    var south_vertex := WorldMath.footprint_to_polygon(WorldContract.SHIPPING_FOOTPRINT)[2]
    var stop := south_vertex + Vector2(0.0, CONTACT_REACH_PX)
    assert_false(_probe_collides(GameRules.MapId.FARM, stop))
    world.player.global_position = stop
    world.player.facing = WorldMath.Facing.RIGHT
    world.player.velocity = Vector2.ZERO
    world.player.refresh_target()
    world._process(0.0)
    var contact := _closest_contact_point(WorldContract.SHIPPING_FOOTPRINT, stop)
    assert_lte(
        stop.distance_to(contact),
        CONTACT_REACH_PX,
        "precondition: the vertex pose sits exactly on the inclusive contact reach",
    )
    assert_eq(
        WorldMath.grid_delta_to_world(WorldMath.TARGET_OFFSETS[WorldMath.Facing.RIGHT]).dot(contact - stop),
        0.0,
        "precondition: the stop pins the perpendicular vertex pose (RIGHT dot is exactly 0)",
    )
    var raw: Variant = world.player.current_target_cell()
    assert_true(
        raw != null and world._interactable(raw).is_empty(),
        "precondition: the raw fallback cannot select the bin from the vertex pose",
    )
    assert_null(_resolver_cell(world), "perpendicular (dot == 0) vertex contact must refuse despite touching")
    var before := world._session.snapshot()
    world.interact()
    assert_eq(world._session.snapshot(), before, "the perpendicular E must not mutate the session")
    assert_false(_panel(hud, "ShippingPanel").visible)
    assert_eq(hud.toast_text(), "Nothing to interact with.")

## The bed door slice region; an empty rect trips the callers' explicit
## non-empty precondition assert instead of erroring.
func _house_door_slice() -> Rect2:
    for region in WorldContract.interact_regions():
        if region["cell"] == WorldContract.HOUSE_DOOR_CELL:
            return region["footprint"]
    return Rect2()

func test_resolver_reach_boundary_is_inclusive_without_raw_masking() -> void:
    var world := _world()
    # Straight-down poses from the bed door slice's screen-bottom vertex keep
    # it the unique closest contact at exactly the probed distance, so the
    # resolver's inclusive <= 14 gap is pinned at 13.9999 / exactly 14.0 /
    # 14.001 projected pixels — switching the comparison to exclusive (< 14)
    # fails the exactly-14 case, a wider reach fails the 14.001 case.
    var slice := _house_door_slice()
    assert_gt(slice.get_area(), 0.0, "precondition: the bed door slice region exists")
    var south := WorldMath.footprint_to_polygon(slice)[2]
    for distance: float in [13.9999, 14.0, 14.001]:
        var position := south + Vector2(0, distance)
        var contact := WorldMath.closest_contact(position, slice)
        assert_almost_eq(contact, south, Vector2(0.0001, 0.0001), "precondition: the bottom vertex is the closest contact")
        if distance == 14.0:
            assert_eq(position.distance_to(south), 14.0, "precondition: the boundary distance is float-exact")
        _set_pose_and_process(world, position, WorldMath.Facing.UP)
        # The raw fallback's only candidate here is a plain path cell, never
        # the bed: it cannot mask the contact result at any of the distances.
        var raw: Variant = world.player.current_target_cell()
        assert_true(
            raw != null and world._interactable(raw).is_empty(),
            "raw fallback cannot select the tested bed at distance %s" % distance,
        )
        if distance > 14.0:
            assert_null(_resolver_cell(world), "just outside 14 projected px must refuse")
        else:
            assert_eq(_resolver_cell(world), WorldContract.HOUSE_DOOR_CELL, "inside/at the inclusive 14 px reach must resolve the door")

func test_raw_fallback_never_resolves_an_interactable_behind_the_player() -> void:
    # The target can be the tile under the feet, and the bed's canonical cell
    # is the walkable step in front of the door. Backing off the step just
    # past contact reach while facing away must not open Sleep.
    var world := _world()
    var slice := _house_door_slice()
    assert_gt(slice.get_area(), 0.0, "precondition: the bed door slice region exists")
    var retreat := WorldMath.grid_to_world(Vector2(23.025, 10.475))
    assert_false(_probe_collides(GameRules.MapId.FARM, retreat), "precondition: the door step is free")
    assert_gt(
        retreat.distance_to(WorldMath.closest_contact(retreat, slice)), CONTACT_REACH_PX,
        "precondition: the door is out of contact reach",
    )
    _set_pose_and_process(world, retreat, WorldMath.Facing.DOWN)
    assert_eq(
        world.player.current_target_cell(), WorldContract.HOUSE_DOOR_CELL,
        "precondition: the raw target is the door step under the feet",
    )
    assert_null(_resolver_cell(world), "the bed behind the player must not resolve")
    var before := world._session.snapshot()
    world.interact()
    assert_eq(world._session.snapshot(), before)
    assert_false(_panel(world.hud, "SleepPanel").visible, "facing away from the door must not open Sleep")
    # Facing the door from the step, still out of contact reach, the raw
    # fallback keeps resolving the bed.
    var facing_door := WorldMath.grid_to_world(Vector2(23.7, 10.7))
    _set_pose_and_process(world, facing_door, WorldMath.Facing.UP)
    assert_gt(
        facing_door.distance_to(WorldMath.closest_contact(facing_door, slice)), CONTACT_REACH_PX,
        "precondition: the door is out of contact reach",
    )
    assert_eq(world.player.current_target_cell(), WorldContract.HOUSE_DOOR_CELL)
    assert_eq(_resolver_cell(world), WorldContract.HOUSE_DOOR_CELL, "facing the door from the step resolves the door")

func test_resolver_rejects_coincident_contact_without_zero_distance_path() -> void:
    var world := _world()
    # Coincident player/contact position (standing exactly on the bed door
    # slice's south vertex): contact - position is the zero vector, so no
    # facing can dot positive and no zero-distance acceptance path may
    # shortcut the strict facing rule.
    var slice := _house_door_slice()
    assert_gt(slice.get_area(), 0.0, "precondition: the bed door slice region exists")
    var south := WorldMath.footprint_to_polygon(slice)[2]
    var contact := WorldMath.closest_contact(south, slice)
    assert_almost_eq(contact, south, Vector2(0.0001, 0.0001), "precondition: the player stands on the boundary")
    assert_eq(south.distance_to(contact), 0.0, "precondition: the contact is coincident (distance 0)")
    _set_pose_and_process(world, south, WorldMath.Facing.DOWN)
    var raw: Variant = world.player.current_target_cell()
    assert_true(
        raw != null and world._interactable(raw).is_empty(),
        "precondition: the raw fallback cannot select the bed from the coincident pose",
    )
    assert_null(_resolver_cell(world), "coincident contact must refuse: the dot is 0 for every facing")

func test_process_transitions_e_hint_farming_idle_without_stale_highlight() -> void:
    var world := _world()
    var hud := world.hud
    var highlight := world.player.target_highlight
    # E hint at a real bin face (the north face, faced down-screen). Every
    # state change below is synchronous, so _process alone must re-render the
    # hint — no _update_target() repaint.
    var bin_rows := _face_rows(WorldContract.SHIPPING_FOOTPRINT)
    var stop_info := await _contact_stop(
        world, GameRules.MapId.FARM, WorldContract.SHIPPING_FOOTPRINT, bin_rows[0]
    )
    assert_true(stop_info["ok"], "the bin's north face must be physically reachable")
    if not stop_info["ok"]:
        return
    world.player.facing = bin_rows[0]["positive"][0]
    world.player.velocity = Vector2.ZERO
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[E] Shipping")
    assert_true(highlight.visible)
    assert_eq(highlight.points, WorldMath.cell_diamond(WorldContract.SHIPPING_CELL))
    assert_eq(highlight.default_color, PlayerController.TARGET_NEUTRAL)

    # E hint -> idle: turning away leaves the raw target as a plain cell; the
    # process pass must repaint the raw neutral diamond and hide the prompt.
    world.player.facing = WorldMath.Facing.UP
    world._process(0.0)
    var raw: Variant = world.player.current_target_cell()
    assert_true(raw != null, "turning up keeps a raw target")
    assert_eq(hud.prompt_text(), "")
    assert_eq(highlight.default_color, PlayerController.TARGET_NEUTRAL)
    assert_eq(highlight.points, WorldMath.cell_diamond(raw), "the raw diamond replaces the E diamond")

    # idle -> farming: a real patch stand paints the farming hint.
    var patch_cell: Vector2i = WorldContract.farm_cells()[0]
    _set_target(world, patch_cell, WorldMath.Facing.UP)
    world._process(0.0)
    assert_true(hud.prompt_text().begins_with("[Space]"))
    assert_eq(highlight.default_color, PlayerController.TARGET_VALID)
    assert_eq(highlight.points, WorldMath.cell_diamond(patch_cell))

    # farming -> idle from a clear empty spot: neutral diamond on the raw
    # target, prompt hidden, no stale E diamond anywhere.
    _set_target(world, Vector2i(24, 12), WorldMath.Facing.DOWN)
    world._process(0.0)
    assert_eq(hud.prompt_text(), "")
    assert_eq(highlight.default_color, PlayerController.TARGET_NEUTRAL)
    assert_eq(highlight.points, WorldMath.cell_diamond(world.player.current_target_cell()))

func test_process_recovers_highlight_from_null_raw_target_to_physical_e_hint() -> void:
    var world := _world()
    var hud := world.hud
    var highlight := world.player.target_highlight
    # Farm north-west corner facing UP: the raw target is null and the
    # diamond is hidden.
    _set_pose_and_process(world, WorldMath.grid_to_world(Vector2(0.5, 0.5)), WorldMath.Facing.UP)
    assert_null(world.player.current_target_cell())
    assert_false(highlight.visible)
    assert_eq(hud.prompt_text(), "")
    # A real bin north-face contact can only be reached with a face; the
    # process pass alone must un-hide the diamond through the E-hint branch
    # after the null-raw pose.
    var bin_rows := _face_rows(WorldContract.SHIPPING_FOOTPRINT)
    var stop_info := await _contact_stop(
        world, GameRules.MapId.FARM, WorldContract.SHIPPING_FOOTPRINT, bin_rows[0]
    )
    assert_true(stop_info["ok"], "the bin's north face must be physically reachable")
    if not stop_info["ok"]:
        return
    world.player.facing = bin_rows[0]["positive"][0]
    world.player.velocity = Vector2.ZERO
    world._process(0.0)
    var stop: Vector2 = world.player.global_position
    var contact := _closest_contact_point(WorldContract.SHIPPING_FOOTPRINT, stop)
    assert_lt(
        stop.distance_to(contact),
        CONTACT_REACH_PX,
        "precondition: the bin is in near-contact reach",
    )
    assert_gt(
        _screen_direction(bin_rows[0]["positive"][0]).dot(contact - stop),
        0.0,
        "precondition: the chosen facing sees the bin contact",
    )
    assert_eq(hud.prompt_text(), "[E] Shipping")
    assert_true(highlight.visible, "the E hint must un-hide the diamond after a null raw target")
    assert_eq(highlight.points, WorldMath.cell_diamond(WorldContract.SHIPPING_CELL))
    assert_eq(highlight.default_color, PlayerController.TARGET_NEUTRAL)
    var centre: Vector2 = world.get_viewport().get_canvas_transform() * WorldMath.grid_to_world(
        Vector2(WorldContract.SHIPPING_CELL) + Vector2(0.5, 0.5)
    )
    var prompt := _chrome(hud).get_node("Prompt") as Control
    assert_eq(prompt.position, centre - Vector2(0, HudChrome.PROMPT_LIFT))

func test_shop_contact_panel_submit_re_resolves_canonical_shop_cell() -> void:
    var world := _world()
    var hud := world.hud
    var session := world._session
    # Restore the richer wallet BEFORE driving: location is deliberately
    # transient, so restore_state() resets the session to the farm while the
    # shell still stands in town, and the authoritative buy guard would
    # refuse every submit.
    var state := session.state()
    state["money"] = 25000
    assert_true(session.restore_state(state))
    world._refresh_from_session()
    await _drive_to_town(world)
    var shop_slice := TownContract.shop_contact_footprint()
    var stop_info := await _contact_stop(world, GameRules.MapId.TOWN, shop_slice, _face_rows(shop_slice)[2])
    assert_true(stop_info["ok"], "the shop's south face must be physically reachable")
    if not stop_info["ok"]:
        return
    world.player.facing = WorldMath.Facing.UP
    world.player.velocity = Vector2.ZERO
    world.player.refresh_target()
    world._process(0.0)
    # E opens the real shop from the physical contact.
    world.interact()
    assert_true(_panel(hud, "ShopPanel").visible, "E at the shop contact opens the shop on the first press")
    hud.close_modals()
    # The panel submit re-resolves at the frozen contact pose and dispatches
    # through the canonical shop cell.
    var money_before: int = session.snapshot()["money"]
    var turnips_before := int(session.snapshot()["seeds"].get(&"turnip", 0))
    hud.open_shop()
    hud.buy_requested.emit(GameRules.CropKind.TURNIP, 1)
    assert_eq(
        int(session.snapshot()["money"]),
        money_before - GameRules.seed_price(GameRules.CropKind.TURNIP),
        "the contact-pose submit must buy through the canonical shop cell",
    )
    assert_eq(int(session.snapshot()["seeds"].get(&"turnip", 0)), turnips_before + 1)
    hud.tool_requested.emit(&"efficient_can")
    assert_true(
        session.snapshot()["owned_tools"].has(&"efficient_can"),
        "the contact-pose submit must upgrade through the canonical shop cell",
    )
    assert_eq(int(session.snapshot()["money"]), money_before - GameRules.seed_price(GameRules.CropKind.TURNIP) - 20000)
    hud.close_modals()
    assert_false(hud.has_blocking_modal())

func test_bin_contact_panel_submit_deposits_into_the_canonical_bin() -> void:
    var world := _world()
    var hud := world.hud
    var session := world._session
    var cell: Vector2i = WorldContract.farm_cells()[0]
    _grow_mature_turnip(world, cell)
    assert_eq(session.harvest(cell), GameRules.CommandCode.CROP_HARVESTED)
    # The harvest fires S2; the bin flow below uses the live HUD, so the
    # scene waits no longer.
    assert_eq(session.acknowledge_scene(), GameRules.CommandCode.SCENE_ACKNOWLEDGED)
    var bin_rows := _face_rows(WorldContract.SHIPPING_FOOTPRINT)
    var stop_info := await _contact_stop(world, GameRules.MapId.FARM, WorldContract.SHIPPING_FOOTPRINT, bin_rows[0])
    assert_true(stop_info["ok"], "the bin's north face must be physically reachable")
    if not stop_info["ok"]:
        return
    world.player.facing = bin_rows[0]["positive"][0]
    world.player.velocity = Vector2.ZERO
    world.player.refresh_target()
    world._process(0.0)
    # E opens the real shipping panel from the physical contact.
    world.interact()
    assert_true(_panel(hud, "ShippingPanel").visible, "E at the bin contact opens shipping on the first press")
    hud.close_modals()
    # The deposit submit re-resolves at the frozen contact pose: the raw
    # target here is a farm tile, not the bin, so only the resolver can own it.
    hud.open_shipping()
    hud.ship_requested.emit(&"turnip", 1)
    var snapshot := session.snapshot()
    assert_eq(int(snapshot["harvested"].get(&"turnip", 0)), 0, "the turnip left the inventory")
    assert_eq(int(snapshot["pending_shipment"].get(&"turnip", 0)), 1, "the turnip landed in the canonical bin")
    hud.close_modals()

func test_workbench_contact_opens_crafting_and_enter_crafts_at_the_canonical_bench() -> void:
    var world := _world()
    var hud := world.hud
    var session := world._session
    var state := session.state()
    state["bag"] = {&"turnip_seeds": 3, &"bamboo": 3}
    state["warehouse"] = {&"bamboo": 5}
    assert_true(session.restore_state(state))
    world._refresh_from_session()
    var bench_rows := _face_rows(WorldContract.WORKBENCH_FOOTPRINT)
    var reached := false
    for row in bench_rows:
        var stop_info := await _contact_stop(world, GameRules.MapId.FARM, WorldContract.WORKBENCH_FOOTPRINT, row)
        if not stop_info["ok"]:
            continue
        reached = true
        world.player.facing = row["positive"][0]
        break
    assert_true(reached, "some workbench face must be physically reachable")
    if not reached:
        return
    world.player.velocity = Vector2.ZERO
    world.player.refresh_target()
    world._process(0.0)
    assert_eq(_resolver_cell(world), WorldContract.WORKBENCH_CELL)
    world.interact()
    var panel := _panel(hud, "WorkbenchPanel") as WorkbenchPanel
    assert_true(panel.visible, "E at the workbench opens the crafting screen")
    assert_true(hud.has_blocking_modal(), "the workbench pauses the world and clock")
    assert_eq(panel.row_state(&"bamboo_basket")["chips"], ["8 / 4"])
    var minutes := int(session.snapshot()["time_minutes"])
    await _press_panel_action("panel_max")
    assert_eq(panel.selected_quantity(), 2)
    for pressed in [true, false]:
        var key := InputEventKey.new()
        key.keycode = KEY_ENTER
        key.physical_keycode = KEY_ENTER
        key.pressed = pressed
        get_viewport().push_input(key)
    await get_tree().process_frame
    var snapshot := session.snapshot()
    assert_eq(ItemRules.count_in(snapshot["bag"], &"bamboo_basket"), 2, "two baskets in the bag")
    assert_eq(ItemRules.count_in(snapshot["bag"], &"bamboo"), 0, "the bag's bamboo went first")
    assert_eq(ItemRules.count_in(snapshot["warehouse"], &"bamboo"), 0)
    assert_eq(int(snapshot["time_minutes"]), minutes + 60)
    assert_true(panel.visible, "the screen stays open for the next craft")
    assert_eq(panel.row_state(&"bamboo_basket")["chips"], ["0 / 4"], "the screen re-renders")
    hud.close_modals()
    assert_false(hud.has_blocking_modal())

func test_house_door_then_bed_contact_submit_sleeps_through_the_house_bed() -> void:
    # The isolated repository fixture pins the save half of the effect: the
    # contact-pose sleep must advance the day AND persist the morning.
    var repository := SaveRepository.new(OVERNIGHT_SAVE_PATH)
    var world := _configured_world(null, repository)
    if world == null:
        return
    var hud := world.hud
    var session := world._session
    # The bed's door slice faces the yard: standing at the door and facing UP
    # is the physical contact the raw grid can never express.
    var bed_slice := _house_door_slice()
    var bed_rows := _face_rows(bed_slice)
    var stop_info := await _contact_stop(
        world, GameRules.MapId.FARM, bed_slice, bed_rows[2],
    )
    assert_true(stop_info["ok"], "the house door slice's yard face must be physically reachable")
    if not stop_info["ok"]:
        return
    world.player.facing = WorldMath.Facing.UP
    world.player.velocity = Vector2.ZERO
    world.player.refresh_target()
    world._process(0.0)
    world.interact()
    assert_eq(session.snapshot()["location"], GameRules.MapId.HOUSE, "E at the house door walks inside")
    assert_false(_panel(hud, "SleepPanel").visible, "the door opens no sleep card")
    await _stand_at_bed(world)
    world.interact()
    assert_true(_panel(hud, "SleepPanel").visible, "E at the futon opens sleep on the first press")
    hud.close_modals()
    hud.open_sleep_confirmation()
    hud.sleep_requested.emit()
    assert_eq(int(session.snapshot()["day"]), 2, "the contact-pose submit must sleep through the bed cell")
    assert_true(_panel(hud, "MorningSummaryPanel").visible)
    # Original day/time/save effects: the new morning starts fresh and is
    # written through the repository.
    var loaded := repository.load()
    assert_eq(loaded["status"], &"loaded", "the contact sleep must persist the morning")
    if loaded["status"] == &"loaded":
        var saved_state: Dictionary = loaded["state"]
        assert_eq(SessionStateValidator.state_error(saved_state), "")
        assert_eq(int(saved_state["day"]), 2)
        assert_eq(int(saved_state["time_minutes"]), GameRules.DAY_START_MINUTES)

func test_market_day_contact_confirm_holds_the_market_and_saves_the_morning() -> void:
    # The isolated repository fixture pins the save half of the market: the
    # next morning must be persisted once, through the repository.
    var repository := SaveRepository.new(OVERNIGHT_SAVE_PATH)
    var world := _configured_world(null, repository)
    if world == null:
        return
    var session := world._session
    var hud := world.hud
    var state := session.state()
    state["day"] = MARKET_DAY
    var weather_history: Array = []
    for _day in MARKET_DAY:
        weather_history.append(&"sunny")
    state["weather_history"] = weather_history
    assert_true(session.restore_state(state))
    world._refresh_from_session()
    await _drive_to_town(world)
    var market_slice := TownContract.market_contact_footprint()
    var stop_info := await _contact_stop(world, GameRules.MapId.TOWN, market_slice, _face_rows(market_slice)[1])
    assert_true(stop_info["ok"], "the market's door face must be physically reachable")
    if not stop_info["ok"]:
        return
    world.player.facing = WorldMath.Facing.UP
    world.player.velocity = Vector2.ZERO
    world.player.refresh_target()
    world._process(0.0)
    world.interact()
    assert_true(_panel(hud, "MarketConfirmPanel").visible, "E at the market-day contact opens the confirmation")
    hud.market_confirmed.emit()
    assert_eq(
        int(session.snapshot()["day"]),
        MARKET_DAY + 1,
        "the contact-pose confirm must dispatch through the canonical market cell",
    )
    assert_true(_panel(hud, "MonthReportPanel").visible)
    assert_false(world._world_input_enabled)
    var loaded := repository.load()
    assert_eq(loaded["status"], &"loaded", "the market must persist the next morning")
    if loaded["status"] == &"loaded":
        var saved_state: Dictionary = loaded["state"]
        assert_eq(SessionStateValidator.state_error(saved_state), "")
        assert_eq(int(saved_state["day"]), MARKET_DAY + 1)
        assert_not_null(saved_state["pending_morning_summary"]["month_shipped"])

func test_farm_truck_contact_e_drives_to_town() -> void:
    var world := _world()
    var truck_rows := _face_rows(WorldContract.TRUCK_FOOTPRINT)
    var stop_info := await _contact_stop(world, GameRules.MapId.FARM, WorldContract.TRUCK_FOOTPRINT, truck_rows[3])
    assert_true(stop_info["ok"], "the truck's west face must be physically reachable")
    if not stop_info["ok"]:
        return
    world.player.facing = WorldMath.Facing.RIGHT
    world.player.velocity = Vector2.ZERO
    world.player.refresh_target()
    world._process(0.0)
    assert_eq(world.hud.prompt_text(), "[E] Kei truck")
    var minutes_before: int = world._session.snapshot()["time_minutes"]
    _start_drive(world, GameRules.MapId.TOWN)
    assert_true(_travel_overlay(world.hud).visible, "Enter on the truck card opens the travel overlay")
    _finish_travel(world.hud)
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.TOWN)
    assert_eq(
        int(world._session.snapshot()["time_minutes"]),
        minutes_before + GameRules.TRAVEL_MINUTES,
        "the contact travel must charge the original 30-minute drive",
    )


## ---- HPA-743 shared per-sprite foreground fade (player_occluder group) ----

const FARM_OCCLUDER_NAMES := [
    "House",
    "Persimmon",
    "Well",
    "ToolShed",
    "Shipping",
    "Scarecrow",
    "Storehouse",
    "BuildBoard",
    "Shrine",
    "Truck",
    "Mailbox",
    "VillageSign",
    "VendingMachine",
    "Greenhouse",
    "FruitTree1",
    "FruitTree2",
    "FruitTree3",
    "FruitTree4",
    "FruitTree5",
    "FruitTree6",
    "FruitTree7",
    "FruitTree8",
    "FruitTree9",
    "Camphor",
]
const FARM_NON_OCCLUDER_NAMES := [
    "Workbench",
    "Crates",
    "StoneLanternA",
    "StoneLanternB",
    "Compost",
    "RainBarrel",
    "Jizo",
    "UtilityPole1",
    "RockMeadow3",
    "Bush3",
]
const TOWN_OCCLUDER_NAMES := ["Station", "SeedShop", "Cafe", "MarketHall", "Truck"]
const TOWN_NON_OCCLUDER_NAMES := [
    "VillagerShopkeeper",
    "VillagerFarmer",
    "VillagerResident",
]

func _occluder_root(world: WorldShell, prop_name: String) -> Node2D:
    return world._map.find_child(prop_name, true, false) as Node2D

func _occluder_sprite(world: WorldShell, prop_name: String) -> Sprite2D:
    var root := _occluder_root(world, prop_name)
    if root == null:
        return null
    return root.get_node("Sprite2D") as Sprite2D

func _set_pose(world: WorldShell, position: Vector2, facing := WorldMath.Facing.DOWN) -> void:
    world.player.global_position = position
    world.player.facing = facing

func _test_sprite_bounds(sprite: Sprite2D) -> Rect2:
    var rect := sprite.get_rect()
    var transform := sprite.get_global_transform()
    var bounds := Rect2(transform * rect.position, Vector2.ZERO)
    bounds = bounds.expand(transform * (rect.position + Vector2(rect.size.x, 0.0)))
    bounds = bounds.expand(transform * (rect.position + rect.size))
    bounds = bounds.expand(transform * (rect.position + Vector2(0.0, rect.size.y)))
    return bounds

## Godot draws Y-sorted siblings in ascending Y order at equal Z, so
## equal-parent sort keys at equal Z pin the actual draw order — not just
## coordinates.
func _assert_y_sorted_with_player(world: WorldShell, sort_node: Node2D, label: String) -> void:
    var entities := world._map.get_node("Entities") as Node2D
    assert_true(entities.y_sort_enabled, "Entities draws its children Y-sorted")
    assert_same(sort_node.get_parent(), entities, "%s sorts as an Entities child" % label)
    assert_same(world.player.get_parent(), entities, "the player sorts as an Entities child")
    assert_eq(sort_node.z_index, world.player.z_index, "%s shares the player Z layer so Y decides" % label)
    assert_eq(sort_node.z_as_relative, world.player.z_as_relative, "%s shares the player Z relativity" % label)

## The renderer Y-sorts the interpolated, pixel-snapped player, which trails
## its physics pose by up to one physics tick of movement: a front-face proxy
## must sort strictly behind even that lagging, snapped pose.
func _assert_front_sort_clears_render_lag(world: WorldShell, sort_proxy: Node2D, label: String) -> void:
    var tick_step := WorldContract.MOVE_SPEED / Engine.physics_ticks_per_second
    var lagging_key := floorf(world.player.position.y - tick_step + 0.5)
    var proxy_y := sort_proxy.position.y
    assert_lt(
        maxf(proxy_y, floorf(proxy_y + 0.5)), lagging_key,
        "%s front sort must clear the interpolated player's one-tick lag" % label,
    )

func test_front_sort_margin_covers_a_physics_tick_plus_snap() -> void:
    var tick_step := WorldContract.MOVE_SPEED / Engine.physics_ticks_per_second
    assert_gt(WorldShell.FRONT_SORT_MARGIN, tick_step + 1.0)

func _assert_pose_overlaps(world: WorldShell, prop_name: String) -> void:
    var prop_sprite := _occluder_sprite(world, prop_name)
    assert_true(
        ArtCover.covers(prop_sprite, world.player.player_sprite),
        "%s art is drawn over the player sprite at this pose" % prop_name,
    )

## The town builds its props from `TownContract.LOW_ART`; the farm's are
## authored in the scene, so this holds the farm to the same list.
func test_farm_props_drawn_from_low_art_never_fade() -> void:
    var world := _world()
    if world == null:
        return
    var checked := 0
    for node in world._map.get_node("Entities").get_children():
        var sprite := node.get_node_or_null("Sprite2D") as Sprite2D
        if sprite == null or sprite.texture == null:
            continue
        var art := sprite.texture.resource_path.trim_prefix(TownContract.ART_DIR).trim_suffix(".png")
        if not TownContract.LOW_ART.has(art):
            continue
        checked += 1
        assert_true(
            not node.is_in_group("player_occluder") or node.is_in_group(GameMap.LOW_PROP_GROUP),
            "%s is low art, so it must not fade" % node.name,
        )
    assert_gt(checked, 3, "the farm's low props were found")
    assert_true(world._map.get_node("Entities/Mailbox").is_in_group(GameMap.LOW_PROP_GROUP))

func test_foreground_occluders_opt_into_player_occluder_group_and_fx_stay_out() -> void:
    var world := _world()
    if world == null:
        return
    assert_false(world.player.is_in_group("player_occluder"), "the player stays out")
    for prop_name in FARM_OCCLUDER_NAMES:
        var root := _occluder_root(world, prop_name)
        assert_not_null(root, prop_name)
        if root == null:
            continue
        assert_true(root.is_in_group("player_occluder"), "%s opts in" % prop_name)
    for prop_name in FARM_NON_OCCLUDER_NAMES:
        var low := world._map.get_node("Entities/%s" % prop_name) as Node2D
        assert_not_null(low, prop_name)
        if low == null:
            continue
        assert_false(low.is_in_group("player_occluder"), "%s stays out" % prop_name)
    assert_false(
        (world._map.get_node("Entities/FarmCrop_15_19") as Node).is_in_group("player_occluder"),
        "crops stay out",
    )
    # HPA-992: every fence piece joins too, so one standing in front of the
    # farmer (the field gate) fades instead of hiding him.
    var fence_pieces := 0
    for child in (world._map.get_node("Entities") as Node).get_children():
        if String(child.name).contains("Fence_"):
            fence_pieces += 1
            assert_true(child.is_in_group("player_occluder"), "%s opts in" % child.name)
    assert_eq(fence_pieces, WorldContract.fence_cells().size(), "all 85 fence pieces opt in")
    assert_false(
        world._map.get_node("FarmActionEffects").is_in_group("player_occluder"),
        "harvest FX stay out",
    )
    await _drive_to_town(world)
    for prop_name in TOWN_OCCLUDER_NAMES:
        var town_root := _occluder_root(world, prop_name)
        assert_not_null(town_root, prop_name)
        if town_root == null:
            continue
        assert_true(town_root.is_in_group("player_occluder"), "%s opts in" % prop_name)
    for prop_name in TOWN_NON_OCCLUDER_NAMES:
        var villager := world._map.get_node("Entities/%s" % prop_name) as Node2D
        assert_not_null(villager, prop_name)
        if villager == null:
            continue
        assert_false(villager.is_in_group("player_occluder"), "%s stays out" % prop_name)
    await _drive_home(world)

func test_house_fades_behind_the_west_lawn_and_restores_south_of_the_tip() -> void:
    var world := _world()
    if world == null:
        return
    var house_sprite := _occluder_sprite(world, "House")
    var house_root := house_sprite.get_parent() as Node2D
    var house_sort := house_root.get_parent() as Node2D
    assert_eq(String(house_sort.name), "HouseSortProxy")
    _assert_y_sorted_with_player(world, house_sort, "House")
    # The bed-cell spawn sits at the exact Y tie with the house tip, so settle
    # the fade fully opaque from a clear pose before measuring the ramp.
    _set_pose(world, WorldMath.grid_to_world(Vector2(0.5, 0.5)))
    world._process(1.0)
    assert_almost_eq(house_sprite.self_modulate.a, 1.0, 0.001)
    # Reachable west-lawn pose inside the drawn house rectangle, player root
    # strictly above the southern-tip house anchor.
    _set_pose(world, WorldMath.grid_to_world(Vector2(21.5, 9.5)))
    _assert_pose_overlaps(world, "House")
    assert_lt(world.player.global_position.y, house_root.global_position.y)
    world._process(0.2)
    assert_almost_eq(
        house_sprite.self_modulate.a, 0.8, 0.001,
        "move_toward must advance opacity gradually",
    )
    world._process(1.0)
    assert_almost_eq(house_sprite.self_modulate.a, 0.45, 0.001)
    # A distant grouped occluder stays fully opaque at the same pose.
    assert_almost_eq(_occluder_sprite(world, "Persimmon").self_modulate.a, 1.0, 0.001)
    assert_almost_eq(
        (_occluder_root(world, "House").get_node("Shadow") as Sprite2D).self_modulate.a,
        1.0, 0.001, "the sibling Shadow never fades",
    )
    # A real southern-face contact sorts the player in front of the house
    # across the front edge (door-side stand stays opaque and keeps the
    # drawn sprite anchored at the ground contact).
    var house_rows := _face_rows(WorldContract.HOUSE_FOOTPRINT)
    var front_stop := await _contact_stop(
        world, GameRules.MapId.FARM, WorldContract.HOUSE_FOOTPRINT, house_rows[2]
    )
    assert_true(front_stop["ok"], "the house's south face must be physically reachable")
    if not front_stop["ok"]:
        return
    _assert_pose_overlaps(world, "House")
    world._process(1.0)
    assert_lt(
        house_sort.position.y,
        world.player.position.y,
        "front-door contact sorts the player in front of the farmhouse",
    )
    _assert_front_sort_clears_render_lag(world, house_sort, "House")
    assert_almost_eq(
        house_sprite.self_modulate.a, 1.0, 0.001,
        "front-door contact keeps the farmhouse opaque",
    )
    assert_lte(
        house_sprite.global_position.distance_to(
            WorldMath.footprint_ground_anchor(WorldContract.HOUSE_FOOTPRINT)
        ),
        0.001,
        "front-edge sort override preserves the drawn sprite's ground anchor",
    )
    assert_lte(
        house_root.global_position.distance_to(
            WorldMath.footprint_ground_anchor(WorldContract.HOUSE_FOOTPRINT)
        ),
        0.001,
        "front-edge sort override preserves the house root's ground contact",
    )
    # Physically south of the tip anchor the player still sorts in front and
    # the house restores its authored root anchor.
    _set_pose(world, WorldMath.grid_to_world(Vector2(24.0, 12.0)))
    assert_gt(world.player.global_position.y, house_root.global_position.y)
    world._process(1.0)
    assert_almost_eq(house_sprite.self_modulate.a, 1.0, 0.001)

func test_multi_cell_props_sort_player_in_front_on_all_front_faces_and_fade_behind() -> void:
    var world := _world()
    if world == null:
        return
    for prop_name in ["Storehouse", "Greenhouse"]:
        var footprint := WorldContract.prop_footprint(prop_name)
        var sprite := _occluder_sprite(world, prop_name)
        var root := sprite.get_parent() as Node2D
        var sort_proxy := root.get_parent() as Node2D
        assert_eq(String(sort_proxy.name), "%sSortProxy" % prop_name)
        _assert_y_sorted_with_player(world, sort_proxy, prop_name)
        var anchor := WorldMath.footprint_ground_anchor(footprint)
        var rows := _face_rows(footprint)
        # SW and SE front faces: player sorts in front and prop stays opaque.
        for face_row in [rows[2], rows[1]]:
            var stop := await _contact_stop(world, GameRules.MapId.FARM, footprint, face_row)
            assert_true(stop["ok"], "%s front face %s must be reachable" % [prop_name, face_row["side"]])
            if not stop["ok"]:
                return
            _assert_pose_overlaps(world, prop_name)
            world._process(1.0)
            assert_lt(
                sort_proxy.position.y,
                world.player.position.y,
                "%s %s sorts player in front" % [prop_name, face_row["side"]],
            )
            _assert_front_sort_clears_render_lag(
                world, sort_proxy, "%s %s" % [prop_name, face_row["side"]]
            )
            assert_almost_eq(
                sprite.self_modulate.a, 1.0, 0.001,
                "%s %s stays opaque" % [prop_name, face_row["side"]],
            )
            assert_lte(
                sprite.global_position.distance_to(anchor), 0.001,
                "%s %s preserves drawn ground anchor" % [prop_name, face_row["side"]],
            )
            assert_lte(
                root.global_position.distance_to(anchor), 0.001,
                "%s %s preserves the root ground contact" % [prop_name, face_row["side"]],
            )
        # Behind the north wall (just outside the NE face, where both arts
        # really cover the farmer): prop restores its authored anchor, sorts
        # in front, and fades.
        _set_pose(
            world,
            WorldMath.grid_to_world(
                Vector2(footprint.position.x + footprint.size.x * 0.4, footprint.position.y - 0.3)
            ),
        )
        _assert_pose_overlaps(world, prop_name)
        world._process(1.0)
        assert_lte(root.global_position.distance_to(anchor), 0.001, "%s behind restores anchor" % prop_name)
        assert_gt(sort_proxy.position.y, world.player.position.y, "%s behind sorts over player" % prop_name)
        assert_almost_eq(sprite.self_modulate.a, 0.45, 0.001, "%s behind fades" % prop_name)

func test_shipping_bin_fades_behind_and_stays_opaque_in_front() -> void:
    var world := _world()
    if world == null:
        return
    var bin := _occluder_sprite(world, "Shipping")
    var bin_rows := _face_rows(WorldContract.SHIPPING_FOOTPRINT)
    # The north-face stop sits above the full-cell southern-tip anchor:
    # overlap holds and the bin fades.
    var behind := await _contact_stop(
        world, GameRules.MapId.FARM, WorldContract.SHIPPING_FOOTPRINT, bin_rows[0]
    )
    assert_true(behind["ok"], "the bin's north face must be physically reachable")
    if not behind["ok"]:
        return
    _assert_pose_overlaps(world, "Shipping")
    world._process(1.0)
    assert_almost_eq(bin.self_modulate.a, 0.45, 0.001, "the bin fades behind its north face")
    # A pose south-east of the tip anchor sorts the player in front: overlap
    # still holds, yet the bin stays opaque.
    var bin_root := bin.get_parent() as Node2D
    _set_pose(world, bin_root.global_position + Vector2(20.0, 10.0))
    assert_gt(world.player.global_position.y, bin_root.global_position.y)
    _assert_pose_overlaps(world, "Shipping")
    world._process(1.0)
    assert_almost_eq(
        bin.self_modulate.a, 1.0, 0.001,
        "the bin stays opaque in front of its tip anchor",
    )
    # The approved field fence at (21,19) seals the west face: no physical
    # stop exists there, which is exactly why the fixtures moved north.
    var west := await _contact_stop(
        world, GameRules.MapId.FARM, WorldContract.SHIPPING_FOOTPRINT, bin_rows[3]
    )
    assert_false(west["ok"], "the fence-blocked bin west face has no reachable contact")

func test_shipping_bin_exact_y_tie_fades() -> void:
    var world := _world()
    if world == null:
        return
    var bin := _occluder_sprite(world, "Shipping")
    var bin_root := bin.get_parent() as Node2D
    # Sit exactly on the bin anchor's Y, 14 px east of the south vertex: the
    # vertex is the unique inclusive-reach contact and the player sorts at an
    # exact tie with the full-cell anchor. move_and_slide cannot produce a
    # vertex-perpendicular stop, so the pose is placed directly and pinned.
    var stop := bin_root.global_position + Vector2(CONTACT_REACH_PX, 0.0)
    world.player.global_position = stop
    world.player.velocity = Vector2.ZERO
    assert_lte(
        stop.distance_to(_closest_contact_point(WorldContract.SHIPPING_FOOTPRINT, stop)),
        CONTACT_REACH_PX, "precondition: the tie pose is in near-contact reach",
    )
    assert_almost_eq(
        stop.y, bin_root.global_position.y, 0.001,
        "precondition: exact Y tie with the full-cell bin anchor",
    )
    _assert_pose_overlaps(world, "Shipping")
    world._process(1.0)
    assert_almost_eq(bin.self_modulate.a, 0.45, 0.001, "an exact Y tie fades the bin")

func test_fade_advances_on_farming_preview_frames() -> void:
    var world := _world()
    if world == null:
        return
    var gate_post := _occluder_sprite(world, "WoodFence_21_19")
    var bin := _occluder_sprite(world, "Shipping")
    # Stand inside the east edge of FARM_PATCH facing left onto the tile in
    # front of the feet, (20, 19): the field fence piece at (21, 19) is drawn
    # over the farmer and sorts in front while _process hits the
    # farming-prompt early return. The bin's box reaches him too, but its art
    # does not (HPA-992), so it never starts to fade.
    _set_pose(world, WorldMath.grid_to_world(Vector2(20.8, 19.2)), WorldMath.Facing.LEFT)
    _assert_pose_overlaps(world, "WoodFence_21_19")
    assert_eq(world.player.current_target_cell(), Vector2i(20, 19))
    world._process(0.2)
    assert_eq(world.hud.prompt_text(), "[Space] Till soil · 3 stamina")
    assert_eq(world.player.target_highlight.default_color, PlayerController.TARGET_VALID)
    assert_almost_eq(
        gate_post.self_modulate.a, 0.8, 0.001,
        "_update_occluder_fade must run before the farming-prompt early return",
    )
    assert_almost_eq(bin.self_modulate.a, 1.0, 0.001, "the bin's box overlaps him, its art does not")
    world._process(1.0)
    assert_almost_eq(gate_post.self_modulate.a, 0.45, 0.001)
    assert_almost_eq(bin.self_modulate.a, 1.0, 0.001)

func test_the_field_gate_post_fades_over_the_farmer_walking_through_the_gate() -> void:
    var world := _world()
    if world == null:
        return
    # The gate is the two cells (21, 20) and (21, 21) the wooden runs leave out;
    # the post south of it, (21, 22), used to hide all but his hat.
    var fences := WorldContract.fence_cells()
    assert_false(fences.has(Vector2i(21, 20)) or fences.has(Vector2i(21, 21)), "the gate is open")
    assert_true(fences.has(Vector2i(21, 19)) and fences.has(Vector2i(21, 22)))
    var post := _occluder_sprite(world, "WoodFence_21_22")
    var post_root := post.get_parent() as Node2D
    # As close to the post as its collider lets him stand: 21.8 + 0.18 stays
    # clear of the fence at (21, 22).
    _set_pose(world, WorldMath.grid_to_world(Vector2(21.5, 21.8)), WorldMath.Facing.DOWN)
    assert_false(_probe_collides(GameRules.MapId.FARM, world.player.global_position), "he can really stand there")
    assert_gte(post_root.global_position.y, world.player.global_position.y, "the post sorts in front")
    _assert_pose_overlaps(world, "WoodFence_21_22")
    world._process(1.0)
    assert_almost_eq(post.self_modulate.a, 0.45, 0.001, "the post fades over him")
    # Back at the north end of the gate the post no longer covers him.
    _set_pose(world, WorldMath.grid_to_world(Vector2(21.5, 20.2)), WorldMath.Facing.UP)
    world._process(1.0)
    assert_almost_eq(post.self_modulate.a, 1.0, 0.001, "and it restores once he is clear of it")
    assert_almost_eq(
        (post_root.get_node("Shadow") as Sprite2D).self_modulate.a, 1.0, 0.001,
        "the post's shadow never fades",
    )

func test_scarecrow_and_truck_fade_from_reachable_poses_and_restore_in_front() -> void:
    var world := _world()
    if world == null:
        return
    var scarecrow := _occluder_sprite(world, "Scarecrow")
    var scarecrow_root := scarecrow.get_parent() as Node2D
    _set_pose(world, WorldMath.grid_to_world(Vector2(11.5, 21.8)))
    _assert_pose_overlaps(world, "Scarecrow")
    world._process(1.0)
    assert_almost_eq(scarecrow.self_modulate.a, 0.45, 0.001)
    # South of the scarecrow root the player sorts in front and it restores.
    _set_pose(world, WorldMath.grid_to_world(Vector2(11.5, 24.0)))
    assert_gt(world.player.global_position.y, scarecrow_root.global_position.y)
    world._process(1.0)
    assert_almost_eq(
        scarecrow.self_modulate.a, 1.0, 0.001,
        "the scarecrow restores in front of its root",
    )
    var truck := _occluder_sprite(world, "Truck")
    var truck_root := truck.get_parent() as Node2D
    # A real north-face near-contact stop behind the truck fades it.
    var truck_rows := _face_rows(WorldContract.TRUCK_FOOTPRINT)
    var stop_info := await _contact_stop(
        world, GameRules.MapId.FARM, WorldContract.TRUCK_FOOTPRINT, truck_rows[0]
    )
    assert_true(stop_info["ok"], "the truck's north face must be physically reachable")
    if not stop_info["ok"]:
        return
    _assert_pose_overlaps(world, "Truck")
    world._process(1.0)
    assert_almost_eq(truck.self_modulate.a, 0.45, 0.001)
    # The truck root is a southern-tip anchor: a pose south of the tip sorts
    # the player in front and restores the truck.
    _set_pose(world, WorldMath.grid_to_world(Vector2(33.8, 13.8)))
    assert_gt(world.player.global_position.y, truck_root.global_position.y)
    world._process(1.0)
    assert_almost_eq(
        truck.self_modulate.a, 1.0, 0.001,
        "the truck restores south of its southern-tip anchor",
    )

func test_house_fade_advances_while_blocked_input_gate_early_returns() -> void:
    var world := _locked_world()
    if world == null:
        return
    var house_sprite := _occluder_sprite(world, "House")
    assert_false(world._world_input_enabled, "the intro overlay blocks world input")
    _set_pose(world, WorldMath.grid_to_world(Vector2(21.5, 9.5)))
    world._process(1.0)
    assert_almost_eq(house_sprite.self_modulate.a, 0.45, 0.001)

func test_town_buildings_fade_and_travel_round_trip_restores_opacity_one() -> void:
    var world := _world()
    if world == null:
        return
    _set_pose(world, WorldMath.grid_to_world(Vector2(21.5, 9.5)))
    world._process(1.0)
    await _drive_to_town(world)
    var shop := _occluder_sprite(world, "SeedShop")
    assert_almost_eq(shop.self_modulate.a, 1.0, 0.001, "the new map must start opaque")
    # The plaza strip north of the shop, inside its drawn rectangle.
    _set_pose(world, WorldMath.grid_to_world(Vector2(22.5, 5.5)))
    _assert_pose_overlaps(world, "SeedShop")
    assert_lt(world.player.global_position.y, (shop.get_parent() as Node2D).global_position.y)
    world._process(1.0)
    assert_almost_eq(shop.self_modulate.a, 0.45, 0.001)
    # In-place restoration: south of the shop's southern-tip anchor the
    # player sorts in front and the sprite restores without any map swap.
    _set_pose(world, WorldMath.grid_to_world(Vector2(23.5, 10.5)))
    assert_gt(world.player.global_position.y, (shop.get_parent() as Node2D).global_position.y)
    world._process(1.0)
    assert_almost_eq(shop.self_modulate.a, 1.0, 0.001, "the town sprite restores in place")
    var station := _occluder_sprite(world, "Station")
    _set_pose(world, WorldMath.grid_to_world(Vector2(33.5, 4.5)))
    _assert_pose_overlaps(world, "Station")
    world._process(1.0)
    assert_almost_eq(station.self_modulate.a, 0.45, 0.001)
    await _drive_home(world)
    var restored := _occluder_sprite(world, "House")
    assert_almost_eq(
        restored.self_modulate.a, 1.0, 0.001,
        "no fade state leaks across map replacement",
    )

func test_crops_and_harvest_fx_are_never_occluders() -> void:
    var world := _world()
    if world == null:
        return
    var session := world._session
    var farm_view := world.farm_view
    var cell := WorldContract.farm_cells()[0]
    var crop := farm_view.get_node("FarmCrop_%d_%d/Sprite2D" % [cell.x, cell.y]) as Sprite2D
    var state := session.state()
    var weather_history: Array = state["weather_history"]
    weather_history[weather_history.size() - 1] = &"sunny"
    state["weather_history"] = weather_history
    state["weather"] = &"sunny"
    var farm: Array = state["farm"]
    farm[0]["tilled"] = true
    farm[0]["crop"] = {
        "kind": &"turnip",
        "growth": 0,
        "dry_nights": 1,
        "watered_today": false,
    }
    state["farm"] = farm
    assert_true(session.restore_state(state))
    farm_view.refresh(session.snapshot())
    assert_eq(crop.self_modulate, FarmView.DRY_CROP_TINT)
    assert_false(
        (crop.get_parent() as Node).is_in_group("player_occluder"),
        "crops stay out of the occluder group",
    )
    # The player stands on the crop cell; the dry tint must survive the fade pass.
    world.player.global_position = _cell_center(cell)
    world.player.facing = WorldMath.Facing.DOWN
    world._process(1.0)
    assert_eq(crop.self_modulate, FarmView.DRY_CROP_TINT)
    assert_false(
        world._map.get_node("FarmActionEffects").is_in_group("player_occluder"),
        "harvest FX stay out of the occluder group",
    )
    # A real HarvestPop under Entities: same cell as the player (exact Y tie,
    # overlapping bounds — a grouped occluder would fade here), so exclusion
    # plus an untouched own alpha prove a fade pass can never reach FX.
    world._map.get_node("FarmActionEffects").play_success(
        GameRules.CommandCode.CROP_HARVESTED,
        {"crop": GameRules.CropKind.TURNIP},
        cell, world.player.global_position,
    )
    var pop := world.farm_view.get_node_or_null(
        "HarvestPop_%d_%d" % [cell.x, cell.y]
    ) as Node2D
    assert_not_null(pop, "play_success must spawn a real HarvestPop under Entities")
    if pop == null:
        return
    assert_false(pop.is_in_group("player_occluder"), "harvest pops stay out of the group")
    var pop_sprite := pop.get_node("Sprite2D") as Sprite2D
    assert_true(
        _test_sprite_bounds(pop_sprite).intersects(
            _test_sprite_bounds(world.player.player_sprite)
        ),
        "precondition: the pop overlaps the player at the shared cell",
    )
    world._process(1.0)
    assert_almost_eq(
        pop_sprite.self_modulate.a, 1.0, 0.001,
        "a positive-delta fade pass never touches the pop sprite's own alpha",
    )
    assert_almost_eq(
        pop.modulate.a, 1.0, 0.001,
        "the pop's own tween still owns the root alpha",
    )


## ---- HPA-863/HPA-1364: stamped static backdrops; one shared tileset ----

const FARM_TILESET_PATH := "res://scenes/world/terrain_tileset.tres"
const Stamper := preload("res://tools/stamp_farm_ground.gd")

## Both farm layers are authored, static 36-source ground-v2 data: no runtime
## painter survives, and the map's own camera bounds drive the overdraw set.
func _assert_static_farm_backdrop(world: WorldShell, label: String) -> void:
    var farm := world._map as FarmMap
    assert_not_null(farm, "%s: FarmMap is the active map" % label)
    if farm == null:
        return
    assert_eq(
        farm.camera_bounds(), WorldMath.map_camera_bounds(WorldContract.MAP_SIZE),
        "%s: camera bounds derive from the 48x40 map" % label,
    )
    for retired in ["Water", "Paths", "GroundDecoration"]:
        assert_null(farm.get_node_or_null(retired), "%s: retired %s layer is gone" % [label, retired])
    var truck_collision := farm.get_node("StaticCollision/TruckCollision") as CollisionPolygon2D
    assert_eq(
        truck_collision.polygon,
        WorldMath.footprint_to_polygon(WorldContract.TRUCK_FOOTPRINT),
        "%s: named truck collision unchanged" % label,
    )
    var backdrop := farm.get_node("Backdrop") as TileMapLayer
    assert_not_null(backdrop, "%s: FarmMap Backdrop must exist" % label)
    var ground := farm.get_node("Ground") as TileMapLayer
    assert_not_null(ground, "%s: FarmMap Ground must exist" % label)
    if backdrop == null or ground == null:
        return
    assert_eq(backdrop.position, Vector2(736.0, 0.0), "%s: Backdrop origin" % label)
    assert_eq(
        backdrop.tile_set.resource_path, FARM_TILESET_PATH,
        "%s: Backdrop uses the committed farm tileset" % label,
    )
    assert_true(
        backdrop.tile_set == ground.tile_set,
        "%s: Ground and Backdrop share the committed farm tileset" % label,
    )
    assert_eq(
        ground.tile_set.get_source_count(), 36,
        "%s: the shared tileset keeps its 36-source manifest" % label,
    )
    var expected := WorldMath.backdrop_cells(
        WorldMath.map_camera_bounds(WorldContract.MAP_SIZE), WorldContract.MAP_SIZE
    )
    var used := backdrop.get_used_cells()
    assert_eq(
        used.size(), expected.size(),
        "%s: Backdrop paints exactly the off-map camera cells" % label,
    )
    var map_rect := Rect2i(Vector2i.ZERO, WorldContract.MAP_SIZE)
    for cell in expected:
        assert_false(map_rect.has_point(cell), "%s: %s stays outside the map" % [label, cell])
        assert_true(used.has(cell), "%s: Backdrop missing cell %s" % [label, cell])
    # Independent fixtures through the one authoring selector: interior
    # material and clamped edge overdraw keep the authored phase.
    for cell in [Vector2i(23, 14), Vector2i(0, 0), Vector2i(44, 0)]:
        var tile: Vector3i = Stamper.tile_for(cell)
        assert_eq(
            ground.get_cell_source_id(cell), tile.x,
            "%s: ground %s source" % [label, cell],
        )
        assert_eq(
            ground.get_cell_atlas_coords(cell), Vector2i(tile.y, tile.z),
            "%s: ground %s tile" % [label, cell],
        )
    assert_eq(
        backdrop.get_cell_source_id(Vector2i(-1, 0)),
        Stamper.tile_for(Vector2i(-1, 0)).x,
        "%s: west edge overdraw keeps the clamped forest material" % label,
    )

func test_farm_ground_and_backdrop_are_stamped_static_layers() -> void:
    var world := _world()
    if world == null:
        return
    _assert_static_farm_backdrop(world, "farm")

func test_static_backdrops_survive_a_truck_round_trip_and_the_town_is_stamped_from_its_contract() -> void:
    var world := _world()
    if world == null:
        return
    _assert_static_farm_backdrop(world, "departing farm")
    await _drive_to_town(world)
    var town := world._map as TownMap
    assert_not_null(town, "TownMap is the active map after driving to town")
    if town == null:
        return
    assert_eq(
        town.camera_bounds(), WorldMath.map_camera_bounds(TownContract.MAP_SIZE),
        "town camera bounds derive from the 64x52 map",
    )
    var backdrop := town.get_node("Backdrop") as TileMapLayer
    var town_ground := town.get_node("Ground") as TileMapLayer
    assert_not_null(backdrop, "TownMap Backdrop must exist")
    assert_not_null(town_ground, "TownMap Ground must exist")
    if backdrop == null or town_ground == null:
        return
    assert_eq(
        backdrop.tile_set.resource_path, FARM_TILESET_PATH,
        "the town stamps the one shared terrain tileset",
    )
    assert_true(
        town_ground.tile_set == backdrop.tile_set,
        "town Ground and Backdrop share the tileset",
    )
    var material_at := Callable(TownContract, "material_at")
    var expected := WorldMath.backdrop_cells(town.camera_bounds(), TownContract.MAP_SIZE)
    assert_gt(expected.size(), 0, "town camera overdraw has cells")
    var used := backdrop.get_used_cells()
    assert_eq(
        used.size(), expected.size(),
        "town Backdrop paints exactly the off-map camera cells",
    )
    var map_rect := Rect2i(Vector2i.ZERO, TownContract.MAP_SIZE)
    var wrong_backdrop := 0
    for cell in expected:
        assert_false(map_rect.has_point(cell), "town %s stays outside the playable map" % cell)
        var tile: Vector3i = Stamper.tile_for(cell, material_at)
        if (
            backdrop.get_cell_source_id(cell) != tile.x
            or backdrop.get_cell_atlas_coords(cell) != Vector2i(tile.y, tile.z)
        ):
            wrong_backdrop += 1
    assert_eq(wrong_backdrop, 0, "every town Backdrop cell is the contract's authored tile")
    assert_eq(
        town_ground.get_used_cells().size(), TownContract.MAP_SIZE.x * TownContract.MAP_SIZE.y,
        "town Ground has no holes",
    )
    var wrong_ground := 0
    for y in TownContract.MAP_SIZE.y:
        for x in TownContract.MAP_SIZE.x:
            var ground_cell := Vector2i(x, y)
            var ground_tile: Vector3i = Stamper.tile_for(ground_cell, material_at)
            if (
                town_ground.get_cell_source_id(ground_cell) != ground_tile.x
                or town_ground.get_cell_atlas_coords(ground_cell) != Vector2i(ground_tile.y, ground_tile.z)
            ):
                wrong_ground += 1
    assert_eq(wrong_ground, 0, "every town Ground cell is the contract's authored tile")
    await _drive_home(world)
    _assert_static_farm_backdrop(world, "returned farm")

func test_e_prompt_clears_mature_crop_sparkle_so_only_one_cell_is_highlighted() -> void:
    var world := _world()
    if world == null:
        return
    var hud := world.hud
    var raw_cell: Vector2i = WorldContract.farm_cells()[0]
    _grow_mature_turnip(world, raw_cell)
    # Show the readiness sparkle by targeting the mature crop from a legal
    # patch stand.
    _set_target(world, raw_cell, WorldMath.Facing.UP)
    world._process(0.0)
    var sparkle := world.farm_view.get_node(
        "FarmCrop_%d_%d/Sprite2D/ReadinessSparkle" % [raw_cell.x, raw_cell.y]
    ) as Sprite2D
    assert_true(sparkle.visible, "precondition: the mature crop sparkles while targeted")

    # A real bin contact takes the one highlight: the E hint diamond replaces
    # the crop sparkle even though a mature crop exists.
    var bin_rows := _face_rows(WorldContract.SHIPPING_FOOTPRINT)
    var stop_info := await _contact_stop(
        world, GameRules.MapId.FARM, WorldContract.SHIPPING_FOOTPRINT, bin_rows[0]
    )
    assert_true(stop_info["ok"], "the bin's north face must be physically reachable")
    if not stop_info["ok"]:
        return
    world.player.facing = bin_rows[0]["positive"][0]
    world.player.velocity = Vector2.ZERO
    world.player.refresh_target()
    world._process(0.0)
    assert_eq(hud.prompt_text(), "[E] Shipping")
    assert_eq(world.player.target_highlight.points, WorldMath.cell_diamond(WorldContract.SHIPPING_CELL))
    assert_false(sparkle.visible, "E hint clears mature crop sparkle so only one cell is highlighted")

    # Stepping back to the patch restores the mature crop sparkle and the
    # Space prompt.
    _set_target(world, raw_cell, WorldMath.Facing.UP)
    world._process(0.0)
    assert_true(hud.prompt_text().begins_with("[Space]"))
    assert_true(sparkle.visible)

func test_modal_submit_reuses_saved_interact_target_even_if_player_moves_or_turns() -> void:
    var world := _world()
    if world == null:
        return
    var hud := world.hud
    var session := world._session
    var state := session.state()
    state["money"] = 25000
    assert_true(session.restore_state(state))
    world._refresh_from_session()

    # Shipping deposit after moving/turning away while modal is open.
    var crop_cell: Vector2i = WorldContract.farm_cells()[0]
    _grow_mature_turnip(world, crop_cell)
    assert_eq(session.harvest(crop_cell), GameRules.CommandCode.CROP_HARVESTED)
    # The harvest fires S2; the live-HUD flow below needs it acknowledged.
    assert_eq(session.acknowledge_scene(), GameRules.CommandCode.SCENE_ACKNOWLEDGED)
    var bin_rows := _face_rows(WorldContract.SHIPPING_FOOTPRINT)
    var bin_stop := await _contact_stop(world, GameRules.MapId.FARM, WorldContract.SHIPPING_FOOTPRINT, bin_rows[0])
    assert_true(bin_stop["ok"], "the bin's north face must be physically reachable")
    if not bin_stop["ok"]:
        return
    world.player.facing = bin_rows[0]["positive"][0]
    world.player.refresh_target()
    world._process(0.0)
    world.interact()
    assert_true(_panel(hud, "ShippingPanel").visible)
    world.player.global_position = WorldMath.grid_to_world(WorldContract.PLAYER_SPAWN)
    world.player.facing = WorldMath.Facing.UP
    hud.ship_requested.emit(&"turnip", 1)
    assert_eq(int(session.snapshot()["pending_shipment"].get(&"turnip", 0)), 1)
    hud.close_modals()

    # Shop buy + upgrade after moving/turning away while modal is open.
    await _drive_to_town(world)
    var shop_slice := TownContract.shop_contact_footprint()
    var shop_stop := await _contact_stop(world, GameRules.MapId.TOWN, shop_slice, _face_rows(shop_slice)[2])
    assert_true(shop_stop["ok"], "the shop's south face must be physically reachable")
    if not shop_stop["ok"]:
        return
    world.player.facing = WorldMath.Facing.UP
    world.player.refresh_target()
    world._process(0.0)
    world.interact()
    assert_true(_panel(hud, "ShopPanel").visible)
    var turnips_before := int(session.snapshot()["seeds"].get(&"turnip", 0))
    world.player.global_position = WorldMath.grid_to_world(Vector2(TownContract.TRUCK_ARRIVAL) + Vector2(0.5, 0.5))
    world.player.facing = WorldMath.Facing.DOWN
    hud.buy_requested.emit(GameRules.CropKind.TURNIP, 1)
    assert_eq(int(session.snapshot()["seeds"].get(&"turnip", 0)), turnips_before + 1)
    hud.tool_requested.emit(&"efficient_can")
    assert_true(session.snapshot()["owned_tools"].has(&"efficient_can"))
    hud.close_modals()

    # Sleep after moving/turning away while modal is open.
    await _drive_home(world)
    var bed_slice := _house_door_slice()
    var bed_rows := _face_rows(bed_slice)
    var bed_stop := await _contact_stop(world, GameRules.MapId.FARM, bed_slice, bed_rows[2])
    assert_true(bed_stop["ok"], "the house door slice's yard face must be physically reachable")
    if not bed_stop["ok"]:
        return
    world.player.facing = WorldMath.Facing.UP
    world.player.refresh_target()
    world._process(0.0)
    world.interact()
    assert_eq(session.snapshot()["location"], GameRules.MapId.HOUSE)
    await _stand_at_bed(world)
    world.interact()
    assert_true(_panel(hud, "SleepPanel").visible)
    world.player.global_position = WorldMath.grid_to_world(HouseContract.DOOR_ARRIVAL)
    world.player.facing = WorldMath.Facing.DOWN
    hud.sleep_requested.emit()
    assert_eq(int(session.snapshot()["day"]), 2)
    hud.morning_summary_acknowledged.emit()
    # The farmer wakes indoors; the market trip starts from the yard.
    world._use_door(HouseContract.DOOR_CELL)
    assert_eq(session.snapshot()["location"], GameRules.MapId.FARM)

    # Market-day confirmation after moving/turning away while modal is open.
    var market_state := session.state()
    market_state["day"] = MARKET_DAY
    market_state["weather"] = &"sunny"
    var weather_history: Array = []
    for _day in MARKET_DAY:
        weather_history.append(&"sunny")
    market_state["weather_history"] = weather_history
    assert_true(session.restore_state(market_state))
    world._refresh_from_session()
    await _drive_to_town(world)
    var market_slice := TownContract.market_contact_footprint()
    var market_stop := await _contact_stop(world, GameRules.MapId.TOWN, market_slice, _face_rows(market_slice)[1])
    assert_true(market_stop["ok"], "the market's door face must be physically reachable")
    if not market_stop["ok"]:
        return
    world.player.facing = WorldMath.Facing.UP
    world.player.refresh_target()
    world._process(0.0)
    world.interact()
    assert_true(_panel(hud, "MarketConfirmPanel").visible)
    world.player.global_position = WorldMath.grid_to_world(Vector2(TownContract.TRUCK_ARRIVAL) + Vector2(0.5, 0.5))
    world.player.facing = WorldMath.Facing.DOWN
    hud.market_confirmed.emit()
    assert_eq(int(session.snapshot()["day"]), MARKET_DAY + 1, "the market resolves its saved target")

func test_occluder_fade_returns_early_without_error_when_no_map_is_loaded() -> void:
    var world := _world()
    if world == null:
        return
    var saved_map := world._map
    world._map = null
    world._update_occluder_fade(0.5)
    world._map = saved_map
    assert_not_null(world._map)

# HPA-1270: the Bag app sends to the warehouse from the phone and brings
# items back at home, through the real keys and GameHud signals.
func test_bag_send_and_take_chain_through_the_hud() -> void:
    var world := _settings_world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var state := world._session.state()
    state["bag"] = {&"turnip_seeds": 3, &"turnip": 5}
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    assert_eq(_chrome(hud).bag_meter_text(), "Bag 2 / 40", "the HUD shows stacks used")
    var before := world._session.snapshot()

    await _press_panel_action(&"toggle_bag")
    var bag := _panel(hud, "BagPanel") as BagPanel
    assert_true(bag.visible)
    assert_false(world._world_input_enabled)
    await _press_panel_action("move_right")
    assert_eq(bag.selected_stack(), {"item": &"turnip", "count": 5})
    await _press_physical_key(KEY_SPACE)
    assert_false(bag.is_sheet_open(), "Space stays the farming key under the bag")
    await _press_physical_key(KEY_ENTER)
    assert_true(bag.is_sheet_open())
    assert_eq(bag.selected_quantity(), 5, "the sheet starts on the whole stack")
    await _press_panel_action("move_left")
    assert_eq(bag.selected_quantity(), 4)
    assert_eq(bag.sheet_state()["action"], "Send 4 to warehouse")
    await _press_physical_key(KEY_ENTER)
    assert_false(bag.is_sheet_open(), "a finished send returns to the grid")
    assert_true(bag.visible)
    var after := world._session.snapshot()
    assert_eq(after["bag"], {&"turnip_seeds": 3, &"turnip": 1})
    assert_eq(after["warehouse"], {&"turnip": 4})
    assert_eq(after["time_minutes"], before["time_minutes"], "sending costs no clock")
    assert_eq(hud.toast_text(), "")
    var sfx := hud.get_node("SfxPlayer") as AudioStreamPlayer
    assert_eq(sfx.stream.resource_path, "res://assets/audio/warehouse-send.wav")

    await _press_panel_action(&"panel_tab_right")
    assert_eq(bag.selected_tab(), BagPanel.Tab.WAREHOUSE)
    assert_eq(bag.meter_text(), "1 / 100")
    assert_eq(bag.action_text(), "Bring to bag")
    assert_true(bag.action_enabled(), "the farm is home")
    await _press_physical_key(KEY_ENTER)
    await _press_panel_action("move_left")
    await _press_panel_action(&"panel_max")
    assert_eq(bag.selected_quantity(), 4)
    await _press_physical_key(KEY_ENTER)
    assert_eq(world._session.snapshot()["bag"], {&"turnip_seeds": 3, &"turnip": 5})
    assert_eq(world._session.snapshot()["warehouse"], {})

    # R is a display preference: UiSettings keeps it, the save never sees it.
    await _press_panel_action(&"panel_tab_left")
    await _press_panel_action(&"panel_sort")
    assert_eq(bag.sort_order(), ItemRules.SortOrder.COUNT)
    assert_eq(bag.selected_stack(), {"item": &"turnip", "count": 5})
    assert_eq(UiSettings.load(SETTINGS_PATH).bag_sort, ItemRules.SortOrder.COUNT)
    assert_false(world._session.state().has("bag_sort"))

    hud.take_requested.emit(&"melon", 1)
    assert_eq(hud.toast_text(), "Not enough of that item.")
    assert_eq(sfx.stream.resource_path, "res://assets/audio/cancel.wav")

    await _press_panel_action(&"toggle_bag")
    assert_false(bag.visible)
    assert_true(world._world_input_enabled)

func test_bag_warehouse_brings_items_back_only_at_home() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var state := world._session.state()
    state["warehouse"] = {&"melon": 2}
    assert_true(world._session.restore_state(state))
    assert_eq(world._session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN), GameRules.CommandCode.TRAVELLED)
    world.load_map(GameMap.Arrival.TRUCK)
    world._refresh_from_session()

    await _press_panel_action(&"toggle_bag")
    var bag := _panel(hud, "BagPanel") as BagPanel
    await _press_panel_action(&"panel_tab_right")
    assert_eq(bag.action_text(), "Bring to bag")
    assert_false(bag.action_enabled())
    assert_eq(bag.action_note_text(), "At home only")
    await _press_physical_key(KEY_ENTER)
    assert_false(bag.is_sheet_open(), "nothing opens away from home")
    hud.take_requested.emit(&"melon", 1)
    assert_eq(hud.toast_text(), "Items come out only at home.")
    assert_eq(world._session.snapshot()["warehouse"], {&"melon": 2})

    # Sending still works from town.
    await _press_panel_action(&"panel_tab_left")
    await _press_physical_key(KEY_ENTER)
    await _press_physical_key(KEY_ENTER)
    assert_eq(world._session.snapshot()["bag"], {})
    assert_eq(world._session.snapshot()["warehouse"], {&"turnip_seeds": 3, &"melon": 2})
    hud.close_bag()

func test_harvest_into_a_full_bag_toasts_and_keeps_the_crop() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var cell: Vector2i = WorldContract.farm_cells()[0]
    _grow_mature_turnip(world, cell)
    var state := world._session.state()
    state["bag"] = {
        &"turnip_seeds": 2,
        &"potato": ItemRules.STACK_SIZE * (ItemRules.BAG_STACKS - 1),
    }
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    assert_eq(_chrome(hud).bag_meter_text(), "Bag 40 / 40")
    await _place_target(world, cell)
    world._process(0.0)
    assert_eq(hud.prompt_text(), "Bag full. Send items home with I.")
    world.use_target_action()
    assert_eq(hud.toast_text(), "Bag full. Send items home with I.")
    var index := WorldContract.farm_cells().find(cell)
    assert_not_null(world._session.snapshot()["farm"][index]["crop"], "the crop stays planted")

## The Seed Shop swallows I while it is open, so its Bag full toast says to
## close the shop first; the farming prompt above keeps the direct I hint.
func test_seed_shop_into_a_full_bag_toasts_close_the_shop_first() -> void:
    var world := _world()
    if world == null:
        return
    var hud := _hud(world)
    if hud == null:
        return
    var state := world._session.state()
    state["bag"] = {&"potato": ItemRules.STACK_SIZE * ItemRules.BAG_STACKS}
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    await _drive_to_town(world)
    await _place_target(world, TownContract.SHOP_CELL, WorldMath.Facing.UP)
    world.interact()
    var shop := _panel(hud, "ShopPanel") as ShopPanel
    assert_true(shop.visible)
    var money := int(world._session.snapshot()["money"])
    shop.buy_requested.emit(GameRules.CropKind.TURNIP, 1)
    assert_eq(hud.toast_text(), "Bag full. Close the shop, then send items home with I.")
    assert_eq(int(world._session.snapshot()["money"]), money)
    assert_true(shop.visible)
    hud.close_shop()
