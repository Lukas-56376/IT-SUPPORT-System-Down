class_name KB
extends RefCounted
## Knowledge Base articles (data/kb/articles.json).

static var _articles: Array = []


static func all() -> Array:
	if _articles.is_empty():
		_articles = DataLoader.load_json("res://data/kb/articles.json")
	return _articles


static func get_article(id: String) -> Dictionary:
	for a in all():
		if a["id"] == id:
			return a
	return {}


static func search(text: String) -> Array:
	var s := text.to_lower().strip_edges()
	if s == "":
		return all()
	return all().filter(func(a): return s in (a["title"] + " " + a["tags"] + " " + a["category"] + " " + a["body"]).to_lower())
