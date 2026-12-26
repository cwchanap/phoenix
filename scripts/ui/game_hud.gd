class_name GameHud
extends CanvasLayer

signal pick_slot_requested(index: int)
signal assign_slot_requested(seed_id: StringName, index: int)
signal buy_requested(kind: int, quantity: int)
signal tool_requested(item_id: StringName)
signal order_requested(item_id: StringName, quantity: int)
signal ship_requested(item_id: StringName, quantity: int)
signal craft_requested(recipe_id: StringName, quantity: int)
signal store_requested(item_id: StringName, quantity: int)
signal take_requested(item_id: StringName, quantity: int)
signal sleep_requested
signal market_confirmed
signal travel_requested(destination: int)
signal gift_requested(villager_id: int, crop_kind: int)
signal decorate_requested
signal decorate_cursor_changed(item_id: StringName, cell: Vector2i, flipped: bool)
signal decorate_place_requested(item_id: StringName, cell: Vector2i, flipped: bool)
signal decorate_pick_up_requested(cell: Vector2i)
signal decorate_closed
signal morning_summary_acknowledged
signal month_report_acknowledged
signal scene_acknowledged
signal stone_uncovered
signal messages_read_requested
signal intro_acknowledged
signal modal_state_changed

const SUNNY_TINT := Color(1.0, 0.96, 0.86, 0.03)
const RAINY_TINT := Color(0.38, 0.52, 0.72, 0.12)
## A light wash over the world per CalendarRules.Season (HPA-1272), under
## the weather tint: blossom spring, golden summer, amber autumn, cold winter.
const SEASON_TINTS: Array[Color] = [
    Color(1.0, 0.78, 0.88, 0.07),
    Color(1.0, 0.9, 0.5, 0.06),
    Color(1.0, 0.6, 0.28, 0.1),
    Color(0.72, 0.84, 1.0, 0.14),
]

const FARMING_PREVIEW_VERBS := {
    GameRules.FarmingAction.HOE: "Till soil",
    GameRules.FarmingAction.SEEDS: "Plant",
    GameRules.FarmingAction.WATERING_CAN: "Water",
    GameRules.FarmingAction.HANDS: "Harvest",
}
const ACTION_SFX := preload("res://assets/audio/action.wav")
const FARM_HOE_SFX := preload("res://assets/audio/farm-hoe.wav")
const FARM_PLANT_SFX := preload("res://assets/audio/farm-plant.wav")
const FARM_WATER_SFX := preload("res://assets/audio/farm-water.wav")
const FARM_HARVEST_SFX := preload("res://assets/audio/farm-harvest.wav")
const COMMERCE_SFX := preload("res://assets/audio/commerce.wav")
const GATHER_CHOP_SFX := preload("res://assets/audio/gather-chop.wav")
const GATHER_PICKAXE_SFX := preload("res://assets/audio/gather-pickaxe.wav")
const GATHER_BAMBOO_SFX := preload("res://assets/audio/gather-bamboo.wav")
const GATHER_REED_SFX := preload("res://assets/audio/gather-reed.wav")
const GATHER_CLAY_SFX := preload("res://assets/audio/gather-clay.wav")
## Every hills spot kind answers one gathering hit with its own sound.
const GATHER_SFX := {
    GatherRules.SpotKind.CEDAR: GATHER_CHOP_SFX,
    GatherRules.SpotKind.BOULDER: GATHER_PICKAXE_SFX,
    GatherRules.SpotKind.ORE_VEIN: GATHER_PICKAXE_SFX,
    GatherRules.SpotKind.BAMBOO: GATHER_BAMBOO_SFX,
    GatherRules.SpotKind.REED_BED: GATHER_REED_SFX,
    GatherRules.SpotKind.CLAY_BANK: GATHER_CLAY_SFX,
}
const CRAFT_DONE_SFX := preload("res://assets/audio/craft-done.wav")
const FURNITURE_PLACE_SFX := preload("res://assets/audio/furniture-place.wav")
const FURNITURE_PICKUP_SFX := preload("res://assets/audio/furniture-pickup.wav")
const WAREHOUSE_SEND_SFX := preload("res://assets/audio/warehouse-send.wav")
const BAG_FULL_SFX := preload("res://assets/audio/bag-full.wav")
const DOOR_SFX := preload("res://assets/audio/door.wav")
## The jingle for a season's first morning, under the summary's Season card.
const SEASON_CHANGE_SFX := preload("res://assets/audio/season-change.wav")
## The chime of a chat's arrival banner.
const MESSAGE_PING_SFX := preload("res://assets/audio/message-ping.wav")
const ACTION_ICONS: Array[Texture2D] = [
    preload("res://assets/ui/icons/hoe.png"),
    preload("res://assets/ui/icons/seeds.png"),
    preload("res://assets/ui/icons/watering-can.png"),
    preload("res://assets/ui/icons/hands.png"),
    preload("res://assets/ui/icons/axe.png"),
    preload("res://assets/ui/icons/pickaxe.png"),
    preload("res://assets/ui/icons/axe.png"),
    preload("res://assets/ui/icons/hoe.png"),
]
const WARNING_ICON := preload("res://assets/ui/icons/warning.png")
const TOAST_SECONDS := 2.5
const SOCIAL_SFX := preload("res://assets/audio/social.wav")
const CONFIRM_SFX := preload("res://assets/audio/confirm.wav")
const CANCEL_SFX := preload("res://assets/audio/cancel.wav")
const DAY_TRANSITION_SFX := preload("res://assets/audio/day-transition.wav")
const FINALE_SFX := preload("res://assets/audio/finale.wav")
const MUSIC_FARM_DAY := preload("res://assets/audio/music-farm-day.wav")
const MUSIC_FARM_NIGHT := preload("res://assets/audio/music-farm-night.wav")
const MUSIC_TOWN := preload("res://assets/audio/music-town.wav")
const MUSIC_HILLS := preload("res://assets/audio/music-hills.wav")
const MUSIC_HOUSE := preload("res://assets/audio/music-house.wav")
const MUSIC_MYSTERY := preload("res://assets/audio/music-mystery.wav")
const MUSIC_PROLOGUE := preload("res://assets/audio/music-prologue.wav")
const MUSIC_SILENT_DB := -80.0
## The prologue loop fades in under the opening, then hands over to the
## in-game loop over this long once Day 1 begins (Esc or Begin Day 1).
const PROLOGUE_MUSIC_FADE_IN_SECONDS := 2.0
const PROLOGUE_MUSIC_FADE_OUT_SECONDS := 2.5
## The farm switches to its night loop from 18:00 until the next morning.
const NIGHT_MUSIC_START_MINUTES := 18 * 60
const RIVER_AMBIENCE := preload("res://assets/audio/river-ambience.wav")
const RAIN_AMBIENCE := preload("res://assets/audio/rain-ambience.wav")
const STORY_WIND := preload("res://assets/audio/story-wind.wav")
const AMBIENCE_HEADROOM_DB := -12.0
const ONBOARDING_SCENE := preload("res://scenes/ui/onboarding_overlay.tscn")
const SHOP_SCENE := preload("res://scenes/ui/shop_panel.tscn")
const SHIPPING_SCENE := preload("res://scenes/ui/shipping_panel.tscn")
const BAG_SCENE := preload("res://scenes/ui/bag_panel.tscn")
const ALMANAC_SCENE := preload("res://scenes/ui/almanac_panel.tscn")
const CALENDAR_SCENE := preload("res://scenes/ui/calendar_panel.tscn")
const KUMO_MART_SCENE := preload("res://scenes/ui/kumo_mart_panel.tscn")
const MESSAGES_SCENE := preload("res://scenes/ui/messages_panel.tscn")
const DIALOGUE_SCENE := preload("res://scenes/ui/dialogue_panel.tscn")
const MORNING_SUMMARY_SCENE := preload("res://scenes/ui/morning_summary_panel.tscn")
const MONTH_REPORT_SCENE := preload("res://scenes/ui/month_report_panel.tscn")
const STORY_SCENE_PANEL_SCENE := preload("res://scenes/ui/story_scene_panel.tscn")
const SLEEP_SCENE := preload("res://scenes/ui/sleep_panel.tscn")
const MARKET_CONFIRM_SCENE := preload("res://scenes/ui/market_confirm_panel.tscn")
const PAUSE_SCENE := preload("res://scenes/ui/pause_panel.tscn")
const SETTINGS_SCENE := preload("res://scenes/ui/settings_panel.tscn")
const TRAVEL_OVERLAY_SCENE := preload("res://scenes/ui/travel_overlay.tscn")
const TRUCK_SCENE := preload("res://scenes/ui/truck_panel.tscn")
const WORKBENCH_SCENE := preload("res://scenes/ui/workbench_panel.tscn")
const DECORATE_SCENE := preload("res://scenes/ui/decorate_panel.tscn")
## Where the refusal toast sits above the screen's foot; decorate mode lifts
## it clear of the furniture tray and key hints, plus a small gap.
const TOAST_BOTTOM := 150.0
const TOAST_BOTTOM_DECORATING := DecoratePanel.COVERED_HEIGHT + 18.0

var _root: Control
var _weather_tint: ColorRect
var _season_tint: ColorRect
var _night_tint: ColorRect
var _chrome: HudChrome
var _seed_slot_row: SeedSlotRow
var _notices: VBoxContainer
var _toast: Control
var _toast_label: Label
var _toast_timer: Timer
var _shop_panel: ShopPanel
var _shipping_panel: ShippingPanel
var _bag_panel: BagPanel
var _almanac_panel: AlmanacPanel
var _calendar_panel: CalendarPanel
var _kumo_panel: KumoMartPanel
var _messages_panel: MessagesPanel
var _sleep_panel: SleepPanel
var _market_panel: MarketConfirmPanel
var _truck_panel: TruckPanel
var _workbench_panel: WorkbenchPanel
var _decorate_panel: DecoratePanel
var _dialogue_panel: DialoguePanel
var _onboarding_overlay: OnboardingOverlay
var _morning_summary_panel: MorningSummaryPanel
var _month_report_panel: MonthReportPanel
var _story_scene_panel: StoryScenePanel
var _pause_panel: PausePanel
var _settings_panel: SettingsPanel
var _travel_overlay: TravelOverlay
var _sfx_player: AudioStreamPlayer
## The season jingle has its own player, so the day-start sound that follows
## a quick summary dismissal on the shared SfxPlayer never cuts it short.
var _jingle_player: AudioStreamPlayer
## So does the message ping: the door Kenji walks in by sounds on SfxPlayer in
## the same moment.
var _ping_player: AudioStreamPlayer
var _music_player: AudioStreamPlayer
var _prologue_music_player: AudioStreamPlayer
var _music_fade: Tween
var _prologue_ending := false
## The Music-setting level both players were last settled at. NAN until the first
## apply, so only a real Music change settles a fade in flight.
var _music_level_db := NAN
var _river_ambience_player: AudioStreamPlayer
var _rain_ambience_player: AudioStreamPlayer
var _wind_player: AudioStreamPlayer
var _settings: UiSettings
var _last_snapshot: Dictionary = {}
var _primary_modals: Array[Control] = []
## Ordinary phone menus that keep the contextual tip visible; every other
## visible primary modal masks tips by default.
var _tip_visible_modals: Array[Control] = []
var _esc_close_order: Array[Dictionary] = []

func _ready() -> void:
    _root = $HudRoot as Control
    _weather_tint = $HudRoot/WeatherTint as ColorRect
    _season_tint = $HudRoot/SeasonTint as ColorRect
    _night_tint = $HudRoot/NightTint as ColorRect
    _chrome = HudChrome.new()
    _root.add_child(_chrome)
    _chrome.app_requested.connect(_toggle_app)
    _build_modals()
    _build_toast()
    _primary_modals = [
        _shop_panel,
        _shipping_panel,
        _bag_panel,
        _almanac_panel,
        _calendar_panel,
        _kumo_panel,
        _messages_panel,
        _sleep_panel,
        _market_panel,
        _truck_panel,
        _workbench_panel,
        _decorate_panel,
        _dialogue_panel,
        _morning_summary_panel,
        _month_report_panel,
        _story_scene_panel,
        _travel_overlay,
        _settings_panel,
        _pause_panel,
    ]
    # The one tip allow-list: ordinary phone menus keep the notification up.
    _tip_visible_modals = [
        _pause_panel,
        _settings_panel,
        _bag_panel,
        _almanac_panel,
        _calendar_panel,
        _kumo_panel,
        _messages_panel,
    ]
    _esc_close_order = [
        {"control": _dialogue_panel, "close": close_dialogue},
        {"control": _shop_panel, "close": close_shop},
        {"control": _shipping_panel, "close": close_shipping},
        {"control": _bag_panel, "close": close_bag},
        {"control": _almanac_panel, "close": close_almanac},
        {"control": _calendar_panel, "close": close_calendar},
        {"control": _kumo_panel, "close": close_kumo_mart},
        {"control": _messages_panel, "close": close_messages},
        {"control": _sleep_panel, "close": close_sleep_confirmation},
        {"control": _market_panel, "close": close_market_confirmation},
        {"control": _truck_panel, "close": close_truck},
        {"control": _workbench_panel, "close": close_workbench},
        {"control": _decorate_panel, "close": close_decorate},
        {"control": _settings_panel, "close": close_settings},
        {"control": _pause_panel, "close": close_pause},
    ]
    _build_audio()
    apply_settings()

func configure(settings: UiSettings = null) -> void:
    if settings != null:
        _settings = settings
    apply_settings()

func apply_settings() -> void:
    if _settings == null or _music_player == null or _sfx_player == null or _jingle_player == null:
        return
    # Only a Music change settles a fade in flight at the new level; Sound,
    # Window, Tips and Language updates leave the transition running.
    var music_db := _settings.db_for_level(_settings.music)
    if is_nan(_music_level_db) or not is_equal_approx(music_db, _music_level_db):
        _music_level_db = music_db
        _kill_music_fade()
        if _prologue_ending:
            _prologue_music_player.stop()
        _music_player.volume_db = music_db
        _prologue_music_player.volume_db = music_db
    var sound_db := _settings.db_for_level(_settings.sound)
    _sfx_player.volume_db = sound_db
    _jingle_player.volume_db = sound_db
    _ping_player.volume_db = sound_db
    # The wind's file is quiet, so it takes no ambience headroom.
    _wind_player.volume_db = sound_db
    var ambience_db := maxf(sound_db + AMBIENCE_HEADROOM_DB, -80.0)
    _river_ambience_player.volume_db = ambience_db
    _rain_ambience_player.volume_db = ambience_db
    # Sound 0 is the project's -80 dB mute; pausing also stops the decode.
    var muted := _sound_muted()
    _rain_ambience_player.stream_paused = muted
    _update_river_and_wind()
    # A muted rainy render leaves Rain idle, and unpausing an idle player
    # starts nothing; the unmute itself must start it or Rain stays silent
    # until the next command-driven render.
    if (
        not muted
        and is_inside_tree()
        and not _rain_ambience_player.playing
        and _last_snapshot.get("weather") == GameRules.weather_key(GameRules.Weather.RAINY)
    ):
        _rain_ambience_player.play()
    _onboarding_overlay.set_tutorial_cards_enabled(_settings.tutorial_cards)
    _bag_panel.set_sort_order(_settings.bag_sort)
    _settings.apply_window(get_window())
    _settings.apply_language()

func _sound_muted() -> bool:
    return _settings != null and _settings.sound == 0

func render(snapshot: Dictionary) -> void:
    var previous := _last_snapshot
    _last_snapshot = snapshot.duplicate(true)
    # Hidden modals re-present through their open_*() paths, so a render —
    # including each passive-clock tick — only pays for panels on screen.
    if _shop_panel.visible:
        _shop_panel.present(snapshot)
    if _shipping_panel.visible:
        _shipping_panel.present(snapshot)
    if _bag_panel.visible:
        _bag_panel.present(snapshot)
    if _almanac_panel.visible:
        _almanac_panel.present(snapshot)
    if _calendar_panel.visible:
        _calendar_panel.present(snapshot)
    if _kumo_panel.visible:
        _kumo_panel.present(snapshot)
    if _messages_panel.visible:
        _messages_panel.present(snapshot)
    if _market_panel.visible:
        _market_panel.present(snapshot)
    if _workbench_panel.visible:
        _workbench_panel.present(snapshot)
    if _decorate_panel.visible:
        _decorate_panel.present(snapshot)
    _onboarding_overlay.render(snapshot)
    var rainy: bool = snapshot["weather"] == GameRules.weather_key(GameRules.Weather.RAINY)
    # Indoors the weather and the season stay outside: no world tint.
    var indoors: bool = snapshot["location"] == GameRules.MapId.HOUSE
    _weather_tint.color = Color.TRANSPARENT if indoors else (RAINY_TINT if rainy else SUNNY_TINT)
    _season_tint.color = (
        Color.TRANSPARENT if indoors
        else SEASON_TINTS[CalendarRules.season_of_day(int(snapshot["day"]))]
    )
    # The evening and night light (HPA-992) multiplies what is drawn under it,
    # the world with its season and weather washes, and sits below every
    # HudRoot sibling that follows (chrome, phone apps, cards, prologue).
    _night_tint.color = NightLight.world_light(snapshot)
    # White multiplies to no change, so by day and indoors skip the full-screen draw.
    _night_tint.visible = _night_tint.color != Color.WHITE
    if rainy:
        # A detached World can still render (result teardown); playing
        # off-tree only logs errors, so Rain starts only inside the tree.
        # Sound 0 skips the stream instead of decoding it at -80 dB.
        if is_inside_tree() and not _sound_muted() and not _rain_ambience_player.playing:
            _rain_ambience_player.play()
    elif _rain_ambience_player.playing or _rain_ambience_player.stream_paused:
        _rain_ambience_player.stop()
    _update_music(snapshot)
    _update_river_and_wind()
    _chrome.render(snapshot)
    _seed_slot_row.render(snapshot)
    var day := int(snapshot["day"])
    var status_time := GameRules.format_time(int(snapshot["time_minutes"]))
    _pause_panel.set_status_time(status_time)
    _bag_panel.set_status_time(status_time)
    _almanac_panel.set_status_time(status_time)
    _calendar_panel.set_status_time(status_time)
    _kumo_panel.set_status_time(status_time)
    _messages_panel.set_status_time(status_time)
    _settings_panel.set_status_time(status_time)
    _sleep_panel.set_status_time(status_time)
    _morning_summary_panel.set_status_time(status_time)
    _pause_panel.set_day_weather(day, snapshot["weather"])

    # A night that closed a month shows its report first; the morning
    # summary follows once the report is acknowledged.
    var summary: Variant = snapshot["pending_morning_summary"]
    var report_due: bool = summary != null and summary.get("month_shipped") != null
    var report_opening := report_due and not _month_report_panel.visible
    var summary_opening: bool = (
        summary != null and not report_due and not _morning_summary_panel.visible
    )
    var scene_waiting: StringName = snapshot["pending_scene"]
    # One session modal at a time (HPA-957): the month report, then the
    # morning summary, then the story scene win in that order. Every loser
    # hides before the winner opens — _open_modal refuses while another
    # session modal is visible, so a night that ends mid-scene must close
    # the scene here or its summary would lock up. The scene re-presents,
    # on its current line, once they close.
    var scene_due: bool = scene_waiting != &"" and summary == null
    var winner: Control = null
    if report_due:
        winner = _month_report_panel
    elif summary != null:
        winner = _morning_summary_panel
    elif scene_due:
        winner = _story_scene_panel
    for panel in [_month_report_panel, _morning_summary_panel, _story_scene_panel]:
        if panel != winner and panel.visible:
            _set_session_modal_visible(panel, false)
    if winner != null:
        _set_session_modal_visible(winner, true)
    if summary == null:
        _morning_summary_panel.set_save_status(&"idle")
    if report_due:
        _month_report_panel.present(ContentRules.build_month_report(snapshot))
        if report_opening:
            _play_sfx(FINALE_SFX)
    elif summary != null:
        # While the 1 June field scene is still to come, neither the season
        # card nor its jingle gets ahead of it.
        var next_day := int(summary.get("next_day", 0))
        var field_unseen := StoryRules.due_beat(
            StoryRules.Trigger.ON_FARM, 0, snapshot["story"], next_day
        ) != &""
        _morning_summary_panel.present(summary, field_unseen)
        # Once, as the summary opens: on a season's first morning that is right
        # after the month report closes, whose close is silent.
        if summary_opening and not field_unseen and MorningSummaryPanel.shows_season(next_day):
            if is_inside_tree():
                _jingle_player.play()
    elif _story_scene_panel.visible:
        var beat := StoryRules.beat(scene_waiting)
        _story_scene_panel.present(
            beat.merged({"lines": StoryRules.scene_lines(beat, snapshot)}, true),
            day,
            int(snapshot["time_minutes"]),
            int(snapshot["location"]),
        )
    _sleep_panel.present(snapshot)
    _render_messages(snapshot, previous)

## The unread circles and the arrival banner (HPA-957). The banner answers a
## chat that arrived since the last snapshot with no morning card waiting, so
## a Continue (no earlier snapshot) and a chat found on waking show only the
## circles; reading everything takes it down.
func _render_messages(snapshot: Dictionary, previous: Dictionary) -> void:
    var unread := StoryRules.unread_count(snapshot)
    _chrome.set_unread(unread)
    _pause_panel.set_unread(unread)
    if unread == 0:
        _chrome.dismiss_banner()
        return
    if previous.is_empty() or snapshot["pending_morning_summary"] != null:
        return
    var chats := StoryRules.chats(snapshot["story"])
    if chats.size() > StoryRules.chats(previous["story"]).size():
        _chrome.show_banner(StoryRules.banner_preview(chats.back()["id"]))
        if is_inside_tree():
            _ping_player.play()

## The arrival banner's preview line, or "" when none is up.
func banner_text() -> String:
    return _chrome.banner_text()

func has_blocking_modal() -> bool:
    if _onboarding_overlay.is_opening_visible():
        return true
    for panel in _primary_modals:
        if panel.visible:
            return true
    return false

func play_travel(
    destination: GameRules.MapId,
    departure_minutes: int,
    arrival_minutes: int,
    swap: Callable,
) -> void:
    if not _open_modal(_travel_overlay):
        return
    _travel_overlay.play(destination, departure_minutes, arrival_minutes, swap)

func set_save_status(status: StringName, message: String = "") -> void:
    _morning_summary_panel.set_save_status(status, message)

## Floating prompts over the target cell; `anchor` is the cell centre in
## screen coordinates. WorldShell picks the prompt; the HUD owns the copy.
## A hills spot names its gathering verb and, when it takes several hits,
## which hit this is.
func show_farming_prompt(anchor: Vector2, preview: Dictionary) -> void:
    var action: GameRules.FarmingAction = preview["action"]
    var small := tr("· %d stamina") % int(preview["cost"]["stamina"])
    var text: String
    var spot: Variant = preview.get("spot")
    if spot != null:
        text = tr(GatherRules.verb(spot["kind"]))
        if int(spot["hits"]) > 1:
            small += " " + tr("· hit %d of %d") % [int(spot["hit"]), int(spot["hits"])]
    else:
        text = tr(FARMING_PREVIEW_VERBS[action])
        if preview["crop"] != null:
            text += " %s" % tr(GameRules.crop_display_name(preview["crop"]))
    _chrome.show_prompt(anchor, "Space", action_icon(action), text, small)

func show_blocked_prompt(anchor: Vector2, preview: Dictionary) -> void:
    var icon: Texture2D = null if preview["action"] == null else action_icon(preview["action"])
    var text := tr(feedback_text(preview["code"]))
    if preview["code"] == GameRules.CommandCode.OUT_OF_SEASON and preview["crop"] != null:
        text = DateText.grows_in(preview["crop"])
    var spot: Variant = preview.get("spot")
    if preview["code"] == GameRules.CommandCode.SPOT_USED_UP and spot != null:
        text = regrow_text(int(spot["regrow_nights"]))
    _chrome.show_prompt(anchor, "", icon, text, "", true)

## A used-up hills spot's blocked prompt: when it comes back.
static func regrow_text(nights: int) -> String:
    if nights <= 1:
        return TranslationServer.translate("Used up. Back tomorrow.")
    return TranslationServer.translate("Used up. Back in %d nights.") % nights

func show_interact_prompt(anchor: Vector2, label: String) -> void:
    _chrome.show_prompt(anchor, "E", null, tr(label))

func hide_prompt() -> void:
    _chrome.hide_prompt()

func prompt_text() -> String:
    return _chrome.prompt_text()

func prompt_icon() -> Texture2D:
    return _chrome.prompt_icon()

## The tool icon for a farming action: the owned tool that changes it, if any.
func action_icon(action: GameRules.FarmingAction) -> Texture2D:
    var tool := CatalogRules.tool_for_action(action, _last_snapshot.get("owned_tools", []))
    if tool != &"":
        return load(CatalogRules.icon_path(tool)) as Texture2D
    return ACTION_ICONS[action]

## The refusal toast's text, or "" when no toast is showing.
func toast_text() -> String:
    return _toast_label.text if _toast.visible else ""

func open_shop() -> void:
    if _open_modal(_shop_panel):
        _shop_panel.open_panel(_last_snapshot)

func close_shop() -> void:
    _close_modal(_shop_panel)

func open_shipping() -> void:
    if _open_modal(_shipping_panel):
        _shipping_panel.open_panel(_last_snapshot)

func close_shipping() -> void:
    _close_modal(_shipping_panel)

func open_bag() -> void:
    if _open_modal(_bag_panel):
        _bag_panel.open_panel(_last_snapshot)

func close_bag() -> void:
    _close_modal(_bag_panel)

func open_almanac() -> void:
    if _open_modal(_almanac_panel):
        _almanac_panel.open_panel(_last_snapshot)

func close_almanac() -> void:
    _close_modal(_almanac_panel)

func open_calendar() -> void:
    if _open_modal(_calendar_panel):
        _calendar_panel.open_panel(_last_snapshot)

func close_calendar() -> void:
    _close_modal(_calendar_panel)

func open_kumo_mart() -> void:
    if _open_modal(_kumo_panel):
        _kumo_panel.open_panel(_last_snapshot)

func close_kumo_mart() -> void:
    _close_modal(_kumo_panel)

## Opening reads every chat. The panel takes the old read count first, so its
## NEW tags outlive the read's re-render.
func open_messages() -> void:
    if not _open_modal(_messages_panel):
        return
    _messages_panel.open_panel(_last_snapshot)
    if StoryRules.unread_count(_last_snapshot) > 0:
        messages_read_requested.emit()

func close_messages() -> void:
    _close_modal(_messages_panel)

func open_sleep_confirmation() -> void:
    if _open_modal(_sleep_panel):
        _sleep_panel.present(_last_snapshot)

func close_sleep_confirmation() -> void:
    _close_modal(_sleep_panel)

func open_market_confirmation() -> void:
    if _open_modal(_market_panel):
        _market_panel.present(_last_snapshot)

func close_market_confirmation() -> void:
    _close_modal(_market_panel)

## The kei truck's destination card: the two other maps, 30 minutes each.
func open_truck() -> void:
    if _open_modal(_truck_panel):
        _truck_panel.open_panel(_last_snapshot)

func close_truck() -> void:
    _close_modal(_truck_panel)

## The farm workbench's recipe card (HPA-1274).
func open_workbench() -> void:
    if _open_modal(_workbench_panel):
        _workbench_panel.open_panel(_last_snapshot)

func close_workbench() -> void:
    _close_modal(_workbench_panel)

## Decorate mode inside the farmhouse (HPA-1275), the cursor starting on
## `start_cell`: a blocking mode like any modal, so the farmer stops and the
## clock pauses while it is open.
func open_decorate(start_cell: Vector2i) -> void:
    if _open_modal(_decorate_panel):
        _decorate_panel.open_panel(_last_snapshot, start_cell)

func close_decorate() -> void:
    _close_modal(_decorate_panel)

func is_showing_scene() -> bool:
    return _story_scene_panel.visible

func is_decorating() -> bool:
    return _decorate_panel.visible

func open_dialogue(villager_id: int, result: Dictionary, snapshot: Dictionary) -> void:
    if _open_modal(_dialogue_panel):
        _dialogue_panel.present(villager_id, result, snapshot)

func update_dialogue(villager_id: int, result: Dictionary, snapshot: Dictionary) -> void:
    _dialogue_panel.present(villager_id, result, snapshot)

func close_dialogue() -> void:
    _close_modal(_dialogue_panel)

func open_pause() -> void:
    if _open_modal(_pause_panel):
        _pause_panel.show_home()
        _pause_panel.visible = true

func close_pause() -> void:
    _close_modal(_pause_panel)

## One route for app clicks and keys (HPA-1113): HUD tile presses and the
## global shortcut loop both arrive here.
func _toggle_app(id: StringName) -> void:
    match id:
        &"bag":
            if _bag_panel.visible:
                close_bag()
            elif not has_blocking_modal() or _pause_panel.visible:
                open_bag()
        &"almanac":
            if _almanac_panel.visible:
                close_almanac()
            elif not has_blocking_modal() or _pause_panel.visible:
                open_almanac()
        &"calendar":
            if _calendar_panel.visible:
                close_calendar()
            elif not has_blocking_modal() or _pause_panel.visible:
                open_calendar()
        &"kumo_mart":
            if _kumo_panel.visible:
                close_kumo_mart()
            elif not has_blocking_modal() or _pause_panel.visible:
                open_kumo_mart()
        &"messages":
            if _messages_panel.visible:
                close_messages()
            elif not has_blocking_modal() or _pause_panel.visible:
                open_messages()
        &"settings":
            open_settings()
        &"controls":
            if _pause_panel.visible:
                _pause_panel.show_controls()
        &"phone":
            if not has_blocking_modal():
                open_pause()
        &"decorate":
            if not has_blocking_modal():
                decorate_requested.emit()

## Tears down every open user modal in one transaction on map replacement.
## A swap is not a user close, so no CONFIRM_SFX plays; the session-driven
## month report, morning summary, story scene, travel overlay, and opening
## overlay are preserved if active.
func close_modals() -> void:
    var any_closed := false
    for panel in _primary_modals:
        if (
            panel == _morning_summary_panel
            or panel == _month_report_panel
            or panel == _story_scene_panel
            or panel == _travel_overlay
            or not panel.visible
        ):
            continue
        _hide_modal_panel(panel)
        any_closed = true
    if not any_closed:
        return
    _finish_modal_transition()

func open_settings() -> void:
    if not _pause_panel.visible or _settings == null:
        return
    if _open_modal(_settings_panel):
        _settings_panel.open_panel(_settings)

func close_settings() -> void:
    if not _settings_panel.visible:
        return
    # Reopen Pause in one modal transaction so the world gate never briefly
    # sees an unblocked state between the nested surfaces.
    open_pause()

## Refusal copy for the toast and blocked prompts. Successes have none: the
## world shows them (farm FX, the panels, the session snapshot).
func feedback_text(code: GameRules.CommandCode) -> String:
    match code:
        GameRules.CommandCode.SEED_SELECTED, \
        GameRules.CommandCode.SOIL_TILLED, \
        GameRules.CommandCode.CROP_PLANTED, \
        GameRules.CommandCode.CROP_WATERED, \
        GameRules.CommandCode.CROP_HARVESTED, \
        GameRules.CommandCode.SEEDS_PURCHASED, \
        GameRules.CommandCode.TOOL_BOUGHT, \
        GameRules.CommandCode.ORDER_PLACED, \
        GameRules.CommandCode.ITEMS_SHIPPED, \
        GameRules.CommandCode.DAY_ADVANCED, \
        GameRules.CommandCode.DAY_STARTED, \
        GameRules.CommandCode.VILLAGER_TALKED, \
        GameRules.CommandCode.CROP_GIFTED, \
        GameRules.CommandCode.INTRO_ACKNOWLEDGED, \
        GameRules.CommandCode.INTRO_ALREADY_ACKNOWLEDGED, \
        GameRules.CommandCode.MARKET_HELD, \
        GameRules.CommandCode.MONTH_REPORT_CLOSED, \
        GameRules.CommandCode.TRAVELLED, \
        GameRules.CommandCode.ITEMS_STORED, \
        GameRules.CommandCode.ITEMS_TAKEN, \
        GameRules.CommandCode.MATERIAL_GATHERED, \
        GameRules.CommandCode.ITEM_CRAFTED, \
        GameRules.CommandCode.DOOR_USED, \
        GameRules.CommandCode.FURNITURE_PLACED, \
        GameRules.CommandCode.FURNITURE_PICKED_UP, \
        GameRules.CommandCode.SCENE_ACKNOWLEDGED, \
        GameRules.CommandCode.NO_SCENE, \
        GameRules.CommandCode.MESSAGES_READ, \
        GameRules.CommandCode.STONE_FOUND, \
        GameRules.CommandCode.SLOT_ASSIGNED, \
        GameRules.CommandCode.SLOT_UNCHANGED:
            return ""
        GameRules.CommandCode.BAG_FULL:
            return "Bag full. Send items home with I."
        GameRules.CommandCode.WAREHOUSE_FULL:
            return "The warehouse is full."
        GameRules.CommandCode.NOT_AT_HOME:
            return "Items come out only at home."
        GameRules.CommandCode.INSUFFICIENT_ITEMS:
            return "Not enough of that item."
        GameRules.CommandCode.TOOL_ALREADY_OWNED:
            return "You already have that tool."
        GameRules.CommandCode.NOT_SOLD_HERE:
            return "That isn't sold here."
        GameRules.CommandCode.NO_TARGET:
            return "No target."
        GameRules.CommandCode.NOT_FARM_CELL:
            return "That is not a farm cell."
        GameRules.CommandCode.NOTHING_TO_GATHER:
            return "Nothing to gather here."
        GameRules.CommandCode.ALREADY_TILLED:
            return "Soil is already tilled."
        GameRules.CommandCode.SOIL_UNTILLED:
            return "Till the soil first."
        GameRules.CommandCode.CROP_PRESENT:
            return "A crop is already there."
        GameRules.CommandCode.NO_SELECTED_SEEDS:
            return "No selected seeds."
        GameRules.CommandCode.NO_CROP:
            return "There is no crop there."
        GameRules.CommandCode.ALREADY_WATERED:
            return "Crop is already watered."
        GameRules.CommandCode.CROP_MATURE:
            return "Crop is mature."
        GameRules.CommandCode.CROP_IMMATURE:
            return "Crop is not mature."
        GameRules.CommandCode.NOT_AT_BED:
            return "Stand at the bed."
        GameRules.CommandCode.NOT_AT_SHOP:
            return "Stand at the shop."
        GameRules.CommandCode.NOT_AT_SHIPPING_BIN:
            return "Stand at the shipping bin."
        GameRules.CommandCode.INVALID_QUANTITY:
            return "Choose a positive quantity."
        GameRules.CommandCode.INSUFFICIENT_FUNDS:
            return "Not enough money."
        GameRules.CommandCode.INSUFFICIENT_CROPS:
            return "Not enough harvested crops."
        GameRules.CommandCode.ACTION_TOO_LATE:
            return "It is too late for that action."
        GameRules.CommandCode.INSUFFICIENT_STAMINA:
            return "Not enough stamina."
        GameRules.CommandCode.RAIN_WATERS_CROPS:
            return "Rain is watering the crops."
        GameRules.CommandCode.DAY_SUMMARY_PENDING:
            return "Acknowledge the morning summary first."
        GameRules.CommandCode.NO_DAY_SUMMARY:
            return "No morning summary."
        GameRules.CommandCode.NOTHING_TO_INTERACT:
            return "Nothing to interact with."
        GameRules.CommandCode.GIFT_ALREADY_GIVEN:
            return "Gift already given today."
        GameRules.CommandCode.MARKET_NOT_READY:
            return "The Harvest Market opens on the last day of the month."
        GameRules.CommandCode.NOT_AT_MARKET:
            return "Stand at the Harvest Market."
        GameRules.CommandCode.OUT_OF_SEASON:
            return "That seed is out of season."
        GameRules.CommandCode.SPOT_USED_UP:
            return "That is used up for now."
        GameRules.CommandCode.NOT_AT_WORKBENCH:
            return "Stand at the workbench."
        GameRules.CommandCode.MISSING_MATERIALS:
            return "Not enough materials."
        GameRules.CommandCode.STORAGE_FULL:
            return "The bag and the warehouse are full."
        GameRules.CommandCode.WAREHOUSE_AT_FULL_SIZE:
            return "The warehouse is already at full size."
        GameRules.CommandCode.NOT_AT_DOOR:
            return "Stand at the door."
        GameRules.CommandCode.NOT_IN_HOUSE:
            return "Furniture goes inside the house."
        GameRules.CommandCode.NOT_FURNITURE:
            return "That isn't furniture."
        GameRules.CommandCode.CANNOT_PLACE_THERE:
            return "That won't fit there."
        GameRules.CommandCode.NO_FURNITURE_THERE:
            return "There is nothing to pick up there."
        _:
            assert(false, "unmapped command feedback: %s" % code)
            return ""

## Refusals raise one red toast (but for a used-up spot, below); any other
## result clears a stale one.
func show_feedback(code: GameRules.CommandCode) -> void:
    var text := feedback_text(code)
    # The Seed Shop and decorate mode swallow I while they are open, so their
    # Bag full refusals name the step that works from there; the farming
    # prompt keeps the I hint.
    if code == GameRules.CommandCode.BAG_FULL and _shop_panel.visible:
        text = "Bag full. Close the shop, then send items home with I."
    elif code == GameRules.CommandCode.BAG_FULL and is_decorating():
        text = "Bag full. Close decorate mode, then send items home with I."
    # A used-up spot's prompt bubble already says when it comes back, so the
    # refusal raises no second line (HPA-992); its cancel sound still plays.
    if code == GameRules.CommandCode.SPOT_USED_UP:
        text = ""
    # Planting out of season names the seed and its seasons; any other
    # out-of-season refusal keeps the plain line.
    if code == GameRules.CommandCode.OUT_OF_SEASON and not _last_snapshot.is_empty():
        var seed := GameRules.CROP_KEYS.find(_last_snapshot["selected_seed"])
        if seed >= 0 and not GameRules.grows_on(seed, int(_last_snapshot["day"])):
            text = DateText.grows_in(seed)
    if text != "":
        _toast_label.text = text
        _toast.visible = true
        _toast_timer.start(TOAST_SECONDS)
    else:
        _toast.visible = false
    if code == GameRules.CommandCode.ORDER_PLACED:
        _kumo_panel.order_placed()
    if code == GameRules.CommandCode.ITEMS_STORED or code == GameRules.CommandCode.ITEMS_TAKEN:
        _bag_panel.transfer_done()
    var sfx := _sfx_for_code(code)
    if sfx != null:
        _play_sfx(sfx)

func _sfx_for_code(code: GameRules.CommandCode) -> AudioStream:
    match code:
        GameRules.CommandCode.SEED_SELECTED, \
        GameRules.CommandCode.SLOT_ASSIGNED, \
        GameRules.CommandCode.TRAVELLED:
            return ACTION_SFX
        GameRules.CommandCode.SOIL_TILLED:
            return FARM_HOE_SFX
        GameRules.CommandCode.ITEM_CRAFTED:
            return CRAFT_DONE_SFX
        GameRules.CommandCode.FURNITURE_PLACED:
            return FURNITURE_PLACE_SFX
        GameRules.CommandCode.FURNITURE_PICKED_UP:
            return FURNITURE_PICKUP_SFX
        # The Bag app's transfer sounds the same in both directions.
        GameRules.CommandCode.ITEMS_STORED, \
        GameRules.CommandCode.ITEMS_TAKEN:
            return WAREHOUSE_SEND_SFX
        GameRules.CommandCode.DOOR_USED:
            return DOOR_SFX
        # These refusals all mean "no room"; they still raise their toast.
        GameRules.CommandCode.BAG_FULL, \
        GameRules.CommandCode.STORAGE_FULL, \
        GameRules.CommandCode.WAREHOUSE_FULL:
            return BAG_FULL_SFX
        GameRules.CommandCode.CROP_PLANTED:
            return FARM_PLANT_SFX
        GameRules.CommandCode.CROP_WATERED:
            return FARM_WATER_SFX
        GameRules.CommandCode.CROP_HARVESTED:
            return FARM_HARVEST_SFX
        GameRules.CommandCode.SEEDS_PURCHASED, \
        GameRules.CommandCode.TOOL_BOUGHT, \
        GameRules.CommandCode.ORDER_PLACED, \
        GameRules.CommandCode.ITEMS_SHIPPED:
            return COMMERCE_SFX
        GameRules.CommandCode.VILLAGER_TALKED, \
        GameRules.CommandCode.CROP_GIFTED:
            return SOCIAL_SFX
        GameRules.CommandCode.DAY_ADVANCED, \
        GameRules.CommandCode.DAY_STARTED:
            return DAY_TRANSITION_SFX
        # The month report plays the market fanfare as it opens. A gathering
        # hit sounds by its spot kind, which only the caller knows:
        # `play_gather_sfx()`.
        GameRules.CommandCode.MATERIAL_GATHERED, \
        GameRules.CommandCode.MARKET_HELD, \
        GameRules.CommandCode.MONTH_REPORT_CLOSED, \
        GameRules.CommandCode.INTRO_ACKNOWLEDGED, \
        GameRules.CommandCode.INTRO_ALREADY_ACKNOWLEDGED, \
        GameRules.CommandCode.SCENE_ACKNOWLEDGED, \
        GameRules.CommandCode.NO_SCENE, \
        GameRules.CommandCode.MESSAGES_READ, \
        GameRules.CommandCode.STONE_FOUND, \
        GameRules.CommandCode.SLOT_UNCHANGED:
            return null
        _:
            return CANCEL_SFX

## One successful hills gathering hit: the sound of the spot kind just worked.
func play_gather_sfx(kind: GatherRules.SpotKind) -> void:
    var sfx: AudioStream = GATHER_SFX.get(kind)
    if sfx != null:
        _play_sfx(sfx)

func _build_audio() -> void:
    _sfx_player = _add_audio_player(&"SfxPlayer", null, -8.0)
    _jingle_player = _add_audio_player(&"JinglePlayer", SEASON_CHANGE_SFX, -8.0)
    _ping_player = _add_audio_player(&"PingPlayer", MESSAGE_PING_SFX, -8.0)
    # Neither loop starts here: render() starts the prologue loop or the
    # in-game loop, so nothing plays for a frame before the right one.
    _music_player = _add_audio_player(&"MusicPlayer", null, -20.0)
    _prologue_music_player = _add_audio_player(&"PrologueMusic", MUSIC_PROLOGUE, -20.0)
    _river_ambience_player = _add_audio_player(&"RiverAmbience", RIVER_AMBIENCE, -80.0, true)
    _rain_ambience_player = _add_audio_player(&"RainAmbience", RAIN_AMBIENCE, -80.0)
    _wind_player = _add_audio_player(&"StoryWind", STORY_WIND, -80.0)

## The background loop for the live map. The farm swaps to its night loop at
## 18:00; the town, the hills and the farmhouse each keep one loop all day.
## A story scene may bring the mystery loop instead, or stop the music for the
## wind (HPA-959).
static func music_for(snapshot: Dictionary) -> AudioStream:
    match StoryRules.scene_sound(snapshot.get("pending_scene", &"")):
        StoryRules.SceneSound.MYSTERY:
            return MUSIC_MYSTERY
        StoryRules.SceneSound.WIND:
            return null
    match snapshot["location"]:
        GameRules.MapId.TOWN:
            return MUSIC_TOWN
        GameRules.MapId.HILLS:
            return MUSIC_HILLS
        GameRules.MapId.HOUSE:
            return MUSIC_HOUSE
    if int(snapshot["time_minutes"]) >= NIGHT_MUSIC_START_MINUTES:
        return MUSIC_FARM_NIGHT
    return MUSIC_FARM_DAY

## The prologue loop plays under the opening; once Day 1 begins the in-game
## loop for the live map and hour takes over.
func _update_music(snapshot: Dictionary) -> void:
    if not bool(snapshot["intro_acknowledged"]):
        _start_prologue_music()
        return
    var stream := music_for(snapshot)
    if _prologue_music_player.playing and not _prologue_ending:
        _hand_over_to_game_music(stream)
    else:
        _play_music(stream)

## `_music_player.volume_db` always holds the Music-setting level, even while
## it is silent under the prologue, so every fade targets it.
func _start_prologue_music() -> void:
    _prologue_ending = false
    if _prologue_music_player.playing or not is_inside_tree():
        return
    var level := _music_player.volume_db
    _prologue_music_player.volume_db = MUSIC_SILENT_DB
    _prologue_music_player.play()
    _restart_music_fade().tween_property(
        _prologue_music_player, "volume_db", level, PROLOGUE_MUSIC_FADE_IN_SECONDS
    )

## Crossfades the prologue loop into the in-game loop, once per prologue. One
## progress value drives both players in equal-power gain, so the blend holds its
## level through the middle; tweening each `volume_db` straight to -80 would dip
## both loops about 28 dB at the halfway point. The outgoing loop starts from its
## actual level, so a skip during the fade-in does not jump.
func _hand_over_to_game_music(stream: AudioStream) -> void:
    _prologue_ending = true
    var level := _music_player.volume_db
    _play_music(stream)
    if not is_inside_tree():
        _prologue_music_player.stop()
        return
    var outgoing_db := _prologue_music_player.volume_db
    _music_player.volume_db = MUSIC_SILENT_DB
    var fade := _restart_music_fade()
    fade.tween_method(
        _crossfade_music.bind(outgoing_db, level), 0.0, 1.0, PROLOGUE_MUSIC_FADE_OUT_SECONDS
    )
    fade.tween_callback(_prologue_music_player.stop)

func _crossfade_music(progress: float, outgoing_db: float, level: float) -> void:
    var angle := progress * PI / 2.0
    _prologue_music_player.volume_db = _scaled_db(outgoing_db, cos(angle))
    _music_player.volume_db = _scaled_db(level, sin(angle))

## `base_db` scaled by a linear gain, floored at the silent level.
static func _scaled_db(base_db: float, gain: float) -> float:
    return maxf(base_db + linear_to_db(gain), MUSIC_SILENT_DB)

func _restart_music_fade() -> Tween:
    _kill_music_fade()
    _music_fade = create_tween()
    return _music_fade

func _kill_music_fade() -> void:
    if _music_fade != null and _music_fade.is_valid():
        _music_fade.kill()
    _music_fade = null

## Swaps the loop only when the track changes, so clock ticks never restart it.
func _play_music(stream: AudioStream) -> void:
    if _music_player.stream == stream:
        return
    _music_player.stop()
    _music_player.stream = stream
    if stream != null and is_inside_tree():
        _music_player.play()

## The wind blows alone under its story scene: the river waits for the scene to
## close. Sound 0 pauses both, like the rain.
func _update_river_and_wind() -> void:
    var scene: StringName = _last_snapshot.get("pending_scene", &"")
    var windy := StoryRules.scene_sound(scene) == StoryRules.SceneSound.WIND
    var muted := _sound_muted()
    _river_ambience_player.stream_paused = muted or windy
    if not windy:
        _wind_player.stop()
        return
    _wind_player.stream_paused = muted
    # Pausing an idle player does nothing, so a muted scene starts the wind on unmute.
    if not muted and is_inside_tree() and not _wind_player.playing:
        _wind_player.play()

func _add_audio_player(
    node_name: StringName,
    stream: AudioStream,
    volume_db: float,
    playing := false,
) -> AudioStreamPlayer:
    var player := AudioStreamPlayer.new()
    player.name = node_name
    player.volume_db = volume_db
    player.stream = stream
    add_child(player)
    if playing:
        player.play()
    return player

func _play_sfx(stream: AudioStream) -> void:
    # Playing off-tree only logs errors.
    if not is_inside_tree():
        return
    _sfx_player.stream = stream
    _sfx_player.play()

func _build_toast() -> void:
    # Last HudRoot child, so a refusal inside a modal (the shop's "Not enough
    # money.") still shows above the panel.
    _toast = UiStyle.hbox(0)
    _toast.name = "Toast"
    _toast.alignment = BoxContainer.ALIGNMENT_CENTER
    _toast.anchor_left = 0.0
    _toast.anchor_right = 1.0
    _toast.anchor_top = 1.0
    _toast.anchor_bottom = 1.0
    _toast.offset_bottom = -TOAST_BOTTOM
    _toast.offset_top = -TOAST_BOTTOM
    _toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
    _toast.visible = false
    _root.add_child(_toast)
    var pill := PanelContainer.new()
    pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
    pill.add_theme_stylebox_override("panel", UiStyle.card(UiStyle.BAD, UiStyle.PILL_RADIUS, [12, 10, 22, 10]))
    _toast.add_child(pill)
    var row := UiStyle.hbox(10)
    pill.add_child(row)
    row.add_child(UiStyle.icon(WARNING_ICON))
    _toast_label = UiStyle.label("", 20, UiStyle.CARD, 800)
    _toast_label.name = "Label"
    row.add_child(_toast_label)
    _toast_timer = Timer.new()
    _toast_timer.name = "ToastTimer"
    _toast_timer.one_shot = true
    _toast_timer.timeout.connect(func() -> void: _toast.visible = false)
    add_child(_toast_timer)

func _build_modals() -> void:
    _onboarding_overlay = ONBOARDING_SCENE.instantiate() as OnboardingOverlay
    _root.add_child(_onboarding_overlay)
    _onboarding_overlay.intro_acknowledged.connect(func() -> void:
        intro_acknowledged.emit()
    )
    _onboarding_overlay.blocking_state_changed.connect(func() -> void:
        modal_state_changed.emit()
    )
    _shop_panel = SHOP_SCENE.instantiate() as ShopPanel
    _root.add_child(_shop_panel)
    _shop_panel.buy_requested.connect(func(kind: int, quantity: int) -> void:
        buy_requested.emit(kind, quantity)
    )
    _shop_panel.tool_requested.connect(func(item_id: StringName) -> void:
        tool_requested.emit(item_id)
    )
    _shop_panel.close_requested.connect(close_shop)
    _shipping_panel = SHIPPING_SCENE.instantiate() as ShippingPanel
    _root.add_child(_shipping_panel)
    _shipping_panel.ship_requested.connect(func(item_id: StringName, quantity: int) -> void:
        ship_requested.emit(item_id, quantity)
    )
    _shipping_panel.close_requested.connect(close_shipping)
    _bag_panel = BAG_SCENE.instantiate() as BagPanel
    _root.add_child(_bag_panel)
    _bag_panel.close_requested.connect(close_bag)
    _bag_panel.store_requested.connect(func(item_id: StringName, quantity: int) -> void:
        store_requested.emit(item_id, quantity)
    )
    _bag_panel.take_requested.connect(func(item_id: StringName, quantity: int) -> void:
        take_requested.emit(item_id, quantity)
    )
    _bag_panel.sort_changed.connect(_on_bag_sort_changed)
    _almanac_panel = ALMANAC_SCENE.instantiate() as AlmanacPanel
    _root.add_child(_almanac_panel)
    _almanac_panel.close_requested.connect(close_almanac)
    _calendar_panel = CALENDAR_SCENE.instantiate() as CalendarPanel
    _root.add_child(_calendar_panel)
    _calendar_panel.close_requested.connect(close_calendar)
    _kumo_panel = KUMO_MART_SCENE.instantiate() as KumoMartPanel
    _root.add_child(_kumo_panel)
    _kumo_panel.order_requested.connect(func(item_id: StringName, quantity: int) -> void:
        order_requested.emit(item_id, quantity)
    )
    _kumo_panel.close_requested.connect(close_kumo_mart)
    _messages_panel = MESSAGES_SCENE.instantiate() as MessagesPanel
    _root.add_child(_messages_panel)
    _messages_panel.close_requested.connect(close_messages)
    _sleep_panel = SLEEP_SCENE.instantiate() as SleepPanel
    _root.add_child(_sleep_panel)
    _sleep_panel.sleep_requested.connect(func() -> void:
        sleep_requested.emit()
    )
    _sleep_panel.close_requested.connect(close_sleep_confirmation)
    _market_panel = MARKET_CONFIRM_SCENE.instantiate() as MarketConfirmPanel
    _root.add_child(_market_panel)
    _market_panel.market_confirmed.connect(func() -> void:
        market_confirmed.emit()
    )
    _market_panel.close_requested.connect(close_market_confirmation)
    _truck_panel = TRUCK_SCENE.instantiate() as TruckPanel
    _root.add_child(_truck_panel)
    _truck_panel.travel_requested.connect(func(destination: int) -> void:
        travel_requested.emit(destination)
    )
    _truck_panel.close_requested.connect(close_truck)
    _workbench_panel = WORKBENCH_SCENE.instantiate() as WorkbenchPanel
    _root.add_child(_workbench_panel)
    _workbench_panel.craft_requested.connect(func(recipe_id: StringName, quantity: int) -> void:
        craft_requested.emit(recipe_id, quantity)
    )
    _workbench_panel.close_requested.connect(close_workbench)
    _decorate_panel = DECORATE_SCENE.instantiate() as DecoratePanel
    _root.add_child(_decorate_panel)
    _decorate_panel.cursor_changed.connect(func(item_id: StringName, cell: Vector2i, flipped: bool) -> void:
        decorate_cursor_changed.emit(item_id, cell, flipped)
    )
    _decorate_panel.place_requested.connect(func(item_id: StringName, cell: Vector2i, flipped: bool) -> void:
        decorate_place_requested.emit(item_id, cell, flipped)
    )
    _decorate_panel.pick_up_requested.connect(func(cell: Vector2i) -> void:
        decorate_pick_up_requested.emit(cell)
    )
    _decorate_panel.close_requested.connect(close_decorate)
    _decorate_panel.closed.connect(func() -> void:
        decorate_closed.emit()
    )
    _morning_summary_panel = MORNING_SUMMARY_SCENE.instantiate() as MorningSummaryPanel
    _root.add_child(_morning_summary_panel)
    _morning_summary_panel.acknowledged.connect(func() -> void:
        morning_summary_acknowledged.emit()
    )
    _month_report_panel = MONTH_REPORT_SCENE.instantiate() as MonthReportPanel
    _root.add_child(_month_report_panel)
    _month_report_panel.acknowledged.connect(func() -> void:
        month_report_acknowledged.emit()
    )
    _story_scene_panel = STORY_SCENE_PANEL_SCENE.instantiate() as StoryScenePanel
    _root.add_child(_story_scene_panel)
    _story_scene_panel.stone_uncovered.connect(func() -> void:
        stone_uncovered.emit()
    )
    _story_scene_panel.scene_acknowledged.connect(func() -> void:
        scene_acknowledged.emit()
    )
    _dialogue_panel = DIALOGUE_SCENE.instantiate() as DialoguePanel
    _root.add_child(_dialogue_panel)
    _dialogue_panel.gift_requested.connect(func(villager_id: int, crop_kind: int) -> void:
        gift_requested.emit(villager_id, crop_kind)
    )
    _dialogue_panel.close_requested.connect(close_dialogue)
    _pause_panel = PAUSE_SCENE.instantiate() as PausePanel
    _root.add_child(_pause_panel)
    _pause_panel.app_requested.connect(_toggle_app)
    _pause_panel.resume_requested.connect(close_pause)
    _settings_panel = SETTINGS_SCENE.instantiate() as SettingsPanel
    _root.add_child(_settings_panel)
    _settings_panel.settings_changed.connect(_on_settings_changed)
    _settings_panel.close_requested.connect(close_settings)
    _shop_panel.visible = false
    _shipping_panel.visible = false
    _bag_panel.visible = false
    _almanac_panel.visible = false
    _calendar_panel.visible = false
    _kumo_panel.visible = false
    _messages_panel.visible = false
    _sleep_panel.visible = false
    _market_panel.visible = false
    _workbench_panel.visible = false
    _decorate_panel.visible = false
    _dialogue_panel.visible = false
    _morning_summary_panel.visible = false
    _month_report_panel.visible = false
    _story_scene_panel.visible = false
    _pause_panel.visible = false
    _settings_panel.visible = false
    _seed_slot_row = SeedSlotRow.new()
    _seed_slot_row.slot_pressed.connect(_handle_slot_press)
    _root.add_child(_seed_slot_row)
    _notices = UiStyle.vbox(12)
    _notices.name = "Notices"
    _notices.custom_minimum_size = Vector2(480, 0)
    UiStyle.pin(
        _notices,
        CORNER_TOP_RIGHT,
        Vector2(HudChrome.MARGIN, HudChrome.TOP + HudChrome.WALLET_HEIGHT + 16.0),
    )
    _root.add_child(_notices)
    _onboarding_overlay.mount_tutorial_card(_notices)
    _chrome.mount_banner(_notices)
    # Overlay above the phone menus, slot row and notices, then travel and the later toast above it.
    _root.move_child(_onboarding_overlay, _root.get_child_count() - 1)
    _travel_overlay = TRAVEL_OVERLAY_SCENE.instantiate() as TravelOverlay
    _root.add_child(_travel_overlay)
    _travel_overlay.finished.connect(_finish_modal_transition)

## The Bag app's sort order is a display preference: it lives in UiSettings,
## never in the save, so it survives sessions without touching farm state.
func _on_bag_sort_changed(order: int) -> void:
    if _settings != null:
        _settings.set_bag_sort(order)

func _on_settings_changed(_error: int) -> void:
    apply_settings()
    # Auto-translated labels follow a language change on their own; text
    # formatted with tr() is rebuilt from the last snapshot.
    if not _last_snapshot.is_empty():
        render(_last_snapshot)
    _reconcile_modal_presentation()

func seed_slot_row() -> SeedSlotRow:
    return _seed_slot_row

## One handler for slot clicks and number keys 1..8 so they cannot diverge.
func _handle_slot_press(index: int) -> bool:
    if _onboarding_overlay.is_opening_visible():
        return false
    if _bag_panel.visible:
        var seed_id := _bag_panel.assignable_seed()
        if seed_id == &"":
            return false
        assign_slot_requested.emit(seed_id, index)
        return true
    if has_blocking_modal():
        return false
    pick_slot_requested.emit(index)
    return true

## Shows or hides a session-driven modal (the month report, the morning
## summary or the story scene): the snapshot, not the player, opens and
## closes them.
func _set_session_modal_visible(panel: Control, is_visible: bool) -> void:
    var was_visible := panel.visible
    if is_visible:
        if not _open_modal(panel):
            return
    else:
        panel.visible = false
    _reconcile_modal_presentation()
    if was_visible != is_visible:
        modal_state_changed.emit()

func _reconcile_modal_presentation() -> void:
    var any_visible := false
    var tips_masked := false
    for panel in _primary_modals:
        if not panel.visible:
            continue
        any_visible = true
        if not _tip_visible_modals.has(panel):
            tips_masked = true
            break
    _onboarding_overlay.set_suppressed(tips_masked)
    _chrome.set_banner_suppressed(any_visible)
    _set_hud_chrome_visible(not any_visible)
    _seed_slot_row.visible = not any_visible or _bag_panel.visible
    var toast_bottom := TOAST_BOTTOM_DECORATING if _decorate_panel.visible else TOAST_BOTTOM
    _toast.offset_top = -toast_bottom
    _toast.offset_bottom = -toast_bottom

func _open_modal(panel: Control) -> bool:
    if (
        (_morning_summary_panel.visible and panel != _morning_summary_panel)
        or (_month_report_panel.visible and panel != _month_report_panel)
        or (_story_scene_panel.visible and panel != _story_scene_panel)
        or (_travel_overlay.visible and panel != _travel_overlay)
    ):
        return false
    _set_hud_chrome_visible(false)
    for registered in _primary_modals:
        if registered == panel:
            registered.visible = true
            continue
        if registered.visible:
            _hide_modal_panel(registered)
    _reconcile_modal_presentation()
    modal_state_changed.emit()
    return true

func _close_modal(panel: Control) -> void:
    if not panel.visible:
        return
    _hide_modal_panel(panel)
    _play_sfx(CONFIRM_SFX)
    _finish_modal_transition()

func _hide_modal_panel(panel: Control) -> void:
    if panel == _dialogue_panel:
        _dialogue_panel.close_panel()
    elif panel == _decorate_panel:
        _decorate_panel.close_panel()
    else:
        panel.visible = false

func _finish_modal_transition() -> void:
    if not _last_snapshot.is_empty():
        _onboarding_overlay.render(_last_snapshot)
    _reconcile_modal_presentation()
    modal_state_changed.emit()

func _set_hud_chrome_visible(is_visible: bool) -> void:
    _chrome.visible = is_visible

func _unhandled_input(event: InputEvent) -> void:
    for entry in AppShortcuts.global_toggle_entries():
        if event.is_action_pressed(entry["action"]):
            _toggle_app(entry["id"])
            get_viewport().set_input_as_handled()
            return
    var slot := UiStyle.number_key_index(event, SeedSlots.SLOT_COUNT)
    if slot >= 0:
        if _handle_slot_press(slot):
            get_viewport().set_input_as_handled()
        return
    if not event.is_action_pressed("ui_cancel"):
        return
    for entry in _esc_close_order:
        var panel := entry["control"] as Control
        if not panel.visible:
            continue
        (entry["close"] as Callable).call()
        get_viewport().set_input_as_handled()
        return
    if not has_blocking_modal() and not _pause_panel.visible:
        open_pause()
    get_viewport().set_input_as_handled()
