extends Node
## Company staff: static profile data, satisfaction, presence/status and
## whether an employee can currently work (account, PC, network, servers).
## NPC nodes in the world mirror this state and report their activity here.

signal employee_changed(id: String)
signal employee_added(id: String)
signal employee_removed(id: String)
signal satisfaction_changed(id: String, value: float)

var departments := {}
var employees := {}            # id -> Dictionary
var spare_desks := {}          # hostname -> room id
var _hire_pool: Array = []
var _layout_rooms := {}


func _ready() -> void:
	departments = DataLoader.load_json("res://data/employees/departments.json")
	var layout: Dictionary = DataLoader.load_json("res://data/world/office_layout.json")
	for r in layout["rooms"]:
		_layout_rooms[r["id"]] = r
	for o in layout["objects"]:
		if o["type"] == "workstation" and o.get("owner", "") == "" and not o.get("soc", false):
			spare_desks[o["hostname"]] = o.get("room", "")


func reset_state() -> void:
	employees.clear()
	for e in DataLoader.load_json("res://data/employees/employees.json"):
		var emp: Dictionary = e.duplicate(true)
		emp["satisfaction"] = randf_range(62.0, 80.0)
		emp["status"] = "home"
		emp["present"] = false
		emp["hire_day"] = 0
		emp["colleague"] = emp.get("colleague", false)
		emp["start"] = int(emp["start"])
		emp["end"] = int(emp["end"])
		emp["sprite"] = int(emp["sprite"])
		emp["it_skill"] = int(emp["it_skill"])
		employees[emp["id"]] = emp
	_hire_pool = DataLoader.load_json("res://data/employees/new_hires.json")


func get_employee(id: String) -> Dictionary:
	return employees.get(id, {})


func all_ids() -> Array:
	return employees.keys()


func staff_ids() -> Array:
	## Employees that are not IT colleagues (they create tickets).
	var res := []
	for id in employees:
		if not employees[id].get("colleague", false):
			res.append(id)
	return res


func colleagues() -> Array:
	var res := []
	for id in employees:
		if employees[id].get("colleague", false):
			res.append(id)
	return res


func department_name(dept: String) -> String:
	return departments.get(dept, {}).get("name", dept)


func get_dept(id: String) -> Dictionary:
	return departments.get(get_employee(id).get("department", ""), {})


func get_by_username(username: String) -> String:
	for id in employees:
		if employees[id]["username"] == username:
			return id
	return ""


func get_by_desk(hostname: String) -> String:
	for id in employees:
		if employees[id]["desk"] == hostname:
			return id
	return ""


func set_status(id: String, status: String, present: bool) -> void:
	if not employees.has(id):
		return
	var e: Dictionary = employees[id]
	if e["status"] == status and e["present"] == present:
		return
	e["status"] = status
	e["present"] = present
	employee_changed.emit(id)


func change_satisfaction(id: String, delta: float, reason := "") -> void:
	if not employees.has(id):
		return
	var e: Dictionary = employees[id]
	if "VIP" in e["traits"] and delta < 0:
		delta *= 1.5
	if "freundlich" in e["traits"] and delta < 0:
		delta *= 0.7
	e["satisfaction"] = clampf(e["satisfaction"] + delta, 0.0, 100.0)
	satisfaction_changed.emit(id, e["satisfaction"])
	employee_changed.emit(id)
	if reason != "" and absf(delta) >= 5.0:
		GameManager.notify("%s: Zufriedenheit %+d (%s)" % [e["name"], int(delta), reason], "info" if delta > 0 else "warning")


func average_satisfaction() -> float:
	var total := 0.0
	var n := 0
	for id in staff_ids():
		total += employees[id]["satisfaction"]
		n += 1
	return total / maxf(n, 1)


## Returns "" when the employee can work, otherwise a human readable reason.
func work_blocker(id: String) -> String:
	var e := get_employee(id)
	if e.is_empty():
		return "unbekannt"
	var user: Dictionary = DirectoryManager.get_user(e["username"])
	if user.is_empty():
		return "Kein Benutzerkonto"
	if not user["enabled"]:
		return "Konto deaktiviert"
	if user["locked"]:
		return "Konto gesperrt"
	var asset: Dictionary = AssetManager.get_asset(e["desk"])
	if not asset.is_empty():
		if asset["state"] != "ok":
			return "PC defekt"
		if asset.get("isolated", false):
			return "PC isoliert"
	if not NetworkManager.client_online(e["desk"]):
		return "Kein Netzwerk"
	return ""


func can_work(id: String) -> bool:
	return work_blocker(id) == ""


func free_desk_for(dept: String) -> String:
	var room: String = departments.get(dept, {}).get("room", "")
	for host in spare_desks:
		if spare_desks[host] == room and get_by_desk(host) == "":
			return host
	for host in spare_desks:
		if get_by_desk(host) == "" and not host.begins_with("PC-IT"):
			return host
	return ""


func has_hire_candidates() -> bool:
	for h in _hire_pool:
		if free_desk_for(h["department"]) != "":
			return true
	return false


## Creates a new hire (used by the "new employee" event). The AD account must
## be created by the player through an onboarding ticket.
func hire_next() -> Dictionary:
	for i in _hire_pool.size():
		var h: Dictionary = _hire_pool[i]
		var desk := free_desk_for(h["department"])
		if desk == "":
			continue
		_hire_pool.remove_at(i)
		var id: String = h["username"].replace(".", "_")
		var emp := {
			"id": id, "name": h["name"], "first": h["first"], "age": int(h["age"]),
			"department": h["department"], "position": h["position"], "desk": desk,
			"start": 480, "end": 1020, "it_skill": int(h["it_skill"]), "traits": h["traits"],
			"sprite": 22 + (employees.size() % 6), "username": h["username"],
			"satisfaction": 70.0, "status": "home", "present": false,
			"hire_day": TimeManager.day, "colleague": false,
		}
		employees[id] = emp
		AssetManager.ensure_pc(desk, id)
		employee_added.emit(id)
		return emp
	return {}


func add_colleague(id: String, display_name: String, desk: String, sprite: int) -> void:
	if employees.has(id):
		return
	employees[id] = {
		"id": id, "name": display_name, "first": display_name.split(" ")[0], "age": 24,
		"department": "it", "position": "Junior-Administrator", "desk": desk, "start": 480,
		"end": 1020, "it_skill": 4, "traits": ["hilfsbereit"], "sprite": sprite,
		"username": display_name.to_lower().replace(" ", "."), "satisfaction": 80.0,
		"status": "home", "present": false, "hire_day": TimeManager.day, "colleague": true,
	}
	DirectoryManager.create_user_internal(employees[id])
	AssetManager.ensure_pc(desk, id)
	employee_added.emit(id)


func on_hour() -> void:
	for id in staff_ids():
		var e: Dictionary = employees[id]
		if not e["present"]:
			continue
		var open := TicketManager.get_open_tickets_for(id)
		if open.is_empty():
			if e["satisfaction"] < 75.0:
				change_satisfaction(id, 1.5)
		else:
			var penalty := 0.0
			for t in open:
				penalty += 0.5 + (2.0 if t.sla_breached else 0.0)
			change_satisfaction(id, -penalty)
		if not can_work(id):
			change_satisfaction(id, -3.0)


func on_day_start(_day: int) -> void:
	for id in employees:
		employees[id]["status"] = "home"
		employees[id]["present"] = false


func to_dict() -> Dictionary:
	return {"employees": employees, "hire_pool": _hire_pool}


func from_dict(d: Dictionary) -> void:
	employees = d.get("employees", {})
	for id in employees:
		var e: Dictionary = employees[id]
		for k in ["start", "end", "sprite", "it_skill", "age", "hire_day"]:
			if e.has(k):
				e[k] = int(e[k])
		e["satisfaction"] = float(e.get("satisfaction", 70.0))
	_hire_pool = d.get("hire_pool", [])
