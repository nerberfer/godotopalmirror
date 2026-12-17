extends SceneTree
## Compile check for the in-game Claude console (scripts/Dev/live_reload.gd).
## Loads each script given after "--" in a fresh Godot, with the project's autoloads,
## and exits 1 if any fails, so a broken fix never reaches the running game.
##   godot --headless --path . -s tools/claude_console/compile_check.gd -- res://a.gd res://b.gd
var _done := false

func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	var bad := 0
	for p in OS.get_cmdline_user_args():
		var r = ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE)
		if r == null or (r is GDScript and not (r as GDScript).can_instantiate()):
			bad += 1
			printerr("COMPILE FAILED: ", p)
	quit(1 if bad else 0)
	return true
