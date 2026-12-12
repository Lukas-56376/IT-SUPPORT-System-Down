extends WorldObject
## Coffee machine: temporary speed boost.

func is_interactive() -> bool:
	return true


func get_prompt() -> String:
	return "[E] Kaffee holen (1 €)"


func interact(_player: Node) -> void:
	if InventoryManager.has_coffee_boost():
		GameManager.notify("Du hast gerade erst einen Kaffee getrunken.", "info")
		return
	if not ProgressionManager.spend_money(1, "Kaffee"):
		GameManager.notify("Kein Kleingeld.", "warning")
		return
	AudioManager.play("coin", -6.0)
	InventoryManager.drink_coffee()
