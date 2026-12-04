class_name GameRules
extends RefCounted

enum CropKind { TURNIP, POTATO, PUMPKIN, KOMATSUNA, EGGPLANT, MELON }
enum FarmingAction { HOE, SEEDS, WATERING_CAN, HANDS }
enum Weather { SUNNY, RAINY }
enum MapId { FARM, TOWN }
enum CommandCode {
    SEED_SELECTED,
    SOIL_TILLED,
    CROP_PLANTED,
    CROP_WATERED,
    CROP_HARVESTED,
    SEEDS_PURCHASED,
    CROP_DEPOSITED,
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
    FINALE_TRIGGERED,
    MARKET_NOT_READY,
    NOT_AT_MARKET,
    FINALE_ALREADY_TRIGGERED,
    TOOL_BOUGHT,
    TOOL_ALREADY_OWNED,
    TRAVELLED,
    ORDER_PLACED,
    ORDERS_CLOSED,
    NOT_SOLD_HERE,
    BAG_FULL,
    WAREHOUSE_FULL,
    NOT_AT_HOME,
    INSUFFICIENT_ITEMS,
    ITEMS_STORED,
    ITEMS_TAKEN,
}

const DAY_START_MINUTES := 360
const ACTION_CUTOFF_MINUTES := 1320
const REAL_SECONDS_PER_GAME_MINUTE := 0.15
const MAX_STAMINA := 20
const MAX_DAY := 14
const RAIN_CHANCE := 0.25
const DRY_NIGHTS_TO_WITHER := 2
const STARTING_MONEY := 150
const TRAVEL_MINUTES := 30

# Crop tables, indexed by CropKind. The first three grow from town seeds; the
# last three are the Kumo Mart specialty crops (HPA-1339). Which store sells a
# seed is CatalogRules' business, not the crop table's.
const CROP_KEYS: Array[StringName] = [
    &"turnip", &"potato", &"pumpkin", &"komatsuna", &"eggplant", &"melon",
]
const WEATHER_KEYS: Array[StringName] = [&"sunny", &"rainy"]
const CROP_DISPLAY_NAMES: Array[String] = [
    "Turnip", "Potato", "Pumpkin", "Komatsuna", "Eggplant", "Melon",
]
## One line per crop for the Bag detail card; English source text.
const CROP_NOTES: Array[String] = [
    "Cheapest and fastest of the town seeds.",
    "Best return per seed coin.",
    "The town's biggest earner per night.",
    "Fastest crop: two nights from seed to harvest. A good late planting.",
    "Four nights to grow; fills the gap between Turnip and Potato.",
    "Premium and slow: nine nights. Plant by Day 5 to sell it.",
]
const GROWTH_NIGHTS: Array[int] = [3, 5, 7, 2, 4, 9]
const SEED_PRICES: Array[int] = [20, 30, 70, 15, 45, 110]
const SALE_VALUES: Array[int] = [35, 75, 140, 26, 80, 200]
const ACTION_MINUTES: Array[int] = [30, 20, 20, 20]
const ACTION_STAMINA: Array[int] = [3, 1, 2, 1]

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

## The last day a seed planted today can still ripen by the final day.
static func last_planting_day(kind: CropKind) -> int:
    return MAX_DAY - growth_nights(kind)

static func is_mature(kind: CropKind, progress: int) -> bool:
    return progress >= growth_nights(kind)

static func earliest_ready_day(kind: CropKind, growth: int, current_day: int) -> int:
    assert(growth >= 0 and growth <= growth_nights(kind))
    assert(current_day >= 1 and current_day <= MAX_DAY)
    var ready_day := current_day + (growth_nights(kind) - growth)
    return ready_day if ready_day <= MAX_DAY else -1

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

static func shipment_payout(counts: Dictionary) -> Dictionary:
    var lines: Array[Dictionary] = []
    var total := 0
    for kind in range(CropKind.size()):
        var key := crop_key(kind)
        var quantity: int = counts.get(key, 0)
        assert(quantity >= 0)
        if quantity == 0:
            continue
        var amount := quantity * sale_value(kind)
        lines.append({"crop": key, "quantity": quantity, "amount": amount})
        total += amount
    return {"lines": lines, "total": total}

static func weather_from_roll(roll: float) -> Weather:
    assert(roll >= 0.0 and roll < 1.0)
    return Weather.RAINY if roll < RAIN_CHANCE else Weather.SUNNY

static func format_time(minutes: int) -> String:
    assert(minutes >= 0 and minutes < 1440)
    return "%02d:%02d" % [minutes / 60, minutes % 60]
