extends WorldObject
## A workstation: desk, monitor(s), keyboard, chair and optional phone.
## The monitor shows the live state of the PC asset (on, locked, error, BSOD,
## isolated). The player's own desk opens the virtual operating system;
## other desks open the on-site service panel for tickets on that PC.

var monitor: Sprite2D
var monitor2: Sprite2D
var phone: Sprite2D
var hostname := ""
var _blink := 0.0


func is_interactive() -> bool:
	return true


func _ready_object() -> void:
	hostname = data.get("hostname", "")
	var style: String = data.get("style", "wood")
	var desk_tex := "res://assets/furniture/desk.png"
	match style:
		"white": desk_tex = "res://assets/furniture/desk_white.png"
		"exec": desk_tex = "res://assets/furniture/desk_exec.png"
		"reception": desk_tex = "res://assets/furniture/reception_desk.png"
	var desk := Sprite2D.new()
	desk.texture = load(desk_tex)
	desk.centered = false
	desk.offset = Vector2(-desk.texture.get_width() / 2.0, -desk.texture.get_height())
	add_child(desk)
	var mx := 0.0
	if data.get("dual", false) or data.get("soc", false):
		mx = -5.0
	monitor = _make_monitor(Vector2(mx, -17))
	if data.get("dual", false) or data.get("soc", false):
		monitor2 = _make_monitor(Vector2(9, -17))
	var kb := Sprite2D.new()
	kb.texture = load("res://assets/computers/keyboard.png")
	kb.position = Vector2(mx, -7)
	add_child(kb)
	if data.get("phone", false):
		phone = Sprite2D.new()
		phone.texture = load("res://assets/computers/phone.png")
		phone.position = Vector2(-11, -9)
		add_child(phone)
		TicketManager.phone_ringing.connect(_on_phone)
	if data.has("seat"):
		var chair := Sprite2D.new()
		chair.texture = load("res://assets/furniture/chair.png")
		chair.centered = false
		chair.top_level = false
		chair.offset = Vector2(-8, -16)
		chair.position = Vector2((int(data["seat"][0]) - tile_pos.x) * TILE + 8 - size_tiles.x * TILE / 2.0, TILE - 1)
		chair.z_index = 0
		add_child(chair)
	AssetManager.asset_changed.connect(_refresh.unbind(1))
	DirectoryManager.user_changed.connect(_refresh.unbind(1))
	EmployeeManager.employee_changed.connect(_refresh.unbind(1))
	_refresh()


func _make_monitor(pos: Vector2) -> Sprite2D:
	var m := Sprite2D.new()
	m.texture = load("res://assets/computers/monitor.png")
	m.hframes = 6
	m.position = pos
	add_child(m)
	return m


func _refresh() -> void:
	var st := AssetManager.screen_state(hostname)
	if data.get("soc", false):
		st = "on" if ProgressionManager.level >= 4 or GameManager.mode == "sandbox" else "off"
	var frame: int = {"off": 0, "on": 1, "error": 2, "locked": 3, "bsod": 4, "isolated": 5}.get(st, 0)
	monitor.frame = frame
	if monitor2:
		monitor2.frame = frame if frame != 3 else 1
		if not (is_player_desk() or data.get("soc", false)):
			monitor2.frame = frame


func _process(delta: float) -> void:
	_blink += delta
	if int(_blink * 2.0) % 6 == 0 and _blink > 3.0:
		_blink = 0.0
		_refresh()
	if phone and not TicketManager.pending_call.is_empty():
		phone.position.x = -11 + (1 if int(Time.get_ticks_msec() / 70) % 2 == 0 else 0)


func _on_phone(active: bool) -> void:
	phone.texture = load("res://assets/computers/phone_ring.png" if active else "res://assets/computers/phone.png")
	phone.position.x = -11


func is_player_desk() -> bool:
	return data.get("owner", "") == "player"


func get_prompt() -> String:
	if is_player_desk():
		if not TicketManager.pending_call.is_empty():
			return "[E] Telefon annehmen"
		return "[E] Computer benutzen"
	if data.get("soc", false):
		return "[E] SOC-Arbeitsplatz benutzen"
	var owner := EmployeeManager.get_by_desk(hostname)
	var tickets := TicketManager.tickets_for_target(hostname)
	if not tickets.is_empty():
		return "[E] Vor-Ort-Service: %s (%d Ticket)" % [hostname, tickets.size()]
	if owner == "":
		return "[E] Freier Arbeitsplatz %s" % hostname
	return "[E] PC %s (%s) prüfen" % [hostname, EmployeeManager.get_employee(owner).get("first", "")]


func interact(_player: Node) -> void:
	if is_player_desk():
		if not TicketManager.pending_call.is_empty():
			var t := TicketManager.answer_call()
			if t:
				ui().open_info("Anruf angenommen", "[b]%s[/b] meldet:\n\n\"%s\"\n\nTicket [b]%s[/b] wurde erstellt und dir zugewiesen. Die Befragung ist bereits im Ticket dokumentiert." % [EmployeeManager.get_employee(t.reporter).get("name", ""), t.description, t.number])
			return
		AudioManager.play("keyboard", -6.0)
		GameManager.complete_objective("go_desk")
		ui().open_computer()
		return
	if data.get("soc", false):
		if ProgressionManager.level < 4 and GameManager.mode != "sandbox":
			GameManager.notify("Der SOC-Arbeitsplatz ist ab Level 4 (Security Analyst) verfügbar.", "warning")
			return
		ui().open_computer()
		return
	ui().open_onsite("pc", hostname)
