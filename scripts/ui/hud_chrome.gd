class_name HudChrome
extends Control
## The always-visible City Pop HUD (HPA-681, HPA-1113), drawn natively at
## 1920x1080: the night clock card, the leaf stamina pill, the cream wallet
## strip, the seed card, the shortcut tiles, the new-message banner and the
## floating context prompt. Code-built like DialoguePanel; it renders snapshots
## and owns no gameplay state.

signal seed_card_pressed
## A HUD shortcut tile was pressed: the id is its AppShortcuts entry id.
signal app_requested(id: StringName)

const MARGIN := 32.0
const TOP := 28.0
# The prompt's pointer tip sits this far above the target cell's centre:
# the cell's projected half height (16 px at zoom 3) plus a gap.
const PROMPT_LIFT := 72.0
const POINTER_SIZE := 11.0
const STAMINA_LOW := GameRules.MAX_STAMINA / 5
# From 18:00 the fieldwork bar turns amber: four hours to the cutoff.
const FIELDWORK_LATE_MINUTES := 18 * 60
const SEASON_PINK := Color("ff83aa")
const CLOCK_CARD_SIZE := Vector2(453, 104)
const STAMINA_SIZE := Vector2(384, 52)
const WALLET_HEIGHT := 68.0
const WALLET_PADDING := 20.0
const WALLET_GAP := 12.0
const WALLET_DIVIDER_SIZE := Vector2(2, 32)
const SEED_CARD_HEIGHT := 96.0
const SHORTCUT_SIZE := 96
const SHORTCUT_GAP := 16
const SHORTCUT_MARGIN := Vector2(38, 33)
const BANNER_SIZE := Vector2(496, 80)
## The banner stays this clear of the wallet and the clock card.
const BANNER_GAP := 16.0
const BANNER_SECONDS := 5.0
const BANNER_SLIDE_SECONDS := 0.3
const KENTA_AVATAR := preload("res://assets/ui/portraits/kenta-avatar.png")

const SUN_ICON := preload("res://assets/ui/icons/sun.png")
const RAIN_ICON := preload("res://assets/ui/icons/rain.png")
const STAMINA_ICON := preload("res://assets/ui/icons/stamina.png")
const COIN_ICON := preload("res://assets/ui/icons/coin.png")
const SHIPPING_ICON := preload("res://assets/ui/icons/shipping.png")
const BAG_ICON := preload("res://assets/ui/icons/bag.png")
const MARKET_ICON := preload("res://assets/ui/icons/market.png")
const CYCLE_ICON := preload("res://assets/ui/icons/cycle.svg")

## A rounded track with a fill pill; `ratio` is the filled share.
class Bar extends Panel:
	var ratio := 0.0
	var fill: PanelContainer
	var track: StyleBoxFlat

	func _init(height: int, width: int = 0, track_color: Color = UiStyle.LINE) -> void:
		custom_minimum_size = Vector2(width, height)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		track = UiStyle.card(track_color, height, [0, 0, 0, 0], false)
		add_theme_stylebox_override("panel", track)
		fill = UiStyle.gradient_surface(UiStyle.ACCENT_GRADIENT, height)
		fill.name = "Fill"
		add_child(fill)
		resized.connect(_layout)

	func set_value(value: float, texture: Texture2D) -> void:
		ratio = clampf(value, 0.0, 1.0)
		(fill.get_node("Gradient") as TextureRect).texture = texture
		_layout()

	func _layout() -> void:
		var width := size.x * ratio
		fill.visible = width > 0.0
		fill.position = Vector2.ZERO
		fill.size = Vector2(maxf(width, size.y), size.y)

## An HBoxContainer that paints an optional rounded chip behind its children;
## the Wallet's Market segment uses it for the market-day sun chip.
class ChipRow extends HBoxContainer:
	var box: StyleBoxFlat
	var chip_padding := Vector2.ZERO

	func _draw() -> void:
		if box != null:
			draw_style_box(box, Rect2(-chip_padding, size + chip_padding * 2.0))

	func set_chip(style: StyleBoxFlat, padding: Vector2) -> void:
		box = style
		chip_padding = padding
		queue_redraw()

var _field_fill := UiStyle.gradient_texture(UiStyle.FIELDWORK_GRADIENT)
var _sun_fill := UiStyle.gradient_texture([UiStyle.SUN, UiStyle.SUN])
var _leaf_fill := UiStyle.gradient_texture(UiStyle.STAMINA_GRADIENT)
var _bad_fill := UiStyle.gradient_texture([UiStyle.BAD, UiStyle.BAD])
var _market_chip := UiStyle.card(UiStyle.SUN, UiStyle.PILL_RADIUS, [0, 0, 0, 0], false)

var _clock_card: Control
var _clock_row: HBoxContainer
var _clock: Label
var _day: Label
var _season: Label
var _weather_icon: TextureRect
var _fieldwork: Bar
var _stamina_box: StyleBoxFlat
var _stamina: Bar
var _stamina_value: Label
var _wallet: Control
var _money_segment: Control
var _bag_segment: Control
var _market_segment: ChipRow
var _bin: Control
var _money: Label
var _bag_value: Label
var _market: Label
var _bin_amount: Label
var _wallet_segments: Array[Control] = []
var _wallet_dividers: Array[ColorRect] = []
## The `house_only` shortcut tiles, shown only while the farmer is in the farmhouse.
var _house_shortcuts: Array[Control] = []
var _messages_tile: Button
var _banner: Panel
var _banner_preview: Label
var _banner_tween: Tween
var _seed_packet: TextureRect
var _seed_count: Label
var _seed_name: Label
var _prompt: Control
var _prompt_bubble: PanelContainer
var _prompt_key: Control
var _prompt_icon: TextureRect
var _prompt_label: Label
var _prompt_detail: Label
var _prompt_blocked := false

func _init() -> void:
	name = "Chrome"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_clock_card()
	_build_stamina()
	_build_wallet()
	_build_seed_card()
	_build_shortcuts()
	_build_banner()
	_build_prompt()

func render(snapshot: Dictionary) -> void:
	var time := int(snapshot["time_minutes"])
	var day := int(snapshot["day"])
	_clock.text = GameRules.format_time(time)
	_day.text = DateText.with_weekday(day)
	_season.text = DateText.season(day)
	_layout_clock_row()
	var rainy: bool = snapshot["weather"] == GameRules.weather_key(GameRules.Weather.RAINY)
	_weather_icon.texture = RAIN_ICON if rainy else SUN_ICON
	var fieldwork_text := tr("Fieldwork until %s") % GameRules.format_time(
		GameRules.ACTION_CUTOFF_MINUTES
	)
	_clock_card.tooltip_text = "%s · %s" % [tr("Rainy") if rainy else tr("Sunny"), fieldwork_text]
	var span := float(GameRules.ACTION_CUTOFF_MINUTES - GameRules.DAY_START_MINUTES)
	_fieldwork.set_value(
		float(time - GameRules.DAY_START_MINUTES) / span,
		_sun_fill if time >= FIELDWORK_LATE_MINUTES else _field_fill,
	)

	var stamina := int(snapshot["stamina"])
	var low := stamina <= STAMINA_LOW
	_stamina.set_value(float(stamina) / GameRules.MAX_STAMINA, _bad_fill if low else _leaf_fill)
	_stamina.track.bg_color = UiStyle.BAD_TRACK if low else UiStyle.MINT_TRACK
	_stamina_box.bg_color = UiStyle.BAD_SOFT if low else UiStyle.MINT
	_stamina_box.border_color = UiStyle.BAD if low else UiStyle.LEAF
	_stamina_value.text = "%d" % stamina
	_stamina_value.add_theme_color_override("font_color", UiStyle.BAD if low else UiStyle.LEAF_DEEP)

	for tile in _house_shortcuts:
		tile.visible = snapshot["location"] == GameRules.MapId.HOUSE

	_money.text = MoneyText.yen(int(snapshot["money"]))
	var bag_used := ItemRules.stacks_used(ItemRules.canonical(snapshot.get("bag", {})))
	_bag_value.text = "%d / %d" % [bag_used, ItemRules.BAG_STACKS]
	_bag_value.add_theme_color_override(
		"font_color",
		UiStyle.BAD if bag_used >= ItemRules.BAG_STACKS else UiStyle.INK,
	)
	var days_left := CalendarRules.days_to_market(day)
	var market_hint := ""
	if days_left <= 0:
		_market.text = tr("Today")
		market_hint = tr("today — ship crops, then visit the market")
	elif days_left == 1:
		_market.text = tr("%dd") % days_left
		market_hint = tr("tomorrow")
	else:
		_market.text = tr("%dd") % days_left
		market_hint = tr("in %d days") % days_left
	_market_segment.tooltip_text = tr("Market · %s") % market_hint
	_market.add_theme_color_override(
		"font_color", UiStyle.SUN_INK if days_left <= 0 else UiStyle.INK
	)
	if days_left <= 0:
		_market_segment.set_chip(_market_chip, Vector2(10, 4))
	else:
		_market_segment.set_chip(null, Vector2.ZERO)
	var payout := int(ItemRules.shipment_payout(snapshot["pending_shipment"])["total"])
	_bin.visible = payout > 0
	_bin_amount.text = MoneyText.gain(payout)
	# The bin pays out the next morning, market day included.
	_bin.tooltip_text = "%s · %s" % [tr("Bin"), tr("tomorrow")]
	_layout_wallet()
	_layout_banner()

	var kind := GameRules.CROP_KEYS.find(snapshot["selected_seed"])
	if kind >= 0:
		_seed_packet.texture = UiStyle.seed_packet_texture(kind)
		_seed_packet.visible = true
		_seed_count.text = "×%d" % int(snapshot["seeds"].get(snapshot["selected_seed"], 0))
		_seed_name.text = tr(GameRules.crop_display_name(kind))
	else:
		_seed_packet.visible = false
		_seed_count.text = "×0"
		_seed_name.text = ""

## The unread circle on the Messages tile.
func set_unread(count: int) -> void:
	AppShortcuts.set_unread(_messages_tile, count)

## Slides the newest chat's preview down, holds it, and slides it back up. Its
## time runs on under a modal; the unread badge is what lasts.
func show_banner(preview: String) -> void:
	dismiss_banner()
	_banner_preview.text = preview
	_banner.position.y = -BANNER_SIZE.y
	_banner.visible = true
	_layout_banner()
	# A detached HUD has no tree to tween in.
	if not is_inside_tree():
		return
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner, "position:y", TOP, BANNER_SLIDE_SECONDS) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_interval(BANNER_SECONDS)
	_banner_tween.tween_property(_banner, "position:y", -BANNER_SIZE.y, BANNER_SLIDE_SECONDS) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_banner_tween.tween_callback(dismiss_banner)

func dismiss_banner() -> void:
	if _banner_tween != null:
		_banner_tween.kill()
		_banner_tween = null
	_banner.visible = false

## The banner's preview line, or "" when no banner is up; a test and e2e seam.
func banner_text() -> String:
	return _banner_preview.text if _banner.visible else ""

## The HUD bag meter as one line ("Bag 9 / 40"); a test seam.
func bag_meter_text() -> String:
	return "%s %s" % [tr("Bag"), _bag_value.text]

## Shows the prompt bubble with its pointer tip above `anchor`, the target
## cell's centre in screen coordinates. Empty parts are hidden.
func show_prompt(anchor: Vector2, key: String, icon: Texture2D, text: String, detail: String = "", blocked: bool = false) -> void:
	_prompt_key.visible = key != ""
	(_prompt_key.get_node("Key") as Label).text = key
	_prompt_icon.visible = icon != null
	_prompt_icon.texture = icon
	_prompt_label.text = text
	_prompt_detail.visible = detail != ""
	_prompt_detail.text = detail
	if blocked != _prompt_blocked:
		_prompt_blocked = blocked
		_prompt_label.add_theme_color_override("font_color", UiStyle.BAD if blocked else UiStyle.INK)
	_prompt_bubble.reset_size()
	_prompt_bubble.position = Vector2(-_prompt_bubble.size.x / 2.0, -_prompt_bubble.size.y - POINTER_SIZE)
	_prompt.position = anchor - Vector2(0.0, PROMPT_LIFT)
	_prompt.visible = true

func hide_prompt() -> void:
	_prompt.visible = false

## The prompt as one readable line ("[Space] Till soil · 3 stamina"), or ""
## when hidden. A test and e2e seam; the bubble itself is the presentation.
func prompt_text() -> String:
	if not _prompt.visible:
		return ""
	var parts: Array[String] = []
	if _prompt_key.visible:
		parts.append("[%s]" % (_prompt_key.get_node("Key") as Label).text)
	parts.append(_prompt_label.text)
	if _prompt_detail.visible:
		parts.append(_prompt_detail.text)
	return " ".join(parts)

func prompt_icon() -> Texture2D:
	return _prompt_icon.texture if _prompt.visible and _prompt_icon.visible else null

func _build_clock_card() -> void:
	var card := Panel.new()
	card.name = "ClockCard"
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.NIGHT, UiStyle.PILL_RADIUS))
	card.position = Vector2(MARGIN, TOP)
	card.custom_minimum_size = CLOCK_CARD_SIZE
	add_child(card)
	_clock_card = card

	_clock_row = UiStyle.hbox(8)
	_clock_row.name = "Row"
	_clock_row.position = Vector2(24, 10)
	card.add_child(_clock_row)
	_weather_icon = UiStyle.icon(SUN_ICON, 56)
	_weather_icon.name = "Weather"
	_weather_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clock_row.add_child(_weather_icon)
	_clock = UiStyle.label("06:00", 54, UiStyle.CARD, 900)
	_clock.name = "Clock"
	# The mockup sets the clock at line-height 0.9; trim M PLUS 1's tall
	# default line box to match.
	var clock_font := _clock.get_theme_font("font") as FontVariation
	clock_font.spacing_top = -16
	clock_font.spacing_bottom = -16
	_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_clock_row.add_child(_clock)
	var divider := ColorRect.new()
	divider.name = "Divider"
	divider.color = Color(1, 1, 1, 0.22)
	divider.custom_minimum_size = Vector2(2, 36)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_row.add_child(divider)
	var date := UiStyle.vbox(0)
	date.name = "Date"
	date.alignment = BoxContainer.ALIGNMENT_CENTER
	_clock_row.add_child(date)
	_day = UiStyle.label("", 23, UiStyle.CARD, 900)
	_day.name = "Day"
	date.add_child(_day)
	_season = UiStyle.label("", 19, SEASON_PINK, 800)
	_season.name = "Season"
	date.add_child(_season)

	_fieldwork = Bar.new(8, 0, Color(1, 1, 1, 0.16))
	_fieldwork.name = "Fieldwork"
	_fieldwork.position = Vector2(28, 82)
	_fieldwork.custom_minimum_size = Vector2(395, 8)
	card.add_child(_fieldwork)

## The English date fits with room to spare; winter dates in zh_TW need the
## gaps tightened and the row nudged left to stay inside the pill. Measure
## with the normal gaps every time so the choice never depends on the
## previous render's separation.
func _layout_clock_row() -> void:
	_clock_row.add_theme_constant_override("separation", 8)
	if _clock_row.get_combined_minimum_size().x > CLOCK_CARD_SIZE.x - 24.0 - 16.0:
		_clock_row.add_theme_constant_override("separation", 2)
		_clock_row.position = Vector2(16, 10)
	else:
		_clock_row.position = Vector2(24, 10)
	_clock_row.reset_size()

func _build_stamina() -> void:
	var pill := PanelContainer.new()
	pill.name = "Stamina"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamina_box = UiStyle.card(UiStyle.HUD_CARD, UiStyle.PILL_RADIUS, [12, 10, 16, 10])
	_stamina_box = UiStyle.outlined(_stamina_box, UiStyle.LEAF)
	_stamina_box.bg_color = UiStyle.MINT
	pill.add_theme_stylebox_override("panel", _stamina_box)
	var row := UiStyle.hbox(8)
	row.name = "Row"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	pill.add_child(row)
	pill.position = Vector2(MARGIN, 148)
	pill.custom_minimum_size = STAMINA_SIZE
	add_child(pill)
	var leaf := UiStyle.icon(STAMINA_ICON, 32)
	leaf.name = "Icon"
	row.add_child(leaf)
	_stamina = Bar.new(16, 228, UiStyle.MINT_TRACK)
	_stamina.name = "Bar"
	_stamina.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_stamina)
	var numbers := UiStyle.hbox(6)
	numbers.name = "Numbers"
	row.add_child(numbers)
	_stamina_value = UiStyle.label("20", 20, UiStyle.LEAF_DEEP, 900)
	_stamina_value.name = "Value"
	numbers.add_child(_stamina_value)
	var max_label := UiStyle.label("/ %d" % GameRules.MAX_STAMINA, 20, UiStyle.INK_MUTED, 900)
	max_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	numbers.add_child(max_label)

func _build_wallet() -> void:
	var wallet := Panel.new()
	wallet.name = "Wallet"
	wallet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wallet.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.CREAM, 22))
	UiStyle.pin(wallet, CORNER_TOP_RIGHT, Vector2(MARGIN, TOP))
	add_child(wallet)
	_wallet = wallet

	_money_segment = UiStyle.hbox(8)
	_money_segment.name = "Money"
	_money_segment.alignment = BoxContainer.ALIGNMENT_CENTER
	_money = _wallet_parts(_money_segment, COIN_ICON, 48, 29)
	wallet.add_child(_money_segment)
	_wallet_segments.append(_money_segment)

	var divider_money := _wallet_divider("DividerMoneyBag")
	wallet.add_child(divider_money)
	_wallet_dividers.append(divider_money)

	_bag_segment = UiStyle.hbox(8)
	_bag_segment.name = "Bag"
	_bag_segment.alignment = BoxContainer.ALIGNMENT_CENTER
	_bag_value = _wallet_parts(_bag_segment, BAG_ICON, 44, 26)
	wallet.add_child(_bag_segment)
	_wallet_segments.append(_bag_segment)

	var divider_bag := _wallet_divider("DividerBagMarket")
	wallet.add_child(divider_bag)
	_wallet_dividers.append(divider_bag)

	_market_segment = ChipRow.new()
	_market_segment.name = "Market"
	_market_segment.mouse_filter = Control.MOUSE_FILTER_PASS
	_market_segment.alignment = BoxContainer.ALIGNMENT_CENTER
	_market_segment.add_theme_constant_override("separation", 8)
	_market = _wallet_parts(_market_segment, MARKET_ICON, 46, 26)
	wallet.add_child(_market_segment)
	_wallet_segments.append(_market_segment)

	var divider_market := _wallet_divider("DividerMarketBin")
	wallet.add_child(divider_market)
	_wallet_dividers.append(divider_market)

	_bin = UiStyle.hbox(8)
	_bin.name = "Bin"
	_bin.alignment = BoxContainer.ALIGNMENT_CENTER
	_bin.mouse_filter = Control.MOUSE_FILTER_PASS
	_bin.visible = false
	_bin_amount = _wallet_parts(_bin, SHIPPING_ICON, 44, 26)
	wallet.add_child(_bin)
	_wallet_segments.append(_bin)

func _wallet_parts(segment: HBoxContainer, texture: Texture2D, icon_size: int, text_size: int) -> Label:
	var icon := UiStyle.icon(texture, icon_size)
	icon.name = "Icon"
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	segment.add_child(icon)
	var value := UiStyle.label("", text_size, UiStyle.INK, 900)
	value.name = "Value"
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	segment.add_child(value)
	return value

func _wallet_divider(node_name: String) -> ColorRect:
	var divider := ColorRect.new()
	divider.name = node_name
	divider.color = UiStyle.LINE
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.custom_minimum_size = WALLET_DIVIDER_SIZE
	divider.visible = false
	return divider

func _layout_wallet() -> void:
	var x := WALLET_PADDING
	var divider_index := 0
	for segment in _wallet_segments:
		if not segment.visible:
			continue
		if x > WALLET_PADDING:
			var divider := _wallet_dividers[divider_index]
			divider.visible = true
			x += WALLET_GAP
			divider.position = Vector2(x, (WALLET_HEIGHT - WALLET_DIVIDER_SIZE.y) / 2.0)
			divider.size = WALLET_DIVIDER_SIZE
			x += WALLET_DIVIDER_SIZE.x + WALLET_GAP
			divider_index += 1
		var segment_size := segment.get_combined_minimum_size()
		var chip_row := segment as ChipRow
		var chip_overhang := 0.0
		if chip_row != null and chip_row.box != null:
			chip_overhang = chip_row.chip_padding.x
		segment.size = segment_size
		segment.position = Vector2(x + chip_overhang, (WALLET_HEIGHT - segment_size.y) / 2.0)
		x += segment_size.x + chip_overhang * 2.0
	for index in range(divider_index, _wallet_dividers.size()):
		_wallet_dividers[index].visible = false
	_market_segment.queue_redraw()
	_wallet.custom_minimum_size = Vector2(x + WALLET_PADDING, WALLET_HEIGHT)

func _build_seed_card() -> void:
	# The wrapped Row paints its own cream panel so hit_button()'s press dim
	# visibly dims the card, while SeedCard/Row/... paths stay unchanged.
	var row := ChipRow.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	row.set_chip(UiStyle.card(UiStyle.CREAM, 22), Vector2.ZERO)
	row.resized.connect(row.queue_redraw)
	var pad_left := Control.new()
	pad_left.name = "PadLeft"
	pad_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pad_left)
	_seed_packet = UiStyle.icon(
		UiStyle.seed_packet_texture(GameRules.CropKind.TURNIP), 80
	)
	_seed_packet.name = "Packet"
	_seed_packet.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_seed_packet)

	var info := UiStyle.vbox(0)
	info.name = "Info"
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(info)
	_seed_name = UiStyle.label("", 25, UiStyle.INK, 900)
	_seed_name.name = "Name"
	info.add_child(_seed_name)
	_seed_count = UiStyle.label("×0", 19, UiStyle.CARD, 900)
	_seed_count.name = "Count"
	_seed_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seed_count.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var count_box := StyleBoxTexture.new()
	count_box.texture = UiStyle.rounded_gradient_texture(
		UiStyle.ACCENT_GRADIENT, Vector2i(96, 32), 16
	)
	count_box.texture_margin_left = 16
	count_box.texture_margin_right = 16
	count_box.texture_margin_top = 16
	count_box.texture_margin_bottom = 16
	count_box.content_margin_left = 10
	count_box.content_margin_top = 2
	count_box.content_margin_right = 10
	count_box.content_margin_bottom = 2
	_seed_count.add_theme_stylebox_override("normal", count_box)
	info.add_child(_seed_count)

	var divider := ColorRect.new()
	divider.name = "Divider"
	divider.color = UiStyle.LINE
	divider.custom_minimum_size = Vector2(2, 36)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(divider)
	var keycap := UiStyle.keycap("2", true)
	keycap.name = "Keycap"
	keycap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(keycap)
	var cycle := UiStyle.icon(CYCLE_ICON, 26)
	cycle.name = "Cycle"
	cycle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cycle)
	var pad_right := Control.new()
	pad_right.name = "PadRight"
	pad_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pad_right)

	var card := UiStyle.hit_button(row, Vector2(0, SEED_CARD_HEIGHT))
	card.name = "SeedCard"
	UiStyle.pin(card, CORNER_BOTTOM_LEFT, Vector2(MARGIN, TOP))
	card.pressed.connect(func() -> void: seed_card_pressed.emit())
	add_child(card)

func _build_shortcuts() -> void:
	var shortcuts := UiStyle.hbox(SHORTCUT_GAP)
	shortcuts.name = "Shortcuts"
	UiStyle.pin(shortcuts, CORNER_BOTTOM_RIGHT, SHORTCUT_MARGIN)
	add_child(shortcuts)
	for entry in AppShortcuts.hud_entries():
		var tile := AppShortcuts.tile(entry, SHORTCUT_SIZE, UiStyle.CREAM, false)
		tile.pressed.connect(_on_shortcut_pressed.bind(entry["id"] as StringName))
		shortcuts.add_child(tile)
		if entry["id"] == &"messages":
			_messages_tile = tile
		if entry["house_only"]:
			_house_shortcuts.append(tile)
			tile.visible = false

func _on_shortcut_pressed(id: StringName) -> void:
	app_requested.emit(id)

func _build_banner() -> void:
	_banner = Panel.new()
	_banner.name = "Banner"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.CREAM, 24))
	_banner.size = BANNER_SIZE
	_banner.visible = false
	add_child(_banner)
	var row := UiStyle.hbox(16)
	row.name = "Row"
	row.position = Vector2(20, 8)
	row.size = Vector2(BANNER_SIZE.x - 44.0, BANNER_SIZE.y - 16.0)
	_banner.add_child(row)
	var avatar := UiStyle.icon(KENTA_AVATAR, 56)
	avatar.name = "Avatar"
	# A painted portrait, not pixel art.
	avatar.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(avatar)
	var lines := UiStyle.vbox(0)
	lines.name = "Lines"
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lines)
	var sender := UiStyle.label("Kenta", 20, UiStyle.INK, 900)
	sender.name = "Name"
	lines.add_child(sender)
	_banner_preview = UiStyle.label("", 18, UiStyle.INK, 700)
	_banner_preview.name = "Preview"
	_banner_preview.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	lines.add_child(_banner_preview)

## Top centre; a wide wallet pushes it left, never into the clock card.
func _layout_banner() -> void:
	var wallet_left := size.x - MARGIN - _wallet.custom_minimum_size.x
	var x := minf((size.x - BANNER_SIZE.x) / 2.0, wallet_left - BANNER_GAP - BANNER_SIZE.x)
	_banner.position.x = maxf(x, MARGIN + CLOCK_CARD_SIZE.x + BANNER_GAP)

func _build_prompt() -> void:
	_prompt = Control.new()
	_prompt.name = "Prompt"
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.visible = false
	add_child(_prompt)
	var pointer := Control.new()
	pointer.name = "Pointer"
	pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pointer.draw.connect(func() -> void:
		pointer.draw_colored_polygon(
			PackedVector2Array([
				Vector2(-POINTER_SIZE, -POINTER_SIZE - 1.0),
				Vector2(POINTER_SIZE, -POINTER_SIZE - 1.0),
				Vector2(0.0, 0.0),
			]),
			UiStyle.HUD_CARD,
		)
	)
	_prompt.add_child(pointer)
	_prompt_bubble = PanelContainer.new()
	_prompt_bubble.name = "Bubble"
	_prompt_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_bubble.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.HUD_CARD, UiStyle.PILL_RADIUS, [8, 8, 20, 8]))
	_prompt.add_child(_prompt_bubble)
	var row := UiStyle.hbox(12)
	row.name = "Row"
	_prompt_bubble.add_child(row)
	_prompt_key = UiStyle.keycap("Space", false, true)
	_prompt_key.name = "Key"
	row.add_child(_prompt_key)
	_prompt_icon = UiStyle.icon(null)
	_prompt_icon.name = "Icon"
	row.add_child(_prompt_icon)
	_prompt_label = UiStyle.label("", 23, UiStyle.INK, 900)
	_prompt_label.name = "Label"
	row.add_child(_prompt_label)
	_prompt_detail = UiStyle.label("", 18, UiStyle.INK_MUTED, 700)
	_prompt_detail.name = "Detail"
	row.add_child(_prompt_detail)
