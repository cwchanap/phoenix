extends GutTest
## HPA-1364: the 64x52 town (layout draft 2) is the tables in TownContract.
## These pin its key cells, its props and decals, that nothing overlaps or
## blocks a door, and that every daily stop is a short walk from the truck.

const Stamper := preload("res://tools/stamp_farm_ground.gd")

## Every daily stop (shop, market, three villagers, truck) must be reachable
## from the truck within this many seconds of walking.
const MAX_STOP_SECONDS := 3.5
const STEPS: Array[Vector2i] = [
    Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1),
]
## An apron under this many cells is a noise floor: the farmer's 0.18 half
## extent covers anything smaller, so none is kept.
const APRON_MIN := 0.1
## How far a stored apron may sit from its measurement: about one texel, which
## at PROP_ART_SCALE is 0.5 world px, or 1/64 cell on each grid axis.
const APRON_TOLERANCE := 0.015

## Cell -> the id that blocks it: every cell the farmer's box cannot stand in
## beside the blocking terrain, the truck and the blocking props' collision
## rects (aprons included, so a gap an apron leaves narrower than he is closes),
## then the three villagers (one cell each). `with_aprons` false builds the same
## set from the authored art footprints alone. `stand_points` (a dictionary the
## caller owns) receives, for each walkable cell whose centre the farmer's box
## cannot occupy, the nearest point in the cell where it fits: the walking
## graph's node there, so no route is timed to an occupied point.
func _blockers(with_aprons := true, stand_points := {}) -> Dictionary:
    var rects: Array = []
    if with_aprons:
        rects = TownContract.blocking_props()
    else:
        rects.append({"node": "Truck", "footprint": TownContract.TRUCK_FOOTPRINT})
        for entry in TownContract.PROPS:
            if entry["blocks"]:
                rects.append({"node": entry["id"], "footprint": TownContract.prop_footprint(entry)})
    for y in TownContract.MAP_SIZE.y:
        for x in TownContract.MAP_SIZE.x:
            if TownContract.blocks_movement(Vector2i(x, y)):
                rects.append({"node": "terrain", "footprint": Rect2(x, y, 1, 1)})
    var half := Vector2.ONE * WorldContract.PLAYER_HALF_EXTENT
    var reaching := {}
    for entry in rects:
        var reach: Rect2 = (entry["footprint"] as Rect2).grow(half.x)
        for y in range(floori(reach.position.y), ceili(reach.end.y)):
            for x in range(floori(reach.position.x), ceili(reach.end.x)):
                var cell := Vector2i(x, y)
                if not reaching.has(cell):
                    reaching[cell] = []
                reaching[cell].append(entry)
    var blocked := {}
    for cell in reaching:
        var point: Variant = _standing_point(cell, reaching[cell])
        if point == null:
            blocked[cell] = reaching[cell][0]["node"]
        elif point != _cell_centre(cell):
            stand_points[cell] = point
    for index in TownContract.VILLAGER_CELLS.size():
        blocked[TownContract.VILLAGER_CELLS[index]] = TownContract.VILLAGER_NODE_NAMES[index]
    return blocked

## The point nearest the cell centre (a five by five sample, the centre being
## one of them) where the farmer's box is clear of the rects, or null when it
## fits nowhere in the cell.
func _standing_point(cell: Vector2i, entries: Array) -> Variant:
    var half := Vector2.ONE * WorldContract.PLAYER_HALF_EXTENT
    var best: Variant = null
    var best_distance := INF
    for i in 5:
        for j in 5:
            var point := Vector2(cell) + Vector2(0.1 + 0.2 * i, 0.1 + 0.2 * j)
            var distance := point.distance_to(_cell_centre(cell))
            if distance >= best_distance:
                continue
            var box := Rect2(point - half, half * 2.0)
            var clear := true
            for entry in entries:
                if box.intersects(entry["footprint"]):
                    clear = false
                    break
            if clear:
                best = point
                best_distance = distance
    return best

func _cell_centre(cell: Vector2i) -> Vector2:
    return Vector2(cell) + Vector2(0.5, 0.5)

func _walkable(blocked: Dictionary, cell: Vector2i) -> bool:
    return (
        Rect2i(Vector2i.ZERO, TownContract.MAP_SIZE).has_point(cell)
        and not blocked.has(cell)
    )

## Eight-way walking graph over the walkable cells, edge cost the screen
## distance between their nodes: the cell centre, or its `stand_points` entry
## where the centre is occupied. A diagonal step never cuts a blocked corner.
func _walking_graph(blocked: Dictionary, stand_points: Dictionary) -> AStar2D:
    var graph := AStar2D.new()
    var size := TownContract.MAP_SIZE
    for y in size.y:
        for x in size.x:
            var cell := Vector2i(x, y)
            if _walkable(blocked, cell):
                graph.add_point(
                    y * size.x + x, WorldMath.grid_to_world(stand_points.get(cell, _cell_centre(cell)))
                )
    for y in size.y:
        for x in size.x:
            var cell := Vector2i(x, y)
            if not _walkable(blocked, cell):
                continue
            for step in STEPS:
                var next := cell + step
                if not _walkable(blocked, next):
                    continue
                if step.x != 0 and step.y != 0:
                    if not _walkable(blocked, cell + Vector2i(step.x, 0)):
                        continue
                    if not _walkable(blocked, cell + Vector2i(0, step.y)):
                        continue
                graph.connect_points(y * size.x + x, next.y * size.x + next.x)
    return graph

## Seconds to walk the path between two graph points at the farmer's speed.
func _walk_seconds(graph: AStar2D, from_cell: Vector2i, to_cell: Vector2i) -> float:
    var size := TownContract.MAP_SIZE
    var path := graph.get_point_path(
        from_cell.y * size.x + from_cell.x, to_cell.y * size.x + to_cell.x
    )
    if path.is_empty():
        return INF
    var pixels := 0.0
    for index in range(1, path.size()):
        pixels += path[index - 1].distance_to(path[index])
    return pixels / WorldContract.MOVE_SPEED

## Where a region is used from: a walkable region cell (a door) is stood on,
## a blocked one (the truck, a person) is stood beside, on any of its eight
## neighbours.
func _stand_cells(blocked: Dictionary, region_cell: Vector2i) -> Array[Vector2i]:
    if _walkable(blocked, region_cell):
        return [region_cell]
    var cells: Array[Vector2i] = []
    for y in range(region_cell.y - 1, region_cell.y + 2):
        for x in range(region_cell.x - 1, region_cell.x + 2):
            if _walkable(blocked, Vector2i(x, y)):
                cells.append(Vector2i(x, y))
    return cells

func _best_stop_seconds(blocked: Dictionary, graph: AStar2D, region_cell: Vector2i) -> float:
    var best := INF
    for cell in _stand_cells(blocked, region_cell):
        best = minf(best, _walk_seconds(graph, TownContract.TRUCK_ARRIVAL, cell))
    return best

func test_the_map_is_64_by_52_with_derived_camera_bounds() -> void:
    assert_eq(TownContract.MAP_SIZE, Vector2i(64, 52))
    assert_eq(TownContract.camera_bounds(), WorldMath.map_camera_bounds(TownContract.MAP_SIZE))
    assert_eq(TownContract.camera_bounds(), Rect2(-896.0, -96.0, 3712.0, 1952.0))

func test_key_cells_slices_and_villagers_are_pinned() -> void:
    assert_eq(TownContract.TRUCK_CELL, Vector2i(23, 12))
    assert_eq(TownContract.TRUCK_ARRIVAL, Vector2i(23, 11))
    assert_eq(TownContract.TRUCK_FOOTPRINT, Rect2(23, 12, 1, 1))
    assert_eq(TownContract.SHOP_CELL, Vector2i(22, 9))
    assert_eq(TownContract.MARKET_CELL, Vector2i(25, 18))
    # The slices sit on the buildings' collision faces, grown past the art
    # footprints (shop 3.65x3.4, hall 3.35x4.14) by the art aprons.
    assert_true(TownContract.shop_contact_footprint().is_equal_approx(Rect2(22, 9.15, 1, 0.25)))
    # HPA-992: the hall answers E along its whole produce front, not one cell.
    assert_true(TownContract.market_contact_footprint().is_equal_approx(Rect2(25.1, 16, 0.25, 4.14)))
    assert_eq(
        TownContract.VILLAGER_CELLS,
        [Vector2i(25, 10), Vector2i(28, 19), Vector2i(28, 9)] as Array[Vector2i],
    )
    for index in 3:
        var cell := TownContract.VILLAGER_CELLS[index]
        assert_eq(TownContract.villager_footprint(index), Rect2(cell.x + 0.2, cell.y + 0.2, 0.6, 0.6))
        assert_eq(TownContract.villager_at(cell), index)
    assert_eq(TownContract.villager_cell(VillagerRules.VillagerId.SHOPKEEPER), Vector2i(25, 10))
    assert_eq(TownContract.villager_cell(VillagerRules.VillagerId.FARMER), Vector2i(28, 19))
    assert_eq(TownContract.villager_cell(VillagerRules.VillagerId.RESIDENT), Vector2i(28, 9))
    assert_eq(TownContract.villager_at(Vector2i(0, 0)), -1)
    assert_eq(TownContract.villager_at(null), -1)
    var regions := TownContract.interact_regions()
    var cells: Array[Vector2i] = []
    for region in regions:
        cells.append(region["cell"])
    assert_eq(cells, [
        TownContract.TRUCK_CELL, TownContract.SHOP_CELL, TownContract.MARKET_CELL,
        Vector2i(25, 10), Vector2i(28, 19), Vector2i(28, 9),
    ] as Array[Vector2i])

func test_the_two_doors_are_walkable_slices_of_their_buildings() -> void:
    var shop := TownContract.prop_collision(_prop("SeedShop"))
    var market := TownContract.prop_collision(_prop("MarketHall"))
    assert_true(shop.encloses(TownContract.shop_contact_footprint()), "the shop slice is part of the shop")
    assert_true(market.encloses(TownContract.market_contact_footprint()), "the market slice is part of the hall")
    assert_almost_eq(TownContract.shop_contact_footprint().end.y, shop.end.y, 0.0001, "the shop slice is on its +y face")
    assert_almost_eq(TownContract.market_contact_footprint().end.x, market.end.x, 0.0001, "the market slice is on its +x face")
    var blocked := _blockers()
    assert_false(blocked.has(TownContract.SHOP_CELL), "the shop door cell is walkable")
    assert_false(blocked.has(TownContract.MARKET_CELL), "the market door cell is walkable")
    assert_false(blocked.has(TownContract.TRUCK_ARRIVAL), "the truck arrival is walkable")
    assert_true(
        TownContract.shop_contact_footprint().intersects(Rect2(TownContract.SHOP_CELL, Vector2.ONE), true),
        "the shop slice touches its door cell",
    )
    assert_true(
        TownContract.market_contact_footprint().intersects(Rect2(TownContract.MARKET_CELL, Vector2.ONE), true),
        "the market slice touches its door cell",
    )

func test_the_market_region_covers_the_halls_whole_front_and_the_door_cell() -> void:
    var hall := TownContract.prop_collision(_prop("MarketHall"))
    var front := TownContract.market_contact_footprint()
    assert_almost_eq(front.position.y, hall.position.y, 0.0001, "the front starts at the hall's north corner")
    assert_almost_eq(front.end.y, hall.end.y, 0.0001, "and runs to its south corner")
    assert_true(
        front.intersects(Rect2(TownContract.MARKET_CELL, Vector2.ONE), true),
        "the canonical door cell stays on the front",
    )
    # Only the market widened: the shop keeps its one-cell door slice.
    assert_eq(TownContract.shop_contact_footprint().size, Vector2(1, 0.25))

func test_terrain_blocks_only_paddy_rail_and_water() -> void:
    assert_eq(TownContract.TERRAIN_BLOCKING_MATERIALS, ["paddy", "rail", "water"] as Array[String])
    for pair in [
        [Vector2i(50, 18), "paddy"], [Vector2i(10, 2), "rail"], [Vector2i(10, 47), "water"],
        [Vector2i(10, 13), "road"], [Vector2i(30, 8), "paving"], [Vector2i(10, 30), "grass"],
        [Vector2i(38, 33), "dirt"],
    ]:
        assert_eq(TownContract.material_at(pair[0]), pair[1], "material at %s" % pair[0])
    # The county road, the railway and the river run on past the map edge.
    assert_eq(TownContract.material_at(Vector2i(-4, 13)), "road")
    assert_eq(TownContract.material_at(Vector2i(70, 13)), "road")
    assert_eq(TownContract.material_at(Vector2i(70, 2)), "rail")
    assert_eq(TownContract.material_at(Vector2i(-4, 47)), "water")
    for material in ["paddy", "rail", "water"]:
        assert_true(TownContract.blocks_movement(_first_cell_of(material)), "%s blocks" % material)
    for material in ["road", "paving", "grass", "dirt"]:
        assert_false(TownContract.blocks_movement(_first_cell_of(material)), "%s is walkable" % material)

func _first_cell_of(material: String) -> Vector2i:
    for y in TownContract.MAP_SIZE.y:
        for x in TownContract.MAP_SIZE.x:
            if TownContract.material_at(Vector2i(x, y)) == material:
                return Vector2i(x, y)
    return Vector2i(-1, -1)

func test_ground_has_no_holes_under_the_map_or_its_camera_overdraw() -> void:
    var material_at := Callable(TownContract, "material_at")
    var holes := 0
    var cells := Stamper.map_cells(TownContract.MAP_SIZE)
    cells.append_array(WorldMath.backdrop_cells(TownContract.camera_bounds(), TownContract.MAP_SIZE))
    for cell in cells:
        if Stamper.tile_for(cell, material_at).x < 0:
            holes += 1
    assert_eq(holes, 0, "every ground cell resolves to a tile")

func test_prop_table_has_unique_ids_and_existing_art() -> void:
    assert_eq(TownContract.PROPS.size(), 270)
    var ids := {"Truck": true}
    for name in TownContract.VILLAGER_NODE_NAMES:
        ids[name] = true
    for entry in TownContract.PROPS:
        assert_false(ids.has(entry["id"]), "%s is a unique node name" % entry["id"])
        ids[entry["id"]] = true
        assert_true(
            ResourceLoader.exists(TownContract.art_path(entry["art"])),
            "%s art %s exists" % [entry["id"], entry["art"]],
        )
        assert_true(entry["blocks"] is bool and entry["flip"] is bool, "%s flags" % entry["id"])
        var footprint := TownContract.prop_footprint(entry)
        assert_true(footprint.has_area(), "%s has a footprint" % entry["id"])
    for art in TownContract.LOW_ART:
        assert_true(ResourceLoader.exists(TownContract.art_path(art)), "low art %s exists" % art)

func _prop(id: String) -> Dictionary:
    for entry in TownContract.PROPS:
        if entry["id"] == id:
            return entry
    return {}

func test_no_blocking_footprints_overlap_or_cover_a_door_stop_or_person() -> void:
    # The authored art footprints (the aprons only grow collision, below).
    var authored: Array = [{"node": "Truck", "footprint": TownContract.TRUCK_FOOTPRINT}]
    for entry in TownContract.PROPS:
        if entry["blocks"]:
            authored.append({"node": entry["id"], "footprint": TownContract.prop_footprint(entry)})
    var claimed := {}
    for entry in authored:
        var footprint: Rect2 = entry["footprint"]
        for y in range(int(footprint.position.y), int(footprint.end.y)):
            for x in range(int(footprint.position.x), int(footprint.end.x)):
                var cell := Vector2i(x, y)
                assert_false(
                    claimed.has(cell),
                    "%s overlaps %s at %s" % [entry["node"], claimed.get(cell, ""), cell],
                )
                claimed[cell] = entry["node"]
                assert_false(
                    TownContract.blocks_movement(cell),
                    "%s stands on blocking terrain at %s" % [entry["node"], cell],
                )
    for cell in [TownContract.SHOP_CELL, TownContract.MARKET_CELL, TownContract.TRUCK_ARRIVAL]:
        assert_false(claimed.has(cell), "%s stays clear" % cell)
    for index in TownContract.VILLAGER_CELLS.size():
        var cell := TownContract.VILLAGER_CELLS[index]
        assert_false(claimed.has(cell), "%s stands clear of every prop" % TownContract.VILLAGER_NODE_NAMES[index])
        assert_false(TownContract.blocks_movement(cell), "%s stands on open ground" % TownContract.VILLAGER_NODE_NAMES[index])
    var truck: Dictionary = TownContract.blocking_props()[0]
    assert_eq(truck["node"], "Truck")
    assert_eq(truck["footprint"], TownContract.TRUCK_FOOTPRINT)

func test_collision_is_the_footprint_grown_by_the_art_apron_and_flipped_art_swaps_it() -> void:
    var shop := TownContract.prop_collision(_prop("SeedShop"))
    assert_true(shop.is_equal_approx(Rect2(21, 6, 3.65, 3.4)), "unflipped: +x 0.65, +y 0.40")
    var unflipped := _prop("HouseA3")
    var flipped := _prop("HouseA2")
    assert_eq(unflipped["art"], "town/house-b")
    assert_eq(flipped["art"], "town/house-b")
    assert_false(unflipped["flip"])
    assert_true(flipped["flip"])
    assert_true(TownContract.prop_collision(unflipped).is_equal_approx(Rect2(9, 20, 3, 3.46)), "unflipped house-b overhangs +y")
    assert_true(TownContract.prop_collision(flipped).is_equal_approx(Rect2(14, 16, 3.46, 3)), "mirrored house-b overhangs +x")
    var map_rect := Rect2(Vector2.ZERO, Vector2(TownContract.MAP_SIZE))
    var villagers := TownContract.villager_footprints()
    for entry in TownContract.PROPS:
        var footprint := TownContract.prop_footprint(entry)
        var collision := TownContract.prop_collision(entry)
        assert_eq(collision.position, footprint.position, "%s only grows on +x/+y" % entry["id"])
        assert_true(collision.encloses(footprint), "%s collision holds its footprint" % entry["id"])
        assert_true(map_rect.encloses(collision), "%s apron stays on the map" % entry["id"])
        if not TownContract.ART_APRONS.has(entry["art"]):
            assert_eq(collision, footprint, "%s has no apron" % entry["id"])
        if entry["blocks"]:
            for villager in villagers:
                assert_false(collision.intersects(villager), "%s apron clear of the villagers" % entry["id"])

## The seed shop's 0.65 +x apron leaves 0.35 of the column x=24 beside the cafe,
## narrower than the farmer: only that one-cell dead end (its south end is the
## shop's crates) closes.
func test_the_seed_shop_apron_closes_only_the_dead_end_beside_the_cafe() -> void:
    var with_aprons := _blockers()
    var without_aprons := _blockers(false)
    var closed: Array[Vector2i] = []
    for cell in with_aprons:
        if not without_aprons.has(cell):
            closed.append(cell)
    assert_eq(closed, [Vector2i(24, 7)] as Array[Vector2i], "the aprons close only the gap between the shop and the cafe")

func test_every_apron_is_measured_from_its_art() -> void:
    var seen := {}
    var measured_art := {}
    for entry in TownContract.PROPS:
        var footprint := TownContract.prop_footprint(entry)
        var key := "%s %s %s" % [entry["art"], entry["flip"], footprint.size]
        if not String(entry["art"]).begins_with("town/") or seen.has(key):
            continue
        if footprint.size.x <= 1.0 and footprint.size.y <= 1.0:
            continue
        seen[key] = true
        measured_art[entry["art"]] = true
        var measured := _measured_apron(entry)
        var apron := TownContract.prop_collision(entry).end - footprint.end
        for axis in 2:
            if apron[axis] > 0.0:
                assert_almost_eq(apron[axis], measured[axis], APRON_TOLERANCE, "%s axis %d" % [key, axis])
            else:
                assert_lte(measured[axis], APRON_MIN + APRON_TOLERANCE, "%s axis %d needs no apron" % [key, axis])
    for art in TownContract.ART_APRONS:
        var apron: Vector2 = TownContract.ART_APRONS[art]
        assert_true(ResourceLoader.exists(TownContract.art_path(art)), "apron art %s exists" % art)
        assert_true(measured_art.has(art), "%s is measured: a prop of that art is multi-cell" % art)
        for value in [apron.x, apron.y]:
            assert_true(value == 0.0 or value > APRON_MIN, "%s keeps only meaningful aprons" % art)

## How far the lowest opaque pixel of each art column reaches past the
## footprint's +x and +y faces, with the sprite placed as `TownMap` places it
## (root on the footprint's ground anchor, the 2x texture's bottom on the root,
## drawn at PROP_ART_SCALE, mirrored when flipped).
func _measured_apron(entry: Dictionary) -> Vector2:
    var image := (load(TownContract.art_path(entry["art"])) as Texture2D).get_image()
    var width := image.get_width()
    var height := image.get_height()
    var footprint := TownContract.prop_footprint(entry)
    var root := WorldMath.footprint_ground_anchor(footprint)
    var apron := Vector2.ZERO
    for column in width:
        var row := height - 1
        while row >= 0 and image.get_pixel(column, row).a < 0.5:
            row -= 1
        if row < 0:
            continue
        var u := (width - 1 - column) if entry["flip"] else column
        var offset := Vector2(u + 0.5 - width * 0.5, row + 0.5 - height)
        var over := WorldMath.world_to_grid(root + offset * WorldContract.PROP_ART_SCALE) - footprint.end
        apron = Vector2(maxf(apron.x, over.x), maxf(apron.y, over.y))
    return apron

func test_shadows_follow_the_art_not_whether_the_prop_blocks() -> void:
    for art in TownContract.NO_SHADOW_ART:
        assert_true(ResourceLoader.exists(TownContract.art_path(art)), "no-shadow art %s exists" % art)
    var walk_through_trees := 0
    for entry in TownContract.PROPS:
        var art: String = entry["art"]
        if art == "town/nobori" or art == "cutouts/reeds":
            assert_false(TownContract.prop_casts_shadow(entry), "%s casts no shadow" % entry["id"])
        else:
            assert_true(TownContract.prop_casts_shadow(entry), "%s casts a shadow" % entry["id"])
        if art.ends_with("-tree") and not entry["blocks"]:
            walk_through_trees += 1
    assert_gt(walk_through_trees, 0, "the far bank and the north tree line keep their shadows")

func test_every_prop_stands_on_the_map() -> void:
    var map_rect := Rect2i(Vector2i.ZERO, TownContract.MAP_SIZE)
    for entry in TownContract.PROPS:
        assert_true(
            map_rect.encloses(entry["rect"]),
            "%s lies inside the %s map" % [entry["id"], TownContract.MAP_SIZE],
        )

func test_multi_cell_props_get_front_sort_proxies_and_always_fade() -> void:
    var occluders := TownContract.multi_cell_occluders()
    var expected := {}
    for entry in TownContract.PROPS:
        var footprint := TownContract.prop_footprint(entry)
        if footprint.size.x > 1.0 or footprint.size.y > 1.0:
            expected[entry["id"]] = footprint
            # Only a fading prop's sort proxy follows the player, so a
            # multi-cell prop is never low.
            assert_true(TownContract.prop_fades(entry), "%s fades so its proxy follows the farmer" % entry["id"])
    assert_eq(occluders.keys().size(), expected.size())
    for id in expected:
        assert_true(occluders.has(id), "%s has a sort proxy" % id)
        assert_eq(
            occluders.get(id, {}).get("footprint"),
            expected[id],
            "%s sorts on its art footprint, never its collision apron" % id,
        )
    for id in ["Station", "SeedShop", "Cafe", "MarketHall", "School"]:
        assert_true(occluders.has(id), "%s is a multi-cell building" % id)
        var footprint: Rect2 = occluders[id]["footprint"]
        assert_eq(occluders[id]["anchor"], WorldMath.footprint_ground_anchor(footprint))
    assert_false(occluders.has("Truck"), "the truck is a single cell")
    for entry in TownContract.PROPS:
        if entry["id"] == "Station":
            assert_true(TownContract.prop_fades(entry), "the station fades")
        if entry["art"] == "cutouts/bench":
            assert_false(TownContract.prop_fades(entry), "a bench never fades")

func test_decals_cover_the_rail_bed_and_the_crosswalks_lie_on_road() -> void:
    var decals := TownContract.decals()
    var track_xs := {}
    var crosswalks := 0
    for decal in decals:
        assert_true(
            ResourceLoader.exists(TownContract.art_path(decal["art"])), "%s exists" % decal["art"]
        )
        var rect: Rect2i = decal["rect"]
        if decal["art"] == TownContract.RAIL_TRACK_ART:
            assert_eq(rect.position.y, TownContract.RAIL_BED.position.y)
            assert_eq(rect.size, Vector2i(1, TownContract.RAIL_BED.size.y))
            track_xs[rect.position.x] = true
        else:
            crosswalks += 1
            for y in range(rect.position.y, rect.end.y):
                for x in range(rect.position.x, rect.end.x):
                    assert_eq(TownContract.material_at(Vector2i(x, y)), "road", "crosswalk cell %s,%s" % [x, y])
    assert_eq(crosswalks, TownContract.CROSSWALKS.size())
    assert_eq(crosswalks, 2)
    for x in TownContract.MAP_SIZE.x:
        assert_true(track_xs.has(x), "track under column %d" % x)
    for cell in WorldMath.backdrop_cells(TownContract.camera_bounds(), TownContract.MAP_SIZE):
        if cell.y >= TownContract.RAIL_BED.position.y and cell.y < TownContract.RAIL_BED.end.y:
            assert_true(
                track_xs.has(cell.x), "track under the overdraw cell %d,%d" % [cell.x, cell.y]
            )

## The walk-time budget is measured over this graph, so each node must be a
## point the farmer can occupy: every walkable cell whose centre a collision
## (mostly an apron) covers, the two door cells among them, gets a clear point
## instead.
func test_every_walking_graph_node_is_a_point_the_farmer_fits() -> void:
    var stand_points := {}
    var blocked := _blockers(true, stand_points)
    var graph := _walking_graph(blocked, stand_points)
    for door in [TownContract.SHOP_CELL, TownContract.MARKET_CELL]:
        assert_true(stand_points.has(door), "the door cell %s is walkable only off its centre" % door)
        assert_true(
            Rect2(door, Vector2.ONE).has_point(stand_points.get(door, Vector2(-1, -1))),
            "the door cell %s node stays in its cell" % door,
        )
    var rects: Array[Rect2] = []
    for entry in TownContract.blocking_props():
        rects.append(entry["footprint"])
    rects.append_array(
        TerrainTable.collision_rects(TownContract.MAP_SIZE, Callable(TownContract, "blocks_movement"))
    )
    var half := Vector2.ONE * WorldContract.PLAYER_HALF_EXTENT
    for rect in rects:
        var reach := rect.grow(half.x)
        for y in range(floori(reach.position.y), ceili(reach.end.y)):
            for x in range(floori(reach.position.x), ceili(reach.end.x)):
                var cell := Vector2i(x, y)
                if not _walkable(blocked, cell):
                    continue
                var node := WorldMath.world_to_grid(
                    graph.get_point_position(cell.y * TownContract.MAP_SIZE.x + cell.x)
                )
                assert_false(
                    Rect2(node - half, half * 2.0).intersects(rect),
                    "the node of %s overlaps collision %s" % [cell, rect],
                )

func test_every_interact_region_is_reachable_from_the_truck_arrival() -> void:
    var stand_points := {}
    var blocked := _blockers(true, stand_points)
    var graph := _walking_graph(blocked, stand_points)
    for region in TownContract.interact_regions():
        var seconds := _best_stop_seconds(blocked, graph, region["cell"])
        assert_lt(seconds, INF, "region %s is reachable from the arrival" % region["cell"])

## A flood fill from the truck arrival over the walking graph: only the tree
## line north of the rail bed and the far bank south of the river may be
## walkable but out of reach, so no pocket of the town is walled off.
func test_every_walkable_cell_between_the_rail_and_the_river_is_reachable_from_the_arrival() -> void:
    var stand_points := {}
    var blocked := _blockers(true, stand_points)
    var graph := _walking_graph(blocked, stand_points)
    var width := TownContract.MAP_SIZE.x
    var start := TownContract.TRUCK_ARRIVAL.y * width + TownContract.TRUCK_ARRIVAL.x
    var reached := {start: true}
    var queue: Array[int] = [start]
    while not queue.is_empty():
        for next in graph.get_point_connections(queue.pop_back()):
            if not reached.has(next):
                reached[next] = true
                queue.append(next)
    var cut_off: Array[Vector2i] = []
    for y in range(TownContract.RAIL_BED.end.y, TownContract.RIVER.position.y):
        for x in width:
            var cell := Vector2i(x, y)
            if _walkable(blocked, cell) and not reached.has(y * width + x):
                cut_off.append(cell)
    assert_eq(cut_off, [] as Array[Vector2i], "walkable cells the arrival cannot reach")

func test_every_daily_stop_is_a_short_walk_from_the_truck() -> void:
    var stand_points := {}
    var blocked := _blockers(true, stand_points)
    var graph := _walking_graph(blocked, stand_points)
    var seconds := {}
    for region in TownContract.interact_regions():
        var cell: Vector2i = region["cell"]
        seconds[cell] = _best_stop_seconds(blocked, graph, cell)
        assert_lte(
            seconds[cell], MAX_STOP_SECONDS,
            "%s is %.2f s from the arrival, over the %.1f s budget" % [cell, seconds[cell], MAX_STOP_SECONDS],
        )
    # The layout's measured walks (the door cell for the two buildings, the
    # nearest neighbour for a person).
    assert_almost_eq(seconds[TownContract.SHOP_CELL], 0.7, 0.1, "Seed Shop")
    assert_almost_eq(seconds[TownContract.MARKET_CELL], 2.9, 0.1, "Harvest Market")
    assert_almost_eq(seconds[TownContract.VILLAGER_CELLS[0]], 0.4, 0.1, "Sato-san")
    assert_almost_eq(seconds[TownContract.VILLAGER_CELLS[2]], 2.2, 0.1, "Hana")
    assert_almost_eq(seconds[TownContract.VILLAGER_CELLS[1]], 2.8, 0.1, "Gen-san")
