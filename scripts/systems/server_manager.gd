extends Node
## Dynamic server simulation: metrics (CPU/RAM/disk/temperature), services,
## processes, logs, faults, dependencies between servers, monitoring alerts,
## cooling and power. Static definitions come from resources/servers/*.tres.

signal server_changed(id: String)
signal server_alert(id: String, text: String, severity: String)
signal power_changed(has_power: bool)
signal cooling_changed(ok: bool)

const LOG_CAP := 80
const ISSUE_TEXT := {
	"cpu_runaway": "Prozess mit Dauerlast", "memory_leak": "Speicherleck", "disk_filling": "Speicher läuft voll",
	"service_crash": "Dienst abgestürzt", "hw_psu": "Netzteil defekt", "hw_disk": "RAID-Festplatte defekt",
	"hw_fan": "Lüfter defekt", "suspicious": "Ungewöhnliche Aktivität",
}
const NORMAL_PROCS := {
	"DC01": ["lsass.exe", "dns.exe", "dhcpserver.exe", "svchost.exe"],
	"FS01": ["System", "srv2.sys", "dfsrs.exe", "svchost.exe"],
	"DB01": ["sqlservr.exe", "sqlagent.exe", "svchost.exe"],
	"MAIL01": ["postfix", "dovecot", "rspamd", "systemd"],
	"WEB01": ["nginx", "php-fpm", "systemd", "certbot"],
	"APP01": ["erpsvc.exe", "licsvc.exe", "java.exe", "svchost.exe"],
	"MON01": ["prometheus", "alertmanager", "grafana", "systemd"],
	"PRT01": ["spoolsv.exe", "svchost.exe"],
	"BKP01": ["backupd", "tapectl", "systemd"],
}

var defs := {}          # id -> ServerData
var order: Array = []   # display order
var servers := {}       # id -> runtime state
var cooling_ok := true
var has_power := true
var power_left := 0
var _alerts_sent := {}
var _next_pid := 2000


func _ready() -> void:
	for r in DataLoader.load_resources("res://resources/servers"):
		defs[r.id] = r
	order = ["DC01", "FS01", "DB01", "MAIL01", "WEB01", "APP01", "MON01", "PRT01", "BKP01"]


func reset_state() -> void:
	servers.clear()
	_alerts_sent.clear()
	cooling_ok = true
	has_power = true
	power_left = 0
	for id in order:
		var d: ServerData = defs[id]
		var svc := {}
		for s in d.services:
			svc[s] = "running"
		servers[id] = {
			"id": id, "power": "on", "boot_left": 0, "cpu": d.base_cpu, "ram": d.base_ram,
			"disk_used": d.base_disk_used, "disk_gb": float(d.disk_gb), "temp": 26.0,
			"services": svc, "issues": [], "processes": [], "logs": [], "pending_reboot": false,
			"security": "ok", "up_min": 0, "total_min": 0, "patch_level": "2024-11",
		}
		for p in NORMAL_PROCS.get(id, []):
			_add_process(id, p, randf_range(1, 8), randf_range(2, 12), false)
		log_event(id, "INFO", "System gestartet, alle Dienste laufen.")


func _add_process(id: String, pname: String, cpu: float, ram: float, suspicious: bool) -> int:
	_next_pid += randi_range(3, 40)
	servers[id]["processes"].append({"pid": _next_pid, "name": pname, "cpu": cpu, "ram": ram, "suspicious": suspicious})
	return _next_pid


func get_server(id: String) -> Dictionary:
	return servers.get(id, {})


func log_event(id: String, level: String, msg: String) -> void:
	if not servers.has(id):
		return
	var logs: Array = servers[id]["logs"]
	logs.append({"t": TimeManager.get_abs_minute(), "level": level, "msg": msg})
	while logs.size() > LOG_CAP:
		logs.pop_front()
	SecurityManager.add_log(id, level, msg, {})


func has_issue(id: String, type: String) -> bool:
	for i in servers.get(id, {}).get("issues", []):
		if i["type"] == type:
			return true
	return false


func _issue(id: String, type: String) -> Dictionary:
	for i in servers.get(id, {}).get("issues", []):
		if i["type"] == type:
			return i
	return {}


func _clear_issue(id: String, type: String) -> void:
	var s: Dictionary = servers[id]
	for i in range(s["issues"].size() - 1, -1, -1):
		if s["issues"][i]["type"] == type:
			s["issues"].remove_at(i)


# --------------------------------------------------------------------------
# Availability / dependencies
# --------------------------------------------------------------------------
func is_online(id: String) -> bool:
	var s := get_server(id)
	return not s.is_empty() and s["power"] == "on" and NetworkManager.server_network_ok()


func is_service_running(id: String, service: String) -> bool:
	var s := get_server(id)
	return not s.is_empty() and s["power"] == "on" and s["services"].get(service, "") == "running"


## A server is "operational" when it is online and its primary service runs.
func is_operational(id: String, depth := 0) -> bool:
	if not is_online(id) or depth > 4:
		return false
	var d: ServerData = defs[id]
	if d.services.size() > 0 and not is_service_running(id, d.services[0]):
		return false
	for dep in d.depends_on:
		if not is_operational(dep, depth + 1):
			return false
	return true


func is_service_available(id: String, service: String) -> bool:
	if not is_online(id) or not is_service_running(id, service):
		return false
	for dep in defs[id].depends_on:
		if not is_operational(dep, 1):
			return false
	return true


func health(id: String) -> String:
	## ok / warning / critical / offline
	var s := get_server(id)
	if s.is_empty() or s["power"] != "on":
		return "offline"
	for svc in s["services"]:
		if s["services"][svc] != "running":
			return "critical"
	if s["cpu"] > 90 or s["ram"] > 92 or disk_pct(id) > 92 or s["temp"] > 42:
		return "critical"
	if not s["issues"].is_empty() or s["cpu"] > 75 or s["ram"] > 82 or disk_pct(id) > 85 or s["pending_reboot"]:
		return "warning"
	return "ok"


func disk_pct(id: String) -> float:
	var s := get_server(id)
	if s.is_empty():
		return 0.0
	return s["disk_used"] / s["disk_gb"] * 100.0


func monitoring_active() -> bool:
	return is_service_available("MON01", "Alerting")


func daily_availability() -> float:
	var total := 0.0
	var weight := 0.0
	for id in servers:
		var s: Dictionary = servers[id]
		var w := float(defs[id].criticality)
		if s["total_min"] > 0:
			total += float(s["up_min"]) / float(s["total_min"]) * 100.0 * w
		else:
			total += 100.0 * w
		weight += w
	return total / maxf(weight, 1.0)


# --------------------------------------------------------------------------
# Fault injection (used by events and ticket setups)
# --------------------------------------------------------------------------
func inject_issue(id: String, type: String, service := "") -> void:
	if not servers.has(id):
		return
	var s: Dictionary = servers[id]
	if has_issue(id, type):
		return
	var issue := {"type": type, "service": service, "since": TimeManager.get_abs_minute(), "pid": 0}
	match type:
		"cpu_runaway":
			var pname: String = ["w3wp.exe", "java.exe", "report_export.exe", "indexer"][randi() % 4]
			issue["pid"] = _add_process(id, pname, 78.0, 15.0, false)
			log_event(id, "WARN", "Prozess %s verursacht Dauerlast (PID %d)" % [pname, issue["pid"]])
		"memory_leak":
			if service == "":
				service = defs[id].services[0]
			issue["service"] = service
			log_event(id, "WARN", "Speicherverbrauch von Dienst %s steigt kontinuierlich" % service)
		"disk_filling":
			log_event(id, "WARN", "Protokolldateien wachsen ungewöhnlich schnell")
		"service_crash":
			if service == "":
				service = defs[id].services[randi() % defs[id].services.size()]
			issue["service"] = service
			s["services"][service] = "crashed"
			log_event(id, "ERROR", "Dienst %s wurde unerwartet beendet (Fehlercode 0xC0000005)" % service)
			_clear_after_crash(id, issue)
			server_changed.emit(id)
			return
		"hw_psu":
			s["power"] = "off"
			log_event(id, "CRIT", "Stromversorgung ausgefallen - Server ausgeschaltet")
		"hw_disk":
			log_event(id, "ERROR", "RAID-Controller: Festplatte 2 ausgefallen, Array DEGRADED")
		"hw_fan":
			log_event(id, "WARN", "Lüfter 3: Drehzahl 0 RPM")
		"suspicious":
			var proc_name: String = ["svch0st.exe", "xmrig", "rclone.exe", "update_helper.exe"][randi() % 4]
			issue["pid"] = _add_process(id, proc_name, 45.0, 6.0, true)
			issue["service"] = proc_name
			s["security"] = "warning"
			log_event(id, "WARN", "Unbekannter Prozess %s mit ausgehenden Verbindungen (PID %d)" % [proc_name, issue["pid"]])
	s["issues"].append(issue)
	server_changed.emit(id)


func _clear_after_crash(_id: String, _issue_d: Dictionary) -> void:
	# crash issue is resolved when the service runs again (see restart_service)
	pass


func crash_service(id: String, service: String) -> void:
	if servers.has(id) and servers[id]["services"].has(service):
		servers[id]["services"][service] = "crashed"
		log_event(id, "ERROR", "Dienst %s wurde unerwartet beendet" % service)
		server_changed.emit(id)


func set_cooling(ok: bool) -> void:
	cooling_ok = ok
	cooling_changed.emit(ok)
	if not ok:
		log_event("MON01", "CRIT", "Klimaanlage Serverraum ausgefallen! Temperatur steigt.")
	else:
		log_event("MON01", "INFO", "Klimaanlage Serverraum läuft wieder.")


func power_outage(minutes: int) -> void:
	has_power = false
	power_left = minutes
	power_changed.emit(false)
	if ProgressionManager.has_upgrade("ups_upgrade"):
		GameManager.notify("Stromausfall! Die USV versorgt die Server.", "warning")
		return
	for id in servers:
		if servers[id]["power"] == "on":
			servers[id]["power"] = "off"
			log_event(id, "CRIT", "Unerwarteter Stromverlust - Server heruntergefahren (Event 41)")
			server_changed.emit(id)
	for dev in ["SW-NORD", "SW-MITTE", "SW-SUED"]:
		NetworkManager.restart_device(dev)


# --------------------------------------------------------------------------
# Player actions - return "" on success or an error message
# --------------------------------------------------------------------------
func start_server(id: String) -> String:
	var s := get_server(id)
	if s.is_empty():
		return "Server nicht gefunden."
	if s["power"] != "off":
		return "Server ist bereits eingeschaltet."
	if not has_power and not ProgressionManager.has_upgrade("ups_upgrade"):
		return "Kein Strom im Serverraum!"
	if has_issue(id, "hw_psu"):
		return "Server startet nicht - Netzteil defekt. Hardware im Serverraum prüfen."
	s["power"] = "booting"
	s["boot_left"] = 3
	log_event(id, "INFO", "Server wird gestartet")
	server_changed.emit(id)
	return ""


func stop_server(id: String) -> String:
	var s := get_server(id)
	if s.is_empty() or s["power"] != "on":
		return "Server ist nicht eingeschaltet."
	s["power"] = "off"
	log_event(id, "INFO", "Server wurde ordnungsgemäß heruntergefahren")
	server_changed.emit(id)
	return ""


func restart_server(id: String) -> String:
	var s := get_server(id)
	if s.is_empty():
		return "Server nicht gefunden."
	if s["power"] != "on":
		return "Server ist nicht eingeschaltet."
	s["power"] = "booting"
	s["boot_left"] = 4
	log_event(id, "INFO", "Neustart eingeleitet")
	server_changed.emit(id)
	return ""


func _finish_boot(id: String) -> void:
	var s: Dictionary = servers[id]
	s["power"] = "on"
	s["pending_reboot"] = false
	s["ram"] = defs[id].base_ram
	_clear_issue(id, "memory_leak")
	_clear_issue(id, "cpu_runaway")
	for svc in s["services"]:
		s["services"][svc] = "running"
	_clear_issue(id, "service_crash")
	# processes reset (malware persists!)
	var keep := []
	for p in s["processes"]:
		if p["suspicious"]:
			keep.append(p)
	s["processes"] = keep
	for p in NORMAL_PROCS.get(id, []):
		_add_process(id, p, randf_range(1, 8), randf_range(2, 12), false)
	if disk_pct(id) >= 99.5:
		s["services"][defs[id].services[0]] = "crashed"
		log_event(id, "ERROR", "Dienst %s startet nicht: kein freier Speicher" % defs[id].services[0])
	log_event(id, "INFO", "Server online, Dienste gestartet")
	server_changed.emit(id)


func set_service(id: String, service: String, action: String) -> String:
	var s := get_server(id)
	if s.is_empty() or not s["services"].has(service):
		return "Dienst nicht gefunden."
	if s["power"] != "on":
		return "Server ist nicht online."
	match action:
		"stop":
			s["services"][service] = "stopped"
			log_event(id, "INFO", "Dienst %s beendet" % service)
		"start", "restart":
			if disk_pct(id) >= 99.5:
				log_event(id, "ERROR", "Dienst %s konnte nicht starten: Datenträger voll" % service)
				return "Dienst startet nicht - der Datenträger ist voll."
			var leak := _issue(id, "memory_leak")
			if not leak.is_empty() and leak["service"] == service:
				_clear_issue(id, "memory_leak")
				s["ram"] = defs[id].base_ram
			s["services"][service] = "running"
			var crash := _issue(id, "service_crash")
			if not crash.is_empty() and crash["service"] == service:
				_clear_issue(id, "service_crash")
			log_event(id, "INFO", "Dienst %s %s" % [service, "neu gestartet" if action == "restart" else "gestartet"])
	server_changed.emit(id)
	return ""


func kill_process(id: String, pid: int) -> String:
	var s := get_server(id)
	if s.is_empty() or s["power"] != "on":
		return "Server ist nicht online."
	for i in s["processes"].size():
		var p: Dictionary = s["processes"][i]
		if int(p["pid"]) == pid:
			s["processes"].remove_at(i)
			log_event(id, "INFO", "Prozess %s (PID %d) beendet" % [p["name"], pid])
			var run := _issue(id, "cpu_runaway")
			if not run.is_empty() and int(run["pid"]) == pid:
				_clear_issue(id, "cpu_runaway")
			var sus := _issue(id, "suspicious")
			if not sus.is_empty() and int(sus["pid"]) == pid:
				_clear_issue(id, "suspicious")
				s["security"] = "ok"
				SecurityManager.on_malicious_process_killed(id, p["name"])
			if p["name"] in NORMAL_PROCS.get(id, []) and p["name"] in ["lsass.exe", "sqlservr.exe", "postfix", "nginx", "spoolsv.exe", "erpsvc.exe"]:
				s["services"][defs[id].services[0]] = "crashed"
				log_event(id, "ERROR", "Kritischer Prozess beendet - Dienst %s abgestürzt" % defs[id].services[0])
			server_changed.emit(id)
			return ""
	return "Prozess nicht gefunden."


func cleanup_disk(id: String) -> String:
	var s := get_server(id)
	if s.is_empty() or s["power"] != "on":
		return "Server ist nicht online."
	var freed: float = s["disk_used"] * 0.18
	if not has_issue(id, "disk_filling") and disk_pct(id) < 75:
		freed = s["disk_used"] * 0.04
	s["disk_used"] -= freed
	_clear_issue(id, "disk_filling")
	log_event(id, "INFO", "Bereinigung: %.0f GB alte Protokolle und temporäre Dateien gelöscht" % freed)
	server_changed.emit(id)
	return ""


## Physical repairs at the rack. Returns "" on success.
func repair_hardware(id: String, item_id: String) -> String:
	var map := {"psu": "hw_psu", "hdd": "hw_disk", "fan": "hw_fan"}
	if not map.has(item_id):
		return "Dieses Teil passt nicht in den Server."
	var t: String = map[item_id]
	if not has_issue(id, t):
		return "An diesem Server ist kein entsprechender Defekt."
	_clear_issue(id, t)
	if item_id == "hdd":
		log_event(id, "INFO", "Festplatte getauscht - RAID wird neu aufgebaut")
	else:
		log_event(id, "INFO", "Hardware getauscht (%s)" % item_id)
	server_changed.emit(id)
	return ""


func extend_disk(id: String, gb: float) -> void:
	servers[id]["disk_gb"] += gb
	log_event(id, "INFO", "Speicher um %.0f GB erweitert" % gb)
	server_changed.emit(id)


func set_pending_reboot(id: String) -> void:
	if servers.has(id):
		servers[id]["pending_reboot"] = true
		servers[id]["patch_level"] = "2024-12"
		server_changed.emit(id)


# --------------------------------------------------------------------------
# Simulation tick
# --------------------------------------------------------------------------
func on_minute() -> void:
	var work := TimeManager.is_work_hours()
	if not has_power:
		power_left -= 1
		if power_left <= 0:
			has_power = true
			power_changed.emit(true)
			GameManager.notify("Der Strom ist zurück. Prüfe, ob alle Server wieder laufen!", "warning")
	for id in servers:
		var s: Dictionary = servers[id]
		var d: ServerData = defs[id]
		var changed := false
		if s["power"] == "booting":
			s["boot_left"] -= 1
			if s["boot_left"] <= 0:
				_finish_boot(id)
			continue
		if work:
			s["total_min"] += 1
			if is_operational(id):
				s["up_min"] += 1
		if s["power"] != "on":
			s["temp"] = move_toward(s["temp"], 22.0, 0.5)
			continue
		var load := 1.0 if work else 0.45
		var target_cpu := d.base_cpu * load + randf_range(-4, 4)
		var target_ram := d.base_ram + randf_range(-2, 2)
		for p in s["processes"]:
			if p["cpu"] > 30:
				target_cpu += p["cpu"]
		for i in s["issues"]:
			match i["type"]:
				"memory_leak":
					s["ram"] = minf(s["ram"] + 0.35, 99.5)
					target_ram = s["ram"]
					if s["ram"] >= 99.0 and s["services"].get(i["service"], "") == "running":
						s["services"][i["service"]] = "crashed"
						log_event(id, "ERROR", "Dienst %s wegen Speichermangel abgestürzt" % i["service"])
						changed = true
				"disk_filling":
					s["disk_used"] = minf(s["disk_used"] + s["disk_gb"] * 0.0012, s["disk_gb"])
					if disk_pct(id) >= 99.5:
						for svc in s["services"]:
							if s["services"][svc] == "running":
								s["services"][svc] = "crashed"
								log_event(id, "ERROR", "Dienst %s: Datenträger voll" % svc)
								changed = true
				"hw_fan":
					s["temp"] += 0.15
		s["cpu"] = clampf(lerpf(s["cpu"], target_cpu, 0.3), 1.0, 100.0)
		if not has_issue(id, "memory_leak"):
			s["ram"] = clampf(lerpf(s["ram"], target_ram, 0.2), 5.0, 99.0)
		if work:
			s["disk_used"] = minf(s["disk_used"] + d.base_disk_used * 0.00002, s["disk_gb"])
		var room_temp := 22.0
		if not cooling_ok and not ProgressionManager.has_upgrade("ac_redundancy") and d.room == "server":
			room_temp = minf(room_temp + 0.0, 22.0)
			s["temp"] += 0.3
		var target_temp: float = room_temp + 4.0 + s["cpu"] * 0.12 + (10.0 if has_issue(id, "hw_fan") else 0.0)
		if cooling_ok or ProgressionManager.has_upgrade("ac_redundancy") or d.room != "server":
			s["temp"] = move_toward(s["temp"], target_temp, 0.4)
		if s["temp"] >= 48.0:
			s["power"] = "off"
			log_event(id, "CRIT", "Thermische Abschaltung bei %.0f °C!" % s["temp"])
			changed = true
		_check_alerts(id)
		if changed or randi() % 3 == 0:
			server_changed.emit(id)


func _check_alerts(id: String) -> void:
	if not monitoring_active() and id != "MON01":
		return
	var s: Dictionary = servers[id]
	var pro := ProgressionManager.has_upgrade("monitoring_pro")
	var conds := {
		"cpu": [s["cpu"] > (80.0 if pro else 92.0), "CPU-Auslastung %d%%" % int(s["cpu"]), "WARNING"],
		"ram": [s["ram"] > (85.0 if pro else 94.0), "Arbeitsspeicher %d%%" % int(s["ram"]), "WARNING"],
		"disk": [disk_pct(id) > (85.0 if pro else 93.0), "Datenträger %d%% belegt" % int(disk_pct(id)), "WARNING"],
		"temp": [s["temp"] > 40.0, "Temperatur %.0f °C" % s["temp"], "CRITICAL"],
		"hw": [has_issue(id, "hw_disk") or has_issue(id, "hw_fan"), "Hardwarefehler gemeldet", "CRITICAL"],
	}
	for svc in s["services"]:
		conds["svc_" + svc] = [s["services"][svc] != "running", "Dienst %s nicht aktiv" % svc, "CRITICAL"]
	for key in conds:
		var c: Array = conds[key]
		var akey := "%s:%s" % [id, key]
		if c[0]:
			if not _alerts_sent.has(akey):
				_alerts_sent[akey] = true
				server_alert.emit(id, c[1], c[2])
		else:
			_alerts_sent.erase(akey)


func on_day_start(_day: int) -> void:
	for id in servers:
		servers[id]["up_min"] = 0
		servers[id]["total_min"] = 0


func on_day_end(_day: int) -> void:
	# nightly: random small issues may appear overnight
	if randf() < 0.25 + 0.05 * ProgressionManager.level:
		var id: String = order[randi() % order.size()]
		var t: String = ["disk_filling", "memory_leak", "cpu_runaway"][randi() % 3]
		if ProgressionManager.level >= 2:
			inject_issue(id, t)


func to_dict() -> Dictionary:
	return {"servers": servers, "cooling_ok": cooling_ok, "has_power": has_power, "power_left": power_left, "next_pid": _next_pid}


func from_dict(d: Dictionary) -> void:
	servers = d.get("servers", servers)
	for id in servers:
		var s: Dictionary = servers[id]
		for k in ["boot_left", "up_min", "total_min"]:
			s[k] = int(s.get(k, 0))
		for p in s["processes"]:
			p["pid"] = int(p["pid"])
		for i in s["issues"]:
			i["pid"] = int(i.get("pid", 0))
			i["since"] = int(i.get("since", 0))
		for l in s["logs"]:
			l["t"] = int(l["t"])
	cooling_ok = bool(d.get("cooling_ok", true))
	has_power = bool(d.get("has_power", true))
	power_left = int(d.get("power_left", 0))
	_next_pid = int(d.get("next_pid", 2000))
