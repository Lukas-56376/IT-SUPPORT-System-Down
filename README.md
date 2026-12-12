# IT SUPPORT: SYSTEM DOWN

Dieses Game ist ein Projekt von HTL-Rennweg-Schülern!

**IT SUPPORT: SYSTEM DOWN** ist ein 2D-Top-Down-Pixel-Art-Simulator rund um IT-Helpdesk und Cybersecurity.
Du fängst als Junior Helpdesk bei der fiktiven *Nordwind Logistik GmbH* an. Drucker streiken, Passwörter sind vergessen, Server stürzen ab und irgendwer hat schon wieder auf den Phishing-Link geklickt. Dein Job: den Laden am Laufen halten und dich bis zum **Head of IT** hocharbeiten.

Alle Sicherheitsmechaniken sind eine reine Simulation innerhalb des Spiels. Es gibt keine echten Angriffe und keine echten Netzwerkzugriffe.

---

## Das Spiel

### Das Büro
Du bewegst dich frei durch ein komplettes Bürogebäude mit über 20 Räumen: Empfang, Geschäftsführung, Buchhaltung, Personalabteilung, Marketing, Vertrieb, Entwicklung, Meetingraum, Pausenraum, Lager, deine IT-Abteilung, das Hardwarelager und mehr.
Mit steigendem Rang bekommst du Zugang zu **Serverraum**, **Netzwerkraum**, **Backup-Raum** und dem **Security Operations Center (SOC)**.

Fast alles im Büro ist interaktiv: Arbeitsplätze, Drucker, Server-Racks, Switches, WLAN-Access-Points, Klimaanlage, USV, Bandlaufwerk, Lagerregale, Kaffeemaschine, Wasserspender, Snackautomat, Schwarzes Brett, Ticket-Dashboard, SOC-Videowand und Türen.

### Die Kollegen
Rund 20 Mitarbeiter mit Namen, Abteilung und eigenem Tagesablauf. Sie kommen morgens ins Büro, arbeiten am Platz, machen Pause und gehen am Abend nach Hause. Wenn ihr PC streikt, kommen sie auch mal persönlich zum Helpdesk. Du kannst sie ansprechen, zu ihrem Problem befragen und ihre Zufriedenheit mit der IT steigt oder sinkt, je nachdem wie gut du arbeitest.

### Tickets – kein Problem löst sich mit einem Klick
Probleme erreichen dich über das Self-Service-Portal, per Telefon, per E-Mail, über Monitoring-Alarme oder direkt am Helpdesk. Es gibt **45 verschiedene Ticket-Arten**, von „Maus geht nicht“ über volle Festplatten und gesperrte Konten bis zu Malware-Befall und Ransomware.

Jedes Ticket durchläuft echte Arbeitsschritte:

1. **Diagnose** aus der Ferne, **vor Ort** am Gerät oder durch **Befragung** des Mitarbeiters
2. **Ursache** bestimmen und dokumentieren
3. **Lösung** durchführen: per Fernwartung, vor Ort mit Ersatzteilen aus dem Lager oder direkt im System (z. B. Konto im Active Directory entsperren, Dienst neu starten, Port am Switch aktivieren)
4. **Abschluss** mit Bewertung

Falsche Lösungen oder falsch dokumentierte Ursachen kosten Qualität, XP, Geld und das Vertrauen der Kollegen. Jedes Ticket hat eine **SLA-Frist** und läuft sie ab, wird es teuer.

### Dein Computer – ein eigenes Betriebssystem
An deinem Arbeitsplatz startest du ein virtuelles Betriebssystem mit Fenstern, Taskleiste, Startmenü und Benachrichtigungen. Darauf laufen 10 Programme:

| Programm | Wofür |
|---|---|
| **TicketDesk** | Tickets annehmen, diagnostizieren, lösen, dokumentieren |
| **Mail Client** | Mails von Kollegen und Chef – und Phishing, das du erkennen und melden musst |
| **Active Directory** | Benutzer entsperren, Passwörter zurücksetzen, Gruppen und Konten verwalten |
| **Knowledge Base** | Über 30 Artikel mit Lösungswegen zu typischen Problemen |
| **Asset Manager** | Hardware-Inventar, Bestellungen und Upgrades kaufen |
| **Terminal** | `ping`, `ipconfig`, `tracert`, `nslookup`, `netstat`, `systemctl` und mehr im simulierten Netz |
| **Server Manager** | Server und Dienste überwachen, neu starten, Ressourcen im Blick behalten |
| **Network Monitor** | Netzwerktopologie, Switches, Ports und Verbindungen |
| **Backup Manager** | Backups planen, prüfen und im Notfall wiederherstellen |
| **Security Center** | Logs analysieren, Alarme untersuchen, Geräte isolieren, Vorfälle eindämmen |

Welche Programme du nutzen darfst, hängt von deinem Rang ab.

### Ereignisse
Der Arbeitsalltag bleibt nie ruhig. Über 20 verschiedene Ereignisse können jederzeit eintreten, zum Beispiel:
Internetausfall, Switch-Ausfall, Server-Crash, Stromausfall, Ausfall der Klimaanlage, Phishing-Kampagnen, Malware-Ausbruch, **Ransomware**, Brute-Force-Angriffe, Datenabfluss, fehlgeschlagene Backups, neue Mitarbeiter, die eingerichtet werden müssen, oder ein verdächtiger USB-Stick auf dem Flur.
Ereignisse wirken sich wirklich auf das Spiel aus: Fällt die Klimaanlage aus, überhitzen die Server; fällt der Switch aus, ist eine ganze Abteilung offline und das Telefon hört nicht mehr auf zu klingeln.

### Karriere
| Rang | Neu freigeschaltet |
|---|---|
| Junior Helpdesk | TicketDesk, Mail, Knowledge Base, Active Directory, Asset Manager, Terminal |
| IT Support Specialist | Server Manager, Network Monitor, Zutritt zu Serverraum und Netzwerkraum |
| System Administrator | Backup Manager, Zutritt zum Backup-Raum |
| Security Analyst | Security Center, Zutritt zum SOC |
| Senior Security Engineer | Fortgeschrittene Sicherheits-Upgrades (EDR, SIEM) |
| Head of IT | Zusätzliches Personal einstellen |

Für gelöste Tickets bekommst du XP und Geld. Mit jedem Aufstieg steigt das Gehalt.

### Upgrades
Mit deinem Geld kaufst du Upgrades, die dir den Alltag erleichtern, zum Beispiel:
Zweiter Monitor, E-Scooter für die Flure, Remote-Support-Suite, Self-Service-Passwortportal, Spamfilter Pro, Monitoring Pro, SIEM-Korrelation, EDR Endpoint Protection, USV-Erweiterung, redundante Klimaanlage, Backup-Speichererweiterung, Ersatzteil-Abo oder ein eigener Junior-Admin.

### Der Arbeitstag
- Arbeitszeit ist von **8 bis 17 Uhr**. Feierabend machst du am Ausgang; spätestens um 20 Uhr ist Schluss.
- Am Ende jedes Tages gibt es einen **Tagesbericht** mit Note, gelösten Tickets, Gehalt und Bonus.
- Kaffee macht dich kurzzeitig schneller. Ersatzteile holst du aus dem Hardwarelager und trägst sie im Inventar zum Einsatzort.

### Spielmodi
- **Karriere:** Vom Junior Helpdesk zum Head of IT.
- **Sandbox:** Alle Räume, Programme und Upgrades sind von Anfang an freigeschaltet.

### Speichern
Drei Speicherplätze plus ein automatischer Spielstand jeden Morgen.

---

## Steuerung

Alle Tasten lassen sich in den Einstellungen ändern.

| Taste | Aktion |
|---|---|
| WASD / Pfeiltasten | Laufen |
| Shift | Sprinten |
| E | Interagieren |
| ESC | Pause / Zurück |
| TAB | Aufgabenübersicht |
| I | Inventar |
| J | TicketDesk (mobil) |

In den Einstellungen findest du außerdem Lautstärke für Musik und Effekte, Vollbild, UI-Skalierung und die Spielgeschwindigkeit.

---

## Spielen

1. **Godot 4.3** (Standard-Version, nicht .NET) von godotengine.org herunterladen.
2. Godot starten, auf **Importieren** klicken und die Datei `project.godot` im Hauptordner dieses Repositorys auswählen.
3. **Importieren & Bearbeiten**, danach mit **F5** starten.

Infos zu Aufbau, Erweiterung und Tests stehen in der [Entwickler-Dokumentation](docs/DEVELOPMENT.md).

---

## Credits

- Lukas
- Antonio Jakovljevic

Pixel-Art, Sounds und Musik wurden für das Spiel selbst erzeugt. Schrift: Comic Sans MS, falls installiert, sonst Comic Neue; VT323 für die Pixel-Anzeigen (beide SIL Open Font License).
