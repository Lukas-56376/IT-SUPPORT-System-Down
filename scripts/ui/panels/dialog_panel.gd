extends Modal
## Conversation with an employee: status, walk-in problems, interviews for
## open tickets and small talk. Shows how the IT situation affects people.

var emp_id := ""
var log_box: VBoxContainer
var options_box: VBoxContainer


func _init(p_emp: String) -> void:
	emp_id = p_emp
	super(EmployeeManager.get_employee(p_emp).get("name", p_emp), Vector2(820, 560))


func build() -> void:
	var e := EmployeeManager.get_employee(emp_id)
	var hb := UI.hbox(14)
	var portrait := TextureRect.new()
	var at := AtlasTexture.new()
	at.atlas = load("res://assets/characters/char_%02d.png" % int(e.get("sprite", 1)))
	at.region = Rect2(0, 0, 16, 24)
	portrait.texture = at
	portrait.custom_minimum_size = Vector2(64, 96)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hb.add_child(portrait)
	var info := UI.vbox(4)
	info.add_child(UI.label("%s · %s" % [e.get("position", ""), EmployeeManager.department_name(e.get("department", ""))], 18, UITheme.TEXT_DIM))
	var sat: float = e.get("satisfaction", 50.0)
	var sh := UI.hbox()
	sh.add_child(UI.label("Zufriedenheit", 16, UITheme.TEXT_DIM))
	var bar := UI.bar(sat, 100, UITheme.OK if sat >= 60 else (UITheme.WARN if sat >= 35 else UITheme.ERROR), 10)
	bar.custom_minimum_size.x = 200
	sh.add_child(bar)
	sh.add_child(UI.label("%d %%" % int(sat), 16))
	info.add_child(sh)
	var traits: Array = e.get("traits", [])
	info.add_child(UI.label("IT-Kenntnisse: %s · Eigenschaften: %s" % ["★".repeat(int(e.get("it_skill", 1))), ", ".join(traits)], 15, UITheme.TEXT_DIM))
	hb.add_child(info)
	body.add_child(hb)
	body.add_child(UI.sep())
	log_box = UI.vbox(6)
	body.add_child(log_box)
	_say(_greeting())
	body.add_child(UI.spacer(false))
	options_box = UI.vbox(6)
	body.add_child(options_box)
	_build_options()


func _say(text: String, who := "") -> void:
	var e := EmployeeManager.get_employee(emp_id)
	var name_: String = e.get("first", "") if who == "" else who
	log_box.add_child(UI.rich("[color=#3ea6ff]%s:[/color] %s" % [name_, text], 18))


func _greeting() -> String:
	var e := EmployeeManager.get_employee(emp_id)
	if e.get("colleague", false):
		var load_ := TicketManager.colleague_load(emp_id)
		return "Hey! Ich habe gerade %d Ticket(s) auf dem Tisch. Wenn du nicht weiterkommst, eskalier ruhig an mich - aber nicht zu viel, ich habe auch nur zwei Hände." % load_
	if TicketManager.has_walkin(emp_id):
		return "Gut, dass ich Sie erwische! Ich habe ein Problem mit meinem Rechner …"
	var blocker := EmployeeManager.work_blocker(emp_id)
	if blocker != "":
		match blocker:
			"Kein Benutzerkonto":
				return "Ich bin neu hier, aber ich habe noch gar kein Benutzerkonto. Ich kann überhaupt nicht arbeiten!"
			"Konto deaktiviert":
				return "Mein Konto ist plötzlich deaktiviert! Ich komme an gar nichts mehr ran."
			"Konto gesperrt":
				return "Ich habe mich wohl zu oft vertippt - mein Konto ist gesperrt."
			"PC defekt":
				return "Mein PC geht nicht. Ich sitze hier und kann nichts tun."
			"PC isoliert":
				return "Mein PC hat kein Netzwerk mehr, angeblich wegen eines Virus?! Wann kann ich wieder arbeiten?"
			"Kein Netzwerk":
				return "Bei mir geht gar nichts - kein Netzwerk, keine Mails, kein Laufwerk."
	var open := TicketManager.get_open_tickets_for(emp_id)
	if not open.is_empty():
		var t: Ticket = open[0]
		if t.sla_breached:
			return "Wann wird denn mein Ticket %s endlich bearbeitet? Ich warte schon ewig!" % t.number
		return "Hallo! Gibt es schon Neuigkeiten zu meinem Ticket %s?" % t.number
	var sat: float = e.get("satisfaction", 50.0)
	if sat > 75:
		return ["Die IT macht gerade einen super Job, danke!", "Alles läuft rund, danke der Nachfrage!", "Schön, dich zu sehen! Bei mir ist alles gut."][randi() % 3]
	if sat < 40:
		return ["Ehrlich gesagt bin ich mit der IT gerade nicht zufrieden.", "Irgendwas ist hier immer kaputt …"][randi() % 2]
	return ["Hallo! Alles in Ordnung bei mir.", "Viel zu tun heute, aber die Technik spielt mit.", "Hi! Kaffee ist übrigens frisch."][randi() % 3]


func _build_options() -> void:
	UI.clear(options_box)
	var e := EmployeeManager.get_employee(emp_id)
	if TicketManager.has_walkin(emp_id):
		options_box.add_child(UI.accent_button("Problem aufnehmen (Ticket erstellen und übernehmen)", _accept_walkin))
	for t in TicketManager.get_open_tickets_for(emp_id):
		if t.assignee != "player":
			continue
		for d in t.tpl.get("diagnostics", []):
			if d["mode"] == "interview" and not d["id"] in t.diagnostics_done:
				var tk: Ticket = t
				var did: String = d["id"]
				options_box.add_child(UI.button("%s: %s" % [t.number, t.fill(d["label"])], func():
					var res := TicketManager.run_diagnostic(tk, did)
					_say(res)
					_build_options()))
	if not e.get("colleague", false):
		options_box.add_child(UI.button("Tipp zur IT-Sicherheit geben", func():
			if e.get("tip_day", -1) == TimeManager.day:
				_say("Das hast du mir heute schon erklärt. Ich habe es verstanden!")
				return
			e["tip_day"] = TimeManager.day
			EmployeeManager.change_satisfaction(emp_id, 1.0)
			_say(["Verdächtige Mails melde ich ab jetzt sofort, versprochen.", "Passwort auf dem Post-it? Ich werfe es gleich weg …", "USB-Sticks vom Parkplatz stecke ich nicht mehr ein, alles klar."][randi() % 3])
			_build_options()))
	options_box.add_child(UI.button("Tschüss", close))


func _accept_walkin() -> void:
	var t := TicketManager.accept_walkin(emp_id)
	if t:
		_say(t.description)
		log_box.add_child(UI.label("→ Ticket %s erstellt und dir zugewiesen (%s)." % [t.number, t.priority], 16, UITheme.OK))
	else:
		_say("Ach, hat sich erledigt.")
	_build_options()
