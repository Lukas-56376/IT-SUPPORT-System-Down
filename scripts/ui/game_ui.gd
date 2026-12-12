class_name GameUI
extends CanvasLayer
## In-game user interface root: HUD, notifications, interaction prompt and
## the modal stack (computer, on-site service, dialogs, menus, reports).
## World objects call the open_* methods through the "game_ui" group.

const HUD_SCRIPT := preload("res://scripts/ui/hud.gd")

var hud: Control
var modal_root: Control
var modals: Array = []
var computer: Control = null


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("game_ui")
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UITheme.get_theme()
	add_child(root)
	hud = HUD_SCRIPT.new()
	root.add_child(hud)
	modal_root = Control.new()
	modal_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(modal_root)
	GameManager.day_report_ready.connect(_on_day_report)
	ProgressionManager.level_up.connect(_on_level_up)


# --------------------------------------------------------------------------
# Modal stack
# --------------------------------------------------------------------------
func open_modal(m: Control) -> Control:
	modal_root.add_child(m)
	modals.append(m)
	GameManager.push_ui()
	if m.get("pauses_game"):
		get_tree().paused = true
	m.tree_exited.connect(_on_modal_closed.bind(m))
	return m


func _on_modal_closed(m: Control) -> void:
	if not m in modals:
		return
	modals.erase(m)
	if m == computer:
		computer = null
	GameManager.pop_ui()
	var still_paused := false
	for o in modals:
		if is_instance_valid(o) and o.get("pauses_game"):
			still_paused = true
	if not still_paused and get_tree():
		get_tree().paused = false


func top_modal() -> Control:
	for i in range(modals.size() - 1, -1, -1):
		if is_instance_valid(modals[i]) and not modals[i].is_queued_for_deletion():
			return modals[i]
	return null


func has_modal_of(script: Script) -> bool:
	for m in modals:
		if is_instance_valid(m) and m.get_script() == script:
			return true
	return false


func close_all() -> void:
	for m in modals.duplicate():
		if is_instance_valid(m):
			m.close()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		var top := top_modal()
		if top:
			if top.has_method("handle_escape"):
				top.handle_escape()
			elif top.get("closable"):
				top.close()
		else:
			open_pause()
		return
	var top2 := top_modal()
	if event.is_action_pressed("tasks"):
		get_viewport().set_input_as_handled()
		_toggle(preload("res://scripts/ui/panels/tasks_panel.gd"), top2)
	elif event.is_action_pressed("inventory"):
		get_viewport().set_input_as_handled()
		_toggle(preload("res://scripts/ui/panels/inventory_panel.gd"), top2)
	elif event.is_action_pressed("tickets"):
		if top2 and top2 == computer:
			return
		get_viewport().set_input_as_handled()
		_toggle(preload("res://scripts/ui/panels/ticket_overlay.gd"), top2)


func _toggle(script: Script, top: Control) -> void:
	if top and top.get_script() == script:
		top.close()
		return
	if top != null:
		return
	open_modal(script.new())


# --------------------------------------------------------------------------
# Public API used by world objects / NPCs
# --------------------------------------------------------------------------
func open_computer(start_app := "") -> void:
	if computer and is_instance_valid(computer):
		return
	computer = preload("res://scripts/computers/os_desktop.gd").new()
	open_modal(computer)
	if start_app != "":
		computer.call_deferred("open_app", start_app)


func open_onsite(kind: String, id: String) -> void:
	open_modal(preload("res://scripts/ui/panels/onsite_panel.gd").new(kind, id))


func open_dialog(emp_id: String) -> void:
	open_modal(preload("res://scripts/ui/panels/dialog_panel.gd").new(emp_id))


func open_storage() -> void:
	open_modal(preload("res://scripts/ui/panels/storage_panel.gd").new())


func open_disposal(method: String) -> void:
	open_modal(preload("res://scripts/ui/panels/disposal_panel.gd").new(method))


func open_info(p_title: String, bbcode: String) -> void:
	open_modal(InfoModal.new(p_title, bbcode))


func confirm(p_title: String, text: String, on_yes: Callable) -> void:
	open_modal(ConfirmModal.new(p_title, text, on_yes))


func open_pause() -> void:
	open_modal(preload("res://scripts/ui/panels/pause_menu.gd").new())


func _on_day_report(report: Dictionary) -> void:
	close_all()
	open_modal(preload("res://scripts/ui/panels/day_report_panel.gd").new(report))


func _on_level_up(level: int, level_title: String) -> void:
	var lv := ProgressionManager.get_level_data(level)
	var txt := "[center][font_size=28][color=#ffc94a]Beförderung![/color][/font_size]\n\nDu bist jetzt [b]%s[/b] (Level %d).[/center]\n\n" % [level_title, level]
	if lv:
		txt += lv.unlock_text
	open_info("Karriere", txt)


# --------------------------------------------------------------------------
class InfoModal extends Modal:
	var text := ""

	func _init(p_title: String, p_text: String) -> void:
		super(p_title, Vector2(640, 0))
		text = p_text

	func build() -> void:
		var r := UI.rich(text, 18)
		r.custom_minimum_size.x = 600
		body.add_child(r)
		var hb := UI.hbox()
		hb.add_child(UI.spacer())
		hb.add_child(UI.accent_button("OK", close))
		body.add_child(hb)


class ConfirmModal extends Modal:
	var text := ""
	var on_yes: Callable

	func _init(p_title: String, p_text: String, p_yes: Callable) -> void:
		super(p_title, Vector2(560, 0))
		text = p_text
		on_yes = p_yes

	func build() -> void:
		body.add_child(UI.wrap_label(text, 18))
		var hb := UI.hbox()
		hb.add_child(UI.spacer())
		hb.add_child(UI.button("Abbrechen", close))
		hb.add_child(UI.accent_button("Bestätigen", _yes))
		body.add_child(hb)

	func _yes() -> void:
		close()
		on_yes.call()
