extends WorldObject
## Floor lamp with a soft light glow.

func _ready_object() -> void:
	var light := PointLight2D.new()
	light.texture = load("res://assets/sprites/light_radial.png")
	light.color = Color(1.0, 0.85, 0.6)
	light.energy = 0.6
	light.texture_scale = 0.8
	light.position = Vector2(0, -20)
	add_child(light)
