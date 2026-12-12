class_name Modal
extends Control
## Centered modal window with dimmed backdrop, title bar and close button.
## Subclasses override build() to fill `body`, and optionally refresh(),
## which is called every `refresh_interval` seconds while open.

signal closed

var title := ""
var panel: PanelContainer
var body: VBoxContainer
var title_label: Label
var closable := true
var pauses_game := false
var refresh_interval := 0.0
var window_size := Vector2(900, 640)
var _t := 0.0


func _init(p_title := "", p_size := Vector2(900, 640)) -> void:
	title = p_title
	window_size = p_size


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, UITheme.ACCENT_2, 2, 8, 0, 0))
	panel.custom_minimum_size = window_size
	center.add_child(panel)
	var outer := UI.vbox(0)
	panel.add_child(outer)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL_3, UITheme.PANEL_3, 0, 6, 14, 8))
	outer.add_child(bar)
	var hb := UI.hbox()
	bar.add_child(hb)
	title_label = UI.label(title, 22, UITheme.TEXT)
	hb.add_child(title_label)
	hb.add_child(UI.spacer())
	if closable:
		var x := UI.button("✕", close)
		x.custom_minimum_size = Vector2(36, 30)
		hb.add_child(x)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(margin)
	body = UI.vbox(10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(body)
	build()


func build() -> void:
	pass


func refresh() -> void:
	pass


func rebuild() -> void:
	UI.clear(body)
	build()


func _process(delta: float) -> void:
	if refresh_interval > 0.0:
		_t += delta
		if _t >= refresh_interval:
			_t = 0.0
			refresh()


func close() -> void:
	if not is_inside_tree():
		return
	closed.emit()
	queue_free()
