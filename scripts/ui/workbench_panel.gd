class_name WorkbenchPanel
extends Control

## The farm workbench (HPA-1274): one row per CraftRules recipe with what it
## needs, how much the bag and the warehouse hold together, and how long it
## takes. W/S pick a recipe, A/D and M set how many goods to make, and Enter
## (never Space) crafts. Six rows show at a time and the list scrolls to keep
## the selected one in view. A row that cannot be made now is dimmed (the
## selected one stays readable and its Craft pill greys out); Enter on it
## still asks, so the refusal toast says why. Code-built like the Shop panel;
## GameHud owns the modal and WorldShell sends the craft to the session.

signal craft_requested(recipe_id: StringName, quantity: int)
signal close_requested

const DIMMED := Color(1.0, 1.0, 1.0, 0.45)
const HEADER_ICON := preload("res://assets/ui/icons/axe.png")
const COIN_ICON := preload("res://assets/ui/icons/coin.png")
const CLOCK_ICON := preload("res://assets/ui/icons/clock.png")
const HEADER_GRADIENT: Array[Color] = [UiStyle.ORANGE, Color("ffa62b"), UiStyle.SUN]
## The kind chip's fill and ink per CraftRules.Kind: goods blue, tools gold,
## the upgrade pink, furniture lavender (green is the met-need chips').
const KIND_FILLS: Array[Color] = [
	UiStyle.KUMO_SOFT, UiStyle.WARN, UiStyle.ACCENT_SOFT, UiStyle.LAVENDER_SOFT,
]
const KIND_INKS: Array[Color] = [
	UiStyle.KUMO_INK, UiStyle.WARN_INK, UiStyle.ACCENT_DEEP, UiStyle.LAVENDER_INK,
]
## Rows in view at once, and the fixed height and gap each takes.
const VISIBLE_ROWS := 6
const ROW_HEIGHT := 92
const ROW_GAP := 10
const SCROLL_GUTTER := 14

var _recipes: Array[StringName] = CraftRules.ids()
var _snapshot: Dictionary = {}
var _selected_row := 0
var _quantity := 1
var _money: Label
var _clock: Label
var _action: Label
var _action_button: Button
var _scroll: ScrollContainer
var _rows: Array[Dictionary] = []
var _row_boxes: Array[StyleBoxFlat] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_update_rows()

func open_panel(snapshot: Dictionary) -> void:
	_selected_row = 0
	_quantity = 1
	present(snapshot)
	visible = true

func present(snapshot: Dictionary) -> void:
	_snapshot = snapshot.duplicate(true)
	_quantity = _clamped_quantity(_quantity)
	_update_rows()

## Read-only seams for tests.
func recipes() -> Array[StringName]:
	return _recipes.duplicate()

func selected_recipe() -> StringName:
	return _recipes[_selected_row]

func selected_quantity() -> int:
	return _quantity

func selected_action_text() -> String:
	return _action.text

func action_enabled() -> bool:
	return not _action_button.disabled

func money_text() -> String:
	return _money.text

func clock_text() -> String:
	return _clock.text

## One row as shown: name, kind chip, need chips, the line under them, the
## time, and whether it is dimmed.
func row_state(recipe_id: StringName) -> Dictionary:
	var row: Dictionary = _rows[_recipes.find(recipe_id)]
	var chips: Array[String] = []
	for chip in (row["chips"] as HBoxContainer).get_children():
		if chip.is_queued_for_deletion():
			continue
		var caption := chip.find_child("Label", true, false) as Label
		if caption != null:
			chips.append(caption.text)
	return {
		"name": (row["name"] as Label).text,
		"kind": (row["kind"] as Label).text,
		"chips": chips,
		"chips_shown": (row["chips"] as Control).visible,
		"sub": (row["sub"] as Label).text,
		"time": (row["meta_value"] as Label).text,
		"dimmed": (row["panel"] as Control).modulate == DIMMED,
		"stepper": (row["stepper"] as Control).visible,
	}

func select_recipe(recipe_id: StringName) -> void:
	_choose_row(_recipes.find(recipe_id))

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("move_up"):
		_choose_row(posmod(_selected_row - 1, _recipes.size()))
	elif event.is_action_pressed("move_down"):
		_choose_row(posmod(_selected_row + 1, _recipes.size()))
	elif event.is_action_pressed("move_left"):
		_adjust_quantity(-1)
	elif event.is_action_pressed("move_right"):
		_adjust_quantity(1)
	elif event.is_action_pressed("panel_max"):
		_select_max()
	elif UiStyle.is_enter_key(event):
		_craft()
	else:
		return
	get_viewport().set_input_as_handled()

func _choose_row(index: int) -> void:
	_selected_row = index
	_quantity = _clamped_quantity(_quantity)
	_update_rows()

func _row_gui_input(event: InputEvent, index: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_choose_row(index)

func _adjust_quantity(delta: int) -> void:
	if not CraftRules.takes_quantity(selected_recipe()):
		return
	_quantity = clampi(_quantity + delta, 1, maxi(1, _max_quantity(selected_recipe())))
	_update_rows()

func _select_max() -> void:
	if not CraftRules.takes_quantity(selected_recipe()):
		return
	_quantity = maxi(1, _max_quantity(selected_recipe()))
	_update_rows()

func _craft() -> void:
	craft_requested.emit(selected_recipe(), _quantity)

func _clamped_quantity(quantity: int) -> int:
	if not CraftRules.takes_quantity(selected_recipe()):
		return 1
	return clampi(quantity, 1, maxi(1, _max_quantity(selected_recipe())))

func _warehouse_level() -> int:
	return int(_snapshot.get("warehouse_level", 0))

## The most of a recipe the workbench can make now (CraftRules.max_crafts).
func _max_quantity(recipe_id: StringName) -> int:
	return CraftRules.max_crafts(
		recipe_id,
		_snapshot.get("bag", {}),
		_snapshot.get("warehouse", {}),
		int(_snapshot.get("money", 0)),
		_warehouse_level(),
		_snapshot.get("owned_tools", []),
		GameRules.ACTION_CUTOFF_MINUTES - _time_minutes(),
	)

func _time_minutes() -> int:
	return int(_snapshot.get("time_minutes", GameRules.DAY_START_MINUTES))

func _owned(recipe_id: StringName) -> bool:
	return CatalogRules.canonical_tools(_snapshot.get("owned_tools", [])).has(recipe_id)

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
	for side in [["left", 32], ["top", 20], ["right", 32], ["bottom", 20]]:
		body.add_theme_constant_override("margin_" + side[0], side[1])
	column.add_child(body)
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Eight of the 14 recipes start below the fold, so the bar always shows
	# that the list scrolls and how far down the selection is.
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	UiStyle.style_scroll_bar(_scroll.get_v_scroll_bar(), UiStyle.ORANGE)
	_scroll.custom_minimum_size = Vector2(
		0, VISIBLE_ROWS * ROW_HEIGHT + (VISIBLE_ROWS - 1) * ROW_GAP
	)
	body.add_child(_scroll)
	# A gutter keeps the rows' selected outline clear of the bar.
	var gutter := MarginContainer.new()
	gutter.name = "Gutter"
	gutter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gutter.add_theme_constant_override("margin_right", SCROLL_GUTTER)
	_scroll.add_child(gutter)
	var rows := UiStyle.vbox(ROW_GAP)
	rows.name = "Rows"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gutter.add_child(rows)
	for index in _recipes.size():
		rows.add_child(_row(index))
	column.add_child(_footer())

func _header() -> PanelContainer:
	var band := UiStyle.gradient_band(HEADER_GRADIENT, 30, [32, 24, 32, 22])
	band.name = "HeaderBand"
	var row := UiStyle.hbox(16)
	row.name = "Row"
	band.add_child(row)
	var icon_chip := PanelContainer.new()
	icon_chip.name = "IconChip"
	icon_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_chip.custom_minimum_size = Vector2(64, 64)
	icon_chip.add_theme_stylebox_override(
		"panel", UiStyle.card(Color(1.0, 1.0, 1.0, 0.3), 18, [0, 0, 0, 0], false)
	)
	icon_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon_chip)
	icon_chip.add_child(UiStyle.icon(HEADER_ICON, 48))
	var titles := UiStyle.vbox(2)
	titles.name = "Titles"
	titles.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(titles)
	var title := UiStyle.label("Workbench", 34, UiStyle.CARD, 900)
	title.name = "Title"
	titles.add_child(title)
	var sub := UiStyle.label(
		"Uses materials from your bag and warehouse", 16, Color(1.0, 1.0, 1.0, 0.9), 700
	)
	sub.name = "Sub"
	titles.add_child(sub)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var money_chip := PanelContainer.new()
	money_chip.name = "Money"
	money_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	money_chip.add_theme_stylebox_override(
		"panel",
		UiStyle.card(Color(1.0, 1.0, 1.0, 0.25), UiStyle.PILL_RADIUS, [8, 7, 18, 7], false)
	)
	money_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(money_chip)
	var money_row := UiStyle.hbox(8)
	money_chip.add_child(money_row)
	var coin := UiStyle.icon(COIN_ICON, 32)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	money_row.add_child(coin)
	_money = UiStyle.label(MoneyText.yen(0), 28, UiStyle.CARD, 900)
	_money.name = "Value"
	money_row.add_child(_money)
	# Modals hide the HUD clock, and every craft costs time, so the card
	# shows the clock itself, like the truck card.
	var clock_chip := PanelContainer.new()
	clock_chip.name = "ClockPill"
	clock_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_chip.add_theme_stylebox_override(
		"panel",
		UiStyle.card(Color(1.0, 1.0, 1.0, 0.25), UiStyle.PILL_RADIUS, [8, 7, 18, 7], false)
	)
	clock_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(clock_chip)
	var clock_row := UiStyle.hbox(8)
	clock_chip.add_child(clock_row)
	var clock_icon := UiStyle.icon(CLOCK_ICON, 32)
	clock_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	clock_row.add_child(clock_icon)
	_clock = UiStyle.label("06:00", 28, UiStyle.CARD, 900)
	_clock.name = "Clock"
	clock_row.add_child(_clock)
	return band

func _row(index: int) -> PanelContainer:
	var recipe_id := _recipes[index]
	var row := PanelContainer.new()
	row.name = "Row_%s" % recipe_id
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	row.gui_input.connect(_row_gui_input.bind(index))
	var box := UiStyle.card(UiStyle.SOFT, 20, [12, 10, 22, 10], false)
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
	tile.custom_minimum_size = Vector2(72, 72)
	tile.add_theme_stylebox_override(
		"panel", UiStyle.card(UiStyle.CARD, 14, [0, 0, 0, 0], false)
	)
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(tile)
	var icon := UiStyle.icon(null, 60)
	icon.name = "Icon"
	if CraftRules.kind(recipe_id) == CraftRules.Kind.UPGRADE:
		icon.texture = UiStyle.storehouse_texture()
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	else:
		icon.texture = load(CraftRules.icon_path(recipe_id)) as Texture2D
	tile.add_child(icon)

	var info := UiStyle.vbox(4)
	info.name = "Info"
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(info)
	var title_row := UiStyle.hbox(10)
	title_row.name = "TitleRow"
	info.add_child(title_row)
	var row_name := UiStyle.label(CraftRules.display_name(recipe_id), 26, UiStyle.INK, 900)
	row_name.name = "Name"
	title_row.add_child(row_name)
	var kind := CraftRules.kind(recipe_id)
	var kind_chip := PanelContainer.new()
	kind_chip.name = "KindChip"
	kind_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kind_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kind_chip.add_theme_stylebox_override(
		"panel", UiStyle.card(KIND_FILLS[kind], UiStyle.PILL_RADIUS, [10, 2, 10, 2], false)
	)
	title_row.add_child(kind_chip)
	var kind_label := UiStyle.label(CraftRules.KIND_NAMES[kind], 14, KIND_INKS[kind], 800)
	kind_label.name = "Label"
	kind_chip.add_child(kind_label)
	var needs_row := UiStyle.hbox(8)
	needs_row.name = "Needs"
	info.add_child(needs_row)
	var chips := UiStyle.hbox(6)
	chips.name = "Chips"
	chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	needs_row.add_child(chips)
	var sub := UiStyle.label("", 17, UiStyle.INK_MUTED, 700)
	sub.name = "Sub"
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	needs_row.add_child(sub)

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
	quantity_pill.custom_minimum_size = Vector2(80, 0)
	var quantity_box := UiStyle.card(UiStyle.CARD, 12, [10, 4, 10, 4], false)
	quantity_box.border_color = UiStyle.ACCENT
	quantity_box.set_border_width_all(2)
	quantity_pill.add_theme_stylebox_override("panel", quantity_box)
	quantity_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stepper.add_child(quantity_pill)
	var quantity := UiStyle.label("×1", 26, UiStyle.ACCENT_DEEP, 900)
	quantity.name = "Value"
	quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quantity_pill.add_child(quantity)
	var plus := UiStyle.stepper_button("+")
	plus.name = "Plus"
	stepper.add_child(plus)
	var max_chip := UiStyle.max_button("max")
	stepper.add_child(max_chip)
	minus.pressed.connect(_adjust_quantity.bind(-1))
	plus.pressed.connect(_adjust_quantity.bind(1))
	max_chip.pressed.connect(_select_max)

	var meta := UiStyle.vbox(2)
	meta.name = "Meta"
	meta.custom_minimum_size = Vector2(120, 0)
	meta.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(meta)
	var meta_caption := UiStyle.label("TIME", 13, UiStyle.INK_MUTED, 900)
	meta_caption.name = "Caption"
	meta_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	meta.add_child(meta_caption)
	var meta_value := UiStyle.label("", 30, UiStyle.INK, 900)
	meta_value.name = "Value"
	meta_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	meta.add_child(meta_value)

	_rows.append({
		"panel": row,
		"name": row_name,
		"kind": kind_label,
		"chips": chips,
		"sub": sub,
		"stepper": stepper,
		"quantity": quantity,
		"minus": minus,
		"plus": plus,
		"max": max_chip,
		"max_caption": max_chip.get_child(0).get_child(1) as Label,
		"meta_value": meta_value,
	})
	return row

func _footer() -> PanelContainer:
	var bar := PanelContainer.new()
	bar.name = "FooterBar"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_box := UiStyle.card(Color(1.0, 1.0, 1.0, 0.0), 0, [32, 16, 32, 16], false)
	bar_box.border_color = UiStyle.LINE
	bar_box.border_width_top = 2
	bar.add_theme_stylebox_override("panel", bar_box)
	var footer := UiStyle.commerce_footer("max", "recipe", "amount")
	bar.add_child(footer)
	(footer.get_node("CloseButton") as Button).pressed.connect(
		func() -> void: close_requested.emit()
	)
	_action_button = footer.get_node("Action") as Button
	# Space is the farming key: a clicked pill must not keep focus for it.
	_action_button.focus_mode = Control.FOCUS_NONE
	_action_button.pressed.connect(_craft)
	_action = footer.get_node("Action/Pill/Row/Text") as Label
	return bar

func _update_rows() -> void:
	if _rows.is_empty():
		return
	_money.text = MoneyText.yen(int(_snapshot.get("money", 0)))
	_clock.text = GameRules.format_time(_time_minutes())
	var bag: Dictionary = _snapshot.get("bag", {})
	var warehouse: Dictionary = _snapshot.get("warehouse", {})
	var money := int(_snapshot.get("money", 0))
	var level := _warehouse_level()
	for index in _recipes.size():
		var recipe_id := _recipes[index]
		var row := _rows[index]
		var selected := index == _selected_row
		var maximum := _max_quantity(recipe_id)
		var chips := row["chips"] as HBoxContainer
		for child in chips.get_children():
			chips.remove_child(child)
			child.queue_free()
		# A finished recipe (an owned tool, a full-size warehouse) needs nothing,
		# and hides the empty box so its note sits flush under the name.
		var finished := CraftRules.is_finished(recipe_id, level, _snapshot.get("owned_tools", []))
		chips.visible = not finished
		if not finished:
			for chip in UiStyle.need_chips(recipe_id, bag, warehouse, money, level):
				chips.add_child(chip)
		(row["sub"] as Label).text = _sub_text(recipe_id)
		var shown_quantity := _quantity if selected else 1
		(row["meta_value"] as Label).text = tr("%d min") % (
			CraftRules.minutes(recipe_id) * shown_quantity
		)
		var steps := selected and CraftRules.takes_quantity(recipe_id)
		(row["stepper"] as Control).visible = steps
		(row["quantity"] as Label).text = "×%d" % _quantity
		(row["minus"] as Button).disabled = _quantity <= 1
		(row["plus"] as Button).disabled = _quantity >= maximum
		(row["max"] as Button).disabled = _quantity >= maximum
		(row["max_caption"] as Label).text = tr("max %d") % maxi(maximum, 0)
		# The selected row stays readable; the disabled Craft pill says no.
		(row["panel"] as Control).modulate = (
			Color.WHITE if maximum > 0 or selected else DIMMED
		)
		_style_row(index, selected)
	var recipe := selected_recipe()
	_action.text = tr("Craft %d · %d min") % [_quantity, CraftRules.minutes(recipe) * _quantity]
	_action_button.disabled = _max_quantity(recipe) < _quantity
	_action_button.modulate = DIMMED if _action_button.disabled else Color.WHITE
	_scroll.ensure_control_visible.call_deferred(_rows[_selected_row]["panel"])

## The line beside the need chips: what the recipe is for, or the one
## material it is short of.
func _sub_text(recipe_id: StringName) -> String:
	var level := _warehouse_level()
	match CraftRules.kind(recipe_id):
		CraftRules.Kind.GOODS, CraftRules.Kind.FURNITURE:
			var materials := CraftRules.needs(recipe_id, level)
			for item_id in materials:
				var short := int(materials[item_id]) - CraftRules.held(
					_snapshot.get("bag", {}), _snapshot.get("warehouse", {}), item_id
				)
				if short > 0:
					return tr("Need %d more %s") % [short, tr(ItemRules.display_name(item_id)).to_lower()]
			if CraftRules.kind(recipe_id) == CraftRules.Kind.FURNITURE:
				var size := ItemRules.furniture_size(recipe_id)
				return tr("Takes %d × %d floor cells") % [size.x, size.y]
			return tr("Sells for %s") % MoneyText.yen(ItemRules.sale_value(recipe_id))
		CraftRules.Kind.TOOL:
			if _owned(recipe_id):
				return tr("Owned")
			var change := CatalogRules.tool_change(recipe_id)
			return tr(String(CatalogRules.item(recipe_id)["fact"])) % [
				int(change["from"]), int(change["to"]),
			]
	if level >= ItemRules.max_warehouse_level():
		return tr("Warehouse %d stacks") % ItemRules.warehouse_stacks(level)
	return tr("Warehouse %d → %d stacks") % [
		ItemRules.warehouse_stacks(level), ItemRules.warehouse_stacks(level + 1),
	]

func _style_row(index: int, selected: bool) -> void:
	var row_box := _row_boxes[index]
	row_box.bg_color = UiStyle.ACCENT_SOFT if selected else UiStyle.SOFT
	row_box.border_color = UiStyle.ACCENT if selected else UiStyle.LINE
	row_box.set_border_width_all(3 if selected else 1)
	row_box.shadow_color = Color(UiStyle.ACCENT, 0.38) if selected else Color(0, 0, 0, 0)
	row_box.shadow_size = 10 if selected else 0
	row_box.shadow_offset = Vector2(0, 6) if selected else Vector2.ZERO
	(_rows[index]["name"] as Label).add_theme_color_override(
		"font_color", UiStyle.ACCENT_DEEP if selected else UiStyle.INK
	)
