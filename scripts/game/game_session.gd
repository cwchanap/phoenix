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
## The closed month's weather, one entry per day; empty in the first month.
var _last_month_weather: Array[StringName] = []
var _seed_slots: Array[StringName] = SeedSlots.initial_slots()
var _picked_slot: int = 0
var _money: int = GameRules.STARTING_MONEY
## The bag and the warehouse (HPA-1270): item id -> count, canonical.
var _bag: Dictionary = ItemRules.starting_bag()
var _warehouse: Dictionary = {}
## How many times the workbench has grown the warehouse (HPA-1274):
## ItemRules.warehouse_stacks() turns it into the stack limit.
var _warehouse_level := 0
## Shipping tallies, sellable item id -> count (ItemRules.sellable_ids()):
## the bin today, everything ever settled, and this month's settled items
## for the month-end report.
var _pending_shipment: Dictionary = ItemRules.empty_sellable_counts()
var _shipped: Dictionary = ItemRules.empty_sellable_counts()
var _month_shipped: Dictionary = ItemRules.empty_sellable_counts()
var _intro_acknowledged := false
var _tutorial_progress: Dictionary = ContentRules.initial_tutorial_progress()
var _owned_tools: Array[StringName] = []
## Today's Kumo Mart parcel: item id -> quantity, paid and delivered overnight.
var _parcel: Dictionary = {}
## The story beats played so far (HPA-957): beat id -> running day.
var _story: Dictionary = {}
## How many arrived chats the Messages app has read.
var _messages_read := 0
## The scene beat waiting to be shown, or &"" when none is. Never saved: the
## scene blocks the world until it closes and the game saves only overnight.
var _pending_scene: StringName = &""
var _farm: Array[Dictionary] = []
var _farm_index_by_cell: Dictionary = {}
## The crops the season change cleared last night (HPA-958), `{cell, kind,
## growth}` each: drawn grey until the next night or until planted over. While
## a farm beat still waits to show the field, they stay until its scene closes.
var _husks: Array[Dictionary] = []
## How many crops the last season change cleared; it outlives `_husks`.
var _last_season_withered := 0
## One entry per HillsContract spot, in its order: the hits it has left and,
## once used up, the nights until it grows back (HPA-1273).
var _spots: Array[Dictionary] = []
## The farmhouse's placed furniture (HPA-1275), in the order it was placed:
## `{item, cell, flipped}` each, following HouseContract.can_place().
var _furniture: Array[Dictionary] = []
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
        "last_month_weather": _last_month_weather.duplicate(),
        "seed_slots": _seed_slots.duplicate(),
        "picked_slot": _picked_slot,
        "money": _money,
        "bag": _bag.duplicate(),
        "warehouse": _warehouse.duplicate(),
        "warehouse_level": _warehouse_level,
        "pending_shipment": _pending_shipment.duplicate(),
        "farm": _farm_snapshot(),
        "husks": _husks_snapshot(),
        "last_season_withered": _last_season_withered,
        "spots": _spots.duplicate(true),
        "furniture": _furniture.duplicate(true),
        "pending_morning_summary": _pending_morning_summary,
        "relationships": _relationships_state(),
        "intro_acknowledged": _intro_acknowledged,
        "tutorial": _tutorial_progress.duplicate(true),
        "shipped": _shipped.duplicate(),
        "month_shipped": _month_shipped.duplicate(),
        "owned_tools": _owned_tools.duplicate(),
        "parcel": _parcel.duplicate(),
        "story": _story.duplicate(),
        "messages_read": _messages_read,
    }.duplicate(true)

func snapshot() -> Dictionary:
    var state_result := state()
    var picked := _picked_crop()
    var result: Dictionary = {
        "day": state_result["day"],
        "time_minutes": state_result["time_minutes"],
        "stamina": state_result["stamina"],
        "max_stamina": GameRules.MAX_STAMINA,
        "weather": state_result["weather"],
        "weather_history": state_result["weather_history"],
        "last_month_weather": state_result["last_month_weather"],
        "seed_slots": state_result["seed_slots"],
        "picked_slot": state_result["picked_slot"],
        "selected_seed": GameRules.crop_key(picked) if picked >= 0 else &"",
        "money": state_result["money"],
        "bag": state_result["bag"],
        "warehouse": state_result["warehouse"],
        "warehouse_level": state_result["warehouse_level"],
        # Crop key -> count views of the bag for the seed slots, shop,
        # shipping and gift lists; the bag map stays the one source.
        "seeds": ItemRules.crop_counts(_bag, ItemRules.ItemType.SEED),
        "harvested": ItemRules.crop_counts(_bag, ItemRules.ItemType.CROP),
        "pending_shipment": state_result["pending_shipment"],
        "farm": state_result["farm"],
        "husks": state_result["husks"],
        "last_season_withered": state_result["last_season_withered"],
        "spots": state_result["spots"],
        "furniture": state_result["furniture"],
        "pending_morning_summary": state_result["pending_morning_summary"],
        "relationships": state_result["relationships"],
        "intro_acknowledged": state_result["intro_acknowledged"],
        "tutorial": state_result["tutorial"],
        "shipped": state_result["shipped"],
        "month_shipped": state_result["month_shipped"],
        "owned_tools": state_result["owned_tools"],
        "parcel": state_result["parcel"],
        "story": state_result["story"],
        "messages_read": state_result["messages_read"],
        # The scene waiting to be shown is live state only: the game saves
        # overnight, when no scene can be open.
        "pending_scene": _pending_scene,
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

    var weather_history := _weather_array(candidate["weather_history"])
    var tutorial_progress := {}
    for id in ContentRules.tutorial_keys():
        var field := SessionStateValidator.named_dictionary_value(candidate["tutorial"], id, "tutorial %s" % id)
        if not bool(field["ok"]):
            push_error(String(field["error"]))
            return false
        tutorial_progress[id] = bool(field["value"])
    var farm: Variant = _farm_array(candidate["farm"])
    var spots := _spots_array(candidate["spots"])
    var furniture := _furniture_array(candidate["furniture"])
    var relationships: Variant = _relationship_array(candidate["relationships"])
    if farm == null or relationships == null:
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
            line["item"] = StringName(line["item"])
            line["quantity"] = int(line["quantity"])
            line["amount"] = int(line["amount"])
        for line_value in summary["delivered"]:
            var line: Dictionary = line_value
            line["item"] = StringName(line["item"])
            line["quantity"] = int(line["quantity"])
            line["warehoused"] = int(line["warehoused"])
        if summary["month_shipped"] != null:
            summary["month_shipped"] = _sellable_counts(summary["month_shipped"])
        pending_morning_summary = summary

    _day = int(candidate["day"])
    _time_minutes = int(candidate["time_minutes"])
    _stamina = int(candidate["stamina"])
    _weather = GameRules.WEATHER_KEYS.find(StringName(candidate["weather"]))
    _weather_history = weather_history
    _last_month_weather = _weather_array(candidate["last_month_weather"])
    _seed_slots = SeedSlots.canonical_slots(candidate["seed_slots"])
    _picked_slot = int(candidate["picked_slot"])
    _money = int(candidate["money"])
    _bag = ItemRules.canonical(candidate["bag"])
    _warehouse = ItemRules.canonical(candidate["warehouse"])
    _warehouse_level = int(candidate["warehouse_level"])
    _pending_shipment = _sellable_counts(candidate["pending_shipment"])
    _intro_acknowledged = bool(candidate["intro_acknowledged"])
    _tutorial_progress = tutorial_progress
    _shipped = _sellable_counts(candidate["shipped"])
    _month_shipped = _sellable_counts(candidate["month_shipped"])
    _owned_tools = CatalogRules.canonical_tools(candidate["owned_tools"])
    _parcel = CatalogRules.canonical_parcel(candidate["parcel"])
    _story = {}
    for beat_key in candidate["story"]:
        _story[StringName(beat_key)] = int(candidate["story"][beat_key])
    _messages_read = int(candidate["messages_read"])
    _pending_scene = &""
    _farm = farm
    _rebuild_farm_index()
    _husks = _husks_array(candidate["husks"])
    _last_season_withered = int(candidate["last_season_withered"])
    _spots = spots
    _furniture = furniture
    _relationships = relationships
    _pending_morning_summary = pending_morning_summary
    _location = GameRules.MapId.FARM
    return true

func day() -> int:
    return _day

func _picked_crop() -> int:
    var seed_id := _seed_slots[_picked_slot]
    return -1 if seed_id == &"" else ItemRules.crop_for(seed_id)

func selected_seed() -> int:
    return _picked_crop()

## Temporary Step 1 shim so the `2` key and seed card keep working until Step 2 deletes them.
func select_seed(kind: GameRules.CropKind) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    var index := SeedSlots.index_of(_seed_slots, ItemRules.seed_item(kind))
    if index == -1:
        return GameRules.CommandCode.SLOT_UNCHANGED
    if index == _picked_slot:
        return GameRules.CommandCode.SEED_SELECTED
    return pick_slot(index)

func pick_slot(index: int) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if (
        index < 0
        or index >= SeedSlots.SLOT_COUNT
        or index == _picked_slot
        or not SeedSlots.can_pick(_seed_slots[index], _bag)
    ):
        return GameRules.CommandCode.SLOT_UNCHANGED
    _picked_slot = index
    return GameRules.CommandCode.SEED_SELECTED

func assign_slot(seed_id: StringName, index: int) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if (
        index < 0
        or index >= SeedSlots.SLOT_COUNT
        or not SeedSlots.is_seed_item(seed_id)
        or _bag_count(seed_id) <= 0
    ):
        return GameRules.CommandCode.SLOT_UNCHANGED
    _seed_slots = SeedSlots.assign(_seed_slots, seed_id, index)
    return GameRules.CommandCode.SLOT_ASSIGNED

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
            var picked := _picked_crop()
            return null if picked < 0 else picked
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
    var picked := _picked_crop()
    if picked < 0 or _bag_count(ItemRules.seed_item(picked)) == 0:
        return GameRules.CommandCode.NO_SELECTED_SEEDS
    if not GameRules.grows_on(picked, _day):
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

    var picked := _picked_crop() as GameRules.CropKind
    tile["crop"] = {
        "kind": picked,
        "growth": 0,
        "dry_nights": 0,
        "watered_today": false,
    }
    _farm[index] = tile
    for husk_index in _husks.size():
        if _husks[husk_index]["cell"] == tile["cell"]:
            _husks.remove_at(husk_index)
            break
    _bag = ItemRules.removed(_bag, ItemRules.seed_item(picked), 1)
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
    _play_beats(StoryRules.Trigger.CROP_HARVESTED, kind)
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
    _add_to_bag(seed_id, quantity)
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

## Puts sellable items from the bag in the shipping bin, at the bin on the
## farm: crops and the workbench goods alike. They pay out overnight.
func ship_item(item_id: StringName, quantity: int, target_cell: Variant) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if (
        _location != GameRules.MapId.FARM
        or not (target_cell is Vector2i)
        or target_cell != WorldContract.SHIPPING_CELL
    ):
        return GameRules.CommandCode.NOT_AT_SHIPPING_BIN
    if not ItemRules.has_item(item_id) or not ItemRules.is_sellable(item_id):
        return GameRules.CommandCode.NOT_SOLD_HERE
    if quantity <= 0:
        return GameRules.CommandCode.INVALID_QUANTITY
    if _bag_count(item_id) < quantity:
        return GameRules.CommandCode.INSUFFICIENT_ITEMS

    _bag = ItemRules.removed(_bag, item_id, quantity)
    _pending_shipment[item_id] = int(_pending_shipment[item_id]) + quantity
    return _commit(GameRules.CommandCode.ITEMS_SHIPPED)

## Sends items from the bag to the warehouse: any map, any hour, no clock
## cost. Items top up a stack of their kind before opening a new one.
func send_to_warehouse(item_id: StringName, quantity: int) -> GameRules.CommandCode:
    var failure := _transfer_failure(item_id, quantity, _bag)
    if failure != -1:
        return failure
    if not ItemRules.fits(_warehouse, item_id, quantity, _warehouse_limit()):
        return GameRules.CommandCode.WAREHOUSE_FULL
    _bag = ItemRules.removed(_bag, item_id, quantity)
    _warehouse = ItemRules.added(_warehouse, item_id, quantity)
    return _commit(GameRules.CommandCode.ITEMS_STORED)

## Brings items from the warehouse back to the bag, only at home (the farm or
## the farmhouse).
func take_from_warehouse(item_id: StringName, quantity: int) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if not GameRules.is_home(_location):
        return GameRules.CommandCode.NOT_AT_HOME
    var failure := _transfer_failure(item_id, quantity, _warehouse)
    if failure != -1:
        return failure
    if not _bag_fits(item_id, quantity):
        return GameRules.CommandCode.BAG_FULL
    _warehouse = ItemRules.removed(_warehouse, item_id, quantity)
    _add_to_bag(item_id, quantity)
    return _commit(GameRules.CommandCode.ITEMS_TAKEN)

## The one step for seeds entering the Bag (buy, parcel, warehouse): adds to
## the Bag and runs slot auto-fill for seed items only.
func _add_to_bag(item_id: StringName, quantity: int) -> void:
    _bag = ItemRules.added(_bag, item_id, quantity)
    if SeedSlots.is_seed_item(item_id):
        _seed_slots = SeedSlots.auto_fill(_seed_slots, item_id, _bag)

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

func _warehouse_limit() -> int:
    return ItemRules.warehouse_stacks(_warehouse_level)

## Makes `quantity` of a workbench recipe, at the workbench on the farm
## (HPA-1274). It counts materials in the bag and the warehouse together and
## takes them from the bag first; the upgrade also takes money. It costs
## the recipe's minutes per craft and no stamina, and is refused when that
## would run past the 22:00 cutoff. Goods go to the bag, the rest to the
## warehouse when the bag is full, and the craft is refused with nothing
## changed when neither has room. A tool joins `owned_tools`; the upgrade
## grows the warehouse one size. Tools and the upgrade make one at a time.
func craft(recipe_id: StringName, quantity: int, target_cell: Variant) -> GameRules.CommandCode:
    var failure := _craft_failure(recipe_id, quantity, target_cell)
    if failure != -1:
        return failure
    var taken := CraftRules.take_materials(recipe_id, quantity, _bag, _warehouse, _warehouse_level)
    var output := _craft_output(recipe_id, quantity, taken["bag"], taken["warehouse"])
    _bag = output["bag"]
    _warehouse = output["warehouse"]
    _money -= CraftRules.money(recipe_id, _warehouse_level) * quantity
    match CraftRules.kind(recipe_id):
        CraftRules.Kind.TOOL:
            _owned_tools = CatalogRules.canonical_tools(_owned_tools + [recipe_id])
        CraftRules.Kind.UPGRADE:
            _warehouse_level += 1
    _time_minutes += CraftRules.minutes(recipe_id) * quantity
    return _commit(GameRules.CommandCode.ITEM_CRAFTED)

func _craft_failure(recipe_id: StringName, quantity: int, target_cell: Variant) -> int:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if (
        _location != GameRules.MapId.FARM
        or not (target_cell is Vector2i)
        or target_cell != WorldContract.WORKBENCH_CELL
    ):
        return GameRules.CommandCode.NOT_AT_WORKBENCH
    if not CraftRules.has_recipe(recipe_id):
        return GameRules.CommandCode.NOT_SOLD_HERE
    if quantity <= 0 or (not CraftRules.takes_quantity(recipe_id) and quantity != 1):
        return GameRules.CommandCode.INVALID_QUANTITY
    if CraftRules.is_finished(recipe_id, _warehouse_level, _owned_tools):
        if CraftRules.kind(recipe_id) == CraftRules.Kind.TOOL:
            return GameRules.CommandCode.TOOL_ALREADY_OWNED
        return GameRules.CommandCode.WAREHOUSE_AT_FULL_SIZE
    var materials := CraftRules.needs(recipe_id, _warehouse_level)
    for item_id in materials:
        if CraftRules.held(_bag, _warehouse, item_id) < int(materials[item_id]) * quantity:
            return GameRules.CommandCode.MISSING_MATERIALS
    if _money < CraftRules.money(recipe_id, _warehouse_level) * quantity:
        return GameRules.CommandCode.INSUFFICIENT_FUNDS
    if _time_minutes + CraftRules.minutes(recipe_id) * quantity > GameRules.ACTION_CUTOFF_MINUTES:
        return GameRules.CommandCode.ACTION_TOO_LATE
    var taken := CraftRules.take_materials(recipe_id, quantity, _bag, _warehouse, _warehouse_level)
    if _craft_output(recipe_id, quantity, taken["bag"], taken["warehouse"]).is_empty():
        return GameRules.CommandCode.STORAGE_FULL
    return -1

## The bag and warehouse once `quantity` goods are put away: the bag first,
## the rest in the warehouse. Empty when they do not all fit. Tools and the
## upgrade put nothing away.
func _craft_output(
    recipe_id: StringName, quantity: int, bag: Dictionary, warehouse: Dictionary
) -> Dictionary:
    if not CraftRules.makes_items(recipe_id):
        return {"bag": bag, "warehouse": warehouse}
    var to_bag := mini(quantity, ItemRules.room_for(bag, recipe_id, ItemRules.BAG_STACKS))
    var to_warehouse := quantity - to_bag
    if to_warehouse > ItemRules.room_for(warehouse, recipe_id, _warehouse_limit()):
        return {}
    return {
        "bag": ItemRules.added(bag, recipe_id, to_bag),
        "warehouse": ItemRules.added(warehouse, recipe_id, to_warehouse),
    }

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

    # A waiting story beat takes the daily line's place (HPA-958): the scene
    # opens instead of the card, and the close-friend talk stays unused.
    var waiting := _pending_scene
    _play_beats(StoryRules.Trigger.VILLAGER_TALK, villager_id)
    if _pending_scene != waiting:
        var no_lines: Array[String] = []
        return _social_success(GameRules.CommandCode.VILLAGER_TALKED, no_lines, points_gained)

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
    var has_settled_shipment := ItemRules.total_count(_shipped) > 0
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

## Sleeps at the farmhouse bed. The farmer wakes where he lay down, so the
## map never changes.
func sleep(target_cell: Variant) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if (
        _location != GameRules.MapId.HOUSE
        or not (target_cell is Vector2i)
        or target_cell != HouseContract.BED_CELL
    ):
        return GameRules.CommandCode.NOT_AT_BED
    # Bedtime counts as that evening, so an un-arrived chat is dated the day
    # he lay down and not the morning he wakes.
    _play_beats(StoryRules.Trigger.EVENING, 24 * 60)
    _end_day()
    return _commit(GameRules.CommandCode.DAY_ADVANCED)

## Walks through the farmhouse door from the active map's door cell: the farm
## door goes in, the house door comes out. It costs no time and works at any
## hour. Unlike every other command it is legal while a morning summary is
## pending: in the game the summary is a blocking modal, so the door cannot be
## reached then, and the test fixtures rely on this to walk back out onto the
## farm after sleeping.
func use_door(target_cell: Variant) -> GameRules.CommandCode:
    if not (target_cell is Vector2i):
        return GameRules.CommandCode.NOT_AT_DOOR
    if _location == GameRules.MapId.FARM and target_cell == WorldContract.HOUSE_DOOR_CELL:
        _location = GameRules.MapId.HOUSE
        _play_beats(StoryRules.Trigger.EVENING, _time_minutes)
    elif _location == GameRules.MapId.HOUSE and target_cell == HouseContract.DOOR_CELL:
        _location = GameRules.MapId.FARM
        _play_farm_beats()
    else:
        return GameRules.CommandCode.NOT_AT_DOOR
    return _commit(GameRules.CommandCode.DOOR_USED)

## What `place_furniture()` would answer, changing nothing: the decorate mode
## colours its cursor with it. `standing_cells` are the floor cells the farmer
## stands on (HouseContract.standing_cells()).
func preview_place(
    item_id: StringName, cell: Vector2i, flipped: bool, standing_cells: Array
) -> GameRules.CommandCode:
    var failure := _place_failure(item_id, cell, flipped, standing_cells)
    return GameRules.CommandCode.FURNITURE_PLACED if failure == -1 else failure

## Puts one piece from the bag on the farmhouse floor, with its north corner
## on `cell`. It costs no time or stamina and, like any bag change, waits for
## a pending morning summary.
func place_furniture(
    item_id: StringName, cell: Vector2i, flipped: bool, standing_cells: Array
) -> GameRules.CommandCode:
    var failure := _place_failure(item_id, cell, flipped, standing_cells)
    if failure != -1:
        return failure
    _bag = ItemRules.removed(_bag, item_id, 1)
    _furniture.append({"item": item_id, "cell": cell, "flipped": flipped})
    return _commit(GameRules.CommandCode.FURNITURE_PLACED)

## Picks the piece on `cell` back up into the bag: the standing piece over it
## first, else the flat one under it. A full bag refuses with nothing changed.
func pick_up_furniture(cell: Vector2i) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if _location != GameRules.MapId.HOUSE:
        return GameRules.CommandCode.NOT_IN_HOUSE
    var index := HouseContract.piece_at(_furniture, cell)
    if index == -1:
        return GameRules.CommandCode.NO_FURNITURE_THERE
    var item_id: StringName = _furniture[index]["item"]
    if not _bag_fits(item_id, 1):
        return GameRules.CommandCode.BAG_FULL
    _furniture.remove_at(index)
    _bag = ItemRules.added(_bag, item_id, 1)
    return _commit(GameRules.CommandCode.FURNITURE_PICKED_UP)

func _place_failure(
    item_id: StringName, cell: Vector2i, flipped: bool, standing_cells: Array
) -> int:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if _location != GameRules.MapId.HOUSE:
        return GameRules.CommandCode.NOT_IN_HOUSE
    if not ItemRules.is_furniture(item_id):
        return GameRules.CommandCode.NOT_FURNITURE
    if _bag_count(item_id) < 1:
        return GameRules.CommandCode.INSUFFICIENT_ITEMS
    if not HouseContract.can_place(_furniture, item_id, cell, flipped, standing_cells):
        return GameRules.CommandCode.CANNOT_PLACE_THERE
    return -1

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
## new season withers before it can grow (HPA-1272), leaving a husk for one
## day (HPA-958); tomorrow's weather rolls against the new season's rain
## chance, and is sunny on a season's first and last days.
func _end_day() -> void:
    var completed_day := _day
    var completed_weather := _weather
    var stamina_restored := GameRules.MAX_STAMINA - _stamina
    var next_season := CalendarRules.season_of_day(completed_day + 1)
    var season_changes := CalendarRules.is_season_start(completed_day + 1)
    var next_weather := GameRules.weather_for_day(completed_day + 1, float(_weather_roll.call()))
    # A farm beat still waiting to show the field keeps its husks and its sun.
    var field_waits := (
        StoryRules.due_beat(StoryRules.Trigger.ON_FARM, 0, _story, completed_day + 1) != &""
    )
    if field_waits:
        next_weather = GameRules.Weather.SUNNY

    var crops_advanced := 0
    var crops_withered := 0
    var season_withered := 0
    if season_changes or not field_waits:
        _husks = []
    for index in _farm.size():
        var tile: Dictionary = _farm[index]
        if tile["crop"] == null:
            continue
        var crop: Dictionary = tile["crop"]
        var kind: GameRules.CropKind = crop["kind"]
        if season_changes and not GameRules.grows_in(kind, next_season):
            _husks.append({"cell": tile["cell"], "kind": kind, "growth": int(crop["growth"])})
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

    if season_changes:
        _last_season_withered = season_withered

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
        month_shipped = _month_shipped.duplicate()
        _month_shipped = ItemRules.empty_sellable_counts()
        _last_month_weather = _weather_history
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
    var payout := ItemRules.shipment_payout(_pending_shipment)
    for item_id in _pending_shipment:
        _shipped[item_id] = int(_shipped[item_id]) + int(_pending_shipment[item_id])
        _month_shipped[item_id] = int(_month_shipped[item_id]) + int(_pending_shipment[item_id])
    _money += int(payout["total"])
    _pending_shipment = ItemRules.empty_sellable_counts()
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
                _add_to_bag(item_id, to_bag)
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
    _play_farm_beats()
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

## Closes the scene waiting to be shown: finishing it and Esc both land
## here. The scene counted as played when its trigger fired, so this only
## clears the wait. It costs no time and works at any hour.
func acknowledge_scene() -> GameRules.CommandCode:
    if _pending_scene == &"":
        return GameRules.CommandCode.NO_SCENE
    _pending_scene = &""
    # Husks kept past their day for a delayed farm scene go as it closes.
    if not CalendarRules.is_season_start(_day):
        _husks = []
    return GameRules.CommandCode.SCENE_ACKNOWLEDGED

## Looks in the brush by the field (HPA-958): it plays the stone's scene
## while that is waiting, and costs no time or stamina.
func inspect_stone(target_cell: Variant) -> GameRules.CommandCode:
    var active_failure := _active_day_failure()
    if active_failure != -1:
        return active_failure
    if (
        _location != GameRules.MapId.FARM
        or not (target_cell is Vector2i)
        or target_cell != WorldContract.STONE_CELL
        or _pending_scene != &""
        or StoryRules.due_beat(StoryRules.Trigger.STONE, 0, _story, _day) == &""
    ):
        return GameRules.CommandCode.NOTHING_TO_INTERACT
    _play_beats(StoryRules.Trigger.STONE, 0)
    return _commit(GameRules.CommandCode.STONE_FOUND)

## Marks every arrived chat read. It costs no time and works on any map.
func read_messages() -> GameRules.CommandCode:
    _messages_read = StoryRules.chats(_story).size()
    return GameRules.CommandCode.MESSAGES_READ

## Records every beat the trigger makes due today: the beat's id maps to
## today's running day, and a scene beat also becomes the scene waiting to
## be shown. While one scene waits, another scene beat stays unplayed until
## its next trigger. Each caller runs this after every refusal of its
## command, so a refused command never plays a beat.
func _play_beats(trigger: StoryRules.Trigger, value: int) -> void:
    for beat_row in StoryRules.BEATS:
        if not StoryRules.is_due(beat_row, trigger, value, _story, _day):
            continue
        var kind: int = beat_row["kind"]
        if kind == StoryRules.Kind.SCENE and _pending_scene != &"":
            continue
        _story[StringName(beat_row["id"])] = _day
        if kind == StoryRules.Kind.SCENE:
            _pending_scene = StringName(beat_row["id"])

## The beats of Kenji being on the farm (HPA-958): after he walks out of the
## house or wakes in the yard. They never play over a morning summary.
func _play_farm_beats() -> void:
    if _pending_morning_summary == null and _location == GameRules.MapId.FARM:
        _play_beats(StoryRules.Trigger.ON_FARM, 0)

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

## The truck's cell on the active map; the farmhouse has none.
func _truck_cell() -> Vector2i:
    match _location:
        GameRules.MapId.TOWN:
            return TownContract.TRUCK_CELL
        GameRules.MapId.HILLS:
            return HillsContract.TRUCK_CELL
        GameRules.MapId.HOUSE:
            return Vector2i(-1, -1)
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

## A validated shipping tally with StringName keys in table order.
static func _sellable_counts(value: Dictionary) -> Dictionary:
    var result := ItemRules.empty_sellable_counts()
    for id in result:
        result[id] = ItemRules.count_in(value, id)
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

static func _weather_array(value: Array) -> Array[StringName]:
    var result: Array[StringName] = []
    for weather_value in value:
        result.append(GameRules.WEATHER_KEYS[GameRules.WEATHER_KEYS.find(StringName(weather_value))])
    return result

static func _husks_array(value: Array) -> Array[Dictionary]:
    var result: Array[Dictionary] = []
    for source in value:
        result.append({
            "cell": source["cell"],
            "kind": GameRules.CROP_KEYS.find(StringName(source["kind"])),
            "growth": int(source["growth"]),
        })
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

static func _furniture_array(value: Array) -> Array[Dictionary]:
    var result: Array[Dictionary] = []
    for source in value:
        result.append({
            "item": StringName(source["item"]),
            "cell": source["cell"],
            "flipped": source["flipped"],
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

func _husks_snapshot() -> Array[Dictionary]:
    var result: Array[Dictionary] = []
    for husk in _husks:
        result.append({
            "cell": husk["cell"],
            "kind": GameRules.crop_key(husk["kind"]),
            "growth": husk["growth"],
        })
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
