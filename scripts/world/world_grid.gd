class_name WorldGrid
extends RefCounted
## Tile grid of the building with A* pathfinding for NPCs.

const TILE := 16

var width := 0
var height := 0
var astar := AStarGrid2D.new()
var room_at := {}     # Vector2i -> room id


func setup(w: int, h: int) -> void:
	width = w
	height = h
	astar.region = Rect2i(0, 0, w, h)
	astar.cell_size = Vector2(TILE, TILE)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.update()
	astar.fill_solid_region(astar.region, true)


func set_walkable(cell: Vector2i, walkable: bool) -> void:
	if astar.is_in_boundsv(cell):
		astar.set_point_solid(cell, not walkable)


func is_walkable(cell: Vector2i) -> bool:
	return astar.is_in_boundsv(cell) and not astar.is_point_solid(cell)


func path(from: Vector2i, to: Vector2i) -> Array:
	if not is_walkable(to):
		to = nearest_walkable(to)
	if not is_walkable(from):
		from = nearest_walkable(from)
	var pts := astar.get_point_path(from, to)
	var res := []
	for p in pts:
		res.append(p + Vector2(TILE / 2.0, TILE / 2.0))
	return res


func nearest_walkable(cell: Vector2i) -> Vector2i:
	if is_walkable(cell):
		return cell
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := cell + Vector2i(dx, dy)
				if is_walkable(c):
					return c
	return cell


static func to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / TILE), floori(pos.y / TILE))


static func to_pos(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * TILE + TILE / 2.0, cell.y * TILE + TILE / 2.0)
