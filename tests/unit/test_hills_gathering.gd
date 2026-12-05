extends GutTest
## HPA-1273: the hills map's gathering spots, the six materials, the
## three-way truck, and spot state across nights and saves.

const ALL_KINDS := [
    GatherRules.SpotKind.CEDAR,
    GatherRules.SpotKind.BOULDER,
    GatherRules.SpotKind.ORE_VEIN,
    GatherRules.SpotKind.BAMBOO,
    GatherRules.SpotKind.REED_BED,
    GatherRules.SpotKind.CLAY_BANK,
]

func _session() -> GameSession:
    return GameSession.new(func() -> float: return 0.9)

func _restore_with(session: GameSession, fields: Dictionary) -> void:
    var state := session.state()
    for key in fields:
        state[key] = fields[key]
    assert_eq(SessionStateValidator.state_error(state), "")
    assert_true(session.restore_state(state))

func _drive(session: GameSession, destination: GameRules.MapId) -> void:
    var location: GameRules.MapId = session.snapshot()["location"]
    var truck: Vector2i = [
        WorldContract.TRUCK_CELL, TownContract.TRUCK_CELL, HillsContract.TRUCK_CELL
    ][location]
    assert_eq(session.travel(truck, destination), GameRules.CommandCode.TRAVELLED)
    assert_eq(session.snapshot()["location"], destination)

func _sleep_and_wake(session: GameSession) -> void:
    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(session.acknowledge_morning_summary(), GameRules.CommandCode.DAY_STARTED)

func _first_spot(kind: GatherRules.SpotKind) -> int:
    for index in HillsContract.spot_count():
        if HillsContract.spot_kind(index) == kind:
            return index
    return -1

## The ticket's table, in one place: spots, hits, pieces, stamina and nights.
func test_the_gathering_table_matches_the_ticket() -> void:
    var expected := {
        GatherRules.SpotKind.CEDAR: [&"wood", 10, 3, 1, 2, 5],
        GatherRules.SpotKind.BOULDER: [&"stone", 8, 3, 1, 2, 4],
        GatherRules.SpotKind.ORE_VEIN: [&"iron_ore", 4, 3, 1, 2, 6],
        GatherRules.SpotKind.BAMBOO: [&"bamboo", 8, 1, 2, 1, 2],
        GatherRules.SpotKind.REED_BED: [&"reed", 6, 1, 2, 1, 2],
        GatherRules.SpotKind.CLAY_BANK: [&"clay", 4, 1, 2, 1, 3],
    }
    for kind in ALL_KINDS:
        var row: Array = expected[kind]
        var spots := 0
        for index in HillsContract.spot_count():
            if HillsContract.spot_kind(index) == kind:
                spots += 1
        assert_eq(GatherRules.item(kind), row[0])
        assert_eq(spots, row[1], "%s spots" % row[0])
        assert_eq(GatherRules.hits(kind), row[2])
        assert_eq(GatherRules.pieces(kind), row[3])
        var cost := GameRules.action_cost(GatherRules.action(kind))
        assert_eq(cost, {"minutes": 20, "stamina": row[4]}, "%s cost" % row[0])
        assert_eq(GatherRules.regrow_nights(kind), row[5])
        assert_true(ResourceLoader.exists(GatherRules.art_path(kind, false)))
        assert_true(ResourceLoader.exists(GatherRules.art_path(kind, true)))

func test_the_six_materials_are_unsellable_bag_items_with_icons() -> void:
    for kind in ALL_KINDS:
        var item := GatherRules.item(kind)
        assert_eq(ItemRules.type_of(item), ItemRules.ItemType.MATERIAL)
        assert_false(ItemRules.is_sellable(item), "%s is not sold" % item)
        assert_eq(ItemRules.crop_for(item), -1)
        assert_true(ResourceLoader.exists(ItemRules.icon_path(item)), "%s icon" % item)
        assert_ne(ItemRules.note(item), "")

func test_the_truck_drives_farm_to_hills_to_town_and_home_in_thirty_minutes_each() -> void:
    var session := _session()
    var start := int(session.snapshot()["time_minutes"])
    assert_eq(
        GameRules.travel_destinations(GameRules.MapId.FARM),
        [GameRules.MapId.TOWN, GameRules.MapId.HILLS],
    )
    _drive(session, GameRules.MapId.HILLS)
    assert_eq(int(session.snapshot()["time_minutes"]), start + GameRules.TRAVEL_MINUTES)
    assert_eq(
        GameRules.travel_destinations(GameRules.MapId.HILLS),
        [GameRules.MapId.FARM, GameRules.MapId.TOWN],
    )
    _drive(session, GameRules.MapId.TOWN)
    assert_eq(int(session.snapshot()["time_minutes"]), start + 2 * GameRules.TRAVEL_MINUTES)
    _drive(session, GameRules.MapId.FARM)
    assert_eq(int(session.snapshot()["time_minutes"]), start + 3 * GameRules.TRAVEL_MINUTES)
    assert_eq(GameRules.TRAVEL_MINUTES, 30)

func test_the_truck_refuses_its_own_map_and_the_wrong_cell() -> void:
    var session := _session()
    var before := session.snapshot()
    assert_eq(
        session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.FARM),
        GameRules.CommandCode.NOTHING_TO_INTERACT,
    )
    assert_eq(
        session.travel(HillsContract.TRUCK_CELL, GameRules.MapId.HILLS),
        GameRules.CommandCode.NOTHING_TO_INTERACT,
    )
    assert_eq(session.snapshot(), before)
    _drive(session, GameRules.MapId.HILLS)
    var hills := session.snapshot()
    assert_eq(
        session.travel(HillsContract.TRUCK_CELL, GameRules.MapId.HILLS),
        GameRules.CommandCode.NOTHING_TO_INTERACT,
    )
    assert_eq(
        session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.FARM),
        GameRules.CommandCode.NOTHING_TO_INTERACT,
    )
    assert_eq(session.snapshot(), hills)

func test_every_spot_kind_works_until_used_up_and_gives_its_pieces() -> void:
    for kind in ALL_KINDS:
        var session := _session()
        _drive(session, GameRules.MapId.HILLS)
        var index := _first_spot(kind)
        var cell := HillsContract.spot_cell(index)
        var item := GatherRules.item(kind)
        var cost := GameRules.action_cost(GatherRules.action(kind))
        for hit in GatherRules.hits(kind):
            var preview := session.preview_target_action(cell)
            assert_eq(preview["code"], GameRules.CommandCode.MATERIAL_GATHERED)
            assert_eq(preview["action"], GatherRules.action(kind))
            assert_eq(preview["cost"], cost)
            assert_eq(preview["spot"]["kind"], kind)
            assert_eq(preview["spot"]["hit"], hit + 1)
            assert_eq(preview["spot"]["hits"], GatherRules.hits(kind))
            var before := session.snapshot()
            assert_eq(session.apply_target_action(cell), GameRules.CommandCode.MATERIAL_GATHERED)
            var after := session.snapshot()
            assert_eq(
                int(after["time_minutes"]), int(before["time_minutes"]) + int(cost["minutes"])
            )
            assert_eq(int(after["stamina"]), int(before["stamina"]) - int(cost["stamina"]))
            # Every hit puts its pieces in the bag.
            assert_eq(
                int(after["bag"][item]),
                int(before["bag"].get(item, 0)) + GatherRules.pieces(kind),
            )
        var used := session.snapshot()
        assert_eq(int(used["bag"][item]), GatherRules.hits(kind) * GatherRules.pieces(kind))
        assert_eq(int(used["spots"][index]["hits_left"]), 0)
        assert_eq(int(used["spots"][index]["regrow_nights"]), GatherRules.regrow_nights(kind))
        var blocked := session.preview_target_action(cell)
        assert_eq(blocked["code"], GameRules.CommandCode.SPOT_USED_UP)
        assert_eq(blocked["spot"]["regrow_nights"], GatherRules.regrow_nights(kind))
        assert_eq(session.apply_target_action(cell), GameRules.CommandCode.SPOT_USED_UP)
        assert_eq(session.snapshot(), used, "a used-up spot costs nothing")

## Every kind, worked until used up, stays at zero hits through each night
## and comes back whole on its exact morning, with each morning going through
## the save file and back like Continue. The material survives every restore.
func test_every_used_up_spot_kind_returns_on_its_exact_morning_across_save_and_continue() -> void:
    for kind in ALL_KINDS:
        var session := _session()
        _drive(session, GameRules.MapId.HILLS)
        var index := _first_spot(kind)
        var cell := HillsContract.spot_cell(index)
        var item := GatherRules.item(kind)
        var hits := GatherRules.hits(kind)
        for hit in hits:
            assert_eq(
                session.gather(cell), GameRules.CommandCode.MATERIAL_GATHERED,
                "%s hit %d" % [item, hit + 1],
            )
        var gathered := hits * GatherRules.pieces(kind)
        _drive(session, GameRules.MapId.FARM)
        var nights := GatherRules.regrow_nights(kind)
        for night in nights:
            var spot: Dictionary = session.snapshot()["spots"][index]
            assert_eq(int(spot["hits_left"]), 0, "%s used up before night %d" % [item, night + 1])
            assert_eq(int(spot["regrow_nights"]), nights - night, "%s countdown" % item)
            _sleep_and_wake(session)
            var decoded := SaveFileCodec.decode(SaveFileCodec.encode(session.state()))
            assert_true(decoded["ok"])
            assert_eq(SessionStateValidator.state_error(decoded["state"]), "")
            session = _session()
            assert_true(session.restore_state(decoded["state"]))
            assert_eq(
                int(session.snapshot()["bag"].get(item, 0)), gathered,
                "%s survives the save" % item,
            )
        var back: Dictionary = session.snapshot()["spots"][index]
        assert_eq(int(back["hits_left"]), hits, "%s is back on its morning" % item)
        assert_eq(int(back["regrow_nights"]), 0)
        _drive(session, GameRules.MapId.HILLS)
        assert_eq(session.gather(cell), GameRules.CommandCode.MATERIAL_GATHERED)
        var after := session.snapshot()
        assert_eq(int(after["spots"][index]["hits_left"]), hits - 1)
        assert_eq(int(after["bag"][item]), gathered + GatherRules.pieces(kind))

func test_gathering_into_a_full_bag_is_refused_and_changes_nothing() -> void:
    var session := _session()
    # Turnip seeds plus 39 full potato stacks fill the bag. A restore always
    # lands on the farm, so drive after it.
    _restore_with(session, {"bag": {
        &"turnip_seeds": 3,
        &"potato": ItemRules.STACK_SIZE * (ItemRules.BAG_STACKS - 1),
    }})
    _drive(session, GameRules.MapId.HILLS)
    var cell := HillsContract.spot_cell(_first_spot(GatherRules.SpotKind.BOULDER))
    var before := session.snapshot()
    assert_eq(session.preview_target_action(cell)["code"], GameRules.CommandCode.BAG_FULL)
    assert_eq(session.gather(cell), GameRules.CommandCode.BAG_FULL)
    assert_eq(session.snapshot(), before)

func test_gathering_follows_the_farming_day_rules() -> void:
    var session := _session()
    var cell := HillsContract.spot_cell(_first_spot(GatherRules.SpotKind.CEDAR))
    # A restore always lands on the farm, so each case drives up after it.
    _restore_with(session, {"stamina": 1})
    _drive(session, GameRules.MapId.HILLS)
    assert_eq(session.gather(cell), GameRules.CommandCode.INSUFFICIENT_STAMINA)
    _restore_with(session, {
        "stamina": GameRules.MAX_STAMINA,
        "time_minutes": GameRules.ACTION_CUTOFF_MINUTES - 10,
    })
    _drive(session, GameRules.MapId.HILLS)
    var late := session.snapshot()
    assert_eq(int(late["time_minutes"]), GameRules.ACTION_CUTOFF_MINUTES)
    assert_eq(session.gather(cell), GameRules.CommandCode.ACTION_TOO_LATE)
    assert_eq(session.snapshot(), late)
    # The truck still drives home after the cutoff.
    _drive(session, GameRules.MapId.FARM)

func test_spots_only_answer_in_the_hills_and_farming_refuses_there() -> void:
    var session := _session()
    var spot_cell := HillsContract.spot_cell(0)
    var farm_cell := WorldContract.FARM_PATCH.position
    assert_null(session.preview_target_action(spot_cell)["spot"])
    var home := session.snapshot()
    assert_eq(session.gather(spot_cell), GameRules.CommandCode.NOTHING_TO_GATHER)
    assert_eq(session.gather(farm_cell), GameRules.CommandCode.NOTHING_TO_GATHER)
    assert_eq(session.snapshot(), home)
    _drive(session, GameRules.MapId.HILLS)
    var before := session.snapshot()
    assert_eq(session.hoe(farm_cell), GameRules.CommandCode.NOT_FARM_CELL)
    # Space off a spot in the hills reads as gathering, never as farming.
    var gravel := Vector2i(18, 12)
    assert_eq(HillsContract.spot_at(gravel), -1)
    assert_eq(
        session.preview_target_action(gravel)["code"], GameRules.CommandCode.NOTHING_TO_GATHER
    )
    assert_eq(session.apply_target_action(gravel), GameRules.CommandCode.NOTHING_TO_GATHER)
    assert_eq(session.gather(gravel), GameRules.CommandCode.NOTHING_TO_GATHER)
    assert_eq(session.preview_target_action(null)["code"], GameRules.CommandCode.NO_TARGET)
    assert_eq(session.sleep(WorldContract.BED_CELL), GameRules.CommandCode.NOT_AT_BED)
    assert_eq(
        session.deposit_crop(GameRules.CropKind.TURNIP, 1, WorldContract.SHIPPING_CELL),
        GameRules.CommandCode.NOT_AT_SHIPPING_BIN,
    )
    assert_eq(session.snapshot(), before)

func test_spot_state_validates_and_old_saves_are_refused() -> void:
    var session := _session()
    var state := session.state()
    assert_eq(state["spots"].size(), HillsContract.spot_count())
    var cases := {
        "missing": func(s: Dictionary) -> void: s.erase("spots"),
        "short": func(s: Dictionary) -> void: s["spots"].pop_back(),
        "moved": func(s: Dictionary) -> void: s["spots"][0]["cell"] = Vector2i(0, 0),
        "too many hits": func(s: Dictionary) -> void: s["spots"][0]["hits_left"] = 9,
        "used up without nights": func(s: Dictionary) -> void: s["spots"][0]["hits_left"] = 0,
        "nights while standing": func(s: Dictionary) -> void: s["spots"][0]["regrow_nights"] = 1,
        "too many nights": func(s: Dictionary) -> void:
            s["spots"][0]["hits_left"] = 0
            s["spots"][0]["regrow_nights"] = 99,
    }
    for name in cases:
        var broken := session.state()
        (cases[name] as Callable).call(broken)
        assert_ne(SessionStateValidator.state_error(broken), "", name)
        assert_false(_session().restore_state(broken), name)
    assert_eq(SaveFileCodec.SCHEMA_VERSION, 9)
