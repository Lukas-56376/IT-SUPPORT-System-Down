extends WorldObject
## Room door. Opens automatically for the player and NPCs. Locked doors
## (rooms unlocked by career level) block the player until promoted.

var unlock_level := 1
var is_open := false
var blocker: StaticBody2D
var _check := 0.0


func is_interactive() -> bool:
	return true


func _ready_object() -> void:
	unlock_level = int(data.get("unlock_level", 1))
	blocker = StaticBody2D.new()
	blocker.collision_layer = 1
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(32, 16)
	cs.shape = r
	cs.position = Vector2(0, -8)
	blocker.add_child(cs)
	add_child(blocker)
	ProgressionManager.level_up.connect(_update_lock.unbind(2))
	_update_lock()


func locked() -> bool:
	return GameManager.mode != "sandbox" and ProgressionManager.level < unlock_level


func _update_lock() -> void:
	var l := locked()
	blocker.collision_layer = 1 if l else 0
	if l:
		set_frame_safe(2)
	else:
		set_frame_safe(1 if is_open else 0)


func can_interact(_p: Node) -> bool:
	return locked()


func get_prompt() -> String:
	var room: Dictionary = world.rooms.get(data.get("room", ""), {})
	return "[E] %s - gesperrt (ab Level %d)" % [room.get("name", "Tür"), unlock_level]


func interact(_player: Node) -> void:
	var lv: CareerLevel = ProgressionManager.get_level_data(unlock_level)
	AudioManager.play("error", -10.0)
	GameManager.notify("Zugang verweigert. Dein Badge berechtigt erst ab '%s' (Level %d) für diesen Raum." % [lv.title if lv else "", unlock_level], "warning")


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.1
	if locked():
		return
	var near := false
	var center := global_position + Vector2(0, -8)
	var p := get_tree().get_first_node_in_group("player")
	if p and p.global_position.distance_to(center) < 26:
		near = true
	if not near:
		for n in world.npcs.values():
			if n.visible and n.global_position.distance_to(center) < 22:
				near = true
				break
	if near != is_open:
		is_open = near
		set_frame_safe(1 if is_open else 0)
		if p and p.global_position.distance_to(center) < 120:
			AudioManager.play("door", -14.0)
