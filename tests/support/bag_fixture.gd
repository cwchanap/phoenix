class_name BagFixture
extends RefCounted
## Test-only helpers for seeding a session's bag (HPA-1270): the old
## per-crop `seeds`/`harvested` fixtures map onto the one bag map.

## `bag` with every row of `type` replaced by `counts` (crop key -> count).
static func with_counts(bag: Dictionary, type: ItemRules.ItemType, counts: Dictionary) -> Dictionary:
    var result := ItemRules.canonical(bag)
    for kind in range(GameRules.CropKind.size()):
        var id := (
            ItemRules.seed_item(kind) if type == ItemRules.ItemType.SEED else ItemRules.crop_item(kind)
        )
        result.erase(id)
        var count := int(counts.get(GameRules.crop_key(kind), counts.get(String(GameRules.crop_key(kind)), 0)))
        if count > 0:
            result[id] = count
    return ItemRules.canonical(result)

static func seeds(state: Dictionary, counts: Dictionary) -> void:
    state["bag"] = with_counts(state["bag"], ItemRules.ItemType.SEED, counts)

static func harvested(state: Dictionary, counts: Dictionary) -> void:
    state["bag"] = with_counts(state["bag"], ItemRules.ItemType.CROP, counts)

## Pokes a live session's bag like the old `_harvested_counts` fixtures did:
## `counts` is one harvested count per CropKind.
static func set_harvested(session: GameSession, counts: Array[int]) -> void:
    var by_key: Dictionary = {}
    for kind in counts.size():
        by_key[GameRules.crop_key(kind)] = counts[kind]
    session.set("_bag", with_counts(session.get("_bag"), ItemRules.ItemType.CROP, by_key))
