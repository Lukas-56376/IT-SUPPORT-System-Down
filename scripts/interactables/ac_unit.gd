extends WorldObject
## Server room air conditioning. Can be reset on site when it failed.

var _t := 0.0


func is_interactive() -> bool:
	return true


func _process(delta: float) -> void:
	_t += delta
	if sprite:
		sprite.frame = (int(_t * 4.0) % 2) if ServerManager.cooling_ok else 0
		sprite.modulate = Color.WHITE if ServerManager.cooling_ok else Color(1, 0.6, 0.6)


func get_prompt() -> String:
	return "[E] Klimaanlage %s %s" % [data.get("unit", ""), "(AUSGEFALLEN - neu starten)" if not ServerManager.cooling_ok else "prüfen"]


func interact(_player: Node) -> void:
	if ServerManager.cooling_ok:
		var temps := []
		for id in ServerManager.order:
			temps.append("%s: %.1f °C" % [id, ServerManager.get_server(id)["temp"]])
		ui().open_info("Klimaanlage %s" % data.get("unit", ""), "Status: [color=#3ecf7a]Läuft normal[/color]\nSollwert: 21 °C\n\nServertemperaturen:\n" + "\n".join(temps))
		return
	AudioManager.play("click")
	ServerManager.set_cooling(true)
	ProgressionManager.add_xp(20, "Klimaanlage wiederhergestellt")
	GameManager.notify("Klimaanlage zurückgesetzt - der Serverraum kühlt wieder ab.", "success")
