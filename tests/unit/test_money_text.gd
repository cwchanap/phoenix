extends GutTest
## HPA-955: every amount on screen is whole yen, formatted the one way.

func after_each() -> void:
    TranslationServer.set_locale("en")

func test_yen_prefixes_the_amount_and_groups_digits_in_threes() -> void:
    assert_eq(MoneyText.yen(0), "¥0")
    assert_eq(MoneyText.yen(999), "¥999")
    assert_eq(MoneyText.yen(1000), "¥1,000")
    assert_eq(MoneyText.yen(15000), "¥15,000")
    assert_eq(MoneyText.yen(1000000), "¥1,000,000")

func test_yen_puts_an_ascii_hyphen_before_a_negative_amount() -> void:
    assert_eq(MoneyText.yen(-500), "-¥500")
    assert_eq(MoneyText.yen(-1000), "-¥1,000")

func test_gain_shows_a_plus_unless_the_amount_is_negative() -> void:
    assert_eq(MoneyText.gain(7000), "+¥7,000")
    assert_eq(MoneyText.gain(0), "+¥0")
    assert_eq(MoneyText.gain(-500), "-¥500")

func test_money_text_is_the_same_in_every_locale() -> void:
    var expected_yen := {
        0: "¥0",
        15000: "¥15,000",
        -500: "-¥500",
    }
    var expected_gain := {
        7000: "+¥7,000",
        0: "+¥0",
        -500: "-¥500",
    }
    for locale in ["en", "zh_TW", "ja"]:
        TranslationServer.set_locale(locale)
        for amount in expected_yen:
            assert_eq(MoneyText.yen(amount), expected_yen[amount], "yen %d in %s" % [amount, locale])
        for amount in expected_gain:
            assert_eq(MoneyText.gain(amount), expected_gain[amount], "gain %d in %s" % [amount, locale])
