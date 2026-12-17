extends SceneTree
## HPA-863 drift gate: the committed shared TileSet and the Ground/Backdrop
## layers of the farm, hills and town must equal what tools/stamp_farm_ground.gd
## derives from each contract today, with no cell left without a tile.
## Run headless: godot --headless --path . --script res://tests/headless/terrain_stamp_smoke.gd
## This never writes: a contract or selector edit without a restamp fails here.

const TILESET_PATH := "res://scenes/world/terrain_tileset.tres"
const MAP_PATH := "res://scenes/world/farm_map.tscn"
const SOURCE_COUNT := 36
const TILE_COUNT := 1546
const GROUND_CELLS := 1920
const Stamper := preload("res://tools/stamp_farm_ground.gd")

var _failed := false

func _initialize() -> void:
	_check_tileset()
	_check_manifest()
	_check_layers()
	_check_other_maps()
	_check_fixtures()
	if _failed:
		quit(1)
		return
	print(
		"terrain_stamp_smoke: %d sources / %d tiles, farm, hills and town layers match tile_for"
		% [SOURCE_COUNT, TILE_COUNT]
	)
	quit(0)

func _check_tileset() -> void:
	var tileset := ResourceLoader.load(
		TILESET_PATH, "TileSet", ResourceLoader.CACHE_MODE_IGNORE
	) as TileSet
	if not _expect(tileset != null, "%s must load" % TILESET_PATH):
		return
	var sources: Array[Dictionary] = Stamper.farm_sources()
	if not _expect(
		sources.size() == SOURCE_COUNT, "manifest must hold %d sources" % SOURCE_COUNT
	):
		return
	if not _expect(
		tileset.get_source_count() == SOURCE_COUNT, "TileSet must hold %d sources" % SOURCE_COUNT
	):
		return
	_expect(tileset.tile_shape == TileSet.TILE_SHAPE_ISOMETRIC, "TileSet must stay isometric")
	_expect(
		tileset.tile_layout == TileSet.TILE_LAYOUT_DIAMOND_DOWN,
		"TileSet must keep the diamond-down layout",
	)
	_expect(tileset.tile_size == Vector2i(64, 32), "TileSet must keep 64x32 cells")
	var total := 0
	for id in SOURCE_COUNT:
		var source := tileset.get_source(id) as TileSetAtlasSource
		if not _expect(source != null, "source %d must be a TileSetAtlasSource" % id):
			continue
		total += source.get_tiles_count()
		_expect(
			source.texture != null and source.texture.resource_path == sources[id]["path"],
			"source %d texture must be %s" % [id, sources[id]["path"]],
		)
		var tiles: Array = sources[id]["tiles"]
		_expect(
			source.get_tiles_count() == tiles.size(),
			"source %d must hold %d tiles" % [id, tiles.size()],
		)
		for tile in tiles:
			_expect(source.has_tile(tile), "source %d is missing tile %s" % [id, tile])
	_expect(total == TILE_COUNT, "TileSet must hold %d tiles, got %d" % [TILE_COUNT, total])

## The per-map checks iterate the manifest, so a descriptor dropped from it
## would be skipped silently: each of the three maps must appear exactly once.
func _check_manifest() -> void:
	var paths: Array[String] = []
	for map_info in Stamper.stamped_maps():
		paths.append(map_info["path"])
	_expect(paths.size() == 3, "manifest must list exactly three maps, got %s" % [paths])
	for path in [Stamper.FARM_MAP_PATH, Stamper.HILLS_MAP_PATH, Stamper.TOWN_MAP_PATH]:
		_expect(paths.count(path) == 1, "manifest must list %s exactly once" % path)

func _check_layers() -> void:
	var scene := load(MAP_PATH) as PackedScene
	if not _expect(scene != null, "%s must load" % MAP_PATH):
		return
	var map := scene.instantiate()
	var ground := map.get_node_or_null("Ground") as TileMapLayer
	var backdrop := map.get_node_or_null("Backdrop") as TileMapLayer
	if not _expect(ground != null and backdrop != null, "farm Ground and Backdrop must exist"):
		map.free()
		return
	_expect(
		ground.tile_set != null and ground.tile_set.resource_path == TILESET_PATH,
		"Ground must use the stamped TileSet",
	)
	_expect(
		backdrop.tile_set != null and backdrop.tile_set.resource_path == TILESET_PATH,
		"Backdrop must use the stamped TileSet",
	)
	_expect(
		ground.get_used_cells().size() == GROUND_CELLS,
		"Ground must paint exactly %d cells" % GROUND_CELLS,
	)
	for y in WorldContract.MAP_SIZE.y:
		for x in WorldContract.MAP_SIZE.x:
			_check_tile(ground, Vector2i(x, y))
	var cells: Array[Vector2i] = WorldMath.backdrop_cells(
		WorldMath.map_camera_bounds(WorldContract.MAP_SIZE),
		WorldContract.MAP_SIZE,
	)
	_expect(
		backdrop.get_used_cells().size() == cells.size(),
		"Backdrop must paint exactly %d camera-overdraw cells" % cells.size(),
	)
	for cell in cells:
		_check_tile(backdrop, cell)
	map.free()

## HPA-1273 and HPA-1364: the hills and the town reuse the shared TileSet;
## their Ground covers the whole map and their Backdrop every camera-overdraw
## cell, both matching tile_for over that contract's material_at, so the
## camera edges show no grey void and no ground cell is a hole.
func _check_other_maps() -> void:
	for map_info in Stamper.stamped_maps():
		if map_info["path"] != MAP_PATH:
			_check_map_layers(map_info)

func _check_map_layers(map_info: Dictionary) -> void:
	var path: String = map_info["path"]
	var scene := load(path) as PackedScene
	if not _expect(scene != null, "%s must load" % path):
		return
	var map := scene.instantiate()
	var ground := map.get_node_or_null("Ground") as TileMapLayer
	var backdrop := map.get_node_or_null("Backdrop") as TileMapLayer
	if not _expect(ground != null and backdrop != null, "%s Ground and Backdrop must exist" % path):
		map.free()
		return
	for layer in [ground, backdrop]:
		_expect(
			layer.tile_set != null and layer.tile_set.resource_path == TILESET_PATH,
			"%s %s must use the shared TileSet" % [path, layer.name],
		)
	var material_at: Callable = map_info["material_at"]
	var size: Vector2i = map_info["size"]
	_expect(
		ground.get_used_cells().size() == size.x * size.y,
		"%s Ground must paint all %d cells" % [path, size.x * size.y],
	)
	for y in size.y:
		for x in size.x:
			_check_tile(ground, Vector2i(x, y), material_at)
	var cells: Array[Vector2i] = WorldMath.backdrop_cells(map_info["camera_bounds"], size)
	_expect(
		backdrop.get_used_cells().size() == cells.size(),
		"%s Backdrop must paint exactly %d camera-overdraw cells" % [path, cells.size()],
	)
	for cell in cells:
		_check_tile(backdrop, cell, material_at)
	map.free()

func _check_tile(
	layer: TileMapLayer,
	cell: Vector2i,
	material_at := Callable(WorldContract, "material_at"),
) -> void:
	var expected := Stamper.tile_for(cell, material_at)
	if not _expect(expected.x >= 0, "tile_for(%s) must resolve a source" % cell):
		return
	_expect(
		layer.get_cell_source_id(cell) == expected.x,
		"%s must use source %d" % [cell, expected.x],
	)
	_expect(
		layer.get_cell_atlas_coords(cell) == Vector2i(expected.y, expected.z),
		"%s must use atlas %s" % [cell, Vector2i(expected.y, expected.z)],
	)
	_expect(
		layer.get_cell_alternative_tile(cell) == 0,
		"%s must not carry Godot flip/transpose flags" % cell,
	)

## Independent anchors for the north river, road/paddy, pier and the
## three-material junctions, so a shared bug in tile_for cannot satisfy this
## smoke by comparing it with itself.
func _check_fixtures() -> void:
	var fixtures := [
		{
			"cell": Vector2i(1, 0),
			"material": "water",
			"blocked": true,
			"source": 31,
			"atlas": Vector2i(5, 1),
			"label": "north river",
		},
		{
			"cell": Vector2i(42, 0),
			"material": "road",
			"blocked": false,
			"source": 27,
			"atlas": Vector2i(5, 0),
			"label": "road reopening the forest",
		},
		{
			"cell": Vector2i(43, 2),
			"material": "road",
			"blocked": false,
			"source": 29,
			"atlas": Vector2i(10, 1),
			"label": "road/paddy edge",
		},
		{
			"cell": Vector2i(44, 0),
			"material": "paddy",
			"blocked": true,
			"source": 5,
			"atlas": Vector2i(0, 0),
			"label": "rice paddy",
		},
		{
			"cell": Vector2i(23, 35),
			"material": "pier",
			"blocked": false,
			"source": 30,
			"atlas": Vector2i(11, 3),
			"label": "pier reopening the water",
		},
		{
			"cell": Vector2i(24, 35),
			"material": "pier",
			"blocked": false,
			"source": 30,
			"atlas": Vector2i(7, 2),
			"label": "pier east cell",
		},
		{
			"cell": Vector2i(3, 4),
			"material": "bamboo",
			"blocked": true,
			"source": 35,
			"atlas": Vector2i(3, 1),
			"label": "three-material forest/water/bamboo corner",
		},
		{
			"cell": Vector2i(41, 5),
			"material": "grass",
			"blocked": false,
			"source": 35,
			"atlas": Vector2i(5, 0),
			"label": "three-material forest/road/grass corner",
		},
		{
			"cell": Vector2i(15, 19),
			"material": "field",
			"blocked": false,
			"source": 9,
			"atlas": Vector2i(3, 0),
			"label": "field corner, whole soil (HPA-992)",
		},
		{
			"cell": Vector2i(7, 7),
			"material": "path",
			"blocked": false,
			"source": 0,
			"atlas": Vector2i(3, 0),
			"label": "one-cell shrine path",
		},
	]
	for fixture in fixtures:
		var cell: Vector2i = fixture["cell"]
		_expect(
			WorldContract.material_at(cell) == fixture["material"],
			"%s material at %s" % [fixture["label"], cell],
		)
		_expect(
			WorldContract.blocks_movement(cell) == fixture["blocked"],
			"%s blocking at %s" % [fixture["label"], cell],
		)
		var tile := Stamper.tile_for(cell)
		_expect(
			tile == Vector3i(fixture["source"], fixture["atlas"].x, fixture["atlas"].y),
			"%s tile at %s must be %s" % [fixture["label"], cell, fixture["atlas"]],
		)
	for cell in [
		Vector2i(42, 0),
		Vector2i(43, 0),
		Vector2i(42, 1),
		Vector2i(43, 1),
		Vector2i(42, 2),
		Vector2i(43, 2),
		Vector2i(23, 35),
		Vector2i(24, 35),
	]:
		_expect(
			not WorldContract.blocks_movement(cell),
			"%s must stay open (road x42..43/y0..2, pier x23..24/y35)" % cell,
		)
	# Phase is part of the junction identity: the indexed forest/road/grass tile
	# exists only at phase (1,1). Moving the forest rect down one cell would put
	# the same corner materials on a (1,0) cell; it must reject, not reuse art.
	var junction_corners: Array[String] = ["forest", "road", "grass", "grass"]
	_expect(
		Stamper._multi_entry(junction_corners, Vector2i(1, 0)).is_empty(),
		"phase-(1,0) forest/road/grass junction must be rejected",
	)
	_expect(
		not Stamper._multi_entry(junction_corners, Vector2i(1, 1)).is_empty(),
		"phase-(1,1) forest/road/grass junction must resolve",
	)
	# Clamp-to-edge overdraw: no invented shore on the north river and no grass
	# rim around the paddy row. The negative cell also proves posmod phases.
	_expect(
		WorldContract.material_at(Vector2i(1, -1)) == WorldContract.material_at(Vector2i(1, 0)),
		"north overdraw must clamp to the edge water, not grass",
	)
	_expect(
		WorldContract.material_at(Vector2i(48, 0)) == WorldContract.material_at(Vector2i(47, 0)),
		"east overdraw must clamp to the edge paddy, not grass",
	)
	_expect(
		Stamper.tile_for(Vector2i(-1, -1)) == Vector3i(2, 3, 0),
		"negative overdraw must use the clamped forest phase 3",
	)
	_check_field_is_whole_soil()
	_check_town_fixtures()

## HPA-992: every one of the 30 farmable cells is a pure soil tile (the source
## index of "soil" in the manifest, its parity phase), and no cell in the ring
## around the field blends soil or grass-to-soil into the grass.
func _check_field_is_whole_soil() -> void:
	var soil := Stamper.FARM_MATERIALS.find("soil")
	var grass_to_soil := Stamper.FARM_MATERIALS.size() + Stamper.FARM_TRANSITIONS.find("grass-to-soil")
	var cells := WorldContract.farm_cells()
	_expect(cells.size() == 30, "the field has 30 farmable cells")
	for cell in cells:
		var phase := posmod(cell.x, 2) + 2 * posmod(cell.y, 2)
		_expect(
			Stamper.tile_for(cell) == Vector3i(soil, phase, 0),
			"farmable cell %s must be a whole soil tile" % cell,
		)
	var field := WorldContract.FARM_PATCH
	for y in range(field.position.y - 1, field.end.y + 1):
		for x in range(field.position.x - 1, field.end.x + 1):
			var cell := Vector2i(x, y)
			if field.has_point(cell):
				continue
			var source := Stamper.tile_for(cell).x
			_expect(
				source != soil and source != grass_to_soil,
				"ring cell %s must not carry soil into the grass" % cell,
			)

## Hand-derived anchors for the town (source ids follow FARM_MATERIALS, then
## FARM_TRANSITIONS): pure paving, road and water cells, the rail bed's
## grass/gravel edge and the sidewalk/road edge, and the clamped overdraw that
## lets the county road, the railway and the river run on past the map.
func _check_town_fixtures() -> void:
	var fixtures := [
		{"cell": Vector2i(30, 8), "material": "paving", "blocked": false, "tile": Vector3i(6, 0, 0)},
		{"cell": Vector2i(10, 13), "material": "road", "blocked": false, "tile": Vector3i(8, 2, 0)},
		{"cell": Vector2i(10, 47), "material": "water", "blocked": true, "tile": Vector3i(10, 2, 0)},
		{"cell": Vector2i(10, 2), "material": "rail", "blocked": true, "tile": Vector3i(18, 12, 0)},
		{"cell": Vector2i(10, 12), "material": "road", "blocked": false, "tile": Vector3i(26, 12, 0)},
		{"cell": Vector2i(50, 18), "material": "paddy", "blocked": true, "tile": null},
	]
	for fixture in fixtures:
		var cell: Vector2i = fixture["cell"]
		_expect(
			TownContract.material_at(cell) == fixture["material"],
			"town material at %s" % cell,
		)
		_expect(
			TownContract.blocks_movement(cell) == fixture["blocked"],
			"town blocking at %s" % cell,
		)
		if fixture["tile"] != null:
			_expect(
				Stamper.tile_for(cell, Callable(TownContract, "material_at")) == fixture["tile"],
				"town tile at %s must be %s" % [cell, fixture["tile"]],
			)
	for pair in [
		[Vector2i(-6, 13), Vector2i(0, 13)],
		[Vector2i(70, 13), Vector2i(63, 13)],
		[Vector2i(-6, 2), Vector2i(0, 2)],
		[Vector2i(70, 47), Vector2i(63, 47)],
		[Vector2i(30, -4), Vector2i(30, 0)],
		[Vector2i(30, 60), Vector2i(30, 51)],
	]:
		_expect(
			TownContract.material_at(pair[0]) == TownContract.material_at(pair[1]),
			"town overdraw %s must clamp to %s" % [pair[0], pair[1]],
		)

func _expect(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error("terrain_stamp_smoke: " + message)
	_failed = true
	return false
