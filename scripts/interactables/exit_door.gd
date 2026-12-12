extends WorldObject
## Main entrance: finishing the workday.

func is_interactive() -> bool:
	return true


func get_prompt() -> String:
	if TimeManager.minute_of_day >= TimeManager.WORK_END:
		return "[E] Feierabend machen"
	return "[E] Ausgang (Feierabend ab 17:00)"


func interact(_player: Node) -> void:
	if TimeManager.minute_of_day < TimeManager.WORK_END:
		GameManager.notify("Es ist erst %s. Dein Arbeitstag endet um 17:00 Uhr." % TimeManager.get_time_string(), "info")
		return
	ui().confirm("Feierabend", "Möchtest du den Arbeitstag beenden? Offene Tickets bleiben bis morgen offen.", func(): GameManager.end_day())
