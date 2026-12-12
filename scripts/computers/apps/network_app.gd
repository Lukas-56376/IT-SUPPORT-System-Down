extends OSApp
## Network Monitor: live topology diagram, device details & actions,
## switch ports, DHCP management and a ping tool.

var topo: Control
var detail: VBoxContainer
var selected := "SW-CORE"
var msg := ""
var ping_out: RichTextLabel


func build() -> void:
	var hs := HSplitContainer.new()
	hs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(hs)
	var left := UI.vbox(6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.custom_minimum_size.x = 720
	hs.add_child(left)
	var sum := UI.label("", 16)
	sum.name = "Summary"
	left.add_child(sum)
	topo = TopologyView.new()
	topo.app = self
	topo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	topo.custom_minimum_size = Vector2(700, 480)
	left.add_child(topo)
	var ph := UI.hbox()
	var pe := UI.line_edit("Ping: Hostname, Server oder IP (z. B. FS01, PC-ACC-01, 8.8.8.8)")
	ph.add_child(pe)
	ph.add_child(UI.button("Ping", func(): _ping(pe.text)))
	pe.text_submitted.connect(_ping)
	left.add_child(ph)
	ping_out = UI.rich("", 16)
	left.add_child(ping_out)
	detail = UI.vbox(8)
	detail.custom_minimum_size.x = 520
	hs.add_child(UI.scroll(detail))
	NetworkManager.network_changed.connect(_on_changed)
	_show()
	refresh()


func _on_changed() -> void:
	if is_inside_tree():
		topo.queue_redraw()


func refresh() -> void:
	var st := NetworkManager.status_summary()
	var sum: Label = find_child("Summary", true, false)
	if sum:
		sum.text = "Geräte: %d · gestört: %d · Internet: %s · DNS: %s · DHCP: %s" % [st["devices"], st["down"], "OK" if st["internet"] else "AUSFALL", "OK" if st["dns"] else "AUSFALL", "OK" if st["dhcp"] else "STÖRUNG"]
		sum.add_theme_color_override("font_color", UITheme.OK if st["down"] == 0 and st["internet"] and st["dhcp"] else UITheme.WARN)
	topo.queue_redraw()


func select(id: String) -> void:
	selected = id
	msg = ""
	_show()
	topo.queue_redraw()


func _act(err: String, ok: String) -> void:
	msg = result_bb(err, ok)
	_show()


func _ping(target: String) -> void:
	if target.strip_edges() == "":
		return
	var r := NetworkManager.ping(target)
	if r["ok"]:
		ping_out.text = "[color=#3ecf7a]Antwort von %s: Zeit=%dms TTL=64 (4/4 Pakete)[/color]" % [r["ip"], int(r["ms"])]
	else:
		ping_out.text = "[color=#ff5a5a]%s[/color]" % r["reason"]


func _show() -> void:
	UI.clear(detail)
	var d := NetworkManager.get_device(selected)
	if d.is_empty():
		return
	detail.add_child(UI.label(d["name"], 24))
	var col := "3ecf7a" if d["status"] == "up" else ("ffc94a" if d["status"] in ["degraded", "rebooting"] else "ff5a5a")
	var issue: String = d.get("issue", "")
	detail.add_child(UI.rich("ID: %s · Typ: %s · IP: %s\nStatus: [color=#%s]%s[/color] · CPU: %d %% · Firmware: %s · Uptime: %d h%s" % [
		selected, d["type"], d["ip"], col, d["status"], int(d["cpu"]), d["firmware"], int(d["uptime"]) / 60,
		"\nFehler: [color=#ff5a5a]%s[/color]" % NetworkManager.ISSUE_TEXT.get(issue, issue) if issue != "" else ""], 17))
	if msg != "":
		detail.add_child(UI.rich(msg, 16))
	var id := selected
	if d["type"] in ["router", "firewall", "switch", "ap"]:
		var hb := HFlowContainer.new()
		hb.add_theme_constant_override("h_separation", 6)
		hb.add_child(UI.button("Neustart", func(): _act(NetworkManager.restart_device(id), "Gerät startet neu.")))
		hb.add_child(UI.button("Konfiguration aus Backup", func(): _act(NetworkManager.restore_config(id), "Konfiguration wiederhergestellt.")))
		hb.add_child(UI.button("Firmware-Update", func(): _act(NetworkManager.update_firmware(id), "Firmware wird aktualisiert (Neustart).")))
		detail.add_child(hb)
		if issue in ["power", "sfp"]:
			detail.add_child(UI.wrap_label("Hardwaredefekt: Das Bauteil muss vor Ort im Netzwerkraum getauscht werden.", 16, UITheme.WARN))
	if d["type"] == "internet":
		if NetworkManager.isp_outage:
			detail.add_child(UI.button("Störung beim Provider melden (Hotline)", func():
				GameManager.notify("Provider-Hotline: Störung bekannt, Techniker ist unterwegs. Behebung in Kürze.", "info")
				get_tree().create_timer(6.0).timeout.connect(func():
					if NetworkManager.isp_outage:
						NetworkManager.resolve_isp()
						GameManager.notify("Der Provider hat die Störung behoben - Internet wieder verfügbar.", "success"))
				_act("", "Störung gemeldet.")))
	if d["type"] == "switch" and selected != "SW-CORE":
		detail.add_child(UI.label("Ports", 19, UITheme.ACCENT))
		for host in NetworkManager.clients_on(selected):
			var a := AssetManager.get_asset(host)
			var port := int(a["port"])
			if port <= 0:
				continue
			var down := NetworkManager.port_down(selected, port)
			var r := UI.hbox()
			r.add_child(UI.label("Port %2d  %-12s %s" % [port, host, a["ip"]], 16, UITheme.ERROR if down else UITheme.TEXT, true))
			r.add_child(UI.spacer())
			var sw := selected
			r.add_child(UI.button("Aktivieren" if down else "Deaktivieren", func():
				NetworkManager.set_port(sw, port, down)
				_act("", "Port %d %s." % [port, "aktiviert" if down else "deaktiviert"])))
			detail.add_child(r)
	if selected == "SW-CORE" or d["type"] == "servers":
		_dhcp_section()


func _dhcp_section() -> void:
	var dh: Dictionary = NetworkManager.dhcp
	detail.add_child(UI.label("DHCP-Server (DC01)", 19, UITheme.ACCENT))
	var pct := float(dh["leases"]) / float(dh["pool"]) * 100.0
	detail.add_child(UI.label("Bereich %s · Leases %d / %d (%d %%) · Leasedauer %d h" % [dh["scope"], int(dh["leases"]), int(dh["pool"]), int(pct), int(dh["lease_hours"])], 16, UI.load_color(pct)))
	var b := UI.bar(pct, 100, UI.load_color(pct), 10)
	detail.add_child(b)
	var hb := HFlowContainer.new()
	hb.add_theme_constant_override("h_separation", 6)
	hb.add_child(UI.button("Abgelaufene Leases bereinigen", func():
		var r := NetworkManager.cleanup_leases()
		_act("", r)))
	hb.add_child(UI.button("Pool erweitern", func(): _act(NetworkManager.expand_dhcp_pool(), "DHCP-Pool erweitert.")))
	hb.add_child(UI.button("Leasedauer 4 h", func():
		NetworkManager.set_lease_time(4)
		_act("", "Leasedauer auf 4 Stunden gesetzt.")))
	hb.add_child(UI.button("Leasedauer 8 h", func():
		NetworkManager.set_lease_time(8)
		_act("", "Leasedauer auf 8 Stunden gesetzt.")))
	detail.add_child(hb)


class TopologyView extends Control:
	var app
	var _rects := {}

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("0e1118"))
		var font := get_theme_default_font()
		_rects.clear()
		var devs: Dictionary = NetworkManager.devices
		for id in devs:
			var d: Dictionary = devs[id]
			if d["parent"] != "" and devs.has(d["parent"]):
				var a := _pos(d)
				var b := _pos(devs[d["parent"]])
				var ok: bool = d["status"] == "up" and devs[d["parent"]]["status"] == "up"
				var c := Color("3ecf7a") if ok else Color("ff5a5a")
				draw_line(a, b, Color(c, 0.75), 3.0)
				if ok:
					var t := fmod(Time.get_ticks_msec() / 1200.0 + id.length() * 0.13, 1.0)
					draw_circle(b.lerp(a, t), 3.0, Color("9fe8ff"))
		for id in devs:
			var d: Dictionary = devs[id]
			var p := _pos(d)
			var col := Color("3ecf7a")
			match d["status"]:
				"degraded", "rebooting": col = Color("ffc94a")
				"down": col = Color("ff5a5a")
			var r := Rect2(p - Vector2(78, 24), Vector2(156, 48))
			_rects[id] = r
			var bg := Color("232a3d") if id != app.selected else Color("2c3f66")
			draw_rect(r, bg)
			draw_rect(r, col, false, 2.0)
			draw_string(font, r.position + Vector2(8, 20), id, HORIZONTAL_ALIGNMENT_LEFT, 140, 17, Color("e6e9ef"))
			draw_string(font, r.position + Vector2(8, 40), "%s · %s" % [d["type"], d["status"]], HORIZONTAL_ALIGNMENT_LEFT, 140, 14, col)

	func _process(_d: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	func _pos(d: Dictionary) -> Vector2:
		return Vector2(float(d["pos"][0]) * size.x, float(d["pos"][1]) * size.y)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			for id in _rects:
				if _rects[id].has_point(e.position):
					app.select(id)
					AudioManager.play("click", -12.0)
					return
