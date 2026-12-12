extends Node
## Active Directory simulation: user accounts, groups and permissions.
## All write operations require the domain controller (DC01) to be reachable.
## Account state directly affects the world (disabled users cannot log in).

signal user_changed(username: String)
signal group_changed(group_name: String)
signal directory_changed

const GROUPS := {
	"Domain Users": ["Anmeldung an Arbeitsplätzen", "E-Mail"],
	"Domain Admins": ["VOLLZUGRIFF auf alle Systeme", "Server-Administration", "Benutzerverwaltung"],
	"IT-Support": ["Benutzer entsperren", "Passwort-Reset", "Remote-Support"],
	"GG-Geschaeftsfuehrung": ["Abteilung Geschäftsführung"],
	"GG-Buchhaltung": ["Abteilung Buchhaltung"],
	"GG-Personal": ["Abteilung Personal"],
	"GG-Marketing": ["Abteilung Marketing"],
	"GG-Vertrieb": ["Abteilung Vertrieb"],
	"GG-Entwicklung": ["Abteilung Entwicklung"],
	"GG-Empfang": ["Abteilung Empfang"],
	"FS-Finance-RW": ["Freigabe \\\\FS01\\Finanzen (Lesen/Schreiben)"],
	"FS-HR-RW": ["Freigabe \\\\FS01\\Personal (Lesen/Schreiben)"],
	"FS-Marketing-RW": ["Freigabe \\\\FS01\\Marketing (Lesen/Schreiben)"],
	"FS-Sales-RW": ["Freigabe \\\\FS01\\Vertrieb (Lesen/Schreiben)"],
	"FS-Dev-RW": ["Freigabe \\\\FS01\\Entwicklung (Lesen/Schreiben)"],
	"FS-Public-R": ["Freigabe \\\\FS01\\Public (Lesen)"],
	"ERP-Users": ["ERP-System (APP01)"],
	"VPN-Users": ["VPN-Fernzugriff"],
	"Remote-Desktop-Users": ["RDP auf Server"],
	"Print-Users": ["Drucken"],
}

var users := {}     # username -> Dictionary
var groups := {}    # name -> {name, description, permissions, builtin}


func reset_state() -> void:
	users.clear()
	groups.clear()
	for g in GROUPS:
		groups[g] = {"name": g, "description": "", "permissions": GROUPS[g].duplicate(), "builtin": true}
	for id in EmployeeManager.employees:
		create_user_internal(EmployeeManager.employees[id])
	# IT staff and the player get admin rights
	_add_raw("r.zimmermann", "Domain Admins")
	_add_raw("j.koch", "Domain Admins")
	users["admin.it"] = _make_user("admin.it", "IT Admin (Du)", "", "it", "IT-Support", ["Domain Users", "IT-Support", "Domain Admins"])
	users["admin.it"]["mfa"] = true
	# service & legacy accounts (security review material)
	users["svc_backup"] = _make_user("svc_backup", "Dienstkonto Backup", "", "it", "Dienstkonto", ["Domain Users", "Domain Admins"])
	users["svc_backup"]["service"] = true
	users["praktikant.alt"] = _make_user("praktikant.alt", "Lena Ott (Ex-Praktikantin)", "", "marketing", "Praktikantin", ["Domain Users", "GG-Marketing", "FS-Marketing-RW"])
	users["praktikant.alt"]["last_logon_day"] = -120
	users["praktikant.alt"]["left_company"] = true
	# a classic misconfiguration: designer in Domain Admins
	_add_raw("k.braun", "Domain Admins")
	# a few users without MFA
	for u in ["f.meier", "d.wolf", "n.vogel", "a.demir"]:
		if users.has(u):
			users[u]["mfa"] = false


func _make_user(username: String, display: String, employee_id: String, dept: String, title: String, grp: Array) -> Dictionary:
	return {
		"username": username, "display_name": display, "employee_id": employee_id,
		"department": dept, "title": title, "enabled": true, "locked": false,
		"password_expired": false, "pw_last_set": -randi_range(1, 80) * 1440,
		"mfa": true, "groups": grp.duplicate(), "failed_logons": 0,
		"last_logon_day": 0, "service": false, "left_company": false,
		"compromised": false, "created": TimeManager.get_abs_minute(),
	}


func create_user_internal(emp: Dictionary) -> void:
	var dept: String = emp["department"]
	var grp: Array = ["Domain Users", "Print-Users"]
	for g in EmployeeManager.departments.get(dept, {}).get("groups", []):
		grp.append(g)
	users[emp["username"]] = _make_user(emp["username"], emp["name"], emp["id"], dept, emp["position"], grp)


func _add_raw(username: String, group_name: String) -> void:
	if users.has(username) and not group_name in users[username]["groups"]:
		users[username]["groups"].append(group_name)


# --------------------------------------------------------------------------
# Queries
# --------------------------------------------------------------------------
func get_user(username: String) -> Dictionary:
	return users.get(username, {})


func user_for_employee(emp_id: String) -> Dictionary:
	var e := EmployeeManager.get_employee(emp_id)
	if e.is_empty():
		return {}
	return get_user(e["username"])


func search(text: String) -> Array:
	var res := []
	text = text.to_lower()
	var names := users.keys()
	names.sort()
	for u in names:
		var d: Dictionary = users[u]
		if text == "" or text in u.to_lower() or text in d["display_name"].to_lower() or text in EmployeeManager.department_name(d["department"]).to_lower():
			res.append(d)
	return res


func members_of(group_name: String) -> Array:
	var res := []
	for u in users:
		if group_name in users[u]["groups"]:
			res.append(u)
	return res


func effective_permissions(username: String) -> Array:
	var perms := []
	var u := get_user(username)
	for g in u.get("groups", []):
		for p in groups.get(g, {}).get("permissions", []):
			if not p in perms:
				perms.append(p)
	return perms


func is_available() -> bool:
	return ServerManager.is_service_available("DC01", "AD DS")


func can_login(username: String) -> Array:
	## [ok: bool, reason: String]
	var u := get_user(username)
	if u.is_empty():
		return [false, "Benutzer existiert nicht"]
	if not u["enabled"]:
		return [false, "Konto ist deaktiviert"]
	if u["locked"]:
		return [false, "Konto ist gesperrt (zu viele Fehlversuche)"]
	if u["password_expired"]:
		return [false, "Passwort abgelaufen - Änderung erforderlich"]
	if not is_available():
		return [false, "Domänencontroller nicht erreichbar"]
	return [true, "Anmeldung erfolgreich"]


## Security review findings computed live from the directory.
func get_findings() -> Array:
	var res := []
	for u in users:
		var d: Dictionary = users[u]
		if "Domain Admins" in d["groups"] and d["department"] != "it" and d["enabled"]:
			res.append({"id": "admin_" + u, "severity": "HIGH", "user": u,
				"text": "%s ist Mitglied der Domain Admins ohne IT-Funktion (überprivilegiert)." % d["display_name"]})
		if d.get("left_company", false) and d["enabled"]:
			res.append({"id": "stale_" + u, "severity": "HIGH", "user": u,
				"text": "Konto %s eines ausgeschiedenen Mitarbeiters ist noch aktiv." % u})
		if not d["mfa"] and d["enabled"] and not d.get("service", false):
			var sev := "HIGH" if ("Domain Admins" in d["groups"] or "VPN-Users" in d["groups"]) else "MEDIUM"
			res.append({"id": "mfa_" + u, "severity": sev, "user": u,
				"text": "%s hat keine Multi-Faktor-Authentifizierung." % d["display_name"]})
		if d.get("service", false) and "Domain Admins" in d["groups"]:
			res.append({"id": "svc_" + u, "severity": "MEDIUM", "user": u,
				"text": "Dienstkonto %s besitzt Domain-Admin-Rechte (Least Privilege verletzt)." % u})
	return res


# --------------------------------------------------------------------------
# Operations (return "" on success or an error message)
# --------------------------------------------------------------------------
func _guard() -> String:
	if not is_available():
		return "Domänencontroller DC01 nicht erreichbar - Änderung nicht möglich."
	return ""


func _changed(username: String, log_text: String) -> void:
	SecurityManager.add_log("DC01", "INFO", log_text, {"user": username})
	user_changed.emit(username)
	directory_changed.emit()


func create_user(username: String, display: String, dept: String, title: String, extra_groups: Array) -> String:
	var err := _guard()
	if err != "":
		return err
	username = username.strip_edges().to_lower()
	if username == "" or display.strip_edges() == "":
		return "Benutzername und Anzeigename sind erforderlich."
	if users.has(username):
		return "Benutzername %s existiert bereits." % username
	var grp: Array = ["Domain Users", "Print-Users"]
	for g in extra_groups:
		if groups.has(g) and not g in grp:
			grp.append(g)
	var emp_id := EmployeeManager.get_by_username(username)
	users[username] = _make_user(username, display, emp_id, dept, title, grp)
	users[username]["pw_last_set"] = TimeManager.get_abs_minute()
	_changed(username, "Benutzer %s erstellt (Event 4720)" % username)
	return ""


func delete_user(username: String) -> String:
	var err := _guard()
	if err != "":
		return err
	if not users.has(username):
		return "Benutzer nicht gefunden."
	if username == "admin.it":
		return "Du kannst dein eigenes Konto nicht löschen."
	users.erase(username)
	_changed(username, "Benutzer %s gelöscht (Event 4726)" % username)
	return ""


func set_enabled(username: String, enabled: bool) -> String:
	var err := _guard()
	if err != "":
		return err
	if not users.has(username):
		return "Benutzer nicht gefunden."
	if username == "admin.it" and not enabled:
		return "Du kannst dein eigenes Konto nicht deaktivieren."
	users[username]["enabled"] = enabled
	_changed(username, "Benutzer %s %s (Event %s)" % [username, "aktiviert" if enabled else "deaktiviert", "4722" if enabled else "4725"])
	var emp_id: String = users[username]["employee_id"]
	if emp_id != "":
		EmployeeManager.employee_changed.emit(emp_id)
	return ""


func reset_password(username: String) -> String:
	var err := _guard()
	if err != "":
		return err
	if not users.has(username):
		return "Benutzer nicht gefunden."
	var u: Dictionary = users[username]
	u["password_expired"] = false
	u["pw_last_set"] = TimeManager.get_abs_minute()
	u["failed_logons"] = 0
	u["compromised"] = false
	_changed(username, "Passwort für %s zurückgesetzt (Event 4724)" % username)
	return ""


func unlock(username: String) -> String:
	var err := _guard()
	if err != "":
		return err
	if not users.has(username):
		return "Benutzer nicht gefunden."
	users[username]["locked"] = false
	users[username]["failed_logons"] = 0
	_changed(username, "Konto %s entsperrt (Event 4767)" % username)
	var emp_id: String = users[username]["employee_id"]
	if emp_id != "":
		EmployeeManager.employee_changed.emit(emp_id)
	return ""


func set_mfa(username: String, enabled: bool) -> String:
	var err := _guard()
	if err != "":
		return err
	if not users.has(username):
		return "Benutzer nicht gefunden."
	users[username]["mfa"] = enabled
	_changed(username, "MFA für %s %s" % [username, "aktiviert" if enabled else "deaktiviert"])
	return ""


func add_user_to_group(username: String, group_name: String) -> String:
	var err := _guard()
	if err != "":
		return err
	if not users.has(username) or not groups.has(group_name):
		return "Benutzer oder Gruppe nicht gefunden."
	if group_name in users[username]["groups"]:
		return "%s ist bereits Mitglied von %s." % [username, group_name]
	users[username]["groups"].append(group_name)
	_changed(username, "%s zu Gruppe %s hinzugefügt (Event 4728)" % [username, group_name])
	group_changed.emit(group_name)
	return ""


func remove_user_from_group(username: String, group_name: String) -> String:
	var err := _guard()
	if err != "":
		return err
	if not users.has(username):
		return "Benutzer nicht gefunden."
	if group_name == "Domain Users":
		return "Domain Users kann nicht entfernt werden."
	users[username]["groups"].erase(group_name)
	_changed(username, "%s aus Gruppe %s entfernt (Event 4729)" % [username, group_name])
	group_changed.emit(group_name)
	return ""


func create_group(group_name: String, description: String, permissions: Array) -> String:
	var err := _guard()
	if err != "":
		return err
	group_name = group_name.strip_edges()
	if group_name == "" or groups.has(group_name):
		return "Ungültiger oder bereits vorhandener Gruppenname."
	groups[group_name] = {"name": group_name, "description": description, "permissions": permissions, "builtin": false}
	SecurityManager.add_log("DC01", "INFO", "Gruppe %s erstellt (Event 4727)" % group_name, {})
	group_changed.emit(group_name)
	directory_changed.emit()
	return ""


func delete_group(group_name: String) -> String:
	var err := _guard()
	if err != "":
		return err
	if not groups.has(group_name):
		return "Gruppe nicht gefunden."
	if groups[group_name]["builtin"]:
		return "Integrierte Gruppen können nicht gelöscht werden."
	groups.erase(group_name)
	for u in users:
		users[u]["groups"].erase(group_name)
	group_changed.emit(group_name)
	directory_changed.emit()
	return ""


func set_group_permissions(group_name: String, permissions: Array) -> String:
	var err := _guard()
	if err != "":
		return err
	if not groups.has(group_name):
		return "Gruppe nicht gefunden."
	groups[group_name]["permissions"] = permissions
	group_changed.emit(group_name)
	directory_changed.emit()
	return ""


func set_department(username: String, dept: String) -> String:
	var err := _guard()
	if err != "":
		return err
	if not users.has(username):
		return "Benutzer nicht gefunden."
	users[username]["department"] = dept
	_changed(username, "Abteilung von %s auf %s geändert" % [username, dept])
	return ""


func set_title(username: String, title: String) -> String:
	var err := _guard()
	if err != "":
		return err
	if not users.has(username):
		return "Benutzer nicht gefunden."
	users[username]["title"] = title
	_changed(username, "Rolle von %s geändert" % username)
	return ""


# --------------------------------------------------------------------------
# Simulation hooks (no DC guard - these are "the world" acting)
# --------------------------------------------------------------------------
func sim_lock(username: String) -> void:
	if users.has(username):
		users[username]["locked"] = true
		users[username]["failed_logons"] = 5
		SecurityManager.add_log("DC01", "WARN", "Konto %s nach 5 Fehlversuchen gesperrt (Event 4740)" % username, {"user": username})
		user_changed.emit(username)


func sim_expire(username: String) -> void:
	if users.has(username):
		users[username]["password_expired"] = true
		users[username]["pw_last_set"] = TimeManager.get_abs_minute() - 91 * 1440
		user_changed.emit(username)


func sim_disable(username: String) -> void:
	if users.has(username):
		users[username]["enabled"] = false
		user_changed.emit(username)


func sim_remove_group(username: String, group_name: String) -> void:
	if users.has(username):
		users[username]["groups"].erase(group_name)
		user_changed.emit(username)


func sim_compromise(username: String) -> void:
	if users.has(username):
		users[username]["compromised"] = true
		user_changed.emit(username)


func to_dict() -> Dictionary:
	return {"users": users, "groups": groups}


func from_dict(d: Dictionary) -> void:
	users = d.get("users", {})
	groups = d.get("groups", {})
	for u in users:
		users[u]["pw_last_set"] = int(users[u].get("pw_last_set", 0))
		users[u]["failed_logons"] = int(users[u].get("failed_logons", 0))
		users[u]["last_logon_day"] = int(users[u].get("last_logon_day", 0))
