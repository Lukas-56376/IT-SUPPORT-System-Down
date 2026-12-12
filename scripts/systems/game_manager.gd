extends Node
## Global game state: session lifecycle (new/load/main menu), notifications,
## modal-UI tracking, objectives, daily statistics and the day/night cycle.
##
## Every simulation manager implements the same small interface which this
## node drives:
##   reset_state()          - fresh new game
##   to_dict() / from_dict() - savegame serialisation
##   on_day_start(day)      - optional, called every morning
##   on_day_end(day)        - optional, nightly processing

signal notification_posted(text: String, kind: String)
signal game_started
signal ui_blocking_changed(blocked: bool)
signal objectives_changed
signal day_report_ready(report: Dictionary)
signal day_started(day: int)
signal request_open_computer(context: Dictionary)
signal stats_changed

const GAME_SCENE := "res://scenes/main/game.tscn"
const MENU_SCENE := "res://scenes/main/main_menu.tscn"

const TUTORIAL := [
	{"id": "go_desk", "text": "Gehe zu deinem Arbeitsplatz in der IT-Abteilung und benutze den PC"},
	{"id": "take_ticket", "text": "Übernimm in TicketDesk ein Ticket"},
	{"id": "first_resolve", "text": "Löse dein erstes Ticket (Diagnose → Ursache → Lösung)"},
	{"id": "read_mail", "text": "Lies die Willkommens-Mail im Mail Client"},
	{"id": "visit_storage", "text": "Besuche das Hardwarelager und sieh dir den Bestand an"},
]

var mode := "career"           # career | sandbox
var current_slot := -1
var game_active := false
var day_in_progress := false
var player_name := "Alex"
var objectives: Array = []      # [{id,text,done}]
var daily := {}
var lifetime := {}
var world_snapshot := {}       # player / npc positions restored on load
var _ui_block := 0
var _loading := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_connect_clock")


func _connect_clock() -> void:
	TimeManager.minute_passed.connect(_on_minute)
	TimeManager.hour_passed.connect(_on_hour)


## Central simulation tick: every manager with on_minute()/on_hour() is driven
## from here so the update order is deterministic.
func _on_minute(_abs_minute: int) -> void:
	if not game_active:
		return
	for m in managers():
		if m.has_method("on_minute"):
			m.on_minute()


func _on_hour(_hour: int) -> void:
	if not game_active:
		return
	for m in managers():
		if m.has_method("on_hour"):
			m.on_hour()


func managers() -> Array:
	return [ProgressionManager, TimeManager, EmployeeManager, DirectoryManager, AssetManager,
		NetworkManager, ServerManager, BackupManager, SecurityManager, MailManager,
		InventoryManager, TicketManager, EventManager]


# --------------------------------------------------------------------------
# Session lifecycle
# --------------------------------------------------------------------------
func start_new_game(game_mode := "career", slot := 1) -> void:
	mode = game_mode
	current_slot = slot
	_ui_block = 0
	objectives.clear()
	for o in TUTORIAL:
		objectives.append({"id": o["id"], "text": o["text"], "done": false})
	world_snapshot = {}
	lifetime = {"tickets_resolved": 0, "days": 0, "incidents": 0, "phishing_caught": 0}
	_reset_daily()
	for m in managers():
		m.reset_state()
	if mode == "sandbox":
		ProgressionManager.apply_sandbox()
	game_active = true
	day_in_progress = true
	get_tree().paused = false
	get_tree().change_scene_to_file(GAME_SCENE)
	call_deferred("_after_start", true)


func load_game(slot: int) -> bool:
	var data: Dictionary = SaveManager.read_slot(slot)
	if data.is_empty():
		notify("Spielstand konnte nicht geladen werden.", "error")
		return false
	_loading = true
	_ui_block = 0
	current_slot = slot
	var g: Dictionary = data.get("game", {})
	mode = g.get("mode", "career")
	objectives = g.get("objectives", [])
	daily = g.get("daily", {})
	lifetime = g.get("lifetime", {})
	world_snapshot = data.get("world", {})
	for m in managers():
		m.reset_state()
	for m in managers():
		var key: String = m.name
		if data.has(key):
			m.from_dict(data[key])
	game_active = true
	day_in_progress = true
	_loading = false
	get_tree().paused = false
	get_tree().change_scene_to_file(GAME_SCENE)
	call_deferred("_after_start", false)
	return true


func _after_start(fresh: bool) -> void:
	game_started.emit()
	if fresh:
		TimeManager.running = true
		day_started.emit(TimeManager.day)
		for m in managers():
			if m.has_method("on_day_start"):
				m.on_day_start(TimeManager.day)
		MailManager.send_welcome_mails()
		notify("Willkommen bei der Nordwind Logistik GmbH! Dein erster Arbeitstag beginnt.", "info")
	else:
		TimeManager.running = true
		notify("Spielstand geladen.", "success")


func go_to_main_menu() -> void:
	game_active = false
	TimeManager.running = false
	_ui_block = 0
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)


func to_dict() -> Dictionary:
	return {"mode": mode, "objectives": objectives, "daily": daily, "lifetime": lifetime}


# --------------------------------------------------------------------------
# Notifications / modal UI
# --------------------------------------------------------------------------
func notify(text: String, kind := "info") -> void:
	notification_posted.emit(text, kind)


func push_ui() -> void:
	_ui_block += 1
	if _ui_block == 1:
		ui_blocking_changed.emit(true)


func pop_ui() -> void:
	_ui_block = maxi(0, _ui_block - 1)
	if _ui_block == 0:
		ui_blocking_changed.emit(false)


func is_ui_blocking() -> bool:
	return _ui_block > 0


# --------------------------------------------------------------------------
# Objectives & statistics
# --------------------------------------------------------------------------
func complete_objective(id: String) -> void:
	for o in objectives:
		if o["id"] == id and not o["done"]:
			o["done"] = true
			notify("Aufgabe erledigt: %s" % o["text"], "success")
			ProgressionManager.add_xp(15, "Tutorial")
			objectives_changed.emit()
			return


func add_objective(id: String, text: String) -> void:
	for o in objectives:
		if o["id"] == id:
			return
	objectives.append({"id": id, "text": text, "done": false})
	objectives_changed.emit()


func stat(key: String, amount := 1) -> void:
	daily[key] = daily.get(key, 0) + amount
	if lifetime.has(key):
		lifetime[key] = lifetime.get(key, 0) + amount
	stats_changed.emit()


func _reset_daily() -> void:
	daily = {"tickets_resolved": 0, "tickets_created": 0, "sla_breaches": 0, "incidents": 0,
		"incidents_closed": 0, "phishing_caught": 0, "phishing_missed": 0, "xp": 0, "money": 0,
		"wrong_fixes": 0, "events": []}


# --------------------------------------------------------------------------
# Day cycle
# --------------------------------------------------------------------------
func end_day() -> void:
	if not day_in_progress:
		return
	day_in_progress = false
	TimeManager.running = false
	var report := build_day_report()
	for m in managers():
		if m.has_method("on_day_end"):
			m.on_day_end(TimeManager.day)
	var salary := ProgressionManager.get_salary()
	var bonus := int(salary * report["bonus_factor"])
	ProgressionManager.add_money(salary + bonus, "Tageslohn")
	report["salary"] = salary
	report["bonus"] = bonus
	lifetime["days"] = lifetime.get("days", 0) + 1
	day_report_ready.emit(report)


func build_day_report() -> Dictionary:
	var open_tickets := TicketManager.get_open_tickets().size()
	var sat := EmployeeManager.average_satisfaction()
	var avail := ServerManager.daily_availability()
	var resolved: int = daily.get("tickets_resolved", 0)
	var breaches: int = daily.get("sla_breaches", 0)
	var score := 50.0
	score += resolved * 6.0
	score -= breaches * 8.0
	score -= open_tickets * 2.0
	score += (sat - 60.0) * 0.6
	score += (avail - 97.0) * 3.0
	score += daily.get("phishing_caught", 0) * 4.0
	score -= daily.get("phishing_missed", 0) * 6.0
	score += daily.get("incidents_closed", 0) * 8.0
	score = clampf(score, 0.0, 100.0)
	var grade := "F"
	if score >= 90: grade = "A"
	elif score >= 75: grade = "B"
	elif score >= 60: grade = "C"
	elif score >= 45: grade = "D"
	elif score >= 30: grade = "E"
	return {
		"day": TimeManager.day, "weekday": TimeManager.get_weekday_name(),
		"resolved": resolved, "created": daily.get("tickets_created", 0), "open": open_tickets,
		"sla_breaches": breaches, "satisfaction": sat, "availability": avail,
		"incidents": daily.get("incidents", 0), "incidents_closed": daily.get("incidents_closed", 0),
		"phishing_caught": daily.get("phishing_caught", 0), "phishing_missed": daily.get("phishing_missed", 0),
		"wrong_fixes": daily.get("wrong_fixes", 0), "xp": daily.get("xp", 0),
		"events": daily.get("events", []), "score": int(score), "grade": grade,
		"bonus_factor": clampf((score - 50.0) / 100.0, 0.0, 0.5),
	}


func start_next_day() -> void:
	TimeManager.advance_to_next_day()
	_reset_daily()
	world_snapshot = {}
	day_in_progress = true
	for m in managers():
		if m.has_method("on_day_start"):
			m.on_day_start(TimeManager.day)
	TimeManager.running = true
	day_started.emit(TimeManager.day)
	SaveManager.save_slot(0)
	notify("Neuer Arbeitstag: %s, Tag %d" % [TimeManager.get_weekday_name(), TimeManager.day], "info")
