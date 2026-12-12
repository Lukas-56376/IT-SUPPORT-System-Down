"""Generates data/kb/articles.json - the in-game Knowledge Base."""
import json, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
A = []
def art(id, title, cat, body, tags=""):
    A.append({"id": id, "title": title, "category": cat, "body": body.strip(), "tags": tags})

art("kb_passwords", "Passwort abgelaufen / vergessen", "Konten", """
[b]Symptome[/b]: Anmeldung schlägt fehl, Meldung 'Kennwort abgelaufen' oder 'falsches Kennwort'.

[b]Diagnose[/b]
1. Identität des Anrufers prüfen (Rückruf an hinterlegte Durchwahl).
2. Im [b]Active Directory[/b] Benutzer suchen und Status prüfen: Kennwort abgelaufen? Konto gesperrt?

[b]Lösung[/b]
• Active Directory → Benutzer → [i]Passwort zurücksetzen[/i]. Der Nutzer muss beim nächsten Login ein neues Kennwort setzen.
• Ist das Konto zusätzlich gesperrt, zuerst [i]Entsperren[/i].
• Passwörter niemals per Mail versenden.

[b]Prävention[/b]: Self-Service-Passwortreset (Upgrade) reduziert diese Tickets erheblich.""", "passwort kennwort login")
art("kb_accounts", "Konto gesperrt oder deaktiviert", "Konten", """
[b]Gesperrt[/b] (locked): zu viele Fehlversuche. → AD: [i]Entsperren[/i]. Bei sehr vielen Fehlversuchen im Security Center auf Brute-Force prüfen!
[b]Deaktiviert[/b] (disabled): bewusst abgeschaltet (Austritt, Elternzeit) oder versehentlich. Vor dem Aktivieren klären, ob die Person noch im Unternehmen arbeitet (HR).

[b]Austritte (Offboarding)[/b]: Konto deaktivieren statt sofort löschen, Gruppen entfernen, Postfach übergeben. Verwaiste Konten sind ein Sicherheitsrisiko.""", "gesperrt deaktiviert offboarding")
art("kb_permissions", "Zugriff auf Netzlaufwerk verweigert", "Berechtigungen", """
Zugriffe werden über [b]Gruppen[/b] gesteuert (z. B. FS-Vertrieb-RW = Lesen/Schreiben auf \\\\FS01\\Vertrieb).

[b]Diagnose[/b]: Gruppenmitgliedschaft des Nutzers im AD prüfen, Fehlermeldung erfragen, Erreichbarkeit von FS01 prüfen.
[b]Lösung[/b]: Nutzer der richtigen Gruppe hinzufügen (AD → Benutzer → Gruppen). Prinzip der minimalen Rechte beachten: nur die benötigte Abteilungsgruppe, niemals 'Domain Admins'.""", "gruppe share laufwerk")
art("kb_onboarding", "Onboarding neuer Mitarbeiter", "Konten", """
Checkliste:
1. AD-Konto anlegen: Benutzername vorname.nachname, korrekte Abteilung und Position.
2. Standardgruppen der Abteilung zuweisen (siehe Ticket).
3. MFA aktivieren.
4. Arbeitsplatz-PC prüfen.
Ohne Konto kann der neue Kollege nicht arbeiten - das senkt die Zufriedenheit.""", "neu mitarbeiter konto anlegen")
art("kb_mfa", "Multi-Faktor-Authentifizierung (MFA)", "Sicherheit", """
MFA schützt Konten auch dann, wenn das Passwort gestohlen wurde (z. B. durch Phishing).
• AD → Benutzer → [i]MFA aktivieren[/i].
• Privilegierte Konten (Admins, Geschäftsführung, Buchhaltung) müssen MFA haben.
• Das Security Center zeigt unter 'Audit' Konten ohne MFA.""", "mfa 2fa authentifizierung")
art("kb_vpn", "VPN-Zugang einrichten", "Netzwerk", """
VPN-Zugriff erhalten nur Mitglieder der Gruppe [b]VPN-Users[/b].
1. Freigabe durch Vorgesetzte prüfen.
2. Nutzer zur Gruppe VPN-Users hinzufügen.
3. MFA ist für VPN Pflicht.""", "vpn homeoffice")
art("kb_pc_hardware", "PC-Hardware: Netzteil, RAM, Festplatte", "Hardware", """
[b]Kein Lebenszeichen[/b] (keine LED, kein Lüfter) → Netzteil.
[b]Piept beim Start / Bluescreens 'MEMORY_MANAGEMENT'[/b] → Arbeitsspeicher.
[b]Klickgeräusche, 'Kein Bootmedium', SMART-Fehler[/b] → Festplatte/SSD.

Ersatzteile holst du im [b]Hardwarelager[/b]. Defekte Teile im Elektroschrott entsorgen - Datenträger gehören in den [b]Shredder[/b]!""", "netzteil ram ssd hdd")
art("kb_peripherals", "Tastatur, Maus, Monitor", "Hardware", """
Erst einfache Ursachen prüfen: Kabel, Anschluss, anderer USB-Port, Batterien.
Bleibt der Fehler, Gerät aus dem Lager tauschen. Monitore: Kabel (HDMI/DP) und Eingangsquelle prüfen, bevor der Monitor getauscht wird.""", "maus tastatur bildschirm")
art("kb_bsod", "Bluescreen (BSOD)", "Software", """
Stopcode notieren! Häufig:
• DRIVER_IRQL_NOT_LESS_OR_EQUAL → fehlerhafter Treiber (zuletzt installiert? → Treiber zurücksetzen).
• MEMORY_MANAGEMENT → RAM.
• CRITICAL_PROCESS_DIED → Systemdateien / Malware.
Die Ereignisanzeige am Gerät zeigt, was vor dem Absturz geändert wurde.""", "bluescreen absturz treiber")
art("kb_network_client", "Arbeitsplatz ohne Netzwerk", "Netzwerk", """
Vorgehen von unten nach oben (OSI):
1. Kabel / Netzwerkdose / Link-LED (vor Ort).
2. Switch-Port im [b]Network Monitor[/b] prüfen (Port deaktiviert?).
3. IP-Adresse: 169.254.x.x = kein DHCP.
4. Ping Gateway → DNS → Internet.
Defekte Kabel und Netzwerkkarten gibt es im Lager.""", "netzwerk kabel ping ip")
art("kb_dhcp", "DHCP: keine IP-Adressen mehr", "Netzwerk", """
Wenn der DHCP-Pool erschöpft ist, erhalten neue Geräte 169.254.x.x-Adressen.
Im Network Monitor → DHCP:
• Abgelaufene / verwaiste Leases bereinigen,
• Pool erweitern,
• Leasedauer verkürzen (z. B. 8h → 4h).""", "dhcp ip pool lease")
art("kb_internet", "Internetausfall", "Netzwerk", """
1. Betrifft es alle? → Router RT01 und Firewall FW01 im Network Monitor prüfen.
2. Ping auf externe Adresse (Terminal: ping 8.8.8.8) und DNS (nslookup).
3. Liegt eine Störung beim Provider vor, Ticket beim ISP eröffnen und Nutzer informieren.
4. Router hängt → Neustart; Konfiguration beschädigt → Konfiguration aus Backup wiederherstellen.""", "internet router provider")
art("kb_switch", "Switch-Ausfall", "Netzwerk", """
Fällt ein Access-Switch aus, sind alle Arbeitsplätze in diesem Gebäudeteil offline.
• Status im Network Monitor prüfen (Fehlerursache: Strom, Konfiguration, Firmware, SFP-Modul).
• Strom → Netzteil im Netzwerkraum tauschen (Teil: Netzteil).
• Konfiguration → aus Backup wiederherstellen.
• Firmware → Firmware-Update.
• SFP-Uplink → SFP-Modul im Netzwerkraum tauschen.""", "switch ausfall sfp firmware")
art("kb_outlook", "Outlook-Probleme", "E-Mail", """
• Outlook startet nicht → Abgesicherter Modus, Add-ins deaktivieren, Profil reparieren.
• Postfach voll → Archivierung / Kontingent erhöhen.
• Senden schlägt fehl → SMTP-Dienst auf MAIL01 prüfen (Server Manager).""", "outlook mail postfach")
art("kb_software", "Software-Installation", "Software", """
Nur freigegebene Software aus dem Softwarekatalog installieren. Lizenz prüfen (Lizenzdienst APP01).
Benutzer haben keine lokalen Adminrechte - Installation erfolgt durch die IT (Fernwartung).""", "installation lizenz")
art("kb_office", "Office-Abstürze", "Software", """
Excel/Word stürzt beim Öffnen einer Datei ab: oft fehlerhafte Add-ins oder beschädigte Datei. Office-Reparatur ausführen, Add-ins deaktivieren, Datei aus Schattenkopie wiederherstellen.""", "excel word office")
art("kb_server_performance", "Server langsam / hohe Last", "Server", """
Im [b]Server Manager[/b]:
1. CPU- und RAM-Auslastung prüfen.
2. Prozessliste ansehen: welcher Prozess verbraucht die Ressourcen?
3. Hängenden Prozess beenden oder betroffenen Dienst neu starten.
4. Unbekannte / verdächtige Prozesse (zufällige Namen, ungewöhnliche Pfade) → Security-Incident!
5. Speicherleck: Dienst neu starten, Updates einspielen.""", "cpu ram langsam prozess")
art("kb_certificates", "Abgelaufenes TLS-Zertifikat", "Server", """
Browser meldet 'Verbindung nicht sicher' → Zertifikat auf WEB01 prüfen. Der Dienst [b]TLS-Zertifikat[/b] muss neu ausgestellt/gestartet werden (Server Manager → Dienst neu starten).""", "zertifikat https tls")
art("kb_printer", "Druckerprobleme", "Drucker", """
• Papierstau / Toner leer → vor Ort am Drucker (Toner aus dem Lager).
• Druckaufträge hängen → Warteschlange auf PRT01 leeren / Dienst 'Druckwarteschlange' neu starten.
• Nur ein PC kann nicht drucken → Druckertreiber neu installieren.
• Drucker zeigt Hardwarefehler → Techniker / Gerät tauschen.""", "drucker toner warteschlange")
art("kb_mail_server", "Mailserver", "Server", """
MAIL01 stellt SMTP (Versand), IMAP (Abruf) und den Spamfilter bereit. Fällt SMTP aus, können keine Mails versendet werden. Dienste im Server Manager neu starten und Logs prüfen.""", "mail smtp imap")
art("kb_file_server", "Fileserver FS01", "Server", """
Netzlaufwerke (\\\\FS01\\...) über SMB. Nicht erreichbar → Server online? Dienst SMB läuft? Netzwerk ok?
Gelöschte Dateien: über Backup Manager → Wiederherstellung.""", "fileserver smb laufwerk")
art("kb_server_disk", "Festplatte voll", "Server", """
Ab 90 % Belegung drohen Ausfälle. Server Manager → [i]Datenträger bereinigen[/i] (Temp-Dateien, alte Logs). Langfristig: Speicher erweitern.""", "disk voll speicher")
art("kb_backup", "Backups & Wiederherstellung", "Backup", """
3-2-1-Regel: 3 Kopien, 2 Medien, 1 extern.
• Fehlgeschlagene Jobs im Backup Manager prüfen: Grund lesen (Speicher voll, Anmeldedaten, Agent, Band).
• Speicher voll → alte Sicherungen bereinigen.
• Anmeldung fehlgeschlagen → Dienstkonto svc_backup im AD prüfen (Passwort abgelaufen?).
• Restore-Tests regelmäßig durchführen: Ein Backup, das nie getestet wurde, ist kein Backup.""", "backup restore sicherung")
art("kb_meeting", "Besprechungsraum-Technik", "Hardware", """
Kein Bild am Display: Eingang (HDMI 1/2), Kabel, Adapter prüfen. Display neu starten. Bei Hardwaredefekt Ersatz bestellen.""", "display beamer meeting")
art("kb_malware", "Malware-Verdacht", "Sicherheit", """
[b]Sofortmaßnahmen[/b]:
1. Gerät [b]isolieren[/b] (Security Center → Endpoints) - nicht einfach ausschalten (Beweise!).
2. Vollscan durchführen.
3. Ursprung klären (Mail-Anhang? USB-Stick? Download?).
4. Nach Bereinigung freigeben, Nutzerkonto-Passwort zurücksetzen.
Incident Response: Erkennen → Klassifizieren → Eindämmen → Beseitigen → Wiederherstellen → Dokumentieren.""", "virus malware isolieren")
art("kb_phishing", "Phishing erkennen", "Sicherheit", """
Warnzeichen:
• Absenderdomain weicht ab (nordwind-logist1k.de, microsoft-support-login.com)
• Reply-To ≠ Absender
• SPF/DKIM/DMARC = fail in den Headern
• Druck & Dringlichkeit ('Konto wird gesperrt!')
• Links zeigen auf fremde Domains

Gemeldete Mails im Mail Client klassifizieren. Bei Phishing: Mail aus allen Postfächern entfernen, Absender blockieren, betroffene Nutzer (Klick/Eingabe) → Passwort zurücksetzen.""", "phishing mail betrug")
art("kb_server_outage", "Server ausgefallen", "Server", """
1. Ist der Server eingeschaltet? Server Manager → Status.
2. Startet er nicht → Hardware vor Ort im Serverraum prüfen (Netzteil, Lüfter, Platte).
3. Abhängigkeiten beachten: Ohne DC01 (AD/DNS) funktionieren viele andere Dienste nicht.
4. Nach dem Start: alle Dienste prüfen, Logs lesen, Ursache dokumentieren.
5. Überhitzung → Klimaanlage im Serverraum prüfen.""", "server offline ausfall")
art("kb_firewall", "Firewall-Regeln", "Sicherheit", """
Grundsatz: alles verbieten, was nicht ausdrücklich erlaubt ist.
• 'Any → Any'-Regeln und offene RDP-Ports (3389) aus dem Internet sind kritisch.
• Bösartige IP-Adressen aus Logs/Verbindungen sperren.
• Das Firewall-Audit im Security Center zeigt riskante Regeln.""", "firewall regel port")
art("kb_patches", "Patch-Management", "Sicherheit", """
Kritische Sicherheitsupdates zeitnah verteilen. Security Center → Patches → Verteilen. Server benötigen danach eventuell einen Neustart (Server Manager zeigt 'Neustart ausstehend').""", "patch update")
art("kb_incident", "Incident Response Ablauf", "Sicherheit", """
1. [b]Erkennen[/b]: Alarm prüfen.
2. [b]Klassifizieren[/b]: Art des Vorfalls festlegen (Malware, Ransomware, Brute-Force, kompromittiertes Konto, Datenabfluss).
3. [b]Eindämmen[/b]: Systeme isolieren, Konten sperren, IPs blockieren.
4. [b]Beseitigen[/b]: Malware entfernen, Prozesse beenden, Passwörter zurücksetzen.
5. [b]Wiederherstellen[/b]: Systeme freigeben, Daten aus Backup.
6. [b]Dokumentieren[/b]: Beweise (Logs) anhängen, Lessons Learned.""", "incident response")
art("kb_terminal", "Terminal-Befehle", "Werkzeuge", """
[code]help[/code] - Befehlsübersicht
[code]ping <host>[/code] - Erreichbarkeit (z. B. ping FS01, ping PC-ACC-01, ping 8.8.8.8)
[code]ipconfig[/code] - eigene Netzwerkkonfiguration
[code]nslookup <name>[/code] - DNS-Auflösung
[code]tracert <host>[/code] - Weg durchs Netz
[code]net user <name>[/code] - AD-Konto anzeigen
[code]net user <name> /unlock[/code] - Konto entsperren
[code]systemctl status <server>[/code] - Dienste eines Servers (ab Level 2)
[code]systemctl restart <server> <dienst>[/code] - Dienst neu starten (ab Level 2)
[code]df <server>[/code] - Datenträger
[code]top <server>[/code] - Prozesse
[code]arp[/code], [code]netstat[/code], [code]whoami[/code], [code]clear[/code]""", "terminal befehle cli")

with open(os.path.join(ROOT, "data/kb/articles.json"), "w", encoding="utf-8") as f:
    json.dump(A, f, ensure_ascii=False, indent=1)
print(len(A), "articles")
