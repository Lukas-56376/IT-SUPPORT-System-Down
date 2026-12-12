extends Modal
## End-of-day report with rating, salary and next-day button.

var report := {}


func _init(p_report: Dictionary) -> void:
	report = p_report
	super("Tagesbericht", Vector2(900, 0))
	closable = false
	pauses_game = true


func build() -> void:
	var r := report
	var grade_col: Color = {"A": UITheme.OK, "B": UITheme.OK, "C": UITheme.WARN, "D": UITheme.WARN}.get(r["grade"], UITheme.ERROR)
	var hb := UI.hbox(20)
	var g := UI.label(r["grade"], 96, grade_col)
	hb.add_child(g)
	var v := UI.vbox(4)
	v.add_child(UI.label("%s, Tag %d" % [r["weekday"], int(r["day"])], 24))
	v.add_child(UI.label("Bewertung: %d / 100" % int(r["score"]), 20, grade_col))
	v.add_child(UI.label("Gehalt: +%d € · Bonus: +%d € · XP heute: %d" % [int(r["salary"]), int(r["bonus"]), int(r["xp"])], 18, UITheme.OK))
	hb.add_child(v)
	body.add_child(hb)
	body.add_child(UI.sep())
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 6)
	for pair in [["Gelöste Tickets", r["resolved"]], ["Neue Tickets", r["created"]], ["Offene Tickets", r["open"]],
			["SLA-Verletzungen", r["sla_breaches"]], ["Zufriedenheit", "%d %%" % int(r["satisfaction"])],
			["Verfügbarkeit", "%.1f %%" % float(r["availability"])], ["Sicherheitsvorfälle", r["incidents"]],
			["Incidents gelöst", r["incidents_closed"]], ["Phishing erkannt", r["phishing_caught"]],
			["Phishing verpasst", r["phishing_missed"]], ["Falsche Lösungen", r["wrong_fixes"]]]:
		grid.add_child(UI.label(pair[0], 17, UITheme.TEXT_DIM))
		grid.add_child(UI.label(str(pair[1]), 17))
	body.add_child(grid)
	var ev: Array = r.get("events", [])
	if not ev.is_empty():
		body.add_child(UI.wrap_label("Ereignisse: " + ", ".join(ev), 16, UITheme.WARN))
	body.add_child(UI.wrap_label(_comment(), 17, UITheme.TEXT))
	var row := UI.hbox()
	row.add_child(UI.button("Hauptmenü", func(): GameManager.go_to_main_menu()))
	row.add_child(UI.spacer())
	row.add_child(UI.accent_button("Nächster Arbeitstag →", _next))
	body.add_child(row)


func _comment() -> String:
	match report["grade"]:
		"A": return "Ralf Zimmermann: \"Hervorragende Arbeit heute! Genau so stelle ich mir den IT-Support vor.\""
		"B": return "Ralf Zimmermann: \"Guter Tag. Ein paar Kleinigkeiten gehen noch besser.\""
		"C": return "Ralf Zimmermann: \"Solide, aber achte mehr auf die SLAs und offene Tickets.\""
		"D", "E": return "Ralf Zimmermann: \"Das war nicht gut. Die Kollegen haben sich beschwert.\""
	return "Dr. Brandt: \"So kann es nicht weitergehen. Ich erwarte morgen deutliche Verbesserungen.\""


func _next() -> void:
	close()
	var w := get_tree().get_first_node_in_group("world")
	if w and w.player:
		var spawn: Array = w.layout["player_spawn"]
		w.player.global_position = WorldGrid.to_pos(Vector2i(int(spawn[0]), int(spawn[1])))
	GameManager.start_next_day()
