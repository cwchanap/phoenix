extends GutTest
## HPA-1275: the farmhouse's room, the eight furniture rows and the one
## placement rule (HouseContract.can_place), without a session or a scene.

const TATAMI := &"tatami_mat"
const TABLE := &"low_table"
const CUSHION := &"floor_cushion"
const SCREEN := &"folding_screen"

func _can(layout: Array, item_id: StringName, cell: Vector2i, flipped := false, standing := []) -> bool:
    return HouseContract.can_place(layout, item_id, cell, flipped, standing)

func _piece(item_id: StringName, cell: Vector2i, flipped := false) -> Dictionary:
    return HouseFixture.piece(item_id, cell, flipped)

func test_the_room_door_and_futon_are_the_authored_ones() -> void:
    assert_eq(HouseContract.MAP_SIZE, Vector2i(10, 8))
    assert_eq(HouseContract.floor_rect(), Rect2i(0, 0, 10, 8))
    assert_eq(HouseContract.DOOR_CELLS, [Vector2i(6, 0), Vector2i(7, 0)] as Array[Vector2i])
    assert_eq(HouseContract.BED_RECT, Rect2i(3, 0, 2, 1))
    assert_eq(HouseContract.BED_CELL, Vector2i(3, 0))
    assert_eq(HouseContract.DOOR_FOOTPRINT, Rect2(6.0, -0.25, 2.0, 0.25))
    assert_true(
        HouseContract.DOOR_CELLS.has(Vector2i(HouseContract.DOOR_ARRIVAL)),
        "the farmer arrives on a door cell",
    )
    var regions := HouseContract.interact_regions()
    assert_eq(regions.size(), 2)
    assert_eq(regions[0]["cell"], HouseContract.BED_CELL)
    assert_eq(regions[0]["footprint"], Rect2(HouseContract.BED_RECT))
    assert_eq(regions[1]["cell"], HouseContract.DOOR_CELL)
    assert_eq(regions[1]["footprint"], HouseContract.DOOR_FOOTPRINT)
    assert_eq(HouseContract.blocking_props().size(), 1, "only the futon is a fixed prop")
    assert_true(HouseContract.multi_cell_occluders().has("Futon"))

func test_the_door_and_bed_constants_follow_their_cells() -> void:
    var door_span := Rect2i(HouseContract.DOOR_CELLS[0], Vector2i(HouseContract.DOOR_CELLS.size(), 1))
    var contact := HouseContract.DOOR_FOOTPRINT
    assert_eq(contact.position.x, float(door_span.position.x), "the contact starts at the first door cell")
    assert_eq(contact.size.x, float(door_span.size.x), "and spans every door cell")
    assert_eq(contact.end.y, float(door_span.position.y), "it sits just beyond the wall, against the bay")
    assert_eq(
        Vector2i(HouseContract.DOOR_ARRIVAL), HouseContract.DOOR_CELLS[1],
        "the farmer arrives on the second door cell, facing in",
    )
    assert_eq(HouseContract.DOOR_ARRIVAL.x, float(door_span.get_center().x), "on the seam between the two")

func test_the_world_view_is_the_project_canvas_over_the_camera_zoom() -> void:
    var canvas := Vector2(
        float(ProjectSettings.get_setting("display/window/size/viewport_width")),
        float(ProjectSettings.get_setting("display/window/size/viewport_height")),
    )
    assert_eq(WorldContract.VIEW_SIZE, canvas / WorldContract.CAMERA_ZOOM)

func test_the_camera_frames_a_whole_view_centred_on_the_room() -> void:
    var bounds := HouseContract.camera_bounds()
    var room := HouseContract.room_bounds()
    assert_true(bounds.encloses(room))
    assert_gte(bounds.size.x, WorldContract.VIEW_SIZE.x)
    assert_gte(bounds.size.y, WorldContract.VIEW_SIZE.y)
    assert_true(bounds.get_center().is_equal_approx(room.get_center()))

func test_eight_furniture_rows_with_the_ticket_sizes_and_only_the_mat_flat() -> void:
    var expected := {
        &"tatami_mat": [Vector2i(2, 2), true],
        &"low_table": [Vector2i(2, 1), false],
        &"floor_cushion": [Vector2i(1, 1), false],
        &"bamboo_shelf": [Vector2i(1, 1), false],
        &"paper_lantern": [Vector2i(1, 1), false],
        &"folding_screen": [Vector2i(2, 1), false],
        &"stone_lantern": [Vector2i(1, 1), false],
        &"clay_brazier": [Vector2i(1, 1), false],
    }
    assert_eq(ItemRules.furniture_ids().size(), 8)
    for item_id in expected:
        assert_true(ItemRules.is_furniture(item_id), String(item_id))
        assert_eq(ItemRules.type_of(item_id), ItemRules.ItemType.FURNITURE)
        assert_eq(ItemRules.furniture_size(item_id), expected[item_id][0], "%s size" % item_id)
        assert_eq(ItemRules.is_flat(item_id), expected[item_id][1], "%s flat" % item_id)
        assert_false(ItemRules.is_sellable(item_id), "%s cannot be sold" % item_id)
        assert_true(ResourceLoader.exists(ItemRules.icon_path(item_id)), "%s icon" % item_id)
        assert_true(ResourceLoader.exists(ItemRules.furniture_art_path(item_id)), "%s art" % item_id)
    assert_false(ItemRules.is_furniture(&"turnip"))
    assert_false(ItemRules.is_furniture(&"wood"))
    assert_false(ItemRules.is_furniture(&"pebble"), "an unknown id is not furniture")
    for item_id in ItemRules.sellable_ids():
        assert_false(ItemRules.is_furniture(item_id), "%s is not on the bin's list" % item_id)

func test_only_the_pieces_too_low_to_hide_the_farmer_are_low() -> void:
    var low: Array[StringName] = [&"low_table", &"floor_cushion", &"stone_lantern", &"clay_brazier"]
    for item_id in ItemRules.furniture_ids():
        assert_eq(ItemRules.is_low(item_id), low.has(item_id), "%s low" % item_id)
    assert_false(ItemRules.is_low(&"turnip"), "a non-furniture row is never low")

func test_flipping_swaps_a_two_by_one_and_leaves_a_square_alone() -> void:
    var cell := Vector2i(2, 3)
    assert_eq(HouseContract.footprint(TABLE, cell, false), Rect2i(2, 3, 2, 1))
    assert_eq(HouseContract.footprint(TABLE, cell, true), Rect2i(2, 3, 1, 2))
    assert_eq(HouseContract.footprint(SCREEN, cell, true), Rect2i(2, 3, 1, 2))
    assert_eq(HouseContract.footprint(TATAMI, cell, false), Rect2i(2, 3, 2, 2))
    assert_eq(HouseContract.footprint(TATAMI, cell, true), Rect2i(2, 3, 2, 2), "the mat stays 2x2")
    assert_eq(HouseContract.footprint(CUSHION, cell, true), Rect2i(2, 3, 1, 1))

func test_a_piece_must_lie_wholly_on_the_floor() -> void:
    assert_true(_can([], CUSHION, Vector2i(0, 7)))
    assert_true(_can([], CUSHION, Vector2i(9, 7)), "the far corner cell")
    assert_false(_can([], CUSHION, Vector2i(-1, 3)))
    assert_false(_can([], CUSHION, Vector2i(3, -1)))
    assert_false(_can([], CUSHION, Vector2i(10, 3)))
    assert_false(_can([], CUSHION, Vector2i(3, 8)))
    assert_true(_can([], TABLE, Vector2i(8, 7)), "a table on the last two columns")
    assert_false(_can([], TABLE, Vector2i(9, 7)), "its second cell is off the floor")
    assert_true(_can([], TABLE, Vector2i(9, 6), true), "flipped it lies down the last column")
    assert_false(_can([], TABLE, Vector2i(9, 7), true))
    assert_true(_can([], TATAMI, Vector2i(8, 6)))
    assert_false(_can([], TATAMI, Vector2i(9, 6)))

func test_nothing_goes_on_the_futon_or_in_the_door_bay() -> void:
    for cell in [Vector2i(3, 0), Vector2i(4, 0)]:
        assert_false(_can([], CUSHION, cell), "cushion on the futon %s" % cell)
    assert_false(_can([], TABLE, Vector2i(2, 0)), "a table reaching onto the futon")
    assert_false(_can([], TATAMI, Vector2i(3, 0)), "a mat on the futon")
    assert_false(_can([], TATAMI, Vector2i(4, 0)), "a mat half on the futon")
    assert_false(_can([], TABLE, Vector2i(3, 0), true), "flipped, from the futon's own cell")
    assert_true(_can([], TATAMI, Vector2i(3, 1)), "a mat right below the futon is fine")
    assert_true(_can([], CUSHION, Vector2i(2, 0)), "so is the cell beside it")
    assert_true(_can([], CUSHION, Vector2i(5, 0)))

    for cell in HouseContract.DOOR_CELLS:
        assert_false(_can([], CUSHION, cell), "cushion in the door bay %s" % cell)
        assert_false(_can([], TATAMI, cell), "a mat in the door bay %s" % cell)
    assert_false(_can([], TABLE, Vector2i(5, 0)), "a table reaching the first door cell")
    assert_false(_can([], TABLE, Vector2i(7, 0)), "a table starting on the second")
    assert_true(_can([], TABLE, Vector2i(8, 0)), "the wall beyond the bay is furnishable")
    assert_true(_can([], TATAMI, Vector2i(6, 1)), "a mat just in front of the door")

func test_flat_pieces_may_not_overlap_flat_pieces() -> void:
    var layout := [_piece(TATAMI, Vector2i(2, 2))]
    assert_false(_can(layout, TATAMI, Vector2i(2, 2)), "on top")
    assert_false(_can(layout, TATAMI, Vector2i(3, 3)), "one cell shifted")
    assert_false(_can(layout, TATAMI, Vector2i(1, 1)), "the corner cell overlaps")
    assert_true(_can(layout, TATAMI, Vector2i(4, 2)), "edge to edge")
    assert_true(_can(layout, TATAMI, Vector2i(2, 4)))

func test_standing_pieces_may_not_overlap_standing_pieces() -> void:
    var layout := [_piece(TABLE, Vector2i(2, 2))]
    assert_false(_can(layout, CUSHION, Vector2i(2, 2)))
    assert_false(_can(layout, CUSHION, Vector2i(3, 2)), "the table's second cell")
    assert_true(_can(layout, CUSHION, Vector2i(2, 3)), "beside the table")
    assert_true(_can(layout, CUSHION, Vector2i(4, 2)))
    assert_false(_can(layout, SCREEN, Vector2i(3, 2)), "a screen overlapping at one cell")
    assert_false(_can(layout, SCREEN, Vector2i(2, 1), true), "flipped, it reaches down onto the table")
    assert_true(_can(layout, SCREEN, Vector2i(2, 1)), "a screen behind it")
    # Flipping the placed table changes what it covers.
    var flipped := [_piece(TABLE, Vector2i(2, 2), true)]
    assert_true(_can(flipped, CUSHION, Vector2i(3, 2)), "the flipped table left that cell")
    assert_false(_can(flipped, CUSHION, Vector2i(2, 3)), "and covers the one below")

func test_a_standing_piece_sits_on_a_mat_and_a_mat_goes_under_one() -> void:
    var mat_first := [_piece(TATAMI, Vector2i(2, 2))]
    assert_true(_can(mat_first, TABLE, Vector2i(2, 2)), "a table on the mat")
    assert_true(_can(mat_first, CUSHION, Vector2i(3, 3)), "a cushion on its corner")
    var table_first := [_piece(TABLE, Vector2i(2, 2))]
    assert_true(_can(table_first, TATAMI, Vector2i(2, 2)), "a mat laid under the table")
    var both := [_piece(TATAMI, Vector2i(2, 2)), _piece(TABLE, Vector2i(2, 2))]
    assert_false(_can(both, CUSHION, Vector2i(2, 2)), "the table still stops a cushion")
    assert_false(_can(both, TATAMI, Vector2i(2, 2)), "and the mat stops a mat")
    assert_true(HouseContract.layout_is_valid(both))

func test_a_standing_piece_may_not_cover_the_farmer_but_a_mat_may() -> void:
    var feet: Array[Vector2i] = [Vector2i(5, 5)]
    assert_false(_can([], CUSHION, Vector2i(5, 5), false, feet))
    assert_false(_can([], TABLE, Vector2i(4, 5), false, feet), "a table reaching his cell")
    assert_false(_can([], TABLE, Vector2i(5, 4), true, feet), "flipped, too")
    assert_true(_can([], CUSHION, Vector2i(6, 5), false, feet), "the next cell is free")
    assert_true(_can([], TATAMI, Vector2i(5, 5), false, feet), "a mat lies under his feet")
    assert_true(_can([], TATAMI, Vector2i(4, 4), false, feet))
    # Feet straddling four cells block all four.
    var corner := HouseContract.standing_cells(Vector2(5.0, 5.0))
    assert_eq(corner.size(), 4)
    for cell in [Vector2i(4, 4), Vector2i(5, 4), Vector2i(4, 5), Vector2i(5, 5)]:
        assert_true(corner.has(cell))
        assert_false(_can([], CUSHION, cell, false, corner), "cushion under his feet at %s" % cell)
    assert_eq(HouseContract.standing_cells(Vector2(5.5, 5.5)), [Vector2i(5, 5)] as Array[Vector2i])
    assert_eq(HouseContract.standing_cells(Vector2(5.5, 5.0)).size(), 2)

func test_a_saved_layout_follows_the_same_rule() -> void:
    assert_true(HouseContract.layout_is_valid([]))
    assert_true(HouseContract.layout_is_valid([
        _piece(TATAMI, Vector2i(2, 2)), _piece(TABLE, Vector2i(2, 2)), _piece(CUSHION, Vector2i(5, 5)),
    ]))
    assert_false(HouseContract.layout_is_valid([
        _piece(CUSHION, Vector2i(2, 2)), _piece(CUSHION, Vector2i(2, 2)),
    ]), "two standing pieces on one cell")
    assert_false(HouseContract.layout_is_valid([_piece(CUSHION, Vector2i(3, 0))]), "a piece on the futon")
    assert_false(HouseContract.layout_is_valid([_piece(TABLE, Vector2i(9, 7))]), "a piece off the floor")
    assert_false(HouseContract.layout_is_valid([
        _piece(TATAMI, Vector2i(2, 2)), _piece(TATAMI, Vector2i(3, 2)),
    ]), "two mats overlapping")

func test_a_pick_up_takes_the_standing_piece_before_the_mat_under_it() -> void:
    var layout := [
        _piece(TATAMI, Vector2i(2, 2)),
        _piece(TABLE, Vector2i(2, 2)),
        _piece(CUSHION, Vector2i(3, 3)),
    ]
    assert_eq(HouseContract.piece_at(layout, Vector2i(2, 2)), 1, "the table covers the mat")
    assert_eq(HouseContract.piece_at(layout, Vector2i(3, 2)), 1, "its second cell too")
    assert_eq(HouseContract.piece_at(layout, Vector2i(3, 3)), 2, "the cushion on the mat's corner")
    assert_eq(HouseContract.piece_at(layout, Vector2i(2, 3)), 0, "bare mat")
    assert_eq(HouseContract.piece_at(layout, Vector2i(6, 6)), -1, "bare floor")
    var flipped := [_piece(TABLE, Vector2i(2, 2), true)]
    assert_eq(HouseContract.piece_at(flipped, Vector2i(2, 3)), 0)
    assert_eq(HouseContract.piece_at(flipped, Vector2i(3, 2)), -1)

func test_decorate_mode_frames_the_room_above_a_covered_strip_at_a_whole_zoom() -> void:
    var covered := 206.0
    var view := HouseContract.decorate_view(covered)
    var zoom := HouseContract.DECORATE_ZOOM
    assert_eq(zoom, roundf(zoom), "a whole zoom keeps the floor's pixels square")
    assert_eq(view.size, WorldContract.VIEW_SIZE * WorldContract.CAMERA_ZOOM / zoom, "one screen across")
    var clear := Rect2(view.position, view.size - Vector2(0.0, covered / zoom))
    var room := HouseContract.room_bounds()
    assert_true(clear.encloses(room), "the room fits above the strip")
    assert_true(clear.get_center().is_equal_approx(room.get_center()), "centred there")
