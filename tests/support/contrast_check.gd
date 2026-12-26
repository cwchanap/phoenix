class_name ContrastCheck
extends RefCounted
## Shared WCAG contrast helpers and a rendered-tree checker for UI tests (PHX-83).

const MIN_RATIO := 4.5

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

	var bgs: Array[Color] = [backdrop]
	var alpha_acc := 1.0
	for i in chain.size():
		var item := chain[i]
		if item is CanvasItem:
			var ci := item as CanvasItem
			# Apply this ancestor's self layers first (except the label itself).
			if item != label:
				var layers := _node_fills(item)
				for layer_stops in layers:
					bgs = _blend_stops(bgs, layer_stops, alpha_acc * ci.modulate.a * ci.self_modulate.a)
				# Also blend earlier visible siblings that sit behind the next child.
				if i + 1 < chain.size():
					var next_child := chain[i + 1]
					var next_idx := next_child.get_index()
					var label_point := label.get_global_rect().get_center()
					for sib_idx in next_idx:
						var sib := item.get_child(sib_idx)
						if not (sib is Control):
							continue
						var sib_ctrl := sib as Control
						if not sib_ctrl.visible:
							continue
						if not _covers_point(sib_ctrl, label_point):
							continue
						var sib_layers := _node_fills(sib_ctrl)
						for layer_stops in sib_layers:
							bgs = _blend_stops(bgs, layer_stops, alpha_acc * ci.modulate.a * sib_ctrl.modulate.a * sib_ctrl.self_modulate.a)
						# Special case: sibling Container holding a Gradient/Fill/On TextureRect.
						for grand in sib_ctrl.get_children():
							if not (grand is Control):
								continue
							var gc := grand as Control
							if not gc.visible:
								continue
							if gc.has_meta(&"gradient_colors") and _covers_point(gc, label_point):
								bgs = _blend_stops(
									bgs,
									_meta_colors(gc),
									alpha_acc * ci.modulate.a * sib_ctrl.modulate.a * gc.modulate.a * gc.self_modulate.a,
								)
			alpha_acc *= ci.modulate.a

	var fg := label.get_theme_color("font_color")
	fg.a *= alpha_acc * label.self_modulate.a
	var worst_ratio := INF
	var worst_bg := backdrop
	for bg in bgs:
		var opaque_bg := Color(bg.r, bg.g, bg.b, 1.0)
		var eff_fg := blend(fg, opaque_bg)
		var ratio := contrast_ratio(eff_fg, opaque_bg)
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

static func _node_fills(node: Node) -> Array:
	var layers: Array = []
	if node is ColorRect:
		var color := (node as ColorRect).color
		if color.a > 0.001:
			layers.append([color])
		return layers
	if node.has_meta(&"gradient_colors"):
		var stops := _meta_colors(node)
		if not stops.is_empty():
			layers.append(stops)
			return layers
	if node is PanelContainer or node is Panel:
		var box := (node as Control).get_theme_stylebox("panel")
		if box is StyleBoxFlat:
			var bg := (box as StyleBoxFlat).bg_color
			if bg.a > 0.001:
				layers.append([bg])
	return layers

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
