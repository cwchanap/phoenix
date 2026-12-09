class_name HouseContract
extends RefCounted
## The farmhouse interior (HPA-1275): the single source for its size, door,
## bed, camera and the furniture placement rule. The authored HouseMap derives
## its floor, walls and collisions from here at _ready(), and GameSession and
## SessionStateValidator both ask `can_place()`, so a layout the game refuses
## is a layout a save refuses. Parallel constants elsewhere are banned.
##
## Cell (0,0) is the room's north corner: +x runs down the right-hand wall
## (the `y = 0` edge, 10 cells) and +y down the left-hand wall (the `x = 0`
## edge, 8 cells). The room has the farm's projection origin, so it shares
## WorldMath with every other map.

const MAP_SIZE := Vector2i(10, 8)
## The door is a two-cell bay in the right-hand wall; its cells are never
## furnished, so the farmer always arrives on free floor.
const DOOR_CELL := Vector2i(6, 0)
const DOOR_CELLS: Array[Vector2i] = [DOOR_CELL, DOOR_CELL + Vector2i.RIGHT]
## The door's E contact: a thin slice just beyond the wall, in the perimeter
## band, so the farmer standing at the wall's foot touches it. It spans both
## door cells (`test_house_contract` pins the width to `DOOR_CELLS`).
const DOOR_FOOTPRINT := Rect2(Vector2(DOOR_CELL) - Vector2(0.0, 0.25), Vector2(2.0, 0.25))
## Just inside the door, on the seam between its two cells, facing into the room.
const DOOR_ARRIVAL := Vector2(DOOR_CELL) + Vector2(1.0, 0.5)
## The bed is a fixed futon against the right-hand wall, one free cell short
## of the door. Furniture may never cover it.
const BED_RECT := Rect2i(3, 0, 2, 1)
const BED_CELL := BED_RECT.position
## World pixels from the wall's foot line to the top of its face.
const WALL_HEIGHT := 72.0

static func floor_rect() -> Rect2i:
    return Rect2i(Vector2i.ZERO, MAP_SIZE)

static func bed_footprint() -> Rect2:
    return Rect2(BED_RECT)

## The room as drawn: the floor diamond under the walls' full height.
static func room_bounds() -> Rect2:
    var west := WorldMath.grid_to_world(Vector2(0.0, MAP_SIZE.y))
    var east := WorldMath.grid_to_world(Vector2(MAP_SIZE.x, 0.0))
    var top := WorldMath.grid_to_world(Vector2.ZERO).y - WALL_HEIGHT
    var bottom := WorldMath.grid_to_world(Vector2(MAP_SIZE)).y
    return Rect2(west.x, top, east.x - west.x, bottom - top)

## At least one view across and centred on the room, so the room sits in the
## middle of the screen: a Camera2D whose limits are smaller than its view
## pins to the top-left corner instead.
static func camera_bounds() -> Rect2:
    var room := room_bounds()
    var size := room.size.max(WorldContract.VIEW_SIZE)
    return Rect2(room.get_center() - size * 0.5, size)

## Decorate mode zooms out to this so the whole room, back-wall pieces and
## all, shows above its tray: a whole number keeps the floor's
## nearest-filtered pixels square, and at 2x the 360 px tall room takes 720 of
## the screen pixels the tray leaves free.
const DECORATE_ZOOM := 2.0

## The world rect decorate mode frames at DECORATE_ZOOM: one screen across,
## with the room centred in the part of it above the bottom `covered` screen
## pixels (the tray and its key hints).
static func decorate_view(covered: float) -> Rect2:
    var size := WorldContract.VIEW_SIZE * WorldContract.CAMERA_ZOOM / DECORATE_ZOOM
    var clear_height := size.y - covered / DECORATE_ZOOM
    var centre := room_bounds().get_center()
    return Rect2(Vector2(centre.x - size.x * 0.5, centre.y - clear_height * 0.5), size)

## E-interact regions in contract order: the bed, then the door.
static func interact_regions() -> Array:
    return [
        {"cell": BED_CELL, "footprint": bed_footprint()},
        {"cell": DOOR_CELL, "footprint": DOOR_FOOTPRINT},
    ]

## Solid footprints inside the room, as `{"node", "footprint"}` like the
## other maps': the bed. Placed furniture adds its own.
static func blocking_props() -> Array:
    return [{"node": "Futon", "footprint": bed_footprint()}]

## Multi-cell props whose sort must yield to the farmer standing in front of
## either southern face, keyed by Entities child name.
static func multi_cell_occluders() -> Dictionary:
    return {"Futon": WorldMath.front_sort(bed_footprint())}

## The floor cells a placed piece covers: its size, with width and height
## swapped when flipped (a flipped piece is turned a quarter, so a 2 x 1
## lies 1 x 2).
static func footprint(item_id: StringName, cell: Vector2i, flipped: bool) -> Rect2i:
    var size := ItemRules.furniture_size(item_id)
    return Rect2i(cell, Vector2i(size.y, size.x) if flipped else size)

## Whether `item_id` may be placed with its north corner on `cell`, given the
## pieces already `layout` (`{item, cell, flipped}` each) and the cells the
## farmer stands on (`standing_cells`). The piece must lie wholly on the
## floor, never on the bed or a door cell. A flat piece (the tatami mat) may
## not overlap another flat piece and a standing piece may not overlap
## another standing piece, but a standing piece may sit on a mat. A standing
## piece may not cover the farmer; a mat lies under his feet.
static func can_place(
    layout: Array,
    item_id: StringName,
    cell: Vector2i,
    flipped: bool,
    standing_cells: Array = [],
) -> bool:
    var rect := footprint(item_id, cell, flipped)
    if not floor_rect().encloses(rect) or rect.intersects(BED_RECT):
        return false
    for door_cell in DOOR_CELLS:
        if rect.has_point(door_cell):
            return false
    var flat := ItemRules.is_flat(item_id)
    for placed in layout:
        if ItemRules.is_flat(placed["item"]) != flat:
            continue
        if rect.intersects(footprint(placed["item"], placed["cell"], placed["flipped"])):
            return false
    if not flat:
        for standing_cell in standing_cells:
            if rect.has_point(standing_cell):
                return false
    return true

## Whether a whole saved layout follows the placement rule, piece by piece in
## order (the rule is pairwise, so the order does not matter).
static func layout_is_valid(layout: Array) -> bool:
    var placed: Array = []
    for piece in layout:
        if not can_place(placed, piece["item"], piece["cell"], piece["flipped"]):
            return false
        placed.append(piece)
    return true

## The index in `layout` of the piece a pick-up at `cell` takes: the standing
## piece covering it first, else the flat one under it; -1 when the cell is
## bare floor.
static func piece_at(layout: Array, cell: Vector2i) -> int:
    var flat_index := -1
    for index in layout.size():
        var piece: Dictionary = layout[index]
        if not footprint(piece["item"], piece["cell"], piece["flipped"]).has_point(cell):
            continue
        if not ItemRules.is_flat(piece["item"]):
            return index
        flat_index = index
    return flat_index

## The floor cells the farmer's feet touch at a grid position: the player's
## footprint straddles up to four cells, and the decorate mode passes them to
## `can_place()` as `standing_cells`.
static func standing_cells(grid_position: Vector2) -> Array[Vector2i]:
    var half := Vector2.ONE * WorldContract.PLAYER_HALF_EXTENT
    var low := grid_position - half
    var high := grid_position + half
    var cells: Array[Vector2i] = []
    for y in range(floori(low.y), floori(high.y) + 1):
        for x in range(floori(low.x), floori(high.x) + 1):
            cells.append(Vector2i(x, y))
    return cells
