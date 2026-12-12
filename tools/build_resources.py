#!/usr/bin/env python3
"""Writes the .tres resource files (items, servers, career levels, upgrades)."""
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def q(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return str(v)
    if isinstance(v, list):
        return "PackedStringArray(" + ", ".join('"%s"' % s for s in v) + ")"
    return '"' + str(v).replace('"', '\\"') + '"'


def write(path, script, cls, props, icon=None):
    full = os.path.join(ROOT, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    steps = 3 if icon else 2
    lines = [f'[gd_resource type="Resource" script_class="{cls}" load_steps={steps} format=3]', "",
             f'[ext_resource type="Script" path="{script}" id="1_s"]']
    if icon:
        lines.append(f'[ext_resource type="Texture2D" path="{icon}" id="2_i"]')
    lines += ["", "[resource]", 'script = ExtResource("1_s")']
    for k, v in props.items():
        lines.append(f"{k} = {q(v)}")
    if icon:
        lines.append('icon = ExtResource("2_i")')
    with open(full, "w") as f:
        f.write("\n".join(lines) + "\n")


ITEMS = [
    ("cable", "Netzwerkkabel (Cat6)", "Patchkabel zum Austausch defekter Netzwerkverbindungen.", "hardware", 8, ""),
    ("usb_stick", "USB-Stick (verschlüsselt)", "Firmeneigener, verschlüsselter USB-Stick.", "hardware", 15, ""),
    ("keyboard", "Tastatur", "Standard-USB-Tastatur (DE-Layout).", "hardware", 25, "ewaste"),
    ("mouse", "Maus", "Optische USB-Maus.", "hardware", 15, "ewaste"),
    ("monitor", "Monitor 24 Zoll", "24-Zoll Full-HD Monitor.", "hardware", 160, "ewaste"),
    ("nic", "Netzwerkkarte", "PCIe Gigabit-Netzwerkkarte.", "hardware", 35, "ewaste"),
    ("hdd", "Festplatte 2 TB", "HDD für Server-RAID oder Arbeitsplätze.", "hardware", 70, "shredder"),
    ("ssd", "SSD 1 TB", "Schnelle SSD für Arbeitsplatz-PCs.", "hardware", 90, "shredder"),
    ("ram", "RAM-Modul 16 GB", "DDR4 Arbeitsspeicher.", "hardware", 55, "ewaste"),
    ("laptop", "Laptop (Ersatzgerät)", "Vorkonfiguriertes Ersatz-Notebook.", "hardware", 900, "shredder"),
    ("printer", "Ersatzdrucker", "Abteilungsdrucker als Ersatzgerät.", "hardware", 400, "ewaste"),
    ("net_adapter", "USB-Netzwerkadapter", "USB-C auf RJ45 Adapter.", "hardware", 20, "ewaste"),
    ("toner", "Tonerkartusche", "Universeller Toner für die Abteilungsdrucker.", "consumable", 45, ""),
    ("psu", "Netzteil", "Netzteil für PCs und Server.", "hardware", 60, "ewaste"),
    ("fan", "Lüfter", "Ersatzlüfter für Server und PCs.", "hardware", 20, "ewaste"),
    ("sfp_module", "SFP-Modul", "Glasfaser-Transceiver für Switches.", "hardware", 80, "ewaste"),
    ("defect_hdd", "Defekte Festplatte", "Enthält möglicherweise sensible Daten - muss im Aktenvernichter/Shredder vernichtet werden!", "waste", 0, "shredder"),
    ("defect_parts", "Defekte Hardware", "Ausgebaute defekte Teile. Im Elektroschrott entsorgen.", "waste", 0, "ewaste"),
    ("unknown_usb", "Unbekannter USB-Stick", "Ein gefundener USB-Stick unbekannter Herkunft. Niemals an einen Firmen-PC anschließen! Im Security Center/SOC zur Analyse abgeben oder sicher entsorgen.", "security", 0, "security"),
    ("coffee", "Kaffee", "Frisch gebrüht. Macht dich 60 Minuten lang schneller.", "consumable", 0, ""),
]
for i in ITEMS:
    iid, name, desc, cat, price, disp = i
    write(f"resources/items/{iid}.tres", "res://scripts/data/item_data.gd", "ItemData",
          {"id": iid, "display_name": name, "description": desc, "category": cat, "price": price,
           "stack_max": 1 if iid in ("laptop", "printer") else 10, "disposal": disp},
          icon=f"res://assets/icons/item_{iid}.png")

SERVERS = [
    ("DC01", "Domain Controller", "Active Directory, DNS, DHCP", "Zentrale Benutzeranmeldung, Namensauflösung und IP-Vergabe.",
     "10.0.10.10", "Windows Server 2022", 8, 32, 400, 18, 45, 120, ["AD DS", "DNS", "DHCP", "Kerberos"], [], 3),
    ("FS01", "File Server", "Dateiablage", "Netzlaufwerke und Abteilungsfreigaben.", "10.0.10.20", "Windows Server 2022", 8, 32, 2000, 15, 35, 1450,
     ["SMB", "DFS", "Schattenkopien"], ["DC01"], 3),
    ("DB01", "Database Server", "SQL-Datenbanken", "Datenbanken für ERP und Intranet.", "10.0.10.30", "Windows Server 2022", 16, 128, 1500, 30, 60, 700,
     ["SQL Server", "SQL Agent"], [], 3),
    ("MAIL01", "Mail Server", "E-Mail", "Interne und externe E-Mail-Zustellung.", "10.0.10.40", "Linux (Debian 12)", 8, 32, 1000, 20, 40, 520,
     ["SMTP", "IMAP", "Spamfilter"], ["DC01"], 3),
    ("WEB01", "Web Server", "Intranet & Kundenportal", "Intranet und externes Kundenportal.", "10.0.10.50", "Linux (Ubuntu 24.04)", 4, 16, 250, 12, 30, 80,
     ["nginx", "PHP-FPM", "TLS-Zertifikat"], ["DB01"], 2),
    ("APP01", "Application Server", "ERP-System", "ERP für Buchhaltung, Vertrieb und Lager.", "10.0.10.60", "Windows Server 2019", 8, 64, 500, 25, 55, 210,
     ["ERP-Dienst", "Lizenzdienst"], ["DB01", "DC01"], 3),
    ("MON01", "Monitoring Server", "Überwachung", "Sammelt Metriken und meldet Störungen automatisch.", "10.0.10.70", "Linux (Debian 12)", 4, 16, 300, 10, 35, 110,
     ["Monitoring-Agent", "Alerting"], [], 1),
    ("PRT01", "Print Server", "Druckdienste", "Druckwarteschlangen aller Abteilungsdrucker.", "10.0.10.80", "Windows Server 2019", 2, 8, 120, 8, 30, 45,
     ["Druckwarteschlange"], ["DC01"], 1),
    ("BKP01", "Backup Server", "Datensicherung", "Nächtliche Sicherung aller Server.", "10.0.10.90", "Linux (Debian 12)", 8, 32, 8000, 10, 30, 5200,
     ["Backup-Engine", "Bandlaufwerk"], [], 2),
]
for s in SERVERS:
    sid, name, role, desc, ip, osn, cores, ram, disk, cpu, rram, dused, services, deps, crit = s
    write(f"resources/servers/{sid.lower()}.tres", "res://scripts/data/server_data.gd", "ServerData",
          {"id": sid, "display_name": name, "role": role, "description": desc, "ip": ip, "os": osn,
           "cpu_cores": cores, "ram_gb": ram, "disk_gb": disk, "base_cpu": float(cpu), "base_ram": float(rram),
           "base_disk_used": float(dused), "services": services, "depends_on": deps,
           "room": "backup" if sid == "BKP01" else "server", "criticality": crit})

LEVELS = [
    (1, "Junior Helpdesk", 0, 120, ["ticketdesk", "mail", "knowledge_base", "active_directory", "asset_manager", "terminal"],
     "Willkommen im Team! Du bearbeitest Tickets, setzt Passwörter zurück und hilfst Kollegen vor Ort."),
    (2, "IT Support Specialist", 250, 160, ["server_manager", "network_monitor"],
     "Neu: Server Manager & Network Monitor. Zutritt zu Serverraum und Netzwerkraum."),
    (3, "System Administrator", 650, 210, ["backup_manager"],
     "Neu: Backup Manager und Zutritt zum Backup-Raum. Du verantwortest jetzt die Infrastruktur."),
    (4, "Security Analyst", 1250, 260, ["security_center"],
     "Neu: Security Center (Alerts, Incidents, Firewall, Logs, Patches) und Zutritt zum SOC."),
    (5, "Senior Security Engineer", 2100, 320, [],
     "Neu: Fortgeschrittene Sicherheits-Upgrades (EDR, SIEM) im Beschaffungsportal."),
    (6, "Head of IT", 3300, 400, [],
     "Du leitest jetzt die IT-Abteilung! Du kannst zusätzliches Personal einstellen."),
]
for lv in LEVELS:
    level, title, xp, salary, apps, text = lv
    write(f"resources/career/level_{level}.tres", "res://scripts/data/career_level.gd", "CareerLevel",
          {"level": level, "title": title, "xp_required": xp, "salary": salary, "unlock_apps": apps, "unlock_text": text})

UPGRADES = [
    ("dual_monitor", "Zweiter Monitor", "Remote-Diagnosen und -Lösungen laufen 30 % schneller.", 300, 1, "workplace"),
    ("e_scooter", "E-Scooter für die Flure", "Du bewegst dich 40 % schneller durch das Gebäude.", 250, 1, "workplace"),
    ("parts_subscription", "Ersatzteil-Abo", "Jeden Morgen werden Kabel, Toner, Mäuse und Tastaturen kostenlos aufgefüllt.", 800, 1, "infrastructure"),
    ("remote_tools", "Remote-Support-Suite", "Vor-Ort-Diagnosen an Arbeitsplätzen können auch per Fernzugriff durchgeführt werden.", 900, 2, "workplace"),
    ("self_service_pw", "Self-Service Passwort-Portal", "Mitarbeiter setzen Passwörter selbst zurück: 60 % weniger Passwort-Tickets.", 1200, 2, "infrastructure"),
    ("monitoring_pro", "Monitoring Pro", "Frühwarnungen bei CPU/RAM/Disk-Problemen bevor Nutzer betroffen sind.", 1000, 2, "infrastructure"),
    ("ups_upgrade", "USV-Erweiterung", "Server überstehen Stromausfälle ohne Absturz.", 1500, 2, "infrastructure"),
    ("ac_redundancy", "Redundante Klimaanlage", "Ausfälle einer Klimaanlage führen nicht mehr zur Überhitzung.", 1400, 3, "infrastructure"),
    ("backup_storage", "Backup-Speichererweiterung", "Verdoppelt die Kapazität des Backup-Speichers.", 1200, 3, "infrastructure"),
    ("spam_filter", "Spamfilter Pro", "Phishing-Kampagnen erreichen nur noch halb so viele Mitarbeiter.", 1100, 3, "security"),
    ("edr", "EDR Endpoint Protection", "Malware wird automatisch erkannt und kann sich nicht mehr ausbreiten.", 2500, 5, "security"),
    ("siem", "SIEM-Korrelation", "Verdächtige Log-Einträge werden im Security Center hervorgehoben.", 2000, 5, "security"),
    ("junior_admin", "Junior-Admin einstellen", "Ein zusätzlicher Kollege übernimmt eskalierte Tickets.", 3000, 6, "team"),
]
for u in UPGRADES:
    uid, name, desc, price, lvl, cat = u
    write(f"resources/upgrades/{uid}.tres", "res://scripts/data/upgrade_data.gd", "UpgradeData",
          {"id": uid, "display_name": name, "description": desc, "price": price, "min_level": lvl, "category": cat})
print("Resources written.")
