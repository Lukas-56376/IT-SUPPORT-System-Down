extends Node2D
## Employee NPC. Mirrors EmployeeManager state and lives a simple workday:
## arrive -> work at desk -> coffee / toilet / printer / lunch / chat ->
## walk to the helpdesk with problems -> leave in the evening.
## Problems in the simulation (locked account, broken PC, no network) are
## visible through status bubbles and dialog lines.

const SPEED := 46.0

var world: Node
var emp_id := ""
var state := "home"
var path: Array = []
var target_state := ""
var facing := "down"
var sprite: AnimatedSprite2D
var bubble: Sprite2D
var area: Area2D
var _wait_until := 0
var _next_decision := 0
var _lunch_done := false
var _walkin_pending := false
var _talk_timer := 0.0


func setup(p_world: Node, id: String) -> void:
	world = p_world
	emp_id = id


func _ready() -> void:
	var e := EmployeeManager.get_employee(emp_id)
	sprite = AnimatedSprite2D.new()
	sprite.sprite_frames = CharacterFrames.get_frames(int(e.get("sprite", 1)))
	sprite.centered = false
	sprite.offset = Vector2(-8, -23)
	add_child(sprite)
	sprite.play("idle_down")
	bubble = Sprite2D.new()
	bubble.position = Vector2(0, -32)
	bubble.visible = false
	add_child(bubble)
	area = Area2D.new()
	area.collision_layer = 8
	area.collision_mask = 0
	area.monitoring = false
	area.set_meta("owner_object", self)
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(16, 22)
	cs.shape = shape
	cs.position = Vector2(0, -11)
	area.add_child(cs)
	add_child(area)
	GameManager.day_started.connect(_on_day_started)
	TicketManager.walkin_changed.connect(_on_walkin_changed)
	_go_home_instant()
	# mid-day (loaded game): place employees who should be at work at their desk
	if TimeManager.minute_of_day >= int(e.get("start", 480)) and TimeManager.minute_of_day < int(e.get("end", 1020)) - 5:
		_place_at_desk()


func _emp() -> Dictionary:
	return EmployeeManager.get_employee(emp_id)


# --------------------------------------------------------------------------
# Interaction interface (same as WorldObject)
# --------------------------------------------------------------------------
func interaction_point() -> Vector2:
	return global_position + Vector2(0, -10)


func can_interact(_p: Node) -> bool:
	return visible and state != "home"


func get_prompt() -> String:
	var e := _emp()
	if TicketManager.has_walkin(emp_id):
		return "[E] %s helfen (wartet am Helpdesk)" % e.get("first", "")
	return "[E] Mit %s sprechen" % e.get("name", "")


func interact(_p: Node) -> void:
	_face_towards(_p.global_position)
	var ui := get_tree().get_first_node_in_group("game_ui")
	if ui:
		ui.open_dialog(emp_id)


# --------------------------------------------------------------------------
# Day cycle
# --------------------------------------------------------------------------
func _on_day_started(_day: int) -> void:
	_lunch_done = false
	_go_home_instant()


func _go_home_instant() -> void:
	state = "home"
	path.clear()
	visible = false
	area.collision_layer = 0
	var exit_cell: Vector2i = world.random_point("exit")
	position = WorldGrid.to_pos(exit_cell)
	EmployeeManager.set_status(emp_id, "home", false)


func _place_at_desk() -> void:
	var seat := _seat()
	if seat.x < 0:
		return
	visible = true
	area.collision_layer = 8
	position = WorldGrid.to_pos(seat) + Vector2(0, 4)
	_arrive_desk()


func _seat() -> Vector2i:
	return world.seat_of(_emp().get("desk", ""))


func _process(delta: float) -> void:
	if not GameManager.game_active:
		return
	var e := _emp()
	if e.is_empty():
		return
	var now := TimeManager.minute_of_day
	var abs_now := TimeManager.get_abs_minute()
	match state:
		"home":
			if now >= int(e["start"]) and now < int(e["end"]) - 10 and GameManager.day_in_progress:
				visible = true
				area.collision_layer = 8
				EmployeeManager.set_status(emp_id, "arriving", true)
				_walk_to(_seat(), "working")
		"walking":
			_follow_path(delta)
		"working", "blocked":
			_update_work_state()
			if now >= int(e["end"]):
				_leave()
			elif abs_now >= _next_decision:
				_decide()
		"waiting":
			if abs_now >= _wait_until:
				_return_to_desk()
			if now >= int(e["end"]):
				_leave()
		"walkin":
			_face_towards(world.player.global_position)
			if not TicketManager.has_walkin(emp_id):
				_walkin_pending = false
				_return_to_desk()
	if _talk_timer > 0.0:
		_talk_timer -= delta
	_update_bubble()


func _decide() -> void:
	_next_decision = TimeManager.get_abs_minute() + randi_range(18, 45)
	var e := _emp()
	if _walkin_pending and TicketManager.has_walkin(emp_id):
		_walk_to(world.helpdesk_cell() + Vector2i(randi_range(-1, 1), 0), "walkin")
		return
	if e.get("colleague", false):
		if randf() < 0.15:
			_visit(world.random_point("coffee"), "coffee", 6)
		return
	var m := TimeManager.minute_of_day
	if not _lunch_done and m >= TimeManager.LUNCH_START and m < TimeManager.LUNCH_END - 20 and randf() < 0.6:
		_lunch_done = true
		var c: Vector2i = world.random_point("lounge")
		if c.x < 0:
			c = world.random_cell_in_room("break")
		_visit(c, "lunch", randi_range(25, 40))
		return
	var r := randf()
	if r < 0.12:
		_visit(world.random_point("coffee"), "coffee", randi_range(4, 8))
	elif r < 0.18:
		_visit(world.random_point("toilet"), "toilet", randi_range(3, 6))
	elif r < 0.26:
		var pr: String = EmployeeManager.get_dept(emp_id).get("printer", "")
		var cell: Vector2i = world.random_point("printer_" + pr)
		if cell.x >= 0:
			_visit(cell, "printer", 2)
	elif r < 0.31:
		_visit(world.random_point("water"), "water", 3)


func _visit(cell: Vector2i, activity: String, minutes: int) -> void:
	if cell.x < 0:
		return
	EmployeeManager.set_status(emp_id, activity, true)
	_wait_until = TimeManager.get_abs_minute() + minutes
	_walk_to(cell, "waiting")


func _return_to_desk() -> void:
	EmployeeManager.set_status(emp_id, "arriving", true)
	_walk_to(_seat(), "working")


func _leave() -> void:
	EmployeeManager.set_status(emp_id, "leaving", true)
	_walk_to(world.random_point("exit"), "home")


func _update_work_state() -> void:
	var blocker := EmployeeManager.work_blocker(emp_id)
	var st := "working" if blocker == "" else "blocked"
	if st != state:
		state = st
		EmployeeManager.set_status(emp_id, st, true)


func _arrive_desk() -> void:
	state = "working"
	facing = "up"
	sprite.play("idle_up")
	EmployeeManager.set_status(emp_id, "working", true)
	_next_decision = TimeManager.get_abs_minute() + randi_range(10, 40)
	_update_work_state()


func _on_walkin_changed() -> void:
	if TicketManager.has_walkin(emp_id) and not _walkin_pending:
		_walkin_pending = true
		if state in ["working", "blocked"]:
			_next_decision = 0


# --------------------------------------------------------------------------
# Movement
# --------------------------------------------------------------------------
func _walk_to(cell: Vector2i, then_state: String) -> void:
	if cell.x < 0:
		return
	var from := WorldGrid.to_cell(position - Vector2(0, 4))
	path = world.grid.path(from, cell)
	target_state = then_state
	state = "walking"
	if path.is_empty():
		position = WorldGrid.to_pos(cell)
		_arrived()


func _follow_path(delta: float) -> void:
	if path.is_empty():
		_arrived()
		return
	var target: Vector2 = path[0] + Vector2(0, 4)
	var to := target - position
	var step := SPEED * delta * (1.0 + 0.6 * float(TimeManager.running and SettingsManager.game_speed > 1.0))
	if to.length() <= step:
		position = target
		path.pop_front()
		if path.is_empty():
			_arrived()
		return
	var dir := to.normalized()
	position += dir * step
	if absf(dir.x) > absf(dir.y):
		facing = "right" if dir.x > 0 else "left"
	else:
		facing = "down" if dir.y > 0 else "up"
	if sprite.animation != "walk_" + facing:
		sprite.play("walk_" + facing)


func _arrived() -> void:
	match target_state:
		"working":
			_arrive_desk()
		"home":
			_go_home_instant()
		"walkin":
			state = "walkin"
			EmployeeManager.set_status(emp_id, "walkin", true)
			sprite.play("idle_up")
		_:
			state = "waiting"
			sprite.play("idle_" + facing)


func _face_towards(p: Vector2) -> void:
	var d := p - global_position
	if absf(d.x) > absf(d.y):
		facing = "right" if d.x > 0 else "left"
	else:
		facing = "down" if d.y > 0 else "up"
	sprite.play("idle_" + facing)
	_talk_timer = 2.0


# --------------------------------------------------------------------------
# Bubbles
# --------------------------------------------------------------------------
func _update_bubble() -> void:
	var tex := ""
	if state == "home":
		bubble.visible = false
		return
	if _talk_timer > 0.0:
		tex = "speech"
	elif state == "walkin" or (_walkin_pending and TicketManager.has_walkin(emp_id)):
		tex = "question"
	elif state == "blocked":
		tex = "alert"
	elif state == "waiting" and _emp().get("status", "") == "lunch":
		tex = "zzz"
	else:
		for t in TicketManager.get_open_tickets_for(emp_id):
			if t.sla_breached:
				tex = "alert"
				break
	if tex == "":
		bubble.visible = false
	else:
		bubble.texture = load("res://assets/ui/ui_%s.png" % tex)
		bubble.visible = true
		bubble.position.y = -32 + sin(Time.get_ticks_msec() / 250.0) * 1.0
