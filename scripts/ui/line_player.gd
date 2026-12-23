class_name LinePlayer
extends Control
## The prologue's line playback, moved out of OnboardingOverlay (HPA-957) so a
## story scene can reuse it: the dock, name tag, role pill and body, the
## portrait, narration with its scrim, the note card, typing and motion, the
## line index with its finish-then-advance rule, and the keyed tween helpers.
## The owner appends its own chrome on top and drives the player through
## play/reshow/advance/skip; the player owns no gameplay state.

signal line_shown(index: int, first: bool)
signal finished(by_click: bool)
signal skipped

## The look is a closed enum: the prologue builds the scrim, the floating
## narration and the note card; a story scene does not.
enum Mode { PROLOGUE, STORY }

const PORTRAIT_POSITION := Vector2(220, 96)
const PORTRAIT_SIZE := Vector2(600, 840)
const NOTE_POSITION := Vector2(540, 260)
const NOTE_SIZE := Vector2(840, 520)
const NOTE_TILT_DEGREES := -1.8
const NARRATION_TOP := 760.0
# Darkens the lower part of narration pages so the white text reads over any painting.
const SCRIM_INK := Color("0b0714")
const SCRIM_HEIGHT := 560.0
const PAPER := Color("fffaf0")
const PAPER_INK := Color("3b2a1e")
const INNER_VOICE_INK := Color("6b4a9e")
const INNER_VOICE_BODY := Color("5e4470")
## Typing waits for the prologue's fade-in to be mostly done before it starts.
const TYPING_DELAY_SECONDS := 0.45
const TYPING_CHARACTERS_PER_SECOND := 30.0
const NOTE_DROP_SECONDS := 0.7
const NOTE_DROP_HEIGHT := 60.0
const NOTE_DROP_TILT_DEGREES := -8.0
const PORTRAIT_SLIDE := 60.0
const PORTRAIT_ENTER_DELAY := 0.3
const PORTRAIT_ENTER_SECONDS := 0.5
const PORTRAIT_DIM_SECONDS := 0.2
const PORTRAIT_BREATH := 3.0
const NAME_POP_SECONDS := 0.22
## A story scene's listening resident (HPA-958): darker but opaque, because it
## stands over the live world, which DialoguePanel.DIMMED would show through.
const STORY_LISTENER_TINT := Color(0.6, 0.6, 0.6)
## The story scene's box (HPA-957): it sits 40 px above the screen's bottom
## edge and never shrinks below 300 px.
const STORY_DOCK_MARGIN := 40.0
const STORY_BOX_MIN_HEIGHT := 300.0
## Kenji's thoughts read violet to blue — tag, pill and top line alike;
## every other line keeps the pink-to-orange accent.
const THOUGHT_GRADIENT: Array[Color] = [UiStyle.VIOLET, UiStyle.BLUE]

## Plays the HPA-1250 motion. Fixtures set it false for instant, still pages.
var animate := true
## Holds back only `advance()` (Enter, Space, click) while the owner fades
## between scenes; Esc and `skip()` always work while the player is visible.
var locked := false

var _mode := Mode.PROLOGUE
var _scrim: TextureRect
var _band: PanelContainer
var _portrait: TextureRect
var _narration: Label
var _note_drop: Control
var _note_card: PanelContainer
var _note_text: Label
var _dock: Control
var _dock_footer: HBoxContainer
var _dock_overlay: Control
var _name_row: Control
var _name_tag: SlantTag
var _role: Label
var _body: Label
var _lines: Array = []
var _scene_portrait := -1
var _typing_delay := 0.0
var _line_index := 0
# Increments on every play(), so portrait motion knows a fresh scene began.
var _play_id := 0
# True until the next entrance plays, so the owner can repaint the whole
# scene (stage, tag, fade) after a stop, exactly as a scene start does.
var _cold := true
# The line whose motion last played, so a re-render never restarts it.
var _shown_line := -1
var _portrait_play := -1
var _portrait_slide := 0.0
var _motion_time := 0.0
var _tweens: Dictionary = {}

func _init(mode := Mode.PROLOGUE) -> void:
    _mode = mode
    mouse_filter = Control.MOUSE_FILTER_STOP
    set_anchors_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
    # Nothing to animate until play().
    set_process(false)
    gui_input.connect(_on_gui_input)
    if _mode == Mode.PROLOGUE:
        _scrim = _build_scrim()
        add_child(_scrim)
    _portrait = _picture("Portrait", PORTRAIT_POSITION, PORTRAIT_SIZE)
    if _mode == Mode.PROLOGUE:
        var narration_column := UiStyle.vbox(0)
        narration_column.name = "NarrationBox"
        narration_column.set_anchors_preset(Control.PRESET_TOP_WIDE)
        narration_column.offset_left = 240.0
        narration_column.offset_top = NARRATION_TOP
        narration_column.offset_right = -240.0
        add_child(narration_column)
        _narration = UiStyle.shadowed_label("", 38, 500)
        _narration.name = "Narration"
        _narration.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        _narration.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        narration_column.add_child(_narration)

        # The note drops by moving this plain holder, never the card itself: moving
        # the PanelContainer while its wrapped text is still unsized balloons it.
        _note_drop = Control.new()
        _note_drop.name = "NoteDrop"
        _note_drop.mouse_filter = Control.MOUSE_FILTER_IGNORE
        UiStyle.pin(_note_drop, CORNER_TOP_LEFT, NOTE_POSITION)
        add_child(_note_drop)
        _note_card = PanelContainer.new()
        _note_card.name = "NoteCard"
        _note_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
        var paper := UiStyle.card(PAPER, 6, [96, 84, 96, 64], false)
        paper.shadow_color = Color(0.0, 0.0, 0.0, 0.6)
        paper.shadow_size = 70
        paper.shadow_offset = Vector2(0, 30)
        _note_card.add_theme_stylebox_override("panel", paper)
        _note_card.custom_minimum_size = NOTE_SIZE
        _note_card.pivot_offset = NOTE_SIZE / 2.0
        _note_card.rotation = deg_to_rad(NOTE_TILT_DEGREES)
        _note_card.visible = false
        _note_drop.add_child(_note_card)
        _note_text = UiStyle.label("", 40, PAPER_INK, 500)
        _note_text.name = "NoteText"
        _note_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        _note_card.add_child(_note_text)

    _dock = UiStyle.vn_dock(STORY_DOCK_MARGIN if _mode == Mode.STORY else 130.0)
    if _mode == Mode.STORY:
        # The box is the dock's white card: it never shrinks below 300 px and
        # its top line flips between the accent and the thought gradient.
        (_dock.find_child("Box", true, false) as Control).custom_minimum_size = Vector2(
            0, STORY_BOX_MIN_HEIGHT
        )
        _band = _dock.find_child("Band", true, false) as PanelContainer
    add_child(_dock)
    var content := _dock.find_child("Content", true, false) as VBoxContainer
    _dock_overlay = _dock.find_child("Overlay", true, false) as Control

    _body = UiStyle.label("", 36, UiStyle.INK, 700)
    _body.name = "Body"
    _body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    content.add_child(_body)

    # The owner's controls (Begin Day 1, the story scene's dots and buttons)
    # ride these mounts, the way PhoneFrame offers mounts to its apps.
    _dock_footer = UiStyle.hbox(18)
    _dock_footer.name = "Footer"
    content.add_child(_dock_footer)
    if _mode == Mode.STORY:
        # The box has a floor height, so the body takes the slack and the
        # footer stays on the bottom edge however short the line is.
        (content.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
        _body.size_flags_vertical = Control.SIZE_EXPAND_FILL

    _name_row = UiStyle.hbox(14)
    _name_row.name = "NameRow"
    _dock_overlay.add_child(_name_row)
    UiStyle.pin(_name_row, CORNER_TOP_LEFT, Vector2(40, -28))
    _name_tag = SlantTag.new("", UiStyle.ACCENT_GRADIENT, UiStyle.CARD, 34)
    _name_tag.name = "NameTag"
    _name_tag.pad(30, 6)
    _name_row.add_child(_name_tag)
    var role_pill := PanelContainer.new()
    role_pill.name = "RolePill"
    role_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
    role_pill.add_theme_stylebox_override(
        "panel", UiStyle.card(UiStyle.CARD, UiStyle.PILL_RADIUS, [18, 6, 18, 6])
    )
    role_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    _name_row.add_child(role_pill)
    _role = UiStyle.label("", 17, UiStyle.INK_MUTED, 800)
    _role.name = "Role"
    role_pill.add_child(_role)

    for label in [_narration, _body]:
        if label != null:
            (label as Label).visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING

## Starts a list of lines. `portrait` is the scene's listening portrait and
## `typing_delay` applies to the first line only: the prologue passes
## TYPING_DELAY_SECONDS to wait out its fade from black, a story scene passes
## nothing.
func play(lines: Array, portrait := -1, typing_delay := 0.0) -> void:
    _lines = lines
    _scene_portrait = portrait
    _typing_delay = typing_delay
    _play_id += 1
    _line_index = 0
    _shown_line = -1
    _cold = true
    locked = false
    _show_line()

## Redraws the current line after a language change; motion replays only when
## the player was stopped in between, so a plain re-render never restarts it.
func reshow() -> void:
    if _lines.is_empty():
        return
    _show_line()

## Kills every tween and settles; the owner is hiding the player or its motion.
func stop() -> void:
    for key in _tweens.keys():
        kill_tween(key)
    set_process(false)
    locked = false
    _name_row.scale = Vector2.ONE
    _name_row.modulate.a = 1.0
    _portrait_slide = 0.0
    _portrait.position = PORTRAIT_POSITION
    _portrait.self_modulate.a = 1.0
    _settle_line()
    _shown_line = -1
    _portrait_play = -1
    _cold = true

## One step forward: a line still typing finishes first; past the last line
## the player reports finished(by_click) and the owner decides what that means.
func advance(by_click := false) -> void:
    if locked or _lines.is_empty():
        return
    if not is_line_revealed():
        _reveal_line_now()
        return
    if _line_index + 1 < _lines.size():
        _line_index += 1
        _show_line()
    else:
        finished.emit(by_click)

func skip() -> void:
    skipped.emit()

func dock_footer() -> Control:
    return _dock_footer

func dock_overlay() -> Control:
    return _dock_overlay

func line_index() -> int:
    return _line_index

## True once the current line is fully on screen (typed out, or its note dropped).
func is_line_revealed() -> bool:
    return not is_running(&"reveal")

## The text on screen, translated; empty when no line element shows.
func visible_text() -> String:
    for label in [_narration, _body, _note_text]:
        var line := label as Label
        if line == null or not line.is_visible_in_tree():
            continue
        var shown := line.atr(line.text)
        if shown.strip_edges() != "":
            return shown
    return ""

## Releases the portrait art once the owner hides the player.
func clear_portrait() -> void:
    _portrait.texture = null

func _unhandled_input(event: InputEvent) -> void:
    if not is_visible_in_tree():
        return
    if event.is_action_pressed(&"ui_cancel"):
        get_viewport().set_input_as_handled()
        skip()
    elif event.is_action_pressed(&"ui_accept"):
        get_viewport().set_input_as_handled()
        advance()

func _on_gui_input(event: InputEvent) -> void:
    var click := event as InputEventMouseButton
    if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
        return
    accept_event()
    advance(true)

func _process(delta: float) -> void:
    _motion_time += delta
    _portrait.position = PORTRAIT_POSITION + Vector2(_portrait_slide, sin(_motion_time * 1.7) * PORTRAIT_BREATH)

func _show_line() -> void:
    var line := _line()
    var kind := int(line["kind"])
    var speaker := int(line.get("villager", -1))
    var replay := _shown_line != _line_index
    _shown_line = _line_index
    _render_portrait(_scene_portrait, kind, speaker)
    if _narration != null:
        _narration.visible = kind == ContentRules.LineKind.NARRATION
        _scrim.visible = _narration.visible
        _narration.text = String(line["text"])
    _render_note()
    _render_dock(line, kind, speaker)
    if replay:
        var first := _cold
        _cold = false
        _play_line_entrance(kind, first)
        line_shown.emit(_line_index, first)
    set_process(animate)

## Types the line out (or drops the note) and pops the speaker's name tag in.
func _play_line_entrance(kind: int, first_in_scene: bool) -> void:
    kill_tween(&"reveal")
    _settle_line()
    if not animate:
        return
    var delay := _typing_delay if first_in_scene else 0.0
    if kind == ContentRules.LineKind.NOTE and _note_drop != null:
        _note_drop.position.y = NOTE_POSITION.y - NOTE_DROP_HEIGHT
        _note_card.rotation = deg_to_rad(NOTE_DROP_TILT_DEGREES)
        _note_card.modulate.a = 0.0
        var drop := restart_tween(&"reveal").set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
        drop.tween_property(_note_drop, "position:y", NOTE_POSITION.y, NOTE_DROP_SECONDS).set_delay(delay)
        drop.tween_property(_note_card, "rotation", deg_to_rad(NOTE_TILT_DEGREES), NOTE_DROP_SECONDS).set_delay(delay).set_trans(Tween.TRANS_BACK)
        drop.tween_property(_note_card, "modulate:a", 1.0, NOTE_DROP_SECONDS * 0.6).set_delay(delay)
        return
    var label := _narration if kind == ContentRules.LineKind.NARRATION and _narration != null else _body
    var characters := label.get_total_character_count()
    if characters > 0:
        label.visible_ratio = 0.0
        var typing := restart_tween(&"reveal")
        typing.tween_interval(delay)
        typing.tween_property(label, "visible_ratio", 1.0, characters / TYPING_CHARACTERS_PER_SECOND)
    if _dock.visible and _name_row.visible:
        _name_row.pivot_offset = Vector2(0, _name_row.size.y / 2.0)
        _name_row.scale = Vector2.ONE * 0.92
        _name_row.modulate.a = 0.0
        var pop := restart_tween(&"name").set_parallel().set_trans(Tween.TRANS_SINE)
        pop.tween_property(_name_row, "scale", Vector2.ONE, NAME_POP_SECONDS)
        pop.tween_property(_name_row, "modulate:a", 1.0, NAME_POP_SECONDS)

## Enter or a click while a line is still appearing shows the whole line at once.
func _reveal_line_now() -> void:
    kill_tween(&"reveal")
    _settle_line()

## Puts the current line's text and note card in their resting, fully shown state.
func _settle_line() -> void:
    _body.visible_ratio = 1.0
    if _narration != null:
        _narration.visible_ratio = 1.0
    if _note_drop != null:
        _note_drop.position.y = NOTE_POSITION.y
        _note_card.rotation = deg_to_rad(NOTE_TILT_DEGREES)
        _note_card.modulate.a = 1.0

## A fresh tween under `key`, replacing (and killing) the previous one.
func restart_tween(key: StringName) -> Tween:
    kill_tween(key)
    var tween := create_tween()
    _tweens[key] = tween
    return tween

func kill_tween(key: StringName) -> void:
    var tween: Tween = _tweens.get(key)
    if tween != null and tween.is_valid():
        tween.kill()
    _tweens.erase(key)

func is_running(key: StringName) -> bool:
    var tween: Tween = _tweens.get(key)
    return tween != null and tween.is_valid() and tween.is_running()

## A bottom-up gradient (92% ink at the edge, clear at the top) drawn only behind narration.
func _build_scrim() -> TextureRect:
    var gradient := Gradient.new()
    gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
    gradient.colors = PackedColorArray([Color(SCRIM_INK, 0.0), Color(SCRIM_INK, 0.65), Color(SCRIM_INK, 0.92)])
    var texture := GradientTexture2D.new()
    texture.gradient = gradient
    texture.fill_from = Vector2.ZERO
    texture.fill_to = Vector2(0.0, 1.0)
    texture.width = 4
    texture.height = 256
    var scrim := TextureRect.new()
    scrim.name = "Scrim"
    scrim.texture = texture
    scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    scrim.stretch_mode = TextureRect.STRETCH_SCALE
    scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
    scrim.anchor_top = 1.0
    scrim.anchor_right = 1.0
    scrim.anchor_bottom = 1.0
    scrim.offset_top = -SCRIM_HEIGHT
    scrim.grow_vertical = Control.GROW_DIRECTION_BEGIN
    scrim.visible = false
    return scrim

## The speaking villager stands at full strength; otherwise the scene's own portrait listens, dimmed
## (see-through over the prologue's painting, darker in a story scene).
## With motion the portrait slides in on its first line in a scene, fades back after
## narration, and dims or brightens smoothly.
func _render_portrait(scene_portrait: int, kind: int, speaker: int) -> void:
    var villager := speaker if speaker >= 0 else scene_portrait
    var shown := villager >= 0 and kind != ContentRules.LineKind.NARRATION and kind != ContentRules.LineKind.NOTE
    var was_shown := _portrait.visible
    _portrait.visible = shown
    if not shown:
        return
    var portrait_path := "res://assets/ui/portraits/%s.png" % VillagerRules.PORTRAIT_NAMES[villager]
    if _portrait.texture == null or _portrait.texture.resource_path != portrait_path:
        _portrait.texture = load(portrait_path)
    var listening := STORY_LISTENER_TINT if _mode == Mode.STORY else DialoguePanel.DIMMED
    var strength := Color.WHITE if speaker >= 0 else listening
    if not animate:
        _portrait.modulate = strength
        return
    if was_shown and _portrait_play == _play_id:
        if _portrait.modulate != strength or is_running(&"dim"):
            restart_tween(&"dim").tween_property(_portrait, "modulate", strength, PORTRAIT_DIM_SECONDS)
        return
    kill_tween(&"dim")
    _portrait.modulate = strength
    _portrait.self_modulate.a = 0.0
    var enter := restart_tween(&"portrait").set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
    if _portrait_play != _play_id:
        _portrait_play = _play_id
        _portrait_slide = -PORTRAIT_SLIDE
        enter.tween_property(self, "_portrait_slide", 0.0, PORTRAIT_ENTER_SECONDS).set_delay(PORTRAIT_ENTER_DELAY)
        enter.tween_property(_portrait, "self_modulate:a", 1.0, PORTRAIT_ENTER_SECONDS).set_delay(PORTRAIT_ENTER_DELAY)
    else:
        enter.tween_property(_portrait, "self_modulate:a", 1.0, PORTRAIT_DIM_SECONDS)

## The latest note in this scene, so a note stays up until the scene changes.
func _render_note() -> void:
    if _note_card == null:
        return
    var note := _current_note()
    _note_card.visible = not note.is_empty()
    if not note.is_empty():
        _note_text.text = String(note["text"])

func _current_note() -> Dictionary:
    for index in range(_line_index, -1, -1):
        var line: Dictionary = _lines[index]
        if int(line["kind"]) == ContentRules.LineKind.NOTE:
            return line
    return {}

func _render_dock(line: Dictionary, kind: int, speaker: int) -> void:
    if _mode == Mode.STORY:
        _render_story_dock(line, kind, speaker)
        return
    var spoken := kind == ContentRules.LineKind.DIALOGUE or kind == ContentRules.LineKind.INNER_VOICE
    _dock.visible = spoken
    if not spoken:
        return
    if kind == ContentRules.LineKind.INNER_VOICE:
        _name_tag.set_tag(ContentRules.OPENING_SPEAKER, [UiStyle.NIGHT])
        _set_role(ContentRules.INNER_VOICE_LABEL, INNER_VOICE_INK)
    else:
        _tag_speaker(speaker)
    var text_value := String(line["text"])
    _body.text = (tr("“%s”") % tr(text_value)) if kind == ContentRules.LineKind.DIALOGUE else text_value
    if kind == ContentRules.LineKind.INNER_VOICE:
        UiStyle.text(_body, 34, INNER_VOICE_BODY, 500)
    else:
        UiStyle.text(_body, 36, UiStyle.INK, 700)

## The pink tag of whoever speaks aloud: a resident, or else Kenji.
func _tag_speaker(speaker: int) -> void:
    if speaker >= 0:
        _name_tag.set_tag(VillagerRules.display_name(speaker), UiStyle.ACCENT_GRADIENT)
        _set_role(VillagerRules.role_label(speaker), UiStyle.INK_MUTED)
    else:
        _name_tag.set_tag(ContentRules.OPENING_SPEAKER, UiStyle.ACCENT_GRADIENT)
        _set_role(ContentRules.OPENING_ROLE, UiStyle.INK_MUTED)

func _set_role(text_value: String, color: Color) -> void:
    _role.text = text_value
    _role.add_theme_color_override("font_color", color)

## The story scene's dock (HPA-957): every line plays in the white box.
## Narration has no name tag; a thought gets the violet-to-blue tag, the
## Thinking pill and violet slanted text in parentheses; a resident keeps
## the prologue's pink tag and portrait.
func _render_story_dock(line: Dictionary, kind: int, speaker: int) -> void:
    var spoken := kind != ContentRules.LineKind.NOTE
    _dock.visible = spoken
    if not spoken:
        return
    var thought := kind == ContentRules.LineKind.INNER_VOICE
    _name_row.visible = kind != ContentRules.LineKind.NARRATION
    UiStyle.set_band_colors(_band, THOUGHT_GRADIENT if thought else UiStyle.ACCENT_GRADIENT)
    if kind == ContentRules.LineKind.NARRATION:
        _body.text = String(line["text"])
        UiStyle.text(_body, 34, UiStyle.INK, 500)
        return
    if thought:
        _name_tag.set_tag(ContentRules.OPENING_SPEAKER, THOUGHT_GRADIENT)
        _set_role(tr("Thinking"), INNER_VOICE_INK)
        _body.text = tr("(%s)") % tr(String(line["text"]))
        UiStyle.text(_body, 34, INNER_VOICE_BODY, 500)
        _body.add_theme_font_override("font", UiStyle.slanted_font(500))
        return
    _tag_speaker(speaker)
    _body.text = tr("“%s”") % tr(String(line["text"]))
    UiStyle.text(_body, 36, UiStyle.INK, 700)

func _line() -> Dictionary:
    return _lines[_line_index]

func _picture(picture_name: String, picture_position: Vector2, picture_size: Vector2) -> TextureRect:
    var picture := TextureRect.new()
    picture.name = picture_name
    picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
    picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    picture.stretch_mode = TextureRect.STRETCH_SCALE
    picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    picture.custom_minimum_size = picture_size
    UiStyle.pin(picture, CORNER_TOP_LEFT, picture_position)
    add_child(picture)
    return picture
