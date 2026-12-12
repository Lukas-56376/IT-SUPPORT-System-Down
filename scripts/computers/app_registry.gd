class_name AppRegistry
extends RefCounted
## All applications of the virtual OS.

const APPS := {
	"ticketdesk": {"title": "TicketDesk", "script": "res://scripts/computers/apps/ticketdesk_app.gd", "size": Vector2(1500, 860)},
	"mail": {"title": "Mail Client", "script": "res://scripts/computers/apps/mail_app.gd", "size": Vector2(1300, 800)},
	"active_directory": {"title": "Active Directory", "script": "res://scripts/computers/apps/ad_app.gd", "size": Vector2(1350, 820)},
	"knowledge_base": {"title": "Knowledge Base", "script": "res://scripts/computers/apps/kb_app.gd", "size": Vector2(1150, 760)},
	"asset_manager": {"title": "Asset Manager", "script": "res://scripts/computers/apps/asset_app.gd", "size": Vector2(1300, 800)},
	"terminal": {"title": "Terminal", "script": "res://scripts/computers/apps/terminal_app.gd", "size": Vector2(1000, 640)},
	"server_manager": {"title": "Server Manager", "script": "res://scripts/computers/apps/server_app.gd", "size": Vector2(1450, 860)},
	"network_monitor": {"title": "Network Monitor", "script": "res://scripts/computers/apps/network_app.gd", "size": Vector2(1450, 860)},
	"backup_manager": {"title": "Backup Manager", "script": "res://scripts/computers/apps/backup_app.gd", "size": Vector2(1300, 800)},
	"security_center": {"title": "Security Center", "script": "res://scripts/computers/apps/security_app.gd", "size": Vector2(1550, 880)},
}


static func icon_path(id: String) -> String:
	return "res://assets/icons/app_%s.png" % id


static func create(id: String) -> OSApp:
	if not APPS.has(id):
		return null
	var app: OSApp = load(APPS[id]["script"]).new()
	app.app_id = id
	return app


static func unlocked(id: String) -> bool:
	return GameManager.mode == "sandbox" or ProgressionManager.has_app(id)
