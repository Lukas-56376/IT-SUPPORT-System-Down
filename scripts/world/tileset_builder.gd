class_name TilesetBuilder
extends RefCounted
## Builds the office TileSet from the generated atlas (assets/sprites/
## tileset_office.png + data/world/tileset_atlas.json). Wall tiles get a full
## collision polygon on physics layer 1.

const TILE := 16

static var _cache: TileSet
static var coords := {}   # tile name -> Vector2i


static func build() -> TileSet:
	if _cache:
		return _cache
	var meta: Dictionary = DataLoader.load_json("res://data/world/tileset_atlas.json")
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, 1)
	ts.set_physics_layer_collision_mask(0, 0)
	var src := TileSetAtlasSource.new()
	src.texture = load("res://assets/sprites/tileset_office.png")
	src.texture_region_size = Vector2i(TILE, TILE)
	ts.add_source(src, 0)
	var half := TILE / 2.0
	var poly := PackedVector2Array([Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)])
	for tile_name in meta["tiles"]:
		var c: Array = meta["tiles"][tile_name]
		var v := Vector2i(int(c[0]), int(c[1]))
		coords[tile_name] = v
		src.create_tile(v)
		if tile_name.begins_with("wall"):
			var td := src.get_tile_data(v, 0)
			td.add_collision_polygon(0)
			td.set_collision_polygon_points(0, 0, poly)
	_cache = ts
	return ts


static func tile(tile_name: String) -> Vector2i:
	if coords.is_empty():
		build()
	return coords.get(tile_name, Vector2i.ZERO)
