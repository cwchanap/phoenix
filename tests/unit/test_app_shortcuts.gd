extends GutTest
## HPA-1113: one shortcut table for the HUD and the phone, one tile builder,
## and the `toggle_controls` physical `/` binding.

func _find_one(parent: Node, child_name: String) -> Node:
    var matches := parent.find_children(child_name, "", true, false)
    assert_eq(matches.size(), 1, "%s has one %s" % [parent.name, child_name])
    return matches[0] if matches.size() == 1 else null

func _only_label(node: Node) -> Label:
    var labels := node.find_children("*", "Label", true, false)
    assert_eq(labels.size(), 1, "%s draws one label" % node.name)
    return labels[0] as Label if labels.size() == 1 else null

func _ids(entries: Array[Dictionary]) -> Array:
    var result: Array = []
    for entry in entries:
        result.append(entry["id"])
    return result

func test_table_order_keys_actions_hues_and_flags_match_the_spec() -> void:
    var expected := [
        {
            "id": &"bag", "caption": "Bag", "key": "I", "action": &"toggle_bag",
            "icon": "res://assets/ui/icons/bag.png", "hue": Color("c2570a"),
            "hud": true, "phone": true, "house_only": false,
        },
        {
            "id": &"almanac", "caption": "Almanac", "key": "B", "action": &"toggle_almanac",
            "icon": "res://assets/ui/icons/almanac.png", "hue": UiStyle.LEAF_DEEP,
            "hud": true, "phone": true, "house_only": false,
        },
        {
            "id": &"calendar", "caption": "Calendar", "key": "C", "action": &"toggle_calendar",
            "icon": "res://assets/ui/icons/calendar.png", "hue": UiStyle.ACCENT,
            "hud": true, "phone": true, "house_only": false,
        },
        {
            "id": &"kumo_mart", "caption": "Kumo Mart", "key": "K", "action": &"toggle_kumo_mart",
            "icon": "res://assets/ui/icons/kumo-mart.png", "hue": UiStyle.KUMO_INK,
            "hud": true, "phone": true, "house_only": false,
        },
        {
            "id": &"messages", "caption": "Messages", "key": "J", "action": &"toggle_messages",
            "icon": "res://assets/ui/icons/dialogue.png", "hue": UiStyle.VIOLET_DEEP,
            "hud": true, "phone": true, "house_only": false,
        },
        {
            "id": &"controls", "caption": "Controls", "key": "?", "action": &"toggle_controls",
            "icon": "res://assets/ui/icons/controls.png", "hue": Color("4a4566"),
            "hud": false, "phone": false, "house_only": false,
        },
        {
            "id": &"settings", "caption": "Settings", "key": "O", "action": &"open_settings",
            "icon": "res://assets/ui/icons/settings.png", "hue": Color("4a4566"),
            "hud": false, "phone": true, "house_only": false,
        },
        {
            "id": &"decorate", "caption": "Decorate", "key": "F", "action": &"toggle_decorate",
            "icon": "res://assets/ui/icons/folding-screen.png",
            "hud": true, "phone": false, "house_only": true,
        },
        {
            "id": &"phone", "caption": "Phone", "key": "Esc", "action": &"ui_cancel",
            "icon": "res://assets/ui/icons/phone.png",
            "hud": true, "phone": false, "house_only": false,
        },
    ]
    assert_eq(AppShortcuts.APPS.size(), expected.size(), "table row count")
    for index in expected.size():
        var entry: Dictionary = AppShortcuts.APPS[index]
        var want: Dictionary = expected[index]
        for field in ["id", "caption", "key", "action", "icon", "hue", "hud", "phone", "house_only"]:
            assert_true(entry.has(field), "entry %d has %s" % [index, field])
        for field in ["id", "caption", "key", "action", "hud", "phone", "house_only"]:
            assert_eq(entry.get(field), want[field], "entry %d field %s" % [index, field])
        var texture := entry.get("icon") as Texture2D
        assert_not_null(texture, "entry %d icon is a texture" % index)
        assert_eq(texture.resource_path, want["icon"], "entry %d icon path" % index)
        if want.has("hue"):
            assert_eq(entry.get("hue"), want["hue"], "entry %d hue" % index)
    assert_eq((AppShortcuts.PHONE_ICON as Texture2D).resource_path, "res://assets/ui/icons/phone.png")

func test_every_shortcut_action_exists_in_the_input_map() -> void:
    for entry in AppShortcuts.APPS:
        assert_true(
            InputMap.has_action(entry["action"]),
            "%s action %s exists in InputMap" % [entry["id"], entry["action"]],
        )

func test_hud_entries_lists_the_hud_shortcuts_in_table_order() -> void:
    assert_eq(
        _ids(AppShortcuts.hud_entries()),
        [&"bag", &"almanac", &"calendar", &"kumo_mart", &"messages", &"decorate", &"phone"],
    )

func test_phone_entries_lists_the_3x2_grid_in_order() -> void:
    assert_eq(
        _ids(AppShortcuts.phone_entries()),
        [&"bag", &"almanac", &"calendar", &"kumo_mart", &"messages", &"settings"],
    )

func test_global_toggle_entries_are_only_the_apps_on_both_surfaces() -> void:
    assert_eq(
        _ids(AppShortcuts.global_toggle_entries()),
        [&"bag", &"almanac", &"calendar", &"kumo_mart", &"messages"],
    )

func test_tile_is_a_focusless_button_named_after_its_caption_with_a_tooltip() -> void:
    var expected_names := [
        "BagShortcut", "AlmanacShortcut", "CalendarShortcut", "KumoMartShortcut",
        "MessagesShortcut", "ControlsShortcut", "SettingsShortcut", "DecorateShortcut",
        "PhoneShortcut",
    ]
    for index in AppShortcuts.APPS.size():
        var entry: Dictionary = AppShortcuts.APPS[index]
        var tile: Button = AppShortcuts.tile(entry, 96, UiStyle.CREAM, false)
        add_child_autoqfree(tile)
        assert_eq(tile.name, expected_names[index], "tile name for %s" % entry["id"])
        assert_eq(tile.focus_mode, Control.FOCUS_NONE, "tile never takes focus")
        assert_eq(tile.tooltip_text, entry["caption"], "tile tooltip is its caption")
        var surface := tile.get_node_or_null("Surface") as Panel
        assert_not_null(surface, "tile holds its rounded Surface")
        if surface != null:
            var box := surface.get_theme_stylebox("panel") as StyleBoxFlat
            assert_not_null(box)
            if box != null:
                assert_eq(box.bg_color, UiStyle.CREAM, "surface uses the requested fill")
                assert_gt(box.corner_radius_top_left, 0, "surface is rounded")

func test_tile_badge_is_a_badge_keycap_at_the_top_right_or_bottom_right() -> void:
    for entry in AppShortcuts.APPS:
        for badge_top in [true, false]:
            var tile: Button = AppShortcuts.tile(entry, 96, UiStyle.CREAM, badge_top)
            add_child_autoqfree(tile)
            await get_tree().process_frame
            var badge := _find_one(tile, "KeyBadge") as PanelContainer
            assert_not_null(badge, "tile has a KeyBadge")
            if badge == null:
                continue
            var label := _only_label(badge)
            assert_not_null(label, "badge has one label")
            if label != null:
                assert_eq(label.text, entry["key"], "badge shows the key")
                assert_eq(
                    label.auto_translate_mode,
                    Node.AUTO_TRANSLATE_MODE_DISABLED,
                    "key name never translates",
                )
                assert_eq(label.get_theme_font_size("font_size"), 18)
            var expected_left := 1.0 if badge_top else 0.5
            var expected_top := 0.0 if badge_top else 1.0
            assert_eq(badge.anchor_left, expected_left, "badge left anchor when badge_top=%s" % badge_top)
            assert_eq(badge.anchor_right, expected_left, "badge right anchor when badge_top=%s" % badge_top)
            assert_eq(badge.anchor_top, expected_top, "badge top anchor when badge_top=%s" % badge_top)
            assert_eq(badge.anchor_bottom, expected_top, "badge bottom anchor when badge_top=%s" % badge_top)
            var half := badge.get_combined_minimum_size() * 0.5
            assert_almost_eq(badge.offset_left, -half.x, 0.5, "badge centered horizontally")
            assert_almost_eq(badge.offset_right, half.x, 0.5, "badge centered horizontally")
            assert_almost_eq(badge.offset_top, -half.y, 0.5, "badge centered vertically")
            assert_almost_eq(badge.offset_bottom, half.y, 0.5, "badge centered vertically")
            assert_eq(badge.custom_minimum_size.y, 36.0, "badge is 36 px tall")
            var box := badge.get_theme_stylebox("panel") as StyleBoxFlat
            assert_not_null(box, "badge has a styled panel")
            if box != null:
                assert_eq(box.bg_color, UiStyle.BADGE, "badge fill is plum")
                assert_eq(box.border_color, UiStyle.CARD, "badge border is white")
                assert_eq(box.border_width_left, 3)
                assert_eq(box.border_width_top, 3)
                assert_eq(box.border_width_right, 3)
                assert_eq(box.border_width_bottom, 3)
                assert_eq(box.corner_radius_top_left, 12, "badge radius is 12")

func test_tile_icon_is_two_thirds_of_the_tile_size() -> void:
    for size in [96, 128]:
        for entry in [AppShortcuts.APPS[0], AppShortcuts.APPS[AppShortcuts.APPS.size() - 1]]:
            var tile: Button = AppShortcuts.tile(entry, size, UiStyle.CREAM, false)
            add_child_autoqfree(tile)
            var icon := _find_one(tile, "Icon") as TextureRect
            assert_not_null(icon, "tile has an Icon")
            if icon == null:
                continue
            var expected: int = int(size) * 2 / 3
            assert_eq(
                icon.custom_minimum_size,
                Vector2(expected, expected),
                "%d px tile draws its icon at %d px" % [size, expected],
            )
            assert_eq(icon.texture, entry["icon"], "icon uses the table texture")

func test_toggle_controls_is_bound_to_the_physical_slash_key() -> void:
    assert_true(InputMap.has_action(&"toggle_controls"), "toggle_controls action exists")
    var events := InputMap.action_get_events(&"toggle_controls")
    assert_eq(events.size(), 1, "one binding")
    var binding := events[0] as InputEventKey
    assert_not_null(binding, "binding is a key")
    if binding != null:
        assert_eq(binding.physical_keycode, KEY_SLASH, "bound by physical / key")
        assert_eq(binding.keycode, KEY_NONE, "no logical keycode")
    var plain := InputEventKey.new()
    plain.physical_keycode = KEY_SLASH
    plain.pressed = true
    assert_true(plain.is_action(&"toggle_controls"), "plain / matches")
    var shifted := InputEventKey.new()
    shifted.physical_keycode = KEY_SLASH
    shifted.shift_pressed = true
    shifted.pressed = true
    assert_true(shifted.is_action(&"toggle_controls"), "Shift+/ matches too")

func test_entry_finds_a_row_by_id_even_off_both_surfaces() -> void:
    assert_eq(AppShortcuts.entry(&"controls")["caption"], "Controls")
    assert_eq(AppShortcuts.entry(&"nothing"), {})

func test_toggle_messages_is_bound_to_the_physical_j_key() -> void:
    assert_true(InputMap.has_action(&"toggle_messages"), "toggle_messages action exists")
    var events := InputMap.action_get_events(&"toggle_messages")
    assert_eq(events.size(), 1, "one binding")
    var binding := events[0] as InputEventKey
    assert_not_null(binding, "binding is a key")
    if binding != null:
        assert_eq(binding.physical_keycode, KEY_J, "bound by physical J")
        assert_eq(binding.keycode, KEY_NONE, "no logical keycode")

## The unread circle on the two real surfaces: the HUD's 96 px tile (key badge
## bottom middle, unread top right) and the phone's 128 px tile (key badge top
## right, unread top left).
func test_the_unread_circle_sits_on_its_corner_and_clear_of_the_key_badge() -> void:
    for surface in [[96, false], [128, true]]:
        var badge_top: bool = surface[1]
        var tile: Button = AppShortcuts.tile(
            AppShortcuts.entry(&"messages"), surface[0], UiStyle.CREAM, badge_top
        )
        add_child_autoqfree(tile)
        AppShortcuts.set_unread(tile, 2)
        await get_tree().process_frame
        var circle := _find_one(tile, "Unread") as Panel
        assert_not_null(circle, "tile has an Unread circle")
        if circle == null:
            continue
        assert_true(circle.visible)
        assert_eq(circle.size, Vector2(34, 34), "34 px circle")
        if badge_top:
            assert_eq(circle.anchor_left, 0.0, "phone unread sits top-left")
            assert_eq(circle.offset_left, -AppShortcuts.UNREAD_OUTSET)
        else:
            assert_eq(circle.anchor_left, 1.0, "HUD unread sits top-right")
            assert_eq(circle.offset_right, AppShortcuts.UNREAD_OUTSET)
        assert_eq(circle.offset_top, -AppShortcuts.UNREAD_OUTSET)
        assert_eq(circle.mouse_filter, Control.MOUSE_FILTER_IGNORE, "clicks reach the tile")
        var box := circle.get_theme_stylebox("panel") as StyleBoxFlat
        assert_eq(box.bg_color, UiStyle.BAD)
        assert_eq(box.border_color, UiStyle.CARD)
        assert_eq(box.border_width_left, 3)
        assert_eq(box.corner_radius_top_left, 17, "a full circle")
        assert_eq(_only_label(circle).text, "2")
        var key_badge := _find_one(tile, "KeyBadge") as Control
        assert_false(
            circle.get_global_rect().intersects(key_badge.get_global_rect()),
            "%d px tile: the circle does not touch the J badge" % surface[0],
        )

func test_the_unread_circle_hides_at_zero_and_is_reused() -> void:
    var tile: Button = AppShortcuts.tile(AppShortcuts.entry(&"messages"), 96, UiStyle.CREAM, false)
    add_child_autoqfree(tile)
    AppShortcuts.set_unread(tile, 0)
    assert_eq(tile.find_children("Unread", "", true, false).filter(
        func(node: Node) -> bool: return (node as Control).visible
    ).size(), 0, "nothing shows at zero")
    AppShortcuts.set_unread(tile, 1)
    AppShortcuts.set_unread(tile, 0)
    AppShortcuts.set_unread(tile, 3)
    var circle := _find_one(tile, "Unread") as Control
    assert_true(circle.visible)
    assert_eq(_only_label(circle).text, "3")
    AppShortcuts.set_unread(tile, 0)
    assert_false(circle.visible)
