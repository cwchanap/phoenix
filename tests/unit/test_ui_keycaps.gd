extends GutTest
## HPA-992: a keycap names its key as printed on the keyboard in every
## language, while the words beside it still translate.

const LOCALES: Array[String] = ["en", "zh_TW", "ja"]
const KEYS: Array[String] = ["Enter", "Esc", "Space", "Tab", "W", "M", "1-8"]

func after_each() -> void:
    TranslationServer.set_locale("en")

## The one Label a keycap draws.
func _label_of(cap: Control) -> Label:
    var labels := cap.find_children("*", "Label", true, false)
    assert_eq(labels.size(), 1, "a keycap draws one label")
    return labels[0] as Label

func _shown(label: Label) -> String:
    return label.atr(label.text)

func _every_keycap() -> Array[Control]:
    var caps: Array[Control] = []
    for key in KEYS:
        caps.append(UiStyle.keycap(key, true))
        caps.append(UiStyle.keycap(key, false, true))
        caps.append(UiStyle.keycap(key, true, false, Color.ORANGE))
        caps.append(UiStyle.action_keycap(key))
        caps.append(UiStyle.badge_keycap(key))
    for cap in caps:
        add_child_autoqfree(cap)
    return caps

func test_a_keycap_label_never_translates_in_any_locale() -> void:
    var caps := _every_keycap()
    for locale in LOCALES:
        TranslationServer.set_locale(locale)
        for cap in caps:
            var label := _label_of(cap)
            assert_eq(label.auto_translate_mode, Node.AUTO_TRANSLATE_MODE_DISABLED)
            assert_eq(_shown(label), label.text, "%s stays as printed in %s" % [label.text, locale])

func test_the_words_beside_the_keys_still_translate() -> void:
    TranslationServer.set_locale("zh_TW")
    var hint := UiStyle.key_hint("Esc", "leave")
    add_child_autoqfree(hint)
    var caption := hint.get_child(1) as Label
    assert_ne(_shown(caption), "leave", "the hint's caption follows the language")
    assert_eq(_shown(_label_of(hint.get_child(0) as Control)), "Esc")
    var pill := UiStyle.primary_action_pill("Enter", "Sleep")
    add_child_autoqfree(pill)
    assert_ne(_shown(pill.find_child("Text", true, false) as Label), "Sleep")
    assert_eq(_shown(_label_of(pill.find_child("Key", true, false) as Control)), "Enter")

func test_no_key_name_keeps_a_dead_translation_row() -> void:
    var file := FileAccess.open("res://assets/i18n/strings.csv", FileAccess.READ)
    var keys: Array[String] = []
    while not file.eof_reached():
        var row := file.get_csv_line()
        if not row.is_empty():
            keys.append(row[0])
    for key in ["Enter", "Esc", "Space", "Tab", "1-8"]:
        assert_false(keys.has(key), "%s is never translated, so it has no row" % key)
