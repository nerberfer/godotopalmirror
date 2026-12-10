extends SceneTree
## Loads every script and scene in the project; Godot prints parse/load errors as it goes.
var _done := false

func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	_run()
	return true

func _run() -> void:
	var files: Array[String] = []
	_walk("res://", files)
	var bad := 0
	for f in files:
		var r = load(f)
		if r == null:
			bad += 1
			printerr("LOAD FAILED: ", f)
		elif r is GDScript and not (r as GDScript).can_instantiate():
			bad += 1
			printerr("SCRIPT ERROR: ", f)
	print("checked %d files, %d failed" % [files.size(), bad])
	quit(1 if bad else 0)

func _walk(dir: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for sub in d.get_directories():
		if sub.begins_with(".") or sub == "tools" or sub == "addons":
			continue
		_walk(dir.path_join(sub), out)
	for f in d.get_files():
		if f.ends_with(".gd") or f.ends_with(".tscn"):
			out.append(dir.path_join(f))
