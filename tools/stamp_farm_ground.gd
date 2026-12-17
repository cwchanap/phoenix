extends SceneTree
## Deterministic ground authoring for the authored maps. Run headless:
##   godot --headless --path . --script res://tools/stamp_farm_ground.gd
## One writer for the shared 36-source TileSet (`terrain_tileset.tres`) and
## the Ground/Backdrop cells of the farm, the hills (HPA-1273) and the town
## (HPA-1364), each selected by the same `tile_for()` over that map's
## contract `material_at()`, so source IDs and committed cells cannot drift.
## Every cell of every layer must resolve a tile, or nothing is written.
## HPA-863's runtime never imports the layout or runs this selection.

const GROUND_DIR := "res://assets/sprites/world-v2/ground/"
const FARM_TILESET_PATH := "res://scenes/world/terrain_tileset.tres"
const FARM_MAP_PATH := "res://scenes/world/farm_map.tscn"
const HILLS_MAP_PATH := "res://scenes/world/hills_map.tscn"
const TOWN_MAP_PATH := "res://scenes/world/town_map.tscn"
const FARM_LAYERS: Array[String] = ["Backdrop", "Ground"]
# The source_id order is the manifest: 12 four-phase materials, 23 two-material
# transition sheets, then the indexed multi-junction atlas. Never reorder.
const FARM_MATERIALS: Array[String] = [
	"dirt",
	"fallow",
	"forest",
	"grass",
	"gravel",
	"paddy",
	"paving",
	"reeds",
	"road",
	"soil",
	"water",
	"yard",
]
const FARM_TRANSITIONS: Array[String] = [
	"dirt-to-gravel",
	"dirt-to-yard",
	"forest-to-reeds",
	"grass-to-dirt",
	"grass-to-fallow",
	"grass-to-forest",
	"grass-to-gravel",
	"grass-to-paddy",
	"grass-to-reeds",
	"grass-to-road",
	"grass-to-soil",
	"grass-to-water",
	"grass-to-yard",
	"paving-to-grass",
	"paving-to-road",
	"road-to-forest",
	"road-to-gravel",
	"road-to-paddy",
	"water-to-dirt",
	"water-to-forest",
	"water-to-reeds",
	"water-to-yard",
	"yard-to-gravel",
]
const FARM_MULTI_PATH := GROUND_DIR + "multi-junctions.png"
const FARM_MULTI_INDEX := GROUND_DIR + "multi-junctions.json"
const FARM_CORNERS: Array[Vector2i] = [
	Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)
]
# Materials whose own cells are always stamped whole. A corner's vertex majority
# blends a material's rim into its neighbours, and on a field's straight edge the
# vertices are a two-two tie that the alphabetic tie-break gave to grass, so only
# the inner 4x3 of the 6x5 farmable field read as soil (HPA-992). The field is
# exactly its cells, with the grass starting just outside them; the soil cell
# keeps its own corners, and its neighbours still blend as they did.
const WHOLE_MATERIALS: Array[String] = ["soil"]
# The layout names areas by use; the supplied ground sheets are per material.
const FARM_ALIASES := {
	"bamboo": "grass",
	"field": "soil",
	"lot": "yard",
	"path": "dirt",
	"pier": "dirt",
	"rail": "gravel",
}

var _failed := false
static var _multi_entries: Array = []


func _initialize() -> void:
	if multi_entries().is_empty():
		_fail("cannot read the multi-junction index " + FARM_MULTI_INDEX)
		quit(1)
		return
	# Resolve every cell of every map before touching any authored file, so a
	# missing transition or junction can never leave the TileSet and the scenes
	# out of step.
	var resolved := {}
	for map in stamped_maps():
		_check_scene(map["path"])
		resolved[map["path"]] = _resolve_layers(map)
		if _failed:
			quit(1)
			return
	_write(FARM_TILESET_PATH, farm_tileset_text())
	if _failed:
		quit(1)
		return
	var tileset := ResourceLoader.load(
		FARM_TILESET_PATH, "TileSet", ResourceLoader.CACHE_MODE_IGNORE
	) as TileSet
	if tileset == null:
		_fail("cannot load %s" % FARM_TILESET_PATH)
		quit(1)
		return
	for map in stamped_maps():
		_stamp_map(map["path"], resolved[map["path"]], tileset)
		if _failed:
			quit(1)
			return
	print("stamp_farm_ground: farm, hills and town tileset and cells stamped")
	quit(0)

## The maps this tool stamps, each with the contract lookup that names its
## cells' materials, its camera bounds and its size.
static func stamped_maps() -> Array[Dictionary]:
	return [
		{
			"path": FARM_MAP_PATH,
			"material_at": Callable(WorldContract, "material_at"),
			"camera_bounds": WorldMath.map_camera_bounds(WorldContract.MAP_SIZE),
			"size": WorldContract.MAP_SIZE,
		},
		{
			"path": HILLS_MAP_PATH,
			"material_at": Callable(HillsContract, "material_at"),
			"camera_bounds": HillsContract.camera_bounds(),
			"size": HillsContract.MAP_SIZE,
		},
		{
			"path": TOWN_MAP_PATH,
			"material_at": Callable(TownContract, "material_at"),
			"camera_bounds": TownContract.camera_bounds(),
			"size": TownContract.MAP_SIZE,
		},
	]

## HPA-863 farm manifest: 36 ordered atlas sources. IDs are the array indexes,
## so the TileSet and every stamped cell shift together or the drift smoke fails.
static func farm_sources() -> Array[Dictionary]:
	var sources: Array[Dictionary] = []
	for material in FARM_MATERIALS:
		sources.append({
			"path": GROUND_DIR + material + "-phases.png",
			"tiles": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)],
		})
	for transition in FARM_TRANSITIONS:
		var tiles: Array[Vector2i] = []
		for mask in 16:
			for phase in 4:
				tiles.append(Vector2i(mask, phase))
		sources.append({"path": GROUND_DIR + transition + ".png", "tiles": tiles})
	var multi_tiles: Array[Vector2i] = []
	for entry in multi_entries():
		var atlas: Array = entry["atlas_cell"]
		multi_tiles.append(Vector2i(atlas[0], atlas[1]))
	sources.append({"path": FARM_MULTI_PATH, "tiles": multi_tiles})
	return sources

static func multi_entries() -> Array:
	if not _multi_entries.is_empty():
		return _multi_entries
	if not FileAccess.file_exists(FARM_MULTI_INDEX):
		push_error("stamp_farm_ground: missing " + FARM_MULTI_INDEX)
		return []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(FARM_MULTI_INDEX))
	if not (parsed is Dictionary and parsed.has("entries")):
		push_error("stamp_farm_ground: cannot parse " + FARM_MULTI_INDEX)
		return []
	_multi_entries = parsed["entries"]
	return _multi_entries

## One pure selector for both authored layers. Each corner takes its vertex
## majority (alphabetic ties), then the cell picks the supplied material phase,
## two-material transition mask, or indexed three-material junction for its
## exact corner tuple and parity (a `WHOLE_MATERIALS` cell is always its own
## pure tile). `material_at` maps a cell to its material: the farm's by
## default, `HillsContract.material_at` for the hills.
static func tile_for(cell: Vector2i, material_at := Callable(WorldContract, "material_at")) -> Vector3i:
	var own := _material_of(cell, material_at)
	if WHOLE_MATERIALS.has(own):
		return Vector3i(FARM_MATERIALS.find(own), posmod(cell.x, 2) + 2 * posmod(cell.y, 2), 0)
	var corners: Array[String] = []
	var distinct := {}
	for corner in FARM_CORNERS:
		var material := _vertex_material(cell + corner, material_at)
		corners.append(material)
		distinct[material] = true
	var parity := Vector2i(posmod(cell.x, 2), posmod(cell.y, 2))
	var phase: int = parity.x + 2 * parity.y
	if distinct.size() == 1:
		return Vector3i(FARM_MATERIALS.find(corners[0]), phase, 0)
	if distinct.size() == 2:
		var materials: Array = distinct.keys()
		var sheet := _transition_sheet(materials[0], materials[1])
		if sheet.is_empty():
			return Vector3i(-1, -1, -1)
		var mask := 0
		for bit in 4:
			if corners[bit] == sheet["b"]:
				mask |= 1 << bit
		return Vector3i(
			FARM_MATERIALS.size() + int(sheet["index"]), mask, phase
		)
	var entry := _multi_entry(corners, parity)
	if entry.is_empty():
		return Vector3i(-1, -1, -1)
	var atlas: Array = entry["atlas_cell"]
	return Vector3i(FARM_MATERIALS.size() + FARM_TRANSITIONS.size(), atlas[0], atlas[1])

## A cell's material by the name of its ground sheet (the layout's area names
## resolved through `FARM_ALIASES`).
static func _material_of(cell: Vector2i, material_at: Callable) -> String:
	var raw: String = material_at.call(cell)
	return FARM_ALIASES.get(raw, raw)

static func _vertex_material(vertex: Vector2i, material_at: Callable) -> String:
	var counts := {}
	for offset in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i.ZERO]:
		var material := _material_of(vertex + offset, material_at)
		counts[material] = int(counts.get(material, 0)) + 1
	var best := ""
	var best_count := 0
	for material in counts:
		var count: int = counts[material]
		if count > best_count or (count == best_count and material < best):
			best = material
			best_count = count
	return best

static func _transition_sheet(a: String, b: String) -> Dictionary:
	for index in FARM_TRANSITIONS.size():
		var parts := FARM_TRANSITIONS[index].split("-to-")
		if (parts[0] == a and parts[1] == b) or (parts[0] == b and parts[1] == a):
			return {"index": index, "b": parts[1]}
	return {}

static func _multi_entry(corners: Array[String], phase: Vector2i) -> Dictionary:
	for entry in multi_entries():
		var entry_phase: Array = entry["phase"]
		if entry_phase[0] != phase.x or entry_phase[1] != phase.y:
			continue
		var entry_corners: Array = entry["corners"]
		var matches := true
		for bit in 4:
			if entry_corners[bit] != corners[bit]:
				matches = false
				break
		if matches:
			return entry
	return {}

static func farm_tileset_text() -> String:
	var sources := farm_sources()
	var ext := PackedStringArray()
	var sub := PackedStringArray()
	var refs := PackedStringArray()
	for id in sources.size():
		ext.append(
			'[ext_resource type="Texture2D" path="%s" id="t%d"]' % [sources[id]["path"], id]
		)
		sub.append('[sub_resource type="TileSetAtlasSource" id="farm_%d"]' % id)
		sub.append('texture = ExtResource("t%d")' % id)
		sub.append("texture_region_size = Vector2i(64, 32)")
		for tile in sources[id]["tiles"]:
			sub.append("%d:%d/0 = 0" % [tile.x, tile.y])
		sub.append("")
		refs.append('sources/%d = SubResource("farm_%d")' % [id, id])
	return "\n".join(
		PackedStringArray([
			'[gd_resource type="TileSet" format=3]',
			"",
			"\n".join(ext),
			"",
			"\n".join(sub),
			"[resource]",
			"tile_shape = 1",
			"tile_layout = 5",
			"tile_size = Vector2i(64, 32)",
			"\n".join(refs),
			"",
		])
	)

## A map's two layers as `{layer name: [[cell, tile], ...]}`: Ground over the
## whole map, Backdrop over every camera-overdraw cell. Fails on any cell no
## tile resolves for, so a finished stamp leaves no ground holes.
func _resolve_layers(map: Dictionary) -> Dictionary:
	var size: Vector2i = map["size"]
	var material_at: Callable = map["material_at"]
	var cells := {
		"Backdrop": WorldMath.backdrop_cells(map["camera_bounds"], size),
		"Ground": map_cells(size),
	}
	var layers := {}
	for layer_name in FARM_LAYERS:
		var entries := []
		for cell in cells[layer_name]:
			var tile := tile_for(cell, material_at)
			if tile.x < 0:
				_fail("no tile resolves for %s in %s %s" % [cell, map["path"], layer_name])
				return {}
			entries.append([cell, tile])
		layers[layer_name] = entries
	return layers

static func map_cells(size: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			cells.append(Vector2i(x, y))
	return cells

## Refuses a scene before anything is written unless it declares the shared
## TileSet and holds exactly one `TileMapLayer` node for each stamped layer.
func _check_scene(map_path: String) -> void:
	var text := FileAccess.get_file_as_string(map_path)
	if _resource_id(text, FARM_TILESET_PATH) == "":
		_fail("%s must declare %s" % [map_path, FARM_TILESET_PATH])
		return
	for layer_name in FARM_LAYERS:
		var nodes := 0
		for line in text.split("\n"):
			if not line.begins_with('[node name="%s" ' % layer_name):
				continue
			nodes += 1
			if not line.contains('type="TileMapLayer"'):
				_fail("%s: %s must be a TileMapLayer" % [map_path, layer_name])
				return
		if nodes != 1:
			_fail("%s must hold exactly one %s layer, found %d" % [map_path, layer_name, nodes])
			return

## Rewrites one scene's Backdrop and Ground cell data and TileSet reference in
## place (the scene must already declare the shared TileSet).
func _stamp_map(map_path: String, layers: Dictionary, tileset: TileSet) -> void:
	var text := FileAccess.get_file_as_string(map_path)
	var tileset_id := _resource_id(text, FARM_TILESET_PATH)
	if tileset_id == "":
		_fail("%s must declare %s" % [map_path, FARM_TILESET_PATH])
		return
	var layer_data := {}
	for layer_name in FARM_LAYERS:
		var layer := TileMapLayer.new()
		layer.tile_set = tileset
		for entry in layers[layer_name]:
			var tile: Vector3i = entry[1]
			layer.set_cell(entry[0], tile.x, Vector2i(tile.y, tile.z))
		layer_data[layer_name] = layer.tile_map_data
		layer.free()
	# A scene whose Ground or Backdrop was renamed, removed or duplicated would
	# otherwise be rewritten unchanged and reported as stamped.
	var patched: Array[String] = []
	var patched_text := _patch_layers(text, layer_data, tileset_id, patched)
	for layer_name in FARM_LAYERS:
		if patched.count(layer_name) != 1:
			_fail(
				"%s must hold exactly one %s layer, found %d"
				% [map_path, layer_name, patched.count(layer_name)]
			)
			return
	_write(map_path, _drop_unused_ext_resources(patched_text))

func _resource_id(text: String, path: String) -> String:
	var path_re := RegEx.new()
	path_re.compile('\\bpath="([^"]+)"')
	var id_re := RegEx.new()
	id_re.compile('\\bid="([^"]+)"')
	for line in text.split("\n"):
		if not line.begins_with("[ext_resource "):
			continue
		var path_match := path_re.search(line)
		var id_match := id_re.search(line)
		if path_match != null and id_match != null and path_match.get_string(1) == path:
			return id_match.get_string(1)
	return ""

## Replaces the two ground properties of each stamped layer in place so the
## scene diff stays cells-only instead of a full Godot re-save. Each layer it
## patches is appended to `patched`, so the caller can require exactly one each.
func _patch_layers(
	text: String, layer_data: Dictionary, tileset_id: String, patched: Array[String]
) -> String:
	var out := PackedStringArray()
	var block := PackedStringArray()
	var layer := ""
	for line in text.split("\n"):
		if line.begins_with("["):
			if layer != "":
				_flush_layer(out, block, layer, layer_data, tileset_id)
				patched.append(layer)
			block = PackedStringArray()
			layer = ""
			for name in layer_data:
				if line.begins_with('[node name="%s" ' % name):
					layer = name
			if layer == "":
				out.append(line)
			else:
				block.append(line)
			continue
		if layer == "":
			out.append(line)
		elif not (line.begins_with("tile_map_data = ") or line.begins_with("tile_set = ")):
			block.append(line)
	if layer != "":
		_flush_layer(out, block, layer, layer_data, tileset_id)
		patched.append(layer)
	return "\n".join(out)

func _flush_layer(
	out: PackedStringArray,
	block: PackedStringArray,
	layer: String,
	layer_data: Dictionary,
	tileset_id: String,
) -> void:
	# Trailing blank separator lines belong between nodes, after the cells.
	while block.size() > 1 and block[block.size() - 1].strip_edges() == "":
		block.remove_at(block.size() - 1)
	block.append('tile_map_data = PackedByteArray("%s")' % Marshalls.raw_to_base64(layer_data[layer]))
	block.append('tile_set = ExtResource("%s")' % tileset_id)
	block.append("")
	out.append_array(block)

func _drop_unused_ext_resources(text: String) -> String:
	var re := RegEx.new()
	re.compile('\\[ext_resource [^\\]]*id="([^"]+)"\\]')
	var out := PackedStringArray()
	for line in text.split("\n"):
		var match := re.search(line)
		if match == null or text.contains('ExtResource("%s")' % match.get_string(1)):
			out.append(line)
	return "\n".join(out)

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail("cannot write %s" % path)
		return
	file.store_string(text)

func _fail(message: String) -> void:
	push_error("stamp_farm_ground: " + message)
	_failed = true
