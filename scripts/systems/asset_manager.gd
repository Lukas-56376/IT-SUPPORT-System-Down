extends Node
## Hardware inventory of the company: workstation PCs, laptops, printers and
## the meeting room display, including their live condition. World objects
## (monitors, printers, displays) render their state from here.

signal asset_changed(id: String)

const ROOM_SWITCH := {
	"mgmt": "SW-NORD", "accounting": "SW-NORD", "hr": "SW-NORD", "marketing": "SW-NORD", "sales": "SW-NORD",
	"it": "SW-MITTE", "dev": "SW-MITTE", "meeting": "SW-MITTE", "hw_storage": "SW-MITTE", "lager": "SW-MITTE",
	"soc": "SW-SUED", "reception": "SW-SUED", "break": "SW-SUED",
}
const SWITCH_NET := {"SW-NORD": "10.0.20.", "SW-MITTE": "10.0.30.", "SW-SUED": "10.0.40."}
const PC_MODELS := ["Fujitsu Esprimo D7010", "Dell OptiPlex 7090", "HP EliteDesk 800 G6", "Lenovo ThinkCentre M90q"]
const PRINTER_MODELS := ["Kyocera TASKalfa 3253ci", "HP LaserJet M507", "Brother MFC-L9570"]

var assets := {}
var _layout_objects: Array = []


func _ready() -> void:
	var layout: Dictionary = DataLoader.load_json("res://data/world/office_layout.json")
	_layout_objects = layout["objects"]


func reset_state() -> void:
	assets.clear()
	var port_counter := {}
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 4711
	for o in _layout_objects:
		var room: String = o.get("room", "")
		if o["type"] == "workstation":
			var sw: String = ROOM_SWITCH.get(room, "SW-MITTE")
			port_counter[sw] = port_counter.get(sw, 0) + 1
			var owner: String = o.get("owner", "")
			if owner != "player":
				owner = EmployeeManager.get_by_desk(o["hostname"])
			assets[o["hostname"]] = {
				"id": o["hostname"], "type": "pc", "model": PC_MODELS[rnd.randi() % PC_MODELS.size()],
				"owner": owner, "room": room, "state": "ok", "issue": "", "malware": false,
				"isolated": false, "switch": sw, "port": port_counter[sw],
				"ip": SWITCH_NET[sw] + str(20 + port_counter[sw]), "year": rnd.randi_range(2018, 2024),
				"patched": rnd.randf() > 0.25,
			}
		elif o["type"] == "printer":
			var sw2: String = ROOM_SWITCH.get(room, "SW-MITTE")
			port_counter[sw2] = port_counter.get(sw2, 0) + 1
			assets[o["printer"]] = {
				"id": o["printer"], "type": "printer", "model": PRINTER_MODELS[rnd.randi() % PRINTER_MODELS.size()],
				"owner": "", "room": room, "state": "ok", "issue": "", "toner": rnd.randi_range(35, 95),
				"pages": rnd.randi_range(12000, 90000), "switch": sw2, "port": port_counter[sw2],
				"ip": SWITCH_NET[sw2] + str(200 + port_counter[sw2]), "year": rnd.randi_range(2017, 2023),
			}
		elif o["type"] == "meeting_display":
			assets[o["display"]] = {
				"id": o["display"], "type": "display", "model": "Samsung Flip 65\"", "owner": "",
				"room": room, "state": "ok", "issue": "", "switch": "SW-MITTE", "port": 40,
				"ip": "10.0.30.240", "year": 2021,
			}
	assets["LT-SAL-04"] = {
		"id": "LT-SAL-04", "type": "laptop", "model": "Lenovo ThinkPad T14", "owner": "lange",
		"room": "sales", "state": "ok", "issue": "", "malware": false, "isolated": false,
		"switch": "SW-NORD", "port": 0, "ip": "10.0.20.90", "year": 2022, "patched": true,
	}


func get_asset(id: String) -> Dictionary:
	return assets.get(id, {})


func list_by_type(t: String) -> Array:
	var res := []
	for id in assets:
		if t == "" or assets[id]["type"] == t:
			res.append(assets[id])
	res.sort_custom(func(a, b): return a["id"] < b["id"])
	return res


func ensure_pc(hostname: String, owner: String) -> void:
	if assets.has(hostname):
		assets[hostname]["owner"] = owner
		asset_changed.emit(hostname)


func set_state(id: String, state: String, issue := "") -> void:
	if not assets.has(id):
		return
	assets[id]["state"] = state
	assets[id]["issue"] = issue
	asset_changed.emit(id)


func set_flag(id: String, flag: String, value: Variant) -> void:
	if not assets.has(id):
		return
	assets[id][flag] = value
	asset_changed.emit(id)


func printer_ok(id: String) -> bool:
	var a := get_asset(id)
	return not a.is_empty() and a["state"] == "ok" and ServerManager.is_service_available("PRT01", "Druckwarteschlange")


func infected_hosts() -> Array:
	var res := []
	for id in assets:
		if assets[id].get("malware", false):
			res.append(id)
	return res


func pcs() -> Array:
	var res := []
	for id in assets:
		if assets[id]["type"] in ["pc", "laptop"]:
			res.append(id)
	res.sort()
	return res


## Screen frame used by world monitors: off/on/error/locked/bsod/isolated
func screen_state(hostname: String) -> String:
	var a := get_asset(hostname)
	if a.is_empty():
		return "off"
	if a.get("isolated", false):
		return "isolated"
	if a["state"] == "off":
		return "off"
	if a["state"] == "broken":
		return "bsod" if a["issue"] in ["bsod", "driver_bsod"] else "error"
	var owner: String = a.get("owner", "")
	if owner == "player":
		return "on"
	if owner == "":
		return "off" if not TimeManager.is_work_hours() else "locked"
	var emp := EmployeeManager.get_employee(owner)
	if emp.is_empty() or not emp.get("present", false):
		return "off" if TimeManager.is_after_work() else "locked"
	var user := DirectoryManager.get_user(emp["username"])
	if user.is_empty() or not user["enabled"] or user["locked"]:
		return "locked"
	return "on"


func on_day_start(_day: int) -> void:
	for id in assets:
		if assets[id]["type"] == "printer":
			assets[id]["toner"] = maxi(5, assets[id]["toner"] - randi_range(2, 8))


func to_dict() -> Dictionary:
	return {"assets": assets}


func from_dict(d: Dictionary) -> void:
	var loaded: Dictionary = d.get("assets", {})
	for id in loaded:
		var a: Dictionary = loaded[id]
		for k in ["port", "year", "toner", "pages"]:
			if a.has(k):
				a[k] = int(a[k])
		assets[id] = a
