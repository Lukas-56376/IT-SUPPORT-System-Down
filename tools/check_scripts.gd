extends Node
## Developer tool: compiles every script in res://scripts and reports
## failures. Run: godot --headless --path . res://tools/check_scripts.tscn
func _ready():
	var files := []
	_scan("res://scripts", files)
	var failed := 0
	for f in files:
		var s = load(f)
		if s == null or not s.can_instantiate():
			print("FAILED: ", f)
			failed += 1
	print("CHECKED %d scripts, %d failed" % [files.size(), failed])
	get_tree().quit(1 if failed > 0 else 0)
func _scan(dir: String, out: Array):
	var d := DirAccess.open(dir)
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for sub in d.get_directories():
		_scan(dir + "/" + sub, out)
