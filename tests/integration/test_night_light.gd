extends GutTest
## HPA-992 in the running shell: one multiplying tint over the world that
## follows the clock, below the HUD, the phone apps and the cards, off in the
## farmhouse, and the target diamond left as it is (white `modulate`).

func _world() -> WorldShell:
    var world := (load("res://scenes/world/world.tscn") as PackedScene).instantiate() as WorldShell
    world.clock_running = false
    world.action_animations_enabled = false
    add_child_autoqfree(world)
    (world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay).animate = false
    for pressed in [true, false]:
        var cancel := InputEventAction.new()
        cancel.action = &"ui_cancel"
        cancel.pressed = pressed
        world.get_viewport().push_input(cancel)
    return world

func _set_clock(world: WorldShell, hour: int, minute := 0) -> void:
    var state := world._session.state()
    state["time_minutes"] = hour * 60 + minute
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()

func _night_tint(world: WorldShell) -> ColorRect:
    return world.hud.get_node("HudRoot/NightTint") as ColorRect

func test_the_tint_multiplies_the_world_and_follows_the_clock() -> void:
    var world := _world()
    var tint := _night_tint(world)
    var material := tint.material as CanvasItemMaterial
    assert_not_null(material)
    assert_eq(material.blend_mode, CanvasItemMaterial.BLEND_MODE_MUL, "it multiplies, so white is no change")
    assert_eq(tint.mouse_filter, Control.MOUSE_FILTER_IGNORE)
    _set_clock(world, 10)
    assert_eq(tint.color, Color.WHITE, "10:00 is unchanged")
    assert_false(tint.visible, "white multiplies to nothing, so the full-screen draw is skipped")
    _set_clock(world, 18)
    assert_eq(tint.color, NightLight.multiplier(18 * 60))
    assert_true(tint.visible, "evening draws the tint")
    assert_lt(tint.color.b, 1.0, "18:00 is warm")
    _set_clock(world, 18, 30)
    assert_eq(tint.color, NightLight.multiplier(18 * 60 + 30))
    _set_clock(world, 21, 30)
    assert_eq(tint.color, NightLight.multiplier(20 * 60), "21:30 is the night light")

func test_the_tint_never_covers_the_hud_the_phone_apps_the_cards_or_the_prologue() -> void:
    var world := _world()
    var hud := world.hud
    var root := hud.get_node("HudRoot") as Control
    var tint_index := _night_tint(world).get_index()
    # Every other HudRoot child that is not a tint draws after it, so over it.
    var above := 0
    for child in root.get_children():
        if child.name in [&"SeasonTint", &"WeatherTint", &"NightTint"]:
            continue
        assert_gt(child.get_index(), tint_index, "%s draws over the night tint" % child.name)
        above += 1
    assert_gt(above, 10, "the chrome, every panel and the toast")
    for panel in hud._primary_modals:
        assert_gt(panel.get_index(), tint_index)
    assert_gt(root.get_node("Chrome").get_index(), tint_index)
    assert_gt(root.get_node("OnboardingOverlay").get_index(), tint_index)
    # A modal never changes the tint, it only sits above it.
    _set_clock(world, 21, 30)
    var before := _night_tint(world).color
    hud.open_bag()
    assert_eq(_night_tint(world).color, before)
    hud.close_modals()

func test_the_farmhouse_is_never_tinted_and_the_yard_is_again_when_he_steps_out() -> void:
    var world := _world()
    _set_clock(world, 21, 30)
    var tint := _night_tint(world)
    assert_ne(tint.color, Color.WHITE)
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[WorldMath.Facing.UP]
    world.player.global_position = WorldMath.grid_to_world(
        Vector2(WorldContract.HOUSE_DOOR_CELL - offset) + Vector2(0.5, 0.5)
    )
    world.player.facing = WorldMath.Facing.UP
    await get_tree().physics_frame
    world._process(0.0)
    world.interact()
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.HOUSE)
    assert_eq(tint.color, Color.WHITE, "the farmhouse keeps its indoor look at 21:30")
    assert_false(tint.visible, "and skips the draw")
    world.player.global_position = WorldMath.grid_to_world(Vector2(HouseContract.DOOR_CELL) + Vector2(0.5, 0.3))
    world.player.facing = WorldMath.Facing.UP
    await get_tree().physics_frame
    world._process(0.0)
    world.interact()
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.FARM)
    assert_eq(tint.color, NightLight.multiplier(20 * 60))
    assert_true(tint.visible)

func test_the_hills_and_the_town_get_the_same_light_as_the_farm() -> void:
    var world := _world()
    var hud := world.hud
    var tint := _night_tint(world)
    for map in [GameRules.MapId.TOWN, GameRules.MapId.HILLS]:
        var snapshot := world._session.snapshot()
        snapshot["time_minutes"] = 21 * 60 + 30
        snapshot["location"] = map
        hud.render(snapshot)
        assert_eq(tint.color, NightLight.multiplier(20 * 60), "map %d at 21:30" % map)

func test_the_target_diamond_keeps_its_own_colours_at_night() -> void:
    # A `modulate` above white is clamped before the multiply and would turn the
    # green and red teal and mauve, so the diamond is never touched.
    var world := _world()
    var highlight := world.player.target_highlight
    _set_clock(world, 21, 30)
    assert_eq(highlight.modulate, Color.WHITE)
    world.player.set_target_tint(PlayerController.TargetTint.VALID)
    assert_eq(highlight.default_color, PlayerController.TARGET_VALID)

func test_the_season_and_weather_washes_still_stack_under_the_light() -> void:
    var world := _world()
    _set_clock(world, 19)
    var hud := world.hud
    var snapshot := world._session.snapshot()
    snapshot["weather"] = GameRules.weather_key(GameRules.Weather.RAINY)
    hud.render(snapshot)
    var root := hud.get_node("HudRoot") as Control
    assert_eq((root.get_node("WeatherTint") as ColorRect).color, GameHud.RAINY_TINT)
    assert_ne((root.get_node("SeasonTint") as ColorRect).color, Color.TRANSPARENT)
    assert_eq(_night_tint(world).color, NightLight.multiplier(19 * 60))
    assert_gt(_night_tint(world).get_index(), root.get_node("WeatherTint").get_index())
