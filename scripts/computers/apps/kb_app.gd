extends OSApp
## Knowledge Base: searchable troubleshooting articles.

var search: LineEdit
var list_box: VBoxContainer
var article: VBoxContainer
var current := ""


func build() -> void:
	search = UI.line_edit("Artikel durchsuchen …")
	search.text_changed.connect(func(_t): _fill())
	add_child(search)
	var parts := split(360)
	add_child(parts[0])
	list_box = UI.vbox(2)
	parts[1].add_child(UI.scroll(list_box))
	article = UI.vbox(8)
	parts[2].add_child(UI.scroll(article))
	_fill()
	_show()


func open_with(arg: Variant) -> void:
	if arg is String:
		current = arg
		_show()


func _fill() -> void:
	UI.clear(list_box)
	var last_cat := ""
	var arts := KB.search(search.text).duplicate()
	arts.sort_custom(func(a, b): return a["category"] + a["title"] < b["category"] + b["title"])
	for a in arts:
		if a["category"] != last_cat:
			last_cat = a["category"]
			list_box.add_child(UI.label(last_cat, 15, UITheme.ACCENT))
		var b := UI.button(a["title"])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var id: String = a["id"]
		b.pressed.connect(func():
			current = id
			_show())
		list_box.add_child(b)


func _show() -> void:
	UI.clear(article)
	var a := KB.get_article(current)
	if a.is_empty():
		article.add_child(UI.label("Knowledge Base der IT-Abteilung", 24))
		article.add_child(UI.wrap_label("Wähle links einen Artikel. Aus Tickets gelangst du über 'KB-Artikel' direkt zur passenden Anleitung. %d Artikel verfügbar." % KB.all().size(), 17, UITheme.TEXT_DIM))
		return
	article.add_child(UI.label(a["title"], 26))
	article.add_child(UI.label("Kategorie: %s" % a["category"], 15, UITheme.TEXT_DIM))
	article.add_child(UI.sep())
	article.add_child(UI.rich(a["body"], 18))
