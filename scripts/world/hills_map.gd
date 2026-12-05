class_name HillsMap
extends GameMap
## The authored hills map (HPA-1273). Its Ground and Backdrop are stamped at
## build time by `tools/stamp_farm_ground.gd` from `HillsContract.material_at()`
## with the farm's ground tiles; everything else (the quarry wall, collisions,
## spots, scenery and the truck) is built here from HillsContract at _ready(),
## so the layout lives in one table. Spots swap to their used-up art from
## session snapshots; the map owns no gameplay state.

const SPAWN := Vector2(HillsContract.TRUCK_ARRIVAL) + Vector2(0.5, 0.5)
const MAP_SIZE := HillsContract.MAP_SIZE
const CUTOUT_DIR := "res://assets/sprites/world-v2/cutouts/"
const SHADOW_TEXTURE := preload("res://assets/sprites/proof-shadow.png")
const TRUCK_TEXTURE := preload("res://assets/sprites/kei-truck.png")
const CLIFF_LEFT := preload("res://assets/sprites/world-v2/cutouts/cliff-left.png")
const CLIFF_MID := preload("res://assets/sprites/world-v2/cutouts/cliff-mid.png")
const CLIFF_RIGHT := preload("res://assets/sprites/world-v2/cutouts/cliff-right.png")
const MINE_MOUTH := preload("res://assets/sprites/world-v2/cutouts/mine-mouth.png")
## Texels from the top of a wall piece to its base edge's left end, and from
## the top of the mine mouth to its left post's foot (world-v2/README.md).
const CLIFF_BASE_TEXELS := 112.0
const MINE_MOUTH_FOOT_TEXELS := 96.0
## Shadow scale for a two-cell prop, as on the farm.
const WIDE_SHADOW_SCALE := 9.0

## One Sprite2D per spot, in HillsContract.SPOTS order.
var _spot_sprites: Array[Sprite2D] = []
## Each SpotKind's [ready, used-up] textures, loaded once.
var _spot_art: Dictionary = {}

func _ready() -> void:
    _build_cliff($Cliff as Node2D)
    var entities := $Entities as Node2D
    _build_spots(entities)
    _build_scenery(entities)
    _build_truck(entities)
    _install_sort_proxies(entities, HillsContract.multi_cell_occluders())
    _build_collisions($StaticCollision as StaticBody2D)

func spawn_position(_arrived_by_truck: bool = false) -> Vector2:
    return SPAWN

func camera_bounds() -> Rect2:
    return HillsContract.camera_bounds()

func map_size() -> Vector2i:
    return MAP_SIZE

func interact_regions() -> Array:
    return HillsContract.interact_regions()

func truck_cell() -> Vector2i:
    return HillsContract.TRUCK_CELL

func work_regions() -> Array:
    return HillsContract.work_regions()

func multi_cell_occluders() -> Dictionary:
    return HillsContract.multi_cell_occluders()

## A used-up spot shows its used-up frame until it grows back.
func refresh(snapshot: Dictionary) -> void:
    var spots: Array = snapshot.get("spots", [])
    for index in mini(spots.size(), _spot_sprites.size()):
        var used_up := int(spots[index]["hits_left"]) == 0
        var texture := _spot_texture(HillsContract.spot_kind(index), used_up)
        if _spot_sprites[index].texture != texture:
            _spot_sprites[index].texture = texture

## Whether a spot currently shows its used-up frame (a test seam).
func spot_shows_used_up(index: int) -> bool:
    return _spot_sprites[index].texture.resource_path == GatherRules.art_path(
        HillsContract.spot_kind(index), true
    )

## The wall's pieces chain along its base line: left end, repeating middles,
## right end with its side face.
func _build_cliff(cliff: Node2D) -> void:
    var footprint := HillsContract.CLIFF_FOOTPRINT
    var cells := int(footprint.size.x)
    var base := Vector2(footprint.position.x, footprint.end.y)
    var pieces: Array[Dictionary] = [{"texture": CLIFF_LEFT, "cells": 1}]
    for _index in (cells - 2) / 2:
        pieces.append({"texture": CLIFF_MID, "cells": 2})
    pieces.append({"texture": CLIFF_RIGHT, "cells": 1})
    var along := 0.0
    for index in pieces.size():
        var piece: Dictionary = pieces[index]
        var sprite := _art_sprite(piece["texture"])
        sprite.name = "Wall%d" % index
        sprite.centered = false
        sprite.position = WorldMath.grid_to_world(base + Vector2(along, 0.0)) - Vector2(
            0.0, CLIFF_BASE_TEXELS * WorldContract.PROP_ART_SCALE
        )
        cliff.add_child(sprite)
        along += float(piece["cells"])
    var mouth := _art_sprite(MINE_MOUTH)
    mouth.name = "MineMouth"
    mouth.centered = false
    mouth.position = WorldMath.grid_to_world(
        Vector2(HillsContract.MINE_MOUTH_X, base.y)
    ) - Vector2(0.0, MINE_MOUTH_FOOT_TEXELS * WorldContract.PROP_ART_SCALE)
    cliff.add_child(mouth)

func _build_spots(entities: Node2D) -> void:
    for index in HillsContract.spot_count():
        var kind := HillsContract.spot_kind(index)
        # Every spot fades and yields its sort while the player works it.
        var root := _prop(
            HillsContract.spot_node_name(index),
            HillsContract.spot_footprint(index),
            _spot_texture(kind, false),
            true,
        )
        entities.add_child(root)
        _spot_sprites.append(root.get_node("Sprite2D") as Sprite2D)

## refresh() runs on every session refresh, clock ticks included, so the
## art is loaded once per kind rather than per spot per frame.
func _spot_texture(kind: GatherRules.SpotKind, used_up: bool) -> Texture2D:
    if not _spot_art.has(kind):
        _spot_art[kind] = [
            load(GatherRules.art_path(kind, false)) as Texture2D,
            load(GatherRules.art_path(kind, true)) as Texture2D,
        ]
    return _spot_art[kind][1 if used_up else 0]

func _build_scenery(entities: Node2D) -> void:
    for index in HillsContract.SCENERY.size():
        var entry: Dictionary = HillsContract.SCENERY[index]
        var root := _prop(
            HillsContract.scenery_node_name(index),
            HillsContract.scenery_footprint(entry),
            load(CUTOUT_DIR + String(entry["art"]) + ".png") as Texture2D,
            bool(entry.get("occluder", false)),
            not entry.get("walkable", false),
        )
        entities.add_child(root)

func _build_truck(entities: Node2D) -> void:
    var root := Node2D.new()
    root.name = "Truck"
    root.add_to_group("player_occluder")
    root.position = WorldMath.footprint_ground_anchor(HillsContract.TRUCK_FOOTPRINT)
    var shadow := Sprite2D.new()
    shadow.name = "Shadow"
    shadow.texture = SHADOW_TEXTURE
    root.add_child(shadow)
    var sprite := Sprite2D.new()
    sprite.name = "Sprite2D"
    sprite.texture = TRUCK_TEXTURE
    sprite.offset = Vector2(0.0, -48.0)
    sprite.hframes = 2
    sprite.flip_h = true
    root.add_child(sprite)
    entities.add_child(root)

## A 2x prop on its footprint's ground anchor, like the farm's authored ones:
## a ground shadow, then the sprite offset up by half its frame.
func _prop(
    node_name: String,
    footprint: Rect2,
    texture: Texture2D,
    occluder: bool,
    shadow := true,
) -> Node2D:
    var root := Node2D.new()
    root.name = node_name
    if occluder:
        root.add_to_group("player_occluder")
    root.position = WorldMath.footprint_ground_anchor(footprint)
    if shadow:
        var shade := Sprite2D.new()
        shade.name = "Shadow"
        shade.texture = SHADOW_TEXTURE
        if footprint.size.x > 1.0:
            shade.scale = Vector2(WIDE_SHADOW_SCALE, WIDE_SHADOW_SCALE)
        root.add_child(shade)
    var sprite := _art_sprite(texture)
    sprite.name = "Sprite2D"
    sprite.offset = Vector2(0.0, -texture.get_height() / 2.0)
    root.add_child(sprite)
    return root

static func _art_sprite(texture: Texture2D) -> Sprite2D:
    var sprite := Sprite2D.new()
    sprite.texture = texture
    sprite.scale = Vector2(WorldContract.PROP_ART_SCALE, WorldContract.PROP_ART_SCALE)
    sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
    return sprite

func _build_collisions(body: StaticBody2D) -> void:
    _add_collisions(body, WorldContract.perimeter_footprints(MAP_SIZE), "PerimeterCollision")
    _add_collisions(body, [HillsContract.CLIFF_FOOTPRINT], "CliffCollision")
    _add_collisions(body, _terrain_collision_rects(), "TerrainCollision")
    var spot_rects: Array[Rect2] = []
    for index in HillsContract.spot_count():
        spot_rects.append(HillsContract.spot_footprint(index))
    _add_collisions(body, spot_rects, "SpotCollision")
    var prop_rects: Array[Rect2] = []
    for entry in HillsContract.blocking_props():
        prop_rects.append(entry["footprint"])
    _add_collisions(body, prop_rects, "PropCollision")

## Blocking terrain (the pond) as horizontal runs of the resolved grid.
static func _terrain_collision_rects() -> Array[Rect2]:
    var rects: Array[Rect2] = []
    for y in MAP_SIZE.y:
        var start := -1
        for x in MAP_SIZE.x + 1:
            var blocking := x < MAP_SIZE.x and HillsContract.blocks_movement(Vector2i(x, y))
            if blocking and start < 0:
                start = x
            elif not blocking and start >= 0:
                rects.append(Rect2(start, y, x - start, 1))
                start = -1
    return rects
