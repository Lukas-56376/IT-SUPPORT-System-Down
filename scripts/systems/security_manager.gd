extends Node
## Defensive cybersecurity simulation: central log store, security alerts,
## incident response workflow, firewall rules, connection monitoring,
## patch management and endpoint (malware) handling.
## Everything happens inside the game - no real network activity.

signal logs_changed
signal alerts_changed
signal incidents_changed
signal firewall_changed
signal patches_changed
signal endpoints_changed

const LOG_CAP := 500
const STAGES := ["detect", "classify", "contain", "eradicate", "recover", "document", "closed"]
const STAGE_NAMES := {
	"detect": "Erkennung", "classify": "Klassifizierung", "contain": "Eindämmung",
	"eradicate": "Beseitigung", "recover": "Wiederherstellung", "document": "Dokumentation", "closed": "Abgeschlossen",
}
const CLASSIFICATIONS := ["Malware", "Ransomware", "Brute-Force-Angriff", "Kompromittiertes Konto", "Datenabfluss", "Phishing", "Fehlalarm"]
const TYPE_CLASS := {
	"malware": "Malware", "ransomware": "Ransomware", "bruteforce": "Brute-Force-Angriff",
	"compromised": "Kompromittiertes Konto", "exfiltration": "Datenabfluss",
}
const BAD_IPS := ["185.220.101.47", "45.155.205.233", "91.240.118.172", "194.26.192.64", "103.75.190.12"]
const GOOD_DESTS := [
	["13.107.42.14", "Microsoft 365", 443, "IE"], ["140.82.121.4", "github.com", 443, "DE"],
	["142.250.185.78", "google.com", 443, "DE"], ["52.97.146.162", "outlook.office365.com", 443, "NL"],
	["104.18.32.7", "cdn.cloudflare.net", 443, "DE"], ["23.55.124.7", "windowsupdate.com", 443, "DE"],
	["35.186.224.25", "salesforce.com", 443, "US"], ["151.101.1.69", "stackoverflow.com", 443, "US"],
]

var logs: Array = []
var alerts: Array = []
var incidents: Array = []
var firewall_rules: Array = []
var connections: Array = []
var patches: Array = []
var scanning := {}           # host -> minutes left
var audit_done := false
var _log_id := 1
var _alert_id := 1
var _incident_id := 1
var _rule_id := 1
var _conn_id := 1


func reset_state() -> void:
	logs.clear()
	alerts.clear()
	incidents.clear()
	connections.clear()
	scanning.clear()
	audit_done = false
	_log_id = 1
	_alert_id = 1
	_incident_id = 1
	_rule_id = 1
	_conn_id = 1
	firewall_rules.clear()
	_add_rule("Web ausgehend", "allow", "out", "LAN", "ANY", "80,443", false)
	_add_rule("DNS ausgehend", "allow", "out", "DC01", "ANY", "53", false)
	_add_rule("Mail eingehend", "allow", "in", "ANY", "MAIL01", "25", false)
	_add_rule("Kundenportal", "allow", "in", "ANY", "WEB01", "443", false)
	_add_rule("VPN-Zugang", "allow", "in", "ANY", "FW01", "1194", false)
	_add_rule("TEMP Fernwartung Dienstleister", "allow", "in", "ANY", "APP01", "3389", true)
	_add_rule("SMB extern (Altlast)", "allow", "in", "ANY", "FS01", "445", true)
	_add_rule("Standard: alles eingehend blockieren", "deny", "in", "ANY", "ANY", "ANY", false)
	patches.clear()
	_generate_patches(false)
	_refresh_connections()


# --------------------------------------------------------------------------
# Logs
# --------------------------------------------------------------------------
func add_log(source: String, level: String, msg: String, extra: Dictionary) -> void:
	var entry := {"id": _log_id, "t": TimeManager.get_abs_minute(), "source": source, "level": level,
		"msg": msg, "ip": extra.get("ip", ""), "user": extra.get("user", ""),
		"suspicious": extra.get("suspicious", false), "tag": extra.get("tag", "")}
	_log_id += 1
	logs.append(entry)
	while logs.size() > LOG_CAP:
		logs.pop_front()
	logs_changed.emit()


func filter_logs(source: String, level: String, text: String) -> Array:
	var res := []
	text = text.to_lower()
	for i in range(logs.size() - 1, -1, -1):
		var l: Dictionary = logs[i]
		if source != "" and source != "ALLE" and l["source"] != source:
			continue
		if level != "" and level != "ALLE" and l["level"] != level:
			continue
		if text != "" and not (text in l["msg"].to_lower() or text in l["ip"] or text in l["user"].to_lower()):
			continue
		res.append(l)
		if res.size() >= 250:
			break
	return res


func get_log(id: int) -> Dictionary:
	for l in logs:
		if int(l["id"]) == id:
			return l
	return {}


# --------------------------------------------------------------------------
# Alerts
# --------------------------------------------------------------------------
func raise_alert(severity: String, source: String, title: String, desc: String, incident_id := 0) -> Dictionary:
	var a := {"id": _alert_id, "t": TimeManager.get_abs_minute(), "severity": severity, "source": source,
		"title": title, "desc": desc, "status": "new", "incident": incident_id}
	_alert_id += 1
	alerts.append(a)
	if ProgressionManager.has_app("security_center"):
		AudioManager.play("alarm", -8.0)
		GameManager.notify("SECURITY ALERT [%s]: %s" % [severity, title], "security")
	alerts_changed.emit()
	return a


func set_alert_status(id: int, status: String) -> void:
	for a in alerts:
		if int(a["id"]) == id:
			if status == "resolved" and a["status"] != "resolved" and int(a["incident"]) == 0:
				ProgressionManager.add_xp(8, "Alert bearbeitet")
			a["status"] = status
	alerts_changed.emit()


func open_alerts() -> Array:
	var res := []
	for a in alerts:
		if a["status"] != "resolved":
			res.append(a)
	return res


# --------------------------------------------------------------------------
# Incidents
# --------------------------------------------------------------------------
func create_incident(type: String, title: String, severity: String, data: Dictionary) -> Dictionary:
	var inc := {"id": _incident_id, "type": type, "title": title, "severity": severity,
		"hosts": data.get("hosts", []), "user": data.get("user", ""), "ip": data.get("ip", ""),
		"server": data.get("server", ""), "campaign": int(data.get("campaign", 0)),
		"stage": 1, "classification": "", "wrong": 0, "evidence": [], "timeline": [],
		"created": TimeManager.get_abs_minute(), "closed": 0, "restored": false}
	_incident_id += 1
	incidents.append(inc)
	_timeline(inc, "Vorfall erkannt: %s" % title)
	var a := raise_alert(severity, data.get("source", "SOC"), title, data.get("desc", title), inc["id"])
	a["status"] = "acknowledged"
	GameManager.stat("incidents")
	if not ProgressionManager.has_app("security_center"):
		# before the player is a security analyst the IT lead handles incidents
		TicketManager.create_security_escalation(inc)
	incidents_changed.emit()
	return inc


func get_incident(id: int) -> Dictionary:
	for i in incidents:
		if int(i["id"]) == id:
			return i
	return {}


func open_incidents() -> Array:
	var res := []
	for i in incidents:
		if STAGES[int(i["stage"])] != "closed":
			res.append(i)
	return res


func _timeline(inc: Dictionary, text: String) -> void:
	inc["timeline"].append({"t": TimeManager.get_abs_minute(), "text": text})


func stage_name(inc: Dictionary) -> String:
	return STAGE_NAMES[STAGES[int(inc["stage"])]]


func classify_incident(id: int, classification: String) -> String:
	var inc := get_incident(id)
	if inc.is_empty() or STAGES[int(inc["stage"])] != "classify":
		return "Vorfall ist nicht in der Klassifizierungsphase."
	if classification == TYPE_CLASS.get(inc["type"], ""):
		inc["classification"] = classification
		inc["stage"] = int(inc["stage"]) + 1
		_timeline(inc, "Klassifiziert als: %s" % classification)
		incidents_changed.emit()
		return ""
	inc["wrong"] = int(inc["wrong"]) + 1
	_timeline(inc, "Fehlklassifizierung: %s" % classification)
	incidents_changed.emit()
	var hint := ""
	if int(inc["wrong"]) >= 2:
		hint = " Tipp: " + _class_hint(inc["type"])
	return "Die Klassifizierung passt nicht zu den Beweisen.%s" % hint


func _class_hint(type: String) -> String:
	match type:
		"malware": return "Ein Endpoint zeigt Schadcode-Aktivität."
		"ransomware": return "Dateien werden verschlüsselt, es gibt eine Lösegeldforderung."
		"bruteforce": return "Viele fehlgeschlagene Anmeldungen von einer externen IP."
		"compromised": return "Ein gültiges Konto meldet sich von ungewöhnlichen Orten an."
		"exfiltration": return "Große Datenmengen fließen zu einer unbekannten IP."
	return ""


## Checks whether the current stage's goal has been reached.
## Returns [done: bool, description: String]
func stage_status(inc: Dictionary) -> Array:
	var stage: String = STAGES[int(inc["stage"])]
	var hosts: Array = inc["hosts"]
	match stage:
		"classify":
			return [false, "Ordne den Vorfall anhand der Logs und Alerts korrekt ein."]
		"contain":
			match inc["type"]:
				"malware", "ransomware":
					return [_all_hosts(hosts, "isolated", true), "Isoliere alle betroffenen Systeme (Endpoints): %s" % ", ".join(hosts)]
				"bruteforce", "exfiltration":
					return [is_ip_blocked(inc["ip"]), "Blockiere die Angreifer-IP %s in der Firewall." % inc["ip"]]
				"compromised":
					var u := DirectoryManager.get_user(inc["user"])
					var ok: bool = not u.is_empty() and (not u["enabled"] or int(u["pw_last_set"]) >= int(inc["created"]))
					return [ok, "Deaktiviere das Konto %s oder setze das Passwort zurück." % inc["user"]]
		"eradicate":
			match inc["type"]:
				"malware", "ransomware":
					return [_all_hosts(hosts, "malware", false), "Führe auf allen betroffenen Systemen einen Malware-Scan mit Bereinigung durch."]
				"bruteforce":
					var u2 := DirectoryManager.get_user(inc["user"])
					var ok2: bool = not u2.is_empty() and int(u2["pw_last_set"]) >= int(inc["created"]) and u2["mfa"]
					return [ok2, "Setze das Passwort von %s zurück und aktiviere MFA (Active Directory)." % inc["user"]]
				"compromised":
					var camp_ok := true
					if int(inc["campaign"]) > 0:
						camp_ok = MailManager.campaign_neutralized(int(inc["campaign"]))
					var u3 := DirectoryManager.get_user(inc["user"])
					var ok3: bool = camp_ok and not u3.is_empty() and u3["mfa"]
					return [ok3, "Bereinige die Phishing-Mail aus allen Postfächern (Mail Client) und aktiviere MFA für %s." % inc["user"]]
				"exfiltration":
					return [not ServerManager.has_issue(inc["server"], "suspicious"), "Beende den schädlichen Prozess auf %s (Server Manager)." % inc["server"]]
		"recover":
			match inc["type"]:
				"malware":
					return [_all_hosts(hosts, "isolated", false), "Gib die bereinigten Systeme wieder frei."]
				"ransomware":
					return [_all_hosts(hosts, "isolated", false) and inc["restored"], "Stelle FS01 aus dem Backup wieder her und gib die Systeme frei."]
				"bruteforce":
					var u4 := DirectoryManager.get_user(inc["user"])
					return [not u4.is_empty() and u4["enabled"] and not u4["locked"], "Entsperre das Konto %s wieder." % inc["user"]]
				"compromised":
					var u5 := DirectoryManager.get_user(inc["user"])
					return [not u5.is_empty() and u5["enabled"] and int(u5["pw_last_set"]) >= int(inc["created"]), "Aktiviere das Konto %s mit neuem Passwort wieder." % inc["user"]]
				"exfiltration":
					var s := ServerManager.get_server(inc["server"])
					return [not s.is_empty() and s["power"] == "on" and not s["pending_reboot"] and s["security"] == "ok", "Installiere ausstehende Patches auf %s und starte den Server neu." % inc["server"]]
		"document":
			return [inc["evidence"].size() >= 2, "Füge mindestens 2 relevante Log-Einträge als Beweise hinzu (Log-Analyse)."]
	return [false, ""]


func _all_hosts(hosts: Array, flag: String, value: bool) -> bool:
	for h in hosts:
		var a := AssetManager.get_asset(h)
		if a.is_empty():
			continue
		if bool(a.get(flag, false)) != value:
			return false
	return true


func advance_incident(id: int) -> String:
	var inc := get_incident(id)
	if inc.is_empty():
		return "Vorfall nicht gefunden."
	var st := stage_status(inc)
	if not st[0]:
		return "Phase noch nicht abgeschlossen: %s" % st[1]
	inc["stage"] = int(inc["stage"]) + 1
	_timeline(inc, "Phase abgeschlossen → %s" % stage_name(inc))
	if STAGES[int(inc["stage"])] == "closed":
		inc["closed"] = TimeManager.get_abs_minute()
		for a in alerts:
			if int(a["incident"]) == id:
				a["status"] = "resolved"
		var xp := 120 if inc["severity"] == "CRITICAL" else 80
		xp -= int(inc["wrong"]) * 15
		ProgressionManager.add_xp(maxi(xp, 30), "Vorfall abgeschlossen")
		ProgressionManager.add_money(100, "Incident Response")
		GameManager.stat("incidents_closed")
		AudioManager.play("success")
		alerts_changed.emit()
	incidents_changed.emit()
	return ""


func add_evidence(id: int, log_id: int) -> String:
	var inc := get_incident(id)
	var l := get_log(log_id)
	if inc.is_empty() or l.is_empty():
		return "Vorfall oder Log-Eintrag nicht gefunden."
	if log_id in inc["evidence"]:
		return "Bereits als Beweis erfasst."
	if not _relevant(inc, l):
		return "Dieser Eintrag hat keinen Bezug zum Vorfall."
	inc["evidence"].append(log_id)
	_timeline(inc, "Beweis gesichert: %s" % l["msg"])
	incidents_changed.emit()
	return ""


func _relevant(inc: Dictionary, l: Dictionary) -> bool:
	if l["tag"] != "" and l["tag"] == "inc%d" % int(inc["id"]):
		return true
	if inc["ip"] != "" and l["ip"] == inc["ip"]:
		return true
	if inc["user"] != "" and l["user"] == inc["user"] and l["level"] != "INFO":
		return true
	for h in inc["hosts"]:
		if l["source"] == h and l["level"] != "INFO":
			return true
	if inc["server"] != "" and l["source"] == inc["server"] and l["level"] != "INFO":
		return true
	return false


func mark_restored(id: int) -> String:
	var inc := get_incident(id)
	if inc.is_empty():
		return "Vorfall nicht gefunden."
	var err := BackupManager.restore_server("FS01")
	if err == "":
		inc["restored"] = true
		_timeline(inc, "FS01 aus Sicherung wiederhergestellt")
		ServerManager.set_service("FS01", "SMB", "restart")
		incidents_changed.emit()
	return err


# --------------------------------------------------------------------------
# Threat scenarios (triggered by events / mail / world)
# --------------------------------------------------------------------------
func infect_host(host: String, source: String, ransomware := false) -> void:
	var a := AssetManager.get_asset(host)
	if a.is_empty() or a.get("malware", false):
		return
	AssetManager.set_flag(host, "malware", true)
	var tag := "inc%d" % _incident_id
	add_log(host, "CRIT", "Defender: Trojan:Win32/Emotet.RX erkannt in C:\\Users\\Public\\invoice.exe", {"suspicious": true, "tag": tag})
	add_log(host, "WARN", "Ausgehende Verbindung zu %s:443 von powershell.exe" % BAD_IPS[0], {"ip": BAD_IPS[0], "suspicious": true, "tag": tag})
	if ransomware:
		add_log("FS01", "CRIT", "Massenhafte Dateiänderungen: *.docx → *.locked durch %s" % host, {"suspicious": true, "tag": tag})
		ServerManager.crash_service("FS01", "SMB")
		create_incident("ransomware", "Ransomware auf %s - Dateien auf FS01 verschlüsselt" % host, "CRITICAL",
			{"hosts": [host], "source": "EDR", "desc": "Lösegeldforderung (README_DECRYPT.txt) auf Netzlaufwerken gefunden. Quelle: %s" % source})
	else:
		create_incident("malware", "Malware auf %s" % host, "HIGH",
			{"hosts": [host], "source": "Defender", "desc": "Schadsoftware erkannt (Quelle: %s)." % source})
	endpoints_changed.emit()


func start_bruteforce() -> void:
	var candidates := ["f.meier", "j.richter", "s.lange", "h.brandt"]
	var user: String = candidates[randi() % candidates.size()]
	var ip: String = BAD_IPS[randi() % BAD_IPS.size()]
	var tag := "inc%d" % _incident_id
	for i in 6:
		add_log("DC01", "WARN", "Anmeldung fehlgeschlagen für %s von %s (Event 4625)" % [user, ip], {"ip": ip, "user": user, "suspicious": true, "tag": tag})
	add_log("FW01", "WARN", "Hohe Anzahl RDP/VPN-Verbindungsversuche von %s" % ip, {"ip": ip, "suspicious": true, "tag": tag})
	DirectoryManager.sim_lock(user)
	create_incident("bruteforce", "Brute-Force-Angriff auf Konto %s" % user, "HIGH",
		{"user": user, "ip": ip, "source": "SIEM", "desc": "Über 200 fehlgeschlagene Anmeldungen in 10 Minuten."})


func start_exfiltration() -> void:
	var ip: String = BAD_IPS[randi() % BAD_IPS.size()]
	var tag := "inc%d" % _incident_id
	ServerManager.inject_issue("DB01", "suspicious")
	add_log("FW01", "WARN", "DB01 → %s:443 übertrug 4,2 GB in 30 Minuten" % ip, {"ip": ip, "suspicious": true, "tag": tag})
	add_log("DB01", "WARN", "Großer Datenbank-Export durch unbekannten Prozess", {"suspicious": true, "tag": tag})
	connections.append({"id": _conn_id, "src": "DB01", "dst": ip, "name": "unbekannt", "port": 443,
		"bytes": 4200000000, "country": "RU", "malicious": true, "checked": false})
	_conn_id += 1
	create_incident("exfiltration", "Möglicher Datenabfluss von DB01", "CRITICAL",
		{"server": "DB01", "ip": ip, "source": "NetFlow", "desc": "Ungewöhnlich hoher ausgehender Datenverkehr."})


func compromise_account(user: String, campaign: int) -> void:
	DirectoryManager.sim_compromise(user)
	var ip: String = BAD_IPS[randi() % BAD_IPS.size()]
	var tag := "inc%d" % _incident_id
	add_log("MAIL01", "WARN", "Anmeldung %s von %s (Land: NG) - unmöglicher Ortswechsel" % [user, ip], {"ip": ip, "user": user, "suspicious": true, "tag": tag})
	add_log("MAIL01", "WARN", "Neue Weiterleitungsregel für %s an extern erstellt" % user, {"user": user, "suspicious": true, "tag": tag})
	create_incident("compromised", "Konto %s kompromittiert (Phishing)" % user, "HIGH",
		{"user": user, "ip": ip, "campaign": campaign, "source": "Mail-Security", "desc": "Zugangsdaten wurden auf einer Phishing-Seite eingegeben."})


## Used when an IT colleague handles an incident before the player is a
## security analyst: the threat is removed, but nobody earns XP.
func auto_resolve_incident(id: int) -> void:
	var inc := get_incident(id)
	if inc.is_empty():
		return
	for h in inc["hosts"]:
		AssetManager.set_flag(h, "malware", false)
		AssetManager.set_flag(h, "isolated", false)
	if inc["ip"] != "" and not is_ip_blocked(inc["ip"]):
		_add_rule("Block %s" % inc["ip"], "deny", "both", inc["ip"], "ANY", "ANY", false, true)
	if inc["user"] != "":
		var u := DirectoryManager.get_user(inc["user"])
		if not u.is_empty():
			u["locked"] = false
			u["enabled"] = true
			u["compromised"] = false
			u["mfa"] = true
			u["pw_last_set"] = TimeManager.get_abs_minute()
	if inc["server"] != "":
		var s := ServerManager.get_server(inc["server"])
		for i in s.get("issues", []).duplicate():
			if i["type"] == "suspicious":
				ServerManager.kill_process(inc["server"], int(i["pid"]))
	if inc["type"] == "ransomware":
		ServerManager.set_service("FS01", "SMB", "restart")
	if int(inc["campaign"]) > 0:
		var c := MailManager.get_campaign(int(inc["campaign"]))
		if not c.is_empty():
			c["neutralized"] = true
			if not c["domain"] in MailManager.blocked_domains:
				MailManager.blocked_domains.append(c["domain"])
	inc["stage"] = STAGES.size() - 1
	inc["closed"] = TimeManager.get_abs_minute()
	_timeline(inc, "Durch Ralf Zimmermann abgeschlossen")
	for a in alerts:
		if int(a["incident"]) == id:
			a["status"] = "resolved"
	endpoints_changed.emit()
	firewall_changed.emit()
	alerts_changed.emit()
	incidents_changed.emit()


func on_malicious_process_killed(server: String, pname: String) -> void:
	add_log(server, "INFO", "Schädlicher Prozess %s beendet" % pname, {})


# --------------------------------------------------------------------------
# Endpoints
# --------------------------------------------------------------------------
func isolate(host: String) -> String:
	var a := AssetManager.get_asset(host)
	if a.is_empty():
		return "Gerät nicht gefunden."
	AssetManager.set_flag(host, "isolated", true)
	add_log(host, "INFO", "Gerät per EDR vom Netzwerk isoliert", {})
	endpoints_changed.emit()
	return ""


func release(host: String) -> String:
	var a := AssetManager.get_asset(host)
	if a.is_empty():
		return "Gerät nicht gefunden."
	if a.get("malware", false):
		return "Das Gerät ist noch infiziert - erst bereinigen!"
	AssetManager.set_flag(host, "isolated", false)
	add_log(host, "INFO", "Netzwerkisolation aufgehoben", {})
	endpoints_changed.emit()
	return ""


func scan(host: String) -> String:
	if scanning.has(host):
		return "Scan läuft bereits."
	scanning[host] = 3
	endpoints_changed.emit()
	return ""


func _finish_scan(host: String) -> void:
	var a := AssetManager.get_asset(host)
	if a.is_empty():
		return
	if a.get("malware", false):
		AssetManager.set_flag(host, "malware", false)
		add_log(host, "INFO", "Malware-Scan: 3 Bedrohungen entfernt", {})
		GameManager.notify("%s bereinigt." % host, "success")
	else:
		add_log(host, "INFO", "Malware-Scan: keine Bedrohungen gefunden", {})
		GameManager.notify("%s: keine Bedrohungen gefunden." % host, "info")
	endpoints_changed.emit()


# --------------------------------------------------------------------------
# Firewall
# --------------------------------------------------------------------------
func _add_rule(rname: String, action: String, direction: String, src: String, dst: String, port: String, risky: bool, top := false) -> Dictionary:
	var r := {"id": _rule_id, "name": rname, "action": action, "direction": direction, "src": src,
		"dst": dst, "port": port, "enabled": true, "risky": risky}
	_rule_id += 1
	if top:
		firewall_rules.insert(0, r)
	else:
		firewall_rules.append(r)
	return r


func add_rule(rname: String, action: String, direction: String, src: String, dst: String, port: String) -> String:
	if rname.strip_edges() == "":
		return "Bitte einen Regelnamen angeben."
	var risky := action == "allow" and direction == "in" and src == "ANY" and port in ["3389", "445", "22", "ANY", "23"]
	_add_rule(rname, action, direction, src if src != "" else "ANY", dst if dst != "" else "ANY", port if port != "" else "ANY", risky, action == "deny")
	add_log("FW01", "INFO", "Firewall-Regel hinzugefügt: %s" % rname, {})
	firewall_changed.emit()
	return ""


func toggle_rule(id: int) -> void:
	for r in firewall_rules:
		if int(r["id"]) == id:
			r["enabled"] = not r["enabled"]
			add_log("FW01", "INFO", "Regel '%s' %s" % [r["name"], "aktiviert" if r["enabled"] else "deaktiviert"], {})
			if not r["enabled"] and r["risky"]:
				ProgressionManager.add_xp(20, "Riskante Firewall-Regel entschärft")
	firewall_changed.emit()


func delete_rule(id: int) -> void:
	for i in firewall_rules.size():
		if int(firewall_rules[i]["id"]) == id:
			var r: Dictionary = firewall_rules[i]
			if r["risky"] and r["enabled"]:
				ProgressionManager.add_xp(20, "Riskante Firewall-Regel entfernt")
			firewall_rules.remove_at(i)
			add_log("FW01", "INFO", "Regel '%s' gelöscht" % r["name"], {})
			break
	firewall_changed.emit()


func block_ip(ip: String) -> String:
	if ip.strip_edges() == "":
		return "Keine IP angegeben."
	if is_ip_blocked(ip):
		return "IP ist bereits blockiert."
	_add_rule("Block %s" % ip, "deny", "both", ip, "ANY", "ANY", false, true)
	add_log("FW01", "INFO", "IP %s blockiert" % ip, {"ip": ip})
	var good := false
	for g in GOOD_DESTS:
		if g[0] == ip:
			good = true
	if good:
		GameManager.notify("Achtung: %s ist ein legitimer Dienst! Mitarbeiter melden Störungen." % ip, "warning")
		for id in EmployeeManager.staff_ids().slice(0, 4):
			EmployeeManager.change_satisfaction(id, -4.0)
	elif ip in BAD_IPS:
		ProgressionManager.add_xp(15, "Bösartige IP blockiert")
	firewall_changed.emit()
	return ""


func is_ip_blocked(ip: String) -> bool:
	for r in firewall_rules:
		if r["enabled"] and r["action"] == "deny" and r["src"] == ip:
			return true
	return false


func firewall_allows(direction: String, dst: String, port: String) -> bool:
	for r in firewall_rules:
		if not r["enabled"]:
			continue
		if r["direction"] != direction and r["direction"] != "both":
			continue
		if r["src"] != "ANY" and r["src"] != "LAN" and r["src"].is_valid_ip_address():
			continue
		if r["dst"] != "ANY" and r["dst"] != dst:
			continue
		if r["port"] != "ANY" and not port in r["port"].split(","):
			continue
		return r["action"] == "allow"
	return false


func risky_rules() -> Array:
	var res := []
	for r in firewall_rules:
		if r["risky"] and r["enabled"]:
			res.append(r)
	return res


func run_audit() -> Array:
	audit_done = true
	firewall_changed.emit()
	return risky_rules()


# --------------------------------------------------------------------------
# Connections
# --------------------------------------------------------------------------
func _refresh_connections() -> void:
	var keep := []
	for c in connections:
		if c["malicious"] and not is_ip_blocked(c["dst"]):
			keep.append(c)
	connections = keep
	var pcs := AssetManager.pcs()
	for i in 9:
		var g: Array = GOOD_DESTS[randi() % GOOD_DESTS.size()]
		var src: String = pcs[randi() % pcs.size()] if not pcs.is_empty() else "PC-IT-01"
		connections.append({"id": _conn_id, "src": src, "dst": g[0], "name": g[1], "port": g[2],
			"bytes": randi_range(20000, 9000000), "country": g[3], "malicious": false, "checked": false})
		_conn_id += 1
	for h in AssetManager.infected_hosts():
		if AssetManager.get_asset(h).get("isolated", false):
			continue
		var ip: String = BAD_IPS[0]
		if is_ip_blocked(ip):
			continue
		connections.append({"id": _conn_id, "src": h, "dst": ip, "name": "unbekannt", "port": 4444,
			"bytes": randi_range(3000, 60000), "country": "??", "malicious": true, "checked": false})
		_conn_id += 1
	connections.shuffle()


func check_reputation(conn_id: int) -> Dictionary:
	for c in connections:
		if int(c["id"]) == conn_id:
			c["checked"] = true
			firewall_changed.emit()
			return c
	return {}


# --------------------------------------------------------------------------
# Patches
# --------------------------------------------------------------------------
func _generate_patches(new_batch: bool) -> void:
	var batch := [
		{"cve": "CVE-2024-43451", "title": "Windows Server Kumulatives Update", "severity": "CRITICAL", "cvss": 9.8,
			"targets": ["DC01", "FS01", "DB01", "APP01", "PRT01"]},
		{"cve": "CVE-2024-6387", "title": "OpenSSH Sicherheitsupdate (regreSSHion)", "severity": "HIGH", "cvss": 8.1,
			"targets": ["MAIL01", "WEB01", "MON01", "BKP01"]},
		{"cve": "CVE-2024-7971", "title": "Browser-Update Clients", "severity": "MEDIUM", "cvss": 6.5,
			"targets": ["clients"]},
		{"cve": "CVE-2024-3400", "title": "Firewall-Firmware (VPN-Lücke)", "severity": "CRITICAL", "cvss": 10.0,
			"targets": ["FW01"]},
	]
	if new_batch:
		batch = [
			{"cve": "CVE-2025-%04d" % randi_range(1000, 9999), "title": "Monatliches Sicherheitsupdate Windows", "severity": "HIGH", "cvss": 8.8,
				"targets": ["DC01", "FS01", "DB01", "APP01", "PRT01"]},
			{"cve": "CVE-2025-%04d" % randi_range(1000, 9999), "title": "Office-Sicherheitsupdate Clients", "severity": "HIGH", "cvss": 7.8,
				"targets": ["clients"]},
		]
	for b in batch:
		var p: Dictionary = b.duplicate(true)
		p["id"] = "%s-%d" % [p["cve"], patches.size()]
		p["status"] = {}
		for t in p["targets"]:
			p["status"][t] = "pending"
		patches.append(p)
	patches_changed.emit()


func deploy_patch(patch_id: String) -> String:
	for p in patches:
		if p["id"] != patch_id:
			continue
		for t in p["targets"]:
			if p["status"][t] != "pending":
				continue
			if t == "clients":
				p["status"][t] = "deploying"
				p["deploy_left"] = 5
			elif t == "FW01":
				var err := NetworkManager.update_firmware("FW01")
				if err != "":
					return err
				p["status"][t] = "installed"
			elif ServerManager.servers.has(t):
				if ServerManager.is_online(t):
					ServerManager.set_pending_reboot(t)
					p["status"][t] = "reboot"
		add_log("MON01", "INFO", "Patch %s wird verteilt" % p["cve"], {})
		patches_changed.emit()
		return ""
	return "Patch nicht gefunden."


func patch_progress(p: Dictionary) -> Array:
	var done := 0
	for t in p["targets"]:
		if p["status"][t] == "installed":
			done += 1
	return [done, p["targets"].size()]


func unpatched_critical() -> int:
	var n := 0
	for p in patches:
		if p["severity"] == "CRITICAL":
			var pr := patch_progress(p)
			if pr[0] < pr[1]:
				n += 1
	return n


func _update_patch_states() -> void:
	var changed := false
	for p in patches:
		for t in p["targets"]:
			var st: String = p["status"][t]
			if st == "reboot" and ServerManager.servers.has(t):
				var s := ServerManager.get_server(t)
				if s["power"] == "on" and not s["pending_reboot"]:
					p["status"][t] = "installed"
					changed = true
			elif st == "deploying" and t == "clients":
				p["deploy_left"] = int(p.get("deploy_left", 0)) - 1
				if p["deploy_left"] <= 0:
					p["status"][t] = "installed"
					for h in AssetManager.pcs():
						AssetManager.set_flag(h, "patched", true)
					changed = true
		if changed:
			var pr := patch_progress(p)
			if pr[0] == pr[1] and not p.get("rewarded", false):
				p["rewarded"] = true
				ProgressionManager.add_xp(40 if p["severity"] == "CRITICAL" else 25, "Patch %s vollständig" % p["cve"])
	if changed:
		patches_changed.emit()


func security_score() -> int:
	var score := 100
	score -= DirectoryManager.get_findings().size() * 4
	score -= risky_rules().size() * 8
	score -= unpatched_critical() * 10
	score -= open_incidents().size() * 12
	score -= AssetManager.infected_hosts().size() * 6
	return clampi(score, 0, 100)


# --------------------------------------------------------------------------
# Ticks
# --------------------------------------------------------------------------
func on_minute() -> void:
	for h in scanning.keys():
		scanning[h] -= 1
		if scanning[h] <= 0:
			scanning.erase(h)
			_finish_scan(h)
	_update_patch_states()
	if TimeManager.get_abs_minute() % 5 == 0:
		_refresh_connections()
		firewall_changed.emit()


func on_hour() -> void:
	# malware spreads laterally unless EDR is installed or hosts are isolated
	if not ProgressionManager.has_upgrade("edr"):
		for h in AssetManager.infected_hosts():
			var a := AssetManager.get_asset(h)
			if a.get("isolated", false) or randf() > 0.25:
				continue
			for other in NetworkManager.clients_on(a["switch"]):
				var oa := AssetManager.get_asset(other)
				if oa["type"] in ["pc", "laptop"] and not oa.get("malware", false) and oa["owner"] != "player" and randf() < 0.5:
					AssetManager.set_flag(other, "malware", true)
					add_log(other, "CRIT", "Malware-Ausbreitung von %s erkannt (SMB-Lateral-Movement)" % h, {"suspicious": true})
					for inc in open_incidents():
						if h in inc["hosts"] and not other in inc["hosts"]:
							inc["hosts"].append(other)
							_timeline(inc, "Ausbreitung auf %s!" % other)
					GameManager.notify("Malware hat sich auf %s ausgebreitet!" % other, "security")
					break
	else:
		for h in AssetManager.infected_hosts():
			if not AssetManager.get_asset(h).get("isolated", false):
				isolate(h)
	# exposed services attract attacks
	if ProgressionManager.level >= 4 and TimeManager.is_work_hours():
		var risk := risky_rules().size() * 0.04 + unpatched_critical() * 0.02
		if randf() < risk and open_incidents().size() < 2:
			start_bruteforce()
	incidents_changed.emit()


func on_day_start(day: int) -> void:
	if day > 1 and day % 5 == 2:
		_generate_patches(true)
		GameManager.notify("Patch-Day: Neue Sicherheitsupdates sind verfügbar.", "security")


func to_dict() -> Dictionary:
	return {"logs": logs, "alerts": alerts, "incidents": incidents, "rules": firewall_rules,
		"connections": connections, "patches": patches, "audit": audit_done,
		"ids": [_log_id, _alert_id, _incident_id, _rule_id, _conn_id]}


func from_dict(d: Dictionary) -> void:
	logs = d.get("logs", [])
	for l in logs:
		l["id"] = int(l["id"])
		l["t"] = int(l["t"])
	alerts = d.get("alerts", [])
	for a in alerts:
		a["id"] = int(a["id"])
		a["incident"] = int(a["incident"])
		a["t"] = int(a["t"])
	incidents = d.get("incidents", [])
	for i in incidents:
		for k in ["id", "stage", "wrong", "created", "closed", "campaign"]:
			i[k] = int(i.get(k, 0))
		var ev := []
		for e in i["evidence"]:
			ev.append(int(e))
		i["evidence"] = ev
	firewall_rules = d.get("rules", firewall_rules)
	for r in firewall_rules:
		r["id"] = int(r["id"])
	connections = d.get("connections", [])
	for c in connections:
		c["id"] = int(c["id"])
		c["port"] = int(c["port"])
	patches = d.get("patches", patches)
	audit_done = bool(d.get("audit", false))
	var ids: Array = d.get("ids", [1, 1, 1, 1, 1])
	_log_id = int(ids[0])
	_alert_id = int(ids[1])
	_incident_id = int(ids[2])
	_rule_id = int(ids[3])
	_conn_id = int(ids[4])
