class_name HillsContract
extends RefCounted
## The hills map (HPA-1273, layout draft 1): the single source for its size,
## ordered terrain, quarry cliff, truck, gathering spots and scenery. The
## authored HillsMap derives its collisions and props from here at _ready(),
## and the ground stamper reads `material_at()`, so moving a rectangle or a
## spot is a one-line change. Parallel constants elsewhere are banned.

const MAP_SIZE := Vector2i(34, 28)

## Ordered, last-writer-wins: grass base, the gravel shoulder and county road
## along the bottom, the truck lot, the trail north with two short branches,
## the quarry terrace under the cliff, and the reed pond with its water.
const TERRAIN_RECTS := [
    {"material": "grass", "rect": Rect2i(0, 0, MAP_SIZE.x, MAP_SIZE.y)},
    {"material": "gravel", "rect": Rect2i(0, 23, 34, 2)},
    {"material": "road", "rect": Rect2i(0, 25, 34, 3)},
    {"material": "gravel", "rect": Rect2i(14, 20, 7, 3)},
    {"material": "gravel", "rect": Rect2i(17, 8, 2, 12)},
    {"material": "gravel", "rect": Rect2i(9, 0, 22, 8)},
    {"material": "gravel", "rect": Rect2i(12, 12, 5, 2)},
    {"material": "gravel", "rect": Rect2i(19, 14, 2, 2)},
    {"material": "reeds", "rect": Rect2i(22, 10, 10, 10)},
    {"material": "water", "rect": Rect2i(24, 12, 6, 6)},
]
## The reed bank is walkable here, so its reed beds and clay can be reached.
const TERRAIN_BLOCKING_MATERIALS: Array[String] = ["water"]

## The quarry wall stands on the terrace's back edge: its base line runs along
## +x at y = CLIFF_FOOTPRINT.end.y and it blocks the two rows behind it. The
## mine mouth is scenery on the wall, its left post at MINE_MOUTH_X.
const CLIFF_FOOTPRINT := Rect2(9.0, 0.0, 22.0, 2.0)
const MINE_MOUTH_X := 20.0

const TRUCK_CELL := Vector2i(16, 21)
const TRUCK_ARRIVAL := Vector2i(17, 22)
const TRUCK_FOOTPRINT := Rect2(16.0, 21.0, 1.0, 1.0)

## Every gathering spot, in save order: kind (GatherRules.SpotKind) and cell.
## Each blocks its whole cell.
const SPOTS: Array[Dictionary] = [
    {"kind": GatherRules.SpotKind.CEDAR, "cell": Vector2i(3, 7)},
    {"kind": GatherRules.SpotKind.CEDAR, "cell": Vector2i(5, 9)},
    {"kind": GatherRules.SpotKind.CEDAR, "cell": Vector2i(2, 11)},
    {"kind": GatherRules.SpotKind.CEDAR, "cell": Vector2i(6, 12)},
    {"kind": GatherRules.SpotKind.CEDAR, "cell": Vector2i(4, 14)},
    {"kind": GatherRules.SpotKind.CEDAR, "cell": Vector2i(8, 8)},
    {"kind": GatherRules.SpotKind.CEDAR, "cell": Vector2i(9, 11)},
    {"kind": GatherRules.SpotKind.CEDAR, "cell": Vector2i(7, 15)},
    {"kind": GatherRules.SpotKind.CEDAR, "cell": Vector2i(10, 14)},
    {"kind": GatherRules.SpotKind.CEDAR, "cell": Vector2i(3, 17)},
    {"kind": GatherRules.SpotKind.BOULDER, "cell": Vector2i(11, 4)},
    {"kind": GatherRules.SpotKind.BOULDER, "cell": Vector2i(13, 6)},
    {"kind": GatherRules.SpotKind.BOULDER, "cell": Vector2i(15, 3)},
    {"kind": GatherRules.SpotKind.BOULDER, "cell": Vector2i(20, 6)},
    {"kind": GatherRules.SpotKind.BOULDER, "cell": Vector2i(22, 5)},
    {"kind": GatherRules.SpotKind.BOULDER, "cell": Vector2i(25, 3)},
    {"kind": GatherRules.SpotKind.BOULDER, "cell": Vector2i(27, 6)},
    {"kind": GatherRules.SpotKind.BOULDER, "cell": Vector2i(29, 4)},
    {"kind": GatherRules.SpotKind.ORE_VEIN, "cell": Vector2i(12, 2)},
    {"kind": GatherRules.SpotKind.ORE_VEIN, "cell": Vector2i(16, 2)},
    {"kind": GatherRules.SpotKind.ORE_VEIN, "cell": Vector2i(23, 2)},
    {"kind": GatherRules.SpotKind.ORE_VEIN, "cell": Vector2i(27, 2)},
    {"kind": GatherRules.SpotKind.BAMBOO, "cell": Vector2i(6, 18)},
    {"kind": GatherRules.SpotKind.BAMBOO, "cell": Vector2i(7, 19)},
    {"kind": GatherRules.SpotKind.BAMBOO, "cell": Vector2i(8, 18)},
    {"kind": GatherRules.SpotKind.BAMBOO, "cell": Vector2i(9, 20)},
    {"kind": GatherRules.SpotKind.BAMBOO, "cell": Vector2i(6, 20)},
    {"kind": GatherRules.SpotKind.BAMBOO, "cell": Vector2i(10, 19)},
    {"kind": GatherRules.SpotKind.BAMBOO, "cell": Vector2i(8, 21)},
    {"kind": GatherRules.SpotKind.BAMBOO, "cell": Vector2i(11, 18)},
    {"kind": GatherRules.SpotKind.REED_BED, "cell": Vector2i(22, 12)},
    {"kind": GatherRules.SpotKind.REED_BED, "cell": Vector2i(23, 15)},
    {"kind": GatherRules.SpotKind.REED_BED, "cell": Vector2i(22, 17)},
    {"kind": GatherRules.SpotKind.REED_BED, "cell": Vector2i(25, 10)},
    {"kind": GatherRules.SpotKind.REED_BED, "cell": Vector2i(28, 11)},
    {"kind": GatherRules.SpotKind.REED_BED, "cell": Vector2i(30, 18)},
    {"kind": GatherRules.SpotKind.CLAY_BANK, "cell": Vector2i(25, 18)},
    {"kind": GatherRules.SpotKind.CLAY_BANK, "cell": Vector2i(27, 19)},
    {"kind": GatherRules.SpotKind.CLAY_BANK, "cell": Vector2i(29, 18)},
    {"kind": GatherRules.SpotKind.CLAY_BANK, "cell": Vector2i(31, 14)},
]

## Dressing: `art` is a `cutouts/<art>.png` prop. Everything but the flowers
## blocks its footprint (one cell unless `size` says more); `occluder` props
## fade while the player walks behind them.
const SCENERY: Array[Dictionary] = [
    {"art": "broadleaf-tree", "cell": Vector2i(0, 5), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(1, 9), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(0, 13), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(1, 16), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(0, 20), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(1, 2), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(3, 3), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(6, 1), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(7, 4), "occluder": true},
    # The tree at (7, 0) and the bush at (8, 1) close off the grass behind the
    # quarry wall's west end, so no one stands on top of the wall there.
    {"art": "broadleaf-tree", "cell": Vector2i(7, 0), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(32, 8), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(33, 12), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(32, 21), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(32, 4), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(33, 1), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(24, 21), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(28, 22), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(3, 21), "occluder": true},
    {"art": "broadleaf-tree", "cell": Vector2i(11, 22), "occluder": true},
    {"art": "camphor-tree", "cell": Vector2i(14, 17), "size": Vector2i(2, 2), "occluder": true},
    {"art": "bush", "cell": Vector2i(12, 9)},
    {"art": "bush", "cell": Vector2i(20, 10)},
    {"art": "bush", "cell": Vector2i(21, 18)},
    {"art": "bush", "cell": Vector2i(13, 20)},
    {"art": "bush", "cell": Vector2i(31, 22)},
    {"art": "bush", "cell": Vector2i(2, 19)},
    {"art": "bush", "cell": Vector2i(8, 1)},
    {"art": "jizo", "cell": Vector2i(16, 9)},
    {"art": "bench", "cell": Vector2i(21, 16)},
    {"art": "village-sign", "cell": Vector2i(21, 21), "occluder": true},
    {"art": "flowers", "cell": Vector2i(16, 19), "walkable": true},
    {"art": "flowers", "cell": Vector2i(19, 19), "walkable": true},
    {"art": "woodpile", "cell": Vector2i(13, 21)},
]

static func camera_bounds() -> Rect2:
    return WorldMath.map_camera_bounds(MAP_SIZE)

static func spot_count() -> int:
    return SPOTS.size()

static func spot_cell(index: int) -> Vector2i:
    return SPOTS[index]["cell"]

static func spot_kind(index: int) -> GatherRules.SpotKind:
    return SPOTS[index]["kind"]

static func spot_cells() -> Array[Vector2i]:
    var cells: Array[Vector2i] = []
    for spot in SPOTS:
        cells.append(spot["cell"])
    return cells

## The spot index standing on `cell`, or -1.
static func spot_at(cell: Variant) -> int:
    if not (cell is Vector2i):
        return -1
    for index in SPOTS.size():
        if SPOTS[index]["cell"] == cell:
            return index
    return -1

static func spot_footprint(index: int) -> Rect2:
    return Rect2(Vector2(spot_cell(index)), Vector2.ONE)

static func scenery_footprint(entry: Dictionary) -> Rect2:
    return Rect2(Vector2(entry["cell"]), Vector2(entry.get("size", Vector2i.ONE)))

## Scenery that blocks movement, as `{"node", "footprint"}` like the farm's.
static func blocking_props() -> Array:
    var result: Array = [{"node": "Truck", "footprint": TRUCK_FOOTPRINT}]
    for index in SCENERY.size():
        var entry: Dictionary = SCENERY[index]
        if not entry.get("walkable", false):
            result.append({"node": scenery_node_name(index), "footprint": scenery_footprint(entry)})
    return result

static func scenery_node_name(index: int) -> String:
    return "%s%d" % [String(SCENERY[index]["art"]).capitalize().replace(" ", ""), index]

static func spot_node_name(index: int) -> String:
    return "Spot%d" % index

## Props whose sort yields to the player standing in front of either
## southern face, keyed by Entities child name. The farm needs this only for
## its multi-cell props; in the hills the player works every spot from its
## faces, so every spot and every fading prop (trees, sign, truck) takes it.
static func multi_cell_occluders() -> Dictionary:
    var result := {}
    for index in SPOTS.size():
        result[spot_node_name(index)] = _front_sort(spot_footprint(index))
    result["Truck"] = _front_sort(TRUCK_FOOTPRINT)
    for index in SCENERY.size():
        var entry: Dictionary = SCENERY[index]
        if entry.get("occluder", false):
            result[scenery_node_name(index)] = _front_sort(scenery_footprint(entry))
    return result

static func _front_sort(footprint: Rect2) -> Dictionary:
    return {"footprint": footprint, "anchor": WorldMath.footprint_ground_anchor(footprint)}

## Space work regions: each gathering spot's cell and its one-cell footprint.
static func work_regions() -> Array:
    var result: Array = []
    for index in SPOTS.size():
        result.append({"cell": spot_cell(index), "footprint": spot_footprint(index)})
    return result

## E-interact regions: the truck is the only one in the hills.
static func interact_regions() -> Array:
    return [{"cell": TRUCK_CELL, "footprint": TRUCK_FOOTPRINT}]

## Last-writer-wins terrain material. Cells past the left and right edges
## clamp to the edge, so the county road runs on off the map; everything
## above the top edge is grass (the plateau behind the quarry wall and the
## woods beyond) and so is everything past the road on the bottom edge.
static func material_at(cell: Vector2i) -> String:
    if cell.y < 0 or cell.y >= MAP_SIZE.y:
        return "grass"
    var clamped := Vector2i(
        clampi(cell.x, 0, MAP_SIZE.x - 1),
        clampi(cell.y, 0, MAP_SIZE.y - 1),
    )
    var material := "grass"
    for entry in TERRAIN_RECTS:
        if entry["rect"].has_point(clamped):
            material = entry["material"]
    return material

static func blocks_movement(cell: Vector2i) -> bool:
    return TERRAIN_BLOCKING_MATERIALS.has(material_at(cell))
