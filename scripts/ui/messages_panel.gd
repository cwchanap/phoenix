class_name MessagesPanel
extends Control
## The Messages phone app (HPA-957): Kenta's chat on PhoneFrame, opened and
## closed with J like Kumo Mart. W and S scroll, holding repeats. The panel
## shows the snapshot's arrived chats; GameHud owns the modal and asks the
## session to read them.

signal close_requested

const HEADER_GRADIENT: Array[Color] = [Color("12b673"), Color("17c3a0"), Color("17c3ff")]
const AVATAR := preload("res://assets/ui/portraits/kenta-avatar.png")
const KENTA_FILL := Color("eef3f8")
const KENJI_FILL := Color("14bc89")
const NEW_INK := Color("f04a4f")
const NEW_RING := Color(NEW_INK, 0.25)
const ROLE_INK := Color("8a7f9a")
const BUBBLE_MAX_WIDTH := 340
const BUBBLE_PADDING := 14
const BUBBLE_RADIUS := 20
const BUBBLE_TAIL_RADIUS := 6
const PHOTO_WIDTH := 250
const PHOTO_PADDING := 8
const PHOTO_PICTURE_HEIGHT := 118
const PHOTO_SKY_HEIGHT := 46
const PHOTO_SOIL: Array[Color] = [Color("c99a63"), Color("a8743f")]
const PHOTO_SKY: Array[Color] = [Color("f3e3c4"), Color("e7cfa2")]
const CROP_SIZE := 64
const CROP_COUNT := 3
const CROP_GAP := 2
const SCROLL_STEP := 80
## Frames the autowrapped bubbles take to reach their heights after a build.
const SETTLE_FRAMES := 2

var _snapshot: Dictionary = {}
## The read count when the app opened: chats from here on stay marked NEW
## until it closes, whatever the session has read since.
var _unread_from := 0
var _shown: Array = []
var _bubbles: Array[Dictionary] = []
var _settle_frames := 0
var _frame: PhoneFrame
var _new_pill: PanelContainer
var _new_label: Label
var _scroll: ScrollContainer
var _list: VBoxContainer
var _empty: Label

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    # Long 17 px text: the project's nearest filter drops strokes in a 960x540
    # window. Pixel icons set their own filter.
    texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
    _build()
    visible = false
    set_process(false)

func open_panel(snapshot: Dictionary) -> void:
    _unread_from = int(snapshot["messages_read"])
    _snapshot = snapshot.duplicate(true)
    visible = true
    _rebuild()
    # Hidden until _process has scrolled, so the old offset never shows.
    _list.modulate.a = 0.0
    _settle_frames = SETTLE_FRAMES
    set_process(true)

func present(snapshot: Dictionary) -> void:
    _snapshot = snapshot.duplicate(true)
    # Reading re-renders the open app; only a new chat changes what it shows.
    if _signature() != _shown:
        _rebuild()

## GameHud.render() supplies the session clock already formatted.
func set_status_time(time_text: String) -> void:
    _frame.set_status_time(time_text)

func status_time_text() -> String:
    return _frame.status_time_text()

func phone_frame() -> PhoneFrame:
    return _frame

## Read-only seams for tests and e2e.
func pill_text() -> String:
    return _new_label.text if _new_pill.visible else ""

func empty_text() -> String:
    return tr(_empty.text) if _empty.visible else ""

func date_texts() -> Array[String]:
    var texts: Array[String] = []
    for block in _list.get_children():
        texts.append((block.get_child(0).get_child(0) as Label).text)
    return texts

## One {from, text, photo, new, node} per message shown, oldest first. `text`
## is as translated; `photo` is a GameRules.CropKind, or -1 for a text.
func bubbles() -> Array[Dictionary]:
    return _bubbles

func _input(event: InputEvent) -> void:
    if not visible:
        return
    for step in [[&"move_up", -1], [&"move_down", 1]]:
        if event.is_action_pressed(step[0], true):
            _scroll.scroll_vertical += int(step[1]) * SCROLL_STEP
            get_viewport().set_input_as_handled()
            return

## Opens the app at the first unread chat, or at the end when all are read.
func _process(_delta: float) -> void:
    _settle_frames -= 1
    if _settle_frames > 0:
        return
    set_process(false)
    var blocks := _list.get_children()
    if _unread_from < blocks.size():
        _scroll.scroll_vertical = int((blocks[_unread_from] as Control).position.y)
    else:
        _scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
    _list.modulate.a = 1.0

func _notification(what: int) -> void:
    if what == NOTIFICATION_TRANSLATION_CHANGED and _list != null and visible:
        _rebuild()

func _signature() -> Array:
    return StoryRules.chats(_snapshot["story"]).map(
        func(chat: Dictionary) -> Array: return [chat["id"], chat["day"]]
    )

func _rebuild() -> void:
    _shown = _signature()
    _bubbles.clear()
    for block in _list.get_children():
        _list.remove_child(block)
        block.queue_free()
    var chats := StoryRules.chats(_snapshot["story"])
    for index in chats.size():
        _add_chat(index, chats[index])
    _empty.visible = chats.is_empty()
    var unread := maxi(0, chats.size() - _unread_from)
    _new_pill.visible = unread > 0
    _new_label.text = tr("%d new") % unread

func _add_chat(index: int, chat: Dictionary) -> void:
    var block := UiStyle.vbox(8)
    block.name = "Chat%d" % index
    _list.add_child(block)
    var date := PanelContainer.new()
    date.name = "DatePill%d" % index
    date.mouse_filter = Control.MOUSE_FILTER_IGNORE
    date.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    date.add_theme_stylebox_override(
        "panel", UiStyle.card(UiStyle.SOFT, UiStyle.PILL_RADIUS, [12, 3, 12, 3], false)
    )
    var stamp := UiStyle.label(
        "%s · %s" % [
            DateText.with_weekday(int(chat["day"])),
            GameRules.format_time(int(chat["minutes"])),
        ],
        14, UiStyle.INK_MUTED, 900,
    )
    stamp.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
    date.add_child(stamp)
    block.add_child(date)
    var messages: Array = chat["messages"]
    # An unread chat carries one tag, on Kenta's first message: Kenji's own are
    # never news to him.
    var tagged := -1
    if index >= _unread_from:
        tagged = messages.find_custom(func(message: Dictionary) -> bool:
            return message["from"] == StoryRules.Sender.KENTA
        )
    for message_index in messages.size():
        var is_new := message_index == tagged
        block.add_child(_message_row(messages[message_index], is_new))

func _message_row(message: Dictionary, is_new: bool) -> HBoxContainer:
    var from: StoryRules.Sender = message["from"]
    var is_kenji := from == StoryRules.Sender.KENJI
    var photo := int(message.get("photo", -1))
    var row := UiStyle.hbox(8)
    row.alignment = BoxContainer.ALIGNMENT_END if is_kenji else BoxContainer.ALIGNMENT_BEGIN
    var bubble := _photo(photo) if photo >= 0 else _text_bubble(String(message["text"]), is_kenji)
    bubble.size_flags_vertical = Control.SIZE_SHRINK_END
    if not is_kenji:
        var avatar := _avatar(40)
        avatar.size_flags_vertical = Control.SIZE_SHRINK_END
        row.add_child(avatar)
    row.add_child(bubble)
    if is_new:
        _ring(bubble)
        var tag := UiStyle.label("NEW", 12, NEW_INK, 900)
        tag.name = "NewTag"
        tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
        row.add_child(tag)
    _bubbles.append({
        "from": from,
        "text": tr(String(message["text"])) if photo < 0 else "",
        "photo": photo,
        "new": is_new,
        "node": bubble,
    })
    return row

func _text_bubble(text: String, is_kenji: bool) -> PanelContainer:
    var box := UiStyle.card(
        KENJI_FILL if is_kenji else KENTA_FILL,
        BUBBLE_RADIUS,
        [BUBBLE_PADDING, 9, BUBBLE_PADDING, 9],
        false,
    )
    if is_kenji:
        box.corner_radius_bottom_right = BUBBLE_TAIL_RADIUS
    else:
        box.corner_radius_bottom_left = BUBBLE_TAIL_RADIUS
    var bubble := PanelContainer.new()
    bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
    bubble.add_theme_stylebox_override("panel", box)
    var label := UiStyle.label(text, 17, UiStyle.CARD if is_kenji else UiStyle.INK, 700)
    label.name = "Text"
    # An autowrapped label has no width of its own: give it the line's, capped.
    var line := label.get_theme_font("font").get_string_size(
        tr(text), HORIZONTAL_ALIGNMENT_LEFT, -1, 17
    )
    label.custom_minimum_size.x = minf(
        ceilf(line.x) + 2.0, BUBBLE_MAX_WIDTH - BUBBLE_PADDING * 2
    )
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    bubble.add_child(label)
    return bubble

## A framed picture of three crops on the soil under a strip of sky.
func _photo(kind: int) -> PanelContainer:
    var frame := PanelContainer.new()
    frame.name = "Photo"
    frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var box := UiStyle.card(
        UiStyle.CARD, 16, [PHOTO_PADDING, PHOTO_PADDING, PHOTO_PADDING, PHOTO_PADDING], false
    )
    box.border_color = Color("d8eee4")
    box.set_border_width_all(2)
    frame.add_theme_stylebox_override("panel", box)
    var size_px := Vector2i(PHOTO_WIDTH - PHOTO_PADDING * 2, PHOTO_PICTURE_HEIGHT)
    var picture := Control.new()
    picture.name = "Picture"
    picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
    picture.custom_minimum_size = size_px
    frame.add_child(picture)
    picture.add_child(_picture_layer(
        UiStyle.rounded_gradient_texture(PHOTO_SOIL, size_px, 10, 10, true)
    ))
    picture.add_child(_picture_layer(UiStyle.rounded_gradient_texture(
        PHOTO_SKY, Vector2i(size_px.x, PHOTO_SKY_HEIGHT), 10, 0, true
    )))
    var row_width := CROP_COUNT * CROP_SIZE + (CROP_COUNT - 1) * CROP_GAP
    for index in CROP_COUNT:
        var crop := UiStyle.icon(UiStyle.crop_texture(kind), CROP_SIZE)
        crop.name = "%s%d" % [GameRules.crop_display_name(kind), index]
        crop.position = Vector2(
            (size_px.x - row_width) / 2.0 + index * (CROP_SIZE + CROP_GAP),
            PHOTO_PICTURE_HEIGHT - CROP_SIZE - 10,
        )
        crop.size = Vector2(CROP_SIZE, CROP_SIZE)
        picture.add_child(crop)
    return frame

func _picture_layer(texture: Texture2D) -> TextureRect:
    var layer := TextureRect.new()
    layer.texture = texture
    layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.size = texture.get_size()
    return layer

## The red halo round a NEW bubble, drawn just outside its own box.
func _ring(bubble: PanelContainer) -> void:
    var base := bubble.get_theme_stylebox("panel") as StyleBoxFlat
    var halo := base.duplicate() as StyleBoxFlat
    halo.draw_center = false
    halo.border_color = NEW_RING
    halo.set_border_width_all(3)
    halo.set_expand_margin_all(3.0)
    for corner in [CORNER_TOP_LEFT, CORNER_TOP_RIGHT, CORNER_BOTTOM_LEFT, CORNER_BOTTOM_RIGHT]:
        halo.set_corner_radius(corner, base.get_corner_radius(corner) + 3)
    bubble.draw.connect(func() -> void:
        bubble.draw_style_box(halo, Rect2(Vector2.ZERO, bubble.size))
    )

func _avatar(size_px: int) -> TextureRect:
    var avatar := UiStyle.icon(AVATAR, size_px)
    avatar.name = "Avatar"
    # A painted portrait, not pixel art.
    avatar.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    return avatar

func _build() -> void:
    _frame = UiStyle.phone_mount(self)
    _frame.set_app_header("Messages", "メッセージ", HEADER_GRADIENT)
    _new_pill = PanelContainer.new()
    _new_pill.name = "NewPill"
    _new_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _new_pill.add_theme_stylebox_override(
        "panel",
        UiStyle.card(Color(1.0, 1.0, 1.0, 0.26), UiStyle.PILL_RADIUS, [14, 5, 14, 5], false),
    )
    _frame.app_header_accessory().add_child(_new_pill)
    _new_label = UiStyle.label("", 18, UiStyle.CARD, 900)
    _new_label.name = "Value"
    _new_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
    _new_pill.add_child(_new_label)

    var layout := MarginContainer.new()
    layout.name = "Layout"
    layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
    for side in [["left", 18], ["top", -12], ["right", 18], ["bottom", 8]]:
        layout.add_theme_constant_override("margin_" + side[0], side[1])
    layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _frame.content_mount().add_child(layout)
    var column := UiStyle.vbox(10)
    column.name = "Column"
    layout.add_child(column)
    column.add_child(_contact_card())
    column.add_child(_chat_card())
    _build_footer()

func _contact_card() -> PanelContainer:
    var card := PanelContainer.new()
    card.name = "Contact"
    card.mouse_filter = Control.MOUSE_FILTER_IGNORE
    card.add_theme_stylebox_override(
        "panel", UiStyle.card(UiStyle.CARD, 22, [16, 12, 16, 12], false)
    )
    var row := UiStyle.hbox(14)
    card.add_child(row)
    var avatar := _avatar(54)
    avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    row.add_child(avatar)
    var lines := UiStyle.vbox(0)
    lines.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    row.add_child(lines)
    var who := UiStyle.label("Takahashi Kenta", 22, UiStyle.INK, 900)
    who.name = "Name"
    lines.add_child(who)
    var role := UiStyle.label("Former colleague", 15, ROLE_INK, 700)
    role.name = "Role"
    lines.add_child(role)
    return card

func _chat_card() -> PanelContainer:
    var card := PanelContainer.new()
    card.name = "ChatCard"
    card.mouse_filter = Control.MOUSE_FILTER_IGNORE
    card.size_flags_vertical = Control.SIZE_EXPAND_FILL
    card.add_theme_stylebox_override(
        "panel", UiStyle.card(UiStyle.CARD, 22, [8, 12, 8, 10], false)
    )
    _scroll = ScrollContainer.new()
    _scroll.name = "Chat"
    _scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    _scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
    card.add_child(_scroll)
    # Side room for a NEW bubble's halo, which the scroll would clip.
    var inset := MarginContainer.new()
    inset.name = "Inset"
    inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
    inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    for side in [["left", 4], ["top", 0], ["right", 4], ["bottom", 4]]:
        inset.add_theme_constant_override("margin_" + side[0], side[1])
    _scroll.add_child(inset)
    _list = UiStyle.vbox(8)
    _list.name = "Messages"
    inset.add_child(_list)
    _empty = UiStyle.label("No messages yet.", 17, UiStyle.INK_MUTED, 800)
    _empty.name = "Empty"
    _empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    card.add_child(_empty)
    return card

func _build_footer() -> void:
    var keys := UiStyle.hbox(4)
    keys.name = "Keys"
    keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _frame.footer_mount().add_child(keys)
    for key in ["W", "S"]:
        var cap := UiStyle.keycap(key, true)
        cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
        keys.add_child(cap)
    var scroll_word := UiStyle.label("scroll", 15, UiStyle.INK_MUTED, 800)
    scroll_word.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    keys.add_child(scroll_word)
    var spacer := Control.new()
    spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
    spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    keys.add_child(spacer)
    var close_button := UiStyle.hit_button(UiStyle.key_hint("J", "close"))
    close_button.name = "CloseButton"
    close_button.pressed.connect(close_requested.emit)
    keys.add_child(close_button)
