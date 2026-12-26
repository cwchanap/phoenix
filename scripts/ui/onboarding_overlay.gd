class_name OnboardingOverlay
extends Control

signal intro_acknowledged
signal blocking_state_changed

const TUTORIAL_ICON := preload("res://assets/ui/icons/tutorial.png")
const SCENE_TAG_POSITION := Vector2(120, 128)
const BAR_HEIGHT := 90.0
const BAR_INSET := 120
const DOT_IDLE := Color(1.0, 1.0, 1.0, 0.45)
const DOT_SIZE := 10.0
const DOT_ACTIVE_WIDTH := 34.0
# HPA-1250 UI motion timings, in seconds unless noted.
const FADE_OUT_SECONDS := 0.45
const FADE_IN_SECONDS := 0.7
const TAG_SLIDE := 40.0
const TAG_DELAY := 0.2
const TAG_SECONDS := 0.45
const HINT_BOB := 3.0

## Plays the HPA-1250 motion. Fixtures set it false for instant, still pages;
## turning it off mid-prologue settles the current page at once.
var animate := true:
    set(value):
        animate = value
        if _opening_panel != null:
            _opening_panel.animate = value
        if not value and _opening_panel != null and _opening_panel.visible:
            _stop_motion()
            _show_page()
var _dismissed: Array[StringName] = []
var _stage: PrologueStage
var _opening_panel: LinePlayer
var _header: Control
var _scene_tag: SlantTag
var _progress_dots: HBoxContainer
var _skip: Button
var _continue: Button
var _accept: Button
var _accept_glow: StyleBoxFlat
var _fade: ColorRect
var _tutorial_card: Control
var _tutorial_title: Label
var _tutorial_body: Label
var _last_snapshot: Dictionary = {}
var _current_prompt_id: StringName = &""
var _tutorial_cards_enabled := true
var _suppressed := false
var _scene_index := 0
# The scene whose entrance last played, so a re-render never restarts it.
var _shown_scene := -1
var _motion_time := 0.0

func _ready() -> void:
    _build_opening()
    _build_tutorial_card()
    _stage.visible = false
    _opening_panel.visible = false
    _tutorial_card.visible = false
    set_process(false)

func _notification(what: int) -> void:
    if what == NOTIFICATION_TRANSLATION_CHANGED and _opening_panel != null and _opening_panel.visible:
        _show_page()

func _build_opening() -> void:
    _stage = PrologueStage.new()
    add_child(_stage)

    # The panel itself is the shared line player (HPA-957): it builds the dock,
    # portrait, narration, note and their motion. The overlay appends its own
    # chrome after — bars, header, fade — and never reorders the player's nodes.
    _opening_panel = LinePlayer.new(LinePlayer.Mode.PROLOGUE)
    _opening_panel.name = "OpeningPanel"
    _opening_panel.animate = animate
    add_child(_opening_panel)
    _opening_panel.line_shown.connect(_on_line_shown)
    _opening_panel.finished.connect(_on_player_finished)
    _opening_panel.skipped.connect(_acknowledge)

    var top_bar := ColorRect.new()
    top_bar.name = "LetterboxTop"
    top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
    top_bar.anchor_right = 1.0
    top_bar.offset_bottom = BAR_HEIGHT
    top_bar.color = Color.BLACK
    _opening_panel.add_child(top_bar)
    var top_row := _bar_row(top_bar)
    var prologue := UiStyle.label("Prologue", 16, Color(1.0, 1.0, 1.0, 0.62), 800)
    prologue.name = "Prologue"
    prologue.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    top_row.add_child(prologue)
    top_row.add_child(_spacer())
    _skip = UiStyle.hit_button(UiStyle.key_hint("Esc", "Skip intro", 17, UiStyle.CARD))
    _skip.name = "Skip"
    _skip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    _skip.pressed.connect(_opening_panel.skip)
    top_row.add_child(_skip)

    var bottom_bar := ColorRect.new()
    bottom_bar.name = "LetterboxBottom"
    bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
    bottom_bar.anchor_top = 1.0
    bottom_bar.anchor_right = 1.0
    bottom_bar.anchor_bottom = 1.0
    bottom_bar.offset_top = -BAR_HEIGHT
    bottom_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
    bottom_bar.color = Color.BLACK
    _opening_panel.add_child(bottom_bar)
    var bottom_row := _bar_row(bottom_bar)
    bottom_row.add_child(_spacer())
    _continue = UiStyle.hit_button(UiStyle.key_hint("Enter", "Continue", 17, UiStyle.CARD))
    _continue.name = "Continue"
    _continue.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    _continue.pressed.connect(_opening_panel.advance)
    bottom_row.add_child(_continue)

    _header = UiStyle.vbox(14)
    _header.name = "Header"
    _opening_panel.add_child(_header)
    UiStyle.pin(_header, CORNER_TOP_LEFT, SCENE_TAG_POSITION)
    _scene_tag = SlantTag.new("", [UiStyle.TAG_BLUE], UiStyle.CARD, 22)
    _scene_tag.name = "SceneTag"
    _scene_tag.pad(24, 7)
    _header.add_child(_scene_tag)
    _progress_dots = UiStyle.hbox(8)
    _progress_dots.name = "ProgressDots"
    _header.add_child(_progress_dots)
    for _index in ContentRules.PROLOGUE_SCENES.size():
        var dot := PanelContainer.new()
        dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
        dot.add_theme_stylebox_override(
            "panel", UiStyle.card(DOT_IDLE, UiStyle.PILL_RADIUS, [0, 0, 0, 0], false)
        )
        _progress_dots.add_child(dot)

    # Begin Day 1 rides the player's dock footer mount, where the story scene
    # later puts its own controls.
    var footer := _opening_panel.dock_footer()
    footer.add_child(_spacer())
    _accept = UiStyle.primary_action("Enter", "BEGIN DAY 1")
    _accept.name = "Accept"
    _accept.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    _accept.pressed.connect(_opening_panel.advance)
    footer.add_child(_accept)
    # A glow drawn under the pill; its shadow pulses while Begin Day 1 waits.
    var glow := Panel.new()
    glow.name = "Glow"
    glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
    glow.set_anchors_preset(Control.PRESET_FULL_RECT)
    _accept_glow = UiStyle.card(UiStyle.ACTION_EDGE, UiStyle.PILL_RADIUS, [0, 0, 0, 0], false)
    _accept_glow.shadow_color = Color(UiStyle.ACTION_EDGE, 0.0)
    _accept_glow.shadow_offset = Vector2(0, 8)
    glow.add_theme_stylebox_override("panel", _accept_glow)
    _accept.add_child(glow)
    _accept.move_child(glow, 0)

    # Scenes fade through black over everything, bars included; it never takes clicks.
    _fade = ColorRect.new()
    _fade.name = "Fade"
    _fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _fade.set_anchors_preset(Control.PRESET_FULL_RECT)
    _fade.color = Color.BLACK
    _fade.modulate.a = 0.0
    _opening_panel.add_child(_fade)

## The tutorial card as a phone-style notification at the top right (HPA-681).
func _build_tutorial_card() -> void:
    var card := PanelContainer.new()
    card.name = "TutorialCard"
    card.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var box := UiStyle.card(UiStyle.HUD_CARD, 22, [16, 14, 16, 14])
    box.shadow_size = 17
    box.shadow_offset = Vector2(0, 14)
    box.shadow_color = Color(UiStyle.SHADOW, 0.28)
    card.add_theme_stylebox_override("panel", box)
    card.custom_minimum_size = Vector2(480, 0)
    UiStyle.pin(card, CORNER_TOP_RIGHT, Vector2(HudChrome.MARGIN, 200))
    add_child(card)
    var row := UiStyle.hbox(12)
    card.add_child(row)
    var app := UiStyle.gradient_surface([UiStyle.ACCENT, UiStyle.ACCENT], 14)
    app.name = "App"
    app.custom_minimum_size = Vector2(52, 52)
    app.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
    var app_icon := UiStyle.icon(TUTORIAL_ICON)
    app_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    app_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    app.add_child(app_icon)
    row.add_child(app)
    var text := UiStyle.vbox(2)
    text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(text)
    _tutorial_title = UiStyle.label("", 20, UiStyle.INK, 700)
    _tutorial_title.name = "Title"
    text.add_child(_tutorial_title)
    _tutorial_body = UiStyle.label("", 17, UiStyle.INK_MUTED, 500)
    _tutorial_body.name = "Body"
    _tutorial_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    text.add_child(_tutorial_body)
    # The whole "[Tab] dismiss" row is the click target.
    var dismiss := Button.new()
    dismiss.name = "Dismiss"
    dismiss.flat = true
    dismiss.focus_mode = Control.FOCUS_NONE
    dismiss.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
    for state in ["normal", "hover", "pressed", "focus"]:
        dismiss.add_theme_stylebox_override(state, StyleBoxEmpty.new())
    text.add_child(dismiss)
    var hint := UiStyle.hbox(8)
    hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hint.add_child(UiStyle.keycap("Tab", true))
    var hint_label := UiStyle.label("dismiss", 14, UiStyle.INK_MUTED, 800)
    hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    hint.add_child(hint_label)
    dismiss.add_child(hint)
    hint.reset_size()
    hint.position = Vector2(0, 8)
    var dismiss_ref: WeakRef = weakref(dismiss)
    var hint_ref: WeakRef = weakref(hint)
    var sync_hitbox := func() -> void:
        var button := dismiss_ref.get_ref() as Button
        var hint_row := hint_ref.get_ref() as Control
        if button == null or hint_row == null:
            return
        button.custom_minimum_size = hint_row.get_combined_minimum_size() + Vector2(0, 8)
    hint.minimum_size_changed.connect(sync_hitbox)
    sync_hitbox.call()
    sync_hitbox.call_deferred()
    dismiss.pressed.connect(_dismiss_current_prompt)
    _tutorial_card = card
    _tutorial_card.visible = false

## Moves the tip card into GameHud's shared Notices column.
func mount_tutorial_card(parent: Control) -> void:
    if _tutorial_card.get_parent() != null:
        _tutorial_card.get_parent().remove_child(_tutorial_card)
    _tutorial_card.anchor_left = 0.0
    _tutorial_card.anchor_right = 0.0
    _tutorial_card.anchor_top = 0.0
    _tutorial_card.anchor_bottom = 0.0
    _tutorial_card.offset_left = 0.0
    _tutorial_card.offset_right = 0.0
    _tutorial_card.offset_top = 0.0
    _tutorial_card.offset_bottom = 0.0
    _tutorial_card.grow_horizontal = Control.GROW_DIRECTION_END
    _tutorial_card.grow_vertical = Control.GROW_DIRECTION_END
    _tutorial_card.custom_minimum_size = Vector2(480, 0)
    _tutorial_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    parent.add_child(_tutorial_card)

func render(snapshot: Dictionary) -> void:
    _last_snapshot = snapshot.duplicate(true)
    var was_blocking := _opening_panel.visible
    _opening_panel.visible = not bool(snapshot["intro_acknowledged"])
    _stage.visible = _opening_panel.visible
    if _opening_panel.visible:
        _show_page()
    else:
        _stop_motion()
        _stage.clear()
        _opening_panel.clear_portrait()
    _refresh_tutorial_card()
    if was_blocking != _opening_panel.visible:
        blocking_state_changed.emit()

func is_opening_visible() -> bool:
    return _opening_panel.visible

## Total authored prologue pages across all scenes.
func page_count() -> int:
    var total := 0
    for scene in ContentRules.PROLOGUE_SCENES:
        total += (scene["lines"] as Array).size()
    return total

func current_page() -> Dictionary:
    var before := 0
    for index in _scene_index:
        before += (ContentRules.PROLOGUE_SCENES[index]["lines"] as Array).size()
    var line := _line()
    return {
        "scene": _scene_index,
        "line": _opening_panel.line_index(),
        "kind": int(line["kind"]),
        "text": String(line["text"]),
        "page_number": before + _opening_panel.line_index() + 1,
    }

## Runs before GUI focus traversal so a visible tip takes Tab for itself.
func _input(event: InputEvent) -> void:
    if (
        not _tutorial_card.is_visible_in_tree()
        or not _tutorial_cards_enabled
        or _opening_panel.visible
        or _current_prompt_id == &""
    ):
        return
    if not event.is_action_pressed(&"dismiss_tutorial", false, true):
        return
    get_viewport().set_input_as_handled()
    _dismiss_current_prompt()

## Enter and Begin Day 1 share the player's one rule — the last line finishes
## typing before Day 1 begins — and the overlay only answers its reports.
func _on_line_shown(index: int, first: bool) -> void:
    var scene := _scene()
    var lines := _lines()
    if first:
        _stage.animate = animate
        _stage.show_scene(scene)
        # A scene rebuilt in place (motion turned off mid-scene) keeps the
        # beats of the lines already passed, so lit windows stay lit.
        _stage.animate = false
        for earlier in index:
            _stage.show_line(lines[earlier])
        _stage.animate = animate
        _scene_tag.set_tag(String(scene["tag"]), [UiStyle.TAG_BLUE])
        _render_dots()
        _play_scene_entrance()
    _stage.show_line(lines[index])
    _update_page_buttons()
    set_process(animate)

## Past a scene's last line: a click on the last page does nothing (only
## Enter, Space or the button begins Day 1), the final line begins Day 1,
## otherwise the next scene fades through black and input waits out the fade.
func _on_player_finished(by_click: bool) -> void:
    if by_click and _is_last_scene():
        return
    if _is_last_scene():
        _acknowledge()
        return
    if not animate:
        _enter_next_scene()
        return
    _opening_panel.locked = true
    var fade := _opening_panel.restart_tween(&"scene")
    fade.tween_property(_fade, "modulate:a", 1.0, FADE_OUT_SECONDS)
    fade.tween_callback(_enter_next_scene)

func _acknowledge() -> void:
    intro_acknowledged.emit()

func _enter_next_scene() -> void:
    _opening_panel.locked = false
    _scene_index += 1
    _show_page()

## Hands the current scene to the player; the overlay answers line_shown.
func _show_page() -> void:
    if _shown_scene != _scene_index:
        _shown_scene = _scene_index
        var scene := _scene()
        _opening_panel.play(
            scene["lines"],
            int(scene["portrait"]),
            LinePlayer.TYPING_DELAY_SECONDS if animate else 0.0,
        )
    else:
        _opening_panel.reshow()

## True while the screen fades out to the next scene.
func is_changing_scene() -> bool:
    return _opening_panel.is_running(&"scene")

## True once the current line is fully on screen (typed out, or its note dropped).
func is_line_revealed() -> bool:
    return _opening_panel.is_line_revealed()

func _is_last_scene() -> bool:
    return _scene_index == ContentRules.PROLOGUE_SCENES.size() - 1

func _is_last_page() -> bool:
    return _is_last_scene() and _opening_panel.line_index() == _lines().size() - 1

## Fades up from black and slides the scene tag in.
func _play_scene_entrance() -> void:
    _header.position.x = SCENE_TAG_POSITION.x
    _header.modulate.a = 1.0
    if not animate:
        _opening_panel.kill_tween(&"scene")
        _fade.modulate.a = 0.0
        return
    var fade := _opening_panel.restart_tween(&"scene_in")
    _fade.modulate.a = 1.0
    fade.tween_property(_fade, "modulate:a", 0.0, FADE_IN_SECONDS).set_trans(Tween.TRANS_SINE)
    _header.position.x = SCENE_TAG_POSITION.x - TAG_SLIDE
    _header.modulate.a = 0.0
    var tag := _opening_panel.restart_tween(&"tag").set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
    tag.tween_property(_header, "position:x", SCENE_TAG_POSITION.x, TAG_SECONDS).set_delay(TAG_DELAY)
    tag.tween_property(_header, "modulate:a", 1.0, TAG_SECONDS).set_delay(TAG_DELAY)

## The Continue hint bobs once the line is shown and Begin Day 1 pulses; the
## player's own _process breathes the portrait.
func _process(delta: float) -> void:
    _motion_time += delta
    var t := _motion_time
    var shown := 1.0 if is_line_revealed() and not is_changing_scene() else 0.0
    _continue.modulate.a = move_toward(_continue.modulate.a, shown, delta * 6.0)
    var hint := _continue.get_child(0) as Control
    hint.position.y = sin(t * 4.0) * HINT_BOB * shown
    _accept.modulate.a = move_toward(_accept.modulate.a, shown, delta * 6.0)
    var pulse := 0.5 + 0.5 * sin(t * 3.2)
    _accept_glow.shadow_size = int(8.0 + 16.0 * pulse)
    _accept_glow.shadow_color = Color(UiStyle.ACTION_EDGE, 0.3 + 0.3 * pulse)

## Stops every tween and puts the animated UI back at rest; the prologue is closing.
func _stop_motion() -> void:
    _opening_panel.stop()
    set_process(false)
    _fade.modulate.a = 0.0
    _header.position.x = SCENE_TAG_POSITION.x
    _header.modulate.a = 1.0
    _continue.modulate.a = 1.0
    _accept.modulate.a = 1.0

func _render_dots() -> void:
    for index in _progress_dots.get_child_count():
        var dot := _progress_dots.get_child(index) as PanelContainer
        var active := index == _scene_index
        dot.custom_minimum_size = Vector2(DOT_ACTIVE_WIDTH if active else DOT_SIZE, DOT_SIZE)
        var fill := UiStyle.ACCENT if active else (Color.WHITE if index < _scene_index else DOT_IDLE)
        (dot.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = fill

func _update_page_buttons() -> void:
    var last := _is_last_page()
    _continue.visible = not last
    _accept.visible = last

func _scene() -> Dictionary:
    return ContentRules.PROLOGUE_SCENES[_scene_index]

func _lines() -> Array:
    return _scene()["lines"]

func _line() -> Dictionary:
    return _lines()[_opening_panel.line_index()]

func _spacer() -> Control:
    var spacer := Control.new()
    spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
    spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    return spacer

## A full-height row inset by the mockup's side margins; only its buttons take clicks.
func _bar_row(bar: ColorRect) -> HBoxContainer:
    var inset := MarginContainer.new()
    inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
    inset.set_anchors_preset(Control.PRESET_FULL_RECT)
    inset.add_theme_constant_override("margin_left", BAR_INSET)
    inset.add_theme_constant_override("margin_right", BAR_INSET)
    bar.add_child(inset)
    var row := UiStyle.hbox(0)
    inset.add_child(row)
    return row

func set_tutorial_cards_enabled(enabled: bool) -> void:
    _tutorial_cards_enabled = enabled
    _refresh_tutorial_card()

## The modal owner suppresses tips behind full-screen/transactional surfaces;
## clearing it recomputes the eligible prompt from the last rendered snapshot.
func set_suppressed(suppressed: bool) -> void:
    if _suppressed == suppressed:
        return
    _suppressed = suppressed
    _refresh_tutorial_card()

func _refresh_tutorial_card() -> void:
    if (
        _suppressed
        or not _tutorial_cards_enabled
        or _opening_panel.visible
        or _last_snapshot.is_empty()
    ):
        _current_prompt_id = &""
        _tutorial_card.visible = false
        return
    _render_tutorial(ContentRules.next_tutorial_prompt(_last_snapshot, _dismissed))

func _render_tutorial(prompt: Dictionary) -> void:
    _current_prompt_id = prompt.get("id", &"")
    if prompt.is_empty():
        _tutorial_card.visible = false
        return
    _tutorial_title.text = String(prompt["title"])
    _tutorial_body.text = String(prompt["body"])
    _tutorial_card.visible = true

## One dismissal path for the row and the action, keyed by the shown prompt.
func _dismiss_current_prompt() -> void:
    if _current_prompt_id != &"":
        _dismissed.append(_current_prompt_id)
    _refresh_tutorial_card()
