class_name HouseMap
extends GameMap
## The farmhouse interior (HPA-1275). Everything is built at _ready() from
## HouseContract and the HPA-1279 house art (see world-v2/README.md): the plank
## floor, the two walls and the door bay, the futon the farmer sleeps on and
## the perimeter collisions, all inside a dark void. Placed furniture is drawn
## from `snapshot["furniture"]` by `refresh()`: standing pieces are Y-sorted
## Entities children with a footprint collision, and the flat tatami mat lies
## in the below-actor layer with none. The map owns no gameplay state.

const MAP_SIZE := HouseContract.MAP_SIZE
const VOID_COLOR := Color("0b0f1a")
const WALL_RIGHT := preload("res://assets/sprites/world-v2/house/wall-right.png")
const WALL_LEFT := preload("res://assets/sprites/world-v2/house/wall-left.png")
const DOOR_RIGHT := preload("res://assets/sprites/world-v2/house/door-right.png")
const FUTON := preload("res://assets/sprites/world-v2/house/futon.png")
## The void reaches this far past the camera, so no seam shows at its edge.
const VOID_MARGIN := 64.0

## The last furniture list drawn: refresh() runs every game minute, and the
## sprites and collisions are rebuilt only when this changes.
var _layout: Array = []
## Multi-cell props whose sort yields to the farmer: the futon, then each
## placed standing piece wider than one cell, keyed by Entities child name.
var _occluders: Dictionary = HouseContract.multi_cell_occluders()
var _textures: Dictionary = {}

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
    for child in _entities.get_children():
        if String(child.name).begins_with("Furniture"):
            _entities.remove_child(child)
            child.queue_free()
    _occluders = HouseContract.multi_cell_occluders()

    var standing_rects: Array[Rect2] = []
    for index in _layout.size():
        var piece: Dictionary = _layout[index]
        var item_id: StringName = piece["item"]
        var footprint := Rect2(HouseContract.footprint(item_id, piece["cell"], piece["flipped"]))
        var flat := ItemRules.is_flat(item_id)
        var root := _prop(
            "Furniture%d" % index, footprint, _texture(item_id), not flat, not flat
        )
        (root.get_node("Sprite2D") as Sprite2D).flip_h = bool(piece["flipped"])
        if flat:
            _flat_pieces.add_child(root)
            continue
        _entities.add_child(root)
        standing_rects.append(footprint)
        if footprint.size.x > 1.0 or footprint.size.y > 1.0:
            _occluders[String(root.name)] = HouseContract.front_sort(footprint)
    _install_sort_proxies(_entities, _occluders)
    _add_collisions(_furniture_collision, standing_rects, "FurnitureCollision")

## Each piece's art is loaded once.
func _texture(item_id: StringName) -> Texture2D:
    if not _textures.has(item_id):
        _textures[item_id] = load(ItemRules.furniture_art_path(item_id)) as Texture2D
    return _textures[item_id]
