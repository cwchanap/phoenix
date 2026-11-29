class_name KumoMartPanel
extends Control
## Kumo Mart, the online-shop phone app (HPA-1337). Browse is a picture grid
## of the online-only catalog (one shelf per kind), one facts row for the
## selected tile, and one parcel bar. Enter opens a bottom-sheet order sheet
## for that item, and Enter there orders; seeds (HPA-1339) step a quantity
## there with A/D and M. Code-built on PhoneFrame like Bag;
## the panel owns selection and the sheet only. GameHud owns the modal and
## WorldShell sends the order to the session.

signal order_requested(item_id: StringName, quantity: int)
signal close_requested

const COLUMNS := 3
const TILE_SIZE := Vector2(148, 140)
const PARCEL_BAR_HEIGHT := 64
const FACTS_HEIGHT := 64
const SEEDS_ICON := preload("res://assets/ui/icons/seeds.png")
const TOOLS_ICON := preload("res://assets/ui/icons/hoe.png")
const COIN_ICON := preload("res://assets/ui/icons/coin.png")
const BAG_ICON := preload("res://assets/ui/icons/bag.png")
const WARNING_ICON := preload("res://assets/ui/icons/warning.png")
const PARCEL_ICON := preload("res://assets/ui/icons/parcel.png")
const MOON_ICON := preload("res://assets/ui/icons/moon.png")
const SHELF_FILL := Color("fff6f5")
const RECEIPT_FILL := Color("f6f9ff")
const RECEIPT_RULE := Color("d6e4ff")
const DONE_ICON := Color(1.0, 1.0, 1.0, 0.55)
const SCRIM := Color(UiStyle.INK, 0.46)

var _snapshot: Dictionary = {}
## Browse rows: each shelf's items, three to a row, seeds before tools.
var _grid: Array[Array] = []
var _row := 0
var _column := 0
var _sheet_item: StringName = &""
## The order sheet's seed quantity; tools always order one.
var _quantity := 1
var _frame: PhoneFrame
var _wallet: Label
var _tiles: Dictionary = {}
var _facts_icon: TextureRect
var _facts_chips: HBoxContainer
var _parcel_box: StyleBoxFlat
var _parcel_tile_box: StyleBoxFlat
var _parcel_tile_icon: TextureRect
var _parcel_open: HBoxContainer
var _parcel_kicker: Label
var _parcel_empty: Label
var _parcel_slots: Dictionary = {}
var _parcel_chip: PanelContainer
var _parcel_chip_label: Label
var _parcel_closed: Label
var _buy_button: Button
var _scrim: Panel
var _sheet: PanelContainer
var _sheet_icon: TextureRect
var _sheet_name: Label
var _sheet_chips: HFlowContainer
var _receipt_item: Label
var _receipt_item_value: Label
var _receipt_delivery: HBoxContainer
var _receipt_total: Label
var _order_button: Button
var _stepper: HBoxContainer
var _quantity_label: Label
var _minus: Button
var _plus: Button
var _max: Button
var _quantity_keys: HBoxContainer

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	visible = false
	_update_view()

func open_panel(snapshot: Dictionary) -> void:
	_row = 0
	_column = 0
	_sheet_item = &""
	present(snapshot)
	visible = true

func present(snapshot: Dictionary) -> void:
	_snapshot = snapshot.duplicate(true)
	_update_view()

## GameHud.render() supplies the session clock already formatted.
func set_status_time(time_text: String) -> void:
	_frame.set_status_time(time_text)

func status_time_text() -> String:
	return _frame.status_time_text()

func selected_item() -> StringName:
	return _grid[_row][_column] if not _grid.is_empty() else &""

func is_sheet_open() -> bool:
	return _sheet_item != &""

## Opens the order sheet for the selected tile when it can be ordered.
func open_sheet() -> void:
	var item_id := selected_item()
	if item_id == &"" or not bool(_purchase(item_id)["enabled"]):
		return
	_sheet_item = item_id
	_quantity = 1
	_update_view()

func close_sheet() -> void:
	_sheet_item = &""
	_update_view()

## GameHud calls this once the session accepted the order: back to the grid.
func order_placed() -> void:
	close_sheet()

## Read-only seams for tests.
func buy_text() -> String:
	return _action_text(_buy_button)

func buy_enabled() -> bool:
	return not _buy_button.disabled

func order_text() -> String:
	return _action_text(_order_button)

func wallet_text() -> String:
	return _wallet.text

func tile_state(item_id: StringName) -> Dictionary:
	var tile: Dictionary = _tiles[item_id]
	return {
		"price": (tile["price"] as Label).text,
		"price_red": (tile["price"] as Label).get_theme_color("font_color") == UiStyle.BAD,
		"in_parcel": (tile["parcel_badge"] as Control).visible,
		"parcel_count": (tile["parcel_count"] as Label).text,
		"too_late": (tile["late_flag"] as Control).visible,
		"owned": (tile["owned_badge"] as Control).visible,
		"selected": item_id == selected_item(),
	}

func facts_texts() -> Array[String]:
	return _chip_texts(_facts_chips)

func parcel_state() -> Dictionary:
	var items: Array[StringName] = []
	for item_id in _parcel_slots:
		if (_parcel_slots[item_id]["slot"] as Control).visible:
			items.append(item_id)
	return {
		"open": _parcel_open.visible,
		"kicker": _parcel_kicker.text,
		"empty": _parcel_empty.visible,
		"items": items,
		"chip": _parcel_chip_label.text,
		"closed_text": _parcel_closed.text if _parcel_closed.visible else "",
	}

func selected_quantity() -> int:
	return _quantity

func receipt_state() -> Dictionary:
	return {
		"quantity": _quantity_label.text if _stepper.visible else "",
		"item": _receipt_item.text,
		"item_value": _receipt_item_value.text,
		"delivery": _receipt_delivery.visible,
		"total": _receipt_total.text,
		"chips": _chip_texts(_sheet_chips),
	}

func phone_frame() -> PhoneFrame:
	return _frame

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if is_sheet_open():
		if event.is_action_pressed("ui_cancel"):
			close_sheet()
		elif _is_enter(event):
			_order()
		elif event.is_action_pressed("move_left"):
			_adjust_quantity(-1)
		elif event.is_action_pressed("move_right"):
			_adjust_quantity(1)
		elif event.is_action_pressed("panel_max"):
			_select_max()
		elif not _is_move(event):
			return
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("move_up"):
		_move_row(-1)
	elif event.is_action_pressed("move_down"):
		_move_row(1)
	elif event.is_action_pressed("move_left"):
		_move_column(-1)
	elif event.is_action_pressed("move_right"):
		_move_column(1)
	elif _is_enter(event):
		open_sheet()
	else:
		return
	get_viewport().set_input_as_handled()

## Enter or keypad Enter only, like MarketConfirmPanel: Space is the farming
## key and must never open the sheet or place a nonrefundable order.
static func _is_enter(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if (
		key == null
		or key.ctrl_pressed
		or key.alt_pressed
		or key.shift_pressed
		or key.meta_pressed
	):
		return false
	var code := key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	return code == KEY_ENTER or code == KEY_KP_ENTER

static func _is_move(event: InputEvent) -> bool:
	for action in [&"move_up", &"move_down", &"move_left", &"move_right"]:
		if event.is_action_pressed(action):
			return true
	return false

func _move_row(delta: int) -> void:
	if _grid.is_empty():
		return
	_row = posmod(_row + delta, _grid.size())
	_column = mini(_column, _grid[_row].size() - 1)
	_update_view()

func _move_column(delta: int) -> void:
	if _grid.is_empty():
		return
	_column = posmod(_column + delta, _grid[_row].size())
	_update_view()

func _select(item_id: StringName) -> void:
	for row in _grid.size():
		var column: int = _grid[row].find(item_id)
		if column >= 0:
			_row = row
			_column = column
	_update_view()

func _tile_gui_input(event: InputEvent, item_id: StringName) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if is_sheet_open():
		return
	if item_id == selected_item():
		open_sheet()
	else:
		_select(item_id)

func _scrim_gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		close_sheet()

func _order() -> void:
	if not is_sheet_open() or not bool(_purchase(_sheet_item)["enabled"]):
		return
	order_requested.emit(_sheet_item, _quantity)

func _adjust_quantity(delta: int) -> void:
	if not is_sheet_open() or CatalogRules.is_tool_item(_sheet_item):
		return
	_quantity = clampi(_quantity + delta, 1, _max_quantity(_sheet_item))
	_update_view()

func _select_max() -> void:
	if not is_sheet_open() or CatalogRules.is_tool_item(_sheet_item):
		return
	_quantity = _max_quantity(_sheet_item)
	_update_view()

## The most of a seed the wallet covers, delivery included; at least one so
## the stepper never shows zero (the sheet only opens when one is affordable).
func _max_quantity(item_id: StringName) -> int:
	var fee := CatalogRules.DELIVERY_FEE if _parcel().is_empty() else 0
	return maxi(1, (_money() - fee) / CatalogRules.price(item_id))

## The day's parcel as item id -> quantity.
func _parcel() -> Dictionary:
	return CatalogRules.canonical_parcel(_snapshot.get("parcel", {}))

func _owned(item_id: StringName) -> bool:
	return CatalogRules.canonical_tools(_snapshot.get("owned_tools", [])).has(item_id)

func _money() -> int:
	return int(_snapshot.get("money", 0))

func _day() -> int:
	return int(_snapshot.get("day", 1))

func _total(item_id: StringName, quantity: int = 1) -> int:
	return CatalogRules.order_total(item_id, quantity, _parcel().is_empty())

## Whether the item can be ordered now and what the store button says.
func _purchase(item_id: StringName) -> Dictionary:
	if not CatalogRules.orders_open(_day()):
		return {"enabled": false, "text": tr("Orders closed")}
	if _owned(item_id):
		return {"enabled": false, "text": tr("Owned")}
	# A seed can join a parcel again; a tool comes once.
	if CatalogRules.is_tool_item(item_id) and _parcel().has(item_id):
		return {"enabled": false, "text": tr("Ordered")}
	var total := _total(item_id)
	if _money() < total:
		return {"enabled": false, "text": tr("Need %dG") % total}
	return {"enabled": true, "text": tr("Buy")}

func _build() -> void:
	_frame = UiStyle.phone_mount(self)
	_frame.set_app_header("Kumo Mart", "くもマート", UiStyle.KUMO_HEADER_GRADIENT)
	var chip := PanelContainer.new()
	chip.name = "Wallet"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override(
		"panel",
		UiStyle.card(Color(1.0, 1.0, 1.0, 0.26), UiStyle.PILL_RADIUS, [8, 5, 14, 5], false),
	)
	_frame.app_header_accessory().add_child(chip)
	var wallet_row := UiStyle.hbox(6)
	chip.add_child(wallet_row)
	var coin := UiStyle.icon(COIN_ICON, 22)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wallet_row.add_child(coin)
	_wallet = UiStyle.label("0G", 18, UiStyle.CARD, 900)
	_wallet.name = "Value"
	wallet_row.add_child(_wallet)

	var layout := MarginContainer.new()
	layout.name = "Layout"
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in [["left", 22], ["top", -12], ["right", 22], ["bottom", 0]]:
		layout.add_theme_constant_override("margin_" + side[0], side[1])
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_frame.content_mount().add_child(layout)
	var column := UiStyle.vbox(10)
	column.name = "Column"
	layout.add_child(column)

	var seeds: Array[StringName] = []
	var tools: Array[StringName] = []
	for item_id in CatalogRules.items_for(CatalogRules.Store.KUMO_MART):
		if CatalogRules.is_tool_item(item_id):
			tools.append(item_id)
		else:
			seeds.append(item_id)
	if not seeds.is_empty():
		column.add_child(_shelf("SEEDS", SEEDS_ICON, seeds))
	if not tools.is_empty():
		column.add_child(_shelf("TOOLS", TOOLS_ICON, tools))
	column.add_child(_facts_row())
	column.add_child(_parcel_bar())
	_build_footer()
	_build_sheet()

func _shelf(title: String, icon: Texture2D, items: Array[StringName]) -> PanelContainer:
	var shelf := PanelContainer.new()
	shelf.name = "%sShelf" % title.capitalize()
	shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shelf.add_theme_stylebox_override(
		"panel", UiStyle.card(UiStyle.CARD, 22, [12, 10, 12, 12], false)
	)
	var rows := UiStyle.vbox(8)
	shelf.add_child(rows)
	var heading := UiStyle.hbox(6)
	heading.name = "Heading"
	rows.add_child(heading)
	var heading_icon := UiStyle.icon(icon, 20)
	heading_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(heading_icon)
	var label := UiStyle.label(title, 14, UiStyle.INK_MUTED, 900)
	label.name = "Title"
	heading.add_child(label)
	var grid := GridContainer.new()
	grid.name = "Grid"
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	rows.add_child(grid)
	for start in range(0, items.size(), COLUMNS):
		_grid.append(items.slice(start, start + COLUMNS))
	for item_id in items:
		grid.add_child(_tile(item_id))
	return shelf

func _tile(item_id: StringName) -> Panel:
	var tile := Panel.new()
	tile.name = "Tile_%s" % item_id
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tile.custom_minimum_size = TILE_SIZE
	tile.gui_input.connect(_tile_gui_input.bind(item_id))
	var box := UiStyle.card(SHELF_FILL, 18, [0, 0, 0, 0], false)
	box.set_border_width_all(2)
	tile.add_theme_stylebox_override("panel", box)
	var column := UiStyle.vbox(4)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	tile.add_child(column)
	var icon := UiStyle.icon(load(CatalogRules.icon_path(item_id)) as Texture2D, 64)
	icon.name = "Icon"
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(icon)
	var item_name := UiStyle.label(CatalogRules.display_name(item_id), 17, UiStyle.INK, 800)
	item_name.name = "Name"
	item_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(item_name)
	var price := UiStyle.label("%dG" % CatalogRules.price(item_id), 21, UiStyle.INK, 900)
	price.name = "Price"
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(price)
	var parcel_badge := _parcel_badge()
	tile.add_child(parcel_badge)
	var late_flag := _late_flag()
	tile.add_child(late_flag)
	var owned_badge := _badge(UiStyle.LEAF)
	owned_badge.name = "OwnedBadge"
	var check := Control.new()
	check.name = "Check"
	check.mouse_filter = Control.MOUSE_FILTER_IGNORE
	check.set_anchors_preset(Control.PRESET_FULL_RECT)
	check.draw.connect(func() -> void:
		check.draw_polyline(
			PackedVector2Array([Vector2(7, 13.5), Vector2(11.5, 18), Vector2(19, 8.5)]),
			UiStyle.CARD,
			3.0,
			true,
		)
	)
	owned_badge.add_child(check)
	tile.add_child(owned_badge)
	_tiles[item_id] = {
		"box": box,
		"icon": icon,
		"name": item_name,
		"price": price,
		"parcel_badge": parcel_badge,
		"parcel_count": parcel_badge.find_child("Count", true, false),
		"late_flag": late_flag,
		"owned_badge": owned_badge,
	}
	return tile

## The blue parcel badge at a tile's top right: a round parcel for a tool, a
## pill with the count ("+6") for seeds in tomorrow's parcel.
func _parcel_badge() -> PanelContainer:
	var badge := PanelContainer.new()
	badge.name = "ParcelBadge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.anchor_left = 1.0
	badge.anchor_right = 1.0
	badge.offset_top = 7.0
	badge.offset_right = -7.0
	badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var box := UiStyle.card(UiStyle.BLUE, 13, [5, 5, 5, 5], false)
	box.shadow_color = Color(UiStyle.KUMO_INK, 0.3)
	box.shadow_size = 4
	box.shadow_offset = Vector2(0, 2)
	badge.add_theme_stylebox_override("panel", box)
	var row := UiStyle.hbox(3)
	row.name = "Row"
	badge.add_child(row)
	var icon := UiStyle.icon(PARCEL_ICON, 16)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var count := UiStyle.label("", 14, UiStyle.CARD, 900)
	count.name = "Count"
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(count)
	badge.visible = false
	return badge

## The amber flag at a tile's top left: this seed can no longer ripen.
func _late_flag() -> Panel:
	var flag := Panel.new()
	flag.name = "LateFlag"
	flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flag.size = Vector2(32, 32)
	flag.position = Vector2(6, 6)
	var box := UiStyle.card(UiStyle.SUN, 16, [0, 0, 0, 0], false)
	box.shadow_color = Color(UiStyle.WARN_INK, 0.25)
	box.shadow_size = 6
	box.shadow_offset = Vector2(0, 2)
	flag.add_theme_stylebox_override("panel", box)
	var icon := UiStyle.icon(WARNING_ICON, 24)
	icon.position = Vector2(4, 4)
	icon.size = Vector2(24, 24)
	flag.add_child(icon)
	flag.visible = false
	return flag

func _badge(fill: Color) -> Panel:
	var badge := Panel.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size = Vector2(26, 26)
	badge.position = Vector2(TILE_SIZE.x - 33.0, 7.0)
	var box := UiStyle.card(fill, 13, [0, 0, 0, 0], false)
	box.shadow_color = Color(UiStyle.KUMO_INK, 0.3)
	box.shadow_size = 4
	box.shadow_offset = Vector2(0, 2)
	badge.add_theme_stylebox_override("panel", box)
	badge.visible = false
	return badge

func _facts_row() -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "Facts"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(0, FACTS_HEIGHT)
	card.add_theme_stylebox_override(
		"panel", UiStyle.card(UiStyle.CARD, 22, [12, 10, 12, 10], false)
	)
	var row := UiStyle.hbox(8)
	row.name = "Row"
	card.add_child(row)
	var selected := PanelContainer.new()
	selected.name = "Selected"
	selected.mouse_filter = Control.MOUSE_FILTER_IGNORE
	selected.custom_minimum_size = Vector2(44, 44)
	selected.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	selected.add_theme_stylebox_override(
		"panel",
		UiStyle.outlined(UiStyle.card(UiStyle.KUMO_SOFT, 14, [0, 0, 0, 0], false), UiStyle.BLUE, 2),
	)
	row.add_child(selected)
	_facts_icon = UiStyle.icon(null, 32)
	_facts_icon.name = "Icon"
	selected.add_child(_facts_icon)
	_facts_chips = UiStyle.hbox(8)
	_facts_chips.name = "Chips"
	_facts_chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_facts_chips)
	return card

func _fact_chip(icon: Texture2D, text_value: String, late: bool = false) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.name = "LateChip" if late else "Chip"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.custom_minimum_size = Vector2(0, 40)
	chip.add_theme_stylebox_override(
		"panel", UiStyle.card(UiStyle.WARN if late else UiStyle.SOFT, 14, [8, 0, 14, 0], false)
	)
	var row := UiStyle.hbox(7)
	chip.add_child(row)
	var chip_icon := UiStyle.icon(icon, 26)
	chip_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(chip_icon)
	var text := UiStyle.label(text_value, 17, UiStyle.WARN_INK if late else UiStyle.INK, 800)
	text.name = "Text"
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	return chip

## The selected item's facts as icon-and-number chips. A seed shows its
## nights, then either its sale price (and, browsing, how many are held) or
## the amber warning once it can no longer ripen this season.
func _fill_fact_chips(row: Container, item_id: StringName, with_held: bool) -> void:
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	var crop := CatalogRules.crop_for(item_id)
	if crop >= 0:
		row.add_child(_fact_chip(MOON_ICON, tr("%d nights") % GameRules.growth_nights(crop)))
		if CatalogRules.too_late_to_harvest(item_id, _day()):
			row.add_child(_fact_chip(WARNING_ICON, tr("Too late to harvest"), true))
			return
		row.add_child(_fact_chip(COIN_ICON, tr("Sells %dG") % GameRules.sale_value(crop)))
		if with_held:
			var seeds: Dictionary = _snapshot.get("seeds", {})
			var held := int(seeds.get(GameRules.crop_key(crop), 0))
			row.add_child(_fact_chip(SEEDS_ICON, tr("%d held") % held))
		return
	var entry := CatalogRules.item(item_id)
	var change := CatalogRules.tool_change(item_id)
	row.add_child(_fact_chip(
		load(String(entry["fact_icon"])) as Texture2D,
		tr(String(entry["fact"])) % [int(change["from"]), int(change["to"])],
	))
	row.add_child(_fact_chip(BAG_ICON, tr("One only")))

func _chip_texts(row: Container) -> Array[String]:
	var result: Array[String] = []
	for chip in row.get_children():
		if chip.is_queued_for_deletion():
			continue
		result.append((chip.find_child("Text", true, false) as Label).text)
	return result

func _parcel_bar() -> PanelContainer:
	var bar := PanelContainer.new()
	bar.name = "ParcelBar"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(0, PARCEL_BAR_HEIGHT)
	_parcel_box = UiStyle.card(UiStyle.CARD, 22, [12, 10, 12, 10], false)
	bar.add_theme_stylebox_override("panel", _parcel_box)
	var row := UiStyle.hbox(10)
	row.name = "Row"
	bar.add_child(row)
	var tile := PanelContainer.new()
	tile.name = "Tile"
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.custom_minimum_size = Vector2(40, 40)
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_parcel_tile_box = UiStyle.card(UiStyle.SKY, 12, [0, 0, 0, 0], false)
	tile.add_theme_stylebox_override("panel", _parcel_tile_box)
	row.add_child(tile)
	_parcel_tile_icon = UiStyle.icon(PARCEL_ICON, 30)
	_parcel_tile_icon.name = "Icon"
	tile.add_child(_parcel_tile_icon)

	# Five kinds fit one row: 38 px slots, tight gaps (HPA-1339).
	_parcel_open = UiStyle.hbox(8)
	_parcel_open.name = "Open"
	_parcel_open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_parcel_open)
	var when := UiStyle.vbox(0)
	when.name = "When"
	when.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_parcel_open.add_child(when)
	_parcel_kicker = UiStyle.label("", 12, UiStyle.KUMO_INK, 900)
	_parcel_kicker.name = "Kicker"
	when.add_child(_parcel_kicker)
	var time := UiStyle.label(GameRules.format_time(GameRules.DAY_START_MINUTES), 17, UiStyle.INK, 900)
	time.name = "Time"
	when.add_child(time)
	_parcel_empty = UiStyle.label("Empty", 16, UiStyle.INK_MUTED, 800)
	_parcel_empty.name = "Empty"
	_parcel_empty.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_parcel_open.add_child(_parcel_empty)
	var inside := UiStyle.hbox(4)
	inside.name = "Inside"
	inside.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_parcel_open.add_child(inside)
	for item_id in CatalogRules.items_for(CatalogRules.Store.KUMO_MART):
		inside.add_child(_parcel_slot(item_id))
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_parcel_open.add_child(spacer)
	_parcel_chip = PanelContainer.new()
	_parcel_chip.name = "Chip"
	_parcel_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_parcel_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_parcel_open.add_child(_parcel_chip)
	_parcel_chip_label = UiStyle.label("", 14, UiStyle.INK_MUTED, 900)
	_parcel_chip_label.name = "Text"
	_parcel_chip.add_child(_parcel_chip_label)

	_parcel_closed = UiStyle.label("Season ends today", 17, UiStyle.WARN_INK, 900)
	_parcel_closed.name = "Closed"
	_parcel_closed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_parcel_closed.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_parcel_closed)
	return bar

func _parcel_slot(item_id: StringName) -> PanelContainer:
	var slot := PanelContainer.new()
	slot.name = "Slot_%s" % item_id
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.custom_minimum_size = Vector2(38, 38)
	slot.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.SOFT, 10, [0, 0, 0, 0], false))
	slot.add_child(UiStyle.icon(load(CatalogRules.icon_path(item_id)) as Texture2D, 30))
	var count := UiStyle.label("", 14, UiStyle.INK, 900)
	count.name = "Count"
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	count.size_flags_horizontal = Control.SIZE_SHRINK_END
	count.size_flags_vertical = Control.SIZE_SHRINK_END
	slot.add_child(count)
	_parcel_slots[item_id] = {"slot": slot, "count": count}
	return slot

func _build_footer() -> void:
	var footer := _frame.footer_mount()
	var column := UiStyle.vbox(10)
	column.name = "Column"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(column)
	_buy_button = UiStyle.primary_action("Enter", "Buy", UiStyle.KUMO_ACTION_GRADIENT)
	_buy_button.name = "BuyButton"
	_buy_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_buy_button.pressed.connect(open_sheet)
	column.add_child(_buy_button)
	var keys := UiStyle.hbox(4)
	keys.name = "Keys"
	column.add_child(keys)
	for key in ["W", "A", "S", "D"]:
		var cap := UiStyle.keycap(key, true)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		keys.add_child(cap)
	var move := UiStyle.label("move", 15, UiStyle.INK_MUTED, 800)
	move.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	keys.add_child(move)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keys.add_child(spacer)
	var close_button := UiStyle.hit_button(UiStyle.key_hint("K", "close"))
	close_button.name = "CloseButton"
	close_button.pressed.connect(close_requested.emit)
	keys.add_child(close_button)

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
	var column := UiStyle.vbox(14)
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
	hero_tile.custom_minimum_size = Vector2(132, 132)
	hero_tile.add_theme_stylebox_override(
		"panel", UiStyle.card(UiStyle.KUMO_SOFT, 28, [0, 0, 0, 0], false)
	)
	hero.add_child(hero_tile)
	_sheet_icon = UiStyle.icon(null, 128)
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
	# Wraps so the long "Too late to harvest" chip never widens the sheet.
	_sheet_chips = HFlowContainer.new()
	_sheet_chips.add_theme_constant_override("h_separation", 8)
	_sheet_chips.add_theme_constant_override("v_separation", 8)
	_sheet_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_chips.name = "Chips"
	hero_text.add_child(_sheet_chips)
	column.add_child(_build_stepper())

	var receipt := PanelContainer.new()
	receipt.name = "Receipt"
	receipt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	receipt.add_theme_stylebox_override(
		"panel", UiStyle.card(RECEIPT_FILL, 20, [18, 12, 18, 12], false)
	)
	column.add_child(receipt)
	var lines := UiStyle.vbox(6)
	receipt.add_child(lines)
	var item_line := _receipt_line("")
	item_line.name = "ItemLine"
	lines.add_child(item_line)
	_receipt_item = item_line.get_node("Caption") as Label
	_receipt_item_value = item_line.get_node("Value") as Label
	_receipt_delivery = _receipt_line("Delivery")
	_receipt_delivery.name = "DeliveryLine"
	(_receipt_delivery.get_node("Value") as Label).text = "%dG" % CatalogRules.DELIVERY_FEE
	lines.add_child(_receipt_delivery)
	var rule := ColorRect.new()
	rule.name = "Rule"
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.color = RECEIPT_RULE
	rule.custom_minimum_size = Vector2(0, 2)
	lines.add_child(rule)
	var total_line := UiStyle.hbox(8)
	total_line.name = "TotalLine"
	lines.add_child(total_line)
	var total_caption := UiStyle.label("TOTAL", 18, UiStyle.INK, 900)
	total_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	total_caption.size_flags_vertical = Control.SIZE_SHRINK_END
	total_line.add_child(total_caption)
	_receipt_total = UiStyle.label("", 34, UiStyle.KUMO_INK, 900)
	_receipt_total.name = "Total"
	total_line.add_child(_receipt_total)

	var eta := UiStyle.hbox(8)
	eta.name = "Eta"
	eta.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(eta)
	var eta_icon := UiStyle.icon(PARCEL_ICON, 24)
	eta_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eta.add_child(eta_icon)
	var eta_text := UiStyle.label("Tomorrow 06:00", 17, UiStyle.INK_MUTED, 800)
	eta_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eta.add_child(eta_text)

	_order_button = UiStyle.primary_action("Enter", "", UiStyle.KUMO_ACTION_GRADIENT)
	_order_button.name = "OrderButton"
	_order_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_order_button.pressed.connect(_order)
	column.add_child(_order_button)

	var keys := UiStyle.hbox(4)
	keys.name = "Keys"
	column.add_child(keys)
	_quantity_keys = UiStyle.hbox(4)
	_quantity_keys.name = "QuantityKeys"
	keys.add_child(_quantity_keys)
	for key in ["A", "D"]:
		var cap := UiStyle.keycap(key, true)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_quantity_keys.add_child(cap)
	var quantity_caption := UiStyle.label("quantity", 15, UiStyle.INK_MUTED, 800)
	quantity_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_quantity_keys.add_child(quantity_caption)
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size = Vector2(10, 0)
	_quantity_keys.add_child(gap)
	_quantity_keys.add_child(UiStyle.key_hint("M", "max"))
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keys.add_child(spacer)
	var back := UiStyle.hit_button(UiStyle.key_hint("Esc", "back"))
	back.name = "BackButton"
	back.pressed.connect(close_sheet)
	keys.add_child(back)

## The seed quantity stepper: − (A), the count, + (D) and max (M).
func _build_stepper() -> HBoxContainer:
	_stepper = UiStyle.hbox(14)
	_stepper.name = "Stepper"
	_stepper.alignment = BoxContainer.ALIGNMENT_CENTER
	_minus = _step_button("−", "A")
	_minus.pressed.connect(_adjust_quantity.bind(-1))
	_stepper.add_child(_minus.get_parent())
	var pill := PanelContainer.new()
	pill.name = "Quantity"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.custom_minimum_size = Vector2(120, 64)
	pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var box := UiStyle.card(UiStyle.CARD, 20, [10, 0, 10, 0], false)
	box.border_color = UiStyle.BLUE
	box.set_border_width_all(3)
	pill.add_theme_stylebox_override("panel", box)
	_stepper.add_child(pill)
	_quantity_label = UiStyle.label("×1", 34, UiStyle.KUMO_INK, 900)
	_quantity_label.name = "Value"
	_quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quantity_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pill.add_child(_quantity_label)
	_plus = _step_button("+", "D")
	_plus.pressed.connect(_adjust_quantity.bind(1))
	_stepper.add_child(_plus.get_parent())
	_max = UiStyle.max_button("max")
	_max.custom_minimum_size = Vector2(0, 56)
	_max.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_max.pressed.connect(_select_max)
	_stepper.add_child(_max)
	return _stepper

## A 56 px stepper key with its keycap hint underneath.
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

func _receipt_line(caption_text: String) -> HBoxContainer:
	var line := UiStyle.hbox(8)
	var caption := UiStyle.label(caption_text, 18, UiStyle.INK_MUTED, 800)
	caption.name = "Caption"
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(caption)
	var value := UiStyle.label("", 18, UiStyle.INK, 900)
	value.name = "Value"
	line.add_child(value)
	return line

func _update_view() -> void:
	if _frame == null:
		return
	_wallet.text = "%dG" % _money()
	var parcel := _parcel()
	var open := CatalogRules.orders_open(_day())
	for item_id in _tiles:
		var tile: Dictionary = _tiles[item_id]
		var selected: bool = item_id == selected_item()
		var owned := _owned(item_id)
		var ordered := parcel.has(item_id)
		var is_tool := CatalogRules.is_tool_item(item_id)
		# A tool comes once; seeds stay orderable while they are in the parcel.
		var done := owned or (is_tool and ordered)
		# The closed day keeps tiles full strength: only the button is off.
		var short := open and not done and _money() < _total(item_id)
		var box := tile["box"] as StyleBoxFlat
		box.bg_color = UiStyle.KUMO_SOFT if selected else SHELF_FILL
		box.border_color = UiStyle.BLUE if selected else Color(1.0, 1.0, 1.0, 0.0)
		box.shadow_color = Color(UiStyle.BLUE, 0.16) if selected else Color(0, 0, 0, 0)
		box.shadow_size = 4 if selected else 0
		(tile["name"] as Label).add_theme_color_override(
			"font_color", UiStyle.KUMO_INK if selected else UiStyle.INK
		)
		(tile["price"] as Label).add_theme_color_override(
			"font_color", UiStyle.BAD if short else UiStyle.INK
		)
		(tile["icon"] as TextureRect).modulate = DONE_ICON if done else Color.WHITE
		(tile["parcel_badge"] as Control).visible = ordered
		var count := tile["parcel_count"] as Label
		count.visible = ordered and not is_tool
		count.text = "+%d" % int(parcel.get(item_id, 0)) if count.visible else ""
		(tile["late_flag"] as Control).visible = CatalogRules.too_late_to_harvest(item_id, _day())
		(tile["owned_badge"] as Control).visible = owned
	_update_facts()
	_update_parcel(parcel)
	var purchase := _purchase(selected_item())
	_set_action(_buy_button, String(purchase["text"]), bool(purchase["enabled"]))
	_update_sheet(parcel)

func _update_facts() -> void:
	var item_id := selected_item()
	_facts_icon.texture = load(CatalogRules.icon_path(item_id)) as Texture2D
	_fill_fact_chips(_facts_chips, item_id, true)

func _update_parcel(parcel: Dictionary) -> void:
	var open := CatalogRules.orders_open(_day())
	_parcel_open.visible = open
	_parcel_closed.visible = not open
	_parcel_box.bg_color = UiStyle.CARD if open else UiStyle.WARN
	_parcel_tile_box.bg_color = UiStyle.SKY if open else UiStyle.SUN
	_parcel_tile_icon.texture = PARCEL_ICON if open else WARNING_ICON
	_parcel_kicker.text = (
		"LAST PARCEL" if CatalogRules.is_last_parcel_day(_day()) else "TOMORROW"
	)
	_parcel_empty.visible = parcel.is_empty()
	for item_id in _parcel_slots:
		var slot: Dictionary = _parcel_slots[item_id]
		var quantity := int(parcel.get(item_id, 0))
		(slot["slot"] as Control).visible = quantity > 0
		(slot["count"] as Label).text = "%d" % quantity if quantity > 1 else ""
	var chip_box: StyleBoxFlat
	if parcel.is_empty():
		_parcel_chip_label.text = tr("%dG delivery") % CatalogRules.DELIVERY_FEE
		_parcel_chip_label.add_theme_color_override("font_color", UiStyle.INK_MUTED)
		chip_box = UiStyle.card(UiStyle.SOFT, UiStyle.PILL_RADIUS, [12, 4, 12, 4], false)
	else:
		_parcel_chip_label.text = tr("Paid %dG") % CatalogRules.parcel_paid(parcel)
		_parcel_chip_label.add_theme_color_override("font_color", UiStyle.LEAF_DEEP)
		chip_box = UiStyle.card(UiStyle.MINT, UiStyle.PILL_RADIUS, [12, 4, 12, 4], false)
	_parcel_chip.add_theme_stylebox_override("panel", chip_box)

func _update_sheet(parcel: Dictionary) -> void:
	var open := is_sheet_open()
	_scrim.visible = open
	_sheet.visible = open
	if not open:
		return
	var item_id := _sheet_item
	_sheet_icon.texture = load(CatalogRules.icon_path(item_id)) as Texture2D
	_sheet_name.text = CatalogRules.display_name(item_id)
	_fill_fact_chips(_sheet_chips, item_id, false)
	var is_tool := CatalogRules.is_tool_item(item_id)
	if is_tool:
		_quantity = 1
	else:
		_quantity = clampi(_quantity, 1, _max_quantity(item_id))
	_stepper.visible = not is_tool
	_quantity_keys.visible = not is_tool
	_quantity_label.text = "×%d" % _quantity
	_minus.disabled = _quantity <= 1
	_plus.disabled = _quantity >= _max_quantity(item_id)
	_max.disabled = _plus.disabled
	var price := CatalogRules.price(item_id)
	_receipt_item.text = (
		CatalogRules.display_name(item_id)
		if is_tool
		else "%dG × %d" % [price, _quantity]
	)
	_receipt_item_value.text = "%dG" % (price * _quantity)
	_receipt_delivery.visible = parcel.is_empty()
	var total := _total(item_id, _quantity)
	_receipt_total.text = "%dG" % total
	var purchase := _purchase(item_id)
	_set_action(_order_button, tr("Order · %dG") % total, bool(purchase["enabled"]))

## Paints a primary pill on or off: off is the flat grey of the mockup.
func _set_action(button: Button, text_value: String, enabled: bool) -> void:
	button.disabled = not enabled
	var pill := button.get_node("Pill") as Control
	(pill.get_node("Gradient") as TextureRect).texture = UiStyle.gradient_texture(
		UiStyle.KUMO_ACTION_GRADIENT if enabled else UiStyle.OFF_GRADIENT
	)
	var text := pill.find_child("Text", true, false) as Label
	text.text = text_value
	text.add_theme_color_override("font_color", UiStyle.CARD if enabled else UiStyle.OFF_INK)
	var key := pill.find_child("Key", true, false) as PanelContainer
	var key_box := key.get_theme_stylebox("panel") as StyleBoxFlat
	key_box.bg_color = Color(1.0, 1.0, 1.0, 0.22) if enabled else UiStyle.CARD
	(key.get_child(0) as Label).add_theme_color_override(
		"font_color", UiStyle.CARD if enabled else UiStyle.OFF_INK
	)

func _action_text(button: Button) -> String:
	return ((button.get_node("Pill") as Control).find_child("Text", true, false) as Label).text
