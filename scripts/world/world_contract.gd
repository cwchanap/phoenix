class_name WorldContract
extends RefCounted

const MAP_SIZE := Vector2i(48, 40)
const TILE_SIZE := Vector2(64.0, 32.0)
const PROJECTION_ORIGIN := Vector2(768.0, 0.0)
const PLAYER_SPAWN := Vector2(23.5, 11.5)
const PLAYER_HALF_EXTENT := 0.18
const MOVE_SPEED := 96.0
const HOUSE_FOOTPRINT := Rect2(22.0, 7.0, 3.0, 3.0)
## The farmhouse door (HPA-1275): E on this walkable step goes inside. The
## bed moved indoors (HouseContract).
const HOUSE_DOOR_CELL := Vector2i(23, 10)
const SHIPPING_CELL := Vector2i(22, 19)
const SHIPPING_FOOTPRINT := Rect2(22.0, 19.0, 1.0, 1.0)
const TRUCK_CELL := Vector2i(33, 12)
const TRUCK_ARRIVAL := Vector2i(32, 13)
const TRUCK_FOOTPRINT := Rect2(33.0, 12.0, 1.0, 1.0)
## The crafting station beside the tool shed (HPA-1274).
const WORKBENCH_CELL := Vector2i(27, 10)
const WORKBENCH_FOOTPRINT := Rect2(27.0, 10.0, 1.0, 1.0)
## HPA-958: the cracked boundary stone on the grass west of the path, between
## the yard gate and the field, one cell clear of the path so its bare ring
## stays on the grass. It stands under a bush until it is found.
const STONE_CELL := Vector2i(21, 16)
const STONE_FOOTPRINT := Rect2(Vector2(STONE_CELL), Vector2.ONE)
# One world (art) pixel draws as CAMERA_ZOOM screen pixels on the 1920x1080
# canvas, so the camera still frames a 640x360 world view (VIEW_SIZE).
const CAMERA_ZOOM := 3.0
const VIEW_SIZE := Vector2(1920.0, 1080.0) / CAMERA_ZOOM
# World prop cutouts, crop frames and the player and villager frames are
# authored at twice the world pixel density (a 192x192 frame for a 96x96 cell,
# a 64x96 frame for a 32x48 character) and drawn at this scale with a
# linear filter, so one of their pixels is PROP_ART_SCALE * CAMERA_ZOOM = 1.5
# screen pixels. Footprints, anchors and offsets stay in world pixels; a
# sprite's Sprite2D.offset is in texture pixels, so it is twice the world
# offset. Ground, soil and trucks are still 1x.
const PROP_ART_SCALE := 0.5
const CAMERA_TOP_PADDING := 96.0

const FARM_PATCH := Rect2i(15, 19, 6, 5)

# HPA-863 v2 terrain: the one ordered, last-writer-wins material table the
# ground stamper and the collision derivation both read.
const TERRAIN_RECTS := [
    {"material": "grass", "rect": Rect2i(0, 0, MAP_SIZE.x, MAP_SIZE.y)},
    {"material": "forest", "rect": Rect2i(0, 0, 48, 3)},
    {"material": "forest", "rect": Rect2i(0, 3, 17, 1)},
    {"material": "forest", "rect": Rect2i(31, 3, 11, 2)},
    {"material": "forest", "rect": Rect2i(0, 0, 1, 40)},
    {"material": "water", "rect": Rect2i(1, 0, 2, 37)},
    {"material": "water", "rect": Rect2i(1, 35, 31, 2)},
    {"material": "water", "rect": Rect2i(30, 37, 2, 3)},
    {"material": "reeds", "rect": Rect2i(1, 37, 29, 3)},
    {"material": "bamboo", "rect": Rect2i(3, 4, 3, 3)},
    {"material": "bamboo", "rect": Rect2i(9, 4, 3, 3)},
    {"material": "water", "rect": Rect2i(4, 31, 4, 3)},
    {"material": "road", "rect": Rect2i(42, 0, 2, 40)},
    {"material": "paddy", "rect": Rect2i(44, 0, 4, 40)},
    {"material": "yard", "rect": Rect2i(18, 6, 13, 9)},
    {"material": "lot", "rect": Rect2i(3, 8, 15, 9)},
    {"material": "path", "rect": Rect2i(23, 14, 2, 19)},
    {"material": "path", "rect": Rect2i(3, 12, 15, 1)},
    {"material": "path", "rect": Rect2i(17, 10, 1, 2)},
    {"material": "path", "rect": Rect2i(7, 6, 1, 6)},
    {"material": "path", "rect": Rect2i(22, 20, 1, 2)},
    {"material": "gravel", "rect": Rect2i(25, 15, 17, 2)},
    {"material": "gravel", "rect": Rect2i(31, 11, 5, 5)},
    {"material": "field", "rect": FARM_PATCH},
    {"material": "fallow", "rect": Rect2i(8, 19, 6, 5)},
    {"material": "fallow", "rect": Rect2i(8, 25, 6, 5)},
    {"material": "fallow", "rect": Rect2i(15, 25, 6, 5)},
    {"material": "pier", "rect": Rect2i(23, 33, 2, 3)},
]
const TERRAIN_BLOCKING_MATERIALS: Array[String] = ["bamboo", "forest", "paddy", "reeds", "water"]

const PERIMETER_BAND_WIDTH := 1.0

# HPA-743: the E resolver's physical near-contact reach, in projected world
# pixels, measured from the player's ground centre to the closest contact
# point on a region's collision footprint (inclusive).
const INTERACT_REACH_PIXELS := 14.0

# HPA-863 blocking props: every approved solid sprite root wears the exact
# full-cell (or approved multi-cell) footprint that its collision carries, so
# the scene, the collider set and the tests all read one table.
static func blocking_props() -> Array:
    return [
        {"node": "House", "footprint": HOUSE_FOOTPRINT},
        {"node": "Persimmon", "footprint": Rect2(19.0, 7.0, 1.0, 1.0)},
        {"node": "LaundryPole", "footprint": Rect2(20.0, 8.0, 1.0, 1.0)},
        {"node": "Well", "footprint": Rect2(20.0, 11.0, 1.0, 1.0)},
        {"node": "ToolShed", "footprint": Rect2(27.0, 7.0, 2.0, 2.0)},
        {"node": "Woodpile", "footprint": Rect2(29.0, 7.0, 1.0, 1.0)},
        {"node": "Workbench", "footprint": WORKBENCH_FOOTPRINT},
        {"node": "Crates", "footprint": Rect2(29.0, 10.0, 1.0, 1.0)},
        {"node": "StoneLanternA", "footprint": Rect2(22.0, 13.0, 1.0, 1.0)},
        {"node": "StoneLanternB", "footprint": Rect2(25.0, 13.0, 1.0, 1.0)},
        {"node": "Shipping", "footprint": SHIPPING_FOOTPRINT},
        {"node": "Scarecrow", "footprint": Rect2(11.0, 22.0, 1.0, 1.0)},
        {"node": "RainBarrel", "footprint": Rect2(22.0, 23.0, 1.0, 1.0)},
        {"node": "Compost", "footprint": Rect2(5.0, 21.0, 1.0, 1.0)},
        {"node": "Storehouse", "footprint": Rect2(12.0, 8.0, 5.0, 4.0)},
        {"node": "BuildBoard", "footprint": Rect2(17.0, 13.0, 1.0, 1.0)},
        {"node": "Shrine", "footprint": Rect2(6.0, 4.0, 2.0, 2.0)},
        {"node": "BenchPond", "footprint": Rect2(8.0, 32.0, 1.0, 1.0)},
        {"node": "RockRiverside1", "footprint": Rect2(12.0, 33.0, 1.0, 1.0)},
        {"node": "BenchPier", "footprint": Rect2(25.0, 33.0, 1.0, 1.0)},
        {"node": "RockRiverside2", "footprint": Rect2(28.0, 33.0, 1.0, 1.0)},
        {"node": "Truck", "footprint": TRUCK_FOOTPRINT},
        {"node": "Mailbox", "footprint": Rect2(41.0, 14.0, 1.0, 1.0)},
        {"node": "VillageSign", "footprint": Rect2(40.0, 17.0, 1.0, 1.0)},
        {"node": "VendingMachine", "footprint": Rect2(41.0, 18.0, 1.0, 1.0)},
        {"node": "Jizo", "footprint": Rect2(41.0, 12.0, 1.0, 1.0)},
        {"node": "UtilityPole1", "footprint": Rect2(41.0, 6.0, 1.0, 1.0)},
        {"node": "UtilityPole2", "footprint": Rect2(41.0, 24.0, 1.0, 1.0)},
        {"node": "UtilityPole3", "footprint": Rect2(41.0, 30.0, 1.0, 1.0)},
        {"node": "UtilityPole4", "footprint": Rect2(41.0, 36.0, 1.0, 1.0)},
        {"node": "Greenhouse", "footprint": Rect2(27.0, 19.0, 5.0, 4.0)},
        {"node": "FruitTree1", "footprint": Rect2(34.0, 21.0, 1.0, 1.0)},
        {"node": "FruitTree2", "footprint": Rect2(37.0, 21.0, 1.0, 1.0)},
        {"node": "FruitTree3", "footprint": Rect2(40.0, 21.0, 1.0, 1.0)},
        {"node": "FruitTree4", "footprint": Rect2(34.0, 24.0, 1.0, 1.0)},
        {"node": "FruitTree5", "footprint": Rect2(37.0, 24.0, 1.0, 1.0)},
        {"node": "FruitTree6", "footprint": Rect2(40.0, 24.0, 1.0, 1.0)},
        {"node": "FruitTree7", "footprint": Rect2(34.0, 27.0, 1.0, 1.0)},
        {"node": "FruitTree8", "footprint": Rect2(37.0, 27.0, 1.0, 1.0)},
        {"node": "FruitTree9", "footprint": Rect2(40.0, 27.0, 1.0, 1.0)},
        {"node": "Camphor", "footprint": Rect2(36.0, 7.0, 2.0, 2.0)},
        {"node": "RockMeadow1", "footprint": Rect2(33.0, 6.0, 1.0, 1.0)},
        {"node": "Bush1", "footprint": Rect2(39.0, 10.0, 1.0, 1.0)},
        {"node": "Bush2", "footprint": Rect2(19.0, 16.0, 1.0, 1.0)},
        {"node": "RockMeadow2", "footprint": Rect2(17.0, 17.0, 1.0, 1.0)},
        {"node": "Bush3", "footprint": Rect2(26.0, 18.0, 1.0, 1.0)},
        {"node": "RockMeadow3", "footprint": Rect2(3.0, 17.0, 1.0, 1.0)},
        {"node": "BoundaryStone", "footprint": STONE_FOOTPRINT},
    ]

## Looks up a blocking prop's authored footprint by node name.
static func prop_footprint(node_name: String) -> Rect2:
    for entry in blocking_props():
        if entry["node"] == node_name:
            return entry["footprint"]
    return Rect2()

## Multi-cell props whose ground-plane sort must yield to the player across
## both southern front edges, keyed by Entities child name.
static func multi_cell_occluders() -> Dictionary:
    var result := {}
    for entry in blocking_props():
        var footprint: Rect2 = entry["footprint"]
        if footprint.size.x > 1.0 or footprint.size.y > 1.0:
            result[entry["node"]] = WorldMath.front_sort(footprint)
    return result

## All cells inside the approved bamboo terrain groves, in row-major order per
## grove (used to dress every blocked grove cell with a bamboo clump root).
static func bamboo_cells() -> Array[Vector2i]:
    var cells: Array[Vector2i] = []
    for entry in TERRAIN_RECTS:
        if entry["material"] != "bamboo":
            continue
        var rect: Rect2i = entry["rect"]
        for y in range(rect.position.y, rect.end.y):
            for x in range(rect.position.x, rect.end.x):
                cells.append(Vector2i(x, y))
    return cells

## The 12 approved straight fence runs: seven bamboo yard runs and five
## wooden field runs. Gates are simply the cells the runs leave out.
static func fence_runs() -> Array:
    return [
        {"material": "bamboo", "start": Vector2i(18, 6), "length": 13, "step": Vector2i(1, 0)},
        {"material": "bamboo", "start": Vector2i(18, 7), "length": 3, "step": Vector2i(0, 1)},
        {"material": "bamboo", "start": Vector2i(18, 11), "length": 4, "step": Vector2i(0, 1)},
        {"material": "bamboo", "start": Vector2i(30, 7), "length": 4, "step": Vector2i(0, 1)},
        {"material": "bamboo", "start": Vector2i(30, 13), "length": 2, "step": Vector2i(0, 1)},
        {"material": "bamboo", "start": Vector2i(19, 14), "length": 4, "step": Vector2i(1, 0)},
        {"material": "bamboo", "start": Vector2i(25, 14), "length": 5, "step": Vector2i(1, 0)},
        {"material": "wood", "start": Vector2i(7, 18), "length": 15, "step": Vector2i(1, 0)},
        {"material": "wood", "start": Vector2i(7, 19), "length": 12, "step": Vector2i(0, 1)},
        {"material": "wood", "start": Vector2i(21, 19), "length": 1, "step": Vector2i(0, 1)},
        {"material": "wood", "start": Vector2i(21, 22), "length": 9, "step": Vector2i(0, 1)},
        {"material": "wood", "start": Vector2i(8, 30), "length": 13, "step": Vector2i(1, 0)},
    ]

static func fence_cells() -> Array[Vector2i]:
    var cells: Array[Vector2i] = []
    for run in fence_runs():
        for index in int(run["length"]):
            cells.append(run["start"] + run["step"] * index)
    return cells

static func fence_footprints() -> Array[Rect2]:
    var footprints: Array[Rect2] = []
    for cell in fence_cells():
        footprints.append(Rect2(cell, Vector2.ONE))
    return footprints

## The three visible river-ripple spots: contract water cells, centred by
## HomesteadAmbience.
const RIVER_RIPPLE_CELLS: Array[Vector2i] = [
    Vector2i(1, 6),
    Vector2i(1, 13),
    Vector2i(5, 32),
]

## How deep into a building's footprint a walkable door's contact slice reaches.
const DOOR_CONTACT_DEPTH := 0.25

## The narrow slice of a building's footprint along the face a walkable door
## cell stands against (its +y face when the door lies below the building,
## otherwise its +x face), which E reaches like any collision footprint. The
## face lies in the door cell (exactly on its edge, or inside it when the
## building's collision is grown past its art footprint).
static func door_contact_footprint(building: Rect2, door: Vector2i) -> Rect2:
    if door.y >= int(building.end.y):
        assert(
            door.y == int(building.end.y)
            and door.x >= building.position.x and door.x < building.end.x,
            "a +y door cell must stand just below its building's face",
        )
        return Rect2(door.x, building.end.y - DOOR_CONTACT_DEPTH, 1.0, DOOR_CONTACT_DEPTH)
    assert(
        door.x == int(building.end.x)
        and door.y >= building.position.y and door.y < building.end.y,
        "a +x door cell must stand just beside its building's face",
    )
    return Rect2(building.end.x - DOOR_CONTACT_DEPTH, door.y, DOOR_CONTACT_DEPTH, 1.0)

## The farmhouse door's contact: the southern slice of the house footprint.
static func house_door_contact_footprint() -> Rect2:
    return door_contact_footprint(HOUSE_FOOTPRINT, HOUSE_DOOR_CELL)

## Canonical E-interact regions in contract order: shipping, truck and the
## workbench use their collision footprints, while the house door uses the
## synthetic house_door_contact_footprint() slice inside HOUSE_FOOTPRINT
## rather than a separate collider.
static func interact_regions() -> Array:
    return [
        {"cell": HOUSE_DOOR_CELL, "footprint": house_door_contact_footprint()},
        {"cell": SHIPPING_CELL, "footprint": SHIPPING_FOOTPRINT},
        {"cell": TRUCK_CELL, "footprint": TRUCK_FOOTPRINT},
        {"cell": WORKBENCH_CELL, "footprint": WORKBENCH_FOOTPRINT},
        {"cell": STONE_CELL, "footprint": STONE_FOOTPRINT},
    ]

static func perimeter_footprints(map_size: Vector2i) -> Array[Rect2]:
    var size := Vector2(map_size)
    return [
        Rect2(0.0, -PERIMETER_BAND_WIDTH, size.x, PERIMETER_BAND_WIDTH),
        Rect2(size.x, 0.0, PERIMETER_BAND_WIDTH, size.y),
        Rect2(0.0, size.y, size.x, PERIMETER_BAND_WIDTH),
        Rect2(-PERIMETER_BAND_WIDTH, 0.0, PERIMETER_BAND_WIDTH, size.y),
    ]

static func farm_cells() -> Array[Vector2i]:
    var cells: Array[Vector2i] = []
    for y in range(FARM_PATCH.position.y, FARM_PATCH.end.y):
        for x in range(FARM_PATCH.position.x, FARM_PATCH.end.x):
            cells.append(Vector2i(x, y))
    return cells

## HPA-863: last-writer-wins terrain material; outside coordinates clamp to the
## nearest map-edge cell so overdraw never invents a shore or a grass rim.
static func material_at(cell: Vector2i) -> String:
    return TerrainTable.material_at(TERRAIN_RECTS, MAP_SIZE, cell)

## Terrain blocking comes from the resolved grid, never a union of the source
## rectangles: the later road and pier strokes reopen the forest and water.
static func blocks_movement(cell: Vector2i) -> bool:
    return TERRAIN_BLOCKING_MATERIALS.has(material_at(cell))
