class_name SeasonFixture
extends RefCounted
## Test-only helpers for the seasons (HPA-1272): move a saved state to a day
## of the year, and find the first day of a season.

const SPRING_START := 1
const SUMMER_START := 93
const AUTUMN_START := 185
const WINTER_START := 276

## `state` moved to day counter `day`, with this month's weather so far and
## the whole of last month's all matching the state's weather, as the
## validator asks.
static func on_day(state: Dictionary, day: int) -> void:
    state["day"] = day
    var history: Array = []
    for _day in CalendarRules.day_of_month(day):
        history.append(state["weather"])
    state["weather_history"] = history
    state["last_month_weather"] = last_month_weather(state["weather"], day)

## A whole last month of `weather` for day `day`, empty in the first month.
static func last_month_weather(weather: Variant, day: int) -> Array:
    var result: Array = []
    var month_start := CalendarRules.month_start(day)
    if month_start > 1:
        for _day in CalendarRules.day_of_month(month_start - 1):
            result.append(weather)
    return result

## The first day of the first season `kind` grows in, from 1 March, Year 1.
static func first_day_for(kind: GameRules.CropKind) -> int:
    for day in range(1, CalendarRules.DAYS_PER_YEAR + 1):
        if GameRules.grows_on(kind, day):
            return day
    return -1

## A fresh session (always sunny) restored onto day `day`.
static func session_on(day: int) -> GameSession:
    var session := GameSession.new(func() -> float: return 0.9)
    var seeded := session.state()
    on_day(seeded, day)
    assert(SessionStateValidator.state_error(seeded) == "")
    session.restore_state(seeded)
    return session
