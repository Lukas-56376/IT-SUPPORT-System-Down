class_name TicketWorld
extends RefCounted
## Glue between tickets and the simulation:
##  - apply_setup():  makes the world state match a new ticket (lock account,
##                    break a PC, stop a service ...)
##  - eval_check():   verifies system solutions against the live simulation
##  - resolve_tokens(): fills diagnostic results with live data
##  - apply_effect(): effect of a correct remote/onsite solution
##  - auto_fix():     what an IT colleague does when a ticket is escalated


static func user_of(t: Ticket) -> String:
	if t.context.has("username"):
		return t.context["username"]
	var e := EmployeeManager.get_employee(t.reporter)
	return e.get("username", "")


static func apply_setup(t: Ticket) -> void:
	var user := user_of(t)
	for s in t.tpl.get("setup", []):
		match s["type"]:
			"ad_expire":
				DirectoryManager.sim_expire(user)
			"ad_lock":
				DirectoryManager.sim_lock(user)
			"ad_disable":
				DirectoryManager.sim_disable(user)
			"ad_remove_group":
				DirectoryManager.sim_remove_group(user, t.context.get("group", ""))
			"ad_mfa_off":
				var u := DirectoryManager.get_user(user)
				if not u.is_empty():
					u["mfa"] = false
			"pc_break":
				AssetManager.set_state(t.context.get("host", ""), "broken", s.get("issue", "defect"))
			"pc_malware":
				AssetManager.set_flag(t.context.get("host", ""), "malware", true)
				SecurityManager.add_log(t.context.get("host", ""), "CRIT", "Defender: Bedrohung erkannt, Quarantäne fehlgeschlagen", {"suspicious": true})
			"printer_issue":
				var issue: String = s.get("issue", "jam")
				AssetManager.set_state(t.context.get("printer", ""), issue, issue)
			"display_issue":
				AssetManager.set_state(t.context.get("display", ""), "no_signal", s.get("issue", ""))
			"port_down":
				NetworkManager.set_port(t.context.get("switch", ""), int(t.context.get("port", 0)), false)
			"service_stop":
				ServerManager.crash_service(t.context.get("server", ""), t.context.get("service", ""))
			"server_issue":
				var srv: String = t.context.get("server", "")
				if s.has("fill"):
					var st := ServerManager.get_server(srv)
					st["disk_used"] = maxf(st["disk_used"], st["disk_gb"] * float(s["fill"]))
				ServerManager.inject_issue(srv, s.get("issue", ""))
			"restore_request":
				t.context["restore_id"] = BackupManager.add_restore_request(t.context.get("file", "Dokument.docx"), t.context.get("server", "FS01"))
			"dhcp_exhaust":
				NetworkManager.dhcp["leases"] = NetworkManager.dhcp["pool"]
				NetworkManager.network_changed.emit()


static func eval_check(check: Dictionary, t: Ticket) -> bool:
	var user: String = check.get("user", user_of(t))
	var u := DirectoryManager.get_user(user)
	match check.get("type", ""):
		"ad_password_reset":
			return not u.is_empty() and int(u["pw_last_set"]) >= t.created_min and not u["password_expired"] and not u["locked"]
		"ad_unlocked":
			return not u.is_empty() and not u["locked"]
		"ad_enabled":
			return not u.is_empty() and u["enabled"]
		"ad_disabled":
			return u.is_empty() or not u["enabled"]
		"ad_in_group":
			var g: String = check.get("group", t.context.get("group", ""))
			return not u.is_empty() and g in u["groups"]
		"ad_mfa_enabled":
			return not u.is_empty() and u["mfa"]
		"ad_user_exists":
			var nu := DirectoryManager.get_user(t.context.get("newuser", ""))
			if nu.is_empty() or not nu["enabled"]:
				return false
			if nu["department"] != t.context.get("newdept_key", ""):
				return false
			for g in EmployeeManager.departments.get(t.context.get("newdept_key", ""), {}).get("groups", []):
				if not g in nu["groups"]:
					return false
			return true
		"service_running":
			return ServerManager.is_service_available(t.context.get("server", ""), t.context.get("service", ""))
		"server_online":
			return ServerManager.is_operational(t.context.get("server", ""))
		"server_disk_ok":
			return ServerManager.disk_pct(t.context.get("server", "")) < float(check.get("max", 85)) and not ServerManager.has_issue(t.context.get("server", ""), "disk_filling")
		"server_cpu_ok":
			var srv: String = t.context.get("server", "")
			return not ServerManager.has_issue(srv, "cpu_runaway") and ServerManager.get_server(srv).get("cpu", 100) < 85 and ServerManager.is_online(srv)
		"dhcp_ok":
			return NetworkManager.dhcp_ok()
		"network_device_up":
			return NetworkManager.device_up(t.context.get("device", ""))
		"internet_ok":
			return NetworkManager.internet_ok()
		"file_restored":
			return BackupManager.is_restored(int(t.context.get("restore_id", -1)))
		"backup_ok":
			return BackupManager.backup_ok(t.context.get("server", ""))
		"cooling_ok":
			return ServerManager.cooling_ok
	return false


## Checks run when resolving a ticket: every "setup" that broke something
## must be repaired.
static func world_fixed(t: Ticket) -> bool:
	for s in t.tpl.get("setup", []):
		match s["type"]:
			"pc_break":
				if AssetManager.get_asset(t.context.get("host", "")).get("state", "ok") != "ok":
					return false
			"pc_malware":
				if AssetManager.get_asset(t.context.get("host", "")).get("malware", false):
					return false
			"printer_issue":
				if AssetManager.get_asset(t.context.get("printer", "")).get("state", "ok") != "ok":
					return false
			"display_issue":
				if AssetManager.get_asset(t.context.get("display", "")).get("state", "ok") != "ok":
					return false
			"port_down":
				if NetworkManager.port_down(t.context.get("switch", ""), int(t.context.get("port", 0))):
					return false
	return true


static func apply_effect(effect: String, t: Ticket) -> void:
	match effect:
		"pc_fix":
			AssetManager.set_state(t.context.get("host", ""), "ok", "")
		"printer_fix":
			var p: String = t.context.get("printer", "")
			AssetManager.set_state(p, "ok", "")
			if AssetManager.get_asset(p).has("toner"):
				var a := AssetManager.get_asset(p)
				if a["toner"] < 30:
					a["toner"] = 100
			AudioManager.play("printer", -6.0)
		"display_fix":
			AssetManager.set_state(t.context.get("display", ""), "ok", "")
		"port_up":
			NetworkManager.set_port(t.context.get("switch", ""), int(t.context.get("port", 0)), true)
		"malware_clean":
			AssetManager.set_flag(t.context.get("host", ""), "malware", false)
			SecurityManager.add_log(t.context.get("host", ""), "INFO", "Virenscan: Bedrohung entfernt", {})


static func auto_fix(t: Ticket) -> void:
	for sol in t.tpl.get("solutions", []):
		if not sol["correct"]:
			continue
		if sol["mode"] == "system":
			_force(sol.get("check", {}), t)
		else:
			apply_effect(sol.get("effect", "none"), t)
	# make sure setups are repaired
	for s in t.tpl.get("setup", []):
		match s["type"]:
			"pc_break": apply_effect("pc_fix", t)
			"pc_malware": apply_effect("malware_clean", t)
			"printer_issue": apply_effect("printer_fix", t)
			"display_issue": apply_effect("display_fix", t)
			"port_down": apply_effect("port_up", t)


static func _force(check: Dictionary, t: Ticket) -> void:
	var user: String = check.get("user", user_of(t))
	var u := DirectoryManager.get_user(user)
	var srv: String = t.context.get("server", "")
	match check.get("type", ""):
		"ad_password_reset":
			if not u.is_empty():
				u["password_expired"] = false
				u["locked"] = false
				u["pw_last_set"] = TimeManager.get_abs_minute()
				u["compromised"] = false
		"ad_unlocked":
			if not u.is_empty():
				u["locked"] = false
		"ad_enabled":
			if not u.is_empty():
				u["enabled"] = true
		"ad_disabled":
			if not u.is_empty():
				u["enabled"] = false
		"ad_in_group":
			var g: String = check.get("group", t.context.get("group", ""))
			if not u.is_empty() and not g in u["groups"]:
				u["groups"].append(g)
		"ad_mfa_enabled":
			if not u.is_empty():
				u["mfa"] = true
		"ad_user_exists":
			var nu: String = t.context.get("newuser", "")
			if DirectoryManager.get_user(nu).is_empty():
				var emp := EmployeeManager.get_employee(t.context.get("new_id", ""))
				if not emp.is_empty():
					DirectoryManager.create_user_internal(emp)
		"service_running", "server_online":
			var s := ServerManager.get_server(srv)
			if s.is_empty():
				return
			for issue in ["hw_psu"]:
				if ServerManager.has_issue(srv, issue):
					ServerManager.repair_hardware(srv, "psu")
			if s["power"] == "off":
				ServerManager.start_server(srv)
				s["power"] = "on"
			for svc in s["services"]:
				s["services"][svc] = "running"
		"server_disk_ok":
			ServerManager.cleanup_disk(srv)
		"server_cpu_ok":
			var st := ServerManager.get_server(srv)
			for i in st.get("issues", []):
				if i["type"] == "cpu_runaway":
					ServerManager.kill_process(srv, int(i["pid"]))
					break
		"dhcp_ok":
			NetworkManager.cleanup_leases()
			if not NetworkManager.dhcp_ok():
				NetworkManager.expand_dhcp_pool()
		"network_device_up", "internet_ok":
			for id in NetworkManager.devices:
				var d: Dictionary = NetworkManager.devices[id]
				if d["status"] != "up":
					d["issue"] = ""
					d["status"] = "up"
			NetworkManager.resolve_isp()
		"file_restored":
			for r in BackupManager.restore_requests:
				if int(r["id"]) == int(t.context.get("restore_id", -1)):
					r["done"] = true
		"backup_ok":
			var job: Dictionary = BackupManager.jobs.get(srv, {})
			if not job.is_empty():
				job["last_status"] = "success"
				job["reason"] = ""
		"cooling_ok":
			ServerManager.set_cooling(true)
	DirectoryManager.directory_changed.emit()


static func resolve_tokens(text: String, t: Ticket) -> String:
	var out := t.fill(text)
	if not "{" in out:
		return out
	var user := user_of(t)
	var u := DirectoryManager.get_user(user)
	if "{ad_status}" in out:
		out = out.replace("{ad_status}", _ad_status(u, user))
	if "{ad_status_x}" in out:
		out = out.replace("{ad_status_x}", _ad_status(DirectoryManager.get_user("praktikant.alt"), "praktikant.alt"))
	if "{groups}" in out:
		out = out.replace("{groups}", ", ".join(u.get("groups", [])) if not u.is_empty() else "Benutzer nicht gefunden")
	if "{login_test}" in out:
		var r := DirectoryManager.can_login(user)
		out = out.replace("{login_test}", "Anmeldeversuch als %s: %s" % [user, r[1]])
	if "{ping_host}" in out:
		out = out.replace("{ping_host}", _ping_text(t.context.get("host", "")))
	if "{ping_server}" in out:
		out = out.replace("{ping_server}", _ping_text(t.context.get("server", "")))
	if "{ping_external}" in out:
		out = out.replace("{ping_external}", _ping_text("8.8.8.8"))
	if "{port_status}" in out:
		var sw: String = t.context.get("switch", "")
		var port := int(t.context.get("port", 0))
		var up := not NetworkManager.port_down(sw, port) and NetworkManager.reachable_from_core(sw)
		out = out.replace("{port_status}", "%s Port %d (%s): %s" % [sw, port, t.context.get("host", ""), "Link UP, 1 Gbit/s" if up else "Link DOWN - kein Signal"])
	if "{server_status}" in out:
		out = out.replace("{server_status}", server_status_text(t.context.get("server", "")))
	if "{service_status}" in out:
		var srv: String = t.context.get("server", "")
		var svc: String = t.context.get("service", "")
		var s := ServerManager.get_server(srv)
		var st := "Server offline" if s.is_empty() or s["power"] != "on" else "Dienst '%s': %s" % [svc, s["services"].get(svc, "?")]
		out = out.replace("{service_status}", "%s - %s" % [srv, st])
	if "{top_process}" in out:
		var s2 := ServerManager.get_server(t.context.get("server", ""))
		var top := {}
		for p in s2.get("processes", []):
			if top.is_empty() or p["cpu"] > top["cpu"]:
				top = p
		out = out.replace("{top_process}", "Top-Prozess: %s (PID %d) mit %d%% CPU" % [top.get("name", "-"), int(top.get("pid", 0)), int(top.get("cpu", 0))] if not top.is_empty() else "Keine Daten")
	if "{printer_status}" in out:
		out = out.replace("{printer_status}", printer_status_text(t.context.get("printer", "")))
	if "{dhcp_status}" in out:
		var d := NetworkManager.dhcp
		out = out.replace("{dhcp_status}", "Bereich %s: %d von %d Adressen vergeben, Lease-Dauer %d h, DHCP-Dienst: %s" % [d["scope"], d["leases"], d["pool"], d["lease_hours"], "läuft" if ServerManager.is_service_available("DC01", "DHCP") else "NICHT VERFÜGBAR"])
	if "{net_status}" in out:
		var parts := []
		for id in ["RT01", "FW01", "SW-CORE"]:
			var dev := NetworkManager.get_device(id)
			parts.append("%s: %s%s" % [id, dev["status"], (" (%s)" % NetworkManager.ISSUE_TEXT.get(dev["issue"], dev["issue"])) if dev["issue"] != "" else ""])
		parts.append("ISP: %s" % ("Störung" if NetworkManager.isp_outage else "OK"))
		out = out.replace("{net_status}", " | ".join(parts))
	if "{device_status}" in out:
		var dev2 := NetworkManager.get_device(t.context.get("device", ""))
		out = out.replace("{device_status}", "%s: Status %s %s" % [dev2.get("name", "?"), dev2.get("status", "?"), NetworkManager.ISSUE_TEXT.get(dev2.get("issue", ""), "")])
	if "{backup_status}" in out:
		var job: Dictionary = BackupManager.jobs.get(t.context.get("server", "FS01"), {})
		var txt := "Kein Job"
		if not job.is_empty():
			txt = "Job %s: letzter Lauf Tag %d - %s%s" % [job["server"], job["last_day"], job["last_status"].to_upper(),
				(" - " + BackupManager.FAIL_TEXT.get(job["reason"], job["reason"])) if job["reason"] != "" else ""]
		out = out.replace("{backup_status}", txt)
	return out


static func _ad_status(u: Dictionary, user: String) -> String:
	if u.is_empty():
		return "Benutzer %s existiert nicht im Active Directory." % user
	var days := (TimeManager.get_abs_minute() - int(u["pw_last_set"])) / 1440
	return "Konto %s: aktiviert=%s | gesperrt=%s | Passwort abgelaufen=%s | Passwort zuletzt gesetzt vor %d Tagen | MFA=%s | Fehlversuche=%d" % [
		user, "Ja" if u["enabled"] else "NEIN", "JA" if u["locked"] else "Nein",
		"JA" if u["password_expired"] else "Nein", days, "Ja" if u["mfa"] else "Nein", int(u["failed_logons"])]


static func _ping_text(host: String) -> String:
	var r := NetworkManager.ping(host)
	if r["ok"]:
		return "Ping %s [%s]: Antwort in %d ms (4/4 Pakete)" % [host, r.get("ip", ""), r["ms"]]
	return "Ping %s: %s (0/4 Pakete)" % [host, r["reason"]]


static func server_status_text(id: String) -> String:
	var s := ServerManager.get_server(id)
	if s.is_empty():
		return "Server unbekannt"
	if s["power"] != "on":
		var why := ""
		if ServerManager.has_issue(id, "hw_psu"):
			why = " - Hardwarefehler gemeldet (Stromversorgung)"
		return "%s: AUSGESCHALTET (%s)%s" % [id, s["power"], why]
	var svcs := []
	for k in s["services"]:
		svcs.append("%s=%s" % [k, s["services"][k]])
	return "%s: CPU %d%% | RAM %d%% | Disk %d%% | %.0f °C | Dienste: %s" % [id, int(s["cpu"]), int(s["ram"]), int(ServerManager.disk_pct(id)), s["temp"], ", ".join(svcs)]


static func printer_status_text(id: String) -> String:
	var a := AssetManager.get_asset(id)
	if a.is_empty():
		return "Drucker unbekannt"
	match a["state"]:
		"ok": return "%s: Bereit. Toner %d%%." % [id, a.get("toner", 0)]
		"jam": return "%s: FEHLER - Papierstau in Fach 2 / Fixiereinheit." % id
		"toner": return "%s: Toner fast leer (3%%). Druckqualität eingeschränkt." % id
		"queue": return "%s: Bereit - aber keine Aufträge vom Server empfangen." % id
		"driver": return "%s: Bereit. Empfängt Daten im unbekannten Format." % id
		"hw_defect": return "%s: SERVICEFEHLER C6000 - Fixiereinheit defekt. Techniker erforderlich." % id
	return "%s: %s" % [id, a["state"]]
