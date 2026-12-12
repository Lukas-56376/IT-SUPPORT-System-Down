extends WorldObject
## SOC video wall: frame 0 calm, 1 alert, 2 incident.

var _t := 0.0


func is_interactive() -> bool:
	return true


func _process(delta: float) -> void:
	_t += delta
	var f := 0
	if not SecurityManager.open_incidents().is_empty():
		f = 2 if int(_t * 2.0) % 2 == 0 else 1
	elif not SecurityManager.open_alerts().is_empty():
		f = 1
	set_frame_safe(f)


func get_prompt() -> String:
	return "[E] SOC-Lagebild"


func interact(_player: Node) -> void:
	var txt := "Security Score: [b]%d / 100[/b]\n" % SecurityManager.security_score()
	txt += "Offene Alarme: %d\nOffene Incidents: %d\nInfizierte Systeme: %d\nKritische fehlende Patches: %d" % [
		SecurityManager.open_alerts().size(), SecurityManager.open_incidents().size(),
		AssetManager.infected_hosts().size(), SecurityManager.unpatched_critical()]
	ui().open_info("SOC Lagebild", txt)
