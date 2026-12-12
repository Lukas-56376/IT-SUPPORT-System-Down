extends WorldObject
## Hardware storage shelf: take and return parts.

func is_interactive() -> bool:
	return true


func get_prompt() -> String:
	return "[E] Hardwarelager öffnen"


func interact(_player: Node) -> void:
	AudioManager.play("pickup", -8.0)
	GameManager.complete_objective("visit_storage")
	ui().open_storage()
