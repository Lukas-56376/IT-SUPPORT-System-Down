extends Modal
## Save / load slots. Slot 0 is the automatic morning save.

var saving := true
var list: VBoxContainer


func _init(p_saving: bool) -> void:
	saving = p_saving
	super("Spiel speichern" if p_saving else "Spiel laden", Vector2(820, 560))


func build() -> void:
	list = UI.vbox(8)
	body.add_child(list)
	_fill()


func _fill() -> void:
	UI.clear(list)
	for slot in SaveManager.SLOTS:
		if saving and slot == 0:
			continue
		var p := UI.panel(UITheme.PANEL_2, UITheme.BORDER, 12)
		var r := UI.hbox(12)
		var info := SaveManager.slot_info(slot)
		var name_ := "Autosave" if slot == 0 else "Slot %d" % slot
		var v := UI.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(UI.label(name_, 19, UITheme.ACCENT))
		if info.is_empty():
			v.add_child(UI.label("- leer -", 16, UITheme.TEXT_DIM))
		else:
			v.add_child(UI.label("Tag %d (%s) %s · %s · Lv %d · %d € · %s" % [int(info.get("day", 1)), info.get("weekday", ""), info.get("time", ""),
				info.get("title", ""), int(info.get("level", 1)), int(info.get("money", 0)), "Sandbox" if info.get("mode", "") == "sandbox" else "Karriere"], 16))
			v.add_child(UI.label("Gespeichert: %s" % info.get("saved_at", ""), 14, UITheme.TEXT_DIM))
		r.add_child(v)
		var s: int = slot
		if saving:
			r.add_child(UI.accent_button("Speichern", func():
				if SaveManager.save_slot(s):
					GameManager.notify("Gespeichert in %s." % name_, "success")
				_fill()))
		else:
			var lb := UI.accent_button("Laden", func(): GameManager.load_game(s))
			lb.disabled = info.is_empty()
			r.add_child(lb)
		if not info.is_empty():
			r.add_child(UI.button("Löschen", func():
				SaveManager.delete_slot(s)
				_fill()))
		p.add_child(r)
		list.add_child(p)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().get_first_node_in_group("game_ui") == null and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()
