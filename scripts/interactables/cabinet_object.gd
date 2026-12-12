extends WorldObject
## Filing cabinet with documents. In the IT room it holds the IT handbook.

func is_interactive() -> bool:
	return true


func get_prompt() -> String:
	return "[E] Aktenschrank durchsehen"


func interact(_player: Node) -> void:
	var room: String = data.get("room", "")
	match room:
		"it", "hw_storage":
			ui().open_info("IT-Handbuch", "[b]Grundregeln der IT-Abteilung[/b]\n\n• Jedes Problem bekommt ein Ticket.\n• Erst diagnostizieren, dann reparieren. Die Ursache wird im Ticket dokumentiert.\n• Passwörter werden nie per Telefon oder Mail mitgeteilt.\n• Defekte Datenträger kommen in den Shredder, sonstige Altgeräte in den Elektroschrott.\n• Unbekannte USB-Sticks niemals anschließen - beim IT-Leiter / Shredder (Sicherheitsabgabe) abgeben.\n• Änderungen an Servern nur mit Backup.\n\nAusführliche Anleitungen findest du in der [b]Knowledge Base[/b] am PC.")
		"mgmt":
			ui().open_info("Aktenschrank", "Verträge, Bilanzen, vertrauliche Unterlagen. Du schließt den Schrank wieder - Need-to-know-Prinzip.")
		_:
			ui().open_info("Aktenschrank", "Ordner mit Rechnungen, Personalunterlagen und Formularen. Nichts, was die IT betrifft.")
