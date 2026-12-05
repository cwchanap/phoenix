extends GutTest
## HPA-1270: the 40-stack bag, the 100-stack warehouse, sending from the
## phone anywhere, taking out only at home, and the parcel overflow.

const FARM_CELL := WorldContract.FARM_PATCH.position
const FULL_BAG_POTATOES := ItemRules.STACK_SIZE * (ItemRules.BAG_STACKS - 1)

func _session_with(fields: Dictionary) -> GameSession:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    for key in fields:
        seeded[key] = fields[key]
    assert_eq(SessionStateValidator.state_error(seeded), "")
    assert_true(session.restore_state(seeded))
    return session

func _restore_with(session: GameSession, fields: Dictionary) -> void:
    var state := session.state()
    for key in fields:
        state[key] = fields[key]
    assert_eq(SessionStateValidator.state_error(state), "")
    assert_true(session.restore_state(state))

func _sleep_and_wake(session: GameSession) -> void:
    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

func _mature_turnip(session: GameSession) -> void:
    assert_eq(session.hoe(FARM_CELL), GameRules.CommandCode.SOIL_TILLED)
    assert_eq(session.plant(FARM_CELL), GameRules.CommandCode.CROP_PLANTED)
    for _night in GameRules.growth_nights(GameRules.CropKind.TURNIP):
        assert_eq(session.water(FARM_CELL), GameRules.CommandCode.CROP_WATERED)
        _sleep_and_wake(session)

func test_a_new_run_starts_with_three_turnip_seeds_and_an_empty_warehouse() -> void:
    var snapshot := GameSession.new().snapshot()
    assert_eq(snapshot["bag"], {&"turnip_seeds": 3})
    assert_eq(snapshot["warehouse"], {})
    assert_eq(snapshot["seeds"][&"turnip"], 3, "the seed view derives from the bag")
    assert_eq(snapshot["harvested"][&"turnip"], 0)

func test_harvest_into_a_full_bag_is_refused_and_loses_nothing() -> void:
    var session := GameSession.new(func() -> float: return 0.9)
    _mature_turnip(session)
    # Turnip seeds (1 stack) + 38 potato stacks + a full turnip stack = 40.
    _restore_with(session, {"bag": {
        &"turnip_seeds": 2,
        &"turnip": ItemRules.STACK_SIZE,
        &"potato": ItemRules.STACK_SIZE * 38,
    }})
    var before := session.snapshot()
    assert_eq(session.preview_target_action(FARM_CELL)["code"], GameRules.CommandCode.BAG_FULL)
    assert_eq(session.harvest(FARM_CELL), GameRules.CommandCode.BAG_FULL)
    assert_eq(session.snapshot(), before, "the crop stays in the ground, no time or stamina spent")

    # One free count in the turnip stack is enough room.
    _restore_with(session, {"bag": {
        &"turnip_seeds": 2,
        &"turnip": ItemRules.STACK_SIZE - 1,
        &"potato": ItemRules.STACK_SIZE * 38,
    }})
    assert_eq(session.harvest(FARM_CELL), GameRules.CommandCode.CROP_HARVESTED)
    assert_eq(session.snapshot()["bag"][&"turnip"], ItemRules.STACK_SIZE)

func test_seed_shop_refuses_seeds_that_do_not_fit_and_keeps_the_money() -> void:
    var session := _session_with({
        "money": 500,
        "bag": {&"turnip_seeds": 98, &"potato": FULL_BAG_POTATOES},
    })
    assert_eq(session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN), GameRules.CommandCode.TRAVELLED)
    var before := session.snapshot()
    assert_eq(
        session.buy_seeds(GameRules.CropKind.POTATO, 1, TownContract.SHOP_CELL),
        GameRules.CommandCode.BAG_FULL,
    )
    assert_eq(
        session.buy_seeds(GameRules.CropKind.TURNIP, 2, TownContract.SHOP_CELL),
        GameRules.CommandCode.BAG_FULL,
    )
    assert_eq(session.snapshot(), before)
    assert_eq(
        session.buy_seeds(GameRules.CropKind.TURNIP, 1, TownContract.SHOP_CELL),
        GameRules.CommandCode.SEEDS_PURCHASED,
        "the last free count in a held stack still fits",
    )

func test_send_works_on_both_maps_without_spending_time() -> void:
    var session := _session_with({"bag": {&"turnip_seeds": 3, &"turnip": 5}})
    var before := session.snapshot()
    assert_eq(session.send_to_warehouse(&"turnip", 2), GameRules.CommandCode.ITEMS_STORED)
    var after := session.snapshot()
    assert_eq(after["bag"], {&"turnip_seeds": 3, &"turnip": 3})
    assert_eq(after["warehouse"], {&"turnip": 2})
    assert_eq(after["time_minutes"], before["time_minutes"])
    assert_eq(after["stamina"], before["stamina"])

    assert_eq(session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN), GameRules.CommandCode.TRAVELLED)
    var in_town := session.snapshot()
    assert_eq(session.send_to_warehouse(&"turnip_seeds", 3), GameRules.CommandCode.ITEMS_STORED)
    assert_eq(session.snapshot()["bag"], {&"turnip": 3})
    assert_eq(session.snapshot()["warehouse"], {&"turnip_seeds": 3, &"turnip": 2})
    assert_eq(session.snapshot()["time_minutes"], in_town["time_minutes"])

func test_take_works_only_at_home() -> void:
    var session := _session_with({"warehouse": {&"melon": 4}})
    assert_eq(session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN), GameRules.CommandCode.TRAVELLED)
    var in_town := session.snapshot()
    assert_eq(session.take_from_warehouse(&"melon", 1), GameRules.CommandCode.NOT_AT_HOME)
    assert_eq(session.snapshot(), in_town)

    assert_eq(session.travel(TownContract.TRUCK_CELL, GameRules.MapId.FARM), GameRules.CommandCode.TRAVELLED)
    var home := session.snapshot()
    assert_eq(session.take_from_warehouse(&"melon", 3), GameRules.CommandCode.ITEMS_TAKEN)
    assert_eq(session.snapshot()["bag"], {&"turnip_seeds": 3, &"melon": 3})
    assert_eq(session.snapshot()["warehouse"], {&"melon": 1})
    assert_eq(session.snapshot()["time_minutes"], home["time_minutes"])

func test_transfers_refuse_bad_amounts_and_full_stores() -> void:
    var session := _session_with({
        "bag": {&"turnip_seeds": 3, &"potato": FULL_BAG_POTATOES},
        "warehouse": {&"melon": 2},
    })
    var before := session.snapshot()
    assert_eq(session.send_to_warehouse(&"turnip_seeds", 4), GameRules.CommandCode.INSUFFICIENT_ITEMS)
    assert_eq(session.send_to_warehouse(&"turnip_seeds", 0), GameRules.CommandCode.INVALID_QUANTITY)
    assert_eq(session.send_to_warehouse(&"pebble", 1), GameRules.CommandCode.INVALID_QUANTITY)
    assert_eq(session.take_from_warehouse(&"melon", 3), GameRules.CommandCode.INSUFFICIENT_ITEMS)
    assert_eq(session.take_from_warehouse(&"melon", 1), GameRules.CommandCode.BAG_FULL)
    assert_eq(session.snapshot(), before)

    var stuffed := _session_with({
        "bag": {&"turnip_seeds": 3},
        "warehouse": {&"potato": ItemRules.STACK_SIZE * ItemRules.warehouse_stacks(0)},
    })
    assert_eq(stuffed.send_to_warehouse(&"turnip_seeds", 1), GameRules.CommandCode.WAREHOUSE_FULL)
    assert_eq(stuffed.snapshot()["bag"], {&"turnip_seeds": 3})

func test_a_parcel_that_does_not_fit_overflows_into_the_warehouse() -> void:
    # 40 stacks, but the strawberry seed stack has room for two more.
    var session := _session_with({
        "money": 1000,
        "bag": {&"strawberry_seeds": 97, &"potato": FULL_BAG_POTATOES},
    })
    assert_eq(session.order_online(&"strawberry_seeds", 5), GameRules.CommandCode.ORDER_PLACED)
    assert_eq(session.order_online(&"komatsuna_seeds", 3), GameRules.CommandCode.ORDER_PLACED)
    assert_eq(session.order_online(&"light_hoe", 1), GameRules.CommandCode.ORDER_PLACED)
    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    var morning := session.snapshot()
    assert_eq(morning["bag"], {&"strawberry_seeds": 99, &"potato": FULL_BAG_POTATOES})
    assert_eq(morning["warehouse"], {&"komatsuna_seeds": 3, &"strawberry_seeds": 3})
    assert_eq(morning["owned_tools"], [&"light_hoe"], "tools never take bag room")
    assert_eq(morning["pending_morning_summary"]["delivered"], [
        {"item": &"komatsuna_seeds", "quantity": 3, "warehoused": 3},
        {"item": &"strawberry_seeds", "quantity": 5, "warehoused": 3},
        {"item": &"light_hoe", "quantity": 1, "warehoused": 0},
    ])

func test_the_warehouse_may_go_past_its_limit_but_only_tops_up_after() -> void:
    var full_warehouse := ItemRules.STACK_SIZE * ItemRules.warehouse_stacks(0)
    var session := _session_with({
        "money": 1000,
        "bag": {&"turnip_seeds": 3, &"potato": FULL_BAG_POTATOES},
        "warehouse": {&"pumpkin": full_warehouse},
    })
    assert_eq(session.order_online(&"strawberry_seeds", 2), GameRules.CommandCode.ORDER_PLACED)
    _sleep_and_wake(session)
    var state := session.state()
    assert_eq(state["warehouse"], {&"strawberry_seeds": 2, &"pumpkin": full_warehouse})
    assert_eq(ItemRules.stacks_used(state["warehouse"]), ItemRules.warehouse_stacks(0) + 1)
    assert_eq(SessionStateValidator.state_error(state), "", "an overflowed warehouse still saves")
    assert_eq(session.send_to_warehouse(&"turnip_seeds", 1), GameRules.CommandCode.WAREHOUSE_FULL)

func test_bag_and_warehouse_survive_the_save_file() -> void:
    var session := _session_with({
        "bag": {&"turnip_seeds": 2, &"melon": 150},
        "warehouse": {&"potato_seeds": 7},
    })
    var decoded := SaveFileCodec.decode(SaveFileCodec.encode(session.state()))
    assert_true(decoded["ok"])
    var restored := GameSession.new()
    assert_true(restored.restore_state(decoded["state"]))
    assert_eq(restored.snapshot()["bag"], {&"turnip_seeds": 2, &"melon": 150})
    assert_eq(restored.snapshot()["warehouse"], {&"potato_seeds": 7})
