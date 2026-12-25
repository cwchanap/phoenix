extends GutTest

func test_starter_and_day_constants_are_exact() -> void:
    assert_eq(GameRules.DAY_START_MINUTES, 360)
    assert_eq(GameRules.ACTION_CUTOFF_MINUTES, 1320)
    assert_eq(GameRules.MAX_STAMINA, 20)
    assert_eq(GameRules.RAIN_CHANCES, [0.25, 0.35, 0.3, 0.15] as Array[float])
    assert_eq(GameRules.STARTING_MONEY, 15000)
    assert_eq(GameRules.starting_seed_counts(), [3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])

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
    assert_eq(GameRules.seed_price(GameRules.CropKind.TURNIP), 2000)
    assert_eq(GameRules.sale_value(GameRules.CropKind.TURNIP), 3500)

    assert_eq(GameRules.crop_key(GameRules.CropKind.POTATO), &"potato")
    assert_eq(GameRules.crop_display_name(GameRules.CropKind.POTATO), "Potato")
    assert_eq(GameRules.growth_nights(GameRules.CropKind.POTATO), 5)
    assert_eq(GameRules.seed_price(GameRules.CropKind.POTATO), 3000)
    assert_eq(GameRules.sale_value(GameRules.CropKind.POTATO), 7500)

    assert_eq(GameRules.crop_key(GameRules.CropKind.PUMPKIN), &"pumpkin")
    assert_eq(GameRules.crop_display_name(GameRules.CropKind.PUMPKIN), "Pumpkin")
    assert_eq(GameRules.growth_nights(GameRules.CropKind.PUMPKIN), 7)
    assert_eq(GameRules.seed_price(GameRules.CropKind.PUMPKIN), 7000)
    assert_eq(GameRules.sale_value(GameRules.CropKind.PUMPKIN), 14000)

    # HPA-1339 specialty crops, sold only by Kumo Mart, then the HPA-1272
    # seasonal crops (first guesses, in the range of the others).
    var later := [
        [GameRules.CropKind.KOMATSUNA, &"komatsuna", "Komatsuna", 2, 1500, 2600],
        [GameRules.CropKind.EGGPLANT, &"eggplant", "Eggplant", 4, 4500, 8000],
        [GameRules.CropKind.MELON, &"melon", "Melon", 9, 11000, 20000],
        [GameRules.CropKind.STRAWBERRY, &"strawberry", "Strawberry", 6, 6000, 11000],
        [GameRules.CropKind.TOMATO, &"tomato", "Tomato", 4, 3000, 6000],
        [GameRules.CropKind.CORN, &"corn", "Corn", 7, 7000, 14500],
        [GameRules.CropKind.SWEET_POTATO, &"sweet_potato", "Sweet potato", 5, 3500, 8000],
        [GameRules.CropKind.DAIKON, &"daikon", "Daikon", 4, 2500, 5500],
        [GameRules.CropKind.NAPA_CABBAGE, &"napa_cabbage", "Napa cabbage", 6, 5000, 11000],
    ]
    for row in later:
        assert_eq(GameRules.crop_key(row[0]), row[1])
        assert_eq(GameRules.crop_display_name(row[0]), row[2])
        assert_eq(GameRules.growth_nights(row[0]), row[3])
        assert_eq(GameRules.seed_price(row[0]), row[4])
        assert_eq(GameRules.sale_value(row[0]), row[5])
    assert_eq(GameRules.CROP_NOTES.size(), GameRules.CropKind.size())
    assert_eq(GameRules.CROP_SEASONS.size(), GameRules.CropKind.size())
    assert_eq(GameRules.max_growth_nights(), 9)
    assert_eq(GameRules.crop_slug(GameRules.CropKind.SWEET_POTATO), "sweet-potato")
    assert_eq(GameRules.crop_slug(GameRules.CropKind.NAPA_CABBAGE), "napa-cabbage")
    assert_eq(GameRules.crop_slug(GameRules.CropKind.TURNIP), "turnip")

## The ticket's season table: two town crops and one or two Kumo Mart crops
## a season; Komatsuna is the one crop with three seasons.
func test_every_season_has_two_town_crops_and_kumo_mart_crops() -> void:
    var spring := CalendarRules.Season.SPRING
    var summer := CalendarRules.Season.SUMMER
    var autumn := CalendarRules.Season.AUTUMN
    var winter := CalendarRules.Season.WINTER
    var expected := {
        spring: [[GameRules.CropKind.TURNIP, GameRules.CropKind.POTATO], [GameRules.CropKind.KOMATSUNA, GameRules.CropKind.STRAWBERRY]],
        summer: [[GameRules.CropKind.TOMATO, GameRules.CropKind.CORN], [GameRules.CropKind.EGGPLANT, GameRules.CropKind.MELON]],
        autumn: [[GameRules.CropKind.PUMPKIN, GameRules.CropKind.SWEET_POTATO], [GameRules.CropKind.KOMATSUNA]],
        winter: [[GameRules.CropKind.DAIKON, GameRules.CropKind.NAPA_CABBAGE], [GameRules.CropKind.KOMATSUNA]],
    }
    for season in expected:
        var town: Array = []
        var kumo: Array = []
        for kind in range(GameRules.CropKind.size()):
            if not GameRules.grows_in(kind, season):
                continue
            if CatalogRules.store_for(CatalogRules.seed_item(kind)) == CatalogRules.Store.SEED_SHOP:
                town.append(kind)
            else:
                kumo.append(kind)
        assert_eq(town, expected[season][0], "town crops in %s" % CalendarRules.season_name(season))
        assert_eq(kumo, expected[season][1], "Kumo Mart crops in %s" % CalendarRules.season_name(season))
    assert_eq(GameRules.crop_seasons(GameRules.CropKind.KOMATSUNA), [spring, autumn, winter])
    for kind in range(GameRules.CropKind.size()):
        if kind != GameRules.CropKind.KOMATSUNA:
            assert_eq(GameRules.crop_seasons(kind).size(), 1, GameRules.crop_display_name(kind))

func test_grows_on_follows_the_calendar_season() -> void:
    # Day 1 is 1 March (spring); day 93 is 1 June (summer).
    assert_true(GameRules.grows_on(GameRules.CropKind.TURNIP, 1))
    assert_true(GameRules.grows_on(GameRules.CropKind.TURNIP, 92), "31 May is still spring")
    assert_false(GameRules.grows_on(GameRules.CropKind.TURNIP, 93))
    assert_true(GameRules.grows_on(GameRules.CropKind.TOMATO, 93))
    assert_false(GameRules.grows_on(GameRules.CropKind.PUMPKIN, 1))
    assert_true(GameRules.grows_on(GameRules.CropKind.DAIKON, 276), "1 December")
    assert_true(GameRules.grows_on(GameRules.CropKind.DAIKON, 365), "28 February")
    assert_false(GameRules.grows_on(GameRules.CropKind.DAIKON, 366), "1 March, Year 2")

func test_season_run_end_spans_a_crops_unbroken_seasons() -> void:
    assert_eq(GameRules.season_run_end(GameRules.CropKind.TURNIP, 1), 92, "spring ends 31 May")
    assert_eq(GameRules.season_run_end(GameRules.CropKind.TURNIP, 93), -1)
    assert_eq(GameRules.season_run_end(GameRules.CropKind.CORN, 93), 184, "summer ends 31 August")
    # Komatsuna runs on from 1 September through winter and spring to 31 May.
    assert_eq(GameRules.season_run_end(GameRules.CropKind.KOMATSUNA, 185), 365 + 92)
    assert_eq(GameRules.season_run_end(GameRules.CropKind.KOMATSUNA, 1), 92)
    assert_eq(GameRules.season_run_end(GameRules.CropKind.KOMATSUNA, 120), -1, "summer")

func test_last_planting_day_leaves_room_to_ripen() -> void:
    # Turnip takes 3 nights: planted on 28 May it is ripe on 31 May.
    assert_eq(GameRules.last_planting_day(GameRules.CropKind.TURNIP, 1), 89)
    assert_true(GameRules.can_ripen(GameRules.CropKind.TURNIP, 89))
    assert_false(GameRules.can_ripen(GameRules.CropKind.TURNIP, 90))
    assert_false(GameRules.can_ripen(GameRules.CropKind.TURNIP, 93), "out of season")
    assert_eq(GameRules.last_planting_day(GameRules.CropKind.TURNIP, 93), -1)
    # Komatsuna planted on 31 August is out of season; on 1 September it has
    # until 31 May.
    assert_false(GameRules.can_ripen(GameRules.CropKind.KOMATSUNA, 184))
    assert_true(GameRules.can_ripen(GameRules.CropKind.KOMATSUNA, 365))
    assert_true(GameRules.can_ripen(GameRules.CropKind.KOMATSUNA, 365 + 90))
    assert_false(GameRules.can_ripen(GameRules.CropKind.KOMATSUNA, 365 + 91))

## The specialty crops add choice, not a new best crop: in every season, no
## Kumo Mart crop beats every town crop of that season on profit per night
## (integer cross-products, no float drift).
func test_no_specialty_crop_beats_every_town_crop_on_profit_per_night() -> void:
    for season in CalendarRules.Season.size():
        var town: Array[int] = []
        var specialty: Array[int] = []
        for kind in range(GameRules.CropKind.size()):
            if not GameRules.grows_in(kind, season):
                continue
            var store := CatalogRules.store_for(CatalogRules.seed_item(kind))
            if store == CatalogRules.Store.SEED_SHOP:
                town.append(kind)
            else:
                specialty.append(kind)
        assert_eq(town.size(), 2)
        assert_between(specialty.size(), 1, 2)
        for kind in specialty:
            var beaten_by_town := false
            for rival in town:
                var profit := GameRules.sale_value(kind) - GameRules.seed_price(kind)
                var rival_profit := GameRules.sale_value(rival) - GameRules.seed_price(rival)
                if rival_profit * GameRules.growth_nights(kind) >= profit * GameRules.growth_nights(rival):
                    beaten_by_town = true
            assert_true(
                beaten_by_town,
                "%s must not out-earn every %s town crop per night" % [
                    GameRules.crop_display_name(kind), CalendarRules.season_name(season),
                ],
            )

func test_next_growing_season_wraps_to_next_valid_season() -> void:
    # Turnip grows in Spring only.
    assert_eq(
        GameRules.next_growing_season(GameRules.CropKind.TURNIP, 1),
        CalendarRules.Season.SPRING,
    )
    assert_eq(
        GameRules.next_growing_season(GameRules.CropKind.TURNIP, SeasonFixture.AUTUMN_START),
        CalendarRules.Season.SPRING,
    )
    # Tomato grows in Summer only.
    assert_eq(
        GameRules.next_growing_season(GameRules.CropKind.TOMATO, 1),
        CalendarRules.Season.SUMMER,
    )
    assert_eq(
        GameRules.next_growing_season(GameRules.CropKind.TOMATO, SeasonFixture.SUMMER_START),
        CalendarRules.Season.SUMMER,
        "when queried in its only growing season it wraps back to that season",
    )
    # Komatsuna grows in Spring, Autumn, and Winter.
    assert_eq(
        GameRules.next_growing_season(GameRules.CropKind.KOMATSUNA, SeasonFixture.SUMMER_START),
        CalendarRules.Season.AUTUMN,
    )
    assert_eq(
        GameRules.next_growing_season(GameRules.CropKind.KOMATSUNA, SeasonFixture.WINTER_START),
        CalendarRules.Season.SPRING,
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

    # Turnip is the speed niche: strictly shortest nights, so it turns over
    # fastest between two monthly markets.
    assert_lt(
        nights[GameRules.CropKind.TURNIP],
        mini(nights[GameRules.CropKind.POTATO], nights[GameRules.CropKind.PUMPKIN]),
        "Turnip must have the strictly shortest growth nights",
    )

    # Potato is the capital niche: strictly best profit per seed per night,
    # compared with exact integer cross-products (no float drift).
    assert_gt(
        profits[GameRules.CropKind.POTATO] * prices[GameRules.CropKind.TURNIP] * nights[GameRules.CropKind.TURNIP],
        profits[GameRules.CropKind.TURNIP] * prices[GameRules.CropKind.POTATO] * nights[GameRules.CropKind.POTATO],
        "Potato must beat Turnip on profit per seed-yen per night",
    )
    assert_gt(
        profits[GameRules.CropKind.POTATO] * prices[GameRules.CropKind.PUMPKIN] * nights[GameRules.CropKind.PUMPKIN],
        profits[GameRules.CropKind.PUMPKIN] * prices[GameRules.CropKind.POTATO] * nights[GameRules.CropKind.POTATO],
        "Potato must beat Pumpkin on profit per seed-yen per night",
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

func test_shipment_payout_is_itemized_in_table_order() -> void:
    assert_eq(
        ItemRules.shipment_payout({&"charcoal": 2, &"turnip": 2, &"potato": 1, &"pumpkin": 1, &"komatsuna": 0}),
        {
            "lines": [
                {"item": &"turnip", "quantity": 2, "amount": 7000},
                {"item": &"potato", "quantity": 1, "amount": 7500},
                {"item": &"pumpkin", "quantity": 1, "amount": 14000},
                {"item": &"charcoal", "quantity": 2, "amount": 9000},
            ],
            "total": 37500,
        },
    )

func test_weather_threshold_is_exact_in_every_season() -> void:
    var spring := CalendarRules.Season.SPRING
    assert_eq(GameRules.weather_from_roll(0.249999, spring), GameRules.Weather.RAINY)
    assert_eq(GameRules.weather_from_roll(0.25, spring), GameRules.Weather.SUNNY)
    var summer := CalendarRules.Season.SUMMER
    assert_eq(GameRules.weather_from_roll(0.349999, summer), GameRules.Weather.RAINY)
    assert_eq(GameRules.weather_from_roll(0.35, summer), GameRules.Weather.SUNNY)
    var autumn := CalendarRules.Season.AUTUMN
    assert_eq(GameRules.weather_from_roll(0.299999, autumn), GameRules.Weather.RAINY)
    assert_eq(GameRules.weather_from_roll(0.3, autumn), GameRules.Weather.SUNNY)
    var winter := CalendarRules.Season.WINTER
    assert_eq(GameRules.weather_from_roll(0.149999, winter), GameRules.Weather.RAINY)
    assert_eq(GameRules.weather_from_roll(0.15, winter), GameRules.Weather.SUNNY)

func test_weather_roll_below_zero_asserts() -> void:
    GameRules.weather_from_roll(-0.001, CalendarRules.Season.SPRING)
    assert_engine_error_count(1)

func test_weather_roll_at_one_asserts() -> void:
    GameRules.weather_from_roll(1.0, CalendarRules.Season.SPRING)
    assert_engine_error_count(1)

func test_format_time_is_zero_padded() -> void:
    assert_eq(GameRules.format_time(0), "00:00")
    assert_eq(GameRules.format_time(360), "06:00")
    assert_eq(GameRules.format_time(1320), "22:00")

func test_earliest_ready_day_uses_remaining_growth() -> void:
    assert_eq(GameRules.earliest_ready_day(GameRules.CropKind.TURNIP, 1, 4), 6)
    # No season end caps it: the year runs on.
    assert_eq(GameRules.earliest_ready_day(GameRules.CropKind.PUMPKIN, 0, 13), 20)
    assert_eq(GameRules.earliest_ready_day(GameRules.CropKind.MELON, 0, 360), 369)

func test_watering_pacing_examples_each_consume_twelve_stamina() -> void:
    var base_cost := CatalogRules.effective_action_cost(GameRules.FarmingAction.WATERING_CAN, [])
    var upgraded_cost := CatalogRules.effective_action_cost(
        GameRules.FarmingAction.WATERING_CAN, [&"efficient_can"]
    )
    assert_eq(6 * int(base_cost["stamina"]), 12)
    assert_eq(12 * int(upgraded_cost["stamina"]), 12)
