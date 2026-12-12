extends WorldObject
## Ceiling WLAN access point (wall mounted).

var device_id := ""


func is_interactive() -> bool:
	return true


func _ready_object() -> void:
	device_id = data.get("device", "")
	NetworkManager.device_changed.connect(_refresh.unbind(1))
	_refresh()


func _refresh() -> void:
	var up := NetworkManager.reachable_from_core(device_id) and NetworkManager.device_up(device_id)
	sprite.texture = load("res://assets/network/access_point.png" if up else "res://assets/network/access_point_down.png")


func get_prompt() -> String:
	return "[E] Access Point %s" % device_id


func interact(_player: Node) -> void:
	ui().open_onsite("network", device_id)
