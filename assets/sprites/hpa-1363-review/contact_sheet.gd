extends SceneTree
## HPA-1363 contact sheet: every new town sprite at in-game scale (camera zoom
## 3, 2x art at PROP_ART_SCALE with the linear filter, decals 1x nearest) on
## paving and on grass, beside the farmhouse and the kei truck.
##
##   godot --path <repo> --script <this> -- <layout.json> <out_dir>
##
## layout.json: {"sheets": [{"name", "ground", "view": [x, y, w, h] (world px),
##   "materials": {"x,y": material}, "items": [
##   {"png": abs path or res://, "fp": [x, y, w, h], "flip": bool, "decal": bool,
##    "offset": [x, y] (texture px, optional), "region": [x, y, w, h] optional}]}]}

const TILE := Vector2(64.0, 32.0)


func _initialize() -> void:
	_run.call_deferred()


func _grid_to_world(p: Vector2) -> Vector2:
	return Vector2((p.x - p.y) * TILE.x / 2.0, (p.x + p.y) * TILE.y / 2.0)


func _tex(path: String) -> Texture2D:
	if path.begins_with("res://"):
		return load(path)
	return ImageTexture.create_from_image(Image.load_from_file(path))


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var out_dir: String = args[1]
	for sheet in layout["sheets"]:
		await _render(sheet, out_dir)
	quit()


func _render(sheet: Dictionary, out_dir: String) -> void:
	var view := Rect2(sheet["view"][0], sheet["view"][1], sheet["view"][2], sheet["view"][3])
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-(1 << 20), -(1 << 20))
	for c in [view.position, view.position + Vector2(view.size.x, 0), view.end, view.position + Vector2(0, view.size.y)]:
		var g := Vector2((c.x / 32.0 + c.y / 16.0) / 2.0, (c.y / 16.0 - c.x / 32.0) / 2.0)
		lo = Vector2i(mini(lo.x, floori(g.x) - 1), mini(lo.y, floori(g.y) - 1))
		hi = Vector2i(maxi(hi.x, ceili(g.x) + 1), maxi(hi.y, ceili(g.y) + 1))
	var vp := SubViewport.new()
	vp.size = Vector2i(view.size * 3.0)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	root.add_child(vp)
	var world := Node2D.new()
	vp.add_child(world)
	var ground := Node2D.new()
	world.add_child(ground)
	var mats: Dictionary = sheet.get("materials", {})
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var material: String = sheet["ground"]
			var key := "%d,%d" % [x, y]
			if mats.has(key):
				material = mats[key]
			var s := Sprite2D.new()
			s.texture = load("res://assets/sprites/world-v2/ground/%s-phases.png" % material)
			s.region_enabled = true
			s.region_rect = Rect2(64 * (posmod(x, 2) + 2 * posmod(y, 2)), 0, 64, 32)
			s.position = _grid_to_world(Vector2(x + 0.5, y + 0.5))
			ground.add_child(s)
	var decals := Node2D.new()
	world.add_child(decals)
	var entities := Node2D.new()
	entities.y_sort_enabled = true
	world.add_child(entities)
	for item in sheet["items"]:
		var fp := Rect2(item["fp"][0], item["fp"][1], item["fp"][2], item["fp"][3])
		var anchor := Vector2(_grid_to_world(fp.get_center()).x, _grid_to_world(fp.end).y)
		var root_node := Node2D.new()
		root_node.position = anchor
		var s := Sprite2D.new()
		s.texture = _tex(item["png"])
		if item.has("region"):
			s.region_enabled = true
			s.region_rect = Rect2(item["region"][0], item["region"][1], item["region"][2], item["region"][3])
		var size := s.region_rect.size if s.region_enabled else s.texture.get_size()
		s.flip_h = item.get("flip", false)
		if item.get("decal", false):
			s.offset = Vector2(0, -size.y / 2.0)
			s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			root_node.add_child(s)
			decals.add_child(root_node)
			continue
		var scale := float(item.get("scale", 0.5))
		s.scale = Vector2(scale, scale)
		if scale != 1.0:
			s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		if item.has("offset"):
			s.offset = Vector2(item["offset"][0], item["offset"][1])
		else:
			s.offset = Vector2(0, -size.y / 2.0)
		root_node.add_child(s)
		entities.add_child(root_node)
	var cam := Camera2D.new()
	cam.zoom = Vector2(3, 3)
	cam.position = view.get_center()
	world.add_child(cam)
	cam.make_current()
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var path := out_dir.path_join(String(sheet["name"]) + ".png")
	var error := img.save_png(path)
	if error != OK:
		push_error("save_png failed err=%d path=%s (does <out_dir> exist?)" % [error, path])
	else:
		print("saved ", sheet["name"], " ", img.get_size())
	vp.queue_free()
