class_name CraftRules
extends RefCounted
## The workbench recipe table (HPA-1274): one row per recipe, in the order
## the workbench lists them. A recipe makes goods (into the bag, or the
## warehouse when the bag is full), a tool (into `owned_tools`, where it
## lowers a hills action's cost at `CatalogRules.effective_action_cost()`),
## or the next warehouse size. Furniture (HPA-1275) is made like goods but
## cannot be sold: it is placed in the farmhouse. The workbench counts
## materials in the bag and the warehouse together and takes them from the
## bag first. Crafting costs game time and no stamina. Every number is a
## first guess. Stateless.

enum Kind { GOODS, TOOL, UPGRADE, FURNITURE }

## `id` is the item or tool it makes (ItemRules goods, CatalogRules tools);
## the upgrade's `steps` hold one cost per size it grows to, in
## ItemRules.WAREHOUSE_SIZES order.
const RECIPES: Array[Dictionary] = [
    {"id": &"bamboo_basket", "kind": Kind.GOODS, "minutes": 30, "needs": {&"bamboo": 4}},
    {"id": &"charcoal", "kind": Kind.GOODS, "minutes": 30, "needs": {&"wood": 3}},
    {"id": &"clay_pot", "kind": Kind.GOODS, "minutes": 30, "needs": {&"clay": 3}},
    {
        "id": &"sharp_axe", "kind": Kind.TOOL, "minutes": 60,
        "needs": {&"iron_ore": 3, &"wood": 2},
    },
    {
        "id": &"sturdy_pickaxe", "kind": Kind.TOOL, "minutes": 60,
        "needs": {&"iron_ore": 4, &"wood": 2},
    },
    {
        "id": &"warehouse_shelves", "kind": Kind.UPGRADE, "minutes": 120,
        "name": "Warehouse shelves",
        "steps": [
            {"needs": {&"wood": 20, &"stone": 15}, "money": 20000},
            {"needs": {&"wood": 30, &"stone": 25}, "money": 40000},
            {"needs": {&"wood": 45, &"stone": 35}, "money": 80000},
        ],
    },
    {"id": &"tatami_mat", "kind": Kind.FURNITURE, "minutes": 30, "needs": {&"reed": 6}},
    {"id": &"low_table", "kind": Kind.FURNITURE, "minutes": 30, "needs": {&"wood": 6}},
    {"id": &"floor_cushion", "kind": Kind.FURNITURE, "minutes": 30, "needs": {&"reed": 3}},
    {
        "id": &"bamboo_shelf", "kind": Kind.FURNITURE, "minutes": 30,
        "needs": {&"bamboo": 6, &"wood": 2},
    },
    {
        "id": &"paper_lantern", "kind": Kind.FURNITURE, "minutes": 30,
        "needs": {&"wood": 2, &"bamboo": 2},
    },
    {
        "id": &"folding_screen", "kind": Kind.FURNITURE, "minutes": 30,
        "needs": {&"wood": 4, &"bamboo": 2},
    },
    {"id": &"stone_lantern", "kind": Kind.FURNITURE, "minutes": 30, "needs": {&"stone": 8}},
    {
        "id": &"clay_brazier", "kind": Kind.FURNITURE, "minutes": 30,
        "needs": {&"clay": 4, &"stone": 2},
    },
]
## Caption per Kind; English source text, views translate it.
const KIND_NAMES: Array[String] = ["Goods", "Tool", "Upgrade", "Furniture"]

static func ids() -> Array[StringName]:
    var result: Array[StringName] = []
    for entry in RECIPES:
        result.append(entry["id"])
    return result

static func has_recipe(id: StringName) -> bool:
    return _index(id) >= 0

static func recipe(id: StringName) -> Dictionary:
    var index := _index(id)
    assert(index >= 0, "unknown recipe: %s" % id)
    return RECIPES[index]

static func kind(id: StringName) -> Kind:
    return recipe(id)["kind"]

## Game minutes one craft takes.
static func minutes(id: StringName) -> int:
    return int(recipe(id)["minutes"])

## Whether a recipe makes items for the bag (goods and furniture) rather than
## a tool or the upgrade.
static func makes_items(id: StringName) -> bool:
    return kind(id) == Kind.GOODS or kind(id) == Kind.FURNITURE

## Whether one confirm may make several: only recipes that make items do.
static func takes_quantity(id: StringName) -> bool:
    return makes_items(id)

## The upgrade's step from shelf `level` to the next, or {} at full size.
static func upgrade_step(level: int) -> Dictionary:
    var steps: Array = recipe(&"warehouse_shelves")["steps"]
    return steps[level] if level >= 0 and level < steps.size() else {}

## Materials one craft takes (item id -> count). The upgrade's are its next
## step's, and none at full size.
static func needs(id: StringName, warehouse_level: int) -> Dictionary:
    var entry := recipe(id)
    if entry["kind"] == Kind.UPGRADE:
        return upgrade_step(warehouse_level).get("needs", {}).duplicate()
    return (entry["needs"] as Dictionary).duplicate()

## Money one craft takes: only the upgrade costs cash.
static func money(id: StringName, warehouse_level: int) -> int:
    if kind(id) != Kind.UPGRADE:
        return 0
    return int(upgrade_step(warehouse_level).get("money", 0))

## How many of `item_id` the workbench sees: the bag and the warehouse.
static func held(bag: Dictionary, warehouse: Dictionary, item_id: StringName) -> int:
    return ItemRules.count_in(bag, item_id) + ItemRules.count_in(warehouse, item_id)

## The most crafts the held materials and money pay for. Tools and the
## upgrade make one at a time, and a full-size warehouse has no step left.
static func affordable(
    id: StringName, bag: Dictionary, warehouse: Dictionary, wallet: int, warehouse_level: int
) -> int:
    if kind(id) == Kind.UPGRADE and upgrade_step(warehouse_level).is_empty():
        return 0
    var result := 1 if not takes_quantity(id) else ItemRules.STACK_SIZE * ItemRules.BAG_STACKS
    var materials := needs(id, warehouse_level)
    for item_id in materials:
        result = mini(result, held(bag, warehouse, item_id) / int(materials[item_id]))
    var cash := money(id, warehouse_level)
    if cash > 0:
        result = mini(result, wallet / cash)
    return result

## Whether a recipe has nothing left to make: a tool already owned, or the
## warehouse at full size.
static func is_finished(id: StringName, warehouse_level: int, owned_tools: Array) -> bool:
    match kind(id):
        Kind.TOOL:
            return CatalogRules.canonical_tools(owned_tools).has(id)
        Kind.UPGRADE:
            return warehouse_level >= ItemRules.max_warehouse_level()
    return false

## The most crafts the workbench can make now: what the materials and money
## pay for within `minutes_left` before the cutoff, and none once the recipe
## is finished. The session's guards refuse anything past it.
static func max_crafts(
    id: StringName,
    bag: Dictionary,
    warehouse: Dictionary,
    wallet: int,
    warehouse_level: int,
    owned_tools: Array,
    minutes_left: int,
) -> int:
    if is_finished(id, warehouse_level, owned_tools):
        return 0
    return mini(
        maxi(0, minutes_left) / minutes(id),
        affordable(id, bag, warehouse, wallet, warehouse_level),
    )

## The bag and warehouse after `times` crafts' materials are taken, bag
## first; the caller has checked there are enough.
static func take_materials(
    id: StringName, times: int, bag: Dictionary, warehouse: Dictionary, warehouse_level: int
) -> Dictionary:
    var materials := needs(id, warehouse_level)
    var next_bag := bag.duplicate()
    var next_warehouse := warehouse.duplicate()
    for item_id in materials:
        var owed := int(materials[item_id]) * times
        var from_bag := mini(owed, ItemRules.count_in(next_bag, item_id))
        next_bag = ItemRules.removed(next_bag, item_id, from_bag)
        next_warehouse = ItemRules.removed(next_warehouse, item_id, owed - from_bag)
    return {"bag": next_bag, "warehouse": next_warehouse}

## English source text; views translate it.
static func display_name(id: StringName) -> String:
    var entry := recipe(id)
    match entry["kind"]:
        Kind.GOODS, Kind.FURNITURE:
            return ItemRules.display_name(id)
        Kind.TOOL:
            return CatalogRules.display_name(id)
    return String(entry["name"])

## The icon for an item or tool recipe; the upgrade draws the storehouse.
static func icon_path(id: StringName) -> String:
    match kind(id):
        Kind.GOODS, Kind.FURNITURE:
            return ItemRules.icon_path(id)
        Kind.TOOL:
            return CatalogRules.icon_path(id)
    return ""

static func _index(id: StringName) -> int:
    for index in RECIPES.size():
        if RECIPES[index]["id"] == id:
            return index
    return -1
