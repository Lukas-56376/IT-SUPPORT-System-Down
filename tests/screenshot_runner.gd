extends Node
## Dev tool: renders screenshots of key screens into user://shots.
## Run (with a display): godot --path . res://tests/screenshot_test.tscn

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("user://shots")
	img.save_png("user://shots/%s.png" % name)
	print("shot ", ProjectSettings.globalize_path("user://shots/%s.png" % name))


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")
	await wait(0.8)
	await shot("01_menu")
	GameManager.start_new_game("career", 3)
	await wait(0.8)
	Engine.time_scale = 30.0
	await wait(1.5)
	Engine.time_scale = 1.0
	TicketManager.generate_random_ticket()
	TicketManager.generate_random_ticket()
	TicketManager.generate_random_ticket()
	await wait(0.6)
	await shot("02_it_room")
	var w := get_tree().get_first_node_in_group("world")
	w.player.camera.zoom = Vector2(1.2, 1.2)
	await wait(0.6)
	await shot("03_overview")
	w.player.camera.zoom = Vector2(3, 3)
	w.player.global_position = WorldGrid.to_pos(Vector2i(10, 46))
	GameManager.mode = "sandbox"
	await wait(0.8)
	await shot("04_server_room")
	var ui := get_tree().get_first_node_in_group("game_ui")
	ui.open_computer("ticketdesk")
	await wait(1.2)
	var app = ui.computer.windows[0].app
	app.selected_id = TicketManager.tickets[0].id
	TicketManager.assign(TicketManager.tickets[0], "player")
	app._show_detail()
	await wait(0.5)
	await shot("05_ticketdesk")
	ui.computer.open_app("network_monitor")
	await wait(0.6)
	await shot("06_network")
	ui.computer.open_app("security_center")
	await wait(0.6)
	await shot("07_security")
	ui.close_all()
	ui.open_dialog("brandt")
	await wait(0.4)
	await shot("08_dialog")
	ui.close_all()
	SaveManager.delete_slot(3)
	get_tree().quit()
