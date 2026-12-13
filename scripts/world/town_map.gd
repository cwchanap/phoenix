class_name TownMap
extends GameMap
## The authored town (HPA-1364). Its Ground and Backdrop are stamped at build
## time by `tools/stamp_farm_ground.gd` from `TownContract.material_at()` with
## the farm's ground tiles; everything else (props, villagers, the truck, the
## railway and crosswalk decals and the collisions) is built here from
## TownContract at _ready(), so the layout lives in one table. The map owns
## no gameplay state.

const SPAWN := Vector2(TownContract.TRUCK_ARRIVAL) + Vector2(0.5, 0.5)
const MAP_SIZE := TownContract.MAP_SIZE
const VILLAGER_TEXTURE := preload("res://assets/sprites/villagers-2x.png")
## Frames in the villager sheet, one per VillagerRules.VillagerId.
const VILLAGER_FRAMES := 3
## Texels from a villager frame's top to the boots' centre (the frame carries
## 8 transparent texels under the soles).
const VILLAGER_OFFSET := Vector2(0.0, -40.0)

func _ready() -> void:
    var entities := $Entities as Node2D
    _build_props(entities)
    entities.add_child(_truck(TownContract.TRUCK_FOOTPRINT))
    _build_villagers(entities)
    _install_sort_proxies(entities, TownContract.multi_cell_occluders())
    _build_decals($Decals as Node2D)
    _build_collisions($StaticCollision as StaticBody2D)

func spawn_position(_arrival: Arrival = Arrival.SPAWN) -> Vector2:
    return SPAWN

func interact_regions() -> Array:
    return TownContract.interact_regions()

func truck_cell() -> Vector2i:
    return TownContract.TRUCK_CELL

func multi_cell_occluders() -> Dictionary:
    return TownContract.multi_cell_occluders()

func camera_bounds() -> Rect2:
    return TownContract.camera_bounds()

func map_size() -> Vector2i:
    return MAP_SIZE

## One Entities root per PROPS row. Each casts a shadow unless its art is in
## `NO_SHADOW_ART` (blocking or not), and the tall ones fade while the farmer
## walks behind them.
func _build_props(entities: Node2D) -> void:
    for entry in TownContract.PROPS:
        var root := _prop(
            entry["id"],
            TownContract.prop_footprint(entry),
            load(TownContract.art_path(entry["art"])) as Texture2D,
            TownContract.prop_fades(entry),
            TownContract.prop_casts_shadow(entry),
        )
        (root.get_node("Sprite2D") as Sprite2D).flip_h = entry["flip"]
        entities.add_child(root)

func _build_villagers(entities: Node2D) -> void:
    for index in TownContract.VILLAGER_CELLS.size():
        var root := Node2D.new()
        root.name = TownContract.VILLAGER_NODE_NAMES[index]
        root.position = WorldMath.grid_to_world(
            Vector2(TownContract.VILLAGER_CELLS[index]) + Vector2(0.5, 0.5)
        )
        var shadow := Sprite2D.new()
        shadow.name = "Shadow"
        shadow.texture = SHADOW_TEXTURE
        root.add_child(shadow)
        var sprite := _art_sprite(VILLAGER_TEXTURE)
        sprite.name = "Sprite2D"
        sprite.offset = VILLAGER_OFFSET
        sprite.hframes = VILLAGER_FRAMES
        sprite.frame = index
        root.add_child(sprite)
        entities.add_child(root)

## Ground decals are 1x art on their footprint's ground anchor, below the
## actors: the sprite's frame is centred on that anchor's frame height.
func _build_decals(layer: Node2D) -> void:
    var decals := TownContract.decals()
    for index in decals.size():
        var texture := load(TownContract.art_path(decals[index]["art"])) as Texture2D
        var sprite := Sprite2D.new()
        sprite.name = "Decal%d" % index
        sprite.texture = texture
        sprite.position = WorldMath.footprint_ground_anchor(Rect2(decals[index]["rect"]))
        sprite.offset = Vector2(0.0, -texture.get_height() / 2.0)
        layer.add_child(sprite)

func _build_collisions(body: StaticBody2D) -> void:
    _add_collisions(body, WorldContract.perimeter_footprints(MAP_SIZE), "PerimeterCollision")
    _add_terrain_collisions(body, MAP_SIZE, Callable(TownContract, "blocks_movement"))
    var prop_rects: Array[Rect2] = []
    for entry in TownContract.blocking_props():
        prop_rects.append(entry["footprint"])
    _add_collisions(body, prop_rects, "PropCollision")
    _add_collisions(body, TownContract.villager_footprints(), "VillagerCollision")
