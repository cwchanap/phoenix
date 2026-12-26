extends SceneTree
## Headless helper: seeds a current-schema save with a forced weather through
## the real GameSession/SaveRepository so the native rain tour can Continue
## into rainy or sunny weather deterministically. Env: TOUR_WEATHER, and
## PHOENIX_SAVE_PATH pointing at the tour's isolated save file. Set
## TOUR_CAPTURE_CELLS=1 for the HPA-1276 MCP acceptance save: pour_can gets
## one immature, unwatered crop and crouch_plant gets a separate tilled,
## empty cell. Set TOUR_YEN=1 for the HPA-955 MCP acceptance save instead:
## day 31 (31 March, a market day) at day start, 31 sunny weather_history
## entries, money 1000000, turnip x2 in the bag and intro_acknowledged true.
## Set TOUR_HUD=1 for the HPA-1113 MCP acceptance save instead: day 31
## (31 March, a market day) at 19:30, rainy weather with 31 weather_history
## entries, money 1000000, 3 stamina, a full bag of 40 stacks holding only
## Turnip and Potato seeds, a pending_shipment of Turnip x2 and
## intro_acknowledged true.
## Set TOUR_STORY to one of STORY_FIXTURES' names for a story fixture, each
## just before its beat, on the farm: s1_early, s1, s2 and s2_chat (HPA-957;
## s2 also has one ripe Turnip on the driver's STORY_TURNIP_CELL), then s3,
## s3_gen, s35, s4, s5_crops and s5_empty (HPA-958; the last two are the
## evening of 31 May, with spring crops in the field or none, so a night in
## bed and a step outside play S5).
## Set TOUR_SLOTS to `states`, `autumn`, `autumn_parcel`, or `crowded` for the
## PHX-83 seed-slot and crowded-HUD fixtures.
## Evidence-only companion of the native tours; not run in CI.

const CaptureDriverScript := preload("res://tests/native_tour/mcp_acceptance_driver.gd")
## The tilled empty cell `WalkField` faces on the farm patch south-west edge.
const STATES_FIELD_CELL := Vector2i(17, 23)
## Running day, clock minutes and the beats already played (beat id -> day).
## Every chat among them has been read. `field` lays the first farm cells out
## as tilled soil: a [crop key, growth] pair, or null for no crop.
const STORY_FIXTURES := {
	"s1_early": {"day": 1, "minutes": 12 * 60, "story": {}},
	"s1": {"day": 1, "minutes": 18 * 60, "story": {}},
	"s2": {"day": 4, "minutes": 9 * 60, "story": {&"s1_chat": 1}},
	"s2_chat": {"day": 4, "minutes": 21 * 60, "story": {&"s1_chat": 1, &"s2_harvest": 4}},
	"s3": {
		"day": 32, "minutes": 9 * 60,
		"story": {&"s1_chat": 1, &"s2_harvest": 4, &"s2_chat": 4},
	},
	"s3_gen": {
		"day": 33, "minutes": 9 * 60,
		"story": {&"s1_chat": 1, &"s2_harvest": 4, &"s2_chat": 4, &"s3_stone": 32},
	},
	"s35": {
		"day": 42, "minutes": 9 * 60,
		"story": {
			&"s1_chat": 1, &"s2_harvest": 4, &"s2_chat": 4, &"s3_stone": 32, &"s3_gen_san": 32,
		},
	},
	"s4": {
		"day": 76, "minutes": 9 * 60,
		"story": {
			&"s1_chat": 1, &"s2_harvest": 4, &"s2_chat": 4, &"s3_stone": 32, &"s3_gen_san": 33,
			&"s35_cafe": 43,
		},
	},
	"s5_crops": {
		"day": 92, "minutes": 21 * 60,
		"story": {
			&"s1_chat": 1, &"s2_harvest": 4, &"s2_chat": 4, &"s3_stone": 32, &"s3_gen_san": 33,
			&"s35_cafe": 43, &"s4_ledger": 78,
		},
		"field": [
			[&"turnip", 0], [&"turnip", 3], [&"potato", 2], [&"potato", 5],
			[&"strawberry", 1], [&"strawberry", 6],
		],
	},
	"s5_empty": {
		"day": 92, "minutes": 21 * 60,
		"story": {
			&"s1_chat": 1, &"s2_harvest": 4, &"s2_chat": 4, &"s3_stone": 32, &"s3_gen_san": 33,
			&"s35_cafe": 43,
		},
		"field": [null, null, null, null, null, null],
	},
}

func _initialize() -> void:
	var save_path := OS.get_environment("PHOENIX_SAVE_PATH")
	var resolved := ProjectSettings.globalize_path(save_path).simplify_path()
	var default_resolved := ProjectSettings.globalize_path(SaveRepository.DEFAULT_PATH).simplify_path()
	if save_path.is_empty() or resolved == default_resolved:
		push_error("PHOENIX_SAVE_PATH must point to an isolated non-default save file")
		quit(1)
		return
	var rainy: bool = OS.get_environment("TOUR_WEATHER") == "rainy"
	var yen: bool = OS.get_environment("TOUR_YEN") == "1"
	var hud_fixture: bool = OS.get_environment("TOUR_HUD") == "1"
	var story := OS.get_environment("TOUR_STORY")
	var slots_fixture := OS.get_environment("TOUR_SLOTS")
	var session := GameSession.new()
	var state := session.state()
	state["time_minutes"] = GameRules.DAY_START_MINUTES
	state["stamina"] = GameRules.MAX_STAMINA
	if hud_fixture:
		state["day"] = 31
		state["time_minutes"] = 19 * 60 + 30
		state["weather"] = "rainy"
		var rainy_history: Array = []
		for _index in 30:
			rainy_history.append("sunny")
		rainy_history.append(state["weather"])
		state["weather_history"] = rainy_history
		state["money"] = 1000000
		state["stamina"] = 3
		# One full stack of Turnips plus 39 stacks of Potatoes: 40 stacks, and
		# `2` cycles between the only two seed kinds held.
		state["bag"] = {
			&"turnip_seeds": ItemRules.STACK_SIZE,
			&"potato_seeds": ItemRules.STACK_SIZE * (ItemRules.BAG_STACKS - 1),
		}
		state["pending_shipment"][&"turnip"] = 2
	elif yen:
		state["day"] = 31
		state["weather"] = "sunny"
		var sunny_history: Array = []
		for _index in 31:
			sunny_history.append("sunny")
		state["weather_history"] = sunny_history
		state["money"] = 1000000
		state["bag"][&"turnip"] = 2
	elif not story.is_empty():
		var story_error := _seed_story(state, story)
		if story_error != "":
			push_error("Story seed invalid: %s" % story_error)
			quit(1)
			return
	elif not slots_fixture.is_empty():
		var slots_error := _seed_slots(state, slots_fixture)
		if slots_error != "":
			push_error("Slots seed invalid: %s" % slots_error)
			quit(1)
			return
	else:
		state["day"] = 2
		state["weather"] = "rainy" if rainy else "sunny"
		state["weather_history"] = ["sunny", state["weather"]]
	state["intro_acknowledged"] = true
	if OS.get_environment("TOUR_CAPTURE_CELLS") == "1":
		var capture_error := _seed_capture_cells(state)
		if capture_error != "":
			push_error("Capture seed invalid: %s" % capture_error)
			quit(1)
			return
	var error := SessionStateValidator.state_error(state)
	if error != "":
		push_error("Seeded state invalid: %s" % error)
		quit(1)
		return
	var repository := SaveRepository.new(save_path)
	var save_error := repository.save(state)
	print("SEED weather=%s yen=%s hud=%s story=%s slots=%s capture_cells=%s save_error=%d" % [
		state["weather"], str(yen), str(hud_fixture), story, slots_fixture,
		str(OS.get_environment("TOUR_CAPTURE_CELLS") == "1"), save_error,
	])
	quit(0 if save_error == OK else 1)


static func _seed_slots(state: Dictionary, fixture: String) -> String:
	state["weather"] = "sunny"
	state["time_minutes"] = GameRules.DAY_START_MINUTES
	match fixture:
		"states":
			state["day"] = 1
			state["weather_history"] = ["sunny"]
			state["money"] = 15000
			state["seed_slots"] = [
				&"turnip_seeds", &"potato_seeds", &"tomato_seeds",
				&"", &"", &"", &"", &"",
			]
			state["picked_slot"] = 0
			state["bag"] = {
				&"turnip_seeds": 1,
				&"tomato_seeds": 2,
				&"corn_seeds": 2,
			}
			var field_found := false
			var second_found := false
			for tile_value in state["farm"]:
				var tile: Dictionary = tile_value
				if tile["cell"] == STATES_FIELD_CELL:
					tile["tilled"] = true
					tile["crop"] = null
					field_found = true
				elif tile["cell"] == CaptureDriverScript.STORY_TURNIP_CELL:
					tile["tilled"] = true
					tile["crop"] = null
					second_found = true
			if not field_found or not second_found:
				return "states tilled cells are outside the farm save state"
			state["tutorial"][&"farm_basics"] = true
			return ""
		"autumn", "autumn_parcel":
			SeasonFixture.on_day(state, SeasonFixture.AUTUMN_START)
			state["seed_slots"] = [
				&"turnip_seeds", &"potato_seeds", &"strawberry_seeds",
				&"eggplant_seeds", &"melon_seeds", &"tomato_seeds",
				&"corn_seeds",
				&"komatsuna_seeds" if fixture == "autumn" else &"daikon_seeds",
			]
			state["picked_slot"] = 0
			state["bag"] = {}
			state["warehouse"] = {&"sweet_potato_seeds": 4}
			state["money"] = 15000
			return ""
		"crowded":
			state["day"] = 1
			state["time_minutes"] = 18 * 60
			state["weather_history"] = ["sunny"]
			state["money"] = 99999999
			state["pending_shipment"][&"turnip"] = 3
			state["farm"][0]["tilled"] = true
			state["farm"][0]["crop"] = {
				"kind": &"turnip",
				"growth": 0,
				"dry_nights": 0,
				"watered_today": true,
			}
			state["tutorial"][&"farm_basics"] = true
			state["tutorial"][&"plant"] = true
			state["tutorial"][&"water"] = true
			state["story"] = {}
			state["messages_read"] = 0
			return ""
		_:
			return "unknown TOUR_SLOTS value: %s" % fixture


static func _seed_story(state: Dictionary, fixture: String) -> String:
	if not STORY_FIXTURES.has(fixture):
		return "unknown TOUR_STORY value: %s" % fixture
	var row: Dictionary = STORY_FIXTURES[fixture]
	state["time_minutes"] = row["minutes"]
	state["weather"] = "sunny"
	SeasonFixture.on_day(state, row["day"])
	state["story"] = (row["story"] as Dictionary).duplicate()
	state["messages_read"] = StoryRules.chats(state["story"]).size()
	var field: Array = row.get("field", [])
	for index in field.size():
		var tile: Dictionary = state["farm"][index]
		tile["tilled"] = true
		if field[index] != null:
			tile["crop"] = {
				"kind": field[index][0],
				"growth": field[index][1],
				"dry_nights": 0,
				"watered_today": false,
			}
	if fixture != "s2":
		return ""
	for tile_value in state["farm"]:
		var tile: Dictionary = tile_value
		if tile["cell"] == CaptureDriverScript.STORY_TURNIP_CELL:
			tile["tilled"] = true
			tile["crop"] = {
				"kind": &"turnip",
				"growth": GameRules.growth_nights(GameRules.CropKind.TURNIP),
				"dry_nights": 0,
				"watered_today": false,
			}
			return ""
	return "the story Turnip cell is outside the farm save state"


static func _seed_capture_cells(state: Dictionary) -> String:
	var pour := _capture_shot("pour_can")
	var crouch := _capture_shot("crouch_plant")
	if pour.is_empty() or crouch.is_empty():
		return "pour_can/crouch_plant missing from the capture shot list"
	var pour_cell: Vector2i = pour["cell"]
	var crouch_cell: Vector2i = crouch["cell"]
	var pour_found := false
	var crouch_found := false
	for tile_value in state["farm"]:
		var tile: Dictionary = tile_value
		if tile["cell"] == pour_cell:
			tile["tilled"] = true
			tile["crop"] = {
				"kind": &"turnip",
				"growth": 0,
				"dry_nights": 0,
				"watered_today": false,
			}
			pour_found = true
		elif tile["cell"] == crouch_cell:
			tile["tilled"] = true
			tile["crop"] = null
			crouch_found = true
	if not pour_found or not crouch_found:
		return "capture cells are outside the farm save state"
	state["bag"][&"turnip_seeds"] = max(1, int(state["bag"].get(&"turnip_seeds", 0)))
	return ""


static func _capture_shot(label: String) -> Dictionary:
	for shot_value in CaptureDriverScript.CAPTURE_SHOTS:
		var shot: Dictionary = shot_value
		if String(shot.get("label", "")) == label:
			return shot
	return {}
