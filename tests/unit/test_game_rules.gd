extends GutTest

func test_starter_and_day_constants_are_exact() -> void:
    assert_eq(GameRules.DAY_START_MINUTES, 360)
    assert_eq(GameRules.ACTION_CUTOFF_MINUTES, 1320)
    assert_eq(GameRules.MAX_STAMINA, 20)
    assert_eq(GameRules.MAX_DAY, 14)
    assert_eq(GameRules.RAIN_CHANCE, 0.25)
    assert_eq(GameRules.STARTING_MONEY, 150)
    assert_eq(GameRules.starting_seed_counts(), [3, 0, 0, 0, 0, 0])

func test_crop_table_is_closed_and_exact() -> void:
    assert_eq(GameRules.CROP_KEYS.size(), GameRules.CropKind.size())
    assert_eq(GameRules.WEATHER_KEYS.size(), GameRules.Weather.size())
    assert_eq(GameRules.CROP_DISPLAY_NAMES.size(), GameRules.CropKind.size())
    assert_eq(GameRules.GROWTH_NIGHTS.size(), GameRules.CropKind.size())
    assert_eq(GameRules.SEED_PRICES.size(), GameRules.CropKind.size())
    assert_eq(GameRules.SALE_VALUES.size(), GameRules.CropKind.size())

    assert_eq(GameRules.crop_key(GameRules.CropKind.TURNIP), &"turnip")
    assert_eq(GameRules.crop_display_name(GameRules.CropKind.TURNIP), "Turnip")
    assert_eq(GameRules.growth_nights(GameRules.CropKind.TURNIP), 3)
    assert_eq(GameRules.seed_price(GameRules.CropKind.TURNIP), 20)
    assert_eq(GameRules.sale_value(GameRules.CropKind.TURNIP), 35)

    assert_eq(GameRules.crop_key(GameRules.CropKind.POTATO), &"potato")
    assert_eq(GameRules.crop_display_name(GameRules.CropKind.POTATO), "Potato")
    assert_eq(GameRules.growth_nights(GameRules.CropKind.POTATO), 5)
    assert_eq(GameRules.seed_price(GameRules.CropKind.POTATO), 30)
    assert_eq(GameRules.sale_value(GameRules.CropKind.POTATO), 75)

    assert_eq(GameRules.crop_key(GameRules.CropKind.PUMPKIN), &"pumpkin")
    assert_eq(GameRules.crop_display_name(GameRules.CropKind.PUMPKIN), "Pumpkin")
    assert_eq(GameRules.growth_nights(GameRules.CropKind.PUMPKIN), 7)
    assert_eq(GameRules.seed_price(GameRules.CropKind.PUMPKIN), 70)
    assert_eq(GameRules.sale_value(GameRules.CropKind.PUMPKIN), 140)

    # HPA-1339 specialty crops, sold only by Kumo Mart.
    var specialty := [
        [GameRules.CropKind.KOMATSUNA, &"komatsuna", "Komatsuna", 2, 15, 26],
        [GameRules.CropKind.EGGPLANT, &"eggplant", "Eggplant", 4, 45, 80],
        [GameRules.CropKind.MELON, &"melon", "Melon", 9, 110, 200],
    ]
    for row in specialty:
        assert_eq(GameRules.crop_key(row[0]), row[1])
        assert_eq(GameRules.crop_display_name(row[0]), row[2])
        assert_eq(GameRules.growth_nights(row[0]), row[3])
        assert_eq(GameRules.seed_price(row[0]), row[4])
        assert_eq(GameRules.sale_value(row[0]), row[5])
    assert_eq(GameRules.CROP_NOTES.size(), GameRules.CropKind.size())
    assert_eq(GameRules.max_growth_nights(), 9)

## The specialty crops add choice, not a new best crop: none beats every
## town crop on profit per night (integer cross-products, no float drift).
func test_no_specialty_crop_beats_every_town_crop_on_profit_per_night() -> void:
    var town: Array[int] = []
    var specialty: Array[int] = []
    for kind in range(GameRules.CropKind.size()):
        var store := CatalogRules.store_for(CatalogRules.seed_item(kind))
        if store == CatalogRules.Store.SEED_SHOP:
            town.append(kind)
        else:
            specialty.append(kind)
    assert_eq(town.size(), 3)
    assert_eq(specialty.size(), 3)
    for kind in specialty:
        var beaten_by_town := false
        for rival in town:
            var profit := GameRules.sale_value(kind) - GameRules.seed_price(kind)
            var rival_profit := GameRules.sale_value(rival) - GameRules.seed_price(rival)
            if rival_profit * GameRules.growth_nights(kind) >= profit * GameRules.growth_nights(rival):
                beaten_by_town = true
        assert_true(
            beaten_by_town,
            "%s must not out-earn every town crop per night" % GameRules.crop_display_name(kind),
        )

func test_last_planting_day_is_the_season_minus_growth_nights() -> void:
    assert_eq(GameRules.last_planting_day(GameRules.CropKind.TURNIP), 11)
    assert_eq(GameRules.last_planting_day(GameRules.CropKind.KOMATSUNA), 12)
    assert_eq(GameRules.last_planting_day(GameRules.CropKind.EGGPLANT), 10)
    assert_eq(GameRules.last_planting_day(GameRules.CropKind.MELON), 5)

func test_next_held_seed_skips_seeds_the_player_does_not_hold() -> void:
    var seeds := {
        &"turnip": 2, &"potato": 0, &"pumpkin": 0,
        &"komatsuna": 4, &"eggplant": 0, &"melon": 1,
    }
    assert_eq(
        GameRules.next_held_seed(GameRules.CropKind.TURNIP, seeds),
        GameRules.CropKind.KOMATSUNA,
    )
    assert_eq(
        GameRules.next_held_seed(GameRules.CropKind.KOMATSUNA, seeds),
        GameRules.CropKind.MELON,
    )
    assert_eq(
        GameRules.next_held_seed(GameRules.CropKind.MELON, seeds),
        GameRules.CropKind.TURNIP,
        "the cycle wraps back to the first held seed",
    )
    seeds[&"turnip"] = 0
    seeds[&"komatsuna"] = 0
    seeds[&"melon"] = 0
    assert_eq(
        GameRules.next_held_seed(GameRules.CropKind.POTATO, seeds),
        GameRules.CropKind.POTATO,
        "an empty Bag keeps the current seed",
    )
    seeds[&"melon"] = 1
    assert_eq(
        GameRules.next_held_seed(GameRules.CropKind.MELON, seeds),
        GameRules.CropKind.MELON,
        "the only held seed stays selected",
    )

func test_crop_niches_have_distinct_leaders() -> void:
    var prices: Array[int] = []
    var profits: Array[int] = []
    var nights: Array[int] = []
    for kind in range(GameRules.CropKind.size()):
        var price: int = GameRules.seed_price(kind)
        prices.append(price)
        nights.append(GameRules.growth_nights(kind))
        profits.append(GameRules.sale_value(kind) - price)
        assert_gt(
            profits[kind],
            0,
            "%s must stay profitable or no niche can justify planting it"
                % GameRules.crop_display_name(kind),
        )

    # Turnip is the speed niche: strictly shortest nights, so the latest
    # still-harvestable planting day strictly leads the other crops.
    assert_lt(
        nights[GameRules.CropKind.TURNIP],
        mini(nights[GameRules.CropKind.POTATO], nights[GameRules.CropKind.PUMPKIN]),
        "Turnip must have the strictly shortest growth nights",
    )
    var latest_plant_days: Array[int] = []
    for kind in range(GameRules.CropKind.size()):
        var latest: int = GameRules.MAX_DAY - nights[kind]
        assert_eq(
            GameRules.earliest_ready_day(kind, 0, latest),
            GameRules.MAX_DAY,
            "%s planted on its latest safe day must mature for the market"
                % GameRules.crop_display_name(kind),
        )
        assert_eq(
            GameRules.earliest_ready_day(kind, 0, latest + 1),
            -1,
            "%s planted one day later must miss the market" % GameRules.crop_display_name(kind),
        )
        latest_plant_days.append(latest)
    assert_gt(
        latest_plant_days[GameRules.CropKind.TURNIP],
        latest_plant_days[GameRules.CropKind.POTATO],
        "Turnip must be plantable later than Potato",
    )
    assert_gt(
        latest_plant_days[GameRules.CropKind.TURNIP],
        latest_plant_days[GameRules.CropKind.PUMPKIN],
        "Turnip must be plantable later than Pumpkin",
    )

    # Potato is the capital niche: strictly best profit per seed per night,
    # compared with exact integer cross-products (no float drift).
    assert_gt(
        profits[GameRules.CropKind.POTATO] * prices[GameRules.CropKind.TURNIP] * nights[GameRules.CropKind.TURNIP],
        profits[GameRules.CropKind.TURNIP] * prices[GameRules.CropKind.POTATO] * nights[GameRules.CropKind.POTATO],
        "Potato must beat Turnip on profit per seed-G per night",
    )
    assert_gt(
        profits[GameRules.CropKind.POTATO] * prices[GameRules.CropKind.PUMPKIN] * nights[GameRules.CropKind.PUMPKIN],
        profits[GameRules.CropKind.PUMPKIN] * prices[GameRules.CropKind.POTATO] * nights[GameRules.CropKind.POTATO],
        "Potato must beat Pumpkin on profit per seed-G per night",
    )

    # Pumpkin is the tending niche: strictly best profit per tending stamina
    # for both watering-can states, with costs taken from the rules.
    for owned_tools in [[], [&"efficient_can"]]:
        var mode := "efficient can" if not owned_tools.is_empty() else "normal can"
        var plant_stamina := int(
            CatalogRules.effective_action_cost(GameRules.FarmingAction.SEEDS, owned_tools)["stamina"]
        )
        var water_stamina := int(
            CatalogRules.effective_action_cost(GameRules.FarmingAction.WATERING_CAN, owned_tools)["stamina"]
        )
        var harvest_stamina := int(
            CatalogRules.effective_action_cost(GameRules.FarmingAction.HANDS, owned_tools)["stamina"]
        )
        var tending_stamina: Array[int] = []
        for kind in range(GameRules.CropKind.size()):
            tending_stamina.append(plant_stamina + nights[kind] * water_stamina + harvest_stamina)
        assert_gt(
            profits[GameRules.CropKind.PUMPKIN] * tending_stamina[GameRules.CropKind.TURNIP],
            profits[GameRules.CropKind.TURNIP] * tending_stamina[GameRules.CropKind.PUMPKIN],
            "Pumpkin must beat Turnip on profit per tending stamina (%s)" % mode,
        )
        assert_gt(
            profits[GameRules.CropKind.PUMPKIN] * tending_stamina[GameRules.CropKind.POTATO],
            profits[GameRules.CropKind.POTATO] * tending_stamina[GameRules.CropKind.PUMPKIN],
            "Pumpkin must beat Potato on profit per tending stamina (%s)" % mode,
        )

func test_weather_keys_are_closed_and_exact() -> void:
    var weather_cases: Array = [
        [GameRules.Weather.SUNNY, &"sunny"],
        [GameRules.Weather.RAINY, &"rainy"],
    ]
    for case_data in weather_cases:
        assert_eq(GameRules.weather_key(case_data[0]), case_data[1])

func test_maturity_boundaries_are_exact() -> void:
    var cases: Array = [
        [GameRules.CropKind.TURNIP, 3],
        [GameRules.CropKind.POTATO, 5],
        [GameRules.CropKind.PUMPKIN, 7],
    ]
    for case_data in cases:
        var kind: int = case_data[0]
        var mature_progress: int = case_data[1]
        assert_false(GameRules.is_mature(kind, mature_progress - 1))
        assert_true(GameRules.is_mature(kind, mature_progress))

func test_visual_stage_boundaries_are_exact() -> void:
    var cases: Array = [
        [GameRules.CropKind.TURNIP, [0, 1, 2, 3]],
        [GameRules.CropKind.POTATO, [0, 0, 1, 1, 2, 3]],
        [GameRules.CropKind.PUMPKIN, [0, 0, 0, 1, 1, 2, 2, 3]],
    ]
    for case_data in cases:
        var kind: int = case_data[0]
        var expected: Array = case_data[1]
        for progress in range(expected.size()):
            assert_eq(GameRules.visual_stage(kind, progress), expected[progress])

func test_action_costs_are_exact() -> void:
    assert_eq(
        GameRules.action_cost(GameRules.FarmingAction.HOE),
        {"minutes": 30, "stamina": 3},
    )
    assert_eq(
        GameRules.action_cost(GameRules.FarmingAction.SEEDS),
        {"minutes": 20, "stamina": 1},
    )
    assert_eq(
        GameRules.action_cost(GameRules.FarmingAction.WATERING_CAN),
        {"minutes": 20, "stamina": 2},
    )
    assert_eq(
        GameRules.action_cost(GameRules.FarmingAction.HANDS),
        {"minutes": 20, "stamina": 1},
    )

func test_action_budget_accepts_exact_2200_boundary() -> void:
    assert_eq(
        GameRules.evaluate_action_budget(
            1290,
            3,
            GameRules.action_cost(GameRules.FarmingAction.HOE),
        ),
        {"ok": true, "time_minutes": 1320, "stamina": 0},
    )

func test_action_budget_checks_time_before_stamina() -> void:
    var hoe_cost: Dictionary = GameRules.action_cost(GameRules.FarmingAction.HOE)
    assert_eq(
        GameRules.evaluate_action_budget(1310, 0, hoe_cost),
        {"ok": false, "code": GameRules.CommandCode.ACTION_TOO_LATE},
    )
    assert_eq(
        GameRules.evaluate_action_budget(1290, 2, hoe_cost),
        {"ok": false, "code": GameRules.CommandCode.INSUFFICIENT_STAMINA},
    )

func test_shipment_payout_is_itemized_in_crop_order() -> void:
    assert_eq(
        GameRules.shipment_payout({&"turnip": 2, &"potato": 1, &"pumpkin": 1, &"komatsuna": 0, &"eggplant": 0, &"melon": 0}),
        {
            "lines": [
                {"crop": &"turnip", "quantity": 2, "amount": 70},
                {"crop": &"potato", "quantity": 1, "amount": 75},
                {"crop": &"pumpkin", "quantity": 1, "amount": 140},
            ],
            "total": 285,
        },
    )

func test_weather_threshold_is_exact() -> void:
    assert_eq(GameRules.weather_from_roll(0.249999), GameRules.Weather.RAINY)
    assert_eq(GameRules.weather_from_roll(0.25), GameRules.Weather.SUNNY)

func test_weather_roll_below_zero_asserts() -> void:
    GameRules.weather_from_roll(-0.001)
    assert_engine_error_count(1)

func test_weather_roll_at_one_asserts() -> void:
    GameRules.weather_from_roll(1.0)
    assert_engine_error_count(1)

func test_format_time_is_zero_padded() -> void:
    assert_eq(GameRules.format_time(0), "00:00")
    assert_eq(GameRules.format_time(360), "06:00")
    assert_eq(GameRules.format_time(1320), "22:00")

func test_earliest_ready_day_uses_remaining_growth() -> void:
    assert_eq(GameRules.earliest_ready_day(GameRules.CropKind.TURNIP, 1, 4), 6)
    assert_eq(GameRules.earliest_ready_day(GameRules.CropKind.PUMPKIN, 0, 13), -1)

func test_watering_pacing_examples_each_consume_twelve_stamina() -> void:
    var base_cost := CatalogRules.effective_action_cost(GameRules.FarmingAction.WATERING_CAN, [])
    var upgraded_cost := CatalogRules.effective_action_cost(
        GameRules.FarmingAction.WATERING_CAN, [&"efficient_can"]
    )
    assert_eq(6 * int(base_cost["stamina"]), 12)
    assert_eq(12 * int(upgraded_cost["stamina"]), 12)
