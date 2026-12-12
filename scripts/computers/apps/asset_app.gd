extends OSApp
## Asset Manager: hardware inventory, stock, ordering parts and buying
## upgrades for the IT department.

var tabs: TabContainer
var msg := ""


func build() -> void:
	var top := UI.hbox()
	var budget := UI.label("", 18, UITheme.OK)
	budget.name = "Budget"
	top.add_child(budget)
	add_child(top)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(tabs)
	_rebuild_tabs()
	ProgressionManager.upgrades_changed.connect(_rebuild_tabs)
	InventoryManager.storage_changed.connect(_rebuild_tabs)
	refresh()


func refresh() -> void:
	var b: Label = find_child("Budget", true, false)
	if b:
		b.text = "IT-Budget: %d €" % ProgressionManager.money


func _rebuild_tabs() -> void:
	if not is_inside_tree() and tabs.get_child_count() > 0:
		return
	var cur := tabs.current_tab
	for c in tabs.get_children():
		tabs.remove_child(c)
		c.queue_free()
	tabs.add_child(_assets_tab())
	tabs.add_child(_stock_tab())
	tabs.add_child(_shop_tab())
	if cur >= 0 and cur < tabs.get_child_count():
		tabs.current_tab = cur


func _assets_tab() -> Control:
	var v := UI.vbox(3)
	var header := UI.label("%-12s %-26s %-18s %-14s %-10s %s" % ["ID", "Modell", "Nutzer", "IP", "Zustand", "Hinweise"], 16, UITheme.ACCENT, true)
	v.add_child(header)
	for a in AssetManager.list_by_type(""):
		var owner := ""
		if a.get("owner", "") == "player":
			owner = "Du"
		elif a.get("owner", "") != "":
			owner = EmployeeManager.get_employee(a["owner"]).get("name", a["owner"])
		var notes := []
		if a.get("malware", false):
			notes.append("MALWARE")
		if a.get("isolated", false):
			notes.append("isoliert")
		if a.has("patched") and not a["patched"]:
			notes.append("Patches fehlen")
		if a["type"] == "printer":
			notes.append("Toner %d %%" % int(a.get("toner", 0)))
		if int(a.get("year", 2024)) <= 2018:
			notes.append("Altgerät")
		var col := UITheme.TEXT
		if a["state"] != "ok" or a.get("malware", false):
			col = UITheme.ERROR
		v.add_child(UI.label("%-12s %-26s %-18s %-14s %-10s %s" % [a["id"], str(a["model"]).substr(0, 25), owner.substr(0, 17), a["ip"], a["state"], ", ".join(notes)], 16, col, true))
	var s := UI.scroll(v)
	s.name = "Inventar (%d)" % AssetManager.assets.size()
	return s


func _stock_tab() -> Control:
	var v := UI.vbox(4)
	v.add_child(UI.wrap_label("Bestand im Hardwarelager (Raum neben der IT). Entnahme direkt am Regal.", 15, UITheme.TEXT_DIM))
	var ids: Array = InventoryManager.defs.keys()
	ids.sort()
	for id in ids:
		var d: ItemData = InventoryManager.defs[id]
		if d.category in ["waste", "security"]:
			continue
		var n: int = InventoryManager.storage.get(id, 0)
		v.add_child(UI.label("%-28s Lager: %3d   dabei: %d" % [d.display_name, n, InventoryManager.count(id)], 16, UITheme.ERROR if n == 0 else UITheme.TEXT, true))
	var pend := InventoryManager.deliveries
	if not pend.is_empty():
		v.add_child(UI.label("Ausstehende Lieferungen:", 17, UITheme.ACCENT))
		for d2 in pend:
			v.add_child(UI.label("  %dx %s (Tag %d)" % [int(d2["count"]), InventoryManager.item_name(d2["item"]), int(d2["day"])], 16))
	var s := UI.scroll(v)
	s.name = "Lagerbestand"
	return s


func _shop_tab() -> Control:
	var v := UI.vbox(8)
	var res := UI.rich(msg, 16)
	v.add_child(res)
	v.add_child(UI.label("Ersatzteile bestellen", 20, UITheme.ACCENT))
	var ids: Array = InventoryManager.defs.keys()
	ids.sort()
	for id in ids:
		var d: ItemData = InventoryManager.defs[id]
		if d.price <= 0:
			continue
		var r := UI.hbox()
		var l := UI.label("%s - %d €" % [d.display_name, d.price], 17)
		l.custom_minimum_size.x = 320
		l.tooltip_text = d.description
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		r.add_child(l)
		var amount := UI.option(["1", "2", "5"], 0)
		r.add_child(amount)
		var iid: String = id
		r.add_child(UI.button("Bestellen (morgen)", func():
			var n := int(amount.get_item_text(amount.selected))
			msg = result_bb(InventoryManager.order(iid, n, false), "Bestellt.")
			_rebuild_tabs()))
		r.add_child(UI.button("Express (sofort, +50 %)", func():
			var n2 := int(amount.get_item_text(amount.selected))
			msg = result_bb(InventoryManager.order(iid, n2, true), "Express geliefert.")
			_rebuild_tabs()))
		v.add_child(r)
	v.add_child(UI.sep())
	v.add_child(UI.label("Upgrades & Investitionen", 20, UITheme.ACCENT))
	var ups: Array = ProgressionManager.upgrade_defs.values()
	ups.sort_custom(func(a, b): return a.min_level * 10000 + a.price < b.min_level * 10000 + b.price)
	for u in ups:
		var p := UI.panel(UITheme.PANEL_2, UITheme.OK if ProgressionManager.has_upgrade(u.id) else UITheme.BORDER, 10)
		var row := UI.hbox(12)
		var info := UI.vbox(2)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UI.label("%s  ·  %d €  ·  ab Level %d" % [u.display_name, u.price, u.min_level], 18))
		info.add_child(UI.wrap_label(u.description, 15, UITheme.TEXT_DIM))
		row.add_child(info)
		if ProgressionManager.has_upgrade(u.id):
			row.add_child(UI.label("✔ installiert", 17, UITheme.OK))
		else:
			var uid: String = u.id
			var b := UI.accent_button("Kaufen", func():
				ProgressionManager.buy_upgrade(uid)
				_on_upgrade(uid))
			b.disabled = not ProgressionManager.can_buy_upgrade(u.id)
			if ProgressionManager.level < u.min_level and GameManager.mode != "sandbox":
				b.tooltip_text = "Erst ab Level %d" % u.min_level
			elif ProgressionManager.money < u.price:
				b.tooltip_text = "Nicht genug Budget"
			row.add_child(b)
		p.add_child(row)
		v.add_child(p)
	var s := UI.scroll(v)
	s.name = "Bestellung & Upgrades"
	return s


func _on_upgrade(id: String) -> void:
	match id:
		"junior_admin":
			EmployeeManager.add_colleague("junior", "Tim Becker", "PC-IT-05", 26)
		"monitoring_pro", "edr", "siem", "spam_filter":
			pass
