extends Node
## Game scene root: creates the world and the UI and wires day-cycle events.

var world: World
var ui: GameUI


func _ready() -> void:
	world = World.new()
	world.name = "World"
	add_child(world)
	ui = GameUI.new()
	ui.name = "GameUI"
	add_child(ui)
	TimeManager.work_ended.connect(_on_work_ended)
	TimeManager.day_forced_end.connect(_on_forced_end)
	AudioManager.play_music()


func _on_work_ended() -> void:
	GameManager.notify("17:00 Uhr - Feierabend! Gehe zum Ausgang im Empfang, um den Tag zu beenden.", "success")


func _on_forced_end() -> void:
	GameManager.notify("20:00 Uhr - Der Sicherheitsdienst schließt das Gebäude.", "warning")
	GameManager.end_day()
