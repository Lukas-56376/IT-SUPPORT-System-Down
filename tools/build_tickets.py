#!/usr/bin/env python3
"""Writes data/tickets/ticket_templates.json (40 ticket templates).

Template schema (see docs/ARCHITECTURE.md):
  diagnostics: mode remote|onsite|interview; result may contain live tokens
               like {ad_status}, {ping_host}, {server_status} ...
  solutions:   mode remote|onsite|system; system solutions are verified against
               the simulation via "check"; onsite ones may need an "item".
"""
import json, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
T = []


def D(i, label, mode, result, minutes=2):
    return {"id": i, "label": label, "mode": mode, "result": result, "minutes": minutes}


def C(i, label, correct=False):
    return {"id": i, "label": label, "correct": correct}


def S(i, label, mode, correct=False, minutes=3, item="", check=None, effect="none", fail="", returns=""):
    s = {"id": i, "label": label, "mode": mode, "correct": correct, "minutes": minutes, "item": item,
         "effect": effect, "fail": fail or "Das hat das Problem nicht behoben.", "returns": returns}
    if check:
        s["check"] = check
    return s


def tpl(id, title, cat, prio, lvl, weight, target, descs, diags, causes, sols, kb, xp=40, money=15, setup=None, ctx=None, unique=False):
    T.append({"id": id, "title": title, "category": cat, "priority": prio, "min_level": lvl, "weight": weight,
              "target": target, "descriptions": descs, "diagnostics": diags, "causes": causes, "solutions": sols,
              "kb": kb, "xp": xp, "money": money, "setup": setup or [], "context": ctx or {}, "unique": unique})


AD_STATUS = D("ad_status", "AD-Kontostatus prüfen", "remote", "{ad_status}", 1)
LOGIN = D("login_test", "Anmeldung am PC testen", "onsite", "{login_test}", 1)
PING = D("ping", "Ping auf den Arbeitsplatz", "remote", "{ping_host}", 1)
DECOY_REINSTALL = S("reinstall", "Windows komplett neu installieren", "remote", minutes=8, fail="Neuinstallation war unnötig und hat das eigentliche Problem nicht gelöst. Der Nutzer hat einen halben Tag verloren.")

# ---------------- Account ----------------
tpl("pw_expired", "Anmeldung nicht möglich - Kennwortmeldung", "Account", ["MEDIUM"], 1, 9, "employee_pc",
    ["Hallo IT, ich komme seit heute Morgen nicht mehr an meinen PC. Da steht irgendwas mit Kennwort. - {first}",
     "Beim Anmelden kommt eine Meldung zum Passwort und ich komme nicht weiter. Bitte schnell helfen!"],
    [AD_STATUS, D("ask_msg", "Genaue Fehlermeldung erfragen", "interview", "\"Ihr Kennwort ist abgelaufen und muss geändert werden.\" - aber die Änderung schlägt immer fehl.", 1), LOGIN],
    [C("expired", "Passwort ist abgelaufen", True), C("locked", "Konto ist gesperrt"), C("keyboard", "Tastatur defekt (falsche Zeichen)"), C("network", "Keine Netzwerkverbindung")],
    [S("reset", "Passwort im Active Directory zurücksetzen", "system", True, check={"type": "ad_password_reset"}),
     S("keyboard", "Tastatur austauschen", "onsite", item="keyboard"), DECOY_REINSTALL],
    "kb_passwords", setup=[{"type": "ad_expire"}])

tpl("account_locked", "Konto gesperrt", "Account", ["HIGH", "MEDIUM"], 1, 9, "employee_pc",
    ["Mein Konto ist gesperrt, ich habe wohl zu oft das falsche Passwort eingegeben. Ich kann nicht arbeiten!",
     "Hilfe, \"Das Konto wurde gesperrt\" - und in 20 Minuten habe ich einen Kundentermin."],
    [AD_STATUS, D("ask", "Nachfragen, was passiert ist", "interview", "\"Ich hatte nach dem Wochenende das alte Passwort im Kopf und mehrmals probiert.\"", 1), LOGIN],
    [C("locked", "Konto nach Fehlversuchen gesperrt", True), C("expired", "Passwort abgelaufen"), C("disabled", "Konto deaktiviert"), C("dc", "Domänencontroller ausgefallen")],
    [S("unlock", "Konto im Active Directory entsperren", "system", True, check={"type": "ad_unlocked"}),
     S("restart", "PC neu starten lassen", "remote", minutes=2), DECOY_REINSTALL],
    "kb_passwords", setup=[{"type": "ad_lock"}])

tpl("pw_forgotten", "Passwort vergessen", "Account", ["MEDIUM", "LOW"], 1, 7, "employee_pc",
    ["Ich war drei Wochen im Urlaub und habe mein Passwort komplett vergessen...",
     "Peinlich, aber ich weiß mein Passwort nicht mehr. Können Sie es zurücksetzen?"],
    [AD_STATUS, D("verify", "Identität des Anrufers verifizieren", "interview", "Mitarbeiter-ID und Vorgesetzter stimmen überein. Identität bestätigt.", 1)],
    [C("forgotten", "Benutzer hat das Passwort vergessen", True), C("locked", "Konto gesperrt"), C("hacked", "Konto wurde gehackt")],
    [S("reset", "Passwort im Active Directory zurücksetzen", "system", True, check={"type": "ad_password_reset"}),
     S("unlock_only", "Nur Konto entsperren", "remote", minutes=1, fail="Das Konto war gar nicht gesperrt - der Nutzer kennt sein Passwort trotzdem nicht."),
     S("mail_pw", "Passwort per unverschlüsselter Mail an privat schicken", "remote", minutes=1, fail="Sicherheitsverstoß! Passwörter nie per Mail - und das Passwort wurde dabei gar nicht geändert.")],
    "kb_passwords")

tpl("share_access", "Kein Zugriff auf Abteilungsordner", "Access Management", ["MEDIUM"], 1, 6, "employee_pc",
    ["Ich bekomme beim Öffnen von {share} \"Zugriff verweigert\". Gestern ging es noch!",
     "Mein Abteilungslaufwerk sagt plötzlich, ich habe keine Berechtigung."],
    [D("groups", "Gruppenmitgliedschaften prüfen (AD)", "remote", "Mitglied in: {groups}", 1),
     D("acl", "Berechtigungen der Freigabe prüfen", "remote", "{share}: Vollzugriff für Gruppe {group}. Benutzer ist nicht direkt berechtigt.", 2),
     PING],
    [C("group", "Benutzer fehlt in der Berechtigungsgruppe", True), C("server", "File Server ausgefallen"), C("network", "Netzwerkkabel defekt"), C("pw", "Passwort abgelaufen")],
    [S("addgroup", "Benutzer der Gruppe {group} hinzufügen (AD)", "system", True, check={"type": "ad_in_group"}),
     S("admin", "Benutzer zu Domain Admins hinzufügen", "remote", minutes=1, fail="Auf keinen Fall! Das verletzt Least Privilege massiv. Maßnahme zurückgenommen."),
     S("cable", "Netzwerkkabel tauschen", "onsite", item="cable")],
    "kb_permissions", setup=[{"type": "ad_remove_group"}])

tpl("account_disabled", "Konto nach Rückkehr deaktiviert", "Account", ["HIGH"], 1, 4, "employee_pc",
    ["Ich bin aus der Elternzeit zurück und mein Konto ist \"deaktiviert\". HR sagt, ich soll mich bei euch melden.",
     "Nach meinem Sabbatical kann ich mich nicht anmelden: Konto deaktiviert."],
    [AD_STATUS, LOGIN, D("hr", "Bei HR nachfragen", "interview", "HR bestätigt: Mitarbeiter ist seit heute wieder aktiv beschäftigt.", 2)],
    [C("disabled", "Konto ist deaktiviert", True), C("locked", "Konto ist gesperrt"), C("deleted", "Konto wurde gelöscht")],
    [S("enable", "Konto im Active Directory aktivieren", "system", True, check={"type": "ad_enabled"}),
     S("newacc", "Neues Konto anlegen lassen", "remote", minutes=4, fail="Ein Zweitkonto verursacht Chaos bei Berechtigungen. Das alte Konto existiert noch."),
     DECOY_REINSTALL],
    "kb_accounts", setup=[{"type": "ad_disable"}])

tpl("onboarding", "Onboarding: Neuer Mitarbeiter {newname}", "Account", ["HIGH"], 1, 0, "none",
    ["Hallo IT,\nab heute beginnt {newname} als {newtitle} in der Abteilung {newdept}.\nBitte Benutzerkonto anlegen: Benutzername {newuser}, Abteilung {newdept} inkl. der üblichen Abteilungsgruppen.\nDanke, Sabine (HR)"],
    [D("hrinfo", "Details bei HR erfragen", "interview", "Benutzername: {newuser} | Abteilung: {newdept} | Gruppen: {newgroups}", 1),
     D("desk", "Arbeitsplatz prüfen", "remote", "Zugewiesener Arbeitsplatz {host} ist einsatzbereit.", 1)],
    [C("newhire", "Neuer Mitarbeiter benötigt Konto und Berechtigungen", True), C("transfer", "Abteilungswechsel"), C("guest", "Gastzugang reicht")],
    [S("create", "Konto {newuser} mit Abteilungsgruppen im AD anlegen", "system", True, check={"type": "ad_user_exists"}),
     S("share", "Zugangsdaten eines Kollegen weitergeben", "remote", minutes=1, fail="Accounts werden nie geteilt! Datenschutz- und Sicherheitsverstoß.")],
    "kb_onboarding", xp=60, money=25)

tpl("offboarding", "Offboarding: Konto einer Ex-Praktikantin", "Access Management", ["MEDIUM"], 1, 2, "none",
    ["Hallo IT,\nLena Ott (Praktikantin Marketing) hat uns bereits vor Monaten verlassen. Laut Audit ist ihr Konto 'praktikant.alt' noch aktiv. Bitte umgehend deaktivieren.\nSabine (HR)"],
    [D("status", "Kontostatus von praktikant.alt prüfen", "remote", "{ad_status_x}", 1),
     D("logon", "Letzte Anmeldung prüfen", "remote", "Letzte Anmeldung vor 120 Tagen. Konto weiterhin aktiviert und Mitglied in FS-Marketing-RW.", 1)],
    [C("stale", "Verwaistes Konto eines ausgeschiedenen Mitarbeiters", True), C("active", "Konto wird noch benötigt"), C("hack", "Konto wurde gehackt")],
    [S("disable", "Konto praktikant.alt im AD deaktivieren", "system", True, check={"type": "ad_disabled", "user": "praktikant.alt"}),
     S("pw", "Nur Passwort ändern", "remote", minutes=1, fail="Das Konto bleibt aktiv und behält alle Rechte - Offboarding heißt deaktivieren.")],
    "kb_accounts", xp=45, unique=True, ctx={"reporter": "krueger"})

tpl("mfa_setup", "Neues Smartphone - MFA einrichten", "Account", ["LOW"], 1, 4, "none",
    ["Ich habe ein neues Diensthandy. Die Authenticator-App fragt nach einer Einrichtung - bei mir ist MFA aber plötzlich aus?",
     "Bitte MFA für mein Konto (wieder) aktivieren, ich habe ein neues Handy."],
    [AD_STATUS, D("ask", "Gerät des Nutzers erfragen", "interview", "Neues Firmen-Smartphone, Authenticator-App ist installiert.", 1)],
    [C("mfa", "MFA ist für das Konto deaktiviert", True), C("phone", "Smartphone defekt"), C("locked", "Konto gesperrt")],
    [S("mfa", "MFA im Active Directory aktivieren", "system", True, check={"type": "ad_mfa_enabled"}),
     S("sms", "Einmal-Codes per privater Mail senden", "remote", minutes=1, fail="Unsicher und löst das Problem nicht.")],
    "kb_mfa", setup=[{"type": "ad_mfa_off"}])

tpl("vpn_access", "Kein VPN-Zugriff im Homeoffice", "Access Management", ["MEDIUM"], 1, 4, "employee_pc",
    ["Seit gestern komme ich im Homeoffice nicht mehr ins VPN: \"Benutzer nicht berechtigt\".",
     "VPN-Anmeldung schlägt fehl: Zugriff verweigert. Ich bin morgen beim Kunden und brauche das!"],
    [D("groups", "Gruppenmitgliedschaften prüfen (AD)", "remote", "Mitglied in: {groups}", 1),
     D("vpnlog", "VPN-Protokoll prüfen", "remote", "FW01: VPN-Anmeldung {username} abgelehnt - nicht Mitglied in VPN-Users.", 1)],
    [C("group", "Benutzer fehlt in der Gruppe VPN-Users", True), C("fw", "Firewall blockiert VPN"), C("pw", "Passwort abgelaufen")],
    [S("addgroup", "Benutzer zur Gruppe VPN-Users hinzufügen", "system", True, check={"type": "ad_in_group", "group": "VPN-Users"}),
     S("rdp", "RDP-Port in der Firewall öffnen", "remote", minutes=1, fail="Gefährlich! RDP darf nie aus dem Internet erreichbar sein. Maßnahme verworfen.")],
    "kb_vpn", setup=[{"type": "ad_remove_group", "group": "VPN-Users"}], ctx={"group": "VPN-Users", "dept_filter": ["sales", "management", "development"]})

# ---------------- Hardware ----------------
tpl("pc_psu", "PC startet nicht mehr", "Hardware", ["HIGH"], 1, 5, "employee_pc",
    ["Mein PC geht einfach nicht mehr an. Kein Licht, kein Ton. Gestern roch es kurz komisch.",
     "Der Rechner ist tot - Einschaltknopf tut nichts."],
    [D("socket", "Stromkabel und Steckdose prüfen", "onsite", "Steckdose liefert Strom, Kaltgerätekabel ist in Ordnung.", 1),
     D("led", "Netzteil-LED und Lüfter prüfen", "onsite", "Netzteil-LED bleibt dunkel, kein Lüftergeräusch. Leichter Brandgeruch am Netzteil.", 2),
     D("ask", "Nutzer befragen", "interview", "\"Gestern Abend hat es kurz geknackt und verbrannt gerochen.\"", 1), PING],
    [C("psu", "Netzteil defekt", True), C("ram", "Arbeitsspeicher defekt"), C("disk", "Festplatte defekt"), C("account", "Konto gesperrt")],
    [S("psu", "Netzteil austauschen", "onsite", True, minutes=4, item="psu", effect="pc_fix", returns="defect_parts"),
     S("ram", "RAM-Modul tauschen", "onsite", minutes=3, item="ram"),
     S("ssd", "Festplatte tauschen", "onsite", minutes=4, item="ssd")],
    "kb_pc_hardware", xp=45, setup=[{"type": "pc_break", "issue": "psu"}])

tpl("pc_ram", "PC piept beim Start, Bildschirm schwarz", "Hardware", ["HIGH"], 1, 4, "employee_pc",
    ["Mein PC macht beim Start lange Pieptöne und der Bildschirm bleibt schwarz.",
     "Rechner piept dreimal und startet nicht. Was ist da los?"],
    [D("beep", "Piepcode auswerten", "onsite", "Piepcode: 3x lang = Speicherfehler (laut Hersteller-Handbuch).", 1),
     D("monitor", "Monitor und Kabel prüfen", "onsite", "Monitor bekommt kein Signal, Kabel ist korrekt angeschlossen.", 1), PING],
    [C("ram", "Arbeitsspeicher defekt", True), C("psu", "Netzteil defekt"), C("monitor", "Monitor defekt"), C("gpu", "Treiberproblem")],
    [S("ram", "RAM-Modul austauschen", "onsite", True, minutes=3, item="ram", effect="pc_fix", returns="defect_parts"),
     S("monitor", "Monitor tauschen", "onsite", minutes=2, item="monitor"),
     S("psu", "Netzteil tauschen", "onsite", minutes=4, item="psu")],
    "kb_pc_hardware", xp=45, setup=[{"type": "pc_break", "issue": "ram"}])

tpl("pc_disk", "PC extrem langsam, Klickgeräusche", "Hardware", ["HIGH", "MEDIUM"], 1, 4, "employee_pc",
    ["Mein PC ist seit Tagen extrem langsam, manchmal friert alles ein und es klackert im Gehäuse.",
     "Beim Start kam eine Meldung \"S.M.A.R.T. Fehler\". Jetzt hängt alles."],
    [D("smart", "S.M.A.R.T.-Werte auslesen", "onsite", "Datenträger 0: 1.284 wiederzugewiesene Sektoren - Status: FEHLERHAFT.", 2),
     D("taskmgr", "Ressourcenauslastung prüfen", "remote", "CPU 12 %, RAM 41 %, Datenträger 100 % bei 0,3 MB/s.", 1),
     D("noise", "Geräusche prüfen", "onsite", "Deutliches rhythmisches Klicken aus dem Laufwerksschacht.", 1)],
    [C("disk", "Festplatte defekt", True), C("ram", "Zu wenig Arbeitsspeicher"), C("virus", "Virenbefall"), C("network", "Netzwerk langsam")],
    [S("ssd", "Festplatte durch SSD ersetzen und Image einspielen", "onsite", True, minutes=6, item="ssd", effect="pc_fix", returns="defect_hdd"),
     S("ram", "RAM aufrüsten", "onsite", minutes=3, item="ram"),
     S("defrag", "Defragmentierung starten", "remote", minutes=4, fail="Defragmentierung belastet eine sterbende Platte zusätzlich!")],
    "kb_pc_hardware", xp=55, setup=[{"type": "pc_break", "issue": "disk"}])

tpl("keyboard", "Tastatur defekt", "Hardware", ["LOW"], 1, 5, "employee_pc",
    ["Mir ist Kaffee über die Tastatur gelaufen. Jetzt gehen einige Tasten nicht mehr.",
     "Die Tasten E, R und T reagieren nicht mehr. Sehr ungünstig beim Schreiben."],
    [D("look", "Tastatur begutachten", "onsite", "Klebrige Rückstände unter den Tasten, mehrere Tasten ohne Funktion.", 1),
     D("osk", "Bildschirmtastatur testen", "onsite", "Mit der Bildschirmtastatur funktioniert die Eingabe einwandfrei.", 1)],
    [C("keyboard", "Tastatur durch Flüssigkeit beschädigt", True), C("driver", "Tastaturtreiber fehlerhaft"), C("layout", "Falsches Tastaturlayout")],
    [S("keyboard", "Tastatur austauschen", "onsite", True, minutes=1, item="keyboard", returns="defect_parts"),
     S("driver", "Tastaturtreiber neu installieren", "remote", minutes=2)],
    "kb_peripherals", xp=25, money=10)

tpl("mouse", "Maus reagiert nicht", "Hardware", ["LOW"], 1, 5, "employee_pc",
    ["Meine Maus spinnt: der Zeiger springt wild herum oder bewegt sich gar nicht.",
     "Maus funktioniert nur noch, wenn ich am Kabel wackle."],
    [D("look", "Maus und Kabel prüfen", "onsite", "Kabelbruch direkt am Mausgehäuse sichtbar.", 1),
     D("port", "Anderen USB-Port testen", "onsite", "Auch an anderem USB-Port derselbe Fehler.", 1)],
    [C("mouse", "Maus defekt (Kabelbruch)", True), C("usb", "USB-Port defekt"), C("driver", "Treiberproblem")],
    [S("mouse", "Maus austauschen", "onsite", True, minutes=1, item="mouse", returns="defect_parts"),
     S("driver", "Maustreiber neu installieren", "remote", minutes=2)],
    "kb_peripherals", xp=20, money=10)

tpl("monitor", "Bildschirm bleibt schwarz", "Hardware", ["MEDIUM"], 1, 4, "employee_pc",
    ["Mein Bildschirm bleibt schwarz, aber der PC läuft (Lüfter hört man).",
     "Monitor zeigt nichts mehr an, die Power-LED ist aus."],
    [D("cable", "Monitorkabel prüfen", "onsite", "DisplayPort-Kabel sitzt fest, Stromkabel steckt.", 1),
     D("swap", "Monitor an anderem PC testen", "onsite", "Monitor bleibt auch am Testgerät dunkel, Power-LED aus.", 2), PING],
    [C("monitor", "Monitor defekt", True), C("gpu", "Grafikkarte defekt"), C("pc", "PC startet nicht")],
    [S("monitor", "Monitor austauschen", "onsite", True, minutes=2, item="monitor", returns="defect_parts"),
     S("cable", "Kabel tauschen", "onsite", minutes=1, item="cable"),
     S("driver", "Grafiktreiber neu installieren", "remote", minutes=3)],
    "kb_peripherals", xp=30, money=10)

tpl("bsod", "Bluescreen nach Update", "Software", ["HIGH"], 1, 4, "employee_pc",
    ["Nach dem Update gestern bekomme ich ständig einen blauen Bildschirm und der PC startet neu.",
     "BLUESCREEN! Fehlercode irgendwas mit DRIVER_IRQL. Ich kann nicht arbeiten."],
    [D("code", "Stopcode ablesen", "onsite", "Stopcode: DRIVER_IRQL_NOT_LESS_OR_EQUAL (netadapter_v2.sys).", 1),
     D("history", "Updateverlauf prüfen", "remote", "Gestern installiert: Netzwerkadapter-Treiber 2.0.1 (optional).", 1),
     D("memtest", "Speichertest durchführen", "onsite", "Speichertest: keine Fehler gefunden.", 3)],
    [C("driver", "Fehlerhafter Treiber nach Update", True), C("ram", "Arbeitsspeicher defekt"), C("virus", "Malware")],
    [S("rollback", "Abgesicherter Modus: Treiber zurücksetzen", "onsite", True, minutes=4, effect="pc_fix"),
     S("ram", "RAM-Modul tauschen", "onsite", minutes=3, item="ram"),
     DECOY_REINSTALL],
    "kb_bsod", xp=45, setup=[{"type": "pc_break", "issue": "bsod"}])

tpl("net_adapter", "Laptop hat im Büro kein LAN", "Hardware", ["MEDIUM"], 1, 3, "employee_pc",
    ["Mein Laptop hat am Schreibtisch kein Netzwerk mehr über das Kabel. WLAN geht.",
     "LAN am Laptop tot, Kollegen haben Netzwerk."],
    [D("adapter", "USB-Netzwerkadapter prüfen", "onsite", "Adapter-LED leuchtet nicht, Gerät wird im Geräte-Manager nicht erkannt.", 1),
     D("cable", "Kabel an anderem Gerät testen", "onsite", "Kabel funktioniert an einem anderen Gerät einwandfrei.", 1)],
    [C("adapter", "USB-Netzwerkadapter defekt", True), C("cable", "Netzwerkkabel defekt"), C("switch", "Switch ausgefallen")],
    [S("adapter", "USB-Netzwerkadapter austauschen", "onsite", True, minutes=1, item="net_adapter", returns="defect_parts"),
     S("cable", "Netzwerkkabel tauschen", "onsite", minutes=1, item="cable")],
    "kb_network_client", xp=30)

# ---------------- Network ----------------
tpl("cable", "Kein Netzwerk am Arbeitsplatz", "Network", ["HIGH", "MEDIUM"], 1, 6, "employee_pc",
    ["Ich habe weder Internet noch Zugriff auf Laufwerke. Unten rechts ist ein gelbes Ausrufezeichen.",
     "Kein Netzwerk! Bei meinem Nachbarn geht alles."],
    [PING, D("port", "Switchport prüfen", "remote", "{port_status}", 1),
     D("cablecheck", "Netzwerkkabel prüfen", "onsite", "Rastnase am Stecker abgebrochen, Kabel stark geknickt.", 1)],
    [C("cable", "Netzwerkkabel defekt", True), C("nic", "Netzwerkkarte defekt"), C("dhcp", "DHCP-Server ausgefallen"), C("switch", "Switch ausgefallen")],
    [S("cable", "Netzwerkkabel austauschen", "onsite", True, minutes=1, item="cable", effect="port_up", returns="defect_parts"),
     S("nic", "Netzwerkkarte tauschen", "onsite", minutes=4, item="nic"),
     S("ipconfig", "IP-Adresse erneuern (ipconfig /renew)", "remote", minutes=1)],
    "kb_network_client", setup=[{"type": "port_down"}])

tpl("nic", "Netzwerkverbindung bricht ständig ab", "Network", ["MEDIUM"], 1, 4, "employee_pc",
    ["Mein Netzwerk ist komplett weg. Das Kabel habe ich schon neu eingesteckt.",
     "Keine Verbindung, Netzwerksymbol zeigt 'Kabel nicht angeschlossen' obwohl es steckt."],
    [PING, D("port", "Switchport prüfen", "remote", "{port_status}", 1),
     D("cable", "Kabel an anderem Gerät testen", "onsite", "Das Kabel funktioniert an einem Testgerät problemlos.", 1),
     D("devmgr", "Geräte-Manager prüfen", "onsite", "Netzwerkadapter: Gerät kann nicht gestartet werden (Code 10).", 1)],
    [C("nic", "Netzwerkkarte defekt", True), C("cable", "Netzwerkkabel defekt"), C("switch", "Switch ausgefallen")],
    [S("nic", "Netzwerkkarte austauschen", "onsite", True, minutes=4, item="nic", effect="port_up", returns="defect_parts"),
     S("cable", "Netzwerkkabel tauschen", "onsite", minutes=1, item="cable")],
    "kb_network_client", xp=45, setup=[{"type": "port_down"}])

tpl("dhcp_exhausted", "Neue Geräte erhalten keine IP-Adresse", "Network", ["HIGH"], 2, 0, "network",
    ["Unsere neuen Laptops bekommen nur eine 169.254.x.x-Adresse und haben kein Netzwerk!",
     "Gäste-Laptops und neue Geräte kommen nicht ins Netz - IP 169.254..."],
    [D("ip", "IP-Konfiguration am Gerät prüfen", "remote", "IPv4: 169.254.12.77 (APIPA) - kein DHCP-Server geantwortet.", 1),
     D("dhcp", "DHCP-Bereich prüfen", "remote", "{dhcp_status}", 1)],
    [C("pool", "DHCP-Adresspool erschöpft", True), C("cable", "Netzwerkkabel defekt"), C("dns", "DNS-Ausfall")],
    [S("pool", "DHCP-Bereich erweitern oder Leases bereinigen (Network Monitor)", "system", True, check={"type": "dhcp_ok"}),
     S("static", "Allen Geräten manuell statische IPs geben", "remote", minutes=5, fail="Statische IPs führen zu Adresskonflikten und lösen das Grundproblem nicht.")],
    "kb_dhcp", xp=60, money=25, setup=[{"type": "dhcp_exhaust"}])

tpl("internet_down", "Kein Internet im ganzen Haus", "Network", ["CRITICAL"], 2, 0, "network",
    ["Das Internet ist komplett weg! Kein Kundenportal, keine Cloud, nichts.",
     "ALLE haben kein Internet. Bitte dringend prüfen!"],
    [D("ping", "Externen Host anpingen", "remote", "{ping_external}", 1),
     D("net", "Netzwerkgeräte prüfen (Network Monitor)", "remote", "{net_status}", 1)],
    [C("edge", "Störung an Router/Firewall bzw. Uplink", True), C("dns", "Nur DNS defekt"), C("clients", "Alle PCs defekt")],
    [S("fix", "Router/Firewall im Network Monitor wiederherstellen", "system", True, check={"type": "internet_ok"}),
     S("restartall", "Alle Mitarbeiter-PCs neu starten lassen", "remote", minutes=2)],
    "kb_internet", xp=70, money=30)

tpl("switch_down", "Ganze Abteilung ohne Netzwerk", "Network", ["CRITICAL"], 2, 0, "network",
    ["Bei uns in der Abteilung hat niemand mehr Netzwerk!", "Komplette Etage offline - Telefone und PCs."],
    [D("ping", "Clients der Abteilung anpingen", "remote", "Alle Clients hinter {device} antworten nicht.", 1),
     D("net", "Switch-Status prüfen", "remote", "{device_status}", 1)],
    [C("switch", "Access-Switch ausgefallen", True), C("cables", "Alle Kabel defekt"), C("dhcp", "DHCP voll")],
    [S("fix", "Switch {device} wiederherstellen (Neustart/Config/Hardware)", "system", True, check={"type": "network_device_up"}),
     S("cables", "Alle Netzwerkkabel tauschen", "onsite", minutes=6, item="cable")],
    "kb_switch", xp=70, money=30)

# ---------------- Software ----------------
tpl("outlook", "Outlook startet nicht", "Email", ["MEDIUM"], 1, 6, "employee_pc",
    ["Outlook hängt beim Start bei 'Profil wird geladen'. Ich komme nicht an meine Mails.",
     "Outlook startet nicht mehr - Fehler beim Öffnen der Datendatei."],
    [D("events", "Ereignisanzeige prüfen", "remote", "Outlook: Datendatei (OST) beschädigt - Fehler 0x8004010F.", 1),
     D("webmail", "Webmail-Zugang testen", "remote", "Webmail funktioniert - Postfach auf dem Server ist in Ordnung.", 1)],
    [C("ost", "Beschädigtes Outlook-Profil/OST-Datei", True), C("server", "Mailserver ausgefallen"), C("account", "Konto gesperrt")],
    [S("profile", "Outlook-Profil neu anlegen", "remote", True, minutes=3),
     S("mailserver", "Mailserver neu starten", "remote", minutes=2, fail="Der Mailserver läuft einwandfrei - Neustart hat alle Nutzer kurz getrennt."),
     DECOY_REINSTALL],
    "kb_outlook", xp=35)

tpl("software", "Software-Installation benötigt", "Software", ["LOW"], 1, 5, "employee_pc",
    ["Ich brauche für ein Projekt das Grafikprogramm 'PixelStudio'. Kann ich mir das selbst installieren?",
     "Bitte die Software 'PDF-Editor Pro' auf meinem Rechner installieren."],
    [D("license", "Lizenzverfügbarkeit prüfen", "remote", "Lizenzen verfügbar: 4 von 10 frei. Software ist freigegeben.", 1),
     D("approve", "Freigabe des Vorgesetzten prüfen", "remote", "Freigabe durch Abteilungsleitung liegt vor.", 1)],
    [C("request", "Standard-Softwareanforderung", True), C("malware", "Verdacht auf Schadsoftware"), C("hardware", "Hardware zu schwach")],
    [S("deploy", "Software über Softwareverteilung zuweisen", "remote", True, minutes=2),
     S("admin", "Benutzer lokale Adminrechte geben", "remote", minutes=1, fail="Sicherheitsrisiko! Nutzer erhalten keine Adminrechte. Maßnahme verworfen."),
     S("usb", "Installer vom privaten USB-Stick nutzen", "onsite", minutes=1, fail="Niemals Software aus unbekannten Quellen! Abgebrochen.")],
    "kb_software", xp=25, money=10)

tpl("excel_crash", "Excel stürzt beim Start ab", "Software", ["MEDIUM"], 1, 5, "employee_pc",
    ["Excel stürzt sofort nach dem Start ab. Ich muss heute den Monatsabschluss machen!",
     "Excel öffnet sich kurz und schließt sich dann wieder."],
    [D("safe", "Excel im abgesicherten Modus starten", "remote", "Im abgesicherten Modus (ohne Add-Ins) startet Excel problemlos.", 1),
     D("addins", "Add-Ins prüfen", "remote", "COM-Add-In 'PDFTool Export 1.2' verursacht Ausnahme beim Laden.", 2)],
    [C("addin", "Fehlerhaftes Add-In", True), C("office", "Office-Installation beschädigt"), C("file", "Datei beschädigt")],
    [S("disable", "Fehlerhaftes Add-In deaktivieren", "remote", True, minutes=1),
     S("repair", "Office komplett neu installieren", "remote", minutes=6, fail="Nach der Neuinstallation lädt das Add-In wieder und Excel stürzt erneut ab.")],
    "kb_office", xp=35)

tpl("erp_slow", "ERP-System extrem langsam", "Server", ["HIGH"], 2, 4, "server",
    ["Das ERP braucht für jede Buchung über eine Minute. Die ganze Buchhaltung steht!",
     "ERP hängt ständig. Wir können keine Aufträge erfassen."],
    [D("status", "Serverstatus APP01 prüfen", "remote", "{server_status}", 1),
     D("top", "Prozessliste prüfen", "remote", "{top_process}", 1),
     PING],
    [C("process", "Prozess mit Dauerlast auf dem Server", True), C("network", "Netzwerk überlastet"), C("client", "Client-PCs zu langsam")],
    [S("kill", "Hängenden Prozess im Server Manager beenden", "system", True, check={"type": "server_cpu_ok"}),
     S("ram", "RAM in den Client-PCs aufrüsten", "onsite", minutes=3, item="ram")],
    "kb_server_performance", xp=60, money=25, setup=[{"type": "server_issue", "issue": "cpu_runaway"}], ctx={"server": "APP01"})

tpl("cert_expired", "Intranet zeigt Zertifikatsfehler", "Server", ["MEDIUM"], 2, 3, "server",
    ["Beim Aufruf des Intranets kommt eine Warnung 'Verbindung nicht sicher'.",
     "Kundenportal: Zertifikatswarnung! Kunden rufen schon an."],
    [D("cert", "Zertifikat im Browser prüfen", "remote", "Zertifikat für intranet.nordwind-logistik.de abgelaufen gestern 23:59.", 1),
     D("service", "Dienststatus WEB01 prüfen", "remote", "{service_status}", 1)],
    [C("cert", "TLS-Zertifikat abgelaufen", True), C("dns", "DNS-Fehler"), C("hack", "Website gehackt")],
    [S("renew", "Dienst 'TLS-Zertifikat' auf WEB01 neu starten (Erneuerung)", "system", True, check={"type": "service_running"}),
     S("ignore", "Nutzern sagen, sie sollen die Warnung wegklicken", "remote", minutes=1, fail="Unsicher! Nutzer werden so trainiert, Warnungen zu ignorieren.")],
    "kb_certificates", xp=50, setup=[{"type": "service_stop"}], ctx={"server": "WEB01", "service": "TLS-Zertifikat"})

# ---------------- Printer ----------------
tpl("printer_jam", "Drucker druckt nicht - Papierstau?", "Printer", ["LOW", "MEDIUM"], 1, 6, "printer",
    ["Der Drucker {printer} druckt nicht mehr. Display blinkt rot.",
     "Unser Abteilungsdrucker steht - irgendwo hängt Papier."],
    [D("display", "Druckerdisplay ablesen", "onsite", "{printer_status}", 1),
     D("queue", "Druckwarteschlange prüfen", "remote", "Warteschlange: 6 Aufträge wartend, Drucker meldet Fehler.", 1)],
    [C("jam", "Papierstau", True), C("toner", "Toner leer"), C("driver", "Treiber defekt")],
    [S("clear", "Papierstau beseitigen", "onsite", True, minutes=2, effect="printer_fix"),
     S("toner", "Toner wechseln", "onsite", minutes=1, item="toner"),
     S("driver", "Druckertreiber neu installieren", "remote", minutes=2)],
    "kb_printer", xp=25, setup=[{"type": "printer_issue", "issue": "jam"}])

tpl("printer_toner", "Ausdrucke blass und streifig", "Printer", ["LOW"], 1, 5, "printer",
    ["Alle Ausdrucke von {printer} sind blass und haben Streifen.", "Drucker zeigt 'Toner niedrig' und druckt kaum noch lesbar."],
    [D("display", "Druckerdisplay ablesen", "onsite", "{printer_status}", 1),
     D("testpage", "Testseite drucken", "remote", "Testseite: gleichmäßig blass über die gesamte Seite.", 1)],
    [C("toner", "Tonerkartusche leer", True), C("drum", "Trommel verschmutzt"), C("paper", "Falsches Papier")],
    [S("toner", "Tonerkartusche wechseln", "onsite", True, minutes=1, item="toner", effect="printer_fix"),
     S("clean", "Drucker innen reinigen", "onsite", minutes=3)],
    "kb_printer", xp=20, money=10, setup=[{"type": "printer_issue", "issue": "toner"}])

tpl("printer_queue", "Druckaufträge hängen", "Printer", ["MEDIUM"], 1, 4, "printer",
    ["Mein Druckauftrag kommt nicht raus, und alle nach mir auch nicht.", "Drucker {printer}: Aufträge bleiben in der Warteschlange stehen."],
    [D("queue", "Druckwarteschlange prüfen", "remote", "Auftrag 'Bericht_Q3.pdf' (842 MB) hängt mit Status 'Fehler - wird gedruckt'. Dahinter 9 weitere.", 1),
     D("display", "Druckerdisplay ablesen", "onsite", "{printer_status}", 1)],
    [C("job", "Hängender Druckauftrag blockiert die Warteschlange", True), C("toner", "Toner leer"), C("network", "Netzwerkkabel defekt")],
    [S("purge", "Hängenden Auftrag aus der Warteschlange löschen", "remote", True, minutes=1, effect="printer_fix"),
     S("printer", "Drucker austauschen", "onsite", minutes=5, item="printer")],
    "kb_printer", xp=25, setup=[{"type": "printer_issue", "issue": "queue"}])

tpl("printer_driver", "Drucker druckt nur Zeichensalat", "Printer", ["LOW"], 1, 4, "printer",
    ["Der Drucker {printer} druckt seitenweise wirre Zeichen statt meines Dokuments.", "Nur Hieroglyphen auf dem Papier!"],
    [D("testpage", "Testseite vom Drucker selbst drucken", "onsite", "Interne Testseite wird einwandfrei gedruckt.", 1),
     D("driver", "Treiberversion prüfen", "remote", "Clients nutzen PCL6-Treiber v1.0 - Drucker erwartet PostScript.", 1)],
    [C("driver", "Falscher Druckertreiber", True), C("hw", "Drucker-Hardware defekt"), C("toner", "Toner leer")],
    [S("driver", "Korrekten Druckertreiber verteilen", "remote", True, minutes=2, effect="printer_fix"),
     S("printer", "Drucker austauschen", "onsite", minutes=5, item="printer")],
    "kb_printer", xp=25, setup=[{"type": "printer_issue", "issue": "driver"}])

tpl("printer_hw", "Drucker komplett defekt", "Printer", ["MEDIUM"], 2, 2, "printer",
    ["{printer} zeigt 'Fehler C6000 - Fixiereinheit' und startet nicht mehr.", "Drucker macht laute Geräusche und zeigt einen Servicefehler."],
    [D("display", "Druckerdisplay ablesen", "onsite", "{printer_status}", 1),
     D("restart", "Drucker aus- und einschalten", "onsite", "Fehler C6000 bleibt nach Neustart bestehen.", 1)],
    [C("hw", "Hardwaredefekt am Drucker", True), C("jam", "Papierstau"), C("driver", "Treiberproblem")],
    [S("replace", "Drucker durch Ersatzgerät austauschen", "onsite", True, minutes=5, item="printer", effect="printer_fix", returns="defect_parts"),
     S("clear", "Papierstau suchen", "onsite", minutes=2)],
    "kb_printer", xp=50, setup=[{"type": "printer_issue", "issue": "hw_defect"}])

# ---------------- Email / Server ----------------
tpl("mail_send", "E-Mails gehen nicht raus", "Email", ["CRITICAL", "HIGH"], 2, 3, "server",
    ["Meine Mails bleiben im Postausgang hängen! Kunden warten auf Angebote.", "Seit einer Stunde kommen keine externen Mails mehr an."],
    [D("queue", "Mailserver-Status prüfen", "remote", "{service_status}", 1),
     D("logs", "Server-Logs MAIL01 prüfen", "remote", "MAIL01: postfix master process terminated (signal 11).", 1)],
    [C("smtp", "SMTP-Dienst auf MAIL01 gestoppt", True), C("client", "Outlook-Profil defekt"), C("fw", "Firewall blockiert Port 25")],
    [S("restart", "SMTP-Dienst auf MAIL01 starten (Server Manager)", "system", True, check={"type": "service_running"}),
     S("profile", "Outlook-Profil neu anlegen", "remote", minutes=3)],
    "kb_mail_server", xp=60, money=25, setup=[{"type": "service_stop"}], ctx={"server": "MAIL01", "service": "SMTP"})

tpl("mailbox_full", "Postfach voll", "Email", ["LOW"], 1, 4, "employee_pc",
    ["Ich bekomme ständig 'Ihr Postfach ist voll'. Ich kann keine Mails mehr senden.", "Outlook: Postfachgrenze erreicht!"],
    [D("size", "Postfachgröße prüfen", "remote", "Postfach: 49,8 GB von 50 GB. Größter Ordner: 'Gesendete Elemente' (31 GB).", 1)],
    [C("quota", "Postfachkontingent erreicht", True), C("server", "Mailserver defekt"), C("phish", "Phishing-Mail")],
    [S("archive", "Online-Archiv aktivieren und Archivierungsrichtlinie einrichten", "remote", True, minutes=2),
     S("delete", "Alle alten Mails ungefragt löschen", "remote", minutes=1, fail="Datenverlust! Ohne Rücksprache niemals Mails löschen.")],
    "kb_outlook", xp=25, money=10)

tpl("share_offline", "Netzlaufwerk nicht erreichbar", "Server", ["CRITICAL", "HIGH"], 2, 3, "server",
    ["Das Netzlaufwerk ist weg! Niemand in der Abteilung kommt an die Dateien.", "Laufwerk S: zeigt ein rotes Kreuz - 'Netzwerkpfad nicht gefunden'."],
    [D("ping", "File Server anpingen", "remote", "{ping_server}", 1),
     D("service", "Dienststatus auf FS01 prüfen", "remote", "{service_status}", 1)],
    [C("smb", "SMB-Dienst auf FS01 gestoppt", True), C("perm", "Fehlende Berechtigung"), C("cable", "Netzwerkkabel defekt")],
    [S("start", "SMB-Dienst auf FS01 starten (Server Manager)", "system", True, check={"type": "service_running"}),
     S("perm", "Benutzer zu FS-Public-R hinzufügen", "remote", minutes=1)],
    "kb_file_server", xp=55, money=25, setup=[{"type": "service_stop"}], ctx={"server": "FS01", "service": "SMB"})

tpl("disk_full", "Dateien können nicht gespeichert werden", "Server", ["HIGH"], 2, 3, "server",
    ["Beim Speichern auf dem Netzlaufwerk kommt 'Nicht genügend Speicherplatz'.", "Wir können keine Dateien mehr ablegen - Laufwerk voll!"],
    [D("status", "Serverstatus FS01 prüfen", "remote", "{server_status}", 1),
     D("tree", "Größte Ordner analysieren", "remote", "D:\\Logs\\Debug: 380 GB Protokolldateien in 2 Tagen gewachsen.", 2)],
    [C("logs", "Protokolldateien füllen den Datenträger", True), C("users", "Zu viele Benutzerdateien"), C("virus", "Malware")],
    [S("cleanup", "Datenträger auf FS01 bereinigen (Server Manager)", "system", True, check={"type": "server_disk_ok", "max": 85}),
     S("delete", "Abteilungsordner löschen", "remote", minutes=1, fail="Datenverlust! Niemals Nutzerdaten löschen.")],
    "kb_server_disk", xp=55, money=25, setup=[{"type": "server_issue", "issue": "disk_filling", "fill": 0.93}], ctx={"server": "FS01"})

tpl("file_restore", "Wichtige Datei gelöscht", "Server", ["HIGH", "MEDIUM"], 3, 4, "server",
    ["Ich habe aus Versehen die Datei '{file}' auf dem Netzlaufwerk gelöscht. Bitte wiederherstellen!!",
     "Datei '{file}' ist weg - war gestern noch da. Gibt es ein Backup?"],
    [D("recycle", "Papierkorb/Schattenkopien prüfen", "remote", "Keine Schattenkopie vorhanden (Schattenkopien seit Update deaktiviert).", 1),
     D("backup", "Backup-Status FS01 prüfen", "remote", "{backup_status}", 1)],
    [C("deleted", "Datei versehentlich gelöscht", True), C("perm", "Berechtigung entzogen"), C("ransom", "Ransomware")],
    [S("restore", "Datei im Backup Manager wiederherstellen", "system", True, check={"type": "file_restored"}),
     S("recover", "Datenrettungstool vom Internet laden", "remote", minutes=3, fail="Unbekannte Tools sind ein Sicherheitsrisiko und haben nichts gefunden.")],
    "kb_backup", xp=60, money=25, setup=[{"type": "restore_request"}], ctx={"server": "FS01"})

tpl("meeting_display", "Meetingraum: Bildschirm zeigt nichts", "Hardware", ["HIGH"], 1, 3, "display",
    ["In 15 Minuten haben wir Kundenbesuch und der Bildschirm im Meetingraum zeigt 'Kein Signal'!",
     "Präsentation im Meetingraum geht nicht, das Display bleibt schwarz."],
    [D("input", "Eingangsquelle am Display prüfen", "onsite", "Quelle steht korrekt auf HDMI 1. Weiterhin kein Signal.", 1),
     D("cable", "HDMI-Kabel prüfen", "onsite", "Stecker des Tischanschlusskabels ist verbogen, Kabel innen gebrochen.", 1)],
    [C("cable", "Defektes Anschlusskabel", True), C("display", "Display defekt"), C("laptop", "Laptop des Kunden defekt")],
    [S("cable", "Anschlusskabel austauschen", "onsite", True, minutes=1, item="cable", effect="display_fix", returns="defect_parts"),
     S("restart", "Display neu starten", "onsite", minutes=1)],
    "kb_meeting", xp=35, setup=[{"type": "display_issue", "issue": "no_signal"}])

tpl("av_warning", "Virenwarnung auf dem PC", "Security", ["HIGH"], 1, 3, "employee_pc",
    ["Mein Virenscanner zeigt eine rote Warnung: 'Bedrohung gefunden'. Was soll ich tun?",
     "Seltsame Pop-ups und eine Virenmeldung! Ich habe nichts angefasst."],
    [D("av", "Virenschutz-Protokoll prüfen", "remote", "Defender: Trojan:Win32/Agent erkannt in Downloads\\angebot.zip - Quarantäne fehlgeschlagen.", 1),
     D("ask", "Nutzer befragen", "interview", "\"Ich habe eine ZIP-Datei aus einer Mail von einem Lieferanten geöffnet.\"", 1),
     D("net", "Netzwerkverbindungen prüfen", "onsite", "Verbindung zu unbekannter IP 185.220.101.47:4444 aktiv.", 1)],
    [C("malware", "Malware-Infektion durch Mail-Anhang", True), C("false", "Fehlalarm"), C("hw", "Hardwaredefekt")],
    [S("clean", "PC vom Netz trennen und vollständigen Virenscan mit Bereinigung durchführen", "onsite", True, minutes=5, effect="malware_clean"),
     S("ignore", "Warnung ignorieren lassen", "remote", minutes=1, fail="Die Malware bleibt aktiv und kann sich ausbreiten!"),
     S("reboot", "PC neu starten", "remote", minutes=1)],
    "kb_malware", xp=55, money=20, setup=[{"type": "pc_malware"}])

tpl("phish_clicked", "Habe auf einen Link geklickt und Passwort eingegeben", "Security", ["CRITICAL"], 1, 0, "employee_pc",
    ["Oh nein... ich habe in einer Mail auf 'Konto bestätigen' geklickt und dort mein Passwort eingegeben. Die Seite sah komisch aus.",
     "Ich glaube, ich bin auf eine Phishing-Mail reingefallen und habe meine Zugangsdaten eingegeben!"],
    [AD_STATUS, D("signin", "Anmeldeprotokolle prüfen", "remote", "Erfolgreiche Anmeldung {username} von 185.220.101.47 (Ausland) vor 12 Minuten.", 1),
     D("ask", "Nutzer befragen", "interview", "\"Die Seite sah aus wie unser Office-Login, aber die Adresse war komisch.\"", 1)],
    [C("phish", "Zugangsdaten durch Phishing kompromittiert", True), C("false", "Kein Problem, Seite war harmlos"), C("malware", "Virus auf dem PC")],
    [S("reset", "Passwort sofort zurücksetzen (AD)", "system", True, check={"type": "ad_password_reset"}),
     S("ignore", "Beruhigen: wird schon nichts passieren", "remote", minutes=1, fail="Fahrlässig! Der Angreifer kann das Konto weiter nutzen.")],
    "kb_phishing", xp=60, money=20)

tpl("backup_failed", "Backup-Warnung: Sicherung fehlgeschlagen", "Server", ["HIGH"], 3, 0, "server",
    ["Monitoring: Die nächtliche Sicherung von {server} ist fehlgeschlagen. Bitte prüfen."],
    [D("job", "Backup-Job-Protokoll prüfen", "remote", "{backup_status}", 1)],
    [C("backup", "Backup-Job fehlerhaft - Ursache laut Protokoll beheben", True), C("ignore", "Einmaliger Fehler, ignorieren")],
    [S("fix", "Fehlerursache im Backup Manager beheben und Sicherung erneut ausführen", "system", True, check={"type": "backup_ok"})],
    "kb_backup", xp=50, money=20, ctx={"reporter": "zimmermann"})

tpl("server_offline", "Server nicht erreichbar", "Server", ["CRITICAL"], 2, 0, "server",
    ["Monitoring: {server} antwortet nicht mehr. Abhängige Dienste sind betroffen!"],
    [D("ping", "Server anpingen", "remote", "{ping_server}", 1),
     D("status", "Serverstatus prüfen", "remote", "{server_status}", 1)],
    [C("down", "Server ausgefallen - Ursache beheben und starten", True), C("client", "Clientproblem")],
    [S("start", "Server wieder in Betrieb nehmen (Server Manager / Serverraum)", "system", True, check={"type": "server_online"})],
    "kb_server_outage", xp=65, money=30, ctx={"reporter": "zimmermann"})

tpl("overheat", "Serverraum überhitzt", "Server", ["CRITICAL"], 2, 0, "server",
    ["Monitoring: Temperaturalarm im Serverraum! Mehrere Server über 40 °C."],
    [D("temp", "Temperaturen prüfen", "remote", "{server_status}", 1),
     D("ac", "Klimaanlage vor Ort prüfen", "onsite", "Klimaanlage AC-1 zeigt Fehler E4 (Kompressor-Störung).", 1)],
    [C("ac", "Klimaanlage ausgefallen", True), C("load", "Zu hohe CPU-Last")],
    [S("ac", "Klimaanlage im Serverraum zurücksetzen (vor Ort)", "system", True, check={"type": "cooling_ok"})],
    "kb_server_outage", xp=60, money=25, ctx={"reporter": "zimmermann"})


tpl("print_server", "Niemand kann drucken", "Printer", ["HIGH"], 2, 0, "server",
    ["Seit einer halben Stunde druckt in der ganzen Firma nichts mehr!", "Alle Drucker zeigen 'Offline' auf den PCs."],
    [D("ping", "Print Server anpingen", "remote", "{ping_server}", 1),
     D("service", "Druckwarteschlange auf PRT01 prüfen", "remote", "{service_status}", 1),
     D("printer", "Abteilungsdrucker prüfen", "onsite", "Drucker selbst meldet 'Bereit' - es kommen keine Aufträge an.", 1)],
    [C("spooler", "Druckwarteschlangen-Dienst auf PRT01 abgestürzt", True), C("toner", "Toner leer"), C("network", "Netzwerkkabel defekt")],
    [S("restart", "Dienst 'Druckwarteschlange' auf PRT01 neu starten", "system", True, check={"type": "service_running"}),
     S("toner", "Toner an allen Druckern tauschen", "onsite", item="toner")],
    "kb_printer", xp=55, money=20, ctx={"server": "PRT01", "service": "Druckwarteschlange"})

tpl("dns_down", "Webseiten und Server nicht erreichbar", "Network", ["CRITICAL"], 2, 0, "server",
    ["Keine Webseite lädt, aber per IP-Adresse geht es?! Intranet ist auch weg.", "Fehler 'DNS_PROBE_FINISHED_NXDOMAIN' bei allen Kollegen."],
    [D("nslookup", "Namensauflösung testen (nslookup)", "remote", "nslookup intranet.nordwind-logistik.de: Zeitüberschreitung - DNS-Server 10.0.10.10 antwortet nicht.", 1),
     D("pingip", "Ping per IP-Adresse", "remote", "{ping_external}", 1),
     D("service", "DNS-Dienst auf DC01 prüfen", "remote", "{service_status}", 1)],
    [C("dns", "DNS-Dienst auf dem Domain Controller ausgefallen", True), C("internet", "Internetleitung gestört"), C("browser", "Browser-Cache defekt")],
    [S("restart", "DNS-Dienst auf DC01 starten (Server Manager)", "system", True, check={"type": "service_running"}),
     S("cache", "Browser-Cache bei allen Nutzern leeren", "remote", minutes=3)],
    "kb_internet", xp=60, money=25, ctx={"server": "DC01", "service": "DNS"})

for t in T:
    assert any(c["correct"] for c in t["causes"]), t["id"]
    assert any(s["correct"] for s in t["solutions"]), t["id"]
    assert len({d["id"] for d in t["diagnostics"]}) == len(t["diagnostics"]), t["id"]
with open(os.path.join(ROOT, "data/tickets/ticket_templates.json"), "w") as f:
    json.dump(T, f, indent=1, ensure_ascii=False)
print(f"{len(T)} ticket templates written.")
