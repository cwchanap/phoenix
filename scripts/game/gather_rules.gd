class_name GatherRules
extends RefCounted
## The hills gathering table (HPA-1273): one row per kind of spot. A spot
## takes `hits` Space presses, each giving `pieces` of its material, then
## shows its used-up art and comes back after `regrow_nights` nights. What a
## hit costs in minutes and stamina is its action's cost in GameRules, so the
## crafted tools of HPA-1274 lower it at `CatalogRules.effective_action_cost()`
## like any farming tool. Every number is a first guess. Stateless.

enum SpotKind { CEDAR, BOULDER, ORE_VEIN, BAMBOO, REED_BED, CLAY_BANK }

## `art` names the `cutouts/<art>.png` ready frame; `<art>-used.png` is the
## used-up frame on the same canvas. `verb` is English source text.
const SPOTS: Array[Dictionary] = [
    {
        "key": &"cedar", "item": &"wood", "action": GameRules.FarmingAction.CHOP,
        "hits": 3, "pieces": 1, "regrow_nights": 5, "art": "cedar", "verb": "Chop wood",
    },
    {
        "key": &"boulder", "item": &"stone", "action": GameRules.FarmingAction.MINE,
        "hits": 3, "pieces": 1, "regrow_nights": 4, "art": "boulder", "verb": "Mine stone",
    },
    {
        "key": &"ore_vein", "item": &"iron_ore", "action": GameRules.FarmingAction.MINE,
        "hits": 3, "pieces": 1, "regrow_nights": 6, "art": "ore-vein", "verb": "Mine iron ore",
    },
    {
        "key": &"bamboo", "item": &"bamboo", "action": GameRules.FarmingAction.CUT,
        "hits": 1, "pieces": 2, "regrow_nights": 2, "art": "bamboo-clump", "verb": "Cut bamboo",
    },
    {
        "key": &"reed_bed", "item": &"reed", "action": GameRules.FarmingAction.CUT,
        "hits": 1, "pieces": 2, "regrow_nights": 2, "art": "reed-bed", "verb": "Cut reeds",
    },
    {
        "key": &"clay_bank", "item": &"clay", "action": GameRules.FarmingAction.DIG,
        "hits": 1, "pieces": 2, "regrow_nights": 3, "art": "clay-bank", "verb": "Dig clay",
    },
]

static func key(kind: SpotKind) -> StringName:
    return SPOTS[kind]["key"]

static func kind_for_key(spot_key: StringName) -> int:
    for kind in SPOTS.size():
        if SPOTS[kind]["key"] == spot_key:
            return kind
    return -1

## The bag item one hit gives.
static func item(kind: SpotKind) -> StringName:
    return SPOTS[kind]["item"]

static func action(kind: SpotKind) -> GameRules.FarmingAction:
    return SPOTS[kind]["action"]

static func hits(kind: SpotKind) -> int:
    return int(SPOTS[kind]["hits"])

static func pieces(kind: SpotKind) -> int:
    return int(SPOTS[kind]["pieces"])

static func regrow_nights(kind: SpotKind) -> int:
    return int(SPOTS[kind]["regrow_nights"])

static func verb(kind: SpotKind) -> String:
    return String(SPOTS[kind]["verb"])

static func is_gather_action(farming_action: Variant) -> bool:
    return (
        farming_action is int
        and farming_action >= GameRules.FarmingAction.CHOP
        and farming_action <= GameRules.FarmingAction.DIG
    )

static func art_path(kind: SpotKind, used_up: bool) -> String:
    return "res://assets/sprites/world-v2/cutouts/%s%s.png" % [
        SPOTS[kind]["art"], "-used" if used_up else "",
    ]
