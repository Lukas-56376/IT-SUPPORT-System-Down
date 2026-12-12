extends Modal
## Task overview (TAB): objectives, own tickets, alerts and today's stats.

func _init() -> void:
	super("Aufgabenübersicht", Vector2(980, 700))
	refresh_interval = 2.0


func refresh() -> void:
	rebuild()


func build() -> void:
	var v := UI.vbox(8)
	v.add_child(UI.label("Ziele", 20, UITheme.ACCENT))
	for o in GameManager.objectives:
		v.add_child(UI.rich("%s %s" % ["[color=#3ecf7a]✔[/color]" if o["done"] else "☐", o["text"]], 17))
	v.add_child(UI.sep())
	v.add_child(UI.label("Meine Tickets", 20, UITheme.ACCENT))
	var mine := TicketManager.get_player_tickets()
	mine.sort_custom(func(a, b): return a.sla_remaining() < b.sla_remaining())
	if mine.is_empty():
		v.add_child(UI.label("Keine Tickets zugewiesen. Übernimm Tickets in TicketDesk (%s)." % SettingsManager.key_name("tickets"), 16, UITheme.TEXT_DIM))
	for t in mine:
		var r := UI.hbox()
		r.add_child(UI.badge(t.priority, UITheme.PRIORITY_COLORS[t.priority], 13))
		var where := " · Gerät: %s" % t.target_id() if t.target_id() != "" else ""
		var l := UI.label("%s  %s%s" % [t.number, t.title, where], 17)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		r.add_child(l)
		var step := "Diagnose"
		if not t.diagnostics_done.is_empty():
			step = "Ursache"
		if t.cause != "":
			step = "Lösung"
		if t.fixed:
			step = "Abschließen"
		r.add_child(UI.label(step, 15, UITheme.PURPLE))
		r.add_child(UI.label("SLA VERLETZT" if t.sla_breached else "%d Min" % int(t.sla_remaining()), 16, UITheme.ERROR if t.sla_breached else UITheme.TEXT_DIM))
		v.add_child(r)
	var unassigned := TicketManager.query("Nicht zugewiesen", "Alle", "", "Priorität")
	v.add_child(UI.label("Nicht zugewiesene Tickets: %d" % unassigned.size(), 17, UITheme.WARN if unassigned.size() > 3 else UITheme.TEXT_DIM))
	v.add_child(UI.sep())
	v.add_child(UI.label("Lage", 20, UITheme.ACCENT))
	var warn := []
	for id in ServerManager.order:
		var h := ServerManager.health(id)
		if h != "ok":
			warn.append("Server %s: %s" % [id, h])
	for id in NetworkManager.devices:
		var dv: Dictionary = NetworkManager.devices[id]
		if dv["status"] != "up":
			warn.append("Netzwerk %s: %s" % [dv["name"], dv["status"]])
	for j in BackupManager.failed_jobs():
		warn.append("Backup %s fehlgeschlagen" % j)
	if not SecurityManager.open_incidents().is_empty():
		warn.append("%d offene Security-Incidents" % SecurityManager.open_incidents().size())
	if MailManager.pending_reports().size() > 0:
		warn.append("%d gemeldete Mails warten auf Prüfung (Mail Client)" % MailManager.pending_reports().size())
	if warn.is_empty():
		v.add_child(UI.label("Alle Systeme laufen normal.", 16, UITheme.OK))
	for w in warn:
		v.add_child(UI.label("⚠ " + w, 16, UITheme.WARN))
	v.add_child(UI.sep())
	var d := GameManager.daily
	v.add_child(UI.label("Heute: %d gelöst · %d erstellt · %d SLA-Verletzungen · Zufriedenheit Ø %d %%" % [
		d.get("tickets_resolved", 0), d.get("tickets_created", 0), d.get("sla_breaches", 0), int(EmployeeManager.average_satisfaction())], 16, UITheme.TEXT_DIM))
	body.add_child(UI.scroll(v))
