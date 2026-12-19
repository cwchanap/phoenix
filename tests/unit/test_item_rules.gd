extends GutTest
## HPA-1270: the one item table, stacks derived from counts, room checks
## for the bag and warehouse limits, and the four sort orders.

func test_table_holds_one_seed_and_one_crop_row_per_crop() -> void:
    # Plus the six hills materials (HPA-1273), the three workbench goods
    # (HPA-1274) and the eight pieces of furniture (HPA-1275).
    assert_eq(ItemRules.ITEMS.size(), 2 * GameRules.CropKind.size() + GatherRules.SpotKind.size() + 3 + 8)
    for kind in range(GameRules.CropKind.size()):
        var seed_id := ItemRules.seed_item(kind)
        var crop_id := ItemRules.crop_item(kind)
        assert_eq(seed_id, CatalogRules.seed_item(kind), "seeds keep their catalog ids")
        assert_eq(crop_id, GameRules.crop_key(kind), "crops keep their crop keys")
        assert_eq(ItemRules.type_of(seed_id), ItemRules.ItemType.SEED)
        assert_eq(ItemRules.type_of(crop_id), ItemRules.ItemType.CROP)
        assert_eq(ItemRules.crop_for(seed_id), kind)
        assert_eq(ItemRules.crop_for(crop_id), kind)
        assert_true(ResourceLoader.exists(ItemRules.icon_path(seed_id)), "%s icon" % seed_id)
        assert_true(ResourceLoader.exists(ItemRules.icon_path(crop_id)), "%s icon" % crop_id)
    assert_false(ItemRules.has_item(&"pebble"))
    assert_eq(ItemRules.display_name(&"melon_seeds"), "Melon seeds")
    assert_eq(ItemRules.display_name(&"melon"), "Melon")

func test_only_crops_sell_and_seeds_have_no_value() -> void:
    assert_eq(ItemRules.sale_value(&"turnip"), GameRules.sale_value(GameRules.CropKind.TURNIP))
    assert_eq(ItemRules.sale_value(&"melon"), 20000)
    assert_eq(ItemRules.sale_value(&"melon_seeds"), -1)
    assert_true(ItemRules.is_sellable(&"potato"))
    assert_false(ItemRules.is_sellable(&"potato_seeds"))

func test_stacks_are_derived_at_ninety_nine_apiece() -> void:
    assert_eq(ItemRules.STACK_SIZE, 99)
    assert_eq(ItemRules.BAG_STACKS, 40)
    assert_eq(ItemRules.WAREHOUSE_SIZES, [100, 150, 200, 300] as Array[int])
    assert_eq(ItemRules.stacks_for(0), 0)
    assert_eq(ItemRules.stacks_for(1), 1)
    assert_eq(ItemRules.stacks_for(99), 1)
    assert_eq(ItemRules.stacks_for(100), 2)
    assert_eq(ItemRules.stacks_for(250), 3)
    assert_eq(ItemRules.stacks_used({&"turnip": 100, &"melon_seeds": 3}), 3)

func test_room_tops_up_a_held_stack_before_opening_new_ones() -> void:
    # Two stacks used of a three-stack limit.
    var store := {&"turnip": 10, &"potato": 99}
    assert_eq(ItemRules.room_for(store, &"turnip", 3), 89 + 99, "top up, then one new stack")
    assert_eq(ItemRules.room_for(store, &"melon", 3), 99, "a new item opens the free stack")
    assert_true(ItemRules.fits(store, &"melon", 99, 3))
    assert_false(ItemRules.fits(store, &"melon", 100, 3))
    var full := {&"turnip": 10, &"potato": 99, &"pumpkin": 1}
    assert_eq(ItemRules.room_for(full, &"melon", 3), 0, "a full store opens nothing")
    assert_eq(ItemRules.room_for(full, &"turnip", 3), 89, "but tops up a partial stack")
    assert_eq(ItemRules.room_for(full, &"potato", 3), 0, "a full stack has no room")

func test_a_store_over_its_limit_only_tops_up() -> void:
    var over := {&"turnip": 5, &"potato": 99, &"pumpkin": 99}
    assert_eq(ItemRules.stacks_used(over), 3)
    assert_eq(ItemRules.room_for(over, &"turnip", 2), 94)
    assert_eq(ItemRules.room_for(over, &"melon", 2), 0)

func test_starting_bag_and_canonical_order() -> void:
    assert_eq(ItemRules.starting_bag(), {&"turnip_seeds": 3})
    var mixed := {"melon": 2, "turnip_seeds": 1, &"potato": 0}
    var canonical := ItemRules.canonical(mixed)
    assert_eq(canonical, {&"turnip_seeds": 1, &"melon": 2})
    assert_eq(canonical.keys(), [&"turnip_seeds", &"melon"], "table order, zeros dropped")
    assert_true(canonical.keys()[0] is StringName)
    assert_eq(ItemRules.added({}, &"turnip", 2), {&"turnip": 2})
    assert_eq(ItemRules.removed({&"turnip": 2}, &"turnip", 2), {})
    assert_eq(
        ItemRules.crop_counts({&"turnip_seeds": 3, &"melon": 1}, ItemRules.ItemType.SEED),
        {&"turnip": 3, &"potato": 0, &"pumpkin": 0, &"komatsuna": 0, &"eggplant": 0, &"melon": 0, &"strawberry": 0, &"tomato": 0, &"corn": 0, &"sweet_potato": 0, &"daikon": 0, &"napa_cabbage": 0},
    )

func _items(stacks: Array[Dictionary]) -> Array:
    var result: Array = []
    for stack in stacks:
        result.append("%s:%d" % [stack["item"], stack["count"]])
    return result

func test_sorted_stacks_split_big_counts_and_sort_four_ways() -> void:
    var store := {
        &"melon_seeds": 2,
        &"potato_seeds": 5,
        &"turnip": 120,
        &"potato": 7,
        &"melon": 1,
    }
    assert_eq(
        _items(ItemRules.sorted_stacks(store, ItemRules.SortOrder.TYPE)),
        ["potato_seeds:5", "melon_seeds:2", "turnip:99", "turnip:21", "potato:7", "melon:1"],
        "type: seeds then crops, table order inside",
    )
    assert_eq(
        _items(ItemRules.sorted_stacks(store, ItemRules.SortOrder.COUNT)),
        ["turnip:99", "turnip:21", "potato:7", "potato_seeds:5", "melon_seeds:2", "melon:1"],
        "count: biggest stack first",
    )
    assert_eq(
        _items(ItemRules.sorted_stacks(store, ItemRules.SortOrder.VALUE)),
        ["melon:1", "potato:7", "turnip:99", "turnip:21", "potato_seeds:5", "melon_seeds:2"],
        "value: dearest first, unsellable seeds last",
    )
    assert_eq(
        _items(ItemRules.sorted_stacks(store, ItemRules.SortOrder.NAME)),
        ["melon:1", "melon_seeds:2", "potato:7", "potato_seeds:5", "turnip:99", "turnip:21"],
        "name: alphabetical by shown name",
    )

func test_name_sort_follows_the_names_the_view_passes() -> void:
    var store := {&"turnip": 1, &"melon": 1}
    var names := {&"turnip": "Aaa", &"melon": "Zzz"}
    assert_eq(
        _items(ItemRules.sorted_stacks(store, ItemRules.SortOrder.NAME, names)),
        ["turnip:1", "melon:1"],
    )

func test_sort_cycles_through_the_four_orders() -> void:
    var order := ItemRules.SortOrder.TYPE
    var seen: Array = []
    for _step in ItemRules.SortOrder.size():
        seen.append(order)
        order = ItemRules.next_sort(order)
    assert_eq(order, ItemRules.SortOrder.TYPE)
    assert_eq(seen, [
        ItemRules.SortOrder.TYPE,
        ItemRules.SortOrder.COUNT,
        ItemRules.SortOrder.VALUE,
        ItemRules.SortOrder.NAME,
    ])
    assert_eq(ItemRules.SORT_KEYS.size(), ItemRules.SortOrder.size())
    assert_eq(ItemRules.SORT_NAMES.size(), ItemRules.SortOrder.size())
