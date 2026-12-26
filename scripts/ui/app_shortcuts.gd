class_name AppShortcuts
extends RefCounted
## HPA-1113: the one ordered table of app shortcuts and their toggle actions,
## shared by the farm HUD and the phone home. `hue` is the phone tile colour;
## HUD tiles draw on UiStyle.CREAM.

const PHONE_ICON: Texture2D = preload("res://assets/ui/icons/phone.png")
const UNREAD_RED := UiStyle.BAD
const UNREAD_SIZE := 34.0
## The unread circle sits this far outside the tile's top-left corner.
const UNREAD_OUTSET := 6.0

const APPS: Array[Dictionary] = [
	{
		"id": &"bag",
		"caption": "Bag",
		"key": "I",
		"action": &"toggle_bag",
		"icon": preload("res://assets/ui/icons/bag.png"),
		"hue": Color("c2570a"),
		"hud": true,
		"phone": true,
		"house_only": false,
	},
	{
		"id": &"almanac",
		"caption": "Almanac",
		"key": "B",
		"action": &"toggle_almanac",
		"icon": preload("res://assets/ui/icons/almanac.png"),
		"hue": UiStyle.LEAF_DEEP,
		"hud": true,
		"phone": true,
		"house_only": false,
	},
	{
		"id": &"calendar",
		"caption": "Calendar",
		"key": "C",
		"action": &"toggle_calendar",
		"icon": preload("res://assets/ui/icons/calendar.png"),
		"hue": UiStyle.ACCENT,
		"hud": true,
		"phone": true,
		"house_only": false,
	},
	{
		"id": &"kumo_mart",
		"caption": "Kumo Mart",
		"key": "K",
		"action": &"toggle_kumo_mart",
		"icon": preload("res://assets/ui/icons/kumo-mart.png"),
		"hue": UiStyle.KUMO_INK,
		"hud": true,
		"phone": true,
		"house_only": false,
	},
	{
		"id": &"messages",
		"caption": "Messages",
		"key": "J",
		"action": &"toggle_messages",
		"icon": preload("res://assets/ui/icons/dialogue.png"),
		"hue": UiStyle.VIOLET_DEEP,
		"hud": true,
		"phone": true,
		"house_only": false,
	},
	{
		# On neither surface's row: the phone home sets it beside Resume.
		"id": &"controls",
		"caption": "Controls",
		"key": "?",
		"action": &"toggle_controls",
		"icon": preload("res://assets/ui/icons/controls.png"),
		"hue": Color("4a4566"),
		"hud": false,
		"phone": false,
		"house_only": false,
	},
	{
		"id": &"settings",
		"caption": "Settings",
		"key": "O",
		"action": &"open_settings",
		"icon": preload("res://assets/ui/icons/settings.png"),
		"hue": Color("4a4566"),
		"hud": false,
		"phone": true,
		"house_only": false,
	},
	{
		"id": &"decorate",
		"caption": "Decorate",
		"key": "F",
		"action": &"toggle_decorate",
		"icon": preload("res://assets/ui/icons/folding-screen.png"),
		"hue": Color.TRANSPARENT,
		"hud": true,
		"phone": false,
		"house_only": true,
	},
	{
		"id": &"phone",
		"caption": "Phone",
		"key": "Esc",
		"action": &"ui_cancel",
		"icon": PHONE_ICON,
		"hue": Color.TRANSPARENT,
		"hud": true,
		"phone": false,
		"house_only": false,
	},
]

## The row with `id`, or {} for none.
static func entry(id: StringName) -> Dictionary:
	for row in APPS:
		if row["id"] == id:
			return row
	return {}

static func hud_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for row in APPS:
		if row["hud"]:
			entries.append(row)
	return entries

static func phone_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for row in APPS:
		if row["phone"]:
			entries.append(row)
	return entries

## The apps on both surfaces, whose keys toggle from the world and the phone.
## Nothing matches on the `toggle_` prefix: Controls and Decorate stay local.
static func global_toggle_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for row in APPS:
		if row["hud"] and row["phone"]:
			entries.append(row)
	return entries

## One shortcut tile: a focusless button (UiStyle.hit_button) holding a rounded
## fill, the app icon at two thirds of `size`, and a plum key badge centred on
## the tile's bottom edge (HUD) or top-right corner (phone home).
static func tile(row: Dictionary, size: int, hue: Color, badge_top: bool) -> Button:
	var surface := Panel.new()
	surface.name = "Surface"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.custom_minimum_size = Vector2(size, size)
	surface.add_theme_stylebox_override("panel", UiStyle.card(hue, 24))
	var icon_size := size * 2 / 3
	var icon := UiStyle.icon(row["icon"] as Texture2D, icon_size)
	icon.name = "Icon"
	icon.position = Vector2((size - icon_size) / 2.0, (size - icon_size) / 2.0)
	surface.add_child(icon)
	var badge := UiStyle.badge_keycap(row["key"] as String)
	badge.name = "KeyBadge"
	surface.add_child(badge)
	var badge_ref: WeakRef = weakref(badge)
	var sync_badge := func() -> void:
		var node := badge_ref.get_ref() as Control
		if node == null:
			return
		var half := node.get_combined_minimum_size() * 0.5
		node.anchor_left = 1.0 if badge_top else 0.5
		node.anchor_right = node.anchor_left
		node.anchor_top = 0.0 if badge_top else 1.0
		node.anchor_bottom = node.anchor_top
		node.offset_left = -half.x
		node.offset_right = half.x
		node.offset_top = -half.y
		node.offset_bottom = half.y
	badge.minimum_size_changed.connect(sync_badge)
	sync_badge.call()
	sync_badge.call_deferred()
	var button := UiStyle.hit_button(surface, Vector2(size, size))
	button.name = "%sShortcut" % String(row["caption"]).replace(" ", "")
	button.tooltip_text = row["caption"] as String
	button.set_meta(&"badge_top", badge_top)
	return button

## The red unread circle on a tile made by tile(), showing `count`; zero hides
## it. Built on the first count above zero: top-left on phone home, top-right
## on the HUD.
static func set_unread(button: Button, count: int) -> void:
	var circle := button.get_node_or_null("Unread") as Panel
	if circle == null:
		if count <= 0:
			return
		var badge_top := bool(button.get_meta(&"badge_top", false))
		circle = Panel.new()
		circle.name = "Unread"
		circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if badge_top:
			circle.anchor_left = 0.0
			circle.anchor_right = 0.0
			circle.anchor_top = 0.0
			circle.anchor_bottom = 0.0
			circle.offset_left = -UNREAD_OUTSET
			circle.offset_right = UNREAD_SIZE - UNREAD_OUTSET
			circle.offset_top = -UNREAD_OUTSET
			circle.offset_bottom = UNREAD_SIZE - UNREAD_OUTSET
		else:
			circle.anchor_left = 1.0
			circle.anchor_right = 1.0
			circle.anchor_top = 0.0
			circle.anchor_bottom = 0.0
			circle.offset_left = UNREAD_OUTSET - UNREAD_SIZE
			circle.offset_right = UNREAD_OUTSET
			circle.offset_top = -UNREAD_OUTSET
			circle.offset_bottom = UNREAD_SIZE - UNREAD_OUTSET
		circle.size = Vector2(UNREAD_SIZE, UNREAD_SIZE)
		var box := UiStyle.card(UNREAD_RED, int(UNREAD_SIZE / 2.0), [0, 0, 0, 0], false)
		box.border_color = UiStyle.CARD
		box.set_border_width_all(3)
		circle.add_theme_stylebox_override("panel", box)
		var label := UiStyle.label("", 18, UiStyle.CARD, 900)
		label.name = "Count"
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		circle.add_child(label)
		button.add_child(circle)
	circle.visible = count > 0
	(circle.get_node("Count") as Label).text = str(count)
