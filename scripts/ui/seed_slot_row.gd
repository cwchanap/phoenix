class_name SeedSlotRow
extends Control
## The eight-slot seed quick-bar (PHX-83), pinned bottom-left at 1920x1080 and
## shared by the live world and the Bag app. Renders snapshot state and emits
## slot_pressed(index); owns no gameplay state.

signal slot_pressed(index: int)

const SLOT_COUNT := SeedSlots.SLOT_COUNT
const TILE_SIZE := 72.0
const TILE_GAP := 8.0
const TILE_STRIDE := TILE_SIZE + TILE_GAP
const TILE_RADIUS := 18
const ROW_WIDTH := SLOT_COUNT * TILE_SIZE + (SLOT_COUNT - 1) * TILE_GAP
const MARGIN_LEFT := 32.0
const MARGIN_BOTTOM := 46.0
const PACKET_SIZE := 56
const KEY_BADGE_SIZE := Vector2(32, 32)
const KEY_BADGE_RADIUS := 10
const PICKED_LABEL_GAP := 20.0
const PICKED_RING_WIDTH := 4
const PICKED_OUTER_RING_WIDTH := 3
const OUT_OF_SEASON_FILL := Color("e6dbcd")
const SEASON_TAG_FILL := Color("9a4508")
const GREY_BADGE_FILL := Color("75687a")
const EMPTY_FILL := Color(UiStyle.INK, 0.55)
const EMPTY_BORDER := Color(1.0, 1.0, 1.0, 0.6)
const OUT_OF_SEASON_PACKET := Color(1.0, 1.0, 1.0, 0.55)
const RUN_OUT_PACKET := Color(0.55, 0.55, 0.58, 0.65)

var _slots: Array[Dictionary] = []
var _picked_slot := 0
var _picked_pill: PanelContainer
var _picked_name_label: Label
var _picked_pointer: Polygon2D
var _last_snapshot: Dictionary = {}

func _init() -> void:
	name = "SeedSlotRow"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(ROW_WIDTH, TILE_SIZE)
	size = Vector2(ROW_WIDTH, TILE_SIZE)
	UiStyle.pin(self, CORNER_BOTTOM_LEFT, Vector2(MARGIN_LEFT, MARGIN_BOTTOM))
	_build_slots()
	_build_picked_label()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and not _last_snapshot.is_empty():
		render(_last_snapshot)

func render(snapshot: Dictionary) -> void:
	_last_snapshot = snapshot.duplicate(true)
	var seed_slots: Array[StringName] = SeedSlots.canonical_slots(snapshot.get("seed_slots", []))
	var bag: Dictionary = snapshot.get("bag", {})
	var day := int(snapshot.get("day", 1))
	_picked_slot = clampi(int(snapshot.get("picked_slot", 0)), 0, SLOT_COUNT - 1)

	for index in SLOT_COUNT:
		var entry: Dictionary = _slots[index]
		var seed_id := seed_slots[index]
		var state := SeedSlots.slot_state(seed_id, bag, day)
		var picked := index == _picked_slot
		entry["state"] = state
		entry["seed_id"] = seed_id
		_apply_slot_visual(entry, seed_id, bag, day, state, picked)

	var picked_entry: Dictionary = _slots[_picked_slot]
	var picked_state: SeedSlots.State = picked_entry["state"]
	var picked_id: StringName = picked_entry["seed_id"]
	if picked_state == SeedSlots.State.EMPTY or picked_id == &"":
		_picked_name_label.text = ""
		_picked_pill.visible = false
		_picked_pointer.visible = false
	else:
		var kind := ItemRules.crop_for(picked_id)
		_picked_name_label.text = tr(GameRules.crop_display_name(kind))
		_picked_pill.visible = true
		_picked_pointer.visible = true
		_layout_picked_pill()

## Read-only seams for tests and the MCP driver.
func picked_name_label() -> Label:
	return _picked_name_label

func picked_name_text() -> String:
	return _picked_name_label.text if _picked_pill.visible else ""

func picked_slot() -> int:
	return _picked_slot

func slot_count_text(index: int) -> String:
	var pill := _slots[index]["count_pill"] as Control
	return (_slots[index]["count_label"] as Label).text if pill.visible else ""

func slot_season_text(index: int) -> String:
	var tag := _slots[index]["season_tag"] as Control
	return (_slots[index]["season_label"] as Label).text if tag.visible else ""

func slot_state(index: int) -> SeedSlots.State:
	return _slots[index]["state"] as SeedSlots.State

func slot_button(index: int) -> Button:
	return _slots[index]["button"] as Button

func slot_rect(index: int) -> Rect2:
	return (_slots[index]["button"] as Button).get_global_rect()

func _build_slots() -> void:
	for index in SLOT_COUNT:
		var button := Button.new()
		button.name = "Slot%d" % (index + 1)
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.clip_contents = false
		button.position = Vector2(float(index) * TILE_STRIDE, 0.0)
		button.custom_minimum_size = Vector2(TILE_SIZE, TILE_SIZE)
		button.size = Vector2(TILE_SIZE, TILE_SIZE)
		for state_name in ["normal", "hover", "pressed", "focus", "disabled"]:
			button.add_theme_stylebox_override(state_name, StyleBoxEmpty.new())
		button.pressed.connect(func() -> void: slot_pressed.emit(index))
		add_child(button)

		var outer_ring := Panel.new()
		outer_ring.name = "OuterRing"
		outer_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		outer_ring.position = Vector2(-PICKED_OUTER_RING_WIDTH, -PICKED_OUTER_RING_WIDTH)
		outer_ring.size = Vector2(
			TILE_SIZE + PICKED_OUTER_RING_WIDTH * 2,
			TILE_SIZE + PICKED_OUTER_RING_WIDTH * 2,
		)
		var outer_box := UiStyle.outlined(
			UiStyle.card(Color.TRANSPARENT, TILE_RADIUS + PICKED_OUTER_RING_WIDTH, [0, 0, 0, 0], false),
			UiStyle.CARD,
			PICKED_OUTER_RING_WIDTH,
		)
		outer_ring.add_theme_stylebox_override("panel", outer_box)
		outer_ring.visible = false
		button.add_child(outer_ring)

		var tile := Panel.new()
		tile.name = "Tile"
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.size = Vector2(TILE_SIZE, TILE_SIZE)
		var tile_box := UiStyle.card(EMPTY_FILL, TILE_RADIUS, [0, 0, 0, 0], false)
		tile.add_theme_stylebox_override("panel", tile_box)
		button.add_child(tile)

		var packet := TextureRect.new()
		packet.name = "Packet"
		packet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		packet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		packet.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		packet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		packet.position = Vector2(
			(TILE_SIZE - PACKET_SIZE) * 0.5,
			(TILE_SIZE - PACKET_SIZE) * 0.5,
		)
		packet.size = Vector2(PACKET_SIZE, PACKET_SIZE)
		packet.visible = false
		button.add_child(packet)

		var season_tag := PanelContainer.new()
		season_tag.name = "SeasonTag"
		season_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		season_tag.position = Vector2(3.0, 26.0)
		season_tag.custom_minimum_size = Vector2(66.0, 22.0)
		season_tag.size = Vector2(66.0, 22.0)
		season_tag.add_theme_stylebox_override(
			"panel", UiStyle.card(SEASON_TAG_FILL, 8, [4, 0, 4, 0], false)
		)
		var season_label := UiStyle.label("", 14, UiStyle.CARD, 800)
		season_label.name = "Label"
		season_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		season_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		season_tag.add_child(season_label)
		season_tag.visible = false
		button.add_child(season_tag)

		var picked_ring := Panel.new()
		picked_ring.name = "PickedRing"
		picked_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picked_ring.size = Vector2(TILE_SIZE, TILE_SIZE)
		var ring_box := UiStyle.outlined(
			UiStyle.card(Color.TRANSPARENT, TILE_RADIUS, [0, 0, 0, 0], false),
			UiStyle.ACCENT,
			PICKED_RING_WIDTH,
		)
		picked_ring.add_theme_stylebox_override("panel", ring_box)
		picked_ring.visible = false
		button.add_child(picked_ring)

		var count_pill := PanelContainer.new()
		count_pill.name = "CountPill"
		count_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count_pill.anchor_left = 1.0
		count_pill.anchor_right = 1.0
		count_pill.anchor_top = 0.0
		count_pill.anchor_bottom = 0.0
		count_pill.offset_left = 5.0
		count_pill.offset_right = 5.0
		count_pill.offset_top = -9.0
		count_pill.offset_bottom = 17.0
		count_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		count_pill.custom_minimum_size = Vector2(30.0, 26.0)
		var count_box := UiStyle.card(UiStyle.BADGE, UiStyle.PILL_RADIUS, [8, 0, 8, 0], false)
		count_pill.add_theme_stylebox_override("panel", count_box)
		var count_label := UiStyle.label("", 14, UiStyle.CARD, 800)
		count_label.name = "Label"
		count_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count_pill.add_child(count_label)
		count_pill.visible = false
		button.add_child(count_pill)

		var key_badge := PanelContainer.new()
		key_badge.name = "KeyBadge"
		key_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_badge.position = Vector2((TILE_SIZE - KEY_BADGE_SIZE.x) * 0.5, TILE_SIZE - 16.0)
		key_badge.custom_minimum_size = KEY_BADGE_SIZE
		key_badge.size = KEY_BADGE_SIZE
		var key_box := UiStyle.outlined(
			UiStyle.card(GREY_BADGE_FILL, KEY_BADGE_RADIUS, [0, 0, 0, 0], false),
			UiStyle.CARD,
			3,
		)
		key_badge.add_theme_stylebox_override("panel", key_box)
		var key_label := UiStyle.label(str(index + 1), 14, UiStyle.CARD, 800)
		key_label.name = "Key"
		key_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		key_badge.add_child(key_label)
		button.add_child(key_badge)

		_slots.append({
			"button": button,
			"outer_ring": outer_ring,
			"tile_box": tile_box,
			"picked_ring": picked_ring,
			"packet": packet,
			"season_tag": season_tag,
			"season_label": season_label,
			"count_pill": count_pill,
			"count_box": count_box,
			"count_label": count_label,
			"key_box": key_box,
			"state": SeedSlots.State.EMPTY,
			"seed_id": &"",
		})

func _build_picked_label() -> void:
	_picked_pill = PanelContainer.new()
	_picked_pill.name = "PickedLabel"
	_picked_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill_box := UiStyle.outlined(
		UiStyle.card(UiStyle.ACCENT, UiStyle.PILL_RADIUS, [16, 4, 16, 4], true),
		UiStyle.CARD,
		3,
	)
	_picked_pill.add_theme_stylebox_override("panel", pill_box)
	_picked_name_label = UiStyle.label("", 22, UiStyle.CARD, 900)
	_picked_name_label.name = "Name"
	_picked_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_picked_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_picked_pill.add_child(_picked_name_label)
	_picked_pill.minimum_size_changed.connect(_layout_picked_pill)
	_picked_pill.visible = false
	add_child(_picked_pill)

	_picked_pointer = Polygon2D.new()
	_picked_pointer.name = "Pointer"
	_picked_pointer.polygon = PackedVector2Array([
		Vector2(-8.0, 0.0),
		Vector2(8.0, 0.0),
		Vector2(0.0, 9.0),
	])
	_picked_pointer.color = UiStyle.CARD
	_picked_pointer.visible = false
	add_child(_picked_pointer)

func _apply_slot_visual(
	entry: Dictionary,
	seed_id: StringName,
	bag: Dictionary,
	day: int,
	state: SeedSlots.State,
	picked: bool,
) -> void:
	var outer_ring := entry["outer_ring"] as Panel
	var picked_ring := entry["picked_ring"] as Panel
	var tile_box := entry["tile_box"] as StyleBoxFlat
	var packet := entry["packet"] as TextureRect
	var season_tag := entry["season_tag"] as PanelContainer
	var season_label := entry["season_label"] as Label
	var count_pill := entry["count_pill"] as PanelContainer
	var count_box := entry["count_box"] as StyleBoxFlat
	var count_label := entry["count_label"] as Label
	var key_box := entry["key_box"] as StyleBoxFlat

	outer_ring.visible = picked
	picked_ring.visible = picked

	match state:
		SeedSlots.State.EMPTY:
			tile_box.bg_color = EMPTY_FILL
			tile_box.border_color = EMPTY_BORDER
			tile_box.set_border_width_all(3)
			packet.visible = false
			season_tag.visible = false
			count_pill.visible = false
			key_box.bg_color = GREY_BADGE_FILL
		SeedSlots.State.READY:
			var kind := ItemRules.crop_for(seed_id)
			tile_box.bg_color = UiStyle.CARD
			tile_box.set_border_width_all(0)
			packet.texture = UiStyle.seed_packet_texture(kind)
			packet.modulate = Color.WHITE
			packet.visible = true
			season_tag.visible = false
			count_label.text = str(ItemRules.count_in(bag, seed_id))
			count_box.bg_color = UiStyle.ACCENT if picked else UiStyle.BADGE
			count_pill.visible = true
			key_box.bg_color = UiStyle.BADGE
		SeedSlots.State.OUT_OF_SEASON:
			var kind := ItemRules.crop_for(seed_id)
			tile_box.bg_color = UiStyle.CARD if picked else OUT_OF_SEASON_FILL
			tile_box.set_border_width_all(0)
			packet.texture = UiStyle.seed_packet_texture(kind)
			packet.modulate = OUT_OF_SEASON_PACKET
			packet.visible = true
			season_label.text = tr(CalendarRules.season_name(GameRules.next_growing_season(kind, day)))
			season_tag.visible = true
			count_label.text = str(ItemRules.count_in(bag, seed_id))
			count_box.bg_color = UiStyle.ACCENT if picked else UiStyle.BADGE
			count_pill.visible = true
			key_box.bg_color = UiStyle.BADGE
		SeedSlots.State.RUN_OUT:
			var kind := ItemRules.crop_for(seed_id)
			tile_box.bg_color = UiStyle.CARD if picked else UiStyle.OFF
			tile_box.set_border_width_all(0)
			packet.texture = UiStyle.seed_packet_texture(kind)
			packet.modulate = RUN_OUT_PACKET
			packet.visible = true
			season_tag.visible = false
			count_label.text = "0"
			count_box.bg_color = GREY_BADGE_FILL
			count_pill.visible = true
			key_box.bg_color = UiStyle.BADGE

func _layout_picked_pill() -> void:
	if _picked_pill == null or not _picked_pill.visible:
		return
	var pill_size := _picked_pill.get_combined_minimum_size()
	var center_x := float(_picked_slot) * TILE_STRIDE + TILE_SIZE * 0.5
	var pill_x := clampf(center_x - pill_size.x * 0.5, 0.0, ROW_WIDTH - pill_size.x)
	_picked_pill.position = Vector2(pill_x, -PICKED_LABEL_GAP - pill_size.y)
	_picked_pill.size = pill_size
	_picked_pointer.position = Vector2(center_x, -PICKED_LABEL_GAP - 2.0)
