extends GutTest

## HPA-1276 farmer action poses: play_action() swaps the body onto a 256x384
## block of the action sheet and mirrors the frame index onto the hidden
## ToolOverlay, advancing one 64x96 column every 1/12 s of physics time while
## movement and facing freeze. Completion or cancel restores the walk sheet.

const PLAYER_SCENE := "res://scenes/player/player.tscn"
const MAP_SIZE := Vector2i(48, 40)
const ACTIONS_TEXTURE_PATH := "res://assets/sprites/player-actions-2x.png"
const TOOLS_TEXTURE_PATH := "res://assets/sprites/tool-overlays-2x.png"
const WALK_TEXTURE_PATH := "res://assets/sprites/player-walk-2x.png"

## Design "Presentation contract", transcribed: [pose block, tool block].
## Pose blocks: Swing 0, Pour 1, Crouch 2. Tool blocks: hoe 0, axe 1,
## pickaxe 2, can 3; -1 means bare hands (no overlay).
const EXPECTED_POSES := {
	GameRules.FarmingAction.HOE: [0, 0],
	GameRules.FarmingAction.SEEDS: [2, -1],
	GameRules.FarmingAction.WATERING_CAN: [1, 3],
	GameRules.FarmingAction.HANDS: [2, -1],
	GameRules.FarmingAction.CHOP: [0, 1],
	GameRules.FarmingAction.MINE: [0, 2],
	GameRules.FarmingAction.CUT: [2, -1],
	GameRules.FarmingAction.DIG: [2, -1],
}
const FACINGS := [
	WorldMath.Facing.UP,
	WorldMath.Facing.RIGHT,
	WorldMath.Facing.DOWN,
	WorldMath.Facing.LEFT,
]

func before_each() -> void:
	_release_movement_actions()

func after_each() -> void:
	_release_movement_actions()

func _release_movement_actions() -> void:
	for action in ["move_up", "move_right", "move_down", "move_left"]:
		Input.action_release(action)

func _player() -> PlayerController:
	var packed := load(PLAYER_SCENE) as PackedScene
	assert_not_null(packed)
	if packed == null:
		return null
	var player := packed.instantiate() as PlayerController
	assert_not_null(player)
	if player == null:
		return null
	add_child_autoqfree(player)
	player.enter_map(Vector2(10, 10), WorldMath.map_camera_bounds(MAP_SIZE), MAP_SIZE)
	return player

## One deterministic physics delta, driven synchronously: the pose clock is
## elapsed physics time, so this is the same advance the engine tick performs.
func _tick(player: PlayerController) -> void:
	player._physics_process(1.0 / Engine.physics_ticks_per_second)

func _assert_pose(
	player: PlayerController,
	pose_block: int,
	tool_block: int,
	facing: int,
	column: int
) -> void:
	var sprite := player.player_sprite
	var overlay := player.tool_overlay
	var frame := facing * sprite.hframes + column
	assert_true(player.is_action_playing(), "a pose is playing")
	assert_true(sprite.region_enabled, "the body shows a sheet region while posing")
	assert_eq(
		sprite.region_rect,
		Rect2(256 * pose_block, 0, 256, 384),
		"body region selects the %d pose block" % pose_block
	)
	assert_eq(sprite.hframes, 4, "hframes stays 4 inside the block")
	assert_eq(sprite.vframes, 4, "vframes stays 4 inside the block")
	assert_eq(
		sprite.region_rect.size / Vector2(sprite.hframes, sprite.vframes),
		Vector2(64, 96),
		"each block is a 4x4 grid of 64x96 frames"
	)
	assert_eq(sprite.frame, frame, "body frame = facing * 4 + column")
	assert_eq(
		sprite.texture.resource_path,
		ACTIONS_TEXTURE_PATH,
		"the body swaps onto the action sheet"
	)
	if tool_block < 0:
		assert_false(overlay.visible, "a bare-hands pose hides the tool overlay")
	else:
		assert_true(overlay.visible, "a tool pose shows the overlay")
		assert_eq(
			overlay.region_rect,
			Rect2(256 * tool_block, 0, 256, 384),
			"overlay region selects the %d tool block" % tool_block
		)
		assert_eq(overlay.hframes, 4)
		assert_eq(overlay.vframes, 4)
		assert_eq(
			overlay.region_rect.size / Vector2(overlay.hframes, overlay.vframes),
			Vector2(64, 96)
		)
		assert_eq(overlay.frame, frame, "overlay shares the body frame index")
		assert_eq(
			overlay.texture.resource_path,
			TOOLS_TEXTURE_PATH,
			"the overlay uses the tool sheet"
		)

func _assert_idle(player: PlayerController, facing: int) -> void:
	var sprite := player.player_sprite
	assert_false(player.is_action_playing(), "no pose is playing")
	assert_eq(
		sprite.texture.resource_path,
		WALK_TEXTURE_PATH,
		"idle restores the walk sheet"
	)
	assert_false(sprite.region_enabled, "idle disables the sheet region")
	assert_eq(sprite.frame, facing * sprite.hframes, "idle paints column 0")
	assert_false(player.tool_overlay.visible, "idle hides the tool overlay")
	assert_false(player.tool_overlay.region_enabled, "idle clears the overlay region")

func test_action_mapping_covers_every_farming_action_facing_and_column() -> void:
	var player := _player()
	if player == null:
		return
	# Deterministic columns without real-time waits: the pose clock only reads
	# the physics delta, so drive it directly.
	player.set_physics_process(false)
	var ticks_per_column := Engine.physics_ticks_per_second / 12
	for action in GameRules.FarmingAction.values():
		var expected: Array = EXPECTED_POSES.get(action, [])
		assert_false(
			expected.is_empty(),
			"the spec table covers FarmingAction %d" % action
		)
		if expected.is_empty():
			continue
		for facing in FACINGS:
			player.play_action(action, facing)
			_assert_pose(player, expected[0], expected[1], facing, 0)
			for column in range(1, 4):
				for _i in ticks_per_column:
					_tick(player)
				_assert_pose(player, expected[0], expected[1], facing, column)
			for _i in ticks_per_column:
				_tick(player)
			assert_false(
				player.is_action_playing(),
				"action %d facing %d finishes after four columns" % [action, facing]
			)
			_assert_idle(player, facing)

func test_pose_advances_one_column_every_fifth_physics_tick() -> void:
	var player := _player()
	if player == null:
		return
	player.set_physics_process(false)
	var ticks_per_column := Engine.physics_ticks_per_second / 12
	player.play_action(GameRules.FarmingAction.HOE, WorldMath.Facing.DOWN)
	_assert_pose(player, 0, 0, int(WorldMath.Facing.DOWN), 0)

	# Column 0 holds for its full 1/12 s before the first advance.
	for _i in ticks_per_column - 1:
		_tick(player)
	_assert_pose(player, 0, 0, int(WorldMath.Facing.DOWN), 0)
	for column in range(1, 4):
		for _i in ticks_per_column:
			_tick(player)
		_assert_pose(player, 0, 0, int(WorldMath.Facing.DOWN), column)
	# Nineteen ticks in, column 3 still plays; the twentieth completes the
	# ~0.333 s pose and restores idle.
	_tick(player)
	assert_false(player.is_action_playing(), "four columns at 12 fps is ~0.333 s")
	_assert_idle(player, int(WorldMath.Facing.DOWN))

func test_pose_freezes_movement_facing_and_ground_position() -> void:
	var player := _player()
	if player == null:
		return
	var spot := player.global_position
	player.play_action(GameRules.FarmingAction.CHOP, WorldMath.Facing.RIGHT)
	assert_eq(player.facing, WorldMath.Facing.RIGHT)
	Input.action_press("move_down")
	# Ten real physics frames sit mid-pose: input must change nothing.
	for _i in 10:
		await get_tree().physics_frame
		assert_eq(player.velocity, Vector2.ZERO, "the pose zeroes velocity")
		assert_true(
			player.global_position.distance_to(spot) <= 0.0001,
			"the pose pins the ground position"
		)
		assert_eq(player.facing, WorldMath.Facing.RIGHT, "the pose freezes facing")
	assert_true(player.is_action_playing())

	# Fifteen more frames carry past the ~0.333 s pose; held input resumes.
	for _i in 15:
		await get_tree().physics_frame
	assert_false(player.is_action_playing())
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(
		player.global_position.distance_to(spot) > 0.01,
		"movement resumes after the pose"
	)
	assert_eq(player.facing, WorldMath.Facing.DOWN, "facing follows input again")
	_release_movement_actions()

func test_pose_completion_restores_idle_then_walk_resumes() -> void:
	var player := _player()
	if player == null:
		return
	player.play_action(GameRules.FarmingAction.WATERING_CAN, WorldMath.Facing.LEFT)
	# Comfortably past the ~0.333 s pose.
	for _i in 25:
		await get_tree().physics_frame
	_assert_idle(player, int(WorldMath.Facing.LEFT))

	# Standing still keeps the idle column; real input walks again.
	for _i in 3:
		await get_tree().physics_frame
	_assert_idle(player, int(WorldMath.Facing.LEFT))
	Input.action_press("move_up")
	for _i in 2:
		await get_tree().physics_frame
	var row := int(WorldMath.Facing.UP) * 4
	assert_gt(player.player_sprite.frame, row, "walking resumes on a stride column")
	assert_lt(player.player_sprite.frame, row + 4)
	_release_movement_actions()

func test_repeated_input_enable_does_not_restart_the_pose() -> void:
	var player := _player()
	if player == null:
		return
	player.set_physics_process(false)
	var ticks_per_column := Engine.physics_ticks_per_second / 12
	player.play_action(GameRules.FarmingAction.HOE, WorldMath.Facing.DOWN)
	for _i in ticks_per_column * 2:
		_tick(player)
	_assert_pose(player, 0, 0, int(WorldMath.Facing.DOWN), 2)

	player.set_input_enabled(true)
	player.set_input_enabled(true)
	_assert_pose(player, 0, 0, int(WorldMath.Facing.DOWN), 2)
	for _i in ticks_per_column:
		_tick(player)
	_assert_pose(player, 0, 0, int(WorldMath.Facing.DOWN), 3)
	for _i in ticks_per_column:
		_tick(player)
	assert_false(player.is_action_playing())
	_assert_idle(player, int(WorldMath.Facing.DOWN))

func test_disabling_input_cancels_the_pose() -> void:
	var player := _player()
	if player == null:
		return
	player.set_physics_process(false)
	var ticks_per_column := Engine.physics_ticks_per_second / 12
	player.play_action(GameRules.FarmingAction.HOE, WorldMath.Facing.DOWN)
	for _i in ticks_per_column:
		_tick(player)
	_assert_pose(player, 0, 0, int(WorldMath.Facing.DOWN), 1)

	player.set_input_enabled(false)
	assert_false(player.is_action_playing())
	_assert_idle(player, int(WorldMath.Facing.DOWN))
	for _i in ticks_per_column * 2:
		_tick(player)
	assert_false(player.is_action_playing(), "the cancelled pose stays cleared")
	_assert_idle(player, int(WorldMath.Facing.DOWN))

	player.set_input_enabled(true)
	for _i in 2:
		_tick(player)
	assert_false(player.is_action_playing(), "re-enabling does not resurrect the pose")

func test_enter_map_cancels_the_pose_and_resets_facing_down() -> void:
	var player := _player()
	if player == null:
		return
	player.set_physics_process(false)
	var ticks_per_column := Engine.physics_ticks_per_second / 12
	player.play_action(GameRules.FarmingAction.HOE, WorldMath.Facing.LEFT)
	for _i in ticks_per_column:
		_tick(player)
	assert_true(player.is_action_playing())

	player.enter_map(Vector2(20, 20), WorldMath.map_camera_bounds(MAP_SIZE), MAP_SIZE)
	assert_false(player.is_action_playing())
	assert_eq(player.facing, WorldMath.Facing.DOWN, "map entry still faces DOWN")
	_assert_idle(player, int(WorldMath.Facing.DOWN))
	assert_eq(player.global_position, WorldMath.grid_to_world(Vector2(20, 20)))

func test_restart_from_tool_to_bare_hands_clears_overlay_region() -> void:
	var player := _player()
	if player == null:
		return
	player.play_action(GameRules.FarmingAction.HOE, WorldMath.Facing.DOWN)
	assert_true(player.tool_overlay.region_enabled, "the tool pose enables the overlay region")

	player.play_action(GameRules.FarmingAction.SEEDS, WorldMath.Facing.DOWN)

	assert_false(player.tool_overlay.visible, "the bare-hands pose hides the overlay")
	assert_false(
		player.tool_overlay.region_enabled,
		"the bare-hands pose clears the stale tool region"
	)

func test_play_action_assigns_the_given_facing() -> void:
	var player := _player()
	if player == null:
		return
	player.facing = WorldMath.Facing.RIGHT
	player.play_action(GameRules.FarmingAction.SEEDS, WorldMath.Facing.LEFT)
	assert_eq(
		player.facing,
		WorldMath.Facing.LEFT,
		"one facing field, no separate pose facing"
	)
	_assert_pose(player, 2, -1, int(WorldMath.Facing.LEFT), 0)
	var expected_target: Variant = WorldMath.target_cell(
		WorldMath.world_to_grid(player.global_position),
		WorldMath.Facing.LEFT,
		MAP_SIZE
	)
	assert_eq(
		player.current_target_cell(),
		expected_target,
		"the target probe reads the same facing"
	)

func test_cancel_action_restores_idle() -> void:
	var player := _player()
	if player == null:
		return
	player.set_physics_process(false)
	var ticks_per_column := Engine.physics_ticks_per_second / 12
	player.play_action(GameRules.FarmingAction.MINE, WorldMath.Facing.UP)
	for _i in ticks_per_column:
		_tick(player)
	_assert_pose(player, 0, 2, int(WorldMath.Facing.UP), 1)

	player.cancel_action()
	assert_false(player.is_action_playing())
	_assert_idle(player, int(WorldMath.Facing.UP))
	player.cancel_action()
	assert_false(player.is_action_playing(), "cancel is idempotent")

func test_tool_overlay_matches_the_body_sprite_transform() -> void:
	var player := _player()
	if player == null:
		return
	var sprite := player.player_sprite
	var overlay := player.tool_overlay
	assert_eq(overlay.position, sprite.position)
	assert_eq(overlay.offset, sprite.offset)
	assert_eq(overlay.scale, sprite.scale)
	assert_eq(overlay.texture_filter, sprite.texture_filter)
	assert_false(overlay.visible, "the overlay stays hidden while idle")
	assert_false(overlay.region_enabled)

	player.play_action(GameRules.FarmingAction.HOE, WorldMath.Facing.DOWN)
	assert_true(overlay.visible)
	assert_eq(overlay.frame, sprite.frame, "overlay mirrors the body frame")
	player.cancel_action()
