extends RefCounted
## Help text shown in pause menu and main menu.

static func text() -> String:
	var k := func(a): return SettingsManager.key_name(a)
	return """[b]Steuerung[/b]
%s/%s/%s/%s bzw. Pfeiltasten - laufen · %s - sprinten · %s - interagieren
%s - Aufgaben · %s - Inventar · %s - Tickets (mobil) · %s - Pause/Zurück

[b]Dein Job[/b]
Tickets kommen über das Portal, per Telefon (dein Schreibtisch), per Mail und persönlich am Helpdesk. Jedes Ticket folgt dem Ablauf:
[b]1. Diagnose[/b] - Hinweise sammeln (aus der Ferne, vor Ort am Gerät oder durch Befragung).
[b]2. Ursache[/b] - die richtige Ursache dokumentieren.
[b]3. Lösung[/b] - fernwarten, vor Ort reparieren (Ersatzteile aus dem Hardwarelager) oder im passenden Programm (Active Directory, Server Manager …) umsetzen.
[b]4. Abschluss[/b] - Ticket lösen. Falsche Lösungen und falsche Ursachen kosten Qualität.

Achte auf SLAs, Serverzustand, Backups und Sicherheit. Mit Erfahrung steigst du auf und schaltest neue Räume und Programme frei.""" % [k.call("move_up"), k.call("move_left"), k.call("move_down"), k.call("move_right"), k.call("sprint"), k.call("interact"), k.call("tasks"), k.call("inventory"), k.call("tickets"), k.call("pause")]
