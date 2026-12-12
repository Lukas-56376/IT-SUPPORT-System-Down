class_name TicketWorkView
extends VBoxContainer
## Full ticket workspace used by TicketDesk (remote) and the on-site service
## panel (onsite = true): details, lifecycle actions, diagnostics, cause,
## solutions, resolution, comments and history.

signal kb_requested(kb_id: String)

var ticket: Ticket
var onsite := false
var message := ""
var message_color := UITheme.TEXT
var _cause_opt: OptionButton
var _resolution: LineEdit
var _comment: LineEdit
var show_history := true


func _init(t: Ticket, p_onsite := false) -> void:
	ticket = t
	onsite = p_onsite
	add_theme_constant_override("separation", 8)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	TicketManager.ticket_updated.connect(_on_updated)
	build()


func _on_updated(t: Ticket) -> void:
	if t == ticket and is_inside_tree():
		build.call_deferred()


func _msg(text: String, ok: bool) -> void:
	message = text
	message_color = UITheme.OK if ok else UITheme.ERROR
	build()


func build() -> void:
	UI.clear(self)
	var t := ticket
	if t == null:
		return
	# header
	var hb := UI.hbox(10)
	hb.add_child(UI.label(t.number, 20, UITheme.TEXT_DIM, true))
	var title := UI.wrap_label(t.title, 22)
	hb.add_child(title)
	hb.add_child(UI.badge(t.priority, UITheme.PRIORITY_COLORS.get(t.priority, UITheme.ACCENT)))
	hb.add_child(UI.badge(t.status, UITheme.STATUS_COLORS.get(t.status, UITheme.ACCENT)))
	add_child(hb)
	var emp := EmployeeManager.get_employee(t.reporter)
	var info := "Melder: %s (%s, %s) · Quelle: %s · Erstellt: %s · Kategorie: %s" % [
		emp.get("name", t.reporter), emp.get("position", ""), EmployeeManager.department_name(t.department),
		t.source, TimeManager.format_abs(t.created_min), t.category]
	if t.target_id() != "":
		info += " · Gerät: %s" % t.target_id()
	add_child(UI.wrap_label(info, 15, UITheme.TEXT_DIM))
	if t.is_open():
		var rem := t.sla_remaining()
		var sla_col := UITheme.OK
		if t.sla_breached:
			sla_col = UITheme.ERROR
		elif rem < 30:
			sla_col = UITheme.WARN
		var sla_txt := "SLA VERLETZT" if t.sla_breached else "SLA: noch %d Min (Arbeitszeit)" % int(rem)
		if t.status == "WAITING":
			sla_txt += " - pausiert"
		var who := "nicht zugewiesen"
		if t.assignee == "player":
			who = "dir"
		elif t.assignee != "":
			who = EmployeeManager.get_employee(t.assignee).get("name", t.assignee)
		var row := UI.hbox(14)
		row.add_child(UI.label(sla_txt, 16, sla_col))
		row.add_child(UI.label("Bearbeiter: " + who, 16, UITheme.TEXT_DIM))
		add_child(row)
	var desc := UI.panel(UITheme.PANEL_2, UITheme.BORDER, 10)
	desc.add_child(UI.wrap_label(t.description, 17))
	add_child(desc)
	if message != "":
		var mp := UI.panel(message_color.darkened(0.7), message_color, 8)
		mp.add_child(UI.wrap_label(message, 17, message_color.lightened(0.3)))
		add_child(mp)
	if t.template_id == "security_escalation":
		add_child(UI.wrap_label("Dieser Vorfall wird vom Security-Team bearbeitet.", 16, UITheme.TEXT_DIM))
		_add_history()
		return
	_add_actions()
	if t.is_open() and t.assignee == "player":
		_add_diagnostics()
		_add_cause()
		_add_solutions()
		_add_resolve()
	elif t.is_open() and t.assignee == "":
		add_child(UI.wrap_label("Übernimm das Ticket, um mit Diagnose und Lösung zu beginnen.", 16, UITheme.TEXT_DIM))
	if t.resolution != "" and not t.is_open():
		add_child(UI.wrap_label("Lösung: %s (Qualität %d%%)" % [t.resolution, t.quality], 16, UITheme.OK))
	if show_history:
		_add_history()


func _add_actions() -> void:
	var t := ticket
	var hb := UI.hbox(8)
	if t.is_open():
		if t.assignee != "player":
			hb.add_child(UI.accent_button("Übernehmen", func():
				var err := TicketManager.assign(t, "player")
				if err != "":
					_msg(err, false)))
		if t.assignee == "player" or t.assignee == "":
			var prio := UI.option(Ticket.PRIORITIES, t.priority_index())
			prio.tooltip_text = "Priorität ändern"
			prio.item_selected.connect(func(i): TicketManager.set_priority(t, Ticket.PRIORITIES[i]))
			hb.add_child(UI.label("Priorität:", 16, UITheme.TEXT_DIM))
			hb.add_child(prio)
		if t.assignee == "player":
			if t.status == "WAITING":
				hb.add_child(UI.button("Fortsetzen", func(): TicketManager.set_waiting(t, false)))
			else:
				hb.add_child(UI.button("Warten auf Nutzer", func(): TicketManager.set_waiting(t, true)))
		if t.assignee == "player" or t.assignee == "":
			hb.add_child(UI.button("An Kollegen eskalieren", func():
				var err2 := TicketManager.escalate(t)
				if err2 != "":
					_msg(err2, false)))
	elif t.status == "RESOLVED":
		hb.add_child(UI.button("Ticket schließen", func(): TicketManager.close(t)))
	var kb: String = t.tpl.get("kb", "")
	if kb != "":
		hb.add_child(UI.button("📖 KB-Artikel", func(): kb_requested.emit(kb)))
	add_child(hb)


func _mode_tag(mode: String) -> String:
	match mode:
		"remote": return "Fern"
		"onsite": return "Vor Ort"
		"interview": return "Befragung"
		"system": return "System"
	return mode


func _add_diagnostics() -> void:
	var t := ticket
	add_child(UI.sep())
	add_child(UI.label("1. Diagnose", 19, UITheme.ACCENT))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	for d in t.tpl.get("diagnostics", []):
		var done: bool = d["id"] in t.diagnostics_done
		var lbl: String = "%s%s [%s]" % ["✔ " if done else "", t.fill(d["label"]), _mode_tag(d["mode"])]
		var b := UI.button(lbl)
		var err := TicketManager.can_diagnose(t, d, onsite)
		if d["mode"] == "interview" and not onsite and err == "":
			b.text = "%s%s [Anruf]" % ["✔ " if done else "", t.fill(d["label"])]
		if err != "":
			b.disabled = true
			b.tooltip_text = err
		var did: String = d["id"]
		b.pressed.connect(func():
			AudioManager.play("keyboard", -8.0)
			TicketManager.run_diagnostic(t, did))
		flow.add_child(b)
	add_child(flow)
	if not t.diag_log.is_empty():
		var p := UI.panel(Color("0e1118"), UITheme.BORDER, 8)
		var v := UI.vbox(4)
		for line in t.diag_log:
			v.add_child(UI.wrap_label(line, 16, Color("b8f5c8")))
		p.add_child(v)
		add_child(p)
	else:
		add_child(UI.wrap_label("Noch keine Diagnose durchgeführt. Sammle Hinweise, bevor du eine Ursache festlegst.", 15, UITheme.TEXT_DIM))


func _add_cause() -> void:
	var t := ticket
	add_child(UI.label("2. Ursache", 19, UITheme.ACCENT))
	var labels := ["- Ursache wählen -"]
	var sel := 0
	var causes: Array = t.tpl.get("causes", [])
	for i in causes.size():
		labels.append(t.fill(causes[i]["label"]))
		if causes[i]["id"] == t.cause:
			sel = i + 1
	_cause_opt = UI.option(labels, sel)
	_cause_opt.item_selected.connect(func(i):
		if i > 0:
			TicketManager.set_cause(t, causes[i - 1]["id"]))
	if t.diagnostics_done.is_empty():
		_cause_opt.disabled = true
		_cause_opt.tooltip_text = "Zuerst diagnostizieren"
	add_child(_cause_opt)


func _add_solutions() -> void:
	var t := ticket
	add_child(UI.label("3. Lösung", 19, UITheme.ACCENT))
	for s in t.tpl.get("solutions", []):
		var row := UI.hbox(8)
		var applied: bool = s["id"] in t.solutions_applied
		var txt: String = t.fill(s["label"])
		if s.get("item", "") != "":
			txt += " (benötigt: %s, im Inventar: %d)" % [InventoryManager.item_name(s["item"]), InventoryManager.count(s["item"])]
		var l := UI.wrap_label(("✔ " if applied and t.fixed else "") + txt, 16)
		row.add_child(UI.badge(_mode_tag(s["mode"]), UITheme.PURPLE if s["mode"] == "system" else (UITheme.WARN if s["mode"] == "onsite" else UITheme.ACCENT), 13))
		row.add_child(l)
		var sid: String = s["id"]
		if s["mode"] == "system":
			var hint: String = _system_hint(s)
			l.tooltip_text = hint
			var b := UI.button("Prüfen", func():
				var r: Array = TicketManager.verify_solution(t, sid)
				_msg(r[1], r[0]))
			b.tooltip_text = hint
			row.add_child(b)
		else:
			var b2 := UI.button("Durchführen")
			var err := TicketManager.can_apply(t, s, onsite)
			if err != "":
				b2.disabled = true
				b2.tooltip_text = err
			b2.pressed.connect(func():
				AudioManager.play("keyboard", -8.0)
				var r2: Array = TicketManager.apply_solution(t, sid)
				_msg(r2[1], r2[0]))
			row.add_child(b2)
			if err != "" and s["mode"] == "onsite" and not onsite:
				l.text += "  → vor Ort"
		add_child(row)
	if not onsite:
		add_child(UI.wrap_label("Systemlösungen führst du im passenden Programm aus (z. B. Active Directory, Server Manager) und bestätigst sie mit 'Prüfen'. Vor-Ort-Lösungen erledigst du am Gerät im Büro.", 14, UITheme.TEXT_DIM))


func _system_hint(s: Dictionary) -> String:
	var check: Dictionary = s.get("check", {})
	var ct: String = check.get("type", "")
	if ct.begins_with("ad_"):
		return "Im Programm 'Active Directory' durchführen"
	if ct in ["service_running", "server_online", "server_disk_ok", "server_cpu_ok"]:
		return "Im 'Server Manager' durchführen"
	if ct in ["dhcp_ok", "network_device_up", "internet_ok"]:
		return "Im 'Network Monitor' durchführen"
	if ct in ["file_restored", "backup_ok"]:
		return "Im 'Backup Manager' durchführen"
	if ct == "cooling_ok":
		return "Klimaanlage im Serverraum prüfen"
	return "Im passenden Programm durchführen"


func _add_resolve() -> void:
	var t := ticket
	add_child(UI.label("4. Abschluss", 19, UITheme.ACCENT))
	var hb := UI.hbox(8)
	_resolution = UI.line_edit("Lösungsbeschreibung für den Nutzer (optional)")
	hb.add_child(_resolution)
	hb.add_child(UI.accent_button("Ticket lösen", func():
		var r: Array = TicketManager.resolve(t, _resolution.text)
		_msg(r[1], r[0]), UITheme.OK.darkened(0.35)))
	add_child(hb)


func _add_history() -> void:
	var t := ticket
	add_child(UI.sep())
	var hb := UI.hbox(8)
	_comment = UI.line_edit("Kommentar hinzufügen …")
	hb.add_child(_comment)
	hb.add_child(UI.button("Kommentieren", func():
		TicketManager.add_comment(t, _comment.text)))
	add_child(hb)
	add_child(UI.label("Verlauf", 17, UITheme.TEXT_DIM))
	var v := UI.vbox(2)
	for i in range(t.history.size() - 1, -1, -1):
		var h: Dictionary = t.history[i]
		v.add_child(UI.wrap_label("%s  %s" % [TimeManager.format_abs(int(h["t"])), h["text"]], 14, UITheme.TEXT_DIM))
	add_child(v)
