extends GutTest

const FARM_CELL := WorldContract.FARM_PATCH.position

func _plant_turnip(session: GameSession, cell: Vector2i = FARM_CELL) -> void:
    assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)

func _session_with_morning_summary() -> GameSession:
    var session := GameSession.new(func() -> float: return 0.9)
    _plant_turnip(session)
    assert_eq(session.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    return session

func test_state_error_returns_messages_for_missing_and_wrong_typed_fields() -> void:
    assert_ne(SessionStateValidator.state_error({}), "")

    var bad_day := GameSession.new().state()
    bad_day["day"] = "two"
    assert_ne(SessionStateValidator.state_error(bad_day), "")

    var bad_counts := GameSession.new().state()
    bad_counts["bag"] = []
    assert_ne(SessionStateValidator.state_error(bad_counts), "")

    var bad_farm := GameSession.new().state()
    bad_farm["farm"] = "farm"
    assert_ne(SessionStateValidator.state_error(bad_farm), "")

func test_weather_history_requires_one_entry_per_day_of_this_month() -> void:
    var state := GameSession.new().state()
    state["weather_history"] = []
    assert_eq(
        SessionStateValidator.state_error(state),
        "weather_history must contain one entry per day of this month",
    )

    # On 2 April the history restarts: two entries, not thirty-three.
    state["day"] = 33
    state["weather_history"] = [&"sunny", &"sunny"]
    state["last_month_weather"] = SeasonFixture.last_month_weather(&"sunny", 33)
    assert_eq(SessionStateValidator.state_error(state), "")
    var march_and_april: Array = []
    for _day in 33:
        march_and_april.append(&"sunny")
    state["weather_history"] = march_and_april
    assert_ne(SessionStateValidator.state_error(state), "")

func test_weather_history_rejects_invalid_entry() -> void:
    var state := GameSession.new().state()
    state["day"] = 2
    state["weather_history"] = [&"sunny", &"stormy"]
    assert_eq(SessionStateValidator.state_error(state), "weather_history[1] is unknown")

func test_weather_history_requires_final_entry_to_match_current_weather() -> void:
    var state := GameSession.new().state()
    state["weather_history"] = [&"rainy"]
    assert_eq(
        SessionStateValidator.state_error(state),
        "weather_history final entry must match weather",
    )

func test_state_error_rejects_invalid_current_rule_shapes() -> void:
    var valid := GameSession.new().state()
    assert_eq(SessionStateValidator.state_error(valid), "")
    var candidates: Array[Dictionary] = []
    var invalid: Dictionary = valid.duplicate(true)

    invalid["day"] = 0
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["time_minutes"] = GameRules.ACTION_CUTOFF_MINUTES + 1
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["stamina"] = GameRules.MAX_STAMINA + 1
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["money"] = -1
    candidates.append(invalid)

    invalid = valid.duplicate(true)
    invalid["pending_shipment"][&"turnip"] = -1
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["bag"][&"turnip_seeds"] = -1
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["warehouse"][&"turnip"] = 0
    candidates.append(invalid)

    invalid = valid.duplicate(true)
    invalid["weather"] = &"unknown"
    candidates.append(invalid)

    var bad_slots := valid.duplicate(true)
    bad_slots["seed_slots"].pop_back()
    candidates.append(bad_slots)
    bad_slots = valid.duplicate(true)
    bad_slots["seed_slots"] = [42, &"", &"", &"", &"", &"", &"", &""]
    candidates.append(bad_slots)
    bad_slots = valid.duplicate(true)
    bad_slots["seed_slots"][0] = &"unknown_seeds"
    candidates.append(bad_slots)
    bad_slots = valid.duplicate(true)
    bad_slots["seed_slots"][0] = &"turnip"
    candidates.append(bad_slots)
    bad_slots = valid.duplicate(true)
    bad_slots["seed_slots"][1] = &"turnip_seeds"
    candidates.append(bad_slots)
    for bad_picked in [-1, SeedSlots.SLOT_COUNT, 1.5, "0"]:
        var bad_pick := valid.duplicate(true)
        bad_pick["picked_slot"] = bad_picked
        candidates.append(bad_pick)

    invalid = valid.duplicate(true)
    invalid["pending_shipment"].erase(&"turnip")
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["pending_shipment"][&"extra"] = 0
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["bag"][&"extra"] = 1
    candidates.append(invalid)

    invalid = valid.duplicate(true)
    invalid["farm"].pop_back()
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    var first_farm_entry: Dictionary = invalid["farm"][0]
    invalid["farm"][0] = invalid["farm"][1]
    invalid["farm"][1] = first_farm_entry
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["farm"][0]["cell"] = Vector2i(0, 0)
    candidates.append(invalid)

    invalid = valid.duplicate(true)
    invalid["farm"][0]["crop"] = {
        "kind": &"turnip",
        "growth": 0,
        "dry_nights": 0,
        "watered_today": false,
    }
    assert_eq(
        SessionStateValidator.state_error(invalid),
        "farm[0] cannot contain a crop on untilled soil",
    )
    invalid = valid.duplicate(true)
    invalid["farm"][0]["tilled"] = true
    invalid["farm"][0]["crop"] = {
        "kind": &"turnip",
        "growth": GameRules.growth_nights(GameRules.CropKind.TURNIP) + 1,
        "dry_nights": 0,
        "watered_today": false,
    }
    assert_eq(
        SessionStateValidator.state_error(invalid),
        "farm[0].crop.growth is out of range",
    )

    invalid = valid.duplicate(true)
    invalid["relationships"].erase(&"resident")
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["relationships"][&"extra"] = {
        "points": 0,
        "talked_today": false,
        "gifted_today": false,
        "close_friend_dialogue_seen": false,
    }
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["relationships"][&"resident"]["talked_today"] = "yes"
    candidates.append(invalid)

    var with_summary := _session_with_morning_summary().state()

    invalid = with_summary.duplicate(true)
    invalid["pending_morning_summary"]["next_day"] += 1
    candidates.append(invalid)
    invalid = with_summary.duplicate(true)
    invalid["pending_morning_summary"]["next_weather"] = &"rainy"
    candidates.append(invalid)
    invalid = with_summary.duplicate(true)
    invalid["pending_morning_summary"]["money_after_shipping"] += 1
    candidates.append(invalid)
    invalid = with_summary.duplicate(true)
    invalid["pending_morning_summary"]["shipments"].append({
        "crop": &"unknown",
        "quantity": 1,
        "amount": 1,
    })
    candidates.append(invalid)
    invalid = with_summary.duplicate(true)
    invalid["pending_morning_summary"]["shipments"].append({
        "crop": &"turnip",
        "quantity": -1,
        "amount": 1,
    })
    candidates.append(invalid)

    for candidate in candidates:
        assert_ne(SessionStateValidator.state_error(candidate), "")

func test_state_error_validates_dry_nights_shape_and_range() -> void:
    var valid := GameSession.new().state()
    valid["farm"][0]["tilled"] = true
    valid["farm"][0]["crop"] = {
        "kind": &"turnip",
        "growth": 0,
        "dry_nights": 0,
        "watered_today": false,
    }
    assert_eq(SessionStateValidator.state_error(valid), "")

    var one_dry_night := valid.duplicate(true)
    one_dry_night["farm"][0]["crop"]["dry_nights"] = 1
    assert_eq(SessionStateValidator.state_error(one_dry_night), "")

    var invalid := valid.duplicate(true)
    invalid["farm"][0]["crop"]["dry_nights"] = 1
    invalid["farm"][0]["crop"]["watered_today"] = true
    assert_eq(
        SessionStateValidator.state_error(invalid),
        "farm[0].crop.dry_nights must be zero on a mature or watered crop",
    )

    invalid = valid.duplicate(true)
    invalid["farm"][0]["crop"]["growth"] = GameRules.growth_nights(GameRules.CropKind.TURNIP)
    invalid["farm"][0]["crop"]["dry_nights"] = 1
    assert_eq(
        SessionStateValidator.state_error(invalid),
        "farm[0].crop.dry_nights must be zero on a mature or watered crop",
    )

    invalid = valid.duplicate(true)
    invalid["farm"][0]["crop"].erase("dry_nights")
    assert_ne(SessionStateValidator.state_error(invalid), "")

    invalid = valid.duplicate(true)
    invalid["farm"][0]["crop"]["dry_nights"] = 0.5
    assert_eq(
        SessionStateValidator.state_error(invalid),
        "farm[0].crop.dry_nights must be an integer",
    )

    invalid = valid.duplicate(true)
    invalid["farm"][0]["crop"]["dry_nights"] = -1
    assert_eq(
        SessionStateValidator.state_error(invalid),
        "farm[0].crop.dry_nights must be non-negative",
    )

    invalid = valid.duplicate(true)
    invalid["farm"][0]["crop"]["dry_nights"] = 2
    assert_eq(
        SessionStateValidator.state_error(invalid),
        "farm[0].crop.dry_nights is out of range",
    )

func test_state_error_validates_crops_withered_shape_and_range() -> void:
    var valid := _session_with_morning_summary().state()
    assert_eq(valid["pending_morning_summary"].get("crops_withered", -1), 0)
    assert_eq(SessionStateValidator.state_error(valid), "")

    var max_count := valid.duplicate(true)
    max_count["pending_morning_summary"]["crops_withered"] = WorldContract.farm_cells().size()
    assert_eq(SessionStateValidator.state_error(max_count), "")

    var invalid := valid.duplicate(true)
    invalid["pending_morning_summary"].erase("crops_withered")
    assert_ne(SessionStateValidator.state_error(invalid), "")

    invalid = valid.duplicate(true)
    invalid["pending_morning_summary"]["crops_withered"] = "zero"
    assert_eq(
        SessionStateValidator.state_error(invalid),
        "crops_withered must be an integer",
    )

    invalid = valid.duplicate(true)
    invalid["pending_morning_summary"]["crops_withered"] = -1
    assert_eq(
        SessionStateValidator.state_error(invalid),
        "crops_withered is out of range",
    )

    invalid = valid.duplicate(true)
    invalid["pending_morning_summary"]["crops_withered"] = WorldContract.farm_cells().size() + 1
    assert_eq(
        SessionStateValidator.state_error(invalid),
        "crops_withered is out of range",
    )

func test_state_error_holds_season_withered_to_a_seasons_first_morning() -> void:
    var ordinary := _session_with_morning_summary().state()
    assert_eq(ordinary["pending_morning_summary"].get("season_withered", -1), 0)
    assert_eq(SessionStateValidator.state_error(ordinary), "")

    var invalid := ordinary.duplicate(true)
    invalid["pending_morning_summary"].erase("season_withered")
    assert_ne(SessionStateValidator.state_error(invalid), "")

    invalid = ordinary.duplicate(true)
    invalid["pending_morning_summary"]["season_withered"] = 1
    assert_eq(
        SessionStateValidator.state_error(invalid),
        "season_withered needs a season's first morning",
    )

    # 31 May into 1 June: summer's first morning may count withered crops.
    var summer := SeasonFixture.session_on(SeasonFixture.SUMMER_START - 1)
    assert_eq(HouseFixture.sleep(summer), GameRules.CommandCode.DAY_ADVANCED)
    var season_morning := summer.state()
    season_morning["pending_morning_summary"]["season_withered"] = WorldContract.farm_cells().size()
    assert_eq(SessionStateValidator.state_error(season_morning), "")
    season_morning["pending_morning_summary"]["season_withered"] = -1
    assert_eq(
        SessionStateValidator.state_error(season_morning),
        "season_withered is out of range",
    )

func test_state_error_rejects_invalid_onboarding_and_month_shapes() -> void:
    var valid := GameSession.new().state()
    assert_eq(SessionStateValidator.state_error(valid), "")
    var candidates: Array[Dictionary] = []
    var invalid: Dictionary = valid.duplicate(true)

    for field in [
        "intro_acknowledged",
        "tutorial",
        "shipped",
        "month_shipped",
        "owned_tools",
        "parcel",
    ]:
        invalid = valid.duplicate(true)
        invalid.erase(field)
        candidates.append(invalid)

    invalid = valid.duplicate(true)
    invalid.erase("intro_acknowledged")
    invalid.erase("tutorial")
    invalid.erase("shipped")
    invalid.erase("month_shipped")
    candidates.append(invalid)

    invalid = valid.duplicate(true)
    invalid["intro_acknowledged"] = "yes"
    candidates.append(invalid)

    invalid = valid.duplicate(true)
    invalid["tutorial"].erase(&"farm_basics")
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["tutorial"][&"extra"] = true
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["tutorial"][&"farm_basics"] = 1
    candidates.append(invalid)

    invalid = valid.duplicate(true)
    invalid["shipped"][&"turnip"] = -1
    candidates.append(invalid)

    invalid = valid.duplicate(true)
    invalid["month_shipped"] = "none"
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["month_shipped"][&"turnip"] = -1
    candidates.append(invalid)

    invalid = valid.duplicate(true)
    invalid["owned_tools"] = "light_hoe"
    candidates.append(invalid)
    invalid = valid.duplicate(true)
    invalid["parcel"] = []
    candidates.append(invalid)

    # Sleeping through 31 March leaves the month report on the 1 April
    # morning; only a month's last night may carry one.
    var month_session := GameSession.new(func() -> float: return 0.9)
    while int(month_session.snapshot()["day"]) < 31:
        assert_eq(HouseFixture.sleep(month_session), GameRules.CommandCode.DAY_ADVANCED)
        assert_eq(month_session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(HouseFixture.sleep(month_session), GameRules.CommandCode.DAY_ADVANCED)
    var april_morning := month_session.state()
    assert_eq(SessionStateValidator.state_error(april_morning), "")
    assert_not_null(april_morning["pending_morning_summary"]["month_shipped"])

    invalid = april_morning.duplicate(true)
    invalid["pending_morning_summary"]["month_shipped"] = "none"
    candidates.append(invalid)
    invalid = april_morning.duplicate(true)
    invalid["pending_morning_summary"].erase("month_shipped")
    candidates.append(invalid)

    var mid_month := _session_with_morning_summary().state()
    assert_eq(mid_month["pending_morning_summary"]["month_shipped"], null)
    mid_month["pending_morning_summary"]["month_shipped"] = GameSession.new().state()["shipped"]
    assert_eq(
        SessionStateValidator.state_error(mid_month),
        "pending_morning_summary.month_shipped needs a month's last day",
    )

    for candidate in candidates:
        assert_ne(SessionStateValidator.state_error(candidate), "")

func test_state_error_rejects_out_of_int64_range_floats_on_every_platform() -> void:
    var overflowing := GameSession.new().state()
    overflowing["money"] = 1e19
    assert_eq(SessionStateValidator.state_error(overflowing), "money is out of range")

    overflowing = GameSession.new().state()
    overflowing["day"] = 1e19
    assert_eq(SessionStateValidator.state_error(overflowing), "day is out of range")

    overflowing = GameSession.new().state()
    overflowing["pending_shipment"]["turnip"] = 1e19
    assert_eq(
        SessionStateValidator.state_error(overflowing),
        "shipping count turnip is out of range",
    )

    overflowing = GameSession.new().state()
    overflowing["bag"]["turnip_seeds"] = 1e19
    assert_eq(
        SessionStateValidator.state_error(overflowing),
        "bag turnip_seeds is out of range",
    )

func test_state_error_accepts_large_persisted_values() -> void:
    var large := GameSession.new().state()
    large["money"] = 9223372036854775807
    large["shipped"]["turnip"] = 1000000000
    large["relationships"]["resident"]["points"] = 1000000000
    assert_eq(SessionStateValidator.state_error(large), "")
    assert_true(GameSession.new().restore_state(large))

func test_state_error_tolerates_unknown_top_level_fields() -> void:
    var extra := GameSession.new().state()
    extra["unexpected_field"] = 1
    assert_eq(SessionStateValidator.state_error(extra), "")
    assert_true(GameSession.new().restore_state(extra))

func test_state_error_reports_missing_fields_despite_unknown_fields() -> void:
    var drifted := GameSession.new().state()
    drifted.erase("day")
    drifted["unexpected_field"] = 1
    assert_eq(SessionStateValidator.state_error(drifted), "day is missing")

    drifted = GameSession.new().state()
    drifted.erase("month_shipped")
    drifted["unexpected_field"] = 1
    assert_eq(SessionStateValidator.state_error(drifted), "month_shipped is missing")

func test_state_error_requires_non_negative_shipping_income() -> void:
    var invalid := _session_with_morning_summary().state()
    invalid["pending_morning_summary"]["shipping_income"] = -1
    assert_eq(
        SessionStateValidator.state_error(invalid),
        "shipping_income must be non-negative",
    )

func test_restored_state_remains_valid_after_pending_shipment_payout() -> void:
    var restored := GameSession.new().state()
    restored["money"] = 99999999900
    restored["pending_shipment"][&"turnip"] = 1
    assert_eq(SessionStateValidator.state_error(restored), "")

    var session := GameSession.new(func() -> float: return 0.9)
    assert_true(session.restore_state(restored))
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)

    var after := session.state()
    assert_eq(int(after["money"]), 100000003400)
    assert_eq(SessionStateValidator.state_error(after), "")

func test_named_dictionary_value_reads_stringname_and_string_keys() -> void:
    var by_name := SessionStateValidator.named_dictionary_value(
        {&"turnip": 3},
        &"turnip",
        "crop count turnip",
    )
    assert_true(bool(by_name["ok"]))
    assert_eq(by_name["value"], 3)

    var by_string := SessionStateValidator.named_dictionary_value(
        {"turnip": 3},
        &"turnip",
        "crop count turnip",
    )
    assert_true(bool(by_string["ok"]))
    assert_eq(by_string["value"], 3)

    var missing := SessionStateValidator.named_dictionary_value(
        {},
        &"turnip",
        "crop count turnip",
    )
    assert_false(bool(missing["ok"]))
    assert_eq(missing["error"], "crop count turnip is missing")

func test_state_error_checks_owned_tools_and_the_parcel() -> void:
    var valid := GameSession.new().state()
    valid["owned_tools"] = [&"efficient_can", &"light_hoe"]
    valid["parcel"] = {&"harvest_basket": 1}
    assert_eq(SessionStateValidator.state_error(valid), "")

    var cases: Array = [
        ["owned_tools", [&"turnip_seeds"], "owned_tools[0] is unknown"],
        ["owned_tools", [&"light_hoe", &"light_hoe"], "owned_tools[1] is a duplicate"],
        ["parcel", {&"efficient_can": 1}, "parcel item is unknown"],
        ["parcel", {&"harvest_basket": 0}, "parcel harvest_basket must be positive"],
        ["parcel", {&"harvest_basket": 2}, "parcel harvest_basket must be one tool not yet owned"],
        ["parcel", {&"light_hoe": 1}, "parcel light_hoe must be one tool not yet owned"],
    ]
    for entry in cases:
        var invalid: Dictionary = valid.duplicate(true)
        invalid[entry[0]] = entry[1]
        assert_eq(SessionStateValidator.state_error(invalid), entry[2])

    # Kumo Mart never closes, so a parcel is legal on any day.
    var market_day: Dictionary = valid.duplicate(true)
    market_day["day"] = 31
    var weather_history: Array = []
    for _day in 31:
        weather_history.append(&"sunny")
    market_day["weather_history"] = weather_history
    assert_eq(SessionStateValidator.state_error(market_day), "")

func test_bag_and_warehouse_hold_known_items_as_positive_counts() -> void:
    var state := GameSession.new().state()
    state["bag"] = {"turnip_seeds": 3, "melon": 2}
    state["warehouse"] = {"pumpkin_seeds": 250}
    assert_eq(SessionStateValidator.state_error(state), "")

    state["bag"] = {"pebble": 1}
    assert_eq(SessionStateValidator.state_error(state), "bag item pebble is unknown")

    state["bag"] = {"turnip": 0}
    assert_eq(SessionStateValidator.state_error(state), "bag turnip must be positive")

func test_bag_may_not_exceed_its_stack_limit_but_the_warehouse_may() -> void:
    var state := GameSession.new().state()
    var full := ItemRules.STACK_SIZE * ItemRules.BAG_STACKS
    state["bag"] = {"turnip_seeds": full}
    assert_eq(SessionStateValidator.state_error(state), "")

    state["bag"] = {"turnip_seeds": full + 1}
    assert_eq(SessionStateValidator.state_error(state), "bag holds more stacks than its limit")

    state["bag"] = {}
    state["warehouse"] = {"turnip_seeds": ItemRules.STACK_SIZE * ItemRules.warehouse_stacks(0) + 5}
    assert_eq(SessionStateValidator.state_error(state), "")

func test_story_and_messages_read_hold_known_beats_and_arrived_chats() -> void:
    var missing := GameSession.new().state()
    missing.erase("story")
    assert_eq(SessionStateValidator.state_error(missing), "story is missing")

    var missing_marker := GameSession.new().state()
    missing_marker.erase("messages_read")
    assert_eq(SessionStateValidator.state_error(missing_marker), "messages_read is missing")

    var unknown := GameSession.new().state()
    unknown["story"] = {&"s3_party": 1}
    assert_eq(SessionStateValidator.state_error(unknown), "story beat s3_party is unknown")

    # A key that is no name must refuse before anything restores.
    var session := GameSession.new()
    var before := session.snapshot()
    var not_a_name := session.state()
    not_a_name["story"] = {42: 1}
    not_a_name["money"] = 567
    assert_eq(SessionStateValidator.state_error(not_a_name), "story beat 42 must be a name")
    assert_false(session.restore_state(not_a_name))
    assert_eq(session.snapshot(), before, "a refused restore changes nothing")

    var day_zero := GameSession.new().state()
    day_zero["story"] = {&"s1_chat": 0}
    assert_eq(SessionStateValidator.state_error(day_zero), "story day for s1_chat is out of range")

    var day_after_today := GameSession.new().state()
    day_after_today["story"] = {&"s1_chat": 2}
    assert_eq(SessionStateValidator.state_error(day_after_today), "story day for s1_chat is out of range")

    var unreadable := GameSession.new().state()
    unreadable["story"] = {&"s1_chat": 1}
    unreadable["messages_read"] = 2
    assert_eq(SessionStateValidator.state_error(unreadable), "messages_read is above the arrived chats")

    var valid := GameSession.new().state()
    valid["story"] = {&"s1_chat": 1}
    valid["messages_read"] = 1
    assert_eq(SessionStateValidator.state_error(valid), "")

## HPA-958: the husks, the last season's count and last month's weather.
func test_state_error_rejects_bad_last_month_weather() -> void:
    var first_month := GameSession.new().state()
    first_month["last_month_weather"] = [&"sunny"]
    var wrong_size := "last_month_weather must contain one entry per day of last month"
    assert_eq(SessionStateValidator.state_error(first_month), wrong_size)

    var april := SeasonFixture.session_on(33).state()
    assert_eq(SessionStateValidator.state_error(april), "")
    april["last_month_weather"].pop_back()
    assert_eq(SessionStateValidator.state_error(april), wrong_size, "March has 31 days")
    april["last_month_weather"].append(&"stormy")
    assert_eq(SessionStateValidator.state_error(april), "last_month_weather[30] is unknown")
    april.erase("last_month_weather")
    assert_eq(SessionStateValidator.state_error(april), "last_month_weather is missing")

func test_state_error_rejects_bad_husks() -> void:
    var valid := SeasonFixture.session_on(SeasonFixture.SUMMER_START).state()
    valid["farm"][0]["tilled"] = true
    valid["farm"][1]["tilled"] = true
    valid["last_season_withered"] = 2
    var cells := WorldContract.farm_cells()
    var husk := {"cell": cells[0], "kind": &"turnip", "growth": 1}
    valid["husks"] = [husk]
    assert_eq(SessionStateValidator.state_error(valid), "")

    var cases := {
        "husks must be an Array": func(state: Dictionary) -> void: state["husks"] = {},
        "husks[0] has an invalid shape": func(state: Dictionary) -> void: state["husks"][0].erase("growth"),
        "husks[0].cell must be a Vector2i": func(state: Dictionary) -> void: state["husks"][0]["cell"] = "a",
        "husks[0].cell must be a farm cell of its own":
            func(state: Dictionary) -> void: state["husks"][0]["cell"] = Vector2i.ZERO,
        "husks[1].cell must be a farm cell of its own":
            func(state: Dictionary) -> void: state["husks"].append(husk.duplicate()),
        "husks[0].cell must be tilled soil with no crop":
            func(state: Dictionary) -> void: state["husks"][0]["cell"] = cells[2],
        "husks[0].kind is unknown": func(state: Dictionary) -> void: state["husks"][0]["kind"] = &"rice",
        "husks[0].kind must be out of season":
            func(state: Dictionary) -> void: state["husks"][0]["kind"] = &"tomato",
        "husks[0].growth is out of range": func(state: Dictionary) -> void: state["husks"][0]["growth"] = 99,
        "husks are more than the last season change cleared":
            func(state: Dictionary) -> void: state["last_season_withered"] = 0,
        "last_season_withered must be non-negative":
            func(state: Dictionary) -> void: state["last_season_withered"] = -1,
        "last_season_withered is out of range":
            func(state: Dictionary) -> void: state["last_season_withered"] = cells.size() + 1,
        "last_season_withered is missing":
            func(state: Dictionary) -> void: state.erase("last_season_withered"),
    }
    for expected in cases:
        var broken := valid.duplicate(true)
        (cases[expected] as Callable).call(broken)
        assert_eq(SessionStateValidator.state_error(broken), expected)

    var mid_season := SeasonFixture.session_on(SeasonFixture.SUMMER_START + 1).state()
    mid_season["farm"][0]["tilled"] = true
    mid_season["last_season_withered"] = 1
    mid_season["husks"] = [husk]
    assert_eq(SessionStateValidator.state_error(mid_season), "", "S5 still waits to show them")
    mid_season["story"] = {&"s5_withered": SeasonFixture.SUMMER_START}
    assert_eq(
        SessionStateValidator.state_error(mid_season),
        "husks need a season's first morning or a waiting farm scene",
    )
