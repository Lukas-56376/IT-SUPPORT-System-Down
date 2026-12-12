extends OSApp
## Security Center: overview, alerts, incident response workflow,
## endpoints (EDR), firewall, connections, log analysis and patches.

var tabs: TabContainer
var msg := ""
var selected_incident := 0
var log_source := "ALLE"
var log_level := "ALLE"
var log_text := ""
var _dirty := true
var _built_tabs := {}


func build() -> void:
	var top := UI.hbox()
	var score := UI.label("", 20)
	score.name = "Score"
	top.add_child(score)
	top.add_child(UI.spacer())
	var m := UI.rich("", 16)
	m.name = "Msg"
	m.custom_minimum_size.x = 700
	top.add_child(m)
	add_child(top)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(tabs)
	for t in ["Übersicht", "Alerts", "Incidents", "Endpoints", "Firewall", "Verbindungen", "Logs", "Patches"]:
		var holder := UI.vbox(6)
		holder.name = t
		tabs.add_child(holder)
		_built_tabs[t] = holder
	tabs.tab_changed.connect(func(_i): _render())
	for sig in [SecurityManager.alerts_changed, SecurityManager.incidents_changed, SecurityManager.firewall_changed,
			SecurityManager.patches_changed, SecurityManager.endpoints_changed]:
		sig.connect(_mark)
	_render()


func open_with(arg: Variant) -> void:
	if arg is int:
		selected_incident = arg
		tabs.current_tab = 2
		_render()


func _mark() -> void:
	_dirty = true


func refresh() -> void:
	var s: Label = find_child("Score", true, false)
	if s:
		var sc := SecurityManager.security_score()
		s.text = "Security Score: %d / 100" % sc
		s.add_theme_color_override("font_color", UITheme.OK if sc >= 75 else (UITheme.WARN if sc >= 50 else UITheme.ERROR))
	var cur := tabs.get_current_tab_control()
	if _dirty or (cur and cur.name in ["Übersicht", "Endpoints"]):
		_render()


func _set_msg(err: String, ok: String) -> void:
	msg = result_bb(err, ok)
	var m: RichTextLabel = find_child("Msg", true, false)
	if m:
		m.text = msg
	_render()


func _render() -> void:
	_dirty = false
	var cur := tabs.get_current_tab_control()
	if cur == null:
		return
	var holder: VBoxContainer = cur
	UI.clear(holder)
	var content := UI.vbox(8)
	match String(cur.name):
		"Übersicht": _overview(content)
		"Alerts": _alerts(content)
		"Incidents": _incidents(content)
		"Endpoints": _endpoints(content)
		"Firewall": _firewall(content)
		"Verbindungen": _connections(content)
		"Logs": _logs(content)
		"Patches": _patches(content)
	if String(cur.name) == "Logs":
		holder.add_child(content)
		content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		holder.add_child(UI.scroll(content))


# ------------------------------------------------------------------
func _overview(v: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	var cards := [
		["Offene Alerts", SecurityManager.open_alerts().size(), UITheme.WARN],
		["Offene Incidents", SecurityManager.open_incidents().size(), UITheme.ERROR],
		["Infizierte Systeme", AssetManager.infected_hosts().size(), UITheme.ERROR],
		["Riskante FW-Regeln", SecurityManager.risky_rules().size(), UITheme.WARN],
		["Kritische Patches offen", SecurityManager.unpatched_critical(), UITheme.WARN],
		["AD-Befunde", DirectoryManager.get_findings().size(), UITheme.WARN],
		["Konten ohne MFA", DirectoryManager.users.values().filter(func(u): return not u["mfa"] and u["enabled"] and not u.get("service", false)).size(), UITheme.WARN],
		["Phishing heute erkannt", GameManager.daily.get("phishing_caught", 0), UITheme.OK],
	]
	for c in cards:
		var p := UI.panel(UITheme.PANEL_2, c[2] if int(c[1]) > 0 and c[2] != UITheme.OK else UITheme.BORDER, 14)
		p.custom_minimum_size = Vector2(250, 96)
		var cv := UI.vbox(2)
		cv.add_child(UI.label(str(c[1]), 34, c[2] if int(c[1]) > 0 else UITheme.OK))
		cv.add_child(UI.label(c[0], 16, UITheme.TEXT_DIM))
		p.add_child(cv)
		grid.add_child(p)
	v.add_child(grid)
	v.add_child(UI.label("Empfehlungen", 20, UITheme.ACCENT))
	var recs := []
	if not SecurityManager.open_incidents().is_empty():
		recs.append("Bearbeite die offenen Incidents (Reiter Incidents) - Phase für Phase.")
	if SecurityManager.risky_rules().size() > 0:
		recs.append("Firewall-Audit durchführen und riskante Regeln (RDP/SMB aus dem Internet) deaktivieren.")
	if SecurityManager.unpatched_critical() > 0:
		recs.append("Kritische Patches verteilen und Server neu starten.")
	if not DirectoryManager.get_findings().is_empty():
		recs.append("AD-Befunde beheben (Active Directory → Sicherheitsprüfung): überflüssige Admins, verwaiste Konten, fehlende MFA.")
	if not ProgressionManager.has_upgrade("edr"):
		recs.append("EDR-Lösung beschaffen (Asset Manager → Upgrades) für automatische Erkennung.")
	if recs.is_empty():
		v.add_child(UI.label("Alles im grünen Bereich.", 17, UITheme.OK))
	for r in recs:
		v.add_child(UI.wrap_label("• " + r, 16))


func _alerts(v: VBoxContainer) -> void:
	var list: Array = SecurityManager.alerts.duplicate()
	list.reverse()
	if list.is_empty():
		v.add_child(UI.label("Keine Alerts.", 17, UITheme.TEXT_DIM))
	for a in list:
		var p := UI.panel(UITheme.PANEL_2, UITheme.severity_color(a["severity"]) if a["status"] != "resolved" else UITheme.BORDER, 10)
		var hb := UI.hbox(10)
		hb.add_child(UI.badge(a["severity"], UITheme.severity_color(a["severity"]), 13))
		var info := UI.vbox(2)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UI.label("#%d %s" % [int(a["id"]), a["title"]], 17))
		info.add_child(UI.wrap_label("%s · Quelle %s · Status %s · %s" % [TimeManager.format_abs(int(a["t"])), a["source"], a["status"], a["desc"]], 14, UITheme.TEXT_DIM))
		hb.add_child(info)
		var aid := int(a["id"])
		if int(a["incident"]) > 0:
			var iid := int(a["incident"])
			hb.add_child(UI.button("Zum Incident", func():
				selected_incident = iid
				tabs.current_tab = 2))
		elif a["status"] == "new":
			hb.add_child(UI.button("Bestätigen", func(): SecurityManager.set_alert_status(aid, "acknowledged")))
			hb.add_child(UI.button("Als erledigt / Fehlalarm schließen", func(): SecurityManager.set_alert_status(aid, "resolved")))
		elif a["status"] == "acknowledged":
			hb.add_child(UI.button("Schließen", func(): SecurityManager.set_alert_status(aid, "resolved")))
		p.add_child(hb)
		v.add_child(p)


func _incidents(v: VBoxContainer) -> void:
	var list: Array = SecurityManager.incidents.duplicate()
	list.reverse()
	if list.is_empty():
		v.add_child(UI.label("Keine Sicherheitsvorfälle. Gut so!", 17, UITheme.OK))
		return
	var hb := UI.hbox()
	for inc in list:
		var iid := int(inc["id"])
		var b := UI.button("#%d %s [%s]" % [iid, inc["title"], SecurityManager.stage_name(inc)], func():
			selected_incident = iid
			_render())
		if iid == selected_incident:
			b.add_theme_stylebox_override("normal", UITheme.box(UITheme.PANEL_3, UITheme.ACCENT, 1, 4, 8, 4))
		v.add_child(b)
	v.add_child(hb)
	var inc := SecurityManager.get_incident(selected_incident)
	if inc.is_empty():
		v.add_child(UI.label("Incident auswählen.", 16, UITheme.TEXT_DIM))
		return
	v.add_child(UI.sep())
	v.add_child(UI.label("Incident #%d: %s" % [int(inc["id"]), inc["title"]], 22))
	var meta := "Schweregrad: %s · Erkannt: %s" % [inc["severity"], TimeManager.format_abs(int(inc["created"]))]
	if not inc["hosts"].is_empty():
		meta += " · Systeme: " + ", ".join(inc["hosts"])
	if inc["user"] != "":
		meta += " · Konto: " + inc["user"]
	if inc["ip"] != "":
		meta += " · IP: " + inc["ip"]
	if inc["server"] != "":
		meta += " · Server: " + inc["server"]
	v.add_child(UI.wrap_label(meta, 15, UITheme.TEXT_DIM))
	# stage progress
	var steps := UI.hbox(4)
	for i in range(1, SecurityManager.STAGES.size()):
		var sname: String = SecurityManager.STAGE_NAMES[SecurityManager.STAGES[i]]
		var col := UITheme.TEXT_DIM
		if i < int(inc["stage"]):
			col = UITheme.OK
		elif i == int(inc["stage"]):
			col = UITheme.ACCENT
		steps.add_child(UI.badge(("✔ " if i < int(inc["stage"]) else "") + sname, col, 14))
	v.add_child(steps)
	var stage: String = SecurityManager.STAGES[int(inc["stage"])]
	var iid2 := int(inc["id"])
	if stage == "closed":
		v.add_child(UI.label("Vorfall abgeschlossen.", 18, UITheme.OK))
	elif stage == "classify":
		v.add_child(UI.label("Klassifizierung", 19, UITheme.ACCENT))
		v.add_child(UI.wrap_label("Analysiere Alerts und Logs. Um welche Art von Vorfall handelt es sich?", 16))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		for c in SecurityManager.CLASSIFICATIONS:
			var cls: String = c
			flow.add_child(UI.button(c, func(): _set_msg(SecurityManager.classify_incident(iid2, cls), "Korrekt klassifiziert: %s" % cls)))
		v.add_child(flow)
	else:
		var st := SecurityManager.stage_status(inc)
		v.add_child(UI.label("Aktuelle Phase: %s" % SecurityManager.stage_name(inc), 19, UITheme.ACCENT))
		v.add_child(UI.wrap_label("Aufgabe: %s" % st[1], 17, UITheme.OK if st[0] else UITheme.TEXT))
		var row := UI.hbox()
		var adv := UI.accent_button("Phase abschließen", func(): _set_msg(SecurityManager.advance_incident(iid2), "Phase abgeschlossen."))
		adv.disabled = not st[0]
		row.add_child(adv)
		# shortcuts
		if stage in ["contain", "eradicate", "recover"]:
			if not inc["hosts"].is_empty():
				row.add_child(UI.button("→ Endpoints", func(): tabs.current_tab = 3))
			if inc["ip"] != "":
				var ip: String = inc["ip"]
				if not SecurityManager.is_ip_blocked(ip):
					row.add_child(UI.button("IP %s blockieren" % ip, func(): _set_msg(SecurityManager.block_ip(ip), "IP blockiert.")))
			if inc["user"] != "":
				row.add_child(UI.button("→ Active Directory", func(): open_app("active_directory")))
			if inc["server"] != "":
				var srv: String = inc["server"]
				row.add_child(UI.button("→ Server Manager", func(): open_app("server_manager", srv)))
			if inc["type"] == "compromised" and int(inc["campaign"]) > 0:
				row.add_child(UI.button("→ Mail Client", func(): open_app("mail")))
			if inc["type"] == "ransomware" and stage == "recover" and not inc["restored"]:
				row.add_child(UI.button("FS01 aus Backup wiederherstellen", func(): _set_msg(SecurityManager.mark_restored(iid2), "FS01 wiederhergestellt.")))
			if inc["type"] == "exfiltration" and stage == "recover":
				var srv2: String = inc["server"]
				row.add_child(UI.button("Patches →", func(): tabs.current_tab = 7))
				row.add_child(UI.button("%s neu starten" % srv2, func(): _set_msg(ServerManager.restart_server(srv2), "Neustart eingeleitet.")))
		if stage == "document":
			row.add_child(UI.button("→ Log-Analyse", func(): tabs.current_tab = 6))
		v.add_child(row)
		if stage == "document":
			v.add_child(UI.label("Beweise: %d / 2" % inc["evidence"].size(), 16, UITheme.TEXT_DIM))
	v.add_child(UI.label("Zeitachse", 18, UITheme.ACCENT))
	for e in inc["timeline"]:
		v.add_child(UI.label("%s  %s" % [TimeManager.format_abs(int(e["t"])), e["text"]], 15, UITheme.TEXT_DIM))


func _endpoints(v: VBoxContainer) -> void:
	v.add_child(UI.wrap_label("EDR-Konsole: Infizierte Systeme isolieren, scannen und nach der Bereinigung wieder freigeben.%s" % ("" if ProgressionManager.has_upgrade("edr") else " (Ohne EDR-Upgrade werden Infektionen nur durch Virenscanner-Meldungen erkannt.)"), 15, UITheme.TEXT_DIM))
	var hosts := AssetManager.pcs()
	hosts.sort_custom(func(a, b):
		var ma: bool = AssetManager.get_asset(a).get("malware", false)
		var mb: bool = AssetManager.get_asset(b).get("malware", false)
		return (ma and not mb) or (ma == mb and a < b))
	for h in hosts:
		var a := AssetManager.get_asset(h)
		var r := UI.hbox()
		var status := "sauber"
		var col := UITheme.OK
		if a.get("malware", false):
			status = "INFIZIERT"
			col = UITheme.ERROR
		if SecurityManager.scanning.has(h):
			status = "Scan läuft (%d)" % int(SecurityManager.scanning[h])
			col = UITheme.ACCENT
		var owner: String = a.get("owner", "")
		var on: String = "Du" if owner == "player" else EmployeeManager.get_employee(owner).get("name", "-")
		var l := UI.label("%-11s %-20s %-14s" % [h, on.substr(0, 19), a["ip"]], 16, UITheme.TEXT, true)
		l.custom_minimum_size.x = 520
		r.add_child(l)
		r.add_child(UI.badge(status, col, 13))
		if a.get("isolated", false):
			r.add_child(UI.badge("isoliert", UITheme.PURPLE, 13))
		r.add_child(UI.spacer())
		var hh: String = h
		if a.get("isolated", false):
			r.add_child(UI.button("Freigeben", func(): _set_msg(SecurityManager.release(hh), "%s freigegeben." % hh)))
		else:
			r.add_child(UI.button("Isolieren", func(): _set_msg(SecurityManager.isolate(hh), "%s isoliert." % hh)))
		r.add_child(UI.button("Scan", func(): _set_msg(SecurityManager.scan(hh), "Scan auf %s gestartet." % hh)))
		v.add_child(r)


func _firewall(v: VBoxContainer) -> void:
	var hb := UI.hbox()
	hb.add_child(UI.accent_button("Firewall-Audit durchführen", func():
		var risky: Array = SecurityManager.run_audit()
		_set_msg("" if risky.is_empty() else "%d riskante Regeln gefunden (rot markiert)." % risky.size(), "Audit: keine riskanten Regeln.")))
	v.add_child(hb)
	v.add_child(UI.label("%-4s %-36s %-6s %-5s %-16s %-10s %-10s" % ["#", "Name", "Aktion", "Rtg.", "Quelle", "Ziel", "Port"], 16, UITheme.ACCENT, true))
	for r in SecurityManager.firewall_rules:
		var row := UI.hbox()
		var col := UITheme.TEXT if r["enabled"] else UITheme.TEXT_DIM
		if r["risky"] and r["enabled"] and SecurityManager.audit_done:
			col = UITheme.ERROR
		var l := UI.label("%-4d %-36s %-6s %-5s %-16s %-10s %-10s" % [int(r["id"]), str(r["name"]).substr(0, 35), r["action"], r["direction"], r["src"], r["dst"], r["port"]], 16, col, true)
		l.custom_minimum_size.x = 900
		row.add_child(l)
		var rid := int(r["id"])
		row.add_child(UI.button("Deaktivieren" if r["enabled"] else "Aktivieren", func(): SecurityManager.toggle_rule(rid)))
		row.add_child(UI.button("Löschen", func(): SecurityManager.delete_rule(rid)))
		v.add_child(row)
	v.add_child(UI.sep())
	v.add_child(UI.label("Neue Regel", 18, UITheme.ACCENT))
	var nr := UI.hbox()
	var name_e := UI.line_edit("Name")
	var act := UI.option(["deny", "allow"], 0)
	var dir := UI.option(["in", "out"], 0)
	var src := UI.line_edit("Quelle (ANY / IP)", "ANY")
	var dst := UI.line_edit("Ziel", "ANY")
	var port := UI.line_edit("Port", "ANY")
	for c in [name_e, act, dir, src, dst, port]:
		nr.add_child(c)
	nr.add_child(UI.button("Hinzufügen", func():
		_set_msg(SecurityManager.add_rule(name_e.text, act.get_item_text(act.selected), dir.get_item_text(dir.selected), src.text, dst.text, port.text), "Regel hinzugefügt.")))
	v.add_child(nr)
	var bh := UI.hbox()
	var ip_e := UI.line_edit("IP-Adresse blockieren")
	bh.add_child(ip_e)
	bh.add_child(UI.button("Blockieren", func(): _set_msg(SecurityManager.block_ip(ip_e.text.strip_edges()), "IP blockiert.")))
	v.add_child(bh)


func _connections(v: VBoxContainer) -> void:
	v.add_child(UI.wrap_label("Aktive ausgehende Verbindungen der Clients. Prüfe unbekannte Ziele per Reputation und blockiere bösartige IPs.", 15, UITheme.TEXT_DIM))
	for c in SecurityManager.connections:
		var r := UI.hbox()
		var txt := "%-11s → %-16s :%-5s %8.1f KB  %s" % [c["src"], c["dst"], str(c["port"]), float(c["bytes"]) / 1024.0, c["name"]]
		var col := UITheme.TEXT
		if c["checked"]:
			col = UITheme.ERROR if c["malicious"] else UITheme.OK
		var l := UI.label(txt, 16, col, true)
		l.custom_minimum_size.x = 760
		r.add_child(l)
		var cid := int(c["id"])
		if not c["checked"]:
			r.add_child(UI.button("Reputation prüfen", func():
				var rep := SecurityManager.check_reputation(cid)
				_set_msg("", "%s: %s" % [rep.get("dst", ""), "BÖSARTIG (C2-Server, Threat-Intel-Treffer)" if rep.get("malicious", false) else "unbedenklich (%s, %s)" % [rep.get("name", ""), rep.get("country", "")]])))
		else:
			r.add_child(UI.label("bösartig" if c["malicious"] else "ok", 15, col))
		var ip: String = c["dst"]
		if not SecurityManager.is_ip_blocked(ip):
			r.add_child(UI.button("IP blockieren", func(): _set_msg(SecurityManager.block_ip(ip), "IP %s blockiert." % ip)))
		v.add_child(r)


func _logs(v: VBoxContainer) -> void:
	var fb := UI.hbox()
	var sources := ["ALLE", "DC01", "FS01", "MAIL01", "WEB01", "APP01", "DB01", "FW01", "MON01", "BKP01", "SOC"]
	for h in AssetManager.infected_hosts():
		sources.append(h)
	var so := UI.option(sources, maxi(0, sources.find(log_source)))
	so.item_selected.connect(func(i):
		log_source = sources[i]
		_render())
	var levels := ["ALLE", "INFO", "WARN", "ERROR", "CRIT"]
	var lo := UI.option(levels, maxi(0, levels.find(log_level)))
	lo.item_selected.connect(func(i):
		log_level = levels[i]
		_render())
	var te := UI.line_edit("Suche (Text, IP, Benutzer)", log_text)
	te.text_submitted.connect(func(t):
		log_text = t
		_render())
	fb.add_child(UI.label("Quelle", 15, UITheme.TEXT_DIM))
	fb.add_child(so)
	fb.add_child(UI.label("Level", 15, UITheme.TEXT_DIM))
	fb.add_child(lo)
	fb.add_child(te)
	fb.add_child(UI.button("Suchen", func():
		log_text = te.text
		_render()))
	v.add_child(fb)
	var open := SecurityManager.open_incidents()
	var inc_ids := []
	var inc_names := []
	for i in open:
		inc_ids.append(int(i["id"]))
		inc_names.append("#%d %s" % [int(i["id"]), i["title"]])
	var target: OptionButton = null
	if not open.is_empty():
		var ih := UI.hbox()
		ih.add_child(UI.label("Beweise zuordnen zu:", 15, UITheme.TEXT_DIM))
		target = UI.option(inc_names, maxi(0, inc_ids.find(selected_incident)))
		ih.add_child(target)
		v.add_child(ih)
	var list := UI.vbox(1)
	for l in SecurityManager.filter_logs(log_source, log_level, log_text):
		var r := UI.hbox(6)
		var col := UITheme.TEXT_DIM
		match l["level"]:
			"WARN": col = UITheme.WARN
			"ERROR", "CRIT": col = UITheme.ERROR
		var lab := UI.label("%s %-8s %-5s %s%s" % [TimeManager.format_abs(int(l["t"])), l["source"], l["level"], l["msg"], (" [ip %s]" % l["ip"]) if l["ip"] != "" else ""], 17, col, true)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lab.clip_text = true
		r.add_child(lab)
		if target != null:
			var lid := int(l["id"])
			var b := UI.button("+ Beweis", func():
				var iid: int = inc_ids[target.selected]
				_set_msg(SecurityManager.add_evidence(iid, lid), "Beweis gesichert."))
			b.custom_minimum_size.x = 100
			r.add_child(b)
		list.add_child(r)
	v.add_child(UI.scroll(list))


func _patches(v: VBoxContainer) -> void:
	v.add_child(UI.wrap_label("Sicherheitsupdates verteilen. Server benötigen danach einen Neustart (Server Manager).", 15, UITheme.TEXT_DIM))
	for p in SecurityManager.patches:
		var pr := SecurityManager.patch_progress(p)
		var panel := UI.panel(UITheme.PANEL_2, UITheme.severity_color(p["severity"]) if pr[0] < pr[1] else UITheme.BORDER, 10)
		var pv := UI.vbox(4)
		var hb := UI.hbox()
		hb.add_child(UI.badge(p["severity"], UITheme.severity_color(p["severity"]), 13))
		hb.add_child(UI.label("%s - %s (CVSS %.1f)" % [p["cve"], p["title"], float(p["cvss"])], 17))
		hb.add_child(UI.spacer())
		hb.add_child(UI.label("%d / %d installiert" % [pr[0], pr[1]], 15, UITheme.OK if pr[0] == pr[1] else UITheme.TEXT_DIM))
		pv.add_child(hb)
		var st := []
		for t in p["targets"]:
			st.append("%s: %s" % [t, {"pending": "ausstehend", "reboot": "Neustart nötig", "deploying": "wird verteilt", "installed": "✔"}.get(p["status"][t], p["status"][t])])
		pv.add_child(UI.wrap_label(", ".join(st), 14, UITheme.TEXT_DIM))
		var pid: String = p["id"]
		var has_pending := false
		for t in p["targets"]:
			if p["status"][t] == "pending":
				has_pending = true
		if has_pending:
			pv.add_child(UI.button("Verteilen", func(): _set_msg(SecurityManager.deploy_patch(pid), "Patch wird verteilt.")))
		panel.add_child(pv)
		v.add_child(panel)
