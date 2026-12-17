class_name ArtCover
extends RefCounted
## Whether one sprite's drawn pixels really lie over another's (HPA-992). The
## foreground fade once compared the two drawn rectangles, so a prop faded for
## a farmer only its transparent corners reached; this asks each sprite
## whether its art is opaque at a point (`Sprite2D.is_pixel_opaque()`, which
## already applies the frame, region, flip, offset and centering rules and the
## engine's alpha cutoff), so a prop fades only when an opaque pixel of its art
## is drawn over an opaque pixel of the farmer. Stateless.

## World pixels between two samples of the overlap; art is 2x at half scale, so
## this reads every fourth texel. A sliver of overlap thinner than this can slip
## between samples, and a sliver that thin hides next to none of the farmer.
const SAMPLE_STEP := 2.0

## The AABB of a sprite's drawn rectangle in global canvas space.
static func bounds(sprite: Sprite2D) -> Rect2:
    var rect := sprite.get_rect()
    var transform := sprite.get_global_transform()
    var box := Rect2(transform * rect.position, Vector2.ZERO)
    box = box.expand(transform * (rect.position + Vector2(rect.size.x, 0.0)))
    box = box.expand(transform * (rect.position + rect.size))
    box = box.expand(transform * (rect.position + Vector2(0.0, rect.size.y)))
    return box

## True when an opaque pixel of `top` is drawn over an opaque pixel of `under`.
## A sprite with no texture draws nothing; a texture whose pixels cannot be
## read counts as opaque everywhere (the engine's answer), so it falls back to
## the rectangles.
static func covers(top: Sprite2D, under: Sprite2D) -> bool:
    return covers_over(top, under, bounds(under))

## `covers()` for a caller that already holds `under`'s `bounds()`, such as one
## farmer checked against every prop in a frame.
static func covers_over(top: Sprite2D, under: Sprite2D, under_bounds: Rect2) -> bool:
    if top.texture == null or under.texture == null:
        return false
    var area := bounds(top).intersection(under_bounds)
    if area.size.x <= 0.0 or area.size.y <= 0.0:
        return false
    var top_to_local := top.get_global_transform().affine_inverse()
    var under_to_local := under.get_global_transform().affine_inverse()
    var y := area.position.y + SAMPLE_STEP * 0.5
    while y < area.end.y:
        var x := area.position.x + SAMPLE_STEP * 0.5
        while x < area.end.x:
            var point := Vector2(x, y)
            if top.is_pixel_opaque(top_to_local * point) and under.is_pixel_opaque(under_to_local * point):
                return true
            x += SAMPLE_STEP
        y += SAMPLE_STEP
    return false
