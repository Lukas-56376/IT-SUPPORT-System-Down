extends WorldObject
## Uninterruptible power supply.

var _t := 0.0


func is_interactive() -> bool:
	return true


func _process(delta: float) -> void:
	_t += delta
	if sprite:
		sprite.frame = (int(_t * 3.0) % 2) if not ServerManager.has_power else 0


func get_prompt() -> String:
	return "[E] USV prüfen"


func interact(_player: Node) -> void:
	var up := ProgressionManager.has_upgrade("ups_upgrade")
	var txt := "Netzstatus: %s\n" % ("[color=#3ecf7a]Netzbetrieb[/color]" if ServerManager.has_power else "[color=#ff5a5a]STROMAUSFALL - Batteriebetrieb[/color]")
	txt += "Kapazität: %s\n\n" % ("60 Minuten (erweiterte Batterien)" if up else "4 Minuten - reicht nur für einen geordneten Shutdown")
	if not up:
		txt += "Tipp: Mit dem Upgrade 'USV-Erweiterung' (Asset Manager → Shop) überstehen die Server Stromausfälle."
	ui().open_info("USV Serverraum", txt)
