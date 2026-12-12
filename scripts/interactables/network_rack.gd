extends WorldObject
## Network rack with router / firewall / switch.

var device_id := ""
var _t := 0.0


func is_interactive() -> bool:
	return true


func _ready_object() -> void:
	device_id = data.get("device", "")


func _process(delta: float) -> void:
	_t += delta
	var row := 0
	var d := NetworkManager.get_device(device_id)
	match d.get("status", "up"):
		"up": row = 0
		"degraded", "rebooting": row = 1
		"down": row = 2 if d.get("issue", "") != "power" else 3
	if sprite:
		sprite.frame = row * 2 + (int(_t * 3.0) % 2)


func get_prompt() -> String:
	return "[E] %s prüfen" % NetworkManager.get_device(device_id).get("name", device_id)


func interact(_player: Node) -> void:
	ui().open_onsite("network", device_id)
