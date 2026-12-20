class_name AppShortcuts
extends RefCounted
## HPA-1113: the one ordered table of app shortcuts and their toggle actions,
## shared by the farm HUD and the phone home. `hue` is the phone tile colour;
## HUD tiles draw on UiStyle.CREAM.

const PHONE_ICON: Texture2D = preload("res://assets/ui/icons/phone.png")

const APPS: Array[Dictionary] = [
	{
		"id": &"bag",
		"caption": "Bag",
		"key": "I",
		"action": &"toggle_bag",
		"icon": preload("res://assets/ui/icons/bag.png"),
		"hue": Color("ffbf52"),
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
		"hue": Color("74e1b7"),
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
		"hue": Color("ff9eb7"),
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
		"hue": Color("70c9ff"),
		"hud": true,
		"phone": true,
		"house_only": false,
	},
	{
		"id": &"controls",
		"caption": "Controls",
		"key": "?",
		"action": &"toggle_controls",
		"icon": preload("res://assets/ui/icons/controls.png"),
		"hue": Color("c2b2ff"),
		"hud": false,
		"phone": true,
		"house_only": false,
	},
	{
		"id": &"settings",
		"caption": "Settings",
		"key": "O",
		"action": &"open_settings",
		"icon": preload("res://assets/ui/icons/settings.png"),
		"hue": Color("d1d4e1"),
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

static func hud_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for entry in APPS:
		if entry["hud"]:
			entries.append(entry)
	return entries

static func phone_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for entry in APPS:
		if entry["phone"]:
			entries.append(entry)
	return entries

## The apps on both surfaces, whose keys toggle from the world and the phone.
## Nothing matches on the `toggle_` prefix: Controls and Decorate stay local.
static func global_toggle_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for entry in APPS:
		if entry["hud"] and entry["phone"]:
			entries.append(entry)
	return entries

## One shortcut tile: a focusless button (UiStyle.hit_button) holding a rounded
## fill, the app icon at two thirds of `size`, and a plum key badge anchored to
## the top or bottom right corner.
static func tile(entry: Dictionary, size: int, hue: Color, badge_top: bool) -> Button:
	var surface := Panel.new()
	surface.name = "Surface"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.custom_minimum_size = Vector2(size, size)
	surface.add_theme_stylebox_override("panel", UiStyle.card(hue, 24))
	var icon_size := size * 2 / 3
	var icon := UiStyle.icon(entry["icon"] as Texture2D, icon_size)
	icon.name = "Icon"
	icon.position = Vector2((size - icon_size) / 2.0, (size - icon_size) / 2.0)
	surface.add_child(icon)
	var badge := UiStyle.badge_keycap(entry["key"] as String)
	badge.name = "KeyBadge"
	surface.add_child(badge)
	badge.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_RIGHT if badge_top else Control.PRESET_BOTTOM_RIGHT,
		Control.PRESET_MODE_MINSIZE,
	)
	var button := UiStyle.hit_button(surface, Vector2(size, size))
	button.name = "%sShortcut" % String(entry["caption"]).replace(" ", "")
	button.tooltip_text = entry["caption"] as String
	return button
