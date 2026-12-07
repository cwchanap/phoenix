class_name DecorateCursor
extends Node2D
## The decorate mode's floor cursor (HPA-1275), drawn by HouseMap over the
## floor and under everything that stands on it: thin grid lines over the
## whole room and the cursor's footprint, filled and outlined green where the
## piece fits and red where it does not. With no piece selected the cursor
## is a dashed white one-cell outline, the pick-up cursor. Presentation only:
## WorldShell asks the session whether the piece fits and passes the answer.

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

var _footprint := Rect2i(Vector2i.ZERO, Vector2i.ONE)
var _look := Look.PICK_UP

func _init() -> void:
    name = "DecorateCursor"
    # Above the floor, the walls and the flat mat, under the Y-sorted room.
    z_index = 6

func show_footprint(footprint: Rect2i, look: Look) -> void:
    _footprint = footprint
    _look = look
    queue_redraw()

func footprint() -> Rect2i:
    return _footprint

func look() -> Look:
    return _look

func _draw() -> void:
    _draw_grid()
    var color := _outline_color()
    var corners := WorldMath.footprint_to_polygon(Rect2(_footprint))
    var fill_alpha := PICK_UP_FILL_ALPHA if _look == Look.PICK_UP else FILL_ALPHA
    draw_colored_polygon(corners, Color(color, fill_alpha))
    for index in corners.size():
        var from := corners[index]
        var to := corners[(index + 1) % corners.size()]
        if _look == Look.PICK_UP:
            draw_dashed_line(from, to, color, OUTLINE_WIDTH, DASH_LENGTH)
        else:
            draw_line(from, to, color, OUTLINE_WIDTH, true)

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
