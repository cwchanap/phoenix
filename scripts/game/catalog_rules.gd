class_name CatalogRules
extends RefCounted
## The one table of shop items and tools (HPA-1337). Every item comes from
## exactly one place: the town Seed Shop keeps the staples, Kumo Mart (the
## phone shop) carries only what the town never stocks, and the farm
## workbench makes the two hills tools (HPA-1274, priced by CraftRules, not
## here). Crop growth and sale data
## stay in GameRules; a seed item points at its crop, so each Kumo Mart
## specialty seed (HPA-1339) is one row here and one crop there. A tool item
## names the farming action it changes and the cost fields it overrides, so
## `effective_action_cost()` is the one place tool effects apply; Kumo Mart
## tools also carry the `fact` chip copy the store shows. Both stores stock a
## seed only in the seasons its crop grows (HPA-1272); tools never go out of
## stock. Stateless.

enum Store { SEED_SHOP, KUMO_MART, WORKBENCH }

## Charged once per day's parcel, with the first order into an empty parcel.
const DELIVERY_FEE := 1000

const ITEMS: Array[Dictionary] = [
    {"id": &"turnip_seeds", "store": Store.SEED_SHOP, "crop": GameRules.CropKind.TURNIP},
    {"id": &"potato_seeds", "store": Store.SEED_SHOP, "crop": GameRules.CropKind.POTATO},
    {"id": &"pumpkin_seeds", "store": Store.SEED_SHOP, "crop": GameRules.CropKind.PUMPKIN},
    {"id": &"komatsuna_seeds", "store": Store.KUMO_MART, "crop": GameRules.CropKind.KOMATSUNA},
    {"id": &"eggplant_seeds", "store": Store.KUMO_MART, "crop": GameRules.CropKind.EGGPLANT},
    {"id": &"melon_seeds", "store": Store.KUMO_MART, "crop": GameRules.CropKind.MELON},
    {"id": &"strawberry_seeds", "store": Store.KUMO_MART, "crop": GameRules.CropKind.STRAWBERRY},
    {"id": &"tomato_seeds", "store": Store.SEED_SHOP, "crop": GameRules.CropKind.TOMATO},
    {"id": &"corn_seeds", "store": Store.SEED_SHOP, "crop": GameRules.CropKind.CORN},
    {"id": &"sweet_potato_seeds", "store": Store.SEED_SHOP, "crop": GameRules.CropKind.SWEET_POTATO},
    {"id": &"daikon_seeds", "store": Store.SEED_SHOP, "crop": GameRules.CropKind.DAIKON},
    {"id": &"napa_cabbage_seeds", "store": Store.SEED_SHOP, "crop": GameRules.CropKind.NAPA_CABBAGE},
    {
        "id": &"efficient_can",
        "store": Store.SEED_SHOP,
        "name": "Efficient Can",
        "price": 20000,
        "icon": "res://assets/ui/icons/watering-can-efficient.png",
        "action": GameRules.FarmingAction.WATERING_CAN,
        "effect": {"stamina": 1},
    },
    {
        "id": &"light_hoe",
        "store": Store.KUMO_MART,
        "name": "Light Hoe",
        "price": 18000,
        "icon": "res://assets/ui/icons/light-hoe.png",
        "action": GameRules.FarmingAction.HOE,
        "effect": {"stamina": 2},
        "fact": "Till %d → %d",
        "fact_icon": "res://assets/ui/icons/stamina.png",
    },
    {
        "id": &"harvest_basket",
        "store": Store.KUMO_MART,
        "name": "Harvest Basket",
        "price": 12000,
        "icon": "res://assets/ui/icons/harvest-basket.png",
        "action": GameRules.FarmingAction.HANDS,
        "effect": {"minutes": 10},
        "fact": "Harvest %d → %d min",
        "fact_icon": "res://assets/ui/icons/clock.png",
    },
    {
        "id": &"sharp_axe",
        "store": Store.WORKBENCH,
        "name": "Sharp axe",
        "icon": "res://assets/ui/icons/sharp-axe.png",
        "action": GameRules.FarmingAction.CHOP,
        "effect": {"stamina": 1},
        "fact": "Chop %d → %d stamina",
    },
    {
        "id": &"sturdy_pickaxe",
        "store": Store.WORKBENCH,
        "name": "Sturdy pickaxe",
        "icon": "res://assets/ui/icons/sturdy-pickaxe.png",
        "action": GameRules.FarmingAction.MINE,
        "effect": {"stamina": 1},
        "fact": "Mine %d → %d stamina",
    },
]

static func ids() -> Array[StringName]:
    var result: Array[StringName] = []
    for entry in ITEMS:
        result.append(entry["id"])
    return result

static func has_item(id: StringName) -> bool:
    return _index(id) >= 0

static func item(id: StringName) -> Dictionary:
    var index := _index(id)
    assert(index >= 0, "unknown catalog item: %s" % id)
    return ITEMS[index]

## The items one store sells, in catalog order.
static func items_for(store: Store) -> Array[StringName]:
    var result: Array[StringName] = []
    for entry in ITEMS:
        if entry["store"] == store:
            result.append(entry["id"])
    return result

## What one store has on its shelf on `day`: its tools, and the seeds of
## crops that grow in that day's season, in catalog order.
static func stock_for(store: Store, day: int) -> Array[StringName]:
    var result: Array[StringName] = []
    for id in items_for(store):
        if in_stock(id, day):
            result.append(id)
    return result

static func in_stock(id: StringName, day: int) -> bool:
    var crop := crop_for(id)
    return crop < 0 or GameRules.grows_on(crop, day)

## Whether a seed ordered online on `day`, which arrives the next morning,
## can no longer ripen before its season ends. A warning only: the order
## still goes through. Tools never are.
static func too_late_to_harvest(id: StringName, day: int) -> bool:
    var crop := crop_for(id)
    return crop >= 0 and not GameRules.can_ripen(crop, day + 1)

## The cheapest seed one store has in stock on `day` (the buy-seeds tip asks
## about the town's), or 0 when it has none.
static func cheapest_seed_price(store: Store, day: int) -> int:
    var cheapest := 0
    for id in stock_for(store, day):
        if crop_for(id) >= 0 and (cheapest == 0 or price(id) < cheapest):
            cheapest = price(id)
    return cheapest

static func store_for(id: StringName) -> Store:
    return item(id)["store"]

static func is_tool_item(id: StringName) -> bool:
    return item(id).has("action")

static func tool_ids() -> Array[StringName]:
    var result: Array[StringName] = []
    for entry in ITEMS:
        if entry.has("action"):
            result.append(entry["id"])
    return result

## The crop a seed item grows, or -1 for a tool.
static func crop_for(id: StringName) -> int:
    return int(item(id).get("crop", -1))

static func seed_item(kind: GameRules.CropKind) -> StringName:
    for entry in ITEMS:
        if int(entry.get("crop", -1)) == kind:
            return entry["id"]
    assert(false, "no seed item for crop %d" % kind)
    return &""

static func price(id: StringName) -> int:
    var entry := item(id)
    if entry.has("crop"):
        return GameRules.seed_price(entry["crop"])
    return int(entry["price"])

## English source text; views translate it.
static func display_name(id: StringName) -> String:
    var entry := item(id)
    if entry.has("crop"):
        return GameRules.crop_display_name(entry["crop"])
    return String(entry["name"])

static func icon_path(id: StringName) -> String:
    var entry := item(id)
    if entry.has("crop"):
        return "res://assets/ui/crops/seed-packet-%s.png" % GameRules.crop_slug(entry["crop"])
    return String(entry["icon"])

## A tool's one change as `{"field", "from", "to"}`, e.g. stamina 3 → 2.
static func tool_change(id: StringName) -> Dictionary:
    var entry := item(id)
    var base := GameRules.action_cost(entry["action"])
    var effect: Dictionary = entry["effect"]
    var field: String = effect.keys()[0]
    return {"field": field, "from": int(base[field]), "to": int(effect[field])}

## The action's base cost with every owned tool's override applied.
static func effective_action_cost(action: GameRules.FarmingAction, owned_tools: Array) -> Dictionary:
    var cost := GameRules.action_cost(action)
    var tool := tool_for_action(action, owned_tools)
    if tool != &"":
        var effect: Dictionary = item(tool)["effect"]
        for field in effect:
            cost[field] = int(effect[field])
    return cost

## The owned tool that changes `action`, or &"" when none does.
static func tool_for_action(action: GameRules.FarmingAction, owned_tools: Array) -> StringName:
    for entry in ITEMS:
        if entry.get("action", -1) == action and owned_tools.has(entry["id"]):
            return entry["id"]
    return &""

## What one order takes from the wallet; the first order into an empty parcel
## also pays the delivery fee.
static func order_total(id: StringName, quantity: int, parcel_empty: bool) -> int:
    return price(id) * quantity + (DELIVERY_FEE if parcel_empty else 0)

## What a day's parcel has cost so far, fee included.
static func parcel_paid(parcel: Dictionary) -> int:
    if parcel.is_empty():
        return 0
    var total := DELIVERY_FEE
    for id in parcel:
        total += price(StringName(id)) * int(parcel[id])
    return total

## A copy of `parcel` with StringName keys in catalog order.
static func canonical_parcel(parcel: Dictionary) -> Dictionary:
    var result: Dictionary = {}
    for id in ids():
        var count := int(parcel.get(id, parcel.get(String(id), 0)))
        if count > 0:
            result[id] = count
    return result

## Tool ids as StringNames in catalog order.
static func canonical_tools(tools: Array) -> Array[StringName]:
    var result: Array[StringName] = []
    for id in tool_ids():
        if tools.has(id) or tools.has(String(id)):
            result.append(id)
    return result

static func _index(id: StringName) -> int:
    for index in ITEMS.size():
        if ITEMS[index]["id"] == id:
            return index
    return -1
