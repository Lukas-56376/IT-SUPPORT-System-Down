extends OSApp
## TicketDesk - the ITSM tool: queue with filters/search/sort and the full
## ticket workspace.

const STATUS_FILTERS := ["Offen", "Meine", "Nicht zugewiesen", "Gelöst", "Geschlossen", "Alle"]
const SORTS := ["Priorität", "SLA", "Neueste", "Älteste"]

var status_opt: OptionButton
var cat_opt: OptionButton
var sort_opt: OptionButton
var search: LineEdit
var list_box: VBoxContainer
var detail_scroll: ScrollContainer
var detail_holder: VBoxContainer
var stats_label: Label
var selected_id := -1
var _dirty := true
var _tick := 0


func build() -> void:
	var tb := UI.hbox(8)
	status_opt = UI.option(STATUS_FILTERS, 0)
	cat_opt = UI.option(["Alle"] + Ticket.CATEGORIES, 0)
	sort_opt = UI.option(SORTS, 0)
	search = UI.line_edit("Suche: Nummer, Titel, Melder …")
	for o in [status_opt, cat_opt, sort_opt]:
		o.item_selected.connect(func(_i): _mark())
	search.text_changed.connect(func(_t): _mark())
	tb.add_child(UI.label("Filter", 16, UITheme.TEXT_DIM))
	tb.add_child(status_opt)
	tb.add_child(cat_opt)
	tb.add_child(UI.label("Sortierung", 16, UITheme.TEXT_DIM))
	tb.add_child(sort_opt)
	tb.add_child(search)
	add_child(tb)
	stats_label = UI.label("", 15, UITheme.TEXT_DIM)
	add_child(stats_label)
	var parts := split(520)
	add_child(parts[0])
	list_box = UI.vbox(4)
	parts[1].add_child(UI.scroll(list_box))
	detail_holder = UI.vbox(8)
	detail_scroll = UI.scroll(detail_holder)
	parts[2].add_child(detail_scroll)
	TicketManager.tickets_changed.connect(_mark)
	TicketManager.ticket_created.connect(_on_created)
	_rebuild_list()
	_show_detail()


func _mark() -> void:
	_dirty = true


func _on_created(_t: Ticket) -> void:
	_dirty = true


func open_with(arg: Variant) -> void:
	if arg is int:
		selected_id = arg
		status_opt.select(STATUS_FILTERS.size() - 1)
		_rebuild_list()
		_show_detail()


func refresh() -> void:
	_tick += 1
	if _dirty or _tick % 5 == 0:
		_rebuild_list()


func _process(_d: float) -> void:
	if _dirty and is_visible_in_tree():
		_rebuild_list()


func _rebuild_list() -> void:
	_dirty = false
	UI.clear(list_box)
	var status: String = STATUS_FILTERS[status_opt.selected]
	var sort: String = SORTS[sort_opt.selected]
	var res := TicketManager.query(status if status != "Alle" else "", cat_opt.get_item_text(cat_opt.selected), search.text, sort if sort != "Älteste" else "")
	for t in res:
		list_box.add_child(_row(t))
	if res.is_empty():
		list_box.add_child(UI.label("Keine Tickets für diesen Filter.", 16, UITheme.TEXT_DIM))
	var open := TicketManager.get_open_tickets()
	var breached := open.filter(func(x): return x.sla_breached).size()
	stats_label.text = "%d offen · %d mir zugewiesen · %d nicht zugewiesen · %d SLA verletzt · heute gelöst: %d" % [
		open.size(), TicketManager.get_player_tickets().size(),
		open.filter(func(x): return x.assignee == "").size(), breached, GameManager.daily.get("tickets_resolved", 0)]


func _row(t: Ticket) -> Control:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = false
	b.custom_minimum_size = Vector2(0, 58)
	var sel := t.id == selected_id
	b.add_theme_stylebox_override("normal", UITheme.box(UITheme.PANEL_3 if sel else UITheme.PANEL_2, UITheme.ACCENT if sel else UITheme.BORDER, 1, 4, 8, 4))
	b.add_theme_stylebox_override("hover", UITheme.box(UITheme.PANEL_3, UITheme.ACCENT, 1, 4, 8, 4))
	var hb := UI.hbox(8)
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 6
	hb.offset_right = -6
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stripe := ColorRect.new()
	stripe.color = UITheme.PRIORITY_COLORS.get(t.priority, UITheme.ACCENT)
	stripe.custom_minimum_size = Vector2(5, 0)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(stripe)
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := UI.label("%s · %s · %s" % [t.number, t.priority, t.status], 14, UITheme.TEXT_DIM)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var title := UI.label(t.title, 17)
	title.clip_text = true
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(title)
	hb.add_child(v)
	var right := ""
	var col := UITheme.TEXT_DIM
	if t.is_open():
		if t.sla_breached:
			right = "SLA ✘"
			col = UITheme.ERROR
		else:
			right = "%d Min" % int(t.sla_remaining())
			col = UITheme.WARN if t.sla_remaining() < 30 else UITheme.TEXT_DIM
		if t.assignee == "player":
			right = "★ " + right
	var rl := UI.label(right, 15, col)
	rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(rl)
	b.add_child(hb)
	var tid := t.id
	b.pressed.connect(func():
		AudioManager.play("click", -12.0)
		selected_id = tid
		_rebuild_list()
		_show_detail())
	return b


func _show_detail() -> void:
	UI.clear(detail_holder)
	var t := TicketManager.get_ticket(selected_id)
	if t == null:
		var p := UI.vbox(8)
		p.add_child(UI.label("Kein Ticket ausgewählt", 22, UITheme.TEXT_DIM))
		p.add_child(UI.wrap_label("Wähle links ein Ticket aus. Ablauf: Übernehmen → Diagnose → Ursache dokumentieren → Lösung durchführen → Ticket lösen.", 16, UITheme.TEXT_DIM))
		detail_holder.add_child(p)
		return
	var v := TicketWorkView.new(t, false)
	v.kb_requested.connect(func(kb): open_app("knowledge_base", kb))
	detail_holder.add_child(v)
