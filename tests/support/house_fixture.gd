class_name HouseFixture
extends RefCounted
## Test-only helpers for the farmhouse (HPA-1275). Sleeping works only at the
## house bed, so the many routes that sleep on the farm go through `sleep()`:
## in through the door, to bed, and back out, leaving the session where it
## was. The door costs no time, so no route's clock or economy changes.

## Sleeps a session standing on the farm; a session anywhere else just asks
## the bed from there (so the session's own refusal comes back).
static func sleep(session: GameSession) -> GameRules.CommandCode:
    if session.snapshot()["location"] != GameRules.MapId.FARM:
        return session.sleep(HouseContract.BED_CELL)
    enter(session)
    var code := session.sleep(HouseContract.BED_CELL)
    var out := session.use_door(HouseContract.DOOR_CELL)
    assert(out == GameRules.CommandCode.DOOR_USED, "the fixture walks back out")
    return code

## A session already indoors, at the house door's inside.
static func enter(session: GameSession) -> void:
    var in_code := session.use_door(WorldContract.HOUSE_DOOR_CELL)
    assert(in_code == GameRules.CommandCode.DOOR_USED, "the fixture walks in")

## A layout entry as the session saves it.
static func piece(item_id: StringName, cell: Vector2i, flipped := false) -> Dictionary:
    return {"item": item_id, "cell": cell, "flipped": flipped}
