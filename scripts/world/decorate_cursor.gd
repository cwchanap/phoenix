class_name DecorateCursor
extends Node2D
## The decorate mode's floor cursor (HPA-1275), drawn by HouseMap: thin grid
## lines over the whole room and the cursor's footprint, filled green where
## the piece fits and red where it does not, lie over the floor and under
## everything that stands on it; the footprint's outline is drawn over the
## whole room (`Outline`), so the futon or a placed piece never hides where
## the cursor is. With no piece selected the cursor is a dashed white
## one-cell outline, the pick-up cursor; with a wider piece selected the same
## dashed outline still marks the footprint's north-corner cell, the one X
## picks up from. Presentation only: WorldShell asks the session whether the
## piece fits and passes the answer.

enum Look { PICK_UP, FITS, BLOCKED }

const GRID_COLOR := Color(1.0, 1.0, 1.0, 0.38)
## In world pixels: the camera zoom makes one of these three screen pixels.
const GRID_WIDTH := 0.5
const OUTLINE_WIDTH := 1.5
const DASH_LENGTH := 2.0
const FITS_COLOR := Color("35d08f")
const BLOCKED_COLOR := Color("ff4b4b")
const PICK_UP_COLOR := Color.WHITE
const FILL_ALPHA := 0.42
const PICK_UP_FILL_ALPHA := 0.16
## The outline's absolute z: over the room's Y-sorted `Entities` (z 20).
const OUTLINE_Z := 30

var _footprint := Rect2i(Vector2i.ZERO, Vector2i.ONE)
var _look := Look.PICK_UP
var _outline := Node2D.new()

func _init() -> void:
    name = "DecorateCursor"
    # Above the floor, the walls and the flat mat, under the Y-sorted room.
    z_index = 6
    _outline.name = "Outline"
    _outline.z_as_relative = false
    _outline.z_index = OUTLINE_Z
    _outline.draw.connect(_draw_outlines)
    add_child(_outline)

func show_footprint(footprint: Rect2i, look: Look) -> void:
    _footprint = footprint
    _look = look
    queue_redraw()
    _outline.queue_redraw()

func footprint() -> Rect2i:
    return _footprint

func look() -> Look:
    return _look

## The one cell X picks up from: the footprint's north corner, whatever the
## selected piece's size.
func pick_up_cell() -> Vector2i:
    return _footprint.position

## The node that draws the footprint's outline over the room.
func outline() -> Node2D:
    return _outline

func _draw() -> void:
    _draw_grid()
    var pick_up := _look == Look.PICK_UP
    draw_colored_polygon(
        WorldMath.footprint_to_polygon(Rect2(_footprint)),
        Color(_outline_color(), PICK_UP_FILL_ALPHA if pick_up else FILL_ALPHA),
    )

func _draw_outlines() -> void:
    var pick_up := _look == Look.PICK_UP
    _draw_outline(WorldMath.footprint_to_polygon(Rect2(_footprint)), _outline_color(), pick_up)
    # A wider piece also marks the one cell X picks up from; a one-cell
    # footprint already is that cell.
    if not pick_up and _footprint.size != Vector2i.ONE:
        _draw_outline(WorldMath.cell_diamond(pick_up_cell()), PICK_UP_COLOR, true)

func _draw_outline(corners: PackedVector2Array, color: Color, dashed: bool) -> void:
    for index in corners.size():
        var from := corners[index]
        var to := corners[(index + 1) % corners.size()]
        if dashed:
            _outline.draw_dashed_line(from, to, color, OUTLINE_WIDTH, DASH_LENGTH)
        else:
            _outline.draw_line(from, to, color, OUTLINE_WIDTH, true)

func _outline_color() -> Color:
    match _look:
        Look.FITS:
            return FITS_COLOR
        Look.BLOCKED:
            return BLOCKED_COLOR
    return PICK_UP_COLOR

## One line along every cell edge of the floor.
func _draw_grid() -> void:
    var size := HouseContract.MAP_SIZE
    for x in size.x + 1:
        draw_line(
            WorldMath.grid_to_world(Vector2(x, 0.0)),
            WorldMath.grid_to_world(Vector2(x, size.y)),
            GRID_COLOR, GRID_WIDTH,
        )
    for y in size.y + 1:
        draw_line(
            WorldMath.grid_to_world(Vector2(0.0, y)),
            WorldMath.grid_to_world(Vector2(size.x, y)),
            GRID_COLOR, GRID_WIDTH,
        )
