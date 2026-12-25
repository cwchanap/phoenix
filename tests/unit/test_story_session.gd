extends GutTest

## HPA-958: the session's side of chapter 1's second half — the stone, the
## three talks, the 1 June field, the season change's husks, the sunny season
## ends and the saved fields behind them.

const FIRST_OF_APRIL := 32
const MID_MAY := 76
const END_OF_MAY := 92
const FIRST_OF_JUNE := 93
const STONE := WorldContract.STONE_CELL
const FARMER := VillagerRules.VillagerId.FARMER
const HANA := VillagerRules.VillagerId.RESIDENT
const SATO := VillagerRules.VillagerId.SHOPKEEPER


func _session(roll := 0.9) -> GameSession:
    return GameSession.new(func() -> float: return roll)


## A fresh session on day `day` with `story` already played.
func _on_day(day: int, story: Dictionary = {}, roll := 0.9) -> GameSession:
    var session := _session(roll)
    var state := session.state()
    SeasonFixture.on_day(state, day)
    state["story"] = story
    assert_eq(SessionStateValidator.state_error(state), "")
    assert_true(session.restore_state(state))
    return session


func _to_town(session: GameSession) -> void:
    assert_eq(
        session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.TRAVELLED,
    )


## The day's scene closed, so the next trigger can play.
func _close(session: GameSession) -> void:
    assert_eq(session.acknowledge_scene(), GameRules.CommandCode.SCENE_ACKNOWLEDGED)


func _pending(session: GameSession) -> StringName:
    return session.snapshot()["pending_scene"]


## `crops` (farm index -> [crop key, growth]) on tilled soil.
func _plant(session: GameSession, crops: Dictionary) -> void:
    var state := session.state()
    for index in crops:
        state["farm"][index]["tilled"] = true
        state["farm"][index]["crop"] = {
            "kind": crops[index][0],
            "growth": crops[index][1],
            "dry_nights": 0,
            "watered_today": false,
        }
    assert_eq(SessionStateValidator.state_error(state), "")
    assert_true(session.restore_state(state))


## Sleeps and closes the morning's cards, the month report first.
func _sleep_and_wake(session: GameSession) -> void:
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    session.acknowledge_month_report()
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)


func test_the_stone_is_found_once_and_costs_nothing() -> void:
    var early := _on_day(FIRST_OF_APRIL - 1)
    assert_eq(early.inspect_stone(STONE), GameRules.CommandCode.NOTHING_TO_INTERACT)
    assert_eq(_pending(early), &"")

    var session := _on_day(FIRST_OF_APRIL)
    var before := session.snapshot()
    assert_eq(session.inspect_stone(STONE), GameRules.CommandCode.STONE_FOUND)
    var after := session.snapshot()
    assert_eq(after["story"], {&"s3_stone": FIRST_OF_APRIL})
    assert_eq(after["pending_scene"], &"s3_stone")
    assert_eq(after["time_minutes"], before["time_minutes"])
    assert_eq(after["stamina"], before["stamina"])
    _close(session)
    assert_eq(session.inspect_stone(STONE), GameRules.CommandCode.NOTHING_TO_INTERACT, "once")


func test_the_stone_is_only_at_its_cell_on_the_farm() -> void:
    var session := _on_day(FIRST_OF_APRIL)
    for target in [null, STONE + Vector2i.RIGHT, WorldContract.SHIPPING_CELL]:
        assert_eq(session.inspect_stone(target), GameRules.CommandCode.NOTHING_TO_INTERACT)
    _to_town(session)
    assert_eq(session.inspect_stone(STONE), GameRules.CommandCode.NOTHING_TO_INTERACT)
    assert_eq(session.snapshot()["story"], {})


func test_the_stone_waits_for_the_morning_summary() -> void:
    var session := _on_day(FIRST_OF_APRIL)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.inspect_stone(STONE), GameRules.CommandCode.DAY_SUMMARY_PENDING)


func test_gen_sans_talk_takes_the_daily_lines_place_and_gives_the_point() -> void:
    var session := _on_day(FIRST_OF_APRIL, {&"s3_stone": FIRST_OF_APRIL})
    _to_town(session)
    var first := session.talk_to(FARMER)
    assert_eq(first["code"], GameRules.CommandCode.VILLAGER_TALKED)
    assert_eq(first["lines"], [])
    assert_eq(int(first["points_gained"]), VillagerRules.TALK_POINTS)
    assert_eq(_pending(session), &"s3_gen_san")
    var gen: Dictionary = session.snapshot()["relationships"][VillagerRules.villager_key(FARMER)]
    assert_true(gen["talked_today"])
    assert_eq(int(gen["points"]), VillagerRules.TALK_POINTS)
    _close(session)

    var second := session.talk_to(FARMER)
    assert_eq(second["lines"].size(), 1, "the daily line again")
    assert_eq(int(second["points_gained"]), 0)
    assert_eq(_pending(session), &"")


func test_a_story_talk_leaves_the_close_friend_talk_for_later() -> void:
    var session := _on_day(FIRST_OF_APRIL, {&"s3_stone": FIRST_OF_APRIL})
    var state := session.state()
    var key := VillagerRules.villager_key(FARMER)
    state["relationships"][key]["points"] = 100
    assert_true(session.restore_state(state))
    _to_town(session)
    assert_false(session.talk_to(FARMER)["close_friend_sequence"])
    assert_eq(_pending(session), &"s3_gen_san")
    assert_false(session.snapshot()["relationships"][key]["close_friend_dialogue_seen"])
    _close(session)
    assert_true(session.talk_to(FARMER)["close_friend_sequence"])


func test_only_the_beats_villager_plays_it() -> void:
    var session := _on_day(FIRST_OF_APRIL, {&"s3_stone": FIRST_OF_APRIL})
    _to_town(session)
    for villager in [SATO, HANA]:
        assert_eq(session.talk_to(villager)["lines"].size(), 1)
        assert_eq(_pending(session), &"")


func test_the_cafe_waits_ten_days_after_the_stone() -> void:
    var session := _on_day(FIRST_OF_APRIL, {&"s2_harvest": 10})
    assert_eq(session.inspect_stone(STONE), GameRules.CommandCode.STONE_FOUND)
    _close(session)
    _to_town(session)
    session.talk_to(HANA)
    assert_eq(_pending(session), &"", "the cafe waits ten days after the stone")

    var state := session.state()
    SeasonFixture.on_day(state, FIRST_OF_APRIL + StoryRules.COOLDOWN_DAYS)
    state["relationships"][VillagerRules.villager_key(HANA)]["talked_today"] = false
    assert_true(session.restore_state(state))
    _to_town(session)
    session.talk_to(HANA)
    assert_eq(_pending(session), &"s35_cafe")
    assert_eq(session.snapshot()["story"][&"s35_cafe"], FIRST_OF_APRIL + 10)


func test_the_ledger_plays_to_31_may_and_not_after() -> void:
    for day in [MID_MAY, END_OF_MAY]:
        var session := _on_day(day, {&"s3_stone": FIRST_OF_APRIL})
        _to_town(session)
        session.talk_to(SATO)
        assert_eq(_pending(session), &"s4_ledger", "day %d" % day)
    for day in [MID_MAY - 1, FIRST_OF_JUNE]:
        var session := _on_day(day, {&"s3_stone": FIRST_OF_APRIL})
        _to_town(session)
        session.talk_to(SATO)
        assert_eq(_pending(session), &"", "day %d" % day)


func test_nothing_of_spring_plays_after_s5() -> void:
    var played := {&"s3_stone": FIRST_OF_APRIL, &"s5_withered": FIRST_OF_JUNE}
    var session := _on_day(FIRST_OF_JUNE + 1, played)
    _to_town(session)
    for villager in [SATO, FARMER, HANA]:
        session.talk_to(villager)
        assert_eq(_pending(session), &"")
    assert_eq(session.snapshot()["story"], played)


func test_s5_plays_walking_out_of_the_house_on_1_june_and_not_before() -> void:
    for day in [END_OF_MAY, FIRST_OF_JUNE]:
        var session := _on_day(day)
        HouseFixture.enter(session)
        assert_eq(_pending(session), &"", "walking in plays nothing of S5")
        assert_eq(session.use_door(HouseContract.DOOR_CELL), GameRules.CommandCode.DOOR_USED)
        assert_eq(_pending(session), &"s5_withered" if day == FIRST_OF_JUNE else &"")


func test_s5_follows_a_night_in_bed_once_kenji_walks_out() -> void:
    var session := _on_day(END_OF_MAY)
    HouseFixture.enter(session)
    assert_eq(session.sleep(HouseContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    session.acknowledge_month_report()
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(_pending(session), &"", "he woke indoors")
    assert_eq(session.use_door(HouseContract.DOOR_CELL), GameRules.CommandCode.DOOR_USED)
    assert_eq(_pending(session), &"s5_withered")
    assert_eq(session.snapshot()["story"][&"s5_withered"], FIRST_OF_JUNE)


func test_s5_waits_for_the_summary_after_a_market_night() -> void:
    var session := _on_day(END_OF_MAY)
    _to_town(session)
    assert_eq(session.visit_harvest_market(TownContract.MARKET_CELL), GameRules.CommandCode.MARKET_HELD)
    assert_eq(session.snapshot()["location"], GameRules.MapId.FARM)
    assert_eq(_pending(session), &"", "the month report first")
    assert_eq(session.acknowledge_month_report(), GameRules.CommandCode.MONTH_REPORT_CLOSED)
    assert_eq(_pending(session), &"", "then the morning summary")
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(_pending(session), &"s5_withered")


func test_s5_never_plays_over_a_pending_summary() -> void:
    var session := _on_day(END_OF_MAY)
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(_pending(session), &"", "the door is walked while the summary waits")


func test_s5_plays_on_a_continue_on_1_june() -> void:
    var night := _on_day(END_OF_MAY)
    HouseFixture.enter(night)
    assert_eq(night.sleep(HouseContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    var loaded := SaveFileCodec.decode(SaveFileCodec.encode(night.state()))
    var session := _session()
    assert_true(session.restore_state(loaded["state"]))
    assert_eq(session.snapshot()["location"], GameRules.MapId.FARM, "Continue wakes in the yard")
    assert_eq(_pending(session), &"")
    session.acknowledge_month_report()
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(_pending(session), &"s5_withered")


func test_the_season_change_leaves_husks_for_one_day() -> void:
    var session := _on_day(END_OF_MAY)
    _plant(session, {0: [&"turnip", 1], 3: [&"potato", 4], 5: [&"strawberry", 6]})
    _sleep_and_wake(session)
    var cells := WorldContract.farm_cells()
    var snapshot := session.snapshot()
    assert_eq(snapshot["husks"], [
        {"cell": cells[0], "kind": &"turnip", "growth": 1},
        {"cell": cells[3], "kind": &"potato", "growth": 4},
        {"cell": cells[5], "kind": &"strawberry", "growth": 6},
    ])
    assert_eq(int(snapshot["last_season_withered"]), 3)
    assert_null(snapshot["farm"][0]["crop"])

    var loaded := SaveFileCodec.decode(SaveFileCodec.encode(session.state()))
    var restored := _session()
    assert_true(restored.restore_state(loaded["state"]))
    assert_eq(restored.snapshot()["husks"], snapshot["husks"], "husks survive the save")
    assert_eq(int(restored.snapshot()["last_season_withered"]), 3)

    HouseFixture.enter(session)
    assert_eq(session.use_door(HouseContract.DOOR_CELL), GameRules.CommandCode.DOOR_USED)
    assert_eq(session.acknowledge_scene(), GameRules.CommandCode.SCENE_ACKNOWLEDGED)
    assert_eq(session.snapshot()["husks"], snapshot["husks"], "S5 on the day itself leaves them")
    _sleep_and_wake(session)
    assert_eq(session.snapshot()["husks"], [], "gone the next night")
    assert_eq(int(session.snapshot()["last_season_withered"]), 3, "S5 still knows")


func test_planting_on_a_husk_drops_it() -> void:
    var session := _on_day(END_OF_MAY)
    _plant(session, {0: [&"turnip", 1], 1: [&"turnip", 2]})
    _sleep_and_wake(session)
    var state := session.state()
    state["bag"] = {&"tomato_seeds": 1}
    state["seed_slots"] = [&"tomato_seeds", &"", &"", &"", &"", &"", &"", &""]
    state["picked_slot"] = 0
    assert_true(session.restore_state(state))
    var cells := WorldContract.farm_cells()
    assert_eq(session.plant(cells[0]), GameRules.CommandCode.CROP_PLANTED)
    assert_eq(session.snapshot()["husks"], [{"cell": cells[1], "kind": &"turnip", "growth": 2}])


func test_a_field_picked_clean_leaves_no_husks() -> void:
    var session := _on_day(END_OF_MAY)
    var state := session.state()
    state["farm"][0]["tilled"] = true
    state["last_season_withered"] = 0
    assert_true(session.restore_state(state))
    _sleep_and_wake(session)
    assert_eq(session.snapshot()["husks"], [])
    assert_eq(int(session.snapshot()["last_season_withered"]), 0)
    var lines := StoryRules.scene_lines(StoryRules.beat(&"s5_withered"), session.snapshot())
    assert_eq(String(lines[0]["text"]), "...Huh?")


func test_an_ordinary_night_leaves_the_last_season_count_alone() -> void:
    var session := _on_day(10)
    var state := session.state()
    state["last_season_withered"] = 4
    assert_true(session.restore_state(state))
    _sleep_and_wake(session)
    assert_eq(int(session.snapshot()["last_season_withered"]), 4)


func test_husks_wait_for_s5_when_1_june_was_slept_through() -> void:
    var session := _on_day(END_OF_MAY, {}, 0.0)
    _plant(session, {0: [&"turnip", 1]})
    HouseFixture.enter(session)
    assert_eq(session.sleep(HouseContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    session.acknowledge_month_report()
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(session.sleep(HouseContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.snapshot()["weather"], &"sunny", "his lines speak of dry soil")
    var husks := [{"cell": WorldContract.farm_cells()[0], "kind": &"turnip", "growth": 1}]
    assert_eq(session.snapshot()["husks"], husks)
    var loaded := SaveFileCodec.decode(SaveFileCodec.encode(session.state()))
    assert_true(_session().restore_state(loaded["state"]), "the overnight save keeps them")

    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(session.use_door(HouseContract.DOOR_CELL), GameRules.CommandCode.DOOR_USED)
    assert_eq(_pending(session), &"s5_withered")
    var snapshot := session.snapshot()
    assert_eq(snapshot["story"][&"s5_withered"], FIRST_OF_JUNE + 1)
    assert_eq(snapshot["husks"], husks, "the plants the scene speaks of")
    var lines := StoryRules.scene_lines(StoryRules.beat(&"s5_withered"), snapshot)
    assert_eq(String(lines[0]["text"]), "...Whoa.")

    assert_eq(session.acknowledge_scene(), GameRules.CommandCode.SCENE_ACKNOWLEDGED)
    assert_eq(session.snapshot()["husks"], [], "gone as the scene closes")
    assert_eq(SessionStateValidator.state_error(session.state()), "")


func test_both_ends_of_every_season_are_sunny_whatever_the_roll() -> void:
    for first in [
        SeasonFixture.SPRING_START,
        SeasonFixture.SUMMER_START,
        SeasonFixture.AUTUMN_START,
        SeasonFixture.WINTER_START,
    ]:
        var last := CalendarRules.season_end(first)
        for day in [first, last]:
            assert_eq(GameRules.weather_for_day(day, 0.0), GameRules.Weather.SUNNY, "day %d" % day)
        for day in [first + 1, last - 1]:
            assert_eq(GameRules.weather_for_day(day, 0.0), GameRules.Weather.RAINY, "day %d" % day)


func test_a_rainy_roll_is_drawn_and_still_wakes_to_a_sunny_31_may_and_1_june() -> void:
    var rolls := [0]
    var session := GameSession.new(func() -> float:
        rolls[0] += 1
        return 0.0
    )
    var state := session.state()
    SeasonFixture.on_day(state, END_OF_MAY - 2)
    assert_true(session.restore_state(state))
    var weather: Array = []
    for _night in 4:
        _sleep_and_wake(session)
        weather.append(session.snapshot()["weather"])
    assert_eq(session.snapshot()["day"], FIRST_OF_JUNE + 1)
    assert_eq(weather, [&"rainy", &"sunny", &"sunny", &"rainy"], "30 May to 2 June")
    assert_eq(rolls[0], 4, "a sunny night still draws its roll")


func test_the_month_close_keeps_the_closed_months_weather() -> void:
    var session := _on_day(31, {}, 0.0)
    var march: Array = session.snapshot()["weather_history"]
    assert_eq(session.snapshot()["last_month_weather"], [])
    _sleep_and_wake(session)
    assert_eq(session.snapshot()["last_month_weather"], march)
    assert_eq(session.snapshot()["weather_history"].size(), 1)
    _sleep_and_wake(session)
    assert_eq(session.snapshot()["last_month_weather"], march, "kept all month")
