extends Node
## ITSM engine: ticket generation (random, phone calls, walk-ins, monitoring
## alarms, service outages, events), lifecycle (assign, diagnose, cause,
## solution, resolve, close, escalate), SLA monitoring and IT colleagues.

signal ticket_created(ticket: Ticket)
signal ticket_updated(ticket: Ticket)
signal tickets_changed
signal phone_ringing(active: bool)
signal walkin_changed

const COLLEAGUE_CAPACITY := 2
const FILES := ["Angebot_Kunde_Meyer.xlsx", "Quartalsbericht_Q3.docx", "Lohnabrechnung_November.xlsx",
	"Messeplanung_2025.pptx", "Vertrag_Rahmen_TransLog.pdf", "Tourenplan_KW50.xlsx"]
## service outage -> template used for impact tickets
const IMPACT := {
	"FS01:SMB": "share_offline", "MAIL01:SMTP": "mail_send", "WEB01:TLS-Zertifikat": "cert_expired",
	"PRT01:Druckwarteschlange": "print_server", "DC01:DNS": "dns_down",
}

var templates := {}
var tickets: Array = []
var next_id := 1
var pending_call := {}
var walkins: Array = []          # [{reporter, template, expires}]
var _outage_minutes := {}
var _alert_tickets := {}
var _unique_done: Array = []
## Game minute of the last new request (ticket, call or walk-in). Used to make
## sure the player is never left without work for long.
var _last_request_min := -1

## Average game minutes between new requests at level 1 (0.75 game min = 1 s).
const REQUEST_INTERVAL := 22.0
## If the player's queue is empty, a new request arrives after at most this
## many game minutes; with work in the queue after this many.
const IDLE_GUARANTEE := 12
const BUSY_GUARANTEE := 45


func _ready() -> void:
	for t in DataLoader.load_json("res://data/tickets/ticket_templates.json"):
		templates[t["id"]] = t
	call_deferred("_connect")


func _connect() -> void:
	ServerManager.server_alert.connect(_on_server_alert)
	BackupManager.job_finished.connect(_on_backup_finished)


func reset_state() -> void:
	tickets.clear()
	next_id = 1042
	pending_call = {}
	walkins.clear()
	_outage_minutes.clear()
	_alert_tickets.clear()
	_unique_done.clear()
	_last_request_min = -1


# --------------------------------------------------------------------------
# Queries
# --------------------------------------------------------------------------
func get_ticket(id: int) -> Ticket:
	for t in tickets:
		if t.id == id:
			return t
	return null


func get_open_tickets() -> Array:
	return tickets.filter(func(t): return t.is_open())


func get_open_tickets_for(emp_id: String) -> Array:
	return tickets.filter(func(t): return t.is_open() and t.reporter == emp_id)


func get_player_tickets() -> Array:
	return tickets.filter(func(t): return t.is_open() and t.assignee == "player")


func tickets_for_target(target_id: String) -> Array:
	return tickets.filter(func(t): return t.is_open() and t.target_id() == target_id)


func query(status_filter: String, category: String, search: String, sort: String) -> Array:
	var res := []
	var s := search.to_lower()
	for t in tickets:
		match status_filter:
			"Offen":
				if not t.is_open(): continue
			"Meine":
				if not (t.is_open() and t.assignee == "player"): continue
			"Nicht zugewiesen":
				if not (t.is_open() and t.assignee == ""): continue
			"Gelöst":
				if t.status != "RESOLVED": continue
			"Geschlossen":
				if t.status != "CLOSED": continue
		if category != "" and category != "Alle" and t.category != category:
			continue
		if s != "":
			var hay := ("%s %s %s %s" % [t.number, t.title, EmployeeManager.get_employee(t.reporter).get("name", ""), t.description]).to_lower()
			if not s in hay:
				continue
		res.append(t)
	match sort:
		"Priorität":
			res.sort_custom(func(a, b): return a.priority_index() > b.priority_index() or (a.priority_index() == b.priority_index() and a.id < b.id))
		"SLA":
			res.sort_custom(func(a, b): return a.sla_remaining() < b.sla_remaining())
		"Neueste":
			res.sort_custom(func(a, b): return a.id > b.id)
		_:
			res.sort_custom(func(a, b): return a.id < b.id)
	return res


# --------------------------------------------------------------------------
# Creation
# --------------------------------------------------------------------------
func _pick_reporter(tpl: Dictionary) -> String:
	var forced: String = tpl.get("context", {}).get("reporter", "")
	if forced != "":
		return forced
	var dept_filter: Array = tpl.get("context", {}).get("dept_filter", [])
	var candidates := []
	for id in EmployeeManager.staff_ids():
		var e := EmployeeManager.get_employee(id)
		if not dept_filter.is_empty() and not e["department"] in dept_filter:
			continue
		if DirectoryManager.get_user(e["username"]).is_empty():
			continue
		if not get_open_tickets_for(id).is_empty():
			continue
		if tpl["target"] == "employee_pc":
			var a := AssetManager.get_asset(e["desk"])
			if a.is_empty() or a["state"] != "ok" or a.get("malware", false):
				continue
			if NetworkManager.port_down(a["switch"], a["port"]):
				continue
		var w := 3.0 if e.get("present", false) else 1.0
		for _i in int(w):
			candidates.append(id)
	if candidates.is_empty():
		return ""
	return candidates[randi() % candidates.size()]


func _template_applicable(tpl: Dictionary) -> bool:
	if int(tpl["min_level"]) > ProgressionManager.level:
		return false
	if tpl.get("unique", false) and tpl["id"] in _unique_done:
		return false
	for t in get_open_tickets():
		if t.template_id == tpl["id"] and tpl["target"] in ["server", "network", "none", "display"]:
			return false
	var ctx: Dictionary = tpl.get("context", {})
	if ctx.has("server") and tpl["setup"].size() > 0:
		if not ServerManager.is_online(ctx["server"]):
			return false
	if tpl["id"] == "offboarding" and not DirectoryManager.get_user("praktikant.alt").get("enabled", false):
		return false
	if tpl["target"] == "display" and AssetManager.get_asset("MR-DISPLAY").get("state", "ok") != "ok":
		return false
	return true


func generate_random_ticket(source := "portal") -> Ticket:
	var pool := []
	var total := 0.0
	for id in templates:
		var tpl: Dictionary = templates[id]
		var w := float(tpl["weight"])
		if w <= 0 or not _template_applicable(tpl):
			continue
		if ProgressionManager.has_upgrade("self_service_pw") and id in ["pw_expired", "pw_forgotten", "account_locked"]:
			w *= 0.4
		pool.append([id, w])
		total += w
	if pool.is_empty():
		return null
	var r := randf() * total
	for p in pool:
		r -= p[1]
		if r <= 0:
			return create_ticket(p[0], "", source)
	return create_ticket(pool[-1][0], "", source)


func create_ticket(template_id: String, reporter := "", source := "portal", extra_ctx := {}, do_setup := true) -> Ticket:
	if not templates.has(template_id):
		push_error("Unknown ticket template %s" % template_id)
		return null
	var tpl: Dictionary = templates[template_id].duplicate(true)
	if reporter == "":
		reporter = _pick_reporter(tpl)
	if reporter == "":
		return null
	var t := Ticket.new()
	t.id = next_id
	next_id += 1
	t.template_id = template_id
	t.tpl = tpl
	t.reporter = reporter
	t.source = source
	var emp := EmployeeManager.get_employee(reporter)
	t.department = emp.get("department", "it")
	t.category = tpl["category"]
	var prios: Array = tpl["priority"]
	t.priority = prios[randi() % prios.size()]
	if "VIP" in emp.get("traits", []) and t.priority_index() < 3:
		t.priority = Ticket.PRIORITIES[t.priority_index() + 1]
	_build_context(t, emp, extra_ctx)
	t.title = t.fill(tpl["title"])
	var descs: Array = tpl["descriptions"]
	t.description = t.fill(descs[randi() % descs.size()])
	t.created_min = TimeManager.get_abs_minute()
	t.created_work = TimeManager.work_minutes
	t.due_work = t.created_work + Ticket.SLA_MINUTES[t.priority]
	t.add_history("Ticket erstellt über %s von %s" % [_source_name(source), emp.get("name", reporter)], "create")
	if do_setup:
		TicketWorld.apply_setup(t)
	if tpl.get("unique", false):
		_unique_done.append(template_id)
	tickets.append(t)
	_last_request_min = TimeManager.get_abs_minute()
	GameManager.stat("tickets_created")
	AudioManager.play("ticket", -3.0)
	GameManager.notify("Neues Ticket %s [%s]: %s" % [t.number, t.priority, t.title], "ticket")
	ticket_created.emit(t)
	tickets_changed.emit()
	return t


func _build_context(t: Ticket, emp: Dictionary, extra: Dictionary) -> void:
	var ctx := {}
	ctx.merge(t.tpl.get("context", {}), true)
	ctx.erase("dept_filter")
	ctx.erase("reporter")
	var dept: Dictionary = EmployeeManager.departments.get(emp.get("department", ""), {})
	ctx["first"] = emp.get("first", "")
	ctx["name"] = emp.get("name", "")
	ctx["username"] = emp.get("username", "")
	ctx["dept"] = dept.get("name", "")
	ctx["host"] = emp.get("desk", "")
	ctx["printer"] = dept.get("printer", "PR-IT")
	ctx["share"] = dept.get("share", "\\\\FS01\\Public")
	ctx["display"] = "MR-DISPLAY"
	if not ctx.has("group"):
		var share_group := "FS-Public-R"
		for g in dept.get("groups", []):
			if g.begins_with("FS-") and g.ends_with("-RW"):
				share_group = g
		ctx["group"] = share_group
	var a := AssetManager.get_asset(ctx["host"])
	if not a.is_empty():
		ctx["switch"] = a["switch"]
		ctx["port"] = a["port"]
	ctx["file"] = FILES[randi() % FILES.size()]
	ctx.merge(extra, true)
	if ctx.has("server") and not ctx.has("service"):
		ctx["service"] = ServerManager.defs[ctx["server"]].services[0] if ServerManager.defs.has(ctx["server"]) else ""
	t.context = ctx


func _source_name(source: String) -> String:
	match source:
		"phone": return "Telefon"
		"walkin": return "persönliches Gespräch"
		"monitoring": return "Monitoring"
		"event": return "Systemmeldung"
		"email": return "E-Mail"
	return "Self-Service-Portal"


## Ticket for a security incident while the player is not yet a security analyst.
func create_security_escalation(inc: Dictionary) -> void:
	var hosts: Array = inc.get("hosts", [])
	if inc["type"] == "malware" and hosts.size() == 1:
		var owner: String = AssetManager.get_asset(hosts[0]).get("owner", "")
		if owner != "" and owner != "player":
			var t := create_ticket("av_warning", owner, "monitoring", {}, false)
			if t:
				return
	if inc["type"] == "compromised":
		var emp_id := EmployeeManager.get_by_username(inc.get("user", ""))
		if emp_id != "":
			var t2 := create_ticket("phish_clicked", emp_id, "phone", {}, false)
			if t2:
				return
	# everything else is handled by the IT lead
	var tk := Ticket.new()
	tk.id = next_id
	next_id += 1
	tk.template_id = "security_escalation"
	tk.tpl = {"id": "security_escalation", "target": "none", "diagnostics": [], "causes": [], "solutions": [], "setup": [], "xp": 0, "money": 0}
	tk.title = "Sicherheitsvorfall: %s" % inc["title"]
	tk.description = "Automatische Eskalation an das Security-Team. Ralf Zimmermann übernimmt die Incident Response."
	tk.reporter = "zimmermann"
	tk.department = "it"
	tk.category = "Security"
	tk.priority = "CRITICAL"
	tk.status = "ESCALATED"
	tk.assignee = "zimmermann"
	tk.colleague_left = randi_range(50, 80)
	tk.context = {"incident": int(inc["id"])}
	tk.created_min = TimeManager.get_abs_minute()
	tk.created_work = TimeManager.work_minutes
	tk.due_work = tk.created_work + 60
	tk.add_history("Eskaliert an Ralf Zimmermann (Security)", "escalate")
	tickets.append(tk)
	ticket_created.emit(tk)
	tickets_changed.emit()


# --------------------------------------------------------------------------
# Phone calls & walk-ins
# --------------------------------------------------------------------------
func start_phone_call() -> void:
	if not pending_call.is_empty():
		return
	var tpl_id := _random_template_id(["employee_pc", "printer", "none"])
	if tpl_id == "":
		return
	var reporter := _pick_reporter(templates[tpl_id])
	if reporter == "":
		return
	pending_call = {"template": tpl_id, "reporter": reporter, "expires": TimeManager.get_abs_minute() + 8}
	_last_request_min = TimeManager.get_abs_minute()
	AudioManager.play("phone")
	GameManager.notify("Das Telefon an deinem Arbeitsplatz klingelt! (%s)" % EmployeeManager.get_employee(reporter)["name"], "phone")
	phone_ringing.emit(true)


func answer_call() -> Ticket:
	if pending_call.is_empty():
		return null
	var call := pending_call
	pending_call = {}
	phone_ringing.emit(false)
	var t := create_ticket(call["template"], call["reporter"], "phone")
	if t:
		EmployeeManager.change_satisfaction(call["reporter"], 4.0, "Anruf angenommen")
		t.assignee = "player"
		t.status = "IN PROGRESS"
		t.add_history("Anruf angenommen und Ticket direkt übernommen", "assign")
		for d in t.tpl["diagnostics"]:
			if d["mode"] == "interview":
				_record_diag(t, d)
				break
		GameManager.complete_objective("take_ticket")
		ticket_updated.emit(t)
	return t


func queue_walkin() -> void:
	var tpl_id := _random_template_id(["employee_pc"])
	if tpl_id == "":
		return
	var reporter := _pick_reporter(templates[tpl_id])
	if reporter == "" or not EmployeeManager.get_employee(reporter).get("present", false):
		return
	for w in walkins:
		if w["reporter"] == reporter:
			return
	walkins.append({"reporter": reporter, "template": tpl_id, "expires": TimeManager.get_abs_minute() + 40})
	_last_request_min = TimeManager.get_abs_minute()
	walkin_changed.emit()


func has_walkin(emp_id: String) -> bool:
	for w in walkins:
		if w["reporter"] == emp_id:
			return true
	return false


func accept_walkin(emp_id: String) -> Ticket:
	for i in walkins.size():
		if walkins[i]["reporter"] == emp_id:
			var w: Dictionary = walkins[i]
			walkins.remove_at(i)
			walkin_changed.emit()
			var t := create_ticket(w["template"], emp_id, "walkin")
			if t:
				EmployeeManager.change_satisfaction(emp_id, 5.0, "Persönlich geholfen")
				t.assignee = "player"
				t.status = "IN PROGRESS"
				for d in t.tpl["diagnostics"]:
					if d["mode"] == "interview":
						_record_diag(t, d)
						break
				GameManager.complete_objective("take_ticket")
				ticket_updated.emit(t)
			return t
	return null


func _random_template_id(targets: Array) -> String:
	var ids := []
	for id in templates:
		var tpl: Dictionary = templates[id]
		if float(tpl["weight"]) > 0 and tpl["target"] in targets and _template_applicable(tpl):
			ids.append(id)
	return "" if ids.is_empty() else ids[randi() % ids.size()]


# --------------------------------------------------------------------------
# Lifecycle actions
# --------------------------------------------------------------------------
func assign(t: Ticket, who: String) -> String:
	if not t.is_open():
		return "Ticket ist nicht offen."
	if who in EmployeeManager.colleagues():
		if colleague_load(who) >= COLLEAGUE_CAPACITY:
			return "%s ist ausgelastet (max. %d Tickets)." % [EmployeeManager.get_employee(who)["name"], COLLEAGUE_CAPACITY]
		t.assignee = who
		t.status = "ESCALATED"
		t.colleague_left = randi_range(70, 130)
		t.add_history("Zugewiesen an %s" % EmployeeManager.get_employee(who)["name"], "escalate")
		EmployeeManager.change_satisfaction(t.reporter, -2.0)
	else:
		t.assignee = "player"
		if t.status in ["OPEN", "ESCALATED"]:
			t.status = "IN PROGRESS"
		t.add_history("Übernommen von dir", "assign")
		GameManager.complete_objective("take_ticket")
	ticket_updated.emit(t)
	tickets_changed.emit()
	return ""


func colleague_load(who: String) -> int:
	var n := 0
	for t in tickets:
		if t.is_open() and t.assignee == who:
			n += 1
	return n


func escalate(t: Ticket) -> String:
	for c in EmployeeManager.colleagues():
		if colleague_load(c) < COLLEAGUE_CAPACITY:
			return assign(t, c)
	return "Alle Kollegen sind ausgelastet. Versuche es später erneut."


func set_priority(t: Ticket, prio: String) -> void:
	if prio == t.priority or not prio in Ticket.PRIORITIES:
		return
	t.add_history("Priorität geändert: %s → %s" % [t.priority, prio], "info")
	t.priority = prio
	t.due_work = t.created_work + Ticket.SLA_MINUTES[prio]
	ticket_updated.emit(t)
	tickets_changed.emit()


func set_waiting(t: Ticket, waiting: bool) -> void:
	if waiting and t.status != "WAITING" and t.is_open():
		t.status = "WAITING"
		t.waiting_since = TimeManager.work_minutes
		t.add_history("Status: Warten auf Rückmeldung (SLA pausiert)", "info")
	elif not waiting and t.status == "WAITING":
		t.due_work += TimeManager.work_minutes - t.waiting_since
		t.status = "IN PROGRESS"
		t.add_history("Bearbeitung fortgesetzt", "info")
	ticket_updated.emit(t)
	tickets_changed.emit()


func add_comment(t: Ticket, text: String) -> void:
	if text.strip_edges() == "":
		return
	t.add_history("Kommentar: %s" % text.strip_edges(), "comment")
	ticket_updated.emit(t)


func can_diagnose(t: Ticket, diag: Dictionary, onsite: bool) -> String:
	if t.assignee != "player":
		return "Übernimm das Ticket zuerst."
	match diag["mode"]:
		"onsite":
			if not onsite and not ProgressionManager.has_upgrade("remote_tools"):
				return "Nur vor Ort möglich - gehe zum Gerät (%s)." % t.target_id()
		"interview":
			pass
	return ""


func run_diagnostic(t: Ticket, diag_id: String) -> String:
	var d := t.get_diag(diag_id)
	if d.is_empty():
		return ""
	return _record_diag(t, d)


func _record_diag(t: Ticket, d: Dictionary) -> String:
	var result := TicketWorld.resolve_tokens(d["result"], t)
	if not d["id"] in t.diagnostics_done:
		t.diagnostics_done.append(d["id"])
	t.diag_log.append("[%s] %s: %s" % [TimeManager.get_time_string(), d["label"], result])
	t.add_history("Diagnose: %s" % d["label"], "diag")
	ticket_updated.emit(t)
	return result


func set_cause(t: Ticket, cause_id: String) -> void:
	t.cause = cause_id
	var label := cause_id
	for c in t.tpl["causes"]:
		if c["id"] == cause_id:
			label = c["label"]
	t.add_history("Ursache dokumentiert: %s" % label, "info")
	ticket_updated.emit(t)


func can_apply(t: Ticket, sol: Dictionary, onsite: bool) -> String:
	if t.assignee != "player":
		return "Übernimm das Ticket zuerst."
	if t.diagnostics_done.is_empty():
		return "Führe zuerst mindestens eine Diagnose durch."
	match sol["mode"]:
		"onsite":
			if not onsite:
				return "Diese Lösung muss vor Ort am Gerät durchgeführt werden (%s)." % t.target_id()
			if sol.get("item", "") != "" and not InventoryManager.has_item(sol["item"]):
				return "Du benötigst: %s (Hardwarelager)." % InventoryManager.item_name(sol["item"])
		"system":
			return "Führe diese Aktion im passenden Programm aus und klicke dann auf 'Prüfen'."
	return ""


## Executes a remote/onsite solution. Returns [success, message].
func apply_solution(t: Ticket, sol_id: String) -> Array:
	var sol := t.get_solution(sol_id)
	if sol.is_empty():
		return [false, "Unbekannte Lösung."]
	if not sol_id in t.solutions_applied:
		t.solutions_applied.append(sol_id)
	if sol["correct"]:
		if sol.get("item", "") != "":
			InventoryManager.remove_item(sol["item"])
			if sol.get("returns", "") != "":
				InventoryManager.add_item(sol["returns"])
		TicketWorld.apply_effect(sol.get("effect", "none"), t)
		t.fixed = true
		t.add_history("Lösung durchgeführt: %s ✔" % t.fill(sol["label"]), "solution")
		AudioManager.play("success", -4.0)
		ticket_updated.emit(t)
		return [true, "Lösung erfolgreich durchgeführt. Du kannst das Ticket jetzt mit Ursache abschließen."]
	t.add_history("Lösung versucht: %s ✘ - %s" % [t.fill(sol["label"]), sol["fail"]], "fail")
	EmployeeManager.change_satisfaction(t.reporter, -4.0)
	GameManager.stat("wrong_fixes")
	AudioManager.play("error", -4.0)
	ticket_updated.emit(t)
	return [false, sol["fail"]]


## Verifies a system solution against the simulation.
func verify_solution(t: Ticket, sol_id: String) -> Array:
	var sol := t.get_solution(sol_id)
	if sol.is_empty() or sol["mode"] != "system":
		return [false, "Keine prüfbare Lösung."]
	if t.diagnostics_done.is_empty():
		return [false, "Führe zuerst mindestens eine Diagnose durch."]
	if TicketWorld.eval_check(sol.get("check", {}), t):
		if not sol_id in t.solutions_applied:
			t.solutions_applied.append(sol_id)
		t.fixed = true
		t.add_history("Prüfung erfolgreich: %s ✔" % t.fill(sol["label"]), "solution")
		ticket_updated.emit(t)
		return [true, "Prüfung erfolgreich - das System ist wieder in Ordnung."]
	return [false, "Prüfung fehlgeschlagen: das Problem besteht weiterhin. Führe die Aktion im entsprechenden Programm durch."]


func resolve(t: Ticket, resolution_text: String) -> Array:
	if t.assignee != "player":
		return [false, "Übernimm das Ticket zuerst."]
	if t.cause == "":
		return [false, "Dokumentiere zuerst die Ursache."]
	# system checks are re-evaluated live
	var fixed := false
	for sol in t.tpl["solutions"]:
		if not sol["correct"]:
			continue
		if sol["mode"] == "system":
			if TicketWorld.eval_check(sol.get("check", {}), t):
				fixed = true
		elif sol["id"] in t.solutions_applied:
			fixed = true
	if not fixed or not TicketWorld.world_fixed(t):
		t.add_history("Lösungsversuch abgelehnt - Problem besteht weiterhin", "fail")
		ticket_updated.emit(t)
		return [false, "Das Problem besteht weiterhin! Wende zuerst eine wirksame Lösung an."]
	var cause_ok := t.cause == t.correct_cause()
	var base_xp := int(t.tpl.get("xp", 40))
	var money := int(t.tpl.get("money", 15))
	var quality := 100
	var wrong := 0
	for s in t.solutions_applied:
		if not t.get_solution(s).get("correct", false):
			wrong += 1
	quality -= wrong * 20
	if not cause_ok:
		quality -= 40
	if t.sla_breached:
		quality -= 20
	quality = clampi(quality, 10, 100)
	t.quality = quality
	t.status = "RESOLVED"
	t.resolved_min = TimeManager.get_abs_minute()
	t.resolution = resolution_text if resolution_text.strip_edges() != "" else "Problem behoben."
	t.add_history("Gelöst (Qualität %d%%)%s" % [quality, "" if cause_ok else " - Ursache falsch dokumentiert!"], "resolve")
	var xp := int(base_xp * quality / 100.0) + (10 if not t.sla_breached else 0)
	ProgressionManager.add_xp(xp, "Ticket %s gelöst" % t.number)
	ProgressionManager.add_money(int(money * quality / 100.0))
	EmployeeManager.change_satisfaction(t.reporter, 8.0 * quality / 100.0 + 2.0, "Problem gelöst")
	GameManager.stat("tickets_resolved")
	GameManager.complete_objective("first_resolve")
	AudioManager.play("success")
	ticket_updated.emit(t)
	tickets_changed.emit()
	var msg := "Ticket gelöst! +%d XP." % xp
	if not cause_ok:
		msg += " Die dokumentierte Ursache war falsch - Abzug bei der Qualität."
	return [true, msg]


func close(t: Ticket) -> void:
	if t.status == "RESOLVED":
		t.status = "CLOSED"
		t.add_history("Ticket geschlossen", "close")
		ticket_updated.emit(t)
		tickets_changed.emit()


# --------------------------------------------------------------------------
# Simulation tick
# --------------------------------------------------------------------------
func on_minute() -> void:
	var now := TimeManager.get_abs_minute()
	var work := TimeManager.is_work_hours()
	for t in tickets:
		if not t.is_open():
			if t.status == "RESOLVED" and now - t.resolved_min > 90:
				t.status = "CLOSED"
				t.add_history("Automatisch geschlossen (Nutzer bestätigt)", "close")
				ticket_updated.emit(t)
			continue
		if work and t.status != "WAITING" and not t.sla_breached and TimeManager.work_minutes > t.due_work:
			t.sla_breached = true
			t.add_history("SLA VERLETZT!", "sla")
			GameManager.stat("sla_breaches")
			EmployeeManager.change_satisfaction(t.reporter, -8.0, "SLA verletzt")
			GameManager.notify("SLA-Verletzung: %s %s" % [t.number, t.title], "error")
			ticket_updated.emit(t)
		if t.assignee != "" and t.assignee != "player" and work:
			t.colleague_left -= 1
			if t.colleague_left <= 0:
				_colleague_finish(t)
	if not pending_call.is_empty() and now > int(pending_call["expires"]):
		var call := pending_call
		pending_call = {}
		phone_ringing.emit(false)
		var t2 := create_ticket(call["template"], call["reporter"], "email")
		if t2:
			EmployeeManager.change_satisfaction(call["reporter"], -4.0, "Niemand ging ans Telefon")
	for i in range(walkins.size() - 1, -1, -1):
		if now > int(walkins[i]["expires"]):
			var w: Dictionary = walkins[i]
			walkins.remove_at(i)
			walkin_changed.emit()
			create_ticket(w["template"], w["reporter"], "portal")
			EmployeeManager.change_satisfaction(w["reporter"], -3.0)
	if work:
		_check_impacts()
		_maybe_generate()


func _maybe_generate() -> void:
	var lvl := ProgressionManager.level
	var player_queue := 0
	for t in tickets:
		if t.is_open() and (t.assignee == "" or t.assignee == "player"):
			player_queue += 1
	if player_queue >= 5 + lvl:
		return
	var now := TimeManager.get_abs_minute()
	if _last_request_min < 0:
		# first minute of the day / after loading: start the clock, first
		# request comes within a few minutes
		_last_request_min = now - IDLE_GUARANTEE + 3
	var waiting := now - _last_request_min
	var guarantee := IDLE_GUARANTEE if player_queue == 0 else BUSY_GUARANTEE
	if waiting >= guarantee and pending_call.is_empty() and walkins.is_empty():
		if generate_random_ticket() == null:
			start_phone_call()
		if now - _last_request_min >= guarantee:
			_last_request_min = now - guarantee + 5  # nothing possible: retry in 5 min
		return
	var rate := (1.0 / REQUEST_INTERVAL) * (1.0 + 0.08 * (lvl - 1))
	if TimeManager.is_lunch():
		rate *= 0.5
	var r := randf()
	if r < rate * 0.65:
		generate_random_ticket()
	elif r < rate * 0.85:
		start_phone_call()
	elif r < rate:
		queue_walkin()


func _check_impacts() -> void:
	for key in IMPACT:
		var parts: PackedStringArray = key.split(":")
		var down := not ServerManager.is_service_available(parts[0], parts[1])
		if down:
			_outage_minutes[key] = _outage_minutes.get(key, 0) + 1
		else:
			_outage_minutes.erase(key)
			continue
		if _outage_minutes[key] == 12:
			var tpl_id: String = IMPACT[key]
			var exists := false
			for t in get_open_tickets():
				if t.template_id == tpl_id:
					exists = true
			if not exists:
				var t := create_ticket(tpl_id, "", "portal", {"server": parts[0], "service": parts[1]}, false)
				if t and int(templates[tpl_id]["min_level"]) > ProgressionManager.level:
					assign(t, "zimmermann")


func _on_server_alert(server: String, text: String, severity: String) -> void:
	if ProgressionManager.level < 2:
		return
	var key := "%s:%s" % [server, text.get_slice(" ", 0)]
	if _alert_tickets.has(key):
		var existing := get_ticket(int(_alert_tickets[key]))
		if existing and existing.is_open():
			return
	var s := ServerManager.get_server(server)
	var tpl_id := ""
	var ctx := {"server": server}
	if s["power"] != "on":
		tpl_id = "server_offline"
	elif "Temperatur" in text:
		tpl_id = "overheat"
	elif "Datenträger" in text:
		tpl_id = "disk_full"
	elif "CPU" in text:
		tpl_id = "erp_slow"
	elif "Dienst" in text:
		var svc := text.trim_prefix("Dienst ").trim_suffix(" nicht aktiv")
		ctx["service"] = svc
		tpl_id = "share_offline" if server == "FS01" and svc == "SMB" else ("mail_send" if server == "MAIL01" else "")
		if tpl_id == "":
			tpl_id = "server_offline"
	if tpl_id == "":
		return
	for t in get_open_tickets():
		if t.template_id == tpl_id and t.context.get("server", "") == server:
			return
	var t2 := create_ticket(tpl_id, "zimmermann" if tpl_id in ["server_offline", "overheat"] else "", "monitoring", ctx, false)
	if t2:
		t2.title = "[Monitoring] %s: %s" % [server, text]
		_alert_tickets[key] = t2.id
		AudioManager.play("alarm", -6.0)


func _on_backup_finished(server: String, status: String) -> void:
	if status != "failed" or ProgressionManager.level < 3:
		return
	for t in get_open_tickets():
		if t.template_id == "backup_failed" and t.context.get("server", "") == server:
			return
	create_ticket("backup_failed", "zimmermann", "monitoring", {"server": server}, false)


func _colleague_finish(t: Ticket) -> void:
	var who: String = EmployeeManager.get_employee(t.assignee).get("name", t.assignee)
	if t.template_id == "security_escalation":
		SecurityManager.auto_resolve_incident(int(t.context.get("incident", 0)))
	else:
		TicketWorld.auto_fix(t)
	t.status = "RESOLVED"
	t.resolved_min = TimeManager.get_abs_minute()
	t.resolution = "Gelöst durch %s." % who
	t.add_history("Gelöst durch %s" % who, "resolve")
	EmployeeManager.change_satisfaction(t.reporter, 4.0)
	GameManager.notify("%s hat %s gelöst." % [who, t.number], "info")
	ticket_updated.emit(t)
	tickets_changed.emit()


func on_day_start(_day: int) -> void:
	_last_request_min = -1


func to_dict() -> Dictionary:
	var arr := []
	for t in tickets:
		arr.append(t.to_dict())
	return {"tickets": arr, "next_id": next_id, "walkins": walkins, "unique": _unique_done}


func from_dict(d: Dictionary) -> void:
	tickets.clear()
	for td in d.get("tickets", []):
		tickets.append(Ticket.from_dict(td))
	next_id = int(d.get("next_id", 1042))
	walkins = d.get("walkins", [])
	for w in walkins:
		w["expires"] = int(w["expires"])
	_unique_done = d.get("unique", [])
	pending_call = {}
	_last_request_min = -1
