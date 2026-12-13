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
    return WorldContract.interact_regions()

func truck_cell() -> Vector2i:
    return WorldContract.TRUCK_CELL

func multi_cell_occluders() -> Dictionary:
    return WorldContract.multi_cell_occluders()

func refresh(snapshot: Dictionary) -> void:
    entities.refresh(snapshot)

func camera_bounds() -> Rect2:
    return WorldMath.map_camera_bounds(MAP_SIZE)

func map_size() -> Vector2i:
    return MAP_SIZE
