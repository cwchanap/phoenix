extends GutTest

const FARM_CELL := WorldContract.FARM_PATCH.position
const SECOND_FARM_CELL := WorldContract.FARM_PATCH.position + Vector2i.RIGHT
# Deep inside the expanded patch: well outside the old 3x3 footprint.
const DEEP_FARM_CELL := WorldContract.FARM_PATCH.position + Vector2i(4, 3)
const MARKET_DAY := 31

func _assert_unchanged(session: GameSession, before: Dictionary) -> void:
    assert_eq(session.snapshot(), before)

func _assert_preview(
    session: GameSession,
    target: Variant,
    expected_code: GameRules.CommandCode,
    expected_action: Variant,
    expected_crop: Variant,
) -> Dictionary:
    var before := session.snapshot()
    var preview: Dictionary = session.preview_target_action(target)
    assert_eq(preview.size(), 5)
    assert_null(preview["spot"])
    assert_eq(preview["code"], expected_code)
    assert_eq(preview["action"], expected_action)
    if expected_crop == null:
        assert_null(preview["crop"])
    else:
        assert_eq(preview["crop"], expected_crop)
    var expected_cost: Dictionary = {}
    if expected_action != null:
        expected_cost = session._cost_for(int(expected_action))
    assert_eq(preview["cost"], expected_cost)
    _assert_unchanged(session, before)
    return preview

func _plant_turnip(session: GameSession, cell: Vector2i = FARM_CELL) -> void:
    assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)

func _grow_and_harvest_turnip(session: GameSession, cell := FARM_CELL) -> void:
    assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
    for _night in 3:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
        assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
        assert_eq(
            session.acknowledge_morning_summary(),
            GameRules.CommandCode.DAY_STARTED,
        )
    assert_eq(session.harvest(cell), GameRules.CommandCode.CROP_HARVESTED)

func _mature_turnip(session: GameSession, cell: Vector2i = FARM_CELL) -> void:
    _plant_turnip(session, cell)
    for _night in GameRules.growth_nights(GameRules.CropKind.TURNIP):
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
        assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
        assert_eq(
            session.acknowledge_morning_summary(),
            GameRules.CommandCode.DAY_STARTED,
        )

func _sleep_and_ack_from_summary(session: GameSession) -> void:
    assert_eq(
        session.acknowledge_morning_summary(),
        GameRules.CommandCode.DAY_STARTED,
    )
    _sleep_and_ack(session)

func _sleep_and_ack(session: GameSession) -> void:
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(
        session.acknowledge_morning_summary(),
        GameRules.CommandCode.DAY_STARTED,
    )

func _seed_harvested(session: GameSession, counts: Array[int]) -> void:
    BagFixture.set_harvested(session, counts)
    var harvested: Dictionary = session.snapshot()["harvested"]
    for kind in GameRules.CropKind.size():
        assert_eq(harvested[GameRules.crop_key(kind)], counts[kind])

func _session_with_money(money: int) -> GameSession:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    seeded["money"] = money
    assert_eq(SessionStateValidator.state_error(seeded), "")
    assert_true(session.restore_state(seeded))
    return session

func _drive_to_town(session: GameSession) -> void:
    assert_eq(
        session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.TRAVELLED,
    )

func _drive_home(session: GameSession) -> void:
    assert_eq(
        session.travel(TownContract.TRUCK_CELL, GameRules.MapId.FARM),
        GameRules.CommandCode.TRAVELLED,
    )

func _purchase_upgrade(session: GameSession) -> void:
    _drive_to_town(session)
    assert_eq(
        session.buy_tool(&"efficient_can", TownContract.SHOP_CELL),
        GameRules.CommandCode.TOOL_BOUGHT,
    )
    _drive_home(session)

func _water_target_session(stamina: int, upgraded: bool, weather: StringName = &"sunny") -> GameSession:
    var session := GameSession.new(func() -> float: return 0.9)
    _plant_turnip(session)
    if upgraded:
        var funded := session.state()
        funded["money"] = CatalogRules.price(&"efficient_can")
        assert_eq(SessionStateValidator.state_error(funded), "")
        assert_true(session.restore_state(funded))
        _purchase_upgrade(session)
    var prepared := session.state()
    prepared["stamina"] = stamina
    prepared["weather"] = weather
    prepared["weather_history"] = [weather]
    assert_eq(SessionStateValidator.state_error(prepared), "")
    assert_true(session.restore_state(prepared))
    return session

func test_new_session_has_exact_starter_state() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var snapshot := session.snapshot()
    assert_eq(snapshot.size(), 34)
    assert_eq(snapshot.keys(), [
        "day",
        "time_minutes",
        "stamina",
        "max_stamina",
        "weather",
        "weather_history",
        "last_month_weather",
        "seed_slots",
        "picked_slot",
        "selected_seed",
        "money",
        "bag",
        "warehouse",
        "warehouse_level",
        "seeds",
        "harvested",
        "pending_shipment",
        "farm",
        "husks",
        "last_season_withered",
        "spots",
        "furniture",
        "pending_morning_summary",
        "relationships",
        "intro_acknowledged",
        "tutorial",
        "shipped",
        "month_shipped",
        "owned_tools",
        "parcel",
        "story",
        "messages_read",
        "pending_scene",
        "location",
    ])
    assert_eq(snapshot["bag"], {&"turnip_seeds": 3})
    assert_eq(snapshot["warehouse"], {})
    assert_eq(snapshot["warehouse_level"], 0)
    assert_eq(snapshot["max_stamina"], GameRules.MAX_STAMINA)
    assert_eq(snapshot["day"], 1)
    assert_eq(snapshot["time_minutes"], GameRules.DAY_START_MINUTES)
    assert_eq(snapshot["stamina"], GameRules.MAX_STAMINA)
    assert_eq(snapshot["weather"], &"sunny")
    assert_eq(snapshot["weather_history"], [&"sunny"])
    assert_eq(snapshot["last_month_weather"], [])
    assert_eq(snapshot["husks"], [])
    assert_eq(snapshot["last_season_withered"], 0)
    assert_eq(snapshot["money"], GameRules.STARTING_MONEY)
    assert_eq(snapshot["seeds"], {&"turnip": 3, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
    assert_eq(snapshot["harvested"], {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
    assert_eq(snapshot["pending_shipment"], {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0})
    assert_eq(snapshot["seed_slots"], [&"turnip_seeds", &"", &"", &"", &"", &"", &"", &""])
    assert_eq(snapshot["picked_slot"], 0)
    assert_eq(snapshot["selected_seed"], &"turnip")
    assert_false(session.state().has("selected_seed"))
    assert_false(session.state().has("selected_action"))
    assert_eq(snapshot["farm"].size(), WorldContract.farm_cells().size())
    assert_null(snapshot["pending_morning_summary"])
    assert_eq(snapshot["relationships"], {
        &"shopkeeper": {
            "points": 0,
            "level": &"stranger",
            "talked_today": false,
            "gifted_today": false,
            "close_friend_dialogue_seen": false,
        },
        &"farmer": {
            "points": 0,
            "level": &"stranger",
            "talked_today": false,
            "gifted_today": false,
            "close_friend_dialogue_seen": false,
        },
        &"resident": {
            "points": 0,
            "level": &"stranger",
            "talked_today": false,
            "gifted_today": false,
            "close_friend_dialogue_seen": false,
        },
    })
    assert_false(snapshot["intro_acknowledged"])
    assert_eq(snapshot["tutorial"], ContentRules.initial_tutorial_progress())
    assert_eq(snapshot["shipped"], {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0})
    assert_eq(snapshot["month_shipped"], {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0})
    assert_eq(snapshot["owned_tools"], [])
    assert_eq(snapshot["parcel"], {})
    assert_eq(snapshot["story"], {})
    assert_eq(snapshot["messages_read"], 0)
    assert_eq(snapshot["pending_scene"], &"")
    assert_eq(snapshot["location"], GameRules.MapId.FARM)

    var starter_state := session.state()
    for field in [
        "intro_acknowledged",
        "tutorial",
        "shipped",
        "month_shipped",
        "owned_tools",
        "parcel",
        "story",
        "messages_read",
    ]:
        assert_true(starter_state.has(field))
    assert_false(starter_state.has("pending_scene"), "the waiting scene is live state only")

    var expected_cells := WorldContract.farm_cells()
    for index in expected_cells.size():
        var entry: Dictionary = snapshot["farm"][index]
        assert_eq(entry["cell"], expected_cells[index])
        assert_false(entry["tilled"])
        assert_null(entry["crop"])

func test_snapshot_is_deeply_isolated() -> void:
    var session := GameSession.new()
    var snapshot := session.snapshot()
    snapshot["farm"][0]["tilled"] = true
    snapshot["seeds"][&"turnip"] = 99
    snapshot["relationships"][&"resident"]["points"] = 99
    snapshot["tutorial"][&"farm_basics"] = true
    snapshot["shipped"][&"turnip"] = 99
    snapshot["weather_history"][0] = &"rainy"
    var fresh := session.snapshot()
    assert_false(fresh["farm"][0]["tilled"])
    assert_eq(fresh["seeds"][&"turnip"], 3)
    assert_eq(fresh["relationships"][&"resident"]["points"], 0)
    assert_false(fresh["tutorial"][&"farm_basics"])
    assert_eq(fresh["shipped"][&"turnip"], 0)
    assert_eq(fresh["weather_history"], [&"sunny"])

    _plant_turnip(session)
    var planted := session.snapshot()
    planted["farm"][0]["crop"]["growth"] = 99
    planted["harvested"][&"turnip"] = 99
    planted["relationships"][&"resident"]["talked_today"] = true
    var fresh_planted := session.snapshot()
    assert_eq(fresh_planted["farm"][0]["crop"]["growth"], 0)
    assert_eq(fresh_planted["harvested"][&"turnip"], 0)
    assert_false(fresh_planted["relationships"][&"resident"]["talked_today"])

func test_state_is_deeply_isolated_and_excludes_derived_fields() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var harvested: Array[int] = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    _seed_harvested(session, harvested)
    var june := VillagerRules.VillagerId.RESIDENT
    _drive_to_town(session)
    assert_eq(
        session.talk_to(june)["code"],
        GameRules.CommandCode.VILLAGER_TALKED,
    )

    var mutable_state := session.state()
    assert_false(mutable_state.has("max_stamina"))
    assert_false(mutable_state.has("location"))
    assert_false(mutable_state["relationships"][&"resident"].has("level"))
    mutable_state["bag"][&"turnip"] = 99
    mutable_state["relationships"][&"resident"]["points"] = 99
    mutable_state["farm"][0]["tilled"] = true
    mutable_state["tutorial"][&"farm_basics"] = true
    mutable_state["shipped"][&"pumpkin"] = 99
    mutable_state["weather_history"][0] = &"rainy"

    var fresh := session.state()
    assert_eq(fresh["bag"][&"turnip"], 1)
    assert_eq(fresh["relationships"][&"resident"]["points"], 1)
    assert_false(fresh["farm"][0]["tilled"])
    assert_false(fresh["tutorial"][&"farm_basics"])
    assert_eq(fresh["shipped"][&"pumpkin"], 0)
    assert_eq(fresh["weather_history"], [&"sunny"])
    assert_eq(session.snapshot()["max_stamina"], GameRules.MAX_STAMINA)
    assert_eq(session.snapshot()["relationships"][&"resident"]["level"], &"stranger")

func test_weather_history_starts_day_one_and_appends_on_sleep() -> void:
    var session := GameSession.new(func() -> float: return 0.0)
    assert_eq(session.snapshot()["weather_history"], [&"sunny"])
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.snapshot()["weather_history"], [&"sunny", &"rainy"])

func test_command_driven_state_restores_farm_and_does_not_alias_candidate() -> void:
    var original := GameSession.new(func() -> float: return 0.9)
    var cell := FARM_CELL
    assert_eq(original.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(original.plant(cell), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(original.water(cell), GameRules.CommandCode.CROP_WATERED)
    assert_eq(HouseFixture.sleep(original), GameRules.CommandCode.DAY_ADVANCED)

    var saved := original.state()
    var saved_before_command := saved.duplicate(true)
    var restored := GameSession.new(func() -> float: return 0.9)
    assert_eq(SessionStateValidator.state_error(saved), "")
    assert_true(restored.restore_state(saved))
    assert_eq(restored.state(), saved)

    assert_eq(
        restored.acknowledge_morning_summary(),
        GameRules.CommandCode.DAY_STARTED,
    )
    assert_eq(restored.water(cell), GameRules.CommandCode.CROP_WATERED)
    assert_true(restored.state()["farm"][0]["crop"]["watered_today"])
    assert_eq(saved, saved_before_command)
    assert_false(saved["farm"][0]["crop"]["watered_today"])

func test_restore_rejects_malformed_dry_nights_and_wither_count_atomically() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var before := session.snapshot()
    var invalid_crop := session.state()
    invalid_crop["farm"][0]["tilled"] = true
    invalid_crop["farm"][0]["crop"] = {
        "kind": &"turnip",
        "growth": 0,
        "dry_nights": 2,
        "watered_today": false,
    }
    assert_eq(
        SessionStateValidator.state_error(invalid_crop),
        "farm[0].crop.dry_nights is out of range",
    )
    assert_false(session.restore_state(invalid_crop))
    assert_eq(session.snapshot(), before)

    var with_summary := GameSession.new(func() -> float: return 0.9)
    _plant_turnip(with_summary)
    assert_eq(HouseFixture.sleep(with_summary), GameRules.CommandCode.DAY_ADVANCED)
    var invalid_summary := with_summary.state()
    invalid_summary["pending_morning_summary"]["crops_withered"] = WorldContract.farm_cells().size() + 1
    assert_eq(
        SessionStateValidator.state_error(invalid_summary),
        "crops_withered is out of range",
    )
    assert_false(session.restore_state(invalid_summary))
    assert_eq(session.snapshot(), before)

func test_transport_stays_field_blind_and_session_rejects_sabotaged_ownership() -> void:
    var legacy := SaveFileCodec.decode(JSON.stringify({
        "schema_version": SaveFileCodec.SCHEMA_VERSION - 1,
        "state": GameSession.new().state(),
    }))
    assert_false(legacy["ok"])
    assert_eq(legacy["error"], "Unsupported save schema")

    # Missing ownership decodes fine (the codec is field-blind) but the
    # session validation rejects it; it must never default to empty.
    var missing := GameSession.new(func() -> float: return 0.9).state()
    missing.erase("owned_tools")
    var decoded_missing := SaveFileCodec.decode(SaveFileCodec.encode(missing))
    assert_true(bool(decoded_missing["ok"]))
    assert_false(decoded_missing["state"].has("owned_tools"))
    assert_ne(SessionStateValidator.state_error(decoded_missing["state"]), "")

    # A non-list ownership rides the same decode-then-reject path.
    var non_boolean := GameSession.new(func() -> float: return 0.9).state()
    non_boolean["owned_tools"] = "yes"
    var decoded_non_boolean := SaveFileCodec.decode(SaveFileCodec.encode(non_boolean))
    assert_true(bool(decoded_non_boolean["ok"]))
    assert_ne(SessionStateValidator.state_error(decoded_non_boolean["state"]), "")

func test_acknowledge_intro_mutates_once_and_duplicate_is_noop() -> void:
    var session := GameSession.new()
    assert_false(session.snapshot()["intro_acknowledged"])
    assert_eq(session.acknowledge_intro(), GameRules.CommandCode.INTRO_ACKNOWLEDGED)
    assert_true(session.snapshot()["intro_acknowledged"])
    var after_first := session.state()
    assert_eq(
        session.acknowledge_intro(),
        GameRules.CommandCode.INTRO_ALREADY_ACKNOWLEDGED,
    )
    assert_eq(session.state(), after_first)

func test_farm_cell_outside_the_old_footprint_commits_and_restores() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    assert_true(WorldContract.FARM_PATCH.has_point(DEEP_FARM_CELL))
    assert_eq(session.hoe(DEEP_FARM_CELL), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(DEEP_FARM_CELL), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(session.water(DEEP_FARM_CELL), GameRules.CommandCode.CROP_WATERED)

    # Mutate+restore round-trip: the deep cell's watered crop survives state
    # export and restore, and keeps growing on the restored session.
    var restored := GameSession.new(func() -> float: return 0.9)
    assert_true(restored.restore_state(session.state()))
    assert_eq(restored.water(DEEP_FARM_CELL), GameRules.CommandCode.ALREADY_WATERED)
    assert_eq(HouseFixture.sleep(restored), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(
        restored.acknowledge_morning_summary(),
        GameRules.CommandCode.DAY_STARTED,
    )
    for _night in GameRules.growth_nights(GameRules.CropKind.TURNIP) - 1:
        assert_eq(restored.water(DEEP_FARM_CELL), GameRules.CommandCode.CROP_WATERED)
        assert_eq(HouseFixture.sleep(restored), GameRules.CommandCode.DAY_ADVANCED)
        assert_eq(
            restored.acknowledge_morning_summary(),
            GameRules.CommandCode.DAY_STARTED,
        )
    assert_eq(restored.harvest(DEEP_FARM_CELL), GameRules.CommandCode.CROP_HARVESTED)

func test_tutorials_complete_only_on_authoritative_successes() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var cell := WorldContract.farm_cells()[0]
    var second := WorldContract.farm_cells()[1]

    assert_eq(session.hoe(Vector2i(0, 0)), GameRules.CommandCode.NOT_FARM_CELL)
    assert_false(session.state()["tutorial"][&"farm_basics"])
    assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    assert_true(session.state()["tutorial"][&"farm_basics"])

    assert_eq(session.plant(second), GameRules.CommandCode.SOIL_UNTILLED)
    assert_false(session.state()["tutorial"][&"plant"])
    assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
    assert_true(session.state()["tutorial"][&"plant"])

    assert_eq(session.hoe(second), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.water(second), GameRules.CommandCode.NO_CROP)
    assert_false(session.state()["tutorial"][&"water"])
    assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    assert_true(session.state()["tutorial"][&"water"])

    assert_eq(session.harvest(cell), GameRules.CommandCode.CROP_IMMATURE)
    assert_false(session.state()["tutorial"][&"harvest"])
    assert_eq(session.plant(second), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(session.water(second), GameRules.CommandCode.CROP_WATERED)

    assert_eq(session.sleep(Vector2i(0, 0)), GameRules.CommandCode.NOT_AT_BED)
    assert_false(session.state()["tutorial"][&"sleep"])
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_true(session.state()["tutorial"][&"sleep"])
    assert_eq(
        session.acknowledge_morning_summary(),
        GameRules.CommandCode.DAY_STARTED,
    )

    assert_eq(
        session.buy_seeds(GameRules.CropKind.POTATO, 1, Vector2i(0, 0)),
        GameRules.CommandCode.NOT_AT_SHOP,
    )
    assert_false(session.state()["tutorial"][&"buy_seeds"])
    _drive_to_town(session)
    assert_eq(
        session.buy_seeds(GameRules.CropKind.POTATO, 1, TownContract.SHOP_CELL),
        GameRules.CommandCode.SEEDS_PURCHASED,
    )
    assert_true(session.state()["tutorial"][&"buy_seeds"])

    var mira := VillagerRules.VillagerId.SHOPKEEPER
    assert_false(session.state()["tutorial"][&"talk"])
    assert_eq(
        session.talk_to(mira)["code"],
        GameRules.CommandCode.VILLAGER_TALKED,
    )
    assert_true(session.state()["tutorial"][&"talk"])
    _drive_home(session)

    var tutorial_before_selection: Dictionary = session.state()["tutorial"]
    assert_eq(
        session.preview_target_action(FARM_CELL)["code"],
        GameRules.CommandCode.CROP_WATERED,
    )
    assert_eq(
        session.preview_target_action(FARM_CELL)["action"],
        GameRules.FarmingAction.WATERING_CAN,
    )
    assert_eq(
        session.pick_slot(SeedSlots.index_of(session.snapshot()["seed_slots"], &"potato_seeds")),
        GameRules.CommandCode.SEED_SELECTED,
    )
    assert_eq(session.state()["tutorial"], tutorial_before_selection)

    for _night in 2:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
        assert_eq(session.water(second), GameRules.CommandCode.CROP_WATERED)
        assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
        assert_eq(
            session.acknowledge_morning_summary(),
            GameRules.CommandCode.DAY_STARTED,
        )

    assert_eq(session.harvest(cell), GameRules.CommandCode.CROP_HARVESTED)
    assert_true(session.state()["tutorial"][&"harvest"])
    assert_eq(session.harvest(second), GameRules.CommandCode.CROP_HARVESTED)

    assert_eq(
        session.ship_item(&"turnip", 1, Vector2i(0, 0)),
        GameRules.CommandCode.NOT_AT_SHIPPING_BIN,
    )
    assert_false(session.state()["tutorial"][&"shipping"])
    assert_eq(
        session.ship_item(&"turnip", 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    assert_true(session.state()["tutorial"][&"shipping"])

    _drive_to_town(session)
    assert_false(session.state()["tutorial"][&"gift"])
    assert_eq(
        session.gift_crop(
            mira,
            GameRules.CropKind.PUMPKIN,
        )["code"],
        GameRules.CommandCode.INSUFFICIENT_CROPS,
    )
    assert_false(session.state()["tutorial"][&"gift"])
    assert_eq(
        session.gift_crop(
            mira,
            GameRules.CropKind.TURNIP,
        )["code"],
        GameRules.CommandCode.CROP_GIFTED,
    )
    assert_true(session.state()["tutorial"][&"gift"])

func test_normal_sleep_accumulates_lifetime_shipped_counts() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _grow_and_harvest_turnip(session)
    assert_eq(
        session.ship_item(&"turnip", 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)

    var first := session.snapshot()
    assert_eq(first["money"], GameRules.STARTING_MONEY + 3500)
    assert_eq(first["pending_shipment"], {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0})
    assert_eq(first["shipped"], {&"turnip": 1, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0})
    assert_eq(first["pending_morning_summary"]["shipping_income"], 3500)
    assert_eq(
        first["pending_morning_summary"]["shipments"],
        [{"item": &"turnip", "quantity": 1, "amount": 3500}],
    )
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

    _grow_and_harvest_turnip(session, SECOND_FARM_CELL)
    assert_eq(
        session.ship_item(&"turnip", 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)

    var second := session.snapshot()
    assert_eq(second["shipped"], {&"turnip": 2, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0})
    assert_eq(second["money"], GameRules.STARTING_MONEY + 7000)
    assert_eq(second["pending_morning_summary"]["shipping_income"], 3500)
    assert_eq(second["pending_morning_summary"]["money_after_shipping"], GameRules.STARTING_MONEY + 7000)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

    _grow_and_harvest_turnip(session, WorldContract.farm_cells()[2])
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)

    var third := session.snapshot()
    assert_eq(third["harvested"][&"turnip"], 1)
    assert_eq(third["pending_shipment"], {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0})
    assert_eq(third["shipped"], {&"turnip": 2, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0})
    assert_eq(third["money"], GameRules.STARTING_MONEY + 7000)
    assert_eq(third["pending_morning_summary"]["shipping_income"], 0)
    assert_eq(third["pending_morning_summary"]["shipments"], [])

func test_talk_to_awards_first_point_and_repeat_is_zero() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _drive_to_town(session)
    var mira := VillagerRules.VillagerId.SHOPKEEPER
    var first: Dictionary = session.talk_to(mira)
    assert_eq(first["code"], GameRules.CommandCode.VILLAGER_TALKED)
    assert_eq(first["lines"], ["Seeds on the left, prices on the tags. I do not haggle."])
    assert_eq(first["points_gained"], 1)
    assert_eq(first["gift_reaction"], &"")
    assert_false(first["close_friend_sequence"])
    assert_eq(session.snapshot()["relationships"][&"shopkeeper"]["points"], 1)
    assert_true(session.snapshot()["relationships"][&"shopkeeper"]["talked_today"])

    var repeat: Dictionary = session.talk_to(mira)
    assert_eq(repeat["code"], GameRules.CommandCode.VILLAGER_TALKED)
    assert_eq(repeat["lines"], first["lines"])
    assert_eq(repeat["points_gained"], 0)
    assert_false(repeat["close_friend_sequence"])
    assert_eq(session.snapshot()["relationships"][&"shopkeeper"]["points"], 1)

func test_normal_gift_consumes_one_crop_and_awards_three_points() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded: Array[int] = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    _seed_harvested(session, seeded)
    _drive_to_town(session)
    var mira := VillagerRules.VillagerId.SHOPKEEPER
    var result: Dictionary = session.gift_crop(
        mira,
        GameRules.CropKind.TURNIP,
    )
    assert_eq(result["code"], GameRules.CommandCode.CROP_GIFTED)
    assert_eq(result["points_gained"], 3)
    assert_eq(result["lines"], [VillagerRules.gift_line(mira, GameRules.CropKind.TURNIP)])
    assert_eq(result["gift_reaction"], &"normal")
    assert_false(result["close_friend_sequence"])
    assert_eq(session.snapshot()["harvested"][&"turnip"], 0)
    assert_eq(session.snapshot()["relationships"][&"shopkeeper"]["points"], 3)
    assert_true(session.snapshot()["relationships"][&"shopkeeper"]["gifted_today"])

func test_favourite_gift_consumes_one_real_harvested_crop() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _grow_and_harvest_turnip(session)
    _drive_to_town(session)
    var june := VillagerRules.VillagerId.RESIDENT
    var result: Dictionary = session.gift_crop(
        june,
        GameRules.CropKind.TURNIP,
    )
    assert_eq(result["code"], GameRules.CommandCode.CROP_GIFTED)
    assert_eq(result["points_gained"], 5)
    assert_eq(result["lines"], [VillagerRules.gift_line(june, GameRules.CropKind.TURNIP)])
    assert_eq(session.snapshot()["harvested"][&"turnip"], 0)

func _talk_session(day: int, rainy: bool, shipped: Array[int]) -> GameSession:
    var session := GameSession.new(func() -> float: return 0.9)
    var state := session.state()
    state["day"] = day
    var weather := GameRules.Weather.RAINY if rainy else GameRules.Weather.SUNNY
    state["weather"] = GameRules.weather_key(weather)
    state["weather_history"] = []
    var days_this_month := CalendarRules.day_of_month(day)
    for index in days_this_month:
        state["weather_history"].append(
            GameRules.weather_key(weather) if index == days_this_month - 1 else GameRules.weather_key(GameRules.Weather.SUNNY)
        )
    state["shipped"] = ItemRules.empty_sellable_counts()
    for kind in GameRules.CropKind.size():
        state["shipped"][GameRules.crop_key(kind)] = shipped[kind]
    assert_eq(SessionStateValidator.state_error(state), "")
    assert_true(session.restore_state(state))
    _drive_to_town(session)
    return session

func test_day_one_sunny_stranger_talk_is_literal_for_every_villager() -> void:
    var expected := [
        "Seeds on the left, prices on the tags. I do not haggle.",
        "Water first, plan later. Soil does not read spreadsheets.",
        "I left Tokyo too. I never ask why people come out here.",
    ]
    for id in range(VillagerRules.VillagerId.size()):
        var session := _talk_session(1, false, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        var result: Dictionary = session.talk_to(id)
        assert_eq(result["code"], GameRules.CommandCode.VILLAGER_TALKED)
        assert_eq(result["points_gained"], 1)
        assert_eq(result["lines"], [expected[id]])

func test_market_eve_rainy_settled_stranger_talk_is_literal_for_every_villager() -> void:
    var expected := [
        "Your produce has gone out. Growing and selling are different skills.",
        "Market soon. Finish what will be ready before you plant more.",
        "Coffee is strong here and the trains are slow. You get used to both.",
    ]
    for id in range(VillagerRules.VillagerId.size()):
        var session := _talk_session(29, true, [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        var result: Dictionary = session.talk_to(id)
        assert_eq(result["code"], GameRules.CommandCode.VILLAGER_TALKED)
        assert_eq(result["lines"], [expected[id]])

func test_only_settled_shipments_enable_shipping_flavor() -> void:
    var mira := VillagerRules.VillagerId.SHOPKEEPER
    var no_shipment_literal := "Rain day. Let the sky water and come plan your next planting."

    var harvested_state := _talk_session(29, true, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]).state()
    BagFixture.harvested(harvested_state, {&"turnip": 2, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
    var harvested_only := GameSession.new(func() -> float: return 0.9)
    assert_true(harvested_only.restore_state(harvested_state))
    _drive_to_town(harvested_only)
    assert_eq(
        harvested_only.talk_to(mira)["lines"],
        [no_shipment_literal],
    )

    var pending_state := _talk_session(29, true, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]).state()
    pending_state["pending_shipment"] = {&"turnip": 1, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}
    var pending_only := GameSession.new(func() -> float: return 0.9)
    assert_true(pending_only.restore_state(pending_state))
    _drive_to_town(pending_only)
    assert_eq(
        pending_only.talk_to(mira)["lines"],
        [no_shipment_literal],
    )

    var settled := _talk_session(29, true, [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    assert_eq(
        settled.talk_to(mira)["lines"],
        ["Your produce has gone out. Growing and selling are different skills."],
    )

func test_post_talk_points_select_the_friend_tier_literal() -> void:
    var state := _talk_session(1, false, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]).state()
    state["relationships"][&"shopkeeper"]["points"] = 11
    assert_eq(SessionStateValidator.state_error(state), "")
    var session := GameSession.new(func() -> float: return 0.9)
    assert_true(session.restore_state(state))
    _drive_to_town(session)
    var mira := VillagerRules.VillagerId.SHOPKEEPER
    var result: Dictionary = session.talk_to(mira)
    assert_eq(result["points_gained"], 1)
    assert_eq(result["lines"], ["You stopped asking which seeds are best. Now you ask which are right."])
    assert_eq(session.snapshot()["relationships"][&"shopkeeper"]["level"], &"friend")

func test_talking_does_not_consume_weather_rng() -> void:
    var calls := [0]
    var session := GameSession.new(func() -> float:
        calls[0] += 1
        return 0.9
    )
    _drive_to_town(session)
    var june := VillagerRules.VillagerId.RESIDENT
    var result: Dictionary = session.talk_to(june)
    assert_eq(result["code"], GameRules.CommandCode.VILLAGER_TALKED)
    assert_eq(calls[0], 0)
    _drive_home(session)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(calls[0], 1)

func test_equivalent_restored_state_repeats_the_same_literal() -> void:
    var mira := VillagerRules.VillagerId.SHOPKEEPER
    var session := _talk_session(29, true, [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    var saved := session.state()
    var first: Dictionary = session.talk_to(mira)
    var restored := GameSession.new(func() -> float: return 0.9)
    assert_true(restored.restore_state(saved))
    _drive_to_town(restored)
    var second: Dictionary = restored.talk_to(mira)
    assert_eq(second["lines"], first["lines"])
    assert_eq(second["lines"], ["Your produce has gone out. Growing and selling are different skills."])

func test_social_guards_preserve_complete_snapshot_in_order() -> void:
    var pending := GameSession.new(func() -> float: return 0.9)
    var pending_id := VillagerRules.VillagerId.RESIDENT
    assert_eq(HouseFixture.sleep(pending), GameRules.CommandCode.DAY_ADVANCED)
    var pending_before := pending.snapshot()
    assert_eq(
        pending.talk_to(pending_id)["code"],
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(pending, pending_before)
    assert_eq(
        pending.gift_crop(
            pending_id,
            GameRules.CropKind.TURNIP,
        )["code"],
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(pending, pending_before)

    var duplicate := GameSession.new(func() -> float: return 0.9)
    var duplicate_id := VillagerRules.VillagerId.SHOPKEEPER
    var duplicate_seeded: Array[int] = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    _seed_harvested(duplicate, duplicate_seeded)
    _drive_to_town(duplicate)
    assert_eq(
        duplicate.gift_crop(
            duplicate_id,
            GameRules.CropKind.TURNIP,
        )["code"],
        GameRules.CommandCode.CROP_GIFTED,
    )
    var duplicate_before := duplicate.snapshot()
    assert_eq(
        duplicate.gift_crop(
            duplicate_id,
            GameRules.CropKind.TURNIP,
        )["code"],
        GameRules.CommandCode.GIFT_ALREADY_GIVEN,
    )
    _assert_unchanged(duplicate, duplicate_before)

    var insufficient := GameSession.new(func() -> float: return 0.9)
    _drive_to_town(insufficient)
    var insufficient_id := VillagerRules.VillagerId.FARMER
    var insufficient_before := insufficient.snapshot()
    assert_eq(
        insufficient.gift_crop(
            insufficient_id,
            GameRules.CropKind.PUMPKIN,
        )["code"],
        GameRules.CommandCode.INSUFFICIENT_CROPS,
    )
    _assert_unchanged(insufficient, insufficient_before)

func test_june_reaches_close_friend_and_special_sequence_once() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded: Array[int] = [3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    _seed_harvested(session, seeded)
    _drive_to_town(session)
    var june := VillagerRules.VillagerId.RESIDENT

    for expected_points in [6, 12]:
        assert_eq(session.talk_to(june)["points_gained"], 1)
        assert_eq(session.gift_crop(june, GameRules.CropKind.TURNIP)["points_gained"], 5)
        assert_eq(session.snapshot()["relationships"][&"resident"]["points"], expected_points)
        _drive_home(session)
        assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
        assert_false(session.snapshot()["relationships"][&"resident"]["talked_today"])
        assert_false(session.snapshot()["relationships"][&"resident"]["gifted_today"])
        assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
        _drive_to_town(session)

    assert_eq(session.talk_to(june)["points_gained"], 1)
    assert_eq(session.gift_crop(june, GameRules.CropKind.TURNIP)["points_gained"], 5)
    assert_eq(session.snapshot()["relationships"][&"resident"]["points"], 18)
    assert_false(session.snapshot()["relationships"][&"resident"]["close_friend_dialogue_seen"])

    var special: Dictionary = session.talk_to(june)
    assert_eq(special["points_gained"], 0)
    assert_true(special["close_friend_sequence"])
    assert_eq(special["lines"], VillagerRules.close_friend_dialogue_lines(june))

    var normal: Dictionary = session.talk_to(june)
    assert_false(normal["close_friend_sequence"])
    assert_eq(
        normal["lines"],
        ["Whatever you left behind, you do not carry it in here anymore."],
    )
    assert_true(session.snapshot()["relationships"][&"resident"]["close_friend_dialogue_seen"])

func test_social_commands_require_town() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded: Array[int] = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    _seed_harvested(session, seeded)
    var mira := VillagerRules.VillagerId.SHOPKEEPER
    var before := session.snapshot()
    assert_eq(
        session.talk_to(mira)["code"],
        GameRules.CommandCode.NOTHING_TO_INTERACT,
    )
    assert_eq(
        session.gift_crop(mira, GameRules.CropKind.TURNIP)["code"],
        GameRules.CommandCode.NOTHING_TO_INTERACT,
    )
    _assert_unchanged(session, before)

func test_turnip_actions_commit_atomically() -> void:
    var session := GameSession.new()
    var cell := FARM_CELL
    assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    var snapshot := session.snapshot()
    assert_eq(snapshot["time_minutes"], 430)
    assert_eq(snapshot["stamina"], 14)
    assert_eq(snapshot["seeds"][&"turnip"], 2)
    assert_eq(snapshot["farm"][0]["crop"], {
        "kind": &"turnip",
        "growth": 0,
        "dry_nights": 0,
        "watered_today": true,
    })

func test_target_action_routes_all_four_closed_actions() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    assert_eq(session.apply_target_action(FARM_CELL), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.apply_target_action(FARM_CELL), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(session.apply_target_action(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
    for _night in 3:
        if _night > 0:
            assert_eq(session.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
        assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
        assert_eq(
            session.acknowledge_morning_summary(),
            GameRules.CommandCode.DAY_STARTED,
        )
    assert_eq(session.apply_target_action(FARM_CELL), GameRules.CommandCode.CROP_HARVESTED)

func test_target_action_resolves_four_tile_states_and_matches_preview() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var cases: Array[Dictionary] = [
        {"action": GameRules.FarmingAction.HOE, "code": GameRules.CommandCode.SOIL_TILLED, "crop": null},
        {"action": GameRules.FarmingAction.SEEDS, "code": GameRules.CommandCode.CROP_PLANTED, "crop": GameRules.CropKind.TURNIP},
        {"action": GameRules.FarmingAction.WATERING_CAN, "code": GameRules.CommandCode.CROP_WATERED, "crop": GameRules.CropKind.TURNIP},
        {"action": GameRules.FarmingAction.HANDS, "code": GameRules.CommandCode.CROP_HARVESTED, "crop": GameRules.CropKind.TURNIP},
    ]

    for index in cases.size():
        if index == 3:
            for night in 3:
                if night > 0:
                    assert_eq(session.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
                assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
                assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
        var expected: Dictionary = cases[index]
        var preview: Dictionary = session.preview_target_action(FARM_CELL)
        assert_eq(preview["action"], expected["action"])
        assert_eq(preview["crop"], expected["crop"])
        assert_eq(preview["code"], expected["code"])
        assert_eq(session.apply_target_action(FARM_CELL), preview["code"])

func test_target_preview_nonfarm_results_keep_their_error_codes_and_shape() -> void:
    var session := GameSession.new()
    for row in [
        {"target": null, "code": GameRules.CommandCode.NO_TARGET},
        {"target": Vector2i(0, 0), "code": GameRules.CommandCode.NOT_FARM_CELL},
    ]:
        var before := session.snapshot()
        var preview: Dictionary = session.preview_target_action(row["target"])
        assert_eq(preview, {
            "code": row["code"],
            "action": null,
            "crop": null,
            "cost": {},
            "spot": null,
        })
        assert_eq(session.apply_target_action(row["target"]), row["code"])
        _assert_unchanged(session, before)

func test_select_seed_returns_direct_enum_and_changes_selected_seed() -> void:
    var session := GameSession.new()
    var seeded := session.state()
    seeded["bag"][&"potato_seeds"] = 2
    seeded["seed_slots"][1] = &"potato_seeds"
    assert_true(session.restore_state(seeded))
    assert_eq(
        session.pick_slot(1),
        GameRules.CommandCode.SEED_SELECTED,
    )
    assert_eq(session.snapshot()["selected_seed"], &"potato")
    assert_eq(session.snapshot()["picked_slot"], 1)

func test_target_validation_precedes_farm_state_and_is_atomic() -> void:
    var session := GameSession.new()
    for command in [session.hoe, session.plant, session.water, session.harvest]:
        var before := session.snapshot()
        assert_eq(command.call(null), GameRules.CommandCode.NO_TARGET)
        _assert_unchanged(session, before)

    var before_invalid_type := session.snapshot()
    assert_eq(session.hoe("2,7"), GameRules.CommandCode.NO_TARGET)
    _assert_unchanged(session, before_invalid_type)

    var before_non_farm := session.snapshot()
    assert_eq(session.hoe(Vector2i(0, 0)), GameRules.CommandCode.NOT_FARM_CELL)
    _assert_unchanged(session, before_non_farm)

func test_hoe_guards_crop_before_tilled_and_commits_budget() -> void:
    var session := GameSession.new()
    assert_eq(session.hoe(FARM_CELL), GameRules.CommandCode.SOIL_TILLED)
    var before_already_tilled := session.snapshot()
    assert_eq(session.hoe(FARM_CELL), GameRules.CommandCode.ALREADY_TILLED)
    _assert_unchanged(session, before_already_tilled)

    _plant_turnip(session, SECOND_FARM_CELL)
    var before_crop_present := session.snapshot()
    assert_eq(session.hoe(SECOND_FARM_CELL), GameRules.CommandCode.CROP_PRESENT)
    _assert_unchanged(session, before_crop_present)

func test_plant_guards_soil_crop_and_selected_seed_in_order() -> void:
    var session := GameSession.new()
    var before_untilled := session.snapshot()
    assert_eq(session.plant(FARM_CELL), GameRules.CommandCode.SOIL_UNTILLED)
    _assert_unchanged(session, before_untilled)

    assert_eq(session.hoe(FARM_CELL), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(FARM_CELL), GameRules.CommandCode.CROP_PLANTED)
    var before_crop_present := session.snapshot()
    assert_eq(session.plant(FARM_CELL), GameRules.CommandCode.CROP_PRESENT)
    _assert_unchanged(session, before_crop_present)

    var empty_tilled_cell := SECOND_FARM_CELL
    assert_eq(session.hoe(empty_tilled_cell), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(
        session.assign_slot(&"turnip_seeds", 0),
        GameRules.CommandCode.SLOT_ASSIGNED,
    )
    var before_no_seeds := session.snapshot()
    assert_eq(session.plant(empty_tilled_cell), GameRules.CommandCode.NO_SELECTED_SEEDS)
    _assert_unchanged(session, before_no_seeds)

func test_water_guards_and_rain_are_atomic() -> void:
    var empty := GameSession.new()
    var before_no_crop := empty.snapshot()
    assert_eq(empty.water(FARM_CELL), GameRules.CommandCode.NO_CROP)
    _assert_unchanged(empty, before_no_crop)

    var mature := GameSession.new(func() -> float: return 0.9)
    _mature_turnip(mature)
    var before_mature := mature.snapshot()
    assert_eq(mature.water(FARM_CELL), GameRules.CommandCode.CROP_MATURE)
    _assert_unchanged(mature, before_mature)

    var already_watered := GameSession.new()
    _plant_turnip(already_watered)
    assert_eq(already_watered.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
    var before_already_watered := already_watered.snapshot()
    assert_eq(already_watered.water(FARM_CELL), GameRules.CommandCode.ALREADY_WATERED)
    _assert_unchanged(already_watered, before_already_watered)

    var rainy := GameSession.new(func() -> float: return 0.1)
    _plant_turnip(rainy)
    assert_eq(HouseFixture.sleep(rainy), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(rainy.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    var before_rain := rainy.snapshot()
    assert_eq(rainy.water(FARM_CELL), GameRules.CommandCode.RAIN_WATERS_CROPS)
    _assert_unchanged(rainy, before_rain)
    var before_rain_again := rainy.snapshot()
    assert_eq(rainy.water(FARM_CELL), GameRules.CommandCode.RAIN_WATERS_CROPS)
    _assert_unchanged(rainy, before_rain_again)

func test_harvest_guards_and_preserves_tilled_soil() -> void:
    var empty := GameSession.new()
    var before_no_crop := empty.snapshot()
    assert_eq(empty.harvest(FARM_CELL), GameRules.CommandCode.NO_CROP)
    _assert_unchanged(empty, before_no_crop)

    var immature := GameSession.new()
    _plant_turnip(immature)
    var before_immature := immature.snapshot()
    assert_eq(immature.harvest(FARM_CELL), GameRules.CommandCode.CROP_IMMATURE)
    _assert_unchanged(immature, before_immature)

    var mature := GameSession.new(func() -> float: return 0.9)
    _mature_turnip(mature)
    assert_eq(mature.harvest(FARM_CELL), GameRules.CommandCode.CROP_HARVESTED)
    var snapshot := mature.snapshot()
    assert_true(snapshot["farm"][0]["tilled"])
    assert_null(snapshot["farm"][0]["crop"])
    assert_eq(snapshot["harvested"][&"turnip"], 1)

func test_budget_failures_happen_after_state_guards_and_are_atomic() -> void:
    var too_late := GameSession.new()
    too_late.set("_time_minutes", GameRules.ACTION_CUTOFF_MINUTES - 10)
    too_late.set("_stamina", 0)
    var before_too_late := too_late.snapshot()
    assert_eq(too_late.hoe(FARM_CELL), GameRules.CommandCode.ACTION_TOO_LATE)
    _assert_unchanged(too_late, before_too_late)

    var insufficient := GameSession.new()
    insufficient.set("_stamina", 2)
    var before_insufficient := insufficient.snapshot()
    assert_eq(insufficient.hoe(FARM_CELL), GameRules.CommandCode.INSUFFICIENT_STAMINA)
    _assert_unchanged(insufficient, before_insufficient)

    var state_before_budget := GameSession.new()
    state_before_budget.set("_stamina", 0)
    var before_state_guard := state_before_budget.snapshot()
    assert_eq(state_before_budget.plant(FARM_CELL), GameRules.CommandCode.SOIL_UNTILLED)
    _assert_unchanged(state_before_budget, before_state_guard)

func test_failed_commands_preserve_complete_snapshot() -> void:
    var session := GameSession.new()
    _plant_turnip(session)
    var before := session.snapshot()
    assert_eq(session.harvest(FARM_CELL), GameRules.CommandCode.CROP_IMMATURE)
    _assert_unchanged(session, before)
    assert_eq(session.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
    var after_water := session.snapshot()
    assert_eq(session.water(FARM_CELL), GameRules.CommandCode.ALREADY_WATERED)
    _assert_unchanged(session, after_water)

func test_preview_target_action_matches_hoe_and_plant_guards_without_mutation() -> void:
    var session := GameSession.new()

    _assert_preview(
        session,
        FARM_CELL,
        GameRules.CommandCode.SOIL_TILLED,
        GameRules.FarmingAction.HOE,
        null,
    )

    assert_eq(session.hoe(FARM_CELL), GameRules.CommandCode.SOIL_TILLED)
    _assert_preview(
        session,
        FARM_CELL,
        GameRules.CommandCode.CROP_PLANTED,
        GameRules.FarmingAction.SEEDS,
        GameRules.CropKind.TURNIP,
    )

    assert_eq(
        session.assign_slot(&"turnip_seeds", 0),
        GameRules.CommandCode.SLOT_ASSIGNED,
    )
    _assert_preview(
        session,
        FARM_CELL,
        GameRules.CommandCode.NO_SELECTED_SEEDS,
        GameRules.FarmingAction.SEEDS,
        null,
    )

func test_preview_target_action_matches_water_guards_without_mutation() -> void:
    var session := GameSession.new()
    _plant_turnip(session)
    _assert_preview(
        session,
        FARM_CELL,
        GameRules.CommandCode.CROP_WATERED,
        GameRules.FarmingAction.WATERING_CAN,
        GameRules.CropKind.TURNIP,
    )

    assert_eq(session.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
    _assert_preview(
        session,
        FARM_CELL,
        GameRules.CommandCode.ALREADY_WATERED,
        GameRules.FarmingAction.WATERING_CAN,
        GameRules.CropKind.TURNIP,
    )

func test_preview_target_action_resolves_mature_crops_to_harvest() -> void:
    var immature := GameSession.new()
    _plant_turnip(immature)
    _assert_preview(
        immature,
        FARM_CELL,
        GameRules.CommandCode.CROP_WATERED,
        GameRules.FarmingAction.WATERING_CAN,
        GameRules.CropKind.TURNIP,
    )

    var mature := GameSession.new(func() -> float: return 0.9)
    _mature_turnip(mature)
    _assert_preview(
        mature,
        FARM_CELL,
        GameRules.CommandCode.CROP_HARVESTED,
        GameRules.FarmingAction.HANDS,
        GameRules.CropKind.TURNIP,
    )

func test_preview_target_action_matches_budget_failure_without_mutation() -> void:
    var session := GameSession.new()
    var cells := WorldContract.farm_cells()
    for index in 6:
        assert_eq(session.hoe(cells[index]), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.snapshot()["stamina"], 2)
    _assert_preview(
        session,
        cells[6],
        GameRules.CommandCode.INSUFFICIENT_STAMINA,
        GameRules.FarmingAction.HOE,
        null,
    )

func test_buy_seeds_validates_target_quantity_and_funds_atomically() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var before_wrong_target := session.snapshot()
    for target: Variant in [Vector2i(0, 0), Vector2i(17, 9), null]:
        assert_eq(
            session.buy_seeds(GameRules.CropKind.POTATO, 1, target),
            GameRules.CommandCode.NOT_AT_SHOP,
        )
        _assert_unchanged(session, before_wrong_target)

    _drive_to_town(session)
    var before_invalid_quantity := session.snapshot()
    assert_eq(
        session.buy_seeds(GameRules.CropKind.POTATO, 0, TownContract.SHOP_CELL),
        GameRules.CommandCode.INVALID_QUANTITY,
    )
    _assert_unchanged(session, before_invalid_quantity)

    var before_insufficient_funds := session.snapshot()
    assert_eq(
        session.buy_seeds(GameRules.CropKind.POTATO, 6, TownContract.SHOP_CELL),
        GameRules.CommandCode.INSUFFICIENT_FUNDS,
    )
    _assert_unchanged(session, before_insufficient_funds)

    # Pumpkin is an autumn seed: the spring shelf does not stock it.
    var before_out_of_season := session.snapshot()
    assert_eq(
        session.buy_seeds(GameRules.CropKind.PUMPKIN, 1, TownContract.SHOP_CELL),
        GameRules.CommandCode.OUT_OF_SEASON,
    )
    _assert_unchanged(session, before_out_of_season)

    assert_eq(
        session.buy_seeds(GameRules.CropKind.POTATO, 2, TownContract.SHOP_CELL),
        GameRules.CommandCode.SEEDS_PURCHASED,
    )
    var purchased := session.snapshot()
    assert_eq(purchased["money"], 9000)
    assert_eq(purchased["seeds"][&"potato"], 2)
    assert_eq(
        purchased["time_minutes"],
        GameRules.DAY_START_MINUTES + GameRules.TRAVEL_MINUTES,
    )
    assert_eq(purchased["stamina"], GameRules.MAX_STAMINA)

func test_buy_tool_guards_in_order_and_purchases_atomically() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var starter := session.snapshot()
    assert_eq(int(starter["money"]), 15000)

    # Wrong cell or the farm itself outranks insufficient funds and changes
    # nothing.
    for target: Variant in [
        Vector2i(0, 0), Vector2i(17, 9), TownContract.SHOP_CELL, null
    ]:
        assert_eq(
            session.buy_tool(&"efficient_can", target),
            GameRules.CommandCode.NOT_AT_SHOP,
        )
        _assert_unchanged(session, starter)

    # In town, starter ¥15,000 is short of the ¥20,000 price at the counter.
    _drive_to_town(session)
    var in_town := starter.duplicate(true)
    in_town["location"] = GameRules.MapId.TOWN
    in_town["time_minutes"] = GameRules.DAY_START_MINUTES + GameRules.TRAVEL_MINUTES
    assert_eq(session.snapshot(), in_town)
    assert_eq(
        session.buy_tool(&"efficient_can", TownContract.SHOP_CELL),
        GameRules.CommandCode.INSUFFICIENT_FUNDS,
    )
    _assert_unchanged(session, in_town)

    # Exact ¥20,000 succeeds: only money, ownership, and the round trip move.
    var funded := _session_with_money(20000)
    var funded_before := funded.snapshot()
    _purchase_upgrade(funded)
    var expected := funded_before.duplicate(true)
    expected["money"] = 0
    expected["owned_tools"] = [&"efficient_can"]
    expected["time_minutes"] = (
        int(funded_before["time_minutes"]) + 2 * GameRules.TRAVEL_MINUTES
    )
    assert_eq(funded.snapshot(), expected)

    # Duplicate purchase is a no-op returning the dedicated code.
    _drive_to_town(funded)
    var revisit := funded.snapshot()
    assert_eq(
        funded.buy_tool(&"efficient_can", TownContract.SHOP_CELL),
        GameRules.CommandCode.TOOL_ALREADY_OWNED,
    )
    _assert_unchanged(funded, revisit)

func test_map_only_guards_reject_their_own_cells_on_the_wrong_map() -> void:
    var funded := _session_with_money(30000)
    var funded_before := funded.snapshot()
    assert_eq(
        funded.buy_seeds(GameRules.CropKind.TURNIP, 1, TownContract.SHOP_CELL),
        GameRules.CommandCode.NOT_AT_SHOP,
    )
    assert_eq(
        funded.buy_tool(&"efficient_can", TownContract.SHOP_CELL),
        GameRules.CommandCode.NOT_AT_SHOP,
    )
    _assert_unchanged(funded, funded_before)

    var visitor := GameSession.new(func() -> float: return 0.9)
    _seed_harvested(visitor, [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    _drive_to_town(visitor)
    var visitor_before := visitor.snapshot()
    assert_eq(
        visitor.ship_item(&"turnip",
            1,
            WorldContract.SHIPPING_CELL,
        ),
        GameRules.CommandCode.NOT_AT_SHIPPING_BIN,
    )
    assert_eq(
        HouseFixture.sleep(visitor),
        GameRules.CommandCode.NOT_AT_BED,
    )
    _assert_unchanged(visitor, visitor_before)

    var rolls := [0]
    var roll := func() -> float:
        rolls[0] += 1
        return 0.9
    var market_day := _market_day_session_from(
        _market_day_state(),
        GameSession.new(roll),
    )
    _drive_to_town(market_day)
    var market_day_before := market_day.snapshot()
    assert_eq(
        HouseFixture.sleep(market_day),
        GameRules.CommandCode.NOT_AT_BED,
    )
    assert_eq(rolls[0], 0)
    _assert_unchanged(market_day, market_day_before)

func test_buy_tool_scales_with_funds_and_restores_ownership() -> void:
    # The reference route's ¥25,500 moment: purchase lands at exactly ¥5,500.
    var session := _session_with_money(25500)
    _purchase_upgrade(session)
    var purchased := session.snapshot()
    assert_eq(int(purchased["money"]), 5500)
    assert_true(purchased["owned_tools"].has(&"efficient_can"))

    var saved := session.state()
    assert_eq(SessionStateValidator.state_error(saved), "")
    var restored := GameSession.new(func() -> float: return 0.9)
    assert_true(restored.restore_state(saved))
    assert_eq(restored.state(), saved)
    assert_eq(
        restored._cost_for(GameRules.FarmingAction.WATERING_CAN),
        {"minutes": 20, "stamina": 1},
    )
    _drive_to_town(restored)
    assert_eq(
        restored.buy_tool(&"efficient_can", TownContract.SHOP_CELL),
        GameRules.CommandCode.TOOL_ALREADY_OWNED,
    )

func test_preview_and_watering_agree_at_base_and_upgraded_boundaries() -> void:
    var base := GameSession.new(func() -> float: return 0.9)
    _plant_turnip(base)
    var base_preview := _assert_preview(
        base,
        FARM_CELL,
        GameRules.CommandCode.CROP_WATERED,
        GameRules.FarmingAction.WATERING_CAN,
        GameRules.CropKind.TURNIP,
    )
    assert_eq(base_preview["cost"], {"minutes": 20, "stamina": 2})
    assert_eq(base.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
    assert_eq(int(base.snapshot()["stamina"]), GameRules.MAX_STAMINA - 4 - 2)

    var upgraded := _water_target_session(GameRules.MAX_STAMINA - 4, true)
    var upgraded_preview := _assert_preview(
        upgraded,
        FARM_CELL,
        GameRules.CommandCode.CROP_WATERED,
        GameRules.FarmingAction.WATERING_CAN,
        GameRules.CropKind.TURNIP,
    )
    assert_eq(upgraded_preview["cost"], {"minutes": 20, "stamina": 1})
    assert_eq(upgraded.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
    assert_eq(int(upgraded.snapshot()["stamina"]), GameRules.MAX_STAMINA - 4 - 1)

func test_upgraded_watering_succeeds_where_base_watering_cannot() -> void:
    var base := _water_target_session(1, false)
    var base_before := base.snapshot()
    assert_eq(
        base.water(FARM_CELL),
        GameRules.CommandCode.INSUFFICIENT_STAMINA,
    )
    _assert_unchanged(base, base_before)

    var upgraded := _water_target_session(1, true)
    assert_eq(upgraded.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
    assert_eq(int(upgraded.snapshot()["stamina"]), 0)

func test_rain_still_rejects_watering_in_both_ownership_states() -> void:
    for upgraded in [false, true]:
        var session := _water_target_session(GameRules.MAX_STAMINA, upgraded, &"rainy")
        var before := session.snapshot()
        assert_eq(session.water(FARM_CELL), GameRules.CommandCode.RAIN_WATERS_CROPS)
        _assert_unchanged(session, before)

func test_ship_item_validates_target_quantity_and_carried_inventory() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _grow_and_harvest_turnip(session)

    var before_wrong_target := session.snapshot()
    assert_eq(
        session.ship_item(&"turnip", 1, Vector2i(0, 0)),
        GameRules.CommandCode.NOT_AT_SHIPPING_BIN,
    )
    _assert_unchanged(session, before_wrong_target)

    var before_invalid_quantity := session.snapshot()
    assert_eq(
        session.ship_item(&"turnip", 0, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.INVALID_QUANTITY,
    )
    _assert_unchanged(session, before_invalid_quantity)

    var before_insufficient_crops := session.snapshot()
    assert_eq(
        session.ship_item(&"potato", 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.INSUFFICIENT_ITEMS,
    )
    _assert_unchanged(session, before_insufficient_crops)

    assert_eq(
        session.ship_item(&"turnip", 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    var deposited := session.snapshot()
    assert_eq(deposited["harvested"][&"turnip"], 0)
    assert_eq(deposited["pending_shipment"][&"turnip"], 1)

func test_watered_sunny_crop_advances_once_and_resets_watered_flag() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _plant_turnip(session)
    assert_eq(session.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)

    var snapshot := session.snapshot()
    assert_eq(snapshot["day"], 2)
    assert_eq(snapshot["farm"][0]["crop"]["growth"], 1)
    assert_false(snapshot["farm"][0]["crop"]["watered_today"])
    assert_eq(snapshot["pending_morning_summary"]["crops_advanced"], 1)
    assert_eq(snapshot["pending_morning_summary"].get("crops_withered", -1), 0)
    assert_eq(snapshot["pending_morning_summary"]["stamina_restored"], 6)
    assert_eq(snapshot["pending_morning_summary"]["next_weather"], &"sunny")

func test_two_unwatered_sunny_nights_wither_crop_but_keep_soil() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _plant_turnip(session)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)

    var snapshot := session.snapshot()
    assert_eq(snapshot["day"], 2)
    assert_eq(snapshot["farm"][0]["crop"]["growth"], 0)
    assert_eq(snapshot["farm"][0]["crop"].get("dry_nights", -1), 1)
    assert_false(snapshot["farm"][0]["crop"]["watered_today"])
    assert_eq(snapshot["pending_morning_summary"]["crops_advanced"], 0)
    assert_eq(snapshot["pending_morning_summary"].get("crops_withered", -1), 0)

    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)

    snapshot = session.snapshot()
    assert_true(snapshot["farm"][0]["tilled"])
    assert_null(snapshot["farm"][0]["crop"])
    assert_eq(snapshot["pending_morning_summary"]["crops_advanced"], 0)
    assert_eq(snapshot["pending_morning_summary"].get("crops_withered", -1), 1)

func test_a_new_season_withers_the_crops_that_do_not_grow_in_it() -> void:
    # 25 November: a Sweet potato ripens before winter, a Pumpkin is still
    # growing, and a Komatsuna grows in winter too.
    var session := SeasonFixture.session_on(SeasonFixture.WINTER_START - 6)
    var seeded := session.state()
    seeded["bag"] = {&"sweet_potato_seeds": 1, &"pumpkin_seeds": 1, &"komatsuna_seeds": 1}
    seeded["seed_slots"] = [
        &"sweet_potato_seeds", &"pumpkin_seeds", &"komatsuna_seeds", &"", &"", &"", &"", &"",
    ]
    assert_eq(SessionStateValidator.state_error(seeded), "")
    assert_true(session.restore_state(seeded))
    var cells := {
        GameRules.CropKind.SWEET_POTATO: FARM_CELL,
        GameRules.CropKind.PUMPKIN: SECOND_FARM_CELL,
        GameRules.CropKind.KOMATSUNA: DEEP_FARM_CELL,
    }
    for kind in cells:
        var slot := SeedSlots.index_of(session.snapshot()["seed_slots"], ItemRules.seed_item(kind))
        if slot != int(session.snapshot()["picked_slot"]):
            assert_eq(session.pick_slot(slot), GameRules.CommandCode.SEED_SELECTED)
        assert_eq(session.hoe(cells[kind]), GameRules.CommandCode.SOIL_TILLED)
        assert_eq(session.plant(cells[kind]), GameRules.CommandCode.CROP_PLANTED)
    for night in 6:
        if night == 5:
            var ripe: Dictionary = session.snapshot()["farm"][session._farm_index(FARM_CELL)]["crop"]
            assert_true(
                GameRules.is_mature(GameRules.CropKind.SWEET_POTATO, int(ripe["growth"])),
                "the Sweet potato is ripe on 30 November",
            )
        for kind in cells:
            assert_true(
                session.water(cells[kind])
                in [GameRules.CommandCode.CROP_WATERED, GameRules.CommandCode.CROP_MATURE],
            )
        assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
        if night < 5:
            var autumn_summary: Dictionary = session.snapshot()["pending_morning_summary"]
            assert_eq(autumn_summary["season_withered"], 0, "no season change on night %d" % night)
            assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

    var snapshot := session.snapshot()
    assert_eq(snapshot["day"], SeasonFixture.WINTER_START)
    var summary: Dictionary = snapshot["pending_morning_summary"]
    assert_eq(summary["season_withered"], 2, "the ripe Sweet potato and the growing Pumpkin")
    assert_eq(summary["crops_withered"], 0, "season withering is counted on its own")
    var farm: Array = snapshot["farm"]
    var sweet_potato: Dictionary = farm[session._farm_index(FARM_CELL)]
    var pumpkin: Dictionary = farm[session._farm_index(SECOND_FARM_CELL)]
    var komatsuna: Dictionary = farm[session._farm_index(DEEP_FARM_CELL)]
    assert_null(sweet_potato["crop"], "a ripe crop withers too")
    assert_true(sweet_potato["tilled"], "the soil stays tilled")
    assert_null(pumpkin["crop"])
    assert_not_null(komatsuna["crop"], "Komatsuna grows in winter")
    assert_eq(session.acknowledge_month_report(), GameRules.CommandCode.MONTH_REPORT_CLOSED)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

func test_successful_water_resets_dry_streak_before_growth_resumes() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _plant_turnip(session)
    _sleep_and_ack(session)
    assert_eq(session.snapshot()["farm"][0]["crop"].get("dry_nights", -1), 1)

    assert_eq(session.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
    assert_eq(session.snapshot()["farm"][0]["crop"].get("dry_nights", -1), 0)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    var watered := session.snapshot()
    assert_eq(watered["farm"][0]["crop"]["growth"], 1)
    assert_eq(watered["farm"][0]["crop"].get("dry_nights", -1), 0)
    assert_eq(watered["pending_morning_summary"].get("crops_withered", -1), 0)

    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    var missed_again := session.snapshot()
    assert_not_null(missed_again["farm"][0]["crop"])
    assert_eq(missed_again["farm"][0]["crop"].get("dry_nights", -1), 1)
    assert_eq(missed_again["pending_morning_summary"]["crops_advanced"], 0)
    assert_eq(missed_again["pending_morning_summary"].get("crops_withered", -1), 0)

func test_rain_resets_dry_streak_and_following_sunny_night_is_first_warning() -> void:
    var rolls := [0.1, 0.9, 0.9]
    var roll_index := [0]
    var session := GameSession.new(func() -> float:
        var roll: float = rolls[roll_index[0]]
        roll_index[0] += 1
        return roll
    )
    _plant_turnip(session, FARM_CELL)
    _plant_turnip(session, SECOND_FARM_CELL)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    var first_dry_night := session.snapshot()
    assert_eq(first_dry_night["weather"], &"rainy")
    for crop_index in 2:
        assert_eq(first_dry_night["farm"][crop_index]["crop"].get("dry_nights", -1), 1)
    assert_eq(first_dry_night["pending_morning_summary"].get("crops_withered", -1), 0)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

    var before_rain_water := session.snapshot()
    assert_eq(session.water(FARM_CELL), GameRules.CommandCode.RAIN_WATERS_CROPS)
    _assert_unchanged(session, before_rain_water)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)

    var snapshot := session.snapshot()
    assert_eq(snapshot["weather"], &"sunny")
    assert_eq(snapshot["farm"][0]["crop"]["growth"], 1)
    assert_eq(snapshot["farm"][1]["crop"]["growth"], 1)
    assert_eq(snapshot["farm"][0]["crop"].get("dry_nights", -1), 0)
    assert_eq(snapshot["farm"][1]["crop"].get("dry_nights", -1), 0)
    assert_false(snapshot["farm"][0]["crop"]["watered_today"])
    assert_false(snapshot["farm"][1]["crop"]["watered_today"])
    assert_eq(snapshot["pending_morning_summary"]["crops_advanced"], 2)
    assert_eq(snapshot["pending_morning_summary"].get("crops_withered", -1), 0)
    assert_eq(snapshot["pending_morning_summary"]["next_weather"], &"sunny")

    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    snapshot = session.snapshot()
    assert_eq(snapshot["farm"][0]["crop"].get("dry_nights", -1), 1)
    assert_eq(snapshot["farm"][1]["crop"].get("dry_nights", -1), 1)
    assert_eq(snapshot["pending_morning_summary"]["crops_advanced"], 0)
    assert_eq(snapshot["pending_morning_summary"].get("crops_withered", -1), 0)

func test_mature_crop_survives_two_sunny_dry_nights_and_stays_harvestable() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _mature_turnip(session)

    for _night in 2:
        assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
        var snapshot := session.snapshot()
        assert_eq(snapshot["farm"][0]["crop"]["growth"], GameRules.growth_nights(GameRules.CropKind.TURNIP))
        assert_eq(snapshot["farm"][0]["crop"].get("dry_nights", -1), 0)
        assert_eq(snapshot["pending_morning_summary"].get("crops_withered", -1), 0)
        assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

    assert_eq(session.harvest(FARM_CELL), GameRules.CommandCode.CROP_HARVESTED)

func test_restored_mature_crop_with_dry_streak_is_rejected_atomically() -> void:
    for weather: StringName in [&"sunny", &"rainy"]:
        var session := GameSession.new(func() -> float: return 0.9)
        var before := session.snapshot()
        var restored_state := session.state()
        restored_state["weather"] = weather
        restored_state["weather_history"] = [weather]
        restored_state["farm"][0]["tilled"] = true
        restored_state["farm"][0]["crop"] = {
            "kind": &"turnip",
            "growth": GameRules.growth_nights(GameRules.CropKind.TURNIP),
            "dry_nights": 1,
            "watered_today": false,
        }
        assert_eq(
            SessionStateValidator.state_error(restored_state),
            "farm[0].crop.dry_nights must be zero on a mature or watered crop",
        )
        assert_false(session.restore_state(restored_state))
        assert_eq(session.snapshot(), before)

func test_two_crops_wither_in_one_transition_and_count_separately_from_growth() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _plant_turnip(session, FARM_CELL)
    _plant_turnip(session, SECOND_FARM_CELL)
    _sleep_and_ack(session)

    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    var snapshot := session.snapshot()
    for crop_index in 2:
        assert_true(snapshot["farm"][crop_index]["tilled"])
        assert_null(snapshot["farm"][crop_index]["crop"])
    assert_eq(snapshot["pending_morning_summary"]["crops_advanced"], 0)
    assert_eq(snapshot["pending_morning_summary"].get("crops_withered", -1), 2)

func test_sleep_wrong_target_preserves_snapshot_and_does_not_consume_weather() -> void:
    var weather_calls := [0]
    var session := GameSession.new(func() -> float:
        weather_calls[0] += 1
        return 0.9
    )
    var before := session.snapshot()
    assert_eq(session.sleep(Vector2i(0, 0)), GameRules.CommandCode.NOT_AT_BED)
    _assert_unchanged(session, before)
    assert_eq(weather_calls[0], 0)

func test_invalid_sleep_weather_roll_is_an_invariant_error() -> void:
    var session := GameSession.new(func() -> float: return 1.0)
    HouseFixture.sleep(session)
    assert_engine_error_count(1)

func test_next_weather_uses_rain_thresholds_and_consumes_one_roll_per_sleep() -> void:
    var rolls := [0.249999, 0.25]
    var roll_index := [0]
    var session := GameSession.new(func() -> float:
        var roll: float = rolls[roll_index[0]]
        roll_index[0] += 1
        return roll
    )
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.snapshot()["weather"], &"rainy")
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.snapshot()["weather"], &"sunny")
    assert_eq(roll_index[0], 2)

func test_sleep_settles_shipping_once_and_stores_itemized_summary() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _grow_and_harvest_turnip(session)
    assert_eq(
        session.ship_item(&"turnip", 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)

    var snapshot := session.snapshot()
    assert_eq(snapshot["money"], GameRules.STARTING_MONEY + 3500)
    assert_eq(snapshot["pending_shipment"], {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0})
    assert_eq(
        snapshot["pending_morning_summary"]["shipments"],
        [{"item": &"turnip", "quantity": 1, "amount": 3500}],
    )
    assert_eq(snapshot["pending_morning_summary"]["shipping_income"], 3500)
    assert_eq(snapshot["pending_morning_summary"]["money_after_shipping"], 18500)

    var before_duplicate_sleep := snapshot
    assert_eq(
        HouseFixture.sleep(session),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(session, before_duplicate_sleep)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(session.snapshot()["money"], 18500)

func test_pending_morning_summary_blocks_active_commands_without_mutation() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _plant_turnip(session)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    var before := session.snapshot()

    assert_eq(
        session.pick_slot(1),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(session, before)
    assert_eq(
        session.assign_slot(&"turnip_seeds", 1),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(session, before)
    for command in [session.hoe, session.plant, session.water, session.harvest]:
        assert_eq(command.call(FARM_CELL), GameRules.CommandCode.DAY_SUMMARY_PENDING)
        _assert_unchanged(session, before)
    assert_eq(
        session.apply_target_action(FARM_CELL),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(session, before)
    assert_eq(
        session.buy_seeds(GameRules.CropKind.POTATO, 1, TownContract.SHOP_CELL),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(session, before)
    assert_eq(
        session.buy_tool(&"efficient_can", TownContract.SHOP_CELL),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(session, before)
    assert_eq(
        session.ship_item(&"turnip", 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(session, before)
    var resident := VillagerRules.VillagerId.RESIDENT
    assert_eq(
        session.talk_to(resident)["code"],
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(session, before)
    assert_eq(
        session.gift_crop(
            resident,
            GameRules.CropKind.TURNIP,
        )["code"],
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(session, before)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_SUMMARY_PENDING)
    _assert_unchanged(session, before)
    assert_false(session.advance_clock(1))
    _assert_unchanged(session, before)

    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    var before_duplicate_ack := session.snapshot()
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.NO_DAY_SUMMARY)
    _assert_unchanged(session, before_duplicate_ack)

func test_advance_clock_advances_whole_minutes_and_changes_only_time() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var before := session.snapshot()

    assert_true(session.advance_clock(1))
    var expected := before.duplicate(true)
    expected["time_minutes"] = GameRules.DAY_START_MINUTES + 1
    assert_eq(session.snapshot(), expected)

    assert_true(session.advance_clock(119))
    expected["time_minutes"] = GameRules.DAY_START_MINUTES + 120
    assert_eq(session.snapshot(), expected)

func test_advance_clock_reaches_cutoff_exactly_and_clamps_overshoot() -> void:
    var exact := GameSession.new(func() -> float: return 0.9)
    assert_true(
        exact.advance_clock(
            GameRules.ACTION_CUTOFF_MINUTES - GameRules.DAY_START_MINUTES
        )
    )
    var at_cutoff := exact.snapshot()
    assert_eq(int(at_cutoff["time_minutes"]), GameRules.ACTION_CUTOFF_MINUTES)
    assert_eq(int(at_cutoff["day"]), 1)
    assert_null(at_cutoff["pending_morning_summary"])

    var overshoot := GameSession.new(func() -> float: return 0.9)
    overshoot.set("_time_minutes", GameRules.ACTION_CUTOFF_MINUTES - 30)
    assert_true(overshoot.advance_clock(60))
    var clamped := overshoot.snapshot()
    assert_eq(int(clamped["time_minutes"]), GameRules.ACTION_CUTOFF_MINUTES)
    assert_eq(int(clamped["day"]), 1)
    assert_null(clamped["pending_morning_summary"])

func test_advance_clock_stays_at_cutoff_without_rollover() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    session.set("_time_minutes", GameRules.ACTION_CUTOFF_MINUTES)
    var before := session.snapshot()
    assert_false(session.advance_clock(1))
    _assert_unchanged(session, before)
    assert_false(session.advance_clock(120))
    _assert_unchanged(session, before)
    assert_eq(int(session.snapshot()["day"]), 1)

func _market_day_session_from(state: Dictionary, session: GameSession = null) -> GameSession:
    if session == null:
        session = GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    seeded["day"] = MARKET_DAY
    seeded["weather_history"] = []
    for _day in MARKET_DAY:
        seeded["weather_history"].append(&"sunny")
    for field in state:
        seeded[field] = state[field]
    seeded["weather_history"][MARKET_DAY - 1] = seeded["weather"]
    assert_eq(SessionStateValidator.state_error(seeded), "")
    assert_true(session.restore_state(seeded))
    var snapshot := session.snapshot()
    assert_eq(snapshot["day"], MARKET_DAY)
    assert_null(snapshot["pending_morning_summary"])
    for field in ["bag", "pending_shipment", "shipped", "month_shipped", "money"]:
        if state.has(field):
            assert_eq(snapshot[field], state[field])
    return session

func _market_day_state() -> Dictionary:
    return {
        "story": {&"s1_chat": 1},
        "messages_read": 1,
        "bag": {&"turnip_seeds": 3, &"turnip": 2},
        "pending_shipment": {&"turnip": 1, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0},
        "shipped": {&"turnip": 3, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0},
        "month_shipped": {&"turnip": 1, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0},
    }

func _empty_counts() -> Dictionary:
    return {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0}

func test_harvest_market_before_the_months_last_day_is_not_ready() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var before := session.snapshot()
    assert_eq(
        session.visit_harvest_market(TownContract.MARKET_CELL),
        GameRules.CommandCode.MARKET_NOT_READY,
    )
    _assert_unchanged(session, before)

    _drive_to_town(session)
    var in_town := session.snapshot()
    assert_eq(
        session.visit_harvest_market(TownContract.MARKET_CELL),
        GameRules.CommandCode.MARKET_NOT_READY,
    )
    _assert_unchanged(session, in_town)

func test_market_day_requires_the_exact_market_cell() -> void:
    var session := _market_day_session_from({})
    var before := session.snapshot()
    for target: Variant in [TownContract.MARKET_CELL, TownContract.SHOP_CELL, null]:
        assert_eq(
            session.visit_harvest_market(target),
            GameRules.CommandCode.NOT_AT_MARKET,
        )
        _assert_unchanged(session, before)

    _drive_to_town(session)
    var in_town := session.snapshot()
    for target: Variant in [TownContract.SHOP_CELL, Vector2i(0, 0), null]:
        assert_eq(
            session.visit_harvest_market(target),
            GameRules.CommandCode.NOT_AT_MARKET,
        )
        _assert_unchanged(session, in_town)

## HPA-1271: the market ends the day in town; the farmer wakes at home on
## 1 April with the month report riding the morning summary.
func test_market_visit_ends_the_day_and_carries_the_month_report() -> void:
    var session := _market_day_session_from(_market_day_state())
    _drive_to_town(session)
    assert_eq(
        session.visit_harvest_market(TownContract.MARKET_CELL),
        GameRules.CommandCode.MARKET_HELD,
    )
    var snapshot := session.snapshot()
    assert_eq(snapshot["day"], MARKET_DAY + 1)
    assert_eq(CalendarRules.date(snapshot["day"])["month"], 4)
    assert_eq(snapshot["location"], GameRules.MapId.FARM)
    assert_eq(snapshot["time_minutes"], GameRules.DAY_START_MINUTES)
    assert_eq(snapshot["weather_history"], [snapshot["weather"]], "April's weather starts over")
    assert_eq(snapshot["bag"], {&"turnip_seeds": 3, &"turnip": 2})
    assert_eq(snapshot["shipped"][&"turnip"], 4)
    assert_eq(snapshot["month_shipped"], _empty_counts(), "April's count starts over")
    assert_eq(snapshot["pending_shipment"], _empty_counts())
    assert_eq(snapshot["money"], GameRules.STARTING_MONEY + 3500)
    var summary: Dictionary = snapshot["pending_morning_summary"]
    assert_eq(summary["completed_day"], MARKET_DAY)
    assert_eq(summary["next_day"], MARKET_DAY + 1)
    assert_eq(summary["month_shipped"][&"turnip"], 2)

    var report := ContentRules.build_month_report(snapshot)
    assert_eq(report["shipped_count"], 2)
    assert_eq(report["shipped_value"], 7000)
    assert_eq(report["market_day"], MARKET_DAY)
    assert_eq(report["next_day"], MARKET_DAY + 1)

    var state := session.state()
    assert_eq(SessionStateValidator.state_error(state), "")
    var restored := GameSession.new(func() -> float: return 0.9)
    assert_true(restored.restore_state(state))
    assert_eq(restored.state(), state)

func test_market_and_bed_routes_reach_the_same_next_morning() -> void:
    var market := _market_day_session_from(_market_day_state())
    _drive_to_town(market)
    assert_eq(
        market.visit_harvest_market(TownContract.MARKET_CELL),
        GameRules.CommandCode.MARKET_HELD,
    )
    var bed := _market_day_session_from(_market_day_state())
    assert_eq(HouseFixture.sleep(bed), GameRules.CommandCode.DAY_ADVANCED)
    # Only the bed teaches the sleep tip; everything else matches.
    var market_state := market.state()
    var bed_state := bed.state()
    assert_false(market_state["tutorial"][&"sleep"])
    assert_true(bed_state["tutorial"][&"sleep"])
    market_state.erase("tutorial")
    bed_state.erase("tutorial")
    assert_eq(market_state, bed_state)
    assert_eq(market.snapshot()["location"], bed.snapshot()["location"])
    assert_eq(
        ContentRules.build_month_report(market.snapshot()),
        ContentRules.build_month_report(bed.snapshot()),
    )

func test_sleeping_through_the_market_day_runs_the_normal_overnight_step() -> void:
    var weather_calls := [0]
    var session := GameSession.new(func() -> float:
        weather_calls[0] += 1
        return 0.1
    )
    var state := _market_day_state()
    state["time_minutes"] = 1200
    state["stamina"] = 5
    _market_day_session_from(state, session)
    var seeded := session.state()
    seeded["farm"][0]["tilled"] = true
    seeded["farm"][0]["crop"] = {
        "kind": &"turnip",
        "growth": 0,
        "dry_nights": 0,
        "watered_today": true,
    }
    seeded["relationships"][&"resident"]["talked_today"] = true
    seeded["relationships"][&"resident"]["gifted_today"] = true
    assert_true(session.restore_state(seeded))

    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)

    var after := session.snapshot()
    assert_eq(after["day"], MARKET_DAY + 1)
    assert_eq(weather_calls[0], 1)
    assert_eq(after["weather"], &"rainy")
    assert_eq(after["weather_history"], [&"rainy"])
    assert_eq(after["time_minutes"], GameRules.DAY_START_MINUTES)
    assert_eq(after["stamina"], GameRules.MAX_STAMINA)
    assert_eq(after["farm"][0]["crop"]["growth"], 1, "the crop grew over the market night")
    assert_false(after["relationships"][&"resident"]["talked_today"])
    assert_false(after["relationships"][&"resident"]["gifted_today"])
    assert_not_null(after["pending_morning_summary"]["month_shipped"])

## The report closes first, then the ordinary morning summary; nothing else
## runs until both are acknowledged.
func test_the_month_report_then_the_morning_summary_gate_the_next_day() -> void:
    var session := _market_day_session_from(_market_day_state())
    _drive_to_town(session)
    assert_eq(
        session.visit_harvest_market(TownContract.MARKET_CELL),
        GameRules.CommandCode.MARKET_HELD,
    )
    var pending := session.snapshot()
    assert_eq(
        session.pick_slot(0),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    for command in [session.hoe, session.plant, session.water, session.harvest]:
        assert_eq(command.call(FARM_CELL), GameRules.CommandCode.DAY_SUMMARY_PENDING)
    assert_eq(
        session.ship_item(&"turnip", 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    assert_eq(
        HouseFixture.sleep(session),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    assert_eq(
        session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    assert_false(session.advance_clock(1))
    # The morning summary waits for the report: an early acknowledgment is
    # refused and changes nothing.
    assert_eq(
        session.acknowledge_morning_summary(),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(session, pending)

    assert_eq(session.acknowledge_month_report(), GameRules.CommandCode.MONTH_REPORT_CLOSED)
    var summary: Dictionary = session.snapshot()["pending_morning_summary"]
    assert_eq(summary["month_shipped"], null)
    assert_eq(summary["next_day"], MARKET_DAY + 1)
    var report_closed := session.snapshot()
    assert_eq(session.acknowledge_month_report(), GameRules.CommandCode.NO_DAY_SUMMARY)
    _assert_unchanged(session, report_closed)
    assert_eq(SessionStateValidator.state_error(session.state()), "")

    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(session.acknowledge_month_report(), GameRules.CommandCode.NO_DAY_SUMMARY)
    assert_eq(session.hoe(FARM_CELL), GameRules.CommandCode.SOIL_TILLED)

func test_an_ordinary_morning_has_no_month_report() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.snapshot()["pending_morning_summary"]["month_shipped"], null)
    var before := session.snapshot()
    assert_eq(session.acknowledge_month_report(), GameRules.CommandCode.NO_DAY_SUMMARY)
    _assert_unchanged(session, before)

## The year never ends: 28 February rolls into 1 March of Year 2, with the
## February market report on the way.
func test_the_year_wraps_from_28_february_to_1_march() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    seeded["day"] = CalendarRules.DAYS_PER_YEAR
    seeded["weather_history"] = []
    for _day in CalendarRules.month_length(2):
        seeded["weather_history"].append(&"sunny")
    seeded["last_month_weather"] = SeasonFixture.last_month_weather(&"sunny", CalendarRules.DAYS_PER_YEAR)
    assert_eq(SessionStateValidator.state_error(seeded), "")
    assert_true(session.restore_state(seeded))
    assert_true(CalendarRules.is_market_day(CalendarRules.DAYS_PER_YEAR))
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    var snapshot := session.snapshot()
    assert_eq(snapshot["day"], CalendarRules.DAYS_PER_YEAR + 1)
    var date := CalendarRules.date(snapshot["day"])
    assert_eq([date["year"], date["month"], date["day"]], [2, 3, 1])
    assert_not_null(snapshot["pending_morning_summary"]["month_shipped"])
    assert_eq(snapshot["weather_history"].size(), 1)
    assert_eq(SessionStateValidator.state_error(session.state()), "")

## Every crop is bought in its own season, grown, harvested and shipped at
## its own sale value: town seeds at the Seed Shop, Kumo Mart seeds through a
## real phone order and the overnight parcel.
func test_public_all_crop_lifecycles_are_successful() -> void:
    for kind in range(GameRules.CropKind.size()):
        var crop_key := GameRules.crop_key(kind)
        var seed_id := CatalogRules.seed_item(kind)
        var session := SeasonFixture.session_on(SeasonFixture.first_day_for(kind))
        var held := int(session.snapshot()["seeds"][crop_key])
        if CatalogRules.store_for(seed_id) == CatalogRules.Store.SEED_SHOP:
            _drive_to_town(session)
            assert_eq(
                session.buy_seeds(kind, 1, TownContract.SHOP_CELL),
                GameRules.CommandCode.SEEDS_PURCHASED,
            )
            _drive_home(session)
        else:
            var paid := int(session.snapshot()["money"])
            assert_eq(session.order_online(seed_id, 1), GameRules.CommandCode.ORDER_PLACED, crop_key)
            assert_eq(
                paid - int(session.snapshot()["money"]),
                CatalogRules.price(seed_id) + CatalogRules.DELIVERY_FEE,
                "%s: the seed and the delivery fee are paid at once" % crop_key,
            )
            assert_eq(session.snapshot()["seeds"][crop_key], held, "%s: nothing arrives before morning" % crop_key)
            assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
            assert_eq(
                session.snapshot()["pending_morning_summary"]["delivered"],
                [{"item": seed_id, "quantity": 1, "warehoused": 0}],
                "%s: the parcel arrives overnight" % crop_key,
            )
            assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
        assert_eq(session.snapshot()["seeds"][crop_key], held + 1, crop_key)
        var slot := SeedSlots.index_of(session.snapshot()["seed_slots"], seed_id)
        if slot != int(session.snapshot()["picked_slot"]):
            assert_eq(session.pick_slot(slot), GameRules.CommandCode.SEED_SELECTED)
        assert_eq(session.hoe(FARM_CELL), GameRules.CommandCode.SOIL_TILLED)
        assert_eq(session.plant(FARM_CELL), GameRules.CommandCode.CROP_PLANTED, crop_key)
        for _night in GameRules.growth_nights(kind):
            assert_eq(session.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
            _sleep_and_ack(session)
        assert_eq(session.harvest(FARM_CELL), GameRules.CommandCode.CROP_HARVESTED, crop_key)

        var snapshot := session.snapshot()
        assert_eq(snapshot["harvested"][crop_key], 1)
        assert_true(snapshot["farm"][0]["tilled"])
        assert_null(snapshot["farm"][0]["crop"])

        assert_eq(
            session.ship_item(crop_key, 1, WorldContract.SHIPPING_CELL),
            GameRules.CommandCode.ITEMS_SHIPPED,
        )
        var money_before := int(session.snapshot()["money"])
        assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
        var summary: Dictionary = session.snapshot()["pending_morning_summary"]
        var sale := GameRules.sale_value(kind)
        assert_eq(
            summary["shipments"],
            [{"item": crop_key, "quantity": 1, "amount": sale}],
            "%s ships at its own sale value" % crop_key,
        )
        assert_eq(summary["shipping_income"], sale, crop_key)
        assert_eq(int(session.snapshot()["money"]), money_before + sale, crop_key)
        assert_eq(session.snapshot()["shipped"][crop_key], 1, crop_key)
        assert_eq(SessionStateValidator.state_error(session.state()), "", crop_key)

func test_public_potato_loop_reinvests_shipping_income() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _drive_to_town(session)
    assert_eq(
        session.buy_seeds(GameRules.CropKind.POTATO, 1, TownContract.SHOP_CELL),
        GameRules.CommandCode.SEEDS_PURCHASED,
    )
    _drive_home(session)
    assert_eq(
        session.pick_slot(SeedSlots.index_of(session.snapshot()["seed_slots"], &"potato_seeds")),
        GameRules.CommandCode.SEED_SELECTED,
    )
    assert_eq(session.hoe(FARM_CELL), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(FARM_CELL), GameRules.CommandCode.CROP_PLANTED)
    for _night in 5:
        assert_eq(session.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
        assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
        assert_eq(
            session.acknowledge_morning_summary(),
            GameRules.CommandCode.DAY_STARTED,
        )
    assert_eq(session.harvest(FARM_CELL), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(
        session.ship_item(&"potato", 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

    var after_shipping := session.snapshot()
    assert_eq(after_shipping["money"], 19500)
    _drive_to_town(session)
    assert_eq(
        session.buy_seeds(GameRules.CropKind.POTATO, 1, TownContract.SHOP_CELL),
        GameRules.CommandCode.SEEDS_PURCHASED,
    )
    var reinvested := session.snapshot()
    assert_eq(reinvested["money"], 16500)
    assert_eq(reinvested["seeds"][&"potato"], 1)

func test_representative_reinvestment_route_reaches_promising() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var cells := [
        WorldContract.farm_cells()[0],
        WorldContract.farm_cells()[1],
        WorldContract.farm_cells()[2],
    ]

    # Starter crop: three Turnips, watered through three sunny growth nights.
    for cell in cells:
        assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
        assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)  # Day 2
    for cell in cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)  # Day 3
    for cell in cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)  # Day 4, mature

    for cell in cells:
        assert_eq(session.harvest(cell), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(
        session.ship_item(&"turnip", 3, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    _sleep_and_ack(session)  # Day 5, first ¥10,500 shipment settled

    # Reinvest into two more Turnips on already-tilled cells.
    _drive_to_town(session)
    assert_eq(
        session.buy_seeds(GameRules.CropKind.TURNIP, 2, TownContract.SHOP_CELL),
        GameRules.CommandCode.SEEDS_PURCHASED,
    )
    _drive_home(session)
    for cell in cells.slice(0, 2):
        assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        GameRules.DAY_START_MINUTES
            + 2 * GameRules.TRAVEL_MINUTES
            + 2 * (
                GameRules.ACTION_MINUTES[GameRules.FarmingAction.SEEDS]
                + GameRules.ACTION_MINUTES[GameRules.FarmingAction.WATERING_CAN]
            ),
        "Day 5 charges the two drives plus two plant+water pairs",
    )
    _sleep_and_ack(session)  # Day 6
    for cell in cells.slice(0, 2):
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)  # Day 7
    for cell in cells.slice(0, 2):
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)  # Day 8, mature

    for cell in cells.slice(0, 2):
        assert_eq(session.harvest(cell), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(
        session.ship_item(&"turnip", 2, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    _sleep_and_ack(session)  # Day 9, second ¥7,000 shipment settled

    while int(session.snapshot()["day"]) < MARKET_DAY:
        _sleep_and_ack(session)

    # 31 March: the town market ends the month.
    _drive_to_town(session)
    assert_eq(
        session.visit_harvest_market(TownContract.MARKET_CELL),
        GameRules.CommandCode.MARKET_HELD,
    )
    var result := ContentRules.build_month_report(session.snapshot())
    assert_eq(result["shipped_count"], 5)
    assert_eq(result["shipped_value"], 17500)
    assert_true(int(result["shipped_value"]) >= ContentRules.PROMISING_SHIPPED_VALUE)
    assert_eq(result["tier"], &"promising_farmer")
    assert_eq(result["next_day"], MARKET_DAY + 1)

    # Then the farm carries on into 1 April.
    assert_eq(session.acknowledge_month_report(), GameRules.CommandCode.MONTH_REPORT_CLOSED)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    var april := session.snapshot()
    assert_eq([CalendarRules.date(april["day"])["month"], CalendarRules.date(april["day"])["day"]], [4, 1])
    assert_eq(april["location"], GameRules.MapId.FARM)
    var april_cell: Vector2i = WorldContract.farm_cells()[3]
    assert_eq(session.hoe(april_cell), GameRules.CommandCode.SOIL_TILLED)

    # April ships one Potato, so the next report must not repeat March.
    _drive_to_town(session)
    assert_eq(
        session.buy_seeds(GameRules.CropKind.POTATO, 1, TownContract.SHOP_CELL),
        GameRules.CommandCode.SEEDS_PURCHASED,
    )
    _drive_home(session)
    assert_eq(session.pick_slot(SeedSlots.index_of(session.snapshot()["seed_slots"], &"potato_seeds")), GameRules.CommandCode.SEED_SELECTED)
    assert_eq(session.plant(april_cell), GameRules.CommandCode.CROP_PLANTED)
    for _night in GameRules.growth_nights(GameRules.CropKind.POTATO):
        assert_eq(session.water(april_cell), GameRules.CommandCode.CROP_WATERED)
        _sleep_and_ack(session)
    assert_eq(session.harvest(april_cell), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(
        session.ship_item(&"potato", 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    _sleep_and_ack(session)  # 7 April, the Potato is paid
    var paid := session.snapshot()
    assert_eq(paid["month_shipped"][&"potato"], 1)
    assert_eq(paid["month_shipped"][&"turnip"], 0, "March's Turnips left with March's report")
    assert_eq(paid["shipped"][&"turnip"], 5)
    assert_eq(paid["shipped"][&"potato"], 1)

    # 30 April ends by bed: the 1 May report counts April alone.
    var april_end := MARKET_DAY + CalendarRules.month_length(4)
    while int(session.snapshot()["day"]) < april_end:
        _sleep_and_ack(session)
    assert_eq(session.snapshot()["weather_history"].size(), CalendarRules.month_length(4))
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    var may := session.snapshot()
    assert_eq([CalendarRules.date(may["day"])["month"], CalendarRules.date(may["day"])["day"]], [5, 1])
    var may_report := ContentRules.build_month_report(may)
    assert_eq(may_report["shipped_count"], 1)
    assert_eq(may_report["shipped_value"], GameRules.sale_value(GameRules.CropKind.POTATO))
    assert_eq(may["pending_morning_summary"]["month_shipped"][&"potato"], 1)
    assert_eq(may["pending_morning_summary"]["month_shipped"][&"turnip"], 0)
    assert_eq(may["shipped"][&"turnip"], 5, "lifetime counts keep March")
    assert_eq(may["shipped"][&"potato"], 1)
    for kind in range(GameRules.CropKind.size()):
        assert_eq(may["month_shipped"][GameRules.crop_key(kind)], 0, "May's counts start over")
    assert_eq(may["weather_history"].size(), 1, "May's weather starts over")
    assert_eq(SessionStateValidator.state_error(session.state()), "")
    assert_eq(
        session.acknowledge_morning_summary(),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    assert_eq(session.acknowledge_month_report(), GameRules.CommandCode.MONTH_REPORT_CLOSED)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(session.hoe(WorldContract.farm_cells()[4]), GameRules.CommandCode.SOIL_TILLED)

func test_upgrade_purchase_keeps_reinvestment_route_intact() -> void:
    # Economy-safety clone of the representative route: the same five Turnips
    # reach the same ¥17,500 / promising_farmer report when the ¥20,000 upgrade is
    # bought at the first-settlement seam. This proves purchase accounting
    # does not corrupt the route; the ¥20,000 value proof itself stays with the
    # larger-farm throughput benchmark in test_balance_gate_*.
    var session := GameSession.new(func() -> float: return 0.9)
    var cells := [
        WorldContract.farm_cells()[0],
        WorldContract.farm_cells()[1],
        WorldContract.farm_cells()[2],
    ]

    # Starter crop: three Turnips, watered through three sunny growth nights.
    for cell in cells:
        assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
        assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)  # Day 2
    for cell in cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)  # Day 3
    for cell in cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)  # Day 4, mature

    for cell in cells:
        assert_eq(session.harvest(cell), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(
        session.ship_item(&"turnip", 3, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    _sleep_and_ack(session)  # Day 5, first ¥10,500 shipment settled

    # The purchase seam: ¥25,500 settled -> upgrade -> ¥5,500 -> two seeds -> ¥1,500.
    assert_eq(int(session.snapshot()["money"]), 25500)
    _drive_to_town(session)
    assert_eq(
        session.buy_tool(&"efficient_can", TownContract.SHOP_CELL),
        GameRules.CommandCode.TOOL_BOUGHT,
    )
    assert_eq(int(session.snapshot()["money"]), 5500)
    assert_true(session.snapshot()["owned_tools"].has(&"efficient_can"))
    assert_eq(
        session.buy_seeds(GameRules.CropKind.TURNIP, 2, TownContract.SHOP_CELL),
        GameRules.CommandCode.SEEDS_PURCHASED,
    )
    assert_eq(int(session.snapshot()["money"]), 1500)
    _drive_home(session)

    # Same reinvestment into two more Turnips on already-tilled cells.
    for cell in cells.slice(0, 2):
        assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)  # Day 6
    for cell in cells.slice(0, 2):
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)  # Day 7
    for cell in cells.slice(0, 2):
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)  # Day 8, mature

    for cell in cells.slice(0, 2):
        assert_eq(session.harvest(cell), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(
        session.ship_item(&"turnip", 2, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    _sleep_and_ack(session)  # Day 9, second ¥7,000 shipment settles into ¥8,500

    while int(session.snapshot()["day"]) < MARKET_DAY:
        _sleep_and_ack(session)

    # The bed route: sleeping through 31 March reaches the same report.
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    var final := session.snapshot()
    var result := ContentRules.build_month_report(final)
    assert_eq(result["shipped_count"], 5)
    assert_eq(result["shipped_value"], 17500)
    assert_eq(result["tier"], &"promising_farmer")
    assert_true(final["owned_tools"].has(&"efficient_can"))
    assert_eq(int(final["money"]), 8500)
    assert_eq(int(final["day"]), MARKET_DAY + 1)
    # No ending: 1 April starts once the report and summary close.
    assert_eq(session.acknowledge_month_report(), GameRules.CommandCode.MONTH_REPORT_CLOSED)
    _sleep_and_ack_from_summary(session)
    assert_eq(int(session.snapshot()["day"]), MARKET_DAY + 2)

func test_real_command_route_reaches_heart_of_the_harvest() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var hana := VillagerRules.VillagerId.RESIDENT
    var cells := WorldContract.farm_cells()
    var turnip_cells := [cells[0], cells[1], cells[2]]
    var potato_cells := [cells[0], cells[1]]
    var late_turnip_cells := [cells[2], cells[3], cells[4], cells[5]]
    var town_days := 0

    for cell in turnip_cells:
        assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
        assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)
    for cell in turnip_cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)
    for cell in turnip_cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)

    for cell in turnip_cells:
        assert_eq(session.harvest(cell), GameRules.CommandCode.CROP_HARVESTED)
    _drive_to_town(session)
    town_days += 1
    var talk: Dictionary = session.talk_to(hana)
    assert_eq(talk["code"], GameRules.CommandCode.VILLAGER_TALKED)
    assert_eq(talk["points_gained"], VillagerRules.TALK_POINTS)
    assert_false(talk["close_friend_sequence"])
    var gift: Dictionary = session.gift_crop(hana, GameRules.CropKind.TURNIP)
    assert_eq(gift["code"], GameRules.CommandCode.CROP_GIFTED)
    assert_eq(
        gift["points_gained"],
        VillagerRules.GIFT_POINTS + VillagerRules.FAVOURITE_GIFT_BONUS,
    )
    assert_eq(gift["gift_reaction"], &"favourite")
    assert_eq(
        session.buy_seeds(GameRules.CropKind.POTATO, 2, TownContract.SHOP_CELL),
        GameRules.CommandCode.SEEDS_PURCHASED,
    )
    assert_eq(
        session.buy_seeds(GameRules.CropKind.TURNIP, 1, TownContract.SHOP_CELL),
        GameRules.CommandCode.SEEDS_PURCHASED,
    )
    assert_eq(int(session.snapshot()["money"]), 7000)
    _drive_home(session)
    assert_eq(
        session.ship_item(&"turnip", 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    _sleep_and_ack(session)

    assert_eq(
        session.pick_slot(1),
        GameRules.CommandCode.SEED_SELECTED,
    )
    for cell in potato_cells:
        assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(
        session.pick_slot(0),
        GameRules.CommandCode.SEED_SELECTED,
    )
    assert_eq(session.plant(turnip_cells[2]), GameRules.CommandCode.CROP_PLANTED)
    for cell in turnip_cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)
    for cell in turnip_cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)
    for cell in turnip_cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)

    assert_eq(session.harvest(turnip_cells[2]), GameRules.CommandCode.CROP_HARVESTED)
    for cell in potato_cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _drive_to_town(session)
    town_days += 1
    talk = session.talk_to(hana)
    assert_eq(talk["code"], GameRules.CommandCode.VILLAGER_TALKED)
    assert_eq(talk["points_gained"], VillagerRules.TALK_POINTS)
    gift = session.gift_crop(hana, GameRules.CropKind.TURNIP)
    assert_eq(gift["code"], GameRules.CommandCode.CROP_GIFTED)
    assert_eq(
        gift["points_gained"],
        VillagerRules.GIFT_POINTS + VillagerRules.FAVOURITE_GIFT_BONUS,
    )
    assert_eq(gift["gift_reaction"], &"favourite")
    assert_eq(
        session.buy_seeds(GameRules.CropKind.TURNIP, 4, TownContract.SHOP_CELL),
        GameRules.CommandCode.SEEDS_PURCHASED,
    )
    assert_eq(int(session.snapshot()["money"]), 2500)
    _drive_home(session)
    _sleep_and_ack(session)

    for cell in [cells[3], cells[4], cells[5]]:
        assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    for cell in late_turnip_cells:
        assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
    for cell in potato_cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    assert_eq(int(session.snapshot()["stamina"]), GameRules.MAX_STAMINA - 17)
    _sleep_and_ack(session)

    for cell in potato_cells:
        assert_eq(session.harvest(cell), GameRules.CommandCode.CROP_HARVESTED)
    for cell in late_turnip_cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_ack(session)
    for cell in late_turnip_cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    assert_eq(
        session.ship_item(&"potato", 2, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    _sleep_and_ack(session)

    for cell in late_turnip_cells:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _drive_to_town(session)
    town_days += 1
    talk = session.talk_to(hana)
    assert_eq(talk["code"], GameRules.CommandCode.VILLAGER_TALKED)
    assert_eq(talk["points_gained"], VillagerRules.TALK_POINTS)
    assert_false(talk["close_friend_sequence"])
    gift = session.gift_crop(hana, GameRules.CropKind.TURNIP)
    assert_eq(gift["code"], GameRules.CommandCode.CROP_GIFTED)
    assert_eq(
        gift["points_gained"],
        VillagerRules.GIFT_POINTS + VillagerRules.FAVOURITE_GIFT_BONUS,
    )
    assert_eq(gift["gift_reaction"], &"favourite")
    var close_friend := session.snapshot()
    assert_eq(
        int(close_friend["relationships"][&"resident"]["points"]),
        VillagerRules.CLOSE_FRIEND_POINTS,
    )
    assert_eq(
        close_friend["relationships"][&"resident"]["level"],
        &"close_friend",
    )
    _drive_home(session)
    _sleep_and_ack(session)

    for cell in late_turnip_cells:
        assert_eq(session.harvest(cell), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(
        session.ship_item(&"turnip", 4, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    _sleep_and_ack(session)

    _drive_to_town(session)
    town_days += 1
    assert_gte(town_days, 3)
    talk = session.talk_to(hana)
    assert_eq(talk["code"], GameRules.CommandCode.VILLAGER_TALKED)
    assert_eq(talk["points_gained"], VillagerRules.TALK_POINTS)
    assert_true(talk["close_friend_sequence"])
    _drive_home(session)
    while int(session.snapshot()["day"]) < MARKET_DAY:
        _sleep_and_ack(session)
    _drive_to_town(session)
    assert_eq(
        session.visit_harvest_market(TownContract.MARKET_CELL),
        GameRules.CommandCode.MARKET_HELD,
    )

    var result := ContentRules.build_month_report(session.snapshot())
    assert_eq(result["tier"], &"heart_of_harvest")
    assert_eq(result["title"], "Heart of the Harvest")
    assert_eq(result["shipped_count"], 7)
    assert_eq(result["shipped_value"], 32500)
    assert_gte(int(result["shipped_value"]), ContentRules.HEART_SHIPPED_VALUE)
    assert_eq(result["villager"], "Hana")
    assert_eq(
        session.state()["shipped"],
        {&"turnip": 5, &"potato": 2, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0, &"bamboo_basket": 0, &"charcoal": 0, &"clay_pot": 0},
    )
    assert_eq(int(session.state()["money"]), 31500)
    assert_eq(result["next_day"], MARKET_DAY + 1)

func _benchmark_session(upgraded: bool) -> GameSession:
    # Prepared balance fixture: 1 September (Pumpkin is an autumn crop), ten
    # authored farm cells already tilled
    # and empty, ten Pumpkin seeds, always-sunny weather, and no relationship
    # shortcut. It isolates stamina throughput, not seed-shop accessibility:
    # the upgraded case starts with the can owned and the ¥20,000 already spent
    # (money 0 vs ¥20,000), so no shop trip belongs in the route.
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    # Pumpkin grows in autumn (HPA-1272): the route runs from 1 September.
    SeasonFixture.on_day(seeded, SeasonFixture.AUTUMN_START)
    seeded["money"] = 0 if upgraded else CatalogRules.price(&"efficient_can")
    seeded["owned_tools"] = [&"efficient_can"] if upgraded else []
    BagFixture.seeds(seeded, {&"turnip": 0, &"potato": 0, &"pumpkin": 10, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0})
    seeded["seed_slots"] = [&"pumpkin_seeds", &"", &"", &"", &"", &"", &"", &""]
    seeded["picked_slot"] = 0
    for index in 10:
        seeded["farm"][index]["tilled"] = true
    assert_eq(SessionStateValidator.state_error(seeded), "")
    assert_true(session.restore_state(seeded))
    return session

func _stand_for(target: Vector2i, facing: WorldMath.Facing) -> Vector2:
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[facing]
    return Vector2(target - offset) + Vector2.ONE * 0.5

func _benchmark_stand(cell: Vector2i) -> Vector2:
    var facing := (
        WorldMath.Facing.DOWN
        if cell.y == WorldContract.FARM_PATCH.position.y
        else WorldMath.Facing.UP
    )
    return _stand_for(cell, facing)

func _run_benchmark_route(session: GameSession, crop_count: int) -> void:
    var cells := WorldContract.farm_cells()
    # Day 1: complete Plant + Water pairs cost 3 stamina base vs 2 upgraded.
    # Day 1 walking model (anti-stranding): both routes leave the player
    # spawn (11.5,8.5) and finish at the bed stand for sleep; the same
    # farm-only route in both cases — the shop trip no longer belongs here.
    # Stands are the walkable TARGET_OFFSETS diagonal cells: row y=10 is
    # worked facing DOWN from (x-0.5,9.5), row y=11 facing UP from
    # (x+1.5,12.5). Every leg keeps the 0.18 player half-extent clear of the
    # house, shipping, and workbench footprints.
    # Keyboard movement is 8-directional, so a leg costs more than
    # distance/speed: a diagonal stride covers both axes at once, making leg
    # time (long_axis + short_axis*(sqrt(2)-1)) / MOVE_SPEED of the
    # projected displacement.
    #   upgraded legs: spawn->(3.5,9.5) 3.4832s, 5x0.4024s row-10 steps,
    #     ->(5.5,12.5) 2.0000s, 3x0.4024s row-11 steps, ->(13.5,8.5) 3.0690s
    #     = 11.7714s -> 78min; 360+400+78 ends 13:58.
    #   baseline legs: spawn->(3.5,9.5) 3.4832s, 5x0.4024s row-10 steps,
    #     ->(13.5,8.5) 2.2761s = 7.7712s -> 51min; 360+240+51 ends 10:51.
    # Whole minutes consume travel seconds / REAL_SECONDS_PER_GAME_MINUTE and
    # the sub-minute remainder carries across legs; blocked shop-panel time
    # adds nothing and action minutes are charged separately. Expected
    # minutes floor the same leg sum, so retuning
    # REAL_SECONDS_PER_GAME_MINUTE stays a one-constant change while the
    # 20:00 gate still guards stranding.
    var stands: Array[Vector2] = [WorldContract.PLAYER_SPAWN]
    var first_crop_stand := 1
    for index in crop_count:
        stands.append(_benchmark_stand(cells[index]))
    stands.append(_stand_for(WorldContract.HOUSE_DOOR_CELL, WorldMath.Facing.UP))
    var travel_seconds := 0.0
    var total_travel_seconds := 0.0
    var travel_minutes := 0
    for index in stands.size() - 1:
        var step := (
            WorldMath.grid_to_world(stands[index + 1])
            - WorldMath.grid_to_world(stands[index])
        )
        var leg_seconds := (
            (
                maxf(absf(step.x), absf(step.y))
                + minf(absf(step.x), absf(step.y)) * (sqrt(2.0) - 1.0)
            )
            / WorldContract.MOVE_SPEED
        )
        total_travel_seconds += leg_seconds
        travel_seconds += leg_seconds
        var whole := floori(travel_seconds / GameRules.REAL_SECONDS_PER_GAME_MINUTE)
        if whole > 0:
            travel_seconds -= whole * GameRules.REAL_SECONDS_PER_GAME_MINUTE
            travel_minutes += whole
            assert_true(session.advance_clock(whole))
        var crop_index := index + 1 - first_crop_stand
        if crop_index >= 0 and crop_index < crop_count:
            assert_eq(
                session.plant(cells[crop_index]),
                GameRules.CommandCode.CROP_PLANTED,
            )
            assert_eq(
                session.water(cells[crop_index]),
                GameRules.CommandCode.CROP_WATERED,
            )
    var day_one := session.snapshot()
    var action_minutes := (
        GameRules.ACTION_MINUTES[GameRules.FarmingAction.SEEDS]
        + GameRules.ACTION_MINUTES[GameRules.FarmingAction.WATERING_CAN]
    ) * crop_count
    var expected_travel := floori(
        total_travel_seconds / GameRules.REAL_SECONDS_PER_GAME_MINUTE
    )
    assert_eq(travel_minutes, expected_travel)
    assert_eq(
        int(day_one["time_minutes"]),
        GameRules.DAY_START_MINUTES + action_minutes + expected_travel,
    )
    assert_lte(int(day_one["time_minutes"]), GameRules.ACTION_CUTOFF_MINUTES - 120)
    _sleep_and_ack(session)  # Night 1
    # Days 2..7: maintain the crops through their remaining sunny nights.
    for _night in 6:
        for index in crop_count:
            assert_eq(session.water(cells[index]), GameRules.CommandCode.CROP_WATERED)
        _sleep_and_ack(session)
    # Day 8: mature; harvest, deposit, and settle overnight into Day 9.
    for index in crop_count:
        assert_eq(session.harvest(cells[index]), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(
        session.ship_item(&"pumpkin",
            crop_count,
            WorldContract.SHIPPING_CELL,
        ),
        GameRules.CommandCode.ITEMS_SHIPPED,
    )
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(int(session.snapshot()["day"]), SeasonFixture.AUTUMN_START + 8)

func test_passive_clock_rate_models_the_uat_reference_day() -> void:
    var passive_minutes := floori(75.0 / GameRules.REAL_SECONDS_PER_GAME_MINUTE)
    assert_eq(passive_minutes, 500)
    var modeled_bed_minutes := (
        GameRules.DAY_START_MINUTES
        + 240
        + 2 * GameRules.TRAVEL_MINUTES
        + passive_minutes
    )
    assert_eq(modeled_bed_minutes, 19 * 60 + 20)

    # HPA-1276 action poses: a successful dispatch locks out the next one for
    # the pose's 4/12 s while the passive clock keeps ticking. Stamina bounds
    # a day's successes — even at the cheapest action cost (1 stamina with
    # every tool upgrade owned) the modeled day gains at most MAX_STAMINA
    # poses of active time on top of the 75 s reference.
    var min_stamina := 0
    for action in GameRules.FarmingAction.values():
        var cost := CatalogRules.effective_action_cost(action, CatalogRules.tool_ids())
        var stamina := int(cost["stamina"])
        assert_gt(stamina, 0, "every farming action costs positive stamina")
        if stamina > 0 and (min_stamina == 0 or stamina < min_stamina):
            min_stamina = stamina
    assert_gt(min_stamina, 0, "every farming action costs positive stamina")
    var max_poses := GameRules.MAX_STAMINA / min_stamina
    assert_eq(max_poses, 20)
    var pose_seconds := float(PlayerController.ACTION_COLUMNS) / PlayerController.ACTION_FPS
    # 20 poses * 4/12 s = 6.67 s -> ~44.44 modeled minutes, conservatively 45.
    var pose_minutes := ceili(
        max_poses * pose_seconds / GameRules.REAL_SECONDS_PER_GAME_MINUTE
    )
    assert_eq(pose_minutes, 45)
    modeled_bed_minutes += pose_minutes
    assert_eq(modeled_bed_minutes, 20 * 60 + 5)
    assert_gte(modeled_bed_minutes, 18 * 60)
    assert_lte(modeled_bed_minutes, GameRules.ACTION_CUTOFF_MINUTES)

func test_balance_gate_two_hundred_gold_buys_real_throughput_by_day_nine() -> void:
    var baseline := _benchmark_session(false)
    var upgraded := _benchmark_session(true)
    assert_eq(int(baseline.snapshot()["money"]), 20000)
    assert_eq(int(upgraded.snapshot()["money"]), 0)

    _run_benchmark_route(baseline, 6)
    _run_benchmark_route(upgraded, 10)

    var baseline_result := baseline.snapshot()
    var upgraded_result := upgraded.snapshot()
    assert_eq(int(baseline_result["day"]), SeasonFixture.AUTUMN_START + 8)
    assert_eq(int(upgraded_result["day"]), SeasonFixture.AUTUMN_START + 8)
    assert_eq(baseline_result["weather"], &"sunny")
    assert_eq(upgraded_result["weather"], &"sunny")
    assert_false(baseline_result["owned_tools"].has(&"efficient_can"))
    assert_true(upgraded_result["owned_tools"].has(&"efficient_can"))

    var baseline_crops := int(baseline_result["shipped"][&"pumpkin"])
    var upgraded_crops := int(upgraded_result["shipped"][&"pumpkin"])
    var pumpkin_value := GameRules.sale_value(GameRules.CropKind.PUMPKIN)
    var baseline_shipped := baseline_crops * pumpkin_value
    var upgraded_shipped := upgraded_crops * pumpkin_value
    assert_eq(baseline_crops, 6)
    assert_eq(upgraded_crops, 10)
    assert_eq(baseline_shipped, 84000)
    assert_eq(upgraded_shipped, 140000)
    assert_eq(int(baseline_result["money"]), 104000)
    assert_eq(int(upgraded_result["money"]), 140000)

    # The pinned advantage: +4 crops / +¥56,000 shipped / +¥36,000 final money
    # after paying the ¥20,000 upgrade price.
    assert_eq(upgraded_crops - baseline_crops, 4)
    assert_eq(upgraded_shipped - baseline_shipped, 56000)
    assert_eq(int(upgraded_result["money"]) - int(baseline_result["money"]), 36000)

func test_travel_drives_between_farm_and_town_for_thirty_minutes() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var before := session.snapshot()
    assert_eq(before["location"], GameRules.MapId.FARM)

    assert_eq(
        session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.TRAVELLED,
    )
    var arrived := session.snapshot()
    assert_eq(arrived["location"], GameRules.MapId.TOWN)
    assert_eq(
        int(arrived["time_minutes"]),
        int(before["time_minutes"]) + GameRules.TRAVEL_MINUTES,
    )
    assert_eq(arrived["stamina"], before["stamina"])

    assert_eq(
        session.travel(TownContract.TRUCK_CELL, GameRules.MapId.FARM),
        GameRules.CommandCode.TRAVELLED,
    )
    var returned := session.snapshot()
    assert_eq(returned["location"], GameRules.MapId.FARM)
    assert_eq(
        int(returned["time_minutes"]),
        int(before["time_minutes"]) + 2 * GameRules.TRAVEL_MINUTES,
    )
    assert_eq(returned["stamina"], before["stamina"])

func test_travel_rejects_wrong_and_remote_targets_without_mutation() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var before := session.snapshot()
    for target: Variant in [
        null,
        Vector2i(0, 0),
        TownContract.SHOP_CELL,
        TownContract.TRUCK_CELL,
    ]:
        assert_eq(
            session.travel(target, GameRules.MapId.TOWN),
            GameRules.CommandCode.NOTHING_TO_INTERACT,
        )
        _assert_unchanged(session, before)

    assert_eq(
        session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.TRAVELLED,
    )
    var town := session.snapshot()
    for target: Variant in [null, Vector2i(0, 0), WorldContract.TRUCK_CELL]:
        assert_eq(
            session.travel(target, GameRules.MapId.FARM),
            GameRules.CommandCode.NOTHING_TO_INTERACT,
        )
        _assert_unchanged(session, town)

func test_travel_clamps_late_departures_at_the_cutoff() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    session.set("_time_minutes", GameRules.ACTION_CUTOFF_MINUTES - 15)
    assert_eq(
        session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.TRAVELLED,
    )
    assert_eq(
        int(session.snapshot()["time_minutes"]),
        GameRules.ACTION_CUTOFF_MINUTES,
    )

func test_travel_still_succeeds_at_the_cutoff() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    session.set("_time_minutes", GameRules.ACTION_CUTOFF_MINUTES)
    assert_eq(
        session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.TRAVELLED,
    )
    var snapshot := session.snapshot()
    assert_eq(snapshot["location"], GameRules.MapId.TOWN)
    assert_eq(int(snapshot["time_minutes"]), GameRules.ACTION_CUTOFF_MINUTES)

func test_travel_is_gated_by_a_pending_summary_or_month_report() -> void:
    var pending := GameSession.new(func() -> float: return 0.9)
    assert_eq(HouseFixture.sleep(pending), GameRules.CommandCode.DAY_ADVANCED)
    var pending_before := pending.snapshot()
    assert_eq(
        pending.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(pending, pending_before)

    var completed := _market_day_session_from(_market_day_state())
    _drive_to_town(completed)
    assert_eq(
        completed.visit_harvest_market(TownContract.MARKET_CELL),
        GameRules.CommandCode.MARKET_HELD,
    )
    var completed_before := completed.snapshot()
    assert_eq(
        completed.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
    )
    _assert_unchanged(completed, completed_before)

func test_travel_location_is_transient_and_resets_to_farm_on_restore() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    assert_eq(
        session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.TRAVELLED,
    )
    assert_eq(session.snapshot()["location"], GameRules.MapId.TOWN)

    var saved := session.state()
    assert_false(saved.has("location"))
    assert_eq(SessionStateValidator.state_error(saved), "")
    assert_true(session.restore_state(saved))
    assert_eq(session.snapshot()["location"], GameRules.MapId.FARM)

    var restored := GameSession.new(func() -> float: return 0.9)
    assert_true(restored.restore_state(saved))
    assert_eq(restored.snapshot()["location"], GameRules.MapId.FARM)

func test_travel_to_town_makes_farm_cells_ineligible() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _assert_preview(
        session,
        FARM_CELL,
        GameRules.CommandCode.SOIL_TILLED,
        GameRules.FarmingAction.HOE,
        null,
    )
    assert_eq(
        session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.TRAVELLED,
    )

    var before := session.snapshot()
    _assert_preview(session, FARM_CELL, GameRules.CommandCode.NOT_FARM_CELL, null, null)
    assert_eq(
        session.apply_target_action(FARM_CELL),
        GameRules.CommandCode.NOT_FARM_CELL,
    )
    for command in [session.hoe, session.plant, session.water, session.harvest]:
        assert_eq(command.call(FARM_CELL), GameRules.CommandCode.NOT_FARM_CELL)
    _assert_unchanged(session, before)

## HPA-957 story beats: the session records due beats with the day they
## played, holds one scene waiting, and saves the story and read marker.

func _two_mature_turnips(session: GameSession) -> void:
    _plant_turnip(session, FARM_CELL)
    _plant_turnip(session, SECOND_FARM_CELL)
    for _night in GameRules.growth_nights(GameRules.CropKind.TURNIP):
        assert_eq(session.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
        assert_eq(session.water(SECOND_FARM_CELL), GameRules.CommandCode.CROP_WATERED)
        assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
        assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

func test_the_house_door_plays_s1_at_18_00_and_leaving_plays_nothing() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    session.set("_time_minutes", 17 * 60 + 59)
    assert_eq(session.use_door(WorldContract.HOUSE_DOOR_CELL), GameRules.CommandCode.DOOR_USED)
    assert_eq(session.state()["story"], {}, "17:59 is too early for S1")

    # Advance the clock indoors to 18:00, then leave. S1 is still unplayed
    # here, so a faulty exit trigger would record it and fail this check.
    session.set("_time_minutes", 18 * 60)
    var indoors := session.state()
    assert_eq(session.use_door(HouseContract.DOOR_CELL), GameRules.CommandCode.DOOR_USED)
    assert_eq(session.state()["story"], {}, "leaving the house never plays a chat")
    assert_eq(session.state()["messages_read"], indoors["messages_read"])

    # Entering after 18:00 plays S1 with day 1.
    assert_eq(session.use_door(WorldContract.HOUSE_DOOR_CELL), GameRules.CommandCode.DOOR_USED)
    assert_eq(session.state()["story"], {&"s1_chat": 1})
    assert_eq(session.snapshot()["pending_scene"], &"", "a chat is never a scene")

func test_sleeping_on_day_one_records_s1_on_the_day_he_lay_down() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.state()["story"], {&"s1_chat": 1}, "bedtime counts as that evening")
    assert_eq(session.snapshot()["pending_scene"], &"")

func test_the_first_turnip_harvest_sets_the_scene_and_later_harvests_do_not() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _two_mature_turnips(session)
    assert_eq(session.state()["story"], {&"s1_chat": 1})
    assert_eq(session.harvest(FARM_CELL), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(session.state()["story"], {&"s1_chat": 1, &"s2_harvest": 4})
    assert_eq(session.snapshot()["pending_scene"], &"s2_harvest")

    # A second Turnip harvest cannot fire S2 again. Acknowledge the first
    # scene first, so the one-waiting-scene guard cannot mask a replay here.
    assert_eq(session.acknowledge_scene(), GameRules.CommandCode.SCENE_ACKNOWLEDGED)
    var after_first := session.state()
    assert_eq(session.harvest(SECOND_FARM_CELL), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(session.state()["story"], after_first["story"], "S2 stays recorded at its first harvest")
    assert_eq(session.snapshot()["pending_scene"], &"", "no new scene appears")

    # Neither does a Potato.
    var potato := GameSession.new(func() -> float: return 0.9)
    var seeded := potato.state()
    BagFixture.seeds(seeded, {&"potato": 1})
    seeded["seed_slots"] = [&"potato_seeds", &"", &"", &"", &"", &"", &"", &""]
    seeded["picked_slot"] = 0
    assert_eq(SessionStateValidator.state_error(seeded), "")
    assert_true(potato.restore_state(seeded))
    assert_eq(potato.pick_slot(0), GameRules.CommandCode.SLOT_UNCHANGED)
    _plant_turnip(potato)
    for _night in GameRules.growth_nights(GameRules.CropKind.POTATO):
        assert_eq(potato.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
        assert_eq(HouseFixture.sleep(potato), GameRules.CommandCode.DAY_ADVANCED)
        assert_eq(potato.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(potato.harvest(FARM_CELL), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(potato.state()["story"], {&"s1_chat": 1})
    assert_eq(potato.snapshot()["pending_scene"], &"")

func test_refused_harvest_door_and_sleep_change_no_story() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    session.set("_time_minutes", 21 * 60)
    var before := session.state()
    assert_eq(session.harvest(FARM_CELL), GameRules.CommandCode.NO_CROP)
    assert_eq(session.sleep(FARM_CELL), GameRules.CommandCode.NOT_AT_BED)
    assert_eq(session.use_door(FARM_CELL), GameRules.CommandCode.NOT_AT_DOOR)
    var after := session.state()
    assert_eq(after["story"], before["story"])
    assert_eq(after["messages_read"], before["messages_read"])
    assert_eq(session.snapshot()["pending_scene"], &"")

func test_a_waiting_scene_refuses_nothing() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _two_mature_turnips(session)
    assert_eq(session.harvest(FARM_CELL), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(session.snapshot()["pending_scene"], &"s2_harvest")

    _drive_to_town(session)
    assert_eq(session.snapshot()["location"], GameRules.MapId.TOWN)
    _drive_home(session)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(int(session.snapshot()["day"]), 5)

func test_acknowledge_scene_clears_once_and_changes_no_state() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _two_mature_turnips(session)
    assert_eq(session.harvest(FARM_CELL), GameRules.CommandCode.CROP_HARVESTED)
    var waiting := session.state()
    assert_eq(session.acknowledge_scene(), GameRules.CommandCode.SCENE_ACKNOWLEDGED)
    assert_eq(session.snapshot()["pending_scene"], &"")
    assert_eq(session.state(), waiting, "the scene counted as played at its harvest")
    assert_eq(session.acknowledge_scene(), GameRules.CommandCode.NO_SCENE)
    assert_eq(session.state(), waiting)

func test_s2_chat_arrives_from_21_00_at_the_door_or_at_bedtime() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _grow_and_harvest_turnip(session)
    assert_eq(session.state()["story"], {&"s1_chat": 1, &"s2_harvest": 4})

    # 20:59 at the door is still too early.
    session.set("_time_minutes", 21 * 60 - 1)
    assert_eq(session.use_door(WorldContract.HOUSE_DOOR_CELL), GameRules.CommandCode.DOOR_USED)
    assert_false(session.state()["story"].has(&"s2_chat"))
    assert_eq(session.use_door(HouseContract.DOOR_CELL), GameRules.CommandCode.DOOR_USED)

    # 21:00 at the door arrives, dated today.
    session.set("_time_minutes", 21 * 60)
    assert_eq(session.use_door(WorldContract.HOUSE_DOOR_CELL), GameRules.CommandCode.DOOR_USED)
    assert_eq(session.state()["story"][&"s2_chat"], 4)

func test_s2_chat_never_arrives_before_the_harvest() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _mature_turnip(session)
    # 21:00 with the ripe Turnip still standing: no harvest, no chat.
    session.set("_time_minutes", 21 * 60)
    assert_eq(session.use_door(WorldContract.HOUSE_DOOR_CELL), GameRules.CommandCode.DOOR_USED)
    assert_eq(session.state()["story"], {&"s1_chat": 1})
    assert_eq(session.snapshot()["pending_scene"], &"")

    # At bedtime the un-arrived chat is dated that evening, after the harvest.
    assert_eq(session.use_door(HouseContract.DOOR_CELL), GameRules.CommandCode.DOOR_USED)
    assert_eq(session.harvest(FARM_CELL), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.state()["story"], {&"s1_chat": 1, &"s2_harvest": 4, &"s2_chat": 4})

func test_after_a_market_night_s2_chat_arrives_the_next_evening() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    seeded["day"] = MARKET_DAY
    seeded["weather_history"] = []
    for _day in MARKET_DAY:
        seeded["weather_history"].append(&"sunny")
    seeded["farm"][0] = {
        "cell": WorldContract.farm_cells()[0],
        "tilled": true,
        "crop": {
            "kind": &"turnip",
            "growth": GameRules.growth_nights(GameRules.CropKind.TURNIP),
            "dry_nights": 0,
            "watered_today": true,
        },
    }
    assert_eq(SessionStateValidator.state_error(seeded), "")
    assert_true(session.restore_state(seeded))

    assert_eq(
        session.harvest(WorldContract.farm_cells()[0]),
        GameRules.CommandCode.CROP_HARVESTED,
    )
    assert_eq(session.state()["story"], {&"s2_harvest": MARKET_DAY})
    _drive_to_town(session)
    assert_eq(
        session.visit_harvest_market(TownContract.MARKET_CELL),
        GameRules.CommandCode.MARKET_HELD,
    )
    assert_false(session.state()["story"].has(&"s2_chat"), "the market night plays no chat")

    # The next evening the chat arrives.
    session.set("_time_minutes", 21 * 60)
    assert_eq(session.use_door(WorldContract.HOUSE_DOOR_CELL), GameRules.CommandCode.DOOR_USED)
    assert_eq(session.state()["story"][&"s2_chat"], MARKET_DAY + 1)

func test_read_messages_sets_the_marker_and_a_later_chat_counts_again() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    assert_eq(StoryRules.unread_count(session.snapshot()), 0)
    _sleep_and_ack(session)
    assert_eq(StoryRules.unread_count(session.snapshot()), 1)
    assert_eq(session.read_messages(), GameRules.CommandCode.MESSAGES_READ)
    assert_eq(int(session.state()["messages_read"]), 1)
    assert_eq(StoryRules.unread_count(session.snapshot()), 0)

    # The first Turnip's chat arrives that evening and counts again.
    _grow_and_harvest_turnip(session, SECOND_FARM_CELL)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(StoryRules.unread_count(session.snapshot()), 1)
    assert_eq(session.read_messages(), GameRules.CommandCode.MESSAGES_READ)
    assert_eq(int(session.state()["messages_read"]), 2)
    assert_eq(StoryRules.unread_count(session.snapshot()), 0)

func test_a_saved_story_comes_back_as_stringnames_with_the_scene_cleared() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _grow_and_harvest_turnip(session)
    assert_eq(session.read_messages(), GameRules.CommandCode.MESSAGES_READ)
    var original := session.state()
    var decoded := SaveFileCodec.decode(SaveFileCodec.encode(original))
    assert_true(decoded["ok"])
    assert_eq(SessionStateValidator.state_error(decoded["state"]), "")
    var restored := GameSession.new(func() -> float: return 0.9)
    assert_true(restored.restore_state(decoded["state"]))
    assert_eq(restored.state(), original)
    var story: Dictionary = restored.state()["story"]
    assert_true(story.keys()[0] is StringName, "beat ids come back as StringNames")
    assert_true(story.values()[0] is int, "days come back as ints")
    assert_true(restored.state()["messages_read"] is int)
    assert_eq(restored.snapshot()["pending_scene"], &"", "pending_scene is never saved")

func test_seed_slot_auto_fill_across_buy_parcel_and_warehouse() -> void:
    # Fill 7 of 8 slots on spring day 1, then test empty -> waiting -> run-out across sources.
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    seeded["money"] = 200000
    seeded["bag"] = {
        &"turnip_seeds": 1, &"potato_seeds": 1, &"strawberry_seeds": 1,
        &"tomato_seeds": 1, &"corn_seeds": 1, &"eggplant_seeds": 1, &"melon_seeds": 1,
    }
    seeded["seed_slots"] = [
        &"turnip_seeds", &"potato_seeds", &"strawberry_seeds", &"tomato_seeds",
        &"corn_seeds", &"eggplant_seeds", &"melon_seeds", &"",
    ]
    seeded["warehouse"] = {&"sweet_potato_seeds": 1, &"daikon_seeds": 1}
    assert_true(session.restore_state(seeded))
    # Restoring fills nothing even with held seeds unslotted (none here; verify separately below).
    assert_eq(session.snapshot()["seed_slots"][7], &"")

    # Taking from warehouse fills the first empty slot (index 7).
    assert_eq(session.take_from_warehouse(&"sweet_potato_seeds", 1), GameRules.CommandCode.ITEMS_TAKEN)
    assert_eq(session.snapshot()["seed_slots"][7], &"sweet_potato_seeds")

    # All 8 slots now hold seeds: buying or delivering waits in the Bag.
    assert_eq(session.order_online(&"komatsuna_seeds", 1), GameRules.CommandCode.ORDER_PLACED)
    _sleep_and_ack(session)
    assert_eq(ItemRules.count_in(session.snapshot()["bag"], &"komatsuna_seeds"), 1)
    assert_eq(SeedSlots.index_of(session.snapshot()["seed_slots"], &"komatsuna_seeds"), -1)

    # Same for warehouse take when all 8 hold seeds.
    assert_eq(session.take_from_warehouse(&"daikon_seeds", 1), GameRules.CommandCode.ITEMS_TAKEN)
    assert_eq(SeedSlots.index_of(session.snapshot()["seed_slots"], &"daikon_seeds"), -1)

    # Taking out a seed leaves it out until more enters the Bag.
    assert_eq(session.assign_slot(&"turnip_seeds", 0), GameRules.CommandCode.SLOT_ASSIGNED)
    assert_eq(session.snapshot()["seed_slots"][0], &"")
    assert_eq(SeedSlots.index_of(session.snapshot()["seed_slots"], &"turnip_seeds"), -1)

    # Buying Turnip seeds puts it back into the empty slot 0.
    _drive_to_town(session)
    assert_eq(session.buy_seeds(GameRules.CropKind.TURNIP, 1, TownContract.SHOP_CELL), GameRules.CommandCode.SEEDS_PURCHASED)
    assert_eq(session.snapshot()["seed_slots"][0], &"turnip_seeds")

func test_autumn_used_up_slots_refill_and_replace_in_order() -> void:
    var session := SeasonFixture.session_on(SeasonFixture.AUTUMN_START)
    var seeded := session.state()
    seeded["money"] = 100000
    seeded["bag"] = {}
    seeded["warehouse"] = {&"sweet_potato_seeds": 2, &"turnip": 1, &"low_table": 1}
    seeded["seed_slots"] = [
        &"turnip_seeds", &"potato_seeds", &"strawberry_seeds", &"tomato_seeds",
        &"corn_seeds", &"eggplant_seeds", &"melon_seeds", &"komatsuna_seeds",
    ]
    seeded["picked_slot"] = 7
    assert_eq(SessionStateValidator.state_error(seeded), "")
    assert_true(session.restore_state(seeded))

    # Non-seeds from warehouse fill nothing.
    assert_eq(session.take_from_warehouse(&"turnip", 1), GameRules.CommandCode.ITEMS_TAKEN)
    assert_eq(session.take_from_warehouse(&"low_table", 1), GameRules.CommandCode.ITEMS_TAKEN)
    assert_eq(session.snapshot()["seed_slots"], seeded["seed_slots"])

    # Bought Pumpkin takes first run-out slot (index 0).
    _drive_to_town(session)
    assert_eq(session.buy_seeds(GameRules.CropKind.PUMPKIN, 1, TownContract.SHOP_CELL), GameRules.CommandCode.SEEDS_PURCHASED)
    assert_eq(session.snapshot()["seed_slots"][0], &"pumpkin_seeds")
    _drive_home(session)

    # Sweet potato from warehouse takes next run-out slot (index 1).
    assert_eq(session.take_from_warehouse(&"sweet_potato_seeds", 1), GameRules.CommandCode.ITEMS_TAKEN)
    assert_eq(session.snapshot()["seed_slots"][1], &"sweet_potato_seeds")

    # Komatsuna parcel refills slot 8 (index 7) which it already holds, and no other slot moves.
    var before_parcel: Array = session.snapshot()["seed_slots"].duplicate()
    assert_eq(session.order_online(&"komatsuna_seeds", 1), GameRules.CommandCode.ORDER_PLACED)
    _sleep_and_ack(session)
    assert_eq(session.snapshot()["seed_slots"], before_parcel)
    assert_eq(session.snapshot()["selected_seed"], &"komatsuna")

    # With Daikon in place of Komatsuna, a Komatsuna parcel takes first run-out slot (index 0).
    var parcel_session := SeasonFixture.session_on(SeasonFixture.AUTUMN_START)
    var alt := parcel_session.state()
    alt["money"] = 100000
    alt["bag"] = {}
    alt["seed_slots"] = [
        &"turnip_seeds", &"potato_seeds", &"strawberry_seeds", &"tomato_seeds",
        &"corn_seeds", &"eggplant_seeds", &"melon_seeds", &"daikon_seeds",
    ]
    assert_true(parcel_session.restore_state(alt))
    var expected_after: Array = alt["seed_slots"].duplicate()
    expected_after[0] = &"komatsuna_seeds"
    assert_eq(parcel_session.order_online(&"komatsuna_seeds", 1), GameRules.CommandCode.ORDER_PLACED)
    _sleep_and_ack(parcel_session)
    assert_eq(parcel_session.snapshot()["seed_slots"], expected_after)

func test_restore_and_warehouse_only_parcel_do_not_auto_fill() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    # Full 40-stack bag of wood so the overnight parcel goes wholly to the warehouse.
    seeded["bag"] = {&"wood": ItemRules.STACK_SIZE * ItemRules.BAG_STACKS}
    seeded["seed_slots"] = [&"turnip_seeds", &"", &"", &"", &"", &"", &"", &""]
    seeded["money"] = 100000
    seeded["parcel"] = {&"komatsuna_seeds": 2}
    # Verify restore itself fills nothing even if bag holds an unslotted seed.
    var unslotted := GameSession.new(func() -> float: return 0.9)
    var u_state := unslotted.state()
    u_state["bag"][&"potato_seeds"] = 2
    assert_true(unslotted.restore_state(u_state))
    assert_eq(unslotted.snapshot()["seed_slots"][1], &"")

    assert_true(session.restore_state(seeded))
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.snapshot()["pending_morning_summary"]["delivered"], [
        {"item": &"komatsuna_seeds", "quantity": 2, "warehoused": 2},
    ])
    assert_eq(session.snapshot()["seed_slots"][1], &"")

func test_slot_commands_return_codes_and_empty_or_invalid_picks() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    seeded["bag"] = {&"turnip_seeds": 2, &"tomato_seeds": 1, &"turnip": 1}
    seeded["seed_slots"] = [&"turnip_seeds", &"potato_seeds", &"tomato_seeds", &"", &"", &"", &"", &""]
    seeded["picked_slot"] = 0
    assert_true(session.restore_state(seeded))

    var before := session.snapshot()
    assert_eq(session.pick_slot(0), GameRules.CommandCode.SLOT_UNCHANGED, "already picked")
    assert_eq(session.pick_slot(1), GameRules.CommandCode.SLOT_UNCHANGED, "run out")
    assert_eq(session.pick_slot(3), GameRules.CommandCode.SLOT_UNCHANGED, "empty")
    assert_eq(session.pick_slot(-1), GameRules.CommandCode.SLOT_UNCHANGED, "out of range")
    assert_eq(session.pick_slot(8), GameRules.CommandCode.SLOT_UNCHANGED, "out of range")
    assert_eq(session.assign_slot(&"turnip", 4), GameRules.CommandCode.SLOT_UNCHANGED, "crop, not seed")
    assert_eq(session.assign_slot(&"potato_seeds", 4), GameRules.CommandCode.SLOT_UNCHANGED, "unheld seed")
    assert_eq(session.assign_slot(&"turnip_seeds", 8), GameRules.CommandCode.SLOT_UNCHANGED, "bad slot")
    _assert_unchanged(session, before)

    # Out-of-season seed can be picked, and planting it refuses with OUT_OF_SEASON.
    assert_eq(session.hoe(FARM_CELL), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.pick_slot(2), GameRules.CommandCode.SEED_SELECTED)
    assert_eq(session.snapshot()["selected_seed"], &"tomato")
    assert_eq(session.plant(FARM_CELL), GameRules.CommandCode.OUT_OF_SEASON)

    # Taking out the picked slot keeps picked_slot at 2, selected_seed &"", preview crop null.
    assert_eq(session.assign_slot(&"tomato_seeds", 2), GameRules.CommandCode.SLOT_ASSIGNED)
    assert_eq(session.snapshot()["picked_slot"], 2)
    assert_eq(session.snapshot()["selected_seed"], &"")
    assert_null(session.preview_target_action(FARM_CELL)["crop"])
    assert_eq(session.plant(FARM_CELL), GameRules.CommandCode.NO_SELECTED_SEEDS)

    # Run-out picked slot refuses planting with NO_SELECTED_SEEDS.
    var ro := session.state()
    ro["picked_slot"] = 1
    assert_true(session.restore_state(ro))
    assert_eq(session.plant(FARM_CELL), GameRules.CommandCode.NO_SELECTED_SEEDS)
