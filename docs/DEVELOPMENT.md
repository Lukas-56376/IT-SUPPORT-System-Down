# Entwickler-Dokumentation – IT SUPPORT: SYSTEM DOWN

Technische Infos zu Aufbau, Erweiterung und Tests. Die Spielbeschreibung steht in der [README](../README.md).

## Voraussetzungen

- Godot **4.3** (Standard-Build, kein .NET), Renderer: GL Compatibility
- Optional für die Generatoren: Python 3 mit Pillow und NumPy

Starten aus der Kommandozeile: `godot --path .`

## Projektstruktur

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

## Prinzipien

- **Simulation und UI sind getrennt.** Die Manager in `scripts/systems/` halten den gesamten Zustand und melden Änderungen über Signale. UI und Weltobjekte lesen nur und rufen Aktionen auf. Aktionen geben `""` bei Erfolg zurück, sonst eine Fehlermeldung.
- **Einheitliche Manager-Schnittstelle:** `reset_state()`, `to_dict()` / `from_dict()`, optional `on_minute()`, `on_hour()`, `on_day_start(day)` und `on_day_end(day)`. Den Takt gibt zentral der `GameManager` vor, damit die Reihenfolge deterministisch ist.
- **Datengetrieben:** Ticketvorlagen, Events, Mails, Mitarbeiter, Layout und KB liegen als JSON in `data/`, Items, Server, Karrierestufen und Upgrades als Resources.

## Erweitern

- **Neues Ticket:** Eintrag in `tools/build_tickets.py` anlegen (oder direkt in `data/tickets/ticket_templates.json`). Felder sind `diagnostics`, `causes` und `solutions`. Für Systemlösungen gibt es einen `check`-Typ aus `TicketWorld.eval_check`, für Welteffekte ein `setup`.
- **Neues interaktives Objekt:** von `WorldObject` ableiten, `is_interactive`, `get_prompt` und `interact` überschreiben, dann in `OfficeObjects.TYPES` registrieren und im Layout platzieren (`tools/build_world.py`).
- **Neue OS-App:** von `OSApp` ableiten (`build()` / `refresh()`) und in `AppRegistry.APPS` eintragen. Optional in einer Karrierestufe freischalten (`resources/career/*.tres`).
- **Neues Event:** Eintrag in `data/events/events.json`. Die Effekttypen werden in `EventManager._apply` umgesetzt.

## Asset- und Daten-Pipeline

Pixel-Art, Sounds und Musik werden prozedural erzeugt, damit es keine externen Assets mit Lizenzfragen gibt:

```bash
python3 tools/generate_assets.py
python3 tools/build_world.py
python3 tools/build_resources.py
python3 tools/build_tickets.py
python3 tools/build_kb.py
```

UI-Schrift ist Comic Sans MS, wenn sie auf dem System installiert ist (`OS.get_system_font_path`), sonst die mitgelieferte Comic Neue. Das Terminal nutzt eine System-Monospace-Schrift (z. B. Consolas). Comic Neue und VT323 (Wanddisplay) stehen unter der SIL Open Font License (siehe `assets/fonts/`).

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
