extends Node
## Random world events (outages, attacks, new hires, ...). Every event has
## real effects on the simulation and usually creates tickets or alerts.

signal event_triggered(event: Dictionary)
signal usb_stick_spawned

var events := {}
var cooldowns := {}     # id -> abs minute when available again
var history: Array = []


func _ready() -> void:
	for e in DataLoader.load_json("res://data/events/events.json"):
		events[e["id"]] = e


func reset_state() -> void:
	cooldowns.clear()
	history.clear()


func on_hour() -> void:
	if not TimeManager.is_work_hours():
		return
	if TimeManager.day == 1 and TimeManager.minute_of_day < 10 * 60:
		return
	var chance := 0.2 + 0.03 * ProgressionManager.level
	if randf() < chance:
		trigger_random()


func eligible() -> Array:
	var now := TimeManager.get_abs_minute()
	var res := []
	for id in events:
		var e: Dictionary = events[id]
		if int(e["min_level"]) > ProgressionManager.level:
			continue
		if now < int(cooldowns.get(id, 0)):
			continue
		if id == "new_employee" and not EmployeeManager.has_hire_candidates():
			continue
		res.append(e)
	return res


func trigger_random() -> void:
	var pool := eligible()
	if pool.is_empty():
		return
	var total := 0.0
	for e in pool:
		total += float(e["weight"])
	var r := randf() * total
	for e in pool:
		r -= float(e["weight"])
		if r <= 0:
			trigger(e["id"])
			return


func trigger(id: String) -> void:
	if not events.has(id):
		return
	var e: Dictionary = events[id]
	cooldowns[id] = TimeManager.get_abs_minute() + int(e["cooldown"]) * 60
	var ctx := {}
	for eff in e["effects"]:
		_apply(eff, ctx)
	var entry := {"t": TimeManager.get_abs_minute(), "id": id, "name": e["name"]}
	history.append(entry)
	GameManager.daily["events"].append(e["name"])
	GameManager.notify("EREIGNIS: %s - %s" % [e["name"], e["description"]], "event")
	event_triggered.emit(e)


func _apply(eff: Dictionary, ctx: Dictionary) -> void:
	match eff["type"]:
		"network_fail":
			var dev: String = eff["device"]
			if dev == "random_access":
				dev = ["SW-NORD", "SW-MITTE", "SW-SUED"][randi() % 3]
			var issue: String = eff["issue"]
			if issue == "random":
				issue = ["power", "config", "firmware", "sfp"][randi() % 4]
			ctx["device"] = dev
			NetworkManager.fail_device(dev, issue)
		"ticket":
			var reporter := ""
			if eff["template"] in ["internet_down", "switch_down"]:
				var staff := EmployeeManager.staff_ids()
				reporter = staff[randi() % staff.size()]
				if ctx.has("device") and ctx["device"].begins_with("SW-"):
					var victims := []
					for sid in staff:
						if AssetManager.get_asset(EmployeeManager.get_employee(sid)["desk"]).get("switch", "") == ctx["device"]:
							victims.append(sid)
					if not victims.is_empty():
						reporter = victims[randi() % victims.size()]
			TicketManager.create_ticket(eff["template"], reporter, "event", ctx, eff["template"] == "dhcp_exhausted")
		"server_fail":
			var candidates := ["FS01", "MAIL01", "WEB01", "APP01", "PRT01", "DB01"]
			var srv: String = candidates[randi() % candidates.size()]
			var s := ServerManager.get_server(srv)
			if s["power"] == "on":
				s["power"] = "off"
				ServerManager.log_event(srv, "CRIT", "Unerwarteter Neustart / Kernel Panic - System angehalten")
				ServerManager.server_changed.emit(srv)
			if not ServerManager.monitoring_active():
				TicketManager.create_ticket("server_offline", "zimmermann", "event", {"server": srv}, false)
		"service_crash":
			var srv2: String = eff.get("server", "")
			var svc: String = eff.get("service", "")
			if srv2 == "":
				var opts := [["FS01", "SMB"], ["MAIL01", "SMTP"], ["APP01", "ERP-Dienst"], ["WEB01", "nginx"], ["DB01", "SQL Agent"], ["MON01", "Alerting"]]
				var pick: Array = opts[randi() % opts.size()]
				srv2 = pick[0]
				svc = pick[1]
			ServerManager.inject_issue(srv2, "service_crash", svc)
		"server_issue":
			var srv3: String = ServerManager.order[randi() % ServerManager.order.size()]
			ServerManager.inject_issue(srv3, ["cpu_runaway", "memory_leak", "disk_filling"][randi() % 3])
		"server_hw":
			var srv4: String = ["FS01", "DB01", "APP01", "MAIL01", "WEB01"][randi() % 5]
			ServerManager.inject_issue(srv4, ["hw_psu", "hw_disk", "hw_fan"][randi() % 3])
		"phishing_campaign":
			MailManager.start_campaign(int(eff.get("size", 5)))
		"backup_fail":
			BackupManager.pending_cause = ["storage_full", "credentials", "agent", "tape"][randi() % 4]
			if BackupManager.pending_cause == "storage_full":
				BackupManager.storage["used"] = BackupManager.capacity() * 0.985
				BackupManager.pending_cause = ""
			elif BackupManager.pending_cause == "credentials":
				DirectoryManager.sim_expire("svc_backup")
				BackupManager.pending_cause = ""
			var srv5: String = ["FS01", "DB01", "MAIL01"][randi() % 3]
			BackupManager.run_backup(srv5)
		"power_outage":
			ServerManager.power_outage(int(eff.get("minutes", 10)))
		"hardware_defect":
			TicketManager.create_ticket(["pc_psu", "pc_ram", "pc_disk", "monitor"][randi() % 4], "", "event")
		"new_employee":
			var emp := EmployeeManager.hire_next()
			if emp.is_empty():
				return
			var dept: Dictionary = EmployeeManager.departments[emp["department"]]
			TicketManager.create_ticket("onboarding", "krueger", "email", {
				"newname": emp["name"], "newuser": emp["username"], "newtitle": emp["position"],
				"newdept": dept["name"], "newdept_key": emp["department"], "new_id": emp["id"],
				"newgroups": ", ".join(dept["groups"]), "host": emp["desk"]}, false)
		"security":
			match eff["kind"]:
				"malware":
					var pcs := []
					for id in EmployeeManager.staff_ids():
						var a := AssetManager.get_asset(EmployeeManager.get_employee(id)["desk"])
						if not a.is_empty() and not a.get("malware", false):
							pcs.append(a["id"])
					if not pcs.is_empty():
						SecurityManager.infect_host(pcs[randi() % pcs.size()], "Drive-by-Download")
				"ransomware":
					var victim: String = EmployeeManager.get_employee(EmployeeManager.staff_ids()[randi() % EmployeeManager.staff_ids().size()])["desk"]
					SecurityManager.infect_host(victim, "Makro-Dokument", true)
				"bruteforce":
					SecurityManager.start_bruteforce()
				"exfiltration":
					SecurityManager.start_exfiltration()
		"ac_failure":
			ServerManager.set_cooling(false)
		"usb_found":
			usb_stick_spawned.emit()
		"vip_ticket":
			var t := TicketManager.create_ticket(["printer_jam", "outlook", "monitor", "excel_crash", "keyboard"][randi() % 5], "brandt", "phone")
			if t:
				TicketManager.set_priority(t, "CRITICAL")


func to_dict() -> Dictionary:
	return {"cooldowns": cooldowns, "history": history}


func from_dict(d: Dictionary) -> void:
	cooldowns = {}
	var c: Dictionary = d.get("cooldowns", {})
	for k in c:
		cooldowns[k] = int(c[k])
	history = d.get("history", [])
