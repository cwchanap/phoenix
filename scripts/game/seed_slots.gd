class_name SeedSlots
extends RefCounted
## Stateless rules for the eight HUD seed slots (PHX-83). Each entry is a seed
## item id from ItemRules (or &"" when empty), with no seed appearing twice.

const SLOT_COUNT := 8

enum State { READY, OUT_OF_SEASON, RUN_OUT, EMPTY }

static func initial_slots() -> Array[StringName]:
	var slots: Array[StringName] = []
	slots.resize(SLOT_COUNT)
	slots.fill(&"")
	slots[0] = &"turnip_seeds"
	return slots

static func canonical_slots(raw: Array) -> Array[StringName]:
	var slots: Array[StringName] = []
	slots.resize(SLOT_COUNT)
	for index in SLOT_COUNT:
		slots[index] = StringName(raw[index]) if index < raw.size() else &""
	return slots

static func is_seed_item(item_id: StringName) -> bool:
	return (
		item_id != &""
		and ItemRules.has_item(item_id)
		and ItemRules.type_of(item_id) == ItemRules.ItemType.SEED
	)

static func index_of(slots: Array[StringName], seed_id: StringName) -> int:
	if seed_id == &"":
		return -1
	return slots.find(seed_id)

static func can_pick(seed_id: StringName, bag: Dictionary) -> bool:
	return seed_id != &"" and ItemRules.count_in(bag, seed_id) > 0

## Run out takes precedence over out of season.
static func slot_state(seed_id: StringName, bag: Dictionary, day: int) -> State:
	if seed_id == &"":
		return State.EMPTY
	if ItemRules.count_in(bag, seed_id) <= 0:
		return State.RUN_OUT
	if not GameRules.grows_on(ItemRules.crop_for(seed_id), day):
		return State.OUT_OF_SEASON
	return State.READY

## Places a newly entered seed in its existing slot, else the first empty slot,
## else the first run-out slot. Leaves slots untouched when all eight hold seeds
## or the item is not a seed.
static func auto_fill(
	slots: Array[StringName], seed_id: StringName, bag: Dictionary
) -> Array[StringName]:
	var result: Array[StringName] = slots.duplicate()
	if not is_seed_item(seed_id) or index_of(result, seed_id) != -1:
		return result
	for index in result.size():
		if result[index] == &"":
			result[index] = seed_id
			return result
	for index in result.size():
		if ItemRules.count_in(bag, result[index]) <= 0:
			result[index] = seed_id
			return result
	return result

## Assigns `seed_id` to `index`: pressing its own slot takes it out; pressing
## another slot swaps (clearing the old slot when the target is empty); a seed
## with no slot replaces the target.
static func assign(
	slots: Array[StringName], seed_id: StringName, index: int
) -> Array[StringName]:
	var result: Array[StringName] = slots.duplicate()
	if index < 0 or index >= SLOT_COUNT or not is_seed_item(seed_id):
		return result
	var current := index_of(result, seed_id)
	if current == index:
		result[index] = &""
	elif current != -1:
		var displaced := result[index]
		result[index] = seed_id
		result[current] = displaced
	else:
		result[index] = seed_id
	return result
