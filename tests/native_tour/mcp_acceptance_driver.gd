# HPA-863 acceptance harness, not a CI test. The Godot MCP runtime bridge can
# only press BaseButtons, so this scene exposes one button per real-input step
# (HPA-1271 added WalkMarket, Enter and Calendar; HPA-1273 added the hills
# truck and spot walks, HoldAction and Bag; HPA-1274 added WalkWorkbench,
# Left, Right, Max, SpaceKey and TabRight; HPA-1275 added the farmhouse walks and
# TabLeft, Decorate, Flip and PickUp for decorate mode; HPA-1364 added the
# three villager walks and WalkTownArrival, and every walk logs its measured
# `walk_seconds` of physics time; HPA-1113 added Almanac, Controls, Settings,
# ClockOn and the read-only HudState log; HPA-957 added Messages and
# WalkRipeTurnip; HPA-958 added WalkStone; PHX-83 added Slot1-Slot8 plus slot
# and HUD rect logging):
# every movement and interaction below still travels through Input actions and
# the live WorldShell/collision path — nothing teleports or edits the session.
# Remaining fixture controls are presentation-only: `ClockOff` pauses and
# `ClockOn` resumes the passive day clock, `EnglishUI`, `ChineseUI` and
# `JapaneseUI` set the runtime locale and rebuild the screen from the last
# snapshot (logging the locale and one translated caption from the open
# surface), `SmallWindow` toggles the window between 1920x1080 and 960x540,
# `KumoMart`, `Almanac`, `Controls`, `Settings` and `Messages` tap their real
# Input actions, `HudState` logs the HUD and phone state (clock, wallet
# segments, seed, seed slots, picked slot, selected seed, HUD rectangles,
# visible app panels, Controls flag, TutorialCard visibility,
# translated hover text, session time and player position, the unread count,
# both Messages badges, the banner, the story scene's line and the Messages
# app's dates, NEW pill and scroll), `DismissTutorial` presses the
# real tip dismiss
# button and `ToggleUI` hides this panel. They do not touch player position,
# facing or session state.
extends Node

const APP_SCENE := preload("res://scenes/app/app.tscn")
const DEFAULT_LOG_PATH := "res://test_output/mcp_acceptance/actions.jsonl"
const LOG_DIR := "res://test_output/mcp_acceptance"
const PLAYTEST_SAVE_PATH := "res://test_output/mcp_acceptance/playtest-save.json"
const PLAYTEST_SETTINGS_PATH := "res://test_output/mcp_acceptance/playtest-settings.cfg"
const STANDOFF_PX := 8.0
const ARRIVE_PX := 2.5
## `_seek` holds a direction key only while the remaining offset on its axis
## is wider than this, so an axis already on target never dithers. It must
## stay under ARRIVE_PX / sqrt(2), so a seek cannot stop short in open ground,
## and above half of one tick's step (96 / 60 px), so a key never flips back.
const SEEK_DEADZONE_PX := 1.0
## Sample spacing, in cells, of the straight-line check in `_straighten()`.
const STRAIGHTEN_STEP := 0.05
const WALK_TIMEOUT_MS := 45000
const MOVE_ACTIONS: Array[StringName] = [
	&"move_left", &"move_right", &"move_up", &"move_down",
]
const FACE_ACTIONS: Array[StringName] = [
	&"move_up", &"move_right", &"move_down", &"move_left",
]
# HPA-1276 pose captures: each shot walks to a real work stance, presses the
# real use_action once from idle, waits for the pose's column-2 frame and
# saves the rendered viewport inside the same step. Farm shots name the
# target cell and facing (the stand is one TARGET_OFFSETS step off it);
# hills shots name the spot and reuse _spot_pose's nearest open side. Seed the
# playtest save first with TOUR_CAPTURE_CELLS=1 in
# tests/native_tour/seed_save.gd.
const CAPTURE_DIR := "res://test_output/mcp_acceptance/captures"
const CAPTURE_POSE_COLUMN := 2
const CAPTURE_WAIT_TICKS := 90
## Pose/tool sheets are 4 facing rows x 4 column frames; the gate refuses
## any sprite not on that grid so frame math can never misread a sheet.
const CAPTURE_SPRITE_GRID := 4
const CAPTURE_SHOTS: Array = [
	{"label": "hoe_up", "map": "farm", "cell": Vector2i(18, 21), "facing": WorldMath.Facing.UP, "action": GameRules.FarmingAction.HOE},
	{"label": "hoe_right", "map": "farm", "cell": Vector2i(18, 20), "facing": WorldMath.Facing.RIGHT, "action": GameRules.FarmingAction.HOE},
	{"label": "hoe_down", "map": "farm", "cell": Vector2i(17, 21), "facing": WorldMath.Facing.DOWN, "action": GameRules.FarmingAction.HOE},
	{"label": "hoe_left", "map": "farm", "cell": Vector2i(16, 21), "facing": WorldMath.Facing.LEFT, "action": GameRules.FarmingAction.HOE},
	{"label": "pour_can", "map": "farm", "cell": Vector2i(17, 22), "facing": WorldMath.Facing.UP, "action": GameRules.FarmingAction.WATERING_CAN},
	{"label": "crouch_plant", "map": "farm", "cell": Vector2i(19, 22), "facing": WorldMath.Facing.UP, "action": GameRules.FarmingAction.SEEDS},
	{"label": "swing_axe", "map": "hills", "spot": Vector2i(3, 7), "footprint": Rect2(3, 7, 1, 1), "action": GameRules.FarmingAction.CHOP},
	{"label": "swing_pickaxe", "map": "hills", "spot": Vector2i(20, 6), "footprint": Rect2(20, 6, 1, 1), "action": GameRules.FarmingAction.MINE},
]
## Preview "code" values that mean the press will actually dispatch the pose
## (the action field alone stays set on already-worked cells).
const CAPTURE_SUCCESS_CODES: Array = [
	GameRules.CommandCode.SOIL_TILLED,
	GameRules.CommandCode.CROP_PLANTED,
	GameRules.CommandCode.CROP_WATERED,
	GameRules.CommandCode.MATERIAL_GATHERED,
]
## The paused draw grab is bounded: if rendering stalls, the tree must not
## stay paused/busy forever.
const CAPTURE_DRAW_TIMEOUT_MS := 5000
const CAPTURE_DRAW_POLL_SEC := 0.05
## Session-name reservation retries are bounded: on platforms that map
## unrelated mkdir failures onto ERR_ALREADY_EXISTS an unwritable captures
## dir would otherwise suffix forever.
const CAPTURE_SESSION_MAX_ATTEMPTS := 100
## _capture_shot_body outcomes: RETRY keeps the queue index, SAVED and
## MISSED both advance it (a missed shot is logged, never retried forever).
enum CaptureResult { RETRY, SAVED, MISSED }
## HoldFarmWalk: real held Space while walking the clean (x+y=40) field
## diagonal (17,23) -> (20,20); every cell on it is untilled and none is a
## capture target, so the pose-paced holds till three cells in a row.
const HOLD_WALK_SECONDS := 9.0
const HOLD_WALK_SAMPLE_MS := 250
const HOLD_WALK_STAND := Vector2i(17, 23)
## HPA-957: the ripe Turnip of seed_save.gd's `s2` fixture, which
## WalkRipeTurnip walks to face.
const STORY_TURNIP_CELL := Vector2i(18, 21)
const SLOT_KEYS: Array[Key] = [
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8,
]

var app: Node
var log_file: FileAccess
var log_path := DEFAULT_LOG_PATH
var panel: PanelContainer
var status: Label
var state: Node
var _busy := false
var _capture_index := 0
var _capture_saved := 0
var _capture_missed := 0
## Per-boot id scoping this session's PNGs into captures/<session>/, so a
## stale file from an earlier run can never be mistaken for this session's
## evidence. Old captures at the directory root are left untouched.
var _capture_session := ""
## A validated frame whose write/verify failed after its work action already
## consumed the target. The next CaptureAction retries this write before any
## walking or input, so the consumed action is never repeated for evidence.
var _pending_capture_write := {}
var _playtest_save_path := PLAYTEST_SAVE_PATH
var _playtest_settings_path := PLAYTEST_SETTINGS_PATH


func configure_storage_dir(directory: String) -> void:
	assert(not is_inside_tree())
	_playtest_save_path = directory.path_join("playtest-save.json")
	_playtest_settings_path = directory.path_join("playtest-settings.cfg")


func _ready() -> void:
	var requested := OS.get_environment("PHOENIX_MCP_LOG")
	if not requested.is_empty():
		log_path = requested
	var absolute := ProjectSettings.globalize_path(log_path)
	var directory := absolute.get_base_dir()
	DirAccess.make_dir_recursive_absolute(directory)
	var playtest_directory := ProjectSettings.globalize_path(_playtest_save_path).get_base_dir()
	DirAccess.make_dir_recursive_absolute(playtest_directory)
	log_file = FileAccess.open(log_path, FileAccess.WRITE)
	_build_ui()
	app = APP_SCENE.instantiate()
	app.name = "App"
	app.configure(
		SaveRepository.new(_playtest_save_path),
		UiSettings.load(_playtest_settings_path),
	)
	add_child(app)
	_set_state("Idle")
	_capture_session = _mint_capture_session()
	_log("boot", {"log_path": log_path, "capture_session": _capture_session})


func _build_ui() -> void:
	state = Node.new()
	state.name = "State"
	add_child(state)
	var layer := CanvasLayer.new()
	layer.name = "DriverLayer"
	layer.layer = 100
	add_child(layer)
	panel = PanelContainer.new()
	panel.name = "DriverPanel"
	panel.position = Vector2(16, 16)
	panel.modulate = Color(1.0, 1.0, 1.0, 0.9)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	box.name = "Rows"
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	status = Label.new()
	status.name = "Status"
	status.text = "MCP acceptance driver"
	box.add_child(status)
	for action_name in [
		"EnglishUI", "ChineseUI", "JapaneseUI", "SmallWindow", "KumoMart",
		"Almanac", "Controls", "Settings", "Messages",
		"SkipIntro", "DismissTutorial", "ClockOff", "ClockOn", "HudState", "ToggleUI", "Cancel", "Enter", "Calendar", "Interact", "Action", "CaptureAction",
		"Up", "Down", "Seed", "Slot1", "Slot2", "Slot3", "Slot4", "Slot5", "Slot6", "Slot7", "Slot8",
		"HoldAction", "HoldFarmWalk", "Bag",
		"Left", "Right", "Max", "SpaceKey", "TabLeft", "TabRight", "Decorate", "Flip", "PickUp", "WalkWorkbench",
		"WalkHillsTruck", "WalkCedar", "WalkBoulder", "WalkOreVein", "WalkBambooSpot",
		"WalkReed", "WalkClay", "WalkQuarryWall", "WalkWestCorner", "PushRight", "PushDown",
		"WalkFrontDoor", "WalkStorehouse", "WalkField", "WalkRipeTurnip", "WalkStone", "WalkBin", "WalkHouseDoor",
		"WalkBed",
		"WalkHouseExit", "WalkFarmTruck",
		"WalkShop", "WalkMarket", "WalkSato", "WalkGen", "WalkHana", "WalkTownArrival",
		"WalkInert", "WalkTownTruck", "WalkSouthWest",
		"WalkNorthEast", "WalkTownWest", "WalkTownEast", "WalkTownCentre",
		"WalkBambooA", "WalkBambooB",
		"WalkUnreachable", "CrossYardWestGate", "CrossYardEastGate",
		"CrossYardSouthGate", "CrossFieldEastGate",
	]:
		var button := Button.new()
		button.name = action_name
		button.text = action_name
		button.add_theme_font_size_override("font_size", 16)
		button.pressed.connect(_on_button.bind(action_name))
		box.add_child(button)


func _on_button(action_name: String) -> void:
	if _busy and action_name != "ToggleUI":
		_log("busy", {"requested": action_name})
		return
	match action_name:
		"EnglishUI":
			await _set_ui_locale("en", "english_ui")
		"ChineseUI":
			await _set_ui_locale("zh_TW", "chinese_ui")
		"JapaneseUI":
			await _set_ui_locale("ja", "japanese_ui")
		"SmallWindow":
			await _toggle_small_window()
		"KumoMart":
			_tap(&"toggle_kumo_mart")
		"Almanac":
			_tap(&"toggle_almanac")
		"Controls":
			_tap(&"toggle_controls")
		"Settings":
			_tap(&"open_settings")
		"Messages":
			_tap(&"toggle_messages")
		"HudState":
			_log("hud_state", _hud_state(_world()))
		"ToggleUI":
			panel.visible = not panel.visible
			_log("toggle_ui", {"visible": panel.visible})
		"SkipIntro":
			var skip := app.find_child("Skip", true, false) as BaseButton
			if skip != null:
				skip.pressed.emit()
			_log("skip_intro", {"found": skip != null})
		"DismissTutorial":
			var dismiss := app.find_child("Dismiss", true, false) as BaseButton
			if dismiss != null and dismiss.is_visible_in_tree():
				dismiss.pressed.emit()
			_log("dismiss_tutorial", {"found": dismiss != null})
		"ClockOff":
			var world := _world()
			if world != null:
				world.clock_running = false
			_log("clock_off", {"clock_running": world.clock_running if world != null else null})
		"ClockOn":
			var world := _world()
			if world != null:
				world.clock_running = true
			_log("clock_on", {"clock_running": world.clock_running if world != null else null})
		"Cancel":
			_tap(&"ui_cancel")
		"Enter":
			_tap_key(KEY_ENTER)
		"Calendar":
			_tap(&"toggle_calendar")
		"Interact":
			_tap(&"interact")
		"Action":
			_tap(&"use_action")
		"CaptureAction":
			_capture_action()
		# W/S move a shop or shipping row; Slot1-Slot8 tap keys 1-8 (PHX-83).
		"Up":
			_tap(&"move_up")
		"Down":
			_tap(&"move_down")
		"Seed":
			_tap_key(KEY_2)
		"Slot1", "Slot2", "Slot3", "Slot4", "Slot5", "Slot6", "Slot7", "Slot8":
			_tap_key(SLOT_KEYS[action_name.trim_prefix("Slot").to_int() - 1])
		"Bag":
			_tap(&"toggle_bag")
		# HPA-1274: A/D step an amount, M takes the most, E turns the Bag
		# app to its Warehouse tab, and a real Space key must never craft.
		"Left":
			_tap(&"move_left")
		"Right":
			_tap(&"move_right")
		"Max":
			_tap(&"panel_max")
		"SpaceKey":
			_tap_key(KEY_SPACE)
		"TabLeft":
			_tap(&"panel_tab_left")
		"TabRight":
			_tap(&"panel_tab_right")
		# HPA-1275 decorate mode, inside the farmhouse: F opens and closes it,
		# R flips the piece and X picks one up; TabLeft/TabRight (Q/E) choose
		# the piece, Up/Left/Down/Right (W/A/S/D) move the cursor, Enter places
		# it and Cancel (Esc) leaves.
		"Decorate":
			_tap(&"toggle_decorate")
		"Flip":
			_tap(&"panel_sort")
		"PickUp":
			_tap(&"decorate_pick_up")
		"WalkWorkbench":
			_goto_interact(_spot_pose(WorldContract.WORKBENCH_CELL, WorldContract.WORKBENCH_FOOTPRINT, "workbench"))
		# HPA-1273: Space held for a second works a hills spot hit after hit.
		"HoldAction":
			_hold(&"use_action", 1.0)
		# HPA-1276: Space held while walking works farm cells pose by pose.
		"HoldFarmWalk":
			_hold_farm_walk()
		"WalkHillsTruck":
			_goto_interact(_spot_pose(HillsContract.TRUCK_CELL, HillsContract.TRUCK_FOOTPRINT, "hills_truck"))
		"WalkCedar":
			_goto_interact(_spot_pose(Vector2i(3, 7), Rect2(3, 7, 1, 1), "cedar"))
		"WalkBoulder":
			_goto_interact(_spot_pose(Vector2i(20, 6), Rect2(20, 6, 1, 1), "boulder"))
		"WalkOreVein":
			_goto_interact(_spot_pose(Vector2i(16, 2), Rect2(16, 2, 1, 1), "ore_vein"))
		"WalkBambooSpot":
			_goto_interact(_spot_pose(Vector2i(6, 18), Rect2(6, 18, 1, 1), "bamboo"))
		"WalkReed":
			_goto_interact(_spot_pose(Vector2i(22, 12), Rect2(22, 12, 1, 1), "reed"))
		"WalkClay":
			_goto_interact(_spot_pose(Vector2i(25, 18), Rect2(25, 18, 1, 1), "clay"))
		# On the quarry terrace facing up at the wall: no spot in reach.
		"WalkQuarryWall":
			_goto_interact({
				"cell": Vector2i(14, 2),
				"label": "quarry_wall",
				"position": WorldMath.grid_to_world(Vector2(14.5, 2.3)),
				"facing": WorldMath.Facing.UP,
			})
		# The open grass beside the wall's west end, between the tree and bush.
		"WalkWestCorner":
			_goto_cell(Vector2i(7, 1), "west_corner")
		# D held: from the west corner this pushes toward (8, 0), behind the wall.
		"PushRight":
			_hold(&"move_right", 1.5)
		"PushDown":
			_hold(&"move_down", 1.5)
		"WalkField":
			_goto_interact(_farm_pose(Vector2i(15, 24), WorldContract.FARM_PATCH, 2, "field"))
		"WalkRipeTurnip":
			_goto_interact(_capture_goal(
				{"label": "ripe_turnip", "facing": WorldMath.Facing.UP}, STORY_TURNIP_CELL,
			))
		"WalkStone":
			_goto_interact(_farm_pose(WorldContract.STONE_CELL, WorldContract.STONE_FOOTPRINT, 2, "stone"))
		"WalkFrontDoor":
			_goto_interact(_farm_pose(Vector2i(23, 10), WorldContract.HOUSE_FOOTPRINT, 2, "front_door"))
		"WalkStorehouse":
			_goto_interact(_farm_pose(Vector2i(14, 12), WorldContract.prop_footprint("Storehouse"), 2, "storehouse"))
		"WalkBin":
			_goto_interact(_farm_pose(WorldContract.SHIPPING_CELL, WorldContract.SHIPPING_FOOTPRINT, 0, "bin"))
		# HPA-1275: E at the farm door goes in; the futon and the inside door
		# are walked from within the house map.
		"WalkHouseDoor":
			_goto_interact(_farm_pose(WorldContract.HOUSE_DOOR_CELL, WorldContract.house_door_contact_footprint(), 2, "house_door"))
		"WalkBed":
			_goto_interact(_contact_pose(HouseContract.bed_footprint(), 2, "bed", HouseContract.BED_CELL))
		"WalkHouseExit":
			_goto_interact(_contact_pose(HouseContract.DOOR_FOOTPRINT, 2, "house_exit", HouseContract.DOOR_CELL))
		"WalkFarmTruck":
			_goto_interact(_farm_pose(WorldContract.TRUCK_CELL, WorldContract.TRUCK_FOOTPRINT, 3, "farm_truck"))
		"WalkShop":
			_goto_interact(_town_pose(TownContract.SHOP_CELL, TownContract.shop_contact_footprint(), 2, "shop"))
		"WalkMarket":
			_goto_interact(_town_pose(TownContract.MARKET_CELL, TownContract.market_contact_footprint(), 1, "market"))
		# HPA-1364 daily stops: each villager from the free face nearest the
		# farmer, and back to the exact truck arrival point to time the next.
		"WalkSato":
			_goto_interact(_villager_pose(VillagerRules.VillagerId.SHOPKEEPER, "sato"))
		"WalkGen":
			_goto_interact(_villager_pose(VillagerRules.VillagerId.FARMER, "gen"))
		"WalkHana":
			_goto_interact(_villager_pose(VillagerRules.VillagerId.RESIDENT, "hana"))
		"WalkTownArrival":
			_goto_point(TownMap.SPAWN, "town_arrival")
		"WalkInert":
			_goto_interact(_town_pose(Vector2i(32, 6), _town_prop_footprint("Station"), 2, "inert"))
		"WalkTownTruck":
			_goto_interact(_town_pose(TownContract.TRUCK_CELL, TownContract.TRUCK_FOOTPRINT, 3, "town_truck"))
		"WalkSouthWest":
			_goto_cell(Vector2i(3, 34), "southwest")
		"WalkNorthEast":
			_goto_cell(Vector2i(43, 0), "northeast")
		"WalkTownWest":
			_goto_cell(Vector2i(1, 13), "town_west")
		"WalkTownEast":
			_goto_cell(Vector2i(TownContract.MAP_SIZE.x - 2, 13), "town_east")
		"WalkTownCentre":
			_goto_cell(Vector2i(33, 9), "town_centre")
		"WalkBambooA":
			_goto_cell(Vector2i(4, 7), "bamboo_a")
		"WalkBambooB":
			_goto_cell(Vector2i(10, 7), "bamboo_b")
		"WalkUnreachable":
			_goto_cell(Vector2i(999, 999), "unreachable")
		"CrossYardWestGate":
			_cross_gate(Vector2i(19, 10), Vector2i(17, 10), "yard_west_gate")
		"CrossYardEastGate":
			_cross_gate(Vector2i(29, 11), Vector2i(31, 11), "yard_east_gate")
		"CrossYardSouthGate":
			_cross_gate(Vector2i(23, 13), Vector2i(23, 16), "yard_south_gate")
		"CrossFieldEastGate":
			_cross_gate(Vector2i(22, 20), Vector2i(20, 20), "field_east_gate")


func _farm_pose(cell: Vector2i, footprint: Rect2, side: int, label: String) -> Dictionary:
	return _contact_pose(footprint, side, label, cell)


# A town prop's footprint by its `TownContract` id (the station is inert).
func _town_prop_footprint(id: String) -> Rect2:
	for entry in TownContract.blocking_props():
		if entry["node"] == id:
			return entry["footprint"]
	return Rect2()


func _town_pose(cell: Vector2i, footprint: Rect2, side: int, label: String) -> Dictionary:
	return _contact_pose(footprint, side, label, cell)


func _villager_pose(id: VillagerRules.VillagerId, label: String) -> Dictionary:
	return _spot_pose(TownContract.villager_cell(id), TownContract.villager_footprint(id), label)


func _contact_pose(footprint: Rect2, side: int, label: String, cell: Vector2i) -> Dictionary:
	var polygon := WorldMath.footprint_to_polygon(footprint)
	var edge_start: Vector2 = polygon[side]
	var edge_end: Vector2 = polygon[(side + 1) % 4]
	var mid := (edge_start + edge_end) * 0.5
	var edge_direction := (edge_end - edge_start).normalized()
	var outward := Vector2(edge_direction.y, -edge_direction.x)
	var center := WorldMath.grid_to_world(footprint.get_center())
	if outward.dot(center - mid) > 0.0:
		outward = -outward
	return {
		"cell": cell,
		"label": label,
		"position": mid + outward * STANDOFF_PX,
		"facing": _facing_for_screen(-outward),
	}


# The face of a hills spot (or the truck) nearest the player whose standoff
# cell is open ground: the spot walks pick their side themselves.
func _spot_pose(cell: Vector2i, footprint: Rect2, label: String) -> Dictionary:
	# No game yet: any pose will do, since _walk_to logs "no world" for it.
	if _world() == null:
		return _contact_pose(footprint, 2, label, cell)
	var blockers := _footprints()
	var best := {}
	var best_distance := INF
	for side in 4:
		var pose := _contact_pose(footprint, side, label, cell)
		var grid: Vector2 = WorldMath.world_to_grid(pose["position"])
		var stand := Vector2i(floori(grid.x), floori(grid.y))
		if _blocked(stand, blockers):
			continue
		var distance: float = player().global_position.distance_to(pose["position"])
		if distance < best_distance:
			best_distance = distance
			best = pose
	return best if not best.is_empty() else _contact_pose(footprint, 2, label, cell)


func _facing_for_screen(direction: Vector2) -> int:
	if absf(direction.x) > absf(direction.y):
		return WorldMath.Facing.RIGHT if direction.x > 0.0 else WorldMath.Facing.LEFT
	return WorldMath.Facing.DOWN if direction.y > 0.0 else WorldMath.Facing.UP


func _goto_interact(goal: Dictionary) -> void:
	_begin_operation()
	if not await _walk_to(goal["position"], goal["label"]):
		_end_operation()
		return
	if not await _face_via_input(goal["facing"]):
		_log("walk_error", {
			"goal": goal["label"],
			"error": "facing",
			"expected": goal["facing"],
			"actual": player().facing,
		})
		_set_state("Error")
		_end_operation()
		return
	_log("goto", {
		"goal": goal["label"],
		"cell": goal["cell"],
		"facing": player().facing,
		"target": player().current_target_cell(),
	})
	_set_state("At_%s" % goal["label"])
	_end_operation()


func _goto_cell(cell: Vector2i, label: String) -> void:
	_begin_operation()
	await _goto_cell_body(cell, label)
	_end_operation()


# Walks to an exact grid point (not a cell centre), e.g. a map's spawn.
func _goto_point(grid_point: Vector2, label: String) -> void:
	_begin_operation()
	if await _walk_to(WorldMath.grid_to_world(grid_point), label):
		_log("goto", {"goal": label, "point": grid_point})
		_set_state("At_%s" % label)
	_end_operation()


func _goto_cell_body(cell: Vector2i, label: String) -> bool:
	var position := WorldMath.grid_to_world(Vector2(cell) + Vector2(0.5, 0.5))
	if not await _walk_to(position, label):
		return false
	_log("goto", {"goal": label, "cell": cell})
	_set_state("At_%s" % label)
	return true


# Two real-input walks across a fence gap. The retained walk route lists the
# A* corridor of cells, including the gate cell(s), and `waypoints` the points
# the farmer actually walked, so evidence does not rely on a teleported pose.
func _cross_gate(inside: Vector2i, outside: Vector2i, label: String) -> void:
	_begin_operation()
	if not await _goto_cell_body(inside, "%s_inside" % label):
		_log("gate_error", {"goal": label, "leg": "inside"})
		_end_operation()
		return
	if not await _goto_cell_body(outside, "%s_outside" % label):
		_log("gate_error", {"goal": label, "leg": "outside"})
		_end_operation()
		return
	_log("gate_crossing", {"goal": label, "from": inside, "to": outside})
	_end_operation()


# One direction action held for one physics tick establishes facing through the
# live PlayerController sampler; the ~1.6 px step stays inside the 8 px
# contact standoff. This is deliberately not a direct `player.facing` write.
func _face_via_input(facing: int) -> bool:
	_release_moves()
	_set_move(FACE_ACTIONS[facing], true)
	await get_tree().physics_frame
	_release_moves()
	await get_tree().physics_frame
	return player().facing == facing


func _begin_operation() -> void:
	_busy = true
	_set_state("Busy")


func _end_operation() -> void:
	_busy = false
	if status != null and state.get_child_count() > 0:
		status.text = "MCP acceptance: %s" % state.get_child(0).name


func _walk_to(target: Vector2, label: String, timeout_ms := WALK_TIMEOUT_MS) -> bool:
	var world := _world()
	if world == null:
		_log("walk_error", {"goal": label, "error": "no world"})
		_set_state("Error")
		return false
	var start_cell: Vector2i = WorldMath.world_to_grid(player().global_position)
	var target_cell: Vector2i = WorldMath.world_to_grid(target)
	var start_tick := Engine.get_physics_frames()
	var path := _path(
		_clear_cell(player().global_position, start_cell), _clear_cell(target, target_cell)
	)
	if path.is_empty():
		_log("walk_error", {"goal": label, "error": "no path", "from": start_cell, "to": target_cell})
		_release_moves()
		_set_state("Error")
		return false
	var points: Array[Vector2] = []
	for cell in path:
		points.append(Vector2(cell) + Vector2(0.5, 0.5))
	points.append(WorldMath.world_to_grid(target))
	var waypoints := _straighten(WorldMath.world_to_grid(player().global_position), points)
	for point in waypoints:
		if not await _seek(WorldMath.grid_to_world(point), label, timeout_ms):
			_set_state("Error")
			return false
	_release_moves()
	_log("walk", {
		"goal": label,
		"start": start_cell,
		"end_cell": WorldMath.world_to_grid(player().global_position),
		"end_position": player().global_position,
		"route_cells": path.size(),
		"route": path,
		"waypoints": waypoints,
		# Physics time the walk took, so a slow software-rendered rig still
		# reports the seconds a 60 Hz player would walk.
		"walk_seconds": float(Engine.get_physics_frames() - start_tick)
			/ Engine.physics_ticks_per_second,
	})
	return true


func _seek(target: Vector2, label: String, timeout_ms: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	var last := player().global_position
	var stuck_frames := 0
	while player().global_position.distance_to(target) > ARRIVE_PX:
		if Time.get_ticks_msec() > deadline:
			_log("walk_error", {"goal": label, "error": "timeout", "at": player().global_position, "target": target})
			_release_moves()
			return false
		var offset := target - player().global_position
		_set_move(&"move_left", offset.x < -SEEK_DEADZONE_PX)
		_set_move(&"move_right", offset.x > SEEK_DEADZONE_PX)
		_set_move(&"move_up", offset.y < -SEEK_DEADZONE_PX)
		_set_move(&"move_down", offset.y > SEEK_DEADZONE_PX)
		await get_tree().physics_frame
		if player().global_position.distance_to(last) < 0.1:
			stuck_frames += 1
			if stuck_frames > 90:
				_log("walk_error", {"goal": label, "error": "stuck", "at": player().global_position, "target": target})
				_release_moves()
				return false
		else:
			stuck_frames = 0
			last = player().global_position
	_release_moves()
	return true


# The A* route steps cell centre to cell centre in grid metric, which
# stair-steps on the isometric screen. Walk it in longer runs instead: from
# each point on to the furthest following point the farmer's box reaches the
# way `_seek` walks it (`_seek_clear()`), so a walk takes about as long as a
# person's would.
func _straighten(start: Vector2, points: Array[Vector2]) -> Array[Vector2]:
	var footprints := _footprints()
	var result: Array[Vector2] = []
	var anchor := start
	var index := 0
	while index < points.size():
		var furthest := index
		while furthest + 1 < points.size() and _seek_clear(anchor, points[furthest + 1], footprints):
			furthest += 1
		result.append(points[furthest])
		anchor = points[furthest]
		index = furthest + 1
	return result


# `_seek` holds both keys of a screen diagonal until the shorter screen axis is
# done, then one key: an L, not the straight line between the two points.
# Whether the farmer's box clears both legs of that L.
func _seek_clear(from: Vector2, to: Vector2, footprints: Array[Rect2]) -> bool:
	var start := WorldMath.grid_to_world(from)
	var offset := WorldMath.grid_to_world(to) - start
	var corner := WorldMath.world_to_grid(
		start + offset.sign() * minf(absf(offset.x), absf(offset.y))
	)
	return _line_clear(from, corner, footprints) and _line_clear(corner, to, footprints)


# Whether the farmer's box fits at every STRAIGHTEN_STEP along a grid segment.
func _line_clear(from: Vector2, to: Vector2, footprints: Array[Rect2]) -> bool:
	var reach := Rect2(from, Vector2.ZERO).expand(to).grow(WorldContract.PLAYER_HALF_EXTENT)
	var near: Array[Rect2] = []
	for footprint in footprints:
		if footprint.intersects(reach):
			near.append(footprint)
	var steps := maxi(1, ceili(from.distance_to(to) / STRAIGHTEN_STEP))
	for step in range(1, steps + 1):
		if _box_blocked(from.lerp(to, float(step) / steps), near):
			return false
	return true


# `_path` refuses a start or goal cell whose centre box overlaps a footprint.
# A contact pose can stand in a door cell whose centre the grown collision
# aprons cover (the Seed Shop's (22,9), the market's (25,18)) while the
# farmer's box at the pose itself is clear, and the next walk then starts from
# that same cell. Route through the nearest clear neighbour cell then, and let
# the walk's seeks cover the gap. A point that is itself blocked keeps its cell,
# so it still fails as "no path". Only neighbours on the map count: the walk
# grid ends at the map edge.
func _clear_cell(world_point: Vector2, cell: Vector2i) -> Vector2i:
	var footprints := _footprints()
	var point: Vector2 = WorldMath.world_to_grid(world_point)
	if not _blocked(cell, footprints) or _box_blocked(point, footprints):
		return cell
	var best := cell
	var best_distance := INF
	var map_cells := Rect2i(Vector2i.ZERO, _map_size())
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var neighbour := cell + Vector2i(dx, dy)
			var distance := (Vector2(neighbour) + Vector2(0.5, 0.5)).distance_to(point)
			if (dx != 0 or dy != 0) and distance < best_distance \
					and map_cells.has_point(neighbour) and not _blocked(neighbour, footprints):
				best = neighbour
				best_distance = distance
	return best


func _path(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var world := _world()
	if world == null:
		return []
	var map_size := _map_size()
	var footprints := _footprints()
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, map_size)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for y in map_size.y:
		for x in map_size.x:
			grid.set_point_solid(Vector2i(x, y), _blocked(Vector2i(x, y), footprints))
	if not grid.is_in_boundsv(from_cell) or not grid.is_in_boundsv(to_cell):
		return []
	if grid.is_point_solid(to_cell):
		return []
	return grid.get_id_path(from_cell, to_cell)


func _map_name() -> String:
	var world := _world()
	if world == null:
		return ""
	if world.get_node_or_null("TownMap") != null:
		return "town"
	if world.get_node_or_null("HillsMap") != null:
		return "hills"
	if world.get_node_or_null("HouseMap") != null:
		return "house"
	return "farm"


func _map_size() -> Vector2i:
	match _map_name():
		"town":
			return TownContract.MAP_SIZE
		"hills":
			return HillsContract.MAP_SIZE
		"house":
			return HouseContract.MAP_SIZE
	return WorldContract.MAP_SIZE


func _footprints() -> Array[Rect2]:
	var map_size := _map_size()
	var footprints: Array[Rect2] = []
	if _map_name() == "hills":
		for y in map_size.y:
			for x in map_size.x:
				if HillsContract.blocks_movement(Vector2i(x, y)):
					footprints.append(Rect2(x, y, 1, 1))
		footprints.append(HillsContract.CLIFF_FOOTPRINT)
		for entry in HillsContract.blocking_props():
			footprints.append(entry["footprint"])
		for index in HillsContract.spot_count():
			footprints.append(HillsContract.spot_footprint(index))
	elif _map_name() == "house":
		for entry in HouseContract.blocking_props():
			footprints.append(entry["footprint"])
		# Standing furniture blocks the farmer; a flat mat does not.
		for piece in _world()._session.snapshot()["furniture"]:
			if not ItemRules.is_flat(piece["item"]):
				footprints.append(Rect2(HouseContract.footprint(piece["item"], piece["cell"], piece["flipped"])))
	elif _map_name() == "town":
		footprints.append_array(TerrainTable.collision_rects(map_size, Callable(TownContract, "blocks_movement")))
		for entry in TownContract.blocking_props():
			footprints.append(entry["footprint"])
		footprints.append_array(TownContract.villager_footprints())
	else:
		for y in map_size.y:
			for x in map_size.x:
				if WorldContract.blocks_movement(Vector2i(x, y)):
					footprints.append(Rect2(x, y, 1, 1))
		for entry in WorldContract.blocking_props():
			footprints.append(entry["footprint"])
		footprints.append_array(WorldContract.fence_footprints())
	footprints.append_array(WorldContract.perimeter_footprints(map_size))
	return footprints


func _blocked(cell: Vector2i, footprints: Array[Rect2]) -> bool:
	return _box_blocked(Vector2(cell) + Vector2(0.5, 0.5), footprints)


# Whether the farmer's box centred on a logical grid point overlaps a footprint.
func _box_blocked(centre: Vector2, footprints: Array[Rect2]) -> bool:
	var half := WorldContract.PLAYER_HALF_EXTENT
	var box := Rect2(centre - Vector2.ONE * half, Vector2.ONE * half * 2.0)
	for footprint in footprints:
		if box.intersects(footprint):
			return true
	return false


# A real Enter key event: the market confirm and Kumo Mart read the key
# itself, so Space (also ui_accept) never confirms.
func _tap_key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = false
	Input.parse_input_event(event)
	await get_tree().process_frame
	_log("tap_key", {"key": OS.get_keycode_string(keycode)})


func _hold(action: StringName, seconds: float) -> void:
	_busy = true
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().create_timer(seconds).timeout
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)
	await get_tree().process_frame
	_busy = false
	_log("hold", {"action": action, "seconds": seconds})


func _tap(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)
	await get_tree().process_frame
	_log("tap", {"action": action})


## HPA-955: the locale buttons rebuild from the HUD's last snapshot the way
## _on_settings_changed() does, minus apply_settings() because no setting is
## stored. The log names the locale and one translated caption from the open
## surface so the MCP run can verify the language took before capturing.
func _set_ui_locale(locale: String, event_name: String) -> void:
	TranslationServer.set_locale(locale)
	var world := _world()
	if world != null:
		var hud := world.hud
		if not hud._last_snapshot.is_empty():
			hud.render(hud._last_snapshot)
		hud._reconcile_modal_presentation()
	await get_tree().process_frame
	await get_tree().process_frame
	_log(event_name, {
		"locale": TranslationServer.get_locale(),
		"caption": _surface_caption(world),
	})


## Reads the translated caption of the topmost visible surface. Hidden controls
## never count; the HUD's visible seed name is the fallback while the chrome is
## up with no blocking modal.
func _surface_caption(world: WorldShell) -> String:
	if world == null:
		return ""
	var hud := world.hud
	var overlay := hud._onboarding_overlay
	if overlay != null and overlay.is_opening_visible():
		return _prologue_caption(overlay)
	# Topmost visible modal surface first, so a panel over another one wins.
	var root_children := hud._root.get_children()
	for index in range(root_children.size() - 1, -1, -1):
		var child := root_children[index] as Control
		if child == null or child == overlay or not child.is_visible_in_tree():
			continue
		var caption := _panel_caption(hud, child)
		if caption != "":
			return caption
	if (
		hud._chrome != null
		and hud._chrome.is_visible_in_tree()
		and not hud.has_blocking_modal()
	):
		return _first_label_caption([
			hud.seed_slot_row().picked_name_label() if hud.seed_slot_row() != null else null,
			hud._chrome.get_node_or_null("ClockCard/Row/Date/Day") as Label,
			hud._chrome.get_node_or_null("ClockCard/Row/Date/Season") as Label,
		])
	return ""


func _panel_caption(hud: GameHud, surface: Control) -> String:
	if surface == hud._shop_panel:
		return _first_label_caption([
			hud._shop_panel._action,
			hud._shop_panel.find_child("Title", true, false) as Label,
		])
	if surface == hud._shipping_panel:
		return _first_label_caption([hud._shipping_panel._action, hud._shipping_panel._sub])
	if surface == hud._bag_panel:
		return _bag_caption(hud._bag_panel)
	if surface == hud._almanac_panel:
		return _almanac_caption(hud._almanac_panel)
	if surface == hud._calendar_panel:
		return _calendar_caption(hud._calendar_panel)
	if surface == hud._kumo_panel:
		return _kumo_caption(hud._kumo_panel)
	if surface == hud._sleep_panel:
		return _first_label_caption([hud._sleep_panel._question, hud._sleep_panel._wake_day])
	if surface == hud._market_panel:
		return _market_caption(hud._market_panel)
	if surface == hud._truck_panel:
		return _truck_caption(hud._truck_panel)
	if surface == hud._workbench_panel:
		return _first_label_caption([hud._workbench_panel._action])
	if surface == hud._decorate_panel:
		return _decorate_caption(hud._decorate_panel)
	if surface == hud._dialogue_panel:
		return _dialogue_caption(hud._dialogue_panel)
	if surface == hud._morning_summary_panel:
		return _first_label_caption([hud._morning_summary_panel._action_text])
	if surface == hud._month_report_panel:
		return _month_report_caption(hud._month_report_panel)
	if surface == hud._travel_overlay:
		return _first_label_caption([
			hud._travel_overlay._title,
			hud._travel_overlay._duration,
		])
	if surface == hud._settings_panel:
		return _settings_caption(hud._settings_panel)
	if surface == hud._messages_panel:
		return _first_label_caption([
			hud._messages_panel.find_child("Role", true, false) as Label,
		])
	if surface == hud._story_scene_panel:
		return _first_label_caption([hud._story_scene_panel._chapter])
	if surface == hud._pause_panel:
		if hud._pause_panel.is_showing_controls():
			return _label_caption(hud._pause_panel._controls_title)
		return _first_label_caption([
			hud._pause_panel._action_label,
			hud._pause_panel._day,
		])
	return ""


func _prologue_caption(overlay: OnboardingOverlay) -> String:
	var opening := overlay.get_node("OpeningPanel") as LinePlayer
	if opening == null or not opening.is_visible_in_tree():
		return ""
	var caption := opening.visible_text()
	if caption != "":
		return caption
	return _label_caption(opening.find_child("Prologue", true, false) as Label)


func _bag_caption(bag: BagPanel) -> String:
	if bag.is_sheet_open():
		var sheet := _first_label_caption([bag._sheet_name])
		if sheet != "":
			return sheet
		return _button_caption(bag._confirm_button)
	var caption := _first_label_caption([bag._detail_title, bag._detail_description])
	if caption != "":
		return caption
	if bag._info_card.is_visible_in_tree():
		return _label_caption(bag._info_title)
	return ""


func _almanac_caption(almanac: AlmanacPanel) -> String:
	var caption := _label_caption(almanac._name)
	if caption != "":
		return caption
	var growth := almanac.find_child("Growth", true, false) as Control
	if growth != null:
		return _label_caption(growth.find_child("Caption", true, false) as Label)
	return ""


func _calendar_caption(calendar: CalendarPanel) -> String:
	var caption := _first_label_caption([calendar._month_title, calendar._market_note])
	if caption != "":
		return caption
	var coming_up := calendar.find_child("ComingUp", true, false) as Control
	if coming_up != null:
		return _label_caption(coming_up.find_child("Title", true, false) as Label)
	return ""


func _kumo_caption(kumo: KumoMartPanel) -> String:
	if kumo.is_sheet_open():
		var sheet := _first_label_caption([kumo._sheet_name])
		if sheet != "":
			return sheet
		return _button_caption(kumo._order_button)
	var button := _button_caption(kumo._buy_button)
	if button != "":
		return button
	var tile: Dictionary = kumo._tiles.get(kumo.selected_item(), {})
	return _label_caption(tile.get("name") as Label)


func _market_caption(market: MarketConfirmPanel) -> String:
	var caption := _label_caption(market._day)
	if caption != "":
		return caption
	var title := market.find_child("Title", true, false) as Label
	if title != null:
		caption = _label_caption(title)
		if caption != "":
			return caption
	return _button_caption(market.find_child("Confirm", true, false) as Button)


func _truck_caption(truck: TruckPanel) -> String:
	var caption := _label_caption(truck._subtitle)
	if caption != "":
		return caption
	return _button_caption(truck._drive)


func _decorate_caption(decorate: DecoratePanel) -> String:
	var caption := _label_caption(decorate._count_label)
	if caption != "":
		return caption
	caption = _label_caption(decorate._empty_label)
	if caption != "":
		return caption
	var tag := decorate.find_child("Tag", true, false) as Control
	if tag != null:
		return _label_caption(tag.find_child("Text", true, false) as Label)
	return ""


func _dialogue_caption(dialogue: DialoguePanel) -> String:
	return _first_label_caption([
		dialogue._esc_text,
		dialogue._action_text,
		dialogue._line,
	])


func _month_report_caption(report: MonthReportPanel) -> String:
	for caption_label in report._captions:
		var caption := _label_caption(caption_label as Label)
		if caption != "":
			return caption
	return _button_caption(report._start)


func _settings_caption(settings: SettingsPanel) -> String:
	for row_name in settings._row_names:
		var caption := _label_caption(row_name as Label)
		if caption != "":
			return caption
	return ""


func _first_label_caption(labels: Array) -> String:
	for value in labels:
		var caption := _label_caption(value as Label)
		if caption != "":
			return caption
	return ""


## Only a visible label counts as evidence; atr() gives the displayed text for
## labels auto-translating raw source keys.
func _label_caption(label: Label) -> String:
	if label == null or not label.is_visible_in_tree():
		return ""
	var shown := label.atr(label.text)
	return shown if shown.strip_edges() != "" else ""


func _button_caption(button: Button) -> String:
	if button == null or not button.is_visible_in_tree():
		return ""
	return _label_caption(button.find_child("Text", true, false) as Label)


## HPA-955: toggles the main window between the 1920x1080 design canvas and
## its 960x540 minimum; presentation only.
func _toggle_small_window() -> void:
	var window := get_window()
	window.size = (
		UiSettings.WINDOW_SIZE if window.size == UiSettings.MIN_WINDOW_SIZE
		else UiSettings.MIN_WINDOW_SIZE
	)
	await get_tree().process_frame
	_log("small_window", {"size": window.size})


func _set_move(action: StringName, pressed: bool) -> void:
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _release_moves() -> void:
	for action in MOVE_ACTIONS:
		Input.action_release(action)


## HPA-1276 held-work evidence: a real use_action press (held, not tapped)
## plus a held move_right walk the clean (x+y=40) field diagonal
## (17,23) -> (18,22) -> (19,21) -> (20,20). Every cell on it is untilled
## and none is a capture target, so the pose lock paces one till per cell
## while the held move carries the farmer between them. Samples log every
## 250 ms with cell/playing/target/stamina; the closing hold_walk event
## summarizes pose count, cells worked and the return to idle.
func _hold_farm_walk() -> void:
	_begin_operation()
	_release_moves()
	var world := _world()
	if world == null or player() == null or _map_name() != "farm":
		_log("hold_walk_failed", {"reason": "not_farm"})
		_set_state("Error")
		_end_operation()
		return
	var stand := WorldMath.grid_to_world(Vector2(HOLD_WALK_STAND) + Vector2(0.5, 0.5))
	if not await _walk_to(stand, "hold_walk_start"):
		_end_operation()
		return
	if not await _face_via_input(WorldMath.Facing.RIGHT):
		_log("hold_walk_failed", {"reason": "facing", "actual": player().facing})
		_set_state("Error")
		_end_operation()
		return
	# A real pressed InputEventAction starts the hold; Input.action_press
	# would only set polled state and _unhandled_input would never see it.
	var down := InputEventAction.new()
	down.action = &"use_action"
	down.pressed = true
	Input.parse_input_event(down)
	_set_move(&"move_right", true)
	var start_ms := Time.get_ticks_msec()
	var deadline := start_ms + int(HOLD_WALK_SECONDS * 1000.0)
	var next_sample := start_ms
	var samples: Array = []
	while Time.get_ticks_msec() < deadline:
		var now := Time.get_ticks_msec()
		if now >= next_sample:
			next_sample += HOLD_WALK_SAMPLE_MS
			var record := {
				"t_ms": now - start_ms,
				"cell": WorldMath.world_to_grid(player().global_position),
				"playing": player().is_action_playing(),
				"target": player().current_target_cell(),
				"stamina": world._session.snapshot()["stamina"],
			}
			samples.append(record)
			_log("hold_walk_tick", record)
		await get_tree().process_frame
	_set_move(&"move_right", false)
	var up := InputEventAction.new()
	up.action = &"use_action"
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame
	var idle := await _wait_pose_idle(3000)
	_log("hold_walk", {
		"seconds": HOLD_WALK_SECONDS,
		"stand": HOLD_WALK_STAND,
		"direction": "move_right",
		"samples": samples,
		"pose_samples": samples.filter(func(s): return s["playing"]).size(),
		"idle_after_release": idle,
	})
	_set_state("HoldWalkDone" if idle else "Error")
	_end_operation()


## HPA-1276 test-only capture step: one queued shot per press. Starts from
## idle, walks to the shot's stance, verifies the faced work target and the
## previewed action, taps the real use_action once, then saves the rendered
## viewport on the pose's column-2 frame — all inside this busy section, so
## no MCP round trip can land mid-pose. A missed column, a refused press or
## a wrong target logs capture_failed and keeps the queue index for a retry;
## only a saved PNG advances it. Busy and move state always clear on exit.
func _capture_action() -> void:
	_begin_operation()
	_release_moves()
	if log_file == null:
		_set_state("CaptureError_log_open")
		_end_operation()
		if status != null:
			status.text = "MCP acceptance: CaptureError_log_open (%s)" % log_path
		return
	var world := _world()
	if world == null or player() == null:
		_log("capture_failed", {"reason": "no_world"})
		_set_state("Error")
		_end_operation()
		return
	if _capture_index >= CAPTURE_SHOTS.size():
		_log("capture_done", {
			"shots": CAPTURE_SHOTS.size(),
			"saved": _capture_saved,
			"missed": _capture_missed,
		})
		# One boot is one capture session and the queue is a fixed
		# checklist, so a drained queue has nothing left to run: re-pressing
		# re-asserts the same terminal state. CaptureDone must only ever
		# appear when this session's missed tally is zero — a re-press can
		# never launder a missed capture into a clean terminal state.
		_set_state(
			"CaptureDone" if _capture_missed == 0
			else "CaptureDone_missed%d" % _capture_missed
		)
		_end_operation()
		return
	var shot: Dictionary = CAPTURE_SHOTS[_capture_index]
	var label := String(shot["label"])
	if _map_name() != String(shot["map"]):
		_log("capture_wait_map", {"label": label, "need": shot["map"], "have": _map_name()})
		_set_state("Awaiting_%s" % shot["map"])
		_end_operation()
		return
	var outcome := await _capture_shot_body(shot)
	if outcome == CaptureResult.RETRY:
		_set_state("Error")
	else:
		_capture_index += 1
		if outcome == CaptureResult.SAVED:
			_capture_saved += 1
			if _capture_index < CAPTURE_SHOTS.size():
				_set_state("Captured_%s" % label)
		else:
			_capture_missed += 1
			if _capture_index < CAPTURE_SHOTS.size():
				_set_state("Missed_%s" % label)
		if _capture_index >= CAPTURE_SHOTS.size():
			# Missed shots must stay visible at the end: the summary event
			# and the terminal state both carry the count, so a partially
			# captured queue can never read as a clean CaptureDone.
			_log("capture_summary", {
				"saved": _capture_saved,
				"missed": _capture_missed,
				"session": _capture_session,
			})
			_set_state(
				"CaptureDone" if _capture_missed == 0
				else "CaptureDone_missed%d" % _capture_missed
			)
	_release_moves()
	_end_operation()


## Returns CaptureResult: RETRY keeps the queue index for another press;
## SAVED advanced past a written PNG; MISSED advanced past a shot no cell
## can perform (logged, never retried into a wedge).
func _capture_shot_body(shot: Dictionary) -> int:
	var world := _world()
	var label := String(shot["label"])
	# An empty session means the boot's mint failed: there is no directory
	# this boot owns, so the shot misses honestly instead of letting a
	# later save land in — or create — evidence another session may own.
	# The id is per-boot, so a failed mint stays failed for this boot.
	if _capture_session.is_empty():
		_log("capture_failed", {"label": label, "reason": "session_unreserved"})
		return CaptureResult.MISSED
	if not _pending_capture_write.is_empty():
		return _retry_pending_capture_write()
	var target_cell: Variant = _capture_target_cell(shot)
	if target_cell == null:
		_log("capture_failed", {"label": label, "reason": "no_valid_target", "action": shot["action"]})
		return CaptureResult.MISSED
	var goal := _capture_goal(shot, target_cell)
	if not await _walk_to(goal["position"], label):
		return CaptureResult.RETRY
	if not await _face_via_input(int(goal["facing"])):
		_log("capture_failed", {
			"label": label, "reason": "facing",
			"expected": goal["facing"], "actual": player().facing,
		})
		return CaptureResult.RETRY
	var target: Variant = world._work_target()
	if target != goal["cell"]:
		_log("capture_failed", {"label": label, "reason": "target", "want": goal["cell"], "got": target})
		return CaptureResult.RETRY
	if not await _wait_pose_idle():
		_log("capture_failed", {"label": label, "reason": "pose_stuck_before_press"})
		return CaptureResult.RETRY
	var preview: Dictionary = world._session.preview_target_action(target)
	if preview.get("action") != shot["action"] or not CAPTURE_SUCCESS_CODES.has(preview.get("code")):
		_log("capture_failed", {
			"label": label, "reason": "unexpected_action",
			"expected": shot["action"], "actual": preview.get("action"),
			"code": preview.get("code"), "cost": preview.get("cost"),
		})
		return CaptureResult.RETRY
	await _tap(&"use_action")
	return await _capture_pose_frame(shot, int(goal["facing"]))


## Retries only the write/verify step for a frame whose action already
## landed. Success publishes the original capture metadata and advances the
## queue; failure leaves the pending write intact for the next press.
func _retry_pending_capture_write() -> int:
	var label := String(_pending_capture_write["label"])
	var failure := _write_capture_bytes(
		String(_pending_capture_write["path"]),
		_pending_capture_write["bytes"],
	)
	if failure == "" and _log("capture", _pending_capture_write["metadata"]) == OK:
		_pending_capture_write.clear()
		return CaptureResult.SAVED
	if failure == "":
		failure = "log_write"
	_log("capture_failed", {"label": label, "reason": failure, "write_retry": true})
	return CaptureResult.RETRY


## The cell this attempt will press. The shot's named cell wins while its
## preview still offers the shot's action with a success code; when an
## earlier press already worked it (a missed capture keeps the queue on the
## same shot), the first farm-patch cell that still previews the action is
## a fresh target instead — a retry never presses a stale cell. Null means
## no cell can perform the action, so the shot counts as missed.
func _capture_target_cell(shot: Dictionary) -> Variant:
	var world := _world()
	if world == null:
		return null
	var session := world._session
	var wanted: Variant = shot.get("cell", shot.get("spot"))
	if _capture_preview_ok(session, wanted, shot["action"]) and _capture_stance_reachable(shot, wanted):
		return wanted
	if not shot.has("cell"):
		return null
	var patch := WorldContract.FARM_PATCH
	for y in range(patch.position.y, patch.end.y):
		for x in range(patch.position.x, patch.end.x):
			var cell := Vector2i(x, y)
			if cell == wanted:
				continue
			if not _capture_preview_ok(session, cell, shot["action"]):
				continue
			if not _capture_stance_reachable(shot, cell):
				continue
			_log("capture_retarget", {"label": shot["label"], "from": wanted, "to": cell})
			return cell
	return null


## A resolved farm cell only counts if its stance — one TARGET_OFFSETS
## step off along the shot's facing — is open ground the walker can path
## to from where the farmer stands. A preview-valid cell behind a fence
## (e.g. a DOWN-facing retry whose stance lands on a fence cell) would
## otherwise wedge the queue on walk_error forever.
func _capture_stance_reachable(shot: Dictionary, cell: Variant) -> bool:
	if shot.has("spot") or player() == null:
		return true
	var offset: Vector2i = WorldMath.TARGET_OFFSETS[int(shot["facing"])]
	var stand := Vector2i(cell) - offset
	if _blocked(stand, _footprints()):
		return false
	return not _path(
		WorldMath.grid_cell_at_world(player().global_position), stand
	).is_empty()


func _capture_preview_ok(session: GameSession, cell: Variant, action: Variant) -> bool:
	var preview: Dictionary = session.preview_target_action(cell)
	return (
		preview.get("action") == action
		and CAPTURE_SUCCESS_CODES.has(preview.get("code"))
	)


## The stance for one shot: farm entries stand one TARGET_OFFSETS step off
## the resolved target cell; hills entries reuse the spot walk's nearest
## open side.
func _capture_goal(shot: Dictionary, target_cell: Vector2i) -> Dictionary:
	var label := String(shot["label"])
	if shot.has("spot"):
		return _spot_pose(shot["spot"], shot["footprint"], label)
	var offset: Vector2i = WorldMath.TARGET_OFFSETS[int(shot["facing"])]
	var stand := target_cell - offset
	# Stand ~0.3 cell toward the target, not on the cell centre: the raw
	# probe then lands mid-cell instead of on the corner that the facing
	# edge-rule resolves, so the 2.5 px walk tolerance cannot flip the
	# target to a neighbour. Still well inside the stand cell.
	var lead := Vector2(offset) * 0.3
	return {
		"cell": target_cell,
		"label": label,
		"position": WorldMath.grid_to_world(Vector2(stand) + Vector2(0.5, 0.5) + lead),
		"facing": int(shot["facing"]),
	}


func _wait_pose_idle(timeout_ms := 2000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if _world() == null or player() == null:
			return false
		if not player().is_action_playing():
			return true
		await get_tree().physics_frame
	return false


## Waits for the pose's column-2 paint, then freezes the tree for exactly
## one draw. Software rendering (llvmpipe) can run several physics ticks
## per drawn frame, so column 2's ~83 ms window can pass between two draws
## and never reach the screen; pausing on the physics_frame resume that
## first sees column 2 stops the next _paint_action before it can advance,
## and the paused state is what the next draw renders. frame_post_draw
## still fires while paused, so the grab below always holds column 2 —
## an idle or follow-through frame never saves. The draw wait is bounded
## by wall clock (the tree stays paused, so physics_frame cannot tick):
## on timeout the pause lifts, moves clear and the shot counts as missed.
## Every failure is logged and keeps the queue.
func _capture_pose_frame(shot: Dictionary, facing: int) -> int:
	var label := String(shot["label"])
	var sprite := player().player_sprite
	var ticks := CAPTURE_WAIT_TICKS
	var column_seen := false
	while ticks > 0:
		await get_tree().physics_frame
		ticks -= 1
		if not player().is_action_playing():
			_log("capture_failed", {
				"label": label, "reason": "pose_ended_before_column",
				"last_frame": sprite.frame,
			})
			return CaptureResult.RETRY
		if sprite.frame % sprite.hframes == CAPTURE_POSE_COLUMN:
			column_seen = true
			break
	if not column_seen:
		_log("capture_failed", {
			"label": label, "reason": "column_missed",
			"last_frame": sprite.frame, "playing": player().is_action_playing(),
		})
		return CaptureResult.RETRY
	get_tree().paused = true
	var drew := {"v": false}
	var on_draw := func() -> void: drew["v"] = true
	RenderingServer.frame_post_draw.connect(on_draw, CONNECT_ONE_SHOT)
	var deadline := Time.get_ticks_msec() + CAPTURE_DRAW_TIMEOUT_MS
	# ignore_time_scale keeps the wall-clock bound honest even if a test or
	# fixture ever slows Engine.time_scale; process_always stays default so
	# the timer still ticks while the tree is paused.
	while not drew["v"] and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(CAPTURE_DRAW_POLL_SEC, true, false, true).timeout
	if RenderingServer.frame_post_draw.is_connected(on_draw):
		RenderingServer.frame_post_draw.disconnect(on_draw)
	get_tree().paused = false
	if not drew["v"]:
		_release_moves()
		# A stalled renderer is a missed capture, not a retry: the press
		# already landed, so the cell is consumed and the shot advances.
		_log("capture_failed", {"label": label, "reason": "draw_wait_timeout"})
		return CaptureResult.MISSED
	var gate := _capture_gate_failure(shot, facing)
	if gate != "":
		_log("capture_failed", {"label": label, "reason": gate})
		return CaptureResult.RETRY
	var failure := _save_capture_frame(label, sprite)
	if failure != "":
		_log("capture_failed", {"label": label, "reason": failure})
		return CaptureResult.RETRY
	return CaptureResult.SAVED


## Last gate before the PNG write, checked synchronously in the same frame
## the draw unpaused (no await may intervene or the pose advances): the
## pose must still be live on the expected action's column-2 frame of the
## pose sheet, with the matching tool overlay and facing. Anything else
## means the viewport would save an idle, follow-through or wrong-pose
## frame, so the shot counts as a miss instead of writing bad evidence.
func _capture_gate_failure(shot: Dictionary, facing: int) -> String:
	var sprite := player().player_sprite
	var overlay := player().tool_overlay
	if not player().is_action_playing():
		return "pose_not_playing"
	if player().facing != facing:
		return "facing_mismatch"
	# Effective visibility, not just the flag: a sprite hidden by itself or
	# any ancestor would save an empty actor even with a perfect region.
	if not sprite.is_visible_in_tree():
		return "pose_not_visible"
	if not sprite.region_enabled:
		return "pose_region_disabled"
	if sprite.texture != PlayerController.ACTION_POSE_TEXTURE:
		return "pose_texture_mismatch"
	# Both sprites must sit on the sheets' 4x4 grid, or the facing/column
	# frame math the gate just verified would not match the pixels saved.
	if sprite.hframes != CAPTURE_SPRITE_GRID or sprite.vframes != CAPTURE_SPRITE_GRID:
		return "pose_grid_mismatch"
	if overlay.hframes != CAPTURE_SPRITE_GRID or overlay.vframes != CAPTURE_SPRITE_GRID:
		return "tool_grid_mismatch"
	var entry: Array = PlayerController.ACTION_POSES.get(shot["action"], [])
	if entry.is_empty():
		return "no_pose_mapping"
	var pose_region := Rect2(Vector2(256 * int(entry[0]), 0), Vector2(256, 384))
	if sprite.region_rect != pose_region:
		return "pose_region_mismatch"
	if sprite.frame != facing * sprite.hframes + CAPTURE_POSE_COLUMN:
		return "frame_mismatch"
	var tool_block := int(entry[1])
	if tool_block >= 0:
		if not overlay.is_visible_in_tree() or not overlay.region_enabled:
			return "tool_overlay_missing"
		if overlay.texture != PlayerController.TOOL_OVERLAY_TEXTURE:
			return "tool_texture_mismatch"
		var tool_region := Rect2(Vector2(256 * tool_block, 0), Vector2(256, 384))
		if overlay.region_rect != tool_region or overlay.frame != sprite.frame:
			return "tool_region_mismatch"
	elif overlay.is_visible_in_tree():
		return "unexpected_tool_overlay"
	return ""


## Per-boot capture-session id, or "" when no directory name could be
## reserved — an invalid session makes every capture miss rather than
## write evidence into a directory this boot does not own.
func _mint_capture_session() -> String:
	return _unique_capture_session(
		"s%d-%s" % [
			int(Time.get_ticks_msec()),
			Crypto.new().generate_random_bytes(8).hex_encode(),
		]
	)


## Returns a session name whose directory this boot created — and therefore
## owns — or "" when reservation failed. make_dir_absolute is the
## reservation: OK means the name is ours from that instant, and the old
## dir_exists probe's TOCTOU window is gone. ERR_ALREADY_EXISTS only counts
## as a taken name when the directory is really there (some platforms map
## unrelated mkdir failures onto it), so anything else fails fast instead
## of suffixing forever; the attempt cap bounds even a genuinely crowded
## name space.
func _unique_capture_session(base: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CAPTURE_DIR))
	var session := base
	for attempt in CAPTURE_SESSION_MAX_ATTEMPTS:
		var absolute := ProjectSettings.globalize_path(CAPTURE_DIR.path_join(session))
		var err := DirAccess.make_dir_absolute(absolute)
		if err == OK:
			return session
		if err != ERR_ALREADY_EXISTS or not DirAccess.dir_exists_absolute(absolute):
			return ""
		session = "%s-%d" % [base, attempt + 1]
	return ""


## Grabs the just-drawn viewport, encodes it once and writes the PNG. Returns
## "" on success (logging the capture event itself) or the failure reason. A
## write/verify failure keeps the encoded bytes and metadata pending so the
## next CaptureAction retries the write without repeating the work action.
func _save_capture_frame(label: String, sprite: Sprite2D) -> String:
	if _capture_session.is_empty():
		return "session_unreserved"
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return "empty_frame"
	return _save_capture_image(label, sprite, image)


## Headless GUT cannot read the dummy viewport texture, so the write/verify
## pipeline sits behind this image-in helper; MCP captures always use
## _save_capture_frame above.
func _save_capture_image(label: String, sprite: Sprite2D, image: Image) -> String:
	if _capture_session.is_empty():
		return "session_unreserved"
	var png_bytes := image.save_png_to_buffer()
	if png_bytes.is_empty():
		return "encode_png"
	var session_dir := CAPTURE_DIR.path_join(_capture_session)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(session_dir))
	var path := session_dir.path_join("%s.png" % label)
	var metadata := {
		"label": label,
		"path": path,
		"session": _capture_session,
		"frame": sprite.frame,
		"column": sprite.frame % sprite.hframes,
		"facing": player().facing,
		"region_rect": sprite.region_rect,
		"pose_playing": player().is_action_playing(),
		"region_enabled": sprite.region_enabled,
		"target": _world()._work_target(),
		"map": _map_name(),
	}
	var failure := _write_capture_bytes(path, png_bytes)
	if failure == "" and _log("capture", metadata) != OK:
		failure = "log_write"
	if failure != "":
		_pending_capture_write = {
			"label": label,
			"path": path,
			"bytes": png_bytes,
			"metadata": metadata,
		}
		return failure
	return ""


## Writes the complete encoded PNG, closes it, then reads the closed file back
## before success. Image.save_png() can miss a buffered close failure on Unix;
## comparing the bytes on disk is the evidence boundary that matters here.
func _write_capture_bytes(path: String, bytes: PackedByteArray) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "save_png_open"
	file.store_buffer(bytes)
	var write_error := file.get_error()
	file.flush()
	var flush_error := file.get_error()
	file.close()
	if write_error != OK or flush_error != OK:
		return "save_png_write"
	if not _capture_file_matches(path, bytes):
		return "save_png_verify"
	return ""


func _capture_file_matches(path: String, bytes: PackedByteArray) -> bool:
	return FileAccess.get_file_as_bytes(path) == bytes


func _world() -> WorldShell:
	return app.get_node_or_null("World") as WorldShell


func player() -> PlayerController:
	return _world().player


func _log(event_name: String, data: Dictionary) -> Error:
	if log_file == null:
		return ERR_FILE_CANT_WRITE
	var world := _world()
	var entry := {
		"t_ms": Time.get_ticks_msec(),
		"event": event_name,
		"data": data,
	}
	if world != null:
		var snapshot: Dictionary = world._session.snapshot()
		entry["state"] = {
			"map": _map_name(),
			"player_cell": WorldMath.world_to_grid(player().global_position),
			"player_position": player().global_position,
			"camera_zoom": (player().get_node("Camera2D") as Camera2D).zoom.x,
			"facing": player().facing,
			"target": player().current_target_cell(),
			"day": snapshot["day"],
			"time_minutes": snapshot["time_minutes"],
			"money": snapshot["money"],
			"stamina": snapshot["stamina"],
			"modal": world.hud.has_blocking_modal(),
			"prompt": world.hud.prompt_text(),
			"toast": world.hud.toast_text(),
			"location": snapshot["location"],
			"furniture": snapshot["furniture"],
			"decorate": _decorate_state(world),
			"bag": snapshot["bag"],
			"warehouse": snapshot["warehouse"],
			"warehouse_level": snapshot["warehouse_level"],
			"owned_tools": snapshot["owned_tools"],
			"pending_shipment": snapshot["pending_shipment"],
			"seed_slots": _slot_names(snapshot["seed_slots"]),
			"picked_slot": int(snapshot["picked_slot"]),
			"selected_seed": String(snapshot["selected_seed"]),
		}
	var line := JSON.stringify(entry)
	var start_position := int(log_file.get_position())
	if not log_file.store_line(line):
		_truncate_failed_log_write(start_position)
		return ERR_FILE_CANT_WRITE
	log_file.flush()
	var expected_end := start_position + line.to_utf8_buffer().size() + 1
	if int(log_file.get_length()) != expected_end:
		_truncate_failed_log_write(start_position)
		return ERR_FILE_CANT_WRITE
	return OK


## close() cannot recover a short write already on disk. Roll the log back
## to the failed entry's start so a retry never concatenates JSON records.
func _truncate_failed_log_write(start_position: int) -> void:
	if log_file == null:
		return
	var path := log_file.get_path()
	log_file.close()
	var repaired := FileAccess.open(path, FileAccess.READ_WRITE)
	if repaired == null:
		log_file = null
		return
	var repair_position := mini(start_position, int(repaired.get_length()))
	if repaired.resize(repair_position) != OK:
		repaired.close()
		log_file = null
		return
	repaired.seek_end()
	log_file = repaired

## The decorate mode's cursor cell, chosen piece and flip while it is open.
func _decorate_state(world: WorldShell) -> Variant:
	var decorate := world.hud.find_child("DecoratePanel", true, false) as DecoratePanel
	if decorate == null or not decorate.visible:
		return null
	return {
		"cell": decorate.cursor_cell(),
		"item": decorate.selected_item(),
		"flipped": decorate.is_flipped(),
	}

## HPA-1113 read-only HUD and phone state for the MCP action log: clock text,
## each Wallet segment's value and visibility, the active seed, the eight seed
## slots, picked slot and selected seed, HUD element rectangles, open app
## panels, PausePanel.is_showing_controls(), the TutorialCard's visibility,
## the translated hover text of the
## clock card, Market and Bin segments and every visible shortcut tile (the
## HUD row or the phone's AppGrid), the live session time and player position,
## and the HPA-957 surfaces: the unread count, each Messages tile's badge, the
## banner, the story scene's line counter and the open Messages app.
func _hud_state(world: WorldShell) -> Dictionary:
	if world == null:
		return {}
	var hud := world.hud
	var chrome := hud._chrome
	var clock_card := chrome.get_node_or_null("ClockCard") as Control
	var market_segment := chrome.get_node_or_null("Wallet/Market") as Control
	var bin_segment := chrome.get_node_or_null("Wallet/Bin") as Control
	var tutorial := hud._root.get_node_or_null("Notices/TutorialCard") as Control
	var wallet := {}
	for segment_name in ["Money", "Bag", "Market", "Bin"]:
		var segment := chrome.get_node_or_null("Wallet/%s" % segment_name) as Control
		var value := chrome.get_node_or_null("Wallet/%s/Value" % segment_name) as Label
		wallet[segment_name] = {
			"text": _label_text(value),
			"visible": segment != null and segment.is_visible_in_tree(),
		}
	# The HUD row and the phone reuse the same tile node names, and only one
	# surface can show at a time: the chrome hides under a modal, and the
	# phone's grid and Controls tile hide while Pause is closed or its
	# Controls view is up.
	var shortcuts := {}
	var app_tiles := {}
	var app_badges := {}
	for bar in [
		chrome.get_node_or_null("Shortcuts") as Control,
		hud._pause_panel.find_child("AppGrid", true, false) as Control,
		hud._pause_panel.find_child("Actions", true, false) as Control,
	]:
		if bar == null:
			continue
		for node in bar.find_children("*", "", true, false):
			var tile := node as Control
			if tile == null or not tile.is_visible_in_tree() or tile.tooltip_text == "":
				continue
			var tile_name := String(tile.name)
			shortcuts[tile_name] = tr(tile.tooltip_text)
			app_tiles[tile_name] = _rect_state(tile)
			app_badges[tile_name] = _rect_state(tile.get_node_or_null("Surface/KeyBadge") as Control)
	var snapshot: Dictionary = world._session.snapshot()
	return {
		"clock": _label_text(chrome.get_node_or_null("ClockCard/Row/Clock") as Label),
		"wallet": wallet,
		"seed": {
			"name": hud.seed_slot_row().picked_name_text() if hud.seed_slot_row() != null else "",
			"count": hud.seed_slot_row().slot_count_text(hud.seed_slot_row().picked_slot()) if hud.seed_slot_row() != null else "",
		},
		"seed_slots": _slot_names(snapshot["seed_slots"]),
		"picked_slot": int(snapshot["picked_slot"]),
		"selected_seed": String(snapshot["selected_seed"]),
		"rects": {
			"slot_row": _rect_state(hud.seed_slot_row()),
			"app_tiles": app_tiles,
			"app_badges": app_badges,
			"unread_badges": {
				"hud": _rect_state(chrome._messages_tile.get_node_or_null("Unread") as Control),
				"phone": _rect_state(hud._pause_panel._messages_tile.get_node_or_null("Unread") as Control),
			},
			"tutorial": _rect_state(tutorial),
			"banner": _rect_state(chrome._banner),
			"wallet": _rect_state(chrome._wallet),
			"clock": _rect_state(clock_card),
			"stamina": _rect_state(chrome.get_node_or_null("Stamina") as Control),
		},
		"panels": {
			"bag": hud._bag_panel.is_visible_in_tree(),
			"almanac": hud._almanac_panel.is_visible_in_tree(),
			"calendar": hud._calendar_panel.is_visible_in_tree(),
			"kumo_mart": hud._kumo_panel.is_visible_in_tree(),
			"pause": hud._pause_panel.is_visible_in_tree(),
			"settings": hud._settings_panel.is_visible_in_tree(),
			"messages": hud._messages_panel.is_visible_in_tree(),
		},
		"controls": hud._pause_panel.is_showing_controls(),
		"tutorial_visible": tutorial != null and tutorial.is_visible_in_tree(),
		"hover": {
			"clock": tr(clock_card.tooltip_text) if clock_card != null else "",
			"market": tr(market_segment.tooltip_text) if market_segment != null else "",
			"bin": tr(bin_segment.tooltip_text) if bin_segment != null else "",
			"shortcuts": shortcuts,
		},
		"time_minutes": int(snapshot["time_minutes"]),
		"player_position": player().global_position,
		"unread": StoryRules.unread_count(snapshot),
		"badges": {
			"hud": _badge_state(chrome._messages_tile),
			"phone": _badge_state(hud._pause_panel._messages_tile),
		},
		"banner": {
			"text": _label_text(chrome._banner_preview) if chrome._banner.visible else "",
			"visible": chrome._banner.is_visible_in_tree(),
		},
		"story_scene": _story_scene_state(hud._story_scene_panel),
		"messages": _messages_state(hud._messages_panel),
	}

func _slot_names(raw: Array) -> Array[String]:
	var names: Array[String] = []
	for entry in raw:
		names.append(String(entry))
	return names

func _rect_state(node: Control) -> Dictionary:
	if node == null:
		return {"visible": false, "rect": [0.0, 0.0, 0.0, 0.0]}
	var r := node.get_global_rect()
	return {
		"visible": node.is_visible_in_tree(),
		"rect": [r.position.x, r.position.y, r.size.x, r.size.y],
	}

## A Messages tile's unread circle: the count it holds, "" for none, and
## whether that circle is on screen now.
func _badge_state(tile: Button) -> Dictionary:
	var circle := tile.get_node_or_null("Unread") as Panel
	return {
		"text": (circle.get_node("Count") as Label).text if circle != null and circle.visible else "",
		"visible": circle != null and circle.is_visible_in_tree(),
	}

## Whether the story scene shows, and its "line / total" counter.
func _story_scene_state(scene: StoryScenePanel) -> Dictionary:
	var shown := scene.is_visible_in_tree()
	return {"visible": shown, "line": scene.line_counter_text() if shown else ""}

## The open Messages app's date pills, NEW pill and scroll offset.
func _messages_state(messages: MessagesPanel) -> Variant:
	if not messages.is_visible_in_tree():
		return null
	return {
		"dates": messages.date_texts(),
		"new": messages.pill_text(),
		"scroll": (messages.find_child("Chat", true, false) as ScrollContainer).scroll_vertical,
	}

## A label's displayed text, auto-translated like every HUD label, whether or
## not the chrome is currently visible.
func _label_text(label: Label) -> String:
	return label.atr(label.text) if label != null else ""


func _set_state(name: String) -> void:
	for child in state.get_children():
		child.free()
	var marker := Node.new()
	marker.name = name
	state.add_child(marker)
	if status != null and not _busy:
		status.text = "MCP acceptance: %s" % name
