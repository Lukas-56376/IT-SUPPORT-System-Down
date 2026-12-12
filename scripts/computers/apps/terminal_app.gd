extends OSApp
## Terminal with simulated network & admin commands.

var output: RichTextLabel
var input: LineEdit
var history: Array = []
var hist_idx := 0


func build() -> void:
	var p := UI.panel(Color("07090d"), UITheme.BORDER, 10)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	output = RichTextLabel.new()
	output.bbcode_enabled = true
	output.scroll_following = true
	output.selection_enabled = true
	output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	output.add_theme_font_override("normal_font", UITheme.font_mono)
	output.add_theme_font_size_override("normal_font_size", 22)
	output.add_theme_color_override("default_color", Color("b8f5c8"))
	p.add_child(output)
	add_child(p)
	var hb := UI.hbox()
	hb.add_child(UI.label("admin.it@PC-IT-01>", 20, UITheme.OK, true))
	input = UI.line_edit("Befehl eingeben (help)")
	input.add_theme_font_override("font", UITheme.font_mono)
	input.add_theme_font_size_override("font_size", 22)
	input.text_submitted.connect(_submit)
	input.gui_input.connect(_on_input_key)
	hb.add_child(input)
	add_child(hb)
	_print("NordOS Terminal 2.4 - 'help' zeigt alle Befehle.")
	input.call_deferred("grab_focus")


func _on_input_key(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not history.is_empty():
		if e.keycode == KEY_UP:
			hist_idx = maxi(0, hist_idx - 1)
			input.text = history[hist_idx]
			input.caret_column = input.text.length()
			input.accept_event()
		elif e.keycode == KEY_DOWN:
			hist_idx = mini(history.size(), hist_idx + 1)
			input.text = history[hist_idx] if hist_idx < history.size() else ""
			input.caret_column = input.text.length()
			input.accept_event()


func _print(t: String) -> void:
	output.append_text(t + "\n")


func _err(t: String) -> void:
	_print("[color=#ff6a6a]%s[/color]" % t)


func _submit(text: String) -> void:
	input.text = ""
	var line := text.strip_edges()
	_print("[color=#3ecf7a]>[/color] " + line)
	if line == "":
		return
	history.append(line)
	hist_idx = history.size()
	AudioManager.play("keyboard", -12.0)
	var parts := line.split(" ", false)
	var cmd := parts[0].to_lower()
	var args := parts.slice(1)
	match cmd:
		"help", "?": _help()
		"clear", "cls": output.clear()
		"ping": _ping(args)
		"ipconfig", "ifconfig": _ipconfig()
		"nslookup": _nslookup(args)
		"tracert", "traceroute": _tracert(args)
		"net": _net(args)
		"whoami": _print("nordwind\\admin.it  (Level %d - %s)" % [ProgressionManager.level, ProgressionManager.get_title()])
		"arp": _arp()
		"netstat": _netstat()
		"systemctl": _systemctl(args)
		"df": _df(args)
		"top": _top(args)
		"hostname": _print("PC-IT-01")
		"date", "time": _print("%s, Tag %d, %s" % [TimeManager.get_weekday_name(), TimeManager.day, TimeManager.get_time_string()])
		"exit":
			if os:
				for w in os.windows:
					if is_instance_valid(w) and w.app == self:
						w.close()
		_: _err("'%s' ist kein bekannter Befehl. 'help' zeigt alle Befehle." % cmd)


func _help() -> void:
	_print("""Befehle:
  ping <host>                    Erreichbarkeit testen (Server, PCs, Drucker, 8.8.8.8)
  ipconfig                       Netzwerkkonfiguration dieses PCs
  nslookup <name>                DNS-Auflösung
  tracert <host>                 Netzwerkpfad anzeigen
  net user <name>                AD-Konto anzeigen
  net user <name> /unlock        Konto entsperren
  net user <name> /reset         Passwort zurücksetzen
  arp / netstat / whoami / hostname / date / clear / exit
Ab Level 2 (System Administrator):
  systemctl status <server>      Dienste eines Servers
  systemctl restart <server> <dienst>
  df <server>                    Speicherbelegung
  top <server>                   Prozesse""")


func _ping(args: Array) -> void:
	if args.is_empty():
		_err("Verwendung: ping <host>")
		return
	var r := NetworkManager.ping(args[0])
	if r["ok"]:
		_print("Ping wird ausgeführt für %s [%s] mit 32 Bytes Daten:" % [args[0], r["ip"]])
		for i in 4:
			_print("Antwort von %s: Bytes=32 Zeit=%dms TTL=%d" % [r["ip"], int(r["ms"]) + randi_range(0, 2), 64 if not str(r["ip"]).begins_with("142") else 117])
		_print("Pakete: Gesendet = 4, Empfangen = 4, Verloren = 0 (0% Verlust)")
	else:
		_print("Ping wird ausgeführt für %s:" % args[0])
		_err(r["reason"])
		if not r["reason"].begins_with("Ping-Anforderung"):
			_print("Pakete: Gesendet = 4, Empfangen = 0, Verloren = 4 (100% Verlust)")


func _ipconfig() -> void:
	var a := AssetManager.get_asset("PC-IT-01")
	_print("Ethernet-Adapter LAN:\n   IPv4-Adresse . . . : %s\n   Subnetzmaske . . . : 255.255.255.0\n   Standardgateway  . : 10.0.30.1\n   DNS-Server . . . . : 10.0.10.10 (DC01)\n   DHCP-Server  . . . : 10.0.10.10 (Lease %d h)" % [a.get("ip", "10.0.30.21"), int(NetworkManager.dhcp["lease_hours"])])


func _nslookup(args: Array) -> void:
	if args.is_empty():
		_err("Verwendung: nslookup <name>")
		return
	_print("Server:  dc01.nordwind.local\nAddress: 10.0.10.10")
	if not NetworkManager.dns_ok():
		_err("*** Zeitüberschreitung bei Anforderung an dc01.nordwind.local - DNS-Server antwortet nicht")
		return
	var n: String = args[0].to_upper().split(".")[0]
	if ServerManager.defs.has(n):
		_print("Name:    %s.nordwind.local\nAddress: %s" % [n.to_lower(), ServerManager.defs[n].ip])
	elif not AssetManager.get_asset(n).is_empty():
		_print("Name:    %s.nordwind.local\nAddress: %s" % [n.to_lower(), AssetManager.get_asset(n)["ip"]])
	elif "." in args[0]:
		if NetworkManager.internet_ok():
			_print("Nicht autorisierende Antwort:\nName:    %s\nAddress: 93.184.%d.%d" % [args[0], randi_range(1, 250), randi_range(1, 250)])
		else:
			_err("*** dc01 kann %s nicht auflösen: Server failed (keine Weiterleitung ins Internet)" % args[0])
	else:
		_err("*** %s wurde nicht gefunden: Non-existent domain" % args[0])


func _tracert(args: Array) -> void:
	if args.is_empty():
		_err("Verwendung: tracert <host>")
		return
	var hops := ["SW-MITTE", "SW-CORE"]
	var t: String = args[0].to_upper()
	if t in ["8.8.8.8", "GOOGLE.DE", "1.1.1.1"]:
		hops += ["FW01", "RT01", "INTERNET"]
	elif ServerManager.defs.has(t):
		hops += ["SRV-FARM"]
	var i := 1
	for h in hops:
		var d := NetworkManager.get_device(h)
		if d["status"] in ["down", "rebooting"] or (h == "INTERNET" and NetworkManager.isp_outage):
			_print("  %d     *        *        *     Zeitüberschreitung (%s)" % [i, h])
			_err("Ablaufverfolgung abgebrochen.")
			return
		_print("  %d    %d ms    %d ms    %d ms  %s [%s]" % [i, randi_range(1, 3), randi_range(1, 3), randi_range(1, 4), d["name"], d["ip"]])
		i += 1
	var r := NetworkManager.ping(args[0])
	if r["ok"]:
		_print("  %d    %d ms  %s\nAblaufverfolgung beendet." % [i, int(r["ms"]), r["ip"]])
	else:
		_err("  %d  %s" % [i, r["reason"]])


func _net(args: Array) -> void:
	if args.size() < 2 or args[0].to_lower() != "user":
		_err("Verwendung: net user <name> [/unlock | /reset]")
		return
	var un: String = args[1].to_lower()
	var u := DirectoryManager.get_user(un)
	if u.is_empty():
		_err("Der Benutzername konnte nicht gefunden werden.")
		return
	if args.size() >= 3:
		match args[2].to_lower():
			"/unlock":
				var e := DirectoryManager.unlock(un)
				_print("Der Befehl wurde erfolgreich ausgeführt." if e == "" else "[color=#ff6a6a]%s[/color]" % e)
				return
			"/reset":
				var e2 := DirectoryManager.reset_password(un)
				_print("Kennwort zurückgesetzt - Änderung bei nächster Anmeldung erforderlich." if e2 == "" else "[color=#ff6a6a]%s[/color]" % e2)
				return
	_print("Benutzername              %s\nVollständiger Name        %s\nKonto aktiv               %s\nKonto gesperrt            %s\nKennwort abgelaufen       %s\nMFA                       %s\nGruppenmitgliedschaften   %s" % [
		un, u["display_name"], "Ja" if u["enabled"] else "Nein", "Ja" if u["locked"] else "Nein",
		"Ja" if u["password_expired"] else "Nein", "Ja" if u["mfa"] else "Nein", ", ".join(u["groups"])])


func _arp() -> void:
	_print("Schnittstelle: 10.0.30.21\n  Internetadresse    Physische Adresse")
	for id in ["RT01", "FW01", "SW-CORE", "SW-MITTE"]:
		var d := NetworkManager.get_device(id)
		if d["status"] == "up":
			_print("  %-18s 00-1b-%02x-%02x-%02x-%02x" % [d["ip"], d["ip"].hash() % 255, d["ip"].length() * 7 % 255, 42, 17])


func _netstat() -> void:
	_print("Aktive Verbindungen\n  Proto  Lokale Adresse        Remoteadresse          Status")
	var n := 0
	for c in SecurityManager.connections:
		if n >= 8:
			break
		_print("  TCP    %-21s %-22s %s" % [str(c["src"]) + ":" + str(randi_range(49152, 65000)), "%s:%s" % [c["dst"], str(c["port"])], "HERGESTELLT"])
		n += 1
	if n == 0:
		_print("  TCP    10.0.30.21:50311      10.0.10.10:445         HERGESTELLT")


func _need_admin() -> bool:
	if ProgressionManager.level < 2 and GameManager.mode != "sandbox":
		_err("Zugriff verweigert: Serveradministration erst ab Level 2 (System Administrator).")
		return false
	return true


func _server_arg(args: Array, idx := 0) -> String:
	if args.size() <= idx:
		_err("Servername fehlt.")
		return ""
	var s: String = args[idx].to_upper()
	if not ServerManager.servers.has(s):
		_err("Unbekannter Server: %s" % s)
		return ""
	return s


func _systemctl(args: Array) -> void:
	if not _need_admin():
		return
	if args.is_empty():
		_err("Verwendung: systemctl status <server> | systemctl restart <server> <dienst>")
		return
	match args[0].to_lower():
		"status":
			var s := _server_arg(args, 1)
			if s == "":
				return
			var srv := ServerManager.get_server(s)
			_print("● %s - %s (%s)" % [s, ServerManager.defs[s].role, srv["power"]])
			for svc in srv["services"]:
				var st: String = srv["services"][svc]
				_print("   %s %-22s %s" % ["[color=#3ecf7a]●[/color]" if st == "running" else "[color=#ff6a6a]●[/color]", svc, st])
		"restart", "start", "stop":
			var s2 := _server_arg(args, 1)
			if s2 == "":
				return
			if args.size() < 3:
				_err("Dienstname fehlt.")
				return
			var svc_name := " ".join(args.slice(2))
			var match_name := ""
			for svc in ServerManager.get_server(s2)["services"]:
				if svc.to_lower() == svc_name.to_lower():
					match_name = svc
			if match_name == "":
				_err("Dienst '%s' nicht gefunden." % svc_name)
				return
			var e := ServerManager.set_service(s2, match_name, args[0].to_lower())
			_print("OK" if e == "" else "[color=#ff6a6a]%s[/color]" % e)
		_:
			_err("Unbekannter Unterbefehl.")


func _df(args: Array) -> void:
	if not _need_admin():
		return
	var s := _server_arg(args)
	if s == "":
		return
	var srv := ServerManager.get_server(s)
	_print("Dateisystem   Größe   Belegt   Frei   Verw%%\n/data         %4dG   %4dG   %4dG   %d%%" % [int(srv["disk_gb"]), int(srv["disk_used"]), int(srv["disk_gb"] - srv["disk_used"]), int(ServerManager.disk_pct(s))])


func _top(args: Array) -> void:
	if not _need_admin():
		return
	var s := _server_arg(args)
	if s == "":
		return
	var srv := ServerManager.get_server(s)
	_print("%s - CPU %d%%  RAM %d%%  Temp %.1f°C\n  PID    NAME                    CPU%%   RAM%%" % [s, int(srv["cpu"]), int(srv["ram"]), srv["temp"]])
	var procs: Array = srv["processes"].duplicate()
	procs.sort_custom(func(a, b): return a["cpu"] > b["cpu"])
	for p in procs:
		_print("  %-6d %-22s %5.1f  %5.1f" % [int(p["pid"]), p["name"], p["cpu"], p["ram"]])
