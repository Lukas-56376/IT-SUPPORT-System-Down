class_name OSWindow
extends PanelContainer
## Draggable, resizable window of the virtual OS with minimize / maximize /
## close buttons.

signal focused(win: OSWindow)
signal closed(win: OSWindow)
signal minimized_changed(win: OSWindow)

var app: OSApp
var app_id := ""
var title_text := ""
var minimized := false
var maximized := false
var _restore_rect := Rect2()
var _dragging := false
var _resizing := false
var _drag_offset := Vector2.ZERO
var _t := 0.0
var desktop_rect := Rect2(0, 0, 1920, 1030)


func setup(p_app: OSApp, p_title: String, p_size: Vector2) -> void:
	app = p_app
	app_id = p_app.app_id
	title_text = p_title
	size = p_size
	custom_minimum_size = Vector2(520, 320)


func _ready() -> void:
	add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, UITheme.BORDER, 1, 6, 0, 0))
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := UI.vbox(0)
	add_child(v)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL_3, UITheme.PANEL_3, 0, 6, 10, 5))
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.gui_input.connect(_on_bar_input)
	v.add_child(bar)
	var hb := UI.hbox(8)
	bar.add_child(hb)
	var ic := UI.icon(AppRegistry.icon_path(app_id), 22)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)
	var tl := UI.label(title_text, 18)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tl)
	var sp := UI.spacer()
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(sp)
	for btn in [["–", minimize], ["□", toggle_maximize], ["✕", close]]:
		var b := UI.button(btn[0], btn[1])
		b.custom_minimum_size = Vector2(34, 26)
		hb.add_child(b)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(margin)
	app.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(app)
	var grip := ColorRect.new()
	grip.color = Color(UITheme.BORDER, 0.8)
	grip.custom_minimum_size = Vector2(14, 14)
	grip.size = Vector2(14, 14)
	grip.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	grip.gui_input.connect(_on_grip_input)
	grip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grip.top_level = false
	add_child(grip)
	grip.name = "Grip"
	gui_input.connect(_on_self_input)


func _on_self_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		focused.emit(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_SORT_CHILDREN:
		var g := get_node_or_null("Grip")
		if g:
			g.position = size - Vector2(14, 14)
			g.size = Vector2(14, 14)


func _process(delta: float) -> void:
	if minimized or not visible:
		return
	_t += delta
	if _t >= 1.0:
		_t = 0.0
		if app and app.is_inside_tree():
			app.refresh()


func _on_bar_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			focused.emit(self)
			if e.double_click:
				toggle_maximize()
				return
			_dragging = not maximized
			_drag_offset = get_global_mouse_position() - global_position
		else:
			_dragging = false
	elif e is InputEventMouseMotion and _dragging:
		var p := get_global_mouse_position() - _drag_offset
		p.x = clampf(p.x, desktop_rect.position.x - size.x + 120, desktop_rect.end.x - 120)
		p.y = clampf(p.y, desktop_rect.position.y, desktop_rect.end.y - 40)
		global_position = p


func _on_grip_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_resizing = e.pressed and not maximized
	elif e is InputEventMouseMotion and _resizing:
		var ns := get_global_mouse_position() - global_position
		size = Vector2(maxf(ns.x, custom_minimum_size.x), maxf(ns.y, custom_minimum_size.y))


func minimize() -> void:
	minimized = true
	visible = false
	minimized_changed.emit(self)


func restore() -> void:
	minimized = false
	visible = true
	focused.emit(self)
	minimized_changed.emit(self)


func toggle_maximize() -> void:
	if maximized:
		maximized = false
		position = _restore_rect.position
		size = _restore_rect.size
	else:
		maximized = true
		_restore_rect = Rect2(position, size)
		position = desktop_rect.position
		size = desktop_rect.size


func close() -> void:
	closed.emit(self)
	queue_free()
