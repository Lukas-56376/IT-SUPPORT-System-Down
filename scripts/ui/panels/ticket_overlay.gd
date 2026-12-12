extends Modal
## Quick ticket access (J) from anywhere in the office: the TicketDesk app
## in a modal, e.g. to work on-site tickets while walking around.

func _init() -> void:
	super("TicketDesk (Mobil)", Vector2(1500, 900))


func build() -> void:
	var app = load("res://scripts/computers/apps/ticketdesk_app.gd").new()
	app.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(app)
