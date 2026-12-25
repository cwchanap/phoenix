class_name WorldShell
extends Node2D

const FARM_MAP_SCENE := preload("res://scenes/world/farm_map.tscn")
const TOWN_MAP_SCENE := preload("res://scenes/world/town_map.tscn")
const HILLS_MAP_SCENE := preload("res://scenes/world/hills_map.tscn")
const HOUSE_MAP_SCENE := preload("res://scenes/world/house_map.tscn")
## Per GameRules.MapId.
const MAP_SCENES: Array[PackedScene] = [
    FARM_MAP_SCENE, TOWN_MAP_SCENE, HILLS_MAP_SCENE, HOUSE_MAP_SCENE,
]
## Every Space success: the four farming results and a hills gathering hit.
const FARM_ACTION_SUCCESS_CODES := [
    GameRules.CommandCode.SOIL_TILLED,
    GameRules.CommandCode.CROP_PLANTED,
    GameRules.CommandCode.CROP_WATERED,
    GameRules.CommandCode.CROP_HARVESTED,
    GameRules.CommandCode.MATERIAL_GATHERED,
]
## Previews with nothing to work: the target stays neutral with no prompt.
const NEUTRAL_PREVIEW_CODES := [
    GameRules.CommandCode.NO_TARGET,
    GameRules.CommandCode.NOT_FARM_CELL,
    GameRules.CommandCode.NOTHING_TO_GATHER,
]

const ACTION_HOLD_DWELL_SECONDS := 0.15
# A hitched or breakpoint-stalled frame must not bank game minutes.
const CLOCK_DELTA_CLAMP := 0.1
# HPA-743 foreground occluders sink to this alpha while the player stands
# behind them; each prop's own Sprite2D tracks it, nothing is shared.
const FADE_ALPHA := 0.45
# World pixels above the feet a farming prompt's anchor may sit at most: with
# HudChrome.PROMPT_LIFT the pointer tip then clears the hat (36 px tall).
const PROMPT_PLAYER_CLEARANCE := 16.0
# World pixels a front-face sort proxy sorts above the player's physics pose.
# The renderer Y-sorts the interpolated, pixel-snapped player, which trails
# the physics pose by up to one tick of movement (96 px/s at 60 Hz = 1.6 px)
# plus half a pixel of snap on each side, so 1 px let a building briefly draw
# over the farmer walking down past its front face.
const FRONT_SORT_MARGIN := 3.0

var _session: GameSession
var _initial_state: Variant = null
var _save_repository: SaveRepository = null
var _settings: UiSettings
var _world_input_enabled := true
var _action_hold_active := false
var _action_hold_target: Variant = null
var _action_hold_dwell := 0.0
var _action_hold_action: Variant = null
var clock_running := true
## Fixture opt-out like clock_running: false skips only the action pose and
## its dispatch lock; dispatch, feedback and ground FX are unchanged.
var action_animations_enabled := true
var _clock_elapsed_seconds := 0.0
var _clock_window_focused := true
var _map: GameMap
var _interact_regions: Array = []
var _interact_target: Variant = null
var _multi_cell_occluders: Dictionary = {}
## Whether a story scene has the camera on the field (HPA-958).
var _field_framed := false

@onready var player: PlayerController = $Player as PlayerController
@onready var rain_layer: RainLayer = $RainLayer as RainLayer
@onready var hud: GameHud = $GameHud as GameHud

var farm_view: FarmView:
    get:
        var farm := _map as FarmMap
        return farm.entities if farm != null else null

func configure(
    initial_state: Variant,
    repository: SaveRepository,
    settings: UiSettings = null,
) -> void:
    assert(not is_inside_tree())
    _initial_state = initial_state.duplicate(true) if initial_state != null else null
    _save_repository = repository
    _settings = settings

func _ready() -> void:
    if _settings == null:
        _settings = UiSettings.new()
    _session = GameSession.new()
    if _initial_state != null and not _session.restore_state(_initial_state):
        push_error("AppRoot supplied invalid restored state")
        _session = GameSession.new()

    var window := get_window()
    window.min_size = UiSettings.min_window_size(
        DisplayServer.screen_get_usable_rect(window.current_screen).size
    )
    # Focus notifications only fire on transitions; a world that enters the
    # tree already unfocused must not tick until its first focus-in.
    _clock_window_focused = window.has_focus()
    hud.configure(_settings)

    player.target_highlight = $TargetHighlight as Line2D

    hud.pick_slot_requested.connect(_on_pick_slot_requested)
    hud.assign_slot_requested.connect(_on_assign_slot_requested)
    hud.buy_requested.connect(_on_buy_requested)
    hud.tool_requested.connect(_on_tool_requested)
    hud.order_requested.connect(_on_order_requested)
    hud.ship_requested.connect(_on_ship_requested)
    hud.craft_requested.connect(_on_craft_requested)
    hud.store_requested.connect(_on_store_requested)
    hud.take_requested.connect(_on_take_requested)
    hud.sleep_requested.connect(_on_sleep_requested)
    hud.market_confirmed.connect(_on_market_confirmed)
    hud.travel_requested.connect(_on_travel_requested)
    hud.decorate_requested.connect(open_decorate)
    hud.decorate_cursor_changed.connect(_on_decorate_cursor_changed)
    hud.decorate_place_requested.connect(_on_decorate_place_requested)
    hud.decorate_pick_up_requested.connect(_on_decorate_pick_up_requested)
    hud.decorate_closed.connect(_on_decorate_closed)
    hud.gift_requested.connect(_on_gift_requested)
    hud.morning_summary_acknowledged.connect(_on_morning_summary_acknowledged)
    hud.month_report_acknowledged.connect(_on_month_report_acknowledged)
    hud.scene_acknowledged.connect(_on_scene_acknowledged)
    hud.stone_uncovered.connect(_on_stone_uncovered)
    hud.messages_read_requested.connect(_on_messages_read_requested)
    hud.intro_acknowledged.connect(_on_intro_acknowledged)
    hud.modal_state_changed.connect(_refresh_world_input_gate)

    load_map()

## The one map load/replace path: it shows whatever map the session's
## `location` names, with the farmer arriving as `arrival` says.
func load_map(arrival: GameMap.Arrival = GameMap.Arrival.SPAWN) -> void:
    var snapshot := _session.snapshot()
    var location: int = snapshot["location"]
    var scene := MAP_SCENES[location]

    _cancel_action_hold()
    hud.hide_prompt()
    hud.close_modals()
    player.set_target_tint(PlayerController.TargetTint.NEUTRAL)

    if player.get_parent() != self:
        player.get_parent().remove_child(player)
        add_child(player)
    if _map != null:
        remove_child(_map)
        _map.queue_free()

    var map := scene.instantiate() as GameMap
    _map = map
    _interact_regions = _map.interact_regions()
    _multi_cell_occluders = _map.multi_cell_occluders()
    _interact_target = null
    add_child(_map)
    move_child(_map, 0)

    var entities := _map.get_node("Entities") as Node2D
    player.reparent(entities)
    entities.move_child(player, 0)
    player.owner = self
    player.enter_map(map.spawn_position(arrival), map.camera_bounds(), map.map_size())
    _refresh_from_session(snapshot)

func _process(delta: float) -> void:
    # The fade runs before every early return so occluders track the player
    # while a modal is open or a farming preview ends the frame early.
    _update_occluder_fade(delta)
    # Every frame starts from the true raw diamond: refresh_target() repaints
    # the highlight from the live pose even without a physics tick (fixtures
    # drive _process directly), so no stale E-hint diamond survives into
    # farming, blocked, idle or early-return frames.
    player.refresh_target()
    if clock_running and _clock_window_focused:
        _advance_passive_clock(minf(delta, CLOCK_DELTA_CLAMP))
    var target: Variant = _work_target()
    if target != null and target != player.current_target_cell() and player.highlight_enabled:
        # refresh_target() hides the diamond when the raw target is null, so
        # show it again for the contact spot the prompt will name.
        player.target_highlight.points = WorldMath.cell_diamond(target)
        player.target_highlight.visible = true

    var view := farm_view
    if not _world_input_enabled:
        player.set_target_tint(PlayerController.TargetTint.NEUTRAL)
        if view != null:
            view.set_target_cell(null)
        hud.hide_prompt()
        return

    var preview: Dictionary = _session.preview_target_action(target)
    if _advance_action_hold(delta, target, preview):
        return
    # An in-reach, faced E interactable takes prompt and highlight priority
    # over a raw farm preview (except mid-hold on a farm tile or when an
    # active-day gate like morning summary blocks all actions), so the visible
    # hint and E always agree and only one cell is highlighted.
    var active_day_blocked: bool = (
        preview["action"] == null and not NEUTRAL_PREVIEW_CODES.has(preview["code"])
    )
    if not active_day_blocked and (not _action_hold_active or preview["action"] == null):
        var resolved := _resolve_interactable()
        if not resolved.is_empty():
            if view != null:
                view.set_target_cell(null)
            player.set_target_tint(PlayerController.TargetTint.NEUTRAL)
            var cell: Vector2i = resolved["cell"]
            hud.show_interact_prompt(_prompt_anchor(cell), resolved["label"])
            player.target_highlight.points = WorldMath.cell_diamond(cell)
            player.target_highlight.visible = true
            return
    if view != null:
        view.set_target_cell(target)
    # A held gesture is bound to one action: a farm tile resolving a
    # different action shows neutral rather than advertising work the
    # hold will never do.
    if (
        _action_hold_active
        and _action_hold_action != null
        and preview["action"] != null
        and preview["action"] != _action_hold_action
    ):
        player.set_target_tint(PlayerController.TargetTint.NEUTRAL)
        hud.hide_prompt()
        return
    if FARM_ACTION_SUCCESS_CODES.has(preview["code"]):
        player.set_target_tint(PlayerController.TargetTint.VALID)
        hud.show_farming_prompt(_farming_prompt_anchor(target), preview)
        return
    if not NEUTRAL_PREVIEW_CODES.has(preview["code"]):
        player.set_target_tint(PlayerController.TargetTint.INVALID)
        hud.show_blocked_prompt(_farming_prompt_anchor(target), preview)
        return

    player.set_target_tint(PlayerController.TargetTint.NEUTRAL)
    hud.hide_prompt()

## HPA-743 shared foreground fade: props the player can walk behind sink
## toward FADE_ALPHA while their art is drawn over the farmer's and their sort
## key is in front (Player is Entities child 0 for exact Y ties). HPA-992: the
## art must really cover him (`ArtCover`, opaque pixel over opaque pixel, not
## the two boxes), and a low prop (`GameMap.LOW_PROP_GROUP`) never fades. The
## group is queried per frame — no stored references survive map swaps.
func _update_occluder_fade(delta: float) -> void:
    if _map == null:
        return
    var player_y := player.global_position.y
    var player_grid := WorldMath.world_to_grid(player.global_position)
    var player_bounds := ArtCover.bounds(player.player_sprite)
    for node in get_tree().get_nodes_in_group("player_occluder"):
        var prop := node as Node2D
        if prop == null or not _map.is_ancestor_of(prop):
            continue
        var sprite := prop.get_node_or_null("Sprite2D") as Sprite2D
        if sprite == null:
            continue
        var fade_sort_y := prop.global_position.y
        if _multi_cell_occluders.has(prop.name):
            var info: Dictionary = _multi_cell_occluders[prop.name]
            var anchor: Vector2 = info["anchor"]
            var proxy := prop.get_parent() as Node2D
            if proxy != null and String(proxy.name) == "%sSortProxy" % prop.name:
                var sort_y := anchor.y
                if WorldMath.is_in_front_of_footprint(player_grid, info["footprint"]):
                    sort_y = minf(anchor.y, player_y - FRONT_SORT_MARGIN)
                proxy.position = Vector2(anchor.x, sort_y)
                prop.position = Vector2(0.0, anchor.y - sort_y)
                fade_sort_y = sort_y
        var fades := (
            fade_sort_y >= player_y
            and not prop.is_in_group(GameMap.LOW_PROP_GROUP)
            and ArtCover.covers_over(sprite, player.player_sprite, player_bounds)
        )
        sprite.self_modulate.a = move_toward(
            sprite.self_modulate.a,
            FADE_ALPHA if fades else 1.0,
            delta,
        )

func _interactable(target: Variant) -> Dictionary:
    if target == null:
        return {}
    if target == _map.truck_cell():
        return {"label": "Kei truck", "action": func() -> void: _open_truck(target)}
    if _map is FarmMap:
        match target:
            WorldContract.HOUSE_DOOR_CELL:
                return {"label": "Go inside", "action": func() -> void: _use_door(target)}
            WorldContract.SHIPPING_CELL:
                return {"label": "Shipping", "action": hud.open_shipping}
            WorldContract.WORKBENCH_CELL:
                return {"label": "Workbench", "action": hud.open_workbench}
            WorldContract.STONE_CELL:
                # The raw target can be this cell while the bush is just a bush.
                if (_map as FarmMap).stone_waits:
                    return {
                        "label": "Look in the brush",
                        "action": func() -> void: _finish_command(_session.inspect_stone(target)),
                    }
    elif _map is HouseMap:
        match target:
            HouseContract.BED_CELL:
                return {"label": "Go to bed", "action": hud.open_sleep_confirmation}
            HouseContract.DOOR_CELL:
                return {"label": "Go outside", "action": func() -> void: _use_door(target)}
    elif _map is TownMap:
        var villager_id := TownContract.villager_at(target)
        if villager_id >= 0:
            return {
                "label": VillagerRules.display_name(villager_id),
                "action": func() -> void:
                    _finish_social_command(villager_id, _session.talk_to(villager_id)),
            }
        match target:
            TownContract.SHOP_CELL:
                return {"label": "Seed Shop", "action": hud.open_shop}
            TownContract.MARKET_CELL:
                return {
                    "label": "Harvest Market",
                    "action": func() -> void: _attempt_market(target),
                }
    return {}

## The cell Space works and the prompt describes: the raw target, or on a
## map with work regions (the hills spots) the nearest faced spot whose
## contact is within E's reach, so a one-cell blocker the probe slides past
## still answers. The raw target wins when it is a spot itself.
func _work_target() -> Variant:
    var raw: Variant = player.current_target_cell()
    var regions: Array = _map.work_regions() if _map != null else []
    for region in regions:
        if region["cell"] == raw:
            return raw
    var faced: Variant = _nearest_faced_cell(regions)
    return faced if faced != null else raw

## HPA-743 one E resolver: physical contact regions first — the nearest
## canonical cell whose projected footprint contact sits within the inclusive
## reach and is positively faced (contract order breaks ties). When a region
## is within reach but none is faced, refuse instead of raw-falling back; the
## exact raw target cell remains the fixture/legacy input path only when no
## region is nearby, and only while that region's contact is faced too: the
## target can be the tile under the feet, and the bed's cell is the walkable
## door step, so backing off it must not open Sleep facing away.
func _resolve_interactable() -> Dictionary:
    var faced: Variant = _nearest_faced_cell(_interact_regions)
    if faced != null:
        return _resolved_interactable(faced)
    var raw_target: Variant = player.current_target_cell()
    for region in _interact_regions:
        var contact := _region_contact(region)
        if float(contact["distance"]) <= WorldContract.INTERACT_REACH_PIXELS:
            return {}
        if raw_target != null and region["cell"] == raw_target and not contact["faced"]:
            return {}
    return _resolved_interactable(raw_target)

## The one reach-and-facing rule E and Space share: the cell of the nearest
## region whose footprint contact is within the inclusive reach and is
## positively faced (the first region wins a tie), or null. Each caller keeps
## its own fallback.
func _nearest_faced_cell(regions: Array) -> Variant:
    var best: Variant = null
    var best_distance := INF
    for region in regions:
        var contact := _region_contact(region)
        var distance := float(contact["distance"])
        if (
            contact["faced"]
            and distance <= WorldContract.INTERACT_REACH_PIXELS
            and distance < best_distance
        ):
            best = region["cell"]
            best_distance = distance
    return best

## Where the player touches a region's footprint: the distance to its nearest
## point, and whether the player faces that point.
func _region_contact(region: Dictionary) -> Dictionary:
    var player_position := player.global_position
    var contact := WorldMath.closest_contact(player_position, region["footprint"])
    # The facing's screen direction, sign-equivalent without normalization:
    # the facing's grid diagonal projected through the isometric transform.
    var facing_direction := WorldMath.grid_delta_to_world(
        WorldMath.TARGET_OFFSETS[player.facing]
    )
    return {
        "distance": player_position.distance_to(contact),
        "faced": facing_direction.dot(contact - player_position) > 0.0,
    }

## `_interactable(cell)` plus the canonical cell it resolved, so hints,
## prompts and submit handlers share one dictionary ({cell, label, action}).
func _resolved_interactable(cell: Variant) -> Dictionary:
    var info := _interactable(cell)
    if info.is_empty():
        return {}
    info["cell"] = cell
    return info

## Reuse the canonical cell captured when E opened the modal; fall back to
## live resolution when a test opens a modal directly through GameHud.
func _submit_target_cell() -> Variant:
    if _interact_target != null:
        return _interact_target
    var resolved := _resolve_interactable()
    return null if resolved.is_empty() else resolved["cell"]

## The target cell's centre in HUD (screen) coordinates.
func _prompt_anchor(cell: Vector2i) -> Vector2:
    return get_viewport().get_canvas_transform() * WorldMath.grid_to_world(Vector2(cell) + Vector2(0.5, 0.5))

## A farming prompt's anchor: the target cell's centre, raised to no lower than
## PROMPT_PLAYER_CLEARANCE above the feet. The farming target sits right in
## front of the feet, so the bubble clears the farmer's hat instead of
## covering him.
func _farming_prompt_anchor(cell: Vector2i) -> Vector2:
    var anchor := _prompt_anchor(cell)
    var clear := get_viewport().get_canvas_transform() * (
        player.global_position - Vector2(0.0, PROMPT_PLAYER_CLEARANCE)
    )
    return Vector2(anchor.x, minf(anchor.y, clear.y))

func _advance_passive_clock(delta: float) -> void:
    if not _world_input_enabled or delta <= 0.0:
        return
    _clock_elapsed_seconds += delta
    var whole_minutes := floori(_clock_elapsed_seconds / GameRules.REAL_SECONDS_PER_GAME_MINUTE)
    if whole_minutes <= 0:
        return
    _clock_elapsed_seconds -= whole_minutes * GameRules.REAL_SECONDS_PER_GAME_MINUTE
    if _session.advance_clock(whole_minutes):
        _refresh_from_session()

func _refresh_from_session(snapshot: Dictionary = {}) -> void:
    if snapshot.is_empty():
        snapshot = _session.snapshot()
    rain_layer.render(snapshot)
    _map.refresh(snapshot)
    # The stone's E region comes and goes with the story, and placed furniture
    # changes the farmhouse's multi-cell occluders at runtime.
    _interact_regions = _map.interact_regions()
    _multi_cell_occluders = _map.multi_cell_occluders()
    hud.render(snapshot)
    _frame_story_field(snapshot)
    _refresh_world_input_gate()

## A `shows_field` scene frames the field above its text box while it is up
## (HPA-958), because the house door is a screen away from it, and hides the
## target highlight as decorate mode does.
func _frame_story_field(snapshot: Dictionary) -> void:
    var shows: bool = (
        hud.is_showing_scene()
        and _map is FarmMap
        and StoryRules.beat(snapshot["pending_scene"]).get("shows_field", false)
    )
    if shows == _field_framed:
        return
    _field_framed = shows
    if shows:
        var centre := WorldMath.grid_to_world(Rect2(WorldContract.FARM_PATCH).get_center())
        player.frame_camera(
            WorldMath.view_above(centre, StoryScenePanel.COVERED_HEIGHT, WorldContract.CAMERA_ZOOM),
            WorldContract.CAMERA_ZOOM,
        )
    else:
        player.unframe_camera()
    player.highlight_enabled = not shows

func _refresh_world_input_gate() -> void:
    _world_input_enabled = not hud.has_blocking_modal()
    if not _world_input_enabled:
        _cancel_action_hold()
    if not hud.has_blocking_modal():
        _interact_target = null
    player.set_input_enabled(_world_input_enabled)

func _attempt_target_action(target_cell: Variant, preview: Dictionary) -> void:
    # One pose lock covers the fresh press, the held repeat and the one-shot
    # path alike: while the farmer is mid-pose no new work dispatches.
    if action_animations_enabled and player.is_action_playing():
        return
    # Capture the presentation facts that mutation could destroy (notably the
    # harvest crop kind) before dispatching the authoritative command.
    var action: Variant = preview["action"]
    var facing := player.facing
    var player_position := player.global_position
    var spot: Variant = preview.get("spot")
    var code := _session.apply_target_action(target_cell)
    _finish_command(code)
    # Every gather shares MATERIAL_GATHERED, so the HUD sounds the hit by the
    # kind of the spot the preview named. Like the farming sounds it plays at
    # the commit, as the pose starts.
    if code == GameRules.CommandCode.MATERIAL_GATHERED and spot is Dictionary:
        hud.play_gather_sfx(spot["kind"])
    var succeeded := FARM_ACTION_SUCCESS_CODES.has(code)
    var farm := _map as FarmMap
    if succeeded and farm != null:
        farm.effects.play_success(code, preview, target_cell, player_position)
    # The pose follows the pre-mutation action, not the result code: every
    # hills gather shares MATERIAL_GATHERED. Farm and hills both pose; cell
    # FX stay farm-only above.
    if succeeded and action_animations_enabled and action != null:
        player.play_action(action, facing)

func _cancel_action_hold() -> void:
    _action_hold_active = false
    _action_hold_target = null
    _action_hold_dwell = 0.0
    _action_hold_action = null

func _advance_action_hold(delta: float, target: Variant, preview: Dictionary) -> bool:
    if not _action_hold_active:
        return false
    if target != _action_hold_target:
        _action_hold_target = target
        _action_hold_dwell = 0.0
        # Off-farm presses bind on the first farm tile reached (even if
        # blocked); farm presses already carry the lock from the press.
        if _action_hold_action == null and preview["action"] != null:
            _action_hold_action = preview["action"]
        return false
    _action_hold_dwell += delta
    if _action_hold_dwell < ACTION_HOLD_DWELL_SECONDS:
        return false
    if not FARM_ACTION_SUCCESS_CODES.has(preview["code"]):
        return false
    if preview["action"] != _action_hold_action:
        return false
    # A playing pose suppresses the repeat but not the dwell: stable-target
    # dwell overlaps the pose, so a held press fires once right after unlock
    # with no extra delay, while a released tap never queued anything.
    if action_animations_enabled and player.is_action_playing():
        return false
    # A hills spot answers the same action several hits running, so each
    # hit waits out a fresh dwell instead of firing every frame.
    _action_hold_dwell = 0.0
    _attempt_target_action(target, preview)
    return true

func use_target_action() -> void:
    if not _world_input_enabled:
        return
    # One-shot wrapper: it never starts or advances hold state.
    var target: Variant = _work_target()
    _attempt_target_action(target, _session.preview_target_action(target))

func _notification(what: int) -> void:
    # Focus-in is window-level only: application FOCUS_IN can arrive while
    # the window is still hidden (e.g. Cmd+Tab back to a minimized macOS
    # window), which would resume the clock over an invisible game. Any
    # focus-out flavor pauses the clock and drops the held gesture —
    # pausing on ambiguous focus loss is always safe.
    if (
        what == NOTIFICATION_APPLICATION_FOCUS_OUT
        or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT
    ):
        _clock_window_focused = false
        _cancel_action_hold()
    elif what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
        _clock_window_focused = true

func interact() -> void:
    if not _world_input_enabled:
        return
    var info := _resolve_interactable()
    if info.is_empty():
        hud.show_feedback(GameRules.CommandCode.NOTHING_TO_INTERACT)
        return
    _interact_target = info["cell"]
    var action: Callable = info["action"]
    action.call()
    if not hud.has_blocking_modal():
        _interact_target = null

## E at a farmhouse door walks through it: no time passes and no overlay
## plays, the map just swaps and the farmer arrives on the other side.
func _use_door(target: Variant) -> void:
    var code := _session.use_door(target)
    if code != GameRules.CommandCode.DOOR_USED:
        _finish_command(code)
        return
    hud.show_feedback(code)
    load_map(GameMap.Arrival.DOOR)

## E at a truck opens its destination card, unless the session would refuse
## any drive from here (a pending morning summary), which toasts instead.
func _open_truck(target: Variant) -> void:
    var location: GameRules.MapId = _session.snapshot()["location"]
    var first := GameRules.travel_destinations(location)[0]
    var code: GameRules.CommandCode = _session.preview_travel(target, first)["code"]
    if code != GameRules.CommandCode.TRAVELLED:
        hud.show_feedback(code)
        return
    hud.open_truck()

## The truck card's Enter: the drive previews first, then the session
## travels and the map swaps at the overlay's opaque mid-beat.
func _on_travel_requested(destination: int) -> void:
    var target: Variant = _submit_target_cell()
    hud.close_truck()
    _attempt_travel(target, destination as GameRules.MapId)

func _attempt_travel(target: Variant, destination: GameRules.MapId) -> void:
    var preview := _session.preview_travel(target, destination)
    var code: GameRules.CommandCode = preview["code"]
    hud.show_feedback(code)
    if code != GameRules.CommandCode.TRAVELLED:
        return
    hud.play_travel(
        preview["destination"],
        preview["departure_minutes"],
        preview["arrival_minutes"],
        func() -> void:
            if _session.travel(target, destination) == GameRules.CommandCode.TRAVELLED:
                load_map(GameMap.Arrival.TRUCK),
    )

func _attempt_market(target: Variant) -> void:
    if CalendarRules.is_market_day(_session.day()):
        hud.open_market_confirmation()
        return
    _finish_command(_session.visit_harvest_market(target))

## F inside the farmhouse opens decorate mode, the cursor on the cell the
## farmer faces (or the one he stands on when he faces the wall); anywhere
## else, or over another modal, it does nothing.
func open_decorate() -> void:
    if not _world_input_enabled or not _map is HouseMap:
        return
    _cancel_action_hold()
    var target: Variant = player.current_target_cell()
    if target == null:
        target = Vector2i(WorldMath.world_to_grid(player.global_position).floor())
    hud.open_decorate(target)
    if hud.is_decorating():
        # The whole room shows above the tray, and the cursor is the only highlight.
        player.frame_camera(
            HouseContract.decorate_view(DecoratePanel.COVERED_HEIGHT), HouseContract.DECORATE_ZOOM
        )
        player.highlight_enabled = false

## The floor cells under the farmer's feet: a standing piece may not go there.
func _standing_cells() -> Array[Vector2i]:
    return HouseContract.standing_cells(WorldMath.world_to_grid(player.global_position))

## The cursor moved, the piece changed or the layout did: ask the session
## whether the piece fits there and let the room draw the answer.
func _on_decorate_cursor_changed(item_id: StringName, cell: Vector2i, flipped: bool) -> void:
    var house := _map as HouseMap
    if house == null:
        return
    var fits := (
        item_id != &""
        and _session.preview_place(item_id, cell, flipped, _standing_cells())
        == GameRules.CommandCode.FURNITURE_PLACED
    )
    house.show_decorate_cursor(item_id, cell, flipped, fits)

func _on_decorate_place_requested(item_id: StringName, cell: Vector2i, flipped: bool) -> void:
    _finish_command(_session.place_furniture(item_id, cell, flipped, _standing_cells()))

func _on_decorate_pick_up_requested(cell: Vector2i) -> void:
    _finish_command(_session.pick_up_furniture(cell))

func _on_decorate_closed() -> void:
    player.unframe_camera()
    player.highlight_enabled = true
    var house := _map as HouseMap
    if house != null:
        house.hide_decorate_cursor()

func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("toggle_decorate"):
        open_decorate()
    elif event.is_action_pressed("use_action"):
        # Hold-to-work start: return before touching hold state while gated;
        # otherwise reset and dispatch exactly once on the fresh press.
        if not _world_input_enabled:
            return
        _cancel_action_hold()
        _action_hold_active = true
        _action_hold_target = _work_target()
        _action_hold_dwell = 0.0
        var press_preview := _session.preview_target_action(_action_hold_target)
        _action_hold_action = press_preview["action"]
        _attempt_target_action(_action_hold_target, press_preview)
    elif event.is_action_released("use_action"):
        _cancel_action_hold()
    elif event.is_action_pressed("interact"):
        interact()

func _on_pick_slot_requested(index: int) -> void:
    if not _world_input_enabled:
        return
    var code := _session.pick_slot(index)
    if code == GameRules.CommandCode.SLOT_UNCHANGED:
        return
    if code == GameRules.CommandCode.SEED_SELECTED:
        _cancel_action_hold()
    _finish_command(code)

func _on_assign_slot_requested(seed_id: StringName, index: int) -> void:
    _finish_command(_session.assign_slot(seed_id, index))

func _on_buy_requested(kind: int, quantity: int) -> void:
    _finish_command(_session.buy_seeds(kind, quantity, _submit_target_cell()))

func _on_tool_requested(item_id: StringName) -> void:
    _finish_command(_session.buy_tool(item_id, _submit_target_cell()))

## Kumo Mart orders come from the phone, so they need no target cell.
func _on_order_requested(item_id: StringName, quantity: int) -> void:
    _finish_command(_session.order_online(item_id, quantity))

## Bag transfers come from the phone too: the session checks the map.
func _on_store_requested(item_id: StringName, quantity: int) -> void:
    _finish_command(_session.send_to_warehouse(item_id, quantity))

func _on_take_requested(item_id: StringName, quantity: int) -> void:
    _finish_command(_session.take_from_warehouse(item_id, quantity))

func _on_ship_requested(item_id: StringName, quantity: int) -> void:
    _finish_command(_session.ship_item(item_id, quantity, _submit_target_cell()))

## The workbench's Enter: the session checks the cell, materials and time.
func _on_craft_requested(recipe_id: StringName, quantity: int) -> void:
    _finish_command(_session.craft(recipe_id, quantity, _submit_target_cell()))

func _on_sleep_requested() -> void:
    var code := _session.sleep(_submit_target_cell())
    if code != GameRules.CommandCode.DAY_ADVANCED:
        _finish_command(code)
        return
    hud.show_feedback(code)
    _refresh_from_session()
    _save_overnight()

## The market ends the day in town; the farmer wakes at home, so the farm
## loads behind the month report.
func _on_market_confirmed() -> void:
    var code := _session.visit_harvest_market(_submit_target_cell())
    if code != GameRules.CommandCode.MARKET_HELD:
        _finish_command(code)
        return
    hud.show_feedback(code)
    load_map()
    _save_overnight()

## The one save: written once after each night, by either route to tomorrow.
func _save_overnight() -> void:
    if _save_repository == null:
        return
    var save_error := _save_repository.save(_session.state())
    if save_error == OK:
        hud.set_save_status(&"saved")
    else:
        hud.set_save_status(&"error", "Save failed — this morning is not persisted.")

func _on_gift_requested(villager_id: int, crop_kind: int) -> void:
    _finish_social_command(villager_id, _session.gift_crop(villager_id, crop_kind))

func _on_morning_summary_acknowledged() -> void:
    _finish_command(_session.acknowledge_morning_summary())

func _on_month_report_acknowledged() -> void:
    _finish_command(_session.acknowledge_month_report())

func _on_scene_acknowledged() -> void:
    _finish_command(_session.acknowledge_scene())

func _on_stone_uncovered() -> void:
    var farm := _map as FarmMap
    if farm != null:
        farm.uncover_stone()

func _on_messages_read_requested() -> void:
    _finish_command(_session.read_messages())

func _on_intro_acknowledged() -> void:
    _finish_command(_session.acknowledge_intro())

func _finish_social_command(villager_id: int, result: Dictionary) -> void:
    hud.show_feedback(result["code"])
    _refresh_from_session()
    # A story beat took the line's place (HPA-958): the HUD has its scene up.
    if _session.snapshot()["pending_scene"] != &"":
        return
    if result["code"] == GameRules.CommandCode.VILLAGER_TALKED:
        hud.open_dialogue(villager_id, result, _session.snapshot())
    elif result["code"] == GameRules.CommandCode.CROP_GIFTED:
        hud.update_dialogue(villager_id, result, _session.snapshot())

func _finish_command(code: GameRules.CommandCode) -> void:
    hud.show_feedback(code)
    _refresh_from_session()
