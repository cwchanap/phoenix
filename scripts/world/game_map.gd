class_name GameMap
extends Node2D

## How the farmer arrives on a map: at its authored spawn (a new run, a
## Continue, the Harvest Market's night), off the kei truck, or through the
## farmhouse door.
enum Arrival { SPAWN, TRUCK, DOOR }

const SHADOW_TEXTURE := preload("res://assets/sprites/proof-shadow.png")
const TRUCK_TEXTURE := preload("res://assets/sprites/kei-truck.png")
## Shadow scale for a prop wider than one cell, as on the farm.
const WIDE_SHADOW_SCALE := 9.0
## The group of props too low to hide the farmer (HPA-992). They may still sit
## in `player_occluder` for their sort proxy, but they never fade.
const LOW_PROP_GROUP := &"low_prop"

func spawn_position(_arrival: Arrival = Arrival.SPAWN) -> Vector2:
	return Vector2.ZERO

func camera_bounds() -> Rect2:
	return Rect2()

func map_size() -> Vector2i:
	return Vector2i.ZERO

## The map's E-interact regions, from its contract (HPA-743).
func interact_regions() -> Array:
	return []

## The parked kei truck's interactable cell; E there opens the destination card.
func truck_cell() -> Vector2i:
	return Vector2i(-1, -1)

## The cells Space works by contact rather than by the raw target tile
## ({cell, footprint}), like E regions: the hills spots are one-cell blockers
## the player cannot stand on, so the probe ahead often slides past them.
func work_regions() -> Array:
	return []

## Multi-cell occluders keyed by Entities child name, from its contract.
func multi_cell_occluders() -> Dictionary:
	return {}

## Redraws whatever the map shows from session state.
func refresh(_snapshot: Dictionary) -> void:
	pass

func _install_sort_proxies(entities: Node2D, occluders: Dictionary) -> void:
	for prop_name in occluders:
		var prop := entities.get_node_or_null(prop_name) as Node2D
		if prop == null or prop.get_parent() != entities:
			continue
		var proxy := Node2D.new()
		proxy.name = "%sSortProxy" % prop_name
		var child_index := prop.get_index()
		var prop_position := prop.position
		entities.remove_child(prop)
		entities.add_child(proxy)
		entities.move_child(proxy, child_index)
		proxy.add_child(prop)
		proxy.position = prop_position
		prop.position = Vector2.ZERO

## A 2x prop on its footprint's ground anchor, like the farm's authored ones:
## a ground shadow, then the sprite offset up by half its frame. Props the
## farmer can walk behind join the `player_occluder` group and fade.
func _prop(
	node_name: String,
	footprint: Rect2,
	texture: Texture2D,
	occluder: bool,
	shadow := true,
) -> Node2D:
	var root := Node2D.new()
	root.name = node_name
	if occluder:
		root.add_to_group("player_occluder")
	root.position = WorldMath.footprint_ground_anchor(footprint)
	if shadow:
		var shade := Sprite2D.new()
		shade.name = "Shadow"
		shade.texture = SHADOW_TEXTURE
		if footprint.size.x > 1.0 or footprint.size.y > 1.0:
			shade.scale = Vector2(WIDE_SHADOW_SCALE, WIDE_SHADOW_SCALE)
		root.add_child(shade)
	var sprite := _art_sprite(texture)
	sprite.name = "Sprite2D"
	sprite.offset = Vector2(0.0, -texture.get_height() / 2.0)
	root.add_child(sprite)
	return root

## The parked kei truck on its footprint's ground anchor (1x art, facing +x).
func _truck(footprint: Rect2) -> Node2D:
	var root := Node2D.new()
	root.name = "Truck"
	root.add_to_group("player_occluder")
	root.position = WorldMath.footprint_ground_anchor(footprint)
	var shadow := Sprite2D.new()
	shadow.name = "Shadow"
	shadow.texture = SHADOW_TEXTURE
	root.add_child(shadow)
	var sprite := Sprite2D.new()
	sprite.name = "Sprite2D"
	sprite.texture = TRUCK_TEXTURE
	sprite.offset = Vector2(0.0, -48.0)
	sprite.hframes = 2
	sprite.flip_h = true
	root.add_child(sprite)
	return root

static func _art_sprite(texture: Texture2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.scale = Vector2(WorldContract.PROP_ART_SCALE, WorldContract.PROP_ART_SCALE)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return sprite

func _fill_collision(
	static_collision: StaticBody2D,
	node_name: String,
	footprint: Rect2,
) -> void:
	var collision := static_collision.get_node(node_name) as CollisionPolygon2D
	collision.polygon = WorldMath.footprint_to_polygon(footprint)

func _fill_perimeters(
	static_collision: StaticBody2D,
	size: Vector2i,
) -> void:
	var perimeter_names := ["PerimeterTop", "PerimeterRight", "PerimeterBottom", "PerimeterLeft"]
	var perimeter_rects := WorldContract.perimeter_footprints(size)
	for index in perimeter_rects.size():
		_fill_collision(static_collision, perimeter_names[index], perimeter_rects[index])

func _add_collisions(
	body: StaticBody2D,
	rects: Array[Rect2],
	prefix := "Collision",
) -> void:
	for index in rects.size():
		var collision := CollisionPolygon2D.new()
		collision.name = "%s%d" % [prefix, index]
		collision.polygon = WorldMath.footprint_to_polygon(rects[index])
		body.add_child(collision)

## Blocking terrain as collision runs over the map's resolved material grid;
## `blocks` answers whether one cell blocks movement.
func _add_terrain_collisions(
	body: StaticBody2D,
	size: Vector2i,
	blocks: Callable,
) -> void:
	_add_collisions(body, TerrainTable.collision_rects(size, blocks), "TerrainCollision")
