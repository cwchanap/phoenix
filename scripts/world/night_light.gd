class_name NightLight
extends RefCounted
## The outdoor maps' evening and night light (HPA-992), a colour the world is
## multiplied by: white leaves it as it is, so the day (before 17:00) is
## untouched. From 17:00 a warm orange fades in (peaking at 18:00), the light
## turns cool through 19:00 and settles on its darkest blue from 20:00 until
## bed. The keys below are straight-line blends, so the light changes every
## game minute, never in steps. Stateless; `GameHud` draws it over the world
## (never over the HUD, the phone apps or the cards) and the farmhouse keeps
## its indoor look at every hour.

## [clock minutes, multiplier] keys in time order; the last one holds on.
const KEYS: Array = [
    [17 * 60, Color(1.0, 1.0, 1.0)],
    [18 * 60, Color(1.0, 0.86, 0.77)],
    [19 * 60, Color(0.7, 0.66, 0.77)],
    [20 * 60, Color(0.38, 0.415, 0.6)],
]

## How much the target diamond is brightened at full night, on top of the
## tint it sits under (see `highlight_lift()`).
const HIGHLIGHT_LIFT := 1.0

## The light at a clock time: white before the first key, the last key after.
static func multiplier(minutes: int) -> Color:
    if minutes <= int(KEYS[0][0]):
        return KEYS[0][1]
    for index in range(1, KEYS.size()):
        var start: int = KEYS[index - 1][0]
        var end: int = KEYS[index][0]
        if minutes < end:
            var from: Color = KEYS[index - 1][1]
            return from.lerp(KEYS[index][1], float(minutes - start) / float(end - start))
    return KEYS[KEYS.size() - 1][1]

## The light a snapshot's world shows: the farmhouse is never tinted.
static func world_light(snapshot: Dictionary) -> Color:
    if snapshot.get("location") == GameRules.MapId.HOUSE:
        return Color.WHITE
    return multiplier(int(snapshot.get("time_minutes", 0)))

## The target diamond is a world node, so the light darkens it with the rest
## and a dim yellow line is easy to lose on dark ground. A `modulate` brighter
## than white (it clamps at the pixel) keeps it readable; white in daylight.
static func highlight_lift(light: Color) -> Color:
    var lift := 1.0 + HIGHLIGHT_LIFT * (1.0 - light.get_luminance())
    return Color(lift, lift, lift, 1.0)
