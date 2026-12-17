extends GutTest
## HPA-992: ArtCover answers from the sprites' opaque pixels, not from the two
## drawn rectangles, so a prop whose box merely overlaps the farmer's does
## not count as covering him.

const SIZE := 16
## Well under the engine's alpha cutoff for "drawn" (BitMap's 0.1).
const FAINT_ALPHA := 0.05

## A SIZE x SIZE texture, fully transparent but for `opaque` (pixel rect).
func _texture(opaque: Rect2i) -> ImageTexture:
    var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
    image.fill(Color(0, 0, 0, 0))
    image.fill_rect(opaque, Color.WHITE)
    return ImageTexture.create_from_image(image)

## A top-left anchored sprite at world `position`, one texel per world pixel.
func _sprite(texture: Texture2D, position: Vector2) -> Sprite2D:
    var sprite := Sprite2D.new()
    sprite.texture = texture
    sprite.centered = false
    sprite.position = position
    add_child_autoqfree(sprite)
    return sprite

func test_opaque_pixels_over_opaque_pixels_cover() -> void:
    var top := _sprite(_texture(Rect2i(0, 0, SIZE, SIZE)), Vector2.ZERO)
    var under := _sprite(_texture(Rect2i(0, 0, SIZE, SIZE)), Vector2(8, 8))
    assert_true(ArtCover.covers(top, under))

func test_covers_over_takes_the_bounds_the_caller_already_holds() -> void:
    var top := _sprite(_texture(Rect2i(0, 0, SIZE, SIZE)), Vector2.ZERO)
    var under := _sprite(_texture(Rect2i(0, 0, SIZE, SIZE)), Vector2(8, 8))
    assert_true(ArtCover.covers_over(top, under, ArtCover.bounds(under)))
    var clear := _sprite(_texture(Rect2i(12, 12, 4, 4)), Vector2(8, 8))
    assert_false(ArtCover.covers_over(top, clear, ArtCover.bounds(clear)))

func test_overlapping_boxes_with_transparent_corners_do_not_cover() -> void:
    # The two boxes overlap by an 8x8 square, but the top sprite draws only
    # its far (top-left) corner and the other only its own far corner.
    var top := _sprite(_texture(Rect2i(0, 0, 4, 4)), Vector2.ZERO)
    var under := _sprite(_texture(Rect2i(12, 12, 4, 4)), Vector2(8, 8))
    assert_true(ArtCover.bounds(top).intersects(ArtCover.bounds(under)), "the boxes do overlap")
    assert_false(ArtCover.covers(top, under))

func test_an_opaque_sprite_over_a_transparent_patch_of_the_other_does_not_cover() -> void:
    var top := _sprite(_texture(Rect2i(0, 0, SIZE, SIZE)), Vector2.ZERO)
    var under := _sprite(_texture(Rect2i(12, 12, 4, 4)), Vector2(8, 8))
    assert_false(ArtCover.covers(top, under), "he is drawn only where the prop is clear")
    under.position = Vector2(0, 0)
    assert_true(ArtCover.covers(top, under), "moved under the solid part, he is covered")

func test_boxes_that_only_touch_do_not_cover() -> void:
    var top := _sprite(_texture(Rect2i(0, 0, SIZE, SIZE)), Vector2.ZERO)
    var under := _sprite(_texture(Rect2i(0, 0, SIZE, SIZE)), Vector2(SIZE, 0))
    assert_false(ArtCover.covers(top, under))
    assert_false(ArtCover.covers(top, _sprite(_texture(Rect2i(0, 0, SIZE, SIZE)), Vector2(40, 40))))

func test_faint_pixels_do_not_count_as_drawn() -> void:
    var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
    image.fill(Color(1, 1, 1, FAINT_ALPHA))
    var ghost := _sprite(ImageTexture.create_from_image(image), Vector2.ZERO)
    var under := _sprite(_texture(Rect2i(0, 0, SIZE, SIZE)), Vector2.ZERO)
    assert_false(ArtCover.covers(ghost, under))

func test_a_flipped_sprite_is_read_mirrored() -> void:
    # Opaque left half; flipped, the pixels are on the right.
    var texture := _texture(Rect2i(0, 0, 8, SIZE))
    var top := _sprite(texture, Vector2.ZERO)
    var probe := _sprite(_texture(Rect2i(0, 0, 4, 4)), Vector2(12, 6))
    assert_false(ArtCover.covers(top, probe), "unflipped, the right edge is clear")
    top.flip_h = true
    assert_true(ArtCover.covers(top, probe), "flipped, the opaque half is on the right")
    top.flip_h = false
    var low_probe := _sprite(_texture(Rect2i(0, 0, 4, 4)), Vector2(6, 12))
    top.texture = _texture(Rect2i(0, 0, SIZE, 8))
    assert_false(ArtCover.covers(top, low_probe), "unflipped, the bottom edge is clear")
    top.flip_v = true
    assert_true(ArtCover.covers(top, low_probe), "flipped, the opaque half is at the bottom")

func test_a_sheet_frame_reads_its_own_pixels() -> void:
    # Two 16x16 frames side by side; only the second is drawn.
    var image := Image.create(SIZE * 2, SIZE, false, Image.FORMAT_RGBA8)
    image.fill(Color(0, 0, 0, 0))
    image.fill_rect(Rect2i(SIZE, 0, SIZE, SIZE), Color.WHITE)
    var sheet := _sprite(ImageTexture.create_from_image(image), Vector2.ZERO)
    sheet.hframes = 2
    var under := _sprite(_texture(Rect2i(0, 0, SIZE, SIZE)), Vector2.ZERO)
    sheet.frame = 0
    assert_false(ArtCover.covers(sheet, under), "frame 0 is clear")
    sheet.frame = 1
    assert_true(ArtCover.covers(sheet, under), "frame 1 is solid")

func test_a_region_selects_its_block_of_the_sheet() -> void:
    var image := Image.create(SIZE * 2, SIZE, false, Image.FORMAT_RGBA8)
    image.fill(Color(0, 0, 0, 0))
    image.fill_rect(Rect2i(SIZE, 0, SIZE, SIZE), Color.WHITE)
    var sheet := _sprite(ImageTexture.create_from_image(image), Vector2.ZERO)
    sheet.region_enabled = true
    var under := _sprite(_texture(Rect2i(0, 0, SIZE, SIZE)), Vector2.ZERO)
    sheet.region_rect = Rect2(0, 0, SIZE, SIZE)
    assert_false(ArtCover.covers(sheet, under), "the left block is clear")
    sheet.region_rect = Rect2(SIZE, 0, SIZE, SIZE)
    assert_true(ArtCover.covers(sheet, under), "the right block is solid")

func test_scale_and_offset_map_pixels_back_to_the_texture() -> void:
    # The solid corner of a 16x16 texture drawn at half scale and offset.
    var top := _sprite(_texture(Rect2i(0, 0, 8, 8)), Vector2(100, 100))
    top.scale = Vector2(0.5, 0.5)
    top.offset = Vector2(0, -SIZE)
    # Drawn rect: x 100..108, y 92..100; the solid corner is its top-left 4x4.
    var inside := _sprite(_texture(Rect2i(0, 0, 2, 2)), Vector2(101, 93))
    var outside := _sprite(_texture(Rect2i(0, 0, 2, 2)), Vector2(105, 97))
    assert_true(ArtCover.covers(top, inside))
    assert_false(ArtCover.covers(top, outside))

func test_a_sprite_without_a_texture_covers_nothing() -> void:
    var top := _sprite(_texture(Rect2i(0, 0, SIZE, SIZE)), Vector2.ZERO)
    var bare := Sprite2D.new()
    add_child_autoqfree(bare)
    assert_false(ArtCover.covers(top, bare))
    assert_false(ArtCover.covers(bare, top))
