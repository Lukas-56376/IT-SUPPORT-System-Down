extends WorldObject
## Cork notice board: shows tasks and company news.

func is_interactive() -> bool:
	return true


func get_prompt() -> String:
	return "[E] Pinnwand lesen"


func interact(_player: Node) -> void:
	var txt := "[b]Aktuelle Aushänge[/b]\n\n"
	txt += "• Betriebsfeier am Freitag ab 16 Uhr im Pausenraum\n"
	txt += "• Bitte keine privaten Geräte ins Firmennetz!\n"
	txt += "• Phishing-Mails bitte über den Button 'Melden' an die IT weiterleiten.\n"
	txt += "• Kaffeemaschine wird montags entkalkt.\n\n"
	txt += "[b]Deine Aufgaben[/b]\n"
	for o in GameManager.objectives:
		txt += "%s %s\n" % ["[color=#3ecf7a]✔[/color]" if o["done"] else "☐", o["text"]]
	ui().open_info("Pinnwand", txt)
