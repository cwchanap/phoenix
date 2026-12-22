extends GutTest
## HPA-957: the story beat table — the chapter-1 rows, the prerequisites the
## table can carry, and the helpers the phone, HUD and scene read.

const EVENING_S1 := 18 * 60
const EVENING_S2 := 21 * 60


func test_the_three_beats_sit_in_table_order() -> void:
    assert_eq(StoryRules.BEATS.size(), 3)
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
