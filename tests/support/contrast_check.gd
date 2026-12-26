class_name ContrastCheck
extends RefCounted
## Shared WCAG contrast helpers and a rendered-tree checker for UI tests (PHX-83).

const MIN_RATIO := 4.5
## Where a label's background is sampled: a grid over its text, so a painting
## behind it is checked under the whole text.
const SAMPLE_COLUMNS := 9
const SAMPLE_ROWS := 3
const BUTTON_STATES := {
	BaseButton.DRAW_NORMAL: "normal",
	BaseButton.DRAW_PRESSED: "pressed",
	BaseButton.DRAW_HOVER: "hover",
	BaseButton.DRAW_HOVER_PRESSED: "hover_pressed",
	BaseButton.DRAW_DISABLED: "disabled",
}

## Each sampled texture's pixels, kept for one audit.
static var _images := {}

static func relative_luminance(color: Color) -> float:
	var linear: Array[float] = []
	for channel in [color.r, color.g, color.b]:
		linear.append(
			channel / 12.92 if channel <= 0.04045
			else pow((channel + 0.055) / 1.055, 2.4)
		)
	return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]

static func contrast_ratio(first: Color, second: Color) -> float:
	var first_luminance := relative_luminance(first)
	var second_luminance := relative_luminance(second)
	return (
		(maxf(first_luminance, second_luminance) + 0.05)
		/ (minf(first_luminance, second_luminance) + 0.05)
	)

## Source-over alpha blend of `fg` over opaque (or translucent) `bg`.
static func blend(fg: Color, bg: Color) -> Color:
	var fa := clampf(fg.a, 0.0, 1.0)
	var ba := clampf(bg.a, 0.0, 1.0)
	var out_a := fa + ba * (1.0 - fa)
	if out_a <= 0.0001:
		return Color(0.0, 0.0, 0.0, 0.0)
	var r := (fg.r * fa + bg.r * ba * (1.0 - fa)) / out_a
	var g := (fg.g * fa + bg.g * ba * (1.0 - fa)) / out_a
	var b := (fg.b * fa + bg.b * ba * (1.0 - fa)) / out_a
	return Color(r, g, b, out_a)

## Walks visible Labels under `root` and returns failure dicts for any label
## whose blended text colour over any blended background/gradient stop drops
## below `min_ratio`. Skips hidden nodes, empty text, disabled Buttons, and
## nodes listed in `exempt_paths` (substring match against node path relative
## to `root`).
static func audit(
	root: Control,
	backdrop: Color = UiStyle.PAGE,
	min_ratio: float = MIN_RATIO,
	exempt_paths: Array[String] = [],
	skip_dimmed_rows: bool = false,
) -> Array[Dictionary]:
	var failures: Array[Dictionary] = []
	_images.clear()
	_walk(root, root, backdrop, min_ratio, exempt_paths, skip_dimmed_rows, failures)
	return failures

static func _walk(
	root: Control,
	node: Node,
	backdrop: Color,
	min_ratio: float,
	exempt_paths: Array[String],
	skip_dimmed_rows: bool,
	failures: Array[Dictionary],
) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	if node is BaseButton and (node as BaseButton).disabled:
		return
	if skip_dimmed_rows and node is PanelContainer and (node as CanvasItem).modulate.a <= 0.46:
		return
	if node is Label:
		var label := node as Label
		if label.is_visible_in_tree() and label.text.strip_edges() != "":
			var rel_path := str(root.get_path_to(label))
			if not _is_exempt(rel_path, exempt_paths):
				_check_label(root, label, rel_path, backdrop, min_ratio, failures)
	for child in node.get_children():
		_walk(root, child, backdrop, min_ratio, exempt_paths, skip_dimmed_rows, failures)

static func _is_exempt(rel_path: String, exempt_paths: Array[String]) -> bool:
	for pattern in exempt_paths:
		if rel_path.contains(pattern):
			return true
	return false

static func _check_label(
	root: Control,
	label: Label,
	rel_path: String,
	backdrop: Color,
	min_ratio: float,
	failures: Array[Dictionary],
) -> void:
	var chain: Array[Node] = []
	var current: Node = label
	while current != null:
		chain.push_front(current)
		if current == root:
			break
		current = current.get_parent()

	var alpha := 1.0
	for item in chain:
		if item is CanvasItem:
			alpha *= (item as CanvasItem).modulate.a
	var fg := label.get_theme_color("font_color")
	fg.a *= alpha * label.self_modulate.a
	var worst_ratio := INF
	var worst_bg := backdrop
	var text_rect := _text_rect(label)
	# An outlined label is read against its own outline.
	var rim: Array[Color] = []
	if label.get_theme_constant("outline_size") > 0:
		rim.append(label.get_theme_color("font_outline_color"))
	for point in _sample_points(text_rect):
		for bg in rim if not rim.is_empty() else _backgrounds_at(chain, text_rect, point, backdrop):
			var opaque_bg := Color(bg.r, bg.g, bg.b, 1.0)
			var ratio := contrast_ratio(blend(fg, opaque_bg), opaque_bg)
			if ratio < worst_ratio:
				worst_ratio = ratio
				worst_bg = opaque_bg
	if worst_ratio < min_ratio:
		failures.append({
			"path": rel_path,
			"text": label.text,
			"fg": fg.to_html(true),
			"bg": worst_bg.to_html(false),
			"ratio": worst_ratio,
		})

## The part of the label its characters fill, in global coordinates.
static func _text_rect(label: Label) -> Rect2:
	var bounds := Rect2()
	for index in label.get_total_character_count():
		var glyph := label.get_character_bounds(index)
		if glyph.has_area():
			bounds = bounds.merge(glyph) if bounds.has_area() else glyph
	if not bounds.has_area():
		return label.get_global_rect()
	return label.get_global_transform() * bounds

static func _sample_points(rect: Rect2) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for y in SAMPLE_ROWS:
		for x in SAMPLE_COLUMNS:
			points.append(rect.position + rect.size * Vector2(
				(x + 0.5) / SAMPLE_COLUMNS, (y + 0.5) / SAMPLE_ROWS
			))
	return points

## Every colour that can lie behind the text at `point`: each ancestor's own
## fill, then the earlier siblings drawn between it and the next ancestor.
static func _backgrounds_at(
	chain: Array[Node], text_rect: Rect2, point: Vector2, backdrop: Color
) -> Array[Color]:
	var bgs: Array[Color] = [backdrop]
	var alpha := 1.0
	for i in chain.size() - 1:
		var item := chain[i]
		if item is CanvasItem:
			alpha *= (item as CanvasItem).modulate.a
			bgs = _blend_fill(bgs, item as CanvasItem, text_rect, point, alpha)
		for index in chain[i + 1].get_index():
			bgs = _blend_tree(bgs, item.get_child(index), text_rect, point, alpha)
	return bgs

## Blends a whole branch drawn behind the text, wherever it covers `point`.
static func _blend_tree(
	bgs: Array[Color], node: Node, text_rect: Rect2, point: Vector2, alpha: float
) -> Array[Color]:
	if node is CanvasItem:
		var item := node as CanvasItem
		if not item.visible:
			return bgs
		alpha *= item.modulate.a
		bgs = _blend_fill(bgs, item, text_rect, point, alpha)
		if item is Control and (item as Control).clip_contents and not _covers_point(item as Control, point):
			return bgs
	for child in node.get_children():
		bgs = _blend_tree(bgs, child, text_rect, point, alpha)
	return bgs

static func _blend_fill(
	bgs: Array[Color], item: CanvasItem, text_rect: Rect2, point: Vector2, alpha: float
) -> Array[Color]:
	if not (item is Control) or not _covers_point(item as Control, point):
		return bgs
	var stops := _node_fill(item as Control, text_rect, point)
	if stops.is_empty():
		return bgs
	return _blend_stops(bgs, stops, alpha * item.self_modulate.a)

static func _covers_point(ctrl: Control, point: Vector2) -> bool:
	var rect := ctrl.get_global_rect()
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return false
	return rect.grow(2.0).has_point(point)

static func _meta_colors(node: Node) -> Array[Color]:
	var result: Array[Color] = []
	var raw: Variant = node.get_meta(&"gradient_colors")
	if raw is Array:
		for c in raw:
			if c is Color:
				result.append(c as Color)
	return result

## What a control paints at `point`: one colour, every stop of a gradient, or
## nothing. A texture is a background only when it lies under the whole text;
## an icon that a corner count overlaps is not.
static func _node_fill(node: Control, text_rect: Rect2, point: Vector2) -> Array[Color]:
	if node is ColorRect:
		return [(node as ColorRect).color]
	if node.has_meta(&"gradient_colors"):
		return _meta_colors(node)
	if node is TextureRect:
		if not node.get_global_rect().encloses(text_rect):
			return []
		return _texture_color(node as TextureRect, point)
	var box: StyleBox = null
	if node is PanelContainer or node is Panel:
		box = node.get_theme_stylebox("panel")
	elif node is Button:
		box = node.get_theme_stylebox(BUTTON_STATES[(node as Button).get_draw_mode()])
	if box is StyleBoxFlat:
		return [(box as StyleBoxFlat).bg_color]
	return []

## The texel a TextureRect draws at `point`, placed by its stretch mode.
static func _texture_color(node: TextureRect, point: Vector2) -> Array[Color]:
	if node.texture == null:
		return []
	if not _images.has(node.texture):
		_images[node.texture] = node.texture.get_image()
	var image := _images[node.texture] as Image
	if image == null or image.is_empty():
		push_error("No pixels to check text against in %s" % node.get_path())
		return []
	if image.is_compressed():
		image.decompress()
	var drawn := Vector2(image.get_size())
	var scales := node.size / drawn
	match node.stretch_mode:
		TextureRect.STRETCH_SCALE:
			drawn = node.size
		TextureRect.STRETCH_KEEP_ASPECT_COVERED:
			drawn *= maxf(scales.x, scales.y)
		TextureRect.STRETCH_KEEP_ASPECT, TextureRect.STRETCH_KEEP_ASPECT_CENTERED:
			drawn *= minf(scales.x, scales.y)
	var origin := Vector2.ZERO
	if node.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT:
		origin = (node.size - drawn) / 2.0
	var local := node.get_global_transform().affine_inverse() * point
	var uv := (local - origin) / drawn
	if not Rect2(0.0, 0.0, 1.0, 1.0).has_point(uv):
		return []
	return [image.get_pixelv(Vector2i(uv * Vector2(image.get_size())))]

static func _blend_stops(bgs: Array[Color], stops: Array, layer_alpha: float) -> Array[Color]:
	var out: Array[Color] = []
	var seen: Dictionary = {}
	for bg in bgs:
		for stop_value in stops:
			var stop := stop_value as Color
			var tinted := Color(stop.r, stop.g, stop.b, stop.a * layer_alpha)
			var blended := blend(tinted, bg)
			var key := blended.to_html(true)
			if not seen.has(key):
				seen[key] = true
				out.append(blended)
	return out if not out.is_empty() else bgs
