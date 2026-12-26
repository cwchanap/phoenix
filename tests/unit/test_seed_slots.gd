extends GutTest

const SPRING_DAY := 1
const SUMMER_DAY := 93

func _empty_slots() -> Array[StringName]:
	var slots: Array[StringName] = []
	slots.resize(SeedSlots.SLOT_COUNT)
	slots.fill(&"")
	return slots

func test_initial_slots_puts_turnip_in_slot_one_and_leaves_rest_empty() -> void:
	var slots := SeedSlots.initial_slots()
	assert_eq(slots.size(), 8)
	assert_eq(slots[0], &"turnip_seeds")
	for index in range(1, 8):
		assert_eq(slots[index], &"")

func test_slot_state_and_pickability_follow_closed_rules() -> void:
	var bag := {&"turnip_seeds": 2, &"tomato_seeds": 1}
	assert_eq(SeedSlots.slot_state(&"", bag, SPRING_DAY), SeedSlots.State.EMPTY)
	assert_false(SeedSlots.can_pick(&"", bag))

	assert_eq(SeedSlots.slot_state(&"turnip_seeds", bag, SPRING_DAY), SeedSlots.State.READY)
	assert_true(SeedSlots.can_pick(&"turnip_seeds", bag))

	assert_eq(
		SeedSlots.slot_state(&"tomato_seeds", bag, SPRING_DAY),
		SeedSlots.State.OUT_OF_SEASON,
	)
	assert_true(SeedSlots.can_pick(&"tomato_seeds", bag))

	# Run out beats out of season.
	assert_eq(
		SeedSlots.slot_state(&"pumpkin_seeds", bag, SPRING_DAY),
		SeedSlots.State.RUN_OUT,
	)
	assert_false(SeedSlots.can_pick(&"pumpkin_seeds", bag))

func test_auto_fill_order_and_uniqueness() -> void:
	var slots := SeedSlots.initial_slots()
	var bag := {&"turnip_seeds": 3, &"potato_seeds": 2}
	# Existing seed keeps its slot.
	slots = SeedSlots.auto_fill(slots, &"turnip_seeds", bag)
	assert_eq(slots[0], &"turnip_seeds")
	assert_eq(slots[1], &"")
	# Non-seeds are ignored.
	assert_eq(SeedSlots.auto_fill(slots, &"turnip", bag), slots)
	assert_eq(SeedSlots.auto_fill(slots, &"wood", bag), slots)
	# Empty slot comes first.
	slots = SeedSlots.auto_fill(slots, &"potato_seeds", bag)
	assert_eq(slots[1], &"potato_seeds")
	# Fill remaining 6 slots with held seeds; 9th held seed waits.
	var held_eight: Array[StringName] = [
		&"turnip_seeds", &"potato_seeds", &"strawberry_seeds", &"komatsuna_seeds",
		&"tomato_seeds", &"corn_seeds", &"eggplant_seeds", &"melon_seeds",
	]
	bag = {}
	for seed_id in held_eight:
		bag[seed_id] = 1
		slots = SeedSlots.auto_fill(slots, seed_id, bag)
	assert_eq(slots, held_eight)
	bag[&"pumpkin_seeds"] = 1
	assert_eq(SeedSlots.auto_fill(slots, &"pumpkin_seeds", bag), held_eight)
	# Run-out slot is replaced in slot order once no slot is empty.
	bag.erase(&"potato_seeds")
	var filled := SeedSlots.auto_fill(slots, &"pumpkin_seeds", bag)
	assert_eq(filled[1], &"pumpkin_seeds")
	assert_eq(SeedSlots.index_of(filled, &"potato_seeds"), -1)
	assert_eq(filled.count(&"pumpkin_seeds"), 1)

func test_assign_handles_place_swap_move_empty_and_remove() -> void:
	var slots := SeedSlots.initial_slots()
	# Assign unslotted seed to empty slot.
	slots = SeedSlots.assign(slots, &"corn_seeds", 3)
	assert_eq(slots[3], &"corn_seeds")
	# Assign unslotted seed over occupied slot replaces it.
	slots = SeedSlots.assign(slots, &"potato_seeds", 0)
	assert_eq(slots[0], &"potato_seeds")
	assert_eq(SeedSlots.index_of(slots, &"turnip_seeds"), -1)
	# Swap two occupied slots.
	slots = SeedSlots.assign(slots, &"corn_seeds", 0)
	assert_eq(slots[0], &"corn_seeds")
	assert_eq(slots[3], &"potato_seeds")
	# Move to an empty slot swaps, leaving old slot empty.
	slots = SeedSlots.assign(slots, &"corn_seeds", 5)
	assert_eq(slots[5], &"corn_seeds")
	assert_eq(slots[0], &"")
	# Pressing a seed's own slot takes it out.
	slots = SeedSlots.assign(slots, &"corn_seeds", 5)
	assert_eq(slots[5], &"")
	# Non-seed or out-of-range index leaves slots unchanged.
	assert_eq(SeedSlots.assign(slots, &"turnip", 0), slots)
	assert_eq(SeedSlots.assign(slots, &"corn_seeds", -1), slots)
	assert_eq(SeedSlots.assign(slots, &"corn_seeds", 8), slots)
