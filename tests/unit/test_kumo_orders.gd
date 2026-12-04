extends GutTest
## HPA-1337: Kumo Mart phone orders through GameSession.order_online() and
## the overnight parcel delivery inside sleep().

func _session_with(fields: Dictionary) -> GameSession:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    for key in fields:
        seeded[key] = fields[key]
    assert_eq(SessionStateValidator.state_error(seeded), "")
    assert_true(session.restore_state(seeded))
    return session

func _sleep_and_wake(session: GameSession) -> void:
    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

func _day14_session() -> GameSession:
    var session := _session_with({"money": 1000})
    while int(session.snapshot()["day"]) < GameRules.MAX_DAY:
        _sleep_and_wake(session)
    return session

func test_order_pays_price_and_one_fee_per_parcel_without_using_the_clock() -> void:
    var session := _session_with({"money": 400})
    var before := session.snapshot()

    assert_eq(session.order_online(&"harvest_basket", 1), GameRules.CommandCode.ORDER_PLACED)
    var after_first := session.snapshot()
    assert_eq(after_first["money"], 400 - 120 - CatalogRules.DELIVERY_FEE)
    assert_eq(after_first["parcel"], {&"harvest_basket": 1})
    assert_eq(after_first["time_minutes"], before["time_minutes"])
    assert_eq(after_first["stamina"], before["stamina"])
    assert_eq(after_first["owned_tools"], [])

    assert_eq(session.order_online(&"light_hoe", 1), GameRules.CommandCode.ORDER_PLACED)
    var after_second := session.snapshot()
    assert_eq(after_second["money"], 270 - 180)
    assert_eq(after_second["parcel"].keys(), [&"light_hoe", &"harvest_basket"])
    assert_eq(after_second["time_minutes"], before["time_minutes"])
    assert_eq(CatalogRules.parcel_paid(after_second["parcel"]), 310)

func test_orders_work_on_the_farm_in_town_and_after_the_cutoff() -> void:
    var late := _session_with({"money": 400, "time_minutes": GameRules.ACTION_CUTOFF_MINUTES})
    assert_eq(late.order_online(&"harvest_basket", 1), GameRules.CommandCode.ORDER_PLACED)
    assert_eq(late.snapshot()["time_minutes"], GameRules.ACTION_CUTOFF_MINUTES)

    var town := _session_with({"money": 400})
    assert_eq(town.travel(WorldContract.TRUCK_CELL), GameRules.CommandCode.TRAVELLED)
    assert_eq(town.snapshot()["location"], GameRules.MapId.TOWN)
    assert_eq(town.order_online(&"light_hoe", 1), GameRules.CommandCode.ORDER_PLACED)

func test_the_delivery_fee_counts_toward_funds_on_an_empty_parcel() -> void:
    var short := _session_with({"money": 185})
    var before := short.snapshot()
    assert_eq(short.order_online(&"light_hoe", 1), GameRules.CommandCode.INSUFFICIENT_FUNDS)
    assert_eq(short.snapshot(), before)

    var exact := _session_with({"money": 190})
    assert_eq(exact.order_online(&"light_hoe", 1), GameRules.CommandCode.ORDER_PLACED)
    assert_eq(exact.snapshot()["money"], 0)

    # With a parcel already started, only the price is needed.
    var started := _session_with({"money": 310})
    assert_eq(started.order_online(&"harvest_basket", 1), GameRules.CommandCode.ORDER_PLACED)
    assert_eq(started.snapshot()["money"], 180)
    assert_eq(started.order_online(&"light_hoe", 1), GameRules.CommandCode.ORDER_PLACED)
    assert_eq(started.snapshot()["money"], 0)

func test_a_tool_is_ordered_once_and_never_when_owned() -> void:
    var session := _session_with({"money": 1000})
    assert_eq(session.order_online(&"light_hoe", 2), GameRules.CommandCode.INVALID_QUANTITY)
    assert_eq(session.order_online(&"light_hoe", 0), GameRules.CommandCode.INVALID_QUANTITY)
    assert_eq(session.order_online(&"light_hoe", 1), GameRules.CommandCode.ORDER_PLACED)
    var ordered := session.snapshot()
    assert_eq(session.order_online(&"light_hoe", 1), GameRules.CommandCode.TOOL_ALREADY_OWNED)
    assert_eq(session.snapshot(), ordered)

    var owner := _session_with({"money": 1000, "owned_tools": [&"light_hoe"]})
    var owner_before := owner.snapshot()
    assert_eq(owner.order_online(&"light_hoe", 1), GameRules.CommandCode.TOOL_ALREADY_OWNED)
    assert_eq(owner.snapshot(), owner_before)

func test_kumo_mart_refuses_what_it_does_not_sell() -> void:
    var session := _session_with({"money": 1000})
    var before := session.snapshot()
    for item_id in [&"efficient_can", &"turnip_seeds", &"no_such_item"]:
        assert_eq(session.order_online(item_id, 1), GameRules.CommandCode.NOT_SOLD_HERE)
    assert_eq(session.snapshot(), before)

    # And the town counter refuses Kumo Mart tools.
    assert_eq(session.travel(WorldContract.TRUCK_CELL), GameRules.CommandCode.TRAVELLED)
    var in_town := session.snapshot()
    assert_eq(
        session.buy_tool(&"light_hoe", TownContract.SHOP_CELL),
        GameRules.CommandCode.NOT_SOLD_HERE,
    )
    assert_eq(session.snapshot(), in_town)

func test_orders_are_closed_on_day_14() -> void:
    var session := _day14_session()
    var before := session.snapshot()
    assert_eq(before["day"], GameRules.MAX_DAY)
    assert_eq(session.order_online(&"light_hoe", 1), GameRules.CommandCode.ORDERS_CLOSED)
    assert_eq(session.snapshot(), before)

func test_a_pending_morning_blocks_orders() -> void:
    var session := _session_with({"money": 1000})
    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    var before := session.snapshot()
    assert_eq(session.order_online(&"light_hoe", 1), GameRules.CommandCode.DAY_SUMMARY_PENDING)
    assert_eq(session.snapshot(), before)

func test_sleep_delivers_the_parcel_and_tools_work_the_next_morning() -> void:
    var session := _session_with({"money": 1000})
    assert_eq(session.order_online(&"light_hoe", 1), GameRules.CommandCode.ORDER_PLACED)
    assert_eq(session.order_online(&"harvest_basket", 1), GameRules.CommandCode.ORDER_PLACED)
    var money_after_orders := int(session.snapshot()["money"])

    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    var morning := session.snapshot()
    assert_eq(morning["parcel"], {})
    assert_eq(morning["owned_tools"], [&"light_hoe", &"harvest_basket"])
    assert_eq(morning["money"], money_after_orders)
    var summary: Dictionary = morning["pending_morning_summary"]
    assert_eq(summary["delivered"], [
        {"item": &"light_hoe", "quantity": 1, "warehoused": 0},
        {"item": &"harvest_basket", "quantity": 1, "warehoused": 0},
    ])
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

    # Till costs 2 stamina, harvest 10 minutes.
    var cell := WorldContract.farm_cells()[0]
    var before_till := session.snapshot()
    assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(int(session.snapshot()["stamina"]), int(before_till["stamina"]) - 2)
    assert_eq(session._cost_for(GameRules.FarmingAction.HANDS), {"minutes": 10, "stamina": 1})
    assert_eq(session.preview_target_action(cell)["action"], GameRules.FarmingAction.SEEDS)

func test_mornings_without_a_parcel_deliver_nothing() -> void:
    var session := _session_with({"money": 1000})
    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.snapshot()["pending_morning_summary"]["delivered"], [])

func test_the_last_parcel_arrives_on_day_14() -> void:
    var session := _session_with({"money": 1000})
    while int(session.snapshot()["day"]) < GameRules.MAX_DAY - 1:
        _sleep_and_wake(session)
    assert_eq(session.order_online(&"harvest_basket", 1), GameRules.CommandCode.ORDER_PLACED)
    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    var final_morning := session.snapshot()
    assert_eq(final_morning["day"], GameRules.MAX_DAY)
    assert_eq(final_morning["owned_tools"], [&"harvest_basket"])
    assert_eq(final_morning["parcel"], {})
    assert_eq(SessionStateValidator.state_error(session.state()), "")

func test_a_parcel_and_its_delivery_round_trip_through_the_save_codec() -> void:
    var session := _session_with({"money": 1000})
    assert_eq(session.order_online(&"harvest_basket", 1), GameRules.CommandCode.ORDER_PLACED)
    var ordered := session.state()
    var decoded := SaveFileCodec.decode(SaveFileCodec.encode(ordered))
    assert_true(decoded["ok"])
    assert_eq(SessionStateValidator.state_error(decoded["state"]), "")
    var restored := GameSession.new(func() -> float: return 0.9)
    assert_true(restored.restore_state(decoded["state"]))
    assert_eq(restored.state(), ordered)
    assert_true(restored.state()["parcel"].keys()[0] is StringName)

    assert_eq(restored.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    var delivered := restored.state()
    var decoded_morning := SaveFileCodec.decode(SaveFileCodec.encode(delivered))
    assert_true(decoded_morning["ok"])
    assert_eq(SessionStateValidator.state_error(decoded_morning["state"]), "")
    var morning := GameSession.new(func() -> float: return 0.9)
    assert_true(morning.restore_state(decoded_morning["state"]))
    assert_eq(morning.state(), delivered)
    assert_true(morning.state()["owned_tools"][0] is StringName)
    assert_true(
        morning.state()["pending_morning_summary"]["delivered"][0]["item"] is StringName
    )

## HPA-1339: the specialty seeds are Kumo Mart only, and the town counter
## refuses them.
func test_specialty_seeds_are_sold_online_and_refused_in_town() -> void:
    var session := _session_with({"money": 400})
    assert_eq(session.order_online(&"melon_seeds", 2), GameRules.CommandCode.ORDER_PLACED)
    assert_eq(session.snapshot()["money"], 400 - 2 * 110 - CatalogRules.DELIVERY_FEE)
    assert_eq(session.order_online(&"melon_seeds", 1), GameRules.CommandCode.ORDER_PLACED,
        "seeds can be added to the same parcel again")
    assert_eq(session.snapshot()["parcel"], {&"melon_seeds": 3})

    assert_eq(session.travel(WorldContract.TRUCK_CELL), GameRules.CommandCode.TRAVELLED)
    var in_town := session.snapshot()
    for kind in [GameRules.CropKind.KOMATSUNA, GameRules.CropKind.EGGPLANT, GameRules.CropKind.MELON]:
        assert_eq(
            session.buy_seeds(kind, 1, TownContract.SHOP_CELL),
            GameRules.CommandCode.NOT_SOLD_HERE,
        )
    assert_eq(session.snapshot(), in_town)

## Acceptance: order Komatsuna on Day N, it is in the Bag on N+1, ready two
## nights later, and the bin pays its sale value the morning after shipping.
func test_komatsuna_ordered_today_is_planted_tomorrow_and_ships_for_its_sale_value() -> void:
    var session := _session_with({"money": 400})
    assert_eq(session.order_online(&"komatsuna_seeds", 1), GameRules.CommandCode.ORDER_PLACED)
    assert_eq(session.snapshot()["seeds"][&"komatsuna"], 0, "nothing arrives before bed")

    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    var morning := session.snapshot()
    assert_eq(morning["day"], 2)
    assert_eq(morning["seeds"][&"komatsuna"], 1)
    assert_eq(morning["pending_morning_summary"]["delivered"], [
        {"item": &"komatsuna_seeds", "quantity": 1, "warehoused": 0},
    ])
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

    var cell := WorldContract.farm_cells()[0]
    assert_eq(session.select_seed(GameRules.CropKind.KOMATSUNA), GameRules.CommandCode.SEED_SELECTED)
    assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_wake(session)  # Day 3
    assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
    _sleep_and_wake(session)  # Day 4, two nights after planting

    var money_before := int(session.snapshot()["money"])
    assert_eq(session.harvest(cell), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(
        session.deposit_crop(GameRules.CropKind.KOMATSUNA, 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.CROP_DEPOSITED,
    )
    _sleep_and_wake(session)  # Day 5
    var paid := session.snapshot()
    assert_eq(int(paid["money"]), money_before + 26)
    assert_eq(paid["shipped"][&"komatsuna"], 1)

func _melon_planted_after_ordering_on(order_day: int) -> GameSession:
    var session := _session_with({"money": 400})
    while int(session.snapshot()["day"]) < order_day:
        _sleep_and_wake(session)
    assert_eq(
        CatalogRules.too_late_to_harvest(&"melon_seeds", order_day),
        order_day > 4,
    )
    assert_eq(
        session.order_online(&"melon_seeds", 1),
        GameRules.CommandCode.ORDER_PLACED,
        "the too-late flag warns but never blocks the order",
    )
    _sleep_and_wake(session)
    var cell := WorldContract.farm_cells()[0]
    assert_eq(session.select_seed(GameRules.CropKind.MELON), GameRules.CommandCode.SEED_SELECTED)
    assert_eq(session.hoe(cell), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(cell), GameRules.CommandCode.CROP_PLANTED)
    while int(session.snapshot()["day"]) < GameRules.MAX_DAY:
        assert_eq(session.water(cell), GameRules.CommandCode.CROP_WATERED)
        _sleep_and_wake(session)
    return session

func test_melon_ordered_by_day_four_is_ready_for_the_day_14_market() -> void:
    var session := _melon_planted_after_ordering_on(4)
    assert_eq(session.snapshot()["day"], GameRules.MAX_DAY)
    assert_eq(
        session.harvest(WorldContract.farm_cells()[0]),
        GameRules.CommandCode.CROP_HARVESTED,
    )
    assert_eq(session.snapshot()["harvested"][&"melon"], 1)

func test_melon_ordered_on_day_five_still_orders_but_misses_the_market() -> void:
    var session := _melon_planted_after_ordering_on(5)
    assert_eq(session.snapshot()["day"], GameRules.MAX_DAY)
    assert_ne(
        session.harvest(WorldContract.farm_cells()[0]),
        GameRules.CommandCode.CROP_HARVESTED,
    )
    assert_eq(session.snapshot()["harvested"][&"melon"], 0)

## HPA-1339 adds crop keys without a schema bump: a schema-6 save whose
## shipment maps hold only the three town crops decodes, then fails
## validation, so Continue stays disabled.
func test_a_three_crop_save_is_rejected() -> void:
    var state := GameSession.new(func() -> float: return 0.9).state()
    for field in ["pending_shipment", "shipped"]:
        var counts: Dictionary = state[field]
        for key in [&"komatsuna", &"eggplant", &"melon"]:
            counts.erase(key)
    assert_ne(SessionStateValidator.state_error(state), "")
    var decoded := SaveFileCodec.decode(SaveFileCodec.encode(state))
    assert_true(decoded["ok"], "the codec carries the schema-6 fixture")
    assert_ne(SessionStateValidator.state_error(decoded["state"]), "")
    assert_false(GameSession.new(func() -> float: return 0.9).restore_state(state))
