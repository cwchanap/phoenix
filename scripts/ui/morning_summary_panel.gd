class_name MorningSummaryPanel
extends Control

signal acknowledged

const INTRO_WALLPAPER := preload("res://assets/ui/backgrounds/intro.png")
const SUN_ICON := preload("res://assets/ui/icons/sun.png")
const RAIN_ICON := preload("res://assets/ui/icons/rain.png")
const MONEY_ICON := preload("res://assets/ui/icons/money-bag.png")
const SAVE_ICON := preload("res://assets/ui/icons/save.png")
const GROWTH_ICON := preload("res://assets/ui/icons/growth.png")
const COIN_STACK_ICON := preload("res://assets/ui/icons/coin-stack.png")
const PARCEL_ICON := preload("res://assets/ui/icons/parcel.png")
const CALENDAR_ICON := preload("res://assets/ui/icons/calendar.png")
const RAIN_TILE := Color("4d8dff")
const DIARY_HEADING_INK := Color("806479")
const SAVE_STATUS_MAX_SHOWN := 2
## 64 px since HPA-1339 (so six shipped crops and a five-item parcel fit), 44
## since HPA-992 (so a five-item parcel listed by name does too).
const LOCK_CLOCK_SIZE := 44
const SAVE_STATUS_WIDTH := 420.0
const SAVE_STATUS_SCROLL_STEP := 30
## Up to six shipped items sit two to a row with names and amounts
## (HPA-1339). More than that (HPA-1272) fold into five count chips a row, so
## all fifteen sellable items (HPA-1274) are as tall as six named rows; the
## Bank headline still carries the total. Both span the Bank card's full
## width so three-digit counts and five-digit amounts fit.
const COMPACT_SHIPMENTS := 6
## A parcel of up to this many items lists them one to a line; a bigger one
## sits two to a line, so a five-item parcel still fits the phone (HPA-992).
const SINGLE_COLUMN_PARCEL := 3
const DENSE_COLUMNS := 5

var _frame: PhoneFrame
var _day_line: Label
var _weather_tail: Label
var _lock_clock: Label
var _weather_tile_box: StyleBoxFlat
var _weather_icon: TextureRect
var _card_values: Array[Label] = []
var _card_captions: Array[Label] = []
var _weather_sub: Label
var _farm_sub: Label
var _withered: Label
var _season_card: PanelContainer
var _season_headline: Label
var _season_icons: HBoxContainer
var _season_withered: Label
var _shipment_single: PanelContainer
var _single_row: Dictionary
var _shipment_compact: GridContainer
var _compact_rows: Array[Dictionary] = []
var _dense_shipments := false
var _shipment_empty: Label
var _money: Label
var _delivery_card: PanelContainer
var _delivery_lines: GridContainer
var _delivery_overflow: Label
var _diary_line: Label
var _diary_heading: Label
var _diary_card: PanelContainer
var _action_text: Label
var _save_status: Label
var _save_status_card: PanelContainer
var _save_status_scroll: ScrollContainer
var _save_hint: Label
var _save_head_row: HBoxContainer
var _save_head_spacer: Control
var _acknowledge: Button
var _save_badge: PanelContainer
var _save_caption: Label
var _save_state: StringName = &"idle"
var _badge_ok := UiStyle.card(
	UiStyle.MINT, UiStyle.PILL_RADIUS, [12, 4, 12, 4], false
)
var _badge_error := UiStyle.card(
	UiStyle.BAD_SOFT, UiStyle.PILL_RADIUS, [12, 4, 12, 4], false
)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_acknowledge.pressed.connect(_on_acknowledge_pressed)
	visible = false

## `field_unseen`: a farm scene is still to show what the night did to the
## field, so the season card does not count what withered (PHX-77).
func present(summary: Dictionary, field_unseen := false) -> void:
	var completed_day := int(summary.get("completed_day", 0))
	var next_day := int(summary.get("next_day", 0))
	_day_line.text = "%s → %s" % [DateText.short(completed_day), DateText.short(next_day)]

	var weather := StringName(summary.get("next_weather", &"sunny"))
	var rainy := weather == GameRules.weather_key(GameRules.Weather.RAINY)
	_weather_tail.text = "· %s" % tr("Rainy" if rainy else "Sunny")
	_weather_tile_box.bg_color = RAIN_TILE if rainy else UiStyle.SUN
	_weather_icon.texture = RAIN_ICON if rainy else SUN_ICON
	_card_values[0].text = "Rain all day" if rainy else "Sunny all day"
	_weather_sub.text = (
		"No watering needed today." if rainy else "Water as usual."
	)

	var crops_advanced := int(summary.get("crops_advanced", 0))
	if crops_advanced <= 0:
		_card_values[1].text = "No crops grew overnight"
	elif crops_advanced == 1:
		_card_values[1].text = tr("%d crop grew overnight") % crops_advanced
	else:
		_card_values[1].text = tr("%d crops grew overnight") % crops_advanced
	_farm_sub.text = tr("Stamina is back to %d.") % GameRules.MAX_STAMINA

	var crops_withered := int(summary.get("crops_withered", 0))
	_withered.visible = crops_withered > 0
	if _withered.visible:
		_withered.text = (
			tr("%d CROP WITHERED") if crops_withered == 1 else tr("%d CROPS WITHERED")
		) % crops_withered

	_render_season(
		completed_day, next_day, 0 if field_unseen else int(summary.get("season_withered", 0))
	)

	var income := int(summary.get("shipping_income", 0))
	_card_values[2].text = (
		tr("Shipping payout %s") % MoneyText.gain(income) if income > 0 else "No shipping payout"
	)

	var shipments: Array = summary.get("shipments", [])
	assert(shipments.size() <= _compact_rows.size(), "morning summary has too many shipment lines")
	_shipment_single.visible = shipments.size() == 1
	_shipment_compact.visible = shipments.size() > 1
	_shipment_empty.visible = shipments.is_empty()
	_dense_shipments = shipments.size() > COMPACT_SHIPMENTS
	_shipment_compact.columns = DENSE_COLUMNS if _dense_shipments else 2
	# HPA-955: only the compact named rows show yen amounts, so only they
	# tighten their spacing and font; dense count rows and the single row keep
	# the baseline spacing.
	_shipment_compact.add_theme_constant_override(
		"h_separation", 6 if _dense_shipments else 4
	)
	if _shipment_single.visible:
		_render_shipment_row(_single_row, shipments[0])
	for index in _compact_rows.size():
		var row := _compact_rows[index]
		var row_control := row["row"] as Control
		row_control.visible = _shipment_compact.visible and index < shipments.size()
		if row_control.visible:
			var compact_size := 13 if _dense_shipments else 12
			(row["name"] as Label).add_theme_font_size_override("font_size", compact_size)
			(row["amount"] as Label).add_theme_font_size_override("font_size", compact_size)
			(row_control.get_node("Row") as HBoxContainer).add_theme_constant_override(
				"separation", 8 if _dense_shipments else 4
			)
			_render_shipment_row(row, shipments[index], _dense_shipments)

	_money.text = MoneyText.yen(int(summary.get("money_after_shipping", 0)))
	_render_delivery(summary.get("delivered", []))
	_diary_heading.text = tr("Diary · %s") % DateText.short(next_day)
	_diary_line.text = ContentRules.diary_line(next_day)
	_diary_card.visible = _diary_line.text != ""
	_action_text.text = tr("Start %s") % DateText.long(next_day)
	visible = true

func _render_shipment_row(row: Dictionary, shipment: Dictionary, dense := false) -> void:
	var item_id := StringName(shipment.get("item", &"turnip"))
	var quantity := int(shipment.get("quantity", 0))
	(row["name"] as Label).text = (
		"×%d" % quantity if dense
		else "%s ×%d" % [tr(ItemRules.display_name(item_id)), quantity]
	)
	(row["amount"] as Label).text = MoneyText.yen(int(shipment.get("amount", 0)))
	(row["amount"] as Label).visible = not dense
	(row["icon"] as TextureRect).texture = load(ItemRules.icon_path(item_id)) as Texture2D

## Whether the morning of `next_day` opens a new season: it shows the Season
## card and, unless a farm scene is still to come, plays the season jingle.
## Day 1 starts spring but has no summary.
static func shows_season(next_day: int) -> bool:
	return next_day > 1 and CalendarRules.is_season_start(next_day)

## The season card shows only on a season's first morning (HPA-1272): the
## new season, the crops now in stock at either store, and how many of last
## season's crops withered overnight.
func _render_season(completed_day: int, next_day: int, withered: int) -> void:
	_season_card.visible = shows_season(next_day)
	if not _season_card.visible:
		return
	_season_headline.text = tr("{season} begins").format({"season": DateText.season(next_day)})
	for child in _season_icons.get_children():
		_season_icons.remove_child(child)
		child.queue_free()
	for kind in in_season_crops(next_day):
		var icon := UiStyle.icon(UiStyle.crop_texture(kind), 24)
		icon.name = String(GameRules.crop_key(kind))
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_season_icons.add_child(icon)
	var caption := UiStyle.label("now in season", 15, UiStyle.INK_MUTED, 700)
	caption.name = "Caption"
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_season_icons.add_child(caption)
	_season_withered.visible = withered > 0
	_season_withered.text = (
		tr("{count} {season} CROP WITHERED") if withered == 1 else tr("{count} {season} CROPS WITHERED")
	).format({"count": withered, "season": DateText.season(completed_day).to_upper()})

## The crops whose seeds either store stocks on `day`: the town's first.
static func in_season_crops(day: int) -> Array[int]:
	var result: Array[int] = []
	for store in [CatalogRules.Store.SEED_SHOP, CatalogRules.Store.KUMO_MART]:
		for item_id in CatalogRules.stock_for(store, day):
			var kind := CatalogRules.crop_for(item_id)
			if kind >= 0:
				result.append(kind)
	return result

## The Kumo Mart card shows only on mornings a parcel came: one line per
## item, its icon, name and count (always, ×1 included), and a tool's name
## alone (HPA-992).
func _render_delivery(delivered: Array) -> void:
	_delivery_card.visible = not delivered.is_empty()
	var warehoused := 0
	for line in delivered:
		warehoused += int(line.get("warehoused", 0))
	_delivery_overflow.visible = warehoused > 0
	_delivery_overflow.text = tr("Bag full: %d went to the warehouse") % warehoused
	for child in _delivery_lines.get_children():
		_delivery_lines.remove_child(child)
		child.queue_free()
	_delivery_lines.columns = 1 if delivered.size() <= SINGLE_COLUMN_PARCEL else 2
	for line in delivered:
		var item_id := StringName(line.get("item", &""))
		var slot := UiStyle.hbox(8)
		slot.name = String(item_id)
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var icon := UiStyle.icon(load(CatalogRules.icon_path(item_id)) as Texture2D, 20)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slot.add_child(icon)
		var item_name := UiStyle.label("", 14, UiStyle.INK, 800)
		item_name.name = "Name"
		item_name.text = _delivered_name(item_id)
		# Already translated by _delivered_name(), so it must not translate again.
		item_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		item_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slot.add_child(item_name)
		if CatalogRules.crop_for(item_id) >= 0:
			var count := UiStyle.label("×%d" % int(line.get("quantity", 0)), 14, UiStyle.KUMO_INK, 900)
			count.name = "Count"
			count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			slot.add_child(count)
		_delivery_lines.add_child(slot)

## A delivered item's name: a seed packet reads "<crop> seeds", a tool its
## own name; both translated.
func _delivered_name(item_id: StringName) -> String:
	var item_name := tr(CatalogRules.display_name(item_id))
	return tr("%s seeds") % item_name if CatalogRules.crop_for(item_id) >= 0 else item_name

func set_save_status(status: StringName, message: String = "") -> void:
	if status == &"idle" and _save_state == &"idle":
		return
	match status:
		&"idle":
			_save_state = &"idle"
			_save_status.text = ""
			_save_status.add_theme_color_override("font_color", UiStyle.BAD)
			_save_caption.text = ""
			_save_caption.add_theme_color_override("font_color", UiStyle.LEAF_DEEP)
			_save_badge.add_theme_stylebox_override("panel", _badge_ok)
			_save_status_card.visible = false
			_save_badge.visible = false
			_save_status_scroll.visible = false
			_save_hint.visible = false
			_save_head_spacer.visible = true
			_save_head_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		&"saved":
			_save_state = &"saved"
			_save_status.text = ""
			_save_status.add_theme_color_override("font_color", UiStyle.BAD)
			_save_caption.text = "Progress saved"
			_save_caption.add_theme_color_override("font_color", UiStyle.LEAF_DEEP)
			_save_badge.add_theme_stylebox_override("panel", _badge_ok)
			_save_status_card.visible = true
			_save_badge.visible = true
			_save_status_scroll.visible = false
			_save_hint.visible = false
			_save_head_spacer.visible = false
			_save_head_row.alignment = BoxContainer.ALIGNMENT_CENTER
		&"error":
			_save_state = &"error"
			_save_status.text = message
			_save_status.add_theme_color_override("font_color", UiStyle.BAD)
			_save_caption.text = "SAVE ERROR"
			_save_caption.add_theme_color_override("font_color", UiStyle.BAD)
			_save_badge.add_theme_stylebox_override("panel", _badge_error)
			_save_status_card.visible = true
			_save_badge.visible = true
			_save_status_scroll.visible = true
			_save_hint.visible = false
			_save_head_spacer.visible = true
			_save_head_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		_:
			assert(false, "unknown save status")
	# A failed save outranks the decorative lock clock: the error footer needs
	# its height on the fullest morning (parcel card, three shipments, a
	# withered warning and a two-line diary). Every card still stamps 06:00.
	if _lock_clock != null:
		_lock_clock.visible = _save_state != &"error"
	if _save_status_scroll != null:
		_save_status_scroll.scroll_vertical = 0
	if is_inside_tree():
		call_deferred(&"_sync_save_status_height")

func _sync_save_status_height() -> void:
	if (
		_save_status == null or _save_status_scroll == null
		or not _save_status_card.visible or not _save_status_scroll.visible
	):
		return
	var lines := _save_status.get_line_count()
	var line_height := _save_status.get_line_height()
	var shown := clampi(lines, 1, SAVE_STATUS_MAX_SHOWN)
	_save_status_scroll.custom_minimum_size = Vector2(
		SAVE_STATUS_WIDTH, ceilf(line_height * float(shown))
	)
	_save_hint.visible = lines > SAVE_STATUS_MAX_SHOWN

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if _save_status_scroll == null or _save_status == null or _save_status_card == null:
		return
	if not _save_status_card.visible or not _save_status_scroll.visible:
		return
	if _save_status.get_line_count() <= SAVE_STATUS_MAX_SHOWN:
		return
	var max_scroll := int(maxf(
		0.0,
		_save_status.get_combined_minimum_size().y - _save_status_scroll.size.y,
	))
	if max_scroll <= 0:
		return
	if event.is_action_pressed("move_up"):
		_save_status_scroll.scroll_vertical = maxi(
			0, _save_status_scroll.scroll_vertical - SAVE_STATUS_SCROLL_STEP
		)
	elif event.is_action_pressed("move_down"):
		_save_status_scroll.scroll_vertical = mini(
			max_scroll,
			_save_status_scroll.scroll_vertical + SAVE_STATUS_SCROLL_STEP,
		)
	else:
		return
	get_viewport().set_input_as_handled()

func set_status_time(time_text: String) -> void:
	_frame.set_status_time(time_text)

func status_time_text() -> String:
	return _frame.status_time_text()

func save_status_text() -> String:
	if _save_status_card == null or not _save_status_card.visible:
		return ""
	if _save_status_scroll != null and _save_status_scroll.visible:
		return _save_status.text
	return _save_caption.text

func summary_state() -> Dictionary:
	var shipments: Array = []
	if _shipment_single.visible:
		shipments.append({
			"name": (_single_row["name"] as Label).text,
			"amount": (_single_row["amount"] as Label).text,
		})
	else:
		for row in _compact_rows:
			if (row["row"] as Control).visible:
				shipments.append({
					"name": (row["name"] as Label).text,
					"amount": (row["amount"] as Label).text,
				})
	var card_values: Array[String] = []
	var card_captions: Array[String] = []
	for index in _card_values.size():
		card_values.append(_card_values[index].text)
		card_captions.append(_card_captions[index].text)
	var shipment_mode := "empty"
	if _shipment_single.visible:
		shipment_mode = "single"
	elif _shipment_compact.visible:
		shipment_mode = "dense" if _dense_shipments else "compact"
	return {
		"day_text": _day_line.text,
		"card_values": card_values,
		"card_captions": card_captions,
		"withered_visible": _withered.visible,
		"withered_text": _withered.text,
		"season_visible": _season_card.visible,
		"season_headline": _season_headline.text if _season_card.visible else "",
		"season_crops": _season_crop_keys(),
		"season_withered": _season_withered.text if _season_card.visible and _season_withered.visible else "",
		"shipment_mode": shipment_mode,
		"shipments": shipments,
		"money_text": _money.text,
		"delivery_visible": _delivery_card.visible,
		"delivered": _delivery_state(),
		"delivery_overflow": _delivery_overflow.text if _delivery_overflow.visible else "",
		"diary_line": _diary_line.text,
		"action_text": _action_text.text,
		"save_badge_visible": _save_badge.visible,
	}

func _season_crop_keys() -> Array[StringName]:
	var result: Array[StringName] = []
	if not _season_card.visible:
		return result
	for child in _season_icons.get_children():
		if child.is_queued_for_deletion() or not (child is TextureRect):
			continue
		result.append(StringName(child.name))
	return result

func _delivery_state() -> Array[String]:
	var result: Array[String] = []
	for slot in _delivery_lines.get_children():
		if slot.is_queued_for_deletion():
			continue
		var count := slot.get_node_or_null("Count") as Label
		result.append("%s%s" % [slot.name, "" if count == null else " " + count.text])
	return result

func _on_acknowledge_pressed() -> void:
	acknowledged.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_accept"):
		return
	get_viewport().set_input_as_handled()
	acknowledged.emit()

func _build() -> void:
	_frame = UiStyle.phone_mount(self)
	_frame.set_screen_backplate(
		UiStyle.wallpaper_texture(
			INTRO_WALLPAPER,
			Vector2i(
				int(PhoneFrame.PHONE_SIZE.x) - 28,
				int(PhoneFrame.PHONE_SIZE.y) - 28,
			),
			PhoneFrame.SCREEN_RADIUS,
			Color(10.0 / 255.0, 10.0 / 255.0, 30.0 / 255.0, 0.55),
			Color(10.0 / 255.0, 10.0 / 255.0, 30.0 / 255.0, 0.72),
		)
	)
	_frame.set_status_time_visible(false)

	var layout := MarginContainer.new()
	layout.name = "Layout"
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in [["left", 20], ["top", 0], ["right", 20], ["bottom", 0]]:
		layout.add_theme_constant_override("margin_" + side[0], side[1])
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_frame.content_mount().add_child(layout)
	var column := UiStyle.vbox(2)
	column.name = "Column"
	layout.add_child(column)

	column.add_child(_lock_header())

	var season := _notification_card("Season", UiStyle.VIOLET, CALENDAR_ICON)
	_season_card = season["card"]
	_season_card.visible = false
	_season_headline = season["headline"] as Label
	_season_icons = UiStyle.hbox(4)
	_season_icons.name = "SeasonCrops"
	season["lines"].add_child(_season_icons)
	_season_withered = UiStyle.label("", 13, UiStyle.BAD, 800)
	_season_withered.name = "SeasonWithered"
	_season_withered.visible = false
	season["lines"].add_child(_season_withered)
	column.add_child(_season_card)

	var weather := _notification_card("Weather", RAIN_TILE, RAIN_ICON)
	_weather_tile_box = weather["tile_box"]
	_weather_icon = weather["tile_icon"]
	_card_values.append(weather["headline"])
	_card_captions.append(weather["header"])
	_weather_sub = _card_sub("")
	weather["lines"].add_child(_weather_sub)
	column.add_child(weather["card"])

	var farm := _notification_card("Farm", UiStyle.LEAF, GROWTH_ICON)
	_card_values.append(farm["headline"])
	_card_captions.append(farm["header"])
	_farm_sub = _card_sub("")
	farm["lines"].add_child(_farm_sub)
	_withered = UiStyle.label("", 13, UiStyle.BAD, 800)
	_withered.name = "WitheredWarning"
	_withered.visible = false
	farm["lines"].add_child(_withered)
	column.add_child(farm["card"])

	var bank := _notification_card("Bank", UiStyle.WARN, COIN_STACK_ICON)
	_card_values.append(bank["headline"])
	_card_captions.append(bank["header"])
	var shipments := UiStyle.vbox(5)
	shipments.name = "Shipments"
	bank["body"].add_child(shipments)
	_shipment_single = _shipment_row("ShipmentRow", 24, 14, 14)
	_shipment_single.visible = false
	shipments.add_child(_shipment_single)
	_single_row = _row_children(_shipment_single)
	# Two or more crops sit two to a row, so all six fit the phone (HPA-1339).
	_shipment_compact = GridContainer.new()
	_shipment_compact.name = "CompactShipmentRows"
	_shipment_compact.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shipment_compact.columns = 2
	_shipment_compact.add_theme_constant_override("h_separation", 6)
	_shipment_compact.add_theme_constant_override("v_separation", 4)
	_shipment_compact.visible = false
	shipments.add_child(_shipment_compact)
	for index in ItemRules.sellable_ids().size():
		var row := _shipment_row("Row_%d" % index, 16, 13, 13)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.visible = false
		_shipment_compact.add_child(row)
		_compact_rows.append(_row_children(row))
	_shipment_empty = UiStyle.label("Nothing shipped.", 14, UiStyle.INK_MUTED, 500)
	_shipment_empty.name = "EmptyShipment"
	_shipment_empty.visible = false
	shipments.add_child(_shipment_empty)
	var balance := UiStyle.hbox(8)
	balance.name = "BalanceRow"
	bank["body"].add_child(balance)
	var coin := UiStyle.icon(MONEY_ICON, 20)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	balance.add_child(coin)
	var balance_caption := UiStyle.label("Balance", 15, UiStyle.INK_MUTED, 700)
	balance_caption.name = "Sub"
	balance_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	balance_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	balance.add_child(balance_caption)
	_money = UiStyle.label("", 20, UiStyle.WARN_INK, 900)
	_money.name = "Amount"
	_money.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	balance.add_child(_money)
	column.add_child(bank["card"])

	var delivery := _notification_card("Delivery", UiStyle.KUMO_INK, PARCEL_ICON)
	_delivery_card = delivery["card"]
	_delivery_card.name = "KumoMartCard"
	_delivery_card.visible = false
	(delivery["header"] as Label).text = "KUMO MART · DELIVERED"
	# Shown only when the bag was full and part of the parcel went home.
	_delivery_overflow = delivery["headline"] as Label
	_delivery_overflow.visible = false
	_delivery_overflow.add_theme_font_size_override("font_size", 16)
	_delivery_lines = GridContainer.new()
	_delivery_lines.name = "DeliveredLines"
	_delivery_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_delivery_lines.add_theme_constant_override("h_separation", 14)
	_delivery_lines.add_theme_constant_override("v_separation", 0)
	delivery["lines"].add_child(_delivery_lines)
	column.add_child(_delivery_card)

	_diary_card = PanelContainer.new()
	_diary_card.name = "DiaryCard"
	_diary_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_diary_card.add_theme_stylebox_override(
		"panel", UiStyle.card(UiStyle.SOFT, 16, [12, 8, 12, 8])
	)
	column.add_child(_diary_card)
	var diary_column := UiStyle.vbox(2)
	diary_column.name = "Column"
	_diary_card.add_child(diary_column)
	_diary_heading = UiStyle.label("", 13, DIARY_HEADING_INK, 900)
	_diary_heading.name = "DiaryHeading"
	diary_column.add_child(_diary_heading)
	_diary_line = UiStyle.label("", 16, UiStyle.INK, 600)
	_diary_line.name = "DiaryLine"
	_diary_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diary_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diary_column.add_child(_diary_line)

	var spacer := Control.new()
	spacer.name = "Spacer"
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)

	var footer := _frame.footer_mount()
	var lead := Control.new()
	lead.name = "Lead"
	lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(lead)
	var actions := UiStyle.vbox(6)
	actions.name = "Actions"
	footer.add_child(actions)
	var trail := Control.new()
	trail.name = "Trail"
	trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(trail)

	_save_status_card = PanelContainer.new()
	_save_status_card.name = "SaveStatusCard"
	_save_status_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_status_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_save_status_card.visible = false
	_save_status_card.add_theme_stylebox_override(
		"panel", UiStyle.card(UiStyle.CARD, 16, [14, 6, 14, 6])
	)
	actions.add_child(_save_status_card)
	var save_column := UiStyle.vbox(6)
	save_column.name = "Column"
	_save_status_card.add_child(save_column)

	_save_head_row = UiStyle.hbox(8)
	_save_head_row.name = "HeadRow"
	save_column.add_child(_save_head_row)

	_save_badge = PanelContainer.new()
	_save_badge.name = "SaveBadge"
	_save_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_badge.visible = false
	_save_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_save_badge.add_theme_stylebox_override("panel", _badge_ok)
	_save_head_row.add_child(_save_badge)
	var badge_row := UiStyle.hbox(6)
	badge_row.name = "Row"
	_save_badge.add_child(badge_row)
	var badge_icon := UiStyle.icon(SAVE_ICON, 16)
	badge_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge_row.add_child(badge_icon)
	_save_caption = UiStyle.label("", 15, UiStyle.LEAF_DEEP, 800)
	_save_caption.name = "Caption"
	badge_row.add_child(_save_caption)

	_save_head_spacer = Control.new()
	_save_head_spacer.name = "Spacer"
	_save_head_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_head_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_head_row.add_child(_save_head_spacer)
	_save_hint = UiStyle.label("W/S more", 13, UiStyle.INK_MUTED, 700)
	_save_hint.name = "ScrollHint"
	_save_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_save_hint.visible = false
	_save_head_row.add_child(_save_hint)

	_save_status_scroll = ScrollContainer.new()
	_save_status_scroll.name = "SaveStatusScroll"
	_save_status_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_save_status_scroll.custom_minimum_size = Vector2(SAVE_STATUS_WIDTH, 0)
	save_column.add_child(_save_status_scroll)
	_save_status = UiStyle.label("", 20, UiStyle.BAD, 800)
	_save_status.name = "SaveStatus"
	_save_status.custom_minimum_size = Vector2(SAVE_STATUS_WIDTH - 20.0, 0)
	_save_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_save_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_save_status.resized.connect(_sync_save_status_height)
	_save_status_scroll.add_child(_save_status)

	_acknowledge = UiStyle.primary_action("Enter", "")
	_acknowledge.name = "Acknowledge"
	_acknowledge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	actions.add_child(_acknowledge)
	_action_text = _acknowledge.find_child("Text", true, false) as Label

func _lock_header() -> VBoxContainer:
	var header := UiStyle.vbox(0)
	header.name = "DayHeader"
	var day_row := UiStyle.hbox(8)
	day_row.name = "DayRow"
	day_row.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_child(day_row)
	_day_line = UiStyle.shadowed_label("", 20, 800)
	_day_line.name = "DayLine"
	day_row.add_child(_day_line)
	_weather_tail = UiStyle.shadowed_label("", 20, 800)
	_weather_tail.name = "WeatherTail"
	day_row.add_child(_weather_tail)
	var clock := UiStyle.shadowed_label(
		GameRules.format_time(GameRules.DAY_START_MINUTES), LOCK_CLOCK_SIZE, 900
	)
	clock.name = "LockTime"
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(clock)
	_lock_clock = clock
	return header

func _notification_card(
	card_name: String, tile_fill: Color, icon: Texture2D
) -> Dictionary:
	var card := PanelContainer.new()
	card.name = "%sCard" % card_name
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override(
		"panel", UiStyle.card(UiStyle.HUD_CARD, 22, [14, 4, 14, 4])
	)
	# The body holds the tile row; a card may add full-width rows below it.
	var body := UiStyle.vbox(0)
	body.name = "Body"
	card.add_child(body)
	var row := UiStyle.hbox(12)
	body.add_child(row)
	var tile := PanelContainer.new()
	tile.name = "Tile"
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.custom_minimum_size = Vector2(44, 44)
	var tile_box := UiStyle.card(tile_fill, 12, [0, 0, 0, 0], false)
	tile.add_theme_stylebox_override("panel", tile_box)
	tile.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(tile)
	var tile_icon := UiStyle.icon(icon, 32)
	tile_icon.name = "Icon"
	tile.add_child(tile_icon)
	var lines := UiStyle.vbox(0)
	lines.name = "Lines"
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lines)
	var head_row := UiStyle.hbox(6)
	head_row.name = "HeadRow"
	lines.add_child(head_row)
	var header := UiStyle.label(card_name.to_upper(), 13, UiStyle.INK_MUTED, 900)
	header.name = "Header"
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_row.add_child(header)
	var stamp := UiStyle.label(
		GameRules.format_time(GameRules.DAY_START_MINUTES),
		12,
		UiStyle.INK_MUTED,
		700
	)
	stamp.name = "Stamp"
	head_row.add_child(stamp)
	var headline := UiStyle.label("", 18, UiStyle.INK, 800)
	headline.name = "Headline"
	headline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(headline)
	return {
		"card": card,
		"body": body,
		"tile_box": tile_box,
		"tile_icon": tile_icon,
		"lines": lines,
		"header": header,
		"stamp": stamp,
		"headline": headline,
	}

func _card_sub(text_value: String) -> Label:
	var result := UiStyle.label(text_value, 16, UiStyle.INK_MUTED, 600)
	result.name = "Sub"
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return result

func _shipment_row(row_name: String, icon_size: int, name_size: int, amount_size: int) -> PanelContainer:
	var row := PanelContainer.new()
	row.name = row_name
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UiStyle.card(UiStyle.SOFT, 12, [8, 4, 8, 4], false)
	row.add_theme_stylebox_override("panel", box)
	var hbox := UiStyle.hbox(8)
	hbox.name = "Row"
	row.add_child(hbox)
	var icon := UiStyle.icon(null, icon_size)
	icon.name = "Icon"
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(icon)
	var item_name := UiStyle.label("", name_size, UiStyle.INK, 700)
	item_name.name = "Name"
	item_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(item_name)
	var amount := UiStyle.label("", amount_size, UiStyle.LEAF_DEEP, 800)
	amount.name = "Amount"
	amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(amount)
	return row

func _row_children(row: PanelContainer) -> Dictionary:
	return {
		"row": row,
		"icon": row.get_node("Row/Icon") as TextureRect,
		"name": row.get_node("Row/Name") as Label,
		"amount": row.get_node("Row/Amount") as Label,
	}
