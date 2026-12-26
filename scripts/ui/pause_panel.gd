class_name PausePanel
extends Control
## The phone home screen (HPA-1113): a code-built PhoneFrame over a dimmed
## world, holding the lock clock, a 3x2 shortcut grid, a Controls view, the
## Resume/Back action button and the Controls tile beside it. GameHud feeds it
## the clock, day/weather summary and unread count and routes its app
## requests; it owns presentation only.

signal app_requested(id: StringName)
signal resume_requested

const TITLE_WALLPAPER := preload("res://assets/ui/backgrounds/title.png")
const PLAY_ICON := preload("res://assets/ui/icons/play.svg")
const SUN_ICON := preload("res://assets/ui/icons/sun.png")
const RAIN_ICON := preload("res://assets/ui/icons/rain.png")
const MOVEMENT_ICON := preload("res://assets/ui/icons/movement.png")
const HOE_ICON := preload("res://assets/ui/icons/hoe.png")
const SEEDS_ICON := preload("res://assets/ui/icons/seeds.png")
const DIALOGUE_ICON := preload("res://assets/ui/icons/dialogue.png")

const TILE_SIZE := 128
const TILE_COLUMN_GAP := 34
const TILE_ROW_GAP := 32
## The grid's top edge below the phone's outer top edge (spec: 342 px);
## Home starts 72 px down, inside the phone screen's bezel and status bar.
const VIEWS_TOP := 270
const VIEWS_HEIGHT := 400
const CONTROLS_WIDTH := 456
const ACTION_SIZE := Vector2(348, 78)
const ACTION_ROW_GAP := 20
const CONTROLS_TILE_SIZE := 80

var _frame: PhoneFrame
var _day: Label
var _weather_icon: TextureRect
var _weather_word := "Sunny"
var _lock_time: Label
var _app_grid: GridContainer
var _controls_view: PanelContainer
var _controls_title: Label
var _controls_tile: Button
var _messages_tile: Button
var _action_icon: TextureRect
var _action_label: Label
var _showing_controls := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	show_home()
	visible = false

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed(&"open_settings"):
		app_requested.emit(&"settings")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"toggle_controls"):
		if _showing_controls:
			show_home()
		else:
			show_controls()
		get_viewport().set_input_as_handled()
		return
	if _showing_controls and event.is_action_pressed(&"ui_cancel"):
		show_home()
		get_viewport().set_input_as_handled()

## GameHud.render() supplies the session clock already formatted.
func set_status_time(time_text: String) -> void:
	_frame.set_status_time(time_text)
	_lock_time.text = time_text

func status_time_text() -> String:
	return _frame.status_time_text()

func set_day_weather(day: int, weather_key: StringName) -> void:
	_day.text = DateText.with_weekday(day)
	var rainy := weather_key == GameRules.weather_key(GameRules.Weather.RAINY)
	_weather_icon.texture = RAIN_ICON if rainy else SUN_ICON
	_weather_word = "Rainy" if rainy else "Sunny"
	_weather_icon.tooltip_text = _weather_word

## The date line's "Mon 1 Mar · Sunny" summary, for tests.
func day_weather_text() -> String:
	return "%s · %s" % [_day.text, _weather_word]

## The unread circle and yellow ring on the Messages tile.
func set_unread(count: int) -> void:
	AppShortcuts.set_unread(_messages_tile, count)
	var surface := _messages_tile.get_node_or_null("Surface") as Panel
	if surface != null:
		var box := surface.get_theme_stylebox("panel") as StyleBoxFlat
		if box != null:
			if count > 0:
				box.border_color = UiStyle.ACTION
				box.set_border_width_all(5)
			else:
				box.set_border_width_all(0)

func show_controls() -> void:
	_showing_controls = true
	_app_grid.visible = false
	_controls_view.visible = true
	_controls_tile.visible = false
	_set_action("Back", true)

func show_home() -> void:
	_showing_controls = false
	_app_grid.visible = true
	_controls_view.visible = false
	_controls_tile.visible = true
	_set_action("Resume", false)

func is_showing_controls() -> bool:
	return _showing_controls

func _set_action(caption: String, mirrored: bool) -> void:
	_action_label.text = caption
	_action_icon.flip_h = mirrored

func _on_action_pressed() -> void:
	if _showing_controls:
		show_home()
	else:
		resume_requested.emit()

func _build() -> void:
	_frame = UiStyle.phone_mount(self)
	_frame.set_status_paused(true)
	_frame.set_screen_backplate(
		UiStyle.wallpaper_texture(
			TITLE_WALLPAPER,
			Vector2i(
				int(PhoneFrame.PHONE_SIZE.x) - 28,
				int(PhoneFrame.PHONE_SIZE.y) - 28,
			),
			PhoneFrame.SCREEN_RADIUS,
			Color(10.0 / 255.0, 10.0 / 255.0, 30.0 / 255.0, 0.25),
			Color(10.0 / 255.0, 10.0 / 255.0, 30.0 / 255.0, 0.7),
		)
	)

	var home := Control.new()
	home.name = "Home"
	home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_frame.content_mount().add_child(home)
	var layout := MarginContainer.new()
	layout.name = "Layout"
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in [["left", 22], ["top", 12], ["right", 22], ["bottom", 10]]:
		layout.add_theme_constant_override("margin_" + side[0], side[1])
	home.add_child(layout)
	var column := UiStyle.vbox(0)
	column.name = "Column"
	layout.add_child(column)
	column.add_child(_lock_block())

	var views := UiStyle.hbox(0)
	views.name = "Views"
	views.alignment = BoxContainer.ALIGNMENT_CENTER
	views.mouse_filter = Control.MOUSE_FILTER_IGNORE
	views.anchor_left = 0.0
	views.anchor_right = 1.0
	views.anchor_top = 0.0
	views.anchor_bottom = 0.0
	views.offset_left = 0.0
	views.offset_right = 0.0
	views.offset_top = VIEWS_TOP
	views.offset_bottom = VIEWS_TOP + VIEWS_HEIGHT
	home.add_child(views)
	_app_grid = _build_grid()
	views.add_child(_app_grid)
	_controls_view = _build_controls_card()
	views.add_child(_controls_view)

	var footer := _frame.footer_mount()
	var lead := Control.new()
	lead.name = "Lead"
	lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(lead)
	var actions := UiStyle.hbox(ACTION_ROW_GAP)
	actions.name = "Actions"
	footer.add_child(actions)
	var trail := Control.new()
	trail.name = "Trail"
	trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(trail)
	var resume := _build_action()
	resume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(resume)
	var controls := AppShortcuts.entry(&"controls")
	_controls_tile = AppShortcuts.tile(controls, CONTROLS_TILE_SIZE, controls["hue"], true)
	_controls_tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_controls_tile.pressed.connect(func() -> void: app_requested.emit(&"controls"))
	actions.add_child(_controls_tile)

func _lock_block() -> VBoxContainer:
	var lock := UiStyle.vbox(2)
	lock.name = "LockBlock"
	_lock_time = UiStyle.shadowed_label("09:20", 86, 900)
	_lock_time.name = "LockTime"
	_lock_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock.add_child(_lock_time)
	var day_row := UiStyle.hbox(8)
	day_row.name = "DayLine"
	day_row.alignment = BoxContainer.ALIGNMENT_CENTER
	day_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lock.add_child(day_row)
	_weather_icon = UiStyle.icon(SUN_ICON, 42)
	_weather_icon.name = "WeatherIcon"
	_weather_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_weather_icon.mouse_filter = Control.MOUSE_FILTER_PASS
	_weather_icon.tooltip_text = "Sunny"
	day_row.add_child(_weather_icon)
	_day = UiStyle.shadowed_label("", 28, 800)
	_day.name = "Day"
	_day.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	day_row.add_child(_day)
	return lock

func _build_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.name = "AppGrid"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", TILE_COLUMN_GAP)
	grid.add_theme_constant_override("v_separation", TILE_ROW_GAP)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for entry in AppShortcuts.phone_entries():
		var cell := UiStyle.vbox(4)
		cell.name = "%sCell" % String(entry["caption"]).replace(" ", "")
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var hue: Color = entry["hue"]
		var id: StringName = entry["id"]
		var tile := AppShortcuts.tile(entry, TILE_SIZE, hue, true)
		tile.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tile.pressed.connect(func() -> void: app_requested.emit(id))
		if id == &"messages":
			_messages_tile = tile
		cell.add_child(tile)
		var caption := UiStyle.shadowed_label(entry["caption"] as String, 21, 800)
		caption.name = "Caption"
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(caption)
		grid.add_child(cell)
	return grid

func _build_controls_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "ControlsCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(CONTROLS_WIDTH, 0)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.add_theme_stylebox_override(
		"panel", UiStyle.card(UiStyle.HUD_CARD, 24, [20, 16, 20, 16])
	)
	var column := UiStyle.vbox(10)
	column.name = "Column"
	card.add_child(column)
	_controls_title = UiStyle.label("Controls", 24, UiStyle.INK, 900)
	_controls_title.name = "Title"
	column.add_child(_controls_title)
	column.add_child(_controls_row(
		MOVEMENT_ICON, "Move & face", ["W", "A", "S", "D"],
		"Walk; you face the tile you'll work", "MoveRow",
	))
	column.add_child(_controls_row(
		HOE_ICON, "Work (hold)", ["Space"],
		"Till, plant, water, harvest or gather. Hold to keep going.", "WorkRow",
	))
	column.add_child(_controls_row(
		SEEDS_ICON, "Pick seed", ["1-8"],
		"Pick a seed slot (arrange them in Bag).", "SwitchRow",
	))
	column.add_child(_controls_row(
		DIALOGUE_ICON, "Interact", ["E"],
		"Talk, shop, bin, door, bed, truck, workbench", "InteractRow",
	))
	return card

func _controls_row(
	icon: Texture2D,
	caption: String,
	keys: Array,
	hint: String,
	row_name: String,
) -> HBoxContainer:
	var row := UiStyle.hbox(12)
	row.name = row_name
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.tooltip_text = hint
	var icon_rect := UiStyle.icon(icon, 32)
	icon_rect.name = "Icon"
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon_rect)
	var caption_label := UiStyle.label(caption, 20, UiStyle.INK, 800)
	caption_label.name = "Caption"
	caption_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption_label)
	var caps := UiStyle.hbox(4)
	caps.name = "Keys"
	caps.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caps)
	for key in keys:
		var key_text := String(key)
		caps.add_child(UiStyle.keycap(key_text, true, key_text == "Space"))
	return row

func _build_action() -> Button:
	var pill := PanelContainer.new()
	pill.name = "Pill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill_box := UiStyle.card(UiStyle.ACTION, UiStyle.PILL_RADIUS, [24, 7, 8, 7], false)
	pill_box.border_color = UiStyle.ACTION_EDGE
	pill_box.border_width_bottom = 4
	pill.add_theme_stylebox_override("panel", pill_box)
	var row := UiStyle.hbox(12)
	row.name = "Row"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	pill.add_child(row)
	_action_icon = UiStyle.icon(PLAY_ICON, 36)
	_action_icon.name = "Icon"
	_action_icon.self_modulate = UiStyle.INK
	_action_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_action_icon)
	_action_label = UiStyle.label("Resume", 32, UiStyle.INK, 900)
	_action_label.name = "Text"
	_action_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_action_label)
	var key := UiStyle.action_keycap("Esc")
	key.name = "Key"
	key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(key)
	var button := UiStyle.hit_button(pill, ACTION_SIZE)
	button.name = "Resume"
	button.pressed.connect(_on_action_pressed)
	return button
