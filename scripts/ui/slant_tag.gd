class_name SlantTag
extends PanelContainer
## The mockup's slanted label tag: a parallelogram leaning 12 degrees with
## upright text, filled flat or with a left-to-right gradient.

const LEAN := 0.2126 # tan(12 degrees)

var _colors: Array[Color] = []

func _init(text_value: String = "", fill: Array[Color] = [UiStyle.TAG_BLUE], ink: Color = UiStyle.CARD, font_size: int = 15) -> void:
	_colors = fill.duplicate()
	set_meta(&"gradient_colors", _colors.duplicate())
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad(14, 3)
	var caption := UiStyle.label(text_value, font_size, ink, 900)
	caption.name = "Text"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(caption)

## Gives the tag the mockup's padding, in px, around its caption.
func pad(horizontal: int, vertical: int) -> void:
	var box := StyleBoxEmpty.new()
	box.content_margin_left = horizontal
	box.content_margin_right = horizontal
	box.content_margin_top = vertical
	box.content_margin_bottom = vertical
	add_theme_stylebox_override("panel", box)

## Retitles and recolours this tag in place, so pages update one tag instead of rebuilding it.
func set_tag(text_value: String, fill: Array[Color]) -> void:
	(get_node("Text") as Label).text = text_value
	_colors = fill.duplicate()
	set_meta(&"gradient_colors", _colors.duplicate())
	queue_redraw()

func _draw() -> void:
	var lean := size.y * LEAN
	var points := PackedVector2Array([
		Vector2(lean, 0.0),
		Vector2(size.x, 0.0),
		Vector2(size.x - lean, size.y),
		Vector2(0.0, size.y),
	])
	if _colors.size() == 1:
		draw_colored_polygon(points, _colors[0])
		return
	var first := _colors[0]
	var last := _colors[_colors.size() - 1]
	draw_polygon(points, PackedColorArray([first, last, last, first]))
