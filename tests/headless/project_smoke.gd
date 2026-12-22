extends SceneTree

func _fail(message: String) -> void:
    push_error(message)
    quit(1)

func _init() -> void:
    var version := Engine.get_version_info()
    if version["major"] != 4 or version["minor"] != 7 or version["patch"] != 2:
        _fail("Phoenix requires Godot 4.7.2")
        return
    if ProjectSettings.get_setting("application/run/main_scene") != "res://scenes/app/app.tscn":
        _fail("main scene must be the HPA-598 app root")
        return
    if ProjectSettings.get_setting("display/window/size/viewport_width") != 1920:
        _fail("viewport width must be 1920")
        return
    if ProjectSettings.get_setting("display/window/size/viewport_height") != 1080:
        _fail("viewport height must be 1080")
        return
    if ProjectSettings.get_setting("display/window/stretch/mode") != "canvas_items":
        _fail("stretch mode must be canvas_items")
        return
    if ProjectSettings.get_setting("display/window/stretch/aspect") != "keep":
        _fail("stretch aspect must be keep")
        return
    if ProjectSettings.get_setting("display/window/stretch/scale_mode") != "fractional":
        _fail("stretch scale mode must be fractional")
        return
    if ProjectSettings.get_setting("rendering/2d/snap/snap_2d_transforms_to_pixel") != true:
        _fail("2D transforms must snap to pixels")
        return
    if ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter") != 0:
        _fail("default CanvasItem texture filter must be nearest")
        return
    for path in [
        "res://assets/ui/icons/hoe.png",
        "res://assets/ui/crops/turnip.png",
        "res://assets/ui/portraits/mira.png",
        "res://assets/ui/logo/phoenix.png",
        "res://assets/ui/fonts/m-plus-1-variable.ttf",
    ]:
        if not ResourceLoader.exists(path):
            _fail("missing required resource: %s" % path)
            return
    for path in [
        "res://assets/audio/river-ambience.wav",
        "res://assets/audio/rain-ambience.wav",
    ]:
        if not ResourceLoader.exists(path):
            _fail("missing ambience resource: %s" % path)
            return
        var loaded: Resource = ResourceLoader.load(path)
        if not loaded is AudioStreamWAV:
            _fail("ambience resource is not an AudioStreamWAV: %s" % path)
            return
        var stream: AudioStreamWAV = loaded
        if stream.mix_rate != 22050:
            _fail("ambience mix_rate must be 22050: %s" % path)
            return
        if stream.stereo:
            _fail("ambience must be mono: %s" % path)
            return
        if stream.loop_mode != AudioStreamWAV.LOOP_FORWARD:
            _fail("ambience loop_mode must be LOOP_FORWARD: %s" % path)
            return
        if stream.loop_begin != 0:
            _fail("ambience loop_begin must be 0: %s" % path)
            return
        var clip_end := roundi(stream.get_length() * stream.mix_rate)
        if stream.loop_end != clip_end:
            _fail("ambience loop_end must cover the full clip: %s" % path)
            return
        if not is_equal_approx(stream.get_length(), 5.0):
            _fail("ambience duration must be exactly 5.0 seconds: %s" % path)
            return
    var ping := load("res://assets/audio/message-ping.wav") as AudioStreamWAV
    if ping == null or ping.loop_mode != AudioStreamWAV.LOOP_DISABLED:
        _fail("story message ping must play once")
        return
    if not ping.stereo or ping.mix_rate != 44100:
        _fail("story message ping must be stereo 44100 Hz")
        return
    if roundi(ping.get_length() * ping.mix_rate) != 35280:
        _fail("story message ping must be exactly 35280 frames")
        return
    var story_loops := {
        "res://assets/audio/story-wind.wav": 441000,
        "res://assets/audio/music-mystery.wav": 1323000,
    }
    for path: String in story_loops:
        var stream := load(path) as AudioStreamWAV
        if stream == null or not stream.stereo or stream.mix_rate != 44100:
            _fail("expected a stereo 44100 Hz story loop: %s" % path)
            return
        if (
            stream.loop_mode != AudioStreamWAV.LOOP_FORWARD
            or stream.loop_begin != 0
            or stream.loop_end != story_loops[path]
            or stream.loop_end != roundi(stream.get_length() * stream.mix_rate)
        ):
            _fail("expected a full-length forward loop: %s" % path)
            return
    quit(0)
