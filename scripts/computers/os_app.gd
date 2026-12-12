class_name OSApp
extends VBoxContainer
## Base class for applications of the virtual operating system.
## build() is called once, refresh() about once per second while visible.

var os: Node = null          # OSDesktop (null when shown outside the OS)
var app_id := ""


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	build()


func build() -> void:
	pass


func refresh() -> void:
	pass


## Optional argument passed when opened from another app (e.g. KB article id).
func open_with(_arg: Variant) -> void:
	pass


func open_app(id: String, arg: Variant = null) -> void:
	if os:
		os.open_app(id, arg)
	elif id == "knowledge_base" and arg is String:
		var a := KB.get_article(arg)
		var ui := get_tree().get_first_node_in_group("game_ui")
		if ui and not a.is_empty():
			ui.open_info(a["title"], a["body"])


## Small helper: colored status message label that apps reuse.
func status_label() -> RichTextLabel:
	var r := UI.rich("", 16)
	return r


static func result_bb(err: String, ok_text: String) -> String:
	if err == "":
		AudioManager.play("success", -10.0)
		return "[color=#3ecf7a]✔ %s[/color]" % ok_text
	AudioManager.play("error", -10.0)
	return "[color=#ff5a5a]✘ %s[/color]" % err


## Two-column split helper: returns [hsplit, left_vbox, right_vbox].
static func split(left_min := 420) -> Array:
	var hs := HSplitContainer.new()
	hs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l := UI.vbox(6)
	l.custom_minimum_size.x = left_min
	var r := UI.vbox(8)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hs.add_child(l)
	hs.add_child(r)
	return [hs, l, r]
