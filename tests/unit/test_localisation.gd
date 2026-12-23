extends GutTest

const CSV_PATH := "res://assets/i18n/strings.csv"
const SETTINGS_PATH := "user://phoenix-localisation-test.cfg"
## HPA-957: "4G" in Kenta's story chat is phone signal, not money, so the
## guard skips a lone 4G but still catches 14G, 40G and 44G.
const MONEY_G_PATTERN := "%dG|(?<!\\d)(?!4G)\\d+G\\b"
const TRANSLATED_LOCALES: Array[String] = ["zh_TW", "ja"]

func after_each() -> void:
    TranslationServer.set_locale("en")
    if FileAccess.file_exists(SETTINGS_PATH):
        DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))

func _rows() -> Array[PackedStringArray]:
    var file := FileAccess.open(CSV_PATH, FileAccess.READ)
    assert_not_null(file, "strings.csv must exist")
    var rows: Array[PackedStringArray] = []
    while not file.eof_reached():
        var row := file.get_csv_line()
        if row.size() == 1 and row[0] == "":
            continue
        rows.append(row)
    return rows

func _collect_gd_files(root: String, files: Array[String], errors: Array[String]) -> void:
    var dir := DirAccess.open(root)
    if dir == null:
        errors.append("cannot open directory %s (error %d)" % [root, DirAccess.get_open_error()])
        return
    dir.include_hidden = true
    dir.list_dir_begin()
    var entry := dir.get_next()
    while entry != "":
        var path := root.path_join(entry)
        if dir.current_is_dir():
            _collect_gd_files(path, files, errors)
        elif entry.ends_with(".gd"):
            files.append(path)
        entry = dir.get_next()
    dir.list_dir_end()

func _is_quote(character: String) -> bool:
    return character == "\"" or character == "'"

## Extracts string literal contents (unquoted) while ignoring comments and escapes.
## Raw strings keep the backslash in the content but still honor it as an escape
## for the delimiter, so the same scan handles normal and raw literals.
func _string_literals(source: String) -> Array[String]:
    var result: Array[String] = []
    var index := 0
    while index < source.length():
        var character := source[index]
        if character == "#":
            while index < source.length() and source[index] != "\n":
                index += 1
            continue
        if _is_quote(character):
            var quote := character
            var triple := source.substr(index, 3) == quote.repeat(3)
            var closing := quote.repeat(3) if triple else quote
            index += closing.length()
            var content := ""
            while index < source.length():
                if source[index] == "\\" and index + 1 < source.length():
                    content += source.substr(index, 2)
                    index += 2
                    continue
                if source.substr(index, closing.length()) == closing:
                    index += closing.length()
                    break
                if not triple and source[index] == "\n":
                    break
                content += source[index]
                index += 1
            result.append(content)
            continue
        index += 1
    return result

func _g_money_literals(source: String, money_g: RegEx) -> Array[String]:
    var result: Array[String] = []
    for literal in _string_literals(source):
        if money_g.search(literal) != null:
            result.append(literal)
    return result

func _placeholders(text: String) -> Array[String]:
    var regex := RegEx.create_from_string("%[sd]")
    var result: Array[String] = []
    for found in regex.search_all(text):
        result.append(found.get_string())
    return result

func test_every_key_has_both_translations_with_matching_placeholders() -> void:
    var rows := _rows()
    assert_eq(Array(rows[0]), ["keys", "zh_TW", "ja"])
    var keys := {}
    for index in range(1, rows.size()):
        var row := rows[index]
        assert_eq(row.size(), 3, "row %d must have key, zh_TW, ja" % index)
        var key := row[0]
        assert_false(keys.has(key), "duplicate key: %s" % key)
        keys[key] = true
        for column in [1, 2]:
            assert_ne(row[column].strip_edges(), "", "%s is missing a translation" % key)
            assert_eq(
                _placeholders(row[column]),
                _placeholders(key),
                "%s placeholders must match in column %d" % [key, column],
            )

func _rules_strings() -> Array[String]:
    var result: Array[String] = []
    for name in GameRules.CROP_DISPLAY_NAMES:
        result.append(name)
    for note in GameRules.CROP_NOTES:
        result.append(note)
    for list in [
        VillagerRules.DISPLAY_NAMES,
        VillagerRules.ROLE_LABELS,
        VillagerRules.RELATIONSHIP_DISPLAY_NAMES,
        VillagerRules.RAINY_DIALOGUE,
        VillagerRules.SHIPPED_DIALOGUE,
        VillagerRules.MARKET_DIALOGUE,
        VillagerRules.NORMAL_GIFT_LINES,
        VillagerRules.FAVOURITE_GIFT_LINES,
    ]:
        for line in list:
            result.append(String(line))
    for per_villager in VillagerRules.NORMAL_DIALOGUE:
        for per_level in per_villager:
            for line in per_level:
                result.append(String(line))
    for nested in [VillagerRules.CLOSE_FRIEND_DIALOGUE, VillagerRules.FINALE_LINES]:
        for per_villager in nested:
            for line in per_villager:
                result.append(String(line))
    for tutorial in ContentRules.TUTORIALS:
        result.append(String(tutorial["title"]))
        result.append(String(tutorial["body"]))
    for line in ContentRules.DIARY_LINES:
        result.append(String(line))
    for tier in ContentRules.RESULT_TIERS:
        result.append(String(ContentRules.RESULT_TIERS[tier]["title"]))
        result.append(String(ContentRules.RESULT_TIERS[tier]["epilogue"]))
    for scene in ContentRules.PROLOGUE_SCENES:
        result.append(String(scene["tag"]))
        for line in scene["lines"]:
            result.append(String(line["text"]))
    result.append(ContentRules.INNER_VOICE_LABEL)
    for story in StoryRules.BEATS:
        for line in story.get("lines", []):
            result.append(String(line["text"]))
        for message in story.get("messages", []):
            if message.has("text"):
                result.append(String(message["text"]))
    for item_id in CatalogRules.ids():
        result.append(CatalogRules.display_name(item_id))
        var entry := CatalogRules.item(item_id)
        if entry.has("fact"):
            result.append(String(entry["fact"]))
    for item_id in ItemRules.ids():
        if ItemRules.type_of(item_id) not in [ItemRules.ItemType.SEED, ItemRules.ItemType.CROP]:
            result.append(ItemRules.display_name(item_id))
            result.append(ItemRules.note(item_id))
    for recipe_id in CraftRules.ids():
        result.append(CraftRules.display_name(recipe_id))
    for kind in GatherRules.SpotKind.size():
        result.append(GatherRules.verb(kind))
    for list in [
        ItemRules.SORT_NAMES,
        ItemRules.TYPE_NAMES,
        BagPanel.TYPE_LEGEND,
        GameRules.MAP_NAMES,
        TruckPanel.NOTES,
        TruckPanel.HERE,
        TruckPanel.DRIVE,
        TravelOverlay.TITLES,
        CraftRules.KIND_NAMES,
        CalendarRules.MONTH_NAMES,
        CalendarRules.MONTH_SHORT_NAMES,
        CalendarRules.WEEKDAY_NAMES,
        CalendarRules.SEASON_NAMES,
    ]:
        for text in list:
            result.append(String(text))
    for opening_text in [
        ContentRules.OPENING_SPEAKER,
        ContentRules.OPENING_ROLE,
    ]:
        result.append(opening_text)
    for shortcut in AppShortcuts.APPS:
        result.append(String(shortcut["caption"]))
    return result

func test_every_rules_string_is_translated() -> void:
    for locale in TRANSLATED_LOCALES:
        TranslationServer.set_locale(locale)
        for text in _rules_strings():
            assert_ne(tr(text), text, "%s has no %s translation" % [text, locale])

func test_map_names_cover_every_map_id() -> void:
    assert_eq(GameRules.MAP_NAMES.size(), GameRules.MapId.size(), "every MapId has a name")

func test_translations_load_for_each_locale() -> void:
    TranslationServer.set_locale("zh_TW")
    assert_eq(tr("Turnip"), "蕪菁")
    TranslationServer.set_locale("ja")
    assert_eq(tr("Turnip"), "カブ")
    TranslationServer.set_locale("en")
    assert_eq(tr("Turnip"), "Turnip")

func test_truck_prompt_strings_translate_in_both_locales() -> void:
    for locale in TRANSLATED_LOCALES:
        TranslationServer.set_locale(locale)
        for text in ["Kei truck", "Seed Shop", "Go to bed", "Go inside", "Go outside", "Talk, shop, bin, door, bed, truck, workbench"]:
            assert_ne(tr(text), text, "%s has no %s translation" % [text, locale])
    TranslationServer.set_locale("zh_TW")
    assert_eq(tr("Kei truck"), "小貨車")
    assert_eq(tr("Seed Shop"), "種子行")
    assert_eq(tr("Go to bed"), "去睡覺")
    assert_eq(tr("Go inside"), "進屋")
    assert_eq(tr("Go outside"), "出門")
    assert_eq(tr("Talk, shop, bin, door, bed, truck, workbench"), "對話、商店、出貨箱、門、床、貨車、工作台")
    TranslationServer.set_locale("ja")
    assert_eq(tr("Kei truck"), "軽トラ")
    assert_eq(tr("Seed Shop"), "種屋")
    assert_eq(tr("Go to bed"), "寝る")
    assert_eq(tr("Go inside"), "中に入る")
    assert_eq(tr("Go outside"), "外に出る")
    assert_eq(tr("Talk, shop, bin, door, bed, truck, workbench"), "話す・店・出荷箱・ドア・ベッド・トラック・作業台")

func test_market_confirmation_card_strings_translate_for_each_locale() -> void:
    var panel := MarketConfirmPanel.new()
    add_child_autoqfree(panel)
    var card_strings := {
        "Center/Card/Column/HeaderBand/Row/Titles/Title": "End the day at the market?",
        "Center/Card/Column/Body/Content/Finality": "The market settles the bin and shows this month's report. The day ends here, and you wake up at home tomorrow.",
        "Center/Card/Column/Body/Content/Warning/Row/Text": "Crops in your bag are not sold. Ship them first.",
        "Center/Card/Column/Body/Content/Actions/Confirm/Pill/Row/Text": "Open the market",
        "Center/Card/Column/Body/Content/Actions/Cancel/Pill/Row/Text": "Not yet",
    }
    var expected_headers := {
        "en": "Harvest Market · March, Year 1",
        "zh_TW": "豐收市集 · 第 1 年 3月",
        "ja": "収穫市 · 1年目 3月",
    }
    var expected_translations := {
        "zh_TW": [
            "要在市集結束今天嗎？",
            "市集會結算出貨箱並顯示本月報告。今天到此結束，明天你會在家裡醒來。",
            "背包裡的作物不會出售。請先出貨。",
            "開啟市集",
            "還不要",
        ],
        "ja": [
            "収穫市で一日を終えますか？",
            "収穫市は出荷箱を精算して今月のレポートを表示します。一日はここで終わり、明日は家で目を覚まします。",
            "かばんの中の作物は売れません。先に出荷してください。",
            "マーケットを開く",
            "まだ",
        ],
    }
    var day_label := panel.get_node(
        "Center/Card/Column/HeaderBand/Row/Titles/Day"
    ) as Label
    for locale in ["en"] + TRANSLATED_LOCALES:
        TranslationServer.set_locale(locale)
        panel.present({"day": 31})
        assert_eq(day_label.text, expected_headers[locale], "%s header" % locale)
    for label_path in card_strings:
        var source: String = card_strings[label_path]
        var label := panel.get_node(label_path) as Label
        assert_eq(label.text, source)
        var index: int = card_strings.keys().find(label_path)
        for locale in TRANSLATED_LOCALES:
            TranslationServer.set_locale(locale)
            assert_eq(
                tr(source),
                expected_translations[locale][index],
                "%s: %s" % [locale, source],
            )

func test_travel_overlay_card_strings_translate_for_each_locale() -> void:
    var overlay := TravelOverlay.new()
    add_child_autoqfree(overlay)
    overlay.play(
        GameRules.MapId.TOWN,
        12 * 60 + 5,
        12 * 60 + 35,
        func() -> void: pass,
    )
    var card_strings := {
        "Center/Column/Title": "Driving to town",
        "Center/Column/TimePill/Row/Departure": "12:05",
        "Center/Column/TimePill/Row/Arrival": "12:35",
        "Center/Column/Duration": "+30 min",
    }
    for label_path in card_strings:
        var label := overlay.get_node(label_path) as Label
        assert_eq(label.text, card_strings[label_path])
    var expected_translations := {
        "Driving to town": {"zh_TW": "開車進鎮中", "ja": "町までドライブ中"},
        "Driving home": {"zh_TW": "開車回家中", "ja": "家までドライブ中"},
        "+%d min": {"zh_TW": "+%d 分鐘", "ja": "+%d分"},
    }
    for source in expected_translations:
        for locale in TRANSLATED_LOCALES:
            TranslationServer.set_locale(locale)
            assert_eq(
                tr(source),
                expected_translations[source][locale],
                "%s: %s" % [locale, source],
            )
    TranslationServer.set_locale("en")
    overlay.play(
        GameRules.MapId.FARM,
        100,
        130,
        func() -> void: pass,
    )
    assert_eq(
        (overlay.get_node("Center/Column/Title") as Label).text,
        "Driving home",
    )

func test_default_language_follows_os_locale() -> void:
    assert_eq(UiSettings.default_language("ja_JP"), "ja")
    assert_eq(UiSettings.default_language("zh_TW"), "zh_TW")
    assert_eq(UiSettings.default_language("zh_HK"), "zh_TW")
    assert_eq(UiSettings.default_language("zh_Hant_MO"), "zh_TW")
    assert_eq(UiSettings.default_language("zh_CN"), "en")
    assert_eq(UiSettings.default_language("zh_Hans_HK"), "en")
    assert_eq(UiSettings.default_language("zh_Hans_TW"), "en")
    assert_eq(UiSettings.default_language("en_US"), "en")
    assert_eq(UiSettings.default_language("fr"), "en")

func test_language_persists_and_rejects_unknown_values() -> void:
    var settings := UiSettings.load(SETTINGS_PATH)
    assert_eq(settings.set_language("ja"), OK)
    assert_eq(settings.set_language("de"), ERR_INVALID_PARAMETER)
    assert_eq(UiSettings.load(SETTINGS_PATH).language, "ja")
    settings.apply_language()
    assert_eq(TranslationServer.get_locale(), "ja")

# Sato-san is a man (the HPA-689 portrait and cast notes), so zh_TW must call
# him 先生 and never 小姐, and the shipment line must say 他.
func test_sato_san_reads_as_male_in_zh_tw() -> void:
    var mentions := 0
    for row in _rows():
        if not String(row[0]).contains("Sato-san"):
            continue
        mentions += 1
        assert_string_contains(row[1], "佐藤先生", "zh_TW names Sato-san 佐藤先生: %s" % row[0])
        assert_false(row[1].contains("小姐"), "zh_TW never calls Sato-san 小姐: %s" % row[0])
        if String(row[0]).contains("asked me to drop this off"):
            assert_string_contains(row[1], "他說第一次免費")
    assert_gt(mentions, 3, "the name row and the three sentences that use it")

## HPA-955: every amount is displayed in yen, so no G money text may remain.
func test_no_g_money_text_is_left() -> void:
    var money_g := RegEx.create_from_string(MONEY_G_PATTERN)
    assert_null(money_g.search("even 4G is down"), "\"4G\" is phone signal, not money")
    for amount in ["14G", "40G", "44G"]:
        assert_not_null(money_g.search(amount), "\"%s\" is still money" % amount)
    var offenders := PackedStringArray()
    var rows := _rows()
    for row_index in range(rows.size()):
        var row := rows[row_index]
        for column in range(row.size()):
            if money_g.search(row[column]) != null:
                offenders.append(
                    "strings.csv row %d column %d: %s" % [row_index + 1, column, row[column]]
                )
    var files: Array[String] = []
    var errors: Array[String] = []
    _collect_gd_files("res://scripts", files, errors)
    files.sort()
    for path in files:
        var file := FileAccess.open(path, FileAccess.READ)
        if file == null:
            errors.append("cannot open script %s (error %d)" % [path, FileAccess.get_open_error()])
            continue
        var text := file.get_as_text()
        for literal in _g_money_literals(text, money_g):
            offenders.append("%s: \"%s\"" % [path, literal])
    assert_true(
        errors.is_empty(),
        "could not scan every script:\n%s" % "\n".join(errors),
    )
    assert_true(
        offenders.is_empty(),
        "money must use MoneyText (yen), not G:\n%s" % "\n".join(offenders),
    )

func test_g_guard_ignores_quoted_amounts_in_comments_and_catches_literals() -> void:
    var money_g := RegEx.create_from_string(MONEY_G_PATTERN)
    var source := "\n".join(PackedStringArray([
        "# Previously displayed \"100G\" and '50G' and \"%dG\"",
        "var good := \"¥100\" # old label \"250G\"",
        "var double_g := \"0G\"",
        "var single_g := '+%dG'",
        "var cjk_g := \"種代1Gあたり\"",
        'var escaped_g := "say \\"100G\\""',
        'var raw_g := r"raw 100G"',
        'var raw_escaped_g := r"foo\\"# 100G"',
        "var raw_single_escaped_g := r'bar\\'# 50G'",
        'var triple_g := """',
        "100G",
        '"""',
        'var hash_in_string := "# 100G"',
    ]))
    assert_eq(
        _g_money_literals(source, money_g),
        [
            "0G",
            "+%dG",
            "種代1Gあたり",
            'say \\"100G\\"',
            "raw 100G",
            'foo\\"# 100G',
            "bar\\'# 50G",
            "\n100G\n",
            "# 100G",
        ],
    )

func test_gd_file_collection_includes_hidden_directories_and_reports_open_errors() -> void:
    var root := "user://hpa-955-gd-files"
    var hidden := root.path_join(".hidden")
    assert_eq(
        DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(hidden)),
        OK,
        "fixture directory must be created",
    )
    var probe_path := hidden.path_join("probe.gd")
    var probe := FileAccess.open(probe_path, FileAccess.WRITE)
    assert_not_null(probe, "fixture script must open")
    probe.store_string("extends RefCounted\n")
    probe.close()
    var files: Array[String] = []
    var errors: Array[String] = []
    _collect_gd_files(root, files, errors)
    assert_true(errors.is_empty(), "existing fixture tree opens: %s" % [errors])
    assert_eq(files, [probe_path], "hidden directories are included")
    DirAccess.remove_absolute(ProjectSettings.globalize_path(probe_path))
    DirAccess.remove_absolute(ProjectSettings.globalize_path(hidden))
    DirAccess.remove_absolute(ProjectSettings.globalize_path(root))
    var missing_files: Array[String] = []
    var missing_errors: Array[String] = []
    _collect_gd_files("user://hpa-955-missing-dir", missing_files, missing_errors)
    assert_true(missing_files.is_empty())
    assert_eq(missing_errors.size(), 1, "a directory that cannot be opened must be reported")
    assert_string_contains(
        missing_errors[0],
        "user://hpa-955-missing-dir",
        "the error names the directory that failed to open",
    )

## HPA-1271: each language orders day, month and year its own way.
func test_dates_read_naturally_in_each_locale() -> void:
    var expected := {
        "en": ["Mon 1 Mar", "1 April", "March, Year 1", "Spring · Year 1", "Mon 28 Feb"],
        "zh_TW": ["3月1日（週一）", "4月1日", "第 1 年 3月", "第 1 年 · 春季", "2月28日（週一）"],
        "ja": ["3月1日（月）", "4月1日", "1年目 3月", "1年目 · 春", "2月28日（月）"],
    }
    for locale in expected:
        TranslationServer.set_locale(locale)
        assert_eq(
            [
                DateText.with_weekday(1),
                DateText.long(32),
                DateText.month_year(1),
                DateText.season_year(1),
                DateText.with_weekday(365),
            ],
            expected[locale],
            locale,
        )
