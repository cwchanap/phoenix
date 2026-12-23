extends GutTest

## HPA-958 on screen: the stone in the brush by the field, a story talk in
## place of the daily card, the 1 June field (framing, wind, husks,
## portraits) by each route into it, and the calendar's last-month page.

const FIRST_OF_APRIL := 32
const END_OF_MAY := 92
const FIRST_OF_JUNE := 93
const STONE := WorldContract.STONE_CELL
const PROMPT := "[E] Look in the brush"


func after_each() -> void:
    TranslationServer.set_locale("en")


func _spawn_world(state: Variant = null) -> WorldShell:
    var world := (load("res://scenes/world/world.tscn") as PackedScene).instantiate() as WorldShell
    world.clock_running = false
    world.action_animations_enabled = false
    if state != null:
        world.configure(state, null)
    add_child_autoqfree(world)
    (world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay).animate = false
    (world.hud.get_node("HudRoot/StoryScenePanel") as StoryScenePanel).animate = false
    if state == null:
        _close_scene()
    return world


## Esc: skips the prologue or the story scene, whichever is up.
func _close_scene() -> void:
    for pressed in [true, false]:
        var escape := InputEventAction.new()
        escape.action = &"ui_cancel"
        escape.pressed = pressed
        get_viewport().push_input(escape)


## The world's session moved to day `day`, with `story` played.
func _on_day(world: WorldShell, day: int, story: Dictionary = {}) -> void:
    var state := world._session.state()
    SeasonFixture.on_day(state, day)
    state["story"] = story
    assert_eq(SessionStateValidator.state_error(state), "")
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()


## The farmer beside `target`, facing it.
func _face(world: WorldShell, target: Vector2i, facing: WorldMath.Facing) -> void:
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[facing]
    world.player.global_position = WorldMath.grid_to_world(
        Vector2(target - offset) + Vector2.ONE * 0.5
    )
    world.player.facing = facing
    world.player.velocity = Vector2.ZERO
    await get_tree().physics_frame
    world._process(0.0)


func _scene(world: WorldShell) -> StoryScenePanel:
    return world.hud.get_node("HudRoot/StoryScenePanel") as StoryScenePanel


func _panel(world: WorldShell, panel_name: String) -> Control:
    return world.hud.get_node("HudRoot/" + panel_name) as Control


func _line_player(world: WorldShell) -> LinePlayer:
    return _scene(world).find_child("LinePlayer", true, false) as LinePlayer


func _music(world: WorldShell) -> AudioStreamPlayer:
    return world.hud.get_node("MusicPlayer") as AudioStreamPlayer


func _wind(world: WorldShell) -> AudioStreamPlayer:
    return world.hud.get_node("StoryWind") as AudioStreamPlayer


func _river(world: WorldShell) -> AudioStreamPlayer:
    return world.hud.get_node("RiverAmbience") as AudioStreamPlayer


func _stone_texture(world: WorldShell) -> String:
    var sprite := world.get_node("FarmMap/Entities/BoundaryStone/Sprite2D") as Sprite2D
    return sprite.texture.resource_path.get_file()


func _ring_visible(world: WorldShell) -> bool:
    return (world.get_node("FarmMap/StoneRing") as Sprite2D).visible


## The corner of the stone that shows in the waiting bush.
func _peek(world: WorldShell) -> Sprite2D:
    return world.get_node("FarmMap/Entities/BoundaryStone/Peek") as Sprite2D


func _assert_uncovered(world: WorldShell) -> void:
    assert_eq(_stone_texture(world), "boundary-stone-cracked.png")
    assert_true(_ring_visible(world))
    assert_false(_peek(world).visible, "no second stone behind it")


## The stone's scene up to and past the line that brushes the moss off, on
## `day` with `story` already played.
func _assert_brushing_line_uncovers_the_stone(
    day: int, story: Dictionary, line_count: int
) -> void:
    var world := _spawn_world()
    _on_day(world, day, story)
    await _face(world, STONE, WorldMath.Facing.RIGHT)
    world.interact()
    var panel := _scene(world)
    assert_eq(panel.dot_count(), line_count)
    for _line in 5:
        assert_eq(_stone_texture(world), "bush.png", panel.line_counter_text())
        assert_false(_ring_visible(world), panel.line_counter_text())
        assert_true(_peek(world).visible, "the corner stays until he brushes it")
        world._refresh_from_session()
        _line_player(world).advance()
    assert_eq(panel.line_counter_text(), "6 / %d" % line_count)
    assert_string_starts_with(_line_player(world).visible_text(), "He crouches")
    _assert_uncovered(world)
    world._refresh_from_session()
    _assert_uncovered(world)
    TranslationServer.set_locale("ja")
    world._refresh_from_session()
    _assert_uncovered(world)
    TranslationServer.set_locale("en")
    _line_player(world).advance()
    _assert_uncovered(world)
    _close_scene()
    assert_false(panel.visible)
    _assert_uncovered(world)


func _assert_secret_summer_card(world: WorldShell) -> void:
    var card := _panel(world, "MorningSummaryPanel") as MorningSummaryPanel
    assert_true(card.visible)
    var state := card.summary_state()
    assert_true(state["season_visible"], "the season card stays")
    assert_eq(state["season_headline"], "Summer begins")
    assert_eq(state["season_crops"], [&"tomato", &"corn", &"eggplant", &"melon"])
    assert_eq(state["season_withered"], "", "the field is for the scene to show")
    var jingle := world.hud.get_node("JinglePlayer") as AudioStreamPlayer
    assert_false(jingle.playing, "no jingle over it")


func _limits(camera: Camera2D) -> Rect2:
    return Rect2(
        camera.limit_left,
        camera.limit_top,
        camera.limit_right - camera.limit_left,
        camera.limit_bottom - camera.limit_top,
    )


## The camera is on the field, with all of it above the scene's text box.
func _assert_framed(world: WorldShell) -> void:
    var zoom := WorldContract.CAMERA_ZOOM
    var centre := WorldMath.grid_to_world(Rect2(WorldContract.FARM_PATCH).get_center())
    var view := WorldMath.view_above(centre, StoryScenePanel.COVERED_HEIGHT, zoom)
    var limits := _limits(world.player.camera)
    assert_almost_eq(limits.position.x, view.position.x, 1.0)
    assert_almost_eq(limits.position.y, view.position.y, 1.0)
    assert_almost_eq(limits.size.x, view.size.x, 2.0)
    assert_almost_eq(limits.size.y, view.size.y, 2.0)
    assert_eq(world.player.camera.zoom, Vector2.ONE * zoom)
    var clear := Rect2(
        view.position,
        Vector2(view.size.x, view.size.y - StoryScenePanel.COVERED_HEIGHT / zoom),
    )
    for cell in WorldContract.farm_cells():
        for point in WorldMath.cell_diamond(cell):
            assert_true(clear.has_point(point), "cell %s shows above the box" % cell)
    world._process(0.0)
    assert_false(world.player.highlight_enabled)
    assert_false((world.get_node("TargetHighlight") as Line2D).visible, "no target diamond")


func _assert_unframed(world: WorldShell) -> void:
    var map := world.get_node("FarmMap") as FarmMap
    var bounds := map.camera_bounds()
    var limits := _limits(world.player.camera)
    assert_almost_eq(limits.position.x, bounds.position.x, 1.0)
    assert_almost_eq(limits.position.y, bounds.position.y, 1.0)
    assert_almost_eq(limits.size.x, bounds.size.x, 2.0)
    assert_almost_eq(limits.size.y, bounds.size.y, 2.0)
    assert_true(world.player.highlight_enabled)


## 31 May with a young and a ripe Turnip still in the ground.
func _plant_spring_crops(world: WorldShell) -> void:
    var state := world._session.state()
    var growths := [0, GameRules.growth_nights(GameRules.CropKind.TURNIP)]
    for index in growths.size():
        state["farm"][index]["tilled"] = true
        state["farm"][index]["crop"] = {
            "kind": &"turnip",
            "growth": growths[index],
            "dry_nights": 0,
            "watered_today": false,
        }
    assert_eq(SessionStateValidator.state_error(state), "")
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()


func _assert_withered_scene(world: WorldShell, lines: int) -> void:
    var panel := _scene(world)
    assert_true(panel.visible, "S5 is on screen")
    assert_eq(world._session.snapshot()["pending_scene"], &"s5_withered")
    assert_eq(panel.dot_count(), lines)
    assert_eq(panel.line_counter_text(), "1 / %d" % lines)
    assert_null(_music(world).stream, "no music over the field")
    assert_false(_music(world).playing)
    assert_true(_wind(world).playing, "only the wind")
    assert_false(_river(world).playing)
    var portrait := _line_player(world).find_child("Portrait", true, false) as TextureRect
    for index in lines:
        assert_false(portrait.visible, "nobody stands beside line %d" % (index + 1))
        _line_player(world).advance()


func test_the_brush_is_a_bush_until_1_april_then_asks_to_be_looked_into() -> void:
    var world := _spawn_world()
    await _face(world, STONE, WorldMath.Facing.RIGHT)
    assert_eq(_stone_texture(world), "bush.png")
    assert_false(_ring_visible(world))
    assert_ne(world.hud.prompt_text(), PROMPT)
    world.interact()
    assert_eq(world.hud.toast_text(), "Nothing to interact with.")
    assert_false(_scene(world).visible)

    _on_day(world, FIRST_OF_APRIL)
    world._process(0.0)
    assert_eq(_stone_texture(world), "bush.png", "still a bush until he looks")
    assert_eq(world.hud.prompt_text(), PROMPT)
    world.interact()
    assert_true(_scene(world).visible)
    assert_eq(world._session.snapshot()["story"], {&"s3_stone": FIRST_OF_APRIL})
    assert_eq(world._session.snapshot()["pending_scene"], &"s3_stone")
    assert_eq(_stone_texture(world), "bush.png", "still a bush while the scene plays")
    assert_false(_ring_visible(world))
    _assert_unframed(world)
    assert_eq(_music(world).stream, GameHud.MUSIC_FARM_DAY, "the stone keeps the farm's music")
    assert_false(_wind(world).playing)

    _close_scene()
    assert_false(_scene(world).visible)
    assert_eq(_stone_texture(world), "boundary-stone-cracked.png", "the stone once it closes")
    assert_true(_ring_visible(world))
    assert_false(_peek(world).visible)
    world._process(0.0)
    assert_ne(world.hud.prompt_text(), PROMPT, "nothing left to look into")
    world.interact()
    assert_false(_scene(world).visible)


func test_a_corner_of_the_stone_shows_in_the_bush_only_while_it_waits() -> void:
    var world := _spawn_world()
    assert_false(_peek(world).visible, "an ordinary bush before April")
    _on_day(world, FIRST_OF_APRIL, {&"s2_harvest": FIRST_OF_APRIL - 4})
    assert_false(_peek(world).visible, "an ordinary bush in the cooldown")
    _on_day(world, FIRST_OF_APRIL)
    assert_true(_peek(world).visible)
    assert_eq(_peek(world).texture, FarmMap.STONE_TEXTURE)
    assert_eq(_stone_texture(world), "bush.png")
    var bush := world.get_node("FarmMap/Entities/BoundaryStone") as Node2D
    assert_false(
        bush.is_in_group("player_occluder"),
        "a bush that faded would leave the stone floating",
    )


func test_the_stone_appears_on_the_line_that_brushes_it() -> void:
    await _assert_brushing_line_uncovers_the_stone(FIRST_OF_APRIL, {}, 12)


func test_the_late_stone_scene_uncovers_the_stone_too() -> void:
    await _assert_brushing_line_uncovers_the_stone(
        FIRST_OF_JUNE + 10, {&"s5_withered": FIRST_OF_JUNE}, 11
    )


func test_the_1_june_card_keeps_the_field_for_its_scene() -> void:
    var world := _spawn_world()
    _on_day(world, END_OF_MAY)
    _plant_spring_crops(world)
    world._use_door(WorldContract.HOUSE_DOOR_CELL)
    assert_eq(
        world._session.sleep(HouseContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED
    )
    var morning := world._session.state()
    assert_eq(int(morning["pending_morning_summary"]["season_withered"]), 2)
    world._refresh_from_session()
    world.hud.month_report_acknowledged.emit()
    _assert_secret_summer_card(world)

    var continued := _spawn_world(morning)
    continued.hud.month_report_acknowledged.emit()
    _assert_secret_summer_card(continued)


func test_e_reaches_the_brush_from_the_grass_on_the_path_side() -> void:
    var world := _spawn_world()
    _on_day(world, FIRST_OF_APRIL)
    assert_eq(WorldContract.material_at(STONE + Vector2i.RIGHT), "grass")
    assert_eq(WorldContract.material_at(STONE + Vector2i.RIGHT * 2), "path")
    world.player.global_position = WorldMath.grid_to_world(Vector2(STONE) + Vector2(1.3, 0.5))
    world.player.facing = WorldMath.Facing.LEFT
    world.player.velocity = Vector2.ZERO
    await get_tree().physics_frame
    world._process(0.0)
    assert_eq(world.hud.prompt_text(), PROMPT)
    world.interact()
    assert_true(_scene(world).visible)


func test_the_shipping_bin_keeps_e_while_the_brush_waits() -> void:
    var world := _spawn_world()
    _on_day(world, FIRST_OF_APRIL)
    await _face(world, WorldContract.SHIPPING_CELL, WorldMath.Facing.UP)
    assert_eq(world.hud.prompt_text(), "[E] Shipping")
    world.interact()
    assert_true(_panel(world, "ShippingPanel").visible)
    assert_eq(world._session.snapshot()["story"], {})


func test_a_story_talk_opens_the_scene_and_the_next_talk_the_daily_card() -> void:
    var world := _spawn_world()
    _on_day(world, FIRST_OF_APRIL + 1, {&"s3_stone": FIRST_OF_APRIL})
    assert_eq(
        world._session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.TRAVELLED,
    )
    world.load_map(GameMap.Arrival.TRUCK)
    var gen_san := TownContract.villager_cell(VillagerRules.VillagerId.FARMER)
    await _face(world, gen_san, WorldMath.Facing.UP)

    world.interact()
    assert_true(_scene(world).visible, "the story takes the talk")
    assert_eq(_music(world).stream, GameHud.MUSIC_MYSTERY)
    assert_true(_music(world).playing)
    assert_false(_panel(world, "DialoguePanel").visible)
    var lines: Array = StoryRules.beat(&"s3_gen_san")["lines"]
    var player := _line_player(world)
    var portrait := player.find_child("Portrait", true, false) as TextureRect
    var kenji_beside_him := 0
    for line in lines:
        if int(line["kind"]) == ContentRules.LineKind.NARRATION:
            assert_false(portrait.visible)
        else:
            assert_true(portrait.visible, "Gen-san stays up")
            assert_eq(portrait.texture.resource_path.get_file(), "%s.png" % (
                VillagerRules.PORTRAIT_NAMES[VillagerRules.VillagerId.FARMER]
            ))
            var speaks: bool = line.has("villager")
            assert_eq(portrait.modulate, Color.WHITE if speaks else LinePlayer.STORY_LISTENER_TINT)
            kenji_beside_him += 0 if speaks else 1
        player.advance()
    assert_gt(kenji_beside_him, 0)
    assert_eq(LinePlayer.STORY_LISTENER_TINT.a, 1.0, "the town never shows through him")
    assert_false(_scene(world).visible, "the last line closes the scene")
    assert_eq(_music(world).stream, GameHud.MUSIC_TOWN, "the town's own music comes back")
    assert_true(_music(world).playing)

    world._process(0.0)
    world.interact()
    assert_true(_panel(world, "DialoguePanel").visible, "a second talk is the daily card")
    assert_false(_scene(world).visible)


func test_s5_walking_out_of_the_house_frames_the_withered_field_in_the_wind() -> void:
    var world := _spawn_world()
    _on_day(world, END_OF_MAY, {&"s4_ledger": 80})
    _plant_spring_crops(world)
    world._use_door(WorldContract.HOUSE_DOOR_CELL)
    assert_eq(
        world._session.sleep(HouseContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED
    )
    world._refresh_from_session()
    world.hud.month_report_acknowledged.emit()
    world.hud.morning_summary_acknowledged.emit()
    assert_false(_scene(world).visible, "not while he is indoors")

    world._use_door(HouseContract.DOOR_CELL)
    _assert_framed(world)
    var view := world.farm_view
    for index in 2:
        var cell: Vector2i = WorldContract.farm_cells()[index]
        var husk := view.get_node("FarmCrop_%d_%d/Sprite2D" % [cell.x, cell.y]) as Sprite2D
        assert_true(husk.visible, "the husk stands where the crop did")
        assert_eq((husk.material as ShaderMaterial).shader, FarmView.HUSK_SHADER, "and reads grey")
        view.set_target_cell(cell)
        assert_false(
            (husk.get_node("ReadinessSparkle") as Sprite2D).visible, "a husk is never ripe"
        )

    _assert_withered_scene(world, 21)
    assert_false(_scene(world).visible)
    _assert_unframed(world)
    assert_eq(_music(world).stream, GameHud.MUSIC_FARM_DAY, "the music comes back")
    assert_true(_music(world).playing)
    assert_false(_wind(world).playing, "the wind drops")
    assert_true(_river(world).playing, "and the river is heard again")


func test_the_wind_follows_the_sound_setting_through_its_scene() -> void:
    var world := _spawn_world()
    _on_day(world, FIRST_OF_JUNE)
    var hud := world.hud
    var snapshot := world._session.snapshot()
    snapshot["pending_scene"] = &"s5_withered"
    hud._settings.sound = 0
    hud.apply_settings()
    hud.render(snapshot)
    assert_false(_wind(world).playing, "muted from the start")

    hud._settings.sound = UiSettings.DEFAULT_SOUND
    hud.apply_settings()
    assert_true(_wind(world).playing, "the unmute starts it")
    assert_false(_river(world).playing, "but not the river")
    assert_eq(
        _wind(world).volume_db,
        hud._settings.db_for_level(UiSettings.DEFAULT_SOUND),
        "the quiet take plays without the ambience headroom",
    )
    var playback := _wind(world).get_stream_playback()
    hud.render(snapshot)
    assert_same(_wind(world).get_stream_playback(), playback, "a render never restarts it")

    hud._settings.sound = 0
    hud.apply_settings()
    assert_false(_wind(world).playing)
    snapshot["pending_scene"] = &""
    hud.render(snapshot)
    hud._settings.sound = UiSettings.DEFAULT_SOUND
    hud.apply_settings()
    assert_false(_wind(world).playing, "a scene closed while muted leaves no wind behind")
    assert_true(_river(world).playing)


func test_the_ledger_talk_brings_the_mystery_loop_and_hanas_does_not() -> void:
    var world := _spawn_world()
    var snapshot := world._session.snapshot()
    snapshot["location"] = GameRules.MapId.TOWN
    snapshot["pending_scene"] = &"s4_ledger"
    assert_eq(GameHud.music_for(snapshot), GameHud.MUSIC_MYSTERY)
    snapshot["pending_scene"] = &"s35_cafe"
    assert_eq(GameHud.music_for(snapshot), GameHud.MUSIC_TOWN)


func test_s5_delayed_past_1_june_still_shows_the_withered_plants() -> void:
    var world := _spawn_world()
    _on_day(world, END_OF_MAY, {&"s4_ledger": 80})
    _plant_spring_crops(world)
    world._use_door(WorldContract.HOUSE_DOOR_CELL)
    for _night in 2:
        assert_eq(
            world._session.sleep(HouseContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED
        )
        world._session.acknowledge_month_report()
        assert_eq(world._session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    world._refresh_from_session()

    world._use_door(HouseContract.DOOR_CELL)
    assert_eq(int(world._session.snapshot()["day"]), FIRST_OF_JUNE + 1)
    _assert_framed(world)
    var plants: Array[Sprite2D] = []
    for index in 2:
        var cell: Vector2i = WorldContract.farm_cells()[index]
        plants.append(
            world.farm_view.get_node("FarmCrop_%d_%d/Sprite2D" % [cell.x, cell.y]) as Sprite2D
        )
    for plant in plants:
        assert_true(plant.visible, "the plants he touches are there")
        assert_eq((plant.material as ShaderMaterial).shader, FarmView.HUSK_SHADER)

    _assert_withered_scene(world, 21)
    for plant in plants:
        assert_false(plant.visible, "bare soil once the scene closes")
        assert_null(plant.material)
    _assert_unframed(world)


func test_s5_after_a_market_night_waits_for_both_morning_cards() -> void:
    var world := _spawn_world()
    _on_day(world, END_OF_MAY)
    assert_eq(
        world._session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.TRAVELLED,
    )
    world.load_map(GameMap.Arrival.TRUCK)
    await _face(world, TownContract.MARKET_CELL, WorldMath.Facing.UP)
    world.interact()
    world.hud.market_confirmed.emit()
    assert_true(_panel(world, "MonthReportPanel").visible)
    assert_false(_scene(world).visible)
    _assert_unframed(world)

    world.hud.month_report_acknowledged.emit()
    assert_true(_panel(world, "MorningSummaryPanel").visible)
    _assert_unframed(world)

    world.hud.morning_summary_acknowledged.emit()
    _assert_framed(world)
    _assert_withered_scene(world, 20)
    _assert_unframed(world)


func test_a_continue_on_1_june_plays_s5_after_the_summary() -> void:
    var session := SeasonFixture.session_on(END_OF_MAY)
    assert_eq(session.acknowledge_intro(), GameRules.CommandCode.INTRO_ACKNOWLEDGED)
    HouseFixture.enter(session)
    assert_eq(session.sleep(HouseContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)

    var world := _spawn_world(session.state())
    assert_eq(int(world._session.snapshot()["day"]), FIRST_OF_JUNE)
    assert_false(_scene(world).visible, "the morning cards come first")
    world.hud.month_report_acknowledged.emit()
    world.hud.morning_summary_acknowledged.emit()
    _assert_framed(world)
    _assert_withered_scene(world, 20)
    _assert_unframed(world)


func test_untilling_a_husks_cell_drops_its_grey_and_a_ripe_cells_sparkle() -> void:
    var world := _spawn_world()
    _on_day(world, FIRST_OF_JUNE)
    var view := world.farm_view
    var cells := WorldContract.farm_cells()
    var snapshot := world._session.snapshot()
    snapshot["farm"][0]["tilled"] = true
    snapshot["farm"][1]["tilled"] = true
    snapshot["farm"][1]["crop"] = {
        "kind": &"tomato", "growth": 4, "dry_nights": 0, "watered_today": false,
    }
    snapshot["husks"] = [{"cell": cells[0], "kind": &"turnip", "growth": 1}]
    view.refresh(snapshot)
    view.set_target_cell(cells[1])
    var husk := view.get_node("FarmCrop_%d_%d/Sprite2D" % [cells[0].x, cells[0].y]) as Sprite2D
    var sparkle := view.get_node(
        "FarmCrop_%d_%d/Sprite2D/ReadinessSparkle" % [cells[1].x, cells[1].y]
    ) as Sprite2D
    assert_not_null(husk.material)
    assert_true(sparkle.visible)

    view.refresh(world._session.snapshot())
    assert_null(husk.material)
    assert_false(sparkle.visible)


func test_market_day_shows_its_weather_unless_ripe_crops_fill_the_row() -> void:
    var world := _spawn_world()
    _on_day(world, END_OF_MAY)
    var calendar := _panel(world, "CalendarPanel") as CalendarPanel
    var ripe: Array[StringName] = [&"turnip", &"potato", &"strawberry", &"komatsuna"]
    for count in [0, 1, 4]:
        var state := world._session.state()
        for index in count:
            state["farm"][index]["tilled"] = true
            state["farm"][index]["crop"] = {
                "kind": ripe[index],
                "growth": GameRules.growth_nights(GameRules.CROP_KEYS.find(ripe[index])),
                "dry_nights": 0,
                "watered_today": false,
            }
        assert_true(world._session.restore_state(state))
        calendar.open_panel(world._session.snapshot())
        calendar.visible = true
        await get_tree().process_frame
        await get_tree().process_frame
        var today := calendar.day_state(31)
        assert_true(today["today"])
        assert_true(today["market"])
        assert_eq((today["readiness_kinds"] as Array).size(), count)
        assert_eq(today["weather_known"], count < 2, "%d ripe crops" % count)
        # 31 May is a Monday: its column stays as wide as the next one.
        var monday := calendar._cells[calendar._slot_for(24)]["cell"] as Control
        var tuesday := calendar._cells[calendar._slot_for(25)]["cell"] as Control
        assert_almost_eq(monday.size.x, tuesday.size.x, 1.0, "%d ripe crops widen no column" % count)


func test_the_calendar_keeps_31_may_and_its_market_on_the_page_before_june() -> void:
    var world := _spawn_world()
    _on_day(world, FIRST_OF_JUNE, {&"s5_withered": FIRST_OF_JUNE})
    var state := world._session.state()
    state["last_month_weather"][29] = &"rainy"  # 30 May
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    var calendar := _panel(world, "CalendarPanel") as CalendarPanel
    calendar.open_panel(world._session.snapshot())
    calendar.turn_page(-1)
    assert_eq(calendar.page_start(), CalendarRules.month_start(END_OF_MAY))
    var last_day := calendar.day_state(31)
    assert_true(last_day["past"])
    assert_true(last_day["weather_known"])
    assert_true(last_day["market"])
    var icon := func(day_of_month: int) -> String:
        var weather := calendar._cells[calendar._slot_for(day_of_month)]["weather"] as TextureRect
        return weather.texture.resource_path.get_file()
    assert_eq(icon.call(30), "rain.png", "May's own weather")
    assert_eq(icon.call(31), "sun.png")
