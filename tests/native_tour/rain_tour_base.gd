extends SceneTree
## Shared runner helpers for the HPA-860 native macOS rain tours.
##
## Requires PHOENIX_SAVE_PATH and PHOENIX_SETTINGS_PATH to be set to isolated
## non-default files before launching the live app. Drives real input events
## (including truck travel and passive clock ticking; does not write saves) and
## inspects live scene-tree state via WorldShell/GameHud/GameSession seams.

const APP_SCENE := preload("res://scenes/app/app.tscn")
## The longest hop `_walk_line_to_grid()` aims at, in grid cells.
const WALK_STEP_CELLS := 1.0
## `_walk_to_grid()` counts as arrived within this many world px on each axis
## (and presses keys only while farther than this less 2 px). That can leave
## the farmer about a third of a cell off the aim, so `_walk_line_to_grid()`
## ends on the tighter one: E at a door or truck needs the farmer within 14 px
## of its contact slice.
const WALK_ARRIVE_PX := 8.0
const WALK_PRECISE_ARRIVE_PX := 3.0

var _app: Node
var _world: WorldShell
var _failures: Array[String] = []
var _first_layer_id: int = 0

func _boot_app() -> bool:
	if not _require_isolated_paths():
		_finish()
		return false
	# Keep the game window unoccludable: an occluded macOS window stops
	# drawing and every later capture would silently return a stale frame.
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	_app = APP_SCENE.instantiate()
	_app.name = "App"
	root.add_child.call_deferred(_app)
	return true

func _require_isolated_paths() -> bool:
	var save_path := OS.get_environment("PHOENIX_SAVE_PATH")
	var settings_path := OS.get_environment("PHOENIX_SETTINGS_PATH")
	var default_save := ProjectSettings.globalize_path(SaveRepository.DEFAULT_PATH).simplify_path()
	var default_settings := ProjectSettings.globalize_path(UiSettings.DEFAULT_PATH).simplify_path()
	if save_path.is_empty() or ProjectSettings.globalize_path(save_path).simplify_path() == default_save:
		_failures.append("PHOENIX_SAVE_PATH must point to an isolated non-default save file")
	if settings_path.is_empty() or ProjectSettings.globalize_path(settings_path).simplify_path() == default_settings:
		_failures.append(
			"PHOENIX_SETTINGS_PATH must point to an isolated non-default settings file"
		)
	return _failures.is_empty()

func _log(message: String) -> void:
	print("TOUR|", message)

func _frames(n: int) -> void:
	for index in n:
		await process_frame

func _stand_facing(
	target_cell: Vector2i, facing: WorldMath.Facing, cell_offset: Vector2
) -> Vector2:
	var offset: Vector2i = WorldMath.TARGET_OFFSETS[facing]
	return Vector2(target_cell - offset) + cell_offset

## E at a truck needs the farmer within 14 px of its one-cell footprint and
## facing it: stop 0.22 cells off the side face that `facing` (RIGHT or LEFT)
## looks at, so the walk-in ends 6 px from the truck.
## The 0.72/0.28 along the face keep the facing probe inside the truck's own
## cell, so its raw target is the truck too.
func _truck_stand(truck_cell: Vector2i, facing: WorldMath.Facing) -> Vector2:
	if facing == WorldMath.Facing.RIGHT:
		return Vector2(truck_cell) + Vector2(-0.22, 0.72)
	return Vector2(truck_cell) + Vector2(1.22, 0.28)

func _live_rain_layer() -> RainLayer:
	if _world == null:
		return null
	return _world.get_node_or_null("RainLayer") as RainLayer

func _check_rain_layer(phase: String, expect_falling: bool) -> int:
	var live_rain := _live_rain_layer()
	if live_rain == null:
		_failures.append("%s: World/RainLayer missing from scene tree" % phase)
		return 0
	if live_rain != _world.rain_layer:
		_failures.append("%s: World/RainLayer differs from cached world.rain_layer" % phase)
	if not live_rain.is_inside_tree():
		_failures.append("%s: RainLayer is not inside scene tree" % phase)
	if not live_rain.visible or not live_rain.is_visible_in_tree():
		_failures.append("%s: RainLayer is not visible in tree" % phase)
	var falling := live_rain.is_rain_falling()
	if falling != expect_falling:
		_failures.append("%s: rain_falling=%s expected %s" % [phase, str(falling), str(expect_falling)])
	if live_rain.is_processing() != expect_falling:
		_failures.append(
			"%s: rain_processing=%s expected %s"
			% [phase, str(live_rain.is_processing()), str(expect_falling)]
		)
	var layer_id := live_rain.get_instance_id()
	if _first_layer_id == 0:
		_first_layer_id = layer_id
	elif layer_id != _first_layer_id:
		_failures.append(
			"%s: rain layer instance changed %d -> %d" % [phase, _first_layer_id, layer_id]
		)
	return layer_id

func _title_continue() -> void:
	var title := _app.get_node("TitleScreen")
	var waited := 0.0
	while not bool(title._continue_available) and waited < 15.0:
		await _frames(10)
		waited += 0.3
	if not bool(title._continue_available):
		_failures.append("title: Continue never became available")
		_finish()
		return
	_log("title continue available; selection=%s" % str(title.selected_action()))
	if str(title.selected_action()) != "continue":
		await _key(KEY_S)  # move_down selects Continue
		await _frames(10)
		_log("title selection=%s" % str(title.selected_action()))
		if str(title.selected_action()) != "continue":
			_failures.append("title: Continue not selected")
			_finish()
			return
	await _key(KEY_ENTER)

func _wait_world() -> void:
	var waited := 0.0
	while waited < 20.0:
		var world := _app.get_node_or_null("World") as WorldShell
		if world != null and world.farm_view != null:
			_world = world
			_log("world ready; weather=%s" % str(_session_weather()))
			return
		await _frames(10)
		waited += 0.3
	_failures.append("world never became ready")
	_finish()

func _session_weather() -> String:
	return str(_world._session.snapshot()["weather"])

func _wait_map_location(farm_expected: bool) -> bool:
	var waited := 0.0
	var on_farm := true
	while waited < 30.0:
		on_farm = _world.farm_view != null
		if on_farm == farm_expected and not _world.hud.has_blocking_modal():
			var live_rain := _live_rain_layer()
			var layer_id := live_rain.get_instance_id() if live_rain != null else 0
			_log("map swapped; farm=%s rain_layer_id=%d" % [str(on_farm), layer_id])
			return true
		await _frames(1)
		waited += 1.0 / 60.0
	_log("swap-poll timeout: on_farm=" + str(on_farm)
		+ " blocking=" + str(_world.hud.has_blocking_modal()))
	_failures.append("map swap to %s timed out" % ("farm" if farm_expected else "town"))
	return false

func _walk_to_grid(grid_target: Vector2, arrive_px: float = WALK_ARRIVE_PX, settle: bool = true) -> void:
	var world_target := WorldMath.grid_to_world(grid_target)
	var elapsed := 0.0
	while elapsed < 30.0:
		var position: Vector2 = _world.player.global_position
		var delta := world_target - position
		if absf(delta.x) < arrive_px and absf(delta.y) < arrive_px:
			break
		_press_movement(delta, arrive_px - 2.0)
		await process_frame
		elapsed += 1.0 / 60.0
	if not settle:
		return
	_release_all()
	await _frames(5)
	var final_delta := world_target - _world.player.global_position
	_log("walk done grid=%s target=%s" % [
		str(WorldMath.world_to_grid(_world.player.global_position)), str(grid_target),
	])
	if absf(final_delta.x) >= arrive_px or absf(final_delta.y) >= arrive_px:
		_failures.append("walk to %s did not arrive; final grid=%s" % [
			str(grid_target),
			str(WorldMath.world_to_grid(_world.player.global_position)),
		])

## Walks the straight grid line from the farmer's position to `grid_target` as
## waypoints at most WALK_STEP_CELLS apart, each through `_walk_to_grid()`.
## One long hop presses screen keys, so it runs a 45 degree screen line, which
## is a 1:3 slope on the grid and drifts off an axis-aligned road; re-aiming
## every cell keeps the drift under one cell, and the last hop ends within
## WALK_PRECISE_ARRIVE_PX of `grid_target`. The keys stay held between hops,
## so the farmer walks on without a stop; only the last hop releases, settles
## and checks the arrival. `on_mid_step` fires (keys released, up to five
## times) at the first waypoint after roughly 2 s, 4 s... of the walk.
func _walk_line_to_grid(grid_target: Vector2, on_mid_step: Callable = Callable()) -> void:
	var start := WorldMath.world_to_grid(_world.player.global_position)
	var steps := maxi(1, ceili(start.distance_to(grid_target) / WALK_STEP_CELLS))
	var first_frame := Engine.get_process_frames()
	var captured := 0
	for step in range(1, steps + 1):
		var last := step == steps
		await _walk_to_grid(
			start.lerp(grid_target, float(step) / steps),
			WALK_PRECISE_ARRIVE_PX if last else WALK_ARRIVE_PX,
			last,
		)
		var walked := float(Engine.get_process_frames() - first_frame) / 60.0
		if on_mid_step.is_valid() and not last and captured < 5 and walked > 2.0 + 2.0 * captured:
			captured += 1
			_release_all()
			await on_mid_step.call(captured)

func _press_movement(delta: Vector2, dead_zone: float) -> void:
	_set_action("move_right", delta.x > dead_zone)
	_set_action("move_left", delta.x < -dead_zone)
	_set_action("move_down", delta.y > dead_zone)
	_set_action("move_up", delta.y < -dead_zone)

func _set_action(action: String, want: bool) -> void:
	if want:
		Input.action_press(action)
	else:
		Input.action_release(action)

func _release_all() -> void:
	for action in ["move_right", "move_left", "move_up", "move_down"]:
		Input.action_release(action)

func _face(action: String, expected_facing: int) -> void:
	# Press-poll: a short blind press can fall between physics ticks at high
	# refresh rates; hold until the controller reports the expected facing.
	Input.action_press(action)
	var waited := 0
	while int(_world.player.facing) != expected_facing and waited < 60:
		await _frames(1)
		waited += 1
		if waited % 10 == 0:
			Input.action_release(action)
			await _frames(1)
			Input.action_press(action)
	Input.action_release(action)
	await _frames(2)
	_log("face %s -> facing=%d (want %d)" % [action, int(_world.player.facing), expected_facing])
	if int(_world.player.facing) != expected_facing:
		_failures.append("face failed: %s want %d got %d" % [action, expected_facing, int(_world.player.facing)])

func _key(keycode: Key) -> void:
	# Built-in actions (ui_accept/ui_cancel) bind by keycode; project actions
	# bind by physical keycode — set both so every action matches.
	if keycode == KEY_E and _world != null:
		_log("E-press target=" + str(_world.player.current_target_cell())
			+ " facing=" + str(_world.player.facing)
			+ " grid=" + str(WorldMath.world_to_grid(_world.player.global_position))
			+ " gated=" + str(not _world._world_input_enabled))
	var press := InputEventKey.new()
	press.keycode = keycode
	press.physical_keycode = keycode
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(4)
	if keycode == KEY_E and _world != null:
		_log("E-after toast='" + _world.hud.toast_text() + "' location_snapshot="
			+ str(_world._session.snapshot()["location"]))
	var release := InputEventKey.new()
	release.keycode = keycode
	release.physical_keycode = keycode
	release.pressed = false
	Input.parse_input_event(release)
	await _frames(4)

func _interact() -> void:
	await _key(KEY_E)

## E at a truck opens the destination card (HPA-1273); Enter drives to its
## first other place, which is town from the farm and the farm from town.
func _drive_truck() -> void:
	await _interact()
	await _key(KEY_ENTER)

func _close_modals() -> void:
	var waited := 0.0
	while _world.hud.has_blocking_modal() and waited < 4.0:
		await _key(KEY_ESCAPE)
		await _frames(10)
		waited += 0.5
	_log("modals closed blocking=%s" % str(_world.hud.has_blocking_modal()))

func _finish(label: String = "tour") -> void:
	if _failures.is_empty():
		_log("DONE clean %s" % label)
		quit(0)
	else:
		for failure in _failures:
			_log("FAIL %s" % failure)
		_log("DONE with %d failures %s" % [_failures.size(), label])
		quit(2)
