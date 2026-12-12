extends Node
## IT mailbox: internal info mails, newsletters and - most importantly -
## suspicious e-mails reported by employees. The player inspects headers,
## links and attachments, classifies them and neutralises phishing campaigns.

signal mails_changed
signal mail_received(mail: Dictionary)

var templates := {}
var mails: Array = []
var campaigns: Array = []
var blocked_domains: Array = []
var _mail_id := 1
var _campaign_id := 1
var _used_phish: Array = []


func _ready() -> void:
	templates = DataLoader.load_json("res://data/mails/mail_templates.json")


func reset_state() -> void:
	mails.clear()
	campaigns.clear()
	blocked_domains.clear()
	_used_phish.clear()
	_mail_id = 1
	_campaign_id = 1


func send_welcome_mails() -> void:
	for i in templates["info"].size():
		var t: Dictionary = templates["info"][i]
		add_mail({"kind": "info", "from_name": t["from_name"], "from_addr": t["from_addr"],
			"subject": t["subject"], "body": t["body"], "welcome": i == 0}, false)


func add_mail(data: Dictionary, notify := true) -> Dictionary:
	var m := {"id": _mail_id, "t": TimeManager.get_abs_minute(), "read": false, "kind": "info",
		"from_name": "", "from_addr": "", "subject": "", "body": "", "reported_by": "",
		"original": {}, "truth": "", "classified": "", "campaign": 0, "purged": false,
		"blocked": false, "replied": false, "welcome": false}
	m.merge(data, true)
	_mail_id += 1
	mails.append(m)
	if notify:
		AudioManager.play("notify", -4.0)
		GameManager.notify("Neue E-Mail: %s" % m["subject"], "mail")
	mail_received.emit(m)
	mails_changed.emit()
	return m


func get_mail(id: int) -> Dictionary:
	for m in mails:
		if int(m["id"]) == id:
			return m
	return {}


func unread_count() -> int:
	var n := 0
	for m in mails:
		if not m["read"]:
			n += 1
	return n


func pending_reports() -> Array:
	var res := []
	for m in mails:
		if m["kind"] == "report" and m["classified"] == "":
			res.append(m)
	return res


func mark_read(id: int) -> void:
	var m := get_mail(id)
	if not m.is_empty() and not m["read"]:
		m["read"] = true
		if m.get("welcome", false):
			GameManager.complete_objective("read_mail")
		mails_changed.emit()


func domain_of(addr: String) -> String:
	var at := addr.find("@")
	return addr.substr(at + 1) if at >= 0 else addr


# --------------------------------------------------------------------------
# Reports & campaigns
# --------------------------------------------------------------------------
func _pick_template(kind: String) -> Dictionary:
	var list: Array = templates[kind]
	if kind == "phishing":
		var choices := []
		for i in list.size():
			if not i in _used_phish:
				choices.append(i)
		if choices.is_empty():
			_used_phish.clear()
			choices = range(list.size())
		var idx: int = choices[randi() % choices.size()]
		_used_phish.append(idx)
		return list[idx]
	return list[randi() % list.size()]


func create_report(reporter_id: String, kind := "", campaign := 0, original := {}) -> Dictionary:
	if kind == "":
		var r := randf()
		kind = "phishing" if r < 0.55 else ("legit" if r < 0.82 else "spam")
	if original.is_empty():
		original = _pick_template(kind)
	var emp := EmployeeManager.get_employee(reporter_id)
	if emp.is_empty():
		return {}
	var dom := domain_of(original["from_addr"])
	if dom in blocked_domains:
		return {}
	return add_mail({
		"kind": "report", "from_name": emp["name"], "from_addr": "%s@nordwind-logistik.de" % emp["username"],
		"subject": "WG: Verdächtige Mail? \"%s\"" % original["subject"],
		"body": "Hallo IT,\nich habe diese Mail bekommen und bin mir nicht sicher, ob sie echt ist. Könnt ihr das bitte prüfen?\n\n%s" % emp["first"],
		"reported_by": reporter_id, "original": original, "truth": kind, "campaign": campaign,
	})


func start_campaign(size: int) -> Dictionary:
	var original := _pick_template("phishing")
	if ProgressionManager.has_upgrade("spam_filter"):
		size = maxi(1, size / 2)
	var staff := EmployeeManager.staff_ids()
	staff.shuffle()
	var recipients := staff.slice(0, mini(size, staff.size()))
	var c := {"id": _campaign_id, "original": original, "recipients": recipients, "neutralized": false,
		"clicked": [], "created": TimeManager.get_abs_minute(), "domain": domain_of(original["from_addr"])}
	_campaign_id += 1
	campaigns.append(c)
	var reporters := recipients.slice(0, mini(2, recipients.size()))
	for r in reporters:
		create_report(r, "phishing", c["id"], original)
	SecurityManager.add_log("MAIL01", "WARN", "%d Mails von %s zugestellt (Spamfilter-Score niedrig)" % [recipients.size(), c["domain"]], {"suspicious": true})
	return c


func get_campaign(id: int) -> Dictionary:
	for c in campaigns:
		if int(c["id"]) == id:
			return c
	return {}


func campaign_neutralized(id: int) -> bool:
	var c := get_campaign(id)
	return c.is_empty() or (c["neutralized"] and c["domain"] in blocked_domains)


func classify(id: int, verdict: String) -> String:
	## verdict: phishing | spam | legit. Returns feedback text.
	var m := get_mail(id)
	if m.is_empty() or m["kind"] != "report":
		return "Diese Mail kann nicht klassifiziert werden."
	if m["classified"] != "":
		return "Bereits klassifiziert."
	m["classified"] = verdict
	var reporter: String = m["reported_by"]
	var correct: bool = verdict == m["truth"]
	if correct:
		AudioManager.play("success")
		var xp := 30 if verdict == "phishing" else 15
		ProgressionManager.add_xp(xp, "Mail korrekt bewertet")
		ProgressionManager.add_money(10)
		EmployeeManager.change_satisfaction(reporter, 6.0, "Schnelle Rückmeldung")
		if verdict == "phishing":
			GameManager.stat("phishing_caught")
	else:
		AudioManager.play("error")
		if m["truth"] == "phishing":
			GameManager.stat("phishing_missed")
			EmployeeManager.change_satisfaction(reporter, -4.0)
			# the reporter trusts the wrong verdict and clicks
			_click(reporter, int(m["campaign"]))
		elif verdict == "phishing":
			EmployeeManager.change_satisfaction(reporter, -6.0, "Wichtige Mail fälschlich blockiert")
	mails_changed.emit()
	if correct:
		return "Richtig! %s" % m["original"].get("clue", "")
	return "Falsch. Korrekt wäre: %s. %s" % [verdict_name(m["truth"]), m["original"].get("clue", "")]


static func verdict_name(v: String) -> String:
	match v:
		"phishing": return "Phishing"
		"spam": return "Spam"
		"legit": return "Legitim"
	return v


func purge(id: int) -> String:
	var m := get_mail(id)
	if m.is_empty() or m["classified"] != "phishing":
		return "Nur als Phishing klassifizierte Mails können entfernt werden."
	if m["purged"]:
		return "Bereits aus allen Postfächern entfernt."
	m["purged"] = true
	var c := get_campaign(int(m["campaign"]))
	if not c.is_empty():
		c["neutralized"] = true
	SecurityManager.add_log("MAIL01", "INFO", "Mail '%s' aus allen Postfächern entfernt" % m["original"]["subject"], {})
	if m["truth"] == "phishing":
		ProgressionManager.add_xp(15, "Phishing-Mail entfernt")
	mails_changed.emit()
	return ""


func block_sender(id: int) -> String:
	var m := get_mail(id)
	if m.is_empty() or m["original"].is_empty():
		return "Kein Absender vorhanden."
	var dom := domain_of(m["original"]["from_addr"])
	if dom == "nordwind-logistik.de":
		return "Die eigene Firmendomain kann nicht blockiert werden!"
	if dom in blocked_domains:
		return "Domain bereits blockiert."
	blocked_domains.append(dom)
	m["blocked"] = true
	SecurityManager.add_log("MAIL01", "INFO", "Absenderdomain %s im Mailfilter blockiert" % dom, {})
	if m["truth"] == "legit":
		GameManager.notify("Ein legitimer Geschäftspartner wurde blockiert - Mails kommen nicht mehr an!", "warning")
		EmployeeManager.change_satisfaction(m["reported_by"], -5.0)
	elif m["truth"] == "phishing":
		ProgressionManager.add_xp(10, "Absender blockiert")
	mails_changed.emit()
	return ""


func unblock_domain(dom: String) -> void:
	blocked_domains.erase(dom)
	mails_changed.emit()


func reply(id: int) -> void:
	var m := get_mail(id)
	if m.is_empty() or m["replied"] or m["reported_by"] == "":
		return
	m["replied"] = true
	EmployeeManager.change_satisfaction(m["reported_by"], 2.0)
	mails_changed.emit()


func _click(emp_id: String, campaign_id: int) -> void:
	var emp := EmployeeManager.get_employee(emp_id)
	if emp.is_empty():
		return
	var c := get_campaign(campaign_id)
	if not c.is_empty():
		if emp_id in c["clicked"]:
			return
		c["clicked"].append(emp_id)
	if randf() < 0.5:
		SecurityManager.compromise_account(emp["username"], campaign_id)
	else:
		SecurityManager.infect_host(emp["desk"], "Phishing-Anhang")


func on_hour() -> void:
	if not TimeManager.is_work_hours():
		return
	# employees forward suspicious mails now and then
	var chance := 0.22 if ProgressionManager.has_upgrade("spam_filter") else 0.3
	if randf() < chance:
		var staff := EmployeeManager.staff_ids()
		var id: String = staff[randi() % staff.size()]
		if EmployeeManager.get_employee(id).get("present", false):
			create_report(id)
	# active campaigns: users may click until the campaign is neutralised
	for c in campaigns:
		if c["neutralized"] or c["domain"] in blocked_domains:
			continue
		if TimeManager.get_abs_minute() - int(c["created"]) < 45:
			continue
		if randf() < 0.22:
			var pool: Array = c["recipients"].filter(func(r): return not r in c["clicked"])
			if pool.is_empty():
				continue
			var victim: String = pool[randi() % pool.size()]
			if "klickt schnell" in EmployeeManager.get_employee(victim).get("traits", []) or randf() < 0.7:
				GameManager.notify("%s hat auf einen Link in einer Phishing-Mail geklickt!" % EmployeeManager.get_employee(victim)["name"], "security")
				_click(victim, int(c["id"]))


func to_dict() -> Dictionary:
	return {"mails": mails, "campaigns": campaigns, "blocked": blocked_domains,
		"ids": [_mail_id, _campaign_id], "used": _used_phish}


func from_dict(d: Dictionary) -> void:
	mails = d.get("mails", [])
	for m in mails:
		m["id"] = int(m["id"])
		m["t"] = int(m["t"])
		m["campaign"] = int(m["campaign"])
	campaigns = d.get("campaigns", [])
	for c in campaigns:
		c["id"] = int(c["id"])
		c["created"] = int(c["created"])
	blocked_domains = d.get("blocked", [])
	var ids: Array = d.get("ids", [1, 1])
	_mail_id = int(ids[0])
	_campaign_id = int(ids[1])
	_used_phish = []
	for u in d.get("used", []):
		_used_phish.append(int(u))
