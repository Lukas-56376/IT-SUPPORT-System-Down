extends Modal
## Hardware storage shelf: move parts between storage and inventory.

var left: VBoxContainer
var right: VBoxContainer


func _init() -> void:
	super("Hardwarelager", Vector2(1000, 640))


func build() -> void:
	var hb := UI.hbox(16)
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var lp := UI.vbox(6)
	lp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lp.add_child(UI.label("Lagerbestand", 20, UITheme.ACCENT))
	left = UI.vbox(4)
	lp.add_child(UI.scroll(left))
	var rp := UI.vbox(6)
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rp.add_child(UI.label("Dein Inventar", 20, UITheme.ACCENT))
	right = UI.vbox(4)
	rp.add_child(UI.scroll(right))
	hb.add_child(lp)
	hb.add_child(rp)
	body.add_child(hb)
	body.add_child(UI.wrap_label("Fehlt etwas? Bestellungen im Asset Manager an deinem PC. Nachschub kommt am nächsten Morgen (Express sofort).", 15, UITheme.TEXT_DIM))
	InventoryManager.inventory_changed.connect(_fill)
	InventoryManager.storage_changed.connect(_fill)
	_fill()


func _row(id: String, count: int, btn_text: String, cb: Callable) -> HBoxContainer:
	var r := UI.hbox(8)
	var d := InventoryManager.get_def(id)
	if d and d.icon:
		var ic := TextureRect.new()
		ic.texture = d.icon
		ic.custom_minimum_size = Vector2(32, 32)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		r.add_child(ic)
	var l := UI.label("%s  ×%d" % [InventoryManager.item_name(id), count], 17)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if d:
		l.tooltip_text = d.description
		l.mouse_filter = Control.MOUSE_FILTER_STOP
	r.add_child(l)
	r.add_child(UI.button(btn_text, cb))
	return r


func _fill() -> void:
	if not is_inside_tree():
		return
	UI.clear(left)
	UI.clear(right)
	var keys := InventoryManager.storage.keys()
	keys.sort()
	for id in keys:
		var n: int = InventoryManager.storage[id]
		if n <= 0:
			continue
		var iid: String = id
		left.add_child(_row(id, n, "Nehmen →", func():
			if not InventoryManager.take_from_storage(iid):
				GameManager.notify("Inventar voll (%d Plätze)." % InventoryManager.CAPACITY, "warning")))
	if left.get_child_count() == 0:
		left.add_child(UI.label("Lager ist leer.", 16, UITheme.TEXT_DIM))
	for id in InventoryManager.carried:
		var n2: int = InventoryManager.carried[id]
		if n2 <= 0:
			continue
		var iid2: String = id
		right.add_child(_row(id, n2, "← Ablegen", func(): InventoryManager.put_into_storage(iid2)))
	right.add_child(UI.label("Belegt: %d / %d" % [InventoryManager.total_carried(), InventoryManager.CAPACITY], 15, UITheme.TEXT_DIM))
