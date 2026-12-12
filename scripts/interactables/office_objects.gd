class_name OfficeObjects
extends RefCounted
## Registry of world object types: maps a layout "type" to its script,
## texture, sprite frames, footprint and collision. Used by World.

const TYPES := {
	# type: [script, texture, hframes, vframes, w, h, solid]
	"printer": ["res://scripts/interactables/printer_object.gd", "res://assets/computers/printer.png", 4, 1, 1, 1, true],
	"server_rack": ["res://scripts/interactables/server_rack.gd", "res://assets/servers/server_rack.png", 2, 4, 1, 1, true],
	"network_rack": ["res://scripts/interactables/network_rack.gd", "res://assets/network/network_rack.png", 2, 4, 1, 1, true],
	"ac_unit": ["res://scripts/interactables/ac_unit.gd", "res://assets/servers/ac_unit.png", 2, 1, 1, 1, true],
	"ups": ["res://scripts/interactables/ups_object.gd", "res://assets/servers/ups.png", 2, 1, 1, 1, true],
	"tape_library": ["res://scripts/interactables/tape_library.gd", "res://assets/servers/tape_library.png", 2, 1, 2, 1, true],
	"storage_shelf": ["res://scripts/interactables/storage_shelf.gd", "res://assets/furniture/storage_shelf.png", 1, 1, 2, 1, true],
	"delivery_point": ["res://scripts/interactables/delivery_point.gd", "res://assets/furniture/table.png", 1, 1, 2, 1, true],
	"coffee_machine": ["res://scripts/interactables/coffee_machine.gd", "res://assets/furniture/coffee_machine.png", 1, 1, 1, 1, true],
	"vending": ["res://scripts/interactables/vending_machine.gd", "res://assets/furniture/vending.png", 1, 1, 1, 1, true],
	"ewaste_bin": ["res://scripts/interactables/disposal_object.gd", "res://assets/furniture/ewaste_bin.png", 1, 1, 1, 1, true],
	"shredder": ["res://scripts/interactables/disposal_object.gd", "res://assets/furniture/shredder.png", 1, 1, 1, 1, true],
	"cabinet": ["res://scripts/interactables/cabinet_object.gd", "res://assets/furniture/cabinet.png", 1, 1, 1, 1, true],
	"corkboard": ["res://scripts/interactables/notice_board.gd", "res://assets/furniture/corkboard.png", 1, 1, 2, 0, false],
	"ticket_dashboard": ["res://scripts/interactables/ticket_dashboard.gd", "res://assets/computers/ticket_dashboard.png", 2, 1, 2, 0, false],
	"soc_wall": ["res://scripts/interactables/soc_wall.gd", "res://assets/computers/soc_wall.png", 3, 1, 3, 0, false],
	"meeting_display": ["res://scripts/interactables/display_object.gd", "res://assets/computers/tv_on.png", 1, 1, 2, 0, false],
	"access_point": ["res://scripts/interactables/access_point.gd", "res://assets/network/access_point.png", 1, 1, 1, 0, false],
	"water_cooler": ["res://scripts/interactables/water_cooler.gd", "res://assets/furniture/water_cooler.png", 1, 1, 1, 1, true],
	# pure decoration
	"plant_small": ["", "res://assets/furniture/plant_small.png", 1, 1, 1, 1, true],
	"plant_big": ["", "res://assets/furniture/plant_big.png", 1, 1, 1, 1, true],
	"couch": ["", "res://assets/furniture/couch_blue.png", 1, 1, 2, 1, true],
	"armchair": ["", "res://assets/furniture/armchair.png", 1, 1, 1, 1, true],
	"table": ["", "res://assets/furniture/table.png", 1, 1, 2, 1, true],
	"table_small": ["", "res://assets/furniture/table_small.png", 1, 1, 1, 1, true],
	"meeting_table": ["", "res://assets/furniture/meeting_table.png", 1, 1, 4, 2, true],
	"bookshelf": ["", "res://assets/furniture/bookshelf.png", 1, 1, 2, 1, true],
	"crate": ["", "res://assets/furniture/crate.png", 1, 1, 1, 1, true],
	"box_small": ["", "res://assets/furniture/box_small.png", 1, 1, 1, 1, true],
	"fridge": ["", "res://assets/furniture/fridge.png", 1, 1, 1, 1, true],
	"kitchen_counter": ["", "res://assets/furniture/kitchen_counter.png", 1, 1, 3, 1, true],
	"toilet": ["", "res://assets/furniture/toilet.png", 1, 1, 1, 1, true],
	"sink": ["", "res://assets/furniture/sink.png", 1, 1, 1, 1, true],
	"floor_lamp": ["res://scripts/interactables/lamp_object.gd", "res://assets/furniture/floor_lamp.png", 1, 1, 1, 1, true],
	"trash_bin": ["", "res://assets/furniture/trash_bin.png", 1, 1, 1, 1, true],
	"beanbag": ["", "res://assets/furniture/beanbag.png", 1, 1, 1, 1, true],
	"whiteboard": ["", "res://assets/furniture/whiteboard.png", 1, 1, 2, 0, false],
	"picture": ["", "res://assets/furniture/picture.png", 1, 1, 1, 0, false],
	"wall_clock": ["", "res://assets/furniture/wall_clock.png", 1, 1, 1, 0, false],
	"extinguisher": ["", "res://assets/furniture/extinguisher.png", 1, 1, 1, 0, false],
}


static func create(world: Node, d: Dictionary) -> WorldObject:
	var type: String = d["type"]
	var obj: WorldObject
	if type == "workstation":
		obj = load("res://scripts/interactables/computer_station.gd").new()
		obj.setup(world, d, Vector2i(int(d.get("w", 2)), 1), "", 1, 1, true)
		return obj
	if not TYPES.has(type):
		push_warning("Unknown object type %s" % type)
		return null
	var def: Array = TYPES[type]
	if def[0] != "":
		obj = load(def[0]).new()
	else:
		obj = WorldObject.new()
	var tex: String = def[1]
	if type == "couch" and d.get("room", "") in ["break", "reception"]:
		tex = "res://assets/furniture/couch_green.png"
	obj.setup(world, d, Vector2i(def[4], def[5]), tex, def[2], def[3], def[6])
	return obj
