extends GutTest
## HPA-1275 session rules: the farmhouse door, sleeping only at the futon,
## the warehouse at home, placing and picking up furniture, crafting and
## selling it, and the saved layout.

const FARM_DOOR := WorldContract.HOUSE_DOOR_CELL
const HOUSE_DOOR := HouseContract.DOOR_CELL
const FUTON := HouseContract.BED_CELL
const BENCH := WorldContract.WORKBENCH_CELL
const BIN := WorldContract.SHIPPING_CELL
const TATAMI := &"tatami_mat"
const TABLE := &"low_table"
const CUSHION := &"floor_cushion"
const SCREEN := &"folding_screen"
const NOBODY: Array[Vector2i] = []

func _session() -> GameSession:
    return GameSession.new(func() -> float: return 0.9)

func _restore_with(session: GameSession, fields: Dictionary) -> void:
    var state := session.state()
    for key in fields:
        state[key] = fields[key]
    assert_eq(SessionStateValidator.state_error(state), "")
    assert_true(session.restore_state(state))

## A session indoors holding `bag` and the pieces already `furniture`.
func _indoors(bag: Dictionary, furniture: Array = [], warehouse := {}) -> GameSession:
    var session := _session()
    _restore_with(session, {"bag": bag, "furniture": furniture, "warehouse": warehouse})
    HouseFixture.enter(session)
    return session

func _piece(item_id: StringName, cell: Vector2i, flipped := false) -> Dictionary:
    return HouseFixture.piece(item_id, cell, flipped)

func _location(session: GameSession) -> int:
    return session.snapshot()["location"]

func _assert_unchanged(session: GameSession, before: Dictionary, label := "") -> void:
    assert_eq(session.snapshot(), before, "a refusal changes nothing %s" % label)

# --- the door ---------------------------------------------------------------

func test_the_door_goes_in_and_out_for_free_at_any_hour() -> void:
    var session := _session()
    var before := session.snapshot()
    assert_eq(_location(session), GameRules.MapId.FARM)
    assert_eq(session.use_door(FARM_DOOR), GameRules.CommandCode.DOOR_USED)
    assert_eq(_location(session), GameRules.MapId.HOUSE)
    assert_eq(session.use_door(HOUSE_DOOR), GameRules.CommandCode.DOOR_USED)
    assert_eq(_location(session), GameRules.MapId.FARM)
    assert_eq(session.snapshot(), before, "no minute, stamina, item or day moved")

    # Past the farming cutoff a farmer can still go in and out; S1 has
    # already played, so the evening visit records nothing new (HPA-957).
    _restore_with(session, {
        "time_minutes": GameRules.ACTION_CUTOFF_MINUTES,
        "story": {&"s1_chat": 1},
    })
    before = session.snapshot()
    assert_eq(session.use_door(FARM_DOOR), GameRules.CommandCode.DOOR_USED)
    assert_eq(session.use_door(HOUSE_DOOR), GameRules.CommandCode.DOOR_USED)
    assert_eq(session.snapshot(), before)

func test_a_door_refuses_the_wrong_cell_or_the_wrong_map() -> void:
    var session := _session()
    var before := session.snapshot()
    for target in [HOUSE_DOOR, BIN, WorldContract.TRUCK_CELL, null, "door", Vector2(23, 10)]:
        assert_eq(session.use_door(target), GameRules.CommandCode.NOT_AT_DOOR, "farm: %s" % [target])
    assert_eq(session.snapshot(), before)

    HouseFixture.enter(session)
    before = session.snapshot()
    for target in [FARM_DOOR, FUTON, Vector2i(7, 0), null]:
        assert_eq(session.use_door(target), GameRules.CommandCode.NOT_AT_DOOR, "house: %s" % [target])
    assert_eq(session.snapshot(), before)

    # The farm door means nothing in town or the hills.
    for destination in [GameRules.MapId.TOWN, GameRules.MapId.HILLS]:
        var traveller := _session()
        assert_eq(traveller.travel(WorldContract.TRUCK_CELL, destination), GameRules.CommandCode.TRAVELLED)
        var away := traveller.snapshot()
        assert_eq(traveller.use_door(FARM_DOOR), GameRules.CommandCode.NOT_AT_DOOR)
        assert_eq(traveller.use_door(HOUSE_DOOR), GameRules.CommandCode.NOT_AT_DOOR)
        assert_eq(traveller.snapshot(), away)

func test_the_door_works_over_a_pending_morning_summary() -> void:
    var session := _session()
    assert_eq(HouseFixture.sleep(session), GameRules.CommandCode.DAY_ADVANCED)
    assert_not_null(session.snapshot()["pending_morning_summary"])
    assert_eq(session.use_door(FARM_DOOR), GameRules.CommandCode.DOOR_USED)
    assert_eq(_location(session), GameRules.MapId.HOUSE)
    assert_eq(session.use_door(HOUSE_DOOR), GameRules.CommandCode.DOOR_USED)
    assert_eq(_location(session), GameRules.MapId.FARM)
    assert_not_null(session.snapshot()["pending_morning_summary"], "the summary is still waiting")

func test_a_truck_never_lists_the_house_and_the_house_has_no_truck() -> void:
    assert_eq(
        GameRules.travel_destinations(GameRules.MapId.FARM),
        [GameRules.MapId.TOWN, GameRules.MapId.HILLS] as Array[GameRules.MapId],
    )
    for location in GameRules.TRUCK_MAPS:
        assert_false(GameRules.travel_destinations(location).has(GameRules.MapId.HOUSE))
    assert_eq(GameRules.travel_destinations(GameRules.MapId.HOUSE).size(), 0)
    var session := _indoors({})
    var before := session.snapshot()
    for target in [WorldContract.TRUCK_CELL, Vector2i(-1, -1), HOUSE_DOOR]:
        assert_eq(
            session.travel(target, GameRules.MapId.TOWN),
            GameRules.CommandCode.NOTHING_TO_INTERACT,
            "no drive from the house at %s" % [target],
        )
    _assert_unchanged(session, before)
    var driver := _session()
    before = driver.snapshot()
    assert_eq(
        driver.travel(WorldContract.TRUCK_CELL, GameRules.MapId.HOUSE),
        GameRules.CommandCode.NOTHING_TO_INTERACT,
        "the house is no destination",
    )
    _assert_unchanged(driver, before)
    assert_true(GameRules.is_home(GameRules.MapId.FARM))
    assert_true(GameRules.is_home(GameRules.MapId.HOUSE))
    assert_false(GameRules.is_home(GameRules.MapId.TOWN))
    assert_false(GameRules.is_home(GameRules.MapId.HILLS))

# --- sleeping -----------------------------------------------------------------

func test_sleep_works_only_at_the_futon_indoors() -> void:
    var session := _session()
    var before := session.snapshot()
    # The old bed cell on the farm is now the door; no farm cell sleeps.
    for target in [FARM_DOOR, FUTON, HOUSE_DOOR, null]:
        assert_eq(session.sleep(target), GameRules.CommandCode.NOT_AT_BED, "farm: %s" % [target])
    assert_eq(session.snapshot(), before)

    HouseFixture.enter(session)
    before = session.snapshot()
    for target in [HOUSE_DOOR, FARM_DOOR, Vector2i(4, 0), Vector2i(3, 1), null, "bed"]:
        assert_eq(session.sleep(target), GameRules.CommandCode.NOT_AT_BED, "house: %s" % [target])
    assert_eq(session.snapshot(), before)

    var traveller := _session()
    assert_eq(traveller.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN), GameRules.CommandCode.TRAVELLED)
    assert_eq(traveller.sleep(FUTON), GameRules.CommandCode.NOT_AT_BED, "town")

    assert_eq(session.sleep(FUTON), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(int(session.snapshot()["day"]), 2)
    assert_eq(_location(session), GameRules.MapId.HOUSE, "the farmer wakes where he lay down")

func test_location_is_never_saved_so_a_continue_starts_on_the_farm() -> void:
    var session := _indoors({})
    assert_false(session.state().has("location"))
    var restored := _session()
    assert_true(restored.restore_state(session.state()))
    assert_eq(_location(restored), GameRules.MapId.FARM)

# --- the warehouse at home ------------------------------------------------------

func test_the_warehouse_opens_in_the_house_and_not_in_town_or_the_hills() -> void:
    var session := _session()
    _restore_with(session, {"bag": {&"wood": 5}, "warehouse": {&"stone": 8}})
    assert_eq(session.take_from_warehouse(&"stone", 3), GameRules.CommandCode.ITEMS_TAKEN, "farm")
    HouseFixture.enter(session)
    assert_eq(session.take_from_warehouse(&"stone", 3), GameRules.CommandCode.ITEMS_TAKEN, "house")
    assert_eq(session.snapshot()["warehouse"], {&"stone": 2})
    assert_eq(session.snapshot()["bag"], {&"wood": 5, &"stone": 6})
    assert_eq(session.send_to_warehouse(&"wood", 5), GameRules.CommandCode.ITEMS_STORED, "sending works anywhere")
    assert_eq(session.use_door(HOUSE_DOOR), GameRules.CommandCode.DOOR_USED)
    for destination in [GameRules.MapId.TOWN, GameRules.MapId.HILLS]:
        var traveller := _session()
        _restore_with(traveller, {"warehouse": {&"stone": 8}})
        assert_eq(traveller.travel(WorldContract.TRUCK_CELL, destination), GameRules.CommandCode.TRAVELLED)
        var away := traveller.snapshot()
        assert_eq(traveller.take_from_warehouse(&"stone", 1), GameRules.CommandCode.NOT_AT_HOME)
        assert_eq(traveller.snapshot(), away)

# --- placing -------------------------------------------------------------------

func test_placing_moves_one_piece_from_the_bag_to_the_floor_for_free() -> void:
    var session := _indoors({TABLE: 2, CUSHION: 1})
    var before := session.snapshot()
    assert_eq(
        session.place_furniture(TABLE, Vector2i(2, 3), false, NOBODY),
        GameRules.CommandCode.FURNITURE_PLACED,
    )
    var after := session.snapshot()
    assert_eq(after["furniture"], [_piece(TABLE, Vector2i(2, 3))])
    assert_eq(after["bag"], {TABLE: 1, CUSHION: 1})
    assert_eq(after["time_minutes"], before["time_minutes"], "no clock cost")
    assert_eq(after["stamina"], before["stamina"], "no stamina cost")
    assert_eq(after["money"], before["money"])
    assert_eq(
        session.place_furniture(TABLE, Vector2i(5, 3), true, NOBODY),
        GameRules.CommandCode.FURNITURE_PLACED,
    )
    assert_eq(session.place_furniture(CUSHION, Vector2i(3, 5), false, NOBODY), GameRules.CommandCode.FURNITURE_PLACED)
    assert_eq(session.snapshot()["furniture"], [
        _piece(TABLE, Vector2i(2, 3)), _piece(TABLE, Vector2i(5, 3), true), _piece(CUSHION, Vector2i(3, 5)),
    ], "in the order placed")
    assert_eq(session.snapshot()["bag"], {})

func test_every_refusal_of_the_placement_rule_changes_nothing() -> void:
    var bag := {TATAMI: 2, TABLE: 2, CUSHION: 2, SCREEN: 1}
    var layout := [_piece(TATAMI, Vector2i(1, 4)), _piece(TABLE, Vector2i(5, 5))]
    var feet: Array[Vector2i] = [Vector2i(7, 3)]
    var cases := [
        ["off the floor, east", CUSHION, Vector2i(10, 3), false],
        ["off the floor, south", CUSHION, Vector2i(2, 8), false],
        ["off the floor, west", CUSHION, Vector2i(-1, 3), false],
        ["off the floor, north", CUSHION, Vector2i(2, -1), false],
        ["a table past the east wall", TABLE, Vector2i(9, 2), false],
        ["a flipped table past the south wall", TABLE, Vector2i(2, 7), true],
        ["a mat past the corner", TATAMI, Vector2i(9, 7), false],
        ["on the futon", CUSHION, FUTON, false],
        ["on the futon's second cell", CUSHION, Vector2i(4, 0), false],
        ["a table reaching the futon", TABLE, Vector2i(2, 0), false],
        ["the first door cell", CUSHION, Vector2i(6, 0), false],
        ["the second door cell", CUSHION, Vector2i(7, 0), false],
        ["a mat over the door bay", TATAMI, Vector2i(6, 0), false],
        ["a mat on a mat", TATAMI, Vector2i(2, 5), false],
        ["a table on a table", TABLE, Vector2i(6, 5), false],
        ["a flipped table across a table", TABLE, Vector2i(5, 4), true],
        ["a cushion under the farmer", CUSHION, Vector2i(7, 3), false],
        ["a table under the farmer", TABLE, Vector2i(6, 3), false],
    ]
    for entry in cases:
        var session := _indoors(bag, layout)
        var before := session.snapshot()
        assert_eq(
            session.place_furniture(entry[1], entry[2], entry[3], feet),
            GameRules.CommandCode.CANNOT_PLACE_THERE,
            String(entry[0]),
        )
        assert_eq(
            session.preview_place(entry[1], entry[2], entry[3], feet),
            GameRules.CommandCode.CANNOT_PLACE_THERE,
            "preview: %s" % entry[0],
        )
        _assert_unchanged(session, before, String(entry[0]))

func test_the_rule_allows_a_table_on_a_mat_a_mat_under_a_table_and_a_mat_under_the_farmer() -> void:
    var feet: Array[Vector2i] = [Vector2i(7, 3)]
    var session := _indoors({TATAMI: 2, TABLE: 1}, [_piece(TATAMI, Vector2i(2, 3))])
    assert_eq(session.place_furniture(TABLE, Vector2i(2, 3), false, NOBODY), GameRules.CommandCode.FURNITURE_PLACED)
    var under := _indoors({TATAMI: 1}, [_piece(TABLE, Vector2i(4, 4))])
    assert_eq(under.place_furniture(TATAMI, Vector2i(4, 4), false, NOBODY), GameRules.CommandCode.FURNITURE_PLACED)
    var beneath := _indoors({TATAMI: 1})
    assert_eq(beneath.place_furniture(TATAMI, Vector2i(6, 3), false, feet), GameRules.CommandCode.FURNITURE_PLACED)

func test_a_flipped_table_covers_the_cells_the_flip_gives_it() -> void:
    var session := _indoors({TABLE: 1, CUSHION: 2, TATAMI: 1})
    assert_eq(session.place_furniture(TABLE, Vector2i(3, 3), true, NOBODY), GameRules.CommandCode.FURNITURE_PLACED)
    assert_eq(session.preview_place(CUSHION, Vector2i(3, 4), false, NOBODY), GameRules.CommandCode.CANNOT_PLACE_THERE)
    assert_eq(session.preview_place(CUSHION, Vector2i(4, 3), false, NOBODY), GameRules.CommandCode.FURNITURE_PLACED)
    # The mat stays 2x2 flipped: a second mat right beside it still fits.
    assert_eq(session.place_furniture(TATAMI, Vector2i(5, 5), true, NOBODY), GameRules.CommandCode.FURNITURE_PLACED)
    assert_eq(session.snapshot()["furniture"][1], _piece(TATAMI, Vector2i(5, 5), true))

func test_placing_needs_the_house_a_furniture_item_and_one_in_the_bag() -> void:
    var bag := {CUSHION: 1, &"wood": 3}
    # Not in the house.
    var farm := _session()
    _restore_with(farm, {"bag": bag})
    var before := farm.snapshot()
    assert_eq(farm.place_furniture(CUSHION, Vector2i(2, 3), false, NOBODY), GameRules.CommandCode.NOT_IN_HOUSE)
    assert_eq(farm.preview_place(CUSHION, Vector2i(2, 3), false, NOBODY), GameRules.CommandCode.NOT_IN_HOUSE)
    _assert_unchanged(farm, before)
    var town := _session()
    _restore_with(town, {"bag": bag})
    assert_eq(town.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN), GameRules.CommandCode.TRAVELLED)
    assert_eq(town.place_furniture(CUSHION, Vector2i(2, 3), false, NOBODY), GameRules.CommandCode.NOT_IN_HOUSE)

    var session := _indoors(bag)
    before = session.snapshot()
    assert_eq(session.place_furniture(&"wood", Vector2i(2, 3), false, NOBODY), GameRules.CommandCode.NOT_FURNITURE)
    assert_eq(session.place_furniture(&"turnip_seeds", Vector2i(2, 3), false, NOBODY), GameRules.CommandCode.NOT_FURNITURE)
    assert_eq(session.place_furniture(&"pebble", Vector2i(2, 3), false, NOBODY), GameRules.CommandCode.NOT_FURNITURE)
    assert_eq(session.place_furniture(TABLE, Vector2i(2, 3), false, NOBODY), GameRules.CommandCode.INSUFFICIENT_ITEMS)
    assert_eq(session.preview_place(TABLE, Vector2i(2, 3), false, NOBODY), GameRules.CommandCode.INSUFFICIENT_ITEMS)
    _assert_unchanged(session, before)

    # Furniture sitting in the warehouse is not in hand.
    var stored := _indoors({}, [], {CUSHION: 1})
    assert_eq(stored.place_furniture(CUSHION, Vector2i(2, 3), false, NOBODY), GameRules.CommandCode.INSUFFICIENT_ITEMS)

func test_placing_and_picking_up_wait_for_the_morning_summary() -> void:
    var session := _indoors({TABLE: 1}, [_piece(CUSHION, Vector2i(2, 3))])
    assert_eq(session.sleep(FUTON), GameRules.CommandCode.DAY_ADVANCED)
    var before := session.snapshot()
    assert_eq(session.place_furniture(TABLE, Vector2i(5, 3), false, NOBODY), GameRules.CommandCode.DAY_SUMMARY_PENDING)
    assert_eq(session.pick_up_furniture(Vector2i(2, 3)), GameRules.CommandCode.DAY_SUMMARY_PENDING)
    _assert_unchanged(session, before)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)
    assert_eq(session.place_furniture(TABLE, Vector2i(5, 3), false, NOBODY), GameRules.CommandCode.FURNITURE_PLACED)

# --- picking up ------------------------------------------------------------------

func test_a_pick_up_takes_the_standing_piece_first_then_the_mat() -> void:
    var session := _indoors({}, [
        _piece(TATAMI, Vector2i(2, 2)), _piece(TABLE, Vector2i(2, 2)), _piece(CUSHION, Vector2i(3, 3)),
    ])
    var before := session.snapshot()
    assert_eq(session.pick_up_furniture(Vector2i(3, 2)), GameRules.CommandCode.FURNITURE_PICKED_UP)
    assert_eq(session.snapshot()["bag"], {TABLE: 1}, "the table, from its second cell")
    assert_eq(session.snapshot()["time_minutes"], before["time_minutes"], "no clock cost")
    assert_eq(session.pick_up_furniture(Vector2i(2, 2)), GameRules.CommandCode.FURNITURE_PICKED_UP)
    assert_eq(session.snapshot()["bag"], {TABLE: 1, TATAMI: 1}, "then the bare mat")
    assert_eq(session.snapshot()["furniture"], [_piece(CUSHION, Vector2i(3, 3))])
    assert_eq(session.pick_up_furniture(Vector2i(3, 3)), GameRules.CommandCode.FURNITURE_PICKED_UP)
    assert_eq(session.snapshot()["furniture"], [])
    assert_eq(session.snapshot()["bag"], {TABLE: 1, TATAMI: 1, CUSHION: 1})

func test_picking_up_bare_floor_or_outside_the_house_is_refused() -> void:
    var session := _indoors({}, [_piece(CUSHION, Vector2i(2, 3))])
    var before := session.snapshot()
    assert_eq(session.pick_up_furniture(Vector2i(4, 4)), GameRules.CommandCode.NO_FURNITURE_THERE)
    assert_eq(session.pick_up_furniture(FUTON), GameRules.CommandCode.NO_FURNITURE_THERE)
    assert_eq(session.pick_up_furniture(Vector2i(20, 20)), GameRules.CommandCode.NO_FURNITURE_THERE)
    _assert_unchanged(session, before)
    assert_eq(session.use_door(HOUSE_DOOR), GameRules.CommandCode.DOOR_USED)
    before = session.snapshot()
    assert_eq(session.pick_up_furniture(Vector2i(2, 3)), GameRules.CommandCode.NOT_IN_HOUSE)
    _assert_unchanged(session, before)

func test_a_full_bag_refuses_a_pick_up_with_nothing_changed() -> void:
    var full := {&"stone": ItemRules.STACK_SIZE * ItemRules.BAG_STACKS}
    assert_eq(ItemRules.stacks_used(full), ItemRules.BAG_STACKS)
    var layout := [_piece(TATAMI, Vector2i(2, 2)), _piece(TABLE, Vector2i(2, 2))]
    var session := _indoors(full, layout)
    var before := session.snapshot()
    assert_eq(session.pick_up_furniture(Vector2i(2, 2)), GameRules.CommandCode.BAG_FULL)
    assert_eq(session.pick_up_furniture(Vector2i(3, 2)), GameRules.CommandCode.BAG_FULL)
    _assert_unchanged(session, before)

    # A partial stack of the same piece still has room.
    var topping := _indoors(
        {&"stone": ItemRules.STACK_SIZE * (ItemRules.BAG_STACKS - 1), TABLE: 1}, layout
    )
    assert_eq(topping.pick_up_furniture(Vector2i(2, 2)), GameRules.CommandCode.FURNITURE_PICKED_UP)
    assert_eq(ItemRules.count_in(topping.snapshot()["bag"], TABLE), 2)
    # The mat needs a stack of its own and the bag is full again.
    var left := topping.snapshot()
    assert_eq(topping.pick_up_furniture(Vector2i(2, 2)), GameRules.CommandCode.BAG_FULL)
    _assert_unchanged(topping, left)
    assert_eq(left["furniture"], [_piece(TATAMI, Vector2i(2, 2))])

# --- making and selling it ---------------------------------------------------------

func test_furniture_goes_into_the_bag_and_overflows_into_the_warehouse() -> void:
    var session := _session()
    _restore_with(session, {"bag": {&"reed": 30}})
    var start := int(session.snapshot()["time_minutes"])
    assert_eq(session.craft(CUSHION, 3, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
    var after := session.snapshot()
    assert_eq(after["bag"], {&"reed": 21, CUSHION: 3})
    assert_eq(int(after["time_minutes"]), start + 90, "30 minutes a piece")
    assert_eq(after["stamina"], GameRules.MAX_STAMINA)

    # A bag with no free stack sends the finished piece to the warehouse...
    var crowded := _session()
    _restore_with(crowded, {"bag": {&"stone": ItemRules.STACK_SIZE * 39, &"reed": 12}})
    assert_eq(crowded.craft(TATAMI, 1, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
    assert_eq(crowded.snapshot()["bag"], {&"stone": ItemRules.STACK_SIZE * 39, &"reed": 6})
    assert_eq(crowded.snapshot()["warehouse"], {TATAMI: 1})
    # ...unless using up the materials freed a stack for it.
    var freed := _session()
    _restore_with(freed, {"bag": {&"stone": ItemRules.STACK_SIZE * 39, &"reed": 6}})
    assert_eq(freed.craft(TATAMI, 1, BENCH), GameRules.CommandCode.ITEM_CRAFTED)
    assert_eq(freed.snapshot()["bag"], {&"stone": ItemRules.STACK_SIZE * 39, TATAMI: 1})
    assert_eq(freed.snapshot()["warehouse"], {})
    var truly_full := _session()
    _restore_with(truly_full, {
        "bag": {&"stone": ItemRules.STACK_SIZE * 39, &"wood": 12},
        "warehouse": {&"stone": ItemRules.STACK_SIZE * ItemRules.warehouse_stacks(0)},
    })
    var before := truly_full.snapshot()
    assert_eq(truly_full.craft(&"low_table", 1, BENCH), GameRules.CommandCode.STORAGE_FULL)
    _assert_unchanged(truly_full, before)

func test_every_furniture_recipe_makes_its_own_piece() -> void:
    for item_id in ItemRules.furniture_ids():
        assert_eq(CraftRules.kind(item_id), CraftRules.Kind.FURNITURE, String(item_id))
        assert_true(CraftRules.takes_quantity(item_id))
        var session := _session()
        _restore_with(session, {"bag": CraftRules.needs(item_id, 0).duplicate()})
        assert_eq(session.craft(item_id, 1, BENCH), GameRules.CommandCode.ITEM_CRAFTED, String(item_id))
        assert_eq(session.snapshot()["bag"], {item_id: 1}, "%s lands in the bag" % item_id)

func test_furniture_cannot_be_sold_or_ordered() -> void:
    var session := _session()
    _restore_with(session, {"bag": {TABLE: 2, TATAMI: 1}})
    var before := session.snapshot()
    assert_eq(session.ship_item(TABLE, 1, BIN), GameRules.CommandCode.NOT_SOLD_HERE)
    assert_eq(session.ship_item(TATAMI, 1, BIN), GameRules.CommandCode.NOT_SOLD_HERE)
    assert_eq(session.order_online(TABLE, 1), GameRules.CommandCode.NOT_SOLD_HERE)
    _assert_unchanged(session, before)
    for item_id in ItemRules.furniture_ids():
        assert_false(ItemRules.sellable_ids().has(item_id))
        assert_eq(ItemRules.sale_value(item_id), -1)
    # Shipping a sellable item alongside still pays only for that.
    _restore_with(session, {"bag": {TABLE: 2, &"turnip": 1}})
    assert_eq(session.ship_item(&"turnip", 1, BIN), GameRules.CommandCode.ITEMS_SHIPPED)
    assert_eq(session.snapshot()["bag"], {TABLE: 2})

# --- the saved layout -----------------------------------------------------------------

func _full_layout() -> Array:
    return [
        _piece(TATAMI, Vector2i(1, 2)),
        _piece(TABLE, Vector2i(1, 2), true),
        _piece(SCREEN, Vector2i(6, 6)),
        _piece(&"paper_lantern", Vector2i(9, 1)),
        _piece(&"bamboo_shelf", Vector2i(0, 7)),
        _piece(&"stone_lantern", Vector2i(8, 4)),
        _piece(&"clay_brazier", Vector2i(5, 3)),
        _piece(CUSHION, Vector2i(3, 3)),
    ]

func test_a_layout_survives_the_save_file() -> void:
    assert_eq(SaveFileCodec.SCHEMA_VERSION, 15)
    var session := _indoors({&"wood": 4}, _full_layout())
    var original := session.state()
    assert_eq(SessionStateValidator.state_error(original), "")
    var decoded := SaveFileCodec.decode(SaveFileCodec.encode(original))
    assert_true(decoded["ok"])
    assert_eq(SessionStateValidator.state_error(decoded["state"]), "")
    var raw: Array = decoded["state"]["furniture"]
    assert_eq(raw.size(), 8)
    assert_true(raw[0]["cell"] is Vector2i)
    assert_true(raw[0]["item"] is String, "raw JSON keeps plain strings")
    var restored := _session()
    assert_true(restored.restore_state(decoded["state"]))
    assert_eq(restored.state(), original)
    assert_true(restored.state()["furniture"][0]["item"] is StringName)
    assert_eq(restored.snapshot()["furniture"], _full_layout())
    assert_eq(_location(restored), GameRules.MapId.FARM)

func test_the_validator_rejects_a_bad_layout() -> void:
    var base := _session().state()
    assert_eq(SessionStateValidator.state_error(base), "")
    var good := base.duplicate(true)
    good["furniture"] = _full_layout()
    assert_eq(SessionStateValidator.state_error(good), "")

    var missing := base.duplicate(true)
    missing.erase("furniture")
    assert_ne(SessionStateValidator.state_error(missing), "")

    var not_an_array := base.duplicate(true)
    not_an_array["furniture"] = {}
    assert_ne(SessionStateValidator.state_error(not_an_array), "")

    var bad_pieces := {
        "an unknown item": [_piece(&"sofa", Vector2i(2, 3))],
        "a non-furniture item": [_piece(&"wood", Vector2i(2, 3))],
        "an item that is not a name": [{"item": 5, "cell": Vector2i(2, 3), "flipped": false}],
        "a piece that is not a dictionary": ["low_table"],
        "a cell that is not a cell": [{"item": TABLE, "cell": [2, 3], "flipped": false}],
        "a flip that is not a bool": [{"item": TABLE, "cell": Vector2i(2, 3), "flipped": 1}],
        "a flip given as text": [{"item": TABLE, "cell": Vector2i(2, 3), "flipped": "true"}],
        "an extra key": [{"item": TABLE, "cell": Vector2i(2, 3), "flipped": false, "tint": 1}],
        "a missing flip": [{"item": TABLE, "cell": Vector2i(2, 3)}],
        "a missing item": [{"cell": Vector2i(2, 3), "flipped": false}],
        "two pieces overlapping": [_piece(TABLE, Vector2i(2, 3)), _piece(CUSHION, Vector2i(3, 3))],
        "two mats overlapping": [_piece(TATAMI, Vector2i(2, 3)), _piece(TATAMI, Vector2i(3, 4))],
        "a piece on the futon": [_piece(CUSHION, FUTON)],
        "a mat on the futon": [_piece(TATAMI, Vector2i(4, 0))],
        "a piece in the door bay": [_piece(CUSHION, HOUSE_DOOR)],
        "a piece off the floor": [_piece(CUSHION, Vector2i(10, 2))],
        "a flipped piece off the floor": [_piece(TABLE, Vector2i(8, 7), true)],
    }
    var unflipped := base.duplicate(true)
    unflipped["furniture"] = [_piece(TABLE, Vector2i(8, 7))]
    assert_eq(
        SessionStateValidator.state_error(unflipped), "",
        "the same table unflipped fits at (8,7), so only the flip runs it off the floor",
    )
    for label in bad_pieces:
        var candidate := base.duplicate(true)
        candidate["furniture"] = bad_pieces[label]
        assert_ne(SessionStateValidator.state_error(candidate), "", "rejects %s" % label)
        assert_false(_session().restore_state(candidate), "restore refuses %s" % label)
