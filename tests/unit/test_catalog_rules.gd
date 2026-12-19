extends GutTest

func test_every_item_is_sold_by_exactly_one_store() -> void:
    var ids := CatalogRules.ids()
    for id in ids:
        assert_eq(ids.count(id), 1, "%s is listed twice" % id)
        var stores := 0
        for store in CatalogRules.Store.values():
            if CatalogRules.items_for(store).has(id):
                stores += 1
        assert_eq(stores, 1, "%s must be sold by exactly one store" % id)

func test_town_seed_shop_keeps_exactly_its_nine_items() -> void:
    var town := CatalogRules.items_for(CatalogRules.Store.SEED_SHOP)
    assert_eq(town, [
        &"turnip_seeds", &"potato_seeds", &"pumpkin_seeds",
        &"tomato_seeds", &"corn_seeds", &"sweet_potato_seeds", &"daikon_seeds", &"napa_cabbage_seeds",
        &"efficient_can",
    ])
    var prices: Array[int] = []
    for id in town:
        prices.append(CatalogRules.price(id))
    assert_eq(prices, [2000, 3000, 7000, 3000, 7000, 3500, 2500, 5000, 20000])
    for kind in range(GameRules.CropKind.size()):
        assert_eq(CatalogRules.crop_for(CatalogRules.seed_item(kind)), kind)

func test_kumo_mart_sells_only_what_town_never_stocks() -> void:
    var kumo := CatalogRules.items_for(CatalogRules.Store.KUMO_MART)
    assert_eq(kumo, [
        &"komatsuna_seeds", &"eggplant_seeds", &"melon_seeds", &"strawberry_seeds",
        &"light_hoe", &"harvest_basket",
    ])
    assert_eq(CatalogRules.price(&"strawberry_seeds"), 6000)
    assert_eq(CatalogRules.price(&"komatsuna_seeds"), 1500)
    assert_eq(CatalogRules.price(&"eggplant_seeds"), 4500)
    assert_eq(CatalogRules.price(&"melon_seeds"), 11000)
    assert_eq(CatalogRules.price(&"light_hoe"), 18000)
    assert_eq(CatalogRules.price(&"harvest_basket"), 12000)
    for id in kumo:
        assert_false(CatalogRules.items_for(CatalogRules.Store.SEED_SHOP).has(id))
    for id in [&"komatsuna_seeds", &"eggplant_seeds", &"melon_seeds"]:
        assert_false(CatalogRules.is_tool_item(id))
        assert_eq(CatalogRules.store_for(id), CatalogRules.Store.KUMO_MART)
    assert_eq(CatalogRules.crop_for(&"komatsuna_seeds"), GameRules.CropKind.KOMATSUNA)
    assert_eq(CatalogRules.crop_for(&"eggplant_seeds"), GameRules.CropKind.EGGPLANT)
    assert_eq(CatalogRules.crop_for(&"melon_seeds"), GameRules.CropKind.MELON)
    for id in [&"light_hoe", &"harvest_basket"]:
        assert_true(CatalogRules.is_tool_item(id))
        assert_eq(CatalogRules.crop_for(id), -1)
    # The cheapest seed on the shelf follows the season (day 1 is 1 March).
    assert_eq(CatalogRules.cheapest_seed_price(CatalogRules.Store.SEED_SHOP, 1), 2000)
    assert_eq(CatalogRules.cheapest_seed_price(CatalogRules.Store.SEED_SHOP, 93), 3000, "summer: Tomato")
    assert_eq(CatalogRules.cheapest_seed_price(CatalogRules.Store.KUMO_MART, 1), 1500)
    assert_eq(CatalogRules.cheapest_seed_price(CatalogRules.Store.KUMO_MART, 93), 4500, "summer: Eggplant")

## Both stores stock only the current season's seeds; tools never run out.
func test_stock_follows_the_season() -> void:
    var spring := 1
    var summer := 93
    var autumn := 185
    var winter := 276
    var shop := CatalogRules.Store.SEED_SHOP
    var kumo := CatalogRules.Store.KUMO_MART
    assert_eq(CatalogRules.stock_for(shop, spring), [&"turnip_seeds", &"potato_seeds", &"efficient_can"])
    assert_eq(CatalogRules.stock_for(shop, summer), [&"tomato_seeds", &"corn_seeds", &"efficient_can"])
    assert_eq(CatalogRules.stock_for(shop, autumn), [&"pumpkin_seeds", &"sweet_potato_seeds", &"efficient_can"])
    assert_eq(CatalogRules.stock_for(shop, winter), [&"daikon_seeds", &"napa_cabbage_seeds", &"efficient_can"])
    assert_eq(
        CatalogRules.stock_for(kumo, spring),
        [&"komatsuna_seeds", &"strawberry_seeds", &"light_hoe", &"harvest_basket"],
    )
    assert_eq(
        CatalogRules.stock_for(kumo, summer),
        [&"eggplant_seeds", &"melon_seeds", &"light_hoe", &"harvest_basket"],
    )
    assert_eq(CatalogRules.stock_for(kumo, autumn), [&"komatsuna_seeds", &"light_hoe", &"harvest_basket"])
    assert_eq(CatalogRules.stock_for(kumo, winter), [&"komatsuna_seeds", &"light_hoe", &"harvest_basket"])
    assert_true(CatalogRules.in_stock(&"turnip_seeds", 92), "31 May")
    assert_false(CatalogRules.in_stock(&"turnip_seeds", 93), "1 June")

## A seed ordered today lands tomorrow: the warning names seeds that can no
## longer ripen before their season ends. Tools never warn.
func test_too_late_to_harvest_counts_from_tomorrows_delivery() -> void:
    # Strawberry needs 6 nights; spring ends on day 92 (31 May). Ordered on
    # day 85 it arrives on 86 and is ripe on 92.
    assert_false(CatalogRules.too_late_to_harvest(&"strawberry_seeds", 85))
    assert_true(CatalogRules.too_late_to_harvest(&"strawberry_seeds", 86))
    # The last day of spring: tomorrow is summer, so it could not even be planted.
    assert_true(CatalogRules.too_late_to_harvest(&"strawberry_seeds", 92))
    # Komatsuna's seasons run on from autumn through winter into spring.
    assert_false(CatalogRules.too_late_to_harvest(&"komatsuna_seeds", 275), "30 November")
    assert_false(CatalogRules.too_late_to_harvest(&"komatsuna_seeds", 1))
    assert_true(CatalogRules.too_late_to_harvest(&"komatsuna_seeds", 91), "30 May")
    assert_false(CatalogRules.too_late_to_harvest(&"light_hoe", 92))

func test_every_item_icon_and_fact_icon_loads() -> void:
    for id in CatalogRules.ids():
        assert_not_null(load(CatalogRules.icon_path(id)), "%s icon" % id)
    for id in CatalogRules.tool_ids():
        if CatalogRules.store_for(id) != CatalogRules.Store.KUMO_MART:
            continue
        var entry := CatalogRules.item(id)
        assert_true(entry.has("fact"), "%s fact chip" % id)
        assert_not_null(load(String(entry["fact_icon"])), "%s fact icon" % id)
    for path in [
        "res://assets/ui/icons/kumo-mart.png",
        "res://assets/ui/icons/light-hoe.png",
        "res://assets/ui/icons/harvest-basket.png",
        "res://assets/ui/icons/parcel.png",
    ]:
        var texture := load(path) as Texture2D
        assert_not_null(texture, path)
        if texture != null:
            assert_eq(texture.get_size(), Vector2(64, 64), path)

## HPA-1338 art contract for the specialty crops' UI art, extended in HPA-1277 to
## the six seasonal crops (their art waits for HPA-1272 to wire them in).
func test_specialty_crop_art_has_the_contract_sizes() -> void:
    for crop in [
        "komatsuna", "eggplant", "melon",
        "strawberry", "tomato", "corn", "sweet-potato", "daikon", "napa-cabbage",
    ]:
        var expected := {}
        expected["res://assets/ui/crops/%s.png" % crop] = Vector2(64, 64)
        expected["res://assets/ui/crops/seed-packet-%s.png" % crop] = Vector2(64, 64)
        expected["res://assets/ui/crops/%s-art.png" % crop] = Vector2(320, 200)
        for path in expected:
            var texture := load(path) as Texture2D
            assert_not_null(texture, path)
            if texture != null:
                assert_eq(texture.get_size(), expected[path], path)

func test_tools_change_only_their_own_action() -> void:
    assert_eq(CatalogRules.tool_change(&"light_hoe"), {"field": "stamina", "from": 3, "to": 2})
    assert_eq(CatalogRules.tool_change(&"harvest_basket"), {"field": "minutes", "from": 20, "to": 10})
    assert_eq(CatalogRules.tool_change(&"efficient_can"), {"field": "stamina", "from": 2, "to": 1})

    var all_tools := CatalogRules.tool_ids()
    assert_eq(
        CatalogRules.effective_action_cost(GameRules.FarmingAction.HOE, all_tools),
        {"minutes": 30, "stamina": 2},
    )
    assert_eq(
        CatalogRules.effective_action_cost(GameRules.FarmingAction.WATERING_CAN, all_tools),
        {"minutes": 20, "stamina": 1},
    )
    assert_eq(
        CatalogRules.effective_action_cost(GameRules.FarmingAction.HANDS, all_tools),
        {"minutes": 10, "stamina": 1},
    )
    assert_eq(
        CatalogRules.effective_action_cost(GameRules.FarmingAction.SEEDS, all_tools),
        GameRules.action_cost(GameRules.FarmingAction.SEEDS),
    )
    for action in GameRules.FarmingAction.values():
        assert_eq(
            CatalogRules.effective_action_cost(action, []),
            GameRules.action_cost(action),
        )
    assert_eq(
        CatalogRules.effective_action_cost(GameRules.FarmingAction.HOE, [&"harvest_basket"]),
        GameRules.action_cost(GameRules.FarmingAction.HOE),
    )
    assert_eq(
        CatalogRules.tool_for_action(GameRules.FarmingAction.HOE, [&"light_hoe"]),
        &"light_hoe",
    )

func test_effective_cost_returns_fresh_dictionaries_over_an_unchanged_base_table() -> void:
    var mutated := CatalogRules.effective_action_cost(
        GameRules.FarmingAction.WATERING_CAN, [&"efficient_can"]
    )
    mutated["stamina"] = 99
    mutated["minutes"] = 99
    assert_eq(
        CatalogRules.effective_action_cost(GameRules.FarmingAction.WATERING_CAN, [&"efficient_can"]),
        {"minutes": 20, "stamina": 1},
    )
    assert_eq(GameRules.ACTION_MINUTES, [30, 20, 20, 20, 20, 20, 20, 20])
    assert_eq(GameRules.ACTION_STAMINA, [3, 1, 2, 1, 2, 2, 1, 1])

func test_delivery_fee_rides_the_first_order_of_a_parcel() -> void:
    assert_eq(CatalogRules.DELIVERY_FEE, 1000)
    assert_eq(CatalogRules.order_total(&"light_hoe", 1, true), 19000)
    assert_eq(CatalogRules.order_total(&"light_hoe", 1, false), 18000)
    assert_eq(CatalogRules.parcel_paid({}), 0)
    assert_eq(CatalogRules.parcel_paid({&"harvest_basket": 1}), 13000)
    assert_eq(CatalogRules.parcel_paid({&"light_hoe": 1, &"harvest_basket": 1}), 31000)

func test_canonical_shapes_use_catalog_order_and_names() -> void:
    var parcel := CatalogRules.canonical_parcel({"harvest_basket": 1, &"light_hoe": 1, &"turnip_seeds": 0})
    assert_eq(parcel, {&"light_hoe": 1, &"harvest_basket": 1})
    assert_eq(parcel.keys(), [&"light_hoe", &"harvest_basket"])
    assert_true(parcel.keys()[0] is StringName)
    var tools := CatalogRules.canonical_tools(["harvest_basket", &"efficient_can"])
    assert_eq(tools, [&"efficient_can", &"harvest_basket"])
    assert_true(tools[0] is StringName)
