# Real e2e gameplay: drive the live app through onboarding, a full Day 1
# farm loop, the shop, and real keyboard movement. The player is positioned
# remotely (grid -> projected pixels) so each command targets a known cell.
extends GdUnitE2ETestSuite

const WORLD := "/root/AppRoot/World"
const GAME_HUD := WORLD + "/GameHud"
const HUD := GAME_HUD + "/HudRoot"
const CHROME := HUD + "/Chrome"
const DAY := CHROME + "/ClockCard/Row/Date/Day"
const STAMINA := CHROME + "/Stamina/Row/Numbers/Value"
const PLAYER := WORLD + "/%Player"
const UP := WorldMath.Facing.UP
const RIGHT := WorldMath.Facing.RIGHT
const LEFT := WorldMath.Facing.LEFT
const DOWN := WorldMath.Facing.DOWN
const MONEY := CHROME + "/Wallet/Money/Value"
const SEED_SLOTS := HUD + "/SeedSlotRow"
const SEED_NAME := SEED_SLOTS + "/PickedLabel/Name"
const KUMO := HUD + "/KumoMartPanel"
const BAG := HUD + "/BagPanel"
const BAG_SCROLL := BAG + "/Center/PhoneFrame/Screen/Column/Content/Layout/Column/Stacks/Rows/Scroll"
const SHIPPING := HUD + "/ShippingPanel"
const MORNING := HUD + "/MorningSummaryPanel"
const SLEEP_CONFIRM := (
	HUD + "/SleepPanel/Center/PhoneFrame/Screen/Column/BottomBar/Rows/Footer/Row/Actions/Confirm"
)
const MORNING_ACKNOWLEDGE := (
	MORNING + "/Center/PhoneFrame/Screen/Column/BottomBar/Rows/Footer/Row/Actions/Acknowledge"
)

# Save path the child is told to write via PHOENIX_SAVE_PATH. Kept so the
# sleep test can assert the file actually exists, pinning the isolation
# seam in CI rather than relying on a one-off mtime check.
var _save_path := ""


func _start_new_game() -> Variant:
	var options := E2ELaunchOptions.new()
	options.scene_path = "res://scenes/app/app.tscn"
	var fps := OS.get_environment("PHOENIX_E2E_FIXED_FPS")
	if fps != "":
		options.extra_godot_args = PackedStringArray(["--fixed-fps", fps])
	# AppRoot reads PHOENIX_SAVE_PATH: point the child's overnight save at the
	# suite temp dir (user://tmp) instead of the developer's real save. The
	# child inherits this env at spawn, so unsetting after launch is safe.
	_save_path = create_temp_dir("phoenix-save-e2e") + "/save.json"
	# gdUnit's click_node coordinates are logical viewport coordinates. Keep
	# this fixture windowed so the 1920x1080 window matches the base viewport
	# 1:1 (CI's xvfb screen is 1920x1080, so the window never shrinks).
	var settings_path := create_temp_dir("phoenix-settings-e2e") + "/settings.cfg"
	var settings := ConfigFile.new()
	settings.set_value("ui", "fullscreen", false)
	# The HUD asserts English copy ("Mon 1 Mar"); pin the language so a ja or
	# zh_TW OS locale does not pick a translation.
	settings.set_value("ui", "language", "en")
	assert_int(settings.save(settings_path)).is_equal(OK)
	OS.set_environment("PHOENIX_SAVE_PATH", _save_path)
	OS.set_environment("PHOENIX_SETTINGS_PATH", settings_path)
	var game := await launch_game(options)
	OS.unset_environment("PHOENIX_SAVE_PATH")
	OS.unset_environment("PHOENIX_SETTINGS_PATH")
	if game == null or is_failure():
		return null
	assert_bool(
		await game.click_node("/root/AppRoot/TitleScreen/Menu/NewGame")
	).is_true()
	assert_bool(await game.input_action("ui_cancel", true)).is_true()
	assert_bool(await game.input_action("ui_cancel", false)).is_true()
	assert_bool(await game.wait_for_property(DAY, "text", "Mon 1 Mar", 10.0)).is_true()
	return game


# The stamina pill shows "N / 20"; its Value label carries N.
func _assert_stamina(game, expected: int) -> void:
	assert_bool(
		await game.wait_for_property(STAMINA, "text", "%d" % expected, 5.0)
	).is_true()


# Stand at a grid position with a facing so current_target_cell() resolves
# to the cell we want (from a cell centre, facing UP targets cell + (-1, -1)).
func _stand(game, grid: Vector2, facing: int) -> void:
	assert_bool(
		await game.set_property(PLAYER, "global_position", WorldMath.grid_to_world(grid))
	).is_true()
	assert_bool(await game.set_property(PLAYER, "facing", facing)).is_true()


# Stand one cell off a WorldContract target opposite its facing offset (the
# same derivation as the integration suite's _place_target) so the target
# resolves to the contract cell. No literal stand positions.
func _stand_at_target(game, target: Vector2i, facing: int) -> void:
	var offset: Vector2i = WorldMath.TARGET_OFFSETS[facing]
	await _stand(game, Vector2(target - offset) + Vector2(0.5, 0.5), facing)
	assert_that(await game.call_method(PLAYER, "current_target_cell")).is_equal(target)


# HPA-1275: E at the farm door walks into the farmhouse; E at its door walks
# back out. Both stands are physical contacts at the wall's foot, and the
# futon's stand is the cell below its south edge, facing it.
func _go_inside(game) -> void:
	await _stand_at_target(game, WorldContract.HOUSE_DOOR_CELL, UP)
	await _tap_key(game, KEY_E)
	assert_bool(await game.wait_for_node(WORLD + "/HouseMap", 5.0)).is_true()


func _go_outside(game) -> void:
	await _stand(game, Vector2(HouseContract.DOOR_CELL) + Vector2(0.5, 0.3), UP)
	await _tap_key(game, KEY_E)
	assert_bool(await game.wait_for_node(WORLD + "/FarmMap", 5.0)).is_true()


func _stand_at_futon(game) -> void:
	await _stand(game, Vector2(HouseContract.BED_CELL) + Vector2(0.5, 1.3), UP)
	assert_that(await game.call_method(PLAYER, "current_target_cell")).is_equal(HouseContract.BED_CELL)


func _soil_path(cell: Vector2i) -> String:
	return WORLD + "/FarmMap/FarmSoil/Soil_%d_%d" % [cell.x, cell.y]


func _crop_path(cell: Vector2i) -> String:
	return WORLD + "/FarmMap/Entities/FarmCrop_%d_%d" % [cell.x, cell.y]


func _slot_count(slot_number: int) -> String:
	return SEED_SLOTS + "/Slot%d/CountPill/Label" % slot_number


func _tap_key(game, keycode: Key, physical := true) -> void:
	assert_bool(await game.input_key(keycode, true, physical)).is_true()
	assert_bool(await game.input_key(keycode, false, physical)).is_true()


## HPA-1273: the truck card is open; a real Enter drives its selected
## (first) destination.
func _drive_from_card(game) -> void:
	assert_bool(
		await game.wait_for_property(HUD + "/TruckPanel", "visible", true, 5.0)
	).is_true()
	await _tap_key(game, KEY_ENTER, false)


# HPA-1276: a use_action press landing while the farmer's pose still plays
# is dropped silently by WorldShell's pose lock, so every real-input tap must
# first wait the previous pose out. The five-second bound is CI/xvfb dilation
# margin, not gameplay timing; a stuck pose still fails instead of hanging.
func _wait_for_pose_idle(game, timeout := 5.0) -> bool:
	var playing: Variant = await _wait_for_call_value(
		game, PLAYER, "is_action_playing", false, timeout
	)
	return playing == false


# Successes raise no HUD text (only refusals toast), so each caller asserts
# the world change itself; a refusal toast here means the action failed.
# Transport errors surface via is_failure().
func _use_action(game) -> void:
	var idle := await _wait_for_pose_idle(game)
	assert_bool(idle).is_true()
	if not idle:
		return
	await _tap_key(game, KEY_SPACE)
	if is_failure():
		return
	assert_str(await game.call_method(GAME_HUD, "toast_text")).is_equal("")
	assert_bool(await _wait_for_pose_idle(game)).is_true()


# A held-row loop must not reposition while Space is down after a stuck pose:
# release the gesture before stopping the branch, then let the recorded
# assertion end the test without piling on unrelated input failures.
func _require_pose_idle_or_release(game) -> bool:
	var idle := await _wait_for_pose_idle(game)
	assert_bool(idle).is_true()
	if idle:
		return true
	assert_bool(await game.input_action("use_action", false)).is_true()
	return false


func _wait_for_call_value(game, path: String, method: String, expected: Variant, timeout := 5.0) -> Variant:
	var deadline_msec := Time.get_ticks_msec() + int(timeout * 1000.0)
	var value: Variant = null
	while true:
		var remaining_msec := deadline_msec - Time.get_ticks_msec()
		if remaining_msec <= 0:
			break
		var result = await game.send_command(
			"call_method",
			{"path": path, "method": method, "args": []},
			float(remaining_msec) / 1000.0,
		)
		if not result.ok:
			assert_bool(result.ok).is_true()
			return value
		if Time.get_ticks_msec() > deadline_msec:
			break
		value = result.value.get("result", null) if result.value is Dictionary else null
		if value == expected:
			return value
		await game.wait_seconds(0.1)
	return value


# Observer samples arrive deserialized back into Variants: a real position
# is a Vector2. Anything else — null, an {"_observe_error": ...} dict, a
# bare number — is not a position and must not count toward the stability
# comparison.
static func _observe_v2_position(value: Variant) -> bool:
	return value is Vector2


# Polls until a node leaves the tree (a picked-up piece is freed on rebuild).
func _wait_for_node_gone(game, path: String, timeout := 5.0) -> bool:
	var deadline_msec := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline_msec:
		if not await game.node_exists(path):
			return true
		await game.wait_seconds(0.1)
	return false


func _wait_travel_release(game) -> void:
	assert_bool(
		await _wait_for_call_value(game, GAME_HUD, "has_blocking_modal", false, 10.0)
	).is_false()


func test_day_one_town_trip_farming_loop_and_sleep() -> void:
	var game = await _start_new_game()
	if game == null or is_failure():
		return

	assert_bool(await game.set_property(WORLD, "clock_running", false)).is_true()
	var clock_path := CHROME + "/ClockCard/Row/Clock"
	var start_clock: String = await game.get_property(clock_path, "text")
	var start_parts := start_clock.split(":")
	var expected_clock := GameRules.format_time(
		start_parts[0].to_int() * 60 + start_parts[1].to_int() + 200
	)

	await _stand_at_target(game, WorldContract.TRUCK_CELL, RIGHT)
	assert_str(await game.call_method(GAME_HUD, "prompt_text")).is_equal(
		"[E] Kei truck"
	)
	# HPA-1273: E opens the truck card with Town first; Enter drives there.
	await _tap_key(game, KEY_E)
	await _drive_from_card(game)
	assert_bool(await game.wait_for_node(WORLD + "/TownMap", 5.0)).is_true()
	await _wait_travel_release(game)

	await _stand_at_target(game, TownContract.SHOP_CELL, UP)
	await _tap_key(game, KEY_E)
	if is_failure():
		return
	assert_bool(
		await game.wait_for_property(HUD + "/ShopPanel", "visible", true, 5.0)
	).is_true()
	assert_bool(await game.input_action("ui_accept", true)).is_true()
	assert_bool(await game.input_action("ui_accept", false)).is_true()
	assert_bool(
		await game.wait_for_property(
			CHROME + "/Wallet/Money/Value", "text", "¥13,000", 5.0
		)
	).is_true()
	assert_bool(await game.input_action("ui_cancel", true)).is_true()
	assert_bool(await game.input_action("ui_cancel", false)).is_true()
	assert_bool(
		await game.wait_for_property(HUD + "/ShopPanel", "visible", false, 5.0)
	).is_true()

	await _stand_at_target(game, TownContract.TRUCK_CELL, LEFT)
	assert_str(await game.call_method(GAME_HUD, "prompt_text")).is_equal(
		"[E] Kei truck"
	)
	await _tap_key(game, KEY_E)
	await _drive_from_card(game)
	assert_bool(await game.wait_for_node(WORLD + "/FarmMap", 5.0)).is_true()
	await _wait_travel_release(game)

	# Hoe, plant, and water a farm cell well outside the old 3x3 patch, from
	# its south-east. The farm view pre-creates all crop sprites hidden, so
	# visibility is the observable.
	var farm_cell: Vector2i = WorldContract.FARM_PATCH.position + Vector2i(4, 3)
	var soil_path := _soil_path(farm_cell)
	var crop_path := _crop_path(farm_cell)
	await _stand_at_target(game, farm_cell, UP)
	assert_bool(await game.get_property(soil_path, "visible")).is_false()
	await _use_action(game)
	assert_bool(await game.wait_for_property(soil_path, "visible", true, 5.0)).is_true()
	assert_bool(
		await game.get_property(crop_path + "/Sprite2D", "visible")
	).is_false()
	await _use_action(game)
	assert_bool(
		await game.wait_for_property(crop_path + "/Sprite2D", "visible", true, 5.0)
	).is_true()
	await _use_action(game)
	if is_failure():
		return
	assert_int(int(await game.get_property(soil_path, "frame"))).is_equal(1)
	await _assert_stamina(game, 14)

	var bought_cell: Vector2i = WorldContract.FARM_PATCH.position + Vector2i(2, 3)
	var bought_soil := _soil_path(bought_cell)
	var bought_crop := _crop_path(bought_cell)
	await _stand_at_target(game, bought_cell, UP)
	await _use_action(game)
	assert_bool(
		await game.wait_for_property(bought_soil, "visible", true, 5.0)
	).is_true()
	await _use_action(game)
	assert_bool(
		await game.wait_for_property(bought_crop + "/Sprite2D", "visible", true, 5.0)
	).is_true()
	await _use_action(game)
	if is_failure():
		return
	assert_int(int(await game.get_property(bought_soil, "frame"))).is_equal(1)
	assert_str(
		await game.get_property(_slot_count(1), "text")
	).is_equal("2")
	await _assert_stamina(game, 8)
	assert_bool(
		await game.wait_for_property(clock_path, "text", expected_clock, 5.0)
	).is_true()

	# Walk-free trip through the farm door to the futon: interact, confirm,
	# acknowledge.
	await _go_inside(game)
	await _stand_at_futon(game)
	await _tap_key(game, KEY_E)
	if is_failure():
		return
	assert_bool(
		await game.wait_for_property(HUD + "/SleepPanel", "visible", true, 5.0)
	).is_true()
	assert_bool(await game.click_node(
		HUD + "/SleepPanel/Center/PhoneFrame/Screen/Column/BottomBar/Rows/Footer/Row/Actions/Confirm"
	)).is_true()
	assert_bool(await game.wait_for_property(DAY, "text", "Tue 2 Mar", 10.0)).is_true()
	assert_bool(
		await game.wait_for_property(HUD + "/MorningSummaryPanel", "visible", true, 5.0)
	).is_true()
	# The overnight save landed (status resets once the summary is dismissed).
	assert_str(
		await game.call_method(HUD + "/MorningSummaryPanel", "save_status_text")
	).is_equal("Progress saved")
	# Pin the save-isolation seam: the child must have written the file at the
	# PHOENIX_SAVE_PATH we set, not the developer's real user://phoenix-save.json.
	# Parent and child share the same user:// root (same project), so this sees
	# the child's write. If AppRoot stops honoring the env override, this fails.
	assert_bool(FileAccess.file_exists(_save_path)).is_true()
	assert_bool(await game.click_node(
		HUD + "/MorningSummaryPanel/Center/PhoneFrame/Screen/Column/BottomBar/Rows/Footer/Row/Actions/Acknowledge"
	)).is_true()
	assert_bool(
		await game.wait_for_property(HUD + "/MorningSummaryPanel", "visible", false, 5.0)
	).is_true()
	await _assert_stamina(game, 20)


# Critical held-row flow: each real held gesture works one stage across a
# three-cell row. Stamina math:
# 3 x (3 + 1 + 2) = 18 of 20; all three starter seeds are spent.
func test_day_one_held_row_works_three_cells() -> void:
	var game = await _start_new_game()
	if game == null or is_failure():
		return

	# Row 0 of the patch: the UP stand cell (+1, +1) lands on row 1 inside
	# the patch, clear of the north fence.
	var origin: Vector2i = WorldContract.FARM_PATCH.position
	var cells: Array[Vector2i] = [
		origin, origin + Vector2i(1, 0), origin + Vector2i(2, 0),
	]
	var tail: Array[Vector2i] = [cells[1], cells[2]]
	# Generous multiple of the dwell: CI/xvfb jitter margin, not gameplay timing.
	var hold_wait := WorldShell.ACTION_HOLD_DWELL_SECONDS * 4.0

	# The first target applies on the press itself; this gesture stays Hoe-locked.
	await _stand_at_target(game, cells[0], UP)
	assert_bool(await game.input_action("use_action", true)).is_true()
	assert_bool(
		await game.wait_for_property(_soil_path(cells[0]), "visible", true, 5.0)
	).is_true()
	for cell in tail:
		# HPA-1276: let the current cell's pose finish before moving the
		# stand, while the Space hold stays down for the next dwell.
		if not await _require_pose_idle_or_release(game):
			return
		await _stand_at_target(game, cell, UP)
		assert_bool(await game.wait_seconds(hold_wait)).is_true()
		assert_bool(await game.get_property(_soil_path(cell), "visible")).is_true()
		assert_bool(
			await game.get_property(_crop_path(cell) + "/Sprite2D", "visible")
		).is_false()
	for cell in cells:
		assert_bool(
			await game.get_property(_crop_path(cell) + "/Sprite2D", "visible")
		).is_false()
	assert_bool(await game.input_action("use_action", false)).is_true()
	assert_bool(await _wait_for_pose_idle(game)).is_true()
	if is_failure():
		return

	# A fresh gesture plants the row.
	await _stand_at_target(game, cells[0], UP)
	assert_bool(await game.input_action("use_action", true)).is_true()
	assert_bool(
		await game.wait_for_property(
			_crop_path(cells[0]) + "/Sprite2D", "visible", true, 5.0
		)
	).is_true()
	for cell in tail:
		if not await _require_pose_idle_or_release(game):
			return
		await _stand_at_target(game, cell, UP)
		assert_bool(await game.wait_seconds(hold_wait)).is_true()
		assert_bool(
			await game.get_property(_crop_path(cell) + "/Sprite2D", "visible")
		).is_true()
	assert_bool(await game.input_action("use_action", false)).is_true()
	assert_bool(await _wait_for_pose_idle(game)).is_true()
	if is_failure():
		return

	# One more fresh held gesture waters the row.
	await _stand_at_target(game, cells[2], UP)
	assert_bool(await game.input_action("use_action", true)).is_true()
	for cell in [cells[1], cells[0]]:
		if not await _require_pose_idle_or_release(game):
			return
		await _stand_at_target(game, cell, UP)
		assert_bool(await game.wait_seconds(hold_wait)).is_true()
	assert_bool(await game.input_action("use_action", false)).is_true()
	assert_bool(await _wait_for_pose_idle(game)).is_true()
	if is_failure():
		return

	# Exactly one operation per cell: tilled watered soil and a standing crop.
	for cell in cells:
		assert_bool(await game.get_property(_soil_path(cell), "visible")).is_true()
		assert_int(int(await game.get_property(_soil_path(cell), "frame"))).is_equal(1)
		assert_bool(
			await game.get_property(_crop_path(cell) + "/Sprite2D", "visible")
		).is_true()
	assert_str(
		await game.get_property(_slot_count(1), "text")
	).is_equal("0")
	await _assert_stamina(game, 2)


func test_player_moves_with_real_input() -> void:
	var game = await _start_new_game()
	if game == null or is_failure():
		return

	var start_x: float = (await game.get_property(PLAYER, "global_position"))["x"]
	assert_bool(await game.input_action("move_left", true)).is_true()
	assert_bool(await game.wait_seconds(0.6)).is_true()
	assert_bool(await game.input_action("move_left", false)).is_true()
	var end_x: float = (await game.get_property(PLAYER, "global_position"))["x"]
	assert_float(end_x).is_less(start_x - 30.0)


func test_shop_purchase_updates_money() -> void:
	var game = await _start_new_game()
	if game == null or is_failure():
		return

	# Drive the farm truck to town through the real E interaction, then
	# target the authored shop cell.
	await _stand_at_target(game, WorldContract.TRUCK_CELL, RIGHT)
	await game.call_method(WORLD, "interact")
	await _drive_from_card(game)
	await _wait_travel_release(game)
	await _stand_at_target(game, TownContract.SHOP_CELL, UP)
	await game.call_method(WORLD, "interact")
	if is_failure():
		return
	assert_bool(
		await game.wait_for_property(HUD + "/ShopPanel", "visible", true, 5.0)
	).is_true()

	# The selected Turnip row defaults to one seed; Enter uses the real panel
	# request path and costs 20.
	assert_bool(await game.input_action("ui_accept", true)).is_true()
	assert_bool(await game.input_action("ui_accept", false)).is_true()
	assert_bool(
		await game.wait_for_property(CHROME + "/Wallet/Money/Value", "text", "¥13,000", 5.0)
	).is_true()
	assert_bool(await game.input_action("ui_cancel", true)).is_true()
	assert_bool(await game.input_action("ui_cancel", false)).is_true()
	assert_bool(
		await game.wait_for_property(HUD + "/ShopPanel", "visible", false, 5.0)
	).is_true()


# HPA-1273 with real keys: E at the farm truck, S then Enter picks the hills,
# a held Space works a boulder hit after hit until it is used up, and the
# stone lands in the Bag.
func test_hills_trip_works_a_boulder_with_held_space() -> void:
	var game = await _start_new_game()
	if game == null or is_failure():
		return
	var card := HUD + "/TruckPanel"
	await _stand_at_target(game, WorldContract.TRUCK_CELL, RIGHT)
	await _tap_key(game, KEY_E)
	assert_bool(await game.wait_for_property(card, "visible", true, 5.0)).is_true()
	# The clock runs live here, so only the destination half is pinned.
	assert_str(await game.call_method(card, "drive_text")).starts_with("Drive to town · arrive ")
	await _tap_key(game, KEY_S)
	assert_str(await game.call_method(card, "drive_text")).starts_with(
		"Drive to the hills · arrive "
	)
	await _tap_key(game, KEY_ENTER, false)
	await _wait_travel_release(game)
	assert_bool(await game.wait_for_node(WORLD + "/HillsMap", 5.0)).is_true()
	if is_failure():
		return

	# Against the boulder's face, like E: the probe passes the boulder, the
	# faced spot within reach answers.
	var boulder := Vector2i(20, 6)
	await _stand(game, Vector2(20.5, 7.25), UP)
	assert_str(
		await _wait_for_call_value(
			game, GAME_HUD, "prompt_text", "[Space] Mine stone · 2 stamina · hit 1 of 3"
		)
	).is_equal("[Space] Mine stone · 2 stamina · hit 1 of 3")
	assert_bool(await game.input_key(KEY_SPACE, true, true)).is_true()
	await _assert_stamina(game, GameRules.MAX_STAMINA - 6)
	assert_bool(await game.input_key(KEY_SPACE, false, true)).is_true()
	# HPA-1276: the third hit's pose outlives the release; let it finish
	# before the bag key and any reposition.
	assert_bool(await _wait_for_pose_idle(game)).is_true()
	assert_bool(
		await game.call_method(
			WORLD + "/HillsMap", "spot_shows_used_up", [HillsContract.spot_at(boulder)]
		)
	).is_true()
	assert_str(
		await _wait_for_call_value(game, GAME_HUD, "prompt_text", "Used up. Back in 4 nights.")
	).is_equal("Used up. Back in 4 nights.")
	await _assert_stamina(game, GameRules.MAX_STAMINA - 6)

	await _tap_key(game, KEY_I)
	assert_bool(await game.wait_for_property(BAG, "visible", true, 5.0)).is_true()
	assert_array(await _bag_stacks(game)).contains(["stone ×3"])


# One valid save seeded before launch: ¥25,500, unowned efficient can,
# intro acknowledged, and one tilled/planted/unwatered Turnip on the first
# contract farm cell. `bag_items` (item id -> count) is merged into the Bag.
func _seed_upgrade_save(
	path: String, extra_seeds: Dictionary = {}, bag_items: Dictionary = {}
) -> void:
	var session := GameSession.new(func() -> float: return 0.9)
	var seeded := session.state()
	seeded["money"] = 25500
	var slots: Array[StringName] = SeedSlots.canonical_slots(seeded["seed_slots"])
	for key in extra_seeds:
		var seed_id := StringName("%s_seeds" % key)
		seeded["bag"][seed_id] = extra_seeds[key]
		slots = SeedSlots.auto_fill(slots, seed_id, seeded["bag"])
	seeded["seed_slots"] = slots
	for item in bag_items:
		seeded["bag"][StringName(item)] = bag_items[item]
	seeded["intro_acknowledged"] = true
	seeded["farm"][0]["tilled"] = true
	seeded["farm"][0]["crop"] = {
		"kind": &"turnip",
		"growth": 0,
		"dry_nights": 0,
		"watered_today": false,
	}
	assert_str(SessionStateValidator.state_error(seeded)).is_equal("")
	assert_bool(session.restore_state(seeded)).is_true()
	assert_int(SaveRepository.new(path).save(session.state())).is_equal(OK)


# Single-launch fixture: seed the upgrade save at the isolated PHOENIX_SAVE_PATH
# before spawn, then Continue instead of New Game. No intro overlay plays
# (intro is acknowledged in the seed), so no ui_accept tap is needed.
func _continue_seeded_game(extra_seeds: Dictionary = {}, bag_items: Dictionary = {}) -> Variant:
	_save_path = create_temp_dir("phoenix-save-e2e") + "/save.json"
	_seed_upgrade_save(_save_path, extra_seeds, bag_items)
	return await _continue_save(1)


# Launch the app on the isolated _save_path and press Continue.
func _continue_save(expected_day: int) -> Variant:
	var options := E2ELaunchOptions.new()
	options.scene_path = "res://scenes/app/app.tscn"
	var fps := OS.get_environment("PHOENIX_E2E_FIXED_FPS")
	if fps != "":
		options.extra_godot_args = PackedStringArray(["--fixed-fps", fps])
	var settings_path := create_temp_dir("phoenix-settings-e2e") + "/settings.cfg"
	var settings := ConfigFile.new()
	settings.set_value("ui", "fullscreen", false)
	# The HUD asserts English copy ("Mon 1 Mar"); pin the language so a ja or
	# zh_TW OS locale does not pick a translation.
	settings.set_value("ui", "language", "en")
	assert_int(settings.save(settings_path)).is_equal(OK)
	OS.set_environment("PHOENIX_SAVE_PATH", _save_path)
	OS.set_environment("PHOENIX_SETTINGS_PATH", settings_path)
	var game := await launch_game(options)
	OS.unset_environment("PHOENIX_SAVE_PATH")
	OS.unset_environment("PHOENIX_SETTINGS_PATH")
	if game == null or is_failure():
		return null
	assert_bool(await game.click_node("/root/AppRoot/TitleScreen/Menu/Continue")).is_true()
	assert_bool(await game.wait_for_node(WORLD, 10.0)).is_true()
	assert_bool(
		await game.wait_for_property(DAY, "text", _date_text(expected_day), 10.0)
	).is_true()
	return game


# Single-launch purchase proof: Continue into the seeded ¥25,500 save, buy the
# ¥20,000 Efficient Can through the real shop rows (one Enter), then verify the
# ownership signals and one real watering. Stop there — no relaunch, no
# sleep; the Task 3 integration tests own persistence.
func test_continue_seeded_save_buys_upgrade_and_waters_with_one_stamina() -> void:
	var game = await _continue_seeded_game()
	if game == null or is_failure():
		return

	# Drive to town, then real shop entry at the contract cell and real
	# W/S navigation down to the Efficient Can row.
	await _stand_at_target(game, WorldContract.TRUCK_CELL, RIGHT)
	await game.call_method(WORLD, "interact")
	await _drive_from_card(game)
	await _wait_travel_release(game)
	await _stand_at_target(game, TownContract.SHOP_CELL, UP)
	await game.call_method(WORLD, "interact")
	if is_failure():
		return
	assert_bool(
		await game.wait_for_property(HUD + "/ShopPanel", "visible", true, 5.0)
	).is_true()
	for _row in CatalogRules.items_for(CatalogRules.Store.SEED_SHOP).find(&"efficient_can"):
		assert_bool(await game.input_action("move_down", true)).is_true()
		assert_bool(await game.input_action("move_down", false)).is_true()
	assert_str(
		await game.call_method(HUD + "/ShopPanel", "selected_action_text")
	).is_equal("Buy 1 · ¥20,000")

	# One Enter buys through the real panel request path: 25,500 - 20,000 = ¥5,500.
	assert_bool(await game.input_action("ui_accept", true)).is_true()
	assert_bool(await game.input_action("ui_accept", false)).is_true()
	assert_str(
		await _wait_for_call_value(game, HUD + "/ShopPanel", "money_text", "¥5,500")
	).is_equal("¥5,500")
	assert_str(
		await game.call_method(HUD + "/ShopPanel", "selected_action_text")
	).is_equal("OWNED")

	# Esc closes the shop; ownership now shows on the world HUD.
	assert_bool(await game.input_action("ui_cancel", true)).is_true()
	assert_bool(await game.input_action("ui_cancel", false)).is_true()
	assert_bool(
		await game.wait_for_property(HUD + "/ShopPanel", "visible", false, 5.0)
	).is_true()

	await _stand_at_target(game, TownContract.TRUCK_CELL, LEFT)
	await game.call_method(WORLD, "interact")
	await _drive_from_card(game)
	await _wait_travel_release(game)

	# Primary feedback: the Water prompt reads 1 stamina. Secondary: its
	# icon swapped to the efficient-can glint.
	await _stand_at_target(game, WorldContract.farm_cells()[0], UP)
	assert_bool(
		await game.wait_for_property(
			CHROME + "/Prompt/Bubble/Row/Detail", "text", "· 1 stamina", 5.0
		)
	).is_true()
	assert_str(await game.call_method(GAME_HUD, "prompt_text")).is_equal(
		"[Space] Water Turnip · 1 stamina"
	)
	assert_str(
		await game.get_property(
			CHROME + "/Prompt/Bubble/Row/Icon", "texture:resource_path"
		)
	).is_equal("res://assets/ui/icons/watering-can-efficient.png")

	# One real watering succeeds and spends exactly one stamina (20 -> 19).
	await _use_action(game)
	if is_failure():
		return
	await _assert_stamina(game, 19)


# Optional run provenance: with PHOENIX_E2E_CAPTURE_DIR set, each beat of the
# Kumo Mart scenario saves a screenshot of the live game there.
func _capture(game, beat: String) -> void:
	var directory := OS.get_environment("PHOENIX_E2E_CAPTURE_DIR")
	if directory != "":
		await game.send_command("screenshot", {"save_path": directory.path_join(beat + ".png")})


# Farm door -> futon -> Sleep confirm -> the next morning's summary, left open
# for the caller (the farmer wakes indoors; `_go_outside()` walks him out).
func _sleep_to_morning(game, next_day: int) -> void:
	await _go_inside(game)
	await _stand_at_futon(game)
	await _tap_key(game, KEY_E)
	assert_bool(
		await game.wait_for_property(HUD + "/SleepPanel", "visible", true, 5.0)
	).is_true()
	assert_bool(await game.click_node(SLEEP_CONFIRM)).is_true()
	assert_bool(
		await game.wait_for_property(DAY, "text", _date_text(next_day), 10.0)
	).is_true()
	assert_bool(await game.wait_for_property(MORNING, "visible", true, 5.0)).is_true()


func _start_the_day(game) -> void:
	assert_bool(await game.click_node(MORNING_ACKNOWLEDGE)).is_true()
	assert_bool(await game.wait_for_property(MORNING, "visible", false, 5.0)).is_true()


# The prompt refreshes on the next frame after a stand; poll until it shows.
func _prompt_after_stand(game) -> String:
	var deadline_msec := Time.get_ticks_msec() + 2000
	var prompt := str(await game.call_method(GAME_HUD, "prompt_text"))
	while prompt == "" and Time.get_ticks_msec() < deadline_msec:
		await game.wait_seconds(0.1)
		prompt = str(await game.call_method(GAME_HUD, "prompt_text"))
	return prompt


# Rain waters every crop and the can is refused on a rainy day, so water
# only when the prompt offers it, as a player would.
func _water_unless_raining(game, cell: Vector2i) -> void:
	await _stand_at_target(game, cell, UP)
	if not (await _prompt_after_stand(game)).begins_with("[Space] Water"):
		return
	await _use_action(game)
	assert_bool(
		await game.wait_for_property(_soil_path(cell), "frame", 1, 5.0)
	).is_true()


# HPA-1339 cross-layer proof with real keys only: order a non-unit quantity of
# Komatsuna on the phone (K, Enter, D/A, M, Enter), sleep, quit on the morning,
# Continue, then plant, grow, harvest and ship the delivered seeds for ¥2,600 each.
func test_kumo_komatsuna_order_survives_continue_and_ships_for_2600_yen() -> void:
	var game = await _continue_seeded_game()
	if game == null or is_failure():
		return
	assert_bool(await game.set_property(WORLD, "clock_running", false)).is_true()

	# K opens Kumo Mart on the first seed tile; Enter opens its order sheet.
	await _tap_key(game, KEY_K)
	assert_bool(await game.wait_for_property(KUMO, "visible", true, 5.0)).is_true()
	assert_str(str(await game.call_method(KUMO, "selected_item"))).is_equal("komatsuna_seeds")
	await _tap_key(game, KEY_ENTER)
	assert_bool(await game.call_method(KUMO, "is_sheet_open")).is_true()
	await _tap_key(game, KEY_D)
	await _tap_key(game, KEY_D)
	assert_int(int(await game.call_method(KUMO, "selected_quantity"))).is_equal(3)
	await _tap_key(game, KEY_A)
	assert_int(int(await game.call_method(KUMO, "selected_quantity"))).is_equal(2)
	# M takes the most ¥25,500 affords with the ¥1,000 delivery fee: 16 × ¥1,500 + ¥1,000.
	await _tap_key(game, KEY_M)
	assert_int(int(await game.call_method(KUMO, "selected_quantity"))).is_equal(16)
	assert_str(await game.call_method(KUMO, "order_text")).is_equal("Order · ¥25,000")
	await _capture(game, "01-kumo-sheet-komatsuna-x16")
	await _tap_key(game, KEY_ENTER)
	assert_bool(await game.wait_for_property(MONEY, "text", "¥500", 5.0)).is_true()
	assert_bool(await game.call_method(KUMO, "is_sheet_open")).is_false()
	var tile: Dictionary = await game.call_method(KUMO, "tile_state", [&"komatsuna_seeds"])
	assert_str(str(tile.get("parcel_count", ""))).is_equal("+16")
	var parcel: Dictionary = await game.call_method(KUMO, "parcel_state")
	assert_str(str(parcel.get("chip", ""))).is_equal("Paid ¥25,000")
	await _capture(game, "02-kumo-parcel-paid-25000-yen")
	await _tap_key(game, KEY_K)
	assert_bool(await game.wait_for_property(KUMO, "visible", false, 5.0)).is_true()

	# The parcel arrives overnight beside the shipping payout.
	await _sleep_to_morning(game, 2)
	var morning: Dictionary = await game.call_method(MORNING, "summary_state")
	assert_array(morning.get("delivered", [])).is_equal(["komatsuna_seeds ×16"])
	assert_str(
		await game.call_method(MORNING, "save_status_text")
	).is_equal("Progress saved")
	await _capture(game, "03-morning-day2-delivered")

	# Quit on the morning and Continue: the saved Bag holds the 16 seeds, the
	# parcel is empty, and the unacknowledged morning comes back.
	await close_game(game)
	var loaded := SaveRepository.new(_save_path).load()
	assert_str(str(loaded.get("status", ""))).is_equal("loaded")
	var saved: Dictionary = loaded.get("state", {})
	var saved_bag := {}
	for key in saved.get("bag", {}):
		saved_bag[String(key)] = int(saved["bag"][key])
	assert_int(saved_bag.get("komatsuna_seeds", -1)).is_equal(16)
	assert_dict(saved.get("parcel", {"missing": true})).is_empty()
	game = await _continue_save(2)
	if game == null or is_failure():
		return
	assert_bool(await game.set_property(WORLD, "clock_running", false)).is_true()
	assert_bool(await game.wait_for_property(MORNING, "visible", true, 5.0)).is_true()
	morning = await game.call_method(MORNING, "summary_state")
	assert_array(morning.get("delivered", [])).is_equal(["komatsuna_seeds ×16"])
	await _start_the_day(game)

	# 2 picks slot 2, which auto-filled with the delivered Komatsuna.
	assert_str(await game.get_property(SEED_NAME, "text")).is_equal("Turnip")
	await _tap_key(game, KEY_2)
	assert_bool(await game.wait_for_property(SEED_NAME, "text", "Komatsuna", 5.0)).is_true()
	assert_str(await game.get_property(_slot_count(2), "text")).is_equal("16")

	var cells: Array[Vector2i] = [
		WorldContract.FARM_PATCH.position + Vector2i(4, 3),
		WorldContract.FARM_PATCH.position + Vector2i(2, 3),
	]
	for cell in cells:
		await _stand_at_target(game, cell, UP)
		await _use_action(game)
		assert_bool(
			await game.wait_for_property(_soil_path(cell), "visible", true, 5.0)
		).is_true()
		await _use_action(game)
		assert_bool(
			await game.wait_for_property(_crop_path(cell) + "/Sprite2D", "visible", true, 5.0)
		).is_true()
		await _water_unless_raining(game, cell)
		if is_failure():
			return
	assert_str(await game.get_property(_slot_count(2), "text")).is_equal("14")
	await _capture(game, "04-day2-komatsuna-planted")

	# Komatsuna grows in two watered nights: Day 2 -> 3 -> ready on Day 4.
	await _sleep_to_morning(game, 3)
	await _start_the_day(game)
	await _go_outside(game)
	for cell in cells:
		await _water_unless_raining(game, cell)
	await _sleep_to_morning(game, 4)
	await _start_the_day(game)
	await _go_outside(game)
	for cell in cells:
		await _stand_at_target(game, cell, UP)
		assert_str(await _prompt_after_stand(game)).starts_with("[Space] Harvest Komatsuna")
		await _use_action(game)
		assert_bool(
			await game.wait_for_property(_crop_path(cell) + "/Sprite2D", "visible", false, 5.0)
		).is_true()
	await _capture(game, "05-day4-harvested")

	# Ship both at the bin: S to the Komatsuna row, M for all, Enter.
	await _stand_at_target(game, WorldContract.SHIPPING_CELL, DOWN)
	assert_str(await _prompt_after_stand(game)).is_equal("[E] Shipping")
	await _tap_key(game, KEY_E)
	assert_bool(await game.wait_for_property(SHIPPING, "visible", true, 5.0)).is_true()
	for _row in GameRules.CropKind.KOMATSUNA:
		await _tap_key(game, KEY_S)
	assert_str(String(await game.call_method(SHIPPING, "selected_item"))).is_equal(
		"komatsuna"
	)
	await _tap_key(game, KEY_M)
	assert_str(
		await game.call_method(SHIPPING, "selected_action_text")
	).is_equal("Ship 2 · ¥5,200")
	await _capture(game, "06-shipping-komatsuna-x2")
	assert_bool(await game.input_action("ui_accept", true)).is_true()
	assert_bool(await game.input_action("ui_accept", false)).is_true()
	assert_int(
		int(await _wait_for_call_value(game, SHIPPING, "selected_quantity", 0))
	).is_equal(0)
	assert_bool(await game.input_action("ui_cancel", true)).is_true()
	assert_bool(await game.input_action("ui_cancel", false)).is_true()
	assert_bool(await game.wait_for_property(SHIPPING, "visible", false, 5.0)).is_true()

	# The bin pays ¥2,600 per Komatsuna overnight: ¥500 + ¥5,200.
	await _sleep_to_morning(game, 5)
	morning = await game.call_method(MORNING, "summary_state")
	assert_array(morning.get("shipments", [])).is_equal(
		[{"name": "Komatsuna ×2", "amount": "¥5,200"}]
	)
	await _capture(game, "07-morning-day5-paid-yen")
	await _start_the_day(game)
	assert_bool(await game.wait_for_property(MONEY, "text", "¥5,700", 5.0)).is_true()


# The saved store (item id -> count) with plain String keys, for comparison.
func _saved_store(saved: Dictionary, field: String) -> Dictionary:
	var store := {}
	for key in saved.get(field, {}):
		store[String(key)] = int(saved[field][key])
	return store


# The Bag app's open-tab stacks as "item ×count" strings, in display order.
func _bag_stacks(game) -> Array[String]:
	var lines: Array[String] = []
	for stack in await game.call_method(BAG, "stacks"):
		lines.append("%s ×%d" % [str(stack.get("item", "")), int(stack.get("count", 0))])
	return lines


# Walk the Bag cursor with real WASD keys from one grid index to another.
func _bag_cursor_to(game, from: int, to: int) -> void:
	var rows := to / BagPanel.COLUMNS - from / BagPanel.COLUMNS
	var columns := to % BagPanel.COLUMNS - from % BagPanel.COLUMNS
	for _step in absi(rows):
		await _tap_key(game, KEY_S if rows > 0 else KEY_W)
	for _step in absi(columns):
		await _tap_key(game, KEY_D if columns > 0 else KEY_A)


# HPA-1270 cross-layer proof with real keys: a full Bag scrolls to its last
# stack, sends part of a stack home (I, Enter, A/D, M, Enter), takes a Kumo
# Mart order bigger than the Bag's room, sleeps through the one overnight
# save, quits, Continues to the overflow card, and brings items back at home.
func test_full_bag_send_and_parcel_overflow_survive_continue() -> void:
	# 40 stacks: 3 Turnip seeds, 95 Komatsuna seeds (room for 4 more), 60
	# Pumpkins and 37 full stacks of Potatoes.
	var game = await _continue_seeded_game({}, {
		"komatsuna_seeds": 95,
		"pumpkin": 60,
		"potato": ItemRules.STACK_SIZE * 37,
	})
	if game == null or is_failure():
		return
	assert_bool(await game.set_property(WORLD, "clock_running", false)).is_true()

	# I opens the Bag on the Bag tab: full, with the meter at its limit.
	await _tap_key(game, KEY_I)
	assert_bool(await game.wait_for_property(BAG, "visible", true, 5.0)).is_true()
	assert_str(await game.call_method(BAG, "meter_text")).is_equal("40 / 40")
	assert_str(await game.call_method(CHROME, "bag_meter_text")).is_equal("Bag 40 / 40")
	var stacks := await _bag_stacks(game)
	assert_int(stacks.size()).is_equal(ItemRules.BAG_STACKS)
	await _capture(game, "01-bag-full-40-of-40")

	# WASD walks to the last stack; the grid scrolls so it is in view.
	var last := stacks.size() - 1
	await _bag_cursor_to(game, 0, last)
	var selected: Dictionary = await game.call_method(BAG, "selected_stack")
	assert_str("%s ×%d" % [str(selected.get("item", "")), int(selected.get("count", 0))]).is_equal(
		stacks[last]
	)
	var scroll_top := int(await game.get_property(BAG_SCROLL, "scroll_vertical"))
	var view: Vector2 = await game.get_property(BAG_SCROLL, "size")
	var grid_path := BAG_SCROLL + "/GridMargin/Grid"
	var grid_pos: Vector2 = await game.get_property(grid_path, "position")
	var slot: Vector2 = await game.get_property(grid_path + "/Slot_%d" % last, "position")
	var slot_size: Vector2 = await game.get_property(grid_path + "/Slot_%d" % last, "size")
	var slot_top := grid_pos.y + slot.y
	assert_int(scroll_top).is_greater(0)
	assert_bool(slot_top >= scroll_top and slot_top + slot_size.y <= scroll_top + view.y).is_true()
	await _capture(game, "02-bag-last-stack-in-view")

	# Send 59 of the 60 Pumpkins: Enter opens the sheet on the whole stack,
	# A/D step, M takes all that fits, A steps back one, Enter sends.
	var pumpkin := stacks.find("pumpkin ×60")
	assert_int(pumpkin).is_greater_equal(0)
	await _bag_cursor_to(game, last, pumpkin)
	await _tap_key(game, KEY_ENTER)
	assert_bool(await game.call_method(BAG, "is_sheet_open")).is_true()
	assert_int(int(await game.call_method(BAG, "selected_quantity"))).is_equal(60)
	await _tap_key(game, KEY_A)
	await _tap_key(game, KEY_A)
	assert_int(int(await game.call_method(BAG, "selected_quantity"))).is_equal(58)
	await _tap_key(game, KEY_D)
	assert_int(int(await game.call_method(BAG, "selected_quantity"))).is_equal(59)
	await _tap_key(game, KEY_M)
	assert_int(int(await game.call_method(BAG, "selected_quantity"))).is_equal(60)
	await _tap_key(game, KEY_A)
	assert_int(int(await game.call_method(BAG, "selected_quantity"))).is_equal(59)
	await _capture(game, "03-bag-send-sheet-pumpkin-x59")
	await _tap_key(game, KEY_ENTER)
	assert_bool(
		await _wait_for_call_value(game, BAG, "is_sheet_open", false)
	).is_false()
	# One Pumpkin stays, so the Bag is still full; the warehouse opened one stack.
	assert_str(await game.call_method(BAG, "meter_text")).is_equal("40 / 40")
	assert_str(await game.call_method(BAG, "tab_text", [1])).is_equal("Warehouse 1 / 100")
	await _tap_key(game, KEY_I)
	assert_bool(await game.wait_for_property(BAG, "visible", false, 5.0)).is_true()

	# K, Enter, M orders 16 Komatsuna seeds (¥25,000): the Bag has room for 4.
	await _tap_key(game, KEY_K)
	assert_bool(await game.wait_for_property(KUMO, "visible", true, 5.0)).is_true()
	assert_str(str(await game.call_method(KUMO, "selected_item"))).is_equal("komatsuna_seeds")
	await _tap_key(game, KEY_ENTER)
	await _tap_key(game, KEY_M)
	assert_int(int(await game.call_method(KUMO, "selected_quantity"))).is_equal(16)
	await _tap_key(game, KEY_ENTER)
	assert_bool(await game.wait_for_property(MONEY, "text", "¥500", 5.0)).is_true()
	await _tap_key(game, KEY_K)
	assert_bool(await game.wait_for_property(KUMO, "visible", false, 5.0)).is_true()

	# Overnight the parcel tops the Bag up and sends the other 12 home.
	await _sleep_to_morning(game, 2)
	var morning: Dictionary = await game.call_method(MORNING, "summary_state")
	assert_array(morning.get("delivered", [])).is_equal(["komatsuna_seeds ×16"])
	assert_str(str(morning.get("delivery_overflow", ""))).is_equal(
		"Bag full: 12 went to the warehouse"
	)
	assert_str(await game.call_method(MORNING, "save_status_text")).is_equal("Progress saved")
	await _capture(game, "04-morning-day2-overflow-12")

	# The one overnight save holds both stores and the overflow line.
	await close_game(game)
	var loaded := SaveRepository.new(_save_path).load()
	assert_str(str(loaded.get("status", ""))).is_equal("loaded")
	var saved: Dictionary = loaded.get("state", {})
	var saved_bag := _saved_store(saved, "bag")
	assert_int(saved_bag.get("komatsuna_seeds", -1)).is_equal(ItemRules.STACK_SIZE)
	assert_int(saved_bag.get("pumpkin", -1)).is_equal(1)
	assert_int(saved_bag.get("potato", -1)).is_equal(ItemRules.STACK_SIZE * 37)
	assert_dict(_saved_store(saved, "warehouse")).is_equal(
		{"pumpkin": 59, "komatsuna_seeds": 12}
	)
	assert_dict(saved.get("parcel", {"missing": true})).is_empty()
	var line: Dictionary = (saved["pending_morning_summary"]["delivered"] as Array)[0]
	assert_int(int(line.get("warehoused", -1))).is_equal(12)

	# Continue brings the unacknowledged morning back with its overflow line.
	game = await _continue_save(2)
	if game == null or is_failure():
		return
	assert_bool(await game.set_property(WORLD, "clock_running", false)).is_true()
	assert_bool(await game.wait_for_property(MORNING, "visible", true, 5.0)).is_true()
	morning = await game.call_method(MORNING, "summary_state")
	assert_str(str(morning.get("delivery_overflow", ""))).is_equal(
		"Bag full: 12 went to the warehouse"
	)
	await _start_the_day(game)

	# At home, E switches to the Warehouse tab. The full Bag refuses more
	# Komatsuna, but the 59 Pumpkins fit back on the Bag's last Pumpkin.
	await _tap_key(game, KEY_I)
	assert_bool(await game.wait_for_property(BAG, "visible", true, 5.0)).is_true()
	await _tap_key(game, KEY_E)
	assert_int(int(await game.call_method(BAG, "selected_tab"))).is_equal(1)
	var warehouse := await _bag_stacks(game)
	assert_array(warehouse).contains_exactly_in_any_order(
		["pumpkin ×59", "komatsuna_seeds ×12"]
	)
	var seeds := warehouse.find("komatsuna_seeds ×12")
	await _bag_cursor_to(game, 0, seeds)
	assert_bool(await game.call_method(BAG, "action_enabled")).is_false()
	assert_str(await game.call_method(BAG, "action_text")).is_equal("Bag full")
	await _bag_cursor_to(game, seeds, warehouse.find("pumpkin ×59"))
	assert_str(await game.call_method(BAG, "action_text")).is_equal("Bring to bag")
	await _tap_key(game, KEY_ENTER)
	assert_bool(await game.call_method(BAG, "is_sheet_open")).is_true()
	await _tap_key(game, KEY_M)
	assert_int(int(await game.call_method(BAG, "selected_quantity"))).is_equal(59)
	await _capture(game, "05-warehouse-bring-pumpkin-x59")
	await _tap_key(game, KEY_ENTER)
	assert_bool(
		await _wait_for_call_value(game, BAG, "is_sheet_open", false)
	).is_false()
	assert_array(await _bag_stacks(game)).is_equal(["komatsuna_seeds ×12"])
	assert_str(await game.call_method(BAG, "tab_text", [1])).is_equal("Warehouse 1 / 100")
	await _tap_key(game, KEY_Q)
	assert_bool((await _bag_stacks(game)).has("pumpkin ×60")).is_true()
	assert_str(await game.call_method(BAG, "meter_text")).is_equal("40 / 40")
	await _capture(game, "06-bag-after-bring-back")
	await _tap_key(game, KEY_I)
	assert_bool(await game.wait_for_property(BAG, "visible", false, 5.0)).is_true()


func _find_node_path(game, base: String, node_name: String) -> String:
	var tree: Dictionary = await game.get_tree(base, 8)
	return _walk_for_name(tree, node_name)


func _walk_for_name(node: Dictionary, node_name: String) -> String:
	if String(node.get("name", "")) == node_name:
		return String(node.get("path", ""))
	for child in node.get("children", []):
		var found := _walk_for_name(child, node_name)
		if found != "":
			return found
	return ""


func _phys_tap(keycode: int) -> Array:
	return [
		{"type": "key", "keycode": keycode, "pressed": true, "physical": true},
		{"type": "key", "keycode": keycode, "pressed": false, "physical": true},
	]


func _tap(keycode: int) -> Array:
	return [
		{"type": "key", "keycode": keycode, "pressed": true},
		{"type": "key", "keycode": keycode, "pressed": false},
	]


func _send_specs(game, specs: Array) -> void:
	var res = await game.send_command("input_sequence", {"specs": specs})
	assert_bool(res.ok).is_true()
	var results: Array = (
		res.value.get("results", []) if res.value is Dictionary else []
	)
	assert_int(results.size()).is_equal(specs.size())
	for entry in results:
		assert_bool(bool(entry.get("ok", false))).is_true()


func _run_travel_beat(
	game, target: Vector2i, facing: int, dest_map: String, arrival: Vector2i
) -> void:
	var clock_path := CHROME + "/ClockCard/Row/Clock"
	var overlay_path := HUD + "/TravelOverlay"
	var tutorial_path := HUD + "/Notices/TutorialCard"
	var seed_name_path := SEED_NAME
	await _stand_at_target(game, target, facing)
	if is_failure():
		return
	var stand_pos: Vector2 = await game.get_property(
		PLAYER, "global_position"
	)

	var bag_path := HUD + "/BagPanel"
	var pause_path := HUD + "/PausePanel"
	var control_seed: String = await game.get_property(seed_name_path, "text")
	var dismissed_list: Variant = await game.get_property(
		HUD + "/OnboardingOverlay", "_dismissed"
	)
	var dismissed_control: int = (
		dismissed_list.size() if dismissed_list is Array else 0
	)
	var tutorial_open: bool = (
		await game.get_property(tutorial_path, "visible") == true
	)
	var dismiss_btn := await _find_node_path(
		game, tutorial_path, "Dismiss"
	)
	await _send_specs(game, _phys_tap(KEY_I))
	await game.wait_seconds(0.5)
	assert_bool(await game.get_property(bag_path, "visible")).is_true()
	await _send_specs(game, _phys_tap(KEY_I))
	await game.wait_seconds(0.5)
	assert_bool(await game.get_property(bag_path, "visible")).is_false()
	await _send_specs(game, _tap(KEY_ESCAPE))
	await game.wait_seconds(0.5)
	assert_bool(await game.get_property(pause_path, "visible")).is_true()
	await _send_specs(game, _tap(KEY_ESCAPE))
	await game.wait_seconds(0.5)
	assert_bool(await game.get_property(pause_path, "visible")).is_false()
	await _send_specs(
		game,
		[
			{
				"type": "key",
				"keycode": KEY_SPACE,
				"pressed": true,
				"physical": true
			}
		]
	)
	await game.wait_seconds(0.5)
	assert_bool(await game.get_property(WORLD, "_action_hold_active")).is_true()
	await _send_specs(
		game,
		[
			{
				"type": "key",
				"keycode": KEY_SPACE,
				"pressed": false,
				"physical": true
			}
		]
	)
	await game.wait_seconds(0.5)
	assert_bool(await game.get_property(WORLD, "_action_hold_active")).is_false()
	if tutorial_open and dismiss_btn != "":
		await _send_specs(game, [{"type": "click", "path": dismiss_btn}])
		await game.wait_seconds(0.5)
		var dismissed_now: Variant = await game.get_property(
			HUD + "/OnboardingOverlay", "_dismissed"
		)
		assert_int(
			dismissed_now.size() if dismissed_now is Array else -1
		).is_equal(dismissed_control + 1)
	await _send_specs(game, _phys_tap(KEY_2))
	await game.wait_seconds(0.5)
	var after_two := str(await game.get_property(seed_name_path, "text"))
	assert_str(after_two).is_not_equal(control_seed)
	await _send_specs(game, [{"type": "click", "path": SEED_SLOTS + "/Slot1"}])
	await game.wait_seconds(0.5)
	assert_str(
		await game.get_property(seed_name_path, "text")
	).is_not_equal(after_two)

	var tutorial_visible: bool = (
		await game.get_property(tutorial_path, "visible") == true
	)
	var dismiss_path := await _find_node_path(
		game, tutorial_path, "Dismiss"
	)
	var dismissed_before_list: Variant = await game.get_property(
		HUD + "/OnboardingOverlay", "_dismissed"
	)
	var dismissed_before: int = (
		dismissed_before_list.size() if dismissed_before_list is Array else 0
	)
	var seed_before: String = await game.get_property(seed_name_path, "text")
	var start_clock: String = await game.get_property(clock_path, "text")
	var spawn := WorldMath.grid_to_world(Vector2(arrival) + Vector2(0.5, 0.5))
	assert_bool(await game.get_property(WORLD, "_world_input_enabled")).is_true()
	assert_bool(
		await game.set_property(WORLD, "_clock_elapsed_seconds", 0.0)
	).is_true()
	assert_bool(await game.set_property(WORLD, "clock_running", true)).is_true()

	var observe_result = await game.send_command(
		"observe",
		{
			"while": {"path": overlay_path, "property": "visible", "value": true},
			"release_on": {
				"sample": "dest", "value": true, "actions": ["move_right"]
			},
			"arm_frames": 300,
			"max_frames": 1200,
			"samples": [
				{"name": "alpha", "path": overlay_path, "property": "modulate:a"},
				{"name": "cover", "path": overlay_path + "/Scrim", "property": "color:a"},
				{"name": "gate", "path": WORLD, "property": "_world_input_enabled"},
				{"name": "modal", "path": GAME_HUD, "method": "has_blocking_modal"},
				{"name": "elapsed", "path": WORLD, "property": "_clock_elapsed_seconds"},
				{"name": "clock", "path": clock_path, "property": "text"},
				{"name": "pos", "path": PLAYER, "property": "global_position"},
				{"name": "pause", "path": HUD + "/PausePanel", "property": "visible"},
				{"name": "bag", "path": HUD + "/BagPanel", "property": "visible"},
				{"name": "seed", "path": seed_name_path, "property": "text"},
				{"name": "dismissed", "path": HUD + "/OnboardingOverlay", "property": "_dismissed"},
				{"name": "dest", "exists": WORLD + "/" + dest_map},
			],
		}
	)
	assert_bool(observe_result.ok).is_true()
	var probe_specs: Array = [
		{"type": "action", "action_name": "move_right", "pressed": true},
	]
	# E opens the truck card and Enter drives its first destination; the
	# second E and everything after it land on the travel overlay.
	probe_specs.append_array(_phys_tap(KEY_E))
	probe_specs.append_array(_tap(KEY_ENTER))
	probe_specs.append_array(_phys_tap(KEY_E))
	probe_specs.append_array(_tap(KEY_ESCAPE))
	probe_specs.append_array(_phys_tap(KEY_SPACE))
	probe_specs.append_array(_phys_tap(KEY_2))
	probe_specs.append_array(_phys_tap(KEY_I))
	probe_specs.append({"type": "click", "path": SEED_SLOTS + "/Slot2"})
	if tutorial_visible and dismiss_path != "":
		probe_specs.append({"type": "click", "path": dismiss_path})
	await _send_specs(game, probe_specs)

	var observed: Dictionary = {}
	var observe_deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < observe_deadline:
		await game.wait_seconds(0.4)
		var poll = await game.send_command("observe_result")
		if poll.ok and bool(poll.value.get("done", false)):
			observed = poll.value
			break
	assert_bool(observed.get("done", false)).is_true()
	assert_bool(observed.get("active", false)).is_true()
	assert_bool(bool(observed.get("released", false))).is_true()
	await game.input_action("move_right", false)
	var frames_data: Array = observed.get("data", [])
	assert_int(frames_data.size()).is_greater_equal(3)

	var frozen_elapsed := -1.0
	var depart_clock := ""
	var arrival_clock := ""
	var frozen_dismissed := -1
	var max_alpha := 0.0
	var pos_changes := 0
	var swap_flips := 0
	var swap_alpha := 0.0
	var swap_cover := 0.0
	var last_pos: Variant = null
	var last_dest := false
	var bad_frames: Array[String] = []
	for record in frames_data:
		if bool(record.get("gate", true)) != false:
			bad_frames.append("gate")
		if bool(record.get("modal", false)) != true:
			bad_frames.append("modal")
		var alpha_now := float(record.get("alpha", 0.0))
		max_alpha = maxf(max_alpha, alpha_now)
		var dest_now: bool = bool(record.get("dest", false))
		if dest_now != last_dest:
			swap_flips += 1
			swap_alpha = alpha_now
			swap_cover = alpha_now * float(record.get("cover", 0.0))
		last_dest = dest_now
		var elapsed_now = record.get("elapsed", null)
		if elapsed_now != null:
			if frozen_elapsed < 0.0:
				frozen_elapsed = float(elapsed_now)
			elif not is_equal_approx(float(elapsed_now), frozen_elapsed):
				bad_frames.append("elapsed")
		var clock_now := str(record.get("clock", ""))
		if clock_now != "":
			if not dest_now:
				if depart_clock == "":
					depart_clock = clock_now
				elif clock_now != depart_clock:
					bad_frames.append("clock")
			elif arrival_clock == "":
				arrival_clock = clock_now
			elif clock_now != arrival_clock:
				bad_frames.append("clock")
		var dismissed_now = record.get("dismissed", null)
		if dismissed_now is Array:
			if frozen_dismissed < 0:
				frozen_dismissed = dismissed_now.size()
			elif dismissed_now.size() != frozen_dismissed:
				bad_frames.append("dismissed")
		if str(record.get("seed", "")) != seed_before:
			bad_frames.append("seed")
		if bool(record.get("pause", false)):
			bad_frames.append("pause")
		if bool(record.get("bag", false)):
			bad_frames.append("bag")
		var pos_now = record.get("pos", null)
		if pos_now != null:
			if last_pos == null and not dest_now:
				assert_vector(pos_now).is_equal_approx(
					stand_pos, Vector2(2.0, 2.0)
				)
			elif last_pos != null and pos_now != last_pos:
				pos_changes += 1
				if not dest_now:
					bad_frames.append("move")
			last_pos = pos_now
	assert_array(bad_frames).is_empty()
	assert_float(max_alpha).is_greater_equal(0.9)
	assert_int(swap_flips).is_equal(1)
	assert_float(swap_alpha).append_failure_message(
		"the map swapped while the overlay was opaque"
	).is_greater_equal(0.9)
	assert_float(swap_cover).append_failure_message(
		"the map swapped while the scrim effectively covered the screen"
	).is_greater_equal(0.85)
	if arrival_clock != "":
		assert_str(arrival_clock).is_not_equal(depart_clock)
	assert_int(pos_changes).is_less_equal(1)
	assert_int(frozen_dismissed).is_equal(dismissed_before)
	if last_pos != null:
		assert_vector(last_pos).is_equal_approx(spawn, Vector2(2.0, 2.0))

	assert_bool(await game.get_property(overlay_path, "visible")).is_false()
	assert_bool(await game.get_property(WORLD, "_world_input_enabled")).is_true()
	assert_bool(
		await game.call_method(GAME_HUD, "has_blocking_modal")
	).is_false()
	assert_bool(await game.node_exists(WORLD + "/" + dest_map)).is_true()
	var pos_after = await game.get_property(PLAYER, "global_position")
	if pos_after != null:
		assert_vector(pos_after).is_equal_approx(spawn, Vector2(2.0, 2.0))
	assert_str(
		await game.get_property(clock_path, "text")
	).is_not_equal(start_clock)
	var release_clock := str(await game.get_property(clock_path, "text"))
	var resumed := false
	var resume_deadline := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < resume_deadline and not resumed:
		await game.wait_seconds(0.3)
		var clock_now: String = await game.get_property(clock_path, "text")
		if clock_now != "" and clock_now != release_clock:
			resumed = true
	assert_bool(resumed).is_true()
	assert_bool(await game.set_property(WORLD, "clock_running", false)).is_true()


func test_travel_overlay_blocks_input_and_resumes_the_clock() -> void:
	# PHX-83: slots 1 and 2 hold Turnip and Potato so KEY_2 and Slot1 both stay
	# live before the drive.
	var game = await _continue_seeded_game({&"potato": 2})
	if game == null or is_failure():
		return
	assert_bool(await game.set_property(WORLD, "clock_running", false)).is_true()
	assert_bool(
		await game.set_property(WORLD, "_clock_window_focused", true)
	).is_true()

	await _run_travel_beat(
		game, WorldContract.TRUCK_CELL, RIGHT, "TownMap", TownContract.TRUCK_ARRIVAL
	)
	await _run_travel_beat(
		game, TownContract.TRUCK_CELL, LEFT, "FarmMap", WorldContract.TRUCK_ARRIVAL
	)
	assert_bool(await game.node_exists(WORLD + "/TownMap")).is_false()


# PHX-83: arrange slots in the Bag with real keys, pick a non-default slot,
# sleep through the one save, relaunch without reseeding, and Continue.
func test_seed_slot_arrangement_survives_sleep_and_continue() -> void:
	var game = await _continue_seeded_game({&"potato": 2, &"tomato": 2})
	if game == null or is_failure():
		return
	assert_bool(await game.set_property(WORLD, "clock_running", false)).is_true()

	await _tap_key(game, KEY_I)
	assert_bool(await game.wait_for_property(BAG, "visible", true, 5.0)).is_true()
	var stacks := await _bag_stacks(game)
	var turnip_index := stacks.find("turnip_seeds ×3")
	var potato_index := stacks.find("potato_seeds ×2")
	assert_int(turnip_index).is_greater_equal(0)
	assert_int(potato_index).is_greater_equal(0)
	if is_failure():
		return

	await _bag_cursor_to(game, 0, turnip_index)
	await _tap_key(game, KEY_4)
	await _bag_cursor_to(game, turnip_index, potato_index)
	await _tap_key(game, KEY_3)
	await _tap_key(game, KEY_I)
	assert_bool(await game.wait_for_property(BAG, "visible", false, 5.0)).is_true()

	await _tap_key(game, KEY_4)
	assert_bool(
		await _wait_for_call_value(game, SEED_SLOTS, "picked_slot", 3) == 3
	).is_true()
	assert_str(await game.get_property(SEED_NAME, "text")).is_equal("Turnip")

	await _sleep_to_morning(game, 2)
	await close_game(game)

	var expected_slots := [
		"", "tomato_seeds", "potato_seeds", "turnip_seeds", "", "", "", "",
	]
	var loaded := SaveRepository.new(_save_path).load()
	assert_str(str(loaded.get("status", ""))).is_equal("loaded")
	var saved: Dictionary = loaded.get("state", {})
	var saved_slots: Array[String] = []
	for entry in saved.get("seed_slots", []):
		saved_slots.append(String(entry))
	assert_array(saved_slots).is_equal(expected_slots)
	assert_int(int(saved.get("picked_slot", -1))).is_equal(3)

	game = await _continue_save(2)
	if game == null or is_failure():
		return
	assert_bool(await game.set_property(WORLD, "clock_running", false)).is_true()
	await _start_the_day(game)
	assert_int(int(await game.call_method(SEED_SLOTS, "picked_slot"))).is_equal(3)
	assert_str(await game.get_property(SEED_NAME, "text")).is_equal("Turnip")
	assert_bool(await game.get_property(SEED_SLOTS + "/Slot1/CountPill", "visible")).is_false()
	assert_str(await game.get_property(_slot_count(2), "text")).is_equal("2")
	assert_str(await game.get_property(_slot_count(3), "text")).is_equal("2")
	assert_str(await game.get_property(_slot_count(4), "text")).is_equal("3")


# HPA-1275 with real keys: F does nothing on the farm and opens decorate mode
# in the farmhouse; D moves the cursor, Enter places a low table, W, R and
# Enter a flipped one, X picks that one up again, a flipped folding screen
# goes down in its place, F leaves, and the futon's sleep writes the one save.
# Continue brings the layout back, drawn and still in the tray's count.
func test_decorate_the_farmhouse_and_the_layout_survives_continue() -> void:
	var game = await _continue_seeded_game({}, {"low_table": 2, "folding_screen": 1})
	if game == null or is_failure():
		return
	assert_bool(await game.set_property(WORLD, "clock_running", false)).is_true()
	var panel := HUD + "/DecoratePanel"
	var house := WORLD + "/HouseMap"
	var table_a := house + "/Entities/Furniture0SortProxy/Furniture0"
	var table_b := house + "/Entities/Furniture1SortProxy/Furniture1"

	# Outside, F is not a key.
	await _tap_key(game, KEY_F)
	assert_bool(await game.get_property(panel, "visible")).is_false()
	assert_bool(await game.call_method(GAME_HUD, "has_blocking_modal")).is_false()

	# Inside, it opens the mode with the cursor on the faced cell, the first
	# held piece chosen and the clock and the farmer stopped.
	await _go_inside(game)
	await _stand_at_target(game, Vector2i(6, 5), DOWN)
	await _tap_key(game, KEY_F)
	assert_bool(await game.wait_for_property(panel, "visible", true, 5.0)).is_true()
	assert_bool(await game.call_method(GAME_HUD, "has_blocking_modal")).is_true()
	assert_bool(await game.get_property(WORLD, "_world_input_enabled")).is_false()
	assert_str(await game.call_method(panel, "count_text")).is_equal("3 pieces to place")
	assert_str(str(await game.call_method(panel, "selected_item"))).is_equal("low_table")
	assert_that(await game.call_method(panel, "cursor_cell")).is_equal(Vector2i(6, 5))
	assert_bool(await game.node_exists(house + "/DecorateCursor")).is_true()
	await _capture(game, "decorate-01-open")

	# D moves the cursor one cell along x; Enter places the table there.
	await _tap_key(game, KEY_D)
	assert_that(await game.call_method(panel, "cursor_cell")).is_equal(Vector2i(7, 5))
	await _tap_key(game, KEY_ENTER)
	assert_bool(await game.wait_for_node(table_a, 5.0)).is_true()
	assert_str(
		await _wait_for_call_value(game, panel, "count_text", "2 pieces to place")
	).is_equal("2 pieces to place")
	assert_bool(await game.get_property(table_a + "/Sprite2D", "flip_h")).is_false()
	assert_str(await game.call_method(GAME_HUD, "toast_text")).is_equal("")

	# W x3, R and Enter place the second table flipped, on its side.
	for _step in 3:
		await _tap_key(game, KEY_W)
	await _tap_key(game, KEY_R)
	assert_bool(await game.call_method(panel, "is_flipped")).is_true()
	await _capture(game, "decorate-02-flipped-ghost")
	await _tap_key(game, KEY_ENTER)
	assert_bool(await game.wait_for_node(table_b, 5.0)).is_true()
	assert_bool(await game.get_property(table_b + "/Sprite2D", "flip_h")).is_true()
	assert_str(
		await _wait_for_call_value(game, panel, "count_text", "1 piece to place")
	).is_equal("1 piece to place")
	assert_str(str(await game.call_method(panel, "selected_item"))).is_equal("folding_screen")

	# X picks the flipped table up from under the cursor; it is back in the tray.
	await _tap_key(game, KEY_X)
	assert_bool(await _wait_for_node_gone(game, table_b)).is_true()
	assert_str(
		await _wait_for_call_value(game, panel, "count_text", "2 pieces to place")
	).is_equal("2 pieces to place")
	assert_bool(await game.node_exists(table_a)).is_true()

	# The flip stays on, so A x3 and Enter put the folding screen down flipped.
	for _step in 3:
		await _tap_key(game, KEY_A)
	await _tap_key(game, KEY_ENTER)
	assert_bool(await game.wait_for_node(table_b, 5.0)).is_true()
	assert_bool(await game.get_property(table_b + "/Sprite2D", "flip_h")).is_true()
	assert_str(
		await _wait_for_call_value(game, panel, "count_text", "1 piece to place")
	).is_equal("1 piece to place")
	await _capture(game, "decorate-03-placed")

	# F leaves: the cursor is gone and the farmer walks again.
	await _tap_key(game, KEY_F)
	assert_bool(await game.wait_for_property(panel, "visible", false, 5.0)).is_true()
	assert_bool(await game.call_method(GAME_HUD, "has_blocking_modal")).is_false()
	assert_bool(await game.node_exists(house + "/DecorateCursor")).is_false()

	# The futon's sleep is the one save.
	await _stand_at_futon(game)
	await _tap_key(game, KEY_E)
	assert_bool(await game.wait_for_property(HUD + "/SleepPanel", "visible", true, 5.0)).is_true()
	assert_bool(await game.click_node(SLEEP_CONFIRM)).is_true()
	assert_bool(await game.wait_for_property(DAY, "text", _date_text(2), 10.0)).is_true()
	assert_bool(await game.wait_for_property(MORNING, "visible", true, 5.0)).is_true()
	assert_str(await game.call_method(MORNING, "save_status_text")).is_equal("Progress saved")
	await close_game(game)
	var loaded := SaveRepository.new(_save_path).load()
	assert_str(str(loaded.get("status", ""))).is_equal("loaded")
	var saved: Dictionary = loaded.get("state", {})
	var layout: Array = saved.get("furniture", [])
	assert_int(layout.size()).is_equal(2)
	assert_str(str(layout[0]["item"])).is_equal("low_table")
	assert_that(layout[0]["cell"]).is_equal(Vector2i(7, 5))
	assert_bool(layout[0]["flipped"]).is_false()
	assert_str(str(layout[1]["item"])).is_equal("folding_screen")
	assert_that(layout[1]["cell"]).is_equal(Vector2i(4, 2))
	assert_bool(layout[1]["flipped"]).is_true()
	assert_dict(_saved_store(saved, "bag")).contains_key_value("low_table", 1)

	# Continue: both pieces are drawn where they were left, and the one table
	# still in the Bag is waiting in the tray.
	game = await _continue_save(2)
	if game == null or is_failure():
		return
	assert_bool(await game.set_property(WORLD, "clock_running", false)).is_true()
	await _start_the_day(game)
	await _go_inside(game)
	assert_bool(await game.wait_for_node(table_a, 5.0)).is_true()
	assert_bool(await game.get_property(table_a + "/Sprite2D", "flip_h")).is_false()
	assert_bool(await game.wait_for_node(table_b, 5.0)).is_true()
	assert_bool(await game.get_property(table_b + "/Sprite2D", "flip_h")).is_true()
	await _tap_key(game, KEY_F)
	assert_bool(await game.wait_for_property(panel, "visible", true, 5.0)).is_true()
	assert_str(await game.call_method(panel, "count_text")).is_equal("1 piece to place")
	assert_str(str(await game.call_method(panel, "selected_item"))).is_equal("low_table")
	await _capture(game, "decorate-04-after-continue")


# HPA-1276 in-flight pose observation: a real Space tap on a farm cell while
# move_right stays held. The observer's while clause is the body sprite's
# region_enabled — true for the whole pose, Crouch included — so every sample
# lands inside the lock: the position must not change and is_action_playing()
# must stay true, while the held move only walks again after the pose ends.
func test_action_pose_locks_the_farmer_while_held_move_waits() -> void:
	var game = await _start_new_game()
	if game == null or is_failure():
		return
	assert_bool(await game.set_property(WORLD, "clock_running", false)).is_true()
	var farm_cell: Vector2i = WorldContract.FARM_PATCH.position + Vector2i(4, 3)
	var soil_path := _soil_path(farm_cell)
	await _stand_at_target(game, farm_cell, UP)
	# The locked position every pose sample must equal: read before the
	# action so the comparison anchors on a real pre-pose Vector2, not on
	# whatever the first sample happened to serialize.
	var pre_pos: Variant = await game.get_property(PLAYER, "global_position")
	assert_bool(_observe_v2_position(pre_pos)).is_true()

	var sprite_path := PLAYER + "/Sprite2D"
	var observe_max_frames := 1200
	var observe_result = await game.send_command(
		"observe",
		{
			"while": {"path": sprite_path, "property": "region_enabled", "value": true},
			"arm_frames": 300,
			"max_frames": observe_max_frames,
			"samples": [
				{"name": "pos", "path": PLAYER, "property": "global_position"},
				{"name": "playing", "path": PLAYER, "method": "is_action_playing"},
				{"name": "frame", "path": sprite_path, "property": "frame"},
				{"name": "region", "path": sprite_path, "property": "region_enabled"},
			],
		}
	)
	assert_bool(observe_result.ok).is_true()

	# The work tap goes first so the dispatch lands on the stood cell; the
	# held move press follows in the same sequence and stays down through
	# the pose.
	await _send_specs(
		game,
		_phys_tap(KEY_SPACE) + [
			{"type": "action", "action_name": "move_right", "pressed": true},
		]
	)

	var observed: Dictionary = {}
	var observe_deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < observe_deadline:
		await game.wait_seconds(0.2)
		var poll = await game.send_command("observe_result")
		if poll.ok and bool(poll.value.get("done", false)):
			observed = poll.value
			break
	# Release the held move before asserting or repositioning — on failure
	# too, so no stray walk bleeds into the next beat.
	await game.input_action("move_right", false)
	assert_bool(await _wait_for_pose_idle(game)).is_true()
	assert_bool(observed.get("done", false)).is_true()
	assert_bool(observed.get("active", false)).is_true()
	# A max-frame observer stop is not a pose exit: done only counts when the
	# live sample counter stayed inside the cap, and the farmer is really idle.
	assert_int(int(observed.get("frames", 0))).is_less_equal(observe_max_frames)
	var frames_data: Array = observed.get("data", [])
	# The observer polls once per rendered frame while region_enabled holds
	# (~0.333 s of pose); under software rendering that can be only a couple
	# of frames, so require the two-sample floor that still proves the lock
	# held across distinct frames rather than a fixed count.
	assert_int(frames_data.size()).is_greater_equal(2)

	# The work mutation landed: the cell tilled and stamina dropped 20 -> 17.
	assert_bool(
		await game.wait_for_property(soil_path, "visible", true, 5.0)
	).is_true()
	await _assert_stamina(game, GameRules.MAX_STAMINA - 3)

	var last_pos: Variant = null
	var pos_changes := 0
	var bad_positions := 0
	var not_playing := 0
	var not_region := 0
	for record in frames_data:
		if record.get("playing") != true:
			not_playing += 1
		if record.get("region") != true:
			not_region += 1
		var pos_now = record.get("pos", null)
		# Only a serialized Vector2 counts toward stability: a null, an
		# _observe_error dict or any repeated error value must fail the
		# test, never pass as "unchanged".
		if not _observe_v2_position(pos_now):
			bad_positions += 1
			continue
		if pos_now != pre_pos or (last_pos != null and pos_now != last_pos):
			pos_changes += 1
		last_pos = pos_now
	assert_int(not_playing).is_equal(0)
	assert_int(not_region).is_equal(0)
	assert_int(bad_positions).is_equal(0)
	assert_int(pos_changes).is_equal(0)


func test_observe_rejects_malformed_specs_and_keeps_the_armed_observer() -> void:
	var game = await _start_new_game()
	if game == null or is_failure():
		return
	var arm = await game.send_command(
		"observe",
		{
			"while": {"path": WORLD, "property": "visible", "value": true},
			"samples": [
				{"name": "gate", "path": WORLD, "property": "_world_input_enabled"}
			],
			"arm_frames": 300,
			"max_frames": 1200,
		}
	)
	assert_bool(arm.ok).is_true()
	for bad in [
		{"while": WORLD},
		{"while": {"path": WORLD}},
		{"while": {"path": WORLD, "property": "visible"}, "samples": {"name": "x"}},
		{"while": {"path": WORLD, "property": "visible"}, "samples": [{"name": "x"}]},
		{"while": {"path": WORLD, "property": "visible"}, "samples": [{"path": WORLD}]},
		{"while": {"path": WORLD, "property": "visible"}, "release_on": ["move_right"]},
		{"while": {"path": WORLD, "property": "visible"}, "release_on": {"sample": "x"}},
		{"while": {"path": WORLD, "property": "visible"}, "arm_frames": "lots"},
		{
			"while": {"path": WORLD, "property": "visible"},
			"samples":
			[{"name": "x", "path": WORLD, "method": 42, "property": "visible"}]
		},
		{
			"while": {"path": WORLD, "property": "visible"},
			"samples":
			[{"name": "x", "path": WORLD, "method": "m", "property": "p"}]
		},
	]:
		var res = await game.send_command("observe", bad)
		assert_bool(res.ok).is_false()
	await game.wait_seconds(0.3)
	var poll = await game.send_command("observe_result")
	assert_bool(poll.ok).is_true()
	assert_bool(bool(poll.value.get("active", false))).is_true()
	var rearm = await game.send_command(
		"observe",
		{
			"while": {"path": WORLD, "property": "visible", "value": true},
			"max_frames": 2,
		}
	)
	assert_bool(rearm.ok).is_true()

## The HUD's English date for day counter `day`, e.g. "Mon 1 Mar".
func _date_text(day: int) -> String:
	var date := CalendarRules.date(day)
	return "%s %d %s" % [
		CalendarRules.weekday_name(date["weekday"]),
		date["day"],
		CalendarRules.month_short_name(date["month"]),
	]
