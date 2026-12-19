extends GutTest

func test_tutorial_table_is_exact_and_unique() -> void:
    var expected := [
        {"id": &"farm_basics", "code": GameRules.CommandCode.SOIL_TILLED},
        {"id": &"plant", "code": GameRules.CommandCode.CROP_PLANTED},
        {"id": &"water", "code": GameRules.CommandCode.CROP_WATERED},
        {"id": &"sleep", "code": GameRules.CommandCode.DAY_ADVANCED},
        {"id": &"talk", "code": GameRules.CommandCode.VILLAGER_TALKED},
        {"id": &"buy_seeds", "code": GameRules.CommandCode.SEEDS_PURCHASED},
        {"id": &"harvest", "code": GameRules.CommandCode.CROP_HARVESTED},
        {"id": &"shipping", "code": GameRules.CommandCode.ITEMS_SHIPPED},
        {"id": &"gift", "code": GameRules.CommandCode.CROP_GIFTED},
    ]

    assert_eq(ContentRules.TUTORIALS.size(), expected.size())
    var seen_ids: Dictionary = {}
    var seen_codes: Dictionary = {}
    for index in expected.size():
        var definition: Dictionary = ContentRules.TUTORIALS[index]
        var id: StringName = definition["id"]
        var code: int = definition["completed_by"]
        assert_eq(id, expected[index]["id"])
        assert_eq(code, expected[index]["code"])
        assert_ne(String(definition["title"]), "")
        assert_ne(String(definition["body"]), "")
        assert_false(seen_ids.has(id), "duplicate tutorial id %s" % id)
        assert_false(seen_codes.has(code), "duplicate tutorial completion code %s" % code)
        seen_ids[id] = true
        seen_codes[code] = true
    assert_eq(seen_ids.size(), expected.size())
    assert_eq(seen_codes.size(), expected.size())

func test_farm_basics_copy_pins_green_red_target_preview() -> void:
    assert_eq(
        String(ContentRules.TUTORIALS[0]["body"]),
        "Face a farm diamond. Green means ready; red means blocked. Press Space to till.",
    )

func test_tutorial_helpers_derive_from_the_table() -> void:
    var expected_ids: Array[StringName] = []
    for definition in ContentRules.TUTORIALS:
        expected_ids.append(definition["id"])
        assert_eq(
            ContentRules.tutorial_for_code(definition["completed_by"]),
            definition["id"],
        )

    assert_eq(ContentRules.tutorial_keys(), expected_ids)
    var progress := ContentRules.initial_tutorial_progress()
    assert_eq(progress.size(), expected_ids.size())
    for id in expected_ids:
        assert_true(progress.has(id))
        assert_false(progress[id])
    assert_eq(ContentRules.tutorial_for_code(GameRules.CommandCode.SEED_SELECTED), &"")

## HPA-1271: the diary keeps its fourteen authored entries, then stops.
func test_diary_lines_pin_one_nonempty_line_for_each_of_the_first_fourteen_days() -> void:
    assert_eq(ContentRules.DIARY_LINES.size(), 14)
    for day in range(1, 15):
        assert_ne(ContentRules.diary_line(day).strip_edges(), "", "day %d has no diary line" % day)

func test_diary_line_maps_the_first_and_last_entry() -> void:
    assert_eq(ContentRules.diary_line(1), "No stand-up. No sprint. Just an enormous field and me.")
    assert_eq(
        ContentRules.diary_line(14),
        "Whatever happens at the market, this is the first thing I chose for myself.",
    )

func test_diary_line_is_empty_outside_the_authored_entries() -> void:
    for day in [0, -5, 15, 31, 99]:
        assert_eq(ContentRules.diary_line(day), "", "day %d" % day)

func test_tool_and_order_codes_complete_no_tutorial() -> void:
    for code in [
        GameRules.CommandCode.TOOL_BOUGHT,
        GameRules.CommandCode.TOOL_ALREADY_OWNED,
        GameRules.CommandCode.ORDER_PLACED,
        GameRules.CommandCode.NOT_SOLD_HERE,
        GameRules.CommandCode.MARKET_HELD,
        GameRules.CommandCode.MONTH_REPORT_CLOSED,
    ]:
        assert_eq(ContentRules.tutorial_for_code(code), &"")

func _fresh_snapshot() -> Dictionary:
    var snapshot := GameSession.new().snapshot()
    snapshot["intro_acknowledged"] = true
    snapshot["tutorial"] = ContentRules.initial_tutorial_progress()
    return snapshot

func _complete(snapshot: Dictionary, ids: Array[StringName]) -> void:
    for id in ids:
        snapshot["tutorial"][id] = true

func _plant_crop(snapshot: Dictionary, growth: int, watered_today: bool) -> void:
    var tile: Dictionary = snapshot["farm"][0]
    tile["tilled"] = true
    tile["crop"] = {
        "kind": &"turnip",
        "growth": growth,
        "watered_today": watered_today,
    }

func test_first_prompt_after_intro_is_farm_basics() -> void:
    var snapshot := _fresh_snapshot()
    var prompt := ContentRules.next_tutorial_prompt(snapshot)
    assert_eq(prompt["id"], &"farm_basics")
    assert_eq(prompt["title"], "Prepare the field")
    assert_ne(String(prompt["body"]), "")

    snapshot["intro_acknowledged"] = false
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {})

func test_plant_prompt_requires_tilled_empty_soil_and_a_seed() -> void:
    var snapshot := _fresh_snapshot()
    _complete(snapshot, [&"farm_basics"])
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {})

    var tile: Dictionary = snapshot["farm"][0]
    tile["tilled"] = true
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"plant")

    snapshot["seeds"] = {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {})

    snapshot["seeds"] = {&"turnip": 1, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    _plant_crop(snapshot, 0, false)
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"water")

func test_plant_prompt_waits_for_a_seed_that_grows_today() -> void:
    var snapshot := _fresh_snapshot()
    _complete(snapshot, [&"farm_basics"])
    snapshot["farm"][0]["tilled"] = true
    snapshot["day"] = SeasonFixture.SUMMER_START
    snapshot["seeds"] = {&"turnip": 3, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {}, "turnips do not grow in summer")

    snapshot["seeds"][&"tomato"] = 1
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"plant")

func test_water_prompt_requires_sunny_immature_unwatered_crop() -> void:
    var snapshot := _fresh_snapshot()
    _complete(snapshot, [&"farm_basics", &"plant"])
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {})

    _plant_crop(snapshot, 0, false)
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"water")

    _plant_crop(snapshot, 0, true)
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"sleep")

    snapshot["weather"] = &"rainy"
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"sleep")

    snapshot["weather"] = &"sunny"
    _plant_crop(snapshot, 3, false)
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"harvest")

func test_sleep_prompt_follows_watered_or_rainy_immature_crop() -> void:
    var snapshot := _fresh_snapshot()
    _complete(snapshot, [&"farm_basics", &"plant", &"water"])
    _plant_crop(snapshot, 0, false)
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {})

    _plant_crop(snapshot, 0, true)
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"sleep")

    snapshot["weather"] = &"rainy"
    _plant_crop(snapshot, 0, false)
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"sleep")

func test_buy_seeds_prompt_is_day_two_plus() -> void:
    var snapshot := _fresh_snapshot()
    _complete(snapshot, [&"farm_basics", &"plant", &"water", &"sleep", &"talk"])
    snapshot["day"] = 1
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {})

    snapshot["day"] = 2
    assert_eq(
        ContentRules.next_tutorial_prompt(snapshot),
        {},
        "a funded Day 2 player still on the farm gets no Reinvest card",
    )

    snapshot["location"] = GameRules.MapId.TOWN
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"buy_seeds")

    snapshot["money"] = GameRules.seed_price(GameRules.CropKind.TURNIP) - 1
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {})

    snapshot["money"] = GameRules.seed_price(GameRules.CropKind.TURNIP)
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"buy_seeds")

    snapshot["location"] = GameRules.MapId.FARM
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {})

func test_talk_and_gift_prompts_are_town_only() -> void:
    var snapshot := _fresh_snapshot()
    _complete(snapshot, [&"farm_basics", &"plant", &"water", &"sleep"])
    snapshot["day"] = 2
    snapshot["harvested"] = {&"turnip": 1, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    assert_eq(
        ContentRules.next_tutorial_prompt(snapshot)["id"],
        &"shipping",
        "on the farm only the shipping card is relevant",
    )
    _complete(snapshot, [&"buy_seeds", &"harvest", &"shipping"])
    assert_eq(
        ContentRules.next_tutorial_prompt(snapshot),
        {},
        "farm location keeps talk and gift cards hidden",
    )

    snapshot["location"] = GameRules.MapId.TOWN
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"talk")

    _complete(snapshot, [&"talk"])
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"gift")

    snapshot["harvested"] = {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {})

func test_farm_prompts_hide_in_town_and_resurface_on_the_farm() -> void:
    var snapshot := _fresh_snapshot()
    snapshot["day"] = 2
    snapshot["location"] = GameRules.MapId.TOWN
    assert_eq(
        ContentRules.next_tutorial_prompt(snapshot)["id"],
        &"talk",
        "an incomplete farm card must not shadow eligible town guidance",
    )

    snapshot["location"] = GameRules.MapId.FARM
    assert_eq(
        ContentRules.next_tutorial_prompt(snapshot)["id"],
        &"farm_basics",
        "the farm card stays incomplete and resurfaces on the farm",
    )

    _complete(snapshot, [&"farm_basics", &"plant", &"water", &"sleep", &"talk", &"buy_seeds"])
    _plant_crop(snapshot, 3, false)
    snapshot["harvested"] = {&"turnip": 1, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    snapshot["location"] = GameRules.MapId.TOWN
    assert_eq(
        ContentRules.next_tutorial_prompt(snapshot)["id"],
        &"gift",
        "town gift guidance still surfaces over farm-only harvest and shipping",
    )

    snapshot["location"] = GameRules.MapId.FARM
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"harvest")

    _complete(snapshot, [&"harvest"])
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"shipping")

func test_harvest_prompt_requires_a_mature_crop() -> void:
    var snapshot := _fresh_snapshot()
    _complete(snapshot, [
        &"farm_basics",
        &"plant",
        &"water",
        &"sleep",
        &"buy_seeds",
    ])
    _plant_crop(snapshot, 2, false)
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {})

    _plant_crop(snapshot, 3, false)
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"harvest")

func test_shipping_prompt_requires_harvested_inventory() -> void:
    var snapshot := _fresh_snapshot()
    _complete(snapshot, [
        &"farm_basics",
        &"plant",
        &"water",
        &"sleep",
        &"buy_seeds",
        &"harvest",
    ])
    snapshot["harvested"] = {&"turnip": 0, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {})

    snapshot["harvested"] = {&"turnip": 1, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0}
    assert_eq(ContentRules.next_tutorial_prompt(snapshot)["id"], &"shipping")

    _complete(snapshot, [&"shipping"])
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {})

func test_excluded_ids_are_skipped_without_mutating_completion() -> void:
    var snapshot := _fresh_snapshot()
    _complete(snapshot, [&"farm_basics", &"plant", &"water", &"sleep"])
    snapshot["day"] = 2
    var progress_before: Dictionary = snapshot["tutorial"].duplicate(true)

    var prompt := ContentRules.next_tutorial_prompt(snapshot, [&"buy_seeds"])
    assert_ne(prompt.get("id", &""), &"buy_seeds")
    assert_eq(prompt, {})
    assert_eq(snapshot["tutorial"], progress_before)
    assert_false(snapshot["tutorial"][&"buy_seeds"])

func test_no_relevant_incomplete_prompt_returns_empty() -> void:
    var snapshot := _fresh_snapshot()
    _complete(snapshot, ContentRules.tutorial_keys())
    assert_eq(ContentRules.next_tutorial_prompt(snapshot), {})

func _counts(values: Array) -> Dictionary:
    var result := {}
    for kind in GameRules.CropKind.size():
        result[GameRules.crop_key(kind)] = values[kind] if kind < values.size() else 0
    return result

func _result_for(
    shipped: Array,
    points: Array,
    shipped_before: Array = [0, 0, 0],
) -> Dictionary:
    return ContentRules.build_month_report({
        "pending_morning_summary": {
            "completed_day": 31,
            "next_day": 32,
            "month_shipped": _counts(shipped),
        },
        "shipped": _counts(shipped_before),
        "money": 15000,
        "relationships": {
            &"shopkeeper": {"points": points[0]},
            &"farmer": {"points": points[1]},
            &"resident": {"points": points[2]},
        },
    })

func test_month_report_tier_boundaries() -> void:
    # 2 potatoes = ¥15,000 -> Promising
    assert_eq(_result_for([0, 2, 0], [0, 0, 0])["tier"], &"promising_farmer")

    # 4 potatoes = ¥30,000 but no Close Friend -> still Promising
    assert_eq(_result_for([0, 4, 0], [0, 0, 0])["tier"], &"promising_farmer")

    # ¥30,000 + Close Friend -> Heart
    assert_eq(
        _result_for([0, 4, 0], [0, 0, VillagerRules.CLOSE_FRIEND_POINTS])["tier"],
        &"heart_of_harvest",
    )

    # Friend alone -> Promising
    assert_eq(
        _result_for([0, 0, 0], [VillagerRules.FRIEND_POINTS, 0, 0])["tier"],
        &"promising_farmer",
    )

    # Below both boundaries -> New Beginning
    assert_eq(_result_for([0, 1, 0], [0, 0, 0])["tier"], &"new_beginning")

func test_month_report_totals_count_only_this_month() -> void:
    var result := _result_for([1, 2, 0], [0, 0, 0])
    assert_eq(result["shipped_count"], 3)
    assert_eq(
        result["shipped_value"],
        GameRules.sale_value(GameRules.CropKind.TURNIP)
            + 2 * GameRules.sale_value(GameRules.CropKind.POTATO),
    )
    assert_eq(result["final_money"], 15000)
    assert_eq(result["market_day"], 31)
    assert_eq(result["next_day"], 32)

    # Lifetime shipments from earlier months do not score this month.
    assert_eq(
        _result_for([0, 2, 0], [0, 0, 0]),
        _result_for([0, 2, 0], [0, 0, 0], [5, 5, 5]),
    )

func test_month_report_titles_and_closest_villager_summary() -> void:
    assert_eq(_result_for([0, 0, 0], [0, 0, 0])["title"], "New Beginning")
    assert_eq(_result_for([0, 2, 0], [0, 0, 0])["title"], "Promising Farmer")
    assert_eq(
        _result_for([0, 4, 0], [0, 0, VillagerRules.CLOSE_FRIEND_POINTS])["title"],
        "Heart of the Harvest",
    )

    # The strongest relationship names the closest-villager summary.
    var result := _result_for([0, 0, 0], [0, 0, VillagerRules.CLOSE_FRIEND_POINTS])
    assert_eq(result["villager"], "Hana")

func test_result_tiers_cover_the_three_exact_titles_and_epilogues() -> void:
    var expected := {
        &"new_beginning": {
            "title": "New Beginning",
            "epilogue": "The lottery bought the land. Choosing to stay is a different kind of win.",
        },
        &"promising_farmer": {
            "title": "Promising Farmer",
            "epilogue": "The days are finally finding their rhythm. For once, success needs no deployment.",
        },
        &"heart_of_harvest": {
            "title": "Heart of the Harvest",
            "epilogue": "The field grew crops. The friendships made it feel like home.",
        },
    }
    assert_eq(ContentRules.RESULT_TIERS.size(), expected.size())
    for tier in expected:
        var definition: Dictionary = ContentRules.RESULT_TIERS.get(tier, {})
        assert_eq(definition.size(), 2, "%s carries only title and epilogue" % tier)
        assert_eq(definition.get("title", ""), expected[tier]["title"], "%s title" % tier)
        assert_eq(definition.get("epilogue", ""), expected[tier]["epilogue"], "%s epilogue" % tier)

func test_month_report_reads_the_tier_title_and_epilogue_from_the_table() -> void:
    var cases := [
        {"shipped": [0, 1, 0], "points": [0, 0, 0], "tier": &"new_beginning"},
        {"shipped": [0, 2, 0], "points": [0, 0, 0], "tier": &"promising_farmer"},
        {
            "shipped": [0, 4, 0],
            "points": [0, 0, VillagerRules.CLOSE_FRIEND_POINTS],
            "tier": &"heart_of_harvest",
        },
    ]
    for case in cases:
        var result := _result_for(case["shipped"], case["points"])
        assert_eq(result["title"], ContentRules.RESULT_TIERS[case["tier"]]["title"])
        assert_eq(result["epilogue"], ContentRules.RESULT_TIERS[case["tier"]]["epilogue"])

func test_month_report_carries_every_villager_level_and_line() -> void:
    # Mixed final levels: one Close Friend, one Friend, one Stranger.
    var points := [
        VillagerRules.CLOSE_FRIEND_POINTS,
        VillagerRules.FRIEND_POINTS,
        0,
    ]
    var result := _result_for([0, 4, 0], points)
    var villagers: Dictionary = result["villagers"]
    assert_eq(villagers.size(), VillagerRules.VILLAGER_KEYS.size())
    for id in range(VillagerRules.VillagerId.size()):
        var villager: Dictionary = villagers[VillagerRules.villager_key(id)]
        var level: VillagerRules.RelationshipLevel = VillagerRules.relationship_level(points[id])
        assert_eq(villager["name"], VillagerRules.display_name(id))
        assert_eq(villager["level"], VillagerRules.relationship_key(level))
        assert_eq(villager["line"], VillagerRules.FINALE_LINES[id][level])

func _prologue_texts() -> Array[String]:
    var texts: Array[String] = []
    for scene in ContentRules.PROLOGUE_SCENES:
        for line in scene["lines"]:
            texts.append(line["text"])
    return texts

func _is_legal_villager(id: int) -> bool:
    return id == -1 or (id >= 0 and id < VillagerRules.VillagerId.size())

func test_prologue_has_six_scenes_with_the_approved_line_counts() -> void:
    var counts: Array[int] = []
    for scene in ContentRules.PROLOGUE_SCENES:
        counts.append(scene["lines"].size())
    var expected: Array[int] = [7, 10, 20, 12, 6, 3]
    assert_eq(counts, expected)
    assert_eq(_prologue_texts().size(), 58)

func test_prologue_scene_flags_and_backgrounds_exist() -> void:
    var nights: Array[bool] = []
    var trucks: Array[bool] = []
    for scene in ContentRules.PROLOGUE_SCENES:
        nights.append(scene["night"])
        trucks.append((scene["motion"] as Dictionary).has("truck"))
        assert_true(ResourceLoader.exists(scene["background"]), scene["background"])
    var expected_nights: Array[bool] = [false, false, false, true, true, false]
    var expected_trucks: Array[bool] = [false, false, true, false, false, false]
    assert_eq(nights, expected_nights)
    assert_eq(trucks, expected_trucks)

func test_prologue_kinds_and_villagers_are_legal() -> void:
    for scene in ContentRules.PROLOGUE_SCENES:
        assert_true(_is_legal_villager(scene["portrait"]), "portrait %s" % scene["portrait"])
        for line in scene["lines"]:
            var kind: int = line["kind"]
            assert_true(kind >= 0 and kind < ContentRules.LineKind.size(), "kind %d" % kind)
            if kind == ContentRules.LineKind.DIALOGUE:
                assert_true(_is_legal_villager(line.get("villager", -2)), line["text"])
            else:
                assert_false(line.has("villager"), line["text"])

func test_prologue_copy_pins_the_fixed_gameplay_facts() -> void:
    var texts := _prologue_texts()
    var seeds: int = GameRules.starting_seed_counts()[GameRules.CropKind.TURNIP]
    assert_eq(GameRules.TRAVEL_MINUTES, 30)
    assert_true(texts[33].contains("%d minutes" % GameRules.TRAVEL_MINUTES), "line 34 drive time")
    assert_true(texts[34].contains("last day of every month"), "line 35 market day")
    assert_eq(CalendarRules.month_length(CalendarRules.FIRST_MONTH) - 1, 30)
    assert_true(texts[57].contains("end of March"), "line 58 first market")
    assert_true(texts[57].contains("Thirty days"), "line 58 days from 1 March")
    assert_eq(String(ContentRules.PROLOGUE_SCENES[5]["tag"]), "1 March · 06:00")
    assert_eq(GameRules.ACTION_CUTOFF_MINUTES, 22 * 60)
    assert_true(texts[35].contains("22:00"), "line 36 farming cutoff")
    assert_true(texts[41].contains("morning"), "line 42 overnight shipping")
    assert_eq(GameRules.STARTING_MONEY, 15000)
    assert_eq(seeds, 3)
    assert_true(texts[42].contains("%d packs of Turnip seeds" % seeds), "line 43 starter seeds")

func test_prologue_dialogue_speaker_is_kenji_or_the_scene_portrait() -> void:
    for scene in ContentRules.PROLOGUE_SCENES:
        for line in scene["lines"]:
            if line["kind"] != ContentRules.LineKind.DIALOGUE:
                continue
            var villager: int = line.get("villager", -2)
            assert_true(villager == -1 or villager == scene["portrait"], line["text"])

## HPA-992: the market's dry-crop count is the crops that would dry out if the
## day ended now: immature, unwatered, and never on a rainy day.
func test_dry_crop_count_counts_immature_unwatered_crops() -> void:
    var snapshot := _fresh_snapshot()
    assert_eq(ContentRules.dry_crop_count(snapshot), 0, "nothing planted")
    for cell in 4:
        var tile: Dictionary = snapshot["farm"][cell]
        tile["tilled"] = true
        tile["crop"] = {"kind": &"turnip", "growth": 0, "watered_today": false}
    assert_eq(ContentRules.dry_crop_count(snapshot), 4, "four dry crops")
    snapshot["farm"][1]["crop"]["watered_today"] = true
    assert_eq(ContentRules.dry_crop_count(snapshot), 3, "a watered crop is not dry")
    for cell in 4:
        snapshot["farm"][cell]["crop"]["watered_today"] = true
    assert_eq(ContentRules.dry_crop_count(snapshot), 0, "every crop watered")

func test_dry_crop_count_skips_crops_the_new_season_clears() -> void:
    # 30 November, a market day: tomorrow is the first of winter, so the
    # unwatered pumpkin (autumn only) is cleared before water is checked.
    var snapshot := _fresh_snapshot()
    snapshot["day"] = SeasonFixture.WINTER_START - 1
    assert_true(CalendarRules.is_season_start(int(snapshot["day"]) + 1))
    for cell in 2:
        snapshot["farm"][cell]["tilled"] = true
    snapshot["farm"][0]["crop"] = {"kind": &"pumpkin", "growth": 0, "watered_today": false}
    snapshot["farm"][1]["crop"] = {"kind": &"komatsuna", "growth": 0, "watered_today": false}
    assert_eq(ContentRules.dry_crop_count(snapshot), 1, "only the komatsuna can still be saved")
    snapshot["farm"][1]["crop"]["watered_today"] = true
    assert_eq(ContentRules.dry_crop_count(snapshot), 0, "watering it clears the warning")
    # Any other day, the same pumpkin is a crop that needs water.
    snapshot["day"] = SeasonFixture.WINTER_START - 2
    assert_eq(ContentRules.dry_crop_count(snapshot), 1, "mid-season the pumpkin counts")

func test_dry_crop_count_skips_ripe_crops_and_rainy_days() -> void:
    var snapshot := _fresh_snapshot()
    _plant_crop(snapshot, 0, false)
    snapshot["farm"][1]["tilled"] = true
    snapshot["farm"][1]["crop"] = {
        "kind": &"turnip",
        "growth": GameRules.growth_nights(GameRules.CropKind.TURNIP),
        "watered_today": false,
    }
    assert_eq(ContentRules.dry_crop_count(snapshot), 1, "a ripe crop never dries out")
    snapshot["weather"] = &"rainy"
    assert_eq(ContentRules.dry_crop_count(snapshot), 0, "the rain waters every crop")
    assert_eq(ContentRules.dry_crop_count({}), 0, "a snapshot without a farm has nothing dry")
