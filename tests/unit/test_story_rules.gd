extends GutTest
## HPA-957: the story beat table — the chapter-1 rows, the prerequisites the
## table can carry, and the helpers the phone, HUD and scene read.

const EVENING_S1 := 18 * 60
const EVENING_S2 := 21 * 60
const FIRST_OF_APRIL := 32
const MID_MAY := 76
const END_OF_MAY := 92
const FIRST_OF_JUNE := 93


func test_the_beats_sit_in_table_order() -> void:
    var expected: Array[StringName] = [
        &"s1_chat", &"s2_harvest", &"s2_chat", &"s3_stone", &"s3_gen_san", &"s35_cafe",
        &"s4_ledger", &"s5_withered",
    ]
    assert_eq(StoryRules.ids(), expected)
    var s1: Dictionary = StoryRules.BEATS[0]
    var scene: Dictionary = StoryRules.BEATS[1]
    var s2: Dictionary = StoryRules.BEATS[2]
    assert_eq(s1["id"], &"s1_chat")
    assert_eq(s1["kind"], StoryRules.Kind.CHAT)
    assert_eq(s1["trigger"], StoryRules.Trigger.EVENING)
    assert_eq(int(s1["minutes"]), EVENING_S1)
    assert_eq(int(s1["chapter"]), 1)
    assert_true((s1["after"] as Array).is_empty())
    assert_eq(scene["id"], &"s2_harvest")
    assert_eq(scene["kind"], StoryRules.Kind.SCENE)
    assert_eq(scene["trigger"], StoryRules.Trigger.CROP_HARVESTED)
    assert_eq(int(scene["crop"]), GameRules.CropKind.TURNIP)
    assert_eq(int(scene["chapter"]), 1)
    assert_true((scene["after"] as Array).is_empty())
    assert_eq(s2["id"], &"s2_chat")
    assert_eq(s2["kind"], StoryRules.Kind.CHAT)
    assert_eq(s2["trigger"], StoryRules.Trigger.EVENING)
    assert_eq(int(s2["minutes"]), EVENING_S2)
    assert_eq(int(s2["chapter"]), 1)
    assert_eq(s2["after"], [&"s2_harvest"])
    assert_eq(StoryRules.beat(&"s2_chat"), s2)


func test_s1_is_due_at_18_00_not_before_and_only_on_its_trigger() -> void:
    assert_false(
        StoryRules.is_due(StoryRules.beat(&"s1_chat"), StoryRules.Trigger.EVENING, EVENING_S1 - 1, {}, 1),
        "17:59 is too early",
    )
    assert_true(StoryRules.is_due(StoryRules.beat(&"s1_chat"), StoryRules.Trigger.EVENING, EVENING_S1, {}, 1))
    assert_false(
        StoryRules.is_due(StoryRules.beat(&"s1_chat"), StoryRules.Trigger.CROP_HARVESTED, GameRules.CropKind.TURNIP, {}, 1),
        "a chat is not a harvest beat",
    )


func test_s2_harvest_is_due_for_a_turnip_not_a_potato() -> void:
    assert_true(StoryRules.is_due(StoryRules.beat(&"s2_harvest"), StoryRules.Trigger.CROP_HARVESTED, GameRules.CropKind.TURNIP, {}, 1))
    assert_false(StoryRules.is_due(StoryRules.beat(&"s2_harvest"), StoryRules.Trigger.CROP_HARVESTED, GameRules.CropKind.POTATO, {}, 1))


func test_a_played_beat_is_never_due_again() -> void:
    var played := {&"s1_chat": 1, &"s2_harvest": 2, &"s2_chat": 4}
    assert_false(StoryRules.is_due(StoryRules.beat(&"s1_chat"), StoryRules.Trigger.EVENING, EVENING_S1, played, 2))
    assert_false(StoryRules.is_due(StoryRules.beat(&"s2_harvest"), StoryRules.Trigger.CROP_HARVESTED, GameRules.CropKind.TURNIP, played, 3))
    assert_false(StoryRules.is_due(StoryRules.beat(&"s2_chat"), StoryRules.Trigger.EVENING, EVENING_S2, played, 5))


func test_after_requires_every_prior_beat_to_have_played() -> void:
    var beat: Dictionary = {
        "id": &"late_chat", "kind": StoryRules.Kind.CHAT, "chapter": 1,
        "trigger": StoryRules.Trigger.EVENING, "minutes": EVENING_S2,
        "after": [&"early_beat"],
    }
    assert_false(StoryRules.is_due(beat, StoryRules.Trigger.EVENING, EVENING_S2, {}, 5))
    assert_false(StoryRules.is_due(beat, StoryRules.Trigger.EVENING, EVENING_S2, {&"other_beat": 2}, 5))
    assert_true(StoryRules.is_due(beat, StoryRules.Trigger.EVENING, EVENING_S2, {&"early_beat": 2}, 5))


func test_from_day_waits_for_the_first_running_day() -> void:
    var beat: Dictionary = {
        "id": &"late_arrival", "kind": StoryRules.Kind.CHAT, "chapter": 1,
        "trigger": StoryRules.Trigger.EVENING, "minutes": EVENING_S1,
        "from_day": 5,
    }
    assert_false(StoryRules.is_due(beat, StoryRules.Trigger.EVENING, EVENING_S1, {}, 4))
    assert_true(StoryRules.is_due(beat, StoryRules.Trigger.EVENING, EVENING_S1, {}, 5))


func test_seasons_holds_the_beat_to_its_seasons() -> void:
    var beat: Dictionary = {
        "id": &"summer_chat", "kind": StoryRules.Kind.CHAT, "chapter": 1,
        "trigger": StoryRules.Trigger.EVENING, "minutes": EVENING_S1,
        "seasons": [CalendarRules.Season.SUMMER],
    }
    assert_true(StoryRules.is_due(beat, StoryRules.Trigger.EVENING, EVENING_S1, {}, 93), "1 June is summer")
    assert_false(StoryRules.is_due(beat, StoryRules.Trigger.EVENING, EVENING_S1, {}, 1), "1 March is spring")


func test_cooldown_waits_ten_days_after_the_last_beat_that_played() -> void:
    var beat: Dictionary = {
        "id": &"again", "kind": StoryRules.Kind.CHAT, "chapter": 1,
        "trigger": StoryRules.Trigger.EVENING, "minutes": EVENING_S1,
        "cooldown": true,
    }
    assert_false(StoryRules.is_due(beat, StoryRules.Trigger.EVENING, EVENING_S1, {&"s1_chat": 4}, 13), "9 days is too soon")
    assert_true(StoryRules.is_due(beat, StoryRules.Trigger.EVENING, EVENING_S1, {&"s1_chat": 4}, 14), "10 days have passed")
    assert_true(StoryRules.is_due(beat, StoryRules.Trigger.EVENING, EVENING_S1, {}, 1), "nothing has played yet")


func test_lapsed_by_stops_the_beat_for_good_once_it_has_played() -> void:
    var beat: Dictionary = {
        "id": &"maybe", "kind": StoryRules.Kind.CHAT, "chapter": 1,
        "trigger": StoryRules.Trigger.EVENING, "minutes": EVENING_S1,
        "lapsed_by": &"missed",
    }
    assert_false(StoryRules.is_due(beat, StoryRules.Trigger.EVENING, EVENING_S1, {&"missed": 3}, 9))
    assert_true(StoryRules.is_due(beat, StoryRules.Trigger.EVENING, EVENING_S1, {&"other": 3}, 9))


func test_chats_arrive_by_day_then_hour() -> void:
    var chats := StoryRules.chats({&"s1_chat": 4, &"s2_chat": 3})
    assert_eq(chats.size(), 2)
    assert_eq(chats[0]["id"], &"s2_chat")
    assert_eq(int(chats[0]["day"]), 3)
    assert_eq(chats[1]["id"], &"s1_chat")
    assert_eq(int(chats[1]["day"]), 4)


func test_chats_that_arrive_on_the_same_day_run_in_hour_order() -> void:
    var chats := StoryRules.chats({&"s2_chat": 6, &"s1_chat": 6})
    assert_eq(chats[0]["id"], &"s1_chat", "18:00 before 21:00")
    assert_eq(chats[1]["id"], &"s2_chat")


func test_chats_lists_only_the_chats_that_arrived() -> void:
    assert_eq(StoryRules.chats({&"s1_chat": 1}).size(), 1)
    assert_true(StoryRules.chats({}).is_empty())


func test_unread_counts_arrived_chats_past_the_read_marker() -> void:
    assert_eq(StoryRules.unread_count({"story": {}, "messages_read": 0}), 0)
    assert_eq(StoryRules.unread_count({"story": {&"s1_chat": 3}, "messages_read": 0}), 1)
    assert_eq(StoryRules.unread_count({"story": {&"s1_chat": 3}, "messages_read": 1}), 0)
    assert_eq(
        StoryRules.unread_count({"story": {&"s1_chat": 3, &"s2_chat": 4}, "messages_read": 1}),
        1,
    )


func test_each_rows_kind_matches_its_content() -> void:
    assert_eq(StoryRules.beat(&"s1_chat")["messages"].size(), 22)
    assert_eq(StoryRules.beat(&"s2_harvest")["lines"].size(), 12)
    assert_eq(StoryRules.beat(&"s2_chat")["messages"].size(), 7)
    assert_eq(StoryRules.beat(&"s3_stone")["lines"].size(), 12)
    assert_eq(StoryRules.beat(&"s3_gen_san")["lines"].size(), 20)
    assert_eq(StoryRules.beat(&"s35_cafe")["lines"].size(), 19)
    assert_eq(StoryRules.beat(&"s4_ledger")["lines"].size(), 24)
    assert_eq(StoryRules.beat(&"s5_withered")["lines"].size(), 26)
    for entry in StoryRules.BEATS:
        if entry["kind"] == StoryRules.Kind.SCENE:
            assert_true(entry.has("lines"), "%s has lines" % entry["id"])
            assert_false(entry.has("messages"), "%s has no messages" % entry["id"])
            for line in entry["lines"]:
                assert_true(
                    ContentRules.LineKind.values().has(line["kind"]),
                    "%s line kind" % entry["id"],
                )
        else:
            assert_true(entry.has("messages"), "%s has messages" % entry["id"])
            assert_false(entry.has("lines"), "%s has no lines" % entry["id"])
            for message in entry["messages"]:
                assert_true(
                    StoryRules.Sender.values().has(message["from"]),
                    "%s message sender" % entry["id"],
                )
                if message.has("photo"):
                    assert_true(
                        GameRules.CropKind.values().has(message["photo"]),
                        "%s photo crop" % entry["id"],
                    )
                    assert_false(message.has("text"), "%s photo has no text" % entry["id"])
                else:
                    assert_false(message.has("photo"), "%s text has no photo" % entry["id"])
                    assert_ne(String(message["text"]), "", "%s message text" % entry["id"])


func test_banner_preview_is_a_kenta_text_for_every_chat() -> void:
    for entry in StoryRules.BEATS:
        if entry["kind"] != StoryRules.Kind.CHAT:
            continue
        var preview := StoryRules.banner_preview(entry["id"])
        assert_ne(preview, "", "%s preview" % entry["id"])
        var is_kenta_text := false
        for message in entry["messages"]:
            if int(message["from"]) == StoryRules.Sender.KENTA and message.get("text", "") == preview:
                is_kenta_text = true
        assert_true(is_kenta_text, "%s preview is Kenta's" % entry["id"])


func test_s2_banner_skips_kenjis_photo_and_text() -> void:
    var chat: Dictionary = StoryRules.beat(&"s2_chat")
    var preview := StoryRules.banner_preview(&"s2_chat")
    assert_true(preview.begins_with("Whoa, those look way too good."), preview)
    assert_ne(preview, String(chat["messages"][1]["text"]), "not Kenji's text")
    assert_eq(preview, String(chat["messages"][2]["text"]), "Kenta's first text")


func test_s1_names_the_starting_money() -> void:
    var yen := MoneyText.yen(GameRules.STARTING_MONEY)
    var named := false
    for message in StoryRules.beat(&"s1_chat")["messages"]:
        if String(message.get("text", "")).contains(yen):
            named = true
    assert_true(named, "S1 names %s" % yen)


func test_every_prerequisite_id_exists() -> void:
    var known := {}
    for entry in StoryRules.BEATS:
        known[entry["id"]] = true
    for entry in StoryRules.BEATS:
        for id in entry["after"]:
            assert_true(known.has(id), "%s after %s" % [entry["id"], id])
        if entry.has("lapsed_by"):
            assert_true(known.has(entry["lapsed_by"]), "%s lapsed_by %s" % [entry["id"], entry["lapsed_by"]])


## HPA-958: whether `id` fires now on its own trigger, with `value`.
func _due(id: StringName, value: int, played: Dictionary, day: int) -> bool:
    var row := StoryRules.beat(id)
    return StoryRules.is_due(row, row["trigger"], value, played, day)


func test_each_new_row_has_its_trigger_and_villager() -> void:
    assert_eq(StoryRules.beat(&"s3_stone")["trigger"], StoryRules.Trigger.STONE)
    assert_eq(StoryRules.beat(&"s3_gen_san")["trigger"], StoryRules.Trigger.VILLAGER_TALK)
    assert_eq(int(StoryRules.beat(&"s3_gen_san")["villager"]), VillagerRules.VillagerId.FARMER)
    assert_eq(int(StoryRules.beat(&"s35_cafe")["villager"]), VillagerRules.VillagerId.RESIDENT)
    assert_eq(int(StoryRules.beat(&"s4_ledger")["villager"]), VillagerRules.VillagerId.SHOPKEEPER)
    assert_eq(StoryRules.beat(&"s5_withered")["trigger"], StoryRules.Trigger.ON_FARM)
    for id in [&"s3_stone", &"s3_gen_san", &"s35_cafe", &"s4_ledger", &"s5_withered"]:
        assert_eq(StoryRules.beat(id)["kind"], StoryRules.Kind.SCENE, id)
    for entry in StoryRules.BEATS:
        assert_eq(entry.get("shows_field", false), entry["id"] == &"s5_withered")


func test_only_two_talks_bring_the_mystery_loop_and_only_s5_the_wind() -> void:
    var sounds := {
        &"s3_gen_san": StoryRules.SceneSound.MYSTERY,
        &"s4_ledger": StoryRules.SceneSound.MYSTERY,
        &"s5_withered": StoryRules.SceneSound.WIND,
    }
    for id in StoryRules.ids():
        assert_eq(
            StoryRules.scene_sound(id), sounds.get(id, StoryRules.SceneSound.MAP_MUSIC), id
        )
    assert_eq(StoryRules.scene_sound(&""), StoryRules.SceneSound.MAP_MUSIC, "no scene")


func test_the_stone_waits_from_1_april() -> void:
    assert_false(_due(&"s3_stone", 0, {}, FIRST_OF_APRIL - 1), "31 March is too early")
    assert_true(_due(&"s3_stone", 0, {}, FIRST_OF_APRIL))
    assert_true(_due(&"s3_stone", 0, {}, FIRST_OF_JUNE + 30), "a late find still counts")
    assert_false(
        StoryRules.is_due(StoryRules.beat(&"s3_stone"), StoryRules.Trigger.ON_FARM, 0, {}, FIRST_OF_APRIL),
    )


func test_the_stone_cafe_and_ledger_keep_ten_days_after_the_last_beat() -> void:
    for id in [&"s3_stone", &"s35_cafe", &"s4_ledger"]:
        assert_true(StoryRules.beat(id).get("cooldown", false), id)
    for id in [&"s3_gen_san", &"s5_withered", &"s2_harvest"]:
        assert_false(StoryRules.beat(id).get("cooldown", false), id)
    var turnip := {&"s2_harvest": 60}
    assert_false(_due(&"s3_stone", 0, turnip, 69), "nine days after the turnip")
    assert_true(_due(&"s3_stone", 0, turnip, 70))
    var cafe := {&"s2_harvest": 4, &"s3_stone": 40}
    assert_false(_due(&"s35_cafe", VillagerRules.VillagerId.RESIDENT, cafe, 49))
    assert_true(_due(&"s35_cafe", VillagerRules.VillagerId.RESIDENT, cafe, 50))
    var ledger := {&"s3_stone": 40, &"s35_cafe": 70}
    assert_false(_due(&"s4_ledger", VillagerRules.VillagerId.SHOPKEEPER, ledger, 79))
    assert_true(_due(&"s4_ledger", VillagerRules.VillagerId.SHOPKEEPER, ledger, 80))


func test_gen_san_answers_about_a_stone_that_was_found() -> void:
    var farmer := VillagerRules.VillagerId.FARMER
    assert_false(_due(&"s3_gen_san", farmer, {}, FIRST_OF_APRIL), "no stone yet")
    assert_true(_due(&"s3_gen_san", farmer, {&"s3_stone": FIRST_OF_APRIL}, FIRST_OF_APRIL), "the same day")
    for other in [VillagerRules.VillagerId.SHOPKEEPER, VillagerRules.VillagerId.RESIDENT]:
        assert_false(_due(&"s3_gen_san", other, {&"s3_stone": FIRST_OF_APRIL}, 40), "only Gen-san")


func test_hanas_cafe_needs_the_turnip_and_spring() -> void:
    var hana := VillagerRules.VillagerId.RESIDENT
    assert_false(_due(&"s35_cafe", hana, {}, 20), "no turnip yet")
    assert_true(_due(&"s35_cafe", hana, {&"s2_harvest": 4}, 14), "spring, before the stone")
    assert_false(_due(&"s35_cafe", VillagerRules.VillagerId.FARMER, {&"s2_harvest": 4}, 20))
    assert_false(_due(&"s35_cafe", hana, {&"s2_harvest": 4}, FIRST_OF_JUNE), "not in summer")


func test_the_ledger_has_until_31_may() -> void:
    var sato := VillagerRules.VillagerId.SHOPKEEPER
    var played := {&"s3_stone": FIRST_OF_APRIL}
    assert_false(_due(&"s4_ledger", sato, {}, MID_MAY), "no stone yet")
    assert_false(_due(&"s4_ledger", sato, played, MID_MAY - 1))
    assert_true(_due(&"s4_ledger", sato, played, MID_MAY))
    assert_true(_due(&"s4_ledger", sato, played, END_OF_MAY))
    assert_false(_due(&"s4_ledger", sato, played, FIRST_OF_JUNE))
    assert_false(_due(&"s4_ledger", sato, played, MID_MAY + CalendarRules.DAYS_PER_YEAR), "not next May")


func test_s5_waits_for_1_june() -> void:
    assert_false(_due(&"s5_withered", 0, {}, END_OF_MAY))
    assert_true(_due(&"s5_withered", 0, {}, FIRST_OF_JUNE))
    assert_false(_due(&"s5_withered", 0, {&"s5_withered": FIRST_OF_JUNE}, FIRST_OF_JUNE + 40), "once")


func test_no_spring_beat_follows_s5() -> void:
    var played := {&"s3_stone": FIRST_OF_APRIL, &"s5_withered": FIRST_OF_JUNE}
    var spring_again := 14 + CalendarRules.DAYS_PER_YEAR
    var turnip := GameRules.CropKind.TURNIP
    assert_false(_due(&"s2_harvest", turnip, played, FIRST_OF_JUNE + 200))
    assert_false(_due(&"s2_chat", EVENING_S2, played.merged({&"s2_harvest": 4}), FIRST_OF_JUNE + 1))
    assert_false(_due(&"s3_gen_san", VillagerRules.VillagerId.FARMER, played, FIRST_OF_JUNE + 1))
    assert_false(
        _due(&"s35_cafe", VillagerRules.VillagerId.RESIDENT, played.merged({&"s2_harvest": 4}), spring_again),
    )
    assert_false(_due(&"s4_ledger", VillagerRules.VillagerId.SHOPKEEPER, played, MID_MAY))
    var unfound := {&"s5_withered": FIRST_OF_JUNE}
    assert_true(_due(&"s3_stone", 0, unfound, FIRST_OF_JUNE + 10), "the stone can still be found")


func test_due_beat_names_the_waiting_row_and_changes_nothing() -> void:
    var played := {}
    assert_eq(StoryRules.due_beat(StoryRules.Trigger.STONE, 0, played, FIRST_OF_APRIL), &"s3_stone")
    assert_eq(StoryRules.due_beat(StoryRules.Trigger.STONE, 0, played, FIRST_OF_APRIL - 1), &"")
    assert_eq(
        StoryRules.due_beat(StoryRules.Trigger.VILLAGER_TALK, VillagerRules.VillagerId.FARMER, played, 40),
        &"",
    )
    assert_true(played.is_empty())


func test_a_stone_found_after_s5_makes_no_promise_to_ask_gen_san() -> void:
    var row := StoryRules.beat(&"s3_stone")
    var spring := StoryRules.scene_lines(row, {"story": {&"s3_stone": 40}})
    var summer := StoryRules.scene_lines(row, {"story": {&"s5_withered": 93, &"s3_stone": 110}})
    assert_string_contains(String(spring.back()["text"]), "ask Gen-san")
    assert_eq(summer, spring.slice(0, -1), "his talk lapsed with S5, so only that line goes")


func test_one_line_uncovers_the_stone_and_one_scene_ends_the_chapter() -> void:
    var uncovering: Array[String] = []
    var endings: Array[StringName] = []
    for row in StoryRules.BEATS:
        if row.get("ends_chapter", false):
            endings.append(row["id"])
        for line in row.get("lines", []):
            if line.get("uncovers_stone", false):
                uncovering.append(String(line["text"]))
    assert_eq(uncovering.size(), 1)
    assert_string_starts_with(uncovering[0], "He crouches and brushes away the moss.")
    assert_eq(endings, [&"s5_withered"] as Array[StringName])


func test_s5_opens_on_what_the_season_left_and_remembers_sato() -> void:
    var row := StoryRules.beat(&"s5_withered")
    var withered := StoryRules.scene_lines(row, {"last_season_withered": 3, "story": {&"s4_ledger": 80}})
    assert_eq(withered.size(), 21)
    assert_eq(String(withered[0]["text"]), "...Whoa.")
    var clean := StoryRules.scene_lines(row, {"last_season_withered": 0, "story": {}})
    assert_eq(clean.size(), 20)
    assert_eq(String(clean[0]["text"]), "...Huh?")
    var flashback := func(line: Dictionary) -> bool: return line.has("after")
    assert_eq(withered.filter(flashback).size(), 1)
    assert_eq(clean.filter(flashback).size(), 0, "no ledger, no flashback")
    assert_eq(
        StoryRules.scene_lines(StoryRules.beat(&"s4_ledger"), {}).size(), 24,
        "a beat without conditions keeps every line",
    )
