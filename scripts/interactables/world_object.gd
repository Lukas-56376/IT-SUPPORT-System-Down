class_name WorldObject
extends Node2D
## Base class for every placed object in the office (furniture, devices,
## doors). Builds its own sprite, collision footprint and - if interactive -
## an interaction Area2D on physics layer 3 that the player detects.
##
## To add a new interactable: extend WorldObject, override get_prompt() and
## interact(), and register the type in World.OBJECT_TYPES. The player script
## never needs to change.

const TILE := 16
const INTERACT_LAYER := 4

var data := {}
var tile_pos := Vector2i.ZERO
var size_tiles := Vector2i.ONE
var wall_mounted := false
var sprite: Sprite2D
var body: StaticBody2D
var interact_area: Area2D
var world: Node


func setup(p_world: Node, p_data: Dictionary, size: Vector2i, texture_path: String, hframes := 1, vframes := 1, solid := true) -> void:
	world = p_world
	data = p_data
	tile_pos = Vector2i(int(p_data["x"]), int(p_data["y"]))
	size_tiles = size
	wall_mounted = size.y == 0
	if wall_mounted:
		position = Vector2((tile_pos.x + size.x / 2.0) * TILE, tile_pos.y * TILE - 1)
	else:
		position = Vector2((tile_pos.x + size.x / 2.0) * TILE, (tile_pos.y + size.y) * TILE)
	if texture_path != "":
		sprite = Sprite2D.new()
		sprite.texture = load(texture_path)
		sprite.hframes = hframes
		sprite.vframes = vframes
		sprite.centered = false
		var fw := sprite.texture.get_width() / hframes
		var fh := sprite.texture.get_height() / vframes
		sprite.offset = Vector2(-fw / 2.0, -fh)
		add_child(sprite)
	if solid and not wall_mounted:
		body = StaticBody2D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(size.x * TILE - 2, size.y * TILE - 4)
		cs.shape = rect
		cs.position = Vector2(0, -size.y * TILE / 2.0 + 1)
		body.add_child(cs)
		add_child(body)
	if is_interactive():
		_make_interact_area()
	_ready_object()


## Override for extra setup after the base object is built.
func _ready_object() -> void:
	pass


func is_interactive() -> bool:
	return false


func _make_interact_area() -> void:
	interact_area = Area2D.new()
	interact_area.collision_layer = INTERACT_LAYER
	interact_area.collision_mask = 0
	interact_area.monitoring = false
	interact_area.set_meta("owner_object", self)
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	var h := maxi(size_tiles.y, 1)
	rect.size = Vector2(size_tiles.x * TILE + 14, h * TILE + 14)
	cs.shape = rect
	if wall_mounted:
		cs.position = Vector2(0, TILE / 2.0)
	else:
		cs.position = Vector2(0, -h * TILE / 2.0)
	interact_area.add_child(cs)
	add_child(interact_area)


## Point used for "closest object" checks.
func interaction_point() -> Vector2:
	if wall_mounted:
		return global_position + Vector2(0, TILE / 2.0)
	return global_position + Vector2(0, -maxi(size_tiles.y, 1) * TILE / 2.0)


func get_prompt() -> String:
	return ""


func can_interact(_player: Node) -> bool:
	return true


func interact(_player: Node) -> void:
	pass


func ui() -> Node:
	return get_tree().get_first_node_in_group("game_ui")


func set_frame_safe(f: int) -> void:
	if sprite:
		sprite.frame = clampi(f, 0, sprite.hframes * sprite.vframes - 1)
