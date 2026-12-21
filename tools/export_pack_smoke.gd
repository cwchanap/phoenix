extends SceneTree
## Exported-pack gate: proves the shipped PCK carries the world resources and
## can load them with no working checkout on disk.
##   godot --headless --main-pack Phoenix.pck --script res://tools/export_pack_smoke.gd
## Run it from a directory that holds only the extracted PCK. tests/* is
## excluded from the export, so a loadable checkout-only path means the run
## silently fell back to the source tree instead of the pack.

const SCENES: Array[String] = [
	"res://scenes/app/app.tscn",
	"res://scenes/world/world.tscn",
	"res://scenes/world/farm_map.tscn",
	"res://scenes/world/town_map.tscn",
	"res://scenes/world/hills_map.tscn",
	"res://scenes/world/terrain_tileset.tres",
]
const TEXTURES := {
	"res://assets/sprites/world-v2/crops.png": Vector2i(256, 1152),
	"res://assets/sprites/world-v2/soil.png": Vector2i(128, 32),
	"res://assets/sprites/world-v2/cutouts/shipping-bin.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/market.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/ground/grass-phases.png": Vector2i(256, 32),
	"res://assets/sprites/world-v2/ground/paving-phases.png": Vector2i(256, 32),
	"res://assets/sprites/world-v2/ground/road-phases.png": Vector2i(256, 32),
	"res://assets/sprites/world-v2/ground/soil-phases.png": Vector2i(256, 32),
	"res://assets/sprites/world-v2/ground/multi-junctions.png": Vector2i(1024, 64),
	"res://assets/sprites/world-v2/cutouts/farmhouse.png": Vector2i(448, 384),
	"res://assets/sprites/world-v2/cutouts/storehouse.png": Vector2i(640, 512),
	"res://assets/sprites/world-v2/cutouts/bamboo.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/boundary-stone-cracked.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/boundary-stone-ring.png": Vector2i(192, 96),
	"res://assets/sprites/player-walk-2x.png": Vector2i(256, 384),
	"res://assets/sprites/player-actions-2x.png": Vector2i(768, 384),
	"res://assets/sprites/tool-overlays-2x.png": Vector2i(1024, 384),
	"res://assets/sprites/kei-truck.png": Vector2i(192, 96),
	"res://assets/sprites/villagers-2x.png": Vector2i(192, 96),
	"res://assets/sprites/proof-shadow.png": Vector2i(16, 8),
	"res://assets/sprites/world-v2/town/station.png": Vector2i(704, 480),
	"res://assets/sprites/world-v2/town/school.png": Vector2i(704, 576),
	"res://assets/sprites/world-v2/town/market-hall.png": Vector2i(512, 384),
	"res://assets/sprites/world-v2/town/seed-shop.png": Vector2i(448, 384),
	"res://assets/sprites/world-v2/town/cafe.png": Vector2i(448, 384),
	"res://assets/sprites/world-v2/town/post-office.png": Vector2i(448, 384),
	"res://assets/sprites/world-v2/town/house-a.png": Vector2i(448, 384),
	"res://assets/sprites/world-v2/town/house-b.png": Vector2i(448, 384),
	"res://assets/sprites/world-v2/town/shop-house-a.png": Vector2i(448, 448),
	"res://assets/sprites/world-v2/town/shop-house-b.png": Vector2i(448, 480),
	"res://assets/sprites/world-v2/town/koban.png": Vector2i(320, 288),
	"res://assets/sprites/world-v2/town/sandbox.png": Vector2i(320, 288),
	"res://assets/sprites/world-v2/town/bus-stop.png": Vector2i(256, 192),
	"res://assets/sprites/world-v2/town/swing.png": Vector2i(256, 192),
	"res://assets/sprites/world-v2/town/slide.png": Vector2i(256, 192),
	"res://assets/sprites/world-v2/town/cherry-tree.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/town/bicycle-rack.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/town/nobori.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/town/curve-mirror.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/town/street-lamp.png": Vector2i(192, 224),
	"res://assets/sprites/world-v2/town/railway-track.png": Vector2i(96, 48),
	"res://assets/sprites/world-v2/town/crosswalk-road-x-2.png": Vector2i(128, 64),
	"res://assets/sprites/world-v2/town/crosswalk-road-y-2.png": Vector2i(128, 64),
	"res://assets/sprites/world-v2/town/crosswalk-road-x-3.png": Vector2i(160, 80),
	"res://assets/sprites/world-v2/town/crosswalk-road-y-3.png": Vector2i(160, 80),
	"res://assets/sprites/world-v2/house/floor-phases.png": Vector2i(256, 32),
	"res://assets/sprites/world-v2/house/wall-right.png": Vector2i(640, 464),
	"res://assets/sprites/world-v2/house/wall-left.png": Vector2i(512, 400),
	"res://assets/sprites/world-v2/house/door-right.png": Vector2i(128, 208),
	"res://assets/sprites/world-v2/house/door-left.png": Vector2i(128, 208),
	"res://assets/sprites/world-v2/house/futon.png": Vector2i(256, 192),
	"res://assets/sprites/world-v2/cutouts/tatami-mat.png": Vector2i(320, 192),
	"res://assets/sprites/world-v2/cutouts/low-table.png": Vector2i(256, 192),
	"res://assets/sprites/world-v2/cutouts/floor-cushion.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/bamboo-shelf.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/paper-lantern.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/folding-screen.png": Vector2i(256, 192),
	"res://assets/sprites/world-v2/cutouts/clay-brazier.png": Vector2i(192, 192),
	"res://assets/ui/icons/tatami-mat.png": Vector2i(64, 64),
	"res://assets/ui/icons/low-table.png": Vector2i(64, 64),
	"res://assets/ui/icons/floor-cushion.png": Vector2i(64, 64),
	"res://assets/ui/icons/bamboo-shelf.png": Vector2i(64, 64),
	"res://assets/ui/icons/paper-lantern.png": Vector2i(64, 64),
	"res://assets/ui/icons/folding-screen.png": Vector2i(64, 64),
	"res://assets/ui/icons/stone-lantern.png": Vector2i(64, 64),
	"res://assets/ui/icons/clay-brazier.png": Vector2i(64, 64),
	"res://assets/sprites/world-v2/cutouts/cedar.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/cedar-used.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/boulder.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/boulder-used.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/ore-vein.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/ore-vein-used.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/bamboo-clump.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/bamboo-clump-used.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/reed-bed.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/reed-bed-used.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/clay-bank.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/clay-bank-used.png": Vector2i(192, 192),
	"res://assets/sprites/world-v2/cutouts/cliff-left.png": Vector2i(64, 144),
	"res://assets/sprites/world-v2/cutouts/cliff-mid.png": Vector2i(128, 176),
	"res://assets/sprites/world-v2/cutouts/cliff-right.png": Vector2i(128, 144),
	"res://assets/sprites/world-v2/cutouts/mine-mouth.png": Vector2i(79, 136),
	"res://assets/ui/icons/wood.png": Vector2i(64, 64),
	"res://assets/ui/icons/stone.png": Vector2i(64, 64),
	"res://assets/ui/icons/iron-ore.png": Vector2i(64, 64),
	"res://assets/ui/icons/bamboo.png": Vector2i(64, 64),
	"res://assets/ui/icons/reed.png": Vector2i(64, 64),
	"res://assets/ui/icons/clay.png": Vector2i(64, 64),
	"res://assets/ui/icons/axe.png": Vector2i(64, 64),
	"res://assets/ui/icons/pickaxe.png": Vector2i(64, 64),
	"res://assets/ui/portraits/kenta-avatar.png": Vector2i(256, 256),
}
const CHECKOUT_ONLY := "res://tests/headless/project_smoke.gd"
# Source provenance is .gdignore'd in the checkout and excluded from the
# export. Raw files (README/source sheets) are checked with FileAccess because
# ResourceLoader.exists never sees unimported files; imported paths are checked
# with ResourceLoader. Any packed entry beneath either folder is a failure.
const PROVENANCE_DIRS: Array[String] = [
	"res://assets/sprites/hpa-861-review",
	"res://assets/sprites/hpa-1363-review",
	"res://assets/sprites/hpa-1279-review",
	"res://assets/sprites/hpa-1280-review",
	"res://assets/sprites/hpa-956-review",
	"res://assets/sprites/provenance",
]
const PROVENANCE_RAW: Array[String] = [
	"res://assets/sprites/hpa-861-review/farm-source.png",
	"res://assets/sprites/hpa-861-review/README.md",
	"res://assets/sprites/hpa-1363-review/README.md",
	"res://assets/sprites/hpa-1363-review/raw/station-2.png",
	"res://assets/sprites/hpa-1279-review/README.md",
	"res://assets/sprites/hpa-1280-review/README.md",
	"res://assets/sprites/hpa-956-review/README.md",
	"res://assets/sprites/hpa-956-review/build.sh",
	"res://assets/sprites/hpa-956-review/kenta-source.png",
	"res://assets/sprites/hpa-956-review/stone-source.png",
	"res://assets/sprites/provenance/starting-farm-tiles-source.webp",
	"res://assets/sprites/provenance/starting-farm-props-source.webp",
	"res://assets/sprites/provenance/town-art-source.webp",
	"res://assets/sprites/provenance/town-art-cutouts.png",
	"res://assets/sprites/provenance/town-truck-views.png",
	"res://assets/sprites/provenance/town-art-source.md",
]
const PROVENANCE_IMPORTED: Array[String] = [
	"res://assets/sprites/hpa-861-review/farm-source.png",
	"res://assets/sprites/provenance/town-art-cutouts.png",
	"res://assets/sprites/provenance/town-truck-views.png",
	"res://assets/sprites/hpa-1363-review/raw/station-2.png",
	"res://assets/sprites/hpa-956-review/kenta-source.png",
	"res://assets/sprites/hpa-956-review/stone-source.png",
]

func _packed_files(directory: String) -> PackedStringArray:
	var files := PackedStringArray()
	var dir := DirAccess.open(directory)
	if dir == null:
		return files
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var path := directory.path_join(entry)
		if dir.current_is_dir():
			files.append_array(_packed_files(path))
		else:
			files.append(path)
		entry = dir.get_next()
	dir.list_dir_end()
	return files

func _initialize() -> void:
	var failures := PackedStringArray()
	if FileAccess.file_exists(CHECKOUT_ONLY) or ResourceLoader.exists(CHECKOUT_ONLY):
		failures.append("%s resolved, so this run fell back to the checkout" % CHECKOUT_ONLY)
	for path in PROVENANCE_RAW:
		if FileAccess.file_exists(path):
			failures.append("raw provenance leaked into the pack: %s" % path)
	for path in PROVENANCE_IMPORTED:
		if ResourceLoader.exists(path):
			failures.append("imported provenance leaked into the pack: %s" % path)
	for directory in PROVENANCE_DIRS:
		for path in _packed_files(directory):
			failures.append("packed entry beneath provenance: %s" % path)
	for path in SCENES:
		if ResourceLoader.load(path) == null:
			failures.append("missing packed resource %s" % path)
	for path in TEXTURES:
		var texture := ResourceLoader.load(path) as Texture2D
		if texture == null:
			failures.append("missing packed texture %s" % path)
		elif Vector2i(texture.get_width(), texture.get_height()) != TEXTURES[path]:
			failures.append(
				"%s packed at %sx%s" % [path, texture.get_width(), texture.get_height()]
			)
	# Every art path the town draws from its tables, not just the pinned sizes
	# above, so a new prop or decal cannot ship unpacked.
	var town_art := {}
	for entry in TownContract.PROPS:
		town_art[entry["art"]] = true
	for decal in TownContract.decals():
		town_art[decal["art"]] = true
	for art in town_art:
		if ResourceLoader.load(TownContract.art_path(art)) as Texture2D == null:
			failures.append("missing packed town art %s" % TownContract.art_path(art))
	if not failures.is_empty():
		for failure in failures:
			push_error(failure)
		quit(1)
		return
	print("export_pack_smoke: %d scenes, %d textures and %d town art files load from the pack" % [
		SCENES.size(), TEXTURES.size(), town_art.size(),
	])
	quit(0)
