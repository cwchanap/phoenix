extends GutTest
## HPA-992: the evening and night light is a colour the world is multiplied
## by, a pure function of the clock: untouched until 17:00, a warm orange at
## 18:00, cool and darkest from 20:00, smooth between, indoors never tinted.

const DAY_START := GameRules.DAY_START_MINUTES
const CUTOFF := GameRules.ACTION_CUTOFF_MINUTES

func _at(hour: int, minute := 0) -> Color:
    return NightLight.multiplier(hour * 60 + minute)

func test_the_day_is_untouched_until_17_00() -> void:
    for minutes in range(0, 17 * 60 + 1):
        assert_eq(NightLight.multiplier(minutes), Color.WHITE, "minute %d" % minutes)
    assert_eq(_at(6), Color.WHITE)
    assert_eq(_at(12), Color.WHITE)
    assert_eq(_at(16, 59), Color.WHITE)

func test_the_light_is_warm_orange_at_18_00() -> void:
    var warm := _at(18)
    assert_eq(warm.r, 1.0, "red is kept")
    assert_lt(warm.g, warm.r)
    assert_lt(warm.b, warm.g, "orange: blue goes first")
    assert_lt(warm.get_luminance(), Color.WHITE.get_luminance(), "it is already a little darker")

func test_the_light_is_cool_blue_and_darkest_from_20_00() -> void:
    var darkest := _at(20)
    assert_gt(darkest.b, darkest.r, "blue is what is left")
    assert_gt(darkest.b, darkest.g)
    for minutes in range(20 * 60, 24 * 60):
        assert_eq(NightLight.multiplier(minutes), darkest, "minute %d holds the night light" % minutes)
    assert_eq(_at(21, 30), darkest)
    assert_eq(NightLight.multiplier(CUTOFF), darkest, "bed time at the cutoff")
    # Nothing earlier is darker than the night.
    for minutes in range(DAY_START, 20 * 60):
        assert_gt(NightLight.multiplier(minutes).get_luminance(), darkest.get_luminance())

func test_dusk_then_night_changes_smoothly_every_minute() -> void:
    var previous := _at(17)
    for minutes in range(17 * 60 + 1, 20 * 60 + 1):
        var light := NightLight.multiplier(minutes)
        assert_lt(light.get_luminance(), previous.get_luminance(), "darker at minute %d" % minutes)
        for channel in 3:
            assert_lt(absf(light[channel] - previous[channel]), 0.01, "no step at minute %d" % minutes)
        previous = light
    # The warm peak turns cool between 18:00 and 19:00.
    assert_gt(_at(18).r, _at(18, 30).r)
    assert_gt(_at(18, 30).r, _at(19).r)

func test_the_farmhouse_keeps_its_indoor_look_at_every_hour() -> void:
    for minutes in [DAY_START, 18 * 60, 20 * 60, 21 * 60 + 30, CUTOFF]:
        var snapshot := {"time_minutes": minutes, "location": GameRules.MapId.HOUSE}
        assert_eq(NightLight.world_light(snapshot), Color.WHITE, "indoors at %d" % minutes)

func test_the_three_outdoor_maps_share_the_light() -> void:
    for map in [GameRules.MapId.FARM, GameRules.MapId.TOWN, GameRules.MapId.HILLS]:
        var snapshot := {"time_minutes": 21 * 60 + 30, "location": map}
        assert_eq(NightLight.world_light(snapshot), _at(21, 30))
        snapshot["time_minutes"] = 10 * 60
        assert_eq(NightLight.world_light(snapshot), Color.WHITE)

func test_the_target_diamond_is_lifted_only_as_the_light_darkens() -> void:
    assert_eq(NightLight.highlight_lift(Color.WHITE), Color.WHITE, "no lift by day")
    var dusk := NightLight.highlight_lift(_at(18, 30))
    var night := NightLight.highlight_lift(_at(21))
    assert_gt(dusk.r, 1.0)
    assert_gt(night.r, dusk.r)
    assert_eq(night.a, 1.0)
