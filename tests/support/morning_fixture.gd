class_name MorningFixture
extends RefCounted
## Test-only shipment lines for the two tallest morning layouts (HPA-1272):
## all twelve crops as dense count chips, and exactly six crops as three
## named compact rows. Counts are ordinary multi-stack shipments, and the
## six cover the longest crop names in English and Japanese.

const DENSE_COUNTS := {
    &"turnip": 148, &"potato": 99, &"pumpkin": 12, &"komatsuna": 230,
    &"eggplant": 45, &"melon": 18, &"strawberry": 64, &"tomato": 120,
    &"corn": 37, &"sweet_potato": 99, &"daikon": 199, &"napa_cabbage": 26,
}
const SIX_COUNTS := {
    &"sweet_potato": 148, &"napa_cabbage": 99, &"strawberry": 120,
    &"komatsuna": 230, &"corn": 64, &"eggplant": 199,
}

## Shipment lines for `counts` (crop key -> count), each at its sale value.
static func shipments(counts: Dictionary) -> Array:
    var result := []
    for crop in counts:
        var quantity := int(counts[crop])
        var kind := GameRules.CROP_KEYS.find(crop)
        result.append({
            "crop": crop,
            "quantity": quantity,
            "amount": quantity * GameRules.sale_value(kind),
        })
    return result

static func income(lines: Array) -> int:
    var total := 0
    for line in lines:
        total += int(line["amount"])
    return total
