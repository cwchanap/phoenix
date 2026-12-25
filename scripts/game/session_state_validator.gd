class_name SessionStateValidator
extends RefCounted

static func state_error(candidate: Variant) -> String:
    var state_result := _dictionary(candidate, "state")
    if not bool(state_result["ok"]):
        return String(state_result["error"])
    var state: Dictionary = state_result["value"]

    var day_result := _int_field(state, "day", "day")
    if not bool(day_result["ok"]):
        return String(day_result["error"])
    var day := int(day_result["value"])
    if day < 1:
        return "day is out of range"

    var time_result := _int_field(state, "time_minutes", "time_minutes")
    if not bool(time_result["ok"]):
        return String(time_result["error"])
    var time_minutes := int(time_result["value"])
    if time_minutes < GameRules.DAY_START_MINUTES or time_minutes > GameRules.ACTION_CUTOFF_MINUTES:
        return "time_minutes is out of range"

    var stamina_result := _int_field(state, "stamina", "stamina")
    if not bool(stamina_result["ok"]):
        return String(stamina_result["error"])
    var stamina := int(stamina_result["value"])
    if stamina < 0 or stamina > GameRules.MAX_STAMINA:
        return "stamina is out of range"

    var weather_result := _named_field(
        state,
        "weather",
        GameRules.WEATHER_KEYS,
        "weather",
    )
    if not bool(weather_result["ok"]):
        return String(weather_result["error"])

    var weather_history_result := _array_field(
        state,
        "weather_history",
        "weather_history",
    )
    if not bool(weather_history_result["ok"]):
        return String(weather_history_result["error"])
    var weather_history: Array = weather_history_result["value"]
    if weather_history.size() != CalendarRules.day_of_month(day):
        return "weather_history must contain one entry per day of this month"
    for index in weather_history.size():
        var history_weather := _named(
            weather_history[index],
            GameRules.WEATHER_KEYS,
            "weather_history[%d]" % index,
        )
        if not bool(history_weather["ok"]):
            return String(history_weather["error"])
        if (
            index == weather_history.size() - 1
            and history_weather["value"] != weather_result["value"]
        ):
            return "weather_history final entry must match weather"

    var last_month_result := _array_field(state, "last_month_weather", "last_month_weather")
    if not bool(last_month_result["ok"]):
        return String(last_month_result["error"])
    var last_month_error := _last_month_weather_state_error(last_month_result["value"], day)
    if last_month_error != "":
        return last_month_error

    var slots_result := _array_field(state, "seed_slots", "seed_slots")
    if not bool(slots_result["ok"]):
        return String(slots_result["error"])
    var slots_error := _seed_slots_state_error(slots_result["value"])
    if slots_error != "":
        return slots_error

    var picked_result := _int_field(state, "picked_slot", "picked_slot")
    if not bool(picked_result["ok"]):
        return String(picked_result["error"])
    var picked_slot := int(picked_result["value"])
    if picked_slot < 0 or picked_slot >= SeedSlots.SLOT_COUNT:
        return "picked_slot is out of range"

    var money_result := _non_negative_int_field(state, "money", "money")
    if not bool(money_result["ok"]):
        return String(money_result["error"])

    var pending_result := _dict_field(state, "pending_shipment", "pending_shipment")
    if not bool(pending_result["ok"]):
        return String(pending_result["error"])
    var pending_error := _counts_state_error(pending_result["value"])
    if pending_error != "":
        return pending_error

    # The bag never exceeds its limit; the warehouse may, after a parcel
    # overflowed into it.
    for store_key in ["bag", "warehouse"]:
        var store_result := _dict_field(state, store_key, store_key)
        if not bool(store_result["ok"]):
            return String(store_result["error"])
        var store_error := _store_state_error(store_result["value"], store_key)
        if store_error != "":
            return store_error
    if ItemRules.stacks_used(ItemRules.canonical(state["bag"])) > ItemRules.BAG_STACKS:
        return "bag holds more stacks than its limit"

    var level_result := _non_negative_int_field(state, "warehouse_level", "warehouse_level")
    if not bool(level_result["ok"]):
        return String(level_result["error"])
    if int(level_result["value"]) > ItemRules.max_warehouse_level():
        return "warehouse_level is out of range"

    var intro_result := _bool_field(
        state,
        "intro_acknowledged",
        "intro_acknowledged",
    )
    if not bool(intro_result["ok"]):
        return String(intro_result["error"])

    var tutorial_result := _dict_field(state, "tutorial", "tutorial")
    if not bool(tutorial_result["ok"]):
        return String(tutorial_result["error"])
    var tutorial_error := _tutorial_state_error(tutorial_result["value"])
    if tutorial_error != "":
        return tutorial_error

    var shipped_result := _dict_field(state, "shipped", "shipped")
    if not bool(shipped_result["ok"]):
        return String(shipped_result["error"])
    var shipped_error := _counts_state_error(shipped_result["value"])
    if shipped_error != "":
        return shipped_error

    var month_shipped_result := _dict_field(state, "month_shipped", "month_shipped")
    if not bool(month_shipped_result["ok"]):
        return String(month_shipped_result["error"])
    var month_shipped_error := _counts_state_error(month_shipped_result["value"])
    if month_shipped_error != "":
        return month_shipped_error

    var expected_cells := WorldContract.farm_cells()
    var farm_result := _array_field(state, "farm", "farm")
    if not bool(farm_result["ok"]):
        return String(farm_result["error"])
    var farm_error := _farm_state_error(farm_result["value"], expected_cells)
    if farm_error != "":
        return farm_error

    var withered_result := _non_negative_int_field(state, "last_season_withered", "last_season_withered")
    if not bool(withered_result["ok"]):
        return String(withered_result["error"])
    if int(withered_result["value"]) > expected_cells.size():
        return "last_season_withered is out of range"

    var spots_result := _array_field(state, "spots", "spots")
    if not bool(spots_result["ok"]):
        return String(spots_result["error"])
    var spots_error := _spots_state_error(spots_result["value"])
    if spots_error != "":
        return spots_error

    var furniture_result := _array_field(state, "furniture", "furniture")
    if not bool(furniture_result["ok"]):
        return String(furniture_result["error"])
    var furniture_error := _furniture_state_error(furniture_result["value"])
    if furniture_error != "":
        return furniture_error

    var relationships_result := _dict_field(state, "relationships", "relationships")
    if not bool(relationships_result["ok"]):
        return String(relationships_result["error"])
    var relationships_error := _relationship_state_error(relationships_result["value"])
    if relationships_error != "":
        return relationships_error

    var summary_field := _field(
        state,
        "pending_morning_summary",
        "pending_morning_summary",
    )
    if not bool(summary_field["ok"]):
        return String(summary_field["error"])
    var summary_error := _morning_summary_state_error(
        summary_field["value"],
        state,
        expected_cells.size(),
    )
    if summary_error != "":
        return summary_error

    var tools_result := _array_field(state, "owned_tools", "owned_tools")
    if not bool(tools_result["ok"]):
        return String(tools_result["error"])
    var tools_error := _owned_tools_state_error(tools_result["value"])
    if tools_error != "":
        return tools_error

    var story_result := _dict_field(state, "story", "story")
    if not bool(story_result["ok"]):
        return String(story_result["error"])
    var story: Dictionary = story_result["value"]
    for beat_key in story:
        var beat_result := _named(beat_key, StoryRules.ids(), "story beat %s" % beat_key)
        if not bool(beat_result["ok"]):
            return String(beat_result["error"])
        var beat_day := _whole_int(story[beat_key], "story day for %s" % beat_key)
        if not bool(beat_day["ok"]):
            return String(beat_day["error"])
        if int(beat_day["value"]) < 1 or int(beat_day["value"]) > day:
            return "story day for %s is out of range" % beat_key

    var husks_result := _array_field(state, "husks", "husks")
    if not bool(husks_result["ok"]):
        return String(husks_result["error"])
    var husks: Array = husks_result["value"]
    var husks_error := _husks_state_error(husks, farm_result["value"], expected_cells, day, story)
    if husks_error != "":
        return husks_error
    if husks.size() > int(withered_result["value"]):
        return "husks are more than the last season change cleared"

    var read_result := _non_negative_int_field(state, "messages_read", "messages_read")
    if not bool(read_result["ok"]):
        return String(read_result["error"])
    if int(read_result["value"]) > StoryRules.chats(story).size():
        return "messages_read is above the arrived chats"

    var parcel_result := _dict_field(state, "parcel", "parcel")
    if not bool(parcel_result["ok"]):
        return String(parcel_result["error"])
    return _parcel_state_error(parcel_result["value"], tools_result["value"])

static func _field(map: Dictionary, key: String, label: String) -> Dictionary:
    if not map.has(key):
        return {"ok": false, "error": "%s is missing" % label}
    return {"ok": true, "value": map[key]}

static func _dictionary(value: Variant, label: String) -> Dictionary:
    if not (value is Dictionary):
        return {"ok": false, "error": "%s must be a Dictionary" % label}
    return {"ok": true, "value": value}

static func _array(value: Variant, label: String) -> Dictionary:
    if not (value is Array):
        return {"ok": false, "error": "%s must be an Array" % label}
    return {"ok": true, "value": value}

static func _whole_int(value: Variant, label: String) -> Dictionary:
    if value is int:
        return {"ok": true, "value": value}
    if not (value is float):
        return {"ok": false, "error": "%s must be an integer" % label}
    var number := float(value)
    if not is_finite(number) or number != floor(number):
        return {"ok": false, "error": "%s must be an integer" % label}
    if number < -9223372036854775808.0 or number >= 9223372036854775808.0:
        return {"ok": false, "error": "%s is out of range" % label}
    return {"ok": true, "value": int(number)}

static func _named(value: Variant, allowed: Array[StringName], label: String) -> Dictionary:
    if not (value is String or value is StringName):
        return {"ok": false, "error": "%s must be a name" % label}
    var key := StringName(value)
    if allowed.find(key) < 0:
        return {"ok": false, "error": "%s is unknown" % label}
    return {"ok": true, "value": key}

static func named_dictionary_value(map: Dictionary, key: StringName, label: String) -> Dictionary:
    if map.has(key):
        return {"ok": true, "value": map[key]}
    var string_key := String(key)
    if map.has(string_key):
        return {"ok": true, "value": map[string_key]}
    return {"ok": false, "error": "%s is missing" % label}

static func _int_field(map: Dictionary, key: String, label: String) -> Dictionary:
    var field := _field(map, key, label)
    if not bool(field["ok"]):
        return field
    return _whole_int(field["value"], label)

static func _non_negative_int_result(raw: Dictionary, label: String) -> Dictionary:
    if not bool(raw["ok"]):
        return raw
    var result := _whole_int(raw["value"], label)
    if not bool(result["ok"]):
        return result
    if int(result["value"]) < 0:
        return {"ok": false, "error": "%s must be non-negative" % label}
    return result

static func _non_negative_int_field(map: Dictionary, key: String, label: String) -> Dictionary:
    return _non_negative_int_result(_field(map, key, label), label)

static func _non_negative_named_int(map: Dictionary, key: StringName, label: String) -> Dictionary:
    return _non_negative_int_result(named_dictionary_value(map, key, label), label)

static func _named_field(
    map: Dictionary,
    key: String,
    allowed: Array[StringName],
    label: String,
) -> Dictionary:
    var field := _field(map, key, label)
    if not bool(field["ok"]):
        return field
    return _named(field["value"], allowed, label)

static func _bool_field(map: Dictionary, key: String, label: String) -> Dictionary:
    var field := _field(map, key, label)
    if not bool(field["ok"]):
        return field
    if not (field["value"] is bool):
        return {"ok": false, "error": "%s must be a boolean" % label}
    return {"ok": true, "value": field["value"]}

static func _dict_field(map: Dictionary, key: String, label: String) -> Dictionary:
    var field := _field(map, key, label)
    if not bool(field["ok"]):
        return field
    return _dictionary(field["value"], label)

static func _array_field(map: Dictionary, key: String, label: String) -> Dictionary:
    var field := _field(map, key, label)
    if not bool(field["ok"]):
        return field
    return _array(field["value"], label)

## A shipping tally: one non-negative count per sellable item.
static func _counts_state_error(value: Dictionary) -> String:
    var sellable := ItemRules.sellable_ids()
    if value.size() != sellable.size():
        return "shipping counts must contain exactly the sellable items"
    for key in sellable:
        var count_result := _non_negative_named_int(value, key, "shipping count %s" % key)
        if not bool(count_result["ok"]):
            return String(count_result["error"])
    return ""

static func _store_state_error(value: Dictionary, label: String) -> String:
    for key in value:
        var item_result := _named(key, ItemRules.ids(), "%s item %s" % [label, key])
        if not bool(item_result["ok"]):
            return String(item_result["error"])
        var item_id: StringName = item_result["value"]
        var count_result := _whole_int(value[key], "%s %s" % [label, item_id])
        if not bool(count_result["ok"]):
            return String(count_result["error"])
        if int(count_result["value"]) <= 0:
            return "%s %s must be positive" % [label, item_id]
    return ""

static func _tutorial_state_error(value: Dictionary) -> String:
    var tutorial_keys := ContentRules.tutorial_keys()
    if value.size() != tutorial_keys.size():
        return "tutorial must contain exactly the tutorial keys"
    for id in tutorial_keys:
        var field := named_dictionary_value(value, id, "tutorial %s" % id)
        if not bool(field["ok"]):
            return String(field["error"])
        if not (field["value"] is bool):
            return "tutorial %s must be a boolean" % id
    return ""

static func _owned_tools_state_error(value: Array) -> String:
    var seen: Array[StringName] = []
    for index in value.size():
        var tool_result := _named(value[index], CatalogRules.tool_ids(), "owned_tools[%d]" % index)
        if not bool(tool_result["ok"]):
            return String(tool_result["error"])
        if seen.has(tool_result["value"]):
            return "owned_tools[%d] is a duplicate" % index
        seen.append(tool_result["value"])
    return ""

static func _parcel_state_error(value: Dictionary, owned_tools: Array) -> String:
    var online := CatalogRules.items_for(CatalogRules.Store.KUMO_MART)
    var owned := CatalogRules.canonical_tools(owned_tools)
    for key in value:
        var item_result := _named(key, online, "parcel item")
        if not bool(item_result["ok"]):
            return String(item_result["error"])
        var item_id: StringName = item_result["value"]
        var quantity_result := _whole_int(value[key], "parcel %s" % item_id)
        if not bool(quantity_result["ok"]):
            return String(quantity_result["error"])
        var quantity := int(quantity_result["value"])
        if quantity <= 0:
            return "parcel %s must be positive" % item_id
        if CatalogRules.is_tool_item(item_id) and (quantity != 1 or owned.has(item_id)):
            return "parcel %s must be one tool not yet owned" % item_id
    return ""

## The farmhouse layout: `{item, cell, flipped}` per piece, each a known
## furniture item on a cell, and the whole layout following the placement
## rule (HouseContract.can_place()).
static func _furniture_state_error(value: Array) -> String:
    var layout: Array = []
    for index in value.size():
        var label := "furniture[%d]" % index
        var piece_result := _dictionary(value[index], label)
        if not bool(piece_result["ok"]):
            return String(piece_result["error"])
        var piece: Dictionary = piece_result["value"]
        if piece.size() != 3:
            return "%s has an invalid shape" % label
        var item_result := _field(piece, "item", label + ".item")
        if not bool(item_result["ok"]):
            return String(item_result["error"])
        var named_item := _named(item_result["value"], ItemRules.furniture_ids(), label + ".item")
        if not bool(named_item["ok"]):
            return String(named_item["error"])
        var cell_result := _field(piece, "cell", label + ".cell")
        if not bool(cell_result["ok"]):
            return String(cell_result["error"])
        if not (cell_result["value"] is Vector2i):
            return "%s.cell must be a cell" % label
        var flipped_result := _bool_field(piece, "flipped", label + ".flipped")
        if not bool(flipped_result["ok"]):
            return String(flipped_result["error"])
        layout.append({
            "item": named_item["value"],
            "cell": cell_result["value"],
            "flipped": flipped_result["value"],
        })
    if not HouseContract.layout_is_valid(layout):
        return "furniture does not follow the placement rule"
    return ""

## One entry per HillsContract spot in its order: hits left within the
## kind's hits, and nights to regrow set exactly while it is used up.
static func _spots_state_error(value: Array) -> String:
    if value.size() != HillsContract.spot_count():
        return "spots must contain exactly the authored hills spots"
    for index in value.size():
        var label := "spots[%d]" % index
        var spot_result := _dictionary(value[index], label)
        if not bool(spot_result["ok"]):
            return String(spot_result["error"])
        var spot: Dictionary = spot_result["value"]
        if spot.size() != 3:
            return "%s has an invalid shape" % label
        var cell_field := _field(spot, "cell", label + ".cell")
        if not bool(cell_field["ok"]):
            return String(cell_field["error"])
        if not (cell_field["value"] is Vector2i) or cell_field["value"] != HillsContract.spot_cell(index):
            return "%s.cell does not match the authored hills spots" % label
        var kind := HillsContract.spot_kind(index)
        var hits_result := _non_negative_int_field(spot, "hits_left", label + ".hits_left")
        if not bool(hits_result["ok"]):
            return String(hits_result["error"])
        var hits_left := int(hits_result["value"])
        if hits_left > GatherRules.hits(kind):
            return "%s.hits_left is out of range" % label
        var regrow_result := _non_negative_int_field(spot, "regrow_nights", label + ".regrow_nights")
        if not bool(regrow_result["ok"]):
            return String(regrow_result["error"])
        var regrow_nights := int(regrow_result["value"])
        if regrow_nights > GatherRules.regrow_nights(kind):
            return "%s.regrow_nights is out of range" % label
        if (hits_left == 0) != (regrow_nights > 0):
            return "%s must be regrowing exactly while it is used up" % label
    return ""

static func _farm_state_error(value: Array, expected_cells: Array[Vector2i]) -> String:
    if value.size() != expected_cells.size():
        return "farm must contain exactly the authored farm cells"
    for index in value.size():
        var tile_result := _dictionary(value[index], "farm[%d]" % index)
        if not bool(tile_result["ok"]):
            return String(tile_result["error"])
        var tile: Dictionary = tile_result["value"]
        if tile.size() != 3:
            return "farm[%d] has an invalid shape" % index

        var cell_field := _field(tile, "cell", "farm[%d].cell" % index)
        if not bool(cell_field["ok"]):
            return String(cell_field["error"])
        if not (cell_field["value"] is Vector2i):
            return "farm[%d].cell must be a Vector2i" % index
        if cell_field["value"] != expected_cells[index]:
            return "farm[%d].cell does not match the authored farm order" % index

        var tilled_result := _bool_field(tile, "tilled", "farm[%d].tilled" % index)
        if not bool(tilled_result["ok"]):
            return String(tilled_result["error"])

        var crop_field := _field(tile, "crop", "farm[%d].crop" % index)
        if not bool(crop_field["ok"]):
            return String(crop_field["error"])
        if crop_field["value"] == null:
            continue
        var crop_result := _dictionary(crop_field["value"], "farm[%d].crop" % index)
        if not bool(crop_result["ok"]):
            return String(crop_result["error"])
        var crop: Dictionary = crop_result["value"]
        if crop.size() != 4:
            return "farm[%d].crop has an invalid shape" % index

        var kind_result := _named_field(
            crop,
            "kind",
            GameRules.CROP_KEYS,
            "farm[%d].crop.kind" % index,
        )
        if not bool(kind_result["ok"]):
            return String(kind_result["error"])
        var kind := GameRules.CROP_KEYS.find(StringName(kind_result["value"]))

        var growth_result := _int_field(
            crop,
            "growth",
            "farm[%d].crop.growth" % index,
        )
        if not bool(growth_result["ok"]):
            return String(growth_result["error"])
        var growth := int(growth_result["value"])
        if growth < 0 or growth > GameRules.growth_nights(kind):
            return "farm[%d].crop.growth is out of range" % index

        var dry_nights_result := _non_negative_int_field(
            crop,
            "dry_nights",
            "farm[%d].crop.dry_nights" % index,
        )
        if not bool(dry_nights_result["ok"]):
            return String(dry_nights_result["error"])
        if int(dry_nights_result["value"]) >= GameRules.DRY_NIGHTS_TO_WITHER:
            return "farm[%d].crop.dry_nights is out of range" % index

        var watered_result := _bool_field(
            crop,
            "watered_today",
            "farm[%d].crop.watered_today" % index,
        )
        if not bool(watered_result["ok"]):
            return String(watered_result["error"])
        if (
            int(dry_nights_result["value"]) > 0
            and (
                bool(watered_result["value"])
                or GameRules.is_mature(kind, growth)
            )
        ):
            return "farm[%d].crop.dry_nights must be zero on a mature or watered crop" % index
        if not bool(tilled_result["value"]):
            return "farm[%d] cannot contain a crop on untilled soil" % index
    return ""

## The closed month's weather: a whole month of it, or none before the first
## month has closed.
static func _last_month_weather_state_error(value: Array, day: int) -> String:
    var month_start := CalendarRules.month_start(day)
    var expected := 0 if month_start == 1 else CalendarRules.day_of_month(month_start - 1)
    if value.size() != expected:
        return "last_month_weather must contain one entry per day of last month"
    for index in value.size():
        var weather := _named(value[index], GameRules.WEATHER_KEYS, "last_month_weather[%d]" % index)
        if not bool(weather["ok"]):
            return String(weather["error"])
    return ""

## The season change's husks: `{cell, kind, growth}` each, on a tilled farm
## cell that has no crop, and only on a season's first morning or while a farm
## beat still waits to show them.
static func _husks_state_error(
    value: Array, farm: Array, expected_cells: Array[Vector2i], day: int, story: Dictionary
) -> String:
    var fresh := day > 1 and CalendarRules.is_season_start(day)
    if (
        not value.is_empty()
        and not fresh
        and StoryRules.due_beat(StoryRules.Trigger.ON_FARM, 0, story, day) == &""
    ):
        return "husks need a season's first morning or a waiting farm scene"
    var seen: Array[Vector2i] = []
    for index in value.size():
        var label := "husks[%d]" % index
        var husk_result := _dictionary(value[index], label)
        if not bool(husk_result["ok"]):
            return String(husk_result["error"])
        var husk: Dictionary = husk_result["value"]
        if husk.size() != 3:
            return "%s has an invalid shape" % label
        var cell_field := _field(husk, "cell", label + ".cell")
        if not bool(cell_field["ok"]):
            return String(cell_field["error"])
        if not (cell_field["value"] is Vector2i):
            return "%s.cell must be a Vector2i" % label
        var cell: Vector2i = cell_field["value"]
        var tile_index := expected_cells.find(cell)
        if tile_index == -1 or seen.has(cell):
            return "%s.cell must be a farm cell of its own" % label
        seen.append(cell)
        var tile: Dictionary = farm[tile_index]
        if not bool(tile["tilled"]) or tile["crop"] != null:
            return "%s.cell must be tilled soil with no crop" % label
        var kind_result := _named_field(husk, "kind", GameRules.CROP_KEYS, label + ".kind")
        if not bool(kind_result["ok"]):
            return String(kind_result["error"])
        var kind := GameRules.CROP_KEYS.find(StringName(kind_result["value"]))
        if GameRules.grows_on(kind, day):
            return "%s.kind must be out of season" % label
        var growth_result := _non_negative_int_field(husk, "growth", label + ".growth")
        if not bool(growth_result["ok"]):
            return String(growth_result["error"])
        if int(growth_result["value"]) > GameRules.growth_nights(kind):
            return "%s.growth is out of range" % label
    return ""

static func _relationship_state_error(value: Dictionary) -> String:
    if value.size() != VillagerRules.VILLAGER_KEYS.size():
        return "relationships must contain exactly the villager keys"
    for id in range(VillagerRules.VillagerId.size()):
        var key := VillagerRules.villager_key(id)
        var relationship_field := named_dictionary_value(
            value,
            key,
            "relationship %s" % key,
        )
        if not bool(relationship_field["ok"]):
            return String(relationship_field["error"])
        var relationship_result := _dictionary(
            relationship_field["value"],
            "relationship %s" % key,
        )
        if not bool(relationship_result["ok"]):
            return String(relationship_result["error"])
        var relationship: Dictionary = relationship_result["value"]
        if relationship.size() != 4:
            return "relationship %s has an invalid shape" % key

        var points_result := _non_negative_int_field(
            relationship,
            "points",
            "relationship %s.points" % key,
        )
        if not bool(points_result["ok"]):
            return String(points_result["error"])

        for field_name in ["talked_today", "gifted_today", "close_friend_dialogue_seen"]:
            var flag_result := _bool_field(
                relationship,
                field_name,
                "relationship %s.%s" % [key, field_name],
            )
            if not bool(flag_result["ok"]):
                return String(flag_result["error"])
    return ""

static func _morning_summary_state_error(
    value: Variant,
    state: Dictionary,
    farm_cell_count: int,
) -> String:
    if value == null:
        return ""
    var summary_result := _dictionary(value, "pending_morning_summary")
    if not bool(summary_result["ok"]):
        return String(summary_result["error"])
    var summary: Dictionary = summary_result["value"]
    if summary.size() != 12:
        return "pending_morning_summary has an invalid shape"

    var completed_day_result := _int_field(
        summary,
        "completed_day",
        "completed_day",
    )
    if not bool(completed_day_result["ok"]):
        return String(completed_day_result["error"])
    var completed_day := int(completed_day_result["value"])
    if completed_day < 1:
        return "completed_day is out of range"

    var next_day_result := _int_field(summary, "next_day", "next_day")
    if not bool(next_day_result["ok"]):
        return String(next_day_result["error"])
    var next_day := int(next_day_result["value"])
    if next_day < 1:
        return "next_day is out of range"

    if next_day != int(state["day"]):
        return "pending_morning_summary.next_day does not match day"
    if completed_day != next_day - 1:
        return "pending_morning_summary.completed_day does not precede next_day"

    var crops_advanced_result := _int_field(
        summary,
        "crops_advanced",
        "crops_advanced",
    )
    if not bool(crops_advanced_result["ok"]):
        return String(crops_advanced_result["error"])
    if (
        int(crops_advanced_result["value"]) < 0
        or int(crops_advanced_result["value"]) > farm_cell_count
    ):
        return "crops_advanced is out of range"

    var crops_withered_result := _int_field(
        summary,
        "crops_withered",
        "crops_withered",
    )
    if not bool(crops_withered_result["ok"]):
        return String(crops_withered_result["error"])
    if (
        int(crops_withered_result["value"]) < 0
        or int(crops_withered_result["value"]) > farm_cell_count
    ):
        return "crops_withered is out of range"

    var season_withered_result := _int_field(summary, "season_withered", "season_withered")
    if not bool(season_withered_result["ok"]):
        return String(season_withered_result["error"])
    var season_withered := int(season_withered_result["value"])
    if season_withered < 0 or season_withered > farm_cell_count:
        return "season_withered is out of range"
    if season_withered > 0 and not CalendarRules.is_season_start(next_day):
        return "season_withered needs a season's first morning"

    var next_weather_result := _named_field(
        summary,
        "next_weather",
        GameRules.WEATHER_KEYS,
        "next_weather",
    )
    if not bool(next_weather_result["ok"]):
        return String(next_weather_result["error"])
    if StringName(next_weather_result["value"]) != StringName(state["weather"]):
        return "pending_morning_summary.next_weather does not match weather"

    var stamina_restored_result := _int_field(
        summary,
        "stamina_restored",
        "stamina_restored",
    )
    if not bool(stamina_restored_result["ok"]):
        return String(stamina_restored_result["error"])
    if (
        int(stamina_restored_result["value"]) < 0
        or int(stamina_restored_result["value"]) > GameRules.MAX_STAMINA
    ):
        return "stamina_restored is out of range"

    var shipments_result := _array_field(summary, "shipments", "shipments")
    if not bool(shipments_result["ok"]):
        return String(shipments_result["error"])
    var shipments: Array = shipments_result["value"]
    for index in shipments.size():
        var line_result := _dictionary(shipments[index], "shipments[%d]" % index)
        if not bool(line_result["ok"]):
            return String(line_result["error"])
        var line: Dictionary = line_result["value"]
        if line.size() != 3:
            return "shipments[%d] has an invalid shape" % index

        var item_result := _named_field(
            line,
            "item",
            ItemRules.sellable_ids(),
            "shipments[%d].item" % index,
        )
        if not bool(item_result["ok"]):
            return String(item_result["error"])

        var quantity_result := _non_negative_int_field(
            line,
            "quantity",
            "shipments[%d].quantity" % index,
        )
        if not bool(quantity_result["ok"]):
            return String(quantity_result["error"])

        var amount_result := _non_negative_int_field(
            line,
            "amount",
            "shipments[%d].amount" % index,
        )
        if not bool(amount_result["ok"]):
            return String(amount_result["error"])

    var shipping_income_result := _non_negative_int_field(
        summary,
        "shipping_income",
        "shipping_income",
    )
    if not bool(shipping_income_result["ok"]):
        return String(shipping_income_result["error"])

    var money_after_shipping_result := _int_field(
        summary,
        "money_after_shipping",
        "money_after_shipping",
    )
    if not bool(money_after_shipping_result["ok"]):
        return String(money_after_shipping_result["error"])
    if int(money_after_shipping_result["value"]) != int(state["money"]):
        return "pending_morning_summary.money_after_shipping does not match money"

    var delivered_result := _array_field(summary, "delivered", "delivered")
    if not bool(delivered_result["ok"]):
        return String(delivered_result["error"])
    var delivered: Array = delivered_result["value"]
    for index in delivered.size():
        var line_result := _dictionary(delivered[index], "delivered[%d]" % index)
        if not bool(line_result["ok"]):
            return String(line_result["error"])
        var line: Dictionary = line_result["value"]
        if line.size() != 3:
            return "delivered[%d] has an invalid shape" % index
        var item_result := _named_field(
            line,
            "item",
            CatalogRules.items_for(CatalogRules.Store.KUMO_MART),
            "delivered[%d].item" % index,
        )
        if not bool(item_result["ok"]):
            return String(item_result["error"])
        var quantity_result := _int_field(line, "quantity", "delivered[%d].quantity" % index)
        if not bool(quantity_result["ok"]):
            return String(quantity_result["error"])
        if int(quantity_result["value"]) <= 0:
            return "delivered[%d].quantity must be positive" % index
        var warehoused_result := _non_negative_int_field(
            line, "warehoused", "delivered[%d].warehoused" % index
        )
        if not bool(warehoused_result["ok"]):
            return String(warehoused_result["error"])
        if int(warehoused_result["value"]) > int(quantity_result["value"]):
            return "delivered[%d].warehoused exceeds its quantity" % index

    # The month report rides the summary of the night that closed a month.
    var month_field := _field(summary, "month_shipped", "pending_morning_summary.month_shipped")
    if not bool(month_field["ok"]):
        return String(month_field["error"])
    if month_field["value"] == null:
        return ""
    var month_result := _dictionary(month_field["value"], "pending_morning_summary.month_shipped")
    if not bool(month_result["ok"]):
        return String(month_result["error"])
    if not CalendarRules.is_market_day(completed_day):
        return "pending_morning_summary.month_shipped needs a month's last day"
    return _counts_state_error(month_result["value"])

static func _seed_slots_state_error(slots: Array) -> String:
    if slots.size() != SeedSlots.SLOT_COUNT:
        return "seed_slots must contain exactly %d entries" % SeedSlots.SLOT_COUNT
    var seen: Dictionary = {}
    for index in slots.size():
        var entry: Variant = slots[index]
        if not (entry is String or entry is StringName):
            return "seed_slots[%d] must be a name" % index
        var seed_id := StringName(entry)
        if seed_id == &"":
            continue
        if not SeedSlots.is_seed_item(seed_id):
            return "seed_slots[%d] is not a known seed item" % index
        if seen.has(seed_id):
            return "seed_slots contains duplicate seed %s" % seed_id
        seen[seed_id] = true
    return ""
