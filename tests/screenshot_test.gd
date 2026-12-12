extends Node
## Automated runtime test. Run headless:
##   godot --headless --path . res://tests/smoke_test.tscn
## Starts a game, exercises world, UI, all apps, ticket workflows, all
## events, save/load and the day cycle. Exit code 0 = all checks passed.

var failures: Array = []
var runner: Node


func _ready() -> void:
	# survive the scene change performed by GameManager.start_new_game()
	runner = Node.new()
	runner.name = "ShotRunner"
	runner.set_script(load("res://tests/screenshot_runner.gd"))
	get_tree().root.call_deferred("add_child", runner)


func _process(_d: float) -> void:
	pass
