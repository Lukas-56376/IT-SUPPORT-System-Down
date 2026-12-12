extends Control
## Virtual operating system "NordOS" on the player's workstation: desktop
## icons, window manager, taskbar with start menu, tray status, clock and
## notifications. Opened as a modal by GameUI; ESC / "Abmelden" closes it.

const TASKBAR_H := 50

var closable := true
var pauses_game := false
var desktop: Control
var windows_layer: Control
var taskbar_buttons: HBoxContainer
var tray: HBoxContainer
var clock_label: Label
var start_menu: PanelContainer
var notif_box: VBoxContainer
var windows: Array = []
var _t := 0.0
var _boot: ColorRect


signal closed


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var wp := TextureRect.new()
	wp.texture = load("res://assets/ui/wallpaper.png")
	wp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	wp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(wp)
	desktop = Control.new()
	desktop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desktop.offset_bottom = -TASKBAR_H
	desktop.mouse_filter = Control.MOUSE_FILTER_PASS
	desktop.gui_input.connect(_on_desktop_input)
	add_child(desktop)
	_build_icons()
	windows_layer = Control.new()
	windows_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	windows_layer.offset_bottom = -TASKBAR_H
	windows_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(windows_layer)
	_build_taskbar()
	notif_box = UI.vbox(6)
	notif_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(notif_box)
	_build_start_menu()
	GameManager.notification_posted.connect(_on_notification)
	_boot_animation()
	AudioManager.play("boot", -8.0)


func _boot_animation() -> void:
	_boot = ColorRect.new()
	_boot.color = Color("0b0e14")
	_boot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var l := UI.label("NordOS · Anmeldung als %s" % "admin.it", 30, UITheme.ACCENT, true)
	c.add_child(l)
	_boot.add_child(c)
	add_child(_boot)
	var tw := create_tween()
	tw.tween_interval(0.45)
	tw.tween_property(_boot, "modulate:a", 0.0, 0.35)
	tw.tween_callback(_boot.queue_free)


# --------------------------------------------------------------------------
# Desktop
# --------------------------------------------------------------------------
func _build_icons() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.position = Vector2(24, 24)
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 14)
	desktop.add_child(grid)
	for id in AppRegistry.APPS:
		grid.add_child(_icon_button(id))


func _icon_button(id: String) -> Control:
	var unlocked := AppRegistry.unlocked(id)
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(118, 104)
	b.tooltip_text = AppRegistry.APPS[id]["title"] if unlocked else "Gesperrt - ab Level %d (%s)" % [ProgressionManager.app_unlock_level(id), ProgressionManager.get_title(ProgressionManager.app_unlock_level(id))]
	var v := UI.vbox(4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var ic := UI.icon(AppRegistry.icon_path(id), 52)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not unlocked:
		ic.modulate = Color(0.4, 0.4, 0.45)
	v.add_child(ic)
	var l := UI.label(AppRegistry.APPS[id]["title"] if unlocked else "🔒 Level %d" % ProgressionManager.app_unlock_level(id), 15)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_shadow_color", Color.BLACK)
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	b.add_child(v)
	b.pressed.connect(func(): open_app(id))
	return b


func _on_desktop_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		start_menu.visible = false


# --------------------------------------------------------------------------
# Taskbar & start menu
# --------------------------------------------------------------------------
func _build_taskbar() -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UITheme.box(Color("0d1017"), UITheme.BORDER, 1, 0, 8, 4))
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -TASKBAR_H
	add_child(bar)
	var hb := UI.hbox(8)
	bar.add_child(hb)
	var start := UI.accent_button("⊞ Start", func(): start_menu.visible = not start_menu.visible)
	start.custom_minimum_size = Vector2(110, 40)
	hb.add_child(start)
	taskbar_buttons = UI.hbox(6)
	taskbar_buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(taskbar_buttons)
	tray = UI.hbox(10)
	hb.add_child(tray)
	clock_label = UI.label("", 22, UITheme.TEXT, true)
	hb.add_child(clock_label)
	hb.add_child(UI.button("Abmelden", close))


func _build_start_menu() -> void:
	start_menu = PanelContainer.new()
	start_menu.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, UITheme.ACCENT_2, 1, 6, 12, 12))
	start_menu.visible = false
	add_child(start_menu)
	var v := UI.vbox(4)
	start_menu.add_child(v)
	v.add_child(UI.label("NordOS · %s" % ProgressionManager.get_title(), 18, UITheme.ACCENT))
	v.add_child(UI.sep())
	for id in AppRegistry.APPS:
		var r := UI.button("  " + AppRegistry.APPS[id]["title"] + ("" if AppRegistry.unlocked(id) else "  🔒"), func():
			start_menu.visible = false
			open_app(id))
		r.icon = load(AppRegistry.icon_path(id))
		r.expand_icon = false
		r.alignment = HORIZONTAL_ALIGNMENT_LEFT
		r.custom_minimum_size = Vector2(320, 40)
		v.add_child(r)
	v.add_child(UI.sep())
	v.add_child(UI.button("Abmelden (zurück ins Büro)", close))
	start_menu.reset_size()


func _process(delta: float) -> void:
	clock_label.text = "%s  %s" % [TimeManager.get_weekday_name().substr(0, 2), TimeManager.get_time_string()]
	var vs := get_viewport_rect().size
	start_menu.position = Vector2(8, vs.y - TASKBAR_H - start_menu.size.y - 6)
	notif_box.position = Vector2(vs.x - 460, vs.y - TASKBAR_H - notif_box.size.y - 10)
	_t += delta
	if _t > 1.0:
		_t = 0.0
		_refresh_tray()


func _refresh_tray() -> void:
	UI.clear(tray)
	var net_ok := NetworkManager.internet_ok()
	tray.add_child(UI.badge("NET" if net_ok else "NET ✘", UITheme.OK if net_ok else UITheme.ERROR, 14))
	var bad := 0
	for id in ServerManager.order:
		if ServerManager.health(id) in ["critical", "offline"]:
			bad += 1
	tray.add_child(UI.badge("SRV %s" % ("ok" if bad == 0 else "%d ✘" % bad), UITheme.OK if bad == 0 else UITheme.ERROR, 14))
	var unread := MailManager.unread_count()
	if unread > 0:
		tray.add_child(UI.badge("✉ %d" % unread, UITheme.ACCENT, 14))
	var mine := TicketManager.get_player_tickets().size()
	tray.add_child(UI.badge("Tickets %d" % mine, UITheme.PURPLE, 14))
	if not TicketManager.pending_call.is_empty():
		tray.add_child(UI.badge("☎ Anruf!", UITheme.WARN, 14))
	for w in windows:
		if is_instance_valid(w):
			var b: Button = w.get_meta("task_button")
			if b:
				b.modulate = Color(0.7, 0.7, 0.7) if w.minimized else Color.WHITE


# --------------------------------------------------------------------------
# Window management
# --------------------------------------------------------------------------
func open_app(id: String, arg: Variant = null) -> void:
	if not AppRegistry.APPS.has(id):
		return
	if not AppRegistry.unlocked(id):
		var lv := ProgressionManager.app_unlock_level(id)
		_on_notification("%s ist ab Level %d (%s) verfügbar." % [AppRegistry.APPS[id]["title"], lv, ProgressionManager.get_title(lv)], "warning")
		AudioManager.play("error", -8.0)
		return
	for w in windows:
		if is_instance_valid(w) and w.app_id == id:
			if w.minimized:
				w.restore()
			_focus(w)
			if arg != null:
				w.app.open_with(arg)
			return
	var app := AppRegistry.create(id)
	app.os = self
	var win := OSWindow.new()
	var sz: Vector2 = AppRegistry.APPS[id]["size"]
	var area := get_viewport_rect().size - Vector2(0, TASKBAR_H)
	sz = Vector2(minf(sz.x, area.x - 40), minf(sz.y, area.y - 30))
	win.setup(app, AppRegistry.APPS[id]["title"], sz)
	win.desktop_rect = Rect2(Vector2.ZERO, area)
	var n := windows.size()
	win.position = Vector2(clampf((area.x - sz.x) / 2.0 + n * 26 - 40, 0, area.x - sz.x), clampf((area.y - sz.y) / 2.0 + n * 22 - 20, 0, area.y - sz.y))
	windows_layer.add_child(win)
	win.size = sz
	windows.append(win)
	win.focused.connect(_focus)
	win.closed.connect(_on_window_closed)
	var tb := UI.button(" " + AppRegistry.APPS[id]["title"], func(): _taskbar_click(win))
	tb.icon = load(AppRegistry.icon_path(id))
	tb.custom_minimum_size = Vector2(200, 40)
	tb.clip_text = true
	taskbar_buttons.add_child(tb)
	win.set_meta("task_button", tb)
	if arg != null:
		app.call_deferred("open_with", arg)
	if id == "mail":
		pass
	_focus(win)


func _taskbar_click(win: OSWindow) -> void:
	if not is_instance_valid(win):
		return
	if win.minimized:
		win.restore()
	elif windows_layer.get_child(windows_layer.get_child_count() - 1) == win:
		win.minimize()
	else:
		_focus(win)


func _focus(win: OSWindow) -> void:
	if is_instance_valid(win):
		windows_layer.move_child(win, windows_layer.get_child_count() - 1)
		start_menu.visible = false


func _on_window_closed(win: OSWindow) -> void:
	windows.erase(win)
	var tb: Button = win.get_meta("task_button")
	if tb:
		tb.queue_free()


# --------------------------------------------------------------------------
func _on_notification(text: String, kind: String) -> void:
	if not is_inside_tree():
		return
	var color := UITheme.ACCENT
	match kind:
		"success": color = UITheme.OK
		"warning": color = UITheme.WARN
		"error", "event", "alert": color = UITheme.ERROR
		"ticket": color = UITheme.PURPLE
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.PANEL_2, 0.97), color, 2, 6, 12, 8))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UI.wrap_label(text, 16)
	l.custom_minimum_size.x = 420
	p.add_child(l)
	notif_box.add_child(p)
	while notif_box.get_child_count() > 5:
		var old := notif_box.get_child(0)
		notif_box.remove_child(old)
		old.queue_free()
	var tw := p.create_tween()
	tw.tween_interval(5.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)


func handle_escape() -> void:
	if start_menu.visible:
		start_menu.visible = false
	else:
		close()


func close() -> void:
	if not is_inside_tree():
		return
	AudioManager.play("click", -8.0)
	closed.emit()
	queue_free()
