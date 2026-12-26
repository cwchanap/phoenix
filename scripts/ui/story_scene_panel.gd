class_name StoryScenePanel
extends Control
## The story scene modal (HPA-957): plays one story beat over the live game
## view through the shared LinePlayer in Mode.STORY. Session-driven like the
## morning summary — the snapshot opens and closes it, GameHud owns the
## modal state, and WorldShell turns scene_acknowledged into
## GameSession.acknowledge_scene(). The panel owns only presentation.

signal scene_acknowledged
## A line flagged `uncovers_stone` came on screen.
signal stone_uncovered

## The place-and-time tag sits where the prologue's scene tag does, but
## higher: it floats over the live world above the box.
const SCENE_TAG_POSITION := Vector2(120, 44)
## The chapter pill straddles the box's top-right corner, mirroring the
## player's name tag on the top-left.
const PILL_MARGIN := Vector2(40, -24)
const PILL_GRADIENT: Array[Color] = [Color("2b1d3a"), Color("4a2d5f")]
const DOT_SIZE := 10.0
const DOT_ACTIVE_WIDTH := 34.0
const DOT_IDLE := Color("f0d6e0")
const DOT_DONE := Color("ffb3cb")
## Screen pixels the box, and the name tag riding its top edge, cover at the
## bottom: a scene that shows the field frames it above them.
const COVERED_HEIGHT := LinePlayer.STORY_DOCK_MARGIN + LinePlayer.STORY_BOX_MIN_HEIGHT + 28.0

## Plays the LinePlayer's motion. Fixtures set it false for instant, still
## lines; turning it off mid-line settles the line at once.
var animate := true:
    set(value):
        animate = value
        if _player == null:
            return
        _player.animate = value
        if not value and visible:
            _player.stop()
            _player.reshow()

var _player: LinePlayer
var _scene_tag: SlantTag
var _chapter: Label
var _season_dot: PanelContainer
var _dots: HBoxContainer
var _counter: Label
var _next_caption: Label
# The beat now playing, so presenting it again keeps the current line.
var _presenting := &""
var _lines: Array = []
# The chapter pill's usual text, and the one an `ends_chapter` beat shows on
# its last line ("" otherwise).
var _pill_text := ""
var _ending_text := ""

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    _build_player()
    _build_chrome()
    visible = false
    visibility_changed.connect(_on_visibility_changed)

func _build_player() -> void:
    _player = LinePlayer.new(LinePlayer.Mode.STORY)
    _player.name = "LinePlayer"
    _player.animate = animate
    add_child(_player)
    _player.line_shown.connect(_on_line_shown)
    _player.finished.connect(func(_by_click: bool) -> void: _acknowledge())
    _player.skipped.connect(_acknowledge)

func _build_chrome() -> void:
    _scene_tag = SlantTag.new("", [UiStyle.TAG_BLUE], UiStyle.CARD, 22)
    _scene_tag.name = "SceneTag"
    _scene_tag.pad(24, 7)
    add_child(_scene_tag)
    UiStyle.pin(_scene_tag, CORNER_TOP_LEFT, SCENE_TAG_POSITION)

    var pill := UiStyle.gradient_surface(PILL_GRADIENT, UiStyle.PILL_RADIUS, [20, 11, 20, 11])
    pill.name = "ChapterPill"
    var pill_row := UiStyle.hbox(10)
    pill.add_child(pill_row)
    _season_dot = PanelContainer.new()
    _season_dot.name = "SeasonDot"
    _season_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _season_dot.custom_minimum_size = Vector2(DOT_SIZE, DOT_SIZE)
    _season_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    pill_row.add_child(_season_dot)
    _chapter = UiStyle.label("", 17, UiStyle.CARD, 900)
    _chapter.name = "Chapter"
    pill_row.add_child(_chapter)
    _player.dock_overlay().add_child(pill)
    UiStyle.pin(pill, CORNER_TOP_RIGHT, PILL_MARGIN)

    var footer := _player.dock_footer()
    _dots = UiStyle.hbox(8)
    _dots.name = "Dots"
    footer.add_child(_dots)
    _counter = UiStyle.label("", 17, UiStyle.INK_MUTED, 800)
    _counter.name = "Counter"
    _counter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    footer.add_child(_counter)
    var spacer := Control.new()
    spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
    spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    footer.add_child(spacer)
    var skip := UiStyle.hit_button(UiStyle.key_hint("Esc", "skip", 17))
    # Not "Skip": the prologue's skip button owns that name for the app-wide
    # find_child() paths (the MCP driver and its tests resolve it).
    skip.name = "StorySkip"
    skip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    skip.pressed.connect(_player.skip)
    footer.add_child(skip)
    var next := UiStyle.primary_action("Enter", "Next")
    next.name = "Next"
    next.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    next.pressed.connect(_player.advance)
    footer.add_child(next)
    _next_caption = next.find_child("Text", true, false) as Label

## Presents `beat`, its `lines` already those that apply, as of `day`,
## `time_minutes` and `map`. A beat with a `villager` keeps that portrait
## listening. Presenting the same beat again (a re-render, or the scene coming
## back after a summary) keeps the current line; a new beat plays from its
## first line.
func present(beat: Dictionary, day: int, time_minutes: int, map: int) -> void:
    _lines = beat["lines"]
    _scene_tag.set_tag(
        "%s · %s" % [tr(GameRules.MAP_NAMES[map]), GameRules.format_time(time_minutes)],
        [UiStyle.TAG_BLUE],
    )
    var season := CalendarRules.season_of_day(day)
    _pill_text = tr("CHAPTER %d · %s") % [
        int(beat["chapter"]),
        tr(CalendarRules.season_name(season)).to_upper(),
    ]
    _ending_text = (
        tr("END OF CHAPTER %d") % int(beat["chapter"]) if beat.get("ends_chapter", false) else ""
    )
    _season_dot.add_theme_stylebox_override(
        "panel",
        UiStyle.card(UiStyle.SEASON_COLORS[season], UiStyle.PILL_RADIUS, [0, 0, 0, 0], false),
    )
    _build_dots(_lines.size())
    var beat_id: StringName = beat["id"]
    if _presenting == beat_id:
        _player.reshow()
    else:
        _presenting = beat_id
        _player.play(_lines, int(beat.get("villager", -1)))
    # A re-render shows no new line, so the pill and button are set here too.
    _label_last_line()

func scene_tag_text() -> String:
    return (_scene_tag.get_node("Text") as Label).text

func chapter_text() -> String:
    return _chapter.text

func line_counter_text() -> String:
    return _counter.text

func dot_count() -> int:
    return _dots.get_child_count()

## The last line offers Close, and ends the chapter if its beat does.
func _label_last_line() -> void:
    var last := _player.line_index() == _lines.size() - 1
    _next_caption.text = "Close" if last else "Next"
    _chapter.text = _ending_text if last and _ending_text != "" else _pill_text

func _on_line_shown(index: int, _first: bool) -> void:
    _label_last_line()
    if (_lines[index] as Dictionary).get("uncovers_stone", false):
        stone_uncovered.emit()
    var total := _dots.get_child_count()
    _counter.text = "%d / %d" % [index + 1, total]
    for dot_index in total:
        var dot := _dots.get_child(dot_index) as PanelContainer
        var active := dot_index == index
        dot.custom_minimum_size = Vector2(DOT_ACTIVE_WIDTH if active else DOT_SIZE, DOT_SIZE)
        (dot.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = (
            UiStyle.ACCENT if active else DOT_DONE if dot_index < index else DOT_IDLE
        )

## Finishing and skipping end the same way, and the beat is over: presenting it
## again would start from its first line.
func _acknowledge() -> void:
    _player.stop()
    _presenting = &""
    scene_acknowledged.emit()

## Nothing keeps typing or breathing behind a hidden scene. The beat and its
## line stay, so a scene that made way for a summary comes back on that line.
func _on_visibility_changed() -> void:
    if not visible:
        _player.stop()

func _build_dots(count: int) -> void:
    if _dots.get_child_count() == count:
        return
    for child in _dots.get_children():
        _dots.remove_child(child)
        child.free()
    for _index in count:
        var dot := PanelContainer.new()
        dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
        dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
        dot.add_theme_stylebox_override(
            "panel", UiStyle.card(DOT_IDLE, UiStyle.PILL_RADIUS, [0, 0, 0, 0], false)
        )
        _dots.add_child(dot)
