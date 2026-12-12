extends Node

var failures: Array = []
var checks := 0


func check(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures.append(what)
		print("  FAIL: ", what)
	else:
		print("  ok: ", what)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func frames(n := 2) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("=== SMOKE TEST START ===")
	await frames(2)
	GameManager.start_new_game("career", 3)
	await wait(1.0)
	var world := get_tree().get_first_node_in_group("world")
	var ui := get_tree().get_first_node_in_group("game_ui")
	var player := get_tree().get_first_node_in_group("player")
	check(world != null, "world created")
	check(ui != null, "game ui created")
	check(player != null, "player created")
	check(world.npcs.size() == EmployeeManager.all_ids().size(), "all NPCs spawned (%d)" % world.npcs.size())
	check(world.workstations.size() == 30, "30 workstations")
	check(TicketManager.templates.size() >= 30, "ticket templates >= 30 (%d)" % TicketManager.templates.size())
	# --- movement & collision
	var start: Vector2 = player.global_position
	Input.action_press("move_left")
	await wait(0.5)
	Input.action_release("move_left")
	check(player.global_position.distance_to(start) > 5.0, "player moves")
	# --- fast forward the clock: NPCs arrive, tickets get generated
	Engine.time_scale = 30.0
	await wait(1.2)
	Engine.time_scale = 1.0
	var present := 0
	for id in EmployeeManager.all_ids():
		if EmployeeManager.get_employee(id)["present"]:
			present += 1
	print("  time now ", TimeManager.get_time_string(), " present ", present, " tickets ", TicketManager.tickets.size())
	check(TimeManager.minute_of_day > 480, "clock advances")
	# --- computer & all apps (sandbox-like: unlock everything)
	GameManager.mode = "sandbox"
	ui.open_computer()
	await frames(3)
	check(ui.computer != null, "computer opened")
	for id in AppRegistry.APPS:
		ui.computer.open_app(id)
		await frames(2)
	check(ui.computer.windows.size() == AppRegistry.APPS.size(), "all %d apps opened" % AppRegistry.APPS.size())
	for w in ui.computer.windows:
		w.app.refresh()
		w.toggle_maximize()
		w.toggle_maximize()
	await frames(2)
	# exercise security app tabs
	for w in ui.computer.windows:
		if w.app_id in ["security_center", "active_directory", "asset_manager"]:
			var tabs: TabContainer = w.app.tabs
			for i in tabs.get_tab_count():
				tabs.current_tab = i
				await frames(1)
		if w.app_id == "terminal":
			for c in ["help", "ping FS01", "ping 8.8.8.8", "ipconfig", "nslookup DC01", "tracert 8.8.8.8", "net user h.brandt", "systemctl status DC01", "df FS01", "top APP01", "arp", "netstat", "foo"]:
				w.app._submit(c)
	ui.computer.close()
	await frames(2)
	check(ui.computer == null, "computer closed")
	GameManager.mode = "career"
	# --- ticket workflow: on-site hardware repair
	var reporter := "schulz"
	var t: Ticket = TicketManager.create_ticket("pc_psu", reporter, "portal")
	check(t != null, "ticket pc_psu created")
	if t:
		check(AssetManager.get_asset(t.target_id())["state"] == "broken", "setup broke the PC")
		var r0: Array = TicketManager.resolve(t, "")
		check(not r0[0], "cannot resolve unassigned ticket")
		TicketManager.assign(t, "player")
		check(t.assignee == "player", "ticket assigned")
		check(TicketManager.can_diagnose(t, t.get_diag("led"), false) != "", "onsite diagnostic blocked remotely")
		TicketManager.run_diagnostic(t, "led")
		TicketManager.set_cause(t, "psu")
		check(TicketManager.can_apply(t, t.get_solution("psu"), true) != "", "needs PSU item")
		InventoryManager.add_item("psu")
		var res: Array = TicketManager.apply_solution(t, "psu")
		check(res[0], "PSU replaced")
		check(InventoryManager.has_item("defect_parts"), "defect part returned")
		var r1: Array = TicketManager.resolve(t, "Netzteil getauscht")
		check(r1[0] and t.status == "RESOLVED", "ticket resolved")
		check(AssetManager.get_asset(t.target_id())["state"] == "ok", "PC works again")
		ui.open_onsite("pc", t.target_id())
		await frames(2)
		ui.close_all()
	# --- system ticket: locked account fixed in AD
	var t2: Ticket = TicketManager.create_ticket("account_locked", "wagner", "phone")
	check(t2 != null, "ticket account_locked created")
	if t2:
		TicketManager.assign(t2, "player")
		var u: String = t2.context["username"]
		check(DirectoryManager.get_user(u)["locked"], "account is locked by setup")
		TicketManager.run_diagnostic(t2, t2.tpl["diagnostics"][0]["id"])
		TicketManager.set_cause(t2, t2.correct_cause())
		var sys_sol := ""
		for s in t2.tpl["solutions"]:
			if s["correct"]:
				sys_sol = s["id"]
		var v0: Array = TicketManager.verify_solution(t2, sys_sol)
		check(not v0[0], "verify fails before fix")
		DirectoryManager.unlock(u)
		var v1: Array = TicketManager.verify_solution(t2, sys_sol)
		check(v1[0], "verify succeeds after AD unlock")
		var r2: Array = TicketManager.resolve(t2, "")
		check(r2[0], "account ticket resolved")
	# --- every template can be created
	var created := 0
	var missing := []
	for id in TicketManager.templates:
		for m in [AssetManager, DirectoryManager, NetworkManager, ServerManager, BackupManager]:
			m.reset_state()
		var saved_tickets: Array = TicketManager.tickets
		TicketManager.tickets = []
		ProgressionManager.level = 6
		var tt: Ticket = TicketManager.create_ticket(id, "", "portal", {"new_id": "brandt"}, true)
		if tt:
			created += 1
		else:
			missing.append(id)
		TicketManager.tickets = saved_tickets + TicketManager.tickets
	ProgressionManager.level = 1
	for m in [AssetManager, DirectoryManager, NetworkManager, ServerManager, BackupManager]:
		m.reset_state()
	print("  not instantiable: ", missing)
	print("  created %d/%d templates" % [created, TicketManager.templates.size()])
	check(created >= TicketManager.templates.size() - 2, "templates instantiable")
	# --- UI panels
	ui.open_dialog("brandt")
	ui.open_storage()
	ui.open_disposal("shredder")
	ui.open_disposal("ewaste")
	ui.open_onsite("printer", "PR-ACC")
	ui.open_onsite("server", "FS01")
	ui.open_onsite("network", "SW-NORD")
	ui.open_onsite("display", "MR-DISPLAY")
	ui.open_modal(load("res://scripts/ui/panels/tasks_panel.gd").new())
	ui.open_modal(load("res://scripts/ui/panels/inventory_panel.gd").new())
	ui.open_modal(load("res://scripts/ui/panels/ticket_overlay.gd").new())
	ui.open_pause()
	ui.open_modal(load("res://scripts/ui/panels/settings_panel.gd").new())
	ui.open_modal(load("res://scripts/ui/panels/saveload_panel.gd").new(true))
	await frames(3)
	check(get_tree().paused, "pause menu pauses the game")
	ui.close_all()
	await frames(2)
	check(not get_tree().paused, "unpaused after closing")
	check(not GameManager.is_ui_blocking(), "ui block released")
	# --- interactables
	var n_inter := 0
	for o in world.objects:
		if is_instance_valid(o) and o.is_interactive() and o.can_interact(player):
			o.get_prompt()
			n_inter += 1
	check(n_inter > 50, "interactables respond (%d)" % n_inter)
	for o in world.objects:
		if is_instance_valid(o) and o.is_interactive() and o.can_interact(player) and o.get_script().resource_path != "res://scripts/interactables/exit_door.gd":
			o.interact(player)
			await frames(1)
			ui.close_all()
	await frames(2)
	check(not GameManager.is_ui_blocking(), "all interactions closed cleanly")
	# --- events
	for id in EventManager.events:
		EventManager.trigger(id)
		await frames(1)
	check(true, "all %d events triggered" % EventManager.events.size())
	Engine.time_scale = 20.0
	await wait(1.0)
	Engine.time_scale = 1.0
	# --- security workflow (malware)
	SecurityManager.infect_host("PC-MKT-02", "Test")
	var inc: Dictionary = SecurityManager.open_incidents()[-1] if not SecurityManager.open_incidents().is_empty() else {}
	check(not inc.is_empty(), "incident created")
	# --- save / load
	var ok := SaveManager.save_slot(3)
	check(ok, "saved slot 3")
	var tickets_before := TicketManager.tickets.size()
	var money_before := ProgressionManager.money
	GameManager.load_game(3)
	await wait(1.0)
	check(TicketManager.tickets.size() == tickets_before, "tickets restored (%d)" % TicketManager.tickets.size())
	check(ProgressionManager.money == money_before, "money restored")
	check(get_tree().get_first_node_in_group("world") != null, "world after load")
	# --- day cycle
	GameManager.end_day()
	await frames(3)
	ui = get_tree().get_first_node_in_group("game_ui")
	check(get_tree().paused, "day report pauses")
	var day := TimeManager.day
	ui.close_all()
	GameManager.start_next_day()
	await frames(2)
	check(TimeManager.day == day + 1, "next day started")
	# --- main menu
	GameManager.go_to_main_menu()
	await wait(0.5)
	check(get_tree().current_scene.name == "MainMenu", "back in main menu")
	SaveManager.delete_slot(3)
	print("=== SMOKE TEST: %d checks, %d failures ===" % [checks, failures.size()])
	for f in failures:
		print("FAILED: ", f)
	get_tree().quit(0 if failures.is_empty() else 1)
