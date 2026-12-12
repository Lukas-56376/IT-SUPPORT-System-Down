extends Modal
## Disposal station: e-waste bin or shredder (also security drop-off).

var method := ""
var list: VBoxContainer
var msg: Label


func _init(p_method: String) -> void:
	method = p_method
	super("Datenträger-Shredder & Sicherheitsabgabe" if p_method == "shredder" else "Elektroschrott", Vector2(760, 520))


func build() -> void:
	body.add_child(UI.wrap_label("Datenträger (Festplatten, USB-Sticks) gehören in den Shredder. Sonstige defekte Teile in den Elektroschrott. Unbekannte USB-Sticks werden am Shredder als Sicherheitsfund abgegeben." , 16, UITheme.TEXT_DIM))
	msg = UI.label("", 16, UITheme.WARN)
	body.add_child(msg)
	list = UI.vbox(4)
	body.add_child(UI.scroll(list))
	InventoryManager.inventory_changed.connect(_fill)
	_fill()


func _fill() -> void:
	if not is_inside_tree():
		return
	UI.clear(list)
	var any := false
	for id in InventoryManager.carried:
		var d := InventoryManager.get_def(id)
		if d == null or InventoryManager.carried[id] <= 0:
			continue
		any = true
		var r := UI.hbox()
		var l := UI.label("%s ×%d" % [d.display_name, InventoryManager.carried[id]], 17)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(l)
		var iid: String = id
		var m := method
		if d.category == "security" and method == "shredder":
			m = "security"
		var b := UI.button("Als Sicherheitsfund abgeben" if m == "security" else "Entsorgen", func():
			var err := InventoryManager.dispose(iid, m)
			if err != "":
				msg.text = err
				AudioManager.play("error", -8.0)
			else:
				msg.text = ""
				AudioManager.play("pickup", -6.0))
		if d.disposal == "":
			b.disabled = true
			b.tooltip_text = "Funktionsfähige Teile ins Lager zurücklegen."
		r.add_child(b)
		list.add_child(r)
	if not any:
		list.add_child(UI.label("Du trägst nichts bei dir.", 16, UITheme.TEXT_DIM))
