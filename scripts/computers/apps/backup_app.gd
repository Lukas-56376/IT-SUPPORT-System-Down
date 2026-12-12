extends OSApp
## Backup Manager: backup jobs, storage, restore tests, fixes for failed
## jobs, file restore requests and full server restore.

var jobs_box: VBoxContainer
var side: VBoxContainer
var msg := ""
var _dirty := true


func build() -> void:
	var parts := split(780)
	add_child(parts[0])
	jobs_box = UI.vbox(8)
	parts[1].add_child(UI.scroll(jobs_box))
	side = UI.vbox(8)
	parts[2].add_child(UI.scroll(side))
	BackupManager.backups_changed.connect(_mark)
	_fill()


func _mark() -> void:
	_dirty = true


func refresh() -> void:
	if _dirty or not BackupManager.running.is_empty() or not BackupManager.testing.is_empty():
		_fill()


func _act(err: String, ok: String) -> void:
	msg = result_bb(err, ok)
	_fill()


func _fill() -> void:
	_dirty = false
	UI.clear(jobs_box)
	UI.clear(side)
	var avail := BackupManager.bkp_available()
	jobs_box.add_child(UI.label("Backup-Server BKP01: %s · Nächtliches Sicherungsfenster 22:00" % ("bereit" if avail else "NICHT VERFÜGBAR"), 16, UITheme.TEXT_DIM if avail else UITheme.ERROR))
	if msg != "":
		jobs_box.add_child(UI.rich(msg, 16))
	for id in BackupManager.jobs:
		var j: Dictionary = BackupManager.jobs[id]
		var p := UI.panel(UITheme.PANEL_2, UITheme.ERROR if j["last_status"] == "failed" else UITheme.BORDER, 10)
		var v := UI.vbox(4)
		var top := UI.hbox()
		top.add_child(UI.label("Sicherung %s" % id, 19))
		var st: String = j["last_status"]
		var col := UITheme.OK
		if st == "failed":
			col = UITheme.ERROR
		elif st == "pending":
			col = UITheme.WARN
		var st_txt: String = {"success": "erfolgreich", "failed": "FEHLGESCHLAGEN", "pending": "ausstehend"}.get(st, st)
		if BackupManager.running.has(id):
			st_txt = "läuft … (%d Min)" % int(BackupManager.running[id])
			col = UITheme.ACCENT
		if BackupManager.testing.has(id):
			st_txt = "Wiederherstellungstest läuft … "
			col = UITheme.ACCENT
		top.add_child(UI.badge(st_txt, col, 14))
		top.add_child(UI.spacer())
		top.add_child(UI.label("Tag %d · %.0f GB · %s" % [int(j["last_day"]), float(j["last_size"]), "✔ getestet" if j["verified"] else "nicht getestet"], 15, UITheme.OK if j["verified"] else UITheme.TEXT_DIM))
		v.add_child(top)
		if st == "failed":
			v.add_child(UI.wrap_label("Fehler: %s" % BackupManager.FAIL_TEXT.get(j["reason"], j["reason"]), 16, UITheme.ERROR))
		var hist := ""
		for h in j["history"]:
			hist += "●" if h["status"] == "success" else "✘"
		if hist != "":
			v.add_child(UI.label("Verlauf: " + hist, 15, UITheme.TEXT_DIM))
		var hb := HFlowContainer.new()
		hb.add_theme_constant_override("h_separation", 6)
		var sid: String = id
		hb.add_child(UI.button("Jetzt sichern", func(): _act(BackupManager.run_backup(sid), "Sicherung %s gestartet." % sid)))
		hb.add_child(UI.button("Wiederherstellung testen", func(): _act(BackupManager.test_restore(sid), "Test gestartet.")))
		if st == "failed":
			for fx in [["Alte Sicherungen bereinigen", "prune"], ["Dienstkonto-Passwort erneuern", "credentials"], ["Backup-Agent neu verbinden", "agent"], ["Bandlaufwerk zurücksetzen", "tape"], ["Erneut versuchen", "rerun"]]:
				var action: String = fx[1]
				hb.add_child(UI.button(fx[0], func(): _act(BackupManager.apply_fix(sid, action), "Maßnahme durchgeführt, Sicherung neu gestartet.")))
		hb.add_child(UI.button("Server komplett wiederherstellen", func(): _act(BackupManager.restore_server(sid), "%s aus der Sicherung wiederhergestellt." % sid)))
		v.add_child(hb)
		p.add_child(v)
		jobs_box.add_child(p)
	# side: storage & restore requests
	side.add_child(UI.label("Backup-Speicher", 20, UITheme.ACCENT))
	var pct := BackupManager.storage_pct()
	side.add_child(UI.bar(pct, 100, UI.load_color(pct), 14))
	side.add_child(UI.label("%.0f %% belegt · %.1f / %.1f TB · Aufbewahrung %d Tage" % [pct, BackupManager.storage["used"] / 1000.0, BackupManager.capacity() / 1000.0, int(BackupManager.storage["retention_days"])], 15, UITheme.TEXT_DIM))
	side.add_child(UI.sep())
	side.add_child(UI.label("Wiederherstellungsanfragen", 20, UITheme.ACCENT))
	var any := false
	for r in BackupManager.restore_requests:
		if r["done"]:
			continue
		any = true
		var row := UI.vbox(4)
		row.add_child(UI.label("%s auf %s" % [r["file"], r["server"]], 16))
		var rid := int(r["id"])
		row.add_child(UI.button("Datei wiederherstellen", func(): _act(BackupManager.restore_file(rid), "Datei wiederhergestellt.")))
		side.add_child(row)
	if not any:
		side.add_child(UI.label("Keine offenen Anfragen.", 15, UITheme.TEXT_DIM))
	side.add_child(UI.sep())
	side.add_child(UI.wrap_label("Ein Backup, das nie getestet wurde, ist kein Backup. Teste regelmäßig die Wiederherstellung (3-2-1-Regel).", 15, UITheme.TEXT_DIM))
