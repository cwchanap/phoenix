class_name TruckPanel
extends Control
## The kei truck's destination card (HPA-1273): E at a truck lists the two
## other maps, W/S pick one, Enter drives there and Esc stays. Every drive
## takes GameRules.TRAVEL_MINUTES. Presentation only: GameHud owns the modal
## and WorldShell sends the drive to the session.

signal travel_requested(destination: int)
signal close_requested

const TRUCK_SHEET := preload("res://assets/sprites/kei-truck.png")
const CLOCK_ICON := preload("res://assets/ui/icons/clock.png")
## Per GameRules.MapId of a truck map (GameRules.TRUCK_MAPS): farm, town,
## hills. English source text.
const NAMES: Array[String] = ["Farm", "Town", "Hills"]
const NOTES: Array[String] = [
	"Your house, fields and the shipping bin",
	"Seed Shop, Harvest Market and your neighbours",
	"Wood, stone, iron ore, bamboo, reed and clay",
]
const HERE: Array[String] = [
	"Where to? You are on the farm.",
	"Where to? You are in town.",
	"Where to? You are in the hills.",
]
const DRIVE: Array[String] = [
	"Drive home · arrive %s",
	"Drive to town · arrive %s",
	"Drive to the hills · arrive %s",
]
const ICONS: Array[Texture2D] = [
	preload("res://assets/ui/icons/growth.png"),
	preload("res://assets/ui/icons/market.png"),
	preload("res://assets/ui/icons/pickaxe.png"),
]
const HEADER_GRADIENT: Array[Color] = [UiStyle.ORANGE, Color("ffb02e"), Color("ffd23a")]

var _destinations: Array[GameRules.MapId] = []
var _selected := 0
var _time_minutes := GameRules.DAY_START_MINUTES
var _subtitle: Label
var _clock: Label
var _list: VBoxContainer
var _rows: Array[Dictionary] = []
var _drive: Button

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	visible = false

## Lists the maps the truck can reach from the snapshot's location, the
## first one selected.
func open_panel(snapshot: Dictionary) -> void:
	var location: GameRules.MapId = snapshot.get("location", GameRules.MapId.FARM)
	_destinations = GameRules.travel_destinations(location)
	_time_minutes = int(snapshot.get("time_minutes", GameRules.DAY_START_MINUTES))
	_selected = 0
	_subtitle.text = HERE[location]
	_clock.text = GameRules.format_time(_time_minutes)
	for index in _rows.size():
		var row: Dictionary = _rows[index]
		var destination := _destinations[index]
		(row["icon"] as TextureRect).texture = ICONS[destination]
		(row["name"] as Label).text = NAMES[destination]
		(row["note"] as Label).text = NOTES[destination]
		(row["minutes"] as Label).text = tr("%d min") % GameRules.TRAVEL_MINUTES
	_update_rows()

func destinations() -> Array[GameRules.MapId]:
	return _destinations.duplicate()

func selected_destination() -> GameRules.MapId:
	return _destinations[_selected]

func drive_text() -> String:
	return UiStyle.primary_action_text(_drive)

func select(index: int) -> void:
	if _destinations.is_empty():
		return
	_selected = posmod(index, _destinations.size())
	_update_rows()

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("move_up"):
		select(_selected - 1)
	elif event.is_action_pressed("move_down"):
		select(_selected + 1)
	elif UiStyle.is_enter_key(event):
		_drive_selected()
	else:
		return
	get_viewport().set_input_as_handled()

func _drive_selected() -> void:
	if _destinations.is_empty():
		return
	travel_requested.emit(selected_destination())

func _update_rows() -> void:
	for index in _rows.size():
		var row: Dictionary = _rows[index]
		var chosen := index == _selected
		var box := row["box"] as StyleBoxFlat
		box.bg_color = UiStyle.ACCENT_SOFT if chosen else UiStyle.CARD
		box.border_color = UiStyle.ACCENT if chosen else UiStyle.LINE
		box.set_border_width_all(3 if chosen else 2)
		(row["name"] as Label).add_theme_color_override(
			"font_color", UiStyle.ACCENT_DEEP if chosen else UiStyle.INK
		)
	if _destinations.is_empty():
		return
	var arrival := mini(
		_time_minutes + GameRules.TRAVEL_MINUTES, GameRules.ACTION_CUTOFF_MINUTES
	)
	UiStyle.set_primary_action(
		_drive, tr(DRIVE[selected_destination()]) % GameRules.format_time(arrival), true
	)

func _row_gui_input(event: InputEvent, index: int) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if click.double_click and index == _selected:
		_drive_selected()
		return
	select(index)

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
	card.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.CARD, 30, [0, 0, 0, 0]))
	center.add_child(card)
	var column := UiStyle.vbox(0)
	column.name = "Column"
	card.add_child(column)
	column.add_child(_header())
	var body := PanelContainer.new()
	body.name = "Body"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.SOFT, 0, [32, 20, 32, 20], false))
	column.add_child(body)
	_list = UiStyle.vbox(14)
	_list.name = "Destinations"
	body.add_child(_list)
	for index in GameRules.TRUCK_MAPS.size() - 1:
		_list.add_child(_row(index))
	var rule := ColorRect.new()
	rule.name = "Rule"
	rule.color = UiStyle.LINE
	rule.custom_minimum_size = Vector2(0, 2)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(rule)
	column.add_child(_footer())

func _header() -> PanelContainer:
	var band := UiStyle.gradient_band(HEADER_GRADIENT, 30, [32, 24, 32, 24])
	band.name = "HeaderBand"
	var row := UiStyle.hbox(18)
	row.name = "Row"
	band.add_child(row)
	var chip := PanelContainer.new()
	chip.name = "IconChip"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.custom_minimum_size = Vector2(72, 72)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.CARD, 18, [0, 0, 0, 0], false))
	row.add_child(chip)
	var truck := AtlasTexture.new()
	truck.atlas = TRUCK_SHEET
	truck.region = Rect2(14, 38, 68, 60)
	chip.add_child(UiStyle.icon(truck, 64))
	var titles := UiStyle.vbox(2)
	titles.name = "Titles"
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(titles)
	var title := UiStyle.label("Kei truck", 38, UiStyle.CARD, 900)
	title.name = "Title"
	titles.add_child(title)
	_subtitle = UiStyle.label("", 20, UiStyle.CARD, 700)
	_subtitle.name = "Subtitle"
	titles.add_child(_subtitle)
	var pill := PanelContainer.new()
	pill.name = "ClockPill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.add_theme_stylebox_override(
		"panel", UiStyle.card(Color(1.0, 1.0, 1.0, 0.35), UiStyle.PILL_RADIUS, [14, 8, 22, 8], false)
	)
	row.add_child(pill)
	var pill_row := UiStyle.hbox(10)
	pill.add_child(pill_row)
	var clock_icon := UiStyle.icon(CLOCK_ICON, 30)
	clock_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill_row.add_child(clock_icon)
	_clock = UiStyle.label("06:00", 30, UiStyle.CARD, 900)
	_clock.name = "Clock"
	pill_row.add_child(_clock)
	return band

func _row(index: int) -> PanelContainer:
	var row := PanelContainer.new()
	row.name = "Row_%d" % index
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.gui_input.connect(_row_gui_input.bind(index))
	var box := UiStyle.card(UiStyle.SOFT, 20, [14, 12, 26, 12], false)
	box.border_color = UiStyle.LINE
	box.set_border_width_all(2)
	row.add_theme_stylebox_override("panel", box)
	var line := UiStyle.hbox(18)
	line.name = "Line"
	row.add_child(line)
	var tile := PanelContainer.new()
	tile.name = "Tile"
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.custom_minimum_size = Vector2(72, 72)
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.CARD, 14, [0, 0, 0, 0], false))
	line.add_child(tile)
	var icon := UiStyle.icon(null, 56)
	icon.name = "Icon"
	tile.add_child(icon)
	var texts := UiStyle.vbox(4)
	texts.name = "Texts"
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(texts)
	var name_label := UiStyle.label("", 26, UiStyle.INK, 900)
	name_label.name = "Name"
	texts.add_child(name_label)
	var note := UiStyle.label("", 18, UiStyle.INK_MUTED, 700)
	note.name = "Note"
	texts.add_child(note)
	var drive := UiStyle.vbox(0)
	drive.name = "Drive"
	drive.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(drive)
	var caption := UiStyle.label("Drive", 14, UiStyle.INK_MUTED, 900)
	caption.name = "Caption"
	caption.uppercase = true
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	drive.add_child(caption)
	var minutes := UiStyle.label("", 30, UiStyle.INK, 900)
	minutes.name = "Minutes"
	minutes.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	drive.add_child(minutes)
	_rows.append({"box": box, "icon": icon, "name": name_label, "note": note, "minutes": minutes})
	return row

func _footer() -> MarginContainer:
	var margin := MarginContainer.new()
	margin.name = "Footer"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in [["left", 32], ["top", 16], ["right", 32], ["bottom", 20]]:
		margin.add_theme_constant_override("margin_" + side[0], side[1])
	var row := UiStyle.hbox(14)
	row.name = "Row"
	margin.add_child(row)
	var keys := UiStyle.hbox(4)
	keys.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(keys)
	keys.add_child(UiStyle.keycap("W", true))
	var down := UiStyle.key_hint("S", "destination")
	keys.add_child(down)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var stay := UiStyle.hit_button(UiStyle.key_hint("Esc", "stay"), Vector2(96, 52))
	stay.name = "Stay"
	stay.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stay.pressed.connect(func() -> void: close_requested.emit())
	row.add_child(stay)
	_drive = UiStyle.primary_action("Enter", "")
	_drive.name = "DriveButton"
	_drive.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_drive.pressed.connect(_drive_selected)
	row.add_child(_drive)
	return margin
