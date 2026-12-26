class_name CalendarPanel
extends Control
## The calendar phone app: a month page (HPA-1271). Q and E page through the
## twelve months ahead on a strip coloured by season; once a month has closed
## the page before the current one is that month instead (HPA-958). A page
## marks today, the Harvest Market on the month's last day, the weather so far
## this month and all of last month's (never a forecast) and each planted
## crop's earliest harvest, computed from
## the farm snapshot; the Coming Up card lists those days in order. GameHud
## owns the modal; the panel owns only which page it shows.

signal close_requested

const WEATHER_TEXTURES := {
	&"sunny": "res://assets/ui/icons/sun.png",
	&"rainy": "res://assets/ui/icons/rain.png",
}
const MARKET_ICON := preload("res://assets/ui/icons/market.png")
const MONTHS := 12
## Six weeks of seven days hold any month on a Monday-first grid.
const GRID_SLOTS := 42
const CELL_HEIGHT := 50
const COMING_UP_CROP_LIMIT := 3
const COMING_UP_NAMED_CROPS := 3
const COMING_UP_VIEW_HEIGHT := 132.0
const COMING_UP_SCROLL_STEP := 44

var _snapshot: Dictionary = {}
var _frame: PhoneFrame
## How many months past the current one the page shows, 0..11; the last one
## is last month, when there is one.
var _page := 0
var _season_tag: SlantTag
var _strip: Array[Dictionary] = []
var _month_title: Label
var _market_note: Label
var _cells: Array[Dictionary] = []
var _coming_rows: VBoxContainer
var _coming_scroll: ScrollContainer
var _coming_hint: Label
var _today_texture: Texture2D
var _coming_signature := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	visible = false
	_update_calendar()

func open_panel(snapshot: Dictionary) -> void:
	_page = 0
	_coming_scroll.scroll_vertical = 0
	present(snapshot)
	visible = true

func present(snapshot: Dictionary) -> void:
	_snapshot = snapshot.duplicate(true)
	_update_calendar()

## GameHud.render() supplies the session clock already formatted.
func set_status_time(time_text: String) -> void:
	_frame.set_status_time(time_text)

func status_time_text() -> String:
	return _frame.status_time_text()

## Pages forward (1) or back (-1), wrapping round the twelve pages.
func turn_page(step: int) -> void:
	_page = posmod(_page + step, MONTHS)
	_update_calendar()

func page() -> int:
	return _page

## The day counter of the shown month's 1st.
func page_start() -> int:
	var start := CalendarRules.month_start(_current_day())
	if _page == MONTHS - 1 and start > 1:
		return CalendarRules.month_start(start - 1)
	for _step in _page:
		start = CalendarRules.next_month_start(start)
	return start

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("panel_tab_left"):
		turn_page(-1)
	elif event.is_action_pressed("panel_tab_right"):
		turn_page(1)
	elif event.is_action_pressed("move_up") or event.is_action_pressed("move_down"):
		if not _scroll_coming_up(-1 if event.is_action_pressed("move_up") else 1):
			return
	else:
		return
	get_viewport().set_input_as_handled()

func _scroll_coming_up(direction: int) -> bool:
	if _coming_scroll == null or _coming_rows == null:
		return false
	var rows_height := _coming_rows.get_combined_minimum_size().y
	var max_scroll := int(maxf(0.0, rows_height - _coming_scroll.size.y))
	if max_scroll <= 0:
		return false
	# One row a press, so the view stays on whole rows.
	var step := COMING_UP_SCROLL_STEP
	if _coming_rows.get_child_count() > 0:
		step = int((_coming_rows.get_child(0) as Control).get_combined_minimum_size().y)
	_coming_scroll.scroll_vertical = clampi(
		_coming_scroll.scroll_vertical + direction * step, 0, max_scroll
	)
	return true

## Read-only seam for tests: the rendered state of one day of the shown month.
func day_state(day_of_month: int) -> Dictionary:
	var slot := _slot_for(day_of_month)
	if slot < 0:
		return {}
	var cell: Dictionary = _cells[slot]
	var weather_icon := cell["weather"] as TextureRect
	var readiness_icon := cell["readiness_icon"] as TextureRect
	return {
		"today": (cell["today_fill"] as TextureRect).visible,
		"market": (cell["market"] as TextureRect).visible,
		"past": bool(cell.get("past", false)),
		"weather_known": weather_icon.visible and weather_icon.texture != null,
		"readiness_kinds": (cell["kinds"] as Array).duplicate(),
		"readiness_icon_path": (
			readiness_icon.texture.resource_path
			if readiness_icon.visible and readiness_icon.texture != null
			else ""
		),
	}

func month_title_text() -> String:
	return _month_title.text

func market_note_text() -> String:
	return _market_note.text

func season_tag_text() -> String:
	return (_season_tag.get_node("Text") as Label).text

## The strip's selected month, as its shown label.
func strip_selected_text() -> String:
	for chip in _strip:
		if bool(chip["selected"]):
			return (chip["label"] as Label).text
	return ""

func coming_up_row_texts() -> Array[String]:
	var texts: Array[String] = []
	for child in _coming_rows.get_children():
		var label := (child as Control).find_child("Text", true, false) as Label
		if label != null:
			texts.append(label.text)
	return texts

func coming_up_day_texts() -> Array[String]:
	var texts: Array[String] = []
	for child in _coming_rows.get_children():
		var label := (child as Control).find_child("Day", true, false) as Label
		if label != null:
			texts.append(label.text)
	return texts

func _current_day() -> int:
	return int(_snapshot.get("day", 1))

## The grid slot of a day of the shown month, or -1.
func _slot_for(day_of_month: int) -> int:
	var start := page_start()
	var length := CalendarRules.days_to_market(start) + 1
	if day_of_month < 1 or day_of_month > length:
		return -1
	return int(CalendarRules.date(start)["weekday"]) + day_of_month - 1

func _build() -> void:
	_frame = UiStyle.phone_mount(self)
	_frame.set_app_header("Calendar", "カレンダー")
	_season_tag = SlantTag.new("", [UiStyle.SEASON_COLORS[0]], UiStyle.CARD, 15)
	_season_tag.name = "SeasonTag"
	_frame.app_header_accessory().add_child(_season_tag)
	_today_texture = UiStyle.rounded_gradient_texture(
		[UiStyle.ACCENT, UiStyle.ACCENT], Vector2i(64, CELL_HEIGHT), 12
	)

	var layout := MarginContainer.new()
	layout.name = "Layout"
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in [["left", 22], ["top", -10], ["right", 22], ["bottom", 8]]:
		layout.add_theme_constant_override("margin_" + side[0], side[1])
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_frame.content_mount().add_child(layout)
	var column := UiStyle.vbox(10)
	column.name = "Column"
	layout.add_child(column)

	column.add_child(_month_strip())
	column.add_child(_month_card())
	column.add_child(_coming_up_card())
	_build_footer()

## One chip per month in calendar order, January first; the shown month
## spells its name and the rest show an initial, each in its season's hue.
func _month_strip() -> HBoxContainer:
	var strip := UiStyle.hbox(4)
	strip.name = "MonthStrip"
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	for month in range(1, MONTHS + 1):
		var chip := PanelContainer.new()
		chip.name = "Month_%02d" % month
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.custom_minimum_size = Vector2(28, 34)
		var box := UiStyle.card(UiStyle.CARD, 10, [6, 2, 6, 2], false)
		chip.add_theme_stylebox_override("panel", box)
		var label := UiStyle.label("", 15, UiStyle.INK, 900)
		label.name = "Label"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		chip.add_child(label)
		strip.add_child(chip)
		_strip.append({"chip": chip, "box": box, "label": label, "selected": false})
	return strip

func _month_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "Month"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UiStyle.card(UiStyle.CARD, 20, [14, 12, 14, 14], false)
	box.shadow_color = Color(0.16, 0.04, 0.16, 0.06)
	box.shadow_size = 14
	box.shadow_offset = Vector2(0, 4)
	card.add_theme_stylebox_override("panel", box)
	var column := UiStyle.vbox(6)
	column.name = "Column"
	card.add_child(column)
	var head := UiStyle.hbox(8)
	head.name = "Head"
	column.add_child(head)
	_month_title = UiStyle.label("", 15, UiStyle.INK_MUTED, 900)
	_month_title.name = "Title"
	_month_title.uppercase = true
	_month_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_month_title)
	_market_note = UiStyle.label("", 15, UiStyle.INK_MUTED, 900)
	_market_note.name = "MarketNote"
	head.add_child(_market_note)

	var weekdays := GridContainer.new()
	weekdays.name = "Weekdays"
	weekdays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weekdays.columns = CalendarRules.DAYS_PER_WEEK
	weekdays.add_theme_constant_override("h_separation", 6)
	column.add_child(weekdays)
	for weekday in CalendarRules.DAYS_PER_WEEK:
		var label := UiStyle.label(CalendarRules.weekday_name(weekday), 13, UiStyle.INK_MUTED, 900)
		label.name = "Weekday_%d" % weekday
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		weekdays.add_child(label)

	var grid := GridContainer.new()
	grid.name = "Days"
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.columns = CalendarRules.DAYS_PER_WEEK
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 5)
	column.add_child(grid)
	for slot in GRID_SLOTS:
		var cell := _day_cell(slot)
		grid.add_child(cell["cell"])
		_cells.append(cell)
	return card

func _day_cell(slot: int) -> Dictionary:
	var cell := PanelContainer.new()
	cell.name = "Slot_%02d" % slot
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.custom_minimum_size = Vector2(0, CELL_HEIGHT)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := UiStyle.card(UiStyle.SOFT, 12, [2, 3, 2, 3], false)
	cell.add_theme_stylebox_override("panel", box)
	var today_fill := TextureRect.new()
	today_fill.name = "TodayFill"
	today_fill.texture = _today_texture
	today_fill.set_meta(&"gradient_colors", [UiStyle.ACCENT, UiStyle.ACCENT])
	today_fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	today_fill.stretch_mode = TextureRect.STRETCH_SCALE
	today_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	today_fill.visible = false
	cell.add_child(today_fill)
	var column := UiStyle.vbox(0)
	column.name = "Rows"
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	cell.add_child(column)
	var day_label := UiStyle.label("", 17, UiStyle.INK, 900)
	day_label.name = "Day"
	day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(day_label)
	var icons := UiStyle.hbox(1)
	icons.name = "Icons"
	icons.alignment = BoxContainer.ALIGNMENT_CENTER
	icons.custom_minimum_size = Vector2(0, 18)
	column.add_child(icons)
	var weather := UiStyle.icon(null, 18)
	weather.name = "Weather"
	weather.visible = false
	icons.add_child(weather)
	var market := UiStyle.icon(MARKET_ICON, 18)
	market.name = "Market"
	market.visible = false
	icons.add_child(market)
	var readiness := UiStyle.icon(null, 18)
	readiness.name = "Readiness"
	readiness.visible = false
	icons.add_child(readiness)
	# More crops ready the same day read as a count beside the first.
	var more := UiStyle.label("", 11, UiStyle.LEAF_DEEP, 900)
	more.name = "More"
	more.visible = false
	more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icons.add_child(more)
	return {
		"cell": cell,
		"box": box,
		"today_fill": today_fill,
		"day": day_label,
		"weather": weather,
		"market": market,
		"readiness_icon": readiness,
		"more": more,
		"kinds": [],
	}

func _coming_up_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "ComingUp"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UiStyle.card(UiStyle.CARD, 20, [14, 10, 14, 8], false)
	box.shadow_color = Color(0.16, 0.04, 0.16, 0.06)
	box.shadow_size = 14
	box.shadow_offset = Vector2(0, 4)
	card.add_theme_stylebox_override("panel", box)
	var column := UiStyle.vbox(2)
	card.add_child(column)
	var head := UiStyle.hbox(8)
	head.name = "Head"
	column.add_child(head)
	var title := UiStyle.label("Coming Up", 15, UiStyle.INK_MUTED, 900)
	title.name = "Title"
	title.uppercase = true
	head.add_child(title)
	var head_spacer := Control.new()
	head_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(head_spacer)
	_coming_hint = UiStyle.label("", 13, UiStyle.INK_MUTED, 800)
	_coming_hint.name = "ScrollHint"
	_coming_hint.visible = false
	head.add_child(_coming_hint)
	var scroll := ScrollContainer.new()
	scroll.name = "ComingScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	_coming_scroll = scroll
	_coming_rows = UiStyle.vbox(0)
	_coming_rows.name = "Rows"
	_coming_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_coming_rows)
	return card

func _coming_up_row() -> PanelContainer:
	var row := PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UiStyle.card(Color(1.0, 1.0, 1.0, 0.0), 0, [4, 6, 4, 6], false)
	box.border_color = UiStyle.LINE
	box.border_width_bottom = 1
	row.add_theme_stylebox_override("panel", box)
	var line := UiStyle.hbox(10)
	line.name = "Line"
	row.add_child(line)
	var day := UiStyle.label("", 16, UiStyle.ACCENT_DEEP, 900)
	day.name = "Day"
	day.custom_minimum_size = Vector2(72, 0)
	day.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(day)
	var icons := UiStyle.hbox(4)
	icons.name = "Icons"
	icons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(icons)
	var text := UiStyle.label("", 17, UiStyle.INK, 800)
	text.name = "Text"
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	return row

func _build_footer() -> void:
	var footer := _frame.footer_mount()
	var pages := UiStyle.hbox(6)
	pages.name = "PageKeys"
	var previous := UiStyle.hit_button(UiStyle.keycap("Q", true))
	previous.name = "PreviousMonth"
	previous.pressed.connect(turn_page.bind(-1))
	pages.add_child(previous)
	var next := UiStyle.hit_button(UiStyle.key_hint("E", "month"))
	next.name = "NextMonth"
	next.pressed.connect(turn_page.bind(1))
	pages.add_child(next)
	footer.add_child(pages)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	var close_button := UiStyle.hit_button(UiStyle.key_hint("C", "close"))
	close_button.name = "CloseButton"
	close_button.pressed.connect(close_requested.emit)
	footer.add_child(close_button)

func _update_calendar() -> void:
	if _frame == null:
		return
	var current_day := _current_day()
	var start := page_start()
	var first := CalendarRules.date(start)
	var length := CalendarRules.days_to_market(start) + 1
	var market_day := start + length - 1
	var season_hue: Color = UiStyle.SEASON_COLORS[first["season"]]
	_season_tag.set_tag(DateText.season_year(start), [season_hue])
	_month_title.text = "%s · %s" % [
		tr(CalendarRules.month_name(first["month"])),
		tr(CalendarRules.season_name(first["season"])),
	]
	_market_note.text = tr("Market · %s") % DateText.short(market_day)
	_update_strip(int(first["month"]))

	var this_month_start := CalendarRules.month_start(current_day)
	var history: Array = []
	if start == this_month_start:
		history = _snapshot.get("weather_history", [])
	elif start < this_month_start:
		history = _snapshot.get("last_month_weather", [])
	var readiness := _readiness_markers(current_day)
	var offset := int(first["weekday"])
	for slot in GRID_SLOTS:
		var cell: Dictionary = _cells[slot]
		var day_of_month := slot - offset + 1
		var in_month := day_of_month >= 1 and day_of_month <= length
		var cell_control := cell["cell"] as Control
		# Leading slots stay as spacers; trailing ones fold away.
		cell_control.visible = day_of_month <= length
		var box := cell["box"] as StyleBoxFlat
		var day := start + day_of_month - 1
		var is_today := in_month and day == current_day
		var is_market := in_month and day == market_day
		box.bg_color = (
			UiStyle.WARN if is_market
			else UiStyle.SOFT if in_month
			else Color(1.0, 1.0, 1.0, 0.0)
		)
		cell["past"] = in_month and day < current_day
		cell_control.modulate = Color.WHITE
		(cell["today_fill"] as TextureRect).visible = is_today
		var day_label := cell["day"] as Label
		day_label.text = "%d" % day_of_month if in_month else ""
		day_label.add_theme_color_override(
			"font_color",
			UiStyle.CARD if is_today
			else UiStyle.WARN_INK if is_market
			else UiStyle.INK_MUTED if in_month and day < current_day
			else UiStyle.INK,
		)
		(cell["market"] as TextureRect).visible = is_market
		var weather := cell["weather"] as TextureRect
		var history_index := day_of_month - 1
		var kinds: Array = readiness.get(day, []) if in_month else []
		# On today's market two ripe crops fill the row; weather then gives way
		# so the column keeps its width.
		weather.visible = (
			in_month and history_index < history.size() and not (is_market and kinds.size() > 1)
		)
		if weather.visible:
			weather.texture = load(
				WEATHER_TEXTURES.get(StringName(history[history_index]), WEATHER_TEXTURES[&"sunny"])
			) as Texture2D
		cell["kinds"] = kinds
		var readiness_icon := cell["readiness_icon"] as TextureRect
		readiness_icon.visible = not kinds.is_empty()
		if readiness_icon.visible:
			readiness_icon.texture = UiStyle.crop_texture(int(kinds[0]))
		var more := cell["more"] as Label
		more.visible = kinds.size() > 1
		more.text = "+%d" % (kinds.size() - 1)
		more.add_theme_color_override(
			"font_color", UiStyle.CARD if is_today else UiStyle.LEAF_DEEP
		)
	_update_coming_up(current_day, readiness)

## Colours each month chip by its season and spells out the shown one.
func _update_strip(shown_month: int) -> void:
	for index in _strip.size():
		var month := index + 1
		var chip: Dictionary = _strip[index]
		var selected := month == shown_month
		chip["selected"] = selected
		var hue: Color = UiStyle.SEASON_COLORS[CalendarRules.season_of_month(month)]
		var box := chip["box"] as StyleBoxFlat
		box.bg_color = hue if selected else hue.lerp(UiStyle.CARD, 0.82)
		var label := chip["label"] as Label
		label.add_theme_color_override("font_color", UiStyle.CARD if selected else hue.darkened(0.2))
		if selected:
			label.text = tr(CalendarRules.month_name(month))
		else:
			# A translated short name that starts with a digit ("3月") reads
			# better as the month number.
			var initial := tr(CalendarRules.month_short_name(month)).left(1)
			label.text = "%d" % month if initial.is_valid_int() else initial

func _coming_up_entries(current_day: int, readiness: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var days := readiness.keys()
	days.sort()
	var shown := mini(days.size(), COMING_UP_CROP_LIMIT)
	for index in shown:
		var day: int = days[index]
		entries.append({"day": day, "rank": 0, "kinds": readiness[day]})
	if days.size() > shown:
		entries.append(
			{"day": int(days[shown]), "rank": 0, "overflow": days.size() - shown}
		)
	entries.append({
		"day": CalendarRules.next_month_start(current_day) - 1, "rank": 1, "kind": &"market",
	})
	entries.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["day"]) != int(b["day"]):
				return int(a["day"]) < int(b["day"])
			return int(a["rank"]) < int(b["rank"])
	)
	return entries

func _update_coming_up(current_day: int, readiness: Dictionary) -> void:
	var signature := "%s|%d|%s" % [TranslationServer.get_locale(), current_day, str(readiness)]
	if signature == _coming_signature:
		return
	_coming_signature = signature
	for child in _coming_rows.get_children():
		_coming_rows.remove_child(child)
		child.queue_free()
	var entries := _coming_up_entries(current_day, readiness)
	for index in entries.size():
		var entry: Dictionary = entries[index]
		var row := _coming_up_row()
		var day := row.find_child("Day", true, false) as Label
		var icons := row.find_child("Icons", true, false) as Control
		var text := row.find_child("Text", true, false) as Label
		if entry.has("kinds"):
			day.text = DateText.short(int(entry["day"]))
			var names: Array[String] = []
			for kind in entry["kinds"]:
				icons.add_child(UiStyle.icon(UiStyle.crop_texture(int(kind)), 24))
				names.append(tr(GameRules.crop_display_name(int(kind))))
			var today := int(entry["day"]) == current_day
			# Up to three names wrap beside the icons; more crops read as a count.
			if names.size() > COMING_UP_NAMED_CROPS:
				text.text = (
					tr("%d crops ready today") if today else tr("%d crops earliest harvest")
				) % names.size()
			else:
				text.text = (
					tr("%s ready today") if today else tr("%s earliest harvest")
				) % " · ".join(names)
		elif entry.has("overflow"):
			day.text = ""
			text.text = tr("+%d more earliest days") % int(entry["overflow"])
		else:
			day.text = DateText.short(int(entry["day"]))
			icons.add_child(UiStyle.icon(MARKET_ICON, 24))
			text.text = tr("Town harvest market")
		if index == entries.size() - 1:
			var box := row.get_theme_stylebox("panel") as StyleBoxFlat
			box.border_width_bottom = 0
		_coming_rows.add_child(row)
	_coming_scroll.custom_minimum_size = Vector2(0, COMING_UP_VIEW_HEIGHT)
	_coming_hint.text = tr("W/S more")
	_fit_coming_scroll()

func _fit_coming_scroll() -> void:
	await get_tree().process_frame
	if not is_inside_tree() or _coming_rows == null:
		return
	# Whole rows only: a row cut through its text reads as a glitch. Every
	# row takes the tallest row's height, so each W/S step and the bottom
	# clamp land on a row edge even when a crop row wraps.
	var rows := _coming_rows.get_children()
	var row_height := 0.0
	for row in rows:
		row_height = maxf(row_height, (row as Control).get_combined_minimum_size().y)
	row_height = ceilf(row_height)
	for row in rows:
		(row as Control).custom_minimum_size.y = row_height
	var shown := 0
	if row_height > 0.0:
		shown = clampi(floori((COMING_UP_VIEW_HEIGHT + 1.0) / row_height), 1, rows.size())
	_coming_scroll.custom_minimum_size.y = shown * row_height
	_coming_hint.visible = rows.size() > shown

## Crop kinds by the day counter each planted crop can first be harvested,
## if watered every night from today. A crop that would wither at the season
## change first gets no marker (HPA-1272).
func _readiness_markers(current_day: int) -> Dictionary:
	var result: Dictionary = {}
	for entry_variant in _snapshot.get("farm", []):
		var entry: Dictionary = entry_variant
		var crop_variant: Variant = entry.get("crop", null)
		if crop_variant == null:
			continue
		var crop: Dictionary = crop_variant
		var kind := GameRules.CROP_KEYS.find(StringName(crop["kind"]))
		var ready_day := GameRules.earliest_ready_day(kind, int(crop["growth"]), current_day)
		if ready_day > GameRules.season_run_end(kind, current_day):
			continue
		var kinds: Array = result.get(ready_day, [])
		if not kinds.has(kind):
			kinds.append(kind)
			kinds.sort()
		result[ready_day] = kinds
	return result
