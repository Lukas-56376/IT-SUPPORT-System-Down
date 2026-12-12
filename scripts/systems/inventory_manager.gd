extends Node
## Player backpack, company hardware storage (Hardwarelager) and orders.
## Items are defined as ItemData resources in res://resources/items.

signal inventory_changed
signal storage_changed

const CAPACITY := 16

var defs := {}               # id -> ItemData
var carried := {}            # id -> count
var storage := {}            # id -> count
var deliveries: Array = []   # [{item, count, day}]
var coffee_until := 0


func _ready() -> void:
	for r in DataLoader.load_resources("res://resources/items"):
		defs[r.id] = r


func reset_state() -> void:
	carried = {"cable": 1, "usb_stick": 1}
	storage = {"cable": 6, "keyboard": 3, "mouse": 4, "monitor": 2, "nic": 2, "hdd": 2, "ssd": 2,
		"ram": 3, "toner": 5, "psu": 2, "net_adapter": 2, "fan": 2, "laptop": 1, "sfp_module": 1}
	deliveries = []
	coffee_until = 0


func get_def(id: String) -> ItemData:
	return defs.get(id)


func item_name(id: String) -> String:
	var d := get_def(id)
	return d.display_name if d else id


func count(id: String) -> int:
	return carried.get(id, 0)


func total_carried() -> int:
	var n := 0
	for id in carried:
		n += carried[id]
	return n


func has_item(id: String, amount := 1) -> bool:
	return count(id) >= amount


func add_item(id: String, amount := 1) -> bool:
	if total_carried() + amount > CAPACITY:
		GameManager.notify("Dein Inventar ist voll (%d Gegenstände)." % CAPACITY, "error")
		return false
	carried[id] = count(id) + amount
	inventory_changed.emit()
	return true


func remove_item(id: String, amount := 1) -> bool:
	if count(id) < amount:
		return false
	carried[id] -= amount
	if carried[id] <= 0:
		carried.erase(id)
	inventory_changed.emit()
	return true


func take_from_storage(id: String, amount := 1) -> bool:
	if storage.get(id, 0) < amount:
		return false
	if not add_item(id, amount):
		return false
	storage[id] -= amount
	if storage[id] <= 0:
		storage.erase(id)
	AudioManager.play("pickup")
	storage_changed.emit()
	return true


func put_into_storage(id: String, amount := 1) -> bool:
	var d := get_def(id)
	if d == null or d.category in ["waste", "security"]:
		GameManager.notify("%s gehört nicht ins Lager - bitte korrekt entsorgen." % item_name(id), "warning")
		return false
	if not remove_item(id, amount):
		return false
	storage[id] = storage.get(id, 0) + amount
	storage_changed.emit()
	return true


## method: "ewaste" | "shredder" | "security"
func dispose(id: String, method: String) -> String:
	var d := get_def(id)
	if d == null or not has_item(id):
		return "Gegenstand nicht vorhanden."
	if d.disposal == "":
		return "%s kann nicht entsorgt werden." % d.display_name
	if d.disposal == "shredder" and method == "ewaste":
		remove_item(id)
		ProgressionManager.add_xp(0)
		GameManager.notify("Datenschutzverstoß! Datenträger gehören in den Shredder, nicht in den Elektroschrott.", "warning")
		EmployeeManager.change_satisfaction("brandt", -5.0)
		return ""
	if d.disposal != method and not (d.disposal == "ewaste" and method == "shredder"):
		return "Falsche Entsorgung für %s." % d.display_name
	remove_item(id)
	if d.category == "waste":
		ProgressionManager.add_xp(5, "Korrekt entsorgt")
	elif d.category == "security":
		ProgressionManager.add_xp(25, "Unbekannten USB-Stick sicher abgegeben")
		SecurityManager.add_log("SOC", "INFO", "Unbekannter USB-Stick zur Analyse abgegeben (enthielt Schadsoftware)", {})
	return ""


func order(id: String, amount: int, express: bool) -> String:
	var d := get_def(id)
	if d == null or d.price <= 0:
		return "Dieser Artikel kann nicht bestellt werden."
	var cost := d.price * amount
	if express:
		cost = int(cost * 1.5) + 20
	if not ProgressionManager.spend_money(cost, "Bestellung %dx %s" % [amount, d.display_name]):
		return "Nicht genug Budget."
	if express:
		storage[id] = storage.get(id, 0) + amount
		storage_changed.emit()
		GameManager.notify("Expresslieferung im Hardwarelager eingetroffen: %dx %s" % [amount, d.display_name], "success")
	else:
		deliveries.append({"item": id, "count": amount, "day": TimeManager.day + 1})
		GameManager.notify("Bestellung aufgegeben - Lieferung morgen früh ins Hardwarelager.", "info")
	return ""


func drink_coffee() -> void:
	coffee_until = TimeManager.get_abs_minute() + 60
	GameManager.notify("Frischer Kaffee! Du bist 60 Minuten lang schneller unterwegs.", "success")


func has_coffee_boost() -> bool:
	return TimeManager.get_abs_minute() < coffee_until


func on_day_start(day: int) -> void:
	var remaining := []
	var arrived := []
	for d in deliveries:
		if int(d["day"]) <= day:
			storage[d["item"]] = storage.get(d["item"], 0) + int(d["count"])
			arrived.append("%dx %s" % [int(d["count"]), item_name(d["item"])])
		else:
			remaining.append(d)
	deliveries = remaining
	if ProgressionManager.has_upgrade("parts_subscription"):
		for id in ["cable", "toner", "mouse", "keyboard"]:
			storage[id] = maxi(storage.get(id, 0), 4)
		arrived.append("Ersatzteil-Abo aufgefüllt")
	if not arrived.is_empty():
		GameManager.notify("Lieferung im Hardwarelager: %s" % ", ".join(arrived), "info")
	storage_changed.emit()


func to_dict() -> Dictionary:
	return {"carried": carried, "storage": storage, "deliveries": deliveries, "coffee": coffee_until}


func from_dict(d: Dictionary) -> void:
	carried = {}
	for k in d.get("carried", {}):
		carried[k] = int(d["carried"][k])
	storage = {}
	for k in d.get("storage", {}):
		storage[k] = int(d["storage"][k])
	deliveries = d.get("deliveries", [])
	coffee_until = int(d.get("coffee", 0))
