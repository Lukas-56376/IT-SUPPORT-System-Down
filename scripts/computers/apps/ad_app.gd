extends OSApp
## Active Directory Users & Computers: users, groups, permissions,
## departments and a security review of the directory.

var tabs: TabContainer
var user_list: VBoxContainer
var user_detail: VBoxContainer
var search: LineEdit
var dept_opt: OptionButton
var group_list: VBoxContainer
var group_detail: VBoxContainer
var findings_box: VBoxContainer
var selected_user := ""
var selected_group := ""
var msg := ""
var _dept_keys: Array = []
var _dirty := true


func build() -> void:
	var status := UI.label("", 15, UITheme.TEXT_DIM)
	status.name = "DCStatus"
	add_child(status)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(tabs)
	_build_users_tab()
	_build_groups_tab()
	_build_create_tab()
	_build_findings_tab()
	DirectoryManager.directory_changed.connect(_mark)
	_refresh_all()


func _mark() -> void:
	_dirty = true


func refresh() -> void:
	var st: Label = find_child("DCStatus", true, false)
	if st:
		var ok := DirectoryManager.is_available()
		st.text = "Domäne: nordwind.local · Domänencontroller DC01: %s · %d Benutzer · %d Gruppen" % ["erreichbar" if ok else "NICHT ERREICHBAR", DirectoryManager.users.size(), DirectoryManager.groups.size()]
		st.add_theme_color_override("font_color", UITheme.TEXT_DIM if ok else UITheme.ERROR)
	if _dirty:
		_refresh_all()


func _refresh_all() -> void:
	_dirty = false
	_fill_users()
	_show_user()
	_fill_groups()
	_show_group()
	_fill_findings()


# ------------------------------------------------------------------ users
func _build_users_tab() -> void:
	var root := UI.vbox(6)
	root.name = "Benutzer"
	tabs.add_child(root)
	var tb := UI.hbox()
	search = UI.line_edit("Benutzer suchen (Name, Benutzername) …")
	search.text_changed.connect(func(_t): _fill_users())
	tb.add_child(search)
	_dept_keys = [""] + EmployeeManager.departments.keys()
	var names := ["Alle Abteilungen"]
	for k in EmployeeManager.departments:
		names.append(EmployeeManager.department_name(k))
	dept_opt = UI.option(names, 0)
	dept_opt.item_selected.connect(func(_i): _fill_users())
	tb.add_child(dept_opt)
	root.add_child(tb)
	var parts := split(430)
	root.add_child(parts[0])
	user_list = UI.vbox(2)
	parts[1].add_child(UI.scroll(user_list))
	user_detail = UI.vbox(8)
	parts[2].add_child(UI.scroll(user_detail))


func _fill_users() -> void:
	UI.clear(user_list)
	var dept: String = _dept_keys[dept_opt.selected]
	for u in DirectoryManager.search(search.text):
		if dept != "" and u["department"] != dept:
			continue
		var state := ""
		var col := UITheme.TEXT
		if not u["enabled"]:
			state = " [deaktiviert]"
			col = UITheme.TEXT_DIM
		elif u["locked"]:
			state = " [gesperrt]"
			col = UITheme.ERROR
		elif u["password_expired"]:
			state = " [PW abgelaufen]"
			col = UITheme.WARN
		var b := UI.button("%s  (%s)%s" % [u["display_name"], u["username"], state])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_color_override("font_color", col)
		if u["username"] == selected_user:
			b.add_theme_stylebox_override("normal", UITheme.box(UITheme.PANEL_3, UITheme.ACCENT, 1, 4, 8, 4))
		var un: String = u["username"]
		b.pressed.connect(func():
			selected_user = un
			msg = ""
			_fill_users()
			_show_user())
		user_list.add_child(b)


func _act(err: String, ok: String) -> void:
	msg = result_bb(err, ok)
	_refresh_all()


func _show_user() -> void:
	UI.clear(user_detail)
	var u := DirectoryManager.get_user(selected_user)
	if u.is_empty():
		user_detail.add_child(UI.label("Benutzer auswählen", 20, UITheme.TEXT_DIM))
		return
	user_detail.add_child(UI.label(u["display_name"], 24))
	var login: Array = DirectoryManager.can_login(selected_user)
	var info := "Benutzername: [b]%s[/b]\nAbteilung: %s · Position: %s\nStatus: %s · Kennwort: %s · MFA: %s\nAnmeldetest: %s%s" % [
		u["username"], EmployeeManager.department_name(u["department"]), u["title"],
		"[color=#3ecf7a]aktiv[/color]" if u["enabled"] else "[color=#9aa3b8]deaktiviert[/color]",
		"[color=#ffc94a]abgelaufen[/color]" if u["password_expired"] else "gültig",
		"[color=#3ecf7a]aktiv[/color]" if u["mfa"] else "[color=#ff5a5a]nicht eingerichtet[/color]",
		"[color=#3ecf7a]%s[/color]" % login[1] if login[0] else "[color=#ff5a5a]%s[/color]" % login[1],
		"\n[color=#ff5a5a]Gesperrt nach %d Fehlversuchen[/color]" % int(u["failed_logons"]) if u["locked"] else ""]
	if u.get("service", false):
		info += "\n[color=#a77aff]Dienstkonto[/color]"
	if u.get("left_company", false):
		info += "\n[color=#ffc94a]Laut HR ausgeschieden[/color]"
	user_detail.add_child(UI.rich(info, 17))
	if msg != "":
		user_detail.add_child(UI.rich(msg, 17))
	var un := selected_user
	var hb := HFlowContainer.new()
	hb.add_theme_constant_override("h_separation", 6)
	hb.add_theme_constant_override("v_separation", 6)
	hb.add_child(UI.button("Passwort zurücksetzen", func(): _act(DirectoryManager.reset_password(un), "Passwort zurückgesetzt. Der Nutzer setzt bei der Anmeldung ein neues.")))
	if u["locked"]:
		hb.add_child(UI.accent_button("Entsperren", func(): _act(DirectoryManager.unlock(un), "Konto entsperrt.")))
	if u["enabled"]:
		hb.add_child(UI.button("Deaktivieren", func(): _act(DirectoryManager.set_enabled(un, false), "Konto deaktiviert.")))
	else:
		hb.add_child(UI.button("Aktivieren", func(): _act(DirectoryManager.set_enabled(un, true), "Konto aktiviert.")))
	hb.add_child(UI.button("MFA deaktivieren" if u["mfa"] else "MFA aktivieren", func(): _act(DirectoryManager.set_mfa(un, not u["mfa"]), "MFA-Einstellung geändert.")))
	var del := UI.button("Löschen", func():
		var ui := get_tree().get_first_node_in_group("game_ui")
		if ui:
			ui.confirm("Benutzer löschen", "Konto %s endgültig löschen? Dies kann nicht rückgängig gemacht werden." % un, func():
				_act(DirectoryManager.delete_user(un), "Benutzer gelöscht.")
				selected_user = "")
		else:
			_act(DirectoryManager.delete_user(un), "Benutzer gelöscht."))
	del.add_theme_color_override("font_color", UITheme.ERROR)
	hb.add_child(del)
	user_detail.add_child(hb)
	# department / title
	var dh := UI.hbox()
	dh.add_child(UI.label("Abteilung:", 16, UITheme.TEXT_DIM))
	var keys: Array = EmployeeManager.departments.keys()
	var dnames := keys.map(func(k): return EmployeeManager.department_name(k))
	var dopt := UI.option(dnames, maxi(0, keys.find(u["department"])))
	dopt.item_selected.connect(func(i): _act(DirectoryManager.set_department(un, keys[i]), "Abteilung geändert."))
	dh.add_child(dopt)
	var title_edit := UI.line_edit("Position", u["title"])
	dh.add_child(title_edit)
	dh.add_child(UI.button("Position speichern", func(): _act(DirectoryManager.set_title(un, title_edit.text), "Position gespeichert.")))
	user_detail.add_child(dh)
	# groups
	user_detail.add_child(UI.label("Gruppenmitgliedschaften", 19, UITheme.ACCENT))
	for g in u["groups"]:
		var r := UI.hbox()
		r.add_child(UI.label(g, 17))
		r.add_child(UI.label(", ".join(DirectoryManager.groups.get(g, {}).get("permissions", [])), 14, UITheme.TEXT_DIM))
		r.add_child(UI.spacer())
		var gn: String = g
		r.add_child(UI.button("Entfernen", func(): _act(DirectoryManager.remove_user_from_group(un, gn), "Aus Gruppe %s entfernt." % gn)))
		user_detail.add_child(r)
	var add_row := UI.hbox()
	var available: Array = DirectoryManager.groups.keys().filter(func(g): return not g in u["groups"])
	available.sort()
	if not available.is_empty():
		var gopt := UI.option(available, 0)
		add_row.add_child(gopt)
		add_row.add_child(UI.button("Zur Gruppe hinzufügen", func(): _act(DirectoryManager.add_user_to_group(un, available[gopt.selected]), "Zur Gruppe hinzugefügt.")))
		user_detail.add_child(add_row)
	user_detail.add_child(UI.label("Effektive Berechtigungen", 19, UITheme.ACCENT))
	user_detail.add_child(UI.wrap_label(", ".join(DirectoryManager.effective_permissions(un)), 15, UITheme.TEXT_DIM))


# ------------------------------------------------------------------ groups
func _build_groups_tab() -> void:
	var parts := split(360)
	parts[0].name = "Gruppen"
	tabs.add_child(parts[0])
	group_list = UI.vbox(2)
	parts[1].add_child(UI.scroll(group_list))
	group_detail = UI.vbox(8)
	parts[2].add_child(UI.scroll(group_detail))


func _fill_groups() -> void:
	UI.clear(group_list)
	var names: Array = DirectoryManager.groups.keys()
	names.sort()
	for g in names:
		var b := UI.button("%s (%d)" % [g, DirectoryManager.members_of(g).size()])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var gn: String = g
		b.pressed.connect(func():
			selected_group = gn
			_show_group())
		group_list.add_child(b)
	var nh := UI.hbox()
	var ne := UI.line_edit("Neue Gruppe")
	nh.add_child(ne)
	nh.add_child(UI.button("Anlegen", func():
		var err := DirectoryManager.create_group(ne.text.strip_edges(), "", [])
		if err == "":
			selected_group = ne.text.strip_edges()
		_act(err, "Gruppe angelegt.")))
	group_list.add_child(nh)


func _show_group() -> void:
	UI.clear(group_detail)
	var g: Dictionary = DirectoryManager.groups.get(selected_group, {})
	if g.is_empty():
		group_detail.add_child(UI.label("Gruppe auswählen", 20, UITheme.TEXT_DIM))
		return
	group_detail.add_child(UI.label(selected_group, 24))
	if msg != "":
		group_detail.add_child(UI.rich(msg, 16))
	group_detail.add_child(UI.label("Berechtigungen (eine pro Zeile)", 17, UITheme.ACCENT))
	var te := TextEdit.new()
	te.text = "\n".join(g["permissions"])
	te.custom_minimum_size = Vector2(0, 110)
	group_detail.add_child(te)
	var gname := selected_group
	var hb := UI.hbox()
	hb.add_child(UI.button("Berechtigungen speichern", func():
		var perms := []
		for line in te.text.split("\n"):
			if line.strip_edges() != "":
				perms.append(line.strip_edges())
		_act(DirectoryManager.set_group_permissions(gname, perms), "Berechtigungen gespeichert.")))
	if not g.get("builtin", false):
		hb.add_child(UI.button("Gruppe löschen", func():
			selected_group = ""
			_act(DirectoryManager.delete_group(gname), "Gruppe gelöscht.")))
	group_detail.add_child(hb)
	group_detail.add_child(UI.label("Mitglieder", 17, UITheme.ACCENT))
	for un in DirectoryManager.members_of(selected_group):
		var r := UI.hbox()
		r.add_child(UI.label("%s (%s)" % [DirectoryManager.get_user(un).get("display_name", un), un], 16))
		r.add_child(UI.spacer())
		var u2: String = un
		r.add_child(UI.button("Entfernen", func(): _act(DirectoryManager.remove_user_from_group(u2, gname), "Mitglied entfernt.")))
		group_detail.add_child(r)


# ------------------------------------------------------------------ create
func _build_create_tab() -> void:
	var v := UI.vbox(8)
	v.name = "Neuer Benutzer"
	tabs.add_child(v)
	v.add_child(UI.wrap_label("Neue Mitarbeiter benötigen ein Konto im Format vorname.nachname, die Standardgruppen ihrer Abteilung und MFA.", 16, UITheme.TEXT_DIM))
	var un := UI.line_edit("Benutzername (vorname.nachname)")
	var dn := UI.line_edit("Anzeigename (Vorname Nachname)")
	var title := UI.line_edit("Position")
	var keys: Array = EmployeeManager.departments.keys()
	var dopt := UI.option(keys.map(func(k): return EmployeeManager.department_name(k)), 0)
	var std := CheckBox.new()
	std.text = "Standardgruppen der Abteilung zuweisen"
	std.button_pressed = true
	var mfa := CheckBox.new()
	mfa.text = "MFA sofort aktivieren"
	mfa.button_pressed = true
	for c in [un, dn, title, dopt, std, mfa]:
		v.add_child(c)
	var res := UI.rich("", 16)
	v.add_child(UI.accent_button("Benutzer anlegen", func():
		var dept: String = keys[dopt.selected]
		var grp: Array = EmployeeManager.departments[dept].get("groups", []) if std.button_pressed else []
		var err := DirectoryManager.create_user(un.text, dn.text, dept, title.text, grp)
		if err == "" and mfa.button_pressed:
			DirectoryManager.set_mfa(un.text.strip_edges().to_lower(), true)
		if err == "":
			selected_user = un.text.strip_edges().to_lower()
		res.text = result_bb(err, "Benutzer %s angelegt." % un.text)))
	v.add_child(res)
	var pending := []
	for e in EmployeeManager.employees.values():
		if DirectoryManager.get_user(e["username"]).is_empty():
			pending.append("%s (%s, %s) → %s" % [e["name"], e["position"], EmployeeManager.department_name(e["department"]), e["username"]])
	if not pending.is_empty():
		v.add_child(UI.label("Mitarbeiter ohne Konto (laut HR):", 17, UITheme.WARN))
		for p in pending:
			v.add_child(UI.label("• " + p, 16))


# ------------------------------------------------------------------ findings
func _build_findings_tab() -> void:
	findings_box = UI.vbox(6)
	var s := UI.scroll(findings_box)
	s.name = "Sicherheitsprüfung"
	tabs.add_child(s)


func _fill_findings() -> void:
	UI.clear(findings_box)
	var f := DirectoryManager.get_findings()
	findings_box.add_child(UI.wrap_label("Automatische Prüfung des Verzeichnisses auf typische Fehlkonfigurationen. Behebe die Befunde über die Benutzer- und Gruppenverwaltung.", 16, UITheme.TEXT_DIM))
	if f.is_empty():
		findings_box.add_child(UI.label("✔ Keine Befunde - das Verzeichnis ist sauber.", 18, UITheme.OK))
	for x in f:
		var r := UI.hbox()
		r.add_child(UI.badge(x["severity"], UITheme.severity_color(x["severity"]), 13))
		r.add_child(UI.wrap_label(x["text"], 16))
		var un: String = x["user"]
		r.add_child(UI.button("Öffnen", func():
			selected_user = un
			tabs.current_tab = 0
			_refresh_all()))
		findings_box.add_child(r)
