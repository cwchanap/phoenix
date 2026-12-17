extends GutTest
## HPA-1275 in the running shell: the farm door and the farmhouse swap, the
## house the HouseMap builds from its contract and the furniture it draws,
## rain and tint staying outdoors, and the Bag's furniture rows.

const TATAMI := &"tatami_mat"
const TABLE := &"low_table"
const CUSHION := &"floor_cushion"
const SCREEN := &"folding_screen"
const NOBODY: Array[Vector2i] = []

func _world() -> WorldShell:
    var world := (load("res://scenes/world/world.tscn") as PackedScene).instantiate() as WorldShell
    world.clock_running = false
    add_child_autoqfree(world)
    (world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay).animate = false
    for pressed in [true, false]:
        var cancel := InputEventAction.new()
        cancel.action = &"ui_cancel"
        cancel.pressed = pressed
        world.get_viewport().push_input(cancel)
    return world

## Seeds the session on the farm with a bag and a layout, then redraws.
func _seed(world: WorldShell, bag: Dictionary, layout: Array = [], weather := &"sunny") -> void:
    var state := world._session.state()
    state["bag"] = bag
    state["furniture"] = layout
    state["weather"] = weather
    var history: Array = state["weather_history"]
    history[history.size() - 1] = weather
    state["weather_history"] = history
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()

func _piece(item_id: StringName, cell: Vector2i, flipped := false) -> Dictionary:
    return HouseFixture.piece(item_id, cell, flipped)

## Whether the farmer standing at `grid` overlaps no placed piece: a pose a
## real walk can reach, since the pieces block him (`_set_pose`-style tests
## bypass physics, so they check this themselves).
func _clear_of_furniture(world: WorldShell, grid: Vector2) -> bool:
    var half := Vector2.ONE * WorldContract.PLAYER_HALF_EXTENT
    var body := Rect2(grid - half, half * 2.0)
    for entry in world._session.snapshot()["furniture"]:
        var piece := Rect2(HouseContract.footprint(StringName(entry["item"]), entry["cell"], bool(entry["flipped"])))
        if piece.intersects(body):
            return false
    return true

func _stand(world: WorldShell, grid: Vector2, facing: WorldMath.Facing) -> void:
    world.player.global_position = WorldMath.grid_to_world(grid)
    world.player.facing = facing
    world.player.velocity = Vector2.ZERO
    await get_tree().physics_frame
    world._process(0.0)

## E at the farm door from the yard.
func _go_inside(world: WorldShell) -> void:
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[WorldMath.Facing.UP]
    await _stand(
        world, Vector2(WorldContract.HOUSE_DOOR_CELL - offset) + Vector2(0.5, 0.5), WorldMath.Facing.UP
    )
    world.interact()
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.HOUSE)

## E at the house door, standing in its contact slice.
func _go_outside(world: WorldShell) -> void:
    await _stand(world, Vector2(HouseContract.DOOR_CELL) + Vector2(0.5, 0.3), WorldMath.Facing.UP)
    world.interact()
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.FARM)

## Walks the farmer `frames` physics frames from `start` along `direction`
## (grid axes) and returns where he stopped, in cells. His own
## _physics_process would zero a velocity set from here (no keys held), so the
## probe drives move_and_slide() itself, after one physics frame so newly built
## collisions and the teleport are in the space.
func _walk(world: WorldShell, start: Vector2, direction: Vector2, frames: int) -> Vector2:
    world.player.set_physics_process(false)
    world.player.global_position = WorldMath.grid_to_world(start)
    await get_tree().physics_frame
    var velocity := WorldMath.grid_delta_to_world(direction).normalized() * WorldContract.MOVE_SPEED
    for _frame in frames:
        world.player.velocity = velocity
        world.player.move_and_slide()
        await get_tree().physics_frame
    world.player.set_physics_process(true)
    return WorldMath.world_to_grid(world.player.global_position)

func _house(world: WorldShell) -> HouseMap:
    return world.get_node("HouseMap") as HouseMap

func _names(node: Node) -> Array:
    return node.get_children().map(func(child: Node) -> String: return String(child.name))

# --- the swap ------------------------------------------------------------------

func test_the_door_swaps_the_map_and_keeps_the_player_camera_and_hud() -> void:
    var world := _world()
    var player := world.player
    var camera := player.get_node("Camera2D") as Camera2D
    var hud := world.hud
    var rain := world.rain_layer
    var session := world._session
    var before := session.snapshot()
    assert_not_null(world.get_node_or_null("FarmMap"))

    await _go_inside(world)
    var house := _house(world)
    assert_not_null(house)
    assert_eq(world.get_child(0), house, "the map is the first World child")
    assert_eq(_names(world), ["HouseMap", "RainLayer", "TargetHighlight", "GameHud"])
    assert_null(world.get_node_or_null("FarmMap"))
    assert_same(world.player, player)
    assert_same(world.get_node("%Player"), player)
    assert_same(player.get_node("Camera2D"), camera)
    assert_same(world.hud, hud)
    assert_same(world.rain_layer, rain)
    assert_same(world._session, session)
    assert_same(player.get_parent(), house.get_node("Entities"))
    assert_eq(player.get_index(), 0)
    assert_eq(
        WorldMath.world_to_grid(player.global_position), HouseContract.DOOR_ARRIVAL,
        "he arrives just inside the door",
    )
    assert_eq(player.facing, WorldMath.Facing.DOWN, "facing into the room")
    var bounds := HouseContract.camera_bounds()
    assert_eq(camera.limit_left, int(bounds.position.x))
    assert_eq(camera.limit_top, int(bounds.position.y))
    assert_eq(camera.limit_right, int(bounds.end.x))
    assert_eq(camera.limit_bottom, int(bounds.end.y))
    assert_null(world.farm_view, "farm-only views stay off indoors")
    var inside := session.snapshot()
    assert_eq(inside["time_minutes"], before["time_minutes"], "the door costs no time")
    assert_eq(inside["stamina"], before["stamina"])

    await _go_outside(world)
    assert_not_null(world.get_node_or_null("FarmMap"))
    assert_null(world.get_node_or_null("HouseMap"))
    assert_eq(_names(world), ["FarmMap", "RainLayer", "TargetHighlight", "GameHud"])
    assert_same(world.player, player)
    assert_same(player.get_node("Camera2D"), camera)
    assert_same(world.hud, hud)
    assert_same(player.get_parent(), world.get_node("FarmMap/Entities"))
    assert_eq(
        WorldMath.world_to_grid(player.global_position),
        Vector2(WorldContract.HOUSE_DOOR_CELL) + Vector2(0.5, 0.5),
        "he comes out on the farm door's step",
    )
    assert_eq(player.facing, WorldMath.Facing.DOWN, "facing away from the house")
    assert_not_null(world.farm_view)
    assert_eq(session.snapshot(), before, "out again, nothing about the day changed")

func test_the_door_prompts_follow_the_active_map() -> void:
    var world := _world()
    var hud := world.hud
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[WorldMath.Facing.UP]
    await _stand(
        world,
        Vector2(WorldContract.HOUSE_DOOR_CELL - offset) + Vector2(0.5, 0.5),
        WorldMath.Facing.UP,
    )
    assert_eq(hud.prompt_text(), "[E] Go inside")
    world.interact()
    await _stand(world, Vector2(HouseContract.BED_CELL) + Vector2(0.5, 1.3), WorldMath.Facing.UP)
    assert_eq(hud.prompt_text(), "[E] Go to bed")
    await _stand(world, Vector2(HouseContract.DOOR_CELL) + Vector2(0.5, 0.3), WorldMath.Facing.UP)
    assert_eq(hud.prompt_text(), "[E] Go outside")
    await _stand(world, Vector2(6.5, 4.5), WorldMath.Facing.UP)
    assert_eq(hud.prompt_text(), "", "nothing to do in the middle of the room")

func test_the_door_is_not_a_blocking_modal_and_works_over_a_morning_summary() -> void:
    var world := _world()
    await _go_inside(world)
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[WorldMath.Facing.UP]
    await _stand(world, Vector2(HouseContract.BED_CELL - offset) + Vector2(0.5, 0.5), WorldMath.Facing.UP)
    world._session.sleep(HouseContract.BED_CELL)
    world._refresh_from_session()
    assert_not_null(world._session.snapshot()["pending_morning_summary"])
    # A real session command, as E would send it; the summary stays pending.
    world._use_door(HouseContract.DOOR_CELL)
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.FARM)
    assert_not_null(world.get_node_or_null("FarmMap"))
    assert_not_null(world._session.snapshot()["pending_morning_summary"])

func test_a_wrong_door_leaves_the_map_alone() -> void:
    var world := _world()
    var before := world._session.snapshot()
    world._use_door(HouseContract.DOOR_CELL)
    assert_eq(world._session.snapshot(), before)
    assert_not_null(world.get_node_or_null("FarmMap"))
    assert_null(world.get_node_or_null("HouseMap"))

func test_the_truck_card_never_lists_the_house() -> void:
    var world := _world()
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[WorldMath.Facing.RIGHT]
    await _stand(
        world, Vector2(WorldContract.TRUCK_CELL - offset) + Vector2(0.5, 0.5), WorldMath.Facing.RIGHT
    )
    world.interact()
    var card := world.hud.get_node("HudRoot/TruckPanel") as TruckPanel
    assert_true(card.visible)
    assert_eq(card.destinations(), [GameRules.MapId.TOWN, GameRules.MapId.HILLS] as Array[GameRules.MapId])
    assert_false(card.destinations().has(GameRules.MapId.HOUSE))
    assert_eq((card.find_child("Destinations", true, false) as Control).get_child_count(), 2)

# --- the room ---------------------------------------------------------------------

func test_the_house_builds_its_room_from_the_contract() -> void:
    var world := _world()
    await _go_inside(world)
    var house := _house(world)
    assert_eq(
        _names(house),
        ["Void", "Ground", "Walls", "FlatPieces", "StaticCollision", "FurnitureCollision", "Entities"],
    )
    var ground := house.get_node("Ground") as TileMapLayer
    assert_eq(ground.get_used_cells().size(), HouseContract.MAP_SIZE.x * HouseContract.MAP_SIZE.y)
    assert_eq(_names(house.get_node("Walls")), ["WallRight", "WallLeft", "Door"])
    var corner := WorldMath.grid_to_world(Vector2.ZERO) - Vector2(0.0, HouseContract.WALL_HEIGHT)
    assert_eq((house.get_node("Walls/Door") as Node2D).position, corner + WorldMath.grid_delta_to_world(Vector2(HouseContract.DOOR_CELL)))
    var void_rect := house.get_node("Void") as ColorRect
    assert_true(Rect2(void_rect.position, void_rect.size).encloses(HouseContract.camera_bounds()))

    # The futon: a sort proxy over its footprint anchor, fading, and a solid body.
    var entities := house.get_node("Entities") as Node2D
    assert_eq(_names(entities), ["Player", "FutonSortProxy"])
    var proxy := entities.get_node("FutonSortProxy") as Node2D
    assert_eq(proxy.position, WorldMath.footprint_ground_anchor(HouseContract.bed_footprint()))
    var futon := proxy.get_node("Futon") as Node2D
    assert_true(futon.is_in_group("player_occluder"))
    assert_eq(world._multi_cell_occluders.keys(), ["Futon"])

    var body := house.get_node("StaticCollision") as StaticBody2D
    var perimeter := WorldContract.perimeter_footprints(HouseContract.MAP_SIZE)
    assert_eq(body.get_child_count(), perimeter.size() + 1)
    for index in perimeter.size():
        var band := body.get_node("PerimeterCollision%d" % index) as CollisionPolygon2D
        assert_eq(band.polygon, WorldMath.footprint_to_polygon(perimeter[index]))
    assert_eq(
        (body.get_node("PropCollision0") as CollisionPolygon2D).polygon,
        WorldMath.footprint_to_polygon(HouseContract.bed_footprint()),
    )
    assert_eq(house.get_node("FlatPieces").get_child_count(), 0, "no furniture yet")
    assert_eq(house.get_node("FurnitureCollision").get_child_count(), 0)

    # The futon is solid to the farmer; the open floor is not.
    var grid := await _walk(world, Vector2(3.5, 1.6), Vector2(0.0, -1.0), 30)
    assert_lt(grid.y, 1.3, "he walked up to the futon")
    assert_gte(grid.y, 1.0 + WorldContract.PLAYER_HALF_EXTENT - 0.02, "and stopped at its foot")

func test_rain_the_weather_tint_and_the_season_stay_outdoors() -> void:
    var world := _world()
    _seed(world, {}, [], &"rainy")
    var weather_tint := world.hud.get_node("HudRoot/WeatherTint") as ColorRect
    var season_tint := world.hud.get_node("HudRoot/SeasonTint") as ColorRect
    var rain := world.rain_layer
    assert_true(rain.is_rain_falling())
    assert_eq(weather_tint.color, GameHud.RAINY_TINT)
    var season_colour := season_tint.color
    assert_ne(season_colour, Color.TRANSPARENT)

    await _go_inside(world)
    assert_same(world.rain_layer, rain)
    assert_false(rain.is_rain_falling(), "no streaks indoors")
    assert_false(rain.is_processing())
    assert_eq(weather_tint.color, Color.TRANSPARENT)
    assert_eq(season_tint.color, Color.TRANSPARENT)
    assert_eq(world._session.snapshot()["weather"], &"rainy", "it is still raining outside")

    await _go_outside(world)
    assert_true(rain.is_rain_falling(), "the rain is back at the door")
    assert_eq(weather_tint.color, GameHud.RAINY_TINT)
    assert_eq(season_tint.color, season_colour)

func test_the_farmhouse_plays_its_own_music_at_every_hour() -> void:
    var world := _world()
    var music := world.hud.get_node("MusicPlayer") as AudioStreamPlayer
    var sfx := world.hud.get_node("SfxPlayer") as AudioStreamPlayer
    await _go_inside(world)
    assert_eq(music.stream, GameHud.MUSIC_HOUSE)
    # The door sound survives the map swap that follows it.
    assert_eq(sfx.stream, GameHud.DOOR_SFX, "the door slides going in")
    var snapshot := world._session.snapshot()
    snapshot["time_minutes"] = GameHud.NIGHT_MUSIC_START_MINUTES
    assert_eq(GameHud.music_for(snapshot), GameHud.MUSIC_HOUSE, "no night loop indoors")
    sfx.stream = null
    await _go_outside(world)
    assert_eq(music.stream, GameHud.MUSIC_FARM_DAY)
    assert_eq(sfx.stream, GameHud.DOOR_SFX, "and coming out")

# --- furniture ------------------------------------------------------------------------

func _layout() -> Array:
    return [
        _piece(TATAMI, Vector2i(2, 2)),
        _piece(TABLE, Vector2i(2, 2)),
        _piece(CUSHION, Vector2i(6, 5)),
        _piece(SCREEN, Vector2i(7, 2), true),
    ]

func test_placed_furniture_is_drawn_standing_in_entities_and_the_mat_flat() -> void:
    var world := _world()
    _seed(world, {}, _layout())
    await _go_inside(world)
    var house := _house(world)
    var entities := house.get_node("Entities") as Node2D
    var flat := house.get_node("FlatPieces") as Node2D

    assert_eq(_names(flat), ["Furniture0"], "the mat lies in the below-actor layer")
    var mat := flat.get_node("Furniture0") as Node2D
    assert_eq(mat.get_node_or_null("Shadow"), null, "no shadow under a mat")
    assert_false(mat.is_in_group("player_occluder"), "the farmer walks over it")
    assert_eq(mat.position, WorldMath.footprint_ground_anchor(Rect2(2, 2, 2, 2)))
    assert_eq((mat.get_node("Sprite2D") as Sprite2D).texture.resource_path, ItemRules.furniture_art_path(TATAMI))
    assert_lt(flat.z_index, entities.z_index)
    assert_gt(flat.z_index, (house.get_node("Ground") as TileMapLayer).z_index)

    assert_eq(
        _names(entities),
        ["Player", "FutonSortProxy", "Furniture1SortProxy", "Furniture2", "Furniture3SortProxy"],
        "standing pieces join the Y-sort, the multi-cell ones under a sort proxy",
    )
    var table := entities.get_node("Furniture1SortProxy/Furniture1") as Node2D
    var cushion := entities.get_node("Furniture2") as Node2D
    var screen := entities.get_node("Furniture3SortProxy/Furniture3") as Node2D
    for piece in [table, cushion, screen]:
        assert_true((piece as Node).is_in_group("player_occluder"))
        assert_not_null(piece.get_node_or_null("Shadow"))
    # HPA-992: the table and the cushion are too low to hide the farmer.
    assert_true(table.is_in_group(GameMap.LOW_PROP_GROUP))
    assert_true(cushion.is_in_group(GameMap.LOW_PROP_GROUP))
    assert_false(screen.is_in_group(GameMap.LOW_PROP_GROUP))
    assert_eq(cushion.position, WorldMath.footprint_ground_anchor(Rect2(6, 5, 1, 1)))
    assert_false((table.get_node("Sprite2D") as Sprite2D).flip_h)
    assert_true((screen.get_node("Sprite2D") as Sprite2D).flip_h, "the flipped screen is drawn mirrored")
    assert_eq(
        entities.get_node("Furniture3SortProxy").position,
        WorldMath.footprint_ground_anchor(Rect2(7, 2, 1, 2)),
        "a flipped 2x1 sorts on its 1x2 footprint",
    )

    # Standing pieces are solid, the mat is not.
    var body := house.get_node("FurnitureCollision") as StaticBody2D
    assert_eq(body.get_child_count(), 3)
    assert_eq(
        (body.get_node("FurnitureCollision0") as CollisionPolygon2D).polygon,
        WorldMath.footprint_to_polygon(Rect2(2, 2, 2, 1)),
    )
    assert_eq(
        (body.get_node("FurnitureCollision1") as CollisionPolygon2D).polygon,
        WorldMath.footprint_to_polygon(Rect2(6, 5, 1, 1)),
    )
    assert_eq(
        (body.get_node("FurnitureCollision2") as CollisionPolygon2D).polygon,
        WorldMath.footprint_to_polygon(Rect2(7, 2, 1, 2)),
    )

    # The shell sorts the multi-cell pieces, not the cushion.
    assert_eq(
        world._multi_cell_occluders.keys(), ["Futon", "Furniture1", "Furniture3"],
        "the shell sees the layout's multi-cell occluders",
    )
    assert_eq(world._multi_cell_occluders["Furniture1"]["footprint"], Rect2(2, 2, 2, 1))
    assert_eq(world._multi_cell_occluders["Furniture3"]["footprint"], Rect2(7, 2, 1, 2))

func test_the_farmer_walks_over_a_mat_but_not_through_a_table_until_it_is_picked_up() -> void:
    var world := _world()
    _seed(world, {TABLE: 1}, [_piece(TATAMI, Vector2i(2, 5))])
    await _go_inside(world)
    var east := Vector2(1.0, 0.0)
    var south := Vector2(0.0, 1.0)
    var stop := WorldContract.PLAYER_HALF_EXTENT
    # A step is about 0.045 cells, so 90 frames cover about four cells.
    var over := await _walk(world, Vector2(0.6, 6.0), east, 90)
    assert_gt(over.x, 4.2, "he walks onto the mat and off its far side")

    # A flipped table (1 x 2) placed through the session blocks him at its side.
    assert_eq(
        world._session.place_furniture(TABLE, Vector2i(5, 3), true, NOBODY),
        GameRules.CommandCode.FURNITURE_PLACED,
    )
    world._refresh_from_session()
    var blocked := await _walk(world, Vector2(3.0, 4.0), east, 60)
    assert_gt(blocked.x, 4.5, "he walked up to the flipped table")
    assert_lte(blocked.x, 5.0 - stop + 0.02, "and stopped at its side")

    # Picked up, the table's cells are open floor again.
    assert_eq(world._session.pick_up_furniture(Vector2i(5, 3)), GameRules.CommandCode.FURNITURE_PICKED_UP)
    world._refresh_from_session()
    var through := await _walk(world, Vector2(3.0, 4.0), east, 60)
    assert_gt(through.x, 5.4, "he walks through where it stood")

    # Unflipped (2 x 1), it blocks him walking south into its long side.
    assert_eq(
        world._session.place_furniture(TABLE, Vector2i(5, 5), false, NOBODY),
        GameRules.CommandCode.FURNITURE_PLACED,
    )
    world._refresh_from_session()
    var short := await _walk(world, Vector2(6.0, 3.0), south, 60)
    assert_gt(short.y, 4.5, "he walked up to the table")
    assert_lte(short.y, 5.0 - stop + 0.02, "and stopped at its edge")

func test_the_house_redraws_only_when_the_layout_changes() -> void:
    var world := _world()
    _seed(world, {TABLE: 1}, [_piece(TABLE, Vector2i(2, 2)), _piece(CUSHION, Vector2i(6, 5))])
    await _go_inside(world)
    var house := _house(world)
    var table := house.get_node("Entities/Furniture0SortProxy/Furniture0") as Node
    var cushion := house.get_node("Entities/Furniture1") as Node
    var collision := house.get_node("FurnitureCollision/FurnitureCollision0") as Node

    # A game minute and the like refresh with the same list: nothing is rebuilt.
    world._refresh_from_session()
    house.refresh(world._session.snapshot())
    assert_same(house.get_node("Entities/Furniture0SortProxy/Furniture0"), table)
    assert_same(house.get_node("Entities/Furniture1"), cushion)
    assert_same(house.get_node("FurnitureCollision/FurnitureCollision0"), collision)

    # A real change rebuilds everything, and the shell re-reads the occluders.
    assert_eq(
        world._session.place_furniture(TABLE, Vector2i(2, 5), true, NOBODY),
        GameRules.CommandCode.FURNITURE_PLACED,
    )
    world._refresh_from_session()
    assert_ne(house.get_node("Entities/Furniture0SortProxy/Furniture0"), table)
    assert_false(table.is_inside_tree(), "the old pieces left the room")
    assert_eq(world._multi_cell_occluders.keys(), ["Futon", "Furniture0", "Furniture2"])
    assert_eq(house.get_node("FurnitureCollision").get_child_count(), 3)

    # Picking one up drops it from the room and the occluders again.
    assert_eq(world._session.pick_up_furniture(Vector2i(2, 5)), GameRules.CommandCode.FURNITURE_PICKED_UP)
    world._refresh_from_session()
    assert_eq(world._multi_cell_occluders.keys(), ["Futon", "Furniture0"])
    assert_null(house.get_node_or_null("Entities/Furniture2SortProxy"))
    assert_eq(house.get_node("FurnitureCollision").get_child_count(), 2)

    # The next visit builds the same room from the saved layout.
    await _go_outside(world)
    await _go_inside(world)
    var again := _house(world)
    assert_eq(_names(again.get_node("Entities")), ["Player", "FutonSortProxy", "Furniture0SortProxy", "Furniture1"])

func test_the_farmer_sorts_in_front_of_and_behind_a_table_and_a_screen() -> void:
    var world := _world()
    _seed(world, {}, [_piece(TABLE, Vector2i(3, 4)), _piece(SCREEN, Vector2i(6, 3), true)])
    await _go_inside(world)
    var house := _house(world)
    var table_proxy := house.get_node("Entities/Furniture0SortProxy") as Node2D
    var screen_proxy := house.get_node("Entities/Furniture1SortProxy") as Node2D
    var proxy_anchors := {
        table_proxy: WorldMath.footprint_ground_anchor(Rect2(3, 4, 2, 1)),
        screen_proxy: WorldMath.footprint_ground_anchor(Rect2(6, 3, 1, 2)),
    }
    var cases := [
        # [label, proxy, farmer's grid position, is the farmer drawn in front]
        ["south of the table", table_proxy, Vector2(3.5, 5.4), true],
        ["east of the table's face", table_proxy, Vector2(5.4, 4.5), true],
        ["north of the table", table_proxy, Vector2(3.5, 3.2), false],
        ["west of the table", table_proxy, Vector2(2.2, 4.5), false],
        ["south of the flipped screen", screen_proxy, Vector2(6.5, 5.5), true],
        ["east of the flipped screen", screen_proxy, Vector2(7.4, 3.5), true],
        ["north of the flipped screen", screen_proxy, Vector2(6.5, 2.3), false],
        ["west of the flipped screen", screen_proxy, Vector2(5.4, 3.5), false],
    ]
    for entry in cases:
        world.player.global_position = WorldMath.grid_to_world(entry[2])
        world._update_occluder_fade(0.0)
        var farmer_y := world.player.position.y
        var proxy: Node2D = entry[1]
        if entry[3]:
            assert_lt(proxy.position.y, farmer_y, "%s: he draws over it" % entry[0])
        else:
            assert_gt(proxy.position.y, farmer_y, "%s: it draws over him" % entry[0])
        # The piece itself stays on its footprint's anchor, whatever the sort.
        var piece := proxy.get_child(0) as Node2D
        assert_eq(piece.global_position.round(), proxy_anchors[proxy].round(), "%s: it stays put" % entry[0])

func test_the_farmer_behind_a_screen_fades_it_and_in_front_does_not() -> void:
    var world := _world()
    _seed(world, {}, [_piece(SCREEN, Vector2i(3, 4))])
    await _go_inside(world)
    var house := _house(world)
    var screen := house.get_node("Entities/Furniture0SortProxy/Furniture0") as Node2D
    var sprite := screen.get_node("Sprite2D") as Sprite2D
    # Directly behind the screen, in the shadow of its drawn height.
    world.player.global_position = WorldMath.grid_to_world(Vector2(3.6, 3.7))
    world._update_occluder_fade(1.0)
    assert_almost_eq(sprite.self_modulate.a, WorldShell.FADE_ALPHA, 0.01, "he shows through the screen")
    world.player.global_position = WorldMath.grid_to_world(Vector2(3.5, 5.4))
    world._update_occluder_fade(1.0)
    assert_eq(sprite.self_modulate.a, 1.0, "in front it is opaque")

func test_the_farmer_behind_a_low_table_never_fades_it() -> void:
    var world := _world()
    _seed(world, {}, [_piece(TABLE, Vector2i(2, 2))])
    await _go_inside(world)
    var table := _house(world).get_node("Entities/Furniture0SortProxy/Furniture0") as Node2D
    var sprite := table.get_node("Sprite2D") as Sprite2D
    # Squarely behind its middle, as close as the table lets him stand.
    var behind := Vector2(3.0, 1.8)
    assert_true(_clear_of_furniture(world, behind), "he can really stand there")
    world.player.global_position = WorldMath.grid_to_world(behind)
    assert_true(ArtCover.covers(sprite, world.player.player_sprite), "it is drawn over his boots")
    world._update_occluder_fade(1.0)
    assert_eq(sprite.self_modulate.a, 1.0, "yet a table is too low to hide him")

# --- the Bag ------------------------------------------------------------------------

func _spawn_bag() -> BagPanel:
    var top := CanvasLayer.new()
    top.layer = 128
    add_child_autoqfree(top)
    var bag := (load("res://scenes/ui/bag_panel.tscn") as PackedScene).instantiate() as BagPanel
    top.add_child(bag)
    return bag

func test_the_bag_shows_furniture_with_its_caption_and_no_price() -> void:
    var session := GameSession.new()
    var state := session.state()
    state["bag"] = {TABLE: 2, TATAMI: 1}
    state["warehouse"] = {CUSHION: 3}
    assert_true(session.restore_state(state))
    var bag := _spawn_bag()
    bag.open_panel(session.snapshot())
    await get_tree().process_frame
    assert_eq(bag.stacks(), [{"item": TATAMI, "count": 1}, {"item": TABLE, "count": 2}], "table order")
    assert_eq(bag.detail_title_text(), "Tatami mat")
    assert_eq(bag.detail_type_text(), "Furniture")
    assert_eq(bag.detail_description_text(), ItemRules.item(TATAMI)["note"])
    assert_eq(bag.detail_chip_texts(), ["In bag 1", "Stored 0"], "no price chips on furniture")
    assert_eq(bag.action_text(), "Send to warehouse")
    bag.select_tab(BagPanel.Tab.WAREHOUSE)
    assert_eq(bag.detail_title_text(), "Floor cushion")
    assert_eq(bag.detail_type_text(), "Furniture")
    assert_eq(bag.action_text(), "Bring to bag", "the farm is home")

    # The farmhouse is home too: the warehouse opens there.
    var snapshot := session.snapshot()
    snapshot["location"] = GameRules.MapId.HOUSE
    bag.present(snapshot)
    assert_eq(bag.action_text(), "Bring to bag")
    assert_true(bag.action_enabled())
    snapshot["location"] = GameRules.MapId.TOWN
    bag.present(snapshot)
    assert_false(bag.action_enabled(), "but not in town")

func test_the_shipping_bin_never_lists_furniture() -> void:
    var world := _world()
    _seed(world, {TABLE: 2, TATAMI: 1, &"turnip": 3})
    var shipping := world.hud.get_node("HudRoot/ShippingPanel") as ShippingPanel
    shipping.open_panel(world._session.snapshot())
    for item_id in shipping.shown_items():
        assert_false(ItemRules.is_furniture(item_id), "the bin lists %s" % item_id)
    assert_true(shipping.shown_items().has(&"turnip"))

# --- fading (HPA-992) -----------------------------------------------------------------

func test_low_furniture_never_fades_while_a_tall_piece_does() -> void:
    var world := _world()
    _seed(world, {}, [
        _piece(CUSHION, Vector2i(6, 5)),
        _piece(&"bamboo_shelf", Vector2i(3, 5)),
        _piece(TABLE, Vector2i(2, 2)),
    ])
    await _go_inside(world)
    var entities := _house(world).get_node("Entities") as Node2D
    var cushion := entities.get_node("Furniture0") as Node2D
    var shelf := entities.get_node("Furniture1") as Node2D
    var table := entities.get_node("Furniture2SortProxy/Furniture2") as Node2D
    var farmer := world.player.player_sprite
    # Right behind a piece's front, as close as it lets him stand, where a
    # tall piece's art is drawn over his legs. A cushion is so low that none of
    # its art reaches him from any pose he can reach, so only its group keeps
    # it solid (checked above), and here it must simply stay solid.
    var cushion_pose := Vector2(6.5, 4.8)
    var shelf_pose := Vector2(3.5, 4.8)
    var table_pose := Vector2(3.0, 1.8)
    for pose in [[cushion, cushion_pose], [shelf, shelf_pose], [table, table_pose]]:
        var piece := pose[0] as Node2D
        var sprite := piece.get_node("Sprite2D") as Sprite2D
        assert_true(_clear_of_furniture(world, pose[1]), "%s: he can really stand there" % piece.name)
        world.player.global_position = WorldMath.grid_to_world(pose[1])
        world._process(1.0)
        assert_gte(piece.global_position.y, world.player.global_position.y, "%s sorts in front" % piece.name)
        if piece != cushion:
            assert_true(ArtCover.covers(sprite, farmer), "%s is drawn over him" % piece.name)
    world.player.global_position = WorldMath.grid_to_world(cushion_pose)
    world._process(1.0)
    assert_almost_eq((cushion.get_node("Sprite2D") as Sprite2D).self_modulate.a, 1.0, 0.001, "the cushion stays solid")
    world.player.global_position = WorldMath.grid_to_world(shelf_pose)
    world._process(1.0)
    assert_almost_eq((shelf.get_node("Sprite2D") as Sprite2D).self_modulate.a, 0.45, 0.001, "the shelf fades")
    world.player.global_position = WorldMath.grid_to_world(table_pose)
    world._process(1.0)
    assert_almost_eq((table.get_node("Sprite2D") as Sprite2D).self_modulate.a, 1.0, 0.001, "the low table stays solid too")
