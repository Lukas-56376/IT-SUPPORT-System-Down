class_name UI
extends RefCounted
## Small helpers to build consistent UI from code.


static func label(text: String, size := 18, color := UITheme.TEXT, mono := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if mono:
		UITheme.get_theme()
		l.add_theme_font_override("font", UITheme.font_mono)
	return l


static func wrap_label(text: String, size := 17, color := UITheme.TEXT) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func rich(bbcode: String, size := 17) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = bbcode
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("mono_font_size", size + 4)
	r.add_theme_font_size_override("bold_font_size", size)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r


static func button(text: String, callback: Callable = Callable(), min_w := 0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if min_w > 0:
		b.custom_minimum_size.x = min_w
	if callback.is_valid():
		b.pressed.connect(callback)
	b.pressed.connect(func(): AudioManager.play("click", -10.0))
	return b


static func accent_button(text: String, callback: Callable = Callable(), color := UITheme.ACCENT_2) -> Button:
	var b := button(text, callback)
	b.add_theme_stylebox_override("normal", UITheme.box(color, color.lightened(0.3), 1, 4, 12, 6))
	b.add_theme_stylebox_override("hover", UITheme.box(color.lightened(0.15), Color.WHITE, 1, 4, 12, 6))
	return b


static func hbox(sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func panel(bg := UITheme.PANEL, border := UITheme.BORDER, margin := 10) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(bg, border, 1, 6, margin, margin))
	return p


static func spacer(h := true) -> Control:
	var c := Control.new()
	if h:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func sep() -> HSeparator:
	var s := HSeparator.new()
	s.add_theme_stylebox_override("separator", UITheme.box(UITheme.BORDER, UITheme.BORDER, 0, 0))
	s.add_theme_constant_override("separation", 6)
	return s


static func scroll(content: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(content)
	return s


static func line_edit(placeholder := "", text := "") -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text = text
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return e


static func option(items: Array, selected := 0) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for i in items:
		o.add_item(str(i))
	if items.size() > 0:
		o.select(clampi(selected, 0, items.size() - 1))
	return o


static func badge(text: String, color: Color, size := 14) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(color.darkened(0.55), color, 1, 3, 6, 1))
	var l := label(text, size, color.lightened(0.25))
	p.add_child(l)
	return p


static func bar(value: float, max_value := 100.0, color := UITheme.ACCENT, height := 14) -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = max_value
	b.value = value
	b.show_percentage = false
	b.custom_minimum_size.y = height
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_stylebox_override("fill", UITheme.box(color, color, 0, 3))
	return b


static func load_color(pct: float) -> Color:
	if pct >= 90: return UITheme.ERROR
	if pct >= 75: return UITheme.WARN
	return UITheme.OK


static func icon(path: String, size := 32) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(path)
	t.custom_minimum_size = Vector2(size, size)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return t


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


static func time_str(abs_min: int) -> String:
	return TimeManager.format_abs(abs_min)
