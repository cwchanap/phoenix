class_name MorningFixture
extends RefCounted
## Test-only shipment lines for the two tallest morning layouts (HPA-1272):
## every sellable item (the twelve crops and, since HPA-1274, the three
## workbench goods) as dense count chips, and exactly six crops as three
## named compact rows. Counts are ordinary multi-stack shipments, and the
## six cover the longest crop names in English and Japanese.

const DENSE_COUNTS := {
    &"turnip": 148, &"potato": 99, &"pumpkin": 12, &"komatsuna": 230,
    &"eggplant": 45, &"melon": 18, &"strawberry": 64, &"tomato": 120,
    &"corn": 37, &"sweet_potato": 99, &"daikon": 199, &"napa_cabbage": 26,
    &"bamboo_basket": 12, &"charcoal": 148, &"clay_pot": 40,
}
const SIX_COUNTS := {
    &"sweet_potato": 148, &"napa_cabbage": 99, &"strawberry": 120,
    &"komatsuna": 230, &"corn": 64, &"eggplant": 199,
}

## Shipment lines for `counts` (item id -> count), each at its sale value.
static func shipments(counts: Dictionary) -> Array:
    var result := []
    for item in counts:
        var quantity := int(counts[item])
        result.append({
            "item": item,
            "quantity": quantity,
            "amount": quantity * ItemRules.sale_value(item),
        })
    return result

static func income(lines: Array) -> int:
    var total := 0
    for line in lines:
        total += int(line["amount"])
    return total
