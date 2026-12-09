extends GutTest
## HPA-1275 decorate mode in the running shell: F opens it only inside the
## farmhouse, the tray shows the Bag's furniture, W/A/S/D move a cursor along
## the floor grid, R flips, Enter places and X picks up through the session,
## and the room draws the cursor green or red from `preview_place()`.

const TATAMI := &"tatami_mat"
const TABLE := &"low_table"
const CUSHION := &"floor_cushion"
const SHELF := &"bamboo_shelf"
const SCREEN := &"folding_screen"
const LANTERN := &"paper_lantern"
const STONE := &"stone_lantern"
const BRAZIER := &"clay_brazier"
## Where the farmer stands in every test, facing the room's open floor.
const FARMER := Vector2(5.5, 4.5)

func after_each() -> void:
    TranslationServer.set_locale("en")

func _world() -> WorldShell:
    var world := (load("res://scenes/world/world.tscn") as PackedScene).instantiate() as WorldShell
    world.clock_running = false
    add_child_autoqfree(world)
    (world.hud.get_node("HudRoot/OnboardingOverlay") as OnboardingOverlay).animate = false
    for pressed in [true, false]:
        var cancel := InputEventAction.new()
        cancel.action = &"ui_cancel"
        cancel.pressed = pressed
        world.get_viewport().push_input(cancel)
    return world

## Seeds the bag and the layout on the farm, then walks in through the door.
func _inside(
    world: WorldShell, bag: Dictionary, layout: Array = [], warehouse: Dictionary = {}
) -> HouseMap:
    var state := world._session.state()
    state["bag"] = bag
    state["warehouse"] = warehouse
    state["furniture"] = layout
    assert_true(world._session.restore_state(state))
    world._refresh_from_session()
    HouseFixture.enter(world._session)
    world.load_map(GameMap.Arrival.DOOR)
    world.player.global_position = WorldMath.grid_to_world(FARMER)
    world.player.facing = WorldMath.Facing.DOWN
    world.player.velocity = Vector2.ZERO
    world._process(0.0)
    return world.get_node("HouseMap") as HouseMap

func _panel(world: WorldShell) -> DecoratePanel:
    return world.hud.get_node("HudRoot/DecoratePanel") as DecoratePanel

func _key(world: WorldShell, keycode: Key) -> void:
    for pressed in [true, false]:
        var event := InputEventKey.new()
        event.keycode = keycode
        event.physical_keycode = keycode
        event.pressed = pressed
        world.get_viewport().push_input(event)

func _keys(world: WorldShell, keycode: Key, times: int) -> void:
    for _press in times:
        _key(world, keycode)

## Opens decorate mode with F and checks it opened.
func _decorate(world: WorldShell) -> DecoratePanel:
    _key(world, KEY_F)
    assert_true(world.hud.is_decorating(), "F opens decorate mode in the house")
    return _panel(world)

## W/A/S/D until the cursor is on `cell`.
func _move_to(world: WorldShell, panel: DecoratePanel, cell: Vector2i) -> void:
    for _step in 40:
        var at := panel.cursor_cell()
        if at == cell:
            return
        if at.x != cell.x:
            _key(world, KEY_D if at.x < cell.x else KEY_A)
        else:
            _key(world, KEY_S if at.y < cell.y else KEY_W)
    assert_eq(panel.cursor_cell(), cell, "the cursor reaches %s" % cell)

func _look(house: HouseMap) -> DecorateCursor.Look:
    return house.decorate_cursor().look()

func _bag(world: WorldShell) -> Dictionary:
    return world._session.snapshot()["bag"]

func _layout(world: WorldShell) -> Array:
    return world._session.snapshot()["furniture"]

func _piece(item_id: StringName, cell: Vector2i, flipped := false) -> Dictionary:
    return HouseFixture.piece(item_id, cell, flipped)

# --- opening and closing -------------------------------------------------------------

func test_f_and_x_are_bound_and_f_opens_decorate_only_in_the_house() -> void:
    for action in [&"toggle_decorate", &"decorate_pick_up"]:
        assert_true(InputMap.has_action(action))
    var f_key := InputMap.action_get_events(&"toggle_decorate")[0] as InputEventKey
    var x_key := InputMap.action_get_events(&"decorate_pick_up")[0] as InputEventKey
    assert_eq(f_key.physical_keycode, KEY_F)
    assert_eq(x_key.physical_keycode, KEY_X)

    var world := _world()
    var before := world._session.snapshot()
    _key(world, KEY_F)
    assert_false(world.hud.is_decorating(), "F does nothing on the farm")
    assert_false(world.hud.has_blocking_modal())
    assert_eq(world.hud.toast_text(), "", "and says nothing")
    assert_eq(world._session.snapshot(), before)

    var house := _inside(world, {TABLE: 1})
    _key(world, KEY_F)
    assert_true(world.hud.is_decorating())
    assert_true(world.hud.has_blocking_modal(), "decorate mode blocks the world like a modal")
    assert_false(world._world_input_enabled)
    assert_not_null(house.decorate_cursor(), "the cursor is on the floor")
    assert_true(_panel(world).visible)
    var entities := house.get_node("Entities") as Node2D
    assert_lt(house.decorate_cursor().z_index, entities.z_index, "the grid and fill lie under the room")
    var outline := house.decorate_cursor().outline()
    assert_false(outline.z_as_relative)
    assert_gt(outline.z_index, entities.z_index, "the outline shows over the futon and every piece")

func test_f_over_another_modal_does_nothing() -> void:
    var world := _world()
    _inside(world, {TABLE: 1})
    world.hud.open_bag()
    _key(world, KEY_F)
    assert_false(world.hud.is_decorating(), "the Bag is open, so F is not a decorate key")
    world.hud.close_bag()
    world.hud.open_workbench()
    _key(world, KEY_F)
    assert_false(world.hud.is_decorating())

func test_f_and_esc_close_decorate_mode_and_hide_the_cursor() -> void:
    var world := _world()
    var house := _inside(world, {TABLE: 1})
    var panel := _decorate(world)
    assert_not_null(house.decorate_ghost())
    _key(world, KEY_F)
    assert_false(world.hud.is_decorating(), "F again closes it")
    assert_false(world.hud.has_blocking_modal())
    assert_null(house.decorate_cursor())
    assert_null(house.decorate_ghost())
    assert_true(world._world_input_enabled, "the farmer walks again")

    _decorate(world)
    var cancel := InputEventAction.new()
    cancel.action = &"ui_cancel"
    cancel.pressed = true
    world.get_viewport().push_input(cancel)
    assert_false(world.hud.is_decorating(), "Esc closes it too")
    assert_false(world.hud.has_blocking_modal(), "and does not open Pause")
    assert_null(house.decorate_cursor())
    assert_false(panel.visible)

func test_a_forced_close_or_leaving_the_map_ends_decorating() -> void:
    var world := _world()
    var house := _inside(world, {TABLE: 1})
    _decorate(world)
    world.hud.close_modals()
    assert_false(world.hud.is_decorating())
    assert_null(house.decorate_cursor(), "a forced close hides the cursor as well")
    # Closing again while closed says nothing.
    var panel := _panel(world)
    watch_signals(panel)
    world.hud.close_modals()
    world.hud.close_decorate()
    panel.close_panel()
    assert_signal_not_emitted(panel, "closed", "a closed panel does not close again")
    _decorate(world)
    world._session.use_door(HouseContract.DOOR_CELL)
    world.load_map(GameMap.Arrival.DOOR)
    assert_false(world.hud.is_decorating(), "the swap closes it")
    assert_false(world.hud.has_blocking_modal())
    assert_true(world._world_input_enabled)

func test_the_clock_pauses_and_the_farmer_stops_while_decorating() -> void:
    var world := _world()
    _inside(world, {TABLE: 1})
    var start: int = world._session.snapshot()["time_minutes"]
    world._advance_passive_clock(10.0)
    assert_gt(world._session.snapshot()["time_minutes"], start, "the clock ticks in the house")
    var ticked: int = world._session.snapshot()["time_minutes"]
    _decorate(world)
    world._advance_passive_clock(10.0)
    assert_eq(world._session.snapshot()["time_minutes"], ticked, "decorate mode pauses it")
    world.player.velocity = Vector2(50.0, 0.0)
    # physics_frame fires before the tick's _physics_process, so wait for two.
    await get_tree().physics_frame
    await get_tree().physics_frame
    assert_eq(world.player.velocity, Vector2.ZERO, "the farmer does not walk")
    _key(world, KEY_F)
    world._advance_passive_clock(10.0)
    assert_gt(world._session.snapshot()["time_minutes"], ticked, "and it runs again afterwards")

func test_the_target_highlight_and_prompts_hide_while_decorating() -> void:
    var world := _world()
    _inside(world, {TABLE: 1})
    world._process(0.0)
    assert_true(world.player.target_highlight.visible, "the farmer's own target shows normally")
    _decorate(world)
    world._process(0.0)
    assert_false(world.player.target_highlight.visible, "the cursor is the only highlight")
    assert_eq(world.hud.prompt_text(), "")
    await get_tree().physics_frame
    await get_tree().physics_frame
    assert_false(world.player.target_highlight.visible, "a physics tick does not bring it back")
    _key(world, KEY_F)
    world._process(0.0)
    assert_true(world.player.target_highlight.visible, "it is the farmer's again once the mode closes")

## The drawn art of a piece or the ghost, in world pixels.
func _art_rect(node: Node2D) -> Rect2:
    var sprite := node.find_child("Sprite2D", true, false) as Sprite2D
    return sprite.get_global_transform() * sprite.get_rect()

func test_decorate_frames_the_whole_room_above_the_tray_and_puts_the_camera_back() -> void:
    var world := _world()
    # The tallest pieces stand against the back walls; a cushion takes the south corner.
    var house := _inside(world, {SCREEN: 1}, [
        _piece(SHELF, Vector2i(0, 0)), _piece(SCREEN, Vector2i(8, 0)), _piece(CUSHION, Vector2i(9, 7)),
    ])
    var bounds := HouseContract.camera_bounds()
    var camera := world.player.get_node("Camera2D") as Camera2D
    var panel := _decorate(world)
    # The screen's ghost stands against the back wall too.
    _move_to(world, panel, Vector2i(1, 0))
    await get_tree().physics_frame
    await get_tree().physics_frame
    assert_eq(camera.zoom, Vector2.ONE * HouseContract.DECORATE_ZOOM)
    var screen := WorldContract.VIEW_SIZE * WorldContract.CAMERA_ZOOM
    var view_size := screen / camera.zoom
    var view := Rect2(camera.get_screen_center_position() - view_size * 0.5, view_size)
    var clear := Rect2(view.position, view.size - Vector2(0.0, DecoratePanel.COVERED_HEIGHT / camera.zoom.y))
    assert_true(clear.encloses(HouseContract.room_bounds()), "the whole room shows above the tray")
    assert_almost_eq(
        clear.get_center().y, HouseContract.room_bounds().get_center().y, 1.0, "centred in that space"
    )
    var pieces: Array[Node2D] = [
        house.find_child("Furniture0", true, false) as Node2D,
        house.find_child("Furniture1", true, false) as Node2D,
        house.find_child("Furniture2", true, false) as Node2D,
        house.decorate_ghost(),
    ]
    for piece in pieces:
        assert_true(clear.encloses(_art_rect(piece)), "%s shows whole above the tray" % piece.name)
    var void_rect := world.get_node("HouseMap/Void") as ColorRect
    assert_true(void_rect.get_global_rect().encloses(view), "the void fills the wider view")

    _key(world, KEY_F)
    assert_eq(camera.zoom, Vector2.ONE * WorldContract.CAMERA_ZOOM, "the room zoom comes back")
    assert_eq(camera.limit_left, int(bounds.position.x))
    assert_eq(camera.limit_top, int(bounds.position.y))
    assert_eq(camera.limit_right, int(bounds.end.x))
    assert_eq(camera.limit_bottom, int(bounds.end.y))

func test_the_covered_height_is_exactly_the_dock_the_panel_lays_out() -> void:
    var world := _world()
    _inside(world, {TABLE: 1})
    var panel := _decorate(world)
    var dock := panel.get_node("Dock") as Control
    assert_eq(
        int(dock.get_combined_minimum_size().y) + DecoratePanel.DOCK_BOTTOM_MARGIN,
        DecoratePanel.COVERED_HEIGHT,
        "the tray, the gap and the hints really are as tall as the framing assumes",
    )
    var toast := world.hud.get_node("HudRoot/Toast") as Control
    assert_gt(-toast.offset_bottom, float(DecoratePanel.COVERED_HEIGHT), "and the toast sits above them")
    _key(world, KEY_F)
    assert_eq(-toast.offset_bottom, GameHud.TOAST_BOTTOM, "back to its usual place once the mode closes")

# --- the tray -------------------------------------------------------------------------

func test_the_tray_lists_the_bags_furniture_and_counts_the_pieces() -> void:
    var world := _world()
    _inside(world, {TABLE: 2, CUSHION: 3, &"turnip": 5, TATAMI: 1}, [_piece(SHELF, Vector2i(8, 5))])
    var panel := _decorate(world)
    assert_eq(panel.pieces(), [TATAMI, TABLE, CUSHION] as Array[StringName], "bag furniture in table order")
    assert_eq(panel.count_text(), "6 pieces to place")
    assert_eq(panel.selected_item(), TATAMI)
    assert_eq(panel.tile_states(), [
        {"item": TATAMI, "name": "Tatami mat", "size": "2 × 2", "count": "×1", "selected": true},
        {"item": TABLE, "name": "Low table", "size": "2 × 1", "count": "×2", "selected": false},
        {"item": CUSHION, "name": "Floor cushion", "size": "1 × 1", "count": "×3", "selected": false},
    ])
    assert_eq(panel.empty_text(), "")

func test_the_tray_shows_only_the_bag_not_the_warehouse() -> void:
    var world := _world()
    _inside(world, {TABLE: 1}, [], {CUSHION: 4})
    var panel := _decorate(world)
    assert_eq(panel.pieces(), [TABLE] as Array[StringName])
    assert_eq(panel.count_text(), "1 piece to place")

func test_q_and_e_walk_the_tray_and_wrap() -> void:
    var world := _world()
    _inside(world, {TABLE: 1, CUSHION: 1, STONE: 1})
    var panel := _decorate(world)
    assert_eq(panel.selected_item(), TABLE)
    _key(world, KEY_E)
    assert_eq(panel.selected_item(), CUSHION)
    _key(world, KEY_E)
    assert_eq(panel.selected_item(), STONE)
    _key(world, KEY_E)
    assert_eq(panel.selected_item(), TABLE, "E wraps from the last piece to the first")
    _key(world, KEY_Q)
    assert_eq(panel.selected_item(), STONE, "Q wraps back")
    assert_eq(world._session.snapshot()["bag"], {TABLE: 1, CUSHION: 1, STONE: 1}, "choosing places nothing")

func test_the_tray_window_slides_to_keep_the_selected_piece_in_view() -> void:
    var world := _world()
    var bag := {}
    for item_id in ItemRules.furniture_ids():
        bag[item_id] = 1
    _inside(world, bag)
    var panel := _decorate(world)
    var kinds := ItemRules.furniture_ids()
    assert_eq(kinds.size(), 8, "the whole range of furniture is held")
    var shown := panel.tile_states()
    assert_eq(shown.size(), DecoratePanel.VISIBLE_TILES)
    assert_eq(shown[0]["item"], kinds[0])
    assert_true(shown[0]["selected"])
    for _press in 7:
        _key(world, KEY_E)
    assert_eq(panel.selected_item(), kinds[7])
    shown = panel.tile_states()
    assert_eq(shown.size(), DecoratePanel.VISIBLE_TILES)
    assert_eq(shown[-1]["item"], kinds[7], "the window slid to the last piece")
    assert_true(shown[-1]["selected"])
    _key(world, KEY_E)
    assert_eq(panel.tile_states()[0]["item"], kinds[0], "and wraps back to the start")

func test_clicking_a_tile_chooses_that_piece() -> void:
    var world := _world()
    _inside(world, {TABLE: 1, CUSHION: 1})
    var panel := _decorate(world)
    var tile := panel.find_child("Tile_%s" % CUSHION, true, false) as Control
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    tile.gui_input.emit(click)
    assert_eq(panel.selected_item(), CUSHION)

func test_the_empty_tray_says_so_and_the_cursor_still_moves_to_pick_up() -> void:
    var world := _world()
    var house := _inside(world, {}, [_piece(CUSHION, Vector2i(3, 3))])
    var panel := _decorate(world)
    assert_eq(panel.selected_item(), &"")
    assert_eq(panel.pieces(), [] as Array[StringName])
    assert_eq(panel.tile_states(), [] as Array[Dictionary])
    assert_eq(panel.empty_text(), "No furniture in your bag. Craft some at the workbench.")
    assert_eq(panel.count_text(), "No pieces to place")
    assert_eq(_look(house), DecorateCursor.Look.PICK_UP, "a plain one-cell pick-up cursor")
    assert_eq(house.decorate_cursor().footprint(), Rect2i(panel.cursor_cell(), Vector2i.ONE))
    assert_null(house.decorate_ghost())

    _key(world, KEY_E)
    _key(world, KEY_ENTER)
    assert_eq(_layout(world).size(), 1, "Enter has nothing to place")
    assert_eq(world.hud.toast_text(), "")
    _key(world, KEY_R)
    assert_false(panel.is_flipped(), "R has nothing to flip")

    _move_to(world, panel, Vector2i(3, 3))
    assert_eq(house.decorate_cursor().footprint(), Rect2i(3, 3, 1, 1))
    _key(world, KEY_X)
    assert_eq(_layout(world), [])
    assert_eq(_bag(world), {CUSHION: 1})
    assert_eq(panel.pieces(), [CUSHION] as Array[StringName], "the piece is back in the tray")
    assert_eq(panel.selected_item(), CUSHION, "and chosen")
    assert_false(panel.is_flipped(), "unflipped")
    assert_eq(panel.count_text(), "1 piece to place")
    assert_eq(panel.empty_text(), "")

func test_the_new_words_follow_the_language() -> void:
    var world := _world()
    _inside(world, {TABLE: 2})
    var panel := _decorate(world)
    assert_eq(panel.count_text(), "2 pieces to place")
    TranslationServer.set_locale("ja")
    panel.present(world._session.snapshot())
    assert_eq(panel.count_text(), "置ける家具 2 個")
    TranslationServer.set_locale("zh_TW")
    panel.present(world._session.snapshot())
    assert_eq(panel.count_text(), "有 2 件可擺放")
    assert_eq(TranslationServer.translate("Decorate"), "佈置")
    for word in ["Decorate", "piece", "flip", "place", "pick up", "done", "1 piece to place", "No pieces to place"]:
        assert_ne(TranslationServer.translate(word), word, "%s has a zh_TW translation" % word)
    TranslationServer.set_locale("ja")
    for word in ["Decorate", "piece", "flip", "place", "pick up", "done", "1 piece to place", "No pieces to place"]:
        assert_ne(TranslationServer.translate(word), word, "%s has a ja translation" % word)

# --- the cursor ---------------------------------------------------------------------------

func test_the_cursor_starts_on_the_faced_cell() -> void:
    var world := _world()
    _inside(world, {TABLE: 1})
    var faced: Vector2i = world.player.current_target_cell()
    assert_eq(faced, Vector2i(6, 5))
    var panel := _decorate(world)
    assert_eq(panel.cursor_cell(), faced)

func test_the_cursor_starts_under_the_farmer_when_he_faces_the_wall() -> void:
    var world := _world()
    _inside(world, {TABLE: 1})
    world.player.global_position = WorldMath.grid_to_world(Vector2(5.5, 0.5))
    world.player.facing = WorldMath.Facing.UP
    assert_null(world.player.current_target_cell(), "there is no cell beyond the wall")
    var panel := _decorate(world)
    assert_eq(panel.cursor_cell(), Vector2i(5, 0))

func test_wasd_move_one_cell_along_the_grid_axes_and_stop_at_the_floor() -> void:
    var world := _world()
    var house := _inside(world, {CUSHION: 1})
    var panel := _decorate(world)
    var start := panel.cursor_cell()
    _key(world, KEY_D)
    assert_eq(panel.cursor_cell(), start + Vector2i(1, 0), "D is +x")
    _key(world, KEY_S)
    assert_eq(panel.cursor_cell(), start + Vector2i(1, 1), "S is +y")
    _key(world, KEY_A)
    assert_eq(panel.cursor_cell(), start + Vector2i(0, 1), "A is -x")
    _key(world, KEY_W)
    assert_eq(panel.cursor_cell(), start, "W is -y")
    assert_eq(house.decorate_cursor().footprint().position, start, "the room draws it there")

    _keys(world, KEY_A, 30)
    _keys(world, KEY_W, 30)
    assert_eq(panel.cursor_cell(), Vector2i(0, 0), "it stops at the north corner")
    _keys(world, KEY_D, 30)
    _keys(world, KEY_S, 30)
    assert_eq(panel.cursor_cell(), Vector2i(HouseContract.MAP_SIZE) - Vector2i.ONE, "and at the south one")

func test_held_keys_repeat_the_cursor_step() -> void:
    var world := _world()
    _inside(world, {CUSHION: 1})
    var panel := _decorate(world)
    var start := panel.cursor_cell()
    var press := InputEventKey.new()
    press.keycode = KEY_A
    press.physical_keycode = KEY_A
    press.pressed = true
    world.get_viewport().push_input(press)
    var echo := press.duplicate() as InputEventKey
    echo.echo = true
    world.get_viewport().push_input(echo)
    world.get_viewport().push_input(echo)
    assert_eq(panel.cursor_cell(), start + Vector2i(-3, 0), "an echo is another step")

func test_r_flips_the_piece_and_the_footprint_turns() -> void:
    var world := _world()
    var house := _inside(world, {TABLE: 1})
    var panel := _decorate(world)
    _move_to(world, panel, Vector2i(2, 4))
    assert_eq(house.decorate_cursor().footprint(), Rect2i(2, 4, 2, 1))
    assert_false((house.decorate_ghost().get_node("Sprite2D") as Sprite2D).flip_h)
    _key(world, KEY_R)
    assert_true(panel.is_flipped())
    assert_eq(house.decorate_cursor().footprint(), Rect2i(2, 4, 1, 2), "a flipped 2 x 1 lies 1 x 2")
    assert_true((house.decorate_ghost().get_node("Sprite2D") as Sprite2D).flip_h, "the ghost is mirrored")
    _key(world, KEY_R)
    assert_false(panel.is_flipped())
    assert_eq(house.decorate_cursor().footprint(), Rect2i(2, 4, 2, 1))

func test_a_selected_multi_cell_piece_still_outlines_the_cell_x_picks_up() -> void:
    var world := _world()
    var house := _inside(world, {TABLE: 1, TATAMI: 1})
    var panel := _decorate(world)
    assert_eq(panel.selected_item(), TATAMI)
    _move_to(world, panel, Vector2i(4, 4))
    var cursor := house.decorate_cursor()
    assert_eq(cursor.footprint(), Rect2i(4, 4, 2, 2), "the whole 2 x 2 mat is drawn")
    assert_eq(cursor.pick_up_cell(), Vector2i(4, 4), "the dashed outline sits on the cursor's own cell")
    _key(world, KEY_E)
    _key(world, KEY_R)
    assert_eq(cursor.footprint(), Rect2i(4, 4, 1, 2), "a flipped table lies 1 x 2")
    assert_eq(cursor.pick_up_cell(), panel.cursor_cell(), "flipped or not, X acts on the cursor cell")
    assert_ne(_look(house), DecorateCursor.Look.PICK_UP, "the piece is still drawn green or red")

func test_the_ghost_stands_in_the_room_and_a_mat_lies_under_it() -> void:
    var world := _world()
    var house := _inside(world, {TABLE: 1, TATAMI: 1})
    var panel := _decorate(world)
    assert_eq(panel.selected_item(), TATAMI)
    _move_to(world, panel, Vector2i(2, 2))
    var ghost := house.decorate_ghost()
    assert_eq(ghost.get_parent(), house.get_node("Entities"), "the ghost sorts with the room")
    assert_eq(ghost.position, WorldMath.footprint_ground_anchor(Rect2(2, 2, 2, 2)))
    assert_lt(ghost.modulate.a, 1.0, "translucent")
    assert_false(ghost.is_in_group("player_occluder"))
    var flat_z := (house.get_node("Entities") as Node2D).z_index + ghost.z_index
    assert_gt(flat_z, (house.get_node("FlatPieces") as Node2D).z_index, "a mat's ghost lies over the floor and the mats")
    assert_lt(flat_z, (house.get_node("Entities") as Node2D).z_index, "but under the farmer")
    _key(world, KEY_E)
    var table_ghost := house.decorate_ghost()
    assert_eq(table_ghost.z_index, 0, "a standing piece's ghost sorts among the standing pieces")
    assert_eq(house.get_node("Entities").get_children().filter(
        func(child: Node) -> bool: return child.name == &"DecorateGhost"
    ).size(), 1, "only the one ghost")

func test_a_ghost_that_does_not_fit_blushes_red() -> void:
    var world := _world()
    var house := _inside(world, {TABLE: 1})
    var panel := _decorate(world)
    _move_to(world, panel, Vector2i(0, 4))
    assert_eq(house.decorate_ghost().modulate.g, 1.0, "a fitting ghost keeps the piece's own colours")
    _move_to(world, panel, Vector2i(3, 0))
    assert_lt(house.decorate_ghost().modulate.g, 1.0, "a ghost over the futon turns red")
    assert_lt(house.decorate_ghost().modulate.a, 1.0, "and stays translucent")

func test_the_cursor_colour_follows_the_placement_rule() -> void:
    var world := _world()
    var house := _inside(
        world,
        {TABLE: 1, CUSHION: 1, TATAMI: 1},
        [_piece(SHELF, Vector2i(2, 2)), _piece(TATAMI, Vector2i(7, 5))],
    )
    var panel := _decorate(world)
    # The mat is first in the tray.
    assert_eq(panel.selected_item(), TATAMI)
    _move_to(world, panel, Vector2i(0, 4))
    assert_eq(_look(house), DecorateCursor.Look.FITS, "a mat on free floor is green")
    _move_to(world, panel, Vector2i(7, 5))
    assert_eq(_look(house), DecorateCursor.Look.BLOCKED, "a mat on a mat is red")
    _move_to(world, panel, Vector2i(2, 2))
    assert_eq(_look(house), DecorateCursor.Look.FITS, "a mat under a standing piece is fine")
    _move_to(world, panel, Vector2i(5, 4))
    assert_eq(_look(house), DecorateCursor.Look.FITS, "a mat under the farmer is fine")

    _key(world, KEY_E)
    assert_eq(panel.selected_item(), TABLE)
    _move_to(world, panel, Vector2i(0, 4))
    assert_eq(_look(house), DecorateCursor.Look.FITS, "a table on free floor is green")
    _move_to(world, panel, Vector2i(7, 5))
    assert_eq(_look(house), DecorateCursor.Look.FITS, "a table on a mat is green")
    _move_to(world, panel, Vector2i(3, 0))
    assert_eq(_look(house), DecorateCursor.Look.BLOCKED, "the futon is red")
    _move_to(world, panel, Vector2i(2, 0))
    assert_eq(_look(house), DecorateCursor.Look.BLOCKED, "half on the futon is red")
    _move_to(world, panel, Vector2i(5, 0))
    assert_eq(_look(house), DecorateCursor.Look.BLOCKED, "a door cell is red")
    _move_to(world, panel, Vector2i(7, 0))
    assert_eq(_look(house), DecorateCursor.Look.BLOCKED, "so is the other one")
    _move_to(world, panel, Vector2i(2, 2))
    assert_eq(_look(house), DecorateCursor.Look.BLOCKED, "another standing piece is red")
    _move_to(world, panel, Vector2i(1, 2))
    assert_eq(_look(house), DecorateCursor.Look.BLOCKED, "half over it is red")
    _move_to(world, panel, Vector2i(9, 3))
    assert_eq(_look(house), DecorateCursor.Look.BLOCKED, "past the east edge is red")
    _key(world, KEY_R)
    _move_to(world, panel, Vector2i(0, 7))
    assert_eq(_look(house), DecorateCursor.Look.BLOCKED, "a flipped table past the south edge is red")
    _move_to(world, panel, Vector2i(0, 6))
    assert_eq(_look(house), DecorateCursor.Look.FITS, "and green again one row up")

    _key(world, KEY_E)
    assert_eq(panel.selected_item(), CUSHION)
    _move_to(world, panel, Vector2i(5, 4))
    assert_eq(_look(house), DecorateCursor.Look.BLOCKED, "a standing piece over the farmer is red")
    _move_to(world, panel, Vector2i(6, 5))
    assert_eq(_look(house), DecorateCursor.Look.FITS, "and green beside him")

# --- placing and picking up --------------------------------------------------------------------

func test_enter_places_through_the_session_and_the_room_draws_it() -> void:
    var world := _world()
    var house := _inside(world, {TABLE: 2, CUSHION: 1})
    var panel := _decorate(world)
    assert_eq(panel.selected_item(), TABLE)
    _move_to(world, panel, Vector2i(1, 3))
    _key(world, KEY_ENTER)
    assert_eq(_layout(world), [_piece(TABLE, Vector2i(1, 3))])
    assert_eq(_bag(world), {TABLE: 1, CUSHION: 1}, "the piece left the bag")
    assert_eq(world.hud.toast_text(), "", "a success is silent")
    assert_true(world.hud.is_decorating(), "decorate mode stays open")
    assert_eq(panel.selected_item(), TABLE, "and still holds the other table")
    assert_eq(panel.tile_states()[0]["count"], "×1")
    assert_eq(panel.count_text(), "2 pieces to place")
    assert_not_null(house.get_node_or_null("Entities/Furniture0SortProxy/Furniture0"), "the room draws the table")
    assert_eq(
        (house.get_node("FurnitureCollision/FurnitureCollision0") as CollisionPolygon2D).polygon,
        WorldMath.footprint_to_polygon(Rect2(1, 3, 2, 1)),
        "and it is solid",
    )
    assert_eq(_look(house), DecorateCursor.Look.BLOCKED, "the same spot is taken now")

    # Space is the farming key and never places.
    _key(world, KEY_SPACE)
    assert_eq(_layout(world).size(), 1)

    # The last of a kind leaves the tray and the selection moves on.
    _move_to(world, panel, Vector2i(1, 5))
    _key(world, KEY_ENTER)
    assert_eq(_layout(world).size(), 2)
    assert_eq(_bag(world), {CUSHION: 1})
    assert_eq(panel.pieces(), [CUSHION] as Array[StringName])
    assert_eq(panel.selected_item(), CUSHION, "the selection moved to the neighbour")
    assert_eq(panel.count_text(), "1 piece to place")

func test_a_flipped_piece_is_placed_flipped() -> void:
    var world := _world()
    var house := _inside(world, {SCREEN: 1})
    var panel := _decorate(world)
    _move_to(world, panel, Vector2i(7, 2))
    _key(world, KEY_R)
    _key(world, KEY_ENTER)
    assert_eq(_layout(world), [_piece(SCREEN, Vector2i(7, 2), true)])
    var placed := house.get_node("Entities/Furniture0SortProxy/Furniture0/Sprite2D") as Sprite2D
    assert_true(placed.flip_h)
    assert_eq(panel.selected_item(), &"", "nothing left to place")

func test_a_refused_placement_toasts_and_changes_nothing() -> void:
    var world := _world()
    _inside(world, {TABLE: 1, CUSHION: 1}, [_piece(SHELF, Vector2i(2, 2))])
    var panel := _decorate(world)
    var before := world._session.snapshot()
    _move_to(world, panel, Vector2i(2, 2))
    _key(world, KEY_ENTER)
    assert_eq(world.hud.toast_text(), "That won't fit there.")
    assert_eq(world._session.snapshot()["furniture"], before["furniture"])
    assert_eq(_bag(world), before["bag"])
    assert_true(world.hud.is_decorating(), "and the mode stays open")
    # Over the farmer: a standing piece is refused with the farmer's cells passed in.
    _key(world, KEY_E)
    _move_to(world, panel, Vector2i(5, 4))
    world.hud.show_feedback(GameRules.CommandCode.FURNITURE_PLACED)
    assert_eq(world.hud.toast_text(), "")
    _key(world, KEY_ENTER)
    assert_eq(world.hud.toast_text(), "That won't fit there.", "he is standing there")
    assert_eq(_layout(world).size(), 1)

func test_x_picks_up_the_standing_piece_first_then_the_mat() -> void:
    var world := _world()
    var house := _inside(
        world, {}, [_piece(TATAMI, Vector2i(2, 2)), _piece(TABLE, Vector2i(2, 2)), _piece(CUSHION, Vector2i(6, 6))]
    )
    var panel := _decorate(world)
    _move_to(world, panel, Vector2i(2, 2))
    _key(world, KEY_X)
    assert_eq(_layout(world), [_piece(TATAMI, Vector2i(2, 2)), _piece(CUSHION, Vector2i(6, 6))])
    assert_eq(_bag(world), {TABLE: 1}, "the table came back to the bag")
    assert_eq(panel.selected_item(), TABLE, "and to the tray")
    assert_null(house.get_node_or_null("Entities/Furniture1SortProxy"), "the room redrew")
    _key(world, KEY_X)
    assert_eq(_layout(world), [_piece(CUSHION, Vector2i(6, 6))], "then the mat under it")
    assert_eq(_bag(world), {TABLE: 1, TATAMI: 1})
    assert_eq(panel.count_text(), "2 pieces to place")
    assert_eq(world.hud.toast_text(), "")

func test_x_on_bare_floor_toasts() -> void:
    var world := _world()
    _inside(world, {TABLE: 1})
    _decorate(world)
    _key(world, KEY_X)
    assert_eq(world.hud.toast_text(), "There is nothing to pick up there.")

func test_a_full_bag_refuses_the_pick_up_and_keeps_the_piece() -> void:
    var world := _world()
    var full := {}
    var kinds := ItemRules.ids().filter(func(id: StringName) -> bool: return not ItemRules.is_furniture(id))
    for id in kinds:
        full[id] = ItemRules.STACK_SIZE
    full[kinds[0]] = ItemRules.STACK_SIZE * (ItemRules.BAG_STACKS - kinds.size() + 1)
    assert_eq(ItemRules.stacks_used(full), ItemRules.BAG_STACKS, "forty stacks")
    _inside(world, full, [_piece(CUSHION, Vector2i(3, 3))])
    var panel := _decorate(world)
    _move_to(world, panel, Vector2i(3, 3))
    _key(world, KEY_X)
    assert_eq(
        world.hud.toast_text(),
        "Bag full. Close decorate mode, then send items home with I.",
        "I is swallowed while decorating, so the hint names the way out first",
    )
    assert_eq(_layout(world), [_piece(CUSHION, Vector2i(3, 3))], "the piece stays on the floor")
    assert_eq(_bag(world), full)

# --- the HUD pill ---------------------------------------------------------------------------

func test_the_decorate_key_pill_shows_only_in_the_house() -> void:
    var world := _world()
    var pill := world.hud.get_node("HudRoot/Chrome/Keys/Decorate") as Control
    assert_false(pill.visible, "not on the farm")
    var keycap := pill.find_child("Key", true, false) as Label
    assert_eq(keycap.text, "F")
    _inside(world, {})
    assert_true(pill.visible, "in the house")
    var caption_texts := pill.get_node("Row").get_children().filter(
        func(child: Node) -> bool: return child is Label
    ).map(func(label: Label) -> String: return label.text)
    assert_eq(caption_texts, ["Decorate"])
    var keys := world.hud.get_node("HudRoot/Chrome/Keys") as Control
    assert_eq(
        keys.get_children().filter(func(child: Control) -> bool: return child.visible).map(
            func(child: Control) -> String: return String(child.name)
        ),
        ["Bag", "Almanac", "Calendar", "Kumo Mart", "Decorate", "Phone"],
    )
    world._session.use_door(HouseContract.DOOR_CELL)
    world.load_map(GameMap.Arrival.DOOR)
    assert_false(pill.visible, "gone again outside")
