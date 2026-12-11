class_name PlayerController
extends CharacterBody2D

const WALK_FPS := 8.0
const WALK_CYCLE := [1, 2, 3, 2]
# Real velocity can dip to zero for a tick or two while the player trades keys
# or grazes a corner. Granting one 8 fps pose of rest grace keeps a direction
# change from flashing idle and restarting the cycle; a genuine stop or a held
# push against a blocker outlasts one pose and still lands on idle.
const WALK_GRACE_SECONDS := 1.0 / WALK_FPS

## HPA-1276 action poses (HPA-1280 sheets): each 256x384 block is its own 4x4
## grid of 64x96 frames, selected with region_rect while hframes/vframes stay
## 4, so the body and the tool overlay share frame = facing * 4 + column.
const WALK_TEXTURE: Texture2D = preload("res://assets/sprites/player-walk-2x.png")
const ACTION_POSE_TEXTURE: Texture2D = preload("res://assets/sprites/player-actions-2x.png")
const TOOL_OVERLAY_TEXTURE: Texture2D = preload("res://assets/sprites/tool-overlays-2x.png")

## Pose sheet blocks: Swing 0, Pour 1, Crouch 2.
const POSE_SWING := 0
const POSE_POUR := 1
const POSE_CROUCH := 2
## Tool sheet blocks: hoe 0, axe 1, pickaxe 2, can 3; -1 means bare hands.
const TOOL_HOE := 0
const TOOL_AXE := 1
const TOOL_PICKAXE := 2
const TOOL_CAN := 3
const NO_TOOL := -1

## [pose block, tool block] per FarmingAction. Every enum value must appear:
## a missing entry is a programmer error, never a silent fallback.
const ACTION_POSES := {
    GameRules.FarmingAction.HOE: [POSE_SWING, TOOL_HOE],
    GameRules.FarmingAction.SEEDS: [POSE_CROUCH, NO_TOOL],
    GameRules.FarmingAction.WATERING_CAN: [POSE_POUR, TOOL_CAN],
    GameRules.FarmingAction.HANDS: [POSE_CROUCH, NO_TOOL],
    GameRules.FarmingAction.CHOP: [POSE_SWING, TOOL_AXE],
    GameRules.FarmingAction.MINE: [POSE_SWING, TOOL_PICKAXE],
    GameRules.FarmingAction.CUT: [POSE_CROUCH, NO_TOOL],
    GameRules.FarmingAction.DIG: [POSE_CROUCH, NO_TOOL],
}

const ACTION_FPS := 12.0
const ACTION_COLUMNS := 4
## Summing 1/60 s physics ticks drifts a few ulp under exact column edges;
## this is ~1/1000 of a column (83 ms), absorbing only float noise.
const ACTION_FRAME_EPSILON := 0.001

var facing: WorldMath.Facing = WorldMath.Facing.DOWN
## False keeps the farmer's own target diamond hidden (refresh_target() and
## WorldShell's contact-spot repaint both check it), so the decorate mode's
## cursor is the only highlight while it is open.
var highlight_enabled := true:
    set(value):
        highlight_enabled = value
        refresh_target()
var _input_enabled := true
var _map_size := Vector2i.ZERO
var _camera_bounds := Rect2()
var _walk_seconds := 0.0
var _rest_seconds := WALK_GRACE_SECONDS
## Transient pose state: the sheet blocks of the running action and its
## elapsed physics time; _pose_block < 0 means idle/walking.
var _pose_block := -1
var _tool_block := -1
var _action_seconds := 0.0

@onready var player_sprite: Sprite2D = $Sprite2D
@onready var tool_overlay: Sprite2D = $ToolOverlay
@onready var player_collision: CollisionPolygon2D = $CollisionPolygon2D
@onready var camera: Camera2D = $Camera2D
var target_highlight: Line2D

func _ready() -> void:
    var player_polygon := WorldMath.centered_player_footprint_polygon(Vector2.ZERO)
    var projection_origin := WorldMath.grid_to_world(Vector2.ZERO)
    for index in player_polygon.size():
        player_polygon[index] -= projection_origin
    player_collision.polygon = player_polygon
    tool_overlay.texture = TOOL_OVERLAY_TEXTURE

    _update_visuals()

func enter_map(spawn: Vector2, camera_bounds: Rect2, map_size: Vector2i) -> void:
    cancel_action()
    _map_size = map_size
    _camera_bounds = camera_bounds
    global_position = WorldMath.grid_to_world(spawn)
    velocity = Vector2.ZERO
    facing = WorldMath.Facing.DOWN
    _rest_seconds = WALK_GRACE_SECONDS
    _update_visuals()
    camera.zoom = Vector2.ONE * WorldContract.CAMERA_ZOOM
    _set_camera_limits(camera_bounds)
    _snap_camera()
    refresh_target()

## Pins the camera on `view` (world pixels, one screen across at `zoom`)
## whatever the farmer does: decorate mode frames the whole room above its
## tray. unframe_camera() puts back the world zoom and the map's own limits.
## Both snap rather than glide.
func frame_camera(view: Rect2, zoom: float) -> void:
    camera.zoom = Vector2.ONE * zoom
    _set_camera_limits(view)
    _snap_camera()

func unframe_camera() -> void:
    camera.zoom = Vector2.ONE * WorldContract.CAMERA_ZOOM
    _set_camera_limits(_camera_bounds)
    _snap_camera()

## The Player subtree is physics-interpolated (player.tscn) so it moves every
## rendered frame on high-refresh displays; a map entry or a decorate framing
## is a jump, not a glide. An interpolated Camera2D only re-reads its target
## inside the interpolation reset, so reset, drop the smoothing lag, then
## reset again to snap both interpolation ends to the new view.
func _snap_camera() -> void:
    reset_physics_interpolation()
    camera.reset_smoothing()
    reset_physics_interpolation()

## Whole-pixel limits that never cut into `bounds`.
func _set_camera_limits(bounds: Rect2) -> void:
    camera.limit_left = floori(bounds.position.x)
    camera.limit_top = floori(bounds.position.y)
    camera.limit_right = ceili(bounds.end.x)
    camera.limit_bottom = ceili(bounds.end.y)

func set_input_enabled(enabled: bool) -> void:
    _input_enabled = enabled
    if not enabled:
        cancel_action()
        velocity = Vector2.ZERO
        _rest_seconds = WALK_GRACE_SECONDS
        _update_visuals()

func current_target_cell() -> Variant:
    return WorldMath.target_cell(WorldMath.world_to_grid(global_position), facing, _map_size)

enum TargetTint { NEUTRAL, VALID, INVALID }

const TARGET_NEUTRAL := Color(1.0, 0.85, 0.2, 0.9)
const TARGET_VALID := Color(0.35, 1.0, 0.45, 0.9)
const TARGET_INVALID := Color(1.0, 0.35, 0.35, 0.9)

func set_target_tint(tint: TargetTint) -> void:
    if target_highlight == null:
        return
    match tint:
        TargetTint.NEUTRAL:
            target_highlight.default_color = TARGET_NEUTRAL
        TargetTint.VALID:
            target_highlight.default_color = TARGET_VALID
        TargetTint.INVALID:
            target_highlight.default_color = TARGET_INVALID

## Plays the farmer's action pose toward `action_facing`: column 0 paints
## immediately, columns 1-3 advance at ACTION_FPS on physics delta, then the
## pose clears itself back to idle. Replaying an action simply restarts it.
func play_action(action: GameRules.FarmingAction, action_facing: WorldMath.Facing) -> void:
    var entry: Array = ACTION_POSES.get(action, [])
    if entry.is_empty():
        push_error("PlayerController.play_action: no pose mapping for action %d" % action)
        return
    facing = action_facing
    _pose_block = entry[0]
    _tool_block = entry[1]
    _action_seconds = 0.0
    velocity = Vector2.ZERO
    _walk_seconds = 0.0
    # Exhaust the rest grace up front so standing still after the pose paints
    # idle at once instead of flashing one walk stride.
    _rest_seconds = WALK_GRACE_SECONDS
    _paint_action(0)

func is_action_playing() -> bool:
    return _pose_block >= 0

## Clears the pose and restores the walk sheet at the idle column; safe to
## call while idle. Completion, set_input_enabled(false) and enter_map() all
## funnel here.
func cancel_action() -> void:
    if _pose_block < 0:
        return
    _pose_block = -1
    _tool_block = -1
    _action_seconds = 0.0
    player_sprite.texture = WALK_TEXTURE
    player_sprite.region_enabled = false
    tool_overlay.visible = false
    tool_overlay.region_enabled = false
    _update_visuals()

## The 256x384 block `block` of a pose/tool sheet as a region_rect.
static func _block_region(block: int) -> Rect2:
    return Rect2(Vector2(256 * block, 0), Vector2(256, 384))

func _paint_action(column: int) -> void:
    var frame := int(facing) * player_sprite.hframes + column
    player_sprite.texture = ACTION_POSE_TEXTURE
    player_sprite.region_enabled = true
    player_sprite.region_rect = _block_region(_pose_block)
    player_sprite.frame = frame
    if _tool_block >= 0:
        tool_overlay.region_enabled = true
        tool_overlay.region_rect = _block_region(_tool_block)
        tool_overlay.frame = frame
        tool_overlay.visible = true
    else:
        tool_overlay.visible = false
        tool_overlay.region_enabled = false

func _physics_process(delta: float) -> void:
    if _pose_block >= 0:
        _action_seconds += delta
        var column := int(_action_seconds * ACTION_FPS + ACTION_FRAME_EPSILON)
        # The completion tick repaints idle and returns before movement resumes.
        if column >= ACTION_COLUMNS:
            cancel_action()
        else:
            _paint_action(column)
        refresh_target()
        return
    if not _input_enabled:
        velocity = Vector2.ZERO
        refresh_target()
        return
    var input_vector := Input.get_vector("move_left", "move_right", "move_up", "move_down")
    facing = WorldMath.facing_for_input(input_vector, facing)
    velocity = input_vector * WorldContract.MOVE_SPEED
    move_and_slide()
    if get_real_velocity().length() > 1.0:
        _rest_seconds = 0.0
    else:
        _rest_seconds += delta
    _update_visuals(delta, _rest_seconds < WALK_GRACE_SECONDS)
    refresh_target()

func _update_visuals(delta: float = 0.0, moving: bool = false) -> void:
    if not moving:
        _walk_seconds = 0.0
        player_sprite.frame = int(facing) * player_sprite.hframes
        return
    var column: int = WALK_CYCLE[int(_walk_seconds * WALK_FPS) % WALK_CYCLE.size()]
    _walk_seconds += delta
    player_sprite.frame = int(facing) * player_sprite.hframes + column

## Recomputes and paints the raw target diamond from the current pose.
func refresh_target() -> void:
    if target_highlight == null:
        return

    var target_cell: Variant = current_target_cell() if highlight_enabled else null
    if target_cell == null:
        target_highlight.points = PackedVector2Array()
        target_highlight.visible = false
        return

    target_highlight.points = WorldMath.cell_diamond(target_cell)
    target_highlight.visible = true
