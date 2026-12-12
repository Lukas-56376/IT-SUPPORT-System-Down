extends Modal
## Pause menu (ESC): pauses the simulation.

func _init() -> void:
	super("Pause", Vector2(460, 0))
	pauses_game = true


func build() -> void:
	body.add_child(UI.label("%s · Tag %d · %s" % [TimeManager.get_weekday_name(), TimeManager.day, TimeManager.get_time_string()], 17, UITheme.TEXT_DIM))
	for entry in [["Fortsetzen", close], ["Speichern", _save], ["Laden", _load], ["Einstellungen", _settings], ["Hilfe & Steuerung", _help], ["Hauptmenü", _menu], ["Spiel beenden", _quit]]:
		var b := UI.accent_button(entry[0], entry[1]) if entry[0] == "Fortsetzen" else UI.button(entry[0], entry[1])
		b.custom_minimum_size.y = 44
		body.add_child(b)


func _ui() -> Node:
	return get_tree().get_first_node_in_group("game_ui")


func _save() -> void:
	_ui().open_modal(preload("res://scripts/ui/panels/saveload_panel.gd").new(true))


func _load() -> void:
	_ui().open_modal(preload("res://scripts/ui/panels/saveload_panel.gd").new(false))


func _settings() -> void:
	_ui().open_modal(preload("res://scripts/ui/panels/settings_panel.gd").new())


func _help() -> void:
	_ui().open_info("Hilfe", preload("res://scripts/ui/panels/help_text.gd").text())


func _menu() -> void:
	_ui().confirm("Zum Hauptmenü", "Nicht gespeicherter Fortschritt geht verloren. (Autosave erfolgt jeden Morgen in Slot 'Auto'.)", func(): GameManager.go_to_main_menu())


func _quit() -> void:
	_ui().confirm("Beenden", "Spiel wirklich beenden? Nicht gespeicherter Fortschritt geht verloren.", func(): get_tree().quit())
