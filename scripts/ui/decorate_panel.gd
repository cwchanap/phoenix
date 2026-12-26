class_name DecoratePanel
extends Control
## The farmhouse's decorate mode (HPA-1275), drawn over the live room without
## dimming it: a "Decorate" tag top left, the furniture tray (the pieces the
## Bag holds) and the key hints along the bottom. W/A/S/D move a cursor one
## floor cell along the grid's axes, Q/E pick a piece, R flips it, Enter
## (never Space) places it, X picks up the piece under the cursor and F or
## Esc leaves. The panel owns only the transient cursor cell, the selected
## piece and its flip; every change is announced with `cursor_changed` so
## WorldShell can ask the session whether the piece fits and HouseMap can
## draw it. GameHud owns the modal and WorldShell sends place and pick-up to
## the session, then the next snapshot re-presents the tray.

signal cursor_changed(item_id: StringName, cell: Vector2i, flipped: bool)
signal place_requested(item_id: StringName, cell: Vector2i, flipped: bool)
signal pick_up_requested(cell: Vector2i)
signal close_requested
## Emitted by close_panel() however the panel was closed.
signal closed

## Tiles in view at once; the window slides to keep the selected one visible.
const VISIBLE_TILES := 6
const TILE_SIZE := Vector2(220, 120)
const TRAY_HEIGHT := 144
const HINTS_HEIGHT := 46
## The dock (tray over key hints) floats this far above the screen's foot,
## with this gap between its two rows.
const DOCK_BOTTOM_MARGIN := 10
const DOCK_GAP := 6
## Screen pixels the tray and the key hints cover from the bottom edge. The
## world rises by this much (over the camera zoom) and the refusal toast sits
## above it, so neither reads layout numbers of their own.
const COVERED_HEIGHT := DOCK_BOTTOM_MARGIN + TRAY_HEIGHT + DOCK_GAP + HINTS_HEIGHT
const TAG_GRADIENT: Array[Color] = [UiStyle.VIOLET_DEEP, UiStyle.ACCENT]
const TILE_FILL := Color("f6f0fb")
const TILE_FILL_SELECTED := Color("ffe9f0")
## A cursor step per move action: along the floor grid's axes, so every cell
## is reachable (a screen-diagonal step would skip half of them).
const STEPS := {
	&"move_up": Vector2i(0, -1),
	&"move_right": Vector2i(1, 0),
	&"move_down": Vector2i(0, 1),
	&"move_left": Vector2i(-1, 0),
}

var _cursor := Vector2i.ZERO
var _item: StringName = &""
var _flipped := false
## The furniture kinds the Bag holds in table order, and how many of each.
var _pieces: Array[StringName] = []
var _counts: Dictionary = {}
var _first_tile := 0
var _count_label: Label
var _tiles: HBoxContainer
var _tile_nodes: Array[Dictionary] = []
var _empty_label: Label
var _cap_left: Control
var _cap_right: Control

func _ready() -> void:
	# Only the tiles take the mouse: the room underneath stays in view.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false

## Opens with the cursor on `start_cell` (clamped onto the floor) and the
## first held piece selected.
func open_panel(snapshot: Dictionary, start_cell: Vector2i) -> void:
	_cursor = _clamped(start_cell)
	_item = &""
	_pieces.clear()
	_flipped = false
	_first_tile = 0
	present(snapshot)
	visible = true

## Redraws the tray from a snapshot. The selection stays on the same piece
## while the Bag still holds it, else moves to the next one (or the last).
func present(snapshot: Dictionary) -> void:
	var old_index := _pieces.find(_item)
	var bag: Dictionary = snapshot.get("bag", {})
	_pieces.clear()
	_counts.clear()
	var total := 0
	for item_id in ItemRules.furniture_ids():
		var held := ItemRules.count_in(bag, item_id)
		if held > 0:
			_pieces.append(item_id)
			_counts[item_id] = held
			total += held
	if not _pieces.has(_item):
		_item = &"" if _pieces.is_empty() else _pieces[mini(maxi(old_index, 0), _pieces.size() - 1)]
	_count_label.text = _count_text(total)
	_rebuild_tray()
	_announce()

func close_panel() -> void:
	# Only a real close says so: the world resets the camera and highlight on it.
	if not visible:
		return
	visible = false
	closed.emit()

## Read-only seams for tests.
func cursor_cell() -> Vector2i:
	return _cursor

func selected_item() -> StringName:
	return _item

func is_flipped() -> bool:
	return _flipped

func pieces() -> Array[StringName]:
	return _pieces.duplicate()

func count_text() -> String:
	return _count_label.text

## The tiles in view, in order: name, size line, count badge, whether chosen.
func tile_states() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for tile in _tile_nodes:
		result.append({
			"item": tile["item"],
			"name": (tile["name"] as Label).text,
			"size": (tile["size"] as Label).text,
			"count": (tile["count"] as Label).text,
			"selected": tile["item"] == _item,
		})
	return result

func empty_text() -> String:
	return _empty_label.text if _empty_label.visible else ""

## Picks a piece the Bag holds (a click on its tile); anything else is ignored.
func select_item(item_id: StringName) -> void:
	if not _pieces.has(item_id) or item_id == _item:
		return
	_item = item_id
	_rebuild_tray()
	_announce()

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed():
		return
	# W/A/S/D repeat while held; every other key acts once per press.
	for action in STEPS:
		if event.is_action_pressed(action, true):
			_move_cursor(STEPS[action])
			get_viewport().set_input_as_handled()
			return
	if event.is_echo():
		return
	if event.is_action_pressed("panel_tab_left"):
		_step_piece(-1)
	elif event.is_action_pressed("panel_tab_right"):
		_step_piece(1)
	elif event.is_action_pressed("panel_sort"):
		# With no piece chosen there is nothing to flip, and a hidden flip would
		# turn the next piece picked up.
		if _item != &"":
			_flipped = not _flipped
			_announce()
	elif UiStyle.is_enter_key(event):
		if _item != &"":
			place_requested.emit(_item, _cursor, _flipped)
	elif event.is_action_pressed("decorate_pick_up"):
		pick_up_requested.emit(_cursor)
	elif event.is_action_pressed("toggle_decorate"):
		close_requested.emit()
	else:
		return
	get_viewport().set_input_as_handled()

func _move_cursor(step: Vector2i) -> void:
	var next := _clamped(_cursor + step)
	if next == _cursor:
		return
	_cursor = next
	_announce()

## The cursor's north-corner cell stays on the floor; a footprint that runs
## past the far edge is shown red, not refused here.
func _clamped(cell: Vector2i) -> Vector2i:
	var floor_rect := HouseContract.floor_rect()
	return Vector2i(
		clampi(cell.x, floor_rect.position.x, floor_rect.end.x - 1),
		clampi(cell.y, floor_rect.position.y, floor_rect.end.y - 1),
	)

## Q and E walk the held pieces and wrap round.
func _step_piece(delta: int) -> void:
	if _pieces.is_empty():
		return
	_item = _pieces[posmod(_pieces.find(_item) + delta, _pieces.size())]
	_rebuild_tray()
	_announce()

func _announce() -> void:
	cursor_changed.emit(_item, _cursor, _flipped)

func _count_text(total: int) -> String:
	if total <= 0:
		return tr("No pieces to place")
	if total == 1:
		return tr("1 piece to place")
	return tr("%d pieces to place") % total

func _tile_gui_input(event: InputEvent, item_id: StringName) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		select_item(item_id)

## Rebuilds the tiles in view. At most VISIBLE_TILES exist, so a rebuild per
## change is cheap and keeps the code to one path.
func _rebuild_tray() -> void:
	for child in _tiles.get_children():
		_tiles.remove_child(child)
		child.queue_free()
	_tile_nodes.clear()
	var empty := _pieces.is_empty()
	_empty_label.visible = empty
	_cap_left.visible = not empty
	_cap_right.visible = not empty
	var chosen := _pieces.find(_item)
	if chosen >= 0:
		_first_tile = clampi(_first_tile, chosen - VISIBLE_TILES + 1, chosen)
	_first_tile = clampi(_first_tile, 0, maxi(_pieces.size() - VISIBLE_TILES, 0))
	for index in range(_first_tile, mini(_first_tile + VISIBLE_TILES, _pieces.size())):
		_tiles.add_child(_tile(_pieces[index]))

func _tile(item_id: StringName) -> PanelContainer:
	var chosen := item_id == _item
	var tile := PanelContainer.new()
	tile.name = "Tile_%s" % item_id
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tile.custom_minimum_size = TILE_SIZE
	tile.gui_input.connect(_tile_gui_input.bind(item_id))
	var box := UiStyle.card(TILE_FILL_SELECTED if chosen else TILE_FILL, 20, [0, 0, 0, 0], false)
	box.border_color = UiStyle.ACCENT if chosen else Color.TRANSPARENT
	box.set_border_width_all(3)
	if chosen:
		# The mockup's soft ring round the chosen tile.
		box.shadow_color = Color(UiStyle.ACCENT, 0.2)
		box.shadow_size = 4
	tile.add_theme_stylebox_override("panel", box)
	var face := Control.new()
	face.name = "Face"
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(face)
	var column := UiStyle.vbox(1)
	column.name = "Column"
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	face.add_child(column)
	var icon := UiStyle.icon(load(ItemRules.icon_path(item_id)) as Texture2D, 64)
	icon.name = "Icon"
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(icon)
	var name_label := UiStyle.label(
		ItemRules.display_name(item_id), 17, UiStyle.ACCENT_DEEP if chosen else UiStyle.INK, 800
	)
	name_label.name = "Name"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(name_label)
	var size := ItemRules.furniture_size(item_id)
	var size_label := UiStyle.label("%d × %d" % [size.x, size.y], 13, UiStyle.INK_MUTED, 900)
	size_label.name = "Size"
	size_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(size_label)
	var badge := PanelContainer.new()
	badge.name = "Badge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.CARD, 9, [6, 0, 6, 0]))
	var count_label := UiStyle.label("×%d" % int(_counts[item_id]), 15, UiStyle.INK, 900)
	count_label.name = "Count"
	badge.add_child(count_label)
	face.add_child(badge)
	UiStyle.pin(badge, CORNER_TOP_RIGHT, Vector2(8, 6))
	_tile_nodes.append({"item": item_id, "name": name_label, "size": size_label, "count": count_label})
	return tile

func _build() -> void:
	_build_tag()
	var dock := UiStyle.vbox(DOCK_GAP)
	dock.name = "Dock"
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.anchor_left = 0.0
	dock.anchor_right = 1.0
	dock.anchor_top = 1.0
	dock.anchor_bottom = 1.0
	dock.offset_left = 210.0
	dock.offset_right = -210.0
	dock.offset_bottom = -DOCK_BOTTOM_MARGIN
	dock.offset_top = -DOCK_BOTTOM_MARGIN
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(dock)
	dock.add_child(_build_tray())
	dock.add_child(_build_hints())

## The slanted tag: "Decorate" and, beside it, how many pieces wait in the Bag.
func _build_tag() -> void:
	var tag := SlantTag.new("Decorate", TAG_GRADIENT, UiStyle.CARD, 26)
	tag.name = "Tag"
	var box := StyleBoxEmpty.new()
	box.content_margin_left = 30
	box.content_margin_right = 30
	box.content_margin_top = 11
	box.content_margin_bottom = 11
	tag.add_theme_stylebox_override("panel", box)
	var title := tag.get_node("Text") as Label
	tag.remove_child(title)
	var row := UiStyle.hbox(12)
	row.name = "Row"
	tag.add_child(row)
	row.add_child(title)
	_count_label = UiStyle.label("", 16, UiStyle.CARD, 800)
	_count_label.name = "Count"
	_count_label.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(_count_label)
	add_child(tag)
	UiStyle.pin(tag, CORNER_TOP_LEFT, Vector2(32, 28))

func _build_tray() -> PanelContainer:
	var tray := PanelContainer.new()
	tray.name = "Tray"
	tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray.custom_minimum_size = Vector2(0, TRAY_HEIGHT)
	tray.add_theme_stylebox_override("panel", UiStyle.card(Color(1.0, 1.0, 1.0, 0.96), 30, [18, 0, 18, 0]))
	var row := UiStyle.hbox(10)
	row.name = "Row"
	tray.add_child(row)
	_cap_left = UiStyle.keycap("Q", true)
	_cap_left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_cap_left)
	var middle := Control.new()
	middle.name = "Middle"
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(middle)
	_tiles = UiStyle.hbox(10)
	_tiles.name = "Tiles"
	_tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	_tiles.set_anchors_preset(Control.PRESET_FULL_RECT)
	middle.add_child(_tiles)
	_empty_label = UiStyle.label("No furniture in your bag. Craft some at the workbench.", 24, UiStyle.INK_MUTED, 800)
	_empty_label.name = "Empty"
	_empty_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	middle.add_child(_empty_label)
	_cap_right = UiStyle.keycap("E", true)
	_cap_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_cap_right)
	return tray

## W A S D move, Q E piece, R flip, Enter place, X pick up, F done.
func _build_hints() -> HBoxContainer:
	var row := UiStyle.hbox(8)
	row.name = "Hints"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.custom_minimum_size = Vector2(0, HINTS_HEIGHT)
	var groups := [
		[["W", "A", "S", "D"], "move"],
		[["Q", "E"], "piece"],
		[["R"], "flip"],
		[["Enter"], "place"],
		[["X"], "pick up"],
		[["F"], "done"],
	]
	for index in groups.size():
		if index > 0:
			var gap := Control.new()
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			gap.custom_minimum_size = Vector2(14, 0)
			row.add_child(gap)
		for key in groups[index][0]:
			var cap := UiStyle.keycap(key, true, key == "Enter")
			cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(cap)
		var caption := UiStyle.shadowed_label(groups[index][1], 17, 800)
		caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(caption)
	return row
