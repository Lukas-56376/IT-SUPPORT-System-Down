class_name World
extends Node2D
## The walkable office. Built at runtime from data/world/office_layout.json:
## floor + wall TileMapLayers, y-sorted furniture/devices/doors, the player,
## all NPCs, lighting and the pathfinding grid.

const TILE := 16
const PLAYER_SCRIPT := preload("res://scripts/player/player.gd")
const NPC_SCRIPT := preload("res://scripts/npc/npc.gd")

var layout := {}
var rooms := {}               # id -> room dict
var grid := WorldGrid.new()
var floor_layer: TileMapLayer
var wall_layer: TileMapLayer
var entities: Node2D
var player: CharacterBody2D
var npcs := {}                # employee id -> NPC
var objects: Array = []
var workstations := {}        # hostname -> ComputerStation
var printers := {}            # printer id -> object
var points := {}              # named points of interest -> Array[Vector2i]
var modulate_node: CanvasModulate
var _cell_room := {}          # Vector2i -> room id
var _floor_cells := {}        # Vector2i -> true
var _last_room := ""
var _power_flicker := 0.0


func _ready() -> void:
	add_to_group("world")
	add_to_group("save_world")
	layout = DataLoader.load_json("res://data/world/office_layout.json")
	for r in layout["rooms"]:
		rooms[r["id"]] = r
	grid.setup(int(layout["width"]), int(layout["height"]))
	_build_tiles()
	entities = Node2D.new()
	entities.name = "Entities"
	entities.y_sort_enabled = true
	add_child(entities)
	_build_doors()
	_build_objects()
	_build_grid()
	_spawn_player()
	_spawn_npcs()
	modulate_node = CanvasModulate.new()
	add_child(modulate_node)
	EmployeeManager.employee_added.connect(_on_employee_added)
	EventManager.usb_stick_spawned.connect(spawn_usb_stick)
	_update_lighting(0.0)


func _process(delta: float) -> void:
	_update_lighting(delta)
	if player:
		var rid := room_id_at(WorldGrid.to_cell(player.global_position))
		if rid != _last_room:
			_last_room = rid
			var dark: bool = rooms.get(rid, {}).get("ambient", "") == "dark"
			AudioManager.set_ambience(1.0 if dark else 0.0)
			if rid == "hw_storage":
				GameManager.complete_objective("visit_storage")


# --------------------------------------------------------------------------
# Building
# --------------------------------------------------------------------------
func _build_tiles() -> void:
	var ts := TilesetBuilder.build()
	floor_layer = TileMapLayer.new()
	floor_layer.name = "Floor"
	floor_layer.tile_set = ts
	floor_layer.z_index = -10
	add_child(floor_layer)
	wall_layer = TileMapLayer.new()
	wall_layer.name = "Walls"
	wall_layer.tile_set = ts
	wall_layer.z_index = -9
	add_child(wall_layer)
	var w: int = layout["width"]
	var h: int = layout["height"]
	var b: Array = layout["building"]
	var bx: int = b[0]
	var by: int = b[1]
	var bw: int = b[2]
	var bh: int = b[3]
	# outside
	var exit_x := 0
	for d in layout["doors"]:
		if d["kind"] == "exit":
			exit_x = int(d["x"])
	for y in h:
		for x in w:
			var c := Vector2i(x, y)
			var inside := x >= bx and x < bx + bw and y >= by and y < by + bh
			if not inside:
				var path := y >= by + bh and x >= exit_x - 1 and x <= exit_x + 2
				var name_ := ("pavement_%d" if path else "grass_%d") % _variant(x, y)
				floor_layer.set_cell(c, 0, TilesetBuilder.tile(name_))
	# room floors
	for r in layout["rooms"]:
		var rect: Array = r["rect"]
		for y in range(rect[1], rect[1] + rect[3]):
			for x in range(rect[0], rect[0] + rect[2]):
				var c := Vector2i(x, y)
				floor_layer.set_cell(c, 0, TilesetBuilder.tile("%s_%d" % [r["floor"], _variant(x, y)]))
				_cell_room[c] = r["id"]
				_floor_cells[c] = true
	# door cells
	var door_cells := {}
	for d in layout["doors"]:
		for i in int(d["w"]):
			var c := Vector2i(int(d["x"]) + i, int(d["y"]))
			door_cells[c] = d
			var below := room_id_at(c + Vector2i(0, 1))
			var above := room_id_at(c - Vector2i(0, 1))
			var fl := "stone"
			if d["kind"] == "exit":
				fl = "mat"
			elif rooms.has(below) and not below.begins_with("corridor"):
				fl = rooms[below]["floor"]
			elif rooms.has(above):
				fl = rooms[above]["floor"]
			var tile_name := "mat_0" if fl == "mat" else "%s_%d" % [fl, _variant(c.x, c.y)]
			floor_layer.set_cell(c, 0, TilesetBuilder.tile(tile_name))
			_floor_cells[c] = true
			_cell_room[c] = d["room"] if d["room"] != "outside" and d["room"] != "" else (below if below != "" else above)
	# walls: every building cell that is not floor
	for y in range(by, by + bh):
		for x in range(bx, bx + bw):
			var c := Vector2i(x, y)
			if _floor_cells.has(c):
				continue
			var below := Vector2i(x, y + 1)
			var tile_name := "wall_cap"
			if _floor_cells.has(below) and not door_cells.has(below):
				var style: String = rooms.get(room_id_at(below), {}).get("wall_style", "office")
				tile_name = "wall_" + style
				if y == by and x % 4 == 1:
					tile_name += "_window"
			elif y == by + bh - 1:
				tile_name = "wall_brick_window" if x % 5 == 2 else "wall_brick"
			wall_layer.set_cell(c, 0, TilesetBuilder.tile(tile_name))


func _variant(x: int, y: int) -> int:
	return int(abs(sin(x * 12.9898 + y * 78.233) * 43758.5453)) % 2 if (x * 7 + y * 3) % 5 == 0 else 0


func _build_doors() -> void:
	for d in layout["doors"]:
		if d["kind"] == "opening":
			continue
		var obj: WorldObject
		if d["kind"] == "exit":
			obj = load("res://scripts/interactables/exit_door.gd").new()
			obj.setup(self, d, Vector2i(2, 1), "res://assets/furniture/exit_door.png", 1, 1, false)
		else:
			obj = load("res://scripts/interactables/door_object.gd").new()
			obj.setup(self, d, Vector2i(2, 1), "res://assets/furniture/door.png", 3, 1, false)
		entities.add_child(obj)
		objects.append(obj)


func _build_objects() -> void:
	for o in layout["objects"]:
		var obj := OfficeObjects.create(self, o)
		if obj == null:
			continue
		entities.add_child(obj)
		objects.append(obj)
		match o["type"]:
			"workstation":
				workstations[o["hostname"]] = obj
			"printer":
				printers[o["printer"]] = obj
				_add_point("printer_" + o["printer"], Vector2i(int(o["x"]), int(o["y"]) + 1))
			"coffee_machine":
				_add_point("coffee", Vector2i(int(o["x"]), int(o["y"]) + 1))
			"water_cooler":
				_add_point("water", Vector2i(int(o["x"]), int(o["y"]) + 1))
			"toilet":
				_add_point("toilet", Vector2i(int(o["x"]), int(o["y"]) + 1))
			"couch", "armchair", "beanbag":
				_add_point("lounge", Vector2i(int(o["x"]), int(o["y"]) + 1))


func _add_point(key: String, cell: Vector2i) -> void:
	if not points.has(key):
		points[key] = []
	points[key].append(cell)


func _build_grid() -> void:
	for c in _floor_cells:
		grid.set_walkable(c, true)
	for o in layout["objects"]:
		var t: String = o["type"]
		var size := Vector2i(1, 1)
		if t == "workstation":
			size = Vector2i(int(o.get("w", 2)), 1)
		elif OfficeObjects.TYPES.has(t):
			var def: Array = OfficeObjects.TYPES[t]
			size = Vector2i(def[4], def[5])
			if not def[6]:
				continue
		for yy in size.y:
			for xx in size.x:
				grid.set_walkable(Vector2i(int(o["x"]) + xx, int(o["y"]) + yy), false)
	# make sure seat cells stay walkable
	for o in layout["objects"]:
		if o["type"] == "workstation" and o.has("seat"):
			grid.set_walkable(Vector2i(int(o["seat"][0]), int(o["seat"][1])), true)
	# outside: path to the exit
	var b: Array = layout["building"]
	for d in layout["doors"]:
		if d["kind"] == "exit":
			for y in range(int(b[1]) + int(b[3]), int(layout["height"])):
				grid.set_walkable(Vector2i(int(d["x"]), y), true)
				grid.set_walkable(Vector2i(int(d["x"]) + 1, y), true)
			points["exit"] = [Vector2i(int(d["x"]), int(layout["height"]) - 2)]
			points["exit_inside"] = [Vector2i(int(d["x"]), int(d["y"]) - 1)]


func _spawn_player() -> void:
	player = PLAYER_SCRIPT.new()
	player.name = "Player"
	var spawn: Array = layout["player_spawn"]
	player.position = WorldGrid.to_pos(Vector2i(int(spawn[0]), int(spawn[1])))
	var snap: Dictionary = GameManager.world_snapshot
	if snap.has("player"):
		player.position = Vector2(float(snap["player"][0]), float(snap["player"][1]))
		player.facing = snap.get("facing", "down")
	entities.add_child(player)


func _spawn_npcs() -> void:
	for id in EmployeeManager.all_ids():
		_spawn_npc(id)


func _spawn_npc(id: String) -> void:
	if npcs.has(id):
		return
	var npc = NPC_SCRIPT.new()
	npc.name = "NPC_" + id
	npc.setup(self, id)
	entities.add_child(npc)
	npcs[id] = npc


func _on_employee_added(id: String) -> void:
	_spawn_npc(id)


func spawn_usb_stick() -> void:
	var candidates := []
	for c in _floor_cells:
		var rid: String = _cell_room.get(c, "")
		if rid.begins_with("corridor") or rid in ["reception", "break"]:
			if grid.is_walkable(c):
				candidates.append(c)
	if candidates.is_empty():
		return
	var cell: Vector2i = candidates[randi() % candidates.size()]
	var obj: WorldObject = load("res://scripts/interactables/usb_pickup.gd").new()
	obj.setup(self, {"type": "usb", "x": cell.x, "y": cell.y, "room": _cell_room.get(cell, "")}, Vector2i(1, 1), "res://assets/furniture/usb_stick_floor.png", 1, 1, false)
	entities.add_child(obj)
	objects.append(obj)


# --------------------------------------------------------------------------
# Queries used by NPCs / UI
# --------------------------------------------------------------------------
func room_id_at(cell: Vector2i) -> String:
	return _cell_room.get(cell, "")


func room_name_at(pos: Vector2) -> String:
	var rid := room_id_at(WorldGrid.to_cell(pos))
	if rid == "":
		return "Außenbereich"
	return rooms.get(rid, {}).get("name", rid)


func seat_of(hostname: String) -> Vector2i:
	if workstations.has(hostname):
		var d: Dictionary = workstations[hostname].data
		if d.has("seat"):
			return Vector2i(int(d["seat"][0]), int(d["seat"][1]))
	return Vector2i(-1, -1)


func random_point(key: String) -> Vector2i:
	var arr: Array = points.get(key, [])
	if arr.is_empty():
		return Vector2i(-1, -1)
	return arr[randi() % arr.size()]


func random_cell_in_room(rid: String) -> Vector2i:
	var r: Dictionary = rooms.get(rid, {})
	if r.is_empty():
		return Vector2i(-1, -1)
	var rect: Array = r["rect"]
	for _i in 30:
		var c := Vector2i(randi_range(rect[0], rect[0] + rect[2] - 1), randi_range(rect[1], rect[1] + rect[3] - 1))
		if grid.is_walkable(c):
			return c
	return Vector2i(-1, -1)


func helpdesk_cell() -> Vector2i:
	## Where walk-in visitors wait: in front of the player's desk.
	for host in workstations:
		var d: Dictionary = workstations[host].data
		if d.get("owner", "") == "player":
			return Vector2i(int(d["seat"][0]) + 2, int(d["seat"][1]) + 1)
	return Vector2i(16, 30)


func player_desk() -> Node:
	for host in workstations:
		if workstations[host].data.get("owner", "") == "player":
			return workstations[host]
	return null


# --------------------------------------------------------------------------
# Lighting
# --------------------------------------------------------------------------
func _update_lighting(delta: float) -> void:
	var daylight := TimeManager.get_daylight()
	var base := Color(1, 1, 1).lerp(Color(0.62, 0.62, 0.82), 1.0 - daylight)
	if not ServerManager.has_power:
		_power_flicker += delta
		var f := 0.32 + 0.04 * sin(_power_flicker * 7.0)
		base = Color(f + 0.18, f, f + 0.02)
	modulate_node.color = base


# --------------------------------------------------------------------------
# Save
# --------------------------------------------------------------------------
func get_save_data() -> Dictionary:
	if player == null:
		return {}
	return {"player": [player.global_position.x, player.global_position.y], "facing": player.facing}
