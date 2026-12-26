class_name BagPanel
extends Control
## The Bag phone app (HPA-682, inventory since HPA-1270): two tabs, Bag and
## Warehouse, each a grid of stacks (ItemRules: one tile per stack, up to 99
## of one item) under a "used / limit" meter and a shared sort row. Q and E
## pick the tab, R cycles the sort, WASD moves, and Enter opens a bottom
## sheet that sends the stack to the warehouse or, at home only, brings
## it back to the bag. Code-built on PhoneFrame like Kumo Mart; the panel
## owns the tab, cursor, sheet and quantity only. GameHud owns the modal and
## the sort preference; WorldShell sends transfers to the session. On the
## Warehouse tab a card shows the next warehouse size and what the workbench
## needs to build it (HPA-1274); the limit follows the saved shelf level.

signal close_requested
signal store_requested(item_id: StringName, quantity: int)
signal take_requested(item_id: StringName, quantity: int)
signal sort_changed(order: int)

enum Tab { BAG, WAREHOUSE }

const COLUMNS := 6
const VISIBLE_ROWS := 3
const SLOT_SIZE := Vector2(68, 68)
const SLOT_GAP := 8
const SLOT_ICON := 48
## How far a tile's slot number badge rises above the tile.
const SLOT_NUM_OVERHANG := 7
const SHIPPING_ICON := preload("res://assets/ui/icons/shipping.png")
const BAG_ICON := preload("res://assets/ui/icons/bag.png")
const COIN_ICON := preload("res://assets/ui/icons/coin.png")
const GROWTH_ICON := preload("res://assets/ui/icons/growth.png")
const HEART_ICON := preload("res://assets/ui/icons/heart-filled.png")
## Tile fill and legend dot per ItemRules.ItemType.
const TYPE_FILLS: Array[Color] = [
	UiStyle.ACCENT_SOFT, UiStyle.MINT, Color("f8ead2"), UiStyle.KUMO_SOFT, UiStyle.LAVENDER_SOFT,
]
const TYPE_DOTS: Array[Color] = [
	Color("ff8fb4"), Color("5fd49a"), Color("d39a52"), Color("6f9bff"), Color("9b7bf0"),
]
const TYPE_LEGEND: Array[String] = ["Seeds", "Crops", "Materials", "Goods", "Furniture"]
## The detail card's type caption colour per ItemRules.ItemType.
const TYPE_INKS: Array[Color] = [
	UiStyle.ACCENT_DEEP, UiStyle.LEAF_DEEP, UiStyle.WARN_INK, UiStyle.KUMO_INK, UiStyle.LAVENDER_INK,
]
const GLOW := Color(1.0, 0.24, 0.5, 0.38)
const SCRIM := Color(UiStyle.INK, 0.46)

var _snapshot: Dictionary = {}
var _tab := Tab.BAG
var _sort := ItemRules.SortOrder.TYPE
var _cursor := 0
var _stacks: Array[Dictionary] = []
var _sheet_open := false
var _sheet_item: StringName = &""
var _quantity := 1
var _storehouse_icon: AtlasTexture
var _frame: PhoneFrame
var _meter_label: Label
var _meter_bar: HudChrome.Bar
var _tab_boxes: Array[Dictionary] = []
var _sort_chips: Array[Dictionary] = []
var _scroll: ScrollContainer
var _grid: GridContainer
var _tiles: Array[Dictionary] = []
var _grid_empty: Label
var _legend: HBoxContainer
var _info_title: Label
var _info_note: Label
var _info_value: Label
var _info_card: PanelContainer
var _upgrade_card: PanelContainer
var _upgrade_caption: Label
var _upgrade_title: Label
var _upgrade_chips: HFlowContainer
var _detail_title: Label
var _detail_type: Label
var _detail_type_chip: PanelContainer
var _detail_favourite: Label
var _detail_favourite_chip: PanelContainer
var _detail_store_chip: PanelContainer
var _detail_description: Label
var _detail_chips: HFlowContainer
var _detail_action_row: HBoxContainer
var _action_button: Button
var _action_note: Label
var _scrim: Panel
var _sheet: PanelContainer
var _sheet_icon: TextureRect
var _sheet_tile_box: StyleBoxFlat
var _sheet_name: Label
var _sheet_chips: HFlowContainer
var _quantity_label: Label
var _minus: Button
var _plus: Button
var _max: Button
var _max_caption: Label
var _sheet_meters: Array[Dictionary] = []
var _confirm_button: Button

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# The kura cutout stands in as the warehouse icon (UiStyle).
	_storehouse_icon = UiStyle.storehouse_texture()
	_build()
	visible = false
	_update_view()

func open_panel(snapshot: Dictionary) -> void:
	_tab = Tab.BAG
	_cursor = 0
	_sheet_open = false
	present(snapshot)
	visible = true

func present(snapshot: Dictionary) -> void:
	_snapshot = snapshot.duplicate(true)
	_update_view()

## GameHud applies the saved preference; only R reports a change back.
func set_sort_order(order: int) -> void:
	_sort = clampi(order, 0, ItemRules.SortOrder.size() - 1) as ItemRules.SortOrder
	_update_view()

func sort_order() -> int:
	return _sort

func cycle_sort() -> void:
	_sort = ItemRules.next_sort(_sort)
	_cursor = 0
	sort_changed.emit(_sort)
	_update_view()

func selected_tab() -> int:
	return _tab

func select_tab(tab: int) -> void:
	if _sheet_open or tab == _tab:
		return
	_tab = tab as Tab
	_cursor = 0
	_update_view()

## GameHud.render() supplies the session clock already formatted.
func set_status_time(time_text: String) -> void:
	_frame.set_status_time(time_text)

func status_time_text() -> String:
	return _frame.status_time_text()

## The open tab's stacks in display order, as `{"item", "count"}`.
func stacks() -> Array[Dictionary]:
	return _stacks.duplicate(true)

func selected_stack() -> Dictionary:
	return _stacks[_cursor].duplicate() if _cursor < _stacks.size() else {}

func is_sheet_open() -> bool:
	return _sheet_open

## The seed item id that keys 1-8 can assign right now, or empty when inert.
func assignable_seed() -> StringName:
	if not visible or _tab != Tab.BAG or _sheet_open:
		return &""
	var stack := selected_stack()
	if stack.is_empty():
		return &""
	var item_id: StringName = stack["item"]
	return item_id if SeedSlots.is_seed_item(item_id) else &""

## The 1-based slot number drawn on tile `index`, or 0 when unslotted.
func tile_slot_number(index: int) -> int:
	if index < 0 or index >= _tiles.size():
		return 0
	var badge := _tiles[index]["slot_num"] as Control
	if not badge.visible:
		return 0
	return int((badge.get_node("Label") as Label).text)

## Opens the send (or bring) sheet for the selected stack when it can move.
func open_sheet() -> void:
	var stack := selected_stack()
	if stack.is_empty() or not bool(_transfer_state(stack["item"])["enabled"]):
		return
	_sheet_item = stack["item"]
	_sheet_open = true
	_quantity = clampi(int(stack["count"]), 1, _max_quantity(_sheet_item))
	_update_view()

func close_sheet() -> void:
	_sheet_open = false
	_update_view()

## GameHud calls this once the session moved the items: back to the grid.
func transfer_done() -> void:
	close_sheet()

func selected_quantity() -> int:
	return _quantity

## Read-only seams for tests.
func meter_text() -> String:
	return _meter_label.text

func tab_text(tab: int) -> String:
	var entry: Dictionary = _tab_boxes[tab]
	return "%s %s" % [(entry["label"] as Label).text, (entry["count"] as Label).text]

func sort_chip_selected(order: int) -> bool:
	return (_sort_chips[order]["box"] as StyleBoxFlat).bg_color == UiStyle.INK

func detail_title_text() -> String:
	return _detail_title.text

func detail_type_text() -> String:
	return _detail_type.text if _detail_type_chip.visible else ""

func detail_description_text() -> String:
	return _detail_description.text

func detail_chip_texts() -> Array[String]:
	return _chip_texts(_detail_chips)

func detail_favourite_text() -> String:
	return _detail_favourite.text if _detail_favourite_chip.visible else ""

func detail_store_tag_visible() -> bool:
	return _detail_store_chip.visible

func action_text() -> String:
	return UiStyle.primary_action_text(_action_button) if _detail_action_row.visible else ""

func action_enabled() -> bool:
	return _detail_action_row.visible and not _action_button.disabled

func action_note_text() -> String:
	return _action_note.text if _action_note.visible else ""

func info_title_text() -> String:
	return _info_title.text

func info_note_text() -> String:
	return _info_note.text

func info_value_text() -> String:
	return _info_value.text if _info_value.visible else ""

## The Warehouse tab's next-size card: caption, title and need chips.
func upgrade_card_state() -> Dictionary:
	if not _upgrade_card.visible:
		return {}
	return {
		"caption": _upgrade_caption.text,
		"title": _upgrade_title.text,
		"chips": _chip_texts(_upgrade_chips) if _upgrade_chips.visible else [],
	}

func sheet_state() -> Dictionary:
	var meters: Array[String] = []
	for meter in _sheet_meters:
		meters.append((meter["value"] as Label).text)
	return {
		"name": _sheet_name.text,
		"quantity": _quantity_label.text,
		"chips": _chip_texts(_sheet_chips),
		"max": _max_caption.text,
		"meters": meters,
		"action": UiStyle.primary_action_text(_confirm_button),
	}

func phone_frame() -> PhoneFrame:
	return _frame

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if _sheet_open:
		if event.is_action_pressed("ui_cancel"):
			close_sheet()
		elif UiStyle.is_enter_key(event):
			_confirm()
		elif event.is_action_pressed("move_left"):
			_adjust_quantity(-1)
		elif event.is_action_pressed("move_right"):
			_adjust_quantity(1)
		elif event.is_action_pressed("panel_max"):
			_select_max()
		elif not _is_panel_key(event):
			return
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("move_up"):
		_move_cursor(-COLUMNS)
	elif event.is_action_pressed("move_down"):
		_move_cursor(COLUMNS)
	elif event.is_action_pressed("move_left"):
		_move_cursor(-1)
	elif event.is_action_pressed("move_right"):
		_move_cursor(1)
	elif event.is_action_pressed("panel_tab_left"):
		select_tab(Tab.BAG)
	elif event.is_action_pressed("panel_tab_right"):
		select_tab(Tab.WAREHOUSE)
	elif event.is_action_pressed("panel_sort"):
		cycle_sort()
	elif UiStyle.is_enter_key(event):
		open_sheet()
	else:
		return
	get_viewport().set_input_as_handled()

## The sheet swallows the grid's keys so nothing moves behind it.
static func _is_panel_key(event: InputEvent) -> bool:
	for action in [
		&"move_up", &"move_down", &"panel_tab_left", &"panel_tab_right", &"panel_sort",
	]:
		if event.is_action_pressed(action):
			return true
	return false

func _move_cursor(delta: int) -> void:
	if _stacks.is_empty():
		return
	var target := _cursor + delta
	if absi(delta) == 1:
		target = posmod(target, _stacks.size())
	elif target < 0 or target >= _stacks.size():
		return
	_cursor = target
	_update_view()

func _select_index(index: int) -> void:
	if _sheet_open:
		return
	if index == _cursor:
		open_sheet()
		return
	_cursor = index
	_update_view()

func _tile_gui_input(event: InputEvent, index: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_select_index(index)

func _tab_gui_input(event: InputEvent, tab: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		select_tab(tab)

func _scrim_gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		close_sheet()

func _confirm() -> void:
	if not _sheet_open or not bool(_transfer_state(_sheet_item)["enabled"]):
		return
	if _tab == Tab.BAG:
		store_requested.emit(_sheet_item, _quantity)
	else:
		take_requested.emit(_sheet_item, _quantity)

func _adjust_quantity(delta: int) -> void:
	if not _sheet_open:
		return
	_quantity = clampi(_quantity + delta, 1, _max_quantity(_sheet_item))
	_update_view()

func _select_max() -> void:
	if not _sheet_open:
		return
	_quantity = _max_quantity(_sheet_item)
	_update_view()

func _store(tab: int) -> Dictionary:
	return ItemRules.canonical(_snapshot.get("bag" if tab == Tab.BAG else "warehouse", {}))

func _used(tab: int) -> int:
	return ItemRules.stacks_used(_store(tab))

func _other(tab: int) -> int:
	return Tab.WAREHOUSE if tab == Tab.BAG else Tab.BAG

## How many of `item_id` the open tab can move: what it holds, capped by the
## room the other store has. Zero when nothing fits.
func _max_quantity(item_id: StringName) -> int:
	var target := _other(_tab)
	var room := ItemRules.room_for(_store(target), item_id, _limit(target))
	return mini(ItemRules.count_in(_store(_tab), item_id), room)

## A tab's stack limit: the bag's is fixed, the warehouse's grows with its
## shelf level.
func _limit(tab: int) -> int:
	if tab == Tab.BAG:
		return ItemRules.BAG_STACKS
	return ItemRules.warehouse_stacks(int(_snapshot.get("warehouse_level", 0)))

func _warehouse_level() -> int:
	return int(_snapshot.get("warehouse_level", 0))

func _at_home() -> bool:
	return GameRules.is_home(_snapshot.get("location", GameRules.MapId.FARM))

## Whether the selected item can move now, and the action pill's caption.
func _transfer_state(item_id: StringName) -> Dictionary:
	if _tab == Tab.WAREHOUSE and not _at_home():
		return {"enabled": false, "text": tr("Bring to bag"), "note": tr("At home only")}
	if _max_quantity(item_id) <= 0:
		return {
			"enabled": false,
			"text": tr("Warehouse full") if _tab == Tab.BAG else tr("Bag full"),
			"note": "",
		}
	return {
		"enabled": true,
		"text": tr("Send to warehouse") if _tab == Tab.BAG else tr("Bring to bag"),
		"note": "" if _tab == Tab.BAG else tr("At home only"),
	}

## The shown name of an item, translated; NAME sorting uses it too.
func _item_name(item_id: StringName) -> String:
	var type := ItemRules.type_of(item_id)
	if type != ItemRules.ItemType.SEED and type != ItemRules.ItemType.CROP:
		return tr(ItemRules.display_name(item_id))
	var crop_name := tr(GameRules.crop_display_name(ItemRules.crop_for(item_id)))
	if ItemRules.type_of(item_id) == ItemRules.ItemType.SEED:
		return tr("%s seeds") % crop_name
	return crop_name

func _build() -> void:
	_frame = UiStyle.phone_mount(self)
	_frame.set_app_header("Bag", "かばん")
	_build_meter_chip()

	var layout := MarginContainer.new()
	layout.name = "Layout"
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in [["left", 22], ["top", -12], ["right", 22], ["bottom", 0]]:
		layout.add_theme_constant_override("margin_" + side[0], side[1])
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_frame.content_mount().add_child(layout)
	var column := UiStyle.vbox(6)
	column.name = "Column"
	layout.add_child(column)

	column.add_child(_build_tabs())
	column.add_child(_build_grid_card())
	column.add_child(_build_info_row())
	column.add_child(_build_upgrade_card())
	column.add_child(_build_detail_card())
	_build_footer()
	_build_sheet()

func _build_meter_chip() -> void:
	var chip := PanelContainer.new()
	chip.name = "Meter"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override(
		"panel",
		UiStyle.card(UiStyle.HEADER_CHIP, UiStyle.PILL_RADIUS, [14, 5, 14, 5], false),
	)
	_frame.app_header_accessory().add_child(chip)
	var row := UiStyle.hbox(10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	chip.add_child(row)
	_meter_label = UiStyle.label("", 18, UiStyle.CARD, 900)
	_meter_label.name = "Value"
	row.add_child(_meter_label)
	_meter_bar = HudChrome.Bar.new(8, 84, Color(1.0, 1.0, 1.0, 0.45))
	_meter_bar.name = "Bar"
	_meter_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_meter_bar)

func _build_tabs() -> PanelContainer:
	var track := PanelContainer.new()
	track.name = "Tabs"
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_theme_stylebox_override(
		"panel", UiStyle.card(UiStyle.CARD, 22, [5, 4, 5, 4], false)
	)
	var row := UiStyle.hbox(6)
	row.name = "Row"
	track.add_child(row)
	for tab in Tab.size():
		var key := "Q" if tab == Tab.BAG else "E"
		var button := PanelContainer.new()
		button.name = "Tab_%d" % tab
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 40)
		button.gui_input.connect(_tab_gui_input.bind(tab))
		# No content margin: the active fill spans the whole tab.
		var box := UiStyle.card(UiStyle.CARD, 18, [0, 0, 0, 0], false)
		button.add_theme_stylebox_override("panel", box)
		row.add_child(button)
		var fill := UiStyle.gradient_surface([UiStyle.ACCENT, UiStyle.ACCENT], 18)
		fill.name = "Fill"
		button.add_child(fill)
		var content := UiStyle.hbox(8)
		content.name = "Content"
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		button.add_child(content)
		var cap := UiStyle.keycap(key, true)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var caption := UiStyle.label("Bag" if tab == Tab.BAG else "Warehouse", 17, UiStyle.INK_MUTED, 900)
		caption.name = "Label"
		caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var count := UiStyle.label("", 15, UiStyle.INK_MUTED, 700)
		count.name = "Count"
		count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if tab == Tab.BAG:
			content.add_child(cap)
		content.add_child(caption)
		content.add_child(count)
		if tab == Tab.WAREHOUSE:
			content.add_child(cap)
		_tab_boxes.append({"fill": fill, "label": caption, "count": count})
	return track

func _build_grid_card() -> PanelContainer:
	var card := _card("Stacks", [16, 10, 16, 8])
	var rows := UiStyle.vbox(6)
	rows.name = "Rows"
	card.add_child(rows)

	var sort_row := UiStyle.hbox(6)
	sort_row.name = "Sort"
	rows.add_child(sort_row)
	var sort_caption := UiStyle.label("SORT", 14, UiStyle.INK_MUTED, 900)
	sort_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sort_row.add_child(sort_caption)
	for order in ItemRules.SortOrder.size():
		var chip := PanelContainer.new()
		chip.name = "Sort_%s" % ItemRules.SORT_KEYS[order]
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var box := UiStyle.card(UiStyle.SOFT, UiStyle.PILL_RADIUS, [11, 2, 11, 2], false)
		chip.add_theme_stylebox_override("panel", box)
		var caption := UiStyle.label(ItemRules.SORT_NAMES[order], 15, UiStyle.INK_MUTED, 800)
		caption.name = "Label"
		chip.add_child(caption)
		sort_row.add_child(chip)
		_sort_chips.append({"box": box, "label": caption})
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sort_row.add_child(spacer)
	var change := UiStyle.hit_button(UiStyle.key_hint("R", "change", 14), Vector2(0, 30))
	change.name = "SortButton"
	change.pressed.connect(cycle_sort)
	sort_row.add_child(change)

	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.custom_minimum_size = Vector2(
		0, VISIBLE_ROWS * SLOT_SIZE.y + (VISIBLE_ROWS - 1) * SLOT_GAP + SLOT_NUM_OVERHANG
	)
	rows.add_child(_scroll)
	var grid_margin := MarginContainer.new()
	grid_margin.name = "GridMargin"
	grid_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid_margin.add_theme_constant_override("margin_left", 6)
	grid_margin.add_theme_constant_override("margin_top", SLOT_NUM_OVERHANG)
	grid_margin.add_theme_constant_override("margin_right", 0)
	grid_margin.add_theme_constant_override("margin_bottom", 0)
	_scroll.add_child(grid_margin)
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", SLOT_GAP)
	_grid.add_theme_constant_override("v_separation", SLOT_GAP)
	grid_margin.add_child(_grid)
	_grid_empty = UiStyle.label("", 16, UiStyle.INK_MUTED, 700)
	_grid_empty.name = "Empty"
	_grid_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_grid_empty.custom_minimum_size = Vector2(400, 0)
	_grid.add_child(_grid_empty)

	_legend = UiStyle.hbox(14)
	_legend.name = "Legend"
	rows.add_child(_legend)
	for type in TYPE_LEGEND.size():
		var entry := UiStyle.hbox(6)
		entry.name = TYPE_LEGEND[type]
		var dot := Panel.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.custom_minimum_size = Vector2(12, 12)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.add_theme_stylebox_override("panel", UiStyle.card(TYPE_DOTS[type], 4, [0, 0, 0, 0], false))
		entry.add_child(dot)
		var caption := UiStyle.label(TYPE_LEGEND[type], 14, UiStyle.INK_MUTED, 800)
		caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		entry.add_child(caption)
		_legend.add_child(entry)
	return card

## One stack tile, pooled: the grid grows to the largest store shown.
func _tile(index: int) -> Dictionary:
	while _tiles.size() <= index:
		var slot := Panel.new()
		slot.name = "Slot_%d" % _tiles.size()
		# PASS lets the wheel reach the scroll container under the tiles.
		slot.mouse_filter = Control.MOUSE_FILTER_PASS
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		slot.custom_minimum_size = SLOT_SIZE
		slot.gui_input.connect(_tile_gui_input.bind(_tiles.size()))
		var icon := UiStyle.icon(null, SLOT_ICON)
		icon.name = "Icon"
		icon.position = (SLOT_SIZE - Vector2(SLOT_ICON, SLOT_ICON)) / 2.0
		icon.size = Vector2(SLOT_ICON, SLOT_ICON)
		slot.add_child(icon)
		var count := UiStyle.label("", 16, UiStyle.INK, 900)
		count.name = "Count"
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		count.position = Vector2(SLOT_SIZE.x - 34.0, SLOT_SIZE.y - 24.0)
		count.size = Vector2(30.0, 22.0)
		slot.add_child(count)
		var slot_num := PanelContainer.new()
		slot_num.name = "SlotNum"
		slot_num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_num.position = Vector2(-6.0, -SLOT_NUM_OVERHANG)
		slot_num.custom_minimum_size = Vector2(24.0, 24.0)
		slot_num.size = Vector2(24.0, 24.0)
		slot_num.add_theme_stylebox_override(
			"panel",
			UiStyle.outlined(UiStyle.card(UiStyle.BADGE, 8, [0, 0, 0, 0], false), UiStyle.CARD, 2),
		)
		var num_label := UiStyle.label("", 14, UiStyle.CARD, 800)
		num_label.name = "Label"
		num_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		num_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot_num.add_child(num_label)
		slot_num.visible = false
		slot.add_child(slot_num)
		_grid.add_child(slot)
		_tiles.append({"slot": slot, "icon": icon, "count": count, "slot_num": slot_num, "slot_num_label": num_label})
	return _tiles[index]

## The row under the grid: the shipping bin on the Bag tab, a reminder of
## where stored items come back out on the Warehouse tab.
func _build_info_row() -> PanelContainer:
	var card := _card("Info", [16, 5, 18, 5])
	_info_card = card
	var row := UiStyle.hbox(14)
	row.name = "Row"
	card.add_child(row)
	var info_icon := UiStyle.icon(SHIPPING_ICON, 28)
	info_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	info_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(info_icon)
	var text := UiStyle.vbox(0)
	text.name = "Text"
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	_info_title = UiStyle.label("", 16, UiStyle.INK, 800)
	_info_title.name = "Title"
	text.add_child(_info_title)
	_info_note = UiStyle.label("", 13, UiStyle.INK_MUTED, 700)
	_info_note.name = "Note"
	text.add_child(_info_note)
	_info_value = UiStyle.label("", 22, UiStyle.LEAF_DEEP, 900)
	_info_value.name = "Value"
	_info_value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_info_value)
	return card

## The Warehouse tab's card under the grid: the next size and what it takes
## at the workbench, met needs in green and short ones in red.
func _build_upgrade_card() -> PanelContainer:
	_upgrade_card = _card("Upgrade", [14, 8, 16, 8])
	_upgrade_card.visible = false
	var row := UiStyle.hbox(14)
	row.name = "Row"
	_upgrade_card.add_child(row)
	var tile := PanelContainer.new()
	tile.name = "Tile"
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.custom_minimum_size = Vector2(60, 60)
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.WARN, 14, [0, 0, 0, 0], false))
	row.add_child(tile)
	var icon := UiStyle.icon(_storehouse_icon, 52)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tile.add_child(icon)
	var text := UiStyle.vbox(3)
	text.name = "Text"
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	_upgrade_caption = UiStyle.label("", 13, UiStyle.INK_MUTED, 900)
	_upgrade_caption.name = "Caption"
	text.add_child(_upgrade_caption)
	_upgrade_title = UiStyle.label("", 18, UiStyle.INK, 900)
	_upgrade_title.name = "Title"
	text.add_child(_upgrade_title)
	_upgrade_chips = HFlowContainer.new()
	_upgrade_chips.name = "Chips"
	_upgrade_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_upgrade_chips.add_theme_constant_override("h_separation", 6)
	_upgrade_chips.add_theme_constant_override("v_separation", 6)
	text.add_child(_upgrade_chips)
	return _upgrade_card

func _build_detail_card() -> PanelContainer:
	var card := _card("Detail", [16, 10, 16, 10])
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var column := UiStyle.vbox(6)
	card.add_child(column)

	var top := UiStyle.hbox(8)
	top.name = "Top"
	column.add_child(top)
	_detail_title = UiStyle.label("", 22, UiStyle.INK, 900)
	_detail_title.name = "Title"
	_detail_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_detail_title)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_detail_favourite_chip = PanelContainer.new()
	_detail_favourite_chip.name = "FavouriteChip"
	_detail_favourite_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_favourite_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_detail_favourite_chip.add_theme_stylebox_override(
		"panel",
		UiStyle.card(UiStyle.ACCENT_SOFT, UiStyle.PILL_RADIUS, [10, 3, 12, 3], false),
	)
	top.add_child(_detail_favourite_chip)
	var favourite_row := UiStyle.hbox(6)
	favourite_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_detail_favourite_chip.add_child(favourite_row)
	favourite_row.add_child(UiStyle.icon(HEART_ICON, 16))
	_detail_favourite = UiStyle.label("", 15, UiStyle.ACCENT_DEEP, 800)
	_detail_favourite.name = "Label"
	favourite_row.add_child(_detail_favourite)
	_detail_store_chip = UiStyle.store_tag(CatalogRules.Store.KUMO_MART)
	_detail_store_chip.name = "StoreChip"
	top.add_child(_detail_store_chip)
	_detail_type_chip = PanelContainer.new()
	_detail_type_chip.name = "TypeChip"
	_detail_type_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_type_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_detail_type_chip)
	_detail_type = UiStyle.label("", 15, UiStyle.LEAF_DEEP, 800)
	_detail_type.name = "Label"
	_detail_type_chip.add_child(_detail_type)

	_detail_description = UiStyle.label("", 16, UiStyle.INK_MUTED, 600)
	_detail_description.name = "Description"
	_detail_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Two lines fit under the grid; the longest crop notes wrap once.
	_detail_description.max_lines_visible = 2
	column.add_child(_detail_description)

	_detail_chips = HFlowContainer.new()
	_detail_chips.name = "Chips"
	_detail_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_chips.add_theme_constant_override("h_separation", 8)
	_detail_chips.add_theme_constant_override("v_separation", 8)
	column.add_child(_detail_chips)

	_detail_action_row = UiStyle.hbox(14)
	_detail_action_row.name = "Action"
	column.add_child(_detail_action_row)
	_action_button = UiStyle.primary_action("Enter", "")
	_action_button.name = "ActionButton"
	_action_button.pressed.connect(open_sheet)
	_detail_action_row.add_child(_action_button)
	_action_note = UiStyle.label("", 15, UiStyle.INK_MUTED, 800)
	_action_note.name = "Note"
	_action_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_detail_action_row.add_child(_action_note)
	return card

func _build_footer() -> void:
	var footer := _frame.footer_mount()
	footer.add_theme_constant_override("separation", 8)
	var move_hint := UiStyle.hbox(4)
	move_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var caps := UiStyle.hbox(4)
	caps.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for key in ["W", "A", "S", "D"]:
		caps.add_child(UiStyle.keycap(key, true))
	move_hint.add_child(caps)
	var move := UiStyle.label("move", 15, UiStyle.INK_MUTED, 800)
	move.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	move_hint.add_child(move)
	footer.add_child(move_hint)
	footer.add_child(UiStyle.key_hint("R", "sort"))
	footer.add_child(UiStyle.key_hint("1-8", "slot"))
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	var close_button := UiStyle.hit_button(UiStyle.key_hint("I", "close"))
	close_button.name = "CloseButton"
	close_button.pressed.connect(close_requested.emit)
	footer.add_child(close_button)

func _build_sheet() -> void:
	var overlay := _frame.overlay_mount()
	_scrim = Panel.new()
	_scrim.name = "Scrim"
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.add_theme_stylebox_override(
		"panel", UiStyle.card(SCRIM, PhoneFrame.SCREEN_RADIUS, [0, 0, 0, 0], false)
	)
	_scrim.gui_input.connect(_scrim_gui_input)
	overlay.add_child(_scrim)

	_sheet = PanelContainer.new()
	_sheet.name = "Sheet"
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.anchor_left = 0.0
	_sheet.anchor_right = 1.0
	_sheet.anchor_top = 1.0
	_sheet.anchor_bottom = 1.0
	_sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var box := UiStyle.card(UiStyle.CARD, 40, [26, 14, 26, PhoneFrame.HOME_HEIGHT + 8], false)
	box.corner_radius_bottom_left = PhoneFrame.SCREEN_RADIUS
	box.corner_radius_bottom_right = PhoneFrame.SCREEN_RADIUS
	box.shadow_color = Color(UiStyle.INK, 0.28)
	box.shadow_size = 40
	box.shadow_offset = Vector2(0, -12)
	_sheet.add_theme_stylebox_override("panel", box)
	overlay.add_child(_sheet)
	var column := UiStyle.vbox(16)
	column.name = "Column"
	_sheet.add_child(column)

	var grab := Panel.new()
	grab.name = "Grab"
	grab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grab.custom_minimum_size = Vector2(64, 6)
	grab.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grab.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.LINE, 3, [0, 0, 0, 0], false))
	column.add_child(grab)

	var hero := UiStyle.hbox(18)
	hero.name = "Hero"
	column.add_child(hero)
	var hero_tile := PanelContainer.new()
	hero_tile.name = "Tile"
	hero_tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_tile.custom_minimum_size = Vector2(112, 112)
	_sheet_tile_box = UiStyle.card(UiStyle.ACCENT_SOFT, 26, [0, 0, 0, 0], false)
	hero_tile.add_theme_stylebox_override("panel", _sheet_tile_box)
	hero.add_child(hero_tile)
	_sheet_icon = UiStyle.icon(null, 96)
	_sheet_icon.name = "Icon"
	hero_tile.add_child(_sheet_icon)
	var hero_text := UiStyle.vbox(8)
	hero_text.name = "Text"
	hero_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hero.add_child(hero_text)
	_sheet_name = UiStyle.label("", 30, UiStyle.INK, 900)
	_sheet_name.name = "Name"
	hero_text.add_child(_sheet_name)
	_sheet_chips = HFlowContainer.new()
	_sheet_chips.name = "Chips"
	_sheet_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_chips.add_theme_constant_override("h_separation", 8)
	_sheet_chips.add_theme_constant_override("v_separation", 8)
	hero_text.add_child(_sheet_chips)

	column.add_child(_build_stepper())

	var meters := PanelContainer.new()
	meters.name = "Meters"
	meters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meters.add_theme_stylebox_override(
		"panel", UiStyle.card(UiStyle.SOFT, 20, [18, 12, 18, 12], false)
	)
	column.add_child(meters)
	var meter_rows := UiStyle.vbox(10)
	meters.add_child(meter_rows)
	for tab in Tab.size():
		var row := UiStyle.hbox(12)
		row.name = "Meter_%d" % tab
		meter_rows.add_child(row)
		var caption := UiStyle.label("Bag" if tab == Tab.BAG else "Warehouse", 17, UiStyle.INK_MUTED, 800)
		caption.custom_minimum_size = Vector2(110, 0)
		caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(caption)
		var bar := HudChrome.Bar.new(10, 0, UiStyle.LINE)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		var value := UiStyle.label("", 18, UiStyle.INK, 900)
		value.name = "Value"
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.custom_minimum_size = Vector2(130, 0)
		row.add_child(value)
		_sheet_meters.append({"bar": bar, "value": value})

	_confirm_button = UiStyle.primary_action("Enter", "")
	_confirm_button.name = "ConfirmButton"
	_confirm_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_confirm_button.pressed.connect(_confirm)
	column.add_child(_confirm_button)

	var keys := UiStyle.hbox(4)
	keys.name = "Keys"
	column.add_child(keys)
	for key in ["A", "D"]:
		var cap := UiStyle.keycap(key, true)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		keys.add_child(cap)
	var amount := UiStyle.label("amount", 15, UiStyle.INK_MUTED, 800)
	amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	keys.add_child(amount)
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size = Vector2(10, 0)
	keys.add_child(gap)
	keys.add_child(UiStyle.key_hint("M", "all"))
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keys.add_child(spacer)
	var back := UiStyle.hit_button(UiStyle.key_hint("Esc", "back"))
	back.name = "BackButton"
	back.pressed.connect(close_sheet)
	keys.add_child(back)

## The quantity stepper: − (A), the count, + (D) and all (M).
func _build_stepper() -> HBoxContainer:
	var stepper := UiStyle.hbox(14)
	stepper.name = "Stepper"
	stepper.alignment = BoxContainer.ALIGNMENT_CENTER
	_minus = _step_button("−", "A")
	_minus.pressed.connect(_adjust_quantity.bind(-1))
	stepper.add_child(_minus.get_parent())
	var pill := PanelContainer.new()
	pill.name = "Quantity"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.custom_minimum_size = Vector2(120, 64)
	pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var box := UiStyle.card(UiStyle.CARD, 20, [10, 0, 10, 0], false)
	box.border_color = UiStyle.ACCENT
	box.set_border_width_all(3)
	pill.add_theme_stylebox_override("panel", box)
	stepper.add_child(pill)
	_quantity_label = UiStyle.label("×1", 34, UiStyle.ACCENT_DEEP, 900)
	_quantity_label.name = "Value"
	_quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quantity_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pill.add_child(_quantity_label)
	_plus = _step_button("+", "D")
	_plus.pressed.connect(_adjust_quantity.bind(1))
	stepper.add_child(_plus.get_parent())
	_max = UiStyle.max_button("")
	_max.custom_minimum_size = Vector2(0, 56)
	_max.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_max.pressed.connect(_select_max)
	stepper.add_child(_max)
	_max_caption = _max.get_child(0).get_child(1) as Label
	_max_caption.name = "Caption"
	return stepper

func _step_button(text_value: String, key_text: String) -> Button:
	var holder := UiStyle.vbox(2)
	holder.name = "Step_%s" % key_text
	var button := UiStyle.stepper_button(text_value)
	button.custom_minimum_size = Vector2(56, 56)
	button.add_theme_font_size_override("font_size", 30)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.add_child(button)
	var cap := UiStyle.keycap(key_text, true)
	cap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.add_child(cap)
	return button

func _card(node_name: String, padding: Array) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = node_name
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UiStyle.card(UiStyle.CARD, 20, padding, false)
	box.shadow_color = Color(0.16, 0.04, 0.16, 0.06)
	box.shadow_size = 14
	box.shadow_offset = Vector2(0, 4)
	card.add_theme_stylebox_override("panel", box)
	return card

## A soft pill with an icon and a caption, for the detail and sheet chips.
func _chip(icon: Texture2D, text_value: String, fill: Color = UiStyle.SOFT) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override(
		"panel", UiStyle.card(fill, UiStyle.PILL_RADIUS, [10, 4, 14, 4], false)
	)
	var row := UiStyle.hbox(6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	chip.add_child(row)
	var picture := UiStyle.icon(icon, 22)
	if icon == _storehouse_icon:
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(picture)
	var caption := UiStyle.label(text_value, 17, UiStyle.INK, 800)
	caption.name = "Label"
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption)
	return chip

func _fill_chips(flow: HFlowContainer, item_id: StringName, with_economy: bool) -> void:
	for child in flow.get_children():
		flow.remove_child(child)
		child.queue_free()
	flow.add_child(_chip(BAG_ICON, tr("In bag %d") % ItemRules.count_in(_store(Tab.BAG), item_id)))
	flow.add_child(_chip(
		_storehouse_icon, tr("Stored %d") % ItemRules.count_in(_store(Tab.WAREHOUSE), item_id)
	))
	var type := ItemRules.type_of(item_id)
	if not with_economy or type == ItemRules.ItemType.MATERIAL or type == ItemRules.ItemType.FURNITURE:
		return
	if ItemRules.is_sellable(item_id):
		flow.add_child(_chip(COIN_ICON, tr("Sells %s") % MoneyText.yen(ItemRules.sale_value(item_id)), UiStyle.WARN))
	else:
		flow.add_child(_chip(
			GROWTH_ICON,
			tr("%d nights") % GameRules.growth_nights(ItemRules.crop_for(item_id)),
			UiStyle.MINT,
		))

static func _chip_texts(flow: HFlowContainer) -> Array[String]:
	var result: Array[String] = []
	for chip in flow.get_children():
		if chip.is_queued_for_deletion():
			continue
		var caption := chip.find_child("Label", true, false) as Label
		if caption != null:
			result.append(caption.text)
	return result

func _update_view() -> void:
	if _frame == null:
		return
	var names: Dictionary = {}
	var store := _store(_tab)
	for item_id in store:
		names[item_id] = _item_name(item_id)
	_stacks = ItemRules.sorted_stacks(store, _sort, names)
	_cursor = clampi(_cursor, 0, maxi(0, _stacks.size() - 1))
	if _sheet_open and ItemRules.count_in(store, _sheet_item) == 0:
		_sheet_open = false
	_update_meters()
	_update_sort_chips()
	_update_grid()
	_update_info()
	_update_detail()
	_update_sheet()

func _update_meters() -> void:
	var used := _used(_tab)
	var limit := _limit(_tab)
	_meter_label.text = "%d / %d" % [used, limit]
	_meter_bar.set_value(
		float(used) / float(limit), UiStyle.gradient_texture([UiStyle.CARD, UiStyle.CARD])
	)
	for tab in Tab.size():
		var active := tab == _tab
		var entry: Dictionary = _tab_boxes[tab]
		(entry["fill"] as Control).visible = active
		var caption := entry["label"] as Label
		caption.add_theme_color_override("font_color", UiStyle.CARD if active else UiStyle.INK)
		var count := entry["count"] as Label
		count.text = "%d / %d" % [_used(tab), _limit(tab)]
		count.add_theme_color_override(
			"font_color", UiStyle.CARD if active else UiStyle.INK_MUTED
		)

func _update_sort_chips() -> void:
	for order in _sort_chips.size():
		var entry: Dictionary = _sort_chips[order]
		var active := order == _sort
		(entry["box"] as StyleBoxFlat).bg_color = UiStyle.INK if active else UiStyle.SOFT
		(entry["label"] as Label).add_theme_color_override(
			"font_color", UiStyle.CARD if active else UiStyle.INK_MUTED
		)

func _update_grid() -> void:
	_grid_empty.visible = _stacks.is_empty()
	_grid_empty.text = (
		"Your bag is empty." if _tab == Tab.BAG else "Nothing stored yet. Send items here from the Bag tab."
	)
	_legend.visible = not _stacks.is_empty()
	if not _stacks.is_empty():
		_tile(_stacks.size() - 1)
	var seed_slots: Array[StringName] = SeedSlots.canonical_slots(_snapshot.get("seed_slots", []))
	for index in _tiles.size():
		var tile: Dictionary = _tiles[index]
		var slot := tile["slot"] as Panel
		slot.visible = index < _stacks.size()
		if not slot.visible:
			continue
		var stack: Dictionary = _stacks[index]
		var item_id: StringName = stack["item"]
		(tile["icon"] as TextureRect).texture = load(ItemRules.icon_path(item_id)) as Texture2D
		(tile["count"] as Label).text = "%d" % int(stack["count"])
		var slot_idx := SeedSlots.index_of(seed_slots, item_id) if _tab == Tab.BAG else -1
		var slot_num := tile["slot_num"] as Control
		slot_num.visible = slot_idx >= 0
		if slot_idx >= 0:
			(tile["slot_num_label"] as Label).text = str(slot_idx + 1)
		var selected := index == _cursor
		var box := UiStyle.card(TYPE_FILLS[ItemRules.type_of(item_id)], 16, [0, 0, 0, 0], false)
		box.border_color = UiStyle.ACCENT if selected else Color(1.0, 1.0, 1.0, 0.0)
		box.set_border_width_all(3)
		if selected:
			box.shadow_color = GLOW
			box.shadow_size = 12
			box.shadow_offset = Vector2(0, 6)
		slot.add_theme_stylebox_override("panel", box)
	_scroll_to_cursor.call_deferred()

## Keeps the selected row inside the three visible rows.
func _scroll_to_cursor() -> void:
	if _stacks.is_empty():
		_scroll.scroll_vertical = 0
		return
	var row_height := int(SLOT_SIZE.y) + SLOT_GAP
	var top := (_cursor / COLUMNS) * row_height
	var view := int(_scroll.custom_minimum_size.y)
	if top < _scroll.scroll_vertical:
		_scroll.scroll_vertical = top
	elif top + SLOT_NUM_OVERHANG + int(SLOT_SIZE.y) > _scroll.scroll_vertical + view:
		_scroll.scroll_vertical = top + SLOT_NUM_OVERHANG + int(SLOT_SIZE.y) - view

func _update_info() -> void:
	_info_card.visible = _tab == Tab.BAG
	_upgrade_card.visible = _tab == Tab.WAREHOUSE
	if _tab == Tab.WAREHOUSE:
		_update_upgrade_card()
	if _tab == Tab.BAG:
		var pending: Dictionary = _snapshot.get("pending_shipment", {})
		var count := ItemRules.total_count(pending)
		var payout := int(ItemRules.shipment_payout(pending)["total"]) if count > 0 else 0
		_info_title.text = tr("%d items in the bin") % count if count > 0 else "The bin is empty"
		_info_note.text = "Pays out tomorrow morning"
		_info_value.visible = count > 0
		_info_value.text = MoneyText.gain(payout)

func _update_upgrade_card() -> void:
	var level := _warehouse_level()
	var size := ItemRules.warehouse_stacks(level)
	var full := level >= ItemRules.max_warehouse_level()
	_upgrade_chips.visible = not full
	for child in _upgrade_chips.get_children():
		_upgrade_chips.remove_child(child)
		child.queue_free()
	if full:
		_upgrade_caption.text = tr("FULL SIZE")
		_upgrade_title.text = tr("Warehouse %d stacks") % size
		return
	_upgrade_caption.text = tr("NEXT SIZE · BUILD AT THE WORKBENCH")
	_upgrade_title.text = tr("Warehouse %d → %d stacks") % [
		size, ItemRules.warehouse_stacks(level + 1),
	]
	for chip in UiStyle.need_chips(
		&"warehouse_shelves", _store(Tab.BAG), _store(Tab.WAREHOUSE),
		int(_snapshot.get("money", 0)), level, 18,
	):
		_upgrade_chips.add_child(chip)

func _update_detail() -> void:
	var stack := selected_stack()
	var empty := stack.is_empty()
	_detail_chips.visible = not empty
	_detail_action_row.visible = not empty
	_detail_type_chip.visible = not empty
	if empty:
		_detail_title.text = "Bag" if _tab == Tab.BAG else "Warehouse"
		_detail_description.text = (
			"Harvests and seeds land here." if _tab == Tab.BAG else "Send items here from the Bag tab."
		)
		_detail_favourite_chip.visible = false
		_detail_store_chip.visible = false
		return
	var item_id: StringName = stack["item"]
	var type := ItemRules.type_of(item_id)
	_detail_title.text = _item_name(item_id)
	_detail_type.text = ItemRules.TYPE_NAMES[type]
	_detail_type.add_theme_color_override("font_color", TYPE_INKS[type])
	_detail_type_chip.add_theme_stylebox_override(
		"panel", UiStyle.card(TYPE_FILLS[type], UiStyle.PILL_RADIUS, [10, 3, 10, 3], false)
	)
	_detail_description.text = ItemRules.note(item_id)
	# A crop shows its fan, or where to reorder it when nobody favours it;
	# a hills material shows neither.
	var kind := ItemRules.crop_for(item_id)
	var favourite := VillagerRules.favourite_villager_for_crop(kind) if kind >= 0 else -1
	_detail_favourite_chip.visible = favourite >= 0
	_detail_favourite.text = (
		tr("%s's favourite") % tr(VillagerRules.display_name(favourite)) if favourite >= 0 else ""
	)
	_detail_store_chip.visible = kind >= 0 and favourite < 0
	if kind >= 0:
		UiStyle.set_store_tag(_detail_store_chip, CatalogRules.store_for(CatalogRules.seed_item(kind)))
	_fill_chips(_detail_chips, item_id, true)
	var transfer := _transfer_state(item_id)
	UiStyle.set_primary_action(_action_button, String(transfer["text"]), bool(transfer["enabled"]))
	_action_note.text = String(transfer["note"])
	_action_note.visible = _action_note.text != ""

func _update_sheet() -> void:
	_scrim.visible = _sheet_open
	_sheet.visible = _sheet_open
	if not _sheet_open:
		return
	var item_id := _sheet_item
	var maximum := _max_quantity(item_id)
	_quantity = clampi(_quantity, 1, maxi(1, maximum))
	_sheet_icon.texture = load(ItemRules.icon_path(item_id)) as Texture2D
	_sheet_tile_box.bg_color = TYPE_FILLS[ItemRules.type_of(item_id)]
	_sheet_name.text = _item_name(item_id)
	_fill_chips(_sheet_chips, item_id, false)
	_quantity_label.text = "×%d" % _quantity
	_minus.disabled = _quantity <= 1
	_plus.disabled = _quantity >= maximum
	_max.disabled = _plus.disabled
	_max_caption.text = tr("all %d") % maximum
	# Each meter shows its stacks now and after the move.
	var source := _store(_tab)
	var target := _store(_other(_tab))
	var after := {
		_tab: ItemRules.removed(source, item_id, mini(_quantity, ItemRules.count_in(source, item_id))),
		_other(_tab): ItemRules.added(target, item_id, _quantity),
	}
	for tab in Tab.size():
		var meter: Dictionary = _sheet_meters[tab]
		var used_after := ItemRules.stacks_used(after[tab])
		var limit := _limit(tab)
		(meter["bar"] as HudChrome.Bar).set_value(
			float(used_after) / float(limit), UiStyle.gradient_texture([UiStyle.ACCENT, UiStyle.ACCENT])
		)
		(meter["value"] as Label).text = "%d → %d / %d" % [_used(tab), used_after, limit]
	var caption := (
		tr("Send %d to warehouse") % _quantity if _tab == Tab.BAG else tr("Bring %d to bag") % _quantity
	)
	UiStyle.set_primary_action(_confirm_button, caption, bool(_transfer_state(item_id)["enabled"]))
