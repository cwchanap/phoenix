extends GutTest
## HPA-1273 in the running shell: the truck card's three-way drives, the
## hills map, and Space gathering by contact with hold-to-work.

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

func _card(world: WorldShell) -> TruckPanel:
    return world.hud.get_node("HudRoot/TruckPanel") as TruckPanel

func _overlay(world: WorldShell) -> TravelOverlay:
    return world.hud.get_node("HudRoot/TravelOverlay") as TravelOverlay

func _finish_travel(world: WorldShell) -> void:
    var overlay := _overlay(world)
    var steps := 0
    while overlay.visible and overlay._tween != null and overlay._tween.is_valid() and steps < 16:
        overlay._tween.custom_step(0.5)
        steps += 1

func _stand(world: WorldShell, grid: Vector2, facing: WorldMath.Facing) -> void:
    world.player.global_position = WorldMath.grid_to_world(grid)
    world.player.facing = facing
    world.player.velocity = Vector2.ZERO
    await get_tree().physics_frame
    world._process(0.0)

func _face_truck(world: WorldShell, truck: Vector2i, facing: WorldMath.Facing) -> void:
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[facing]
    await _stand(world, Vector2(truck - offset) + Vector2(0.5, 0.5), facing)

func _press_enter(world: WorldShell) -> void:
    for pressed in [true, false]:
        var key := InputEventKey.new()
        key.keycode = KEY_ENTER
        key.physical_keycode = KEY_ENTER
        key.pressed = pressed
        world.get_viewport().push_input(key)

func _drive(world: WorldShell, destination: GameRules.MapId) -> void:
    world.interact()
    var card := _card(world)
    assert_true(card.visible, "E at the truck opens the card")
    card.select(card.destinations().find(destination))
    _press_enter(world)
    _finish_travel(world)

func _to_hills(world: WorldShell) -> void:
    await _face_truck(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    _drive(world, GameRules.MapId.HILLS)
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.HILLS)

func test_the_hills_play_their_own_music_after_the_drive() -> void:
    var world := _world()
    var music := world.hud.get_node("MusicPlayer") as AudioStreamPlayer
    assert_eq(music.stream, GameHud.MUSIC_FARM_DAY)
    await _to_hills(world)
    assert_eq(music.stream, GameHud.MUSIC_HILLS)
    var snapshot := world._session.snapshot()
    snapshot["time_minutes"] = GameHud.NIGHT_MUSIC_START_MINUTES
    assert_eq(GameHud.music_for(snapshot), GameHud.MUSIC_HILLS, "no night loop in the hills")

func test_the_truck_card_lists_the_two_other_places_and_each_drive_takes_thirty_minutes() -> void:
    var world := _world()
    var session := world._session
    var start := int(session.snapshot()["time_minutes"])
    await _face_truck(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    assert_eq(world.hud.prompt_text(), "[E] Kei truck")
    world.interact()
    var card := _card(world)
    assert_true(card.visible)
    assert_true(world.hud.has_blocking_modal())
    assert_eq(card.destinations(), [GameRules.MapId.TOWN, GameRules.MapId.HILLS])
    assert_eq(card.selected_destination(), GameRules.MapId.TOWN)
    assert_eq(card.drive_text(), "Drive to town · arrive 06:30")
    card.select(1)
    assert_eq(card.drive_text(), "Drive to the hills · arrive 06:30")
    _press_enter(world)
    assert_false(card.visible)
    assert_true(_overlay(world).visible)
    assert_eq((_overlay(world).get_node("Center/Column/Title") as Label).text, "Driving to the hills")
    _finish_travel(world)

    assert_eq(session.snapshot()["location"], GameRules.MapId.HILLS)
    assert_eq(int(session.snapshot()["time_minutes"]), start + GameRules.TRAVEL_MINUTES)
    var hills := world.get_child(0) as HillsMap
    assert_not_null(hills)
    assert_null(world.get_node_or_null("FarmMap"))
    assert_true(world.player.get_parent() == hills.get_node("Entities"))
    assert_eq(
        WorldMath.world_to_grid(world.player.global_position),
        Vector2(HillsContract.TRUCK_ARRIVAL) + Vector2(0.5, 0.5),
    )
    assert_null(world.farm_view, "farm-only views stay off in the hills")

    await _face_truck(world, HillsContract.TRUCK_CELL, WorldMath.Facing.UP)
    assert_eq(world.hud.prompt_text(), "[E] Kei truck")
    world.interact()
    assert_eq(card.destinations(), [GameRules.MapId.FARM, GameRules.MapId.TOWN])
    card.select(1)
    _press_enter(world)
    _finish_travel(world)
    assert_eq(session.snapshot()["location"], GameRules.MapId.TOWN)
    assert_not_null(world.get_node_or_null("TownMap"))
    assert_eq(int(session.snapshot()["time_minutes"]), start + 2 * GameRules.TRAVEL_MINUTES)

    await _face_truck(world, TownContract.TRUCK_CELL, WorldMath.Facing.LEFT)
    world.interact()
    assert_eq(card.destinations(), [GameRules.MapId.FARM, GameRules.MapId.HILLS])
    _press_enter(world)
    _finish_travel(world)
    assert_eq(session.snapshot()["location"], GameRules.MapId.FARM)
    assert_not_null(world.get_node_or_null("FarmMap"))
    assert_eq(int(session.snapshot()["time_minutes"]), start + 3 * GameRules.TRAVEL_MINUTES)

func test_esc_closes_the_truck_card_without_driving() -> void:
    var world := _world()
    await _face_truck(world, WorldContract.TRUCK_CELL, WorldMath.Facing.RIGHT)
    var before := world._session.snapshot()
    world.interact()
    assert_true(_card(world).visible)
    for pressed in [true, false]:
        var cancel := InputEventAction.new()
        cancel.action = &"ui_cancel"
        cancel.pressed = pressed
        world.get_viewport().push_input(cancel)
    assert_false(_card(world).visible)
    assert_false(world.hud.has_blocking_modal())
    assert_eq(world._session.snapshot(), before)
    assert_not_null(world.get_node_or_null("FarmMap"))

func test_the_hills_camera_and_map_come_from_the_contract() -> void:
    var world := _world()
    await _to_hills(world)
    var hills := world.get_child(0) as HillsMap
    assert_eq(hills.camera_bounds(), HillsContract.camera_bounds())
    var camera := world.player.get_node("Camera2D") as Camera2D
    var bounds := HillsContract.camera_bounds()
    assert_eq(camera.limit_left, int(bounds.position.x))
    assert_eq(camera.limit_top, int(bounds.position.y))
    assert_eq(camera.limit_right, int(bounds.end.x))
    assert_eq(camera.limit_bottom, int(bounds.end.y))

func test_space_gathers_the_faced_spot_by_contact_and_holding_keeps_working() -> void:
    var world := _world()
    await _to_hills(world)
    var session := world._session
    var index := HillsContract.spot_at(Vector2i(20, 6))
    assert_eq(HillsContract.spot_kind(index), GatherRules.SpotKind.BOULDER)
    # Against the boulder's south-west face: the probe slides past to (19,6),
    # but the faced spot within reach answers, like E.
    await _stand(world, Vector2(20.5, 7.25), WorldMath.Facing.UP)
    assert_ne(world.player.current_target_cell(), Vector2i(20, 6))
    assert_eq(world._work_target(), Vector2i(20, 6))
    assert_eq(world.hud.prompt_text(), "[Space] Mine stone · 2 stamina · hit 1 of 3")
    assert_eq(world.player.target_highlight.points, WorldMath.cell_diamond(Vector2i(20, 6)))

    var before := session.snapshot()
    world.use_target_action()
    var after := session.snapshot()
    assert_eq(int(after["bag"].get(&"stone", 0)), 1)
    assert_eq(int(after["time_minutes"]), int(before["time_minutes"]) + 20)
    assert_eq(int(after["stamina"]), int(before["stamina"]) - 2)
    world._process(0.0)
    assert_eq(world.hud.prompt_text(), "[Space] Mine stone · 2 stamina · hit 2 of 3")

    # A held Space keeps working the same spot, one hit per dwell.
    var press := InputEventAction.new()
    press.action = &"use_action"
    press.pressed = true
    world.get_viewport().push_input(press)
    assert_eq(int(session.snapshot()["bag"][&"stone"]), 2, "the fresh press hits once")
    world._process(WorldShell.ACTION_HOLD_DWELL_SECONDS)
    assert_eq(int(session.snapshot()["bag"][&"stone"]), 3, "the dwell hits again")
    world._process(WorldShell.ACTION_HOLD_DWELL_SECONDS)
    assert_eq(int(session.snapshot()["bag"][&"stone"]), 3, "a used-up boulder gives no more")
    var release := InputEventAction.new()
    release.action = &"use_action"
    release.pressed = false
    world.get_viewport().push_input(release)

    var hills := world.get_child(0) as HillsMap
    assert_true(hills.spot_shows_used_up(index))
    world._process(0.0)
    assert_eq(world.hud.prompt_text(), "Used up. Back in 4 nights.")
    var sfx := world.hud.get_node("SfxPlayer") as AudioStreamPlayer
    sfx.stream = null
    world.use_target_action()
    assert_eq(world.hud.prompt_text(), "Used up. Back in 4 nights.", "the bubble keeps saying when it is back")
    assert_eq(world.hud.toast_text(), "", "and the refusal adds no red toast")
    assert_eq(sfx.stream.resource_path, "res://assets/audio/cancel.wav", "the cancel cue still plays")

func test_every_refusal_but_used_up_still_raises_its_toast() -> void:
    var world := _world()
    var hud := world.hud
    var sfx := hud.get_node("SfxPlayer") as AudioStreamPlayer
    for code: GameRules.CommandCode in [
        GameRules.CommandCode.NOTHING_TO_GATHER,
        GameRules.CommandCode.BAG_FULL,
        GameRules.CommandCode.INSUFFICIENT_STAMINA,
        GameRules.CommandCode.ACTION_TOO_LATE,
        GameRules.CommandCode.NO_TARGET,
    ]:
        hud.show_feedback(code)
        assert_eq(hud.toast_text(), hud.feedback_text(code), "code %d keeps its toast" % code)
        assert_ne(hud.toast_text(), "")
    sfx.stream = null
    hud.show_feedback(GameRules.CommandCode.SPOT_USED_UP)
    assert_eq(hud.toast_text(), "", "a used-up spot adds no toast, and clears a stale one")
    assert_eq(sfx.stream.resource_path, "res://assets/audio/cancel.wav")
    assert_eq(hud.feedback_text(GameRules.CommandCode.SPOT_USED_UP), "That is used up for now.", "the blocked-prompt fallback copy stays")

func test_space_gather_pose_and_held_repeat_on_a_multi_hit_spot() -> void:
    # HPA-1276: animations stay enabled here so the pose proves which action a
    # MATERIAL_GATHERED result actually ran — every gather shares that code.
    var world := _world()
    world.action_animations_enabled = true
    await _to_hills(world)
    var session := world._session
    var cell := Vector2i(20, 6)
    world.player.set_physics_process(false)
    await _stand(world, Vector2(20.5, 7.25), WorldMath.Facing.UP)
    assert_eq(world._work_target(), cell)

    var press := InputEventAction.new()
    press.action = &"use_action"
    press.pressed = true
    world.get_viewport().push_input(press)

    # Hit 1: the boulder resolves MINE, shown as Swing + pickaxe — CHOP, CUT
    # and DIG would share the MATERIAL_GATHERED code but not this pose.
    assert_eq(int(session.snapshot()["bag"][&"stone"]), 1, "the fresh press hits once")
    assert_true(world.player.is_action_playing())
    assert_eq(world.player.facing, WorldMath.Facing.UP)
    assert_eq(world.player.player_sprite.region_rect, Rect2(0, 0, 256, 384), "Swing pose block")
    var overlay := world.player.tool_overlay
    assert_true(overlay.visible)
    assert_eq(overlay.region_rect, Rect2(512, 0, 256, 384), "pickaxe tool block")
    assert_eq(overlay.frame, world.player.player_sprite.frame)

    # Dwell satisfied under the pose still cannot dispatch; after the pose
    # the held gesture lands hit 2 on the stable target.
    var preview := session.preview_target_action(cell)
    assert_false(world._advance_action_hold(0.5, cell, preview))
    assert_eq(int(session.snapshot()["bag"][&"stone"]), 1)
    for _i in 20:
        world.player._physics_process(1.0 / Engine.physics_ticks_per_second)
    assert_false(world.player.is_action_playing())
    assert_true(world._advance_action_hold(0.01, cell, preview))
    assert_eq(int(session.snapshot()["bag"][&"stone"]), 2, "hit 2 after the pose unlocks")
    assert_true(world.player.is_action_playing())

    # Hit 3 repeats the same way; the used-up spot then refuses with no pose.
    for _i in 20:
        world.player._physics_process(1.0 / Engine.physics_ticks_per_second)
    preview = session.preview_target_action(cell)
    assert_true(world._advance_action_hold(0.5, cell, preview))
    assert_eq(int(session.snapshot()["bag"][&"stone"]), 3)
    for _i in 20:
        world.player._physics_process(1.0 / Engine.physics_ticks_per_second)
    preview = session.preview_target_action(cell)
    assert_false(world._advance_action_hold(0.5, cell, preview), "a used-up spot refuses")
    assert_eq(int(session.snapshot()["bag"][&"stone"]), 3)
    assert_false(world.player.is_action_playing())

    var release := InputEventAction.new()
    release.action = &"use_action"
    release.pressed = false
    world.get_viewport().push_input(release)

func test_each_gathering_hit_plays_the_sound_of_its_spot_kind() -> void:
    var expected := {
        GatherRules.SpotKind.CEDAR: "gather-chop",
        GatherRules.SpotKind.BOULDER: "gather-pickaxe",
        GatherRules.SpotKind.ORE_VEIN: "gather-pickaxe",
        GatherRules.SpotKind.BAMBOO: "gather-bamboo",
        GatherRules.SpotKind.REED_BED: "gather-reed",
        GatherRules.SpotKind.CLAY_BANK: "gather-clay",
    }
    assert_eq(GameHud.GATHER_SFX.size(), GatherRules.SpotKind.size(), "every kind has a sound")
    var world := _world()
    await _to_hills(world)
    var sfx := world.hud.get_node("SfxPlayer") as AudioStreamPlayer
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[WorldMath.Facing.RIGHT]
    var cell := Vector2i.ZERO
    for kind: GatherRules.SpotKind in expected:
        assert_eq(
            (GameHud.GATHER_SFX[kind] as AudioStream).resource_path,
            "res://assets/audio/%s.wav" % expected[kind],
            "kind %d" % kind,
        )
        for index in HillsContract.spot_count():
            if HillsContract.spot_kind(index) == kind:
                cell = HillsContract.spot_cell(index)
                break
        await _stand(world, Vector2(cell - offset) + Vector2(0.5, 0.5), WorldMath.Facing.RIGHT)
        assert_eq(world._work_target(), cell)
        sfx.stream = null
        world.use_target_action()
        assert_eq(sfx.stream, GameHud.GATHER_SFX[kind], "kind %d" % kind)
    # The last spot was a one-hit clay bank: a refusal keeps the cancel cue.
    assert_eq(GatherRules.hits(GatherRules.SpotKind.CLAY_BANK), 1, "clay banks take one hit")
    world.use_target_action()
    assert_eq(world.hud.toast_text(), "", "a used-up spot raises no toast")
    assert_eq(sfx.stream.resource_path, "res://assets/audio/cancel.wav")

func test_space_off_a_spot_says_nothing_to_gather_and_shows_no_prompt() -> void:
    var world := _world()
    await _to_hills(world)
    # On the quarry terrace facing the wall: the raw target is a cliff cell
    # and no spot is in reach, so the diamond stays neutral with no prompt.
    await _stand(world, Vector2(14.5, 2.2), WorldMath.Facing.UP)
    var target: Variant = world._work_target()
    assert_eq(target, world.player.current_target_cell())
    assert_eq(HillsContract.spot_at(target), -1)
    assert_eq(world.hud.prompt_text(), "")
    var before := world._session.snapshot()
    world.use_target_action()
    assert_eq(world.hud.toast_text(), "Nothing to gather here.")
    assert_eq(world._session.snapshot(), before)

func test_a_full_bag_refuses_gathering_with_the_bag_full_toast() -> void:
    var world := _world()
    var state := world._session.state()
    state["bag"] = {
        &"turnip_seeds": 3,
        &"potato": ItemRules.STACK_SIZE * (ItemRules.BAG_STACKS - 1),
    }
    assert_true(world._session.restore_state(state))
    await _to_hills(world)
    var cell := HillsContract.spot_cell(0)
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[WorldMath.Facing.RIGHT]
    await _stand(world, Vector2(cell - offset) + Vector2(0.5, 0.5), WorldMath.Facing.RIGHT)
    assert_eq(world._work_target(), cell)
    assert_eq(world.hud.prompt_text(), "Bag full. Send items home with I.")
    var before := world._session.snapshot()
    world.use_target_action()
    assert_eq(world.hud.toast_text(), "Bag full. Send items home with I.")
    assert_eq(world._session.snapshot(), before)

func test_the_bag_lists_gathered_materials_with_their_own_type() -> void:
    var world := _world()
    await _to_hills(world)
    var cell := HillsContract.spot_cell(HillsContract.spot_at(Vector2i(22, 12)))
    assert_eq(world._session.gather(cell), GameRules.CommandCode.MATERIAL_GATHERED)
    world._refresh_from_session()
    world.hud.open_bag()
    var bag := world.hud.get_node("HudRoot/BagPanel") as BagPanel
    var reed := -1
    for index in bag.stacks().size():
        if bag.stacks()[index]["item"] == &"reed":
            reed = index
    assert_ne(reed, -1, "the reeds are in the bag")
    bag._select_index(reed)
    assert_eq(bag.detail_title_text(), "Reed")
    assert_eq(bag.detail_type_text(), "Material")
    assert_eq(bag.detail_description_text(), "Cut from the reed beds around the hills pond.")
    assert_eq(bag.detail_favourite_text(), "")
    assert_false(bag.detail_store_tag_visible())
    world.hud.close_bag()
