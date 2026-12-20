class_name ShippingPanel
extends Control

## The shipping bin: one row per sellable item the bag holds, the crops
## then the workbench goods (HPA-1274), in ItemRules order.

signal ship_requested(item_id: StringName, quantity: int)
signal close_requested

const SHIPPING_ICON := preload("res://assets/ui/icons/shipping.png")
const WARNING_ICON := preload("res://assets/ui/icons/warning.png")
const COIN_ICON := preload("res://assets/ui/icons/coin.png")
const DIMMED := Color(1.0, 1.0, 1.0, 0.45)
## Rows show only the sellable items in the bag (HPA-1272), six at a time;
## W/S scrolls the rest into view.
const ROW_HEIGHT := 100
const ROW_GAP := 10
const VISIBLE_ROWS := 6

var _snapshot: Dictionary = {}
var _items: Array[StringName] = ItemRules.sellable_ids()
var _selected_item: StringName = &"turnip"
var _quantity := 1
var _sub: Label
var _pending: Label
var _action: Label
var _action_button: Button
var _warning: PanelContainer
var _warning_text: Label
var _rows: Array[Dictionary] = []
var _row_boxes: Array[StyleBoxFlat] = []
var _scroll: ScrollContainer
var _empty: Label

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_update_rows()

func open_panel(snapshot: Dictionary) -> void:
	_snapshot = snapshot.duplicate(true)
	var held := _held_items()
	_selected_item = held[0] if not held.is_empty() else _items[0]
	_quantity = 1
	present(snapshot)
	visible = true

func present(snapshot: Dictionary) -> void:
	_snapshot = snapshot.duplicate(true)
	_quantity = _clamped_quantity(_quantity)
	_update_rows()

func selected_item() -> StringName:
	return _selected_item

func selected_quantity() -> int:
	return _quantity

func selected_action_text() -> String:
	return _action.text

func stepper_button(row_index: int, part: StringName) -> Button:
	return _rows[row_index][part] as Button

func market_warning_visible() -> bool:
	return _warning.visible

func market_warning_text() -> String:
	return _warning_text.text

## The items with a row on screen, top to bottom.
func shown_items() -> Array[StringName]:
	var held := _held_items()
	var result: Array[StringName] = []
	for item_id in _items:
		if held.has(item_id) or (not held.is_empty() and item_id == _selected_item):
			result.append(item_id)
	return result

func _held_items() -> Array[StringName]:
	var result: Array[StringName] = []
	for item_id in _items:
		if _max_quantity(item_id) > 0:
			result.append(item_id)
	return result

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("move_up"):
		_select_item(-1)
	elif event.is_action_pressed("move_down"):
		_select_item(1)
	elif event.is_action_pressed("move_left"):
		_adjust_quantity(-1)
	elif event.is_action_pressed("move_right"):
		_adjust_quantity(1)
	elif event.is_action_pressed("panel_max"):
		_select_max()
	elif event.is_action_pressed("ui_accept"):
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null and is_ancestor_of(owner):
			return
		_deposit()
	else:
		return
	get_viewport().set_input_as_handled()

func _select_item(delta: int) -> void:
	var shown := shown_items()
	if shown.is_empty():
		return
	_choose_item(shown[posmod(shown.find(_selected_item) + delta, shown.size())])

func _choose_item(item_id: StringName) -> void:
	_selected_item = item_id
	_quantity = _clamped_quantity(_quantity)
	_update_rows()

func _row_gui_input(event: InputEvent, index: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_choose_item(_items[index])

func _adjust_quantity(delta: int) -> void:
	_quantity = clampi(_quantity + delta, 0, _max_quantity(_selected_item))
	_update_rows()

func _select_max() -> void:
	_quantity = _max_quantity(_selected_item)
	_update_rows()

func _deposit() -> void:
	if _quantity <= 0:
		return
	ship_requested.emit(_selected_item, _quantity)

func _clamped_quantity(quantity: int) -> int:
	return clampi(quantity, 0, _max_quantity(_selected_item))

func _max_quantity(item_id: StringName) -> int:
	return ItemRules.count_in(_snapshot.get("bag", {}), item_id)

func _pending_value() -> int:
	return int(ItemRules.shipment_payout(_snapshot.get("pending_shipment", {}))["total"])

func _build() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(UiStyle.INK, 0.5)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var card := PanelContainer.new()
	card.name = "Card"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(1040, 0)
	card.add_theme_stylebox_override(
		"panel", UiStyle.card(UiStyle.HUD_CARD, 30, [0, 0, 0, 0])
	)
	center.add_child(card)
	var column := UiStyle.vbox(0)
	column.name = "Column"
	card.add_child(column)
	column.add_child(_header())
	var body := MarginContainer.new()
	body.name = "Body"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in [["left", 32], ["top", 20], ["right", 32], ["bottom", 24]]:
		body.add_theme_constant_override("margin_" + side[0], side[1])
	column.add_child(body)
	var content := UiStyle.vbox(10)
	content.name = "Content"
	body.add_child(content)
	_warning = _warning_card()
	content.add_child(_warning)
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	content.add_child(_scroll)
	var rows := UiStyle.vbox(ROW_GAP)
	rows.name = "Rows"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(rows)
	for index in _items.size():
		rows.add_child(_row(index))
	_empty = UiStyle.label("Nothing to ship in the bag.", 20, UiStyle.INK_MUTED, 700)
	_empty.name = "Empty"
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_empty)
	column.add_child(_footer())

func _header() -> PanelContainer:
	var band := UiStyle.gradient_band(UiStyle.HEADER_GRADIENT, 30, [32, 24, 32, 22])
	band.name = "HeaderBand"
	var row := UiStyle.hbox(16)
	row.name = "Row"
	band.add_child(row)
	var icon_chip := PanelContainer.new()
	icon_chip.name = "IconChip"
	icon_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_chip.custom_minimum_size = Vector2(64, 64)
	icon_chip.add_theme_stylebox_override(
		"panel", UiStyle.card(Color(1.0, 1.0, 1.0, 0.22), 18, [0, 0, 0, 0], false)
	)
	icon_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon_chip)
	icon_chip.add_child(UiStyle.icon(SHIPPING_ICON, 48))
	var titles := UiStyle.vbox(2)
	titles.name = "Titles"
	titles.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(titles)
	var title := UiStyle.label("Shipping bin", 34, UiStyle.CARD, 900)
	title.name = "Title"
	titles.add_child(title)
	_sub = UiStyle.label("Pays out tomorrow morning", 16, Color(1.0, 1.0, 1.0, 0.85), 700)
	_sub.name = "Sub"
	titles.add_child(_sub)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var pending_chip := PanelContainer.new()
	pending_chip.name = "Pending"
	pending_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pending_chip.add_theme_stylebox_override(
		"panel",
		UiStyle.card(
			Color(1.0, 1.0, 1.0, 0.2), UiStyle.PILL_RADIUS, [8, 7, 18, 7], false
		)
	)
	pending_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pending_chip)
	var pending_row := UiStyle.hbox(10)
	pending_chip.add_child(pending_row)
	var coin := UiStyle.icon(COIN_ICON, 32)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pending_row.add_child(coin)
	var pending_text := UiStyle.vbox(0)
	pending_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pending_row.add_child(pending_text)
	var caption := UiStyle.label("PENDING", 14, Color(1.0, 1.0, 1.0, 0.85), 800)
	caption.name = "Caption"
	pending_text.add_child(caption)
	_pending = UiStyle.label(MoneyText.yen(0), 28, UiStyle.CARD, 900)
	_pending.name = "Value"
	pending_text.add_child(_pending)
	return band

func _warning_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "Warning"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.visible = false
	var box := UiStyle.card(UiStyle.WARN, 16, [16, 12, 16, 12], false)
	box.border_color = UiStyle.SUN
	box.set_border_width_all(2)
	card.add_theme_stylebox_override("panel", box)
	var row := UiStyle.hbox(10)
	card.add_child(row)
	var icon := UiStyle.icon(WARNING_ICON, 32)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	_warning_text = UiStyle.label("", 18, UiStyle.WARN_INK, 700)
	_warning_text.name = "Text"
	_warning_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warning_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_warning_text)
	return card

func _row(index: int) -> PanelContainer:
	var row := PanelContainer.new()
	row.name = "Row_%d" % index
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.gui_input.connect(_row_gui_input.bind(index))
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	var box := UiStyle.card(UiStyle.SOFT, 20, [12, 12, 22, 12], false)
	box.border_color = UiStyle.LINE
	box.set_border_width_all(1)
	_row_boxes.append(box)
	row.add_theme_stylebox_override("panel", box)
	var line := UiStyle.hbox(20)
	line.name = "Line"
	row.add_child(line)

	var tile := PanelContainer.new()
	tile.name = "Tile"
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.custom_minimum_size = Vector2(76, 76)
	tile.add_theme_stylebox_override(
		"panel", UiStyle.card(UiStyle.CARD, 14, [0, 0, 0, 0], false)
	)
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(tile)
	var icon := UiStyle.icon(null, 64)
	icon.name = "Icon"
	tile.add_child(icon)

	var info := UiStyle.vbox(4)
	info.name = "Info"
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(info)
	var row_name := UiStyle.label("", 26, UiStyle.INK, 900)
	row_name.name = "Name"
	info.add_child(row_name)
	var details := UiStyle.label("", 17, UiStyle.INK_MUTED, 700)
	details.name = "Sub"
	info.add_child(details)

	var stepper := UiStyle.hbox(8)
	stepper.name = "Stepper"
	stepper.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(stepper)
	var minus := UiStyle.stepper_button("−")
	minus.name = "Minus"
	stepper.add_child(minus)
	var quantity_pill := PanelContainer.new()
	quantity_pill.name = "Quantity"
	quantity_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quantity_pill.custom_minimum_size = Vector2(90, 0)
	var quantity_box := UiStyle.card(UiStyle.CARD, 12, [10, 4, 10, 4], false)
	quantity_box.border_color = UiStyle.ACCENT
	quantity_box.set_border_width_all(2)
	quantity_pill.add_theme_stylebox_override("panel", quantity_box)
	quantity_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stepper.add_child(quantity_pill)
	var quantity := UiStyle.label("×0", 26, UiStyle.ACCENT_DEEP, 900)
	quantity.name = "Value"
	quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quantity_pill.add_child(quantity)
	var plus := UiStyle.stepper_button("+")
	plus.name = "Plus"
	stepper.add_child(plus)
	var max_chip := UiStyle.max_button("all")
	stepper.add_child(max_chip)
	minus.pressed.connect(_adjust_quantity.bind(-1))
	plus.pressed.connect(_adjust_quantity.bind(1))
	max_chip.pressed.connect(_select_max)

	var meta := UiStyle.vbox(2)
	meta.name = "Meta"
	meta.custom_minimum_size = Vector2(150, 0)
	meta.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(meta)
	var meta_caption := UiStyle.label("", 13, UiStyle.INK_MUTED, 900)
	meta_caption.name = "Caption"
	meta_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	meta.add_child(meta_caption)
	var meta_value := UiStyle.label("", 30, UiStyle.INK, 900)
	meta_value.name = "Value"
	meta_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	meta.add_child(meta_value)

	_rows.append({
		"panel": row,
		"icon": icon,
		"name": row_name,
		"sub": details,
		"stepper": stepper,
		"quantity": quantity,
		"minus": minus,
		"plus": plus,
		"max": max_chip,
		"meta_caption": meta_caption,
		"meta_value": meta_value,
	})
	return row

func _footer() -> PanelContainer:
	var bar := PanelContainer.new()
	bar.name = "FooterBar"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_box := UiStyle.card(
		Color(1.0, 1.0, 1.0, 0.0), 0, [32, 16, 32, 16], false
	)
	bar_box.border_color = UiStyle.LINE
	bar_box.border_width_top = 2
	bar.add_theme_stylebox_override("panel", bar_box)
	var footer := UiStyle.commerce_footer("all", "choose item")
	bar.add_child(footer)
	(footer.get_node("CloseButton") as Button).pressed.connect(
		func() -> void: close_requested.emit()
	)
	_action_button = footer.get_node("Action") as Button
	_action_button.pressed.connect(_deposit)
	_action = footer.get_node("Action/Pill/Row/Text") as Label
	return bar

func _update_rows() -> void:
	var day := int(_snapshot.get("day", 1))
	_warning.visible = CalendarRules.is_market_day(day)
	_warning_text.text = (
		"Harvest Market day. Only items shipped here count in this month's report; items left in the bag do not."
		if _warning.visible
		else ""
	)
	_sub.text = tr("Pays out tomorrow morning")
	_pending.text = MoneyText.yen(_pending_value())
	_action.text = tr("Ship %d · %s") % [
		_quantity, MoneyText.yen(ItemRules.sale_value(_selected_item) * _quantity),
	]
	_action_button.disabled = _quantity <= 0
	_action_button.modulate = DIMMED if _action_button.disabled else Color.WHITE
	var shown := shown_items()
	_empty.visible = shown.is_empty()
	_scroll.visible = not shown.is_empty()
	var view_rows := mini(shown.size(), VISIBLE_ROWS)
	_scroll.custom_minimum_size = Vector2(0, view_rows * ROW_HEIGHT + maxi(view_rows - 1, 0) * ROW_GAP)
	for index in _items.size():
		var item_id := _items[index]
		var row := _rows[index]
		(row["panel"] as Control).visible = shown.has(item_id)
		var selected := item_id == _selected_item
		var held := _max_quantity(item_id)
		var value := ItemRules.sale_value(item_id)
		(row["name"] as Label).text = ItemRules.display_name(item_id)
		(row["sub"] as Label).text = tr("%d in bag · %s each") % [held, MoneyText.yen(value)]
		(row["quantity"] as Label).text = "×%d" % _quantity
		(row["meta_caption"] as Label).text = "VALUE" if selected else ""
		(row["meta_value"] as Label).text = MoneyText.yen(value * _quantity) if selected else "—"
		(row["icon"] as TextureRect).texture = load(ItemRules.icon_path(item_id)) as Texture2D
		(row["stepper"] as Control).visible = selected
		(row["minus"] as Button).disabled = _quantity <= 0
		(row["plus"] as Button).disabled = _quantity >= held
		(row["max"] as Button).disabled = _quantity >= held
		(row["panel"] as Control).modulate = Color.WHITE if held > 0 else DIMMED
		_style_row(index, selected)
	var selected_index := _items.find(_selected_item)
	if shown.has(_selected_item):
		_scroll.ensure_control_visible.call_deferred(_rows[selected_index]["panel"])

func _style_row(index: int, selected: bool) -> void:
	var row_box := _row_boxes[index]
	row_box.bg_color = UiStyle.ACCENT_SOFT if selected else UiStyle.SOFT
	row_box.border_color = UiStyle.ACCENT if selected else UiStyle.LINE
	row_box.set_border_width_all(3 if selected else 1)
	row_box.shadow_color = (
		Color(UiStyle.ACCENT, 0.38) if selected else Color(0, 0, 0, 0)
	)
	row_box.shadow_size = 10 if selected else 0
	row_box.shadow_offset = Vector2(0, 6) if selected else Vector2.ZERO
	var row := _rows[index]
	(row["name"] as Label).add_theme_color_override(
		"font_color", UiStyle.ACCENT_DEEP if selected else UiStyle.INK
	)
	(row["meta_value"] as Label).add_theme_color_override(
		"font_color", UiStyle.LEAF_DEEP if selected else UiStyle.INK_MUTED
	)
