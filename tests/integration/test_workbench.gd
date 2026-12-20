extends GutTest
## HPA-1274: the workbench screen and the Bag app's warehouse upgrade card,
## rendered from real session snapshots.

const WORKBENCH_SCENE := "res://scenes/ui/workbench_panel.tscn"
const BAG_SCENE := "res://scenes/ui/bag_panel.tscn"
const LOCALES := ["en", "zh_TW", "ja"]

func after_each() -> void:
    TranslationServer.set_locale("en")

func _spawn(scene: String) -> Control:
    var panel := (load(scene) as PackedScene).instantiate() as Control
    add_child_autofree(panel)
    return panel

func _settle() -> void:
    await get_tree().process_frame
    await get_tree().process_frame

func _snapshot(fields: Dictionary) -> Dictionary:
    var session := GameSession.new()
    var state := session.state()
    for key in fields:
        state[key] = fields[key]
    assert_eq(SessionStateValidator.state_error(state), "")
    assert_true(session.restore_state(state))
    return session.snapshot()

func _press(action: StringName) -> void:
    var press := InputEventAction.new()
    press.action = action
    press.pressed = true
    get_viewport().push_input(press)
    var release := InputEventAction.new()
    release.action = action
    release.pressed = false
    get_viewport().push_input(release)
    await get_tree().process_frame

func _press_key(keycode: Key) -> void:
    for pressed in [true, false]:
        var event := InputEventKey.new()
        event.keycode = keycode
        event.physical_keycode = keycode
        event.pressed = pressed
        get_viewport().push_input(event)
    await get_tree().process_frame

func test_rows_show_needs_held_counts_and_what_each_recipe_does() -> void:
    var panel := _spawn(WORKBENCH_SCENE) as WorkbenchPanel
    panel.open_panel(_snapshot({
        "bag": {&"bamboo": 2, &"wood": 12, &"iron_ore": 1, &"stone": 4},
        "warehouse": {&"bamboo": 1, &"wood": 8, &"stone": 8},
        "money": 45000,
    }))
    await _settle()
    assert_eq(panel.recipes().size(), 14, "six old rows plus the eight furniture recipes")
    assert_eq(panel.money_text(), "¥45,000")
    assert_eq(panel.row_state(&"bamboo_basket"), {
        "name": "Bamboo basket",
        "kind": "Goods",
        "chips": ["3 / 4"],
        "chips_shown": true,
        "sub": "Need 1 more bamboo",
        "time": "30 min",
        "dimmed": false,
        "stepper": true,
    })
    assert_false(panel.action_enabled(), "the selected row stays readable; its Craft pill greys out")
    var charcoal := panel.row_state(&"charcoal")
    assert_eq(charcoal["chips"], ["20 / 3"], "bag and warehouse wood count together")
    assert_eq(charcoal["sub"], "Sells for %s" % MoneyText.yen(ItemRules.sale_value(&"charcoal")))
    assert_false(charcoal["dimmed"])
    assert_false(charcoal["stepper"], "only the selected row shows its stepper")
    var axe := panel.row_state(&"sharp_axe")
    assert_eq(axe["kind"], "Tool")
    assert_eq(axe["chips"], ["1 / 3", "20 / 2"])
    assert_eq(axe["sub"], "Chop 2 → 1 stamina")
    assert_eq(axe["time"], "60 min")
    assert_true(axe["dimmed"])
    assert_eq(panel.row_state(&"sturdy_pickaxe")["sub"], "Mine 2 → 1 stamina")
    var shelves := panel.row_state(&"warehouse_shelves")
    assert_eq(shelves["kind"], "Upgrade")
    assert_eq(shelves["chips"], ["20 / 20", "12 / 15", "¥20,000"])
    assert_eq(shelves["sub"], "Warehouse 100 → 150 stacks")
    assert_eq(shelves["time"], "120 min")
    assert_true(shelves["dimmed"], "three stone short")

func test_keys_pick_a_recipe_and_amount_and_enter_crafts() -> void:
    var panel := _spawn(WORKBENCH_SCENE) as WorkbenchPanel
    panel.open_panel(_snapshot({
        "bag": {&"wood": 10, &"iron_ore": 3},
        "owned_tools": [&"sturdy_pickaxe"],
    }))
    await _settle()
    watch_signals(panel)
    assert_eq(panel.selected_recipe(), &"bamboo_basket")
    await _press("move_down")
    assert_eq(panel.selected_recipe(), &"charcoal")
    assert_eq(panel.selected_action_text(), "Craft 1 · 30 min")
    await _press("move_right")
    await _press("move_right")
    assert_eq(panel.selected_quantity(), 3, "ten wood make three charcoal")
    assert_eq(panel.row_state(&"charcoal")["time"], "90 min")
    await _press("move_left")
    assert_eq(panel.selected_quantity(), 2)
    await _press("panel_max")
    assert_eq(panel.selected_quantity(), 3)
    assert_eq(panel.selected_action_text(), "Craft 3 · 90 min")
    assert_true(panel.action_enabled())

    await _press_key(KEY_SPACE)
    assert_signal_not_emitted(panel, "craft_requested", "Space never crafts")
    await _press_key(KEY_ENTER)
    assert_signal_emitted_with_parameters(panel, "craft_requested", [&"charcoal", 3])

    # Tools make one at a time; an owned one says so and is dimmed.
    await _press("move_down")
    assert_eq(panel.selected_recipe(), &"clay_pot")
    await _press("move_down")
    await _press("panel_max")
    assert_eq(panel.selected_recipe(), &"sharp_axe")
    assert_eq(panel.selected_quantity(), 1)
    assert_eq(panel.selected_action_text(), "Craft 1 · 60 min")
    await _press("move_down")
    assert_eq(panel.row_state(&"sturdy_pickaxe")["sub"], "Owned")
    assert_eq(panel.row_state(&"sturdy_pickaxe")["chips"], [], "an owned tool needs nothing")
    assert_false(
        panel.row_state(&"sturdy_pickaxe")["chips_shown"],
        "its empty chip box hides, so Owned sits flush under the name",
    )
    assert_false(panel.action_enabled())
    await _press("move_down")
    assert_true(panel.row_state(&"sturdy_pickaxe")["dimmed"], "an owned tool dims once unselected")
    assert_eq(panel.selected_recipe(), &"warehouse_shelves")
    await _press("move_down")
    assert_eq(panel.selected_recipe(), &"tatami_mat", "the furniture rows follow the upgrade")
    panel.select_recipe(&"clay_brazier")
    await _press("move_down")
    assert_eq(panel.selected_recipe(), &"bamboo_basket", "the list wraps")
    await _press("move_up")
    assert_eq(panel.selected_recipe(), &"clay_brazier", "and wraps back to the last row")

func test_six_rows_show_and_the_list_scrolls_to_keep_the_selected_row_in_view() -> void:
    var panel := _spawn(WORKBENCH_SCENE) as WorkbenchPanel
    panel.open_panel(_snapshot({}))
    await _settle()
    await _settle()
    var scroll := panel.find_child("Scroll", true, false) as ScrollContainer
    assert_not_null(scroll)
    var view := scroll.get_global_rect()
    assert_eq(panel.recipes().size(), 14)
    assert_eq(
        scroll.custom_minimum_size.y,
        float(
            WorkbenchPanel.VISIBLE_ROWS * WorkbenchPanel.ROW_HEIGHT
            + (WorkbenchPanel.VISIBLE_ROWS - 1) * WorkbenchPanel.ROW_GAP
        ),
        "six rows fit the viewport",
    )
    assert_eq(scroll.scroll_vertical, 0)
    assert_true(view.encloses(_row(panel, &"bamboo_basket").get_global_rect()), "the first row shows")
    assert_false(view.encloses(_row(panel, &"clay_brazier").get_global_rect()), "the last is below the fold")
    # The bar shows that more recipes lie below, and leaves the rows a gutter.
    var bar := scroll.get_v_scroll_bar()
    assert_eq(scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_ALWAYS)
    assert_true(bar.is_visible_in_tree(), "the scroll bar shows")
    assert_gt(bar.max_value, bar.page, "and has more to scroll to")
    assert_lt(
        _row(panel, &"bamboo_basket").get_global_rect().end.x, bar.get_global_rect().position.x,
        "the rows stop short of the bar",
    )

    panel.select_recipe(&"clay_brazier")
    await _settle()
    await _settle()
    assert_gt(scroll.scroll_vertical, 0, "the list scrolled")
    assert_true(view.encloses(_row(panel, &"clay_brazier").get_global_rect()), "to the furniture rows")
    assert_false(view.encloses(_row(panel, &"bamboo_basket").get_global_rect()))

    # Walking back up to the first row brings it back into view.
    panel.select_recipe(&"bamboo_basket")
    await _settle()
    await _settle()
    assert_eq(scroll.scroll_vertical, 0)
    assert_true(view.encloses(_row(panel, &"bamboo_basket").get_global_rect()))

    # A middle furniture row is in view after each step down the list.
    for recipe_id in panel.recipes():
        panel.select_recipe(recipe_id)
        await _settle()
        await _settle()
        assert_true(view.encloses(_row(panel, recipe_id).get_global_rect()), "%s is in view" % recipe_id)

func _row(panel: WorkbenchPanel, recipe_id: StringName) -> Control:
    return panel.find_child("Row_%s" % recipe_id, true, false) as Control

func test_the_late_clock_caps_how_many_goods_fit_before_the_cutoff() -> void:
    var panel := _spawn(WORKBENCH_SCENE) as WorkbenchPanel
    panel.open_panel(_snapshot({
        "bag": {&"clay": 30},
        "time_minutes": GameRules.ACTION_CUTOFF_MINUTES - 70,
    }))
    await _settle()
    panel.select_recipe(&"clay_pot")
    await _press("panel_max")
    assert_eq(panel.selected_quantity(), 2, "70 minutes left fit two 30-minute pots")
    assert_eq(
        panel.clock_text(), "20:50", "the card shows the clock the HUD hides under a modal"
    )

func test_a_full_size_warehouse_reads_as_done() -> void:
    var panel := _spawn(WORKBENCH_SCENE) as WorkbenchPanel
    panel.open_panel(_snapshot({"warehouse_level": 3}))
    await _settle()
    var shelves := panel.row_state(&"warehouse_shelves")
    assert_eq(shelves["sub"], "Warehouse 300 stacks")
    assert_true(shelves["dimmed"])

func test_workbench_copy_is_translated() -> void:
    var panel := _spawn(WORKBENCH_SCENE) as WorkbenchPanel
    panel.open_panel(_snapshot({"bag": {&"bamboo": 1}}))
    await _settle()
    for locale in LOCALES:
        TranslationServer.set_locale(locale)
        panel.present(_snapshot({"bag": {&"bamboo": 1}}))
        await _settle()
        var basket := panel.row_state(&"bamboo_basket")
        if locale == "en":
            assert_eq(basket["sub"], "Need 3 more bamboo")
            continue
        assert_ne(tr(basket["name"]), "Bamboo basket", "%s name" % locale)
        assert_false(basket["sub"].begins_with("Need"), "%s need line" % locale)
        assert_false(panel.selected_action_text().begins_with("Craft"), "%s action" % locale)

func test_warehouse_tab_meter_and_upgrade_card_follow_the_shelf_level() -> void:
    var bag := _spawn(BAG_SCENE) as BagPanel
    bag.open_panel(_snapshot({
        "bag": {&"wood": 20, &"stone": 12},
        "money": 25000,
    }))
    await _settle()
    assert_eq(bag.upgrade_card_state(), {}, "the Bag tab has no upgrade card")
    bag.select_tab(BagPanel.Tab.WAREHOUSE)
    await _settle()
    assert_eq(bag.meter_text(), "0 / 100")
    assert_eq(bag.upgrade_card_state(), {
        "caption": "NEXT SIZE · BUILD AT THE WORKBENCH",
        "title": "Warehouse 100 → 150 stacks",
        "chips": ["20 / 20", "12 / 15", "¥20,000"],
    })

    bag.present(_snapshot({"warehouse_level": 1, "warehouse": {&"stone": 5}}))
    await _settle()
    assert_eq(bag.meter_text(), "1 / 150")
    assert_eq(bag.upgrade_card_state()["title"], "Warehouse 150 → 200 stacks")
    assert_eq(bag.upgrade_card_state()["chips"], ["0 / 30", "5 / 25", "¥40,000"])

    bag.present(_snapshot({"warehouse_level": 3}))
    await _settle()
    assert_eq(bag.meter_text(), "0 / 300")
    assert_eq(bag.upgrade_card_state(), {
        "caption": "FULL SIZE",
        "title": "Warehouse 300 stacks",
        "chips": [],
    })
