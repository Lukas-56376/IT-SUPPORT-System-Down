extends WorldObject
## Backup tape library.

var _t := 0.0


func is_interactive() -> bool:
	return true


func _process(delta: float) -> void:
	_t += delta
	if sprite:
		sprite.frame = (int(_t * 4.0) % 2) if not BackupManager.running.is_empty() else 0


func get_prompt() -> String:
	return "[E] Bandbibliothek prüfen"


func interact(_player: Node) -> void:
	var txt := "Speicher: %.0f %% belegt (%.0f TB Kapazität)\n\n" % [BackupManager.storage_pct(), BackupManager.capacity() / 1000.0]
	for s in BackupManager.jobs:
		var j: Dictionary = BackupManager.jobs[s]
		txt += "%s: %s\n" % [s, j.get("last_status", "-")]
	if BackupManager.pending_cause == "tape":
		BackupManager.pending_cause = ""
		txt += "\n[color=#ffc94a]Ein verklemmtes Band wurde entnommen und das Laufwerk gereinigt.[/color]"
		ProgressionManager.add_xp(10, "Bandlaufwerk gereinigt")
	ui().open_info("Bandbibliothek", txt)
