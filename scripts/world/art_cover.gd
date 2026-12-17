class_name ArtCover
extends RefCounted
## Whether one sprite's drawn pixels really lie over another's (HPA-992). The
## foreground fade once compared the two drawn rectangles, so a prop faded for
## a farmer only its transparent corners reached; this reads the textures'
## alpha instead, so a prop fades only when an opaque pixel of its art is drawn
## over an opaque pixel of the farmer. Framework-free but for the sprites it is
## handed; its one state is the per-texture Image cache.

## A pixel counts as drawn from this alpha up.
const OPAQUE_ALPHA := 0.25
## World pixels between two samples of the overlap; art is 2x at half scale, so
## this reads every second texel.
const SAMPLE_STEP := 1.0

## One decoded Image per texture, read once.
static var _images: Dictionary = {}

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
## read is taken as its whole box, so the answer falls back to the rectangles.
static func covers(top: Sprite2D, under: Sprite2D) -> bool:
    if top.texture == null or under.texture == null:
        return false
    var area := bounds(top).intersection(bounds(under))
    if area.size.x <= 0.0 or area.size.y <= 0.0:
        return false
    var top_art := _Art.of(top)
    var under_art := _Art.of(under)
    if top_art == null or under_art == null:
        return true
    var y := area.position.y + SAMPLE_STEP * 0.5
    while y < area.end.y:
        var x := area.position.x + SAMPLE_STEP * 0.5
        while x < area.end.x:
            var point := Vector2(x, y)
            if top_art.opaque_at(point) and under_art.opaque_at(point):
                return true
            x += SAMPLE_STEP
        y += SAMPLE_STEP
    return false

static func _image_of(texture: Texture2D) -> Image:
    if texture == null:
        return null
    if _images.has(texture):
        return _images[texture]
    var image := texture.get_image()
    if image != null and image.is_empty():
        image = null
    if image != null and image.is_compressed():
        image.decompress()
    _images[texture] = image
    return image

## A sprite's pixels as drawn: the texture frame and the transform that maps a
## global canvas point back to it (Sprite2D's own frame, region and flip rules).
class _Art:
    extends RefCounted

    var image: Image
    var to_local: Transform2D
    var rect: Rect2
    var origin: Vector2i
    var flip_h: bool
    var flip_v: bool

    static func of(sprite: Sprite2D) -> _Art:
        var image := ArtCover._image_of(sprite.texture)
        if image == null:
            return null
        var art := _Art.new()
        art.image = image
        art.to_local = sprite.get_global_transform().affine_inverse()
        art.rect = sprite.get_rect()
        var base := Rect2(Vector2.ZERO, Vector2(image.get_size()))
        if sprite.region_enabled:
            base = sprite.region_rect
        var frame_size := base.size / Vector2(sprite.hframes, sprite.vframes)
        var column := sprite.frame % sprite.hframes
        var row := sprite.frame / sprite.hframes
        art.origin = Vector2i(base.position + Vector2(column, row) * frame_size)
        art.flip_h = sprite.flip_h
        art.flip_v = sprite.flip_v
        return art

    func opaque_at(point: Vector2) -> bool:
        var local := to_local * point - rect.position
        if local.x < 0.0 or local.y < 0.0 or local.x >= rect.size.x or local.y >= rect.size.y:
            return false
        var x := int(local.x)
        var y := int(local.y)
        if flip_h:
            x = int(rect.size.x) - 1 - x
        if flip_v:
            y = int(rect.size.y) - 1 - y
        var px := origin.x + x
        var py := origin.y + y
        if px < 0 or py < 0 or px >= image.get_width() or py >= image.get_height():
            return false
        return image.get_pixel(px, py).a >= OPAQUE_ALPHA
