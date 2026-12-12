extends CharacterBody2D
## Player character: 8-directional movement with 4-directional animation,
## collisions, interaction detection (closest interactable in range) and the
## camera. Input actions are configurable in SettingsManager.

signal focus_changed(target: Node)

const SPEED := 78.0
const SPRINT_MULT := 1.45
const INTERACT_RANGE := 26.0

var facing := "down"
var focus: Node = null
var sprite: AnimatedSprite2D
var camera: Camera2D
var detector: Area2D
var marker: Sprite2D
var _step_timer := 0.0
var _step_alt := false


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(10, 6)
	cs.shape = shape
	cs.position = Vector2(0, -3)
	add_child(cs)
	sprite = AnimatedSprite2D.new()
	sprite.sprite_frames = CharacterFrames.get_frames(0)
	sprite.centered = false
	sprite.offset = Vector2(-8, -23)
	add_child(sprite)
	sprite.play("idle_" + facing)
	detector = Area2D.new()
	detector.collision_layer = 0
	detector.collision_mask = WorldObject.INTERACT_LAYER | 8
	detector.monitorable = false
	var dcs := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = INTERACT_RANGE
	dcs.shape = circle
	dcs.position = Vector2(0, -6)
	detector.add_child(dcs)
	add_child(detector)
	camera = Camera2D.new()
	camera.zoom = Vector2(3, 3)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 9.0
	camera.position = Vector2(0, -8)
	add_child(camera)
	camera.make_current()
	marker = Sprite2D.new()
	marker.texture = load("res://assets/ui/ui_interact.png")
	marker.top_level = true
	marker.z_index = 50
	marker.visible = false
	add_child(marker)
	var world := get_tree().get_first_node_in_group("world")
	if world:
		var w: int = world.layout["width"] * 16
		var h: int = world.layout["height"] * 16
		camera.limit_left = 0
		camera.limit_top = 0
		camera.limit_right = w
		camera.limit_bottom = h


func current_speed() -> float:
	var s := SPEED
	if Input.is_action_pressed("sprint"):
		s *= SPRINT_MULT
	if InventoryManager.has_coffee_boost():
		s *= 1.2
	if ProgressionManager.has_upgrade("e_scooter"):
		s *= 1.25
	return s


func _physics_process(delta: float) -> void:
	var dir := Vector2.ZERO
	if not GameManager.is_ui_blocking():
		dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = dir.normalized() * current_speed() if dir != Vector2.ZERO else Vector2.ZERO
	move_and_slide()
	if dir != Vector2.ZERO:
		if absf(dir.x) > absf(dir.y):
			facing = "right" if dir.x > 0 else "left"
		else:
			facing = "down" if dir.y > 0 else "up"
		_play("walk_" + facing)
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = 0.32 if not Input.is_action_pressed("sprint") else 0.24
			_step_alt = not _step_alt
			AudioManager.play("step" if _step_alt else "step2", -16.0, randf_range(0.9, 1.1))
	else:
		_play("idle_" + facing)
		_step_timer = 0.0
	_update_focus()


func _play(anim: String) -> void:
	if sprite.animation != anim:
		sprite.play(anim)


func _update_focus() -> void:
	var best: Node = null
	var best_d := INF
	if not GameManager.is_ui_blocking():
		var origin := global_position + Vector2(0, -6)
		var face_vec: Vector2 = {"down": Vector2.DOWN, "up": Vector2.UP, "left": Vector2.LEFT, "right": Vector2.RIGHT}[facing]
		for area in detector.get_overlapping_areas():
			var obj: Node = area.get_meta("owner_object", null)
			if obj == null or not is_instance_valid(obj) or obj == self:
				continue
			if not obj.can_interact(self):
				continue
			var p: Vector2 = obj.interaction_point()
			var d := origin.distance_to(p)
			# prefer things in front of the player
			var to := (p - origin).normalized()
			d -= to.dot(face_vec) * 8.0
			if d < best_d:
				best_d = d
				best = obj
	if best != focus:
		focus = best
		focus_changed.emit(focus)
	if focus:
		marker.visible = true
		marker.global_position = focus.interaction_point() + Vector2(0, -22 + sin(Time.get_ticks_msec() / 180.0) * 1.5)
	else:
		marker.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not GameManager.is_ui_blocking():
		if focus and is_instance_valid(focus):
			get_viewport().set_input_as_handled()
			focus.interact(self)


func get_prompt() -> String:
	if focus and is_instance_valid(focus):
		return focus.get_prompt()
	return ""
