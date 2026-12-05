class_name CalendarRules
extends RefCounted
## The game calendar (HPA-1271): the session's one running day counter in,
## the date out. A year is 365 days of the 12 real months (no leap day) and
## opens on 1 March, so Day 1 is Monday 1 March, Year 1, and the year number
## goes up from 28 February to 1 March. Seasons follow the months; weekdays
## are for display only. The last day of every month is the Harvest Market.
## Stateless; names are English source text that views translate.

enum Season { SPRING, SUMMER, AUTUMN, WINTER }

const DAYS_PER_YEAR := 365
const DAYS_PER_WEEK := 7
## The month a year opens on.
const FIRST_MONTH := 3
## Month lengths in calendar order, January first.
const MONTH_DAYS: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const MONTH_NAMES: Array[String] = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
]
const MONTH_SHORT_NAMES: Array[String] = [
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
]
## Monday first: Day 1 is a Monday.
const WEEKDAY_NAMES: Array[String] = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
const SEASON_NAMES: Array[String] = ["Spring", "Summer", "Autumn", "Winter"]

## The date of day counter `day` (1 = 1 March, Year 1): `year`, `month`
## (1..12), `day` of the month, `weekday` (0 = Monday) and `season`.
static func date(day: int) -> Dictionary:
    assert(day >= 1)
    var index := day - 1
    var remaining := index % DAYS_PER_YEAR
    var month := FIRST_MONTH
    while remaining >= month_length(month):
        remaining -= month_length(month)
        month = month % 12 + 1
    return {
        "year": index / DAYS_PER_YEAR + 1,
        "month": month,
        "day": remaining + 1,
        "weekday": index % DAYS_PER_WEEK,
        "season": season_of_month(month),
    }

static func month_length(month: int) -> int:
    return MONTH_DAYS[month - 1]

static func season_of_month(month: int) -> Season:
    return posmod(month - FIRST_MONTH, 12) / 3 as Season

static func day_of_month(day: int) -> int:
    return int(date(day)["day"])

## Days left until the month's last day, the Harvest Market: 0 on it.
static func days_to_market(day: int) -> int:
    var today := date(day)
    return month_length(int(today["month"])) - int(today["day"])

static func is_market_day(day: int) -> bool:
    return days_to_market(day) == 0

## The day counter of the 1st of the month `day` falls in.
static func month_start(day: int) -> int:
    return day - day_of_month(day) + 1

## The day counter of the 1st of the month after the one `day` falls in.
static func next_month_start(day: int) -> int:
    return day + days_to_market(day) + 1

static func season_of_day(day: int) -> Season:
    return season_of_month(int(date(day)["month"]))

## The day counter of the last day of the season `day` falls in.
static func season_end(day: int) -> int:
    var season := season_of_day(day)
    var next := next_month_start(day)
    while season_of_day(next) == season:
        next = next_month_start(next)
    return next - 1

## Whether `day` is the first day of its season (1 Mar, 1 Jun, 1 Sep, 1 Dec).
static func is_season_start(day: int) -> bool:
    return day == 1 or season_of_day(day) != season_of_day(day - 1)

static func month_name(month: int) -> String:
    return MONTH_NAMES[month - 1]

static func month_short_name(month: int) -> String:
    return MONTH_SHORT_NAMES[month - 1]

static func weekday_name(weekday: int) -> String:
    return WEEKDAY_NAMES[weekday]

static func season_name(season: Season) -> String:
    return SEASON_NAMES[season]
