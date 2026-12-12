# IT SUPPORT: SYSTEM DOWN

Dieses Game ist ein Projekt von HTL-Rennweg-Schülern!

Ein 2D-Top-Down-Pixel-Art-Simulator für IT-Helpdesk und Cybersecurity, gebaut mit **Godot 4.3 / GDScript**.
Du beginnst als Junior Helpdesk bei der (fiktiven) *Nordwind Logistik GmbH* und arbeitest dich bis zum Head of IT hoch:
Tickets bearbeiten, Server am Laufen halten, Netzwerkausfälle beheben, Phishing erkennen und Sicherheitsvorfälle eindämmen.

Alle Sicherheitsmechaniken laufen vollständig in einer Simulation im Spiel. Es gibt keine echten Netzwerkzugriffe und keine externen Abhängigkeiten.

## Starten

1. Godot **4.3** (Standard-Build, kein .NET) installieren.
2. Den Projektordner in Godot importieren (`project.godot`) und mit F5 starten.
   Alternativ über die Kommandozeile: `godot --path .`

Die Auflösung ist 1920×1080 und skaliert (`canvas_items`/`expand`). Die UI-Skalierung lässt sich in den Einstellungen anpassen.

## Steuerung (in den Einstellungen änderbar)

| Taste | Aktion |
|---|---|
| WASD / Pfeiltasten | Laufen |
| Shift | Sprinten |
| E | Interagieren |
| ESC | Pause / Zurück |
| TAB | Aufgabenübersicht |
| I | Inventar |
| J | TicketDesk (mobil) |

## Spielablauf

- **Tickets** kommen über das Self-Service-Portal, per Telefon (dein Schreibtisch klingelt), per E-Mail, über Monitoring-Alarme und als Besucher am Helpdesk.
- Kein Ticket lässt sich mit einem Klick lösen. Der Ablauf ist immer **Diagnose → Ursache → Lösung → Abschluss**:
  - Diagnosen laufen aus der Ferne, **vor Ort** am Gerät oder per **Befragung** des Mitarbeiters.
  - Lösungen erfolgen per Fernwartung, vor Ort mit Ersatzteilen aus dem **Hardwarelager** oder **im System**. Bei Systemlösungen wird das Ergebnis gegen die Simulation geprüft, z. B. ein Konto im Active Directory entsperren oder einen Dienst im Server Manager neu starten.
  - Falsche Lösungen und falsch dokumentierte Ursachen senken die Qualität, damit auch XP, Geld und die Zufriedenheit der Mitarbeiter.
- **Virtuelles Betriebssystem** am eigenen PC: TicketDesk, Mail Client, Active Directory, Knowledge Base, Asset Manager, Terminal, Server Manager, Network Monitor, Backup Manager und Security Center. Es gibt Fenster-Manager, Taskleiste, Startmenü, Tray-Status und Benachrichtigungen.
- **Karriere:** Junior Helpdesk → IT Support Specialist → System Administrator → Security Analyst → Senior Security Engineer → Head of IT. Mit jeder Stufe werden Räume (Serverraum, Netzwerkraum, Backup-Raum, SOC) und Programme freigeschaltet und das Gehalt steigt.
- **Ereignisse:** Internetausfall, Switch-Ausfall, Server-Crash, Stromausfall, Klimaausfall, Phishing-Kampagnen, Malware, Ransomware, Brute-Force, Datenabfluss, Backup-Fehler, neue Mitarbeiter, gefundene USB-Sticks und mehr. Jedes Ereignis wirkt sich tatsächlich auf die Simulation aus.
- **Tageszyklus:** Arbeitszeit 8–17 Uhr mit SLA-Uhr. Den Feierabend beendest du am Ausgang, um 20 Uhr erzwingt das Spiel das Tagesende. Danach folgt der Tagesbericht mit Note, Gehalt und Bonus.
- **Speichern:** drei manuelle Slots plus ein Autosave jeden Morgen.
- **Sandbox-Modus:** Alle Räume, Programme und Upgrades sind freigeschaltet.

## Architektur

```
project.godot            Autoloads, Anzeige, Rendering
assets/                  generierte Pixel-Art, Audio, Fonts (OFL)
data/                    JSON-Daten: Layout, Tickets (45 Vorlagen), Mitarbeiter, Mails, Events, KB
resources/               .tres-Ressourcen: Items, Server, Karrierestufen, Upgrades
scenes/main/             main_menu.tscn, game.tscn
scripts/
  systems/               Autoload-Manager (Simulation, ohne UI)
  data/                  Resource-Klassen, DataLoader, KB
  tickets/               Ticket-Klasse, TicketWorld (Setup / Checks / Effekte)
  world/                 World (baut die Map aus dem Layout), Tileset, A*-Grid, Sprite-Frames
  interactables/         WorldObject-Basisklasse + alle interaktiven Objekte
  player/, npc/          Spieler, Mitarbeiter-NPCs (Tagesablauf, Pathfinding)
  ui/                    Theme, UI-Factory, HUD, Modal-System, Panels
  computers/             virtuelles OS (Desktop, Fenster, Apps)
tools/                   Python-Generatoren für Assets / Daten, Skript-Compile-Check
tests/                   automatisierter Smoketest, Screenshot-Tool
```

### Prinzipien

- **Simulation und UI sind getrennt.** Die Manager in `scripts/systems/` halten den gesamten Zustand und melden Änderungen über Signale. UI und Weltobjekte lesen nur und rufen Aktionen auf. Aktionen geben `""` bei Erfolg zurück, sonst eine Fehlermeldung.
- **Einheitliche Manager-Schnittstelle:** `reset_state()`, `to_dict()` / `from_dict()`, optional `on_minute()`, `on_hour()`, `on_day_start(day)` und `on_day_end(day)`. Den Takt gibt zentral der `GameManager` vor, damit die Reihenfolge deterministisch ist.
- **Datengetrieben:** Ticketvorlagen, Events, Mails, Mitarbeiter, Layout und KB liegen als JSON in `data/`, Items, Server, Karrierestufen und Upgrades als Resources.

### Erweitern

- **Neues Ticket:** Eintrag in `tools/build_tickets.py` anlegen (oder direkt in `data/tickets/ticket_templates.json`). Felder sind `diagnostics`, `causes` und `solutions`. Für Systemlösungen gibt es einen `check`-Typ aus `TicketWorld.eval_check`, für Welteffekte ein `setup`.
- **Neues interaktives Objekt:** von `WorldObject` ableiten, `is_interactive`, `get_prompt` und `interact` überschreiben, dann in `OfficeObjects.TYPES` registrieren und im Layout platzieren (`tools/build_world.py`).
- **Neue OS-App:** von `OSApp` ableiten (`build()` / `refresh()`) und in `AppRegistry.APPS` eintragen. Optional in einer Karrierestufe freischalten (`resources/career/*.tres`).
- **Neues Event:** Eintrag in `data/events/events.json`. Die Effekttypen werden in `EventManager._apply` umgesetzt.

### Asset- und Daten-Pipeline

Pixel-Art, Sounds und Musik werden prozedural erzeugt, damit es keine externen Assets mit Lizenzfragen gibt. Benötigt werden Python 3 mit Pillow und NumPy:

```bash
python3 tools/generate_assets.py
python3 tools/build_world.py
python3 tools/build_resources.py
python3 tools/build_tickets.py
python3 tools/build_kb.py
```

Die Schriftarten Pixelify Sans und VT323 stehen unter der SIL Open Font License (siehe `assets/fonts/`).

## Tests

```bash
# alle Skripte kompilieren
godot --headless --path . res://tools/check_scripts.tscn
# Laufzeit-Smoketest: Welt, alle Apps/Panels, Ticket-Workflows, alle Events, Speichern/Laden, Tageswechsel
godot --headless --path . res://tests/smoke_test.tscn
# Screenshots wichtiger Ansichten (benötigt ein Display bzw. xvfb-run), Ausgabe nach user://shots
godot --path . res://tests/screenshot_test.tscn
```

Der Exit-Code ist 0, wenn alle Checks bestehen.

## Credits

- Lukas
- Antonio Jakovljevic
