extends WorldObject
## E-waste bin or document/disk shredder.

func is_interactive() -> bool:
	return true


func method() -> String:
	return "shredder" if data["type"] == "shredder" else "ewaste"


func get_prompt() -> String:
	return "[E] %s" % ("Datenträger schreddern" if method() == "shredder" else "Elektroschrott entsorgen")


func interact(_player: Node) -> void:
	ui().open_disposal(method())
