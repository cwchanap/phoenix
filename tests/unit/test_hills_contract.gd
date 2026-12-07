extends GutTest
## HPA-1273: the hills layout (draft 1) is one table in HillsContract, and the
## authored HillsMap builds every spot, prop and collision from it.

const HILLS_MAP_SCENE := preload("res://scenes/world/hills_map.tscn")

func _blocked_cells() -> Dictionary:
    var blocked := {}
    for y in HillsContract.MAP_SIZE.y:
        for x in HillsContract.MAP_SIZE.x:
            var cell := Vector2i(x, y)
            if (
                HillsContract.blocks_movement(cell)
                or HillsContract.CLIFF_FOOTPRINT.has_point(Vector2(cell) + Vector2(0.5, 0.5))
            ):
                blocked[cell] = true
    for cell in HillsContract.spot_cells():
        blocked[cell] = true
    for entry in HillsContract.blocking_props():
        var footprint: Rect2 = entry["footprint"]
        for y in range(int(footprint.position.y), int(footprint.end.y)):
            for x in range(int(footprint.position.x), int(footprint.end.x)):
                blocked[Vector2i(x, y)] = true
    return blocked

func _reachable_from_arrival(blocked: Dictionary) -> Dictionary:
    var reached := {HillsContract.TRUCK_ARRIVAL: true}
    var queue: Array[Vector2i] = [HillsContract.TRUCK_ARRIVAL]
    var bounds := Rect2i(Vector2i.ZERO, HillsContract.MAP_SIZE)
    while not queue.is_empty():
        var cell: Vector2i = queue.pop_front()
        for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
            var next: Vector2i = cell + step
            if bounds.has_point(next) and not blocked.has(next) and not reached.has(next):
                reached[next] = true
                queue.append(next)
    return reached

func test_the_map_is_34_by_28_with_its_own_camera_bounds() -> void:
    assert_eq(HillsContract.MAP_SIZE, Vector2i(34, 28))
    assert_eq(
        HillsContract.camera_bounds(), WorldMath.map_camera_bounds(HillsContract.MAP_SIZE)
    )
    assert_eq(HillsContract.interact_regions(), [
        {"cell": HillsContract.TRUCK_CELL, "footprint": HillsContract.TRUCK_FOOTPRINT},
    ])

func test_spots_are_unique_in_bounds_and_never_on_water_cliff_or_props() -> void:
    var bounds := Rect2i(Vector2i.ZERO, HillsContract.MAP_SIZE)
    var seen := {}
    var props := {}
    for entry in HillsContract.blocking_props():
        var footprint: Rect2 = entry["footprint"]
        for y in range(int(footprint.position.y), int(footprint.end.y)):
            for x in range(int(footprint.position.x), int(footprint.end.x)):
                props[Vector2i(x, y)] = entry["node"]
    for cell in HillsContract.spot_cells():
        assert_true(bounds.has_point(cell), "%s in bounds" % cell)
        assert_false(seen.has(cell), "%s used once" % cell)
        seen[cell] = true
        assert_false(HillsContract.blocks_movement(cell), "%s not on water" % cell)
        assert_false(
            HillsContract.CLIFF_FOOTPRINT.has_point(Vector2(cell) + Vector2(0.5, 0.5)),
            "%s not in the cliff" % cell,
        )
        assert_false(props.has(cell), "%s not under %s" % [cell, props.get(cell)])
        assert_eq(HillsContract.spot_at(cell), HillsContract.spot_cells().find(cell))
    assert_eq(HillsContract.spot_at(Vector2i(0, 0)), -1)
    assert_eq(HillsContract.spot_at(null), -1)
    assert_eq(HillsContract.work_regions().size(), HillsContract.spot_count())

func test_every_spot_and_the_truck_are_reachable_from_the_arrival() -> void:
    var blocked := _blocked_cells()
    assert_false(blocked.has(HillsContract.TRUCK_ARRIVAL), "the arrival is walkable")
    var reached := _reachable_from_arrival(blocked)
    var targets: Array[Vector2i] = HillsContract.spot_cells()
    targets.append(HillsContract.TRUCK_CELL)
    for cell in targets:
        var touching := false
        for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
            touching = touching or reached.has(cell + step)
        assert_true(touching, "%s has a reachable side" % cell)

func test_no_one_can_stand_behind_the_quarry_wall_west_end() -> void:
    var reached := _reachable_from_arrival(_blocked_cells())
    var west := int(HillsContract.CLIFF_FOOTPRINT.position.x) - 1
    for y in int(HillsContract.CLIFF_FOOTPRINT.end.y):
        assert_false(reached.has(Vector2i(west, y)), "(%d, %d) is closed off" % [west, y])
    assert_true(reached.has(Vector2i(west - 1, 1)), "the grass beside it stays open")

func test_the_ground_ends_in_grass_past_the_road_and_above_the_cliff() -> void:
    assert_eq(HillsContract.material_at(Vector2i(5, 26)), "road")
    assert_eq(HillsContract.material_at(Vector2i(5, 23)), "gravel")
    assert_eq(HillsContract.material_at(Vector2i(5, HillsContract.MAP_SIZE.y)), "grass")
    assert_eq(HillsContract.material_at(Vector2i(20, -3)), "grass")
    assert_eq(HillsContract.material_at(Vector2i(-4, 26)), "road", "the road runs on")
    assert_eq(HillsContract.material_at(Vector2i(26, 14)), "water")
    assert_true(HillsContract.blocks_movement(Vector2i(26, 14)))
    assert_false(HillsContract.blocks_movement(Vector2i(22, 12)), "reeds are walkable")

func test_the_map_builds_every_spot_prop_and_collision_from_the_contract() -> void:
    var map := HILLS_MAP_SCENE.instantiate() as HillsMap
    add_child_autofree(map)
    var entities := map.get_node("Entities") as Node2D
    for index in HillsContract.spot_count():
        var spot := entities.find_child(HillsContract.spot_node_name(index), true, false) as Node2D
        assert_not_null(spot, "spot %d" % index)
        assert_true(spot.is_in_group("player_occluder"))
        assert_false(map.spot_shows_used_up(index))
    for name in HillsContract.multi_cell_occluders():
        var proxy := entities.get_node_or_null("%sSortProxy" % name)
        assert_not_null(proxy, "%s sorts through a proxy" % name)
    for index in HillsContract.SCENERY.size():
        assert_not_null(
            entities.find_child(HillsContract.scenery_node_name(index), true, false),
            HillsContract.scenery_node_name(index),
        )
    assert_not_null(entities.find_child("Truck", true, false))
    assert_not_null(map.get_node("Cliff").get_node_or_null("MineMouth"))
    # The wall draws over the shell's TargetHighlight (z 10) and rain, but
    # under every actor and prop in Entities.
    assert_between(map.get_node("Cliff").z_index, 11, entities.z_index - 1)
    var body := map.get_node("StaticCollision") as StaticBody2D
    var spot_collisions := 0
    for child in body.get_children():
        if String(child.name).begins_with("SpotCollision"):
            spot_collisions += 1
    assert_eq(spot_collisions, HillsContract.spot_count())
    assert_eq(map.truck_cell(), HillsContract.TRUCK_CELL)
    assert_eq(map.spawn_position(GameMap.Arrival.TRUCK), Vector2(HillsContract.TRUCK_ARRIVAL) + Vector2(0.5, 0.5))

func test_used_up_spots_show_their_used_up_art_from_the_snapshot() -> void:
    var map := HILLS_MAP_SCENE.instantiate() as HillsMap
    add_child_autofree(map)
    var spots: Array = GameSession.new().snapshot()["spots"]
    spots[3]["hits_left"] = 0
    spots[3]["regrow_nights"] = 2
    map.refresh({"spots": spots})
    assert_true(map.spot_shows_used_up(3))
    assert_false(map.spot_shows_used_up(4))
    spots[3]["hits_left"] = 1
    spots[3]["regrow_nights"] = 0
    map.refresh({"spots": spots})
    assert_false(map.spot_shows_used_up(3))
