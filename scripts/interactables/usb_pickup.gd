extends WorldObject
## A USB stick found on the floor (social engineering bait).

func is_interactive() -> bool:
	return true


func get_prompt() -> String:
	return "[E] Unbekannten USB-Stick aufheben"


func interact(_player: Node) -> void:
	if not InventoryManager.add_item("unknown_usb"):
		GameManager.notify("Dein Inventar ist voll.", "warning")
		return
	AudioManager.play("pickup")
	GameManager.notify("Du hast einen unbekannten USB-Stick gefunden. Niemals anschließen! Gib ihn am Shredder als Sicherheitsfund ab.", "warning")
	queue_free()
