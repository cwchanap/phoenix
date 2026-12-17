class_name HouseMap
extends GameMap
## The farmhouse interior (HPA-1275). Everything is built at _ready() from
## HouseContract and the HPA-1279 house art (see world-v2/README.md): the plank
## floor, the two walls and the door bay, the futon the farmer sleeps on and
## the perimeter collisions, all inside a dark void. Placed furniture is drawn
## from `snapshot["furniture"]` by `refresh()`: standing pieces are Y-sorted
## Entities children with a footprint collision, and the flat tatami mat lies
## in the below-actor layer with none. The decorate mode's cursor (a grid, the
## footprint and a ghost of the selected piece) is drawn on request by
## `show_decorate_cursor()`. The map owns no gameplay state.

const MAP_SIZE := HouseContract.MAP_SIZE
const VOID_COLOR := Color("0b0f1a")
const WALL_RIGHT := preload("res://assets/sprites/world-v2/house/wall-right.png")
const WALL_LEFT := preload("res://assets/sprites/world-v2/house/wall-left.png")
const DOOR_RIGHT := preload("res://assets/sprites/world-v2/house/door-right.png")
const FUTON := preload("res://assets/sprites/world-v2/house/futon.png")
## World pixels the void reaches past the camera's bounds, so no seam shows at
## its edge, not even when decorate mode zooms out.
const VOID_MARGIN := 192.0
## The decorate ghost's opacity, and the z_index (relative to Entities, so
## 6 in all) that lets a flat ghost lie over the floor but under the room.
const GHOST_ALPHA := 0.65
## A ghost that does not fit blushes red, so the answer still shows when a
## taller piece, the futon or the farmer hides the footprint under it.
const GHOST_BLOCKED := Color(1.0, 0.5, 0.5, GHOST_ALPHA)
const FLAT_GHOST_Z := -14

## The last furniture list drawn: refresh() runs every game minute, and the
## sprites and collisions are rebuilt only when this changes.
var _layout: Array = []
## Multi-cell props whose sort yields to the farmer: the futon, then each
## placed standing piece wider than one cell, keyed by Entities child name.
var _occluders: Dictionary = HouseContract.multi_cell_occluders()
## The `_entities` children that hold the placed standing pieces (a wide
## piece's sort proxy, else the piece itself), cleared on every rebuild.
var _standing_pieces: Array[Node2D] = []
var _textures: Dictionary = {}
## The decorate cursor and the selected piece's ghost; both null while hidden.
var _cursor: DecorateCursor = null
var _ghost: Node2D = null

@onready var _entities := $Entities as Node2D
@onready var _flat_pieces := $FlatPieces as Node2D
@onready var _furniture_collision := $FurnitureCollision as StaticBody2D

func _ready() -> void:
    _build_void()
    _fill_floor()
    _build_walls($Walls as Node2D)
    _entities.add_child(_prop("Futon", HouseContract.bed_footprint(), FUTON, true))
    _install_sort_proxies(_entities, HouseContract.multi_cell_occluders())
    var static_collision := $StaticCollision as StaticBody2D
    _add_collisions(static_collision, WorldContract.perimeter_footprints(MAP_SIZE), "PerimeterCollision")
    var prop_rects: Array[Rect2] = []
    for entry in HouseContract.blocking_props():
        prop_rects.append(entry["footprint"])
    _add_collisions(static_collision, prop_rects, "PropCollision")

func spawn_position(_arrival: Arrival = Arrival.SPAWN) -> Vector2:
    return HouseContract.DOOR_ARRIVAL

func camera_bounds() -> Rect2:
    return HouseContract.camera_bounds()

func map_size() -> Vector2i:
    return MAP_SIZE

func interact_regions() -> Array:
    return HouseContract.interact_regions()

func multi_cell_occluders() -> Dictionary:
    return _occluders

## Draws the placed furniture; a refresh with the same list changes nothing.
func refresh(snapshot: Dictionary) -> void:
    var layout: Array = snapshot.get("furniture", [])
    if layout == _layout:
        return
    _layout = layout.duplicate(true)
    _rebuild_furniture()

## Shows the decorate cursor over the floor: the footprint of `item_id` with
## its north corner on `cell`, green when `valid` and red when not, with a
## translucent ghost of the piece on it. With no piece (`&""`) it is the
## one-cell pick-up cursor, and `valid` does not matter.
func show_decorate_cursor(item_id: StringName, cell: Vector2i, flipped: bool, valid: bool) -> void:
    if _cursor == null:
        _cursor = DecorateCursor.new()
        add_child(_cursor)
    _clear_ghost()
    if item_id == &"":
        _cursor.show_footprint(Rect2i(cell, Vector2i.ONE), DecorateCursor.Look.PICK_UP)
        return
    var footprint := HouseContract.footprint(item_id, cell, flipped)
    _cursor.show_footprint(footprint, DecorateCursor.Look.FITS if valid else DecorateCursor.Look.BLOCKED)
    # The ghost stands in the Y-sorted room like a placed piece, so it sorts
    # with the farmer and the furniture around it.
    _ghost = _prop("DecorateGhost", Rect2(footprint), _texture(item_id), false, false)
    _ghost.modulate = Color(1.0, 1.0, 1.0, GHOST_ALPHA) if valid else GHOST_BLOCKED
    (_ghost.get_node("Sprite2D") as Sprite2D).flip_h = flipped
    if ItemRules.is_flat(item_id):
        _ghost.z_index = FLAT_GHOST_Z
    _entities.add_child(_ghost)

func hide_decorate_cursor() -> void:
    _clear_ghost()
    if _cursor != null:
        remove_child(_cursor)
        _cursor.queue_free()
        _cursor = null

## The cursor node and ghost as drawn, for tests.
func decorate_cursor() -> DecorateCursor:
    return _cursor

func decorate_ghost() -> Node2D:
    return _ghost

func _clear_ghost() -> void:
    if _ghost != null:
        _entities.remove_child(_ghost)
        _ghost.queue_free()
        _ghost = null

func _build_void() -> void:
    var void_rect := $Void as ColorRect
    var bounds := HouseContract.camera_bounds().grow(VOID_MARGIN)
    void_rect.position = bounds.position
    void_rect.size = bounds.size
    void_rect.color = VOID_COLOR

## The plank floor: four phases picked by cell parity from the room's (0,0).
func _fill_floor() -> void:
    var ground := $Ground as TileMapLayer
    for y in MAP_SIZE.y:
        for x in MAP_SIZE.x:
            ground.set_cell(Vector2i(x, y), 0, Vector2i(posmod(x, 2) + 2 * posmod(y, 2), 0))

## Both walls stand on the north corner, their faces WALL_HEIGHT above their
## foot lines: the right wall runs 10 cells along y = 0 with the door's bay
## drawn over its cells, the left one 8 cells along x = 0.
func _build_walls(walls: Node2D) -> void:
    var corner := WorldMath.grid_to_world(Vector2.ZERO) - Vector2(0.0, HouseContract.WALL_HEIGHT)
    var right := _art_sprite(WALL_RIGHT)
    right.name = "WallRight"
    right.centered = false
    right.position = corner
    walls.add_child(right)
    var left := _art_sprite(WALL_LEFT)
    left.name = "WallLeft"
    left.centered = false
    left.position = corner - Vector2(WALL_LEFT.get_width() * WorldContract.PROP_ART_SCALE, 0.0)
    walls.add_child(left)
    var door := _art_sprite(DOOR_RIGHT)
    door.name = "Door"
    door.centered = false
    door.position = corner + WorldMath.grid_delta_to_world(Vector2(HouseContract.DOOR_CELL))
    walls.add_child(door)

func _rebuild_furniture() -> void:
    for child in _flat_pieces.get_children():
        _flat_pieces.remove_child(child)
        child.queue_free()
    for child in _furniture_collision.get_children():
        _furniture_collision.remove_child(child)
        child.queue_free()
    # Standing pieces leave the tree at once so their names are free again;
    # the futon (and its sort proxy) is not furniture.
    for holder in _standing_pieces:
        _entities.remove_child(holder)
        holder.queue_free()
    _standing_pieces.clear()
    _occluders = HouseContract.multi_cell_occluders()

    var standing_rects: Array[Rect2] = []
    var standing_roots: Array[Node2D] = []
    for index in _layout.size():
        var piece: Dictionary = _layout[index]
        var item_id: StringName = piece["item"]
        var footprint := Rect2(HouseContract.footprint(item_id, piece["cell"], piece["flipped"]))
        var flat := ItemRules.is_flat(item_id)
        var root := _prop(
            "Furniture%d" % index, footprint, _texture(item_id), not flat, not flat
        )
        (root.get_node("Sprite2D") as Sprite2D).flip_h = bool(piece["flipped"])
        if ItemRules.is_low(item_id):
            root.add_to_group(LOW_PROP_GROUP)
        if flat:
            _flat_pieces.add_child(root)
            continue
        _entities.add_child(root)
        standing_roots.append(root)
        standing_rects.append(footprint)
        if footprint.size.x > 1.0 or footprint.size.y > 1.0:
            _occluders[String(root.name)] = WorldMath.front_sort(footprint)
    _install_sort_proxies(_entities, _occluders)
    for root in standing_roots:
        var proxy := root.get_parent() as Node2D
        _standing_pieces.append(root if proxy == _entities else proxy)
    _add_collisions(_furniture_collision, standing_rects, "FurnitureCollision")

## Each piece's art is loaded once.
func _texture(item_id: StringName) -> Texture2D:
    if not _textures.has(item_id):
        _textures[item_id] = load(ItemRules.furniture_art_path(item_id)) as Texture2D
    return _textures[item_id]
