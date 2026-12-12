extends Modal
## Settings: audio, display, game speed and key rebinding.

var _waiting_action := ""
var _keys_box: VBoxContainer


func _init() -> void:
	super("Einstellungen", Vector2(820, 760))


func build() -> void:
	var v := UI.vbox(10)
	v.add_child(UI.label("Audio", 20, UITheme.ACCENT))
	v.add_child(_slider("Gesamtlautstärke", SettingsManager.master_volume, func(x): SettingsManager.set_volume("master", x)))
	v.add_child(_slider("Musik", SettingsManager.music_volume, func(x): SettingsManager.set_volume("music", x)))
	v.add_child(_slider("Effekte", SettingsManager.sfx_volume, func(x): SettingsManager.set_volume("sfx", x)))
	v.add_child(UI.label("Anzeige", 20, UITheme.ACCENT))
	var fs := CheckButton.new()
	fs.text = "Vollbild"
	fs.button_pressed = SettingsManager.fullscreen
	fs.toggled.connect(func(on): SettingsManager.set_fullscreen(on))
	v.add_child(fs)
	var scale_row := UI.hbox()
	scale_row.add_child(UI.label("UI-Skalierung", 17))
	scale_row.add_child(UI.spacer())
	var scales := [0.75, 0.9, 1.0, 1.1, 1.25, 1.5]
	var cur := scales.find(SettingsManager.ui_scale)
	var so := UI.option(scales.map(func(s): return "%d %%" % int(s * 100)), cur if cur >= 0 else 2)
	so.item_selected.connect(func(i): SettingsManager.set_ui_scale(scales[i]))
	scale_row.add_child(so)
	v.add_child(scale_row)
	var speed_row := UI.hbox()
	speed_row.add_child(UI.label("Spielgeschwindigkeit (Uhr)", 17))
	speed_row.add_child(UI.spacer())
	var speeds := [0.5, 1.0, 1.5, 2.0, 3.0]
	var cs := speeds.find(SettingsManager.game_speed)
	var sp := UI.option(speeds.map(func(s): return "%sx" % str(s)), cs if cs >= 0 else 1)
	sp.item_selected.connect(func(i): SettingsManager.set_game_speed(speeds[i]))
	speed_row.add_child(sp)
	v.add_child(speed_row)
	v.add_child(UI.label("Tastenbelegung", 20, UITheme.ACCENT))
	_keys_box = UI.vbox(4)
	v.add_child(_keys_box)
	_fill_keys()
	v.add_child(UI.button("Standardbelegung wiederherstellen", func():
		SettingsManager.reset_bindings()
		_fill_keys()))
	body.add_child(UI.scroll(v))


func _slider(text: String, value: float, cb: Callable) -> HBoxContainer:
	var r := UI.hbox()
	var l := UI.label(text, 17)
	l.custom_minimum_size.x = 220
	r.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(cb)
	r.add_child(s)
	return r


func _fill_keys() -> void:
	UI.clear(_keys_box)
	for action in SettingsManager.ACTIONS:
		var r := UI.hbox()
		var l := UI.label(SettingsManager.ACTIONS[action][0], 17)
		l.custom_minimum_size.x = 260
		r.add_child(l)
		var key := "… Taste drücken …" if _waiting_action == action else SettingsManager.key_name(action)
		r.add_child(UI.label(key, 17, UITheme.WARN if _waiting_action == action else UITheme.ACCENT, true))
		r.add_child(UI.spacer())
		var a: String = action
		r.add_child(UI.button("Ändern", func():
			_waiting_action = a
			_fill_keys()))
		_keys_box.add_child(r)


func handle_escape() -> void:
	if _waiting_action != "":
		_waiting_action = ""
		_fill_keys()
	else:
		close()


func _input(event: InputEvent) -> void:
	if _waiting_action == "" or not event is InputEventKey or not event.pressed:
		return
	get_viewport().set_input_as_handled()
	var code: int = event.physical_keycode
	if code == KEY_ESCAPE and _waiting_action != "pause":
		_waiting_action = ""
		_fill_keys()
		return
	SettingsManager.rebind(_waiting_action, code)
	_waiting_action = ""
	_fill_keys()


func _unhandled_input(event: InputEvent) -> void:
	# when opened from the main menu there is no GameUI: handle ESC here
	if get_tree().get_first_node_in_group("game_ui") == null and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		handle_escape()
