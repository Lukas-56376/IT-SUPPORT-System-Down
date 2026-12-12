extends WorldObject
## Water cooler - a place for small talk.

func is_interactive() -> bool:
	return true


func get_prompt() -> String:
	return "[E] Wasser trinken"


func interact(_player: Node) -> void:
	var lines := [
		"Du hörst im Vorbeigehen: \"Hat noch jemand Probleme mit dem Drucker?\"",
		"Erfrischend. Irgendwo klingelt ein Telefon.",
		"Ein Kollege erzählt, dass er sein Passwort auf einen Zettel geschrieben hat. Du seufzt.",
		"\"Die IT macht das schon\", sagt jemand. Du lächelst gequält.",
	]
	GameManager.notify(lines[randi() % lines.size()], "info")
