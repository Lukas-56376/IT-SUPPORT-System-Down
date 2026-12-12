extends WorldObject
## Network printer. Frame shows ok / error / offline / printing.

var printer_id := ""
var _print_anim := 0.0


func is_interactive() -> bool:
	return true


func _ready_object() -> void:
	printer_id = data.get("printer", "")
	AssetManager.asset_changed.connect(_refresh.unbind(1))
	ServerManager.server_changed.connect(_refresh.unbind(1))
	_refresh()


func _refresh() -> void:
	var a := AssetManager.get_asset(printer_id)
	if a.is_empty():
		return
	if a["state"] == "broken":
		set_frame_safe(1)
	elif a["state"] == "off" or not ServerManager.is_service_available("PRT01", "Druckwarteschlange"):
		set_frame_safe(2)
	elif _print_anim > 0.0:
		set_frame_safe(3)
	else:
		set_frame_safe(0)


func _process(delta: float) -> void:
	if _print_anim > 0.0:
		_print_anim -= delta
		if _print_anim <= 0.0:
			_refresh()
	elif randf() < delta * 0.01 and AssetManager.printer_ok(printer_id) and TimeManager.is_work_hours():
		_print_anim = 2.0
		set_frame_safe(3)
		var p := get_tree().get_first_node_in_group("player")
		if p and p.global_position.distance_to(global_position) < 120:
			AudioManager.play("printer", -10.0)


func get_prompt() -> String:
	var n := TicketManager.tickets_for_target(printer_id).size()
	if n > 0:
		return "[E] Vor-Ort-Service: Drucker %s (%d Ticket)" % [printer_id, n]
	return "[E] Drucker %s prüfen" % printer_id


func interact(_player: Node) -> void:
	ui().open_onsite("printer", printer_id)
