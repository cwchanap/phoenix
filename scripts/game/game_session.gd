class_name GameSession
extends RefCounted

const FARMING_ACTION_CODES := {
    GameRules.FarmingAction.HOE: GameRules.CommandCode.SOIL_TILLED,
    GameRules.FarmingAction.SEEDS: GameRules.CommandCode.CROP_PLANTED,
    GameRules.FarmingAction.WATERING_CAN: GameRules.CommandCode.CROP_WATERED,
    GameRules.FarmingAction.HANDS: GameRules.CommandCode.CROP_HARVESTED,
    GameRules.FarmingAction.CHOP: GameRules.CommandCode.MATERIAL_GATHERED,
    GameRules.FarmingAction.MINE: GameRules.CommandCode.MATERIAL_GATHERED,
    GameRules.FarmingAction.CUT: GameRules.CommandCode.MATERIAL_GATHERED,
    GameRules.FarmingAction.DIG: GameRules.CommandCode.MATERIAL_GATHERED,
}

## The one running day counter: 1 is 1 March, Year 1 (CalendarRules).
var _day: int = 1
var _time_minutes: int = GameRules.DAY_START_MINUTES
var _stamina: int = GameRules.MAX_STAMINA
var _weather: GameRules.Weather = GameRules.Weather.SUNNY
## This month's weather, one entry per day so far: it restarts each month.
var _weather_history: Array[StringName] = [GameRules.weather_key(GameRules.Weather.SUNNY)]
var _selected_seed: GameRules.CropKind = GameRules.CropKind.TURNIP
var _money: int = GameRules.STARTING_MONEY
## The bag and the warehouse (HPA-1270): item id -> count, canonical.
var _bag: Dictionary = ItemRules.starting_bag()
var _warehouse: Dictionary = {}
var _pending_shipment_counts: Array[int] = GameRules.empty_crop_counts()
var _shipped_counts: Array[int] = GameRules.empty_crop_counts()
## Crops shipped (settled) this month, for the month-end report.
var _month_shipped_counts: Array[int] = GameRules.empty_crop_counts()
var _intro_acknowledged := false
var _tutorial_progress: Dictionary = ContentRules.initial_tutorial_progress()
var _owned_tools: Array[StringName] = []
## Today's Kumo Mart parcel: item id -> quantity, paid and delivered overnight.
var _parcel: Dictionary = {}
var _farm: Array[Dictionary] = []
var _farm_index_by_cell: Dictionary = {}
## One entry per HillsContract spot, in its order: the hits it has left and,
## once used up, the nights until it grows back (HPA-1273).
var _spots: Array[Dictionary] = []
var _relationships: Array[Dictionary] = []
var _pending_morning_summary: Variant = null
var _location := GameRules.MapId.FARM
var _weather_roll: Callable

func _init(weather_roll: Callable = Callable()) -> void:
    _weather_roll = weather_roll if weather_roll.is_valid() else Callable(self, "_default_weather_roll")
    for cell in WorldContract.farm_cells():
        _farm.append({"cell": cell, "tilled": false, "crop": null})
    _rebuild_farm_index()
    for index in HillsContract.spot_count():
        _spots.append({
            "cell": HillsContract.spot_cell(index),
            "hits_left": GatherRules.hits(HillsContract.spot_kind(index)),
            "regrow_nights": 0,
        })
    for _id in VillagerRules.VillagerId.size():
        _relationships.append({
            "points": 0,
            "talked_today": false,
            "gifted_today": false,
            "close_friend_dialogue_seen": false,
        })

func _default_weather_roll() -> float:
    return randf()

func state() -> Dictionary:
    return {
        "day": _day,
        "time_minutes": _time_minutes,
        "stamina": _stamina,
        "weather": GameRules.weather_key(_weather),
        "weather_history": _weather_history.duplicate(),
        "selected_seed": GameRules.crop_key(_selected_seed),
        "money": _money,
        "bag": _bag.duplicate(),
        "warehouse": _warehouse.duplicate(),
        "pending_shipment": _counts_snapshot(_pending_shipment_counts),
        "farm": _farm_snapshot(),
        "spots": _spots.duplicate(true),
        "pending_morning_summary": _pending_morning_summary,
        "relationships": _relationships_state(),
        "intro_acknowledged": _intro_acknowledged,
        "tutorial": _tutorial_progress.duplicate(true),
        "shipped": _counts_snapshot(_shipped_counts),
        "month_shipped": _counts_snapshot(_month_shipped_counts),
        "owned_tools": _owned_tools.duplicate(),
        "parcel": _parcel.duplicate(),
    }.duplicate(true)

func snapshot() -> Dictionary:
    var state_result := state()
    var result: Dictionary = {
        "day": state_result["day"],
        "time_minutes": state_result["time_minutes"],
        "stamina": state_result["stamina"],
        "max_stamina": GameRules.MAX_STAMINA,
        "weather": state_result["weather"],
        "weather_history": state_result["weather_history"],
        "selected_seed": state_result["selected_seed"],
        "money": state_result["money"],
        "bag": state_result["bag"],
        "warehouse": state_result["warehouse"],
        # Crop key -> count views of the bag for the seed card, shop,
        # shipping and gift lists; the bag map stays the one source.
        "seeds": ItemRules.crop_counts(_bag, ItemRules.ItemType.SEED),
        "harvested": ItemRules.crop_counts(_bag, ItemRules.ItemType.CROP),
        "pending_shipment": state_result["pending_shipment"],
        "farm": state_result["farm"],
        "spots": state_result["spots"],
        "pending_morning_summary": state_result["pending_morning_summary"],
        "relationships": state_result["relationships"],
        "intro_acknowledged": state_result["intro_acknowledged"],
        "tutorial": state_result["tutorial"],
        "shipped": state_result["shipped"],
        "month_shipped": state_result["month_shipped"],
        "owned_tools": state_result["owned_tools"],
        "parcel": state_result["parcel"],
        "location": _location,
    }
    for id in range(VillagerRules.VillagerId.size()):
        var key := VillagerRules.villager_key(id)
        var relationship: Dictionary = result["relationships"][key]
        relationship["level"] = VillagerRules.relationship_key(
            VillagerRules.relationship_level(int(relationship["points"]))
        )
    return result

func restore_state(candidate: Dictionary) -> bool:
    if SessionStateValidator.state_error(candidate) != "":
        return false

    var weather_history: Array[StringName] = []
    for weather_value in candidate["weather_history"]:
        var weather_key := StringName(weather_value)
        var weather_index := GameRules.WEATHER_KEYS.find(weather_key)
        weather_history.append(GameRules.WEATHER_KEYS[weather_index])
    var tutorial_progress := {}
    for id in ContentRules.tutorial_keys():
        var field := SessionStateValidator.named_dictionary_value(candidate["tutorial"], id, "tutorial %s" % id)
        if not bool(field["ok"]):
            push_error(String(field["error"]))
            return false
        tutorial_progress[id] = bool(field["value"])
    var pending_shipment_counts: Variant = _counts_array(candidate["pending_shipment"])
    var shipped_counts: Variant = _counts_array(candidate["shipped"])
    var month_shipped_counts: Variant = _counts_array(candidate["month_shipped"])
    var farm: Variant = _farm_array(candidate["farm"])
    var spots := _spots_array(candidate["spots"])
    var relationships: Variant = _relationship_array(candidate["relationships"])
    if (
        pending_shipment_counts == null or shipped_counts == null
        or month_shipped_counts == null or farm == null or relationships == null
    ):
        return false
    var pending_morning_summary: Variant = null
    if candidate["pending_morning_summary"] != null:
        var summary: Dictionary = candidate["pending_morning_summary"].duplicate(true)
        var next_weather := StringName(summary["next_weather"])
        summary["next_weather"] = GameRules.WEATHER_KEYS[
            GameRules.WEATHER_KEYS.find(next_weather)
        ]
        var shipments: Array = summary["shipments"]
        for line_value in shipments:
            var line: Dictionary = line_value
            var crop := StringName(line["crop"])
            line["crop"] = GameRules.CROP_KEYS[GameRules.CROP_KEYS.find(crop)]
        for line_value in summary["delivered"]:
            var line: Dictionary = line_value
            line["item"] = StringName(line["item"])
            line["quantity"] = int(line["quantity"])
            line["warehoused"] = int(line["warehoused"])
        if summary["month_shipped"] != null:
            summary["month_shipped"] = _counts_snapshot(_counts_array(summary["month_shipped"]))
        pending_morning_summary = summary

    _day = int(candidate["day"])
    _time_minutes = int(candidate["time_minutes"])
    _stamina = int(candidate["stamina"])
    _weather = GameRules.WEATHER_KEYS.find(StringName(candidate["weather"]))
    _weather_history = weather_history
    _selected_seed = GameRules.CROP_KEYS.find(StringName(candidate["selected_seed"]))
    _money = int(candidate["money"])
    _bag = ItemRules.canonical(candidate["bag"])
    _warehouse = ItemRules.canonical(candidate["warehouse"])
    _pending_shipment_counts = pending_shipment_counts
    _intro_acknowledged = bool(candidate["intro_acknowledged"])
    _tutorial_progress = tutorial_progress
    _shipped_counts = shipped_counts
    _month_shipped_counts = month_shipped_counts
    _owned_tools = CatalogRules.canonical_tools(candidate["owned_tools"])
    _parcel = CatalogRules.canonical_parcel(candidate["parcel"])
    _farm = farm
    _rebuild_farm_index()
    _spots = spots
    _relationships = relationships
    _pending_morning_summary = pending_morning_summary
    _location = GameRules.MapId.FARM
    return true

func day() -> int:
    return _day

func selected_seed() -> GameRules.CropKind:
    return _selected_seed

func select_seed(kind: GameRules.CropKind) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    _selected_seed = kind
    return GameRules.CommandCode.SEED_SELECTED

func apply_target_action(target_cell: Variant) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    var action: Variant = _action_for_target(target_cell)
    if action == null:
        return _no_action_failure(target_cell)
    var commands := {
        GameRules.FarmingAction.HOE: hoe,
        GameRules.FarmingAction.SEEDS: plant,
        GameRules.FarmingAction.WATERING_CAN: water,
        GameRules.FarmingAction.HANDS: harvest,
        GameRules.FarmingAction.CHOP: gather,
        GameRules.FarmingAction.MINE: gather,
        GameRules.FarmingAction.CUT: gather,
        GameRules.FarmingAction.DIG: gather,
    }
    assert(commands.has(action), "unsupported farming action")
    return (commands[action] as Callable).call(target_cell)

func preview_target_action(target_cell: Variant) -> Dictionary:
    var action: Variant = _action_for_target(target_cell)
    var failure := _active_day_failure()
    if failure == -1:
        if action == null:
            failure = _no_action_failure(target_cell)
        else:
            failure = _failure_for(action, target_cell)
    var code := GameRules.CommandCode.NO_TARGET
    if failure != -1:
        code = failure
    else:
        code = FARMING_ACTION_CODES[action]
    return {
        "code": code,
        "action": action,
        "crop": null if action == null else _preview_crop(target_cell, action),
        "cost": {} if action == null else _cost_for(action),
        "spot": _preview_spot(target_cell),
    }

## The faced hills spot for the gathering prompt: its kind, which hit this
## is of how many, and the nights until a used-up one grows back. Null off
## a spot.
func _preview_spot(target_cell: Variant) -> Variant:
    var index := _spot_index(target_cell)
    if index == -1:
        return null
    var kind := HillsContract.spot_kind(index)
    var spot: Dictionary = _spots[index]
    return {
        "kind": kind,
        "hit": GatherRules.hits(kind) - int(spot["hits_left"]) + 1,
        "hits": GatherRules.hits(kind),
        "regrow_nights": int(spot["regrow_nights"]),
    }

func _action_for_target(target_cell: Variant) -> Variant:
    var spot := _spot_index(target_cell)
    if spot != -1:
        return GatherRules.action(HillsContract.spot_kind(spot))
    var index := _farm_index(target_cell)
    if index == -1:
        return null
    var tile: Dictionary = _farm[index]
    if tile["crop"] == null:
        return GameRules.FarmingAction.SEEDS if bool(tile["tilled"]) else GameRules.FarmingAction.HOE
    var crop: Dictionary = tile["crop"]
    var kind: GameRules.CropKind = crop["kind"]
    return (
        GameRules.FarmingAction.HANDS
        if GameRules.is_mature(kind, int(crop["growth"]))
        else GameRules.FarmingAction.WATERING_CAN
    )

func _failure_for(action: GameRules.FarmingAction, target_cell: Variant) -> int:
    match action:
        GameRules.FarmingAction.HOE:
            return _hoe_failure(target_cell)
        GameRules.FarmingAction.SEEDS:
            return _plant_failure(target_cell)
        GameRules.FarmingAction.WATERING_CAN:
            return _water_failure(target_cell)
        GameRules.FarmingAction.HANDS:
            return _harvest_failure(target_cell)
        GameRules.FarmingAction.CHOP, \
        GameRules.FarmingAction.MINE, \
        GameRules.FarmingAction.CUT, \
        GameRules.FarmingAction.DIG:
            return _gather_failure(target_cell)
    assert(false, "unsupported farming action")
    return GameRules.CommandCode.NO_TARGET

func _preview_crop(target_cell: Variant, action: GameRules.FarmingAction) -> Variant:
    match action:
        GameRules.FarmingAction.SEEDS:
            return _selected_seed
        GameRules.FarmingAction.WATERING_CAN, \
        GameRules.FarmingAction.HANDS:
            var index := _farm_index(target_cell)
            if index == -1:
                return null
            var crop: Variant = _farm[index]["crop"]
            return null if crop == null else (crop as Dictionary)["kind"]
        _:
            return null

func _cost_for(action: GameRules.FarmingAction) -> Dictionary:
    return CatalogRules.effective_action_cost(action, _owned_tools)

func _hoe_failure(target_cell: Variant) -> int:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    var target_failure := _target_failure(target_cell)
    if target_failure != -1:
        return target_failure
    var tile: Dictionary = _farm[_farm_index(target_cell)]
    if tile["crop"] != null:
        return GameRules.CommandCode.CROP_PRESENT
    if bool(tile["tilled"]):
        return GameRules.CommandCode.ALREADY_TILLED
    var budget := GameRules.evaluate_action_budget(
        _time_minutes,
        _stamina,
        _cost_for(GameRules.FarmingAction.HOE),
    )
    return -1 if bool(budget["ok"]) else int(budget["code"])

func _plant_failure(target_cell: Variant) -> int:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    var target_failure := _target_failure(target_cell)
    if target_failure != -1:
        return target_failure
    var tile: Dictionary = _farm[_farm_index(target_cell)]
    if not bool(tile["tilled"]):
        return GameRules.CommandCode.SOIL_UNTILLED
    if tile["crop"] != null:
        return GameRules.CommandCode.CROP_PRESENT
    if _bag_count(ItemRules.seed_item(_selected_seed)) == 0:
        return GameRules.CommandCode.NO_SELECTED_SEEDS
    if not GameRules.grows_on(_selected_seed, _day):
        return GameRules.CommandCode.OUT_OF_SEASON
    var budget := GameRules.evaluate_action_budget(
        _time_minutes,
        _stamina,
        _cost_for(GameRules.FarmingAction.SEEDS),
    )
    return -1 if bool(budget["ok"]) else int(budget["code"])

func _water_failure(target_cell: Variant) -> int:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    var target_failure := _target_failure(target_cell)
    if target_failure != -1:
        return target_failure
    var tile: Dictionary = _farm[_farm_index(target_cell)]
    if tile["crop"] == null:
        return GameRules.CommandCode.NO_CROP
    var crop: Dictionary = tile["crop"]
    var kind: GameRules.CropKind = crop["kind"]
    if GameRules.is_mature(kind, int(crop["growth"])):
        return GameRules.CommandCode.CROP_MATURE
    if _weather == GameRules.Weather.RAINY:
        return GameRules.CommandCode.RAIN_WATERS_CROPS
    if bool(crop["watered_today"]):
        return GameRules.CommandCode.ALREADY_WATERED
    var budget := GameRules.evaluate_action_budget(
        _time_minutes,
        _stamina,
        _cost_for(GameRules.FarmingAction.WATERING_CAN),
    )
    return -1 if bool(budget["ok"]) else int(budget["code"])

func _harvest_failure(target_cell: Variant) -> int:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    var target_failure := _target_failure(target_cell)
    if target_failure != -1:
        return target_failure
    var tile: Dictionary = _farm[_farm_index(target_cell)]
    if tile["crop"] == null:
        return GameRules.CommandCode.NO_CROP
    var crop: Dictionary = tile["crop"]
    var kind: GameRules.CropKind = crop["kind"]
    if not GameRules.is_mature(kind, int(crop["growth"])):
        return GameRules.CommandCode.CROP_IMMATURE
    if not _bag_fits(ItemRules.crop_item(kind), 1):
        return GameRules.CommandCode.BAG_FULL
    var budget := GameRules.evaluate_action_budget(
        _time_minutes,
        _stamina,
        _cost_for(GameRules.FarmingAction.HANDS),
    )
    return -1 if bool(budget["ok"]) else int(budget["code"])

func hoe(target_cell: Variant) -> GameRules.CommandCode:
    var failure := _hoe_failure(target_cell)
    if failure != -1:
        return failure
    var index := _farm_index(target_cell)
    var tile: Dictionary = _farm[index]

    var budget := GameRules.evaluate_action_budget(
        _time_minutes,
        _stamina,
        _cost_for(GameRules.FarmingAction.HOE),
    )
    if not bool(budget["ok"]):
        return budget["code"]

    tile["tilled"] = true
    _farm[index] = tile
    _commit_budget(budget)
    return _commit(GameRules.CommandCode.SOIL_TILLED)

func plant(target_cell: Variant) -> GameRules.CommandCode:
    var failure := _plant_failure(target_cell)
    if failure != -1:
        return failure
    var index := _farm_index(target_cell)
    var tile: Dictionary = _farm[index]

    var budget := GameRules.evaluate_action_budget(
        _time_minutes,
        _stamina,
        _cost_for(GameRules.FarmingAction.SEEDS),
    )
    if not bool(budget["ok"]):
        return budget["code"]

    tile["crop"] = {
        "kind": _selected_seed,
        "growth": 0,
        "dry_nights": 0,
        "watered_today": false,
    }
    _farm[index] = tile
    _bag = ItemRules.removed(_bag, ItemRules.seed_item(_selected_seed), 1)
    _commit_budget(budget)
    return _commit(GameRules.CommandCode.CROP_PLANTED)

func water(target_cell: Variant) -> GameRules.CommandCode:
    var failure := _water_failure(target_cell)
    if failure != -1:
        return failure
    var index := _farm_index(target_cell)
    var tile: Dictionary = _farm[index]

    var budget := GameRules.evaluate_action_budget(
        _time_minutes,
        _stamina,
        _cost_for(GameRules.FarmingAction.WATERING_CAN),
    )
    if not bool(budget["ok"]):
        return budget["code"]

    var crop: Dictionary = tile["crop"]
    crop["dry_nights"] = 0
    crop["watered_today"] = true
    tile["crop"] = crop
    _farm[index] = tile
    _commit_budget(budget)
    return _commit(GameRules.CommandCode.CROP_WATERED)

func harvest(target_cell: Variant) -> GameRules.CommandCode:
    var failure := _harvest_failure(target_cell)
    if failure != -1:
        return failure
    var index := _farm_index(target_cell)
    var tile: Dictionary = _farm[index]

    var budget := GameRules.evaluate_action_budget(
        _time_minutes,
        _stamina,
        _cost_for(GameRules.FarmingAction.HANDS),
    )
    if not bool(budget["ok"]):
        return budget["code"]

    var crop: Dictionary = tile["crop"]
    var kind: GameRules.CropKind = crop["kind"]
    tile["crop"] = null
    _farm[index] = tile
    _bag = ItemRules.added(_bag, ItemRules.crop_item(kind), 1)
    _commit_budget(budget)
    return _commit(GameRules.CommandCode.CROP_HARVESTED)

## Works the faced hills spot once: the same day rules as farming, so it
## costs its action's minutes and stamina and is refused past the cutoff.
## The material goes into the bag; a full bag refuses with nothing changed.
func _gather_failure(target_cell: Variant) -> int:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if not (target_cell is Vector2i):
        return GameRules.CommandCode.NO_TARGET
    var index := _spot_index(target_cell)
    if index == -1:
        return GameRules.CommandCode.NOTHING_TO_GATHER
    var kind := HillsContract.spot_kind(index)
    if int(_spots[index]["hits_left"]) == 0:
        return GameRules.CommandCode.SPOT_USED_UP
    if not _bag_fits(GatherRules.item(kind), GatherRules.pieces(kind)):
        return GameRules.CommandCode.BAG_FULL
    var budget := GameRules.evaluate_action_budget(
        _time_minutes,
        _stamina,
        _cost_for(GatherRules.action(kind)),
    )
    return -1 if bool(budget["ok"]) else int(budget["code"])

func gather(target_cell: Variant) -> GameRules.CommandCode:
    var failure := _gather_failure(target_cell)
    if failure != -1:
        return failure
    var index := _spot_index(target_cell)
    var kind := HillsContract.spot_kind(index)
    var budget := GameRules.evaluate_action_budget(
        _time_minutes,
        _stamina,
        _cost_for(GatherRules.action(kind)),
    )
    var spot: Dictionary = _spots[index]
    spot["hits_left"] = int(spot["hits_left"]) - 1
    if int(spot["hits_left"]) == 0:
        spot["regrow_nights"] = GatherRules.regrow_nights(kind)
    _bag = ItemRules.added(_bag, GatherRules.item(kind), GatherRules.pieces(kind))
    _commit_budget(budget)
    return _commit(GameRules.CommandCode.MATERIAL_GATHERED)

func buy_seeds(
    kind: GameRules.CropKind,
    quantity: int,
    target_cell: Variant,
) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if (
        _location != GameRules.MapId.TOWN
        or not (target_cell is Vector2i)
        or target_cell != TownContract.SHOP_CELL
    ):
        return GameRules.CommandCode.NOT_AT_SHOP
    if CatalogRules.store_for(CatalogRules.seed_item(kind)) != CatalogRules.Store.SEED_SHOP:
        return GameRules.CommandCode.NOT_SOLD_HERE
    if not CatalogRules.in_stock(CatalogRules.seed_item(kind), _day):
        return GameRules.CommandCode.OUT_OF_SEASON
    if quantity <= 0:
        return GameRules.CommandCode.INVALID_QUANTITY

    var total := GameRules.seed_price(kind) * quantity
    if _money < total:
        return GameRules.CommandCode.INSUFFICIENT_FUNDS
    var seed_id := ItemRules.seed_item(kind)
    if not _bag_fits(seed_id, quantity):
        return GameRules.CommandCode.BAG_FULL

    _money -= total
    _bag = ItemRules.added(_bag, seed_id, quantity)
    return _commit(GameRules.CommandCode.SEEDS_PURCHASED)

## Buys a one-time tool the town Seed Shop sells, at the shop counter.
func buy_tool(item_id: StringName, target_cell: Variant) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if (
        _location != GameRules.MapId.TOWN
        or not (target_cell is Vector2i)
        or target_cell != TownContract.SHOP_CELL
    ):
        return GameRules.CommandCode.NOT_AT_SHOP
    if (
        not CatalogRules.has_item(item_id)
        or CatalogRules.store_for(item_id) != CatalogRules.Store.SEED_SHOP
        or not CatalogRules.is_tool_item(item_id)
    ):
        return GameRules.CommandCode.NOT_SOLD_HERE
    if _owned_tools.has(item_id):
        return GameRules.CommandCode.TOOL_ALREADY_OWNED
    var price := CatalogRules.price(item_id)
    if _money < price:
        return GameRules.CommandCode.INSUFFICIENT_FUNDS

    _money -= price
    _owned_tools = CatalogRules.canonical_tools(_owned_tools + [item_id])
    return _commit(GameRules.CommandCode.TOOL_BOUGHT)

## Orders a Kumo Mart item from the phone: any map, any hour, no clock cost.
## The price leaves the wallet at once, plus the delivery fee when the order
## starts today's parcel; the parcel arrives in the next sleep(). Seeds are
## stocked only in their season; one that is too late to ripen still sells.
func order_online(item_id: StringName, quantity: int) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if (
        not CatalogRules.has_item(item_id)
        or CatalogRules.store_for(item_id) != CatalogRules.Store.KUMO_MART
    ):
        return GameRules.CommandCode.NOT_SOLD_HERE
    if not CatalogRules.in_stock(item_id, _day):
        return GameRules.CommandCode.OUT_OF_SEASON
    var is_tool := CatalogRules.is_tool_item(item_id)
    if quantity <= 0 or (is_tool and quantity != 1):
        return GameRules.CommandCode.INVALID_QUANTITY
    if is_tool and (_owned_tools.has(item_id) or _parcel.has(item_id)):
        return GameRules.CommandCode.TOOL_ALREADY_OWNED
    var total := CatalogRules.order_total(item_id, quantity, _parcel.is_empty())
    if _money < total:
        return GameRules.CommandCode.INSUFFICIENT_FUNDS

    _money -= total
    var parcel := _parcel.duplicate()
    parcel[item_id] = int(parcel.get(item_id, 0)) + quantity
    _parcel = CatalogRules.canonical_parcel(parcel)
    return _commit(GameRules.CommandCode.ORDER_PLACED)

func deposit_crop(
    kind: GameRules.CropKind,
    quantity: int,
    target_cell: Variant,
) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if (
        _location != GameRules.MapId.FARM
        or not (target_cell is Vector2i)
        or target_cell != WorldContract.SHIPPING_CELL
    ):
        return GameRules.CommandCode.NOT_AT_SHIPPING_BIN
    if quantity <= 0:
        return GameRules.CommandCode.INVALID_QUANTITY
    var crop_id := ItemRules.crop_item(kind)
    if _bag_count(crop_id) < quantity:
        return GameRules.CommandCode.INSUFFICIENT_CROPS

    _bag = ItemRules.removed(_bag, crop_id, quantity)
    _pending_shipment_counts[kind] += quantity
    return _commit(GameRules.CommandCode.CROP_DEPOSITED)

## Sends items from the bag to the warehouse: any map, any hour, no clock
## cost. Items top up a stack of their kind before opening a new one.
func send_to_warehouse(item_id: StringName, quantity: int) -> GameRules.CommandCode:
    var failure := _transfer_failure(item_id, quantity, _bag)
    if failure != -1:
        return failure
    if not ItemRules.fits(_warehouse, item_id, quantity, ItemRules.WAREHOUSE_STACKS):
        return GameRules.CommandCode.WAREHOUSE_FULL
    _bag = ItemRules.removed(_bag, item_id, quantity)
    _warehouse = ItemRules.added(_warehouse, item_id, quantity)
    return _commit(GameRules.CommandCode.ITEMS_STORED)

## Brings items from the warehouse back to the bag, only at home (the farm).
func take_from_warehouse(item_id: StringName, quantity: int) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if _location != GameRules.MapId.FARM:
        return GameRules.CommandCode.NOT_AT_HOME
    var failure := _transfer_failure(item_id, quantity, _warehouse)
    if failure != -1:
        return failure
    if not _bag_fits(item_id, quantity):
        return GameRules.CommandCode.BAG_FULL
    _warehouse = ItemRules.removed(_warehouse, item_id, quantity)
    _bag = ItemRules.added(_bag, item_id, quantity)
    return _commit(GameRules.CommandCode.ITEMS_TAKEN)

func _transfer_failure(item_id: StringName, quantity: int, source: Dictionary) -> int:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if not ItemRules.has_item(item_id) or quantity <= 0:
        return GameRules.CommandCode.INVALID_QUANTITY
    if ItemRules.count_in(source, item_id) < quantity:
        return GameRules.CommandCode.INSUFFICIENT_ITEMS
    return -1

func _bag_count(item_id: StringName) -> int:
    return ItemRules.count_in(_bag, item_id)

func _bag_fits(item_id: StringName, quantity: int) -> bool:
    return ItemRules.fits(_bag, item_id, quantity, ItemRules.BAG_STACKS)

func _social_failure(code: GameRules.CommandCode) -> Dictionary:
    return {"code": code, "lines": [], "points_gained": 0, "gift_reaction": &"", "close_friend_sequence": false}

func _social_success(
    code: GameRules.CommandCode,
    lines: Array[String],
    points_gained: int,
    gift_reaction: StringName = &"",
    close_friend_sequence: bool = false,
) -> Dictionary:
    code = _commit(code)
    return {
        "code": code,
        "lines": lines.duplicate(),
        "points_gained": points_gained,
        "gift_reaction": gift_reaction,
        "close_friend_sequence": close_friend_sequence,
    }

func talk_to(
    villager_id: VillagerRules.VillagerId,
) -> Dictionary:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return _social_failure(active_failure)
    if _location != GameRules.MapId.TOWN:
        return _social_failure(GameRules.CommandCode.NOTHING_TO_INTERACT)

    var relationship: Dictionary = _relationships[villager_id]
    var points_gained := 0
    if not bool(relationship["talked_today"]):
        relationship["talked_today"] = true
        points_gained = VillagerRules.TALK_POINTS
        relationship["points"] = int(relationship["points"]) + points_gained

    var level: VillagerRules.RelationshipLevel = VillagerRules.relationship_level(int(relationship["points"]))
    if level == VillagerRules.RelationshipLevel.CLOSE_FRIEND and not bool(relationship["close_friend_dialogue_seen"]):
        relationship["close_friend_dialogue_seen"] = true
        return _social_success(
            GameRules.CommandCode.VILLAGER_TALKED,
            VillagerRules.close_friend_dialogue_lines(villager_id),
            points_gained,
            &"",
            true,
        )

    var is_rainy := _weather == GameRules.Weather.RAINY
    var has_settled_shipment := false
    for count in _shipped_counts:
        if count > 0:
            has_settled_shipment = true
            break
    var lines: Array[String] = [
        VillagerRules.ordinary_dialogue_line(villager_id, level, _day, is_rainy, has_settled_shipment)
    ]
    return _social_success(GameRules.CommandCode.VILLAGER_TALKED, lines, points_gained)

func gift_crop(
    villager_id: VillagerRules.VillagerId,
    crop_kind: GameRules.CropKind,
) -> Dictionary:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return _social_failure(active_failure)
    if _location != GameRules.MapId.TOWN:
        return _social_failure(GameRules.CommandCode.NOTHING_TO_INTERACT)

    var relationship: Dictionary = _relationships[villager_id]
    if bool(relationship["gifted_today"]):
        return _social_failure(GameRules.CommandCode.GIFT_ALREADY_GIVEN)
    var crop_id := ItemRules.crop_item(crop_kind)
    if _bag_count(crop_id) < 1:
        return _social_failure(GameRules.CommandCode.INSUFFICIENT_CROPS)

    _bag = ItemRules.removed(_bag, crop_id, 1)
    relationship["gifted_today"] = true
    var points_gained := VillagerRules.gift_points(villager_id, crop_kind)
    relationship["points"] = int(relationship["points"]) + points_gained
    var gift_reaction: StringName = &"favourite" if VillagerRules.is_favourite_crop(villager_id, crop_kind) else &"normal"
    var lines: Array[String] = [VillagerRules.gift_line(villager_id, crop_kind)]
    return _social_success(
        GameRules.CommandCode.CROP_GIFTED,
        lines,
        points_gained,
        gift_reaction,
    )

func sleep(target_cell: Variant) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if (
        _location != GameRules.MapId.FARM
        or not (target_cell is Vector2i)
        or target_cell != WorldContract.BED_CELL
    ):
        return GameRules.CommandCode.NOT_AT_BED
    _end_day()
    return _commit(GameRules.CommandCode.DAY_ADVANCED)

## The Harvest Market, in town on the last day of the month: it ends the day
## there and the farmer wakes at home. Sleeping through the day reaches the
## same month-end step and the same report.
func visit_harvest_market(target_cell: Variant) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if not CalendarRules.is_market_day(_day):
        return GameRules.CommandCode.MARKET_NOT_READY
    if (
        _location != GameRules.MapId.TOWN
        or not (target_cell is Vector2i)
        or target_cell != TownContract.MARKET_CELL
    ):
        return GameRules.CommandCode.NOT_AT_MARKET
    _end_day()
    _location = GameRules.MapId.FARM
    return _commit(GameRules.CommandCode.MARKET_HELD)

## Clears the month report from the pending morning summary; the summary
## itself then shows as on any other morning.
func acknowledge_month_report() -> GameRules.CommandCode:
    if _pending_morning_summary == null or _pending_morning_summary["month_shipped"] == null:
        return GameRules.CommandCode.NO_DAY_SUMMARY
    _pending_morning_summary["month_shipped"] = null
    return GameRules.CommandCode.MONTH_REPORT_CLOSED

## The overnight step every route to tomorrow shares: crops grow or dry out,
## the bin pays, the parcel arrives and the morning summary is written. On the
## month's last day it also closes the month: the summary carries that
## month's shipped counts for the report, and the month's counts and weather
## start over. On a season's last night every crop that does not grow in the
## new season withers before it can grow (HPA-1272); tomorrow's weather rolls
## against the new season's rain chance.
func _end_day() -> void:
    var completed_day := _day
    var completed_weather := _weather
    var stamina_restored := GameRules.MAX_STAMINA - _stamina
    var next_season := CalendarRules.season_of_day(completed_day + 1)
    var season_changes := CalendarRules.is_season_start(completed_day + 1)
    var next_weather := GameRules.weather_from_roll(float(_weather_roll.call()), next_season)

    var crops_advanced := 0
    var crops_withered := 0
    var season_withered := 0
    for index in _farm.size():
        var tile: Dictionary = _farm[index]
        if tile["crop"] == null:
            continue
        var crop: Dictionary = tile["crop"]
        var kind: GameRules.CropKind = crop["kind"]
        if season_changes and not GameRules.grows_in(kind, next_season):
            tile["crop"] = null
            _farm[index] = tile
            season_withered += 1
            continue
        if not GameRules.is_mature(kind, int(crop["growth"])):
            var watered := bool(crop["watered_today"]) or completed_weather == GameRules.Weather.RAINY
            if watered:
                crop["growth"] = int(crop["growth"]) + 1
                crop["dry_nights"] = 0
                crops_advanced += 1
            else:
                crop["dry_nights"] = int(crop["dry_nights"]) + 1
                if int(crop["dry_nights"]) >= GameRules.DRY_NIGHTS_TO_WITHER:
                    tile["crop"] = null
                    _farm[index] = tile
                    crops_withered += 1
                    continue
        crop["watered_today"] = false
        tile["crop"] = crop
        _farm[index] = tile

    # A used-up spot counts down its nights and grows back whole.
    for index in _spots.size():
        var spot: Dictionary = _spots[index]
        if int(spot["regrow_nights"]) > 0:
            spot["regrow_nights"] = int(spot["regrow_nights"]) - 1
            if int(spot["regrow_nights"]) == 0:
                spot["hits_left"] = GatherRules.hits(HillsContract.spot_kind(index))

    var payout := _settle_pending_shipment()
    var delivered := _deliver_parcel()
    var month_shipped: Variant = null
    if CalendarRules.is_market_day(completed_day):
        month_shipped = _counts_snapshot(_month_shipped_counts)
        _month_shipped_counts = GameRules.empty_crop_counts()
        _weather_history = []
    _day += 1
    _time_minutes = GameRules.DAY_START_MINUTES
    _stamina = GameRules.MAX_STAMINA
    _weather = next_weather
    _weather_history.append(GameRules.weather_key(next_weather))
    _pending_morning_summary = {
        "completed_day": completed_day,
        "next_day": _day,
        "crops_advanced": crops_advanced,
        "crops_withered": crops_withered,
        "season_withered": season_withered,
        "next_weather": GameRules.weather_key(next_weather),
        "stamina_restored": stamina_restored,
        "shipments": payout["lines"].duplicate(true),
        "shipping_income": int(payout["total"]),
        "money_after_shipping": _money,
        "delivered": delivered,
        "month_shipped": month_shipped,
    }
    for relationship in _relationships:
        relationship["talked_today"] = false
        relationship["gifted_today"] = false

func _settle_pending_shipment() -> Dictionary:
    var payout := GameRules.shipment_payout(_counts_snapshot(_pending_shipment_counts))
    for kind in range(GameRules.CropKind.size()):
        _shipped_counts[kind] += _pending_shipment_counts[kind]
        _month_shipped_counts[kind] += _pending_shipment_counts[kind]
    _money += int(payout["total"])
    _pending_shipment_counts = GameRules.empty_crop_counts()
    return payout

## Opens today's parcel overnight: seeds go to the bag, tools start working.
## Seeds the bag has no room for go to the warehouse, which may then show
## over its limit: a parcel is never lost.
func _deliver_parcel() -> Array[Dictionary]:
    var delivered: Array[Dictionary] = []
    for item_id in _parcel:
        var quantity := int(_parcel[item_id])
        var warehoused := 0
        if CatalogRules.is_tool_item(item_id):
            _owned_tools = CatalogRules.canonical_tools(_owned_tools + [item_id])
        else:
            var to_bag := mini(quantity, ItemRules.room_for(_bag, item_id, ItemRules.BAG_STACKS))
            warehoused = quantity - to_bag
            if to_bag > 0:
                _bag = ItemRules.added(_bag, item_id, to_bag)
            if warehoused > 0:
                _warehouse = ItemRules.added(_warehouse, item_id, warehoused)
        delivered.append({"item": item_id, "quantity": quantity, "warehoused": warehoused})
    _parcel = {}
    return delivered

func acknowledge_morning_summary() -> GameRules.CommandCode:
    if _pending_morning_summary == null:
        return GameRules.CommandCode.NO_DAY_SUMMARY
    # A month's report is read before its morning summary.
    if _pending_morning_summary["month_shipped"] != null:
        return GameRules.CommandCode.DAY_SUMMARY_PENDING
    _pending_morning_summary = null
    return GameRules.CommandCode.DAY_STARTED

func advance_clock(minutes: int) -> bool:
    assert(minutes > 0)
    if minutes <= 0:
        return false
    if _active_day_failure() != -1:
        return false
    var previous := _time_minutes
    _time_minutes = mini(_time_minutes + minutes, GameRules.ACTION_CUTOFF_MINUTES)
    return _time_minutes > previous

func acknowledge_intro() -> GameRules.CommandCode:
    if _intro_acknowledged:
        return GameRules.CommandCode.INTRO_ALREADY_ACKNOWLEDGED
    _intro_acknowledged = true
    return GameRules.CommandCode.INTRO_ACKNOWLEDGED

func preview_travel(target_cell: Variant, destination: GameRules.MapId) -> Dictionary:
    var failure := _travel_failure(target_cell, destination)
    if failure != -1:
        return {"code": failure}
    return {
        "code": GameRules.CommandCode.TRAVELLED,
        "destination": destination,
        "departure_minutes": _time_minutes,
        "arrival_minutes": mini(
            _time_minutes + GameRules.TRAVEL_MINUTES,
            GameRules.ACTION_CUTOFF_MINUTES,
        ),
    }

## Drives the truck from the active map's truck cell to another map.
func travel(target_cell: Variant, destination: GameRules.MapId) -> GameRules.CommandCode:
    var failure := _travel_failure(target_cell, destination)
    if failure != -1:
        return failure
    _location = destination
    _time_minutes = mini(
        _time_minutes + GameRules.TRAVEL_MINUTES,
        GameRules.ACTION_CUTOFF_MINUTES,
    )
    return _commit(GameRules.CommandCode.TRAVELLED)

func _travel_failure(target_cell: Variant, destination: GameRules.MapId) -> int:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if not (target_cell is Vector2i) or target_cell != _truck_cell():
        return GameRules.CommandCode.NOTHING_TO_INTERACT
    if not GameRules.travel_destinations(_location).has(destination):
        return GameRules.CommandCode.NOTHING_TO_INTERACT
    return -1

func _active_day_failure() -> int:
    if _pending_morning_summary != null:
        return GameRules.CommandCode.DAY_SUMMARY_PENDING
    return -1

## Space faced nothing to work. In the hills Space only gathers, so a miss
## there reads as gathering, never as farming.
func _no_action_failure(target_cell: Variant) -> int:
    if _location == GameRules.MapId.HILLS and target_cell is Vector2i:
        return GameRules.CommandCode.NOTHING_TO_GATHER
    return _target_failure(target_cell)

func _target_failure(target_cell: Variant) -> int:
    if not (target_cell is Vector2i):
        return GameRules.CommandCode.NO_TARGET
    if _farm_index(target_cell) == -1:
        return GameRules.CommandCode.NOT_FARM_CELL
    return -1

func _rebuild_farm_index() -> void:
    _farm_index_by_cell.clear()
    for index in _farm.size():
        _farm_index_by_cell[_farm[index]["cell"]] = index

## The truck's cell on the active map.
func _truck_cell() -> Vector2i:
    match _location:
        GameRules.MapId.TOWN:
            return TownContract.TRUCK_CELL
        GameRules.MapId.HILLS:
            return HillsContract.TRUCK_CELL
    return WorldContract.TRUCK_CELL

## The hills spot on `target_cell`, or -1 off the hills or off a spot.
func _spot_index(target_cell: Variant) -> int:
    if _location != GameRules.MapId.HILLS:
        return -1
    return HillsContract.spot_at(target_cell)

func _farm_index(target_cell: Variant) -> int:
    if _location != GameRules.MapId.FARM:
        return -1
    if not (target_cell is Vector2i):
        return -1
    return int(_farm_index_by_cell.get(target_cell, -1))

func _commit(code: GameRules.CommandCode) -> GameRules.CommandCode:
    var tutorial_id := ContentRules.tutorial_for_code(code)
    if tutorial_id != &"":
        _tutorial_progress[tutorial_id] = true
    return code

func _commit_budget(budget: Dictionary) -> void:
    _time_minutes = int(budget["time_minutes"])
    _stamina = int(budget["stamina"])

static func _counts_array(value: Dictionary) -> Variant:
    var result: Array[int] = []
    for kind in range(GameRules.CropKind.size()):
        var key := GameRules.crop_key(kind)
        var count_field := SessionStateValidator.named_dictionary_value(value, key, "crop count %s" % key)
        if not bool(count_field["ok"]):
            push_error(String(count_field["error"]))
            return null
        result.append(int(count_field["value"]))
    return result

static func _farm_array(value: Array) -> Variant:
    var result: Array[Dictionary] = []
    for index in value.size():
        var source: Dictionary = value[index]
        var tile: Dictionary = {
            "cell": source["cell"],
            "tilled": source["tilled"],
            "crop": null,
        }
        if source["crop"] != null:
            var source_crop: Dictionary = source["crop"]
            tile["crop"] = {
                "kind": GameRules.CROP_KEYS.find(StringName(source_crop["kind"])),
                "growth": int(source_crop["growth"]),
                "dry_nights": int(source_crop["dry_nights"]),
                "watered_today": source_crop["watered_today"],
            }
        result.append(tile)
    return result

static func _spots_array(value: Array) -> Array[Dictionary]:
    var result: Array[Dictionary] = []
    for source in value:
        result.append({
            "cell": source["cell"],
            "hits_left": int(source["hits_left"]),
            "regrow_nights": int(source["regrow_nights"]),
        })
    return result

static func _relationship_array(value: Dictionary) -> Variant:
    var result: Array[Dictionary] = []
    for id in range(VillagerRules.VillagerId.size()):
        var key := VillagerRules.villager_key(id)
        var relationship_field := SessionStateValidator.named_dictionary_value(
            value,
            key,
            "relationship %s" % key,
        )
        if not bool(relationship_field["ok"]):
            push_error(String(relationship_field["error"]))
            return null
        var source: Dictionary = relationship_field["value"]
        result.append({
            "points": int(source["points"]),
            "talked_today": source["talked_today"],
            "gifted_today": source["gifted_today"],
            "close_friend_dialogue_seen": source["close_friend_dialogue_seen"],
        })
    return result

func _counts_snapshot(counts: Array[int]) -> Dictionary:
    var result: Dictionary = {}
    for kind in range(GameRules.CropKind.size()):
        result[GameRules.crop_key(kind)] = counts[kind]
    return result

func _relationships_state() -> Dictionary:
    var result: Dictionary = {}
    for id in range(VillagerRules.VillagerId.size()):
        var relationship: Dictionary = _relationships[id]
        result[VillagerRules.villager_key(id)] = {
            "points": relationship["points"],
            "talked_today": relationship["talked_today"],
            "gifted_today": relationship["gifted_today"],
            "close_friend_dialogue_seen": relationship["close_friend_dialogue_seen"],
        }
    return result

func _farm_snapshot() -> Array[Dictionary]:
    var result: Array[Dictionary] = []
    for tile in _farm:
        var entry: Dictionary = {
            "cell": tile["cell"],
            "tilled": tile["tilled"],
            "crop": null,
        }
        if tile["crop"] != null:
            var crop: Dictionary = tile["crop"]
            entry["crop"] = {
                "kind": GameRules.crop_key(crop["kind"]),
                "growth": crop["growth"],
                "dry_nights": crop["dry_nights"],
                "watered_today": crop["watered_today"],
            }
        result.append(entry)
    return result
