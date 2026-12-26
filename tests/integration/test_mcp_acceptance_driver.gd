extends GutTest

# Focused regressions for the HPA-863 MCP evidence driver: playtest storage is
# isolated, a failed walk stops at the first failed seek, movement input is
# released, an interact goto holds its busy lock through its final marker, and
# facing is established through the live Input sampler.

const DriverScene := preload("res://tests/native_tour/mcp_acceptance_driver.tscn")
const DriverScript := preload("res://tests/native_tour/mcp_acceptance_driver.gd")
const SeedSaveScript := preload("res://tests/native_tour/seed_save.gd")
const TEST_STORAGE_DIR := "res://test_output/mcp_acceptance_driver_gut"
const TEST_SAVE_PATH := TEST_STORAGE_DIR + "/playtest-save.json"
const TEST_SETTINGS_PATH := TEST_STORAGE_DIR + "/playtest-settings.cfg"
const TEST_LOG_PATH := "user://mcp-driver-gut.jsonl"
const MOVE_ACTIONS: Array[StringName] = [
    &"move_left", &"move_right", &"move_up", &"move_down",
]

var driver: Node
## Capture-session directories this file's tests created — each driver's
## boot mint plus any probe mints. after_each removes exactly these and
## never a pre-existing captures/ entry.
var _owned_capture_dirs: Array[String] = []


func after_each() -> void:
    for action in MOVE_ACTIONS:
        Input.action_release(action)
    OS.unset_environment("PHOENIX_MCP_LOG")
    OS.unset_environment("PHOENIX_SAVE_PATH")
    OS.unset_environment("PHOENIX_SETTINGS_PATH")
    if driver != null:
        if driver.log_file != null:
            driver.log_file.close()
            driver.log_file = null
        if driver._capture_session != "":
            _owned_capture_dirs.append(driver._capture_session)
        driver = null
    for session in _owned_capture_dirs:
        if session.is_empty():
            continue
        var absolute := ProjectSettings.globalize_path(
            DriverScript.CAPTURE_DIR.path_join(session)
        )
        if DirAccess.dir_exists_absolute(absolute):
            DirAccess.remove_absolute(absolute)
    _owned_capture_dirs.clear()
    _clean_test_storage()


func _clean_test_storage() -> void:
    for path in [TEST_SAVE_PATH, TEST_SETTINGS_PATH, TEST_LOG_PATH]:
        if FileAccess.file_exists(path):
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
    var directory := ProjectSettings.globalize_path(TEST_STORAGE_DIR)
    if DirAccess.dir_exists_absolute(directory):
        DirAccess.remove_absolute(directory)


func _wait_frames(count: int) -> void:
    for _index in count:
        await get_tree().process_frame


## A story fixture's state, seeded as seed_save.gd does it.
func _story_state(fixture: String) -> Dictionary:
    var state := GameSession.new().state()
    assert_eq(SeedSaveScript._seed_story(state, fixture), "", fixture)
    state["intro_acknowledged"] = true
    assert_eq(SessionStateValidator.state_error(state), "", fixture)
    return state


func _story_session(fixture: String) -> GameSession:
    var session := GameSession.new()
    assert_true(session.restore_state(_story_state(fixture)), fixture)
    return session


## New Game through the prologue, or Continue from a story `fixture`.
func _start_driver(fixture := "") -> Node:
    # Keep GUT's driver instance from overwriting the retained native-run log
    # or playtest save/settings storage.
    _clean_test_storage()
    if fixture != "":
        DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_STORAGE_DIR))
        assert_eq(SaveRepository.new(TEST_SAVE_PATH).save(_story_state(fixture)), OK)
    OS.set_environment("PHOENIX_MCP_LOG", TEST_LOG_PATH)
    driver = DriverScene.instantiate()
    driver.call("configure_storage_dir", TEST_STORAGE_DIR)
    add_child_autoqfree(driver)
    await _wait_frames(3)
    assert_not_null(driver.app, "driver app must instantiate")
    if driver.app == null:
        return null
    var repository := driver.app._save_repository as SaveRepository
    var settings := driver.app._settings as UiSettings
    assert_not_null(repository, "the default driver app must receive a save repository")
    assert_not_null(settings, "the default driver app must receive settings")
    if repository == null or settings == null:
        return null
    assert_eq(
        repository._path,
        TEST_SAVE_PATH,
        "driver tests must isolate save storage in TEST_STORAGE_DIR",
    )
    assert_eq(
        settings._path,
        TEST_SETTINGS_PATH,
        "driver tests must isolate settings storage in TEST_STORAGE_DIR",
    )
    var title := driver.app.get_node_or_null("TitleScreen") as TitleScreen
    assert_not_null(title, "title screen must exist")
    if title == null:
        return null
    if fixture != "":
        title.continue_requested.emit()
    else:
        title.new_game_requested.emit()
        await _wait_frames(3)
        var skip := driver.app.find_child("Skip", true, false) as BaseButton
        assert_not_null(skip, "new game must open the skippable prologue")
        if skip == null:
            return null
        skip.pressed.emit()
    await _wait_frames(3)
    assert_not_null(driver._world(), "the driver must reach the live world")
    if driver._world() == null:
        return null
    driver._world().clock_running = false
    return driver


func test_driver_configures_isolated_playtest_storage() -> void:
    _clean_test_storage()
    OS.set_environment("PHOENIX_SAVE_PATH", SaveRepository.DEFAULT_PATH)
    OS.set_environment("PHOENIX_SETTINGS_PATH", UiSettings.DEFAULT_PATH)
    OS.set_environment("PHOENIX_MCP_LOG", "user://mcp-driver-gut.jsonl")
    assert_eq(
        DriverScript.PLAYTEST_SAVE_PATH,
        "res://test_output/mcp_acceptance/playtest-save.json",
        "the native MCP playtest keeps its checkout-local save file",
    )
    assert_eq(
        DriverScript.PLAYTEST_SETTINGS_PATH,
        "res://test_output/mcp_acceptance/playtest-settings.cfg",
        "the native MCP playtest keeps its checkout-local settings file",
    )
    assert_ne(DriverScript.PLAYTEST_SAVE_PATH, SaveRepository.DEFAULT_PATH)
    assert_ne(DriverScript.PLAYTEST_SETTINGS_PATH, UiSettings.DEFAULT_PATH)
    driver = DriverScene.instantiate()
    assert_true(
        driver.has_method("configure_storage_dir"),
        "the driver must accept temporary storage before entering the tree",
    )
    if not driver.has_method("configure_storage_dir"):
        return
    driver.call("configure_storage_dir", TEST_STORAGE_DIR)
    add_child_autoqfree(driver)
    await _wait_frames(3)
    assert_not_null(driver.app, "driver app must instantiate")
    if driver.app == null:
        return
    var repository := driver.app._save_repository as SaveRepository
    var settings := driver.app._settings as UiSettings
    assert_not_null(repository, "the app must receive a save repository")
    assert_not_null(settings, "the app must receive settings")
    if repository == null or settings == null:
        return
    assert_eq(repository._path, TEST_SAVE_PATH, "the test uses a temporary save file")
    assert_eq(settings._path, TEST_SETTINGS_PATH, "the test uses a temporary settings file")
    assert_ne(repository._path, DriverScript.PLAYTEST_SAVE_PATH)
    assert_ne(settings._path, DriverScript.PLAYTEST_SETTINGS_PATH)
    assert_ne(repository._path, SaveRepository.DEFAULT_PATH)
    assert_ne(settings._path, UiSettings.DEFAULT_PATH)
    assert_eq(repository.save({"probe": true}), OK, "the temporary save directory must be writable")
    assert_eq(settings.set_tutorial_cards(false), OK, "the temporary settings directory must be writable")
    assert_true(FileAccess.file_exists(TEST_SAVE_PATH))
    assert_true(FileAccess.file_exists(TEST_SETTINGS_PATH))


func test_interact_goto_holds_busy_until_marker() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var goal: Dictionary = driver._farm_pose(
        WorldContract.HOUSE_DOOR_CELL,
        WorldContract.house_door_contact_footprint(),
        2,
        "house_door",
    )
    driver._goto_interact(goal)
    var unlocked_before_marker := false
    var frames := 0
    while (
        driver.state.get_node_or_null("At_house_door") == null
        and driver.state.get_node_or_null("Error") == null
        and frames < 600
    ):
        if not driver._busy:
            unlocked_before_marker = true
            break
        await get_tree().physics_frame
        frames += 1
    assert_false(
        unlocked_before_marker,
        "an interact goto must hold its busy lock through the final marker",
    )
    assert_not_null(driver.state.get_node_or_null("At_house_door"))
    assert_false(driver._busy, "a completed interact goto releases the busy lock")


func test_failed_seek_propagates_and_releases_movement_input() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var reached: bool = await driver._walk_to(
        WorldMath.grid_to_world(Vector2(3.5, 34.5)), "timeout_probe", 1
    )
    assert_false(reached, "a timed-out seek must make the walk fail")
    assert_not_null(
        driver.state.get_node_or_null("Error"),
        "the driver must retain an Error marker after the failed walk",
    )
    assert_null(
        driver.state.get_node_or_null("At_timeout_probe"),
        "a failed walk must not publish an At_ goal marker",
    )
    assert_true(
        driver.player().global_position.distance_to(
            WorldMath.grid_to_world(Vector2(3.5, 34.5))
        ) > 100.0,
        "a 1 ms seek timeout must not reach the far target",
    )
    for action in MOVE_ACTIONS:
        assert_false(Input.is_action_pressed(action), "%s must be released" % action)


func test_unreachable_goto_keeps_error_marker() -> void:
    var started := await _start_driver()
    if started == null:
        return
    await driver._goto_cell(Vector2i(999, 999), "unreachable")
    assert_not_null(driver.state.get_node_or_null("Error"))
    assert_null(driver.state.get_node_or_null("At_unreachable"))
    for action in MOVE_ACTIONS:
        assert_false(Input.is_action_pressed(action), "%s must be released" % action)


func test_yard_west_and_east_gate_routes_cross_their_gate_cells() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var west_path: Array[Vector2i] = driver._path(Vector2i(19, 10), Vector2i(17, 10))
    assert_true(
        west_path.has(Vector2i(18, 10)),
        "the west-yard route must cross the approved (18,10) gate",
    )
    var east_path: Array[Vector2i] = driver._path(Vector2i(29, 11), Vector2i(31, 11))
    assert_true(
        east_path.has(Vector2i(30, 11)),
        "the east-yard route must cross the approved (30,11) gate",
    )
    assert_false(
        WorldContract.fence_cells().has(Vector2i(18, 10)),
        "the west-yard gate cell must not carry a fence",
    )
    assert_false(
        WorldContract.fence_cells().has(Vector2i(30, 11)),
        "the east-yard gate cell must not carry a fence",
    )


func test_interact_goto_establishes_facing_through_input() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var goal: Dictionary = driver._farm_pose(
        WorldContract.HOUSE_DOOR_CELL,
        WorldContract.house_door_contact_footprint(),
        2,
        "house_door",
    )
    await driver._goto_interact(goal)
    assert_not_null(
        driver.state.get_node_or_null("At_house_door"),
        "a successful interact goto publishes its goal marker",
    )
    assert_null(driver.state.get_node_or_null("Error"))
    assert_eq(driver.player().facing, WorldMath.Facing.UP)
    for action in MOVE_ACTIONS:
        assert_false(Input.is_action_pressed(action), "%s must be released" % action)


## HPA-1275: the driver walks the farm to the house door, E goes inside, and
## the same real-input walker then reaches the futon and the inside door on
## the house map (its own footprints, size and path grid).
func test_driver_walks_through_the_house_door_to_the_bed_and_back() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var goal: Dictionary = driver._farm_pose(
        WorldContract.HOUSE_DOOR_CELL,
        WorldContract.house_door_contact_footprint(),
        2,
        "house_door",
    )
    await driver._goto_interact(goal)
    assert_not_null(driver.state.get_node_or_null("At_house_door"))
    assert_eq(driver._map_name(), "farm")
    driver._on_button("Interact")
    await _wait_frames(3)
    assert_eq(driver._map_name(), "house", "E at the farm door walks inside")
    assert_eq(driver._map_size(), HouseContract.MAP_SIZE)
    driver._on_button("WalkBed")
    var frames := 0
    while (
        driver.state.get_node_or_null("At_bed") == null
        and driver.state.get_node_or_null("Error") == null
        and frames < 900
    ):
        await get_tree().physics_frame
        frames += 1
    assert_not_null(driver.state.get_node_or_null("At_bed"), "the walker reaches the futon")
    assert_null(driver.state.get_node_or_null("Error"))
    driver._on_button("WalkHouseExit")
    frames = 0
    while (
        driver.state.get_node_or_null("At_house_exit") == null
        and driver.state.get_node_or_null("Error") == null
        and frames < 900
    ):
        await get_tree().physics_frame
        frames += 1
    assert_not_null(driver.state.get_node_or_null("At_house_exit"), "and the inside door")
    driver._on_button("Interact")
    await _wait_frames(3)
    assert_eq(driver._map_name(), "farm", "E at the inside door walks back out")


## HPA-1364: the town's collision aprons cover the centres of the Seed Shop
## door cell (22,9) and the market door cell (25,18), though the contact poses
## in them are clear. Both walks must still route (through a clear neighbour
## cell), and the second one must start from the first one's solid-centre cell.
func test_driver_walks_to_the_shop_and_market_doors_despite_the_aprons() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var world: WorldShell = driver._world()
    assert_eq(
        world._session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.TRAVELLED,
    )
    world.load_map(GameMap.Arrival.TRUCK)
    await _wait_frames(3)
    assert_eq(driver._map_name(), "town")
    var footprints: Array[Rect2] = driver._footprints()
    for door in [TownContract.SHOP_CELL, TownContract.MARKET_CELL]:
        assert_true(
            driver._blocked(door, footprints),
            "the apron must cover the door cell centre %s (else this guards nothing)" % door,
        )
    for goal in [["WalkShop", "At_shop"], ["WalkMarket", "At_market"]]:
        driver._on_button(goal[0])
        var frames := 0
        while (
            driver.state.get_node_or_null(goal[1]) == null
            and driver.state.get_node_or_null("Error") == null
            and frames < 2400
        ):
            await get_tree().physics_frame
            frames += 1
        assert_not_null(driver.state.get_node_or_null(goal[1]), "%s must reach its door" % goal[0])
        assert_null(driver.state.get_node_or_null("Error"), "%s must not fail" % goal[0])
        assert_false(
            driver._box_blocked(
                WorldMath.world_to_grid(driver.player().global_position), footprints
            ),
            "%s must stand where the farmer fits" % goal[0],
        )


## HPA-1364 daily stops: from the truck arrival each villager walk ends on a
## faced contact that E resolves to that villager, walks the runs the driver
## planned without sliding along a blocker, and logs its walking time;
## WalkTownArrival brings the farmer back to the arrival point.
func test_driver_walks_from_the_truck_arrival_to_each_villager() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var world: WorldShell = driver._world()
    assert_eq(
        world._session.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN),
        GameRules.CommandCode.TRAVELLED,
    )
    world.load_map(GameMap.Arrival.TRUCK)
    await _wait_frames(3)
    var arrival := WorldMath.grid_to_world(TownMap.SPAWN)
    for goal in [
        ["WalkSato", "At_sato", VillagerRules.VillagerId.SHOPKEEPER],
        ["WalkGen", "At_gen", VillagerRules.VillagerId.FARMER],
        ["WalkHana", "At_hana", VillagerRules.VillagerId.RESIDENT],
    ]:
        assert_true(await _press_and_wait("WalkTownArrival", "At_town_arrival"))
        assert_lte(driver.player().global_position.distance_to(arrival), driver.ARRIVE_PX)
        var slides: int = await _press_and_wait(goal[0], goal[1], true)
        assert_lte(slides, 3, "%s must walk its runs, not slide along blockers" % goal[0])
        var resolved: Dictionary = world._resolve_interactable()
        assert_eq(
            resolved.get("cell"),
            TownContract.villager_cell(goal[2]),
            "%s must end facing that villager" % goal[0],
        )
        var walk := _last_walk()
        assert_eq(walk.get("goal"), goal[1].trim_prefix("At_"))
        assert_gt(float(walk.get("walk_seconds", 0.0)), 0.0, "%s must log its walking time" % goal[0])


## A long straightened run must still clear the yard fence's end: the L the
## keys walk, not the straight line, is what has to be free.
func test_driver_walks_from_the_bamboo_to_the_bin_around_the_fence() -> void:
    var started := await _start_driver()
    if started == null:
        return
    assert_true(await _press_and_wait("WalkBambooB", "At_bamboo_b"))
    assert_true(await _press_and_wait("WalkBin", "At_bin"))


## Presses a driver button and waits for its state marker. Returns whether it
## arrived, or with `count_slides` the frames the farmer slid along a blocker
## (-1 when it never arrived).
func _press_and_wait(button: String, marker: String, count_slides := false) -> Variant:
    driver._on_button(button)
    var frames := 0
    var slides := 0
    while (
        driver.state.get_node_or_null(marker) == null
        and driver.state.get_node_or_null("Error") == null
        and frames < 2400
    ):
        await get_tree().physics_frame
        frames += 1
        if driver.player().get_slide_collision_count() > 0:
            slides += 1
    var arrived := driver.state.get_node_or_null(marker) != null
    assert_true(arrived, "%s must arrive" % button)
    if count_slides:
        return slides if arrived else -1
    return arrived


func _last_walk() -> Dictionary:
    driver.log_file.flush()
    var last := {}
    var file := FileAccess.open(TEST_LOG_PATH, FileAccess.READ)
    while file != null and not file.eof_reached():
        var line := file.get_line()
        if line.find('"event":"walk"') != -1:
            last = (JSON.parse_string(line) as Dictionary)["data"]
    return last


## HPA-1275: every decorate-mode step is a button, and the action log names
## the location, the furniture layout and the open decorate mode.
func test_driver_buttons_decorate_the_farmhouse_and_the_log_names_it() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var world: WorldShell = driver._world()
    for button in ["Decorate", "Flip", "PickUp", "TabLeft", "TabRight", "Enter", "Up", "Down", "Left", "Right", "PushDown"]:
        assert_not_null(driver.get_node_or_null("DriverLayer/DriverPanel/Rows/%s" % button), "%s is a button" % button)
    var state := world._session.state()
    state["bag"] = {&"low_table": 1, &"floor_cushion": 1}
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()

    await driver._goto_interact(driver._farm_pose(
        WorldContract.HOUSE_DOOR_CELL,
        WorldContract.house_door_contact_footprint(),
        2,
        "house_door",
    ))
    driver._on_button("Decorate")
    await _wait_frames(4)
    assert_false(world.hud.is_decorating(), "F does nothing on the farm")
    driver._on_button("Interact")
    await _wait_frames(4)
    assert_eq(driver._map_name(), "house")
    var panel := world.hud.find_child("DecoratePanel", true, false) as DecoratePanel
    driver._on_button("Decorate")
    await _wait_frames(4)
    assert_true(world.hud.is_decorating(), "F opens decorate mode inside")

    # The cursor starts on the faced cell; D, S, A and W each move it one cell.
    var start := panel.cursor_cell()
    for step in [["Right", Vector2i(1, 0)], ["Down", Vector2i(0, 1)], ["Left", Vector2i(-1, 0)], ["Up", Vector2i(0, -1)]]:
        driver._on_button(step[0])
        await _wait_frames(4)
        start += step[1]
        assert_eq(panel.cursor_cell(), start, "%s moves the cursor" % step[0])
    assert_eq(panel.selected_item(), &"low_table")
    driver._on_button("TabRight")
    await _wait_frames(4)
    assert_eq(panel.selected_item(), &"floor_cushion", "E picks the next piece")
    driver._on_button("TabLeft")
    await _wait_frames(4)
    assert_eq(panel.selected_item(), &"low_table", "Q goes back")
    driver._on_button("Flip")
    await _wait_frames(4)
    assert_true(panel.is_flipped(), "R flips it")
    driver._on_button("Enter")
    await _wait_frames(4)
    var layout: Array = world._session.snapshot()["furniture"]
    assert_eq(layout.size(), 1, "Enter placed the table")
    assert_eq(layout[0]["item"], &"low_table")
    assert_true(layout[0]["flipped"])
    assert_eq(layout[0]["cell"], panel.cursor_cell())
    driver._on_button("PickUp")
    await _wait_frames(4)
    assert_eq(world._session.snapshot()["furniture"], [], "X picked it up again")
    driver._on_button("Decorate")
    await _wait_frames(4)
    assert_false(world.hud.is_decorating(), "F leaves")

    var logged := _log_states()
    var placed: Dictionary = {}
    for entry in logged:
        if not (entry["furniture"] as Array).is_empty():
            placed = entry
    assert_false(placed.is_empty(), "an action line shows the placed piece")
    assert_eq(int(placed["location"]), GameRules.MapId.HOUSE)
    assert_eq(placed["furniture"][0]["item"], "low_table")
    # The table was the last of its kind, so the tray moved on to the cushion.
    assert_eq(placed["decorate"]["item"], "floor_cushion", "and the open decorate mode")
    assert_true(placed["decorate"]["flipped"])
    assert_null(logged[-1]["decorate"], "a closed decorate mode logs null")


## HPA-1276: the capture save gate refuses hidden, wrong-grid or mismatched
## pose/overlay state — exercised branch-by-branch against a real pose. All
## assertions run synchronously after play_action so no physics tick can
## advance the pose column mid-check.
func test_capture_gate_rejects_mutated_pose_state() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var player: PlayerController = driver.player()
    var shot: Dictionary = DriverScript.CAPTURE_SHOTS[0]
    var sprite: Sprite2D = player.player_sprite
    var overlay: Sprite2D = player.tool_overlay
    assert_eq(
        driver._capture_gate_failure(shot, WorldMath.Facing.UP),
        "pose_not_playing",
        "an idle farmer must fail the gate immediately",
    )
    player.play_action(GameRules.FarmingAction.HOE, WorldMath.Facing.UP)
    sprite.frame = int(player.facing) * sprite.hframes + DriverScript.CAPTURE_POSE_COLUMN
    overlay.frame = sprite.frame
    assert_eq(
        driver._capture_gate_failure(shot, WorldMath.Facing.UP),
        "",
        "a live column-2 pose with its tool overlay must pass the gate",
    )
    assert_eq(
        driver._capture_gate_failure(shot, WorldMath.Facing.DOWN),
        "facing_mismatch",
    )
    var good_texture: Texture2D = sprite.texture
    var good_region: Rect2 = sprite.region_rect
    var good_frame: int = sprite.frame
    sprite.visible = false
    assert_eq(driver._capture_gate_failure(shot, WorldMath.Facing.UP), "pose_not_visible")
    sprite.visible = true
    sprite.region_enabled = false
    assert_eq(driver._capture_gate_failure(shot, WorldMath.Facing.UP), "pose_region_disabled")
    sprite.region_enabled = true
    sprite.texture = PlayerController.WALK_TEXTURE
    assert_eq(driver._capture_gate_failure(shot, WorldMath.Facing.UP), "pose_texture_mismatch")
    sprite.texture = good_texture
    sprite.hframes = 3
    assert_eq(driver._capture_gate_failure(shot, WorldMath.Facing.UP), "pose_grid_mismatch")
    sprite.hframes = 4
    overlay.hframes = 3
    assert_eq(driver._capture_gate_failure(shot, WorldMath.Facing.UP), "tool_grid_mismatch")
    overlay.hframes = 4
    sprite.region_rect = Rect2()
    assert_eq(driver._capture_gate_failure(shot, WorldMath.Facing.UP), "pose_region_mismatch")
    sprite.region_rect = good_region
    sprite.frame = good_frame + 1
    assert_eq(driver._capture_gate_failure(shot, WorldMath.Facing.UP), "frame_mismatch")
    sprite.frame = good_frame
    overlay.visible = false
    assert_eq(driver._capture_gate_failure(shot, WorldMath.Facing.UP), "tool_overlay_missing")
    overlay.visible = true
    var good_overlay_texture: Texture2D = overlay.texture
    overlay.texture = PlayerController.WALK_TEXTURE
    assert_eq(driver._capture_gate_failure(shot, WorldMath.Facing.UP), "tool_texture_mismatch")
    overlay.texture = good_overlay_texture
    var good_overlay_region: Rect2 = overlay.region_rect
    overlay.region_rect = Rect2()
    assert_eq(driver._capture_gate_failure(shot, WorldMath.Facing.UP), "tool_region_mismatch")
    overlay.region_rect = good_overlay_region
    overlay.frame = sprite.frame + 1
    assert_eq(driver._capture_gate_failure(shot, WorldMath.Facing.UP), "tool_region_mismatch")
    overlay.frame = sprite.frame
    assert_eq(
        driver._capture_gate_failure(shot, WorldMath.Facing.UP),
        "",
        "restored overlay state must pass the gate again",
    )
    player.cancel_action()

    var plant_shot: Dictionary = DriverScript.CAPTURE_SHOTS[5]
    player.play_action(GameRules.FarmingAction.SEEDS, WorldMath.Facing.UP)
    sprite.frame = int(player.facing) * sprite.hframes + DriverScript.CAPTURE_POSE_COLUMN
    assert_eq(
        driver._capture_gate_failure(plant_shot, WorldMath.Facing.UP),
        "",
        "the NO_TOOL crouch pose must pass with the overlay hidden",
    )
    overlay.visible = true
    assert_eq(
        driver._capture_gate_failure(plant_shot, WorldMath.Facing.UP),
        "unexpected_tool_overlay",
    )
    overlay.visible = false
    player.cancel_action()


## HPA-1276: a resolved capture cell is only usable when its stance is open
## ground the walker can path to — a DOWN-facing cell whose stance lands on
## the (7,18)-(21,18) fence run must be rejected, and the retarget scan must
## skip it for a reachable valid cell instead of wedging on walk_error.
func test_capture_stance_reachability_skips_fence_cells() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var down_shot := {"facing": WorldMath.Facing.DOWN}
    assert_false(
        driver._capture_stance_reachable(down_shot, Vector2i(15, 19)),
        "(15,19) facing DOWN resolves stance (14,18), a fence cell",
    )
    var up_shot := {"facing": WorldMath.Facing.UP}
    assert_true(
        driver._capture_stance_reachable(up_shot, Vector2i(18, 21)),
        "(18,21) facing UP resolves open stance (19,22)",
    )
    var wanted: Vector2i = Vector2i(15, 19)
    var probe := {
        "label": "stance_probe",
        "map": "farm",
        "cell": wanted,
        "facing": WorldMath.Facing.DOWN,
        "action": GameRules.FarmingAction.HOE,
    }
    var resolved: Variant = driver._capture_target_cell(probe)
    assert_true(resolved is Vector2i, "a reachable HOE cell must still resolve")
    assert_ne(resolved, wanted, "the fence-stance wanted cell must be skipped")
    assert_true(
        driver._capture_stance_reachable(probe, resolved),
        "the retarget must land on a reachable stance",
    )


## HPA-1276: once the queue drains, CaptureAction re-presses re-assert the
## session's terminal state — a missed tally can never be overwritten into
## a clean CaptureDone.
func test_capture_done_missed_state_survives_repress() -> void:
    var started := await _start_driver()
    if started == null:
        return
    driver._capture_index = DriverScript.CAPTURE_SHOTS.size()
    driver._capture_saved = 6
    driver._capture_missed = 2
    driver._capture_action()
    assert_not_null(
        driver.state.get_node_or_null("CaptureDone_missed2"),
        "a drained queue with misses must keep its missed terminal state",
    )
    assert_null(driver.state.get_node_or_null("CaptureDone"))
    assert_eq(driver._capture_missed, 2, "the tally is preserved across re-presses")
    assert_false(driver._busy, "the re-press releases the busy lock")
    driver._capture_missed = 0
    driver._capture_action()
    assert_not_null(driver.state.get_node_or_null("CaptureDone"))


## HPA-1276: misses advance the index and count the tally without ending
## the run, and a miss on the FINAL shot drains the queue through the
## normal path — capture_summary plus a CaptureDone_missed<N> terminal,
## never a clean CaptureDone.
func test_capture_misses_progress_and_terminal_reflects_them() -> void:
    var started := await _start_driver()
    if started == null:
        return
    # Zero stamina fails every action's budget, so no cell can preview a
    # successful action and each shot resolves to a miss without walking.
    driver._world()._session._stamina = 0
    driver._capture_index = 5  # crouch_plant: a farm shot, not the last
    driver._capture_saved = 5
    driver._capture_action()
    await _wait_frames(3)
    assert_eq(driver._capture_missed, 1, "the missed shot increments the tally")
    assert_eq(driver._capture_index, 6, "a miss still advances the queue")
    assert_not_null(driver.state.get_node_or_null("Missed_crouch_plant"))
    assert_null(driver.state.get_node_or_null("CaptureDone"))
    assert_null(driver.state.get_node_or_null("CaptureDone_missed1"))
    # The last queued shot lives on the hills map: move there through the
    # same load_map path travel uses, then let the real final-shot miss
    # produce the terminal state and summary — no synthetic index skip.
    driver._world()._session._location = GameRules.MapId.HILLS
    driver._world().load_map()
    await _wait_frames(2)
    assert_eq(driver._map_name(), "hills", "the session location must load the hills map")
    driver._capture_index = DriverScript.CAPTURE_SHOTS.size() - 1
    driver._capture_action()
    await _wait_frames(3)
    assert_eq(driver._capture_missed, 2, "the final-shot miss counts too")
    assert_eq(
        driver._capture_index,
        DriverScript.CAPTURE_SHOTS.size(),
        "the final miss drains the queue",
    )
    assert_not_null(
        driver.state.get_node_or_null("CaptureDone_missed2"),
        "the drained terminal state must reflect both misses",
    )
    assert_null(driver.state.get_node_or_null("CaptureDone"))
    assert_false(driver._busy, "the terminal press releases the busy lock")
    var summaries := _log_events("capture_summary")
    assert_eq(summaries.size(), 1, "the drain must log exactly one summary")
    if summaries.size() == 1:
        assert_eq(int(summaries[0]["saved"]), 5)
        assert_eq(int(summaries[0]["missed"]), 2)
        assert_eq(summaries[0]["session"], driver._capture_session)


## HPA-1276: capture session ids must be unique per mint and their PNG
## directories reserved on disk at mint time — startup ticks alone can
## repeat across launches, and a probe-then-create gap let two boots pick
## the same free name. Only directories this test created are removed.
func test_capture_session_ids_are_unique_and_reserved() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var first: String = driver._mint_capture_session()
    var second: String = driver._mint_capture_session()
    _owned_capture_dirs.append_array([first, second])
    assert_ne(first, second, "each mint must produce a fresh session id")
    assert_true(first.begins_with("s"), "session ids keep the s<ticks>-<rand> shape")
    assert_false(second.is_empty(), "a failed reservation must surface as an empty id")
    for session in [first, second, driver._capture_session]:
        assert_true(
            DirAccess.dir_exists_absolute(
                ProjectSettings.globalize_path(
                    DriverScript.CAPTURE_DIR.path_join(session)
                )
            ),
            "minted session %s must already own its directory" % session,
        )
    # A second mint on a forced same base must skip the name the first
    # mint reserved — the TOCTOU the old probe-only version allowed.
    var base := "gut_probe_%d_%d" % [OS.get_process_id(), Time.get_ticks_msec()]
    var bare: String = driver._unique_capture_session(base)
    _owned_capture_dirs.append(bare)
    assert_eq(bare, base, "the first mint reserves the bare name")
    var bumped: String = driver._unique_capture_session(base)
    _owned_capture_dirs.append(bumped)
    assert_eq(bumped, base + "-1", "the second mint skips the reserved name")
    # Names taken before this mint ran — here simulated by directories
    # this test created itself — are skipped until a free one is found.
    # Each probe dir is created exclusively and only successful creations
    # are registered for cleanup, so a foreign directory is never removed.
    var foreign := "%s_foreign" % base
    for name in [foreign, foreign + "-1"]:
        var err := DirAccess.make_dir_absolute(
            ProjectSettings.globalize_path(DriverScript.CAPTURE_DIR.path_join(name))
        )
        assert_eq(err, OK, "probe dir %s must be created before minting past it" % name)
        if err == OK:
            _owned_capture_dirs.append(name)
    var skipped: String = driver._unique_capture_session(foreign)
    _owned_capture_dirs.append(skipped)
    assert_eq(
        skipped,
        foreign + "-2",
        "pre-reserved names must be skipped until a free one is found",
    )


## The capture seed is a gameplay fixture, not just edited JSON: after a real
## restore, the pour cell previews one immature unwatered crop and the crouch
## cell previews planting, while both remain the driver's named cells.
func test_capture_seed_save_previews_pour_and_crouch_cells() -> void:
    var state := GameSession.new().state()
    assert_eq(SeedSaveScript._seed_capture_cells(state), "")
    assert_eq(SessionStateValidator.state_error(state), "")
    var session := GameSession.new()
    assert_true(session.restore_state(state))

    var pour_shot := SeedSaveScript._capture_shot("pour_can")
    var crouch_shot := SeedSaveScript._capture_shot("crouch_plant")
    assert_false(pour_shot.is_empty())
    assert_false(crouch_shot.is_empty())
    if pour_shot.is_empty() or crouch_shot.is_empty():
        return
    assert_eq(pour_shot["cell"], Vector2i(17, 22))
    assert_eq(crouch_shot["cell"], Vector2i(19, 22))

    var pour: Dictionary = session.preview_target_action(pour_shot["cell"])
    assert_eq(pour["action"], GameRules.FarmingAction.WATERING_CAN)
    assert_eq(pour["code"], GameRules.CommandCode.CROP_WATERED)
    var crouch: Dictionary = session.preview_target_action(crouch_shot["cell"])
    assert_eq(crouch["action"], GameRules.FarmingAction.SEEDS)
    assert_eq(crouch["code"], GameRules.CommandCode.CROP_PLANTED)


## HPA-1276: once a validated pose frame fails only its PNG write, the next
## capture attempt must retry those exact bytes before any target scan, walk,
## or work input — the consumed action is never repeated for evidence.
func test_capture_write_failure_retries_pending_bytes_before_action() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var shot: Dictionary = DriverScript.CAPTURE_SHOTS[0]
    var label := String(shot["label"])
    var path := DriverScript.CAPTURE_DIR.path_join(driver._capture_session).path_join("%s.png" % label)
    var absolute := ProjectSettings.globalize_path(path)
    assert_eq(DirAccess.make_dir_absolute(absolute), OK, "the probe path must start blocked")

    var image := Image.create(2, 2, false, Image.FORMAT_RGBA8)
    image.fill(Color(0.25, 0.5, 1.0))
    var failure: String = driver._save_capture_image(label, driver.player().player_sprite, image)
    assert_eq(failure, "save_png_open", "the blocked path must fail before any bytes are published")
    assert_false(driver._pending_capture_write.is_empty(), "the validated frame stays pending")
    assert_eq(_log_events("capture").size(), 0, "an unverified write must not publish capture evidence")
    if driver._pending_capture_write.is_empty():
        DirAccess.remove_absolute(absolute)
        return
    var expected: PackedByteArray = driver._pending_capture_write["bytes"]
    assert_true(expected.size() > 0, "the pending frame keeps encoded PNG bytes")
    assert_eq(DirAccess.remove_absolute(absolute), OK, "the retry probe must unblock the path")

    # Even with no stamina for another action, the pending write alone can
    # complete the shot: reaching the target scan would instead miss it.
    driver._world()._session._stamina = 0
    assert_eq(
        await driver._capture_shot_body(shot),
        DriverScript.CaptureResult.SAVED,
        "the retry must write the pending frame without repeating work",
    )
    assert_true(driver._pending_capture_write.is_empty(), "a verified write clears the retry state")
    var written := FileAccess.get_file_as_bytes(path)
    assert_eq(written.size(), expected.size())
    assert_true(written == expected, "the closed PNG bytes match the encoded frame exactly")
    var captures := _log_events("capture")
    assert_eq(captures.size(), 1, "the capture event publishes only after verification")
    if captures.size() == 1:
        assert_eq(captures[0]["label"], label)
        assert_eq(captures[0]["path"], path)
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(absolute)


## The verifier is a byte-for-byte readback of the closed file: a truncated or
## otherwise corrupted tail can never count as saved capture evidence.
func test_capture_file_verification_compares_closed_bytes() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var path := "user://mcp-capture-write-%d.bin" % OS.get_process_id()
    var absolute := ProjectSettings.globalize_path(path)
    var bytes := PackedByteArray([1, 2, 3, 4, 5])
    assert_eq(driver._write_capture_bytes(path, bytes), "")
    assert_true(driver._capture_file_matches(path, bytes))
    var rewrite := FileAccess.open(path, FileAccess.WRITE)
    assert_not_null(rewrite)
    if rewrite != null:
        rewrite.store_buffer(PackedByteArray([1, 2]))
        rewrite.close()
    assert_false(driver._capture_file_matches(path, bytes))
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(absolute)


## HPA-1276: the PNG may survive while the evidence-log write fails. That
## capture is not saved evidence yet: keep the original bytes/metadata pending,
## then publish exactly those after the log recovers without repeating work.
func test_capture_log_failure_retries_original_metadata_after_log_recovers() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var shot: Dictionary = DriverScript.CAPTURE_SHOTS[0]
    var label := String(shot["label"])
    var image := Image.create(2, 2, false, Image.FORMAT_RGBA8)
    image.fill(Color(0.8, 0.4, 0.2))

    driver.log_file.close()
    driver.log_file = FileAccess.open(TEST_LOG_PATH, FileAccess.READ)
    assert_not_null(driver.log_file, "the probe log must reopen read-only")
    if driver.log_file == null:
        return
    var failure: String = driver._save_capture_image(label, driver.player().player_sprite, image)
    assert_eq(failure, "log_write", "an unlogged capture must not count as saved")
    assert_false(driver._pending_capture_write.is_empty(), "the original frame metadata stays pending")
    assert_eq(_log_events("capture").size(), 0, "a failed evidence write must not publish capture metadata")
    if driver._pending_capture_write.is_empty():
        return
    var original_metadata: Dictionary = driver._pending_capture_write["metadata"]

    driver.log_file.close()
    driver.log_file = FileAccess.open(TEST_LOG_PATH, FileAccess.WRITE)
    driver._world()._session._stamina = 0
    assert_eq(
        await driver._capture_shot_body(shot),
        DriverScript.CaptureResult.SAVED,
        "the retry must publish the pending frame without repeating work",
    )
    assert_true(driver._pending_capture_write.is_empty(), "successful logging clears the retry state")
    var captures := _log_events("capture")
    assert_eq(captures.size(), 1, "the recovered log receives exactly one capture record")
    if captures.size() == 1:
        assert_eq(captures[0]["label"], label)
        assert_eq(captures[0]["path"], original_metadata["path"])
        assert_eq(int(captures[0]["frame"]), int(original_metadata["frame"]))


## HPA-1276: a short stdio write can already be on disk when close() discards
## the remaining buffered bytes. Rolling back to the entry start keeps the
## retried record parseable instead of concatenating it onto that fragment.
func test_failed_log_write_rolls_back_partial_line_before_retry() -> void:
    var started := await _start_driver()
    if started == null:
        return
    driver.log_file.flush()
    var start := int(driver.log_file.get_position())
    driver.log_file.store_string('{"event":"capture","data":{"label"')
    driver.log_file.flush()

    driver._truncate_failed_log_write(start)
    assert_not_null(driver.log_file, "the log must reopen after rollback")
    if driver.log_file == null:
        return
    assert_eq(int(driver.log_file.get_length()), start, "the fragment is rolled back")
    assert_eq(driver._log("capture", {"probe": "rollback"}), OK, "the retried record writes cleanly")
    var captures := _log_events("capture")
    assert_eq(captures.size(), 1, "the log contains one parseable capture record")
    if captures.size() == 1:
        assert_eq(captures[0]["probe"], "rollback")


## HPA-1276: a capture run without its evidence log must fail visibly before
## the first capture press, including the path the driver could not open.
func test_capture_action_stops_when_log_cannot_open() -> void:
    var started := await _start_driver()
    if started == null:
        return
    driver.log_file.close()
    driver.log_file = null
    driver._capture_action()
    await _wait_frames(2)
    assert_not_null(driver.state.get_node_or_null("CaptureError_log_open"))
    assert_eq(driver._capture_index, 0, "the queue must not advance without evidence logging")
    assert_true(driver.status.text.contains(TEST_LOG_PATH), "the visible error carries the log path")
    assert_false(driver._busy, "the failed press releases the busy lock")


## HPA-1276: a boot whose session mint failed owns no evidence directory,
## so every shot must miss with the distinct session_unreserved reason —
## never walk, press or save into a directory the boot does not own.
func test_capture_session_unreserved_misses_without_saving() -> void:
    var started := await _start_driver()
    if started == null:
        return
    # Keep the boot-minted dir registered for cleanup, then simulate the
    # failed-mint state the guard must handle.
    _owned_capture_dirs.append(driver._capture_session)
    driver._capture_session = ""
    driver._capture_index = 0  # hoe_up: a farm shot, the map already matches
    driver._capture_action()
    await _wait_frames(3)
    assert_eq(driver._capture_missed, 1, "an unreserved session misses the shot")
    assert_eq(driver._capture_index, 1, "the miss still advances the queue")
    assert_not_null(driver.state.get_node_or_null("Missed_hoe_up"))
    var unreserved := _log_events("capture_failed").filter(
        func(entry): return entry.get("reason") == "session_unreserved"
    )
    assert_eq(unreserved.size(), 1, "the miss must log the distinct reason")
    assert_eq(
        driver._save_capture_frame("probe", driver.player().player_sprite),
        "session_unreserved",
        "the save path itself must refuse an unreserved session",
    )


## HPA-1276: reservation failure returns "" — a file squatting on the
## candidate name is not a reservable directory, and a genuinely crowded
## name space exhausts the bounded retry cap instead of looping forever.
func test_capture_session_reservation_failures_return_empty() -> void:
    var started := await _start_driver()
    if started == null:
        return
    var tag := "gut_%d_%d" % [OS.get_process_id(), Time.get_ticks_msec()]
    # A plain file where the directory would go: mkdir reports a
    # collision-style error but dir_exists says no directory owns the
    # name, so the mint must fail rather than claim or skip it.
    var squat := tag + "_squat"
    var squat_path := ProjectSettings.globalize_path(
        DriverScript.CAPTURE_DIR.path_join(squat)
    )
    var squat_file := FileAccess.open(squat_path, FileAccess.WRITE)
    assert_not_null(squat_file, "the squat file must be created")
    if squat_file != null:
        squat_file.close()
    assert_eq(
        driver._unique_capture_session(squat),
        "",
        "a file-blocked name cannot be reserved",
    )
    DirAccess.remove_absolute(squat_path)
    # Every candidate genuinely occupied: the retry cap must bound the
    # search and report failure.
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DriverScript.CAPTURE_DIR))
    var cap := tag + "_cap"
    for i in DriverScript.CAPTURE_SESSION_MAX_ATTEMPTS:
        var name := cap if i == 0 else "%s-%d" % [cap, i]
        var err := DirAccess.make_dir_absolute(
            ProjectSettings.globalize_path(DriverScript.CAPTURE_DIR.path_join(name))
        )
        assert_eq(err, OK, "cap probe dir %s must be created" % name)
        if err == OK:
            _owned_capture_dirs.append(name)
    assert_eq(
        driver._unique_capture_session(cap),
        "",
        "the retry cap must bound a fully occupied name space",
    )


## HPA-955: the locale buttons re-render the open surface in the new locale
## and log a caption from that visible surface — never the hidden HUD chrome;
## the KumoMart and SmallWindow controls drive their presentation toggles.
func test_locale_buttons_rerender_and_log_the_visible_surface() -> void:
    TranslationServer.set_locale("en")
    get_window().size = UiSettings.WINDOW_SIZE
    var started := await _start_driver()
    if started == null:
        return
    var world: WorldShell = driver._world()
    var hud := world.hud

    driver._on_button("Bag")
    await _wait_frames(3)
    assert_true(hud._bag_panel.is_visible_in_tree(), "Bag opens through the driver button")
    assert_false(hud._chrome.is_visible_in_tree(), "the HUD chrome is hidden under the Bag modal")
    var english_bag := String(driver._surface_caption(world))
    assert_ne(english_bag, "", "the open Bag surface has a caption")
    await driver._on_button("ChineseUI")
    var chinese_events := _log_events("chinese_ui")
    assert_eq(chinese_events.size(), 1, "ChineseUI logs one event")
    if chinese_events.size() == 1:
        assert_eq(chinese_events[0].get("locale"), "zh_TW")
        var chinese_caption := String(chinese_events[0].get("caption", ""))
        assert_ne(chinese_caption, english_bag, "the Chinese caption is re-rendered")
        assert_true(
            _visible_caption_texts(hud._bag_panel).has(chinese_caption),
            "the Bag locale log reads a visible label on the open panel",
        )
        assert_ne(
            chinese_caption, hud._chrome.bag_meter_text(),
            "the Bag locale log never falls back to the hidden HUD chrome",
        )

    driver._on_button("Cancel")
    await _wait_frames(3)
    assert_false(hud._bag_panel.is_visible_in_tree(), "Cancel closes Bag")
    driver._on_button("Calendar")
    await _wait_frames(3)
    assert_true(hud._calendar_panel.is_visible_in_tree(), "Calendar opens through the driver button")
    var calendar_caption_before := String(driver._surface_caption(world))
    await driver._on_button("JapaneseUI")
    var japanese_events := _log_events("japanese_ui")
    assert_eq(japanese_events.size(), 1, "JapaneseUI logs one event")
    if japanese_events.size() == 1:
        assert_eq(japanese_events[0].get("locale"), "ja")
        var japanese_caption := String(japanese_events[0].get("caption", ""))
        assert_ne(japanese_caption, calendar_caption_before, "the Japanese caption is re-rendered")
        assert_true(
            _visible_caption_texts(hud._calendar_panel).has(japanese_caption),
            "the Calendar locale log reads a visible label on the open panel",
        )
        assert_ne(
            japanese_caption, hud._chrome.bag_meter_text(),
            "the Calendar locale log never falls back to the hidden HUD chrome",
        )

    driver._on_button("Cancel")
    await _wait_frames(3)
    assert_false(hud._calendar_panel.is_visible_in_tree(), "Cancel closes Calendar")
    driver._on_button("KumoMart")
    await _wait_frames(3)
    assert_true(hud._kumo_panel.is_visible_in_tree(), "KumoMart opens through the driver button")
    await driver._on_button("EnglishUI")
    var english_events := _log_events("english_ui")
    assert_eq(english_events.size(), 1, "EnglishUI logs one event")
    if english_events.size() == 1:
        assert_eq(english_events[0].get("locale"), "en")
        var kumo_caption := String(english_events[0].get("caption", ""))
        assert_ne(kumo_caption, "", "the Kumo Mart locale log has a caption")
        assert_true(
            _visible_caption_texts(hud._kumo_panel).has(kumo_caption),
            "the Kumo Mart locale log reads a visible label on the open panel",
        )
    assert_eq(hud._kumo_panel.buy_text(), "Buy", "the Kumo Mart surface is back in English")

    driver._on_button("Cancel")
    await _wait_frames(3)
    assert_false(hud._kumo_panel.is_visible_in_tree(), "Cancel closes Kumo Mart")
    driver._on_button("Cancel")
    await _wait_frames(3)
    assert_true(hud._pause_panel.is_visible_in_tree(), "Cancel opens Pause from the live world")
    assert_false(hud._pause_panel.is_showing_controls(), "Pause opens on the grid")
    var pause_english := String(driver._surface_caption(world))
    assert_eq(pause_english, "Resume", "the Pause grid logs its Resume action")
    await driver._on_button("ChineseUI")
    var pause_chinese_event: Dictionary = _log_events("chinese_ui").back()
    assert_eq(pause_chinese_event.get("locale"), "zh_TW")
    var pause_chinese := String(pause_chinese_event.get("caption", ""))
    assert_ne(pause_chinese, pause_english, "the Pause grid caption re-renders in Chinese")
    assert_true(
        _visible_caption_texts(hud._pause_panel).has(pause_chinese),
        "the Pause grid locale log reads a visible label on the open panel",
    )
    await driver._on_button("JapaneseUI")
    var pause_japanese_event: Dictionary = _log_events("japanese_ui").back()
    assert_eq(pause_japanese_event.get("locale"), "ja")
    var pause_japanese := String(pause_japanese_event.get("caption", ""))
    assert_ne(pause_japanese, pause_english, "the Pause grid caption re-renders in Japanese")
    assert_true(
        _visible_caption_texts(hud._pause_panel).has(pause_japanese),
        "the Pause grid Japanese caption is visible on the open panel",
    )
    driver._tap(&"toggle_controls")
    await _wait_frames(3)
    assert_true(
        hud._pause_panel.is_showing_controls(),
        "toggle_controls opens Controls from Pause",
    )
    var controls_japanese := String(driver._surface_caption(world))
    assert_eq(controls_japanese, "操作方法", "the Controls view logs its Japanese title")
    assert_true(
        _visible_caption_texts(hud._pause_panel).has(controls_japanese),
        "the Controls Japanese caption is visible on the open panel",
    )
    await driver._on_button("EnglishUI")
    var controls_english_event: Dictionary = _log_events("english_ui").back()
    assert_eq(controls_english_event.get("locale"), "en")
    var controls_english := String(controls_english_event.get("caption", ""))
    assert_eq(controls_english, "Controls", "the Controls view logs its English title")
    assert_true(
        _visible_caption_texts(hud._pause_panel).has(controls_english),
        "the Controls English caption is visible on the open panel",
    )
    await driver._on_button("ChineseUI")
    var controls_chinese_event: Dictionary = _log_events("chinese_ui").back()
    var controls_chinese := String(controls_chinese_event.get("caption", ""))
    assert_eq(controls_chinese, "操作說明", "the Controls view logs its Chinese title")
    assert_true(
        _visible_caption_texts(hud._pause_panel).has(controls_chinese),
        "the Controls Chinese caption is visible on the open panel",
    )
    driver._on_button("Cancel")
    await _wait_frames(3)
    assert_true(hud._pause_panel.is_visible_in_tree(), "Esc in Controls leaves Pause open")
    assert_false(
        hud._pause_panel.is_showing_controls(),
        "Esc in Controls returns to the grid",
    )
    driver._on_button("Cancel")
    await _wait_frames(3)
    assert_false(hud._pause_panel.is_visible_in_tree(), "Esc on the grid closes Pause")

    await driver._on_button("SmallWindow")
    assert_eq(get_window().size, UiSettings.MIN_WINDOW_SIZE, "SmallWindow shrinks to the minimum window")
    await driver._on_button("SmallWindow")
    assert_eq(get_window().size, UiSettings.WINDOW_SIZE, "SmallWindow toggles back to 1080p")
    assert_eq(_log_events("small_window").size(), 2, "each window toggle is logged")
    get_window().size = UiSettings.WINDOW_SIZE
    TranslationServer.set_locale("en")


## HPA-1113: the harness adds Almanac, Controls and Settings key taps,
## ClockOn (the presentation-only twin of ClockOff) and the read-only
## HudState action log: clock, wallet segments, seed, open app panels, the
## Controls flag, translated hover text, session time and player position.
func test_hud_buttons_and_hud_state_log() -> void:
    TranslationServer.set_locale("en")
    var started := await _start_driver()
    if started == null:
        return
    var world: WorldShell = driver._world()
    var hud := world.hud
    for button in ["Almanac", "Controls", "Settings", "ClockOn", "HudState"]:
        assert_not_null(
            driver.get_node_or_null("DriverLayer/DriverPanel/Rows/%s" % button),
            "%s is a button" % button,
        )

    driver._on_button("Almanac")
    await _wait_frames(3)
    assert_true(hud._almanac_panel.is_visible_in_tree(), "Almanac opens through the driver button")
    driver._on_button("HudState")
    assert_eq(
        _log_events("hud_state").back()["panels"],
        {
            "bag": false, "almanac": true, "calendar": false,
            "kumo_mart": false, "pause": false, "settings": false, "messages": false,
        },
        "HudState names only the open app panel",
    )
    driver._on_button("Almanac")
    await _wait_frames(3)
    assert_false(hud._almanac_panel.is_visible_in_tree(), "Almanac toggles closed")

    assert_false(world.clock_running, "the driver pauses the clock on start")
    driver._on_button("ClockOn")
    assert_true(world.clock_running, "ClockOn resumes the passive clock")
    driver._on_button("ClockOff")
    assert_false(world.clock_running, "ClockOff pauses the passive clock again")
    assert_eq(_log_events("clock_on").back().get("clock_running"), true)
    assert_eq(_log_events("clock_off").back().get("clock_running"), false)

    var before_state := world._session.state()
    var before_position: Vector2 = driver.player().global_position
    driver._on_button("HudState")
    var states := _log_events("hud_state")
    assert_eq(states.size(), 2, "HudState logs one event per press")
    if states.size() != 2:
        return
    var reported: Dictionary = states[1]
    var snapshot: Dictionary = world._session.snapshot()
    var days_to_market := CalendarRules.days_to_market(int(snapshot["day"]))
    assert_eq(reported["clock"], "06:00")
    assert_eq(int(reported["time_minutes"]), int(snapshot["time_minutes"]))
    assert_eq(reported["player_position"], str(before_position))
    assert_eq(reported["wallet"]["Money"], {"text": "¥15,000", "visible": true})
    assert_eq(reported["wallet"]["Bag"], {"text": "1 / 40", "visible": true})
    assert_eq(reported["wallet"]["Market"], {"text": "%dd" % days_to_market, "visible": true})
    assert_eq(reported["wallet"]["Bin"], {"text": "+¥0", "visible": false})
    assert_eq(reported["seed"], {"name": "Turnip", "count": "3"})
    assert_eq(
        reported["panels"],
        {
            "bag": false, "almanac": false, "calendar": false,
            "kumo_mart": false, "pause": false, "settings": false, "messages": false,
        },
    )
    assert_eq(reported["controls"], false)
    assert_eq(reported["hover"]["clock"], "Sunny · Fieldwork until 22:00")
    assert_eq(reported["hover"]["market"], "Market · in %d days" % days_to_market)
    assert_eq(reported["hover"]["bin"], "Bin · tomorrow")
    assert_eq(
        reported["hover"]["shortcuts"],
        {
            "BagShortcut": "Bag",
            "AlmanacShortcut": "Almanac",
            "CalendarShortcut": "Calendar",
            "KumoMartShortcut": "Kumo Mart",
            "MessagesShortcut": "Messages",
            "PhoneShortcut": "Phone",
        },
        "only the visible HUD shortcut tiles are logged",
    )
    assert_eq(world._session.state(), before_state, "HudState must not change game state")
    assert_eq(driver.player().global_position, before_position)

    # HPA-1113: HudState reports the tip card's real visibility, so A2 can see
    # the card disappear after DismissTutorial.
    driver._on_button("HudState")
    var before_dismiss: Dictionary = _log_events("hud_state").back()
    assert_true(before_dismiss["tutorial_visible"], "the undismissed tip shows on the live HUD")
    driver._on_button("DismissTutorial")
    await _wait_frames(3)
    driver._on_button("HudState")
    var after_dismiss: Dictionary = _log_events("hud_state").back()
    assert_false(after_dismiss["tutorial_visible"], "DismissTutorial hides the tip card")

    await driver._on_button("JapaneseUI")
    driver._on_button("HudState")
    var japanese: Dictionary = _log_events("hud_state").back()
    assert_eq(
        japanese["hover"]["shortcuts"]["BagShortcut"],
        TranslationServer.translate("Bag"),
        "HudState reports the translated shortcut hover name",
    )
    assert_ne(japanese["hover"]["shortcuts"]["BagShortcut"], "Bag")
    assert_ne(japanese["hover"]["clock"], reported["hover"]["clock"], "the clock hover line is translated")
    assert_ne(japanese["hover"]["market"], reported["hover"]["market"], "the market hover line is translated")
    assert_eq(
        japanese["seed"]["name"],
        TranslationServer.translate("Turnip"),
        "the seed name is logged in the active locale",
    )
    await driver._on_button("EnglishUI")

    driver._on_button("Cancel")
    await _wait_frames(3)
    assert_true(hud._pause_panel.is_visible_in_tree(), "Cancel opens Pause from the live world")
    driver._on_button("HudState")
    var paused: Dictionary = _log_events("hud_state").back()
    assert_eq(paused["panels"]["pause"], true)
    assert_eq(paused["controls"], false)
    assert_eq(paused["wallet"]["Money"]["visible"], false, "the HUD chrome hides under the phone")
    assert_eq(
        paused["hover"]["shortcuts"],
        {
            "BagShortcut": "Bag",
            "AlmanacShortcut": "Almanac",
            "CalendarShortcut": "Calendar",
            "KumoMartShortcut": "Kumo Mart",
            "MessagesShortcut": "Messages",
            "ControlsShortcut": "Controls",
            "SettingsShortcut": "Settings",
        },
        "the phone's visible shortcut tiles replace the hidden HUD row",
    )
    assert_eq(paused["hover"]["clock"], reported["hover"]["clock"])

    await driver._on_button("JapaneseUI")
    driver._on_button("HudState")
    var paused_japanese: Dictionary = _log_events("hud_state").back()
    assert_eq(
        paused_japanese["hover"]["shortcuts"]["ControlsShortcut"],
        TranslationServer.translate("Controls"),
        "the phone grid tile hover text is translated",
    )
    assert_ne(paused_japanese["hover"]["shortcuts"]["ControlsShortcut"], "Controls")
    await driver._on_button("EnglishUI")

    driver._on_button("Controls")
    await _wait_frames(3)
    assert_true(hud._pause_panel.is_showing_controls(), "Controls taps toggle_controls from Pause")
    driver._on_button("HudState")
    var controls_state: Dictionary = _log_events("hud_state").back()
    assert_eq(controls_state["controls"], true, "HudState reports the Controls view")
    assert_eq(controls_state["hover"]["shortcuts"], {}, "the Controls view hides the phone grid tiles")
    assert_true(hud._pause_panel.is_visible_in_tree())

    driver._on_button("Cancel")
    await _wait_frames(3)
    assert_true(hud._pause_panel.is_visible_in_tree(), "Esc in Controls leaves Pause open")
    driver._on_button("HudState")
    var grid: Dictionary = _log_events("hud_state").back()
    assert_eq(grid["panels"]["pause"], true)
    assert_eq(grid["controls"], false, "Esc returns Pause to the grid")
    assert_eq(grid["hover"]["shortcuts"].size(), 7, "the phone grid tiles show again on the grid")

    driver._on_button("Settings")
    await _wait_frames(3)
    assert_true(hud._settings_panel.is_visible_in_tree(), "Settings taps open_settings from Pause")
    assert_false(hud._pause_panel.is_visible_in_tree(), "Settings replaces the Pause panel")
    driver._on_button("HudState")
    var settings: Dictionary = _log_events("hud_state").back()
    assert_eq(settings["panels"]["settings"], true, "HudState names the open Settings panel")
    assert_eq(settings["panels"]["pause"], false)
    assert_eq(settings["hover"]["shortcuts"], {}, "the phone grid hides under Settings")

    driver._on_button("Cancel")
    await _wait_frames(3)
    assert_true(hud._pause_panel.is_visible_in_tree(), "Esc from Settings returns to the Pause grid")
    assert_false(hud._pause_panel.is_showing_controls(), "Settings returns to the grid")
    driver._on_button("Cancel")
    await _wait_frames(3)
    assert_false(hud._pause_panel.is_visible_in_tree(), "Esc on the grid closes Pause")
    TranslationServer.set_locale("en")


## HPA-957: each TOUR_STORY fixture starts just before its beat, so the real
## command that follows is what plays it.
func test_story_fixtures_start_just_before_each_beat() -> void:
    # Day, clock minutes and chats already read.
    var expected := {
        "s1_early": [1, 720, 0],
        "s1": [1, 1080, 0],
        "s2": [4, 540, 1],
        "s2_chat": [4, 1260, 1],
        "s3": [32, 540, 2],
        "s3_gen": [33, 540, 2],
        "s35": [42, 540, 2],
        "s4": [76, 540, 2],
        "s5_crops": [92, 1260, 2],
        "s5_empty": [92, 1260, 2],
    }
    for fixture in expected:
        var snapshot := _story_session(fixture).snapshot()
        assert_eq(
            [snapshot["day"], snapshot["time_minutes"], snapshot["messages_read"]],
            expected[fixture],
            fixture,
        )
        assert_eq(StoryRules.unread_count(snapshot), 0, "%s starts with nothing unread" % fixture)
        assert_eq(snapshot["pending_scene"], &"", "%s starts with no scene waiting" % fixture)
    assert_ne(
        SeedSaveScript._seed_story(GameSession.new().state(), "s9"), "",
        "an unknown fixture is refused",
    )

    var door := WorldContract.HOUSE_DOOR_CELL
    var early := _story_session("s1_early")
    early.use_door(door)
    assert_eq(StoryRules.unread_count(early.snapshot()), 0, "noon is too early for S1")

    var evening := _story_session("s1")
    evening.use_door(door)
    assert_eq(StoryRules.unread_count(evening.snapshot()), 1, "S1 arrives at the door")

    var field := _story_session("s2")
    var preview := field.preview_target_action(DriverScript.STORY_TURNIP_CELL)
    assert_eq(preview["action"], GameRules.FarmingAction.HANDS)
    assert_eq(preview["code"], GameRules.CommandCode.CROP_HARVESTED)
    field.apply_target_action(DriverScript.STORY_TURNIP_CELL)
    assert_eq(field.snapshot()["pending_scene"], &"s2_harvest", "the harvest opens S2")
    field.use_door(door)
    assert_eq(StoryRules.unread_count(field.snapshot()), 0, "no S2 chat before 21:00")

    var night := _story_session("s2_chat")
    night.use_door(door)
    assert_eq(StoryRules.unread_count(night.snapshot()), 1)
    assert_eq(StoryRules.chats(night.snapshot()["story"]).back()["id"], &"s2_chat")

    var brush := _story_session("s3")
    assert_eq(brush.inspect_stone(WorldContract.STONE_CELL), GameRules.CommandCode.STONE_FOUND)
    assert_eq(brush.snapshot()["pending_scene"], &"s3_stone")

    for row in [
        ["s3_gen", VillagerRules.VillagerId.FARMER, &"s3_gen_san"],
        ["s35", VillagerRules.VillagerId.RESIDENT, &"s35_cafe"],
        ["s4", VillagerRules.VillagerId.SHOPKEEPER, &"s4_ledger"],
    ]:
        var town := _story_session(row[0])
        town.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN)
        town.talk_to(row[1])
        assert_eq(town.snapshot()["pending_scene"], row[2], row[0])

    for row in [["s5_crops", 6], ["s5_empty", 0]]:
        var summer := _story_session(row[0])
        assert_eq(HouseFixture.sleep(summer), GameRules.CommandCode.DAY_ADVANCED)
        summer.acknowledge_month_report()
        assert_eq(summer.snapshot()["pending_scene"], &"", "%s waits for the morning" % row[0])
        summer.acknowledge_morning_summary()
        assert_eq(summer.snapshot()["pending_scene"], &"s5_withered", row[0])
        assert_eq(summer.snapshot()["last_season_withered"], row[1], row[0])
        assert_eq(summer.snapshot()["husks"].size(), row[1], row[0])


## HPA-957: from the S2 fixture the driver walks to the ripe Turnip, harvests
## it and drives the scene, and HudState reports the scene and its line.
func test_driver_harvests_the_seeded_turnip_into_the_story_scene() -> void:
    TranslationServer.set_locale("en")
    var started := await _start_driver("s2")
    if started == null:
        return
    var world: WorldShell = driver._world()
    var hud := world.hud
    hud._story_scene_panel.animate = false
    for button in ["Messages", "WalkRipeTurnip"]:
        assert_not_null(
            driver.get_node_or_null("DriverLayer/DriverPanel/Rows/%s" % button),
            "%s is a button" % button,
        )

    await _press_and_wait("WalkRipeTurnip", "At_ripe_turnip")
    assert_eq(driver.player().current_target_cell(), DriverScript.STORY_TURNIP_CELL)

    driver._on_button("Action")
    await _wait_frames(5)
    driver._on_button("HudState")
    var opened: Dictionary = _log_events("hud_state").back()
    assert_eq(opened["story_scene"], {"visible": true, "line": "1 / 12"})

    var english := String(driver._surface_caption(world))
    assert_eq(english, "CHAPTER 1 · SPRING")
    await driver._on_button("JapaneseUI")
    var japanese := String(_log_events("japanese_ui").back()["caption"])
    assert_ne(japanese, "", "the story scene has a caption")
    assert_ne(japanese, english, "the Japanese caption is re-rendered")
    await driver._on_button("EnglishUI")

    driver._on_button("Enter")
    await _wait_frames(5)
    driver._on_button("HudState")
    assert_eq(_log_events("hud_state").back()["story_scene"]["line"], "2 / 12")

    driver._on_button("Cancel")
    await _wait_frames(5)
    driver._on_button("HudState")
    var closed: Dictionary = _log_events("hud_state").back()
    assert_eq(closed["story_scene"], {"visible": false, "line": ""})
    assert_eq(int(closed["time_minutes"]), int(opened["time_minutes"]))
    assert_eq(ItemRules.count_in(world._session.snapshot()["bag"], &"turnip"), 1)


## HPA-958: from the S3 fixture the driver walks to the brush and looks in.
func test_driver_walks_to_the_stone_and_opens_its_scene() -> void:
    TranslationServer.set_locale("en")
    var started := await _start_driver("s3")
    if started == null:
        return
    var world: WorldShell = driver._world()
    await _press_and_wait("WalkStone", "At_stone")
    driver._on_button("Interact")
    await _wait_frames(5)
    assert_eq(world._session.snapshot()["pending_scene"], &"s3_stone")


## HPA-957: HudState reports the unread count, both tiles' badges, the banner
## and the Messages app as S1 arrives at the door and is read.
func test_driver_state_follows_the_first_chat_to_the_messages_app() -> void:
    TranslationServer.set_locale("en")
    var started := await _start_driver("s1")
    if started == null:
        return
    var world: WorldShell = driver._world()
    var hud := world.hud
    var no_badge := {"text": "", "visible": false}

    driver._on_button("HudState")
    var before: Dictionary = _log_events("hud_state").back()
    assert_eq(int(before["unread"]), 0)
    assert_eq(before["badges"], {"hud": no_badge, "phone": no_badge})
    assert_eq(before["banner"], {"text": "", "visible": false})
    assert_eq(before["story_scene"], {"visible": false, "line": ""})
    assert_null(before["messages"])

    await _press_and_wait("WalkHouseDoor", "At_house_door")
    driver._on_button("Interact")
    await _wait_frames(5)
    driver._on_button("HudState")
    var arrived: Dictionary = _log_events("hud_state").back()
    assert_eq(int(arrived["unread"]), 1)
    assert_eq(arrived["badges"]["hud"], {"text": "1", "visible": true})
    assert_eq(
        arrived["banner"],
        {"text": StoryRules.banner_preview(&"s1_chat"), "visible": true},
    )

    driver._on_button("Cancel")
    await _wait_frames(3)
    driver._on_button("HudState")
    var home: Dictionary = _log_events("hud_state").back()
    assert_eq(home["badges"]["phone"], {"text": "1", "visible": true})
    assert_eq(home["badges"]["hud"], {"text": "1", "visible": false}, "the HUD hides under Pause")
    driver._on_button("Cancel")
    await _wait_frames(3)

    driver._on_button("Messages")
    await _wait_frames(8)
    driver._on_button("HudState")
    var reading: Dictionary = _log_events("hud_state").back()
    assert_eq(reading["panels"]["messages"], true)
    assert_eq(reading["messages"]["dates"], ["Mon 1 Mar · 18:00"])
    assert_eq(reading["messages"]["new"], "1 new")
    assert_eq(int(reading["unread"]), 0)
    assert_eq(reading["badges"], {"hud": no_badge, "phone": no_badge})
    assert_eq(reading["banner"]["visible"], false)

    driver._on_button("Down")
    await _wait_frames(3)
    driver._on_button("HudState")
    var scrolled: Dictionary = _log_events("hud_state").back()
    assert_gt(int(scrolled["messages"]["scroll"]), int(reading["messages"]["scroll"]))
    driver._on_button("Up")
    await _wait_frames(3)
    driver._on_button("HudState")
    assert_eq(
        int(_log_events("hud_state").back()["messages"]["scroll"]),
        int(reading["messages"]["scroll"]),
    )

    var english := String(driver._surface_caption(world))
    assert_eq(english, "Former colleague")
    await driver._on_button("ChineseUI")
    var chinese := String(_log_events("chinese_ui").back()["caption"])
    assert_ne(chinese, english, "the Chinese caption is re-rendered")
    assert_true(_visible_caption_texts(hud._messages_panel).has(chinese))
    await driver._on_button("EnglishUI")

    driver._on_button("Messages")
    await _wait_frames(3)
    driver._on_button("HudState")
    var after: Dictionary = _log_events("hud_state").back()
    assert_eq(after["panels"]["messages"], false)
    assert_null(after["messages"])


## HPA-1113: with the HUD chrome up and no modal, the language log's caption
## comes from a rendered HUD label — the seed card name — in all three locales,
## never the synthesized "Bag 1 / 40" meter text.
func test_hud_locale_caption_reads_the_visible_seed_name() -> void:
    TranslationServer.set_locale("en")
    var started := await _start_driver()
    if started == null:
        return
    var world: WorldShell = driver._world()
    var hud := world.hud
    var seed_name := hud.seed_slot_row().picked_name_label()
    assert_true(seed_name.is_visible_in_tree(), "the seed name shows on the live HUD")
    var english := String(driver._surface_caption(world))
    assert_eq(english, seed_name.atr(seed_name.text), "the HUD caption is the rendered seed name")
    assert_eq(english, "Turnip")
    assert_ne(english, hud._chrome.bag_meter_text(), "the caption is not the synthesized bag meter")
    for entry in [
        ["ChineseUI", "chinese_ui", "zh_TW"],
        ["JapaneseUI", "japanese_ui", "ja"],
        ["EnglishUI", "english_ui", "en"],
    ]:
        await driver._on_button(entry[0])
        var event: Dictionary = _log_events(entry[1]).back()
        assert_eq(event.get("locale"), entry[2])
        var caption := String(event.get("caption", ""))
        assert_eq(
            caption,
            seed_name.atr(seed_name.text),
            "%s HUD caption is the rendered seed name" % entry[2],
        )
        assert_true(
            _visible_caption_texts(hud.seed_slot_row()).has(caption),
            "%s HUD caption is visible on SeedSlotRow" % entry[2],
        )
        assert_ne(caption, hud._chrome.bag_meter_text(), "%s caption is not the bag meter" % entry[2])
        if entry[2] != "en":
            assert_ne(caption, english, "%s HUD caption translates" % entry[2])
    TranslationServer.set_locale("en")


## PHX-83: all four TOUR_SLOTS fixtures validate, restore, and satisfy their
## setup contracts (including auto-fill and crowded indoor tip + banner).
func test_slots_fixtures_match_their_contracts() -> void:
    assert_ne(
        SeedSaveScript._seed_slots(GameSession.new().state(), "unknown"), "",
        "an unknown TOUR_SLOTS fixture is refused",
    )

    var states_raw := GameSession.new().state()
    assert_eq(SeedSaveScript._seed_slots(states_raw, "states"), "")
    states_raw["intro_acknowledged"] = true
    assert_eq(SessionStateValidator.state_error(states_raw), "")
    var states_session := GameSession.new()
    assert_true(states_session.restore_state(states_raw))
    var states_snap := states_session.snapshot()
    assert_eq(states_snap["day"], 1)
    assert_eq(states_snap["money"], 15000)
    assert_eq(
        states_snap["seed_slots"],
        [&"turnip_seeds", &"potato_seeds", &"tomato_seeds", &"", &"", &"", &"", &""],
    )
    assert_eq(states_snap["picked_slot"], 0)
    assert_eq(ItemRules.count_in(states_snap["bag"], &"turnip_seeds"), 1)
    assert_eq(ItemRules.count_in(states_snap["bag"], &"potato_seeds"), 0)
    assert_eq(ItemRules.count_in(states_snap["bag"], &"tomato_seeds"), 2)
    assert_eq(ItemRules.count_in(states_snap["bag"], &"corn_seeds"), 2)
    assert_eq(ContentRules.next_tutorial_prompt(states_snap).get("id"), &"plant")
    assert_eq(
        states_session.preview_target_action(SeedSaveScript.STATES_FIELD_CELL)["code"],
        GameRules.CommandCode.CROP_PLANTED,
    )
    assert_eq(
        states_session.preview_target_action(DriverScript.STORY_TURNIP_CELL)["code"],
        GameRules.CommandCode.CROP_PLANTED,
    )

    for variant in ["autumn", "autumn_parcel"]:
        var raw := GameSession.new().state()
        assert_eq(SeedSaveScript._seed_slots(raw, variant), "")
        raw["intro_acknowledged"] = true
        assert_eq(SessionStateValidator.state_error(raw), "", variant)
        var session := GameSession.new()
        assert_true(session.restore_state(raw), variant)
        var snap := session.snapshot()
        assert_eq(snap["day"], SeasonFixture.AUTUMN_START, variant)
        assert_eq(snap["bag"], {}, variant)
        assert_eq(ItemRules.count_in(snap["warehouse"], &"sweet_potato_seeds"), 4, variant)
        assert_eq(
            snap["seed_slots"][7],
            &"komatsuna_seeds" if variant == "autumn" else &"daikon_seeds",
            variant,
        )
        for index in 7:
            assert_eq(
                ItemRules.count_in(snap["bag"], snap["seed_slots"][index]), 0,
                "%s slot %d starts run out" % [variant, index],
            )
    var autumn_raw := GameSession.new().state()
    SeedSaveScript._seed_slots(autumn_raw, "autumn")
    autumn_raw["intro_acknowledged"] = true
    var autumn := GameSession.new()
    assert_true(autumn.restore_state(autumn_raw))
    assert_eq(autumn.take_from_warehouse(&"sweet_potato_seeds", 1), GameRules.CommandCode.ITEMS_TAKEN)
    assert_eq(autumn.snapshot()["seed_slots"][0], &"sweet_potato_seeds")
    autumn.travel(WorldContract.TRUCK_CELL, GameRules.MapId.TOWN)
    assert_eq(autumn.buy_seeds(GameRules.CropKind.PUMPKIN, 1, TownContract.SHOP_CELL), GameRules.CommandCode.SEEDS_PURCHASED)
    assert_eq(autumn.snapshot()["seed_slots"][1], &"pumpkin_seeds")
    assert_eq(autumn.order_online(&"komatsuna_seeds", 1), GameRules.CommandCode.ORDER_PLACED)
    assert_eq(autumn.travel(TownContract.TRUCK_CELL, GameRules.MapId.FARM), GameRules.CommandCode.TRAVELLED)
    assert_eq(HouseFixture.sleep(autumn), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(autumn.snapshot()["seed_slots"][7], &"komatsuna_seeds")

    var parcel_raw := GameSession.new().state()
    SeedSaveScript._seed_slots(parcel_raw, "autumn_parcel")
    parcel_raw["intro_acknowledged"] = true
    var parcel := GameSession.new()
    assert_true(parcel.restore_state(parcel_raw))
    assert_eq(parcel.order_online(&"komatsuna_seeds", 1), GameRules.CommandCode.ORDER_PLACED)
    assert_eq(HouseFixture.sleep(parcel), GameRules.CommandCode.DAY_ADVANCED)
    assert_eq(parcel.snapshot()["seed_slots"][0], &"komatsuna_seeds")
    assert_eq(parcel.snapshot()["seed_slots"][7], &"daikon_seeds")

    var crowded_raw := GameSession.new().state()
    assert_eq(SeedSaveScript._seed_slots(crowded_raw, "crowded"), "")
    crowded_raw["intro_acknowledged"] = true
    assert_eq(SessionStateValidator.state_error(crowded_raw), "")
    var crowded := GameSession.new()
    assert_true(crowded.restore_state(crowded_raw))
    var crowded_snap := crowded.snapshot()
    assert_eq(crowded_snap["day"], 1)
    assert_eq(crowded_snap["time_minutes"], 18 * 60)
    assert_eq(crowded_snap["money"], 99999999)
    assert_eq(ItemRules.count_in(crowded_snap["pending_shipment"], &"turnip"), 3)
    assert_eq(ContentRules.next_tutorial_prompt(crowded_snap).get("id"), &"sleep")
    assert_eq(crowded.use_door(WorldContract.HOUSE_DOOR_CELL), GameRules.CommandCode.DOOR_USED)
    assert_eq(ContentRules.next_tutorial_prompt(crowded.snapshot()).get("id"), &"sleep")
    assert_eq(StoryRules.unread_count(crowded.snapshot()), 1)


## PHX-83: live driver buttons Slot1-Slot8 send real keys 1-8, WalkField and
## WalkRipeTurnip face the two tilled empty cells of TOUR_SLOTS=states, and
## HudState logs seed slots, picked slot, selected seed, and HUD rectangles.
func test_driver_slot_buttons_walks_and_hud_rects_on_states_fixture() -> void:
    TranslationServer.set_locale("en")
    _clean_test_storage()
    var seeded := GameSession.new().state()
    assert_eq(SeedSaveScript._seed_slots(seeded, "states"), "")
    seeded["intro_acknowledged"] = true
    assert_eq(SessionStateValidator.state_error(seeded), "")
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_STORAGE_DIR))
    assert_eq(SaveRepository.new(TEST_SAVE_PATH).save(seeded), OK)
    OS.set_environment("PHOENIX_MCP_LOG", TEST_LOG_PATH)
    driver = DriverScene.instantiate()
    driver.call("configure_storage_dir", TEST_STORAGE_DIR)
    add_child_autoqfree(driver)
    await _wait_frames(3)
    var title := driver.app.get_node_or_null("TitleScreen") as TitleScreen
    assert_not_null(title)
    if title == null:
        return
    title.continue_requested.emit()
    await _wait_frames(3)
    var world: WorldShell = driver._world()
    assert_not_null(world)
    if world == null:
        return
    world.clock_running = false

    for slot_number in range(1, 9):
        assert_not_null(
            driver.get_node_or_null("DriverLayer/DriverPanel/Rows/Slot%d" % slot_number),
            "Slot%d is a driver button" % slot_number,
        )

    driver._on_button("HudState")
    var initial: Dictionary = _log_events("hud_state").back()
    assert_eq(
        initial["seed_slots"],
        ["turnip_seeds", "potato_seeds", "tomato_seeds", "", "", "", "", ""],
    )
    assert_eq(int(initial["picked_slot"]), 0)
    assert_eq(initial["selected_seed"], "turnip")
    var rects: Dictionary = initial["rects"]
    for key in ["slot_row", "tutorial", "wallet", "clock", "stamina"]:
        _assert_rect_drawn(rects, key)
    assert_false(rects["banner"]["visible"])
    _assert_rect_drawn(rects["app_tiles"], "BagShortcut")
    _assert_rect_drawn(rects["app_badges"], "BagShortcut")
    assert_false(rects["unread_badges"]["hud"]["visible"])

    # Slot2 is run-out and Slot4 is empty: neither moves the pick nor toasts.
    driver._on_button("Slot2")
    await _wait_frames(3)
    assert_eq(int(world._session.snapshot()["picked_slot"]), 0)
    assert_eq(world.hud.toast_text(), "")
    driver._on_button("Slot4")
    await _wait_frames(3)
    assert_eq(int(world._session.snapshot()["picked_slot"]), 0)
    assert_eq(world.hud.toast_text(), "")
    # Slot3 is out-of-season Tomato (still held), so picking succeeds.
    driver._on_button("Slot3")
    await _wait_frames(3)
    assert_eq(int(world._session.snapshot()["picked_slot"]), 2)
    assert_eq(world._session.snapshot()["selected_seed"], &"tomato")
    # Slot1 returns to ready Turnip.
    driver._on_button("Slot1")
    await _wait_frames(3)
    assert_eq(int(world._session.snapshot()["picked_slot"]), 0)
    assert_eq(world._session.snapshot()["selected_seed"], &"turnip")

    # Both walks must face the two seeded tilled empty cells and preview planting.
    await _press_and_wait("WalkField", "At_field")
    assert_eq(driver.player().current_target_cell(), SeedSaveScript.STATES_FIELD_CELL)
    assert_eq(
        world._session.preview_target_action(driver.player().current_target_cell())["code"],
        GameRules.CommandCode.CROP_PLANTED,
    )
    await _press_and_wait("WalkRipeTurnip", "At_ripe_turnip")
    assert_eq(driver.player().current_target_cell(), DriverScript.STORY_TURNIP_CELL)
    assert_eq(
        world._session.preview_target_action(driver.player().current_target_cell())["code"],
        GameRules.CommandCode.CROP_PLANTED,
    )

    # Opening Pause swaps the reported app tile and badge rects to the phone grid.
    driver._on_button("Cancel")
    await _wait_frames(3)
    driver._on_button("HudState")
    var paused_rects: Dictionary = _log_events("hud_state").back()["rects"]
    _assert_rect_drawn(paused_rects["app_tiles"], "ControlsShortcut")
    _assert_rect_drawn(paused_rects["app_badges"], "ControlsShortcut")
    assert_false(paused_rects["app_tiles"].has("PhoneShortcut"))


## A logged HUD rect that is on screen with a real size.
func _assert_rect_drawn(rects: Dictionary, key: String) -> void:
    assert_true(rects.has(key), "%s is logged" % key)
    if not rects.has(key):
        return
    assert_true(rects[key]["visible"], "%s rect is visible" % key)
    assert_gt(float(rects[key]["rect"][2]), 0.0, "%s width > 0" % key)
    assert_gt(float(rects[key]["rect"][3]), 0.0, "%s height > 0" % key)


## Every displayed text of a surface's visible labels, as atr() renders them.
func _visible_caption_texts(surface: Control) -> Array[String]:
    var texts: Array[String] = []
    for node in surface.find_children("*", "Label", true, false) as Array[Label]:
        if not node.is_visible_in_tree():
            continue
        var shown := node.atr(node.text).strip_edges()
        if shown != "":
            texts.append(shown)
    return texts


## The `data` payload of every logged event named `event_name`, in order.
func _log_events(event_name: String) -> Array[Dictionary]:
    driver.log_file.flush()
    var events: Array[Dictionary] = []
    var reader := FileAccess.open(TEST_LOG_PATH, FileAccess.READ)
    while reader != null and not reader.eof_reached():
        var line := reader.get_line()
        if line.is_empty():
            continue
        var entry: Dictionary = JSON.parse_string(line)
        if entry.get("event") == event_name:
            events.append(entry["data"])
    return events


## The `state` of every action line written so far.
func _log_states() -> Array[Dictionary]:
    driver.log_file.flush()
    var states: Array[Dictionary] = []
    var reader := FileAccess.open(TEST_LOG_PATH, FileAccess.READ)
    while reader != null and not reader.eof_reached():
        var line := reader.get_line()
        if line.is_empty():
            continue
        var entry: Dictionary = JSON.parse_string(line)
        if entry.has("state"):
            states.append(entry["state"])
    return states
