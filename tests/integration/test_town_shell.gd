extends GutTest
## HPA-1364: the 64x52 town as the running game builds it. The TownMap
## scene turns the TownContract tables into a tree of props, villagers, a
## truck, ground decals and collisions at _ready(); a farmer driven in by
## truck can then really walk from the arrival to both doors and open them.

const TOWN_MAP_SCENE := preload("res://scenes/world/town_map.tscn")

func _town() -> TownMap:
    var town := TOWN_MAP_SCENE.instantiate() as TownMap
    add_child_autoqfree(town)
    return town

func _world() -> WorldShell:
    var world := (load("res://scenes/world/world.tscn") as PackedScene).instantiate() as WorldShell
    world.clock_running = false
    world.action_animations_enabled = false
    add_child_autoqfree(world)
    (world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay).animate = false
    for pressed in [true, false]:
        var cancel := InputEventAction.new()
        cancel.action = &"ui_cancel"
        cancel.pressed = pressed
        world.get_viewport().push_input(cancel)
    return world

func _press_enter(world: WorldShell) -> void:
    for pressed in [true, false]:
        var key := InputEventKey.new()
        key.keycode = KEY_ENTER
        key.physical_keycode = KEY_ENTER
        key.pressed = pressed
        world.get_viewport().push_input(key)

## The real truck drive from the farm: E at the truck, Enter on the town row.
func _drive_to_town(world: WorldShell) -> void:
    var offset: Vector2i = WorldMath.TARGET_OFFSETS[WorldMath.Facing.RIGHT]
    world.player.global_position = WorldMath.grid_to_world(
        Vector2(WorldContract.TRUCK_CELL - offset) + Vector2(0.5, 0.5)
    )
    world.player.facing = WorldMath.Facing.RIGHT
    await get_tree().physics_frame
    world._process(0.0)
    world.interact()
    var card := world.hud.get_node("HudRoot/TruckPanel") as TruckPanel
    assert_true(card.visible, "E at the farm truck opens the card")
    card.select(card.destinations().find(GameRules.MapId.TOWN))
    _press_enter(world)
    var overlay := world.hud.get_node("HudRoot/TravelOverlay") as TravelOverlay
    var steps := 0
    while overlay.visible and overlay._tween != null and overlay._tween.is_valid() and steps < 16:
        overlay._tween.custom_step(0.5)
        steps += 1
    assert_eq(world._session.snapshot()["location"], GameRules.MapId.TOWN)

## Pushes the farmer `frames` physics frames along a grid axis from where he
## stands, through his own collision body. His _physics_process would zero a
## velocity set from here (no keys held), so the probe drives move_and_slide()
## itself.
func _push(world: WorldShell, direction: Vector2, frames: int) -> void:
    var velocity := WorldMath.grid_delta_to_world(direction).normalized() * WorldContract.MOVE_SPEED
    for _frame in frames:
        world.player.velocity = velocity
        world.player.move_and_slide()
        await get_tree().physics_frame

func _face(world: WorldShell, facing: WorldMath.Facing) -> void:
    world.player.velocity = Vector2.ZERO
    world.player.facing = facing
    world.player.refresh_target()
    world._process(0.0)

func _prop_root(town: TownMap, id: String) -> Node2D:
    return town.find_child(id, true, false) as Node2D

# --- the built tree ------------------------------------------------------------

func test_the_map_builds_its_layers_and_one_entities_root_per_prop() -> void:
    var town := _town()
    var names: Array = town.get_children().map(func(child: Node) -> String: return String(child.name))
    assert_eq(names, ["Backdrop", "Ground", "Decals", "StaticCollision", "Entities"])
    assert_eq(town.camera_bounds(), TownContract.camera_bounds())
    assert_eq(town.map_size(), TownContract.MAP_SIZE)
    var entities := town.get_node("Entities") as Node2D
    assert_true(entities.y_sort_enabled)
    # Every prop is one Entities child: its own root, or its sort proxy when
    # the building is wider or deeper than a cell. Plus the truck and the
    # three villagers (the farmer joins at load time).
    assert_eq(entities.get_child_count(), TownContract.PROPS.size() + 1 + 3)
    var proxies := TownContract.multi_cell_occluders()
    assert_gt(proxies.size(), 0)
    for entry in TownContract.PROPS:
        var id: String = entry["id"]
        var root := _prop_root(town, id)
        assert_not_null(root, id)
        if root == null:
            continue
        if proxies.has(id):
            var proxy := entities.get_node_or_null(id + "SortProxy") as Node2D
            assert_not_null(proxy, "%s sorts through a front proxy" % id)
            assert_same(root.get_parent(), proxy)
            assert_same(proxy.get_parent(), entities)
        else:
            assert_same(root.get_parent(), entities, "%s is an Entities child" % id)
        assert_eq(root.is_in_group("player_occluder"), TownContract.prop_fades(entry), "%s fade group" % id)
        assert_eq(
            root.get_node_or_null("Shadow") != null,
            TownContract.prop_casts_shadow(entry),
            "%s shadow follows its art" % id,
        )
        var sprite := root.get_node("Sprite2D") as Sprite2D
        assert_eq(sprite.flip_h, entry["flip"], "%s flip" % id)
        assert_eq(sprite.texture.resource_path, TownContract.art_path(entry["art"]), "%s art" % id)

func test_the_truck_and_the_three_villagers_stand_at_their_cells() -> void:
    var town := _town()
    var truck := _prop_root(town, "Truck")
    assert_not_null(truck)
    assert_true(truck.is_in_group("player_occluder"), "the truck fades")
    assert_eq(
        truck.global_position, WorldMath.footprint_ground_anchor(TownContract.TRUCK_FOOTPRINT)
    )
    for index in 3:
        var villager := _prop_root(town, TownContract.VILLAGER_NODE_NAMES[index])
        assert_not_null(villager, TownContract.VILLAGER_NODE_NAMES[index])
        if villager == null:
            continue
        assert_false(villager.is_in_group("player_occluder"), "villagers never fade")
        assert_eq(
            villager.global_position,
            WorldMath.grid_to_world(Vector2(TownContract.VILLAGER_CELLS[index]) + Vector2(0.5, 0.5)),
        )

func test_decals_and_collisions_follow_the_tables() -> void:
    var town := _town()
    var decals := town.get_node("Decals") as Node2D
    assert_eq(decals.get_child_count(), TownContract.decals().size())
    var body := town.get_node("StaticCollision") as StaticBody2D
    var prop_shapes := 0
    var villager_shapes := 0
    var terrain_shapes := 0
    for child in body.get_children():
        var shape_name := String(child.name)
        if shape_name.begins_with("PropCollision"):
            prop_shapes += 1
        elif shape_name.begins_with("VillagerCollision"):
            villager_shapes += 1
        elif shape_name.begins_with("TerrainCollision"):
            terrain_shapes += 1
    assert_eq(prop_shapes, TownContract.blocking_props().size(), "one shape per blocker, truck included")
    assert_eq(villager_shapes, 3)
    assert_gt(terrain_shapes, 0, "the rail bed, paddies and river block")

# --- walking it ------------------------------------------------------------------

func test_the_farmer_walks_from_the_truck_to_the_seed_shop_door_and_opens_it() -> void:
    var world := _world()
    await _drive_to_town(world)
    assert_eq(
        world.player.global_position,
        WorldMath.grid_to_world(Vector2(TownContract.TRUCK_ARRIVAL) + Vector2(0.5, 0.5)),
    )
    world.player.set_physics_process(false)
    # One cell west to the door cell's column, then 2.2 cells north: 22.4
    # physics frames carry him one cell at 96 px/s.
    await _push(world, Vector2(-1, 0), 22)
    await _push(world, Vector2(0, -1), 49)
    var stop := WorldMath.world_to_grid(world.player.global_position)
    assert_eq(Vector2i(stop.floor()), TownContract.SHOP_CELL, "he reaches the door cell, in front of the shop")
    _face(world, WorldMath.Facing.UP)
    assert_eq(world.hud.prompt_text(), "[E] Seed Shop")
    world.interact()
    assert_true((world.hud.get_node("HudRoot/ShopPanel") as Control).visible, "E opens the shop")

func test_the_farmer_walks_from_the_truck_to_the_market_door_and_is_told_its_day() -> void:
    var world := _world()
    await _drive_to_town(world)
    world.player.set_physics_process(false)
    await _push(world, Vector2(1, 0), 67)
    await _push(world, Vector2(0, 1), 157)
    await _push(world, Vector2(-1, 0), 27)
    var stop := WorldMath.world_to_grid(world.player.global_position)
    assert_eq(Vector2i(stop.floor()), TownContract.MARKET_CELL, "he reaches the door cell, in front of the hall")
    _face(world, WorldMath.Facing.LEFT)
    assert_eq(world.hud.prompt_text(), "[E] Harvest Market")
    world.interact()
    assert_eq(world.hud.toast_text(), "The Harvest Market opens on the last day of the month.")

## HPA-992: the hall has no visible door, so the prompt and E work from any
## spot along its produce front, and only there.
func test_the_harvest_market_answers_all_along_the_halls_produce_front() -> void:
    var world := _world()
    await _drive_to_town(world)
    world.player.set_physics_process(false)
    var front := TownContract.market_contact_footprint()
    var x := front.end.x + WorldContract.PLAYER_HALF_EXTENT + 0.05
    for y: float in [16.3, 17.2, 18.5, 19.4, 19.9]:
        world.player.global_position = WorldMath.grid_to_world(Vector2(x, y))
        _face(world, WorldMath.Facing.LEFT)
        assert_eq(world.hud.prompt_text(), "[E] Harvest Market", "facing the hall at y=%s" % y)
        world.interact()
        assert_eq(
            world.hud.toast_text(),
            "The Harvest Market opens on the last day of the month.",
            "E at y=%s reaches the market" % y,
        )
    for y: float in [14.9, 21.2]:
        world.player.global_position = WorldMath.grid_to_world(Vector2(x, y))
        _face(world, WorldMath.Facing.LEFT)
        assert_ne(world.hud.prompt_text(), "[E] Harvest Market", "no market prompt beyond the hall at y=%s" % y)

func test_a_stall_fades_only_where_its_art_is_drawn_over_the_farmer() -> void:
    var world := _world()
    await _drive_to_town(world)
    var stall := world._map.find_child("Stall2", true, false) as Node2D
    var sprite := stall.get_node("Sprite2D") as Sprite2D
    assert_true(stall.is_in_group("player_occluder"), "a market stall is tall enough to fade")
    # Well north of the stall its picture's box reaches the farmer's, but only
    # transparent corners of it do (HPA-992): it stays solid.
    world.player.global_position = WorldMath.grid_to_world(Vector2(27.2, 20.8))
    assert_gt(stall.global_position.y, world.player.global_position.y, "the stall sorts in front")
    assert_true(
        ArtCover.bounds(sprite).intersects(ArtCover.bounds(world.player.player_sprite)),
        "the boxes overlap",
    )
    assert_false(ArtCover.covers(sprite, world.player.player_sprite), "the art does not")
    world._process(1.0)
    assert_almost_eq(sprite.self_modulate.a, 1.0, 0.001, "so it does not fade")
    # Right behind it the roof is drawn over him and it fades.
    world.player.global_position = WorldMath.grid_to_world(Vector2(27.2, 21.4))
    assert_true(ArtCover.covers(sprite, world.player.player_sprite))
    world._process(1.0)
    assert_almost_eq(sprite.self_modulate.a, 0.45, 0.001, "it fades once the art covers him")

func test_the_river_and_the_rail_bed_stop_the_farmer() -> void:
    var world := _world()
    await _drive_to_town(world)
    world.player.set_physics_process(false)
    # Straight down the river street's side to the promenade, then on south.
    world.player.global_position = WorldMath.grid_to_world(Vector2(19.5, 44.5))
    await get_tree().physics_frame
    await _push(world, Vector2(0, 1), 60)
    assert_lt(WorldMath.world_to_grid(world.player.global_position).y, 46.0, "the river blocks him")
    world.player.global_position = WorldMath.grid_to_world(Vector2(19.5, 5.5))
    await get_tree().physics_frame
    await _push(world, Vector2(0, -1), 60)
    assert_gt(WorldMath.world_to_grid(world.player.global_position).y, 3.9, "the railway blocks him")
