class_name ItemRules
extends RefCounted
## The one table of everything the player can hold (HPA-1270). A store (the
## bag or the warehouse) is a map of item id -> count; stacks are worked out
## from the counts at STACK_SIZE apiece, so there are no slot positions to
## manage. Seeds keep their CatalogRules ids and crops their GameRules keys;
## later tickets add furniture as new rows here. Crop prices stay in
## GameRules and CatalogRules. The hills materials (HPA-1273) carry their own
## name, icon and note, and cannot be sold; the workbench goods (HPA-1274)
## carry theirs plus the `value` the shipping bin pays. The eight furniture
## pieces (HPA-1275) carry a `size` (the floor cells they cover, x by y), a
## `flat` flag (only the tatami mat, which lies under the farmer's feet), a
## `low` flag (the pieces too low to hide him, which never fade), and the
## world cutout shares their icon's name; they cannot be sold. Every sellable item
## (the crops, then the goods) has one count in the shipping tallies, and
## `shipment_payout()` prices them. Stateless.

enum ItemType { SEED, CROP, MATERIAL, GOODS, FURNITURE }
enum SortOrder { TYPE, COUNT, VALUE, NAME }

const STACK_SIZE := 99
const BAG_STACKS := 40
## The warehouse's size per shelf level (HPA-1274): it starts at 100 stacks
## and the workbench's Warehouse shelves raise it three times.
const WAREHOUSE_SIZES: Array[int] = [100, 150, 200, 300]

## Persisted spelling of each SortOrder (UiSettings), and its chip caption.
const SORT_KEYS: Array[StringName] = [&"type", &"count", &"value", &"name"]
const SORT_NAMES: Array[String] = ["Type", "Count", "Value", "Name"]
## One caption per ItemType; English source text, views translate it.
const TYPE_NAMES: Array[String] = ["Seeds", "Crop", "Material", "Goods", "Furniture"]

## Every seed, then every crop, in GameRules.CropKind order, then the hills
## materials in GatherRules.SpotKind order, then the workbench goods and the
## furniture in CraftRules order. `icon` names `ui/icons/<icon>.png`, and a
## furniture piece is drawn from `world-v2/cutouts/<icon>.png`.
const ITEMS: Array[Dictionary] = [
    {"id": &"turnip_seeds", "type": ItemType.SEED, "crop": GameRules.CropKind.TURNIP},
    {"id": &"potato_seeds", "type": ItemType.SEED, "crop": GameRules.CropKind.POTATO},
    {"id": &"pumpkin_seeds", "type": ItemType.SEED, "crop": GameRules.CropKind.PUMPKIN},
    {"id": &"komatsuna_seeds", "type": ItemType.SEED, "crop": GameRules.CropKind.KOMATSUNA},
    {"id": &"eggplant_seeds", "type": ItemType.SEED, "crop": GameRules.CropKind.EGGPLANT},
    {"id": &"melon_seeds", "type": ItemType.SEED, "crop": GameRules.CropKind.MELON},
    {"id": &"strawberry_seeds", "type": ItemType.SEED, "crop": GameRules.CropKind.STRAWBERRY},
    {"id": &"tomato_seeds", "type": ItemType.SEED, "crop": GameRules.CropKind.TOMATO},
    {"id": &"corn_seeds", "type": ItemType.SEED, "crop": GameRules.CropKind.CORN},
    {"id": &"sweet_potato_seeds", "type": ItemType.SEED, "crop": GameRules.CropKind.SWEET_POTATO},
    {"id": &"daikon_seeds", "type": ItemType.SEED, "crop": GameRules.CropKind.DAIKON},
    {"id": &"napa_cabbage_seeds", "type": ItemType.SEED, "crop": GameRules.CropKind.NAPA_CABBAGE},
    {"id": &"turnip", "type": ItemType.CROP, "crop": GameRules.CropKind.TURNIP},
    {"id": &"potato", "type": ItemType.CROP, "crop": GameRules.CropKind.POTATO},
    {"id": &"pumpkin", "type": ItemType.CROP, "crop": GameRules.CropKind.PUMPKIN},
    {"id": &"komatsuna", "type": ItemType.CROP, "crop": GameRules.CropKind.KOMATSUNA},
    {"id": &"eggplant", "type": ItemType.CROP, "crop": GameRules.CropKind.EGGPLANT},
    {"id": &"melon", "type": ItemType.CROP, "crop": GameRules.CropKind.MELON},
    {"id": &"strawberry", "type": ItemType.CROP, "crop": GameRules.CropKind.STRAWBERRY},
    {"id": &"tomato", "type": ItemType.CROP, "crop": GameRules.CropKind.TOMATO},
    {"id": &"corn", "type": ItemType.CROP, "crop": GameRules.CropKind.CORN},
    {"id": &"sweet_potato", "type": ItemType.CROP, "crop": GameRules.CropKind.SWEET_POTATO},
    {"id": &"daikon", "type": ItemType.CROP, "crop": GameRules.CropKind.DAIKON},
    {"id": &"napa_cabbage", "type": ItemType.CROP, "crop": GameRules.CropKind.NAPA_CABBAGE},
    {
        "id": &"wood", "type": ItemType.MATERIAL, "name": "Wood", "icon": "wood",
        "note": "Chopped from the cedars in the hills.",
    },
    {
        "id": &"stone", "type": ItemType.MATERIAL, "name": "Stone", "icon": "stone",
        "note": "Mined from the boulders in the hills quarry.",
    },
    {
        "id": &"iron_ore", "type": ItemType.MATERIAL, "name": "Iron ore", "icon": "iron-ore",
        "note": "Mined from the ore veins under the quarry cliff.",
    },
    {
        "id": &"bamboo", "type": ItemType.MATERIAL, "name": "Bamboo", "icon": "bamboo",
        "note": "Cut from the bamboo grove in the hills.",
    },
    {
        "id": &"reed", "type": ItemType.MATERIAL, "name": "Reed", "icon": "reed",
        "note": "Cut from the reed beds around the hills pond.",
    },
    {
        "id": &"clay", "type": ItemType.MATERIAL, "name": "Clay", "icon": "clay",
        "note": "Dug from the clay bank by the hills pond.",
    },
    {
        "id": &"bamboo_basket", "type": ItemType.GOODS, "name": "Bamboo basket",
        "icon": "bamboo-basket", "value": 2500,
        "note": "Woven at the workbench from bamboo. Sells at the shipping bin.",
    },
    {
        "id": &"charcoal", "type": ItemType.GOODS, "name": "Charcoal",
        "icon": "charcoal", "value": 4500,
        "note": "Burned at the workbench from wood. Sells at the shipping bin.",
    },
    {
        "id": &"clay_pot", "type": ItemType.GOODS, "name": "Clay pot",
        "icon": "clay-pot", "value": 2000,
        "note": "Shaped at the workbench from clay. Sells at the shipping bin.",
    },
    {
        "id": &"tatami_mat", "type": ItemType.FURNITURE, "name": "Tatami mat",
        "icon": "tatami-mat", "size": Vector2i(2, 2), "flat": true,
        "note": "A woven reed mat. It lies flat, so you can walk across it.",
    },
    {
        "id": &"low_table", "type": ItemType.FURNITURE, "name": "Low table",
        "icon": "low-table", "low": true, "size": Vector2i(2, 1), "flat": false,
        "note": "A low wooden table for sitting round. It looks best on a tatami mat.",
    },
    {
        "id": &"floor_cushion", "type": ItemType.FURNITURE, "name": "Floor cushion",
        "icon": "floor-cushion", "low": true, "size": Vector2i(1, 1), "flat": false,
        "note": "A soft cushion for sitting on the floor.",
    },
    {
        "id": &"bamboo_shelf", "type": ItemType.FURNITURE, "name": "Bamboo shelf",
        "icon": "bamboo-shelf", "size": Vector2i(1, 1), "flat": false,
        "note": "A tall bamboo shelf for pots and books.",
    },
    {
        "id": &"paper_lantern", "type": ItemType.FURNITURE, "name": "Paper lantern",
        "icon": "paper-lantern", "size": Vector2i(1, 1), "flat": false,
        "note": "A standing lantern that gives the room a warm glow.",
    },
    {
        "id": &"folding_screen", "type": ItemType.FURNITURE, "name": "Folding screen",
        "icon": "folding-screen", "size": Vector2i(2, 1), "flat": false,
        "note": "A painted folding screen showing a pine and a distant mountain.",
    },
    {
        "id": &"stone_lantern", "type": ItemType.FURNITURE, "name": "Stone lantern",
        "icon": "stone-lantern", "low": true, "size": Vector2i(1, 1), "flat": false,
        "note": "A small stone lantern, just like the ones in the yard.",
    },
    {
        "id": &"clay_brazier", "type": ItemType.FURNITURE, "name": "Clay brazier",
        "icon": "clay-brazier", "low": true, "size": Vector2i(1, 1), "flat": false,
        "note": "A clay pot of warm coals to keep the room cosy.",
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
    assert(index >= 0, "unknown item: %s" % id)
    return ITEMS[index]

static func type_of(id: StringName) -> ItemType:
    return item(id)["type"]

## The crop a seed grows or a crop is, or -1 for an item with no crop.
static func crop_for(id: StringName) -> int:
    return int(item(id).get("crop", -1))

static func seed_item(kind: GameRules.CropKind) -> StringName:
    return _find(ItemType.SEED, kind)

static func crop_item(kind: GameRules.CropKind) -> StringName:
    return _find(ItemType.CROP, kind)

## What the shipping bin pays for one, or -1 when it cannot be sold.
static func sale_value(id: StringName) -> int:
    var entry := item(id)
    if entry["type"] == ItemType.CROP:
        return GameRules.sale_value(crop_for(id))
    return int(entry.get("value", -1))

static func is_sellable(id: StringName) -> bool:
    return sale_value(id) >= 0

static func is_furniture(id: StringName) -> bool:
    return has_item(id) and type_of(id) == ItemType.FURNITURE

## Every furniture piece, in table order.
static func furniture_ids() -> Array[StringName]:
    var result: Array[StringName] = []
    for entry in ITEMS:
        if entry["type"] == ItemType.FURNITURE:
            result.append(entry["id"])
    return result

## The floor cells a piece covers (x by y, unflipped).
static func furniture_size(id: StringName) -> Vector2i:
    return item(id)["size"]

## Whether a piece lies flat on the floor (the tatami mat): the farmer
## walks over it and a standing piece may sit on it.
static func is_flat(id: StringName) -> bool:
    return bool(item(id).get("flat", false))

## Whether a standing piece is too low to hide the farmer (the cushion, the
## low table, the brazier and the stone lantern, as the town's LOW_ART
## props): it never fades however it sits against him.
static func is_low(id: StringName) -> bool:
    return bool(item(id).get("low", false))

## The world cutout a furniture piece is drawn with: the cutout of its icon's name.
static func furniture_art_path(id: StringName) -> String:
    return "res://assets/sprites/world-v2/cutouts/%s.png" % item(id)["icon"]

## Every item the shipping bin buys, in table order: the crops, then the goods.
static func sellable_ids() -> Array[StringName]:
    var result: Array[StringName] = []
    for entry in ITEMS:
        if is_sellable(entry["id"]):
            result.append(entry["id"])
    return result

## Item id -> 0 for every sellable item: an empty shipping tally.
static func empty_sellable_counts() -> Dictionary:
    var result: Dictionary = {}
    for id in sellable_ids():
        result[id] = 0
    return result

## What a shipping tally (sellable id -> count) pays: one line per item
## shipped, in table order, and the total.
static func shipment_payout(counts: Dictionary) -> Dictionary:
    var lines: Array[Dictionary] = []
    var total := 0
    for id in sellable_ids():
        var quantity := count_in(counts, id)
        assert(quantity >= 0)
        if quantity == 0:
            continue
        var amount := quantity * sale_value(id)
        lines.append({"item": id, "quantity": quantity, "amount": amount})
        total += amount
    return {"lines": lines, "total": total}

## How many items a shipping tally holds in all.
static func total_count(counts: Dictionary) -> int:
    var total := 0
    for id in counts:
        total += int(counts[id])
    return total

## The warehouse's stack limit at shelf `level`.
static func warehouse_stacks(level: int) -> int:
    return WAREHOUSE_SIZES[clampi(level, 0, WAREHOUSE_SIZES.size() - 1)]

## The highest shelf level.
static func max_warehouse_level() -> int:
    return WAREHOUSE_SIZES.size() - 1

## English source text; views translate the crop name inside it.
static func display_name(id: StringName) -> String:
    var entry := item(id)
    if entry.has("name"):
        return String(entry["name"])
    var crop_name := GameRules.crop_display_name(crop_for(id))
    return "%s seeds" % crop_name if type_of(id) == ItemType.SEED else crop_name

static func icon_path(id: StringName) -> String:
    var entry := item(id)
    if entry.has("icon"):
        return "res://assets/ui/icons/%s.png" % entry["icon"]
    if type_of(id) == ItemType.SEED:
        return CatalogRules.icon_path(id)
    return "res://assets/ui/crops/%s.png" % GameRules.crop_slug(crop_for(id))

## English source text for the Bag detail card.
static func note(id: StringName) -> String:
    var entry := item(id)
    if entry.has("note"):
        return String(entry["note"])
    return GameRules.crop_note(crop_for(id))

## The bag a new run starts with.
static func starting_bag() -> Dictionary:
    var counts := GameRules.starting_seed_counts()
    var bag: Dictionary = {}
    for kind in range(GameRules.CropKind.size()):
        bag[seed_item(kind)] = counts[kind]
    return canonical(bag)

## Stacks `count` of one item fills.
static func stacks_for(count: int) -> int:
    return (maxi(count, 0) + STACK_SIZE - 1) / STACK_SIZE

static func stacks_used(store: Dictionary) -> int:
    var total := 0
    for id in store:
        total += stacks_for(int(store[id]))
    return total

## The most of `id` that `store` takes without opening a stack past `limit`.
## A store already over its limit (an overflowed parcel) can still top up a
## stack it holds, but never opens a new one.
static func room_for(store: Dictionary, id: StringName, limit: int) -> int:
    var held := count_in(store, id)
    var others := stacks_used(store) - stacks_for(held)
    var cap := maxi(limit, others + stacks_for(held))
    return maxi(0, (cap - others) * STACK_SIZE - held)

static func fits(store: Dictionary, id: StringName, quantity: int, limit: int) -> bool:
    return quantity <= room_for(store, id, limit)

static func count_in(store: Dictionary, id: StringName) -> int:
    return int(store.get(id, store.get(String(id), 0)))

## A copy of `store` with `quantity` more of `id`, limits unchecked.
static func added(store: Dictionary, id: StringName, quantity: int) -> Dictionary:
    var result := store.duplicate()
    result[id] = count_in(store, id) + quantity
    return canonical(result)

## A copy of `store` with `quantity` fewer of `id`; the caller checks the count.
static func removed(store: Dictionary, id: StringName, quantity: int) -> Dictionary:
    assert(count_in(store, id) >= quantity)
    return added(store, id, -quantity)

## A copy of `store` with StringName keys in table order and zero rows dropped.
static func canonical(store: Dictionary) -> Dictionary:
    var result: Dictionary = {}
    for id in ids():
        var count := count_in(store, id)
        if count > 0:
            result[id] = count
    return result

## Crop key -> count of one item type in `store`, every crop present: the
## seed and harvested views older panels read from the snapshot.
static func crop_counts(store: Dictionary, type: ItemType) -> Dictionary:
    var result: Dictionary = {}
    for kind in range(GameRules.CropKind.size()):
        result[GameRules.crop_key(kind)] = count_in(store, _find(type, kind))
    return result

## One `{"item", "count"}` per stack of `store`, in `order`: an item past
## STACK_SIZE splits into full stacks then its remainder. Ties fall back to
## table order. `names` (id -> shown name) orders NAME; it defaults to the
## English source names. Unsellable items go last by VALUE.
static func sorted_stacks(store: Dictionary, order: SortOrder, names: Dictionary = {}) -> Array[Dictionary]:
    var stacks: Array[Dictionary] = []
    for id in canonical(store):
        var count := count_in(store, id)
        var rank := _index(id)
        var name: String = names.get(id, display_name(id))
        var ordinal := 0
        while count > 0:
            var size := mini(count, STACK_SIZE)
            stacks.append({"item": id, "count": size, "_rank": rank, "_ordinal": ordinal, "_name": name})
            count -= size
            ordinal += 1
    stacks.sort_custom(_before.bind(order))
    for stack in stacks:
        stack.erase("_rank")
        stack.erase("_ordinal")
        stack.erase("_name")
    return stacks

static func next_sort(order: SortOrder) -> SortOrder:
    return ((int(order) + 1) % SortOrder.size()) as SortOrder

static func _before(a: Dictionary, b: Dictionary, order: SortOrder) -> bool:
    match order:
        SortOrder.TYPE:
            var a_type := type_of(a["item"])
            var b_type := type_of(b["item"])
            if a_type != b_type:
                return a_type < b_type
        SortOrder.COUNT:
            if a["count"] != b["count"]:
                return a["count"] > b["count"]
        SortOrder.VALUE:
            var a_value := sale_value(a["item"])
            var b_value := sale_value(b["item"])
            if a_value != b_value:
                return a_value > b_value
        SortOrder.NAME:
            if a["_name"] != b["_name"]:
                return String(a["_name"]).naturalnocasecmp_to(b["_name"]) < 0
    if a["_rank"] != b["_rank"]:
        return a["_rank"] < b["_rank"]
    return a["_ordinal"] < b["_ordinal"]

static func _find(type: ItemType, kind: int) -> StringName:
    for entry in ITEMS:
        if entry["type"] == type and int(entry.get("crop", -1)) == kind:
            return entry["id"]
    assert(false, "no item of type %d for crop %d" % [type, kind])
    return &""

static func _index(id: StringName) -> int:
    for index in ITEMS.size():
        if ITEMS[index]["id"] == id:
            return index
    return -1
