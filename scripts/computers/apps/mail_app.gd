extends OSApp
## Mail client: inbox, reading mails, header analysis and the phishing
## workflow for mails reported by employees (classify, purge, block, reply).

var list_box: VBoxContainer
var view: VBoxContainer
var selected := -1
var show_headers := false
var feedback := ""
var _dirty := true


func build() -> void:
	var top := UI.hbox()
	top.add_child(UI.label("Posteingang · it-support@nordwind-logistik.de", 17, UITheme.TEXT_DIM))
	top.add_child(UI.spacer())
	top.add_child(UI.button("Blockierte Domains", _show_blocked))
	add_child(top)
	var parts := split(470)
	add_child(parts[0])
	list_box = UI.vbox(3)
	parts[1].add_child(UI.scroll(list_box))
	view = UI.vbox(8)
	parts[2].add_child(UI.scroll(view))
	MailManager.mails_changed.connect(_mark)
	_rebuild()


func _mark() -> void:
	_dirty = true


func refresh() -> void:
	if _dirty:
		_rebuild()


func _rebuild() -> void:
	_dirty = false
	UI.clear(list_box)
	var mails := MailManager.mails.duplicate()
	mails.reverse()
	for m in mails:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 54)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var flag := ""
		if m["kind"] == "report":
			flag = "⚑ " if m["classified"] == "" else "✔ "
		b.text = "%s%s%s\n%s · %s" % ["● " if not m["read"] else "", flag, m["subject"], m["from_name"], TimeManager.format_abs(int(m["t"]))]
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 15)
		var sel: bool = int(m["id"]) == selected
		b.add_theme_stylebox_override("normal", UITheme.box(UITheme.PANEL_3 if sel else UITheme.PANEL_2, UITheme.ACCENT if sel else UITheme.BORDER, 1, 4, 8, 4))
		var mid := int(m["id"])
		b.pressed.connect(func():
			selected = mid
			feedback = ""
			show_headers = false
			MailManager.mark_read(mid)
			_rebuild())
		list_box.add_child(b)
	if mails.is_empty():
		list_box.add_child(UI.label("Keine Mails.", 16, UITheme.TEXT_DIM))
	_show()


func _show() -> void:
	UI.clear(view)
	var m := MailManager.get_mail(selected)
	if m.is_empty():
		view.add_child(UI.label("Keine Mail ausgewählt.", 20, UITheme.TEXT_DIM))
		view.add_child(UI.wrap_label("Mitarbeiter leiten verdächtige Mails an die IT weiter (⚑). Prüfe Absender, Links und Header und klassifiziere sie.", 16, UITheme.TEXT_DIM))
		return
	view.add_child(UI.label(m["subject"], 22))
	view.add_child(UI.label("Von: %s <%s> · %s" % [m["from_name"], m["from_addr"], TimeManager.format_abs(int(m["t"]))], 15, UITheme.TEXT_DIM))
	var bp := UI.panel(UITheme.PANEL_2, UITheme.BORDER, 12)
	bp.add_child(UI.wrap_label(m["body"], 17))
	view.add_child(bp)
	if m["kind"] != "report":
		return
	var o: Dictionary = m["original"]
	view.add_child(UI.label("Weitergeleitete Nachricht", 18, UITheme.ACCENT))
	var op := UI.panel(Color("f2f2ef"), UITheme.BORDER, 14)
	var ov := UI.vbox(6)
	ov.add_child(UI.label("Von: %s <%s>" % [o.get("from_name", ""), o.get("from_addr", "")], 16, Color("202530")))
	if o.get("reply_to", "") != "":
		ov.add_child(UI.label("Antwort an: %s" % o["reply_to"], 16, Color("202530")))
	ov.add_child(UI.label("Betreff: %s" % o.get("subject", ""), 17, Color("101318")))
	var body := UI.wrap_label(o.get("body", ""), 16, Color("202530"))
	ov.add_child(body)
	for link in o.get("links", []):
		var lb := UI.label("🔗 %s" % link["text"], 16, Color("1a5fd0"))
		lb.tooltip_text = "Linkziel: %s" % link["url"]
		lb.mouse_filter = Control.MOUSE_FILTER_STOP
		ov.add_child(lb)
		ov.add_child(UI.label("   (Ziel beim Überfahren: %s)" % link["url"], 13, Color("606878")))
	if o.get("attachment", "") != "":
		ov.add_child(UI.label("📎 Anhang: %s" % o["attachment"], 16, Color("8a2020")))
	op.add_child(ov)
	view.add_child(op)
	view.add_child(UI.button("Header ausblenden" if show_headers else "Header analysieren", func():
		show_headers = not show_headers
		_show()))
	if show_headers:
		var h: Dictionary = o.get("headers", {})
		var hp := UI.panel(Color("0e1118"), UITheme.BORDER, 10)
		var txt := ""
		for k in ["spf", "dkim", "dmarc"]:
			var val: String = h.get(k, "-")
			var col := "3ecf7a" if val == "pass" else "ff5a5a"
			txt += "%s: [color=#%s]%s[/color]\n" % [k.to_upper(), col, val]
		txt += "Return-Path: %s\nReceived: from [%s]\n" % [h.get("return_path", "-"), h.get("received_ip", "-")]
		var ip: String = h.get("received_ip", "")
		if ip in SecurityManager.BAD_IPS:
			txt += "[color=#ff5a5a]Reputation: IP ist als bösartig bekannt (Threat Intelligence)[/color]"
		hp.add_child(UI.rich(txt, 16))
		view.add_child(hp)
	if feedback != "":
		view.add_child(UI.rich(feedback, 17))
	if m["classified"] == "":
		view.add_child(UI.label("Bewertung", 18, UITheme.ACCENT))
		var hb := UI.hbox()
		for v in [["Phishing", "phishing", UITheme.ERROR], ["Spam", "spam", UITheme.WARN], ["Legitim", "legit", UITheme.OK]]:
			var verdict: String = v[1]
			hb.add_child(UI.accent_button(v[0], func():
				var r := MailManager.classify(int(m["id"]), verdict)
				feedback = ("[color=#3ecf7a]%s[/color]" if r.begins_with("Richtig") else "[color=#ff5a5a]%s[/color]") % r
				_rebuild(), v[2].darkened(0.4)))
		view.add_child(hb)
	else:
		view.add_child(UI.label("Bewertet als: %s" % MailManager.verdict_name(m["classified"]), 17, UITheme.TEXT_DIM))
		var hb2 := UI.hbox()
		if m["classified"] == "phishing" and not m["purged"]:
			hb2.add_child(UI.button("Aus allen Postfächern entfernen", func():
				feedback = result_bb(MailManager.purge(int(m["id"])), "Mail aus allen Postfächern entfernt.")
				_rebuild()))
		if m["classified"] in ["phishing", "spam"] and not m["blocked"]:
			hb2.add_child(UI.button("Absenderdomain blockieren", func():
				feedback = result_bb(MailManager.block_sender(int(m["id"])), "Domain im Mailfilter blockiert.")
				_rebuild()))
		if not m["replied"]:
			hb2.add_child(UI.button("Melder antworten", func():
				MailManager.reply(int(m["id"]))
				feedback = "[color=#3ecf7a]Rückmeldung an %s gesendet.[/color]" % m["from_name"]
				_rebuild()))
		view.add_child(hb2)
		if m["classified"] == "phishing":
			view.add_child(UI.wrap_label("Tipp: Hat jemand geklickt? Prüfe im Security Center auf kompromittierte Konten und setze ggf. Passwörter zurück.", 15, UITheme.TEXT_DIM))


func _show_blocked() -> void:
	UI.clear(view)
	selected = -1
	view.add_child(UI.label("Blockierte Absenderdomains", 20, UITheme.ACCENT))
	if MailManager.blocked_domains.is_empty():
		view.add_child(UI.label("Keine.", 16, UITheme.TEXT_DIM))
	for d in MailManager.blocked_domains:
		var r := UI.hbox()
		r.add_child(UI.label(d, 17))
		r.add_child(UI.spacer())
		var dom: String = d
		r.add_child(UI.button("Freigeben", func():
			MailManager.unblock_domain(dom)
			_show_blocked()))
		view.add_child(r)
