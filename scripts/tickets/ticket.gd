class_name Ticket
extends RefCounted
## A single ITSM ticket. Holds a full copy of its template (`tpl`) so dynamic
## tickets (monitoring alarms, escalations) work the same as generated ones.

const PRIORITIES := ["LOW", "MEDIUM", "HIGH", "CRITICAL"]
const STATUSES := ["OPEN", "IN PROGRESS", "WAITING", "ESCALATED", "RESOLVED", "CLOSED"]
const SLA_MINUTES := {"LOW": 480, "MEDIUM": 240, "HIGH": 120, "CRITICAL": 60}
const CATEGORIES := ["Hardware", "Software", "Network", "Account", "Server", "Security", "Printer", "Email", "Access Management"]

var id := 0
var template_id := ""
var tpl := {}
var title := ""
var description := ""
var reporter := ""
var department := ""
var priority := "MEDIUM"
var category := "Software"
var status := "OPEN"
var source := "portal"
var created_min := 0
var created_work := 0.0
var due_work := 0.0
var sla_breached := false
var assignee := ""
var context := {}
var diagnostics_done: Array = []
var diag_log: Array = []
var cause := ""
var solutions_applied: Array = []
var fixed := false
var resolution := ""
var history: Array = []
var resolved_min := 0
var waiting_since := 0.0
var colleague_left := 0
var quality := 0


var number: String:
	get:
		return "INC-%05d" % id


func is_open() -> bool:
	return status in ["OPEN", "IN PROGRESS", "WAITING", "ESCALATED"]


func priority_index() -> int:
	return PRIORITIES.find(priority)


func sla_remaining() -> float:
	if not is_open():
		return 0.0
	if status == "WAITING":
		return due_work - waiting_since
	return due_work - TimeManager.work_minutes


func add_history(text: String, kind := "info") -> void:
	history.append({"t": TimeManager.get_abs_minute(), "text": text, "kind": kind})


func target_type() -> String:
	return tpl.get("target", "none")


func target_id() -> String:
	match target_type():
		"employee_pc": return context.get("host", "")
		"printer": return context.get("printer", "")
		"display": return context.get("display", "")
		"server": return context.get("server", "")
		"network": return context.get("device", "")
	return ""


func get_diag(diag_id: String) -> Dictionary:
	for d in tpl.get("diagnostics", []):
		if d["id"] == diag_id:
			return d
	return {}


func get_solution(sol_id: String) -> Dictionary:
	for s in tpl.get("solutions", []):
		if s["id"] == sol_id:
			return s
	return {}


func correct_cause() -> String:
	for c in tpl.get("causes", []):
		if c["correct"]:
			return c["id"]
	return ""


## Replace {placeholders} with context values.
func fill(text: String) -> String:
	var out := text
	for k in context:
		var v = context[k]
		if v is String or v is int or v is float:
			out = out.replace("{%s}" % k, str(v))
	return out


func to_dict() -> Dictionary:
	return {
		"id": id, "template_id": template_id, "tpl": tpl, "title": title, "description": description,
		"reporter": reporter, "department": department, "priority": priority, "category": category,
		"status": status, "source": source, "created_min": created_min, "created_work": created_work,
		"due_work": due_work, "sla_breached": sla_breached, "assignee": assignee, "context": context,
		"diagnostics_done": diagnostics_done, "diag_log": diag_log, "cause": cause,
		"solutions_applied": solutions_applied, "fixed": fixed, "resolution": resolution,
		"history": history, "resolved_min": resolved_min, "waiting_since": waiting_since,
		"colleague_left": colleague_left, "quality": quality,
	}


static func from_dict(d: Dictionary) -> Ticket:
	var t := Ticket.new()
	t.id = int(d["id"])
	t.template_id = d.get("template_id", "")
	t.tpl = d.get("tpl", {})
	t.title = d.get("title", "")
	t.description = d.get("description", "")
	t.reporter = d.get("reporter", "")
	t.department = d.get("department", "")
	t.priority = d.get("priority", "MEDIUM")
	t.category = d.get("category", "Software")
	t.status = d.get("status", "OPEN")
	t.source = d.get("source", "portal")
	t.created_min = int(d.get("created_min", 0))
	t.created_work = float(d.get("created_work", 0))
	t.due_work = float(d.get("due_work", 0))
	t.sla_breached = bool(d.get("sla_breached", false))
	t.assignee = d.get("assignee", "")
	t.context = d.get("context", {})
	if t.context.has("restore_id"):
		t.context["restore_id"] = int(t.context["restore_id"])
	if t.context.has("port"):
		t.context["port"] = int(t.context["port"])
	t.diagnostics_done = d.get("diagnostics_done", [])
	t.diag_log = d.get("diag_log", [])
	t.cause = d.get("cause", "")
	t.solutions_applied = d.get("solutions_applied", [])
	t.fixed = bool(d.get("fixed", false))
	t.resolution = d.get("resolution", "")
	t.history = d.get("history", [])
	t.resolved_min = int(d.get("resolved_min", 0))
	t.waiting_since = float(d.get("waiting_since", 0))
	t.colleague_left = int(d.get("colleague_left", 0))
	t.quality = int(d.get("quality", 0))
	return t
