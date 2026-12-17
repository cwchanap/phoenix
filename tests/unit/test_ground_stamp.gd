extends GutTest
## HPA-992: the ground stamper draws the farmable field whole. Only the inner
## 4x3 of the 6x5 field used to read as soil, because a two-two vertex tie on
## every edge went to "grass" alphabetically. Every farmable cell is now a whole
## soil tile and the grass begins just outside, nothing else moves, and the
## committed Ground/Backdrop layers of all three maps are what the stamper
## derives, with no cell left without a tile.

const Stamper := preload("res://tools/stamp_farm_ground.gd")

func _soil() -> int:
    return Stamper.FARM_MATERIALS.find("soil")

func _grass() -> int:
    return Stamper.FARM_MATERIALS.find("grass")

func _blends_soil(cell: Vector2i) -> bool:
    var source := Stamper.tile_for(cell).x
    var grass_to_soil := Stamper.FARM_MATERIALS.size() + Stamper.FARM_TRANSITIONS.find("grass-to-soil")
    return source == _soil() or source == grass_to_soil

func test_all_thirty_farmable_cells_are_whole_soil_tiles() -> void:
    var cells := WorldContract.farm_cells()
    assert_eq(cells.size(), 30)
    for cell in cells:
        var phase := posmod(cell.x, 2) + 2 * posmod(cell.y, 2)
        assert_eq(Stamper.tile_for(cell), Vector3i(_soil(), phase, 0), "farmable cell %s" % cell)

func test_the_ring_outside_the_field_carries_no_soil_and_its_open_side_is_grass() -> void:
    var field := WorldContract.FARM_PATCH
    var ring := 0
    for y in range(field.position.y - 1, field.end.y + 1):
        for x in range(field.position.x - 1, field.end.x + 1):
            var cell := Vector2i(x, y)
            if field.has_point(cell):
                continue
            ring += 1
            assert_false(_blends_soil(cell), "ring cell %s stays grass-side" % cell)
    assert_eq(ring, 26, "the one-cell ring of a 6x5 field")
    # The north side has nothing but grass beside it.
    for x in range(field.position.x, field.end.x):
        assert_eq(Stamper.tile_for(Vector2i(x, field.position.y - 1)).x, _grass(), "north ring cell %d" % x)

func test_only_the_farmable_cells_changed_hands_so_the_other_edges_blend_as_before() -> void:
    # A pure soil cell is the one exception to the vertex majority; a cell that
    # is not soil still blends from its corners, as at the shore, the road
    # and the fallow plots beside the field.
    assert_eq(Stamper.WHOLE_MATERIALS, ["soil"] as Array[String])
    var fallow_gap := Vector2i(14, 20)
    assert_eq(
        Stamper.tile_for(fallow_gap).x,
        Stamper.FARM_MATERIALS.size() + Stamper.FARM_TRANSITIONS.find("grass-to-fallow"),
        "the gap beside a fallow plot still blends grass and fallow",
    )
    assert_eq(Stamper.tile_for(Vector2i(23, 35)), Vector3i(30, 11, 3), "the pier's water edge is untouched")
    assert_eq(Stamper.tile_for(Vector2i(1, 0)), Vector3i(31, 5, 1), "and so is the north river")

func test_every_cell_of_every_map_still_resolves_a_tile() -> void:
    for map in Stamper.stamped_maps():
        var size: Vector2i = map["size"]
        var cells := Stamper.map_cells(size)
        cells.append_array(WorldMath.backdrop_cells(map["camera_bounds"], size))
        var holes := 0
        for cell in cells:
            if Stamper.tile_for(cell, map["material_at"]).x < 0:
                holes += 1
        assert_eq(holes, 0, "%s has no ground holes" % map["path"])

## The committed scenes carry what the stamper derives today, for all three
## maps (a selector change without a re-stamp would fail here).
func test_the_committed_ground_and_backdrop_of_all_three_maps_match_the_stamper() -> void:
    for map in Stamper.stamped_maps():
        var scene := load(map["path"]) as PackedScene
        var root := scene.instantiate()
        var size: Vector2i = map["size"]
        var layers := {
            "Ground": Stamper.map_cells(size),
            "Backdrop": WorldMath.backdrop_cells(map["camera_bounds"], size),
        }
        for layer_name in layers:
            var layer := root.get_node(layer_name) as TileMapLayer
            var mismatches := 0
            for cell in layers[layer_name]:
                var expected: Vector3i = Stamper.tile_for(cell, map["material_at"])
                if (
                    layer.get_cell_source_id(cell) != expected.x
                    or layer.get_cell_atlas_coords(cell) != Vector2i(expected.y, expected.z)
                ):
                    mismatches += 1
            assert_eq(mismatches, 0, "%s %s matches tile_for" % [map["path"], layer_name])
        root.free()

func test_the_committed_farm_field_is_drawn_whole() -> void:
    var farm := (load(Stamper.FARM_MAP_PATH) as PackedScene).instantiate()
    var ground := farm.get_node("Ground") as TileMapLayer
    for cell in WorldContract.farm_cells():
        assert_eq(ground.get_cell_source_id(cell), _soil(), "committed Ground at %s is soil" % cell)
        assert_eq(
            ground.get_cell_atlas_coords(cell),
            Vector2i(posmod(cell.x, 2) + 2 * posmod(cell.y, 2), 0),
            "a whole soil phase at %s" % cell,
        )
    farm.free()
