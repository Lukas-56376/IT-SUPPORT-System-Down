extends WorldObject
## Snack vending machine.

func is_interactive() -> bool:
	return true


func get_prompt() -> String:
	return "[E] Snackautomat (2 €)"


func interact(_player: Node) -> void:
	if not ProgressionManager.spend_money(2, "Snack"):
		GameManager.notify("Nicht genug Geld.", "warning")
		return
	AudioManager.play("coin", -6.0)
	InventoryManager.add_item("coffee")
	GameManager.notify("Du ziehst einen Energy-Drink aus dem Automaten (im Inventar).", "success")
