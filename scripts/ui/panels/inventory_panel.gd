extends Modal
## Player inventory (I).

var list: VBoxContainer


func _init() -> void:
	super("Inventar", Vector2(720, 560))
	InventoryManager.inventory_changed.connect(_on_changed)


func _on_changed() -> void:
	if is_inside_tree():
		rebuild()


func build() -> void:
	body.add_child(UI.label("Kapazität: %d / %d" % [InventoryManager.total_carried(), InventoryManager.CAPACITY], 16, UITheme.TEXT_DIM))
	list = UI.vbox(6)
	body.add_child(UI.scroll(list))
	for id in InventoryManager.carried:
		var n: int = InventoryManager.carried[id]
		if n <= 0:
			continue
		var d := InventoryManager.get_def(id)
		var r := UI.hbox(10)
		if d and d.icon:
			var ic := TextureRect.new()
			ic.texture = d.icon
			ic.custom_minimum_size = Vector2(40, 40)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			r.add_child(ic)
		var v := UI.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(UI.label("%s ×%d" % [InventoryManager.item_name(id), n], 18))
		if d:
			v.add_child(UI.wrap_label(d.description, 14, UITheme.TEXT_DIM))
		r.add_child(v)
		if id == "coffee":
			r.add_child(UI.button("Trinken", func():
				InventoryManager.remove_item("coffee")
				InventoryManager.drink_coffee()))
		list.add_child(r)
	if list.get_child_count() == 0:
		list.add_child(UI.label("Dein Inventar ist leer. Ersatzteile findest du im Hardwarelager.", 16, UITheme.TEXT_DIM))
