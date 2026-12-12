extends OSApp
## Server Manager: status of all servers, metrics, services, processes,
## logs and administrative actions.

var list_box: VBoxContainer
var detail: VBoxContainer
var selected := "DC01"
var msg := ""
var _metric_bars := {}


func build() -> void:
	var top := UI.hbox()
	var cool := UI.label("", 16)
	cool.name = "Env"
	top.add_child(cool)
	add_child(top)
	var parts := split(360)
	add_child(parts[0])
	list_box = UI.vbox(4)
	parts[1].add_child(UI.scroll(list_box))
	detail = UI.vbox(8)
	parts[2].add_child(UI.scroll(detail))
	_fill_list()
	_show()


func open_with(arg: Variant) -> void:
	if arg is String and ServerManager.servers.has(arg):
		selected = arg
		_fill_list()
		_show()


func refresh() -> void:
	_fill_list()
	_update_metrics()
	var env: Label = find_child("Env", true, false)
	if env:
		env.text = "Serverraum: Klima %s · Strom %s · Monitoring %s · Verfügbarkeit heute %.1f %%" % [
			"OK" if ServerManager.cooling_ok else "AUSGEFALLEN", "Netz" if ServerManager.has_power else "AUSFALL",
			"aktiv" if ServerManager.monitoring_active() else "AUS", ServerManager.daily_availability()]
		env.add_theme_color_override("font_color", UITheme.TEXT_DIM if ServerManager.cooling_ok and ServerManager.has_power else UITheme.ERROR)


func _health_color(h: String) -> Color:
	match h:
		"ok": return UITheme.OK
		"warning": return UITheme.WARN
		"critical": return UITheme.ERROR
	return UITheme.TEXT_DIM


func _fill_list() -> void:
	UI.clear(list_box)
	for id in ServerManager.order:
		var d: ServerData = ServerManager.defs[id]
		var h := ServerManager.health(id)
		var s := ServerManager.get_server(id)
		var b := UI.button("● %s  ·  %s  [%s]" % [id, d.role, s["power"] if s["power"] != "on" else h])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_color_override("font_color", _health_color(h))
		if id == selected:
			b.add_theme_stylebox_override("normal", UITheme.box(UITheme.PANEL_3, UITheme.ACCENT, 1, 4, 8, 4))
		var sid: String = id
		b.pressed.connect(func():
			selected = sid
			msg = ""
			_fill_list()
			_show())
		list_box.add_child(b)


func _act(err: String, ok: String) -> void:
	msg = result_bb(err, ok)
	_show()


func _show() -> void:
	UI.clear(detail)
	_metric_bars.clear()
	var s := ServerManager.get_server(selected)
	var d: ServerData = ServerManager.defs.get(selected)
	if s.is_empty() or d == null:
		return
	detail.add_child(UI.label("%s - %s" % [selected, d.display_name], 24))
	detail.add_child(UI.wrap_label("%s · %s · %s · %d Kerne · %d GB RAM · %d GB Disk · abhängig von: %s" % [d.role, d.os, d.ip, d.cpu_cores, d.ram_gb, int(s["disk_gb"]), ", ".join(d.depends_on) if d.depends_on.size() > 0 else "-"], 15, UITheme.TEXT_DIM))
	detail.add_child(UI.wrap_label(d.description, 15, UITheme.TEXT_DIM))
	if msg != "":
		detail.add_child(UI.rich(msg, 16))
	var ab := UI.hbox()
	var sid := selected
	if s["power"] == "off":
		ab.add_child(UI.accent_button("Starten", func(): _act(ServerManager.start_server(sid), "Server wird gestartet.")))
	elif s["power"] == "on":
		ab.add_child(UI.button("Neustarten", func(): _act(ServerManager.restart_server(sid), "Neustart eingeleitet.")))
		ab.add_child(UI.button("Herunterfahren", func(): _act(ServerManager.stop_server(sid), "Server heruntergefahren.")))
		ab.add_child(UI.button("Datenträger bereinigen", func(): _act(ServerManager.cleanup_disk(sid), "Bereinigung abgeschlossen.")))
		var cost := 150
		ab.add_child(UI.button("Disk +200 GB (%d €)" % cost, func():
			if not ProgressionManager.spend_money(cost, "Speichererweiterung %s" % sid):
				_act("Nicht genug Budget.", "")
				return
			ServerManager.extend_disk(sid, 200.0)
			_act("", "Volume um 200 GB erweitert.")))
	else:
		ab.add_child(UI.label("Server fährt hoch …", 16, UITheme.WARN))
	detail.add_child(ab)
	if s["pending_reboot"]:
		detail.add_child(UI.label("⚠ Neustart ausstehend (Updates installiert)", 16, UITheme.WARN))
	# metrics
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	for m in ["CPU", "RAM", "Disk", "Temp"]:
		grid.add_child(UI.label(m, 16, UITheme.TEXT_DIM))
		var bar := UI.bar(0, 100, UITheme.OK, 14)
		bar.custom_minimum_size.x = 420
		grid.add_child(bar)
		var l := UI.label("", 16)
		grid.add_child(l)
		_metric_bars[m] = [bar, l]
	detail.add_child(grid)
	_update_metrics()
	# issues
	if not s["issues"].is_empty():
		var it := []
		for i in s["issues"]:
			if not str(i.get("type", "")).begins_with("hw_") and i.get("type", "") != "suspicious":
				it.append(ServerManager.ISSUE_TEXT.get(i["type"], i["type"]))
		if not it.is_empty():
			detail.add_child(UI.label("Monitoring-Hinweise: " + ", ".join(it), 16, UITheme.WARN))
	# services
	detail.add_child(UI.label("Dienste", 19, UITheme.ACCENT))
	for svc in s["services"]:
		var r := UI.hbox()
		var st: String = s["services"][svc]
		r.add_child(UI.label("●", 16, UITheme.OK if st == "running" else UITheme.ERROR))
		var l := UI.label("%s - %s" % [svc, {"running": "läuft", "stopped": "beendet", "crashed": "abgestürzt"}.get(st, st)], 17)
		l.custom_minimum_size.x = 340
		r.add_child(l)
		var sv: String = svc
		r.add_child(UI.button("Starten", func(): _act(ServerManager.set_service(sid, sv, "start"), "Dienst %s gestartet." % sv)))
		r.add_child(UI.button("Neustart", func(): _act(ServerManager.set_service(sid, sv, "restart"), "Dienst %s neu gestartet." % sv)))
		r.add_child(UI.button("Stoppen", func(): _act(ServerManager.set_service(sid, sv, "stop"), "Dienst %s beendet." % sv)))
		detail.add_child(r)
	# processes
	detail.add_child(UI.label("Prozesse", 19, UITheme.ACCENT))
	var procs: Array = s["processes"].duplicate()
	procs.sort_custom(func(a, b): return a["cpu"] > b["cpu"])
	for p in procs:
		var r2 := UI.hbox()
		var l2 := UI.label("PID %5d  %-22s CPU %5.1f %%  RAM %5.1f %%" % [int(p["pid"]), p["name"], p["cpu"], p["ram"]], 16, UITheme.TEXT, true)
		l2.custom_minimum_size.x = 560
		r2.add_child(l2)
		var pid := int(p["pid"])
		r2.add_child(UI.button("Beenden", func(): _act(ServerManager.kill_process(sid, pid), "Prozess %d beendet." % pid)))
		detail.add_child(r2)
	# logs
	detail.add_child(UI.label("Ereignisprotokoll", 19, UITheme.ACCENT))
	var lp := UI.panel(Color("0e1118"), UITheme.BORDER, 8)
	var lv := UI.vbox(1)
	var logs: Array = s["logs"]
	for i in range(logs.size() - 1, maxi(-1, logs.size() - 25), -1):
		var e: Dictionary = logs[i]
		var col := UITheme.TEXT_DIM
		match e["level"]:
			"WARN": col = UITheme.WARN
			"ERROR", "CRIT": col = UITheme.ERROR
		lv.add_child(UI.label("%s [%s] %s" % [TimeManager.format_abs(int(e["t"])), e["level"], e["msg"]], 17, col, true))
	lp.add_child(lv)
	detail.add_child(lp)


func _update_metrics() -> void:
	var s := ServerManager.get_server(selected)
	if s.is_empty() or _metric_bars.is_empty():
		return
	var vals := {"CPU": [s["cpu"], "%d %%" % int(s["cpu"])], "RAM": [s["ram"], "%d %%" % int(s["ram"])],
		"Disk": [ServerManager.disk_pct(selected), "%d %% (%.0f / %.0f GB)" % [int(ServerManager.disk_pct(selected)), s["disk_used"], s["disk_gb"]]],
		"Temp": [clampf((s["temp"] - 15.0) * 2.5, 0, 100), "%.1f °C" % s["temp"]]}
	for k in vals:
		var bar: ProgressBar = _metric_bars[k][0]
		bar.value = vals[k][0]
		bar.add_theme_stylebox_override("fill", UITheme.box(UI.load_color(vals[k][0]), UI.load_color(vals[k][0]), 0, 3))
		_metric_bars[k][1].text = vals[k][1]
