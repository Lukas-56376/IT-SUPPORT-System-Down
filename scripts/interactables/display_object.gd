extends WorldObject
## Meeting room display.

var display_id := ""


func is_interactive() -> bool:
	return true


func _ready_object() -> void:
	display_id = data.get("display", "MR-DISPLAY")
	AssetManager.asset_changed.connect(_refresh.unbind(1))
	_refresh()


func _refresh() -> void:
	var a := AssetManager.get_asset(display_id)
	var tex := "tv_on"
	if a.get("state", "ok") != "ok":
		tex = "tv_error"
	elif not TimeManager.is_work_hours():
		tex = "tv_off"
	sprite.texture = load("res://assets/computers/%s.png" % tex)


func get_prompt() -> String:
	return "[E] Besprechungsdisplay prüfen"


func interact(_player: Node) -> void:
	ui().open_onsite("display", display_id)
