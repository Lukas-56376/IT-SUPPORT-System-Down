extends Modal
## On-site service at a physical device (PC, printer, display, server rack,
## network rack). Shows the live device state, physical actions and every
## open ticket for that device with on-site diagnostics and repairs.

var kind := ""
var device_id := ""
var info_box: VBoxContainer
var action_msg := ""
var tickets_box: VBoxContainer


func _init(p_kind: String, p_id: String) -> void:
	super("Vor-Ort-Service: %s" % p_id, Vector2(1100, 760))
	kind = p_kind
	device_id = p_id
	refresh_interval = 1.0


func build() -> void:
	var content := UI.vbox(10)
	info_box = UI.vbox(6)
	content.add_child(info_box)
	_build_info()
	tickets_box = UI.vbox(10)
	content.add_child(tickets_box)
	_build_tickets()
	body.add_child(UI.scroll(content))
	TicketManager.tickets_changed.connect(_on_tickets_changed)


func _on_tickets_changed() -> void:
	if is_inside_tree():
		_build_tickets()


func refresh() -> void:
	_build_info()


func _act(result: String, ok_text: String) -> void:
	if result == "":
		action_msg = "[color=#3ecf7a]%s[/color]" % ok_text
		AudioManager.play("success", -6.0)
	else:
		action_msg = "[color=#ff5a5a]%s[/color]" % result
		AudioManager.play("error", -8.0)
	_build_info()


func _build_info() -> void:
	UI.clear(info_box)
	match kind:
		"pc": _info_pc()
		"printer": _info_printer()
		"display": _info_display()
		"server": _info_server()
		"network": _info_network()
	if action_msg != "":
		info_box.add_child(UI.rich(action_msg, 17))


func _kv(text: String) -> void:
	info_box.add_child(UI.rich(text, 17))


func _info_pc() -> void:
	var a := AssetManager.get_asset(device_id)
	if a.is_empty():
		_kv("Kein Gerät gefunden.")
		return
	var owner: String = a.get("owner", "")
	var emp := EmployeeManager.get_employee(owner)
	var st := AssetManager.screen_state(device_id)
	var st_txt: String = {"on": "[color=#3ecf7a]Angemeldet / in Betrieb[/color]", "locked": "[color=#ffc94a]Sperrbildschirm[/color]", "off": "Ausgeschaltet", "error": "[color=#ff5a5a]Fehler / startet nicht[/color]", "bsod": "[color=#5a8aff]Bluescreen[/color]", "isolated": "[color=#a77aff]Netzwerk-isoliert (Security)[/color]"}.get(st, st)
	_kv("[b]%s[/b] · %s (Baujahr %d)\nNutzer: %s · IP %s · %s Port %d\nBildschirm: %s · Netzwerk: %s · Patches: %s%s" % [
		device_id, a["model"], int(a["year"]), emp.get("name", "-"), a["ip"], a["switch"], int(a["port"]), st_txt,
		"[color=#3ecf7a]online[/color]" if NetworkManager.client_online(device_id) else "[color=#ff5a5a]offline[/color]",
		"aktuell" if a.get("patched", true) else "[color=#ffc94a]ausstehend[/color]",
		"\n[color=#ff5a5a]Virenschutz meldet Schadsoftware![/color]" if a.get("malware", false) else ""])
	if owner != "" and not emp.is_empty():
		var blocker := EmployeeManager.work_blocker(owner)
		if blocker != "" and emp.get("present", false):
			_kv("[color=#ffc94a]%s kann gerade nicht arbeiten: %s[/color]" % [emp.get("first", ""), blocker])


func _info_printer() -> void:
	var a := AssetManager.get_asset(device_id)
	if a.is_empty():
		return
	var queue_ok := ServerManager.is_service_available("PRT01", "Druckwarteschlange")
	_kv("[b]%s[/b] · %s · IP %s\nZustand: %s · Toner: %d %% · Seitenzähler: %d\nDruckserver PRT01: %s" % [
		device_id, a["model"], a["ip"], "[color=#3ecf7a]bereit[/color]" if a["state"] == "ok" else "[color=#ff5a5a]Störung (%s)[/color]" % a.get("issue", ""),
		int(a.get("toner", 0)), int(a.get("pages", 0)), "[color=#3ecf7a]ok[/color]" if queue_ok else "[color=#ff5a5a]nicht erreichbar[/color]"])
	if int(a.get("toner", 100)) < 20 and a["state"] == "ok":
		var hb := UI.hbox()
		var b := UI.button("Toner wechseln (%d im Inventar)" % InventoryManager.count("toner"), func():
			if not InventoryManager.remove_item("toner"):
				_act("Du hast keinen Toner dabei (Hardwarelager).", "")
				return
			AssetManager.set_flag(device_id, "toner", 100)
			ProgressionManager.add_xp(5, "Toner gewechselt")
			_act("", "Toner gewechselt."))
		hb.add_child(b)
		info_box.add_child(hb)


func _info_display() -> void:
	var a := AssetManager.get_asset(device_id)
	_kv("[b]Besprechungsdisplay[/b] · %s\nZustand: %s" % [a.get("model", ""), "[color=#3ecf7a]ok[/color]" if a.get("state", "ok") == "ok" else "[color=#ff5a5a]Störung[/color]"])


func _info_server() -> void:
	var s := ServerManager.get_server(device_id)
	var d: ServerData = ServerManager.defs.get(device_id)
	if s.is_empty() or d == null:
		return
	var hw := []
	for i in s["issues"]:
		if str(i.get("type", "")).begins_with("hw_"):
			hw.append(ServerManager.ISSUE_TEXT.get(i["type"], i["type"]))
	_kv("[b]%s[/b] · %s · %s · IP %s\nStatus: %s · Temperatur: %.1f °C · CPU %d %% · RAM %d %% · Disk %d %%\nFrontpanel: %s" % [
		device_id, d.role, d.os, d.ip, s["power"], s["temp"], int(s["cpu"]), int(s["ram"]), int(ServerManager.disk_pct(device_id)),
		"[color=#ff5a5a]" + ", ".join(hw) + "[/color]" if not hw.is_empty() else "[color=#3ecf7a]keine Hardwarefehler[/color]"])
	var hb := UI.hbox()
	if s["power"] == "off":
		hb.add_child(UI.accent_button("Server einschalten", func(): _act(ServerManager.start_server(device_id), "Server fährt hoch.")))
	elif s["power"] == "on":
		hb.add_child(UI.button("Hart ausschalten", func(): _act(ServerManager.stop_server(device_id), "Server ausgeschaltet.")))
	for part in ["psu", "hdd", "fan"]:
		var pname := InventoryManager.item_name(part)
		var p: String = part
		var b := UI.button("%s tauschen (%d)" % [pname, InventoryManager.count(part)], func():
			if not InventoryManager.has_item(p):
				_act("Du hast kein Ersatzteil '%s' dabei." % pname, "")
				return
			var r := ServerManager.repair_hardware(device_id, p)
			if r == "":
				InventoryManager.remove_item(p)
				if p == "hdd":
					InventoryManager.add_item("defect_hdd")
				else:
					InventoryManager.add_item("defect_parts")
				ProgressionManager.add_xp(25, "Serverhardware repariert")
			_act(r, "%s getauscht. Defektes Teil ist im Inventar - bitte korrekt entsorgen." % pname))
		hb.add_child(b)
	info_box.add_child(hb)


func _info_network() -> void:
	var d := NetworkManager.get_device(device_id)
	if d.is_empty():
		return
	var issue: String = d.get("issue", "")
	_kv("[b]%s[/b] (%s) · IP %s · Firmware %s\nStatus: %s%s" % [d["name"], d["type"], d.get("ip", "-"), d.get("firmware", "-"),
		d["status"], "\nDiagnose-LEDs: [color=#ff5a5a]%s[/color]" % NetworkManager.ISSUE_TEXT.get(issue, issue) if issue != "" else ""])
	var hb := UI.hbox()
	if d["type"] not in ["ap"]:
		hb.add_child(UI.button("Neu starten", func(): _act(NetworkManager.restart_device(device_id), "Gerät startet neu.")))
	for part in ["psu", "sfp_module"]:
		var p: String = part
		hb.add_child(UI.button("%s tauschen (%d)" % [InventoryManager.item_name(part), InventoryManager.count(part)], func():
			if not InventoryManager.has_item(p):
				_act("Ersatzteil fehlt: %s" % InventoryManager.item_name(p), "")
				return
			var r := NetworkManager.physical_repair(device_id, p)
			if r == "":
				InventoryManager.remove_item(p)
				InventoryManager.add_item("defect_parts")
				ProgressionManager.add_xp(25, "Netzwerkhardware repariert")
			_act(r, "Bauteil getauscht.")))
	info_box.add_child(hb)
	if d["type"] == "switch":
		var downs := []
		for k in NetworkManager.down_ports:
			if k.begins_with(device_id + ":"):
				downs.append(k)
		if not downs.is_empty():
			info_box.add_child(UI.label("Deaktivierte Ports: " + ", ".join(downs), 16, UITheme.WARN))


func _build_tickets() -> void:
	UI.clear(tickets_box)
	var list := TicketManager.tickets_for_target(device_id)
	tickets_box.add_child(UI.sep())
	if list.is_empty():
		tickets_box.add_child(UI.label("Keine offenen Tickets für dieses Gerät.", 17, UITheme.TEXT_DIM))
		return
	tickets_box.add_child(UI.label("Offene Tickets für %s" % device_id, 20, UITheme.ACCENT))
	for t in list:
		var p := UI.panel(UITheme.PANEL_2, UITheme.BORDER, 12)
		var v := TicketWorkView.new(t, true)
		v.show_history = false
		v.kb_requested.connect(_show_kb)
		p.add_child(v)
		tickets_box.add_child(p)


func _show_kb(kb_id: String) -> void:
	var a := KB.get_article(kb_id)
	var ui := get_tree().get_first_node_in_group("game_ui")
	if ui and not a.is_empty():
		ui.open_info(a["title"], a["body"])
