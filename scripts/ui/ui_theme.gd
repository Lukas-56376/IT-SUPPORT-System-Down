class_name UITheme
extends RefCounted
## Central dark "technical dashboard" theme and colour palette. Built once in
## code so every UI (menus, HUD, virtual OS apps) shares the same look.

const BG := Color("12151d")
const PANEL := Color("1b2030")
const PANEL_2 := Color("232a3d")
const PANEL_3 := Color("2c3550")
const BORDER := Color("3a4562")
const TEXT := Color("e6e9ef")
const TEXT_DIM := Color("9aa3b8")
const ACCENT := Color("3ea6ff")
const ACCENT_2 := Color("2f7fd0")
const OK := Color("3ecf7a")
const WARN := Color("ffc94a")
const ERROR := Color("ff5a5a")
const CRIT := Color("ff3a6a")
const PURPLE := Color("a77aff")

const PRIORITY_COLORS := {"LOW": Color("7f8ca8"), "MEDIUM": Color("3ea6ff"), "HIGH": Color("ffb03a"), "CRITICAL": Color("ff4a5a")}
const STATUS_COLORS := {"OPEN": Color("3ea6ff"), "IN PROGRESS": Color("a77aff"), "WAITING": Color("ffc94a"),
	"ESCALATED": Color("ff8a3a"), "RESOLVED": Color("3ecf7a"), "CLOSED": Color("6b7590")}

static var _theme: Theme
static var font_main: Font
static var font_mono: Font
static var font_bold: Font


static func get_theme() -> Theme:
	if _theme:
		return _theme
	font_main = _comic_font(false)
	font_bold = _comic_font(true)
	font_mono = _mono_font()
	var t := Theme.new()
	t.default_font = font_main
	t.default_font_size = 18
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color("5d6680"))
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_stylebox("normal", "Button", box(PANEL_3, BORDER, 1, 4, 10, 6))
	t.set_stylebox("hover", "Button", box(Color("37446a"), ACCENT, 1, 4, 10, 6))
	t.set_stylebox("pressed", "Button", box(ACCENT_2, ACCENT, 1, 4, 10, 6))
	t.set_stylebox("disabled", "Button", box(Color("1e2436"), Color("2a3148"), 1, 4, 10, 6))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), ACCENT, 1, 4, 10, 6))
	t.set_stylebox("panel", "Panel", box(PANEL, BORDER, 1, 6))
	t.set_stylebox("panel", "PanelContainer", box(PANEL, BORDER, 1, 6, 10, 10))
	var le_normal := box(Color("0f121a"), BORDER, 1, 4, 8, 5)
	t.set_stylebox("normal", "LineEdit", le_normal)
	t.set_stylebox("focus", "LineEdit", box(Color("0f121a"), ACCENT, 1, 4, 8, 5))
	t.set_stylebox("read_only", "LineEdit", box(Color("161a24"), BORDER, 1, 4, 8, 5))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color("5d6680"))
	t.set_stylebox("normal", "TextEdit", le_normal)
	t.set_stylebox("focus", "TextEdit", box(Color("0f121a"), ACCENT, 1, 4, 8, 5))
	t.set_color("font_color", "TextEdit", TEXT)
	t.set_stylebox("normal", "OptionButton", box(PANEL_3, BORDER, 1, 4, 10, 6))
	t.set_stylebox("hover", "OptionButton", box(Color("37446a"), ACCENT, 1, 4, 10, 6))
	t.set_stylebox("pressed", "OptionButton", box(ACCENT_2, ACCENT, 1, 4, 10, 6))
	t.set_stylebox("focus", "OptionButton", box(Color(0, 0, 0, 0), ACCENT, 1, 4, 10, 6))
	t.set_stylebox("disabled", "OptionButton", box(Color("1e2436"), Color("2a3148"), 1, 4, 10, 6))
	t.set_color("font_color", "OptionButton", TEXT)
	t.set_stylebox("panel", "PopupMenu", box(PANEL_2, BORDER, 1, 4, 6, 6))
	t.set_stylebox("hover", "PopupMenu", box(ACCENT_2, ACCENT_2, 0, 3))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_stylebox("panel", "TabContainer", box(PANEL, BORDER, 1, 0, 8, 8))
	t.set_stylebox("tab_selected", "TabContainer", box(PANEL_3, ACCENT, 0, 0, 12, 6))
	t.set_stylebox("tab_unselected", "TabContainer", box(PANEL_2, BORDER, 0, 0, 12, 6))
	t.set_stylebox("tab_hovered", "TabContainer", box(Color("2f3a58"), BORDER, 0, 0, 12, 6))
	t.set_color("font_selected_color", "TabContainer", Color.WHITE)
	t.set_color("font_unselected_color", "TabContainer", TEXT_DIM)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	t.set_stylebox("panel", "ItemList", box(Color("0f121a"), BORDER, 1, 4, 4, 4))
	t.set_stylebox("selected", "ItemList", box(ACCENT_2, ACCENT_2, 0, 2))
	t.set_stylebox("selected_focus", "ItemList", box(ACCENT_2, ACCENT, 1, 2))
	t.set_stylebox("hovered", "ItemList", box(Color("26304a"), Color("26304a"), 0, 2))
	t.set_stylebox("focus", "ItemList", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0))
	t.set_color("font_color", "ItemList", TEXT)
	t.set_color("font_selected_color", "ItemList", Color.WHITE)
	t.set_constant("v_separation", "ItemList", 6)
	t.set_stylebox("background", "ProgressBar", box(Color("0f121a"), BORDER, 1, 3))
	t.set_stylebox("fill", "ProgressBar", box(ACCENT, ACCENT, 0, 3))
	t.set_color("font_color", "ProgressBar", TEXT)
	t.set_stylebox("slider", "HSlider", box(Color("0f121a"), BORDER, 1, 3, 0, 3))
	t.set_stylebox("grabber_area", "HSlider", box(ACCENT_2, ACCENT_2, 0, 3, 0, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT, ACCENT, 0, 3, 0, 3))
	t.set_stylebox("panel", "Tree", box(Color("0f121a"), BORDER, 1, 4))
	t.set_color("font_color", "Tree", TEXT)
	t.set_color("font_selected_color", "Tree", Color.WHITE)
	t.set_stylebox("selected", "Tree", box(ACCENT_2, ACCENT_2, 0, 2))
	t.set_stylebox("selected_focus", "Tree", box(ACCENT_2, ACCENT, 1, 2))
	t.set_stylebox("focus", "Tree", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("title_button_normal", "Tree", box(PANEL_3, BORDER, 1, 0, 6, 4))
	t.set_stylebox("title_button_hover", "Tree", box(PANEL_3, ACCENT, 1, 0, 6, 4))
	t.set_stylebox("title_button_pressed", "Tree", box(PANEL_3, ACCENT, 1, 0, 6, 4))
	t.set_color("title_button_color", "Tree", TEXT)
	t.set_constant("v_separation", "Tree", 6)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("normal_font", "RichTextLabel", font_main)
	t.set_font("mono_font", "RichTextLabel", font_mono)
	t.set_font("bold_font", "RichTextLabel", font_bold)
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_color", "CheckButton", TEXT)
	t.set_stylebox("panel", "TooltipPanel", box(PANEL_2, ACCENT, 1, 4, 8, 6))
	t.set_color("font_color", "TooltipLabel", TEXT)
	var scroll := box(Color("151a26"), Color("151a26"), 0, 4)
	t.set_stylebox("scroll", "VScrollBar", scroll)
	t.set_stylebox("grabber", "VScrollBar", box(PANEL_3, PANEL_3, 0, 4))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(ACCENT_2, ACCENT_2, 0, 4))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(ACCENT, ACCENT, 0, 4))
	t.set_stylebox("scroll", "HScrollBar", scroll)
	t.set_stylebox("grabber", "HScrollBar", box(PANEL_3, PANEL_3, 0, 4))
	_theme = t
	return t


static func box(bg: Color, border: Color, bw := 1, radius := 4, mh := 0, mv := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = mh
	s.content_margin_right = mh
	s.content_margin_top = mv
	s.content_margin_bottom = mv
	return s


static func severity_color(sev: String) -> Color:
	match sev:
		"LOW", "INFO": return Color("7f8ca8")
		"MEDIUM", "WARN", "WARNING": return WARN
		"HIGH", "ERROR": return Color("ff8a3a")
		"CRITICAL", "CRIT": return CRIT
	return TEXT


## Comic Sans MS when the system has it (Windows), otherwise the bundled,
## look-alike Comic Neue (SIL OFL) so the game reads the same everywhere.
static func _comic_font(bold: bool) -> Font:
	var weight := 700 if bold else 400
	var path := OS.get_system_font_path("Comic Sans MS", weight)
	if path != "" and FileAccess.file_exists(path):
		var f := FontFile.new()
		if f.load_dynamic_font(path) == Error.OK:
			f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
			f.fallbacks = [_bundled_comic(bold)]
			return f
	return _bundled_comic(bold)


static func _bundled_comic(bold: bool) -> Font:
	return load("res://assets/fonts/ComicNeue-Bold.ttf" if bold else "res://assets/fonts/ComicNeue-Regular.ttf")


## Readable monospace system font for the terminal (Consolas on Windows).
static func _mono_font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Menlo", "DejaVu Sans Mono", "Liberation Mono", "Courier New", "monospace"])
	f.fallbacks = [_bundled_comic(false)]
	return f
