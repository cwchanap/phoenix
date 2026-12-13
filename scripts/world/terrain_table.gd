class_name TerrainTable
extends RefCounted
## The two pieces of an ordered terrain table every map shares: the clamped
## last-writer-wins material lookup and the blocking-terrain collision runs.
## A map's contract owns its own `TERRAIN_RECTS` (`{"material", "rect"}` rows,
## later rows win), blocking materials and size; this only reads them.

## The material of `cell` under the last stroke covering it, "grass" when
## none does. Cells outside the map clamp to the nearest edge cell, so
## camera overdraw never invents a shore or a rim.
static func material_at(rects: Array, map_size: Vector2i, cell: Vector2i) -> String:
    var clamped := Vector2i(
        clampi(cell.x, 0, map_size.x - 1),
        clampi(cell.y, 0, map_size.y - 1),
    )
    var material := "grass"
    for entry in rects:
        if entry["rect"].has_point(clamped):
            material = entry["material"]
    return material

## Every cell of the map `blocks(cell)` answers true for, as horizontal
## one-cell-tall runs ready for `GameMap._add_collisions()`.
static func collision_rects(map_size: Vector2i, blocks: Callable) -> Array[Rect2]:
    var rects: Array[Rect2] = []
    for y in map_size.y:
        var start := -1
        for x in map_size.x + 1:
            var blocking: bool = x < map_size.x and blocks.call(Vector2i(x, y))
            if blocking and start < 0:
                start = x
            elif not blocking and start >= 0:
                rects.append(Rect2(start, y, x - start, 1))
                start = -1
    return rects
