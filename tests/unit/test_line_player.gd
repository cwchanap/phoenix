extends GutTest
## HPA-957: LinePlayer's own contract, before any owner wires it up. The lines
## are plain story-line dictionaries shaped like the prologue's.

const LINES := [
    {"kind": ContentRules.LineKind.NARRATION, "text": "The farm sleeps under a thin frost."},
    {
        "kind": ContentRules.LineKind.DIALOGUE,
        "text": "Two lines only, so the second press has somewhere to go.",
        "villager": 0,
    },
]

func before_all() -> void:
    get_window().size = UiSettings.WINDOW_SIZE

func _spawn(mode := LinePlayer.Mode.PROLOGUE) -> LinePlayer:
    var player := LinePlayer.new(mode)
    add_child_autofree(player)
    return player

## The vn card holds two nodes named "Body", so go by path like the vn tests do.
func _dock_body(player: LinePlayer) -> Label:
    return player.find_child("Content", true, false).get_node("Body") as Label

func _settle() -> void:
    await get_tree().process_frame
    await get_tree().process_frame

func _press(action: StringName) -> void:
    var press := InputEventAction.new()
    press.action = action
    press.pressed = true
    get_viewport().push_input(press)
    var release := InputEventAction.new()
    release.action = action
    release.pressed = false
    get_viewport().push_input(release)
    await get_tree().process_frame

func _echo_enter() -> void:
    var echo := InputEventKey.new()
    echo.keycode = KEY_ENTER
    echo.pressed = true
    echo.echo = true
    get_viewport().push_input(echo)
    await get_tree().process_frame

func _click(control: Control) -> void:
    var press := InputEventMouseButton.new()
    press.button_index = MOUSE_BUTTON_LEFT
    press.pressed = true
    press.position = control.get_global_rect().get_center()
    get_viewport().push_input(press)
    await get_tree().process_frame
    var release := InputEventMouseButton.new()
    release.button_index = MOUSE_BUTTON_LEFT
    release.pressed = false
    release.position = press.position
    get_viewport().push_input(release)
    await get_tree().process_frame

func test_first_enter_finishes_a_typing_line_and_the_second_advances() -> void:
    var player := _spawn()
    player.play(LINES)
    await _settle()
    var narration := player.find_child("Narration", true, false) as Label
    assert_false(player.is_line_revealed(), "the first line is still typing")
    assert_lt(narration.visible_ratio, 1.0)
    watch_signals(player)
    await _press(&"ui_accept")
    assert_true(player.is_line_revealed(), "the first Enter only finishes the line")
    assert_eq(narration.visible_ratio, 1.0)
    assert_signal_not_emitted(player, "line_shown")
    await _press(&"ui_accept")
    assert_signal_emit_count(player, "line_shown", 1, "the second Enter advances")
    assert_signal_emitted_with_parameters(player, "line_shown", [1, false])
    assert_false(player.is_line_revealed(), "the next line types out in turn")

func test_a_click_finishes_a_typing_line_and_advances_the_same_way() -> void:
    var player := _spawn()
    player.play(LINES)
    await _settle()
    watch_signals(player)
    await _click(player)
    assert_true(player.is_line_revealed(), "the first click only finishes the line")
    assert_signal_not_emitted(player, "line_shown")
    await _click(player)
    assert_signal_emit_count(player, "line_shown", 1, "the second click advances")
    assert_signal_emitted_with_parameters(player, "line_shown", [1, false])

func test_the_last_line_emits_finished_with_the_click_flag() -> void:
    var keyed := _spawn()
    keyed.play([LINES[0]])
    await _settle()
    watch_signals(keyed)
    await _press(&"ui_accept")
    assert_signal_not_emitted(keyed, "finished", "the reveal consumes the first press")
    await _press(&"ui_accept")
    assert_signal_emit_count(keyed, "finished", 1)
    assert_signal_emitted_with_parameters(keyed, "finished", [false])

    var clicked := _spawn()
    clicked.play([LINES[0]])
    await _settle()
    watch_signals(clicked)
    await _click(clicked)
    await _click(clicked)
    assert_signal_emit_count(clicked, "finished", 1)
    assert_signal_emitted_with_parameters(clicked, "finished", [true])

func test_esc_emits_skipped() -> void:
    var player := _spawn()
    player.play(LINES)
    await _settle()
    watch_signals(player)
    await _press(&"ui_cancel")
    assert_signal_emit_count(player, "skipped", 1, "Esc skips while the player is visible")

func test_advance_and_skip_methods_do_what_the_keys_do() -> void:
    var player := _spawn()
    player.play(LINES)
    await _settle()
    watch_signals(player)
    player.advance()
    assert_true(player.is_line_revealed(), "advance finishes the typing line")
    assert_signal_not_emitted(player, "line_shown")
    player.advance()
    assert_signal_emit_count(player, "line_shown", 1)
    assert_signal_emitted_with_parameters(player, "line_shown", [1, false])
    player.skip()
    assert_signal_emit_count(player, "skipped", 1)

func test_a_repeated_key_event_does_nothing() -> void:
    var player := _spawn()
    player.play(LINES)
    await _settle()
    watch_signals(player)
    await _echo_enter()
    assert_false(player.is_line_revealed(), "an echoed Enter neither finishes nor advances")
    assert_signal_not_emitted(player, "line_shown")
    assert_signal_not_emitted(player, "finished")
    assert_signal_not_emitted(player, "skipped")

func test_locked_blocks_enter_space_click_and_advance_but_not_esc_or_skip() -> void:
    var player := _spawn()
    player.play(LINES)
    await _settle()
    await _press(&"ui_accept")
    player.locked = true
    watch_signals(player)
    await _press(&"ui_accept")
    assert_eq(player.line_index(), 0, "the locked Enter leaves the line in place")
    assert_signal_not_emitted(player, "line_shown", "Enter waits out the lock")
    var space := InputEventKey.new()
    space.keycode = KEY_SPACE
    space.pressed = true
    get_viewport().push_input(space)
    await get_tree().process_frame
    var space_release := InputEventKey.new()
    space_release.keycode = KEY_SPACE
    space_release.pressed = false
    get_viewport().push_input(space_release)
    await get_tree().process_frame
    assert_eq(player.line_index(), 0, "the locked Space leaves the line in place")
    assert_signal_not_emitted(player, "line_shown", "Space waits out the lock")
    await _click(player)
    assert_eq(player.line_index(), 0, "the locked click leaves the line in place")
    assert_signal_not_emitted(player, "line_shown", "a click waits out the lock")
    assert_signal_not_emitted(player, "finished")
    player.advance()
    assert_eq(player.line_index(), 0, "the locked advance() leaves the line in place")
    assert_signal_not_emitted(player, "finished", "advance() waits out the lock")
    await _press(&"ui_cancel")
    assert_signal_emit_count(player, "skipped", 1, "Esc always works")
    player.skip()
    assert_signal_emit_count(player, "skipped", 2, "skip() always works")
    player.locked = false
    player.advance()
    assert_eq(player.line_index(), 1, "unlocking lets advance through")
    assert_signal_emit_count(player, "line_shown", 1, "unlocking lets advance through")

func test_a_hidden_player_ignores_input() -> void:
    var player := _spawn()
    player.play(LINES)
    await _settle()
    player.visible = false
    watch_signals(player)
    await _press(&"ui_accept")
    await _press(&"ui_cancel")
    await _click(player)
    assert_signal_not_emitted(player, "line_shown")
    assert_signal_not_emitted(player, "finished")
    assert_signal_not_emitted(player, "skipped")

func test_a_player_hidden_by_its_parent_ignores_input() -> void:
    var holder := Control.new()
    add_child_autofree(holder)
    var player := LinePlayer.new()
    holder.add_child(player)
    player.play(LINES)
    await _settle()
    holder.visible = false
    watch_signals(player)
    await _press(&"ui_accept")
    await _press(&"ui_cancel")
    await _click(player)
    assert_eq(player.line_index(), 0, "nothing advances under a hidden parent")
    assert_signal_not_emitted(player, "line_shown")
    assert_signal_not_emitted(player, "finished")
    assert_signal_not_emitted(player, "skipped")

func test_typing_delay_delays_only_the_first_line() -> void:
    var player := _spawn()
    player.play(LINES, -1, 1.0)
    await get_tree().create_timer(0.15).timeout
    var narration := player.find_child("Narration", true, false) as Label
    assert_eq(narration.visible_ratio, 0.0, "the first line waits out the delay")
    await get_tree().create_timer(0.4).timeout
    assert_eq(narration.visible_ratio, 0.0, "still waiting past the prologue's fixed 0.45s delay")
    await get_tree().create_timer(0.75).timeout
    assert_gt(narration.visible_ratio, 0.0, "typing starts after the requested delay")
    player.advance()
    player.advance()
    await get_tree().create_timer(0.1).timeout
    var body := _dock_body(player)
    assert_gt(body.visible_ratio, 0.0, "the second line types at once, undelayed")

func test_story_mode_builds_no_scrim_floating_narration_or_note_card() -> void:
    var story := _spawn(LinePlayer.Mode.STORY)
    story.play(LINES)
    await _settle()
    assert_null(story.find_child("Scrim", true, false), "a story scene builds no scrim")
    assert_null(story.find_child("Narration", true, false), "a story scene builds no floating narration")
    assert_null(story.find_child("NoteCard", true, false), "a story scene builds no note card")
    assert_not_null(story.find_child("Dock", true, false), "the dock is shared")
    var prologue := _spawn()
    prologue.play(LINES)
    await _settle()
    assert_not_null(prologue.find_child("Scrim", true, false))
    assert_not_null(prologue.find_child("Narration", true, false))
    assert_not_null(prologue.find_child("NoteCard", true, false))

func test_a_story_line_kenji_says_aloud_is_tagged_as_his() -> void:
    var story := _spawn(LinePlayer.Mode.STORY)
    story.play([{"kind": ContentRules.LineKind.DIALOGUE, "text": "Morning."}])
    await _settle()
    var tag := story.find_child("NameTag", true, false) as SlantTag
    assert_eq((tag.get_node("Text") as Label).text, "Kenji", "named like everyone else")
    assert_eq((story.find_child("Role", true, false) as Label).text, ContentRules.OPENING_ROLE)
    assert_false((story.find_child("Portrait", true, false) as Control).visible)

func test_a_player_does_not_process_before_it_plays() -> void:
    for mode in [LinePlayer.Mode.PROLOGUE, LinePlayer.Mode.STORY]:
        assert_false(_spawn(mode).is_processing())
