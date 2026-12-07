class_name TownMap
extends GameMap

const SPAWN := Vector2(TownContract.TRUCK_ARRIVAL) + Vector2(0.5, 0.5)
const CAMERA_BOUNDS := TownContract.CAMERA_BOUNDS
const MAP_SIZE := TownContract.MAP_SIZE

func _ready() -> void:
    _install_sort_proxies($Entities as Node2D, TownContract.multi_cell_occluders())
    var static_collision := $StaticCollision as StaticBody2D
    _fill_collision(static_collision, "StationCollision", TownContract.STATION_FOOTPRINT)
    _fill_collision(static_collision, "SeedShopCollision", TownContract.SHOP_FOOTPRINT)
    _fill_collision(static_collision, "CafeCollision", TownContract.CAFE_FOOTPRINT)
    _fill_collision(static_collision, "MarketCollision", TownContract.MARKET_FOOTPRINT)
    _fill_collision(static_collision, "TruckCollision", TownContract.TRUCK_FOOTPRINT)
    for id in range(TownContract.VILLAGER_COLLISION_NAMES.size()):
        _fill_collision(
            static_collision,
            TownContract.VILLAGER_COLLISION_NAMES[id],
            TownContract.VILLAGER_FOOTPRINTS[id],
        )
    _fill_perimeters(static_collision, MAP_SIZE)

func spawn_position(_arrival: Arrival = Arrival.SPAWN) -> Vector2:
    return SPAWN

func interact_regions() -> Array:
    return TownContract.interact_regions()

func truck_cell() -> Vector2i:
    return TownContract.TRUCK_CELL

func multi_cell_occluders() -> Dictionary:
    return TownContract.multi_cell_occluders()

func camera_bounds() -> Rect2:
    return CAMERA_BOUNDS

func map_size() -> Vector2i:
    return MAP_SIZE
