extends GutTest
## HPA-1271: one running day counter mapped onto a 365-day real calendar
## that starts on Monday 1 March, Year 1.

func _date(day: int) -> Array:
    var date := CalendarRules.date(day)
    return [date["year"], date["month"], date["day"], date["weekday"], date["season"]]

func test_the_year_starts_on_monday_1_march_in_spring() -> void:
    assert_eq(_date(1), [1, 3, 1, 0, CalendarRules.Season.SPRING])
    assert_eq(CalendarRules.weekday_name(CalendarRules.date(1)["weekday"]), "Mon")
    assert_eq(CalendarRules.month_name(3), "March")
    assert_eq(CalendarRules.month_short_name(3), "Mar")

func test_months_have_their_real_lengths_and_no_leap_day() -> void:
    assert_eq(CalendarRules.MONTH_DAYS.size(), 12)
    var total := 0
    for length in CalendarRules.MONTH_DAYS:
        total += length
    assert_eq(total, CalendarRules.DAYS_PER_YEAR)
    assert_eq(CalendarRules.month_length(2), 28)
    assert_eq(CalendarRules.month_length(4), 30)
    assert_eq(CalendarRules.month_length(12), 31)

func test_month_boundaries_through_the_first_year() -> void:
    assert_eq(_date(31).slice(1, 3), [3, 31])
    assert_eq(_date(32).slice(1, 3), [4, 1])
    assert_eq(_date(61).slice(1, 3), [4, 30])
    assert_eq(_date(62).slice(1, 3), [5, 1])
    assert_eq(_date(306).slice(1, 3), [12, 31])
    assert_eq(_date(307).slice(1, 3), [1, 1])
    assert_eq(_date(365).slice(0, 3), [1, 2, 28])

func test_28_february_wraps_to_1_march_of_the_next_year() -> void:
    assert_eq(_date(365), [1, 2, 28, 0, CalendarRules.Season.WINTER])
    assert_eq(_date(366), [2, 3, 1, 1, CalendarRules.Season.SPRING])
    assert_eq(_date(731)[0], 3)

func test_weekdays_repeat_every_seven_days_for_display() -> void:
    for day in [1, 8, 15, 365]:
        assert_eq(CalendarRules.date(day)["weekday"], 0, "day %d is a Monday" % day)
    assert_eq(CalendarRules.date(7)["weekday"], 6)
    assert_eq(CalendarRules.WEEKDAY_NAMES[6], "Sun")

func test_seasons_follow_the_months() -> void:
    var expected := {
        3: CalendarRules.Season.SPRING,
        5: CalendarRules.Season.SPRING,
        6: CalendarRules.Season.SUMMER,
        8: CalendarRules.Season.SUMMER,
        9: CalendarRules.Season.AUTUMN,
        11: CalendarRules.Season.AUTUMN,
        12: CalendarRules.Season.WINTER,
        1: CalendarRules.Season.WINTER,
        2: CalendarRules.Season.WINTER,
    }
    for month in expected:
        assert_eq(CalendarRules.season_of_month(month), expected[month], "month %d" % month)
    assert_eq(CalendarRules.SEASON_NAMES, ["Spring", "Summer", "Autumn", "Winter"])

func test_seasons_start_on_the_first_of_march_june_september_and_december() -> void:
    var starts: Array[int] = []
    for day in range(1, CalendarRules.DAYS_PER_YEAR + 1):
        if CalendarRules.is_season_start(day):
            starts.append(day)
    assert_eq(starts, [1, 93, 185, 276] as Array[int])
    assert_true(CalendarRules.is_season_start(CalendarRules.DAYS_PER_YEAR + 1), "1 March, Year 2")
    assert_eq(CalendarRules.season_end(1), 92, "spring ends 31 May")
    assert_eq(CalendarRules.season_end(92), 92)
    assert_eq(CalendarRules.season_end(93), 184, "summer ends 31 August")
    assert_eq(CalendarRules.season_end(200), 275, "autumn ends 30 November")
    assert_eq(CalendarRules.season_end(300), 365, "winter runs over the new year to 28 February")
    assert_eq(CalendarRules.season_of_day(365), CalendarRules.Season.WINTER)
    assert_eq(CalendarRules.season_of_day(366), CalendarRules.Season.SPRING)

func test_the_market_is_on_the_last_day_of_every_month() -> void:
    var market_days: Array[int] = []
    for day in range(1, CalendarRules.DAYS_PER_YEAR + 2):
        if CalendarRules.is_market_day(day):
            market_days.append(day)
    assert_eq(market_days, [31, 61, 92, 122, 153, 184, 214, 245, 275, 306, 337, 365])
    assert_eq(CalendarRules.days_to_market(1), 30)
    assert_eq(CalendarRules.days_to_market(30), 1)
    assert_eq(CalendarRules.days_to_market(31), 0)
    assert_eq(CalendarRules.days_to_market(32), 29)
    assert_eq(CalendarRules.days_to_market(338), 27)

func test_month_start_and_next_month_start() -> void:
    assert_eq(CalendarRules.month_start(1), 1)
    assert_eq(CalendarRules.month_start(31), 1)
    assert_eq(CalendarRules.month_start(45), 32)
    assert_eq(CalendarRules.next_month_start(31), 32)
    assert_eq(CalendarRules.next_month_start(365), 366)
    assert_eq(CalendarRules.day_of_month(366), 1)
