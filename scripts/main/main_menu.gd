extends Control
## Main menu: new career / sandbox, load, settings, help, quit.

var _content: VBoxContainer


func _ready() -> void:
	theme = UITheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameManager.game_active = false
	get_tree().paused = false
	var bg := TextureRect.new()
	bg.texture = load("res://assets/ui/wallpaper.png")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.04, 0.07, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := UI.panel(Color(UITheme.BG, 0.92), UITheme.ACCENT_2, 36)
	panel.custom_minimum_size = Vector2(620, 0)
	center.add_child(panel)
	_content = UI.vbox(12)
	panel.add_child(_content)
	var title := UI.label("IT SUPPORT", 72, UITheme.ACCENT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(title)
	var sub := UI.label("SYSTEM DOWN", 44, UITheme.ERROR, true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(sub)
	var tag := UI.label("Helpdesk- & Cybersecurity-Simulator · Nordwind Logistik GmbH", 17, UITheme.TEXT_DIM)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(tag)
	_content.add_child(UI.sep())
	if SaveManager.any_save():
		_add("Fortsetzen", _continue, true)
	_add("Neue Karriere", func(): GameManager.start_new_game("career", 1), not SaveManager.any_save())
	_add("Sandbox-Modus (alles freigeschaltet)", func(): GameManager.start_new_game("sandbox", 1))
	_add("Spiel laden", func(): add_child(preload("res://scripts/ui/panels/saveload_panel.gd").new(false)))
	_add("Einstellungen", func(): add_child(preload("res://scripts/ui/panels/settings_panel.gd").new()))
	_add("Hilfe", _help)
	_add("Beenden", func(): get_tree().quit())
	var ver := UI.label("v1.0 · Godot 4", 14, UITheme.TEXT_DIM)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_content.add_child(ver)
	AudioManager.play_music()


func _add(text: String, cb: Callable, accent := false) -> void:
	var b := UI.accent_button(text, cb) if accent else UI.button(text, cb)
	b.custom_minimum_size.y = 50
	b.add_theme_font_size_override("font_size", 22)
	_content.add_child(b)


func _continue() -> void:
	var best := -1
	var best_time := ""
	for s in SaveManager.SLOTS:
		var info := SaveManager.slot_info(s)
		if info.is_empty():
			continue
		var t: String = info.get("saved_at", "")
		if best < 0 or t > best_time:
			best = s
			best_time = t
	if best >= 0:
		GameManager.load_game(best)


func _help() -> void:
	var m := Modal.new("Hilfe", Vector2(760, 0))
	add_child(m)
	m.body.add_child(UI.rich(preload("res://scripts/ui/panels/help_text.gd").text(), 18))
	m.body.add_child(UI.accent_button("OK", m.close))
