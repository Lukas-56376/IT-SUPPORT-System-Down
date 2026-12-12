extends Node
## Backup jobs for every server, nightly runs, failure causes, restore tests
## and file/server restores (used by tickets and incident recovery).

signal backups_changed
signal job_finished(server: String, status: String)

const FAIL_TEXT := {
	"storage_full": "Backup-Ziel voll: kein freier Speicher auf dem Backup-Repository",
	"credentials": "Anmeldung fehlgeschlagen: Passwort des Dienstkontos svc_backup abgelaufen",
	"agent": "Backup-Agent auf dem Zielsystem antwortet nicht",
	"target_offline": "Zielsystem während der Sicherung nicht erreichbar",
	"tape": "Bandlaufwerk meldet Lesefehler",
	"bkp_offline": "Backup-Server nicht verfügbar",
}
const FIX_FOR := {
	"storage_full": "prune", "credentials": "credentials", "agent": "agent", "tape": "tape",
	"target_offline": "rerun", "bkp_offline": "rerun",
}

var jobs := {}
var storage := {}
var running := {}           # server -> minutes left
var testing := {}           # server -> minutes left
var restore_requests := []  # [{id, file, server, done}]
var pending_cause := ""     # cause injected for the next runs (events)
var _req_id := 1


func reset_state() -> void:
	jobs.clear()
	running.clear()
	testing.clear()
	restore_requests.clear()
	pending_cause = ""
	for id in ServerManager.order:
		if id == "BKP01":
			continue
		jobs[id] = {"server": id, "schedule": "22:00", "last_day": 0, "last_status": "success",
			"last_size": snappedf(ServerManager.defs[id].base_disk_used * randf_range(0.4, 0.7), 1.0),
			"reason": "", "verified": randf() > 0.5, "corrupt": false, "history": [], "enabled": true}
	storage = {"capacity": 8000.0, "used": 5200.0, "retention_days": 30}


func capacity() -> float:
	return storage["capacity"] * (2.0 if ProgressionManager.has_upgrade("backup_storage") else 1.0)


func storage_pct() -> float:
	return storage["used"] / capacity() * 100.0


func bkp_available() -> bool:
	return ServerManager.is_service_available("BKP01", "Backup-Engine")


func failed_jobs() -> Array:
	var res := []
	for id in jobs:
		if jobs[id]["last_status"] == "failed":
			res.append(id)
	return res


func _determine_result(server: String) -> String:
	if not bkp_available():
		return "bkp_offline"
	if not ServerManager.is_online(server):
		return "target_offline"
	if storage_pct() > 97.0:
		return "storage_full"
	var svc := DirectoryManager.get_user("svc_backup")
	if not svc.is_empty() and (svc["password_expired"] or not svc["enabled"]):
		return "credentials"
	if pending_cause != "":
		return pending_cause
	return ""


func run_backup(server: String) -> String:
	if not jobs.has(server):
		return "Kein Backup-Job für diesen Server."
	if running.has(server):
		return "Sicherung läuft bereits."
	if not bkp_available():
		return "Backup-Server BKP01 nicht verfügbar."
	running[server] = 3
	backups_changed.emit()
	return ""


func _finish(server: String) -> void:
	var job: Dictionary = jobs[server]
	var cause := _determine_result(server)
	job["last_day"] = TimeManager.day
	if cause == "":
		job["last_status"] = "success"
		job["reason"] = ""
		job["corrupt"] = randf() < 0.06
		job["verified"] = false
		job["last_size"] = snappedf(ServerManager.servers[server]["disk_used"] * randf_range(0.4, 0.7), 1.0)
		storage["used"] = minf(storage["used"] + job["last_size"] * 0.05, capacity())
	else:
		job["last_status"] = "failed"
		job["reason"] = cause
	job["history"].append({"day": TimeManager.day, "status": job["last_status"], "reason": job["reason"]})
	while job["history"].size() > 10:
		job["history"].pop_front()
	ServerManager.log_event("BKP01", "INFO" if cause == "" else "ERROR",
		"Sicherung %s: %s" % [server, "erfolgreich" if cause == "" else FAIL_TEXT.get(cause, cause)])
	job_finished.emit(server, job["last_status"])
	backups_changed.emit()


func test_restore(server: String) -> String:
	if not jobs.has(server):
		return "Kein Backup-Job."
	if jobs[server]["last_status"] != "success":
		return "Es gibt keine erfolgreiche Sicherung zum Testen."
	if not bkp_available():
		return "Backup-Server BKP01 nicht verfügbar."
	testing[server] = 3
	backups_changed.emit()
	return ""


func _finish_test(server: String) -> void:
	var job: Dictionary = jobs[server]
	if job["corrupt"]:
		job["last_status"] = "failed"
		job["reason"] = "agent"
		job["verified"] = false
		ServerManager.log_event("BKP01", "ERROR", "Wiederherstellungstest %s: Prüfsummenfehler - Sicherung unbrauchbar!" % server)
		GameManager.notify("Wiederherstellungstest %s FEHLGESCHLAGEN - Sicherung beschädigt. Neue Sicherung erstellen!" % server, "error")
	else:
		job["verified"] = true
		ServerManager.log_event("BKP01", "INFO", "Wiederherstellungstest %s erfolgreich" % server)
		GameManager.notify("Wiederherstellungstest %s erfolgreich." % server, "success")
		ProgressionManager.add_xp(10, "Restore-Test")
	backups_changed.emit()


## Fix the cause of a failed job. action: prune / credentials / agent / tape / rerun
func apply_fix(server: String, action: String) -> String:
	var job: Dictionary = jobs.get(server, {})
	if job.is_empty() or job["last_status"] != "failed":
		return "Dieser Job hat keinen Fehler."
	var needed: String = FIX_FOR.get(job["reason"], "rerun")
	match action:
		"prune":
			storage["used"] = maxf(storage["used"] * 0.7, 2000.0)
		"credentials":
			var err := DirectoryManager.reset_password("svc_backup")
			if err != "":
				return err
		"agent":
			pass
		"tape":
			if ServerManager.is_online("BKP01"):
				ServerManager.set_service("BKP01", "Bandlaufwerk", "restart")
	if action != needed and needed != "rerun":
		ServerManager.log_event("BKP01", "WARN", "Maßnahme '%s' hat den Fehler von %s nicht behoben" % [action, server])
		return "Die Maßnahme hat den Fehler nicht behoben. Lies die Fehlermeldung genau."
	if pending_cause == job["reason"]:
		pending_cause = ""
	job["reason"] = ""
	job["last_status"] = "pending"
	backups_changed.emit()
	return run_backup(server)


func backup_ok(server: String) -> bool:
	var job: Dictionary = jobs.get(server, {})
	return not job.is_empty() and job["last_status"] == "success"


func add_restore_request(file: String, server := "FS01") -> int:
	var id := _req_id
	_req_id += 1
	restore_requests.append({"id": id, "file": file, "server": server, "done": false})
	backups_changed.emit()
	return id


func restore_file(req_id: int) -> String:
	for r in restore_requests:
		if int(r["id"]) == req_id:
			if r["done"]:
				return "Bereits wiederhergestellt."
			if not bkp_available():
				return "Backup-Server BKP01 nicht verfügbar."
			if not ServerManager.is_online(r["server"]):
				return "Zielserver %s ist offline." % r["server"]
			if not backup_ok(r["server"]):
				return "Keine gültige Sicherung von %s vorhanden!" % r["server"]
			if jobs[r["server"]]["corrupt"]:
				return "Wiederherstellung fehlgeschlagen: Sicherung beschädigt. Erst neue Sicherung erstellen."
			r["done"] = true
			ServerManager.log_event("BKP01", "INFO", "Datei %s auf %s wiederhergestellt" % [r["file"], r["server"]])
			backups_changed.emit()
			return ""
	return "Anfrage nicht gefunden."


func is_restored(req_id: int) -> bool:
	for r in restore_requests:
		if int(r["id"]) == req_id:
			return r["done"]
	return false


func restore_server(server: String) -> String:
	if not bkp_available():
		return "Backup-Server BKP01 nicht verfügbar."
	if not backup_ok(server) or jobs[server]["corrupt"]:
		return "Keine gültige Sicherung von %s vorhanden!" % server
	ServerManager.log_event(server, "INFO", "Vollständige Wiederherstellung aus Sicherung vom Tag %d" % jobs[server]["last_day"])
	backups_changed.emit()
	return ""


func on_minute() -> void:
	for s in running.keys():
		running[s] -= 1
		if running[s] <= 0:
			running.erase(s)
			_finish(s)
	for s in testing.keys():
		testing[s] -= 1
		if testing[s] <= 0:
			testing.erase(s)
			_finish_test(s)


func on_day_end(_day: int) -> void:
	# nightly backup window
	for s in jobs:
		if jobs[s]["enabled"]:
			_finish(s)
	storage["used"] = minf(storage["used"] + randf_range(60, 140), capacity())


func to_dict() -> Dictionary:
	return {"jobs": jobs, "storage": storage, "restore_requests": restore_requests, "pending_cause": pending_cause, "req_id": _req_id}


func from_dict(d: Dictionary) -> void:
	jobs = d.get("jobs", jobs)
	for s in jobs:
		jobs[s]["last_day"] = int(jobs[s]["last_day"])
	storage = d.get("storage", storage)
	restore_requests = d.get("restore_requests", [])
	for r in restore_requests:
		r["id"] = int(r["id"])
	pending_cause = d.get("pending_cause", "")
	_req_id = int(d.get("req_id", 1))
