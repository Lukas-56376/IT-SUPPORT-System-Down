extends WorldObject
## Physical server rack. Frame row: ok / warning / error / off, column blinks.

var server_id := ""
var _t := 0.0


func is_interactive() -> bool:
	return true


func _ready_object() -> void:
	server_id = data.get("server", "")
	ServerManager.server_changed.connect(_refresh.unbind(1))
	_refresh()


func _row() -> int:
	match ServerManager.health(server_id):
		"ok": return 0
		"warning": return 1
		"critical": return 2
	return 3


func _refresh() -> void:
	if sprite:
		sprite.frame = _row() * 2 + (int(_t * 2.0) % 2)


func _process(delta: float) -> void:
	_t += delta
	_refresh()


func get_prompt() -> String:
	var d: ServerData = ServerManager.defs.get(server_id)
	return "[E] Server %s (%s)" % [server_id, d.role if d else ""]


func interact(_player: Node) -> void:
	ui().open_onsite("server", server_id)
