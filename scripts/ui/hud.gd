extends Control
## Heads-up display: clock/day, career, money, location, objectives,
## alerts (phone, power, open tickets), interaction prompt and toasts.

var time_label: Label
var day_label: Label
var money_label: Label
var level_label: Label
var xp_bar: ProgressBar
var location_label: Label
var prompt_panel: PanelContainer
var prompt_label: Label
var toast_box: VBoxContainer
var objective_box: VBoxContainer
var status_box: HBoxContainer
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_topbar()
	_build_objectives()
	_build_prompt()
	toast_box = UI.vbox(6)
	toast_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	toast_box.position = Vector2(1920 - 470, 76)
	toast_box.custom_minimum_size = Vector2(450, 0)
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_box)
	GameManager.notification_posted.connect(_on_notification)
	GameManager.objectives_changed.connect(_refresh_objectives)
	ProgressionManager.money_changed.connect(_refresh_stats.unbind(1))
	ProgressionManager.xp_changed.connect(_refresh_stats.unbind(2))
	get_viewport().size_changed.connect(_layout)
	_layout()
	_refresh_stats()
	_refresh_objectives()


func _layout() -> void:
	var vs := get_viewport_rect().size
	toast_box.position = Vector2(vs.x - 470, 76)
	prompt_panel.position = Vector2(vs.x / 2.0 - prompt_panel.size.x / 2.0, vs.y - 120)


func _build_topbar() -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.BG, 0.88), UITheme.BORDER, 1, 0, 16, 8))
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var hb := UI.hbox(22)
	bar.add_child(hb)
	day_label = UI.label("", 20, UITheme.TEXT_DIM)
	hb.add_child(day_label)
	time_label = UI.label("08:00", 30, UITheme.TEXT, true)
	hb.add_child(time_label)
	location_label = UI.label("", 20, UITheme.ACCENT)
	hb.add_child(location_label)
	status_box = UI.hbox(10)
	hb.add_child(status_box)
	hb.add_child(UI.spacer())
	var lv := UI.vbox(2)
	level_label = UI.label("", 18)
	lv.add_child(level_label)
	xp_bar = UI.bar(0, 100, UITheme.PURPLE, 8)
	xp_bar.custom_minimum_size.x = 260
	lv.add_child(xp_bar)
	hb.add_child(lv)
	money_label = UI.label("", 24, UITheme.OK, true)
	hb.add_child(money_label)
	var keys := UI.label("", 15, UITheme.TEXT_DIM)
	keys.name = "Keys"
	hb.add_child(keys)


func _build_objectives() -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.BG, 0.72), Color(UITheme.BORDER, 0.6), 1, 6, 12, 8))
	p.position = Vector2(14, 70)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)
	objective_box = UI.vbox(4)
	objective_box.custom_minimum_size.x = 420
	p.add_child(objective_box)


func _build_prompt() -> void:
	prompt_panel = PanelContainer.new()
	prompt_panel.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.BG, 0.9), UITheme.ACCENT, 2, 6, 18, 8))
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label = UI.label("", 22)
	prompt_panel.add_child(prompt_label)
	prompt_panel.visible = false
	add_child(prompt_panel)


func _process(delta: float) -> void:
	time_label.text = TimeManager.get_time_string()
	_t += delta
	if _t > 0.25:
		_t = 0.0
		_refresh_status()
	var p := get_tree().get_first_node_in_group("player")
	var prompt := ""
	if p and not GameManager.is_ui_blocking():
		prompt = p.get_prompt()
	if prompt != "":
		var key := SettingsManager.key_name("interact")
		prompt_label.text = prompt.replace("[E]", "[%s]" % key)
		prompt_panel.visible = true
		prompt_panel.reset_size()
		prompt_panel.position = Vector2(get_viewport_rect().size.x / 2.0 - prompt_panel.size.x / 2.0, get_viewport_rect().size.y - 120)
	else:
		prompt_panel.visible = false
	var w := get_tree().get_first_node_in_group("world")
	if p and w:
		location_label.text = w.room_name_at(p.global_position)


func _refresh_stats() -> void:
	day_label.text = "%s · Tag %d · Woche %d" % [TimeManager.get_weekday_name(), TimeManager.day, TimeManager.get_week()]
	money_label.text = "%d €" % ProgressionManager.money
	level_label.text = "Lv %d  %s" % [ProgressionManager.level, ProgressionManager.get_title()]
	xp_bar.value = ProgressionManager.level_progress() * 100.0
	var keys: Label = find_child("Keys", true, false)
	if keys:
		keys.text = "%s Aufgaben · %s Inventar · %s Tickets · %s Menü" % [SettingsManager.key_name("tasks"), SettingsManager.key_name("inventory"), SettingsManager.key_name("tickets"), SettingsManager.key_name("pause")]


func _refresh_status() -> void:
	_refresh_stats()
	UI.clear(status_box)
	var open := TicketManager.get_open_tickets()
	var mine := TicketManager.get_player_tickets().size()
	var breached := 0
	for t in open:
		if t.sla_breached:
			breached += 1
	status_box.add_child(UI.badge("Tickets: %d offen / %d meine" % [open.size(), mine], UITheme.ACCENT, 16))
	if breached > 0:
		status_box.add_child(UI.badge("SLA verletzt: %d" % breached, UITheme.ERROR, 16))
	if not TicketManager.pending_call.is_empty():
		status_box.add_child(UI.badge("☎ Telefon klingelt!", UITheme.WARN, 16))
	if not TicketManager.walkins.is_empty():
		status_box.add_child(UI.badge("Besucher am Helpdesk: %d" % TicketManager.walkins.size(), UITheme.PURPLE, 16))
	if not ServerManager.has_power:
		status_box.add_child(UI.badge("STROMAUSFALL", UITheme.CRIT, 16))
	if not ServerManager.cooling_ok:
		status_box.add_child(UI.badge("Klima Serverraum AUS", UITheme.CRIT, 16))
	if not SecurityManager.open_incidents().is_empty():
		status_box.add_child(UI.badge("Security-Incident!", UITheme.CRIT, 16))
	if InventoryManager.has_coffee_boost():
		status_box.add_child(UI.badge("☕ Koffein", UITheme.OK, 16))
	if TimeManager.minute_of_day >= TimeManager.WORK_END:
		status_box.add_child(UI.badge("Feierabend - zum Ausgang", UITheme.OK, 16))


func _refresh_objectives() -> void:
	UI.clear(objective_box)
	objective_box.add_child(UI.label("Aufgaben (%s)" % SettingsManager.key_name("tasks"), 17, UITheme.ACCENT))
	var shown := 0
	for o in GameManager.objectives:
		if o["done"]:
			continue
		objective_box.add_child(UI.wrap_label("• " + o["text"], 16, UITheme.TEXT))
		shown += 1
		if shown >= 3:
			break
	if shown == 0:
		objective_box.add_child(UI.wrap_label("Bearbeite Tickets in TicketDesk und halte die IT am Laufen.", 16, UITheme.TEXT_DIM))
	objective_box.get_parent().visible = true


func _on_notification(text: String, kind: String) -> void:
	var color := UITheme.ACCENT
	match kind:
		"success": color = UITheme.OK
		"warning": color = UITheme.WARN
		"error": color = UITheme.ERROR
		"event", "alert": color = UITheme.CRIT
		"ticket": color = UITheme.PURPLE
		"phone": color = UITheme.WARN
	if kind in ["warning", "error", "event", "alert"]:
		AudioManager.play("notify", -6.0)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.PANEL, 0.95), color, 2, 6, 12, 8))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UI.wrap_label(text, 17)
	l.custom_minimum_size.x = 420
	p.add_child(l)
	toast_box.add_child(p)
	while toast_box.get_child_count() > 6:
		var old := toast_box.get_child(0)
		toast_box.remove_child(old)
		old.queue_free()
	var tw := p.create_tween()
	tw.tween_interval(6.0 if kind in ["event", "alert", "phone"] else 4.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)
