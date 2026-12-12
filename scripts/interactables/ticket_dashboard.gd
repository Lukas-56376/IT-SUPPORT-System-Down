extends WorldObject
## Wall dashboard in the IT room showing the open ticket count.

var label: Label
var _t := 0.0


func is_interactive() -> bool:
	return true


func _ready_object() -> void:
	label = Label.new()
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_font_override("font", load("res://assets/fonts/VT323-Regular.ttf"))
	label.position = Vector2(-13, -20)
	label.size = Vector2(26, 12)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.scale = Vector2(1, 1)
	add_child(label)


func _process(delta: float) -> void:
	_t += delta
	if _t < 0.5:
		return
	_t = 0.0
	var open := TicketManager.get_open_tickets()
	var crit := 0
	for t in open:
		if t.priority == "CRITICAL" or t.sla_breached:
			crit += 1
	label.text = str(open.size())
	label.modulate = Color("ff5a5a") if crit > 0 else Color("3ecf7a")
	set_frame_safe(1 if crit > 0 else 0)


func get_prompt() -> String:
	return "[E] Ticket-Dashboard ansehen"


func interact(_player: Node) -> void:
	var open := TicketManager.get_open_tickets()
	var txt := "Offene Tickets: [b]%d[/b]\n\n" % open.size()
	for p in ["CRITICAL", "HIGH", "MEDIUM", "LOW"]:
		var n := 0
		for t in open:
			if t.priority == p:
				n += 1
		txt += "[color=#%s]%s[/color]: %d\n" % [UITheme.PRIORITY_COLORS[p].to_html(false), p, n]
	var breached := 0
	for t in open:
		if t.sla_breached:
			breached += 1
	txt += "\nSLA verletzt: %d\nGelöst heute: %d" % [breached, GameManager.daily.get("tickets_resolved", 0)]
	ui().open_info("Ticket-Dashboard", txt)
