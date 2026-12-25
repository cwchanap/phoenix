class_name GameRules
extends RefCounted

enum CropKind {
    TURNIP, POTATO, PUMPKIN, KOMATSUNA, EGGPLANT, MELON,
    STRAWBERRY, TOMATO, CORN, SWEET_POTATO, DAIKON, NAPA_CABBAGE,
}
## Every Space action. The first four work the farm; the last four gather in
## the hills (HPA-1273, GatherRules says which spot takes which), so tools
## change gathering costs at the same `CatalogRules.effective_action_cost()`.
enum FarmingAction { HOE, SEEDS, WATERING_CAN, HANDS, CHOP, MINE, CUT, DIG }
enum Weather { SUNNY, RAINY }
## The kei trucks drive between the first three; HOUSE (HPA-1275) is the
## farmhouse interior, reached only through its door.
enum MapId { FARM, TOWN, HILLS, HOUSE }
enum CommandCode {
    SEED_SELECTED,
    SOIL_TILLED,
    CROP_PLANTED,
    CROP_WATERED,
    CROP_HARVESTED,
    SEEDS_PURCHASED,
    ITEMS_SHIPPED,
    DAY_ADVANCED,
    DAY_STARTED,
    NO_TARGET,
    NOT_FARM_CELL,
    ALREADY_TILLED,
    SOIL_UNTILLED,
    CROP_PRESENT,
    NO_SELECTED_SEEDS,
    NO_CROP,
    ALREADY_WATERED,
    CROP_MATURE,
    CROP_IMMATURE,
    NOT_AT_BED,
    NOT_AT_SHOP,
    NOT_AT_SHIPPING_BIN,
    INVALID_QUANTITY,
    INSUFFICIENT_FUNDS,
    INSUFFICIENT_CROPS,
    ACTION_TOO_LATE,
    INSUFFICIENT_STAMINA,
    RAIN_WATERS_CROPS,
    DAY_SUMMARY_PENDING,
    NO_DAY_SUMMARY,
    NOTHING_TO_INTERACT,
    VILLAGER_TALKED,
    CROP_GIFTED,
    GIFT_ALREADY_GIVEN,
    INTRO_ACKNOWLEDGED,
    INTRO_ALREADY_ACKNOWLEDGED,
    MARKET_HELD,
    MARKET_NOT_READY,
    NOT_AT_MARKET,
    MONTH_REPORT_CLOSED,
    TOOL_BOUGHT,
    TOOL_ALREADY_OWNED,
    TRAVELLED,
    ORDER_PLACED,
    NOT_SOLD_HERE,
    BAG_FULL,
    WAREHOUSE_FULL,
    NOT_AT_HOME,
    INSUFFICIENT_ITEMS,
    ITEMS_STORED,
    ITEMS_TAKEN,
    OUT_OF_SEASON,
    MATERIAL_GATHERED,
    SPOT_USED_UP,
    NOTHING_TO_GATHER,
    ITEM_CRAFTED,
    NOT_AT_WORKBENCH,
    MISSING_MATERIALS,
    STORAGE_FULL,
    WAREHOUSE_AT_FULL_SIZE,
    DOOR_USED,
    NOT_AT_DOOR,
    FURNITURE_PLACED,
    FURNITURE_PICKED_UP,
    NOT_FURNITURE,
    CANNOT_PLACE_THERE,
    NO_FURNITURE_THERE,
    NOT_IN_HOUSE,
    SCENE_ACKNOWLEDGED,
    NO_SCENE,
    MESSAGES_READ,
    STONE_FOUND,
    SLOT_ASSIGNED,
    SLOT_UNCHANGED,
}

const DAY_START_MINUTES := 360
const ACTION_CUTOFF_MINUTES := 1320
const REAL_SECONDS_PER_GAME_MINUTE := 0.15
const MAX_STAMINA := 20
## The chance a day is rainy, by CalendarRules.Season (HPA-1272).
const RAIN_CHANCES: Array[float] = [0.25, 0.35, 0.3, 0.15]
const DRY_NIGHTS_TO_WITHER := 2
const STARTING_MONEY := 15000
const TRAVEL_MINUTES := 30
## The maps with a parked kei truck, in MapId order.
const TRUCK_MAPS: Array[MapId] = [MapId.FARM, MapId.TOWN, MapId.HILLS]
## One display name per MapId, in MapId order (HPA-957). English source text,
## translated in assets/i18n/strings.csv.
const MAP_NAMES: Array[String] = ["Farm", "Town", "Hills", "Farmhouse"]

# Crop tables, indexed by CropKind. Which store sells a seed is
# CatalogRules' business, not the crop table's; which seasons a crop grows in
# is here (HPA-1272). The last six are the seasonal crops, in the order of the
# HPA-1277 rows of `crops.png`.
const CROP_KEYS: Array[StringName] = [
    &"turnip", &"potato", &"pumpkin", &"komatsuna", &"eggplant", &"melon",
    &"strawberry", &"tomato", &"corn", &"sweet_potato", &"daikon", &"napa_cabbage",
]
const WEATHER_KEYS: Array[StringName] = [&"sunny", &"rainy"]
const CROP_DISPLAY_NAMES: Array[String] = [
    "Turnip", "Potato", "Pumpkin", "Komatsuna", "Eggplant", "Melon",
    "Strawberry", "Tomato", "Corn", "Sweet potato", "Daikon", "Napa cabbage",
]
## One line per crop for the Bag detail card; English source text.
const CROP_NOTES: Array[String] = [
    "Cheapest and fastest of the town seeds.",
    "Best return per seed coin.",
    "Autumn's biggest earner per night.",
    "Fastest crop: two nights from seed to harvest. A good late planting.",
    "Four nights to grow; a steady summer middle ground.",
    "Premium and slow: nine nights from seed to harvest.",
    "A spring treat from Kumo Mart: six nights to ripen.",
    "Quick summer staple: four nights from seed to harvest.",
    "Summer's biggest earner per night, in seven nights.",
    "A good-value autumn root: five nights to grow.",
    "Hardy winter radish: four nights to grow.",
    "Winter's biggest earner per night, in six nights.",
]
## The seasons each crop grows in (CalendarRules.Season). Planting is
## refused outside them, and the first morning of a season withers the crops
## that do not grow in it.
const CROP_SEASONS: Array[Array] = [
    [CalendarRules.Season.SPRING],
    [CalendarRules.Season.SPRING],
    [CalendarRules.Season.AUTUMN],
    [CalendarRules.Season.SPRING, CalendarRules.Season.AUTUMN, CalendarRules.Season.WINTER],
    [CalendarRules.Season.SUMMER],
    [CalendarRules.Season.SUMMER],
    [CalendarRules.Season.SPRING],
    [CalendarRules.Season.SUMMER],
    [CalendarRules.Season.SUMMER],
    [CalendarRules.Season.AUTUMN],
    [CalendarRules.Season.WINTER],
    [CalendarRules.Season.WINTER],
]
const GROWTH_NIGHTS: Array[int] = [3, 5, 7, 2, 4, 9, 6, 4, 7, 5, 4, 6]
const SEED_PRICES: Array[int] = [2000, 3000, 7000, 1500, 4500, 11000, 6000, 3000, 7000, 3500, 2500, 5000]
const SALE_VALUES: Array[int] = [3500, 7500, 14000, 2600, 8000, 20000, 11000, 6000, 14500, 8000, 5500, 11000]
## Per FarmingAction: till, plant, water, harvest, then chop, mine, cut, dig.
const ACTION_MINUTES: Array[int] = [30, 20, 20, 20, 20, 20, 20, 20]
const ACTION_STAMINA: Array[int] = [3, 1, 2, 1, 2, 2, 1, 1]

static func starting_seed_counts() -> Array[int]:
    var counts := empty_crop_counts()
    counts[CropKind.TURNIP] = 3
    return counts

## One zero per crop, in CropKind order.
static func empty_crop_counts() -> Array[int]:
    var counts: Array[int] = []
    counts.resize(CropKind.size())
    counts.fill(0)
    return counts

static func crop_key(kind: CropKind) -> StringName:
    return CROP_KEYS[kind]

static func weather_key(weather: Weather) -> StringName:
    return WEATHER_KEYS[weather]

## The crop key as UI art file names spell it ("sweet-potato").
static func crop_slug(kind: CropKind) -> String:
    return String(CROP_KEYS[kind]).replace("_", "-")

static func crop_display_name(kind: CropKind) -> String:
    return CROP_DISPLAY_NAMES[kind]

static func crop_note(kind: CropKind) -> String:
    return CROP_NOTES[kind]

static func growth_nights(kind: CropKind) -> int:
    return GROWTH_NIGHTS[kind]

static func seed_price(kind: CropKind) -> int:
    return SEED_PRICES[kind]

static func sale_value(kind: CropKind) -> int:
    return SALE_VALUES[kind]

static func action_cost(action: FarmingAction) -> Dictionary:
    return {
        "minutes": ACTION_MINUTES[action],
        "stamina": ACTION_STAMINA[action],
    }

static func visual_stage(kind: CropKind, progress: int) -> int:
    var stage := int(floor(float(progress * 3) / float(growth_nights(kind))))
    return mini(3, stage)

## The most nights any crop needs; growth meters size their pips to it.
static func max_growth_nights() -> int:
    return GROWTH_NIGHTS.max()

## The seed the `2` key moves to: the next crop after `current`, in CropKind
## order and wrapping, that `seeds` (crop key -> count, as in snapshots) holds.
## Stays on `current` when no other seed is held.
static func next_held_seed(current: CropKind, seeds: Dictionary) -> CropKind:
    for step in range(1, CropKind.size()):
        var kind := ((int(current) + step) % CropKind.size()) as CropKind
        if int(seeds.get(crop_key(kind), 0)) > 0:
            return kind
    return current

## The seasons `kind` grows in, in CalendarRules.Season order.
static func crop_seasons(kind: CropKind) -> Array:
    return CROP_SEASONS[kind].duplicate()

static func grows_in(kind: CropKind, season: CalendarRules.Season) -> bool:
    return CROP_SEASONS[kind].has(season)

static func grows_on(kind: CropKind, day: int) -> bool:
    return grows_in(kind, CalendarRules.season_of_day(day))

## The next season after `day`'s season in which `kind` grows (wrapping).
static func next_growing_season(kind: CropKind, day: int) -> CalendarRules.Season:
    var current := int(CalendarRules.season_of_day(day))
    var count := CalendarRules.Season.size()
    for step in range(1, count + 1):
        var candidate := ((current + step) % count) as CalendarRules.Season
        if grows_in(kind, candidate):
            return candidate
    return CalendarRules.season_of_day(day)

## The last day of the unbroken run of seasons `kind` grows in that holds
## `day` (Komatsuna's runs from 1 September to 31 May), or -1 when it does not
## grow on `day`. The morning after it, the crop withers.
static func season_run_end(kind: CropKind, day: int) -> int:
    if not grows_on(kind, day):
        return -1
    var end := CalendarRules.season_end(day)
    for _season in CalendarRules.Season.size() - 1:
        if not grows_on(kind, end + 1):
            break
        end = CalendarRules.season_end(end + 1)
    return end

## The last day a seed of `kind` planted from `day` on still ripens before its
## seasons end, or -1 when it does not grow on `day`.
static func last_planting_day(kind: CropKind, day: int) -> int:
    var end := season_run_end(kind, day)
    return -1 if end < 0 else end - growth_nights(kind)

## Whether a seed planted on `day` and watered every night can be harvested
## before its season ends.
static func can_ripen(kind: CropKind, day: int) -> bool:
    return grows_on(kind, day) and day <= last_planting_day(kind, day)

static func is_mature(kind: CropKind, progress: int) -> bool:
    return progress >= growth_nights(kind)

## The first day a crop at `growth` can be harvested if it is watered every
## night from `current_day` on.
static func earliest_ready_day(kind: CropKind, growth: int, current_day: int) -> int:
    assert(growth >= 0 and growth <= growth_nights(kind))
    assert(current_day >= 1)
    return current_day + (growth_nights(kind) - growth)

static func evaluate_action_budget(
    time_minutes: int,
    stamina: int,
    cost: Dictionary,
) -> Dictionary:
    var next_time := time_minutes + int(cost["minutes"])
    if next_time > ACTION_CUTOFF_MINUTES:
        return {"ok": false, "code": CommandCode.ACTION_TOO_LATE}
    if stamina < int(cost["stamina"]):
        return {"ok": false, "code": CommandCode.INSUFFICIENT_STAMINA}
    return {
        "ok": true,
        "time_minutes": next_time,
        "stamina": stamina - int(cost["stamina"]),
    }

static func rain_chance(season: CalendarRules.Season) -> float:
    return RAIN_CHANCES[season]

static func weather_from_roll(roll: float, season: CalendarRules.Season) -> Weather:
    assert(roll >= 0.0 and roll < 1.0)
    return Weather.RAINY if roll < rain_chance(season) else Weather.SUNNY

## The weather of running day `day` for `roll`: the first and last days of
## every season are always sunny (HPA-958), so the field S5 looks back on was
## not lost to rain, and the morning it is found has its dry soil and dew.
static func weather_for_day(day: int, roll: float) -> Weather:
    if day == CalendarRules.season_end(day) or CalendarRules.is_season_start(day):
        return Weather.SUNNY
    return weather_from_roll(roll, CalendarRules.season_of_day(day))

## Where the truck parked on `location` can drive: the other truck maps, in
## MapId order. The house has no truck and is never a destination.
static func travel_destinations(location: MapId) -> Array[MapId]:
    var result: Array[MapId] = []
    if not TRUCK_MAPS.has(location):
        return result
    for map_id in TRUCK_MAPS:
        if map_id != location:
            result.append(map_id)
    return result

## Home is the farm and the farmhouse: the warehouse opens in both.
static func is_home(location: MapId) -> bool:
    return location == MapId.FARM or location == MapId.HOUSE

static func format_time(minutes: int) -> String:
    assert(minutes >= 0 and minutes < 1440)
    return "%02d:%02d" % [minutes / 60, minutes % 60]
