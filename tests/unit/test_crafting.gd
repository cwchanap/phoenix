extends GutTest
## HPA-1274: the workbench recipes, crafting from the bag and the warehouse
## together, the two tools, the warehouse shelves and selling goods.

const BENCH := WorldContract.WORKBENCH_CELL

func _session() -> GameSession:
    return GameSession.new(func() -> float: return 0.9)

func _restore_with(session: GameSession, fields: Dictionary) -> void:
    var state := session.state()
    for key in fields:
        state[key] = fields[key]
    assert_eq(SessionStateValidator.state_error(state), "")
    assert_true(session.restore_state(state))

func _assert_unchanged(session: GameSession, before: Dictionary) -> void:
    assert_eq(session.snapshot(), before, "a refused craft changes nothing")

func _sleep_and_wake(session: GameSession) -> void:
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

## The ticket's recipes, in one place.
func test_the_recipe_table_matches_the_ticket() -> void:
    assert_eq(CraftRules.ids(), [
        &"bamboo_basket", &"charcoal", &"clay_pot",
        &"sharp_axe", &"sturdy_pickaxe", &"warehouse_shelves",
        &"tatami_mat", &"low_table", &"floor_cushion", &"bamboo_shelf",
        &"paper_lantern", &"folding_screen", &"stone_lantern", &"clay_brazier",
    ] as Array[StringName])
    var expected := {
        &"bamboo_basket": [CraftRules.Kind.GOODS, 30, {&"bamboo": 4}, 0],
        &"charcoal": [CraftRules.Kind.GOODS, 30, {&"wood": 3}, 0],
        &"clay_pot": [CraftRules.Kind.GOODS, 30, {&"clay": 3}, 0],
        &"sharp_axe": [CraftRules.Kind.TOOL, 60, {&"iron_ore": 3, &"wood": 2}, 0],
        &"sturdy_pickaxe": [CraftRules.Kind.TOOL, 60, {&"iron_ore": 4, &"wood": 2}, 0],
        &"warehouse_shelves": [CraftRules.Kind.UPGRADE, 120, {&"wood": 20, &"stone": 15}, 20000],
        &"tatami_mat": [CraftRules.Kind.FURNITURE, 30, {&"reed": 6}, 0],
        &"low_table": [CraftRules.Kind.FURNITURE, 30, {&"wood": 6}, 0],
        &"floor_cushion": [CraftRules.Kind.FURNITURE, 30, {&"reed": 3}, 0],
        &"bamboo_shelf": [CraftRules.Kind.FURNITURE, 30, {&"bamboo": 6, &"wood": 2}, 0],
        &"paper_lantern": [CraftRules.Kind.FURNITURE, 30, {&"wood": 2, &"bamboo": 2}, 0],
        &"folding_screen": [CraftRules.Kind.FURNITURE, 30, {&"wood": 4, &"bamboo": 2}, 0],
        &"stone_lantern": [CraftRules.Kind.FURNITURE, 30, {&"stone": 8}, 0],
        &"clay_brazier": [CraftRules.Kind.FURNITURE, 30, {&"clay": 4, &"stone": 2}, 0],
    }
    for id in expected:
        var row: Array = expected[id]
        assert_eq(CraftRules.kind(id), row[0], "%s kind" % id)
        assert_eq(CraftRules.minutes(id), row[1], "%s minutes" % id)
        assert_eq(CraftRules.needs(id, 0), row[2], "%s needs" % id)
        assert_eq(CraftRules.money(id, 0), row[3], "%s money" % id)
        assert_ne(CraftRules.display_name(id), "")
        assert_eq(CraftRules.takes_quantity(id), row[0] != CraftRules.Kind.TOOL and row[0] != CraftRules.Kind.UPGRADE)
        if row[0] != CraftRules.Kind.UPGRADE:
            assert_true(ResourceLoader.exists(CraftRules.icon_path(id)), "%s icon" % id)

func test_later_warehouse_steps_cost_more_of_the_same() -> void:
    assert_eq(ItemRules.WAREHOUSE_SIZES, [100, 150, 200, 300] as Array[int])
    assert_eq(ItemRules.max_warehouse_level(), 3)
    var last_wood := 0
    var last_stone := 0
    var last_money := 0
    for level in 3:
        var needs := CraftRules.needs(&"warehouse_shelves", level)
        assert_eq(needs.keys(), [&"wood", &"stone"])
        assert_gt(int(needs[&"wood"]), last_wood)
        assert_gt(int(needs[&"stone"]), last_stone)
        assert_gt(CraftRules.money(&"warehouse_shelves", level), last_money)
        last_wood = int(needs[&"wood"])
        last_stone = int(needs[&"stone"])
        last_money = CraftRules.money(&"warehouse_shelves", level)
    assert_eq(CraftRules.upgrade_step(3), {})

func test_the_three_goods_are_sellable_bag_items_and_the_tools_are_workbench_tools() -> void:
    for id in [&"bamboo_basket", &"charcoal", &"clay_pot"]:
        assert_eq(ItemRules.type_of(id), ItemRules.ItemType.GOODS)
        assert_true(ItemRules.is_sellable(id), "%s sells" % id)
        assert_gt(ItemRules.sale_value(id), 0)
        assert_true(ItemRules.sellable_ids().has(id))
        assert_true(ResourceLoader.exists(ItemRules.icon_path(id)), "%s icon" % id)
        assert_ne(ItemRules.note(id), "")
    assert_eq(CatalogRules.store_for(&"sharp_axe"), CatalogRules.Store.WORKBENCH)
    assert_eq(CatalogRules.store_for(&"sturdy_pickaxe"), CatalogRules.Store.WORKBENCH)
    for store in [CatalogRules.Store.SEED_SHOP, CatalogRules.Store.KUMO_MART]:
        for day in [1, 100, 200, 300]:
            var stock := CatalogRules.stock_for(store, day)
            assert_false(stock.has(&"sharp_axe"), "no store sells the sharp axe")
            assert_false(stock.has(&"sturdy_pickaxe"), "no store sells the sturdy pickaxe")
    var session := _session()
    _restore_with(session, {"money": 999900})
    var before := session.snapshot()
    assert_eq(session.order_online(&"sharp_axe", 1), GameRules.CommandCode.NOT_SOLD_HERE)
    assert_eq(session.order_online(&"bamboo_basket", 1), GameRules.CommandCode.NOT_SOLD_HERE)
    _assert_unchanged(session, before)

func test_crafting_counts_bag_and_warehouse_together_and_takes_from_the_bag_first() -> void:
    var session := _session()
    _restore_with(session, {
        "bag": {&"bamboo": 2, &"wood": 1},
        "warehouse": {&"bamboo": 7, &"wood": 2},
    })
    var start := int(session.snapshot()["time_minutes"])
    assert_eq(session.craft(&"bamboo_basket", 2, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
    var after := session.snapshot()
    assert_eq(ItemRules.count_in(after["bag"], &"bamboo"), 0, "the bag's bamboo goes first")
    assert_eq(ItemRules.count_in(after["warehouse"], &"bamboo"), 1, "the rest comes from the warehouse")
    assert_eq(ItemRules.count_in(after["bag"], &"bamboo_basket"), 2, "goods land in the bag")
    assert_eq(int(after["time_minutes"]), start + 60, "30 minutes a basket")
    assert_eq(int(after["stamina"]), GameRules.MAX_STAMINA, "crafting costs no stamina")
    assert_eq(after["money"], GameRules.STARTING_MONEY)

    # Charcoal needs 3 wood: one in the bag and two in the warehouse.
    assert_eq(session.craft(&"charcoal", 1, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
    after = session.snapshot()
    assert_eq(ItemRules.count_in(after["bag"], &"wood"), 0)
    assert_eq(ItemRules.count_in(after["warehouse"], &"wood"), 0)
    assert_eq(ItemRules.count_in(after["bag"], &"charcoal"), 1)

func test_every_recipe_crafts_from_materials_split_between_bag_and_warehouse() -> void:
    for recipe_id in CraftRules.ids():
        var needs := CraftRules.needs(recipe_id, 0)
        var bag := {}
        var warehouse := {}
        for item_id in needs:
            # One in the bag, the rest in the warehouse.
            bag[item_id] = 1
            warehouse[item_id] = int(needs[item_id]) - 1
        var session := _session()
        _restore_with(session, {"bag": bag, "warehouse": warehouse, "money": 999900})
        assert_eq(
            session.craft(recipe_id, 1, BENCH), GameRules.CommandCode.ITEM_CRAFTED, String(recipe_id)
        )
        var after := session.snapshot()
        for item_id in needs:
            assert_eq(ItemRules.count_in(after["bag"], item_id), 0, "%s takes the bag's %s" % [recipe_id, item_id])
            assert_eq(
                ItemRules.count_in(after["warehouse"], item_id), 0,
                "%s takes the warehouse's %s" % [recipe_id, item_id],
            )
        match CraftRules.kind(recipe_id):
            CraftRules.Kind.GOODS, CraftRules.Kind.FURNITURE:
                assert_eq(ItemRules.count_in(after["bag"], recipe_id), 1)
            CraftRules.Kind.TOOL:
                assert_true((after["owned_tools"] as Array).has(recipe_id))
            CraftRules.Kind.UPGRADE:
                assert_eq(int(after["warehouse_level"]), 1)
                assert_eq(int(after["money"]), 999900 - 20000)

func test_max_crafts_stops_at_materials_money_time_and_finished_recipes() -> void:
    var bag := {&"wood": 9, &"iron_ore": 8, &"stone": 40}
    var warehouse := {&"wood": 30}
    assert_eq(CraftRules.max_crafts(&"charcoal", bag, warehouse, 0, 0, [], 600), 13, "39 wood")
    assert_eq(CraftRules.max_crafts(&"charcoal", bag, warehouse, 0, 0, [], 90), 3, "90 minutes")
    assert_eq(CraftRules.max_crafts(&"charcoal", bag, warehouse, 0, 0, [], 29), 0)
    assert_eq(CraftRules.max_crafts(&"charcoal", bag, warehouse, 0, 0, [], -10), 0)
    assert_eq(CraftRules.max_crafts(&"sharp_axe", bag, warehouse, 0, 0, [], 600), 1, "tools make one")
    assert_eq(CraftRules.max_crafts(&"sharp_axe", bag, warehouse, 0, 0, [&"sharp_axe"], 600), 0)
    assert_eq(CraftRules.max_crafts(&"warehouse_shelves", bag, warehouse, 19900, 0, [], 600), 0, "¥20,000")
    assert_eq(CraftRules.max_crafts(&"warehouse_shelves", bag, warehouse, 20000, 0, [], 600), 1)
    var top := ItemRules.max_warehouse_level()
    assert_true(CraftRules.is_finished(&"warehouse_shelves", top, []))
    assert_eq(CraftRules.max_crafts(&"warehouse_shelves", bag, warehouse, 999900, top, [], 600), 0)
    assert_eq(
        CraftRules.affordable(&"warehouse_shelves", bag, warehouse, 999900, top), 0,
        "no step is left to pay for at full size",
    )

func test_goods_overflow_into_the_warehouse_and_are_refused_when_both_are_full() -> void:
    # 39 stone stacks and a pot stack one short: the bag is at its 40 stacks.
    var full_bag := {&"stone": ItemRules.STACK_SIZE * 39, &"clay_pot": ItemRules.STACK_SIZE - 1}
    assert_eq(ItemRules.stacks_used(full_bag), ItemRules.BAG_STACKS)
    var session := _session()
    _restore_with(session, {"bag": full_bag, "warehouse": {&"clay": 6}})
    assert_eq(session.craft(&"clay_pot", 2, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
    var after := session.snapshot()
    assert_eq(ItemRules.count_in(after["bag"], &"clay_pot"), ItemRules.STACK_SIZE, "the bag tops up its pot stack")
    assert_eq(after["warehouse"], {&"clay_pot": 1}, "the second pot goes to the warehouse")

    # Taking materials can free a bag stack for the result.
    var freed := _session()
    _restore_with(freed, {"bag": {&"stone": ItemRules.STACK_SIZE * 39, &"clay": 3}})
    assert_eq(freed.craft(&"clay_pot", 1, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
    assert_eq(freed.snapshot()["bag"], {&"stone": ItemRules.STACK_SIZE * 39, &"clay_pot": 1})
    assert_eq(freed.snapshot()["warehouse"], {})

    # One charcoal leaves three wood behind, so the bag stays full, and a
    # full warehouse refuses the overflow.
    var refused := _session()
    _restore_with(refused, {
        "bag": {&"stone": ItemRules.STACK_SIZE * 39, &"wood": 6},
        "warehouse": {&"stone": ItemRules.STACK_SIZE * ItemRules.warehouse_stacks(0)},
    })
    var before := refused.snapshot()
    assert_eq(refused.craft(&"charcoal", 1, BENCH), GameRules.CommandCode.STORAGE_FULL)
    _assert_unchanged(refused, before)

func test_crafting_is_refused_with_nothing_changed() -> void:
    var session := _session()
    _restore_with(session, {
        "bag": {&"bamboo": 4, &"iron_ore": 3, &"wood": 22, &"stone": 15},
        "money": 15000,
    })
    var cases := [
        [&"bamboo_basket", 1, Vector2i(0, 0), GameRules.CommandCode.NOT_AT_WORKBENCH],
        [&"bamboo_basket", 1, null, GameRules.CommandCode.NOT_AT_WORKBENCH],
        [&"cake", 1, BENCH, GameRules.CommandCode.NOT_SOLD_HERE],
        [&"bamboo_basket", 0, BENCH, GameRules.CommandCode.INVALID_QUANTITY],
        [&"sharp_axe", 2, BENCH, GameRules.CommandCode.INVALID_QUANTITY],
        [&"bamboo_basket", 2, BENCH, GameRules.CommandCode.MISSING_MATERIALS],
        [&"sturdy_pickaxe", 1, BENCH, GameRules.CommandCode.MISSING_MATERIALS],
        [&"warehouse_shelves", 1, BENCH, GameRules.CommandCode.INSUFFICIENT_FUNDS],
    ]
    for row in cases:
        var before := session.snapshot()
        assert_eq(session.craft(row[0], row[1], row[2]), row[3], "%s x%d" % [row[0], row[1]])
        _assert_unchanged(session, before)

    var owned := _session()
    _restore_with(owned, {"bag": {&"iron_ore": 3, &"wood": 2}, "owned_tools": [&"sharp_axe"]})
    var owned_before := owned.snapshot()
    assert_eq(owned.craft(&"sharp_axe", 1, BENCH), GameRules.CommandCode.TOOL_ALREADY_OWNED)
    _assert_unchanged(owned, owned_before)

    var full := _session()
    _restore_with(full, {"bag": {&"wood": 99, &"stone": 99}, "money": 999900, "warehouse_level": 3})
    var full_before := full.snapshot()
    assert_eq(full.craft(&"warehouse_shelves", 1, BENCH), GameRules.CommandCode.WAREHOUSE_AT_FULL_SIZE)
    _assert_unchanged(full, full_before)

func test_crafting_is_refused_past_the_cutoff_and_off_the_farm() -> void:
    var session := _session()
    _restore_with(session, {
        "bag": {&"bamboo": 8},
        "time_minutes": GameRules.ACTION_CUTOFF_MINUTES - 45,
    })
    var before := session.snapshot()
    assert_eq(session.craft(&"bamboo_basket", 2, BENCH), GameRules.CommandCode.ACTION_TOO_LATE)
    _assert_unchanged(session, before)
    assert_eq(session.craft(&"bamboo_basket", 1, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
    assert_eq(int(session.snapshot()["time_minutes"]), GameRules.ACTION_CUTOFF_MINUTES - 15)

    var away := _session()
    _restore_with(away, {"bag": {&"bamboo": 4}})
    assert_eq(away.travel(WorldContract.TRUCK_CELL, GameRules.MapId.HILLS), GameRules.CommandCode.TRAVELLED)
    var away_before := away.snapshot()
    assert_eq(away.craft(&"bamboo_basket", 1, BENCH), GameRules.CommandCode.NOT_AT_WORKBENCH)
    _assert_unchanged(away, away_before)

func test_sharp_axe_and_sturdy_pickaxe_cut_chopping_and_mining_to_one_stamina() -> void:
    var session := _session()
    _restore_with(session, {"bag": {&"iron_ore": 7, &"wood": 4}})
    assert_eq(session._cost_for(GameRules.FarmingAction.CHOP)["stamina"], 2)
    assert_eq(session._cost_for(GameRules.FarmingAction.MINE)["stamina"], 2)
    var start := int(session.snapshot()["time_minutes"])
    assert_eq(session.craft(&"sharp_axe", 1, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
    assert_eq(int(session.snapshot()["time_minutes"]), start + 60)
    assert_true(session.snapshot()["owned_tools"].has(&"sharp_axe"))
    assert_eq(ItemRules.count_in(session.snapshot()["bag"], &"sharp_axe"), 0, "a tool is not a bag item")
    assert_eq(session._cost_for(GameRules.FarmingAction.CHOP), {"minutes": 20, "stamina": 1})
    assert_eq(session._cost_for(GameRules.FarmingAction.MINE)["stamina"], 2)
    assert_eq(session.craft(&"sturdy_pickaxe", 1, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
    assert_eq(session._cost_for(GameRules.FarmingAction.MINE), {"minutes": 20, "stamina": 1})
    assert_eq(session.snapshot()["bag"], {})

    # A chop in the hills now really costs one stamina.
    assert_eq(session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.HILLS), GameRules.CommandCode.TRAVELLED)
    var cedar := -1
    for index in HillsContract.spot_count():
        if HillsContract.spot_kind(index) == GatherRules.SpotKind.CEDAR:
            cedar = index
            break
    var stamina := int(session.snapshot()["stamina"])
    assert_eq(session.gather(HillsContract.spot_cell(cedar)), GameRules.CommandCode.MATERIAL_GATHERED)
    assert_eq(int(session.snapshot()["stamina"]), stamina - 1)

func test_three_shelf_upgrades_grow_the_warehouse_to_300_and_survive_a_save() -> void:
    var session := _session()
    _restore_with(session, {"bag": {&"wood": 95, &"stone": 75}, "money": 140000})
    assert_eq(session.snapshot()["warehouse_level"], 0)
    var expected_sizes := [150, 200, 300]
    var expected_money := [120000, 80000, 0]
    for step in 3:
        assert_eq(session.craft(&"warehouse_shelves", 1, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
        var snapshot := session.snapshot()
        assert_eq(snapshot["warehouse_level"], step + 1)
        assert_eq(ItemRules.warehouse_stacks(snapshot["warehouse_level"]), expected_sizes[step])
        assert_eq(snapshot["money"], expected_money[step])
        _sleep_and_wake(session)
    assert_eq(session.snapshot()["bag"], {})

    var decoded := SaveFileCodec.decode(SaveFileCodec.encode(session.state()))
    assert_eq(decoded["state"]["warehouse_level"], 3)
    var restored := _session()
    assert_true(restored.restore_state(decoded["state"]))
    assert_eq(restored.snapshot()["warehouse_level"], 3)
    assert_eq(SaveFileCodec.SCHEMA_VERSION, 12)

func test_a_bigger_warehouse_takes_more_stacks() -> void:
    var session := _session()
    _restore_with(session, {
        "bag": {&"stone": 5},
        "warehouse": {&"wood": ItemRules.STACK_SIZE * ItemRules.warehouse_stacks(0)},
    })
    var before := session.snapshot()
    assert_eq(session.send_to_warehouse(&"stone", 5), GameRules.CommandCode.WAREHOUSE_FULL)
    _assert_unchanged(session, before)
    _restore_with(session, {
        "bag": {&"stone": 5},
        "warehouse": {&"wood": ItemRules.STACK_SIZE * ItemRules.warehouse_stacks(0)},
        "warehouse_level": 1,
    })
    assert_eq(session.send_to_warehouse(&"stone", 5), GameRules.CommandCode.ITEMS_STORED)

func test_warehouse_level_validates() -> void:
    var state := _session().state()
    for bad in [-1, 4, 1.5, "1", null]:
        var invalid := state.duplicate(true)
        invalid["warehouse_level"] = bad
        assert_ne(SessionStateValidator.state_error(invalid), "", "warehouse_level %s" % [bad])
    var missing := state.duplicate(true)
    missing.erase("warehouse_level")
    assert_ne(SessionStateValidator.state_error(missing), "")

## The owner's balance call (2026-12-06): stamina, not craft minutes, is what
## a player runs out of, so no good may earn more than ¥1,500 per stamina spent
## gathering its materials without tools (basket ¥2,500 for 2 stamina, pot ¥2,000
## for 1.5). That keeps crafting ahead of crops but not far ahead. Counted in
## half-stamina so the cross-product stays integer.
func test_goods_earn_at_most_1500_yen_per_gathering_stamina() -> void:
    for recipe_id in CraftRules.ids():
        if CraftRules.kind(recipe_id) != CraftRules.Kind.GOODS:
            continue
        var half_stamina := 0
        var needs := CraftRules.needs(recipe_id, 0)
        for kind in GatherRules.SpotKind.values():
            var material := GatherRules.item(kind)
            if needs.has(material):
                half_stamina += (
                    2 * int(needs[material]) * GameRules.ACTION_STAMINA[GatherRules.action(kind)]
                    / GatherRules.pieces(kind)
                )
        assert_gt(half_stamina, 0, "%s comes from the hills" % recipe_id)
        assert_true(
            2 * ItemRules.sale_value(recipe_id) <= 1500 * half_stamina,
            "%s must not earn more than ¥1,500 per gathering stamina" % recipe_id,
        )

## The schema-10 shipping contract end to end (owner's review, 2026-12-06):
## a crop and crafted goods shipped together on a market day pay overnight,
## survive the save and a fresh Continue, and fill the month report, and the
## next month's counts start over.
func test_mixed_shipment_survives_month_end_save_and_report() -> void:
    var session := _session()
    var market_day := 31
    var weather: Array[StringName] = []
    for _index in CalendarRules.day_of_month(market_day):
        weather.append(&"sunny")
    _restore_with(session, {
        "day": market_day,
        "weather_history": weather,
        "bag": {&"bamboo": 4, &"wood": 6, &"clay": 3, &"turnip": 2},
    })
    assert_true(CalendarRules.is_market_day(market_day))
    assert_eq(session.craft(&"bamboo_basket", 1, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
    assert_eq(session.craft(&"charcoal", 2, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
    assert_eq(session.craft(&"clay_pot", 1, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
    for id in [&"turnip", &"bamboo_basket", &"charcoal", &"clay_pot"]:
        var count := ItemRules.count_in(session.snapshot()["bag"], id)
        assert_eq(session.ship_item(id, count, WorldContract.SHIPPING_CELL), GameRules.CommandCode.ITEMS_SHIPPED)
    assert_eq(
        session.ship_item(&"wood", 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.NOT_SOLD_HERE,
        "materials do not sell",
    )
    var lines := [
        {"item": &"turnip", "quantity": 2, "amount": 2 * ItemRules.sale_value(&"turnip")},
        {"item": &"bamboo_basket", "quantity": 1, "amount": ItemRules.sale_value(&"bamboo_basket")},
        {"item": &"charcoal", "quantity": 2, "amount": 2 * ItemRules.sale_value(&"charcoal")},
        {"item": &"clay_pot", "quantity": 1, "amount": ItemRules.sale_value(&"clay_pot")},
    ]
    var total := 0
    for line in lines:
        total += int(line["amount"])
    var shipped := ItemRules.empty_sellable_counts()
    for line in lines:
        shipped[line["item"]] = line["quantity"]
    var money := int(session.snapshot()["money"])
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)

    # The overnight save, then Continue into a fresh session.
    var decoded := SaveFileCodec.decode(SaveFileCodec.encode(session.state()))
    assert_true(decoded["ok"])
    assert_eq(SessionStateValidator.state_error(decoded["state"]), "")
    session = _session()
    assert_true(session.restore_state(decoded["state"]))

    var snapshot := session.snapshot()
    var summary: Dictionary = snapshot["pending_morning_summary"]
    assert_eq(summary["shipping_income"], total)
    assert_eq(summary["shipments"], lines, "one line per item, crop first, in table order")
    assert_eq(int(snapshot["money"]), money + total)
    assert_eq(snapshot["shipped"], shipped, "lifetime counts keep the crop and the goods")
    assert_eq(summary["month_shipped"], shipped, "the report gets the closed month's counts")
    assert_eq(
        session.state()["month_shipped"], ItemRules.empty_sellable_counts(),
        "the new month's counts start over",
    )

    var report := ContentRules.build_month_report(snapshot)
    assert_eq(report["shipped_count"], 6, "the crop and the goods count as items shipped")
    assert_eq(report["shipped_value"], total)
    assert_eq(
        session.acknowledge_morning_summary(),
        GameRules.CommandCode.DAY_SUMMARY_PENDING,
        "the report comes first",
    )
    assert_eq(session.acknowledge_month_report(), GameRules.CommandCode.MONTH_REPORT_CLOSED)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(int(session.snapshot()["day"]), market_day + 1)
