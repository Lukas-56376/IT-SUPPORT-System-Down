extends WorldObject
## Delivery table in the hardware storage.

func is_interactive() -> bool:
	return true


func _ready_object() -> void:
	var box := Sprite2D.new()
	box.texture = load("res://assets/furniture/box_small.png")
	box.position = Vector2(-6, -14)
	add_child(box)


func get_prompt() -> String:
	return "[E] Warenannahme"


func interact(_player: Node) -> void:
	var txt := "Offene Lieferungen:\n"
	if InventoryManager.deliveries.is_empty():
		txt += "  keine\n"
	for d in InventoryManager.deliveries:
		txt += "  %dx %s - Lieferung an Tag %d\n" % [int(d["count"]), InventoryManager.item_name(d["item"]), int(d["day"])]
	txt += "\nBestellungen gibst du im [b]Asset Manager[/b] (Reiter Bestellung) an deinem PC auf. Gelieferte Ware landet automatisch im Lagerregal."
	ui().open_info("Warenannahme", txt)
