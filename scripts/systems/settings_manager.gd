extends Node
## Persistent user settings: key bindings, audio volumes, display options,
## game speed. Input actions are registered here at runtime so every binding
## can be changed from the settings menu and is saved to user://settings.cfg.

signal settings_changed
signal bindings_changed

const SETTINGS_PATH := "user://settings.cfg"

## action -> [label, default keycode]
const ACTIONS := {
	"move_up": ["Nach oben", KEY_W],
	"move_down": ["Nach unten", KEY_S],
	"move_left": ["Nach links", KEY_A],
	"move_right": ["Nach rechts", KEY_D],
	"interact": ["Interagieren", KEY_E],
	"pause": ["Pausemenü", KEY_ESCAPE],
	"tasks": ["Aufgabenübersicht", KEY_TAB],
	"inventory": ["Inventar", KEY_I],
	"tickets": ["Ticketsystem", KEY_J],
	"sprint": ["Sprinten", KEY_SHIFT],
}
const ALT_KEYS := {
	"move_up": KEY_UP, "move_down": KEY_DOWN, "move_left": KEY_LEFT, "move_right": KEY_RIGHT,
}

var master_volume := 0.8
var music_volume := 0.5
var sfx_volume := 0.8
var fullscreen := false
var ui_scale := 1.0
var game_speed := 1.0
var bindings := {}  # action -> keycode


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action in ACTIONS:
		bindings[action] = ACTIONS[action][1]
	load_settings()
	_apply_bindings()
	call_deferred("apply_display")


func _apply_bindings() -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		InputMap.action_erase_events(action)
		var ev := InputEventKey.new()
		ev.physical_keycode = bindings[action]
		InputMap.action_add_event(action, ev)
		if ALT_KEYS.has(action):
			var alt := InputEventKey.new()
			alt.physical_keycode = ALT_KEYS[action]
			InputMap.action_add_event(action, alt)
	bindings_changed.emit()


func rebind(action: String, keycode: int) -> void:
	if not ACTIONS.has(action):
		return
	# swap if another action already uses this key
	for other in bindings:
		if other != action and bindings[other] == keycode:
			bindings[other] = bindings[action]
	bindings[action] = keycode
	_apply_bindings()
	save_settings()


func reset_bindings() -> void:
	for action in ACTIONS:
		bindings[action] = ACTIONS[action][1]
	_apply_bindings()
	save_settings()


func key_name(action: String) -> String:
	if not bindings.has(action):
		return "?"
	return OS.get_keycode_string(bindings[action])


func set_volume(bus_kind: String, value: float) -> void:
	match bus_kind:
		"master": master_volume = value
		"music": music_volume = value
		"sfx": sfx_volume = value
	settings_changed.emit()
	save_settings()


func set_fullscreen(value: bool) -> void:
	fullscreen = value
	apply_display()
	save_settings()


func set_ui_scale(value: float) -> void:
	ui_scale = clampf(value, 0.75, 1.5)
	apply_display()
	save_settings()


func set_game_speed(value: float) -> void:
	game_speed = clampf(value, 0.5, 4.0)
	settings_changed.emit()
	save_settings()


func apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	get_tree().root.content_scale_factor = ui_scale
	settings_changed.emit()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "ui_scale", ui_scale)
	cfg.set_value("game", "speed", game_speed)
	for action in bindings:
		cfg.set_value("bindings", action, bindings[action])
	cfg.save(SETTINGS_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	master_volume = cfg.get_value("audio", "master", master_volume)
	music_volume = cfg.get_value("audio", "music", music_volume)
	sfx_volume = cfg.get_value("audio", "sfx", sfx_volume)
	fullscreen = cfg.get_value("display", "fullscreen", fullscreen)
	ui_scale = cfg.get_value("display", "ui_scale", ui_scale)
	game_speed = cfg.get_value("game", "speed", game_speed)
	for action in ACTIONS:
		bindings[action] = int(cfg.get_value("bindings", action, bindings[action]))
