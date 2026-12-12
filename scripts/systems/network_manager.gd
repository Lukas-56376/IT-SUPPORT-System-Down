extends Node
## In-game network topology: Internet uplink, router, firewall, core and
## access switches, access points. Computes reachability for clients,
## servers and the internet, and simulates DHCP/DNS state and device faults.

signal device_changed(id: String)
signal network_changed

const BASE_DEVICES := [
	{"id": "INTERNET", "name": "Internet (ISP)", "type": "internet", "ip": "203.0.113.1", "parent": "", "pos": [0.5, 0.07]},
	{"id": "RT01", "name": "Edge-Router", "type": "router", "ip": "10.0.0.1", "parent": "INTERNET", "pos": [0.5, 0.21]},
	{"id": "FW01", "name": "Firewall", "type": "firewall", "ip": "10.0.0.2", "parent": "RT01", "pos": [0.5, 0.35]},
	{"id": "SW-CORE", "name": "Core-Switch", "type": "switch", "ip": "10.0.1.1", "parent": "FW01", "pos": [0.5, 0.5]},
	{"id": "SRV-FARM", "name": "Serverfarm (VLAN 10)", "type": "servers", "ip": "10.0.10.0/24", "parent": "SW-CORE", "pos": [0.84, 0.42]},
	{"id": "SW-NORD", "name": "Access-Switch Nord", "type": "switch", "ip": "10.0.1.11", "parent": "SW-CORE", "pos": [0.17, 0.68]},
	{"id": "SW-MITTE", "name": "Access-Switch Mitte", "type": "switch", "ip": "10.0.1.12", "parent": "SW-CORE", "pos": [0.5, 0.68]},
	{"id": "SW-SUED", "name": "Access-Switch Süd", "type": "switch", "ip": "10.0.1.13", "parent": "SW-CORE", "pos": [0.83, 0.68]},
	{"id": "AP-NORD", "name": "WLAN-AP Nord", "type": "ap", "ip": "10.0.1.21", "parent": "SW-NORD", "pos": [0.17, 0.88]},
	{"id": "AP-MITTE", "name": "WLAN-AP Mitte", "type": "ap", "ip": "10.0.1.22", "parent": "SW-MITTE", "pos": [0.5, 0.88]},
	{"id": "AP-SUED", "name": "WLAN-AP Süd", "type": "ap", "ip": "10.0.1.23", "parent": "SW-SUED", "pos": [0.83, 0.88]},
]
const ISSUE_TEXT := {
	"power": "Netzteil ausgefallen - Gerät ohne Strom",
	"config": "Fehlerhafte Konfiguration nach Änderung",
	"firmware": "Firmware-Absturz / veraltete Firmware",
	"overload": "Überlast - Paketverluste",
	"sfp": "SFP-Modul defekt (Uplink down)",
	"isp": "Störung beim Internetprovider",
}

var devices := {}
var down_ports := {}       # "SW-NORD:5" -> true
var dhcp := {}
var isp_outage := false


func reset_state() -> void:
	devices.clear()
	for d in BASE_DEVICES:
		var dev: Dictionary = d.duplicate(true)
		dev["status"] = "up"
		dev["issue"] = ""
		dev["reboot_left"] = 0
		dev["cpu"] = randf_range(5, 25)
		dev["firmware"] = "v4.2.1" if dev["type"] != "internet" else "-"
		dev["uptime"] = randi_range(5, 200) * 1440
		devices[dev["id"]] = dev
	down_ports.clear()
	dhcp = {"scope": "10.0.20.0/22", "pool": 220, "leases": 150, "lease_hours": 8}
	isp_outage = false


func get_device(id: String) -> Dictionary:
	return devices.get(id, {})


func device_up(id: String) -> bool:
	var d := get_device(id)
	return not d.is_empty() and d["status"] == "up"


## True when the device is up and its whole path to the core switch is up.
func reachable_from_core(id: String) -> bool:
	var cur := id
	var guard := 0
	while cur != "" and guard < 10:
		guard += 1
		var d := get_device(cur)
		if d.is_empty() or d["status"] != "up":
			return false
		if cur == "SW-CORE":
			return true
		if cur in ["FW01", "RT01", "INTERNET"]:
			return true
		cur = d["parent"]
	return false


func internet_ok() -> bool:
	return not isp_outage and device_up("RT01") and device_up("FW01") and device_up("SW-CORE") and devices["INTERNET"]["status"] == "up"


func dns_ok() -> bool:
	return ServerManager.is_service_available("DC01", "DNS")


func dhcp_ok() -> bool:
	return ServerManager.is_service_available("DC01", "DHCP") and dhcp["leases"] < dhcp["pool"]


func client_online(hostname: String) -> bool:
	var a := AssetManager.get_asset(hostname)
	if a.is_empty():
		return false
	if a.get("isolated", false):
		return false
	if a["state"] != "ok":
		return false
	if down_ports.has("%s:%d" % [a["switch"], a["port"]]):
		return false
	return reachable_from_core(a["switch"])


func server_network_ok() -> bool:
	return device_up("SW-CORE") and device_up("SRV-FARM")


func port_down(switch_id: String, port: int) -> bool:
	return down_ports.has("%s:%d" % [switch_id, port])


func set_port(switch_id: String, port: int, up: bool) -> void:
	var key := "%s:%d" % [switch_id, port]
	if up:
		down_ports.erase(key)
	else:
		down_ports[key] = true
	device_changed.emit(switch_id)
	network_changed.emit()


func clients_on(switch_id: String) -> Array:
	var res := []
	for id in AssetManager.assets:
		if AssetManager.assets[id].get("switch", "") == switch_id:
			res.append(id)
	return res


# --------------------------------------------------------------------------
# Faults & actions
# --------------------------------------------------------------------------
func fail_device(id: String, issue: String) -> void:
	if not devices.has(id):
		return
	var d: Dictionary = devices[id]
	d["issue"] = issue
	d["status"] = "degraded" if issue == "overload" else "down"
	if id == "INTERNET":
		isp_outage = true
	SecurityManager.add_log(id, "ERROR", "%s: %s" % [d["name"], ISSUE_TEXT.get(issue, issue)], {})
	device_changed.emit(id)
	network_changed.emit()


func restart_device(id: String) -> String:
	var d := get_device(id)
	if d.is_empty() or d["type"] in ["internet", "servers"]:
		return "Dieses Gerät kann nicht neu gestartet werden."
	if d["issue"] == "power":
		return "Gerät hat keinen Strom - Netzteil im Netzwerkraum prüfen."
	d["status"] = "rebooting"
	d["reboot_left"] = 3
	SecurityManager.add_log(id, "INFO", "%s wird neu gestartet" % d["name"], {})
	device_changed.emit(id)
	network_changed.emit()
	return ""


func restore_config(id: String) -> String:
	var d := get_device(id)
	if d.is_empty():
		return "Gerät nicht gefunden."
	if d["issue"] != "config":
		return "Die Konfiguration entspricht bereits dem Backup."
	d["issue"] = ""
	d["status"] = "up"
	SecurityManager.add_log(id, "INFO", "Konfiguration von %s aus Backup wiederhergestellt" % d["name"], {})
	device_changed.emit(id)
	network_changed.emit()
	return ""


func update_firmware(id: String) -> String:
	var d := get_device(id)
	if d.is_empty() or d["type"] in ["internet", "servers"]:
		return "Für dieses Gerät gibt es keine Firmware."
	if d["issue"] == "power":
		return "Gerät hat keinen Strom."
	d["firmware"] = "v4.3.0"
	d["status"] = "rebooting"
	d["reboot_left"] = 5
	if d["issue"] == "firmware":
		d["issue"] = ""
	device_changed.emit(id)
	network_changed.emit()
	return ""


## Physical repair at the network rack (requires an item).
func physical_repair(id: String, part: String) -> String:
	var d := get_device(id)
	if d.is_empty():
		return "Gerät nicht gefunden."
	if part == "psu" and d["issue"] == "power":
		d["issue"] = ""
		d["status"] = "rebooting"
		d["reboot_left"] = 2
	elif part == "sfp_module" and d["issue"] == "sfp":
		d["issue"] = ""
		d["status"] = "up"
	else:
		return "Dieses Bauteil behebt das Problem nicht."
	device_changed.emit(id)
	network_changed.emit()
	return ""


func expand_dhcp_pool() -> String:
	if dhcp["pool"] >= 500:
		return "Der DHCP-Bereich ist bereits maximal erweitert."
	dhcp["pool"] += 120
	dhcp["scope"] = "10.0.20.0/21"
	network_changed.emit()
	return ""


func set_lease_time(hours: int) -> void:
	dhcp["lease_hours"] = hours
	if hours <= 4:
		dhcp["leases"] = int(dhcp["leases"] * 0.7)
	network_changed.emit()


func cleanup_leases() -> String:
	var before: int = dhcp["leases"]
	dhcp["leases"] = maxi(120, int(dhcp["leases"] * 0.65))
	network_changed.emit()
	return "%d abgelaufene Leases entfernt." % (before - dhcp["leases"])


func resolve_isp() -> void:
	isp_outage = false
	devices["INTERNET"]["status"] = "up"
	devices["INTERNET"]["issue"] = ""
	device_changed.emit("INTERNET")
	network_changed.emit()


func on_minute() -> void:
	for id in devices:
		var d: Dictionary = devices[id]
		d["uptime"] = d["uptime"] + 1 if d["status"] == "up" else 0
		d["cpu"] = clampf(d["cpu"] + randf_range(-2, 2), 3, 95 if d["issue"] == "overload" else 40)
		if d["status"] == "rebooting":
			d["reboot_left"] -= 1
			if d["reboot_left"] <= 0:
				if d["issue"] in ["overload", "firmware"] and d["firmware"] == "v4.3.0":
					d["issue"] = ""
				if d["issue"] == "overload":
					d["issue"] = ""
				d["status"] = "up" if d["issue"] == "" else ("degraded" if d["issue"] == "overload" else "down")
				SecurityManager.add_log(id, "INFO", "%s wieder online (Status: %s)" % [d["name"], d["status"]], {})
				device_changed.emit(id)
				network_changed.emit()
	if TimeManager.is_work_hours() and dhcp["leases"] < dhcp["pool"]:
		if randf() < 0.05:
			dhcp["leases"] += 1


## Simulated ping used by the terminal and diagnostics.
func ping(target: String) -> Dictionary:
	var t := target.strip_edges()
	var tu := t.to_upper()
	if tu in ["GOOGLE.DE", "8.8.8.8", "HEISE.DE", "1.1.1.1", "WWW.EXAMPLE.COM"]:
		if not internet_ok():
			return {"ok": false, "reason": "Zeitüberschreitung (keine Internetverbindung)"}
		if not t[0].is_valid_int() and not dns_ok():
			return {"ok": false, "reason": "Host konnte nicht aufgelöst werden (DNS-Fehler)"}
		return {"ok": true, "ms": randi_range(12, 28), "ip": "142.250.185.%d" % randi_range(2, 250)}
	if ServerManager.servers.has(tu):
		var s: Dictionary = ServerManager.servers[tu]
		if s["power"] != "on" or not server_network_ok():
			return {"ok": false, "reason": "Zeitüberschreitung der Anforderung"}
		return {"ok": true, "ms": randi_range(1, 3) + (20 if s["cpu"] > 90 else 0), "ip": ServerManager.defs[tu].ip}
	if devices.has(tu):
		var d: Dictionary = devices[tu]
		if d["status"] == "down" or d["status"] == "rebooting":
			return {"ok": false, "reason": "Zielhost nicht erreichbar"}
		return {"ok": true, "ms": randi_range(1, 4) + (40 if d["status"] == "degraded" else 0), "ip": d["ip"]}
	var a := AssetManager.get_asset(tu)
	if not a.is_empty():
		if not client_online(tu) and a["type"] != "printer":
			return {"ok": false, "reason": "Zielhost nicht erreichbar"}
		if a["type"] == "printer" and (a["state"] == "offline" or not reachable_from_core(a["switch"])):
			return {"ok": false, "reason": "Zielhost nicht erreichbar"}
		return {"ok": true, "ms": randi_range(1, 5), "ip": a["ip"]}
	return {"ok": false, "reason": "Ping-Anforderung konnte Host \"%s\" nicht finden." % t}


func status_summary() -> Dictionary:
	var down := 0
	for id in devices:
		if devices[id]["status"] != "up":
			down += 1
	return {"devices": devices.size(), "down": down, "internet": internet_ok(), "dns": dns_ok(), "dhcp": dhcp_ok()}


func to_dict() -> Dictionary:
	return {"devices": devices, "down_ports": down_ports, "dhcp": dhcp, "isp_outage": isp_outage}


func from_dict(d: Dictionary) -> void:
	devices = d.get("devices", devices)
	for id in devices:
		devices[id]["reboot_left"] = int(devices[id].get("reboot_left", 0))
		devices[id]["uptime"] = int(devices[id].get("uptime", 0))
	down_ports = d.get("down_ports", {})
	dhcp = d.get("dhcp", dhcp)
	for k in ["pool", "leases", "lease_hours"]:
		dhcp[k] = int(dhcp.get(k, 0))
	isp_outage = bool(d.get("isp_outage", false))
