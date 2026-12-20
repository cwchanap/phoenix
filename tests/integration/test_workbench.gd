extends GutTest
## HPA-1274: the workbench screen and the Bag app's warehouse upgrade card,
## rendered from real session snapshots.

const WORKBENCH_SCENE := "res://scenes/ui/workbench_panel.tscn"
const BAG_SCENE := "res://scenes/ui/bag_panel.tscn"
const LOCALES := ["en", "zh_TW", "ja"]

func after_each() -> void:
    TranslationServer.set_locale("en")

func _spawn(scene: String) -> Control:
    get_window().size = UiSettings.WINDOW_SIZE
    var panel := (load(scene) as PackedScene).instantiate() as Control
    add_child_autofree(panel)
    return panel

func _settle() -> void:
    await get_tree().process_frame
    await get_tree().process_frame

func _text_fit_error(label: Label) -> String:
    if label == null:
        return "missing label"
    if not label.is_visible_in_tree():
        return "label is hidden"
    var rendered := label.atr(label.text)
    if label.uppercase:
        rendered = rendered.to_upper()
    var rendered_chars := rendered.length()
    var visible_chars := label.get_visible_characters()
    if visible_chars >= 0 and visible_chars < rendered_chars:
        return "visible_characters %d hides %d of %d characters" % [
            visible_chars, rendered_chars - visible_chars, rendered_chars,
        ]
    if label.visible_ratio < 1.0 - 0.0001:
        return "visible_ratio %.3f hides characters" % label.visible_ratio
    if label.get_lines_skipped() > 0:
        return "lines_skipped %d hides lines" % label.get_lines_skipped()
    var box := label.get_theme_stylebox("normal")
    var insets := box.get_minimum_size() if box != null else Vector2.ZERO
    var available := Vector2(
        label.size.x - insets.x,
        label.size.y - insets.y,
    )
    if available.x <= 0.0 or available.y <= 0.0:
        return "label has no text area (%s inside %s)" % [available, label.size]
    var font := label.get_theme_font("font")
    if font == null:
        return "missing font"
    var paragraph := TextParagraph.new()
    paragraph.width = (
        available.x if label.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
    )
    paragraph.alignment = label.horizontal_alignment
    paragraph.line_spacing = float(label.get_theme_constant("line_spacing"))
    match label.autowrap_mode:
        TextServer.AUTOWRAP_ARBITRARY:
            paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_GRAPHEME_BOUND
        TextServer.AUTOWRAP_WORD:
            paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND
        TextServer.AUTOWRAP_WORD_SMART:
            paragraph.break_flags = (
                TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
            )
        _:
            paragraph.break_flags = TextServer.BREAK_MANDATORY
    paragraph.add_string(rendered, font, label.get_theme_font_size("font_size"))
    var lines := paragraph.get_line_count()
    for index in lines:
        var line_width := paragraph.get_line_size(index).x
        if line_width > available.x + 1.0:
            return "line %d of \"%s\" needs %.1fpx width, label has %.1fpx" % [
                index, rendered, line_width, available.x,
            ]
    var needed := paragraph.get_size()
    if needed.x > available.x + 1.0:
        return "text \"%s\" needs %.1fpx width, label has %.1fpx" % [
            rendered, needed.x, available.x,
        ]
    if needed.y > available.y + 1.0:
        return "text \"%s\" needs %.1fpx height, label has %.1fpx" % [
            rendered, needed.y, available.y,
        ]
    if label.get_line_count() != lines:
        return "label shapes %d lines but wrapped text needs %d" % [
            label.get_line_count(), lines,
        ]
    if label.get_max_lines_visible() >= 0 and lines > label.get_max_lines_visible():
        return "max_lines_visible %d hides %d of %d lines" % [
            label.get_max_lines_visible(), lines - label.get_max_lines_visible(), lines,
        ]
    if label.get_visible_line_count() < lines:
        return "only %d of %d lines visible" % [label.get_visible_line_count(), lines]
    return ""

func _assert_text_fits_label(label: Label, context: String) -> void:
    var error := _text_fit_error(label)
    assert_eq(error, "", "%s: %s" % [context, error])

func test_text_fit_helper_rejects_truncation_and_translated_overflow() -> void:
    TranslationServer.set_locale("en")
    var label := UiStyle.label("¥1,000,000", 28, UiStyle.INK, 900)
    add_child_autofree(label)
    label.size = Vector2(400, 80)
    await get_tree().process_frame
    await get_tree().process_frame
    assert_eq(_text_fit_error(label), "", "a fitting ¥1,000,000 label passes")
    label.visible_characters = 2
    await get_tree().process_frame
    assert_ne(_text_fit_error(label), "", "visible_characters=2 is rejected")
    label.visible_characters = -1
    await get_tree().process_frame
    label.autowrap_mode = TextServer.AUTOWRAP_WORD
    label.clip_text = true
    label.text = "Supercalifragilisticexpialidocious"
    label.size = Vector2(40, 40)
    await get_tree().process_frame
    assert_ne(_text_fit_error(label), "", "a clipped unbreakable wrapped line is rejected")
    label.clip_text = false
    await get_tree().process_frame
    assert_ne(_text_fit_error(label), "", "an overflowing wrapped line is rejected")
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.text = "Ship 300 · ¥1,050,000"
    label.size = Vector2(180, 160)
    await get_tree().process_frame
    assert_eq(_text_fit_error(label), "", "wrapped text that fits passes")
    TranslationServer.set_locale("ja")
    label.autowrap_mode = TextServer.AUTOWRAP_OFF
    label.clip_text = true
    label.text = "Bag"
    await get_tree().process_frame
    var font := label.get_theme_font("font")
    var font_size := label.get_theme_font_size("font_size")
    var source_width := font.get_string_size(
        "Bag", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
    ).x
    var translated_width := font.get_string_size(
        label.atr("Bag"), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
    ).x
    assert_gt(translated_width, source_width + 2.0, "ja translation is wider than the source")
    label.size = Vector2(source_width + 4.0, 80)
    await get_tree().process_frame
    assert_ne(_text_fit_error(label), "", "the wider translated text is measured")
    label.size = Vector2(translated_width + 4.0, 80)
    await get_tree().process_frame
    assert_eq(_text_fit_error(label), "", "the translated text fits when wide enough")
    # A 90px label with 30px side margins has only 30px of inner width:
    # 89px text fits the outer box but must fail against the content box.
    TranslationServer.set_locale("en")
    label.add_theme_font_size_override("font_size", 14)
    label.text = "¥1,000,000."
    var box := StyleBoxFlat.new()
    box.content_margin_left = 30.0
    box.content_margin_right = 30.0
    label.add_theme_stylebox_override("normal", box)
    label.autowrap_mode = TextServer.AUTOWRAP_WORD
    label.clip_text = true
    label.size = Vector2(90, 60)
    await get_tree().process_frame
    var outer_font := label.get_theme_font("font")
    assert_almost_eq(
        outer_font.get_string_size("¥1,000,000.", 0, -1, 14).x, 89.0, 0.5,
        "the probe text measures 89px",
    )
    assert_ne(
        _text_fit_error(label), "",
        "a stylebox content margin of 30px shrinks the text area to 30px",
    )
    TranslationServer.set_locale("en")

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

    # HPA-955: a ¥1,000,000 header, Sells for and the ¥80,000 shelves chip
    # fit their card and the 1080p viewport in every language.
    var viewport := Rect2(Vector2.ZERO, Vector2(UiSettings.WINDOW_SIZE))
    for locale in LOCALES:
        TranslationServer.set_locale(locale)
        panel.open_panel(_snapshot({
            "bag": {&"wood": 10, &"stone": 4, &"clay": 4},
            "warehouse": {&"wood": 10, &"stone": 10},
            "money": 1000000,
            "warehouse_level": 2,
        }))
        await _settle()
        var where := "%s ¥1,000,000 workbench" % locale
        assert_eq(panel.money_text(), "¥1,000,000", "%s: header money" % locale)
        var card := panel.find_child("Card", true, false) as Control
        assert_not_null(card, "%s: workbench card exists" % locale)
        if card == null:
            continue
        assert_true(viewport.encloses(card.get_global_rect()), "%s: card fits viewport" % locale)
        var money_chip := panel.find_child("Money", true, false) as Control
        assert_not_null(money_chip, "%s: header money chip exists" % locale)
        if money_chip != null:
            var money_value := money_chip.find_child("Value", true, false) as Label
            assert_not_null(money_value)
            if money_value != null:
                _assert_text_fits_label(money_value, "%s workbench header money" % locale)
                assert_true(
                    money_chip.get_global_rect().grow(0.5).encloses(money_value.get_global_rect()),
                    "%s: header money fits its pill" % locale,
                )
        panel.select_recipe(&"charcoal")
        await _settle()
        await _settle()
        var sells_for := tr("Sells for %s") % MoneyText.yen(ItemRules.sale_value(&"charcoal"))
        assert_eq(panel.row_state(&"charcoal")["sub"], sells_for, "%s: Sells for line" % locale)
        var charcoal_row := panel.find_child("Row_charcoal", true, false) as Control
        assert_not_null(charcoal_row, "%s: charcoal row exists" % locale)
        if charcoal_row != null:
            var sub := charcoal_row.find_child("Sub", true, false) as Label
            assert_not_null(sub)
            if sub != null:
                _assert_text_fits_label(sub, "%s charcoal Sells for" % locale)
                assert_true(
                    charcoal_row.get_global_rect().grow(0.5).encloses(sub.get_global_rect()),
                    "%s: Sells for fits its row" % locale,
                )
            assert_true(
                card.get_global_rect().grow(0.5).encloses(charcoal_row.get_global_rect()),
                "%s: charcoal row fits the card" % locale,
            )
        panel.select_recipe(&"warehouse_shelves")
        await _settle()
        await _settle()
        var shelves_large := panel.row_state(&"warehouse_shelves")
        assert_true(shelves_large["chips"].has("¥80,000"), "%s: the shelves chip names ¥80,000" % locale)
        var shelves_row := panel.find_child("Row_warehouse_shelves", true, false) as Control
        assert_not_null(shelves_row, "%s: shelves row exists" % locale)
        if shelves_row == null:
            continue
        var cash_label: Label = null
        for node in shelves_row.find_children("*", "Label", true, false) as Array[Label]:
            if node.text == "¥80,000" and node.is_visible_in_tree():
                cash_label = node
        assert_not_null(cash_label, "%s: shelves cash chip renders" % locale)
        if cash_label != null:
            var cash_chip := cash_label.get_parent().get_parent() as Control
            assert_not_null(cash_chip, "%s: shelves cash chip wraps its label" % locale)
            _assert_text_fits_label(cash_label, "%s shelves ¥80,000" % locale)
            if cash_chip != null:
                assert_true(
                    cash_chip.get_global_rect().grow(0.5).encloses(cash_label.get_global_rect()),
                    "%s: shelves cost fits its chip" % locale,
                )
                assert_true(
                    shelves_row.get_global_rect().grow(0.5).encloses(cash_chip.get_global_rect()),
                    "%s: shelves cost chip fits its row" % locale,
                )
            assert_true(
                card.get_global_rect().grow(0.5).encloses(shelves_row.get_global_rect()),
                "%s: shelves row fits the card" % locale,
            )
    TranslationServer.set_locale("en")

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

    # HPA-955: the level-2 upgrade card's ¥80,000 cost chip fits the phone.
    for locale in LOCALES:
        TranslationServer.set_locale(locale)
        bag.select_tab(BagPanel.Tab.WAREHOUSE)
        bag.present(_snapshot({
            "bag": {&"wood": 40},
            "warehouse": {&"stone": 30},
            "money": 1000000,
            "warehouse_level": 2,
        }))
        await _settle()
        await _settle()
        var where := "%s ¥1,000,000 upgrade card" % locale
        assert_eq(
            bag.upgrade_card_state()["chips"], ["40 / 45", "30 / 35", "¥80,000"], where,
        )
        var card := bag.find_child("Upgrade", true, false) as Control
        assert_not_null(card, "%s: upgrade card exists" % locale)
        if card == null:
            continue
        var screen := (
            (bag.find_child("PhoneFrame", true, false) as Control).get_node("Screen") as Control
        )
        assert_true(
            screen.get_global_rect().grow(0.5).encloses(card.get_global_rect()),
            "%s: upgrade card fits the phone" % locale,
        )
        var cash_label: Label = null
        for node in card.find_children("*", "Label", true, false) as Array[Label]:
            if node.text == "¥80,000" and node.is_visible_in_tree():
                cash_label = node
        assert_not_null(cash_label, "%s: the ¥80,000 chip renders" % locale)
        if cash_label != null:
            var cash_chip := cash_label.get_parent().get_parent() as Control
            assert_not_null(cash_chip)
            _assert_text_fits_label(cash_label, "%s upgrade ¥80,000" % locale)
            if cash_chip != null:
                assert_true(
                    cash_chip.get_global_rect().grow(0.5).encloses(cash_label.get_global_rect()),
                    "%s: upgrade cost fits its chip" % locale,
                )
                assert_true(
                    card.get_global_rect().grow(0.5).encloses(cash_chip.get_global_rect()),
                    "%s: upgrade chip fits its card" % locale,
                )
        for node in card.find_children("*", "Label", true, false) as Array[Label]:
            if node.is_visible_in_tree() and node.text != "":
                _assert_text_fits_label(node, "%s upgrade card %s" % [locale, node.name])
        assert_true(
            screen.get_global_rect().grow(0.5).encloses(card.get_global_rect()),
            "%s: upgrade card stays inside the phone" % locale,
        )
    TranslationServer.set_locale("en")
