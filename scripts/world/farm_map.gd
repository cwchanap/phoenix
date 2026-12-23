class_name FarmMap
extends GameMap

const SPAWN := WorldContract.PLAYER_SPAWN
const TRUCK_SPAWN := Vector2(WorldContract.TRUCK_ARRIVAL) + Vector2(0.5, 0.5)
## Coming out of the farmhouse: on the door step, facing away from the house.
const DOOR_SPAWN := Vector2(WorldContract.HOUSE_DOOR_CELL) + Vector2(0.5, 0.5)
const MAP_SIZE := WorldContract.MAP_SIZE
# The three props with authored named CollisionPolygon2D nodes; skipped when
# generating generic PropCollision polygons from WorldContract.blocking_props().
const NAMED_COLLISION_PROPS: Array[String] = ["House", "Shipping", "Truck"]
const BUSH_TEXTURE: Texture2D = preload("res://assets/sprites/world-v2/cutouts/bush.png")
const STONE_TEXTURE: Texture2D = preload(
    "res://assets/sprites/world-v2/cutouts/boundary-stone-cracked.png"
)

## Whether the brush by the field is waiting to be looked into (HPA-958):
## the stone's E region and prompt exist only then, so an ordinary bush never
## takes E from the shipping bin.
var stone_waits := false

@onready var entities: FarmView = $Entities as FarmView
@onready var effects: FarmActionEffects = $FarmActionEffects as FarmActionEffects

func _ready() -> void:
    _install_sort_proxies($Entities as Node2D, WorldContract.multi_cell_occluders())
    effects.setup(entities)
    var static_collision := $StaticCollision as StaticBody2D
    _fill_collision(static_collision, "HouseCollision", WorldContract.HOUSE_FOOTPRINT)
    _fill_collision(static_collision, "ShippingCollision", WorldContract.SHIPPING_FOOTPRINT)
    _fill_collision(static_collision, "TruckCollision", WorldContract.TRUCK_FOOTPRINT)
    _fill_perimeters(static_collision, MAP_SIZE)

    _add_terrain_collisions(static_collision, MAP_SIZE, Callable(WorldContract, "blocks_movement"))
    var prop_rects: Array[Rect2] = []
    for entry in WorldContract.blocking_props():
        if NAMED_COLLISION_PROPS.has(entry["node"]):
            continue
        prop_rects.append(entry["footprint"])
    _add_collisions(static_collision, prop_rects, "PropCollision")
    _add_collisions(static_collision, WorldContract.fence_footprints(), "FenceCollision")

func spawn_position(arrival: Arrival = Arrival.SPAWN) -> Vector2:
    match arrival:
        Arrival.TRUCK:
            return TRUCK_SPAWN
        Arrival.DOOR:
            return DOOR_SPAWN
    return SPAWN

func interact_regions() -> Array:
    var regions := WorldContract.interact_regions()
    if stone_waits:
        return regions
    return regions.filter(
        func(region: Dictionary) -> bool: return region["cell"] != WorldContract.STONE_CELL
    )

func truck_cell() -> Vector2i:
    return WorldContract.TRUCK_CELL

func multi_cell_occluders() -> Dictionary:
    return WorldContract.multi_cell_occluders()

func refresh(snapshot: Dictionary) -> void:
    entities.refresh(snapshot)
    _refresh_stone(snapshot)

## A bush until the stone is brushed clear, then the cracked stone in its bare
## ring: the stone's scene does that on the line that brushes it
## (uncover_stone()), and one skipped before that line does it as it closes. The
## beat counts as played when it fires, so the scene still being up is read
## from `pending_scene`. While the stone waits, and until its scene uncovers it,
## a corner of it shows behind the bush (`Peek`), which no other bush has.
func _refresh_stone(snapshot: Dictionary) -> void:
    var story: Dictionary = snapshot["story"]
    var found := story.has(&"s3_stone")
    # Once the scene's line has uncovered it, a re-render keeps it uncovered.
    var uncovered: bool = found and (
        snapshot["pending_scene"] != &"s3_stone" or ($StoneRing as Sprite2D).visible
    )
    _show_stone(uncovered)
    var day := int(snapshot["day"])
    stone_waits = StoryRules.due_beat(StoryRules.Trigger.STONE, 0, story, day) != &""
    # The bush is no `player_occluder`: faded, it would leave the corner floating.
    ($Entities/BoundaryStone/Peek as Sprite2D).visible = (
        not uncovered and (stone_waits or found)
    )

## The bush gives way to the stone while its scene is still up.
func uncover_stone() -> void:
    _show_stone(true)
    ($Entities/BoundaryStone/Peek as Sprite2D).visible = false

func _show_stone(uncovered: bool) -> void:
    ($Entities/BoundaryStone/Sprite2D as Sprite2D).texture = (
        STONE_TEXTURE if uncovered else BUSH_TEXTURE
    )
    ($StoneRing as Sprite2D).visible = uncovered

func camera_bounds() -> Rect2:
    return WorldMath.map_camera_bounds(MAP_SIZE)

func map_size() -> Vector2i:
    return MAP_SIZE
